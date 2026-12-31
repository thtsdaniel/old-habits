import AppKit

// Runs the real Old Habits against throwaway apps and files, with real clicks and keys. Takes the mouse, the front
// window and the clipboard for about eight minutes. Start it with scripts/live-check.sh, from an app that is allowed to
// control the Mac.
struct Case {
    let way: String, quits: Bool
    /// Without a click the windows have to stay gone for 10 seconds, so staying open means nothing before that.
    /// A window only goes once its app wakes up again, so a hang comes on top.
    var watch: Double { way.hasPrefix("click") ? 5.5 : way.contains("hangs") ? 20 : 14 }
}
let cases = [
    Case(way: "click", quits: true),
    Case(way: "click, hides", quits: true),
    Case(way: "click, own button", quits: true),
    Case(way: "click, two windows", quits: false),
    Case(way: "click, yellow button", quits: false),
    Case(way: "click, other window floats on top", quits: false),
    Case(way: "click, other window floats above everything", quits: false),
    Case(way: "click, other window is rolled up", quits: false),
    Case(way: "click, has a menu bar icon", quits: true),
    Case(way: "click, other window is minimised", quits: false),
    Case(way: "closes", quits: true),
    Case(way: "closes, then hangs", quits: true),
    Case(way: "closes, next window is slow", quits: false),
    Case(way: "one of two closes", quits: false),
    Case(way: "closes and reopens", quits: false),
    Case(way: "vanishes for a second", quits: false),
    Case(way: "starts floating above everything", quits: false),
    Case(way: "minimises", quits: false),
    Case(way: "hidden with Cmd+H", quits: false),
    Case(way: "goes full screen", quits: false),
    Case(way: "goes full screen the old way", quits: false),
    Case(way: "full screen, then another app", quits: false),
    Case(way: "click, other window is full screen", quits: false),
    Case(way: "menu bar app closes its panel", quits: false),
    Case(way: "click, on the keep running list", quits: false),
]
// Every line at once, so the log on GitHub says when each thing happened.
setvbuf(stdout, nil, _IOLBF, 0)
let here = URL(filePath: CommandLine.arguments[0]).deletingLastPathComponent()
let wanted = Array(CommandLine.arguments.dropFirst())
let work = FileManager.default.temporaryDirectory.appending(path: "old-habits-check-\(UUID().uuidString)")
let standIn = work.appending(path: "StandIn.app"), id = "io.ghostrev.oldhabits.standin"
let settings = UserDefaults(suiteName: "io.ghostrev.oldhabits.livecheck")!

