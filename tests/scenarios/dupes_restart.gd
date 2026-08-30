extends "res://tests/scenarios/contraption_cart.gd"

## THE RESTART HALF OF THE DUPES TAB — and it is a separate file for the one
## reason that matters: **it has to be a separate PROCESS.**
##
## `dupes.gd` builds a cart with the real tools, shelves it under a name, pastes
## it and drives it, and leaves exactly one file in `user://dupes`. This file
## runs in a Godot that never saw that cart: nothing is in the yard, nothing is
## in memory, no `DupeStore` cache is warm, and the only thing connecting the two
## runs is the bytes on the disk. It finds that file through the real spawn menu,
## clicks the real tile, places the real ghost, and drives what comes out.
##
## There is no way to prove "it survives a restart" inside one launch, and a
## check that cleared a cache and called it a restart would be a check that
## passes on a build where nothing is written to the disk at all.
##
## It inherits `contraption_cart.gd` for `drive_for()`, `cart_forward()` and
## `teleport()` — the SAME measurement code the canonical cart is judged with —
## and it deliberately never calls `_build()`. If a cart appears in this yard,
## something on the shelf put it there.

const KEY_A := "yard_cart"

var pasted_deck: RigidBody3D
var pasted_wheels: Array = []


func run() -> void:
	await boot()
	await clear_props()
	Sandbox.cleanup()
	await frames(6)
	await _t_a_cold_start()
	if not FileAccess.file_exists(DupeStore.path_for(KEY_A)):
		check("something on the shelf to restore", false,
				"run tests/scenarios/dupes.gd first — it writes the file this reads")
		return
	await _t_the_shelf_is_there()
	await _t_place_it()
	await _t_drive_it()
	note("dupes_restart complete")


func menu() -> SpawnMenu:
	var scene := _tree.current_scene
	return scene.get_node_or_null("SpawnMenu") as SpawnMenu if scene != null else null


