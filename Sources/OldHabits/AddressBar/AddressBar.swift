import SwiftUI
import Carbon.HIToolbox
import HabitsCore

/// Windows Explorer lets you type `cmd` or a path into the address bar. Finder has nowhere to type, so
/// Cmd+L or Ctrl+L puts a small box over the front Finder window.
final class AddressBar: NSObject, Habit, NSWindowDelegate {
    let id = "addressBar"
    let look = HabitLook(title: "Address bar in Finder", detail: "Press Ctrl+L or Cmd+L", symbol: "character.cursor.ibeam", tint: .blue)

    private let home = NSHomeDirectory()
    private var observer: NSObjectProtocol?
    private var keys: [HotKey] = []
    private var box: Box?
    private var folder: String?
    private var working = false
    private var asking = false

    func start() {
        guard observer == nil else { return }
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            self?.listen(app?.bundleIdentifier == Finder.id)
        }
        listen(NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Finder.id)
    }

    func stop() {
        observer.map(NSWorkspace.shared.notificationCenter.removeObserver)
        observer = nil
        keys = []
        close()
    }

    /// The shortcut belongs to us only while Finder is in front. Everywhere else, browsers above all, it is theirs.
    private func listen(_ on: Bool) {
        guard on != !keys.isEmpty else { return }
        keys = on ? [cmdKey, controlKey].compactMap { modifier in
            HotKey(keyCode: kVK_ANSI_L, modifiers: modifier) { [weak self] in self?.open() }
        } : []
        if on, keys.isEmpty { Log.write("address bar: another app owns both shortcuts") }
    }

    // MARK: the box

    /// Pressing the shortcut again while the box is open selects the text again, like in a browser.
    private func open() {
        if let box { return focus(box) }
        guard !asking else { return }
        asking = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let allowed = Permission.finder()
            DispatchQueue.main.async {
                self?.asking = false
                allowed ? self?.show() : self?.explainPermission()
            }
        }
    }

    private func show() {
        guard observer != nil, box == nil else { return }
        do {
            let front = try Finder.front()
            folder = front.folder
            let width = min(max((front.window?.width ?? 640) - 80, 420), 640)
            let box = Box(text: folder.map { display($0, home: home) } ?? "", width: width)
            box.delegate = self
            box.onSubmit = { [weak self] in self?.submit($0) }
            box.onCancel = { [weak self] in self?.close() }
            box.setFrame(boxFrame(size: box.frame.size, finderWindow: front.window,
                                  mainScreenHeight: NSScreen.screens.first?.frame.height ?? 0,
                                  screens: NSScreen.screens.map(\.visibleFrame)), display: true)
            self.box = box
            focus(box)
        } catch {
            say("Old Habits couldn't read the Finder window", (error as? Finder.Failure)?.why ?? error.localizedDescription)
        }
    }

    private func focus(_ box: Box) {
        box.makeKeyAndOrderFront(nil)
        box.makeFirstResponder(box.field)
        box.field.selectText(nil)
    }

    private func close() {
        working = false
        let old = box
        box = nil
        old?.delegate = nil
        old?.orderOut(nil)
    }

    /// Clicking anywhere else closes the box, unless it is busy opening something.
    func windowDidResignKey(_ note: Notification) { if !working { close() } }

    private func submit(_ text: String) {
        guard !working else { return }   // Return pressed twice
        switch interpret(text, currentFolder: folder, home: home, kind: Self.kind) {
        case .nothing: close()
        case .problem(let why): box?.show(problem: why)
        case .open(let tool, let folder):
            working = true
            Opener.open(tool, folder: folder) { [weak self] in self?.finish($0) }
        case .goTo(let path):
            working = true
            do { try Finder.go(to: path); finish(nil) } catch { finish("Finder couldn't open that folder") }
        case .openFile(let path):
            working = true
            NSWorkspace.shared.open(URL(filePath: path), configuration: .init()) { [weak self] _, error in
                DispatchQueue.main.async { self?.finish(error.map { "That file didn't open: \($0.localizedDescription)" }) }
            }
        case .connect(let address):
            // macOS asks for the name and password, and says so itself when it cannot connect.
            NSWorkspace.shared.open(address)
            close()
        }
    }

    private func finish(_ problem: String?) {
        working = false
        if let problem { box?.show(problem: problem) } else { close() }
    }

    private static func kind(_ path: String) -> PathKind {
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) else { return .missing }
        // An app or a document made of many files is a folder on disk, but nobody means to look inside it.
        return isFolder.boolValue && !NSWorkspace.shared.isFilePackage(atPath: path) ? .folder : .file
    }

    // MARK: when it cannot work

    private func explainPermission() {
        let alert = NSAlert()
        alert.messageText = "Old Habits needs to be allowed to control Finder"
        alert.informativeText = "That is how the address bar knows which folder you're in. In System Settings, open Privacy & Security, then Automation, and switch on Finder under Old Habits."
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: "Not Now")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { Permission.openSettings("Privacy_Automation") }
    }

    private func say(_ what: String, _ why: String) {
        let alert = NSAlert()
        alert.messageText = what
        alert.informativeText = why
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
