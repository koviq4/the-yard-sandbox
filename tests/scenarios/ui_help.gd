extends SpawnMenuScenario

## THE MANUAL, DRIVEN AND PHOTOGRAPHED.
##
## `HelpScreen` exists because seventeen bound actions plus Q, E, Shift+E, R,
## 1-9 and Escape were, until now, taught by nothing at all — and because two of
## the gestures the game is built around give a WRONG answer when you try the
## obvious thing (`1` alone on a cart, `Shift+E` after you have carried
## something somewhere).
##
## A manual is worth exactly as much as it is accurate, so the checks below are
## mostly about DRIFT, and the two that matter are these:
##
##   * an action added to the InputMap AT RUNTIME appears on the screen on the
##     next draw, under "Anything else", flagged as undescribed;
##   * a tool added to the live `ToolManager` AT RUNTIME does the same.
##
## A hardcoded copy of the control list cannot pass either of those. Both probes
## are put back afterwards and the belt is checked back to its fourteen tools.
##
## The rest: it opens and closes on the key it prints, from the spawn menu row
## it draws, without pausing the game and without moving the aim by a
## thousandth of a radian; every non-`ui_` action and every live tool has a
## sentence; the four sections all render; and §8's palette holds on real
## pixels at both 1280x720 and 1600x900.

const COL_TEXT := Color8(232, 234, 237)     ## §3 UI text #e8eaed
const COL_PANEL := Color8(43, 46, 51)       ## §3 UI panel #2b2e33
const COL_ACCENT := Color8(61, 184, 242)    ## §3 UI accent #3db8f2
const TOL := 7.0

## The fourteen the brief names. Not a copy of the tool list — a check that the
## live list still contains all of them, which is a different claim.
## THE BELT IS BIGGER THAN THE BRIEF'S FOURTEEN NOW, and this check counts what
## is actually on it rather than a number somebody typed. `THE_FOURTEEN` is
## still asserted by NAME below — the brief's fourteen must all be there — and
## `THE_REST` is everything a later wave added, so a tool that is dropped or
## renamed still fails loudly instead of hiding inside a >= .
## ...and the weapons wave's four. Extended BY NAME rather than by loosening the
## count, which is the whole point of this constant: the check below says the
## live belt is EXACTLY the tools this file knows about, so a tool that is
## dropped or renamed still fails loudly.
## ...and the constraint wave's five. Same rule: extended BY NAME, never by
## loosening the count.
const THE_REST := ["Wing", "Hoverball",
		"Punt Rig", "Slug Pistol", "Slug Rifle", "Yard Sledge",
		"Elastic", "Slider", "Pulley", "Winch", "Keep-Upright",
		## The utility wave.
		"Lamp", "Emitter", "Trail", "Ignite", "Camera", "Physics"]
const THE_FOURTEEN := ["Grip Beam", "Weld", "Rope", "Axis", "Ball Socket",
		"No-Collide", "Remover", "Wheel", "Thruster", "Balloon", "Button",
		"Dynamite", "Colour", "Duplicator"]


func help() -> HelpScreen:
	for n in _tree.get_nodes_in_group(HelpScreen.GROUP):
		return n as HelpScreen
	return null


func run() -> void:
	await frames(4)
	var h := help()
	if not check("the manual is in the scene", h != null):
		return

	await _a_it_opens_and_closes(h)
	await _b_the_lists_are_live(h)
	await _c_it_says_the_things_it_exists_to_say(h)
	await _d_every_section_renders(h)
	await _e_the_palette(h)
	await _f_reachable_from_the_spawn_menu(h)
	await _g_the_runtime_drift_probes(h)
	await _h_the_controls_card()
	await _i_the_doors(h)
	await _j_no_label_names_a_dead_key(h)


# =====================================================================
#  A. it opens, it closes, it gives the mouse back, it never pauses
# =====================================================================
func _a_it_opens_and_closes(h: HelpScreen) -> void:
	check("there is a `help` action in the input map",
			InputMap.has_action("help"), "")
	var keys := HelpScreen.keys_for("help")
	note("the manual prints its own key as '%s'" % keys)
	# THE KEY IT PRINTS FIRST MUST BE A KEY macOS LETS THROUGH. F1..F4 are
	# screen brightness / Mission Control / Spotlight on a Mac unless the player
	# has ticked "use F1, F2 etc. as standard function keys", so the manual, the
	# card, the tutorial and the environment panel were all unreachable as
	# shipped — the player who paid for this wave pressed F1 and the screen just
	# dimmed. The letters are event 0 now and the F-keys are still event 1.
	check("...and the key it leads with is a plain letter, not an F-key",
			_is_letter_key(action_code("help")),
			HelpScreen.code_name(action_code("help")))
	check("...with the F-key kept as a second event for anyone who has them",
			action_codes("help").has(KEY_F1), keys)

	var p := player()
	var yaw0: float = p.yaw
	var pitch0: float = p.pitch

	# THE KEY THE SCREEN PRINTS IS THE KEY THAT OPENS IT. Driven through the
	# real input path, not by calling open().
	await tap_action("help")
	await frames(3)
	check("the key it prints opens it", h.is_open(), "")
	check("the mouse is free while it is up",
			Input.get_mouse_mode() == Input.MOUSE_MODE_VISIBLE,
			str(Input.get_mouse_mode()))
	check("THE GAME DOES NOT PAUSE", not _tree.paused, "")

	# ...and physics really is still running behind it: a crate dropped from 6 m
	# keeps falling while the manual is on the screen.
	var crate := Props.spawn("prop_crate_wood", Transform3D(Basis(),
			p.global_position + Vector3(0, 6, 0) - p.global_basis.z * 3.0))
	if crate != null:
		var y0: float = crate.global_position.y
		await wait(0.45)
		check("...and a crate dropped behind the panel keeps falling",
				crate.global_position.y < y0 - 0.4,
				"fell %.2f m with the manual open" % (y0 - crate.global_position.y))
		crate.queue_free()
		await frames(2)

	# The mouse is the panel's while it is up: waving it must not turn the head.
	var yaw_open: float = p.yaw
	await look(Vector2(400.0, 160.0))
	await frames(2)
	check("the mouse belongs to the panel — the camera does not turn under it",
			absf(p.yaw - yaw_open) < 0.0005 and absf(p.pitch - pitch0) < 0.0005,
			"yaw moved %.6f rad" % absf(p.yaw - yaw_open))

	await tap_action("help")
	await frames(3)
	check("...and closes it again", not h.is_open(), "")
	check("the mouse is captured again",
			Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED,
			str(Input.get_mouse_mode()))
	# Godot's transition out of MOUSE_MODE_CAPTURED and back delivers one large
	# relative motion. If the screen did not put the aim back it would kick the
	# camera every single time.
	check("the camera did not jump: the aim comes back exactly where it went",
			absf(p.yaw - yaw0) < 0.0005 and absf(p.pitch - pitch0) < 0.0005,
			"yaw %.6f -> %.6f, pitch %.6f -> %.6f" % [yaw0, p.yaw, pitch0, p.pitch])

	# Escape closes it too, which is what every panel in this game does.
	await tap_action("help")
	await frames(2)
	check("...and it is open again", h.is_open(), "")
	await tap(KEY_ESCAPE)
	await frames(3)
	check("Escape closes it", not h.is_open(), "")
	check("...and gives the mouse back",
			Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED,
			str(Input.get_mouse_mode()))


