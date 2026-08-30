extends ToolConstraint
class_name ButtonLink

## A BUTTON WIRED TO A NUMBER-KEY SLOT — the housing, the cap that actually
## moves, and the two ways a player can push it.
##
## `body_a` is the button entity. `body_b` is the prop it is mounted on, or null
## when it was stuck to the world, in which case the button is simply frozen
## where it was put — a button on the plaza floor is a real sandbox move and the
## Wheel and Thruster tools' "needs a prop" rule would be wrong here.
##
## ---------------------------------------------------------------------------
## IT DRIVES THE SAME BUS THE KEYBOARD DRIVES
## ---------------------------------------------------------------------------
## "Wired to wheels and thrusters" is not a second mechanism: the button holds
## down a SLOT, and everything bound to that slot answers exactly as if the
## number key were held. So a button wired to slot 2 fires every thruster on
## slot 2, reverses every wheel whose reverse key is 2, and lights row 2 of the
## binding panel — with no wire, no target picking and no per-tool special case.
## `ToolBindings.press()` is reference-counted so two buttons on one slot do not
## turn each other off.
##
## ---------------------------------------------------------------------------
## THE CAP IS BUILT HERE, NOT IN BLENDER, AND THAT IS THE RULE NOT AN EXCEPTION
## ---------------------------------------------------------------------------
## `tool_button.py` exports the HOUSING — a flange, a body and a machined recess.
## The part that moves is made here, out of a `CylinderMesh`, exactly as
## `axis_link.gd` makes its hinge pin: a moving fitting belongs to the code that
## moves it, and an entity mesh is one joined object with no separable parts by
## construction (see tool_lib.py). The recess floor, the cap radius, the cap
## height and the travel all come out of the sidecar, so re-running the Blender
## script with a bigger button moves the cap with it.
##
## ---------------------------------------------------------------------------
## HARD RULE 6: THREE THINGS ABOUT A BUTTON HAVE TO BE VISIBLE
## ---------------------------------------------------------------------------
##   1. **That it is a button.** The housing has a `#f2d43d` bezel and a proud
##      coloured cap, so it does not read as a bolt head.
##   2. **WHICH SLOT it drives**, which is the thing a wiring system usually
##      hides. The slot number is drawn onto the cap face with `StrokeFont`
##      through a small `SubViewport`, the same live-texture trick the
##      Multi-Tool's readout uses — so a bank of six buttons on a dashboard is
##      readable from across the plaza instead of being six identical lumps.
##   3. **That it is pressed right now.** The cap SINKS by its full travel and
##      its face lights, and the binding panel's row lights with it.

const KIND := "button"

const MIN_PRESS := 0.25            ## seconds a click holds the slot down
const CAP_RATE := 0.22             ## metres per second the cap travels
const REACH := 3.2                 ## how far you can lean over and press one
const TOUCH_DEPTH := 0.26          ## metres the walk-into trigger stands proud
const TOUCH_SPAN := 0.30           ## ...and how wide it is; see _build_area()
const DIGIT_PX := 64

static var _cap_idle: StandardMaterial3D = null
static var _cap_lit: StandardMaterial3D = null

var slot := 1

var _weld: WeldLink
var _bus: ToolBindings
var _cap: MeshInstance3D
var _digit_vp: SubViewport
var _digit_ui: ButtonFace
var _area: Area3D
var _cap_up := Vector3.ZERO        ## cap centre, local, released
var _cap_down := Vector3.ZERO      ## ...and pressed
var _travel := 0.014
var _cap_r := 0.05
var _click_t := 0.0                ## time left on a click-hold
var _held_mouse := false
var _touching := 0
var _pressed := false
var _shown_slot := -1


# =====================================================================
#  construction
# =====================================================================
static func fit(button: RigidBody3D, prop: RigidBody3D, host: Node,
		slot_key: int) -> ButtonLink:
	if button == null or not is_instance_valid(button):
		return null
	var l := ButtonLink.new()
	l.kind = KIND
	l.name = "button_link"
	l.slot = clampi(slot_key, 1, ToolBindings.SLOTS)
	l.attach(button, prop, host)
	return l


func _build() -> void:
	var b := body_a as RigidBody3D
	if b == null:
		break_now()
		return
	var id := ToolEntity.id_of(b)
	_travel = ToolEntity.num(id, "cap_travel", 0.014)
	_cap_r = ToolEntity.num(id, "cap_radius", 0.05)
	var cap_h := ToolEntity.num(id, "cap_height", 0.03)
	var face := ToolEntity.point(id, "face_local", Vector3(0.064, 0.0, 0.0))
	_cap_up = face - Vector3(cap_h * 0.5, 0.0, 0.0)
	_cap_down = _cap_up - Vector3(_travel, 0.0, 0.0)

	if body_b != null and is_instance_valid(body_b):
		_weld = WeldLink.weld(b, body_b as RigidBody3D, self)
	else:
		# Stuck to the world: nothing to weld to, so it simply stays where it
		# was put. Frozen the same way the Grip Beam freezes a prop, and flagged
		# the same way, so R thaws it and a save/load wave sees one kind of
		# frozen rather than two.
		b.linear_velocity = Vector3.ZERO
		b.angular_velocity = Vector3.ZERO
		b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		b.freeze = true
		b.set_meta("gripbeam_frozen", true)

	_build_cap(cap_h)
	_build_area()
	_bus = ToolBindings.bus(self)
	if _bus != null:
		_bus.bind(self)


