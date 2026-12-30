#!/bin/bash
# Builds "Old Habits.app" into dist/.
#
#   scripts/bundle.sh               for this Mac
#   scripts/bundle.sh --universal   for Apple and Intel Macs, which is what gets released
#   scripts/bundle.sh --install     also replaces the copy in /Applications and starts it
#
# Signs with the certificate named in OLD_HABITS_SIGN_AS (looked up in OLD_HABITS_KEYCHAIN if that is set), or
# else the first of these the keychain has: "Daniel Spatari Local Code Signing" (the maintainer's own builds) or
# "Old Habits Local Signing" (scripts/make-certificate.sh). With neither, macOS sees a brand new app after every
# build and asks for the Finder permission again.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
NAME="Old Habits"; EXEC="OldHabits"; ID="io.ghostrev.oldhabits"
APP="$ROOT/dist/$NAME.app"
VERSION="$(cat "$ROOT/VERSION")"
BUILD="$(git -C "$ROOT" rev-list --count HEAD 2>/dev/null || echo 1)"

INSTALL=no; PLACE=release; FOR=()
for option in "$@"; do
  case "$option" in
    --install) INSTALL=yes ;;
    --universal) FOR=(--arch arm64 --arch x86_64); PLACE=apple/Products/Release ;;
    *) echo "unknown option: $option"; exit 2 ;;
  esac
done

swift build -c release --product "$EXEC" --package-path "$ROOT" ${FOR[@]+"${FOR[@]}"}
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$ROOT/.build/$PLACE/$EXEC" "$APP/Contents/MacOS/$EXEC"
[ -f "$ROOT/Resources/AppIcon.icns" ] && cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundleDisplayName</key><string>$NAME</string>
  <key>CFBundleExecutable</key><string>$EXEC</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIdentifier</key><string>$ID</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSUIElement</key><true/>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSAppleEventsUsageDescription</key><string>The address bar asks Finder which folder you are in, and moves the window when you type a path.</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSHumanReadableCopyright</key><string>MIT licence</string>
</dict>
</plist>
PLIST

SIGN="${OLD_HABITS_SIGN_AS:-}"; IN=()
[ -n "${OLD_HABITS_KEYCHAIN:-}" ] && IN=(--keychain "$OLD_HABITS_KEYCHAIN")
if [ -z "$SIGN" ]; then
  # Read once: piping straight into grep -q can end early and look like a miss under pipefail.
  HAVE="$(security find-identity -p codesigning 2>/dev/null || true)"
  for name in "Daniel Spatari Local Code Signing" "Old Habits Local Signing"; do
    case "$HAVE" in *"\"$name\""*) SIGN="$name"; break ;; esac
  done
fi
echo "signing as: ${SIGN:-nobody (ad-hoc)}"
# The hardened runtime keeps other programs from loading code into this one and using its permission to control
# Finder. With it on, asking Finder anything has to be allowed here as well.
MAY="$(mktemp)"; trap 'rm -f "$MAY"' EXIT
cat > "$MAY" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>com.apple.security.automation.apple-events</key><true/></dict></plist>
PLIST
codesign --force --options runtime --entitlements "$MAY" --sign "${SIGN:--}" ${IN[@]+"${IN[@]}"} --identifier "$ID" "$APP"
codesign --verify --strict "$APP"
echo "built $APP ($VERSION, $(lipo -archs "$APP/Contents/MacOS/$EXEC"))"

if [ "$INSTALL" = yes ]; then
  osascript -e "quit app id \"$ID\"" >/dev/null 2>&1 || true
  sleep 1
  rm -rf "/Applications/$NAME.app"
  ditto "$APP" "/Applications/$NAME.app"
  open "/Applications/$NAME.app"
  echo "installed and started /Applications/$NAME.app"
fi
