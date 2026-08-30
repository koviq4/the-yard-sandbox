extends ToolScenario
## CLEANUP (X, twice) — CLEAR EVERYTHING THE PLAYER MADE, AND NOTHING ELSE.
##
## The brief's bar has four parts and this scenario checks all four against a
## world with one of everything in it: three crates, a weld, a rope, a wheel, a
## thruster, a balloon, a button and a live charge, with four things bound to
## number keys.
##
##   1. **Everything the player spawned goes.** Props, tool entities, every
##      constraint, every binding.
##   2. **The Yard does not.** Nothing the map is made of is in group `prop`,
##      which is exactly why that group is the definition of "spawned" here -
##      so the check is that the plaza is still under the player's feet and the
##      Yard still has its geometry afterwards.
##   3. **No errors and no dangling references.** Constraints are broken before
##      the bodies they point at are freed, and the Grip Beam is made to let go
##      of anything it is carrying first.
##   4. **The undo stack is left coherent.** Every entry on it named a world
##      that no longer exists. Emptying it entirely would make an accidental
##      cleanup unrecoverable; leaving the entries would make the very next Z
##      the "skipped step" failure. So the stack is replaced by exactly ONE
##      entry - the captured world - and Z puts the yard back.
##
## X TWICE, NOT ONCE. A single unmodified key that deletes an afternoon's work
## is a key somebody presses by accident exactly once. The first press asks and
## the second confirms, inside the 2.5 s its own toast is on screen.

var p1: RigidBody3D
var p2: RigidBody3D
var p3: RigidBody3D
var uids: Array = []
var places: Array = []
var before := ""


func run() -> void:
	await boot()
	await _reset()
	await _build()
	await _t_confirm()
	await _t_clears()
	await _t_yard_survives()
	await _t_undo_brings_it_back()
	await _t_nothing_to_clean()
	await _t_while_held()
	note("cleanup complete")


func _reset() -> void:
	await clear_props()
	Sandbox.cleanup()
	await frames(4)


func put(id: String, x: float, z: float) -> RigidBody3D:
	var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
	var at := Vector3(x, Yard.PLAZA_Y + half + 0.01, z)
	var body := Props.spawn(id, Transform3D(Basis.IDENTITY, at))
	body.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	body.freeze = true
	body.set_meta("gripbeam_frozen", true)
	await frames(2)
	body.global_transform = Transform3D(Basis.IDENTITY, at)
	await frames(2)
	return body


## Everything that has to come back, as one comparable string.
func sig() -> String:
	var ids: Array = []
	for p in Props.all_props():
		ids.append(SandboxProp.prop_id(p))
	ids.sort()
	var links := {}
	for c in ToolConstraint.all(_tree):
		links[(c as ToolConstraint).kind] = int(links.get((c as ToolConstraint).kind, 0)) + 1
	var kinds: Array = links.keys()
	kinds.sort()
	var lparts: Array = []
	for k in kinds:
		lparts.append("%s:%d" % [k, links[k]])
	return "props[%s] links[%s]" % [", ".join(PackedStringArray(ids)),
			", ".join(PackedStringArray(lparts))]


