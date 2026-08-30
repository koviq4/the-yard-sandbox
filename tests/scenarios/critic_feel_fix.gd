extends ToolScenario
## CRITIC — the tuning I would actually ship, measured rather than argued.
##
## critic_feel_carry / _build / _mass established three things:
##   * placement accuracy is UNHARMED by the ceiling (0.067 m for a 760 kg ramp
##     at either tuning) - lining a prop up happens standing still, where the
##     ceiling never binds;
##   * an ordinary 150 deg/s pan throws a 760 kg prop 62.6 deg off the
##     crosshair and off the screen for 25.9% of the manoeuvre;
##   * SPRINTING with anything over ~430 kg is a RUNAWAY, not a lag: the gap
##     opened from 4.18 m to 7.58 m in 1.25 s and was still opening, because
##     the prop's ceiling (5.51 m/s) is below SPRINT_SPEED (8.2 m/s).
##
## The third is the one that is broken rather than merely strong, and it has an
## obvious closed-form fix that changes ONE constant: put the FLOOR of the
## ceiling at the speed the player can run.
##
##     SPEED_FLOOR = SPRINT_SPEED / MAX_SPEED = 8.2 / 18 = 0.456  ->  0.46
##
## Nothing below ~430 kg moves at all (the curve is unchanged there, so every
## bit of mass read the builder bought in the 140-430 kg band survives), and no
## prop can ever again be slower than the player carrying it.
##
## This scenario measures that candidate, and a second one (a gentler ALPHA on
## the same floor), on the same conditions the builder used, in one launch.

const CARRY_DIST := 4.6
const RATES := [150.0, 300.0, 450.0]
const LIGHT := "prop_barrel_plastic"
const HEAVY := "prop_ramp_concrete"          ## 760 kg
const HEAVIEST := "prop_road_slab_concrete"  ## 1149 kg

## [SPEED_ALPHA, SPEED_FLOOR, label]
const CANDIDATES := [
	[0.70, 0.46, "FIX-1 a0.70 f0.46"],
	[0.45, 0.46, "FIX-2 a0.45 f0.46"],
]

var _half_fov_h := 0.0
var _down: Dictionary = {}


func run() -> void:
	await boot()
	GripBeam.reset_tuning()
	var vp: Vector2 = _tree.root.get_visible_rect().size
	_half_fov_h = rad_to_deg(atan(tan(deg_to_rad(player.camera.fov) * 0.5) * vp.x / vp.y))
	note("half-FOV %.1f deg; WALK %.1f m/s; SPRINT %.1f m/s; MAX_SPEED %.1f m/s"
			% [_half_fov_h, Player.WALK_SPEED, Player.SPRINT_SPEED,
			GripBeam.MAX_SPEED])

	note("")
	note("=== the ceiling each candidate gives, across the whole library ======")
	var probe := [14.4, 74.8, 216.8, 328.3, 430.0, 513.0, 760.0, 1149.1]
	for c in [[0.70, 0.30, "SHIPPED  a0.70 f0.30"], CANDIDATES[0], CANDIDATES[1],
			[0.00, 0.30, "OLD-FLAT a0.00"]]:
		GripBeam.SPEED_ALPHA = float(c[0])
		GripBeam.SPEED_FLOOR = float(c[1])
		var line := ""
		var slow := 0
		for m in probe:
			line += " %5.2f" % GripBeam.speed_ceiling(float(m))
		for id in Props.list_props():
			var mm: float = float(Props.prop_meta(id).get("mass", 0.0))
			if mm > 0.0 and GripBeam.speed_ceiling(mm) < Player.SPRINT_SPEED:
				slow += 1
		note("  %-22s |%s |  %d of 93 props slower than a SPRINT"
				% [String(c[2]), line, slow])
	note("  (masses:  14.4  74.8 216.8 328.3 430.0 513.0 760.0 1149 kg)")
	GripBeam.reset_tuning()

	# =================================================================
	note("")
	note("=== 1. THE FLICK TABLE, the builder's own conditions ================")
	var light: Dictionary = {}
	for rate in RATES:
		light[rate] = await _sweep(LIGHT, rate, 0.70, 0.30)
		note("  light %4.0f deg/s | lag %6.3f m | %5.1f deg off-axis | %.1f%% off-screen"
				% [rate, float(light[rate]["peak"]), float(light[rate]["ang"]),
				float(light[rate]["off"])])
	for c in CANDIDATES:
		for rate in RATES:
			var h := await _sweep(HEAVY, rate, float(c[0]), float(c[1]))
			var l: Dictionary = light[rate]
			note("  %-18s %4.0f deg/s | 760 kg (ceiling %5.2f) lag %6.3f m |"
					% [String(c[2]), rate, float(h["ceiling"]), float(h["peak"])])
			note("       %5.1f deg off-axis | %5.1f%% off-screen | RATIO %5.2fx | home in %s"
					% [float(h["ang"]), float(h["off"]),
					float(h["peak"]) / maxf(float(l["peak"]), 1e-4),
					("%.2f s" % float(h["home"])) if float(h["home"]) >= 0.0 else "NEVER"])
			if rate == 150.0:
				check("%s: an ordinary 150 deg/s pan keeps a 760 kg prop ON SCREEN"
						% String(c[2]), float(h["off"]) <= 1.0,
						"%.1f%% off-screen, %.1f deg off-axis (half-FOV %.1f); "
						% [float(h["off"]), float(h["ang"]), _half_fov_h]
						+ "SHIPPED measured 25.9%% off-screen at 62.6 deg")
				check("%s: ...and mass still reads at 150 deg/s (the 1.9x bar)"
						% String(c[2]),
						float(h["peak"]) / maxf(float(l["peak"]), 1e-4) >= 1.9,
						"%.2fx" % (float(h["peak"]) / maxf(float(l["peak"]), 1e-4)))
			if rate == 300.0:
				check("%s: ...and at 300 deg/s (the 1.6x bar)" % String(c[2]),
						float(h["peak"]) / maxf(float(l["peak"]), 1e-4) >= 1.6,
						"%.2fx" % (float(h["peak"]) / maxf(float(l["peak"]), 1e-4)))

	# =================================================================
	note("")
	note("=== 2. THE SPRINT RUNAWAY, the thing the floor exists to kill =======")
	note("    SHIPPED, measured by critic_feel_build: 760 kg opened 4.18 -> 7.58 m")
	note("    over 1.25 s of sprinting and was still opening; 1149 kg 4.31 -> 7.84.")
	for c in CANDIDATES:
		for id in [HEAVY, HEAVIEST]:
			await _sprint(id, float(c[0]), float(c[1]), String(c[2]))
	GripBeam.reset_tuning()
	note("critic_feel_fix complete")


