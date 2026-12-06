// Split View tiling, ported from the old launcher. Every step here was found by testing; see docs/architecture.md.
import AppKit

private func mouse(_ type: CGEventType, _ x: Double, _ y: Double) {
    CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: CGPoint(x: x, y: y), mouseButton: .left)?.post(tap: .cghidEventTap)
}
func drag(_ x1: Double, _ y: Double, _ x2: Double) {
    let ev = { (t: CGEventType, x: Double) in mouse(t, x, y); Thread.sleep(forTimeInterval: 0.03) }
    ev(.mouseMoved, x1); Thread.sleep(forTimeInterval: 0.2)
    ev(.leftMouseDown, x1); Thread.sleep(forTimeInterval: 0.2)
    // Finish in small increments so a coalesced final movement costs less distance.
    for i in 1...20 {
        let remaining = Double(20 - i) / 20
        ev(.leftMouseDragged, x2 + (x1 - x2) * remaining * remaining)
    }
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
        if n == -1743 { throw AppError(msg: "Split View needs permission to control System Events: allow it in System Settings › Privacy & Security › Automation, then press t.") }
        throw AppError(msg: e[NSAppleScript.errorMessage] as? String ?? "AppleScript error \(n)")
    }
}

// System Events lumps both scrcpy processes together, so find the mirror by its title, raise it, then use the
// frontmost process's menu (the lumped-together entry may have no menu bar).
private func tileScript(pid: pid_t) -> String { """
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
    if unix id is not \(pid) then error "Mirror lost focus before tiling"
    click menu bar item "Window" of menu bar 1
    delay 0.3
    click menu item "Full Screen Tile" of menu 1 of menu bar item "Window" of menu bar 1
    delay 0.3
    click menu item "Left of Screen" of menu 1 of menu item "Full Screen Tile" of menu 1 of menu bar item "Window" of menu bar 1
  end tell
end tell
""" }

private func axValue(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
    return value
}

// Picker accessibility varies between macOS releases. Only press a uniquely named
// button in the target pane; the user can choose the thumbnail when it is opaque.
private func pressDesktopThumbnail(in pane: CGRect) -> Bool {
    guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return false }
    var pending = [AXUIElementCreateApplication(dock.processIdentifier)]
    var visited = Set<AXUIElement>(), match: AXUIElement?
    while let element = pending.popLast() {
        guard visited.insert(element).inserted else { continue }
        if visited.count > 512 { return false }
        if axValue(element, kAXRoleAttribute) as? String == kAXButtonRole,
           [kAXTitleAttribute, kAXDescriptionAttribute].contains(where: { axValue(element, $0) as? String == "Jelly-desktop" }),
           let point = axValue(element, kAXPositionAttribute), CFGetTypeID(point) == AXValueGetTypeID(),
           let size = axValue(element, kAXSizeAttribute), CFGetTypeID(size) == AXValueGetTypeID() {
            var origin = CGPoint.zero, extent = CGSize.zero
            if AXValueGetValue(point as! AXValue, .cgPoint, &origin),
               AXValueGetValue(size as! AXValue, .cgSize, &extent),
               extent.width > 0, extent.height > 0, pane.contains(CGRect(origin: origin, size: extent)) {
                if match != nil { return false }
                match = element
            }
        }
        pending += axValue(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
    }
    guard let button = match else { return false }
    return AXUIElementPerformAction(button, kAXPressAction as CFString) == .success
}

private func fullScreen(pid: pid_t, title: String) -> Bool {
    let app = AXUIElementCreateApplication(pid)
    let windows = axValue(app, kAXWindowsAttribute) as? [AXUIElement] ?? []
    guard let w = windows.first(where: { axValue($0, kAXTitleAttribute) as? String == title }) else { return false }
    return axValue(w, "AXFullScreen") as? Bool == true
}

// macOS lists separate title-bar and divider strips under the same PID as a pane.
struct PaneWindows {
    var frames: [CGRect] = []

    var content: CGRect? { frames.max { $0.width * $0.height < $1.width * $1.height } }

    func hasDivider(at x: CGFloat, screen: CGRect) -> Bool {
        frames.contains {
            $0.width > 0 && $0.width <= 16 && $0.minX <= x && x <= $0.maxX &&
            abs($0.minY - screen.minY) <= 2 && abs($0.maxY - screen.maxY) <= 2
        }
    }
}

private func visiblePanes(_ ids: [pid_t]) -> [pid_t: PaneWindows] {
    let rows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    var panes: [pid_t: PaneWindows] = [:]
    for row in rows {
        guard row[kCGWindowLayer as String] as? Int == 0,
              let pid = row[kCGWindowOwnerPID as String] as? pid_t, ids.contains(pid),
              let bounds = row[kCGWindowBounds as String] as? NSDictionary,
              let frame = CGRect(dictionaryRepresentation: bounds) else { continue }
        panes[pid, default: PaneWindows()].frames.append(frame)
    }
    return panes
}

func splitDivider(left: CGRect, right: CGRect, screen: CGRect) -> CGFloat? {
    let gap = right.minX - left.maxX
    guard abs(left.minX - screen.minX) <= 12, abs(right.maxX - screen.maxX) <= 12,
          (-2...16).contains(gap),
          [left, right].allSatisfy({ abs($0.maxY - screen.maxY) <= 12 && abs($0.minY - screen.minY) <= 48 }) else { return nil }
    return (left.maxX + right.minX) / 2
}

