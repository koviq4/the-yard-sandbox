extends "res://tests/scenarios/contraption_cart.gd"

## THE DUPES TAB — build a machine, put it on the shelf under a name, and take
## it back off the shelf as a working, independent copy.
##
## It **extends `contraption_cart.gd`**, for `tool_duplicate.gd`'s and
## `saveload_cart.gd`'s reason: the machine on the shelf in this file is built
## by exactly the code the canonical contraption test builds it with — every
## weld two clicks of the real Weld tool, every wheel one click of the real
## Wheel tool, the bind keys picked with the mouse wheel — so this scenario
## cannot quietly shelve an easier cart than the one the game is judged on.
## `_build()`, `drive_for()`, `cart_forward()` and `teleport()` are inherited.
##
## WHAT IS BEING PROVED HERE, and what is deliberately left to `dupes_restart`:
##
##   * here — the crosshair capture is the WHOLE machine, the file on disk is
##     versioned twice and says what it holds, the tab lists exactly what is in
##     `user://dupes` and nothing else, a stale file is refused rather than
##     half-restored, clicking a tile arms a ghost of the whole assembly, the
##     click that puts it down is ONE undo step, and the machine that lands is
##     independent of the one it was copied from and drives as far;
##   * `dupes_restart.gd` — a SECOND PROCESS, with nothing in the yard and
##     nothing in memory, finds this file and drives what comes off it. That is
##     the only honest form of "it survives a restart" and it cannot be done in
##     one launch.
##
## THIS FILE CLEARS `user://dupes` ON THE WAY IN. The shelf is player data and
## the checks below count what is on it, so the run starts from a known empty
## one; the two dupes it leaves behind are its own.

const NAME_A := "yard cart"
const KEY_A := "yard_cart"
const NAME_B := "scratch cart"
const KEY_B := "scratch_cart"
const STALE_KEY := "from_an_older_build"

var orig_deck: RigidBody3D
var orig_wheels: Array = []
var orig_uids: Array = []
var copy_deck: RigidBody3D
var copy_wheels: Array = []
var baseline := {}
var paste_ghost_at := Vector3.ZERO
var depth_before_paste := 0


func run() -> void:
	await boot()
	await clear_props()
	Sandbox.cleanup()
	await frames(4)
	_wipe_shelf()
	await _build()
	if wheels.size() != 4:
		check("a cart to shelve", false, "the build failed; nothing to test")
		return
	orig_deck = deck
	orig_wheels = wheels.duplicate()
	for p in Props.all_props():
		orig_uids.append(SandboxProp.ensure_uid(p))
	await _t_baseline()
	await _t_the_tab()
	await _t_capture_and_save()
	await _t_the_file()
	await _t_lists_the_disk()
	await _t_refuses_a_stale_file()
	await _t_arm()
	await _t_paste()
	await _t_independent()
	await _t_drive_the_copy()
	await _t_one_z()
	await _t_leave_one_behind()
	note("dupes complete")


# =====================================================================
#  the shelf, and the menu
# =====================================================================
func _wipe_shelf() -> void:
	DirAccess.make_dir_recursive_absolute(
			ProjectSettings.globalize_path(DupeStore.DIR))
	var d := DirAccess.open(DupeStore.DIR)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)
	DupeStore.forget_cache()


## What is really in `user://dupes`, read here rather than through DupeStore, so
## "the tab lists what is on the disk" is a comparison of two independent
## answers and not of one answer with itself.
func disk_keys() -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open(DupeStore.DIR)
	if d == null:
		return out
	for f in d.get_files():
		if f.ends_with(".json"):
			out.append(f.substr(0, f.length() - 5))
	out.sort()
	return out


func menu() -> SpawnMenu:
	var scene := _tree.current_scene
	return scene.get_node_or_null("SpawnMenu") as SpawnMenu if scene != null else null


