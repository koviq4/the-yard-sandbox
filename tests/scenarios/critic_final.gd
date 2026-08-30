extends ToolScenario
## THE FINAL VISUAL CRITIC PASS — ART_DIRECTION.md §9, run on the finished build.
##
## Not a builder test. Every frame here was framed by someone with NO interest in
## the answer, and several of them are angles a builder would not pick: straight
## into the sun, ankle height on bare grass, the raking view down the dev-wall
## row, the inside of the white block, a heap of ragdolls, a cart mid-drive.
##
## Assertions only sanity-check the CAPTURE (the camera got where it was sent,
## the pile settled, the beam latched). Every judgement is a NOTE carrying the
## measured pixels, because §9's criteria are pixel claims and a critic who
## cannot show the pixels is guessing.
##
## Runs in the FURNISHED yard for the world tour (§7's clutter is part of the
## finished build), then clears it for the controlled sections.

const SUN_PATH := "Atmosphere/Sun"

const PILE_REST := 30.0
## "...and nothing has left the plaza", said in metres: the whole 60 x 60 m slab
## with headroom. The heap is dropped within a few metres of (3, 2), so this
## fires on a prop that has been flung off the build area and on nothing else.
const PILE_AREA := AABB(Vector3(-Yard.PLAZA_HALF, Yard.PLAZA_Y - 0.10,
		-Yard.PLAZA_HALF),
		Vector3(Yard.PLAZA_HALF * 2.0, 40.0, Yard.PLAZA_HALF * 2.0))

var _pile: Array = []
var _tot_white := 0
var _tot_black := 0
var _tot_frames := 0
var deck: RigidBody3D
var rail_l: RigidBody3D
var rail_r: RigidBody3D
var cart_wheels: Array = []
var _last: Image = null

const RAIL_Y := 0.5
const DECK_Y := 0.6325
const RAIL_Z := 0.5
const WHEEL_X := 0.5


func _init() -> void:
	keeps_yard_clutter = true


func run() -> void:
	await boot()
	note("=== CRITIC FINAL — §9 visual review of the finished build ===")
	note("viewport %s" % [_tree.root.get_visible_rect().size])
	_audit_lights()
	_audit_emissive()
	_audit_env()
	_audit_shadow_casters()

	await _a_world_tour()
	await _b_adversarial_angles()
	await clear_props()
	await _c_props_and_materials()
	await _d_grip_beam_weight()
	await _e_physics_states()
	await _f_ragdolls()
	await _g_cart()
	await _h_spawn_menu()
	await _i_screenshot_room()
	await _j_perf()

	note("=== TOTALS across %d measured frames: pure#ffffff=%d  pure#000000=%d ==="
			% [_tot_frames, _tot_white, _tot_black])
	note("critic_final complete: %d frames" % shots.size())


# =====================================================================
#  A. the world tour, furnished, at eye height
# =====================================================================
func _a_world_tour() -> void:
	note("--- A. the world as a player finds it -------------------------------")
	var eye := Vector3(0.0, Yard.PLAZA_Y, 0.0)

	# 1. spawn, standing. The first frame of the game.
	var sp := (world.get_node("Yard") as Yard).player_spawn()
	await cam(sp.origin, rad_to_deg(sp.basis.get_euler().y), 0.0)
	await frame("A01_spawn_first_frame", [["sky_hi", 0.5, 0.08],
			["horizon", 0.5, 0.46], ["ground_near", 0.5, 0.92]])

	# 2. plaza centre, eye height, looking at the white block.
	await cam(eye, 0.0, 0.0)
	await frame("A02_plaza_eye_north", [["sky", 0.5, 0.1], ["block", 0.52, 0.44],
			["plaza_near", 0.5, 0.94], ["plaza_mid", 0.3, 0.7]])
	_row_probe("A02_plaza_eye_north", 0.94)

	# 3. the establishing shot: standing on top of the 8 m calibration wall,
	#    looking west across the whole yard. A player gets up here by building.
	await cam(Vector3(Yard.TW_X, Yard.GRASS_Y + 8.0, 0.0), 90.0, -6.0)
	await frame("A03_establishing_from_wall", [["sky", 0.5, 0.06],
			["hills", 0.5, 0.42], ["plaza", 0.5, 0.66], ["grass", 0.12, 0.56]])

	# 4. the white block from outside, south face, standing on the grass.
	await cam(Vector3(8.0, Yard.GRASS_Y, -45.0), 0.0, 6.0)
	await frame("A04_white_block_outside", [["wall_lit", 0.22, 0.42],
			["wall_shade", 0.62, 0.42], ["opening", 0.5, 0.6],
			["cornice_shadow", 0.30, 0.24]])
	_region_stats("A04 wall", 0.14, 0.34, 0.30, 0.52)

	# 5. inside the block, on interior ramp A.
	var run_len: float = Yard.B_FLOOR_H / tan(deg_to_rad(Yard.B_RAMP_PITCH_DEG))
	var ramp_x: float = Yard.B_X0 + 3.0 + run_len * 0.45
	var ramp_y: float = Yard.PLAZA_Y + Yard.B_FLOOR_H * 0.45
	var ramp_z: float = Yard.B_Z0 + 4.0 + Yard.B_RAMP_W * 0.5
	await cam(Vector3(ramp_x, ramp_y + 0.15, ramp_z), -90.0, -4.0)
	await frame("A05_white_block_inside_ramp", [["deck", 0.5, 0.82],
			["inner_wall", 0.12, 0.45], ["ceiling", 0.5, 0.10],
			["opening", 0.78, 0.42]])

	# 6. the dev walls, close enough to read 0.25 m minor / 1 m major.
	await cam(Vector3(Yard.TW_X - 5.0, Yard.GRASS_Y, -6.0), -90.0, 12.0)
	await frame("A06_dev_wall_close", [["panel", 0.5, 0.5], ["panel2", 0.32, 0.62]])
	_row_probe("A06_dev_wall_close", 0.5)
	_region_stats("A06 dev panel", 0.35, 0.35, 0.65, 0.65)

	# 7. the whole dev-wall row, raking. The angle a builder avoids.
	await cam(Vector3(Yard.TW_X, Yard.GRASS_Y, -46.0), 178.0, 1.0)
	await frame("A07_dev_walls_raking", [["edge", 0.5, 0.5], ["grass", 0.2, 0.8]])

	# 8. the half-pipe, from its mouth.
	await cam(Vector3(0.0, Yard.GRASS_Y, 56.0), 180.0, 3.0)
	await frame("A08_half_pipe", [["trough", 0.5, 0.56], ["grass", 0.5, 0.86],
			["sky", 0.5, 0.12]])

	# 9. the pond, ankle height at the waterline.
	await cam(Vector3(-48.5, Yard.GRASS_Y, 0.0), 100.0, -16.0)
	player.head.position = Vector3(0.0, 0.32, 0.0)
	await frames(4)
	await frame("A09_pond_waterline_ankle", [["water", 0.5, 0.55],
			["shore", 0.5, 0.80], ["far_bank", 0.5, 0.44]])
	player.head.position = Vector3(0.0, Player.EYE_HEIGHT, 0.0)
	await frames(4)

	# 10. the hill horizon over the empty south flatgrass. §7 says it stays empty,
	#     so this is the frame with the least in it in the whole game.
	await cam(Vector3(-6.0, Yard.GRASS_Y, 70.0), 175.0, 0.0)
	await frame("A10_hill_horizon_flatgrass", [["grass_near", 0.5, 0.9],
			["grass_far", 0.5, 0.56], ["hills", 0.5, 0.50], ["sky_low", 0.5, 0.44],
			["sky_hi", 0.5, 0.08]])
	_region_stats("A10 near grass", 0.30, 0.80, 0.70, 0.98)
	_region_stats("A10 hill ring", 0.30, 0.47, 0.70, 0.52)

	# 11. §7's clutter: the pallet yard east of the slab, eye height, close.
	await cam(Vector3(30.0, Yard.GRASS_Y, 16.5), -90.0, -4.0)
	await frame("A11_clutter_pallet_yard", [["pallet", 0.5, 0.66],
			["grass", 0.5, 0.92], ["crate", 0.42, 0.55]])

	# 12. grass at ankle height, nothing else in frame — the grass-tuft fix with
	#     nowhere to hide.
	await cam(Vector3(-16.0, Yard.GRASS_Y, 46.0), 200.0, -22.0)
	player.head.position = Vector3(0.0, 0.30, 0.0)
	await frames(4)
	await frame("A12_grass_ankle_height", [["a", 0.3, 0.5], ["b", 0.7, 0.7],
			["c", 0.5, 0.9]])
	_region_stats("A12 grass", 0.20, 0.30, 0.80, 0.95)
	player.head.position = Vector3(0.0, Player.EYE_HEIGHT, 0.0)
	await frames(4)

	# 13. THE ORIGIN CROSS AND THE PLAZA'S PAINTED MARKINGS, looked straight at.
	#     §6 calls the origin cross and the 1 m grid a scale reference and §7
	#     asks for painted lines and unit labels; this is the frame that says
	#     whether they exist.
	await cam(Vector3(0.0, Yard.PLAZA_Y, 5.0), 0.0, -42.0)
	await frame("A13_plaza_origin_cross", [["slab", 0.30, 0.60],
			["cross", 0.50, 0.55], ["slab2", 0.70, 0.80]])
	_region_stats("A13 plaza slab", 0.10, 0.55, 0.90, 0.95)


