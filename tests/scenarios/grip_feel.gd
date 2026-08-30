extends Scenario
## GRIP BEAM — THE FEEL, MEASURED. This is the important one.
##
## The brief: "heavy props visibly lag the beam and swing slightly behind your
## aim; light props snap to it... the prop settles without oscillating -
## critically damped, not bouncy, not sluggish... held props still collide with
## the world; you can push a crate into a wall and it stops... no jitter when a
## held prop rests against geometry." Every clause of that is a measurement here,
## and every measurement is printed into the results JSON with note() so a critic
## can read the numbers rather than take a builder's word.
##
## THE TRACKING MEASUREMENT. While a body is carried its resting offset from the
## camera is CONSTANT IN CAMERA SPACE, so the honest error is
##
##     error = |body.position - (cam.position + cam.basis * offset_at_grab)|
##
## which needs nothing from inside the tool.
##
## THE OVERSHOOT MEASUREMENT is what proves critical damping. A step is put into
## the carry point with ONE mouse motion event, the prop's position is sampled
## every physics frame, and its progress along the step is s = (P-P0).u / |Pf-P0|.
## max(s) - 1 is how far past the target it sailed. A ringing spring shows up
## here as several per cent; a critically damped one shows up as zero. The
## shipped constants were chosen off exactly this measurement swept across a
## grid - see tests/scenarios/grip_tune.gd and the ZETA block in grip_beam.gd.

const LIFT_PX := -190.0
## The mass-lag sweep: 60 deg over 24 physics frames = 150 deg/s, a hard flick.
## Long enough that both props reach steady-state lag instead of the sweep simply
## ending first, which is what a short flick does - it clips the heavy prop's lag
## at the total arc length and squashes the ratio toward 1.
const SWEEP_PX := -476.0
const SWEEP_STEPS := 24
## The step used for the overshoot measurement: 15 deg, ~1 m at the carry
## distance. Deliberately small - see the header of grip_tune.gd. A 30 deg step
## asks a light prop for more acceleration than MAX_ACCEL allows, and then what
## is being measured is the clamp, not the damping.
const STEP_DEG := 15.0
const OVERSHOOT_TOL_PCT := 2.0

## ------------------------------------------------------------ section 5 ----
## THE FAST WHEEL SPIN. 14 notches is 7.70 m of demand against a 7.55 m range,
## so ONE spin asks the carry point to cross the whole of it and land on the
## clamp at the far end - which is what a real flick of a free-running wheel
## does, and what `Scenario.scroll()` could never say.
const SPIN_NOTCHES := 14
## The tunnelling budget, restated here because a scroll is one of the two ways
## a player can ask the beam for more speed than it has. `grip_tunnel` holds the
## same number at five sites; this holds it under the gesture.
const SPIN_STEP_BUDGET := 0.300
## HOW FAR PAST THE FAR CLAMP THE PROP MAY SAIL. The carry point stops dead at
## MAX_DIST / MIN_DIST; a prop that arrives there with metres a second still on
## it flies past and comes back, which is the "it goes crazy" the player
## reported. A third of a metre is a fifth of the prop's own width and is not
## readable as a lurch; anything approaching a metre plainly is.
const SPIN_LURCH_TOL := 0.35
## A SINGLE NOTCH MUST STILL FEEL INSTANT. The linear spring's own 5% settling
## time for a light prop is 0.150 s (see the ZETA table in grip_beam.gd), so a
## carry point that has finished moving well inside a third of a second is
## finished before the prop it is steering has arrived, and the player cannot
## tell the difference. This is the check that fails if a scroll fix is bought
## by making ordinary scrolling mushy.
const NOTCH_TIME_TOL := 0.35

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

	await _test_mass_lag()
	await _test_overshoot()
	await _test_no_jitter()
	await _test_scroll_spin()
	await _test_wall()

	note("grip_feel complete")


