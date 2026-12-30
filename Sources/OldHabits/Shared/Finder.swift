import AppKit
import HabitsCore

enum Finder {
    static let id = "com.apple.finder"
    struct Front { var folder: String?; var window: CGRect? }
    struct Failure: Error {
        let why: String
        /// The person stopped it themselves, so there is nothing to tell them.
        var cancelled = false
    }

    static func front() throws -> Front {
        let result = try run(frontFolderScript)
        let path = result.atIndex(1)?.stringValue ?? ""
        var window: CGRect?
        if result.numberOfItems == 5 {
            let n = (2...5).map { CGFloat(result.atIndex($0)?.int32Value ?? 0) }
            window = CGRect(x: n[0], y: n[1], width: n[2] - n[0], height: n[3] - n[1])
        }
        return Front(folder: path.isEmpty ? nil : path, window: window)
    }

    static func go(to folder: String) throws { _ = try run(goToScript(folder)) }

    /// Everything that is selected, as full paths. All of it or an error, never a part.
    ///
    /// Asked in two ways, because neither can be trusted alone: `selected` says why. Finder also needs a moment for every
    /// question, seconds for a few hundred files, so by name it is asked where each folder is and not each file.
    static func selection() throws -> [String] {
        try paths(of: run(selectionScript), resolved: try? run(resolvedSelectionScript))
    }

    static func paths(of chosen: NSAppleEventDescriptor, resolved: NSAppleEventDescriptor?) throws -> [String] {
        let count = chosen.numberOfItems
        guard count > 0 else { return [] }
        let resolved = resolved?.numberOfItems == count ? resolved : nil, disksLookAlike = resolved == nil && Disk.someLookAlike
        var folders: [Data: String] = [:]
        return try (1...count).map { number in
            guard let item = chosen.atIndex(number) else { throw Failure(why: "Finder didn't say what is selected.") }
            let name: String
            do { name = try byName(item, &folders) } catch {
                // It looked on the other one.
                guard Disk.someLookAlike else { throw error }
                throw Failure(why: "Two of your disks have the same name, and Finder mixes them up. Give one of them another name first.")
            }
            let real = resolved?.atIndex(number)?.fileURLValue?.path(percentEncoded: false)
            guard let file = selected(byName: name, resolved: real, sameFile: real.map { Disk.isSameFile(name, $0) } ?? false,
                                      isSymlink: Disk.isSymlink(name), disksLookAlike: disksLookAlike) else {
                throw Failure(why: "It isn't clear which file “\(HabitsCore.name(of: name))” is.")
            }
            return file
        }
    }

    private static func byName(_ item: NSAppleEventDescriptor, _ folders: inout [Data: String]) throws -> String {
        // A disk is in no folder.
        if item.forKeyword(AEKeyword(keyAEKeyForm))?.enumCodeValue == OSType(formName),
           let name = item.forKeyword(AEKeyword(keyAEKeyData))?.stringValue,
           let parent = item.forKeyword(AEKeyword(keyAEContainer)), parent.descriptorType != typeNull {
            let folder = try folders[parent.data] ?? address(of: parent)
            folders[parent.data] = folder
            let path = pathOnDisk(finderName: name, in: folder)
            if Presence(at: path) == .there { return path }
        }
        return try address(of: item)
    }

    private static func address(of item: NSAppleEventDescriptor) throws -> String {
        let question = NSAppleEventDescriptor.record()
        question.setDescriptor(NSAppleEventDescriptor(typeCode: OSType(cProperty)), forKeyword: AEKeyword(keyAEDesiredClass))
        question.setDescriptor(NSAppleEventDescriptor(enumCode: OSType(formPropertyID)), forKeyword: AEKeyword(keyAEKeyForm))
        question.setDescriptor(NSAppleEventDescriptor(typeCode: code("pURL")), forKeyword: AEKeyword(keyAEKeyData))
        question.setDescriptor(item, forKeyword: AEKeyword(keyAEContainer))
        guard let property = question.coerce(toDescriptorType: typeObjectSpecifier),
              let text = try send("getd", about: property, wait: 5).paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let url = URL(string: text), url.isFileURL else { throw Failure(why: "Finder didn't say where one of the files is.") }
        return pathFromFinder(url.path(percentEncoded: false))
    }

