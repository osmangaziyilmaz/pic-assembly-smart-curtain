@echo off
REM Home Automation System Launcher
REM ================================

echo Starting Home Automation System...
echo.

REM Activate virtual environment and run
call .venv\Scripts\activate.bat
python run.py

pause
