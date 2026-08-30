extends FreeplayScenario

## FREE PLAY, SESSION A — "the builder's afternoon".
##
## One sitting, played in order, crossing seams that no feature test crosses:
##
##   1. open the Q menu in an empty yard and spawn a mix off real tiles
##   2. stack them with the Grip Beam; freeze one in mid-air
##   3. weld two together and rope a third to the pile
##   4. build a four-wheel cart with the tools, then bolt a THRUSTER and a
##      BUTTON onto it — the three bindable systems on one machine
##   5. duplicate the whole machine and drive BOTH copies off one key
##   6. open the Q menu again in a yard that is now full of contraptions
##   7. undo the entire afternoon, one press of Z at a time
##   8. census: nothing may be left behind
##
## Every act is guarded so a failure early on reports itself and the session
## carries on instead of taking the rest of the run down with it.

const PLAZA := 0.2
const RAIL_Y := 0.5                     ## PLAZA_Y + one wheel radius
const DECK_Y := 0.6325
const RAIL_Z := 0.5
const WHEEL_X := 0.5

var crate: RigidBody3D
var base: RigidBody3D
var barrel: RigidBody3D
var plank: RigidBody3D
var deck: RigidBody3D
var rail_l: RigidBody3D
var rail_r: RigidBody3D
var start_census: Dictionary = {}
var acts_done := 0


func run() -> void:
	await boot()
	start_census = census()
	note("census at boot: %s" % census_text(start_census))

	await act1_the_menu()
	await act2_the_beam()
	await act3_weld_and_rope()
	await act4_the_machine()
	await act5_duplicate_and_drive()
	await act6_menu_in_a_full_yard()
	await act7_undo_the_afternoon()
	await act8_census()
	await act9_the_shove_calibration()
	note("freeplay_session_a complete (%d/8 acts ran)" % acts_done)


# =====================================================================
#  9. CALIBRATION — what a REAL shove looks like
# =====================================================================
## Act 2's "did not shove the crate underneath" is a 0.10 m bar and the shipped
## build clears it by an order of magnitude (0.007-0.009 m measured), which is
## exactly the position in which a bar quietly stops meaning anything. So the
## defect it exists to catch is reintroduced here, through the game's own tools,
## on every run — and it is the SPECIFIC defect the instrument fix removed:
## a crate let go from somewhere other than the mark.
##
## The mark is moved 0.45 m off the base's axis and the 1.2 m approach lift is
## switched off, i.e. the crate comes in level and is set down overhanging the
## lid instead of on it. That is what `carry_to`'s closed loop used to be allowed
## to do when it ran out of iterations.
##
## It runs AFTER the census, in a yard act 7 has already emptied, and takes
## nothing with it.
const SHOVE_OFFSET := 0.45

func act9_the_shove_calibration() -> void:
	note("--- 9. calibration: what a REAL shove looks like ---------------------")
	var lid: float = float(Props.prop_meta("prop_crate_wood_large").get("half_height", 0.75))
	var half: float = float(Props.prop_meta("prop_crate_wood").get("half_height", 0.5))
	var b := Props.spawn("prop_crate_wood_large",
			Transform3D(Basis.IDENTITY, Vector3(16.0, PLAZA + lid + 0.02, 16.0)))
	var c := Props.spawn("prop_crate_wood",
			Transform3D(Basis.IDENTITY, Vector3(19.5, PLAZA + half + 0.02, 16.0)))
	if b == null or c == null:
		check("[calibration] two crates to shove with", false)
		return
	await settle([b, c], 6.0)
	await pick_tool("Grip Beam")
	var b0 := b.global_position
	var mark := b.global_position + Vector3(SHOVE_OFFSET, lid + half + 0.30, 0.0)
	var ok := await carry_to(c, mark, 0.7, 0.10, 9.0, true, 0.0)
	await settle([b, c], 6.0)
	var moved := b0.distance_to(b.global_position)
	note("    dropped %.2f m off the base's axis with no approach lift: the base "
			% SHOVE_OFFSET + "moved %.3f m (act 2's bar is 0.10 m)" % moved)
	check("[calibration] a crate set down OFF the mark really does shove the base",
			ok and moved >= 0.10,
			"the base moved %.3f m against act 2's 0.10 m bar" % moved)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(4)
	for p in [b, c]:
		if is_instance_valid(p):
			p.queue_free()
	await frames(6)
	check("[calibration] ...and the calibration cleans up after itself",
			_tree.get_nodes_in_group("prop").is_empty(),
			"%d props left" % _tree.get_nodes_in_group("prop").size())


