extends Scenario
## CRITIC — the feel, measured the way it is USED rather than as a step response.
##
## The builder's grip_feel.gd measures one clean 15 degree step and one sustained
## 150 deg/s sweep. Both are gentle by the standards of a mouse. A 180 degree
## turn in half a second is 360 deg/s and is what anyone does to look behind
## them; whipping a prop from one side of the plaza to the other is faster
## still. So:
##
##   A  the SAME mass-lag measurement at 150, 300 and 450 deg/s. If the heavy /
##      light lag ratio collapses toward 1 as the flick gets faster, then by the
##      tool's own stated design ("if a later change drives those ratios toward
##      1, the tool has stopped doing the one thing it exists to do") it stops
##      reading mass exactly when a player is moving fastest. A ratio is only
##      worth anything on two props the player can SEE, so every sweep also
##      reports degrees off the crosshair and the fraction of the manoeuvre the
##      prop spent outside the camera frustum - see THE 450 deg/s BAR below.
##   G  sprinting in a straight line while carrying: does the lag SETTLE, or does
##      it run away? A prop whose speed ceiling is under SPRINT_SPEED can never
##      close the gap again, which is a different failure from lagging.
##   B  rapid direction REVERSALS - whip left, whip right, whip left - which is
##      where a spring rings if it is going to.
##   C  carrying while sprinting and strafing a circle.
##   D  scrolling the prop in and out WHILE flicking.
##   E  the no-jitter claim, on concrete AND on the launch ramp's slope.
##   F  release velocity: does letting go hand over real momentum?
##
## Mid-flick frames are captured for a 14.4 kg plank and a 760 kg wedge from the
## identical pose, so the lag can be LOOKED at and not only tabulated.
##
## =====================================================================
##  THE 450 deg/s RATIO BAR WAS REPLACED, AND HERE IS THE MEASUREMENT
## =====================================================================
## This scenario used to carry three ratio bars: 1.9x at 150 deg/s, 1.6x at 300
## and 1.4x at 450. The first two measure real play. THE THIRD MEASURES TWO PROPS
## THAT ARE NOT ON THE SCREEN, and case A now prints the evidence for that claim
## every single run rather than asserting it: at 450 deg/s the sweep reports, for
## the LIGHT prop - the denominator of the ratio, the one that is supposed to be
## the well-behaved control - its peak degrees off the crosshair and the percent
## of the flick it spent outside Camera3D.is_position_in_frustum(). Half the
## horizontal FOV is 53.8 deg at 1280x720. If that prop is past it for most of
## the manoeuvre then the ratio is comparing an off-screen prop with another
## off-screen prop, and tuning to raise it buys nothing a player can perceive.
##
## It is replaced, not deleted, by a bar that measures something a player can
## see and that the 450 bar was actively fighting: AT AN ORDINARY 150 deg/s PAN,
## A 760 kg PROP MUST STAY ON THE SCREEN. That is the check the shipped
## SPEED_FLOOR 0.30 failed (25.9% of the pan off-screen, 62.6 deg off-crosshair),
## and optimising the 450 ratio is exactly what bought that failure. Case A runs
## it a SECOND time with SPEED_FLOOR forced back to 0.30 and asserts the
## instrument still fires there, so this is a check that bites and not a check
## that cannot fail. Nothing at 150 or 300 deg/s was touched.

const CARRY_DIST := 4.6

var _player: Player
var _world: Node3D
var _beam: GripBeam
var _cam: Camera3D
var _half_fov_h := 0.0     ## degrees; past this the prop is off the side of the screen
var _down: Dictionary = {}


