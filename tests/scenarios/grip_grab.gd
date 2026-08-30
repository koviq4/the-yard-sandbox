extends Scenario
## GRIP BEAM — GRAB, CARRY, PUSH/PULL, RELEASE.
##
## The first of the five behaviour scenarios. Everything here goes through
## synthesized input on the real event path - mouse_button, scroll, look - and
## every assertion is on real body state or real pixels. Nothing calls a method
## on GripBeam to make something happen; the tool is only ever READ.
## Player.look_at_point() places the camera BETWEEN tests, which is the
## deterministic framing every scenario in this project uses, and never during one.

const LIFT_PX := -190.0          ## pitch up ~24 deg to get a prop off the ground
const CARRY_YAW_PX := -238.0     ## MOUSE_SENSITIVITY 0.0022 rad/px -> 30 deg

var _player: Player
var _world: Node3D
var _beam: GripBeam
var _cam: Camera3D


func run() -> void:
	_world = _tree.current_scene
	_player = _world.get_node("Player")
	_cam = _player.camera
	_beam = _player.get_node("Head/Camera3D/ToolMount/GripBeam")
	check("the Grip Beam is mounted on the player's ToolMount", _beam != null,
			"scenes/player.tscn -> Head/Camera3D/ToolMount/GripBeam")
	await frames(6)

	await _test_grab_and_carry()
	await _test_crosshair_dilates()
	await _test_scroll()
	await _test_momentum()

	note("grip_grab complete")


# =====================================================================
#  1. left-click holds, the mouse moves it, releasing drops it
# =====================================================================
func _test_grab_and_carry() -> void:
	note("--- 1. grab, carry, release ---------------------------------------")
	var crate := await _place_prop("prop_crate_wood", Vector3.ZERO)
	await _stand(Vector3(0.0, 0.0, 4.2), crate)

	var yaw_before := _player.yaw
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(2)
	check("left-click latches the prop under the crosshair",
			_beam.held_body() == crate,
			"held=%s" % (_beam.held_body().name if _beam.held_body() else "nothing"))
	note("    grabbed at %.2f m along the beam" % _beam.hold_distance())

	await look(Vector2(0.0, LIFT_PX), 10)
	await wait(1.2)
	var lifted := crate.global_position.y
	check("the beam lifts the prop off the ground", lifted > Yard.PLAZA_Y + 1.4,
			"crate centre y=%.2f (plaza %.2f)" % [lifted, Yard.PLAZA_Y])
	await shot("carrying_a_crate")

	var ref := _cam_local(crate.global_position)
	var p0 := crate.global_position

	# THE CARRY: 30 degrees of real mouse motion.
	await look(Vector2(CARRY_YAW_PX, 0.0), 10)
	var mid_err := _carry_error(crate, ref)
	await wait(1.0)
	var err := _carry_error(crate, ref)
	var moved := p0.distance_to(crate.global_position)
	var swept := rad_to_deg(absf(_player.yaw - yaw_before))
	note("    looked %.1f deg; crate travelled %.2f m; tracking error %.3f m at the"
			% [swept, moved, mid_err])
	note("    end of the sweep, %.3f m once it settled" % err)
	check("the crate followed the beam through a 30 deg sweep", moved > 1.4,
			"travelled %.2f m" % moved)
	check("it ends within 10 cm of the carry point", err < 0.10,
			"tracking error %.3f m" % err)
	await shot("carried_through_30deg")

	# --- release, and it falls ----------------------------------------------
	var y_held := crate.global_position.y
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(2)
	check("releasing the button drops the prop", _beam.held_body() == null)
	await wait(0.6)
	var fell := y_held - crate.global_position.y
	note("    dropped from y=%.2f, fell %.2f m in 0.6 s" % [y_held, fell])
	check("a released prop falls", fell > 0.9, "%.2f m in 0.6 s" % fell)
	await settle([crate], 8.0)
	check("...and lands back on the plaza",
			absf(crate.global_position.y - (Yard.PLAZA_Y + 0.5)) < 0.08,
			"y=%.3f" % crate.global_position.y)
	await _clear()


