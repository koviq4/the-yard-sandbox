extends Node

## Autoload `Sandbox` — THE SESSION: undo (Z), cleanup (X), the C context menu,
## save/load to named slots, and the toasts that say what just happened.
##
## =====================================================================
##  WHY IT IS AN AUTOLOAD AND NOT A NODE IN main.tscn
## =====================================================================
## Two reasons, and the first is the load-bearing one. **The undo stack has to
## be listening before the first prop is spawned.** A session created on demand
## by its first caller (the way `ToolBindings.bus()` and
## `ToolConstraint.root_for()` are) would miss every spawn that happened before
## somebody first pressed Z, which is all of them. Second: every scenario in
## this game runs `scenes/main.tscn`, so an autoload is present in every test
## and in the game without a scene edit — and `scripts/world/main.gd` belongs to
## the spawn-menu wave, which was being written in parallel with this one.
##
## =====================================================================
##  NOTHING HERE POLLS. IT LISTENS.
## =====================================================================
## The tools were given `fired` / `attached` signals by the Multi-Tool wave and
## `ToolManager` re-emits them as `constraint_made(kind, a, b)`; the prop
## registry now emits `spawned(body, id)` from the one spawn path. So the whole
## recording side of undo is two signal connections and no per-frame work:
##
##     Props.spawned            -> push a `spawn` entry
##     ToolManager.constraint_made -> push a `link` entry, or, for the Remover's
##                                 "remove", a snapshot of what is about to die
##
## A second, parallel tracking system (walking the prop group every frame and
## diffing it) would be slower, would get the ORDER of two things that happened
## in one frame wrong, and would have no way to tell a prop the player spawned
## from one a load restored. The signals already know.
##
## =====================================================================
##  THE KEYS
## =====================================================================
##     Z    undo one step
##     X    cleanup — twice, deliberately: see `cleanup_request()`
##     C    hold (or tap) for the context menu on the prop under the crosshair
##     F5   quick-save to the `quick` slot     F9   load it back
##
## Everything a key does is also a public method, because §8 puts a SAVES tab in
## the spawn menu and that wave should call `save_slot()` / `load_slot()` /
## `list_slots()` / `cleanup()` rather than synthesising key presses. NOTES.md
## carries the handoff.

const SAVE_DIR := "user://saves"
const SAVE_EXT := ".json"

## How long the second X has to arrive. Deliberately the same 2.5 s a toast
## lives for, so the toast that asks the question is on screen for exactly as
## long as the answer is accepted.
const CLEANUP_CONFIRM := 2.5

signal undone(text: String)
signal cleaned(count: int)
signal saved(slot: String, count: int)
signal loaded(slot: String, count: int)

var _undo: UndoStack
var _toasts: ToastHud
var _toast_layer: CanvasLayer
var _menu: ContextMenu
var _managers: Array = []
## Set while WE are the ones changing the world, so a restore does not record
## itself as a hundred new spawns. Undo, cleanup and load all clear it around
## the work they do.
var _recording := true
var _confirm_t := 0.0
var _allowed := true

static var _MENU_SCENE: PackedScene = preload("res://scenes/context_menu.tscn")


# =====================================================================
#  boot
# =====================================================================
func _ready() -> void:
	# The same overlay switch the tool HUD, the binding panel and the spawn menu
	# answer, so `GripBeam.set_viewmodels_visible(false)` still yields a frame
	# with nothing but world in it and the calibrated audits stay green.
	add_to_group("tool_overlay")
	_undo = UndoStack.new(self)

	_toast_layer = CanvasLayer.new()
	_toast_layer.name = "ToastLayer"
	_toast_layer.layer = 8
	add_child(_toast_layer)
	_toasts = ToastHud.new()
	_toasts.name = "ToastHud"
	_toast_layer.add_child(_toasts)

	_menu = _MENU_SCENE.instantiate() as ContextMenu
	_menu.name = "ContextMenu"
	_menu.host = self
	add_child(_menu)

	if not Props.spawned.is_connected(_on_prop_spawned):
		Props.spawned.connect(_on_prop_spawned)


