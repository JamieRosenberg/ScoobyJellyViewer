# Jelly Screens launcher: design

Supersedes `scrcpy-split-design.md` (approach A, with fixed numbers).

## Intent
Use the Jelly Star from a Mac (Windows later) on one monitor: the phone's own screen mirrored, plus a bigger second phone screen for one app at a time. A double-click launcher asks a few quick questions (remembering the last answers) and lays everything out. In v1 the top of each window was hidden under the macOS menu bar; that must not happen again.

## Goals
- Double-click launcher with plain pick-lists; pressing Enter through them repeats the last setup.
- Monitor chosen from the monitors actually connected.
- Show: **Both** / **Phone only** / **Second screen only**.
- Layout: **Full screen** (macOS Split View for Both, native full screen for one) / **Windows** (borderless, placed as in v1).
- USB or Wi-Fi, with a quick speed check whose result drives a recommended quality.
- Toggles: phone screen off while mirroring; physical-keyboard mode.
- Closing either window closes both.
- **Templates:** save a set of answers under a name and launch it later with one pick (see Templates).

## Non-goals
- Real Android desktop mode (taskbar, floating windows). The stock launcher on the second screen is enough.
- Auto-starting an app on the second screen.
- Keeping apps open when the second screen closes.
- The Windows version (planned later; see Windows below).
- Exact benchmarking. The speed check is rough on purpose.

## Anti-goals
- Anything to install beyond scrcpy and adb (no Python/Tk, no helper apps).
- Content hidden under the menu bar or Dock.
- Changing the phone's security setup (an always-on VPN firewall can stay on; it doesn't block Wi-Fi scrcpy).

## Constraints (measured 2026-11-29)
- Phone: 480×854 at 220 dpi, Android 16, USB 2.0 only (480 Mb/s link). Encoder (c2.mtk.avc): max **2560×1440 per stream**, up to 10 streams.
- Real transfer speed: USB **34 MB/s**, Wi-Fi **26 MB/s** (phone on 5 GHz 11ac; Mac on 6 GHz). Ping under load 6.6 ms average.
- fps (second screen, normal app movement): 1312×1080 **60**, 1920×1080 **59**, 2560×1440 **55**, 1440p + mirror **54**. Worst case (noise) at 1440p: **50 fps at 32 Mb/s**. Two busy screens at once: 2×1080p **40** each, 2×1440p **35** each. USB and Wi-Fi give the same fps; the phone is the limit.
- scrcpy rounds virtual-display width (1313 became 1312). Asking for more than 2560×1440 is capped by scrcpy.
- Starting two scrcpy instances at the same moment can fail (adb tunnel race); start the second one 2 s after the first.
- Only one instance can capture audio.
- macOS: Split View is reachable from scrcpy's **Window › Full Screen Tile › Left of Screen / Right of Screen** (checked with System Events). This needs Accessibility permission for whatever runs the launcher. Monitors are listed with `NSScreen` (frames in points, bottom-left origin, plus a scale factor). scrcpy wants top-left coordinates: `y = mainScreenHeight − (frame.y + frame.height)`.
- Wi-Fi from the Mac needs the macOS Local Network permission for the app running adb; if the adb server started before the permission was granted, run `adb kill-server` first.

