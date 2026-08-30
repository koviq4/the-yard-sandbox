extends SpawnMenuScenario

## YARD SANS, MEASURED OFF THE PIXELS THE GAME ACTUALLY DREW.
##
## ART_DIRECTION.md §8's last bullet — "One clean geometric sans for all UI,
## shipped in the project. No default theme font anywhere." — was the one line
## of the bible nothing in this game met. Every glyph, everywhere, was
## `StrokeFont`: a code-drawn UPPERCASE-ONLY monoline with no lowercase and no
## second weight.
##
## This file is what makes the replacement a fact rather than a claim. It does
## four things, and none of them reads a constant out of ui_font.gd:
##
##   A. the face is real, shipped, and generated (not Godot's theme font, not a
##      download);
##   B. it carries the whole character set the LIVE UI can print — every prop
##      name, every family label, every tool name and hint is walked and every
##      character in them is looked up in the font, so a .notdef box cannot
##      reach a player;
##   C. it is MEASURABLY not the old monoline: same string, same baseline, both
##      alphabets, real captured frames, compared;
##   D. it is LEGIBLE at §8's 18/14/12, at 1280x720 AND 1600x900 — cap height
##      to the pixel, stems that reach full colour instead of smearing grey,
##      and counters that survive at the smallest size.
##
## The legibility checks are the point and they are deliberately not "does it
## look nice". A 12 px type size is a claim about a rasteriser: that a stem
## lands on enough of a pixel to reach the text colour, and that the hole in an
## o does not fill in. Both of those are countable.

const COL_TEXT := Color8(232, 234, 237)     ## §3 UI text #e8eaed
const COL_SLATE := Color8(43, 46, 51)       ## §3 HUD/UI panel #2b2e33
const COL_ACCENT := Color8(61, 184, 242)    ## §3 UI accent

## §8's three sizes, as the CAP HEIGHTS the UI is laid out in, and the px type
## size each must convert to.
##
## THE LADDER MOVED, AND THIS IS STILL AN EXACT CHECK. The whole UI is scaled by
## `UiScale.F` now — the player who paid for the scaling wave could not read the
## HUD while playing — so §8's 18 / 14 / 12 are the BASE of the ladder and the
## shipped sizes are those times the one factor. The cap heights below are read
## off `UiScale`, but the px size each must rasterise at is computed HERE, from
## §8's base and the face's own cap ratio, so a change to `UiFont.font_size_for`
## or to `CAP_RATIO` still fails this rather than moving both sides together.
static func _want_px(base_cap: float) -> int:
	return int(round(base_cap * UiScale.F / 0.720))

static var SIZES := [
	[UiScale.TITLE, _want_px(UiScale.BASE_TITLE)],
	[UiScale.BODY, _want_px(UiScale.BASE_BODY)],
	[UiScale.SMALL, _want_px(UiScale.BASE_SMALL)],
]

## Ink is any pixel this far off the slate (0-255, max channel).
const INK := 26.0

var _sheet: Control
var _layer: CanvasLayer


# =====================================================================
#  the test sheet — a real Control on a real CanvasLayer, drawn by the real
#  draw path and photographed out of the real frame buffer.
# =====================================================================
class Sheet extends Control:
	var owner_scn: RefCounted

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, get_viewport_rect().size),
				owner_scn.get("COL_SLATE_C"), true)
		for r in owner_scn.get("rows_out"):
			var d: Dictionary = r
			if bool(d["stroke"]):
				StrokeFont.draw_text(self, String(d["text"]), d["pos"],
						float(d["cap"]), d["col"])
			else:
				UiFont.draw_text(self, String(d["text"]), d["pos"],
						float(d["cap"]), d["col"], int(d["weight"]))


var COL_SLATE_C := Color8(43, 46, 51)
var rows_out: Array = []


func run() -> void:
	await frames(3)
	_build_sheet()

	await _a_the_face_is_shipped_and_generated()
	await _b_the_character_set_covers_the_live_ui()
	await _c_not_the_old_monoline()
	await _d_legible_at_all_three_sizes(1280, 720)
	await _d_legible_at_all_three_sizes(1600, 900)
	await _e_spacing()
	await _f_the_migrated_ui_still_draws()
	await _g_the_five_surfaces(1280, 720)
	await _g_the_five_surfaces(1600, 900)

	_layer.queue_free()
	await frames(2)


