@echo off
rem One-command setup: double-click or run from any terminal.
rem All arguments are forwarded, e.g. setup.cmd -Reset
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\setup.ps1" %*
if errorlevel 1 (
  echo.
  echo Setup failed - see the messages above.
) else (
  echo.
  echo Press any key to close.
)
pause >nul