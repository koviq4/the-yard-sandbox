extends ToolScenario
## CRITIC — can you still BUILD with it? The mass-scaled speed ceiling, judged
## as a build tool rather than as a step response.
##
## critic_feel_carry answers "does it read as weight". This one answers the
## question that outranks it: THE GRIP BEAM IS A PLACEMENT TOOL. A lag that
## feels great and stops you putting a ramp where you wanted it has failed,
## because putting things where you want them is the entire game.
##
## Everything here is driven by a CLOSED-LOOP PILOT that plays the game with the
## real bindings - WASD held down, mouse motion fed as InputEventMouseMotion,
## LMB for the beam. Each frame it looks at where the carry point actually is,
## steers the crosshair to close the angle, and walks forward or back to close
## the range. It is a PERFECT player: it never overshoots out of impatience and
## never lets go early. Every time-to-place below is therefore a LOWER BOUND on
## what a human pays.
##
##   B1  walk-and-place: grab a prop, turn ~85 degrees, carry it 8 m and set it
##       down on a mark. Time-to-place and final positional error.
##   B2  round a corner into the screenshot room's 1.4 m doorway - the case
##       where a prop that trails your aim clips the wall you already cleared.
##   B3  stack: put a heavy prop centred on top of a crate.
##   B4  SPRINT with it in a straight line. Nothing to do with flicks: this was
##       written when eight props in the library had a ceiling BELOW
##       SPRINT_SPEED, which makes the lag while running not a transient but an
##       unbounded standing offset - the gap simply cannot close. The check has
##       always asserted the healthy behaviour (the lag SETTLES), so it is the
##       one part of this file that needed nothing rewriting: `SPEED_FLOOR` is
##       `SPRINT_SPEED / MAX_SPEED` now, 0 of 93 props are slower than the
##       player, and B4 states that property rather than the old defect.
##   B5  the same ordinary 105 degree look-across at three tunings, with the bar
##       B1-B4 do not have: is the prop still ON THE SCREEN. See `_turn_bars`.
##
## B1-B4 each run at SPEED_ALPHA 0.70 (shipped) and SPEED_ALPHA 0.00, which
## makes the clamp identically 1.0 and recovers the OLD single 18 m/s ceiling
## exactly. B5 sweeps SPEED_FLOOR instead, because the floor is what the sprint
## runaway was.

const TOL := 0.18                  ## metres: "it is lined up, let go"
const HOLD_STEADY := 0.25          ## seconds it must stay lined up first
const BUDGET := 16.0               ## seconds the pilot gets before it gives up
const MAX_TURN_DEG := 240.0        ## the pilot's mouse is not superhuman

const TUNINGS := [[0.70, "SHIPPED"], [0.00, "OLD-FLAT"]]

## B5 CARRIES AT 4.6 m AND B1-B4 DO NOT, and that is deliberate. 4.6 m is the
## carry distance every other measurement of this manoeuvre in the repository was
## taken at - the interaction critic's handoff, `critic_feel_mass.CARRY_DIST` and
## `critic_grip_feel` case A - and off-axis degrees are a function of it: the
## same metres of lag at 3.6 m read as a much larger angle than at 4.6, so a B5
## taken at B1's 3.6 m standoff cannot be compared with any of them. At 3.6 m the
## SPEED_FLOOR 0.30 tuning measures 53.7 deg against a half-FOV of 53.8, i.e. it
## sits exactly ON the frame edge and a bar there is a coin toss; at 4.6 m the
## same tuning is well outside it and the bar is an instrument.
const TURN_CARRY := 4.6

var _down: Dictionary = {}
var _rows: Array = []

## Half the HORIZONTAL field of view, in degrees. This is the only bar a carry
## lag has: it is the angle at which the prop leaves the screen.
var _half_fov_h := 0.0


