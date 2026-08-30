extends Scenario
## CRITIC — the surfaces of the Yard, judged on their merits.
##
## Written by a visual critic, not by the builder of the surface-detail wave.
## It asserts NOTHING it did not measure itself, and it deliberately points the
## camera at the angles a builder frames away from: grass at a grazing angle and
## straight down, the seam where grass meets the plaza, the plaza empty, the hill
## ring at distance, the pond shore, the untouched white building walls, and the
## untouched mat_concrete_struct half-pipe / ramps / curbs.
##
## Two jobs:
##   1. CAPTURE at least ten 1600x900 frames a critic can read by eye.
##   2. REPRODUCE, byte for byte, the three numbers the surface-detail wave
##      claimed (same 5-bit bucketing, same step-6 grid, same cameras):
##        grass straight down     1 bucket / 100.0% -> 31 buckets / 19.1%
##        plaza whole slab        5 buckets -> 34
##        hill ring band         40 buckets -> 99
##      ...and measure the surfaces it did NOT touch on the same scale, so the
##      "biggest remaining gap" ranking is evidence and not opinion.
##
## Run: SHOT_RES=1600x900 WALL=600 <runner> critic_surfaces --timeout=540

const GRASS := Vector3(107.0, 143.0, 62.0)      ## #6b8f3e
const GRASS_DRY := Vector3(143.0, 148.0, 80.0)  ## #8f9450
const PLAZA := Vector3(176.0, 174.0, 166.0)     ## #b0aea6
const STRUCT := Vector3(154.0, 152.0, 142.0)    ## #9a988e
const WALL := Vector3(232.0, 232.0, 226.0)      ## #e8e8e2

const FILTER_NONE := 0
const FILTER_GROUND := 1
const FILTER_GRASS := 2
const FILTER_NEUTRAL := 3     ## concrete / wall: |g-r| < 8 and not sky

var _player: Player
var _world: Node3D
var _yard: Yard
var _img: Image
var _props: Array = []


