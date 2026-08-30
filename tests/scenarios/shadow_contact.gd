extends Scenario
## HARD RULE 7, MEASURED — "players judge drop height by shadow".
##
## Four frozen props on bare plaza in full sun (a steel ball, a wooden crate, a
## plank lying flat and a 4 m girder stood on end), each framed ACROSS the sun
## azimuth so its cast shadow runs sideways on screen with clean lit plaza on the
## upwind side. For every one of them this scenario asserts, on the REAL rendered
## frame:
##
##   1. CONTACT DARKNESS - the pixel at the shadow-contact point is at least 25%
##      darker than plaza sampled 3 m upwind (toward the sun).
##   2. ATTACHMENT - marching outward along the ground from the edge of the
##      object's own footprint, the first dark pixel is within 0.15 m. This is
##      what catches peter-panning: at shadow_normal_bias 1.2 the girder's shadow
##      started ~0.5 m from its foot and the ball cast nothing at all.
##   3. NO ACNE - open ground far from any occluder carries no speckle and no
##      anomalously dark pixel, i.e. the bias was not simply driven to zero.
##      Measured on the two surfaces that can actually show it (the plaza slab
##      and the hill ring's near slope) plus a blotch grid on open flatgrass.
##      See _acne() and _speckle() for why those three and not others.
##
## Everything here is read back out of the rendered framebuffer through the real
## camera, never from the scene graph.

const DARK_FRACTION := 0.75      ## contact must be <= 75% of the lit luminance
const MARCH_DARK := 0.80         ## "dark" while marching outward
const ATTACH_TOL := 0.15         ## m - how far the shadow may start from the foot
const MARCH_STEP := 0.01
const MARCH_LEN := 1.20
const ACNE_TOL := 0.88           ## open ground may not drop below this x median
## Acne detection on a surface that now has a REAL TEXTURE on it. See _acne().
const ACNE_DEEP := 0.74          ## no textured ground pixel can fall this dark
## ...so at most 0.01% of them may. This was 0.05%, and a critic proved that
## number could not fail: under a REAL reintroduced defect (shadow_bias 0.1 ->
## 0.02) the plaza measured 0.0382%, 76% of the way to the limit and still
## green, while ROUGH did all the work. Both builds have now been measured on
## this camera and the clean one contains ZERO qualifying pixels - not a small
## number, zero, in 117,952 samples, on both the plaza and the hill slope - so
## the limit is not a fitted margin above a noisy baseline, it is a budget for
## renderer dither. 0.01% of the sample is 11 pixels; the defect produces 45 on
## the plaza and 388 on the hill.
const ACNE_DEEP_MAX := 0.0001
const ACNE_ROUGH_MAX := 0.75     ## mean |adjacent difference| / std dev

var _player: Player
var _world: Node3D
var _sun: DirectionalLight3D
var _hdir := Vector3.FORWARD     ## horizontal direction the shadow travels
var _perp := Vector3.RIGHT       ## across the sun azimuth
var _img: Image



## THIS SCENARIO IS ABOUT THE WORLD, so it runs in the FURNISHED yard — §7's
## clutter is exactly what a badly-placed crate would break here. Set in
## `_init` and not in `run()`: the harness reads it straight after `setup()`.
func _init() -> void:
	keeps_yard_clutter = true

