extends FreeplayScenario

## FREE PLAY, SESSION B — "the wrecking yard".
##
## The living half of the game, played in one sitting, crossing the seams no
## feature test crosses:
##
##   1. populate the yard off the Q menu: a ragdoll, a civilian, a drone and all
##      four entities
##   2. grab a WALKING civilian out of its stride with the Grip Beam
##   3. repaint a crate from the C menu, then save / cleanup / load and see
##      whether the paint, the population and the entities all come back
##   4. blow a welded stack, a ragdoll and a civilian up with one charge
##   5. put something in the pond
##   6. cleanup with the whole population still moving, then Z it back
##   7. census
##
## Every act is guarded: a failure reports itself and the session goes on.

const PLAZA := 0.2
const SLOT := "freeplay_yard"

var start_census: Dictionary = {}
var rag: Ragdoll
var civ: Civilian
var drone_body: RigidBody3D
var painted: RigidBody3D
var ents: Dictionary = {}          ## id -> body


func menu_panel() -> ContextMenu:
	return Sandbox.context_menu()


func run() -> void:
	await boot()
	start_census = census()
	note("census at boot: %s" % census_text(start_census))
	await act1_populate()
	await act2_beam_a_walking_civilian()
	await act3_paint_save_clear_load()
	await act4_blow_it_all_up()
	await act5_the_pond()
	await act6_cleanup_the_living()
	await act7_census()
	note("freeplay_session_b complete")


# =====================================================================
#  1. POPULATE THE YARD, ALL OF IT OFF THE Q MENU
# =====================================================================
func act1_populate() -> void:
	note("--- 1. a ragdoll, a civilian, a drone and every entity ---------------")
	var m := spawn_menu()
	if not check("the spawn menu is in the game", m != null):
		return

	rag = await _menu_thing("ragdolls", "ragdoll_%s" % Ragdoll.outfits()[0],
			Vector3(-4.0, 0.25, -14.0), Vector3(-4.0, PLAZA, -18.0)) as Ragdoll
	check("a RAGDOLL came out of the menu", rag != null and rag.limbs().size() == 11,
			"%d limbs" % (rag.limbs().size() if rag != null else 0))

	var c := await _menu_thing("npcs", "npc_civilian",
			Vector3(4.0, 0.25, -14.0), Vector3(4.0, PLAZA, -18.0))
	civ = c as Civilian
	check("a CIVILIAN came out of the menu", civ != null,
			"got %s" % c)
	var d := await _menu_thing("npcs", "npc_drone",
			Vector3(10.0, 0.25, -14.0), Vector3(10.0, PLAZA, -18.0))
	drone_body = d as RigidBody3D
	check("a DRONE came out of the menu", drone_body != null
			and Drone.brain_of(drone_body) != null, "got %s" % d)

	var x := -12.0
	for entry in SandboxEntity.IDS:
		var id := String(entry)
		var body := await _menu_thing("entities", id,
				Vector3(x, 0.25, -10.0), Vector3(x, PLAZA, -14.0))
		if body != null:
			ents[id] = body
		x += 4.5
	# COUNTED AGAINST THE LIVE LIST, not against a 4 typed in here: the vehicle
	# wave put `ent_buggy` on the tab and this loop already walks
	# `SandboxEntity.IDS`, so the two halves of the claim now come from the same
	# place and a wave that adds a sixth entity does not have to edit this line.
	check("every entity on the tab came out of the menu",
			ents.size() == SandboxEntity.IDS.size(),
			"%d of %d: %s" % [ents.size(), SandboxEntity.IDS.size(), ents.keys()])
	await close_menu()
	await frames(6)

	# One press of Z per thing, and no more. Every one of these is a different
	# undo ACT under the hood (`spawn`, `spawn_rag`), which is exactly the kind
	# of difference that makes one of them quietly not record at all.
	note("    the stack is now: %s" % [Sandbox.undo_labels()])
	check("the whole population is on the undo stack",
			Sandbox.undo_depth() >= 7, "depth %d" % Sandbox.undo_depth())

	await _look_at(Vector3(0.0, 1.0, -16.0), 12.0)
	await frames(30)
	await shot("01_the_population")