# =====================================================================
#  1. MASS IS LEGIBLE THROUGH THE TOOL
# =====================================================================
## Identical sweep, identical geometry, three props from 14 kg to 760 kg.
func _test_mass_lag() -> void:
	note("--- 1. does mass actually change the feel? -------------------------")
	var light := await _lag_run("prop_barrel_plastic")
	var mid := await _lag_run("prop_sphere_metal")
	var heavy := await _lag_run("prop_ramp_concrete")

	for r in [light, mid, heavy]:
		note("    %-22s %6.1f kg | peak lag %.3f m | settled %.3f m | gain %.3f"
				% [r["id"], float(r["mass"]), float(r["peak"]), float(r["settled"]),
				GripBeam.mass_factor(float(r["mass"]))])

	var ratio: float = float(heavy["peak"]) / maxf(float(light["peak"]), 0.0001)
	var ratio_mid: float = float(mid["peak"]) / maxf(float(light["peak"]), 0.0001)
	note("    heavy/light peak lag ratio = %.2fx on a %.1fx mass ratio;"
			% [ratio, float(heavy["mass"]) / float(light["mass"])])
	note("    155 kg steel ball / 14 kg barrel = %.2fx (predicted %.2fx from sqrt of"
			% [ratio_mid, sqrt(GripBeam.mass_factor(float(light["mass"]))
			/ GripBeam.mass_factor(float(mid["mass"])))])
	note("    the spring-gain ratio, which is what the design says it should be)")

	# Thresholds come from the design table in scripts/tools/grip_beam.gd, not
	# from whatever the first run happened to print: predicted lag is 2*v/w_eff
	# with v = 12 m/s, so ~0.9 m light and ~2.4 m heavy, ratio ~2.5x.
	check("the heavy prop visibly lags the beam more than the light one",
			ratio >= 1.9, "peak lag %.3f m vs %.3f m = %.2fx"
			% [float(heavy["peak"]), float(light["peak"]), ratio])
	check("the 155 kg steel ball lags measurably more than the 14 kg barrel too",
			ratio_mid >= 1.25, "%.3f m vs %.3f m = %.2fx"
			% [float(mid["peak"]), float(light["peak"]), ratio_mid])
	check("the lag on the heavy prop is big enough to SEE (>= 1.4 m at 4.6 m out)",
			float(heavy["peak"]) >= 1.4, "%.3f m" % float(heavy["peak"]))
	check("the light prop tracks the beam tightly through the same sweep",
			float(light["peak"]) <= 1.15, "%.3f m" % float(light["peak"]))
	check("...but the heavy prop still ARRIVES", float(heavy["settled"]) < 0.15,
			"%.3f m after 1.5 s" % float(heavy["settled"]))
	check("...and so does the light one", float(light["settled"]) < 0.10,
			"%.3f m after 1.5 s" % float(light["settled"]))


func _lag_run(id: String) -> Dictionary:
	var body := await _place_prop(id)
	await _stand(Vector3(0.0, 0.0, 4.6), body)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(2)
	if _beam.held_body() != body:
		check("mass-lag run grabbed %s" % id, false, "nothing latched")
		# RELEASE THE BUTTON AND READ THE MASS BEFORE `_clear()` FREES THE PROP.
		# Both were bugs in this early-return path and both made a single failed
		# grab poison the rest of the run: the mouse stayed DOWN for every later
		# section, and `body.mass` after the free printed a SCRIPT ERROR per run.
		var m0: float = body.mass
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await _clear()
		return {"id": id, "mass": m0, "peak": 0.0, "settled": 99.0}
	await look(Vector2(0.0, LIFT_PX), 10)
	await wait(1.4)
	var ref := _cam_local(body.global_position)

	# The sweep, sampled every frame so the PEAK lag is real and not an artefact
	# of when the sampling happened to land.
	var peak := 0.0
	var step := Vector2(SWEEP_PX / float(SWEEP_STEPS), 0.0)
	for i in SWEEP_STEPS:
		var e := InputEventMouseMotion.new()
		e.relative = step
		e.screen_relative = step
		e.position = _tree.root.get_visible_rect().size * 0.5
		Input.parse_input_event(e)
		await _tree.physics_frame
		peak = maxf(peak, _carry_error(body, ref))
	for i in 18:
		await _tree.physics_frame
		peak = maxf(peak, _carry_error(body, ref))
	await shot("lag_%s" % id)
	await wait(1.5)
	var settled := _carry_error(body, ref)
	var mass := body.mass
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()
	return {"id": id, "mass": mass, "peak": peak, "settled": settled}


