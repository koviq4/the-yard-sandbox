#!/bin/zsh
# Run the Godot project. Usage: tools/bin/godot.sh [godot args...]
source "${0:A:h}/_env.sh"
need_godot "$0" || exit 1
exec "$GODOT" --path "$ROOT" "$@"
