import AppKit

// A throwaway app that closes, hides or keeps its window in one particular way, then waits to see whether it
// gets quit. LiveCheck starts it:  StandIn <way> <log file> <pid allowed to quit it>
// It ignores a quit from anyone else, so another quit-on-close app on the same Mac cannot fake a pass.
let args = CommandLine.arguments
if args.count != 4 { print("StandIn is started by LiveCheck"); exit(2) }
let full = "click, other window is full screen", floats = "click, other window floats on top"
let above = "click, other window floats above everything", rolled = "click, other window is rolled up"
let way = args[1], logFile = args[2], friend = Int32(args[3]) ?? -2

func log(_ line: String) {
    let text = String(format: "%.2f %@\n", ProcessInfo.processInfo.systemUptime, line)
    if let handle = FileHandle(forWritingAtPath: logFile) { handle.seekToEndOfFile(); handle.write(Data(text.utf8)); try? handle.close() }
    else { try? text.write(toFile: logFile, atomically: true, encoding: .utf8) }
}
func after(_ seconds: Double, _ act: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: act) }

/// A window that draws its own red dot and reports no buttons, the way Telegram does.
final class OwnDot: NSView {
    override func draw(_ dirty: NSRect) {
        NSColor.windowBackgroundColor.setFill(); bounds.fill()
        NSColor.systemRed.setFill(); NSBezierPath(ovalIn: NSRect(x: 9, y: bounds.maxY - 23, width: 14, height: 14)).fill()
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseUp(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if p.x < 30, p.y > bounds.maxY - 30 { log("closing itself"); window?.orderOut(nil) }
    }
}
final class KeyWindow: NSWindow { override var canBecomeKey: Bool { true } }

final class Delegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var windows: [NSWindow] = []
    var icon: NSStatusItem?

    func applicationDidFinishLaunching(_ note: Notification) {
        NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(quit(_:reply:)),
                                                     forEventClass: AEEventClass(kCoreEventClass), andEventID: AEEventID(kAEQuitApplication))
        makeWindow(0)
        if ["click, two windows", full, floats, above, rolled, "click, other window is minimised", "one of two closes"].contains(way) { makeWindow(1) }
        NSApp.activate(ignoringOtherApps: true)
        after(0.7) { self.reportDot() }
        if way == "click, other window is minimised" { after(0.8) { self.windows[0].miniaturize(nil) } }
        // Next to the other one, not over it, so the click can reach that one.
        if [floats, above, rolled].contains(way) { windows[0].setFrameOrigin(NSPoint(x: 780, y: 320)) }
        if way == floats { windows[0].level = .floating }
        if way == above { windows[0].level = .statusBar }
        if way == rolled { windows[0].styleMask = .borderless; windows[0].setFrame(NSRect(x: 780, y: 320, width: 300, height: 12), display: true) }
        if way == "click, has a menu bar icon" { icon = NSStatusBar.system.statusItem(withLength: 60); icon?.button?.title = "check" }
        after(1.8, act)
    }

    func makeWindow(_ n: Int) {
        let own = way == "click, own button"
        let frame = NSRect(x: 260 + n * 60, y: 320 - n * 60, width: 420, height: 240)
        let window = own ? KeyWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
                         : NSWindow(contentRect: frame, styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "Old Habits check: \(way)"
        window.isReleasedWhenClosed = false
        window.delegate = self
        if own { window.contentView = OwnDot() }
        window.makeKeyAndOrderFront(nil)
        windows.append(window)
    }

    /// Where to click, in points from the top left of the main screen.
    func reportDot() {
        guard let window = windows.last, let screen = NSScreen.screens.first else { return }
        let kind: NSWindow.ButtonType = way == "click, yellow button" ? .miniaturizeButton : .closeButton
        var spot = NSPoint(x: window.frame.minX + 16, y: window.frame.maxY - 16)
        if let button = window.standardWindowButton(kind) {
            let box = window.convertToScreen(button.convert(button.bounds, to: nil))
            spot = NSPoint(x: box.midX, y: box.midY)
        }
        log("dot \(Int(spot.x)) \(Int(screen.frame.height - spot.y))")
    }

    func act() {
        guard let window = windows.first else { return }
        switch way {
        case "closes", "one of two closes": log("closing"); window.performClose(nil)
        case "closes, then hangs": log("closing"); window.performClose(nil); after(0.05) { Thread.sleep(forTimeInterval: 4) }
        case "closes and reopens": log("closing"); window.performClose(nil); after(0.8) { window.makeKeyAndOrderFront(nil) }
        case "closes, next window is slow": log("closing"); window.performClose(nil); after(4) { self.makeWindow(1) }
        case "goes full screen the old way": // As older games do it: over the menu bar, not on a Space of its own.
            window.styleMask = .borderless; window.level = NSWindow.Level(rawValue: 26); window.setFrame(window.screen!.frame, display: true)
        case "starts floating above everything": window.level = .statusBar // VLC does this in the middle of a video.
        case "vanishes for a second": window.orderOut(nil); after(1.2) { window.makeKeyAndOrderFront(nil) }
        case "minimises": window.miniaturize(nil)
        case "hidden with Cmd+H": NSApp.hide(nil)
        case "goes full screen", full, "full screen, then another app": window.collectionBehavior = .fullScreenPrimary; window.toggleFullScreen(nil)
        case "menu bar app closes its panel": NSApp.setActivationPolicy(.accessory); log("closing"); window.performClose(nil)
        default: break // The "click" ways wait for a real click.
        }
    }

    func windowDidEnterFullScreen(_ note: Notification) { log("is full screen") }
    func windowDidFailToEnterFullScreen(_ window: NSWindow) { log("could not go full screen") }
    func applicationDidResignActive(_ note: Notification) { log("another app is in front, window visible \(windows.contains { $0.occlusionState.contains(.visible) })")
        // Bring the normal window over whatever is in front, without taking the keyboard.
        if way == full { after(1.2) { self.windows[1].orderFrontRegardless(); self.reportDot() } }
    }

    func windowShouldClose(_ window: NSWindow) -> Bool {
        guard way == "click, hides" else { log("closed"); return true }
        log("hiding instead of closing")
        NSApp.hide(nil)
        return false
    }

    @objc func quit(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        let sender = event.attributeDescriptor(forKeyword: AEKeyword(keySenderPIDAttr))?.int32Value ?? -1
        guard sender == friend else { log("ignored a quit from pid \(sender)"); return }
        log("quit by Old Habits")
        exit(0)
    }
}
let app = NSApplication.shared, delegate = Delegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
