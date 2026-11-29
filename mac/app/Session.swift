// One running session: the scrcpy processes, dimming, the status poll, screenshot and recording.
import AppKit

struct PhoneStatus { var lvl: Int?, temp: Double?, state = "", bri = "", power = "", wifi = "" }

final class Session {
    let setup: Setup, serial: String, layout: Layout, monName: String
    private(set) var procs: [Process] = []
    let started = Date()
    var recorder: Process?, recStart: Date?, recPath = ""

    init(setup: Setup, serial: String, layout: Layout, monName: String) {
        self.setup = setup; self.serial = serial; self.layout = layout; self.monName = monName
    }

    var pids: [pid_t] { procs.map { $0.processIdentifier } }
    func writePids() {
        let all = [getpid()] + pids + (recorder.map { [$0.processIdentifier] } ?? [])
        try? all.map(String.init).joined(separator: " ").write(toFile: DIR + "/pids", atomically: true, encoding: .utf8)
    }
    var alive: Bool { !procs.isEmpty && procs.allSatisfy { $0.isRunning } }
    var dimmed: Bool { FileManager.default.fileExists(atPath: DIR + "/dim") }
    @discardableResult func phone(_ cmd: String) -> (out: String, ok: Bool) { sh("adb -s \(serial) shell \(q(cmd)) 2>/dev/null") }

    static func iconDir(_ kind: String) -> String { (Bundle.main.resourcePath ?? ".") + "/icon-\(kind)" }

    func spawn(_ args: [String], log: String, icon: String) throws -> Process {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        p.arguments = ["scrcpy"] + args
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (env["PATH"] ?? "/usr/bin:/bin")
        env["SCRCPY_ICON_DIR"] = icon  // scrcpy loads scrcpy.png from here: the badged dog for this window
        p.environment = env
        FileManager.default.createFile(atPath: log, contents: nil)
        let fh = FileHandle(forWritingAtPath: log)
        p.standardOutput = fh; p.standardError = fh
        try p.run()
        return p
    }

    func start() throws {
        Session.cleanupLeftover()
        phone("input keyevent KEYCODE_WAKEUP")
        if setup.options.contains(OPT_DIM) { dimOn() }
        let cmds = scrcpyArgs(setup, serial: serial, layout)
        do {
            procs.append(try spawn(cmds[0], log: DIR + "/a.log", icon: Session.iconDir(setup.show == "Second screen only" ? "desktop" : "phone")))
            writePids()
            if cmds.count > 1 {
                Thread.sleep(forTimeInterval: 2)  // two starting at once race on the adb tunnel
                procs.append(try spawn(cmds[1], log: DIR + "/b.log", icon: Session.iconDir("desktop")))
            }
        } catch { stop(); throw AppError(msg: "Couldn't run scrcpy (\(error.localizedDescription)). Is it installed with Homebrew?") }
        writePids()
        Thread.sleep(forTimeInterval: 3)  // still alive after 3 s = started (scrcpy's log only flushes on exit)
        if !alive { stop(); throw AppError(msg: "scrcpy didn't start. Logs: \(DIR)/a.log, b.log") }
    }

    func stop() {
        stopRecording()
        for p in procs where p.isRunning { p.terminate() }
        for p in procs { for _ in 0..<30 where p.isRunning { Thread.sleep(forTimeInterval: 0.1) } }
        Session.restoreDim()
        try? FileManager.default.removeItem(atPath: DIR + "/pids")
    }

    // A crash or force-quit can leave scrcpy running or the phone dimmed; the next start tidies up.
    static func cleanupLeftover() {
        if let s = try? String(contentsOfFile: DIR + "/pids", encoding: .utf8) {
            let me = getpid()
            let old = s.split(separator: " ").compactMap { pid_t($0.trimmingCharacters(in: .whitespacesAndNewlines)) }.filter { $0 != me }
            old.forEach { kill($0, SIGTERM) }
            for _ in 0..<30 where old.contains(where: { kill($0, 0) == 0 }) { Thread.sleep(forTimeInterval: 0.1) }
            try? FileManager.default.removeItem(atPath: DIR + "/pids")
        }
        restoreDim()
    }

