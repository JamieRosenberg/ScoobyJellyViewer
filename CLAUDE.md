# CLAUDE.md

ScoobyJellyViewer: a macOS launcher for scrcpy that shows the phone mirror and a virtual "second screen" in one Split View. Read `docs/architecture.md` before touching the Split View, process or sizing code. `TODO.md` is the work list (the Windows port is next).

## Layout
- `mac/launcher.js`: the app, in JXA (JavaScript for Automation). Run with `osascript -l JavaScript`.
- `mac/status.command`: the session window. It's bash 3.2 (macOS's `/bin/bash`), so no bash 4 features. It starts and stops scrcpy, and is bundled into the app.
- `mac/build.sh`: builds `~/Applications/ScoobyJellyViewer.app`. Rebuilding can reset the app's Accessibility grant.
- `assets/make-icon.py <mascot.png> <out-dir>` regenerates `assets/icon.png` (needs Pillow; the mascot art isn't in the repo).

## Check and test
- Syntax: `osacompile -l JavaScript -o /tmp/x.scpt mac/launcher.js` and `bash -n mac/status.command`.
- To test without clicking dialogs, append overrides to the launcher (later function declarations win) and run the result with `osascript -l JavaScript`:
  ```js
  function fail(m) { throw new Error('FAIL: ' + m) }
  function statusCommand() { return '<repo>/mac/status.command' }
  function run() { const mons = monitors(), m = mons.find(x => x.label.startsWith('DP'));
    const s = connect('USB', loadState());
    launch({connection:'USB', show:'Both', layout:'Full screen', quality:'Standard', options:[]}, s, m, mons, speed(s,'USB').line); }
  ```
- Check results with screenshots (`screencapture -x -D <n>`) and adb, e.g. phone power mode via `dumpsys SurfaceFlinger` or `settings get system screen_brightness`.

## Gotchas (each one cost time)
- scrcpy writes its file log **only on exit**, so never wait on log lines. "Started" = processes alive after 3 s.
- System Events reports **both scrcpy processes under one ID** and can't see borderless windows. Find windows by title (`Jelly`, `Jelly-desktop`).
- The Split View picker needs **real CoreGraphics clicks** and picks by position. Keep the target monitor free of other windows (including Terminal and T3) while testing.
- Start the second scrcpy instance **2 s after** the first (they race on the adb tunnel otherwise). `--stay-awake` and `--screen-off-timeout` go on the **first instance only**.
- Don't wrap launch tests in `timeout`: it kills the whole process group, scrcpy included. A `kill` from a sandboxed shell can silently fail; use `osascript -e 'do shell script "kill …"'`.
- Wi-Fi adb needs macOS **Local Network** permission for the app running adb, then `adb kill-server`.
- The user's shell is zsh: `$var` doesn't word-split in loops; use `${=var}`.

## Conventions
- Test phone: Unihertz Jelly Star (480×854, Android 16, USB 2.0); measurements are in `docs/benchmarks.md`.
- Keep the repo free of device serials, IPs, Wi-Fi names, home paths and any employer references. Commits go to the personal GitHub account (no-reply email).
