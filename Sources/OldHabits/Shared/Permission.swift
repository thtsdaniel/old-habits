import AppKit

enum Permission {
    static func openSettings(_ pane: String) {
        URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)").map { _ = NSWorkspace.shared.open($0) }
    }

    /// May we ask Finder things? Shows the system's question the first time, which can sit there until it is
    /// answered, so never call it on the main thread.
    static func finder() -> Bool {
        let target = NSAppleEventDescriptor(bundleIdentifier: "com.apple.finder")
        guard let address = target.aeDesc else { return false }
        return AEDeterminePermissionToAutomateTarget(address, typeWildCard, typeWildCard, true) == noErr
    }
}
