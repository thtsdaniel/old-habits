import AppKit
import ApplicationServices

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    /// `--only <id prefix> --log <file> --apps <folder>` is for the live check: it touches no app outside that prefix,
    /// writes down what it does, puts apps in that folder, keeps its own settings, and shows no menu bar icon.
    private let only = value(after: "--only")
    private static func value(after flag: String) -> String? {
        let args = CommandLine.arguments
        return args.firstIndex(of: flag).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
    }
    private lazy var settings = Settings(store: only == nil ? .standard : UserDefaults(suiteName: "io.ghostrev.oldhabits.livecheck")!)
    /// A new habit is a new folder and one line here.
    private lazy var habits: [Habit] = [
        RedButton(settings: settings, only: only),
        AddressBar(),
        CutPaste(settings: settings),
        SpotlightCmd(folder: only == nil ? .homeDirectory.appending(path: "Applications/Old Habits") : Self.value(after: "--apps").map { URL(filePath: $0) }),
    ]
    private var statusItem: NSStatusItem?
    private var attention: Timer?
    private var needsAttention: Bool?

    func applicationDidFinishLaunching(_ note: Notification) {
        NSApp.mainMenu = editMenu()
        if only != nil {
            Log.copy = Self.value(after: "--log").flatMap(FileHandle.init(forWritingAtPath:))
            // Written down so the live check can prove it ran without the permission. Nothing else here asks.
            Log.write("accessibility permission: \(AXIsProcessTrusted())")
            habits.forEach { $0.start() }
            return
        }
        buildStatusItem()
        habits.filter(settings.isOn).forEach { $0.start() }
        if !settings.welcomed {
            settings.welcomed = true
            Welcome.show(habits.filter(settings.isOn).map(\.look))
        }
    }

    // MARK: menu

    private func buildStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
        showWhetherItWorks()
        // A problem can come and go while nobody touches the menu, so look.
        attention = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.showWhetherItWorks() }
        attention?.tolerance = 0.5
    }

    /// A habit that is switched on but cannot work must be visible without opening the menu.
    private func showWhetherItWorks() {
        let broken = habits.contains { settings.isOn($0) && $0.problem != nil }
        guard broken != needsAttention else { return }
        needsAttention = broken
        statusItem?.button?.image = broken
            ? NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: "Old Habits has a problem")
            : KeyIcon.image
        Log.write(broken ? "a habit that is on cannot work" : "every habit that is on can work")
    }

    /// Built fresh each time it opens, so problems and running apps are always current.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.add(MenuHeader(), title: "Old Habits")
        menu.addItem(.separator())
        var extras: [NSMenuItem] = []
        for habit in habits {
            let on = settings.isOn(habit), its = habit.menuItems()
            its.forEach { $0.isHidden = !on }
            extras += its
            menu.add(HabitRow(look: habit.look, problem: habit.problem, on: on) { [weak self] on in
                self?.turn(habit, on: on)
                its.forEach { $0.isHidden = !on }
            }, title: habit.look.title)
        }
        menu.addItem(.separator())
        // Going from a wide panel to a narrow one, macOS keeps its left edge. On the left side of the menu that leaves a
        // gap, and the menu closes when the pointer crosses it. With one width for all of them there is none.
        let panels = extras.compactMap(\.submenu), widest = panels.map(\.size.width).max() ?? 0
        panels.forEach { $0.minimumWidth = widest }
        extras.forEach(menu.addItem)
        let login = menu.addItem(withTitle: "Start at Login", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = StartAtLogin.isOn ? .on : .off
        login.image = NSImage(systemSymbolName: "power", accessibilityDescription: nil)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Old Habits", action: #selector(quit), keyEquivalent: "q").target = self
    }

    private func turn(_ habit: Habit, on: Bool) {
        settings.set(habit, on: on)
        on ? habit.start() : habit.stop()
        showWhetherItWorks()
    }

    /// Every habit cleans up after itself, so somebody who quits and bins the app has nothing left over. Logging out and
    /// updating don't come through here, and leave everything where it is.
    @objc private func quit() {
        habits.forEach { $0.stop() }
        NSApp.terminate(nil)
    }

    @objc private func toggleLogin() { StartAtLogin.set(!StartAtLogin.isOn) }

    /// Never seen, but without it copy, paste and undo do nothing in the address bar.
    private func editMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let main = NSMenu()
        main.addItem(NSMenuItem())
        let item = NSMenuItem()
        item.submenu = edit
        main.addItem(item)
        return main
    }
}