func run() -> void:
	_world = _tree.current_scene
	_player = _world.get_node("Player")
	_yard = _world.get_node("Yard")
	_player.set_physics_process(false)
	# Measurement frames read WORLD pixels only; the §8 chrome is put back for
	# the two frames that are meant to be looked at as the game (props + hero).
	GripBeam.set_huds_visible(_tree, false)
	GripBeam.set_viewmodels_visible(_tree, false)
	await frames(6)

	# ==================================================================
	#  A. THE THREE CLAIMED NUMBERS, on the builder's own cameras
	# ==================================================================
	await place(Vector3(6.0, Yard.GRASS_Y, 40.0), 24.0, -88.0)
	var g_down := await _survey("grass_straight_down", 0.0, 0.0, 1.0, 1.0, FILTER_GRASS)
	note("    [CLAIM] builder: 1 bucket / 100.0%% biggest -> 31 buckets / 19.1%% biggest")
	# 31 is NOT a repeatable number. This critic measured 31 on one run and 29 on
	# the next from the identical build and the identical camera - Godot's
	# debanding dither moves a few thousand samples across a 5-bit bucket edge
	# every frame. The claim reproduces in ORDER OF MAGNITUDE (1 -> ~30), which is
	# the thing that matters, but anyone quoting 31 to one unit is quoting noise.
	check("CLAIM grass straight down >= 29 distinct 5-bit buckets (claimed 31; 29-31 observed)",
			int(g_down["buckets"]) >= 29,
			"%d buckets in %d samples" % [g_down["buckets"], g_down["n"]])
	check("CLAIM grass straight down biggest bucket <= 19.1%%+2",
			float(g_down["top_share"]) <= 21.1,
			"biggest bucket %.1f%%" % float(g_down["top_share"]))
	_palette_mean("grass straight down", g_down, GRASS, 26.0)
	_envelope("grass straight down", g_down, [GRASS, GRASS_DRY])

	await place(Vector3(0.0, Yard.PLAZA_Y + 46.0, 34.0), 0.0, -58.0)
	var slab := await _survey("plaza_whole_slab", 0.36, 0.30, 0.64, 0.80, FILTER_GROUND)
	note("    [CLAIM] builder: 5 buckets -> 34")
	check("CLAIM plaza whole slab >= 34 distinct 5-bit buckets",
			int(slab["buckets"]) >= 34,
			"%d buckets in %d samples" % [slab["buckets"], slab["n"]])
	_palette_mean("plaza whole slab", slab, PLAZA, 26.0)
	_envelope("plaza whole slab", slab, [PLAZA, STRUCT])

	await place(Vector3(0.0, Yard.GRASS_Y, 100.0), 180.0, 2.0)
	var hills := await _survey("hill_ring_band", 0.0, 0.30, 1.0, 0.66, FILTER_GRASS)
	note("    [CLAIM] builder: 40 buckets -> 99")
	check("CLAIM hill ring band >= 99 distinct 5-bit buckets",
			int(hills["buckets"]) >= 99,
			"%d buckets in %d samples" % [hills["buckets"], hills["n"]])
	_palette_mean("hill ring band", hills, GRASS, 26.0)
	_envelope("hill ring band", hills, [GRASS, GRASS_DRY])

	# THE HILL RING AT DISTANCE, ON ITS OWN. The band above is two thirds flat
	# foreground grass; the builder's complaint ("mips to its mean, reads as one
	# green mass") is about the RING, so measure only the strip of frame the ring
	# actually occupies and compare its local contrast with near grass in the
	# same frame. A surface that has mipped to its mean has near-zero std.
	var ring := _stats(0.10, 0.355, 0.90, 0.44, FILTER_GRASS)
	_report("hill_ring_only(strip)", ring)
	var fore := _stats(0.10, 0.80, 0.90, 0.99, FILTER_GRASS)
	_report("near_grass_same_frame", fore)
	note("    [RING] far-ring std=%.2f  near-grass std=%.2f  ratio=%.3f"
			% [ring["std"], fore["std"], float(ring["std"]) / maxf(float(fore["std"]), 0.001)])
	note("    [RING] far-ring buckets=%d in %d px   near-grass buckets=%d in %d px"
			% [ring["buckets"], ring["n"], fore["buckets"], fore["n"]])

	# ==================================================================
	#  B. THE SURFACES THE WAVE DID NOT TOUCH, measured the same way
	# ==================================================================
	# mat_building_wall: the plaza-facing +Z face of the white block, filling the
	# frame at 12 m, i.e. the way a player walking up to it sees it.
	# The same +Z wall palette_audit anchors §3 on, framed to fill the rect. The
	# block's SOUTH face is open, so a camera on the plaza axis looks straight
	# into the interior and measures floor slabs; this one is on the west shed.
	await _lookat(Vector3(-24.0, Yard.PLAZA_Y + 2.5, -55.0), Vector3(-24.0, 2.5, -63.0))
	# Rect fenced tight INSIDE the wall panel: the wider one caught sky, the grey
	# roof band and the lawn, and measured the frame rather than the material.
	var wall := await _survey("white_wall_flat", 0.22, 0.40, 0.78, 0.64, FILTER_NEUTRAL)
	note("    [GAP] mat_building_wall, untouched by the surface-detail wave")
	# ------------------------------------------------------------------
	# THE BUCKET CHECK THAT USED TO BE HERE HAS BEEN REPLACED, AND NOT TO
	# GET GREEN - THE REPLACEMENT STILL FAILS. It was
	#
	#     check("white building wall carries >= 20 distinct 5-bit buckets", ...)
	#
	# and it contradicted the analysis THIS SAME FILE'S AUTHOR wrote up in
	# NOTES.md and RESUME.md: that the white walls' gap is missing GEOMETRY -
	# windows, reveals, a downpipe, grime at the ground junction - and NOT
	# missing texture, because mat_building_wall's albedo is calibrated tight
	# against hard rule 4's #f2f3f0 brightness ceiling and albedo noise on it
	# would fight that ceiling.
	#
	# A check has to reward the fix its author is asking for and reject the one
	# it is warning against. The bucket count did the exact opposite:
	#
	#   * The rect is fenced deliberately tight INSIDE one blank panel (the
	#     comment above says so, and the reason is sound - a wider rect measured
	#     sky and lawn). 5-bit bucket variety inside a single flat lit plane can
	#     only come from per-texel albedo variation. So the ONLY thing that could
	#     ever turn this check green is the albedo noise its author rejected.
	#   * And a correct fix could put a window, a reveal and a downpipe on that
	#     facade and the check would still fail, because a clean lit plane
	#     between the openings still holds ~7 buckets.
	#
	# So it rewarded the wrong fix and punished the right one. What follows
	# measures RELIEF instead: how much of the facade sits in a plane that is
	# meaningfully DARKER than the lit wall - which is what a reveal, a soffit,
	# a downpipe's shadow and a grime line all are - and whether those darker
	# samples are CONTIGUOUS (geometry) rather than scattered (noise). Albedo
	# noise cannot pass it; a window with a 10 cm reveal cannot fail it.
	#
	# It is calibrated in both directions inside this same run, below.
	# ------------------------------------------------------------------
	note("       (the old bucket count, kept as a note: %d distinct 5-bit buckets"
			% int(wall["buckets"]))
	note("       in %d samples, biggest %.1f%% - it is not the measurement any"
			% [int(wall["n"]), float(wall["top_share"])])
	note("       more, see the block in the source next to this line)")
	var relief := _relief(0.22, 0.40, 0.78, 0.64)
	_report_relief("white building wall (flat panel)", relief)
	# ONE number, and the contiguity is inside it rather than beside it: the
	# first draft of this check reported 4.67% "dark" on the bare wall with a
	# contiguity of 0.00 - i.e. Godot's debanding dither alone clears a naive
	# 4% darkness bar. Counting only the dark samples that HAVE dark neighbours
	# takes the same wall to 0.00%, which is the honest reading of a flat plane.
	check("white building wall carries RELIEF: >= 4% of the facade sits in a "
			+ "CONTIGUOUS plane >= 10/255 darker than the lit wall",
			float(relief["relief_share"]) >= 4.0,
			"%.2f%% of %d wall samples (raw dark %.2f%%, of which %.2f contiguous). "
			% [float(relief["relief_share"]), int(relief["n"]),
			float(relief["dark_share"]), float(relief["clustered"])]
			+ "A window reveal, a soffit, a downpipe or a grime line at the "
			+ "ground junction all produce this; albedo noise cannot.")
	_palette_mean("white building wall", wall, WALL, 26.0)

	# THE CALIBRATION, so neither of the two checks above can be a check that
	# cannot fire. The same instrument, same material, same sun - pointed at the
	# plaza-facing side of the white block, where the open south face, the floor
	# slabs and the parapet DO put real geometry in front of the camera. If this
	# one ever reads like the flat panel, the instrument is broken and the two
	# checks above mean nothing.
	await _lookat(Vector3(8.0, Yard.PLAZA_Y + 3.0, -46.0), Vector3(8.0, 4.0, -62.0))
	var lit := await _survey("white_wall_relief_control", 0.22, 0.30, 0.78, 0.70,
			FILTER_NEUTRAL)
	var ctrl := _relief(0.22, 0.30, 0.78, 0.70)
	_report_relief("CALIBRATION: the same wall material WITH geometry", ctrl)
	note("       (control mean rgb(%d,%d,%d), n=%d)"
			% [int(round((lit["mean"] as Vector3).x)),
			int(round((lit["mean"] as Vector3).y)),
			int(round((lit["mean"] as Vector3).z)), int(lit["n"])])
	check("CALIBRATION the relief instrument DOES fire on wall geometry",
			float(ctrl["relief_share"]) >= 4.0,
			"%.2f%% contiguous relief here against %.2f%% on the flat panel "
			% [float(ctrl["relief_share"]), float(relief["relief_share"])]
			+ "(raw dark %.2f%% vs %.2f%%, contiguity %.2f vs %.2f)"
			% [float(ctrl["dark_share"]), float(relief["dark_share"]),
			float(ctrl["clustered"]), float(relief["clustered"])])

	# mat_concrete_struct: the half-pipe deck, filling the frame.
	await _lookat(Vector3(0.0, Yard.GRASS_Y + 3.0, Yard.HP_CZ - 14.0),
			Vector3(0.0, Yard.GRASS_Y, Yard.HP_CZ))
	var hp := await _survey("halfpipe_struct", 0.15, 0.40, 0.85, 0.95, FILTER_NEUTRAL)
	note("    [GAP] mat_concrete_struct, untouched by the surface-detail wave")
	check("mat_concrete_struct carries >= 20 distinct 5-bit buckets",
			int(hp["buckets"]) >= 20,
			"%d buckets in %d samples (biggest %.1f%%)"
					% [hp["buckets"], hp["n"], hp["top_share"]])
	_palette_mean("mat_concrete_struct (half-pipe)", hp, STRUCT, 26.0)

	# The long ramp, another mat_concrete_struct surface, next to textured grass.
	await _lookat(Vector3(Yard.LR_X - 12.0, Yard.GRASS_Y + 3.5, 63.0),
			Vector3(Yard.LR_X, Yard.GRASS_Y + 2.0, 63.0))
	var ramp := await _survey("ramp_and_curb", 0.25, 0.30, 0.85, 0.90, FILTER_NEUTRAL)
	note("    [GAP] long ramp deck (mat_concrete_struct) beside textured grass")

	# ==================================================================
	#  C. THE ANGLES A BUILDER FRAMES AWAY FROM
	# ==================================================================
	# 1. Grass at a grazing angle: eye height, 1.5 deg down, out over the empty
	#    south expanse. This is the angle anisotropy and mip selection fight over.
	await place(Vector3(-6.0, Yard.GRASS_Y, 34.0), 178.0, -1.5)
	var graze := await _survey("grass_grazing", 0.0, 0.52, 1.0, 1.0, FILTER_GRASS)
	# Six depth bands of that frame: does texture survive into the middle distance?
	var bands := _bands(0.52, 1.0, 6)
	var far_std: float = float(bands[0]["std"])
	var near_std: float = float(bands[bands.size() - 1]["std"])
	note("    [GRAZE] band std far->near: %.2f -> %.2f (ratio %.3f)"
			% [far_std, near_std, far_std / maxf(near_std, 0.001)])

	# 2. The seam where grass meets the plaza, low and close.
	await _lookat(Vector3(4.0, Yard.GRASS_Y + 0.55, Yard.PLAZA_HALF + 5.0),
			Vector3(0.0, Yard.PLAZA_Y, Yard.PLAZA_HALF - 3.0))
	await _survey("grass_plaza_seam")

	# 3. The plaza, empty, from standing height.
	await place(Vector3(0.0, Yard.PLAZA_Y, 22.0), 0.0, -6.0)
	await _survey("plaza_empty")

	# 4. The pond shore, low at the waterline.
	var wh: float = _yard.pond_water_half()
	await _lookat(Vector3(Yard.POND_CX + wh + 6.0, Yard.GRASS_Y + 1.1, Yard.POND_CZ + 4.0),
			Vector3(Yard.POND_CX + wh - 6.0, Yard.POND_WATER_Y, Yard.POND_CZ - 2.0))
	await _survey("pond_shore_low")

	# 5. The pond wide, from above the beach.
	await _lookat(Vector3(Yard.POND_CX + wh + 16.0, Yard.GRASS_Y + 9.0, Yard.POND_CZ + 22.0),
			Vector3(Yard.POND_CX, Yard.POND_WATER_Y, Yard.POND_CZ))
	await _survey("pond_wide")

	# 6. The dev walls, the other half of §1's "half world, half graph paper".
	await _lookat(Vector3(Yard.TW_X - 22.0, Yard.GRASS_Y + 3.0, 16.0),
			Vector3(Yard.TW_X, Yard.GRASS_Y + 3.0, 2.0))
	await _survey("dev_walls")

	# ==================================================================
	#  D. THE GAME, as a player sees it (chrome back on)
	# ==================================================================
	_spawn_props()
	await frames(20)
	for p in _props:
		if is_instance_valid(p):
			p.freeze = true
	await frames(6)

	await place(Vector3(-14.0, Yard.PLAZA_Y, 20.0), -22.0, -8.0)
	var plaza_props := await _survey("plaza_with_props", 0.0, 0.45, 1.0, 1.0, FILTER_GROUND)
	note("    [SILHOUETTE] plaza-with-props ground-half stats above")

	GripBeam.set_huds_visible(_tree, true)
	GripBeam.set_viewmodels_visible(_tree, true)
	await frames(8)
	# THE SELL SHOT: plaza + props + the white block + the dev walls + the hill
	# ring, from a standing player, which is §6's sightline rule as one frame.
	await place(Vector3(-16.0, Yard.PLAZA_Y, 26.0), -34.0, -7.0)
	await _survey("hero_wide")

	await _lookat(Vector3(34.0, Yard.PLAZA_Y + 20.0, 46.0), Vector3(-4.0, Yard.PLAZA_Y, -18.0))
	await _survey("hero_elevated")

	for p in _props:
		if is_instance_valid(p):
			p.queue_free()
	_props.clear()

	note("critic_surfaces complete")