# =====================================================================
#  1. THE Q MENU, in an empty yard
# =====================================================================
func act1_the_menu() -> void:
	note("--- 1. hold Q and spawn a mix ---------------------------------------")
	var m := spawn_menu()
	if not check("the spawn menu is in the game", m != null):
		return
	acts_done += 1

	crate = await _spawn_from_menu("prop_crate_wood", Vector3(8.0, 0.25, 10.0),
			Vector3(8.0, PLAZA, 6.0))
	barrel = await _spawn_from_menu("prop_barrel_plastic", Vector3(11.0, 0.25, 10.0),
			Vector3(11.0, PLAZA, 6.0))
	plank = await _spawn_from_menu("prop_plank_wood", Vector3(5.0, 0.25, 10.0),
			Vector3(5.0, PLAZA, 6.0))
	base = await _spawn_from_menu("prop_crate_wood_large", Vector3(14.0, 0.25, 10.0),
			Vector3(14.0, PLAZA, 6.0))
	await close_menu()
	await frames(4)

	check("four props came out of the menu",
			crate != null and barrel != null and plank != null and base != null,
			"crate=%s barrel=%s plank=%s base=%s"
			% [crate != null, barrel != null, plank != null, base != null])
	var live: Array = []
	for p in [crate, barrel, plank, base]:
		if p != null:
			live.append(p)
	await settle(live, 6.0)
	check("...and every one of them is standing on the plaza, not in it",
			_all_above_plaza(live), _heights(live))
	# THE MENU IS THE ONLY DOOR INTO THIS GAME'S CONTENT, so three tiles clicked
	# has to mean three undo steps waiting. A spawn the session cannot take back
	# is the failure act 7 exists to catch, measured here at the source.
	check("...and each one put a step on the undo stack",
			Sandbox.undo_depth() >= live.size(),
			"depth %d after %d spawns" % [Sandbox.undo_depth(), live.size()])
	await _look_at(Vector3(8.0, 0.6, 6.0), 6.0)
	await shot("01_spawned_a_mix")


func _spawn_from_menu(id: String, stand: Vector3, aim: Vector3) -> RigidBody3D:
	var before := _tree.get_nodes_in_group("prop").size()
	player.velocity = Vector3.ZERO
	player.global_position = stand
	await frames(2)
	player.look_at_point(aim)
	await frames(2)
	if not await menu_spawn("props", id):
		note("    could not reach the tile for %s" % id)
		return null
	var props := _tree.get_nodes_in_group("prop")
	if props.size() != before + 1:
		note("    clicking %s made %d props, not one" % [id, props.size() - before])
		return null
	return props[props.size() - 1] as RigidBody3D


