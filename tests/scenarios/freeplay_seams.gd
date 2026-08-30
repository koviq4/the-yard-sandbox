extends FreeplayScenario

## FREE PLAY — THE SEAMS, made permanent.
##
## Every section here is a crossing between two systems that were built by
## different agents and never run against each other. They are in one file, and
## one Godot launch, on purpose: the cost of testing this game is per LAUNCH,
## not per check (NOTES.md).
##
##   A. the frozen state of a WELDED assembly    (Grip Beam x Weld)
##   B. the four Q-menu entities on the undo stack (spawn menu x undo x entities)
##   C. what an undone LOAD calls itself         (save/load x undo x the toasts)
##   D. cleanup with everything in flight        (cleanup x beam x thruster x audio)
##   E. latching onto a frozen prop              (Grip Beam x freeze)
##   F. a LOADED entity is still an entity       (save/load x undo x entities)
##   G. how long a detonation is VISIBLE for     (dynamite x the eye)
##   H. can you stack two crates at all?         (props x props)
##
## Each one states the behaviour a player should get, so reverting the fix that
## made it true fails the file.

const PLAZA := 0.2
const SLOT := "freeplay_probe"

var start_census: Dictionary = {}


func run() -> void:
	await boot()
	start_census = census()
	note("census at boot: %s" % census_text(start_census))
	await a_frozen_state_across_a_weld()
	await b_entities_are_undoable()
	await c_an_undone_load_names_its_slot()
	await d_cleanup_with_everything_in_flight()
	await e_latching_onto_a_frozen_prop()
	await f_a_loaded_entity_is_still_an_entity()
	await g_how_long_a_blast_is_visible()
	await h_can_you_stack_two_crates()
	await z_nothing_left_behind()
	note("freeplay_seams complete")


# =====================================================================
#  A. A WELDED ASSEMBLY HAS ONE FROZEN STATE, AND EVERY PART SHOWS IT
# =====================================================================
## Freeze two crates in mid-air with RMB (which is the gesture that gives them
## hard rule 6's sheen), weld them, then let the assembly go with R.
##
## A weld MERGES: one member becomes the root and is the only body the solver
## still simulates. So the assembly's frozen state lives on the root and there
## is no such thing as "the other crate is frozen but this one is not". R
## resolves through the ray to the root, so before this was fixed it thawed the
## root alone and every other member kept `gripbeam_frozen` AND kept wearing the
## cyan sheen — a machine you built, released and drove around still telling you
## half of it was frozen. Hard rule 6 is a rule about states being VISIBLE; a
## visible state that is not true breaks it just as hard.
func a_frozen_state_across_a_weld() -> void:
	note("--- A. Grip Beam x Weld: one assembly, one frozen state --------------")
	await clear_props()
	var a := await place("prop_crate_wood", -4.0, -4.0)
	var b := await place("prop_crate_wood", -4.0, -2.6)
	await pick_tool("Grip Beam")
	var fa := await beam_freeze(a, 1.3)
	var fb := await beam_freeze(b, 1.3)
	check("RMB froze both crates in the air", fa and fb,
			"a=%s b=%s" % [fa, fb])
	check("...and freezing through the beam leaves the sheen on them",
			state_overlays(a) > 0 and state_overlays(b) > 0,
			"overlays a=%d b=%d" % [state_overlays(a), state_overlays(b)])

	if not await pick_tool("Weld"):
		check("cycled to the Weld tool", false, mount.active_name())
		return
	var welded := await weld_two(a, b)
	check("the two frozen crates weld into one assembly", welded,
			"%d welds" % constraints_of("weld"))
	var members := weld_members(_tree, a)
	check("...and the weld group really is both of them", members.size() == 2,
			"%d members" % members.size())

	await pick_tool("Grip Beam")
	if not await aim_from_ring(a, 3.6):
		check("could aim at the welded assembly", false)
		return
	await tap(KEY_R)
	await frames(8)

	var still_frozen := PackedStringArray()
	var still_sheened := PackedStringArray()
	for mnode in members:
		var m := mnode as RigidBody3D
		if m == null or not is_instance_valid(m):
			continue
		if GripBeam.is_frozen(m):
			still_frozen.append(m.name)
		if state_overlays(m) > 0:
			still_sheened.append(m.name)
	check("R THAWS THE WHOLE WELDED ASSEMBLY, NOT JUST THE PART THE RAY HIT",
			still_frozen.is_empty(),
			"still flagged frozen: %s" % ", ".join(still_frozen))
	check("...and no member is left wearing the frozen sheen it no longer has",
			still_sheened.is_empty(),
			"still sheened: %s" % ", ".join(still_sheened))
	var root := WeldLink.root_of(a)
	check("...and the assembly really is loose again",
			root != null and not root.freeze, "root freeze=%s"
			% (root.freeze if root != null else "gone"))
	await _look_at(a.global_position, 4.0)
	await shot("A_thawed_assembly")

	# And the other direction: freezing any member freezes the assembly and
	# shows it on every part.
	if not await aim_from_ring(b, 3.6):
		return
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await frames(2)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(8)
	var lit := 0
	var flagged := 0
	for mnode in members:
		var m := mnode as RigidBody3D
		if m == null or not is_instance_valid(m):
			continue
		if GripBeam.is_frozen(m):
			flagged += 1
		if state_overlays(m) > 0:
			lit += 1
	check("FREEZING ONE MEMBER FREEZES THE WHOLE ASSEMBLY",
			flagged == members.size(), "%d of %d flagged" % [flagged, members.size()])
	check("...and every part of it shows the sheen", lit == members.size(),
			"%d of %d lit" % [lit, members.size()])
	await shot("A_frozen_assembly")
	await clear_props()


