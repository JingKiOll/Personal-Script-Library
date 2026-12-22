@echo off
chcp 65001 >nul
cd /d "%~dp0"

echo ============================================
echo   Codex Offline Chinese Activator
echo ============================================
echo.

where python >nul 2>nul
if errorlevel 1 (
  echo [ERROR] python not found in PATH. Install Python 3.13 x64 first.
  echo.
  pause
  exit /b 1
)

if not exist ".venv\Scripts\python.exe" (
  echo [INFO] Creating virtual environment .venv ...
  python -m venv .venv
  if errorlevel 1 (
    echo [ERROR] Failed to create .venv.
    echo.
    pause
    exit /b 1
  )
)

".venv\Scripts\python.exe" -c "import plyvel_next" >nul 2>nul
if errorlevel 1 (
  echo [INFO] Installing plyvel-next==2.1.2 ...
  ".venv\Scripts\python.exe" -m pip install --no-cache-dir plyvel-next==2.1.2
  if errorlevel 1 (
    echo [ERROR] pip install failed. Check network or pip config.
    echo.
    pause
    exit /b 1
  )
)

echo [INFO] Starting script ...
echo.
".venv\Scripts\python.exe" "codex_zh_activate.py" %*

echo.
echo [INFO] Program exited.
pause
