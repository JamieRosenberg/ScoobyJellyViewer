# One-window app Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the JXA dialog launcher and the Terminal session script with one keyboard-driven, TUI-looking Swift window (setup on top, live status below), with badged dog icons on the scrcpy windows.

**Architecture:** A small AppKit app in four Swift files compiled by `mac/build.sh` with `swiftc`. One `NSWindow` whose content is a monospaced attributed string, rebuilt on every change or 3 s tick. The logic is ported 1:1 from `mac/launcher.js` (sizing, args, connect, speed, Split View) and `mac/status.command` (process start, status poll, dim).

**Tech Stack:** Swift 6.4 toolchain in Swift 5 language mode (`-swift-version 5`, which avoids strict-concurrency noise), AppKit, CoreGraphics, `NSAppleScript` for the System Events menu step, Pillow for the icons.

**Spec:** `docs/superpowers/specs/2026-11-29-session-window-design.md`

## Global Constraints
- Personal tool. Tests are limited to a `--selftest` flag on the pure sizing and argument logic, plus a real run on the Jelly Star. No test framework.
- Second scrcpy starts **2 s** after the first. `--stay-awake --screen-off-timeout=86400` and `--turn-screen-off` go on the first instance only.
- Started = processes alive 3 s after launch. Never wait on scrcpy log lines.
- Windows are found by title: `Jelly`, `Jelly-desktop`.
- `state.json` keeps its shape: `answers`, `templates[{name,…}]`, `last`, `wifiIp`. Option strings are unchanged: `Turn phone screen off`, `Dim phone screen (minimum brightness)`, `Physical keyboard mode`.
- The state dir stays `~/Library/Application Support/ScoobyJellyViewer/`. New file `dim` (original brightness and mode).
- Colours (dark / light): bg `#1d1b19`/`#fbf5ec`, text `#efe6d8`/`#2a2623`, dim `#8a8178`/`#93887c`, accent `#ef7a33`/`#c4540f`, ok `#86c46f`/`#3d8a3a`, warn `#e3b341`/`#a87508`, bad `#ef6a5f`/`#c0392b`.
- No serials, IPs or home paths in the repo.

## Review Focus
- No phone on USB at app start → the setup view still works and the status area says "no phone on USB". Enter shows the error inline. → Task 3, manual step.
- Quit while dimmed (⌘Q, close window, force-quit) → brightness is restored now or on the next start. → Task 4, manual step.
- Saved monitor not connected → falls back to the first monitor and the row shows it. No crash. → Task 3.
- Cable pulled mid-session → "reconnecting…", then a relaunch when the phone is back. → Task 6, manual step.
- One monitor, Full screen + Both → our window hides during tiling and returns. → Task 5.

---

### Task 1: Mode icons
**Files:** Create `assets/make-mode-icons.py`, `assets/icon-phone.png`, `assets/icon-desktop.png`.
- [ ] Write `make-mode-icons.py <icon.png> <out-dir>`. It reuses the option A badge from the mockup: a white ring and an orange `#de6018` circle centred at (800,800) with r=175, holding a white phone glyph (200 tall) or monitor glyph (220 wide), with a 26 px stroke.
- [ ] Run `python3 assets/make-mode-icons.py assets/icon.png assets` and look at both PNGs.
- [ ] Commit.