# =====================================================================
#  B. THE FOUR Q-MENU ENTITIES ARE ON THE UNDO STACK
# =====================================================================
## `Sandbox` records a spawn off `Props.spawned`, and `ToolEntity.spawn()` does
## not fire it — correct for a wheel or a thruster, which are undone through the
## LINK that owns them, and wrong for a radio you put down from the Q menu.
## Before this was fixed, spawning any of the four entities from the menu put
## NOTHING on the stack and Z did not take it back.
func b_entities_are_undoable() -> void:
	note("--- B. spawn menu x undo x entities ----------------------------------")
	await clear_props()
	await frames(4)
	var missing := PackedStringArray()
	var stuck := PackedStringArray()
	var x := -8.0
	for entry in SandboxEntity.IDS:
		var id := String(entry)
		var depth := Sandbox.undo_depth()
		var body := SandboxEntity.drop_at(id, x, PLAZA, 6.0)
		await frames(6)
		if body == null:
			missing.append("%s (did not spawn)" % id)
			continue
		if Sandbox.undo_depth() != depth + 1:
			missing.append(id)
		await tap(KEY_Z)
		await frames(6)
		if is_instance_valid(body) and body.is_inside_tree():
			stuck.append(id)
		x += 2.5
	check("EVERY Q-MENU ENTITY PUTS A STEP ON THE UNDO STACK", missing.is_empty(),
			"no step for: %s" % ", ".join(missing))
	check("...and Z really takes it back out of the world", stuck.is_empty(),
			"survived Z: %s" % ", ".join(stuck))

	# ...and once, all the way through the real menu, so the door a player uses
	# is the one that was measured.
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(-6.0, 0.25, 12.0)
	await frames(2)
	player.look_at_point(Vector3(-6.0, PLAZA, 7.0))
	await frames(2)
	var before := _tree.get_nodes_in_group("prop").size()
	var depth0 := Sandbox.undo_depth()
	var ok := await menu_spawn("entities", "ent_radio")
	await close_menu()
	await frames(6)
	var made := _tree.get_nodes_in_group("prop").size() - before
	check("clicking the RADIO tile puts a radio in the yard", ok and made == 1,
			"%d props appeared" % made)
	check("...and one press of Z after it is one step, not none",
			Sandbox.undo_depth() == depth0 + 1,
			"depth %d -> %d" % [depth0, Sandbox.undo_depth()])
	await tap(KEY_Z)
	await frames(8)
	check("...and the radio is gone again",
			_tree.get_nodes_in_group("prop").size() == before,
			"%d props left" % _tree.get_nodes_in_group("prop").size())
	await clear_props()


