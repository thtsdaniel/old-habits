import AppKit
import HabitsCore

/// Opens, closes and minimises a see-through window of our own, and checks that macOS marks it the way the red
/// button relies on. Run once after every macOS update. Without a pass, no app is ever asked to quit.
final class SelfCheck {
    private var window: NSWindow?
    private var steps: [(name: String, act: (NSWindow) -> Void, expect: (WindowMarks) -> Bool)] = [
        ("open", { $0.orderFrontRegardless() }, { $0.isUp && !$0.isMinimised }),
        ("closed", { $0.orderOut(nil) }, { !$0.isOpen }),
        ("open again", { $0.orderFrontRegardless() }, { $0.isUp && !$0.isMinimised }),
        ("minimised", { $0.miniaturize(nil) }, { $0.isMinimised && !$0.isUp }),
    ]

    static var thisMacOS: String { ProcessInfo.processInfo.operatingSystemVersionString }

    /// `done` gets nil when everything matched, or the name of the step that did not.
    func run(_ done: @escaping (String?) -> Void) {
        let window = NSWindow(contentRect: NSRect(x: 60, y: 60, width: 160, height: 100),
                              styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        self.window = window
        next(done)
    }

    private func next(_ done: @escaping (String?) -> Void) {
        guard let window, !steps.isEmpty else { return finish(nil, done) }
        let step = steps.removeFirst()
        step.act(window)
        wait(for: step.expect, in: window, triesLeft: 20) { [self] good in good ? next(done) : finish(step.name, done) }
    }

    /// Animations take a moment, so look for up to two seconds before calling it wrong.
    private func wait(for expect: @escaping (WindowMarks) -> Bool, in window: NSWindow, triesLeft: Int, _ done: @escaping (Bool) -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [self] in
            let id = CGWindowID(window.windowNumber)
            if let marks = WindowServer.states(of: [id])?[id], expect(marks) { return done(true) }
            triesLeft > 0 ? wait(for: expect, in: window, triesLeft: triesLeft - 1, done) : done(false)
        }
    }

    private func finish(_ failed: String?, _ done: (String?) -> Void) {
        window?.close()
        window = nil
        done(failed)
    }
}
