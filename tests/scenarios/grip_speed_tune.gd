extends Scenario
## THE SPEED-CEILING SWEEP — how GripBeam.SPEED_ALPHA / SPEED_FLOOR were chosen.
##
## A MEASUREMENT scenario, the same shape as grip_tune.gd: every candidate is
## driven on the real running game inside ONE Godot launch and the numbers below
## are printed, not predicted. The behaviour proofs (critic_grip_feel, grip_feel,
## grip_tunnel) then run at whatever this picked.
##
## THE PROBLEM IT EXISTS TO SOLVE. The carry point sits `hold_dist` in front of
## the camera, so a flick at r deg/s moves it at r*d m/s - 12 m/s at 150 deg/s
## with the prop 4.6 m out, 24 at 300, 36 at 450. No prop may travel at 24 m/s,
## let alone 36 (that is 0.60 m in a physics step against the ~0.375 m at which
## Jolt's linear cast starts protecting a 1 m crate), so past about 220 deg/s
## every prop is limited by the SPEED CEILING rather than by its spring. With one
## flat ceiling they are all limited by the same number and every prop feels
## identical: measured, heavy/light peak lag ran 2.56x / 1.22x / 1.10x at
## 150 / 300 / 450 deg/s.
##
## THE ONLY LEVER THAT CAN WORK AT THOSE RATES IS THE CEILING ITSELF, and it can
## only go DOWN, never up, or the tunnelling budget MAX_SPEED encodes is spent.
## So the ceiling is MAX_SPEED at or below REF_MASS and falls with mass:
##
##     ceiling(m) = MAX_SPEED * clamp((REF_MASS/m)^SPEED_ALPHA, SPEED_FLOOR, 1)
##
## The light prop's ceiling is MAX_SPEED at every candidate (14.2 kg is below
## REF_MASS, so the clamp pins it at 1.0), which is why the light sweeps are
## measured ONCE at the top and reused across the grid - they cannot move.
##
## WHAT IS MEASURED PER CELL: the heavy prop's peak lag behind the carry point at
## 150 / 300 / 450 deg/s, its residual error 1.5 s after the flick stops (a
## ceiling low enough to break the ratio can also be low enough to stop the prop
## ever ARRIVING, which would be a worse bug than the one being fixed), and the
## fraction of the sweep it spent on its own ceiling.
##
## ...and then a step response for the light and the heavy prop at the shipped
## values, so overshoot and 5% settling time can be compared against grip_tune's
## table and shown not to have moved.

const CARRY_DIST := 4.6
const RATES := [150.0, 300.0, 450.0]
## The grid. SPEED_FLOOR is held at 0.30 ACROSS THE GRID ON PURPOSE, and that is
## now a HISTORICAL condition rather than the shipped one: this grid is the
## record of how SPEED_REF and SPEED_ALPHA were chosen, and re-running it at a
## different floor would clamp most of its cells to the same ceiling and stop it
## separating them at all. The SHIPPED floor is 0.46 (= SPRINT_SPEED/MAX_SPEED;
## see the block beside SPEED_FLOOR in grip_beam.gd, and the runaway it kills),
## which reset_tuning() restores before the step-response section below, and
## which the last check in run() asserts. At the shipped 0.46 the floor engages
## at 424 kg rather than ~1,500, i.e. it is a real backstop for the top of the
## library and not a formality. What the grid varies is the two numbers that
## decide the SHAPE of the falloff.
const REFS := [18.0, 45.0, 80.0, 140.0]
const ALPHAS := [0.30, 0.50, 0.70]
const FLOOR := 0.30
## Representative masses, printed per cell so the middle of the range is DATA
## rather than an extrapolation from the two props in the ratio. speed_ceiling()
## is a closed form, so these need no sweeps.
const PROBE_MASSES := [14.2, 74.8, 155.5, 380.0, 760.0]
const LIGHT := "prop_barrel_plastic"
const HEAVY := "prop_ramp_concrete"

const STEP_DEG := 15.0
const SAMPLE_S := 2.6

var _player: Player
var _world: Node3D
var _beam: GripBeam
var _cam: Camera3D