# =====================================================================
#  2. IT SETTLES WITHOUT OSCILLATING
# =====================================================================
func _test_overshoot() -> void:
	note("--- 2. critical damping: does it ring? -----------------------------")
	note("    FREQ %.1f  ZETA %.2f  (chosen by the sweep in grip_tune.gd)"
			% [GripBeam.FREQ, GripBeam.ZETA])
	var light := await _step_run("prop_barrel_plastic")
	var heavy := await _step_run("prop_ramp_concrete")

	for r in [light, heavy]:
		note("    %-22s %6.1f kg | step %.3f m | overshoot %+.2f %% (%.1f mm) |"
				% [r["id"], float(r["mass"]), float(r["step"]),
				float(r["overshoot"]), float(r["overshoot"]) * float(r["step"]) * 10.0])
		note("                           | 5%% settling %.3f s | 90%% rise %.3f s | reversals %d"
				% [float(r["settle"]), float(r["rise"]), int(r["reversals"])])

	check("the light prop does not overshoot the carry point",
			float(light["overshoot"]) <= OVERSHOOT_TOL_PCT,
			"%.2f %% of a %.2f m step (tol %.1f %%)"
			% [float(light["overshoot"]), float(light["step"]), OVERSHOOT_TOL_PCT])
	check("the heavy prop does not overshoot the carry point either",
			float(heavy["overshoot"]) <= OVERSHOOT_TOL_PCT,
			"%.2f %% of a %.2f m step (tol %.1f %%)"
			% [float(heavy["overshoot"]), float(heavy["step"]), OVERSHOOT_TOL_PCT])
	# Overshoot alone could hide a slow wobble that never crosses the target, so
	# count direction reversals along the step axis after the prop first arrives.
	# A damped spring arrives once; a ringing one turns round repeatedly.
	check("the light prop arrives ONCE - it does not oscillate about the target",
			int(light["reversals"]) <= 1, "%d reversals after arrival" % int(light["reversals"]))
	check("the heavy prop arrives once too", int(heavy["reversals"]) <= 1,
			"%d reversals after arrival" % int(heavy["reversals"]))
	check("...and both converge quickly rather than creeping in",
			float(light["settle"]) < 0.6 and float(heavy["settle"]) < 1.2,
			"light %.3f s, heavy %.3f s to within 5%%"
			% [float(light["settle"]), float(heavy["settle"])])


func _step_run(id: String) -> Dictionary:
	var body := await _place_prop(id)
	await _stand(Vector3(0.0, 0.0, 3.6), body)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(2)
	if _beam.held_body() != body:
		check("overshoot run grabbed %s" % id, false, "nothing latched")
		var m0: float = body.mass
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await _clear()
		return {"id": id, "mass": m0, "step": 0.0, "overshoot": 99.0,
				"settle": 99.0, "rise": 99.0, "reversals": 99}
	# Well clear of the plaza: a prop touching the ground is under the contact
	# acceleration ceiling, and then this measures the contact blend, not the spring.
	await look(Vector2(0.0, -230.0), 10)
	await wait(1.6)

	var p0 := body.global_position
	await look(Vector2(deg_to_rad(STEP_DEG) / Player.MOUSE_SENSITIVITY, 0.0), 1)
	var track: Array[Vector3] = []
	var t := 0.0
	while t < 2.6:
		await _tree.physics_frame
		t += 1.0 / 60.0
		track.append(body.global_position)
	var mass := body.mass
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()

	var pf: Vector3 = track[track.size() - 1]
	var d := pf - p0
	var length := d.length()
	if length < 0.25:
		return {"id": id, "mass": mass, "step": length, "overshoot": 99.0,
				"settle": 99.0, "rise": 99.0, "reversals": 99}
	var u := d / length
	var dt := 1.0 / 60.0
	var over := 0.0
	var settle := 0.0
	var rise := -1.0
	var arrived := -1
	var s_prev := 0.0
	var dir_prev := 0
	var reversals := 0
	for i in track.size():
		var s: float = (track[i] - p0).dot(u) / length
		over = maxf(over, s - 1.0)
		if rise < 0.0 and s >= 0.90:
			rise = float(i) * dt
		if arrived < 0 and s >= 0.98:
			arrived = i
		if absf(s - 1.0) > 0.05:
			settle = float(i + 1) * dt
		if arrived >= 0 and i > arrived:
			var dsig: float = s - s_prev
			var dir: int = 0 if absf(dsig) < 1e-5 else (1 if dsig > 0.0 else -1)
			if dir != 0 and dir_prev != 0 and dir != dir_prev:
				reversals += 1
			if dir != 0:
				dir_prev = dir
		s_prev = s
	return {"id": id, "mass": mass, "step": length, "overshoot": over * 100.0,
			"settle": settle, "rise": rise if rise >= 0.0 else 99.0,
			"reversals": reversals}


