@echo off
rem Aether Plaza launcher. Works from any folder the repo is cloned into.
set "GODOT=C:	ools\godot\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT%" (
  echo Godot 4.7.2 not found: %GODOT%
  echo Download "Godot_v4.7.2-stable_win64.exe.zip" from https://godotengine.org/download/archive/ and unzip it into C:	ools\godot
  pause
  exit /b 1
)
start "" "%GODOT%" --path "%~dp0."
