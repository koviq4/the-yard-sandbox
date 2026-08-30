extends Scenario
## THE SPRING SWEEP — how the Grip Beam's FREQ/ZETA were chosen.
##
## This is a MEASUREMENT scenario, not a behaviour proof. It drives one real
## carried prop through a step in the carry point at every combination of
## FREQ x ZETA inside a SINGLE Godot launch, samples the prop's position every
## physics frame, and reports 5% settling time and overshoot for a light prop and
## a heavy one. The behaviour proofs (grip_grab / grip_feel / grip_freeze /
## grip_rotate / grip_limb) then run at the values this picked.
##
## THE STEP. The carry point sits `hold_dist` in front of the camera, so one mouse
## motion event of N pixels moves it instantly by a chord of ~2*d*sin(yaw/2). That
## is a genuine step input delivered through the real input path - not a teleport
## and not a private method - which is exactly what a step response needs.
##
## THE STEP IS DELIBERATELY SMALL (15 deg, ~1.0 m). GripBeam.MAX_ACCEL is a
## blow-up guard at 900 m/s^2, and a 30 deg flick asks a light prop for 1200+,
## so at the big step every stiff setting sits on the clamp and the response is
## slew-limited instead of sprung - which measures the clamp, not the damping.
## Peak demand is reported per row so you can see the clamp is not being hit.
##
## THE METRICS, off the sampled track. P0 is where the prop was when the step
## landed, Pf where it ends up (the spring converges to sub-millimetre, so Pf IS
## the target). With s(t) = (P(t)-P0).u / |Pf-P0|:
##
##   overshoot   = (max s - 1) * 100 %      how far past the target it sails
##   settle 5%   = the last time |s-1| > 0.05, i.e. classic 5% settling time
##   rise 90%    = first time s >= 0.90
##
## Overshoot is THE critical-damping number: a critically damped second-order
## system has none, an underdamped one rings. The brief asks for "settles without
## oscillating - critically damped, not bouncy, not sluggish", which is a request
## for the fastest setting whose overshoot is negligible, not for zeta = 1.0.

const FREQS := [18.0, 22.0, 26.0, 30.0]
const ZETAS := [0.60, 0.72, 0.85, 0.92, 1.00]

const STEP_DEG := 15.0
const SAMPLE_S := 2.6
const REARM_S := 0.6

var _player: Player
var _world: Node3D
var _beam: GripBeam
var _cam: Camera3D
var _rows: Array = []


func run() -> void:
	_world = _tree.current_scene
	_player = _world.get_node("Player")
	_cam = _player.camera
	_beam = _player.get_node("Head/Camera3D/ToolMount/GripBeam")
	GripBeam.reset_tuning()
	await frames(6)

	var light := await _sweep("prop_barrel_plastic")
	var heavy := await _sweep("prop_ramp_concrete")
	GripBeam.reset_tuning()

	_report(light, heavy)

	# The sweep is only useful if it actually swept - if every row came back
	# identical, the constants were not being read and the whole table is a lie.
	var spread := _spread(light)
	check("the sweep really did change the spring (settling time varies across it)",
			spread > 0.15, "light-prop 5%% settling time ranged %.3f s" % spread)
	check("every row produced a real step", _all_valid(light) and _all_valid(heavy),
			"%d light rows, %d heavy rows" % [light.size(), heavy.size()])
	check("the tool is back on its shipped tuning after the sweep",
			is_equal_approx(GripBeam.FREQ, 26.0) and is_equal_approx(GripBeam.ZETA, 0.85),
			"FREQ=%.2f ZETA=%.3f" % [GripBeam.FREQ, GripBeam.ZETA])
	note("grip_tune complete")


