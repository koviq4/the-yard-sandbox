extends ToolConstraint
class_name ElasticLink

## THE ELASTIC — a spring between two points on two props, with adjustable
## stiffness and damping, DRAWN AS A COIL THAT REALLY STRETCHES.
##
## §1 asks for "visible constraint renders (ropes sag ... hinges show a pin)" and
## hard rule 6 says a state you cannot see does not exist. A spring's whole
## state is ONE number — how far it is from its rest length — so the picture is
## a helix whose pitch opens and whose coil radius closes as it extends, the way
## a real spring does. Freeze any frame and you can read the load off it.
##
## ---------------------------------------------------------------------------
## WHY IT IS NOT A Generic6DOFJoint3D WITH A SPRING ON ONE AXIS
## ---------------------------------------------------------------------------
## The same argument `weld_link.gd` makes, one level down. Godot's joint springs
## are integrated by the solver against a linear LIMIT in the joint's own frame,
## which is a BOX and not a radius, so a spring between two points that are free
## to swing catches on a face. `rope_link.gd` already had to solve its own
## one-sided distance constraint for exactly that reason. This is the same
## geometry with the inequality removed and a stiffness put in.
##
## ---------------------------------------------------------------------------
## AND WHY IT CANNOT BE A CATAPULT AT ANY SETTING — the whole point of the file
## ---------------------------------------------------------------------------
## An earlier wave shipped a balloon damper that was an energy SOURCE at one end
## of its range (`balloon_link.gd`'s `_damping()` carries the post-mortem: the
## pair flung itself to y = 79 m and y = -73 m in about a second). A spring is
## the classic way to make that mistake twice, because an EXPLICIT spring is
## unstable the moment `omega * dt > 2` and a player is allowed to wind the
## stiffness up and the mass down until it is.
##
## So this does not integrate a force at all. It solves the spring-damper
## IMPLICITLY, once per physics step, as a single impulse along the line — the
## standard soft-constraint form (backward Euler on the relative coordinate):
##
##     k_eff = 1/ma + 1/mb                (the pair's inverse reduced mass)
##     C     = |pb - pa| - rest           (extension, metres)
##     gamma = dt * (k*dt + c)
##     J     = -(dt*k*C + gamma*v_rel) / (1 + gamma*k_eff)
##
## Two things fall out of that algebra and both are asserted in
## `tests/scenarios/tool_elastic.gd` rather than believed:
##
##   1. **IT CANNOT DIVERGE FOR ANY k >= 0, c >= 0, dt > 0.** With C held, the
##      homogeneous map is `v -> v / (1 + gamma*k_eff)`, whose multiplier is
##      strictly inside the unit circle for every positive gamma — backward
##      Euler on a passive spring-damper is A-stable, so the numerical scheme
##      REMOVES energy at every setting instead of adding it. There is no
##      stability clamp in this file because there is nothing to clamp.
##   2. **THE STATICS ARE STILL EXACTLY HOOKE'S LAW.** At rest (`v_rel = 0`) the
##      impulse is `-dt*k*C / (1 + dt^2*k*k_eff)`, i.e. a force of `-k*C` up to a
##      term of order `dt^2*k/m`, so a crate hung on a 3,000 N/m elastic settles
##      at `m*g/k` and the scenario measures the extension against that
##      arithmetic at three stiffnesses.
##
## THE DAMPING SETTING IS A RATIO, NOT A COEFFICIENT, and that is the other half
## of `hover_link.gd`'s lesson ("size the force against the mass it is actually
## applied to"). `c = 2*zeta*sqrt(k*mu)` with `mu = 1/k_eff` the pair's reduced
## mass, so `zeta = 1` is critical damping for THIS pair — a 3 kg plank and a
## 760 kg ramp on the same setting both settle in the same number of cycles,
## and a number a player winds has the same meaning on every prop in the yard.
##
## Ends attached to a frozen prop or to a welded member resolve through
## `WeldLink.root_of()` and a frozen end is infinite mass, exactly as the rope
## does — "hang a crate off a frozen crate" is the case this tool is for.

const KIND := "elastic"

