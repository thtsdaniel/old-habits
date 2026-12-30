import Foundation
import HabitsCore

/// Moves files through Finder, then looks at the disk to see what really happened: when one file of many can't go,
/// Finder moves the rest and doesn't say which one it was. Waits for Finder, so never on the main thread.
enum Mover {
    struct Result {
        var moved: [Moved] = []
        /// Copied, but the original is on a network disk and stays.
        var copied: [Moved] = []
        /// Arrived, perhaps not completely, so the original stays.
        var unfinished: [Moved] = []
        /// What to tell the person, nil when all is well.
        var problem: String?
        mutating func add(_ sentence: String) { problem = [problem, sentence].compactMap { $0 }.joined(separator: " ") }
    }

    static func move(_ files: [String], to folder: String, replacing old: [String] = [], undoing: Bool = false) -> Result {
        var result = carry(files, to: folder, replacing: old)
        let left = result.copied + result.unfinished
        // The old one went first, to make room. If the new one never came, or not for certain, nobody should have to go
        // looking for it.
        let binned = old.filter { place in Presence(at: place) == .gone || left.contains { $0.to == place } }
        if let first = binned.first {
            result.add(binned.count == 1 ? "The old “\(name(of: first))” is in the Bin." : "\(binned.count) old files are in the Bin.")
        }
        for (files, onNetworkDisk) in [(result.unfinished, false), (result.copied, true)] where !files.isEmpty {
            result.add(copiesNote(files.map(\.from), onNetworkDisk: onNetworkDisk, undoing: undoing))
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

        var copied: [Moved] = []
        for file in files {
            let trip = Moved(from: file, to: path(of: file, in: folder))
            let isWhole = if let copy = Facts(at: trip.to), let original = Facts(at: file) { isWhole(copy, copyOf: original) } else { false }
            switch outcome(original: Presence(at: file), arrived: Presence(at: trip.to), finderIsHappy: happy, isWhole: isWhole, sameDisk: near.contains(file)) {
            case .moved: result.moved.append(trip)
            case .copied: copied.append(trip)
            case .inBoth: result.unfinished.append(trip)
            case .stayed: if happy, result.problem == nil { result.add("“\(name(of: file))” is still where it was.") }
            }
        }
        // To another disk Finder only ever copies. The originals go in the Bin, where they can be had back. Asked for each
        // file, because one cut can hold files from several disks.
        let hasBin = Dictionary(grouping: copied) { Disk.hasBin($0.from) }
        result.copied = hasBin[false] ?? []
        if let done = hasBin[true] {
            result.moved += done
            do { try Finder.moveToBin(done.map(\.from)) } catch { tell("Everything was copied, but the originals couldn't go in the Bin. ", error) }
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
