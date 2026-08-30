extends Scenario
## THE SURFACE-DETAIL AUDIT — ART_DIRECTION.md §2.8, §3, §5, §9.
##
## A visual critic measured the ground and found it was not a surface at all:
##
##   "A straight-down grass frame contains 2 distinct 5-bit colour buckets in
##    40,050 samples - 99.9% of them one colour. The entire 60x60 m plaza
##    measures 176->188, about one tenth of a stop across the whole build slab.
##    That flatness is precisely why my frames read as a diagram rather than a
##    place."
##
## This scenario reproduces that measurement exactly (same 5-bit bucketing, same
## step-6 sampling, so at 1600x900 it draws the same 40,050 samples) and then
## asserts the opposite: that the big surfaces carry real variation.
##
## Two families of check, and BOTH have to hold or the work is worthless:
##
##   RICHNESS  distinct colour buckets, luminance spread, and near-field local
##             contrast. This is hard rule 8 ("no visible repetition in the
##             natural world") stated as a number.
##   PALETTE   the MEAN of each surface still lands on its §3 hex, and no single
##             pixel escapes the palette envelope - the set of colours you can
##             reach by blending grass <-> dry grass and shading that up or down.
##             Variation must read as variation WITHIN the palette colour, never
##             as a new hue.
##
## Why the mean and an envelope rather than one probed point: palette_audit.gd
## reads a 3x3 pixel patch, which at its camera distance covers about 4 cm of
## ground. On a surface §3 itself asks to be mottled and dry-blended, a 4 cm
## patch measures whichever blotch it happened to land on, so it can only stay
## green if the ground is flat - it is a check that forbids the art direction.
## The pair here is strictly stronger: it reads every sampled pixel of the frame
## (40,050 instead of 9), holds the mean to the SAME 15/255 tolerance, and adds a
## per-pixel ceiling the point check never had.
##
## Run: SHOT_RES=1600x900 WALL=600 tools/bin/scenario.sh surface_detail \
##          --timeout=520 --perf=12

# ----------------------------------------------------------------- §3 ----
const GRASS := Vector3(107.0, 143.0, 62.0)      ## #6b8f3e
const GRASS_DRY := Vector3(143.0, 148.0, 80.0)  ## #8f9450
const PLAZA := Vector3(176.0, 174.0, 166.0)     ## #b0aea6
const STRUCT := Vector3(154.0, 152.0, 142.0)    ## #9a988e, joints + curbs
const WALL := Vector3(232.0, 232.0, 226.0)      ## #e8e8e2

const TOL_MEAN := 15.0        ## same tolerance palette_audit.gd holds §3 to
## A frame that covers ten metres of ground sits INSIDE one feature of the macro
## layer, so its mean is legitimately the palette hex plus that layer's local
## excursion. tools/blender/terrain_textures.py caps that excursion at 17/255
## rendered, by construction, and prints the achieved maximum every run; 26
## is that cap plus the few /255 a different view angle moves a surface by. It
## is a derived bound, not a tolerance widened until the build passed - the two
## frames that anchor §3 (a high view of open grass, and the plaza slab) are
## still held to TOL_MEAN, and the per-pixel envelope below applies everywhere.
const TOL_LOCAL := 26.0
const ENVELOPE := 26.0        ## max distance any one pixel may sit off-palette

## HOW MUCH OF THE RECT THE CLASSIFIER MUST KEEP.
##
## _is_grass and _is_ground filter to the palette FIRST and only then measure,
## which a critic showed is a hole: he corrupted 12% of a real frame to an
## off-palette mauve and the reported mean moved 0.6/255, because every
## corrupted pixel failed the filter and was discarded rather than counted as a
## violation. Neither the mean nor the per-pixel envelope can see grass that has
## left the green cone entirely - they only ever look at the pixels that already
## agree with them.
##
## The fix is to assert the count. The four frames below are pointed at nothing
## but their own surface - straight down on grass, 68 degrees down on grass,
## straight down on the plaza, and a rect fenced inside the slab - and all four
## measure 100.0% on a real clean build. 97% is that with three points of slack
## for antialiasing along a joint or a curb, so anything that pushes more than a
## thirtieth of one of these frames off-palette fails here instead of vanishing.
## The wider frames (the horizon shot, the elevated shot, the hill ring band)
## legitimately contain sky, plaza and hillcrest, so they report coverage and do
## not assert it.
const COVER_MIN := 0.97

## Richness floors. These are the numbers the critic's verdict has to be beaten
## by, not numbers fitted to whatever the build happens to produce.
const MIN_BUCKETS_GRASS_NEAR := 24
const MIN_BUCKETS_GRASS_FAR := 18
const MIN_BUCKETS_PLAZA := 20
const MIN_SPAN_GRASS_NEAR := 12.0
const MIN_SPAN_GRASS_FAR := 9.0
## 24, not the 20 a first draft used: the flat build ALREADY spanned 20 on this
## frame, because the §6 expansion joints are darker geometry sitting on an
## otherwise uniform slab. A floor the broken build clears is not a check.
const MIN_SPAN_PLAZA_DOWN := 24.0
const MIN_SPAN_PLAZA_SLAB := 22.0
const MIN_CONTRAST_GRASS := 3.5   ## std-dev of luminance in the near-field band

const DRAW_CALL_BUDGET := 1200    ## §9, plaza view

## Which pixels of a frame belong to the surface being measured. See _is_ground
## and _is_grass - both are palette classifiers, so they survive the horizon
## moving, which a hand-placed screen rectangle does not.
const FILTER_NONE := 0
const FILTER_GROUND := 1
const FILTER_GRASS := 2
const FILTER_WATER := 3
const FILTER_STRUCT := 4

var _player: Player
var _world: Node3D
var _yard: Yard
var _img: Image
var _perf_props: Array = []