struct SplitPosition {
    let center: CGFloat, mirrorWidth: CGFloat

    func adjustment(to desiredWidth: CGFloat) -> CGFloat {
        let delta = desiredWidth - mirrorWidth
        return abs(delta) <= 12 ? 0 : delta
    }
}

// Each gesture starts from a fresh measurement of the confirmed pair.
func resizeSplit(to target: CGFloat, measure: () throws -> SplitPosition,
                 move: (CGFloat, CGFloat) -> Void) throws {
    var position = try measure()
    for attempt in 1...3 {
        let delta = position.adjustment(to: target)
        if delta == 0 { return }
        move(position.center, position.center + delta)
        let next = try measure()
        if next.adjustment(to: target) == 0 { return }
        let progress = abs(delta) - abs(target - next.mirrorWidth)
        position = next
        // Allow a second grab if the first didn't take. Stop if it stalls again.
        if attempt >= 2 && progress < 1 { break }
    }
    throw AppError(msg: "Split View is paired. Mirror settled at \(Int(position.mirrorWidth)) pt (requested \(Int(target)) pt). Press t to adjust again.")
}

func splitView(_ session: Session, active: () -> Bool, progress: (Int) -> Void) throws {
    guard AXIsProcessTrusted() else { throw AppError(msg: "Allow ScoobyJellyViewer in Privacy & Security › Accessibility, then press t to retry Split View.") }
    let ids = session.pids, p = session.layout
    guard ids.count == 2 else { throw AppError(msg: "Split View needs both Jelly windows.") }
    func checkSession() throws {
        guard active() && session.alive else { throw AppError(msg: "Split View session ended.") }
    }
    func wait(_ seconds: Double, until ready: () -> Bool) throws -> Bool {
        let end = ProcessInfo.processInfo.systemUptime + seconds
        repeat {
            try checkSession()
            if ready() { return true }
            Thread.sleep(forTimeInterval: 0.2)
        } while ProcessInfo.processInfo.systemUptime < end
        return false
    }
    let fr = p.fr
    func leftReady() -> Bool {
        guard fullScreen(pid: ids[0], title: "Jelly"), let left = visiblePanes(ids)[ids[0]]?.content else { return false }
        return abs(left.minX - fr.minX) <= 12 && left.maxX < fr.maxX - 40 && abs(left.maxY - fr.maxY) <= 12
    }
    func divider() -> SplitPosition? {
        let panes = visiblePanes(ids)
        guard let mirror = panes[ids[0]], let desktop = panes[ids[1]],
              let left = mirror.content, let right = desktop.content,
              let x = splitDivider(left: left, right: right, screen: fr) else { return nil }
        let position = SplitPosition(center: x, mirrorWidth: left.width)
        if mirror.hasDivider(at: x, screen: fr) || desktop.hasDivider(at: x, screen: fr) { return position }
        guard fullScreen(pid: ids[0], title: "Jelly"), fullScreen(pid: ids[1], title: "Jelly-desktop") else { return nil }
        return position
    }
    func mouseIdle() -> Bool {
        !CGEventSource.buttonState(.combinedSessionState, button: .left) &&
        [CGEventType.mouseMoved, .leftMouseDragged, .leftMouseUp].allSatisfy {
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) > 1
        }
    }

    try checkSession()
    let entering = divider() == nil && !fullScreen(pid: ids[0], title: "Jelly")
    if entering {
        do { try appleScript(tileScript(pid: ids[0])) }
        catch let error as AppError {
            guard !error.msg.contains("Automation") else { throw error }
            try checkSession()
            if !fullScreen(pid: ids[0], title: "Jelly") {
                // Dismiss a partially opened menu only while the mirror owns it.
                try appleScript("""
                tell application "System Events"
                  if (unix id of first process whose frontmost is true) is \(ids[0]) then key code 53
                end tell
                """)
                Thread.sleep(forTimeInterval: 0.5)
                try checkSession()
                try appleScript(tileScript(pid: ids[0]))
            }
        }
    }
    progress(1)
    if divider() == nil {
        // A manual selection may finish while the picker is animating.
        if entering, try wait(2, until: leftReady), divider() == nil, mouseIdle() {
            let rightHalf = CGRect(x: fr.midX, y: fr.minY, width: fr.width / 2, height: fr.height)
            if pressDesktopThumbnail(in: rightHalf) { _ = try wait(2, until: { divider() != nil }) }
        }
        if divider() == nil {
            progress(3)
            guard try wait(30, until: { divider() != nil }) else {
                throw AppError(msg: "Choose Jelly-desktop in the Split View picker, then press t in the viewer to finish sizing.")
            }
        }
    }
    progress(2)
    try resizeSplit(to: p.mirrorW, measure: {
        var last: SplitPosition?, stable = 0
        let ready = try wait(5) {
            guard mouseIdle(), let sample = divider() else { stable = 0; last = nil; return false }
            if let prior = last, abs(sample.center - prior.center) <= 1,
               abs(sample.mirrorWidth - prior.mirrorWidth) <= 1 { stable += 1 } else { stable = 0 }
            last = sample
            return stable >= 2
        }
        guard ready, let position = last else {
            throw AppError(msg: "Couldn’t measure a settled divider. Leave the split visible, release the mouse and press t.")
        }
        return position
    }, move: { start, end in drag(start, fr.midY, end) })
}