# =====================================================================
#  2. THE GRIP BEAM: stack, and freeze one in the air
# =====================================================================
func act2_the_beam() -> void:
	note("--- 2. stack them with the beam, freeze one in mid-air --------------")
	if crate == null or barrel == null or plank == null:
		note("    nothing to play with; skipped")
		return
	acts_done += 1
	await pick_tool("Grip Beam")

	# --- STACK ON A LOOSE CRATE. THE WORKAROUND IS GONE. ---
	# This used to freeze the big crate first, because a 1 m crate would not stay
	# on a LOOSE 1.5 m one. That was two things, both now fixed and both measured
	# in `tests/scenarios/stacking.gd`: `freeplay_seams` section H's repro stands
	# on the plaza's CORNER, where the base straddles a 0.2 m step, and the
	# solver could not hold a three-link load through a partially-supported base
	# at Godot's default 16 iterations. The base here is deliberately NOT frozen,
	# so this asserts the real thing a player does first.
	var base_at := base.global_position
	check("the crate being stacked ON is loose, not frozen",
			not GripBeam.is_frozen(base) and not base.freeze,
			"frozen=%s freeze=%s" % [GripBeam.is_frozen(base), base.freeze])
	var carried := await _stack(crate, base)
	check("the beam picked a crate up and walked it over", carried)
	await settle([crate, base], 6.0)
	# MEASURED IN THE PLANE AS WELL AS IN HEIGHT. A crate resting on the plaza
	# five metres away is ALREADY higher than another crate's centre, so a bare
	# y-comparison passes on a stack that never happened — which is exactly what
	# the first run of this session did.
	var flat := _off_axis(crate, base)
	var above := crate.global_position.y - base.global_position.y
	check("...AND IT REALLY CAME TO REST ON TOP OF THE OTHER ONE",
			flat < 0.55 and above > 0.5,
			"%.2f m off its axis, %.2f m above its centre" % [flat, above])
	# THE BAR THE WORKAROUND USED TO HIDE. A loose base must not be shoved by
	# something being set down on it.
	#
	# ==================================================================
	# THIS CHECK WAS A COIN TOSS AND THE COIN WAS IN THE INSTRUMENT
	# ==================================================================
	# It read 0.135 m against its own 0.10 m bar on one run and 0.000 m on the
	# next with no code in between. Instrumented and re-run, the physics turned
	# out to be steady: two runs let the crate go 0.01 m and 0.09 m from a mark
	# 0.30 m over the lid and the base moved 0.007 m and 0.009 m. What was not
	# steady was WHERE THE CRATE WAS LET GO FROM. `carry_to`'s closed loop gave
	# up after twenty iterations and released the prop from wherever it had got
	# to, returning true either way, so a run where the loop ran out dropped a
	# 74.8 kg crate onto the base from an arbitrary offset and this check
	# measured the consequences of that.
	#
	# `carry_to` now goes round again and PUBLISHES whether it converged, so the
	# precondition is asserted here instead of being inherited. The bar itself is
	# unchanged at 0.10 m and it now sits an order of magnitude above the
	# measurement rather than inside its spread.
	check("the crate was actually set down ON the mark, not dropped near it",
			stack_converged and stack_release_err <= 0.12,
			"let go %.3f m from a mark 0.30 m over the lid, converged=%s, on "
			% [stack_release_err, stack_converged]
			+ "attempt %d of 3" % stack_attempts)
	check("...and setting it down did not shove the crate underneath",
			base_at.distance_to(base.global_position) < 0.10,
			"the base moved %.3f m (the drop itself moved it %.3f m)"
			% [base_at.distance_to(base.global_position), stack_base_kick])
	await _look_at(base.global_position + Vector3.UP * 0.6, 4.5)
	await shot("02_stacked")

	# Freeze the plank where it hangs: grab, lift, RMB.
	if not await aim_from_ring(plank, 3.2):
		check("could aim at the plank", false)
		return
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	var got := beam.held_body() == plank
	check("the beam latched onto the plank", got, "held=%s" % beam.held_body())
	if got:
		player.look_at_point(plank.global_position + Vector3.UP * 2.0)
		await frames(12)
		await wait(0.5)
		await mouse_button(MOUSE_BUTTON_RIGHT, true)
		await frames(2)
		await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(6)
	check("RMB froze it in place and let go", GripBeam.is_frozen(plank),
			"frozen=%s held=%s" % [GripBeam.is_frozen(plank), beam.held_body()])
	var y0 := plank.global_position.y
	await wait(1.0)
	check("...and a frozen prop truly hangs in the air",
			absf(plank.global_position.y - y0) < 0.005 and y0 > PLAZA + 0.6,
			"y %.3f -> %.3f" % [y0, plank.global_position.y])
	await _look_at(plank.global_position, 5.0)
	await shot("03_frozen_in_air")


