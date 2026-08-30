extends Control
class_name EntityInteract

## PRESS E ON THE THING YOU ARE LOOKING AT.
##
## One node for the whole scene, made on demand by `SandboxEntity.spawn()` the
## same way `ToolBindings.bus()` makes the binding bus — so nothing has to be
## added to `scenes/main.tscn`, which the spawn-menu wave owns.
##
## WHY E, AND WHY IT DOES NOT FIGHT THE GRIP BEAM. §8 lists "E rotate" as a beam
## hint, and it is: E rotates the prop you are HOLDING. When the beam is holding
## nothing, E is free, and "the key you press at the thing in front of you" is
## the one key every sandbox uses for this. So this handler stands down entirely
## whenever `GripBeam.held_body()` is not null; there is never a frame where
## both want it.
##
## IT ALSO DRAWS THE PROMPT, because an interactable you cannot discover is not
## an interactable. A small `[E] SIT` under the crosshair in §3's slate and beam
## blue, stroked with `StrokeFont` like every other piece of text in this game
## (there is no shipped font — see that file's header).
##
## An entity opts in by hanging a node named `logic` off itself with two
## methods: `prompt() -> String` and `use(player) -> void`. Nothing else.

const NODE_NAME := "EntityInteract"
const GROUP := "entity_interact"
const REACH := 3.2                             ## metres; an arm's length, not a beam

## THE WAYS OUT OF A SEAT, IN ONE PLACE. `_unhandled_input()` below tests
## against this list and `VehicleHud` names it in the cockpit panel, so the
## driver is told the keys the code actually accepts. A player who cannot find
## the way out of a chair has been trapped by the game, not seated by it — and a
## HUD carrying its own copy of the list is how one of the three quietly stops
## being true.
const EXIT_KEYS := [KEY_E, KEY_SPACE, KEY_ESCAPE]

const COL_PANEL := Color8(43, 46, 51, 230)     ## §3 HUD panel #2b2e33 @ 90%
const COL_TEXT := Color8(232, 234, 237)        ## §3 UI text
const COL_ACCENT := Color8(61, 184, 242)       ## §3 UI accent / Grip Beam
const TEXT_SIZE := 9.5 * UiScale.F
const PAD := 9.0 * UiScale.F
const DROP := 34.0 * UiScale.F                             ## px below the crosshair

var _player: Player
var _beam: GripBeam
var _prompt := ""
var _target: Node = null
var _allowed := true

## Whoever is currently sitting in something, so a second chair cannot take a
## player who is already seated and ESC always has something to release.
static var seated_in: Node = null


static func ensure(host: Node) -> EntityInteract:
	var tree := host.get_tree()
	if tree != null:
		for n in tree.get_nodes_in_group(GROUP):
			return n as EntityInteract
	var scene: Node = tree.current_scene if tree != null else host
	if scene == null:
		scene = host
	var found := scene.get_node_or_null(NODE_NAME)
	if found != null:
		return found as EntityInteract
	var me := EntityInteract.new()
	me.name = NODE_NAME
	scene.add_child(me)
	return me


func _ready() -> void:
	add_to_group(GROUP)
	# ...AND IT IS AN OVERLAY, WHICH IT SHOULD ALWAYS HAVE BEEN. Its own header
	# says it does "the same z_index dance every foreground overlay in this
	# project does", and `ToolManager.set_overlays_visible()` is the other half
	# of that dance — the switch every world-pixel audit throws before it
	# measures. It mattered little while the prompt was drawn off the top-left
	# corner; now that it is drawn under the crosshair, where it belongs, a
	# scenario aiming at a lamp to measure its brightness would otherwise be
	# measuring a panel over the middle of its own frame.
	add_to_group(ToolManager.OVERLAY_GROUP)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# Over the world, under nothing else that matters: the same z_index dance
	# every foreground overlay in this project does.
	z_index = 40
	_player = _find_player()
	if _player != null:
		_beam = _player.get_node_or_null("Head/Camera3D/ToolMount/GripBeam")


func _find_player() -> Player:
	var scene := get_tree().current_scene
	if scene == null:
		return null
	var p := scene.get_node_or_null("Player")
	return p as Player


# =====================================================================
#  what is in front of you
# =====================================================================
func _process(_delta: float) -> void:
	_fit()
	var was := _prompt
	_target = null
	_prompt = ""
	if seated_in != null and is_instance_valid(seated_in):
		_target = seated_in
		_prompt = _ask(seated_in)
	elif _available():
		var hit := _aim()
		var logic := SandboxEntity.logic(hit)
		if logic != null and logic.has_method("prompt"):
			_target = logic
			_prompt = _ask(logic)
	if _prompt != was:
		queue_redraw()


func _available() -> bool:
	if _player == null or not is_instance_valid(_player):
		_player = _find_player()
		if _player == null:
			return false
	# The beam owns E while it is holding something. See the header.
	if _beam != null and is_instance_valid(_beam) and _beam.held_body() != null:
		return false
	return true


func _ask(logic: Node) -> String:
	var text := String(logic.call("prompt"))
	return text.strip_edges()