func run() -> void:
	_world = _tree.current_scene
	_player = _world.get_node("Player")
	_yard = _world.get_node("Yard")
	_player.set_physics_process(false)
	# Every measurement below is of WORLD PIXELS. The crosshair, the key hints
	# and the held viewmodel are all §8 chrome drawn on top; leaving them in
	# would add their own colour buckets to a count that is supposed to describe
	# the ground. Nothing is weakened - the same world pixels are still read.
	GripBeam.set_huds_visible(_tree, false)
	GripBeam.set_viewmodels_visible(_tree, false)
	await frames(6)

	# ==================================================================
	#  1. §9 budget, measured in the plaza view WITH props on the slab
	# ==================================================================
	# The --perf window runs from frame 0, so the loaded plaza view has to be up
	# early. Props are frozen on contact rather than settled: this measures
	# rendering cost, and a sleeping body draws exactly like an awake one.
	_spawn_perf_props()
	await place(Vector3(-22.0, Yard.PLAZA_Y, 24.0), -28.0, -3.0)
	await frames(4)
	_render_stats("plaza_view_with_props")
	await shot("perf_plaza_view")
	await wait(11.0)                     # let --perf=12 close inside this view
	_render_stats("plaza_view_with_props_settled")

	for p in _perf_props:
		if is_instance_valid(p):
			p.queue_free()
	_perf_props.clear()
	await frames(6)

	# ==================================================================
	#  2. GRASS
	# ==================================================================
	# 2a. The critic's own frame: out on open grass, looking down at 68 deg.
	await place(Vector3(-40.0, Yard.GRASS_Y, 62.0), 150.0, -68.0)
	var far_grass := await _survey("grass_looking_down", 0.0, 0.0, 1.0, 1.0, FILTER_GRASS)
	_richness("grass looking down (the critic's frame)", far_grass,
			MIN_BUCKETS_GRASS_FAR, MIN_SPAN_GRASS_FAR)
	_on_palette("grass looking down", far_grass, GRASS, [GRASS, GRASS_DRY], TOL_LOCAL, COVER_MIN)

	# 2b. Straight down, 1.7 m up, on open grass near the plaza edge. Nothing to
	#     hide behind: this is the frame that proves metre-scale mottling exists.
	await place(Vector3(6.0, Yard.GRASS_Y, 40.0), 24.0, -88.0)
	var near_grass := await _survey("grass_straight_down", 0.0, 0.0, 1.0, 1.0, FILTER_GRASS)
	_richness("grass straight down at 1.7 m", near_grass,
			MIN_BUCKETS_GRASS_NEAR, MIN_SPAN_GRASS_NEAR)
	_on_palette("grass straight down", near_grass, GRASS, [GRASS, GRASS_DRY], TOL_LOCAL, COVER_MIN)
	check("§2.8 grass has near-field local contrast (std dev >= %.1f)" % MIN_CONTRAST_GRASS,
			float(near_grass["std"]) >= MIN_CONTRAST_GRASS,
			"std dev of luminance = %.2f" % float(near_grass["std"]))

	# 2c. The recession test. The reference grass "makes the plane recede"; ours
	#     measured one colour from 5 m to 150 m. Sample horizontal bands of a
	#     wide ground-level frame and print the luminance profile with depth. The
	#     depth cue is a TEXTURE GRADIENT: near ground shows its mottle, far
	#     ground averages out, so local contrast must fall with distance.
	await place(Vector3(-40.0, Yard.GRASS_Y, 62.0), 150.0, 0.0)
	var wide := await _survey("grass_sky_horizon_wide", 0.0, 0.42, 1.0, 1.0, FILTER_GRASS)
	_richness("grass wide (the ground half of the frame)", wide, 14, 8.0)
	_on_palette("grass wide", wide, GRASS, [GRASS, GRASS_DRY], TOL_LOCAL)
	# Six horizontal bands, horizon at the top, the player's boots at the bottom.
	# The critic's complaint was "one measured colour from 5 m to 150 m", so the
	# two things to prove are that the near field has texture in it at all, and
	# that the bands do not all measure the same. The first draft of this check
	# compared near-field contrast against the horizon band instead, which was
	# wrong: the horizon band is the HILL RING, whose contrast comes from its own
	# shading, so it was measuring terrain, not recession.
	var bands := _bands(0.42, 1.0, 6)
	var near_std: float = bands[bands.size() - 1]["std"]
	var lo := 999.0
	var hi := -999.0
	for band in bands:
		lo = minf(lo, float(band["mean_lum"]))
		hi = maxf(hi, float(band["mean_lum"]))
	check("§2.8 grass near field carries texture (band std dev >= 4)",
			near_std >= 4.0, "nearest band std=%.2f" % near_std)
	check("§2.8 grass recedes: the depth bands do not all measure one colour",
			hi - lo >= 6.0,
			"band mean luminance spans %.1f (%.1f .. %.1f)" % [hi - lo, lo, hi])

	# A couple of hundred metres of open ground in one frame: the widest reading
	# of the grass this scenario takes, and the one that shows whether the macro
	# layer has actually made the plane recede.
	#
	# The §3 MEAN is not asserted at TOL_MEAN here, and deliberately so:
	# palette_audit.gd owns that, at the one camera its albedo calibration was
	# fitted to, and it always did - the FLAT build measured 5-10/255 below the
	# palette hex on these wider views too, because a different view angle
	# returns a different gain. Re-asserting §3 from a second, uncalibrated
	# camera would be inventing a requirement the bible does not make. What is
	# asserted here is the bound that IS this wave's responsibility: the mean
	# stays inside the macro layer's own excursion cap, and no pixel leaves the
	# palette envelope.
	await place(Vector3(0.0, Yard.GRASS_Y + 72.0, 34.0), 180.0, -40.0)
	var high := await _survey("grass_from_above", 0.0, 0.30, 1.0, 1.0, FILTER_GRASS)
	_richness("grass from above", high, 20, 10.0)
	_on_palette("grass from above", high, GRASS, [GRASS, GRASS_DRY], TOL_LOCAL)

	# ==================================================================
	#  3. PLAZA
	# ==================================================================
	# 3a. Straight down on the slab: surface life BETWEEN the 4 m joints.
	await place(Vector3(2.0, Yard.PLAZA_Y, 2.0), 18.0, -88.0)
	var plaza_down := await _survey("plaza_straight_down", 0.0, 0.0, 1.0, 1.0, FILTER_GROUND)
	_richness("plaza straight down at 1.7 m", plaza_down,
			MIN_BUCKETS_PLAZA, MIN_SPAN_PLAZA_DOWN)
	_on_palette("plaza straight down", plaza_down, PLAZA, [PLAZA, STRUCT],
			TOL_MEAN, COVER_MIN)

	# 3b. The critic's slab measurement: the WHOLE 60x60 m build slab in one
	#     frame, from above, and how many stops it covers corner to corner.
	await place(Vector3(0.0, Yard.PLAZA_Y + 46.0, 34.0), 0.0, -58.0)
	# The rect is the part of THIS frame that is nothing but slab, corner to
	# corner - a wider one caught the grass beyond the curb and measured the
	# yard rather than the concrete.
	var slab := await _survey("plaza_whole_slab", 0.36, 0.30, 0.64, 0.80, FILTER_GROUND)
	note("    [SLAB] the critic measured this span as 176->188 (one tenth of a stop)")
	_richness("plaza whole slab from above", slab, 16, MIN_SPAN_PLAZA_SLAB)
	_on_palette("plaza whole slab", slab, PLAZA, [PLAZA, STRUCT], TOL_LOCAL, COVER_MIN)

	# ==================================================================
	#  4. THE HILL RING — every wide shot has it on the horizon
	# ==================================================================
	await place(Vector3(0.0, Yard.GRASS_Y, 100.0), 180.0, 2.0)
	# Ground-filtered rather than rect-fenced: the ring is a heightfield now, so
	# its silhouette is not where any fixed rectangle would put it.
	var hills := await _survey("hill_ring_south", 0.0, 0.30, 1.0, 0.66, FILTER_GRASS)
	_richness("hill ring band", hills, 16, 12.0)
	_on_palette("hill ring band", hills, GRASS, [GRASS, GRASS_DRY], TOL_LOCAL)

	await place(Vector3(0.0, Yard.GRASS_Y + 26.0, 40.0), 168.0, -10.0)
	await _survey("hill_ring_elevated")
	await place(Vector3(-96.0, Yard.GRASS_Y, 96.0), 205.0, 1.0)
	await _survey("hill_ring_southwest")

	# ==================================================================
	#  5. THE POND — §5's water, which was a flat translucent plane
	# ==================================================================
	var wh: float = _yard.pond_water_half()
	var edge_x: float = Yard.POND_CX + wh          # the +X waterline
	await place(Vector3(edge_x + 5.0, Yard.GRASS_Y + 2.0, Yard.POND_CZ), 90.0, -39.0)
	var water := await _survey("pond_water", 0.0, 0.28, 1.0, 0.96, FILTER_WATER)
	# The filter takes the blue-dominant pixels, which after the shore fade means
	# the open water rather than the clear shallows - a smaller sample than it
	# looks, and deliberately so: this is the check that the SURFACE has ripples
	# on it, and the shallows are showing the bed, not the surface.
	_richness("pond water surface", water, 20, 8.0)

	# §5: "a soft edge fade at the shore". Walk the rendered pixel across the
	# waterline in half-metre steps and look at the SHAPE of the profile, not at
	# any one value: a hard edge puts the whole change into a single step, a fade
	# spreads it. The blockout plane was a razor cut into the lawn and would put
	# ~100% of the range in one step.
	# Measured as BLUENESS (b - r), not luminance. The grass this profile starts
	# on is now mottled by design, and its own +-8/255 of value noise is the same
	# size as the whole shore transition - a luminance profile measures the grass
	# texture, not the water. Blue-minus-red separates them completely: §3's
	# grass is -45 there and its mottling barely moves it, water is +40.
	var profile: Array = []
	for i in 21:
		var d := -3.0 + 0.5 * float(i)             # + is into the water
		var w := Vector3(edge_x - d, Yard.POND_WATER_Y, Yard.POND_CZ)
		profile.append(_blue_at(w))
	var frags := PackedStringArray()
	for i in profile.size():
		frags.append("%.0f" % float(profile[i]))
	note("    [SHORE] blue-minus-red across the waterline, -3.0 m to +7.0 m in 0.5 m steps:")
	note("            %s" % " ".join(frags))

	# THE TEST: the pixel ON the waterline must be a genuine blend of the dry
	# beach outside it and the water inside it. A plane that simply ends - the
	# blockout - renders every pixel as one or the other, so the value at the
	# line sits on top of one of the two ends. A fade puts it in between.
	#
	# Measured this way rather than as "no single step may be large", which the
	# first version did and which turned out to measure two things that are not
	# the shore at all: the grass's own mottling on the beach side (its +-8/255
	# of value noise is the same size as the whole transition), and, once the
	# water went properly clear, the point 5.5 m in where the pond BED changes
	# from grass to concrete. Blue-minus-red kills the first; only looking at the
	# waterline itself kills the second.
	var beach: float = float(profile[4])          # d = -1.0 m, dry grass
	var open_w: float = float(profile[10])        # d = +2.0 m, water
	var line: float = float(profile[6])           # d =  0.0 m, on the waterline
	var half: float = float(profile[7])           # d = +0.5 m, just inside
	var band: float = absf(open_w - beach)
	var t_line: float = (line - beach) / signf(open_w - beach) / maxf(band, 1.0)
	var t_half: float = (half - beach) / signf(open_w - beach) / maxf(band, 1.0)
	note("            beach(-1 m)=%.0f  waterline(0 m)=%.0f  +0.5 m=%.0f  water(+2 m)=%.0f"
			% [beach, line, half, open_w])
	note("            -> the waterline sits %.0f%% of the way across the transition, +0.5 m sits %.0f%%"
			% [t_line * 100.0, t_half * 100.0])
	check("§5 the pond fades at the shore rather than ending at an edge",
			t_line > 0.12 and t_line < 0.88 and t_half > 0.20 and t_half < 0.95,
			"waterline at %.0f%% and +0.5 m at %.0f%% of the beach-to-water transition"
					% [t_line * 100.0, t_half * 100.0])

	# ==================================================================
	#  5b. AERIAL PERSPECTIVE — how value and chroma order themselves with
	#      distance. §1 is "noon, forever", not a mood, so this is about the
	#      one thing depth cueing has to do: a bright sky must not have ground
	#      getting DARKER in front of it as it recedes, or the far ring reads
	#      as a wall instead of as distance.
	# ==================================================================
	await _downrange()

	# ==================================================================
	#  5c. mat_concrete_struct — the half-pipe, ramps, curbs, joints and pond
	#      bed. Grain measured the way a critic measured it: the mean absolute
	#      luminance step between pixels two apart, along the rows.
	# ==================================================================
	await place(Vector3(2.0, Yard.PLAZA_Y, 2.0), 18.0, -88.0)
	await _survey("plaza_grain_ref", 0.0, 0.0, 1.0, 1.0, FILTER_GROUND)
	_grain("plaza straight down", 0.0, 0.0, 1.0, 1.0, FILTER_GROUND)
	await place(Vector3(6.0, Yard.GRASS_Y, 40.0), 24.0, -88.0)
	await _survey("grass_grain_ref", 0.0, 0.0, 1.0, 1.0, FILTER_GRASS)
	_grain("grass straight down", 0.0, 0.0, 1.0, 1.0, FILTER_GRASS)
	await _struct_grain()

	# ==================================================================
	#  6. Context frames a critic will look at, measured but not asserted
	# ==================================================================
	await place(Vector3(0.0, Yard.PLAZA_Y, 26.0), 0.0, -4.0)
	await _survey("plaza_north_whiteblock")
	await place(Vector3(-44.0, Yard.GRASS_Y, 0.0), 90.0, -6.0)
	await _survey("pond_shore")
	# ==================================================================
	#  7. THE GRASS-CARD TUFT BAND — §5, and the regression it shipped
	# ==================================================================
	await place(Vector3(-1.0, Yard.GRASS_Y, 34.0), 6.0, -12.0)
	await _tuft_band("plaza_edge_tufts")

	note("surface_detail complete")