# =====================================================================
#  C. AN UNDONE LOAD SAYS WHICH SLOT IT UNDID
# =====================================================================
## `load_slot()` pushed its "the world you had before" entry labelled
## `slot_key(name)` — `name` being the autoload NODE's name, so every load in
## the game put "load sandbox" on the stack whatever slot you opened. The label
## is what the toast prints and what `undo_labels()` shows the player.
func c_an_undone_load_names_its_slot() -> void:
	note("--- C. save/load x undo: the label -----------------------------------")
	await clear_props()
	var _a := await place("prop_crate_wood", 3.0, 3.0)
	var _b := await place("prop_barrel_plastic", 4.6, 3.0)
	await frames(4)
	check("the slot saved", Sandbox.save_slot(SLOT))
	var _c := await place("prop_plank_wood", 6.2, 3.0)
	await frames(4)
	check("the slot loaded back", Sandbox.load_slot(SLOT))
	await frames(8)
	var labels := Sandbox.undo_labels()
	var text := "" if labels.is_empty() else String(labels[labels.size() - 1])
	note("    the undo stack now reads: %s" % [labels])
	check("AN UNDONE LOAD NAMES THE SLOT IT REPLACED",
			text.contains(Sandbox.slot_key(SLOT)), "label is '%s'" % text)
	check("...and it does not name the autoload instead",
			not text.contains("sandbox"), "label is '%s'" % text)
	await clear_props()


