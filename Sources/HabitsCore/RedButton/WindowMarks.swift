/// What the window server has noted about one window. Seen on macOS 27.3 for open, minimised, closed, hidden and
/// full screen windows, on the Space that is showing and on others.
public struct WindowMarks: Equatable, Sendable {
    /// Up on some Space, whether or not that Space is showing.
    public let isUp: Bool
    public let isMinimised: Bool
    public var isOpen: Bool { isUp || isMinimised }

    public init(tags: UInt64, attributes: UInt64) {
        isUp = attributes & 0x2 != 0
        isMinimised = tags & 0x1000_0000_0000_0000 != 0
    }
}
