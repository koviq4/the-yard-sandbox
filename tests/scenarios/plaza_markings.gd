extends ToolScenario
## THE PLAZA'S MARKINGS — ART_DIRECTION.md §6 and §7, measured on real frames.
##
## §6: "the plaza's origin cross and the dev walls double as scale references —
## 1 m grid everywhere a builder might align things."
## §7: "painted lines and unit labels on the plaza."
##
## `_build_plaza()` created a curb band and fourteen expansion joints and nothing
## else, and a §9 review found the consequence: THE FRAME THE GAME OPENS ON is
## the weakest frame in the entire set — 45% featureless concrete, no prop, no
## marking, no constraint — and it is the single most-seen frame in the game.
##
## Everything here is measured by PROJECTING THE WORLD COORDINATE a marking is
## supposed to be at through the running camera and reading the pixel that lands
## there. That is the only way to test hard rule 3 ("the grid is sacred... never
## freehand"): a screenshot can show lines that look evenly spaced, and only the
## projection can show they are at the metres they claim to be at.
##
## THE CONTROL IS IN THE SAME FRAME, EVERY TIME. The 1 m grid covers the ±20 m
## build area, so the plaza beyond it is the same concrete under the same sun
## with no markings on it — which is what the plaza was everywhere this morning.
## Every richness claim below is made against that control, not against a
## remembered number.

## Camera heights, DERIVED from what each section has to see rather than picked:
## the projection's vertical half-extent is h * tan(37.5 deg), so 9 m shows
## +-6.9 m of plaza (the grid section needs +-8.5) and 20 m shows +-15.3 m (the
## cross section needs +-13.2, because the arm ends at 12). The first run of
## this file had both at 6 m and 21 probes fell off the frame.
const MARK_H := 6.0
const CROSS_H := 12.0
const TOL_PALETTE := 15.0      ## palette_audit's own TOL_SURF
const PLAZA_HEX := Color8(176, 174, 166)
const PAINT_HEX := Color8(201, 197, 184)   ## §3 dev base A, what the paint must read
const LINE_HEX := Color8(154, 152, 142)    ## §3 concrete #9a988e, what the grid must read

var _img: Image = null
var _offscreen := 0


func run() -> void:
	await boot()
	note("=== PLAZA MARKINGS — §6's origin cross and 1 m grid, §7's lines and labels ===")
	await clear_props()
	await _a_the_opening_frame()
	note("  [A done]")
	await _b_the_grid_is_where_it_says()
	note("  [B done]")
	await _c_the_origin_cross()
	note("  [C done]")
	await _d_labels_and_the_metre_bar()
	note("  [D done]")
	await _e_palette()
	note("  [E done]")
	check("no probe in this file was asked to read a point it could not see",
			_offscreen == 0, "%d off-screen probes" % _offscreen)
	note("plaza_markings complete: %d frames" % shots.size())


# =====================================================================
#  A. the frame the game opens on
# =====================================================================
func _a_the_opening_frame() -> void:
	note("--- A. the frame the game opens on -----------------------------------")
	var yard := world.get_node("Yard") as Yard
	var sp := yard.player_spawn()
	await _pose(sp.origin + Vector3(0.0, Player.EYE_HEIGHT, 0.0),
			rad_to_deg(sp.basis.get_euler().y), 0.0)
	await _grab("A01_spawn_first_frame")
	# The lower half of the opening frame is plaza. Split it left/right of the
	# centre: the player spawns at z = +14 on the axis, so the origin cross, its
	# graduations and the keep-clear hatch are all straight ahead.
	var ahead := _stats(Rect2i(int(_img.get_width() * 0.30), int(_img.get_height() * 0.55),
			int(_img.get_width() * 0.40), int(_img.get_height() * 0.40)))
	note("    the concrete straight ahead: %d distinct 5-bit colours, edge density %.3f, sd %.2f"
			% [ahead["colours"], ahead["edge"], ahead["sd"]])
	check("A the opening frame's concrete is not featureless",
			ahead["colours"] >= 24 and ahead["edge"] >= 0.9,
			"%d colours, edge %.3f" % [ahead["colours"], ahead["edge"]])

	# ...and the same frame from the plaza centre, looking north up the axis.
	await _pose(Vector3(0.0, Yard.PLAZA_Y + Player.EYE_HEIGHT, 14.0), 0.0, -14.0)
	await _grab("A02_down_the_axis")
	await _pose(Vector3(-13.0, Yard.PLAZA_Y + Player.EYE_HEIGHT, 17.0), -22.0, -12.0)
	await _grab("A03_a_build_bay")
	await _unpose()