func wait(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
/// Waits until it is true, and says whether it ever was. A Mac on GitHub can take its time.
func soon(within seconds: Double = 10, _ isTrue: () -> Bool) -> Bool {
    let end = Date().addingTimeInterval(seconds)
    while !isTrue() { if Date() > end { return false }; wait(0.2) }
    return true
}
func fail(_ why: String) -> Never { print(why); try? FileManager.default.removeItem(at: work); exit(1) }

guard AXIsProcessTrusted() else { fail("Give the app you run this from permission to control the Mac first, so it can click.") }

if !NSRunningApplication.runningApplications(withBundleIdentifier: "io.ghostrev.oldhabits").isEmpty {
    fail("Quit Old Habits first. The running copy would answer the same shortcut.")
}

/// Wraps one of our built programs as an app of its own.
func makeApp(_ program: String, at app: URL, id: String, name: String? = nil) throws {
    let mac = app.appending(path: "Contents/MacOS")
    try FileManager.default.createDirectory(at: mac, withIntermediateDirectories: true)
    try FileManager.default.copyItem(at: here.appending(path: program), to: mac.appending(path: program))
    let info: NSDictionary = ["CFBundleIdentifier": id, "CFBundleName": name ?? program, "CFBundleExecutable": program, "CFBundlePackageType": "APPL"]
    try info.write(to: app.appending(path: "Contents/Info.plist"))
}
func start(_ app: URL, _ arguments: [String]) -> NSRunningApplication? {
    let options = NSWorkspace.OpenConfiguration()
    options.createsNewApplicationInstance = true
    options.arguments = arguments
    var running: NSRunningApplication?, finished = false
    NSWorkspace.shared.openApplication(at: app, configuration: options) { opened, _ in DispatchQueue.main.async { running = opened; finished = true } }
    let end = Date().addingTimeInterval(5)
    while !finished, Date() < end { wait(0.05) }
    return running
}

// Old Habits runs under an id nobody ever gave a permission to, started by the system and not by us, because a
// program we start ourselves borrows our permissions.
let front = NSWorkspace.shared.frontmostApplication
let checked = work.appending(path: "OldHabitsCheck.app"), saidFile = work.appending(path: "old-habits.log")
let apps = work.appending(path: "apps"), cmd = apps.appending(path: "cmd.app")
do {
    try makeApp("StandIn", at: standIn, id: id)
    try makeApp("OldHabits", at: checked, id: "io.ghostrev.oldhabits.check")
    try makeApp("Cmd", at: checked.appending(path: "Contents/Helpers/cmd.app"), id: "io.ghostrev.oldhabits.cmd", name: "cmd")
    try Data().write(to: saidFile)
} catch { fail("Could not build the test apps: \(error)") }
var read = 0
/// What Old Habits wrote since the last time `read` was moved.
func said() -> String { String(((try? String(contentsOf: saidFile, encoding: .utf8)) ?? "").dropFirst(read)) }
settings.removePersistentDomain(forName: "io.ghostrev.oldhabits.livecheck")
guard let habits = start(checked, ["--only", id, "--log", saidFile.path, "--apps", apps.path]) else { fail("Could not start Old Habits") }
let ready = Date().addingTimeInterval(9)
while !said().contains("self-check"), Date() < ready { wait(0.2) }
print(said(), terminator: "")
guard said().contains("accessibility permission: false"), said().contains(": passed") else { habits.forceTerminate(); fail("Old Habits is not ready, or it has a permission it should not need.") }

/// Clicks only if the stand-in really is what is under that point, so a stray window never gets the click.
func click(_ x: Double, _ y: Double, pid: pid_t) -> Bool {
    let point = CGPoint(x: x, y: y)
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]] ?? []
    let under = list.first { info in
        info[kCGWindowLayer] as? Int == 0 && (info[kCGWindowBounds] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) }?.contains(point) == true
    }
    guard under?[kCGWindowOwnerPID] as? pid_t == pid else { return false }
    let before = CGEvent(source: nil)?.location ?? .zero
    for type in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
        CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
        wait(0.08)
    }
    CGWarpMouseCursorPosition(before)
    return true
}

func finder(_ line: String) -> String { script("tell application \"Finder\" to \(line)") }
func script(_ lines: String) -> String {
    NSAppleScript(source: "with timeout of 5 seconds\n\(lines)\nend timeout")?.executeAndReturnError(nil).stringValue ?? ""
}