func run() -> void:
	await boot()
	GripBeam.reset_tuning()
	var vp: Vector2 = _tree.root.get_visible_rect().size
	_half_fov_h = rad_to_deg(atan(tan(deg_to_rad(player.camera.fov) * 0.5)
			* vp.x / vp.y))

	# =================================================================
	note("=== B1. TURN, CARRY 8 m, PUT IT DOWN ON A MARK =====================")
	note("    prop at (0,0), player behind it at z=+3.6 facing -Z, mark at")
	note("    (7.5, 3.0): an ~85 degree turn under load and then an 8 m carry.")
	for id in ["prop_plank_wood", "prop_crate_wood", "prop_crate_wood_large",
			"prop_beam_concrete", "prop_ramp_concrete", "prop_road_slab_concrete"]:
		for t in TUNINGS:
			var r := await _walk_and_place(id, float(t[0]), String(t[1]))
			if not r.is_empty():
				_rows.append(r)
	_place_table()

	# =================================================================
	note("")
	note("=== B2. ROUND A CORNER INTO A 1.4 m DOORWAY ========================")
	for id in ["prop_crate_wood", "prop_crate_metal"]:
		for t in TUNINGS:
			await _doorway(id, float(t[0]), String(t[1]))

	# =================================================================
	note("")
	note("=== B3. STACK IT: a heavy prop centred on a 1.5 m crate ============")
	for id in ["prop_crate_metal", "prop_beam_concrete", "prop_road_slab_concrete"]:
		for t in TUNINGS:
			await _stack(id, float(t[0]), String(t[1]))

	# =================================================================
	note("")
	note("=== B4. SPRINT IN A STRAIGHT LINE WITH IT =========================")
	note("    WALK_SPEED %.1f, SPRINT_SPEED %.1f. A prop whose ceiling is under"
			% [Player.WALK_SPEED, Player.SPRINT_SPEED])
	note("    the speed you are running at cannot close the gap at all.")
	for id in ["prop_crate_wood", "prop_ramp_concrete", "prop_road_slab_concrete"]:
		for t in TUNINGS:
			await _sprint(id, float(t[0]), String(t[1]))

	# =================================================================
	note("")
	note("=== B5. THE SAME ORDINARY TURN, PHOTOGRAPHED AT THREE TUNINGS ======")
	note("    760 kg ramp carried at %.1f m, 150 deg/s for 0.70 s (a 105 degree"
			% TURN_CARRY)
	note("    look-across). half-FOV is %.1f deg horizontal: that is where the"
			% _half_fov_h)
	note("    SCREEN ENDS, and it is the only bar a lag in metres can be judged")
	note("    against.")
	var turns: Dictionary = {}
	for c in [[0.70, 0.30, "floor30"], [0.70, 0.46, "shipped"], [0.00, 0.30, "old"]]:
		turns[String(c[2])] = await _turn_frame("prop_ramp_concrete",
				float(c[0]), float(c[1]), String(c[2]))
	_turn_bars(turns)

	GripBeam.reset_tuning()
	note("critic_feel_build complete")