func run() -> void:
	_world = _tree.current_scene
	_player = _world.get_node("Player")
	_cam = _player.camera
	_beam = _player.get_node("Head/Camera3D/ToolMount/GripBeam")
	await frames(6)
	GripBeam.reset_tuning()
	var vp: Vector2 = _tree.root.get_visible_rect().size
	_half_fov_h = rad_to_deg(atan(tan(deg_to_rad(_cam.fov) * 0.5) * vp.x / vp.y))
	note("viewport %.0fx%.0f, fov %.1f deg vertical -> HALF-FOV %.1f deg horizontal"
			% [vp.x, vp.y, _cam.fov, _half_fov_h])
	note("MAX_SPEED %.1f  SPEED_REF %.1f  SPEED_ALPHA %.2f  SPEED_FLOOR %.2f"
			% [GripBeam.MAX_SPEED, GripBeam.SPEED_REF, GripBeam.SPEED_ALPHA,
			GripBeam.SPEED_FLOOR])
	note("walk %.1f m/s, sprint %.1f m/s" % [Player.WALK_SPEED, Player.SPRINT_SPEED])

	await _a_flick_rates()
	await _b_reversals()
	await _c_sprint_and_circle()
	await _d_scroll_while_flicking()
	await _e_jitter()
	await _f_release_velocity()
	await _g_sprint_runaway()

	GripBeam.reset_tuning()
	note("critic_grip_feel complete")