# =====================================================================
#  B. angles a builder would avoid
# =====================================================================
func _b_adversarial_angles() -> void:
	note("--- B. the angles nobody frames on purpose ---------------------------")
	var sun := world.get_node(SUN_PATH) as DirectionalLight3D
	var to_sun := sun.global_transform.basis.z
	if to_sun.y < 0.0:
		to_sun = -to_sun
	note("    sun: light travels %s ; direction TO the sun %s (elev %.1f deg)"
			% [-sun.global_transform.basis.z, to_sun,
			rad_to_deg(asin(clampf(to_sun.y, -1.0, 1.0)))])
	var yaw := rad_to_deg(atan2(-to_sun.x, -to_sun.z))
	var pitch := rad_to_deg(atan2(to_sun.y, Vector2(to_sun.x, to_sun.z).length()))

	# STRAIGHT INTO THE SUN. §4 allows glow only on the beam, zaps and flames;
	# hard rule 4 forbids #ffffff outright. The sky shader draws a disc.
	await cam(Vector3(0.0, Yard.PLAZA_Y, 0.0), yaw, pitch)
	await frame("B01_straight_into_the_sun", [["disc", 0.5, 0.5],
			["halo", 0.56, 0.5], ["sky_off_sun", 0.12, 0.5]])
	_bright_region("B01_straight_into_the_sun")

	# Just off the sun, the way you catch it while looking around.
	await cam(Vector3(0.0, Yard.PLAZA_Y, 0.0), yaw + 14.0, pitch - 10.0)
	await frame("B02_sun_glancing", [["sky", 0.5, 0.5]])
	_bright_region("B02_sun_glancing")

	# Into the sun with the ground in frame — the real "walking west at noon" view.
	await cam(Vector3(20.0, Yard.PLAZA_Y, 20.0), yaw, 8.0)
	await frame("B03_into_sun_with_ground", [["sky", 0.5, 0.2],
			["plaza", 0.5, 0.9]])
	_bright_region("B03_into_sun_with_ground")


