# CLAUDE.md

ScoobyJellyViewer: a macOS app for scrcpy that shows the phone mirror and a virtual "second screen" in one Split View. Read `docs/architecture.md` before touching the Split View, process or sizing code. `TODO.md` is the work list (the Windows port is next).

## Layout
- `mac/app/*.swift`: the app (Swift + AppKit, one keyboard-driven window drawn like a TUI). See `docs/architecture.md` for what each file does.
- `mac/build.sh`: compiles with `swiftc` and installs `~/Applications/ScoobyJellyViewer.app`. It signs with the "ScoobyJellyViewer Local" keychain certificate (made once by `mac/make-cert.sh`; the first signing asks for the login password, answer **Always Allow**) so rebuilds keep the Accessibility grant. Without it, ad hoc signing resets the grant every build; a stale grant shows as "on" in System Settings but doesn't work: `tccutil reset Accessibility local.scoobyjellyviewer`.
- `assets/make-icon.py <mascot.png> <out-dir>` regenerates `assets/icon.png` (needs Pillow; the mascot art isn't in the repo). `assets/make-mode-icons.py assets/icon.png assets` makes the badged window icons.

## Check and test
- Compile + logic check: `swiftc -swift-version 5 -O mac/app/*.swift -o /tmp/sjv && /tmp/sjv --selftest` (prints `selftest ok`).
- Real run: `sh mac/build.sh`, open the app, press Enter. Errors show in red under the header; scrcpy logs are in `~/Library/Application Support/ScoobyJellyViewer/`.
- Check results with screenshots (`screencapture -x -D <n>`) and adb, e.g. phone power mode via `dumpsys SurfaceFlinger` or `settings get system screen_brightness`.

## Gotchas (each one cost time)
- scrcpy writes its file log **only on exit**, so never wait on log lines. "Started" = processes alive after 3 s.
- System Events reports **both scrcpy processes under one ID** and can't see borderless windows. Find windows by title (`Jelly`, `Jelly-desktop`).
- The Split View picker needs **real CoreGraphics clicks** and picks by position. Keep the target monitor free of other windows (including T3 and System Settings) while testing.
- The phone's hardware encoder takes **two streams max**; recording runs on the software encoder.
- Start the second scrcpy instance **2 s after** the first (they race on the adb tunnel otherwise). `--stay-awake` and `--screen-off-timeout` go on the **first instance only**.
- Don't wrap launch tests in `timeout`: it kills the whole process group, scrcpy included. A `kill` from a sandboxed shell can silently fail; use `osascript -e 'do shell script "kill …"'`.
- Wi-Fi adb needs macOS **Local Network** permission for the app running adb, then `adb kill-server`.
- The user's shell is zsh: `$var` doesn't word-split in loops; use `${=var}`.

## Conventions
- Test phone: Unihertz Jelly Star (480×854, Android 16, USB 2.0); measurements are in `docs/benchmarks.md`.
- Keep the repo free of device serials, IPs, Wi-Fi names, home paths and any employer references. Commits go to the personal GitHub account (no-reply email).