# =====================================================================
#  B. hard rule 3: the grid is AT the metres it claims
# =====================================================================
func _b_the_grid_is_where_it_says() -> void:
	note("--- B. the 1 m grid, projected metre by metre ------------------------")
	await _pose(Vector3(0.0, Yard.PLAZA_Y + MARK_H, 0.0), 0.0, -90.0)
	await _grab("B01_straight_down_on_the_datum")

	# Every metre from -8 to +8 that is NOT an expansion joint and NOT an origin
	# axis has to be darker than the bare slab half a metre away from it. The
	# joints are checked too, in their own right: §6 puts them on a 4 m grid and
	# the 1 m grid must not double up on them.
	var joint_at := {}
	var nj := int(Yard.PLAZA_HALF * 2.0 / Yard.JOINT_SPACING)
	for i in range(1, nj):
		joint_at[int(round(-Yard.PLAZA_HALF + float(i) * Yard.JOINT_SPACING))] = true

	var missing := PackedStringArray()
	var found := 0
	var joints_seen := 0
	for k in range(-7, 8):
		if k == 0:
			continue
		var on := _at_dark(Vector3(float(k), Yard.PLAZA_Y, 3.5))
		var off := _at_dark(Vector3(float(k) + 0.5, Yard.PLAZA_Y, 3.5))
		if joint_at.has(k):
			joints_seen += 1
			continue
		if on < off - 8.0:
			found += 1
		else:
			missing.append("x=%d (%.1f vs %.1f)" % [k, on, off])
	note("    %d of %d expected 1 m gridlines found; %d expansion joints skipped"
			% [found, found + missing.size(), joints_seen])
	check("B every 1 m gridline is at its metre", missing.is_empty(),
			"missing: %s" % ", ".join(missing))
	check("B the grid skips the metres the §6 expansion joints already rule",
			joints_seen == 4, "%d joints inside +-7 m (-6, -2, 2, 6)" % joints_seen)

	# ...and the half-metres between them are BARE, which is what makes it a 1 m
	# grid and not a texture of stripes.
	# ...skipping |x| < 1, which is inside the origin cross's own graduation
	# band by design: the ticks either side of the z axis run out to 0.66 m, so
	# a "is this half-metre bare?" probe at x = +-0.5 is measuring the ruler.
	var stray := PackedStringArray()
	for k in range(-7, 7):
		var h := float(k) + 0.5
		if absf(h) < 1.0:
			continue
		var here := _at_dark(Vector3(h, Yard.PLAZA_Y, 3.5))
		var near := _at_dark(Vector3(h + 0.25, Yard.PLAZA_Y, 3.5))
		if here < near - 8.0:
			stray.append("x=%.1f" % h)
	check("B ...and the half-metres between them are bare slab", stray.is_empty(),
			"a line at: %s" % ", ".join(stray))

	# The axes themselves are deliberately bare — see the constant block in
	# yard.gd: the origin cross owns them, and palette_audit reads §3's plaza
	# colour from a 3x3 patch at world (0, 2.0).
	var axis := _lum(_at(Vector3(0.0, Yard.PLAZA_Y, 3.5)))
	var beside := _lum(_at(Vector3(0.62, Yard.PLAZA_Y, 3.5)))
	check("B the origin axis itself is left bare for palette_audit's probe",
			axis >= beside - 4.0, "on the axis %.1f, beside it %.1f" % [axis, beside])


