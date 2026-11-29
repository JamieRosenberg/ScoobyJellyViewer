# Architecture

## Files
| File | Role |
|---|---|
| `mac/launcher.js` | The app, written in JXA (JavaScript for Automation). It handles dialogs, templates, monitor detection, sizing, the speed check, and Split View tiling. |
| `mac/status.command` | The session window (bash, run in Terminal). It starts and stops scrcpy, shows live status and shortcuts, handles dimming, and cleans up. It's bundled inside the app. |
| `mac/build.sh` | Compiles `launcher.js` with `osacompile`, bundles `status.command`, applies the icon, signs the app (ad hoc) and installs it to `~/Applications`. |
| `assets/icon.png`, `assets/make-icon.py` | The app icon and the script that generates it from the mascot artwork. |

State lives in `~/Library/Application Support/ScoobyJellyViewer/`:
- `state.json`: last answers, templates, and the last Wi-Fi IP
- `session.env`: the current session's settings (written by the launcher, read by the session window)
- `pids`: the session window's process ID plus the scrcpy process IDs
- `a.log`, `b.log`: scrcpy logs (written only when scrcpy exits)

## Flow
1. **Pick:** templates first if any exist (Enter launches the last one), otherwise the questions. Answers are saved.
2. **Connect:** USB uses the cable's serial. For Wi-Fi, if no network device is connected, the launcher reads the phone's `wlan0` IP over USB, runs `adb tcpip 5555`, then `adb connect`.
3. **Speed check:** a 16 MB `adb push`, plus pings on Wi-Fi. It only decides which quality level is marked recommended.
4. **Plan:** pane sizes come from the monitor's frame (or `visibleFrame` minus the menu bar, in Windows layout). The second screen's pixels are the pane size × the monitor's scale factor for High quality, capped at the encoder's 2560×1440. Density = 200 × pixels ÷ points.
5. **Launch:** any running session is stopped first (the launcher waits for its window to restore brightness). Then it writes `session.env` and opens `status.command` in Terminal, which starts scrcpy A (the mirror), waits 2 s, then starts B (the second screen), and writes `pids`. The launcher moves the Terminal window to another monitor.
6. **Split View** (Full screen + Both):
   - Raise the window titled "Jelly" and choose *Window › Full Screen Tile › Left of Screen* in the menu.
   - Send a **real** CoreGraphics mouse click at 75% / 45% of the monitor to pick "Jelly-desktop" in macOS's window picker.
   - **Drag the divider** with real mouse events to the phone's width.
   - Send ⌘O if screen-off is on, since the tiling clicks can wake the phone.

## Quirks worked around (all found by testing)
- **No API sets the Split View divider** (checked AppleScript, Shortcuts, Hammerspoon and Rectangle). So the launcher drags it.
- **System Events lumps both scrcpy processes under one process ID** and can't see borderless windows. Windows are found by title, and the menu step uses the frontmost process and retries once.
- **System Events' `click at` is ignored by the Split View picker**; only real CoreGraphics events work. The picker's thumbnails can't be read by scripts, so the click goes by position, which is why the monitor should be clear.
- **Starting two scrcpy instances at the same moment** races on the adb tunnel, so they start 2 s apart.
- **If the phone sleeps, the virtual display turns off** and unlocking doesn't bring it back. So the first instance gets `--stay-awake --screen-off-timeout=86400`. Only the first instance, because both settings are restored on exit and two instances would restore each other's values.
- **scrcpy writes its file log only on exit**, so "started" means both processes are still alive 3 s after launch.
- **`--turn-screen-off` leaves this phone's backlight lit**, hence the separate dim option (brightness to minimum and manual mode, restored on exit or relaunch).
- **`--flex-display` crashed this phone's encoder** on sizes like 900×700, so fixed sizes are used.
- **Wi-Fi needs macOS Local Network permission** for whatever runs adb. An adb server started before the permission was granted stays blocked until `adb kill-server`.
- **The phone's own Wi-Fi low-latency mode** can't be set without root (`cmd wifi` lacks it).

## Constants worth knowing
- Mirror aspect ratio `480 / 854`: the Jelly Star's screen. See TODO about reading it from the phone.
- Encoder cap 2560×1440 (`c2.mtk.avc.encoder` on the Jelly Star).
- Bitrate: Standard 8M; High 16M (up to 1080 tall) or 32M.