# =====================================================================
#  B. every list on the screen matches the thing it describes
# =====================================================================
func _b_the_lists_are_live(h: HelpScreen) -> void:
	# --- the control list vs the InputMap -----------------------------------
	var want := {}
	for a in InputMap.get_actions():
		if not String(a).begins_with("ui_"):
			want[String(a)] = true
	var rows := h.control_rows()
	var got := {}
	var dupes := PackedStringArray()
	for r in rows:
		var action := String((r as Dictionary)["action"])
		if got.has(action):
			dupes.append(action)
		got[action] = true
	note("the input map binds %d game actions; the manual lists %d rows"
			% [want.size(), rows.size()])
	var missing := PackedStringArray()
	for a in want:
		if not got.has(a):
			missing.append(String(a))
	check("every action the game binds is on the screen",
			missing.is_empty(), "missing %s" % [missing])
	check("...and none of them twice", dupes.is_empty(), "%s" % [dupes])
	var extra := PackedStringArray()
	for a in got:
		if not want.has(a):
			extra.append(String(a))
	check("...and the screen invents none", extra.is_empty(), "%s" % [extra])
	check("the seventeen bound actions are all there", want.size() >= 17,
			"%d actions" % want.size())

	# --- the KEY printed is the key the engine will fire on ------------------
	# Recomputed here straight from the InputMap rather than trusting the
	# screen's own helper, so a bug in that helper cannot hide behind itself.
	var wrong := PackedStringArray()
	for r in rows:
		var d: Dictionary = r
		var action := String(d["action"])
		var mine := PackedStringArray()
		for e in InputMap.action_get_events(action):
			if e is InputEventKey:
				var k := e as InputEventKey
				var code: int = k.physical_keycode if k.physical_keycode != 0 else k.keycode
				mine.append(HelpScreen.code_name(code))
		if " / ".join(mine) != String(d["keys"]):
			wrong.append("%s: '%s' vs '%s'" % [action, d["keys"], " / ".join(mine)])
	check("the key printed against each action is the key the input map holds",
			wrong.is_empty(), "%s" % [wrong])

	# --- the tool list vs the live ToolManager -------------------------------
	var mgr := manager()
	if check("the tool belt is in the scene", mgr != null):
		var live := PackedStringArray()
		for t in mgr.tools():
			live.append(t.tool_name())
		var shown := PackedStringArray()
		for r in h.tool_rows():
			shown.append(String((r as Dictionary)["name"]))
		note("the belt: %s" % [live])
		check("the manual's tool list IS the belt, in belt order",
				shown == live, "%s vs %s" % [shown, live])
		check("...and it is the brief's fourteen plus everything since",
				live.size() == THE_FOURTEEN.size() + THE_REST.size(),
				"%d tools, expected %d" % [live.size(),
						THE_FOURTEEN.size() + THE_REST.size()])
		var absent := PackedStringArray()
		for n in THE_FOURTEEN:
			if not live.has(n):
				absent.append(String(n))
		check("...all fourteen by name", absent.is_empty(), "%s" % [absent])
		# `absent_since`, not `missing`: there is already a `missing` at function
		# scope for the InputMap comparison and GDScript forbids shadowing, so
		# this file would not parse at all. (Left by the wave that added
		# THE_REST; renamed rather than reverted — the check itself is right.)
		var absent_since := PackedStringArray()
		for n in THE_REST:
			if not live.has(n):
				absent_since.append(String(n))
		check("...and every tool added since, by name", absent_since.is_empty(),
				"%s" % [absent_since])

	# --- nothing is listed without an explanation ----------------------------
	var un := h.undescribed()
	check("every action and every tool on the screen has a sentence",
			un.is_empty(), "%s" % [un])

	# --- the raw keys come from the constants the game branches on -----------
	var raw := h.raw_rows()
	var raw_keys := PackedStringArray()
	for r in raw:
		raw_keys.append(String((r as Dictionary)["keys"]))
	note("raw keys listed: %s" % [raw_keys])
	check("the spawn-menu key on the screen is the one SpawnMenu reads",
			raw_keys.has(HelpScreen.code_name(SpawnMenu.KEY_OPEN)),
			"%s" % [raw_keys])
	check("the rotate key is the one the Grip Beam reads",
			raw_keys.has(HelpScreen.code_name(GripBeam.KEY_ROTATE)), "")
	check("the unfreeze key is the one the Grip Beam reads",
			raw_keys.has(HelpScreen.code_name(GripBeam.KEY_UNFREEZE)), "")
	check("the snap modifier is the one the Grip Beam reads",
			raw_keys.has("%s+%s" % [HelpScreen.code_name(GripBeam.KEY_SNAP),
					HelpScreen.code_name(GripBeam.KEY_ROTATE)]), "")
	# THE SECOND SNAP. Same rule as the row above it: the string is built out of
	# `GripBeam.KEY_ALIGN`, so rebinding the gesture rebinds the manual and a
	# hardcoded "Ctrl+E" in this file would be the drift the screen exists to
	# prevent.
	check("the square-to-a-prop modifier is the one the Grip Beam reads",
			raw_keys.has("%s+%s" % [HelpScreen.code_name(GripBeam.KEY_ALIGN),
					HelpScreen.code_name(GripBeam.KEY_ROTATE)]),
			"%s" % [raw_keys])
	check("...and it is a DIFFERENT key from the world snap",
			GripBeam.KEY_ALIGN != GripBeam.KEY_SNAP,
			"align=%d snap=%d" % [GripBeam.KEY_ALIGN, GripBeam.KEY_SNAP])
	check("the number-key range is ToolBindings' own",
			raw_keys.has("%s to %s" % [HelpScreen.code_name(ToolBindings.KEY_BASE),
					HelpScreen.code_name(ToolBindings.KEY_BASE + ToolBindings.SLOTS - 1)]),
			"")

	# AND THE KEY IT NAMES REALLY DOES IT. A manual that prints the right string
	# for the wrong reason is still wrong.
	await tap(KEY_Q)
	await frames(3)
	var m := menu()
	check("the key the manual gives for the spawn menu really opens it",
			m != null and m.is_open(), "")
	await tap(KEY_Q)
	await frames(3)