### Task 2: Core logic (`mac/app/Core.swift`)
**Produces:**
- `struct Setup: Codable { name: String?; connection, monitor, show, layout, quality: String; options: [String] }`. Every field decodes with a default: USB / "" / Both / Full screen / Standard / [].
- `struct AppState: Codable { answers: Setup; templates: [Setup]; last: String?; wifiIp: String? }` with `static func load() -> AppState` and `func save()`.
- `struct Monitor { label: String; full: CGRect; vis: CGRect; scale: Double }` and `func monitors() -> [Monitor]`. Coordinates are top-left global. The label is `"<name> — <w>×<h>"`.
- `struct Layout { fr: CGRect; mirrorW, paneW: Double; pw, ph, dpi: Int; br: String }` and `func layoutPlan(_ s: Setup, _ m: Monitor, menuBar: Double) -> Layout`.
- `func scrcpyArgs(_ s: Setup, serial: String, _ p: Layout) -> [[String]]`: the mirror first if shown. Port from `launcher.js`.
- `func recommend(mbs: Double, ping: Double, scale: Double) -> String`.
- `func sh(_ cmd: String) -> (out: String, ok: Bool)`, which runs `/bin/sh -c` with `/opt/homebrew/bin:/usr/local/bin` prepended to PATH.
- `struct AppError: Error { msg: String }`. `func connect(_ kind: String, _ st: inout AppState) throws -> String` and `func speedCheck(serial: String, kind: String) -> Speed`, where `Speed { mbs, ping: Double; line: String }`.
- [ ] Write `selfTest()` in `mac/app/SelfTest.swift`, run by `ScoobyJellyViewer --selftest`. It checks:
  - DP 1920×1080 @1, Both, Full screen, High → mirrorW 607, pw 1312, ph 1080, dpi 200, br `16M`.
  - 2560×1440 @2, same settings → mirrorW 809, pw 1752, ph 1440, br `32M`.
  - the first args array contains `--stay-awake`, the second doesn't, and the second contains `--new-display=1312x1080/200`.
  - `recommend(mbs:37, ping:0, scale:1) == "Standard"` and `recommend(mbs:37, ping:0, scale:2) == "High"`.
- [ ] Implement Core.swift. Compile with `swiftc -swift-version 5 -O mac/app/*.swift -o /tmp/sjv` (a stub `main.swift` is fine for now). Run `/tmp/sjv --selftest` → `selftest ok`.
- [ ] Commit.

### Task 3: Window, rendering, setup form (`mac/app/UI.swift`, `mac/app/main.swift`)
**Consumes:** Task 2. **Produces:** `final class UI: NSObject, NSWindowDelegate` with `func render()` and `func key(_ e: NSEvent)`. `KeyView: NSView` forwards `keyDown` to it.
- [ ] `main.swift`: `--selftest` runs and exits. Otherwise it sets up NSApplication (regular policy, a minimal main menu with Quit ⌘Q) and creates the UI.
- [ ] UI layout per the spec's Decided section: header / setup rows / status rows / key bar / full shortcut list (copy the text from `status.command`). The content is an `NSTextField` label with an attributed string in `.monospacedSystemFont(ofSize: 13)`, and the window resizes to fit the text. Selections use an accent background with bg-coloured text.
- [ ] Keys: ↑↓ row, ←→ value, space toggles the option under the cursor (←→ moves between options on the Options row), Enter launches, `1`–`9` setups, `n` new, `s` save (an inline name field: typing edits it, Enter confirms, Esc cancels), `x` delete (inline y/n). A missing monitor falls back to the first one.
- [ ] On open: if `adb devices` shows a USB phone, run `speedCheck` on a background queue, then show the ★ and the Link row.
- [ ] Build, run, and step through the form by hand with the keys.
- [ ] Commit.

### Task 4: Session (`mac/app/Session.swift`)
**Consumes:** Tasks 2 and 3. **Produces:** `final class Session { init(setup:, serial:, layout:, speed:); func start() throws; func stop(); var a, b: Process?; var dimmed: Bool; func toggleDim(); func poll() -> [String: String] }`.
- [ ] `start()`:
  1. Kill any leftover session from the `pids` file and restore a leftover `dim` file.
  2. Wake the phone.
  3. Start A with `SCRCPY_ICON_DIR=<Resources>/icon-phone`, or `icon-desktop` when it's the second screen only.
  4. Wait 2 s, then start B with `icon-desktop`.
  5. Write `pids`.
  6. Wait 3 s and throw `AppError` with the log dir if either process has died.
  
  Logs go to `a.log` and `b.log`.
