extends Scenario
## CRITIC — the conditions the builder's scenarios never put the tool in.
##
## grip_feel.gd shoves one crate into one flat dev wall on flat ground with the
## beam levelled by computation so the geometry is clean. Players do not do
## that. This drives the messy cases:
##
##   1  look straight UP and straight DOWN while carrying
##   2  grab a prop that is already flying
##   3  grab while the PLAYER is falling
##   4  grab the top prop of a stack, and a prop resting on a frozen prop
##   5  carry a prop into the invisible boundary wall at +-120 m
##   6  carry a prop into the sealed screenshot room, and into its inside corner
##   7  drive a prop into ANOTHER prop, and into a FROZEN prop
##   8  drag a prop through the half-pipe curve and under the building's ramp
##
## Everything here asserts on real physics state, and every case that produced a
## number worth arguing about also captures a frame.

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

	await _t1_look_up_and_down()
	await _t2_grab_a_moving_prop()
	await _t3_grab_while_falling()
	await _t4_grab_off_a_stack()
	await _t5_boundary_wall()
	await _t6_screenshot_room()
	await _t7_into_another_prop()
	await _t8_halfpipe_and_ramp()

	note("critic_grip_abuse complete")


# =====================================================================
#  1. straight up, straight down
# =====================================================================
## Pitch is clamped to +-89 deg, so the carry point can be almost directly
## overhead or almost directly underfoot. Directly underfoot is the interesting
## one: the beam is trying to hold a prop at a point that is inside the plaza.
func _t1_look_up_and_down() -> void:
	note("--- 1. looking straight up and straight down while carrying ---------")
	var crate := await _place("prop_crate_wood", Vector3(0.0, 0.0, 0.0))
	await _stand(Vector3(0.0, 0.0, 3.4), crate)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	check("1 grabbed the crate", _beam.held_body() == crate)
	await wait(0.6)

	# straight up
	_player.set_look(_player.yaw, deg_to_rad(89.0))
	var up_max_vy := -99.0
	var t := 0.0
	while t < 1.8:
		await _tree.physics_frame
		t += 1.0 / 60.0
		up_max_vy = maxf(up_max_vy, _player.velocity.y)
	var up_pos := crate.global_position
	var head := _player.aim_origin()
	note("    looking UP: crate at %s, %.2f m above the head, held=%s"
			% [up_pos, up_pos.y - head.y, _beam.held_body() == crate])
	check("1 the crate goes overhead and stays held", _beam.held_body() == crate
			and up_pos.y > head.y + 1.0, "crate y=%.2f head y=%.2f" % [up_pos.y, head.y])
	check("1 ...and it does not launch the player", up_max_vy < 1.0,
			"peak player vy %.3f m/s" % up_max_vy)
	await shot("look_straight_up")

	# straight down: the beam target is UNDER the plaza
	_player.set_look(_player.yaw, deg_to_rad(-89.0))
	var dn_max_vy := -99.0
	var dn_worst_sink := 0.0
	t = 0.0
	while t < 2.2:
		await _tree.physics_frame
		t += 1.0 / 60.0
		dn_max_vy = maxf(dn_max_vy, _player.velocity.y)
		dn_worst_sink = maxf(dn_worst_sink,
				(Yard.PLAZA_Y + 0.5) - crate.global_position.y)
	var dn_pos := crate.global_position
	var flat := Vector2(dn_pos.x - _player.global_position.x,
			dn_pos.z - _player.global_position.z).length()
	note("    looking DOWN: crate at %s (plaza top y=%.2f), %.2f m horizontally"
			% [dn_pos, Yard.PLAZA_Y, flat])
	note("    from the player, worst sink below resting height %.3f m, peak player vy %.3f"
			% [dn_worst_sink, dn_max_vy])
	check("1 pointing straight down does not push the crate through the plaza",
			dn_pos.y > Yard.PLAZA_Y - 0.10, "crate y=%.3f" % dn_pos.y)
	check("1 ...and does not launch the player off their own prop",
			dn_max_vy < 1.0, "peak player vy %.3f m/s" % dn_max_vy)
	check("1 ...and the crate is still held", _beam.held_body() == crate)
	check("1 ...and it is not jammed inside the player's own capsule",
			flat > Player.CAPSULE_RADIUS - 0.05,
			"crate centre is %.3f m from the player's axis (capsule r=%.2f)"
			% [flat, Player.CAPSULE_RADIUS])
	await shot("look_straight_down")
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()