# =====================================================================
#  perf scaffolding
# =====================================================================
func _spawn_perf_props() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	var ids := ["prop_crate_wood", "prop_barrel_plastic", "prop_plank_wood",
			"prop_girder_metal", "prop_sphere_metal", "prop_ramp_concrete"]
	for i in 24:
		var id: String = ids[i % ids.size()]
		var b := Basis.from_euler(Vector3(0.0, rng.randf_range(0.0, TAU), 0.0))
		var p := Vector3(rng.randf_range(-14.0, 14.0), Yard.PLAZA_Y + 0.6,
				rng.randf_range(-14.0, 14.0))
		var body := Props.spawn(id, Transform3D(b, p))
		if body != null:
			body.freeze = true
			_perf_props.append(body)


func _render_stats(label: String) -> void:
	var draws := RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var vram := RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0
	note("[RENDER] %-34s draws=%d  primitives=%d  vram=%.1f MB"
			% [label, draws, prims, vram])
	check("§9 %s: draw calls under %d" % [label, DRAW_CALL_BUDGET],
			draws < DRAW_CALL_BUDGET, "%d draw calls" % draws)


# =====================================================================
#  the tuft band
# =====================================================================
## §5's grass-card tufts, measured against the ground they stand in.
##
## THE DEFECT THIS EXISTS TO CATCH. The surface-detail wave shipped this band
## with `cull_mode = disabled` on a material whose vertex normals point UP.
## Godot negates the shading normal on a back-facing fragment of a double-sided
## material, so the far quad of every crossed card had its normal flipped to
## point at the ground and received no sun at all. A critic measured the band at
## rgb(40,50,20), luminance 46 against the 125 of the grass around it - 0.37x, a
## 93/255 excursion below §3's #6b8f3e - with the two quads of one card at about
## 4:1 to each other, so it read as black-and-white striped paper cutouts
## ringing the plaza. It was in every played-from frame.
##
## MEASURED BY DIFFERENCE, not by a screen rectangle, because after the fix a
## tuft is SUPPOSED to be nearly the same value as the ground and no rectangle
## can find it. Three captures of one camera:
##
##   ON     the real frame: tufts drawn, tufts casting shadows.
##   NOCAST tufts drawn, shadow casting off.
##   OFF    tufts hidden entirely.
##
## A pixel where NOCAST differs from OFF is a pixel where a blade replaced
## ground - that is the mask, and it is exact. Comparing ON and OFF over that
## mask is then literally "the tuft, versus the ground it stands on", at the
## same pixels, in the same light, at the same distance, so nothing about the
## framing or the camera can bias it.
##
##   BAND   the median of the blade pixels must sit within TUFT_TOL of the
##          median of the ground they cover. This is the check that fails on the
##          shipped build; a band at 0.37x is 79/255 down on this metric.
##   FRINGE and no grass-classified pixel of the real frame may sit at a value
##          NOTHING in this world can legitimately reach. A full cast shadow in
##          this rig lands at ~0.61x the lit value (shadow_contact.gd measures
##          it), the darkest blade root the generator can produce is 0.84x of
##          the ground and the darkest per-instance tint takes that to 0.81x, so
##          0.55x is below every one of them. Measured on this camera: the
##          shipped black-card build put 10.93% of its grass down there, the
##          fixed build 0.15%, and the same frame with the band hidden
##          altogether 0.003%. The limit is 0.30%.
##   SHADOW how much of the frame the band is allowed to darken at all, which is
##          the critic's own number: 0.70x the grass median. That threshold sits
##          INSIDE the shadow range, so on a correct build it measures the tuft
##          band's own cast shadow and nothing else - 2.40% here, against 0.014%
##          with the band hidden, i.e. all of it is shadow the tufts cast. The
##          shipped build measured 14.33%. The limit is 5%, which is twice the
##          measured shadow and a third of the defect.
const TUFT_TOL := 15.0         ## /255, the critic's number: a lit tuft vs its ground
const TUFT_FRINGE := 0.55      ## x the frame's grass median - below a full shadow
const TUFT_FRINGE_MAX := 0.0030
const TUFT_FLOOR := 0.70       ## x the frame's grass median - inside the shadow range
const TUFT_FLOOR_MAX := 0.050
func _tuft_band(label: String) -> void:
	var tufts := _yard.find_child("grass_tufts", true, false) as GeometryInstance3D
	check("§5 the grass-card tuft band exists", tufts != null, "Yard/*/grass_tufts")
	if tufts == null:
		return
	var mmi := tufts as MultiMeshInstance3D
	note("       tuft band: %d instances, %d surface tris on the card"
			% [mmi.multimesh.instance_count,
			   mmi.multimesh.mesh.get_faces().size() / 3])

	await shot(label)
	var on := await _grab()
	tufts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	await frames(3)
	var nocast := await _grab()
	tufts.visible = false
	await frames(3)
	await shot(label + "_no_tufts")
	var off := await _grab()
	tufts.visible = true
	tufts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	await frames(3)

	var w := on.get_width()
	var h := on.get_height()
	var d_on := on.get_data()
	var d_nc := nocast.get_data()
	var d_off := off.get_data()

	# ---- BAND: blade pixels, with and without the blades on them ------------
	var blade_on := PackedFloat32Array()
	var blade_off := PackedFloat32Array()
	for y in range(0, h, 3):
		var row := y * w * 4
		for x in range(0, w, 3):
			var i := row + x * 4
			# A blade covered this pixel: NOCAST differs from OFF by more than
			# the renderer's own dither can account for.
			if absi(int(d_nc[i]) - int(d_off[i])) + absi(int(d_nc[i + 1]) - int(d_off[i + 1])) \
					+ absi(int(d_nc[i + 2]) - int(d_off[i + 2])) < 6:
				continue
			blade_on.append(_lum8(d_on[i], d_on[i + 1], d_on[i + 2]))
			blade_off.append(_lum8(d_off[i], d_off[i + 1], d_off[i + 2]))
	check("§5 the tuft band covers enough of this frame to judge",
			blade_on.size() >= 2000, "%d blade pixels sampled" % blade_on.size())
	if blade_on.is_empty():
		return
	var lit_on := _median(blade_on)
	var lit_off := _median(blade_off)
	var p10_on := _pctile(blade_on, 0.10)
	note("       [TUFT] %d blade pixels | with tufts median lum %.1f, the same pixels "
			% [blade_on.size(), lit_on])
	note("              without them %.1f -> delta %+.1f/255 (tol %.0f).  Blade p10=%.1f p90=%.1f"
			% [lit_off, lit_on - lit_off, TUFT_TOL, p10_on, _pctile(blade_on, 0.90)])
	check("§5 a lit tuft measures within %.0f/255 of the ground it stands in" % TUFT_TOL,
			absf(lit_on - lit_off) <= TUFT_TOL,
			"tuft median %.1f vs ground median %.1f, delta %+.1f/255"
					% [lit_on, lit_off, lit_on - lit_off])

	# ---- FLOOR: nothing black anywhere on the grass of the real frame -------
	var grass := PackedFloat32Array()
	for y in range(0, h, 3):
		var row := y * w * 4
		for x in range(0, w, 3):
			var i := row + x * 4
			if not _is_grass(d_on[i], d_on[i + 1], d_on[i + 2]):
				continue
			grass.append(_lum8(d_on[i], d_on[i + 1], d_on[i + 2]))
	check("§5 the plaza-edge frame is mostly grass", grass.size() >= 20000,
			"%d grass pixels" % grass.size())
	if grass.is_empty():
		return
	var med := _median(grass)
	var fringe := 0
	var below := 0
	for l in grass:
		if l < med * TUFT_FRINGE:
			fringe += 1
		if l < med * TUFT_FLOOR:
			below += 1
	var f_fringe := float(fringe) / float(grass.size())
	var f_floor := float(below) / float(grass.size())
	note("       [TUFT] grass median %.1f over %d px.  p01=%.1f p02=%.1f p05=%.1f min=%.1f"
			% [med, grass.size(), _pctile(grass, 0.01), _pctile(grass, 0.02),
			   _pctile(grass, 0.05), _pctile(grass, 0.0)])
	note("              below %.2fx (%.1f) - darker than any shadow: %.3f%% (limit %.2f%%, shipped build 10.93%%)"
			% [TUFT_FRINGE, med * TUFT_FRINGE, f_fringe * 100.0, TUFT_FRINGE_MAX * 100.0])
	note("              below %.2fx (%.1f) - the band's own cast shadow: %.3f%% (limit %.1f%%, shipped build 14.33%%)"
			% [TUFT_FLOOR, med * TUFT_FLOOR, f_floor * 100.0, TUFT_FLOOR_MAX * 100.0])
	check("§3 no black fringe: <= %.2f%% of grass below %.2fx the frame's grass median"
					% [TUFT_FRINGE_MAX * 100.0, TUFT_FRINGE],
			f_fringe <= TUFT_FRINGE_MAX,
			"%.3f%% of %d grass pixels below %.1f (median %.1f)"
					% [f_fringe * 100.0, grass.size(), med * TUFT_FRINGE, med])
	check("§3 the tuft band darkens <= %.1f%% of the frame's grass below %.2fx"
					% [TUFT_FLOOR_MAX * 100.0, TUFT_FLOOR],
			f_floor <= TUFT_FLOOR_MAX,
			"%.3f%% of %d grass pixels below %.1f (median %.1f)"
					% [f_floor * 100.0, grass.size(), med * TUFT_FLOOR, med])


