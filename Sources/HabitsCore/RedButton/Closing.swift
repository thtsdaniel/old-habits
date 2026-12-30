import Foundation

/// What can be seen of one app at one moment.
public struct Sighting: Equatable, Sendable {
    public enum Windows: Equatable, Sendable {
        case open(Int)
        /// No ordinary window, but something else of the app is showing, and that may be one.
        case maybe
        case none
        /// macOS did not say. Never a reason to quit.
        case unknown
    }
    public var windows: Windows
    public var hidden: Bool
    public init(windows: Windows, hidden: Bool = false) {
        self.windows = windows
        self.hidden = hidden
    }
}

public enum Verdict: Equatable, Sendable { case keepLooking, leaveAlone, quit }

/// Follows one app from "it looks like its last window is closing" to a decision.
///
/// It never trusts the click or the first look. A window can vanish for a second while an app goes full
/// screen, an app can hide instead of closing, and a save question can keep the window there.
public struct Closing: Sendable {
    public enum Cause: Sendable {
        /// The person pressed the red button.
        case redButton
        /// The app's last window went away some other way, such as Cmd+W.
        case windowGone
    }

    /// How long the windows must stay gone. Much longer without a click, because then the app may only be between two
    /// windows: going full screen, or loading after its login window closed.
    static func wait(_ cause: Cause) -> TimeInterval { cause == .redButton ? 1 : 10 }
    /// After a click, how long to give the window to close before deciding it was not going to.
    static let patience: TimeInterval = 3
    /// An app that hides itself on the red button does it at once. Later than this, a person did it (Cmd+H).
    static let hidesWithin: TimeInterval = 0.75
    /// Stop following an app that never gives a clear answer.
    static let giveUp: TimeInterval = 30

    public let cause: Cause
    /// Windows the app had when the red button was pressed.
    let openBefore: Int
    let began: TimeInterval
    var goneSince: TimeInterval?

    public init(cause: Cause, openBefore: Int = 1, at now: TimeInterval) {
        self.cause = cause
        self.openBefore = openBefore
        began = now
    }

    public mutating func look(_ sighting: Sighting, at now: TimeInterval) -> Verdict {
        if now - began > Self.giveUp { return .leaveAlone }
        if sighting.hidden {
            guard hidItself(at: now) else { return .leaveAlone }
        } else {
            switch sighting.windows {
            case .unknown:
                return .keepLooking
            case .maybe:
                // A menu or a tip goes away by itself, and only then does the wait start. A window doesn't.
                goneSince = nil
                return cause == .redButton && now - began > Self.patience ? .leaveAlone : .keepLooking
            case .open:
                // Back after being gone, or never gone: not a close.
                if goneSince != nil || cause == .windowGone { return .leaveAlone }
                return now - began > Self.patience ? .leaveAlone : .keepLooking
            case .none:
                break
            }
        }
        let since = goneSince ?? now
        goneSince = since
        return now - since >= Self.wait(cause) ? .quit : .keepLooking
    }

    /// Discord and others answer the red button by hiding, with their one window still there. Hidden with more
    /// windows open, or hidden without a click, is somebody using Cmd+H.
    private func hidItself(at now: TimeInterval) -> Bool {
        guard cause == .redButton, openBefore <= 1 else { return false }
        return goneSince != nil || now - began <= Self.hidesWithin
    }
}