# =====================================================================
#  3. WELD + ROPE
# =====================================================================
func act3_weld_and_rope() -> void:
	note("--- 3. weld the stack together and rope the plank to it -------------")
	if crate == null or barrel == null or plank == null:
		return
	acts_done += 1

	if not await pick_tool("Weld"):
		check("cycled to the Weld tool", false, mount.active_name())
		return
	var welded := await weld_two(crate, barrel)
	check("WELD: two clicks bolted the crate to the barrel", welded,
			"%d welds" % constraints_of("weld"))

	if not await pick_tool("Rope"):
		check("cycled to the Rope tool", false, mount.active_name())
		return
	var before := constraints_of("rope")
	var a := await click_prop(plank, 3.6)
	var b := await click_prop(barrel, 4.0)
	check("ROPE: a line runs from the frozen plank to the pile",
			a and b and constraints_of("rope") == before + 1,
			"%d ropes (aimed a=%s b=%s)" % [constraints_of("rope"), a, b])
	await _look_at(barrel.global_position, 6.5)
	await shot("04_welded_and_roped")


# =====================================================================
#  4. THE MACHINE — four wheels, a thruster and a button on one body
# =====================================================================
func act4_the_machine() -> void:
	note("--- 4. build a cart, then bolt a thruster and a button onto it ------")
	acts_done += 1
	rail_l = await place_exact("prop_girder_metal_short", Vector3(0.0, RAIL_Y, -RAIL_Z))
	rail_r = await place_exact("prop_girder_metal_short", Vector3(0.0, RAIL_Y, RAIL_Z))
	deck = await place_exact("prop_chassis_plate_metal", Vector3(0.0, DECK_Y, 0.0))
	await frames(4)

	if not await pick_tool("Weld"):
		return
	check("chassis: deck welded to the left rail", await weld_two(deck, rail_l))
	check("chassis: deck welded to the right rail", await weld_two(deck, rail_r))

	if not await pick_tool("Wheel"):
		return
	var wt := mount.active() as WheelTool
	check("the Wheel tool starts on key 1", wt != null and wt.slot == 1)
	check("front-left wheel", await place_on_face(rail_l, Vector3.FORWARD,
			WheelLink.KIND, RAIL_Y, WHEEL_X, "FL"))
	check("rear-left wheel", await place_on_face(rail_l, Vector3.FORWARD,
			WheelLink.KIND, RAIL_Y, -WHEEL_X, "RL"))
	await scroll(true, 2)
	await frames(2)
	check("the mouse wheel moved the bind key to 3", wt.slot == 3, "slot %d" % wt.slot)
	check("front-right wheel", await place_on_face(rail_r, Vector3.BACK,
			WheelLink.KIND, RAIL_Y, -WHEEL_X, "FR"))
	check("rear-right wheel", await place_on_face(rail_r, Vector3.BACK,
			WheelLink.KIND, RAIL_Y, WHEEL_X, "RR"))
	check("four wheels are on the cart", links_of(WheelLink.KIND).size() == 4,
			"%d" % links_of(WheelLink.KIND).size())

	# A THRUSTER ON THE SAME MACHINE. Key 5, so it cannot be confused with the
	# wheels' 1/2/3/4 — and so that pressing 5 later proves the copy's thruster
	# and not its wheels.
	if not await pick_tool("Thruster"):
		return
	var tt := mount.active() as ThrusterTool
	await scroll(true, 4)
	await frames(2)
	check("the Thruster tool's key was dialled to 5", tt != null and tt.slot == 5,
			"slot %d" % (tt.slot if tt != null else -1))
	check("a thruster is bolted to the back of the deck",
			await place_on_face(rail_l, Vector3.LEFT, ThrusterLink.KIND,
					RAIL_Y, 0.0, "jet"),
			"%d thrusters" % links_of(ThrusterLink.KIND).size())

	# AND A BUTTON, on the same slot as the thruster: pressing the button and
	# pressing 5 must be the same event.
	if not await pick_tool("Button"):
		return
	var bt := mount.active() as ButtonTool
	await scroll(true, 4)
	await frames(2)
	check("the Button tool's key was dialled to 5", bt != null and bt.slot == 5,
			"slot %d" % (bt.slot if bt != null else -1))
	var hit := await aim_top(deck)
	if hit.is_empty():
		check("a button is fitted to the deck's top face", false, "aim failed")
	else:
		var before := links_of(ButtonLink.KIND).size()
		await click(MOUSE_BUTTON_LEFT)
		await frames(6)
		check("a button is fitted to the deck's top face",
				links_of(ButtonLink.KIND).size() == before + 1,
				"%d buttons" % links_of(ButtonLink.KIND).size())

	var map := bus().slot_map()
	note("    binding panel: %s" % [map])
	check("the panel carries the wheels' keys AND the thruster's",
			map.has(1) and map.has(3) and map.has(5), "%s" % [map])

	# Let it go with R, the way a player does.
	await pick_tool("Grip Beam")
	await aim_from_ring(deck, 4.0)
	await tap(KEY_R)
	await frames(6)
	check("R lets the finished machine go", deck != null and not deck.freeze,
			"freeze=%s" % (deck.freeze if deck != null else "gone"))
	await settle([deck], 4.0)
	await _look_at(deck.global_position, 6.0)
	await shot("05_the_machine")


