// Split View tiling, ported from the old launcher. Every step here was found by testing; see docs/architecture.md.
import AppKit

private func mouse(_ type: CGEventType, _ x: Double, _ y: Double) {
    CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: CGPoint(x: x, y: y), mouseButton: .left)?.post(tap: .cghidEventTap)
}
// A real click; System Events' "click at" is ignored by the Split View picker.
func click(_ x: Double, _ y: Double) {
    for t in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] { mouse(t, x, y); Thread.sleep(forTimeInterval: 0.1) }
}
func drag(_ x1: Double, _ y: Double, _ x2: Double) {
    let ev = { (t: CGEventType, x: Double) in mouse(t, x, y); Thread.sleep(forTimeInterval: 0.03) }
    ev(.mouseMoved, x1); Thread.sleep(forTimeInterval: 0.2)
    ev(.leftMouseDown, x1); Thread.sleep(forTimeInterval: 0.2)
    for i in 1...20 { ev(.leftMouseDragged, x1 + (x2 - x1) * Double(i) / 20) }
    Thread.sleep(forTimeInterval: 0.2); ev(.leftMouseUp, x2)
}
func cmdKey(_ code: CGKeyCode) {  // e.g. 31 = o, scrcpy's MOD+o (screen off). MOD is left ⌘, so press the real key (55).
    for (key, down) in [(CGKeyCode(55), true), (code, true), (code, false), (CGKeyCode(55), false)] {
        let e = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: down)
        e?.flags = down || key != 55 ? .maskCommand : []; e?.post(tap: .cghidEventTap)
        Thread.sleep(forTimeInterval: 0.03)
    }
}

private func appleScript(_ src: String) throws {
    var err: NSDictionary?
    let run = { _ = NSAppleScript(source: src)?.executeAndReturnError(&err) }
    if Thread.isMainThread { run() } else { DispatchQueue.main.sync(execute: run) }  // NSAppleScript wants the main thread
    if let e = err {
        let n = e[NSAppleScript.errorNumber] as? Int ?? 0
        if n == -1743 { throw AppError(msg: "Split View needs permission to control System Events: allow it in System Settings › Privacy & Security › Automation, then press R.") }
        throw AppError(msg: e[NSAppleScript.errorMessage] as? String ?? "AppleScript error \(n)")
    }
}

// System Events lumps both scrcpy processes together, so find the mirror by its title, raise it, then use the
// frontmost process's menu (the lumped-together entry may have no menu bar).
private let tileScript = """
tell application "System Events"
  set found to false
  repeat 25 times
    repeat with pr in (processes whose name is "scrcpy")
      repeat with w in windows of pr
        if name of w is "Jelly" then
          perform action "AXRaise" of w
          set frontmost of pr to true
          set found to true
          exit repeat
        end if
      end repeat
      if found then exit repeat
    end repeat
    if found then exit repeat
    delay 0.2
  end repeat
  if not found then error "no window titled Jelly"
  delay 0.6
  tell (first process whose frontmost is true)
    click menu bar item "Window" of menu bar 1
    delay 0.3
    click menu item "Full Screen Tile" of menu 1 of menu bar item "Window" of menu bar 1
    delay 0.3
    click menu item "Left of Screen" of menu 1 of menu item "Full Screen Tile" of menu 1 of menu bar item "Window" of menu bar 1
  end tell
end tell
"""

func splitView(_ p: Layout, progress: (Int) -> Void = { _ in }) throws {
    if !AXIsProcessTrusted() {
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        throw AppError(msg: "Split View needs Accessibility: allow ScoobyJellyViewer in System Settings › Privacy & Security › Accessibility, then press R. The windows are open side by side for now.")
    }
    do { try appleScript(tileScript) } catch let e as AppError where e.msg.contains("Automation") { throw e } catch {
        try? appleScript("tell application \"System Events\" to key code 53")  // Escape any half-open menu, then retry once
        Thread.sleep(forTimeInterval: 1)
        do { try appleScript(tileScript) } catch let e as AppError { throw AppError(msg: "Split View menu step failed: \(e.msg)") }
    }
    Thread.sleep(forTimeInterval: 2)
    progress(1)
    let fr = p.fr
    click(Double(fr.minX + fr.width * 0.75), Double(fr.minY + fr.height * 0.45))  // scripts can't read the picker; our window's thumbnail sits here
    Thread.sleep(forTimeInterval: 1.5)
    progress(2)
    // No API sets the divider, so drag it like a person would.
    drag(Double(fr.minX + fr.width / 2), Double(fr.minY + fr.height / 2), Double(fr.minX) + p.mirrorW)
}