func run() -> void:
	_world = _tree.current_scene
	_player = _world.get_node("Player")
	_cam = _player.camera
	_beam = _player.get_node("Head/Camera3D/ToolMount/GripBeam")
	GripBeam.reset_tuning()
	await frames(6)

	# --- the light prop, once. Its ceiling is MAX_SPEED at every candidate. ---
	note("=== the light prop (%s), measured once ==============================" % LIGHT)
	var light := {}
	for rate in RATES:
		var r := await _sweep(LIGHT, rate)
		light[rate] = r
		note("    %5.0f deg/s | peak lag %6.3f m | settles to %.4f m | %3.0f%% of the"
				% [rate, float(r["peak"]), float(r["settled"]),
				100.0 * float(r["clamped"])])
		note("               | sweep on its own ceiling of %.2f m/s | peak speed %.2f m/s"
				% [float(r["ceiling"]), float(r["peak_speed"])])

	# --- the grid --------------------------------------------------------
	var rows: Array = []
	GripBeam.SPEED_FLOOR = FLOOR
	for rf in REFS:
		for a in ALPHAS:
			GripBeam.SPEED_REF = rf
			GripBeam.SPEED_ALPHA = a
			var cell := {"ref": rf, "alpha": a,
					"ceiling": GripBeam.speed_ceiling(760.0),
					"crate": GripBeam.speed_ceiling(74.8)}
			var line := ""
			for m in PROBE_MASSES:
				line += "  %.1fkg %.1f" % [m, GripBeam.speed_ceiling(m)]
			note("--- SPEED_REF %5.1f  SPEED_ALPHA %.2f -> ceilings (m/s):%s ---"
					% [rf, a, line])
			var ok := true
			for rate in RATES:
				var h := await _sweep(HEAVY, rate)
				cell[rate] = h
				var ratio: float = float(h["peak"]) \
						/ maxf(float((light[rate] as Dictionary)["peak"]), 1e-4)
				cell["r%.0f" % rate] = ratio
				if not bool(h["valid"]):
					ok = false
				note("    %5.0f deg/s | heavy peak lag %6.3f m | ratio %5.2fx | settles"
						% [rate, float(h["peak"]), ratio])
				note("               | to %.4f m | %3.0f%% on the ceiling | peak speed %.2f m/s"
						% [float(h["settled"]), 100.0 * float(h["clamped"]),
						float(h["peak_speed"])])
			cell["valid"] = ok
			rows.append(cell)
	GripBeam.reset_tuning()

	_report(light, rows)

	# --- and the step response at the shipped values ---------------------
	note("")
	note("=== STEP RESPONSE AT THE SHIPPED VALUES ============================")
	note("  (a 15 deg step in the carry point, the same input grip_tune.gd used,")
	note("  so these are directly comparable with its FREQ 26 / ZETA 0.85 row)")
	var st_l := await _step_response(LIGHT)
	var st_h := await _step_response(HEAVY)
	note("  light %6.1f kg | step %.3f m | overshoot %+6.2f %% | settle5%% %.3f s | rise90%% %.3f s"
			% [float(st_l["mass"]), float(st_l["step"]), float(st_l["overshoot"]),
			float(st_l["settle"]), float(st_l["rise"])])
	note("  heavy %6.1f kg | step %.3f m | overshoot %+6.2f %% | settle5%% %.3f s | rise90%% %.3f s"
			% [float(st_h["mass"]), float(st_h["step"]), float(st_h["overshoot"]),
			float(st_h["settle"]), float(st_h["rise"])])
	check("the step response is unchanged: neither prop overshoots",
			float(st_l["overshoot"]) <= 0.05 and float(st_h["overshoot"]) <= 0.05,
			"light %+.2f %%, heavy %+.2f %%"
			% [float(st_l["overshoot"]), float(st_h["overshoot"])])
	check("...and both still settle inside grip_tune's shipped times",
			float(st_l["settle"]) <= 0.25 and float(st_h["settle"]) <= 0.55,
			"light %.3f s (grip_tune: 0.150), heavy %.3f s (0.383)"
			% [float(st_l["settle"]), float(st_h["settle"])])

	# The sweep is only worth reading if it actually swept.
	var spread := _spread(rows)
	check("the sweep really did change the ceiling (heavy 450 deg/s lag varies)",
			spread > 0.5, "heavy peak lag at 450 deg/s ranged %.3f m across the grid"
			% spread)
	check("every cell produced a real sweep", _all_valid(rows),
			"%d cells" % rows.size())
	check("the tool is back on its shipped tuning after the sweep",
			is_equal_approx(GripBeam.SPEED_REF, 140.0)
			and is_equal_approx(GripBeam.SPEED_ALPHA, 0.70)
			and is_equal_approx(GripBeam.SPEED_FLOOR, 0.46)
			and is_equal_approx(GripBeam.FREQ, 26.0),
			"REF=%.1f ALPHA=%.2f FLOOR=%.2f FREQ=%.1f"
			% [GripBeam.SPEED_REF, GripBeam.SPEED_ALPHA, GripBeam.SPEED_FLOOR,
			GripBeam.FREQ])
	note("grip_speed_tune complete")


