extends Node3D
class_name Tutorial

## THE GUIDED TUTORIAL — teaching, rather than telling.
##
##   +----------------------------------------------------------------+
##   |  TUTORIAL   step 6 of 21                           [T] stop     |
##   |  Turn it, and square it up                                      |
##   |  Hold E and move the mouse: the prop turns instead of your head.|
##   |  Hold Shift+E and it lands on the nearest 45 degrees.           |
##   |  [========================------------------------------]       |
##   +----------------------------------------------------------------+
##
## =====================================================================
##  WHY THIS EXISTS WHEN THE MANUAL ALREADY DOES
## =====================================================================
##
## The player this wave was commissioned by said two things. The first was "put
## the controls somewhere so I know what to press", which is `controls_card.gd`.
## The second was "there should be a tutorial on how to use things ACTUALLY" —
## and that word is the whole brief. `HelpScreen` is four pages of correct,
## live-read, executed-by-the-suite prose, and reading it is still not the same
## as having done it once. Nobody learns that a 760 kg ramp trails the crosshair
## by reading a sentence about it.
##
## So this is a tutorial with three properties that a scripted cutscene does not
## have:
##
##   1. **IT IS THE REAL GAME.** No special mode, no rails, no fake props. Every
##      step is done with the shipped tools against the shipped physics, in the
##      yard, with the spawn menu you will use for the rest of your life. This
##      file spawns nothing, freezes nothing and moves nothing: it only WATCHES.
##      Grep it — there is not one call that changes world state.
##   2. **EVERY STEP DETECTS WHAT REALLY HAPPENED**, never a keypress. "Press E"
##      and "you rotated something" are different claims and only the second one
##      is worth checking. The rotate step wants 25 degrees of actual rotation on
##      the prop in your hands; the freeze step wants a prop that really went
##      rigid and really came back; the undo step wants the undo stack to have
##      shrunk AND the world to have visibly lost something. You cannot press
##      your way past any of them, and `tests/scenarios/tutorial.gd` proves it by
##      trying: it presses each step's key without doing the deed and asserts the
##      tutorial refuses to move.
##   3. **IT RECOVERS INSTEAD OF DEADLOCKING.** See "HOLDS" below.
##
## =====================================================================
##  DONE, AND HOLDS — the two questions, and why a tutorial needs both
## =====================================================================
##
## Every step answers two things about itself:
##
##   `done`   — has the player achieved it? Advances the tutorial.
##   `holds`  — is the DURABLE RESULT of it still standing? A step whose result
##              has been destroyed pulls the tutorial back to itself.
##
## They are not the same question and collapsing them is how tutorials deadlock.
## "Freeze the deck in mid-air" is DONE the moment it is frozen — but two steps
## later the walkthrough tells you to unfreeze it, so its `done` is false again
## and a one-question tutorial would march backwards for ever. What that step
## really established, and what the steps after it need, is that A DECK EXISTS;
## that is its `holds`.
##
## The other half is what makes it recover. Delete the chassis plate at step 19
## and `holds` fails on every step back through "bolt the wheels on", "weld the
## rails", "freeze it", "spawn it" — so the tutorial walks back to "spawn the
## Chassis Plate", re-arms that step (which re-reads the world, so its baseline
## is the world as it is NOW and not as it was ten minutes ago), and asks for it
## again. Blow up the cart, X X the whole yard, or walk into the pond and the
## tutorial finds the earliest thing that is missing and teaches it again. It is
## measured: the scenario removes the deck mid-cart and asserts the step index
## falls back to the spawn step and that the tutorial is still live.
##
## =====================================================================
##  THE CART IS THE MANUAL'S CART. THERE IS NO SECOND COPY.
## =====================================================================
##
## The last ten steps ARE `HelpScreen.STEPS`, read at draw time, word for word.
## That walkthrough has been executed end to end by `freeplay_manual.gd` since
## the second free-play wave — which is how four false statements in it were
## found — and it is checked against the live prop catalog on every run. Writing
## a second set of ten steps here would be writing a second thing to go wrong.
## `tests/scenarios/tutorial.gd` asserts the identity: the tutorial's cart text
## is `HelpScreen.STEPS`, element by element, or it fails.
##
## Everything the first eleven steps say is built from `KeyNames` off the live
## InputMap and off the constants the tools branch on (`SpawnMenu.KEY_OPEN`,
## `GripBeam.KEY_ROTATE/KEY_SNAP/KEY_UNFREEZE`, `ToolBindings.KEY_BASE`), for
## the reason the manual's header gives: a hardcoded key that drifts is worse
## than no key at all.
##
## =====================================================================
##  §8
## =====================================================================
##
## Slate `#2b2e33` at 90%, one grey border, 6 px corners, text `#e8eaed`, keys
## and the progress bar in the beam's `#3db8f2`, §8's 18/14/12 as cap heights,
## `UiFont` throughout. Top CENTRE: §8 spends all four corners (bindings top
## left, tool name bottom right, hints bottom left, toasts) and this is the one
## panel that must be read every few seconds without being aimed at.
##
## **THE GAME NEVER PAUSES AND THIS PANEL NEVER TAKES THE MOUSE.** There is no
## `get_tree().paused`, no `release_mouse()`, no `MOUSE_FILTER_STOP`: it is a
## HUD over a game you are playing at full speed, which is the only way a
## tutorial can be about doing rather than about watching.

