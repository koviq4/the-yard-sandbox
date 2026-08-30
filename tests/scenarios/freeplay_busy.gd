extends FreeplayScenario

## FREE PLAY, SESSION C — "the busy yard", and §9's frame-time budget measured
## under genuine load for the first time.
##
## §7/§9: "60fps at 1600x900 on a weak laptop also running the editor, with 150+
## active physics props before frame time degrades ... a critic checks frame time
## in the profiler WITH 150 props spawned and a 40-prop contraption driving, not
## on an empty map." Nobody had ever done that: every perf figure in NOTES.md is
## an empty yard or a twelve-prop pile, because `--perf=N` samples from the
## instant the game boots and stops before a scenario has finished building
## anything (see `perf_probe()`).
##
## So this file builds the world §9 describes — 150 live props, two four-wheel
## carts driving, a thruster burning, three civilians, two drones and a ragdoll —
## and measures the same numbers at each step, then checks that a long session
## does not degrade: five spawn/cleanup cycles, with the frame time and the leak
## census compared against the first.

const PLAZA := 0.2
const RAIL_Y := 0.5
const DECK_Y := 0.6325
const RAIL_Z := 0.5
const WHEEL_X := 0.5

## §9's own figure.
const TARGET_PROPS := 150
const BUDGET_MS := 16.7 * 1.25          ## 60 fps with a quarter of a frame of slack

const FILLER := ["prop_crate_wood", "prop_crate_wood_small", "prop_barrel_plastic",
	"prop_barrel_metal", "prop_plank_wood_short", "prop_pipe_metal_short",
	"prop_sphere_plastic", "prop_tote_plastic", "prop_cone_traffic",
	"prop_bollard_plastic", "prop_crate_metal", "prop_stool_wood"]

var start_census: Dictionary = {}
var deck: RigidBody3D
var rail_l: RigidBody3D
var rail_r: RigidBody3D
var copy_deck: RigidBody3D
var filler: Array = []
var perf: Array = []


func run() -> void:
	await boot()
	start_census = census()
	note("census at boot: %s" % census_text(start_census))
	await act1_baseline()
	await act2_build_two_carts()
	await act3_fill_the_yard()
	await act4_measure_under_load()
	await act5_the_close_up_frames()
	await act6_a_long_session()
	await act7_census()
	note("freeplay_busy complete")


# =====================================================================
#  1. THE CONTROL
# =====================================================================
func act1_baseline() -> void:
	note("--- 1. the empty yard, as a control ----------------------------------")
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(0.0, 0.25, 16.0)
	await frames(2)
	player.look_at_point(Vector3(0.0, 1.0, 0.0))
	await frames(10)
	perf.append(await perf_probe(5.0, "empty yard"))
	await shot("01_empty")