# =====================================================================
#  A. the face
# =====================================================================
func _a_the_face_is_shipped_and_generated() -> void:
	var reg := UiFont.face(UiFont.REGULAR)
	var bold := UiFont.face(UiFont.BOLD)
	check("the UI has a real Font resource, not a drawing routine",
			reg is FontFile, str(reg))
	check("...shipped inside the project, under assets/fonts",
			reg.resource_path.begins_with("res://assets/fonts/"), reg.resource_path)
	check("...and it is the file the generator writes",
			reg.resource_path == "res://assets/fonts/yard_sans_regular.ttf",
			reg.resource_path)
	check("there is a second WEIGHT, a different file",
			bold is FontFile and bold.resource_path != reg.resource_path,
			bold.resource_path)
	check("both weights are one family", reg.get_font_name() == "Yard Sans"
			and bold.get_font_name() == "Yard Sans",
			"%s / %s" % [reg.get_font_name(), bold.get_font_name()])
	note("subfamilies: %s / %s" % [reg.get_font_style_name(),
			bold.get_font_style_name()])

	# §8: "No default theme font anywhere." Nothing in this game draws with a
	# Control's theme today, so the setting below is the belt to that braces:
	# anything ADDED later comes up in Yard Sans because there is nothing else
	# in the project for it to find.
	var themed := String(ProjectSettings.get_setting("gui/theme/custom_font", ""))
	check("project.godot points the GUI theme at the same face, so a Label "
			+ "added later cannot regress §8",
			themed == reg.resource_path, "'%s'" % themed)

	# The system font fallback is OFF in the .import, so a character this face
	# does not have shows as a notdef box instead of silently borrowing a glyph
	# from macOS - which would be a default font, on screen, in the game.
	var sysfb: Variant = reg.get("allow_system_fallback")
	if sysfb == null:
		note("FontFile has no allow_system_fallback property in this build")
	else:
		check("the system font fallback is off (a missing glyph must SHOW)",
				not bool(sysfb), str(sysfb))
	check("the face carries no fallback fonts either",
			reg.get_fallbacks().is_empty(), str(reg.get_fallbacks().size()))

	# Generated, not downloaded: hard pipeline rule 1. The builder and its
	# design file are in the repo and the font names itself after them.
	check("the generator is in the repo",
			FileAccess.file_exists("res://tools/fonts/build_font.py")
			and FileAccess.file_exists("res://tools/fonts/yard_sans.py")
			and FileAccess.file_exists("res://tools/fonts/ttf.py"), "")


# =====================================================================
#  B. the character set — driven off what the game can actually print
# =====================================================================
func _b_the_character_set_covers_the_live_ui() -> void:
	var reg := UiFont.face(UiFont.REGULAR)
	var missing := ""
	for c in "abcdefghijklmnopqrstuvwxyz":
		if not reg.has_char(c.unicode_at(0)):
			missing += c
	check("the font has a full LOWERCASE alphabet (the old one had none)",
			missing == "", "missing '%s'" % missing)
	missing = ""
	for c in "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789":
		if not reg.has_char(c.unicode_at(0)):
			missing += c
	check("...uppercase and digits", missing == "", "missing '%s'" % missing)
	missing = ""
	for c in " !\"#$%&'()*+,-./:;<=>?@[\\]^_`{|}~":
		if not reg.has_char(c.unicode_at(0)):
			missing += c
	check("...and every printable ASCII mark", missing == "",
			"missing '%s'" % missing)
	missing = ""
	for c in ["°", "–", "—", "•", "→"]:
		if not reg.has_char(String(c).unicode_at(0)):
			missing += c
	check("...plus the marks the walkthrough needs: degree, dashes, bullet, arrow",
			missing == "", "missing '%s'" % missing)

	# THE REAL TEST: everything the live game can put on the screen.
	var corpus := PackedStringArray()
	for id in Props.list_props():
		corpus.append(SandboxProp.pretty(id))
	for f in Props.families():
		corpus.append(String(f))
	var mgr := manager()
	if mgr != null:
		for t in mgr.tools():
			corpus.append(t.tool_name())
			corpus.append(t.tool_hint())
			for s in t.settings():
				corpus.append(String((s as Dictionary).get("label", "")))
				corpus.append(String((s as Dictionary).get("unit", "")))
	for k in SpawnMenu.FAMILY_LABEL.keys():
		corpus.append(String(SpawnMenu.FAMILY_LABEL[k]))
	for k in SpawnMenu.TAB_LABEL.keys():
		corpus.append(String(SpawnMenu.TAB_LABEL[k]))
	for k in SpawnCatalog.PROMISE.keys():
		corpus.append(String(SpawnCatalog.PROMISE[k]))
	for k in BindHud.LABEL.keys():
		for n in (BindHud.LABEL[k] as Array):
			corpus.append(String(n))

	var bad := {}
	var chars := 0
	for s in corpus:
		for i in s.length():
			chars += 1
			if not reg.has_char(s.unicode_at(i)):
				bad[s[i]] = true
	check("every character the LIVE game can print has a glyph — no notdef "
			+ "box can reach a player", bad.is_empty(),
			"%d strings / %d chars, missing %s" % [corpus.size(), chars, bad.keys()])
	note("corpus: %d live strings, %d characters" % [corpus.size(), chars])


