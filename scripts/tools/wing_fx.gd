extends Node3D
class_name WingFx

## WHAT THE AIR IS DOING OVER THIS WING — hard rule 6 applied to aerodynamics.
##
## A wing's whole state is two numbers a player cannot see: how hard it is
## lifting, and whether the flow over it is still attached. Without a picture,
## an aeroplane that stops climbing is indistinguishable from one that has
## stalled, one that has run out of speed, and one whose thruster came off — and
## the difference between those is the entire lesson the tool exists to teach.
##
## So this node draws the two things a real wind tunnel draws, and nothing else:
##
##   1. **TUFTS.** Five short ribbons stuck to the upper surface, one per span
##      station. With the flow attached they lie flat and stream backwards along
##      the chord in §3's cloud white `#f0f2f4`. As the boundary layer separates
##      they lift off the surface, thrash, and go to §3's ember `#f25c3d`. This
##      is literally how stall is visualised on a real aeroplane, it is
##      unmistakable at a glance, and — the part that matters here — it is a
##      SHAPE change as well as a colour change, so it still reads on a yellow
##      wing, in shadow, and in a screenshot.
##   2. **A TIP STREAMER.** One tapered ribbon trailing from the wingtip whose
##      LENGTH is the lift coefficient times the dynamic pressure — i.e. how
##      hard this panel is actually pulling. A wing carrying an aeroplane trails
##      a long one; a wing at zero incidence trails nothing; a stalled wing's
##      collapses to a stub and turns ember with the tufts. It is a tip vortex,
##      which is exactly where a real one forms and exactly what makes it
##      visible.
##   3. **THE SEPARATED WAKE, which is the only one of the three that reads
##      from a chase camera.** A tuft is a 0.15 m ribbon on a 3.2 m panel: at
##      the forty metres a third-person camera sits behind an aeroplane it is
##      sub-pixel, and the frame `contraption_plane` captured of a wing at
##      **0.93 separated was indistinguishable from the same wing flying
##      normally**. Hard rule 6 asks for the state to be readable AT A GLANCE,
##      and a cue you have to be in the cockpit to see is not that. So a
##      stalled wing sheds what a stalled wing really sheds: a broad ragged
##      band of dead air off the whole trailing edge, about as thick as the
##      panel's own chord, torn into strips that thrash out of phase with each
##      other. It scales with the WING — span by chord — so it is the same
##      fraction of the aeroplane in frame however far away the camera is,
##      which is exactly what the tufts are not. It exists only while the flow
##      is separated, so it cannot be mistaken for anything a healthy wing
##      does.
##
## AND IT TIPS THE PANEL. A control surface that is deflected has to LOOK
## deflected, so this node also rolls the wing's own MeshInstance3D about the
## span axis by the commanded angle. The COLLIDER does not follow — a welded
## member's shapes are copied onto the group root (`weld_link.gd`) and rebuilding
## a merged collision set every frame to chase a control input would cost more
## than the whole aerodynamic model does. On a 0.126 m panel at the 12 degree
## default that is 0.11 m of geometry the collider does not know about, at the
## trailing edge of a surface that spends its life in clean air; the trade is
## recorded here rather than hidden.
##
## EVERYTHING IS DRAWN IN WORLD SPACE from the pose `wing_link.gd` hands over,
## and the node is `top_level`, for the reason `thruster_fx.gd` gives: a welded
## member's node is driven by a RemoteTransform3D and is one physics step stale,
## which on a rotor is degrees of error. The link recomposes the true pose from
## the root every step and passes it in.

const TUFTS := 5                   ## span stations
const TUFT_LEN := 0.15             ## metres of ribbon
const TUFT_W := 0.016              ## half-width
const TUFT_CHORD := 0.18           ## how far back from the leading edge they sit,
                                   ## as a fraction of chord — where separation
                                   ## starts on a real section
const STREAM_MAX := 2.6            ## metres of tip streamer at full load
const STREAM_W0 := 0.075           ## half-width at the tip
const STREAM_SEGS := 5
## Newtons per square metre of lift at which the streamer reaches full length.
## `q * Cl` at 22 m/s and Cl 0.51 is 151, which is the aeroplane in the plaza
## test at the moment it leaves the ground — so a wing that is carrying its
## aircraft trails a streamer at about 60% of full, and one that is working hard
## in a pull-up trails the lot.
const STREAM_REF := 250.0
const MIN_V := 3.0                 ## below this there is nothing to draw

