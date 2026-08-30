extends ToolScenario
## CRITIC — the builder's own flick table, reproduced and then interrogated.
##
## M1  THE BUILDER'S TABLE, on its own conditions (a prop carried at 4.6 m,
##     0.70 s flicks at 150 / 300 / 450 deg/s) — but measuring, alongside the
##     lag in metres it reported, the number it did not: HOW FAR OFF THE
##     CROSSHAIR THE PROP IS IN DEGREES, and what fraction of the flick it
##     spends outside the camera frustum.
##
##     WHAT M1 ASSERTED WHEN IT WAS WRITTEN, AND WHY IT DOES NOT ANY MORE.
##     The tuning of the day was chosen to maximise a heavy/light LAG RATIO at
##     450 deg/s, and this critic's argument was that if the LIGHT prop — the
##     denominator, the control the whole ratio rests on — is ALSO off the
##     screen at 450, then the ratio compares two props the player cannot see.
##     The check stated that argument the way a critic states one: as an
##     INVERTED evidence check ("the light prop is still on the screen at
##     450 deg/s") that was red on purpose, because red was the finding.
##
##     THAT QUESTION IS SETTLED AND THIS FILE NO LONGER RE-OPENS IT. The
##     grip-feel wave's P4 accepted the argument: the 450 deg/s ratio bar was
##     RETIRED from `critic_grip_feel` and replaced by a legibility bar — at an
##     ordinary 150 deg/s pan, a 760 kg prop stays ON THE SCREEN — and
##     `SPEED_FLOOR` went to `SPRINT_SPEED / MAX_SPEED`. A check that keeps
##     asserting the opposite of a decision that has been taken is not evidence
##     any more, it is a duplicate of a closed argument that can only ever be
##     red. So M1 now asserts the settled position, in the same three sweeps and
##     off the same instrument:
##       * the ordinary 150 deg/s pan keeps BOTH props on the screen (the bar
##         that replaced the retired one);
##       * the retired 450 deg/s bar really was measuring something invisible —
##         the light control is past half-FOV and off-screen for a large part of
##         the flick — which is the FINDING, kept, as an assertion that is true
##         rather than one that is false;
##       * and a CALIBRATION: the same 150 deg/s pan with `SPEED_FLOOR` forced
##         back to 0.30, in the same launch, which has to fail the first bar or
##         the first bar is not an instrument.
##
## M2  WHERE THE KNEE IS. The ceiling is inert below SPEED_REF and bites hard
##     above it; the prop library has 23 props over 140 kg. This sweeps the
##     middle of that range on ONE ordinary 150 deg/s pan and reports the mass
##     at which the prop leaves the frame — and now asserts the two properties
##     the knee has to have, on props that were really carried rather than off
##     the registry: none of the six heaviest families is slower on the beam
##     than the player carrying it, and every one of them stays on the screen
##     through that pan. Both were FALSE at `SPEED_FLOOR 0.30`: three of the six
##     had a ceiling under `SPRINT_SPEED` (7.25 / 6.23 / 5.40 m/s against 8.2)
##     and two of them spent 7.4% and 25.9% of an ordinary pan off-screen.
##
## M3  TUNNELLING. The builder's claim is that nothing can move faster than it
##     could before, so the budget only tightened, and that its worst physics
##     step anywhere was 0.2986 m against 0.300. This tries to beat that with
##     the prop the change does NOT slow down — a light one, which still gets
##     the whole 18 m/s — whipped into the dev wall at 600 deg/s.

const CARRY_DIST := 4.6            ## the builder's own carry distance
const RATES := [150.0, 300.0, 450.0]
const ALPHAS := [0.70, 0.45, 0.00]
const LIGHT := "prop_barrel_plastic"      ## 14.25 kg, the builder's light prop
const HEAVY := "prop_ramp_concrete"       ## 760 kg, the builder's heavy prop

const KNEE := ["prop_crate_wood_large", "prop_ramp_metal",
	"prop_road_slab_concrete_small", "prop_beam_concrete",
	"prop_sphere_metal_large", "prop_barrier_concrete"]

var _half_fov_h := 0.0
var _worst_step := 0.0
var _worst_step_where := ""


