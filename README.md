# ScoobyJellyViewer

ScoobyJellyViewer puts two Android views on one Mac monitor. The left pane mirrors the phone. The right pane is a separate Android display where you can open another app at desktop size. Both run through [scrcpy](https://github.com/Genymobile/scrcpy).

Built and tested with the Unihertz Jelly Star. The default mirror proportions and encoder limits are tuned for that phone.

<img src="assets/icon-app.png" width="128" alt="ScoobyJellyViewer icon: a spaniel on a round jellybean body, with a terminal-prompt badge">

```
┌──────────┬──────────────────────────────────┐
│  phone   │  second screen (virtual display) │
│  mirror  │  one big app at a time           │
│  (⅓)     │  (⅔)                             │
└──────────┴──────────────────────────────────┘
```

## Features

- Show either screen on its own, arrange both in ordinary windows, or pair them in macOS Split View.
- Save keyboard-driven setups for your connection, monitor, layout and quality. A link-speed check suggests a quality setting.
- See battery level, temperature and screen state while viewing. Dim the phone, take a screenshot or record the mirror from the viewer.
- Reconnect over USB or Wi-Fi after a drop. The viewer waits for the original device and gradually spaces out retries.

## Requirements

- Xcode Command Line Tools for the Swift compiler and macOS SDK.
- macOS 15 or later (needs the *Window › Full Screen Tile* menu). Developed on macOS 27.
- `scrcpy` 3.0 or later (developed with 5.0.1) and `adb`: `brew install scrcpy android-platform-tools`
- An Android phone with USB debugging on. Virtual displays need Android 10 or later; developed with Android 16.
- Optional: [Pillow](https://pypi.org/project/pillow/), only if you want to regenerate the icon.

## Install

Clone or download the repository. From its root, run the following commands.

```sh
cd mac
./make-cert.sh        # once: a local signing certificate so rebuilds keep the Accessibility permission
./build.sh            # builds ~/Applications/ScoobyJellyViewer.app
```
The first build asks for your login password to use the certificate: choose **Always Allow**. Launch the app from Spotlight ("Jelly"), Launchpad, the Dock, or with `open -a ScoobyJellyViewer`.

**First run:** macOS asks for **Accessibility** (to tile Split View) and to control **System Events**; allow both. For Wi-Fi it also asks for **Local Network**.

## Using it

1. Plug in the phone (or pick Wi-Fi; set up once over USB, it then works until the phone reboots).
2. Pick a setup with the keys: ↑↓ rows, ←→ values, space toggles an option, `1`–`9` saved setups, `s` save, `x` delete, `n` new. Press **Enter**.
3. In Split View, the viewer looks for a picker button named **Jelly-desktop**. If prompted, click that thumbnail yourself. The viewer verifies both panes before sizing them.
4. Use the phone from the Mac. The window lists the shortcuts (⌘ = left ⌘ or left ⌥ inside a Jelly window), for example ⌘O / ⌘⇧O to turn the phone screen off / on, ⌘H Home, ⌘B Back.
5. Press **q** to stop (or ⌘Q / close the app window). Everything closes and your brightness is restored.

### Viewer keys

| Key | Action |
|---|---|
| `t` | Retry Split View on the running pair |
| `R` (Shift+R) | Restart with the selected setup |
| `f` / `d` | Bring windows forward / toggle dimming |
| `p` / `r` | Save a screenshot / start or stop a mirror recording |
| `q` | Stop the session |

## Local files

Settings, the last Wi-Fi address, session logs and temporary session state live in `~/Library/Application Support/ScoobyJellyViewer/`. Screenshots go to the Desktop and clipboard. Recordings go to `~/Movies/ScoobyJellyViewer/`.

## Troubleshooting

| Symptom | Fix |
|---|---|
| Split View picked the wrong window | Choose Jelly-desktop in the picker. If another app was paired, exit that split and press **t** in the viewer to retry with the running windows. |
| "Split View needs Accessibility" | Allow ScoobyJellyViewer under System Settings › Privacy & Security › Accessibility, then press **t**. If it's already on but still asks, run `tccutil reset Accessibility local.scoobyjellyviewer` and allow it again. |
| Second screen stays black | The phone slept. The app keeps it awake; press **R** to restart the session. |
| Viewer shows “reconnecting…” | Reconnect the same phone. The viewer waits for two ready polls and backs off to 30 s. For Wi-Fi, it retries the previous address. If the address changed or the phone rebooted, plug in USB and press **R** after other adb jobs finish. |
| Wi-Fi: "No route to host" | Allow Local Network for the app. Finish other adb jobs before pressing **Enter** or **R** for Wi-Fi setup. This can restart the shared adb server. |
| Phone screen black but backlight on | That's a phone quirk with scrcpy's screen-off. Tick **Dim** too, or press **d**. |
| Secure apps show black | Apps that block screenshots (banking, passwords) can't be mirrored. Press ⌘⇧O and use the phone. |

## Docs

- [docs/architecture.md](docs/architecture.md): how it works, and the macOS/scrcpy quirks it works around
- [docs/benchmarks.md](docs/benchmarks.md): measured resolution, fps and bandwidth limits
- [TODO.md](TODO.md): Windows version and other remaining work
- [docs/history/](docs/history/): design and plan notes for each version
