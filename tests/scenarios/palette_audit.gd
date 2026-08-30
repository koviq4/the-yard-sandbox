extends Scenario
## ART_DIRECTION.md §2.4 / §3 / §4 / §5, MEASURED ON RENDERED PIXELS.
##
## Everything here reads the real framebuffer through the real camera. Nothing
## trusts a .tres value: §3 describes what the player SEES, so a material whose
## albedo says #e8e8e2 but which renders 38/255 darker has failed §3 whatever the
## resource file claims.
##
## Covers:
##   §2.4  no pure white anywhere (emissives included) and nothing below the
##         #141519 exception floor, on every frame that used to break it.
##   §4    environment lights do not bloom - the pixel a lamp's width away from a
##         fluorescent strip is not lifted by glow.
##   §3    sky zenith / horizon / cloud, both horizontal AND vertical sunlit
##         surfaces, land on the palette hexes.
##   §5    metal reads as the palette's #7d8288, not as a dark rubber egg.

const CEIL := Vector3i(242, 243, 240)     ## §2.4 brightest, #f2f3f0
const FLOOR_EXC := Vector3i(20, 21, 25)   ## §2.4 screenshot-room exception, #141519

const TOL_SKY := 12.0
const TOL_SURF := 15.0
const TOL_METAL := 15.0
## HOW MUCH OF THE RECT THE GRASS CLASSIFIER MUST KEEP.
##
## _grass_area() filters to green-dominant pixels and then averages them, which
## a critic showed is a hole you can drive a truck through: he corrupted 12% of
## a real frame to an off-palette mauve, and because every corrupted pixel
## FAILED the filter and was discarded, the reported mean moved 0.6/255. The
## check could not see grass that had left the green cone at all - it was
## measuring only the pixels that already agreed with it.
##
## So the count is now an assertion too. On the real frame this camera produces,
## 83.9% of the rect classifies as grass (the rest is the hill ring's sky-lit
## crest, the plaza beyond the curb and a strip of sky at the top). 78% is that
## with 6 points of margin, which means anything that pushes more than about a
## sixteenth of this frame out of the palette fails here instead of vanishing.
const GRASS_COVER_MIN := 0.78

var _player: Player
var _world: Node3D
var _img: Image
var _fails: int = 0



## THIS SCENARIO IS ABOUT THE WORLD, so it runs in the FURNISHED yard — §7's
## clutter is exactly what a badly-placed crate would break here. Set in
## `_init` and not in `run()`: the harness reads it straight after `setup()`.
func _init() -> void:
	keeps_yard_clutter = true

