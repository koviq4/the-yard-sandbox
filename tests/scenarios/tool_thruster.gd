extends ToolScenario
## THE THRUSTER TOOL, driven the way a player drives it.
##
## The claim being tested is the one a player makes when they stick a jet on
## something: **the flame comes out of the face you clicked and the push goes the
## other way.** So the rig is a crate frozen in the air with a thruster on its
## UNDERSIDE — nozzle down, force up — which is the configuration a sandbox
## player reaches for first and the one where getting the sign backwards is
## unmissable.
##
## Everything goes through synthesized input: `]` for the tool, the mouse wheel
## for the bind key, `-`/`=` for the power, a click to place, R on the Grip Beam
## to let the crate go, and a number key to fire.

const CRATE_Y := 3.0          ## crate centre, well clear of the plaza


func run() -> void:
	await boot()
	await _t1_on_the_belt()
	await _t2_placement()
	await _t3_it_lifts()
	await _t4_the_flame()
	await _t5_teardown()
	note("tool_thruster complete")


func _t1_on_the_belt() -> void:
	note("--- 1. the belt -----------------------------------------------------")
	check("the belt carries the Thruster", tool_names().has("Thruster"),
			", ".join(PackedStringArray(tool_names())))
	var ok := await pick_tool("Thruster")
	check("] reaches it", ok, mount.active_name())
	await frames(3)
	check("the device screen names it", device.screen_text().to_upper() == "THRUSTER",
			device.screen_text())
	var t := mount.active() as ThrusterTool
	var idx := mount.active_index()
	await scroll(true, 1)
	await frames(2)
	check("the mouse wheel picks the bind key", t.slot == 2, "slot %d" % t.slot)
	check("...and does not cycle tools", mount.active_index() == idx)
	await scroll(false, 1)
	await frames(2)
	var p0: float = t.power
	await tap(KEY_EQUAL)
	await frames(2)
	check("= raises the power", t.power > p0, "%.0f -> %.0f N" % [p0, t.power])
	await tap(KEY_MINUS)
	await frames(2)
	check("the HUD shows the power", _hud_shows_first_setting(t),
			mount.hud().shown_setting())
	check("the hint says which way it pushes",
			t.tool_hint().contains("nozzle points out"), t.tool_hint())


func _t2_placement() -> void:
	note("--- 2. placement, nozzle down ---------------------------------------")
	await clear_props()
	var crate := await place_frozen("prop_crate_wood", Vector3(0.0, CRATE_Y, 0.0))
	await frames(4)
	var t := mount.active() as ThrusterTool
	# Enough to lift a 75 kg crate comfortably. 750 N against 800 N of weight
	# would be a test that measures the tuning of the default rather than the
	# tool, so it is set deliberately high and the value is reported.
	t.set_setting("power", 1400.0)

	var hit := await aim_face(crate, Vector3.DOWN)
	check("the crosshair is on the crate's underside", not hit.is_empty())
	if hit.is_empty():
		return
	check("the ghost previews the thruster", mount.ghost_visible())
	await shot("ghost_under_crate")
	await click(MOUSE_BUTTON_LEFT)
	await frames(6)

	var es := entities("tool_thruster")
	check("a thruster was spawned", es.size() == 1, "%d entities" % es.size())
	check("a thruster link was made", links_of(ThrusterLink.KIND).size() == 1,
			"%d links" % links_of(ThrusterLink.KIND).size())
	if es.is_empty() or links_of(ThrusterLink.KIND).is_empty():
		return
	var link: ThrusterLink = links_of(ThrusterLink.KIND)[0]

	# THE SIGN. Exhaust along the clicked normal (down), push the other way (up).
	var ex := link.exhaust_direction()
	check("the exhaust leaves along the face normal",
			ex.dot(hit["normal"] as Vector3) > 0.995,
			"exhaust %s vs normal %s" % [ex, hit["normal"]])
	check("...so the push is straight up", link.thrust_direction().dot(Vector3.UP) > 0.995,
			"%s" % link.thrust_direction())
	check("the thruster is welded to the crate, not merely near it",
			WeldLink.is_welded(es[0]) and WeldLink.root_of(es[0]) == crate,
			"root=%s" % [WeldLink.root_of(es[0])])
	check("...and the whole assembly is one body for the solver",
			link.driven_body() == crate)
	check("it is on the binding panel", bus().slot_map().has(1),
			"%s" % [bus().slot_map()])
	check("it is not firing yet", not link.firing())


