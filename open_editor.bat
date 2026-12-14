@echo off
where godot >nul 2>nul
if %ERRORLEVEL% EQU 0 (
    start "" godot --editor "--path" "%~dp0."
    exit /b 0
)
for /f "delims=" %%G in ('dir /b /s "%LOCALAPPDATA%\Microsoft\WinGet\Packages\Godot_v4*_win64.exe" 2^>nul') do (
    start "" "%%G" --editor "--path" "%~dp0."
    exit /b 0
)
echo Could not find Godot 4. Install via: winget install GodotEngine.GodotEngine
pause
