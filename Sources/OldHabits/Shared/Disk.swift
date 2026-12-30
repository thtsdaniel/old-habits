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

    /// Two camera cards called Untitled, for one.
    static var someLookAlike: Bool {
        let names = (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: [.volumeNameKey]) ?? [])
            .map { (try? $0.resourceValues(forKeys: [.volumeNameKey]))?.volumeName ?? $0.lastPathComponent }
        return Set(names).count < names.count
    }
}

extension Presence {
    /// Looks at the name itself, so a symlink to nowhere is there.
    init(at path: String) {
        var info = stat()
        if lstat(path, &info) == 0 { self = .there } else { self = errno == ENOENT || errno == ENOTDIR ? .gone : .unknown }
    }
}