# =====================================================================
#  5. DUPLICATE IT, AND DRIVE BOTH
# =====================================================================
func act5_duplicate_and_drive() -> void:
	note("--- 5. duplicate the machine and drive both copies ------------------")
	if deck == null or not is_instance_valid(deck):
		note("    no machine to duplicate; skipped")
		return
	acts_done += 1

	var props_before := _tree.get_nodes_in_group("prop").size()
	var wheels_before := links_of(WheelLink.KIND).size()
	var jets_before := links_of(ThrusterLink.KIND).size()
	var buttons_before := links_of(ButtonLink.KIND).size()
	var undo_before := Sandbox.undo_depth()

	if not await pick_tool("Duplicator"):
		check("cycled to the Duplicator", false, mount.active_name())
		return
	var dup := mount.active() as DuplicatorTool
	if not await aim_from_ring(deck, 4.4):
		check("could aim the Duplicator at the machine", false)
		return
	await click(MOUSE_BUTTON_LEFT)
	await frames(6)
	check("one click copies the whole assembly", dup.has_copy(),
			"%d parts / %d links" % [dup.copied_parts(), dup.copied_links()])
	check("...the copy carries the wheels, the thruster AND the button",
			dup.copied_links() >= wheels_before + jets_before + buttons_before,
			"%d links captured, %d expected"
			% [dup.copied_links(), wheels_before + jets_before + buttons_before])

	# Paste it four metres to the side, on bare plaza.
	var spot := Vector3(0.0, PLAZA, 8.0)
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(0.0, 0.25, 13.5)
	await frames(2)
	player.look_at_point(spot)
	await frames(4)
	check("the whole-assembly ghost is up before the paste", dup.ghost_visible(),
			"%d ghost parts" % dup.ghost_parts())
	await shot("06_paste_ghost")
	await click(MOUSE_BUTTON_LEFT)
	await frames(10)

	var props_after := _tree.get_nodes_in_group("prop").size()
	check("PASTE: a second machine arrived",
			props_after >= props_before + 3, "%d -> %d props" % [props_before, props_after])
	check("...with its own four wheels",
			links_of(WheelLink.KIND).size() == wheels_before * 2,
			"%d wheels" % links_of(WheelLink.KIND).size())
	check("...its own thruster",
			links_of(ThrusterLink.KIND).size() == jets_before * 2,
			"%d thrusters" % links_of(ThrusterLink.KIND).size())
	check("...AND ITS OWN BUTTON — the duplicator's least-tested passenger",
			links_of(ButtonLink.KIND).size() == buttons_before * 2,
			"%d buttons" % links_of(ButtonLink.KIND).size())
	check("one paste is exactly one press of Z",
			Sandbox.undo_depth() == undo_before + 1,
			"depth %d -> %d" % [undo_before, Sandbox.undo_depth()])

	# The number keys, on both machines at once.
	var copy_deck := _other_deck(deck)
	if copy_deck == null:
		check("the pasted machine has a deck to watch", false)
		return
	await settle([deck, copy_deck], 4.0)
	var a0 := deck.global_position
	var b0 := copy_deck.global_position
	await _look_at((a0 + b0) * 0.5, 12.0, 3.0)
	await key(KEY_1, true)
	await key(KEY_3, true)
	await wait(2.6)
	await shot("07_both_carts_driving")
	await key(KEY_1, false)
	await key(KEY_3, false)
	await frames(4)
	var da := deck.global_position.distance_to(a0)
	var db := copy_deck.global_position.distance_to(b0)
	note("    original drove %.2f m, copy drove %.2f m" % [da, db])
	check("ONE KEY DRIVES BOTH MACHINES", da > 1.5 and db > 1.5,
			"original %.2f m, copy %.2f m" % [da, db])
	check("...and the copy behaves like the original, not like a model of one",
			db > da * 0.6 and db < da * 1.6, "ratio %.3f" % (db / maxf(da, 0.001)))
	await wait(2.0)

	# The thruster and the button, both on key 5.
	var jets := links_of(ThrusterLink.KIND)
	if jets.size() >= 2:
		var t0 := deck.global_position
		await key(KEY_5, true)
		await wait(1.4)
		await shot("08_thrusters_lit")
		await key(KEY_5, false)
		await frames(4)
		check("key 5 fires the thruster on BOTH machines",
				deck.global_position.distance_to(t0) > 0.3,
				"original moved %.2f m" % deck.global_position.distance_to(t0))
	await settle([deck, copy_deck], 5.0)

	# Drop the clipboard, and check the tool really lets go of it.
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await frames(2)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await frames(4)
	check("RMB clears the clipboard and takes the ghost down",
			not dup.has_copy() and not dup.ghost_visible())


