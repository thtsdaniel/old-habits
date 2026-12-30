# Changelog

What is new in each version of Old Habits, newest first.

## 0.2.1

This one closes a security hole, so please update: run the install command again.

- **Typing `claude` in the address bar can no longer run something hidden in the name of a folder.** It took a folder with a specially made name, from a download for example.
- **Stopping a move to another disk halfway no longer puts the original in the Bin.** It only goes there once the whole copy has arrived.
- Apps stay open while one of their windows floats above everything, or is collapsed to its title as in Stickies.
- Files you cut from a network disk are never thrown away there, also when you cut them together with files from another disk.
- When a move works only partly, the message now tells you that files are in both places.
- Symlinks can't be cut any more. Finder asked for your password to move one.

## 0.2.0

- **Cut and paste moves files in Finder.** Ctrl+X cuts them, Ctrl+V moves them and Ctrl+Z puts them back. A short note says what was cut, and you're always asked before a file is replaced. If you swapped Ctrl and Cmd on your keyboard, you can choose ⌘+X and ⌘+V in the menu.
- **Typing `cmd` in Spotlight opens Terminal.**
- The address bar shortcut now works on keyboard layouts like Dvorak too.

Both new habits are on after you update. Each has its own switch in the menu.

## 0.1.0

The first version, with two habits:

- **The red button quits the app.** Close an app's last window and the app quits. Unsaved work still asks first, and you can pick apps that should stay open.
- **Finder gets an address bar.** Press Ctrl+L or Cmd+L in Finder, then type `cmd`, `code`, `cursor`, `claude` or a path.

Each habit has its own switch in the menu bar, and Old Habits can start when you log in.