const GROUP := "tutorial"

# =====================================================================
#  the palette — §3, and nothing else
# =====================================================================
const COL_PANEL := Color8(43, 46, 51, 230)      ## §3 HUD/UI panel #2b2e33 @ 90%
const COL_BORDER := Color8(63, 67, 74)
const COL_TEXT := Color8(232, 234, 237)         ## §3 UI text #e8eaed
const COL_DIM := Color8(232, 234, 237, 178)
const COL_FAINT := Color8(232, 234, 237, 105)
const COL_ACCENT := Color8(61, 184, 242)        ## §3 UI accent/selection #3db8f2
const COL_WELL := Color8(34, 36, 41, 210)
const COL_CHIP := Color8(61, 184, 242, 38)

# =====================================================================
#  type — §8's 18 / 14 / 12 as cap heights (see ui_font.gd)
# =====================================================================
const SIZE_TITLE := UiScale.TITLE
const SIZE_BODY := UiScale.BODY
const SIZE_SMALL := UiScale.SMALL

# =====================================================================
#  layout
# =====================================================================
const MARGIN := 18.0
const PAD := 16.0 * UiScale.F
const RADIUS := 6
const WIDTH := 660.0 * UiScale.F            ## a measure of ~72 characters at 14 px
const BAR_H := 4.0 * UiScale.F

## How long the "done" line stays up after a step is completed. Long enough to
## read four words, short enough that it is gone before the next step is.
const DONE_FLASH := 1.6
## How long a step may go without progress before its extra hint appears.
const NUDGE_AFTER := 14.0

# =====================================================================
#  the bars each step is measured against — every one of them a MEASUREMENT
#  of the thing, never a keypress
# =====================================================================
## Degrees of accumulated aim travel that counts as "you have looked around".
## A quarter turn plus a glance up; §6's sightline rule says the whole menu of
## places to play is one turn of the camera away, so this is that turn.
const LOOK_DEG := 120.0
## Metres walked. Four crate-widths — far enough that it cannot be the recoil of
## a mouse bump, short enough to be two seconds of holding W.
const WALK_M := 6.0
## Metres a carried prop must travel from where it was picked up.
const CARRY_M := 2.0
## Metres of wheel travel on the hold distance. `GripBeam.SCROLL_STEP` is 0.55 m
## per notch, so this is "you used it, twice" and cannot be one stray notch.
const CARRY_RANGE_M := 1.0
## Degrees the held prop must actually turn under E before the step counts it.
const ROTATE_DEG := 25.0
## Metres the finished cart must cover under its own wheels.
const DRIVE_M := 3.0
## ...and metres of it that must be TOWARDS the launch ramp on the last step.
##
## TWENTY, and it is not a taste number. The ramp's foot is at (38, 77) and the
## cart gets built on the plaza around the origin, so this is a quarter of the
## journey — far enough that it can only be a deliberate heading held for
## several seconds, and past anything the build itself can produce by accident:
## `contraption_cart` measures this machine at 16.85 m in four seconds flat out,
## so no single run of it can close twenty metres on anything.
const RAMP_CLOSE_M := 20.0
## How near the origin cross "stand on the plaza near the cross" means.
const PLAZA_NEAR_M := 20.0

signal started()
signal finished()
signal stopped()
signal step_changed(index: int, id: String)

var _layer: CanvasLayer
var _panel: Control

var _steps: Array = []
var _index := 0
var _running := false
var _allowed := true
var _t := 0.0
var _flash := 0.0
var _flash_title := ""

var _player: Player = null
var _manager: ToolManager = null
var _beam: GripBeam = null

# ---- the accumulators. Reset by a step's arm(), fed every frame ------------
var _look_deg := 0.0
var _walk_m := 0.0
var _last_yaw := 0.0
var _last_pitch := 0.0
var _last_pos := Vector3.ZERO
var _have_last := false

var _held_id := 0                  ## instance id of the prop in the beam
var _grab_pos := Vector3.ZERO
var _grab_dist := 0.0
var _grab_basis := Basis.IDENTITY
var _carry_m := 0.0
var _carry_range := 0.0
var _rot_deg := 0.0
var _snapped := false
var _grabbed := false

var _frozen_seen := {}             ## instance id -> true, while it is frozen
var _saw_freeze := false
var _saw_thaw := false

var _tools_seen := {}              ## tool name -> true

var _drive_from := Vector3.ZERO
var _have_drive := false
var _drive_m := 0.0
var _ramp_start := 0.0
var _ramp_best := 1e9


class Region extends Control:
	var draw_fn: Callable
	func _draw() -> void:
		if draw_fn.is_valid():
			draw_fn.call(self)