## B5's TWO ASSERTIONS, and the second one is what stops the first being a check
## that cannot fail.
##
## The bar is legibility, not metres: half the horizontal FOV is where the screen
## ends, so "the prop is still in the frame at the end of an ordinary 105 degree
## look-across" is a statement with a physical meaning, and it is the manoeuvre a
## player makes dozens of times a minute. The shipped tuning must clear it.
##
## THE CALIBRATION IS THE SAME PAN AT SPEED_FLOOR 0.30 — the tuning this file's
## own B4 was written against, where a 760 kg ramp's ceiling is 5.51 m/s — run in
## the same launch on the same prop from the same pose. It has to FAIL the bar,
## or the bar is measuring nothing. That is the defect reintroduced inside the
## scenario rather than by hand, so it is re-proved on every run instead of once.
func _turn_bars(turns: Dictionary) -> void:
	var ship: Dictionary = turns.get("shipped", {})
	var cal: Dictionary = turns.get("floor30", {})
	if ship.is_empty() or cal.is_empty():
		check("B5 both tunings produced a turn to compare", false)
		return
	note("")
	note("  B5 BARS   tuning     ceiling  worst off-axis   off-screen   in frame")
	for tag in ["floor30", "shipped", "old"]:
		var r: Dictionary = turns.get(tag, {})
		if r.is_empty():
			continue
		note("            %-9s %6.2f m/s  %6.1f deg     %5.1f%%       %s"
				% [tag, float(r["ceiling"]), float(r["ang"]), float(r["off"]),
				"YES" if bool(r["in_frame"]) else "NO"])
	check("B5 SHIPPED: a 760 kg prop stays ON SCREEN through an ordinary "
			+ "150 deg/s pan",
			bool(ship["in_frame"]) and float(ship["off"]) <= 1.0
					and float(ship["ang"]) < _half_fov_h,
			"worst %.1f deg off the crosshair against a half-FOV of %.1f, "
			% [float(ship["ang"]), _half_fov_h]
			+ "off-screen for %.1f%% of the pan" % float(ship["off"]))
	check("B5 CALIBRATION: the same pan at SPEED_FLOOR 0.30 does NOT — so the "
			+ "bar above is an instrument that fires",
			float(cal["ang"]) > _half_fov_h and float(cal["off"]) > 5.0,
			"at floor 0.30 the ceiling is %.2f m/s and the ramp is %.1f deg off "
			% [float(cal["ceiling"]), float(cal["ang"])]
			+ "the crosshair, off-screen for %.1f%% of the pan"
			% float(cal["off"]))


## Grab the 760 kg ramp, make one ordinary 105 degree turn, and photograph the
## frame at the end of it. Three tunings, one pose, so the difference is a
## picture and not a table.
func _turn_frame(id: String, alpha: float, floor_v: float, tag: String) -> Dictionary:
	GripBeam.SPEED_ALPHA = alpha
	GripBeam.SPEED_FLOOR = floor_v
	var body := await place(id, 0.0, 0.0)
	if body == null or not await _grab(body, TURN_CARRY):
		check("B5 grabbed %s (%s)" % [id, tag], false)
		await clear_props()
		return {}
	await look(Vector2(0.0, -190.0), 10)
	await wait(1.6)
	var cam := player.camera
	var steps := int(0.70 * 60.0)
	var total_px := deg_to_rad(150.0) * 0.70 / Player.MOUSE_SENSITIVITY
	var step := Vector2(-total_px / float(steps), 0.0)
	var ang := 0.0
	var off := 0
	for i in steps:
		var e := InputEventMouseMotion.new()
		e.relative = step
		e.screen_relative = step
		e.position = _tree.root.get_visible_rect().size * 0.5
		Input.parse_input_event(e)
		await _tree.physics_frame
		var fwd := -cam.global_basis.orthonormalized().z
		ang = maxf(ang, rad_to_deg(fwd.angle_to(
				(body.global_position - cam.global_position).normalized())))
		if not cam.is_position_in_frustum(body.global_position):
			off += 1
	var on_screen := cam.is_position_in_frustum(body.global_position)
	var off_pct := 100.0 * float(off) / maxf(float(steps), 1.0)
	var ceiling := GripBeam.speed_ceiling(body.mass)
	await shot("turn150_%s_ceiling%.2f" % [tag, ceiling])
	note("  %-10s ceiling %5.2f m/s | worst %5.1f deg off-axis (half-FOV %.1f) |"
			% [tag, ceiling, ang, _half_fov_h])
	note("       off-screen for %.1f%% of the pan | prop in frame at the end of"
			% off_pct)
	note("       the turn: %s" % ("YES" if on_screen else "NO"))
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await clear_props()
	return {"tag": tag, "ceiling": ceiling, "ang": ang, "off": off_pct,
			"in_frame": on_screen}