## What the crosshair is on, within arm's reach. Cast from the PLAYER'S HEAD,
## never the camera — in third person the camera is 3 m behind and a ray from
## there starts behind your own head. `grip_beam.gd`'s header has the argument.
func _aim() -> RigidBody3D:
	var from: Vector3 = _player.aim_origin()
	var to: Vector3 = from + _player.aim_dir() * REACH
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [_player.get_rid()]
	var hit := get_viewport().world_3d.direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return null
	var body := SandboxTool.body_of_collider(hit.get("collider"))
	# AND THEN BACK TO THE INDIVIDUAL PART, because a weld is a MERGE: every
	# member's colliders are duplicated onto the group's root, so a ray at the
	# seat you bolted to your own cart comes back as the cart. `resolve_part()`
	# is the same call the Remover, the colour tool and the context menu make
	# for the same reason; without it, welding an interactable to anything makes
	# it stop being interactable, which is exactly backwards.
	var part := WeldLink.resolve_part(hit, body)
	var rb := part as RigidBody3D
	if rb == null:
		rb = body as RigidBody3D
	if rb == null:
		return null
	if rb.is_in_group(SandboxEntity.GROUP):
		return rb
	# An entity that came back from a save slot or an undo was rebuilt by
	# `ToolEntity.spawn()`, which knows nothing about behaviour nodes. Give it
	# its behaviour back the first time anybody looks at it. See
	# `SandboxEntity.adopt()`.
	if String(rb.get_meta("entity_id", "")).begins_with("ent_"):
		SandboxEntity.adopt(rb)
		return rb if rb.is_in_group(SandboxEntity.GROUP) else null
	# ...AND THE HANDFUL OF LIBRARY PROPS THAT CARRY BEHAVIOUR OF THEIR OWN.
	# `prop_seat_block_plastic` is the only one so far and it is the reason a
	# cart the player built out of ordinary parts can be a cart the player can
	# sit in. Adopted lazily, exactly like a restored entity: a prop nobody has
	# looked at costs nothing, and a prop that came back from a save slot or an
	# undo is repaired the first time anybody points at it.
	if SandboxEntity.PROP_LOGIC.has(String(rb.get_meta("prop_id", ""))):
		SandboxEntity.adopt(rb)
		return rb if SandboxEntity.logic(rb) != null else null
	return null


# =====================================================================
#  the key
# =====================================================================
func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if seated_in != null and is_instance_valid(seated_in):
		# Seated: E, SPACE or ESCAPE all get you out. A player who cannot find
		# the way out of a chair has been trapped by the game, not seated by it.
		if EXIT_KEYS.has(k.physical_keycode):
			seated_in.call("use", _player)
			get_viewport().set_input_as_handled()
		return
	if k.physical_keycode != KEY_E or not _available():
		return
	if _target != null and is_instance_valid(_target) and _target.has_method("use"):
		_target.call("use", _player)
		get_viewport().set_input_as_handled()
		queue_redraw()


## `ToolManager.set_overlays_visible()`'s half of the overlay contract.
func set_allowed(on: bool) -> void:
	_allowed = on
	visible = on
	queue_redraw()


## What the prompt says right now. Scenarios read this rather than trusting that
## the code which sets it ran.
func prompt_text() -> String:
	return _prompt


func target() -> Node:
	return _target


# =====================================================================
#  the prompt
# =====================================================================
## WHERE THE PROMPT IS DRAWN, in screen pixels. A scenario reads this rather
## than trusting that the layout ran; see `_fit()` for why it needed to.
func prompt_rect() -> Rect2:
	if _prompt == "":
		return Rect2()
	var label := "[E]  " + UiFont.sentence(_prompt)
	var w := UiFont.measure(label, TEXT_SIZE)
	return Rect2(Vector2(size.x * 0.5 - w * 0.5 - PAD,
			size.y * 0.5 + DROP - TEXT_SIZE - PAD * 0.6),
			Vector2(w + PAD * 2.0, TEXT_SIZE + PAD * 1.4))


## THIS CONTROL HAS NO LAYOUT PARENT, AND FOR EIGHT MONTHS IT HAD NO SIZE.
##
## `ensure()` parents the node to `tree.current_scene`, which in this game is a
## **Node3D**. `set_anchors_preset(PRESET_FULL_RECT)` resolves against a parent
## CONTROL's rect, and a Node3D has none — so `size` stayed (0, 0), every
## `size.x * 0.5` in `_draw()` was zero, and the prompt this class exists to
## draw was rendered hard against the TOP-LEFT CORNER with its first two glyphs
## off the left edge of the screen and the rest of it underneath the bindings
## panel. It was found by reading a cockpit frame: the pilot's "[E] Get out"
## was the string `T OUT` in the corner.
##
## Every other overlay in the project (`BindHud`, `ToolHud`, the crosshair) is
## built inside a `CanvasLayer` of its own, which is where the rect comes from.
## This one is not moved into one, because `ensure()`, the `interact` group and
## four scenarios all find it by name at the top of the scene; it is given the
## viewport's rect directly instead, which is the same answer.
func _fit() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var r := vp.get_visible_rect()
	if size != r.size:
		size = r.size
	if position != Vector2.ZERO:
		position = Vector2.ZERO


func _draw() -> void:
	if _prompt == "":
		return
	var label := "[E]  " + UiFont.sentence(_prompt)
	var w := UiFont.measure(label, TEXT_SIZE)
	var box := prompt_rect()
	draw_rect(box, COL_PANEL, true)
	draw_rect(Rect2(box.position, Vector2(2.0, box.size.y)), COL_ACCENT, true)
	UiFont.draw_text(self, label,
			Vector2(size.x * 0.5 - w * 0.5, size.y * 0.5 + DROP - 1.0),
			TEXT_SIZE, COL_TEXT)
