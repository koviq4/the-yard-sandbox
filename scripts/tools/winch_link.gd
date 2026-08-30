extends RopeLink
class_name WinchLink

## THE WINCH — a rope whose LENGTH is driven. Hold its number key and it reels
## in; hold the next one and it pays out. Everything you can do with a rope you
## can do with this, plus haul.
##
## ---------------------------------------------------------------------------
## IT **IS** A ROPE. `extends RopeLink`, and that is the whole design.
## ---------------------------------------------------------------------------
## `rope_link.gd` already solves the hard half of this problem and its header is
## four screens of hard-won argument: why a slack cable is an inequality and not
## a joint, why the sequential impulses have to carry their own copy of the
## velocities, why the residual stretch is projected out of the positions as
## well, why MAX_IMPULSE has to clear a 760 kg wedge at 12 m/s, and how the
## drawn catenary is solved rather than faked. A winch that re-implemented any of
## that would be a second, worse rope.
##
## So a winch is a rope with `length` moved by a key, and the ONLY things this
## file adds are the drive, the limits on how short and how long the cable may
## get, and the drum you can watch turning.
##
## ---------------------------------------------------------------------------
## IT JOINS `ToolBindings`, AND THE FLIGHT WAVE'S PRECEDENT SAYS WHY
## ---------------------------------------------------------------------------
## `contraption_plane.gd` section J proves the Axis hinge is NOT on the number-key
## bus and that `WingLink` had to carry a channel of its own. Both of those are
## the right answer for what they are, and the rule they imply is simple:
##
##   * **the bus is for ACTUATORS** — a thing with a `set_drive(v)` that means
##     "how hard is this being worked right now". The wheel, the thruster, the
##     wing and the hoverball all have one. A winch has exactly one: reel in,
##     stop, pay out, which is `-1, 0, +1` on the nose;
##   * a **hinge has no actuator**, which is why the Axis tool is not on it —
##     there is nothing for a key to be the throttle OF;
##   * a **wing** could not use the raw bus because it is not driven by a key at
##     all in flight, it is driven by the STICK from inside the cockpit, and the
##     bus has no seat.
##
## A winch is the first of those three. It is `bind_key` / `bind_key_back` /
## `bind_kind` / `set_drive` and nothing else, so it inherits for free: the
## `BindHud` panel that draws "3 ▸ 1 winch in" the moment you make one, the
## reference-counted `press()` path so a Button you walked into can drive it, the
## forward-minus-reverse rule so holding both keys is a standstill, and the
## save/load of the two slot numbers. Inventing a second binding system to get
## any of that would have been the wrong trade twice over.
##
## ---------------------------------------------------------------------------
## THE DRUM (hard rule 6)
## ---------------------------------------------------------------------------
## The cable itself is the primary readout — it shortens, and you can see it —
## but a winch that is hauling on a taut cable that is ALREADY as short as the
## load allows looks identical to a winch that is switched off. So the drum at
## the prop-A end turns in proportion to the cable it has taken up: one turn per
## `DRUM_CIRCUMFERENCE` of rope. Watch the flange and you can see it working even
## when the crate is not moving.

const KIND := "winch"

## How short and how long the cable is allowed to get, metres. The floor is not
## zero on purpose: a cable of length 0 is a weld made by accident, and the
## solver's `SLOP` is 4 mm, so anything under a few centimetres is numerically a
## rigid bar with none of a weld's guarantees.
const LEN_MIN := 0.25
const LEN_MAX := 60.0

## =====================================================================
##  THE SETTINGS, SET AGAINST THE LIBRARY
## =====================================================================
## SPEED is metres of cable a second. 1.2 m/s lifts `prop_crate_wood` (1.00 m
## tall) its own height in 0.83 s — fast enough that a key press does something
## you can see inside a second, slow enough to place a load with. The Hoverball's
## `CLIMB_RATE` is 3.0 m/s for the same job and is deliberately quicker, because
## a hoverball moves a SET POINT that a controller then chases, while this moves
## the cable itself and a hauled crate follows it exactly.
const SPEED_MIN := 0.1                 ## m/s
const SPEED_MAX := 6.0
const SPEED_STEP := 0.1
const SPEED_DEFAULT := 1.2

## The drum. 0.11 m radius gives 0.69 m of rope a turn, so hauling a crate its
## own height is one and a half visible revolutions.
const DRUM_R := 0.110
const DRUM_LEN := 0.170
const FLANGE_R := 0.150
const FLANGE_T := 0.028
const SPOKE_R := 0.022

static var _metal: Material = preload("res://assets/materials/mat_prop_metal.tres")

var speed := SPEED_DEFAULT             ## metres of cable per second
var slot := 1                          ## the key that reels IN
var slot_back := 2                     ## ...and the one that pays out

## Live readouts.
var drive := 0.0                       ## -1 pay out, 0 idle, +1 reel in
var cable_moved := 0.0                 ## metres of cable taken up since it was made

var _bus: ToolBindings
var _drum: Node3D
var _drum_spin := 0.0                  ## radians
var _len0 := 0.0


static func reel(a: RigidBody3D, pa: Vector3, b: RigidBody3D, pb: Vector3,
		slack: float, host: Node, mps: float = SPEED_DEFAULT,
		key: int = 1, key_back: int = 2) -> WinchLink:
	if a == null or b == null or a == b:
		return null
	if not is_instance_valid(a) or not is_instance_valid(b):
		return null
	var w := WinchLink.new()
	w.kind = KIND
	w.name = "winch_link"
	w.local_a = a.global_transform.affine_inverse() * pa
	w.local_b = b.global_transform.affine_inverse() * pb
	w.length = clampf(pa.distance_to(pb) + maxf(slack, 0.0), LEN_MIN, LEN_MAX)
	w.speed = clampf(mps, SPEED_MIN, SPEED_MAX)
	w.slot = clampi(key, 0, ToolBindings.SLOTS)
	w.slot_back = clampi(key_back, 0, ToolBindings.SLOTS)
	w.attach(a, b, host)
	return w