func look(_ element: AXUIElement, _ name: String) -> AnyObject? {
    var value: AnyObject?
    AXUIElementCopyAttributeValue(element, name as CFString, &value)
    return value
}
/// The parts of every window and question an app shows.
func parts(of pid: pid_t, only kind: String? = nil) -> [[AXUIElement]] {
    let windows = look(AXUIElementCreateApplication(pid), kAXWindowsAttribute) as? [AXUIElement] ?? []
    return windows.filter { kind == nil || look($0, kAXSubroleAttribute) as? String == kind }.map { look($0, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
}

/// What the checks in Finder share. Old Habits is started by us here, so it borrows our permission to control Finder
/// and no question pops up.
final class FinderCheck {
    let what: String
    private let habits = Process(), log = work.appending(path: "finder \(UUID().uuidString).log")
    private let source = CGEventSource(stateID: .hidSystemState)

    init(_ what: String) {
        self.what = what
        habits.executableURL = here.appending(path: "OldHabits")
        try? Data().write(to: log)
        habits.arguments = ["--only", "nobody.at.all", "--log", log.path]
        do { try habits.run() } catch { fail("Could not start Old Habits: \(error)") }
        wait(1)
    }
    /// How many moves Old Habits says are done. The files can be there before that, while Finder still puts the originals
    /// in the Bin, and until then Ctrl+Z only beeps.
    var moves: Int { ((try? String(contentsOf: log, encoding: .utf8)) ?? "").components(separatedBy: "paste: ").count - 1 }
    /// Also closes our window, so a stray one never stays behind.
    func stop() {
        habits.terminate()
        if folderInFront.contains(work.lastPathComponent) { _ = finder("close Finder window 1") }
    }
    /// Somebody using the Mac meanwhile is the usual reason for a failure, so it says who was in front.
    func report(_ good: Bool, _ detail: String) {
        print("\(good ? "PASS" : "FAIL") \(what): \(detail)")
        if good { return }
        failures += 1
        print("  in front: \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "nothing"), Finder shows \(folderInFront)")
        for said in parts(of: habits.processIdentifier).map({ $0.compactMap { look($0, kAXValueAttribute) as? String } }) where !said.isEmpty { print("  Old Habits says: \(said)") }
    }

    /// A shortcut, pressed for everybody to hear.
    func press(_ code: CGKeyCode, _ flag: CGEventFlags, wait seconds: Double = 1) {
        for down in [true, false] {
            let key = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)
            key?.flags = flag
            key?.post(tap: .cghidEventTap)
        }
        wait(seconds)
    }
    /// Typing goes to Old Habits alone, so if its box is missing the keys go nowhere.
    func send(_ code: CGKeyCode, _ text: String? = nil) {
        for down in [true, false] {
            let key = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)
            key?.flags = []
            if let text { key?.keyboardSetUnicodeString(stringLength: text.utf16.count, unicodeString: Array(text.utf16)) }
            key?.postToPid(habits.processIdentifier)
        }
        wait(0.2)
    }
    var boxIsOpen: Bool { shows(.floatingWindow) }
    /// The short note that says files are cut.
    var noteIsShown: Bool { shows(.statusWindow) }
    private func shows(_ level: CGWindowLevelKey) -> Bool {
        (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[CFString: Any]] ?? []).contains {
            $0[kCGWindowOwnerPID] as? pid_t == habits.processIdentifier && $0[kCGWindowLayer] as? Int == Int(CGWindowLevelForKey(level))
        }
    }
    /// Presses a button in a question Old Habits is asking. False when there is no such question.
    func answer(_ button: String) -> Bool {
        var found: AXUIElement?
        guard soon({
            found = parts(of: habits.processIdentifier).joined().first { look($0, kAXTitleAttribute) as? String == button }
            return found != nil
        }), let found else { return false }
        report(soon { NSWorkspace.shared.frontmostApplication?.processIdentifier == habits.processIdentifier }, "the question is in front")
        AXUIElementPerformAction(found, kAXPressAction as CFString)
        return true
    }

    /// Waits for files to leave the Desktop. When that is in iCloud, Finder first asks whether they may, and gets a yes
    /// for our own files only.
    func soonOffDesktop(_ isDone: () -> Bool) -> Bool {
        soon {
            let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first?.processIdentifier ?? 0
            for question in parts(of: finder, only: kAXDialogSubrole) where question.contains(where: { (look($0, kAXValueAttribute) as? String ?? "").contains("Old Habits check") }) {
                question.first { look($0, kAXTitleAttribute) as? String == "Move" }.map { _ = AXUIElementPerformAction($0, kAXPressAction as CFString) }
            }
            return isDone()
        }
    }
    /// What is typed in the box, or in anything else of ours that has the keyboard.
    var typed: String? {
        look(AXUIElementCreateApplication(habits.processIdentifier), kAXFocusedUIElementAttribute).flatMap { look($0 as! AXUIElement, kAXValueAttribute) as? String }
    }

    var folderInFront: String { finder("get POSIX path of (target of Finder window 1 as alias)") }
    var finderIsInFront: Bool { NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" }
    /// Opens the first folder in a window of its own, for `show` to change.
    func open(_ folder: URL) -> Bool {
        NSWorkspace.shared.open(folder)
        wait(1.5)
        let good = finderIsInFront && folderInFront.contains(work.lastPathComponent)
        if !good { report(false, "the scratch folder did not come to the front in Finder") }
        return good
    }
    func show(_ folder: URL) { _ = finder("set target of Finder window 1 to (POSIX file \"\(folder.path)\" as alias)"); wait(0.7) }
    /// Asked again until Finder has them all. As an alias first: selected by name, a file that only just arrived can't be
    /// copied with Cmd+C on macOS 15. But an alias of a symlink is what it points to, so those need their name.
    func select(_ files: URL...) {
        let aliases = files.map { "(POSIX file \"\($0.path)\" as alias)" }
        let names = files.map { "item \"\($0.lastPathComponent)\" of (POSIX file \"\($0.deletingLastPathComponent().path)\" as alias)" }
        var selected = "", tries = 0
        let done = soon {
            _ = finder("select {\((tries.isMultiple(of: 2) ? aliases : names).joined(separator: ", "))}")
            tries += 1
            wait(0.3)
            selected = script("""
            tell application "Finder"
                set names to ""
                repeat with one in (get selection)
                    set names to names & name of one & "/"
                end repeat
                return names
            end tell
            """)
            return Set(selected.split(separator: "/").map(String.init)) == Set(files.map(\.lastPathComponent))
        }
        if !done { report(false, "Finder did not select \(files.map(\.lastPathComponent)), but \"\(selected)\"") }
        wait(0.4)
    }
}

