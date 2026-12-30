#!/bin/bash
# Installs Old Habits, or updates it.
#
#   curl -fsSL https://raw.githubusercontent.com/thtsdaniel/old-habits/main/install.sh | bash
#
# What it does: downloads the latest release from GitHub, checks that it arrived whole and that it is signed with
# the Old Habits key, puts it in your Applications folder and opens it. It never asks for your password.
# To remove Old Habits, quit it and drag it from Applications to the Bin.
set -euo pipefail

# Fingerprint of the certificate every release is signed with. An app signed with anything else is refused.
RELEASE_KEY="a4b0e74baa7ffc13c7904e942e9faef5e9b8ec53"

stop() { echo "Old Habits was not installed: $1" >&2; exit 1; }

# Runs however this ends. If the old app was moved away and nothing took its place, it comes back.
TMP="" FRESH="" OLD="" NOW=""
clean_up() {
  if [ -n "$OLD" ] && [ -d "$OLD" ]; then
    if [ -d "$NOW" ]; then rm -rf "$OLD"; else mv "$OLD" "$NOW"; fi
  fi
  [ -z "$FRESH" ] || rm -rf "$FRESH"
  [ -z "$TMP" ] || rm -rf "$TMP"
}

# Everything is in a function, so a download of this script that breaks off halfway does nothing at all.
main() {
  local from="${OLD_HABITS_FROM:-https://github.com/thtsdaniel/old-habits/releases/latest/download}"
  local to="${OLD_HABITS_TO:-/Applications}" app="Old Habits.app"

  [ "$(uname)" = Darwin ] || stop "this is not a Mac."
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 15 ] || stop "it needs macOS 15 or later."
  [ -w "$to" ] || stop "you can't add apps to $to on this Mac. Ask whoever manages it."

  TMP="$(mktemp -d)"
  trap clean_up EXIT
  trap 'exit 1' INT TERM HUP
  echo "Downloading Old Habits..."
  curl -fsSL -o "$TMP/Old-Habits.zip" "$from/Old-Habits.zip" || stop "the download failed."
  curl -fsSL -o "$TMP/Old-Habits.zip.sha256" "$from/Old-Habits.zip.sha256" || stop "the download failed."
  (cd "$TMP" && shasum -a 256 -c Old-Habits.zip.sha256 >/dev/null 2>&1) || stop "the download is damaged. Try again."
  ditto -x -k "$TMP/Old-Habits.zip" "$TMP/new"
  codesign --verify --strict --deep -R "=identifier \"io.ghostrev.oldhabits\" and certificate leaf = H\"$RELEASE_KEY\"" "$TMP/new/$app" 2>/dev/null \
    || stop "the app is not signed with the Old Habits key. Please report this."

  # The new copy goes in next to the old one first, so a full disk or a Ctrl+C never leaves you with neither.
  FRESH="$to/.Old Habits (new).app" OLD="$to/.Old Habits (old).app" NOW="$to/$app"
  rm -rf "$FRESH"
  ditto "$TMP/new/$app" "$FRESH" || stop "it could not be copied to $to. Is the disk full?"
  if [ -d "$NOW" ]; then
    pkill -x OldHabits || true
    for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -x OldHabits >/dev/null || break; sleep 0.5; done
    pgrep -x OldHabits >/dev/null && stop "the old one is still running. Quit it from its menu and try again."
    rm -rf "$OLD"
    mv "$NOW" "$OLD"
  fi
  mv "$FRESH" "$NOW" || stop "it could not be moved into place."
  echo "Installed. Look for the small Ctrl key in your menu bar."
  [ -n "${OLD_HABITS_DONT_OPEN:-}" ] || open "$to/$app"
}
main
