#!/bin/bash
# Local Mac runner: fetch latest prices and log the result.
# Called by the launchd job (com.stockboard.pricefetch) and safe to run manually.
set -u

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
LOG_FILE="$HOME/Library/Logs/stock-price-fetch.log"

mkdir -p "$(dirname "$LOG_FILE")"

{
  echo "=== $(date '+%Y-%m-%d %H:%M:%S %Z') ==="
  cd "$REPO_DIR" && python3 fetch_prices.py
} >> "$LOG_FILE" 2>&1

# Keep the log from growing without bound (last ~2000 lines).
tail -n 2000 "$LOG_FILE" > "$LOG_FILE.tmp" && mv "$LOG_FILE.tmp" "$LOG_FILE"