## The tool managers appear when the player's scene readies, which is after
## this autoload's `_ready()` — Godot readies children before parents and
## autoloads before the main scene, a trap NOTES.md already records costing an
## hour once. So the hook is retried from `_process` until it takes, exactly the
## way `MultiTool._hook()` does.
func _process(delta: float) -> void:
	_confirm_t = maxf(_confirm_t - delta, 0.0)
	for n in get_tree().get_nodes_in_group(ToolManager.GROUP):
		if _managers.has(n):
			continue
		_managers.append(n)
		(n as ToolManager).constraint_made.connect(_on_constraint_made)
	if not _managers.is_empty():
		_managers = _managers.filter(func(m): return is_instance_valid(m))


# =====================================================================
#  recording
# =====================================================================
func _on_prop_spawned(body: RigidBody3D, id: String) -> void:
	if not _recording or body == null:
		return
	_undo.push_spawn(body, "spawn %s" % SandboxProp.pretty(id))


## Every tool that makes something persistent lands here — one handler for the
## eleven that exist and for the ones that do not yet.
func _on_constraint_made(kind: String, a: Node, b: Node) -> void:
	if not _recording:
		return
	if kind == "remove":
		record_removal(a as RigidBody3D)
		return
	var link := _find_link(kind, a, b)
	if link == null:
		# The tool said it made something and the graph does not have it. Worth
		# a line in the log rather than a silently missing undo step.
		push_warning("Sandbox: %s reported but no link found between %s and %s"
				% [kind, a, b])
		return
	_undo.push_link(link, kind)


## The constraint the tool just made, found in the graph by its two ends. The
## `attached` signal carries the bodies rather than the link (it was specified
## for the audio wave, which does not need the node), so this is the one place
## that maps one to the other. Newest wins: a second no-collide between the same
## pair is refused by the link itself, and a second rope is a real second rope.
func _find_link(kind: String, a: Node, b: Node) -> ToolConstraint:
	if a == null or not is_instance_valid(a) or not a.is_inside_tree():
		return null
	var found: ToolConstraint = null
	for c in ToolConstraint.for_body(a):
		var l := c as ToolConstraint
		if l == null or l.kind != kind:
			continue
		if b != null and l.body_a != b and l.body_b != b:
			continue
		found = l
	return found


## Capture what is about to be destroyed, so Z can put it back. Called by the
## Remover (through `constraint_made`) and by the context menu's REMOVE row.
func record_removal(prop: RigidBody3D) -> void:
	if not _recording or prop == null or not is_instance_valid(prop):
		return
	if not prop.is_inside_tree():
		return
	_undo.push_removal(SandboxState.capture_removal(prop),
			"remove %s" % SandboxProp.pretty(SandboxProp.prop_id(prop)))


## A RAGDOLL CAME INTO THE WORLD. Called by `Ragdoll.spawn()`, which is the one
## place a rig is made, so this covers the Q menu, a scenario and anything a
## later wave adds — exactly the way `Props.spawned` covers every prop.
##
## It is a CALL rather than a signal only because a `class_name` script with
## static factories has nowhere to hang one; `Ragdoll` already reaches this
## autoload by path for the cleanup hook, so no new coupling is introduced.
## Recording is off during a restore, so a loaded slot does not put a spawn
## entry on the stack for every ragdoll it rebuilds.
func record_ragdoll_spawn(rag: Node) -> void:
	if not _recording or rag == null or not is_instance_valid(rag):
		return
	# Lower case for the same reason `SandboxProp.pretty()` is: the toast that
	# draws this sentence-cases it, and "Undo spawn RAGDOLL" shouts one word of a
	# sentence.
	_undo.push_ragdoll(rag, "spawn ragdoll")


## RECORD AN APPEARANCE CHANGE BEFORE IT HAPPENS. The Colour tool and the C
## menu's colour/material/mass rows both call this immediately before they
## write, so one press of Z puts the prop back the way it looked, weighed and
## sounded — and the entry survives the prop being removed and undone back into
## existence in between, because it names it by session id like every other
## entry here.
##
## It is deliberately a call rather than a signal: the change has to be captured
## BEFORE it is made, and a signal can only tell you afterwards.
func record_look(prop: RigidBody3D, label: String = "") -> void:
	if not _recording or prop == null or not is_instance_valid(prop):
		return
	if not prop.is_inside_tree():
		return
	var text := label if label != "" \
			else "paint %s" % SandboxProp.pretty(SandboxProp.prop_id(prop))
	_undo.push_look(SandboxProp.capture_look(prop), text)


