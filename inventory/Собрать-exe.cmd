@echo off
chcp 65001 >nul
setlocal
pushd "%~dp0"

echo ============================================
echo   Building Inventory.exe (distribution kit)
echo ============================================
echo.
echo You need: Windows + internet (ps2exe will be installed once).
echo Endpoint URL is the Google Apps Script web app URL ending with /exec.
echo.

set "ENDPOINT="
set /p "ENDPOINT=Endpoint URL: "
if "%ENDPOINT%"=="" goto :noendpoint
echo %ENDPOINT% | findstr /i "docs.google.com/spreadsheets" >nul && goto :wronglink

set "SECRET="
set /p "SECRET=Secret (SECRET from Code.gs): "

echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Build-Exe.ps1" -Endpoint "%ENDPOINT%" -Secret "%SECRET%" -HideConsole
set "RC=%ERRORLEVEL%"

echo.
if exist "%~dp0dist\Inventory.exe" (
    echo File ready: "%~dp0dist\Inventory.exe"
    explorer /select,"%~dp0dist\Inventory.exe"
) else (
    echo Build failed. Read the messages above.
)

popd
pause
exit /b %RC%

:noendpoint
echo.
echo Endpoint is required. Run the Apps Script setup first (see apps-script\README.md).
popd
pause
exit /b 2

:wronglink
echo.
echo That is the Google Sheets link, not the web app URL.
echo Open the spreadsheet - Extensions - Apps Script - Deploy - Manage deployments,
echo and copy the "Web app URL": https://script.google.com/macros/s/.../exec
popd
pause
exit /b 3