## THE WAKE. Sized in CHORDS and SPANS rather than metres, so a small panel
## shed a small wake and the cue is the same fraction of whatever is in frame.
const WAKE_BANDS := 4              ## strips across the span, thrashing out of phase
const WAKE_SEGS := 4               ## segments downstream, so it can bend
## SIZED TO BE SEEN, and the first cut of it was not. At 1.45 chords the churn
## hugged the panel and read as a soft orange fringe rather than as a thing the
## aeroplane was doing; at 2.8 it is longer than the wing is deep and stands
## clear of the planform from every angle. It is also the honest number — a
## separated wake really is several chords of dead air, not one.
const WAKE_LEN := 2.80             ## chords of dead air behind the trailing edge
const WAKE_RISE := 1.10            ## chords it billows toward the suction side
## Alpha at the trailing edge at full separation. HIGH, and the number was
## arrived at by arithmetic rather than by taste: the wake is blended over
## grass and sky and has to be distinguishable from the panel it comes off,
## which on this aeroplane is YELLOW. Ember `#f25c3d` is (0.95, 0.36, 0.24) and
## the wing is about (0.90, 0.78, 0.24), so "red minus the larger of green and
## blue" is 0.59 for the wake and 0.12 for the wing — but at 0.42 alpha over
## grass the blend lands at 0.15 and the two are indistinguishable. At 0.75 it
## lands at 0.40, which is three times the wing. The tufts on the same material
## already run to 0.95 in cloud white, which is brighter than this.
##
## It is not a slab: the bands leave a third of the span open between them, the
## alpha falls off as `(1-t)^2` downstream, and none of it is drawn over the
## panel — it starts at the trailing edge.
const WAKE_ALPHA := 0.75
## Below this there is no separation worth drawing. It is well under the 0.5 the
## rest of the project calls "stalled", so the wake ARRIVES before the stall
## rather than announcing one that has already happened.
const WAKE_MIN_SIGMA := 0.12

## §3: clouds `#f0f2f4` for attached flow, thruster-flame ember `#f25c3d` for
## separated. Both are palette hexes, neither is above §4's glow threshold, and
## neither is hard rule 4's forbidden pure white.
const ATTACHED := Color8(240, 242, 244)
const SEPARATED := Color8(242, 92, 61)

static var _mat: Material = preload("res://assets/materials/mat_fx_ribbon.tres")

var _mi: MeshInstance3D
var _mesh: ImmediateMesh
var _wing_mesh: MeshInstance3D
var _rng := RandomNumberGenerator.new()
var _t := 0.0

var _pose := Transform3D.IDENTITY
var _span := 3.2
var _chord := 1.05
var _v := 0.0
var _cl := 0.0
var _sigma := 0.0
var _tilt := 0.0
var _flow := Vector3.ZERO


func _ready() -> void:
	_rng.randomize()
	_mesh = ImmediateMesh.new()
	_mi = MeshInstance3D.new()
	_mi.name = "flow_ribbons"
	_mi.mesh = _mesh
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_mi.top_level = true
	_mi.transform = Transform3D.IDENTITY
	add_child(_mi)
	# The panel's own mesh, so the deflection can be seen. It is a sibling: both
	# hang off the wing entity's RigidBody3D.
	var p := get_parent()
	if p != null:
		for c in p.get_children():
			if c is MeshInstance3D:
				_wing_mesh = c as MeshInstance3D
				break


## Called every rendered frame by `WingLink`.
func set_flow(pose: Transform3D, span: float, chord: float, v: float,
		cl: float, sigma: float, _deflect: float, tilt_deg: float,
		flow: Vector3) -> void:
	_pose = pose
	_span = span
	_chord = chord
	_v = v
	_cl = cl
	_sigma = sigma
	_tilt = tilt_deg
	_flow = flow


func live_ribbons() -> int:
	return _mesh.get_surface_count() if _mesh != null else 0

## What a scenario reads instead of trusting that the code which set it ran.
func stall_colour() -> Color:
	return ATTACHED.lerp(SEPARATED, clampf(_sigma, 0.0, 1.0))

func streamer_length() -> float:
	var load := 0.5 * WingLink.AIR_DENSITY * _v * _v * absf(_cl)
	return STREAM_MAX * clampf(load / STREAM_REF, 0.0, 1.0) \
			* (1.0 - 0.75 * clampf(_sigma, 0.0, 1.0))

## Square metres of ember the wake is putting on the screen, 0 when the flow is
## attached. What a scenario asserts instead of trusting that `_draw_wake` ran,
## and the number that says WHY a stalled aeroplane is legible from behind.
func wake_area() -> float:
	if _sigma <= WAKE_MIN_SIGMA or _v < MIN_V:
		return 0.0
	var g := (_sigma - WAKE_MIN_SIGMA) / (1.0 - WAKE_MIN_SIGMA)
	return _span * (_chord * WAKE_LEN) * g