## The drawn coil. RADIUS is the helix's radius at rest; WIRE is the tube the
## helix is swept as. Nine turns is enough that the pitch change is legible at
## the ten-metre distance a builder stands at and few enough that the mesh is
## 9 * 12 * 4 = 432 triangles.
const TURNS := 9
const SEG_PER_TURN := 12
const SIDES := 4
const RADIUS := 0.075
const WIRE := 0.020
## How far the coil radius is allowed to move as the spring works. A real spring
## conserves wire length, so it necks as it extends; clamping keeps a spring
## squashed to nothing from turning inside out.
const R_MIN := 0.40
const R_MAX := 1.35
## The end caps: a short collar at each anchor so the coil reads as a fitted
## part and not as a floating spiral.
const CAP_R := 0.038
const CAP_LEN := 0.055

## Blow-up guard ONLY, and it is asserted never to engage (see the scenario's
## section B). The scheme above cannot diverge; this is here so that a future
## edit that replaces the solver cannot quietly become a catapult either.
const MAX_FORCE := 400000.0            ## newtons

## =====================================================================
##  THE SETTINGS, SET AGAINST THE LIBRARY (see tests/scenarios/tool_defaults.gd)
## =====================================================================
## `prop_crate_wood` is 74.83 kg, which is what a new player hangs on the first
## elastic they make. A spring that holds it with **0.25 m of stretch** is
## unmistakably a spring — you can see the coil open — and still holds the crate
## up rather than letting it sit on the floor. That is `m*g/0.25 = 2,934 N/m`,
## so the default is 3,000 and `tool_defaults` asserts the SAG rather than the
## number, which re-checks this constant if the crate's mass ever moves.
const STIFF_MIN := 200.0               ## N/m
const STIFF_MAX := 12000.0
const STIFF_STEP := 200.0
const STIFF_DEFAULT := 3000.0

## Zeta. 0.0 is a genuinely undamped spring and is IN the range on purpose: the
## scenario proves the solver does not grow it, which is the claim this tool has
## to earn. 0.35 is the default because it is bouncy enough to read as elastic
## and settles inside a couple of seconds.
const DAMP_MIN := 0.0
const DAMP_MAX := 2.0
const DAMP_STEP := 0.05
const DAMP_DEFAULT := 0.35

static var _mat: Material = preload("res://assets/materials/mat_prop_metal.tres")

var local_a := Vector3.ZERO            ## attach point in body_a's frame
var local_b := Vector3.ZERO
var rest := 1.0                        ## the spring's free length, metres
var stiffness := STIFF_DEFAULT         ## N/m
var damping := DAMP_DEFAULT            ## zeta, dimensionless

## Live readouts — what was ACTUALLY applied on the last physics step, so the
## picture, the HUD and the scenario all read one quantity.
var last_force := 0.0                  ## newtons, + = pulling the ends together
var last_extension := 0.0              ## metres, + = stretched
var last_clipped := false

var _mesh: ImmediateMesh
var _mi: MeshInstance3D
var _cap_a: MeshInstance3D
var _cap_b: MeshInstance3D


static func stretch(a: RigidBody3D, pa: Vector3, b: RigidBody3D, pb: Vector3,
		k: float, zeta: float, host: Node) -> ElasticLink:
	if a == null or b == null or a == b:
		return null
	if not is_instance_valid(a) or not is_instance_valid(b):
		return null
	var e := ElasticLink.new()
	e.kind = KIND
	e.name = "elastic_link"
	e.local_a = a.global_transform.affine_inverse() * pa
	e.local_b = b.global_transform.affine_inverse() * pb
	e.rest = maxf(pa.distance_to(pb), 0.05)
	e.stiffness = clampf(k, STIFF_MIN, STIFF_MAX)
	e.damping = clampf(zeta, DAMP_MIN, DAMP_MAX)
	e.attach(a, b, host)
	return e


func _build() -> void:
	_mesh = ImmediateMesh.new()
	_mi = MeshInstance3D.new()
	_mi.name = "coil"
	_mi.mesh = _mesh
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON   # hard rule 7
	_mi.extra_cull_margin = 16.0
	_mi.top_level = true
	add_child(_mi)
	_cap_a = _make_cap("cap_a")
	_cap_b = _make_cap("cap_b")
	_redraw()


func _make_cap(n: String) -> MeshInstance3D:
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
	cyl.radial_segments = 8
	cyl.rings = 0
	mi.mesh = cyl
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.top_level = true
	add_child(mi)
	return mi


# =====================================================================
#  world-space ends
# =====================================================================
func point_a() -> Vector3:
	return body_a.global_transform * local_a if ends_alive() else Vector3.ZERO

