import Foundation

/// What Ctrl+X took, and the clipboard's number right after. macOS gives the clipboard a new number whenever
/// anything is copied, so another number means the person has moved on. What is on it is never read.
public struct Cut: Equatable, Sendable {
    public let files: [String], clipboard: Int
    public init(files: [String], clipboard: Int) { self.files = files; self.clipboard = clipboard }
}

/// Whether a file is there. macOS can refuse to say, and that is never the same as "no".
public enum Presence: Sendable { case there, gone, unknown }

public enum Paste: Equatable, Sendable {
    case nothing
    case problem(String)
    /// `taken` are the files whose name is already used in that folder. Only the person can say what happens to those.
    case move([String], taken: [String])
}

public func paste(_ cut: Cut?, into folder: String?, clipboard: Int, presence: (String) -> Presence) -> Paste {
    guard let cut, cut.clipboard == clipboard else { return .nothing }
    guard let folder = folder.map(standardize) else {
        return .problem("This Finder view isn't a folder, so nothing can be pasted here.")
    }
    let left = cut.files.map(standardize).filter { presence($0) != .gone }
    if left.isEmpty { return .problem("What you cut isn't there any more.") }
    // In a list you can select a folder and something inside it. That goes along with its folder.
    let whole = left.filter { file in !left.contains { isInside(file, $0) } }
    let files = whole.filter { parent(of: $0) != folder }
    if files.isEmpty { return .nothing }

    if let disk = files.first(where: { $0 == "/" || parent(of: $0) == "/Volumes" }) {
        return .problem("“\(name(of: disk))” is a whole disk, and those can't be moved.")
    }
    if let itself = files.first(where: { folder == $0 || isInside(folder, $0) }) {
        return .problem("“\(name(of: itself))” can't be moved into itself.")
    }
    var names: Set<String> = []
    // Most Macs treat a.txt and A.txt as the same name.
    if let twin = files.first(where: { !names.insert(name(of: $0).lowercased()).inserted }) {
        return .problem("Two of these files are called “\(name(of: twin))”, so they can't go in one folder.")
    }
    let taken = files.filter { presence(path(of: $0, in: folder)) == .there }
    // Replacing puts what is there in the Bin, and that must never have one of these files in it.
    let places = taken.map { path(of: $0, in: folder).lowercased() }
    if let inside = files.first(where: { file in places.contains { isInside(file.lowercased(), $0) } }) {
        return .problem("“\(name(of: inside))” is inside a folder that would be replaced.")
    }
    return .move(files, taken: taken)
}

/// What became of one file after Finder said it was done.
public enum Outcome: Equatable, Sendable {
    case moved
    /// It is on another disk now, and Finder left the original where it was.
    case copied
    /// Something arrived on another disk, but it may be half a copy. Both stay.
    case inBoth
    case stayed
}

/// What a file or folder looks like from the outside. Looking inside would take a permission.
public struct Facts: Equatable, Sendable {
    let isFile: Bool, size: Int64, born: Double, changed: Double
    public init(isFile: Bool, size: Int64, born: Double, changed: Double) {
        self.isFile = isFile; self.size = size; self.born = born; self.changed = changed
    }
}

/// Finder says all went well when somebody stops a copy halfway, and leaves what it has. But it gives a copy the dates of
/// the original only at the very end. Until then the copy is born on 24 January 1984.
public func isWhole(_ copy: Facts, copyOf original: Facts) -> Bool {
    func isBusy(_ facts: Facts) -> Bool { abs(facts.born - 443_779_200) < 24 * 60 * 60 }
    // USB sticks can keep time in steps of two seconds.
    return abs(copy.changed - original.changed) <= 2 && (!original.isFile || copy.size == original.size) && (!isBusy(copy) || isBusy(original))
}

/// The original of a copied file goes in the Bin next, so "copied" needs every sign to agree. The name has to have
/// been free before, or `arrived` says nothing.
public func outcome(original: Presence, arrived: Presence, finderIsHappy: Bool, isWhole: Bool, sameDisk: Bool) -> Outcome {
    switch (original, arrived) {
    case (.gone, .there): .moved
    case (.there, .there) where !sameDisk: finderIsHappy && isWhole ? .copied : .inBoth
    // Not allowed to look at one of the two, so all there is to go on is Finder's word.
    case (.unknown, .there), (.unknown, .unknown), (.gone, .unknown): finderIsHappy ? .moved : .stayed
    default: .stayed
    }
}