# =====================================================================
#  2. grabbing something that is already moving fast
# =====================================================================
func _t2_grab_a_moving_prop() -> void:
	note("--- 2. grabbing a prop that is already flying ----------------------")
	var crate := await _place("prop_crate_wood", Vector3(0.0, 3.0, -6.0))
	_player.velocity = Vector3.ZERO
	_player.global_position = Vector3(0.0, Yard.PLAZA_Y + 0.05, 4.0)
	await frames(3)
	crate.freeze = false
	crate.linear_velocity = Vector3(0.0, 2.0, 9.0)     # coming at me at 9 m/s
	crate.angular_velocity = Vector3(3.0, 1.0, 0.0)
	var speed_before := crate.linear_velocity.length()
	# Chase it with the crosshair and try to latch, the way a player mashes the
	# button at a prop flying past. Press AND release each attempt.
	var grabbed := false
	var t := 0.0
	var attempts := 0
	while t < 1.6 and not grabbed:
		_player.look_at_point(crate.global_position)
		await _tree.physics_frame
		t += 1.0 / 60.0
		if t > 0.2 and attempts < 12 and fmod(t, 0.12) < 1.0 / 60.0:
			attempts += 1
			await mouse_button(MOUSE_BUTTON_LEFT, true)
			await frames(2)
			grabbed = _beam.held_body() == crate
			if not grabbed:
				await mouse_button(MOUSE_BUTTON_LEFT, false)
	note("    %d latch attempts while it flew past" % attempts)
	check("2 the beam latches a prop moving at %.1f m/s" % speed_before, grabbed,
			"held=%s" % (_beam.held_body() == crate))
	var peak := 0.0
	t = 0.0
	while t < 2.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		peak = maxf(peak, crate.linear_velocity.length())
	note("    after the latch: peak speed %.2f m/s, settled %.3f m/s, spin %.3f rad/s"
			% [peak, crate.linear_velocity.length(), crate.angular_velocity.length()])
	check("2 catching a moving prop does not fling it", peak <= GripBeam.MAX_SPEED + 0.5,
			"peak %.2f m/s vs MAX_SPEED %.1f" % [peak, GripBeam.MAX_SPEED])
	check("2 ...and it comes to rest on the beam within 2 s",
			crate.linear_velocity.length() < 0.6,
			"%.3f m/s" % crate.linear_velocity.length())
	await shot("caught_a_flying_crate")
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()


# =====================================================================
#  3. grabbing while the PLAYER is falling
# =====================================================================
func _t3_grab_while_falling() -> void:
	note("--- 3. grabbing mid-air, while falling -----------------------------")
	var crate := await _place("prop_crate_wood", Vector3(0.0, 0.0, 0.0))
	_player.global_position = Vector3(0.0, Yard.PLAZA_Y + 6.0, 3.2)
	_player.velocity = Vector3.ZERO
	await frames(2)
	_player.look_at_point(crate.global_position)
	# fall for a bit first
	var t := 0.0
	while t < 0.45:
		await _tree.physics_frame
		t += 1.0 / 60.0
		_player.look_at_point(crate.global_position)
	var vy_at_grab := _player.velocity.y
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	check("3 you can grab while falling at %.1f m/s" % vy_at_grab,
			_beam.held_body() == crate)
	var max_vy := -99.0
	t = 0.0
	while t < 2.5:
		await _tree.physics_frame
		t += 1.0 / 60.0
		max_vy = maxf(max_vy, _player.velocity.y)
	note("    player landed at y=%.3f, peak upward vy during/after the landing %.3f m/s"
			% [_player.global_position.y, max_vy])
	note("    crate at %s, held=%s" % [crate.global_position, _beam.held_body() == crate])
	check("3 landing on your feet while holding a prop does not launch you",
			max_vy < 1.0, "peak vy %.3f m/s" % max_vy)
	check("3 ...and you keep hold of it", _beam.held_body() == crate)
	await shot("grabbed_while_falling")
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()