func move_to(pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	Input.parse_input_event(e)
	await _tree.process_frame


## The real GUI path: a motion event first so the Control under the point takes
## hover, then press and release at the same point.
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


## Real typed characters. `Scenario.key()` never sets `unicode`, so it cannot
## drive a text field.
func type_text(text: String) -> void:
	for i in text.length():
		var c := text[i]
		for pressed in [true, false]:
			var e := InputEventKey.new()
			e.keycode = c.to_upper().unicode_at(0) as Key
			e.physical_keycode = e.keycode
			e.unicode = c.unicode_at(0)
			e.pressed = pressed
			Input.parse_input_event(e)
			await _tree.process_frame


func tap_q() -> void:
	await key(KEY_Q, true)
	await frames(2)
	await key(KEY_Q, false)
	await frames(3)


func open_dupes_tab() -> bool:
	var m := menu()
	if m == null:
		return false
	if not m.is_open():
		await tap_q()
	await frames(2)
	var tr := m.tab_rect("dupes")
	if tr.size.x <= 0.0:
		return false
	await click_at(tr.get_center())
	await frames(3)
	return m.active_tab() == "dupes"


func centre_of(r: Rect2) -> Vector2:
	return r.get_center()


# =====================================================================
#  1. what the original does, so the copy has something to be measured against
# =====================================================================
func _t_baseline() -> void:
	note("--- the original ----------------------------------------------------")
	var fwd := cart_forward()
	await stand(cart_pos() - fwd * 7.0 + Vector3(0.0, Yard.PLAZA_Y + 1.4, 0.0),
			cart_pos())
	baseline = await drive_for([KEY_1, KEY_3], 4.0)
	note("    4 s on keys 1+3, the ORIGINAL: %.2f m (%.2f m/s)"
			% [baseline["dist"], baseline["speed"]])
	check("the cart drives before it goes on the shelf",
			float(baseline["dist"]) > 9.0, "%.2f m in 4 s" % baseline["dist"])
	await settle([deck], 5.0)
	await teleport(Vector3(0.0, DECK_Y, 0.0), cart_forward())
	await settle([deck], 4.0)


# =====================================================================
#  2. THE TAB EXISTS, AND IT IS HONESTLY EMPTY
# =====================================================================
func _t_the_tab() -> void:
	note("--- the tab ---------------------------------------------------------")
	var m := menu()
	check("the spawn menu is in the scene", m != null)
	if m == null:
		return
	check("§8's tab column carries a Dupes row", SpawnMenu.TABS.has("dupes"),
			"%s" % [SpawnMenu.TABS])
	# Point at the cart's deck FIRST: the capture is taken off the crosshair.
	check("the crosshair is on the cart's deck", await aim_from_ring(deck, 5.0))
	await frames(3)
	var ok := await open_dupes_tab()
	check("clicking the Dupes row opens the Dupes tab", ok, m.active_tab())
	check("...and the shelf starts empty", m.listed_dupes().is_empty(),
			"%s" % [m.listed_dupes()])
	check("...which is what the disk says too", disk_keys().is_empty(),
			"%s" % [disk_keys()])
	await shot("empty_shelf")


# =====================================================================
#  3. THE CROSSHAIR CAPTURES THE WHOLE MACHINE, AND SAVE PUTS IT ON THE SHELF
# =====================================================================
func _t_capture_and_save() -> void:
	note("--- capture and save ------------------------------------------------")
	var m := menu()
	if m == null:
		return
	var whole := SandboxState.assembly_of(deck).size()
	note("    the constraint graph out from the deck is %d bodies" % whole)
	check("the tab staged the WHOLE machine, not the prop under the crosshair",
			m.staged_parts() == whole and whole >= 7,
			"staged %d of %d bodies (%s)" % [m.staged_parts(), whole, m.staged_why()])
	check("...with its constraints", m.staged_links() >= 6,
			"%d links" % m.staged_links())

	# The name field: click it, type into it, and watch the field take it.
	var nr := m.name_field_rect()
	check("the strip draws a name field", nr.size.x > 0.0, "%s" % nr)
	if nr.size.x <= 0.0:
		return
	await click_at(centre_of(nr))
	check("clicking the field focuses it", m.name_focused())
	await type_text(NAME_A)
	check("...and it takes what is typed", m.dupe_name_text() == NAME_A,
			"'%s'" % m.dupe_name_text())
	await shot("named")

	var sr := m.save_button_rect()
	check("the strip draws a Save button", sr.size.x > 0.0, "%s" % sr)
	await click_at(centre_of(sr))
	await frames(12)
	check("Save wrote a file into user://dupes",
			FileAccess.file_exists(DupeStore.path_for(KEY_A)),
			DupeStore.path_for(KEY_A))
	check("...under the name that was typed, sanitised the way a save slot is",
			disk_keys().has(KEY_A), "%s" % [disk_keys()])
	check("...and the tab lists it now", m.listed_dupes().has(KEY_A),
			"%s" % [m.listed_dupes()])
	await frames(4)
	await shot("shelf_with_one")


# =====================================================================
#  4. WHAT IS ACTUALLY IN THE FILE — read off the disk, not out of DupeStore
# =====================================================================
func _t_the_file() -> void:
	note("--- the file --------------------------------------------------------")
	var raw := FileAccess.get_file_as_string(DupeStore.path_for(KEY_A))
	var parsed: Variant = JSON.parse_string(raw)
	check("the file is JSON", typeof(parsed) == TYPE_DICTIONARY,
			"%d bytes" % raw.length())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var w: Dictionary = parsed
	check("IT IS VERSIONED — the wrapper's own format",
			int(w.get("dupe_version", -1)) == DupeStore.VERSION,
			"dupe_version=%s, this build writes %d"
					% [w.get("dupe_version"), DupeStore.VERSION])
	check("...AND the serialiser's, so a reader can refuse it without parsing it",
			int(w.get("state_version", -1)) == SandboxState.VERSION,
			"state_version=%s, SandboxState.VERSION=%d"
					% [w.get("state_version"), SandboxState.VERSION])
	check("it remembers the name the player typed",
			String(w.get("name", "")) == NAME_A, String(w.get("name", "")))
	var data: Dictionary = w.get("data", {})
	var props: Array = data.get("props", [])
	var links: Array = data.get("links", [])
	check("the payload holds every part of the machine",
			props.size() == SandboxState.assembly_of(deck).size(),
			"%d props" % props.size())
	check("...and every constraint between them", links.size() >= 6,
			"%d links" % links.size())
	check("...and the header's counts agree with the payload",
			int(w.get("parts", -1)) == props.size()
					and int(w.get("links", -1)) == links.size(),
			"header %s/%s, payload %d/%d" % [w.get("parts"), w.get("links"),
					props.size(), links.size()])

	# THE THREE THINGS `capture_assembly()` STRIPS. A shelf entry that kept any
	# of them would paste a machine that fought the original for its session id
	# or fired itself across the plaza on the frame it appeared.
	var uids := 0
	var vels := 0
	for e in props:
		var d: Dictionary = e
		if d.has("uid"):
			uids += 1
		if d.has("lv") or d.has("av"):
			vels += 1
	check("no session ids travel with a dupe", uids == 0, "%d props carry one" % uids)
	check("no velocities travel with a dupe", vels == 0, "%d props carry one" % vels)
	var wheel_kinds := 0
	for e in links:
		if String((e as Dictionary).get("kind", "")) == "wheel":
			wheel_kinds += 1
	check("the four wheels are on the shelf as wheels", wheel_kinds == 4,
			"%d wheel links in the payload" % wheel_kinds)

	# The picture. It has to be a FILE: after a restart there is no machine left
	# to render one from.
	check("a thumbnail was written beside it",
			FileAccess.file_exists(DupeStore.thumb_path(KEY_A)),
			DupeStore.thumb_path(KEY_A))
	var img := Image.new()
	if img.load(DupeStore.thumb_path(KEY_A)) == OK:
		var lit := 0
		for y in range(0, img.get_height(), 4):
			for x in range(0, img.get_width(), 4):
				if img.get_pixel(x, y).a > 0.2:
					lit += 1
		var total := (img.get_height() / 4) * (img.get_width() / 4)
		note("    thumbnail %dx%d, %d of %d sampled pixels are the machine"
				% [img.get_width(), img.get_height(), lit, total])
		check("...and it is a picture of something, not an empty frame",
				lit > total / 40, "%d of %d sampled pixels opaque" % [lit, total])
	else:
		check("the thumbnail loads", false, "Image.load failed")


# =====================================================================
#  5. THE TAB LISTS WHAT IS REALLY ON THE DISK — both ways
# =====================================================================
func _t_lists_the_disk() -> void:
	note("--- the tab against the disk ----------------------------------------")
	var m := menu()
	if m == null:
		return
	# Save a second one, so "lists what is on the disk" is a comparison of a set
	# and not of a single item, and so there is something to delete.
	await click_at(centre_of(m.name_field_rect()))
	# NAME_B HAS AN `h` IN IT ON PURPOSE, and this is the defect it reintroduces
	# on every run: `H` is bound to the manual, so before the fix the field took
	# "scratc" and the manual opened over the panel and ate the rest. It is the
	# filter box's bug too — try searching the library for "sheet".
	await type_text(NAME_B)
	check("a bound letter (H opens the manual) types into the field like any other",
			m.dupe_name_text() == NAME_B, "'%s'" % m.dupe_name_text())
	await click_at(centre_of(m.save_button_rect()))
	await frames(12)
	var listed := m.listed_dupes()
	listed.sort()
	check("two saves, two files", disk_keys().size() == 2, "%s" % [disk_keys()])
	check("...and the tab lists exactly them", listed == disk_keys(),
			"tab %s / disk %s" % [listed, disk_keys()])
	await shot("shelf_with_two")

	# ...and the delete pip really deletes the file.
	var dr := m.dupe_delete_rect(KEY_B)
	check("each tile carries a delete pip", dr.size.x > 0.0, "%s" % dr)
	if dr.size.x > 0.0:
		await click_at(centre_of(dr))
		await frames(6)
		check("clicking it takes the file off the disk",
				not FileAccess.file_exists(DupeStore.path_for(KEY_B)),
				"%s" % [disk_keys()])
		check("...and off the tab", not m.listed_dupes().has(KEY_B),
				"%s" % [m.listed_dupes()])


# =====================================================================
#  6. A FILE FROM A FORMAT THIS BUILD DOES NOT READ IS REFUSED WHOLE
# =====================================================================
## The defect is REINTRODUCED on every run — a file claiming a world format this
## build does not speak is written here, by hand — because that is the whole
## reason the format carries a version at all. The save format has already moved
## 1 -> 2 -> 3 in this project and the props' masses twice on top of it; the
## failure this prevents is a cart with three wheels and no explanation, months
## after the player shelved it.
func _t_refuses_a_stale_file() -> void:
	note("--- a stale file ----------------------------------------------------")
	var m := menu()
	if m == null:
		return
	var real: Variant = JSON.parse_string(
			FileAccess.get_file_as_string(DupeStore.path_for(KEY_A)))
	if typeof(real) != TYPE_DICTIONARY:
		check("a real dupe to make a stale copy of", false, DupeStore.path_for(KEY_A))
		return
	var w: Dictionary = real
	w["key"] = STALE_KEY
	w["name"] = "from an older build"
	w["state_version"] = SandboxState.VERSION + 96
	var f := FileAccess.open(DupeStore.path_for(STALE_KEY), FileAccess.WRITE)
	f.store_string(JSON.stringify(w))
	f.close()
	DupeStore.forget_cache()
	m.set_filter(m.filter_text())          ## nudge the grid to rebuild
	await frames(4)
	await open_dupes_tab()
	await frames(4)

	var head := DupeStore.head(STALE_KEY)
	check("a dupe from a format this build does not read is refused",
			not bool(head["ok"]), "%s" % head)
	check("...and it says why, in words", String(head["why"]).contains("v%d"
			% (SandboxState.VERSION + 96)), String(head["why"]))
	check("...and reading it hands back nothing at all",
			DupeStore.read(STALE_KEY).is_empty())
	check("...but it is still LISTED, so the player can see it and delete it",
			m.listed_dupes().has(STALE_KEY), "%s" % [m.listed_dupes()])
	await shot("stale_file_refused")
	DupeStore.erase(STALE_KEY)
	m.set_filter(m.filter_text())
	await frames(4)


# =====================================================================
#  7. ONE CLICK ARMS THE WHOLE ASSEMBLY AS A GHOST
# =====================================================================
func _t_arm() -> void:
	note("--- arming ----------------------------------------------------------")
	var m := menu()
	if m == null:
		return
	await open_dupes_tab()
	await frames(4)
	var tr := m.dupe_tile_rect(KEY_A)
	check("the dupe has a tile you can click", tr.size.x > 0.0, "%s" % tr)
	if tr.size.x <= 0.0:
		return
	await click_at(centre_of(tr))
	await frames(6)
	check("clicking it shuts the panel and hands you the machine",
			not m.is_open() and m.placing_key() == KEY_A,
			"open=%s placing='%s'" % [m.is_open(), m.placing_key()])
	check("...as a ghost of the WHOLE assembly, not one mesh",
			m.dupe_ghost_visible() and m.dupe_ghost_parts() == m.placing_parts(),
			"%d ghost meshes for %d parts"
					% [m.dupe_ghost_parts(), m.placing_parts()])
	check("...with a line on screen saying what to do with it",
			m.place_hud_visible())


# =====================================================================
#  8. AND THE NEXT CLICK PUTS IT DOWN — as ONE act
# =====================================================================
func _t_paste() -> void:
	note("--- pasting ---------------------------------------------------------")
	var m := menu()
	if m == null or m.placing_key() == "":
		check("something armed to paste", false)
		return
	var props_before := Props.all_props().size()
	var links_before := ToolConstraint.all(_tree).size()
	depth_before_paste = Sandbox.undo_depth()

	var target := Vector3(0.0, Yard.PLAZA_Y, 6.0)
	await stand(target - Vector3(0.0, 0.0, 5.0) + Vector3(0.0, Yard.PLAZA_Y + 1.6, 0.0),
			target)
	await frames(6)
	paste_ghost_at = m.dupe_paste_transform().origin
	await shot("ghost_before_placing")
	await click(MOUSE_BUTTON_LEFT)
	await frames(12)

	check("the click doubled the props",
			Props.all_props().size() == props_before * 2,
			"%d -> %d" % [props_before, Props.all_props().size()])
	check("...and the constraints",
			ToolConstraint.all(_tree).size() == links_before * 2,
			"%d -> %d" % [links_before, ToolConstraint.all(_tree).size()])
	check("PASTING A DUPE IS ONE UNDO STEP, not seven",
			Sandbox.undo_depth() == depth_before_paste + 1,
			"%d -> %d: %s" % [depth_before_paste, Sandbox.undo_depth(),
					Sandbox.undo_labels()])
	check("...and it stays armed, so you can lay a second one",
			m.placing_key() == KEY_A and m.placed_count() == 1,
			"placed %d" % m.placed_count())

	var seen := {}
	for u in orig_uids:
		seen[int(u)] = true
	copy_deck = null
	for p in Props.all_props():
		if seen.has(SandboxProp.uid_of(p)):
			continue
		if SandboxProp.prop_id(p) == "prop_chassis_plate_metal":
			copy_deck = p
	check("the pasted machine has a deck of its own", copy_deck != null)
	if copy_deck == null:
		return
	copy_wheels = []
	for w in links_of(WheelLink.KIND):
		var wl := w as WheelLink
		if WeldLink.root_of(wl.mount_body()) == copy_deck:
			copy_wheels.append(wl)
	check("all four wheels came off the shelf with it", copy_wheels.size() == 4,
			"%d wheels hinged to the pasted chassis" % copy_wheels.size())
	var lefts := 0
	var rights := 0
	for w in copy_wheels:
		var wl := w as WheelLink
		if wl.slot == 1:
			lefts += 1
		elif wl.slot == 3:
			rights += 1
		check("...at the torque it was placed with",
				is_equal_approx(wl.torque, WheelLink.TORQUE_DEFAULT),
				"%.1f N*m" % wl.torque)
	check("...on the number keys it was bound to — two on 1, two on 3",
			lefts == 2 and rights == 2, "%d left, %d right" % [lefts, rights])

	await settle([copy_deck], 5.0)
	var flat := Vector2(copy_deck.global_position.x - paste_ghost_at.x,
			copy_deck.global_position.z - paste_ghost_at.z).length()
	note("    the ghost stood at %s; the machine settled at %s"
			% [paste_ghost_at, copy_deck.global_position])
	check("it landed where the ghost was standing", flat < 0.35,
			"%.3f m off in the horizontal" % flat)
	check("...on its tyres rather than on its belly",
			absf(copy_deck.global_position.y - DECK_Y) < 0.06,
			"deck y=%.4f, built at %.4f" % [copy_deck.global_position.y, DECK_Y])
	check("...and it did not launch itself on the frame it appeared",
			copy_deck.linear_velocity.length() < 0.6,
			"%.3f m/s" % copy_deck.linear_velocity.length())
	# Put the ghost away before the photograph, so the frame is of two machines.
	await click(MOUSE_BUTTON_RIGHT)
	await frames(4)
	check("RMB puts the machine back on the shelf", m.placing_key() == "")
	await stand(Vector3(-7.5, Yard.PLAZA_Y + 2.2, 3.0), Vector3(0.0, Yard.PLAZA_Y, 3.0))
	await shot("two_carts")


# =====================================================================
#  9. INDEPENDENT — the Duplicator wave's bar, held
# =====================================================================
func _t_independent() -> void:
	note("--- independence ----------------------------------------------------")
	if copy_deck == null:
		return
	var shared: Array = []
	for w in copy_wheels:
		for ow in orig_wheels:
			if w == ow or (w as WheelLink).body_a == (ow as WheelLink).body_a:
				shared.append(w)
	check("no wheel, and no wheel link, is shared with the original",
			shared.is_empty(), "%d shared" % shared.size())
	check("the two decks are not in the same weld group",
			not WeldLink.group_of(copy_deck).has(orig_deck),
			"%s" % [WeldLink.group_of(copy_deck)])
	check("the two chassis are separate simulated bodies",
			WeldLink.root_of(copy_deck) != WeldLink.root_of(orig_deck))
	check("...and the copy has its own session id",
			SandboxProp.uid_of(copy_deck) != SandboxProp.uid_of(orig_deck),
			"%d vs %d" % [SandboxProp.uid_of(copy_deck),
					SandboxProp.uid_of(orig_deck)])

	var orig_at := orig_deck.global_position
	copy_deck.apply_central_impulse(Vector3(0.0, 0.0, 1.0) * 900.0)
	await frames(30)
	await settle([copy_deck, orig_deck], 5.0)
	var moved := orig_deck.global_position.distance_to(orig_at)
	note("    the copy took a 900 N*s shove and moved %.2f m"
			% copy_deck.global_position.distance_to(Vector3(0.0, DECK_Y, 6.0)))
	check("SHOVING THE COPY DOES NOT MOVE THE ORIGINAL", moved < 0.05,
			"the original moved %.4f m" % moved)


# =====================================================================
#  10. THE HEADLINE: DRIVE WHAT CAME OFF THE SHELF
# =====================================================================
func _t_drive_the_copy() -> void:
	note("--- driving it ------------------------------------------------------")
	if copy_deck == null or copy_wheels.size() != 4:
		check("a pasted cart to drive", false)
		return
	deck = copy_deck
	wheels = copy_wheels
	for u in orig_uids:
		var p := SandboxProp.by_uid(_tree, "prop", int(u)) as RigidBody3D
		if p != null and is_instance_valid(p):
			p.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
			p.freeze = true
	await teleport(Vector3(0.0, DECK_Y, 6.0), Vector3.RIGHT)
	await settle([deck], 4.0)

	var fwd := cart_forward()
	check("the pasted wheels agree which way is forward", fwd.length() > 0.9,
			"%s" % fwd)
	await stand(cart_pos() - fwd * 7.0 + Vector3(0.0, Yard.PLAZA_Y + 1.4, 0.0),
			cart_pos())
	var r := await drive_for([KEY_1, KEY_3], 4.0)
	var along := (r["delta"] as Vector3).dot(fwd)
	note("    4 s on keys 1+3, OFF THE SHELF: %.2f m (%.2f m/s), %.2f m along the nose"
			% [r["dist"], r["speed"], along])
	note("    the original went %.2f m over the same manoeuvre; that is %.1f%% of it"
			% [baseline["dist"],
					100.0 * float(r["dist"]) / maxf(float(baseline["dist"]), 0.001)])
	await shot("driving_the_dupe")
	check("A MACHINE OFF THE SHELF DRIVES ON THE NUMBER KEYS",
			float(r["dist"]) > 9.0, "%.2f m in 4 s" % r["dist"])
	check("...as far as the machine it was copied from",
			float(r["dist"]) > float(baseline["dist"]) * 0.85,
			"%.2f m against %.2f m" % [r["dist"], baseline["dist"]])
	check("...in the direction it is facing", along > float(r["dist"]) * 0.97,
			"%.2f m along a %.2f m trip" % [along, r["dist"]])
	check("...without shaking itself apart", float(r["tilt"]) < 6.0,
			"%.2f deg of tilt" % r["tilt"])
	await settle([deck], 5.0)
	var rev := await drive_for([KEY_2, KEY_4], 3.0)
	var back_along := (rev["delta"] as Vector3).dot(fwd)
	note("    3 s on keys 2+4: %.2f m, %.2f m of it backwards"
			% [rev["dist"], -back_along])
	check("keys 2 and 4 back it up — all four slots came off the shelf",
			back_along < -4.0, "%.2f m along the nose" % back_along)
	await settle([deck], 5.0)


# =====================================================================
#  11. ...AND ONE Z TAKES THE WHOLE THING BACK OUT
# =====================================================================
func _t_one_z() -> void:
	note("--- undoing the paste -----------------------------------------------")
	if copy_deck == null:
		return
	await settle([deck], 4.0)
	var before := Props.all_props().size()
	await tap(KEY_Z)
	await frames(10)
	check("ONE press of Z takes the whole pasted machine out",
			not is_instance_valid(copy_deck),
			"%d props left of %d" % [Props.all_props().size(), before])
	var left := 0
	for p in Props.all_props():
		if not orig_uids.has(SandboxProp.uid_of(p)):
			left += 1
	check("...with nothing of it left behind", left == 0,
			"%d orphaned parts" % left)
	check("...and the original is untouched",
			is_instance_valid(orig_deck)
					and WeldLink.group_of(orig_deck).size() == 3,
			"%d welded parts left on the original"
					% (WeldLink.group_of(orig_deck).size()
							if is_instance_valid(orig_deck) else -1))
	check("...and the SHELF still holds it — undo took back a paste, not a save",
			FileAccess.file_exists(DupeStore.path_for(KEY_A)),
			"%s" % [disk_keys()])
	await shot("undone")


# =====================================================================
#  12. what the next process will find
# =====================================================================
func _t_leave_one_behind() -> void:
	var keys := disk_keys()
	note("    leaving %s on the shelf for dupes_restart.gd" % [keys])
	check("exactly one dupe is left on the shelf for the next process",
			keys.size() == 1 and keys[0] == KEY_A, "%s" % [keys])