# =====================================================================
#  3. no jitter, held against the ground
# =====================================================================
## The beam is deliberately aimed BELOW the plaza so it is pressing the crate
## into the concrete for the whole two seconds. A controller that fights the
## ground shows up here as a buzz; one that ignores contact shows up as the crate
## sinking.
func _test_no_jitter() -> void:
	note("--- 3. no jitter while pressed into the ground ---------------------")
	var crate := await _place_prop("prop_crate_wood")
	await _stand(Vector3(0.0, 0.0, 3.0), crate)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(2)
	check("grabbed the crate for the jitter test", _beam.held_body() == crate)
	await look(Vector2(0.0, 100.0), 8)     # pitch down ~13 deg: target under the plaza
	await wait(0.8)
	await shot("pressed_into_the_ground")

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
	var var_sum := 0.0
	var worst := 0.0
	for s in samples:
		var d: float = (s - mean).length()
		var_sum += d * d
		worst = maxf(worst, d)
	var rms := sqrt(var_sum / float(samples.size()))
	note("    %d physics samples over 2.0 s: rms deviation %.5f m, worst %.5f m"
			% [samples.size(), rms, worst])
	check("a held prop resting on the ground does not jitter (rms < 5 mm)",
			rms < 0.005, "rms %.5f m over %d frames" % [rms, samples.size()])
	check("...and never twitches more than 2 cm", worst < 0.02,
			"worst excursion %.5f m" % worst)
	check("...and does not sink through the plaza",
			crate.global_position.y > Yard.PLAZA_Y - 0.05,
			"y=%.3f" % crate.global_position.y)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()