func run() -> void:
	_world = _tree.current_scene
	_player = _world.get_node("Player")
	_sun = _world.get_node("Atmosphere/Sun")
	# The player is only a camera rig here; stop it falling out of a placed shot.
	_player.set_physics_process(false)
	# ...and put the Grip Beam's viewmodel away. It is a foreground overlay held
	# 0.2 m from the lens, not part of the Yard, and _acne() below counts dark
	# pixels across a screen rectangle the tool sits squarely inside - with it in
	# shot the tool alone measured as 22.6% of that rectangle "anomalously dark",
	# against a 6% limit. Nothing is relaxed by this: every check still runs over
	# exactly the same pixels, they just contain only world now.
	GripBeam.set_viewmodels_visible(_tree, false)
	await frames(6)

	var sd: Vector3 = -_sun.global_transform.basis.z
	_hdir = Vector3(sd.x, 0.0, sd.z).normalized()
	_perp = Vector3(-_hdir.z, 0.0, _hdir.x)
	var run_per_m: float = Vector2(sd.x, sd.z).length() / maxf(-sd.y, 0.001)
	note("[SUN] dir=%s elev=%.1f deg  ground shadow dir=%s  run/m=%.3f"
			% [sd, rad_to_deg(asin(-sd.y)), _hdir, run_per_m])

	var y := Yard.PLAZA_Y
	# Plank yaw so its 2 m length lies ACROSS the sun: local +X onto _perp.
	var plank_yaw := atan2(-_perp.z, _perp.x)

	# id, spawn transform, ground centre, footprint radius along _hdir,
	# height above ground, camera distance, camera height
	var subjects := [
		{
			"label": "steel_ball",
			"id": "prop_sphere_metal",
			"basis": Basis.IDENTITY,
			"ground": Vector3(-8.0, y, -4.0),
			"lift": 0.25,
			"foot": 0.25,
			"height": 0.5,
			"cam_d": 2.4,
			"cam_h": 1.10,
			"spread": 0.10,
		},
		{
			"label": "wood_crate",
			"id": "prop_crate_wood",
			"basis": Basis.IDENTITY,
			"ground": Vector3(-2.0, y, -4.0),
			"lift": 0.5,
			"foot": 0.5 * (absf(_hdir.x) + absf(_hdir.z)),
			"height": 1.0,
			"cam_d": 3.2,
			"cam_h": 1.70,
			"spread": 0.30,
		},
		{
			"label": "flat_plank",
			"id": "prop_plank_wood",
			"basis": Basis.from_euler(Vector3(0.0, plank_yaw, 0.0)),
			"ground": Vector3(4.0, y, -4.0),
			"lift": 0.025,
			# 2.0 x 0.3 footprint rotated onto _perp: the extent along _hdir is
			# the short side, because the plank lies across the sun.
			"foot": 0.15,
			"height": 0.05,
			"cam_d": 1.0,
			"cam_h": 1.60,
			"spread": 0.70,
		},
		{
			"label": "tall_girder",
			"id": "prop_girder_metal",
			"basis": Basis.from_euler(Vector3(0.0, 0.0, deg_to_rad(90.0))),
			"ground": Vector3(11.0, y, -4.0),
			"lift": 2.0,
			"foot": 0.1 * (absf(_hdir.x) + absf(_hdir.z)),
			"height": 4.0,
			"cam_d": 7.5,
			"cam_h": 3.20,
			"spread": 0.05,
		},
	]

	var bodies: Array = []
	for s in subjects:
		var g: Vector3 = s["ground"]
		var b: RigidBody3D = Props.spawn(s["id"], Transform3D(s["basis"],
				Vector3(g.x, g.y + float(s["lift"]), g.z)))
		check("%s spawned" % s["label"], b != null, s["id"])
		if b != null:
			s["body"] = b
			bodies.append(b)
	await frames(4)
	for b in bodies:
		b.freeze = true
	await frames(8)

	for s in subjects:
		await _judge(s, run_per_m)

	# SECOND PASS, FROM A PLAYER'S EYE. Peter-panning scales with the shadow
	# cascade's texel size, so a close-up camera sits in cascade 0 where even a
	# badly tuned rig looks attached. The defect this scenario exists to catch was
	# measured from a standing player several metres away, and that is a different
	# cascade. Re-judging the ball and the girder from there is what makes the test
	# bite - those are exactly the two the critic measured as detached.
	for s in subjects:
		if s["label"] not in ["steel_ball", "tall_girder"]:
			continue
		var far: Dictionary = s.duplicate()
		far["label"] = s["label"] + "_from_across_the_plaza"
		var is_ball: bool = s["label"] == "steel_ball"
		far["cam_d"] = 8.0 if is_ball else 9.0
		# The girder is looked at from a little higher: at eye height from 9 m the
		# ground plane is 11 deg off horizontal and 0.24 m along it is under 3 px,
		# which measures the sampling, not the shadow.
		far["cam_h"] = Player.EYE_HEIGHT if is_ball else 2.6
		await _judge(far, run_per_m)

	await _acne("plaza", Vector3(0.0, y, 6.0), Vector3(0.0, y + 4.5, 22.0), 6.0, y)

	# THE FLAT GRASS SLAB CANNOT PRODUCE SHADOW ACNE, AND THIS IS MEASURED, NOT
	# ASSUMED - so it gets the blotch grid and NOT the speckle metrics.
	#
	# A critic found that this probe had zero demonstrated sensitivity: at
	# shadow_bias 0.02 it measured DEEP 0.0000% and ROUGH 0.415, BIT-IDENTICAL to
	# the clean build, while the plaza next to it went 0.475 -> 0.931. Chasing
	# that produced a real answer rather than a shrug. It is not the camera and
	# it is not the scene: the same defect build measures the same bit-identical
	# numbers with a caster in the cascade but off screen, on grass 10 m from the
	# curb, and from 14 m straight up. It is not the props either - the plaza
	# probe measures identically with all four subjects freed.
	#
	# It is the THICKNESS of the caster. Turning the plaza slab's own
	# cast_shadow OFF removes the plaza's acne completely and exactly (0.0382% ->
	# 0.0000%, roughness 0.931 -> 0.475, i.e. the clean numbers), so the acne is
	# the slab shadowing ITSELF. The plaza slab is 0.6 m thick; the grass slabs
	# (Yard._build_ground) are 4 m thick; and the hill ring is a single-sided
	# heightfield SHELL with no thickness at all. The three of them acne in
	# exactly that order - none, a little, a lot - which is what a depth-buffer
	# margin measured through the caster's far side looks like. A 4 m box gives
	# the depth comparison ~4.9 m of slack along the light direction; nothing a
	# sane bias does can eat that.
	#
	# So this probe keeps the job it CAN do - "no dark blotch on open ground",
	# which reads real grass pixels through the real camera - and the speckle
	# metrics move to the surface that can actually show speckle, below.
	await _acne("grass", Vector3(0.0, Yard.GRASS_Y, 52.0),
			Vector3(0.0, Yard.GRASS_Y + 4.5, 68.0), 6.0, Yard.GRASS_Y, false, true)

	# ...AND HERE IS A GRASS SURFACE THAT DOES. The hill ring is the same
	# mat_grass, and it is the most acne-prone geometry in the yard: a
	# single-sided heightfield shell, curved, running to a grazing angle against
	# the sun, and on the skyline of every wide shot in the game. At
	# shadow_bias 0.02 its near slope measured DEEP 0.3289% with a darkest pixel
	# at 0.662x the median - 33x the limit - and it is plainly a moire in the
	# frame. Note that ROUGH does NOT fire here (0.433) while DEEP does, and on
	# the plaza it is the other way round: the two metrics are complementary, and
	# THAT is the case for keeping DEEP rather than deleting it.
	#
	# The camera stands 22 m off the foot of the south ring, which is just
	# outside the invisible wall at z = 120 - deliberately, because that puts the
	# slope in the near cascade where the texel pitch is small and a defect is
	# unambiguous. A player standing AT the wall sees the same slope 30 m
	# further off, inside the same 140 m shadow distance. The blotch grid is off
	# for this one: its world points are placed on a flat plane at `y` and the
	# hill is not flat, so the grid would be measuring where it guessed the
	# ground was.
	await _acne("hill_ring_slope", Vector3(0.0, Yard.GRASS_Y + 6.0, 182.0),
			Vector3(0.0, Yard.GRASS_Y + 2.0, 150.0), 6.0, Yard.GRASS_Y, true, false)

	note("shadow_contact complete")