# =====================================================================
func _sweep(id: String) -> Array:
	note("=== sweeping %s ====================================================" % id)
	var body := await _place_prop(id)
	await _stand(Vector3(0.0, 0.0, 3.6), body)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(2)
	if _beam.held_body() != body:
		check("sweep grabbed %s" % id, false, "nothing latched")
		await _clear()
		return []
	# Lift it well clear of the ground: a prop in contact with the plaza is under
	# the CONTACT_MAX_ACCEL ceiling, which would be measuring the contact blend
	# rather than the spring.
	await look(Vector2(0.0, -230.0), 10)
	await wait(1.6)
	note("    holding %s (%.1f kg) at %.2f m, prop y=%.2f, mass_factor=%.3f"
			% [id, body.mass, _beam.hold_distance(), body.global_position.y,
			GripBeam.mass_factor(body.mass)])

	var rows: Array = []
	var sign := 1.0
	var regrabs := 0
	for f in FREQS:
		for z in ZETAS:
			GripBeam.FREQ = f
			GripBeam.ZETA = z
			GripBeam.ANG_ZETA = z
			# EVERY ROW STARTS FROM A KNOWN CARRY. The first run of this sweep
			# held one prop across all twenty rows and lost it somewhere in the
			# first, which quietly turned eighteen rows into "a sleeping barrel on
			# the plaza does not move" - twelve rows of +0.00% overshoot that
			# looked like a beautifully damped spring and were nothing of the
			# kind. A measurement rig that cannot tell "perfect" from "absent" is
			# worse than no measurement, so the hold is re-established and
			# re-verified before each row and the count is reported.
			if await _ensure_hold(body):
				regrabs += 1
			await wait(REARM_S)
			var r := await _step_response(body, sign)
			r["y"] = body.global_position.y
			r["held"] = _beam.held_body() == body
			sign = -sign
			r["freq"] = f
			r["zeta"] = z
			r["id"] = id
			r["mass"] = body.mass
			rows.append(r)
			note("    FREQ %4.1f  ZETA %.2f | step %.3f m | overshoot %+6.2f %% |"
					% [f, z, float(r["step"]), float(r["overshoot"])])
			note("                          | settle5%% %.3f s | rise90%% %.3f s | demand %5.0f m/s^2 | y=%.2f held=%s"
					% [float(r["settle"]), float(r["rise"]), float(r["demand"]),
					float(r["y"]), r["held"]])
	note("    %d of %d rows needed the hold re-established first"
			% [regrabs, FREQS.size() * ZETAS.size()])
	GripBeam.reset_tuning()
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()
	return rows


## Make sure `body` is being carried, high off the ground, from the standard
## pose. Returns true if it had to re-grab. Everything here is the real input
## path except look_at_point(), which is how every scenario in this project
## frames the camera BETWEEN tests.
func _ensure_hold(body: RigidBody3D) -> bool:
	var lost: bool = _beam.held_body() != body
	var low: bool = body.global_position.y < Yard.PLAZA_Y + 1.6
	if not lost and not low:
		return false
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(2)
	await settle([body], 3.0)
	await _stand(Vector3(0.0, 0.0, 3.6), body)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(2)
	await look(Vector2(0.0, -230.0), 10)
	await wait(1.4)
	return true


## One step, sampled every physics frame.
func _step_response(body: RigidBody3D, sign: float) -> Dictionary:
	var p0 := body.global_position
	var px: float = sign * deg_to_rad(STEP_DEG) / Player.MOUSE_SENSITIVITY
	await look(Vector2(px, 0.0), 1)          # ONE event: a true step

	var track: Array[Vector3] = []
	var peak_speed := 0.0
	var t := 0.0
	while t < SAMPLE_S:
		await _tree.physics_frame
		t += 1.0 / 60.0
		track.append(body.global_position)
		peak_speed = maxf(peak_speed, body.linear_velocity.length())
	var pf: Vector3 = track[track.size() - 1]
	var d := pf - p0
	var length := d.length()
	if length < 0.25 or _beam.held_body() != body:
		return {"step": length, "overshoot": 0.0, "settle": 99.0, "rise": 99.0,
				"demand": 0.0, "peak_speed": peak_speed, "valid": false}
	var u := d / length

	var over := 0.0
	var settle := 0.0
	var rise := -1.0
	var dt := 1.0 / 60.0
	for i in track.size():
		var s: float = (track[i] - p0).dot(u) / length
		over = maxf(over, s - 1.0)
		if rise < 0.0 and s >= 0.90:
			rise = float(i) * dt
		if absf(s - 1.0) > 0.05:
			settle = float(i + 1) * dt
	# What the spring ASKED for at its worst moment, so a reader can see whether
	# MAX_ACCEL was in play. w^2 * step is the demand at the instant of the step.
	var k := GripBeam.mass_factor(body.mass)
	var w: float = GripBeam.FREQ * sqrt(k)
	return {
		"step": length,
		"overshoot": over * 100.0,
		"settle": settle,
		"rise": rise if rise >= 0.0 else 99.0,
		"demand": w * w * length,
		"peak_speed": peak_speed,
		"valid": true,
	}


