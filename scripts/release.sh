#!/bin/bash
# Makes the files people download, in dist/release. The release job on GitHub runs exactly this.
#
# Needs KEY_FILE (the release key, a .p12 file) and KEY_PASSWORD. The key goes into a throwaway
# keychain that is deleted at the end, so nothing is ever added to your own.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${KEY_FILE:?}" "${KEY_PASSWORD:?}"
OUT=dist/release
KEYCHAIN="$(mktemp -d)/release.keychain-db"; LOCK="$(uuidgen)"
# Up to macOS 26, codesign only finds a key in a keychain on this list, so the throwaway one goes on it for a moment.
LIST=(); while IFS= read -r line; do LIST+=("$line"); done < <(security list-keychains -d user | sed 's/^ *"//; s/"$//')
clean_up() {
  security list-keychains -d user -s ${LIST[@]+"${LIST[@]}"}
  security delete-keychain "$KEYCHAIN" 2>/dev/null || true
  rm -rf "$(dirname "$KEYCHAIN")"
}
trap clean_up EXIT
security create-keychain -p "$LOCK" "$KEYCHAIN"
security set-keychain-settings "$KEYCHAIN"
security unlock-keychain -p "$LOCK" "$KEYCHAIN"
security import "$KEY_FILE" -k "$KEYCHAIN" -P "$KEY_PASSWORD" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k "$LOCK" "$KEYCHAIN" >/dev/null
security list-keychains -d user -s "$KEYCHAIN" ${LIST[@]+"${LIST[@]}"}

OLD_HABITS_SIGN_AS="Old Habits Release" OLD_HABITS_KEYCHAIN="$KEYCHAIN" scripts/bundle.sh --universal
WANT="${OLD_HABITS_WANT:-$(sed -n 's/^RELEASE_KEY="\([0-9a-f]*\)".*/\1/p' install.sh)}"
codesign --verify --strict --deep -R "=identifier \"io.ghostrev.oldhabits\" and certificate leaf = H\"$WANT\"" "dist/Old Habits.app" \
  || { echo "The key does not match RELEASE_KEY in install.sh, so nobody could install this."; exit 1; }
rm -rf "$OUT"; mkdir -p "$OUT"
ditto -c -k --keepParent "dist/Old Habits.app" "$OUT/Old-Habits.zip"
(cd "$OUT" && shasum -a 256 Old-Habits.zip > Old-Habits.zip.sha256 && cat Old-Habits.zip.sha256)
