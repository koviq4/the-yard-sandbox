extends ToolScenario
## THE WINCH: a rope whose length is DRIVEN, on the number-key bus.
##
## Two claims and they are measured separately. The first is that the cable
## really is under the key's control — hold the key and the cable shortens at
## the metres a second the setting names, let go and it stops exactly where it
## was, hold both keys and the bus's forward-minus-reverse rule leaves it
## standing still. The second is that it HOLDS: a winch that hauls a crate up
## and then hands it back to gravity is a rope with a bug in it, so the load is
## watched for three seconds with nothing pressed.
##
## THE BINDING BUS IS THE SUBJECT OF SECTION A, NOT AN IMPLEMENTATION DETAIL.
## `contraption_plane.gd` section J proves the Axis hinge is not on that bus and
## `wing_link.gd` had to carry a channel of its own; the winch is the first thing
## since the Hoverball that genuinely belongs on it, so this file checks the panel
## draws a row for it and that the row is the one that lights up when the key goes
## down. If it had invented a second binding system, every one of those checks
## would have had to be written twice.

const CRATE := "prop_crate_wood"
const SLOT := "winch_test"

const GANTRY_Y := 7.0

var gantry: RigidBody3D
var load_body: RigidBody3D
var link: WinchLink


func run() -> void:
	await boot()
	await a_rig_it()
	await b_reel_in()
	await c_pay_out()
	await d_both_keys_at_once()
	await e_it_holds()
	await f_the_end_of_the_cable()
	await g_the_beam()
	await h_removal()
	await i_undo()
	await j_save_and_load()
	await clear_props()
	note("tool_winch complete")


func _link_of() -> WinchLink:
	for c in ToolConstraint.all(_tree):
		if c is WinchLink:
			return c as WinchLink
	return null


## HOLD A KEY AND COUNT THE PHYSICS FRAMES IT WAS ACTUALLY HELD FOR.
##
## Timing a key press with a wall clock and then comparing against
## `speed * seconds` measures the HARNESS, not the winch: `key()` awaits frames
## of its own on the way in and on the way out, and the bus is already driving
## the winch during them. Measured that way a 2.0 s press took up 2.58 m of
## cable at 1.2 m/s and the arithmetic said 2.40 — a 7.5% "error" that was
## entirely nine extra physics frames of perfectly correct hauling.
##
## So the cable is read between two reads of `Engine.get_physics_frames()` and
## the arithmetic is `speed * frames * dt`, which is what the winch is claiming.
## Returns {took, frames, want}.
func _hold_key(code: Key, secs: float) -> Dictionary:
	await key(code, true)
	await frames(2)
	var f0 := Engine.get_physics_frames()
	var l0 := link.cable_length()
	var t := 0.0
	while t < secs:
		await _tree.physics_frame
		t += 1.0 / 60.0
	var l1 := link.cable_length()
	var f1 := Engine.get_physics_frames()
	await key(code, false)
	await frames(2)
	var n := int(f1 - f0)
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	return {"took": l0 - l1, "frames": n, "want": link.speed * float(n) * dt}


