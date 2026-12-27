@echo off
cd /d "%~dp0.."
python -m venv .venv || exit /b 1
.venv\Scripts\python.exe -m pip install wxPython sounddevice pynput uiautomation soxr numpy || exit /b 1
echo Launch with .venv\Scripts\python.exe desktop\app.py