# =====================================================================
#  C. props, materials, shadow contact
# =====================================================================
func _c_props_and_materials() -> void:
	note("--- C. props at rest, materials, shadow contact ----------------------")
	var ids := Props.list_props()
	note("    %d prop ids in the library" % ids.size())

	var drops := [
		["prop_crate_wood", Vector3(3.0, 4.0, 2.0)],
		["prop_crate_wood", Vector3(3.4, 6.2, 2.6)],
		["prop_crate_wood", Vector3(2.2, 8.0, 1.4)],
		["prop_barrel_plastic", Vector3(4.6, 4.5, 1.2)],
		["prop_barrel_plastic", Vector3(1.6, 7.0, 3.2)],
		["prop_plank_wood", Vector3(2.6, 3.0, 3.4)],
		["prop_plank_wood", Vector3(4.0, 5.4, 3.0)],
		["prop_girder_metal", Vector3(3.0, 9.5, 2.0)],
		["prop_sphere_metal", Vector3(4.8, 6.0, 2.4)],
		["prop_sphere_metal", Vector3(1.9, 9.0, 1.9)],
		["prop_ramp_concrete", Vector3(5.4, 3.2, 3.0)],
		["prop_barrel_metal", Vector3(1.2, 5.0, 2.2)],
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for d in drops:
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.8, 0.8),
				rng.randf_range(0.0, TAU), rng.randf_range(-0.8, 0.8)))
		var p: Vector3 = d[1]
		var body := Props.spawn(d[0], Transform3D(b, Vector3(p.x, Yard.PLAZA_Y + p.y, p.z)))
		if body != null:
			_pile.append(body)
		await frames(6)
	check("C pile spawned", _pile.size() == drops.size(), "%d bodies" % _pile.size())
	await wait(0.5)
	# PILE_REST WAS RAISED 20 -> 30 s AND IT DID NOT FIX THIS, WHICH IS THE
	# FINDING. Read the note this check prints before touching the number again.
	#
	# The edge-geometry wave gave this library's rolled sections and drums their
	# real fillets, stiffeners and rolled rims, and therefore their real mass:
	# of these twelve props `prop_barrel_metal` gained 20.8% (68.506 -> 82.776
	# kg), `prop_girder_metal` 8.6% and the two plastic drums 9.7% each. A
	# heavier heap does take longer to go quiet — `tests/scenarios/stacking.gd`
	# hit exactly that on its own twelve-prop heap, went 14 -> 20 s and now
	# measures 15.9 s and 0.00000 m of drift afterwards — so 30 s was the first
	# thing tried here. It made no difference at all, and the sampler below says
	# why in one line:
	#
	#   +10 s (40 s): prop_plank_wood |v| 0.405 |w| 2.951 at 2.4, 0.19, 3.4
	#   +10 s (50 s): prop_plank_wood |v| 0.406 |w| 2.971 at 2.3, 0.19, 3.3
	#   +10 s (60 s): prop_plank_wood |v| 0.402 |w| 2.945 at 2.4, 0.19, 3.2
	#
	# THAT IS NOT A HEAP DECAYING SLOWLY, IT IS A SOLVER LIMIT CYCLE. A free
	# body under `ANGULAR_DAMP` 0.5 halves its spin in 1.4 s; this one holds
	# 2.95 rad/s to three digits for thirty seconds, so something is feeding it
	# every frame. And `y = 0.19` is where it is coming from: the plaza's top is
	# `Yard.PLAZA_Y` = 0.200 and a 50 mm plank resting flat on it has its origin
	# at 0.225, so this plank's centre is **35 mm INSIDE THE SLAB** — its whole
	# bottom face and half its thickness are through a static collider.
	#
	# The mechanism is a step budget, not a mass. These props are dropped from
	# up to 9.5 m; free fall from there is 13.6 m/s, which is **0.227 m in one
	# physics step against a plank 0.050 m thick** — four and a half times its
	# own thickness. `tests/scenarios/grip_tunnel.gd` fences exactly this class
	# of failure for props the Grip Beam throws (worst step 0.2986 m against a
	# 0.300 budget) and nothing fences it for props that simply FALL. The wave
	# did not cause that; it re-rolled a chaotic drop (seed 4242) into it by
	# changing what the neighbours weigh, and left it visible instead of tuning
	# the seed or the heights until it went away. See NOTES.md, the
	# edge-geometry wave's handoff.
	# THE CLAIM IS "IT HAS STOPPED", AND IT IS NOW MEASURED AS DISPLACEMENT.
	#
	# This used `Scenario.settle()`, which asks whether every body is under
	# 0.05 m/s AND 0.05 rad/s for ten frames. For a heap that is the wrong
	# instrument, and the whole reason is the second term: A ROLLING BODY'S SPIN
	# IS ITS SPEED DIVIDED BY ITS RADIUS. One of this pile's 0.25 m steel spheres
	# creeping at a centimetre every five frames reports 0.20 rad/s — four times
	# the bar — and, never being parked, never gets the sleeping shortcut either.
	# A heap a player would call still can sit here failing for ever.
	#
	# `Scenario.at_rest()` asks the question a player asks: over a whole second,
	# has anything MOVED? Nothing may travel more than 20 mm or turn more than
	# 15 degrees, and nothing may have left the build area. It is not a softer
	# bar, it is a different one, and it is far stricter about the thing that was
	# actually wrong here: the plank buried in the slab held 2.95 rad/s =
	# 169 deg/s, eleven times this bar, while going nowhere at all. The
	# calibration below proves it bites, in-run, every run.
	var t0 := Time.get_ticks_msec()
	var rest_r := await at_rest(_pile, PILE_REST, 0.02, 15.0, 1.0, PILE_AREA)
	var rest: bool = bool(rest_r["ok"])
	var secs := float(Time.get_ticks_msec() - t0) / 1000.0
	# IF IT DID NOT STOP, SAY WHAT IS STILL GOING. A heap that is merely slow and
	# a heap with a prop being driven by the solver both report "not at rest",
	# and they are completely different faults: the first wants a longer window,
	# the second wants somebody to look at a prop.
	if not rest:
		for _s in 3:
			var t1 := Time.get_ticks_msec()
			var extra := await at_rest(_pile, 10.0, 0.02, 15.0, 1.0, PILE_AREA)
			secs += float(Time.get_ticks_msec() - t1) / 1000.0
			var worst := ""
			var worst_w := 0.0
			for b in _pile:
				if not is_instance_valid(b) or not (b is RigidBody3D):
					continue
				var rb := b as RigidBody3D
				if rb.sleeping:
					continue
				if rb.angular_velocity.length() > worst_w:
					worst_w = rb.angular_velocity.length()
					worst = "%s |v| %.3f |w| %.3f at %.1f,%.2f,%.1f" % [
							String(rb.get_meta("prop_id", "?")),
							rb.linear_velocity.length(), worst_w,
							rb.global_position.x, rb.global_position.y,
							rb.global_position.z]
			note("      +10 s (%.0f s total): %s   worst spinner: %s"
					% [secs, Scenario.rest_text(extra),
					worst if worst != "" else "nothing awake"])
			if bool(extra["ok"]):
				rest = true
				rest_r = extra
				break
	# WHO IS STILL AWAKE, named — a NOTE, not the claim. `at_rest()` above is the
	# claim; this is here because "which body" is the first thing anybody reading
	# a red asks, and a body being awake is a useful hint rather than a fault (a
	# creeping sphere is awake for ever and is not one).
	var awake: Array = []
	for b in _pile:
		if not is_instance_valid(b) or not (b is RigidBody3D):
			continue
		var rb := b as RigidBody3D
		if rb.sleeping:
			continue
		if rb.linear_velocity.length() > 0.05 or rb.angular_velocity.length() > 0.05:
			awake.append("%s |v| %.3f |w| %.3f at %.1f,%.1f"
					% [String(rb.get_meta("prop_id", "?")),
					rb.linear_velocity.length(), rb.angular_velocity.length(),
					rb.global_position.x, rb.global_position.z])
	note("    pile: %s" % Scenario.rest_text(rest_r))
	note("    pile: %d/%d bodies still awake%s"
			% [awake.size(), _pile.size(),
			("  -> " + ", ".join(awake)) if not awake.is_empty() else ""])
	check("C pile came to rest", rest, "%s, inside a %.0f s window"
			% [Scenario.rest_text(rest_r), PILE_REST])

	# CALIBRATION, IN-RUN. A "has it stopped" test that cannot tell a moving heap
	# from a still one is not a test, and this is the one place in the file where
	# that can be SHOWN rather than argued: shove one prop and re-ask.
	if rest:
		# A SHOVE A PERSON WOULD CALL A SHOVE. The first version pushed ONE
		# buried crate at 1.84 m/s; wedged in the middle of eleven other props it
		# travelled 0.0156 m in the second that followed and turned 1.98 deg, and
		# `at_rest()` said "still" — CORRECTLY, because 16 mm in a second is not
		# a heap in motion. So the whole heap is kicked instead, which is
		# unarguable. (An impulse, not a velocity: every body in a settled heap
		# is ASLEEP and writing `linear_velocity` on a sleeping body is ignored,
		# which is what made the first attempt read 0.0000 m.)
		var kicked := 0
		for b in _pile:
			if is_instance_valid(b) and b is RigidBody3D:
				var rb2 := b as RigidBody3D
				rb2.apply_central_impulse(Vector3(3.0, 1.2, 1.6) * rb2.mass)
				kicked += 1
		await frames(4)
		var moving := await at_rest(_pile, 1.6, 0.02, 15.0, 1.0, PILE_AREA)
		check("C CALIBRATION: the same check says NO to a heap that IS moving",
				not bool(moving["ok"]),
				"after kicking all %d props at 3.6 m/s: %s"
				% [kicked, Scenario.rest_text(moving)])
		var again := await at_rest(_pile, 25.0, 0.02, 15.0, 1.0, PILE_AREA)
		note("    ...and it comes back to rest: %s" % Scenario.rest_text(again))
		check("C ...and YES again once it has stopped", bool(again["ok"]),
				Scenario.rest_text(again))

	await cam(Vector3(3.0, Yard.PLAZA_Y, 12.0), -8.0, -10.0)
	await frame("C01_prop_pile_eye_height", [["crate", 0.5, 0.55],
			["plaza_lit", 0.14, 0.86], ["plaza_shadow", 0.5, 0.78]])

	# Ankle height on the pile: the frame where a missing contact shadow is
	# unmissable.
	await cam(Vector3(6.8, Yard.PLAZA_Y, 9.2), -22.0, -3.0)
	player.head.position = Vector3(0.0, 0.26, 0.0)
	await frames(4)
	await frame("C02_pile_ankle_contact", [["contact", 0.5, 0.62]])
	player.head.position = Vector3(0.0, Player.EYE_HEIGHT, 0.0)
	await frames(4)

	# The four materials side by side, at reading distance. §9: "you can guess
	# every prop's weight and sound by looking".
	for p in _pile:
		if is_instance_valid(p):
			p.queue_free()
	_pile.clear()
	await frames(4)
	var wood := await place("prop_crate_wood", -8.4, 7.0)
	var metal := await place("prop_girder_metal", -6.6, 6.6)
	var plas := await place("prop_barrel_plastic", -4.8, 7.0)
	var conc := await place("prop_ramp_concrete", -2.6, 6.8)
	await settle([wood, metal, plas, conc], 8.0)
	await cam(Vector3(-5.6, Yard.PLAZA_Y, 12.6), 4.0, -10.0)
	await frame("C03_materials_four_ways", [["wood", 0.25, 0.60],
			["metal", 0.42, 0.62], ["plastic", 0.60, 0.60],
			["concrete", 0.78, 0.63], ["plaza", 0.5, 0.94]])
	for b in [wood, metal, plas, conc]:
		if is_instance_valid(b):
			var m: Dictionary = b.get_meta("prop_meta", {})
			note("    %-24s mass %8.2f kg  material %s"
					% [b.name, b.mass, m.get("material", "?")])
	# THE FRAME THAT SETTLES "materials are honest": a wooden crate and a steel
	# girder at 1.7 m, filling the screen, where a plank line or a brushed
	# highlight would be four hundred pixels across if it existed.
	await cam(Vector3(-8.4, Yard.PLAZA_Y, 8.9), 8.0, -14.0)
	await frame("C04_wood_crate_at_arms_length", [["face_lit", 0.42, 0.55],
			["face_shade", 0.62, 0.55], ["edge", 0.52, 0.40]])
	_region_stats("C04 crate face", 0.34, 0.45, 0.58, 0.70)
	await cam(Vector3(-6.6, Yard.PLAZA_Y, 8.4), 6.0, -18.0)
	await frame("C05_metal_girder_at_arms_length", [["web", 0.5, 0.62],
			["plaza", 0.5, 0.92]])
	_region_stats("C05 girder", 0.36, 0.55, 0.64, 0.70)

	for b in [wood, metal, plas, conc]:
		if is_instance_valid(b):
			b.queue_free()
	await frames(4)