func run() -> void:
	await boot()
	GripBeam.reset_tuning()
	var vp: Vector2 = _tree.root.get_visible_rect().size
	_half_fov_h = rad_to_deg(atan(tan(deg_to_rad(player.camera.fov) * 0.5) * vp.x / vp.y))
	note("half-FOV %.1f deg horizontal; carry distance for M1 is %.2f m (the builder's)"
			% [_half_fov_h, CARRY_DIST])

	# =================================================================
	note("")
	note("=== M1. THE BUILDER'S FLICK TABLE, WITH THE MISSING COLUMN =========")
	var light: Dictionary = {}
	for rate in RATES:
		light[rate] = await _sweep(LIGHT, rate, 0.70, "light")
	var heavy: Dictionary = {}
	for a in ALPHAS:
		for rate in RATES:
			var h := await _sweep(HEAVY, rate, a, "heavy a%.2f" % a)
			heavy["%.2f/%.0f" % [a, rate]] = h
			var l: Dictionary = light[rate]
			var ratio: float = float(h["peak"]) / maxf(float(l["peak"]), 1e-4)
			note("  %4.0f deg/s  alpha %.2f | heavy lag %6.3f m (%5.1f deg off-axis,"
					% [rate, a, float(h["peak"]), float(h["ang"])])
			note("            %5.1f%% off-screen) | light lag %6.3f m (%5.1f deg,"
					% [float(h["off"]), float(l["peak"]), float(l["ang"])])
			note("            %5.1f%% off-screen) | RATIO %5.2fx"
					% [float(l["off"]), ratio])
	note("")
	note("  the builder's claimed ratios: 5.76x / 1.89x / 1.51x at 150/300/450,")
	note("  against 2.56x / 1.22x / 1.10x before the change.")
	await _m1_bars(light, heavy)

	# =================================================================
	note("")
	note("=== M2. WHERE THE KNEE IS — one ordinary 150 deg/s pan =============")
	GripBeam.reset_tuning()
	var knee_mass := 0.0
	var too_slow: Array = []
	var on_screen := 0
	var swept := 0
	for id in KNEE:
		var r := await _sweep(id, 150.0, 0.70, "knee")
		if r.is_empty():
			continue
		swept += 1
		if float(r["ceiling"]) < Player.SPRINT_SPEED:
			too_slow.append("%s %.2f m/s" % [id, float(r["ceiling"])])
		if float(r["off"]) <= 1.0 and float(r["ang"]) < _half_fov_h:
			on_screen += 1
		note("  %-30s %7.1f kg | ceiling %5.2f m/s | lag %5.2f m | %5.1f deg off-axis"
				% [id, float(r["mass"]), float(r["ceiling"]), float(r["peak"]),
				float(r["ang"])])
		note("      | %4.1f%% of an ORDINARY pan spent off the screen | can it keep up"
				% float(r["off"]))
		note("      with a sprint (%.1f m/s)? %s"
				% [Player.SPRINT_SPEED,
				"yes" if float(r["ceiling"]) >= Player.SPRINT_SPEED else "NO"])
		if knee_mass <= 0.0 and float(r["ang"]) > _half_fov_h * 0.6:
			knee_mass = float(r["mass"])
	note("")
	note("  the mass at which an ordinary 150 deg/s pan throws the prop past 60%%")
	note("  of the half-FOV (i.e. two thirds of the way to the screen edge): %.0f kg"
			% knee_mass)
	# THE TWO PROPERTIES THE KNEE HAS TO HAVE. Every one of these six props is
	# over SPEED_REF, i.e. every one of them is ON the clamp - so if the clamp is
	# ever set below what a player can run at, this is the sweep that says so.
	# `critic_grip_feel` states the same thing across the whole 93-prop library
	# off the registry; this one states it about props that were actually
	# carried, at the far end of the mass range, on a pan a player makes all day.
	check("M2 none of the six heaviest families is slower on the beam than the "
			+ "player carrying it (SPRINT_SPEED %.1f m/s)" % Player.SPRINT_SPEED,
			too_slow.is_empty(),
			"%d of %d under sprint speed%s" % [too_slow.size(), swept,
			("" if too_slow.is_empty() else ": " + ", ".join(too_slow))])
	check("M2 ...and every one of them stays ON THE SCREEN through that pan",
			swept > 0 and on_screen == swept,
			"%d of %d inside the frustum for the whole pan (half-FOV %.1f deg)"
			% [on_screen, swept, _half_fov_h])

	# =================================================================
	note("")
	note("=== M3. TUNNELLING: the prop the change does NOT slow down =========")
	GripBeam.reset_tuning()
	for id in [LIGHT, "prop_crate_wood", "prop_sphere_metal_small"]:
		await _slam(id)
	note("")
	note("  worst single physics step anywhere in this scenario: %.4f m (%s)"
			% [_worst_step, _worst_step_where])
	check("M3 no physics step beats the 0.300 m budget (builder measured 0.2986)",
			_worst_step < 0.300, "worst %.4f m in %s"
			% [_worst_step, _worst_step_where])
	GripBeam.reset_tuning()
	note("critic_feel_mass complete")


