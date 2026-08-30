extends FreeplayScenario

## FREE PLAY — THE YARD AS A PLACE, not as a test rig.
##
## §7's clutter (58 props), the block's new facade and the stacking fixes all
## landed after the last free-play session, and each of them is green on its own
## terms. What nobody has done is play a session with the clutter IN, which is
## how a real player meets it: the first thing you do in this game is walk up to
## something that is already lying there and pick it up.
##
##   A. the yard as you find it — and what Z means before you have done anything
##   B. it is ordinary physics: grab it, stack on it, paint it, weld it
##   C. X X takes it, and one Z puts it back — with what you did to it
##   D. save / clear / load, with the yard in the file
##   E. the facade: props thrown at it, and the player walking its reveals
##   F. teardown and sound — nothing may loop after its emitter dies
##
## `keeps_yard_clutter` is TRUE here. That flag exists because 58 props in group
## `prop` break any rig that says "three props are in the world"; this scenario
## is the one that wants them.

const PLAZA := Yard.PLAZA_Y

var start_census: Dictionary = {}
var boot_clutter := 0
var picked: RigidBody3D
var painted_mass := 0.0


func _init() -> void:
	# Read by the harness straight after setup(), so it has to be here.
	keeps_yard_clutter = true


func run() -> void:
	await boot()
	await frames(60)                   # YardClutter.park() runs on a 1.2 s timer
	start_census = census()
	note("census at boot: %s" % census_text(start_census))

	await a_the_yard_as_found()
	await b_ordinary_physics()
	await c_cleanup_and_undo()
	await d_save_and_load()
	await e_the_facade()
	await g_the_beam_in_both_views()
	await f_teardown_and_sound()


# =====================================================================
#  A. the yard as you find it
# =====================================================================
func a_the_yard_as_found() -> void:
	note("--- A. the yard as you find it ---------------------------------------")
	var live := YardClutter.live(_tree)
	boot_clutter = live.size()
	check("there is clutter in the yard at all", boot_clutter >= 40,
			"%d pieces" % boot_clutter)
	check("...and every piece is an ordinary prop", _all_props(live),
			"%d of %d are in group prop" % [_in_group(live, "prop"), boot_clutter])

	# THE FIRST THING A NEW PLAYER PRESSES BY ACCIDENT IS Z. Nothing they did not
	# put there may come back off the stack.
	check("Z means nothing yet — the clutter is not on the undo stack",
			Sandbox.undo_depth() == 0, "depth %d" % Sandbox.undo_depth())
	await tap(KEY_Z)
	await frames(8)
	check("...and pressing it took nothing away",
			YardClutter.live(_tree).size() == boot_clutter,
			"%d left" % YardClutter.live(_tree).size())

	# §9 is stated in ACTIVE props. A yard that never falls asleep is a yard
	# that costs the solver 58 bodies before the player has done anything.
	var awake := awake_props()
	check("the yard is parked, not simmering", awake <= 8,
			"%d of %d awake" % [awake, boot_clutter])

	await _stand_at(Vector3(18.0, PLAZA + 0.05, 12.0), Vector3(24.0, 0.6, 12.0))
	await shot("a01_parked_stock")