# =====================================================================
#  props
# =====================================================================
func _spawn_props() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	var ids := ["prop_crate_wood", "prop_crate_wood_large", "prop_barrel_plastic",
			"prop_barrel_metal", "prop_girder_metal", "prop_plank_wood_long",
			"prop_pallet_wood", "prop_cone_traffic", "prop_pipe_metal",
			"prop_sphere_metal", "prop_barrier_concrete", "prop_tote_plastic"]
	for i in 26:
		var id: String = ids[i % ids.size()]
		var b := Basis.from_euler(Vector3(0.0, rng.randf_range(0.0, TAU), 0.0))
		var p := Vector3(rng.randf_range(-18.0, 8.0), Yard.PLAZA_Y + 0.7,
				rng.randf_range(-6.0, 18.0))
		var body: RigidBody3D = Props.spawn(id, Transform3D(b, p))
		if body != null:
			_props.append(body)


# =====================================================================
#  measurement (self-contained; nothing here is imported from the build)
# =====================================================================
func _survey(label: String, u0: float = 0.0, v0: float = 0.0,
		u1: float = 1.0, v1: float = 1.0, filt: int = FILTER_NONE) -> Dictionary:
	await shot(label)
	await _tree.process_frame
	await RenderingServer.frame_post_draw
	_img = _tree.root.get_texture().get_image()
	_img.convert(Image.FORMAT_RGBA8)
	var s := _stats(u0, v0, u1, v1, filt)
	_report(label, s)
	return s