func _ready() -> void:
	add_to_group(GROUP)
	# The same overlay switch every other surface this game draws answers, so
	# the scenarios that measure world pixels get a frame with none of it in.
	add_to_group("tool_overlay")
	_layer = CanvasLayer.new()
	_layer.name = "TutorialLayer"
	# Above the tool HUD (9), below the crosshair (10).
	_layer.layer = 8
	add_child(_layer)
	_panel = Region.new()
	_panel.name = "Steps"
	(_panel as Region).draw_fn = _draw_panel
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	# IGNORE. This is a HUD over a game being played, not a panel: it must never
	# swallow the button-up that tells the beam to put a crate down.
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_panel)
	_layer.visible = false
	_steps = _build_steps()


# =====================================================================
#  running
# =====================================================================
func is_running() -> bool:
	return _running

func index() -> int:
	return _index

func step_count() -> int:
	return _steps.size()

func step_id() -> String:
	var s := _cur()
	return String(s.get("id", "")) if not s.is_empty() else ""

func step_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for s in _steps:
		out.append(String((s as Dictionary)["id"]))
	return out


## Start from the beginning. Replayable by construction: every latch, every
## accumulator and every baseline is re-derived here and again on each step's
## arm, so a second run reads the world as it is now rather than as it was.
func start() -> void:
	if not _allowed:
		return
	_resolve()
	_index = 0
	_t = 0.0
	_flash = 0.0
	_flash_title = ""
	_running = true
	_have_last = false
	_frozen_seen.clear()
	_layer.visible = true
	_arm()
	_panel.queue_redraw()
	started.emit()
	step_changed.emit(_index, step_id())


## Skip it. The panel says which key does this, in every frame it draws.
func stop() -> void:
	if not _running:
		return
	_running = false
	_layer.visible = false
	_panel.queue_redraw()
	stopped.emit()


func toggle() -> void:
	if _running:
		stop()
	else:
		start()


## ToolManager.set_overlays_visible() reaches this through `tool_overlay`.
func set_allowed(on: bool) -> void:
	_allowed = on
	if _layer != null:
		_layer.visible = on and _running


func panel_rect() -> Rect2:
	return _panel_rect


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("tutorial"):
		toggle()
		get_viewport().set_input_as_handled()


# =====================================================================
#  the loop
# =====================================================================
func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta)
		_panel.queue_redraw()
		if _flash <= 0.0 and not _running:
			_layer.visible = false
	if not _running:
		return
	_t += delta
	_observe(delta)

	# 1. HAS ANYTHING THIS TUTORIAL ALREADY TAUGHT BEEN DESTROYED? One step back
	#    per frame, which walks all the way to the earliest broken thing over the
	#    next few frames without ever looping inside one.
	if _index > 0:
		var prev: Dictionary = _steps[_index - 1]
		if not _call_bool(prev, "holds", true):
			_index -= 1
			_arm()
			_flash = 0.0
			_panel.queue_redraw()
			step_changed.emit(_index, step_id())
			return

	# 2. ...and has the current one been done?
	var cur := _cur()
	if cur.is_empty():
		return
	if _call_bool(cur, "done", false):
		_flash_title = String(cur["title"])
		_flash = DONE_FLASH
		_index += 1
		if _index >= _steps.size():
			# FINISHED. The layer stays up for as long as the "Done" line does —
			# a tutorial that vanishes on the frame you complete it has not told
			# you that you completed it.
			_running = false
			_flash_title = "you built a cart that drives"
			_flash = DONE_FLASH * 2.0
			finished.emit()
			_panel.queue_redraw()
			return
		_arm()
		_panel.queue_redraw()
		step_changed.emit(_index, step_id())
		return
	_panel.queue_redraw()


func _cur() -> Dictionary:
	if _index < 0 or _index >= _steps.size():
		return {}
	return _steps[_index]


## Re-derive everything the CURRENT step measures against, from the world as it
## is right now. Called on entry AND on re-entry, which is what makes the
## recovery in the header work: a step you have been sent back to compares
## against the wreckage, not against the world it first saw.
func _arm() -> void:
	_t = 0.0
	var s := _cur()
	if s.is_empty():
		return
	_look_deg = 0.0
	_walk_m = 0.0
	_have_last = false
	_carry_m = 0.0
	_carry_range = 0.0
	_rot_deg = 0.0
	_snapped = false
	_grabbed = false
	_held_id = 0
	_saw_freeze = false
	_saw_thaw = false
	_frozen_seen.clear()
	_tools_seen.clear()
	_drive_from = Vector3.ZERO
	_have_drive = false
	_drive_m = 0.0
	_ramp_best = 1e9
	s["base_props"] = _props().size()
	s["base_welds"] = _welds()
	s["base_undo"] = Sandbox.undo_depth()
	_ramp_start = _ramp_distance()
	if s.has("arm") and (s["arm"] as Callable).is_valid():
		(s["arm"] as Callable).call(s)


