import CoreGraphics

/// Which apps the red button may quit.
public struct QuitRules: Equatable, Sendable {
    /// Finder has to keep running, and quitting ourselves would be silly.
    public static let never: Set<String> = ["com.apple.finder", "io.ghostrev.oldhabits"]

    /// Bundle ids the person told us to leave alone.
    public var leaveAlone: Set<String>
    /// When set, only apps whose id starts with this are touched. The live check uses it.
    public var only: String?

    public init(leaveAlone: Set<String> = [], only: String? = nil) {
        self.leaveAlone = leaveAlone
        self.only = only
    }

    /// An app without a Dock icon lives in the menu bar, and its little panel closing is not a goodbye.
    /// An app without an id could never be put on the leave-alone list, so it is left alone.
    public func mayQuit(bundleID: String?, hasDockIcon: Bool) -> Bool {
        guard hasDockIcon, let bundleID, !Self.never.contains(bundleID), !leaveAlone.contains(bundleID) else { return false }
        return only.map(bundleID.hasPrefix) ?? true
    }
}

/// Normal windows, windows that float on top, and alerts. Everything else sits on layers of its own.
public func isOrdinary(layer: Int) -> Bool { [0, 3, 8].contains(layer) }

/// Whether this certainly is a window, so that losing the last one starts a closer look. Very small ones are not, and
/// neither are menus and menu bar icons. Anything as big as a screen is, on whatever layer above the desktop: that is
/// how older games go full screen. A little is allowed for the notch.
public func countsAsWindow(layer: Int, size: CGSize, screens: [CGSize]) -> Bool {
    if isOrdinary(layer: layer) { return size.width >= 40 && size.height >= 40 }
    return layer > 0 && screens.contains { size.width >= $0.width && size.height >= $0.height * 0.9 }
}

/// What else can be a window: one that floats above everything (VLC does that), or one rolled up to its title (Stickies).
/// Not menu bar icons, which are no higher than the menu bar, nor the thin strips that apps keep for it. Those are as wide
/// as a screen, and it can be one that isn't there any more.
public func mayBeWindow(layer: Int, size: CGSize) -> Bool {
    guard layer >= 0, size.width >= 40 else { return false }
    return isOrdinary(layer: layer) ? size.height >= 40 || size.height >= 8 && size.width < 1000 : size.height >= 60
}

/// Whether a press and release was on the red button, in points counted down from the top left of the screen.
///
/// Apps put it in slightly different places, so the whole corner counts. The yellow button can be just inside it.
/// That is fine: this only starts a closer look, and a minimised window still counts as open.
public func isRedButton(down: CGPoint, up: CGPoint, window: CGRect) -> Bool {
    let corner = CGRect(x: window.minX, y: window.minY, width: 40, height: 48)
    return corner.contains(down) && corner.contains(up)
}
