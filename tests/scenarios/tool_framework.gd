extends ToolScenario
## THE TOOL FRAMEWORK, driven the way a player drives it.
##
## Eight more tools land on this framework after me, so what is tested here is
## the CONTRACT rather than any one tool: the belt finds every tool, the switch
## bindings work, the name reaches both the device screen and the HUD, the ghost
## preview shows what the next click will take, the zap fires, and a per-tool
## setting can be changed and is visible.
##
## Everything goes through synthesized input. Nothing calls select() or
## primary_fire() directly - if the `]` binding or the mouse dispatch is broken,
## these checks fail, which is the only way a binding test is worth anything.

const EXPECTED := ["Grip Beam", "Weld", "Rope", "Axis", "Ball Socket",
		"No-Collide", "Remover"]


func run() -> void:
	await boot()
	await _t1_the_belt()
	await _t2_switching()
	await _t3_screen_and_hud()
	await _t4_ghost()
	await _t5_zap()
	await _t6_settings()
	await _t7_wheel()
	note("tool_framework complete")


# =====================================================================
#  1. the belt
# =====================================================================
func _t1_the_belt() -> void:
	note("--- 1. the tool belt ------------------------------------------------")
	var names := tool_names()
	note("    tools: %s" % ", ".join(PackedStringArray(names)))
	check("the mount found every tool", names.size() >= EXPECTED.size(),
			"%d tools" % names.size())
	for want in EXPECTED:
		check("the belt carries the %s" % want, names.has(want))
	check("the Grip Beam is tool 0", names.size() > 0 and names[0] == "Grip Beam",
			"tool 0 is %s" % (names[0] if names.size() > 0 else "<none>"))
	check("the Grip Beam is what you start holding", mount.active_name() == "Grip Beam",
			mount.active_name())
	note("    HUD control rect %s, visible=%s" % [mount.hud().size, mount.hud().visible])


# =====================================================================
#  2. the switch bindings
# =====================================================================
func _t2_switching() -> void:
	note("--- 2. switching ----------------------------------------------------")
	var start := mount.active_index()
	await tap(KEY_BRACKETRIGHT)
	await frames(2)
	check("] selects the next tool", mount.active_index() == start + 1,
			"index %d -> %d" % [start, mount.active_index()])
	await tap(KEY_BRACKETLEFT)
	await frames(2)
	check("[ selects the previous one", mount.active_index() == start,
			"index %d" % mount.active_index())

	# ] all the way round: a cycle that stops at the end is a cycle nobody uses.
	var n := mount.tools().size()
	for i in n:
		await tap(KEY_BRACKETRIGHT)
	await frames(2)
	check("cycling wraps all the way round", mount.active_index() == start,
			"index %d after %d presses" % [mount.active_index(), n])

	# F: the device swap. Grip Beam <-> the Multi-Tool mode you were last on.
	check("the Grip Beam is out to start with", device.device_visible() == false)
	var ok := await pick_tool("Axis")
	check("cycled to the Axis tool", ok, mount.active_name())
	await frames(3)
	check("...and the Multi-Tool is now in your hands", device.device_visible(),
			"device visible=%s" % device.device_visible())
	await tap(KEY_F)
	await frames(3)
	check("F puts the Grip Beam back", mount.active_name() == "Grip Beam",
			mount.active_name())
	check("...and the Multi-Tool is put away", not device.device_visible())
	await tap(KEY_F)
	await frames(3)
	check("F again returns to the SAME Multi-Tool mode", mount.active_name() == "Axis",
			mount.active_name())


