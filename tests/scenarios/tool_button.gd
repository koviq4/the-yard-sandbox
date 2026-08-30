extends ToolScenario
## THE BUTTON TOOL, driven the way a player drives it.
##
## The brief asks for a button that is "pressable, placed on a surface, WIRED TO
## WHEELS AND THRUSTERS, triggered by clicking it or walking into it", that is
## "visibly a button" and "visibly shows pressed state". Every one of those
## clauses is a check below, and the load-bearing one is the third: pressing the
## button has to actually drive a bound wheel and a bound thruster, measured on
## the wheel's spin and the thruster's throttle, not on a flag the button set.
##
## ---------------------------------------------------------------------------
## THE RIG
## ---------------------------------------------------------------------------
##   A crate frozen at exactly one wheel radius above the plaza, with a WHEEL on
##   its side face (so the tread is on the concrete and the spin is real), a
##   THRUSTER on the crate's far side, and a BUTTON on the crate's +Z face — all
##   three on key 1. Then:
##
##     * press key 1 on the keyboard   -> wheel spins, thruster burns
##     * click the button              -> the same, with no key held
##     * walk into the button          -> the same again
##
##   ...which is the whole point of `tool_bindings.gd` having ONE bus: the
##   button does not know what a wheel is, it holds a SLOT down, and everything
##   on that slot answers.
##
## A second button on a second slot is placed ON THE WORLD (the plaza itself),
## because the Button is one of the two tools that accept static geometry, and
## "a starting line you drive over" is a real sandbox move that the Wheel and
## Thruster tools' "needs a prop" rule would have refused.

const RIG_Y := 0.30                 ## crate centre = one wheel radius up
const SLOT := 1
const WORLD_SLOT := 6

var crate: RigidBody3D
var wheel: WheelLink
var jet: ThrusterLink
var button: ButtonLink


func run() -> void:
	await boot()
	await _t1_on_the_belt()
	await _t2_placement()
	await _t3_it_presses()
	await _t4_it_drives_the_machine()
	await _t5_walking_into_it()
	await _t6_on_the_world()
	await _t7_teardown()
	note("tool_button complete")


func buttons() -> Array:
	return links_of(ButtonLink.KIND)


# =====================================================================
#  1. the tool is on the belt and says what it will do
# =====================================================================
func _t1_on_the_belt() -> void:
	note("--- 1. the belt -----------------------------------------------------")
	check("the belt carries the Button", tool_names().has("Button"),
			", ".join(PackedStringArray(tool_names())))
	var ok := await pick_tool("Button")
	check("] reaches it", ok, mount.active_name())
	await frames(3)
	check("the device screen names it", device.screen_text().to_upper() == "BUTTON",
			device.screen_text())

	var t := mount.active() as ButtonTool
	check("it starts on key 1", t.slot == 1, "key %d" % t.slot)
	check("the hint names the key", t.tool_hint().contains("key 1"), t.tool_hint())
	check("it will mount on the world as well as on a prop", t.allows_world())

	var idx := mount.active_index()
	await scroll(true, 2)
	await frames(2)
	check("the mouse wheel picks the key", t.slot == 3, "key %d" % t.slot)
	check("...and does NOT cycle tools while it does",
			mount.active_index() == idx, "index %d" % mount.active_index())
	await scroll(false, 2)
	await frames(2)
	check("...and scrolls back", t.slot == 1, "key %d" % t.slot)