func _menu_thing(tab: String, id: String, stand: Vector3, aim: Vector3) -> Node:
	player.velocity = Vector3.ZERO
	player.global_position = stand
	await frames(2)
	player.look_at_point(aim)
	await frames(2)
	var props_before := _tree.get_nodes_in_group("prop").size()
	var rags_before := _tree.get_nodes_in_group(Ragdoll.GROUP).size()
	if not await menu_spawn(tab, id):
		note("    could not reach the %s tile on the %s tab" % [id, tab])
		return null
	await frames(6)
	var rags := _tree.get_nodes_in_group(Ragdoll.GROUP)
	if rags.size() == rags_before + 1:
		return rags[rags.size() - 1]
	var props := _tree.get_nodes_in_group("prop")
	if props.size() == props_before + 1:
		return props[props.size() - 1]
	note("    clicking %s changed nothing" % id)
	return null


# =====================================================================
#  2. THE BEAM VS A CIVILIAN MID-STRIDE
# =====================================================================
## The Grip Beam and the walk cycle have never met. A civilian's eleven bodies
## are KINEMATIC while it is alive, i.e. infinite mass to the solver, so a beam
## that latched onto one and hauled would either do nothing or drag the whole
## rig through the world. `Civilian.go_limp()` is the hand-over, and the
## question is whether the beam triggers it and whether the rig survives.
func act2_beam_a_walking_civilian() -> void:
	note("--- 2. grab a walking civilian out of its stride ---------------------")
	if civ == null or not is_instance_valid(civ):
		note("    no civilian; skipped")
		return
	# Let it get going first: grabbing a rig on its spawn frame is not "mid-walk".
	var t := 0.0
	while t < 4.0 and civ.speed() < 0.6:
		await frames(6)
		t += 0.1
	note("    it is in state '%s', doing %.2f m/s" % [civ.state_name(), civ.speed()])
	var walking := civ.speed() > 0.3
	check("the civilian is actually walking before we grab it", walking,
			"%.2f m/s in state %s" % [civ.speed(), civ.state_name()])

	await pick_tool("Grip Beam")
	var torso := civ.limb("torso")
	if torso == null:
		torso = civ.limbs()[0]
	var got := false
	# Walk viewpoints until the crosshair is demonstrably on a limb, the same
	# trick every ragdoll scenario uses — where a moving rig's arm is on any
	# given frame is the solver's business, not the test's.
	for i in 20:
		var a := TAU * float(i) / 20.0
		var c := civ.centre()
		player.velocity = Vector3.ZERO
		player.global_position = Vector3(c.x + cos(a) * 2.8, PLAZA + 0.05,
				c.z + sin(a) * 2.8)
		await frames(2)
		player.look_at_point(c)
		await frames(2)
		var hit := mount.aim()
		if hit.is_empty():
			continue
		var body := SandboxTool.body_of_collider(hit.get("collider"))
		if body is PhysicalBone3D and Ragdoll.of_limb(body) == civ:
			await mouse_button(MOUSE_BUTTON_LEFT, true)
			await frames(6)
			got = beam.held_body() != null
			break
	check("THE BEAM CAN LATCH ONTO A CIVILIAN MID-WALK", got,
			"held=%s" % beam.held_body())
	if not got:
		return
	check("...and being grabbed hands the rig to the solver", civ.is_limp(),
			"state %s" % civ.state_name())
	await shot("02_civilian_on_the_beam")

	# Haul it around, then drop it.
	var c2 := civ.centre()
	for i in 60:
		player.look_at_point(c2 + Vector3(0.0, 2.2, 0.0))
		await _tree.process_frame
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(6)
	var settled := await civ.settled(_tree, 12.0)
	var gap := civ.worst_joint_gap()
	note("    settled=%s, worst joint gap %s at %.4f m, state '%s', health %.0f"
			% [settled, gap["bone"], gap["gap"], civ.state_name(), civ.health])
	check("...and the rig is still in one piece after being hauled and dropped",
			float(gap["gap"]) < 0.05, "%s at %.4f m" % [gap["bone"], gap["gap"]])
	check("...and nothing about it went NaN", civ.all_finite())
	# IT MUST NOT STAY A HEAP FOREVER IF IT IS STILL ALIVE. "Knocked down and
	# gets up" is the whole of what makes a civilian a character rather than a
	# prop shaped like one, and it is the state machine's most obvious way to
	# get stuck: `limp` -> `getup` needs the rig to go calm, and a rig the beam
	# left resting on its own arm may never do so.
	var t2 := 0.0
	while t2 < 14.0 and civ.state_name() == "limp" and civ.is_alive():
		await frames(12)
		t2 += 0.2
	note("    %.1f s after being dropped it is '%s' (alive=%s, downed %d times)"
			% [t2, civ.state_name(), civ.is_alive(), civ.times_downed()])
	check("...and it does not lie there limp forever: it gets up, or it is dead",
			not civ.is_alive() or civ.state_name() != "limp",
			"state '%s' after %.1f s, alive=%s"
			% [civ.state_name(), t2, civ.is_alive()])
	await shot("03_civilian_after")