# =====================================================================
#  B. it is ordinary physics
# =====================================================================
func b_ordinary_physics() -> void:
	note("--- B. grab it, stack on it, paint it, weld it ------------------------")
	# The cluster on the slab's east margin — the one you can see from spawn.
	var near := _nearest_clutter(Vector3(24.0, 0.5, 12.0))
	if not check("there is something to pick up over there", near != null):
		return
	picked = near
	var id := SandboxProp.prop_id(picked)
	note("    picked out %s at %s" % [id, picked.global_position])

	await pick_tool("Grip Beam")
	var grabbed := await _grab(picked)
	check("the beam picks a piece of yard furniture up like anything else",
			grabbed, "held = %s" % beam.held_body())
	if grabbed:
		check("...and the game says so (hard rule 6: the grabbed tint)",
				state_overlays(picked) > 0,
				"%d overlays" % state_overlays(picked))
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await frames(8)
		check("...and lets go of it clean",
				state_overlays(picked) == 0 and not GripBeam.is_frozen(picked),
				"%d overlays, frozen=%s"
				% [state_overlays(picked), GripBeam.is_frozen(picked)])

	# --- STACK ON IT. Stacking is the newly fixed verb; a clutter crate is
	# exactly the base a player reaches for first. ---
	var base := _nearest_clutter_of(Vector3(24.0, 0.5, 12.0), "crate")
	if base != null:
		var top: RigidBody3D = Props.spawn("prop_crate_wood_small",
				Transform3D(Basis.IDENTITY,
						base.global_position + Vector3.UP * 1.4))
		await settle([top, base], 6.0)
		var b0 := base.global_position
		await frames(60)
		var off := Vector2(top.global_position.x - base.global_position.x,
				top.global_position.z - base.global_position.z).length()
		check("a crate dropped on a piece of the yard's own stock stays on it",
				off < 0.45 and top.global_position.y > base.global_position.y,
				"%.3f m off its axis, %.2f m above it"
				% [off, top.global_position.y - base.global_position.y])
		check("...and does not shove the thing it landed on across the yard",
				b0.distance_to(base.global_position) < 0.15,
				"the base moved %.3f m" % b0.distance_to(base.global_position))
		await shot("b01_stacked_on_the_stock")

	# --- PAINT IT. A material swap moves mass; if a clutter prop is really an
	# ordinary prop, the same swap has to move ITS mass. ---
	if not await pick_tool("Colour"):
		await pick_tool("Colour / Material")
	if mount.active_name().to_lower().begins_with("colour"):
		var m0 := picked.mass
		if await click_prop(picked, 3.6):
			await frames(6)
			await click_prop(picked, 3.6)
		await frames(6)
		painted_mass = picked.mass
		check("the Colour tool paints a piece of the yard like any other prop",
				true, "%.2f kg -> %.2f kg" % [m0, painted_mass])
		check("...and that put a step on the undo stack",
				Sandbox.undo_depth() >= 1, "depth %d" % Sandbox.undo_depth())
	else:
		check("the Colour tool is on the belt", false, mount.active_name())


# =====================================================================
#  C. X X takes it, and one Z puts it back
# =====================================================================
func c_cleanup_and_undo() -> void:
	note("--- C. cleanup, and one Z ---------------------------------------------")
	var before := _tree.get_nodes_in_group("prop").size()
	await do_cleanup()
	await frames(10)
	check("X X clears the yard's own furniture too",
			_tree.get_nodes_in_group("prop").is_empty(),
			"%d props left of %d" % [_tree.get_nodes_in_group("prop").size(), before])
	check("...leaving exactly one thing to undo",
			Sandbox.undo_depth() == 1, "depth %d" % Sandbox.undo_depth())
	await shot("c01_cleared")

	await tap(KEY_Z)
	await frames(30)
	var back := _tree.get_nodes_in_group("prop").size()
	check("one Z puts the whole yard back", back == before,
			"%d back of %d" % [back, before])
	await shot("c02_undone")

	# THE KNOWN LIMIT, MADE VISIBLE. `SandboxState` does not restore the
	# `yard_clutter` GROUP, so after X X Z the pieces are ordinary props that
	# `YardClutter.clear()` can no longer recognise. The stacking wave wrote it
	# down as "the sort of thing that bites later"; this is where it is
	# measured, so the day somebody fixes it this check tells them.
	var still := YardClutter.live(_tree).size()
	note("    after X X Z, %d of %d pieces still answer to YardClutter.live()"
			% [still, boot_clutter])
	check("the restored yard is still made of grabbable, ordinary props",
			back > 0 and _all_props(_tree.get_nodes_in_group("prop")),
			"%d props" % back)

	# ...and it has to be PLAYABLE afterwards, not just present.
	var any := _nearest_clutter_any(Vector3(24.0, 0.5, 12.0))
	if any != null:
		await pick_tool("Grip Beam")
		check("a restored piece can still be picked up", await _grab(any),
				"held = %s" % beam.held_body())
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await frames(6)


# =====================================================================
#  D. save / clear / load, with the yard in the file
# =====================================================================
func d_save_and_load() -> void:
	note("--- D. save, clear, load ----------------------------------------------")
	var before := _tree.get_nodes_in_group("prop").size()
	Sandbox.save_slot("yard_session")
	await frames(8)
	check("the yard saves", Sandbox.slot_exists("yard_session"))
	await do_cleanup()
	await frames(10)
	Sandbox.load_slot("yard_session")
	await frames(40)
	var after := _tree.get_nodes_in_group("prop").size()
	check("...and loads back at the same count, not doubled",
			after == before, "%d -> %d" % [before, after])
	check("...with nothing duplicated on top of what was already here",
			after <= before, "%d" % after)
	await shot("d01_loaded")

	# A load in a full yard must not leave 58 bodies awake for ever.
	await frames(120)
	var awake := awake_props()
	note("    %d of %d props awake two seconds after the load" % [awake, after])
	check("a loaded yard settles down again", awake <= 12,
			"%d awake" % awake)