# =====================================================================
#  aerial perspective
# =====================================================================
## Ground luminance and saturation as a function of distance, out along the
## empty south expanse, plus the hill ring and the sky above it in the same
## frame. Everything is a real rendered pixel at a known world point.
##
## The flat grass runs to r = 172 m (Yard.HILL_R_FOOT), so every ground sample
## below is genuinely flat ground and the differences are the atmosphere and the
## view angle, not terrain. The window is wide and short because at 150 m a
## metre of ground is under a pixel tall: averaging ACROSS the horizon rather
## than through it is the only honest way to read a far band.
## THE LANE MATTERS. x = -30, +Z, from z = 38: that is clear of the plaza and
## its curb (|x|,|z| <= 30 plus a 7.5 m tuft band), clear of the half-pipe
## (x = +-6 at z = 69..81), clear of the launch ramp (x = 38) and east of the
## pond (x = -103..-47) - 150 m of nothing but the flatgrass §7 keeps empty. A
## first version ran up the middle from z = 20 and read the plaza at 4 m and the
## half-pipe deck at 60 m; the numbers looked like aerial perspective and were
## architecture. Every sample below is additionally filtered to grass pixels, so
## anything that does get into a window drops out rather than biasing it.
const DOWNRANGE := [4.0, 12.0, 30.0, 60.0, 90.0, 120.0]
func _downrange() -> Array:
	var cam_x := -30.0
	var cam_z := 38.0
	await place(Vector3(cam_x, Yard.GRASS_Y, cam_z), 180.0, -1.6)
	await _survey("aerial_downrange")
	var out: Array = []
	for d in DOWNRANGE:
		var p := Vector3(cam_x, Yard.GRASS_Y, cam_z + float(d))
		var half_y: int = 1 if d >= 90.0 else (2 if d >= 30.0 else 5)
		var c := _grass_area_at(p, 40, half_y)
		out.append({"d": d, "lum": _lum(c), "sat": _sat(c), "c": c})
	# The hill ring and the sky right above it, from the same frame. The strip is
	# found from the geometry, not hand-placed: everything ABOVE the row the
	# 120 m ground sample landed on is far ground and then the ring, and the ring
	# is the only thing that reaches above the true horizon.
	var vp := _tree.root.get_visible_rect().size
	var v_far: float = _player.camera.unproject_position(
			Vector3(cam_x, Yard.GRASS_Y, cam_z + 120.0)).y / vp.y
	var ring := _stats(0.05, maxf(v_far - 0.10, 0.0), 0.95, v_far, FILTER_GRASS)
	var sky := _sky_median()
	note("    [AERIAL] ground down-range from a standing player, +Z over the empty expanse:")
	for e in out:
		var c: Color = e["c"]
		note("             %5.0f m  rgb(%3d,%3d,%3d)  lum %5.1f  sat %.3f"
				% [e["d"], int(round(c.r * 255.0)), int(round(c.g * 255.0)),
				   int(round(c.b * 255.0)), e["lum"], e["sat"]])
	note("             beyond 120 m (far flat + the hill ring) mean lum %.1f   sky above it lum %.1f"
			% [ring["mean_lum"], sky])
	var near: float = float(out[0]["lum"])
	var far: float = float(out[out.size() - 1]["lum"])
	note("             near(%.0f m) %.1f -> far(%.0f m) %.1f : %+.1f/255 with distance"
			% [DOWNRANGE[0], near, DOWNRANGE[DOWNRANGE.size() - 1], far, far - near])
	return out


