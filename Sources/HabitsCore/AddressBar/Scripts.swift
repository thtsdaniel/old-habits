import Foundation

/// Returns {path, left, top, right, bottom} for the front Finder window. The path is empty for views
/// that are not a folder (Recents, AirDrop, a search). With no window it returns the Desktop alone. The time
/// limit is there because the default is two minutes, and a stuck Finder would freeze us with it.
public let frontFolderScript = """
with timeout of 5 seconds
    tell application "Finder"
        if (count of Finder windows) is 0 then return {POSIX path of (path to desktop folder)}
        set w to Finder window 1
        set b to bounds of w
        try
            set p to POSIX path of (target of w as alias)
        on error
            set p to ""
        end try
        return {p, item 1 of b, item 2 of b, item 3 of b, item 4 of b}
    end tell
end timeout
"""

public func goToScript(_ folder: String) -> String {
    """
    with timeout of 5 seconds
        tell application "Finder"
            set f to (POSIX file \(appleScriptQuoted(folder))) as alias
            if (count of Finder windows) is 0 then
                open f
            else
                set target of Finder window 1 to f
            end if
            activate
        end tell
    end timeout
    """
}

func appleScriptQuoted(_ text: String) -> String {
    "\"" + text.replacingEvery("\\", with: "\\\\").replacingEvery("\"", with: "\\\"") + "\""
}

func shellQuoted(_ text: String) -> String {
    "'" + text.replacingEvery("'", with: "'\\''") + "'"
}

extension String {
    /// Also finds a quote with an accent on it. Swift takes the two for one other character and would skip it, but a shell
    /// doesn't, and then the name of a folder could run something.
    func replacingEvery(_ old: Unicode.Scalar, with new: String) -> String {
        unicodeScalars.reduce(into: "") { text, next in
            if next == old { text += new } else { text.unicodeScalars.append(next) }
        }
    }
}

/// A script Terminal runs when it is opened: deletes itself, starts Claude Code in the folder, and
/// leaves a normal shell there afterwards. Interactive login shells, so `claude` is on the PATH.
/// Opening a file needs no permission, unlike scripting Terminal.
public func claudeLauncher(folder: String) -> String {
    """
    #!/bin/zsh -il
    /bin/rm -f -- "$0"
    builtin cd -- \(shellQuoted(folder)) || exit 1
    claude
    exec /bin/zsh -il

    """
}
