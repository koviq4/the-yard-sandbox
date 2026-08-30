extends ToolConstraint
class_name UprightLink

## KEEP-UPRIGHT — a prop that stays the way up you left it.
##
## `body_a` is the prop. `body_b` is null: this is the first constraint in the
## game with only one end, because "stay upright" is a relationship between a
## prop and the WORLD's vertical rather than between two props.
##
## ---------------------------------------------------------------------------
## WHAT IT HOLDS, AND WHAT IT DELIBERATELY DOES NOT
## ---------------------------------------------------------------------------
## It holds ONE axis: whichever of the prop's own axes was pointing most nearly
## up when you clicked it, held against true world up. **Yaw is left completely
## free**, and that is the difference between a useful device and a paperweight —
## a cart with a keep-upright on it must still be able to steer, a hinged door
## must still be able to swing, and a crate you shove must still be able to spin
## on the spot. Tipping is the failure a builder wants prevented; turning is not.
##
## WHICH WAY UP IS "UP" IS DECIDED AT THE CLICK, AND IT IS THE NEAREST BODY AXIS.
## `_nearest_axis()` snaps to whichever of the prop's own six axes is pointing
## most nearly at world vertical when you click it, and holds THAT against true
## vertical. Two things follow and both are what a player wants:
##
##   * a prop that is LEANING is righted — the nearest axis is brought back to
##     vertical, so a crate knocked 30 or 80 degrees over stands itself up, and
##     so does one that something later knocks right over;
##   * a prop that is deliberately resting on a different face is HELD THERE
##     rather than flipped. Clicking a crate that is lying on its side keeps it
##     lying on its side, which is "keep it where you put it" and is the only
##     answer that does not fight the builder.
##
## Storing the world-up direction expressed in the prop's frame instead would
## hold whatever tilt the prop happened to have at the moment of the click,
## including a bad one.
##
## ---------------------------------------------------------------------------
## THE CONTROLLER, AND WHY IT CANNOT BE A CATAPULT
## ---------------------------------------------------------------------------
## `hover_link.gd` states the lesson this project paid for: **size the force
## against the mass it is actually applied to**. The rotational form of that is
## the inertia TENSOR, not the mass, and it is not a constant — a 74.8 kg crate
## and a 760 kg ramp differ by 10x in mass and by far more than 10x in the
## torque it takes to turn them.
##
## So the loop is written in the acceleration the machine is to see, and the
## torque is derived from it:
##
##     err   = the rotation vector that takes the held axis back onto world up
##     w_tip = omega with its yaw component (about world up) removed
##     alpha = KP*err - KD*w_tip           KP = W^2, KD = 2*zeta*W
##     tau   = I_world * alpha
##
## `I_world` is read live off `PhysicsServer3D`'s own direct state (its
## `inverse_inertia_tensor` is in world space and already includes the body's
## orientation), so a welded assembly whose compound inertia Godot recomputed is
## righted with exactly as much torque as it needs and no more. The angular
## acceleration a player sees is `KP*err - KD*w` on EVERY prop in the library at
## the same setting, which is the same property that lets one hoverball setting
## hold a 13 kg crate and a 1,149 kg slab.
##
## The stability bound is then the same one, one derivative up: explicit
## integration of a damping term is unstable past `KD*dt = 2`. At the widest
## settings this tool offers (`W = 20`, `zeta = 1.6`) that is `KD*dt = 1.07` at
## 60 Hz, so there is margin — and `DAMP_CEILING` clamps it anyway, for the
## reason `HoverLink.DAMP_CEILING` exists: the balloon's number was also
## comfortable right up until somebody moved a setting.
##
## §1 and hard rule 6 want a picture, so `_build_gyro()` bolts a gimbal to the
## face you clicked: a ring lying in the plane the device holds level and a post
## with a bob standing along the axis it holds up. Tip the prop and you can watch
## the ring come back.

const KIND := "upright"