# =====================================================================
#  C. the six gestures, and the walkthrough
# =====================================================================
func _c_it_says_the_things_it_exists_to_say(h: HelpScreen) -> void:
	h.set_section("gestures")
	await frames(2)
	var text := " ".join(h.body_lines()).to_lower()

	check("it says one key does not turn a cart and 1 + 4 does",
			text.contains("1 and 4") and text.contains("skid-steer")
			and text.contains("one side"),
			"%d chars of gesture text" % text.length())
	check("it says Shift+E must be pressed the MOMENT you pick something up",
			text.contains("shift+e") and text.contains("45 degrees")
			and text.contains("corner"), "")
	check("it says right-click freezes, mid-fall, and R unfreezes",
			text.contains("right mouse button freezes")
			and text.contains("mid-fall") and text.contains("press r"), "")
	check("...and that a freeze pins the prop where you were AIMING",
			text.contains("aiming") and text.contains("resting on something"), "")
	check("it says the two-click tools want prop A then prop B",
			text.contains("prop a") and text.contains("prop b")
			and text.contains("two clicks"), "")
	check("it says the Duplicator's ghost staying up is deliberate",
			text.contains("ghost") and text.contains("second copy"), "")
	check("it says heavy props lag the beam on purpose",
			text.contains("760 kg") and text.contains("weighs"), "")
	# THE FLIGHT WAVE'S GESTURE. An aeroplane is the one machine in the game
	# whose movement keys do not mean what they mean everywhere else, and a
	# player who tries W expecting to go forward gets a dive. It has to say
	# which key climbs, that A/D are roll AND rudder, that the number keys are
	# still the throttle, and that the mouse is the head rather than the stick.
	check("it says an aeroplane is flown on the movement keys, and S is UP",
			text.contains("fly") and text.contains("s pulls the nose up")
			and text.contains("w puts it down"),
			"%d chars of gesture text" % text.length())
	check("...that A and D roll it and work the rudder with it",
			text.contains("a and d roll it") and text.contains("rudder"), "")
	check("...that the number keys are still the throttle and the height",
			text.contains("number keys") and text.contains("throttle")
			and text.contains("hoverball"), "")
	check("...and that the mouse is your HEAD, not the stick",
			text.contains("mouse is your head")
			and text.contains("not the stick"), "")
	# THE GESTURE THE SECOND FREE-PLAY WAVE SAID WAS MISSING. It has to say what
	# it does, that it is different from Shift+E, that you can SEE it before you
	# commit, and what happens when there is nothing to square to.
	check("it says Ctrl+E squares a part to the prop under the crosshair",
			text.contains("ctrl+e") and text.contains("crosshair")
			and text.contains("shift+e"), "")
	check("...that you can see the reference and the result before committing",
			text.contains("cross") and text.contains("ghost"), "")
	check("...and what it does when there is nothing to square to",
			text.contains("point at the ground"), "")
	# ...and the KEY it names is the key the beam reads, not a second copy.
	check("...naming the key the Grip Beam actually branches on",
			text.contains(("%s+%s" % [HelpScreen.code_name(GripBeam.KEY_ALIGN),
					HelpScreen.code_name(GripBeam.KEY_ROTATE)]).to_lower()), "")

	# The walkthrough.
	h.set_section("cart")
	await frames(2)
	var steps := h.steps()
	check("there is a numbered walkthrough", steps.size() >= 8,
			"%d steps" % steps.size())
	var all := " ".join(PackedStringArray(steps)).to_lower()
	for word in ["chassis", "weld", "wheel", "key 1", "freeze", "unfreeze"]:
		check("step %s: the walkthrough covers '%s'"
				% ["-", word], all.contains(word), "")
	check("...and it ends by driving it",
			all.contains("1 and 3") and all.contains("1 and 4"), "")

	# The tools section: a sentence each for all fourteen.
	h.set_section("tools")
	await frames(2)
	var tools_text := " ".join(h.body_lines())
	var thin := PackedStringArray()
	for r in h.tool_rows():
		var d: Dictionary = r
		if String(d["text"]).length() < 40:
			thin.append(String(d["name"]))
	check("every tool gets a real sentence, not a label", thin.is_empty(),
			"too short: %s" % [thin])
	note("the tools section runs to %d characters" % tools_text.length())


# =====================================================================
#  D. all four sections render, and the long ones scroll
# =====================================================================
func _d_every_section_renders(h: HelpScreen) -> void:
	await tap_action("help")
	await frames(3)
	if not check("open for the drawing checks", h.is_open()):
		return
	for id in HelpScreen.SECTIONS:
		h.set_section(String(id))
		await frames(3)
		check("the '%s' section has content" % id, h.body_lines().size() >= 3,
				"%d lines" % h.body_lines().size())
		await shot("section_%s" % id)

	# Scrolling: the controls section is longer than the panel, and the wheel
	# must actually move it. Measured on the pixels, not on the variable.
	h.set_section("controls")
	await frames(3)
	var before := await frame()
	await scroll(false, 4)
	await frames(3)
	var after := await frame()
	var body := h.panel_rect()
	var moved := 0
	for y in range(int(body.position.y) + 120, int(body.end.y) - 60, 3):
		for x in range(int(body.position.x) + 260, int(body.end.x) - 60, 3):
			if chan_dist(before.get_pixel(x, y), after.get_pixel(x, y)) > 12.0:
				moved += 1
	check("the mouse wheel scrolls the body", moved > 200,
			"%d sampled pixels changed" % moved)
	await scroll(true, 8)
	await frames(2)


