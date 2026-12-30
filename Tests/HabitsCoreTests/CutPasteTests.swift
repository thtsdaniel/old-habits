import Testing
@testable import HabitsCore

private let from = "/Users/me/Downloads", to = "/Users/me/Work"
private func run(
    _ files: [String], into folder: String? = to, clipboard: Int = 7,
    there: Set<String> = [], unknown: Set<String> = [], gone: Set<String> = []
) -> Paste {
    paste(Cut(files: files, clipboard: 7), into: folder, clipboard: clipboard) {
        if unknown.contains($0) { return .unknown }
        return !gone.contains($0) && (files.contains($0) || there.contains($0)) ? .there : .gone
    }
}
private func isProblem(_ paste: Paste) -> Bool { if case .problem = paste { true } else { false } }

@Test func cutFilesGoToTheFolder() {
    #expect(run([from + "/a.txt", from + "/b"]) == .move([from + "/a.txt", from + "/b"], taken: []))
}
@Test func aTrailingSlashChangesNothing() {
    #expect(run([from + "/a.txt"], into: to + "/") == .move([from + "/a.txt"], taken: []))
    #expect(run([from + "/a.txt"], into: from + "/") == .nothing)
}
@Test func withNothingCutNothingHappens() {
    #expect(paste(nil, into: to, clipboard: 7) { _ in .there } == .nothing)
}
@Test func copyingSomethingElseCancelsTheCut() {
    #expect(run([from + "/a.txt"], clipboard: 8) == .nothing)
}
@Test func aViewThatIsNoFolderTakesNoFiles() {
    #expect(isProblem(run([from + "/a.txt"], into: nil)))
}
@Test func filesAlreadyInTheFolderStayAsTheyAre() {
    #expect(run([to + "/a.txt"]) == .nothing)
    #expect(run([to + "/a.txt", from + "/b.txt"]) == .move([from + "/b.txt"], taken: []))
}
@Test func aFolderNeverGoesInsideItself() {
    #expect(isProblem(run([to])))
    #expect(isProblem(run(["/Users/me"])))
    #expect(isProblem(run([from + "/a.txt", to])))
}
@Test func aNameThatOnlyStartsTheSameIsAnotherFolder() {
    #expect(run(["/Users/me/Wor"]) == .move(["/Users/me/Wor"], taken: []))
}
@Test func filesThatAreGoneAreLeftOut() {
    #expect(run([from + "/a.txt", from + "/b.txt"], gone: [from + "/a.txt"]) == .move([from + "/b.txt"], taken: []))
    #expect(isProblem(run([from + "/a.txt"], gone: [from + "/a.txt"])))
}
@Test func notBeingToldIsNotTheSameAsGone() {
    #expect(run([from + "/a.txt"], unknown: [from + "/a.txt"]) == .move([from + "/a.txt"], taken: []))
}
@Test func aNameAlreadyUsedThereIsAskedAbout() {
    #expect(run([from + "/a.txt", from + "/b.txt"], there: [to + "/b.txt"])
        == .move([from + "/a.txt", from + "/b.txt"], taken: [from + "/b.txt"]))
}
@Test func replacingNeverThrowsAwayWhatIsBeingMoved() {
    // Work/x/x goes to Work, where x is the folder it is in.
    #expect(isProblem(run([to + "/x/x"], there: [to + "/x"])))
}
/// Most Mac disks treat Foo and foo as one name, so Work/foo is the folder Foo, with the file still in it.
@Test func replacingLooksPastCapitals() {
    #expect(isProblem(run([to + "/Foo/foo"], there: [to + "/foo"])))
}
@Test func replacingOneNeverThrowsAwayAnother() {
    #expect(isProblem(run([to + "/a/b", "/tmp/a"], there: [to + "/a"])))
}
/// To Swift, a slash with an accent after it is another character than a slash. On disk it is a slash like any other.
@Test func namesThatStartWithAnAccentAreNamesToo() {
    let odd = "\u{301}foo.txt"
    #expect(name(of: from + "/" + odd) == odd)
    #expect(path(of: from + "/" + odd, in: to) == to + "/" + odd)
    #expect(run([from + "/" + odd]) == .move([from + "/" + odd], taken: []))
    #expect(run([to + "/" + odd]) == .nothing)
    #expect(run([from + "/x", from + "/x/" + odd]) == .move([from + "/x"], taken: []))
    #expect(isProblem(run([from], into: from + "/" + odd)))
    // Work/x/x goes to Work, where x is the folder it is in.
    #expect(isProblem(run([to + "/" + odd + "/" + odd], there: [to + "/" + odd])))
    #expect(pathOnDisk(finderName: "24/\u{301}12", in: from) == from + "/24:\u{301}12")
}
@Test func twoFilesWithOneNameCannotShareAFolder() {
    #expect(isProblem(run([from + "/a.txt", "/tmp/A.txt"])))
}
@Test func whatIsInsideACutFolderTravelsWithIt() {
    #expect(run([from + "/x/a.txt", from + "/x", from + "/xy"]) == .move([from + "/x", from + "/xy"], taken: []))
}
@Test func aWholeDiskStaysWhereItIs() {
    #expect(isProblem(run(["/Volumes/Stick"])))
    #expect(isProblem(run(["/"])))
    #expect(run(["/Volumes/Stick/a.txt"]) == .move(["/Volumes/Stick/a.txt"], taken: []))
}

