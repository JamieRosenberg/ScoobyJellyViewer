# Architecture

## Files
| File | Role |
|---|---|
| `mac/app/main.swift` | App entry: `--selftest`, the minimal menu, quit = stop the session. |
| `mac/app/UI.swift` | The one window: setup rows, live status, key bar and shortcut list, drawn as monospaced coloured text and redrawn every second. All keys, saved setups, launch/restart/reconnect. |
| `mac/app/Core.swift` | Logic ported from the old JXA launcher: `state.json`, monitors, sizing (`layoutPlan`), `scrcpyArgs`, connect, speed check. |
| `mac/app/Session.swift` | One running session: starts/stops scrcpy, dimming, the 3 s phone poll, screenshot, recording. |
| `mac/app/Hud.swift` | The "hands off" notice during tiling (click-through, on another monitor when there is one) and the done/failed sound. |
| `mac/app/SplitView.swift` | Split View tiling: the System Events menu step (`NSAppleScript`), real CoreGraphics clicks and the divider drag. |
| `mac/app/SelfTest.swift` | `ScoobyJellyViewer --selftest`: sizing/argument numbers for the Jelly Star on known monitors. |
| `mac/build.sh` | Compiles with `swiftc`, writes `Info.plist`, bundles the icons, signs with the local certificate (ad hoc if missing) and installs to `~/Applications`. |
| `mac/make-cert.sh` | One-time: creates the self-signed "ScoobyJellyViewer Local" signing certificate so the Accessibility grant survives rebuilds. |
| `assets/icon.png`, `assets/make-icon.py` | The app icon and the script that generates it from the mascot artwork. |
| `assets/icon-app.png`, `assets/icon-phone.png`, `assets/icon-desktop.png`, `assets/make-mode-icons.py` | The badged icons, generated from `icon.png`: the app (dark `>_` badge), the mirror (phone) and the second screen (monitor). |

State lives in `~/Library/Application Support/ScoobyJellyViewer/`:
- `state.json`: last answers, saved setups (`templates`), the last-used setup name, and the last Wi-Fi IP
- `pids`: the app's process ID plus the scrcpy process IDs (a relaunch kills leftovers)
- `dim`: the phone's original brightness, brightness mode and serial while dimmed, so a crash can't leave it dark
- `a.log`, `b.log`, `rec.log`: scrcpy logs (written only when scrcpy exits)

## Flow
1. **Open:** the window shows the last-used setup (or the last answers). Leftover sessions and dimming are cleaned up. If a phone is on USB, a speed check runs in the background so Quality can show ★ on the recommended level.
2. **Pick:** ↑↓ rows, ←→ values, space toggles options, `1`–`9` saved setups, `s` save, `x` delete, `n` new. Nothing pops up.
3. **Connect** (on Enter): USB uses the cable's serial. For Wi-Fi, if no network device is connected, it reads the phone's `wlan0` IP over USB, runs `adb tcpip 5555`, then `adb connect`.
4. **Plan:** pane sizes come from the monitor's frame (or `visibleFrame` minus the menu bar, in Windows layout). The second screen's pixels are the pane size × the monitor's scale factor for High quality, capped at the encoder's 2560×1440. Density = 200 × pixels ÷ points.
5. **Launch:** any running session is stopped first. scrcpy A (the mirror) starts with `SCRCPY_ICON_DIR` pointing at the phone icon, B (the second screen) 2 s later with the desktop icon. Alive after 3 s = started. Our window moves to another monitor (or hides during tiling when there's only one).
6. **Split View** (Full screen + Both):
   - Raise the window titled "Jelly" and choose *Window › Full Screen Tile › Left of Screen* in the menu (System Events via `NSAppleScript`).
   - When the left pane is confirmed, look in the Dock accessibility tree for one Jelly-desktop picker button in the right half of the target monitor and perform AXPress. If the pair is still missing, prompt for manual selection.
   - Use the largest visible layer-zero window of each scrcpy process for its pane bounds. Confirm the pair with the full-height divider strip in the gap or both Accessibility full-screen flags. After the pointer is idle and the pane bounds settle, drag from the measured divider. Re-measure the actual mirror width after each gesture, correcting the remaining distance up to twice. If sizing stalls, report the settled width. Press `t` in the viewer to repeat tiling on the running session.
   - Send ⌘O if screen-off is on, since the tiling clicks can wake the phone.
   - From Enter onwards, a click-through "hands off" notice (and a ⏳ line in the window) shows each step: connect, start windows, tile, pick screen, divider. Then a Glass sound (Basso if it failed).
7. **Running:** every 3 s the phone is polled. If scrcpy exits while the phone is still connected, the session ends (a Jelly window was closed). If the phone is gone, the window shows "reconnecting…" and relaunches the same setup when it's back. `R` restarts with edited rows, `p` screenshots, `r` records, `f` raises the Jelly windows, `q` stops.

## Quirks worked around (all found by testing)
- **No API sets the Split View divider** (checked AppleScript, Shortcuts, Hammerspoon and Rectangle). So the app drags it.
- **System Events lumps both scrcpy processes under one process ID** and can't see borderless windows. Windows are found by title, and the menu step uses the frontmost process and retries once.
- Picker thumbnails may lack accessible titles or actions. The user can select Jelly-desktop in the picker while the viewer watches for the two session windows to pair.
- **Starting two scrcpy instances at the same moment** races on the adb tunnel, so they start 2 s apart.
- **If the phone sleeps, the virtual display turns off** and unlocking doesn't bring it back. So the first instance gets `--stay-awake --screen-off-timeout=86400`. Only the first instance, because both settings are restored on exit and two instances would restore each other's values.
- **scrcpy writes its file log only on exit**, so "started" means both processes are still alive 3 s after launch.
- **`--turn-screen-off` leaves this phone's backlight lit**, hence the separate dim option (brightness to minimum and manual mode, restored on exit or relaunch).
- **The hardware encoder takes only two streams.** A third (recording) gets `MediaCodec$CodecException`, so recording uses the software encoder `c2.android.avc.encoder` (480×854, ~36 fps). A scrcpy started with `&` from a non-interactive shell ignores SIGINT; stop it with SIGTERM.
- **scrcpy's window/Dock icon** comes from `$SCRCPY_ICON_DIR/scrcpy.png` (5.0.1), which is how each window gets its own badge.
- **`--flex-display` crashed this phone's encoder** on sizes like 900×700, so fixed sizes are used.
- **Wi-Fi needs macOS Local Network permission** for whatever runs adb. An adb server started before the permission was granted stays blocked until `adb kill-server`.
- **The phone's own Wi-Fi low-latency mode** can't be set without root (`cmd wifi` lacks it).

## Constants worth knowing
- Mirror aspect ratio `480 / 854`: the Jelly Star's screen. See TODO about reading it from the phone.
- Encoder cap 2560×1440 (`c2.mtk.avc.encoder` on the Jelly Star).
- Bitrate: Standard 8M; High 16M (up to 1080 tall) or 32M.
