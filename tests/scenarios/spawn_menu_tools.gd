extends SpawnMenuScenario

## THE TOOL COLUMN: THE LIVE LIST, THE SELECTION, AND A SETTING THAT REALLY
## CHANGES WHAT THE TOOL DOES.
##
## The last one is the check worth writing carefully. It would be easy — and
## worthless — to drag the slack slider and then assert that the slider moved.
## So this scenario drags the Rope tool's slack from its shipped 1.25 m to 6 m
## through the menu, closes the menu, ties a real rope between two real crates
## with two real clicks, and measures the rope that came out: `RopeLink.length`
## is the click-to-click distance plus the slack, so a rope 4.75 m longer than
## the default would have made it is the tool's BEHAVIOUR having changed, not
## the UI's opinion of it.

const WANT_SLACK := 6.0

func run() -> void:
	await frames(4)
	var m := menu()
	var p := player()
	var mgr := manager()
	if not check("the spawn menu is in the scene", m != null):
		return
	if not check("the tool belt is in the scene", mgr != null):
		return

	await tap_q()
	await frames(3)

	# -------------------------------------------------- 1. the live list -----
	var drawn := m.listed_tools()
	var live := PackedStringArray()
	for t in mgr.tools():
		live.append(t.tool_name())
	check("the menu draws a row for every tool the manager has",
			drawn.size() == live.size(), "menu %d, manager %d: %s vs %s"
			% [drawn.size(), live.size(), ", ".join(drawn), ", ".join(live)])
	var same := drawn.size() == live.size()
	for i in mini(drawn.size(), live.size()):
		if drawn[i] != live[i]:
			same = false
			note("row %d: menu says '%s', manager says '%s'" % [i, drawn[i], live[i]])
	check("the tool list is ToolManager's, in ToolManager's order, not a copy", same,
			", ".join(drawn))
	check("all eleven Multi-Tool modes and the Grip Beam are there",
			live.size() >= 12, "%d tools" % live.size())
	await shot("tool_column")

	# --------------------------------------------- 2. selecting from it ------
	var rope_i := mgr.index_of_name("Rope")
	if not check("the manager knows a tool called Rope", rope_i >= 0):
		return
	var before_i := mgr.active_index()
	check("the Grip Beam is the tool in hand to start with", before_i == 0,
			mgr.active_name())
	var rr := m.tool_rect(rope_i)
	if not check("the Rope row is on screen", rr.size.x > 0.0, str(rr)):
		return
	await click_at(rr.get_center())
	await frames(3)
	check("clicking a tool row makes it the active tool",
			mgr.active_index() == rope_i and mgr.active_name() == "Rope",
			"active is now '%s'" % mgr.active_name())

	# ...and it is a real switch, not a highlight: the tool itself says so.
	var rope: SandboxTool = mgr.active()
	check("the selected tool reports itself active", rope.is_active())
	var beam: SandboxTool = mgr.tools()[0]
	check("the tool it switched away from was deselected", not beam.is_active())

	# -------------------------------------- 3. the settings really render ----
	var listed := m.listed_settings()
	check("the Rope tool's setting is drawn", listed.size() == 1
			and String(listed[0]["key"]) == "slack",
			str(listed))
	# The wheel tool is the one with five settings, one of which is a bool - the
	# menu has to draw that as a checkbox, not as a two-notch slider.
	var wheel_i := mgr.index_of_name("Wheel")
	if wheel_i >= 0:
		await click_at(m.tool_rect(wheel_i).get_center())
		await frames(3)
		var wl := m.listed_settings()
		var bools := 0
		var sliders := 0
		for e in wl:
			if bool(e["bool"]):
				bools += 1
			else:
				sliders += 1
		check("a many-setting tool renders all of them", wl.size() >= 4, "%d rows" % wl.size())
		check("a 0/1 setting is drawn as a checkbox, the rest as sliders",
				bools >= 1 and sliders >= 3, "%d checkboxes, %d sliders" % [bools, sliders])
		await shot("wheel_settings")
		# And the checkbox is clickable and really flips the tool's own flag.
		var wheel: SandboxTool = mgr.active()
		var was := _value_of(wheel, "reversed")
		var box := m.setting_track("reversed")
		if check("the checkbox has a hit box", box.size.x > 0.0, str(box)):
			await click_at(box.get_center())
			await frames(2)
			check("clicking the checkbox flips the tool's setting",
					not is_equal_approx(_value_of(wheel, "reversed"), was),
					"%.0f -> %.0f" % [was, _value_of(wheel, "reversed")])
			await click_at(box.get_center())
			await frames(2)
			check("...and clicking it again flips it back",
					is_equal_approx(_value_of(wheel, "reversed"), was))
		await click_at(m.tool_rect(rope_i).get_center())
		await frames(3)

	# ------------------------ 4. dragging a slider changes the TOOL ----------
	rope = mgr.active()
	var default_slack := _value_of(rope, "slack")
	check("the Rope tool starts at its shipped slack", is_equal_approx(default_slack, 1.25),
			"%.2f m" % default_slack)
	var track := m.setting_track("slack")
	if not check("the slack slider has a track to drag", track.size.x > 0.0, str(track)):
		return
	# SLACK_MIN 0, SLACK_MAX 8 -> 6 m is three quarters along the track.
	var to := Vector2(track.position.x + track.size.x * (WANT_SLACK / 8.0),
			track.get_center().y)
	var from := Vector2(track.position.x + 4.0, track.get_center().y)
	# THE DRAG IS SPELT OUT HERE RATHER THAN CALLED THROUGH `drag()`, and the
	# reason is worth keeping. `drag()` injects eight motion events one process
	# frame apart; the engine coalesces motion events that arrive that fast, and
	# what `_input_tools` then applied was not the position that was sent —
	# measured, an eight-step drag to 75% of the track set the slack to its 8.00 m
	# MAXIMUM. Two frames between the press and the motion is enough for each
	# event to be delivered on its own, and the two notes below now say
	# separately what the press did and what the motion did, which the old
	# single check could not distinguish. Same synthetic events, same assertion,
	# one more thing proved.
	note("track %s ; dragging from %s to %s" % [track, from, to])
	await move_to(from)
	await frames(1)
	var d := InputEventMouseButton.new()
	d.button_index = MOUSE_BUTTON_LEFT
	d.pressed = true
	d.position = from
	d.global_position = from
	Input.parse_input_event(d)
	await frames(2)
	note("straight after the PRESS at the left end of the track, slack is %.2f"
			% _value_of(rope, "slack"))
	await move_to(to)
	await frames(2)
	note("after one motion to 75%% of the track, slack is %.2f"
			% _value_of(rope, "slack"))
	var u := InputEventMouseButton.new()
	u.button_index = MOUSE_BUTTON_LEFT
	u.pressed = false
	u.position = to
	u.global_position = to
	Input.parse_input_event(u)
	await frames(2)
	await frames(3)
	var set_slack := _value_of(rope, "slack")
	check("dragging the slider moves the setting", absf(set_slack - WANT_SLACK) < 0.3,
			"%.2f m (wanted %.2f)" % [set_slack, WANT_SLACK])
	check("the tool's own property changed, not just the menu's copy",
			absf(rope.get("slack") - set_slack) < 0.001,
			"RopeTool.slack = %.2f" % rope.get("slack"))
	check("the HUD readout agrees with the slider",
			rope.setting_text().contains("%.2f" % set_slack), rope.setting_text())
	await shot("slack_set")

	# ------------------- 5. ...and the rope that comes out is longer ---------
	await key(KEY_Q, true)
	await key(KEY_Q, false)
	await frames(3)
	check("the menu closed", not m.is_open())

	var fwd := -p.global_transform.basis.z
	var right := p.global_transform.basis.x
	var base := p.global_position + fwd * 4.5
	var a := Props.spawn("prop_crate_wood",
			Transform3D(Basis.IDENTITY, base - right * 1.6 + Vector3.UP * 0.6))
	var b := Props.spawn("prop_crate_wood",
			Transform3D(Basis.IDENTITY, base + right * 1.6 + Vector3.UP * 0.6))
	await settle([a, b], 6.0)
	if not check("two crates to tie together", a != null and b != null):
		return

	p.look_at_point(a.global_position)
	await frames(3)
	await click(MOUSE_BUTTON_LEFT)
	await frames(2)
	check("the first click took crate A", rope.get("_first") == a,
			str(rope.get("_first")))
	p.look_at_point(b.global_position)
	await frames(3)
	await click(MOUSE_BUTTON_LEFT)
	await frames(3)

	var link: RopeLink = null
	for n in ToolConstraint.all(_tree):
		if n is RopeLink:
			link = n as RopeLink
	if not check("a rope was really tied", link != null):
		return
	var pa: Vector3 = a.global_transform * link.local_a
	var pb: Vector3 = b.global_transform * link.local_b
	var span := pa.distance_to(pb)
	var measured := link.length - span
	note("rope span %.3f m, rope length %.3f m -> %.3f m of slack" % [span, link.length, measured])
	check("the rope was built with the slack the MENU set, not the default",
			absf(measured - set_slack) < 0.2,
			"%.2f m of slack in the rope, menu asked for %.2f, default is %.2f"
			% [measured, set_slack, default_slack])
	check("...which is measurably different from the default", absf(measured - default_slack) > 1.0,
			"%.2f vs %.2f" % [measured, default_slack])
	await shot("rope_with_menu_slack")

	# Leave the tool belt as we found it.
	rope.set_setting("slack", default_slack)
	if is_instance_valid(link):
		link.queue_free()
	for prop in [a, b]:
		if is_instance_valid(prop):
			prop.queue_free()
	await frames(2)

	await _the_deepest_tool_fits(1280, 720)
	await _the_deepest_tool_fits(1600, 900)


