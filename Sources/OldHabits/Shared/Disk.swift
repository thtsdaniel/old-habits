import Foundation
import HabitsCore

enum Disk {
    /// Network disks have no Bin, so whatever is thrown away there is gone.
    static func hasBin(_ path: String) -> Bool {
        var info = statfs()
        return statfs(path, &info) == 0 && info.f_flags & UInt32(MNT_LOCAL) != 0
    }

    /// Whether two paths lead to one and the same file, symlinks followed.
    static func isSameFile(_ one: String, _ other: String) -> Bool {
        var a = stat(), b = stat()
        return one == other || stat(one, &a) == 0 && stat(other, &b) == 0 && a.st_dev == b.st_dev && a.st_ino == b.st_ino
    }

    static func isSymlink(_ path: String) -> Bool {
        var info = stat()
        return lstat(path, &info) == 0 && info.st_mode & S_IFMT == S_IFLNK
    }

    /// Two camera cards called Untitled, for one. macOS has hidden disks too, and those only matter when one that people
    /// can see is called the same.
    static var someLookAlike: Bool {
        let keys: Set<URLResourceKey> = [.volumeNameKey, .volumeIsBrowsableKey]
        let disks = (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: Array(keys)) ?? []).map { disk in
            let facts = try? disk.resourceValues(forKeys: keys)
            return (name: facts?.volumeName ?? disk.lastPathComponent, isHidden: facts?.volumeIsBrowsable == false)
        }
        return Dictionary(grouping: disks, by: \.name).values.contains { $0.count > 1 && !$0.allSatisfy(\.isHidden) }
    }
}

extension Presence {
    /// Looks at the name itself, so a symlink to nowhere is there.
    init(at path: String) {
        var info = stat()
        if lstat(path, &info) == 0 { self = .there } else { self = errno == ENOENT || errno == ENOTDIR ? .gone : .unknown }
    }
}

extension Facts {
    init?(at path: String) {
        var info = stat()
        guard lstat(path, &info) == 0 else { return nil }
        func seconds(_ time: timespec) -> Double { Double(time.tv_sec) + Double(time.tv_nsec) / 1e9 }
        self.init(isFile: info.st_mode & S_IFMT == S_IFREG, size: info.st_size, born: seconds(info.st_birthtimespec), changed: seconds(info.st_mtimespec))
    }
}
