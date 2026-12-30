import SwiftUI
import Carbon.HIToolbox
import HabitsCore

/// On Windows, Ctrl+X and Ctrl+V move a file. Finder can copy with the keyboard, but has no Cut for files.
///
/// The person can choose Cmd+X and Cmd+V instead, for keyboards where Ctrl and Cmd are swapped. It is not the default,
/// because Finder's own Cmd+X cuts text while a file is being renamed, and nothing tells us whether it is.
final class CutPaste: Habit {
    let id = "cutPaste"
    var look: HabitLook {
        let key = settings.cutsWithCmd ? "⌘" : "Ctrl"
        return HabitLook(title: "Cut and paste files", detail: "\(key)+X and \(key)+V. Ctrl+Z undoes it", symbol: "scissors", tint: .orange)
    }

    private let settings: Settings
    private let clipboard = NSPasteboard.general
    private var shortcuts: FinderShortcuts?
    /// Only there from a cut to its paste.
    private var pasting: FinderShortcuts?
    private var watch: Timer?
    private var cut: Cut? { didSet { listenForPaste() } }
    /// What the last paste moved, what it replaced and when it was, for Ctrl+Z.
    private var last: (moved: [Moved], replaced: [String], when: Date) = ([], [], .distantPast)
    /// Moving files, or asking something first. Everything else waits.
    private var working = false

    init(settings: Settings) { self.settings = settings }

    func start() {
        guard shortcuts == nil else { return }
        // Undo is Ctrl+Z either way. Cmd+Z has to go on undoing what was done in Finder itself.
        shortcuts = FinderShortcuts(for: "cut and paste", [shortcut("x", modifier, CutPaste.cutSelection), shortcut("z", controlKey, CutPaste.undo)])
    }

    func stop() {
        shortcuts = nil
        cut = nil
        last.moved = []
    }

    func menuItems() -> [NSMenuItem] {
        let list = NSMenu()
        for cmd in [false, true] {
            let item = NSMenuItem(title: cmd ? "⌘+X and ⌘+V" : "Ctrl+X and Ctrl+V", action: #selector(choose), keyEquivalent: "")
            if cmd { item.subtitle = "⌘+X won't cut text while you rename a file" }
            item.target = self
            item.representedObject = cmd
            item.state = settings.cutsWithCmd == cmd ? .on : .off
            list.addItem(item)
        }
        let item = NSMenuItem(title: "Cut and Paste Files With", action: nil, keyEquivalent: "")
        item.image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: nil)
        item.submenu = list
        return [item]
    }

    @objc private func choose(_ item: NSMenuItem) {
        guard let cmd = item.representedObject as? Bool, cmd != settings.cutsWithCmd else { return }
        stop()
        settings.cutsWithCmd = cmd
        start()
    }

    private var modifier: Int { settings.cutsWithCmd ? cmdKey : controlKey }

    private func shortcut(_ letter: Character, _ modifier: Int, _ act: @escaping (CutPaste) -> () -> Void) -> FinderShortcuts.Shortcut {
        .init(letter: letter, modifier: modifier) { [weak self] in
            guard let self else { return }
            working ? NSSound.beep() : Finder.whenAllowed { act(self)() }
        }
    }

