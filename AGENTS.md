# AGENTS.md

## Purpose

Menu bar app that brings Windows habits to a Mac. Each habit is separate, with its own switch. For people who switched.

## Stack

Swift 6.3 toolchain, SwiftPM (`swift-tools-version: 6.0`), AppKit, the window server (public list plus undocumented calls), Carbon hot keys, NSAppleScript. macOS 15+. Older ones cannot be tested on GitHub, so they are not promised. No dependencies. `HabitsCore` is Swift 6; the other targets run in Swift 5 language mode.

## Commands

```bash
swift build
swift test                                 # rules only, no Mac access, under a second
scripts/live-check.sh                      # real app, real clicks and keys, about eight minutes; takes the mouse, front window and clipboard
scripts/live-check.sh "click" "minimises"  # only cases whose name contains one of these
scripts/live-check.sh "cut and paste"      # the others by their full name: "address bar", "USB sticks", "stopped copy", "cut and paste with Cmd", "desktop and recents", "cmd"
scripts/bundle.sh                          # signed app in dist/
scripts/bundle.sh --install                # also replaces /Applications/Old Habits.app and starts it
scripts/bundle.sh --universal              # for Apple and Intel Macs
scripts/try-release.sh                     # builds and signs a release with a throwaway key
scripts/icon.sh                            # redraws the icon after a change to Resources/icon.swift
```

Version number: `VERSION`.

## Layout

| Path | Owns |
| --- | --- |
| `Sources/HabitsCore/RedButton/Closing.swift` | when a closing app is quit or left alone, and every wait |
| `Sources/HabitsCore/RedButton/WindowMarks.swift` | what the undocumented window marks mean |
| `Sources/HabitsCore/RedButton/Rules.swift` | which apps may be quit, what counts as the red button |
| `Sources/HabitsCore/AddressBar/` | what a typed line means, where the box goes, the Finder scripts |
| `Sources/HabitsCore/CutPaste/` | what a paste may do, what really happened to each file, what undo puts back, the Finder scripts |
| `Sources/HabitsCore/SpotlightCmd/` | when the app called cmd is added, replaced or removed |
| `Sources/OldHabits/AppDelegate.swift` | the list of habits, the menu bar item and what is in its menu |
| `Sources/OldHabits/Menu/` | the menu bar icon, the rows in the menu, the welcome window |
| `Sources/OldHabits/RedButton/` | clicks, the once-a-second look, questions to the window server, the self-check |
| `Sources/OldHabits/AddressBar/` | the box, opening tools |
| `Sources/OldHabits/CutPaste/` | the clipboard, the question about a name in use, moving through Finder |
| `Sources/OldHabits/SpotlightCmd/` | puts cmd in `~/Applications/Old Habits` and takes it away |
| `Sources/OldHabits/Shared/` | the `Habit` protocol, settings, permissions, start at login, log, everything asked of Finder, shortcuts that only exist while Finder is in front, the short note after a cut |
| `Sources/Cmd/` | the app called cmd, which opens a Terminal window; `scripts/bundle.sh` puts it in `Contents/Helpers` |
| `install.sh` | what people run to install or update |
| `docs/images/` | the animations in the README, and a still of each for people who turn motion off |
| `scripts/release.sh`, `.github/workflows/` | the release, built on GitHub; every change to more than text and pictures is tested on macOS 15, 26 and 27, and a release reuses a green run of the same commit on main |
| `Tests/StandIn`, `Tests/LiveCheck` | the throwaway app and what drives it |

## Constraints

