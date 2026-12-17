@echo off
rem Natio hand tracker launcher (Windows)
rem First run: makes a Python venv here and installs MediaPipe (1-2 minutes).
setlocal
cd /d "%~dp0"
title Natio hand tracker

if exist ".venv\Scripts\python.exe" goto run

echo [Natio] First run: setting up the hand tracker. This takes 1-2 minutes...
set "PYEXE="
for %%V in (3.12 3.13 3.11 3.10 3) do (
  if not defined PYEXE (
    py -%%V -c "import sys" >nul 2>&1 && set "PYEXE=py -%%V"
  )
)
if not defined PYEXE (
  python -c "import sys; sys.exit(0 if sys.version_info >= (3, 9) else 1)" >nul 2>&1 && set "PYEXE=python"
)
if not defined PYEXE (
  echo.
  echo [Natio] Python 3 was not found.
  echo         Install Python 3.12 from https://www.python.org/downloads/
  echo         ^(check "Add python.exe to PATH" in the installer^) and run this again.
  echo.
  pause
  exit /b 1
)

echo [Natio] Using %PYEXE%
%PYEXE% -m venv .venv
if errorlevel 1 goto fail
".venv\Scripts\python.exe" -m pip install --upgrade pip >nul
".venv\Scripts\python.exe" -m pip install -r requirements.txt
if errorlevel 1 goto fail

:run
".venv\Scripts\python.exe" hand_tracker.py --show %*
if errorlevel 1 pause
exit /b 0

:fail
echo.
echo [Natio] Setup failed. Delete the .venv folder here and try again.
rmdir /s /q ".venv" >nul 2>&1
pause
exit /b 1
