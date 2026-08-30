#!/bin/zsh
# Drive the real running game with a scripted scenario.
#   tools/bin/scenario.sh <name> [--timeout=120] [--perf=10]
# Reimports first (new .glb / new class_name are invisible otherwise), takes the
# global Godot lock so parallel agents never run two instances, and hard-kills a
# wedged Godot so a bad build can't eat the machine.
source "${0:A:h}/_env.sh"
need_godot "$0" || exit 1
source "$ROOT/tools/bin/_lock.sh"
NAME="$1"; shift
WALL="${WALL:-300}"

godot_lock_acquire "scenario:$NAME" || exit 9
trap 'godot_lock_release' EXIT INT TERM

if [[ "$SKIP_IMPORT" != "1" ]]; then
  "$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1
fi

rm -f "$ROOT/progress/results/$NAME.json"
"$GODOT" --path "$ROOT" --resolution "${SHOT_RES:-1280x720}" -- --scenario="$NAME" "$@" &
PID=$!
( sleep "$WALL"; kill -0 $PID 2>/dev/null && { echo "[WALL] hard-killing wedged Godot after ${WALL}s"; kill -9 $PID 2>/dev/null; } ) &
WD=$!
wait $PID; CODE=$?
kill $WD 2>/dev/null
echo "--- results ($NAME) exit=$CODE ---"
cat "$ROOT/progress/results/$NAME.json" 2>/dev/null || echo "(no results file written)"
exit $CODE