# =====================================================================
#  C. measurably not the old monoline
# =====================================================================
func _c_not_the_old_monoline() -> void:
	# 1. Metrics. StrokeFont upcases everything it is handed, so it cannot tell
	#    'a' from 'A'; Yard Sans has two different letters.
	check("the old alphabet could not tell 'a' from 'A' (no lowercase existed)",
			is_equal_approx(StrokeFont.measure("a", 20.0),
					StrokeFont.measure("A", 20.0)),
			"%.2f vs %.2f" % [StrokeFont.measure("a", 20.0),
					StrokeFont.measure("A", 20.0)])
	check("...the new face sets them at different widths",
			absf(UiFont.measure("a", 20.0) - UiFont.measure("A", 20.0)) > 0.5,
			"%.2f vs %.2f" % [UiFont.measure("a", 20.0), UiFont.measure("A", 20.0)])

	# 2. Pixels. The same five descending letters, on the same baseline, at the
	#    same cap height, through both alphabets.
	const CAP := 26.0
	var base := Vector2(120.0, 200.0)
	var box := Rect2(110.0, 200.0 - CAP * 1.5, 340.0, CAP * 2.2)

	rows_out = [{"text": "gjpqy", "pos": base, "cap": CAP, "col": COL_TEXT,
			"weight": UiFont.REGULAR, "stroke": true}]
	_sheet.queue_redraw()
	var old_img := await frame()
	var old_ink := _ink(old_img, box)
	var old_below := _ink(old_img, Rect2(box.position.x, base.y + 2.0,
			box.size.x, 40.0))

	rows_out[0]["stroke"] = false
	_sheet.queue_redraw()
	var new_img := await frame()
	var new_ink := _ink(new_img, box)
	var new_below := _ink(new_img, Rect2(box.position.x, base.y + 2.0,
			box.size.x, 40.0))

	note("'gjpqy' at cap %.0f: old ink %d px (%d below the baseline), new ink %d px (%d below)"
			% [CAP, old_ink["n"], old_below["n"], new_ink["n"], new_below["n"]])
	check("the old alphabet had NO descenders — 'gjpqy' printed as caps",
			float(old_below["n"]) <= float(new_below["n"]) / 6.0,
			"%d px" % old_below["n"])
	check("the new one does: real descender ink below the baseline",
			new_below["n"] >= 60, "%d px" % new_below["n"])
	check("...reaching at least 0.20 cap below it",
			new_below["max_y"] - base.y >= CAP * 0.20,
			"%.1f px below a %.0f px cap" % [new_below["max_y"] - base.y, CAP])

	# 3. The same glyphs are not the same shape. Fraction of the union ink the
	#    two renderings disagree on.
	var diff := 0
	var union := 0
	for y in range(int(box.position.y), int(box.end.y)):
		for x in range(int(box.position.x), int(box.end.x)):
			var a := _is_ink(old_img.get_pixel(x, y))
			var b := _is_ink(new_img.get_pixel(x, y))
			if a or b:
				union += 1
			if a != b:
				diff += 1
	var frac := float(diff) / maxf(1.0, float(union))
	check("the letterforms are not the old ones: >55% of the ink disagrees",
			frac > 0.55, "%.1f%% of %d union px" % [frac * 100.0, union])

	# 4. ONE weight was all the old alphabet had. This face has two, and the
	#    difference is a real pen, not a smear.
	rows_out = [{"text": "Hamburgefonstiv", "pos": base, "cap": CAP,
			"col": COL_TEXT, "weight": UiFont.REGULAR, "stroke": false}]
	_sheet.queue_redraw()
	var reg_img := await frame()
	var reg_ink := _ink(reg_img, box)
	rows_out[0]["weight"] = UiFont.BOLD
	_sheet.queue_redraw()
	var bold_img := await frame()
	var bold_ink := _ink(bold_img, box)
	var ratio := float(bold_ink["n"]) / maxf(1.0, float(reg_ink["n"]))
	note("weight: regular %d ink px, bold %d, ratio %.2f"
			% [reg_ink["n"], bold_ink["n"], ratio])
	check("the bold is a genuinely heavier pen at the same size and colour",
			ratio >= 1.30, "%.2fx the regular's ink" % ratio)
	check("...and it is still the same face, not a bigger one",
			absf(float(bold_ink["max_y"]) - float(reg_ink["max_y"])) <= 2.0
			and absf(float(bold_ink["min_y"]) - float(reg_ink["min_y"])) <= 2.0,
			"cap band %.0f..%.0f vs %.0f..%.0f" % [reg_ink["min_y"],
					reg_ink["max_y"], bold_ink["min_y"], bold_ink["max_y"]])


