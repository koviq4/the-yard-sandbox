extends Node3D
class_name ContextMenu

## THE CONTEXT MENU (hold C) — §8's "cursor freed, small floating panel for the
## prop under the crosshair — colour swatches, material dropdown, mass readout,
## remove".
##
##      +--------------------------------+
##      | CRATE WOOD                74.8 |
##      |--------------------------------|
##      | FREEZE                         |
##      | MASS        74.8 KG      -   + |
##      | MATERIAL    WOOD         -   + |
##      | COLOUR      [][][][][][]       |
##      |--------------------------------|
##      | REMOVE                         |
##      +--------------------------------+
##
## =====================================================================
##  THE FOUR DECISIONS
## =====================================================================
##
## **1. THE TARGET IS LATCHED WHEN THE MENU OPENS.** The moment the cursor is
## freed the crosshair stops meaning anything - you are moving the mouse to
## reach a button, not to aim - so a menu that kept reading the crosshair would
## re-target itself to whatever is behind the panel on the way to the REMOVE
## row, and then delete it. The prop is taken once, on open, and held (with a
## §3 ghost outline on it in the world, so there is never a question about which
## crate you are editing) until the menu closes.
##
## **2. THE GAME NEVER PAUSES.** `get_tree().paused` is not touched here, the
## same commitment the spawn menu made. Physics, thrusters, wheels and the
## dynamite fuse all keep running behind the panel; freeze a falling crate from
## this menu and it stops in the air while you are looking at it.
##
## **3. THE MOUSE COMES BACK EXACTLY WHERE IT WENT.** Godot's transition out of
## MOUSE_MODE_CAPTURED and back delivers one large relative motion, which would
## kick the camera a couple of degrees every single time you tapped C. The yaw
## and pitch are saved on open and written back on close, which is the same
## trick `SpawnMenu.open()/close()` uses and for the same reason - two menus
## that snap the camera differently would be worse than either.
##
## **4. HOLD *OR* TAP, exactly like the spawn menu.** Hold C, click, release -
## the fast gesture. Or tap it and the panel sticks, so you can take your time
## and tap C (or Escape, or click anywhere outside) to dismiss it. Copying the
## spawn menu's rule rather than inventing a second one means the two menus in
## this game open the same way.
##
## Everything is drawn with `UiFont` — the generated geometric sans of §8 — on
## §3's slate. The row labels are sentence case and their values are set in the
## bold at the same size and colour, which is the hierarchy §8 asked for and
## which the old uppercase monoline had no way to express. The material row
## steps with `-` and `+` rather than `<` and `>` so the numeric row and the
## list row work the same way.

# =====================================================================
#  the palette — §3, and nothing else
# =====================================================================
const COL_PANEL := Color8(43, 46, 51, 230)     ## §3 HUD/UI panel #2b2e33 @ 90%
const COL_BORDER := Color8(63, 67, 74)
const COL_TEXT := Color8(232, 234, 237)        ## §3 UI text #e8eaed
const COL_DIM := Color8(232, 234, 237, 160)
const COL_FAINT := Color8(232, 234, 237, 70)
const COL_ACCENT := Color8(61, 184, 242)       ## §3 UI accent/selection #3db8f2
const COL_DANGER := Color8(201, 79, 61)        ## §3 plastic red, for REMOVE
const COL_ROW_HOT := Color8(61, 184, 242, 38)  ## the selection wash

# =====================================================================
#  type and layout — §8's sizes as StrokeFont cap heights (see spawn_menu.gd)
# =====================================================================
const SIZE_TITLE := UiScale.BODY
const SIZE_ROW := UiScale.SMALL