# =====================================================================
#  3. the name reaches the device screen AND the HUD
# =====================================================================
func _t3_screen_and_hud() -> void:
	note("--- 3. the readouts -------------------------------------------------")
	var img_by_tool := {}
	for want in EXPECTED:
		var ok := await pick_tool(want)
		if not ok:
			check("could select %s" % want, false, mount.active_name())
			continue
		await frames(4)
		check("the HUD names the %s" % want, mount.hud().shown_name() == want,
				"HUD says '%s'" % mount.hud().shown_name())
		if want == "Grip Beam":
			check("...and the Multi-Tool is not showing its screen for it",
					not device.device_visible())
			continue
		check("the device screen names the %s" % want, device.screen_text() == want,
				"screen says '%s'" % device.screen_text())
		var img := device.screen_image()
		if img != null:
			img_by_tool[want] = hash(img.get_data())

	# The readout is a LIVE TEXTURE, not a string in a variable: prove the pixels
	# on the model actually differ between two tools.
	var keys: Array = img_by_tool.keys()
	if keys.size() >= 2:
		var a: int = img_by_tool[keys[0]]
		var b: int = img_by_tool[keys[1]]
		check("the device screen's real pixels change between tools", a != b,
				"'%s' hash %d vs '%s' hash %d" % [keys[0], a, keys[1], b])
	else:
		check("the device screen rendered at all", false, "no screen image")

	await pick_tool("Weld")
	await frames(3)
	await shot("weld_selected_hud_and_screen")


# =====================================================================
#  4. the ghost preview (§2 hard rule 6, §3 #4a90d9 @ 50%)
# =====================================================================
func _t4_ghost() -> void:
	note("--- 4. the ghost preview --------------------------------------------")
	var crate := await place("prop_crate_wood", 0.0, 0.0)
	var other := await place("prop_crate_wood", 1.6, 0.0)
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 3.6), crate.global_position)
	await pick_tool("Weld")
	await frames(4)

	check("the ghost is drawn over the prop under the crosshair", mount.ghost_visible())
	var g := mount.ghost_transform()
	var off := g.origin.distance_to(crate.global_position)
	note("    ghost sits %.4f m from the crate's own origin" % off)
	check("...and it is on THAT prop, not near it", off < 0.05, "%.4f m" % off)
	check("...and nothing is linked yet", not mount.ghost_link_visible())
	await shot("ghost_over_a_crate")

	# Look at the sky: nothing to act on, so nothing may be drawn.
	player.set_look(player.yaw, deg_to_rad(70.0))
	await frames(4)
	check("the ghost disappears when the crosshair is on nothing",
			not mount.ghost_visible())

	# The ghost promised that prop; the click must take that prop.
	var got := await click_point(crate.global_position)
	check("clicking takes the prop the ghost was on", got == crate,
			"took %s" % (got.name if got != null else "<nothing>"))
	var t := mount.active() as TwoClickTool
	check("...and the tool is now holding it as its first pick",
			t != null and t.first_prop() == crate)
	await aim_at(other.global_position)
	await frames(3)
	check("a pending link is drawn from the first prop to the crosshair",
			mount.ghost_link_visible())
	await shot("pending_weld_link")
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await frames(3)
	check("RMB cancels the pending pick", t.first_prop() == null)
	check("...and the pending link goes with it", not mount.ghost_link_visible())
	await clear_props()


# =====================================================================
#  5. the zap
# =====================================================================
func _t5_zap() -> void:
	note("--- 5. the zap ------------------------------------------------------")
	var a := await place("prop_crate_wood", 0.0, 0.0)
	var b := await place("prop_crate_wood", 1.6, 0.0)
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 3.8), a.global_position)
	await pick_tool("Weld")
	await frames(3)
	check("no zap before firing", zaps().is_empty(), "%d live" % zaps().size())

	var fired_at: Array = []
	mount.tool_fired.connect(func(n: String, p: Vector3): fired_at.append([n, p]))
	await click_point(a.global_position)
	await frames(2)
	check("the first click makes a zap", zaps().size() >= 1, "%d live" % zaps().size())
	# Aim first, capture, THEN click without moving: the check below is a diff of
	# two frames of the same view, so the camera must not move between them.
	await aim_at(b.global_position)
	var quiet := await grab_frame()
	await click(MOUSE_BUTTON_LEFT)
	await frames(2)
	check("...and so does the weld itself", zaps().size() >= 1, "%d live" % zaps().size())
	# A node in a group is not a picture. Read the actual frame.
	var lit := await grab_frame()
	var gain := yellow_gain(quiet, lit)
	var white := white_pixels(lit)
	note("    the zap changed %d sampled pixels toward yellow" % gain)
	check("the zap is really ON the frame, not just in the scene tree", gain > 150,
			"%d pixels" % gain)
	note("    pure-white pixels in the zap frame: %d" % white)
	check("...and it does not put a single pure-white pixel on screen (hard rule 4)",
			white == 0, "%d pixels at #ffffff" % white)
	await shot("zap_on_weld")
	check("the manager re-emits fired() for the audio wave", fired_at.size() >= 2,
			"%d fired signals" % fired_at.size())
	if fired_at.size() > 0:
		check("...naming the tool that fired", String(fired_at[0][0]) == "Weld",
				String(fired_at[0][0]))
	await wait(0.7)
	check("a zap cleans itself up", zaps().is_empty(), "%d still live" % zaps().size())
	await clear_props()


