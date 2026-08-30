#!/bin/zsh
# Reimport assets after any Blender export or new class_name script.
source "${0:A:h}/_env.sh"
need_godot "$0" || exit 1
source "$ROOT/tools/bin/_lock.sh"
godot_lock_acquire "import" || exit 9
trap 'godot_lock_release' EXIT INT TERM
"$GODOT" --headless --path "$ROOT" --import