const PANEL_W := 268.0 * UiScale.F
const PAD := 13.0 * UiScale.F
const ROW_H := 26.0 * UiScale.F
const RULE_GAP := 9.0 * UiScale.F
const RADIUS := 6                              ## §8's rounded corners
const BTN_W := 24.0 * UiScale.F
const SWATCH := 17.0 * UiScale.F
const SWATCH_GAP := 5.0 * UiScale.F
const SCREEN_MARGIN := 16.0
## Where the panel hangs relative to screen centre, i.e. relative to the
## crosshair: down and to the right, so the prop you are editing stays visible.
const OFFSET := Vector2(46.0, -34.0)

## Below this the panel is a tap rather than a hold; see decision 4.
const STICKY_HOLD := 0.35

signal opened()
signal closed()

## The Sandbox session that made us, held as a plain Node and called by name.
## NOT the `Sandbox` autoload identifier: this project has a written rule about
## keeping script references pointing one way (NOTES.md, "SCRIPT CYCLES"), and
## the session already reaches down to us.
var host: Node = null

var _layer: CanvasLayer
var _scrim: Control
var _panel: Control
var _highlight: MeshInstance3D

var _open := false
var _sticky := false
var _allowed := true
var _c_down := false
var _c_time := 0.0

var _target: RigidBody3D = null
## THE OTHER THING THE CROSSHAIR CAN BE ON. See `_build_face_items()`.
var _rag: Ragdoll = null
var _player: Player = null
var _manager: ToolManager = null
var _saved_yaw := 0.0
var _saved_pitch := 0.0

var _items: Array = []          ## [{id, rect, ...}] rebuilt every frame
var _hot := ""
var _last_action := ""          ## what the last click did; scenarios read it

static var _ghost_mat: Material = preload("res://assets/materials/mat_ghost.tres")


# =====================================================================
#  a drawn Control, the way every other surface in this game does it
# =====================================================================
class Region extends Control:
	var draw_fn: Callable
	var input_fn: Callable

	func _draw() -> void:
		if draw_fn.is_valid():
			draw_fn.call(self)

	func _gui_input(event: InputEvent) -> void:
		if input_fn.is_valid():
			input_fn.call(event)


func _ready() -> void:
	add_to_group("context_menu")
	# The same overlay switch every other thing this game draws into the frame
	# answers, so the scenarios that measure world pixels get a clean frame.
	add_to_group("tool_overlay")
	_layer = CanvasLayer.new()
	_layer.name = "ContextMenuLayer"
	_layer.layer = 9                       # under the crosshair's 10
	add_child(_layer)

	_scrim = Region.new()
	_scrim.name = "Scrim"
	(_scrim as Region).input_fn = _scrim_input
	_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	# STOP, not IGNORE: this is what keeps a click meant for the REMOVE row from
	# also reaching ToolManager._unhandled_input and firing the held tool into
	# the yard - and what stops Player._unhandled_input re-capturing the mouse
	# on the first click.
	_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_layer.add_child(_scrim)

	_panel = Region.new()
	_panel.name = "Panel"
	(_panel as Region).draw_fn = _draw_panel
	(_panel as Region).input_fn = _panel_input
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_scrim.add_child(_panel)

	_layer.visible = false


# =====================================================================
#  open / close
# =====================================================================
func is_open() -> bool:
	return _open


## The prop the panel is editing. Latched on open; see decision 1.
func target() -> RigidBody3D:
	return _target if _target != null and is_instance_valid(_target) else null


## What the last click in this panel did ("freeze", "remove", "mass_up", ...).
## Scenarios read this rather than inferring from side effects.
func last_action() -> String:
	return _last_action


## The rows and buttons the panel is showing, in order. A scenario asserts on
## THIS rather than on what it assumes the panel contains.
func item_ids() -> Array:
	var out: Array = []
	for it in _items:
		out.append(String(it["id"]))
	return out


## Where a row or button is ON THE SCREEN. The scrim is a full-rect Control at
## the origin, so the panel's own position is already in screen coordinates.
## Scenarios use this to click the real pixels of a real button instead of
## calling the handler, which would prove nothing about the hit testing.
func item_screen_rect(id: String) -> Rect2:
	for it in _items:
		if String(it["id"]) == id:
			var r: Rect2 = it["rect"]
			return Rect2(r.position + _panel.position, r.size)
	return Rect2()