func _call_bool(s: Dictionary, key: String, dflt: bool) -> bool:
	if not s.has(key):
		return dflt
	var c: Callable = s[key]
	if not c.is_valid():
		return dflt
	return bool(c.call(s))


# =====================================================================
#  WATCHING — the only thing this file does to the game
# =====================================================================
func _observe(delta: float) -> void:
	_resolve()
	if _player != null and is_instance_valid(_player):
		if _have_last:
			_look_deg += rad_to_deg(absf(wrapf(_player.yaw - _last_yaw, -PI, PI))
					+ absf(_player.pitch - _last_pitch))
			var d := _player.global_position - _last_pos
			d.y = 0.0
			# A single frame's step longer than this is not walking — it is a
			# teleport, a load, or a respawn, and counting it would let the
			# player pass the "walk" step by being moved.
			if d.length() < 1.0:
				_walk_m += d.length()
		_last_yaw = _player.yaw
		_last_pitch = _player.pitch
		_last_pos = _player.global_position
		_have_last = true

	# --- the beam: what is in your hands, and what you have done to it ------
	if _beam != null and is_instance_valid(_beam):
		var held := _beam.held_body()
		if held != null and is_instance_valid(held):
			_grabbed = true
			if held.get_instance_id() != _held_id:
				_held_id = held.get_instance_id()
				_grab_pos = held.global_position
				_grab_dist = _beam.hold_distance()
				_grab_basis = held.global_basis.orthonormalized()
				_rot_deg = 0.0
			_carry_m = maxf(_carry_m, held.global_position.distance_to(_grab_pos))
			_carry_range = maxf(_carry_range,
					absf(_beam.hold_distance() - _grab_dist))
			var turned := rad_to_deg(_grab_basis.get_rotation_quaternion()
					.angle_to(held.global_basis.orthonormalized()
							.get_rotation_quaternion()))
			# THE SNAP IS THE PROP'S OWN LATCH, not a key. `GripBeam` stamps
			# `ALIGNED_META` when Shift+E or Ctrl+E rounds an orientation and
			# clears it the moment you steer freely with E again.
			#
			# AND THE FREE ROTATION IS ONLY COUNTED WHILE THAT LATCH IS OFF,
			# which is what closes the one hole in this step. Shift+E on its own
			# rotates a prop that is not already square — by up to 45 degrees on
			# a bad axis — so a player who held the modifier and never moved the
			# mouse could otherwise be credited with having turned it. Counting
			# only un-latched rotation makes the two halves genuinely two: you
			# turned it BY HAND, and then you squared it.
			if GripBeam.is_aligned(held):
				if _rot_deg >= ROTATE_DEG:
					_snapped = true
			else:
				_rot_deg = maxf(_rot_deg, turned)
		else:
			_held_id = 0

	# --- freezing, watched on the props rather than on the mouse ------------
	for p in _props():
		var body := p as RigidBody3D
		if body == null:
			continue
		var id := body.get_instance_id()
		var frozen := GripBeam.is_frozen(body)
		if frozen and not _frozen_seen.has(id):
			_frozen_seen[id] = true
			_saw_freeze = true
		elif not frozen and _frozen_seen.has(id):
			_frozen_seen.erase(id)
			_saw_thaw = true

	# --- which tools have actually been in your hands -----------------------
	if _manager != null and is_instance_valid(_manager):
		var n := _manager.active_name()
		if n != "":
			_tools_seen[n] = true

	# --- the cart, once there is one ---------------------------------------
	var deck := _deck()
	if deck != null:
		if not _have_drive:
			_drive_from = deck.global_position
			_have_drive = true
		var flat := deck.global_position - _drive_from
		flat.y = 0.0
		_drive_m = maxf(_drive_m, flat.length())
		_ramp_best = minf(_ramp_best, _ramp_distance())


func _resolve() -> void:
	if _player == null or not is_instance_valid(_player):
		var scene := get_tree().current_scene
		if scene != null:
			_player = scene.get_node_or_null("Player") as Player
	if _manager == null or not is_instance_valid(_manager):
		for n in get_tree().get_nodes_in_group("tool_manager"):
			_manager = n as ToolManager
	if (_beam == null or not is_instance_valid(_beam)) and _manager != null:
		for t in _manager.tools():
			if t is GripBeam:
				_beam = t as GripBeam


# =====================================================================
#  what the world says
# =====================================================================
func _props() -> Array:
	return get_tree().get_nodes_in_group("prop")


func _welds() -> int:
	return ToolConstraint.count_of_kind(get_tree(), "weld")


func _find_prop(id: String) -> RigidBody3D:
	for p in _props():
		if SandboxProp.prop_id(p) == id:
			return p as RigidBody3D
	return null


## The cart's chassis, which is the one prop the walkthrough names by function.
## The same id `contraption_cart.gd` and `freeplay_manual.gd` build with.
const DECK_ID := "prop_chassis_plate_metal"

func _deck() -> RigidBody3D:
	return _find_prop(DECK_ID)


