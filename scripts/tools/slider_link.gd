extends ToolConstraint
class_name SliderLink

## THE SLIDER — prop B may only travel along ONE line fixed in prop A's frame,
## and may not turn at all. A lift, a piston, a drawer, a gantry.
##
## `body_a` is the rail (usually something frozen or heavy); `body_b` is the
## carriage that rides on it.
##
## ---------------------------------------------------------------------------
## WHICH LINE: THE NORMAL OF THE FACE YOU CLICKED ON THE SECOND PROP
## ---------------------------------------------------------------------------
## Exactly the rule `axis_tool.gd` already uses for the hinge, because a belt
## with two "click the face the pin/rod goes through" tools that disagree about
## which prop's face they mean is a belt nobody can use. Click the base, then
## click the TOP or BOTTOM of the platform and you get a vertical lift; click its
## side and you get a horizontal piston. The rod runs through the point you
## clicked, so the collar is on the surface where you put it and not buried in
## the middle of the prop.
##
## ---------------------------------------------------------------------------
## IT IS A PROJECTION, NOT A SliderJoint3D — the weld's argument, one axis over
## ---------------------------------------------------------------------------
## `weld_link.gd` opens with it: "every joint Godot ships is an impulse
## constraint solved to a tolerance, so a Generic6DOFJoint3D with every axis
## locked is a stiff SPRING". A slider has FIVE locked degrees of freedom and one
## free one, so a joint-based slider is five stiff springs — it sags off its rail
## under load, it rings when the carriage is stopped, and the number a scenario
## measures for "how far off the axis did it wander" is a tuning artefact rather
## than a property of the machine.
##
## So the carriage is PROJECTED onto the rail every physics step, in three parts:
##
##   * **position** — the carriage point is moved onto the line (and clamped
##     between the two end stops), the correction split between the two bodies
##     by inverse mass, which is `rope_link.gd`'s own position projection;
##   * **velocity** — the component of the relative velocity off the line is
##     removed by an impulse `j = -perp(v_rel)/k_eff` and its reaction is applied
##     to the rail, so nothing is created out of nothing;
##   * **orientation** — the carriage's basis is SET to the rail's basis times
##     the relative rotation it had at creation, and its angular velocity is set
##     to the rail's.
##
## Off-axis drift is therefore structurally zero rather than small, which is what
## lets `tests/scenarios/tool_slider.gd` hold it to the hinge's own bar
## (`tool_axis` measures 75.25 deg about the axis and 0.000 deg off it).
##
## THE ONE HONEST GAP: the orientation half has no reaction. A carriage stopped
## from spinning does not spin the rail up in exchange. That is invisible when
## the rail is frozen or is the heavy part, which is what a rail is for, and it
## is the same simplification `weld_link.gd` makes when it drives a member's node
## from a RemoteTransform3D rather than simulating it. A slider bolted between
## two equally light free-flying props is the case where you could see it.

const KIND := "slider"

## The drawn rail. RAIL_R is the rod; the collar is the sleeve that rides it and
## is deliberately fatter, because "which part is moving" has to be readable at a
## glance (hard rule 6).
const RAIL_R := 0.030
const STOP_R := 0.070
const STOP_LEN := 0.055
const COLLAR_R := 0.078
const COLLAR_LEN := 0.150

## How close to an end counts as being AT it, metres. `at_stop()` used to mean
## "the position clamp bit this frame", which is only true on the one frame the
## carriage arrives; a lift parked against its own stop is at the stop for as
## long as it sits there, and that is what anything asking wants to know.
const STOP_EPS := 0.001

## =====================================================================
##  THE SETTINGS
## =====================================================================
## TRAVEL is the whole stroke, centred on where the carriage was when you made
## it — so a fresh slider has half its travel each way. The default is set
## against the library the same way the Hoverball's height is: `prop_crate_wood`
## is 1.00 m tall and a builder's first lift is a crate going up past another
## crate, so 3.00 m is three storeys of the game's own box and visibly a stroke
## rather than a wobble. `tool_slider` asserts the RATIO against the crate.
const TRAVEL_MIN := 0.25               ## metres
const TRAVEL_MAX := 20.0
const TRAVEL_STEP := 0.25
const TRAVEL_DEFAULT := 3.0

