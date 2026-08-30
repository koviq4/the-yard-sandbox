extends RefCounted
class_name UndoStack

## A TRUE STACK OF INVERSES, NOT "DELETE THE LAST PROP".
##
## Every act the player commits pushes an entry that knows how to take ITSELF
## back, and Z pops exactly one of them. That is the whole design, and the two
## alternatives are both worse in ways a critic finds in thirty seconds:
##
##   * "delete the newest prop" cannot undo a weld at all, and after
##     spawn-spawn-weld it deletes a crate that the player's last action did not
##     create;
##   * "snapshot the whole world before each act, restore it on Z" reverses the
##     step perfectly and destroys everything else - undoing a weld would
##     teleport an unrelated crate that has been falling for two seconds back to
##     where it was, give every body new identities, and drop whatever the Grip
##     Beam was holding. The game never pauses, so a global restore is never
##     right for a local act.
##
## So each entry is local and each undo is surgical.
##
## =====================================================================
##  ONE Z, ONE ENTRY. ALWAYS.
## =====================================================================
## The interesting case is an entry whose target has ALREADY been destroyed -
## a weld a dynamite blast broke, a charge that has been fired, a prop that fell
## in the pond and was removed. Two things could happen and only one of them is
## honest:
##
##   * skip it and undo the step BEFORE it, so one press of Z reverses two
##     actions and the player has no idea which - this is exactly "undo skipped
##     a step", the failure the brief names;
##   * consume it, say "ALREADY GONE" in a toast, and leave the step before it
##     for the next press.
##
## It consumes it. `undo()` pops one entry and returns one result, every time,
## whatever it finds - so the number of presses it takes to get back to an empty
## yard is exactly the number of things you did, and nothing is ever silently
## reversed on your behalf.
##
## =====================================================================
##  THE FOUR ACTS
## =====================================================================
##   spawn    a prop came into the world      -> remove it and anything that
##                                              would be left dangling by that
##   link     a constraint or an entity tool  -> break the link; the entity
##            placed something                  tools' links free their own
##                                              entity on the way out
##   remove   something was destroyed         -> rebuild it from the snapshot
##            (the Remover, the C menu)         taken the instant before
##   restore  a cleanup or a load wiped the   -> put the captured world back
##            world
##
## ...and three more, added by the last-two-tools wave, all of which are the
## same machinery with a different target:
##
##   spawn_rag a ragdoll came into the world  -> free the rig; it is not in
##                                               group `prop`, so `spawn` cannot
##                                               resolve it
##   look     a colour / material / mass      -> put the prop's appearance,
##            change (the Colour tool, the C     weight and physics material
##            menu)                              back, INCLUDING the "no
##                                               override at all" state
##   group    several props made by ONE act   -> free all of them; the
##            (the Duplicator's paste)           Duplicator pastes eleven bodies
##                                               and it was one click
##
## Nothing else pushes. The Grip Beam moving a crate, a wheel turning, a prop
## falling - none of those are acts, they are physics, and an undo stack that
## tried to reverse them would be a rewind button rather than an undo.

## Entries above this are dropped from the BOTTOM. A session that does more than
## this many undoable things has a hundred metres of contraption in it; the cap
## exists so a save-scum loop cannot grow the stack without bound, not because
## anyone will reach it.
const MAX_DEPTH := 512

var _entries: Array = []
var _host: Node = null


func _init(host: Node) -> void:
	_host = host


# =====================================================================
#  pushing
# =====================================================================
## NAMED BY SESSION ID, NOT BY NODE. See SandboxProp.META_UID: undoing a
## removal REBUILDS the prop, and an entry holding the freed original would
## quietly do nothing for the rest of the session. The node reference is kept as
## well, purely as a fast path for the overwhelmingly common case where nothing
## has been destroyed in between.
func push_spawn(body: RigidBody3D, label: String) -> void:
	_push({"act": "spawn", "uid": SandboxProp.ensure_uid(body),
			"body": body, "label": label})


