@echo off
rem Double-click to undo the patch. Asks first, then Windows asks for administrator rights.
if exist "%~dp0easy.ps1" (
    "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0easy.ps1" -Mode Rollback
) else (
    echo Extract the whole ZIP file first: right-click it and choose "Extract All".
    echo Then open the new folder and double-click this file again.
)
echo.
pause