# =====================================================================
#  2. build the rig: a wheel, a thruster and a button, all on key 1
# =====================================================================
func _t2_placement() -> void:
	note("--- 2. the rig ------------------------------------------------------")
	await clear_props()
	# Centre at exactly one wheel radius above the plaza, so the wheel's tread
	# rests on the concrete. Half the crate is buried; static does not collide
	# with static, so it costs nothing. (tool_wheel.gd's rig B, same argument.)
	crate = await place_frozen("prop_crate_wood",
			Vector3(0.0, Yard.PLAZA_Y + RIG_Y, 0.0))
	await frames(4)

	var ok := await pick_tool("Wheel")
	check("cycled to the Wheel tool", ok, mount.active_name())
	var hit := await aim_face(crate, Vector3.RIGHT, Yard.PLAZA_Y + RIG_Y)
	check("aimed at the crate's +X face", not hit.is_empty())
	if hit.is_empty():
		return
	await click(MOUSE_BUTTON_LEFT)
	await frames(8)
	check("a wheel is on key %d" % SLOT, links_of(WheelLink.KIND).size() == 1
			and (links_of(WheelLink.KIND)[0] as WheelLink).slot == SLOT,
			"%d wheels" % links_of(WheelLink.KIND).size())
	if links_of(WheelLink.KIND).is_empty():
		return
	wheel = links_of(WheelLink.KIND)[0]

	ok = await pick_tool("Thruster")
	check("cycled to the Thruster tool", ok, mount.active_name())
	hit = await aim_face(crate, Vector3.LEFT, Yard.PLAZA_Y + RIG_Y)
	check("aimed at the crate's -X face", not hit.is_empty())
	if hit.is_empty():
		return
	await click(MOUSE_BUTTON_LEFT)
	await frames(8)
	check("a thruster is on key %d" % SLOT, links_of(ThrusterLink.KIND).size() == 1
			and (links_of(ThrusterLink.KIND)[0] as ThrusterLink).slot == SLOT,
			"%d thrusters" % links_of(ThrusterLink.KIND).size())
	if links_of(ThrusterLink.KIND).is_empty():
		return
	jet = links_of(ThrusterLink.KIND)[0]

	ok = await pick_tool("Button")
	check("cycled to the Button tool", ok, mount.active_name())
	# ON A SIDE FACE, at the crate's own centre height — which is knee height
	# over the plaza, because the crate is sunk to put the wheel's tread on the
	# concrete. A button on the LID would be unreachable on foot, and test 5
	# needs to be able to walk into this one.
	var top := await aim_face(crate, Vector3.BACK, Yard.PLAZA_Y + RIG_Y)
	check("aimed at the crate's +Z face", not top.is_empty())
	if top.is_empty():
		return
	check("the ghost is the button's own mesh at the click transform",
			mount.ghost_visible())
	var ghost_x := mount.ghost_transform()
	await shot("ghost_on_the_face")
	await click(MOUSE_BUTTON_LEFT)
	await frames(8)

	check("a button entity was spawned", entities("tool_button").size() == 1,
			"%d entities" % entities("tool_button").size())
	check("a button link was made", buttons().size() == 1, "%d" % buttons().size())
	if buttons().is_empty():
		return
	button = buttons()[0]
	var b := button.body_a as RigidBody3D
	check("...exactly where the ghost said it would be",
			ghost_x.origin.distance_to(b.global_position) < 0.03,
			"ghost %s vs button %s" % [ghost_x.origin, b.global_position])
	check("its cap points out of the face it was stuck to",
			rad_to_deg(b.global_basis.x.angle_to(Vector3.BACK)) < 2.0,
			"%.2f deg off the face normal"
					% rad_to_deg(b.global_basis.x.angle_to(Vector3.BACK)))
	check("it is fixed to the crate, not resting on it",
			WeldLink.root_of(b) == crate, "root=%s" % [WeldLink.root_of(b)])

	# HARD RULE 6, first clause: it is VISIBLY A BUTTON — a proud cap that is a
	# real MeshInstance3D, and a legible slot number drawn on its face.
	var cap := b.get_node_or_null("cap") as MeshInstance3D
	check("the button has a cap you can see", cap != null and cap.visible
			and cap.mesh != null)
	check("...with the slot number on it",
			cap != null and cap.get_node_or_null("digit_face") != null)
	check("...and the number is the slot it is wired to", button.slot == SLOT,
			"cap says %d" % button.slot)

	# All three on one key, and the panel says so.
	var map := bus().slot_map()
	var row: Dictionary = map.get(SLOT, {})
	check("the binding panel lists all three on key %d" % SLOT,
			int(row.get("wheel", 0)) == 1 and int(row.get("thruster", 0)) == 1
					and int(row.get("button", 0)) == 1, "%s" % [map])
	var rows := bus().hud().rows()
	check("...and it is drawn, not just tallied", rows.size() >= 1
			and String(rows[0]).begins_with("%d " % SLOT), "%s" % [rows])
	await shot("the_rig")