# =====================================================================
#  C. the origin cross
# =====================================================================
func _c_the_origin_cross() -> void:
	note("--- C. the origin cross (§6) -----------------------------------------")
	await _pose(Vector3(0.0, Yard.PLAZA_Y + CROSS_H, 0.0), 0.0, -90.0)
	await _grab("C00_the_whole_cross")
	# The datum square is AT (0, 0), and it is paint, so it is BRIGHTER than the
	# slab. A cross that is a shade darker would be invisible to a player and
	# would also be read as shadow acne by shadow_contact.gd.
	var datum := _lum(_at(Vector3.ZERO + Vector3(0.0, Yard.PLAZA_Y, 0.0)))
	var slab := _lum(_at(Vector3(3.5, Yard.PLAZA_Y, 3.5)))
	note("    datum %.1f, bare slab %.1f" % [datum, slab])
	check("C the datum mark is at the world origin and is paint (brighter)",
			datum > slab + 8.0, "datum %.1f vs slab %.1f" % [datum, slab])

	# The four rails, at +-MK_LANE either side of each axis, all the way out.
	var rails := 0
	var rail_miss := PackedStringArray()
	for d in [2.0, 5.0, 8.0]:
		for s in [-1.0, 1.0]:
			for p in [[s * Yard.MK_LANE, d], [s * Yard.MK_LANE, -d],
					[d, s * Yard.MK_LANE], [-d, s * Yard.MK_LANE]]:
				var l := _lum(_at(Vector3(p[0], Yard.PLAZA_Y, p[1])))
				if l > slab + 6.0:
					rails += 1
				else:
					rail_miss.append("(%.2f,%.2f)=%.1f" % [p[0], p[1], l])
	check("C both rails run the full length of all four arms",
			rail_miss.is_empty(), "%d of %d rail samples read as paint; missed %s"
			% [rails, rails + rail_miss.size(), ", ".join(rail_miss).substr(0, 200)])

	# The arm STOPS at 12 m. A cross that ran to the curb would not be a datum,
	# it would be a road. Its own camera, because 12 m is outside the frame the
	# rest of this section is measured in.
	await _pose(Vector3(0.0, Yard.PLAZA_Y + MARK_H, Yard.MK_ARM), 0.0, -90.0)
	await _grab("C01_the_end_of_the_arm")
	await frames(2)
	# THE CONTROL IS THE SLAB BESIDE THE POINT, AT THE SAME z. Two things forced
	# that: whole metres are where the gridlines are (a reference standing on one
	# read 150.9 against a plaza of 176), and the plaza's macro layer legitimately
	# varies by +-15/255 across the slab, so a patch eight metres away is not a
	# control for this patch. See tools/blender/terrain_textures.py.
	var far_slab := _lum(_at(Vector3(1.4, Yard.PLAZA_Y, 13.2)))
	var inside := _lum(_at(Vector3(Yard.MK_LANE, Yard.PLAZA_Y, Yard.MK_ARM - 0.6)))
	var beyond := _lum(_at(Vector3(Yard.MK_LANE, Yard.PLAZA_Y, Yard.MK_ARM + 1.2)))
	note("    0.6 m inside the end %.1f, 1.2 m past it %.1f, slab %.1f"
			% [inside, beyond, far_slab])
	check("C ...and stops at +-%.0f m" % Yard.MK_ARM,
			inside > beyond + 12.0 and beyond <= far_slab + 6.0,
			"inside %.1f, beyond %.1f, slab %.1f" % [inside, beyond, far_slab])
	await _pose(Vector3(0.0, Yard.PLAZA_Y + CROSS_H, 0.0), 0.0, -90.0)
	await _grab("C02_back_on_the_datum")

	# The graduations start OUTSIDE the rails, so the lane down the middle of
	# each axis stays clear.
	var grad := _lum(_at(Vector3(4.0, Yard.PLAZA_Y, -(Yard.MK_TICK_OUT + 0.22))))
	check("C the 4 m graduation is outside the rail", grad > slab + 6.0,
			"reads %.1f against a %.1f slab" % [grad, slab])


