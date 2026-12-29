@echo off
setlocal
title Portal Play

:: Request administrator rights for Wintun and network route/DNS changes.
net session >nul 2>&1
if errorlevel 1 (
  powershell.exe -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)

set "APP_DIR=%~dp0"
if not exist "%APP_DIR%PortalPlay.ps1" (
  powershell.exe -NoProfile -Command "Add-Type -AssemblyName PresentationFramework; [System.Windows.MessageBox]::Show('PortalPlay.ps1 is missing from the PortalPlay folder.','Portal Play') | Out-Null"
  exit /b 1
)
if not exist "%APP_DIR%usque.exe" (
  powershell.exe -NoProfile -Command "Add-Type -AssemblyName PresentationFramework; [System.Windows.MessageBox]::Show('usque.exe is missing from the PortalPlay folder.','Portal Play') | Out-Null"
  exit /b 1
)
if not exist "%APP_DIR%wintun.dll" (
  powershell.exe -NoProfile -Command "Add-Type -AssemblyName PresentationFramework; [System.Windows.MessageBox]::Show('wintun.dll is missing from the PortalPlay folder.','Portal Play') | Out-Null"
  exit /b 1
)

:: Launch the local WPF UI; no downloads and no visible command window.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%APP_DIR%PortalPlay.ps1"
exit /b %errorlevel%