## FRICTION is how fast the carriage is slowed ALONG its own rail, per second.
## 0 is a frictionless slide, which is what "freely" in the brief means and is
## the default; wind it up and you get a lift that stays where you push it.
## Applied as `v -= v * clamp(friction*dt, 0, 1)`, which is a decay and cannot
## reverse the carriage however far the setting is wound — the clamp IS the
## stability argument, and there is no other one to make.
const FRICTION_MIN := 0.0              ## 1/s
const FRICTION_MAX := 12.0
const FRICTION_STEP := 0.5
const FRICTION_DEFAULT := 0.0

static var _mat: Material = preload("res://assets/materials/mat_prop_metal.tres")

var axis_local := Vector3.UP           ## the slide direction, in body_a's frame
var anchor_local := Vector3.ZERO       ## s = 0, in body_a's frame
var carriage_local := Vector3.ZERO     ## the riding point, in body_b's frame
var rel_basis := Basis.IDENTITY        ## body_b's orientation in body_a's frame
var travel := TRAVEL_DEFAULT
var friction := FRICTION_DEFAULT

## Live readouts.
var last_s := 0.0                      ## metres from the middle of the stroke
var last_off_axis := 0.0               ## metres the projection had to remove
var last_at_stop := false

var _rail: MeshInstance3D
var _stop_lo: MeshInstance3D
var _stop_hi: MeshInstance3D
var _collar: MeshInstance3D
var _root_a: RigidBody3D
var _root_b: RigidBody3D


static func slide(a: RigidBody3D, b: RigidBody3D, at: Vector3, ax: Vector3,
		host: Node, stroke: float = TRAVEL_DEFAULT,
		fric: float = FRICTION_DEFAULT) -> SliderLink:
	if a == null or b == null or a == b:
		return null
	if not is_instance_valid(a) or not is_instance_valid(b):
		return null
	var ra := WeldLink.root_of(a)
	var rb := WeldLink.root_of(b)
	if ra == null or rb == null or ra == rb:
		return null
	var l := SliderLink.new()
	l.kind = KIND
	l.name = "slider_link"
	l.travel = clampf(stroke, TRAVEL_MIN, TRAVEL_MAX)
	l.friction = clampf(fric, FRICTION_MIN, FRICTION_MAX)
	var axis_w := ax.normalized() if ax.length() > 0.01 else Vector3.UP
	var ba := ra.global_basis.orthonormalized()
	l.axis_local = (ba.inverse() * axis_w).normalized()
	l.anchor_local = ra.global_transform.affine_inverse() * at
	l.carriage_local = b.global_transform.affine_inverse() * at
	l.rel_basis = ba.inverse() * rb.global_basis.orthonormalized()
	l.attach(a, b, host)
	return l


func _build() -> void:
	_recache()
	if _root_a == null or _root_b == null:
		break_now()
		return
	# RUN LAST. `GripBeam` carries a prop with a spring in its own
	# `_physics_process`, and a projection that runs before it spends the frame
	# correcting a velocity the beam is about to change. Ordinary nodes are at 0.
	process_physics_priority = 80
	_rail = _tube("rail")
	_stop_lo = _tube("stop_lo")
	_stop_hi = _tube("stop_hi")
	_collar = _tube("collar")
	_redraw()