# =====================================================================
#  E. §8's palette, sampled off a real frame, at both resolutions
# =====================================================================
func _e_the_palette(h: HelpScreen) -> void:
	for res in [Vector2i(1280, 720), Vector2i(1600, 900)]:
		DisplayServer.window_set_size(res)
		await frames(6)
		h.set_section("controls")
		await frames(3)
		var img := await frame()
		var p := h.panel_rect()
		var tag := "%dx%d" % [res.x, res.y]

		# Bare panel: the strip under the tab column, below the blurb.
		var slate := patch(img, Vector2i(int(p.position.x + 100.0),
				int(p.end.y - 90.0)), 14, 14)
		note("[%s] panel slate %s (want %s)" % [tag, hex(slate), hex(COL_PANEL)])
		check("[%s] the manual's panel is §8's #2b2e33" % tag,
				chan_dist(slate, COL_PANEL) <= TOL,
				"%s, off by %.1f/255" % [hex(slate), chan_dist(slate, COL_PANEL)])

		# The active tab's 4 px bar - a solid block, so §3's accent can be read
		# without fighting anti-aliasing on a glyph.
		var tr := h.tab_rect("controls")
		if check("[%s] the active section has a row" % tag, tr.size.x > 0.0, str(tr)):
			var bar := patch(img, Vector2i(int(tr.position.x) + 1,
					int(tr.position.y) + 12), 2, 8)
			check("[%s] the selection is §3's #3db8f2" % tag,
					chan_dist(bar, COL_ACCENT) <= TOL,
					"%s, off by %.1f/255" % [hex(bar), chan_dist(bar, COL_ACCENT)])

		# The title, which is the only 18 px type on the panel.
		var title := Rect2(p.position.x + 18.0, p.position.y + 10.0, 150.0, 30.0)
		var best := Color(0, 0, 0)
		for y in range(int(title.position.y), int(title.end.y)):
			for x in range(int(title.position.x), int(title.end.x)):
				var c := img.get_pixel(x, y)
				if c.r + c.g + c.b > best.r + best.g + best.b:
					best = c
		check("[%s] the type is §3's #e8eaed" % tag,
				chan_dist(best, COL_TEXT) <= TOL,
				"%s, off by %.1f/255" % [hex(best), chan_dist(best, COL_TEXT)])

		# Hard rule 4, over the whole screen.
		var too_bright := 0
		var too_dark := 0
		for y in range(0, img.get_height(), 2):
			for x in range(0, img.get_width(), 2):
				var c := img.get_pixel(x, y)
				var hi: float = maxf(maxf(c.r, c.g), c.b)
				if hi > 1.0 - 0.5 / 255.0:
					too_bright += 1
				if hi < 0.5 / 255.0:
					too_dark += 1
		check("[%s] hard rule 4: no pure white and no pure black" % tag,
				too_bright == 0 and too_dark == 0,
				"%d white, %d black" % [too_bright, too_dark])
		await shot("palette_%s" % tag)

	DisplayServer.window_set_size(Vector2i(1280, 720))
	await frames(6)

	# §8's three sizes and no fourth. The ladder is scaled now — the whole UI
	# is, because the player could not read it while playing — so what is
	# asserted is that the manual's three sizes ARE the one shared ladder, that
	# the ladder is §8's 18 / 14 / 12 times the one factor, and that the three
	# still land on three DISTINCT whole px sizes (a scale that collapsed 14 and
	# 12 onto the same rasterisation would destroy the hierarchy silently).
	var px := [UiFont.font_size_for(HelpScreen.SIZE_TITLE),
			UiFont.font_size_for(HelpScreen.SIZE_BODY),
			UiFont.font_size_for(HelpScreen.SIZE_SMALL)]
	check("the manual's type IS the one shared ladder, not a fourth size",
			is_equal_approx(HelpScreen.SIZE_TITLE, UiScale.TITLE)
			and is_equal_approx(HelpScreen.SIZE_BODY, UiScale.BODY)
			and is_equal_approx(HelpScreen.SIZE_SMALL, UiScale.SMALL),
			"%.2f / %.2f / %.2f" % [HelpScreen.SIZE_TITLE,
					HelpScreen.SIZE_BODY, HelpScreen.SIZE_SMALL])
	check("...and the ladder is §8's 18 / 14 / 12 at the one scale factor",
			is_equal_approx(UiScale.TITLE, UiScale.BASE_TITLE * UiScale.F)
			and is_equal_approx(UiScale.BODY, UiScale.BASE_BODY * UiScale.F)
			and is_equal_approx(UiScale.SMALL, UiScale.BASE_SMALL * UiScale.F),
			"x%.3f" % UiScale.F)
	check("...and the three still rasterise to three distinct px sizes",
			px[0] > px[1] and px[1] > px[2],
			"%d / %d / %d px" % [px[0], px[1], px[2]])
	note("the UI ladder is %d / %d / %d px (§8's 18 / 14 / 12 x %.2f)"
			% [px[0], px[1], px[2], UiScale.F])
	if h.is_open():
		await tap_action("help")
		await frames(3)


# =====================================================================
#  F. and you can get to it from the spawn menu
# =====================================================================
func _f_reachable_from_the_spawn_menu(h: HelpScreen) -> void:
	var m := menu()
	if not check("the spawn menu is in the scene", m != null):
		return
	await tap_q()
	await frames(3)
	if not check("the spawn menu opened", m.is_open()):
		return
	var r := m.help_rect()
	if not check("the spawn menu draws a 'How to play' row", r.size.x > 0.0, str(r)):
		return
	await shot("spawn_menu_row")
	await click_at(r.get_center())
	await frames(4)
	check("clicking it closes the menu and opens the manual",
			h.is_open() and not m.is_open(),
			"help=%s menu=%s" % [h.is_open(), m.is_open()])
	await shot("opened_from_menu")
	await tap(KEY_ESCAPE)
	await frames(3)