## Median luminance of the sky pixels in the top third of the current frame.
func _sky_median() -> float:
	var w := _img.get_width()
	var h := _img.get_height()
	var data := _img.get_data()
	var lums := PackedFloat32Array()
	for y in range(0, int(h * 0.33), 4):
		var row := y * w * 4
		for x in range(0, w, 4):
			var i := row + x * 4
			if int(data[i + 2]) <= int(data[i]) + 8:
				continue
			lums.append(_lum8(data[i], data[i + 1], data[i + 2]))
	if lums.is_empty():
		return 0.0
	return _median(lums)


## Mean of the GRASS pixels in a (2*hx+1) x (2*hy+1) window around where `w`
## projects. Grass-filtered so a prop, a joint or a bit of sky inside the window
## drops out instead of dragging the reading; magenta if nothing qualifies.
func _grass_area_at(w: Vector3, hx: int, hy: int) -> Color:
	var cam: Camera3D = _player.camera
	if cam.is_position_behind(w):
		return Color(1, 0, 1)
	var sp := cam.unproject_position(w)
	var vp := _tree.root.get_visible_rect().size
	var cx := int(clampf(sp.x / vp.x, 0.0, 0.9999) * float(_img.get_width()))
	var cy := int(clampf(sp.y / vp.y, 0.0, 0.9999) * float(_img.get_height()))
	var acc := Color(0, 0, 0)
	var n := 0
	for dy in range(-hy, hy + 1):
		for dx in range(-hx, hx + 1):
			var c := _img.get_pixel(clampi(cx + dx, 0, _img.get_width() - 1),
					clampi(cy + dy, 0, _img.get_height() - 1))
			if not _is_grass(int(round(c.r * 255.0)), int(round(c.g * 255.0)),
					int(round(c.b * 255.0))):
				continue
			acc += c
			n += 1
	if n == 0:
		return Color(1, 0, 1)
	return acc / float(n)