## =====================================================================
##  THE SETTINGS
## =====================================================================
## STRENGTH is the loop's natural frequency in rad/s, and the reason it is worth
## quoting as one is that `KP = W^2` is an angular ACCELERATION per radian of
## error, so the number means the same thing on every prop.
##
## THE DEFAULT IS SET AGAINST THE WORST TORQUE GRAVITY CAN APPLY TO THE GAME'S
## OWN CRATE. `prop_crate_wood` is a 1.00 m box; balanced on an edge at 45
## degrees, gravity's tipping angular acceleration is
##
##     alpha_g = g * r * sin(45) / (a^2/6)  =  9.8 * 0.707 * 0.707 * 6
##            =  29.40 rad/s^2
##
## with `r` the half-diagonal and a solid cube's `I = m*a^2/6` about a face
## axis — the mass divides out, which is the whole point of writing the loop in
## acceleration. At `W = 11` the device answers that 45 degree tip with
## `121 * 0.785 = 95.03 rad/s^2` — **3.23x** what gravity is doing to it, which
## is the margin that makes "it stands back up" true rather than "it falls over
## slowly". `tests/scenarios/tool_keepupright.gd` asserts that RATIO, not the
## number, so changing the crate re-checks this constant.
const STRENGTH_MIN := 2.0              ## rad/s
const STRENGTH_MAX := 20.0
const STRENGTH_STEP := 0.5
const STRENGTH_DEFAULT := 11.0

## Zeta. 1.0 is critical — a keep-upright that overshoots is a wobble, and a
## wobble is what this tool exists to remove. The floor is 0.4 rather than 0 so
## that no setting in the range is a pendulum.
const DAMP_MIN := 0.4
const DAMP_MAX := 1.6
const DAMP_STEP := 0.1
const DAMP_DEFAULT := 1.0

## `KD*dt < 2` written as a coefficient, with the margin HoverLink's has. It
## never engages at any setting this tool offers and the scenario asserts that.
const DAMP_CEILING := 1.6

## Blow-up guard on the torque itself, N*m. A 760 kg ramp lying on its face needs
## about 12,000 N*m to right at the default; this is 20x that, so it is a guard
## and not a limiter, and the scenario asserts it never bites.
const MAX_TORQUE := 250000.0

## The gyro. Sized so it reads at the ten metres a builder stands at without
## hiding the prop it is bolted to.
const RING_R := 0.230
const RING_TUBE := 0.020
const RING_SEGS := 24
const POST_LEN := 0.290
const POST_R := 0.024
const BOB_R := 0.062

static var _metal: Material = preload("res://assets/materials/mat_prop_metal.tres")

var mount_local := Vector3.ZERO         ## where the gyro sits, in body_a's frame
var up_local := Vector3.UP              ## the prop axis being held up, in body_a's frame
var strength := STRENGTH_DEFAULT
var damping := DAMP_DEFAULT

## Live readouts — what the last physics step actually did.
var last_tilt := 0.0                    ## degrees off vertical
var last_torque := 0.0                  ## N*m
var last_clipped := false
var last_kd_dt := 0.0                   ## the stability number, measured not assumed

var _mesh: ImmediateMesh
var _ring: MeshInstance3D
var _post: MeshInstance3D
var _bob: MeshInstance3D
var _root: RigidBody3D
var _up_root := Vector3.UP              ## `up_local` carried into the root's frame


## Fit one to a prop. `at` is the point on it you clicked (where the gyro is
## drawn); the axis held up is derived from the prop's own orientation.
static func fit(prop: RigidBody3D, at: Vector3, host: Node,
		w: float = STRENGTH_DEFAULT, zeta: float = DAMP_DEFAULT) -> UprightLink:
	if prop == null or not is_instance_valid(prop) or not prop.is_inside_tree():
		return null
	var l := UprightLink.new()
	l.kind = KIND
	l.name = "upright_link"
	l.strength = clampf(w, STRENGTH_MIN, STRENGTH_MAX)
	l.damping = clampf(zeta, DAMP_MIN, DAMP_MAX)
	l.mount_local = prop.global_transform.affine_inverse() * at
	# WHICHEVER OF THE PROP'S OWN AXES IS NEAREST UP RIGHT NOW. Storing the
	# world-up direction expressed in the prop's frame would hold whatever tilt
	# it happened to have; snapping to the nearest body axis is what makes
	# clicking a crate lying on its side STAND IT UP.
	l.up_local = _nearest_axis(prop.global_basis.orthonormalized(), Vector3.UP)
	l.attach(prop, null, host)
	return l