# =====================================================================
#  G. THE DRIFT PROBES — the checks a hardcoded copy cannot pass
# =====================================================================
func _g_the_runtime_drift_probes(h: HelpScreen) -> void:
	# 1. An action that did not exist when this screen was written.
	const PROBE := "zz_help_probe"
	if InputMap.has_action(PROBE):
		InputMap.erase_action(PROBE)
	InputMap.add_action(PROBE)
	var e := InputEventKey.new()
	e.physical_keycode = KEY_F12
	InputMap.action_add_event(PROBE, e)
	await frames(2)

	var found := {}
	for r in h.control_rows():
		found[String((r as Dictionary)["action"])] = r
	check("an action added to the input map AT RUNTIME appears on the screen",
			found.has(PROBE), "%d rows" % found.size())
	if found.has(PROBE):
		var row: Dictionary = found[PROBE]
		check("...under 'Anything else', so nothing can fall off the list",
				String(row["group"]) == "Anything else", String(row["group"]))
		check("...with the key it was actually bound to",
				String(row["keys"]) == HelpScreen.code_name(KEY_F12),
				String(row["keys"]))
		check("...and flagged as having no sentence rather than hidden",
				not bool(row["described"]), "")
	check("...and the screen says so out loud",
			h.undescribed().has("action:" + PROBE), "%s" % [h.undescribed()])

	InputMap.erase_action(PROBE)
	await frames(2)
	var still := false
	for r in h.control_rows():
		if String((r as Dictionary)["action"]) == PROBE:
			still = true
	check("...and it leaves again when the action does", not still, "")
	check("the manual is clean again", h.undescribed().is_empty(),
			"%s" % [h.undescribed()])

	# 2. A tool that did not exist when this screen was written.
	var mgr := manager()
	if not check("the tool belt is still there for the second probe", mgr != null):
		return
	var before := mgr.tools().size()
	var active_before := mgr.active_name()
	var probe := SandboxTool.new()
	probe.name = "ZzHelpProbeTool"
	mgr.add_child(probe)
	mgr.call("_collect")
	await frames(2)
	var names := PackedStringArray()
	for r in h.tool_rows():
		names.append(String((r as Dictionary)["name"]))
	check("a tool added to the belt AT RUNTIME appears in the manual",
			names.size() == before + 1 and names.has("Tool"),
			"%d -> %d: %s" % [before, names.size(), names])
	check("...and is flagged as undescribed rather than silently omitted",
			h.undescribed().has("tool:Tool"), "%s" % [h.undescribed()])

	probe.queue_free()
	await frames(3)
	mgr.call("_collect")
	await frames(2)
	check("the belt is back to its %d tools" % before,
			mgr.tools().size() == before, "%d" % mgr.tools().size())
	check("...with the same tool in hand", mgr.active_name() == active_before,
			"%s vs %s" % [mgr.active_name(), active_before])
	check("...and the manual is accurate again", h.undescribed().is_empty(),
			"%s" % [h.undescribed()])