# =====================================================================
#  D. legibility at §8's three sizes, at both resolutions
# =====================================================================
func _d_legible_at_all_three_sizes(w: int, h: int) -> void:
	DisplayServer.window_set_size(Vector2i(w, h))
	await frames(6)
	var tag := "%dx%d" % [w, h]

	for entry in SIZES:
		var cap: float = entry[0]
		var want_px: int = entry[1]
		check("[%s] cap %.1f rasterises at %d px (§8's ladder x %.2f)" % [tag, cap, want_px, UiScale.F],
				UiFont.font_size_for(cap) == want_px,
				"got %d" % UiFont.font_size_for(cap))

		# --- cap height, x-height, and descender, measured off the frame -----
		var base := Vector2(140.0, 220.0)
		# Tight windows: get_pixel() in GDScript is what this file costs, and a
		# 640x140 sweep six times over two resolutions is a minute of nothing.
		var box := Rect2(130.0, 220.0 - cap * 1.8, 300.0, cap * 3.0)
		rows_out = [{"text": "Hxop", "pos": base, "cap": cap, "col": COL_TEXT,
				"weight": UiFont.REGULAR, "stroke": false}]
		_sheet.queue_redraw()
		var img := await frame()
		var ink := _ink(img, box)
		if not check("[%s] cap %.1f puts ink on the screen at all" % [tag, cap],
				ink["n"] > 0, ""):
			continue
		var drawn_cap: float = base.y - ink["min_y"]
		check_near("[%s] cap %.1f: the H is that tall on the screen" % [tag, cap],
				drawn_cap, cap, 1.5)

		# The x-height carries small-size legibility. A geometric sans drawn to
		# the classical proportion (~0.62 of cap) is unreadable at 12 px; this
		# face is 0.73 and the frame has to show it.
		var xbox := Rect2(box.position.x, box.position.y, 200.0, box.size.y)
		rows_out = [{"text": "xxx", "pos": base, "cap": cap, "col": COL_TEXT,
				"weight": UiFont.REGULAR, "stroke": false}]
		_sheet.queue_redraw()
		img = await frame()
		var xink := _ink(img, xbox)
		var xh: float = base.y - xink["min_y"]
		check("[%s] cap %.1f: the x-height is at least 0.66 of the cap (%.2f)"
				% [tag, cap, xh / maxf(cap, 0.01)], xh >= cap * 0.66,
				"%.1f px of %.1f" % [xh, cap])

		# --- CONTRAST: a stem must LAND, not smear ---------------------------
		# The whole risk of a 12 px monolinear face is a stem that straddles two
		# pixels and reaches neither the text colour nor the slate. At least one
		# pixel per letter has to get within 8% of #e8eaed.
		rows_out = [{"text": "IIIIIIII", "pos": base, "cap": cap,
				"col": COL_TEXT, "weight": UiFont.REGULAR, "stroke": false}]
		_sheet.queue_redraw()
		img = await frame()
		var solid := _count_near(img, Rect2(box.position, Vector2(220.0, box.size.y)),
				COL_TEXT, 20.0)
		note("[%s] cap %.1f: %d pixels within 20/255 of #e8eaed in 'IIIIIIII'"
				% [tag, cap, solid])
		check("[%s] cap %.1f: stems reach the text colour instead of "
				% [tag, cap] + "smearing grey", solid >= 8, "%d px" % solid)

		# --- COUNTERS survive ------------------------------------------------
		rows_out = [{"text": "oooo", "pos": base, "cap": cap, "col": COL_TEXT,
				"weight": UiFont.REGULAR, "stroke": false}]
		_sheet.queue_redraw()
		img = await frame()
		var obox := _ink(img, box)
		var tight := Rect2(float(obox["min_x"]) - 2.0, float(obox["min_y"]) - 2.0,
				float(obox["max_x"]) - float(obox["min_x"]) + 5.0,
				float(obox["max_y"]) - float(obox["min_y"]) + 5.0)
		var holes := _enclosed(img, tight)
		note("[%s] cap %.1f: 'oooo' encloses %d background pixels"
				% [tag, cap, holes])
		check("[%s] cap %.1f: the counters do not fill in" % [tag, cap],
				holes >= 4, "%d enclosed px across four o's" % holes)

		# --- and the same in the BOLD, which is the size-independent rank ----
		rows_out[0]["weight"] = UiFont.BOLD
		_sheet.queue_redraw()
		img = await frame()
		var bholes := _enclosed(img, tight)
		check("[%s] cap %.1f: the BOLD's counters survive too" % [tag, cap],
				bholes >= 2, "%d enclosed px" % bholes)

	# --- §3's palette, on the pixels a paragraph actually put down -----------
	var base2 := Vector2(140.0, 260.0)
	var pbox := Rect2(130.0, 240.0, 620.0, 26.0)
	rows_out = [{"text": "Shift+E rounds it to the nearest 45 degrees.",
			"pos": base2, "cap": 10.1, "col": COL_TEXT,
			"weight": UiFont.REGULAR, "stroke": false}]
	_sheet.queue_redraw()
	var pimg := await frame()
	var best := Color(0, 0, 0)
	var too_bright := 0
	var too_dark := 0
	for y in range(int(pbox.position.y), int(pbox.end.y)):
		for x in range(int(pbox.position.x), int(pbox.end.x)):
			var c := pimg.get_pixel(x, y)
			if c.r + c.g + c.b > best.r + best.g + best.b:
				best = c
			var hi: float = maxf(maxf(c.r, c.g), c.b)
			if hi > 1.0 - 0.5 / 255.0:
				too_bright += 1
			if hi < 0.5 / 255.0:
				too_dark += 1
	note("[%s] brightest pixel in a line of body text: %s" % [tag, hex(best)])
	check("[%s] body text renders as §3's #e8eaed" % tag,
			chan_dist(best, COL_TEXT) <= 7.0,
			"%s, off by %.1f/255" % [hex(best), chan_dist(best, COL_TEXT)])
	check("[%s] hard rule 4: no pure white and no pure black in the type" % tag,
			too_bright == 0 and too_dark == 0,
			"%d white, %d black" % [too_bright, too_dark])

	await shot("sheet_%s" % tag)


