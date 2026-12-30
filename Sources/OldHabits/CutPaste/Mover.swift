import Foundation
import HabitsCore

/// Moves files through Finder, then looks at the disk to see what really happened: when one file of many can't go,
/// Finder moves the rest and doesn't say which one it was. Waits for Finder, so never on the main thread.
enum Mover {
    struct Result {
        var moved: [Moved] = []
        /// Whether there are copies now with the originals still in place.
        var leftCopies = false
        /// What to tell the person, nil when all is well.
        var problem: String?
        mutating func add(_ sentence: String) { problem = [problem, sentence].compactMap { $0 }.joined(separator: " ") }
    }

    static func move(_ files: [String], to folder: String, replacing old: [String] = []) -> Result {
        var result = carry(files, to: folder, replacing: old)
        // The old one went first, to make room. If the new one never came, nobody should have to go looking for it.
        let binned = old.filter { Presence(at: $0) == .gone }
        if let first = binned.first {
            result.add(binned.count == 1 ? "The old “\(name(of: first))” is in the Bin." : "\(binned.count) old files are in the Bin.")
        }
        return result
    }

    private static func carry(_ files: [String], to folder: String, replacing old: [String]) -> Result {
        var result = Result(), happy = true
        func tell(_ prefix: String, _ error: Error) {
            happy = false
            let failure = error as? Finder.Failure
            if failure?.cancelled != true { result.add(prefix + (failure?.why ?? error.localizedDescription)) }
        }
        if !old.isEmpty {
            do { try Finder.moveToBin(old) } catch {
                tell("What is there now couldn't go in the Bin. ", error)
                return result
            }
        }
        let near = Set(files.filter { sameDisk($0, folder) })
        do { try Finder.move(files, to: folder) } catch { tell("", error) }

        var copied: [Moved] = [], inBoth: [String] = []
        for file in files {
            let place = path(of: file, in: folder)
            switch outcome(original: Presence(at: file), arrived: Presence(at: place), finderIsHappy: happy, sameDisk: near.contains(file)) {
            case .moved: result.moved.append(Moved(from: file, to: place))
            case .copied: copied.append(Moved(from: file, to: place))
            case .inBoth: inBoth.append(file)
            case .stayed: if happy, result.problem == nil { result.add("“\(name(of: file))” is still where it was.") }
            }
        }
        // To another disk Finder only ever copies. The originals go in the Bin, where they can be had back. Asked for each
        // file, because one cut can hold files from several disks.
        let hasBin = Dictionary(grouping: copied) { Disk.hasBin($0.from) }
        if let done = hasBin[true] {
            result.moved += done
            do { try Finder.moveToBin(done.map(\.from)) } catch { tell("Everything was copied, but the originals couldn't go in the Bin. ", error) }
        }
        for (files, onNetworkDisk) in [(inBoth, false), (hasBin[false, default: []].map(\.from), true)] where !files.isEmpty {
            result.leftCopies = true
            result.add(copiesNote(files, onNetworkDisk: onNetworkDisk))
        }
        return result
    }

    /// In doubt it says yes, because no is what lets an original go in the Bin.
    private static func sameDisk(_ file: String, _ folder: String) -> Bool {
        var one = stat(), other = stat()
        guard lstat(file, &one) == 0, stat(folder, &other) == 0 else { return true }
        return one.st_dev == other.st_dev
    }
}