# =====================================================================
#  A. does mass still read at real flick speeds?
# =====================================================================
func _a_flick_rates() -> void:
	note("--- A. mass legibility vs flick rate -------------------------------")
	note("    prop 4.6 m out; each sweep lasts 0.70 s, so the arc grows with the")
	note("    rate. Predicted target speed = rate(rad/s) * 4.6 m.")
	note("    Every row also carries DEG OFF THE CROSSHAIR and OFF-SCREEN %,")
	note("    because a lag ratio between two props nobody can see is not a")
	note("    measurement of anything - see THE 450 deg/s BAR in this file.")
	var rows: Array = []
	for rate in [150.0, 300.0, 450.0]:
		var light := await _sweep("prop_barrel_plastic", rate, rate == 300.0)
		var heavy := await _sweep("prop_ramp_concrete", rate, rate == 300.0)
		var ratio: float = float(heavy["peak"]) / maxf(float(light["peak"]), 1e-4)
		rows.append({"rate": rate, "light": light, "heavy": heavy, "ratio": ratio})
		note("    %5.0f deg/s | target %5.2f m/s | light peak lag %6.3f m (%3.0f%% of"
				% [rate, deg_to_rad(rate) * CARRY_DIST, float(light["peak"]),
				100.0 * float(light["clamped"])])
		note("               | frames at MAX_SPEED) | heavy peak lag %6.3f m (%3.0f%%)"
				% [float(heavy["peak"]), 100.0 * float(heavy["clamped"])])
		note("               | LIGHT %5.1f deg off-crosshair, %5.1f%% off-screen"
				% [float(light["ang"]), float(light["off"])])
		note("               | HEAVY %5.1f deg off-crosshair, %5.1f%% off-screen"
				% [float(heavy["ang"]), float(heavy["off"])])
		note("               | HEAVY/LIGHT LAG RATIO = %.2fx" % ratio)

	var r150: float = float(rows[0]["ratio"])
	var r300: float = float(rows[1]["ratio"])
	var r450: float = float(rows[2]["ratio"])
	note("    ratio at 150 / 300 / 450 deg/s = %.2fx / %.2fx / %.2fx"
			% [r150, r300, r450])
	check("A mass reads at the builder's own 150 deg/s", r150 >= 1.9,
			"%.2fx" % r150)
	check("A mass STILL reads at 300 deg/s (a half-second 180 turn)",
			r300 >= 1.6, "%.2fx - it was %.2fx at 150 deg/s" % [r300, r150])
	check("A the light prop is not living on the speed clamp at 450 deg/s",
			float(rows[2]["light"]["clamped"]) < 0.15,
			"%.0f%% of the sweep at MAX_SPEED %.0f m/s"
			% [100.0 * float(rows[2]["light"]["clamped"]), GripBeam.MAX_SPEED])

	# -----------------------------------------------------------------
	#  WHY THERE IS NO 1.4x-AT-450 CHECK ANY MORE. This is the measurement,
	#  taken on this run, not a citation.
	# -----------------------------------------------------------------
	var l450: Dictionary = rows[2]["light"]
	note("")
	note("    THE RETIRED 450 deg/s RATIO BAR measured %.2fx this run, against the"
			% r450)
	note("    1.4x it used to demand: %s."
			% ("CLEARS IT, so this is not a bar being dropped because it failed"
			if r450 >= 1.4 else "does NOT clear it - see the note below"))
	note("    It is dropped because of the LIGHT prop, the DENOMINATOR of that")
	note("    ratio and the control the whole comparison rests on:")
	note("      at 450 deg/s the 14.2 kg barrel peaks %.1f deg off the crosshair"
			% float(l450["ang"]))
	note("      against a half-FOV of %.1f deg, and spends %.1f%% of the flick"
			% [_half_fov_h, float(l450["off"])])
	note("      outside the camera frustum entirely.")
	note("    A ratio between an off-screen prop and another off-screen prop is not")
	note("    a legibility measurement, and pushing it up is exactly what bought the")
	note("    sprint runaway case G measures. Replaced below by a bar on the pan")
	note("    rate people actually use.")
	check("A the retired 450 bar was measuring something OFF THE SCREEN",
			float(l450["ang"]) > _half_fov_h and float(l450["off"]) > 25.0,
			"the LIGHT control prop peaked %.1f deg off-crosshair (half-FOV %.1f) "
			% [float(l450["ang"]), _half_fov_h]
			+ "and was off-screen %.1f%% of the flick" % float(l450["off"]))

	# -----------------------------------------------------------------
	#  ...AND WHAT REPLACES IT: at an ordinary pan rate, a heavy prop must
	#  still be ON THE SCREEN. This is the failure SPEED_FLOOR 0.30 shipped.
	# -----------------------------------------------------------------
	var h150: Dictionary = rows[0]["heavy"]
	note("")
	note("    THE REPLACEMENT BAR: a 760 kg prop through an ORDINARY 150 deg/s pan")
	note("    stays on the screen. Measured %.1f deg off-crosshair (half-FOV %.1f),"
			% [float(h150["ang"]), _half_fov_h])
	note("    %.1f%% of the pan off-screen, ceiling %.2f m/s."
			% [float(h150["off"]), float(h150["ceiling"])])
	check("A ...and a 760 kg prop stays ON SCREEN through an ordinary 150 deg/s pan",
			float(h150["off"]) <= 1.0,
			"%.1f%% off-screen, peak %.1f deg off-crosshair (half-FOV %.1f)"
			% [float(h150["off"]), float(h150["ang"]), _half_fov_h])

	# The reintroduced defect. Same prop, same pan, SPEED_FLOOR back at the
	# value that shipped - if the instrument cannot see THAT, it is worthless.
	GripBeam.SPEED_FLOOR = 0.30
	var regress := await _sweep("prop_ramp_concrete", 150.0, false)
	GripBeam.reset_tuning()
	note("    CALIBRATION - the same pan with SPEED_FLOOR forced back to 0.30")
	note("    (ceiling %.2f m/s): %.1f deg off-crosshair, %.1f%% off-screen, lag %.3f m."
			% [float(regress["ceiling"]), float(regress["ang"]),
			float(regress["off"]), float(regress["peak"])])
	check("A ...and that bar BITES: at SPEED_FLOOR 0.30 the same pan loses the prop",
			float(regress["off"]) > 5.0,
			"%.1f%% off-screen at ceiling %.2f m/s vs %.1f%% at the shipped %.2f m/s"
			% [float(regress["off"]), float(regress["ceiling"]),
			float(h150["off"]), float(h150["ceiling"])])

	# -----------------------------------------------------------------
	#  The constant itself, as an identity rather than as a number.
	# -----------------------------------------------------------------
	var want_floor: float = Player.SPRINT_SPEED / GripBeam.MAX_SPEED
	note("")
	note("    SPEED_FLOOR = %.2f; SPRINT_SPEED / MAX_SPEED = %.1f / %.1f = %.4f"
			% [GripBeam.SPEED_FLOOR, Player.SPRINT_SPEED, GripBeam.MAX_SPEED,
			want_floor])
	check("A SPEED_FLOOR is SPRINT_SPEED / MAX_SPEED, not a taste number",
			absf(GripBeam.SPEED_FLOOR - want_floor) <= 0.006,
			"%.4f vs %.4f - if SPRINT_SPEED or MAX_SPEED moved, move this too"
			% [GripBeam.SPEED_FLOOR, want_floor])
	var slow := 0
	var slowest_id := ""
	var slowest := 999.0
	for id in Props.list_props():
		var mm: float = float(Props.prop_meta(id).get("mass", 0.0))
		if mm <= 0.0:
			continue
		var c: float = GripBeam.speed_ceiling(mm)
		if c < slowest:
			slowest = c
			slowest_id = id
		if c < Player.SPRINT_SPEED:
			slow += 1
	note("    slowest prop in the library: %s at %.2f m/s (sprint %.1f m/s)"
			% [slowest_id, slowest, Player.SPRINT_SPEED])
	check("A no prop in the library is slower on the beam than the player carrying it",
			slow == 0, "%d props have a ceiling under SPRINT_SPEED; slowest is %s "
			% [slow, slowest_id] + "at %.2f m/s" % slowest)
	# ...and the tunnelling guarantee stated as an inequality, here as well as in
	# grip_tunnel.gd, because it is what makes this constant safe to change.
	var over := 0
	for m in [0.5, 3.0, 14.2, 74.8, 216.8, 760.0, 1149.1, 100000.0]:
		if GripBeam.speed_ceiling(m) > GripBeam.MAX_SPEED + 1e-6:
			over += 1
	check("A the floor still only ever LOWERS the ceiling (tunnelling budget)",
			over == 0, "%d of 8 probe masses exceeded MAX_SPEED %.1f"
			% [over, GripBeam.MAX_SPEED])