# =====================================================================
#  M1's THREE ASSERTIONS — see the header for why they are not the one this
#  file shipped with.
# =====================================================================
func _m1_bars(light: Dictionary, heavy: Dictionary) -> void:
	var l150: Dictionary = light[150.0]
	var l450: Dictionary = light[450.0]
	# The heavy prop at the shipped tuning on the same ordinary pan — the row the
	# table above already measured, not a fourth sweep of the same manoeuvre.
	var h150: Dictionary = heavy.get("0.70/150", {})
	# ...and the SAME pan with the floor forced back to 0.30. This is the defect
	# reintroduced INSIDE the scenario, so the bar above is re-proved to be an
	# instrument on every run rather than once by hand.
	var cal := await _sweep(HEAVY, 150.0, 0.70, "150 CALIBRATION floor 0.30", 0.30)
	GripBeam.reset_tuning()
	if h150.is_empty() or cal.is_empty() or l150.is_empty() or l450.is_empty():
		check("M1 the three sweeps the bars are read off all ran", false)
		return

	note("")
	note("  M1 BARS   sweep                       ceiling  off-axis  off-screen")
	for row in [["light 14.2 kg @150", l150], ["heavy 760 kg @150", h150],
			["heavy 760 kg @150 f0.30", cal], ["light 14.2 kg @450", l450]]:
		var r: Dictionary = row[1]
		note("            %-27s %5.2f m/s %6.1f deg  %5.1f%%"
				% [String(row[0]), float(r["ceiling"]), float(r["ang"]),
				float(r["off"])])
	note("            (half-FOV %.1f deg horizontal — where the screen ends)"
			% _half_fov_h)

	# 1. THE BAR THAT REPLACED THE RETIRED ONE.
	check("M1 an ORDINARY 150 deg/s pan keeps BOTH props on the screen — the "
			+ "legibility bar that replaced the retired 450 deg/s ratio",
			float(h150["off"]) <= 1.0 and float(h150["ang"]) < _half_fov_h
					and float(l150["off"]) <= 1.0
					and float(l150["ang"]) < _half_fov_h,
			"760 kg: %.1f deg off the crosshair, %.1f%% off-screen; 14.2 kg: "
			% [float(h150["ang"]), float(h150["off"])]
			+ "%.1f deg, %.1f%% (half-FOV %.1f)"
			% [float(l150["ang"]), float(l150["off"]), _half_fov_h])

	# 2. THE CALIBRATION. Without this, check 1 is a check that cannot fail.
	check("M1 CALIBRATION: the same pan at SPEED_FLOOR 0.30 does NOT keep it on "
			+ "the screen, so the bar above is an instrument that fires",
			float(cal["ang"]) > _half_fov_h and float(cal["off"]) > 5.0,
			"at floor 0.30 the ceiling is %.2f m/s and the 760 kg prop is %.1f "
			% [float(cal["ceiling"]), float(cal["ang"])]
			+ "deg off the crosshair, off-screen for %.1f%% of the pan"
			% float(cal["off"]))

	# 3. THE FINDING THIS FILE WAS WRITTEN TO MAKE, kept — as the true statement
	#    it always was rather than as the false one it used to assert.
	check("M1 the retired 450 deg/s ratio bar really was comparing two props the "
			+ "player cannot see: its LIGHT control is off the screen there",
			float(l450["ang"]) > _half_fov_h and float(l450["off"]) > 25.0,
			"the 14.2 kg control sits %.1f deg off the crosshair at 450 deg/s "
			% float(l450["ang"])
			+ "(half-FOV %.1f) and is outside the frustum for %.1f%% of the "
			% [_half_fov_h, float(l450["off"])]
			+ "flick — which is why critic_grip_feel retired that bar")


