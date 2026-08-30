extends Scenario
## CRITIC — the Shift+E 45 degree snap, put through the whole life of a prop.
##
## The builder's grip_rotate.gd test 3 proves the snap survives (a) releasing
## Shift and E and (b) ~15 degrees of looking around and (c) being set down.
## That is three of the states a snapped prop actually passes through. This
## drives the rest of them, in one continuous carry, measuring after every one:
##
##   A  right after Shift+E
##   B  after 90 deg of yaw + 20 deg of pitch (six times the builder's look)
##   C  after strafing in a circle around it
##   D  after a sprint + jump while carrying
##   E  frozen with RMB
##   F  thawed again with R
##   G  RE-GRABBED and then looked around      <-- the one I expect to fail
##   H  set down and settled
##
## The metric is NOT an euler component. It is the angle between the prop's real
## world basis and snap_basis() of that same basis, i.e. "how far is this prop
## from the nearest orientation on the 45 degree grid", which is independent of
## how anyone chooses to decompose a rotation. Euler offsets are printed too so
## the numbers can be compared with the builder's.

const SNAP_TOL_DEG := 0.5      ## generous: the builder claims 0.032

var _player: Player
var _world: Node3D
var _beam: GripBeam
var _cam: Camera3D
var _ref := Basis.IDENTITY


func run() -> void:
	_world = _tree.current_scene
	_player = _world.get_node("Player")
	_cam = _player.camera
	_beam = _player.get_node("Head/Camera3D/ToolMount/GripBeam")
	await frames(6)

	await _gauntlet()
	await _test_square_prop_regrab()
	await _test_snap_against_the_ground()

	note("critic_grip_snap complete")