## One sustained flick. Returns the builder's peak lag AND the two numbers a
## player actually experiences: peak degrees between the crosshair and the prop,
## and the percentage of the manoeuvre the prop spent outside the frustum
## (Camera3D.is_position_in_frustum, the engine's own answer, not an inference).
func _sweep(id: String, deg_per_s: float, want_shot: bool) -> Dictionary:
	var body := await _place(id)
	await _stand(Vector3(0.0, 0.0, CARRY_DIST), body)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	if _beam.held_body() != body:
		check("A sweep grabbed %s" % id, false, "nothing latched")
		await _clear()
		return {"peak": 0.0, "clamped": 1.0, "ang": 0.0, "off": 0.0, "ceiling": 0.0}
	var ceiling := GripBeam.speed_ceiling(float(body.get("mass")))
	await look(Vector2(0.0, -190.0), 10)
	await wait(1.5)
	var ref := _cam_local(body.global_position)

	var steps := int(0.70 * 60.0)
	var total_px := deg_to_rad(deg_per_s) * 0.70 / Player.MOUSE_SENSITIVITY
	var step := Vector2(-total_px / float(steps), 0.0)
	var peak := 0.0
	var clamped := 0
	var ang := 0.0
	var off := 0
	var n := 0
	var shot_at := int(steps * 0.6)
	for i in steps:
		var e := InputEventMouseMotion.new()
		e.relative = step
		e.screen_relative = step
		e.position = _tree.root.get_visible_rect().size * 0.5
		Input.parse_input_event(e)
		await _tree.physics_frame
		peak = maxf(peak, _carry_error(body, ref))
		ang = maxf(ang, _off_axis_deg(body))
		n += 1
		if not _cam.is_position_in_frustum(body.global_position):
			off += 1
		if body.linear_velocity.length() >= GripBeam.MAX_SPEED - 0.05:
			clamped += 1
		if want_shot and i == shot_at:
			await shot("midflick_%.0f_%s" % [deg_per_s, id])
	for i in 12:
		await _tree.physics_frame
		peak = maxf(peak, _carry_error(body, ref))
		ang = maxf(ang, _off_axis_deg(body))
		n += 1
		if not _cam.is_position_in_frustum(body.global_position):
			off += 1
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()
	return {"peak": peak, "clamped": float(clamped) / float(steps),
			"ang": ang, "off": 100.0 * float(off) / maxf(float(n), 1.0),
			"ceiling": ceiling}


## Degrees between where the player is pointing and where the prop actually is.
func _off_axis_deg(body: Node3D) -> float:
	var to_prop := body.global_position - _cam.global_position
	if to_prop.length_squared() < 1e-6:
		return 0.0
	return rad_to_deg((-_cam.global_basis.orthonormalized().z).angle_to(to_prop.normalized()))


