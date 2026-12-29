@echo off
setlocal
title Portal Play

:: Elevate once; the WPF app itself is shown by the PowerShell script.
net session >nul 2>&1
if errorlevel 1 (
  powershell.exe -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)

set "APP_DIR=%~dp0src\Assets"
if not exist "%APP_DIR%\PortalPlay.ps1" (
  powershell.exe -NoProfile -Command "[System.Windows.MessageBox]::Show('PortalPlay.ps1 is missing from src\Assets.','Portal Play') | Out-Null"
  exit /b 1
)
if not exist "%APP_DIR%\usque.exe" (
  powershell.exe -NoProfile -Command "[System.Windows.MessageBox]::Show('usque.exe is missing from src\Assets.','Portal Play') | Out-Null"
  exit /b 1
)
if not exist "%APP_DIR%\wintun.dll" (
  powershell.exe -NoProfile -Command "[System.Windows.MessageBox]::Show('wintun.dll is missing from src\Assets.','Portal Play') | Out-Null"
  exit /b 1
)

:: Hide the console host; keep the actual WPF Portal Play window visible.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%APP_DIR%\PortalPlay.ps1"
exit /b %errorlevel%