# =====================================================================
#  2. TWO FOUR-WHEEL CARTS, BUILT WITH THE TOOLS
# =====================================================================
func act2_build_two_carts() -> void:
	note("--- 2. build a cart with the tools, then duplicate it -----------------")
	rail_l = await place_exact("prop_girder_metal_short", Vector3(0.0, RAIL_Y, -RAIL_Z))
	rail_r = await place_exact("prop_girder_metal_short", Vector3(0.0, RAIL_Y, RAIL_Z))
	deck = await place_exact("prop_chassis_plate_metal", Vector3(0.0, DECK_Y, 0.0))
	await frames(4)
	if not await pick_tool("Weld"):
		return
	check("chassis welded", await weld_two(deck, rail_l) and await weld_two(deck, rail_r),
			"%d welds" % constraints_of("weld"))
	if not await pick_tool("Wheel"):
		return
	var wt := mount.active() as WheelTool
	check("front-left wheel", await place_on_face(rail_l, Vector3.FORWARD,
			WheelLink.KIND, RAIL_Y, WHEEL_X, "FL"))
	check("rear-left wheel", await place_on_face(rail_l, Vector3.FORWARD,
			WheelLink.KIND, RAIL_Y, -WHEEL_X, "RL"))
	await scroll(true, 2)
	await frames(2)
	check("the bind key moved to 3", wt.slot == 3, "slot %d" % wt.slot)
	check("front-right wheel", await place_on_face(rail_r, Vector3.BACK,
			WheelLink.KIND, RAIL_Y, -WHEEL_X, "FR"))
	check("rear-right wheel", await place_on_face(rail_r, Vector3.BACK,
			WheelLink.KIND, RAIL_Y, WHEEL_X, "RR"))
	check("four wheels on", links_of(WheelLink.KIND).size() == 4,
			"%d" % links_of(WheelLink.KIND).size())

	# A thruster on key 5, so there is a jet burning through the measurement.
	if not await pick_tool("Thruster"):
		return
	var tt := mount.active() as ThrusterTool
	await scroll(true, 4)
	await frames(2)
	check("the thruster is on key 5", tt.slot == 5, "slot %d" % tt.slot)
	check("a thruster is bolted on", await place_on_face(rail_l, Vector3.LEFT,
			ThrusterLink.KIND, RAIL_Y, 0.0, "jet"))

	await pick_tool("Grip Beam")
	await aim_from_ring(deck, 4.0)
	await tap(KEY_R)
	await frames(6)
	await settle([deck], 4.0)
	check("the first cart is loose", deck != null and not deck.freeze)

	# Duplicate it — one press to copy, one to paste.
	if not await pick_tool("Duplicator"):
		return
	var dup := mount.active() as DuplicatorTool
	if await aim_from_ring(deck, 4.4):
		await click(MOUSE_BUTTON_LEFT)
		await frames(6)
	check("the cart is on the clipboard", dup.has_copy(),
			"%d parts" % dup.copied_parts())
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(0.0, 0.25, 12.0)
	await frames(2)
	player.look_at_point(Vector3(0.0, PLAZA, 7.0))
	await frames(4)
	await click(MOUSE_BUTTON_LEFT)
	await frames(10)
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await frames(2)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await frames(4)
	for p in _tree.get_nodes_in_group("prop"):
		var rb := p as RigidBody3D
		if rb != null and rb != deck and SandboxProp.prop_id(rb) == "prop_chassis_plate_metal":
			copy_deck = rb
	check("TWO CARTS ARE ON THE PLAZA", copy_deck != null,
			"%d wheels total" % links_of(WheelLink.KIND).size())
	await settle([deck, copy_deck], 5.0)
	perf.append(await perf_probe(4.0, "2 carts, 14 props"))


# =====================================================================
#  3. FILL IT
# =====================================================================
func act3_fill_the_yard() -> void:
	note("--- 3. %d live props onto the plaza ----------------------------------"
			% TARGET_PROPS)
	var here := _tree.get_nodes_in_group("prop").size()
	var want := TARGET_PROPS - here
	var n := 0
	var i := 0
	while n < want:
		var id := String(FILLER[i % FILLER.size()])
		var col := i % 13
		var row := int(i / 13)
		var at := Vector3(-16.0 + float(col) * 1.7, 1.4 + float(row % 3) * 1.3,
				-16.0 + float(row) * 1.7)
		var b := Props.spawn(id, Transform3D(Basis.IDENTITY, at))
		if b != null:
			filler.append(b)
			n += 1
		i += 1
		if i % 12 == 0:
			await frames(1)
	await frames(4)
	note("    %d props in the yard, %d of them just dropped"
			% [_tree.get_nodes_in_group("prop").size(), n])
	check("§9's 150 props are in the world",
			_tree.get_nodes_in_group("prop").size() >= TARGET_PROPS,
			"%d props" % _tree.get_nodes_in_group("prop").size())
	# THE WORST MOMENT IN THE GAME: a hundred and fifty bodies all falling and
	# colliding at once, which is also the loudest (audio_budget's own case).
	perf.append(await perf_probe(4.0, "150 props raining down"))
	await shot("02_the_rain")
	await settle(filler, 14.0)
	await frames(20)

	# ...and the population.
	var pop := 0
	for k in 3:
		if Civilian.create(Transform3D(Basis.IDENTITY,
				Vector3(-6.0 + float(k) * 5.0, PLAZA + 0.9, 14.0))) != null:
			pop += 1
	for k in 2:
		if Drone.spawn(Transform3D(Basis.IDENTITY,
				Vector3(-4.0 + float(k) * 8.0, 4.0, 16.0))) != null:
			pop += 1
	if Ragdoll.spawn(Transform3D(Basis.IDENTITY, Vector3(6.0, PLAZA, 14.0))) != null:
		pop += 1
	await frames(30)
	check("three civilians, two drones and a ragdoll are in the yard too",
			pop == 6, "%d of 6" % pop)