/// Presses the shortcut, types another folder and checks that Finder went there.
func checkAddressBar() {
    let check = FinderCheck("address bar")
    defer { check.stop() }
    let first = work.appending(path: "start"), goal = work.appending(path: "it's the goal")
    for folder in [first, goal] { try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
    guard check.open(first) else { return }
    check.press(37, .maskControl)
    check.report(check.boxIsOpen, "Ctrl+L opens the box")
    check.send(53)
    wait(0.5)
    check.report(!check.boxIsOpen, "Esc closes it")
    check.press(37, .maskCommand)
    check.report(check.boxIsOpen, "Cmd+L opens the box")
    check.send(0, goal.path)
    check.send(36)
    wait(1)
    check.report(check.folderInFront.contains("it's the goal"), "a typed path moves the Finder window")
    check.report(!check.boxIsOpen, "the box is gone afterwards")
    // An app of our own, because on a Mac with nothing else open the app from before is Finder.
    let other = start(standIn, ["only has to be in front", work.appending(path: "other.log").path, "0"])
    defer { other?.forceTerminate() }
    wait(1.5)
    guard let other, NSWorkspace.shared.frontmostApplication?.processIdentifier == other.processIdentifier else {
        return check.report(false, "the throwaway app did not come to the front")
    }
    check.press(37, .maskControl)
    check.report(!check.boxIsOpen, "outside Finder the shortcut is left alone")
}

func run(_ program: String, _ arguments: [String]) -> Bool {
    let job = Process()
    job.executableURL = URL(filePath: program)
    job.arguments = arguments
    job.standardOutput = FileHandle.nullDevice
    job.standardError = FileHandle.nullDevice
    do { try job.run() } catch { return false }
    job.waitUntilExit()
    return job.terminationStatus == 0
}

/// Cuts and pastes on a small disk of its own, so whatever goes in the Bin goes in that disk's Bin and leaves with it.
func checkCutAndPaste() {
    let check = FinderCheck("cut and paste")
    guard let disk = attachDisk("disk", size: "20m") else { check.stop(); return check.report(false, "could not make a scratch disk") }
    defer { check.stop(); wait(0.5); detach(disk) }
    let from = disk.appending(path: "from"), to = disk.appending(path: "to"), far = work.appending(path: "another disk")
    for folder in [from, to, far] { try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
    func put(_ text: String, _ file: URL) { try? text.write(to: file, atomically: true, encoding: .utf8) }
    func text(_ folder: URL, _ name: String) -> String? { try? String(contentsOf: folder.appending(path: name), encoding: .utf8) }
    func cut(_ name: String, thenShow folder: URL) {
        check.show(from)
        check.select(from.appending(path: name))
        check.press(7, .maskControl)
        check.show(folder)
    }
    func paste() { check.press(9, .maskControl) }
    func isIn(_ folder: URL, notIn other: URL, _ name: String) -> Bool { soon { text(folder, name) == "new" && text(other, name) == nil } }
    /// For what should not happen there is nothing to wait for but time.
    func stays(_ name: String) -> Bool { wait(2); return text(from, name) == "new" && text(to, name) == nil }
    for name in ["one.txt", "two.txt", "three.txt"] { put("new", from.appending(path: name)) }
    put("old", to.appending(path: "two.txt"))

    guard check.open(from) else { return }
    _ = finder("set selection to {}")
    check.press(7, .maskControl, wait: 0.7)
    check.report(!check.noteIsShown, "with nothing selected there is no note")
    check.select(from.appending(path: "one.txt"))
    check.press(7, .maskControl, wait: 0.7)
    check.report(check.noteIsShown, "a note says that a file is cut")
    check.report(soon { !check.noteIsShown }, "the note goes away by itself")
    check.show(to)
    paste()
    check.report(isIn(to, notIn: from, "one.txt") && soon { check.moves == 1 }, "Ctrl+X and Ctrl+V move a file")
    check.press(6, .maskControl)
    check.report(isIn(from, notIn: to, "one.txt"), "Ctrl+Z puts it back")

    cut("one.txt", thenShow: to)
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString("Old Habits check", forType: .string)
    paste()
    check.report(stays("one.txt"), "copying something else cancels the cut")

    cut("one.txt", thenShow: to)
    check.press(37, .maskControl)
    paste()
    check.report(check.boxIsOpen && stays("one.txt"), "with the address bar open nothing is moved")
    check.send(53)

    cut("two.txt", thenShow: to)
    paste()
    check.report(check.answer("Skip"), "a name already in use is asked about")
    check.report(soon { check.finderIsInFront }, "Finder is in front again after the question")
    wait(2)
    check.report(text(from, "two.txt") == "new" && text(to, "two.txt") == "old", "Skip changes nothing")
    paste()
    check.report(check.answer("Replace") && isIn(to, notIn: from, "two.txt"), "Replace puts the new one in its place")
    // Looking in a Bin can need a permission this check may not have.
    let bin = disk.appending(path: ".Trashes/\(getuid())")
    if (try? FileManager.default.contentsOfDirectory(atPath: bin.path)) == nil { print("  (not allowed to look in the Bin, so that is not checked)") } else {
        check.report(text(bin, "two.txt") == "old", "the replaced one is in the Bin")
    }

    cut("three.txt", thenShow: far)
    paste()
    check.report(isIn(far, notIn: from, "three.txt"), "a file moves to another disk")

    let real = from.appending(path: "real.txt"), manager = FileManager.default
    func isThere(_ folder: URL, _ name: String) -> Bool { (try? manager.attributesOfItem(atPath: folder.appending(path: name).path)) != nil }
    put("new", real)
    try? manager.createSymbolicLink(at: from.appending(path: "symlink"), withDestinationURL: real)
    if let bookmark = try? real.bookmarkData(options: .suitableForBookmarkFile) { try? URL.writeBookmarkData(bookmark, to: from.appending(path: "alias")) }
    cut("alias", thenShow: to)
    paste()
    check.report(soon { isThere(to, "alias") && !isThere(from, "alias") } && isThere(from, "real.txt"), "an alias moves, and the file it leads to stays")
    // Finder would ask for a password, and asked the usual way it names the file the symlink points to.
    cut("symlink", thenShow: from)
    check.report(check.answer("OK") && isThere(from, "symlink") && isThere(from, "real.txt"), "a symlink isn't cut")
    cut("real.txt", thenShow: to)
    try? manager.createSymbolicLink(at: to.appending(path: "real.txt"), withDestinationURL: from.appending(path: "folder"))
    paste()
    check.report(check.answer("OK") && isThere(from, "real.txt"), "a symlink with the same name isn't replaced")

    let folder = from.appending(path: "folder")
    try? manager.createDirectory(at: folder.appending(path: "inside"), withIntermediateDirectories: true)
    put("new", folder.appending(path: "inside/four.txt"))
    try? manager.createSymbolicLink(atPath: folder.appending(path: "symlink").path, withDestinationPath: "inside/four.txt")
    cut("folder", thenShow: far)
    paste()
    check.report(soon { !isThere(from, "folder") } && text(far, "folder/inside/four.txt") == "new" && isThere(far, "folder/symlink"), "a folder moves to another disk with everything in it")
}

var disksMade = 0
/// A disk of our own that isn't in anybody's way. Finder calls it by the name given here and mixes up two with the same
/// one, so not "home" either: macOS has a hidden disk called that. What goes in the Bin there leaves with it.
func attachDisk(_ name: String, size: String, format: String = "APFS") -> URL? {
    let disk = work.appending(path: name), image = work.appending(path: name + ".dmg")
    try? FileManager.default.createDirectory(at: disk, withIntermediateDirectories: true)
    disksMade += 1
    let made = run("/usr/bin/hdiutil", ["create", "-size", size, "-fs", format, "-volname", "OHCHECK\(disksMade)", image.path])
        && run("/usr/bin/hdiutil", ["attach", "-nobrowse", "-mountpoint", disk.path, image.path])
    return made ? disk : nil
}
func detach(_ disk: URL) { _ = run("/usr/bin/hdiutil", ["detach", "-force", disk.path]) }

/// Each format keeps dates in its own way, and by the dates a whole copy is told from half of one.
func checkSticks() {
    let check = FinderCheck("USB sticks")
    guard let home = attachDisk("first disk", size: "20m") else { check.stop(); return check.report(false, "could not make a scratch disk") }
    var disks = [home]
    defer { check.stop(); wait(0.5); disks.forEach(detach) }
    let from = home.appending(path: "from"), folder = from.appending(path: "folder"), file = from.appending(path: "file.txt")
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    for place in [folder.appending(path: "inside.txt"), file] { try? "new".write(to: place, atomically: true, encoding: .utf8) }
    func areIn(_ place: URL) -> Bool { ["folder/inside.txt", "file.txt"].allSatisfy { (try? String(contentsOf: place.appending(path: $0), encoding: .utf8)) == "new" } }
    func isEmpty(_ place: URL) -> Bool { !["folder", "file.txt"].contains { FileManager.default.fileExists(atPath: place.appending(path: $0).path) } }

    guard check.open(from) else { return }
    for format in ["ExFAT", "MS-DOS FAT32", "HFS+"] {
        guard let stick = attachDisk("stick \(disks.count)", size: "40m", format: format) else { check.report(false, "could not make a disk with \(format)"); continue }
        disks.append(stick)
        check.show(from)
        check.select(folder, file)
        check.press(7, .maskControl)
        check.show(stick)
        let before = check.moves
        check.press(9, .maskControl)
        // The slowest Mac on GitHub needs more than 10 seconds for some of these.
        check.report(soon(within: 40) { areIn(stick) && isEmpty(from) && check.moves > before }, "a folder and a file move to \(format)")
        check.press(6, .maskControl)
        check.report(soon(within: 40) { areIn(from) && isEmpty(stick) }, "and Ctrl+Z brings them back from \(format)")
    }
}

/// Stops Finder in the middle of a copy to another disk. It says all went well then, so nothing may go in the Bin.
func checkStoppedCopy() {
    let check = FinderCheck("stopped copy")
    guard let disk = attachDisk("large disk", size: "300m") else { check.stop(); return check.report(false, "could not make a scratch disk") }
    defer { check.stop(); wait(0.5); detach(disk) }
    let from = disk.appending(path: "from"), many = from.appending(path: "many"), far = work.appending(path: "stopped"), all = 20_000
    for folder in [many, far] { try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
    for number in 0..<all { FileManager.default.createFile(atPath: many.appending(path: "\(number)").path, contents: Data(count: 3000)) }
    func count(_ folder: URL) -> Int { (try? FileManager.default.contentsOfDirectory(atPath: folder.path).count) ?? 0 }
    let copy = far.appending(path: "many")

    guard check.open(from) else { return }
    check.select(many)
    check.press(7, .maskControl)
    check.show(far)
    check.press(9, .maskControl, wait: 0)
    // The window with the progress bar has one button of its own, next to the bar.
    let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first?.processIdentifier ?? 0
    let stopped = soon(within: 60) {
        guard count(copy) > 500 else { return false }
        let inside = parts(of: finder).flatMap { $0 + $0.flatMap { look($0, kAXChildrenAttribute) as? [AXUIElement] ?? [] } }
        guard inside.contains(where: { look($0, kAXRoleAttribute) as? String == kAXProgressIndicatorRole }),
              let button = inside.first(where: { look($0, kAXRoleAttribute) as? String == kAXButtonRole && look($0, kAXSubroleAttribute) == nil }) else { return false }
        return AXUIElementPerformAction(button, kAXPressAction as CFString) == .success
    }
    if !stopped, count(copy) == all { return print("  (Finder was done before it could be stopped, so that is not checked)") }
    check.report(stopped && check.answer("OK"), "after a stop, a message says that the folder is in both places")
    check.report(count(copy) < all, "the copy was stopped halfway, at \(count(copy)) of \(all) files")
    check.report(count(many) == all, "the original is still where it was, with everything in it")
}

/// The Desktop has no window and Recents is no folder, so these are the two places where a paste could go wrong.
/// Puts two files on the Desktop for a moment, through Finder, and takes them away again.
func checkDesktopAndRecents() {
    let check = FinderCheck("desktop and recents")
    let from = work.appending(path: "off the desktop"), tag = UUID().uuidString.prefix(8)
    let first = "Old Habits check \(tag) 1.txt", second = "Old Habits check \(tag) 2.txt"
    try? FileManager.default.createDirectory(at: from, withIntermediateDirectories: true)
    for name in [first, second] { try? "new".write(to: from.appending(path: name), atomically: true, encoding: .utf8) }
    func isHere(_ name: String) -> Bool { FileManager.default.fileExists(atPath: from.appending(path: name).path) }
    func isOnDesktop(_ name: String) -> Bool { finder("get (exists file \"\(name)\" of desktop) as text") == "true" }
    func selectOnDesktop(_ name: String) { _ = finder("select file \"\(name)\" of desktop"); wait(0.7) }
    defer {
        // Only there if something went wrong. Not through Finder, which may be waiting for an answer.
        for name in [first, second] { try? FileManager.default.removeItem(at: .homeDirectory.appending(path: "Desktop/\(name)")) }
        check.show(from)
        check.stop()
    }

    guard check.open(from) else { return }
    _ = finder("move (POSIX file \"\(from.appending(path: first).path)\" as alias) to desktop")
    check.select(from.appending(path: second))
    check.press(7, .maskControl)
    selectOnDesktop(first)
    check.press(9, .maskControl)
    check.report(soon { isOnDesktop(second) && !isHere(second) && check.moves == 1 }, "with a window open, a paste on the Desktop goes to the Desktop")
    check.press(6, .maskControl)
    check.report(check.soonOffDesktop { isHere(second) && !isOnDesktop(second) }, "Ctrl+Z takes it off the Desktop again")

    selectOnDesktop(first)
    check.press(7, .maskControl)
    _ = finder("activate Finder window 1")
    check.press(3, [.maskCommand, .maskShift], wait: 2)
    check.report(!check.folderInFront.contains(work.lastPathComponent), "Recents is in front")
    check.press(9, .maskControl)
    check.report(check.answer("OK"), "a paste in Recents is refused")
    check.report(isOnDesktop(first), "and the file stays where it was")
    check.show(from)
    check.press(9, .maskControl)
    check.report(check.soonOffDesktop { isHere(first) && !isOnDesktop(first) }, "in a folder it can still be pasted")
}

/// The same with Cmd+X and Cmd+V chosen in the menu. Above all, Finder and the address bar must get their keys back.
func checkCutWithCmd() {
    settings.set(true, forKey: "cutPaste.withCmd")
    defer { settings.removeObject(forKey: "cutPaste.withCmd") }
    let check = FinderCheck("cut and paste with Cmd")
    defer { check.stop() }
    let from = work.appending(path: "cmd from"), to = work.appending(path: "cmd to")
    for folder in [from, to] { try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
    func isThere(_ folder: URL, _ name: String) -> Bool { FileManager.default.fileExists(atPath: folder.appending(path: name).path) }
    for name in ["one.txt", "two.txt", "three.txt"] { try? "new".write(to: from.appending(path: name), atomically: true, encoding: .utf8) }
    func press(_ key: CGKeyCode, on name: String, in folder: URL, thenShow next: URL) {
        check.show(folder)
        check.select(folder.appending(path: name))
        check.press(key, .maskCommand)
        check.show(next)
    }

    guard check.open(from) else { return }
    press(7, on: "one.txt", in: from, thenShow: to)
    check.press(9, .maskCommand)
    check.report(soon { isThere(to, "one.txt") && !isThere(from, "one.txt") && check.moves == 1 }, "Cmd+X and Cmd+V move a file")

    // Old Habits empties the clipboard after a paste. Only what comes after that is Finder's.
    wait(0.5)
    let clipboard = NSPasteboard.general.changeCount
    press(8, on: "one.txt", in: to, thenShow: from)
    check.report(NSPasteboard.general.changeCount != clipboard, "Finder's own Cmd+C puts the file on the clipboard")
    check.press(9, .maskCommand)
    check.report(soon { isThere(to, "one.txt") && isThere(from, "one.txt") }, "after that, Cmd+C and Cmd+V copy as always")

    press(7, on: "two.txt", in: from, thenShow: from)
    press(8, on: "three.txt", in: from, thenShow: to)
    check.press(9, .maskCommand)
    check.report(soon { isThere(to, "three.txt") } && isThere(from, "three.txt") && isThere(from, "two.txt") && !isThere(to, "two.txt"),
                 "copying another file cancels the cut, and that one is pasted")

    press(7, on: "two.txt", in: from, thenShow: to)
    check.press(37, .maskControl)
    let before = check.typed ?? ""
    check.press(7, .maskCommand)
    check.report(!before.isEmpty && check.typed == "", "in the address bar Cmd+X cuts text")
    check.press(9, .maskCommand)
    check.report(!before.isEmpty && check.typed == before && !isThere(to, "two.txt"), "in the address bar Cmd+V pastes text")
    check.send(53)
}

/// Opens the app Spotlight would find. Spotlight itself takes its own time to notice new apps, so it is left out.
func checkCmd() {
    func report(_ good: Bool, _ detail: String) { if !good { failures += 1 }; print("\(good ? "PASS" : "FAIL") cmd: \(detail)") }
    func terminal() -> NSRunningApplication? { NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Terminal").first }
    func windows() -> Int {
        (CGWindowListCopyWindowInfo([.excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]] ?? []).filter {
            $0[kCGWindowOwnerPID] as? pid_t == terminal()?.processIdentifier && $0[kCGWindowLayer] as? Int == 0
        }.count
    }
    report(FileManager.default.fileExists(atPath: cmd.path), "the app is there")
    let wasRunning = terminal() != nil, before = windows()
    _ = start(cmd, [])
    let end = Date().addingTimeInterval(8)
    while windows() <= before, Date() < end { wait(0.2) }
    report(windows() > before, "it opens a Terminal window")
    if wasRunning { print("  (the new Terminal window stays open, close it yourself)") } else { terminal()?.terminate() }
}

var failures = 0
for test in cases where wanted.isEmpty || wanted.contains(where: test.way.contains) {
    settings.set(test.way.contains("keep running") ? [id] : [], forKey: "redButton.leaveAlone")
    read += said().count
    let log = work.appending(path: "\(UUID().uuidString).log")
    let app = start(standIn, [test.way, log.path, String(habits.processIdentifier)])
    wait(1.8)
    func lines() -> String { (try? String(contentsOf: log, encoding: .utf8)) ?? "" }
    var note = ""
    if test.way.contains("full screen, then") || test.way.contains("is full screen") { wait(3); front?.activate(); wait(2.5) }
    if test.way.hasPrefix("click"), let dot = lines().split(separator: "\n").last(where: { $0.contains(" dot ") })?.split(separator: " "), let app {
        if !click(Double(dot[2])!, Double(dot[3])!, pid: app.processIdentifier) { note = " (something covered the stand-in, no click sent)" }
    }
    let end = Date().addingTimeInterval(test.watch)
    while Date() < end, !lines().contains("quit by Old Habits") { wait(0.2) }
    let quit = lines().contains("quit by Old Habits")
    let good = quit == test.quits && note.isEmpty && app != nil
    if !good { failures += 1 }
    print("\(good ? "PASS" : "FAIL") \(test.way): \(quit ? "quit" : "stayed")\(note)")
    if !good || !wanted.isEmpty { print("  stand-in: \(lines().replacingOccurrences(of: "\n", with: " | "))\n  Old Habits: \(said().replacingOccurrences(of: "\n", with: " | "))") }
    app?.forceTerminate()
    wait(0.6)
}
habits.terminate()
for (name, check) in [("address bar", checkAddressBar), ("cut and paste", checkCutAndPaste), ("USB sticks", checkSticks), ("stopped copy", checkStoppedCopy), ("desktop and recents", checkDesktopAndRecents), ("cut and paste with Cmd", checkCutWithCmd), ("cmd", checkCmd)] where wanted.isEmpty || wanted.contains(name) { check() }
settings.removePersistentDomain(forName: "io.ghostrev.oldhabits.livecheck")
_ = run("/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister", ["-u", standIn.path, checked.path, cmd.path])
try? FileManager.default.removeItem(at: work)
front?.activate()
print(failures == 0 ? "all good" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