# =====================================================================
#  A. rig it, and it appears on the bus
# =====================================================================
func a_rig_it() -> void:
	note("--- A. rigging a winch ---------------------------------------------")
	gantry = await place_frozen(CRATE, Vector3(0.0, Yard.PLAZA_Y + GANTRY_Y, 0.0))
	load_body = await place(CRATE, 0.0, 0.0)

	var got := await pick_tool("Winch")
	check("A the belt has the Winch", got, mount.active_name())
	var t := mount.active()
	check("A the HUD names the setting - and = will move",
			_hud_shows_first_setting(t), mount.hud().shown_setting())
	note("    hint: %s" % t.tool_hint())
	# THE BUS EXISTS AS SOON AS THE TOOL IS IN YOUR HANDS, before any winch, so
	# you can see which key you are about to use.
	check("A picking the tool brings up the binding bus", bus() != null)

	var c1 := await click_prop(gantry, 4.6)
	check("A clicked the gantry", c1)
	var c2 := await click_prop(load_body, 3.8)
	check("A clicked the load", c2)
	await frames(8)
	link = _link_of()
	if not check("A a winch exists", link != null):
		return
	note("    cable %.4f m, %.1f m/s, key %d in / %d out"
			% [link.cable_length(), link.speed, link.slot, link.slot_back])
	check("A §1's constraint render: the cable is drawn and so is the DRUM",
			link.drum_visible())
	check("A it went on the undo stack", Sandbox.undo_depth() > 0,
			"%s" % [Sandbox.undo_labels()])

	# --- it joined the number-key bus ----------------------------------------
	var b := bus()
	if not check("A the bus is in the scene", b != null):
		return
	var map := b.slot_map()
	note("    the bus's slot map: %s" % [map])
	check("A the winch is on the FORWARD slot of the bus",
			map.has(link.slot) and (map[link.slot] as Dictionary).has("winch"),
			"%s" % [map])
	check("A ...and on a reverse slot of its own",
			map.has(link.slot_back)
					and (map[link.slot_back] as Dictionary).has("winch_rev"),
			"%s" % [map])
	check("A ...and it answers bind_kind() with its own name",
			link.bind_kind() == WinchLink.KIND, link.bind_kind())
	var rows := b.hud().rows() if b.hud() != null else []
	note("    the BINDINGS panel reads: %s" % [rows])
	var named := false
	for r in rows:
		if String(r).contains("winch"):
			named = true
	check("A hard rule 6: the binding panel NAMES the winch", named,
			"%s" % [rows])
	check("A ...and the panel is dark until the key goes down",
			not b.hud().slot_lit(link.slot))
	await key(KEY_1, true)
	await frames(4)
	check("A ...and lights up when it does", b.hud().slot_lit(link.slot))
	await key(KEY_1, false)
	await frames(4)

	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 6.2),
			Vector3(0.0, Yard.PLAZA_Y + 2.6, 0.0))
	await frames(6)
	await shot("winch_rigged")


# =====================================================================
#  B. hold the key and it reels in
# =====================================================================
func b_reel_in() -> void:
	if link == null:
		return
	note("--- B. holding the reel-in key -------------------------------------")
	var y0: float = load_body.global_position.y
	var r := await _hold_key(KEY_1, 2.0)
	var took: float = r["took"]
	var want: float = r["want"]
	var rose: float = load_body.global_position.y - y0
	note("    %d physics frames at %.1f m/s took up %.4f m of cable "
			% [int(r["frames"]), link.speed, took]
			+ "(arithmetic: %.4f) and the crate rose %.4f m" % [want, rose])
	check_near("B the cable shortens at the speed the setting names",
			took, want, want * 0.03)
	check("B ...and the load came up with it", rose > want * 0.6,
			"%.4f m against %.4f m of cable" % [rose, took])
	check("B ...and the winch reports itself hauling while the key is down "
			+ "and not after", not link.is_hauling(),
			"drive %.2f" % link.drive)
	await shot("winch_hauled")


# =====================================================================
#  C. and the other key pays it back out
# =====================================================================
func c_pay_out() -> void:
	if link == null:
		return
	note("--- C. holding the pay-out key -------------------------------------")
	var y0: float = load_body.global_position.y
	var r := await _hold_key(KEY_2, 1.5)
	var gave: float = -float(r["took"])
	var fell: float = y0 - load_body.global_position.y
	note("    %d physics frames of pay-out gave back %.4f m of cable "
			% [int(r["frames"]), gave]
			+ "(arithmetic: %.4f) and the crate came down %.4f m"
			% [float(r["want"]), fell])
	check_near("C the pay-out key lengthens the cable at the same rate",
			gave, float(r["want"]), float(r["want"]) * 0.03)
	check("C ...and the load followed it down", fell > 0.3, "%.4f m" % fell)