@Test func movedAndCopiedAreToldApart() {
    #expect(outcome(original: .gone, arrived: .there, finderIsHappy: true, isWhole: true, sameDisk: true) == .moved)
    #expect(outcome(original: .there, arrived: .there, finderIsHappy: true, isWhole: true, sameDisk: false) == .copied)
    #expect(outcome(original: .there, arrived: .gone, finderIsHappy: true, isWhole: true, sameDisk: false) == .stayed)
}
/// "Copied" puts the original in the Bin, so anything short of certain has to be something else.
@Test func theOriginalOnlyGoesWhenTheCopyIsCertain() {
    #expect(outcome(original: .there, arrived: .there, finderIsHappy: false, isWhole: true, sameDisk: false) == .inBoth)
    #expect(outcome(original: .there, arrived: .there, finderIsHappy: false, isWhole: true, sameDisk: true) == .stayed)
    #expect(outcome(original: .there, arrived: .there, finderIsHappy: true, isWhole: true, sameDisk: true) == .stayed)
    #expect(outcome(original: .there, arrived: .unknown, finderIsHappy: true, isWhole: true, sameDisk: false) != .copied)
    #expect(outcome(original: .unknown, arrived: .there, finderIsHappy: true, isWhole: true, sameDisk: false) != .copied)
}
/// Finder says all went well when somebody stops it halfway.
@Test func halfACopyIsNoCopy() {
    #expect(outcome(original: .there, arrived: .there, finderIsHappy: true, isWhole: false, sameDisk: false) == .inBoth)
}
/// What Finder on macOS 27.3 left on real disks, finished and stopped.
@Test func aWholeCopyHasTheDatesOfTheOriginal() {
    let born = 1_600_000_001.5, changed = 1_600_001_001.5, now = 1_798_669_046.871, busy = 443_779_200.0
    let folder = Facts(isFile: false, size: 144_096, born: born, changed: changed), file = Facts(isFile: true, size: 3000, born: born, changed: changed)
    #expect(isWhole(folder, copyOf: folder), "APFS")
    #expect(isWhole(Facts(isFile: false, size: 4096, born: born - 1.5, changed: changed - 1.5), copyOf: folder), "FAT32 keeps even seconds and has its own idea of a folder's size")
    #expect(isWhole(Facts(isFile: true, size: 3000, born: 0, changed: changed), copyOf: file), "a disk that knows no birthdays")
    #expect(!isWhole(Facts(isFile: false, size: 78_688, born: busy, changed: now), copyOf: folder), "stopped halfway")
    #expect(!isWhole(Facts(isFile: false, size: 144_096, born: busy, changed: changed), copyOf: folder), "still marked as busy")
    #expect(!isWhole(Facts(isFile: true, size: 0, born: born, changed: changed), copyOf: file), "nothing in it")
    #expect(!isWhole(Facts(isFile: false, size: 144_096, born: born, changed: now), copyOf: folder), "other dates, so nobody knows")
    let old = Facts(isFile: true, size: 3000, born: busy, changed: busy)
    #expect(isWhole(old, copyOf: old), "Apple gives that date to files of its own as well")
}
@Test func whereWeMayNotLookFinderIsBelieved() {
    #expect(outcome(original: .unknown, arrived: .unknown, finderIsHappy: true, isWhole: true, sameDisk: true) == .moved)
    #expect(outcome(original: .gone, arrived: .unknown, finderIsHappy: true, isWhole: true, sameDisk: true) == .moved)
    #expect(outcome(original: .unknown, arrived: .there, finderIsHappy: true, isWhole: true, sameDisk: true) == .moved)
    #expect(outcome(original: .unknown, arrived: .unknown, finderIsHappy: false, isWhole: true, sameDisk: true) == .stayed)
}
@Test func aFileThatLeftIsMovedEvenWhenAnotherOneFailed() {
    #expect(outcome(original: .gone, arrived: .there, finderIsHappy: false, isWhole: true, sameDisk: true) == .moved)
}

