extends ToolConstraint
class_name RopeLink

## THE ROPE — a slack distance constraint between two points on two props, drawn
## as a real catenary.
##
## §1: "visible constraint renders (ropes sag ...)". §2 hard rule 6: if you can't
## see the state, it doesn't exist. A rope that renders as a straight line
## between two props is indistinguishable from a rigid bar, so the SAG is not
## decoration - it is the only thing that tells you how much rope is left before
## the thing you tied swings.
##
## THE CURVE IS A REAL CATENARY, SOLVED, NOT A PARABOLA OR A SINE. Given the
## endpoints and the rope's length L, the hanging shape satisfies
##
##     sqrt(L^2 - v^2) = 2a * sinh(h / 2a)
##
## for horizontal span h and vertical rise v; `_solve_a()` bisects that for `a`
## (it is monotonically decreasing in a, so bisection is bulletproof), then
##
##     x0 = h/2 - a * atanh(v / L)
##     y(x) = a * (cosh((x - x0)/a) - cosh(x0/a))
##
## places the low point correctly for unequal endpoint heights. A parabola is
## visibly wrong at the slack lengths a sandbox uses, and it puts the low point
## in the wrong place whenever the two ends are at different heights, which they
## almost always are.
##
## THE PHYSICS IS AN INEQUALITY, WHICH IS WHY IT IS NOT A JOINT. A rope does
## nothing at all until it is straight and then becomes inextensible - Godot has
## no distance joint, and the nearest thing (a 6DOF with linear limits) is a BOX
## in the joint's frame, not a sphere, so it would catch the load on a face
## instead of at a radius. This solves the one-sided constraint directly:
## `ITERATIONS` sequential impulses per physics frame along the rope, clamped so
## the rope can only ever PULL, with a Baumgarte bias that removes the stretch
## that a frame of gravity put in.
##
## The effective mass used for the impulse ignores the rotational term (it uses
## 1/ma + 1/mb rather than the full arm term). That UNDER-estimates the impulse
## the constraint needs, never over-estimates it, so the solve converges from
## below and cannot overshoot into a bounce; the iterations make up the rest.
##
## THE ITERATIONS TRACK THE VELOCITY THEY ARE CHANGING, and getting that wrong
## is what a sequential-impulse solver written against Godot's API looks like
## when it fails. `RigidBody3D.apply_impulse()` does not change
## `linear_velocity` - it accumulates into the NEXT integration step - so a loop
## that re-reads `linear_velocity` each iteration computes the SAME correction
## six times and applies six of them. Measured, before the fix: a 75 kg crate on
## a 3.06 m rope was flung to a 20.47 m span and fell 12 m THROUGH the plaza
## while the rope "held" it, because each frame pumped in six times the energy it
## needed and the thing resonated. The loop now carries its own `va`/`vb` and
## subtracts what it has already asked for; iteration two then finds the
## constraint satisfied and breaks, which is exactly what it should do for a
## single constraint.
##
## Ends attached to a frozen prop or to a welded member resolve to whatever the
## solver actually simulates (WeldLink.root_of) and a frozen end is treated as
## infinite mass, which is what makes "tie a crate to a frozen crate" behave.

const RADIUS := 0.022                  ## drawn cable radius, metres
const SEGMENTS := 20                   ## curve samples
const SIDES := 5                       ## radial segments of the drawn tube
const ITERATIONS := 6                  ## impulse iterations per physics frame
const BETA := 0.35                     ## Baumgarte: fraction of stretch removed per frame
const SLOP := 0.004                    ## metres of stretch left alone, stops jitter
## After the velocity solve, the residual stretch is projected out directly.
## WHY BOTH: a velocity constraint alone cannot stop the stretch that happens
## INSIDE the frame it first engages - the crate is under the length at the start
## of the step and over it at the end - and it is always one frame behind any
## force applied after it, which the Grip Beam's spring is. Measured with the
## velocity solve alone: 0.187 m of stretch when a 75 kg crate came onto the rope,
## and 0.726 m while the beam hauled on it, i.e. a visibly elastic rope. The
## projection moves the ends apart-weighted by inverse mass, changing position and
## not velocity, so it removes the picture of stretch without adding energy.
## 1.0: the residual is removed completely every frame. Under-relaxing it (0.8
## was tried) leaves a geometric series of leftovers that the Grip Beam's spring
## tops back up every frame, and the rope settles at a visible 0.167 m of stretch
## while it is hauled on. Full projection is stable here because the velocity
## constraint above is speculative and has almost always already prevented the
## stretch - the projection is a backstop for the one thing the velocity solve
## cannot see, which is a force applied to the prop AFTER this node has run.
const POS_CORRECT := 1.0               ## fraction of residual stretch projected out
const MAX_CORRECT := 0.25              ## metres per frame, so a correction never teleports
## Blow-up guard only. It has to clear what a heavy prop legitimately needs: a
## 760 kg wedge arriving at 12 m/s asks for 9,000 N*s in one frame, so anything
## near the old 4,000 would silently make the rope stretchy for exactly the props
## a player most wants to hang off something.
const MAX_IMPULSE := 30000.0           ## N*s