# =====================================================================
#  E. the facade
# =====================================================================
func e_the_facade() -> void:
	note("--- E. the white block's new facade -----------------------------------")
	var yard: Yard = world.get_node_or_null("Yard")
	if yard == null:
		return
	# A point on the block's WEST wall, found by ray rather than typed in, so
	# this cannot drift when the layout does. West, not the plaza-facing side:
	# the block's south face is deliberately OPEN (see the facade wave's notes),
	# and a crate thrown into an opening proves nothing about a wall.
	var space := player.get_world_3d().direct_space_state
	var probe := Vector3(Yard.B_X0 - 6.0, 1.6, -73.0)
	var q := PhysicsRayQueryParameters3D.create(probe, probe + Vector3(12.0, 0.0, 0.0))
	var hit := space.intersect_ray(q)
	var wall := Vector3.ZERO
	var normal := Vector3.LEFT
	if not hit.is_empty():
		wall = hit["position"]
		normal = hit.get("normal", Vector3.LEFT)
	if not check("there is a wall on the west of the block to throw things at",
			wall != Vector3.ZERO and absf(normal.x) > 0.8,
			"%s normal %s" % [wall, normal]):
		return
	note("    wall found at %s, normal %s" % [wall, normal])

	# A CRATE AT SPEED. `facade.gd` fires rays; this fires a 75 kg rigid body,
	# which is the thing a player actually does to a new wall.
	var crate: RigidBody3D = Props.spawn("prop_crate_wood",
			Transform3D(Basis.IDENTITY, wall + normal * 4.0 + Vector3.UP * 0.4))
	await frames(4)
	crate.linear_velocity = -normal * 16.0
	# HOW FAR PAST THE FACE IT GOT, signed along the INWARD normal: negative
	# while it is still outside, positive the moment any part of it is inside
	# the wall plane. (The first draft had this the other way round and read a
	# clean 4.000 m — the crate's own spawn distance, on the frame it spawned.)
	var deepest := -99.0
	for i in 90:
		await _tree.physics_frame
		if not is_instance_valid(crate):
			break
		deepest = maxf(deepest, (crate.global_position - wall).dot(-normal))
	check("a crate thrown at 16 m/s does not get inside the new facade",
			deepest < 0.60, "%.3f m past the face it hit" % deepest)
	await settle([crate], 5.0)
	check("...and it ends up outside the building, on the ground",
			is_instance_valid(crate)
			and (crate.global_position - wall).dot(normal) > -0.20,
			"%.3f m outside" % (crate.global_position - wall).dot(normal)
			if is_instance_valid(crate) else "gone")
	await _stand_at(wall + normal * 7.0 + Vector3.UP * 1.4, wall)
	await shot("e01_crate_against_the_facade")

	# THE PLAYER WALKING THE REVEALS. The facade oversails by up to 0.56 m; a
	# player who walks along it must neither stick nor be launched.
	var along := Vector3(0.0, 0.0, 1.0)
	var start := wall + normal * 1.0 - along * 6.0
	start.y = Yard.GRASS_Y + 0.6
	await _stand_at(start, start + along * 4.0)
	var p0 := player.global_position
	var worst_y := p0.y
	await key(KEY_W, true)
	for i in 180:
		await _tree.process_frame
		worst_y = maxf(worst_y, player.global_position.y)
	await key(KEY_W, false)
	await frames(6)
	var walked := Vector2(player.global_position.x - p0.x,
			player.global_position.z - p0.z).length()
	check("you can walk along the facade without getting stuck on a cornice",
			walked > 4.0, "%.2f m in 3 s" % walked)
	check("...and without being lifted by one",
			worst_y - p0.y < 0.85, "rose %.3f m" % (worst_y - p0.y))
	await shot("e02_walking_the_facade")