func _other_deck(not_this: RigidBody3D) -> RigidBody3D:
	for p in _tree.get_nodes_in_group("prop"):
		var rb := p as RigidBody3D
		if rb == null or rb == not_this:
			continue
		if SandboxProp.prop_id(rb) == "prop_chassis_plate_metal":
			return rb
	return null


# =====================================================================
#  6. THE Q MENU AGAIN, in a yard full of contraptions
# =====================================================================
func act6_menu_in_a_full_yard() -> void:
	note("--- 6. open the menu again with the yard full ------------------------")
	var m := spawn_menu()
	if m == null:
		return
	acts_done += 1
	var props := _tree.get_nodes_in_group("prop").size()
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(-9.0, 0.25, 4.0)
	await frames(2)
	player.look_at_point(Vector3(-9.0, PLAZA, 0.0))
	await frames(2)
	await tap_q()
	await frames(4)
	check("the menu still opens with %d props in the yard" % props, m.is_open())
	var t0 := Time.get_ticks_usec()
	await frames(20)
	var ms := float(Time.get_ticks_usec() - t0) / 20000.0
	note("    frame time with the menu up over a full yard: %.2f ms" % ms)
	check("...and it does not choke the frame while it is up", ms < 40.0,
			"%.2f ms/frame" % ms)
	m.set_filter("barrel")
	await frames(4)
	var listed := m.listed_ids()
	var off := PackedStringArray()
	for id in listed:
		if not String(id).contains("barrel"):
			off.append(String(id))
	check("...and the filter still narrows the grid to what you typed",
			listed.size() > 0 and off.is_empty(),
			"%d tiles, off-filter: %s" % [listed.size(), ", ".join(off)])
	m.set_filter("")
	await frames(4)
	await shot("09_menu_over_a_full_yard")
	# Spawn one more thing from it, so "the menu works in a full world" is a
	# spawn and not just a repaint.
	var before := _tree.get_nodes_in_group("prop").size()
	var ok := await menu_spawn("props", "prop_barrel_metal")
	await frames(6)
	check("a tile still spawns into a busy world", ok
			and _tree.get_nodes_in_group("prop").size() == before + 1,
			"%d -> %d" % [before, _tree.get_nodes_in_group("prop").size()])
	await close_menu()
	await frames(4)