# =====================================================================
#  B. whip it back and forth
# =====================================================================
## A single step cannot show pumping. Three hard reversals can: the prop is
## still travelling one way when the beam target reverses, so the spring is
## loaded against its own momentum every time.
func _b_reversals() -> void:
	note("--- B. rapid direction reversals -----------------------------------")
	for id in ["prop_barrel_plastic", "prop_ramp_concrete"]:
		var body := await _place(id)
		await _stand(Vector3(0.0, 0.0, CARRY_DIST), body)
		await mouse_button(MOUSE_BUTTON_LEFT, true)
		await frames(3)
		if _beam.held_body() != body:
			check("B reversal run grabbed %s" % id, false, "nothing latched")
			await _clear()
			continue
		await look(Vector2(0.0, -190.0), 10)
		await wait(1.5)
		var ref := _cam_local(body.global_position)
		var peak := 0.0
		var peak_speed := 0.0
		var s_dir := 1.0
		# four 40-degree flicks in alternating directions, 0.18 s each
		for f in 4:
			var steps := 11
			var px := s_dir * deg_to_rad(40.0) / Player.MOUSE_SENSITIVITY / float(steps)
			for i in steps:
				var e := InputEventMouseMotion.new()
				e.relative = Vector2(px, 0.0)
				e.screen_relative = e.relative
				e.position = _tree.root.get_visible_rect().size * 0.5
				Input.parse_input_event(e)
				await _tree.physics_frame
				peak = maxf(peak, _carry_error(body, ref))
				peak_speed = maxf(peak_speed, body.linear_velocity.length())
			s_dir = -s_dir
		# now hold still and watch it come home
		var track: Array[float] = []
		for i in 150:
			await _tree.physics_frame
			track.append(_carry_error(body, ref))
			peak_speed = maxf(peak_speed, body.linear_velocity.length())
		var settled: float = track[track.size() - 1]
		# count how many times the error turned back UP after starting to fall
		var rev := 0
		var falling := false
		for i in range(1, track.size()):
			var d: float = track[i] - track[i - 1]
			if d < -0.002:
				falling = true
			elif falling and d > 0.004:
				rev += 1
				falling = false
		note("    %-22s peak error %.3f m, peak speed %.2f m/s, settles to %.4f m,"
				% [id, peak, peak_speed, settled])
		note("                           %d rebound(s) on the way home" % rev)
		check("B %s comes home after four hard reversals" % id, settled < 0.12,
				"%.4f m of residual error after 2.5 s" % settled)
		check("B %s does not ring on the way home" % id, rev <= 1,
				"%d rebounds" % rev)
		await shot("after_reversals_%s" % id)
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await _clear()


# =====================================================================
#  C. sprinting and strafing while carrying
# =====================================================================
func _c_sprint_and_circle() -> void:
	note("--- C. sprinting, jumping and circling while carrying --------------")
	var body := await _place("prop_crate_wood")
	await _stand(Vector3(0.0, 0.0, 3.8), body)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	check("C grabbed the crate", _beam.held_body() == body)
	await look(Vector2(0.0, -170.0), 10)
	await wait(1.5)
	var ref := _cam_local(body.global_position)

	# strafe a circle: hold D and yaw at 60 deg/s for 2 s, sprinting
	await key(KEY_SHIFT, true)
	await key(KEY_D, true)
	var peak := 0.0
	var t := 0.0
	var px := deg_to_rad(60.0) / Player.MOUSE_SENSITIVITY / 60.0
	while t < 2.0:
		var e := InputEventMouseMotion.new()
		e.relative = Vector2(-px, 0.0)
		e.screen_relative = e.relative
		e.position = _tree.root.get_visible_rect().size * 0.5
		Input.parse_input_event(e)
		await _tree.physics_frame
		t += 1.0 / 60.0
		peak = maxf(peak, _carry_error(body, ref))
	await shot("sprint_strafe_carry")
	# ...and jump out of it
	await tap(KEY_SPACE, 0.08)
	var max_vy := -99.0
	t = 0.0
	while t < 1.6:
		await _tree.physics_frame
		t += 1.0 / 60.0
		peak = maxf(peak, _carry_error(body, ref))
		max_vy = maxf(max_vy, _player.velocity.y)
	await key(KEY_D, false)
	await key(KEY_SHIFT, false)
	await wait(1.2)
	var settled := _carry_error(body, ref)
	note("    sprint-strafing a circle: peak carry error %.3f m, settles to %.4f m"
			% [peak, settled])
	note("    peak player vy %.3f m/s (jump is %.1f), still held=%s"
			% [max_vy, Player.JUMP_VELOCITY, _beam.held_body() == body])
	check("C the prop stays with you through a sprinting strafe-circle",
			peak < 1.6, "peak error %.3f m" % peak)
	check("C ...and comes back to the carry point", settled < 0.15,
			"%.4f m" % settled)
	check("C ...and you never lose it", _beam.held_body() == body)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()