func point_b() -> Vector3:
	return body_b.global_transform * local_b if ends_alive() else Vector3.ZERO

func span() -> float:
	return point_a().distance_to(point_b())

## Metres from the free length. Positive = stretched, negative = compressed.
func extension() -> float:
	return span() - rest

## The force the last step actually applied, newtons.
func force_newtons() -> float:
	return last_force

## Hooke's own answer for the current geometry, which is what the scenario
## compares the measured force against.
func hooke_force() -> float:
	return stiffness * extension()

func is_stretched() -> bool:
	return extension() > 0.0

## The damping COEFFICIENT this pair is running at right now, N*s/m. `zeta` is a
## ratio; this is what it means for the two bodies actually on the ends.
func damping_coefficient() -> float:
	var mu := reduced_mass()
	if mu <= 0.0:
		return 0.0
	return 2.0 * damping * sqrt(maxf(stiffness, 0.0) * mu)


## The pair's reduced mass, kg — 0 if neither end can move.
func reduced_mass() -> float:
	var k := _k_eff()
	return 0.0 if k <= 0.0 else 1.0 / k


## The undamped natural frequency of the pair, rad/s. Reported rather than used:
## the solver is unconditionally stable, so this is a description of the spring
## and not a stability budget.
func omega() -> float:
	var mu := reduced_mass()
	return 0.0 if mu <= 0.0 else sqrt(stiffness / mu)


func _k_eff() -> float:
	var ra := WeldLink.root_of(body_a)
	var rb := WeldLink.root_of(body_b)
	return _inv_mass(ra) + _inv_mass(rb)


static func _inv_mass(b: RigidBody3D) -> float:
	if b == null or not is_instance_valid(b) or b.freeze or b.mass <= 0.0:
		return 0.0
	return 1.0 / b.mass


static func _spin_at(b: RigidBody3D, p: Vector3) -> Vector3:
	if b == null or b.freeze:
		return Vector3.ZERO
	return b.angular_velocity.cross(p - b.global_position)


## The acceleration this body is ABOUT to be integrated with — the world's g,
## the body's own `gravity_scale` and any gravity area it is standing in, read
## off the server rather than assumed, so a slot loaded on the moon
## (`world_gravity.gd`) is right without this file being told.
static func _grav(b: RigidBody3D) -> Vector3:
	var st := PhysicsServer3D.body_get_direct_state(b.get_rid())
	return Vector3.ZERO if st == null else st.total_gravity


# =====================================================================
#  the constraint — one implicit impulse a step. See the header.
# =====================================================================
func _physics_process(delta: float) -> void:
	if not ends_alive():
		break_now()
		return
	if delta <= 0.0:
		return
	var ra := WeldLink.root_of(body_a)
	var rb := WeldLink.root_of(body_b)
	if ra == null or rb == null:
		return
	var inv_ma := _inv_mass(ra)
	var inv_mb := _inv_mass(rb)
	var k_eff := inv_ma + inv_mb
	last_extension = extension()
	if k_eff <= 0.0:
		last_force = 0.0
		return

	var pa := point_a()
	var pb := point_b()
	var d := pb - pa
	var dist := d.length()
	if dist < 1e-5:
		last_force = 0.0
		return
	var n := d / dist
	var c_err := dist - rest

	# The relative speed along the line, spin included, so a spring on the corner
	# of a tumbling crate is damped against the motion of THAT CORNER — and
	# PREDICTED THROUGH THIS STEP'S GRAVITY, which is not a refinement but the
	# difference between Hooke's law and something that only looks like it.
	#
	# Backward Euler solves for `v` at the END of the step, and the end-of-step
	# velocity contains this step's external acceleration. `_physics_process()`
	# runs BEFORE the server integrates, so `linear_velocity` is the velocity at
	# the end of the LAST step; feeding that in unadjusted drops the `dt*g` term
	# out of the algebra and leaves a static offset of `(1 + gamma/m)`. That is
	# not a rounding error and it is not constant: at the shipped 3,000 N/m and
	# a 74.83 kg crate it is **+8.5% of sag at zeta = 0.35 and +23% at zeta = 1**,
	# so WINDING THE DAMPING WOULD MOVE THE RESTING HEIGHT of everything hung on
	# an elastic. With the prediction in, the equilibrium is `k*x = m*g` exactly
	# and the damping setting cannot touch it — which is what the scenario
	# measures at three stiffnesses and across the whole damping range.
	var va := (Vector3.ZERO if ra.freeze else ra.linear_velocity + _grav(ra) * delta) \
			+ _spin_at(ra, pa)
	var vb := (Vector3.ZERO if rb.freeze else rb.linear_velocity + _grav(rb) * delta) \
			+ _spin_at(rb, pb)
	var v_rel := (vb - va).dot(n)                  # > 0 = separating

	var c := 2.0 * damping * sqrt(maxf(stiffness, 0.0) / maxf(k_eff, 1e-9))
	var gamma := delta * (stiffness * delta + c)
	var j := -(delta * stiffness * c_err + gamma * v_rel) / (1.0 + gamma * k_eff)

	var cap := MAX_FORCE * delta
	last_clipped = absf(j) > cap
	j = clampf(j, -cap, cap)
	last_force = -j / delta                        # + = pulling the ends together

	if absf(j) < 1e-9:
		return
	var imp := n * j
	# A SPRING MUST NOT BE PARKED BY THE ISLAND HEURISTIC, the same note
	# hover_link.gd carries: a body the solver put to sleep never integrates the
	# impulse, so a stretched elastic would silently stop pulling.
	if inv_mb > 0.0:
		rb.sleeping = false
		rb.apply_impulse(imp, pb - rb.global_position)
	if inv_ma > 0.0:
		ra.sleeping = false
		ra.apply_impulse(-imp, pa - ra.global_position)


