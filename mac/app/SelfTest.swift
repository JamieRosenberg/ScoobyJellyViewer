// `ScoobyJellyViewer --selftest`: checks the sizing and argument logic against numbers measured on the Jelly Star setup.
import Foundation

func selfTest() {
    func check(_ ok: Bool, _ what: String) { if !ok { print("FAIL:", what); exit(1) } }
    var s = Setup(); s.show = "Both"; s.layout = "Full screen"; s.quality = "High"
    let dp = Monitor(label: "DP — 1920×1080", full: CGRect(x: 0, y: 0, width: 1920, height: 1080), vis: CGRect(x: 0, y: 25, width: 1920, height: 1055), scale: 1)
    let p = layoutPlan(s, dp, menuBar: 24)
    check(p.mirrorW == 607 && p.pw == 1312 && p.ph == 1080 && p.dpi == 200 && p.br == "16M", "DP plan \(p)")
    let big = Monitor(label: "5K", full: CGRect(x: 0, y: 0, width: 2560, height: 1440), vis: CGRect(x: 0, y: 25, width: 2560, height: 1415), scale: 2)
    let b = layoutPlan(s, big, menuBar: 24)
    check(b.mirrorW == 809 && b.pw == 1752 && b.ph == 1440 && b.br == "32M", "5K plan \(b)")
    let a = scrcpyArgs(s, serial: "X", p)
    check(a.count == 2 && a[0].contains("--stay-awake") && !a[1].contains("--stay-awake"), "keep-awake on the first instance only")
    check(a[1].contains("--new-display=1312x1080/200"), "second screen size \(a[1])")
    check(recommend(mbs: 37, ping: 0, scale: 1) == "Standard" && recommend(mbs: 37, ping: 0, scale: 2) == "High", "recommend")
    let old = try? JSONDecoder().decode(AppState.self, from: Data(#"{"answers":{},"templates":[]}"#.utf8))
    check(old?.answers.show == "Both", "empty answers load with defaults")
    print("selftest ok")
}
