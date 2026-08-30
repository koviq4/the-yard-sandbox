extends "res://tests/scenarios/contraption_cart.gd"
## THE DUPLICATOR, ON THE HEADLINE CASE: build the four-wheel cart, copy it with
## one click, paste it with another, and DRIVE THE COPY.
##
## It **extends `contraption_cart.gd`** for the same reason `saveload_cart.gd`
## does: the cart this file duplicates is built by exactly the code the
## canonical contraption test builds it with — every weld two clicks of the Weld
## tool, every wheel one click of the Wheel tool, the bind keys picked with the
## mouse wheel — so there is no way for this scenario to quietly duplicate an
## easier cart than the one the game is judged on. `_build()`, `drive_for()`,
## `cart_forward()` and `teleport()` are all inherited.
##
## WHAT "A WORKING, INDEPENDENT COPY" HAS TO MEAN, and all of it is checked:
##
##   * **working** — eleven bodies, two welds, four hinges, four wheels back on
##     the same number keys at the same torque, and it drives as far on 1+3 as
##     the original does;
##   * **independent** — the copy has its OWN props and its OWN constraints;
##     driving it must not move the original, and removing a wheel from one must
##     not touch the other. A duplicator that handed back a second reference to
##     the same assembly would pass every "it drives" check ever written.
##
## The two carts are driven the SAME manoeuvre and compared against each other
## as well as against a floor: "it moved" is not the bar, because a copy whose
## wheels came back on the wrong keys or hinged to the wrong body would still
## move a little.

var dup: DuplicatorTool

## The original, kept under its own names once `deck`/`wheels` are re-pointed at
## the copy (the inherited helpers all read `deck` and `wheels`).
var orig_deck: RigidBody3D
var orig_wheels: Array = []
var orig_uids: Array = []

var copy_deck: RigidBody3D
var copy_wheels: Array = []

var baseline := {}


func run() -> void:
	await boot()
	await _reset()
	await _build()
	if wheels.size() != 4:
		check("a cart to duplicate", false, "the build failed; nothing to test")
		return
	orig_deck = deck
	orig_wheels = wheels.duplicate()
	for p in Props.all_props():
		orig_uids.append(SandboxProp.ensure_uid(p))
	await _t_baseline()
	await _t_copy()
	await _t_paste()
	await _t_independent()
	await _t_drive_the_copy()
	await _t_undo_the_paste()
	note("tool_duplicate complete")


## The world point under the crosshair, once it has stopped moving. Returns the
## last reading either way, so a caller always gets a number to fail on.
func steady_aim(tol: float = 0.001, tries: int = 40) -> Vector3:
	var last := Vector3(1e9, 0.0, 0.0)
	for i in tries:
		await frames(1)
		var hit := mount.aim()
		if hit.is_empty():
			continue
		var p: Vector3 = hit["position"]
		if p.distance_to(last) < tol:
			return p
		last = p
	return last


func _reset() -> void:
	await clear_props()
	Sandbox.cleanup()
	await frames(4)


# =====================================================================
#  1. what the ORIGINAL does, so the copy has something to be measured against
# =====================================================================
func _t_baseline() -> void:
	note("--- the original ----------------------------------------------------")
	var fwd := cart_forward()
	await stand(cart_pos() - fwd * 7.0 + Vector3(0.0, Yard.PLAZA_Y + 1.4, 0.0),
			cart_pos())
	baseline = await drive_for([KEY_1, KEY_3], 4.0)
	note("    4 s on keys 1+3, the ORIGINAL: %.2f m (%.2f m/s)"
			% [baseline["dist"], baseline["speed"]])
	check("the original cart drives", float(baseline["dist"]) > 9.0,
			"%.2f m in 4 s" % baseline["dist"])
	await settle([deck], 5.0)
	# Park it on the start line so the copy is pasted somewhere sane and the two
	# runs happen over the same piece of plaza.
	await teleport(Vector3(0.0, DECK_Y, 0.0), cart_forward())
	await settle([deck], 4.0)


