#!/bin/zsh
# Aether Plaza launcher for macOS. Called by "에테르의 광장.app"; the project is the parent of this tools folder.
DIR="${0:A:h:h}"
for G in "$HOME/tools/godot/Godot.app" "/Applications/Godot.app" "$HOME/Applications/Godot.app"; do
  BIN="$G/Contents/MacOS/Godot"
  if [ -x "$BIN" ]; then
    # Fresh clone: import assets once so fonts and sprites load.
    [ -d "$DIR/.godot/imported" ] || "$BIN" --headless --path "$DIR" --import >/dev/null 2>&1
    exec "$BIN" --path "$DIR" >/dev/null 2>&1
  fi
done
osascript -e 'display dialog "Godot 4.7.2를 찾지 못했습니다.\n\nhttps://godotengine.org/download/archive/ 에서 Godot_v4.7.2-stable_macos.universal.zip을 받아 ~/tools/godot 에 압축을 풀어 주세요." buttons {"확인"} default button 1 with title "에테르의 광장"'
