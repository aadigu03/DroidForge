@echo off
title DroidForge
cd /d "%~dp0"
echo Starting DroidForge... (you can minimise this black window, but do not close it)
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File "app\DroidForge.ps1"
if errorlevel 1 (
  echo.
  echo DroidForge closed with an error. The message above may explain why.
  pause
)