# =====================================================================
#  one subject
# =====================================================================
func _judge(s: Dictionary, run_per_m: float) -> void:
	var label: String = s["label"]
	var g: Vector3 = s["ground"]
	var foot: float = s["foot"]
	var d: float = s["cam_d"]

	# Framed across the sun azimuth (mostly _perp) with a little downwind bias so
	# the contact strip is not hidden behind the prop itself.
	var cam := g + _perp * d + _hdir * (d * 0.35) + Vector3(0.0, s["cam_h"], 0.0)
	await _place(cam, g + _hdir * (foot * 0.5))
	await shot(label)
	await _grab()

	var lit_pt := g - _hdir * 3.0
	var lit := _lum(_sample(lit_pt))
	note("    %s | lit control  %s -> %s  lum=%.1f" % [label, lit_pt,
			_hex(_sample(lit_pt)), lit])
	check("%s: upwind control is lit plaza" % label, lit > 120.0,
			"lum=%.1f (expected bright concrete)" % lit)

	# ---- 1. contact darkness ------------------------------------------------
	# Just past the downwind edge of the object's own footprint, i.e. the pixel a
	# player reads as "it is touching there".
	var reach: float = foot + float(s["height"]) * run_per_m
	var contact_t: float = minf(foot + 0.10, foot + (reach - foot) * 0.5)
	# Read the contact band as the MEDIAN of several points strung out along it
	# rather than one pixel. A plank lying flat casts a band only 3.5 cm wide, so
	# a single 3x3 average straddles its edge and reads half-lit; the band is 2 m
	# long, though, so sampling across its length is both honest and stable.
	var spread: float = s["spread"]
	var band: Array = []
	for i in range(-3, 4):
		var o := _perp * (spread * float(i) / 3.0)
		band.append(_lum(_sample(g + _hdir * contact_t + o)))
	band.sort()
	var cl: float = band[band.size() / 2]
	var contact := _sample(g + _hdir * contact_t)
	var ratio := cl / maxf(lit, 1.0)
	note("    %s | contact t=%.3fm centre %s band-median lum=%.1f  ratio=%.3f (need <= %.2f)"
			% [label, contact_t, _hex(contact), cl, ratio, DARK_FRACTION])
	check("%s: shadow contact >=25%% darker than lit plaza" % label,
			ratio <= DARK_FRACTION,
			"contact lum=%.1f lit lum=%.1f ratio=%.3f" % [cl, lit, ratio])

	# ---- 2. attachment ------------------------------------------------------
	var threshold := lit * MARCH_DARK
	var first := -1.0
	var profile := PackedStringArray()
	var n := int(MARCH_LEN / MARCH_STEP)
	for i in range(n + 1):
		var t := float(i) * MARCH_STEP
		var l := _lum(_sample(g + _hdir * (foot + t)))
		if first < 0.0 and l <= threshold:
			first = t
		if i % 10 == 0:
			profile.append("%.2f:%d" % [t, int(l)])
	note("    %s | march from foot(%.3fm): %s" % [label, foot, " ".join(profile)])
	note("    %s | first dark at +%.3f m (tol %.2f)"
			% [label, first, ATTACH_TOL])
	check("%s: shadow touches its own base" % label,
			first >= 0.0 and first <= ATTACH_TOL,
			"first dark pixel %.3f m from the footprint edge" % first)


