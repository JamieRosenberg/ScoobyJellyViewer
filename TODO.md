# TODO

## Windows version
Same flow, questions, sizing rules and `state.json` shape as the Mac app; keep the same names for answers and options so saved setups mean the same thing.
- [ ] **Monitors**: `System.Windows.Forms.Screen.AllScreens` (`Bounds` / `WorkingArea`, DPI scaling per monitor).
- [ ] **Layout**: no Split View on Windows. Place borderless windows exactly (`--window-x/y/width/height`), or use Snap via `SetWindowPos`. True "full screen" = borderless windows covering the monitor's full bounds (the taskbar can auto-hide).
- [ ] **One window** like the Mac app's (`mac/app/UI.swift`): setup rows on top, live status below, the same keys (`1`–`9`, `s`, `x`, `d f p r R q`), cleanup on close. PowerShell + WinForms (built in) or a small console UI.
- [ ] **Process handling**: `Start-Process scrcpy -PassThru`; closing either window closes both.
- [ ] **Build**: a `.ps1` plus a shortcut, or package as `.exe` with `ps2exe`. The icon needs `assets/icon.png` converted to `.ico`.
- [ ] **Shortcut text**: scrcpy's MOD is left Alt or left Win on Windows, not ⌘.
- [ ] **Quirks to re-check**: the 2 s stagger between instances, keep-awake on the first instance only, and Wi-Fi via `adb tcpip`.
- [ ] Then pull the shared logic (sizing, scrcpy arguments, recommendation rules) into a small spec or JSON so the two versions can't drift.

## Mac: untested or rough edges
- [ ] Wi-Fi launch from the new app (connect, speed check, the Local Network prompt for the app itself).
- [ ] Verify Wi-Fi auto-reconnect and a concurrent adb install. USB passed on 6 Dec 2026: after a cable pull and replug, both scrcpy windows relaunched once while a second adb client polled the device list. Retries now use the original serial, wait for two ready polls and back off to 30 s. On Wi-Fi, scrcpy may stay alive or adb may keep listing the device after a drop; if so, also treat a failed poll as "gone".
- [ ] Physical-keyboard mode (`--keyboard=uhid`) and its layout prompt.
- [ ] Windows layout starting below the menu bar.
- [ ] One-monitor Split View: our window hides during tiling and the notice sits on the target monitor (not yet tried; check the picker ignores the notice).
- [ ] Verify automatic selection by title with several eligible windows on the target monitor.
- [ ] A stale `pids` file after a reboot could name unrelated processes, which the next start would SIGTERM; check the process name before killing.
- [ ] Record the second screen too (needs its display ID from `dumpsys display`).

## Nice to have
- [ ] Read the phone's screen size (`adb shell wm size`) and encoder limits instead of the Jelly Star constants, so other phones size correctly.
- [ ] Options for `--no-clipboard-autosync` (privacy with password managers), `--audio-dup`, and `--display-ime-policy=local` (keyboard on the second screen).
- [ ] Recording (`--record`) and webcam mode (`--video-source=camera`) presets.