## How many props are WELDED into one body with this one, itself included.
## Not `SandboxState.assembly_of()`: that follows wheels, ropes and thrusters as
## well, so it cannot tell a decked chassis with four wheels on it from a deck
## with two girders welded along its sides. See `_d_cart`'s step 4.
func _weld_group(body: RigidBody3D) -> int:
	if body == null or not is_instance_valid(body):
		return 0
	return maxi(1, WeldLink.group_of(body).size())


func _wheels_on(slot: int) -> int:
	var n := 0
	for c in ToolConstraint.all(get_tree()):
		var l := c as ToolConstraint
		if l != null and l.kind == "wheel" and int(l.get("slot")) == slot:
			n += 1
	return n


func _wheel_total() -> int:
	return ToolConstraint.count_of_kind(get_tree(), "wheel")


func _frozen_in_assembly(body: RigidBody3D) -> bool:
	for p in SandboxState.assembly_of(body):
		if GripBeam.is_frozen(p):
			return true
	return false


func _ramp_distance() -> float:
	var deck := _deck()
	if deck == null:
		return 1e9
	var scene := get_tree().current_scene
	var yard := scene.get_node_or_null("Yard") if scene != null else null
	if yard == null or not yard.has_method("launch_ramp_base"):
		return 1e9
	var at: Vector3 = (yard.call("launch_ramp_base") as Transform3D).origin
	return Vector2(deck.global_position.x - at.x,
			deck.global_position.z - at.z).length()


func _active_tool() -> SandboxTool:
	return _manager.active() if _manager != null and is_instance_valid(_manager) \
			else null


# =====================================================================
#  THE STEPS
# =====================================================================
func _step(id: String, title: String, text_fn: Callable, done_fn: Callable,
		holds_fn: Callable = Callable(), nudge: String = "") -> Dictionary:
	var d := {"id": id, "title": title, "text": text_fn, "done": done_fn,
			"nudge": nudge}
	if holds_fn.is_valid():
		d["holds"] = holds_fn
	return d


func _build_steps() -> Array:
	var out: Array = []
	# ---- the eleven that teach the hands -----------------------------------
	out.append(_step("look", "Look around", _t_look, _d_look))
	out.append(_step("move", "Walk", _t_move, _d_move))
	out.append(_step("spawn", "Spawn something", _t_spawn, _d_spawn, _h_prop_exists,
			"Tap %s and the panel stays open. Clicking a tile only ARMS it — the "
			% KeyNames.code_name(SpawnMenu.KEY_OPEN)
			+ "next left click is what puts it in the yard."))
	out.append(_step("grab", "Pick it up", _t_grab, _d_grab, _h_prop_exists,
			"Get closer. The beam reaches about %.0f metres." % GripBeam.MAX_REACH))
	out.append(_step("carry", "Carry it, and push it away", _t_carry, _d_carry,
			_h_prop_exists,
			"Keep the left button held down while you walk."))
	out.append(_step("rotate", "Turn it, and square it up", _t_rotate, _d_rotate,
			_h_prop_exists,
			"Hold %s FIRST, then move the mouse. The prop turns, not your head."
			% KeyNames.code_name(GripBeam.KEY_ROTATE)))
	out.append(_step("freeze", "Freeze it, then let it go", _t_freeze, _d_freeze,
			_h_prop_exists,
			"Point at the frozen prop before you press %s."
			% KeyNames.code_name(GripBeam.KEY_UNFREEZE)))
	out.append(_step("tools", "Change tool", _t_tools, _d_tools))
	out.append(_step("weld", "Weld two props together", _t_weld, _d_weld))
	out.append(_step("undo", "Take it back off", _t_undo, _d_undo))

	# ---- and the ten that are the manual's, verbatim ------------------------
	# `HelpScreen.STEPS` is read at DRAW time as well (see `_t_cart`), so this
	# loop only fixes how many there are and what each one is measured by.
	for i in HelpScreen.STEPS.size():
		var s := _step("cart%d" % (i + 1),
				"Your first cart — %d of %d" % [i + 1, HelpScreen.STEPS.size()],
				_t_cart, _d_cart, _h_cart)
		s["n"] = i + 1
		out.append(s)
	return out


# ---------------------------------------------------------------- the words --
func _t_look(_s: Dictionary) -> String:
	return ("Move the mouse and have a look at where you are. There is a white "
			+ "block, a launch ramp, dev walls to build against and a pond. "
			+ "Everything in this yard is a physics object.")


func _t_move(_s: Dictionary) -> String:
	return ("Walk with %s. %s sprints and %s jumps — though you step up anything "
			+ "knee-high on your own, so you will not need to jump much.") \
			% [KeyNames.chord_of(["move_forward", "move_left", "move_back",
					"move_right"]),
			KeyNames.first_key_for("sprint"), KeyNames.first_key_for("jump")]


func _t_spawn(_s: Dictionary) -> String:
	return ("Tap %s for the spawn menu, pick anything you like out of the grid, "
			+ "and click its tile. The panel gets out of the way and the thing "
			+ "follows your crosshair as a blue outline — click again to put it "
			+ "down where the outline is. Right-click puts it back.") \
			% KeyNames.code_name(SpawnMenu.KEY_OPEN)