# =====================================================================
#  acne
# =====================================================================
## Open ground with nothing above it, judged two ways.
##
## (a) SPECKLE (see _speckle), on the surfaces that can show it. The old test
##     counted pixels more than 8% below the region median, which worked when
##     the plaza and the grass were each one flat colour - the only thing that
##     could make a pixel darker than its neighbours was the shadow map. With a
##     real texture on both, "8% below the median" is just a reading of how
##     varied the texture is; it measured 10.9% on a plaza with no acne at all,
##     against a 6% limit. DEEP and ROUGH replaced it, and both target a
##     property acne has and a texture does not.
##
## (b) GRID: named world points, so a single dark blotch is also caught. The
##     samples are AREA averages now (13x13 px, about 25 x 60 cm of ground at
##     this camera) rather than 3x3: a 3x3 patch of textured grass measures one
##     blade clump, and ACNE_TOL is a statement about the ground, not about which
##     clump the grid happened to land on. A real blotch is far larger than the
##     window, so nothing that this check used to catch escapes it.
func _acne(label: String, look_at: Vector3, cam: Vector3, span: float, y: float,
		speckle: bool = true, grid_check: bool = true) -> void:
	await _place(cam, look_at)
	await shot("acne_" + label)
	await _grab()

	var w := _img.get_width()
	var h := _img.get_height()
	var lums: Array = []
	var rows: Array = []
	for yy in range(int(h * 0.55), int(h * 0.98), 2):
		var row := PackedFloat32Array()
		for xx in range(int(w * 0.12), int(w * 0.88), 2):
			var l := _lum(_img.get_pixel(xx, yy))
			row.append(l)
			lums.append(l)
		rows.append(row)
	var sorted_l: Array = lums.duplicate()
	sorted_l.sort()
	var med: float = sorted_l[sorted_l.size() / 2]

	if speckle:
		_speckle(label, lums, rows, med, float(sorted_l[0]))

	if not grid_check:
		return
	var grid: Array = []
	for ix in range(-3, 4):
		for iz in range(0, 5):
			var p := look_at + Vector3(float(ix) * span * 0.5, 0.0, float(iz) * span * -0.5)
			p.y = y
			if _on_screen(p):
				grid.append(_lum(_area(p, 6)))
	check("%s acne grid has samples" % label, grid.size() >= 12,
			"%d visible samples" % grid.size())
	if grid.is_empty():
		return
	grid.sort()
	var gmed: float = grid[grid.size() / 2]
	var worst: float = grid[0]
	note("    acne_%s | %d grid samples median=%.1f min=%.1f ratio=%.3f (need >= %.2f)"
			% [label, grid.size(), gmed, worst, worst / maxf(gmed, 1.0), ACNE_TOL])
	check("%s: no dark blotch on open ground" % label, worst >= gmed * ACNE_TOL,
			"darkest open sample %.1f vs median %.1f" % [worst, gmed])