# =====================================================================
#  2. §8: the crosshair dilates over a grabbable prop
# =====================================================================
## The tool's own hover read is checked against the truth, and then the DILATION
## is checked against real pixels - hard rule 6's principle applied to the HUD:
## if you cannot SEE the state, it does not exist.
##
## MEASURED BY DIFFING THE SAME FRAME WITH THE HUD ON AND OFF, which is the only
## honest way to do it. The obvious version - count "beam-blue" pixels near screen
## centre - measures the BACKGROUND: the first version of this check counted 1574
## blue pixels while resting on empty sky and 36 while dilated over a brown crate,
## and concluded the crosshair had shrunk. Diffing against a hud-off capture of the
## identical pose isolates exactly the pixels the crosshair painted, whatever is
## behind it.
func _test_crosshair_dilates() -> void:
	note("--- 2. the crosshair dilates over a grabbable prop -----------------")
	var crate := await _place_prop("prop_crate_wood", Vector3.ZERO)

	# Aim at the crate but from far enough back that it fills the centre of the
	# frame in BOTH poses - so the only difference between them is the dilation,
	# not what is behind the crosshair.
	_player.velocity = Vector3.ZERO
	_player.global_position = Vector3(0.0, Yard.PLAZA_Y + 0.05, 4.2)
	await frames(2)

	# Pose A: aimed just over the crate's shoulder - same wall of crate-and-plaza
	# behind the crosshair, but the ray misses, so nothing is grabbable.
	_player.look_at_point(crate.global_position + Vector3(1.35, 0.0, 0.0))
	await frames(4)
	await wait(0.5)
	check("nothing grabbable when the crosshair is beside the crate",
			_beam.hovered_body() == null,
			"hover=%s" % _beam.hovered_body())
	var rest := await _crosshair_footprint("crosshair_resting")

	# Pose B: on the crate.
	_player.look_at_point(crate.global_position)
	await frames(4)
	await wait(0.5)
	check("the tool sees the crate under the crosshair",
			_beam.hovered_body() == crate,
			"hover=%s" % (_beam.hovered_body().name if _beam.hovered_body() else "nothing"))
	var over := await _crosshair_footprint("crosshair_dilated")

	note("    crosshair footprint (pixels the HUD actually changed, 80x80 box at")
	note("    screen centre): resting %d px, of which %d went bluer"
			% [int(rest["px"]), int(rest["blue"])])
	note("                    dilated %d px, of which %d went bluer"
			% [int(over["px"]), int(over["blue"])])
	check("the crosshair is drawn at all (it changes pixels at screen centre)",
			int(rest["px"]) > 10, "%d px" % int(rest["px"]))
	check("the crosshair DILATES over a grabbable prop, measured in pixels",
			int(over["px"]) > int(rest["px"]) + 20
			and float(over["px"]) > float(rest["px"]) * 1.3,
			"%d px dilated vs %d px resting" % [int(over["px"]), int(rest["px"])])
	check("...and the dilation is beam blue (§3 UI accent), not just bigger",
			int(over["blue"]) > int(rest["blue"]) + 15,
			"%d bluer px dilated vs %d resting" % [int(over["blue"]), int(rest["blue"])])
	await _clear()


## Capture the same pose twice - HUD off, HUD on - and count the pixels that
## differ inside an 80x80 box at screen centre. That IS the crosshair, whatever
## is behind it.
func _crosshair_footprint(label: String) -> Dictionary:
	GripBeam.set_huds_visible(_tree, false)
	await frames(3)
	await RenderingServer.frame_post_draw
	var bare := _tree.root.get_texture().get_image()
	GripBeam.set_huds_visible(_tree, true)
	await frames(3)
	await shot(label)
	var lit := _tree.root.get_texture().get_image()

	var cx := lit.get_width() / 2
	var cy := lit.get_height() / 2
	var px := 0
	var blue := 0
	for y in range(cy - 40, cy + 40):
		for x in range(cx - 40, cx + 40):
			var a := bare.get_pixel(x, y)
			var b := lit.get_pixel(x, y)
			var d := Vector3(b.r - a.r, b.g - a.g, b.b - a.b)
			if maxf(maxf(absf(d.x), absf(d.y)), absf(d.z)) > 0.05:
				px += 1
				if d.z > d.x + 0.04:
					blue += 1
	return {"px": px, "blue": blue}