func _build() -> void:
	super._build()                     # the cable mesh and the catenary
	_len0 = length
	_drum = _build_drum()
	add_child(_drum)
	_drum.top_level = true
	_bus = ToolBindings.bus(self)
	if _bus != null:
		_bus.bind(self)


func _unwind() -> void:
	if _bus != null and is_instance_valid(_bus):
		_bus.unbind(self)


# =====================================================================
#  the binding contract (see tool_bindings.gd)
# =====================================================================
func bind_key() -> int:
	return slot

func bind_key_back() -> int:
	return slot_back

func bind_kind() -> String:
	return KIND

## -1, 0 or +1, every physics frame. Positive REELS IN, which is the forward
## key: the thing a winch is for is pulling, so the key you press first should
## be the one that pulls.
func set_drive(v: float) -> void:
	drive = clampf(v, -1.0, 1.0)


func set_slot(s: int, back: int = -1) -> void:
	slot = clampi(s, 0, ToolBindings.SLOTS)
	if back >= 0:
		slot_back = clampi(back, 0, ToolBindings.SLOTS)
	if _bus == null and (slot >= 1 or slot_back >= 1):
		_bus = ToolBindings.bus(self)
		if _bus != null:
			_bus.bind(self)
	if _bus != null and is_instance_valid(_bus):
		_bus.slots_changed.emit()


func set_speed(mps: float) -> void:
	speed = clampf(mps, SPEED_MIN, SPEED_MAX)


# =====================================================================
#  readouts
# =====================================================================
func cable_length() -> float:
	return length

## True while the key is doing something the cable can actually obey — i.e. the
## winch is not simply grinding against its own end stop.
func is_hauling() -> bool:
	if drive > 0.01:
		return length > LEN_MIN + 1e-4
	if drive < -0.01:
		return length < LEN_MAX - 1e-4
	return false

func drum_revolutions() -> float:
	return _drum_spin / TAU

func drum_visible() -> bool:
	return _drum != null and _drum.is_inside_tree() and _drum.visible


# =====================================================================
#  the drive, then the rope's own solve
# =====================================================================
func _physics_process(delta: float) -> void:
	if ends_alive() and absf(drive) > 0.01 and delta > 0.0:
		var was := length
		# REELING IN IS NEGATIVE LENGTH. The rope solver is speculative — it
		# constrains where the ends will be at the END of the step — so simply
		# moving `length` before it runs is the whole of the haul: the cable is
		# shorter this frame, the ends are further apart than that, and the
		# constraint pulls them in at exactly the rate the setting names.
		length = clampf(length - drive * speed * delta, LEN_MIN, LEN_MAX)
		var d := was - length
		cable_moved += d
		_drum_spin += d / DRUM_R
		# A winch that hauls on a sleeping crate does nothing at all: the island
		# heuristic parks the body and the impulses below are never integrated.
		# (hover_link.gd carries the same note for the same reason.)
		for e in [WeldLink.root_of(body_a), WeldLink.root_of(body_b)]:
			if e != null and is_instance_valid(e) and not e.freeze:
				e.sleeping = false
	super._physics_process(delta)


# =====================================================================
#  the drum (hard rule 6)
# =====================================================================
## A spool with two flanges and a spoke, drawn at prop A's end of the cable and
## turned by the rope it has taken up. Its axis is across the cable, so it reads
## as a winch and not as a bead on a string.
func _build_drum() -> Node3D:
	var root := Node3D.new()
	root.name = "drum"
	var barrel := _cyl(DRUM_R, DRUM_LEN)
	root.add_child(barrel)
	for s in [-1.0, 1.0]:
		var f := _cyl(FLANGE_R, FLANGE_T)
		f.position = Vector3(0.0, s * (DRUM_LEN * 0.5), 0.0)
		root.add_child(f)
	# The spoke is what makes the rotation visible — a smooth barrel turning
	# looks like a barrel standing still.
	var spoke := _cyl(SPOKE_R, FLANGE_R * 1.9)
	spoke.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	spoke.position = Vector3(0.0, DRUM_LEN * 0.5 + FLANGE_T, 0.0)
	root.add_child(spoke)
	return root


func _cyl(r: float, h: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = r
	cyl.bottom_radius = r
	cyl.height = h
	cyl.radial_segments = 14
	cyl.rings = 0
	mi.mesh = cyl
	mi.material_override = _metal
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON   # hard rule 7
	return mi


func _process(delta: float) -> void:
	super._process(delta)
	if _drum == null or not ends_alive():
		return
	var pa := point_a()
	var pb := point_b()
	var along := pb - pa
	if along.length_squared() < 1e-8:
		along = Vector3.FORWARD
	along = along.normalized()
	# The drum's own axis (CylinderMesh runs along Y) is put ACROSS the cable.
	var axis := along.cross(Vector3.UP)
	if axis.length_squared() < 1e-6:
		axis = along.cross(Vector3.RIGHT)
	axis = axis.normalized()
	# Right-handed with the drum's own axis as Y: X = Y x Z, Z = along the cable.
	var third := axis.cross(along).normalized()
	var b := Basis(third, axis, along)
	_drum.global_transform = Transform3D(b.rotated(axis, _drum_spin),
			pa + along * (FLANGE_R * 0.55))