func open() -> void:
	if _open or not _allowed:
		return
	_resolve()
	var prop := _aimed_prop()
	var rag := _aimed_rag() if prop == null else null
	if prop == null and rag == null:
		# Nothing under the crosshair: say so and do not open an empty panel.
		if host != null:
			host.call("toast", "nothing there", true)
		return
	_target = prop
	_rag = rag
	_open = true
	_last_action = ""
	if _player != null:
		_saved_yaw = _player.yaw
		_saved_pitch = _player.pitch
		_player.release_mouse()
		Input.warp_mouse(_scrim.get_viewport_rect().size * 0.5 + OFFSET * 0.5)
	_show_highlight(true)
	_layer.visible = true
	_build_items(_scrim.get_viewport_rect().size)
	_panel.queue_redraw()
	opened.emit()


func close() -> void:
	if not _open:
		return
	_open = false
	_sticky = false
	_layer.visible = false
	_show_highlight(false)
	_target = null
	_rag = null
	_hot = ""
	if _player != null:
		_player.capture_mouse()
		# See decision 3: put the aim back exactly, byte for byte.
		_player.set_look(_saved_yaw, _saved_pitch)
	closed.emit()


## ToolManager.set_overlays_visible() reaches this through the `tool_overlay`
## group, the same as the binding panel and the spawn menu.
func set_allowed(on: bool) -> void:
	_allowed = on
	if not on and _open:
		close()


func _resolve() -> void:
	if _player == null or not is_instance_valid(_player):
		var scene := get_tree().current_scene
		if scene != null:
			_player = scene.get_node_or_null("Player") as Player
	if _manager == null or not is_instance_valid(_manager):
		for n in get_tree().get_nodes_in_group("tool_manager"):
			_manager = n as ToolManager


## The INDIVIDUAL prop under the crosshair - resolved back through the weld
## graph, so pointing at one crate of a welded assembly edits that crate and not
## whichever member the solver happened to make root (WeldLink.resolve_part).
func _aimed_prop() -> RigidBody3D:
	if _manager == null or not is_instance_valid(_manager):
		return null
	var hit := _manager.aim()
	if hit.is_empty():
		return null
	var body := SandboxTool.body_of_collider(hit.get("collider"))
	if body == null:
		return null
	var part := WeldLink.resolve_part(hit, body)
	if part is RigidBody3D and (part as RigidBody3D).is_in_group("prop"):
		return part as RigidBody3D
	return null


## THE RAGDOLL UNDER THE CROSSHAIR, or null. A ragdoll is eleven
## `PhysicalBone3D`s in group `ragdoll_limb` hanging off a `Skeleton3D`, so the
## ray comes back naming a limb and `Ragdoll.of_limb()` walks up to the rig —
## the same call the Grip Beam's limb grab makes.
##
## Asked ONLY when there is no prop, so nothing about the prop path changes: a
## crate in front of a ragdoll is still a crate.
func _aimed_rag() -> Ragdoll:
	if _manager == null or not is_instance_valid(_manager):
		return null
	var hit := _manager.aim()
	if hit.is_empty():
		return null
	var col := hit.get("collider") as Node
	if col == null or not col.is_in_group(Ragdoll.LIMB_GROUP):
		return null
	return Ragdoll.of_limb(col)


## The ragdoll this panel is editing, or null. `target()` is the PROP and the
## two are never both set.
func face_target() -> Ragdoll:
	return _rag if _rag != null and is_instance_valid(_rag) else null


