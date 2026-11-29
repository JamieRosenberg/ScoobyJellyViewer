// Core logic, ported from the old JXA launcher: saved state, monitors, sizing, scrcpy arguments, connect, speed check.
import AppKit

let DIR = NSHomeDirectory() + "/Library/Application Support/ScoobyJellyViewer"
let OPT_OFF = "Turn phone screen off", OPT_DIM = "Dim phone screen (minimum brightness)", OPT_KB = "Physical keyboard mode"

struct AppError: Error { let msg: String }

// Apps get a bare PATH, so point at Homebrew's scrcpy/adb.
@discardableResult
func sh(_ cmd: String) -> (out: String, ok: Bool) {
    let p = Process(), pipe = Pipe()
    p.executableURL = URL(fileURLWithPath: "/bin/sh")
    p.arguments = ["-c", "export PATH=/opt/homebrew/bin:/usr/local/bin:$PATH; " + cmd]
    p.standardOutput = pipe
    p.standardError = FileHandle.nullDevice
    do { try p.run() } catch { return ("", false) }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return (String(decoding: data, as: UTF8.self), p.terminationStatus == 0)
}
func q(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }

// One saved answer set; templates are the same shape plus a name. Every field has a default so old or empty JSON loads.
struct Setup: Codable, Equatable {
    var name: String?
    var connection = "USB", monitor = "", show = "Both", layout = "Full screen", quality = "Standard"
    var options: [String] = []
    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        connection = try c.decodeIfPresent(String.self, forKey: .connection) ?? connection
        monitor = try c.decodeIfPresent(String.self, forKey: .monitor) ?? monitor
        show = try c.decodeIfPresent(String.self, forKey: .show) ?? show
        layout = try c.decodeIfPresent(String.self, forKey: .layout) ?? layout
        quality = try c.decodeIfPresent(String.self, forKey: .quality) ?? quality
        options = try c.decodeIfPresent([String].self, forKey: .options) ?? options
    }
    var unnamed: Setup { var s = self; s.name = nil; return s }
}

struct AppState: Codable {
    var answers = Setup(), templates: [Setup] = [], last: String?, wifiIp: String?
    static func load() -> AppState {
        guard let d = FileManager.default.contents(atPath: DIR + "/state.json"),
              let s = try? JSONDecoder().decode(AppState.self, from: d) else { return AppState() }
        return s
    }
    func save() {
        try? FileManager.default.createDirectory(atPath: DIR, withIntermediateDirectories: true)
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? e.encode(self).write(to: URL(fileURLWithPath: DIR + "/state.json"), options: .atomic)
    }
}

// Monitors in top-left global coordinates (what scrcpy and CoreGraphics use).
struct Monitor { var label: String; var full: CGRect; var vis: CGRect; var scale: Double }
func monitors() -> [Monitor] {
    let s = NSScreen.screens
    guard let mainH = s.first?.frame.height else { return [] }
    let tl = { (r: CGRect) in CGRect(x: r.minX, y: mainH - r.maxY, width: r.width, height: r.height) }
    return s.map { sc in
        Monitor(label: "\(sc.localizedName) — \(Int(sc.frame.width))×\(Int(sc.frame.height))",
                full: tl(sc.frame), vis: tl(sc.visibleFrame), scale: Double(sc.backingScaleFactor))
    }
}

// Pane sizes in points; second-screen pixels/density per quality.
struct Layout { var fr: CGRect; var mirrorW, paneW: Double; var pw, ph, dpi: Int; var br: String }
func layoutPlan(_ s: Setup, _ m: Monitor, menuBar: Double) -> Layout {
    var fr = m.full
    if s.layout == "Windows" {  // start below the menu bar, even where it auto-hides (visibleFrame then ignores it)
        let top = max(m.vis.minY - m.full.minY, menuBar)
        fr = CGRect(x: m.vis.minX, y: m.full.minY + top, width: m.vis.width, height: m.vis.maxY - (m.full.minY + top))
    }
    let h = Double(fr.height), w = Double(fr.width)
    let mirrorW = (h * 480 / 854).rounded()  // the Jelly Star's screen
    let paneW = s.show == "Both" ? w - mirrorW : w
    var k = 1.0
    if s.quality == "High" { k = min(m.scale, 2560 / max(paneW, h), 1440 / min(paneW, h)) }  // encoder max 2560×1440
    let pw = Int((paneW * k / 8).rounded()) * 8, ph = Int((h * k / 8).rounded()) * 8
    return Layout(fr: fr, mirrorW: mirrorW, paneW: paneW, pw: pw, ph: ph, dpi: Int((200 * Double(pw) / paneW).rounded()),
                  br: s.quality == "High" ? (ph <= 1080 ? "16M" : "32M") : "8M")
}