# =====================================================================
#  3. PAINT IT, SAVE IT, CLEAR IT, LOAD IT
# =====================================================================
func act3_paint_save_clear_load() -> void:
	note("--- 3. the C menu, then save / cleanup / load -------------------------")
	painted = await place("prop_crate_wood", -2.0, 2.0)
	await frames(4)
	var mass0 := painted.mass
	if not await aim_from_ring(painted, 3.6):
		check("the crosshair is on the crate", false)
		return
	await tap(KEY_C)
	await frames(6)
	var panel := menu_panel()
	if not check("C opens the context menu on the crate",
			panel.is_open() and panel.target() == painted, "%s" % panel.target()):
		return
	check("clicked a colour swatch", await click_item("tint_1"))
	check("clicked the material control", await click_item("mat_next"))
	await frames(4)
	var tint := SandboxProp.tint_of(painted)
	var kind := SandboxProp.kind_of(painted)
	var mass1 := painted.mass
	note("    the crate is now %s %s, %.1f kg (was %.1f kg wood)"
			% [tint, kind, mass1, mass0])
	check("the C menu really repainted it", tint != "", "tint '%s'" % tint)
	check("...and a material change moved the MASS with it (hard rule 5)",
			absf(mass1 - mass0) > 1.0, "%.1f -> %.1f kg" % [mass0, mass1])
	await tap(KEY_C)
	await frames(6)
	check("the panel closes again", not panel.is_open())
	await shot("04_painted")

	# --- the round trip ---
	var props_before := _tree.get_nodes_in_group("prop").size()
	var rags_before := _tree.get_nodes_in_group(Ragdoll.GROUP).size()
	var civs_before := _tree.get_nodes_in_group(Civilian.CIVILIAN_GROUP).size()
	var drones_before := Drone.all(_tree).size()
	var ents_before := SandboxEntity.all(_tree).size()
	note("    before the save: %d props, %d ragdolls, %d civilians, %d drones, %d entities"
			% [props_before, rags_before, civs_before, drones_before, ents_before])
	check("the yard saved", Sandbox.save_slot(SLOT))
	await do_cleanup()
	await frames(10)
	check("cleanup emptied it", _tree.get_nodes_in_group("prop").is_empty()
			and _tree.get_nodes_in_group(Ragdoll.GROUP).is_empty(),
			"%d props, %d rags" % [_tree.get_nodes_in_group("prop").size(),
					_tree.get_nodes_in_group(Ragdoll.GROUP).size()])
	check("...and nothing kept looping through it",
			Sfx.loop_count() == 0 and Sfx.orphan_loops() == 0,
			"%d loops" % Sfx.loop_count())
	check("the slot loaded back", Sandbox.load_slot(SLOT))
	await frames(20)
	await wait(0.6)

	var props_after := _tree.get_nodes_in_group("prop").size()
	var rags_after := _tree.get_nodes_in_group(Ragdoll.GROUP).size()
	var civs_after := _tree.get_nodes_in_group(Civilian.CIVILIAN_GROUP).size()
	var drones_after := Drone.all(_tree).size()
	var ents_after := SandboxEntity.all(_tree).size()
	note("    after the load : %d props, %d ragdolls, %d civilians, %d drones, %d entities"
			% [props_after, rags_after, civs_after, drones_after, ents_after])
	check("SAVE/LOAD CARRIES THE PROPS", props_after == props_before,
			"%d -> %d" % [props_before, props_after])
	check("SAVE/LOAD CARRIES THE RAGDOLLS", rags_after == rags_before,
			"%d -> %d" % [rags_before, rags_after])
	check("SAVE/LOAD CARRIES THE CIVILIANS", civs_after == civs_before,
			"%d -> %d" % [civs_before, civs_after])
	check("SAVE/LOAD CARRIES THE DRONES", drones_after == drones_before,
			"%d -> %d" % [drones_before, drones_after])
	check("SAVE/LOAD CARRIES THE FOUR ENTITIES", ents_after == ents_before,
			"%d -> %d" % [ents_before, ents_after])

	# The paint has to come back on the SAME crate, found by its prop id.
	var back: RigidBody3D = null
	for p in _tree.get_nodes_in_group("prop"):
		var rb := p as RigidBody3D
		if rb != null and SandboxProp.prop_id(rb) == "prop_crate_wood":
			back = rb
			break
	if check("the painted crate is back in the yard", back != null):
		note("    it came back %s %s at %.1f kg"
				% [SandboxProp.tint_of(back), SandboxProp.kind_of(back), back.mass])
		check("THE PAINT SURVIVED THE ROUND TRIP",
				SandboxProp.tint_of(back) == tint, "%s vs %s"
				% [SandboxProp.tint_of(back), tint])
		check("...so did the material", SandboxProp.kind_of(back) == kind,
				"%s vs %s" % [SandboxProp.kind_of(back), kind])
		check("...and so did the mass it implies",
				absf(back.mass - mass1) < 0.5, "%.1f vs %.1f" % [back.mass, mass1])
		painted = back

	# A loaded lamp must still be a lamp, not a lamp-shaped rock. COUNTED AGAINST
	# WHAT WENT IN, not against what came out: `SandboxEntity.all()` returning
	# nothing at all made the first version of this check pass vacuously on
	# exactly the run that found the bug.
	var with_logic := 0
	for e in SandboxEntity.all(_tree):
		if SandboxEntity.logic(e) != null:
			with_logic += 1
	check("EVERY LOADED ENTITY STILL HAS ITS BEHAVIOUR",
			with_logic == ents_before and ents_before > 0,
			"%d of the %d that were saved have a logic node"
			% [with_logic, ents_before])
	# ...and the NPCs must still be thinking.
	var thinking := 0
	for dd in Drone.all(_tree):
		if Drone.brain_of(dd) != null:
			thinking += 1
	check("every loaded drone still has its brain", thinking == drones_after,
			"%d of %d" % [thinking, drones_after])
	await _look_at(Vector3(0.0, 1.0, -12.0), 14.0)
	await frames(20)
	await shot("05_after_the_round_trip")

	# Re-latch the handles the rest of the session uses.
	var rl := _tree.get_nodes_in_group(Ragdoll.GROUP)
	rag = rl[0] as Ragdoll if not rl.is_empty() else null
	var cl := _tree.get_nodes_in_group(Civilian.CIVILIAN_GROUP)
	civ = cl[0] as Civilian if not cl.is_empty() else null
	var dl := Drone.all(_tree)
	drone_body = dl[0] as RigidBody3D if not dl.is_empty() else null