public struct Moved: Equatable, Sendable {
    public let from: String, to: String
    public init(from: String, to: String) { self.from = from; self.to = to }
}

public enum TakeBack: Equatable, Sendable {
    case nothing
    case problem(String)
    case move([Trip])
    public struct Trip: Equatable, Sendable { public let files: [String], folder: String }
}

/// Everything goes back where it was, or nothing does.
public func takeBack(_ moved: [Moved], presence: (String) -> Presence) -> TakeBack {
    var trips: [TakeBack.Trip] = []
    for home in moved.map({ parent(of: $0.from) }).reduce(into: [String](), { if !$0.contains($1) { $0.append($1) } }) {
        if presence(home) == .gone { return .problem("The folder “\(name(of: home))” isn't there any more.") }
        let files = moved.filter { parent(of: $0.from) == home }.map(\.to)
        switch paste(Cut(files: files, clipboard: 0), into: home, clipboard: 0, presence: presence) {
        case .nothing: continue
        case .problem(let why): return .problem(why)
        case .move(let files, let taken):
            if let first = taken.first { return .problem("There is another “\(name(of: first))” where it was.") }
            trips.append(.init(files: files, folder: home))
        }
    }
    return trips.isEmpty ? .nothing : .move(trips)
}

/// Where a file ends up when it goes in this folder.
public func path(of file: String, in folder: String) -> String { standardize(folder + "/" + name(of: file)) }

/// Where a file is, from the name Finder gives it.
public func pathOnDisk(finderName: String, in folder: String) -> String {
    path(of: finderName.replacingEvery("/", with: ":"), in: folder)
}

/// On macOS 15 Finder can write a path as /.nofollow/Users/me/Desktop. It is the same place, but given back to Finder it
/// counts as part of the system, and moving a file from there takes a password.
public func pathFromFinder(_ path: String) -> String {
    path.hasPrefix("/.nofollow/") ? String(path.dropFirst("/.nofollow".count)) : path
}

/// Which file is really selected. Finder can be asked in two ways, and each can be wrong: by name, two disks with the
/// same name look alike, and `resolved` has followed a symlink to the file it points to. nil when they don't fit.
public func selected(byName: String, resolved: String?, sameFile: Bool, isSymlink: Bool, disksLookAlike: Bool) -> String? {
    guard let resolved else { return disksLookAlike ? nil : byName }
    if sameFile { return isSymlink ? byName : resolved }
    return !isSymlink && name(of: byName) == name(of: resolved) ? resolved : nil
}

/// What the person sees after a cut, because Finder itself shows nothing.
public func cutNote(_ files: [String]) -> String { files.count == 1 ? "\(inWords(files)) is cut" : "\(inWords(files)) are cut" }

/// Said when copies were made and the originals are still there. After Ctrl+Z the "original" is the one to get rid of.
public func copiesNote(_ files: [String], onNetworkDisk: Bool, undoing: Bool = false) -> String {
    let one = files.count == 1, what = inWords(files), originals = one ? "The original is still where it was" : "The originals are still where they were"
    switch (onNetworkDisk, undoing) {
    case (true, false): return "\(what) \(one ? "was" : "were") copied and not moved. \(originals), because a network disk has no Bin."
    case (false, false): return "\(what) \(one ? "is" : "are") in both places now. \(originals), and the \(one ? "copy" : "copies") may not be complete."
    case (true, true): return "\(what) \(one ? "is back where it was. The one" : "are back where they were. The ones") on the network disk \(one ? "is" : "are") still there too, because that disk has no Bin."
    case (false, true): return "\(what) \(one ? "is" : "are") in both places now, and what came back may not be complete."
    }
}

private func inWords(_ files: [String]) -> String {
    files.count == 1 ? "“\(name(of: files[0]).replacingEvery(":", with: "/"))”" : "\(files.count) items"
}

public func name(of path: String) -> String { pathParts(path).last ?? "/" }

private func parent(of path: String) -> String { standardize(path + "/..") }

private func isInside(_ path: String, _ folder: String) -> Bool {
    let path = pathParts(path), folder = pathParts(folder)
    return path.count > folder.count && path.starts(with: folder)
}