func scrcpyArgs(_ s: Setup, serial: String, _ p: Layout) -> [[String]] {
    let both = s.show == "Both"
    let base = ["-s", serial] + (s.options.contains(OPT_KB) ? ["--keyboard=uhid"] : [])
    let geo = { (x: Double, w: Double) in ["--window-x=\(Int((Double(p.fr.minX) + x).rounded()))", "--window-y=\(Int(p.fr.minY))",
                                           "--window-width=\(Int(w.rounded()))", "--window-height=\(Int(p.fr.height))"] }
    let style = s.layout == "Windows" ? ["--window-borderless"] : both ? [] : ["--fullscreen"]  // Split View needs title bars
    var out: [[String]] = []
    if s.show != "Second screen only" { out.append(base + ["--window-title=Jelly"] + geo(0, p.mirrorW) + style) }
    if s.show != "Phone only" {
        out.append(base + ["--window-title=Jelly-desktop", "--new-display=\(p.pw)x\(p.ph)/\(p.dpi)", "--video-bit-rate=\(p.br)"]
                   + geo(both ? p.mirrorW : 0, p.paneW) + style + (both ? ["--no-audio"] : []))
    }
    // If the phone sleeps the second screen dies, so keep it awake. These change phone settings and restore them on exit,
    // so only the first instance gets them (two would restore each other's values).
    out[0] += ["--stay-awake", "--screen-off-timeout=86400"]
    if s.options.contains(OPT_OFF) { out[0].append("--turn-screen-off") }
    return out
}

func recommend(mbs: Double, ping: Double, scale: Double) -> String { mbs >= 8 && ping < 30 && scale > 1 ? "High" : "Standard" }

func adbDevices() -> [String] {
    let rows: [[Substring]] = sh("adb devices").out.split(separator: "\n").dropFirst().map { $0.split(separator: "\t") }
    return rows.filter { $0.count == 2 && $0[1] == "device" }.map { String($0[0]) }
}
func usbSerial() -> String? { adbDevices().first { !$0.contains(":") } }

func connect(_ kind: String, _ st: inout AppState) throws -> String {
    let devs = adbDevices(), usb = devs.first { !$0.contains(":") }, wifi = devs.first { $0.contains(":") }
    if kind == "USB" { if let u = usb { return u }; throw AppError(msg: "No phone on USB. Plug in the cable and allow USB debugging.") }
    if let w = wifi { return w }
    if let u = usb {  // set up Wi-Fi through the cable; network mode lasts until the phone reboots
        let r = sh("adb -s \(u) shell ip -4 addr show wlan0").out
        guard let m = r.range(of: #"inet (\d+\.\d+\.\d+\.\d+)"#, options: .regularExpression) else { throw AppError(msg: "The phone is not on Wi-Fi.") }
        st.wifiIp = String(r[m].dropFirst(5))
        sh("adb -s \(u) tcpip 5555 >/dev/null; sleep 2")
    }
    guard let ip = st.wifiIp else { throw AppError(msg: "Plug in USB once so Wi-Fi can be set up.") }
    var r = sh("adb connect \(ip):5555 2>&1").out
    if r.contains("No route to host") {  // an adb server started before Local Network was granted stays blocked
        sh("adb kill-server; adb start-server >/dev/null 2>&1")
        r = sh("adb connect \(ip):5555 2>&1").out
    }
    if !r.contains("connected to") {
        throw AppError(msg: "Couldn't reach the phone over Wi-Fi (\(r.trimmingCharacters(in: .whitespacesAndNewlines))). Same Wi-Fi? Local Network allowed in Privacy & Security? Plug in USB once after a phone reboot.")
    }
    return "\(ip):5555"
}

// Rough on purpose: a 16 MB push plus 3 pings. The phone, not the link, limits fps.
struct Speed { var mbs = 0.0, ping = 0.0, line = "" }
func speedCheck(serial: String, kind: String) -> Speed {
    let out = sh("f=$(mktemp -t jelly); head -c 16000000 /dev/urandom >\"$f\"; adb -s \(serial) push \"$f\" /data/local/tmp/jelly-speed 2>&1; adb -s \(serial) shell rm -f /data/local/tmp/jelly-speed; rm -f \"$f\"").out
    var s = Speed()
    if let r = out.range(of: #"[\d.]+ MB/s"#, options: .regularExpression) { s.mbs = Double(out[r].split(separator: " ")[0]) ?? 0 }
    if kind == "Wi-Fi" {
        let p = sh("ping -c 3 -q \(serial.split(separator: ":")[0]) 2>&1").out
        if let r = p.range(of: #"= [\d.]+/[\d.]+"#, options: .regularExpression) { s.ping = Double(p[r].split(separator: "/")[1]) ?? 999 } else { s.ping = 999 }
    }
    let slow = s.mbs < 2 || s.ping >= 30
    s.line = (kind == "USB" ? "USB · \(Int(s.mbs)) MB/s" : "Wi-Fi · \(Int(s.mbs)) MB/s · \(Int(s.ping)) ms") + (slow ? "  ⚠ slow link" : "")
    return s
}