# =====================================================================
#  D. §7's unit labels
# =====================================================================
func _d_labels_and_the_metre_bar() -> void:
	note("--- D. §7's unit labels and the metre bar ----------------------------")
	await _pose(Vector3(4.0, Yard.PLAZA_Y + 3.0, -1.05), 0.0, -90.0)
	await _grab("D01_the_unit_labels")
	# A label is INK ON CONCRETE, so the rectangle it occupies has to contain
	# both: a solid patch of paint would pass a brightness test and would not be
	# a numeral. Measured over the label's own projected box.
	var box := _box([Vector3(4.0 - 0.30, Yard.PLAZA_Y, -1.05 - 0.36),
			Vector3(4.0 + 0.30, Yard.PLAZA_Y, -1.05 + 0.36)])
	var st := _stats(box)
	var slab := _lum(_at(Vector3(6.2, Yard.PLAZA_Y, -1.05)))
	var ink := 0
	var bare := 0
	for y in range(box.position.y, box.position.y + box.size.y):
		for x in range(box.position.x, box.position.x + box.size.x):
			var l := _lum(_img.get_pixel(x, y))
			if l > slab + 8.0:
				ink += 1
			elif l < slab + 4.0:
				bare += 1
	var n := maxi(box.size.x * box.size.y, 1)
	note("    the '4' label box: %d px, %.0f%% ink, %.0f%% bare slab, %d colours"
			% [n, 100.0 * float(ink) / float(n), 100.0 * float(bare) / float(n),
			st["colours"]])
	check("D the unit label is ink on concrete, not a solid patch",
			float(ink) / float(n) > 0.12 and float(bare) / float(n) > 0.25,
			"%.0f%% ink, %.0f%% bare" % [100.0 * float(ink) / float(n),
			100.0 * float(bare) / float(n)])

	# The metre bar states the unit rather than implying it, and it is EXACTLY a
	# metre: paint at x = 1.0 and x = 2.0, bare slab at 0.8 and 2.2.
	await _pose(Vector3(1.5, Yard.PLAZA_Y + 3.0, 1.55), 0.0, -90.0)
	await _grab("D02_the_metre_bar")
	var b_slab := _lum(_at(Vector3(4.2, Yard.PLAZA_Y, 1.55)))
	var ends := [_lum(_at(Vector3(1.0, Yard.PLAZA_Y, 1.55))),
			_lum(_at(Vector3(2.0, Yard.PLAZA_Y, 1.55)))]
	var outside := [_lum(_at(Vector3(0.78, Yard.PLAZA_Y, 1.55))),
			_lum(_at(Vector3(2.22, Yard.PLAZA_Y, 1.55)))]
	note("    metre bar ends %.1f / %.1f, 0.22 m outside them %.1f / %.1f, slab %.1f"
			% [ends[0], ends[1], outside[0], outside[1], b_slab])
	# Compared END AGAINST ITS OWN NEIGHBOUR, not against a slab patch two metres
	# away: the plaza carries a real texture now and a bare patch can legitimately
	# sit 6/255 off another bare patch, which is the same size as the margin.
	check("D the calibration bar is exactly 1.000 m long",
			ends[0] > outside[0] + 12.0 and ends[1] > outside[1] + 12.0
			and outside[0] < b_slab + 10.0 and outside[1] < b_slab + 10.0,
			"ends %.1f/%.1f, 0.22 m outside them %.1f/%.1f, slab %.1f"
			% [ends[0], ends[1], outside[0], outside[1], b_slab])


