@echo off
title Launch Control - Uninstall
if not exist "%~dp0installer\install.ps1" (
  echo Extract the whole zip first, then run Uninstall.cmd from the extracted folder.
  pause
  exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0installer\install.ps1" -Uninstall
if errorlevel 1 pause
