#!/bin/bash
# Runs the real Old Habits against a throwaway app, with real clicks. Hands off the mouse until it is done.
# Usage: scripts/live-check.sh [parts of case names]
set -euo pipefail
cd "$(dirname "$0")/.."
swift build 2>&1 | grep -E 'error|warning|Compiling|Build complete' | tail -5
exec .build/debug/LiveCheck "$@"