func move_to(pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	Input.parse_input_event(e)
	await _tree.process_frame


func click_at(pos: Vector2) -> void:
	await move_to(pos)
	await frames(1)
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		Input.parse_input_event(e)
		await _tree.process_frame
	await frames(1)


func tap_q() -> void:
	await key(KEY_Q, true)
	await frames(2)
	await key(KEY_Q, false)
	await frames(3)


# =====================================================================
#  1. NOTHING IN THIS YARD AND NOTHING IN THIS PROCESS
# =====================================================================
func _t_a_cold_start() -> void:
	note("--- a cold start ----------------------------------------------------")
	check("this process built nothing: the yard has no props at all",
			Props.all_props().is_empty(), "%d props" % Props.all_props().size())
	check("...and no constraints", ToolConstraint.all(_tree).is_empty(),
			"%d links" % ToolConstraint.all(_tree).size())
	# The file was written by a DIFFERENT Godot. Its modification time is before
	# this process was started, which is the closest a scenario can come to
	# saying "an earlier session left this here" from the inside.
	var mtime := int(FileAccess.get_modified_time(DupeStore.path_for(KEY_A)))
	var now := int(Time.get_unix_time_from_system())
	var boot_age := int(Time.get_ticks_msec() / 1000)
	note("    %s was written %d s ago; this process is %d s old"
			% [DupeStore.path_for(KEY_A), now - mtime, boot_age])
	check("THE FILE PREDATES THIS PROCESS", mtime < now - boot_age,
			"written %d s ago, process %d s old" % [now - mtime, boot_age])


# =====================================================================
#  2. THE TAB FINDS IT
# =====================================================================
func _t_the_shelf_is_there() -> void:
	note("--- the shelf, cold -------------------------------------------------")
	var m := menu()
	check("the spawn menu is in the scene", m != null)
	if m == null:
		return
	await stand(Vector3(-6.0, Yard.PLAZA_Y + 1.7, 0.0), Vector3(2.0, Yard.PLAZA_Y, 0.0))
	await tap_q()
	await frames(3)
	var tr := m.tab_rect("dupes")
	check("the Dupes row is in the tab column", tr.size.x > 0.0, "%s" % tr)
	await click_at(tr.get_center())
	await frames(4)
	check("clicking it opens the Dupes tab", m.active_tab() == "dupes",
			m.active_tab())
	check("A DUPE SAVED BY AN EARLIER SESSION IS ON THE SHELF",
			m.listed_dupes().has(KEY_A), "%s" % [m.listed_dupes()])
	var head := DupeStore.head(KEY_A)
	check("...and this build can read it",
			bool(head["ok"]), "%s" % head)
	check("...and it still knows what it holds",
			int(head["parts"]) >= 7 and int(head["links"]) >= 6,
			"%d parts, %d links, saved %s"
					% [head["parts"], head["links"], head["saved_at"]])
	check("...and the picture came off the disk with it",
			DupeStore.thumb_texture(KEY_A) != null)
	await shot("shelf_after_restart")


# =====================================================================
#  3. AND IT COMES BACK AS A MACHINE
# =====================================================================
func _t_place_it() -> void:
	note("--- placing it ------------------------------------------------------")
	var m := menu()
	if m == null:
		return
	var tr := m.dupe_tile_rect(KEY_A)
	check("it has a tile", tr.size.x > 0.0, "%s" % tr)
	if tr.size.x <= 0.0:
		return
	await click_at(tr.get_center())
	await frames(6)
	check("clicking it arms the whole machine as a ghost",
			m.placing_key() == KEY_A and m.dupe_ghost_visible()
					and m.dupe_ghost_parts() == m.placing_parts(),
			"%d ghost meshes for %d parts"
					% [m.dupe_ghost_parts(), m.placing_parts()])

	var target := Vector3(0.0, Yard.PLAZA_Y, 0.0)
	await stand(target - Vector3(5.0, 0.0, 0.0) + Vector3(0.0, Yard.PLAZA_Y + 1.6, 0.0),
			target)
	await frames(8)
	var ghost_at := m.dupe_paste_transform().origin
	await shot("ghost_after_restart")
	await click(MOUSE_BUTTON_LEFT)
	await frames(12)

	check("...and the click builds it out of nothing but the file",
			Props.all_props().size() >= 7,
			"%d props now in a yard that had none" % Props.all_props().size())
	check("...as ONE undo step", Sandbox.undo_depth() == 1,
			"%d: %s" % [Sandbox.undo_depth(), Sandbox.undo_labels()])
	for p in Props.all_props():
		if SandboxProp.prop_id(p) == "prop_chassis_plate_metal":
			pasted_deck = p
	check("there is a chassis", pasted_deck != null)
	if pasted_deck == null:
		return
	pasted_wheels = links_of(WheelLink.KIND)
	check("four wheels came back with it", pasted_wheels.size() == 4,
			"%d wheels" % pasted_wheels.size())
	check("...and both welds, so the chassis is one rigid body",
			constraints_of("weld") == 2 and WeldLink.group_of(pasted_deck).size() == 3,
			"%d welds, %d welded parts"
					% [constraints_of("weld"), WeldLink.group_of(pasted_deck).size()])
	var lefts := 0
	var rights := 0
	for w in pasted_wheels:
		var wl := w as WheelLink
		if wl.slot == 1:
			lefts += 1
		elif wl.slot == 3:
			rights += 1
	check("...on the number keys it was bound to in the other session",
			lefts == 2 and rights == 2, "%d on 1, %d on 3" % [lefts, rights])
	await settle([pasted_deck], 6.0)
	var flat := Vector2(pasted_deck.global_position.x - ghost_at.x,
			pasted_deck.global_position.z - ghost_at.z).length()
	check("it stands where the ghost stood", flat < 0.35,
			"%.3f m off in the horizontal" % flat)
	check("...on its tyres rather than on its belly",
			absf(pasted_deck.global_position.y - DECK_Y) < 0.06,
			"deck y=%.4f, built at %.4f" % [pasted_deck.global_position.y, DECK_Y])
	await click(MOUSE_BUTTON_RIGHT)
	await frames(4)
	await stand(Vector3(-6.5, Yard.PLAZA_Y + 2.0, 3.5), Vector3(0.0, Yard.PLAZA_Y, 0.0))
	await shot("restored_from_the_shelf")


# =====================================================================
#  4. THE HEADLINE: DRIVE IT
# =====================================================================
func _t_drive_it() -> void:
	note("--- driving it ------------------------------------------------------")
	if pasted_deck == null or pasted_wheels.size() != 4:
		check("a machine to drive", false)
		return
	deck = pasted_deck
	wheels = pasted_wheels
	await teleport(Vector3(0.0, DECK_Y, 0.0), Vector3.RIGHT)
	await settle([deck], 4.0)
	var fwd := cart_forward()
	check("the restored wheels agree which way is forward", fwd.length() > 0.9,
			"%s" % fwd)
	await stand(cart_pos() - fwd * 7.0 + Vector3(0.0, Yard.PLAZA_Y + 1.4, 0.0),
			cart_pos())
	var r := await drive_for([KEY_1, KEY_3], 4.0)
	var along := (r["delta"] as Vector3).dot(fwd)
	note("    4 s on keys 1+3, OFF A SHELF WRITTEN BY ANOTHER PROCESS: %.2f m (%.2f m/s), %.2f m along the nose"
			% [r["dist"], r["speed"], along])
	await shot("driving_after_restart")
	check("A MACHINE SHELVED IN AN EARLIER SESSION DRIVES",
			float(r["dist"]) > 9.0, "%.2f m in 4 s" % r["dist"])
	check("...in the direction it is facing", along > float(r["dist"]) * 0.97,
			"%.2f m along a %.2f m trip" % [along, r["dist"]])
	check("...without shaking itself apart", float(r["tilt"]) < 6.0,
			"%.2f deg of tilt" % r["tilt"])
	await settle([deck], 5.0)
	var rev := await drive_for([KEY_2, KEY_4], 3.0)
	var back := (rev["delta"] as Vector3).dot(fwd)
	note("    3 s on keys 2+4: %.2f m, %.2f m of it backwards" % [rev["dist"], -back])
	check("...and keys 2 and 4 back it up", back < -4.0,
			"%.2f m along the nose" % back)
	await settle([deck], 5.0)
	await shot("after_the_drive")