# =====================================================================
#  D. CLEANUP, WITH EVERYTHING IN FLIGHT
# =====================================================================
## X X while a thruster is burning, a crate is falling and a third prop is held
## on the beam. §7's last line is that nothing may still be looping after its
## emitter dies, and a cleanup is the loudest way to kill an emitter.
func d_cleanup_with_everything_in_flight() -> void:
	note("--- D. cleanup x beam x thruster x falling prop -----------------------")
	await clear_props()
	var jetted := await place("prop_crate_wood_large", 2.0, -6.0)
	var held := await place("prop_crate_wood", 5.0, -6.0)
	var falling := Props.spawn("prop_barrel_metal",
			Transform3D(Basis.IDENTITY, Vector3(8.0, 9.0, -6.0)))
	await frames(4)

	if not await pick_tool("Thruster"):
		return
	var placed := await place_on_face(jetted, Vector3.FORWARD, ThrusterLink.KIND,
			1e9, 0.0, "jet")
	check("a thruster is on the big crate", placed,
			"%d thrusters" % links_of(ThrusterLink.KIND).size())

	await pick_tool("Grip Beam")
	var grabbed := await aim_from_ring(held, 3.4)
	if grabbed:
		await mouse_button(MOUSE_BUTTON_LEFT, true)
		await frames(4)
		grabbed = beam.held_body() == held
	check("a second crate is on the beam", grabbed, "held=%s" % beam.held_body())

	await key(KEY_1, true)
	await wait(1.3)
	var mid := census()
	note("    mid-flight census: %s" % census_text(mid))
	check("something really is looping while the thruster burns and the beam hums",
			int(mid["loops"]) >= 1, "%d loops" % mid["loops"])
	await shot("D_everything_in_flight")

	# ...and now clear the yard out from under all of it.
	await do_cleanup()
	await key(KEY_1, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(20)
	await wait(0.6)
	await frames(20)

	check("CLEANUP TOOK EVERYTHING, MID-THRUST AND MID-FALL",
			_tree.get_nodes_in_group("prop").is_empty(),
			"%d props left" % _tree.get_nodes_in_group("prop").size())
	check("...the beam is empty-handed afterwards", beam.held_body() == null,
			"holding %s" % beam.held_body())
	check("...NOTHING IS STILL LOOPING AFTER ITS EMITTER DIED",
			Sfx.loop_count() == 0 and Sfx.orphan_loops() == 0,
			"%d loops, %d orphaned" % [Sfx.loop_count(), Sfx.orphan_loops()])
	check("...no constraint node survived",
			_tree.get_nodes_in_group(ToolConstraint.GROUP).is_empty(),
			"%d constraints" % _tree.get_nodes_in_group(ToolConstraint.GROUP).size())
	check("...and no Joint3D was left dangling",
			_count_class(_tree.current_scene, "Joint3D") == 0,
			"%d joints" % _count_class(_tree.current_scene, "Joint3D"))
	# Z after a cleanup puts the yard back — including the thruster.
	await tap(KEY_Z)
	await frames(12)
	check("Z after the cleanup puts the machine back",
			_tree.get_nodes_in_group("prop").size() >= 3
					and links_of(ThrusterLink.KIND).size() == 1,
			"%d props, %d thrusters"
			% [_tree.get_nodes_in_group("prop").size(),
					links_of(ThrusterLink.KIND).size()])
	await clear_props()
	await frames(6)


# =====================================================================
#  E. LATCHING ONTO A FROZEN PROP
# =====================================================================
func e_latching_onto_a_frozen_prop() -> void:
	note("--- E. Grip Beam x freeze --------------------------------------------")
	await clear_props()
	var p := await place("prop_crate_metal", -2.0, 8.0)
	await pick_tool("Grip Beam")
	var froze := await beam_freeze(p, 1.4)
	check("the crate is frozen in the air", froze)
	var y := p.global_position.y
	if not await aim_from_ring(p, 3.4):
		check("could aim back at the frozen crate", false)
		return
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(6)
	var took := beam.held_body() == p
	check("LATCHING ONTO A FROZEN PROP TAKES IT, rather than refusing", took,
			"held=%s" % beam.held_body())
	check("...and it stops claiming to be frozen the moment it is in your hands",
			not GripBeam.is_frozen(p), "frozen=%s" % GripBeam.is_frozen(p))
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(6)
	await wait(0.8)
	check("...and letting go really drops it", p.global_position.y < y - 0.15,
			"y %.2f -> %.2f" % [y, p.global_position.y])
	check("...leaving no stale sheen on it", state_overlays(p) == 0,
			"%d overlays" % state_overlays(p))
	await clear_props()


# =====================================================================
#  F. A LOADED ENTITY IS STILL AN ENTITY
# =====================================================================
## An entity's BEHAVIOUR lives in a child node named `logic`, and a save slot,
## an undone removal and a duplicator paste all rebuild the body through
## `ToolEntity.spawn()`, which knows nothing about it. That was left to
## `EntityInteract`, which repairs an entity the first time somebody LOOKS at
## one — enough for a lamp, and not enough for an explosive barrel, whose whole
## job is to notice being hit while you are looking somewhere else.
##
## Measured before the fix in `freeplay_session_b`: a slot saved with four
## entities in the yard came back with **four props and zero entities**.
func f_a_loaded_entity_is_still_an_entity() -> void:
	note("--- F. save/load x undo x entities: the behaviour ---------------------")
	await clear_props()
	Sandbox.cleanup()
	await frames(6)
	var barrel := SandboxEntity.drop_at("ent_barrel_explosive", 6.0, PLAZA, 6.0)
	await frames(10)
	if not check("there is an explosive barrel in the yard", barrel != null):
		return
	check("...and it arrived with its behaviour",
			SandboxEntity.logic(barrel) != null)

	check("the slot saved", Sandbox.save_slot(SLOT))
	await do_cleanup()
	await frames(10)
	check("the slot loaded back", Sandbox.load_slot(SLOT))
	await frames(20)
	var back := _find_entity("ent_barrel_explosive")
	if not check("the barrel is back in the yard", back != null):
		return
	check("A LOADED ENTITY IS STILL IN THE ENTITY GROUP",
			SandboxEntity.all(_tree).has(back),
			"%d entities in the yard" % SandboxEntity.all(_tree).size())
	check("...and still carries its behaviour node",
			SandboxEntity.logic(back) != null)

	# ...and prove it by BEHAVIOUR, not by inspection: throw a steel ball at it.
	var at := back.global_position
	var ball := Props.spawn("prop_sphere_metal",
			Transform3D(Basis.IDENTITY, at + Vector3(5.0, 0.1, 0.0)))
	# NOTES.md: an impulse applied on the frame a RigidBody3D is added does
	# nothing at all. Two frames, then shove.
	await frames(3)
	ball.apply_central_impulse(Vector3(-1.0, 0.0, 0.0) * ball.mass * 13.0)
	var gone := false
	var t := 0.0
	while t < 4.0:
		await frames(6)
		t += 0.1
		if not is_instance_valid(back) or back.is_queued_for_deletion():
			gone = true
			break
	check("A LOADED EXPLOSIVE BARREL STILL GOES OFF WHEN IT IS HIT", gone,
			"%.1f s after a 13 m/s steel ball, the barrel is still standing" % t)
	await frames(20)

	# The other route through the same rebuild: remove it and undo the removal.
	await clear_props()
	Sandbox.cleanup()
	await frames(6)
	var lamp := SandboxEntity.drop_at("ent_lamp", -6.0, PLAZA, 6.0)
	await frames(10)
	if lamp == null:
		return
	Sandbox.remove_prop(lamp)
	await frames(10)
	await tap(KEY_Z)
	await frames(14)
	var lamp2 := _find_entity("ent_lamp")
	check("undoing a removal gives the entity its behaviour back too",
			lamp2 != null and SandboxEntity.logic(lamp2) != null,
			"lamp=%s logic=%s" % [lamp2,
					SandboxEntity.logic(lamp2) if lamp2 != null else null])
	await clear_props()
	Sandbox.cleanup()
	await frames(6)


## Drop a 1 m crate 0.30 m onto the dead centre of a 1.5 m one and report where
## everything ended up. `parked` chooses whether the crate underneath is left
## asleep (as a settled prop in a real yard is) or woken first.
func _drop_on_a_crate(parked: bool) -> Dictionary:
	await clear_props()
	await frames(6)
	var base := Props.spawn("prop_crate_wood_large",
			Transform3D(Basis.IDENTITY, Vector3(30.0, PLAZA + 0.75 + 0.01, 30.0)))
	await frames(4)
	await settle([base], 6.0)
	if not parked:
		base.sleeping = false
		await frames(4)
	var was_asleep := base.sleeping
	var base_at := base.global_position
	var mark := base_at + Vector3.UP * (0.75 + 0.5 + 0.30)
	var top := Props.spawn("prop_crate_wood", Transform3D(Basis.IDENTITY, mark))
	await frames(4)
	# WHERE IT GOES, SECOND BY SECOND. "It slid half a metre" and "it was kicked
	# half a metre" are different bugs with different fixes, and only a trace
	# tells them apart.
	var trace := PackedStringArray()
	var landed := Vector3.INF
	for probe in 8:
		await wait(0.5)
		if landed == Vector3.INF and top.global_position.y < mark.y - 0.25:
			landed = top.global_position
		trace.append("%.2f" % Vector2(top.global_position.x - base_at.x,
				top.global_position.z - base_at.z).length())
	note("    off-axis at 0.5 s intervals: %s" % ", ".join(trace))
	await settle([top, base], 8.0)
	var d := {
		"off": Vector2(top.global_position.x - base.global_position.x,
				top.global_position.z - base.global_position.z).length(),
		"up": top.global_position.y - base.global_position.y,
		"shift": base.global_position.distance_to(base_at),
		"was_asleep": was_asleep,
	}
	await _look_at(base.global_position + Vector3.UP * 1.0, 5.0)
	await shot("H_two_crates_%s" % ("parked" if parked else "awake"))
	return d


func _find_entity(id: String) -> RigidBody3D:
	for p in _tree.get_nodes_in_group("prop"):
		var rb := p as RigidBody3D
		if rb != null and is_instance_valid(rb) \
				and String(rb.get_meta("entity_id", "")) == id:
			return rb
	return null


# =====================================================================
#  G. HOW LONG A DETONATION IS ACTUALLY VISIBLE FOR
# =====================================================================
## The loudest thing in this game is over in a blink. `ExplosionFx` advertises a
## 1.9 s life with 22 smoke puffs living 1.55 s of it, and three frames captured
## from five metres away at 0.05 s / 0.2 s / 0.7 s showed a ring and a warm wash,
## then a completely clean plaza — no smoke, no scorch, nothing to say a bomb had
## gone off. This section measures that instead of arguing about it: it counts
## the pixels the blast changes against a before-frame from a fixed camera, and
## reads the effect node's own age at the same moments, so "it finished early"
## and "it is drawing nothing" are told apart.
func g_how_long_a_blast_is_visible() -> void:
	note("--- G. what a detonation looks like, in pixels -----------------------")
	await clear_props()
	Sandbox.cleanup()
	await frames(6)
	var a := await place("prop_crate_wood", 20.0, 12.0)
	var _b := await place("prop_crate_wood", 21.2, 12.0)
	if not await pick_tool("Dynamite"):
		return
	if not await click_prop(a, 4.2):
		check("a charge could be planted", false)
		return
	check("a charge is armed", links_of(DynamiteLink.KIND).size() == 1,
			"%d charges" % links_of(DynamiteLink.KIND).size())
	# A FIXED CAMERA, because the measurement is a difference between frames.
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(20.6, PLAZA + 1.0, 18.0)
	await frames(2)
	player.look_at_point(Vector3(20.6, 0.7, 12.6))
	await frames(10)
	var before := await grab_frame()

	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await frames(1)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)

	var marks: Array = []
	var ages: Array = []
	var seen: Array = []
	for step in [2, 10, 20, 45, 45]:
		await frames(step)
		var now := await grab_frame()
		marks.append(_changed(before, now))
		var fx := _tree.get_nodes_in_group(ExplosionFx.GROUP)
		seen.append(fx.size())
		ages.append(0.0 if fx.is_empty() else float((fx[0] as ExplosionFx).age()))
	note("    frames after the bang: 2 / 12 / 32 / 77 / 122  (0.03 / 0.20 / "
			+ "0.53 / 1.28 / 2.03 s)")
	note("    pixels changed vs the before-frame: %s" % [marks])
	note("    live ExplosionFx nodes at each: %s, age (0..1): %s" % [seen, ages])

	# The effect node must still be alive while its own smoke says it is. If this
	# passes and the pixel counts collapse anyway, the smoke is being drawn and
	# cannot be seen; if it fails, the effect is being freed early.
	check("the explosion effect is still alive a fifth of a second in",
			int(seen[1]) > 0, "%d live" % seen[1])
	check("...and still alive half a second in, which its own SMOKE_LIFE promises",
			int(seen[2]) > 0, "%d live" % seen[2])
	# 0.53 s is a third of the way through SMOKE_LIFE, i.e. the smoke should be
	# at its widest. This is deliberately a LOW bar: 0.2% of the sampled pixels.
	var wide: int = int(marks[2])
	check("A BLAST IS STILL VISIBLE HALF A SECOND LATER",
			wide > 300, "%d changed pixels of ~230k sampled" % wide)
	await _isolate_the_smoke()
	await clear_props()
	Sandbox.cleanup()
	await frames(6)


