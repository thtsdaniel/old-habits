#!/bin/bash
# Runs the real Old Habits against throwaway apps and files, with real clicks and keys. It uses the mouse, the front
# window and the clipboard, so hands off until it is done.
# Usage: scripts/live-check.sh [parts of case names, "address bar", "cut and paste", "USB sticks", "stopped copy",
# "cut and paste with Cmd", "desktop and recents" or "cmd"]
set -euo pipefail
cd "$(dirname "$0")/.."
swift build 2>&1 | grep -E 'error|warning|Compiling|Build complete' | tail -5
exec .build/debug/LiveCheck "$@"