# =====================================================================
#  4. a held prop still collides with the world
# =====================================================================
## Drive a held crate into a dev wall by scrolling the beam target straight
## through it. The crate must stop at the wall, stay stopped, and the solver must
## stay sane - no tunnelling, no launch, no NaN.
func _test_wall() -> void:
	note("--- 4. a held prop stops at a wall, it does not pass through -------")
	var wall_face: float = Yard.TW_X - Yard.TW_THICK * 0.5
	var z := -6.0
	var crate := Props.spawn("prop_crate_wood", Transform3D(Basis.IDENTITY,
			Vector3(wall_face - 3.2, Yard.GRASS_Y + 0.5, z)))
	_player.velocity = Vector3.ZERO
	_player.global_position = Vector3(wall_face - 6.4, Yard.GRASS_Y + 0.05, z)
	await frames(3)
	await wait(0.4)
	await settle([crate], 6.0)
	_player.look_at_point(crate.global_position)
	await frames(3)

	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(2)
	check("grabbed a crate in front of the dev wall", _beam.held_body() == crate)

	# Level the beam EXACTLY, computed from the real geometry rather than by eye.
	# Two reasons. The dev wall stands on a 0.4 m plinth that sticks 0.9 m further
	# out than the wall face, so a crate shoved along the ground never reaches the
	# wall at all - it stops on the plinth, which is correct physics and a useless
	# test. And a beam left even 2 degrees off horizontal drives the crate steadily
	# up or down the wall face, so "is it still moving?" stops meaning anything.
	var d := crate.global_position - _player.aim_origin()
	var pitch_now := atan2(d.y, Vector2(d.x, d.z).length())
	await look(Vector2(0.0, pitch_now / Player.MOUSE_SENSITIVITY), 12)
	await wait(1.2)
	note("    levelled the beam: camera pitch %.3f deg, crate lifted to y=%.2f"
			% [rad_to_deg(_player.pitch), crate.global_position.y])
	await scroll(true, 10)     # beam target 5.5 m out, well past the wall face

	var max_speed := 0.0
	var deepest := -1e9
	var mid_speed := 0.0
	var t := 0.0
	while t < 3.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		max_speed = maxf(max_speed, crate.linear_velocity.length())
		deepest = maxf(deepest, crate.global_position.x)
		if absf(t - 1.5) < 0.01:
			mid_speed = crate.linear_velocity.length()
	var jammed_speed: float = crate.linear_velocity.length()
	var x := crate.global_position.x
	var contact := wall_face - 0.5
	var far_face: float = Yard.TW_X + Yard.TW_THICK * 0.5
	note("    wall spans x=%.2f..%.2f; the crate's half-width is 0.50, so resting"
			% [wall_face, far_face])
	note("    contact is x=%.2f. Crate ended at x=%.3f (deepest %.3f), peak speed %.2f m/s"
			% [contact, x, deepest, max_speed])
	note("    peak overlap on impact %.3f m, resting overlap %.3f m"
			% [deepest - contact, x - contact])
	check("the held crate never gets through to the far side of the wall",
			deepest < far_face - 0.5,
			"deepest centre x=%.3f, far face x=%.2f" % [deepest, far_face])
	check("impact overlap recovers - it is a solver frame, not a tunnel",
			deepest - contact < 0.30 and absf(x - contact) < 0.10,
			"peak overlap %.3f m, resting overlap %.3f m" % [deepest - contact, x - contact])
	check("...and it is pressed on the wall, not bounced away", x > wall_face - 1.2,
			"x=%.3f" % x)
	check("the solver stays sane while the prop is jammed",
			max_speed <= GripBeam.MAX_SPEED and jammed_speed < 0.2
			and is_finite(x) and is_finite(crate.global_position.y),
			"peak speed %.2f m/s during the shove, %.4f m/s once jammed"
			% [max_speed, jammed_speed])
	check("...and does not pump energy while it is jammed",
			jammed_speed <= mid_speed + 0.2,
			"%.4f m/s at t=1.5 s vs %.4f m/s at t=3.0 s" % [mid_speed, jammed_speed])
	check("...and the player is not launched by their own prop",
			_player.global_position.distance_to(
					Vector3(wall_face - 6.4, _player.global_position.y, z)) < 0.6,
			"player at %s" % _player.global_position)
	await shot("jammed_against_the_dev_wall")

	# Drag it sideways along the wall - it must slide, not tunnel.
	await look(Vector2(150.0, 0.0), 12)
	await wait(1.2)
	check("dragging along the wall keeps it outside",
			crate.global_position.x < wall_face - 0.36, "x=%.3f" % crate.global_position.x)

	# --- and you cannot ride, launch or wedge yourself with your own prop ----
	note("--- 5. you cannot launch or wedge yourself with your own prop ------")
	await scroll(false, 20)               # right into my face, at MIN_DIST
	await wait(1.2)
	var y0: float = _player.global_position.y
	var max_vy := -99.0
	await key(KEY_W, true)
	var t2 := 0.0
	while t2 < 2.5:
		await _tree.physics_frame
		t2 += 1.0 / 60.0
		max_vy = maxf(max_vy, _player.velocity.y)
	await key(KEY_W, false)
	await frames(6)
	var p := _player.global_position
	note("    walked into the wall holding the crate at %.2f m; player ended x=%.3f"
			% [_beam.hold_distance(), p.x])
	note("    (wall face x=%.2f, capsule radius %.2f), peak upward velocity %.3f m/s"
			% [wall_face, Player.CAPSULE_RADIUS, max_vy])
	check("a prop held in your face does not push you through the wall",
			p.x < wall_face - Player.CAPSULE_RADIUS + 0.10,
			"player x=%.3f, wall face x=%.2f" % [p.x, wall_face])
	check("...and does not launch you", max_vy < 1.0,
			"peak upward velocity %.3f m/s (started at y=%.3f)" % [max_vy, y0])
	check("...and the crate is still held, not lost in the wall",
			_beam.held_body() == crate and is_finite(crate.global_position.x),
			"held=%s at %s" % [_beam.held_body() == crate, crate.global_position])
	await shot("wedged_against_a_wall")
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()


