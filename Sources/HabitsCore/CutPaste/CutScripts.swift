/// Returns what is selected in Finder, as Finder's own references, and an empty answer when nothing is.
public let selectionScript = """
with timeout of 5 seconds
    tell application "Finder" to get selection
end timeout
"""

/// The same files in the same order, as macOS knows them and not by name. Symlinks come back as what they point to.
public let resolvedSelectionScript = """
with timeout of 5 seconds
    tell application "Finder" to get selection as alias list
end timeout
"""

/// Returns the folder a paste would go to, or an empty text when that isn't certain. Finder calls it the insertion
/// location: the Desktop after a click on it, even with windows open. When it says Desktop while the front window
/// shows no folder, such as Recents, it may only have fallen back to it, and nobody guesses.
public let pasteFolderScript = """
with timeout of 5 seconds
    tell application "Finder"
        set desktopPath to POSIX path of (path to desktop folder)
        if (count of Finder windows) is 0 then return desktopPath
        try
            set place to POSIX path of (insertion location as alias)
            if place is desktopPath then get target of Finder window 1 as alias
            return place
        on error
            return ""
        end try
    end tell
end timeout
"""
