# One-window app (setup + session) and mode icons: design

## Why
Today a session means a chain of pop-up dialogs (one per question), then a Terminal window for status, plus two generic Android tiles in the Dock. The pop-up chain is the main pain. The user likes the terminal look (dense, keyboard-driven, readable) but not Terminal itself as a Dock tile, and wants the Dock to show the app's own dog icon.

## Goals
- **One window** holds both the setup and the live session. You pick a setup at the top, press Enter, and the same window shows the status underneath. No pop-ups in the normal flow.
- **It looks and feels like a TUI:** monospaced text, keyboard first, colour, and redraws in place. It's a native window, not Terminal.
- **The Dock shows dogs only:** the app's dog tile (the session), plus the two scrcpy windows with badged dog icons (option A: an orange corner badge with a phone glyph for the mirror and a monitor glyph for the second screen). Terminal no longer appears.
- **Light on memory:** roughly 40 MB or less, idle between 3-second status checks.
- Everything the current status window shows stays: phone battery/charging/temperature, screen power and brightness, mirror and desktop size/position/bitrate, link speed, Wi-Fi signal, uptime, and the in-window shortcut list.
- New features (user picked 1–6 and 8):
  1. **Saved setups on number keys:** `1`–`9` pick a setup, Enter launches, and the last-used setup is preselected so Enter alone repeats it.
  2. **Restart with one change:** while running, the setup rows stay editable. Changing one marks it "R to apply", and `R` restarts the session with it.
  3. **`p` phone screenshot**, saved to the Desktop and copied to the clipboard.
  4. **`f` brings both Jelly windows to the front.**
  5. **Unplug/drop detection and auto-reconnect:** show a "reconnecting…" state, keep retrying, and relaunch the same setup (Split View included) when the phone is back.
  6. **Real errors in the window** (red line plus the log folder) instead of alerts. The Split View failure says what actually failed (no Accessibility permission, window not found, picker missed).
  8. **`r` record toggle** to `~/Movies/ScoobyJellyViewer/`.