## PUT A WHOLE CAPTURED ASSEMBLY INTO THE WORLD AS ONE ACT. The Duplicator's
## paste goes through here rather than calling `SandboxState.restore()` itself,
## for one reason that is not obvious: **recording is left ON during a paste and
## every rebuilt prop would fire `Props.spawned`**, so a four-wheel cart pasted
## with eleven bodies in it would put eleven separate spawn entries on the stack
## and cost eleven presses of Z to take back. One paste is one act. So the
## restore runs with recording suppressed exactly the way a load does, and a
## single `group` entry naming everything it made goes on in its place.
##
## Returns {"bodies": [...], "links": [...]} straight from the serialiser.
func paste(data: Dictionary, label: String = "duplicate") -> Dictionary:
	var was := _recording
	_recording = false
	var r := SandboxState.restore(self, data)
	_recording = was
	var uids: Array = []
	for b in (r["bodies"] as Array):
		if b != null and is_instance_valid(b):
			uids.append(SandboxProp.ensure_uid(b))
	if not uids.is_empty():
		_undo.push_group(uids, "%s  %d parts" % [label, uids.size()])
	return r


## Remove a prop the way the Remover does, recording it first. The context
## menu's REMOVE row goes through here so that a prop deleted from the menu and
## a prop deleted with the tool are equally undoable, and collapse the same way.
func remove_prop(prop: RigidBody3D) -> void:
	if prop == null or not is_instance_valid(prop):
		return
	record_removal(prop)
	RemoveTool.collapse(get_tree().current_scene, prop)
	prop.queue_free()


# =====================================================================
#  undo
# =====================================================================
func undo_depth() -> int:
	return _undo.depth()


func undo_labels() -> Array:
	return _undo.labels()


## One press of Z: one entry, whatever it finds. See undo_stack.gd's header for
## why an entry whose target is already gone is CONSUMED rather than skipped.
func undo() -> Dictionary:
	var was := _recording
	_recording = false
	var r := _undo.undo()
	_recording = was
	if not bool(r["ok"]):
		toast("nothing to undo", true)
	else:
		toast("undo  %s" % String(r["text"]), bool(r["gone"]))
	undone.emit(String(r["text"]))
	return r


# =====================================================================
#  cleanup
# =====================================================================
## X once asks, X again does it. A single keystroke that deletes an afternoon's
## contraption with no confirmation is a keystroke somebody will hit by accident
## exactly once, and the alternative (a modifier chord) is a gesture nobody
## discovers. The confirm window is the length of its own toast.
## Run `body` with the undo recorder switched off.
##
## THE ONE THING THIS IS FOR: the Yard's own clutter (`YardClutter`), which is
## thirty-eight ordinary props the player did not put there. Z means "take back
## what I just did"; walking somebody backwards through the furniture of the
## world is not that. Everything they subsequently DO to a piece of it — move,
## weld, paint, remove — records normally, because those are their actions.
##
## It is the same `_recording` guard `undo()`, `cleanup()` and the loader
## already use around their own rebuilds; this is that idiom with a door on it
## rather than a fourth copy of it inside another file.
func without_recording(body: Callable) -> Variant:
	var was := _recording
	_recording = false
	var out: Variant = body.call()
	_recording = was
	return out


func cleanup_request() -> bool:
	if _confirm_t > 0.0:
		_confirm_t = 0.0
		cleanup()
		return true
	var n := _spawned_bodies().size() + get_tree().get_nodes_in_group("ragdoll").size()
	if n == 0:
		toast("nothing to clean up", true)
		return false
	_confirm_t = CLEANUP_CONFIRM
	toast("press x again to clear %d" % n, true)
	return false


## Clear everything the player put in the world — props, tool entities, every
## constraint, every binding — and nothing else. The Yard, the atmosphere and
## the player are untouched: none of them is in group `prop`, which is the whole
## reason that group is the definition of "spawned" in this game.
##
## THE UNDO STACK IS NOT MERELY EMPTIED. Every entry on it points at a world
## that no longer exists, so leaving them would be exactly the "undo skipped a
## step" failure one press later. But throwing them away and leaving nothing
## makes an accidental cleanup unrecoverable, which is worse. So the stack is
## cleared and ONE entry is pushed in its place: the whole captured world. After
## a cleanup the stack is exactly one deep, and Z puts the yard back.
func cleanup() -> int:
	var state := SandboxState.capture(get_tree())
	var bodies := _spawned_bodies()
	var n := bodies.size()
	# THE RESTORE ENTRY HAS TO BE PUSHED FOR A YARD THAT HELD ONLY RAGDOLLS TOO.
	# `n` stays the PROP count, because that is what the toast and the `cleaned`
	# signal have always reported and what the scenarios measure; the question
	# "was there anything here to put back" is a wider one.
	var rags := get_tree().get_nodes_in_group("ragdoll").size()
	var was := _recording
	_recording = false
	_wipe(bodies)
	_recording = was
	_undo.clear()
	if n + rags > 0:
		_undo.push_restore(state, "cleanup")
	_toasts.clear()
	# THE TOAST COUNTS THE RAGDOLLS TOO, even though `n` and the `cleaned` signal
	# stay the prop count they have always been. Watching two bodies vanish off
	# the plaza under the words "cleanup 0 removed" is the toast lying about what
	# it just did, and hard rule 6 is exactly the rule against invisible state.
	toast("cleanup  %d removed%s" % [n, _rag_suffix(rags)])
	cleaned.emit(n)
	return n