func push_link(link: ToolConstraint, label: String) -> void:
	if link == null:
		return
	_push({"act": "link", "uid": SandboxProp.ensure_uid(link),
			"link": link, "label": label})


## A RAGDOLL SPAWN. Its own act rather than a `spawn` entry, because `spawn`
## resolves its target in group `prop` and a ragdoll is deliberately not in that
## group (it is not a RigidBody3D; see the ragdoll wave's handoff in NOTES.md).
## Same session-id machinery, different group.
func push_ragdoll(rag: Node, label: String) -> void:
	if rag == null:
		return
	_push({"act": "spawn_rag", "uid": SandboxProp.ensure_uid(rag),
			"node": rag, "label": label})


## An appearance change — a colour, a material, a mass. `before` comes from
## `SandboxProp.capture_look()`, taken the instant BEFORE the change, and
## carries the prop's session id, so a crate that has since been removed and
## brought back is still the crate this entry repaints.
func push_look(before: Dictionary, label: String) -> void:
	if before.is_empty():
		return
	_push({"act": "look", "uid": int(before.get("uid", 0)),
			"before": before, "label": label})


## Several props and links created by ONE act — the Duplicator's paste. Named
## by session id, like everything else here, and undone as one press: a paste
## that took four presses of Z to reverse would be four acts as far as the
## player is concerned, and it was one.
func push_group(uids: Array, label: String) -> void:
	if uids.is_empty():
		return
	_push({"act": "group", "uids": uids.duplicate(), "label": label})


## `state` comes from SandboxState.capture_removal(), taken while the prop is
## still alive - which is why the Remover emits `attached("remove", ...)` before
## it frees anything.
func push_removal(state: Dictionary, label: String) -> void:
	_push({"act": "remove", "state": state, "label": label})


func push_restore(state: Dictionary, label: String) -> void:
	_push({"act": "restore", "state": state, "label": label})


func _push(e: Dictionary) -> void:
	_entries.append(e)
	while _entries.size() > MAX_DEPTH:
		_entries.pop_front()


# =====================================================================
#  reading
# =====================================================================
func depth() -> int:
	return _entries.size()


func is_empty() -> bool:
	return _entries.is_empty()


## The labels on the stack, oldest first. Scenarios assert on this rather than
## on what they think they did.
func labels() -> Array:
	var out: Array = []
	for e in _entries:
		out.append(String(e.get("label", e.get("act", "?"))))
	return out


func top_label() -> String:
	if _entries.is_empty():
		return ""
	return String(_entries[_entries.size() - 1].get("label", "?"))


func clear() -> void:
	_entries.clear()


# =====================================================================
#  undoing
# =====================================================================
## Pop ONE entry and reverse it. Returns
## {"ok": bool, "text": String, "act": String, "gone": bool}.
## `ok` is false only when there was nothing on the stack at all; an entry whose
## target has already been destroyed returns ok = true with gone = true, because
## the step WAS consumed. See the header.
func undo() -> Dictionary:
	if _entries.is_empty():
		return {"ok": false, "text": "nothing to undo", "act": "", "gone": false}
	var e: Dictionary = _entries.pop_back()
	var label := String(e.get("label", "?"))
	var act := String(e.get("act", ""))
	var gone := false
	match act:
		"spawn":
			gone = not _undo_spawn(e)
		"link":
			gone = not _undo_link(e)
		"spawn_rag":
			gone = not _undo_ragdoll(e)
		"look":
			gone = not _undo_look(e)
		"group":
			gone = not _undo_group(e)
		"remove", "restore":
			gone = not _undo_state(e)
	return {
		"ok": true, "act": act, "gone": gone,
		"text": ("%s (already gone)" % label) if gone else label,
	}


## Take a spawned prop back out, with everything that only existed because it
## did. A wheel bolted to this crate has no life of its own (see
## `SandboxState.dying_with`), so breaking the links first removes it cleanly
## rather than leaving a wheel lying on the plaza attached to nothing.
func _undo_spawn(e: Dictionary) -> bool:
	var rb := _resolve(e, "prop", "body") as RigidBody3D
	if rb == null or rb.is_queued_for_deletion():
		return false
	# The Grip Beam must not be left driving a freed body: it would restore the
	# wrong damping to nothing and keep pushing forces at an invalid RID.
	GripBeam.release_body(rb)
	for c in ToolConstraint.for_body(rb):
		var l := c as ToolConstraint
		if l != null and is_instance_valid(l):
			l.break_now()
	rb.queue_free()
	return true


