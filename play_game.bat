@echo off
where godot >nul 2>nul
if %ERRORLEVEL% EQU 0 (
    if not exist "%~dp0.godot\global_script_class_cache.cfg" (
        godot --headless --import "--path" "%~dp0."
    )
    start "" godot "--path" "%~dp0."
    exit /b 0
)
for /f "delims=" %%G in ('dir /b /s "%LOCALAPPDATA%\Microsoft\WinGet\Packages\Godot_v4*_win64.exe" 2^>nul') do (
    if not exist "%~dp0.godot\global_script_class_cache.cfg" (
        "%%G" --headless --import "--path" "%~dp0."
    )
    start "" "%%G" "--path" "%~dp0."
    exit /b 0
)
echo Could not find Godot 4. Install via: winget install GodotEngine.GodotEngine
pause
