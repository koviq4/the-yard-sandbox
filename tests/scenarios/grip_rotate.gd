extends Scenario
## GRIP BEAM — HOLD E TO ROTATE, SHIFT+E TO SNAP TO EXACT 45 DEGREES.
##
## Driven the way a player drives it: mouse_button / key / look, on the real
## event path. Nothing here calls a method on GripBeam to make something happen.
##
## "EXACT" IS THE WHOLE POINT of the snap check. A snap that lands NEAR a multiple
## of 45 is useless for building - two crates 1.5 degrees apart do not stack -
## so the tolerance below is tight (0.25 deg) and the starting orientation is
## deliberately ugly, so landing on a multiple cannot be an accident of where the
## crate happened to be sitting.

const ROT_PX := 300.0
const SNAP_TOL_DEG := 0.25

var _player: Player
var _world: Node3D
var _beam: GripBeam
var _cam: Camera3D


func run() -> void:
	_world = _tree.current_scene
	_player = _world.get_node("Player")
	_cam = _player.camera
	_beam = _player.get_node("Head/Camera3D/ToolMount/GripBeam")
	await frames(6)

	await _test_rotate()
	await _test_snap()
	await _test_snap_survives_release()

	note("grip_rotate complete")


# =====================================================================
#  1. hold E and the mouse steers the prop, not the view
# =====================================================================
func _test_rotate() -> void:
	note("--- 1. hold E: the mouse turns the PROP ---------------------------")
	var crate := await _place_prop("prop_crate_wood")
	await _stand(Vector3(0.0, 0.0, 4.0), crate)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(2)
	check("grabbed the crate for the rotate test", _beam.held_body() == crate)
	await look(Vector2(0.0, -170.0), 10)
	await wait(1.4)
	note("    lifted to y=%.2f, still held=%s"
			% [crate.global_position.y, _beam.held_body() == crate])

	var b0 := crate.global_basis.orthonormalized()
	var p0 := crate.global_position
	var yaw0 := _player.yaw
	var pitch0 := _player.pitch

	await key(KEY_E, true)
	await look(Vector2(ROT_PX, 0.0), 12)
	await key(KEY_E, false)
	await wait(1.5)

	var turned := rad_to_deg(b0.get_rotation_quaternion().angle_to(
			crate.global_basis.orthonormalized().get_rotation_quaternion()))
	var drift := p0.distance_to(crate.global_position)
	var cam_moved := rad_to_deg(absf(_player.yaw - yaw0) + absf(_player.pitch - pitch0))
	note("    prop turned %.1f deg; its centre drifted %.3f m; the camera moved %.4f deg"
			% [turned, drift, cam_moved])
	check("holding E turns the held prop", turned > 25.0, "%.1f deg" % turned)
	check("...while the prop stays where it was", drift < 0.10, "%.3f m of drift" % drift)
	check("...and the mouse does NOT turn the camera while E is down",
			cam_moved < 0.01, "camera moved %.4f deg" % cam_moved)
	await shot("rotated_with_E")

	# Releasing E hands the mouse back to the camera.
	await look(Vector2(120.0, 0.0), 6)
	check("releasing E gives the mouse back to the camera",
			rad_to_deg(absf(_player.yaw - yaw0)) > 10.0,
			"camera yaw moved %.2f deg after E was released"
			% rad_to_deg(absf(_player.yaw - yaw0)))

	# A second, independent axis: pitch the prop with E held.
	var b1 := crate.global_basis.orthonormalized()
	await key(KEY_E, true)
	await look(Vector2(0.0, -240.0), 10)
	await key(KEY_E, false)
	await wait(1.4)
	var pitched := rad_to_deg(b1.get_rotation_quaternion().angle_to(
			crate.global_basis.orthonormalized().get_rotation_quaternion()))
	note("    a vertical E-drag pitched it a further %.1f deg" % pitched)
	check("E + vertical mouse pitches the prop too", pitched > 20.0,
			"%.1f deg" % pitched)

	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()