# =====================================================================
#  B1
# =====================================================================
func _walk_and_place(id: String, alpha: float, tag: String) -> Dictionary:
	GripBeam.SPEED_ALPHA = alpha
	var body := await place(id, 0.0, 0.0)
	if body == null:
		return {}
	if not await _grab(body, 3.6):
		check("B1 grabbed %s (%s)" % [id, tag], false)
		await clear_props()
		return {}
	var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
	var mark := Vector3(7.5, Yard.PLAZA_Y + half + 0.10, 3.0)
	var res := await _pilot(body, mark, id, alpha, tag)

	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await settle([body], 5.0)
	var rest := body.global_position
	var err_xz := Vector2(rest.x - mark.x, rest.z - mark.z).length()
	res["rest_err"] = err_xz
	note("  %-24s %-8s %7.1f kg ceiling %5.2f m/s | placed in %s s"
			% [id, tag, float(body.mass), GripBeam.speed_ceiling(body.mass),
			res["time_s"]])
	note("       error at release %.3f m, after the drop %.3f m | worst lag on the"
			% [float(res["err"]), err_xz])
	note("       way %.2f m | %d frames of contact in transit | walked %.1f m"
			% [float(res["peak_lag"]), int(res["bump"]), float(res["walked"])])
	await clear_props()
	return res


func _place_table() -> void:
	note("")
	note("  B1 TABLE                        |   SHIPPED alpha 0.70   |   OLD flat 18 m/s")
	note("  prop                       mass |  t(s)   err(m) lag(m) |  t(s)   err(m) lag(m)")
	var ids: Array = []
	for r in _rows:
		if not ids.has(r["id"]):
			ids.append(r["id"])
	for id in ids:
		var a := _row(String(id), 0.70)
		var b := _row(String(id), 0.00)
		if a.is_empty() or b.is_empty():
			continue
		note("  %-24s %6.1f | %6s %6.3f %6.2f | %6s %6.3f %6.2f"
				% [id, float(a["mass"]), a["time_s"], float(a["rest_err"]),
				float(a["peak_lag"]), b["time_s"], float(b["rest_err"]),
				float(b["peak_lag"])])
	# THE BARS. A build tool must place a heavy prop about as accurately, and
	# not very much more slowly, than a light one.
	var light := _row("prop_plank_wood", 0.70)
	for id in ["prop_ramp_concrete", "prop_road_slab_concrete"]:
		var heavy := _row(id, 0.70)
		if light.is_empty() or heavy.is_empty():
			continue
		check("B1 SHIPPED: %s lands within 0.25 m of the mark" % id,
				float(heavy["rest_err"]) <= 0.25,
				"%.3f m (the 14.4 kg plank: %.3f m)"
				% [float(heavy["rest_err"]), float(light["rest_err"])])
		var th := float(heavy["t"])
		var tl := float(light["t"])
		var old := _row(id, 0.00)
		check("B1 SHIPPED: placing %s takes under 2x what a plank takes" % id,
				th > 0.0 and th <= 2.0 * tl,
				"%.2f s vs %.2f s = %.2fx (the same prop on the OLD ceiling: %s s)"
				% [th, tl, th / maxf(tl, 0.01),
				old["time_s"] if not old.is_empty() else "-"])


func _row(id: String, alpha: float) -> Dictionary:
	for r in _rows:
		if String(r["id"]) == id and is_equal_approx(float(r["alpha"]), alpha):
			return r
	return {}


