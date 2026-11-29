# scrcpy split screen Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans. Steps use checkbox (`- [ ]`) syntax.

**Goal:** One command puts the Jelly mirror (left) and a virtual second screen (right) edge to edge on the 1080p monitor.
**Architecture:** A POSIX sh script starts two scrcpy instances in the background with fixed borderless window geometry, then waits for both.
**Tech Stack:** sh, scrcpy 5.0.1, adb
**Spec:** `scrcpy-split-design.md`

## Global Constraints
- Monitor origin (scrcpy coordinates) x=1470 y=642; size 1920×1080.
- Mirror window 607×1080 at x=1470. Virtual display `1313x1080/200` at x=2077, `--no-audio`.
- Not a git repo: no commit steps.

## Review Focus
1. Phone unplugged or unauthorised: scrcpy prints its own error and exits. Acceptable, no extra handling.
2. Monitor rearranged in macOS settings: the windows land in the wrong place. A comment in the script says where the numbers come from.
3. Closing one window leaves the other open: acceptable; Ctrl-C in the terminal closes both.

---

### Task 1: `tools/jelly-split.sh`

**Files:** Create `tools/jelly-split.sh` (executable)

- [ ] **Step 1:** Write the script: two `scrcpy` lines with `--window-borderless --window-x --window-y --window-width --window-height --window-title`, each ending in `&`, then `wait`. Values from Global Constraints.
- [ ] **Step 2:** Run `sh -n tools/jelly-split.sh`. Expected: no output.
- [ ] **Step 3:** Run the script. Expected: `adb shell dumpsys display` lists a scrcpy virtual display at 1313×1080 with density 200, and a screen capture of `-R1470,642,1920,1080` shows both windows filling the monitor without gaps.
- [ ] **Step 4:** Note whether the launcher appears on the second screen; report it.
