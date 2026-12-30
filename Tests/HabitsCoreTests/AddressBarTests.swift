import CoreGraphics
import Foundation
import Testing
@testable import HabitsCore

private let home = "/Users/me"
private let here = "/Users/me/Downloads"
private func run(_ text: String, in folder: String? = here, folders: Set<String> = [], files: Set<String> = []) -> Action {
    interpret(text, currentFolder: folder, home: home) {
        folders.contains($0) ? .folder : files.contains($0) ? .file : .missing
    }
}

@Test func everyToolOpensTheCurrentFolder() {
    for tool in Tool.allCases { #expect(run(tool.rawValue) == .open(tool, folder: here)) }
}
@Test func toolsIgnoreCaseSpacesAndATrailingDot() {
    #expect(run("  CMD ") == .open(.cmd, folder: here))
    #expect(run("code .") == .open(.code, folder: here))
}
@Test func toolWithOtherWordsIsNotATool() {
    #expect(run("code review", folders: [here + "/code review"]) == .goTo(here + "/code review"))
}
@Test func toolNameBeatsAFolderButDotSlashReachesIt() {
    let folders: Set = [here + "/code"]
    #expect(run("code", folders: folders) == .open(.code, folder: here))
    #expect(run("./code", folders: folders) == .goTo(here + "/code"))
}
@Test func pathsResolve() {
    #expect(run("~", folders: [home]) == .goTo(home))
    #expect(run("~/Developer/", folders: [home + "/Developer"]) == .goTo(home + "/Developer"))
    #expect(run("..", folders: [home]) == .goTo(home))
    #expect(run("/tmp", folders: ["/tmp"]) == .goTo("/tmp"))
    #expect(run("'/a b'", folders: ["/a b"]) == .goTo("/a b"))
    #expect(run("/", folders: ["/"]) == .goTo("/"))
    #expect(run("a.txt", files: [here + "/a.txt"]) == .openFile(here + "/a.txt"))
}
@Test func terminalIsCmd() {
    #expect(run("terminal") == .open(.cmd, folder: here))
    #expect(run("Terminal .") == .open(.cmd, folder: here))
    #expect(run("./terminal", folders: [here + "/terminal"]) == .goTo(here + "/terminal"))
}
@Test func pathsPastedFromATerminal() {
    let folders: Set = [here + "/My Folder", here + "/a (1)", here + #"/odd\ name"#]
    #expect(run(#"My\ Folder"#, folders: folders) == .goTo(here + "/My Folder"))
    #expect(run(#"~/Downloads/a\ \(1\)/"#, folders: folders) == .goTo(here + "/a (1)"))
    // A name that really has a backslash in it is taken as it is.
    #expect(run(#"odd\ name"#, folders: folders) == .goTo(here + #"/odd\ name"#))
    #expect(run(#"no\ such"#) == .problem(#"No command or folder called no\ such"#))
}
@Test func pathsPastedAsLinks() {
    #expect(run("file:///Users/me/Downloads/My%20Folder", folders: [here + "/My Folder"]) == .goTo(here + "/My Folder"))
    #expect(run("file:///Users/me/Downloads/My Folder/", folders: [here + "/My Folder"]) == .goTo(here + "/My Folder"))
    #expect(run("FILE:///tmp/a.txt", in: nil, files: ["/tmp/a.txt"]) == .openFile("/tmp/a.txt"))
}
@Test func windowsNetworkFolders() {
    func address(_ text: String) -> String? {
        guard case .connect(let url) = run(text, in: nil) else { return nil }
        return url.absoluteString
    }
    #expect(address(#"\\server\share"#) == "smb://server/share")
    #expect(address(#"\\server\Team files\2026\"#) == "smb://server/Team%20files/2026")
    #expect(address(#"\\192.168.1.5"#) == "smb://192.168.1.5")
    #expect(address(#"\\nas.local/media/films"#) == "smb://nas.local/media/films")
    // Nothing in a name may turn into another part of the address, such as a user or a port.
    #expect(address(#"\\server\a?b#c%d"#) == "smb://server/a%3Fb%23c%25d")
    for text in [#"\\"#, #"\\\"#, #"\\me:pw@server\share"#, #"\\a b\share"#] {
        guard case .problem = run(text) else { Issue.record("expected a problem for \(text)"); continue }
    }
}
@Test func leavingItAloneDoesNothing() {
    #expect(run("") == .nothing)
    #expect(run("~/Downloads") == .nothing)
    #expect(run("cmd", in: here + "/") == .open(.cmd, folder: here + "/"))
}
@Test func problemsKeepTheBoxOpen() {
    #expect(run("nope") == .problem("No command or folder called nope"))
    for text in ["cmd", "stuff"] {
        guard case .problem = run(text, in: nil) else { Issue.record("expected a problem for \(text)"); continue }
    }
    #expect(run("~", in: nil, folders: [home]) == .goTo(home))
}
@Test func displayShortensHomeOnly() {
    #expect(display("/Users/me/Downloads/", home: home) == "~/Downloads")
    #expect(display("/Users/me/", home: home) == "~")
    #expect(display("/Users/meow", home: home) == "/Users/meow")
}
@Test func quoting() {
    #expect(appleScriptQuoted(#"a"b\c"#) == #""a\"b\\c""#)
    #expect(shellQuoted("it's") == #"'it'\''s'"#)
}
/// To Swift, a quote with an accent on it is another character than a quote. To a shell it still ends the text.
@Test func quotesWithAnAccentOnThemAreQuotesToo() {
    for mark in ["\u{301}", "\u{200D}", "\u{FE0F}", "\u{20DD}", "\u{1F3FB}"] {
        #expect(shellQuoted("'" + mark).utf8.elementsEqual((#"''\''"# + mark + "'").utf8))
        #expect(appleScriptQuoted("\"" + mark).utf8.elementsEqual((#""\""# + mark + "\"").utf8))
        #expect(appleScriptQuoted("\\" + mark).utf8.elementsEqual((#""\\"# + mark + "\"").utf8))
    }
}

/// Runs the real launcher with a stand-in `claude`, in folders whose names try to break the quoting, for somebody
/// whose own `cd` cannot handle `--`.
@Test(arguments: ["it's $(touch pwned) \"x\"", "a'\u{301}; touch pwned; echo '\u{301}", "a'\u{200D}\ntouch pwned\necho '\u{200D}"])
func claudeLauncherStartsInTheFolderAndCleansUp(name: String) throws {
    let fm = FileManager.default
    let base = fm.temporaryDirectory.appending(path: UUID().uuidString)
    let folder = base.appending(path: name)
    try fm.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: base) }
    let out = base.appending(path: "cwd").path
    let script = base.appending(path: "run.command")
    let body = claudeLauncher(folder: folder.path)
        .replacingOccurrences(of: "#!/bin/zsh -il", with: "#!/bin/zsh -f\ncd() { builtin cd \"$1\"; }\nclaude() { pwd -P > '\(out)'; }")
        .replacingOccurrences(of: "exec /bin/zsh -il", with: "")
    try body.write(to: script, atomically: true, encoding: .utf8)
    let p = Process(); p.executableURL = URL(filePath: "/bin/zsh"); p.arguments = ["-f", script.path]
    p.currentDirectoryURL = base
    try p.run(); p.waitUntilExit()
    let cwd = try? String(contentsOfFile: out, encoding: .utf8).trimmingCharacters(in: .newlines)
    #expect(cwd?.hasSuffix(folder.lastPathComponent) == true)
    #expect(!fm.fileExists(atPath: script.path))
    #expect(!fm.fileExists(atPath: base.appending(path: "pwned").path))
}

@Test func boxSitsAtTheTopOfTheFinderWindow() {
    let size = CGSize(width: 600, height: 80), screen = CGRect(x: 0, y: 0, width: 1920, height: 1080)
    let f = boxFrame(size: size, finderWindow: CGRect(x: 100, y: 200, width: 1000, height: 600), mainScreenHeight: 1080, screens: [screen])
    #expect(f == CGRect(x: 300, y: 792, width: 600, height: 80))
}
@Test func boxStaysOnTheScreenTheWindowIsOn() {
    let size = CGSize(width: 600, height: 80)
    let screens = [CGRect(x: 0, y: 0, width: 1470, height: 956), CGRect(x: 1470, y: 0, width: 1920, height: 1080)]
    let f = boxFrame(size: size, finderWindow: CGRect(x: 3200, y: -100, width: 400, height: 500), mainScreenHeight: 956, screens: screens)
    #expect(screens[1].contains(f))
    #expect(screens[0].contains(boxFrame(size: size, finderWindow: nil, mainScreenHeight: 956, screens: screens)))
}
