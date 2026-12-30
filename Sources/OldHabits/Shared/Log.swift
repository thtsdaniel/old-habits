import Foundation
import os

/// Goes to the system log and nowhere else. Read it with:
///   /usr/bin/log show --last 1h --info --predicate 'subsystem == "io.ghostrev.oldhabits"'
enum Log {
    /// The live check reads this copy.
    static var copy: FileHandle?
    private static let logger = Logger(subsystem: "io.ghostrev.oldhabits", category: "habits")

    static func write(_ message: String) {
        logger.info("\(message, privacy: .public)")
        copy?.write(Data((message + "\n").utf8))
    }
}
