extends SpawnMenuScenario

## THE GESTURE, THE MOUSE AND THE FACT THAT NOTHING PAUSES.
##
## Everything here is about the two seconds either side of pressing Q: does the
## panel appear, does the cursor come back, does the aim survive the round trip,
## and is the world still running underneath. The contents of the menu are
## tests/scenarios/spawn_menu_props.gd's problem.

func run() -> void:
	await frames(4)
	var m := menu()
	var p := player()
	if not check("the spawn menu is in the scene", m != null):
		return
	check("the player is in the scene", p != null)

	# ------------------------------------------------------ 1. Q opens it ----
	check("the menu starts closed", not m.is_open())
	check("the mouse starts captured",
			Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED)

	var yaw0 := p.yaw
	var pitch0 := p.pitch
	await hold_q_open()
	check("holding Q opens the panel", m.is_open())
	check("the mouse is released while the menu is open",
			Input.get_mouse_mode() == Input.MOUSE_MODE_VISIBLE)
	await shot("open")

	# -------------------------------- 2. the world does not stop ------------
	# A prop dropped from 6 m above the plaza WHILE the menu is open. If the
	# menu paused anything - the tree, physics, the props' processing - this
	# crate hangs in the air and the check below fails by 5 metres.
	var start := p.global_position + Vector3(0.0, 6.0, -4.0)
	var falling := Props.spawn("prop_crate_wood", Transform3D(Basis.IDENTITY, start))
	check("a prop can be spawned while the menu is open", falling != null)
	var y_at_spawn: float = falling.global_position.y
	await wait(0.6)
	var y_later: float = falling.global_position.y
	check("the world keeps simulating behind the menu", y_later < y_at_spawn - 0.5,
			"fell %.2f m in 0.6 s while the panel was up" % (y_at_spawn - y_later))
	check("the tree is not paused", not _tree.paused)
	await shot("world_running_behind")

	# ------------------------------- 3. mouse motion does not steer ---------
	# The mouse is free, so waving it about is the player moving a cursor, not
	# turning their head. player.gd already gates on mouse_captured; this is the
	# check that says so out loud.
	await look(Vector2(400.0, 160.0), 8)
	check("moving the free mouse does not turn the camera",
			is_equal_approx(p.yaw, yaw0) and is_equal_approx(p.pitch, pitch0),
			"yaw %.5f -> %.5f, pitch %.5f -> %.5f" % [yaw0, p.yaw, pitch0, p.pitch])

	# ----------------------------------- 4. releasing Q closes it -----------
	await release_q()
	check("releasing Q closes the panel", not m.is_open())
	check("the mouse is recaptured on close",
			Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED)
	check("the camera did not jump: yaw", absf(p.yaw - yaw0) < 0.0005,
			"%.6f rad (%.4f deg)" % [absf(p.yaw - yaw0), rad_to_deg(absf(p.yaw - yaw0))])
	check("the camera did not jump: pitch", absf(p.pitch - pitch0) < 0.0005,
			"%.6f rad (%.4f deg)" % [absf(p.pitch - pitch0), rad_to_deg(absf(p.pitch - pitch0))])
	await shot("closed_again")

	# --------------------------------- 5. and the aim still works -----------
	# Not a formality: the failure mode this catches is the menu leaving the
	# player in a state where real mouse input is swallowed, which looks
	# identical to "no jump" until you try to turn.
	await look(Vector2(200.0, 0.0), 8)
	check("real mouse input steers again once the menu is closed",
			absf(p.yaw - yaw0) > 0.05,
			"turned %.2f deg after closing" % rad_to_deg(absf(p.yaw - yaw0)))
	p.set_look(yaw0, pitch0)

	# --------------------------- 6. tap-to-stick, and Escape ----------------
	await tap_q()
	check("a TAP of Q sticks the menu open", m.is_open())
	await wait(0.2)
	check("...and it stays open with Q released", m.is_open())
	await tap_q()
	check("tapping Q again closes it", not m.is_open())

	await tap_q()
	check("open again for Escape", m.is_open())
	await tap(KEY_ESCAPE)
	await frames(2)
	check("Escape closes the menu", not m.is_open())
	check("the mouse is captured after Escape",
			Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED)

	# --------------- 6b. A PRESS A PERSON WOULD ACTUALLY MAKE ---------------
	# THE REPORT THIS WAVE EXISTS FOR: *"when I press Q I have to hold it down
	# to keep looking?"* The gesture was right and the threshold was not —
	# `STICKY_HOLD` was 0.28 s, which is inside the duration of an ordinary
	# deliberate key press, so an ordinary press read as a HOLD and the panel
	# snapped shut on release. Nobody presses a menu key in 60 ms; a reach, a
	# press and a release is a fifth to two-fifths of a second, and a slow one
	# is half.
	#
	# So this is not an idealised tap. Each of these is a press HELD for a real
	# length of time, released, and then asked whether the panel is still there
	# to browse. All of them are under `SpawnMenu.STICKY_HOLD` on purpose, and
	# the last one is only 0.15 s under it — the margin is the point.
	for held in [0.15, 0.22, 0.30, 0.42, 0.55]:
		if m.is_open():
			await tap_q()
			await frames(2)
		await key(KEY_Q, true)
		await wait(held)
		await key(KEY_Q, false)
		await frames(3)
		check("a %d ms press of Q leaves the menu open to browse" % int(held * 1000.0),
				m.is_open(), "open=%s after %.0f ms" % [m.is_open(), held * 1000.0])
		check("...and it is LATCHED, not waiting on the key", m.sticky(),
				"sticky=%s" % m.sticky())
	if m.is_open():
		await tap_q()
		await frames(2)
	check("the menu is closed again before the hold gesture", not m.is_open())

	# ...AND A DELIBERATE HOLD STILL PEEKS AND CLOSES. The gesture §8 names
	# ("Spawn menu (hold Q)") is not gone; it is just no longer what an ordinary
	# press turns into.
	await key(KEY_Q, true)
	await wait(SpawnMenu.STICKY_HOLD + 0.25)
	check("holding Q past the window keeps the panel up while you hold it",
			m.is_open())
	await key(KEY_Q, false)
	await frames(3)
	check("...and letting go of a real HOLD closes it", not m.is_open())

	# ------- 6c. AND THE PANEL SAYS WHICH WAY THE RELEASE WILL GO -----------
	# §2 hard rule 6: a state you cannot see does not exist, and "this press is
	# still a tap" is a state the player is in every single time they open the
	# menu. The footer's [Q] hint is read here rather than photographed, and
	# then the SAME sentence is proved to change as the window runs out.
	await key(KEY_Q, true)
	await frames(3)
	var early := m.open_key_words()
	check("while the tap window is open the footer says it will stay open",
			early.to_lower().contains("stays open"), early)
	await wait(SpawnMenu.STICKY_HOLD + 0.20)
	var late := m.open_key_words()
	check("...and once it has passed, the same line says it will close",
			late.to_lower().contains("closes"), late)
	check("...so the two are not the same sentence", early != late,
			"'%s' vs '%s'" % [early, late])
	await shot("q_hold_readout")
	await key(KEY_Q, false)
	await frames(3)
	check("the panel closed on that hold", not m.is_open())

	# ------- 6d. AND THE PLAYER'S OWN OS CAN SAY "THIS IS A HOLD" ------------
	# The threshold is the FALLBACK. The primary signal is the key echo — the OS
	# key repeat, firing on the delay the player set in their own keyboard
	# settings — so a hold long enough for their machine to repeat is a hold
	# here whatever this file's constant says. Synthesized, because a scenario
	# cannot make macOS repeat a key.
	await key(KEY_Q, true)
	await frames(2)
	check("the menu opened for the echo case", m.is_open())
	var e := InputEventKey.new()
	e.keycode = KEY_Q
	e.physical_keycode = KEY_Q
	e.pressed = true
	e.echo = true
	Input.parse_input_event(e)
	await frames(2)
	await key(KEY_Q, false)
	await frames(3)
	check("a press the OS repeated reads as a HOLD, well inside the window",
			not m.is_open(), "open=%s" % m.is_open())

	# ---------------- 7. opening it does not leave a tool mid-gesture --------
	# The Grip Beam carries for as long as the left button is held. Press Q in
	# the middle of that and the panel - a full-screen Control - is in a
	# position to swallow the button-up, which would leave a crate welded to
	# your face until you clicked again. See SpawnMenu.open().
	var beam: SandboxTool = null
	for mgr in _tree.get_nodes_in_group("tool_manager"):
		beam = (mgr as ToolManager).tools()[0]
	if check("the Grip Beam is reachable", beam != null):
		var crate := Props.spawn("prop_crate_wood",
				Transform3D(Basis.IDENTITY, p.global_position
						+ (-p.global_transform.basis.z) * 3.0 + Vector3.UP * 1.0))
		await settle([crate], 5.0)
		p.look_at_point(crate.global_position)
		await frames(3)
		await mouse_button(MOUSE_BUTTON_LEFT, true)
		await frames(6)
		var grabbed: bool = beam.call("held_body") == crate
		check("the beam is carrying a crate", grabbed,
				str(beam.call("held_body")))
		if grabbed:
			await key(KEY_Q, true)
			await frames(3)
			check("opening the menu mid-carry sets the prop down",
					beam.call("held_body") == null,
					"still holding %s" % str(beam.call("held_body")))
			await mouse_button(MOUSE_BUTTON_LEFT, false)
			await frames(2)
			# Past STICKY_HOLD, so this is the press-and-hold gesture and
			# letting go of Q closes the panel rather than sticking it open.
			await wait(SpawnMenu.STICKY_HOLD + 0.25)
			await key(KEY_Q, false)
			await frames(3)
			check("...and the menu closed normally afterwards", not m.is_open())
			check("the beam is empty-handed once the menu is gone",
					beam.call("held_body") == null)
		if is_instance_valid(crate):
			crate.queue_free()

	# ============== 8. PLACE MODE OWNS THE LEFT MOUSE BUTTON ================
	# The gap an earlier wave named and could not close: *"the proper fix is a
	# place-mode that survives the menu closing, and I couldn't build it: LMB
	# belongs to ToolManager the instant the panel is gone."* This is the check
	# that says it is closed. The Grip Beam is in your hands, a crate is armed,
	# and the click that puts the crate down must NOT also latch the beam onto
	# something — and the moment you cancel, the same button must go back to
	# working.
	if beam != null:
		var mgr := manager()
		if mgr != null:
			mgr.select(0)
			await frames(3)
		check("the Grip Beam is the tool in your hands", beam.tool_name() == "Grip Beam",
				beam.tool_name())
		# A prop for the beam to grab if the placing click leaked through.
		var bait := Props.spawn("prop_crate_wood",
				Transform3D(Basis.IDENTITY, p.global_position
						+ (-p.global_transform.basis.z) * 3.0 + Vector3.UP * 0.5))
		await settle([bait], 5.0)
		p.look_at_point(bait.global_position)
		await frames(4)

		await tap_q()
		await frames(3)
		var id := "prop_barrel_plastic"
		m.reveal(id)
		await frames(2)
		var tr := m.tile_rect(id)
		if check("the barrel has a tile to click", tr.size.x > 0.0, str(tr)):
			await click_at(tr.get_center())
			await frames(4)
			check("clicking a PROP tile shuts the panel and arms it",
					not m.is_open() and m.placing_key() == id,
					"open=%s placing='%s'" % [m.is_open(), m.placing_key()])
			check("...and the mouse went back to the game", 
					Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED)
			check("...with the world ghost of that prop standing at the crosshair",
					m.ghost_visible() and m.armed_id() == id,
					"visible=%s armed=%s" % [m.ghost_visible(), m.armed_id()])
			var n0 := _tree.get_nodes_in_group("prop").size()
			await world_click(MOUSE_BUTTON_LEFT)
			await frames(4)
			check("the placing click spawned exactly one prop",
					_tree.get_nodes_in_group("prop").size() == n0 + 1,
					"%d -> %d" % [n0, _tree.get_nodes_in_group("prop").size()])
			check("THE ACTIVE TOOL DID NOT ALSO FIRE",
					beam.call("held_body") == null,
					"the beam latched onto %s" % str(beam.call("held_body")))
			check("...and it is STILL armed, so you can lay a row",
					m.placing_key() == id and m.placed_count() == 1,
					"placing='%s' placed=%d" % [m.placing_key(), m.placed_count()])
			# Three more, one click each, with the panel shut the whole time.
			var n1 := _tree.get_nodes_in_group("prop").size()
			for i in 3:
				p.global_position += Vector3(1.2, 0.0, 0.0)
				await frames(3)
				await world_click(MOUSE_BUTTON_LEFT)
				await frames(3)
			check("four clicks lay four barrels without re-opening the menu",
					_tree.get_nodes_in_group("prop").size() == n1 + 3
					and m.placed_count() == 4,
					"%d -> %d, placed=%d" % [n1,
							_tree.get_nodes_in_group("prop").size(), m.placed_count()])
			await shot("armed_row_placed")

			# RMB cancels, and hands the button back.
			await world_click(MOUSE_BUTTON_RIGHT)
			await frames(4)
			check("RMB puts the armed prop back", m.placing_key() == ""
					and m.placing_kind() == "",
					"placing='%s' kind='%s'" % [m.placing_key(), m.placing_kind()])
			check("...and the ghost goes with it", not m.ghost_visible())
			check("...and the place line is off the screen", not m.place_hud_visible())
			var n2 := _tree.get_nodes_in_group("prop").size()
			p.look_at_point(bait.global_position)
			await frames(4)
			await mouse_button(MOUSE_BUTTON_LEFT, true)
			await frames(8)
			check("THE LEFT MOUSE BUTTON IS THE TOOL BELT'S AGAIN",
					beam.call("held_body") != null,
					"the beam picked up %s" % str(beam.call("held_body")))
			check("...and that click spawned nothing",
					_tree.get_nodes_in_group("prop").size() == n2,
					"%d -> %d" % [n2, _tree.get_nodes_in_group("prop").size()])
			await mouse_button(MOUSE_BUTTON_LEFT, false)
			await frames(4)
		for b in _tree.get_nodes_in_group("prop"):
			if is_instance_valid(b):
				(b as Node).queue_free()
		await frames(2)

	if is_instance_valid(falling):
		falling.queue_free()
	await frames(2)
