# Jelly Screens (Mac) Implementation Plan

> Executed natively in this session (the user asked for a quick build, not lots of testing). Spec: `jelly-screens-design.md`.

**Goal:** a double-click Mac app that asks a few pick-list questions (or launches a saved template) and lays out the Jelly mirror and/or a second screen on the chosen monitor.
**Architecture:** one JXA file. Dialogs, `NSScreen`, saved state, sizing and System Events tiling live in JXA. An inline `sh` runner, started with `nohup`, runs scrcpy and closes both windows when either one closes. The file is compiled into `Jelly Screens.app` with `osacompile`.
**Tech:** JXA (`osascript -l JavaScript`), sh, scrcpy 5.0.1, adb.

## Global constraints
- Nothing to install. Every shell call prepends `/opt/homebrew/bin:/usr/local/bin` to `PATH` (apps get a bare PATH).
- Window titles have no spaces (`Jelly`, `Jelly-desktop`), so the runner can split arguments safely.
- State file: `~/Library/Application Support/JellyScreens/state.json` = `{last, answers, templates, wifiIp}`.
- Second instance starts 2 s after the first. Encoder cap 2560×1440.

## Review focus
1. The monitor setup changes between runs (it already happened today): monitors are read fresh on every run, and templates match on the monitor's label.
2. Accessibility not granted: tiling throws, so the windows stay where they were placed and one alert explains how to grant it.
3. Wi-Fi with no cable and no saved IP: one clear error, no hang.
4. Launching again while a session is running: the old session is stopped first.

---

### Task 1: `tools/jelly-screens/mac/jelly-screens.js` + app build
- [ ] Write the JXA: state load/save; `monitors()` from NSScreen (label `Name — W×H`, full and visible frames in top-left coordinates, scale); connect (USB / Wi-Fi with tcpip setup); 16 MB push plus ping for the speed check; dialogs as in the design (templates first); sizing and scrcpy arguments; runner launch; Split View tiling (Window menu, then a CoreGraphics click in the centre of the right half, then set the mirror's width).
- [ ] Syntax check: `osacompile -l JavaScript -o /tmp/x.scpt jelly-screens.js` exits 0.
- [ ] Build: `osacompile -l JavaScript -o "Jelly Screens.app" jelly-screens.js`.
- [ ] Smoke run, once each: Windows layout with Both, and Full screen with Both, on DP over USB. Check by screenshot.
- [ ] Delete `tools/jelly-split.sh`.