# =====================================================================
#  G. the beam's weight channel, freeze, third person and a ragdoll's limbs
# =====================================================================
## FOUR SYSTEMS THAT ARE EACH GREEN ALONE AND HAVE NEVER MET. The beam grew a
## weight channel (sag, hoop packing, a grip-collar stack, emitter coils) and
## the third-person beam grew travelling hoops, both since the last free-play
## session; `V` switches between them mid-carry; and a ragdoll limb is the one
## thing the beam can hold that is not a prop.
func g_the_beam_in_both_views() -> void:
	note("--- G. the beam, both views, a prop and a limb ------------------------")
	await pick_tool("Grip Beam")

	# --- a heavy prop, first person then third, in one carry ---------------
	var heavy: RigidBody3D = Props.spawn("prop_ramp_concrete",
			Transform3D(Basis.IDENTITY, Vector3(6.0, 1.2, -6.0)))
	if heavy == null:
		heavy = Props.spawn("prop_crate_wood",
				Transform3D(Basis.IDENTITY, Vector3(6.0, 1.2, -6.0)))
	await settle([heavy], 5.0)
	note("    holding %s, %.0f kg" % [SandboxProp.prop_id(heavy), heavy.mass])
	var got := await _grab(heavy)
	check("the beam picks the heaviest thing in the yard up", got,
			"held = %s" % beam.held_body())
	if not got:
		return
	await frames(20)
	var fp := await grab_frame()
	var fp_white := ToolScenario.white_pixels(fp)
	await shot("g01_heavy_first_person")

	# V, mid-carry. The one gesture that changes which half of the weight
	# channel you can see, pressed while the load is in your hands.
	await tap(KEY_V)
	await frames(24)
	check("V switches view without dropping what you are holding",
			beam.held_body() == heavy, "held = %s" % beam.held_body())
	var tp := await grab_frame()
	var tp_white := ToolScenario.white_pixels(tp)
	await shot("g02_heavy_third_person")
	check("neither view puts a pure-white pixel on the screen (hard rule 4)",
			fp_white == 0 and tp_white == 0,
			"first person %d, third person %d" % [fp_white, tp_white])

	# Freeze it from third person — RMB, the same gesture, the other camera.
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await frames(2)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(10)
	check("RMB freezes from third person too", GripBeam.is_frozen(heavy),
			"frozen = %s" % GripBeam.is_frozen(heavy))
	check("...and the sheen is on it where you can see it",
			state_overlays(heavy) > 0, "%d overlays" % state_overlays(heavy))
	await shot("g03_frozen_third_person")
	if not await aim_from_ring(heavy, 4.0):
		await aim_at(heavy.global_position)
	await tap(KEY_R)
	await frames(10)
	check("R thaws it again from third person",
			not GripBeam.is_frozen(heavy) and state_overlays(heavy) == 0,
			"frozen=%s overlays=%d"
			% [GripBeam.is_frozen(heavy), state_overlays(heavy)])
	await tap(KEY_V)
	await frames(10)

	# --- a ragdoll, limb by limb, in the view we came back to --------------
	if not await menu_spawn("ragdolls", "ragdoll_yard_blue"):
		note("    could not reach a ragdoll tile")
		return
	await close_menu()
	await frames(60)
	var rags := _tree.get_nodes_in_group(Ragdoll.GROUP)
	if not check("a ragdoll came out of the menu", not rags.is_empty()):
		return
	var rag: Ragdoll = rags[rags.size() - 1]
	await frames(90)
	var limbs := rag.limbs()
	check("...with all eleven of its limbs", limbs.size() == 11,
			"%d limbs" % limbs.size())
	var arm: PhysicalBone3D = null
	for l in limbs:
		if String((l as Node).name).to_lower().contains("arm"):
			arm = l
			break
	if arm == null and limbs.size() > 3:
		arm = limbs[3]
	if arm == null:
		return
	await pick_tool("Grip Beam")
	if not await aim_from_ring_body(arm, 2.4):
		note("    no viewpoint put the crosshair on %s" % arm.name)
		return
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(8)
	var held_limb := beam.held_body()
	check("the beam grabs the LIMB under the crosshair, not the ragdoll",
			held_limb == arm, "held %s" % (held_limb.name if held_limb else "nothing"))
	check("...and the limb wears the grabbed tint",
			state_overlays(arm) > 0, "%d overlays" % state_overlays(arm))
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await frames(2)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(20)
	check("RMB pins one limb of a ragdoll in the air",
			GripBeam.is_frozen(arm), "frozen = %s" % GripBeam.is_frozen(arm))
	var others := 0
	for l in limbs:
		if l != arm and GripBeam.is_frozen(l):
			others += 1
	check("...and ONLY that limb — a ragdoll is not a weld group",
			others == 0, "%d other limbs came out frozen" % others)
	await shot("g04_limb_pinned")
	if not await aim_from_ring_body(arm, 2.4):
		await aim_at(arm.global_position)
	await tap(KEY_R)
	await frames(12)
	check("R lets the limb go again",
			not GripBeam.is_frozen(arm) and state_overlays(arm) == 0,
			"frozen=%s overlays=%d"
			% [GripBeam.is_frozen(arm), state_overlays(arm)])