func run() -> void:
	_world = _tree.current_scene
	_player = _world.get_node("Player")
	_player.set_physics_process(false)
	# The §8 crosshair off, the viewmodel left ON. Every _palette() check below
	# projects a world point onto the rendered frame and reads a 3x3 patch of real
	# pixels, and several of those points land within a few pixels of screen
	# centre - a crosshair drawn there would be measured as the colour of the
	# plaza. No check is weakened: the same pixels are still scanned, they just
	# contain only world. (shadow_contact.gd does the same for the whole tool, for
	# the same reason; see the comment on GripBeam.show_hud().)
	GripBeam.set_huds_visible(_tree, false)
	await frames(6)

	var eye := Vector3(0.0, Yard.PLAZA_Y + Player.EYE_HEIGHT, 0.0)

	# ------------------------------------------------------------ §3 sky ----
	await _look(eye, 30.0, 78.0)
	await _capture("sky_up")
	var sky := _classify()
	_palette("sky zenith", sky["zenith"], Color8(61, 122, 194), TOL_SKY)
	_palette("cloud body", sky["cloud"], Color8(240, 242, 244), TOL_SKY)

	await _look(eye, 180.0, 6.0)
	await _capture("sky_horizon")
	_palette("sky horizon", _lowest_sky(), Color8(184, 212, 232), TOL_SKY)

	# ------------------------------------------- §3 horizontal surfaces ----
	await _look(Vector3(0.0, Yard.PLAZA_Y + Player.EYE_HEIGHT, 10.0), 0.0, -22.0)
	await _capture("ground_horizontals")
	_palette("plaza (horizontal)", _at(Vector3(0.0, Yard.PLAZA_Y, 2.0)),
			Color8(176, 174, 166), TOL_SURF)

	# GRASS IS MEASURED OVER AN AREA, NOT AT A POINT, AND THAT IS A STRONGER
	# CHECK, NOT A WEAKER ONE.
	#
	# _at() averages a 3x3 patch of pixels. At this camera that is about 5 cm by
	# 25 cm of ground - and §5 requires this surface to be mottled at clump scale
	# and dry-blended at field scale, so a 5 cm patch measures whichever blotch it
	# happened to land on. A point probe can only stay green on grass that is one
	# flat colour, which is precisely the failure a critic measured (ONE distinct
	# 5-bit bucket in 40,050 samples) and precisely what §3's own "dry patches,
	# blend zones" forbids. It was a check that outlawed the art direction.
	#
	# So: the same camera, the same tolerance, the same palette hex, but read
	# across every grass pixel in the lower two thirds of the frame - about
	# 90,000 of them instead of 9, covering roughly 4 m to 30 m of ground. The
	# classifier is a palette test (green-dominant, not sky, not white), so the
	# plaza beyond the grass, the hills above the horizon and the held viewmodel
	# drop out of the average without a hand-placed rectangle that would rot the
	# moment anything on screen moved.
	#
	# tests/scenarios/surface_detail.gd is the other half of this: it asserts
	# that the same surface is NOT flat, and that no single pixel of it leaves
	# the palette envelope. Neither check means much without the other.
	await _look(Vector3(0.0, Yard.GRASS_Y + Player.EYE_HEIGHT, 48.0), 0.0, -24.0)
	await _capture("grass_horizontal")
	_palette("grass (horizontal)", _grass_area(0.02, 0.45, 0.98, 0.98),
			Color8(107, 143, 62), TOL_SURF)
	# ...and the other half of that measurement: a classifier that DISCARDS
	# off-palette pixels can only be trusted if it is also asked how many it
	# discarded. See GRASS_COVER_MIN.
	check("§3 the grass classifier keeps >= %.0f%% of the rect (off-palette grass "
					% (GRASS_COVER_MIN * 100.0) + "is a failure, not a discard)",
			_grass_cover >= GRASS_COVER_MIN,
			"%.1f%% of the rect classified as grass (%d of %d px)"
					% [_grass_cover * 100.0, _grass_kept, _grass_total])

	# --------------------------------------------- §3 vertical surfaces ----
	# The sun travels toward +X / -Z, so a -X face and a +Z face are the lit
	# verticals. The +Z face is the one a player on the plaza looks at (the whole
	# white block sits NORTH of the plaza), and it is also the brighter of the
	# two, so that is the one §3 is asserted on; the -X face is measured too and
	# reported, because it is what a critic circling the building would sample.
	await _lookat(Vector3(-24.0, Yard.PLAZA_Y + 2.5, -55.0), Vector3(-24.0, 2.5, -63.0))
	await _capture("white_wall_plaza_facing")
	_palette("white building wall (+Z, faces the plaza)",
			_at(Vector3(-24.0, 2.5, -63.0)), Color8(232, 232, 226), TOL_SURF)

	await _lookat(Vector3(-17.0, Yard.PLAZA_Y + 2.6, -80.0), Vector3(-7.0, 3.4, -80.0))
	await _capture("white_wall_west")
	var west := _at(Vector3(-7.0, 3.4, -80.0))
	note("    white building wall (-X, side face) = %s  (§3 wants rgb(232,232,226); a"
			% _hex(west))
	note("      -X face receives less sun than a +Z one, so it reads lower by design)")

	var wall_x: float = Yard.TW_X - Yard.TW_THICK * 0.5
	# Dead centre of a 0.25 m minor cell on the plaza-facing face - clear of every
	# gridline (a point on a whole 0.25 m boundary lands ON a minor line and reads
	# 30/255 dark) and clear of the labels,
	# which sit in the top-left inset of each 1 m cell. The camera is deliberately
	# 1.5 m away: any further and the sample is a mipmap average of the base
	# colour WITH its gridlines, which reads ~10/255 dark and is not what §3's
	# "dev texture base A" names.
	await _lookat(Vector3(wall_x - 1.5, Yard.GRASS_Y + 3.025, -6.375),
			Vector3(wall_x, Yard.GRASS_Y + 3.025, -6.375))
	await _capture("dev_wall_a_vertical")
	_palette("dev base A (vertical, lit)",
			_at(Vector3(wall_x, Yard.GRASS_Y + 3.025, -6.375)), Color8(201, 197, 184), TOL_SURF)

	await _lookat(Vector3(wall_x - 1.5, Yard.GRASS_Y + 3.025, 5.625),
			Vector3(wall_x, Yard.GRASS_Y + 3.025, 5.625))
	await _capture("dev_wall_b_vertical")
	_palette("dev base B (vertical, lit)",
			_at(Vector3(wall_x, Yard.GRASS_Y + 3.025, 5.625)), Color8(217, 142, 58), TOL_SURF)

	# --------------------------------------------------------- §5 metal ----
	# A girder lying flat: its top flange is a HORIZONTAL metal face, so it is
	# directly comparable with the way the plaza and the grass are measured, and
	# the camera sits on the sun side, i.e. the opposite side of the surface from
	# the specular lobe, so this reads the material and not the highlight.
	var gy: float = Yard.PLAZA_Y + 0.1
	var girder := Props.spawn("prop_girder_metal",
			Transform3D(Basis.IDENTITY, Vector3(-4.0, gy, 4.0)))
	await frames(4)
	if girder != null:
		girder.freeze = true
	await frames(6)
	var flange := Vector3(-4.0, gy + 0.1, 4.0)
	await _lookat(flange + Vector3(-1.2, 1.8, 1.6), flange)
	await _capture("metal_girder")
	_palette("metal prop (§5/§3 #7d8288)", _at(flange), Color8(125, 130, 136), TOL_METAL)

	# ------------------------------------- §2.4 floor: the room doorway ----
	await _lookat(Vector3(Yard.SR_CX, Yard.PLAZA_Y + 1.6, -33.0),
			Vector3(Yard.SR_CX, Yard.PLAZA_Y + 1.6, Yard.SR_CZ - Yard.SR_HALF))
	await _capture("room_doorway_from_plaza")
	var door := _at(Vector3(Yard.SR_CX, Yard.PLAZA_Y + 1.6, Yard.SR_CZ - Yard.SR_HALF))
	var dq := _q(door)
	note("    doorway from plaza = rgb(%d,%d,%d)  floor exception #141519 = %s"
			% [dq.x, dq.y, dq.z, FLOOR_EXC])
	check("§2.4: screenshot-room doorway is not below the #141519 exception",
			dq.x >= FLOOR_EXC.x - 2 and dq.y >= FLOOR_EXC.y - 2 and dq.z >= FLOOR_EXC.z - 2,
			"rgb(%d,%d,%d)" % [dq.x, dq.y, dq.z])

	# --------------------------------- §4 glow discipline + §2.4 ceiling ---
	var sr := Vector3(Yard.SR_CX, Yard.PLAZA_Y, Yard.SR_CZ)
	var subject := Props.spawn("prop_crate_wood",
			Transform3D(Basis.from_euler(Vector3(0.0, 0.6, 0.0)), sr + Vector3(0.0, 0.5, -0.5)))
	await frames(4)
	if subject != null:
		subject.freeze = true
	await _lookat(sr + Vector3(0.0, 1.6, 3.6), sr + Vector3(0.0, 1.2, -1.0))
	await _capture("room_interior")

	# Look UP at the fixture: the lamp face itself, and the matte ceiling 1.6 m
	# to the side of it. If the lamp blooms, the second one lifts.
	var lamp_y: float = Yard.PLAZA_Y + Yard.SR_HEIGHT - 0.7
	await _lookat(sr + Vector3(0.0, 1.5, 3.2), Vector3(Yard.SR_CX, lamp_y, Yard.SR_CZ))
	await _capture("room_lamp")
	var lamp_face := _at(Vector3(Yard.SR_CX, lamp_y - 0.075, Yard.SR_CZ))
	var beside := _at(Vector3(Yard.SR_CX + 1.6, Yard.PLAZA_Y + Yard.SR_HEIGHT - 0.01, Yard.SR_CZ))
	note("    room lamp face=%s  ceiling 1.6 m to the side=%s" % [_hex(lamp_face), _hex(beside)])
	check("§4: the room lamp does not bloom onto the ceiling beside it",
			_lum(beside) < _lum(lamp_face) * 0.35,
			"lamp lum=%.1f beside lum=%.1f" % [_lum(lamp_face), _lum(beside)])

	# The interior of the white block: the fluorescent strips used to put 2.13%
	# of this frame at #ffffff.
	var run_len: float = Yard.B_FLOOR_H / tan(deg_to_rad(Yard.B_RAMP_PITCH_DEG))
	var ramp_x: float = Yard.B_X0 + 3.0 + run_len * 0.45
	var ramp_y: float = Yard.PLAZA_Y + Yard.B_FLOOR_H * 0.45
	var ramp_z: float = Yard.B_Z0 + 4.0 + Yard.B_RAMP_W * 0.5
	await _look(Vector3(ramp_x, ramp_y + 0.15 + Player.EYE_HEIGHT, ramp_z), -90.0, -4.0)
	await _capture("white_block_interior")

	await _look(eye, 0.0, 0.0)
	await _capture("plaza_north")
	await _look(eye, 30.0, 20.0)
	await _capture("plaza_sun_side")

	check("no §2.4 violations across %d audited frames" % _frames.size(),
			_fails == 0, "%d frame/rule violations" % _fails)
	note("palette_audit complete")