## Non-goals
- A menu-bar icon (the user's menu bar is full).
- Hiding the scrcpy Dock tiles (`SDL_MAC_BACKGROUND_APP`). It was considered and rejected for now: it breaks the menu-driven Split View step and ⌘-Tab.
- The Windows port. It gets rewritten separately, so nothing here needs to be cross-platform.

## Anti-goals (a failure even if it works)
- Any chain of dialogs or modal pop-ups in the normal flow.
- A heavy GUI feel: SwiftUI forms, big buttons, padding. It should read like the terminal screen did.
- Breaking what already works: Split View tiling, the divider drag, the 2 s stagger, screen off, dim/restore brightness.

## Constraints (carried over, each one cost time; see CLAUDE.md and docs/architecture.md)
- Start the second scrcpy instance **2 s after** the first. `--stay-awake --screen-off-timeout=86400` and `--turn-screen-off` go on the **first instance only**.
- "Started" = the processes are alive after 3 s. scrcpy writes its log file only on exit.
- Find windows by title (`Jelly`, `Jelly-desktop`). System Events lumps both scrcpy processes together and can't see borderless windows.
- The Split View picker needs real CoreGraphics clicks, picks by position, and the divider has to be dragged. Our own window must sit on **another monitor** than the target, as the Terminal window does today.
- Dimming changes phone settings and must be restored on every exit path (q, closing the window, quitting the app, and the next start after a crash or force-quit). Launching again must stop the old session first.
- Wi-Fi adb needs macOS Local Network permission for the app that runs adb (now the new app), then `adb kill-server`.
- The `state.json` shape (answers, templates, last, wifiIp) and the answer/option names stay the same, so existing templates keep working and the Windows port can share them.
- The repo stays free of serials, IPs, Wi-Fi names and home paths.

## Approaches considered
| Approach | Trade-off | Verdict |
|---|---|---|
| **Swift (AppKit) native window drawn like a TUI** | New language and a compile step in build.sh (`swiftc` is installed). Small memory use, and it becomes the dog Dock tile. | **Picked** |
| Keep everything in Terminal (bash TUI form + status) | No new code language, but the Dock keeps the Terminal tile, which is what the user wants gone. | Rejected |
| JXA window (current language) | No new toolchain, but AppKit from JXA is clunky (target/action subclasses, timers) and hard to maintain. | Rejected |
| SwiftUI | Heavier memory, and form widgets fight the TUI look. | Rejected |

## Decided
- **Language and structure:** Swift + AppKit. `build.sh` compiles it with `swiftc` into `~/Applications/ScoobyJellyViewer.app`, keeping the icon, the ad-hoc signing and the install location. It replaces `mac/launcher.js` and `mac/status.command`, which get deleted.
- **Rendering:** one window. The content is an attributed string in a monospaced font, rebuilt whole on every change or tick (the "redraw in place" approach the bash version uses). Keys come from `keyDown`. No standard form controls.
- **Colours:** palette from the dog. Dark: warm black `#1d1b19`, cream text `#efe6d8`, dim `#8a8178`, orange `#ef7a33` for keys and selections, green `#86c46f` ok, amber `#e3b341` warning, red `#ef6a5f` error. Light: cream `#fbf5ec`, text `#2a2623`, orange `#c4540f`, green `#3d8a3a`, amber `#a87508`, red `#c0392b`. It follows the macOS appearance. Selections are drawn as orange-filled chips. See the mockup in the conversation: header, setup rows, status rows, key bar, shortcuts.
- **Layout, top to bottom:** header (name, state dot, uptime) / setup rows (Setup 1–9 + `n` new, Connect, Monitor, Show, Layout, Quality with ★ on the recommended one, Options checkboxes, `⏎ launch`, `s save setup`) / status rows (Phone, Screen, Mirror, Desktop, Link/Wi-Fi, Record when active) / key bar (`d f p r R q`) / the "in a Jelly window" shortcut list from status.command, kept in full.
- **Keys:** ↑/↓ move between setup rows, ←/→ change the value, space toggles an option, Enter launches, `1`–`9` pick a saved setup, `n` clears to a new setup, `s` saves (the name is typed inline in the window, not in a dialog), `d` dim, `f` front, `p` screenshot, `r` record, `R` restart with changes, `q` stop the session (the app stays open on the setup view). Closing the window or ⌘Q stops the session and quits.
- **Mode icons:** a script turns `assets/icon.png` into `assets/icon-phone.png` and `assets/icon-desktop.png` (option A: orange `#de6018` circle with a white ring, bottom-right, white glyph; the mockup generator is a good starting point). Both PNGs are committed. `build.sh` copies each into its own folder in the app's Resources as both `scrcpy.png` and `disconnected.png`, and each scrcpy instance is started with `SCRCPY_ICON_DIR` pointing at its folder (scrcpy 5.0.1 reads that variable).
- **Screenshot:** `adb exec-out screencap -p` → `~/Desktop/Jelly <date time>.png`, plus a copy on the clipboard.
- **Session lifetime:** quitting the app (any way) kills scrcpy and restores brightness. The `pids` file mechanism still lets a relaunch stop a leftover session.

### Calls made after the builder review (marked so the user can check them)
- **When it connects:** when the app opens, if a phone is already on USB, it runs the speed check in the background (about 1 s on USB) so the ★ and the Link row are ready before launch. Wi-Fi connects only when you press Enter, because `adb tcpip` changes the phone's adb mode and shouldn't happen just from opening the app. Until a check has run, there's no ★, and the setup view shows "no phone on USB" in the status area. `R` restarts and auto-reconnects reuse the last measured speed and don't re-check.
- **Our window and Split View:** if our window is on the target monitor (always the case with one monitor), it hides during tiling and comes back afterwards. With two or more monitors it moves to another monitor when a session starts, as Terminal does today. Auto-reconnect re-tiles the same way.
- **Saved setups:**
  - Picking a setup and then editing a row launches the edited values without saving. The row shows "Setup 2 · edited".
  - `s` opens an inline name field pre-filled with the current setup's name. Enter overwrites it, and a new name makes a new setup.
  - `last` stays the setup's name, as today.
  - `x` deletes the selected setup after an inline y/n.
  - Number keys cover the first 9 setups. More can still be reached with ←/→ on the Setup row.
- **Brightness after a crash:** when dimming starts, the original brightness and mode are written to disk (next to `pids`). The next app start restores them while it clears a leftover session. This way a crash or force-quit can't leave the phone stuck at minimum brightness.
- **Recordings are video only** (`--no-audio`). A third audio capture could clash with the mirror's audio, and the `screenrecord` fallback has none anyway.
- **Unchecked:** whether `screencap` returns a black image while `--turn-screen-off` is on. If it does, the screenshot key briefly turns the screen on (⌘⇧O equivalent), or the window says so.

## Left to the builder
- Whether Split View moves to Swift (CGEvent clicks/drag natively, with the Window-menu step via `NSAppleScript` + System Events or the AX API) or the existing JXA functions are called from Swift. Either way, it must keep the proven sequence and timings.
- How to find the phone's state each tick (reuse the single `adb shell` call from status.command).
- **Recording method:** first try a third, windowless scrcpy (`--no-window --record=… --video-source=display --display-id=0`) so the running windows aren't disturbed. If the Jelly Star's encoder can't handle a third stream, fall back to `adb shell screenrecord` in 3-minute segments, pulled and joined on stop. Recording covers the phone's main screen. The second screen is a stretch goal if its display ID can be found (`dumpsys display`).
- Reconnect details: what counts as "gone" (scrcpy exited plus the device missing from `adb devices`), the retry cadence, and on Wi-Fi, re-running `adb connect` on each retry.
- A self-check for the pure logic (sizing/layout plan, scrcpy argument building, recommendation) runnable without a phone. For example a `--selftest` flag with asserts, mirroring today's numbers for the Jelly Star on the user's monitors.
- Updating `docs/architecture.md`, `CLAUDE.md` (layout, the check/test commands, the test harness section) and `TODO.md`.
