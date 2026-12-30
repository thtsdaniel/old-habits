import Foundation

/// The words the box understands. Typing one opens that tool in the Finder window's folder.
public enum Tool: String, CaseIterable, Sendable {
    case cmd, code, cursor, claude

    init?(typed word: String) {
        let word = word.lowercased()
        self.init(rawValue: word == "terminal" ? "cmd" : word)
    }
}

public enum PathKind: Sendable { case missing, file, folder }

public enum Action: Equatable, Sendable {
    /// Open the tool in this folder.
    case open(Tool, folder: String)
    /// Point the Finder window at this folder.
    case goTo(String)
    /// Open this file in its own app, as Windows does.
    case openFile(String)
    /// Connect to this network folder.
    case connect(URL)
    /// Nothing to do: empty line, or the path was left as it was.
    case nothing
    /// Keep the box open and say why.
    case problem(String)
}

/// Turns what was typed into an action. A tool name always wins over a folder of the same name;
/// `./code` still reaches the folder.
public func interpret(
    _ text: String,
    currentFolder: String?,
    home: String,
    kind: (String) -> PathKind
) -> Action {
    var typed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if typed.isEmpty { return .nothing }

    // `code .` is the habit from a terminal, and here "." is the folder anyway.
    let words = typed.split(separator: " ").map(String.init)
    if let first = words.first, let tool = Tool(typed: first),
       words.count == 1 || words.dropFirst().elementsEqual(["."]) {
        guard let currentFolder else { return .problem("This Finder view isn't a folder") }
        return .open(tool, folder: currentFolder)
    }

    if typed.count > 1, let quote = typed.first, quote == "\"" || quote == "'", typed.last == quote {
        typed = String(typed.dropFirst().dropLast())
    }
    if typed.hasPrefix(#"\\"#) {
        return networkFolder(typed).map(Action.connect) ?? .problem(#"Type a network folder like \\server\folder"#)
    }
    if typed.lowercased().hasPrefix("file://"), let link = URL(string: typed) { typed = link.path(percentEncoded: false) }

    // A path copied from a terminal has a backslash before every space. As it is comes first, because a name can
    // have a backslash of its own.
    for text in typed.contains("\\") ? [typed, typed.replacing(/\\(.)/) { $0.1 }] : [typed] {
        guard let path = resolve(text, currentFolder: currentFolder, home: home) else {
            return .problem("This Finder view isn't a folder, so type a full path")
        }
        if let currentFolder, path == standardize(currentFolder) { return .nothing }
        switch kind(path) {
        case .folder: return .goTo(path)
        case .file: return .openFile(path)
        case .missing: continue
        }
    }
    return .problem("No command or folder called \(typed)")
}

/// `\\server\folder`, the way Windows writes it, as an address macOS can connect to.
func networkFolder(_ typed: String) -> URL? {
    let parts = typed.split { $0 == "\\" || $0 == "/" }.map(String.init)
    // Only a plain name or number, so nothing typed can turn into a user, a password or a port.
    guard let server = parts.first, server.allSatisfy({ $0.isLetter || $0.isNumber || ".-_".contains($0) }) else { return nil }
    var address = URLComponents()
    address.scheme = "smb"
    address.host = server
    address.path = parts.dropFirst().map { "/" + $0 }.joined()
    return address.url
}

func resolve(_ typed: String, currentFolder: String?, home: String) -> String? {
    if typed == "~" { return standardize(home) }
    if typed.hasPrefix("~/") { return standardize(home + "/" + typed.dropFirst(2)) }
    if typed.hasPrefix("/") { return standardize(typed) }
    return currentFolder.map { standardize($0 + "/" + typed) }
}

/// Removes `.`, `..`, doubled and trailing slashes without touching the disk or following links.
func standardize(_ path: String) -> String {
    var parts: [String] = []
    for part in pathParts(path) where part != "." {
        if part == ".." { _ = parts.popLast() } else { parts.append(part) }
    }
    return "/" + parts.joined(separator: "/")
}

/// The names in a path. Split by byte, because a name can start with an accent, and Swift takes that and the slash before
/// it for one other character.
func pathParts(_ path: String) -> [String] { path.utf8.split(separator: UInt8(ascii: "/")).map { String(Substring($0)) } }

/// What the box shows: the home folder as `~`, no trailing slash.
public func display(_ path: String, home: String) -> String {
    let path = standardize(path), home = standardize(home)
    if path == home { return "~" }
    return path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
}