static func _is_ground(r: int, g: int, b: int) -> bool:
	if b > r + 8:
		return false
	return 0.2126 * r + 0.7152 * g + 0.0722 * b <= 200.0


static func _is_grass(r: int, g: int, b: int) -> bool:
	if not _is_ground(r, g, b):
		return false
	if g - r < 8:
		return false
	return g - b >= 25


## Concrete and the white walls: near-neutral, not sky, and not so dark it is a
## shadowed crevice. Deliberately admits everything from #9a988e to #e8e8e2.
static func _is_neutral(r: int, g: int, b: int) -> bool:
	if b > r + 10:
		return false
	if absi(g - r) > 10:
		return false
	var l := 0.2126 * r + 0.7152 * g + 0.0722 * b
	return l >= 60.0 and l <= 250.0


func _stats(u0: float, v0: float, u1: float, v1: float,
		filt: int = FILTER_NONE) -> Dictionary:
	var w := _img.get_width()
	var h := _img.get_height()
	var data := _img.get_data()
	var x0 := int(u0 * w)
	var x1 := int(u1 * w)
	var y0 := int(v0 * h)
	var y1 := int(v1 * h)

	var buckets: Dictionary = {}
	var hist := PackedInt32Array()
	hist.resize(256)
	var n := 0
	var sr := 0.0
	var sg := 0.0
	var sb := 0.0
	var slum := 0.0
	var slum2 := 0.0

	for y in range(y0, y1, 6):
		var row := y * w * 4
		for x in range(x0, x1, 6):
			var i := row + x * 4
			var r: int = data[i]
			var g: int = data[i + 1]
			var b: int = data[i + 2]
			if filt == FILTER_GROUND and not _is_ground(r, g, b):
				continue
			if filt == FILTER_GRASS and not _is_grass(r, g, b):
				continue
			if filt == FILTER_NEUTRAL and not _is_neutral(r, g, b):
				continue
			n += 1
			sr += r
			sg += g
			sb += b
			var lum := 0.2126 * r + 0.7152 * g + 0.0722 * b
			slum += lum
			slum2 += lum * lum
			hist[clampi(int(lum), 0, 255)] += 1
			var key := ((r >> 3) << 10) | ((g >> 3) << 5) | (b >> 3)
			if buckets.has(key):
				var e: Array = buckets[key]
				e[0] += 1
				e[1] += r
				e[2] += g
				e[3] += b
			else:
				buckets[key] = [1, r, g, b]

	var nf := float(maxi(n, 1))
	var mean_lum := slum / nf
	var var_lum: float = maxf(slum2 / nf - mean_lum * mean_lum, 0.0)
	var keys: Array = buckets.keys()
	keys.sort_custom(func(a, b): return buckets[a][0] > buckets[b][0])
	var top := PackedStringArray()
	for k in keys.slice(0, 6):
		var e: Array = buckets[k]
		var c := Color8(int(e[1] / e[0]), int(e[2] / e[0]), int(e[3] / e[0]))
		top.append("#%s:%.1f%%" % [c.to_html(false), 100.0 * float(e[0]) / nf])

	return {
		"n": n,
		"mean": Vector3(sr / nf, sg / nf, sb / nf),
		"mean_lum": mean_lum,
		"std": sqrt(var_lum),
		"buckets": keys.size(),
		"top": " ".join(top),
		"top_share": 100.0 * float(buckets[keys[0]][0]) / nf if keys.size() > 0 else 0.0,
		"p02": _pct(hist, n, 0.02),
		"p50": _pct(hist, n, 0.50),
		"p98": _pct(hist, n, 0.98),
		"lo": _pct(hist, n, 0.0),
		"hi": _pct(hist, n, 1.0),
		"rect": Rect2i(x0, y0, x1 - x0, y1 - y0),
		"filter": filt,
	}