# =====================================================================
## `floor_v` < 0 leaves `SPEED_FLOOR` alone (i.e. whatever `reset_tuning()`
## ships); pass a number to sweep the floor itself, which is what M1's
## calibration does.
func _sweep(id: String, deg_per_s: float, alpha: float, tag: String,
		floor_v: float = -1.0) -> Dictionary:
	GripBeam.SPEED_ALPHA = alpha
	if floor_v >= 0.0:
		GripBeam.SPEED_FLOOR = floor_v
	var body := await place(id, 0.0, 0.0)
	if body == null:
		return {}
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(0.0, Yard.PLAZA_Y + 0.05, CARRY_DIST)
	await frames(2)
	player.look_at_point(body.global_position)
	await frames(3)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	if beam.held_body() != body:
		check("M grabbed %s (%s)" % [id, tag], false)
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await clear_props()
		return {}
	await look(Vector2(0.0, -190.0), 10)
	await wait(1.5)
	var cam := player.camera
	var ref := cam.global_basis.orthonormalized().inverse() \
			* (body.global_position - cam.global_position)
	var ceiling := GripBeam.speed_ceiling(body.mass)

	var steps := int(0.70 * 60.0)
	var total_px := deg_to_rad(deg_per_s) * 0.70 / Player.MOUSE_SENSITIVITY
	var step := Vector2(-total_px / float(steps), 0.0)
	var peak := 0.0
	var ang := 0.0
	var off := 0
	var n := 0
	var vpeak := 0.0
	var last := body.global_position
	for i in steps + 12:
		if i < steps:
			var e := InputEventMouseMotion.new()
			e.relative = step
			e.screen_relative = step
			e.position = _tree.root.get_visible_rect().size * 0.5
			Input.parse_input_event(e)
		await _tree.physics_frame
		n += 1
		var want := cam.global_position + cam.global_basis.orthonormalized() * ref
		peak = maxf(peak, body.global_position.distance_to(want))
		ang = maxf(ang, _off_axis_deg(body))
		vpeak = maxf(vpeak, body.linear_velocity.length())
		if not cam.is_position_in_frustum(body.global_position):
			off += 1
		_step(body, last, "%s %s %.0f deg/s" % [id, tag, deg_per_s])
		last = body.global_position
	# and let it come home
	var home := -1.0
	var t := 0.0
	for i in 180:
		await _tree.physics_frame
		t += 1.0 / 60.0
		var want := cam.global_position + cam.global_basis.orthonormalized() * ref
		if home < 0.0 and body.global_position.distance_to(want) < 0.25:
			home = t
		_step(body, last, "%s %s recovery" % [id, tag])
		last = body.global_position
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	var mass := body.mass
	await clear_props()
	return {"peak": peak, "ang": ang, "off": 100.0 * float(off) / float(n),
			"mass": mass, "ceiling": ceiling, "vpeak": vpeak, "home": home}


## Whip a prop into the dev wall as hard as the tool allows and watch the step.
func _slam(id: String) -> void:
	var body := await place(id, 66.0, -6.0)
	if body == null:
		return
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(63.0, Yard.PLAZA_Y + 0.05, -6.0)
	await frames(2)
	player.look_at_point(body.global_position)
	await frames(3)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	if beam.held_body() != body:
		check("M3 grabbed %s" % id, false)
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await clear_props()
		return
	await scroll(true, 8)                     # push it out toward MAX_DIST
	await look(Vector2(0.0, -120.0), 10)
	await wait(1.4)
	var last := body.global_position
	var worst := 0.0
	# four hard reversals across the wall face at 600 deg/s
	for pass_i in 4:
		var dir := 1.0 if pass_i % 2 == 0 else -1.0
		var steps := 24
		var total_px := deg_to_rad(600.0) * (float(steps) / 60.0) / Player.MOUSE_SENSITIVITY
		var step := Vector2(dir * total_px / float(steps), 0.0)
		for i in steps:
			var e := InputEventMouseMotion.new()
			e.relative = step
			e.screen_relative = step
			e.position = _tree.root.get_visible_rect().size * 0.5
			Input.parse_input_event(e)
			await _tree.physics_frame
			worst = maxf(worst, body.global_position.distance_to(last))
			_step(body, last, "%s slam" % id)
			last = body.global_position
	var through := body.global_position.x > 73.0
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(4)
	note("  %-26s %6.1f kg ceiling %5.2f m/s | worst step %.4f m | ended x=%.2f"
			% [id, float(body.mass), GripBeam.speed_ceiling(body.mass), worst,
			body.global_position.x])
	check("M3 %s did not come out the far side of the dev wall" % id, not through,
			"x=%.2f (wall face is x=71.7..72.3)" % body.global_position.x)
	await clear_props()


func _step(body: Node3D, last: Vector3, where: String) -> void:
	var d := body.global_position.distance_to(last)
	if d > _worst_step:
		_worst_step = d
		_worst_step_where = where


func _off_axis_deg(body: Node3D) -> float:
	var cam := player.camera
	var to_prop := body.global_position - cam.global_position
	if to_prop.length_squared() < 1e-6:
		return 0.0
	var fwd := -cam.global_basis.orthonormalized().z
	return rad_to_deg(fwd.angle_to(to_prop.normalized()))
