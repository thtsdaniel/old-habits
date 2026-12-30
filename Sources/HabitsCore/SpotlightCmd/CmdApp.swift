/// What to do about the small app called cmd when the habit is switched on or off.
public enum CmdApp: Equatable, Sendable {
    public static let id = "io.ghostrev.oldhabits.cmd"
    case add, replace, remove, leaveAlone
}

/// `there` is the id of the app already in that place, nil when there is none.
public func cmdApp(on: Bool, there: String?, upToDate: Bool) -> CmdApp {
    switch there {
    case nil: on ? .add : .leaveAlone
    case CmdApp.id: on ? (upToDate ? .leaveAlone : .replace) : .remove
    default: .leaveAlone
    }
}
