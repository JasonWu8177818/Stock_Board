# Stock Board 自動報價 — Windows 一鍵安裝腳本（全自動）
#
# 用法（以系統管理員身分開 PowerShell，貼上下面這行即可）：
#   irm https://raw.githubusercontent.com/JasonWu8177818/Stock_Board/main/scripts/install-all.ps1 | iex
#
# 它會依序做完：
#   1. 檢查是否為系統管理員，不是就自動要求提升權限（UAC）
#   2. 檢測 Python 3，沒有就安裝（先試 winget，失敗改直接下載官方安裝檔）
#   3. 檢測 Git，沒有就安裝（先試 winget，失敗改直接下載）
#   4. 從 GitHub 拉取 Stock_Board 程式本體（已有就 git pull 更新）
#   5. 建立工作排程器排程（週一至週五 09:00-13:30 每 10 分鐘、14:00 各跑一次）
#   6. 立刻手動跑一次抓價，並印出報價驗證
# 全程不需要手動裝任何東西，裝完直接可用。

$ErrorActionPreference = "Stop"
chcp 65001 | Out-Null

$RepoUrl  = "https://github.com/JasonWu8177818/Stock_Board.git"
$TargetDir = Join-Path $env:USERPROFILE "Stock_Board"
$TaskName  = "StockBoardPriceFetch"

function Write-Step($msg) { Write-Host ""; Write-Host "== $msg ==" -ForegroundColor Cyan }
function Write-Ok($msg)   { Write-Host "  [OK] $msg" -ForegroundColor Green }
function Write-Info($msg) { Write-Host "  $msg" }
function Write-Warn($msg) { Write-Host "  [注意] $msg" -ForegroundColor Yellow }

function Refresh-Path {
  $machine = [Environment]::GetEnvironmentVariable("Path", "Machine")
  $user    = [Environment]::GetEnvironmentVariable("Path", "User")
  $env:Path = "$machine;$user"
}

function Test-Python {
  foreach ($cmd in @("python", "py")) {
    try {
      $v = & $cmd --version 2>$null
      if ($LASTEXITCODE -eq 0 -and $v -match "Python 3\.(\d+)") { return $true }
    } catch { }
  }
  foreach ($p in @("$env:LOCALAPPDATA\Programs\Python\Python312\python.exe",
                   "$env:ProgramFiles\Python312\python.exe",
                   "$env:ProgramFiles\Python311\python.exe")) {
    if (Test-Path $p) {
      $dir = Split-Path $p
      if ($env:Path -notlike "*$dir*") { $env:Path = "$dir;$env:Path" }
      return $true
    }
  }
  return $false
}

function Test-Git {
  try { git --version 2>$null | Out-Null; if ($LASTEXITCODE -eq 0) { return $true } } catch { }
  $gitExe = "$env:ProgramFiles\Git\bin\git.exe"
  if (Test-Path $gitExe) {
    $dir = Split-Path $gitExe
    if ($env:Path -notlike "*$dir*") { $env:Path = "$dir;$env:Path" }
    return $true
  }
  return $false
}

function Install-WithWinget($id, $label) {
  $winget = Get-Command winget -ErrorAction SilentlyContinue
  if (-not $winget) { Write-Warn "這台電腦沒有 winget，改用直接下載安裝。"; return $false }
  Write-Info "用 winget 安裝 $label …（可能需要一兩分鐘）"
  try {
    winget install -e --id $id --accept-source-agreements --accept-package-agreements --silent
    if ($LASTEXITCODE -ne 0) { throw "winget 回傳錯誤碼 $LASTEXITCODE" }
    Refresh-Path
    return $true
  } catch {
    Write-Warn "winget 安裝 $label 失敗：$($_.Exception.Message)"
    return $false
  }
}

function Install-PythonFallback {
  $url  = "https://www.python.org/ftp/python/3.12.7/python-3.12.7-amd64.exe"
  $dest = Join-Path $env:TEMP "python-3.12.7-amd64.exe"
  Write-Info "直接下載 Python 官方安裝檔 …"
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  Invoke-WebRequest -Uri $url -OutFile $dest -UseBasicParsing
  Write-Info "靜默安裝 Python 3.12 …"
  Start-Process -FilePath $dest -ArgumentList "/quiet InstallAllUsers=1 PrependPath=1 Include_test=0" -Wait
  Remove-Item $dest -ErrorAction SilentlyContinue
  Refresh-Path
}

function Install-GitFallback {
  $url  = "https://github.com/git-for-windows/git/releases/download/v2.47.1.windows.1/Git-2.47.1-64-bit.exe"
  $dest = Join-Path $env:TEMP "Git-2.47.1-64-bit.exe"
  Write-Info "直接下載 Git 安裝檔 …"
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  Invoke-WebRequest -Uri $url -OutFile $dest -UseBasicParsing
  Write-Info "靜默安裝 Git …"
  Start-Process -FilePath $dest -ArgumentList "/VERYSILENT /NORESTART" -Wait
  Remove-Item $dest -ErrorAction SilentlyContinue
  Refresh-Path
}