- [ ] Dim: before dimming, write the original brightness and mode to `dim`. Restore and delete it on stop, on app termination (`applicationWillTerminate`) and on the next start.
- [ ] `poll()`: the same single `adb shell` call as `status.command`, parsed into level, temp, status, brightness, power mode and wifi. The UI calls it every 3 s from a background queue and renders the status rows (the colours follow status.command's rules: red under 20 % battery, red at 40 °C and above).
- [ ] Our window moves to another monitor than the target when one exists.
- [ ] Keys: `d` dim, `f` front (`NSRunningApplication(processIdentifier:)?.activate()` for both pids), `q` stop. Closing the window quits the app (stops the session).
- [ ] Manual check: launch Phone only on USB. Both icons show the badge, status rows update, `d` dims and restores, ⌘Q restores brightness.
- [ ] Commit.

### Task 5: Split View (`mac/app/SplitView.swift`)
**Produces:** `func splitView(_ p: Layout) throws`, with failures thrown as `AppError` messages naming the cause.
- [ ] Port `splitView`, `click` and `drag` from `launcher.js`. Use `CGEvent(mouseEventSource:mouseType:mouseCursorPosition:mouseButton:)` posted to `.cghidEventTap`. For the Window › Full Screen Tile › Left of Screen step, run the JXA-equivalent AppleScript via `NSAppleScript` (find the scrcpy window named "Jelly", AXRaise, set frontmost, click the menus, retry once after Escape). Keep the timings the same.
- [ ] Before tiling, check `AXIsProcessTrusted()` and throw "Allow ScoobyJellyViewer in System Settings › Privacy & Security › Accessibility" if it's false. If our window is on the target monitor, hide it (`orderOut`) during tiling and bring it back afterwards.
- [ ] Send ⌘O afterwards if Screen off is set.
- [ ] Manual check: Both + Full screen on DP tiles with the divider at the mirror's width.
- [ ] Commit.

### Task 6: Extras
- [ ] `R` restart: stop, then start with the edited setup (reusing the last speed). While running, edited rows show "R to apply" in amber.
- [ ] `p`: `adb exec-out screencap -p` → `~/Desktop/Jelly <yyyy-MM-dd HH.mm.ss>.png`, also put on `NSPasteboard`. Flash "saved …" on the key bar.
- [ ] `r` record: start a third `scrcpy --no-window --no-audio --no-control --record=~/Movies/ScoobyJellyViewer/Jelly <ts>.mp4 --display-id=0`. If it dies within 3 s, fall back to `adb shell screenrecord` in 180 s segments, pulled on stop. The Record row shows a red `● REC mm:ss`.
- [ ] Reconnect: when A or B exits, or the device is missing from `adb devices`, show `● reconnecting…` and kill the rest. Every 3 s, on Wi-Fi run `adb connect` and on USB look for the serial. When the phone is back, run `start()` and `splitView` again.
- [ ] Errors: every `AppError` shows as a red line under the header. No alerts.
- [ ] Manual check: `p`, `r` (10 s clip plays), and pulling the cable reconnects.
- [ ] Commit.

### Task 7: Build and cleanup
- [ ] `build.sh`: compile `mac/app/*.swift` into `Contents/MacOS/ScoobyJellyViewer` with a hand-written `Info.plist` (CFBundleIdentifier `local.scoobyjellyviewer`, CFBundleIconFile `app.icns`, NSHighResolutionCapable). Copy `icon-phone.png` and `icon-desktop.png` into `Resources/icon-phone/` and `Resources/icon-desktop/` as `scrcpy.png` and `disconnected.png`. Keep the ad-hoc codesign.
- [ ] Delete `mac/launcher.js` and `mac/status.command`. Update `docs/architecture.md`, `CLAUDE.md` (layout, check commands, test notes) and `TODO.md`.
- [ ] Build, open the app, and run one real Both + Full screen session.
- [ ] Commit.