# =====================================================================
#  D. the Grip Beam's weight read — heavy and light, both views
# =====================================================================
func _d_grip_beam_weight() -> void:
	note("--- D. the Grip Beam carrying something heavy and something light ----")
	await pick_tool("Grip Beam")

	# HEAVY, third person, so the beam itself is in shot.
	var heavy := await place("prop_ramp_concrete", 0.0, 0.0)
	await _third_person()
	await _carry(heavy, 5.2)
	check("D heavy latched", beam.held_body() == heavy,
			"held=%s" % [beam.held_body()])
	player.look_at_point(heavy.global_position)
	await frames(4)
	await frame("D01_beam_heavy_third_person", [["beam_mid", 0.5, 0.55]])
	_bright_region("D01_beam_heavy_third_person")
	note("    heavy: %.1f kg, mass_load=%.3f" % [heavy.mass, GripBeam.mass_load(heavy.mass)])
	await _drop()
	await frames(4)
	if is_instance_valid(heavy):
		heavy.queue_free()
	await frames(4)

	# LIGHT, same view, same distance, same framing. The A/B.
	var light := await place("prop_plank_wood_short", 0.0, 0.0)
	await _carry(light, 5.2)
	check("D light latched", beam.held_body() == light,
			"held=%s" % [beam.held_body()])
	player.look_at_point(light.global_position)
	await frames(4)
	await frame("D02_beam_light_third_person", [["beam_mid", 0.5, 0.55]])
	_bright_region("D02_beam_light_third_person")
	note("    light: %.1f kg, mass_load=%.3f" % [light.mass, GripBeam.mass_load(light.mass)])
	await _drop()
	await frames(4)
	if is_instance_valid(light):
		light.queue_free()
	await frames(4)

	# HEAVY, first person: the beam as the player actually sees it, with the
	# viewmodel in shot.
	await _first_person()
	var heavy2 := await place("prop_ramp_concrete", 0.0, 0.0)
	await _carry(heavy2, 4.4)
	await frame("D03_beam_heavy_first_person", [["viewmodel", 0.72, 0.86],
			["beam", 0.5, 0.55]])
	await _drop()
	await frames(4)
	if is_instance_valid(heavy2):
		heavy2.queue_free()
	await frames(6)


# =====================================================================
#  E. every physics state visible: frozen sheen, ghost, rope, hinge, flame
# =====================================================================
func _e_physics_states() -> void:
	note("--- E. the physics states, in shot ----------------------------------")
	await pick_tool("Grip Beam")
	await _first_person()

	# --- frozen: grab a crate, lift it, right-click. Shimmer, then sheen. ---
	var crate := await place("prop_crate_wood", 0.0, 0.0)
	await _carry(crate, 4.0)
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await frames(3)
	check("E crate is frozen mid-air", crate.freeze and GripBeam.is_frozen(crate),
			"freeze=%s y=%.2f" % [crate.freeze, crate.global_position.y])
	await frame("E01_frozen_flash", [["face", 0.5, 0.5]])
	await wait(1.4)
	await frame("E02_frozen_steady_sheen", [["face", 0.5, 0.5]])
	# THE MEASUREMENT: the same crate, the same pixels, sheen on vs sheen off.
	# The prop is pinned to the identical transform across both frames, so the
	# only thing that can differ is the sheen itself.
	var xf := crate.global_transform
	var froz := await grab_frame()
	GripBeam.set_frozen(_tree, crate, false)
	crate.global_transform = xf
	crate.linear_velocity = Vector3.ZERO
	crate.angular_velocity = Vector3.ZERO
	crate.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	crate.freeze = true
	crate.set_meta("gripbeam_frozen", false)
	await frames(3)
	crate.global_transform = xf
	await frames(2)
	var thaw := await grab_frame()
	check("E the crate did not move between the two sheen frames",
			crate.global_transform.origin.distance_to(xf.origin) < 0.001,
			"%.6f m" % crate.global_transform.origin.distance_to(xf.origin))
	_diff_stats("E frozen sheen vs same prop unfrozen", thaw, froz)
	await frame("E02b_sheen_off_control", [["face", 0.5, 0.5]])

	# --- rope sag + hinge pin + thruster flame, all in one frame ---
	for p in Props.all_props():
		p.queue_free()
	for c in ToolConstraint.all(_tree):
		(c as ToolConstraint).break_now()
	await frames(6)

	var anchor := await place_frozen("prop_girder_metal",
			Vector3(-3.0, Yard.PLAZA_Y + 4.6, 0.0))
	var hung := await place("prop_crate_wood", -1.0, 0.0)
	var rope := RopeLink.tie(anchor, anchor.global_position, hung,
			hung.global_position + Vector3(0.0, 0.5, 0.0), 1.9, world)
	check("E rope tied", rope != null)
	await frames(6)

	# A hinge: a plank pinned to a frozen post, hanging off its pin.
	var post := await place_frozen("prop_girder_metal",
			Vector3(2.6, Yard.PLAZA_Y + 2.2, 0.0))
	var flap := Props.spawn("prop_plank_wood", Transform3D(Basis.IDENTITY,
			Vector3(3.4, Yard.PLAZA_Y + 2.2, 0.0)))
	await frames(4)
	var hinge := AxisLink.hinge(flap, post, post.global_position
			+ Vector3(0.35, 0.0, 0.0), Vector3.FORWARD, world)
	check("E hinge made", hinge != null)
	await frames(10)

	# A thruster on a frozen crate, lit. §3's flame is #ffb84a -> #f25c3d.
	var pad := await place_frozen("prop_crate_wood",
			Vector3(0.6, Yard.PLAZA_Y + 1.4, 0.0))
	var ent_ids := ToolEntity.list_ids()
	note("    entity ids: %s" % ", ".join(ent_ids))
	var thr: RigidBody3D = null
	var link: ThrusterLink = null
	if ToolEntity.has("tool_thruster"):
		var tm := ToolEntity.meta("tool_thruster")
		var hx := 0.2
		if tm.has("size"):
			var sz: Array = tm["size"]
			hx = float(sz[0]) * 0.5
		note("    tool_thruster meta: %s" % [tm])
		# Local +X is the mount normal (every entity in this game shares that
		# rule); mounted on the crate's underside so the exhaust leaves downward.
		var n := Vector3.DOWN
		var up := Vector3.FORWARD
		var z := n.cross(up).normalized()
		var yv := z.cross(n).normalized()
		var bx := Basis(n, yv, z)
		var at := pad.global_position + n * (0.5 + hx + 0.02)
		thr = ToolEntity.spawn("tool_thruster", Transform3D(bx, at), world)
		if thr != null:
			link = ThrusterLink.mount(thr, pad, world, 1, 2200.0)
	check("E thruster mounted", link != null)
	await frames(8)
	await key(KEY_1, true)
	await wait(0.9)

	await cam(Vector3(0.0, Yard.PLAZA_Y, 9.0), 0.0, 2.0)
	await frame("E03_rope_hinge_flame", [["rope_mid", 0.36, 0.42],
			["pin", 0.63, 0.55], ["flame", 0.52, 0.72], ["plaza", 0.5, 0.95]])
	if link != null:
		note("    thruster: firing=%s throttle=%.2f particles=%d exhaust=%s"
				% [link.firing(), link.throttle(), link.flame_particles(),
				link.exhaust_direction()])
	if rope != null:
		note("    rope: span=%.3f m length=%.3f m taut=%s"
				% [rope.span(), rope.length, rope.is_taut()])
	if hinge != null:
		note("    hinge: pin visible=%s at %s axis %s"
				% [hinge.pin_visible(), hinge.pin_position(), hinge.world_axis()])

	# closer, at the flame, so §3's flame colour can be read off pixels
	await cam(Vector3(2.6, Yard.PLAZA_Y + 0.6, 3.4), -34.0, -4.0)
	await frame("E04_flame_close", [["flame_core", 0.5, 0.5]])
	_bright_region("E04_flame_close")
	await key(KEY_1, false)
	await frames(4)

	# --- THE GHOST PREVIEW AND THE TOOL ZAP, which §9 names in the same breath
	#     as the sheen and the flame. Driven with the real Thruster tool: aim at
	#     a crate's face, photograph the ghost, click, photograph the zap.
	for p2 in Props.all_props():
		p2.queue_free()
	for c2 in ToolConstraint.all(_tree):
		(c2 as ToolConstraint).break_now()
	await frames(6)
	var target := await place("prop_crate_wood", 0.0, 0.0)
	var picked := await pick_tool("Thruster")
	check("E cycled to the Thruster tool", picked, mount.active_name())
	var hit := await aim_face(target, Vector3.BACK, Yard.PLAZA_Y + 0.75)
	check("E the crosshair is on the crate's face", not hit.is_empty())
	await frames(3)
	check("E the ghost is up", mount.ghost_visible(),
			"ghost_visible=%s" % mount.ghost_visible())
	await frame("E05_ghost_preview", [["ghost", 0.5, 0.5], ["crate", 0.42, 0.62]])
	_bright_region("E05_ghost_preview")
	# ...and the zap, on the frame the tool fires.
	var before_zap := await grab_frame()
	await click(MOUSE_BUTTON_LEFT)
	await frames(1)
	await frame("E06_tool_zap", [["zap", 0.5, 0.5]])
	var after_zap := await grab_frame()
	_diff_stats("E the zap's own pixels", before_zap, after_zap)
	_bright_region("E06_tool_zap")
	note("    live zaps in the world: %d" % zaps().size())
	await pick_tool("Grip Beam")
	await frames(2)