## The two speckle metrics, over the pixels `_acne` already gathered.
##
## DEEP  acne pixels are pixels that got SHADOWED, and a shadow in this rig
##       lands at ~0.61x the lit value while the darkest texel of any ground
##       texture measures ~0.78x its own median. ACNE_DEEP sits at 0.74, below
##       anything the albedo can reach and above the shadow level, so a single
##       qualifying pixel is unambiguous - and on a clean build there are none
##       at all on either surface this runs over.
## ROUGH acne is HIGH FREQUENCY: it alternates lit/shadowed at the shadow map's
##       texel pitch, so mean |L(x+2) - L(x)| / stddev(L) approaches the 1.13 of
##       white noise. Both ground textures are smooth at pixel scale.
##
## They catch different surfaces, which is why both are kept. On the plaza the
## reintroduced defect moves ROUGH 0.475 -> 0.931 and DEEP 0 -> 0.0382%; on the
## hill ring's slope it moves DEEP 0 -> 0.3289% and leaves ROUGH at 0.433.
func _speckle(label: String, lums: Array, rows: Array, med: float, lo: float) -> void:
	var n: int = maxi(lums.size(), 1)
	var deep := 0
	var sum_l := 0.0
	for l in lums:
		if l < med * ACNE_DEEP:
			deep += 1
		sum_l += l
	var deep_frac := float(deep) / float(n)
	note("    acne_%s | deep %.4f%% (%d px) of %d below %.2f x median %.1f (min %.1f = %.3fx, need <= %.4f%%)"
			% [label, deep_frac * 100.0, deep, n, ACNE_DEEP, med, lo,
			   lo / maxf(med, 1.0), ACNE_DEEP_MAX * 100.0])
	check("%s: no shadow acne (nothing on open ground at the shadow level)" % label,
			deep_frac <= ACNE_DEEP_MAX,
			"%.4f%% (%d px) of open-ground pixels below %.2f x median"
					% [deep_frac * 100.0, deep, ACNE_DEEP])

	var mean_l := sum_l / float(n)
	var var_l := 0.0
	for l in lums:
		var_l += (l - mean_l) * (l - mean_l)
	var std_l: float = sqrt(var_l / float(n))
	var diff_sum := 0.0
	var diff_n := 0
	for row in rows:
		for k in range(row.size() - 1):
			diff_sum += absf(row[k + 1] - row[k])
			diff_n += 1
	var rough: float = (diff_sum / float(maxi(diff_n, 1))) / maxf(std_l, 0.001)
	note("    acne_%s | roughness %.3f (mean|adj diff| %.2f / std %.2f; white noise is 1.13, need <= %.2f)"
			% [label, rough, diff_sum / float(maxi(diff_n, 1)), std_l, ACNE_ROUGH_MAX])
	check("%s: no shadow acne (no pixel-pitch speckle)" % label, rough <= ACNE_ROUGH_MAX,
			"high-frequency roughness %.3f of the region's spread" % rough)


