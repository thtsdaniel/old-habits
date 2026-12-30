import AppKit

/// Shortcuts that are ours only while Finder is in front. Everywhere else, browsers above all, they are theirs.
/// They work for as long as this object is alive.
final class FinderShortcuts {
    struct Shortcut { let letter: Character, modifier: Int, act: () -> Void }
    private let habit: String
    private let shortcuts: [Shortcut]
    private let whileTyping: Bool
    private var keys: [HotKey] = []
    private var finderIsInFront = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Finder.id
    private var observers: [(center: NotificationCenter, token: NSObjectProtocol)] = []

    /// Finder stays in front while the person types in the address bar, and there Cmd+X and Cmd+V are for text. So the
    /// shortcuts let go while a window of ours has the keyboard, unless `whileTyping`.
    init(for habit: String, whileTyping: Bool = false, _ shortcuts: [Shortcut]) {
        self.habit = habit
        self.whileTyping = whileTyping
        self.shortcuts = shortcuts
        watch(NSWorkspace.shared.notificationCenter, NSWorkspace.didActivateApplicationNotification) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            self?.finderIsInFront = app?.bundleIdentifier == Finder.id
            self?.listen()
        }
        if !whileTyping {
            for change in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
                // A moment later, when the window is done changing hands.
                watch(.default, change) { [weak self] _ in DispatchQueue.main.async { self?.listen() } }
            }
        }
        listen()
    }

    deinit { observers.forEach { $0.center.removeObserver($0.token) } }

    private func watch(_ center: NotificationCenter, _ name: Notification.Name, _ act: @escaping (Notification) -> Void) {
        observers.append((center, center.addObserver(forName: name, object: nil, queue: .main, using: act)))
    }

    private func listen() {
        let on = finderIsInFront && (whileTyping || NSApp.keyWindow == nil)
        guard on != !keys.isEmpty else { return }
        // Looked up every time Finder comes to the front, because the keyboard layout can change in between.
        keys = on ? shortcuts.compactMap { shortcut in
            HotKey.code(for: shortcut.letter, modifier: shortcut.modifier).flatMap { HotKey(keyCode: $0, modifiers: shortcut.modifier, action: shortcut.act) }
        } : []
        if on, keys.count < shortcuts.count { Log.write("\(habit): \(shortcuts.count - keys.count) of its shortcuts can't be used, another app may own them") }
    }
}