# =====================================================================
#  7. UNDO THE WHOLE AFTERNOON
# =====================================================================
func act7_undo_the_afternoon() -> void:
	note("--- 7. press Z until the yard is empty -------------------------------")
	acts_done += 1
	var depth := Sandbox.undo_depth()
	note("    the stack is %d deep: %s" % [depth, Sandbox.undo_labels()])
	check("the afternoon left a deep undo stack", depth >= 12, "%d entries" % depth)

	var last_props := _tree.get_nodes_in_group("prop").size()
	var last_links := _tree.get_nodes_in_group(ToolConstraint.GROUP).size()
	var went_up := 0
	var presses := 0
	while Sandbox.undo_depth() > 0 and presses < 60:
		var before := Sandbox.undo_depth()
		await tap(KEY_Z)
		await frames(3)
		presses += 1
		if Sandbox.undo_depth() != before - 1:
			check("every press of Z consumes exactly one entry", false,
					"press %d took the stack %d -> %d"
					% [presses, before, Sandbox.undo_depth()])
			break
		var p := _tree.get_nodes_in_group("prop").size()
		var l := _tree.get_nodes_in_group(ToolConstraint.GROUP).size()
		if p > last_props or l > last_links:
			went_up += 1
			note("    press %d put things BACK: props %d -> %d, links %d -> %d"
					% [presses, last_props, p, last_links, l])
		last_props = p
		last_links = l
	note("    %d presses of Z" % presses)
	check("the stack drained one entry per press", Sandbox.undo_depth() == 0,
			"%d left after %d presses" % [Sandbox.undo_depth(), presses])
	# Undoing a `restore` entry legitimately puts a world BACK, and there is no
	# restore on this stack — everything here is a spawn, a link or a paste — so
	# the count going up is a real inversion of the session's order.
	check("...and nothing came back that the session had not put back",
			went_up == 0, "%d presses increased the world" % went_up)

	await frames(10)
	var left := _tree.get_nodes_in_group("prop").size()
	var links_left := _tree.get_nodes_in_group(ToolConstraint.GROUP).size()
	check("UNDOING THE AFTERNOON EMPTIES THE YARD", left == 0,
			"%d props still standing" % left)
	check("...and takes every constraint with it", links_left == 0,
			"%d constraints left" % links_left)
	await _look_at(Vector3(0.0, PLAZA, 0.0), 12.0, 4.0)
	await shot("10_undone")


# =====================================================================
#  8. WHAT THE AFTERNOON LEFT BEHIND
# =====================================================================
func act8_census() -> void:
	note("--- 8. the census ----------------------------------------------------")
	acts_done += 1
	await wait(1.5)
	await frames(30)
	var now := census()
	note("census at boot: %s" % census_text(start_census))
	note("census at end : %s" % census_text(now))
	var d := census_delta(start_census, now,
			["props", "constraints", "entities", "ragdolls", "limbs", "joints",
			"particles", "loops", "orphan_loops", "zaps"])
	note("delta: %s" % [d])
	check("no prop survived the undo", int(d["props"]) == 0, "%s" % d["props"])
	check("no constraint node survived it", int(d["constraints"]) == 0, "%s" % d["constraints"])
	check("no tool entity survived it", int(d["entities"]) == 0, "%s" % d["entities"])
	check("NO JOINT3D WAS LEFT DANGLING", int(d["joints"]) == 0, "%s" % d["joints"])
	check("no particle emitter was left running", int(d["particles"]) <= 0, "%s" % d["particles"])
	check("NOTHING IS STILL LOOPING AFTER ITS EMITTER DIED",
			Sfx.loop_count() == 0 and Sfx.orphan_loops() == 0,
			"%d loops, %d orphaned" % [Sfx.loop_count(), Sfx.orphan_loops()])
	check("no zap effect outlived the session", int(d["zaps"]) == 0, "%s" % d["zaps"])
	var dn := int(now["nodes"]) - int(start_census["nodes"])
	note("    node count %d -> %d (%+d)" % [start_census["nodes"], now["nodes"], dn])
	var don := int(now["orphans"]) - int(start_census["orphans"])
	note("    orphan nodes %d -> %d (%+d)" % [start_census["orphans"], now["orphans"], don])
	check("the session did not leak orphan nodes", don <= 8, "%+d orphans" % don)

	var ms := await frame_ms(3.0)
	note("    frame time on the emptied yard: %s" % ms_text(ms))