# =====================================================================
#  6. per-tool settings
# =====================================================================
func _t6_settings() -> void:
	note("--- 6. settings -----------------------------------------------------")
	await pick_tool("Rope")
	await frames(4)
	var t := mount.active()
	var s := t.settings()
	check("the Rope tool exposes a setting", s.size() >= 1, "%d settings" % s.size())
	if s.is_empty():
		return
	var before := float(s[0]["value"])
	var hud_before := mount.hud().shown_setting()
	note("    slack starts at %.2f, HUD shows '%s'" % [before, hud_before])
	check("the HUD shows the setting", hud_before != "", hud_before)
	await tap(KEY_EQUAL)
	await tap(KEY_EQUAL)
	await frames(4)
	var after := float(t.settings()[0]["value"])
	check("= raises it", after > before, "%.2f -> %.2f" % [before, after])
	check("...and the HUD says so", mount.hud().shown_setting() != hud_before,
			"'%s' -> '%s'" % [hud_before, mount.hud().shown_setting()])
	check("...and so does the device screen",
			device.screen_setting().findn("%.2f" % after) >= 0,
			"screen shows '%s'" % device.screen_setting())
	await tap(KEY_MINUS)
	await frames(4)
	var back := float(t.settings()[0]["value"])
	check("- lowers it", back < after, "%.2f -> %.2f" % [after, back])
	await shot("rope_setting_on_the_readout")


# =====================================================================
#  7. the wheel: cycles tools, EXCEPT when the beam is carrying something
# =====================================================================
func _t7_wheel() -> void:
	note("--- 7. the mouse wheel ----------------------------------------------")
	await pick_tool("Grip Beam")
	await frames(3)
	var i0 := mount.active_index()
	await scroll(true, 1)
	await frames(2)
	check("the wheel cycles tools with an empty beam",
			mount.active_index() == i0 + 1, "index %d -> %d" % [i0, mount.active_index()])
	await scroll(false, 1)
	await frames(2)
	check("...and back", mount.active_index() == i0, "index %d" % mount.active_index())

	var crate := await place("prop_crate_wood", 0.0, 0.0)
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 3.4), crate.global_position)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	check("grabbed a crate with the beam", beam.held_body() == crate)
	var d0 := beam.hold_distance()
	var idx := mount.active_index()
	await scroll(true, 2)
	await frames(2)
	check("the wheel does NOT switch tools while you are carrying something",
			mount.active_index() == idx, "index %d" % mount.active_index())
	check("...it pushes the prop out along the beam instead",
			beam.hold_distance() > d0 + 0.2,
			"hold distance %.2f -> %.2f" % [d0, beam.hold_distance()])
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(2)

	# Switching tools with something in the beam must not keep hold of it.
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	check("grabbed it again", beam.held_body() == crate)
	await tap(KEY_BRACKETRIGHT)
	await frames(3)
	check("switching tools puts down what the beam was holding",
			beam.held_body() == null)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await clear_props()