private func back(_ moved: [Moved], there: Set<String>) -> TakeBack { takeBack(moved) { there.contains($0) ? .there : .gone } }

@Test func takingBackSendsEachFileHome() {
    let moved = [Moved(from: from + "/a.txt", to: to + "/a.txt"), Moved(from: "/tmp/b.txt", to: to + "/b.txt"), Moved(from: from + "/c.txt", to: to + "/c.txt")]
    #expect(back(moved, there: [from, "/tmp", to + "/a.txt", to + "/b.txt", to + "/c.txt"])
        == .move([.init(files: [to + "/a.txt", to + "/c.txt"], folder: from), .init(files: [to + "/b.txt"], folder: "/tmp")]))
}
@Test func withNothingMovedThereIsNothingToTakeBack() {
    #expect(back([], there: []) == .nothing)
}
@Test func takingBackNeverReplacesAnything() {
    let moved = [Moved(from: from + "/a.txt", to: to + "/a.txt")]
    let answer = back(moved, there: [from, to + "/a.txt", from + "/a.txt"])
    #expect(answer != .nothing)
    if case .move = answer { Issue.record("it would replace a file") }
}
@Test func takingBackNeedsTheOldFolderAndTheFile() {
    let moved = [Moved(from: from + "/a.txt", to: to + "/a.txt")]
    for there: Set in [[to + "/a.txt"], [from]] {
        guard case .problem = back(moved, there: there) else { Issue.record("no problem with only \(there)"); continue }
    }
}
/// A file can be called 24/12 in Finder. On disk that is 24:12.
@Test func aSlashInAFinderNameIsAColonOnDisk() {
    #expect(pathOnDisk(finderName: "24/12 photos", in: from + "/") == from + "/24:12 photos")
    #expect(pathOnDisk(finderName: "a.txt", in: "/") == "/a.txt")
}
@Test func bothWaysOfAskingAgree() {
    #expect(selected(byName: "/a/x", resolved: "/a/x", sameFile: true, isSymlink: false, disksLookAlike: false) == "/a/x")
}
@Test func aSymlinkIsTakenAndNotWhatItPointsTo() {
    #expect(selected(byName: "/a/link", resolved: "/b/real", sameFile: true, isSymlink: true, disksLookAlike: false) == "/a/link")
}
/// Given the first one, Finder on macOS 15 asks for a password to move your own file.
@Test func whenBothLeadToTheFileThePathOfMacOSIsUsed() {
    #expect(selected(byName: "/.nofollow/a/x", resolved: "/a/x", sameFile: true, isSymlink: false, disksLookAlike: false) == "/a/x")
}
@Test func finderPathsLoseTheirPrefix() {
    #expect(pathFromFinder("/.nofollow/Users/me/Desktop/") == "/Users/me/Desktop/")
    #expect(pathFromFinder("/Users/me/.nofollow/a") == "/Users/me/.nofollow/a")
    #expect(pathFromFinder("/.nofollowing/a") == "/.nofollowing/a")
    #expect(pathFromFinder("/") == "/")
}
/// Two camera cards called Untitled: by name the file is on the wrong one.
@Test func onTwoDisksWithOneNameTheRealFileWins() {
    #expect(selected(byName: "/Volumes/Untitled/1.jpg", resolved: "/Volumes/Untitled 1/1.jpg", sameFile: false, isSymlink: false, disksLookAlike: true)
        == "/Volumes/Untitled 1/1.jpg")
}
@Test func whenTheAnswersDontFitNothingIsSelected() {
    #expect(selected(byName: "/a/x", resolved: "/a/y", sameFile: false, isSymlink: false, disksLookAlike: false) == nil)
    #expect(selected(byName: "/a/x", resolved: "/b/x", sameFile: false, isSymlink: true, disksLookAlike: false) == nil)
}
@Test func withOneAnswerTheDisksHaveToDiffer() {
    #expect(selected(byName: "/a/x", resolved: nil, sameFile: false, isSymlink: false, disksLookAlike: false) == "/a/x")
    #expect(selected(byName: "/a/x", resolved: nil, sameFile: false, isSymlink: false, disksLookAlike: true) == nil)
}
/// Without a word, people would never know about the copies.
@Test func copiesThatStayAreMentioned() {
    #expect(copiesNote([from + "/a.txt"], onNetworkDisk: true) == "“a.txt” was copied and not moved. The original is still where it was, because a network disk has no Bin.")
    #expect(copiesNote([from + "/a.txt", from + "/b"], onNetworkDisk: true) == "2 items were copied and not moved. The originals are still where they were, because a network disk has no Bin.")
    #expect(copiesNote([from + "/24:12"], onNetworkDisk: false) == "“24/12” is in both places now. The original is still where it was, and the copy may not be complete.")
    #expect(copiesNote([from + "/a.txt", from + "/b"], onNetworkDisk: false) == "2 items are in both places now. The originals are still where they were, and the copies may not be complete.")
}
@Test func afterCtrlZTheCopyIsTheOneThatStays() {
    #expect(copiesNote([to + "/a.txt"], onNetworkDisk: true, undoing: true) == "“a.txt” is back where it was. The one on the network disk is still there too, because that disk has no Bin.")
    #expect(copiesNote([to + "/a.txt", to + "/b"], onNetworkDisk: true, undoing: true) == "2 items are back where they were. The ones on the network disk are still there too, because that disk has no Bin.")
    #expect(copiesNote([to + "/a.txt"], onNetworkDisk: false, undoing: true) == "“a.txt” is in both places now, and what came back may not be complete.")
}
@Test func theNoteSaysWhatWasCut() {
    #expect(cutNote([from + "/a.txt"]) == "“a.txt” is cut")
    #expect(cutNote([from + "/24:12 photos/"]) == "“24/12 photos” is cut")
    #expect(cutNote([from + "/a.txt", from + "/b"]) == "2 items are cut")
}
@Test func aNameAndAFolderMakeAPath() {
    #expect(path(of: from + "/a.txt", in: to + "/") == to + "/a.txt")
    #expect(path(of: "/a.txt", in: "/") == "/a.txt")
}
