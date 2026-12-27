#!/bin/bash
# Quits StepAway and removes the app and the Telegram token. The photos are kept.
set -euo pipefail
if pmset -g assertions | grep "StepAway is active" >/dev/null; then echo "StepAway is active right now. Come back to your Mac first." >&2; exit 1; fi
pkill -f "StepAway.app/Contents/MacOS/StepAway" 2>/dev/null || true
rm -rf "$HOME/Applications/StepAway.app"
rm -f "$HOME/Library/Application Support/StepAway/telegram.json"
rmdir "$HOME/Library/Application Support/StepAway" 2>/dev/null || true
echo "Removed. Your photos are kept (by default in ~/Pictures/StepAway)."