# =====================================================================
#  4. a stack, and a prop resting on a frozen prop
# =====================================================================
func _t4_grab_off_a_stack() -> void:
	note("--- 4. grabbing the top of a stack ---------------------------------")
	var a := Props.spawn("prop_crate_wood", Transform3D(Basis.IDENTITY,
			Vector3(0.0, Yard.PLAZA_Y + 0.5, 0.0)))
	var b := Props.spawn("prop_crate_wood", Transform3D(Basis.IDENTITY,
			Vector3(0.0, Yard.PLAZA_Y + 1.52, 0.0)))
	var c := Props.spawn("prop_barrel_plastic", Transform3D(Basis.IDENTITY,
			Vector3(0.0, Yard.PLAZA_Y + 2.48, 0.0)))
	await wait(0.5)
	await settle([a, b, c], 8.0)
	_player.velocity = Vector3.ZERO
	_player.global_position = Vector3(0.0, Yard.PLAZA_Y + 0.05, 4.2)
	await frames(2)
	_player.look_at_point(c.global_position)
	await frames(3)
	var a0 := a.global_position
	var b0 := b.global_position
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	check("4 the beam takes the BARREL off the top, not the crate under it",
			_beam.held_body() == c, "grabbed %s" % (_beam.held_body().name
			if _beam.held_body() != null else "nothing"))
	await look(Vector2(0.0, -140.0), 10)
	await wait(1.4)
	note("    lower crate moved %.4f m, middle crate moved %.4f m while the top"
			% [a.global_position.distance_to(a0), b.global_position.distance_to(b0)])
	note("    prop was lifted off them")
	check("4 lifting the top prop does not knock the stack over",
			a.global_position.distance_to(a0) < 0.15
			and b.global_position.distance_to(b0) < 0.20,
			"a moved %.4f m, b moved %.4f m"
			% [a.global_position.distance_to(a0), b.global_position.distance_to(b0)])
	await shot("lifted_off_a_stack")
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()

	# ...and a prop resting on a FROZEN prop
	note("--- 4b. a prop resting on a frozen prop ----------------------------")
	var base := Props.spawn("prop_crate_wood", Transform3D(Basis.IDENTITY,
			Vector3(0.0, Yard.PLAZA_Y + 1.6, 0.0)))
	await frames(3)
	_player.global_position = Vector3(0.0, Yard.PLAZA_Y + 0.05, 4.2)
	await frames(2)
	_player.look_at_point(base.global_position)
	await frames(3)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	await wait(0.8)
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(4)
	check("4b froze a crate in mid-air", GripBeam.is_frozen(base))
	var frozen_y := base.global_position.y
	var top := Props.spawn("prop_crate_wood", Transform3D(Basis.IDENTITY,
			base.global_position + Vector3(0.0, 1.3, 0.0)))
	await wait(0.4)
	await settle([top], 8.0)
	var top_rest_y := top.global_position.y
	note("    a second crate dropped on it rests at y=%.3f (frozen crate at %.3f)"
			% [top.global_position.y, base.global_position.y])
	check("4b a frozen prop holds weight - it does not sink",
			absf(base.global_position.y - frozen_y) < 0.01,
			"moved %.5f m under load" % absf(base.global_position.y - frozen_y))
	check("4b ...and the crate dropped on it comes to rest on top",
			top.global_position.y > base.global_position.y + 0.9,
			"top y=%.3f base y=%.3f" % [top.global_position.y, base.global_position.y])
	# now grab the frozen one out from under it
	_player.look_at_point(base.global_position)
	await frames(3)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	check("4b grabbing a frozen prop thaws it into your hands",
			_beam.held_body() == base and not GripBeam.is_frozen(base),
			"held=%s frozen=%s" % [_beam.held_body() == base, GripBeam.is_frozen(base)])
	await look(Vector2(140.0, 0.0), 10)
	await wait(1.6)
	note("    after pulling the frozen crate out sideways: it is at %s, the crate"
			% base.global_position)
	note("    that was on top is at %s" % top.global_position)
	check("4b pulling the support out drops the crate that was on it",
			top.global_position.y < top_rest_y - 0.3,
			"top rested at y=%.3f, now y=%.3f" % [top_rest_y, top.global_position.y])
	await shot("frozen_prop_under_load")
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()


