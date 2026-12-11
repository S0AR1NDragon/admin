@echo off
chcp 65001 >nul
setlocal
pushd "%~dp0"

echo Starting inventory collection...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Collect-Inventory.ps1" -NoSend -Clipboard %*
set "RC=%ERRORLEVEL%"

popd
echo.
pause
exit /b %RC%