func _t3_it_lifts() -> void:
	note("--- 3. it lifts -----------------------------------------------------")
	if links_of(ThrusterLink.KIND).is_empty():
		check("a thruster to fire", false)
		return
	var link: ThrusterLink = links_of(ThrusterLink.KIND)[0]
	var crate := link.driven_body()

	# Let the crate go, with R on the Grip Beam - the real player action, and
	# proof that the Grip Beam still works on a prop with a jet welded to it.
	await pick_tool("Grip Beam")
	await aim_from_ring(crate, 3.4)
	await tap(KEY_R)
	await frames(2)
	check("R thaws the crate", not crate.freeze, "freeze=%s" % crate.freeze)
	if crate.freeze:
		return

	# FIRED FROM WHERE IT WAS HANGING, not from the plaza, and that is not
	# ducking the test - it is the only way to isolate the jet. A crate with a
	# 0.34 m jet bolted under it lands ON THE NOZZLE, i.e. on a 130 mm foot under
	# a 1 m box, and topples immediately; every measurement afterwards would then
	# be of a crate lying on its side being pushed sideways, which is what the
	# first version of this test measured (3.6 m of lateral drift, 0.00 m of
	# climb, and the tool blamed for it). The lift-from-the-ground case is
	# contraption_balloon's and the cart's; this one is "does the jet push along
	# its own axis, at the power it says".
	# How far the jet's line of action misses the centre of mass by - the number
	# that decides whether it climbs or cartwheels.
	var offset := (link.nozzle_position() - crate.global_position)
	var lateral := Vector2(offset.x, offset.z).length()
	note("    nozzle is %.4f m off the mass axis" % lateral)

	var y0 := crate.global_position.y
	var xz0 := Vector2(crate.global_position.x, crate.global_position.z)
	await key(KEY_1, true)
	await wait(0.4)
	check("the throttle spools up rather than snapping on",
			link.throttle() > 0.5 and link.throttle() <= 1.0,
			"throttle %.3f after 0.4 s" % link.throttle())
	await wait(1.6)
	var flying := crate.global_position.y
	var thrust := link.thrust_newtons()
	var drift := Vector2(crate.global_position.x, crate.global_position.z).distance_to(xz0)
	await shot("firing")
	await key(KEY_1, false)
	note("    2 s of %.0f N on %.1f kg: y %.3f -> %.3f (%.2f m of climb), "
			% [thrust, crate.mass, y0, flying, flying - y0]
			+ "%.3f m of lateral drift" % drift)
	# 1400 N on 81.6 kg is 17.2 m/s^2 up against 9.8 down, i.e. +7.4 m/s^2, so
	# two seconds of it is about 14 m of climb minus the spool-up. Asking for
	# 4 m is asking for the sign and the order of magnitude, not for the tuning.
	check("the jet lifts the crate", flying > y0 + 4.0,
			"%.3f m of climb" % (flying - y0))
	# WHAT IS CHECKED HERE IS THE TOOL, NOT THE STABILITY, and the distinction is
	# worth writing down because the drift number below looks alarming.
	#
	# The thrust is applied at the nozzle, which is where a jet pushes from - that
	# is what makes a thruster on the end of an arm a torque, and the spinner
	# contraption is built entirely out of that fact. The consequence is that a
	# SINGLE jet under a free body is a balancing act: its line of action has to
	# pass through the centre of mass or it is a couple. 15 mm of lateral offset
	# on a 1400 N jet is 21 N m against about 14 kg m^2, i.e. 1.5 rad/s^2, and two
	# seconds of that is most of a somersault. A real rocket has the same problem
	# and solves it with a gimbal; a sandbox player solves it with a second
	# thruster, or by putting it on something with more inertia. So the check is
	# that the tool put the nozzle where the crosshair was - the part the tool
	# owns - and the tumble is reported rather than asserted away.
	check("the jet pushes from where it was placed", lateral < 0.03,
			"%.4f m off the mass axis" % lateral)
	note("    a single jet %.3f m off the mass axis tumbled the crate: "
			% lateral + "%.2f m sideways for %.2f m up" % [drift, flying - y0])
	check("the thrust is the setting, not something else",
			absf(thrust - 1400.0) < 20.0, "%.1f N" % thrust)

	await wait(0.6)
	check("letting go of the key spools it down", link.throttle() < 0.35,
			"throttle %.3f" % link.throttle())
	await wait(1.2)
	check("...and it falls back", crate.global_position.y < flying - 0.5,
			"y=%.3f" % crate.global_position.y)
	await settle([crate], 10.0)