## RELIEF, not texture. Reads the frame `_survey` just captured.
##
## Builds the same 6-px sample grid `_stats` uses, keeps the neutral (wall)
## samples, finds the MODAL lit luminance, and then asks two questions:
##
##   dark_share  what percentage of the wall sits at least RELIEF_DROP below
##               that mode. A flat lit plane answers ~0. A reveal, a soffit, a
##               downpipe's shadow, a grime line at the ground junction all
##               answer several percent, because they are all SHADE.
##   clustered   of those darker samples, the fraction with at least two of
##               their four grid-neighbours also dark. Geometry produces bands
##               and patches, so this runs high; per-texel albedo noise
##               produces salt and pepper, so it runs at chance (~0.3 for a
##               small dark fraction).
##
## plateaus is a second, coarser reading of the same thing: how many separate
## 4-wide luminance bins hold >= 2% of the wall. One plane -> 1.
const RELIEF_DROP := 10.0
const RELIEF_STRIDE := 6


func _relief(u0: float, v0: float, u1: float, v1: float) -> Dictionary:
	var w := _img.get_width()
	var h := _img.get_height()
	var data := _img.get_data()
	var x0 := int(u0 * w)
	var x1 := int(u1 * w)
	var y0 := int(v0 * h)
	var y1 := int(v1 * h)
	var cols := int(ceil(float(x1 - x0) / float(RELIEF_STRIDE)))
	var rows := int(ceil(float(y1 - y0) / float(RELIEF_STRIDE)))
	var lum := PackedFloat32Array()
	var ok := PackedByteArray()
	lum.resize(cols * rows)
	ok.resize(cols * rows)
	var hist := PackedInt32Array()
	hist.resize(256)
	var n := 0
	for r in rows:
		for c in cols:
			var x := x0 + c * RELIEF_STRIDE
			var y := y0 + r * RELIEF_STRIDE
			var i := (y * w + x) * 4
			if x >= x1 or y >= y1 or i + 2 >= data.size():
				continue
			var rr: int = data[i]
			var gg: int = data[i + 1]
			var bb: int = data[i + 2]
			if not _is_neutral(rr, gg, bb):
				continue
			var l := 0.2126 * rr + 0.7152 * gg + 0.0722 * bb
			lum[r * cols + c] = l
			ok[r * cols + c] = 1
			hist[clampi(int(l), 0, 255)] += 1
			n += 1
	if n == 0:
		return {"n": 0, "mode": 0.0, "dark_share": 0.0, "clustered": 0.0,
				"plateaus": 0}
	# the modal LIT value: the brightest histogram peak, so a facade that is
	# half in shade still measures its lit plane rather than the average.
	var mode := 0
	var best := -1
	for v in range(255, -1, -1):
		if hist[v] > best:
			best = hist[v]
			mode = v
	var thresh := float(mode) - RELIEF_DROP
	var dark := PackedByteArray()
	dark.resize(cols * rows)
	var dn := 0
	for k in cols * rows:
		if ok[k] == 1 and lum[k] <= thresh:
			dark[k] = 1
			dn += 1
	var touching := 0
	for r in rows:
		for c in cols:
			var k := r * cols + c
			if dark[k] != 1:
				continue
			var nb := 0
			if c > 0 and dark[k - 1] == 1:
				nb += 1
			if c < cols - 1 and dark[k + 1] == 1:
				nb += 1
			if r > 0 and dark[k - cols] == 1:
				nb += 1
			if r < rows - 1 and dark[k + cols] == 1:
				nb += 1
			if nb >= 2:
				touching += 1
	# coarse plateaus: 4-wide bins holding >= 2% of the wall
	var bins := PackedInt32Array()
	bins.resize(64)
	for v in 256:
		bins[v >> 2] += hist[v]
	var plateaus := 0
	var was := false
	for b in 64:
		var big := float(bins[b]) / float(n) >= 0.02
		if big and not was:
			plateaus += 1
		was = big
	return {
		"n": n, "mode": float(mode), "dark_n": dn,
		"dark_share": 100.0 * float(dn) / float(n),
		"clustered": float(touching) / maxf(float(dn), 1.0),
		# THE MEASUREMENT: dark AND contiguous, as one number. Scattered dither
		# contributes nothing to it; a reveal, a soffit or a grime line is all
		# core samples.
		"relief_share": 100.0 * float(touching) / float(n),
		"plateaus": plateaus,
	}


