@echo off
rem Copies backup\savegame.json into the Godot user folder. Does nothing if a save already exists there.
set "DST=%APPDATA%\Godot\app_userdata\Aether Plaza"
if exist "%DST%\savegame.json" (
  echo A save already exists: %DST%\savegame.json  -- not overwritten.
  pause
  exit /b 0
)
if not exist "%DST%" mkdir "%DST%"
copy "%~dp0backup\savegame.json" "%DST%\savegame.json"
echo Save restored.
pause
