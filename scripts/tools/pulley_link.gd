extends ToolConstraint
class_name PulleyLink

## THE PULLEY — one rope of fixed length, running from prop A up over a fixed
## sheave and back down to prop B. Whatever one end gains, the other loses:
##
##     |pa - P| + |pb - P|  <=  L
##
## That single inequality IS the machine. Hang a heavy crate on one end and a
## light one on the other and the heavy one goes down while the light one goes
## up, at the same speed, without anything in this file knowing which is which.
##
## ---------------------------------------------------------------------------
## THE SHEAVE IS A FIXED POINT IN THE WORLD, deliberately
## ---------------------------------------------------------------------------
## The middle click picks it, off whatever the crosshair is on — the underside of
## a gantry you built, a beam in the white building, the top of a frozen crate.
## It is then a WORLD coordinate and stays there even if the thing you clicked is
## carried away, which is what "over a fixed point" means and is the only version
## that survives a save file honestly (one Vector3, rebased by
## `SandboxState.rebase()` like a hinge's pivot, no third body to serialise).
##
## THE COST, stated rather than hidden: a pulley hung off a moving crane does not
## follow the crane. If you want that, weld the crane to the world — freezing the
## prop you hang it from is the gesture this game already has for "this is
## structure now".
##
## ---------------------------------------------------------------------------
## THE SOLVER IS THE ROPE'S, WITH ONE JACOBIAN CHANGED
## ---------------------------------------------------------------------------
## `rope_link.gd` explains at length why a rope here is a sequential-impulse
## inequality and not a joint, why the iterations have to carry their own copy of
## the velocities (`apply_impulse()` does not move `linear_velocity` until the
## next step), and why a speculative bound beats a reactive one. All of that is
## true here and is reproduced with the one difference that matters: the
## constraint gradient is TWO unit vectors, `na = (pa - P)/|pa - P|` and
## `nb = (pb - P)/|pb - P|`, both pointing from the sheave DOWN each leg. So
##
##     Cdot   = va . na + vb . nb            (how fast the total rope is growing)
##     k_eff  = 1/ma + 1/mb                  (both gradients are unit vectors)
##     lambda = -(Cdot - allow) / k_eff      applied as lambda*na to A and
##                                           lambda*nb to B, i.e. both ends are
##                                           pulled TOWARD the sheave
##
## `lambda` is clamped to be non-positive, because a rope over a wheel can only
## ever pull the two ends up towards it; it cannot push either end away. The
## residual is then projected out of the POSITIONS, exactly as the rope does, for
## the reason `rope_link.gd`'s POS_CORRECT block gives — a velocity constraint
## cannot undo stretch that happened inside the frame it first engaged, and it is
## always one frame behind the Grip Beam's spring.
##
## The sheave is frictionless and massless and the rope is weightless. A real
## pulley's mechanical advantage comes from how many rope legs carry the load;
## this is a single-leg pulley, i.e. a direction changer with a 1:1 ratio, which
## is the machine "one prop rising lowers another" describes.
##
## §1 asks for a picture: the wheel is drawn (a rim, a hub and a bracket) and the
## two legs are drawn as REAL CATENARIES through `RopeLink.curve_sample()` — the
## same solved curve the Rope tool hangs, so a slack pulley sags and a loaded one
## goes straight and you can see which from across the yard.

const KIND := "pulley"

const ITERATIONS := 6                  ## impulse iterations per physics frame
const BETA := 0.35                     ## Baumgarte: fraction of stretch removed per frame
const SLOP := 0.004                    ## metres of stretch left alone
const POS_CORRECT := 1.0
const MAX_CORRECT := 0.25              ## metres per frame
const MAX_IMPULSE := 30000.0           ## N*s

## The drawn rope, matched to the Rope tool's cable so the two read as the same
## material (hard rule 5).
const ROPE_R := 0.022
const SEGMENTS := 16
const SIDES := 5

## The sheave. Big enough to read as a wheel at ten metres, small enough not to
## swallow the crate it is hung over.
const WHEEL_R := 0.190
const WHEEL_T := 0.055
const HUB_R := 0.055
const HUB_T := 0.085
const BRACKET_LEN := 0.26
const BRACKET_R := 0.032

## Slack, in metres of rope beyond the two straight legs at the moment you make
## it. The Rope tool's own setting has the same name and the same units; this one
## defaults SHORT (0.15 m rather than 1.25 m) because a pulley that is slack is
## not yet a pulley — the whole point is that the two ends are coupled from the
## first frame.
const SLACK_MIN := 0.0
const SLACK_MAX := 6.0
const SLACK_STEP := 0.25
const SLACK_DEFAULT := 0.15