# =====================================================================
func _sweep(id: String, deg_per_s: float, alpha: float, floor_v: float) -> Dictionary:
	GripBeam.SPEED_ALPHA = alpha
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
		check("grabbed %s" % id, false)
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
		if not cam.is_position_in_frustum(body.global_position):
			off += 1
	var home := -1.0
	var t := 0.0
	for i in 180:
		await _tree.physics_frame
		t += 1.0 / 60.0
		var want := cam.global_position + cam.global_basis.orthonormalized() * ref
		if home < 0.0 and body.global_position.distance_to(want) < 0.25:
			home = t
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await clear_props()
	return {"peak": peak, "ang": ang, "off": 100.0 * float(off) / float(n),
			"ceiling": ceiling, "home": home}


func _sprint(id: String, alpha: float, floor_v: float, tag: String) -> void:
	GripBeam.SPEED_ALPHA = alpha
	GripBeam.SPEED_FLOOR = floor_v
	var body := await place(id, 0.0, -18.0)
	if body == null:
		return
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(0.0, Yard.PLAZA_Y + 0.05, -14.4)
	await frames(2)
	player.look_at_point(body.global_position)
	await frames(3)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	if beam.held_body() != body:
		check("sprint grabbed %s (%s)" % [id, tag], false)
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await clear_props()
		return
	await look(Vector2(0.0, -120.0), 10)
	await wait(1.5)
	var cam := player.camera
	var ref := cam.global_basis.orthonormalized().inverse() \
			* (body.global_position - cam.global_position)
	await look(Vector2(deg_to_rad(180.0) / Player.MOUSE_SENSITIVITY, 0.0), 24)
	await wait(2.0)
	_hold(KEY_W, true)
	_hold(KEY_SHIFT, true)
	var mid := 0.0
	var end := 0.0
	var mean := 0.0
	var samples := 0
	for i in 150:
		await _tree.physics_frame
		var carry := cam.global_position + cam.global_basis.orthonormalized() * ref
		var lag := body.global_position.distance_to(carry)
		if i == 75:
			mid = lag
		if i == 149:
			end = lag
		if i >= 75:
			mean += lag
			samples += 1
	mean /= maxf(float(samples), 1.0)
	_hold(KEY_SHIFT, false)
	_hold(KEY_W, false)
	var home := -1.0
	var t := 0.0
	for i in 300:
		await _tree.physics_frame
		t += 1.0 / 60.0
		var carry := cam.global_position + cam.global_basis.orthonormalized() * ref
		if home < 0.0 and body.global_position.distance_to(carry) < 0.25:
			home = t
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	var growth := end - mid
	note("  %-18s %-26s %7.1f kg ceiling %5.2f m/s | sprint lag mean %.2f m"
			% [tag, id, float(body.mass), GripBeam.speed_ceiling(body.mass), mean])
	note("       (%.2f -> %.2f m over the last 1.25 s, %+.2f m) | home in %s"
			% [mid, end, growth,
			("%.2f s" % home) if home >= 0.0 else "NEVER in 5.0 s"])
	check("%s: %s (%.0f kg) sprint lag SETTLES instead of running away"
			% [tag, id, float(body.mass)], growth <= 0.35,
			"opened %+.2f m over 1.25 s (%.2f -> %.2f m), ceiling %.2f vs SPRINT %.1f"
			% [growth, mid, end, GripBeam.speed_ceiling(body.mass),
			Player.SPRINT_SPEED])
	await clear_props()


func _hold(code: Key, down: bool) -> void:
	if bool(_down.get(code, false)) == down:
		return
	_down[code] = down
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func _off_axis_deg(body: Node3D) -> float:
	var cam := player.camera
	var to_prop := body.global_position - cam.global_position
	if to_prop.length_squared() < 1e-6:
		return 0.0
	var fwd := -cam.global_basis.orthonormalized().z
	return rad_to_deg(fwd.angle_to(to_prop.normalized()))