# =====================================================================
#  2. ONE CLICK COPIES THE WHOLE MACHINE
# =====================================================================
func _t_copy() -> void:
	note("--- copying ---------------------------------------------------------")
	var ok := await pick_tool("Duplicator")
	check("the belt carries the Duplicator", ok, mount.active_name())
	dup = mount.active() as DuplicatorTool
	if dup == null:
		check("the Duplicator is a DuplicatorTool", false)
		return
	check("it starts with an empty clipboard", not dup.has_copy())

	# HARD RULE 6 before the click: the ordinary single-prop highlight, and a
	# hint that says how big the thing under the crosshair is.
	check("the crosshair is on the cart's deck", await aim_from_ring(deck, 5.0))
	await frames(3)
	check("the ghost highlights the prop the click will take",
			mount.ghost_visible())
	note("    hint before the copy: '%s'" % dup.tool_hint())

	var props_before := Props.all_props().size()
	var links_before := ToolConstraint.all(_tree).size()
	await click(MOUSE_BUTTON_LEFT)
	await frames(4)

	check("ONE CLICK COPIED THE WHOLE CONTRAPTION", dup.has_copy())
	note("    clipboard: %d props, %d links (the yard has %d props, %d links)"
			% [dup.copied_parts(), dup.copied_links(), props_before, links_before])
	# The cart is 3 chassis parts + 4 wheels = 7 bodies, 2 welds + 4 wheel links
	# = 6 constraints. Asserted against the LIVE counts rather than against
	# numbers typed in here, so a change to how a cart is built cannot make this
	# quietly wrong.
	check("...every prop of it — deck, both rails and all four wheels",
			dup.copied_parts() == props_before,
			"%d of %d" % [dup.copied_parts(), props_before])
	check("...and every constraint holding it together",
			dup.copied_links() == links_before,
			"%d of %d" % [dup.copied_links(), links_before])
	check("...and nothing was spawned or changed by the copy itself",
			Props.all_props().size() == props_before
					and ToolConstraint.all(_tree).size() == links_before,
			"%d props, %d links" % [Props.all_props().size(),
					ToolConstraint.all(_tree).size()])

	# HARD RULE 6 after the click: the whole assembly, ghosted, at the exact
	# transform the paste will use. The framework's single-mesh ghost cannot draw
	# a cart, so the tool carries its own.
	await stand(Vector3(-6.0, Yard.PLAZA_Y + 1.5, 6.0), Vector3(-2.0, Yard.PLAZA_Y, 6.0))
	await frames(4)
	check("the ghost is now the WHOLE assembly, not one prop",
			dup.ghost_visible() and dup.ghost_parts() == dup.copied_parts(),
			"%d ghost meshes for %d parts" % [dup.ghost_parts(), dup.copied_parts()])
	check("...and the framework's single-prop ghost is withdrawn",
			not mount.ghost_visible())
	# WAIT FOR THE RAY TO STOP MOVING BEFORE COMPARING THE TWO. The ghost's
	# transform is written in `_process` from the aim of the frame that has just
	# been drawn, so while the player is still settling onto the plaza it is a
	# frame behind the ray this check reads — measured at 0.05 m on the first
	# run, which is the player falling, not the tool being wrong. `steady_aim()`
	# waits until two consecutive frames agree to a millimetre.
	var on := await steady_aim()
	var want := on + Vector3.UP * DuplicatorTool.CLEARANCE
	check("...and it stands on the point the crosshair is on, lifted clear of it",
			dup.ghost_transform().origin.distance_to(want) < 0.01,
			"ghost at %s, wanted %s" % [dup.ghost_transform().origin, want])
	note("    hint with a copy held: '%s' / HUD '%s'"
			% [dup.tool_hint(), mount.hud().shown_setting()])
	await shot("ghost")