static var _mat: Material = preload("res://assets/materials/mat_rope.tres")

var local_a := Vector3.ZERO            ## attach point in body_a's frame
var local_b := Vector3.ZERO
var length := 1.0                      ## the rope's own length, metres

var _mesh: ImmediateMesh
var _mi: MeshInstance3D
var _a_cache := 1.0                    ## last solved catenary parameter
var _taut := false


static func tie(a: RigidBody3D, pa: Vector3, b: RigidBody3D, pb: Vector3,
		slack: float, host: Node) -> RopeLink:
	if a == null or b == null or a == b:
		return null
	if not is_instance_valid(a) or not is_instance_valid(b):
		return null
	var r := RopeLink.new()
	r.kind = "rope"
	r.name = "rope_link"
	r.local_a = a.global_transform.affine_inverse() * pa
	r.local_b = b.global_transform.affine_inverse() * pb
	r.length = maxf(pa.distance_to(pb) + maxf(slack, 0.0), 0.05)
	r.attach(a, b, host)
	return r


func _build() -> void:
	_mesh = ImmediateMesh.new()
	_mi = MeshInstance3D.new()
	_mi.mesh = _mesh
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON   # hard rule 7
	_mi.extra_cull_margin = 16.0
	_mi.top_level = true
	add_child(_mi)
	_redraw()


# =====================================================================
#  world-space ends
# =====================================================================
func point_a() -> Vector3:
	return body_a.global_transform * local_a if ends_alive() else Vector3.ZERO

func point_b() -> Vector3:
	return body_b.global_transform * local_b if ends_alive() else Vector3.ZERO

func span() -> float:
	return point_a().distance_to(point_b())

## True while the rope is carrying load rather than hanging.
func is_taut() -> bool:
	return _taut

## Sample the DRAWN curve, t in 0..1. A scenario reads this to prove the rope
## sags: point_on_rope(0.5).y must be below the midpoint of the straight chord.
func point_on_rope(t: float) -> Vector3:
	return _curve_point(point_a(), point_b(), clampf(t, 0.0, 1.0))


# =====================================================================
#  the constraint
# =====================================================================
func _physics_process(delta: float) -> void:
	if not ends_alive():
		break_now()
		return
	var ra := WeldLink.root_of(body_a)
	var rb := WeldLink.root_of(body_b)
	if ra == null or rb == null:
		return
	var inv_ma := _inv_mass(ra)
	var inv_mb := _inv_mass(rb)
	var k := inv_ma + inv_mb
	_taut = false
	if k <= 0.0:
		return
	# The velocities we are steering, carried across the iterations because
	# apply_impulse() will not show up in linear_velocity until the next step.
	var va := Vector3.ZERO if ra.freeze else ra.linear_velocity
	var vb := Vector3.ZERO if rb.freeze else rb.linear_velocity
	for i in ITERATIONS:
		var pa := point_a()
		var pb := point_b()
		var d := pb - pa
		var dist := d.length()
		if dist < 1e-5:
			break
		var n := d / dist
		# SPECULATIVE, NOT REACTIVE. The constraint is on where the ends will be
		# at the END of this step, not where they are now: the fastest the ends
		# may separate is the speed that exactly uses up the slack that is left.
		# A rope that waits until it is already over-extended has to give back
		# one frame of travel first, which at 8 m/s is 13 cm of visible stretch.
		var gap := length + SLOP - dist       # + = slack left, - = over-extended
		var allow: float = (gap if gap > 0.0 else gap * BETA) / delta
		var vpa := va + _spin_at(ra, pa)
		var vpb := vb + _spin_at(rb, pb)
		var vrel := (vpb - vpa).dot(n)        # > 0 = separating
		if vrel <= allow + 1e-6:
			break                             # slack, or already held
		_taut = true
		var lam := clampf(-(vrel - allow) / k, -MAX_IMPULSE, 0.0)
		if lam >= -1e-6:
			break
		var j := n * lam                      # a rope pulls; it never pushes
		if inv_mb > 0.0:
			rb.apply_impulse(j, pb - rb.global_position)
			vb += j * inv_mb
		if inv_ma > 0.0:
			ra.apply_impulse(-j, pa - ra.global_position)
			va -= j * inv_ma

	# ...and project the residual out of the POSITIONS. See POS_CORRECT.
	var pa2 := point_a()
	var pb2 := point_b()
	var d2 := pb2 - pa2
	var dist2 := d2.length()
	var excess := dist2 - length - SLOP
	if excess > 0.0 and dist2 > 1e-5:
		_taut = true
		var corr := (d2 / dist2) * minf(excess * POS_CORRECT, MAX_CORRECT) / k
		if inv_mb > 0.0:
			rb.global_position -= corr * inv_mb
		if inv_ma > 0.0:
			ra.global_position += corr * inv_ma


static func _inv_mass(b: RigidBody3D) -> float:
	if b == null or b.freeze or b.mass <= 0.0:
		return 0.0
	return 1.0 / b.mass


