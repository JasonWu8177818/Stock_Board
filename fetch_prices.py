#!/usr/bin/env python3
"""Auto-fetch Taiwan stock prices from Yahoo Finance (no API key, no subscription).

Reads symbols.json, fetches each symbol's latest quote from Yahoo Finance's
public v8 chart endpoint (query1, falling back to query2), and writes
prices.json atomically, plus a JSONP twin prices.js
(window.STOCK_BOARD_PRICES) so a locally opened (file://) dashboard can load
the prices with a <script> tag — browsers block fetch() from file:// pages.
Also appends one JSON line per successful symbol to
history.jsonl.

Staleness rule (mirrors the existing 00662 alert hook): the quote's own date
(regularMarketTime in Asia/Taipei) is always recorded as-is. When the quote
date is not today (weekend / holiday / after close), the entry is marked
"stale": true instead of being dropped, so the Pages site and the stock board
can keep showing the most recent trading day's price with an honest date.

Validation per symbol:
  - price must be numeric and > 0
  - if prevClose is present, |price/prevClose - 1| must be <= 10.5%
    (TWSE daily limit is +/-10%; the extra 0.5pt is rounding slack)
A symbol that fails validation is skipped with a stderr warning; the other
symbols still run. Exit 0 if at least one symbol succeeds, 1 if all fail.

Standard library only (urllib, json, datetime, pathlib) so it runs on macOS
and in GitHub Actions with no pip installs.
"""

import json
import sys
import urllib.error
import urllib.request
from datetime import datetime, timedelta, timezone
from pathlib import Path

try:
    from zoneinfo import ZoneInfo
    TAIPEI = ZoneInfo("Asia/Taipei")
except Exception:  # pragma: no cover - very old Python without zoneinfo
    TAIPEI = timezone(timedelta(hours=8))

UTC = timezone.utc
BASE_DIR = Path(__file__).resolve().parent
SYMBOLS_FILE = BASE_DIR / "symbols.json"
PRICES_FILE = BASE_DIR / "prices.json"
PRICES_JS_FILE = BASE_DIR / "prices.js"
HISTORY_FILE = BASE_DIR / "history.jsonl"

HOSTS = ("query1.finance.yahoo.com", "query2.finance.yahoo.com")
USER_AGENT = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36"
TIMEOUT = 15
MAX_MOVE = 0.105  # 10.5%


def log_warn(msg):
    print(f"warning: {msg}", file=sys.stderr)


def fetch_meta(ticker):
    """Fetch chart meta for one Yahoo ticker from query1, then query2."""
    last_err = None
    for host in HOSTS:
        url = f"https://{host}/v8/finance/chart/{ticker}?range=1d&interval=1d"
        req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
        try:
            with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:
                data = json.load(resp)
        except (urllib.error.URLError, TimeoutError, json.JSONDecodeError) as e:
            last_err = e
            continue
        try:
            meta = data["chart"]["result"][0]["meta"]
        except (KeyError, IndexError, TypeError) as e:
            last_err = e
            continue
        return meta
    raise RuntimeError(f"all Yahoo hosts failed for {ticker}: {last_err}")


def build_entry(symbol, name, meta, fetched_at):
    price = meta.get("regularMarketPrice")
    prev = meta.get("chartPreviousClose")
    mkt_time = meta.get("regularMarketTime")

    if not isinstance(price, (int, float)) or isinstance(price, bool) or price <= 0:
        raise ValueError(f"{symbol}: invalid price {price!r}")
    if prev is not None:
        if not isinstance(prev, (int, float)) or isinstance(prev, bool) or prev <= 0:
            raise ValueError(f"{symbol}: invalid prevClose {prev!r}")
        move = abs(price / prev - 1)
        if move > MAX_MOVE:
            raise ValueError(
                f"{symbol}: price {price} moved {move:.2%} vs prevClose {prev}, "
                f"over the 10.5% limit - skipping"
            )
        change_pct = round((price / prev - 1) * 100, 2)
    else:
        change_pct = None

    if isinstance(mkt_time, (int, float)):
        quote_dt = datetime.fromtimestamp(mkt_time, tz=TAIPEI)
        quote_date = quote_dt.date().isoformat()
    else:
        quote_date = None

    today = datetime.now(tz=TAIPEI).date().isoformat()
    return {
        "symbol": symbol,
        "name": name,
        "price": price,
        "prevClose": prev,
        "changePct": change_pct,
        "quoteDate": quote_date,
        "stale": (quote_date != today) if quote_date else True,
        "fetchedAt": fetched_at,
    }


def main():
    try:
        symbols = json.loads(SYMBOLS_FILE.read_text(encoding="utf-8"))
    except Exception as e:
        print(f"error: cannot read {SYMBOLS_FILE}: {e}", file=sys.stderr)
        return 2

    fetched_at = datetime.now(tz=UTC).isoformat().replace("+00:00", "Z")
    entries = []
    failed = []

    for item in symbols:
        symbol = item["symbol"]
        name = item.get("name", "")
        ticker = f"{symbol}.TW"
        try:
            meta = fetch_meta(ticker)
            entries.append(build_entry(symbol, name, meta, fetched_at))
        except Exception as e:
            log_warn(str(e))
            failed.append(symbol)

    if not entries:
        print("error: all symbols failed, prices.json not updated", file=sys.stderr)
        return 1

    payload = {
        "generatedAt": fetched_at,
        "source": "Yahoo Finance",
        "prices": entries,
    }

    # Atomic write: temp file in the same directory, then rename.
    tmp = PRICES_FILE.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n",
                   encoding="utf-8")
    tmp.replace(PRICES_FILE)

    # JSONP twin for file:// pages: browsers block fetch() from a locally
    # opened HTML file, but a <script> tag is not subject to CORS, so the
    # dashboard loads this file as a script instead of fetching prices.json.
    tmp_js = PRICES_JS_FILE.with_suffix(".js.tmp")
    tmp_js.write_text("window.STOCK_BOARD_PRICES = " +
                      json.dumps(payload, ensure_ascii=False) + ";\n",
                      encoding="utf-8")
    tmp_js.replace(PRICES_JS_FILE)

    # Append one JSON line per successful symbol.
    with HISTORY_FILE.open("a", encoding="utf-8") as f:
        for e in entries:
            f.write(json.dumps(e, ensure_ascii=False) + "\n")

    parts = []
    for e in entries:
        tag = f"{e['symbol']}={e['price']} ({e['quoteDate']}"
        tag += ", stale" if e["stale"] else ", fresh"
        tag += ")"
        parts.append(tag)
    summary = f"OK {len(entries)}/{len(symbols)} symbols: " + ", ".join(parts)
    if failed:
        summary += f" | failed: {', '.join(failed)}"
    summary += " -> prices.json + prices.js"
    print(summary)
    return 0


if __name__ == "__main__":
    sys.exit(main())