# =====================================================================
#  the gauntlet
# =====================================================================
func _gauntlet() -> void:
	note("--- the full life of a snapped crate -------------------------------")
	var crate := await _place_prop("prop_crate_wood")
	await _stand(Vector3(0.0, 0.0, 4.0), crate)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(2)
	check("A0 grabbed the crate", _beam.held_body() == crate)
	await look(Vector2(0.0, -170.0), 10)
	await wait(1.4)

	# an ugly starting orientation
	await key(KEY_E, true)
	await look(Vector2(61.0, -29.0), 8)
	await key(KEY_E, false)
	await wait(0.8)

	# --- A: the snap -----------------------------------------------------
	await key(KEY_SHIFT, true)
	await key(KEY_E, true)
	await look(Vector2(190.0, 0.0), 10)
	await key(KEY_E, false)
	await key(KEY_SHIFT, false)
	await wait(1.4)
	var a := _snap_err(crate)
	_ref = crate.global_basis.orthonormalized()
	_report("A  right after Shift+E", crate, a)
	check("A the snap lands on the 45 deg grid", a <= SNAP_TOL_DEG, "%.4f deg" % a)
	await shot("A_snapped")

	# --- B: a REAL amount of looking around -------------------------------
	# 90 deg of yaw is what you do walking round a crate to see the other side.
	# The builder's own test drives 15.
	await look(Vector2(-deg_to_rad(90.0) / Player.MOUSE_SENSITIVITY, 0.0), 24)
	await wait(0.8)
	await look(Vector2(0.0, -deg_to_rad(20.0) / Player.MOUSE_SENSITIVITY), 10)
	await wait(1.4)
	var b := _snap_err(crate)
	var b_drag := _delta_deg(_ref, crate.global_basis.orthonormalized())
	_report("B  after 90 deg yaw + 20 deg pitch", crate, b)
	note("    world drift since the snap: %.4f deg" % b_drag)
	check("B the snap survives 90 deg of looking around", b <= SNAP_TOL_DEG,
			"%.4f deg off the grid" % b)
	check("B ...and the crate did not rotate in the world at all", b_drag <= 1.0,
			"%.4f deg" % b_drag)
	await shot("B_after_looking")

	# --- C: strafe around it ---------------------------------------------
	await key(KEY_D, true)
	var t := 0.0
	while t < 1.4:
		await _tree.physics_frame
		t += 1.0 / 60.0
	await key(KEY_D, false)
	await key(KEY_A, true)
	t = 0.0
	while t < 1.4:
		await _tree.physics_frame
		t += 1.0 / 60.0
	await key(KEY_A, false)
	await wait(1.0)
	var c := _snap_err(crate)
	_report("C  after strafing left and right", crate, c)
	check("C the snap survives walking", c <= SNAP_TOL_DEG, "%.4f deg" % c)

	# --- D: sprint and jump while carrying --------------------------------
	# NOTE: sprint is Shift, and GripBeam.snapping() reads the sprint ACTION as
	# well as the Shift key, so sprinting is only distinguishable from "snap" by
	# whether E happens to be down. Worth knowing this path is exercised.
	await key(KEY_SHIFT, true)
	await key(KEY_W, true)
	await tap(KEY_SPACE, 0.08)
	t = 0.0
	while t < 1.2:
		await _tree.physics_frame
		t += 1.0 / 60.0
	await key(KEY_W, false)
	await key(KEY_SHIFT, false)
	await wait(1.2)
	var d := _snap_err(crate)
	_report("D  after a sprinting jump", crate, d)
	check("D the snap survives sprint + jump", d <= SNAP_TOL_DEG, "%.4f deg" % d)
	check("D ...and the crate is still held", _beam.held_body() == crate)
	await shot("D_after_sprint_jump")

	# --- E: freeze --------------------------------------------------------
	var pos_before_freeze := crate.global_position
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await wait(1.0)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await wait(0.6)
	var e := _snap_err(crate)
	_report("E  frozen with RMB", crate, e)
	check("E freezing does not move the crate off the grid", e <= SNAP_TOL_DEG,
			"%.4f deg" % e)
	check("E ...and it hangs where it was",
			crate.global_position.distance_to(pos_before_freeze) < 0.05,
			"moved %.4f m" % crate.global_position.distance_to(pos_before_freeze))
	await shot("E_frozen")

	# --- F: thaw ----------------------------------------------------------
	_player.look_at_point(crate.global_position)
	await frames(3)
	await tap(KEY_R)
	await frames(4)
	var f := _snap_err(crate)
	_report("F  thawed with R", crate, f)
	check("F thawing leaves it square", f <= SNAP_TOL_DEG, "%.4f deg" % f)
	check("F ...and it is really unfrozen", not GripBeam.is_frozen(crate))

	# --- G: RE-GRAB and look around ---------------------------------------
	# This is the case the builder's tests never drive. A player snaps a crate,
	# freezes it, changes their mind, picks it up again and walks round to the
	# other side of it. If the world lock is not re-established on grab, the
	# crate is dragged off axis by nothing more than turning your head.
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	check("G re-grabbed the crate", _beam.held_body() == crate)
	var g0 := _snap_err(crate)
	_report("G0 immediately after re-grabbing", crate, g0)
	# 63 degrees ON PURPOSE. My first pass used 90, and 90 is a multiple of 45,
	# so a prop dragged bodily round by the camera still lands ON the grid and an
	# off-grid metric reports a clean pass. 63 cannot be faked that way.
	var g_before := crate.global_basis.orthonormalized()
	await look(Vector2(deg_to_rad(63.0) / Player.MOUSE_SENSITIVITY, 0.0), 20)
	await wait(1.4)
	var g := _snap_err(crate)
	var dragged := _delta_deg(g_before, crate.global_basis.orthonormalized())
	_report("G  after re-grab + 63 deg of yaw", crate, g)
	note("    the crate itself rotated %.3f deg in WORLD space while I only moved my head"
			% dragged)
	check("G a re-grabbed snapped prop STAYS square while you look around",
			g <= SNAP_TOL_DEG, "%.4f deg off the 45 deg grid" % g)
	check("G ...and turning your head does not rotate it at all",
			dragged <= 1.0, "it was dragged %.3f deg by a 63 deg head turn" % dragged)
	await shot("G_after_regrab_and_look")

	# --- H: set it down ---------------------------------------------------
	await look(Vector2(0.0, 150.0), 10)
	await wait(1.0)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await settle([crate], 8.0)
	var h := _snap_err(crate)
	_report("H  set down and settled", crate, h)
	check("H the crate you aligned is still square when you put it down",
			h <= 2.0, "%.4f deg off the 45 deg grid" % h)
	await shot("H_set_down")
	await _clear()