func _t_grab(_s: Dictionary) -> String:
	return ("Right-click to put the outline away — that hands the left mouse "
			+ "button back to the tool in your hands. Now point at the thing you "
			+ "just spawned and HOLD the left mouse button: the beam latches onto "
			+ "it and it comes with you.")


func _t_carry(_s: Dictionary) -> String:
	var again := "" if _held_id != 0 else "  Pick it up again first."
	return ("Keep the left button held down and walk it %.0f metres away from "
			+ "where you found it, then roll the mouse wheel to push it further "
			+ "out and pull it back in.%s  (carried %.1f m of %.0f, wheel %.1f m "
			+ "of %.1f)") \
			% [CARRY_M, again, _carry_m, CARRY_M, _carry_range, CARRY_RANGE_M]


func _t_rotate(_s: Dictionary) -> String:
	return ("With it still in the beam, hold %s and move the mouse: the PROP "
			+ "turns instead of your head. Then hold %s+%s and it lands on the "
			+ "nearest 45 degrees, which is how you get something that sits "
			+ "flat. (turned %.0f of %.0f degrees%s)") \
			% [KeyNames.code_name(GripBeam.KEY_ROTATE),
			KeyNames.code_name(GripBeam.KEY_SNAP),
			KeyNames.code_name(GripBeam.KEY_ROTATE), _rot_deg, ROTATE_DEG,
			", squared" if _snapped else ""]


func _t_freeze(_s: Dictionary) -> String:
	return ("Right-click while you are carrying it: it freezes exactly where you "
			+ "were pointing, in mid-air, and wears a faint cyan sheen. Then "
			+ "point at it and press %s to let it go again. Everything you ever "
			+ "build starts with one frozen part.%s") \
			% [KeyNames.code_name(GripBeam.KEY_UNFREEZE),
			"  (frozen — now unfreeze it)" if _saw_freeze and not _saw_thaw else ""]


func _t_tools(_s: Dictionary) -> String:
	return ("The Grip Beam is only your hands. Cycle the belt with %s and %s — "
			+ "%s jumps straight back to the beam — and stop on three different "
			+ "tools. The name of the one you are holding is bottom right, and "
			+ "what its next click will do is bottom left. (seen %d of 3)") \
			% [KeyNames.first_key_for("tool_prev"),
			KeyNames.first_key_for("tool_next"),
			KeyNames.first_key_for("tool_swap"), _tools_seen.size()]


func _t_weld(_s: Dictionary) -> String:
	return ("Put two props on the ground near each other — spawn a second one if "
			+ "you need it — then cycle to Weld and click prop A, then prop B. "
			+ "The line bottom left tells you which of the two clicks it is "
			+ "waiting for. They are one rigid body afterwards.")


func _t_undo(_s: Dictionary) -> String:
	return ("Press %s. Undo takes back exactly one thing you made, newest first, "
			+ "and it knows about welds and ropes you cannot see. That weld you "
			+ "just made is the newest thing, so it comes off.") \
			% KeyNames.first_key_for("undo")


## THE MANUAL'S OWN WORDS, read live. See the header.
func _t_cart(s: Dictionary) -> String:
	var n := int(s.get("n", 1))
	if n < 1 or n > HelpScreen.STEPS.size():
		return ""
	return String(HelpScreen.STEPS[n - 1])


# ------------------------------------------------------------- the measures --
func _d_look(_s: Dictionary) -> bool:
	return _look_deg >= LOOK_DEG

func _d_move(_s: Dictionary) -> bool:
	return _walk_m >= WALK_M

func _d_spawn(s: Dictionary) -> bool:
	return _props().size() > int(s.get("base_props", 0))

func _d_grab(_s: Dictionary) -> bool:
	return _grabbed

func _d_carry(_s: Dictionary) -> bool:
	return _carry_m >= CARRY_M and _carry_range >= CARRY_RANGE_M

func _d_rotate(_s: Dictionary) -> bool:
	return _rot_deg >= ROTATE_DEG and _snapped

func _d_freeze(_s: Dictionary) -> bool:
	return _saw_freeze and _saw_thaw

func _d_tools(_s: Dictionary) -> bool:
	# Three DIFFERENT tools have been in your hands, and at least two of them
	# were not the beam you started with.
	if _tools_seen.size() < 3:
		return false
	var others := 0
	for n in _tools_seen:
		if String(n) != "Grip Beam":
			others += 1
	return others >= 2

func _d_weld(s: Dictionary) -> bool:
	return _welds() > int(s.get("base_welds", 0))


## AN UNDO THAT REALLY LANDED. Two things have to be true and pressing the key
## is neither of them: the stack has to have got shorter (a press with nothing
## on it toasts "nothing to undo" and the depth does not move), AND the world
## has to have visibly lost the thing that came off it.
func _d_undo(s: Dictionary) -> bool:
	var shorter := Sandbox.undo_depth() < int(s.get("base_undo", 0))
	var gone := _welds() < int(s.get("base_welds", 0)) \
			or _props().size() < int(s.get("base_props", 0))
	return shorter and gone