# =====================================================================
#  input
# =====================================================================
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("context_menu"):
		_c_down = true
		_c_time = 0.0
		if _open and _sticky:
			close()
		else:
			open()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_released("context_menu"):
		_c_down = false
		if _open:
			# A HOLD closes on release; a TAP sticks. Decision 4.
			if _c_time >= STICKY_HOLD:
				close()
			else:
				_sticky = true
		get_viewport().set_input_as_handled()
		return
	if _open and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _scrim_input(event: InputEvent) -> void:
	# A click that lands outside the panel dismisses it, which is what every
	# floating panel anywhere does.
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		close()


func _panel_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hot = _item_at((event as InputEventMouseMotion).position)
		_panel.queue_redraw()
		return
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var id := _item_at(mb.position)
	if id != "":
		_activate(id)
	# Swallow it either way: a click anywhere on the panel is a click on the
	# panel, not a dismissal and not a tool firing into the world behind it.
	_panel.accept_event()


## BACK TO FRONT, and it has to be. A row's rect spans the whole panel width and
## therefore CONTAINS the little + / - / < / > buttons and the colour swatches
## drawn inside it, and the rows are built first - so a forward scan answers
## "mass" for a click on the + button and every one of those controls silently
## does nothing. Walking the list in reverse means the most recently built (and
## therefore innermost) control wins, which is the same rule a UI toolkit's own
## hit testing uses.
func _item_at(p: Vector2) -> String:
	for i in range(_items.size() - 1, -1, -1):
		if ((_items[i] as Dictionary)["rect"] as Rect2).has_point(p):
			return String((_items[i] as Dictionary)["id"])
	return ""


func _activate(id: String) -> void:
	var t := target()
	if t == null:
		# The other kind of target. A face change is deliberately NOT on the
		# undo stack: the stack is prop-shaped (it names bodies by session id),
		# every one of these rows is its own undo (step it back), and "back to
		# deadpan" is one click away at the bottom of the panel.
		if face_target() != null and _activate_face(id):
			_last_action = id
			_panel.queue_redraw()
			return
		close()
		return
	_last_action = id
	# EVERY ROW THAT CHANGES HOW A PROP LOOKS, WEIGHS OR SOUNDS IS RECORDED
	# FIRST, so the menu's mass/material/colour rows are as undoable as the
	# Colour tool's clicks are. Same call, same entry, same one press of Z —
	# a game where painting a crate from a panel is permanent and painting it
	# with a tool is not would be two different games.
	if host != null and host.has_method("record_look") \
			and (id.begins_with("tint_") or id.begins_with("mass_")
					or id.begins_with("mat_")):
		host.call("record_look", t, "")
	match id:
		"freeze":
			SandboxProp.set_frozen(get_tree(), t, not SandboxProp.frozen(t))
		"mass_down":
			SandboxProp.nudge_mass(t, -1)
		"mass_up":
			SandboxProp.nudge_mass(t, 1)
		"mat_prev":
			SandboxProp.cycle_kind(t, -1)
		"mat_next":
			SandboxProp.cycle_kind(t, 1)
		"remove":
			if host != null:
				host.call("remove_prop", t)
			close()
			return
		_:
			if id.begins_with("tint_"):
				SandboxProp.set_tint(t, SandboxProp.SWATCHES[int(id.substr(5))])
	_panel.queue_redraw()


# =====================================================================
#  the tick
# =====================================================================
func _process(delta: float) -> void:
	if _c_down:
		_c_time += delta
	if not _open:
		return
	# The prop can die under the panel - a dynamite charge on a two-second fuse,
	# another player's Remover, an undo. Close rather than edit a freed body.
	# ...and a ragdoll can be cleaned up under it just as easily.
	if target() == null and face_target() == null:
		close()
		return
	_update_highlight()
	# Laid out here rather than inside _draw(): the panel's own size is one of
	# the things being computed, and writing a Control's size from its draw pass
	# is how you get a redraw that never settles.
	_build_items(_scrim.get_viewport_rect().size)
	_panel.queue_redraw()