# =====================================================================
#  5. the invisible boundary wall at +-120 m
# =====================================================================
func _t5_boundary_wall() -> void:
	note("--- 5. carrying a prop into the invisible wall at +-120 m ----------")
	var z := Yard.BOUND_HALF - 6.0
	var crate := Props.spawn("prop_crate_wood", Transform3D(Basis.IDENTITY,
			Vector3(0.0, Yard.GRASS_Y + 0.55, z)))
	_player.velocity = Vector3.ZERO
	_player.global_position = Vector3(0.0, Yard.GRASS_Y + 0.05, z - 3.4)
	await frames(3)
	await settle([crate], 6.0)
	_player.look_at_point(crate.global_position)
	await frames(3)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	check("5 grabbed a crate near the boundary", _beam.held_body() == crate)
	# level the beam and walk straight at the wall
	var d := crate.global_position - _player.aim_origin()
	await look(Vector2(0.0, atan2(d.y, Vector2(d.x, d.z).length())
			/ Player.MOUSE_SENSITIVITY), 10)
	await wait(1.0)
	await scroll(true, 10)
	await key(KEY_W, true)
	var deepest := -1e9
	var t := 0.0
	while t < 4.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		deepest = maxf(deepest, crate.global_position.z)
	await key(KEY_W, false)
	await wait(0.8)
	note("    boundary plane z=%.1f. Crate reached z=%.3f (deepest %.3f), player z=%.3f"
			% [Yard.BOUND_HALF, crate.global_position.z, deepest,
			_player.global_position.z])
	check("5 a carried prop cannot be pushed through the invisible wall",
			deepest < Yard.BOUND_HALF + 0.6,
			"deepest crate centre z=%.3f, boundary z=%.1f" % [deepest, Yard.BOUND_HALF])
	check("5 ...and the crate is still held", _beam.held_body() == crate,
			"held=%s at %s" % [_beam.held_body() == crate, crate.global_position])
	await shot("boundary_wall")
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()


# =====================================================================
#  6. the sealed screenshot room
# =====================================================================
func _t6_screenshot_room() -> void:
	note("--- 6. walking into the screenshot room holding a crate ------------")
	# stand outside the doorway; the room's door faces +Z (see yard.gd)
	var outside := Vector3(Yard.SR_CX, Yard.GRASS_Y + 0.05,
			Yard.SR_CZ + Yard.SR_HALF + Yard.SR_WALL + 3.0)
	var crate := Props.spawn("prop_crate_wood", Transform3D(Basis.IDENTITY,
			outside + Vector3(0.0, 0.5, -1.6)))
	_player.velocity = Vector3.ZERO
	_player.global_position = outside
	await frames(3)
	await settle([crate], 6.0)
	_player.look_at_point(crate.global_position)
	await frames(3)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	check("6 grabbed a crate outside the screenshot room", _beam.held_body() == crate)
	var d := crate.global_position - _player.aim_origin()
	await look(Vector2(0.0, atan2(d.y, Vector2(d.x, d.z).length())
			/ Player.MOUSE_SENSITIVITY), 10)
	# face straight down the doorway
	_player.look_at_point(Vector3(Yard.SR_CX, _player.aim_origin().y, Yard.SR_CZ))
	await frames(3)
	await wait(0.8)
	await key(KEY_W, true)
	var t := 0.0
	var stuck_frames := 0
	var last := _player.global_position
	while t < 4.5:
		await _tree.physics_frame
		t += 1.0 / 60.0
		if _player.global_position.distance_to(last) < 0.0005:
			stuck_frames += 1
		last = _player.global_position
	await key(KEY_W, false)
	await wait(0.8)
	var inside := absf(_player.global_position.x - Yard.SR_CX) < Yard.SR_HALF \
			and absf(_player.global_position.z - Yard.SR_CZ) < Yard.SR_HALF
	note("    player ended at %s (room centre %.1f,%.1f, interior half %.1f)"
			% [_player.global_position, Yard.SR_CX, Yard.SR_CZ, Yard.SR_HALF])
	note("    inside=%s, crate at %s, held=%s, stalled frames %d"
			% [inside, crate.global_position, _beam.held_body() == crate, stuck_frames])
	check("6 you can carry a prop through the doorway into the room", inside,
			"player at %s" % _player.global_position)
	check("6 ...and still have it", _beam.held_body() == crate)
	check("6 ...and it is not stuck in the wall",
			is_finite(crate.global_position.x) and crate.global_position.y > -2.0,
			"crate at %s" % crate.global_position)
	await shot("carried_into_the_screenshot_room")

	# jam it into the inside corner
	_player.look_at_point(Vector3(Yard.SR_CX - Yard.SR_HALF,
			Yard.GRASS_Y + 1.0, Yard.SR_CZ - Yard.SR_HALF))
	await frames(3)
	await scroll(true, 12)
	var max_speed := 0.0
	var t2 := 0.0
	while t2 < 3.0:
		await _tree.physics_frame
		t2 += 1.0 / 60.0
		max_speed = maxf(max_speed, crate.linear_velocity.length())
	note("    jammed into the inside corner: crate %s, peak speed %.3f m/s, resting %.4f"
			% [crate.global_position, max_speed, crate.linear_velocity.length()])
	check("6 a prop jammed in an inside corner does not pump energy",
			max_speed <= GripBeam.MAX_SPEED and crate.linear_velocity.length() < 0.6,
			"peak %.2f m/s, resting %.4f m/s" % [max_speed, crate.linear_velocity.length()])
	check("6 ...and stays inside the room",
			absf(crate.global_position.x - Yard.SR_CX) < Yard.SR_HALF + 0.6
			and absf(crate.global_position.z - Yard.SR_CZ) < Yard.SR_HALF + 0.6,
			"crate at %s" % crate.global_position)
	await shot("jammed_in_a_corner")
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()