## WHAT THE SMOKE ITSELF IS WORTH, isolated from the crates flying out of shot.
##
## The frame difference above cannot separate "the blast drew something" from
## "the stack moved", so this blows a second charge with NOTHING near it and
## measures the effect's own meshes two ways: how many vertices they are
## actually emitting, and how many pixels vanish when they are switched off.
func _isolate_the_smoke() -> void:
	await clear_props()
	Sandbox.cleanup()
	await frames(6)
	var lone := await place("prop_crate_wood", 20.0, 12.0)
	if not await pick_tool("Dynamite"):
		return
	if not await click_prop(lone, 4.2):
		return
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(20.0, PLAZA + 1.4, 19.0)
	await frames(2)
	player.look_at_point(Vector3(20.0, 1.4, 12.0))
	await frames(10)
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await frames(1)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await frames(30)                       # ~0.5 s in, a third of SMOKE_LIFE
	var fxs := _tree.get_nodes_in_group(ExplosionFx.GROUP)
	if fxs.is_empty():
		note("    (the effect was already gone at 0.5 s)")
		return
	var fx := fxs[0] as Node3D
	var layers: Array = []
	for c in fx.get_children():
		var mi := c as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var verts := 0
		for si in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(si)
			if not arr.is_empty() and arr[Mesh.ARRAY_VERTEX] != null:
				verts += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		layers.append({"mi": mi, "verts": verts, "vis": mi.visible})
		note("    effect layer %s: %d surfaces, %d vertices, visible=%s"
				% [mi.name, mi.mesh.get_surface_count(), verts, mi.visible])
	var with_fx := await grab_frame()
	for e in layers:
		((e as Dictionary)["mi"] as MeshInstance3D).visible = false
	await frames(2)
	var without := await grab_frame()
	for e in layers:
		((e as Dictionary)["mi"] as MeshInstance3D).visible = bool((e as Dictionary)["vis"])
	var own := _changed(with_fx, without)
	note("    THE EFFECT'S OWN CONTRIBUTION half a second in: %d of ~230k "
			% own + "sampled pixels")
	await shot("G_blast_half_a_second")
	check("HALF A SECOND AFTER THE BANG THE EFFECT IS STILL DRAWING SOMETHING",
			own > 500, "%d pixels of the frame are the explosion" % own)
	await wait(1.6)
	await clear_props()
	Sandbox.cleanup()
	await frames(6)