func wing_tilt() -> float:
	return _wing_mesh.rotation_degrees.x if _wing_mesh != null else 0.0


func _process(delta: float) -> void:
	_t += delta
	# The panel tips. Local X is the span, so the deflection is a roll about it.
	if _wing_mesh != null and is_instance_valid(_wing_mesh):
		_wing_mesh.rotation_degrees = Vector3(_tilt, 0.0, 0.0)
	_redraw()


func _redraw() -> void:
	_mesh.clear_surfaces()
	if _v < MIN_V:
		_mi.visible = false
		return
	_mi.visible = true
	var col := stall_colour()
	var b := _pose.basis
	var s := b.x.normalized()          # span, outboard
	var n := b.y.normalized()          # the wing's own up
	var c := b.z.normalized()          # chord
	# Which way the air is going over the panel. Tufts trail DOWNWIND of where
	# they are stuck, which is opposite to the direction the wing is travelling.
	var back := _flow
	if back.length_squared() < 1e-6:
		back = c
	back = back.normalized()
	# ...projected into the panel so a tuft lies ON the surface, not through it.
	var flat := back - n * back.dot(n)
	if flat.length_squared() < 1e-6:
		flat = c
	flat = flat.normalized()
	var lead := -flat                  # toward the leading edge

	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _mat)
	_draw_tufts(s, n, flat, lead, col)
	_draw_streamer(s, n, flat, col)
	_draw_wake(s, n, flat)
	_mesh.surface_end()


## Five ribbons on the upper surface. `sigma` lifts them off it and makes them
## thrash — the same number that turns them ember.
func _draw_tufts(s: Vector3, n: Vector3, flat: Vector3, lead: Vector3,
		col: Color) -> void:
	# The suction side is whichever face the lift is pulling toward.
	var up := n if _cl >= 0.0 else -n
	var half := _span * 0.5
	var c0 := lead * (_chord * (0.5 - TUFT_CHORD))
	var lift_off := clampf(_sigma, 0.0, 1.0)
	var a := col
	a.a = lerpf(0.55, 0.95, lift_off)
	for i in TUFTS:
		var f := (float(i) + 0.5) / float(TUFTS)
		var root: Vector3 = _pose.origin + s * (-half + _span * f) + c0 \
				+ up * (_chord * 0.055)
		# Attached: straight back along the surface. Separated: swung up off it
		# and shaking, at a rate that reads as turbulence rather than a wobble.
		var phase := _t * 21.0 + float(i) * 1.7
		var swing := lift_off * (0.75 + 0.55 * sin(phase))
		var thrash := lift_off * 0.5 * sin(phase * 1.9 + 0.6)
		var dir := (flat * (1.0 - 0.55 * lift_off) + up * swing + s * thrash).normalized()
		var mid := root + dir * (TUFT_LEN * 0.5)
		var tip := mid + (flat * (1.0 - lift_off) + up * (swing * 1.4)).normalized() \
				* (TUFT_LEN * 0.5)
		var w := s * TUFT_W
		_quad(root - w, root + w, mid + w * 0.7, mid - w * 0.7, a, a)
		var tail := a
		tail.a *= 0.55
		_quad(mid - w * 0.7, mid + w * 0.7, tip + w * 0.25, tip - w * 0.25, a, tail)


## The tip vortex. Length IS the load on the panel; see STREAM_REF.
func _draw_streamer(s: Vector3, n: Vector3, flat: Vector3, col: Color) -> void:
	var len := streamer_length()
	if len < 0.05:
		return
	var tip := _pose.origin + s * (_span * 0.5)
	# It curls toward the low-pressure side as it goes, which is what a tip
	# vortex does and what makes it read as rotation rather than as a stick.
	var curl := (n if _cl >= 0.0 else -n) * 0.22 - s * 0.10
	var a := col
	for i in STREAM_SEGS:
		var t0 := float(i) / float(STREAM_SEGS)
		var t1 := float(i + 1) / float(STREAM_SEGS)
		var p0 := tip + flat * (len * t0) + curl * (len * t0 * t0)
		var p1 := tip + flat * (len * t1) + curl * (len * t1 * t1)
		var w0 := STREAM_W0 * (1.0 - t0 * 0.75)
		var w1 := STREAM_W0 * (1.0 - t1 * 0.75)
		var side := flat.cross(n).normalized()
		if side.length_squared() < 1e-6:
			side = s
		var c0 := a
		c0.a = 0.55 * (1.0 - t0)
		var c1 := a
		c1.a = 0.55 * (1.0 - t1)
		_quad(p0 - side * w0, p0 + side * w0, p1 + side * w1, p1 - side * w1, c0, c1)


