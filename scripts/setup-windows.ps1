# Stock Board auto price fetch — Windows Task Scheduler setup.
# Run in PowerShell AS ADMINISTRATOR from the repo folder:
#   powershell -ExecutionPolicy Bypass -File .\scripts\setup-windows.ps1
# Requires Python 3 (https://www.python.org/downloads/, tick "Add python.exe to PATH").
$ErrorActionPreference = "Stop"

$repoDir = Split-Path -Parent $PSScriptRoot
$taskName = "StockBoardPriceFetch"
$batPath = Join-Path $repoDir "scripts\run-local.bat"

if (-not (Test-Path $batPath)) { throw "找不到 $batPath，請確認是在 repo 資料夾執行。" }
$python = Get-Command python -ErrorAction SilentlyContinue
if (-not $python) { $python = Get-Command py -ErrorAction SilentlyContinue }
if (-not $python) {
  Write-Host "找不到 Python，請先到 https://www.python.org/downloads/ 安裝 Python 3（安裝時勾選 Add python.exe to PATH），再重跑這支腳本。" -ForegroundColor Yellow
  exit 1
}
Write-Host "Python: $($python.Source)"

# Remove an old task with the same name so re-running stays idempotent.
if (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue) {
  Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
  Write-Host "已移除舊排程。"
}

# Trigger 1: Mon-Fri 09:00, repeat every 10 min until 13:30 (4h30m).
# Trigger 2: Mon-Fri 14:00 close snapshot.
$weekdays = "Monday","Tuesday","Wednesday","Thursday","Friday"
$trigger1 = New-ScheduledTaskTrigger -Weekly -DaysOfWeek $weekdays -At 09:00
# 注意：-RepetitionInterval / -RepetitionDuration 不能直接掛在 -Weekly
# 觸發器上（部分 Windows 會報 AmbiguousParameterSet），改在建立後設定。
$trigger1.Repetition.Interval = "PT10M"
$trigger1.Repetition.Duration = "PT4H30M"
$trigger1.Repetition.StopAtDurationEnd = $true
$trigger2 = New-ScheduledTaskTrigger -Weekly -DaysOfWeek $weekdays -At 14:00

$action = New-ScheduledTaskAction -Execute "cmd.exe" `
  -Argument "/c `"$batPath`"" -WorkingDirectory $repoDir
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries `
  -DontStopIfGoingOnBatteries -StartWhenAvailable `
  -ExecutionTimeLimit (New-TimeSpan -Minutes 5)

Register-ScheduledTask -TaskName $taskName -Action $action `
  -Trigger $trigger1,$trigger2 -Settings $settings `
  -Description "Stock Board auto price fetch (Yahoo Finance, no API key): Mon-Fri 09:00-13:30 every 10 min + 14:00 close." | Out-Null

Write-Host ""
Write-Host "排程已建立：$taskName" -ForegroundColor Green
Write-Host "  執行檔：$batPath"
Write-Host "  Log：$env:USERPROFILE\Logs\stock-price-fetch.log"
Write-Host "  報價檔：$repoDir\prices.json"
Write-Host ""
Write-Host "驗證方式："
Write-Host "  Get-ScheduledTask -TaskName $taskName | Select TaskName, State"
Write-Host "  手動跑一次：Start-ScheduledTask -TaskName $taskName；或直接點兩下 scripts\run-local.bat，再看 prices.json"
