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
    let screen = CGRect(x: -1920, y: 200, width: 1920, height: 1080)
    let left = CGRect(x: -1920, y: 200, width: 700, height: 1080)
    let right = CGRect(x: -1212, y: 200, width: 1212, height: 1080)
    check(splitDivider(left: left, right: right, screen: screen) == -1216, "actual divider on offset monitor")
    check(splitDivider(left: left, right: right.offsetBy(dx: 35, dy: 0), screen: screen) == nil, "unpaired windows")
    check(splitDivider(left: right, right: left, screen: screen) == nil, "reversed panes")
    let titleBar = CGRect(x: right.minX, y: right.minY - 32, width: right.width, height: 32)
    let handle = CGRect(x: left.maxX - 1, y: screen.minY, width: 10, height: screen.height)
    let pane = PaneWindows(frames: [titleBar, right, handle])
    check(pane.content == right, "use content when the title bar comes first")
    check(pane.hasDivider(at: -1216, screen: screen), "recognize the full-height divider strip")
    check(!PaneWindows(frames: [titleBar, right]).hasDivider(at: -1216, screen: screen), "ordinary windows lack a divider")
    check(SplitPosition(center: 2095, mirrorWidth: 619).adjustment(to: 607) == 0, "accept measured pane width within tolerance")
    check(SplitPosition(center: 2434, mirrorWidth: 958).adjustment(to: 607) == -351, "drag by the pane width difference")
    func checkDrags(_ widths: [CGFloat], expectedMoves: [CGFloat], success: Bool) {
        var samples = widths.makeIterator(), moves: [CGFloat] = []
        let result = Result {
            try resizeSplit(to: 607, measure: {
                guard let w = samples.next() else { throw AppError(msg: "unexpected measurement") }
                return SplitPosition(center: 1470 + w + 6, mirrorWidth: w)
            }, move: { moves.append($1 - $0) })
        }
        check(moves == expectedMoves, "divider corrections " + String(describing: moves))
        switch result {
        case .success: check(success, "unexpected sizing success")
        case .failure(let error): check(!success && (error as? AppError)?.msg.contains("settled at") == true, "unexpected sizing failure")
        }
    }
    checkDrags([619], expectedMoves: [], success: true)
    checkDrags([958, 625, 608], expectedMoves: [-351, -18], success: true)
    checkDrags([958, 958, 607], expectedMoves: [-351, -351], success: true)
    checkDrags([958, 625, 625], expectedMoves: [-351, -18], success: false)
    print("selftest ok")
}