# ---- 0. 系統管理員權限（排程器需要） ----
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
  if ($PSCommandPath) {
    Write-Host "需要系統管理員權限，正在重新以管理員身分啟動（會跳出 UAC 詢問）…"
    Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`"" -Verb RunAs
  } else {
    Write-Host "需要系統管理員權限，正在重新以管理員身分啟動（會跳出 UAC 詢問）…"
    Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -Command `"irm https://raw.githubusercontent.com/JasonWu8177818/Stock_Board/main/scripts/install-all.ps1 | iex`"" -Verb RunAs
  }
  exit
}

Write-Host "Stock Board 自動報價 — 一鍵安裝開始" -ForegroundColor Green

# ---- 1. Python ----
Write-Step "檢查 Python 3"
if (Test-Python) {
  Write-Ok "Python 已安裝：$(python --version 2>$null)$(if (-not $?) { py -3 --version })"
} else {
  Write-Info "找不到 Python，開始安裝…"
  if (-not (Install-WithWinget "Python.Python.3.12" "Python 3.12")) { Install-PythonFallback }
  if (-not (Test-Python)) { throw "Python 安裝後仍找不到，請手動安裝 https://www.python.org/downloads/（勾選 Add python.exe to PATH）後再跑一次。" }
  Write-Ok "Python 安裝完成：$(python --version 2>$null)"
}

# ---- 2. Git ----
Write-Step "檢查 Git"
if (Test-Git) {
  Write-Ok "Git 已安裝：$(git --version)"
} else {
  Write-Info "找不到 Git，開始安裝…"
  if (-not (Install-WithWinget "Git.Git" "Git")) { Install-GitFallback }
  if (-not (Test-Git)) { throw "Git 安裝後仍找不到，請手動安裝 https://git-scm.com/download/win 後再跑一次。" }
  Write-Ok "Git 安裝完成：$(git --version)"
}

# ---- 3. 拉取程式本體 ----
Write-Step "拉取 Stock_Board 程式本體"
if (Test-Path (Join-Path $TargetDir ".git")) {
  Write-Info "已有 $TargetDir，更新到最新版…"
  git -C $TargetDir pull --ff-only
  if ($LASTEXITCODE -ne 0) { Write-Warn "git pull 失敗（可能有本機修改），繼續用現有檔案安裝。" }
} elseif (Test-Path $TargetDir) {
  throw "$TargetDir 已存在但不是 Git 儲存庫，請先把它改名或刪掉再跑一次。"
} else {
  git clone $RepoUrl $TargetDir
  if ($LASTEXITCODE -ne 0) { throw "git clone 失敗，請檢查網路後再跑一次。" }
}
if (-not (Test-Path (Join-Path $TargetDir "fetch_prices.py"))) { throw "程式本體拉取後找不到 fetch_prices.py，請檢查 $TargetDir 是否完整。" }
Write-Ok "程式本體在 $TargetDir"

# ---- 4. 建立排程 ----
Write-Step "建立工作排程器排程"
$setupScript = Join-Path $TargetDir "scripts\setup-windows.ps1"
if (-not (Test-Path $setupScript)) { throw "找不到 $setupScript，程式本體可能不完整。" }
# 注意：Windows 預設執行原則是 Restricted，直接呼叫 .ps1 檔會被擋
# （「因為這個系統上已停用指令碼執行」），所以改用 Bypass 單次執行。
& powershell.exe -ExecutionPolicy Bypass -File $setupScript

# ---- 5. 立刻驗證：跑一次抓價 ----
Write-Step "驗證：立刻跑一次抓價"
$batPath = Join-Path $TargetDir "scripts\run-local.bat"
cmd /c "`"$batPath`""
$pricesPath = Join-Path $TargetDir "prices.json"
if (Test-Path $pricesPath) {
  $data = Get-Content $pricesPath -Raw | ConvertFrom-Json
  foreach ($p in $data.prices) {
    Write-Ok "$($p.symbol) $($p.name)：$($p.price)（前收 $($p.prevClose)，報價日 $($p.quoteDate)）"
  }
} else {
  Write-Warn "沒產生 prices.json，請看 %USERPROFILE%\Logs\stock-price-fetch.log 的錯誤訊息。"
}

# ---- 6. 總結 ----
Write-Step "安裝完成"
$task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
if ($task) { Write-Ok "排程已建立：$TaskName（狀態：$($task.State)）" }
else { Write-Warn "排程沒建立成功，請手動執行 $setupScript 看錯誤訊息。" }
Write-Host ""
Write-Host "  程式目錄：$TargetDir"
Write-Host "  報價檔案：$pricesPath"
Write-Host "  執行紀錄：$env:USERPROFILE\Logs\stock-price-fetch.log"
Write-Host "  下次自動執行：交易日 09:00-13:30 每 10 分鐘、14:00 收盤定稿"
Write-Host "  手動測試：點兩下 $batPath"
Write-Host ""
Write-Host "完成！電腦開著就會自動更新報價。" -ForegroundColor Green