# =====================================================================
#  the world-side highlight (§2 hard rule 6, §3 ghost #4a90d9 @ 50%)
# =====================================================================
func _show_highlight(on: bool) -> void:
	if not on:
		if _highlight != null and is_instance_valid(_highlight):
			_highlight.queue_free()
		_highlight = null
		return
	var mi := _highlight_source()
	if mi == null or mi.mesh == null:
		return
	_highlight = MeshInstance3D.new()
	_highlight.name = "ContextHighlight"
	_highlight.mesh = mi.mesh
	_highlight.material_override = _ghost_mat
	_highlight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_highlight.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_highlight.top_level = true
	var scene := get_tree().current_scene
	if scene == null:
		return
	scene.add_child(_highlight)
	_update_highlight()


func highlight_visible() -> bool:
	return _highlight != null and is_instance_valid(_highlight) and _highlight.visible


## WHAT GETS THE §3 GHOST OUTLINE. For a prop it is the prop's own mesh, as it
## always was. For a RAGDOLL it is the HEAD limb's state shell — the proxy mesh
## every limb already carries for hard rule 6 — and not the skinned body mesh,
## which would draw a bind-pose mannequin standing to attention next to the
## heap you are actually editing. The head is the right limb to outline anyway:
## it is the part this panel changes.
func _highlight_source() -> MeshInstance3D:
	var t := target()
	if t != null:
		return SandboxTool.mesh_of(t)
	var rag := face_target()
	if rag == null:
		return null
	var head := rag.limb("head")
	return SandboxTool.mesh_of(head) if head != null else null


func _update_highlight() -> void:
	if _highlight == null or not is_instance_valid(_highlight):
		return
	var mi := _highlight_source()
	if mi == null:
		return
	_highlight.global_transform = mi.global_transform.scaled_local(Vector3.ONE * 1.04)


# =====================================================================
#  the panel
# =====================================================================
## Row list, top to bottom. Rebuilt every frame because every value on it is
## live - freezing the prop has to change the word on the button in the same
## frame the click landed.
func _build_items(vp: Vector2) -> void:
	_items.clear()
	var t := target()
	if t == null:
		if face_target() != null:
			_build_face_items(vp)
		return
	var rows := 4 if SandboxProp.can_repaint(t) else 3
	var h := PAD * 2.0 + SIZE_TITLE + RULE_GAP * 2.0 + ROW_H * float(rows) \
			+ RULE_GAP + ROW_H
	var pos := vp * 0.5 + OFFSET
	pos.x = clampf(pos.x, SCREEN_MARGIN, vp.x - PANEL_W - SCREEN_MARGIN)
	pos.y = clampf(pos.y, SCREEN_MARGIN, vp.y - h - SCREEN_MARGIN)
	_panel.position = pos
	_panel.size = Vector2(PANEL_W, h)

	var y := PAD + SIZE_TITLE + RULE_GAP
	_items.append({"id": "freeze", "rect": _row_rect(y),
			"label": "unfreeze" if SandboxProp.frozen(t) else "freeze",
			"value": "frozen" if SandboxProp.frozen(t) else "live",
			"kind": "toggle"})
	y += ROW_H
	_items.append({"id": "mass", "rect": _row_rect(y), "label": "mass",
			"value": "%.1f kg" % SandboxProp.mass_of(t), "kind": "pair",
			"minus": "mass_down", "plus": "mass_up"})
	_pair_buttons(y, "mass_down", "mass_up")
	y += ROW_H
	_items.append({"id": "material", "rect": _row_rect(y), "label": "material",
			"value": SandboxProp.kind_of(t), "kind": "pair",
			"minus": "mat_prev", "plus": "mat_next"})
	_pair_buttons(y, "mat_prev", "mat_next")
	y += ROW_H
	if SandboxProp.can_repaint(t):
		_items.append({"id": "colour", "rect": _row_rect(y), "label": "colour",
				"value": "", "kind": "swatches"})
		var sx := PANEL_W - PAD - SWATCH * float(SandboxProp.SWATCHES.size()) \
				- SWATCH_GAP * float(SandboxProp.SWATCHES.size() - 1)
		for i in SandboxProp.SWATCHES.size():
			_items.append({"id": "tint_%d" % i, "kind": "swatch", "index": i,
					"rect": Rect2(sx + float(i) * (SWATCH + SWATCH_GAP),
							y + (ROW_H - SWATCH) * 0.5, SWATCH, SWATCH)})
		y += ROW_H
	y += RULE_GAP
	_items.append({"id": "remove", "rect": _row_rect(y), "label": "remove",
			"value": "", "kind": "danger"})


