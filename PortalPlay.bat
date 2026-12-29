@echo off
setlocal
title Portal Play

:: Request administrator rights for Wintun and network route/DNS changes.
net session >nul 2>&1
if not "%errorlevel%"=="0" (
  powershell.exe -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)

set "APP_DIR=%~dp0src\Assets\"
if not exist "%APP_DIR%PortalPlay.ps1" (
  echo [ERROR] PortalPlay.ps1 was not found beside this BAT file.
  pause
  exit /b 1
)
if not exist "%APP_DIR%usque.exe" (
  echo [ERROR] usque.exe was not found beside this BAT file.
  pause
  exit /b 1
)
if not exist "%APP_DIR%wintun.dll" (
  echo [ERROR] wintun.dll was not found beside this BAT file.
  pause
  exit /b 1
)

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -STA -File "%APP_DIR%PortalPlay.ps1"
set "RESULT=%errorlevel%"
if not "%RESULT%"=="0" (
  echo.
  echo Portal Play closed with exit code %RESULT%.
  pause
)
exit /b %RESULT%
