#!/bin/zsh
# Sourced by the other tools/bin scripts. Works out where the project is and
# where Godot / Blender live, on any machine.
#
# If yours are somewhere unusual, point at them directly:
#   GODOT_BIN=/path/to/Godot     tools/bin/play.sh
#   BLENDER_BIN=/path/to/Blender tools/bin/blend.sh tools/blender/props_core.py

ROOT="${0:A:h:h:h}"

# PATH first, then the places macOS and Linux actually put these.
_yard_find() {
  local name="$1"; shift
  local c
  c=$(command -v "$name" 2>/dev/null) && { print -r -- "$c"; return 0 }
  for c in "$@"; do
    [[ -x "$c" ]] && { print -r -- "$c"; return 0 }
  done
  return 1
}

GODOT="${GODOT_BIN:-$(_yard_find godot \
  /Applications/Godot.app/Contents/MacOS/Godot \
  "$HOME/Applications/Godot.app/Contents/MacOS/Godot" \
  "$HOME/Godot.app/Contents/MacOS/Godot" \
  "$HOME/Desktop/Godot.app/Contents/MacOS/Godot" \
  /opt/homebrew/bin/godot /usr/local/bin/godot /usr/bin/godot)}"

BLENDER="${BLENDER_BIN:-$(_yard_find blender \
  /Applications/Blender.app/Contents/MacOS/Blender \
  "$HOME/Applications/Blender.app/Contents/MacOS/Blender" \
  "$HOME/Desktop/Blender.app/Contents/MacOS/Blender" \
  /opt/homebrew/bin/blender /usr/local/bin/blender /usr/bin/blender)}"

# Fail with a sentence that says what to do, not "no such file or directory".
need_godot() {
  [[ -n "$GODOT" && -x "$GODOT" ]] && return 0
  print -u2 "Godot 4.7+ not found. Install it from https://godotengine.org/download"
  print -u2 "or point at your copy:  GODOT_BIN=/path/to/Godot $1"
  return 1
}

need_blender() {
  [[ -n "$BLENDER" && -x "$BLENDER" ]] && return 0
  print -u2 "Blender 5.2+ not found. It is only needed to REGENERATE assets;"
  print -u2 "the .glb files are committed, so the game runs without it."
  print -u2 "Install from https://blender.org/download, or:  BLENDER_BIN=/path/to/Blender $1"
  return 1
}