# =====================================================================
#  7. prop into prop, and prop into a FROZEN prop
# =====================================================================
func _t7_into_another_prop() -> void:
	note("--- 7. driving a carried prop into another prop --------------------")
	var target := Props.spawn("prop_crate_wood", Transform3D(Basis.IDENTITY,
			Vector3(0.0, Yard.PLAZA_Y + 0.5, -4.0)))
	var carried := Props.spawn("prop_crate_wood", Transform3D(Basis.IDENTITY,
			Vector3(0.0, Yard.PLAZA_Y + 0.5, 0.0)))
	await wait(0.4)
	await settle([target, carried], 8.0)
	_player.velocity = Vector3.ZERO
	_player.global_position = Vector3(0.0, Yard.PLAZA_Y + 0.05, 3.2)
	await frames(2)
	_player.look_at_point(carried.global_position)
	await frames(3)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	check("7 grabbed the crate to swing", _beam.held_body() == carried)
	await look(Vector2(0.0, -120.0), 8)
	await wait(1.2)
	var t0 := target.global_position
	# aim past the target crate and shove
	_player.look_at_point(target.global_position + Vector3(0.0, 0.4, 0.0))
	await frames(3)
	await scroll(true, 12)
	var peak := 0.0
	var t := 0.0
	while t < 3.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		peak = maxf(peak, target.linear_velocity.length())
	note("    the struck crate was pushed %.3f m and reached %.2f m/s"
			% [target.global_position.distance_to(t0), peak])
	check("7 shoving one prop with another actually moves it",
			target.global_position.distance_to(t0) > 0.15,
			"moved %.3f m" % target.global_position.distance_to(t0))
	check("7 ...without either of them exploding",
			peak < 20.0 and is_finite(target.global_position.x),
			"peak %.2f m/s" % peak)
	await shot("prop_into_prop")

	# freeze the struck one and shove again: it must not budge at all
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()
	var frozen := Props.spawn("prop_crate_wood", Transform3D(Basis.IDENTITY,
			Vector3(0.0, Yard.PLAZA_Y + 1.4, -4.0)))
	var pusher := Props.spawn("prop_ramp_concrete", Transform3D(Basis.IDENTITY,
			Vector3(0.0, Yard.PLAZA_Y + 0.3, 0.0)))
	await wait(0.4)
	_player.global_position = Vector3(0.0, Yard.PLAZA_Y + 0.05, 3.2)
	await frames(2)
	_player.look_at_point(frozen.global_position)
	await frames(3)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	await wait(0.6)
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(4)
	check("7 froze the target crate", GripBeam.is_frozen(frozen))
	var fpos := frozen.global_position
	await settle([pusher], 6.0)
	_player.look_at_point(pusher.global_position)
	await frames(3)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	check("7 grabbed the 760 kg wedge", _beam.held_body() == pusher)
	await look(Vector2(0.0, -110.0), 8)
	await wait(1.4)
	_player.look_at_point(frozen.global_position)
	await frames(3)
	await scroll(true, 12)
	var t2 := 0.0
	var wedge_peak := 0.0
	while t2 < 3.0:
		await _tree.physics_frame
		t2 += 1.0 / 60.0
		wedge_peak = maxf(wedge_peak, pusher.linear_velocity.length())
	note("    a 760 kg wedge driven into a frozen crate: the frozen crate moved %.5f m,"
			% frozen.global_position.distance_to(fpos))
	note("    the wedge peaked at %.2f m/s and rests at %.4f m/s"
			% [wedge_peak, pusher.linear_velocity.length()])
	check("7 a frozen prop is immovable even under a 760 kg shove",
			frozen.global_position.distance_to(fpos) < 0.005,
			"moved %.5f m" % frozen.global_position.distance_to(fpos))
	check("7 ...and the wedge does not tunnel through it",
			pusher.global_position.z > frozen.global_position.z - 0.2,
			"wedge z=%.3f frozen z=%.3f"
			% [pusher.global_position.z, frozen.global_position.z])
	await shot("wedge_into_a_frozen_crate")
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()


