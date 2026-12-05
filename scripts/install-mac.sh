#!/bin/bash
# Install the stock-price launchd job on macOS.
# Run ONCE on the Mac:  ./scripts/install-mac.sh
# (Cannot be tested on the Linux VM — launchd is macOS-only.)
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PLIST_SRC="$REPO_DIR/scripts/com.stockboard.pricefetch.plist"
PLIST_DST="$HOME/Library/LaunchAgents/com.stockboard.pricefetch.plist"

mkdir -p "$HOME/Library/LaunchAgents"

# Fill in this Mac's actual repo path.
sed "s|__REPO_DIR__|$REPO_DIR|g" "$PLIST_SRC" > "$PLIST_DST"

# Reload (unload first in case an older copy is already loaded).
launchctl unload "$PLIST_DST" 2>/dev/null || true
launchctl load "$PLIST_DST"

echo "Installed: $PLIST_DST"
echo "Repo dir:  $REPO_DIR"
echo
echo "Verify with:"
echo "  launchctl list | grep stockboard"
echo "  tail -f ~/Library/Logs/stock-price-fetch.log"
echo
echo "Test a manual run with:"
echo "  $REPO_DIR/scripts/run-local.sh && cat $REPO_DIR/prices.json"
