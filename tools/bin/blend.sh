#!/bin/zsh
# Run a Blender python script headlessly. Usage: tools/bin/blend.sh tools/blender/foo.py [args...]
source "${0:A:h}/_env.sh"
need_blender "$0" || exit 1
SCRIPT="$1"; shift
"$BLENDER" --background --factory-startup --python "$ROOT/$SCRIPT" -- --root "$ROOT" "$@" 2>&1 | grep -vE "^(Blender quit|Read prefs)"