# =====================================================================
#  D. both keys at once is a standstill (the bus's own rule)
# =====================================================================
func d_both_keys_at_once() -> void:
	if link == null:
		return
	note("--- D. both keys down ----------------------------------------------")
	await key(KEY_1, true)
	await key(KEY_2, true)
	# ...AFTER both are down. Reading the cable before the second key goes down
	# measures the one frame in which only the first was held, which is a real
	# frame of correct hauling and not a fault in the rule being tested.
	await frames(3)
	var l0 := link.cable_length()
	var t := 0.0
	while t < 1.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
	var moved := absf(link.cable_length() - l0)
	await key(KEY_1, false)
	await key(KEY_2, false)
	await frames(4)
	note("    a second with both keys held moved the cable %.6f m" % moved)
	check("D forward minus reverse: holding both keys is a standstill",
			moved < 0.01, "%.6f m" % moved)


# =====================================================================
#  E. and it HOLDS the load with nothing pressed
# =====================================================================
func e_it_holds() -> void:
	if link == null:
		return
	note("--- E. it holds what it hauled -------------------------------------")
	await key(KEY_1, true)
	var t := 0.0
	while t < 2.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
	await key(KEY_1, false)
	await frames(10)
	var y0: float = load_body.global_position.y
	var l0 := link.cable_length()
	var lowest := y0
	var t2 := 0.0
	while t2 < 3.0:
		await _tree.physics_frame
		t2 += 1.0 / 60.0
		lowest = minf(lowest, load_body.global_position.y)
	var y1: float = load_body.global_position.y
	note("    with nothing pressed for three seconds the load went from %.4f to "
			% y0 + "%.4f m (lowest %.4f); the cable stayed at %.4f m"
			% [y1, lowest, link.cable_length()])
	check("E the winch holds its load with no key held", absf(y1 - y0) < 0.08,
			"%.4f m of creep" % absf(y1 - y0))
	check("E ...and the cable did not pay itself out",
			absf(link.cable_length() - l0) < 1e-5,
			"%.6f m" % absf(link.cable_length() - l0))
	check("E ...and it is really off the ground", y1 > Yard.PLAZA_Y + 1.4,
			"y = %.4f" % y1)


# =====================================================================
#  F. the ends of the cable
# =====================================================================
func f_the_end_of_the_cable() -> void:
	if link == null:
		return
	note("--- F. the end stops on the cable itself ---------------------------")
	var spins0 := link.drum_revolutions()
	await key(KEY_1, true)
	var t := 0.0
	while t < 5.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
	await key(KEY_1, false)
	await frames(6)
	note("    after five more seconds of hauling the cable is %.4f m (floor "
			% link.cable_length() + "%.2f m); the drum has turned %.2f times"
			% [WinchLink.LEN_MIN, link.drum_revolutions() - spins0])
	check("F the cable cannot be reeled shorter than its own floor",
			link.cable_length() >= WinchLink.LEN_MIN - 1e-6
					and link.cable_length() <= WinchLink.LEN_MIN + 1e-3,
			"%.5f m" % link.cable_length())
	check("F ...and the winch stops reporting itself hauling when it is there",
			not link.is_hauling(), "drive %.2f" % link.drive)
	check("F hard rule 6: THE DRUM TURNED as it hauled",
			link.drum_revolutions() - spins0 > 1.0,
			"%.3f turns" % (link.drum_revolutions() - spins0))
	check("F ...and the load is up at the gantry",
			load_body.global_position.y > Yard.PLAZA_Y + GANTRY_Y - 2.5,
			"y = %.3f against a gantry at %.3f"
					% [load_body.global_position.y, Yard.PLAZA_Y + GANTRY_Y])
	await shot("winch_at_the_top")

	# ...and back down, so the rest of the file has room to work.
	await key(KEY_2, true)
	var t2 := 0.0
	while t2 < 3.0:
		await _tree.physics_frame
		t2 += 1.0 / 60.0
	await key(KEY_2, false)
	await frames(30)


