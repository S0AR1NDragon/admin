@echo off
chcp 65001 >nul
setlocal
pushd "%~dp0"

echo ============================================
echo   Receiver check  /  Proverka priyomnika
echo ============================================
echo.
echo Sends one test record and shows the answer.
echo Paste the web app URL (the one ending with /exec).
echo.

set "ENDPOINT="
set /p "ENDPOINT=Web app URL: "
if "%ENDPOINT%"=="" goto :nourl

set "SECRET="
set /p "SECRET=Access code (SECRET from Code.gs): "

echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Test-Receiver.ps1" -Endpoint "%ENDPOINT%" -Secret "%SECRET%"
set "RC=%ERRORLEVEL%"

popd
echo.
pause
exit /b %RC%

:nourl
echo.
echo URL is required.
popd
pause
exit /b 2