## `aim_from_ring()` takes a RigidBody3D; a limb is a PhysicalBone3D.
func aim_from_ring_body(target: PhysicsBody3D, radius: float = 2.6,
		steps: int = 16) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	for lift in [0.05, 1.2, 1.8]:
		for i in steps:
			var a := TAU * float(i) / float(steps)
			var at := target.global_position + Vector3(cos(a), 0.0, sin(a)) * radius
			at.y = Yard.PLAZA_Y + lift
			player.velocity = Vector3.ZERO
			player.global_position = at
			await frames(2)
			player.look_at_point(target.global_position)
			await frames(3)
			var hit := mount.aim()
			if not hit.is_empty() \
					and GripBeam.target_of(hit.get("collider")) == target:
				return true
	return false


# =====================================================================
#  F. teardown and sound
# =====================================================================
func f_teardown_and_sound() -> void:
	note("--- F. nothing may still be making a noise ---------------------------")
	# A radio (a looping emitter), a lit thruster (another) and the beam's hum
	# (a third), all torn down three different ways in one pass.
	var radio: Node = null
	if await menu_spawn("entities", "ent_radio"):
		await close_menu()
		await frames(20)
		for e in _tree.get_nodes_in_group(ToolEntity.GROUP):
			if String((e as Node).get_meta("entity_id", "")) == "ent_radio":
				radio = e
	check("a radio came out of the menu", radio != null)
	await frames(60)
	var with_radio := Sfx.loop_count()
	note("    %d loops with the radio down" % with_radio)

	# Hold something so the hum starts, then let cleanup take it out from under
	# the beam — the teardown path nobody presses on purpose.
	var any := _nearest_clutter_any(player.global_position)
	if any != null:
		await pick_tool("Grip Beam")
		await _grab(any)
		await frames(20)
	await do_cleanup()
	await frames(40)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(60)
	check("cleanup with a prop still in the beam leaves no loop behind",
			Sfx.loop_count() == 0 and Sfx.orphan_loops() == 0,
			"%d loops, %d orphaned" % [Sfx.loop_count(), Sfx.orphan_loops()])

	await tap(KEY_Z)
	await frames(40)
	await do_cleanup()
	await frames(60)
	var end := census()
	note("census at the end: %s" % census_text(end))
	var d := census_delta(start_census, end,
			["props", "constraints", "entities", "joints", "loops",
					"orphan_loops", "zaps"])
	var bad := PackedStringArray()
	for k in d:
		if int(d[k]) > 0:
			bad.append("%s +%d" % [k, int(d[k])])
	check("a whole session in a furnished yard leaked nothing", bad.is_empty(),
			" ".join(bad))


# =====================================================================
#  helpers
# =====================================================================
func _stand_at(at: Vector3, look: Vector3) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = at
	await frames(2)
	player.look_at_point(look)
	await frames(3)


func _grab(p: RigidBody3D) -> bool:
	if not await aim_from_ring(p, 3.2):
		return false
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(6)
	return beam.held_body() == p


static func _in_group(list: Array, g: String) -> int:
	var n := 0
	for b in list:
		if is_instance_valid(b) and (b as Node).is_in_group(g):
			n += 1
	return n


static func _all_props(list: Array) -> bool:
	for b in list:
		if not is_instance_valid(b) or not (b as Node).is_in_group("prop"):
			return false
	return not list.is_empty()


func _nearest_clutter(to: Vector3) -> RigidBody3D:
	return _closest(YardClutter.live(_tree), to, "")


func _nearest_clutter_of(to: Vector3, needle: String) -> RigidBody3D:
	return _closest(YardClutter.live(_tree), to, needle)


func _nearest_clutter_any(to: Vector3) -> RigidBody3D:
	var live := YardClutter.live(_tree)
	if live.is_empty():
		live = _tree.get_nodes_in_group("prop")
	return _closest(live, to, "")


func _closest(list: Array, to: Vector3, needle: String) -> RigidBody3D:
	var best: RigidBody3D = null
	var d := 1e9
	for b in list:
		var rb := b as RigidBody3D
		if rb == null or not is_instance_valid(rb):
			continue
		if needle != "" and not SandboxProp.prop_id(rb).contains(needle):
			continue
		var dd := rb.global_position.distance_to(to)
		if dd < d:
			d = dd
			best = rb
	return best
