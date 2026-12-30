import HabitsCore
import AppKit

enum Opener {
    private static let terminal = "com.apple.Terminal"

    /// `done` gets nil when the app took the folder, or a sentence to show.
    static func open(_ tool: Tool, folder: String, done: @escaping (String?) -> Void) {
        let folderURL = URL(filePath: folder, directoryHint: .isDirectory)
        switch tool {
        case .cmd: open(folderURL, with: terminal, name: "Terminal", done: done)
        case .code: open(folderURL, with: "com.microsoft.VSCode", name: "VS Code", done: done)
        case .cursor: open(folderURL, with: "com.todesktop.230313mzl4w4u92", name: "Cursor", done: done)
        case .claude:
            do {
                let script = FileManager.default.temporaryDirectory.appending(path: "claude-\(UUID().uuidString).command")
                try claudeLauncher(folder: folder).write(to: script, atomically: true, encoding: .utf8)
                try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
                open(script, with: terminal, name: "Terminal", done: done)
            } catch { done("Couldn't start Claude Code: \(error.localizedDescription)") }
        }
    }

    private static func open(_ url: URL, with bundleID: String, name: String, done: @escaping (String?) -> Void) {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return done("\(name) isn't installed")
        }
        NSWorkspace.shared.open([url], withApplicationAt: app, configuration: .init()) { _, error in
            DispatchQueue.main.async { done(error.map { "\(name) didn't open: \($0.localizedDescription)" }) }
        }
    }
}