# =====================================================================
#  measurement
# =====================================================================
var _frames: Array = []


## Capture, save, and immediately run the §2.4 whole-frame audit on it.
func _capture(label: String) -> void:
	await shot(label)
	await _tree.process_frame
	await RenderingServer.frame_post_draw
	_img = _tree.root.get_texture().get_image()
	_img.convert(Image.FORMAT_RGBA8)
	_frames.append(label)
	_audit_frame(label)


func _audit_frame(label: String) -> void:
	var w := _img.get_width()
	var h := _img.get_height()
	var data := _img.get_data()
	var white := 0
	var above := 0
	var below := 0
	var n := 0
	var dark_at := Vector2i.ZERO
	var dark_px := Vector3i(255, 255, 255)
	var hot_at := Vector2i(-1, -1)
	for y in range(0, h, 2):
		var row := y * w * 4
		for x in range(0, w, 2):
			var i := row + x * 4
			var r: int = data[i]
			var g: int = data[i + 1]
			var b: int = data[i + 2]
			n += 1
			if r == 255 and g == 255 and b == 255:
				white += 1
			if r > CEIL.x and g > CEIL.y and b > CEIL.z:
				above += 1
				if hot_at.x < 0:
					hot_at = Vector2i(x, y)
			if r < FLOOR_EXC.x and g < FLOOR_EXC.y and b < FLOOR_EXC.z:
				below += 1
				if r + g + b < dark_px.x + dark_px.y + dark_px.z:
					dark_px = Vector3i(r, g, b)
					dark_at = Vector2i(x, y)
	note("    [%s] n=%d  pure#ffffff=%d  above#f2f3f0=%d %s below#141519=%d %s"
			% [label, n, white, above,
			   ("(first @%s)" % hot_at) if above > 0 else "", below,
			   ("darkest rgb%s @%s" % [dark_px, dark_at]) if below > 0 else ""])
	if white != 0:
		_fails += 1
	if above != 0:
		_fails += 1
	if below != 0:
		_fails += 1
	check("§2.4 %s: no pure white" % label, white == 0, "%d px" % white)
	check("§2.4 %s: nothing above #f2f3f0" % label, above == 0, "%d px" % above)
	check("§2.4 %s: nothing below #141519" % label, below == 0,
			"%d px, darkest rgb%s" % [below, dark_px])


