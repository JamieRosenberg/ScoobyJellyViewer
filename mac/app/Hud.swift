// The "hands off" notice shown for the whole launch: connecting, starting the windows, and Split View's clicks and drags. Clicks pass through it and it
// never takes focus. It sits on another monitor when there is one; otherwise near the top of the target monitor,
// clear of the divider drag.
import AppKit

final class Hud {
    private let panel: NSPanel, label = NSTextField(labelWithString: "")

    init() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 400, height: 70), styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: true)
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true
        let box = NSView(); box.wantsLayer = true
        box.layer?.backgroundColor = NSColor(srgbRed: 0.114, green: 0.106, blue: 0.098, alpha: 0.96).cgColor  // #1d1b19
        box.layer?.cornerRadius = 12
        box.layer?.borderColor = NSColor(srgbRed: 0.937, green: 0.478, blue: 0.2, alpha: 0.8).cgColor  // #ef7a33
        box.layer?.borderWidth = 1.5
        panel.contentView = box
        label.maximumNumberOfLines = 0; label.usesSingleLineMode = false
        box.addSubview(label)
    }

    // step = index of the step in progress; steps before it are done
    func show(on m: Monitor, steps: [String], step: Int, instruction: String? = nil) {
        let font = NSFont.monospacedSystemFont(ofSize: 16, weight: .regular), bold = NSFont.monospacedSystemFont(ofSize: 16, weight: .bold)
        let fg = NSColor(srgbRed: 0.937, green: 0.902, blue: 0.847, alpha: 1), acc = NSColor(srgbRed: 0.937, green: 0.478, blue: 0.2, alpha: 1)
        let ok = NSColor(srgbRed: 0.525, green: 0.769, blue: 0.435, alpha: 1), dim = NSColor(srgbRed: 0.541, green: 0.506, blue: 0.471, alpha: 1)
        let s = NSMutableAttributedString()
        func t(_ x: String, _ c: NSColor, _ f: NSFont) { s.append(NSAttributedString(string: x, attributes: [.font: f, .foregroundColor: c])) }
        if let instruction = instruction { t(instruction, acc, bold) } else {
            t("🐶  Setting up Jelly windows — ", fg, bold); t("hands off\n", acc, bold); t("    ", fg, font)
        }
        for (i, name) in steps.enumerated() {
            if i == 3 { t("\n    ", fg, font) }  // wrap the 5-step list
            let gap = i < steps.count - 1 && i != 2 ? "   " : ""
            if i < step { t("✓ \(name)" + gap, ok, font) } else if i == step { t("● \(name)" + gap, acc, bold) } else { t("○ \(name)" + gap, dim, font) }
        }
        label.attributedStringValue = s
        let size = s.size(), w = ceil(size.width) + 40, h = ceil(size.height) + 28
        label.frame = NSRect(x: 20, y: 14, width: ceil(size.width) + 4, height: ceil(size.height) + 2)
        let mainH = NSScreen.screens.first?.frame.height ?? 0
        let top = m.vis.minY + 40  // top-left coordinates
        panel.setFrame(NSRect(x: m.vis.midX - w / 2, y: mainH - top - h, width: w, height: h), display: true)
        panel.orderFrontRegardless()
    }

    func hide(success: Bool?) {  // nil = cancelled, no sound
        panel.orderOut(nil)
        if let ok = success { NSSound(named: ok ? "Glass" : "Basso")?.play() }  // so you know it's done without watching
    }
}