# =====================================================================
#  B2 — round a corner into the doorway
# =====================================================================
func _doorway(id: String, alpha: float, tag: String) -> void:
	GripBeam.SPEED_ALPHA = alpha
	var door := Vector3(Yard.SR_CX, Yard.PLAZA_Y, Yard.SR_CZ + Yard.SR_HALF + Yard.SR_WALL)
	# start OFF to the side, so the approach is a corner and not a straight run
	var body := Props.spawn(id, Transform3D(Basis.IDENTITY,
			Vector3(door.x + 7.0, 1.6, door.z + 3.0)))
	await wait(0.4)
	await settle([body], 6.0)
	_stand_at(Vector3(door.x + 10.5, Yard.PLAZA_Y + 0.6, door.z + 3.0))
	await wait(0.5)
	_look_at(body.global_position)
	await frames(3)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	if beam.held_body() != body:
		check("B2 grabbed %s (%s)" % [id, tag], false)
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await clear_props()
		return
	var inside := Vector3(door.x, Yard.PLAZA_Y + 0.85, Yard.SR_CZ + 1.0)
	var res := await _pilot(body, inside, id, alpha, tag)
	var through := body.global_position.z < door.z - 0.4
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(4)
	note("  %-20s %-8s %6.1f kg ceiling %5.2f | through: %s in %s s | worst lag %.2f m"
			% [id, tag, float(body.mass), GripBeam.speed_ceiling(body.mass),
			"YES" if through else "NO", res.get("time_s", "-"),
			float(res.get("peak_lag", 0.0))])
	note("       %d frames of contact in transit, %d of them inside the door"
			% [int(res.get("bump", 0)), int(res.get("bump_door", 0))])
	await shot("doorway_%s_alpha%.0f" % [id, alpha * 100.0])
	check("B2 %s (%.0f kg) rounds the corner into the 1.4 m doorway at %s"
			% [id, float(body.mass), tag], through,
			"ended z=%.2f, door z=%.2f, %d frames of contact in the aperture"
			% [body.global_position.z, door.z, int(res.get("bump_door", 0))])
	await clear_props()


# =====================================================================
#  B3 — stacking
# =====================================================================
func _stack(id: String, alpha: float, tag: String) -> void:
	GripBeam.SPEED_ALPHA = alpha
	var base := await place("prop_crate_wood_large", 6.0, -3.0)
	var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
	var top: float = base.global_position.y \
			+ float(Props.prop_meta("prop_crate_wood_large").get("half_height", 0.75))
	var body := await place(id, 0.0, 0.0)
	if not await _grab(body, 3.6):
		check("B3 grabbed %s (%s)" % [id, tag], false)
		await clear_props()
		return
	var mark := Vector3(base.global_position.x, top + half + 0.06,
			base.global_position.z)
	var res := await _pilot(body, mark, id, alpha, tag)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await settle([body, base], 6.0)
	var d := Vector2(body.global_position.x - base.global_position.x,
			body.global_position.z - base.global_position.z).length()
	var stayed := body.global_position.y > base.global_position.y + 0.4
	note("  %-24s %-8s %7.1f kg | lined up in %s s | off-centre %.3f m | up: %s"
			% [id, tag, float(body.mass), res.get("time_s", "-"), d,
			"YES" if stayed else "NO"])
	await shot("stack_%s_alpha%.0f" % [id, alpha * 100.0])
	# ASSERTED ONLY WHERE THE FOOTPRINT FITS THE BASE. prop_road_slab_concrete
	# is 2.4 x 1.8 m on a 1.5 m crate: it overhangs on every side, it is
	# released with whatever residual tilt the carry left it, and it slid off at
	# BOTH tunings (1.52 m vs 1.40 m off-centre) - so that outcome is a property
	# of dropping an overhanging slab, not of the speed ceiling, and this critic
	# will not dress it up as one. It is reported above and nothing more.
	var sz: Array = Props.prop_meta(id).get("size", [1.0, 1.0, 1.0])
	var fits: bool = float(sz[0]) <= 1.5 and float(sz[2]) <= 1.5
	if fits:
		check("B3 %s (%.0f kg) stacks centred on a crate at %s"
				% [id, float(body.mass), tag], stayed and d <= 0.30,
				"off-centre %.3f m, still up: %s, lined up in %s s"
				% [d, stayed, res.get("time_s", "-")])
	else:
		note("       (not asserted: %.1f x %.1f m overhangs the 1.5 m base on"
				% [float(sz[0]), float(sz[2])])
		note("        every side, and it slid off at BOTH tunings)")
	await clear_props()