# =====================================================================
#  a prop that is ALREADY square: does carrying it keep it square?
# =====================================================================
## No snap involved at all. A crate that landed flat on the plaza is on the
## 45 degree grid by definition. Pick it up and turn round: does the tool hand
## you back a square crate, or one rotated by however far you turned?
func _test_square_prop_regrab() -> void:
	note("--- an ALREADY-square crate, picked up and carried ------------------")
	var crate := await _place_prop("prop_crate_wood")
	await _stand(Vector3(0.0, 0.0, 3.6), crate)
	var start := _snap_err(crate)
	note("    resting on the plaza: %.4f deg off the grid" % start)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	await look(Vector2(0.0, -150.0), 10)
	await wait(1.2)
	await look(Vector2(deg_to_rad(60.0) / Player.MOUSE_SENSITIVITY, 0.0), 18)
	await wait(1.4)
	var carried := _snap_err(crate)
	_report("   after carrying it through 60 deg of yaw", crate, carried)
	note("    (this is DESIGNED behaviour - a carried prop follows your view -")
	note("     but it is exactly why the snap needs a world lock, and it is why")
	note("     losing that lock on re-grab matters to a player.)")
	await look(Vector2(0.0, 150.0), 10)
	await wait(0.8)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await settle([crate], 8.0)
	var landed := _snap_err(crate)
	note("    ...and it lands %.3f deg off square" % landed)
	await shot("square_crate_carried_60deg")
	await _clear()


# =====================================================================
#  snapping a prop that is touching the ground
# =====================================================================
## CONTACT_MAX_ANG_ACCEL drops the angular ceiling from 600 to 150 the moment
## the body reports a contact. Every snap the builder tests is done in mid-air.
## A player aligning a crate on the floor is the normal case.
func _test_snap_against_the_ground() -> void:
	note("--- Shift+E on a crate that is sitting on the plaza -----------------")
	var crate := await _place_prop("prop_crate_wood")
	await _stand(Vector3(0.0, 0.0, 3.2), crate)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	check("grabbed the grounded crate", _beam.held_body() == crate)
	# do NOT lift: keep the beam target low so the crate stays on the concrete
	await wait(0.8)
	note("    crate y=%.3f (plaza top y=%.3f), contact -> ang ceiling 150"
			% [crate.global_position.y, Yard.PLAZA_Y])
	await key(KEY_E, true)
	await look(Vector2(51.0, 0.0), 8)
	await key(KEY_E, false)
	await wait(0.8)
	var before := _snap_err(crate)
	await key(KEY_SHIFT, true)
	await key(KEY_E, true)
	await look(Vector2(120.0, 0.0), 10)
	await key(KEY_E, false)
	await key(KEY_SHIFT, false)
	await wait(2.0)
	var after := _snap_err(crate)
	_report("   grounded snap", crate, after)
	note("    off-grid before %.3f deg -> after %.3f deg" % [before, after])
	check("Shift+E still reaches the detent with the prop on the ground",
			after <= 2.0, "%.4f deg off the 45 deg grid" % after)
	await shot("grounded_snap")
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()


# =====================================================================
#  plumbing
# =====================================================================
## Angle between the prop's real basis and the nearest 45-degree-grid basis.
func _snap_err(body: Node3D) -> float:
	var b := body.global_basis.orthonormalized()
	var q := b.get_rotation_quaternion()
	var qs := GripBeam.snap_basis(b).get_rotation_quaternion()
	return rad_to_deg(absf(q.angle_to(qs)))


## How far one basis is rotated from another, in degrees.
func _delta_deg(a: Basis, b: Basis) -> float:
	return rad_to_deg(absf(a.get_rotation_quaternion().angle_to(
			b.get_rotation_quaternion())))


func _euler_deg(body: Node3D) -> Vector3:
	var e := body.global_basis.orthonormalized().get_euler(EULER_ORDER_YXZ)
	return Vector3(rad_to_deg(e.x), rad_to_deg(e.y), rad_to_deg(e.z))


func _worst_euler_offset(e: Vector3) -> float:
	var w := 0.0
	for v in [e.x, e.y, e.z]:
		w = maxf(w, absf(v - round(v / 45.0) * 45.0))
	return w


func _report(label: String, body: Node3D, err: float) -> void:
	var e := _euler_deg(body)
	note("    %-38s off-grid %8.4f deg | yaw %8.3f pitch %8.3f roll %8.3f | euler worst %.3f"
			% [label, err, e.y, e.x, e.z, _worst_euler_offset(e)])


func _place_prop(id: String) -> RigidBody3D:
	var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
	var b := Props.spawn(id, Transform3D(Basis.IDENTITY,
			Vector3(0.0, Yard.PLAZA_Y + half + 0.02, 0.0)))
	await wait(0.3)
	await settle([b], 6.0)
	return b


func _stand(offset: Vector3, at: Node3D) -> void:
	_player.velocity = Vector3.ZERO
	_player.global_position = at.global_position + offset \
			- Vector3(0.0, at.global_position.y - Yard.PLAZA_Y - 0.05, 0.0)
	await frames(2)
	_player.look_at_point(at.global_position)
	await frames(3)


func _clear() -> void:
	for p in Props.all_props():
		p.queue_free()
	await frames(4)