# =====================================================================
#  the picture — a helix that opens as it stretches (hard rule 6)
# =====================================================================
func _process(_delta: float) -> void:
	if not ends_alive():
		return
	_redraw()


## Sample the DRAWN helix, t in 0..1, so a scenario reads the picture rather
## than trusting the code that made it.
func point_on_coil(t: float) -> Vector3:
	var pa := point_a()
	var pb := point_b()
	var axis := pb - pa
	var len := axis.length()
	if len < 1e-5:
		return pa
	return _helix(pa, axis / len, len, coil_radius(), clampf(t, 0.0, 1.0))


## How wide the drawn coil is right now. A real spring necks as it extends, so
## this is the readable half of the state: `radius * span` is very nearly
## constant over the working range.
func coil_radius() -> float:
	var s := span()
	if s < 1e-5:
		return RADIUS * R_MAX
	return RADIUS * clampf(rest / s, R_MIN, R_MAX)


func _helix(base: Vector3, axis: Vector3, len: float, r: float, t: float) -> Vector3:
	var u := axis.cross(Vector3.UP)
	if u.length_squared() < 1e-6:
		u = axis.cross(Vector3.RIGHT)
	u = u.normalized()
	var w := u.cross(axis).normalized()
	# The coil proper occupies the middle of the span; the two end caps take the
	# rest, so the helix never sprouts out of the middle of a prop.
	var lead: float = minf(CAP_LEN * 1.4, len * 0.16)
	var body_len := maxf(len - lead * 2.0, 1e-4)
	var a := TAU * float(TURNS) * t
	return base + axis * (lead + body_len * t) + (u * cos(a) + w * sin(a)) * r


func _redraw() -> void:
	if _mesh == null or not ends_alive():
		return
	var pa := point_a()
	var pb := point_b()
	var axis := pb - pa
	var len := axis.length()
	if len < 1e-4:
		_mi.visible = false
		return
	_mi.visible = true
	var dir := axis / len
	var r := coil_radius()

	var steps := TURNS * SEG_PER_TURN
	var pts: Array[Vector3] = []
	for i in steps + 1:
		pts.append(_helix(pa, dir, len, r, float(i) / float(steps)))

	_mi.global_position = Vector3.ZERO
	ToolConstraint.build_tube(_mesh, pts, WIRE, SIDES)

	var lead: float = minf(CAP_LEN * 1.4, len * 0.16)
	ToolConstraint.make_cord(_cap_a, pa, pa + dir * lead, CAP_R)
	ToolConstraint.make_cord(_cap_b, pb - dir * lead, pb, CAP_R)


## Is the coil really on the screen? Asked by the scenario rather than assumed,
## the same way `AxisLink.pin_visible()` is.
func coil_visible() -> bool:
	return _mi != null and _mi.is_inside_tree() and _mi.visible
