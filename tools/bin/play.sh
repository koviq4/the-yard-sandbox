#!/bin/zsh
# Play the game. Usage: tools/bin/play.sh
source "${0:A:h}/_env.sh"
need_godot "$0" || exit 1
exec "$GODOT" --path "$ROOT" "$@"