# =====================================================================
#  5. A FAST WHEEL SPIN — THE GESTURE THE SUITE COULD NOT SAY
# =====================================================================
## THE REPORT: "when I use the Grip Beam and scroll with the wheel in the middle
## of my mouse, it goes crazy when it's in the air."
##
## `Scenario.scroll()` synthesizes one notch and then waits a frame, so for the
## whole life of this project the fastest wheel any check described was ~30
## notches a second with a whole frame of settling between each. A physical wheel
## hands Godot the whole buffer on ONE frame (see `Scenario.scroll_spin()`), and
## `SCROLL_STEP` is applied to the carry distance the moment the event lands - so
## fourteen notches inside one frame move the carry point 7.70 m in 1/60 s, and
## the spring then chases a target that teleported.
##
## FOUR THINGS ARE MEASURED, every physics frame, in the air and on the ground:
##
##   - THE CARRY POINT'S OWN SPEED. The biggest distance `hold_distance()` moved
##     in one physics step. This is the cause; everything below is the effect.
##   - THE PROP'S PEAK SPEED, against its own `speed_ceiling()`.
##   - THE WORST SINGLE PHYSICS STEP, against the tunnelling budget. A scroll
##     that outruns the CCD gate is exactly the shape of bug that budget exists
##     to prevent.
##   - THE LURCH. How far past the clamp at the end of the range the prop's grab
##     point sailed before it came back. A carry point that stops dead while the
##     prop is still doing metres a second is what "it flies" looks like.
func _test_scroll_spin() -> void:
	note("--- 5. a fast wheel spin (%d notches inside ONE frame) --------------"
			% SPIN_NOTCHES)
	note("    SCROLL_STEP %.2f m x %d = %.2f m of demand against a %.2f..%.2f m"
			% [GripBeam.SCROLL_STEP, SPIN_NOTCHES,
			GripBeam.SCROLL_STEP * SPIN_NOTCHES, GripBeam.MIN_DIST,
			GripBeam.MAX_DIST])
	note("    range (%.2f m wide), so one spin asks for the whole of it and lands"
			% (GripBeam.MAX_DIST - GripBeam.MIN_DIST))
	note("    on the clamp. A carry point moving at 1 m per physics step is 60 m/s.")

	var air_out := await _spin_run("prop_crate_wood", true, true)
	var air_in := await _spin_run("prop_crate_wood", false, true)
	var gnd_out := await _spin_run("prop_crate_wood", true, false)

	for r in [air_out, air_in, gnd_out]:
		if r.is_empty():
			continue
		note("    %-18s | carry point %6.3f m/step (%6.2f m/s) | prop peak %5.2f m/s"
				% [r["tag"], float(r["tgt_step"]), float(r["tgt_step"]) * 60.0,
				float(r["vmax"])])
		note("                       | worst step %.4f m | lurch past the clamp %+.3f m"
				% [float(r["step"]), float(r["lurch"])])
		note("                       | peak spin %5.2f rad/s | ended %.3f m from the carry point"
				% [float(r["wmax"]), float(r["end_err"])])

	var ceil_crate: float = GripBeam.speed_ceiling(float(air_out.get("mass", 74.8)))
	for r in [air_out, air_in, gnd_out]:
		if r.is_empty():
			check("spin run produced no data", false)
			continue
		var tag: String = String(r["tag"])
		check("%s: the carry point never crosses more than a notch in one step"
				% tag, float(r["tgt_step"]) <= GripBeam.SCROLL_STEP + 0.001,
				"%.4f m in one physics step = %.1f m/s of carry point"
				% [float(r["tgt_step"]), float(r["tgt_step"]) * 60.0])
		check("%s: the prop never exceeds its own speed ceiling" % tag,
				float(r["vmax"]) <= ceil_crate + 0.05,
				"peak %.2f m/s against a ceiling of %.2f" % [float(r["vmax"]), ceil_crate])
		check("%s: the worst single physics step stays inside the tunnelling budget"
				% tag, float(r["step"]) <= SPIN_STEP_BUDGET,
				"%.4f m against %.3f" % [float(r["step"]), SPIN_STEP_BUDGET])
		check("%s: the prop does not sail past the clamp at the end of the range"
				% tag, float(r["lurch"]) <= SPIN_LURCH_TOL,
				"%.3f m past it (tol %.2f)" % [float(r["lurch"]), SPIN_LURCH_TOL])
		check("%s: ...and it ARRIVES at the carry point when the spin stops" % tag,
				float(r["end_err"]) < 0.25,
				"%.3f m from the carry point 2.5 s later" % float(r["end_err"]))

	# THE CLAMPS. A spin that asks for more range than there is must land exactly
	# on the end of it - not past it, and not short of it either.
	check("a spin outward lands exactly on MAX_DIST",
			absf(float(air_out.get("hold_end", 0.0)) - GripBeam.MAX_DIST) < 0.01,
			"hold distance ended %.4f m, MAX_DIST %.2f"
			% [float(air_out.get("hold_end", 0.0)), GripBeam.MAX_DIST])
	check("a spin inward lands exactly on MIN_DIST",
			absf(float(air_in.get("hold_end", 0.0)) - GripBeam.MIN_DIST) < 0.01,
			"hold distance ended %.4f m, MIN_DIST %.2f"
			% [float(air_in.get("hold_end", 0.0)), GripBeam.MIN_DIST])

	# IN THE AIR AND AGAINST THE GROUND MUST BE THE SAME GESTURE. The carry point
	# is driven by the wheel and by nothing else, so it must travel at exactly
	# the same rate in both; the prop then does what contact lets it do.
	if not air_out.is_empty() and not gnd_out.is_empty():
		check("the wheel moves the carry point at the same rate in the air as on"
				+ " the ground",
				absf(float(air_out["tgt_step"]) - float(gnd_out["tgt_step"])) < 0.002,
				"air %.4f m/step vs ground %.4f m/step"
				% [float(air_out["tgt_step"]), float(gnd_out["tgt_step"])])
		check("...and a prop dragged along the ground is never FASTER than the"
				+ " same prop in free flight",
				float(gnd_out["vmax"]) <= float(air_out["vmax"]) + 0.5,
				"ground %.2f m/s vs air %.2f m/s"
				% [float(gnd_out["vmax"]), float(air_out["vmax"])])

	await _spin_single_notch()


