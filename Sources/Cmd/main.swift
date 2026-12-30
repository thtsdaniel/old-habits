import AppKit

// "cmd", the small app Old Habits adds so Spotlight finds one when you type it. Opens a new Terminal window in your
// home folder, where cmd starts on Windows, and quits. Opening a folder needs no permission, scripting Terminal would.
final class Delegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ note: Notification) {
        guard let terminal = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") else { exit(1) }
        NSWorkspace.shared.open([.homeDirectory], withApplicationAt: terminal, configuration: .init()) { _, error in exit(error == nil ? 0 : 1) }
    }
}
let app = NSApplication.shared, delegate = Delegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