# =====================================================================
#  H. THE CONTROLS CARD — the thing a player who has never seen this game sees
# =====================================================================
## The manual was invisible: four correct pages behind a key nobody had been
## told about. This section is about the two surfaces that fix that, and the
## first-launch half of it is driven through the REAL decision the game boots
## through (`ControlsCard.boot_greeting()`), with the marker file deleted first,
## rather than through a flag only a test sets.
func _h_the_controls_card() -> void:
	var card := _card()
	if not check("the controls card is in the scene", card != null):
		return

	# --- it greets a player who has never dismissed it ----------------------
	ControlsCard.forget_seen()
	await frames(2)
	check("a game that has never been played has no 'seen' marker",
			ControlsCard.first_run_pending(), ControlsCard.SEEN_PATH)
	if card.is_open():
		card.close()
		await frames(2)
	var greeted := card.boot_greeting()
	await frames(3)
	check("THE FIRST LAUNCH PUTS THE CONTROLS ON THE SCREEN BY ITSELF",
			greeted and card.is_open(), "open=%s" % card.is_open())
	check("...with the greeting band, not just the bare list",
			card.is_greeting(), "")
	var greet := " ".join(card.greeting_lines())
	check("...and the greeting names the manual's key and the tutorial's",
			greet.contains(KeyNames.first_key_for("help"))
			and greet.contains(KeyNames.first_key_for("tutorial")), greet)
	check("...without pausing anything", not _tree.paused, "")
	check("...and without taking the mouse — you can read it mid-carry",
			Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED,
			str(Input.get_mouse_mode()))
	await shot("card_first_launch")

	# --- every row of it is the key the engine will fire on -----------------
	var rows := card.rows()
	note("the card lists %d rows" % rows.size())
	check("it is a GLANCE, not a second manual", rows.size() <= 12,
			"%d rows" % rows.size())
	var blank := PackedStringArray()
	for r in rows:
		var d: Dictionary = r
		if String(d["keys"]) == "" or String(d["text"]) == "":
			blank.append("%s / %s" % [d["keys"], d["text"]])
	check("...and no row is drawn with a missing key or a missing sentence",
			blank.is_empty(), "%s" % [blank])

	# THE DRIFT CHECK. Recomputed here straight from the InputMap and from the
	# constants the tools branch on, so a bug in the card's own helper cannot
	# hide behind itself. A hardcoded card cannot pass this.
	var want := {
		"Walk": HelpScreen.code_name(_first_code("move_forward")),
		"Change tool": HelpScreen.code_name(_first_code("tool_prev")),
		"Undo the last thing you made": HelpScreen.code_name(_first_code("undo")),
		"The full manual": HelpScreen.code_name(_first_code("help")),
		"Teach me: build a cart, step by step":
				HelpScreen.code_name(_first_code("tutorial")),
	}
	var wrong := PackedStringArray()
	for r in rows:
		var d: Dictionary = r
		var label := String(d["text"])
		if want.has(label) and not String(d["keys"]).contains(String(want[label])):
			wrong.append("%s: card says '%s', the input map says '%s'"
					% [label, d["keys"], want[label]])
	check("every key on the card is the key the input map holds",
			wrong.is_empty(), "%s" % [wrong])
	# ...and the three that are not in the input map at all are the three the
	# game reads raw, from the constants those scripts branch on.
	var keys := PackedStringArray()
	for r in rows:
		keys.append(String((r as Dictionary)["keys"]))
	check("the spawn-menu key on the card is the one SpawnMenu reads",
			keys.has(HelpScreen.code_name(SpawnMenu.KEY_OPEN)), "%s" % [keys])
	check("the unfreeze key is the one the Grip Beam reads",
			keys.has(HelpScreen.code_name(GripBeam.KEY_UNFREEZE)), "%s" % [keys])
	check("the snap chord is the one the Grip Beam reads",
			keys.has("%s+%s" % [HelpScreen.code_name(GripBeam.KEY_SNAP),
					HelpScreen.code_name(GripBeam.KEY_ROTATE)]), "%s" % [keys])
	# The card must name its own key or it is a panel you cannot get back.
	check("the card's footer says which key brings it back",
			card.footer_text().contains(KeyNames.first_key_for("controls")),
			card.footer_text())

	# --- no sentence on it runs off the edge of it --------------------------
	# The first frame of this card had two of them doing exactly that. The bar
	# is the card's own text column, asked of the card, so widening it or
	# lengthening a sentence both re-check here.
	var over := PackedStringArray()
	for r in rows:
		var d: Dictionary = r
		for line in card.row_lines(d):
			if UiFont.measure(line, ControlsCard.SIZE_SMALL) > card.text_width():
				over.append(String(d["text"]))
	check("no row on the card overflows the column it is drawn in",
			over.is_empty(), "%s" % [over])

	# --- §8, sampled off real pixels ----------------------------------------
	var pr: Rect2 = card.panel_rect()
	var img := await frame()
	if check("the card has a rect on the screen", pr.size.x > 0.0, str(pr)):
		# §3 SPECIFIES THE PANEL AT NINETY PER CENT, and unlike the manual this
		# card lays no scrim under itself — it is a HUD over a game you are
		# still playing, so what lands on the screen is #2b2e33 COMPOSITED over
		# the yard. Reading the raw hex here would be asking the card to be a
		# colour §3 does not ask for. So the same pixels are read with the card
		# down, the blend is computed from `COL_PANEL`'s own alpha, and the two
		# are compared — which checks the alpha as well as the hue.
		var at := Vector2i(int(pr.end.x) - 30, int(pr.end.y) - 15)
		var slate := patch(img, at, 14, 9)
		card.close()
		await frames(3)
		var bare := await frame()
		var bg := patch(bare, at, 14, 9)
		card.open(false)
		await frames(3)
		var a: float = ControlsCard.COL_PANEL.a
		var blend := Color(ControlsCard.COL_PANEL.r * a + bg.r * (1.0 - a),
				ControlsCard.COL_PANEL.g * a + bg.g * (1.0 - a),
				ControlsCard.COL_PANEL.b * a + bg.b * (1.0 - a))
		note("card slate %s over a yard of %s; §3 at %.0f%% predicts %s"
				% [hex(slate), hex(bg), a * 100.0, hex(blend)])
		check("the card's panel is §8's #2b2e33 at ninety per cent",
				chan_dist(slate, blend) <= TOL,
				"%s vs the predicted %s, off by %.1f/255"
				% [hex(slate), hex(blend), chan_dist(slate, blend)])
		var too_bright := 0
		var too_dark := 0
		for y in range(int(pr.position.y), int(pr.end.y), 2):
			for x in range(int(pr.position.x), int(pr.end.x), 2):
				var c := img.get_pixel(x, y)
				var hi: float = maxf(maxf(c.r, c.g), c.b)
				if hi > 1.0 - 0.5 / 255.0:
					too_bright += 1
				if hi < 0.5 / 255.0:
					too_dark += 1
		check("hard rule 4 holds on the card: no pure white, no pure black",
				too_bright == 0 and too_dark == 0,
				"%d white, %d black" % [too_bright, too_dark])

	# --- IT CAN BE DISMISSED, ON ITS OWN KEY, AND IT COMES BACK -------------
	await tap_action("controls")
	await frames(3)
	check("the key the card prints for itself dismisses it", not card.is_open(),
			"")
	check("...and dismissing it is what records that they have seen it",
			not ControlsCard.first_run_pending(), ControlsCard.SEEN_PATH)
	check("...so a second launch does NOT greet them again",
			not card.boot_greeting() and not card.is_open(), "")
	await tap_action("controls")
	await frames(3)
	check("...but the same key brings it back whenever they want it",
			card.is_open(), "")
	check("...as the bare reference this time, with no greeting band",
			not card.is_greeting(), "")
	await shot("card_recalled")
	await tap_action("controls")
	await frames(3)
	check("...and away again", not card.is_open(), "")


static func _first_code(action: String) -> int:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			var k := e as InputEventKey
			return k.physical_keycode if k.physical_keycode != 0 else k.keycode
	return 0


func _card() -> ControlsCard:
	for n in _tree.get_nodes_in_group(ControlsCard.GROUP):
		return n as ControlsCard
	return null


func _tutorial() -> Tutorial:
	for n in _tree.get_nodes_in_group(Tutorial.GROUP):
		return n as Tutorial
	return null


