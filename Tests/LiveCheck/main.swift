import AppKit

// Runs the real Old Habits against throwaway apps, with real clicks. Takes the mouse and the front window for
// about five minutes. Start it with scripts/live-check.sh, from an app that is allowed to control the Mac.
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
    Case(way: "click, other window is minimised", quits: false),
    Case(way: "closes", quits: true),
    Case(way: "closes, then hangs", quits: true),
    Case(way: "closes, next window is slow", quits: false),
    Case(way: "one of two closes", quits: false),
    Case(way: "closes and reopens", quits: false),
    Case(way: "vanishes for a second", quits: false),
    Case(way: "minimises", quits: false),
    Case(way: "hidden with Cmd+H", quits: false),
    Case(way: "goes full screen", quits: false),
    Case(way: "goes full screen the old way", quits: false),
    Case(way: "full screen, then another app", quits: false),
    Case(way: "click, other window is full screen", quits: false),
    Case(way: "menu bar app closes its panel", quits: false),
    Case(way: "click, on the keep running list", quits: false),
]
let here = URL(filePath: CommandLine.arguments[0]).deletingLastPathComponent()
let wanted = Array(CommandLine.arguments.dropFirst())
let work = FileManager.default.temporaryDirectory.appending(path: "old-habits-check-\(UUID().uuidString)")
let standIn = work.appending(path: "StandIn.app"), id = "io.ghostrev.oldhabits.standin"
let settings = UserDefaults(suiteName: "io.ghostrev.oldhabits.livecheck")!

func wait(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
func fail(_ why: String) -> Never { print(why); try? FileManager.default.removeItem(at: work); exit(1) }

guard AXIsProcessTrusted() else { fail("Give the app you run this from permission to control the Mac first, so it can click.") }

if !NSRunningApplication.runningApplications(withBundleIdentifier: "io.ghostrev.oldhabits").isEmpty {
    fail("Quit Old Habits first. The running copy would answer the same shortcut.")
}

/// Wraps one of our built programs as an app of its own.
func makeApp(_ program: String, at app: URL, id: String) throws {
    let mac = app.appending(path: "Contents/MacOS")
    try FileManager.default.createDirectory(at: mac, withIntermediateDirectories: true)
    try FileManager.default.copyItem(at: here.appending(path: program), to: mac.appending(path: program))
    let info: NSDictionary = ["CFBundleIdentifier": id, "CFBundleName": program, "CFBundleExecutable": program, "CFBundlePackageType": "APPL"]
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
do {
    try makeApp("StandIn", at: standIn, id: id)
    try makeApp("OldHabits", at: checked, id: "io.ghostrev.oldhabits.check")
    try Data().write(to: saidFile)
} catch { fail("Could not build the test apps: \(error)") }
var read = 0
/// What Old Habits wrote since the last time `read` was moved.
func said() -> String { String(((try? String(contentsOf: saidFile, encoding: .utf8)) ?? "").dropFirst(read)) }
settings.removePersistentDomain(forName: "io.ghostrev.oldhabits.livecheck")
guard let habits = start(checked, ["--only", id, "--log", saidFile.path]) else { fail("Could not start Old Habits") }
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

func finder(_ line: String) -> String {
    NSAppleScript(source: "with timeout of 5 seconds\ntell application \"Finder\" to \(line)\nend timeout")?.executeAndReturnError(nil).stringValue ?? ""
}

/// Opens a scratch folder in Finder, presses the shortcut, types another folder and checks that Finder went there.
/// Typing is sent to Old Habits alone, so if the box is missing the keys go nowhere.
///
/// Started by us, so it borrows our permission to control Finder and no question pops up.
func checkAddressBar() {
    let habits = Process()
    habits.executableURL = here.appending(path: "OldHabits")
    habits.arguments = ["--only", "nobody.at.all"]
    do { try habits.run() } catch { fail("Could not start Old Habits: \(error)") }
    defer { habits.terminate() }
    wait(1)
    let first = work.appending(path: "start"), goal = work.appending(path: "it's the goal")
    for folder in [first, goal] { try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
    let source = CGEventSource(stateID: .hidSystemState)
    func shortcut(_ flag: CGEventFlags) {
        for down in [true, false] {
            let key = CGEvent(keyboardEventSource: source, virtualKey: 37, keyDown: down)
            key?.flags = flag
            key?.post(tap: .cghidEventTap)
        }
        wait(1)
    }
    func send(_ code: CGKeyCode, _ text: String? = nil) {
        for down in [true, false] {
            let key = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)
            key?.flags = []
            if let text { key?.keyboardSetUnicodeString(stringLength: text.utf16.count, unicodeString: Array(text.utf16)) }
            key?.postToPid(habits.processIdentifier)
        }
        wait(0.2)
    }
    func boxIsOpen() -> Bool {
        (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[CFString: Any]] ?? []).contains {
            $0[kCGWindowOwnerPID] as? pid_t == habits.processIdentifier && $0[kCGWindowLayer] as? Int == Int(CGWindowLevelForKey(.floatingWindow))
        }
    }
    func report(_ good: Bool, _ what: String) { if !good { failures += 1 }; print("\(good ? "PASS" : "FAIL") address bar: \(what)") }
    let where_ = "get POSIX path of (target of Finder window 1 as alias)"

    NSWorkspace.shared.open(first)
    wait(1.5)
    guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder", finder(where_).contains("/start") else {
        return report(false, "the scratch folder did not come to the front in Finder")
    }
    shortcut(.maskControl)
    report(boxIsOpen(), "Ctrl+L opens the box")
    send(53)
    wait(0.5)
    report(!boxIsOpen(), "Esc closes it")
    shortcut(.maskCommand)
    report(boxIsOpen(), "Cmd+L opens the box")
    send(0, goal.path)
    send(36)
    wait(1)
    report(finder(where_).contains("it's the goal"), "a typed path moves the Finder window")
    report(!boxIsOpen(), "the box is gone afterwards")
    if finder(where_).contains(work.lastPathComponent) { _ = finder("close Finder window 1") }
    // An app of our own, because on a Mac with nothing else open the app from before is Finder.
    let other = start(standIn, ["only has to be in front", work.appending(path: "other.log").path, "0"])
    defer { other?.forceTerminate() }
    wait(1.5)
    guard let other, NSWorkspace.shared.frontmostApplication?.processIdentifier == other.processIdentifier else {
        return report(false, "the throwaway app did not come to the front")
    }
    shortcut(.maskControl)
    report(!boxIsOpen(), "outside Finder the shortcut is left alone")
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
if wanted.isEmpty || wanted.contains("address bar") { checkAddressBar() }
settings.removePersistentDomain(forName: "io.ghostrev.oldhabits.livecheck")
let forget = Process()
forget.executableURL = URL(filePath: "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister")
forget.arguments = ["-u", standIn.path, checked.path]
try? forget.run(); forget.waitUntilExit()
try? FileManager.default.removeItem(at: work)
front?.activate()
print(failures == 0 ? "all good" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