# =====================================================================
#  F. a ragdoll heap
# =====================================================================
func _f_ragdolls() -> void:
	note("--- F. a ragdoll heap ------------------------------------------------")
	for p in Props.all_props():
		p.queue_free()
	for c in ToolConstraint.all(_tree):
		(c as ToolConstraint).break_now()
	await frames(6)

	var rags: Array = []
	var outfits := ["", "", ""]
	var spots := [Vector3(-1.0, 3.2, 0.0), Vector3(0.4, 4.4, 0.6),
			Vector3(0.9, 5.8, -0.7)]
	for i in 3:
		var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(40.0 * float(i)))
				* Basis(Vector3.RIGHT, deg_to_rad(70.0)),
				Vector3(spots[i].x, Yard.PLAZA_Y + spots[i].y, spots[i].z))
		var r := Ragdoll.spawn(xf, outfits[i])
		if r != null:
			rags.append(r)
		await wait(0.35)
	check("F three ragdolls spawned", rags.size() == 3, "%d" % rags.size())
	await wait(4.0)
	await cam(Vector3(0.0, Yard.PLAZA_Y, 5.4), 0.0, -14.0)
	await frame("F01_ragdoll_heap", [["cloth", 0.5, 0.62], ["plaza", 0.5, 0.95],
			["shadow", 0.40, 0.80]])
	for r in rags:
		if is_instance_valid(r):
			r.queue_free()
	await frames(6)


# =====================================================================
#  G. a contraption, mid-drive
# =====================================================================
func _g_cart() -> void:
	note("--- G. a four-wheel cart, built with the game's own tools ------------")
	await clear_props()
	rail_l = await _exact("prop_girder_metal_short", Vector3(0.0, RAIL_Y, -RAIL_Z))
	rail_r = await _exact("prop_girder_metal_short", Vector3(0.0, RAIL_Y, RAIL_Z))
	deck = await _exact("prop_chassis_plate_metal", Vector3(0.0, DECK_Y, 0.0))
	await frames(4)

	var ok := await pick_tool("Weld")
	check("G weld tool", ok, mount.active_name())
	await _weld2(deck, rail_l)
	await _weld2(deck, rail_r)
	check("G chassis is two welds", constraints_of("weld") == 2,
			"%d" % constraints_of("weld"))

	ok = await pick_tool("Wheel")
	check("G wheel tool", ok, mount.active_name())
	var t := mount.active() as WheelTool
	if t == null:
		check("G wheel tool is live", false, "active=%s" % mount.active_name())
		return
	await _bolt(rail_l, Vector3.FORWARD, WHEEL_X, "FL")
	await _bolt(rail_l, Vector3.FORWARD, -WHEEL_X, "RL")
	await scroll(true, 2)
	await frames(2)
	note("    wheel tool slot now %d" % t.slot)
	await _bolt(rail_r, Vector3.BACK, -WHEEL_X, "FR")
	await _bolt(rail_r, Vector3.BACK, WHEEL_X, "RR")
	cart_wheels = links_of(WheelLink.KIND)
	check("G four wheels", cart_wheels.size() == 4, "%d" % cart_wheels.size())

	await pick_tool("Grip Beam")
	await aim_from_ring(deck, 4.0)
	await tap(KEY_R)
	await frames(4)
	await settle([deck], 4.0)
	check("G cart released", not deck.freeze, "freeze=%s" % deck.freeze)

	# a couple of crates on the deck so the frame reads as a machine at work
	var c1 := Props.spawn("prop_crate_wood_small", Transform3D(Basis.IDENTITY,
			Vector3(-0.35, DECK_Y + 0.30, 0.0)))
	await frames(20)

	# drive it and shoot MID-DRIVE, from the side, at eye height
	await cam(Vector3(-4.0, Yard.PLAZA_Y, 6.0), 0.0, -6.0)
	await key(KEY_1, true)
	await key(KEY_3, true)
	await wait(0.9)
	# Aim at the machine where it actually IS, on the frame it is photographed.
	player.look_at_point(deck.global_position)
	await frames(2)
	await frame("G01_cart_mid_drive", [["deck", 0.5, 0.55], ["wheel", 0.44, 0.65],
			["plaza", 0.5, 0.92]])
	var v := deck.linear_velocity.length()
	note("    cart speed at capture: %.2f m/s, pos %s" % [v, deck.global_position])
	check("G cart is actually moving in the frame", v > 0.8, "%.2f m/s" % v)
	await wait(0.6)
	await key(KEY_1, false)
	await key(KEY_3, false)
	if is_instance_valid(c1):
		c1.queue_free()
	await frames(6)


# =====================================================================
#  H. the spawn menu and the HUD
# =====================================================================
func _h_spawn_menu() -> void:
	note("--- H. §8's spawn menu and HUD ---------------------------------------")
	await cam(Vector3(0.0, Yard.PLAZA_Y, 10.0), 0.0, -4.0)
	await key(KEY_Q, true)
	# Past `SpawnMenu.STICKY_HOLD`, so letting go closes the panel rather than
	# latching it open. The threshold went 0.28 -> 0.70 s when the gesture was
	# fixed; 0.6 s is a TAP now and would have left the menu up over H03.
	await wait(SpawnMenu.STICKY_HOLD + 0.3)
	await frame("H01_spawn_menu", [["panel", 0.5, 0.5], ["tab_col", 0.16, 0.3],
			["tile", 0.42, 0.42], ["tool_col", 0.86, 0.35],
			["accent", 0.86, 0.30]])
	# hover a tile so the hover state is in the record too
	var sm := world.get_node_or_null("SpawnMenu")
	if sm != null and sm.has_method("tile_rect"):
		var r: Rect2 = sm.tile_rect("prop_crate_wood")
		note("    tile_rect(prop_crate_wood) = %s" % r)
		var e := InputEventMouseMotion.new()
		e.position = r.get_center()
		e.global_position = r.get_center()
		Input.parse_input_event(e)
		await frames(3)
		await frame("H02_spawn_menu_hover", [["tile", 0.42, 0.42]])
	await key(KEY_Q, false)
	await frames(6)

	# The HUD alone, over an ordinary view, with a prop under the crosshair.
	var crate := await place("prop_crate_wood", 0.0, 4.0)
	await cam(Vector3(0.0, Yard.PLAZA_Y, 7.0), 0.0, -6.0)
	await frame("H03_hud_in_play", [["crosshair", 0.5, 0.5],
			["tool_name_br", 0.90, 0.94], ["hints_bl", 0.10, 0.94],
			["toast_tr", 0.90, 0.06]])
	if is_instance_valid(crate):
		crate.queue_free()
	await frames(4)