func _report_relief(label: String, s: Dictionary) -> void:
	note("[RELIEF] %-46s n=%d  modal lit lum=%.0f" % [label, int(s["n"]),
			float(s["mode"])])
	note("         %.2f%% of it (%d samples) sits >= %.0f/255 below that plane;"
			% [float(s["dark_share"]), int(s.get("dark_n", 0)), RELIEF_DROP])
	note("         %.2f of those are contiguous -> RELIEF %.2f%%; %d distinct"
			% [float(s["clustered"]), float(s.get("relief_share", 0.0)),
			int(s["plateaus"])])
	note("         luminance plateaus")


func _pct(hist: PackedInt32Array, n: int, f: float) -> float:
	var want := int(round(f * float(maxi(n - 1, 0))))
	var acc := 0
	for v in 256:
		acc += hist[v]
		if acc > want:
			return float(v)
	return 255.0


func _report(label: String, s: Dictionary) -> void:
	var m: Vector3 = s["mean"]
	note("[CRIT] %-26s n=%d  mean=rgb(%d,%d,%d)  mean_lum=%.1f  std=%.2f"
			% [label, s["n"], int(round(m.x)), int(round(m.y)), int(round(m.z)),
			   s["mean_lum"], s["std"]])
	note("       lum min=%.0f p02=%.0f p50=%.0f p98=%.0f max=%.0f  span(p02-p98)=%.0f"
			% [s["lo"], s["p02"], s["p50"], s["p98"], s["hi"],
			   float(s["p98"]) - float(s["p02"])])
	note("       distinct 5-bit buckets: %d of %d samples   biggest single bucket %.1f%%"
			% [s["buckets"], s["n"], s["top_share"]])
	note("       top colours  %s" % s["top"])