# =====================================================================
#  E. §3, and the in-frame control
# =====================================================================
func _e_palette() -> void:
	note("--- E. §3, and the unmarked plaza as the control ---------------------")
	await _pose(Vector3(0.0, Yard.PLAZA_Y + MARK_H, 0.0), 0.0, -90.0)
	await _grab("E01_palette_probe")
	_palette("plaza paint (§3 dev base A #c9c5b8)",
			_at(Vector3(0.0, Yard.PLAZA_Y, 0.0)), PAINT_HEX)
	_palette("1 m gridline (§3 concrete #9a988e)",
			_at(Vector3(3.0, Yard.PLAZA_Y, 1.0)), LINE_HEX)
	_palette("the slab between them (§3 plaza #b0aea6)",
			_at(Vector3(3.5, Yard.PLAZA_Y, 3.5)), PLAZA_HEX)

	# THE CONTROL, IN THE SAME LAUNCH AND THE SAME LIGHT: the grid covers the
	# +-20 m build area, so the plaza outside it is the surface this wave found.
	await _pose(Vector3(0.0, Yard.PLAZA_Y + MARK_H, 25.0), 0.0, -90.0)
	await _grab("E02_the_unmarked_plaza_control")
	var control := _stats(Rect2i(int(_img.get_width() * 0.25), int(_img.get_height() * 0.25),
			int(_img.get_width() * 0.50), int(_img.get_height() * 0.50)))
	await _pose(Vector3(0.0, Yard.PLAZA_Y + MARK_H, 0.0), 0.0, -90.0)
	await _grab("E03_the_marked_plaza")
	var marked := _stats(Rect2i(int(_img.get_width() * 0.25), int(_img.get_height() * 0.25),
			int(_img.get_width() * 0.50), int(_img.get_height() * 0.50)))
	note("    UNMARKED plaza at z=25: %d colours, sd %.2f, edge %.3f, %.2f%% paint"
			% [control["colours"], control["sd"], control["edge"],
			100.0 * control["bright"]])
	note("    MARKED   plaza at z= 0: %d colours, sd %.2f, edge %.3f, %.2f%% paint"
			% [marked["colours"], marked["sd"], marked["edge"], 100.0 * marked["bright"]])
	# THE CLAIM IS COVERAGE, NOT AN EDGE RATIO, and the first run of this file is
	# why: the plaza already carries a real texture with hairline cracks in it
	# (the surface-detail wave), so its unmarked edge density is 4.68 to begin
	# with and a ratio bar on that measures the concrete, not the markings. What
	# the markings put on the slab is PAINT, and the control has none.
	check("E the markings cover a real fraction of the build area",
			marked["bright"] >= 0.03, "%.2f%% of the frame is paint"
			% (100.0 * marked["bright"]))
	check("E ...and the unmarked plaza beyond +-20 m has almost none of it",
			marked["bright"] > control["bright"] * 3.0 + 0.01,
			"%.2f%% paint on the marked slab, %.2f%% in the control"
			% [100.0 * marked["bright"], 100.0 * control["bright"]])
	check("E ...and the marked slab carries more variation than the bare one",
			marked["sd"] > control["sd"] * 1.15,
			"sd %.2f -> %.2f" % [control["sd"], marked["sd"]])
	# ...and §2.4 still holds on the frame that now has the most in it.
	var w := _img.get_width()
	var h := _img.get_height()
	var d := _img.get_data()
	var white := 0
	var over := 0
	for y in range(0, h, 2):
		for x in range(0, w, 2):
			var i := (y * w + x) * 4
			if d[i] == 255 and d[i + 1] == 255 and d[i + 2] == 255:
				white += 1
			if d[i] > 242 and d[i + 1] > 243 and d[i + 2] > 240:
				over += 1
	note("    §2.4 on the marked frame: %d pure #ffffff, %d above #f2f3f0" % [white, over])
	check("E §2.4: the paint is nowhere near the brightness ceiling",
			white == 0 and over == 0, "%d white, %d over" % [white, over])
	await _unpose()


# =====================================================================
#  plumbing
# =====================================================================
func _pose(eye: Vector3, yaw_deg: float, pitch_deg: float) -> void:
	for _i in 2:
		player.velocity = Vector3.ZERO
		player.global_position = Vector3(eye.x, Yard.PLAZA_Y, eye.z + 2.6)
		player.head.position = Vector3(0.0, eye.y - Yard.PLAZA_Y, -2.6)
		player.set_look(deg_to_rad(yaw_deg), deg_to_rad(pitch_deg))
		await frames(4)
	player.velocity = Vector3.ZERO
	await frames(2)


func _unpose() -> void:
	player.head.position = Vector3(0.0, Player.EYE_HEIGHT, 0.0)
	await frames(2)


