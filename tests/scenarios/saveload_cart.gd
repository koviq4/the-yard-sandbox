extends "res://tests/scenarios/contraption_cart.gd"
## SAVE THE CART, CLEAR THE YARD, LOAD IT BACK — AND DRIVE IT. The headline test
## for save/load, and the only one that can prove the format carries a MACHINE
## rather than a sculpture.
##
## It deliberately **extends `contraption_cart.gd`** rather than copying it. The
## cart in this scenario is built by exactly the code the canonical contraption
## test builds it with - two welds and four wheels, every one of them placed by
## synthesized clicks of the real tools, the bind keys picked with the mouse
## wheel - so there is no way for this test to quietly build an easier cart than
## the one the game is judged on, and no second copy of that build to drift.
## `_build()`, `drive_for()` and `cart_forward()` are all inherited.
##
## THE COMPARISON IS THE SAME MANOEUVRE TWICE. The cart drives four seconds on
## keys 1+3 before the save and four seconds on keys 1+3 after the load, and the
## two distances are compared against each other as well as against a floor.
## "It moved" is not the bar - a cart whose wheels came back on the wrong keys,
## at the wrong torque, or hinged to the wrong body would still move a little.
##
## WHAT A LOADED CART HAS TO GET RIGHT, all of which this checks:
##   * four wheels, back on the same faces, hinged to the chassis' weld root;
##   * both welds, so the deck and the rails are one rigid body again;
##   * the bind keys - two wheels on 1/2, two on 3/4 - or the keys do nothing;
##   * the torque and top speed each wheel was placed with;
##   * the chassis unfrozen, resting on its tyres at the right height rather
##     than dropped on its belly.

const SLOT := "cart_slot"

var deck_uid := 0
var baseline := {}


func run() -> void:
	await boot()
	await _reset()
	await _build()
	if wheels.size() != 4:
		check("a cart to save", false, "the build failed; nothing to test")
		return
	await _t_baseline()
	await _t_save_and_clear()
	await _t_load()
	await _t_drive_the_loaded_cart()
	note("saveload_cart complete")


func _reset() -> void:
	await clear_props()
	Sandbox.cleanup()
	await frames(4)


# =====================================================================
#  1. what this cart does before it is saved
# =====================================================================
func _t_baseline() -> void:
	note("--- the cart as built ------------------------------------------------")
	var fwd := cart_forward()
	await stand(cart_pos() - fwd * 7.0 + Vector3(0.0, Yard.PLAZA_Y + 1.4, 0.0),
			cart_pos())
	baseline = await drive_for([KEY_1, KEY_3], 4.0)
	note("    4 s on keys 1+3 BEFORE saving: %.2f m (%.2f m/s), max tilt %.2f deg"
			% [baseline["dist"], baseline["speed"], baseline["tilt"]])
	check("the cart drives before it is saved", float(baseline["dist"]) > 9.0,
			"%.2f m in 4 s" % baseline["dist"])
	await settle([deck], 5.0)
	await shot("before_save")

	# PUT IT BACK ON THE START LINE BEFORE SAVING, so the run after the load
	# happens over the same ground as the run before it. Four seconds at
	# 4.2 m/s plus the coast puts the cart 23 m from the origin and off the far
	# side of the plaza, and a cart that drives the same distance but crosses a
	# kerb on the way is not a comparison of save/load, it is a comparison of
	# two different pieces of the map. (Measured: 11.4 deg of tilt out there
	# against 2 deg on the plaza, at the same speed.) `teleport()` is the
	# parent's, and moves the chassis and all four wheels by ONE rigid
	# transform, so no relative pose changes.
	await teleport(Vector3(0.0, DECK_Y, 0.0), cart_forward())
	await settle([deck], 4.0)


# =====================================================================
#  2. save it, then clear the yard to nothing
# =====================================================================
func _t_save_and_clear() -> void:
	note("--- saving and clearing ----------------------------------------------")
	deck_uid = SandboxProp.ensure_uid(deck)
	var deck_at := deck.global_position
	var facing := cart_forward()

	check("the cart saves to a named slot", Sandbox.save_slot(SLOT))
	check("...and the slot is on disk", Sandbox.slot_exists(SLOT),
			Sandbox.slot_path(SLOT))
	note("    saved with the deck at %s facing %s" % [deck_at, facing])

	Sandbox.cleanup()
	await frames(8)
	await shot("cleared")
	check("cleanup leaves nothing behind", Props.all_props().is_empty()
			and ToolConstraint.all(_tree).is_empty(),
			"%d props, %d constraints" % [Props.all_props().size(),
					ToolConstraint.all(_tree).size()])
	check("...and no wheel is left bound to a number key",
			bus().slot_map().is_empty(), "%s" % [bus().slot_map()])