# =====================================================================
#  E. spacing — the thing a paragraph lives or dies on
# =====================================================================
func _e_spacing() -> void:
	# Tabular figures: a live readout must not reflow when 9 kg becomes 11 kg.
	var w0 := UiFont.measure("0", 10.1)
	var same := true
	for d in "123456789":
		if not is_equal_approx(UiFont.measure(d, 10.1), w0):
			same = false
	check("the figures are TABULAR — every digit is the same width",
			same, "0 is %.2f px" % w0)

	# Kerning: the pairs a monolinear geometric sans cannot space its way out of.
	var pairs := [["A", "V"], ["T", "o"], ["V", "a"], ["W", "e"], ["P", "."]]
	var kerned := 0
	for p in pairs:
		var joined := UiFont.measure(String(p[0]) + String(p[1]), 20.0)
		var apart := UiFont.measure(String(p[0]), 20.0) + UiFont.measure(String(p[1]), 20.0)
		if joined < apart - 0.05:
			kerned += 1
	check("the kern table is being applied (%d of %d test pairs tighten)"
			% [kerned, pairs.size()], kerned >= 4, "%d/%d" % [kerned, pairs.size()])

	# Set width. A face that is too wide or too narrow does not read as a
	# paragraph, whatever its letterforms look like. Measured against the cap
	# height so it is a proportion and not a pixel count.
	const SENT := "Right-click while holding to freeze it, even mid-fall."
	var per_char := UiFont.measure(SENT, 10.1) / float(SENT.length()) / 10.1
	note("average advance per character = %.3f of the cap height" % per_char)
	check("the face sets at a readable width (0.40-0.62 cap per character)",
			per_char > 0.40 and per_char < 0.62, "%.3f" % per_char)

	# The bold must not just be the regular at a bigger tracking.
	var rw := UiFont.measure(SENT, 10.1, UiFont.REGULAR)
	var bw := UiFont.measure(SENT, 10.1, UiFont.BOLD)
	note("the same sentence sets %.1f px regular, %.1f px bold (%.2fx)"
			% [rw, bw, bw / rw])
	check("the bold sets wider than the regular, as a real bold does",
			bw > rw * 1.02 and bw < rw * 1.25, "%.2fx" % (bw / rw))

	check("UiFont.line_step keeps a descender clear of the cap below it",
			UiFont.line_step(10.1) >= 10.1 * 1.30,
			"%.1f px for a %.1f cap" % [UiFont.line_step(10.1), 10.1])