# =====================================================================
#  THE FACEPOSER — §5's "friendly-neutral face", now with controls on it
# =====================================================================
## §8 gives the C menu to "the prop under the crosshair", and a ragdoll's face
## is exactly that kind of per-object tweak: point at anybody, hold C, and the
## same slate panel comes up with four rows on it instead of mass and material.
##
## WHY HERE AND NOT AS A SIXTEENTH TOOL. The gesture already exists and already
## means "edit the thing I am looking at"; a tool would need a slot on the belt,
## a viewmodel, a zap voice, a manual paragraph and a place in `tool_defaults` to
## do a job that is one panel. It also means the Faceposer works with a crate in
## your hands, which is when you actually want it.
##
## FOUR CHANNELS AND A LOOK, and the whole argument for that shape is in
## `ragdoll.gd`'s face section: the mesh carries seven morph targets, three of
## the channels are BIPOLAR pairs of them, and a player given seven sliders
## would need telling that two of them must never both be up.
##
## THE LOOK ROW IS FIRST because it is what most people want: five named faces
## that are all deliberately dry (§1 — the comedy comes from the physics), and
## stepping it writes the four channels underneath, which then read back what it
## did. Dial one of the four yourself and the look row says "custom", because it
## is describing the face rather than commanding it.
const FACE_STEP := 0.25


func _build_face_items(vp: Vector2) -> void:
	var rag := face_target()
	if rag == null:
		return
	var chans := Ragdoll.face_channels()
	var rows := 1 + chans.size()
	var h := PAD * 2.0 + SIZE_TITLE + RULE_GAP * 2.0 + ROW_H * float(rows) \
			+ RULE_GAP + ROW_H
	var pos := vp * 0.5 + OFFSET
	pos.x = clampf(pos.x, SCREEN_MARGIN, vp.x - PANEL_W - SCREEN_MARGIN)
	pos.y = clampf(pos.y, SCREEN_MARGIN, vp.y - h - SCREEN_MARGIN)
	_panel.position = pos
	_panel.size = Vector2(PANEL_W, h)

	var y := PAD + SIZE_TITLE + RULE_GAP
	var look := rag.current_look()
	_items.append({"id": "look", "rect": _row_rect(y), "label": "look",
			"value": look if look != "" else "custom", "kind": "pair",
			"minus": "look_prev", "plus": "look_next"})
	_pair_buttons(y, "look_prev", "look_next")
	y += ROW_H
	for c in chans:
		var ch: Dictionary = c
		var id := String(ch["id"])
		_items.append({"id": "face_%s" % id, "rect": _row_rect(y),
				"label": String(ch["name"]), "value": _face_word(rag, ch),
				"kind": "pair", "minus": "face_%s_down" % id,
				"plus": "face_%s_up" % id})
		_pair_buttons(y, "face_%s_down" % id, "face_%s_up" % id)
		y += ROW_H
	y += RULE_GAP
	_items.append({"id": "face_reset", "rect": _row_rect(y),
			"label": "back to deadpan", "value": "", "kind": "toggle"})


## What a channel reads as, in words and in a number. The words are the poles
## the Blender script's own channel table names, said the way a person would.
const FACE_WORDS := {
	"brow": ["lowered", "level", "raised"],
	"eyes": ["shut", "open", "wide"],
	"mouth": ["down", "flat", "up"],
	"jaw": ["shut", "shut", "open"],
}