# =====================================================================
#  I. THE DOORS — three of them, and none behind a key nobody mentions
# =====================================================================
func _i_the_doors(h: HelpScreen) -> void:
	# 1. THE ALWAYS-ON CHIP. §8 has no corner left, so the way out rides along
	#    with the panel a player is already reading to see what is in their hand.
	var mgr := manager()
	if check("the tool HUD is in the scene", mgr != null and mgr.hud() != null):
		var doors: Array = mgr.hud().doors()
		var words := PackedStringArray()
		for d in doors:
			words.append("%s %s" % [(d as Array)[0], (d as Array)[1]])
		note("the HUD's doors read: %s" % [words])
		check("the HUD names all three ways in", doors.size() == 3,
				"%d doors" % doors.size())
		var by_key := {}
		for d in doors:
			by_key[String((d as Array)[1])] = String((d as Array)[0])
		var bad := PackedStringArray()
		for pair in [["Manual", "help"], ["Controls", "controls"],
				["Tutorial", "tutorial"]]:
			var want := KeyNames.first_key_for(String((pair as Array)[1]))
			if String(by_key.get(String((pair as Array)[0]), "")) != want:
				bad.append("%s: '%s' vs '%s'" % [(pair as Array)[0],
						by_key.get(String((pair as Array)[0]), ""), want])
		check("...each with the key the input map actually holds",
				bad.is_empty(), "%s" % [bad])
		# It is on the screen in an ordinary frame, not only in the code.
		await frames(3)
		await shot("hud_doors")

	# 2. THE MANUAL'S OWN DOOR TO THE TUTORIAL, clicked as real pixels.
	var tut := _tutorial()
	if not check("the tutorial is in the scene", tut != null):
		return
	if tut.is_running():
		tut.stop()
		await frames(2)
	await tap_action("help")
	await frames(3)
	if not check("the manual opens for the tutorial-row check", h.is_open()):
		return
	var r := h.tutorial_rect()
	if not check("the manual draws a 'Start the tutorial' row", r.size.x > 0.0,
			str(r)):
		return
	await shot("manual_tutorial_row")
	await click_at(r.get_center())
	await frames(5)
	check("clicking it closes the manual and starts the tutorial",
			tut.is_running() and not h.is_open(),
			"tutorial=%s manual=%s" % [tut.is_running(), h.is_open()])
	check("...at the first step", tut.index() == 0, "step %d" % tut.index())
	await shot("tutorial_from_the_manual")

	# 3. ...and the key stops it and starts it again, which is what
	#    "skippable and replayable" means from the player's side.
	await tap_action("tutorial")
	await frames(3)
	check("the tutorial's own key stops it", not tut.is_running(), "")
	await tap_action("tutorial")
	await frames(3)
	check("...and starts it again, from the top",
			tut.is_running() and tut.index() == 0, "step %d" % tut.index())
	await tap_action("tutorial")
	await frames(3)
	check("...and off again, so nothing is left running", not tut.is_running(), "")


# =====================================================================
#  J. NO LABEL ON THIS GAME NAMES A KEY THE LIVE INPUT MAP DOES NOT CARRY
# =====================================================================
## THE CHECK THAT CATCHES A HARDCODED KEY NAME.
##
## Every surface in this game is supposed to print its keys off the live
## InputMap through `KeyNames`, and four separate headers say so. This section
## stops believing them and reads the words instead: it collects every string
## the manual, the controls card, the tutorial, the environment panel and the
## tool HUD actually put on the screen, finds every token in them that LOOKS
## like a key name, and fails if the live input map does not carry it.
##
## It exists because the four panel keys moved. On macOS F1/F2 are screen
## brightness, F3 is Mission Control and F4 is Spotlight, so `help`, `controls`,
## `tutorial` and `environment` were unreachable as shipped — pressing F1 dimmed
## the screen and nothing else. They lead with H / K / T / O now and keep the
## F-key as a second event. A single "F1" typed into a sentence somewhere would
## survive that change silently and send a player to a key that does nothing,
## which is exactly what this refuses to let happen.
const PANEL_ACTIONS := [["help", "the manual"], ["controls", "the controls card"],
		["tutorial", "the tutorial"], ["environment", "the environment panel"]]


static func _is_letter_key(code: int) -> bool:
	return code >= KEY_A and code <= KEY_Z


## Every key name the live input map produces, plus the raw keycodes the tools
## branch on directly (those are not actions, so they are not in the map, but a
## label naming one of them is naming a key the game really reads).
func _live_key_names() -> Dictionary:
	var live := {}
	for a in InputMap.get_actions():
		# GAME actions only. Godot ships `ui_*` bound to half the keyboard, and
		# counting those would let a label name a key this game never reads.
		if String(a).begins_with("ui_"):
			continue
		for part in KeyNames.keys_for(String(a)).split(" / ", false):
			live[String(part)] = true
	for code in [SpawnMenu.KEY_OPEN, GripBeam.KEY_ROTATE, GripBeam.KEY_SNAP,
			GripBeam.KEY_UNFREEZE, GripBeam.KEY_SNAP_PLACE, GripBeam.KEY_ALIGN,
			KEY_ESCAPE, KEY_ENTER, KEY_BACKSPACE]:
		live[KeyNames.code_name(int(code))] = true
	for i in 9:
		live[KeyNames.code_name(ToolBindings.KEY_BASE + i)] = true
	# The mouse is not in the input map either — `Player._unhandled_input` reads
	# motion and `ToolManager._unhandled_input` reads the wheel buttons straight
	# off the event — so its names are named here, in the one place, rather than
	# excused string by string. "Mouse" and "Wheel" are the two rows on the
	# controls card that a rebind cannot move; its own header says so.
	for b in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
		live[KeyNames.mouse_short(int(b))] = true
		live[KeyNames.mouse_name(int(b))] = true
	live["Mouse"] = true
	live["Wheel"] = true
	return live


## Everything the five surfaces say, as one array of strings.
func _all_drawn_strings(h: HelpScreen) -> Array:
	var out: Array = []
	# --- the manual, as it is actually drawn, all four sections -------------
	var was := h.section()
	for id in HelpScreen.SECTIONS:
		h.set_section(String(id))
		for line in h.body_lines():
			out.append(String(line))
	h.set_section(was)
	for r in h.control_rows():
		out.append(String((r as Dictionary)["keys"]))
		out.append(String((r as Dictionary)["text"]))
	for r in h.raw_rows():
		out.append(String((r as Dictionary)["keys"]))
		out.append(String((r as Dictionary)["text"]))
	for r in h.tool_rows():
		out.append(String((r as Dictionary)["text"]))
	# --- the controls card --------------------------------------------------
	var card := _card()
	if card != null:
		for r in card.rows():
			out.append(String((r as Dictionary)["keys"]))
			out.append(String((r as Dictionary)["text"]))
		out.append(card.footer_text())
		for line in card.greeting_lines():
			out.append(String(line))
	# --- the tutorial: every step's title, words and nudge ------------------
	var tut := _tutorial()
	if tut != null:
		for s in (tut.call("_build_steps") as Array):
			var step: Dictionary = s
			out.append(String(step.get("title", "")))
			out.append(String(step.get("nudge", "")))
			var c: Callable = step["text"]
			if c.is_valid():
				out.append(String(c.call(step)))
	# --- the environment panel ----------------------------------------------
	for n in _tree.get_nodes_in_group(EnvPanel.GROUP):
		var ep := n as EnvPanel
		for line in ep.lines():
			out.append(String(line))
		out.append(ep.footer_text())
		out.append(ep.reset_text())
	# --- the tool HUD's door chips ------------------------------------------
	var mgr := manager()
	if mgr != null and mgr.hud() != null:
		for d in mgr.hud().doors():
			out.append("%s %s" % [(d as Array)[0], (d as Array)[1]])
	# --- and the spawn menu's belt legend -----------------------------------
	var m := menu()
	if m != null:
		for r in m.tool_key_rows():
			out.append("%s %s" % [(r as Array)[0], (r as Array)[1]])
	return out