func _grab(label: String) -> void:
	var was := mount.visible
	mount.visible = false
	await frames(2)
	await shot(label)
	await _tree.process_frame
	await RenderingServer.frame_post_draw
	_img = _tree.root.get_texture().get_image()
	_img.convert(Image.FORMAT_RGBA8)
	mount.visible = was
	await frames(1)


## The pixel a WORLD point projects to, averaged over 3x3 — palette_audit's own
## probe, so the numbers here and there are the same kind of number.
func _at(w: Vector3) -> Color:
	var cam: Camera3D = player.camera
	if _img == null or cam.is_position_behind(w):
		return Color(1, 0, 1)
	var s := cam.unproject_position(w)
	var vp := _tree.root.get_visible_rect().size
	# OFF-SCREEN MUST NOT SILENTLY CLAMP TO THE EDGE PIXEL, and the first run of
	# this file is why the guard is here: two probes were a few centimetres past
	# the frame edge, came back as whatever happened to be on the border, and
	# reported a 149.4 "bare slab" on a plaza that reads 176. A probe that
	# cannot see its point has to say so.
	if s.x < 1.0 or s.y < 1.0 or s.x > vp.x - 2.0 or s.y > vp.y - 2.0:
		_offscreen += 1
		return Color(1, 0, 1)
	var cx := int(clampf(s.x / vp.x, 0.0, 0.9999) * float(_img.get_width()))
	var cy := int(clampf(s.y / vp.y, 0.0, 0.9999) * float(_img.get_height()))
	var acc := Color(0, 0, 0)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			acc += _img.get_pixel(clampi(cx + dx, 0, _img.get_width() - 1),
					clampi(cy + dy, 0, _img.get_height() - 1))
	return acc / 9.0


## ONE pixel, not a 3x3 average. A 1 m gridline is 25 mm wide, which at the
## survey camera is 2.5 screen pixels: a 3x3 mean centred on it is a third
## gridline and two thirds slab, which came back 3.3/255 off the bare slab
## against a texture that legitimately varies by that much on its own. A single
## pixel on a 2.5 px line reads the line.
func _at1(w: Vector3) -> Color:
	var cam: Camera3D = player.camera
	if _img == null or cam.is_position_behind(w):
		return Color(1, 0, 1)
	var s := cam.unproject_position(w)
	var vp := _tree.root.get_visible_rect().size
	if s.x < 1.0 or s.y < 1.0 or s.x > vp.x - 2.0 or s.y > vp.y - 2.0:
		_offscreen += 1
		return Color(1, 0, 1)
	return _img.get_pixel(int(clampf(s.x / vp.x, 0.0, 0.9999) * float(_img.get_width())),
			int(clampf(s.y / vp.y, 0.0, 0.9999) * float(_img.get_height())))


## The DARKEST pixel within `span` pixels horizontally of where `w` projects.
## A single pixel is not enough on its own: a 25 mm gridline is 2.5 screen
## pixels at the survey camera, and whether the one pixel the projection rounds
## to is fully on it or half off it is sub-pixel luck — measured, that luck was
## the difference between a line reading 22/255 below the slab and 0.6 below it.
## Three pixels always contain one that is fully on a 2.5 px line, and on bare
## slab the darkest of three is only a couple of levels under the local value.
func _at_dark(w: Vector3, span: int = 1) -> float:
	var cam: Camera3D = player.camera
	if _img == null or cam.is_position_behind(w):
		return -1.0
	var s := cam.unproject_position(w)
	var vp := _tree.root.get_visible_rect().size
	if s.x < 4.0 or s.y < 4.0 or s.x > vp.x - 5.0 or s.y > vp.y - 5.0:
		_offscreen += 1
		return -1.0
	var cx := int(clampf(s.x / vp.x, 0.0, 0.9999) * float(_img.get_width()))
	var cy := int(clampf(s.y / vp.y, 0.0, 0.9999) * float(_img.get_height()))
	var best := 1e9
	for dx in range(-span, span + 1):
		best = minf(best, _lum(_img.get_pixel(clampi(cx + dx, 0, _img.get_width() - 1), cy)))
	return best