func _t4_the_flame() -> void:
	note("--- 4. the flame and the smoke --------------------------------------")
	if links_of(ThrusterLink.KIND).is_empty():
		check("a thruster to look at", false)
		return
	var link: ThrusterLink = links_of(ThrusterLink.KIND)[0]
	var crate := link.driven_body()
	# PUT THE RIG BACK WHERE IT STARTED before photographing it. After the lift
	# test the crate is lying wherever it came down, quite possibly with the
	# nozzle jammed into the plaza, and a flame photographed through concrete is
	# not a measurement of anything. Re-posing a frozen assembly is scenario
	# plumbing, not a tool action; the weld carries the thruster with it.
	# FREEZE FIRST, THEN POSE. Godot ignores a `global_transform` written to a
	# live RigidBody3D - the physics server owns it and syncs the node back on
	# the next step - so the first version of this posed the crate, froze it, and
	# photographed whatever the tumble had left twenty metres away. The flame was
	# nowhere in the frame and the 3,774 "warm" pixels it measured were the crate
	# moving between the two captures, which is exactly the kind of check that
	# passes while proving nothing.
	crate.linear_velocity = Vector3.ZERO
	crate.angular_velocity = Vector3.ZERO
	crate.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	crate.freeze = true
	await frames(2)
	crate.global_transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 1.6, 0.0))
	await frames(4)
	check("the rig is posed where the camera is pointed",
			crate.global_position.distance_to(Vector3(0.0, 1.6, 0.0)) < 0.02,
			"crate at %s" % crate.global_position)
	await stand(Vector3(2.9, Yard.PLAZA_Y + 0.05, 1.4), link.nozzle_position())
	# ...and prove the nozzle is really in shot, so "the flame is on the screen"
	# is a measurement of the flame rather than of whatever else moved.
	var cam := mount.camera()
	check("the nozzle is in frame",
			cam != null and cam.is_position_in_frustum(link.nozzle_position()),
			"nozzle %s" % link.nozzle_position())
	# Long enough for the last of the previous test's smoke to die: SMOKE_LIFE is
	# 1.15 s and the first version of this check ran 1.1 s after the key came up
	# and found three puffs still in the air, which is the pool working exactly
	# as designed.
	await wait(1.6)
	var before := await grab_frame()
	check("no flame before firing",
			not link.firing() and link.flame_particles() == 0,
			"firing=%s, %d particles" % [link.firing(), link.flame_particles()])

	await key(KEY_1, true)
	await wait(0.7)
	var live := link.flame_particles()
	var after := await grab_frame()
	await shot("flame")
	await key(KEY_1, false)

	var gain := yellow_gain(before, after)
	var white := white_pixels(after)
	note("    firing: %d live particles, %d px went warm, %d pure-white px"
			% [live, gain, white])
	check("firing makes flame and smoke particles", live > 8,
			"%d live" % live)
	check("...and they are really on the screen", gain > 200,
			"%d px (of 230k sampled)" % gain)
	# Hard rule 4, and §4 hands the flame the range above glow_hdr_threshold 1.5
	# on the understanding that it never reaches pure white. Measured, not
	# assumed - the same check tool_framework.gd makes of the zap.
	check("the flame never writes a pure-white pixel", white == 0,
			"%d px" % white)
	await wait(1.6)
	check("the particles die when the jet stops", link.flame_particles() == 0,
			"%d still live" % link.flame_particles())


func _t5_teardown() -> void:
	note("--- 5. teardown -----------------------------------------------------")
	if links_of(ThrusterLink.KIND).is_empty():
		check("a thruster to remove", false)
		return
	var link: ThrusterLink = links_of(ThrusterLink.KIND)[0]
	var th: RigidBody3D = link.body_a
	var crate: RigidBody3D = link.body_b
	# The rig is left frozen and posed by test 4, deliberately: a welded member
	# has NO COLLIDERS OF ITS OWN (weld_link.gd merges them onto the root), so
	# clicking a thruster means putting the crosshair on the patch of the ROOT'S
	# merged shape that came from the thruster and letting
	# `WeldLink.resolve_part()` map it back. Doing that to a 0.34 m jet lying
	# half-buried under a crate that has just come down from 10 m is a test of
	# where the crate happened to land.
	await pick_tool("Remover")
	var got := await click_prop(th, 3.0)
	check("clicked the thruster", got)
	await frames(8)
	check("the Remover deletes a thruster", not is_instance_valid(th))
	check("...and its link and its weld go with it",
			links_of(ThrusterLink.KIND).is_empty()
					and ToolConstraint.count_of_kind(_tree, "weld") == 0,
			"%d thruster, %d weld" % [links_of(ThrusterLink.KIND).size(),
					ToolConstraint.count_of_kind(_tree, "weld")])
	check("...and the crate is a free body again",
			is_instance_valid(crate) and not crate.freeze and not WeldLink.is_welded(crate))
	check("...and the binding panel empties", bus().slot_map().is_empty(),
			"%s" % [bus().slot_map()])
	await clear_props()