func _unwind() -> void:
	if _bus != null and is_instance_valid(_bus):
		if _pressed:
			_bus.press(slot, false)
		_bus.unbind(self)
	if _weld != null and is_instance_valid(_weld):
		_weld.break_now()
	if body_a != null and is_instance_valid(body_a) and not body_a.is_queued_for_deletion():
		body_a.queue_free()


func _build_cap(cap_h: float) -> void:
	if _cap_idle == null:
		_cap_idle = StandardMaterial3D.new()
		_cap_idle.resource_name = "mat_button_cap"
		_cap_idle.albedo_color = Color("#c94f3d")     # §3 plastic red
		_cap_idle.roughness = 0.3
		_cap_lit = _cap_idle.duplicate()
		_cap_lit.resource_name = "mat_button_cap_lit"
		_cap_lit.emission_enabled = true
		_cap_lit.emission = Color("#f2d43d")          # §3 zap yellow
		# Deliberately well under glow_hdr_threshold 1.5: a pressed button should
		# read as lit, not compete with the Grip Beam for the bloom budget §4
		# reserves for beams, zaps and flames.
		_cap_lit.emission_energy_multiplier = 0.7

	_cap = MeshInstance3D.new()
	_cap.name = "cap"
	var cyl := CylinderMesh.new()
	cyl.top_radius = _cap_r
	cyl.bottom_radius = _cap_r
	cyl.height = cap_h
	cyl.radial_segments = 20
	cyl.rings = 0
	_cap.mesh = cyl
	_cap.material_override = _cap_idle
	_cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON   # hard rule 7
	# CylinderMesh runs along its own Y; the cap pushes along the entity's X,
	# which place_tool.gd has aligned with the surface normal.
	_cap.rotation_degrees = Vector3(0.0, 0.0, -90.0)
	_cap.position = _cap_up
	(body_a as Node3D).add_child(_cap)

	# The slot number, on the face. Same live-SubViewport trick as the
	# Multi-Tool's readout; UPDATE_ONCE, re-armed only when the number changes,
	# so a dashboard of buttons costs one 64x64 render each and then nothing.
	_digit_vp = SubViewport.new()
	_digit_vp.name = "digit"
	_digit_vp.size = Vector2i(DIGIT_PX, DIGIT_PX)
	_digit_vp.transparent_bg = false
	_digit_vp.disable_3d = true
	_digit_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_cap.add_child(_digit_vp)
	_digit_ui = ButtonFace.new()
	_digit_vp.add_child(_digit_ui)

	var quad := MeshInstance3D.new()
	quad.name = "digit_face"
	var qm := QuadMesh.new()
	qm.size = Vector2(_cap_r * 1.5, _cap_r * 1.5)
	quad.mesh = qm
	var qmat := StandardMaterial3D.new()
	qmat.resource_name = "mat_button_digit"
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qmat.albedo_texture = _digit_vp.get_texture()
	qmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	quad.material_override = qmat
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# QuadMesh faces its own +Z; +90 deg about Y turns that into the cap's +X.
	# The cap itself is rotated, so this is expressed in the CAP's frame: the
	# cap's local +Y is the entity's +X.
	quad.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	quad.position = Vector3(0.0, cap_h * 0.5 + 0.0012, 0.0)
	_cap.add_child(quad)
	_refresh_digit()


## A trigger box standing proud of the cap, so walking into the button presses
## it. Cheap: an Area3D with monitoring on and nothing to monitor most of the
## time.
##
## IT IS DELIBERATELY BIGGER THAN THE BUTTON. The first version was 0.10 m deep
## and 0.135 m across — barely the cap itself — and a player has to hit a target
## that small dead centre, from a body whose collision is a 0.35 m capsule they
## cannot see the edges of. A trigger you have to aim your SHINS at is not a
## trigger. `TOUCH_DEPTH` reaches a quarter of a metre out from the cap face and
## `TOUCH_SPAN` is wider than the 0.2 m housing, so "walk at the button" presses
## it and standing next to it does not. Clicking is still the precise gesture;
## walking into it is the sloppy one, and they should not have the same tolerance.
func _build_area() -> void:
	_area = Area3D.new()
	_area.name = "touch"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(TOUCH_DEPTH, TOUCH_SPAN, TOUCH_SPAN)
	shape.shape = box
	shape.position = _cap_up + Vector3(_travel * 0.5 + TOUCH_DEPTH * 0.5, 0.0, 0.0)
	_area.add_child(shape)
	_area.monitoring = true
	_area.monitorable = false
	(body_a as Node3D).add_child(_area)
	_area.body_entered.connect(_on_touch.bind(true))
	_area.body_exited.connect(_on_touch.bind(false))