# =====================================================================
#  D. scrolling in and out while flicking
# =====================================================================
func _d_scroll_while_flicking() -> void:
	note("--- D. scrolling the prop in and out mid-flick ---------------------")
	var body := await _place("prop_sphere_metal")
	await _stand(Vector3(0.0, 0.0, 4.0), body)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	check("D grabbed the steel ball", _beam.held_body() == body)
	await look(Vector2(0.0, -190.0), 10)
	await wait(1.5)
	var peak_speed := 0.0
	var min_head := 99.0
	var t := 0.0
	var px := deg_to_rad(200.0) / Player.MOUSE_SENSITIVITY / 60.0
	var dir := 1.0
	while t < 3.0:
		var e := InputEventMouseMotion.new()
		e.relative = Vector2(dir * px, 0.0)
		e.screen_relative = e.relative
		e.position = _tree.root.get_visible_rect().size * 0.5
		Input.parse_input_event(e)
		if fmod(t, 0.5) < 1.0 / 60.0:
			dir = -dir
			await scroll(t < 1.5, 3)
		await _tree.physics_frame
		t += 1.0 / 60.0
		peak_speed = maxf(peak_speed, body.linear_velocity.length())
		min_head = minf(min_head,
				body.global_position.distance_to(_player.aim_origin()))
	note("    flicking at 200 deg/s while scrolling: peak speed %.2f m/s, closest"
			% peak_speed)
	note("    approach to the head %.3f m (MIN_DIST %.2f), hold_dist ended %.2f m"
			% [min_head, GripBeam.MIN_DIST, _beam.hold_distance()])
	check("D scrolling mid-flick never brings the prop into your face",
			min_head > GripBeam.MIN_DIST - 0.55,
			"closest %.3f m vs MIN_DIST %.2f" % [min_head, GripBeam.MIN_DIST])
	check("D ...and never exceeds the speed ceiling",
			peak_speed <= GripBeam.MAX_SPEED + 0.5, "%.2f m/s" % peak_speed)
	check("D ...and you still have it", _beam.held_body() == body)
	await shot("scroll_while_flicking")
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()


# =====================================================================
#  E. jitter, on flat concrete and on a slope
# =====================================================================
func _e_jitter() -> void:
	note("--- E. jitter while pressed into geometry --------------------------")
	var flat := await _jitter_run(Vector3(0.0, Yard.PLAZA_Y, 0.0), "plaza")
	note("    pressed into flat plaza: rms %.5f m, worst %.5f m" % [flat[0], flat[1]])
	check("E no jitter on flat concrete (builder claims rms 0.00001)",
			flat[0] < 0.005, "rms %.5f m" % flat[0])

	# the launch ramp: a real slope, where a prop wants to slide out from under
	# the beam and the beam wants to hold it still
	var ramp_mid := Vector3(Yard.LR_X, Yard.GRASS_Y + Yard.LR_RISE * 0.5,
			(Yard.LR_LOW_Z + Yard.LR_HIGH_Z) * 0.5)
	var slope := await _jitter_run(ramp_mid, "launch_ramp")
	note("    pressed into the launch ramp slope: rms %.5f m, worst %.5f m"
			% [slope[0], slope[1]])
	check("E no jitter on a slope either", slope[0] < 0.02,
			"rms %.5f m on the ramp" % slope[0])


func _jitter_run(at: Vector3, label: String) -> Array:
	var crate := Props.spawn("prop_crate_wood", Transform3D(Basis.IDENTITY,
			at + Vector3(0.0, 1.2, 0.0)))
	_player.velocity = Vector3.ZERO
	_player.global_position = at + Vector3(0.0, 0.35, 3.0)
	await frames(3)
	await settle([crate], 8.0)
	_player.look_at_point(crate.global_position)
	await frames(3)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	if _beam.held_body() != crate:
		check("E %s jitter run grabbed the crate" % label, false)
		await _clear()
		return [99.0, 99.0]
	await look(Vector2(0.0, 110.0), 8)     # press it down into the surface
	await wait(1.0)
	var samples: Array = []
	var t := 0.0
	while t < 2.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		samples.append(crate.global_position)
	var mean := Vector3.ZERO
	for s in samples:
		mean += s
	mean /= float(samples.size())
	var sq := 0.0
	var worst := 0.0
	for s in samples:
		var d: float = (s - mean).length()
		sq += d * d
		worst = maxf(worst, d)
	await shot("jitter_%s" % label)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()
	return [sqrt(sq / float(samples.size())), worst]