# =====================================================================
#  4. ONE CHARGE, A WELDED STACK, A RAGDOLL AND A CIVILIAN
# =====================================================================
func act4_blow_it_all_up() -> void:
	note("--- 4. dynamite x welds x a ragdoll x a civilian ---------------------")
	# A welded stack of three, on bare plaza, well away from the population's
	# spawn so the only thing that reaches them is the blast.
	var a := await place("prop_crate_wood", 14.0, 4.0)
	var b := await place("prop_crate_wood", 15.2, 4.0)
	var c := await place("prop_crate_wood", 16.4, 4.0)
	if not await pick_tool("Weld"):
		return
	var w1 := await weld_two(a, b)
	var w2 := await weld_two(b, c)
	check("a three-crate stack is welded up", w1 and w2,
			"%d welds" % constraints_of("weld"))

	# A ragdoll and a civilian standing in the blast.
	var victim := Ragdoll.spawn(Transform3D(Basis.IDENTITY, Vector3(17.6, PLAZA, 4.0)))
	var bystander := Civilian.create(Transform3D(Basis.IDENTITY,
			Vector3(13.0, PLAZA + 0.9, 6.0)))
	await frames(20)
	check("there is a ragdoll and a civilian in the blast radius",
			victim != null and bystander != null)

	if not await pick_tool("Dynamite"):
		return
	var planted := await click_prop(b, 4.4)
	check("a charge is planted on the middle crate", planted
			and links_of(DynamiteLink.KIND).size() == 1,
			"%d charges" % links_of(DynamiteLink.KIND).size())
	await _look_at(Vector3(15.2, 1.0, 4.5), 11.0)
	await frames(10)
	await shot("06_armed")

	var welds_before := constraints_of("weld")
	var pa := a.global_position
	# RMB blows every armed charge — the gesture that does not need a spare key.
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await frames(2)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await frames(6)
	await shot("07_detonation")
	await wait(2.0)

	check("THE BLAST BROKE THE WELDS IT WAS INSIDE",
			constraints_of("weld") < welds_before,
			"%d welds -> %d" % [welds_before, constraints_of("weld")])
	check("...and threw the crates", a.global_position.distance_to(pa) > 1.0,
			"%.2f m" % a.global_position.distance_to(pa))
	check("...and the charge consumed itself",
			links_of(DynamiteLink.KIND).is_empty(),
			"%d charges left" % links_of(DynamiteLink.KIND).size())

	if victim != null and is_instance_valid(victim):
		await victim.settled(_tree, 12.0)
		var g := victim.worst_joint_gap()
		note("    the ragdoll's worst joint gap after the blast: %s at %.4f m"
				% [g["bone"], g["gap"]])
		check("THE RAGDOLL WAS THROWN AND DID NOT COME APART",
				float(g["gap"]) < 0.06 and victim.all_finite(),
				"%s at %.4f m" % [g["bone"], g["gap"]])
	if bystander != null and is_instance_valid(bystander):
		await bystander.settled(_tree, 12.0)
		var g2 := bystander.worst_joint_gap()
		note("    the civilian: state '%s', alive=%s, downed %d, worst gap %.4f m"
				% [bystander.state_name(), bystander.is_alive(),
						bystander.times_downed(), g2["gap"]])
		check("THE CIVILIAN WAS KNOCKED DOWN BY IT",
				bystander.times_downed() > 0 or not bystander.is_alive(),
				"downed %d, alive %s"
				% [bystander.times_downed(), bystander.is_alive()])
		check("...and it did not come apart either",
				float(g2["gap"]) < 0.08 and bystander.all_finite(),
				"%.4f m" % g2["gap"])
	await _look_at(Vector3(15.5, 1.0, 4.5), 12.0)
	await frames(20)
	await shot("08_after_the_blast")
	check("nothing is still looping after the bang",
			Sfx.orphan_loops() == 0, "%d orphaned" % Sfx.orphan_loops())

	# Every one of those acts has to be undoable, in order.
	var depth := Sandbox.undo_depth()
	note("    the stack is %d deep after the demolition" % depth)
	check("the demolition is on the stack", depth >= 5, "%d" % depth)


