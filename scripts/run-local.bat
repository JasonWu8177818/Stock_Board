@echo off
REM Stock Board auto price fetch — Windows local runner.
REM Double-click to test manually, or let Task Scheduler run it (see setup-windows.ps1).
setlocal
cd /d "%~dp0.."
if not exist "%USERPROFILE%\Logs" mkdir "%USERPROFILE%\Logs"
set LOG=%USERPROFILE%\Logs\stock-price-fetch.log
echo [%date% %time%] fetch start >> "%LOG%"
where python >nul 2>&1
if %errorlevel%==0 (
  python fetch_prices.py >> "%LOG%" 2>&1
) else (
  py -3 fetch_prices.py >> "%LOG%" 2>&1
)
echo [%date% %time%] fetch done, exit=%errorlevel% >> "%LOG%"
endlocal