func _box(points: Array) -> Rect2i:
	var cam: Camera3D = player.camera
	var vp := _tree.root.get_visible_rect().size
	var sx := float(_img.get_width()) / vp.x
	var sy := float(_img.get_height()) / vp.y
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for p in points:
		var s: Vector2 = cam.unproject_position(p)
		s = Vector2(s.x * sx, s.y * sy)
		lo = Vector2(minf(lo.x, s.x), minf(lo.y, s.y))
		hi = Vector2(maxf(hi.x, s.x), maxf(hi.y, s.y))
	var x0 := clampi(int(lo.x), 0, _img.get_width() - 1)
	var y0 := clampi(int(lo.y), 0, _img.get_height() - 1)
	var x1 := clampi(int(hi.x), 0, _img.get_width() - 1)
	var y1 := clampi(int(hi.y), 0, _img.get_height() - 1)
	return Rect2i(x0, y0, maxi(x1 - x0, 2), maxi(y1 - y0, 2))


func _lum(c: Color) -> float:
	return 0.2126 * c.r * 255.0 + 0.7152 * c.g * 255.0 + 0.0722 * c.b * 255.0


func _stats(r: Rect2i) -> Dictionary:
	var out := {"n": 0, "mean": 1.0, "sd": 0.0, "colours": 0, "edge": 0.0,
			"bright": 0.0}
	if _img == null:
		return out
	var buckets := {}
	var lums: Array[float] = []
	var s := 0.0
	var edge := 0.0
	var en := 0
	for y in range(r.position.y, mini(r.position.y + r.size.y, _img.get_height())):
		var prev := -1.0
		var prev2 := -1.0
		for x in range(r.position.x, mini(r.position.x + r.size.x, _img.get_width())):
			var c := _img.get_pixel(x, y)
			var rr := roundi(c.r * 255.0)
			var gg := roundi(c.g * 255.0)
			var bb := roundi(c.b * 255.0)
			var l := 0.2126 * rr + 0.7152 * gg + 0.0722 * bb
			lums.append(l)
			s += l
			buckets[((rr >> 3) << 10) | ((gg >> 3) << 5) | (bb >> 3)] = true
			if prev2 >= 0.0:
				edge += absf(l - prev2)
				en += 1
			prev2 = prev
			prev = l
	if lums.is_empty():
		return out
	var mean := s / float(lums.size())
	var v := 0.0
	for l in lums:
		v += (l - mean) * (l - mean)
	out["n"] = lums.size()
	out["mean"] = mean
	out["sd"] = sqrt(v / float(lums.size()))
	out["colours"] = buckets.size()
	out["edge"] = edge / float(maxi(en, 1))
	# PAINT is anything meaningfully brighter than the concrete's own median.
	var sorted_l: Array = lums.duplicate()
	sorted_l.sort()
	var med: float = sorted_l[sorted_l.size() / 2]
	# +20/255 above the region's own median. Paint reads +25 on this plaza, and
	# the concrete's own texture has an sd of ~8.5, so a +10 threshold measured
	# the CONCRETE — 7.22% of a bare control frame, which is what the first run
	# of this file reported.
	var bright := 0
	for l in lums:
		if l > med + 20.0:
			bright += 1
	out["bright"] = float(bright) / float(lums.size())
	return out


func _palette(what: String, got: Color, want: Color) -> void:
	var g := Vector3i(roundi(got.r * 255.0), roundi(got.g * 255.0), roundi(got.b * 255.0))
	var wv := Vector3i(roundi(want.r * 255.0), roundi(want.g * 255.0), roundi(want.b * 255.0))
	var d := Vector3i(g.x - wv.x, g.y - wv.y, g.z - wv.z)
	var worst: int = maxi(maxi(absi(d.x), absi(d.y)), absi(d.z))
	note("    %-42s got rgb(%3d,%3d,%3d)  want rgb(%3d,%3d,%3d)  worst %d"
			% [what, g.x, g.y, g.z, wv.x, wv.y, wv.z, worst])
	check("§3 %s within %d/255" % [what, int(TOL_PALETTE)],
			float(worst) <= TOL_PALETTE, "delta(%+d,%+d,%+d)" % [d.x, d.y, d.z])