# =====================================================================
#  8. the half-pipe curve and the building's interior ramp
# =====================================================================
func _t8_halfpipe_and_ramp() -> void:
	note("--- 8. dragging a prop through the half-pipe curve -----------------")
	var z: float = Yard.HP_CZ
	var crate := Props.spawn("prop_crate_wood", Transform3D(Basis.IDENTITY,
			Vector3(0.0, Yard.GRASS_Y + 0.6, z)))
	_player.velocity = Vector3.ZERO
	_player.global_position = Vector3(0.0, Yard.GRASS_Y + 0.05, z + 3.2)
	await frames(3)
	await settle([crate], 8.0)
	note("    the crate settled at %s in the half-pipe flat" % crate.global_position)
	_player.look_at_point(crate.global_position)
	await frames(3)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	check("8 grabbed a crate in the half-pipe", _beam.held_body() == crate)
	# drag it sideways, up and through the transition curve
	await look(Vector2(0.0, -60.0), 8)
	await wait(0.8)
	await key(KEY_A, true)
	var peak := 0.0
	var t := 0.0
	while t < 3.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		peak = maxf(peak, crate.linear_velocity.length())
	await key(KEY_A, false)
	await wait(1.0)
	note("    dragged through the curve: crate %s, peak %.2f m/s, resting %.3f m/s"
			% [crate.global_position, peak, crate.linear_velocity.length()])
	check("8 dragging through the half-pipe curve does not fling the crate",
			peak <= GripBeam.MAX_SPEED + 0.5, "peak %.2f m/s" % peak)
	check("8 ...and it is not inside the ramp",
			crate.global_position.y > Yard.GRASS_Y - Yard.HP_THICK - 0.5,
			"crate y=%.3f" % crate.global_position.y)
	check("8 ...and it is still held", _beam.held_body() == crate)
	await shot("half_pipe_drag")
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()

	note("--- 8b. under the white building's interior ramp -------------------")
	var bx: float = (Yard.B_X0 + Yard.B_X1) * 0.5
	var bz: float = (Yard.B_Z0 + Yard.B_Z1) * 0.5
	var c2 := Props.spawn("prop_barrel_plastic", Transform3D(Basis.IDENTITY,
			Vector3(bx, Yard.GRASS_Y + 0.5, bz)))
	_player.velocity = Vector3.ZERO
	_player.global_position = Vector3(bx, Yard.GRASS_Y + 0.05, bz + 4.0)
	await frames(3)
	await settle([c2], 8.0)
	_player.look_at_point(c2.global_position)
	await frames(3)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	var got := _beam.held_body() == c2
	check("8b grabbed a barrel inside the building", got,
			"barrel at %s, held=%s" % [c2.global_position, got])
	if got:
		await look(Vector2(0.0, -150.0), 10)   # drive it up into the ramp soffit
		var peak2 := 0.0
		var t2 := 0.0
		while t2 < 2.5:
			await _tree.physics_frame
			t2 += 1.0 / 60.0
			peak2 = maxf(peak2, c2.linear_velocity.length())
		note("    driven up into the interior ceiling/ramp: barrel %s, peak %.2f m/s"
				% [c2.global_position, peak2])
		check("8b a prop driven into an interior ceiling stays sane",
				peak2 <= GripBeam.MAX_SPEED + 0.5 and is_finite(c2.global_position.y),
				"peak %.2f m/s" % peak2)
	await shot("inside_the_building")
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()


# =====================================================================
#  plumbing
# =====================================================================
func _place(id: String, at: Vector3) -> RigidBody3D:
	var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
	var b := Props.spawn(id, Transform3D(Basis.IDENTITY,
			at + Vector3(0.0, Yard.PLAZA_Y + half + 0.02, 0.0)))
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