# =====================================================================
#  5. THE POND
# =====================================================================
func act5_the_pond() -> void:
	note("--- 5. put something in the pond -------------------------------------")
	var here := Vector3(Yard.POND_CX, 6.0, Yard.POND_CZ)
	var crate := Props.spawn("prop_crate_metal", Transform3D(Basis.IDENTITY, here))
	await frames(4)
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(Yard.POND_CX + 12.0, 1.6, Yard.POND_CZ + 12.0)
	await frames(2)
	player.look_at_point(here)
	await frames(2)
	var events_before := Sfx.events().size()
	await wait(3.0)
	await settle([crate], 8.0)
	var y := crate.global_position.y
	note("    the crate came to rest at y = %.3f; the water surface is %.2f, "
			% [y, Yard.POND_WATER_Y] + "the bed is %.2f"
			% (Yard.POND_WATER_Y - 1.2))
	check("THE POND IS SHALLOW ENOUGH TO GET IT BACK (§6)",
			y < Yard.POND_WATER_Y and y > Yard.POND_WATER_Y - 2.0,
			"y=%.3f" % y)
	await shot("09_in_the_pond")
	# §5 asks for "props splash (particles + sound) on entry". Reported rather
	# than asserted: it is another wave's hole and NOTES already carries it.
	var splashed := false
	for e in Sfx.events():
		if String((e as Dictionary).get("key", "")).contains("splash"):
			splashed = true
	note("    a splash voice was played on entry: %s (%d audio events since)"
			% [splashed, Sfx.events().size() - events_before])

	# And it can be fished out with the beam, which is what "not lost" means.
	await pick_tool("Grip Beam")
	var fished := await aim_from_ring(crate, 4.0)
	if fished:
		await mouse_button(MOUSE_BUTTON_LEFT, true)
		await frames(8)
		fished = beam.held_body() == crate
		var lift := crate.global_position + Vector3.UP * 2.5
		for i in 40:
			player.look_at_point(lift)
			await _tree.process_frame
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await frames(4)
	check("A SUNK PROP CAN BE FISHED BACK OUT WITH THE BEAM", fished,
			"held=%s" % beam.held_body())
	await frames(10)
	await shot("10_fished_out")


