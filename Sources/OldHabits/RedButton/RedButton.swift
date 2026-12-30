import SwiftUI
import HabitsCore

/// On Windows, closing an app's last window closes the app. On a Mac it keeps running.
///
/// Two things start a closer look: a click on a red button, and an app's last window leaving the screen while
/// you are using it (Cmd+W, File > Close). What happens next is decided by `Closing`, from what the window server
/// says over the next second or so. The quit itself is a polite one, so unsaved work still asks.
///
/// None of this needs a permission, and it has to stay that way. Since macOS 27.3, asking for the one that other
/// apps like this use means five red warnings and a fingerprint.
final class RedButton: Habit {
    let id = "redButton"
    let look = HabitLook(title: "Red button quits the app", detail: "When you close its last window", symbol: "xmark", tint: .red)

    private let settings: Settings
    private let only: String?
    private var monitors: [Any] = []
    private var watch: Timer?
    private var follow: Timer?

    private struct Press { let pid: pid_t, down: CGPoint, window: CGRect, openBefore: Int }
    private var press: Press?
    private var closing: [pid_t: Closing] = [:]
    private var hadWindows: Set<pid_t> = []
    private var lastFront: pid_t?

    /// Nothing is quit until the self-check has passed on this version of macOS.
    private enum Check { case running, passed, failed }
    private var check = Check.running
    private var selfCheck: SelfCheck?

    init(settings: Settings, only: String?) {
        self.settings = settings
        self.only = only
    }

    var problem: String? { check == .failed ? "Doesn't work on this macOS yet" : nil }

    func start() {
        guard watch == nil else { return }
        // Clicks in other apps. Mouse clicks only: Old Habits never listens to the keyboard.
        for (kind, act) in [(NSEvent.EventTypeMask.leftMouseDown, mouseDown), (.leftMouseUp, mouseUp)] {
            NSEvent.addGlobalMonitorForEvents(matching: kind) { act($0) }.map { monitors.append($0) }
        }
        watch = every(1) { [weak self] in self?.lookForGoneWindows() }
        lookForGoneWindows()
        checkThisMacOS()
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        [watch, follow].forEach { $0?.invalidate() }
        watch = nil
        follow = nil
        press = nil
        closing = [:]
        hadWindows = []
    }

    /// Right after an update the Mac can be too busy to pass, so a failure is only believed after a few tries.
    private func checkThisMacOS(triesLeft: Int = 3) {
        guard check != .passed, selfCheck == nil else { return }
        if settings.checkedOn == SelfCheck.thisMacOS { check = .passed; return }
        check = .running
        let run = SelfCheck()
        selfCheck = run
        run.run { [weak self] failed in
            guard let self else { return }
            selfCheck = nil
            Log.write("self-check on \(SelfCheck.thisMacOS): \(failed.map { "failed at \($0)" } ?? "passed")")
            if failed == nil { settings.checkedOn = SelfCheck.thisMacOS; check = .passed; return }
            guard triesLeft > 0 else { check = .failed; return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 60) { [weak self] in
                guard let self, watch != nil, check == .running else { return }
                checkThisMacOS(triesLeft: triesLeft - 1)
            }
        }
    }

    private func every(_ seconds: TimeInterval, _ act: @escaping () -> Void) -> Timer {
        let timer = Timer(timeInterval: seconds, repeats: true) { _ in act() }
        timer.tolerance = seconds / 5
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }

    private func mayQuit(_ app: NSRunningApplication) -> Bool {
        QuitRules(leaveAlone: settings.leaveAlone, only: only)
            .mayQuit(bundleID: app.bundleIdentifier, hasDockIcon: app.activationPolicy == .regular)
    }

    // MARK: the click

