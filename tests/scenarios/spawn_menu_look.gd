extends SpawnMenuScenario

## §8 AND §3, MEASURED OFF THE PIXELS THE GAME ACTUALLY DREW.
##
## Every colour in ART_DIRECTION.md is a promise about what a player SEES, so
## none of these checks read a constant out of spawn_menu.gd — they capture a
## real frame of the real menu and sample it. Which is not free: the panel is
## specified at 90% opacity over a live world, so what lands on the screen is
## 0.9 of `#2b2e33` plus 0.1 of whatever was behind it. The menu draws its own
## scrim first (see `_draw_chrome`) precisely so that tenth is a known dark
## value rather than the sky, and the tolerance below is the residual: about
## 2/255, allowed 7.

const PANEL := Color8(43, 46, 51)       ## §8 #2b2e33
const TEXT := Color8(232, 234, 237)     ## §3 #e8eaed
const ACCENT := Color8(61, 184, 242)    ## §3 #3db8f2
const GHOST := Color8(74, 144, 217)     ## §3 #4a90d9
const CEILING := Color8(242, 243, 240)  ## hard rule 4: brightest legal value
const FLOOR := Color8(31, 33, 38)       ## hard rule 4: darkest legal value

const TOL := 7.0


func run() -> void:
	await frames(4)
	var m := menu()
	var p := player()
	if not check("the spawn menu is in the scene", m != null):
		return
	p.set_look(p.yaw, deg_to_rad(-22.0))
	await tap_q()
	# Let every thumbnail land before the frame that gets measured and kept.
	var waited := 0.0
	while m.thumbs().pending() > 0 and waited < 10.0:
		await wait(0.25)
		waited += 0.25
	await frames(3)

	var panel := m.panel_rect()
	var img := await frame()
	note("frame is %dx%d, panel is %s" % [img.get_width(), img.get_height(), panel])

	# ----------------------------------------------- 1. the panel colour -----
	# Two patches, far apart, both on bare panel: the dead slate in the tab
	# column and the footer band between its two lines of text.
	var a := patch(img, Vector2i(int(panel.position.x + 96.0), int(panel.position.y + 380.0)), 12, 12)
	var b := patch(img, Vector2i(int(panel.get_center().x - 40.0), int(panel.end.y - 20.0)), 12, 8)
	note("panel patches: %s and %s (want %s)" % [hex(a), hex(b), hex(PANEL)])
	check("the panel renders as §8's #2b2e33", chan_dist(a, PANEL) <= TOL,
			"%s, off by %.1f/255" % [hex(a), chan_dist(a, PANEL)])
	check("...and it is the same colour at the other end of the panel",
			chan_dist(b, PANEL) <= TOL, "%s, off by %.1f/255" % [hex(b), chan_dist(b, PANEL)])

	# §8: "no gradients". Five samples down the same empty column must be flat.
	var spread := 0.0
	var first := patch(img, Vector2i(int(panel.position.x + 96.0), int(panel.position.y + 300.0)), 8, 8)
	for i in 5:
		var c := patch(img, Vector2i(int(panel.position.x + 96.0),
				int(panel.position.y + 300.0 + float(i) * 40.0)), 8, 8)
		spread = maxf(spread, chan_dist(c, first))
	check("the panel is flat: no gradient down it", spread <= 2.5,
			"%.2f/255 of variation over 200 px" % spread)

	# ------------------------------------------------- 2. the text colour ----
	# The brightest thing inside the title's own box. Stroked text is
	# anti-aliased, so the core of the stroke is the only honest sample.
	var title := Rect2(panel.position.x + 52.0, panel.position.y + 12.0, 60.0, 26.0)
	var best := Color(0, 0, 0)
	for y in range(int(title.position.y), int(title.end.y)):
		for x in range(int(title.position.x), int(title.end.x)):
			var c := img.get_pixel(x, y)
			if c.r + c.g + c.b > best.r + best.g + best.b:
				best = c
	note("brightest pixel of the word SPAWN: %s" % hex(best))
	check("UI text renders as §3's #e8eaed", chan_dist(best, TEXT) <= TOL,
			"%s, off by %.1f/255" % [hex(best), chan_dist(best, TEXT)])

	# -------------------------------------------- 3. the selection colour ----
	# The active tab's 4 px accent bar - deliberately a solid block rather than
	# a stroked glyph, so §3's accent can be sampled without fighting AA.
	var tr := m.tab_rect("props")
	if check("the active tab has a rect", tr.size.x > 0.0, str(tr)):
		var bar := patch(img, Vector2i(int(tr.position.x) + 1, int(tr.position.y) + 12), 2, 8)
		note("selection bar: %s (want %s)" % [hex(bar), hex(ACCENT)])
		check("selection renders as §3's #3db8f2", chan_dist(bar, ACCENT) <= TOL,
				"%s, off by %.1f/255" % [hex(bar), chan_dist(bar, ACCENT)])

	# ------------------------------------------------ 4. hard rule 4 ---------
	var too_bright := 0
	var too_dark := 0
	var brightest := 0.0
	var darkest := 1.0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			var hi: float = maxf(maxf(c.r, c.g), c.b)
			var lo: float = minf(minf(c.r, c.g), c.b)
			brightest = maxf(brightest, hi)
			darkest = minf(darkest, lo)
			if hi > 1.0 - 0.5 / 255.0:
				too_bright += 1
			if hi < 0.5 / 255.0:
				too_dark += 1
	note("brightest channel %.0f/255, darkest %.0f/255" % [brightest * 255.0, darkest * 255.0])
	check("hard rule 4: no pure white anywhere in the menu", too_bright == 0,
			"%d pixels at 255" % too_bright)
	check("hard rule 4: no pure black anywhere in the menu", too_dark == 0,
			"%d pixels at 0" % too_dark)
	check("the brightest pixel stays under the bible's ceiling #f2f3f0",
			brightest * 255.0 <= 243.5, "%.0f/255" % (brightest * 255.0))

	# ---------------------------------------- 5. hierarchy: tile vs panel ----
	# A tile has to read as sitting ON the panel. If the two slates ended up the
	# same value the grid would be a wall of text on a flat field.
	# THE FIRST TILE THE MENU IS ACTUALLY DRAWING, not a named prop that happens
	# to be near the top: the grid lays out in as many columns as the window
	# gives it (three at 1280x720 at the scaled type, five before it), so a
	# fixed id can sit below the fold and the sample lands on the blurred world
	# instead of on a tile — which is exactly what it did.
	var ids := m.listed_ids()
	var tile := m.tile_rect(ids[0]) if not ids.is_empty() else Rect2()
	if check("the first tile in the grid is on screen", tile.size.x > 0.0, str(tile)):
		note("sampling the tile of '%s'" % [ids[0] if not ids.is_empty() else ""])
		# Down the left margin of the tile, beside the centred thumbnail square,
		# where the tile's own slate shows.
		var tc := patch(img, Vector2i(int(tile.position.x) + 6,
				int(tile.position.y + SpawnMenu.THUMB_H * 0.5)), 6, 6)
		note("tile slate %s vs panel slate %s" % [hex(tc), hex(a)])
		check("a tile reads as raised off the panel",
				chan_dist(tc, a) >= 6.0 and chan_dist(tc, a) <= 40.0,
				"%.1f/255 apart" % chan_dist(tc, a))

	# ------------------------------------ 6. the world is still visible ------
	# §8's backdrop: "a dark slate panel over a blurred, still-running world".
	# The margin outside the panel must not be a flat slab - if it were, we
	# would have drawn a black curtain and called it a blur.
	var margins := []
	for pt in [Vector2i(int(panel.position.x * 0.5), 60),
			Vector2i(int(panel.position.x * 0.5), img.get_height() - 60),
			Vector2i(img.get_width() - int(panel.position.x * 0.5), 60),
			Vector2i(int(img.get_width() * 0.5), int(panel.position.y * 0.4))]:
		margins.append(patch(img, pt, 6, 6))
	var mspread := 0.0
	for c in margins:
		mspread = maxf(mspread, chan_dist(c, margins[0]))
	note("margin samples: %s" % ", ".join(margins.map(func(c: Color) -> String: return hex(c))))
	check("the world is still being drawn behind the menu, not curtained off",
			mspread >= 8.0, "%.1f/255 of variation between margin samples" % mspread)

	# --------------------------------------------- 7. the ghost's colour -----
	var want := "prop_crate_wood"
	m.reveal(want)
	await frames(2)
	await move_to(m.tile_rect(want).get_center())
	await frames(4)
	check("the ghost is up", m.ghost_visible())

	# §3 pins the WORLD ghost at "#4a90d9 @ 50%", and it is the shared
	# mat_ghost.tres every tool uses - read it rather than assume it.
	var gm := m.ghost_material() as StandardMaterial3D
	if check("the world ghost wears the shared ghost material", gm != null):
		check("...at §3's #4a90d9",
				chan_dist(Color(gm.albedo_color, 1.0), GHOST) <= TOL,
				"%s" % hex(gm.albedo_color))
		check("...at 50% transparency", absf(gm.albedo_color.a - 0.5) < 0.02,
				"alpha %.2f" % gm.albedo_color.a)

	# ...and the projection of it, drawn OVER the panel, sampled on its own
	# edges. Hunting for "the bluest pixel on screen" would find the accent bar
	# and prove nothing, so this walks the ghost box's real projected edges.
	var img2 := await frame()
	var pts := m.ghost_screen_points()
	check("the ghost box projects onto the screen", pts.size() == 8, "%d points" % pts.size())
	# The four footprint pips are solid, unblended #4a90d9 - the only patch of it
	# on the screen. #4a90d9 and the beam's #3db8f2 are both blue and both in
	# §3, so a check that only asks "is it blue" would pass with the wrong one;
	# this one names the hex.
	var worst := 0.0
	var sample := Color(0, 0, 0)
	if pts.size() == 8:
		for i in SpawnMenu.BASE_CORNERS:
			var q: Vector2 = pts[i]
			var c := patch(img2, Vector2i(int(q.x) - 1, int(q.y) - 1), 3, 3)
			var d := chan_dist(c, GHOST)
			if d > worst:
				worst = d
				sample = c
			if i == SpawnMenu.BASE_CORNERS[0]:
				sample = c if worst == d else sample
	note("ghost footprint pips: worst is %s, %.1f/255 from %s"
			% [hex(sample), worst, hex(GHOST)])
	check("the ghost preview is drawn in §3's #4a90d9, not the beam's #3db8f2",
			worst <= 10.0, "%s, off by %.1f/255" % [hex(sample), worst])
	await shot("hero_ghost_armed")

	# ------- 7b. THE ARMED GHOST, IN THE WORLD, WITH THE PANEL SHUT ---------
	# THE FRAME THIS WHOLE WAVE IS ABOUT. §2 hard rule 6 has always been
	# satisfied in the code — there is a real MeshInstance3D wearing
	# `mat_ghost.tres` sitting where the prop will land — and never on the
	# screen, because the panel that covers it fills the window to a 24 px
	# margin. Clicking the tile now hands you that ghost and gets the panel out
	# of the way, so this photographs the ONE state the player was asking for
	# and then counts its pixels.
	var arm_tile := m.tile_rect(want)
	if check("the crate has a tile to click", arm_tile.size.x > 0.0, str(arm_tile)):
		await click_at(arm_tile.get_center())
		await frames(6)
		check("the panel is gone and the prop is armed",
				not m.is_open() and m.placing_key() == want,
				"open=%s placing='%s'" % [m.is_open(), m.placing_key()])
		check("...and the world ghost is what is left on screen",
				m.ghost_visible())
		await frames(3)
		var img3 := await frame()
		await shot("hero_armed_ghost_panel_shut")
		# The ghost is a 50%-transparent §3 blue over whatever is behind it, so
		# it is not sampled as a flat colour: what is asserted is that a real
		# patch of the frame has been pulled measurably TOWARDS #4a90d9 by it,
		# inside the projected footprint, and that the panel really is gone.
		var pts3 := m.ghost_screen_points()
		check("the ghost box still projects onto the screen", pts3.size() == 8,
				"%d points" % pts3.size())
		if pts3.size() == 8:
			var lo := pts3[0]
			var hi := pts3[0]
			for q in pts3:
				lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
				hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
			var inside := 0
			var total := 0
			for y in range(int(lo.y) + 2, int(hi.y) - 2, 2):
				for x in range(int(lo.x) + 2, int(hi.x) - 2, 2):
					if x < 0 or y < 0 or x >= img3.get_width() or y >= img3.get_height():
						continue
					total += 1
					var c := img3.get_pixel(x, y)
					# Blue-dominant and not the sky: the ghost tints whatever it
					# stands on towards #4a90d9, and the plaza it stands on is a
					# warm grey (§3 #b0aea6) where b is the LOWEST channel.
					if c.b > c.r + 0.06 and c.b > 0.25:
						inside += 1
			var frac := float(inside) / maxf(1.0, float(total))
			note("inside the projected footprint, %.1f%% of %d sampled pixels read as ghost blue"
					% [frac * 100.0, total])
			check("THE GHOST IS REALLY ON THE SCREEN with the panel shut",
					frac > 0.5 and total > 200,
					"%.1f%% of %d px" % [frac * 100.0, total])
		# And the line that names it, per §2.6: an armed state you cannot read
		# is an armed state that does not exist.
		check("...and the place line names what you are carrying",
				m.place_hud_visible() and m.placing_name() != "",
				"hud=%s name='%s'" % [m.place_hud_visible(), m.placing_name()])
		# Put it back before the layout checks below.
		for pressed in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_RIGHT
			ev.pressed = pressed
			ev.position = screen() * 0.5
			ev.global_position = ev.position
			Input.parse_input_event(ev)
			await _tree.process_frame
		await frames(4)
		check("RMB puts it back and the ghost goes with it",
				m.placing_key() == "" and not m.ghost_visible())
		await tap_q()
		await frames(4)
		check("the menu opens again for the layout checks", m.is_open())

	# -------------------------------- 8. it survives a different window ------
	# A player who runs at 1600x900 must not get a menu laid out for 1280x720.
	var cols_before := _row_width(m)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	await frames(8)
	var panel2 := m.panel_rect()
	# The window minus the panel's own declared inset, read off the menu rather
	# than typed: the inset came DOWN when the UI was scaled up (see
	# `SpawnMenu.MARGIN`) and a typed 1520x820 would have gone on asserting the
	# old one.
	var want_size := Vector2(1600.0, 900.0) - Vector2.ONE * SpawnMenu.MARGIN * 2.0
	check("the panel re-lays out with the window",
			absf(panel2.size.x - want_size.x) < 4.0
			and absf(panel2.size.y - want_size.y) < 4.0,
			"%s, wanted %s" % [panel2, want_size])
	var cols_after := _row_width(m)
	check("a wider window gets more columns, not bigger gaps",
			cols_after > cols_before, "%d -> %d tiles per row" % [cols_before, cols_after])
	check("nothing spilled outside the panel", m.tile_rect("prop_crate_wood").end.x
			< panel2.end.x, str(m.tile_rect("prop_crate_wood")))
	await _clear_pip_lands(m, "1600x900")
	await frames(4)
	await shot("hero_1600x900")
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await frames(6)
	await _clear_pip_lands(m, "1280x720")


