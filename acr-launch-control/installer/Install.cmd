@echo off
title Launch Control - Install
if not exist "%~dp0installer\install.ps1" (
  echo Extract the whole zip first, then run Install.cmd from the extracted folder.
  pause
  exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0installer\install.ps1"
if errorlevel 1 pause