## The spin contribution at a point. The linear half is tracked by the solver
## loop; the angular half is read live, because the impulses this constraint
## applies are deliberately treated as central for the effective-mass estimate.
static func _spin_at(b: RigidBody3D, p: Vector3) -> Vector3:
	if b == null or b.freeze:
		return Vector3.ZERO
	return b.angular_velocity.cross(p - b.global_position)


# =====================================================================
#  the catenary
# =====================================================================
## Solve sqrt(L^2 - v^2) = 2a sinh(h / 2a) for a. Monotonically decreasing in a,
## so bisection converges from any bracket and cannot be thrown by a bad guess.
static func _solve_a(h: float, v: float, l: float) -> float:
	var target := sqrt(maxf(l * l - v * v, 0.0))
	if target <= h or h <= 1e-6:
		return 1e6
	var lo := 1e-4
	var hi := 1e4
	for i in 48:
		var mid := (lo + hi) * 0.5
		var u := h / (2.0 * mid)
		# sinh overflows long before the bracket needs it; anything past this is
		# "far too much rope for this a", which is the same branch.
		var f: float = 1e30 if u > 30.0 else 2.0 * mid * sinh(u)
		if f > target:
			lo = mid
		else:
			hi = mid
	return (lo + hi) * 0.5


func _curve_point(pa: Vector3, pb: Vector3, t: float) -> Vector3:
	return curve_sample(pa, pb, length, _a_cache, t)


## THE CURVE, AS A PURE FUNCTION OF ITS FOUR NUMBERS. Split out of
## `_curve_point()` unchanged so that a link which hangs MORE THAN ONE leg of the
## same rope — the Pulley, whose two legs share one length over a sheave — draws
## the same catenary this file solves instead of a second copy of it. Feed it the
## endpoints, the leg's own length and the `a` that `_solve_a()` returned for
## that leg. Nothing about the rope's own drawing changed: `_curve_point()` is
## now one line into here.
static func curve_sample(pa: Vector3, pb: Vector3, length: float, a: float,
		t: float) -> Vector3:
	var chord := pb - pa
	var flat := Vector3(chord.x, 0.0, chord.z)
	var h := flat.length()
	var v := chord.y
	var straight := chord.length()
	if length <= straight + 1e-4:
		return pa + chord * t                       # taut: a straight line IS the shape
	if h < 0.02:
		# Ends stacked vertically: the rope folds back on itself. A catenary is
		# degenerate here (a -> 0), so draw the fold it actually makes.
		var drop := (length - absf(v)) * 0.5
		var low := minf(pa.y, pb.y) - drop
		var bottom := Vector3((pa.x + pb.x) * 0.5, low, (pa.z + pb.z) * 0.5)
		return pa.lerp(bottom, t * 2.0) if t < 0.5 else bottom.lerp(pb, (t - 0.5) * 2.0)
	var dir := flat / h
	var x := t * h
	var x0 := h * 0.5 - a * atanh(clampf(v / length, -0.999999, 0.999999))
	var y := a * (cosh((x - x0) / a) - cosh(x0 / a))
	return pa + dir * x + Vector3(0.0, y, 0.0)


func _process(_delta: float) -> void:
	if not ends_alive():
		return
	_redraw()


func _redraw() -> void:
	if _mesh == null or not ends_alive():
		return
	var pa := point_a()
	var pb := point_b()
	var chord := pb - pa
	var flat := Vector3(chord.x, 0.0, chord.z)
	_a_cache = _solve_a(flat.length(), chord.y, length)

	var pts: Array[Vector3] = []
	for i in SEGMENTS + 1:
		pts.append(_curve_point(pa, pb, float(i) / float(SEGMENTS)))

	_mesh.clear_surfaces()
	_mi.global_position = Vector3.ZERO
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SEGMENTS:
		var p0 := pts[i]
		var p1 := pts[i + 1]
		var axis := p1 - p0
		if axis.length() < 1e-6:
			continue
		axis = axis.normalized()
		var u := axis.cross(Vector3.UP)
		if u.length_squared() < 1e-6:
			u = axis.cross(Vector3.RIGHT)
		u = u.normalized()
		var w := u.cross(axis).normalized()
		for s in SIDES:
			var a0 := TAU * float(s) / float(SIDES)
			var a1 := TAU * float(s + 1) / float(SIDES)
			var n0 := u * cos(a0) + w * sin(a0)
			var n1 := u * cos(a1) + w * sin(a1)
			var q0 := p0 + n0 * RADIUS
			var q1 := p0 + n1 * RADIUS
			var q2 := p1 + n1 * RADIUS
			var q3 := p1 + n0 * RADIUS
			_mesh.surface_set_normal(n0); _mesh.surface_add_vertex(q0)
			_mesh.surface_set_normal(n1); _mesh.surface_add_vertex(q1)
			_mesh.surface_set_normal(n1); _mesh.surface_add_vertex(q2)
			_mesh.surface_set_normal(n0); _mesh.surface_add_vertex(q0)
			_mesh.surface_set_normal(n1); _mesh.surface_add_vertex(q2)
			_mesh.surface_set_normal(n0); _mesh.surface_add_vertex(q3)
	_mesh.surface_end()