# =====================================================================
#  3. the wheel pushes the prop away and pulls it back, and clamps
# =====================================================================
func _test_scroll() -> void:
	note("--- 3. the wheel pushes and pulls along the beam -------------------")
	var crate := await _place_prop("prop_crate_wood", Vector3.ZERO)
	await _stand(Vector3(0.0, 0.0, 3.6), crate)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(2)
	check("grabbed the crate for the scroll test", _beam.held_body() == crate)
	await look(Vector2(0.0, -170.0), 10)
	await wait(1.2)

	var d0 := _dist(crate)
	await scroll(true, 4)
	await wait(1.0)
	var d_out := _dist(crate)
	await scroll(false, 8)
	await wait(1.0)
	var d_in := _dist(crate)
	note("    distance from the eye: %.2f m -> %.2f m (4 notches out) -> %.2f m (8 in)"
			% [d0, d_out, d_in])
	check("scrolling out pushes the prop away", d_out > d0 + 1.5,
			"%.2f m -> %.2f m" % [d0, d_out])
	check("scrolling in pulls it back", d_in < d_out - 2.0,
			"%.2f m -> %.2f m" % [d_out, d_in])

	# --- far clamp -----------------------------------------------------------
	await scroll(true, 30)
	await wait(1.4)
	var far1 := _dist(crate)
	await scroll(true, 20)
	await wait(1.4)
	var far2 := _dist(crate)
	note("    far clamp: %.3f m after 30 notches, %.3f m after 20 more (MAX_DIST %.2f)"
			% [far1, far2, GripBeam.MAX_DIST])
	check("the far end of the beam clamps", absf(far2 - far1) < 0.06,
			"%.3f m vs %.3f m" % [far1, far2])
	check("...at about MAX_DIST", absf(far1 - GripBeam.MAX_DIST) < 1.2,
			"held at %.2f m, MAX_DIST %.2f" % [far1, GripBeam.MAX_DIST])
	await shot("scrolled_out_to_the_clamp")

	# --- near clamp ----------------------------------------------------------
	await scroll(false, 30)
	await wait(1.4)
	var near1 := _dist(crate)
	await scroll(false, 20)
	await wait(1.4)
	var near2 := _dist(crate)
	note("    near clamp: %.3f m after 30 notches, %.3f m after 20 more (MIN_DIST %.2f)"
			% [near1, near2, GripBeam.MIN_DIST])
	check("the near end of the beam clamps", absf(near2 - near1) < 0.06,
			"%.3f m vs %.3f m" % [near1, near2])
	check("...at about MIN_DIST, so a prop never ends up inside your face",
			near1 > GripBeam.MIN_DIST - 0.7 and near1 < GripBeam.MIN_DIST + 1.2,
			"held at %.2f m, MIN_DIST %.2f" % [near1, GripBeam.MIN_DIST])
	await shot("scrolled_in_to_the_clamp")

	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()


# =====================================================================
#  4. let go mid-swing and it flies
# =====================================================================
func _test_momentum() -> void:
	note("--- 4. dropping hands over the prop's real velocity ----------------")
	var barrel := await _place_prop("prop_barrel_plastic", Vector3.ZERO)
	await _stand(Vector3(0.0, 0.0, 4.0), barrel)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(2)
	check("grabbed the barrel for the momentum test", _beam.held_body() == barrel)
	await look(Vector2(0.0, LIFT_PX), 10)
	await wait(1.2)

	await look(Vector2(-420.0, 0.0), 7)
	var v_release: Vector3 = barrel.linear_velocity
	var p_release: Vector3 = barrel.global_position
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(1)
	check("the barrel is moving when it is released", v_release.length() > 2.0,
			"|v| = %.2f m/s" % v_release.length())
	await wait(0.45)
	var travel := Vector2(barrel.global_position.x - p_release.x,
			barrel.global_position.z - p_release.z).length()
	note("    released at %.2f m/s, travelled %.2f m horizontally in 0.45 s"
			% [v_release.length(), travel])
	check("released momentum carries it - it flies, it does not drop",
			travel > 0.9, "%.2f m of horizontal travel after release" % travel)
	await shot("thrown")
	await _clear()


# =====================================================================
#  plumbing
# =====================================================================
func _place_prop(id: String, at: Vector3) -> RigidBody3D:
	var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
	var b := Props.spawn(id, Transform3D(Basis.IDENTITY,
			Vector3(at.x, Yard.PLAZA_Y + half + 0.02, at.z)))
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


func _dist(body: Node3D) -> float:
	return _player.aim_origin().distance_to(body.global_position)


func _cam_local(w: Vector3) -> Vector3:
	return _cam.global_basis.orthonormalized().inverse() * (w - _cam.global_position)


func _carry_error(body: Node3D, ref_local: Vector3) -> float:
	var want := _cam.global_position + _cam.global_basis.orthonormalized() * ref_local
	return body.global_position.distance_to(want)