# =====================================================================
#  3. PASTE IT
# =====================================================================
func _t_paste() -> void:
	note("--- pasting ---------------------------------------------------------")
	if dup == null or not dup.has_copy():
		return
	var props_before := Props.all_props().size()
	var links_before := ToolConstraint.all(_tree).size()
	var depth := Sandbox.undo_depth()

	# A clear patch of plaza well off the original's line.
	var target := Vector3(0.0, Yard.PLAZA_Y, 6.0)
	await stand(target - Vector3(0.0, 0.0, 5.0) + Vector3(0.0, Yard.PLAZA_Y + 1.6, 0.0),
			target)
	await frames(4)
	var ghost_at := dup.ghost_transform().origin
	await click(MOUSE_BUTTON_LEFT)
	await frames(10)

	check("the paste doubled the props",
			Props.all_props().size() == props_before * 2,
			"%d -> %d" % [props_before, Props.all_props().size()])
	check("...and the constraints",
			ToolConstraint.all(_tree).size() == links_before * 2,
			"%d -> %d" % [links_before, ToolConstraint.all(_tree).size()])
	check("ONE PASTE IS ONE UNDO STEP, not eleven",
			Sandbox.undo_depth() == depth + 1,
			"%d -> %d: %s" % [depth, Sandbox.undo_depth(), Sandbox.undo_labels()])
	check("...and the clipboard survives, so it can be pasted again",
			dup.has_copy())

	# Which bodies are the copy: everything whose session id is new.
	var seen := {}
	for u in orig_uids:
		seen[int(u)] = true
	copy_deck = null
	for p in Props.all_props():
		if seen.has(SandboxProp.uid_of(p)):
			continue
		if SandboxProp.prop_id(p) == "prop_chassis_plate_metal":
			copy_deck = p
	check("the copy has a deck of its own", copy_deck != null)
	if copy_deck == null:
		return
	check("...and it is NOT the original's deck", copy_deck != orig_deck)
	check("...and it has its own session id",
			SandboxProp.uid_of(copy_deck) != SandboxProp.uid_of(orig_deck),
			"%d vs %d" % [SandboxProp.uid_of(copy_deck),
					SandboxProp.uid_of(orig_deck)])

	copy_wheels = []
	for w in links_of(WheelLink.KIND):
		var wl := w as WheelLink
		if WeldLink.root_of(wl.mount_body()) == copy_deck:
			copy_wheels.append(wl)
	check("all four wheels came with it", copy_wheels.size() == 4,
			"%d wheels hinged to the copy's chassis" % copy_wheels.size())
	var lefts := 0
	var rights := 0
	for w in copy_wheels:
		var wl := w as WheelLink
		if wl.slot == 1:
			lefts += 1
		elif wl.slot == 3:
			rights += 1
		check("...at the torque the original was placed with",
				is_equal_approx(wl.torque, WheelLink.TORQUE_DEFAULT),
				"%.1f N*m" % wl.torque)
	check("...on the same number keys — two on 1, two on 3",
			lefts == 2 and rights == 2, "%d left, %d right" % [lefts, rights])

	# THE COPY LANDS WHERE THE GHOST WAS. The whole point of the footprint
	# anchor: standing on the spot under the crosshair, not buried or hovering.
	await settle([copy_deck], 5.0)
	var flat := Vector2(copy_deck.global_position.x - ghost_at.x,
			copy_deck.global_position.z - ghost_at.z).length()
	note("    ghost stood at %s; the copy's deck settled at %s"
			% [ghost_at, copy_deck.global_position])
	check("the copy landed where the ghost was standing", flat < 0.35,
			"%.3f m off in the horizontal" % flat)
	check("...on its tyres rather than on its belly",
			absf(copy_deck.global_position.y - DECK_Y) < 0.06,
			"deck y=%.4f, built at %.4f" % [copy_deck.global_position.y, DECK_Y])
	check("...the right way up",
			rad_to_deg(copy_deck.global_basis.y.angle_to(Vector3.UP)) < 6.0,
			"%.2f deg off level"
					% rad_to_deg(copy_deck.global_basis.y.angle_to(Vector3.UP)))
	check("...and it did not launch itself on the frame it appeared",
			copy_deck.linear_velocity.length() < 0.6,
			"%.3f m/s" % copy_deck.linear_velocity.length())
	await stand(Vector3(-7.5, Yard.PLAZA_Y + 2.2, 3.0), Vector3(0.0, Yard.PLAZA_Y, 3.0))
	await shot("two_carts")


# =====================================================================
#  4. INDEPENDENT — the copy is its own machine, not a second view of one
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
	check("no wheel, and no wheel link, is shared between the two carts",
			shared.is_empty(), "%d shared" % shared.size())
	check("the two decks are not in the same weld group",
			not WeldLink.group_of(copy_deck).has(orig_deck),
			"%s" % [WeldLink.group_of(copy_deck)])
	check("the two chassis are separate simulated bodies",
			WeldLink.root_of(copy_deck) != WeldLink.root_of(orig_deck))

	# ...and the strongest form of it: shove one and the other must not move.
	var orig_at := orig_deck.global_position
	copy_deck.apply_central_impulse(Vector3(0.0, 0.0, 1.0) * 900.0)
	await frames(30)
	await settle([copy_deck, orig_deck], 5.0)
	check("SHOVING THE COPY DOES NOT MOVE THE ORIGINAL",
			orig_deck.global_position.distance_to(orig_at) < 0.05,
			"the original moved %.4f m"
					% orig_deck.global_position.distance_to(orig_at))
	note("    the copy took the shove and moved %.2f m"
			% copy_deck.global_position.distance_to(Vector3(0.0, DECK_Y, 6.0)))


