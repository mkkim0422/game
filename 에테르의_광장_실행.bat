@echo off
rem Aether Plaza launcher. Works from any folder the repo is cloned into.
set "GODOT=C:\tools\godot\Godot_v4.7.2-stable_win64.exe"
rem Fallback: Godot installed with winget
if not exist "%GODOT%" for /d %%D in ("%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_*") do if exist "%%D\Godot_v4.7.2-stable_win64.exe" set "GODOT=%%D\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT%" (
  echo Godot 4.7.2 not found: %GODOT%
  echo Download "Godot_v4.7.2-stable_win64.exe.zip" from https://godotengine.org/download/archive/ and unzip it into C:\tools\godot
  pause
  exit /b 1
)
start "" "%GODOT%" --path "%~dp0."
