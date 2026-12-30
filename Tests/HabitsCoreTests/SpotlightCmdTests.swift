import Testing
@testable import HabitsCore

@Test func cmdIsAddedOnceAndKeptUpToDate() {
    #expect(cmdApp(on: true, there: nil, upToDate: false) == .add)
    #expect(cmdApp(on: true, there: CmdApp.id, upToDate: false) == .replace)
    #expect(cmdApp(on: true, there: CmdApp.id, upToDate: true) == .leaveAlone)
}
@Test func switchingItOffTakesCmdAway() {
    #expect(cmdApp(on: false, there: CmdApp.id, upToDate: true) == .remove)
    #expect(cmdApp(on: false, there: CmdApp.id, upToDate: false) == .remove)
    #expect(cmdApp(on: false, there: nil, upToDate: false) == .leaveAlone)
}
@Test func somebodyElsesCmdIsNeverTouched() {
    for on in [true, false] { #expect(cmdApp(on: on, there: "com.example.cmd", upToDate: false) == .leaveAlone) }
}
