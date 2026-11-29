# scrcpy split screen: design (short)

**Intent:** Use the Jelly from the Mac on one 16:9 monitor. The left window mirrors the phone. The right window is a second phone screen (virtual display) for one big app at a time.

**Goals:** One command; the same layout every time; no black bars.
**Non-goals (for now):** real desktop mode (taskbar, floating windows); a full-screen Space or Split View (approach C, later); a Windows version; a menu.
**Target:** the 1080p monitor ("DP"). The Mac's own screen comes later, with different numbers.

**Approaches**
- **A. Script places borderless windows (picked).** Same layout on every run. It's a normal desktop, not a full-screen Space.
- B. macOS Split View: tiled by hand each time, can't be automated, and the divider can leave black bars.
- C. A, plus the virtual screen sized to a Split View pane. Saved for later.

**Facts found**
- Phone screen 480×854, Android 16; scrcpy 5.0.1 on the Mac.
- The DP monitor is 1920×1080 at 1× scaling. Its top-left corner is at x=1470, y=642 in scrcpy's coordinates. (macOS reports y=-766 from the bottom of the built-in screen; flipped against the built-in screen's height of 956.)
- macOS reserves no space for a menu bar or Dock on DP (its usable area is the whole 1920×1080). The catch about the menu bar probably doesn't apply. Check by eye.

**Design:** `tools/jelly-split.sh`
- Window 1: phone mirror, borderless, at (1470, 642), 607×1080 (480×854 scaled to full height). It plays the phone's audio.
- Window 2: `--new-display=1313x1080/200`, borderless, at (2077, 642), 1313×1080, `--no-audio`. (Only one scrcpy window can capture audio.)
- Both windows run in the background, and the script waits for them. Ctrl-C closes both.

**My calls (change any):**
- Density **200** on the second screen: text is fairly large at desk distance, and apps get a tablet-width layout. 160 fits more on screen; 240 makes text bigger.
- The script lives in `tools/`, next to the debloat script.

**Result (2026-11-29):** It works. The stock launcher (`SecondaryDisplayLauncher`) appears on the second screen. scrcpy rounds the virtual display to 1312 wide, which leaves a 1 px gap that you can't see. Starting both windows at the same moment made one fail, so the second now starts 2 s later. The macOS menu bar and Dock hide automatically on DP and slide over the windows when shown.