# =====================================================================
#  THE STRESS CASE: THE LONGEST BELT AND THE DEEPEST TOOL, TOGETHER
# =====================================================================
## §8 puts the tool list and the active tool's settings in ONE column, so the
## worst frame this menu can be asked to draw is the whole belt with the tool
## that carries the most settings in your hand. That frame has never been drawn
## by a scenario, and it did not fit: with 31 tools and a 7-setting tool the
## list overran the column and put the sliders off the bottom of the window —
## the same class of bug `spawn_menu_tools` caught once already at 25 tools,
## when the slack track was drawn at y = 779.8 on a 720 px screen.
##
## The column solves its own geometry now (`SpawnMenu._tool_geometry()`): the
## list folds into as many columns as it needs and the SETTINGS fold with it, so
## the reserve is made for the deepest tool on the belt whichever tool is in
## your hand and the rows never move as you walk it. This drives the real thing
## and measures the real rects, at both resolutions.
func _the_deepest_tool_fits(w: int, h: int) -> void:
	var tag := "%dx%d" % [w, h]
	DisplayServer.window_set_size(Vector2i(w, h))
	await frames(8)
	var m := menu()
	var mgr := manager()
	if m == null or mgr == null:
		return
	# The deepest tool on the LIVE belt, found rather than named.
	var deep := -1
	var deep_n := 0
	for i in mgr.tools().size():
		var n: int = (mgr.tools()[i] as SandboxTool).settings().size()
		if n > deep_n:
			deep_n = n
			deep = i
	if not check("[%s] some tool on the belt carries settings" % tag, deep >= 0,
			"deepest has %d" % deep_n):
		return
	mgr.select(deep)
	await frames(3)
	if not m.is_open():
		await tap_q()
	await frames(6)
	var tool: SandboxTool = mgr.tools()[deep]
	note("[%s] the deepest tool on the belt is %s with %d settings"
			% [tag, tool.tool_name(), deep_n])

	var panel := m.panel_rect()
	var geo := m.tool_geometry()
	note("[%s] the column solves to %d list cols x %d rows at %.1f px, settings %d cols x %d rows"
			% [tag, int(geo["cols"]), int(geo["rows"]), float(geo["row_h"]),
					int(geo["set_cols"]), int(geo["set_rows"])])

	# 1. every tool on the belt is still drawn, inside the panel.
	var spill := PackedStringArray()
	for i in mgr.tools().size():
		var r := m.tool_rect(i)
		if r.size.x <= 0.0 or r.end.y > panel.end.y - 1.0 \
				or r.end.x > panel.end.x + 1.0:
			spill.append("%s at %s" % [(mgr.tools()[i] as SandboxTool).tool_name(), r])
	check("[%s] ALL %d tools are drawn inside the panel with the deepest tool in hand"
			% [tag, mgr.tools().size()], spill.is_empty(), "%s" % [spill])

	# 2. ...and EVERY one of the deepest tool's settings is on the panel and
	#    clickable, which is the half that used to run off the bottom.
	var off := PackedStringArray()
	var lowest := 0.0
	for e in tool.settings():
		var key := String((e as Dictionary)["key"])
		var track := m.setting_track(key)
		if track.size.x <= 0.0:
			off.append("'%s' is not drawn" % key)
			continue
		lowest = maxf(lowest, track.end.y)
		if track.end.y > panel.end.y - SpawnMenu.FOOTER_H \
				or track.end.x > panel.end.x + 1.0 \
				or track.position.x < panel.position.x:
			off.append("'%s' at %s" % [key, track])
	check("[%s] every one of the %d settings is on the panel" % [tag, deep_n],
			off.is_empty(), "%s" % [off])
	note("[%s] the lowest setting track ends at y=%.0f; the panel foot is %.0f "
			% [tag, lowest, panel.end.y]
			+ "and the window is %d" % h)
	check("[%s] ...and on the screen" % tag, lowest < float(h), "%.0f" % lowest)

	# 3. the belt legend under them still reads the LIVE map.
	var rows := m.tool_key_rows()
	check("[%s] the belt legend names the keys the belt is bound to" % tag,
			rows.size() == SpawnMenu.TOOL_KEY_ROWS.size()
			and String((rows[0] as Array)[0])
					== KeyNames.chord_of(["tool_prev", "tool_next"], " "),
			"%s" % [rows])
	await shot("deepest_tool_%s" % tag)
	await tap_q()
	await frames(4)
	mgr.select(0)
	await frames(2)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await frames(6)


func _value_of(tool: SandboxTool, key: String) -> float:
	for e in tool.settings():
		if String((e as Dictionary)["key"]) == key:
			return float((e as Dictionary).get("value", 0.0))
	return NAN