## " + 2 ragdolls", or "" for none. Ragdolls are counted separately everywhere
## in this file because they are not in group `prop` and every number the
## scenarios measure is a prop number.
static func _rag_suffix(n: int) -> String:
	if n <= 0:
		return ""
	return "  + %d ragdoll%s" % [n, "" if n == 1 else "s"]


func _spawned_bodies() -> Array:
	var out: Array = []
	for p in get_tree().get_nodes_in_group("prop"):
		var rb := p as RigidBody3D
		if rb != null and is_instance_valid(rb) and not rb.is_queued_for_deletion():
			out.append(rb)
	return out


## Constraints first, bodies second, and the beam let go before either. A prop
## freed while a joint still points at it leaves Godot pushing an error every
## physics frame, and a beam still driving a freed body restores its damping to
## nothing.
##
## **THE DETACH IS SYNCHRONOUS, and `queue_free()` alone is not enough.** A
## queued node stays in the tree - and therefore in group `prop` and group
## `constraint` - until the end of the frame, so a `load_slot()` that wiped and
## then rebuilt in one call had the old world and the new world in the tree at
## the same time: measured, 18 props after loading a 9-prop slot into a 9-prop
## yard, with the weld graph being rebuilt across both of them. Taking each node
## out of the tree first makes the wipe complete the instant it returns, which
## is what lets a load be one event instead of a frame of two overlapping
## worlds. It also fires `tree_exiting` immediately, which is what every
## constraint uses to tidy itself up.
func _wipe(bodies: Array) -> void:
	if _menu != null and _menu.is_open():
		_menu.close()
	for b in bodies:
		if is_instance_valid(b):
			GripBeam.release_body(b)
	for c in ToolConstraint.all(get_tree()):
		var l := c as ToolConstraint
		if l != null and is_instance_valid(l) and not l.is_queued_for_deletion():
			l.break_now()
	# Re-walked rather than reusing `bodies`: unwinding the links above frees
	# some entities and can free nothing at all, and either way the group is the
	# truth about what is still standing.
	for c in get_tree().get_nodes_in_group(ToolConstraint.GROUP):
		_detach(c)
	for b in get_tree().get_nodes_in_group("prop"):
		_detach(b)
	# THE RAGDOLLS, AND SYNCHRONOUSLY LIKE EVERYTHING ELSE HERE. `Ragdoll` has
	# always taken itself away on the `cleaned` signal, which is fine for a
	# cleanup and was never enough for a LOAD: `load_slot()` does not emit
	# `cleaned`, so loading a slot into a yard that had ragdolls in it left the
	# old ones standing beside the new. Detaching them here fixes the load and
	# makes the cleanup path stop depending on a signal for its correctness; the
	# listener stays, and finds itself already gone.
	for r in get_tree().get_nodes_in_group("ragdoll"):
		_detach(r)
	# THE WORLD ANCHORS LAST. Every anchor a constraint owned went with the
	# `break_now()` above; what is left is the other kind — one made by a
	# half-finished click that the player never completed. They are invisible
	# and shapeless, so nothing would ever show them piling up, which is exactly
	# why the wipe has to be the place that is sure.
	for a in WorldAnchor.all(get_tree()):
		_detach(a)


static func _detach(n: Node) -> void:
	if n == null or not is_instance_valid(n):
		return
	var p := n.get_parent()
	if p != null:
		p.remove_child(n)
	n.queue_free()