# =====================================================================
#  3. IT PRESSES, AND YOU CAN SEE THAT IT DID
# =====================================================================
func _t3_it_presses() -> void:
	note("--- 3. pressing it --------------------------------------------------")
	if button == null:
		check("a button to press", false)
		return
	check("it starts un-pressed", not button.is_pressed())
	check("...with its cap out", button.cap_depth() < 0.001,
			"%.5f m of travel" % button.cap_depth())

	# Put the crosshair on the button and click it with the BUTTON TOOL — which
	# withdraws its ghost and refuses to place a second button on top of the
	# first, precisely so that the click reaches the button underneath.
	await pick_tool("Button")
	var aimed := await _aim_button()
	check("the crosshair can be put on the button", aimed)
	if not aimed:
		return
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(6)
	var pressed_now := button.is_pressed()
	var lit := bus().hud().slot_lit(SLOT)
	# The cap travels at CAP_RATE, so give it long enough to reach the bottom.
	await wait(0.25)
	var depth := button.cap_depth()
	await shot("pressed")
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(4)

	check("clicking it presses it", pressed_now)
	check("the binding panel lights the slot while it is held", lit)
	# HARD RULE 6, third clause: it VISIBLY shows pressed state.
	check("the cap actually sinks", depth > button.cap_travel() * 0.8,
			"%.5f m of a %.5f m travel" % [depth, button.cap_travel()])
	await wait(0.3)
	check("letting go lets it back out", not button.is_pressed()
			and button.cap_depth() < 0.002,
			"pressed=%s, %.5f m" % [button.is_pressed(), button.cap_depth()])
	check("...and the panel goes dark with it", not bus().hud().slot_lit(SLOT))

	# ANY TOOL PRESSES IT. The press is the button's own `_unhandled_input`, not
	# the Button tool's fire path, so it must work with something else in hand.
	await pick_tool("No-Collide")
	if await _aim_button():
		await mouse_button(MOUSE_BUTTON_LEFT, true)
		await frames(6)
		var by_other := button.is_pressed()
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await frames(4)
		check("a button can be pressed with any tool in your hands", by_other)
	else:
		check("a button can be pressed with any tool in your hands", false)
	await pick_tool("Button")


# =====================================================================
#  4. IT DRIVES THE MACHINE — the clause that matters
# =====================================================================
func _t4_it_drives_the_machine() -> void:
	note("--- 4. wired to the wheel and the thruster --------------------------")
	if button == null or wheel == null or jet == null:
		check("a wired rig to drive", false)
		return

	# (a) the KEYBOARD, as a control: this is what "the same as the key" means.
	await key(KEY_1, true)
	await wait(2.2)
	var key_spin := wheel.spin()
	var key_throttle := jet.throttle()
	await key(KEY_1, false)
	await wait(1.8)
	note("    key %d held: wheel %.2f rad/s, thruster throttle %.2f"
			% [SLOT, key_spin, key_throttle])
	check("the number key drives the wheel", absf(key_spin) > 3.0,
			"%.3f rad/s" % key_spin)
	check("...and the thruster", key_throttle > 0.8, "%.2f" % key_throttle)

	# (b) THE BUTTON, with no key held at all.
	check("...and both are idle again before the button is touched",
			absf(wheel.spin()) < 1.0 and jet.throttle() < 0.05,
			"%.3f rad/s, throttle %.2f" % [wheel.spin(), jet.throttle()])
	var aimed := await _aim_button()
	if not aimed:
		check("the crosshair is back on the button", false)
		return
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await wait(2.2)
	var btn_spin := wheel.spin()
	var btn_throttle := jet.throttle()
	var flame := jet.flame_particles()
	await shot("driving_from_the_button")
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	note("    button held: wheel %.2f rad/s, thruster throttle %.2f, %d flame particles"
			% [btn_spin, btn_throttle, flame])

	check("HOLDING THE BUTTON SPINS THE BOUND WHEEL", absf(btn_spin) > 3.0,
			"%.3f rad/s with no key held" % btn_spin)
	check("...as hard as the key does",
			absf(absf(btn_spin) - absf(key_spin)) < maxf(absf(key_spin) * 0.15, 0.5),
			"%.3f against the key's %.3f rad/s" % [btn_spin, key_spin])
	check("...and it fires the bound thruster too", btn_throttle > 0.8,
			"throttle %.2f" % btn_throttle)
	check("...with a real flame on it", flame > 0, "%d particles" % flame)

	await wait(1.8)
	check("letting go of the button stops them both",
			absf(wheel.spin()) < 1.0 and jet.throttle() < 0.05,
			"%.3f rad/s, throttle %.2f" % [wheel.spin(), jet.throttle()])