func _face_word(rag: Ragdoll, ch: Dictionary) -> String:
	var v := rag.face_value(String(ch["id"]))
	var words: Array = FACE_WORDS.get(String(ch["id"]), ["low", "mid", "high"])
	var w := String(words[1])
	if v > 0.01:
		w = String(words[2])
	elif v < -0.01:
		w = String(words[0])
	if is_zero_approx(v):
		return w
	return "%s %+.2f" % [w, v]


## One click on a face row. Returns true if it was ours.
func _activate_face(id: String) -> bool:
	var rag := face_target()
	if rag == null or not id.begins_with("face_") and id != "look_prev" \
			and id != "look_next":
		return false
	if id == "look_prev" or id == "look_next":
		var order: Array = Ragdoll.LOOK_ORDER
		var now := rag.current_look()
		var at := order.find(now)
		if at < 0:
			# Coming off a face the player dialled in themselves, a step lands
			# on the first named look rather than on nothing.
			at = 0 if id == "look_next" else order.size() - 1
		else:
			at = wrapi(at + (1 if id == "look_next" else -1), 0, order.size())
		rag.set_look(String(order[at]))
		return true
	if id == "face_reset":
		rag.clear_face()
		return true
	for c in Ragdoll.face_channels():
		var ch: Dictionary = c
		var cid := String(ch["id"])
		if id == "face_%s_up" % cid:
			rag.set_face(cid, rag.face_value(cid) + FACE_STEP)
			return true
		if id == "face_%s_down" % cid:
			rag.set_face(cid, rag.face_value(cid) - FACE_STEP)
			return true
	return false


func _row_rect(y: float) -> Rect2:
	return Rect2(PAD * 0.5, y, PANEL_W - PAD, ROW_H)


func _pair_buttons(y: float, minus: String, plus: String) -> void:
	var r := Rect2(PANEL_W - PAD - BTN_W, y + 2.0, BTN_W, ROW_H - 4.0)
	_items.append({"id": plus, "kind": "btn", "glyph": "+", "rect": r})
	_items.append({"id": minus, "kind": "btn", "glyph": "-",
			"rect": Rect2(r.position.x - BTN_W - 4.0, r.position.y, BTN_W, r.size.y)})


func _draw_panel(ci: Control) -> void:
	var t := target()
	var rag := face_target()
	if (t == null and rag == null) or _items.is_empty():
		return

	var box := StyleBoxFlat.new()
	box.bg_color = COL_PANEL
	box.border_color = COL_BORDER
	box.set_border_width_all(1)
	box.corner_radius_top_left = RADIUS
	box.corner_radius_top_right = RADIUS
	box.corner_radius_bottom_left = RADIUS
	box.corner_radius_bottom_right = RADIUS
	ci.draw_style_box(box, Rect2(Vector2.ZERO, ci.size))

	# Title: the prop, in words, so there is no doubt what is being edited.
	# `pretty()` returns a lower-case fragment ("crate wood small") because every
	# other caller composes it into a phrase. This is the one place it stands on
	# its own as a heading, so it is sentence-cased here.
	var title := UiFont.sentence(SandboxProp.pretty(SandboxProp.prop_id(t))) \
			if t != null else _face_title(rag)
	UiFont.draw_text(ci, title,
			Vector2(PAD, PAD + SIZE_TITLE), SIZE_TITLE, COL_TEXT, UiFont.BOLD)
	var rule_y := PAD + SIZE_TITLE + RULE_GAP * 0.5
	ci.draw_line(Vector2(PAD, rule_y), Vector2(PANEL_W - PAD, rule_y), COL_BORDER, 1.0)

	for it in _items:
		match String(it.get("kind", "")):
			"toggle", "pair", "danger", "swatches":
				_draw_row(ci, it)
			"btn":
				_draw_btn(ci, it)
			"swatch":
				_draw_swatch(ci, it)


