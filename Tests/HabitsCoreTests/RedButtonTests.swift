import CoreGraphics
import Testing
@testable import HabitsCore

/// Plays a list of (second, sighting) and returns the first real decision with its time.
private func play(_ cause: Closing.Cause, openBefore: Int = 1, _ looks: [(Double, Sighting)]) -> (Verdict, Double)? {
    var closing = Closing(cause: cause, openBefore: openBefore, at: 0)
    for (time, sighting) in looks {
        let verdict = closing.look(sighting, at: time)
        if verdict != .keepLooking { return (verdict, time) }
    }
    return nil
}
private func every(_ step: Double = 0.25, upTo end: Double, _ sight: (Double) -> Sighting) -> [(Double, Sighting)] {
    stride(from: 0, through: end, by: step).map { ($0, sight($0)) }
}
private let open = Sighting(windows: .open(1)), gone = Sighting(windows: .none), busy = Sighting(windows: .unknown)

@Test func redButtonQuitsASecondAfterTheWindowGoes() throws {
    let end = try #require(play(.redButton, every(upTo: 5) { $0 < 0.5 ? open : gone }))
    #expect(end.0 == .quit)
    #expect(end.1 == 1.5)
}
@Test func otherWaysOfClosingWaitLonger() throws {
    let end = try #require(play(.windowGone, every(upTo: 15) { _ in gone }))
    #expect(end.0 == .quit)
    #expect(end.1 == 10)
}
/// A login or loading window closes, and the real one takes a while.
@Test func aSlowNextWindowIsNotAClose() throws {
    for gap in [2.0, 4, 8] {
        #expect(try #require(play(.windowGone, every(upTo: 15) { $0 < gap ? gone : open })).0 == .leaveAlone)
    }
}
@Test func goingFullScreenIsNotAClose() throws {
    let end = try #require(play(.windowGone, every(upTo: 5) { $0 < 1.25 ? gone : open }))
    #expect(end.0 == .leaveAlone)
}
@Test func aSecondWindowKeepsTheAppRunning() throws {
    #expect(try #require(play(.redButton, every(upTo: 6) { _ in open })).0 == .leaveAlone)
}
@Test func reopeningInTimeKeepsTheAppRunning() throws {
    let end = try #require(play(.redButton, every(upTo: 5) { $0 < 0.5 ? open : $0 < 1 ? gone : open }))
    #expect(end.0 == .leaveAlone)
}
@Test func anAppThatHidesOnTheRedButtonQuits() throws {
    let end = try #require(play(.redButton, every(upTo: 5) { Sighting(windows: .open(1), hidden: $0 >= 0.25) }))
    #expect(end.0 == .quit)
}
@Test func hidingWithoutAClickIsLeftAlone() throws {
    #expect(try #require(play(.windowGone, every(upTo: 5) { _ in Sighting(windows: .none, hidden: true) })).0 == .leaveAlone)
}
@Test func hidingWithMoreWindowsOpenIsLeftAlone() throws {
    #expect(try #require(play(.redButton, openBefore: 2, every(upTo: 5) { _ in Sighting(windows: .none, hidden: true) })).0 == .leaveAlone)
}
@Test func hidingLongAfterAClickIsLeftAlone() throws {
    let end = try #require(play(.redButton, every(upTo: 5) { Sighting(windows: .open(1), hidden: $0 >= 2) }))
    #expect(end.0 == .leaveAlone)
}
/// The yellow button is inside the corner that counts as red, and Cmd+H can follow it quickly.
@Test func hidingABitAfterAClickIsLeftAlone() throws {
    #expect(try #require(play(.redButton, every(upTo: 5) { Sighting(windows: .open(1), hidden: $0 >= 1) })).0 == .leaveAlone)
}
@Test func withoutAClearAnswerNothingIsQuit() throws {
    #expect(play(.redButton, every(upTo: 29) { _ in busy }) == nil)
    #expect(try #require(play(.redButton, every(upTo: 40) { _ in busy })).0 == .leaveAlone)
    // Once there is an answer, and the window is gone, it quits.
    #expect(try #require(play(.redButton, every(upTo: 12) { $0 < 6 ? busy : gone })).0 == .quit)
}

@Test func whoMayBeQuit() {
    let rules = QuitRules(leaveAlone: ["com.spotify.client"])
    #expect(rules.mayQuit(bundleID: "com.apple.Notes", hasDockIcon: true))
    #expect(!rules.mayQuit(bundleID: "com.apple.Notes", hasDockIcon: false))
    #expect(!rules.mayQuit(bundleID: "com.spotify.client", hasDockIcon: true))
    #expect(!rules.mayQuit(bundleID: "com.apple.finder", hasDockIcon: true))
    #expect(!rules.mayQuit(bundleID: "io.ghostrev.oldhabits", hasDockIcon: true))
    #expect(!rules.mayQuit(bundleID: nil, hasDockIcon: true))
    let test = QuitRules(only: "io.ghostrev.oldhabits.standin")
    #expect(test.mayQuit(bundleID: "io.ghostrev.oldhabits.standin", hasDockIcon: true))
    #expect(!test.mayQuit(bundleID: "com.apple.Notes", hasDockIcon: true))
}

@Test func whatCountsAsAWindow() {
    let screens = [CGSize(width: 1710, height: 1107), CGSize(width: 1920, height: 1080)]
    func counts(_ layer: Int, _ width: Double, _ height: Double) -> Bool { countsAsWindow(layer: layer, size: CGSize(width: width, height: height), screens: screens) }
    #expect(counts(0, 800, 600))
    #expect(counts(3, 300, 200), "a player that floats on top")
    #expect(counts(8, 260, 180), "an alert waiting for an answer")
    #expect(counts(25, 1920, 1080) && counts(1000, 1710, 1107), "a game in old-style full screen")
    #expect(counts(25, 1710, 1074), "the same, below the notch")
    #expect(!counts(25, 253, 92), "a menu bar icon")
    #expect(!counts(101, 300, 500), "a menu")
    #expect(!counts(0, 1710, 20), "a thin strip apps keep around")
    #expect(!counts(-2147483603, 1710, 1107), "the desktop")
}

@Test func spottingTheRedButton() {
    let window = CGRect(x: 100, y: 100, width: 800, height: 600)
    // Where Claude, Brave and Spotify put theirs, measured from the corner.
    for (x, y) in [(21.0, 19.0), (20, 20), (27, 32)] {
        let on = CGPoint(x: 100 + x, y: 100 + y)
        #expect(isRedButton(down: on, up: on, window: window))
        // Pressing and sliding off is how people change their mind.
        #expect(!isRedButton(down: on, up: CGPoint(x: 300, y: 300), window: window))
    }
    let green = CGPoint(x: 167, y: 119)
    #expect(!isRedButton(down: green, up: green, window: window))
}

/// Values read from real windows on macOS 27.3.
@Test func readingWindowMarks() {
    #expect(WindowMarks(tags: 0x300000100482001, attributes: 2).isOpen)
    #expect(WindowMarks(tags: 0x1300000100480001, attributes: 0).isOpen, "minimised")
    #expect(WindowMarks(tags: 0x300040100082401, attributes: 2).isOpen, "full screen on another Space")
    #expect(!WindowMarks(tags: 0x300000100480001, attributes: 0).isOpen, "closed, but the app kept it")
}