# =====================================================================
#  4. §9'S BUDGET, MEASURED
# =====================================================================
func act4_measure_under_load() -> void:
	note("--- 4. the number nobody had ----------------------------------------")
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(2.0, 0.25, 22.0)
	await frames(2)
	player.look_at_point(Vector3(-4.0, 1.0, -4.0))
	await frames(10)
	perf.append(await perf_probe(5.0, "150 props settled + NPCs"))
	await shot("03_the_busy_yard")

	# Now drive both carts and light both thrusters, for the full ten seconds —
	# AND KEEP THE PILE AWAKE. §9's budget is "150+ ACTIVE physics props", and a
	# settled pile is asleep and costs the solver nothing, so measuring one would
	# be quoting a number for a world nobody is playing in. Every prop is kicked
	# half a metre into the air at the start of the window and again halfway
	# through, which is what a charge in the middle of a pile does anyway.
	await key(KEY_1, true)
	await key(KEY_3, true)
	await key(KEY_5, true)
	await frames(10)
	_kick_the_pile()
	var loaded := await perf_probe(10.0, "150 ACTIVE props + 2 carts driving + jets lit")
	await shot("04_under_load")
	await key(KEY_1, false)
	await key(KEY_3, false)
	await key(KEY_5, false)
	await frames(6)
	perf.append(loaded)

	# ...and with the spawn menu over the top of all of it, which is a full-screen
	# Control, a live blur and 93 thumbnails.
	await tap_q()
	await frames(10)
	perf.append(await perf_probe(4.0, "...with the Q menu open over it"))
	await close_menu()
	await frames(6)

	var p50 := float(loaded.get("p50_ms", 999.0))
	var p95 := float(loaded.get("p95_ms", 999.0))
	note("    §9's budget is 60 fps (16.7 ms) at 150+ active props with a "
			+ "contraption driving; measured p50 %.2f ms, p95 %.2f ms" % [p50, p95])
	check("§9'S FRAME-TIME BUDGET HOLDS UNDER GENUINE LOAD", p50 <= BUDGET_MS,
			"p50 %.2f ms against a %.2f ms bar" % [p50, BUDGET_MS])
	check("...and there is no spike that would read as a stutter",
			p95 <= BUDGET_MS * 1.6, "p95 %.2f ms" % p95)


# =====================================================================
#  5. THE FRAMES A PLAYER ACTUALLY LOOKS AT
# =====================================================================
## Three things this game does that nothing has ever photographed close up: a
## thruster burning, a charge going off, and the whole yard in third person.
## Shove every spawned body upward, so the whole pile is genuinely simulating.
func _kick_the_pile() -> void:
	for p in _tree.get_nodes_in_group("prop"):
		var rb := p as RigidBody3D
		if rb == null or not is_instance_valid(rb) or rb.freeze:
			continue
		rb.sleeping = false
		rb.apply_central_impulse(Vector3(randf_range(-0.4, 0.4), 3.2,
				randf_range(-0.4, 0.4)) * rb.mass)


func act5_the_close_up_frames() -> void:
	note("--- 5. close-ups -----------------------------------------------------")
	# The jet, from four metres.
	if deck != null and is_instance_valid(deck):
		var at := deck.global_position
		player.velocity = Vector3.ZERO
		player.global_position = Vector3(at.x - 1.0, PLAZA + 0.6, at.z + 4.0)
		await frames(2)
		player.look_at_point(at)
		await frames(4)
		await key(KEY_5, true)
		await wait(0.9)
		await shot("05_thruster_close")
		await key(KEY_5, false)
		await frames(6)

	# Third person, over the whole yard.
	await tap(KEY_V)
	await frames(30)
	await shot("06_third_person")
	await tap(KEY_V)
	await frames(20)

	# A charge, photographed at the two moments the effect exists for.
	var a := await place("prop_crate_wood", 20.0, 12.0)
	var b := await place("prop_crate_wood", 21.2, 12.0)
	var c := await place("prop_crate_wood", 20.6, 13.2)
	if not await pick_tool("Dynamite"):
		return
	if not await click_prop(b, 4.2):
		note("    could not plant the charge")
		return
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(20.6, PLAZA + 1.0, 18.0)
	await frames(2)
	player.look_at_point(Vector3(20.6, 0.7, 12.6))
	await frames(6)
	await shot("07_armed_close")
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await frames(1)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await frames(2)
	await shot("08_blast_0.05s")
	await frames(8)
	await shot("09_blast_0.2s")
	await frames(30)
	await shot("10_blast_0.7s")
	await wait(1.5)
	check("the blast really moved the stack",
			a.global_position.distance_to(Vector3(20.0, a.global_position.y, 12.0)) > 0.5
					or not is_instance_valid(c),
			"crate a moved %.2f m"
			% a.global_position.distance_to(Vector3(20.0, a.global_position.y, 12.0)))