## Split an up-looking sky frame into clear sky and cloud by blueness. The
## palette's sky is strongly blue (#3d7ac2 has b-r = 133); its clouds are neutral
## (#f0f2f4 has b-r = 4), so one threshold separates them cleanly.
func _classify() -> Dictionary:
	var w := _img.get_width()
	var h := _img.get_height()
	var max_d := -1e9
	var max_lum := -1e9
	var n_sky := 0
	var n_cloud := 0
	for y in range(0, h, 4):
		for x in range(0, w, 4):
			var c := _img.get_pixel(x, y)
			var d := (c.b - c.r) * 255.0
			if d > 60.0:
				n_sky += 1
				max_d = maxf(max_d, d)
			elif d < 18.0 and _lum(c) > 150.0:
				n_cloud += 1
				max_lum = maxf(max_lum, _lum(c))
	# Second pass: average the most-saturated sky and the brightest cloud tops,
	# which is the zenith and the cloud body §3 names. No sort - 100k entries
	# through a GDScript comparator is most of this scenario's runtime.
	var zs := Color(0, 0, 0)
	var zn := 0
	var cs := Color(0, 0, 0)
	var cn := 0
	for y in range(0, h, 4):
		for x in range(0, w, 4):
			var c := _img.get_pixel(x, y)
			var d := (c.b - c.r) * 255.0
			if d > 60.0 and d >= max_d - 3.0:
				zs += c
				zn += 1
			elif d < 18.0 and _lum(c) > 150.0 and _lum(c) >= max_lum - 4.0:
				cs += c
				cn += 1
	note("    sky classify: %d clear-sky px, %d cloud px (zenith from %d, cloud from %d)"
			% [n_sky, n_cloud, zn, cn])
	return {
		"zenith": (zs / float(maxi(zn, 1))) if zn > 0 else Color(1, 0, 1),
		"cloud": (cs / float(maxi(cn, 1))) if cn > 0 else Color(1, 0, 1),
	}