## Take a spawned ragdoll back out. Eleven bodies and ten joints go with the
## node; nothing else in the world can be pointing at them, because no
## constraint in this game can name a `PhysicalBone3D`.
func _undo_ragdoll(e: Dictionary) -> bool:
	var n := _resolve(e, "ragdoll", "node")
	if n == null or n.is_queued_for_deletion():
		return false
	# A limb the Grip Beam is holding must be handed back first, or the beam
	# spends the rest of the session driving forces at a freed RID.
	if n.has_method("limbs"):
		for b in n.call("limbs"):
			GripBeam.release_body(b)
	n.queue_free()
	return true


## Repaint the prop the way it was. Resolved by session id, so this still works
## on a crate that has been removed and undone back into existence since.
func _undo_look(e: Dictionary) -> bool:
	var tree: SceneTree = _host.get_tree() if _host != null \
			and is_instance_valid(_host) and _host.is_inside_tree() else null
	var rb := SandboxProp.by_uid(tree, "prop", int(e.get("uid", 0))) as RigidBody3D
	if rb == null or rb.is_queued_for_deletion():
		return false
	SandboxProp.apply_look(rb, e.get("before", {}) as Dictionary)
	return true


## Take a whole pasted copy back out — every prop it made, with its constraints
## broken first so nothing is left dangling. Reports "already gone" only when
## NOTHING it named is still standing; a copy the player has since half
## dismantled is still a copy, and Z should take the rest of it.
func _undo_group(e: Dictionary) -> bool:
	var tree: SceneTree = _host.get_tree() if _host != null \
			and is_instance_valid(_host) and _host.is_inside_tree() else null
	var any := false
	for u in e.get("uids", []):
		var rb := SandboxProp.by_uid(tree, "prop", int(u)) as RigidBody3D
		if rb == null or rb.is_queued_for_deletion():
			continue
		any = true
		GripBeam.release_body(rb)
		for c in ToolConstraint.for_body(rb):
			var l := c as ToolConstraint
			if l != null and is_instance_valid(l):
				l.break_now()
		rb.queue_free()
	return any


func _undo_link(e: Dictionary) -> bool:
	var l := _resolve(e, ToolConstraint.GROUP, "link") as ToolConstraint
	if l == null or l.is_queued_for_deletion():
		return false
	l.break_now()
	return true


## Whatever now carries this entry's session id, or the original node if it is
## still alive and was never re-made. Null means the thing is genuinely gone -
## a charge that fired, a weld a blast tore off - and the caller reports
## "already gone" and consumes the step anyway.
func _resolve(e: Dictionary, group: String, key: String) -> Node:
	var direct: Variant = e.get(key)
	if direct != null and is_instance_valid(direct) \
			and SandboxProp.uid_of(direct) == int(e.get("uid", -1)):
		return direct as Node
	var tree: SceneTree = _host.get_tree() if _host != null \
			and is_instance_valid(_host) and _host.is_inside_tree() else null
	return SandboxProp.by_uid(tree, group, int(e.get("uid", 0)))


func _undo_state(e: Dictionary) -> bool:
	var state: Variant = e.get("state")
	if not (state is Dictionary) or (state as Dictionary).is_empty():
		return false
	if _host == null or not is_instance_valid(_host) or not _host.is_inside_tree():
		return false
	var made := SandboxState.restore(_host, state)
	# A captured world of nothing but ragdolls is still a world. Before this the
	# check was on `bodies` alone, which would have reported "already gone" on a
	# cleanup that took three ragdolls and no props — and then put them back
	# anyway, which is the confusing half.
	return not ((made["bodies"] as Array).is_empty()
			and (made.get("rags", []) as Array).is_empty())