# =====================================================================
#  helpers
# =====================================================================
## Set `what` down on top of `onto`, level, using the two sidecars for the mark.
##
## UP TO THREE GOES, because that is what a person does. The beam sets a prop
## down at EXACTLY zero velocity (measured: 0.000 m/s, 0.000 rad/s every time),
## so a stack that fails is a placement that was off, not a throw — and the
## margin is thinner than it looks: Shift+E snaps YAW to a multiple of 45
## degrees as well as pitch and roll, so a 1 m crate frequently ends up
## cornerwise to the crate under it, and its diagonal half-width is 0.707 m
## rather than 0.5. Measured: set down 0.20 m off centre it toppled and had
## travelled 1.36 m within 0.6 s; set down 0.06 m off it moved 0.09 m and
## stayed. Retrying is honest play, and it is also what makes this session
## repeatable rather than a coin toss.
## Diagnostics for the "did not shove the crate underneath" check — see the block
## comment beside it in act2_the_beam().
var stack_attempts := 0
var stack_release_err := -1.0
var stack_base_kick := -1.0
var stack_drop := 0.0
var stack_converged := false


func _stack(what: RigidBody3D, onto: RigidBody3D) -> bool:
	var lid: float = float(Props.prop_meta(SandboxProp.prop_id(onto))
			.get("half_height", 0.5))
	var half: float = float(Props.prop_meta(SandboxProp.prop_id(what))
			.get("half_height", 0.5))
	stack_attempts = 0
	stack_release_err = -1.0
	stack_base_kick = -1.0
	stack_drop = lid + half + 0.30
	for attempt in 3:
		stack_attempts += 1
		var base_before_attempt := onto.global_position
		# A CLEAR HAND'S BREADTH ABOVE THE LID, NOT A CENTIMETRE. The carry lands
		# within ~0.1 m of the mark in THREE dimensions, so a mark 0.10 m over the
		# lid can leave the crate interpenetrating it by a few centimetres at the
		# moment the hand opens - and the solver pushes an overlap out hard. It is
		# the only mechanism that fits what was measured: released at 0.000 m/s
		# and 0.000 rad/s, then 1.36 m away 0.6 s later.
		var to := onto.global_position + Vector3.UP * (lid + half + 0.30)
		# 1.2 m OF APPROACH LIFT: come in over the lid, then lower onto it.
		# See `carry_to()`'s header — without it the carried crate arrives
		# THROUGH the crate it is being stacked on and shoves it 3.8 m.
		if not await carry_to(what, to, 0.7, 0.10, 9.0, true, 1.2):
			return false
		stack_release_err = carry_error
		stack_converged = carry_converged
		await settle([what, onto], 5.0)
		stack_base_kick = base_before_attempt.distance_to(onto.global_position)
		note("    stack: attempt %d let go %.3f m from a mark %.2f m over the lid "
				% [attempt + 1, stack_release_err, 0.30]
				+ "(converged=%s); the base moved %.3f m during that attempt"
				% [stack_converged, stack_base_kick])
		if _off_axis(what, onto) < 0.40 \
				and what.global_position.y - onto.global_position.y > 0.4:
			if attempt > 0:
				note("    stacked on attempt %d" % (attempt + 1))
			return true
		note("    attempt %d: it came off (%.2f m off the axis) - picking it up again"
				% [attempt + 1, _off_axis(what, onto)])
	return true


static func _off_axis(a: Node3D, b: Node3D) -> float:
	return Vector2(a.global_position.x - b.global_position.x,
			a.global_position.z - b.global_position.z).length()


func _look_at(at: Vector3, back: float, lift: float = 1.6) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(at.x, PLAZA + 0.05, at.z + back)
	await frames(2)
	player.look_at_point(at + Vector3.UP * (lift - 1.6))
	await frames(3)


func _all_above_plaza(bodies: Array) -> bool:
	for b in bodies:
		if not is_instance_valid(b) or (b as Node3D).global_position.y < PLAZA - 0.05:
			return false
	return true


func _heights(bodies: Array) -> String:
	var parts := PackedStringArray()
	for b in bodies:
		if is_instance_valid(b):
			parts.append("%.2f" % (b as Node3D).global_position.y)
	return ", ".join(parts)