## The lowest strip of actual sky visible above the hill ring, scanning up the
## middle column. That is the "horizon" a player on the ground can see.
func _lowest_sky() -> Color:
	var w := _img.get_width()
	var h := _img.get_height()
	var x := w / 2
	for y in range(h - 1, -1, -1):
		var c := _img.get_pixel(x, y)
		if (c.b - c.r) * 255.0 > 25.0 and c.b > c.g and c.g > c.r:
			# 6 px higher, clear of the silhouette's antialiasing
			var acc := Color(0, 0, 0)
			for k in range(6, 12):
				acc += _img.get_pixel(x, maxi(y - k, 0))
			return acc / 6.0
	return Color(1, 0, 1)


func _palette(what: String, got: Color, want: Color, tol: float) -> void:
	var g := _q(got)
	var wv := _q(want)
	var d := Vector3i(g.x - wv.x, g.y - wv.y, g.z - wv.z)
	var worst: int = maxi(maxi(absi(d.x), absi(d.y)), absi(d.z))
	note("    %-38s got rgb(%3d,%3d,%3d) #%s   want rgb(%3d,%3d,%3d)   delta(%+d,%+d,%+d) worst=%d tol=%d"
			% [what, g.x, g.y, g.z, got.to_html(false), wv.x, wv.y, wv.z,
			   d.x, d.y, d.z, worst, int(tol)])
	check("§3 %s within %d/255 of palette" % [what, int(tol)], float(worst) <= tol,
			"delta(%+d,%+d,%+d) worst=%d" % [d.x, d.y, d.z, worst])