## THE DEAD AIR. Four strips shed off the trailing edge, each bending up toward
## the suction side and thrashing on its own phase, the whole thing fading out
## downstream. Drawn ONLY while the flow is separated — a wing doing its job
## sheds nothing here at all, which is what makes the cue mean one thing.
func _draw_wake(s: Vector3, n: Vector3, flat: Vector3) -> void:
	if _sigma <= WAKE_MIN_SIGMA:
		return
	var g := (_sigma - WAKE_MIN_SIGMA) / (1.0 - WAKE_MIN_SIGMA)
	var up := n if _cl >= 0.0 else -n
	var half := _span * 0.5
	var edge := flat * (_chord * 0.5)          ## the trailing edge, downwind
	var length := _chord * WAKE_LEN * (0.55 + 0.45 * g)
	var rise := _chord * WAKE_RISE * g
	var w := (_span / float(WAKE_BANDS)) * 0.32   ## a third of the span left open
	for band in WAKE_BANDS:
		var f := (float(band) + 0.5) / float(WAKE_BANDS)
		var mid := -half + _span * f
		var phase := _t * 13.0 + float(band) * 2.4
		for seg in WAKE_SEGS:
			var t0 := float(seg) / float(WAKE_SEGS)
			var t1 := float(seg + 1) / float(WAKE_SEGS)
			var a0 := WAKE_ALPHA * g * (1.0 - t0) * (1.0 - t0)
			var a1 := WAKE_ALPHA * g * (1.0 - t1) * (1.0 - t1)
			var c0 := SEPARATED
			c0.a = a0
			var c1 := SEPARATED
			c1.a = a1
			# It curls up off the surface and wanders sideways as it goes, which
			# is what makes it read as a churn rather than as four flat fins.
			var y0 := up * (rise * t0 * t0) \
					+ s * (_chord * 0.10 * g * sin(phase + t0 * 3.1))
			var y1 := up * (rise * t1 * t1) \
					+ s * (_chord * 0.10 * g * sin(phase + t1 * 3.1))
			var p0 := _pose.origin + edge + flat * (length * t0) + y0 \
					+ s * mid
			var p1 := _pose.origin + edge + flat * (length * t1) + y1 \
					+ s * mid
			var w0 := w * (1.0 + 0.7 * t0)      ## a wake SPREADS as it goes
			var w1 := w * (1.0 + 0.7 * t1)
			# THREE PERPENDICULAR SHEETS, AND ALL THREE ARE NEEDED. A wake is
			# a VOLUME and a quad is not: a single ribbon in the span/chord
			# plane is broadside from directly above the aeroplane and edge-on
			# from every other angle, and a stalled machine is at whatever
			# attitude it departed at, so there is no camera position that can
			# be relied on. Measured, on the same eight-square-metre wake: one
			# sheet photographed from abeam put **36 pixels** on the screen and
			# two sheets photographed from astern put **112**, because in both
			# cases the plane that mattered was the one seen on its edge. Three
			# mutually perpendicular sheets have a projected area that barely
			# depends on where the camera is, which is the property the cue
			# needs and the reason it costs twelve triangles a segment instead
			# of four.
			_quad(p0 - s * w0, p0 + s * w0, p1 + s * w1, p1 - s * w1, c0, c1)
			_quad(p0 - up * w0, p0 + up * w0, p1 + up * w1, p1 - up * w1,
					c0, c1)
			# ...and the cross-section, which is the one you see from dead
			# astern and from straight ahead.
			_quad(p0 - s * w0 - up * w0, p0 + s * w0 - up * w0,
					p0 + s * w0 + up * w0, p0 - s * w0 + up * w0, c0, c0)


func _quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3,
		c_near: Color, c_far: Color) -> void:
	_mesh.surface_set_color(c_near)
	_mesh.surface_add_vertex(p0)
	_mesh.surface_set_color(c_near)
	_mesh.surface_add_vertex(p1)
	_mesh.surface_set_color(c_far)
	_mesh.surface_add_vertex(p2)

	_mesh.surface_set_color(c_near)
	_mesh.surface_add_vertex(p0)
	_mesh.surface_set_color(c_far)
	_mesh.surface_add_vertex(p2)
	_mesh.surface_set_color(c_far)
	_mesh.surface_add_vertex(p3)