# =====================================================================
#  B4 — sprint carry
# =====================================================================
func _sprint(id: String, alpha: float, tag: String) -> void:
	GripBeam.SPEED_ALPHA = alpha
	var body := await place(id, 0.0, -18.0)
	if not await _grab(body, 3.6):
		check("B4 grabbed %s (%s)" % [id, tag], false)
		await clear_props()
		return
	await look(Vector2(0.0, -120.0), 10)
	await wait(1.5)
	var cam := player.camera
	var ref := cam.global_basis.orthonormalized().inverse() \
			* (body.global_position - cam.global_position)
	# turn round so the run is INTO open plaza, then walk, then sprint
	await look(Vector2(deg_to_rad(180.0) / Player.MOUSE_SENSITIVITY, 0.0), 24)
	await wait(2.0)
	_hold(KEY_W, true)
	var lag_walk := 0.0
	var samples := 0
	for i in 150:                      # 2.5 s of walking
		await _tree.physics_frame
		if i >= 75:
			lag_walk += _lag(body, ref)
			samples += 1
	lag_walk /= maxf(float(samples), 1.0)
	# ...and now the same run at a sprint
	_hold(KEY_SHIFT, true)
	var lag_mid := 0.0
	var lag_end := 0.0
	var lag_sprint := 0.0
	samples = 0
	for i in 150:                      # 2.5 s of sprinting
		await _tree.physics_frame
		var lag := _lag(body, ref)
		if i == 75:
			lag_mid = lag
		if i == 149:
			lag_end = lag
		if i >= 75:
			lag_sprint += lag
			samples += 1
	lag_sprint /= maxf(float(samples), 1.0)
	_hold(KEY_SHIFT, false)
	_hold(KEY_W, false)
	# and how long it takes to catch up once you stop
	var t := 0.0
	var home := -1.0
	for i in 300:
		await _tree.physics_frame
		t += 1.0 / 60.0
		if home < 0.0 and _lag(body, ref) < 0.25:
			home = t
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	var ceiling := GripBeam.speed_ceiling(body.mass)
	var growth := lag_end - lag_mid
	note("  %-24s %-8s %7.1f kg ceiling %5.2f m/s | standing lag: WALK %.2f m,"
			% [id, tag, float(body.mass), ceiling, lag_walk])
	note("       SPRINT %.2f m (%.2f m -> %.2f m over the last 1.25 s, i.e. %+.2f m"
			% [lag_sprint, lag_mid, lag_end, growth])
	note("       still opening) | catches up %s after you stop"
			% [("in %.2f s" % home) if home >= 0.0 else "NEVER in 5.0 s"])
	check("B4 %s (%.0f kg) at %s: the sprint lag SETTLES instead of running away"
			% [id, float(body.mass), tag], growth <= 0.35,
			"opened a further %+.2f m over 1.25 s of sprinting (%.2f -> %.2f m); "
			% [growth, lag_mid, lag_end]
			+ "ceiling %.2f m/s vs SPRINT_SPEED %.1f" % [ceiling, Player.SPRINT_SPEED])
	await clear_props()