## Only one per prop: a second device fighting the first is not a stronger
## device, it is a wobble. The tool re-levels the existing one instead.
static func on_prop(prop: Node) -> UprightLink:
	for c in ToolConstraint.for_body(prop):
		if c is UprightLink:
			return c as UprightLink
	return null


static func _nearest_axis(b: Basis, world: Vector3) -> Vector3:
	var best := Vector3.UP
	var score := -2.0
	var axes: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.UP,
			Vector3.DOWN, Vector3.FORWARD, Vector3.BACK]
	for v in axes:
		var d := (b * v).normalized().dot(world)
		if d > score:
			score = d
			best = v
	return best


func _build() -> void:
	_recache()
	if _root == null:
		break_now()
		return
	_build_gyro()
	_redraw()


func _recache() -> void:
	_root = WeldLink.root_of(body_a)
	if _root == null or not is_instance_valid(_root) or body_a == null:
		return
	# The same WORLD direction, re-expressed in whatever body the solver is
	# actually simulating. A welded member's node is driven by a
	# RemoteTransform3D and is a frame stale, so the loop must read the ROOT.
	var w := ((body_a as Node3D).global_basis.orthonormalized() * up_local).normalized()
	_up_root = (_root.global_basis.orthonormalized().inverse() * w).normalized()


# =====================================================================
#  readouts
# =====================================================================
## The direction the device is holding up, right now.
func held_axis() -> Vector3:
	if _root == null or not is_instance_valid(_root):
		return Vector3.UP
	return (_root.global_basis.orthonormalized() * _up_root).normalized()


## Degrees off vertical.
func tilt_degrees() -> float:
	return rad_to_deg(acos(clampf(held_axis().dot(Vector3.UP), -1.0, 1.0)))


func torque_newton_metres() -> float:
	return last_torque


func clipped() -> bool:
	return last_clipped


func gyro_visible() -> bool:
	return _ring != null and _ring.is_inside_tree() and _ring.visible


func gyro_position() -> Vector3:
	if body_a == null or not is_instance_valid(body_a):
		return Vector3.ZERO
	return (body_a as Node3D).global_transform * mount_local


func driven_body() -> RigidBody3D:
	return _root


func set_strength(w: float) -> void:
	strength = clampf(w, STRENGTH_MIN, STRENGTH_MAX)


func set_damping(z: float) -> void:
	damping = clampf(z, DAMP_MIN, DAMP_MAX)


## Re-level: hold the prop as it is standing NOW. What a second click does.
func relevel(at: Vector3) -> void:
	if body_a == null or not is_instance_valid(body_a):
		return
	mount_local = (body_a as Node3D).global_transform.affine_inverse() * at
	up_local = _nearest_axis((body_a as Node3D).global_basis.orthonormalized(),
			Vector3.UP)
	_recache()