# =====================================================================
#  5. WALKING INTO IT
# =====================================================================
func _t5_walking_into_it() -> void:
	note("--- 5. walking into it ----------------------------------------------")
	if button == null:
		return
	var b := button.body_a as Node3D
	check("nothing is touching it to start with", not button.touching())

	# Stand off the face the button is on and step in until the capsule reaches
	# the trigger. The player is a 0.35 m capsule and the crate stops it at
	# z = 0.85-ish, so this is genuinely "walk at the button until you touch it"
	# and not "teleport inside it".
	var p := b.global_position
	await stand(Vector3(p.x, Yard.PLAZA_Y + 0.05, p.z + 2.2), p)
	var touching := false
	var step := 2.2
	while step > 0.55 and not touching:
		step -= 0.05
		player.velocity = Vector3.ZERO
		player.global_position = Vector3(p.x, Yard.PLAZA_Y + 0.05, p.z + step)
		await frames(3)
		touching = button.touching()
	note("    the capsule first touches the trigger at %.2f m from the cap" % step)
	await frames(6)
	var pressed := button.is_pressed()
	var spin_ok := false
	if pressed:
		await wait(1.4)
		spin_ok = absf(wheel.spin()) > 3.0
		note("    walked into it: wheel at %.2f rad/s" % wheel.spin())
	await shot("walked_into")
	check("walking into the button presses it", touching and pressed,
			"touching=%s pressed=%s" % [touching, pressed])
	check("...and that drives the machine too", spin_ok,
			"%.3f rad/s" % wheel.spin())

	# Step off it again.
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(p.x, Yard.PLAZA_Y + 0.05, p.z + 2.6)
	await frames(10)
	check("stepping off releases it", not button.is_pressed()
			and not button.touching(),
			"touching=%s pressed=%s" % [button.touching(), button.is_pressed()])
	await wait(1.8)