    /// Finder needs its own Cmd+V to paste what was copied. So the shortcut is only ours while files are cut, and goes
    /// back the moment they are pasted or anything else is copied.
    private func listenForPaste() {
        pasting = nil
        watch?.invalidate()
        watch = nil
        guard let cut else { return }
        pasting = FinderShortcuts(for: "cut and paste", [shortcut("v", modifier, CutPaste.pasteHere)])
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            guard let self, clipboard.changeCount != cut.clipboard else { return }
            self.cut = nil
        }
        RunLoop.main.add(timer, forMode: .common)
        watch = timer
    }

    private func cutSelection() {
        // Whatever happens now, the files from last time are not what the person means.
        cut = nil
        do {
            let files = try Finder.selection()
            guard !files.isEmpty else { return NSSound.beep() }
            // Finder wants a password for those, and to another disk it doesn't move them at all.
            if let link = files.first(where: Disk.isSymlink) {
                return NSAlert.say("Nothing was cut", "“\(name(of: link))” is a symlink, and Finder asks for a password to move one. Select the rest without it.")
            }
            // On the clipboard as well, like a copy, so copying anything else afterwards cancels the cut.
            clipboard.clearContents()
            clipboard.writeObjects(files.map { NSURL(fileURLWithPath: $0) })
            cut = Cut(files: files, clipboard: clipboard.changeCount)
            Log.write("cut: \(files.count) selected")
            Note.show(cutNote(files), symbol: "scissors", over: (try? Finder.front())?.window)
        } catch { sorry("Old Habits couldn't see what is selected", error) }
    }

    private func pasteHere() {
        // Something else was copied a moment ago. Pressed again, the key is Finder's.
        guard let cut, cut.clipboard == clipboard.changeCount else {
            self.cut = nil
            return NSSound.beep()
        }
        do {
            let folder = try Finder.pasteFolder()
            let answer = { [clipboard] cut in paste(cut, into: folder, clipboard: clipboard.changeCount, presence: Presence.init(at:)) }
            switch answer(cut) {
            case .nothing: NSSound.beep()
            case .problem(let why): NSAlert.say("Nothing was moved", why)
            case .move(let files, let taken):
                guard let folder else { return }
                if taken.isEmpty { return move(files, to: folder) }
                guard Disk.hasBin(folder) else {
                    return NSAlert.say("Nothing was moved", "There is already a “\(name(of: taken[0]))” there. A network disk has no Bin, so the old one would be gone for good.")
                }
                if let link = taken.first(where: { Disk.isSymlink(path(of: $0, in: folder)) }) {
                    return NSAlert.say("Nothing was moved", "There is already a symlink called “\(name(of: link))” there, and Finder asks for a password to replace one.")
                }
                working = true
                let replaces = shouldReplace(taken, in: folder)
                working = false
                // The question can stay open for as long as anybody likes.
                guard answer(self.cut) == .move(files, taken: taken) else {
                    return NSAlert.say("Nothing was moved", "Something changed while the question was open. Cut the files again.")
                }
                move(replaces ? files : files.filter { !taken.contains($0) }, to: folder, replacing: replaces ? taken.map { path(of: $0, in: folder) } : [])
            }
        } catch { sorry("Old Habits couldn't see which folder this is", error) }
    }

    private func move(_ files: [String], to folder: String, replacing old: [String] = []) {
        if files.isEmpty { return }
        work { Mover.move(files, to: folder, replacing: old) } then: { [weak self] in self?.pasted($0, over: old) }
    }

    private func pasted(_ result: Mover.Result, over old: [String]) {
        Log.write("paste: \(result.moved.count) moved\(result.problem == nil ? "" : ", with a problem")")
        let copies = !(result.copied + result.unfinished).isEmpty
        // Copies can't be taken back, and Ctrl+Z must not reach for the paste before this one instead.
        if copies { last = ([], [], .now) }
        if !result.moved.isEmpty {
            last = (result.moved, old, .now)
            // As on Windows, a cut is used up by the paste. The clipboard would only point to where the files were.
            if cut?.clipboard == clipboard.changeCount { clipboard.clearContents() }
            cut = nil
        }
        guard let problem = result.problem else { return }
        NSAlert.say(!result.moved.isEmpty ? "Not everything was moved" : copies ? "Copied, but not moved" : "Nothing was moved", problem)
    }

    private func undo() {
        guard let first = last.moved.first else { return NSSound.beep() }
        // Ctrl+Z out of habit can be about something done in Finder since. That one is Finder's, and this move is old.
        if last.when.timeIntervalSinceNow < -60 {
            let one = last.moved.count == 1
            working = true
            defer { working = false }
            let alert = NSAlert()
            alert.messageText = one ? "Move “\(name(of: first.to))” back to where it was?" : "Move \(last.moved.count) files back to where they were?"
            alert.informativeText = "\(one ? "It was" : "They were") moved a while ago. To undo something you did in Finder, press ⌘+Z."
            alert.addButton(withTitle: "Cancel")
            alert.addButton(withTitle: "Move Back")
            guard alert.ask() == .alertSecondButtonReturn else { return }
        }
        switch takeBack(last.moved, presence: Presence.init(at:)) {
        case .nothing: NSSound.beep()
        case .problem(let why): NSAlert.say("The last move can't be undone", why)
        case .move(let trips): bringBack(trips)
        }
    }

    private func bringBack(_ trips: [TakeBack.Trip]) {
        work {
            trips.reduce(into: Mover.Result()) { all, trip in
                let one = Mover.move(trip.files, to: trip.folder, undoing: true)
                all.moved += one.moved
                all.copied += one.copied
                all.problem = all.problem ?? one.problem
            }
        } then: { [weak self] result in
            guard let self else { return }
            Log.write("undo: \(result.moved.count) moved back\(result.problem == nil ? "" : ", with a problem")")
            let home = Set((result.moved + result.copied).map(\.from))
            last.moved.removeAll { home.contains($0.to) }
            if let problem = result.problem { return NSAlert.say(last.moved.isEmpty ? "Everything is back" : "Not everything could go back", problem) }
            if let old = last.replaced.first {
                NSAlert.say("The move is undone", "What it replaced is still in the Bin: \(last.replaced.count == 1 ? "“\(name(of: old))”" : "\(last.replaced.count) files").")
                last.replaced = []
            }
        }
    }

    /// Finder can take minutes over a large copy, and the menu and the other habits go on meanwhile.
    private func work(_ job: @escaping () -> Mover.Result, then done: @escaping (Mover.Result) -> Void) {
        working = true
        DispatchQueue.global(qos: .userInitiated).async {
            let result = job()
            DispatchQueue.main.async { [weak self] in
                self?.working = false
                done(result)
            }
        }
    }

    /// Return skips, because that is the answer that changes nothing.
    private func shouldReplace(_ taken: [String], in folder: String) -> Bool {
        let one = taken.count == 1, there = "“\(name(of: folder))”"
        let alert = NSAlert()
        alert.messageText = one ? "There is already a “\(name(of: taken[0]))” in \(there)" : "\(taken.count) of these names are already used in \(there)"
        alert.informativeText = "If you replace \(one ? "it, the old one goes" : "them, the old ones go") in the Bin."
        alert.addButton(withTitle: "Skip")
        alert.addButton(withTitle: "Replace")
        return alert.ask() == .alertSecondButtonReturn
    }

    private func sorry(_ what: String, _ error: Error) {
        NSAlert.say(what, (error as? Finder.Failure)?.why ?? error.localizedDescription)
    }
}