## How many tiles the menu is putting on one row, read off the drawn rects.
func _row_width(m: SpawnMenu) -> int:
	var ids := m.listed_ids()
	if ids.is_empty():
		return 0
	var y := m.tile_rect(ids[0]).position.y
	var n := 0
	for id in ids:
		var r := m.tile_rect(id)
		if absf(r.position.y - y) < 1.0:
			n += 1
		elif n > 0:
			break
	return n


## THE FILTER BOX'S CLEAR PIP, HIT-TESTED WHERE IT IS DRAWN. Not "does the
## handler work" — the click goes through Input at the pixel the menu says the
## pip is at, so a pip drawn in one place and hit-tested in another fails. Run
## at both window sizes because the box is laid out from the grid column's
## width, which moves with the window.
func _clear_pip_lands(m: SpawnMenu, label: String) -> void:
	m.clear_filter()
	await frames(3)
	m.set_filter("crate")
	await frames(4)
	var cr := m.clear_rect()
	if not check("at %s the box offers a clear pip" % label, cr.size.x > 0.0, str(cr)):
		return
	note("%s: pip at %s, filter box inside panel %s" % [label, cr, m.panel_rect()])
	check("at %s the pip is inside the panel" % label,
			m.panel_rect().encloses(cr), "%s vs %s" % [cr, m.panel_rect()])
	check("at %s it is a real hit target" % label,
			cr.size.x >= 24.0 and cr.size.y >= 24.0,
			"%.1f x %.1f" % [cr.size.x, cr.size.y])
	var before := m.filter_text()
	await click_at(cr.get_center())
	await frames(4)
	check("at %s clicking the drawn pip empties the box" % label,
			m.filter_text() == "", "'%s' -> '%s'" % [before, m.filter_text()])