# =====================================================================
#  6. A BUTTON ON THE WORLD
# =====================================================================
func _t6_on_the_world() -> void:
	note("--- 6. on the world ------------------------------------------------")
	var ok := await pick_tool("Button")
	check("cycled back to the Button tool", ok, mount.active_name())
	var t := mount.active() as ButtonTool
	t.set_setting("slot", WORLD_SLOT)
	await frames(2)

	# Aim at bare plaza a few metres from the rig.
	var spot := Vector3(4.0, Yard.PLAZA_Y, 0.0)
	await stand(Vector3(spot.x, Yard.PLAZA_Y + 0.05, spot.z + 2.4), spot)
	var before := buttons().size()
	var hit := mount.aim()
	check("the crosshair is on the plaza itself", not hit.is_empty()
			and SandboxTool.body_of_collider(hit.get("collider")) == null,
			"hit %s" % [hit.get("collider")])
	check("the tool will take it", (mount.active() as ButtonTool).can_place(
			(mount.active() as PlaceTool).target()))
	await click(MOUSE_BUTTON_LEFT)
	await frames(8)
	check("a button can be stuck to static world geometry",
			buttons().size() == before + 1, "%d buttons" % buttons().size())
	if buttons().size() != before + 1:
		return
	var world_btn: ButtonLink = null
	for l in buttons():
		if (l as ButtonLink).slot == WORLD_SLOT:
			world_btn = l
	check("...on the key the tool was set to", world_btn != null)
	if world_btn == null:
		return
	var wb := world_btn.body_a as RigidBody3D
	check("...and it stays put rather than falling over", wb.freeze,
			"freeze=%s" % wb.freeze)
	check("...and it is on the panel as its own row",
			bus().slot_map().has(WORLD_SLOT), "%s" % [bus().slot_map()])
	# Pressing it must NOT drive slot 1's machine — two buttons, two circuits.
	var aimed := await _aim_button(wb)
	check("the crosshair can be put on the world button", aimed)
	if aimed:
		await mouse_button(MOUSE_BUTTON_LEFT, true)
		await wait(1.2)
		var other_spin := wheel.spin()
		var lit6 := bus().hud().slot_lit(WORLD_SLOT)
		var lit1 := bus().hud().slot_lit(SLOT)
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		check("it drives its OWN slot", lit6)
		check("...and not the other one", not lit1 and absf(other_spin) < 1.0,
				"key %d lit=%s, wheel %.3f rad/s" % [SLOT, lit1, other_spin])
	await stand(Vector3(spot.x + 2.0, Yard.PLAZA_Y + 0.05, spot.z + 2.0), spot)
	await shot("button_on_the_plaza")
	await wait(1.5)


# =====================================================================
#  7. teardown
# =====================================================================
func _t7_teardown() -> void:
	note("--- 7. teardown -----------------------------------------------------")
	if button == null:
		return
	var b := button.body_a as RigidBody3D
	var n0 := buttons().size()
	var ok := await pick_tool("Remover")
	check("cycled to the Remover", ok, mount.active_name())
	var got := await _aim_button()
	check("aimed at the button", got)
	if not got:
		return
	await click(MOUSE_BUTTON_LEFT)
	await frames(8)
	check("the Remover deletes a button", not is_instance_valid(b))
	check("...and its link goes with it", buttons().size() == n0 - 1,
			"%d buttons" % buttons().size())
	check("...and its row leaves the panel",
			not bus().slot_map().has(SLOT)
					or not (bus().slot_map()[SLOT] as Dictionary).has("button"),
			"%s" % [bus().slot_map()])
	check("...and the wheel and thruster it shared a key with are untouched",
			links_of(WheelLink.KIND).size() == 1
					and links_of(ThrusterLink.KIND).size() == 1,
			"%d wheels, %d thrusters" % [links_of(WheelLink.KIND).size(),
					links_of(ThrusterLink.KIND).size()])
	await clear_props()


# =====================================================================
#  helpers
# =====================================================================
## PUT THE CROSSHAIR DEMONSTRABLY ON A BUTTON, walking viewpoints until it is.
## A button is 0.2 m across and 0.014 m proud of whatever it is stuck to, so a
## fixed camera pose that works once will miss on the next run — the same reason
## `aim_from_ring()` exists for props.
func _aim_button(target: RigidBody3D = null) -> bool:
	var b: RigidBody3D = target
	if b == null and button != null:
		b = button.body_a as RigidBody3D
	if b == null or not is_instance_valid(b):
		return false
	var want := b.global_position
	var radii: Array[float] = [1.4, 1.9, 1.0, 2.4]
	for r in radii:
		for i in 12:
			var a := TAU * float(i) / 12.0
			var at := want + Vector3(cos(a), 0.0, sin(a)) * r
			at.y = Yard.PLAZA_Y + 0.05
			await stand(at, want)
			for k in 4:
				player.look_at_point(want)
				await frames(2)
				var hit := mount.aim(ButtonLink.REACH)
				if hit.is_empty():
					break
				var owner_body := SandboxTool.body_of_collider(hit.get("collider"))
				if owner_body == b or WeldLink.resolve_part(hit, owner_body) == b:
					return true
	return false