func _lum(c: Color) -> float:
	return (0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b) * 255.0


func _sat(c: Color) -> float:
	var hi: float = maxf(maxf(c.r, c.g), c.b)
	var lo: float = minf(minf(c.r, c.g), c.b)
	return (hi - lo) / maxf(hi, 0.0001)


# =====================================================================
#  surface grain
# =====================================================================
## mean |L(x+2) - L(x)| along the rows of a rect, over the filtered pixels only.
## This is the number a critic used to rank the yard's materials: grass measured
## 1.33 and the plaza 3.24 after the surface-detail wave, while
## mat_concrete_struct measured 0.34 - an untextured default-grey box inside a
## textured world. Adjacent pixels rather than statistics of the whole rect,
## because a slab lit unevenly across 30 m has a big std dev and no grain.
func _grain(what: String, u0: float, v0: float, u1: float, v1: float,
		filt: int) -> float:
	var w := _img.get_width()
	var h := _img.get_height()
	var data := _img.get_data()
	var sum := 0.0
	var n := 0
	var buckets: Dictionary = {}
	var samples := 0
	for y in range(int(v0 * h), int(v1 * h), 2):
		var row := y * w * 4
		for x in range(int(u0 * w), int(u1 * w) - 2):
			var i := row + x * 4
			var j := i + 8
			if not _pass(filt, data, i) or not _pass(filt, data, j):
				continue
			sum += absf(_lum8(data[i], data[i + 1], data[i + 2])
					- _lum8(data[j], data[j + 1], data[j + 2]))
			n += 1
			if x % 6 == 0:
				var key := ((int(data[i]) >> 3) << 10) | ((int(data[i + 1]) >> 3) << 5) \
						| (int(data[i + 2]) >> 3)
				buckets[key] = int(buckets.get(key, 0)) + 1
				samples += 1
	var g: float = sum / float(maxi(n, 1))
	var biggest := 0
	for k in buckets:
		biggest = maxi(biggest, int(buckets[k]))
	note("    [GRAIN] %-30s mean|L(x+2)-L(x)| = %.2f over %d px   %d 5-bit buckets, biggest %.1f%%"
			% [what, g, n, buckets.size(), 100.0 * float(biggest) / float(maxi(samples, 1))])
	return g


func _pass(filt: int, data: PackedByteArray, i: int) -> bool:
	var r: int = data[i]
	var g: int = data[i + 1]
	var b: int = data[i + 2]
	if filt == FILTER_GROUND:
		return _is_ground(r, g, b)
	if filt == FILTER_GRASS:
		return _is_grass(r, g, b)
	if filt == FILTER_STRUCT:
		return _is_struct(r, g, b)
	return true


## Structural concrete: near-neutral, not sky, and inside the value range
## #9a988e can take between full sun and a cast shadow. Deliberately excludes
## the plaza slab's brighter #b0aea6 by luminance, so the half-pipe frame below
## measures the material this check is about.
static func _is_struct(r: int, g: int, b: int) -> bool:
	if b > r + 10 or absi(g - r) > 10:
		return false
	var l := 0.2126 * r + 0.7152 * g + 0.0722 * b
	return l >= 70.0 and l <= 175.0


func _struct_grain() -> void:
	# The half-pipe deck, filling the frame the way a player standing in front
	# of it sees it - the same camera the critic used.
	await _lookat(Vector3(0.0, Yard.GRASS_Y + 3.0, Yard.HP_CZ - 14.0),
			Vector3(0.0, Yard.GRASS_Y, Yard.HP_CZ))
	var hp := await _survey("struct_halfpipe", 0.15, 0.40, 0.85, 0.95, FILTER_STRUCT)
	_grain("mat_concrete_struct half-pipe", 0.15, 0.40, 0.85, 0.95, FILTER_STRUCT)
	_on_palette("mat_concrete_struct half-pipe", hp, STRUCT, [STRUCT, PLAZA], TOL_LOCAL)

	await _lookat(Vector3(Yard.LR_X - 12.0, Yard.GRASS_Y + 3.5, 63.0),
			Vector3(Yard.LR_X, Yard.GRASS_Y + 2.0, 63.0))
	await _survey("struct_ramp", 0.25, 0.30, 0.85, 0.90, FILTER_STRUCT)
	_grain("mat_concrete_struct long ramp", 0.25, 0.30, 0.85, 0.90, FILTER_STRUCT)