# =====================================================================
#  I. the screenshot room
# =====================================================================
func _i_screenshot_room() -> void:
	note("--- I. the screenshot room -------------------------------------------")
	var sr := Vector3(Yard.SR_CX, Yard.PLAZA_Y, Yard.SR_CZ)
	var subject := Props.spawn("prop_crate_wood",
			Transform3D(Basis.from_euler(Vector3(0.0, 0.6, 0.0)),
					sr + Vector3(0.0, 0.5, -0.5)))
	await wait(0.4)
	await settle([subject], 4.0)
	await cam(sr + Vector3(0.0, 0.0, 3.6), 0.0, -4.0)
	await frame("I01_screenshot_room", [["wall", 0.12, 0.5], ["crate", 0.5, 0.62],
			["floor", 0.5, 0.9], ["lamp", 0.5, 0.02]])
	if is_instance_valid(subject):
		subject.queue_free()
	await frames(4)


# =====================================================================
#  J. §9's frame budget, under real load
# =====================================================================
func _j_perf() -> void:
	note("--- J. frame time at 150 props + a driving contraption ----------------")
	var vs := DisplayServer.window_get_vsync_mode()
	var mf := Engine.max_fps
	note("    vsync mode at boot=%d, max_fps=%d" % [vs, mf])

	# baseline, as shipped (vsync on) and uncapped
	var idle_on := await perf_probe(2.0, "idle, vsync as shipped")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await frames(20)
	var idle_off := await perf_probe(2.0, "idle, vsync OFF")

	# 150 props raining onto the plaza + the cart driving
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var ids := ["prop_crate_wood", "prop_barrel_plastic", "prop_plank_wood",
			"prop_girder_metal", "prop_sphere_metal", "prop_crate_wood_small",
			"prop_barrel_metal", "prop_tote_plastic"]
	var made: Array = []
	for i in 150:
		var id: String = ids[i % ids.size()]
		var p := Vector3(rng.randf_range(-11.0, 11.0),
				Yard.PLAZA_Y + 3.0 + float(i) * 0.09,
				rng.randf_range(-11.0, 11.0))
		var b := Props.spawn(id, Transform3D(Basis.from_euler(Vector3(
				rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU),
				rng.randf_range(0.0, TAU))), p))
		if b != null:
			made.append(b)
		if i % 12 == 0:
			await frames(1)
	note("    spawned %d props" % made.size())
	await cam(Vector3(0.0, Yard.PLAZA_Y + 6.0, 20.0), 0.0, -14.0)
	if is_instance_valid(deck):
		await key(KEY_1, true)
		await key(KEY_3, true)
	await frames(10)
	var loaded := await perf_probe(4.0, "150 props falling + cart driving, vsync OFF")
	await frame("J01_150_props_and_cart", [["heap", 0.5, 0.62]])
	await wait(3.0)
	var settled := await perf_probe(3.0, "150 props settling + cart driving")
	if is_instance_valid(deck):
		await key(KEY_1, false)
		await key(KEY_3, false)
	note("    §7's budget: 60 fps at 1600x900 with 150+ ACTIVE props.")
	if not idle_off.is_empty() and not loaded.is_empty():
		check("J p95 frame time under 16.67 ms at load (uncapped)",
				float(loaded.get("p95_ms", 99.0)) <= 16.67,
				"p95 %.2f ms, idle %.2f ms" % [float(loaded.get("p95_ms", -1.0)),
				float(idle_off.get("p95_ms", -1.0))])
	if not settled.is_empty():
		note("    settled probe: p95 %.2f ms" % float(settled.get("p95_ms", -1.0)))
	if not idle_on.is_empty():
		note("    (shipped-vsync idle p50 %.2f ms is a VSYNC number, not a cost)"
				% float(idle_on.get("p50_ms", -1.0)))
	DisplayServer.window_set_vsync_mode(vs)
	Engine.max_fps = mf


# =====================================================================
#  helpers — camera, capture, measurement
# =====================================================================
func cam(pos: Vector3, yaw_deg: float, pitch_deg: float) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = pos
	player.set_look(deg_to_rad(yaw_deg), deg_to_rad(pitch_deg))
	await frames(8)
	player.velocity = Vector3.ZERO
	player.set_look(deg_to_rad(yaw_deg), deg_to_rad(pitch_deg))
	await frames(6)


func frame(label: String, samples: Array = []) -> void:
	await shot(label)
	await _tree.process_frame
	await RenderingServer.frame_post_draw
	var img := _tree.root.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	_last = img
	_measure(label, img)
	for s in samples:
		var x := int(clampf(float(s[1]), 0.0, 0.9999) * float(img.get_width()))
		var y := int(clampf(float(s[2]), 0.0, 0.9999) * float(img.get_height()))
		var c := img.get_pixel(x, y)
		note("    %s | %-16s (%4d,%4d) = #%s  rgb(%3d,%3d,%3d)" % [label, s[0], x, y,
				c.to_html(false), _q(c.r), _q(c.g), _q(c.b)])


func _q(v: float) -> int:
	return int(round(clampf(v, 0.0, 1.0) * 255.0))


