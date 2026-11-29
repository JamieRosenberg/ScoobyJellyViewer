# ScoobyJellyViewer

A one-click Mac launcher for [scrcpy](https://github.com/Genymobile/scrcpy). It puts an Android phone's screen **and** a second, bigger phone "desktop" screen side by side on one monitor, in a single full-screen Split View. It was built for the tiny Unihertz Jelly Star, but works with any phone scrcpy supports.

<img src="assets/icon.png" width="128" alt="ScoobyJellyViewer icon: a spaniel's head on a round jellybean body">

```
┌──────────┬──────────────────────────────────┐
│  phone   │  second screen (virtual display) │
│  mirror  │  one big app at a time           │
│  (⅓)     │  (⅔)                             │
└──────────┴──────────────────────────────────┘
```

## Features
- **Pick-list launcher:** connection (USB / Wi-Fi), monitor, what to show (both / phone / second screen), layout (full-screen Split View / windows), quality and options. It remembers your last answers.
- **Templates:** save a setup by name, then launch it with one pick.
- **Full-screen Split View:** set up automatically, with the divider moved to the phone's width.
- **Session window** (a small Terminal window) showing live battery, temperature, screen state and connection, the scrcpy keyboard shortcuts, and keys to dim the phone or stop the session. Closing it ends the session.
- **Phone kept awake** while viewing (your timeout is restored afterwards). Optional **screen off** and **dim** for battery.
- **Quick speed check** at launch that recommends a quality level.

## Requirements
- macOS 15 or later (needs the *Window › Full Screen Tile* menu). Developed on macOS 27.
- `scrcpy` 3.0 or later (developed with 5.0.1) and `adb`: `brew install scrcpy android-platform-tools`
- An Android phone with USB debugging on. Virtual displays need Android 10 or later; developed with Android 16.
- Optional: [Pillow](https://pypi.org/project/pillow/), only if you want to regenerate the icon.

## Install
```sh
cd scoobyjellyviewer/mac
./build.sh            # builds ~/Applications/ScoobyJellyViewer.app
```
Launch it from Spotlight ("Scooby"), Launchpad, the Dock, or with `open -a ScoobyJellyViewer`.

**First run:** macOS asks for **Accessibility** (needed to tile Split View) and to control **System Events**; allow both. For Wi-Fi it also asks for **Local Network**. Rebuilding the app can reset the Accessibility grant.

## Using it
1. Plug in the phone (or pick Wi-Fi; set up once over USB, it then works until the phone reboots).
2. Answer the pick-lists, or pick a saved template. Tick **Save as template…** in the last list to save one.
3. **Keep other apps' windows off the target monitor** in Split View mode. The launcher picks the second screen from macOS's window picker by position.
4. Use the phone from the Mac. The session window lists the shortcuts (⌘ = left ⌘ or left ⌥ inside a Jelly window), for example ⌘O / ⌘⇧O to turn the phone screen off / on, ⌘H Home, ⌘B Back.
5. Press **q** in the session window (or close it, or ⌘Q a Jelly window) to stop. Everything closes and your brightness is restored.

## Troubleshooting
| Symptom | Fix |
|---|---|
| Split View picked the wrong window | Move other windows off that monitor and launch again, or click "Jelly-desktop" in the picker yourself. |
| "Couldn't switch to Split View" | Allow ScoobyJellyViewer under System Settings › Privacy & Security › Accessibility. |
| Second screen stays black | The phone slept. The launcher keeps it awake, so relaunch if it happened before this was added. |
| Wi-Fi: "No route to host" | Allow Local Network for the app, then `adb kill-server`. |
| Phone screen black but backlight on | That's a phone quirk with scrcpy's screen-off. Tick **Dim** too, or press **d** in the session window. |
| Secure apps show black | Apps that block screenshots (banking, passwords) can't be mirrored. Press ⌘⇧O and use the phone. |

## Docs
- [docs/architecture.md](docs/architecture.md): how it works, and the macOS/scrcpy quirks it works around
- [docs/benchmarks.md](docs/benchmarks.md): measured resolution, fps and bandwidth limits
- [TODO.md](TODO.md): Windows version and other remaining work
- [docs/history/](docs/history/): original design and plan notes