## How many sampled pixels differ between two frames of the same fixed camera.
static func _changed(a: Image, b: Image) -> int:
	var n := 0
	for y in range(0, mini(a.get_height(), b.get_height()), 2):
		for x in range(0, mini(a.get_width(), b.get_width()), 2):
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			if absf(p.r - q.r) > 0.03 or absf(p.g - q.g) > 0.03 \
					or absf(p.b - q.b) > 0.03:
				n += 1
	return n


# =====================================================================
#  H. CAN YOU STACK TWO CRATES AT ALL?
# =====================================================================
## The most basic verb in a physics sandbox, isolated from every tool.
##
## `freeplay_session_a` could not get a 1 m crate to stay on a 1.5 m one. The
## Grip Beam was not the problem: measured over four runs, it set the crate down
## LEVEL (up-axis dot 1.0000), DEAD CENTRE (0.03 m from the mark) and DEAD STILL
## (0.000 m/s, 0.000 rad/s) — and 0.6 s later the crate was 1.79 m away. So this
## takes the beam, the snap and the player out of it entirely: two boxes, both
## axis-aligned, one dropped 0.30 m onto the middle of the other.
func h_can_you_stack_two_crates() -> void:
	note("--- H. two crates, no tools ------------------------------------------")
	await clear_props()
	Sandbox.cleanup()
	await frames(6)

	# WHERE THIS PROBE STANDS, AND WHY IT MATTERED. `_drop_on_a_crate()` builds
	# at (30, 30), which is the exact CORNER of the 60 x 60 m plaza slab: the
	# 1.5 m base crate has one quarter of its footprint on the slab and three
	# quarters over the 0.2 m step down to the grass, with its centre of mass
	# outside the supported quarter. That, and not prop-on-prop physics, is where
	# this section's original "slides 0.53 m / shoves the base 0.21 m" came from,
	# and the control below stands at (30, 34), which is 4 m OUT ONTO THE GRASS
	# and therefore flat. The stacking wave found it, kept the corner (a builder
	# stacks on kerbs and slab edges all the time, so it is a requirement) and
	# pulled the bars in by an order of magnitude; `tests/scenarios/stacking.gd`
	# carries the clean-slab measurements and the fix.
	#
	# The control first: a crate dropped 0.30 m onto flat ground must stay put.
	var solo := Props.spawn("prop_crate_wood",
			Transform3D(Basis.IDENTITY, Vector3(30.0, PLAZA + 0.5 + 0.30, 34.0)))
	await frames(4)
	var solo_at := solo.global_position
	await settle([solo], 6.0)
	var solo_moved := Vector2(solo.global_position.x - solo_at.x,
			solo.global_position.z - solo_at.z).length()
	note("    control: dropped 0.30 m onto bare plaza, it moved %.3f m sideways"
			% solo_moved)
	check("a crate dropped onto flat ground stays where it was dropped",
			solo_moved < 0.10, "%.3f m" % solo_moved)

	# ...and now onto another crate, TWICE: once onto a crate the engine has
	# parked, and once onto one that is provably awake. Everything in a sandbox
	# is asleep most of the time — you stack onto sleeping props constantly — so
	# if the two differ, that is the seam.
	var asleep := await _drop_on_a_crate(true)
	var awake := await _drop_on_a_crate(false)
	note("    onto a SLEEPING crate: %.3f m off the axis, %.3f m up, "
			% [asleep["off"], asleep["up"]] + "the one underneath moved %.3f m"
			% asleep["shift"])
	note("    onto an AWAKE crate:    %.3f m off the axis, %.3f m up, "
			% [awake["off"], awake["up"]] + "the one underneath moved %.3f m"
			% awake["shift"])
	var off: float = maxf(float(asleep["off"]), float(awake["off"]))
	var up: float = minf(float(asleep["up"]), float(awake["up"]))
	var base_shift: float = maxf(float(asleep["shift"]), float(awake["shift"]))
	# THE BARS THESE USED TO CARRY WERE 0.80 m AND 0.35 m, pinned just above the
	# measured behaviour and labelled in this comment as guards rather than as a
	# statement that the behaviour was right. It is right now, on the same corner
	# and with the same probe: measured 0.0005 m off the axis and 0.0005 m of
	# base movement on the shipped build, so the bars are pulled in to 0.15 m and
	# 0.10 m, which is a hundredfold tightening and still 300x the measurement.
	check("A CRATE DROPPED ON THE MIDDLE OF ANOTHER CRATE ENDS UP ON TOP OF IT",
			up > 1.0, "worst: %.3f m above its centre (1.25 m is flush)" % up)
	check("...and it does not walk (on a level lid it must not walk AT ALL)",
			off < 0.15, "worst: %.3f m off the axis, against a 0.75 m lid radius"
			% off)
	check("...and the crate underneath is not shoved across the plaza",
			base_shift < 0.10, "worst: %.3f m (a vertical drop should move it 0)"
			% base_shift)
	await clear_props()
	Sandbox.cleanup()
	await frames(6)


# =====================================================================
#  Z. WHAT THE PROBES LEFT BEHIND
# =====================================================================
func z_nothing_left_behind() -> void:
	note("--- Z. the census ----------------------------------------------------")
	await wait(1.2)
	await frames(30)
	var now := census()
	note("census at end: %s" % census_text(now))
	var d := census_delta(start_census, now,
			["props", "constraints", "entities", "joints", "loops",
			"orphan_loops", "zaps", "particles"])
	note("delta: %s" % [d])
	check("no prop, entity or constraint outlived the probes",
			int(d["props"]) == 0 and int(d["entities"]) == 0
					and int(d["constraints"]) == 0, "%s" % [d])
	check("no joint and no zap outlived them",
			int(d["joints"]) == 0 and int(d["zaps"]) == 0, "%s" % [d])
	check("nothing is looping", Sfx.loop_count() == 0 and Sfx.orphan_loops() == 0,
			"%d / %d" % [Sfx.loop_count(), Sfx.orphan_loops()])


func _look_at(at: Vector3, back: float) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(at.x, PLAZA + 0.05, at.z + back)
	await frames(2)
	player.look_at_point(at)
	await frames(3)
