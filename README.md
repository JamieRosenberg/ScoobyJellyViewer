# ScoobyJellyViewer

A small Mac app for [scrcpy](https://github.com/Genymobile/scrcpy). It puts an Android phone's screen **and** a second, bigger phone "desktop" screen side by side on one monitor, in a single full-screen Split View. It was built for the tiny Unihertz Jelly Star, but works with any phone scrcpy supports.

<img src="assets/icon-app.png" width="128" alt="ScoobyJellyViewer icon: a spaniel on a round jellybean body, with a terminal-prompt badge">

```
┌──────────┬──────────────────────────────────┐
│  phone   │  second screen (virtual display) │
│  mirror  │  one big app at a time           │
│  (⅓)     │  (⅔)                             │
└──────────┴──────────────────────────────────┘
```

## Features
- **One window, no pop-ups:** a keyboard-driven, terminal-style window. Set up at the top (connection, monitor, what to show, layout, quality, options), press Enter, and the same window shows live status underneath: battery, temperature, screen state, link speed, and the scrcpy shortcuts.
- **Saved setups** on number keys `1`–`9`; Enter alone repeats the last one.
- **Full-screen Split View** set up automatically, with the divider moved to the phone's width. A click-through **"hands off" notice** shows each step, and a chime plays when it's done.
- **Badged Dock icons:** the app, the phone mirror and the second screen each get their own dog icon.
- **While running:** `d` dim, `f` bring the phone windows to the front, `p` screenshot (Desktop + clipboard), `r` record (to Movies), `R` restart with changed settings, `q` stop.
- **Auto-reconnect** if the cable is pulled or Wi-Fi drops.
- **Phone kept awake** while viewing (your timeout is restored afterwards). Optional **screen off** and **dim** for battery.
- **Quick speed check** that marks the recommended quality with ★.

## Requirements
- macOS 15 or later (needs the *Window › Full Screen Tile* menu). Developed on macOS 27.
- `scrcpy` 3.0 or later (developed with 5.0.1) and `adb`: `brew install scrcpy android-platform-tools`
- An Android phone with USB debugging on. Virtual displays need Android 10 or later; developed with Android 16.
- Optional: [Pillow](https://pypi.org/project/pillow/), only if you want to regenerate the icon.

## Install
```sh
cd scoobyjellyviewer/mac
./make-cert.sh        # once: a local signing certificate so rebuilds keep the Accessibility permission
./build.sh            # builds ~/Applications/ScoobyJellyViewer.app
```
The first build asks for your login password to use the certificate: choose **Always Allow**. Launch the app from Spotlight ("Jelly"), Launchpad, the Dock, or with `open -a ScoobyJellyViewer`.

**First run:** macOS asks for **Accessibility** (to tile Split View) and to control **System Events**; allow both. For Wi-Fi it also asks for **Local Network**.

## Using it
1. Plug in the phone (or pick Wi-Fi; set up once over USB, it then works until the phone reboots).
2. Pick a setup with the keys: ↑↓ rows, ←→ values, space toggles an option, `1`–`9` saved setups, `s` save, `x` delete, `n` new. Press **Enter**.
3. **Keep other apps' windows off the target monitor** in Split View mode, and hands off the mouse while the notice is up. The app picks the second screen from macOS's window picker by position.
4. Use the phone from the Mac. The window lists the shortcuts (⌘ = left ⌘ or left ⌥ inside a Jelly window), for example ⌘O / ⌘⇧O to turn the phone screen off / on, ⌘H Home, ⌘B Back.
5. Press **q** to stop (or ⌘Q / close the app window). Everything closes and your brightness is restored.

## Troubleshooting
| Symptom | Fix |
|---|---|
| Split View picked the wrong window | Move other windows off that monitor and launch again, or click "Jelly-desktop" in the picker yourself. |
| "Split View needs Accessibility" | Allow ScoobyJellyViewer under System Settings › Privacy & Security › Accessibility, then press **R**. If it's already on but still asks, run `tccutil reset Accessibility local.scoobyjellyviewer` and allow it again. |
| Second screen stays black | The phone slept. The app keeps it awake; press **R** to restart the session. |
| Wi-Fi: "No route to host" | Allow Local Network for the app, then `adb kill-server`. |
| Phone screen black but backlight on | That's a phone quirk with scrcpy's screen-off. Tick **Dim** too, or press **d**. |
| Secure apps show black | Apps that block screenshots (banking, passwords) can't be mirrored. Press ⌘⇧O and use the phone. |

## Docs
- [docs/architecture.md](docs/architecture.md): how it works, and the macOS/scrcpy quirks it works around
- [docs/benchmarks.md](docs/benchmarks.md): measured resolution, fps and bandwidth limits
- [TODO.md](TODO.md): Windows version and other remaining work
- [docs/history/](docs/history/): design and plan notes for each version