## ONE NOTCH, THE DELIBERATE WAY, and it must still feel instant. This is the
## regression that a rate limit could buy its fix with: if the carry point takes
## a visible fraction of a second to answer one click of the wheel, ordinary
## scrolling has been made mushy to fix a gesture nobody uses gently.
func _spin_single_notch() -> void:
	note("--- 5b. ONE notch must still answer immediately --------------------")
	var body := await _place_prop("prop_crate_wood")
	await _stand(Vector3(0.0, 0.0, 3.0), body)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(2)
	if _beam.held_body() != body:
		check("5b grabbed the crate", false, "nothing latched")
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await _clear()
		return
	await look(Vector2(0.0, LIFT_PX), 10)
	await wait(1.6)
	var d0 := _beam.hold_distance()
	await scroll(true, 1)
	var t := 0.0
	var t_target := -1.0
	var t_prop := -1.0
	var p0 := _beam.grab_point()
	while t < 1.2:
		await _tree.physics_frame
		t += 1.0 / 60.0
		if t_target < 0.0 and _beam.hold_distance() >= d0 + GripBeam.SCROLL_STEP - 0.005:
			t_target = t
		if t_prop < 0.0 and _along(_beam.grab_point()) - _along(p0) \
				>= GripBeam.SCROLL_STEP * 0.90:
			t_prop = t
	note("    one notch = %.2f m: the carry point finished it in %.3f s, the prop"
			% [GripBeam.SCROLL_STEP, t_target])
	note("    covered 90%% of it in %.3f s (the spring's own 5%% settling time for"
			% t_prop)
	note("    a light prop is 0.150 s, so anything under that is free)")
	check("one notch of wheel moves the carry point its whole step promptly",
			t_target >= 0.0 and t_target <= NOTCH_TIME_TOL,
			"%.3f s to travel %.2f m (tol %.2f s)"
			% [t_target, GripBeam.SCROLL_STEP, NOTCH_TIME_TOL])
	check("...and the prop follows it there", t_prop >= 0.0 and t_prop < 0.60,
			"90%% of the notch in %.3f s" % t_prop)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()