    /// nil when a file can't be pasted there.
    static func pasteFolder() throws -> String? {
        let path = try run(pasteFolderScript).stringValue ?? ""
        return path.isEmpty ? nil : path
    }

    private static func run(_ source: String) throws -> NSAppleEventDescriptor {
        var error: NSDictionary?
        guard let result = NSAppleScript(source: source)?.executeAndReturnError(&error), error == nil else {
            throw Failure(why: error?[NSAppleScript.errorMessage] as? String ?? "Finder didn't answer")
        }
        return result
    }

    // MARK: moving files

    /// Finder does the moving, not us, so we need no permission for Documents or Downloads. It never replaces anything.
    /// These wait until Finder is done, which can take as long as a copy takes: never on the main thread.
    static func move(_ files: [String], to folder: String) throws { try tell("move", files, to: folder) }
    static func moveToBin(_ files: [String]) throws { try tell("delo", files, to: nil) }

    private static func tell(_ verb: String, _ files: [String], to folder: String?) throws {
        let list = NSAppleEventDescriptor.list()
        for file in files { list.insert(NSAppleEventDescriptor(fileURL: URL(filePath: file)), at: 0) }
        let day: TimeInterval = 24 * 60 * 60
        _ = try send(verb, about: list, to: folder.map { NSAppleEventDescriptor(fileURL: URL(filePath: $0, directoryHint: .isDirectory)) }, wait: day)
    }

    /// A message instead of a script, because scripts only run on the main thread.
    private static func send(_ verb: String, about what: NSAppleEventDescriptor, to: NSAppleEventDescriptor? = nil, wait: TimeInterval) throws -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(eventClass: code("core"), eventID: code(verb), targetDescriptor: NSAppleEventDescriptor(bundleIdentifier: id),
                                           returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        event.setParam(what, forKeyword: keyDirectObject)
        to.map { event.setParam($0, forKeyword: code("insh")) }
        let reply = try event.sendEvent(options: [.waitForReply, .canInteract], timeout: wait)
        guard let number = reply.paramDescriptor(forKeyword: keyErrorNumber)?.int32Value, number != 0 else { return reply }
        throw Failure(why: reply.paramDescriptor(forKeyword: keyErrorString)?.stringValue ?? "Finder said no (\(number)).",
                      cancelled: number == Int32(userCanceledErr))
    }

    private static func code(_ letters: String) -> FourCharCode { letters.utf8.reduce(0) { $0 << 8 | FourCharCode($1) } }

    // MARK: the permission

    private static var asking = false

    /// Runs `act` once we may control Finder. The first time, macOS asks the person, and they can take their time.
    static func whenAllowed(_ act: @escaping () -> Void) {
        guard !asking else { return }
        asking = true
        DispatchQueue.global(qos: .userInitiated).async {
            let allowed = Permission.finder()
            DispatchQueue.main.async {
                asking = false
                allowed ? act() : explainPermission()
            }
        }
    }

    private static func explainPermission() {
        let alert = NSAlert()
        alert.messageText = "Old Habits needs to be allowed to control Finder"
        alert.informativeText = "That is how it knows which folder you're in and moves your files. In System Settings, open Privacy & Security, then Automation, and switch on Finder under Old Habits."
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: "Not Now")
        if alert.ask() == .alertFirstButtonReturn { Permission.openSettings("Privacy_Automation") }
    }
}

extension NSAlert {
    /// Old Habits has no window of its own, so it has to step forward to be seen, and back again afterwards.
    @discardableResult func ask() -> NSApplication.ModalResponse {
        let before = NSWorkspace.shared.frontmostApplication
        NSApp.activate(ignoringOtherApps: true)
        defer { before?.activate(from: .current) }
        return runModal()
    }

    static func say(_ what: String, _ why: String) {
        let alert = NSAlert()
        alert.messageText = what
        alert.informativeText = why
        alert.ask()
    }
}