static var _rope_mat: Material = preload("res://assets/materials/mat_rope.tres")
static var _metal: Material = preload("res://assets/materials/mat_prop_metal.tres")

var local_a := Vector3.ZERO            ## the tie point, in body_a's frame
var local_b := Vector3.ZERO
var sheave := Vector3.ZERO             ## the fixed world point the rope runs over
var length := 2.0                      ## total rope, metres

var _mesh: ImmediateMesh
var _mi: MeshInstance3D
var _wheel: MeshInstance3D
var _hub: MeshInstance3D
var _bracket: MeshInstance3D
var _taut := false


static func rig(a: RigidBody3D, pa: Vector3, b: RigidBody3D, pb: Vector3,
		at: Vector3, slack: float, host: Node) -> PulleyLink:
	if a == null or b == null or a == b:
		return null
	if not is_instance_valid(a) or not is_instance_valid(b):
		return null
	var p := PulleyLink.new()
	p.kind = KIND
	p.name = "pulley_link"
	p.sheave = at
	p.local_a = a.global_transform.affine_inverse() * pa
	p.local_b = b.global_transform.affine_inverse() * pb
	p.length = maxf(pa.distance_to(at) + pb.distance_to(at)
			+ maxf(slack, 0.0), 0.10)
	p.attach(a, b, host)
	return p


func _build() -> void:
	_mesh = ImmediateMesh.new()
	_mi = MeshInstance3D.new()
	_mi.name = "rope"
	_mi.mesh = _mesh
	_mi.material_override = _rope_mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON   # hard rule 7
	_mi.extra_cull_margin = 24.0
	_mi.top_level = true
	add_child(_mi)

	_wheel = _disc("wheel")
	_hub = _disc("hub")
	_bracket = _disc("bracket")
	_redraw()


func _disc(n: String) -> MeshInstance3D:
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
	cyl.radial_segments = 16
	cyl.rings = 0
	mi.mesh = cyl
	mi.material_override = _metal
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.top_level = true
	add_child(mi)
	return mi


# =====================================================================
#  the geometry
# =====================================================================
func point_a() -> Vector3:
	return body_a.global_transform * local_a if ends_alive() else Vector3.ZERO

func point_b() -> Vector3:
	return body_b.global_transform * local_b if ends_alive() else Vector3.ZERO

func leg_a() -> float:
	return point_a().distance_to(sheave)

func leg_b() -> float:
	return point_b().distance_to(sheave)

## The whole rope that is currently paid out. The constraint is that this may
## never exceed `length`; the scenario reads it every frame.
func rope_out() -> float:
	return leg_a() + leg_b()

func is_taut() -> bool:
	return _taut

func slack_now() -> float:
	return length - rope_out()

func sheave_position() -> Vector3:
	return sheave

func wheel_visible() -> bool:
	return _wheel != null and _wheel.is_inside_tree() and _wheel.visible


# =====================================================================
#  the constraint
# =====================================================================
func _physics_process(delta: float) -> void:
	if not ends_alive():
		break_now()
		return
	var ra := WeldLink.root_of(body_a)
	var rb := WeldLink.root_of(body_b)
	if ra == null or rb == null or delta <= 0.0:
		return
	var inv_ma := _inv_mass(ra)
	var inv_mb := _inv_mass(rb)
	var k := inv_ma + inv_mb
	_taut = false
	if k <= 0.0:
		return

	# Carried across the iterations: apply_impulse() does not show up in
	# linear_velocity until the next step. See rope_link.gd's header.
	var va := Vector3.ZERO if ra.freeze else ra.linear_velocity
	var vb := Vector3.ZERO if rb.freeze else rb.linear_velocity
	for i in ITERATIONS:
		var pa := point_a()
		var pb := point_b()
		var da := pa - sheave
		var db := pb - sheave
		var la := da.length()
		var lb := db.length()
		if la < 1e-5 or lb < 1e-5:
			break
		var na := da / la
		var nb := db / lb
		var gap := length + SLOP - (la + lb)      # + = rope left, - = over
		var allow: float = (gap if gap > 0.0 else gap * BETA) / delta
		var vpa := va + _spin_at(ra, pa)
		var vpb := vb + _spin_at(rb, pb)
		var cdot := vpa.dot(na) + vpb.dot(nb)     # > 0 = paying rope out
		if cdot <= allow + 1e-6:
			break
		_taut = true
		var lam := clampf(-(cdot - allow) / k, -MAX_IMPULSE, 0.0)
		if lam >= -1e-6:
			break
		if inv_ma > 0.0:
			ra.apply_impulse(na * lam, pa - ra.global_position)
			va += na * lam * inv_ma
		if inv_mb > 0.0:
			rb.apply_impulse(nb * lam, pb - rb.global_position)
			vb += nb * lam * inv_mb

	# ...and project the residual out of the positions (rope_link.gd's argument).
	var qa := point_a()
	var qb := point_b()
	var ea := qa - sheave
	var eb := qb - sheave
	var ma := ea.length()
	var mb := eb.length()
	if ma < 1e-5 or mb < 1e-5:
		return
	var excess := (ma + mb) - length - SLOP
	if excess > 0.0:
		_taut = true
		var corr := minf(excess * POS_CORRECT, MAX_CORRECT) / k
		if inv_ma > 0.0:
			ra.global_position -= (ea / ma) * corr * inv_ma
		if inv_mb > 0.0:
			rb.global_position -= (eb / mb) * corr * inv_mb