# =====================================================================
#  F. the migrated UI
# =====================================================================
func _f_the_migrated_ui_still_draws() -> void:
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await frames(6)
	rows_out = []
	_sheet.visible = false
	await frames(2)
	var m := menu()
	if not check("the spawn menu is in the scene", m != null):
		return
	await tap_q()
	var waited := 0.0
	while m.thumbs().pending() > 0 and waited < 12.0:
		await wait(0.25)
		waited += 0.25
	await frames(3)
	check("the menu still lists the whole library after the font swap",
			m.listed_ids().size() == Props.list_props().size(),
			"%d of %d" % [m.listed_ids().size(), Props.list_props().size()])

	var img := await frame()
	var panel := m.panel_rect()
	# The title is the one piece of 18 px type in the menu and the only place
	# the second weight is load-bearing; it must still be §3's #e8eaed.
	var title := Rect2(panel.position.x + 18.0, panel.position.y + 10.0, 70.0, 30.0)
	var best := Color(0, 0, 0)
	for y in range(int(title.position.y), int(title.end.y)):
		for x in range(int(title.position.x), int(title.end.x)):
			var c := img.get_pixel(x, y)
			if c.r + c.g + c.b > best.r + best.g + best.b:
				best = c
	check("the migrated spawn-menu title still renders §3's #e8eaed",
			chan_dist(best, COL_TEXT) <= 7.0,
			"%s off by %.1f" % [hex(best), chan_dist(best, COL_TEXT)])
	await shot("spawn_menu")

	# ...and the tool column, which is where the lowercase actually shows up.
	await tap_q()
	await frames(3)


# =====================================================================
#  plumbing
# =====================================================================
func _build_sheet() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "UiFontSheet"
	_layer.layer = 120
	_tree.root.add_child(_layer)
	_sheet = Sheet.new()
	(_sheet as Sheet).owner_scn = self
	_sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_sheet)


func _is_ink(c: Color) -> bool:
	return chan_dist(c, COL_SLATE) > INK


## Ink statistics inside `box`: count and vertical extent.
func _ink(img: Image, box: Rect2) -> Dictionary:
	var n := 0
	var min_y := 1e9
	var max_y := -1e9
	var min_x := 1e9
	var max_x := -1e9
	for y in range(maxi(0, int(box.position.y)), mini(img.get_height(), int(box.end.y))):
		for x in range(maxi(0, int(box.position.x)), mini(img.get_width(), int(box.end.x))):
			if _is_ink(img.get_pixel(x, y)):
				n += 1
				min_y = minf(min_y, float(y))
				max_y = maxf(max_y, float(y))
				min_x = minf(min_x, float(x))
				max_x = maxf(max_x, float(x))
	return {"n": n, "min_y": min_y, "max_y": max_y, "min_x": min_x, "max_x": max_x}


func _count_near(img: Image, box: Rect2, want: Color, tol: float) -> int:
	var n := 0
	for y in range(maxi(0, int(box.position.y)), mini(img.get_height(), int(box.end.y))):
		for x in range(maxi(0, int(box.position.x)), mini(img.get_width(), int(box.end.x))):
			if chan_dist(img.get_pixel(x, y), want) <= tol:
				n += 1
	return n


## Background pixels with ink on all four sides inside `box` — i.e. counters.
## A crude flood-free test, and the right one: it is exactly what "the hole in
## the o did not fill in" means on a screen.
func _enclosed(img: Image, box: Rect2) -> int:
	var x0 := maxi(1, int(box.position.x))
	var y0 := maxi(1, int(box.position.y))
	var x1 := mini(img.get_width() - 1, int(box.end.x))
	var y1 := mini(img.get_height() - 1, int(box.end.y))
	var n := 0
	for y in range(y0, y1):
		for x in range(x0, x1):
			if _is_ink(img.get_pixel(x, y)):
				continue
			var left := false
			var right := false
			var up := false
			var down := false
			for d in range(1, 9):
				if x - d >= x0 and _is_ink(img.get_pixel(x - d, y)):
					left = true
				if x + d < x1 and _is_ink(img.get_pixel(x + d, y)):
					right = true
				if y - d >= y0 and _is_ink(img.get_pixel(x, y - d)):
					up = true
				if y + d < y1 and _is_ink(img.get_pixel(x, y + d)):
					down = true
			if left and right and up and down:
				n += 1
	return n


# =====================================================================
#  G. THE FIVE SURFACES, PHOTOGRAPHED AT BOTH RESOLUTIONS
# =====================================================================
## THE SIZE OF THE UI IS A MEASUREMENT, NOT AN OPINION.
##
## The player who paid for this wave said the panels are too small to read
## while playing. "Bigger" is easy to claim and easy to get wrong: an earlier
## wave bumped type sizes on their own and found rows overflowing a card, a
## footer overlapping a Reset button, and the tool column running 60 px off the
## bottom of a 720 px screen. So this section does two things at BOTH
## resolutions and does them on real frames:
##
##   * it PHOTOGRAPHS all five surfaces — the controls card, the manual, the
##     tutorial banner, the spawn menu and the in-play HUD — so a person can
##     look at them;
##   * it MEASURES that every one of them is still inside the screen, that the
##     spawn menu's whole 31-tool belt is still inside its own panel with the
##     settings below it, and that the card still clears the tool panel it is
##     drawn beside.
##
## The numbers it notes — cap height in px, and what fraction of the screen's
## height a panel takes — are the before/after record for the scaling.
const SURFACE_MARGIN := 2.0     ## px a panel may come to the screen edge