## Approaches
- **Launcher technology.** **Picked: native per OS.** On Mac, a JavaScript-for-Automation (JXA) script run by `osascript` and saved as an `.app` (dialogs, `NSScreen`, System Events and shell all built in). On Windows later, PowerShell + WinForms. Rejected: a single Python/Tk app, because the Mac's Tk is 8.5 (old, buggy), Windows would need Python installed, and the monitor and tiling code would still be per-OS.
- **Layout.** v1 used borderless windows only, and the menu bar slid over them. Now both: Split View (picked as the default) and Windows (kept for when Accessibility isn't granted, and for normal desktops).
- **Dialogs.** Built-in pick-lists one after another (`chooseFromList`), each pre-selecting the last answer, rather than one form, which would need a helper app.

## Design (Mac)

**Files** (my call): `tools/jelly-screens/mac/jelly-screens.js` (JXA, all logic), built into `tools/jelly-screens/mac/Jelly Screens.app` with `osacompile -l JavaScript`. Last answers are saved in `~/Library/Application Support/JellyScreens/last.json`. Once the launcher works, `tools/jelly-split.sh` is deleted.

**Flow**
1. **Connection:** USB / Wi-Fi. The default is whatever is connected now, otherwise the last choice.
   - Wi-Fi setup: if no network device is connected, use USB to read the phone's `wlan0` IP, then `adb tcpip 5555` and `adb connect <ip>:5555`. Remember the IP so the phone can be reconnected without the cable while it stays in network mode (that mode lasts until the phone reboots).
   - If nothing is reachable, show one dialog saying what to do (plug in USB, check Local Network permission) and stop.
2. **Speed check** (about 2 s, automatic): push a 16 MB file to `/data/local/tmp`, time it, delete it, and ping a few times (Wi-Fi only). Show one summary line, e.g. `USB 2.0 · 33 MB/s` or `Wi-Fi · 24 MB/s · 7 ms`, in every later dialog's prompt.
3. **Monitor:** the list from `NSScreen`, showing name and size in points, e.g. `DP — 1920×1080`.
4. **Show:** Both / Phone only / Second screen only.
5. **Layout:** Full screen / Windows.
6. **Quality:** Standard / High. One option is marked "(recommended)" using the rules below.
7. **Options** (multi-select, can be empty): "Turn phone screen off", "Physical keyboard mode".

**Sizing** (monitor size `W×H` in points, scale factor `s`):
- Mirror pane width: `round(H × 480 / 854)`, at full height.
- Second-screen pane: `(W − mirrorWidth) × H` for Both, `W × H` for Second only.
- Second-screen pixels: Standard = pane size × 1; High = pane size × `s`, scaled down to fit within 2560×1440 if needed (keep the aspect ratio).
- Second-screen density: `200 × (pixels / points)`, so text is the same size at either quality.
- Bitrate: Standard 8M; High 16M (1080p class) or 32M (1440p class).

**Recommendation rules** (rough on purpose):
- Speed ≥ 8 MB/s and ping < 30 ms: High is recommended, but only if the monitor's `s` is greater than 1 (High gains nothing on a 1× monitor), otherwise Standard.
- 2–8 MB/s: Standard.
- Below 2 MB/s or ping ≥ 30 ms: Standard, plus a warning line that it may lag.

**Starting scrcpy**
- Mirror: `--window-title="Jelly"`, audio on, plus `--turn-screen-off` if chosen.
- Second screen: `--new-display=<px>/<dpi> --window-title="Jelly desktop"`, `--no-audio` when Both, and `--video-bit-rate` per quality.
- Physical keyboard mode adds `--keyboard=uhid` to both instances. The first time, the phone may ask for a keyboard layout; the launcher shows a one-line tip.
- Wi-Fi adds `-s <ip>:5555`; USB adds `-s <usb serial>`.
- Windows layout: `--window-borderless` with x/y/width/height from the sizing rules and the monitor's top-left (converted coordinates), as in v1. Before placing, subtract the menu bar and Dock area using `visibleFrame`, so nothing is hidden.
- Full screen, one window: scrcpy `-f` on that monitor. Place the window there first, then go full screen.
- Full screen, Both: start both windows on the chosen monitor, then use System Events to tile the mirror **Left** and the second screen **Right**. The second screen is sized for the ⅓ / ⅔ split. Tested 2026-11-29: tile the mirror Left from the Window menu, then send a **real mouse click** (CoreGraphics event; System Events' `click at` is ignored) in the centre of the right half to choose the second window from macOS's picker, then set the mirror window's width through System Events, which moves the divider. The picker's thumbnails can't be read by scripts, so if the second window doesn't end up on the right, show a note telling the user to click it.
- Start the second instance 2 s after the first.
- A small shell watcher holds both process IDs. When either exits, it stops the other, and runs the Wi-Fi cleanup below.
- Wi-Fi power saving: **dropped.** The phone's non-root shell has no low-latency Wi-Fi command (checked 2026-11-29).

**Permissions**
- If Accessibility is missing when Split View is chosen, fall back to Windows layout and show one line explaining how to grant it.
- If Local Network is missing (Wi-Fi fails with "No route to host"), say so in the error dialog.

## Templates (from a UX review)
- If any templates exist, the first dialog, titled "Launch", lists one line per template (e.g. `Desk — USB · DP · Both · Full screen · High · Screen off`), plus `New setup…` at the end. The last one used is pre-selected, so the usual case is just Enter. Buttons: **Launch** / **Edit templates** (opens the JSON in TextEdit).
- Picking a template runs the speed check, then launches. If its monitor isn't connected, only the Monitor question is asked (or it's skipped when there's just one monitor), and the template itself isn't changed.
- `New setup…` asks the normal questions. The Options question gets an extra `Save as template…` item; ticking it asks for a name (buttons **Cancel** / **Save & Launch**). Saving with an existing name replaces that template.
- There are no rename, delete or reorder screens; edit the file instead.
- Stored in the same file as the last answers: `{"last": "Desk", "answers": {...}, "templates": [{"name": "Desk", "connection": "USB", "monitor": "DP — 1920×1080", "show": "Both", "layout": "Full screen", "quality": "High", "options": ["Turn phone screen off"]}]}`. The monitor is matched on its exact label.

## Windows (later, not in this build)
Same flow, sizing and rules, in PowerShell + WinForms. Monitors come from `System.Windows.Forms.Screen`, and Snap takes the place of Split View. Keep the Mac code's names for the questions, answers and rules, so the two versions stay recognisably the same.

## Calls made in review (change any)
- **Windows layout sizing:** sizes, resolution and density come from `visibleFrame`. Full screen modes use the full frame.
- **First run** pre-selects the recommended options; after that, the last answers.
- **Screen off with Second screen only:** pass `--turn-screen-off` to that instance. If scrcpy rejects it with `--new-display`, hide the option in that mode.
- **Bitrate for High:** 16M when the second screen is 1080 tall or less, otherwise 32M.
- **Pixel width:** rounded to what scrcpy actually uses.
- **Launching again** stops the session that's already running.
- **USB and Wi-Fi both connected:** the last connection choice wins.
- **Watch out:** rebuilding the `.app` with `osacompile` can make macOS forget its Accessibility grant. Running `adb kill-server` from the launcher may attach the Local Network permission to the launcher app, so the launcher should only restart the adb server on a "No route to host" error.

## Left to the builder
- Code structure inside the JXA file, and dialog wording (short and plain).
- How the shell watcher is written; the speed-check file and how it's timed.
- Exactly how to drive the Full Screen Tile flow (menu clicks, waits, and choosing the second window when macOS offers the right-hand pane). This is the riskiest part, so test it first.

## As built (2026-11-29)
- **Split View:** raise the "Jelly" window by its title (System Events reports both scrcpy processes under one ID), tile it Left from the Window menu, send a real CoreGraphics click at 75% / 45% of the monitor to pick "Jelly-desktop" in macOS's picker, then **drag the divider** with real mouse events to the phone's width. No API sets the divider. The picker click only works when no other app's windows are on that monitor; otherwise click "Jelly-desktop" yourself.
- **Phone sleep:** if the phone sleeps, the second screen turns off and unlocking doesn't bring it back. So the first scrcpy instance gets `--stay-awake --screen-off-timeout=86400` (24 h, so Wi-Fi sessions off the charger stay up too), and the phone is woken at launch. Only the first instance, because both settings are restored on exit and two instances would restore each other's values.
- **Startup check:** scrcpy only writes its file log on exit, and System Events can't see borderless windows, so "started" means both processes are still alive 3 s after launch.
- **Windows layout:** windows start below the menu bar, even where it auto-hides.
- **Rejected:** `--flex-display` (the phone's encoder crashed on 900×700 and couldn't recover); Rectangle (normal desktop only); the low-latency Wi-Fi command (not available without root).
- **Phone screen off:** `--turn-screen-off` goes on the first instance in every mode. Tested: the phone stays awake and the mirror and second screen keep running with the physical screen dark. Pressing the phone's power button turns its screen back on; ⌘O in a scrcpy window turns it off again. The launcher sends ⌘O after Split View tiling as a safety net. The backlight stays lit with the display off on this phone, so a separate **Dim phone screen** option sets brightness to minimum (manual mode) for the session, so you can still read secure content on the phone; the runner restores the old brightness and mode on exit and on relaunch (tested: 162 → 1 → 162). Split View's menu step retries once, using the frontmost process.

- **Jelly Shortcuts.app** (`jelly-shortcuts.js`): one alert listing scrcpy's shortcuts. It appears on whichever screen is active; bind it to a key with the Shortcuts app if wanted.
- **Install:** `tools/jelly-screens/mac/build.sh` builds both apps into `~/Applications` with the scrcpy icon. Launch from Spotlight, Launchpad, the Dock, or `open -a "Jelly Screens"`.