# =====================================================================
#  save / load
# =====================================================================
## A slot name as it lands on disk. Lower case, letters/digits/dash/underscore,
## everything else collapsed — so "My Cart!" and "my_cart" are the same slot and
## neither can walk out of `user://saves`.
static func slot_key(wanted: String) -> String:
	var src := wanted.strip_edges().to_lower()
	var out := ""
	for i in src.length():
		var c := src[i]
		out += c if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") \
				or c == "-" or c == "_" else "_"
	while out.contains("__"):
		out = out.replace("__", "_")
	out = out.trim_prefix("_").trim_suffix("_")
	return out if out != "" else "slot"


func slot_path(wanted: String) -> String:
	return "%s/%s%s" % [SAVE_DIR, slot_key(wanted), SAVE_EXT]


## Every slot on disk, sorted.
func list_slots() -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open(SAVE_DIR)
	if d == null:
		return out
	for f in d.get_files():
		if f.ends_with(SAVE_EXT):
			out.append(f.substr(0, f.length() - SAVE_EXT.length()))
	out.sort()
	return out


## Write the whole world to a named slot. Versioned from the first line so a
## later wave can extend the format: a reader that finds a version it does not
## know refuses the file rather than restoring half of it.
func save_slot(wanted: String) -> bool:
	var data := SandboxState.capture(get_tree())
	data["slot"] = slot_key(wanted)
	data["saved_at"] = Time.get_datetime_string_from_system(false, true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVE_DIR))
	var f := FileAccess.open(slot_path(wanted), FileAccess.WRITE)
	if f == null:
		toast("save failed  %s" % wanted, true)
		return false
	f.store_string(JSON.stringify(data, "  "))
	f.close()
	var n: int = (data["props"] as Array).size()
	toast("saved  %s  %d props" % [slot_key(wanted), n])
	saved.emit(slot_key(wanted), n)
	return true


func slot_exists(wanted: String) -> bool:
	return FileAccess.file_exists(slot_path(wanted))


## Replace the world with a saved one. Like `cleanup()`, the world that was here
## is captured first and left on the stack as a single entry, so loading the
## wrong slot costs one press of Z rather than an afternoon.
func load_slot(wanted: String) -> bool:
	if not slot_exists(wanted):
		toast("no slot  %s" % slot_key(wanted), true)
		return false
	var text := FileAccess.get_file_as_string(slot_path(wanted))
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		toast("slot %s is not readable" % slot_key(wanted), true)
		return false
	var data: Dictionary = parsed
	var v := int(data.get("version", 0))
	if v != SandboxState.VERSION:
		toast("slot %s is version %d" % [slot_key(wanted), v], true)
		push_error("Sandbox: slot '%s' is format version %d, this build reads %d"
				% [slot_key(wanted), v, SandboxState.VERSION])
		return false

	var before := SandboxState.capture(get_tree())
	var had := (before["props"] as Array).size()
	# Recording off by hand rather than through a lambda: GDScript captures a
	# local BY VALUE, so a closure that assigned the restored count would leave
	# the caller's copy at zero and the toast would say "0 props" every load.
	var was := _recording
	_recording = false
	_wipe(_spawned_bodies())
	var r := SandboxState.restore(self, data)
	_recording = was
	var made: int = (r["bodies"] as Array).size()
	var rags: int = (r.get("rags", []) as Array).size()
	_undo.clear()
	if had > 0 or not (before.get("rags", []) as Array).is_empty():
		_undo.push_restore(before, "load %s" % slot_key(wanted))
	toast("loaded  %s  %d props%s" % [slot_key(wanted), made, _rag_suffix(rags)])
	loaded.emit(slot_key(wanted), made)
	return true


# =====================================================================
#  toasts
# =====================================================================
func toast(text: String, warn: bool = false) -> void:
	if _toasts != null and is_instance_valid(_toasts):
		_toasts.push(text, warn)


func toasts() -> ToastHud:
	return _toasts


func context_menu() -> ContextMenu:
	return _menu


## `ToolManager.set_overlays_visible()` reaches us through the `tool_overlay`
## group. The context menu is its own member of that group and hides itself.
func set_allowed(on: bool) -> void:
	_allowed = on
	if _toast_layer != null:
		_toast_layer.visible = on


# =====================================================================
#  the keys
# =====================================================================
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("undo"):
		undo()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("cleanup"):
		cleanup_request()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("quicksave"):
		save_slot("quick")
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("quickload"):
		load_slot("quick")
		get_viewport().set_input_as_handled()