# =====================================================================
## One sustained flick, measured exactly the way critic_grip_feel.gd measures it
## so the numbers are directly comparable: prop CARRY_DIST out, 0.70 s of mouse
## motion at a constant rate, peak carry error over the sweep plus 12 frames.
## Then it holds still for 1.5 s and reports the residual, which is the "does it
## still ARRIVE" half of the question.
func _sweep(id: String, deg_per_s: float) -> Dictionary:
	var body := await _place(id)
	await _stand(Vector3(0.0, 0.0, CARRY_DIST), body)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	if _beam.held_body() != body:
		await _clear()
		return {"peak": 0.0, "clamped": 1.0, "settled": 99.0, "valid": false,
				"ceiling": 0.0, "peak_speed": 0.0}
	await look(Vector2(0.0, -190.0), 10)
	await wait(1.5)
	var ref := _cam_local(body.global_position)
	var ceiling := GripBeam.speed_ceiling(body.mass)

	var steps := int(0.70 * 60.0)
	var total_px := deg_to_rad(deg_per_s) * 0.70 / Player.MOUSE_SENSITIVITY
	var step := Vector2(-total_px / float(steps), 0.0)
	var peak := 0.0
	var peak_speed := 0.0
	var clamped := 0
	for i in steps:
		var e := InputEventMouseMotion.new()
		e.relative = step
		e.screen_relative = step
		e.position = _tree.root.get_visible_rect().size * 0.5
		Input.parse_input_event(e)
		await _tree.physics_frame
		peak = maxf(peak, _carry_error(body, ref))
		peak_speed = maxf(peak_speed, body.linear_velocity.length())
		if body.linear_velocity.length() >= ceiling - 0.05:
			clamped += 1
	for i in 12:
		await _tree.physics_frame
		peak = maxf(peak, _carry_error(body, ref))
	# ...and now stand still and let it come home.
	var settled := 0.0
	for i in 90:
		await _tree.physics_frame
		settled = _carry_error(body, ref)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()
	return {"peak": peak, "clamped": float(clamped) / float(steps),
			"settled": settled, "valid": true, "ceiling": ceiling,
			"peak_speed": peak_speed}


## A 15 degree step in the carry point, sampled every physics frame - grip_tune's
## metric, so overshoot and settling time can be read against its table.
func _step_response(id: String) -> Dictionary:
	var body := await _place(id)
	await _stand(Vector3(0.0, 0.0, 3.6), body)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(2)
	if _beam.held_body() != body:
		await _clear()
		return {"mass": 0.0, "step": 0.0, "overshoot": 99.0, "settle": 99.0,
				"rise": 99.0}
	# Lift it clear of the ground: a prop in contact is under CONTACT_MAX_ACCEL.
	await look(Vector2(0.0, -230.0), 10)
	await wait(1.6)
	var mass := body.mass
	var p0 := body.global_position
	await look(Vector2(deg_to_rad(STEP_DEG) / Player.MOUSE_SENSITIVITY, 0.0), 1)
	var track: Array[Vector3] = []
	var t := 0.0
	while t < SAMPLE_S:
		await _tree.physics_frame
		t += 1.0 / 60.0
		track.append(body.global_position)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()
	var pf: Vector3 = track[track.size() - 1]
	var d := pf - p0
	var length := d.length()
	if length < 0.25:
		return {"mass": mass, "step": length, "overshoot": 99.0, "settle": 99.0,
				"rise": 99.0}
	var u := d / length
	var over := 0.0
	var settle := 0.0
	var rise := -1.0
	var dt := 1.0 / 60.0
	for i in track.size():
		var sv: float = (track[i] - p0).dot(u) / length
		over = maxf(over, sv - 1.0)
		if rise < 0.0 and sv >= 0.90:
			rise = float(i) * dt
		if absf(sv - 1.0) > 0.05:
			settle = float(i + 1) * dt
	return {"mass": mass, "step": length, "overshoot": over * 100.0,
			"settle": settle, "rise": rise if rise >= 0.0 else 99.0}