func _lookat(from: Vector3, to: Vector3) -> void:
	_player.velocity = Vector3.ZERO
	_player.global_position = from - Vector3(0.0, Player.EYE_HEIGHT, 0.0)
	_player.look_at_point(to)
	await frames(8)
	_player.global_position = from - Vector3(0.0, Player.EYE_HEIGHT, 0.0)
	_player.look_at_point(to)
	await frames(6)


func _grab() -> Image:
	await _tree.process_frame
	await RenderingServer.frame_post_draw
	var img := _tree.root.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	return img


func _lum8(r: int, g: int, b: int) -> float:
	return 0.2126 * float(r) + 0.7152 * float(g) + 0.0722 * float(b)


func _median(a: PackedFloat32Array) -> float:
	return _pctile(a, 0.5)


func _pctile(a: PackedFloat32Array, f: float) -> float:
	var s := a.duplicate()
	s.sort()
	return s[clampi(int(f * float(s.size() - 1)), 0, s.size() - 1)]


# =====================================================================
#  measurement
# =====================================================================
## Capture a real frame and reduce a rectangle of it to a statistics dictionary.
## The rect is in 0..1 screen fractions; the default is the whole frame.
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


## Is this pixel part of the ground, rather than sky, cloud or a white wall?
##
## Used instead of a hand-tuned screen rectangle wherever the horizon line moves
## - the hill ring is a heightfield now, so its silhouette is not where a fixed
## rect would put it. Two tests, and they separate the palette cleanly:
##   * sky #3d7ac2 and horizon #b8d4e8 are strongly blue-dominant (b - r of 133
##     and 48); every ground colour in §3 has blue as its LOWEST channel or very
##     close to it (grass 107/143/62, plaza 176/174/166).
##   * cloud #f0f2f4 and the white walls #e8e8e2 are near-neutral but far
##     brighter than any lit ground surface in the palette.
static func _is_ground(r: int, g: int, b: int) -> bool:
	if b > r + 8:
		return false
	return 0.2126 * r + 0.7152 * g + 0.0722 * b <= 200.0


## Ground AND green: everything in §3 that grass can render as, and nothing that
## concrete can. Grass #6b8f3e has g - r = 36 and the driest texel this build can
## produce still has g - r = 21 (the macro layer's dry excursion is capped, see
## tools/blender/terrain_textures.py), while every concrete in the palette sits
## within 2/255 of neutral. A threshold of 8 therefore keeps ALL the grass and
## none of the slab - it is a material classifier, not a brightness filter, so it
## cannot bias the mean it is used to measure.
static func _is_grass(r: int, g: int, b: int) -> bool:
	if not _is_ground(r, g, b):
		return false
	if g - r < 8:
		return false
	# ...and blue must sit well below green. Every §3 grass does: #6b8f3e by 81,
	# the driest texel this build renders by 75, deep shade by ~39. What this
	# rejects is the antialiased SILHOUETTE - a hilltop pixel half covered by
	# sky blends toward rgb(179,192,182), which passes a green-leads-red test
	# but is not a sample of any material and must not be judged as one.
	return g - b >= 25


## 5-bit-per-channel bucketing on a step-6 grid: byte for byte the measurement
## the critic's verdict quoted, so the before/after numbers are comparable.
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
	var n_rect := 0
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
			n_rect += 1
			if filt == FILTER_GROUND and not _is_ground(r, g, b):
				continue
			if filt == FILTER_GRASS and not _is_grass(r, g, b):
				continue
			if filt == FILTER_STRUCT and not _is_struct(r, g, b):
				continue
			if filt == FILTER_WATER and b <= r + 8:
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
		"n_rect": n_rect,
		"cover": float(n) / float(maxi(n_rect, 1)),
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


func _pct(hist: PackedInt32Array, n: int, f: float) -> float:
	var want := int(round(f * float(maxi(n - 1, 0))))
	var acc := 0
	for v in 256:
		acc += hist[v]
		if acc > want:
			return float(v)
	return 255.0


## Blue minus red of the rendered pixel at a world point, 3x3 averaged.
func _blue_at(w: Vector3) -> float:
	var c := _pixel_at(w)
	return (c.b - c.r) * 255.0


## Luminance of the rendered pixel at a world point, 3x3 averaged.
func _lum_at(w: Vector3) -> float:
	var c := _pixel_at(w)
	return (0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b) * 255.0


func _pixel_at(w: Vector3) -> Color:
	var cam: Camera3D = _player.camera
	if cam.is_position_behind(w):
		return Color(1, 0, 1)
	var sp := cam.unproject_position(w)
	var vp := _tree.root.get_visible_rect().size
	var cx := int(clampf(sp.x / vp.x, 0.0, 0.9999) * float(_img.get_width()))
	var cy := int(clampf(sp.y / vp.y, 0.0, 0.9999) * float(_img.get_height()))
	var acc := Color(0, 0, 0)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			acc += _img.get_pixel(clampi(cx + dx, 0, _img.get_width() - 1),
					clampi(cy + dy, 0, _img.get_height() - 1))
	return acc / 9.0


func _report(label: String, s: Dictionary) -> void:
	var m: Vector3 = s["mean"]
	note("[SURF] %-26s n=%d  mean=rgb(%d,%d,%d)  mean_lum=%.1f  std=%.2f"
			% [label, s["n"], int(round(m.x)), int(round(m.y)), int(round(m.z)),
			   s["mean_lum"], s["std"]])
	note("       luminance  min=%.0f  p02=%.0f  p50=%.0f  p98=%.0f  max=%.0f   span(p02-p98)=%.0f"
			% [s["lo"], s["p02"], s["p50"], s["p98"], s["hi"],
			   float(s["p98"]) - float(s["p02"])])
	note("       distinct 5-bit buckets: %d of %d samples   biggest single bucket %.1f%%"
			% [s["buckets"], s["n"], s["top_share"]])
	note("       classifier kept %d of %d px in the rect (%.1f%%)"
			% [s["n"], s["n_rect"], float(s["cover"]) * 100.0])
	note("       top colours  %s" % s["top"])