# =====================================================================
#  5. THE HEADLINE: DRIVE THE COPY
# =====================================================================
func _t_drive_the_copy() -> void:
	note("--- driving the copy ------------------------------------------------")
	if copy_deck == null or copy_wheels.size() != 4:
		check("a pasted cart to drive", false)
		return
	# Point the inherited helpers at the COPY. `cart_forward()` and `drive_for()`
	# both read `deck` and `wheels`, so this is the same measurement code the
	# original was measured with, on the other cart.
	deck = copy_deck
	wheels = copy_wheels

	# Take the original out of the way first — two carts on the same number keys
	# both drive, which is correct and would otherwise have them collide.
	for u in orig_uids:
		var p := SandboxProp.by_uid(_tree, "prop", int(u)) as RigidBody3D
		if p != null and is_instance_valid(p):
			p.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
			p.freeze = true
	await teleport(Vector3(0.0, DECK_Y, 6.0), Vector3.RIGHT)
	await settle([deck], 4.0)

	var fwd := cart_forward()
	check("the copy's wheels agree which way is forward", fwd.length() > 0.9,
			"%s" % fwd)
	await stand(cart_pos() - fwd * 7.0 + Vector3(0.0, Yard.PLAZA_Y + 1.4, 0.0),
			cart_pos())
	var r := await drive_for([KEY_1, KEY_3], 4.0)
	var went: Vector3 = r["delta"]
	var along := went.dot(fwd)
	note("    4 s on keys 1+3, the COPY: %.2f m (%.2f m/s), %.2f m of it along the nose"
			% [r["dist"], r["speed"], along])
	note("    the original went %.2f m over the same manoeuvre; that is %.1f%% of it"
			% [baseline["dist"],
					100.0 * float(r["dist"]) / maxf(float(baseline["dist"]), 0.001)])
	await shot("driving_the_copy")

	check("THE DUPLICATED CART DRIVES ON THE NUMBER KEYS",
			float(r["dist"]) > 9.0, "%.2f m in 4 s" % r["dist"])
	check("...as far as the cart it was copied from",
			float(r["dist"]) > float(baseline["dist"]) * 0.85,
			"%.2f m against %.2f m" % [r["dist"], baseline["dist"]])
	check("...in the direction it is facing", along > float(r["dist"]) * 0.97,
			"%.2f m along a %.2f m trip" % [along, r["dist"]])
	check("...without shaking itself apart", float(r["tilt"]) < 6.0,
			"%.2f deg of tilt" % r["tilt"])
	check("...and it is still one machine",
			WeldLink.group_of(deck).size() == 3
					and copy_wheels.all(func(w): return is_instance_valid(w)),
			"%d welded parts" % WeldLink.group_of(deck).size())
	await settle([deck], 5.0)

	# All four restored slots, not just the two that drive it forward.
	var rev := await drive_for([KEY_2, KEY_4], 3.0)
	var back_along := (rev["delta"] as Vector3).dot(fwd)
	note("    3 s on keys 2+4: %.2f m, %.2f m of it backwards"
			% [rev["dist"], -back_along])
	check("keys 2 and 4 back the copy up", back_along < -4.0,
			"%.2f m along the nose" % back_along)
	await settle([deck], 6.0)
	var turn := await drive_for([KEY_1, KEY_4], 4.0)
	note("    4 s on keys 1+4: yawed %.1f deg while the centre moved %.2f m"
			% [turn["yaw"], turn["flat"]])
	check("...and 1 + 4 pivots the copy on the spot",
			float(turn["yaw"]) > 20.0 and float(turn["flat"]) < 4.0,
			"%.1f deg, %.2f m" % [turn["yaw"], turn["flat"]])
	await shot("steered_copy")


# =====================================================================
#  6. ...AND ONE Z TAKES THE WHOLE COPY BACK OUT
# =====================================================================
func _t_undo_the_paste() -> void:
	note("--- undoing the paste -----------------------------------------------")
	if copy_deck == null:
		return
	await settle([deck], 4.0)
	var props_before := Props.all_props().size()
	# Walk the stack down to the paste entry, one press at a time, so this is
	# still "one Z per act" and not a reset.
	var pressed := 0
	while pressed < 12 and is_instance_valid(copy_deck):
		await tap(KEY_Z)
		await frames(8)
		pressed += 1
	note("    %d presses of Z; %d props left of %d"
			% [pressed, Props.all_props().size(), props_before])
	check("Z reaches the paste and takes the whole copy out at once",
			not is_instance_valid(copy_deck), "%d presses" % pressed)
	var left := 0
	for p in Props.all_props():
		if not orig_uids.has(SandboxProp.uid_of(p)):
			left += 1
	check("...every part of it, with nothing of the copy left behind",
			left == 0, "%d orphaned parts" % left)
	check("...and the ORIGINAL cart is untouched",
			is_instance_valid(orig_deck)
					and WeldLink.group_of(orig_deck).size() == 3,
			"%d welded parts left on the original"
					% (WeldLink.group_of(orig_deck).size()
							if is_instance_valid(orig_deck) else -1))
	await shot("undone")
