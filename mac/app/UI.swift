// The one window: setup rows on top, live status below, drawn as monospaced coloured text like a terminal screen.
import AppKit

private func hex(_ v: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
}
private struct Pal { let bg, fg, dim, acc, ok, warn, bad: NSColor }
private let DARK = Pal(bg: hex(0x1d1b19), fg: hex(0xefe6d8), dim: hex(0x8a8178), acc: hex(0xef7a33), ok: hex(0x86c46f), warn: hex(0xe3b341), bad: hex(0xef6a5f))
private let LIGHT = Pal(bg: hex(0xfbf5ec), fg: hex(0x2a2623), dim: hex(0x93887c), acc: hex(0xc4540f), ok: hex(0x3d8a3a), warn: hex(0xa87508), bad: hex(0xc0392b))

private let SHORTCUTS = """
⌘O / ⌘⇧O  phone screen off / on        ⌘P  power
⌘H Home   ⌘B Back   ⌘S Apps   ⌘N / ⌘⇧N  notifications
⌘↑ / ⌘↓  volume      ⌘R  rotate phone      ⌘Q  quit
⌘C / ⌘X  copy / cut on phone     ⌘V  paste Mac → phone
⌘⇧V  type Mac clipboard (for fields that block paste)
⌘G  pixel-perfect     ⌘Z / ⌘⇧Z  pause / resume video
⌘K  phone keyboard layout (keyboard mode)
Right-click Back · Middle-click Home · Ctrl-drag zoom
Drop an .apk on a window to install it
"""
private let W = 68  // text width in columns

final class KeyView: NSView {
    weak var ui: UI?
    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with e: NSEvent) { ui?.key(e) }
}