func _on_touch(b: Node3D, entering: bool) -> void:
	# Only a walking player, not a crate rolling past — a button that fires
	# because something bumped it would make every contraption unpredictable.
	# (A pressure plate is a different entity and a fine thing to add later.)
	if not (b is CharacterBody3D):
		return
	_touching = maxi(_touching + (1 if entering else -1), 0)


# =====================================================================
#  the binding contract
# =====================================================================
func bind_key() -> int:
	return slot

func bind_kind() -> String:
	return "button"

## A button is a SOURCE, not a sink: it drives its slot rather than answering to
## it. It joins the bus anyway so that the binding panel lists it, which is how
## a player learns that key 3 has a button on it as well as two thrusters.
func set_drive(_v: float) -> void:
	pass

func set_slot(s: int) -> void:
	var was := _pressed
	if was:
		_set_pressed(false)
	slot = clampi(s, 1, ToolBindings.SLOTS)
	_refresh_digit()
	if _bus != null and is_instance_valid(_bus):
		_bus.slots_changed.emit()
	if was:
		_set_pressed(true)


# =====================================================================
#  readouts
# =====================================================================
func is_pressed() -> bool:
	return _pressed

## How far the cap has actually travelled, in metres. A scenario reads the CAP,
## not the flag, so "visibly shows pressed state" is measured rather than
## assumed.
func cap_depth() -> float:
	if _cap == null:
		return 0.0
	return _cap_up.x - _cap.position.x

func cap_travel() -> float:
	return _travel

func touching() -> bool:
	return _touching > 0


# =====================================================================
#  pressing
# =====================================================================
## LMB anywhere presses the button the crosshair is on, whatever tool is in your
## hands. It goes through the ONE cached ray the tool belt already casts
## (`ToolManager.aim()`), found by group name so this file never references that
## script — see NOTES.md on script cycles.
func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if not mb.pressed:
		if _held_mouse:
			_held_mouse = false
		return
	if not _aim_is_on_me():
		return
	_held_mouse = true
	_click_t = MIN_PRESS


func _aim_is_on_me() -> bool:
	if body_a == null or not is_instance_valid(body_a) or not is_inside_tree():
		return false
	for m in get_tree().get_nodes_in_group("tool_manager"):
		var hit: Dictionary = m.call("aim", REACH)
		if hit.is_empty():
			return false
		var owner_body := SandboxTool.body_of_collider(hit.get("collider"))
		if owner_body == body_a:
			return true
		# Welded to its mount, the button has no colliders of its own: the ray
		# lands on the root's merged shape and has to be resolved back.
		return WeldLink.resolve_part(hit, owner_body) == body_a
	return false


func _physics_process(delta: float) -> void:
	if not (body_a != null and is_instance_valid(body_a)):
		break_now()
		return
	if body_b != null and not is_instance_valid(body_b):
		break_now()
		return
	_click_t = maxf(_click_t - delta, 0.0)
	_set_pressed(_held_mouse or _click_t > 0.0 or _touching > 0)


func _set_pressed(on: bool) -> void:
	if on == _pressed:
		return
	_pressed = on
	if _cap != null:
		_cap.material_override = _cap_lit if on else _cap_idle
	# A SPRUNG CLICK, DOWN AND UP. §8 asks for soft UI ticks and this is NOT one:
	# a button welded to a crate out in the yard is a physical switch, so it gets
	# its own click stream played in 3D at the cap, low on the press and a fifth
	# higher on the release, which is what a real spring does. One-shot from the
	# pool, so nothing here can outlive the button.
	if body_a != null and is_instance_valid(body_a):
		Sfx.play("button_click", (body_a as Node3D).global_position, {
			"kind": "entity", "db": -14.0,
			"pitch": 0.85 if on else 1.28, "unit": 3.0,
		})
	if _bus != null and is_instance_valid(_bus):
		_bus.press(slot, on)


func _process(delta: float) -> void:
	if _cap == null:
		return
	var want: Vector3 = _cap_down if _pressed else _cap_up
	_cap.position = _cap.position.move_toward(want, CAP_RATE * delta)


func _refresh_digit() -> void:
	if _digit_ui == null or _shown_slot == slot:
		return
	_shown_slot = slot
	_digit_ui.set_slot(slot)
	_digit_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
