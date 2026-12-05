# 證券持股自動報價

自動抓取台股持股報價，**不用訂閱、不用申請 API Key、不用任何付費服務**。

原理：伺服器端（GitHub Actions 或你的 Mac）直接向 Yahoo Finance 的公開端點
`query1.finance.yahoo.com/v8/finance/chart/<代號>.TW` 發 HTTP 請求，取回
`regularMarketPrice`（最新價）、`chartPreviousClose`（前收）、`regularMarketTime`
（報價時間）。瀏覽器裡的單一網頁會被 CORS 擋下來，但伺服器端的程式不受此限，
所以這份專案是一個小程式＋排程，而不是網頁裡的 fetch。

> 提醒：Yahoo 這個端點是公開但非官方的，沒有服務保證，報價約延遲 15 分鐘，
> 僅供個人記帳參考。抓不到時會保留上一次的報價並標示，不會用錯誤的數字蓋掉。

## 檔案說明

| 檔案 | 用途 |
| --- | --- |
| `fetch_prices.py` | 抓價主程式，Python 3 標準函式庫 only（urllib/json/datetime/pathlib），不需 pip 安裝 |
| `symbols.json` | 持股清單（代號＋名稱），要加股票改這裡就好，程式會自動補 `.TW` |
| `prices.json` | 抓價結果（由程式產生、Actions 提交） |
| `history.jsonl` | 每次成功抓價的紀錄，一行一筆，可累積成趨勢圖的資料 |
| `index.html` | GitHub Pages 用的小頁面，相對路徑讀 `./prices.json`，無外部依賴 |
| `.github/workflows/fetch-prices.yml` | GitHub Actions 排程 |
| `scripts/run-local.sh` | Mac 本機執行腳本（寫 log 到 `~/Library/Logs/stock-price-fetch.log`） |
| `scripts/run-local.bat` | Windows 本機執行腳本（寫 log 到 `%USERPROFILE%\Logs\stock-price-fetch.log`） |
| `scripts/setup-windows.ps1` | Windows 一鍵安裝工作排程器（Task Scheduler）排程 |
| `scripts/com.stockboard.pricefetch.plist` | Mac launchd 排程設定 |
| `scripts/install-mac.sh` | Mac 一鍵安裝 launchd 排程 |
| `.gitignore` | 忽略 `__pycache__/`、`.DS_Store`、log |

## GitHub Actions 排程（台北時間）

- 交易日（週一至週五）**09:00–13:50 每 10 分鐘**抓一次：cron `*/10 1-5 * * 1-5`（UTC 01:00–05:50）
- 交易日 **14:00 收盤定稿**再抓一次：cron `0 6 * * 1-5`（UTC 06:00）
- 也可到 Actions 頁面按 **Run workflow** 手動觸發（`workflow_dispatch`）

每次執行後，若 `prices.json` 或 `history.jsonl` 有變動就自動 commit 並 push
（commit 訊息 `chore: update prices [skip ci]`），沒變動就不提交。
Actions 需要 `permissions: contents: write` 才能 push，workflow 已設定。

## Windows 本機版

### 一鍵安裝（推薦）

以**系統管理員身分**開 PowerShell，貼上這行，剩下的全部自動：檢測 Python/Git、缺的幫你裝、拉程式、建排程、跑一次驗證。

```powershell
irm https://raw.githubusercontent.com/JasonWu8177818/Stock_Board/main/scripts/install-all.ps1 | iex
```

裝完會顯示報價（0050、00662）和排程狀態。程式裝在 `%USERPROFILE%\Stock_Board`，報價在 `prices.json`，log 在 `%USERPROFILE%\Logs\stock-price-fetch.log`。

### 手動安裝

先裝好兩樣東西：Python 3（[python.org 下載](https://www.python.org/downloads/)，安裝時勾選 **Add python.exe to PATH**）和 Git，接著：

```powershell
git clone https://github.com/JasonWu8177818/Stock_Board.git
cd Stock_Board
```

再用**系統管理員身分**開 PowerShell，執行：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\setup-windows.ps1
```

它會建立一個名為 `StockBoardPriceFetch` 的工作排程器工作：週一至週五 09:00–13:30 每 10 分鐘、14:00 各跑一次，報價寫進 `prices.json`，log 在 `%USERPROFILE%\Logs\stock-price-fetch.log`。驗證方式：

```powershell
Get-ScheduledTask -TaskName StockBoardPriceFetch | Select TaskName, State
```

手動測試一次：直接點兩下 `scripts\run-local.bat`，再看 `prices.json` 有沒有更新。

> 注意：`fetch_prices.py` 本身是純 Python 標準函式庫，Mac、Windows、Linux 都能跑；只有「排程」分平台，Mac 用 launchd、Windows 用工作排程器。

## Mac 本機版

在 Mac 上 clone 這份 repo 後執行：

```bash
./scripts/install-mac.sh
```

它會把 launchd 設定檔裝到 `~/Library/LaunchAgents/com.stockboard.pricefetch.plist`
（週一至週五 09:00–13:30 每 10 分鐘、14:00 各跑一次，共 145 個排程），並載入生效。
驗證方式：

```bash
launchctl list | grep stockboard
tail -f ~/Library/Logs/stock-price-fetch.log
```

手動測試一次：

```bash
./scripts/run-local.sh && cat prices.json
```

> 注意：launchd 是 macOS 才有的功能，無法在 Linux VM 上測試，第一次請在 Mac 上
> 執行安裝腳本後用上面指令確認。

## `prices.json` 格式

```json
{
  "generatedAt": "2026-12-05T03:50:00Z",
  "source": "Yahoo Finance",
  "prices": [
    {
      "symbol": "0050",
      "name": "元大台灣50",
      "price": 96.4,
      "prevClose": 99.2,
      "changePct": -2.82,
      "quoteDate": "2026-12-04",
      "stale": true,
      "fetchedAt": "2026-12-05T03:50:00Z"
    }
  ]
}
```

欄位說明：`price` 為最新價，`prevClose` 為前一日收盤價，`changePct` 為漲跌幅 %，
`quoteDate` 為**報價本身的日期**（絕不偽裝成今天），`stale` 為 true 表示報價日
不是今天（週末／假日／收盤後，顯示的是最近一個交易日的價）。

## 驗證規則

- 價格必須是數字且大於 0，否則該檔跳過並寫 stderr 警告
- 價格相對前收變動超過 ±10.5%（台股漲跌幅 ±10%，多留 0.5% 四捨五入空間）
  就視為異常，該檔跳過不寫入
- 單一檔失敗不影響其他檔；全部失敗才以非零結束碼退出，`prices.json` 不更新

## 看板怎麼用這份報價

證券部位損益看板（My_Stock_DashBoard）只要定時讀這個公開檔案即可：

```
https://JasonWu8177818.github.io/stock-board-auto-price/prices.json
```

對照 `quoteDate` 寫入當日價格，`stale` 為 true 時照舊顯示但標示為非當日價；
手動輸入的價格永遠優先於自動抓價。