func _card() -> ControlsCard:
	for n in _tree.get_nodes_in_group(ControlsCard.GROUP):
		return n as ControlsCard
	return null

func _tut() -> Tutorial:
	for n in _tree.get_nodes_in_group(Tutorial.GROUP):
		return n as Tutorial
	return null

func _manual() -> HelpScreen:
	for n in _tree.get_nodes_in_group(HelpScreen.GROUP):
		return n as HelpScreen
	return null

func _env() -> EnvPanel:
	for n in _tree.get_nodes_in_group(EnvPanel.GROUP):
		return n as EnvPanel
	return null


## Is `r` wholly on a `vp` screen? Returns "" when it is, or what is wrong.
func _off_screen(r: Rect2, vp: Vector2) -> String:
	var bad := PackedStringArray()
	if r.position.x < -SURFACE_MARGIN:
		bad.append("%.0f px off the left" % -r.position.x)
	if r.position.y < -SURFACE_MARGIN:
		bad.append("%.0f px off the top" % -r.position.y)
	if r.end.x > vp.x + SURFACE_MARGIN:
		bad.append("%.0f px off the right" % (r.end.x - vp.x))
	if r.end.y > vp.y + SURFACE_MARGIN:
		bad.append("%.0f px off the bottom" % (r.end.y - vp.y))
	return ", ".join(bad)


func _fits(label: String, r: Rect2, vp: Vector2) -> void:
	var why := _off_screen(r, vp)
	check("%s is wholly on the screen" % label, why == "" and r.size.x > 0.0,
			why if why != "" else str(r))
	note("%s: %.0f x %.0f px = %.0f%% of the screen height"
			% [label, r.size.x, r.size.y, 100.0 * r.size.y / vp.y])


