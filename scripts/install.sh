#!/bin/bash
# Builds StepAway, puts it into ~/Applications and opens it. Photos and settings are kept.
set -euo pipefail
cd "$(dirname "$0")/.."
# No "grep -q" here: with pipefail it would report "not found" on a match.
if pmset -g assertions | grep "StepAway is active" >/dev/null; then echo "StepAway is active right now. Come back to your Mac first." >&2; exit 1; fi
scripts/build-app.sh prod
DST="$HOME/Applications/StepAway.app"
RUNNING="StepAway.app/Contents/MacOS/StepAway"
pkill -f "$RUNNING" 2>/dev/null || true
for _ in $(seq 1 50); do pgrep -f "$RUNNING" >/dev/null || break; sleep 0.1; done
if pgrep -f "$RUNNING" >/dev/null; then echo "StepAway is still running. Please quit it and try again." >&2; exit 1; fi
mkdir -p "$HOME/Applications"
rm -rf "$DST.new"
cp -R build/StepAway.app "$DST.new"
rm -rf "$DST"
mv "$DST.new" "$DST"
open "$DST"
echo "Installed: $DST"
