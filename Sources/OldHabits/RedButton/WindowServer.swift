import AppKit
import HabitsCore

/// Questions for the window server. It answers for every app at once, never waits for a busy one, and needs no
/// permission. Only positions, sizes and states are read. Titles and contents would need a permission.
enum WindowServer {
    struct Window { let id: CGWindowID; let pid: pid_t; let layer: Int; let frame: CGRect; let isCertain: Bool }

    /// The windows that count and are on screen, front to back. nil when macOS does not say, which is not the same as none.
    static func windowsOnScreen() -> [Window]? { list(onScreenOnly: true)?.filter(\.isCertain) }

    /// Also has what only may be a window.
    private static func list(onScreenOnly: Bool) -> [Window]? {
        let options: CGWindowListOption = onScreenOnly ? [.optionOnScreenOnly, .excludeDesktopElements] : [.optionAll, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[CFString: Any]], !list.isEmpty else { return nil }
        let screens = NSScreen.screens.map(\.frame.size)
        return list.compactMap { info in
            guard let layer = info[kCGWindowLayer] as? Int, (info[kCGWindowAlpha] as? Double ?? 1) > 0,
                  let id = info[kCGWindowNumber] as? CGWindowID, let pid = info[kCGWindowOwnerPID] as? pid_t,
                  let bounds = info[kCGWindowBounds] as? NSDictionary, let frame = CGRect(dictionaryRepresentation: bounds) else { return nil }
            let isCertain = countsAsWindow(layer: layer, size: frame.size, screens: screens)
            guard isCertain || mayBeWindow(layer: layer, size: frame.size, screens: screens) else { return nil }
            return Window(id: id, pid: pid, layer: layer, frame: frame, isCertain: isCertain)
        }
    }

    /// How many windows an app has open, on any Space, minimised ones included.
    static func openWindows(of pid: pid_t) -> Sighting.Windows {
        guard let all = list(onScreenOnly: false) else { return .unknown }
        let mine = all.filter { $0.pid == pid }
        if mine.isEmpty { return .none }
        // An answer about only some of them could be missing the one that is open.
        guard let states = states(of: mine.map(\.id)), states.count == mine.count else { return .unknown }
        let open = mine.filter { states[$0.id]?.isOpen == true }, certain = open.filter(\.isCertain).count
        return open.isEmpty ? .none : certain == 0 ? .maybe : .open(certain)
    }

    /// Apps keep closed windows around, and the public list cannot tell those from a minimised window or one on
    /// another Space. These marks can. nil when macOS will not say.
    ///
    /// The calls are not documented by Apple. They are looked up by name, so if one is removed we get nil and not a
    /// crash, and `SelfCheck` makes sure the marks still mean what we think after every macOS update.
    static func states(of windows: [CGWindowID]) -> [CGWindowID: WindowMarks]? {
        guard let calls = Calls.shared,
              let query = calls.query(calls.connection(), windows as CFArray, UInt32(windows.count))?.takeRetainedValue(),
              let found = calls.result(query)?.takeRetainedValue() else { return nil }
        var states: [CGWindowID: WindowMarks] = [:]
        while calls.advance(found) {
            states[calls.id(found)] = WindowMarks(tags: calls.tags(found), attributes: calls.attributes(found))
        }
        return states
    }

    private struct Calls {
        typealias Connection = @convention(c) () -> Int32
        typealias Query = @convention(c) (Int32, CFArray, UInt32) -> Unmanaged<CFTypeRef>?
        typealias Result = @convention(c) (CFTypeRef) -> Unmanaged<CFTypeRef>?
        typealias Advance = @convention(c) (CFTypeRef) -> Bool
        typealias Number = @convention(c) (CFTypeRef) -> UInt64
        typealias ID = @convention(c) (CFTypeRef) -> UInt32
        let connection: Connection, query: Query, result: Result, advance: Advance, tags: Number, attributes: Number, id: ID

        static let shared: Calls? = {
            func find<T>(_ name: String, _: T.Type) -> T? {
                let anyLibrary = UnsafeMutableRawPointer(bitPattern: -2)
                return dlsym(anyLibrary, name).map { unsafeBitCast($0, to: T.self) }
            }
            guard let connection = find("CGSMainConnectionID", Connection.self),
                  let query = find("SLSWindowQueryWindows", Query.self),
                  let result = find("SLSWindowQueryResultCopyWindows", Result.self),
                  let advance = find("SLSWindowIteratorAdvance", Advance.self),
                  let tags = find("SLSWindowIteratorGetTags", Number.self),
                  let attributes = find("SLSWindowIteratorGetAttributes", Number.self),
                  let id = find("SLSWindowIteratorGetWindowID", ID.self) else { return nil }
            return Calls(connection: connection, query: query, result: result, advance: advance, tags: tags, attributes: attributes, id: id)
        }()
    }
}