# =====================================================================
#  6. CLEANUP, WITH THE POPULATION STILL MOVING
# =====================================================================
func act6_cleanup_the_living() -> void:
	note("--- 6. X X with NPCs walking and a drone in the air ------------------")
	await _look_at(Vector3(0.0, 1.0, -12.0), 16.0)
	var before := census()
	note("    before: %s" % census_text(before))
	check("there is a population to clear",
			int(before["props"]) > 0 or int(before["ragdolls"]) > 0,
			"%s props, %s ragdolls" % [before["props"], before["ragdolls"]])
	await do_cleanup()
	await frames(20)
	await wait(0.8)
	await frames(20)
	var after := census()
	note("    after : %s" % census_text(after))
	check("CLEANUP TAKES THE PROPS", int(after["props"]) == 0, "%s" % after["props"])
	check("CLEANUP TAKES THE RAGDOLLS AND THE NPCs",
			int(after["ragdolls"]) == 0 and int(after["limbs"]) == 0,
			"%s rags, %s limbs" % [after["ragdolls"], after["limbs"]])
	check("...and the drones with them", Drone.all(_tree).is_empty(),
			"%d drones" % Drone.all(_tree).size())
	check("...and the entities", int(after["entities"]) == 0, "%s" % after["entities"])
	check("...and every constraint", int(after["constraints"]) == 0,
			"%s" % after["constraints"])
	check("NOTHING IS STILL LOOPING AFTER A CLEANUP OF THE WHOLE YARD",
			Sfx.loop_count() == 0 and Sfx.orphan_loops() == 0,
			"%d loops, %d orphaned" % [Sfx.loop_count(), Sfx.orphan_loops()])
	check("...and no Joint3D was left behind", int(after["joints"]) == 0,
			"%s" % after["joints"])
	await shot("11_cleared")

	# ...and Z puts the whole yard back, population included.
	await tap(KEY_Z)
	await frames(24)
	await wait(0.8)
	var back := census()
	note("    after Z: %s" % census_text(back))
	check("Z AFTER A CLEANUP PUTS THE PROPS BACK",
			int(back["props"]) == int(before["props"]),
			"%s -> %s" % [before["props"], back["props"]])
	check("...AND THE RAGDOLLS AND NPCs WITH THEM",
			int(back["ragdolls"]) == int(before["ragdolls"]),
			"%s -> %s" % [before["ragdolls"], back["ragdolls"]])
	await frames(20)
	await shot("12_restored")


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
	check("nothing of the session's own making survived the last cleanup",
			int(d["props"]) == 0 and int(d["ragdolls"]) == 0
					and int(d["limbs"]) == 0 and int(d["entities"]) == 0
					and int(d["constraints"]) == 0, "%s" % [d])
	check("NO JOINT3D LEAKED ACROSS THE WHOLE SESSION", int(d["joints"]) == 0,
			"%s" % d["joints"])
	check("no particle emitter leaked", int(d["particles"]) <= 0, "%s" % d["particles"])
	check("NOTHING IS LOOPING", Sfx.loop_count() == 0 and Sfx.orphan_loops() == 0,
			"%d / %d" % [Sfx.loop_count(), Sfx.orphan_loops()])
	var dn := int(now["nodes"]) - int(start_census["nodes"])
	note("    node count %d -> %d (%+d)" % [start_census["nodes"], now["nodes"], dn])
	var don := int(now["orphans"]) - int(start_census["orphans"])
	check("the session did not leak orphan nodes", don <= 8, "%+d" % don)
	var ms := await frame_ms(3.0)
	note("    frame time on the emptied yard: %s" % ms_text(ms))


# =====================================================================
#  helpers
# =====================================================================
## Click a row on the C panel at its real screen position, motion first.
func click_item(id: String) -> bool:
	var panel := menu_panel()
	var r := panel.item_screen_rect(id)
	if r.size.x <= 0.0:
		note("    no such row on the panel: %s (has %s)" % [id, panel.item_ids()])
		return false
	await click_at(r.position + r.size * 0.5)
	await frames(2)
	return true


func _look_at(at: Vector3, back: float) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(at.x, PLAZA + 1.4, at.z + back)
	await frames(2)
	player.look_at_point(at)
	await frames(3)