## Grab a crate, put it in the air (or leave it on the plaza), spin the wheel
## hard in one direction and watch every physics frame for 2.5 s.
func _spin_run(id: String, up: bool, airborne: bool) -> Dictionary:
	var tag := "%s / %s" % ["out" if up else "in", "air" if airborne else "ground"]
	var body := await _place_prop(id)
	await _stand(Vector3(0.0, 0.0, 3.0), body)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(2)
	if _beam.held_body() != body:
		check("spin run (%s) grabbed %s" % [tag, id], false, "nothing latched")
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await _clear()
		return {}
	if airborne:
		await look(Vector2(0.0, LIFT_PX), 10)
	await wait(1.6)
	# SPINNING IN STARTS FROM THE FAR END, so both directions cross the same
	# 7.55 m. Done the DELIBERATE way (one notch a frame) so the run begins from
	# a settled carry, not from whatever the previous spin left behind.
	if not up:
		await scroll(true, SPIN_NOTCHES)
		await wait(1.6)

	var prev_t := _beam.hold_distance()
	var prev_p := body.global_position
	var d_start := _along(_beam.grab_point())
	var tgt_step := 0.0
	var step := 0.0
	var vmax := 0.0
	var wmax := 0.0
	var d_max := -1e9
	var d_min := 1e9
	await scroll_spin(up, SPIN_NOTCHES)
	var t := 0.0
	while t < 2.5:
		await _tree.physics_frame
		t += 1.0 / 60.0
		var now_t := _beam.hold_distance()
		tgt_step = maxf(tgt_step, absf(now_t - prev_t))
		prev_t = now_t
		var p := body.global_position
		step = maxf(step, prev_p.distance_to(p))
		prev_p = p
		vmax = maxf(vmax, body.linear_velocity.length())
		wmax = maxf(wmax, body.angular_velocity.length())
		var d := _along(_beam.grab_point())
		d_max = maxf(d_max, d)
		d_min = minf(d_min, d)
	var hold_end := _beam.hold_distance()
	# The lurch: how far past the clamp the prop's own grab point travelled.
	var lurch: float = (d_max - GripBeam.MAX_DIST) if up \
			else (GripBeam.MIN_DIST - d_min)
	var end_err: float = absf(_along(_beam.grab_point()) - hold_end)
	var mass: float = body.mass
	await shot("spin_%s_%s" % ["out" if up else "in", "air" if airborne else "ground"])
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()
	return {"tag": tag, "mass": mass, "tgt_step": tgt_step, "step": step,
			"vmax": vmax, "wmax": wmax, "lurch": maxf(lurch, 0.0),
			"hold_end": hold_end, "end_err": end_err,
			"d_start": d_start, "d_max": d_max, "d_min": d_min}


## How far along the beam a world point is: its distance from the eye measured
## along the camera's forward, which is the axis `hold_distance()` lives on.
func _along(p: Vector3) -> float:
	return (p - _player.aim_origin()).dot(-_cam.global_basis.z)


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


func _cam_local(w: Vector3) -> Vector3:
	return _cam.global_basis.orthonormalized().inverse() * (w - _cam.global_position)


func _carry_error(body: Node3D, ref_local: Vector3) -> float:
	var want := _cam.global_position + _cam.global_basis.orthonormalized() * ref_local
	return body.global_position.distance_to(want)