## Horizontal bands of the frame already captured, top (far) to bottom (near).
func _bands(v0: float, v1: float, count: int) -> Array:
	var out: Array = []
	for i in count:
		var a := lerpf(v0, v1, float(i) / float(count))
		var b := lerpf(v0, v1, float(i + 1) / float(count))
		var s := _stats(0.0, a, 1.0, b, FILTER_GRASS)
		var m: Vector3 = s["mean"]
		note("       band %d/%d  v=%.2f..%.2f  mean=rgb(%d,%d,%d)  lum=%.1f  std=%.2f  buckets=%d"
				% [i + 1, count, a, b, int(round(m.x)), int(round(m.y)),
				   int(round(m.z)), s["mean_lum"], s["std"], s["buckets"]])
		out.append(s)
	return out


# =====================================================================
#  the two assertions
# =====================================================================
func _richness(what: String, s: Dictionary, min_buckets: int, min_span: float) -> void:
	var span: float = float(s["p98"]) - float(s["p02"])
	check("§2.8 %s: >= %d distinct 5-bit colour buckets" % [what, min_buckets],
			int(s["buckets"]) >= min_buckets,
			"%d buckets in %d samples (biggest %.1f%%)"
					% [s["buckets"], s["n"], s["top_share"]])
	check("§2.8 %s: luminance spans >= %.0f/255" % [what, min_span],
			span >= min_span,
			"p02=%.0f p98=%.0f span=%.0f" % [s["p02"], s["p98"], span])


## The §3 half of the job. `target` is the hex the surface must average to;
## `anchors` are the palette colours it is allowed to wander between. A pixel is
## on-palette if it is within ENVELOPE of ANY shade (0.78x .. 1.24x) of any blend
## of two anchors, which is exactly "variation within the palette colour".
func _on_palette(what: String, s: Dictionary, target: Vector3, anchors: Array,
		tol: float = TOL_MEAN, min_cover: float = 0.0) -> void:
	# THE CLASSIFIER'S OWN COVERAGE, asserted before anything it filtered is
	# believed. See COVER_MIN: a mean and an envelope taken over the pixels that
	# passed a palette filter say nothing at all about the pixels that failed it.
	if min_cover > 0.0:
		check("§3 %s: the classifier keeps >= %.0f%% of the rect" % [what, min_cover * 100.0],
				float(s["cover"]) >= min_cover,
				"kept %d of %d px (%.1f%%) - off-palette pixels are being discarded, not counted"
						% [s["n"], s["n_rect"], float(s["cover"]) * 100.0])
	var m: Vector3 = s["mean"]
	var d := Vector3(m.x - target.x, m.y - target.y, m.z - target.z)
	var worst: float = maxf(maxf(absf(d.x), absf(d.y)), absf(d.z))
	note("       §3 mean rgb(%d,%d,%d) vs palette rgb(%d,%d,%d)  delta(%+.0f,%+.0f,%+.0f) worst=%.1f tol=%.0f"
			% [int(round(m.x)), int(round(m.y)), int(round(m.z)),
			   int(target.x), int(target.y), int(target.z),
			   d.x, d.y, d.z, worst, tol])
	check("§3 %s: mean is within %d/255 of the palette" % [what, int(tol)],
			worst <= tol, "delta(%+.0f,%+.0f,%+.0f) worst=%.1f" % [d.x, d.y, d.z, worst])

	# Per-pixel envelope, over the same rect that produced `s`. The set of
	# allowed base colours is precomputed once: every 1/8 step between each
	# pair of anchors, which for two anchors is the nine blends from grass to
	# dry grass inclusive.
	var bases := _envelope_bases(anchors)
	var rect: Rect2i = s["rect"]
	var filt: int = s["filter"]
	var data := _img.get_data()
	var w := _img.get_width()
	var off := 0
	var n := 0
	var worst_d := 0.0
	var worst_c := Vector3i.ZERO
	for y in range(rect.position.y, rect.position.y + rect.size.y, 6):
		var row := y * w * 4
		for x in range(rect.position.x, rect.position.x + rect.size.x, 6):
			var i := row + x * 4
			if filt == FILTER_GROUND and not _is_ground(data[i], data[i + 1], data[i + 2]):
				continue
			if filt == FILTER_GRASS and not _is_grass(data[i], data[i + 1], data[i + 2]):
				continue
			if filt == FILTER_STRUCT and not _is_struct(data[i], data[i + 1], data[i + 2]):
				continue
			if filt == FILTER_WATER and data[i + 2] <= data[i] + 8:
				continue
			var c := Vector3(float(data[i]), float(data[i + 1]), float(data[i + 2]))
			n += 1
			var dd := _envelope_dist(c, bases)
			if dd > worst_d:
				worst_d = dd
				worst_c = Vector3i(data[i], data[i + 1], data[i + 2])
			if dd > ENVELOPE:
				off += 1
	var pct := 100.0 * float(off) / float(maxi(n, 1))
	note("       §3 envelope: %d/%d px (%.2f%%) further than %.0f/255 from a palette shade; worst rgb%s at %.1f"
			% [off, n, pct, ENVELOPE, worst_c, worst_d])
	check("§3 %s: every pixel stays inside the palette envelope" % what,
			pct <= 0.5, "%.2f%% off-palette, worst rgb%s at %.1f/255" % [pct, worst_c, worst_d])


## Every blend of every pair of palette anchors, at 1/8 steps.
func _envelope_bases(anchors: Array) -> PackedVector3Array:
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


## Shortest distance from `c` to { shade * base }, over the allowed base colours
## and the range of shades a lit-or-shaded surface can actually take. This is
## what "variation WITHIN the palette colour" means as a number: a pixel may be
## any brightness of any grass<->dry blend, and nothing else.
func _envelope_dist(c: Vector3, bases: PackedVector3Array) -> float:
	var best := 1e9
	for base in bases:
		# The shade range is wide on purpose. This test is about HUE - "variation
		# within the palette colour, not a new colour" - and brightness is the
		# one axis §3 explicitly does not fix, because hard rule 7 puts crisp
		# shadows on everything. A shadowed lit surface in this rig measures
		# about 0.61x (shadow_contact.gd), and grass in a hill's shadow with the
		# ring's own sky occlusion on top of it goes lower still. Narrowing this
		# would not catch a single wrong hue; it would only flag correct shadows.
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
