import SwiftUI
import HabitsCore

/// The Windows key, "cmd", Enter. A Mac calls it Terminal, and Spotlight can't be given another name for an app, so
/// this puts a small app called cmd where Spotlight looks. All it does is open a Terminal window.
final class SpotlightCmd: Habit {
    let id = "spotlightCmd"
    let look = HabitLook(title: "“cmd” in Spotlight", detail: "Opens Terminal", symbol: "terminal.fill", tint: .indigo)
    private(set) var problem: String?

    private let ours = Bundle.main.bundleURL.appending(path: "Contents/Helpers/cmd.app")
    /// A folder of its own, so it never meets an app called cmd that somebody already had.
    private let folder: URL?

    init(folder: URL?) { self.folder = folder }

    func start() { set(on: true) }
    func stop() { set(on: false) }

    private func set(on: Bool) {
        problem = nil
        guard let folder else { return }
        let files = FileManager.default, app = folder.appending(path: "cmd.app")
        // Read from the file, because `Bundle` remembers an app it has seen before. One without an id isn't ours either.
        let there = files.fileExists(atPath: app.path)
            ? NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist"))?["CFBundleIdentifier"] as? String ?? "" : nil
        do {
            switch cmdApp(on: on, there: there, upToDate: files.contentsEqual(atPath: ours.path, andPath: app.path)) {
            case .leaveAlone: return
            case .add, .replace:
                // The new one is complete before the old one goes, so a full disk never leaves half an app.
                let fresh = folder.appending(path: ".cmd (new).app")
                try? files.removeItem(at: fresh)
                try files.createDirectory(at: folder, withIntermediateDirectories: true)
                try files.copyItem(at: ours, to: fresh)
                if there != nil { try files.removeItem(at: app) }
                try files.moveItem(at: fresh, to: app)
            case .remove:
                try files.removeItem(at: app)
                // Only goes when it is empty.
                rmdir(folder.path)
            }
            Log.write("cmd in Spotlight: \(on ? "added" : "removed")")
        } catch {
            Log.write("cmd in Spotlight: \(error)")
            if on { problem = "Couldn't add it to your Applications" }
        }
    }
}