// Monospaced attributed-text builder.
private final class Screen {
    let s = NSMutableAttributedString(), p: Pal
    let font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular), bold = NSFont.monospacedSystemFont(ofSize: 13, weight: .bold)
    var col = 0
    init(_ p: Pal) { self.p = p }
    @discardableResult func t(_ str: String, _ c: NSColor? = nil, b: Bool = false, bg: NSColor? = nil, u: Bool = false) -> Screen {
        var a: [NSAttributedString.Key: Any] = [.font: b ? bold : font, .foregroundColor: c ?? p.fg]
        if let bg = bg { a[.backgroundColor] = bg }
        if u { a[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        s.append(NSAttributedString(string: str, attributes: a)); col += str.count
        return self
    }
    func pad(to n: Int) { if col < n { t(String(repeating: " ", count: n - col)) } }
    func nl() { t("\n"); col = 0 }
    func rule() { t(String(repeating: "─", count: W), p.dim.withAlphaComponent(0.4)); nl() }
    func key(_ k: String, _ label: String) { t(k, p.acc, b: true); t(" " + label + "   ") }
}

private let SHOW = [("Both", "Both"), ("Phone only", "Phone"), ("Second screen only", "Desktop")]
private let OPTS = [(OPT_DIM, "Dim"), (OPT_OFF, "Screen off"), (OPT_KB, "Keyboard")]
private enum Row: Int, CaseIterable { case setup, connect, monitor, show, layout, quality, options }
private enum Mode { case normal, naming(String), deleting }

final class UI: NSObject, NSWindowDelegate {
    let win: NSWindow, view = KeyView(), label = NSTextField(labelWithString: ""), hud = Hud()
    var st = AppState.load(), mons = monitors()
    var cur = Setup(), sel: Int?
    private var row = Row.setup, optCur = 0, mode = Mode.normal
    var session: Session?, running: Setup?, status: PhoneStatus?
    var speed: Speed?, speedKind = ""
    var busy = false, phase: String?, reconnect: Session?, polling = false
    var gen = 0  // bumped by stop; a launch that sees a newer gen undoes itself
    var msg: (String, Bool)?, flash: String?  // (text, isError); flash = short note on the key bar
    let menuBar = Double(NSStatusBar.system.thickness)
    private var ticks = 0

    private var retryDelay = 3, nextRetry = 0, seenOnce = false

    private func retryFailed() {
        seenOnce = false
        nextRetry = ticks + retryDelay
        retryDelay = min(30, retryDelay * 2)
    }

    override init() {
        win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400), styleMask: [.titled, .closable, .miniaturizable],
                       backing: .buffered, defer: false)
        super.init()
        win.title = "ScoobyJellyViewer"; win.titlebarAppearsTransparent = true; win.delegate = self
        win.isReleasedWhenClosed = false
        view.ui = self; win.contentView = view
        label.maximumNumberOfLines = 0; label.usesSingleLineMode = false; label.lineBreakMode = .byClipping
        view.addSubview(label)
        if let i = st.templates.firstIndex(where: { $0.name == st.last }) { pick(i) } else { cur = st.answers; fixMonitor() }
        render(); win.center(); win.makeKeyAndOrderFront(nil); win.makeFirstResponder(view)
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        DispatchQueue.global().async {
            Session.cleanupLeftover()
            guard let u = usbSerial() else { return }
            let sp = speedCheck(serial: u, kind: "USB")
            DispatchQueue.main.async { if self.speed == nil { self.speed = sp; self.speedKind = "USB"; self.render() } }
        }
    }

    func windowWillClose(_ n: Notification) { NSApp.terminate(nil) }

    // MARK: setup editing
    func fixMonitor() { if !mons.contains(where: { $0.label == cur.monitor }), let m = mons.first { cur.monitor = m.label } }
    func pick(_ i: Int) { sel = i; cur = st.templates[i]; fixMonitor() }
    var edited: Bool { sel.map { cur.unnamed != st.templates[$0].unnamed } ?? false }
    var monitor: Monitor? { mons.first { $0.label == cur.monitor } ?? mons.first }
    var rec: String? { speed != nil && speedKind == cur.connection ? recommend(mbs: speed!.mbs, ping: speed!.ping, scale: monitor?.scale ?? 1) : nil }

    private func cycle(_ dir: Int) {
        func step(_ list: [String], _ v: String) -> String { let i = list.firstIndex(of: v) ?? 0; return list[(i + dir + list.count) % list.count] }
        switch row {
        case .setup:
            let n = st.templates.count; if n == 0 { return }
            let i = ((sel ?? (dir > 0 ? -1 : n)) + dir + n) % n; pick(i)
        case .connect: cur.connection = step(["USB", "Wi-Fi"], cur.connection)
        case .monitor: cur.monitor = step(mons.map { $0.label }, cur.monitor)
        case .show: cur.show = step(SHOW.map { $0.0 }, cur.show)
        case .layout: cur.layout = step(["Full screen", "Windows"], cur.layout)
        case .quality: cur.quality = step(["Standard", "High"], cur.quality)
        case .options: optCur = (optCur + dir + OPTS.count) % OPTS.count
        }
    }

    func key(_ e: NSEvent) {
        let c = e.characters ?? ""
        flash = nil
        switch mode {
        case .naming(var name):
            switch e.keyCode {
            case 53: mode = .normal
            case 36, 76: save(name.trimmingCharacters(in: .whitespaces)); mode = .normal
            case 51: name = String(name.dropLast()); mode = .naming(name)
            default: if !c.isEmpty, c.unicodeScalars.allSatisfy({ $0.value >= 32 && $0.value != 127 && !(0xF700...0xF8FF).contains($0.value) }) { mode = .naming(name + c) }
            }
            return render()
        case .deleting:
            if c == "y", let i = sel { st.templates.remove(at: i); sel = nil; if st.last != nil && !st.templates.contains(where: { $0.name == st.last }) { st.last = nil }; st.save() }
            mode = .normal; return render()
        case .normal: break
        }
        switch e.keyCode {
        case 126: row = Row(rawValue: (row.rawValue + Row.allCases.count - 1) % Row.allCases.count)!
        case 125: row = Row(rawValue: (row.rawValue + 1) % Row.allCases.count)!
        case 123: cycle(-1)
        case 124: cycle(1)
        case 49: if row == .options { toggle(OPTS[optCur].0) }
        case 36, 76: launch(cur)
        default:
            switch c {
            case "1"..."9": if let i = Int(c), i <= st.templates.count { pick(i - 1) }
            case "n": sel = nil; cur = st.answers; cur.name = nil; fixMonitor()
            case "s": mode = .naming(sel.flatMap { st.templates[$0].name } ?? "")
            case "x": if sel != nil { mode = .deleting }
            case "d": if let s = session { DispatchQueue.global().async { s.toggleDim(); DispatchQueue.main.async { self.render() } } }
            case "f": front()
            case "p": screenshot()
            case "r": record()
            case "t": retrySplitView()
            case "R": if session != nil || reconnect != nil { launch(cur) }
            case "q": stopSession()
            default: return
            }
        }
        render()
    }

    private func toggle(_ o: String) { if let i = cur.options.firstIndex(of: o) { cur.options.remove(at: i) } else { cur.options.append(o) } }

    private func save(_ name: String) {
        guard !name.isEmpty else { return }
        var t = cur; t.name = name
        if let i = st.templates.firstIndex(where: { $0.name == name }) { st.templates[i] = t; sel = i } else { st.templates.append(t); sel = st.templates.count - 1 }
        st.last = name; st.save(); flash = "saved “\(name)”"
    }

    // MARK: session control
    func launch(_ s: Setup, reconnectSerial: String? = nil) {
        if !busy { mons = monitors(); fixMonitor() }  // docked/undocked since the app opened?
        guard !busy, let mon = mons.first(where: { $0.label == s.monitor }) ?? mons.first else { return }
        let isReconnect = reconnectSerial != nil
        busy = true; msg = nil; phase = isReconnect ? "reconnecting…" : "starting…"
        if !isReconnect {
            reconnect = nil
            st.answers = s.unnamed; st.last = sel.flatMap { st.templates[$0].name } ?? st.last; st.save()
        }
        let old = session; session = nil; status = nil
        var stc = st, sp = speed, kind = speedKind
        let g = gen
        let menuBar = self.menuBar, onTarget = mon.full.contains(topLeft()), other = mons.first { $0.label != mon.label }
        let tile = s.show == "Both" && s.layout == "Full screen", hudMon = other ?? mon  // another monitor keeps it out of the picker's way
        let steps = ["connect", "start windows"] + (tile ? ["tile", "pick screen", "divider"] : [])
        if tile && !AXIsProcessTrusted() { UI.askAccessibility() }  // say so now, not after the windows open
        let step = { (i: Int) in DispatchQueue.main.async {
            if self.gen == g { self.phase = steps[min(i, steps.count - 1)] + "…"; self.hud.show(on: hudMon, steps: steps, step: i); self.render() } } }
        step(0)
        DispatchQueue.global().async {
            old?.stop()
            do {
                let serial = try reconnectSerial ?? connect(s.connection, &stc)
                if !isReconnect && (sp == nil || kind != s.connection) { sp = speedCheck(serial: serial, kind: s.connection); kind = s.connection }
                step(1)
                let p = layoutPlan(s, mon, menuBar: menuBar)
                let ses = Session(setup: s, serial: serial, layout: p, monName: String(mon.label.split(separator: " — ")[0]))
                try ses.start()
                var cancelled = false
                DispatchQueue.main.sync { cancelled = self.gen != g }
                if cancelled { ses.stop(); DispatchQueue.main.async { self.hud.hide(success: nil); self.busy = false; self.phase = nil; self.render() }; return }
                DispatchQueue.main.sync {
                    self.session = ses; self.running = s; self.reconnect = nil; self.speed = sp; self.speedKind = kind
                    self.st.wifiIp = stc.wifiIp; self.st.save()
                    // Keep our window off the target monitor (and out of the Split View picker).
                    if onTarget { if let o = other { self.moveTo(o) } else if tile { self.win.orderOut(nil) } }
                    self.render()
                }
                var tileErr: String?
                if tile {
                    step(2)
                    do { try self.tileSession(ses, hudMon: hudMon, step: { step(2 + $0) }) } catch let e as AppError { tileErr = e.msg } catch { tileErr = "\(error)" }
                    // The tiling clicks reach the phone as taps and wake its screen; scrcpy's MOD+o turns it off again.
                    var stopped = false
                    DispatchQueue.main.sync { stopped = self.gen != g }
                    if !stopped && tileErr == nil && s.options.contains(OPT_OFF) { Thread.sleep(forTimeInterval: 1); cmdKey(31) }
                }
                DispatchQueue.main.async {
                    self.hud.hide(success: tileErr == nil); self.busy = false; self.phase = nil
                    if let t = tileErr { self.msg = (t, true) }
                    if !self.win.isVisible { self.win.orderFrontRegardless() }
                    self.render()
                }
            } catch {
                DispatchQueue.main.async {
                    self.hud.hide(success: self.gen == g ? false : nil); self.busy = false; self.phase = nil
                    if self.gen != g { /* stopped meanwhile */ } else if isReconnect { self.retryFailed() } else { self.msg = ((error as? AppError)?.msg ?? "\(error)", true) }
                    self.render()
                }
            }
        }
    }

    private func tileSession(_ s: Session, hudMon: Monitor, step: (Int) -> Void) throws {
        try splitView(s, active: { DispatchQueue.main.sync { self.session === s } }) { i in
            if i == 3 {
                DispatchQueue.main.async {
                    guard self.session === s else { return }
                    self.phase = "Click Jelly-desktop to finish pairing"
                    self.hud.show(on: hudMon, steps: [], step: 0, instruction: self.phase)
                    self.render()
                }
            } else { step(i) }
        }
    }

    private func retrySplitView() {
        guard !busy, let s = session, s.setup.show == "Both", s.setup.layout == "Full screen" else { return }
        let screens = monitors()
        guard let mon = screens.first(where: { $0.full == s.layout.fr }) else {
            msg = ("The session display moved. Restart with R to choose the new layout.", true); return
        }
        let other = screens.first { $0.full != mon.full }, hudMon = other ?? mon
        if mon.full.contains(topLeft()) { if let o = other { moveTo(o) } else { win.orderOut(nil) } }
        busy = true; msg = nil; phase = "tiling…"
        DispatchQueue.global().async {
            let result = Result {
                try self.tileSession(s, hudMon: hudMon) { i in
                    DispatchQueue.main.async {
                        guard self.session === s else { return }
                        let steps = ["tile", "pick screen", "divider"]
                        self.phase = steps[i] + "…"
                        self.hud.show(on: hudMon, steps: steps, step: i); self.render()
                    }
                }
            }
            DispatchQueue.main.async {
                if !self.win.isVisible { self.win.orderFrontRegardless() }
                guard self.session === s else { self.hud.hide(success: nil); return }
                self.busy = false; self.phase = nil
                if case .failure(let e) = result { self.msg = ((e as? AppError)?.msg ?? e.localizedDescription, true) }
                self.hud.hide(success: self.msg == nil); self.render()
            }
        }
    }

    private static var askedAX = false
    static func askAccessibility() {
        if askedAX { return }; askedAX = true
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    }

    func stopSession() {
        reconnect = nil; gen += 1
        if busy && session == nil { phase = "stopping…"; return }  // a launch in progress sees the new gen and undoes itself
        guard let s = session else { return }
        session = nil; running = nil; status = nil; phase = "stopping…"; busy = true
        DispatchQueue.global().async { s.stop(); DispatchQueue.main.async { self.busy = false; self.phase = nil; self.render() } }
    }

    private func front() {
        guard let s = session else { return }
        for pid in s.pids.reversed() { NSRunningApplication(processIdentifier: pid)?.activate() }
    }

    private func screenshot() {
        let serial = session?.serial ?? usbSerial()
        guard let serial = serial else { msg = ("No phone connected for a screenshot.", true); return }
        flash = "taking screenshot…"
        DispatchQueue.global().async {
            let s = self.session ?? Session(setup: self.cur, serial: serial, layout: layoutPlan(self.cur, self.mons[0], menuBar: 0), monName: "")
            let r = Result { try s.screenshot() }
            DispatchQueue.main.async {
                switch r {
                case .success(let p): self.flash = "saved \((p as NSString).lastPathComponent) to Desktop + clipboard"
                case .failure(let e): self.msg = ((e as? AppError)?.msg ?? "\(e)", true)
                }
                self.render()
            }
        }
    }

    private func record() {
        guard let s = session else { return }
        let on = s.recorder != nil
        flash = on ? "saving recording…" : "starting recording…"
        DispatchQueue.global().async {
            var err: String?
            if on { s.stopRecording() } else { do { try s.startRecording() } catch { err = (error as? AppError)?.msg ?? "Recording failed: \(error)" } }
            DispatchQueue.main.async {
                if let e = err { self.msg = (e, true) }
                self.flash = on ? "saved \((s.recPath as NSString).lastPathComponent) in Movies/ScoobyJellyViewer" : nil
                self.render()
            }
        }
    }

    // Every second: redraw (uptime, REC timer). Every 3 s: poll the phone, notice dropped sessions, retry reconnects.
    private func tick() {
        ticks += 1
        if ticks % 3 == 0 && !busy && !polling {
            if let s = session {
                polling = true
                DispatchQueue.global().async {
                    let alive = s.alive, present = adbDevices().contains(s.serial), stat = alive ? s.poll() : nil
                    if !alive { s.stop() }
                    DispatchQueue.main.async {
                        self.polling = false
                        guard self.session === s else { return }
                        if alive { self.status = stat }
                        else if present { self.session = nil; self.running = nil; self.status = nil; self.msg = ("Session ended (a Jelly window was closed).", false) }
                        else {
                            self.reconnect = s; self.session = nil; self.status = nil
                            self.retryDelay = 3; self.nextRetry = self.ticks + 3; self.seenOnce = false
                        }
                        self.render()
                    }
                }
            } else if let r = reconnect, ticks >= nextRetry {
                polling = true
                DispatchQueue.global().async {
                    let present = adbDevices().contains(r.serial)
                    if !present && r.setup.connection == "Wi-Fi" {
                        sh("adb connect \(q(r.serial)) >/dev/null 2>&1")
                    }
                    DispatchQueue.main.async {
                        self.polling = false
                        guard self.reconnect === r, !self.busy else { return }
                        if !present { self.retryFailed() }
                        else if self.seenOnce {
                            self.seenOnce = false
                            self.launch(r.setup, reconnectSerial: r.serial)
                        } else {
                            self.seenOnce = true
                            self.nextRetry = self.ticks + 3
                        }
                    }
                }
            }
        }
        render()
    }

    // MARK: window placement
    private func topLeft() -> CGPoint {  // our window's centre in top-left global coordinates
        let mainH = NSScreen.screens.first?.frame.height ?? 0, f = win.frame
        return CGPoint(x: f.midX, y: mainH - f.midY)
    }
    private func moveTo(_ m: Monitor) {
        let mainH = NSScreen.screens.first?.frame.height ?? 0
        win.setFrameTopLeftPoint(NSPoint(x: m.vis.minX + 30, y: mainH - (m.vis.minY + 30)))
    }

    // MARK: drawing
    func render() {
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let p = dark ? DARK : LIGHT, sc = Screen(p)
        win.backgroundColor = p.bg

        // header
        sc.t("SCOOBYJELLYVIEWER", p.acc, b: true)
        let right: (String, NSColor) = phase.map { ("● " + $0, p.warn) } ?? (reconnect != nil ? ("● reconnecting…", p.warn)
            : session.map { s in let e = Int(Date().timeIntervalSince(s.started)); return (String(format: "● running %02d:%02d:%02d", e / 3600, e % 3600 / 60, e % 60), p.ok) }
            ?? ("○ ready", p.dim))
        sc.pad(to: W - right.0.count); sc.t(right.0, right.1); sc.nl()
        if let m = msg { for line in wrap(m.0, W) { sc.t(line, m.1 ? p.bad : p.warn); sc.nl() } }
        sc.nl()

        // setup rows
        func head(_ r: Row, _ text: String) {
            sc.t(row == r ? "▸ " : "  ", p.acc, b: true); sc.t(text.padding(toLength: 9, withPad: " ", startingAt: 0), row == r ? p.fg : p.dim, b: row == r)
        }
        func chip(_ text: String, _ on: Bool, _ suffix: String = "") {
            if on { sc.t(" \(text) ", p.bg, b: true, bg: p.acc) } else { sc.t(" \(text) ") }
            if !suffix.isEmpty { sc.t(suffix, p.warn) }
            sc.t(" ")
        }
        head(.setup, "Setup")
        if st.templates.isEmpty { sc.t("none saved yet · s saves this one", p.dim) }
        for (i, t) in st.templates.enumerated() {
            if i < 9 { sc.t("\(i + 1)", p.acc, b: true) }
            chip(t.name ?? "?", sel == i)
        }
        if edited { sc.t("· edited", p.warn) }
        sc.nl()
        head(.connect, "Connect"); for v in ["USB", "Wi-Fi"] { chip(v, cur.connection == v) }; sc.nl()
        head(.monitor, "Monitor"); for m in mons { chip(String(m.label.split(separator: " — ")[0]), cur.monitor == m.label) }; sc.nl()
        head(.show, "Show"); for (v, n) in SHOW { chip(n, cur.show == v) }; sc.nl()
        head(.layout, "Layout"); for v in ["Full screen", "Windows"] { chip(v, cur.layout == v) }; sc.nl()
        head(.quality, "Quality"); for v in ["Standard", "High"] { chip(v, cur.quality == v, rec == v ? "★" : "") }
        if rec == nil { sc.t(cur.connection == "USB" ? "(★ after a speed check)" : "", p.dim) }
        sc.nl()
        head(.options, "Options")
        for (i, (v, n)) in OPTS.enumerated() {
            let on = cur.options.contains(v)
            sc.t(on ? "■ " : "□ ", on ? p.ok : p.dim); sc.t(n, nil, u: row == .options && optCur == i); sc.t("  ")
        }
        sc.nl()
        if cur.show == "Both" && cur.layout == "Full screen" && !AXIsProcessTrusted() {
            sc.pad(to: 11); sc.t("Split View needs Accessibility (not allowed yet)", p.warn); sc.nl()
        }
        if let r = running, session != nil, r.unnamed != cur.unnamed { sc.pad(to: 11); sc.t("changed · R restarts with it", p.warn); sc.nl() }
        sc.rule()

        // status rows
        func srow(_ l: String) { sc.t("  " + l.padding(toLength: 9, withPad: " ", startingAt: 0), p.dim) }
        if busy, let ph = phase {
            srow(""); sc.t("⏳ " + ph, p.warn, b: true); if ph != "Click Jelly-desktop to finish pairing" { sc.t("  hands off until this finishes", p.warn) }; sc.nl()
        } else if let s = session {
            srow("Phone")
            if let st = status, let lvl = st.lvl {
                sc.t("\(lvl)%", lvl < 20 ? p.bad : p.ok)
                sc.t(st.state == "2" ? " ⚡ charging" : st.state == "5" ? " full" : " on battery")
                if let t = st.temp { sc.t(" · "); sc.t(String(format: "%.1f°C", t), t >= 40 ? p.bad : nil) }
                sc.nl(); srow("Screen")
                if st.power == "Off" { sc.t("off", p.warn); sc.t(" (⌘⇧O shows it)", p.dim) } else { sc.t("on") }
                sc.t(" · "); if s.dimmed { sc.t("dimmed", p.warn); sc.t(" (brightness \(st.bri))") } else { sc.t("brightness \(st.bri)") }
                if !st.wifi.isEmpty { sc.nl(); srow("Wi-Fi"); sc.t(st.wifi) }
            } else if status != nil { sc.t("not responding (unplugged? Wi-Fi dropped?)", p.bad) } else { sc.t("…", p.dim) }
            sc.nl()
            let both = s.setup.show == "Both", l = s.layout
            if s.setup.show != "Second screen only" {
                srow("Mirror"); sc.t("● ", s.alive ? p.ok : p.bad); sc.t("\(Int(l.mirrorW))×\(Int(l.fr.height)) · \(s.monName)\(both ? " left" : "")"); sc.nl()
            }
            if s.setup.show != "Phone only" {
                srow("Desktop"); sc.t("● ", s.alive ? p.ok : p.bad); sc.t("\(l.pw)×\(l.ph) @\(l.dpi)dpi · \(l.br) · \(s.monName)\(both ? " right" : "")"); sc.nl()
            }
            if let r = s.recStart {
                let e = Int(Date().timeIntervalSince(r)); srow("Record"); sc.t(String(format: "● REC %02d:%02d", e / 60, e % 60), p.bad); sc.t(" → Movies/ScoobyJellyViewer", p.dim); sc.nl()
            }
        } else if let r = reconnect {
            srow("Phone"); sc.t("not connected — \(r.setup.connection == "USB" ? "USB cable unplugged?" : "Wi-Fi dropped?")", p.bad); sc.nl()
            srow(""); sc.t("retrying in \(max(0, nextRetry - ticks)) s · reconnect to resume, q to give up", p.dim); sc.nl()
        } else {
            srow("Phone"); if speed == nil { sc.t("no phone on USB yet (Wi-Fi connects on launch)", p.dim) } else { sc.t("ready", p.ok) }; sc.nl()
        }
        if let sp = speed { srow("Link"); sc.t(sp.line); sc.nl() }
        sc.rule()

        // key bar
        switch mode {
        case .naming(let n): sc.t("  Save setup as: ", p.dim); sc.t(n + "▏", p.acc, b: true); sc.t("   ⏎ save   esc cancel", p.dim)
        case .deleting: sc.t("  Delete setup “\(sel.flatMap { st.templates[$0].name } ?? "")”? ", p.bad); sc.key("y", "yes"); sc.key("any key", "no")
        case .normal:
            sc.t("  ")
            if session != nil { sc.key("d", "dim"); sc.key("f", "front"); sc.key("p", "shot"); sc.key("r", session?.recorder != nil ? "stop rec" : "record"); if session?.setup.layout == "Full screen" && session?.setup.show == "Both" { sc.key("t", "retry split") }; sc.key("R", "restart"); sc.key("q", "stop") }
            else { sc.key("⏎", "launch"); sc.key("↑↓←→", "change"); sc.key("s", "save"); if sel != nil { sc.key("x", "delete") }; sc.key("p", "shot") }
        }
        sc.nl()
        if let f = flash { sc.t("  " + f, p.ok); sc.nl() }
        sc.nl()
        sc.t("  IN A JELLY WINDOW", p.fg, b: true); sc.t("  (⌘ = left ⌘ or left ⌥)", p.dim); sc.nl()
        for line in SHORTCUTS.split(separator: "\n") {
            // colour the key combos: runs of ⌘ / ⇧ / arrows / single letters after ⌘
            var inKey = false, buf = ""
            func emit() { if !buf.isEmpty { sc.t(buf, inKey ? p.acc : nil, b: inKey) }; buf = "" }
            sc.t("  ")
            for ch in line {
                let k = "⌘⇧↑↓".contains(ch) || (inKey && ch != " " && ch != "/")
                if k != inKey { emit(); inKey = k }
                buf.append(ch)
            }
            emit(); sc.nl()
        }

        label.attributedStringValue = sc.s
        let size = label.attributedStringValue.size()
        let content = NSSize(width: ceil(size.width) + 32, height: ceil(size.height) + 24)
        label.frame = NSRect(x: 16, y: 10, width: ceil(size.width) + 4, height: ceil(size.height) + 4)
        if win.contentRect(forFrameRect: win.frame).size != content {
            let top = win.frame.maxY
            win.setContentSize(content)
            win.setFrameTopLeftPoint(NSPoint(x: win.frame.minX, y: top))
        }
    }
}

private func wrap(_ s: String, _ w: Int) -> [String] {
    var out: [String] = [], line = "  "
    for word in s.split(separator: " ") {
        if line.count + word.count + 1 > w && line.count > 2 { out.append(line); line = "  " }
        line += (line.count > 2 ? " " : "") + word
    }
    out.append(line); return out
}