# =====================================================================
#  one of everything
# =====================================================================
func _build() -> void:
	note("--- building a world with one of everything in it ---------------------")
	p1 = await put("prop_crate_wood", 0.0, 0.0)
	p2 = await put("prop_crate_metal", 0.0, 1.15)
	p3 = await put("prop_crate_wood_large", 3.4, 1.15)

	check("cycled to the Weld tool", await pick_tool("Weld"), mount.active_name())
	check("welded two crates", await click_prop(p1, 4.2) and await click_prop(p2, 4.2)
			and constraints_of("weld") == 1, "%d welds" % constraints_of("weld"))

	check("cycled to the Rope tool", await pick_tool("Rope"), mount.active_name())
	check("roped the second to the third",
			await click_prop(p2, 4.2) and await click_prop(p3, 4.6)
					and constraints_of("rope") == 1, "%d ropes" % constraints_of("rope"))

	check("cycled to the Wheel tool", await pick_tool("Wheel"), mount.active_name())
	check("bolted on a wheel", not (await click_face(p1, Vector3.LEFT)).is_empty()
			and links_of("wheel").size() == 1, "%d wheels" % links_of("wheel").size())

	check("cycled to the Thruster tool", await pick_tool("Thruster"), mount.active_name())
	check("mounted a thruster", not (await click_face(p3, Vector3.RIGHT)).is_empty()
			and links_of("thruster").size() == 1,
			"%d thrusters" % links_of("thruster").size())

	check("cycled to the Balloon tool", await pick_tool("Balloon"), mount.active_name())
	check("tied on a balloon", not (await click_top(p2)).is_empty()
			and links_of("balloon").size() == 1,
			"%d balloons" % links_of("balloon").size())

	# The button and the charge go on the plaza itself - both tools allow it, and
	# it makes the point that cleanup takes things that are stuck to the WORLD
	# as well as things bolted to props.
	check("cycled to the Button tool", await pick_tool("Button"), mount.active_name())
	check("stuck a button on the plaza", await _click_ground(Vector3(6.0, Yard.PLAZA_Y, 0.0))
			and links_of("button").size() == 1, "%d buttons" % links_of("button").size())

	check("cycled to the Dynamite tool", await pick_tool("Dynamite"), mount.active_name())
	check("planted a charge on the plaza", await _click_ground(Vector3(6.0, Yard.PLAZA_Y, 2.2))
			and links_of("charge").size() == 1, "%d charges" % links_of("charge").size())

	uids = [SandboxProp.ensure_uid(p1), SandboxProp.ensure_uid(p2),
			SandboxProp.ensure_uid(p3)]
	places = [p1.global_position, p2.global_position, p3.global_position]
	before = sig()
	note("    world: %s" % before)
	note("    bindings: %s" % [bus().slot_map()])
	check("the binding panel has rows on it", not bus().slot_map().is_empty(),
			"%s" % [bus().slot_map()])
	await shot("built")


## Aim at a spot on the plaza and click it. The tools that allow a world mount
## (button, dynamite) are placed this way.
func _click_ground(at: Vector3) -> bool:
	for back in [1.9, 2.6, 1.4, 3.2]:
		await stand(at + Vector3(back, Yard.PLAZA_Y + 0.05, 0.0), at)
		await aim_at(at)
		var hit := mount.aim()
		if hit.is_empty():
			continue
		if SandboxTool.body_of_collider(hit.get("collider")) != null:
			continue                        # that is a prop, not the ground
		await click(MOUSE_BUTTON_LEFT)
		await frames(6)
		return true
	return false


# =====================================================================
#  1. the first X asks
# =====================================================================
func _t_confirm() -> void:
	note("--- the confirm ------------------------------------------------------")
	var n := Props.all_props().size()
	await tap(KEY_X)
	await frames(4)
	check("one press of X does NOT clear the yard",
			Props.all_props().size() == n, "%d -> %d props"
					% [n, Props.all_props().size()])
	check("...it asks", _toast_says("press x again"),
			"%s" % [Sandbox.toasts().rows()])
	await shot("confirm")


# =====================================================================
#  2. the second one does it
# =====================================================================
func _t_clears() -> void:
	note("--- the clear --------------------------------------------------------")
	await tap(KEY_X)
	await frames(8)
	await shot("cleared")
	check("every spawned prop is gone", Props.all_props().is_empty(),
			"%d left: %s" % [Props.all_props().size(), sig()])
	check("...every tool entity with them", ToolEntity.all(_tree).is_empty(),
			"%d entities left" % ToolEntity.all(_tree).size())
	check("...and every constraint", ToolConstraint.all(_tree).is_empty(),
			"%d constraints left" % ToolConstraint.all(_tree).size())
	check("...and the binding panel is empty", bus().slot_map().is_empty(),
			"%s" % [bus().slot_map()])
	check("it says what it did", _toast_says("cleanup"),
			"%s" % [Sandbox.toasts().rows()])