# =====================================================================
#  2. Shift+E snaps to EXACT multiples of 45 degrees
# =====================================================================
func _test_snap() -> void:
	note("--- 2. Shift+E snaps to exact multiples of 45 deg -----------------")
	var crate := await _place_prop("prop_crate_wood")
	await _stand(Vector3(0.0, 0.0, 4.0), crate)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(2)
	check("grabbed the crate for the snap test", _beam.held_body() == crate)
	await look(Vector2(0.0, -170.0), 10)
	await wait(1.4)

	# Start from a deliberately ugly orientation.
	await key(KEY_E, true)
	await look(Vector2(83.0, -37.0), 9)
	await key(KEY_E, false)
	await wait(1.2)
	var before := _euler_deg(crate)
	note("    before snapping: yaw %.2f  pitch %.2f  roll %.2f (deg)"
			% [before.y, before.x, before.z])
	check("the crate really is off-axis before the snap", _worst_offset(before) > 4.0,
			"worst distance to a multiple of 45 deg = %.2f" % _worst_offset(before))

	await key(KEY_SHIFT, true)
	await key(KEY_E, true)
	await look(Vector2(260.0, -140.0), 14)
	await key(KEY_E, false)
	await key(KEY_SHIFT, false)
	await wait(1.6)

	var after := _euler_deg(crate)
	var worst := _worst_offset(after)
	note("    after Shift+E: yaw %.4f  pitch %.4f  roll %.4f (deg)"
			% [after.y, after.x, after.z])
	note("    worst distance from an exact multiple of 45 deg = %.4f deg (tol %.2f)"
			% [worst, SNAP_TOL_DEG])
	check("Shift+E lands the prop on EXACT multiples of 45 deg",
			worst <= SNAP_TOL_DEG,
			"yaw %.4f pitch %.4f roll %.4f, worst offset %.4f deg"
			% [after.y, after.x, after.z, worst])
	check("...and the snap actually moved it", after.distance_to(before) > 10.0,
			"euler moved %.1f deg" % after.distance_to(before))
	await shot("snapped_to_45")

	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()


# =====================================================================
#  3. the snapped orientation survives letting go of Shift+E, and of the beam
# =====================================================================
## The failure this catches: a tool that quantises only the DISPLAYED target and
## keeps a free accumulator underneath snaps back to its unsnapped angle the
## moment you release Shift, so nothing you aligned stays aligned. Here the
## crate must still be on a multiple of 45 after Shift+E ends AND after the beam
## lets go entirely and it comes to rest.
func _test_snap_survives_release() -> void:
	note("--- 3. the snap survives releasing Shift, E, and the beam ----------")
	var crate := await _place_prop("prop_crate_wood")
	await _stand(Vector3(0.0, 0.0, 4.0), crate)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(2)
	await look(Vector2(0.0, -170.0), 10)
	await wait(1.4)

	await key(KEY_E, true)
	await look(Vector2(61.0, -29.0), 8)
	await key(KEY_E, false)
	await wait(0.8)

	await key(KEY_SHIFT, true)
	await key(KEY_E, true)
	await look(Vector2(190.0, 0.0), 10)
	await key(KEY_E, false)
	await key(KEY_SHIFT, false)
	await wait(1.4)
	var snapped := _euler_deg(crate)
	var w_snapped := _worst_offset(snapped)

	# Now keep carrying it, unsnapped, for a while: it must not drift off.
	await look(Vector2(-120.0, 40.0), 10)
	await wait(1.6)
	var carried := _euler_deg(crate)
	var w_carried := _worst_offset(carried)
	note("    right after Shift+E: worst offset %.4f deg" % w_snapped)
	note("    after carrying it 30 more deg without Shift: worst offset %.4f deg"
			% w_carried)
	check("the snapped orientation survives releasing Shift and E",
			w_carried <= SNAP_TOL_DEG,
			"worst offset %.4f deg after carrying on normally" % w_carried)

	# ...and survives being put down.
	await look(Vector2(0.0, 130.0), 8)     # lower it toward the plaza
	await wait(1.0)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await settle([crate], 8.0)
	var landed := _euler_deg(crate)
	var w_landed := _worst_offset(landed)
	note("    after being released and settling on the plaza: yaw %.3f pitch %.3f"
			% [landed.y, landed.x])
	note("    roll %.3f -> worst offset %.3f deg" % [landed.z, w_landed])
	check("...and it is still square once it is set down",
			w_landed <= 2.0, "worst offset %.3f deg after landing" % w_landed)
	await shot("snapped_crate_set_down")
	await _clear()


# =====================================================================
#  plumbing
# =====================================================================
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


func _euler_deg(body: Node3D) -> Vector3:
	var e := body.global_basis.orthonormalized().get_euler(EULER_ORDER_YXZ)
	return Vector3(rad_to_deg(e.x), rad_to_deg(e.y), rad_to_deg(e.z))


## Worst distance, in degrees, from any of the three euler angles to the nearest
## multiple of 45.
func _worst_offset(e: Vector3) -> float:
	var w := 0.0
	for a in [e.x, e.y, e.z]:
		w = maxf(w, absf(a - round(a / 45.0) * 45.0))
	return w