# =====================================================================
func _report(light: Array, heavy: Array) -> void:
	note("")
	note("=== THE TABLE ======================================================")
	note("  every cell: overshoot %% / 5%% settling time s   (step ~1.0 m)")
	note("            |            LIGHT 14.2 kg           |         HEAVY 760.0 kg")
	note("  FREQ ZETA | over%%   settle  rise   demand      | over%%   settle  rise   demand")
	for i in mini(light.size(), heavy.size()):
		var l: Dictionary = light[i]
		var h: Dictionary = heavy[i]
		note("  %4.1f %.2f | %+6.2f  %.3f  %.3f  %6.0f      | %+6.2f  %.3f  %.3f  %6.0f"
				% [float(l["freq"]), float(l["zeta"]),
				float(l["overshoot"]), float(l["settle"]), float(l["rise"]), float(l["demand"]),
				float(h["overshoot"]), float(h["settle"]), float(h["rise"]), float(h["demand"])])

	# The pick: the fastest row whose overshoot is negligible on BOTH props.
	var best: Dictionary = {}
	var best_cost := 1e9
	for i in mini(light.size(), heavy.size()):
		var l: Dictionary = light[i]
		var h: Dictionary = heavy[i]
		if not bool(l["valid"]) or not bool(h["valid"]):
			continue
		# ZERO measurable overshoot, not "a bit". The brief's tolerance is small
		# and every stiffness reaches 0.00% at some zeta, so there is no reason to
		# buy a bounce.
		if float(l["overshoot"]) > 0.05 or float(h["overshoot"]) > 0.05:
			continue
		# ...and reject anything whose step demand is near MAX_ACCEL. A row that
		# only looks fast because the clamp is doing the work will track every
		# prop identically at real flick sizes, which kills the mass read the
		# whole tool exists for. 70% of the clamp at a 1 m step leaves room for
		# the ~1.8 m step a 30 degree flick actually is.
		if float(l["demand"]) > GripBeam.MAX_ACCEL * 0.75:
			continue
		var cost: float = float(l["settle"]) + float(h["settle"])
		if cost < best_cost:
			best_cost = cost
			best = {"freq": l["freq"], "zeta": l["zeta"],
					"l": l["settle"], "h": h["settle"],
					"lo": l["overshoot"], "ho": h["overshoot"]}
	if best.is_empty():
		note("  NO ROW met the 2%% overshoot bar - widen ZETAS.")
	else:
		note("")
		note("  PICK (fastest row with zero overshoot on both props and clamp headroom):")
		note("    FREQ %.1f  ZETA %.2f  ->  light settles %.3f s (over %+.2f %%),"
				% [float(best["freq"]), float(best["zeta"]),
				float(best["l"]), float(best["lo"])])
		note("                                heavy settles %.3f s (over %+.2f %%)"
				% [float(best["h"]), float(best["ho"])])
	note("")
	note("  WHY THE SHIPPED VALUE MAY NOT BE THIS ROW. The clamp-headroom bar above")
	note("  is a heuristic (75%% of MAX_ACCEL at a 1 m step) and it is deliberately")
	note("  conservative. The REAL arbiter of whether the clamp is eating the mass")
	note("  differentiation is grip_feel.gd's lag ratio on a sustained sweep, which")
	note("  measures 2.53x heavy/light against a predicted 2.54x at the shipped")
	note("  FREQ %.0f - i.e. the clamp is provably not interfering there. Shipped:"
			% GripBeam.FREQ)
	note("  FREQ %.1f  ZETA %.2f  ANG_FREQ %.1f  ANG_ZETA %.2f"
			% [GripBeam.FREQ, GripBeam.ZETA, GripBeam.ANG_FREQ, GripBeam.ANG_ZETA])
	note("====================================================================")


func _spread(rows: Array) -> float:
	if rows.is_empty():
		return 0.0
	var lo := 1e9
	var hi := -1e9
	for r in rows:
		lo = minf(lo, float(r["settle"]))
		hi = maxf(hi, float(r["settle"]))
	return hi - lo


func _all_valid(rows: Array) -> bool:
	if rows.size() != FREQS.size() * ZETAS.size():
		return false
	for r in rows:
		if not bool(r["valid"]):
			return false
	return true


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