# =====================================================================
#  the controller. See the header.
# =====================================================================
func _physics_process(delta: float) -> void:
	if body_a == null or not is_instance_valid(body_a):
		break_now()
		return
	if delta <= 0.0:
		return
	if WeldLink.root_of(body_a) != _root:
		_recache()
	var rb := _root
	if rb == null or not is_instance_valid(rb) or rb.freeze:
		last_torque = 0.0
		return

	var cur := held_axis()
	var cross := cur.cross(Vector3.UP)
	var s := cross.length()
	var angle := atan2(s, clampf(cur.dot(Vector3.UP), -1.0, 1.0))
	last_tilt = rad_to_deg(angle)
	var err := Vector3.ZERO
	if s > 1e-6:
		err = (cross / s) * angle
	elif angle > 1.0:
		# Exactly upside down: the cross product is degenerate and there is no
		# preferred way to fall. Pick one rather than sitting there for ever.
		err = Vector3.RIGHT * angle

	# Yaw about WORLD up is left alone, so the prop may still turn on the spot.
	var w := rb.angular_velocity
	var w_tip := w - Vector3.UP * w.dot(Vector3.UP)

	var kp := strength * strength
	var kd := 2.0 * damping * strength
	last_kd_dt = kd * delta
	kd = minf(kd, DAMP_CEILING / delta)
	var alpha := err * kp - w_tip * kd

	var st := PhysicsServer3D.body_get_direct_state(rb.get_rid())
	if st == null:
		return
	# The inverse inertia tensor is already in WORLD space (it carries the body's
	# orientation), so this is the torque that produces exactly `alpha` on THIS
	# body, whatever its shape or its welded compound.
	var tensor: Basis = st.inverse_inertia_tensor
	if absf(tensor.determinant()) < 1e-12:
		return
	var tau: Vector3 = tensor.inverse() * alpha
	var mag := tau.length()
	last_clipped = mag > MAX_TORQUE
	if last_clipped and mag > 1e-9:
		tau = tau * (MAX_TORQUE / mag)
	last_torque = tau.length()
	if last_torque < 1e-6:
		return
	# The island heuristic parks a settled crate and a parked body integrates
	# nothing, so a keep-upright on a resting prop would silently stop working
	# the moment something nudged it. (hover_link.gd, same note.)
	rb.sleeping = false
	rb.apply_torque(tau)


# =====================================================================
#  the picture (hard rule 6)
# =====================================================================
func _build_gyro() -> void:
	_mesh = ImmediateMesh.new()
	_ring = MeshInstance3D.new()
	_ring.name = "ring"
	_ring.mesh = _mesh
	_ring.material_override = _metal
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON   # hard rule 7
	_ring.extra_cull_margin = 4.0
	_ring.top_level = true
	add_child(_ring)

	_post = _cyl("post")
	_bob = _cyl("bob")


func _cyl(n: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	var c := CylinderMesh.new()
	# A UNIT CYLINDER, and the 0.5 is not a taste number: `make_cord()` builds a
	# basis of `(x*radius*2, y*length, z*radius*2)`, so it expects a mesh that is
	# 1 unit across and 1 unit long and SCALES it. Giving it a mesh that already
	# carries its own radius multiplies the two — measured, the rail came out at
	# 0.030 * 0.060 = 1.8 mm and was invisible in a captured frame from six
	# metres. `tool_manager.gd`'s ghost cord and `nocollide_link.gd` both build
	# theirs at 0.5 for the same reason.
	c.top_radius = 0.5
	c.bottom_radius = 0.5
	c.height = 1.0
	c.radial_segments = 12
	c.rings = 0
	mi.mesh = c
	mi.material_override = _metal
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.top_level = true
	add_child(mi)
	return mi


func _process(_d: float) -> void:
	if body_a == null or not is_instance_valid(body_a):
		return
	_redraw()


func _redraw() -> void:
	if _mesh == null or body_a == null or not is_instance_valid(body_a):
		return
	var axis := held_axis()
	var base := gyro_position()
	# The ring lies in the plane the device holds LEVEL, so when the prop is
	# tipped you see the ring tipped with it and the post leaning out of true.
	var u := axis.cross(Vector3.UP)
	if u.length_squared() < 1e-6:
		u = axis.cross(Vector3.RIGHT)
	u = u.normalized()
	var v := axis.cross(u).normalized()
	var centre := base + axis * (POST_LEN * 0.42)
	var pts: Array[Vector3] = []
	for i in RING_SEGS + 1:
		var a := TAU * float(i) / float(RING_SEGS)
		pts.append(centre + (u * cos(a) + v * sin(a)) * RING_R)
	_ring.global_position = Vector3.ZERO
	_ring.visible = true
	ToolConstraint.build_tube(_mesh, pts, RING_TUBE, 4)

	ToolConstraint.make_cord(_post, base, base + axis * POST_LEN, POST_R)
	ToolConstraint.make_cord(_bob, base + axis * POST_LEN,
			base + axis * (POST_LEN + BOB_R * 1.4), BOB_R)
