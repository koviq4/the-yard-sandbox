#!/bin/zsh
# Serialise Godot across parallel agents. This laptop cannot run two Godot
# instances without starving both (a passing scenario will wedge). Usage:
#   source tools/bin/_lock.sh; godot_lock_acquire "<label>"; ... ; godot_lock_release
LOCKDIR="/tmp/gmod-godot.lock"

godot_lock_acquire() {
  local label="${1:-godot}" waited=0 maxwait="${LOCK_MAXWAIT:-2400}"
  while ! mkdir "$LOCKDIR" 2>/dev/null; do
    # steal a lock whose owner is gone
    if [[ -f "$LOCKDIR/pid" ]]; then
      local owner=$(cat "$LOCKDIR/pid" 2>/dev/null)
      if [[ -n "$owner" ]] && ! kill -0 "$owner" 2>/dev/null; then
        echo "[LOCK] stale lock from dead pid $owner - reclaiming"
        rm -rf "$LOCKDIR"; continue
      fi
    fi
    if (( waited == 0 )); then
      echo "[LOCK] waiting for Godot lock held by: $(cat $LOCKDIR/label 2>/dev/null)"
    fi
    sleep 5; waited=$((waited+5))
    if (( waited > maxwait )); then
      echo "[LOCK] gave up after ${waited}s"; return 1
    fi
  done
  echo $$ > "$LOCKDIR/pid"; echo "$label" > "$LOCKDIR/label"
  (( waited > 0 )) && echo "[LOCK] acquired after ${waited}s"
  return 0
}

# Only release a lock we actually own. An unconditional rm -rf let a finishing
# run delete whichever agent held the lock at the time, which stalled four runs.
godot_lock_release() {
  [[ -f "$LOCKDIR/pid" ]] || return 0
  local owner
  owner=$(cat "$LOCKDIR/pid" 2>/dev/null)
  if [[ "$owner" == "$$" ]]; then
    rm -rf "$LOCKDIR"
  else
    echo "[LOCK] not releasing - held by pid $owner, not me ($$)"
  fi
}