    // The phone's backlight stays lit when scrcpy turns its screen off, so dimming is the real battery saver.
    // The original values go to disk first so a crash can't leave the phone dark.
    func dimOn() {
        if dimmed { return }
        let bri = phone("settings get system screen_brightness").out.trimmingCharacters(in: .whitespacesAndNewlines)
        let mode = phone("settings get system screen_brightness_mode").out.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !bri.isEmpty, !mode.isEmpty else { return }
        try? "\(bri) \(mode) \(serial)".write(toFile: DIR + "/dim", atomically: true, encoding: .utf8)
        phone("settings put system screen_brightness_mode 0; settings put system screen_brightness 0")
    }
    static func restoreDim() {
        guard let s = try? String(contentsOfFile: DIR + "/dim", encoding: .utf8) else { return }
        let f = s.split(separator: " ").map(String.init)
        guard f.count == 3 else { try? FileManager.default.removeItem(atPath: DIR + "/dim"); return }
        let r = sh("adb -s \(f[2]) shell \(q("settings put system screen_brightness_mode \(f[1]); settings put system screen_brightness \(f[0])"))")
        if r.ok { try? FileManager.default.removeItem(atPath: DIR + "/dim") }  // phone gone: keep it for next time
    }
    func toggleDim() { if dimmed { Session.restoreDim() } else { dimOn() } }

    func poll() -> PhoneStatus {
        var cmd = #"dumpsys battery | grep -E "^  (level|temperature|status):"; echo "bri: $(settings get system screen_brightness)"; dumpsys SurfaceFlinger | grep -m1 -A8 -E "^Display [0-9]+$" | grep -m1 -oE "powerMode=[A-Za-z]+""#
        if setup.connection == "Wi-Fi" { cmd += #"; dumpsys wifi | grep -m1 -oE "RSSI: -?[0-9]+|Link speed: [0-9]+Mbps" | tr "\n" " ""# }
        let out = phone(cmd).out
        var s = PhoneStatus()
        for line in out.split(separator: "\n") {
            let l = line.trimmingCharacters(in: .whitespaces)
            func val(_ k: String) -> String? { l.hasPrefix(k) ? String(l.dropFirst(k.count)).trimmingCharacters(in: .whitespaces) : nil }
            if let v = val("level:") { s.lvl = Int(v) }
            if let v = val("temperature:"), let t = Double(v) { s.temp = t / 10 }
            if let v = val("status:") { s.state = v }
            if let v = val("bri:") { s.bri = v }
            if let r = l.range(of: "powerMode=") { s.power = String(l[r.upperBound...]) }
            if l.contains("RSSI:") { s.wifi = l.replacingOccurrences(of: "RSSI: ", with: "").replacingOccurrences(of: "Link speed: ", with: "") + " dBm/Mbps" }
        }
        return s
    }

    static func stamp() -> String { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH.mm.ss"; return f.string(from: Date()) }

    func screenshot() throws -> String {
        let path = NSHomeDirectory() + "/Desktop/Jelly \(Session.stamp()).png"
        let r = sh("adb -s \(serial) exec-out screencap -p > \(q(path))")
        guard r.ok, let data = FileManager.default.contents(atPath: path), data.count > 1000 else {
            try? FileManager.default.removeItem(atPath: path); throw AppError(msg: "Screenshot failed.")
        }
        DispatchQueue.main.async { NSPasteboard.general.clearContents(); NSPasteboard.general.setData(data, forType: .png) }
        return path
    }

    // A third, windowless scrcpy records the phone screen without touching the open windows. The Jelly Star's hardware
    // encoder refuses a third stream (tested), so this one uses the phone's software encoder: 480×854 at ~36 fps.
    func startRecording() throws {
        let dir = NSHomeDirectory() + "/Movies/ScoobyJellyViewer"
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        recPath = dir + "/Jelly \(Session.stamp()).mp4"
        let p = try spawn(["-s", serial, "--no-window", "--no-audio", "--no-control", "--display-id=0",
                           "--video-encoder=c2.android.avc.encoder", "--record=\(recPath)"], log: DIR + "/rec.log", icon: Session.iconDir("phone"))
        recorder = p; recStart = Date(); writePids()  // set at once so a stop during the 3 s check still ends it
        Thread.sleep(forTimeInterval: 3)
        if !p.isRunning { if recorder === p { recorder = nil; recStart = nil }; throw AppError(msg: "Recording didn't start. Log: \(DIR)/rec.log") }
    }
    func stopRecording() {
        guard let r = recorder else { return }
        recorder = nil; recStart = nil
        r.terminate()  // scrcpy finishes the mp4 on SIGTERM
        for _ in 0..<50 where r.isRunning { Thread.sleep(forTimeInterval: 0.1) }
    }
}