- Never copy code from Swift Quit or any other GPL project. This one is MIT.
- The red button never asks for a permission. On macOS 27.3 the one it would need takes five red warnings and a fingerprint. The live check runs it without any and fails if it has one.
- In doubt, do not quit. A new `unknown` answer must end in `leaveAlone`, and no answer from macOS is `unknown`, never "no windows".
- In doubt, do not move. A file is only replaced when the person says so, and nothing is deleted: the replaced file, and the original after a copy to another disk, go in the Bin. Network disks have none, so nothing is thrown away there. After a question everything is checked again. `outcome` has to be certain before it says `copied`.
- Cut is Ctrl+X unless the person chose Cmd+X in the menu. Cmd+X also cuts text while a file is being renamed, and without the Accessibility permission nothing says whether it is.
- Finder's own Cmd+V has to go on working. It is only ours from a cut to its paste, and goes back when anything else is copied. Cmd+Z is never ours.
- Quit with `terminate()` only, never `forceTerminate()`, so unsaved work can still ask.
- No keyboard monitoring and no network code. The README promises both.
- Keep the id `io.ghostrev.oldhabits`, the habit ids and the signing certificate. Changing one loses people's permissions or settings.
- The signing key never goes in the repo. `RELEASE_KEY` in `install.sh` is only its fingerprint. Changing the key locks out everyone who already has the app until they install again.
- `CHANGELOG.md` is for people who use the app, and it becomes the release notes. Write it once, at release, under the number in `VERSION`: only what someone using the app would notice. Never add to it while developing; what changed goes in the commit message.
- Actions in the workflows are pinned to a commit, because the release job can reach the signing key.

## Gotchas

- A closed window often still exists off screen, and in the public window list it looks exactly like a minimised one. Only `WindowMarks` tells them apart.
- Closing the last ordinary window starts a closer look, but anything else of the app that is showing stops the quit (`maybe`): VLC floats on the layer of the menu bar icons, and Stickies rolls notes up to their title. Never let those start a look, or closing a menu bar panel would quit its app.
- `SelfCheck` runs once per macOS build and nothing is quit until it passes. If a macOS update breaks the marks, fix `WindowMarks`, never the check.
- An app that hides on the red button cannot be counted afterwards, so its windows are counted on mouse down.
- A program started from a shell borrows the permissions of the app the shell runs in. To test without permissions, start an app through the system, as LiveCheck does.
- Moving a file out of iCloud Drive, and that can be the Desktop, makes Finder ask first. `Mover` just waits. After a Cancel, Finder says all went well and the file is still there.
- On macOS 15 Finder can write a path as `/.nofollow/Users/...`. Given back to Finder, that takes a password. `pathFromFinder` removes it.
- Finder's `selection as alias list` turns a symlink into the file it points to, and its references by name mix up two disks with the same name. `Finder.selection()` asks both ways and compares.
- Swift compares whole visible characters, so a quote or slash with an accent after it is not found, and a folder name could run a command that way. Quote with `replacingEvery` and split paths with `pathParts`.
- Finder answers questions about single files slowly, a few hundred take seconds. Ask per folder.
- Finder says all went well when somebody stops a copy halfway, and leaves what it has. It gives a copy the dates of the original only at the very end, and until then it is born on 24 January 1984. `isWhole` goes by that. Never put an original in the Bin on Finder's word.
- Finder wants a password to move or replace a symlink, and to another disk it doesn't move one at all and leaves the rest of the batch empty. So a symlink can't be cut.
- When one of many files can't move, Finder moves the rest and only says that something failed. To another disk it copies and leaves the original. `Mover` looks at the disk afterwards to tell.
- A shortcut we register is gone for everyone, our own text box too. `FinderShortcuts` lets go while a window of ours has the keyboard.
- Shortcuts go by letter, not by key position, or Ctrl+Z would sit on Y on a German keyboard.
- Quit in the menu calls `stop()` on every habit, so nothing stays behind when somebody bins the app. Logging out and updating don't.
- The box must stay a `.nonactivatingPanel`, or Finder stops being the front app.
- Asking for the Finder permission can block until the person answers. Keep it off the main thread.
- StandIn refuses a quit from any other process, so another quit-on-close app cannot fake a pass.
- Two quit-on-close apps at once both ask. Turn the other one off when trying this one by hand. Quit the installed Old Habits before the live check; it stops if it finds one.
- Read the log with `/usr/bin/log`. In zsh, plain `log` is a different, built-in command and prints nothing useful.

## Truth sources

Settings live in the app's preferences (`defaults read io.ghostrev.oldhabits`). No config file, network or secrets.