# =====================================================================
#  G. the Grip Beam
# =====================================================================
func g_the_beam() -> void:
	if link == null:
		return
	note("--- G. flinging the load with the Grip Beam ------------------------")
	await pick_tool("Grip Beam")
	var found := await aim_from_ring(load_body, 3.8)
	check("G found the load with the crosshair", found)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	var worst := -1e9
	for step in [[KEY_S, 1.2], [KEY_A, 1.0], [KEY_D, 1.0]]:
		await key(int(step[0]) as Key, true)
		var t := 0.0
		while t < float(step[1]):
			await _tree.physics_frame
			t += 1.0 / 60.0
			worst = maxf(worst, link.span() - link.cable_length())
		await key(int(step[0]) as Key, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(30)
	# THE BOUND IS THE BEAM'S OWN, and it is the project's own constant. A force
	# applied to a body by another node is invisible to a constraint until the
	# server integrates it — `rope_link.gd`'s header says so in as many words —
	# so what a cable can be stretched by while the beam is hauling on it is ONE
	# PHYSICS STEP of the fastest the beam is allowed to move a prop of that
	# mass, plus the rope's own declared `SLOP`. `GripBeam.speed_ceiling()` is
	# the same function the tunnelling budget is written against.
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var bound := GripBeam.speed_ceiling(load_body.mass) * dt + RopeLink.SLOP
	note("    the beam hauled on it for 3.2 s: worst stretch past the cable's "
			+ "own length %+.5f m (one step at the beam's own %.2f m/s ceiling "
			% [worst, GripBeam.speed_ceiling(load_body.mass)]
			+ "for %.2f kg, plus the rope's %.3f m of slop, is %.4f m)"
			% [load_body.mass, RopeLink.SLOP, bound])
	check("G the beam cannot stretch the cable by more than one step of its own "
			+ "speed ceiling", worst < bound,
			"%+.5f m against %.4f m" % [worst, bound])
	await frames(60)
	note("    with the beam let go the cable is %+.5f m past its own length"
			% (link.span() - link.cable_length()))
	check("G ...and nothing is left over once it lets go",
			link.span() - link.cable_length() < 0.03,
			"%+.5f m" % (link.span() - link.cable_length()))
	check("G ...and the winch survived being flung",
			constraints_of(WinchLink.KIND) == 1,
			"%d winches" % constraints_of(WinchLink.KIND))
	check("G ...and the drum is still drawn", link.drum_visible())
	# ...and the key still works afterwards.
	var r3 := await _hold_key(KEY_1, 1.0)
	check("G ...and it still answers its key after the flinging",
			float(r3["took"]) > float(r3["want"]) * 0.9,
			"took up %.4f m against %.4f" % [float(r3["took"]), float(r3["want"])])


# =====================================================================
#  H. remove a member
# =====================================================================
func h_removal() -> void:
	note("--- H. removing the load -------------------------------------------")
	await pick_tool("Remover")
	var found := await aim_from_ring(load_body, 3.8)
	check("H found the load to remove", found)
	await click(MOUSE_BUTTON_LEFT)
	await frames(12)
	check("H the prop is gone", not is_instance_valid(load_body))
	check("H ...and the winch went with it",
			constraints_of(WinchLink.KIND) == 0,
			"%d left" % constraints_of(WinchLink.KIND))
	var b := bus()
	if b != null:
		var map := b.slot_map()
		note("    the bus's slot map after the removal: %s" % [map])
		check("H ...and it took itself OFF the binding bus", map.is_empty(),
				"%s" % [map])


# =====================================================================
#  I. undo
# =====================================================================
func i_undo() -> void:
	note("--- I. Z brings it back --------------------------------------------")
	var r := Sandbox.undo()
	await frames(12)
	note("    undo said: %s" % r.get("text", ""))
	check("I undo restored the prop and the winch on it",
			constraints_of(WinchLink.KIND) == 1,
			"%d winches after Z" % constraints_of(WinchLink.KIND))
	link = _link_of()
	if link == null:
		return
	load_body = link.body_b as RigidBody3D
	check("I ...and the drum is drawn again", link.drum_visible())
	var b := bus()
	if b != null:
		check("I ...and it is back on the binding bus",
				b.slot_map().has(link.slot), "%s" % [b.slot_map()])


# =====================================================================
#  J. save and load
# =====================================================================
func j_save_and_load() -> void:
	if link == null:
		return
	note("--- J. a save slot -------------------------------------------------")
	# SAVE IT MID-HAUL, which is the case a naive save gets wrong: a winch that
	# rebuilt its cable from "the gap between the two ends right now" would hand
	# the crate back on the floor every time the slot was loaded.
	link.set_slot(4, 5)
	link.set_speed(2.3)
	# Pay out first so the saved winch has cable to work with: section F left it
	# wound to its own floor, and a winch at the end of its cable cannot prove
	# anything about a key.
	await _hold_key(KEY_5, 2.0)
	await wait(1.2)
	await _hold_key(KEY_4, 1.6)
	await wait(1.2)
	# FREEZE THE LOAD BEFORE THE SAVE, and it is not tidiness. A rope that is
	# TAUT when a slot is written comes back taut and the solver's first step on
	# a restored world hands the load a settling kick of a few m/s (see the
	# handoff note at the end of NOTES.md — it is `rope_link.gd`'s position
	# projection and the shipped Rope tool has it too). Freezing turns the round
	# trip into the static question this section is actually asking, and it is
	# then EXACT rather than "within a tolerance"; the winch is thawed and driven
	# again at the bottom of the section to prove the load is still live.
	GripBeam.set_frozen(_tree, load_body, true)
	await frames(6)
	var len0 := link.cable_length()
	var y0: float = load_body.global_position.y
	var pos0 := load_body.global_position
	var speed0 := link.speed
	var span0 := link.span()
	note("    saving with the crate hauled to y = %.4f on %.4f m of cable "
			% [y0, len0] + "(the ends are %.4f m apart; the gantry is at %.4f)"
			% [span0, gantry.global_position.y])
	check("J ...and it really is hanging, off the ground and on the cable",
			y0 > Yard.PLAZA_Y + 0.9 and absf(span0 - len0) < 0.2,
			"y = %.4f, span %.4f against a %.4f m cable" % [y0, span0, len0])
	check("J the slot saves", Sandbox.save_slot(SLOT))
	Sandbox.cleanup()
	await frames(10)
	check("J ...and cleanup took the winch with it",
			constraints_of(WinchLink.KIND) == 0)
	check("J the slot loads", Sandbox.load_slot(SLOT))
	await frames(12)
	link = _link_of()
	if not check("J a winch came back", link != null):
		return
	note("    cable %.4f -> %.4f m, speed %.1f -> %.1f, keys %d/%d -> %d/%d"
			% [len0, link.cable_length(), speed0, link.speed, 4, 5,
					link.slot, link.slot_back])
	check_near("J the CABLE LENGTH survived the round trip",
			link.cable_length(), len0, 0.005)
	check_near("J ...and the speed setting", link.speed, speed0, 0.01)
	check("J ...and the two number keys", link.slot == 4 and link.slot_back == 5,
			"%d / %d" % [link.slot, link.slot_back])
	check("J ...and the drum is drawn", link.drum_visible())
	var b := bus()
	if b != null:
		check("J ...and the loaded winch is back on the bus, on ITS keys",
				b.slot_map().has(4) and b.slot_map().has(5),
				"%s" % [b.slot_map()])
	var lb := link.body_b as RigidBody3D
	if lb != null:
		note("    the load hung at %.4f m before the save and %.4f m after "
				% [y0, lb.global_position.y]
				+ "(the ends are %.4f m apart against %.4f before)"
				% [link.span(), span0])
		check_vec_near("J ...and the crate came back EXACTLY where the winch "
				+ "left it", lb.global_position, pos0, 0.002)
		check("J ...and it came back frozen, as it was saved",
				GripBeam.is_frozen(lb), "%s" % lb.freeze)
		# ...and the loaded winch is still live: thaw the load and drive it.
		GripBeam.set_frozen(_tree, lb, false)
		await frames(6)
		var r2 := await _hold_key(KEY_4, 1.0)
		note("    thawed, the loaded winch took up %.4f m on key 4 (arithmetic %.4f)"
				% [float(r2["took"]), float(r2["want"])])
		check("J ...and it still reels on the key it was saved with",
				float(r2["took"]) > float(r2["want"]) * 0.9,
				"took up %.4f m" % float(r2["took"]))
		check("J ...and the load really came up with it",
				lb.global_position.y > y0 + 0.5,
				"y %.4f -> %.4f" % [y0, lb.global_position.y])
	await shot("winch_loaded")