func _measure(label: String, img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var data := img.get_data()
	var stride := 4
	var step := 2
	var n := 0
	var pure_black := 0
	var pure_white := 0
	var below_floor := 0
	var above_ceiling := 0
	var min_lum := 1e9
	var max_lum := -1.0
	var min_px := Vector3i.ZERO
	var max_px := Vector3i.ZERO
	var min_at := Vector2i.ZERO
	var max_at := Vector2i.ZERO
	var sr := 0.0
	var sg := 0.0
	var sb := 0.0
	for y in range(0, h, step):
		var row := y * w * stride
		for x in range(0, w, step):
			var i := row + x * stride
			var r: int = data[i]
			var g: int = data[i + 1]
			var b: int = data[i + 2]
			n += 1
			sr += r
			sg += g
			sb += b
			if r == 0 and g == 0 and b == 0:
				pure_black += 1
			if r == 255 and g == 255 and b == 255:
				pure_white += 1
			if r < 31 and g < 33 and b < 38:
				below_floor += 1
			if r > 242 and g > 243 and b > 240:
				above_ceiling += 1
			var lum := 0.2126 * r + 0.7152 * g + 0.0722 * b
			if lum < min_lum:
				min_lum = lum
				min_px = Vector3i(r, g, b)
				min_at = Vector2i(x, y)
			if lum > max_lum:
				max_lum = lum
				max_px = Vector3i(r, g, b)
				max_at = Vector2i(x, y)
	var pct := 100.0 / float(maxi(n, 1))
	_tot_white += pure_white
	_tot_black += pure_black
	_tot_frames += 1
	note("[PIX] %s  n=%d  mean=rgb(%d,%d,%d)" % [label, n,
			int(sr / n), int(sg / n), int(sb / n)])
	note("      darkest rgb(%d,%d,%d) @%s   brightest rgb(%d,%d,%d) @%s"
			% [min_px.x, min_px.y, min_px.z, min_at,
			   max_px.x, max_px.y, max_px.z, max_at])
	note("      pure#000000=%d (%.4f%%)  pure#ffffff=%d (%.4f%%)  below#1f2126=%d (%.3f%%)  above#f2f3f0=%d (%.3f%%)"
			% [pure_black, pure_black * pct, pure_white, pure_white * pct,
			   below_floor, below_floor * pct, above_ceiling, above_ceiling * pct])
	_dominant(label, data, w, h, stride)


func _dominant(label: String, data: PackedByteArray, w: int, h: int,
		stride: int) -> void:
	var buckets: Dictionary = {}
	var total := 0
	for y in range(0, h, 6):
		var row := y * w * stride
		for x in range(0, w, 6):
			var i := row + x * stride
			var r: int = data[i]
			var g: int = data[i + 1]
			var b: int = data[i + 2]
			var key := ((r >> 3) << 10) | ((g >> 3) << 5) | (b >> 3)
			total += 1
			if buckets.has(key):
				var e: Array = buckets[key]
				e[0] += 1
				e[1] += r
				e[2] += g
				e[3] += b
			else:
				buckets[key] = [1, r, g, b]
	var keys: Array = buckets.keys()
	keys.sort_custom(func(a, b): return buckets[a][0] > buckets[b][0])
	var out := PackedStringArray()
	for k in keys.slice(0, 6):
		var e: Array = buckets[k]
		var c := Color8(int(e[1] / e[0]), int(e[2] / e[0]), int(e[3] / e[0]))
		out.append("#%s:%.1f%%" % [c.to_html(false), 100.0 * float(e[0]) / float(total)])
	note("      top colours  %s   (distinct 5-bit buckets: %d of %d samples)"
			% [" ".join(out), keys.size(), total])


## Luminance mean/spread and colour variety inside a rectangle of the LAST
## captured frame. §2.8 is a claim about variety: the natural world varies, dev
## surfaces do not. This is the number that settles it.
func _region_stats(label: String, u0: float, v0: float, u1: float, v1: float) -> void:
	if _last == null:
		return
	var img := _last
	var w := img.get_width()
	var h := img.get_height()
	var x0 := int(u0 * w)
	var x1 := int(u1 * w)
	var y0 := int(v0 * h)
	var y1 := int(v1 * h)
	var buckets: Dictionary = {}
	var lums: Array[float] = []
	var s := 0.0
	for y in range(y0, y1, 2):
		for x in range(x0, x1, 2):
			var c := img.get_pixel(x, y)
			var r := _q(c.r)
			var g := _q(c.g)
			var b := _q(c.b)
			var lum := 0.2126 * r + 0.7152 * g + 0.0722 * b
			lums.append(lum)
			s += lum
			buckets[((r >> 3) << 10) | ((g >> 3) << 5) | (b >> 3)] = true
	if lums.is_empty():
		return
	var mean := s / float(lums.size())
	var var_s := 0.0
	for l in lums:
		var_s += (l - mean) * (l - mean)
	var sd := sqrt(var_s / float(lums.size()))
	note("[REGION] %-18s n=%d  mean lum %.1f  sd %.2f  distinct 5-bit colours %d"
			% [label, lums.size(), mean, sd, buckets.size()])


## Walk one horizontal row of the last frame and print where the value drops —
## i.e. where the gridlines are. Even spacing is hard rule 3 rendered.
func _row_probe(label: String, v: float) -> void:
	if _last == null:
		return
	var img := _last
	var w := img.get_width()
	var y := int(clampf(v, 0.0, 0.999) * float(img.get_height()))
	var lums: Array[float] = []
	for x in w:
		var c := img.get_pixel(x, y)
		lums.append(0.2126 * _q(c.r) + 0.7152 * _q(c.g) + 0.0722 * _q(c.b))
	var mean := 0.0
	for l in lums:
		mean += l
	mean /= float(w)
	var dips := PackedInt32Array()
	var x2 := 1
	while x2 < w - 1:
		if lums[x2] < mean - 6.0 and lums[x2] <= lums[x2 - 1] and lums[x2] < lums[x2 + 1]:
			dips.append(x2)
			x2 += 3
		x2 += 1
	var gaps := PackedStringArray()
	for i in range(1, dips.size()):
		gaps.append(str(dips[i] - dips[i - 1]))
	note("[ROW] %s at v=%.2f: mean lum %.1f, %d dips at %s"
			% [label, v, mean, dips.size(), str(dips).substr(0, 220)])
	note("      gaps: %s" % " ".join(gaps).substr(0, 260))


## Where the brightest pixels are and how many there are — the hard-rule-4 hunt.
func _bright_region(label: String) -> void:
	if _last == null:
		return
	var img := _last
	var w := img.get_width()
	var h := img.get_height()
	var d := img.get_data()
	var n_white := 0
	var n_over := 0
	var lo := Vector2i(w, h)
	var hi := Vector2i(-1, -1)
	var sx := 0
	var sy := 0
	for y in h:
		var row := y * w * 4
		for x in w:
			var i := row + x * 4
			var r: int = d[i]
			var g: int = d[i + 1]
			var b: int = d[i + 2]
			if r > 242 and g > 243 and b > 240:
				n_over += 1
				lo.x = mini(lo.x, x)
				lo.y = mini(lo.y, y)
				hi.x = maxi(hi.x, x)
				hi.y = maxi(hi.y, y)
				sx += x
				sy += y
				if r == 255 and g == 255 and b == 255:
					n_white += 1
	if n_over == 0:
		note("[BRIGHT] %s: nothing above #f2f3f0 anywhere in the frame" % label)
		return
	note("[BRIGHT] %s: %d px above #f2f3f0, %d of them PURE #ffffff; bbox %s..%s (%d x %d px), centroid (%d,%d)"
			% [label, n_over, n_white, lo, hi, hi.x - lo.x + 1, hi.y - lo.y + 1,
			sx / n_over, sy / n_over])


## Pixels that CHANGED between two frames of the same view. Used for the frozen
## sheen, which is additive over the prop's own colour.
func _diff_stats(label: String, before: Image, after: Image) -> void:
	before.convert(Image.FORMAT_RGBA8)
	after.convert(Image.FORMAT_RGBA8)
	var da := before.get_data()
	var db := after.get_data()
	var w := after.get_width()
	var h := after.get_height()
	var n := 0
	var sr := 0.0
	var sg := 0.0
	var sb := 0.0
	var worst := 0
	for y in range(0, h, 2):
		var row := y * w * 4
		for x in range(0, w, 2):
			var i := row + x * 4
			var dr: int = int(db[i]) - int(da[i])
			var dg: int = int(db[i + 1]) - int(da[i + 1])
			var dbl: int = int(db[i + 2]) - int(da[i + 2])
			var m: int = maxi(maxi(absi(dr), absi(dg)), absi(dbl))
			if m > 6:
				n += 1
				sr += dr
				sg += dg
				sb += dbl
				worst = maxi(worst, m)
	if n == 0:
		note("[DIFF] %s: NOTHING CHANGED (0 px moved more than 6/255)" % label)
		return
	note("[DIFF] %s: %d px changed (of %d sampled), mean delta rgb(%+.1f,%+.1f,%+.1f), worst channel %d"
			% [label, n, (w / 2) * (h / 2), sr / n, sg / n, sb / n, worst])


# =====================================================================
#  code-side audits
# =====================================================================
func _audit_lights() -> void:
	var lights: Array = []
	_collect(world, lights)
	var lines := PackedStringArray()
	for l in lights:
		var kind := "dir" if l is DirectionalLight3D else ("omni" if l is OmniLight3D else "spot")
		lines.append("%s(%s,E=%.2f,shadow=%s,cull=%d)"
				% [l.name, kind, l.light_energy, l.shadow_enabled, l.light_cull_mask])
	note("[LIGHTS] %d realtime: %s" % [lights.size(), ", ".join(lines)])
	check("light budget <= 8 (§4)", lights.size() <= 8, "%d lights" % lights.size())
	var suns := 0
	for l in lights:
		if l is DirectionalLight3D:
			suns += 1
	check("exactly one sun (§4)", suns == 1, "%d directional" % suns)


func _collect(n: Node, out: Array) -> void:
	if n is Light3D:
		out.append(n)
	for c in n.get_children():
		_collect(c, out)


## EVERY EMISSIVE SURFACE IN THE WORLD. §4 says glow is tuned so ONLY the beam,
## tool zaps and thruster flames bloom; anything else emissive over the HDR
## threshold is a new hard-rule-4 source.
func _audit_emissive() -> void:
	var meshes: Array = []
	_collect_meshes(world, meshes)
	var rows := PackedStringArray()
	var shaders := PackedStringArray()
	for m in meshes:
		var mi := m as MeshInstance3D
		var mats: Array = []
		if mi.material_override != null:
			mats.append(mi.material_override)
		for i in mi.get_surface_override_material_count():
			var so := mi.get_surface_override_material(i)
			if so != null:
				mats.append(so)
		if mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				var sm := mi.mesh.surface_get_material(i)
				if sm != null:
					mats.append(sm)
		for mm in mats:
			var sm3 := mm as StandardMaterial3D
			if sm3 != null and sm3.emission_enabled and sm3.emission_energy_multiplier > 0.0:
				rows.append("%s[%s E=%.2f #%s]" % [mi.name, sm3.resource_path.get_file(),
						sm3.emission_energy_multiplier, sm3.emission.to_html(false)])
			var shm := mm as ShaderMaterial
			if shm != null:
				shaders.append("%s[%s]" % [mi.name, shm.resource_path.get_file()])
	note("[EMISSIVE] %d emissive StandardMaterial3D surfaces: %s"
			% [rows.size(), ", ".join(rows).substr(0, 1200)])
	note("[SHADERMAT] %d shader-material surfaces in the world: %s"
			% [shaders.size(), ", ".join(shaders).substr(0, 600)])


func _collect_meshes(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_collect_meshes(c, out)


func _audit_env() -> void:
	var we := world.get_node_or_null("Atmosphere/WorldEnvironment") as WorldEnvironment
	if we == null or we.environment == null:
		note("[ENV] no WorldEnvironment found")
		return
	var e := we.environment
	note("[ENV] glow=%s intensity=%.2f strength=%.2f bloom=%.2f threshold=%.2f scale=%.2f cap=%.1f"
			% [e.glow_enabled, e.glow_intensity, e.glow_strength, e.glow_bloom,
			e.glow_hdr_threshold, e.glow_hdr_scale, e.glow_hdr_luminance_cap])
	note("[ENV] tonemap=%d exposure=%.2f white=%.2f ssao=%s (%.2f/%.2f)"
			% [int(e.tonemap_mode), e.tonemap_exposure, e.tonemap_white,
			e.ssao_enabled, e.ssao_radius, e.ssao_intensity])
	note("[ENV] fog=%s mode=%d colour #%s begin=%.0f end=%.0f sky_affect=%.2f"
			% [e.fog_enabled, int(e.fog_mode), e.fog_light_color.to_html(false),
			e.fog_depth_begin, e.fog_depth_end, e.fog_sky_affect])
	var sun := world.get_node_or_null(SUN_PATH) as DirectionalLight3D
	if sun != null:
		note("[SUN] energy=%.2f colour #%s angular=%.2f bias=%.2f normal_bias=%.2f blur=%.2f max_dist=%.0f"
				% [sun.light_energy, sun.light_color.to_html(false),
				sun.light_angular_distance, sun.shadow_bias,
				sun.shadow_normal_bias, sun.shadow_blur,
				sun.directional_shadow_max_distance])
	# the sky's own sun disc, which is a §4 glow source nobody counts as a light
	var sky := e.sky
	if sky != null and sky.sky_material is ShaderMaterial:
		var sm := sky.sky_material as ShaderMaterial
		for p in ["sun_disc_cos", "sun_halo_cos", "sun_disc_energy",
				"exposure_compensation", "cloud_cover"]:
			note("[SKY] %s = %s" % [p, sm.get_shader_parameter(p)])


func _audit_shadow_casters() -> void:
	var meshes: Array = []
	_collect_meshes(world, meshes)
	var off := PackedStringArray()
	for m in meshes:
		if (m as MeshInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			off.append(m.name)
	note("[SHADOW] %d meshes, %d with cast_shadow=OFF: %s"
			% [meshes.size(), off.size(), ", ".join(off.slice(0, 30))])


# =====================================================================
#  small helpers
# =====================================================================
func _carry(body: Node3D, dist: float) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = body.global_position + Vector3(0.0, 0.0, dist) \
			- Vector3(0.0, body.global_position.y - Yard.PLAZA_Y - 0.05, 0.0)
	await frames(2)
	player.look_at_point(body.global_position)
	await frames(3)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	await look(Vector2(0.0, -150.0), 10)
	await wait(1.4)


func _drop() -> void:
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(3)


func _first_person() -> void:
	if player.view_blend() > 0.01:
		await tap(KEY_V)
		await wait(0.8)


func _third_person() -> void:
	if player.view_blend() < 0.99:
		await tap(KEY_V)
		await wait(0.8)


func _exact(id: String, at: Vector3) -> RigidBody3D:
	var b := Props.spawn(id, Transform3D(Basis.IDENTITY, at))
	b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	b.freeze = true
	b.set_meta("gripbeam_frozen", true)
	await frames(2)
	b.global_transform = Transform3D(Basis.IDENTITY, at)
	await frames(2)
	return b


func _weld2(a: RigidBody3D, b: RigidBody3D) -> bool:
	var before := constraints_of("weld")
	if not await click_prop(a, 4.2):
		return false
	if not await click_prop(b, 4.2):
		return false
	await frames(4)
	return constraints_of("weld") == before + 1


func _bolt(rail: RigidBody3D, face: Vector3, along: float, tag: String) -> bool:
	var before := links_of(WheelLink.KIND).size()
	var hit := await aim_face(rail, face, RAIL_Y, along)
	if hit.is_empty():
		note("    %s: aim failed" % tag)
		return false
	await click(MOUSE_BUTTON_LEFT)
	await frames(6)
	return links_of(WheelLink.KIND).size() == before + 1


func perf_probe(secs: float, label: String) -> Dictionary:
	var samples: Array[float] = []
	var t := 0.0
	var awake_peak := 0
	while t < secs:
		var t0 := Time.get_ticks_usec()
		await _tree.process_frame
		var dt := float(Time.get_ticks_usec() - t0) / 1000.0
		samples.append(dt)
		t += dt / 1000.0
		awake_peak = maxi(awake_peak, awake_props())
	samples.sort()
	if samples.is_empty():
		return {}
	var total := 0.0
	for v in samples:
		total += v
	var d := {
		"label": label,
		"samples": samples.size(),
		"avg_ms": total / samples.size(),
		"p50_ms": samples[samples.size() / 2],
		"p95_ms": samples[mini(samples.size() - 1, int(samples.size() * 0.95))],
		"max_ms": samples[samples.size() - 1],
		"draw_calls": RenderingServer.get_rendering_info(
				RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"video_mem_mb": RenderingServer.get_rendering_info(
				RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0,
		"props": _tree.get_nodes_in_group("prop").size(),
		"awake": awake_peak,
	}
	note("    PERF [%s]  avg %.2f  p50 %.2f  p95 %.2f  max %.2f ms  (%.1f fps)  %d draws  %.0f MB  %d props (%d awake peak)"
			% [label, d["avg_ms"], d["p50_ms"], d["p95_ms"], d["max_ms"],
			1000.0 / float(d["avg_ms"]), d["draw_calls"], d["video_mem_mb"],
			d["props"], d["awake"]])
	return d


func awake_props() -> int:
	var n := 0
	for p in _tree.get_nodes_in_group("prop"):
		var rb := p as RigidBody3D
		if rb != null and is_instance_valid(rb) and not rb.freeze and not rb.sleeping:
			n += 1
	return n
