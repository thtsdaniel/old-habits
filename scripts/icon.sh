#!/bin/bash
# Redraws the app icon from Resources/icon.swift. Only needed after changing that file; the result is committed.
set -euo pipefail
cd "$(dirname "$0")/.."
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
mkdir "$TMP/AppIcon.iconset"
swiftc -o "$TMP/draw" Resources/icon.swift
"$TMP/draw" "$TMP/AppIcon.iconset"
iconutil -c icns -o Resources/AppIcon.icns "$TMP/AppIcon.iconset"
cp "$TMP/AppIcon.iconset/icon_256x256.png" Resources/icon.png
ls -lh Resources/AppIcon.icns Resources/icon.png | awk '{print $5, $9}'