# =====================================================================
#  THE PILOT — plays the game with the real bindings, closed loop.
# =====================================================================
func _pilot(body: RigidBody3D, mark: Vector3, pid: String, alpha: float,
		tag: String) -> Dictionary:
	var cam := player.camera
	# let it rise to the beam before anything is measured: `ref` (the prop's
	# centre relative to the carry point, in camera space) is only meaningful
	# once the prop is actually AT the carry point.
	await look(Vector2(0.0, -150.0), 10)
	await wait(1.5)
	var ref := cam.global_basis.orthonormalized().inverse() \
			* (body.global_position - cam.global_position)
	var t := 0.0
	var steady := 0.0
	var peak_lag := 0.0
	var bump := 0
	var bump_door := 0
	var placed := -1.0
	var walked := 0.0
	var last_p := player.global_position
	var max_step := deg_to_rad(MAX_TURN_DEG) / 60.0 / Player.MOUSE_SENSITIVITY
	while t < BUDGET:
		await _tree.physics_frame
		t += 1.0 / 60.0
		walked += player.global_position.distance_to(last_p)
		last_p = player.global_position

		var carry := cam.global_position + cam.global_basis.orthonormalized() * ref
		peak_lag = maxf(peak_lag, body.global_position.distance_to(carry))
		if body.get_contact_count() > 0:
			bump += 1
			if absf(body.global_position.z - (Yard.SR_CZ + Yard.SR_HALF + Yard.SR_WALL)) < 1.2:
				bump_door += 1

		var err := body.global_position.distance_to(mark)
		if err <= TOL and body.linear_velocity.length() < 0.5:
			steady += 1.0 / 60.0
			if steady >= HOLD_STEADY:
				placed = t
				break
		else:
			steady = 0.0

		# --- steer the crosshair so the CARRY POINT closes on the mark ---
		var to_mark := mark - cam.global_position
		var to_carry := carry - cam.global_position
		var want := to_mark.normalized()
		var have := to_carry.normalized()
		var yaw_err := atan2(have.cross(want).dot(Vector3.UP), have.dot(want))
		var pitch_err := asin(clampf(want.y, -1.0, 1.0)) \
				- asin(clampf(have.y, -1.0, 1.0))
		var rel := Vector2(
				clampf(-yaw_err / Player.MOUSE_SENSITIVITY, -max_step, max_step),
				clampf(-pitch_err / Player.MOUSE_SENSITIVITY, -max_step, max_step))
		if rel.length() > 0.5:
			var e := InputEventMouseMotion.new()
			e.relative = rel
			e.screen_relative = rel
			e.position = _tree.root.get_visible_rect().size * 0.5
			Input.parse_input_event(e)

		# --- walk so the RANGE closes ------------------------------------
		var dh := Vector2(to_mark.x, to_mark.z).length()
		var ch := Vector2(to_carry.x, to_carry.z).length()
		var gap := dh - ch
		_hold(KEY_W, gap > 0.20)
		_hold(KEY_S, gap < -0.20)
	_hold(KEY_W, false)
	_hold(KEY_S, false)
	await frames(2)
	var err_final := body.global_position.distance_to(mark)
	return {
		"id": pid, "alpha": alpha, "tag": tag,
		"mass": body.mass, "t": placed, "err": err_final,
		"time_s": ("%.2f" % placed) if placed >= 0.0 else "NEVER",
		"peak_lag": peak_lag, "bump": bump, "bump_door": bump_door,
		"walked": walked, "rest_err": err_final,
	}


# =====================================================================
func _grab(body: RigidBody3D, back: float) -> bool:
	_stand_at(Vector3(body.global_position.x, Yard.PLAZA_Y + 0.05,
			body.global_position.z + back))
	await frames(2)
	_look_at(body.global_position)
	await frames(3)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	if beam.held_body() == body:
		return true
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	return false


func _lag(body: Node3D, ref: Vector3) -> float:
	var cam := player.camera
	var carry := cam.global_position + cam.global_basis.orthonormalized() * ref
	return body.global_position.distance_to(carry)


func _hold(code: Key, down: bool) -> void:
	if bool(_down.get(code, false)) == down:
		return
	_down[code] = down
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func _stand_at(p: Vector3) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = p


func _look_at(p: Vector3) -> void:
	player.look_at_point(p)