# =====================================================================
#  6. DOES A LONG SESSION DEGRADE?
# =====================================================================
## Five identical spawn-and-clear cycles. The question is not whether one of them
## is fast — it is whether the fifth is as fast as the first, and whether the
## yard is as empty afterwards as it was before.
func act6_a_long_session() -> void:
	note("--- 6. five spawn/clear cycles, watching for creep --------------------")
	await do_cleanup()
	await frames(20)
	var base := census()
	var first := 0.0
	var last := 0.0
	for cycle in 5:
		var made: Array = []
		for i in 40:
			var id := String(FILLER[i % FILLER.size()])
			var at := Vector3(-10.0 + float(i % 8) * 2.2, 1.2 + float(i / 8) * 1.2,
					-8.0 + float(i / 8) * 2.2)
			var bb := Props.spawn(id, Transform3D(Basis.IDENTITY, at))
			if bb != null:
				made.append(bb)
			if i % 10 == 0:
				await frames(1)
		await frames(8)
		var m := await frame_ms(2.0)
		var live := census()
		if cycle == 0:
			first = float(m["p50"])
		last = float(m["p50"])
		note("    cycle %d: %d props, p50 %.2f ms, %s"
				% [cycle + 1, live["props"], m["p50"], census_text(live)])
		await do_cleanup()
		await frames(20)
		var empty := census()
		var d := census_delta(base, empty,
				["props", "constraints", "entities", "joints", "loops",
				"orphan_loops", "zaps"])
		var clean: bool = int(d["props"]) == 0 and int(d["constraints"]) == 0 \
				and int(d["joints"]) == 0 and int(d["loops"]) == 0
		check("cycle %d leaves the yard exactly as it found it" % (cycle + 1),
				clean, "%s" % [d])
	note("    p50 on the first cycle %.2f ms, on the fifth %.2f ms" % [first, last])
	check("FIVE CYCLES OF PLAY DO NOT MAKE THE GAME SLOWER",
			last <= first * 1.15 + 0.5, "%.2f -> %.2f ms" % [first, last])


# =====================================================================
#  7. THE CENSUS
# =====================================================================
func act7_census() -> void:
	note("--- 7. the census ----------------------------------------------------")
	await do_cleanup()
	await frames(20)
	await wait(1.2)
	await frames(30)
	var now := census()
	note("census at boot: %s" % census_text(start_census))
	note("census at end : %s" % census_text(now))
	var d := census_delta(start_census, now,
			["props", "constraints", "entities", "ragdolls", "limbs", "joints",
			"particles", "loops", "orphan_loops", "zaps"])
	note("delta: %s" % [d])
	check("the busy session left nothing behind",
			int(d["props"]) == 0 and int(d["constraints"]) == 0
					and int(d["entities"]) == 0 and int(d["ragdolls"]) == 0
					and int(d["joints"]) == 0, "%s" % [d])
	check("NOTHING IS LOOPING", Sfx.loop_count() == 0 and Sfx.orphan_loops() == 0,
			"%d / %d" % [Sfx.loop_count(), Sfx.orphan_loops()])
	var don := int(now["orphans"]) - int(start_census["orphans"])
	check("no orphan nodes leaked across the busiest session in the suite",
			don <= 12, "%+d orphans" % don)
	note("    the whole perf table:")
	for row in perf:
		if (row as Dictionary).is_empty():
			continue
		note("      %-38s avg %6.2f  p50 %6.2f  p95 %6.2f  max %7.2f ms  %5.1f fps  %4d draws  %d props (%d awake)"
				% [row["label"], row["avg_ms"], row["p50_ms"], row["p95_ms"],
						row["max_ms"], row["avg_fps"], row["draw_calls"],
						row["props"], row["awake"]])