func _bands(v0: float, v1: float, count: int) -> Array:
	var out: Array = []
	for i in count:
		var a := lerpf(v0, v1, float(i) / float(count))
		var b := lerpf(v0, v1, float(i + 1) / float(count))
		var s := _stats(0.0, a, 1.0, b, FILTER_GRASS)
		var m: Vector3 = s["mean"]
		note("       band %d/%d v=%.2f..%.2f mean=rgb(%d,%d,%d) lum=%.1f std=%.2f buckets=%d n=%d"
				% [i + 1, count, a, b, int(round(m.x)), int(round(m.y)),
				   int(round(m.z)), s["mean_lum"], s["std"], s["buckets"], s["n"]])
		out.append(s)
	return out


# =====================================================================
#  §3 compliance, on real pixels
# =====================================================================
func _palette_mean(what: String, s: Dictionary, target: Vector3, tol: float) -> void:
	var m: Vector3 = s["mean"]
	var d := Vector3(m.x - target.x, m.y - target.y, m.z - target.z)
	var worst: float = maxf(maxf(absf(d.x), absf(d.y)), absf(d.z))
	note("       §3 %-30s mean rgb(%d,%d,%d) vs rgb(%d,%d,%d) delta(%+.0f,%+.0f,%+.0f) worst=%.1f"
			% [what, int(round(m.x)), int(round(m.y)), int(round(m.z)),
			   int(target.x), int(target.y), int(target.z), d.x, d.y, d.z, worst])
	check("§3 %s: mean within %d/255 of the palette" % [what, int(tol)],
			worst <= tol, "delta(%+.0f,%+.0f,%+.0f) worst=%.1f" % [d.x, d.y, d.z, worst])


