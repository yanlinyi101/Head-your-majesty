@echo off
setlocal
cd /d "%~dp0..\.." || exit /b 1
set "PY=artifacts\stream-env\Scripts\python.exe"
if not exist "%PY%" (
    python -m venv artifacts\stream-env || goto failed
)
"%PY%" -c "import av,aiortc,aiohttp" >nul 2>&1
if errorlevel 1 (
    "%PY%" -m pip install -r tools\stream\requirements.txt || goto failed
)
"%PY%" -X utf8 tools\stream\start.py %*
if errorlevel 1 goto failed
exit /b 0
:failed
echo Could not start the local stream. See artifacts\stream-local for logs.
pause
exit /b 1