# =====================================================================
#  F. does letting go hand over real momentum?
# =====================================================================
func _f_release_velocity() -> void:
	note("--- F. release hands over real velocity ----------------------------")
	var body := await _place("prop_barrel_plastic")
	await _stand(Vector3(0.0, 0.0, 4.2), body)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	check("F grabbed the barrel", _beam.held_body() == body)
	await look(Vector2(0.0, -190.0), 10)
	await wait(1.5)
	# swing it hard, then let go at the top of the swing
	var px := deg_to_rad(320.0) / Player.MOUSE_SENSITIVITY / 60.0
	var t := 0.0
	while t < 0.5:
		var e := InputEventMouseMotion.new()
		e.relative = Vector2(-px, 0.0)
		e.screen_relative = e.relative
		e.position = _tree.root.get_visible_rect().size * 0.5
		Input.parse_input_event(e)
		await _tree.physics_frame
		t += 1.0 / 60.0
	var v_at_release := body.linear_velocity
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _tree.physics_frame
	var v_after := body.linear_velocity
	var p0 := body.global_position
	var flew := 0.0
	t = 0.0
	while t < 1.5:
		await _tree.physics_frame
		t += 1.0 / 60.0
		flew = maxf(flew, p0.distance_to(body.global_position))
	note("    velocity the frame before release %.2f m/s, the frame after %.2f m/s"
			% [v_at_release.length(), v_after.length()])
	note("    it travelled %.2f m in the 1.5 s after being let go" % flew)
	check("F releasing keeps the prop's momentum",
			v_after.length() > v_at_release.length() * 0.8,
			"%.2f -> %.2f m/s" % [v_at_release.length(), v_after.length()])
	check("F ...and it actually flies", flew > 2.0, "%.2f m" % flew)
	await shot("thrown")
	await _clear()


# =====================================================================
#  G. sprinting in a straight line: does the lag SETTLE or RUN AWAY?
# =====================================================================
## A LAG AND A RUNAWAY ARE DIFFERENT FAILURES AND ONLY ONE OF THEM IS A TUNING
## CHOICE. While you sprint, the carry point moves away from the prop at
## SPRINT_SPEED forever. If the prop's speed ceiling is above that, the gap
## opens until the spring's pull balances the difference and then STOPS - that is
## a lag, and a heavy prop is supposed to have one. If the ceiling is BELOW
## SPRINT_SPEED the gap opens at a constant rate that nothing can close, so the
## prop just recedes for as long as you keep running: it leaves the screen, and
## when you stop it takes seconds to come back. No amount of skill helps.
##
## The instrument is the second half of the sprint against the first: lag at
## t=1.25 s minus lag at t=0.625 s. A settled lag reads about zero. A runaway
## reads the ceiling deficit times 0.625 s. Measured at SPEED_FLOOR 0.30 the
## 760 kg ramp opened +3.39 m over that window and was still opening.
func _g_sprint_runaway() -> void:
	note("--- G. sprinting in a straight line while carrying -----------------")
	note("    ceiling(760 kg) = %.2f m/s against SPRINT_SPEED %.1f m/s"
			% [GripBeam.speed_ceiling(760.0), Player.SPRINT_SPEED])
	var shipped := await _sprint_run("prop_ramp_concrete")
	note("    SHIPPED  (floor %.2f, ceiling %.2f m/s): lag %.2f -> %.2f m over the"
			% [GripBeam.SPEED_FLOOR, float(shipped["ceiling"]),
			float(shipped["mid"]), float(shipped["end"])])
	note("             last 1.25 s, %+.2f m; %.1f%% of the sprint off-screen; home in %s"
			% [float(shipped["growth"]), float(shipped["off"]),
			("%.2f s" % float(shipped["home"])) if float(shipped["home"]) >= 0.0
			else "NEVER in 5 s"])
	check("G a 760 kg prop's sprint lag SETTLES instead of running away",
			float(shipped["growth"]) <= 0.35,
			"opened %+.2f m over 1.25 s (%.2f -> %.2f m) at ceiling %.2f m/s vs "
			% [float(shipped["growth"]), float(shipped["mid"]), float(shipped["end"]),
			float(shipped["ceiling"])] + "SPRINT_SPEED %.1f" % Player.SPRINT_SPEED)
	check("G ...and it comes back to you when you stop running",
			float(shipped["home"]) >= 0.0 and float(shipped["home"]) < 2.5,
			"back within 0.25 m after %s"
			% (("%.2f s" % float(shipped["home"])) if float(shipped["home"]) >= 0.0
			else "NEVER in 5 s"))

	# The reintroduced defect: the identical run at the floor that shipped.
	GripBeam.SPEED_FLOOR = 0.30
	var broken := await _sprint_run("prop_ramp_concrete")
	GripBeam.reset_tuning()
	note("    CALIBRATION (floor 0.30, ceiling %.2f m/s - BELOW sprint): lag %.2f ->"
			% [float(broken["ceiling"]), float(broken["mid"])])
	note("             %.2f m, %+.2f m; %.1f%% off-screen; home in %s"
			% [float(broken["end"]), float(broken["growth"]), float(broken["off"]),
			("%.2f s" % float(broken["home"])) if float(broken["home"]) >= 0.0
			else "NEVER in 5 s"])
	check("G ...and this check BITES: at SPEED_FLOOR 0.30 the same sprint runs away",
			float(broken["growth"]) > 1.0,
			"opened %+.2f m against the shipped %+.2f m"
			% [float(broken["growth"]), float(shipped["growth"])])