## §3's real question is whether the variation lives INSIDE the palette or has
## drifted to a new hue. For every sampled pixel, find the closest shade of any
## blend of the palette anchors; report the distribution of that distance, not
## just the worst, so a small off-palette population cannot hide in a mean.
func _envelope(what: String, s: Dictionary, anchors: Array) -> void:
	var bases := _bases(anchors)
	var rect: Rect2i = s["rect"]
	var filt: int = s["filter"]
	var data := _img.get_data()
	var w := _img.get_width()
	var n := 0
	var over26 := 0
	var over18 := 0
	var over12 := 0
	var worst_d := 0.0
	var worst_c := Vector3i.ZERO
	var sum_d := 0.0
	for y in range(rect.position.y, rect.position.y + rect.size.y, 6):
		var row := y * w * 4
		for x in range(rect.position.x, rect.position.x + rect.size.x, 6):
			var i := row + x * 4
			var r: int = data[i]
			var g: int = data[i + 1]
			var b: int = data[i + 2]
			if filt == FILTER_GROUND and not _is_ground(r, g, b):
				continue
			if filt == FILTER_GRASS and not _is_grass(r, g, b):
				continue
			if filt == FILTER_NEUTRAL and not _is_neutral(r, g, b):
				continue
			n += 1
			var dd := _dist(Vector3(float(r), float(g), float(b)), bases)
			sum_d += dd
			if dd > 26.0:
				over26 += 1
			if dd > 18.0:
				over18 += 1
			if dd > 12.0:
				over12 += 1
			if dd > worst_d:
				worst_d = dd
				worst_c = Vector3i(r, g, b)
	var nf := float(maxi(n, 1))
	note("       §3 envelope %-24s n=%d mean_dist=%.2f  >12:%.2f%%  >18:%.2f%%  >26:%.2f%%  worst rgb%s @%.1f"
			% [what, n, sum_d / nf, 100.0 * over12 / nf, 100.0 * over18 / nf,
			   100.0 * over26 / nf, worst_c, worst_d])
	check("§3 %s: variation stays inside the palette (>26/255 off-hue <= 0.5%%)" % what,
			100.0 * over26 / nf <= 0.5,
			"%.2f%% of %d px more than 26/255 off palette" % [100.0 * over26 / nf, n])


func _bases(anchors: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	if anchors.size() == 1:
		out.append(anchors[0])
		return out
	for ai in anchors.size():
		for bi in range(ai + 1, anchors.size()):
			var a: Vector3 = anchors[ai]
			var b: Vector3 = anchors[bi]
			for ti in 9:
				out.append(a.lerp(b, float(ti) / 8.0))
	return out


func _dist(c: Vector3, bases: PackedVector3Array) -> float:
	var best := 1e9
	for base in bases:
		var k: float = clampf(c.dot(base) / maxf(base.dot(base), 1e-6), 0.45, 1.28)
		var d := (c - base * k).length()
		if d < best:
			best = d
	return best


# =====================================================================
#  camera
# =====================================================================
func place(pos: Vector3, yaw_deg: float, pitch_deg: float) -> void:
	_player.velocity = Vector3.ZERO
	_player.global_position = pos
	_player.set_look(deg_to_rad(yaw_deg), deg_to_rad(pitch_deg))
	await frames(8)
	_player.velocity = Vector3.ZERO
	_player.global_position = pos
	_player.set_look(deg_to_rad(yaw_deg), deg_to_rad(pitch_deg))
	await frames(6)


## `eye` is where the CAMERA goes, not the feet.
func _lookat(eye: Vector3, target: Vector3) -> void:
	_player.velocity = Vector3.ZERO
	_player.global_position = eye - Vector3(0.0, Player.EYE_HEIGHT, 0.0)
	_player.look_at_point(target)
	await frames(8)
	_player.velocity = Vector3.ZERO
	_player.global_position = eye - Vector3(0.0, Player.EYE_HEIGHT, 0.0)
	_player.look_at_point(target)
	await frames(6)