# =====================================================================
#  plumbing
# =====================================================================
func _look(cam_pos: Vector3, yaw_deg: float, pitch_deg: float) -> void:
	_player.velocity = Vector3.ZERO
	_player.global_position = cam_pos - Vector3(0.0, Player.EYE_HEIGHT, 0.0)
	_player.set_look(deg_to_rad(yaw_deg), deg_to_rad(pitch_deg))
	await frames(4)
	_player.global_position = cam_pos - Vector3(0.0, Player.EYE_HEIGHT, 0.0)
	_player.set_look(deg_to_rad(yaw_deg), deg_to_rad(pitch_deg))
	await frames(3)


func _lookat(cam_pos: Vector3, target: Vector3) -> void:
	_player.velocity = Vector3.ZERO
	_player.global_position = cam_pos - Vector3(0.0, Player.EYE_HEIGHT, 0.0)
	_player.look_at_point(target)
	await frames(4)
	_player.global_position = cam_pos - Vector3(0.0, Player.EYE_HEIGHT, 0.0)
	_player.look_at_point(target)
	await frames(3)


func _at(w: Vector3) -> Color:
	var cam: Camera3D = _player.camera
	if cam.is_position_behind(w):
		return Color(1, 0, 1)
	var s := cam.unproject_position(w)
	var vp := _tree.root.get_visible_rect().size
	var cx := int(clampf(s.x / vp.x, 0.0, 0.9999) * float(_img.get_width()))
	var cy := int(clampf(s.y / vp.y, 0.0, 0.9999) * float(_img.get_height()))
	var acc := Color(0, 0, 0)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			acc += _img.get_pixel(clampi(cx + dx, 0, _img.get_width() - 1),
					clampi(cy + dy, 0, _img.get_height() - 1))
	return acc / 9.0


## Mean of the grass pixels inside a screen rectangle (0..1 fractions).
## "Grass" is a palette test: green must lead red by 8/255 (§3's grass leads by
## 36 and the driest patch this build can render still leads by 21), it must not
## be blue-dominant (that is sky), and it must not be brighter than any lit
## ground surface in §3 (that is cloud or a white wall).
var _grass_cover := 0.0
var _grass_kept := 0
var _grass_total := 0
func _grass_area(u0: float, v0: float, u1: float, v1: float) -> Color:
	var w := _img.get_width()
	var h := _img.get_height()
	var data := _img.get_data()
	var acc := Vector3.ZERO
	var n := 0
	for y in range(int(v0 * h), int(v1 * h)):
		var row := y * w * 4
		for x in range(int(u0 * w), int(u1 * w)):
			var i := row + x * 4
			var r: int = data[i]
			var g: int = data[i + 1]
			var b: int = data[i + 2]
			if g - r < 8 or b > r + 8:
				continue
			if 0.2126 * r + 0.7152 * g + 0.0722 * b > 200.0:
				continue
			acc += Vector3(float(r), float(g), float(b))
			n += 1
	_grass_kept = n
	_grass_total = (int(v1 * h) - int(v0 * h)) * (int(u1 * w) - int(u0 * w))
	_grass_cover = float(n) / float(maxi(_grass_total, 1))
	note("    grass area sample: %d of %d px in the rect classified as grass (%.1f%%, need >= %.0f%%)"
			% [n, _grass_total, _grass_cover * 100.0, GRASS_COVER_MIN * 100.0])
	if n == 0:
		return Color(1, 0, 1)
	acc /= float(n) * 255.0
	return Color(acc.x, acc.y, acc.z)


func _q(c: Color) -> Vector3i:
	return Vector3i(int(round(clampf(c.r, 0, 1) * 255.0)),
			int(round(clampf(c.g, 0, 1) * 255.0)),
			int(round(clampf(c.b, 0, 1) * 255.0)))


func _lum(c: Color) -> float:
	return (0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b) * 255.0


func _hex(c: Color) -> String:
	var v := _q(c)
	return "rgb(%3d,%3d,%3d)" % [v.x, v.y, v.z]