func _g_the_five_surfaces(w: int, h: int) -> void:
	var tag := "%dx%d" % [w, h]
	note("--- G. the five surfaces at %s ---" % tag)
	DisplayServer.window_set_size(Vector2i(w, h))
	await frames(8)
	rows_out = []
	if _sheet != null:
		_sheet.visible = false
	var vp := Vector2(float(w), float(h))

	# --- 1. THE IN-PLAY HUD. The frame the complaint is actually about: no
	#        panel up, a tool in your hands, the hint line, the door chips.
	var mgr := manager()
	var card := _card()
	if card != null and card.is_open():
		card.close()
	await frames(4)
	if mgr != null and mgr.hud() != null:
		var hud := mgr.hud()
		note("%s HUD: tool '%s' at cap %.1f px (%.1f%% of screen height), hint '%s' at cap %.1f px"
				% [tag, hud.shown_name(), ToolHud.NAME_SIZE,
						100.0 * ToolHud.NAME_SIZE / vp.y, hud.shown_hint(),
						ToolHud.LINE_SIZE])
		check("%s: the HUD is naming a tool" % tag, hud.shown_name() != "",
				hud.shown_name())
	await shot("surface_%s_hud" % tag)

	# --- 2. THE CONTROLS CARD, the reference you read WHILE playing ---------
	if card != null:
		card.open(false)
		await frames(5)
		_fits("%s the controls card" % tag, card.panel_rect(), vp)
		# It must clear the bottom-right tool panel it sits above.
		check("%s: the card clears the bottom-right tool panel" % tag,
				card.panel_rect().end.y
						<= vp.y - ControlsCard.MARGIN - ControlsCard.TOOL_PANEL_CLEAR
						+ SURFACE_MARGIN,
				"card ends at %.0f, screen %.0f" % [card.panel_rect().end.y, vp.y])
		# ...and every sentence on it must fit the column it is drawn in.
		var over := PackedStringArray()
		for r in card.rows():
			for line in card.row_lines(r as Dictionary):
				if UiFont.measure(String(line), ControlsCard.SIZE_SMALL) \
						> card.text_width() + 1.0:
					over.append(String(line))
		check("%s: no row on the card overflows its text column" % tag,
				over.is_empty(), "%s" % [over])
		await shot("surface_%s_card" % tag)
		card.close()
		await frames(3)

	# --- 3. THE MANUAL ------------------------------------------------------
	var man := _manual()
	if man != null:
		man.open("controls")
		await frames(5)
		_fits("%s the manual" % tag, man.panel_rect(), vp)
		await shot("surface_%s_manual" % tag)
		man.close()
		await frames(3)

	# --- 4. THE TUTORIAL BANNER --------------------------------------------
	var tut := _tut()
	if tut != null:
		tut.start()
		await frames(6)
		_fits("%s the tutorial banner" % tag, tut.panel_rect(), vp)
		await shot("surface_%s_tutorial" % tag)
		tut.stop()
		await frames(3)

	# --- 5. THE ENVIRONMENT PANEL ------------------------------------------
	var ep := _env()
	if ep != null:
		ep.open()
		await frames(5)
		_fits("%s the environment panel" % tag, ep.panel_rect(), vp)
		# The footer's Reset button and its sentence share one strip; an earlier
		# wave had them on top of each other.
		var rr := ep.reset_rect()
		var fr := ep.footer_rect()
		check("%s: the Reset button does not overlap the footer line" % tag,
				not rr.intersects(fr) or rr.size.x <= 0.0,
				"reset %s footer %s" % [rr, fr])
		await shot("surface_%s_environment" % tag)
		ep.close()
		await frames(4)

	# --- 6. THE SPAWN MENU, and the whole belt inside its own column -------
	var m := menu()
	if m != null:
		await tap_q()
		var waited := 0.0
		while m.thumbs().pending() > 0 and waited < 12.0:
			await wait(0.25)
			waited += 0.25
		await frames(4)
		var pr := m.panel_rect()
		_fits("%s the spawn menu" % tag, pr, vp)
		var n: int = manager().tools().size() if manager() != null else 0
		var geo := m.tool_geometry()
		note("%s: the belt is %d tools; column %.0f px wide x %.0f high -> %d cols x %d rows at %.1f px (min col %.1f, col %.1f), worst tool has %d settings, budget %.0f"
				% [tag, n, float(geo["col_x_w"]), float(geo["col_h"]),
						int(geo["cols"]), int(geo["rows"]), float(geo["row_h"]),
						float(geo["min_col_w"]), float(geo["col_w"]),
						int(geo["worst_set"]), float(geo["budget"])])
		check("%s: no tool column is narrower than its longest name" % tag,
				float(geo["col_w"]) >= float(geo["min_col_w"]) - 0.5,
				"col %.1f vs %.1f needed" % [float(geo["col_w"]),
						float(geo["min_col_w"])])
		note("%s: the type ladder is %.2f / %.2f / %.2f caps = %d / %d / %d px"
				% [tag, UiScale.TITLE, UiScale.BODY, UiScale.SMALL,
						UiFont.font_size_for(UiScale.TITLE),
						UiFont.font_size_for(UiScale.BODY),
						UiFont.font_size_for(UiScale.SMALL)])
		var spill := PackedStringArray()
		var lowest := 0.0
		for i in n:
			var r := m.tool_rect(i)
			if r.size.x <= 0.0:
				spill.append("tool %d is not drawn at all" % i)
				continue
			lowest = maxf(lowest, r.end.y)
			if r.end.y > pr.end.y - 1.0 or r.position.y < pr.position.y - 1.0 \
					or r.end.x > pr.end.x + 1.0:
				spill.append("tool %d at %s" % [i, r])
		check("%s: ALL %d tools are drawn, inside the panel" % [tag, n],
				spill.is_empty(), "%s" % [spill])
		# ...AND THE BELT FILLS THE COLUMN IT WAS GIVEN. The tool column widens
		# itself when the belt needs a third readable column, and `_draw_tools`
		# was laying the fold out against the CONSTANT it starts from — so the
		# columns were 110 px wide inside a 472 px column with a hundred pixels
		# of it blank, and every check about fitting still passed. This is the
		# one that would not have.
		var right := 0.0
		for i in n:
			right = maxf(right, m.tool_rect(i).end.x)
		check("%s: the belt fills the column it was given, not the one it started from"
				% tag, right >= pr.end.x - SpawnMenu.PAD * 3.0,
				"rightmost tool ends at %.0f, the panel at %.0f" % [right, pr.end.x])
		note("%s: the tool column's last row ends %.0f px above the panel foot"
				% [tag, pr.end.y - lowest])
		# The settings block lives UNDER the list; if the list has eaten it the
		# active tool's sliders are off the bottom of the panel.
		var live: SandboxTool = manager().active() if manager() != null else null
		if live != null and not live.settings().is_empty():
			var key := String((live.settings()[0] as Dictionary)["key"])
			var track := m.setting_track(key)
			check("%s: the active tool's first setting is still on the panel" % tag,
					track.size.x > 0.0 and track.end.y <= pr.end.y + 1.0,
					"'%s' track %s vs panel foot %.0f" % [key, track, pr.end.y])
		await shot("surface_%s_spawn_menu" % tag)
		await tap_q()
		await frames(4)