func _tube(n: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	var cyl := CylinderMesh.new()
	# A UNIT CYLINDER, and the 0.5 is not a taste number: `make_cord()` builds a
	# basis of `(x*radius*2, y*length, z*radius*2)`, so it expects a mesh that is
	# 1 unit across and 1 unit long and SCALES it. Giving it a mesh that already
	# carries its own radius multiplies the two — measured, the rail came out at
	# 0.030 * 0.060 = 1.8 mm and was invisible in a captured frame from six
	# metres. `tool_manager.gd`'s ghost cord and `nocollide_link.gd` both build
	# theirs at 0.5 for the same reason.
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.5
	cyl.height = 1.0
	cyl.radial_segments = 10
	cyl.rings = 0
	mi.mesh = cyl
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON   # hard rule 7
	mi.top_level = true
	add_child(mi)
	return mi


func _recache() -> void:
	_root_a = WeldLink.root_of(body_a)
	_root_b = WeldLink.root_of(body_b)


# =====================================================================
#  the rail, in the world, right now
# =====================================================================
func world_axis() -> Vector3:
	if _root_a == null or not is_instance_valid(_root_a):
		return axis_local
	return (_root_a.global_basis.orthonormalized() * axis_local).normalized()


func world_anchor() -> Vector3:
	if _root_a == null or not is_instance_valid(_root_a):
		return anchor_local
	return _root_a.global_transform * anchor_local


## Where the carriage point actually is.
func carriage_point() -> Vector3:
	if body_b == null or not is_instance_valid(body_b):
		return world_anchor()
	return body_b.global_transform * carriage_local


## How far along the stroke it is, metres, 0 in the middle.
func travel_now() -> float:
	return (carriage_point() - world_anchor()).dot(world_axis())


## How far the carriage is OFF its own rail. Structurally zero; the scenario
## reads this rather than trusting that it is.
func off_axis() -> float:
	var e := carriage_point() - world_anchor()
	return (e - world_axis() * e.dot(world_axis())).length()


## Degrees the carriage has turned relative to the rail since it was made. Also
## structurally zero.
func rotation_error_deg() -> float:
	if _root_a == null or _root_b == null \
			or not is_instance_valid(_root_a) or not is_instance_valid(_root_b):
		return 0.0
	var want := _root_a.global_basis.orthonormalized() * rel_basis
	var q0 := want.orthonormalized().get_rotation_quaternion()
	var q1 := _root_b.global_basis.orthonormalized().get_rotation_quaternion()
	var q := q1 * q0.inverse()
	if q.w < 0.0:
		q = -q
	return rad_to_deg(2.0 * atan2(Vector3(q.x, q.y, q.z).length(), q.w))


func at_stop() -> bool:
	return last_at_stop


func rail_visible() -> bool:
	return _rail != null and _rail.is_inside_tree() and _rail.visible


func collar_position() -> Vector3:
	return _collar.global_position if _collar != null else carriage_point()


func set_travel(m: float) -> void:
	travel = clampf(m, TRAVEL_MIN, TRAVEL_MAX)


# =====================================================================
#  the projection. See the header.
# =====================================================================
func _physics_process(delta: float) -> void:
	if not ends_alive():
		break_now()
		return
	if WeldLink.root_of(body_a) != _root_a or WeldLink.root_of(body_b) != _root_b:
		_recache()
	var ra := _root_a
	var rb := _root_b
	if ra == null or rb == null or not is_instance_valid(ra) or not is_instance_valid(rb):
		return
	if rb.freeze:
		return

	var axis := world_axis()
	var anchor := world_anchor()
	var half := travel * 0.5

	# --- position ----------------------------------------------------------
	var cur := carriage_point()
	var e := cur - anchor
	var s := e.dot(axis)
	last_s = s
	var s_clamped := clampf(s, -half, half)
	last_at_stop = half - absf(s_clamped) <= STOP_EPS
	var target := anchor + axis * s_clamped
	var err := target - cur
	last_off_axis = (e - axis * s).length()

	var inv_ma := _inv_mass(ra)
	var inv_mb := _inv_mass(rb)
	var k := inv_ma + inv_mb
	if k <= 0.0:
		return
	if err.length_squared() > 1e-12:
		rb.global_position += err * (inv_mb / k)
		if inv_ma > 0.0:
			ra.global_position -= err * (inv_ma / k)

	# --- orientation (no reaction; see the header) --------------------------
	rb.global_basis = ra.global_basis.orthonormalized() * rel_basis
	rb.angular_velocity = Vector3.ZERO if ra.freeze else ra.angular_velocity

	# --- velocity ----------------------------------------------------------
	var v_a := Vector3.ZERO
	if not ra.freeze:
		v_a = ra.linear_velocity \
				+ ra.angular_velocity.cross(target - ra.global_position)
	var v_rel := rb.linear_velocity - v_a
	var along := axis * v_rel.dot(axis)
	var want_along := along
	if friction > 0.0:
		want_along -= along * clampf(friction * delta, 0.0, 1.0)

	# THE END STOP IS A LIMIT ON THE SPEED, NOT ON THE POSITION, for the same
	# reason the off-axis target below is not zero: clamping only the position
	# lets the step that follows carry the carriage straight through the stop
	# and snap it back next frame. Measured before this: a 12 m/s shove reached
	# **3.127 m along a stroke whose stop is at 3.000** — one step of travel past
	# the end, every time, and `at_stop()` was false on the frame anybody looked.
	# Trimming the along-axis velocity so the step LANDS on the stop costs
	# nothing anywhere else; it can only engage where the clamp was engaging.
	# (`grip_beam.gd`'s speed ceiling makes exactly this argument about
	# MAX_SPEED, and for exactly the same reason.)
	var g_rel0 := _grav(rb) - _grav(ra)
	var g_along := g_rel0.dot(axis)
	var v_hi := (half - s_clamped) / delta - g_along * delta
	var v_lo := (-half - s_clamped) / delta - g_along * delta
	want_along = axis * clampf(want_along.dot(axis), v_lo, v_hi)

	# THE OFF-AXIS TARGET IS NOT ZERO, IT IS MINUS THIS STEP'S GRAVITY, and that
	# one line is the difference between "0.003 m off the rail" and "0.000".
	# `_physics_process()` runs BEFORE the server integrates, so a carriage left
	# with zero perpendicular velocity is given `g*dt` of it a moment later and
	# has fallen `g*dt^2` = 2.7 mm off its own rail by the time anything can look
	# at it — every frame, for ever, which is exactly the sag a joint-based
	# slider has and the whole reason this is a projection instead. Cancelling
	# the perpendicular part of the acceleration the body is ABOUT to receive
	# leaves it on the line after integration rather than before it. The
	# reaction goes to the rail below, so the weight really is carried by A.
	var g_perp := g_rel0 - axis * g_rel0.dot(axis)
	var want := want_along - g_perp * delta
	var dv := (want - v_rel)                # what the pair's relative velocity must change by
	var j := dv / k
	if j.length_squared() > 1e-14:
		rb.sleeping = false
		# AN IMPULSE, NOT A WRITE, and that was tried and measured. Writing
		# `linear_velocity = linear_velocity + j*inv_mb` looks like the same
		# number a frame earlier, and it is not: under this engine a write LOSES
		# whatever impulse anything else applied to the body in the same frame.
		# Measured with the write in place, a 900 N*s shove along the rail moved
		# the carriage **2.13 m of a 3.00 m stroke instead of slamming the stop**
		# — the shove had simply been eaten, and a player punting a prop on a
		# slider would have watched it do nothing. Impulses compose; writes do
		# not.
		rb.apply_central_impulse(j)
		if inv_ma > 0.0:
			ra.sleeping = false
			ra.apply_impulse(-j, target - ra.global_position)


static func _inv_mass(b: RigidBody3D) -> float:
	if b == null or not is_instance_valid(b) or b.freeze or b.mass <= 0.0:
		return 0.0
	return 1.0 / b.mass


## The acceleration this body is ABOUT to be integrated with — the world's g,
## its own `gravity_scale` and any gravity area it stands in, read off the server
## rather than assumed, so a slot loaded on the moon is right without this file
## being told. Zero for a frozen body, which does not move at all.
static func _grav(b: RigidBody3D) -> Vector3:
	if b == null or not is_instance_valid(b) or b.freeze:
		return Vector3.ZERO
	var st := PhysicsServer3D.body_get_direct_state(b.get_rid())
	return Vector3.ZERO if st == null else st.total_gravity


# =====================================================================
#  the picture (hard rule 6)
# =====================================================================
func _process(_d: float) -> void:
	if not ends_alive():
		return
	_redraw()


func _redraw() -> void:
	if _rail == null or not ends_alive():
		return
	var axis := world_axis()
	var anchor := world_anchor()
	var half := travel * 0.5
	var lo := anchor - axis * half
	var hi := anchor + axis * half
	ToolConstraint.make_cord(_rail, lo, hi, RAIL_R)
	ToolConstraint.make_cord(_stop_lo, lo - axis * STOP_LEN, lo, STOP_R)
	ToolConstraint.make_cord(_stop_hi, hi, hi + axis * STOP_LEN, STOP_R)
	var c := anchor + axis * clampf(travel_now(), -half, half)
	ToolConstraint.make_cord(_collar, c - axis * COLLAR_LEN * 0.5,
			c + axis * COLLAR_LEN * 0.5, COLLAR_R)
