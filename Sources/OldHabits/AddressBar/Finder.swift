import AppKit
import HabitsCore

enum Finder {
    static let id = "com.apple.finder"
    struct Front { var folder: String?; var window: CGRect? }
    struct Failure: Error { let why: String }

    static func front() throws -> Front {
        let result = try run(frontFolderScript)
        let path = result.atIndex(1)?.stringValue ?? ""
        var window: CGRect?
        if result.numberOfItems == 5 {
            let n = (2...5).map { CGFloat(result.atIndex($0)?.int32Value ?? 0) }
            window = CGRect(x: n[0], y: n[1], width: n[2] - n[0], height: n[3] - n[1])
        }
        return Front(folder: path.isEmpty ? nil : path, window: window)
    }

    static func go(to folder: String) throws { _ = try run(goToScript(folder)) }

    private static func run(_ source: String) throws -> NSAppleEventDescriptor {
        var error: NSDictionary?
        guard let result = NSAppleScript(source: source)?.executeAndReturnError(&error), error == nil else {
            throw Failure(why: error?[NSAppleScript.errorMessage] as? String ?? "Finder didn't answer")
        }
        return result
    }
}