func _draw_row(ci: Control, it: Dictionary) -> void:
	var r: Rect2 = it["rect"]
	var id := String(it["id"])
	var danger := String(it.get("kind", "")) == "danger"
	var hot := _hot == id and (danger or String(it.get("kind", "")) == "toggle")
	if hot:
		ci.draw_rect(r, COL_DANGER if danger else COL_ROW_HOT, true)
	var label := UiFont.sentence(String(it.get("label", "")))
	var col: Color = COL_TEXT
	if danger:
		col = COL_TEXT if hot else COL_DANGER
	UiFont.draw_text(ci, label,
			Vector2(r.position.x + PAD * 0.5, r.position.y + (ROW_H + SIZE_ROW) * 0.5 - 1.0),
			SIZE_ROW, col)
	var value := UiFont.sentence(String(it.get("value", "")))
	if value != "":
		var w := UiFont.measure(value, SIZE_ROW, UiFont.BOLD)
		var vx: float = PANEL_W - PAD - w
		if String(it.get("kind", "")) == "pair":
			vx = PANEL_W - PAD - BTN_W * 2.0 - 4.0 - 10.0 - w
		UiFont.draw_text(ci, value,
				Vector2(vx, r.position.y + (ROW_H + SIZE_ROW) * 0.5 - 1.0),
				SIZE_ROW, COL_ACCENT, UiFont.BOLD)


func _draw_btn(ci: Control, it: Dictionary) -> void:
	var r: Rect2 = it["rect"]
	var hot := _hot == String(it["id"])
	var box := StyleBoxFlat.new()
	box.bg_color = COL_ROW_HOT if hot else Color8(34, 36, 41, 210)
	box.border_color = COL_ACCENT if hot else COL_BORDER
	box.set_border_width_all(1)
	box.corner_radius_top_left = 4
	box.corner_radius_top_right = 4
	box.corner_radius_bottom_left = 4
	box.corner_radius_bottom_right = 4
	ci.draw_style_box(box, r)
	var g := String(it.get("glyph", ""))
	UiFont.draw_text(ci, g,
			Vector2(r.position.x + (r.size.x - UiFont.measure(g, SIZE_ROW)) * 0.5,
					r.position.y + (r.size.y + SIZE_ROW) * 0.5 - 1.0),
			SIZE_ROW, COL_ACCENT if hot else COL_DIM)


func _draw_swatch(ci: Control, it: Dictionary) -> void:
	var r: Rect2 = it["rect"]
	var i := int(it["index"])
	var hex := String(SandboxProp.SWATCHES[i])
	var t := target()
	var chosen := t != null and SandboxProp.tint_of(t) == hex
	if hex == "":
		# "as built": a faint slate chip with a diagonal, so it is obviously not
		# a colour of its own.
		ci.draw_rect(r, Color8(34, 36, 41, 230), true)
		ci.draw_line(r.position + Vector2(3, r.size.y - 3),
				r.position + Vector2(r.size.x - 3, 3), COL_FAINT, 1.0)
	else:
		ci.draw_rect(r, Color(hex), true)
	var edge: Color = COL_ACCENT if (chosen or _hot == String(it["id"])) else COL_BORDER
	ci.draw_rect(r, edge, false, 2.0 if chosen else 1.0)


## WHOSE FACE THIS IS. A `Civilian` and a `Fighter` are `Ragdoll`s, so this
## panel opens on them too and the heading has to be able to tell a Red Crew
## brawler from a bystander — through `Faction.of()`, which answers for a plain
## ragdoll as well (everything with no faction reads as `civil`) and which is
## the one place in the game that knows what a side is called.
func _face_title(rag: Ragdoll) -> String:
	if rag == null:
		return "Face"
	var who := Ragdoll.outfit_name(rag.outfit)
	if rag.has_method("npc_capture"):
		who = Faction.display_name(Faction.of(rag))
	return "Face  -  %s" % UiFont.sentence(who) if who != "" else "Face"