## The prop the middle of the tutorial is about is whatever the player spawned.
## If they delete it, or X X the yard, this fails and the tutorial walks back to
## "spawn something" — and re-arms it against the emptier world.
func _h_prop_exists(s: Dictionary) -> bool:
	return _props().size() >= maxi(1, int(s.get("base_props", 0)))


# =====================================================================
#  the cart, measured
# =====================================================================
## Every one of these is a state of the MACHINE, so the tutorial is checking
## that the manual's step really happened rather than that its keys were
## pressed. The numbers are the same ones `freeplay_manual.gd` asserts when it
## executes the same ten steps.
func _d_cart(s: Dictionary) -> bool:
	var n := int(s.get("n", 1))
	var deck := _deck()
	match n:
		1:
			# "Stand on the concrete plaza, near the painted origin cross."
			if _player == null or not is_instance_valid(_player):
				return false
			var p := _player.global_position
			return Vector2(p.x, p.z).length() <= PLAZA_NEAR_M \
					and p.y > Yard.PLAZA_Y - 0.5 and p.y < Yard.PLAZA_Y + 4.0
		2:
			return deck != null
		3:
			# "...right-click to FREEZE it in the air."
			return deck != null and GripBeam.is_frozen(deck) \
					and deck.global_position.y > Yard.PLAZA_Y + 0.30
		4:
			# Two rails WELDED on: the deck plus two girders is three members of
			# one weld group.
			#
			# THE WELD GROUP AND NOT `SandboxState.assembly_of()`, which was the
			# first thing this asked and was wrong in a way only playing found:
			# an assembly follows every constraint kind, so a deck with four
			# wheels bolted to it is already four members with no girder in
			# sight. Taking the left rail off a finished cart left the assembly
			# at four and this step reading "done". `WeldLink.group_of()` counts
			# what step 4 actually asks for.
			return _weld_group(deck) >= 3
		5:
			# The Wheel tool in your hands, on key 1, BEFORE anything is placed.
			var t := _active_tool()
			return t != null and t.tool_name() == "Wheel" \
					and int(t.get("slot")) == 1
		6:
			return _wheels_on(1) >= 2
		7:
			return _wheels_on(3) >= 2 and _wheel_total() >= 4
		8:
			# "Point at the chassis and press R" — nothing in it is frozen.
			return deck != null and _wheel_total() >= 4 \
					and not _frozen_in_assembly(deck)
		9:
			return deck != null and _drive_m >= DRIVE_M
		10:
			# "Aim it at the launch ramp." Driven a long way towards it, on a
			# heading you had to choose and hold. See RAMP_CLOSE_M.
			return deck != null and _ramp_best <= _ramp_start - RAMP_CLOSE_M
	return false


## WHAT EACH CART STEP LEAVES BEHIND — and it is CUMULATIVE, which is the part
## that took a rewrite to get right.
##
## Two things make this not simply "is my own `done` still true":
##
##   * A step's own act is sometimes deliberately undone later. Step 3 freezes
##     the deck and step 8 unfreezes it on purpose, so `done` for step 3 is
##     false for the rest of the session; what step 3 really established is that
##     THERE IS A DECK.
##   * The walk-back in `_process` looks at ONE step, the one before the current
##     one, and takes a single stride per frame. If step 9 answered only for
##     itself ("a tool choice, nothing durable — true"), deleting the chassis at
##     step 10 would stop the walk dead at step 9 and the tutorial would stand
##     there asking you to drive a cart that no longer exists.
##
## So each answer includes every answer before it. The predicate is monotone,
## the walk-back cascades all the way to the earliest broken thing, and the
## tutorial lands on the step that rebuilds it. Delete the deck at step 10 and
## it walks back to "click the Chassis Plate"; remove one rail and it stops at
## "weld a girder along each side", with the wheels it does still have intact.
func _h_cart(s: Dictionary) -> bool:
	var n := int(s.get("n", 1))
	if n <= 1:
		return true                            ## you know where the plaza is
	var deck := _deck()
	if deck == null:
		return false                           ## steps 2 and 3: there is a deck
	if n >= 4 and _weld_group(deck) < 3:
		return false                           ## step 4: the deck and two rails
	if n >= 6 and _wheels_on(1) < 2:
		return false                           ## step 6: the left pair, on key 1
	if n >= 7 and _wheels_on(3) < 2:
		return false                           ## step 7: the right pair, on key 3
	return true


# =====================================================================
#  drawing
# =====================================================================
var _panel_rect := Rect2()


## What the panel is saying right now, so a scenario reads the words rather than
## trying to OCR them off a frame.
func instruction() -> String:
	var s := _cur()
	if s.is_empty():
		return ""
	var c: Callable = s["text"]
	return String(c.call(s)) if c.is_valid() else ""