# =====================================================================
#  plumbing
# =====================================================================
func _place(cam_pos: Vector3, target: Vector3) -> void:
	_player.velocity = Vector3.ZERO
	_player.global_position = cam_pos - Vector3(0.0, Player.EYE_HEIGHT, 0.0)
	_player.look_at_point(target)
	await frames(4)
	_player.global_position = cam_pos - Vector3(0.0, Player.EYE_HEIGHT, 0.0)
	_player.look_at_point(target)
	await frames(3)


func _grab() -> void:
	await _tree.process_frame
	await RenderingServer.frame_post_draw
	_img = _tree.root.get_texture().get_image()
	_img.convert(Image.FORMAT_RGBA8)


func _on_screen(w: Vector3) -> bool:
	var cam: Camera3D = _player.camera
	if cam.is_position_behind(w):
		return false
	var s := cam.unproject_position(w)
	var vp := _tree.root.get_visible_rect().size
	return s.x >= 4.0 and s.y >= 4.0 and s.x <= vp.x - 4.0 and s.y <= vp.y - 4.0


## Rendered colour at a world point: a 3x3 box average around the unprojected
## pixel, so MSAA edges and single stray texels cannot decide a check.
## Mean of a (2*half+1) square of pixels around where `w` projects. See the
## GRID note in _acne(): a textured surface needs a window wide enough to
## average its grain, or the sample measures one blade clump.
func _area(w: Vector3, half: int) -> Color:
	var cam: Camera3D = _player.camera
	if cam.is_position_behind(w):
		return Color(1, 0, 1)
	var s := cam.unproject_position(w)
	var vp := _tree.root.get_visible_rect().size
	var cx := int(clampf(s.x / vp.x, 0.0, 0.9999) * float(_img.get_width()))
	var cy := int(clampf(s.y / vp.y, 0.0, 0.9999) * float(_img.get_height()))
	var acc := Color(0, 0, 0)
	var n := 0
	for dy in range(-half, half + 1):
		for dx in range(-half, half + 1):
			acc += _img.get_pixel(clampi(cx + dx, 0, _img.get_width() - 1),
					clampi(cy + dy, 0, _img.get_height() - 1))
			n += 1
	return acc / float(n)


func _sample(w: Vector3) -> Color:
	var cam: Camera3D = _player.camera
	if cam.is_position_behind(w):
		return Color(1, 0, 1)
	var s := cam.unproject_position(w)
	var vp := _tree.root.get_visible_rect().size
	var cx := int(clampf(s.x / vp.x, 0.0, 0.9999) * float(_img.get_width()))
	var cy := int(clampf(s.y / vp.y, 0.0, 0.9999) * float(_img.get_height()))
	var acc := Color(0, 0, 0)
	var n := 0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var x := clampi(cx + dx, 0, _img.get_width() - 1)
			var yy := clampi(cy + dy, 0, _img.get_height() - 1)
			acc += _img.get_pixel(x, yy)
			n += 1
	return acc / float(n)


func _lum(c: Color) -> float:
	return (0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b) * 255.0


func _hex(c: Color) -> String:
	return "rgb(%3d,%3d,%3d)" % [int(round(c.r * 255.0)), int(round(c.g * 255.0)),
			int(round(c.b * 255.0))]