    private func mouseDown(_ event: NSEvent) {
        press = nil
        guard let point = event.cgEvent?.location,
              // Some apps lay a see-through window over the whole screen. The click goes to what is under it.
              let window = WindowServer.windows(onScreenOnly: true)?.first(where: { isOrdinary(layer: $0.layer) && $0.frame.contains(point) }),
              isRedButton(down: point, up: point, window: window.frame) else { return }
        // Counted now, while the window is still there. An app that hides itself cannot be counted afterwards.
        guard case .open(let count) = WindowServer.openWindows(of: window.pid) else { return }
        press = Press(pid: window.pid, down: point, window: window.frame, openBefore: count)
    }

    private func mouseUp(_ event: NSEvent) {
        defer { press = nil }
        guard let press, let point = event.cgEvent?.location,
              isRedButton(down: press.down, up: point, window: press.window) else { return }
        begin(press.pid, .redButton, openBefore: press.openBefore)
    }

    // MARK: windows that went some other way

    /// One cheap question about all apps, once a second. Only the app in front counts: a window that goes away
    /// in the background was not closed by the person at the keyboard.
    private func lookForGoneWindows() {
        guard let windows = WindowServer.windows(onScreenOnly: true) else { return }
        let now = Set(windows.map(\.pid))
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        for pid in hadWindows.subtracting(now) where (pid == front || pid == lastFront) && closing[pid] == nil {
            begin(pid, .windowGone)
        }
        hadWindows = now
        lastFront = front
    }

    // MARK: following an app to a decision

    private func begin(_ pid: pid_t, _ cause: Closing.Cause, openBefore: Int = 1) {
        guard check == .passed, let app = NSRunningApplication(processIdentifier: pid), mayQuit(app) else { return }
        closing[pid] = Closing(cause: cause, openBefore: openBefore, at: ProcessInfo.processInfo.systemUptime)
        if follow == nil { follow = every(0.25) { [weak self] in self?.lookAgain() } }
    }

    private func lookAgain() {
        for pid in closing.keys {
            guard let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated else { closing[pid] = nil; continue }
            let sighting = Sighting(windows: WindowServer.openWindows(of: pid), hidden: app.isHidden)
            let name = app.bundleIdentifier ?? "pid \(pid)"
            switch closing[pid]!.look(sighting, at: ProcessInfo.processInfo.systemUptime) {
            case .keepLooking: continue
            case .leaveAlone:
                Log.write("left \(name) running (\(sighting.windows), hidden \(sighting.hidden))")
            case .quit:
                // Asked again: the list may have changed while we were watching.
                if mayQuit(app) { Log.write("asked \(name) to quit: \(app.terminate())") }
            }
            closing[pid] = nil
        }
        if closing.isEmpty { follow?.invalidate(); follow = nil }
    }

    // MARK: menu

    func menuItems() -> [NSMenuItem] {
        let list = NSMenu()
        list.addItem(.sectionHeader(title: "Ticked apps stay open"))
        let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        var names: [String: String] = [:]
        for id in settings.leaveAlone { names[id] = Self.name(of: id) }
        for app in running { if let id = app.bundleIdentifier, !QuitRules.never.contains(id) { names[id] = app.localizedName ?? id } }
        for (id, name) in names.sorted(by: { $0.value.localizedStandardCompare($1.value) == .orderedAscending }) {
            let item = NSMenuItem(title: name, action: #selector(toggleLeaveAlone), keyEquivalent: "")
            item.target = self
            item.representedObject = id
            item.state = settings.leaveAlone.contains(id) ? .on : .off
            item.image = Self.icon(of: id)
            list.addItem(item)
        }
        let item = NSMenuItem(title: "Keep These Apps Running", action: nil, keyEquivalent: "")
        item.image = NSImage(systemSymbolName: "pin", accessibilityDescription: nil)
        item.submenu = list
        return [item]
    }

    private static func name(of id: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return id }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    private static func icon(of id: String) -> NSImage? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 16, height: 16)
        return icon
    }

    @objc private func toggleLeaveAlone(_ item: NSMenuItem) {
        guard let id = item.representedObject as? String else { return }
        if settings.leaveAlone.contains(id) { settings.leaveAlone.remove(id) } else { settings.leaveAlone.insert(id) }
    }
}
