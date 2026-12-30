<div align="center">

<img src="Resources/icon.png" width="144" alt="An old beige Ctrl key">

# Old Habits

**You moved from Windows to a Mac. Your hands didn't.**

A small menu bar app that brings back the Windows habits you miss, one at a time.

[![macOS 15 or later](https://img.shields.io/badge/macOS-15%2B-3F7471?style=flat-square&labelColor=3B372E)](#install)
[![Apple and Intel Macs](https://img.shields.io/badge/Macs-Apple%20%2B%20Intel-3F7471?style=flat-square&labelColor=3B372E)](#install)
[![Network code: none](https://img.shields.io/badge/network%20code-none-3F7471?style=flat-square&labelColor=3B372E)](#what-it-can-and-cannot-see)
[![Licence: MIT](https://img.shields.io/badge/licence-MIT-3F7471?style=flat-square&labelColor=3B372E)](LICENSE)

[Install](#install) · [What it can see](#what-it-can-and-cannot-see) · [Fix a problem](#if-something-goes-wrong) · [How it works](#how-it-works) · [Add a habit](#add-a-habit)

</div>

## The habits

Each one has its own switch in the menu bar. Miss another one? [Say which](https://github.com/thtsdaniel/old-habits/issues/new?template=habit.yml), and the ones that keep coming up get built first.

### The red button quits the app

<p align="center"><picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="docs/images/red-button-still.webp">
  <img src="docs/images/red-button.webp" width="880" alt="TextEdit is closed with its red button. A second later it has quit and its icon leaves the Dock.">
</picture></p>

On Windows, closing the last window closes the app. On a Mac the app stays open with nothing to show for it. Now it quits, and unsaved work still asks first.

It needs no permission. Apps that should stay open go under **Keep These Apps Running** in the menu.

### Finder gets an address bar

<p align="center"><picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="docs/images/address-bar-still.webp">
  <img src="docs/images/address-bar.webp" width="880" alt="Ctrl and L are pressed in a Finder window. A box opens over it, cmd is typed in it, and Terminal opens in that folder.">
</picture></p>

Explorer lets you type into the address bar. In Finder, press <kbd>Ctrl</kbd> <kbd>L</kbd> or <kbd>Cmd</kbd> <kbd>L</kbd> and type one of these:

| Type | What happens |
| --- | --- |
| `cmd` or `terminal` | Terminal opens in this folder |
| `code` | VS Code opens this folder |
| `cursor` | Cursor opens this folder |
| `claude` | Claude Code starts in this folder |
| `~/Downloads`, or any path | Finder goes there. If it is a file, it opens |
| `\\server\folder` | Your Mac connects to that network folder |

## Install

Needs macOS 15 or later. Works on Apple and Intel Macs.

```bash
curl -fsSL https://raw.githubusercontent.com/thtsdaniel/old-habits/main/install.sh | bash
```

Then look for the small Ctrl key in your menu bar. To remove Old Habits, quit it and drag it to the Bin.

**To update,** run the same command again. Old Habits has no network code, so it can't tell you when there is a new version. GitHub can: at the top of this page, choose **Watch**, **Custom**, **Releases**.

<details>
<summary><b>What does that command do?</b></summary>
<br>

Read [install.sh](install.sh) first if you like, it is short. It downloads the latest release, refuses it if it is damaged or not signed with the Old Habits key, and puts it in Applications.

</details>

<details>
<summary><b>Why not a normal download?</b></summary>
<br>

Macs block apps from people who don't pay Apple 99 dollars a year. If this gets used enough, that will be paid and there will be one.

</details>

<details>
<summary><b>How do I know the app matches this code?</b></summary>
<br>

Releases are built on GitHub from the code you see here, and you can check that yourself:

```bash
gh attestation verify Old-Habits.zip --repo thtsdaniel/old-habits
```

</details>

## What it can and cannot see

- **The red button needs no permission.** It never asks for Accessibility, which macOS 27.3 calls System & App Protection Override. It sees where you click and how many windows an app has open, not their titles or contents.
- **The address bar asks to control Finder**, the first time you use it. That is how it knows which folder you are in and changes it.
- **It notices mouse clicks, not typing.** The address bar shortcut is registered with macOS, which reports that one shortcut and nothing else.
- **There is no network code in it.** Nothing is collected or sent.

## If something goes wrong

| What you see | What to do |
| --- | --- |
| The menu bar icon is a warning triangle | The self-check failed, so the red button doesn't work on this version of macOS yet |
| An app should stay open | Tick it under **Keep These Apps Running** |
| An app will not quit | Check that it isn't ticked there. Then see what Old Habits decided, with the command below |
| The address bar does nothing | Finder has to be in front, and Old Habits needs Finder switched on under System Settings, Privacy & Security, Automation |

```bash
/usr/bin/log show --last 10m --info --predicate 'subsystem == "io.ghostrev.oldhabits"'
```

## How it works

`HabitsCore` holds every decision and touches nothing on the Mac, so it can be tested on its own. `OldHabits` is the Mac side.

The red button starts a closer look and never quits anything by itself. After a click on a red button, or when the app in front loses its last window, macOS is asked what is still open, four times a second. The app is asked to quit once its windows have stayed gone for 1 second after a click. Without a click it takes 10 seconds, because the app may only be loading its next window.

That also works for apps that hide instead of closing (Discord) and apps that draw their own buttons (Telegram).

When in doubt, the app is left alone. That covers the awkward ones:

- windows that vanish for a moment on the way to full screen
- games that go full screen the old way, and windows that float on top
- minimised windows, and windows on another Space
- menu bar apps, whose panels close all the time
- macOS not giving a clear answer

> [!NOTE]
> Apps keep closed windows around, and telling those from minimised ones needs macOS calls that Apple does not document. So after every macOS update, Old Habits opens, closes and minimises a see-through window of its own to check that the answers still make sense. If they don't, it quits nothing and shows a warning in the menu bar.

## Build it yourself

Needs Apple's command line tools (`xcode-select --install`).

```bash
scripts/make-certificate.sh   # optional, once: keeps the Finder permission when you rebuild
scripts/bundle.sh --install   # builds, copies to /Applications and starts it
```

## Add a habit

Read [CONTRIBUTING.md](CONTRIBUTING.md) first if you want it to go in here.

1. Make a folder in `Sources/OldHabits` with a class that follows `Habit`.
2. Put anything that is a decision in `Sources/HabitsCore`, with tests.
3. Add one line to `habits` in `AppDelegate.swift`.

Then run `swift test`, and `scripts/live-check.sh` if it touches windows or clicks.

> [!IMPORTANT]
> The live check opens throwaway apps and clicks for real for about five minutes, so leave the mouse alone. The app you run it from needs permission to control the Mac, so it can click. Old Habits itself runs without any.

## Licence

MIT. See [LICENSE](LICENSE).