static func _inv_mass(b: RigidBody3D) -> float:
	if b == null or not is_instance_valid(b) or b.freeze or b.mass <= 0.0:
		return 0.0
	return 1.0 / b.mass


static func _spin_at(b: RigidBody3D, p: Vector3) -> Vector3:
	if b == null or b.freeze:
		return Vector3.ZERO
	return b.angular_velocity.cross(p - b.global_position)


# =====================================================================
#  the picture — two real catenaries and a wheel (§1, hard rule 6)
# =====================================================================
func _process(_d: float) -> void:
	if not ends_alive():
		return
	_redraw()


## Sample the DRAWN rope. `t` runs 0..1 from prop A, over the sheave at 0.5, to
## prop B, so a scenario can prove the legs sag when there is rope to spare.
func point_on_rope(t: float) -> Vector3:
	var u := clampf(t, 0.0, 1.0)
	var legs := _leg_lengths()
	if u <= 0.5:
		return _sample(point_a(), sheave, legs[0], u * 2.0)
	return _sample(sheave, point_b(), legs[1], (u - 0.5) * 2.0)


## How long each leg of rope is. The rope slides freely over the sheave, so the
## spare length is shared out in proportion to how long each leg already is —
## which is what a rope on a frictionless wheel does, and it means a pulley with
## one short leg and one long one sags mostly on the long one.
func _leg_lengths() -> Array:
	var la := leg_a()
	var lb := leg_b()
	var spare := maxf(length - (la + lb), 0.0)
	var tot := maxf(la + lb, 1e-4)
	return [la + spare * (la / tot), lb + spare * (lb / tot)]


static func _sample(p0: Vector3, p1: Vector3, l: float, t: float) -> Vector3:
	var chord := p1 - p0
	var flat := Vector3(chord.x, 0.0, chord.z)
	var a := RopeLink._solve_a(flat.length(), chord.y, l)
	return RopeLink.curve_sample(p0, p1, l, a, t)


func _redraw() -> void:
	if _mesh == null or not ends_alive():
		return
	var pa := point_a()
	var pb := point_b()
	var legs := _leg_lengths()

	var pts: Array[Vector3] = []
	for i in SEGMENTS + 1:
		pts.append(_sample(pa, sheave, legs[0], float(i) / float(SEGMENTS)))
	for i in range(1, SEGMENTS + 1):
		pts.append(_sample(sheave, pb, legs[1], float(i) / float(SEGMENTS)))
	_mi.global_position = Vector3.ZERO
	_mi.visible = true
	ToolConstraint.build_tube(_mesh, pts, ROPE_R, SIDES)

	# The wheel lies in the plane of the two legs, so the rope really does run in
	# its groove rather than across its face.
	var da := (pa - sheave).normalized()
	var db := (pb - sheave).normalized()
	var spin := da.cross(db)
	if spin.length_squared() < 1e-6:
		spin = da.cross(Vector3.UP)
	if spin.length_squared() < 1e-6:
		spin = Vector3.RIGHT
	spin = spin.normalized()
	ToolConstraint.make_cord(_wheel, sheave - spin * WHEEL_T * 0.5,
			sheave + spin * WHEEL_T * 0.5, WHEEL_R)
	ToolConstraint.make_cord(_hub, sheave - spin * HUB_T * 0.5,
			sheave + spin * HUB_T * 0.5, HUB_R)
	# The bracket hangs the wheel off whatever is above it, opposite the rope.
	var up := -(da + db)
	if up.length_squared() < 1e-6:
		up = Vector3.UP
	up = up.normalized()
	ToolConstraint.make_cord(_bracket, sheave, sheave + up * BRACKET_LEN,
			BRACKET_R)