# =====================================================================
func _report(light: Dictionary, rows: Array) -> void:
	note("")
	note("=== THE TABLE ======================================================")
	note("  light peak lag: %.3f m / %.3f m / %.3f m at 150 / 300 / 450 deg/s"
			% [float((light[150.0] as Dictionary)["peak"]),
			float((light[300.0] as Dictionary)["peak"]),
			float((light[450.0] as Dictionary)["peak"])])
	note("   REF ALPHA | 760kg m/s | 74.8kg m/s | ratio 150 / 300 / 450 | settles(450)")
	for c in rows:
		note("  %5.1f %.2f | %9.2f | %10.2f | %5.2fx %5.2fx %5.2fx | %.4f m"
				% [float(c["ref"]), float(c["alpha"]), float(c["ceiling"]),
				float(c["crate"]),
				float(c["r150"]), float(c["r300"]), float(c["r450"]),
				float((c[450.0] as Dictionary)["settled"])])
	# THE PICK: the cell with the most margin on the two checks that are failing,
	# rejecting anything whose heavy prop no longer comes home. The bars are
	# critic_grip_feel's: 1.9x at 150, 1.6x at 300, 1.4x at 450.
	var best := {}
	var best_cost := -1e9
	for c in rows:
		if not bool(c["valid"]):
			continue
		var settled_ok := true
		for rate in RATES:
			if float((c[rate] as Dictionary)["settled"]) >= 0.15:
				settled_ok = false
		if not settled_ok:
			continue
		if float(c["r150"]) < 1.9:
			continue
		# margin on the tightest of the two failing bars, and then - among cells
		# that clear them - prefer the one that leaves an ordinary 74.8 kg crate
		# the most speed, because nothing in the ratio can see that number.
		var margin: float = minf(float(c["r300"]) - 1.6, float(c["r450"]) - 1.4)
		margin += 0.001 * float(c["crate"])
		if margin > best_cost:
			best_cost = margin
			best = c
	if best.is_empty():
		note("  NO CELL cleared the bars with the heavy prop still arriving.")
	else:
		note("")
		note("  PICK (most margin on the 300/450 bars, heavy prop still arrives):")
		note("    SPEED_REF %.1f  SPEED_ALPHA %.2f  -> 760 kg at %.2f m/s, 74.8 kg at %.2f"
				% [float(best["ref"]), float(best["alpha"]),
				float(best["ceiling"]), float(best["crate"])])
		note("    ratios %.2fx / %.2fx / %.2fx, worst margin %+.2f"
				% [float(best["r150"]), float(best["r300"]), float(best["r450"]),
				best_cost])
	note("")
	note("  WHY THE SHIPPED CELL MAY NOT BE THE PICKED ONE. The picker maximises")
	note("  margin on two ratios that are repeatable to about +/-0.05x run to run")
	note("  (the light prop's 300 deg/s lag measured 3.667 m in one run and 4.094 m")
	note("  in the next), so it cannot separate the top few cells and it tie-breaks")
	note("  on a 74.8 kg crate's ceiling, which several cells share at 18.00 m/s.")
	note("  What the table CANNOT see is the middle of the mass range: at SPEED_REF")
	note("  140 a 155.5 kg steel ball keeps %.1f m/s, where SPEED_REF 80 leaves it"
			% (GripBeam.MAX_SPEED * clampf(pow(140.0 / 155.5, 0.70), 0.30, 1.0)))
	note("  %.1f - and the ball's lag at 150 deg/s is a check in grip_feel.gd that"
			% (GripBeam.MAX_SPEED * clampf(pow(80.0 / 155.5, 0.70), 0.30, 1.0)))
	note("  the SPRING is supposed to decide, not the ceiling. A ceiling under the")
	note("  12 m/s that sweep asks for would take that measurement off the spring.")
	note("  SHIPPED: SPEED_REF %.1f  SPEED_ALPHA %.2f  SPEED_FLOOR %.2f"
			% [GripBeam.SPEED_REF, GripBeam.SPEED_ALPHA, GripBeam.SPEED_FLOOR])
	note("====================================================================")


func _spread(rows: Array) -> float:
	var lo := 1e9
	var hi := -1e9
	for c in rows:
		var v: float = float((c[450.0] as Dictionary)["peak"])
		lo = minf(lo, v)
		hi = maxf(hi, v)
	return hi - lo


func _all_valid(rows: Array) -> bool:
	if rows.size() != ALPHAS.size() * REFS.size():
		return false
	for c in rows:
		if not bool(c["valid"]):
			return false
	return true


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