# =====================================================================
#  3. the Yard is not the player's to clear
# =====================================================================
func _t_yard_survives() -> void:
	note("--- the yard ---------------------------------------------------------")
	var yard: Node = world.get_node_or_null("Yard")
	check("the Yard is still in the scene", yard != null and is_instance_valid(yard))
	check("...with its geometry", yard != null and yard.get_child_count() > 0,
			"%d children" % (yard.get_child_count() if yard != null else -1))
	# ...and it is still solid: a ray straight down from head height finds it.
	await stand(Vector3(0.0, Yard.PLAZA_Y + 1.7, 0.0), Vector3(0.0, Yard.PLAZA_Y, 4.0))
	var q := PhysicsRayQueryParameters3D.create(
			Vector3(0.0, Yard.PLAZA_Y + 1.5, 0.0), Vector3(0.0, Yard.PLAZA_Y - 1.0, 0.0))
	q.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	check("...and the plaza is still under the player's feet", not hit.is_empty(),
			"%s" % [hit.get("collider")])
	check("the player is still standing on it", player.global_position.y
			> Yard.PLAZA_Y - 1.0, "y=%.3f" % player.global_position.y)


# =====================================================================
#  4. the stack is left coherent — one entry, and it is the whole world
# =====================================================================
func _t_undo_brings_it_back() -> void:
	note("--- the undo stack after a cleanup -----------------------------------")
	check("the stack is exactly one entry deep", Sandbox.undo_depth() == 1,
			"depth %d: %s" % [Sandbox.undo_depth(), Sandbox.undo_labels()])
	await tap(KEY_Z)
	await frames(10)
	await shot("undone")
	check("Z after a cleanup puts the whole world back", sig() == before,
			"got %s / want %s" % [sig(), before])
	check("...including the bindings", not bus().slot_map().is_empty(),
			"%s" % [bus().slot_map()])

	var moved := 0
	var worst := 0.0
	for i in uids.size():
		var b := SandboxProp.by_uid(_tree, "prop", int(uids[i])) as RigidBody3D
		if b == null:
			moved += 1
			continue
		var d: float = b.global_position.distance_to(places[i])
		worst = maxf(worst, d)
		if d > 0.002:
			moved += 1
	check("...with every crate back where it was, and still itself", moved == 0,
			"%d wrong, worst %.6f m" % [moved, worst])
	check("...and the stack is empty afterwards", Sandbox.undo_depth() == 0,
			"depth %d" % Sandbox.undo_depth())

	# Clear it again for the rest of the scenario, and check the second cleanup
	# behaves exactly like the first.
	await tap(KEY_X)
	await tap(KEY_X)
	await frames(8)
	check("a second cleanup clears the restored world too",
			Props.all_props().is_empty() and ToolConstraint.all(_tree).is_empty(),
			"%s" % sig())


# =====================================================================
#  5. cleaning an empty yard
# =====================================================================
func _t_nothing_to_clean() -> void:
	note("--- cleaning nothing -------------------------------------------------")
	# The yard is empty and the stack holds the one restore entry the cleanup
	# above left. NOT undone here on purpose: Z would put the eight props back
	# and this test would be cleaning a full yard again.
	var depth := Sandbox.undo_depth()
	await tap(KEY_X)
	await frames(4)
	check("X on an empty yard refuses instead of arming",
			_toast_says("nothing to clean"), "%s" % [Sandbox.toasts().rows()])
	check("...and does not touch the stack", Sandbox.undo_depth() == depth,
			"%d -> %d" % [depth, Sandbox.undo_depth()])


# =====================================================================
#  6. cleaning up while the beam is carrying something
# =====================================================================
func _t_while_held() -> void:
	note("--- cleaning up with a prop in your hands -----------------------------")
	await _reset()
	var crate := await put("prop_crate_wood", 0.0, 0.0)
	crate.freeze = false
	crate.set_meta("gripbeam_frozen", false)
	await settle([crate], 3.0)
	await pick_tool("Grip Beam")
	check("the crosshair is on the crate", await aim_from_ring(crate, 3.4))
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(8)
	check("the beam has it", beam.held_body() == crate)
	await tap(KEY_X)
	await tap(KEY_X)
	await frames(8)
	check("cleanup takes the prop out of your hands",
			Props.all_props().is_empty(), "%d props" % Props.all_props().size())
	check("...and the beam knows it is empty-handed", beam.held_body() == null,
			"holding %s" % beam.held_body())
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(4)


func _toast_says(text: String) -> bool:
	for r in Sandbox.toasts().rows():
		if String(r).to_lower().contains(text.to_lower()):
			return true
	return false