func _sprint_run(id: String) -> Dictionary:
	var body := await _place(id)
	# Stand behind it, grab it, then turn 180 and sprint AWAY, dragging it.
	await _stand(Vector3(0.0, 0.0, 4.4), body)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	if _beam.held_body() != body:
		check("G sprint grabbed %s" % id, false, "nothing latched")
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await _clear()
		return {"mid": 0.0, "end": 0.0, "growth": 0.0, "off": 0.0, "home": -1.0,
				"ceiling": 0.0}
	var ceiling := GripBeam.speed_ceiling(float(body.get("mass")))
	await look(Vector2(0.0, -120.0), 10)
	await wait(1.5)
	var ref := _cam_local(body.global_position)
	await look(Vector2(deg_to_rad(180.0) / Player.MOUSE_SENSITIVITY, 0.0), 24)
	await wait(2.0)
	_hold(KEY_W, true)
	_hold(KEY_SHIFT, true)
	var mid := 0.0
	var end := 0.0
	var off := 0
	for i in 150:
		await _tree.physics_frame
		var lag := _carry_error(body, ref)
		if i == 74:
			mid = lag
		if i == 149:
			end = lag
		if not _cam.is_position_in_frustum(body.global_position):
			off += 1
	_hold(KEY_SHIFT, false)
	_hold(KEY_W, false)
	await shot("sprint_carry_%s_floor%.2f" % [id, GripBeam.SPEED_FLOOR])
	var home := -1.0
	var t := 0.0
	for i in 300:
		await _tree.physics_frame
		t += 1.0 / 60.0
		if home < 0.0 and _carry_error(body, ref) < 0.25:
			home = t
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()
	return {"mid": mid, "end": end, "growth": end - mid,
			"off": 100.0 * float(off) / 150.0, "home": home, "ceiling": ceiling}


## Key holds that survive across awaits (Scenario.key() is fine, but a repeated
## press of an already-held key re-triggers `just_pressed` and would re-jump).
func _hold(code: Key, down: bool) -> void:
	if bool(_down.get(code, false)) == down:
		return
	_down[code] = down
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)


# =====================================================================
#  plumbing
# =====================================================================
func _place(id: String) -> RigidBody3D:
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


func _cam_local(w: Vector3) -> Vector3:
	return _cam.global_basis.orthonormalized().inverse() * (w - _cam.global_position)


func _carry_error(body: Node3D, ref_local: Vector3) -> float:
	var want := _cam.global_position + _cam.global_basis.orthonormalized() * ref_local
	return body.global_position.distance_to(want)
