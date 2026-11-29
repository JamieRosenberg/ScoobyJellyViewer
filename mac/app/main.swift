// ScoobyJellyViewer: one window to set up and run the Jelly Star mirror and/or a second phone screen (scrcpy).
// Docs: ../../docs/architecture.md. Build: ../build.sh (installs into ~/Applications)
import AppKit

if CommandLine.arguments.contains("--selftest") { selfTest(); exit(0) }

final class AppDelegate: NSObject, NSApplicationDelegate {
    var ui: UI?
    func applicationDidFinishLaunching(_ n: Notification) {
        let bar = NSMenu(), item = NSMenuItem(), menu = NSMenu()
        menu.addItem(withTitle: "Quit ScoobyJellyViewer", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.submenu = menu; bar.addItem(item); NSApp.mainMenu = bar
        ui = UI()
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ n: Notification) { ui?.session?.stop(); Session.cleanupLeftover() }  // closes scrcpy, restores brightness
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