## Every string this game draws in a KEY CHIP — the column of the controls card,
## the manual's control rows, the HUD's door chips, the spawn menu's belt
## legend. Unlike the prose, every token in one of these IS a key name, so the
## whole string can be checked rather than just the F-key-shaped parts of it.
func _all_key_chips() -> Array:
	var out: Array = []
	var card := _card()
	if card != null:
		for r in card.rows():
			out.append([String((r as Dictionary)["keys"]), "the controls card"])
	var h := _manual_screen()
	if h != null:
		for r in h.control_rows():
			out.append([String((r as Dictionary)["keys"]), "the manual"])
	var mgr := manager()
	if mgr != null and mgr.hud() != null:
		for d in mgr.hud().doors():
			out.append([String((d as Array)[0]), "the HUD's doors"])
	var m := menu()
	if m != null:
		for r in m.tool_key_rows():
			out.append([String((r as Array)[0]), "the belt legend"])
	return out


func _manual_screen() -> HelpScreen:
	return help()


func _j_no_label_names_a_dead_key(h: HelpScreen) -> void:
	# --- 1. the four panels lead with a letter, and keep their F-key ---------
	var bad := PackedStringArray()
	for pair in PANEL_ACTIONS:
		var action := String((pair as Array)[0])
		var codes := action_codes(action)
		if codes.size() < 2 or not _is_letter_key(codes[0]) \
				or codes[1] < KEY_F1 or codes[1] > KEY_F12:
			bad.append("%s: %s" % [action, KeyNames.keys_for(action)])
	check("all four panels lead with a letter and keep an F-key behind it",
			bad.is_empty(), "%s" % [bad])
	var assignment := PackedStringArray()
	for pair in PANEL_ACTIONS:
		assignment.append("%s = %s" % [(pair as Array)[1],
				KeyNames.keys_for(String((pair as Array)[0]))])
	note("the panel keys are: %s" % ", ".join(assignment))

	# --- 2. no two of them, and nothing else, share a key -------------------
	var owner_of := {}
	var clash := PackedStringArray()
	for a in InputMap.get_actions():
		if String(a).begins_with("ui_"):
			continue
		for code in action_codes(String(a)):
			if owner_of.has(code):
				clash.append("%s clashes with %s on %s"
						% [a, owner_of[code], KeyNames.code_name(code)])
			owner_of[code] = String(a)
	# ...and against the raw keycodes the tools read straight off the event.
	for entry in [[SpawnMenu.KEY_OPEN, "SpawnMenu.KEY_OPEN"],
			[GripBeam.KEY_ROTATE, "GripBeam.KEY_ROTATE"],
			[GripBeam.KEY_UNFREEZE, "GripBeam.KEY_UNFREEZE"],
			[GripBeam.KEY_SNAP_PLACE, "GripBeam.KEY_SNAP_PLACE"]]:
		var code: int = int((entry as Array)[0])
		if owner_of.has(code):
			clash.append("%s is also the `%s` action"
					% [(entry as Array)[1], owner_of[code]])
	check("no bound key is claimed twice, in the map or in a raw handler",
			clash.is_empty(), "%s" % [clash])

	# --- 3. THE AUDIT: every key-shaped token on screen is a key that fires --
	var live := _live_key_names()
	var strings := _all_drawn_strings(h)
	note("read %d strings off the five surfaces" % strings.size())
	check("the surfaces actually gave up their words", strings.size() > 150,
			"%d strings" % strings.size())
	var re := RegEx.new()
	re.compile("\\bF([1-9]|1[0-2])\\b")
	var dead := PackedStringArray()
	for s in strings:
		var text := String(s)
		for m in re.search_all(text):
			var tok := m.get_string()
			if not live.has(tok):
				dead.append("'%s' in \"%s\"" % [tok, text.substr(0, 70)])
	check("NO on-screen label names a key the live input map does not carry",
			dead.is_empty(), "%s" % [dead])

	# ...and a KEY CHIP is nothing BUT key names, so every token in one of them
	# is checked, not only the F-key-shaped ones. This is what would have caught
	# the spawn menu's belt legend, which printed a typed "F" for `tool_swap`
	# and a typed "[ ]" for the belt keys from the day it was written.
	var chips := _all_key_chips()
	note("%d key chips are drawn across the four surfaces" % chips.size())
	check("the surfaces gave up their key chips", chips.size() >= 25,
			"%d chips" % chips.size())
	var wrong := PackedStringArray()
	for entry in chips:
		var text := String((entry as Array)[0])
		var where := String((entry as Array)[1])
		if text == "":
			continue
		for tok in text.replace(" / ", " ").replace("+", " ").split(" ", false):
			if not live.has(String(tok)):
				wrong.append("'%s' (in '%s', on %s)" % [tok, text, where])
	check("EVERY token in EVERY key chip is a key the game really reads",
			wrong.is_empty(), "%s" % [wrong])
	note("the live map answers to: %s" % ", ".join(PackedStringArray(live.keys())))

	# --- 4. and every one of them really opens on BOTH of its keys ----------
	await _opens_on_both("help", h.is_open)
	var card := _card()
	if card != null:
		await _opens_on_both("controls", card.is_open)
	var tut := _tutorial()
	if tut != null:
		await _opens_on_both("tutorial", tut.is_running)
	for n in _tree.get_nodes_in_group(EnvPanel.GROUP):
		await _opens_on_both("environment", (n as EnvPanel).is_open)
		break


## Press each key bound to `action` in turn and check the panel comes up and
## goes away again on it. Driven through the real input path.
func _opens_on_both(action: String, is_up: Callable) -> void:
	for code in action_codes(action):
		var word := KeyNames.code_name(code)
		if bool(is_up.call()):
			await tap(code as Key)
			await frames(3)
		await tap(code as Key)
		await frames(4)
		check("%s opens on %s" % [action, word], bool(is_up.call()), "")
		await tap(code as Key)
		await frames(4)
		check("...and closes on %s again" % word, not bool(is_up.call()), "")