func title() -> String:
	var s := _cur()
	return String(s.get("title", "")) if not s.is_empty() else ""


func _draw_panel(ci: CanvasItem) -> void:
	var vp := ci.get_viewport_rect().size
	if not _running:
		if _flash > 0.0:
			_draw_flash(ci, vp)
		return
	var s := _cur()
	if s.is_empty():
		return

	var w: float = minf(WIDTH, vp.x - MARGIN * 2.0)
	var body := UiFont.wrap(instruction(), SIZE_BODY, w - PAD * 2.0)
	var nudge := String(s.get("nudge", ""))
	var nudge_lines := PackedStringArray()
	if nudge != "" and _t >= NUDGE_AFTER:
		nudge_lines = UiFont.wrap(nudge, SIZE_SMALL, w - PAD * 2.0)

	var h := PAD + SIZE_SMALL + 12.0 + SIZE_TITLE + 12.0 \
			+ float(body.size()) * UiFont.line_step(SIZE_BODY) + 10.0
	if not nudge_lines.is_empty():
		h += float(nudge_lines.size()) * UiFont.line_step(SIZE_SMALL) + 6.0
	h += BAR_H + PAD

	var x := roundf((vp.x - w) * 0.5)
	_panel_rect = Rect2(x, MARGIN, w, h)
	ci.draw_style_box(_box(COL_PANEL, RADIUS, COL_BORDER), _panel_rect)

	var y := MARGIN + PAD + SIZE_SMALL
	UiFont.draw_text(ci, "TUTORIAL", Vector2(x + PAD, y), SIZE_SMALL,
			COL_ACCENT, UiFont.BOLD)
	var count := "step %d of %d" % [_index + 1, _steps.size()]
	UiFont.draw_text(ci, count,
			Vector2(x + PAD + UiFont.measure("TUTORIAL", SIZE_SMALL,
					UiFont.BOLD) + 12.0, y), SIZE_SMALL, COL_FAINT)
	# It has to say how to get rid of it, in every frame it is up.
	var quit_key := KeyNames.first_key_for("tutorial")
	if quit_key != "":
		var q := "%s  stop" % quit_key
		UiFont.draw_text(ci, q,
				Vector2(x + w - PAD - UiFont.measure(q, SIZE_SMALL), y),
				SIZE_SMALL, COL_FAINT)

	y += 12.0 + SIZE_TITLE
	UiFont.draw_text(ci, title(), Vector2(x + PAD, y), SIZE_TITLE, COL_TEXT,
			UiFont.BOLD)
	y += 12.0
	for line in body:
		y += SIZE_BODY
		UiFont.draw_text(ci, line, Vector2(x + PAD, y), SIZE_BODY, COL_DIM)
		y += UiFont.line_step(SIZE_BODY) - SIZE_BODY
	if not nudge_lines.is_empty():
		y += 6.0
		for line in nudge_lines:
			y += SIZE_SMALL
			UiFont.draw_text(ci, line, Vector2(x + PAD, y), SIZE_SMALL, COL_FAINT)
			y += UiFont.line_step(SIZE_SMALL) - SIZE_SMALL

	# The progress bar: how much of this there is left, which is the one thing a
	# tutorial must never hide from you.
	y += 10.0
	var track := Rect2(x + PAD, y, w - PAD * 2.0, BAR_H)
	ci.draw_rect(track, COL_WELL, true)
	var f: float = float(_index) / float(maxi(1, _steps.size()))
	ci.draw_rect(Rect2(track.position, Vector2(track.size.x * f, BAR_H)),
			COL_ACCENT, true)

	if _flash > 0.0:
		_draw_flash(ci, vp)


## The step you just finished, said back to you. A tutorial that silently moves
## on has not told you that you did the thing — which is the only feedback that
## makes the next step feel earned.
func _draw_flash(ci: CanvasItem, vp: Vector2) -> void:
	var a: float = clampf(_flash / DONE_FLASH, 0.0, 1.0)
	var text := "Done — %s" % _flash_title
	var tw := UiFont.measure(text, SIZE_BODY, UiFont.BOLD)
	var w := tw + PAD * 2.0
	var top: float = _panel_rect.end.y + 10.0 if _running else MARGIN
	var r := Rect2(roundf((vp.x - w) * 0.5), top, w, PAD + SIZE_BODY + 6.0)
	ci.draw_style_box(_box(Color(COL_PANEL, COL_PANEL.a * a), RADIUS,
			Color(COL_ACCENT, a)), r)
	UiFont.draw_text(ci, text,
			Vector2(r.position.x + PAD, r.position.y + PAD * 0.5 + SIZE_BODY),
			SIZE_BODY, Color(COL_ACCENT, a), UiFont.BOLD)


func _box(fill: Color, radius: int, border: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = fill
	b.corner_radius_top_left = radius
	b.corner_radius_top_right = radius
	b.corner_radius_bottom_left = radius
	b.corner_radius_bottom_right = radius
	if border.a > 0.0:
		b.border_color = border
		b.set_border_width_all(1)
	return b