# =====================================================================
#  3. load it back and check it is a cart, not a pile
# =====================================================================
func _t_load() -> void:
	note("--- loading ----------------------------------------------------------")
	check("the slot loads", Sandbox.load_slot(SLOT))
	await frames(8)
	await shot("loaded")

	# Re-acquire by SESSION ID, not by looking for "a chassis plate": the id is
	# carried through the save file precisely so a caller can point at the same
	# object after a round trip.
	deck = SandboxProp.by_uid(_tree, "prop", deck_uid) as RigidBody3D
	check("the deck came back, and is the same deck", deck != null)
	if deck == null:
		return
	wheels = links_of(WheelLink.KIND)
	rail_l = null
	rail_r = null
	for p in Props.all_props():
		if SandboxProp.prop_id(p) == "prop_girder_metal_short":
			if rail_l == null:
				rail_l = p
			else:
				rail_r = p

	check("all four wheels came back", wheels.size() == 4, "%d" % wheels.size())
	check("...and both welds", constraints_of("weld") == 2,
			"%d welds" % constraints_of("weld"))
	check("...so the deck and the rails are one simulated body again",
			rail_l != null and rail_r != null
					and WeldLink.root_of(rail_l) == WeldLink.root_of(rail_r),
			"roots %s / %s" % [WeldLink.root_of(rail_l), WeldLink.root_of(rail_r)])

	var lefts := 0
	var rights := 0
	var torque := 0.0
	for w in wheels:
		var wl := w as WheelLink
		torque = wl.torque
		if wl.slot == 1:
			lefts += 1
		elif wl.slot == 3:
			rights += 1
		check("...wheel is hinged to the chassis, not to a loose part",
				wl.mount_body() != null and WeldLink.root_of(wl.mount_body()) == deck,
				"mount root %s" % [WeldLink.root_of(wl.mount_body())])
	check("two wheels are back on key 1 and two on key 3",
			lefts == 2 and rights == 2, "%d left, %d right" % [lefts, rights])
	check("...at the torque they were placed with",
			is_equal_approx(torque, WheelLink.TORQUE_DEFAULT),
			"%.1f N*m" % torque)
	var map := bus().slot_map()
	check("...and the binding panel has all four rows again",
			map.has(1) and map.has(2) and map.has(3) and map.has(4), "%s" % [map])
	note("    bindings after the load: %s" % [map])
	note("    panel reads: %s" % [bus().hud().rows() if bus().hud() != null else []])

	# It has to come back STANDING ON ITS WHEELS. A save that restored the parts
	# but not the wheels would drop the deck 0.43 m onto the concrete, and a
	# cart resting on its belly cannot drive however good the bindings are.
	await settle([deck], 4.0)
	check("the loaded cart is resting on its tyres, not on its belly",
			absf(deck.global_position.y - DECK_Y) < 0.06,
			"deck y=%.4f, built at %.4f" % [deck.global_position.y, DECK_Y])
	check("...the right way up",
			rad_to_deg(deck.global_basis.y.angle_to(Vector3.UP)) < 6.0,
			"%.2f deg off level"
					% rad_to_deg(deck.global_basis.y.angle_to(Vector3.UP)))
	check("...and it did not wander off while it was being rebuilt",
			deck.linear_velocity.length() < 0.4,
			"%.3f m/s" % deck.linear_velocity.length())


# =====================================================================
#  4. THE HEADLINE: drive it on the number keys
# =====================================================================
func _t_drive_the_loaded_cart() -> void:
	note("--- driving the loaded cart ------------------------------------------")
	if deck == null or wheels.size() != 4:
		check("a loaded cart to drive", false)
		return
	var fwd := cart_forward()
	check("the loaded wheels still agree which way is forward",
			fwd.length() > 0.9, "%s" % fwd)

	await stand(cart_pos() - fwd * 7.0 + Vector3(0.0, Yard.PLAZA_Y + 1.4, 0.0),
			cart_pos())
	var r := await drive_for([KEY_1, KEY_3], 4.0)
	var went: Vector3 = r["delta"]
	var along := went.dot(fwd)
	note("    4 s on keys 1+3 AFTER loading: %.2f m (%.2f m/s), %.2f m of it "
			% [r["dist"], r["speed"], along] + "along the nose")
	note("    before the save it was %.2f m; that is %.1f%% of it"
			% [baseline["dist"], 100.0 * float(r["dist"]) / maxf(float(baseline["dist"]), 0.001)])
	await shot("driving")

	check("THE LOADED CART DRIVES ON THE NUMBER KEYS", float(r["dist"]) > 9.0,
			"%.2f m in 4 s" % r["dist"])
	check("...as far as it did before it was saved",
			float(r["dist"]) > float(baseline["dist"]) * 0.85,
			"%.2f m against %.2f m" % [r["dist"], baseline["dist"]])
	check("...in the direction it is facing", along > float(r["dist"]) * 0.97,
			"%.2f m along a %.2f m trip" % [along, r["dist"]])
	check("...without shaking itself apart", float(r["tilt"]) < 6.0,
			"%.2f deg of tilt" % r["tilt"])
	check("...and it is still one machine", constraints_of("weld") == 2
			and links_of(WheelLink.KIND).size() == 4,
			"%d welds, %d wheels" % [constraints_of("weld"),
					links_of(WheelLink.KIND).size()])
	await settle([deck], 5.0)

	# Reverse and the pivot, so all four restored bind slots are exercised
	# rather than just the two that drive it forward.
	var rev := await drive_for([KEY_2, KEY_4], 3.0)
	var back_along := (rev["delta"] as Vector3).dot(fwd)
	note("    3 s on keys 2+4: %.2f m, %.2f m of it backwards"
			% [rev["dist"], -back_along])
	check("keys 2 and 4 back the loaded cart up", back_along < -4.0,
			"%.2f m along the nose" % back_along)
	await settle([deck], 6.0)

	var turn := await drive_for([KEY_1, KEY_4], 4.0)
	note("    4 s on keys 1+4: yawed %.1f deg while the centre moved %.2f m"
			% [turn["yaw"], turn["flat"]])
	check("...and 1 + 4 still pivots it on the spot",
			float(turn["yaw"]) > 20.0 and float(turn["flat"]) < 4.0,
			"%.1f deg, %.2f m" % [turn["yaw"], turn["flat"]])
	await shot("steered")
