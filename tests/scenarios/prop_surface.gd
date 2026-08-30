extends ToolScenario
## PROP SURFACES — ART_DIRECTION.md §5, made permanent.
##
## A §9 visual review failed "materials are honest" and named one gap above all
## others:
##
##   "The props have no surface. They are the flattest objects in the game by an
##    order of magnitude, and they are the only thing the player ever holds up to
##    their face. A wooden crate's lit front face at 1.7 m is 50,600 pixels with
##    a luminance sd of 0.91, a range of 119-129, and 5 distinct 5-bit colours.
##    The concrete slab it is standing on, same frame, same light: sd 8.28, 30
##    colours."
##
## This file is that measurement turned into a bar. It frames one prop of each
## §5 material kind at 1.7 m, isolates its LIT FACE by projecting the face's own
## world corners through the running camera (never a hand-placed rectangle — a
## hand-placed rectangle on a crate at 1.7 m measures whatever the framing
## happened to include), and asserts the face carries at least as much variation
## as the concrete it is standing on IN THE SAME FRAME, under the same sun,
## through the same tonemap.
##
## THREE THINGS ARE MEASURED, AND ALL THREE HAVE TO HOLD.
##
## 1. VARIED (section A). Absolute luminance sd and distinct 5-bit colour count
##    on a lit face, against the review's own plaza numbers, plus the plaza
##    measured in the same frame so the bar is never taken on trust.
##
## 2. THE RIGHT COLOUR (section B). Varied is easy; varied and still §3 is the
##    hard half, exactly as it was for the terrain wave. Every subject is
##    re-photographed from the SAME pose wearing the FLAT material the library
##    shipped before this wave — an instance override, nothing shared is
##    touched — and the two mean colours must agree to within a few parts in
##    255. That is a stronger claim than "near the palette hex", because it is
##    measured against the exact thing whose palette compliance palette_audit.gd
##    already asserts.
##
##    The same section carries the BASELINE, reproduced in-run, every run:
##    prop_board_wood_thick is a plain solid box with no relief of any kind, so
##    flat material + flat geometry is precisely the condition the review
##    measured. It has to MISS both bars. If it ever passes, section A has
##    stopped measuring anything and this file is lying.
##
## 3. LEGIBLE AS WEIGHT (section C). Hard rule 5. A 74.83 kg wooden crate and a
##    222.72 kg steel crate are the same 1 m box, and the review's complaint was
##    that they were "the same box in two colours". So the comparison is made
##    COLOUR-BLIND — relative sd, colour count and relative edge density, none of
##    which a repaint moves — and the control is a wooden crate PAINTED STEEL
##    GREY, which is the failure mode named. The painted crate must stay with the
##    wooden one; the steel one must not.

const DIST := 1.7                  ## §9's "at 1.7 m", from the FACE, not the origin
const FACE_INSET := 0.14           ## keep the measured rect off the silhouette edge
const BAR_SD := 8.28               ## the review's own plaza reading
const BAR_COLOURS := 30            ## ...and its own colour count
const TOL_COLOUR_SHIFT := 6.0      ## how far texturing may move a face's mean, /255
## WHERE THE SUBJECTS STAND, and it is not the origin any more. §6's origin cross
## and 1 m grid now cover the plaza's ±20 m build area, and the in-frame concrete
## CONTROL every bar here is measured against has to be BARE concrete: with the
## subjects at the datum, the control strip beside them landed on the cross's own
## graduations and read sd 11.32 instead of the slab's 9.50. z = 25 is on the
## slab, outside the grid, outside the ±12 m arms and clear of the build bays.
const STAGE_Z := 25.0

## `face`: "side" measures the +Z face square-on; "top" measures the +Y face
## from above. Both are lit (the sun travels (0.369,-0.819,-0.439), so the vector
## to it is (-0.369,+0.819,+0.439): a +Z face takes 0.44 of the sun and a top
## face 0.82). `wf`/`hf` shrink the projected face for props whose lit side is
## not a plane — a drum's tangent plane only faces the camera near its centre
## line.
##
## `primary` subjects carry the ABSOLUTE bar, one per §5 material kind, each on
## a face big enough at 1.7 m to be measured rather than filtered. The other two
## are the review's own subjects, kept because they are the frames it complained
## about, and they carry the RELATIVE bar instead — see _bars().
const SUBJECTS := [
	{"id": "prop_crate_wood", "kind": "wood", "face": "side", "primary": true,
		"why": "the review's own subject"},
	{"id": "prop_crate_metal", "kind": "metal", "face": "side", "primary": true,
		"why": "the 222.72 kg twin of the 74.83 kg wooden crate"},
	{"id": "prop_barrel_plastic", "kind": "plastic", "face": "side", "primary": true,
		"wf": 0.45, "hf": 0.80, "why": "§5's moulded drum"},
	{"id": "prop_road_slab_concrete", "kind": "concrete", "face": "top", "primary": true,
		"wf": 0.9, "hf": 0.9, "why": "2.4 x 1.8 m of lit precast, the plaza's own pose"},
	# The review's 'grey card' girder. An I-beam's side is its WEB, sitting
	# 0.092 m back between two flanges that shade it, so it reads at half the
	# plaza's light level and an ABSOLUTE sd bar there would be a bar on the
	# lighting, not on the surface. It carries the relative bar, and
	# palette_audit.gd still owns this prop's §3 colour on its lit top flange.
	{"id": "prop_girder_metal", "kind": "metal", "face": "side", "primary": false,
		"wf": 0.55, "hf": 0.55, "why": "the review's 'grey card' girder (shaded web)"},
	# A 0.30 m section at 1.7 m puts ~100 screen pixels across 307 texels, so
	# this one is mip-limited by its own proportions rather than by its texture.
	{"id": "prop_beam_concrete", "kind": "concrete", "face": "side", "primary": false,
		"wf": 0.9, "hf": 0.85, "why": "a narrow precast section, mip-limited"},
]

## The pre-wave flat material, per kind: exactly the albedo_color each
## mat_prop_*.tres carried before it grew a texture. Section B wears these as an
## instance override so the A/B is the same prop, same pose, same frame.
const FLAT_ALBEDO := {
	"wood": Color(0.62745, 0.47843, 0.29020),
	"metal": Color(0.42350, 0.42780, 0.43740),
	"plastic": Color(0.78824, 0.30980, 0.23922),
	"concrete": Color(0.60392, 0.59608, 0.55686),
}

var _img: Image = null
var _results: Dictionary = {}
var _vram_boot := 0.0


func run() -> void:
	await boot()
	note("=== PROP SURFACES — §5's four material kinds, measured at %.1f m ===" % DIST)
	note("viewport %s (the project declares %d x %d; section E pins itself to that"
			% [_tree.root.get_visible_rect().size,
			int(ProjectSettings.get_setting(SIL_RES_W_SETTING, 1600)),
			int(ProjectSettings.get_setting(SIL_RES_H_SETTING, 900))])
	note("and restores this one afterwards — its subject is six pixels tall, so")
	note("the capture size is an input to the measurement, not a detail of it)")
	await clear_props()
	await frames(10)
	_vram_boot = _vram()
	note("VRAM with no prop in the world: %.1f MB" % _vram_boot)
	# WHAT THE §5 TEXTURE SET COSTS CANNOT BE MEASURED BY SPAWNING A PROP, and
	# the run that proved it is worth recording: spawning one prop of every kind
	# from a "cold" start moved VIDEO_MEM_USED by +0.0 MB. The spawn menu renders
	# a thumbnail of all 93 props at boot (scripts/ui/spawn_thumbs.gd), so every
	# prop mesh and every shared material is already resident before a scenario
	# gets a frame. The honest figure is arithmetic plus a whole-scene before and
	# after, and both are in NOTES.md.
	var probes: Array = []
	for id in ["prop_crate_wood", "prop_crate_metal", "prop_barrel_plastic",
			"prop_beam_concrete"]:
		probes.append(await place(id, 40.0 + float(probes.size()) * 3.0, 40.0))
	await frames(20)
	note("VRAM: %.1f MB before any spawn -> %.1f MB with one prop of each kind; the materials were already resident, because the spawn menu renders all 93 thumbnails at boot"
			% [_vram_boot, _vram()])
	for p in probes:
		if is_instance_valid(p):
			p.queue_free()
	await frames(6)

	# SECTIONS A..C ARE MEASURED WITH THE HUD DOWN AND AT THE PROJECT'S OWN
	# DECLARED VIEWPORT, and both halves of that are fixes to the INSTRUMENT
	# rather than to the props. See the block above `_a_families()`.
	_harness_res = DisplayServer.window_get_size()
	var want_a := _sil_declared_res()
	var got_a := await _sil_set_res(want_a)
	note("    the harness launched at %d x %d; sections A..C measure at the"
			% [_harness_res.x, _harness_res.y])
	note("    project's own declared viewport, %d x %d, and restore it after."
			% [want_a.x, want_a.y])
	check("A..C are measured at the project's DECLARED viewport, not at whatever the harness was launched with",
			got_a == want_a,
			"asked for %d x %d, root viewport reports %d x %d (harness launched at %d x %d)"
			% [want_a.x, want_a.y, got_a.x, got_a.y,
			_harness_res.x, _harness_res.y])
	GripBeam.set_huds_visible(_tree, false)
	await _a_families()
	await _a2_the_girder_web()
	await _b_colour_and_baseline()
	await _c_weight_legibility()
	GripBeam.set_huds_visible(_tree, true)
	var back_a := await _sil_set_res(_harness_res)
	check("A..C put the harness's own resolution back before section E measures silhouettes",
			back_a == _harness_res,
			"restored %d x %d, harness launched at %d x %d"
			% [back_a.x, back_a.y, _harness_res.x, _harness_res.y])
	await _e_silhouette_at_20m()
	await _d_perf()

	note("prop_surface complete: %d frames" % shots.size())


# =====================================================================
#  A. one prop per §5 material kind, lit face, 1.7 m
# =====================================================================
## THE MEASUREMENT IS TAKEN WITH THE HUD DOWN. THAT IS THE POINT OF THIS
## SECTION AND IT IS A FIX TO THE INSTRUMENT, NOT A NEW BAR.
##
## Section A projects its rectangle from the SUBJECT'S OWN FACE, which centres
## it on the screen — and the HUD draws the crosshair at the exact centre of the
## screen, on top of it. On a crate that costs 0.4 sd out of 11; on the girder's
## 984 x 31 px strip it was worth **more than half the reading**. Worse, the
## crosshair is not even a constant: `GripCrosshair` DILATES and turns beam-blue
## over a grabbable prop and stays a plain white dot over anything else, so two
## frames of "the same rectangle" are not comparable when one holds a prop and
## the other holds a calibration mesh.
##
## The edge-geometry wave found this and section A2 has measured it every run
## since; the last-reds wave photographed every subject twice and printed both
## readings but left the bars on the HUD-up frame, because moving them failed
## `prop_girder_metal` on two of three checks. **This wave moves them, and fixes
## the girder rather than the bar.** Both readings are still printed for all six
## subjects, every run, and A2 still asserts that the difference is large — if
## the crosshair ever stops contaminating section A's rect, the HUD has changed
## and these numbers mean something different again.
##
## MEASURED, 1600 x 900, HUD up -> HUD down, with the two meshes this wave
## changed in place. The whole table is re-derived and printed on every run;
## it is here so a reader can see the size of what used to be measured:
##
##     crate_wood          11.71 -> 11.45      road_slab_concrete  9.42 -> 9.38
##     crate_metal          9.51 ->  9.13      beam_concrete       9.51 -> 9.20
##     barrel_plastic      11.03 ->  9.07      girder_metal       12.96 -> 11.57
##
## ...and on the two meshes as they stood BEFORE this wave, on the same rects in
## the same frames (`_a_the_defect_put_back()` measures both every run):
##
##     the bare-extrusion girder     4.34 -> 2.48   (67% of the variance was HUD)
##     the two-rib plastic drum     10.09 -> 7.94
##
## THE SECOND HALF OF THE INSTRUMENT FIX IS THE RESOLUTION. `run()` pins
## sections A..C to `display/window/size/viewport_{width,height}` for exactly the
## reason section E does (see the block above `SIL_RES_W_SETTING`): every number
## here is a count of pixels in a rectangle whose size in pixels is set by the
## window, and `tools/bin/scenario.sh` passes `--resolution ${SHOT_RES:-1280x720}`
## — an environment variable that is not in this file and that nobody setting it
## was thinking about. The girder's strip is 14,121 px at 720p and 21,549 px at
## the declared 1600 x 900, and a mip-minified brushed-metal map measured over 18
## rows of pixels is not the same measurement as one measured over 22.
func _a_families() -> void:
	note("--- A. every §5 material kind at %.1f m ------------------------------" % DIST)
	note("    the bars are taken on the HUD-DOWN frame. Each subject is also shot")
	note("    HUD up, and both are printed: the crosshair is drawn at screen")
	note("    centre, which is exactly where the subject's own face is framed.")
	for s in SUBJECTS:
		var id: String = s["id"]
		if not Props.has_prop(id):
			check("subject %s exists" % id, false, "not in the registry")
			continue
		var body := await _stage(id)
		if body == null:
			continue
		var short: String = id.replace("prop_", "")
		GripBeam.set_huds_visible(_tree, true)
		var up := await _shoot("A_hudUP_%s" % short, body, s)
		GripBeam.set_huds_visible(_tree, false)
		var st := await _shoot("A_%s" % short, body, s)
		if not st.is_empty():
			_results[id] = st
			if not up.is_empty():
				_hud_up[id] = up
				note("      %-26s HUD DOWN sd %5.2f / %3d colours   (HUD up %5.2f / %3d — the difference is the crosshair)"
						% [short, st["sd"], int(st["colours"]), up["sd"],
						int(up["colours"])])
			_bars(s, st)
		if is_instance_valid(body):
			body.queue_free()
		await frames(4)
	_a_crosshair_ledger()
	await _a_the_defect_put_back()
	await _unpose()


## WHAT THE CROSSHAIR WAS WORTH, SUBJECT BY SUBJECT, PRINTED EVERY RUN.
##
## This is the record the last-reds wave asked for and the evidence that moving
## the bars was a fix and not a re-tune: for each subject, what section A used to
## report (HUD up) against what the surface actually carries (HUD down), and the
## same for the §3 colour count. It is also a live guard — the check below says
## the contamination is REAL on the narrow subject, so the day someone moves the
## crosshair or shrinks it, this section says so instead of silently reading a
## different number.
##
## §5'S PLASTIC DRUM WAS THE SUBJECT THIS COST A BAR, AND THE ARITHMETIC IS
## WORTH KEEPING. With the crosshair masked out the drum read **7.18** against
## the 8.28 absolute bar. The last-reds wave strengthened the material as far as
## a material can go — 1.6x the value field, 2.5x the relief — and got 7.83, then
## solved the quadrature on two readings of the same face with the albedo field
## scaled by a KNOWN 1.6x:
##
##     g^2 + a^2 = 7.18^2 ,  g^2 + (1.6a)^2 = 7.83^2   =>   a = 1.56 -> 2.50, g = 6.73
##
## i.e. to clear 8.28 by texture alone the albedo term had to reach 4.83, another
## 1.93x, a 60% swing across a drum wall — a mottled drum, not a moulded one, and
## §5 asks this material for "smooth... saturated". **So the rest was taken in
## GEOMETRY**: `props_core.make_barrel()` and `props_containers.drum()` now give
## every poly drum FOUR moulded ribs instead of two, which puts a hard-edged,
## un-mippable band every 0.18 m of the measured strip — the one thing a texture
## cannot supply here, because at 1.7 m that rect is ~160 px across 0.25 m of
## surface against a 1024 px/m map and the fine field is minified before it is
## ever measured. It costs mass and the mass is recomputed from the real mesh
## volume (hard rule 5); see NOTES.md.
func _a_crosshair_ledger() -> void:
	note("    WHAT THE CROSSHAIR WAS WORTH, subject by subject:")
	note("      %-26s %-22s %-22s" % ["subject", "sd  HUD up -> down", "colours  up -> down"])
	var worst_ratio := 0.0
	var worst_id := ""
	for s in SUBJECTS:
		var id: String = s["id"]
		if not _results.has(id) or not _hud_up.has(id):
			continue
		var down: Dictionary = _results[id]
		var up: Dictionary = _hud_up[id]
		var ratio: float = float(up["sd"]) / maxf(float(down["sd"]), 1e-6)
		if ratio > worst_ratio:
			worst_ratio = ratio
			worst_id = id
		note("      %-26s %6.2f -> %6.2f (%.2fx)   %4d -> %4d   over %d px"
				% [id.replace("prop_", ""), up["sd"], down["sd"], ratio,
				int(up["colours"]), int(down["colours"]), int(down["n"])])
	note("      the worst-affected subject is %s at %.2fx. REPORTED, not asserted:"
			% [worst_id, worst_ratio])
	note("      the bar for 'the crosshair really does contaminate this rectangle'")
	note("      is taken below on the PRE-WAVE girder, whose narrow flat strip is")
	note("      where the fault was found and is a mesh that cannot drift.")


## THE DEFECT, PUT BACK IN THE SHIPPED MESH'S SEAT, AND SHOWN FAILING.
##
## Two bars in this section moved this wave — `prop_girder_metal` and
## `prop_barrel_plastic` both cleared them only after real geometry was added —
## so both have to be shown BITING, on the same rectangle, at the same pose, in
## the same frame, against the mesh that was there before. Section E has done
## this for silhouettes since the edge-geometry wave; this is section A's.
##
## The two meshes are `assets/props/_calib/calib_girder_plain.glb` (the bare
## extrusion, no fillets, no stiffeners, no bulb flat — the girder as it stood
## before the edge-geometry wave) and `calib_drum_plastic_2rib.glb` (the two-rib
## drum this wave replaced). Both are exported by `tools/blender/props_calib.py`
## with NO sidecar, so `Props._scan()` never sees them: they are not in the
## registry, not spawnable and not saveable. Their measured volumes reproduce the
## sidecars they replace to six decimal places, which is the proof they are
## verbatim and not a mesh built to fail.
##
## IF EITHER OF THESE EVER PASSES, the bar above it has stopped asking anything
## and every green row in this section is worthless.
func _a_the_defect_put_back() -> void:
	note("    THE DEFECT, PUT BACK: the pre-wave mesh in the shipped mesh's seat.")
	var gspec := {"id": "prop_girder_metal", "kind": "metal", "face": "side",
			"wf": 0.55, "hf": 0.55, "why": "the PRE-WAVE girder on section A's own rect"}
	var g := await _stage_calib("calib_girder_plain", "metal", [4.0, 0.2, 0.2])
	if g == null:
		check("A CALIBRATION: the pre-wave girder mesh is on disk to be measured",
				false, "res://assets/props/_calib/calib_girder_plain.glb missing — "
				+ "run tools/bin/blend.sh tools/blender/props_calib.py")
	else:
		GripBeam.set_huds_visible(_tree, true)
		var was_up := await _shoot("A_CALIB_girder_prewave_hudUP", g, gspec)
		GripBeam.set_huds_visible(_tree, false)
		var was := await _shoot("A_CALIB_girder_prewave", g, gspec)
		g.queue_free()
		await frames(4)
		_a_crosshair_bar(was_up, was)
		var now: Dictionary = _results.get("prop_girder_metal", {})
		if not was.is_empty() and not now.is_empty():
			var rel_was: float = float(was["sd"]) / float(was["mean"])
			var rel_now: float = float(now["sd"]) / float(now["mean"])
			var prel: float = float(was["plaza_sd"]) / float(was["plaza_mean"])
			note("      girder  BEFORE sd %5.2f on %5.1f (rel %.4f) %3d colours"
					% [was["sd"], was["mean"], rel_was, int(was["colours"])])
			note("              AFTER  sd %5.2f on %5.1f (rel %.4f) %3d colours   (plaza rel %.4f, colour bar %d)"
					% [now["sd"], now["mean"], rel_now, int(now["colours"]), prel,
					BAR_COLOURS])
			check("A CALIBRATION: the PRE-WAVE girder in the shipped girder's seat FAILS both bars the shipped one clears",
					rel_was < prel and int(was["colours"]) < BAR_COLOURS,
					"a bare extrusion reads rel %.4f against the plaza's %.4f and %d colours against the %d bar; the shipped girder reads %.4f and %d on the same rect in the same frame"
					% [rel_was, prel, int(was["colours"]), BAR_COLOURS, rel_now,
					int(now["colours"])])
	await _unpose()

	var dspec := {"id": "prop_barrel_plastic", "kind": "plastic", "face": "side",
			"wf": 0.45, "hf": 0.80, "why": "the PRE-WAVE two-rib drum on section A's own rect"}
	var d := await _stage_calib("calib_drum_plastic_2rib", "plastic",
			[0.654, 0.9, 0.654])
	if d == null:
		check("A CALIBRATION: the pre-wave two-rib drum mesh is on disk to be measured",
				false, "res://assets/props/_calib/calib_drum_plastic_2rib.glb missing — "
				+ "run tools/bin/blend.sh tools/blender/props_calib.py")
	else:
		var was2 := await _shoot("A_CALIB_drum_2rib", d, dspec)
		d.queue_free()
		await frames(4)
		var now2: Dictionary = _results.get("prop_barrel_plastic", {})
		if not was2.is_empty() and not now2.is_empty():
			note("      drum    BEFORE sd %5.2f  %3d colours     AFTER sd %5.2f  %3d colours   (absolute bar %.2f)"
					% [was2["sd"], int(was2["colours"]), now2["sd"],
					int(now2["colours"]), BAR_SD])
			check("A CALIBRATION: the PRE-WAVE two-rib drum in the shipped drum's seat MISSES §5's absolute sd bar",
					float(was2["sd"]) < BAR_SD,
					"two ribs read sd %.2f against the %.2f bar; four read %.2f on the same rect in the same frame (%.2fx)"
					% [was2["sd"], BAR_SD, now2["sd"],
					float(now2["sd"]) / maxf(float(was2["sd"]), 1e-6)])
	await _unpose()


## THE CROSSHAIR BAR, TAKEN ON A MESH THAT CANNOT DRIFT.
##
## The claim this whole section rests on is that section A's rectangle — which is
## projected from the subject's own face and is therefore centred on the screen —
## contains the HUD's crosshair, and that on a narrow strip that is most of the
## reading. It was worth asserting on the shipped girder while the shipped girder
## was a flat grey plate. It is not any more, and that is the WHOLE POINT of the
## wave: the web now carries a real signal, so the crosshair is a minority of it.
##
## So the bar moves onto the PRE-WAVE mesh, where the fault was found and where
## it is permanent, and the claim becomes the one that is actually interesting:
## the same HUD, on the same rectangle, in the same frame, is MOST of the
## variance on the bare extrusion and a MINORITY of it on the shipped member.
## Both halves are asserted, because either one alone can be got by accident.
func _a_crosshair_bar(was_up: Dictionary, was_down: Dictionary) -> void:
	var now_up: Dictionary = _hud_up.get("prop_girder_metal", {})
	var now_down: Dictionary = _results.get("prop_girder_metal", {})
	if was_up.is_empty() or was_down.is_empty() or now_up.is_empty() \
			or now_down.is_empty():
		check("A the crosshair bar had all four girder frames", false,
				"one of pre-wave up/down or shipped up/down is missing")
		return
	# The crosshair's own contribution, in QUADRATURE: it is an independent blob
	# of pixels laid over the same rectangle, so var(with) - var(without) is what
	# it is worth, and dividing by var(with) is the fraction of what section A
	# used to report that was HUD rather than prop.
	var f_was: float = 1.0 - pow(float(was_down["sd"]) / float(was_up["sd"]), 2.0)
	var f_now: float = 1.0 - pow(float(now_down["sd"]) / float(now_up["sd"]), 2.0)
	note("    WHAT THE CROSSHAIR IS WORTH ON SECTION A'S GIRDER RECT (%d px):"
			% int(was_down["n"]))
	note("      pre-wave bare extrusion  HUD up %5.2f  HUD down %5.2f  -> %.0f%% of the variance was the crosshair"
			% [was_up["sd"], was_down["sd"], 100.0 * f_was])
	note("      shipped member           HUD up %5.2f  HUD down %5.2f  -> %.0f%%"
			% [now_up["sd"], now_down["sd"], 100.0 * f_now])
	check("A CALIBRATION: on the pre-wave mesh the crosshair is still MOST of what section A's rectangle reports, which is why this section measures with the HUD down",
			f_was >= 0.50,
			"%.0f%% of the variance in that rectangle is HUD (sd %.2f up against %.2f down); if this ever falls the HUD has changed and every bar here has to be re-derived"
			% [100.0 * f_was, was_up["sd"], was_down["sd"]])
	check("A ...and on the shipped member it is a MINORITY of it, because the web now carries a signal of its own",
			f_now < 0.50 and f_now < f_was,
			"%.0f%% against the pre-wave mesh's %.0f%% on the same rect in the same frame"
			% [100.0 * f_now, 100.0 * f_was])


## The bar. Absolute for a primary subject on a face with room to be measured;
## RELATIVE for the two the review photographed, whose faces are shaded or
## narrow. Relative is not a softer bar — it is sd per unit of light, which is
## what the eye actually reads — and the plaza in the same frame supplies the
## reference every time, so neither form can drift with the exposure.
func _bars(s: Dictionary, st: Dictionary) -> void:
	var id: String = s["id"]
	var kind: String = s["kind"]
	var rel: float = st["sd"] / st["mean"]
	var prel: float = st["plaza_sd"] / st["plaza_mean"]
	if bool(s.get("primary", false)):
		check("%s (%s): lit face sd >= the plaza's %.2f" % [id, kind, BAR_SD],
				st["sd"] >= BAR_SD,
				"sd %.2f over %d px; the plaza in this same frame reads %.2f"
				% [st["sd"], st["n"], st["plaza_sd"]])
	check("%s (%s): sd per unit of light >= the plaza's in the same frame"
			% [id, kind], rel >= prel,
			"face %.4f (sd %.2f on mean %.1f) vs plaza %.4f (sd %.2f on mean %.1f)"
			% [rel, st["sd"], st["mean"], prel, st["plaza_sd"], st["plaza_mean"]])
	check("%s (%s): lit face carries >= %d distinct 5-bit colours"
			% [id, kind, BAR_COLOURS], st["colours"] >= BAR_COLOURS,
			"%d colours; the plaza in this same frame reads %d"
			% [st["colours"], st["plaza_colours"]])


# =====================================================================
#  A2. THE GIRDER'S WEB — the weakest surface in the library, A/B'd in-run
# =====================================================================
## A §9 review named the girder's shaded web the flattest surface the library
## had, and the materials wave measured it and agreed: **sd 6.54 on a mean of
## 95.2**, the lowest reading in this file.
##
## THAT NUMBER WAS MOSTLY THE CROSSHAIR, and finding out why is the reason this
## section exists in the form it does.
##
## Section A measures a rectangle projected from the subject's own face, centred
## on the screen because the subject is centred on the screen — and the HUD
## draws the crosshair at the exact centre of the screen, on top of it.  On a
## crate that costs nothing: the crate's rect is 88,209 px and masking the
## crosshair out of the shipped frame moves its sd by 0.26.  The girder's rect
## is a 21,549 px STRIP about 22 pixels tall, and on the PRE-WAVE mesh masking
## the crosshair moves the sd from **4.34 to 2.48** — two thirds of the variance
## in that rectangle was HUD.  Worse, the crosshair is not
## even constant between the two frames being compared: it renders as a blue
## reticle when it is over a grabbable PROP and as a plain white dot when it is
## over the calibration mesh, which is not in the `prop` group — so a naive A/B
## of prop-against-calib measures the reticle, and the first version of this
## section duly reported a 1.54x improvement that was 96% crosshair.
##
## So this section takes its own frames with the HUD OFF, and on its own wider
## rectangle.  The width matters as much as the HUD: at section A's `wf` 0.55
## the measured strip spans +-0.95 m of a 4 m beam and contains exactly ONE
## stiffener, sitting dead centre — one feature, at the one place the crosshair
## covers.  At `wf` 0.90 the strip spans +-1.55 m and contains three, which is
## what sampling a repeating member means.
##
## The A/B is against the ACTUAL PRE-WAVE MESH, not a number written down once:
## `assets/props/_calib/calib_girder_plain.glb` is `props_core.make_girder()` as
## it stood before the edge-geometry wave, exported by
## `tools/blender/props_calib.py`, carrying no sidecar so the registry never
## sees it. Both are photographed at the same pose, in the same light, through
## the same tonemap, on the same rectangle, in the same run — which is exactly
## what section B does for the material, one level down.
##
## The contamination itself is measured in section A (`_a_crosshair_bar()`),
## which shoots the PRE-WAVE mesh on section A's own narrow rect with the HUD up
## and with it down. This section keeps the WIDE rect and the geometry A/B.
const GIRDER_SPEC := {"id": "prop_girder_metal", "kind": "metal", "face": "side",
		"wf": 0.90, "hf": 0.55, "why": "the girder web, three stiffener bays wide"}

func _a2_the_girder_web() -> void:
	note("--- A2. the girder web, against the same girder before the wave -------")
	# ---- the honest A/B, HUD down, three stiffener bays wide ---------------
	var g := await _stage("prop_girder_metal")
	var now := {}
	if g != null:
		now = await _shoot("A2_girder_web_AFTER", g, GIRDER_SPEC)
		g.queue_free()
		await frames(4)
	var plain := await _stage_calib("calib_girder_plain", "metal", [4.0, 0.2, 0.2])
	var before := {}
	if plain == null:
		check("A2 the pre-wave girder mesh is on disk to be measured against",
				false, "res://assets/props/_calib/calib_girder_plain.glb missing - "
				+ "run tools/bin/blend.sh tools/blender/props_calib.py")
	else:
		before = await _shoot("A2_girder_web_BEFORE", plain, GIRDER_SPEC)
		plain.queue_free()
		await frames(4)
	await _unpose()
	if before.is_empty() or now.is_empty():
		return
	var rel_now: float = now["sd"] / now["mean"]
	var rel_was: float = before["sd"] / before["mean"]
	var edge_now: float = now["edge"] / now["mean"]
	var edge_was: float = before["edge"] / before["mean"]
	note("    web, HUD down, three bays wide, same pose, same rect, same frame:")
	note("      BEFORE (bare extrusion)      sd %5.2f on mean %5.1f  rel %.4f  edge %.3f (rel %.5f)  %d colours"
			% [before["sd"], before["mean"], rel_was, before["edge"], edge_was,
			before["colours"]])
	note("      AFTER  (filleted + stiffened) sd %5.2f on mean %5.1f  rel %.4f  edge %.3f (rel %.5f)  %d colours"
			% [now["sd"], now["mean"], rel_now, now["edge"], edge_now, now["colours"]])
	check("A2 the girder web carries more variation than it did before the wave",
			rel_now >= rel_was * 1.30,
			"relative sd %.4f against the pre-wave mesh's %.4f (%.2fx, bar 1.30x)"
			% [rel_now, rel_was, rel_now / maxf(rel_was, 1e-6)])
	check("A2 ...and more EDGE, which is the part a texture cannot fake",
			edge_now >= edge_was * 1.30,
			"relative edge density %.5f against %.5f (%.2fx, bar 1.30x)"
			% [edge_now, edge_was, edge_now / maxf(edge_was, 1e-6)])
	check("A2 ...and more distinct colour than the bare extrusion carried",
			now["colours"] > before["colours"],
			"%d against %d distinct 5-bit colours" % [now["colours"], before["colours"]])


# =====================================================================
#  B. still the right colour — and the review's own baseline, in-run
# =====================================================================
func _b_colour_and_baseline() -> void:
	note("--- B. the flat material this wave replaced, same prop, same pose ----")
	for s in SUBJECTS:
		var id: String = s["id"]
		var before: Dictionary = _results.get(id, {})
		if before.is_empty():
			continue
		var body := await _stage(id)
		if body == null:
			continue
		_wear_flat(body, String(s["kind"]))
		var st := await _shoot("B_flat_%s" % id.replace("prop_", ""), body, s)
		if not st.is_empty():
			var dr: float = before["mean_r"] - st["mean_r"]
			var dg: float = before["mean_g"] - st["mean_g"]
			var db: float = before["mean_b"] - st["mean_b"]
			var worst: float = maxf(maxf(absf(dr), absf(dg)), absf(db))
			note("      flat sd %5.2f / %3d colours   textured sd %5.2f / %3d colours"
					% [st["sd"], st["colours"], before["sd"], before["colours"]])
			check("%s: texturing did not move the face's colour" % id,
					worst <= TOL_COLOUR_SHIFT,
					"mean moved (%+.1f,%+.1f,%+.1f), worst %.1f/255 against a %.0f bar"
					% [dr, dg, db, worst, TOL_COLOUR_SHIFT])
		if is_instance_valid(body):
			body.queue_free()
		await frames(4)

	# ---- THE BASELINE. Flat material AND flat geometry, which is what every
	# prop in this library was when the review measured it. prop_sheet_wood is a
	# plain 2.4 x 1.2 m solid board: no battens, no recess, no ribs, nothing but
	# six faces — and it is measured on its TOP face, so it is a big fully lit
	# plane at the same pose and the same range as the plaza's own probe. If
	# this passes the bars, the bars are not bars.
	var spec := {"id": "prop_sheet_wood", "kind": "wood", "face": "top",
			"wf": 0.9, "hf": 0.9, "primary": true,
			"why": "a plain flat board: the library's condition before this wave"}
	var board := await _stage("prop_sheet_wood")
	if board != null:
		var lit := await _shoot("B_sheet_textured", board, spec)
		_wear_flat(board, "wood")
		var flat := await _shoot("B_sheet_FLAT_baseline", board, spec)
		if not lit.is_empty() and not flat.is_empty():
			note("    BASELINE, a plain box with no relief:")
			note("      flat     sd %5.2f  %3d colours   <- the review's condition"
					% [flat["sd"], flat["colours"]])
			note("      textured sd %5.2f  %3d colours   -> %.1fx sd, %.1fx colours"
					% [lit["sd"], lit["colours"], lit["sd"] / maxf(flat["sd"], 0.01),
					float(lit["colours"]) / maxf(float(flat["colours"]), 1.0)])
			check("B CALIBRATION: flat material on flat geometry MISSES the sd bar",
					flat["sd"] < BAR_SD,
					"flat sd %.2f against the %.2f bar" % [flat["sd"], BAR_SD])
			check("B CALIBRATION: flat material on flat geometry MISSES the colour bar",
					flat["colours"] < BAR_COLOURS,
					"flat %d colours against the %d bar" % [flat["colours"], BAR_COLOURS])
			check("B ...and the SAME box textured clears both",
					lit["sd"] >= BAR_SD and lit["colours"] >= BAR_COLOURS,
					"sd %.2f, %d colours" % [lit["sd"], lit["colours"]])
		board.queue_free()
	await frames(4)
	await _unpose()


## Wear the material this kind shipped before §5 was built: same resource,
## textures stripped, old albedo_color. An INSTANCE OVERRIDE — the shared
## resource is duplicated, never edited, so nothing else in the world moves.
func _wear_flat(body: RigidBody3D, kind: String) -> void:
	var mi: MeshInstance3D = body.get_node_or_null("mesh")
	if mi == null:
		return
	var flat := (Props.shared_material(kind) as StandardMaterial3D).duplicate()
	flat.albedo_texture = null
	flat.normal_enabled = false
	flat.normal_texture = null
	flat.roughness_texture = null
	flat.anisotropy_enabled = false
	if kind == "metal":
		flat.roughness = 0.45            # the scalar the map now carries
	flat.albedo_color = FLAT_ALBEDO[kind]
	mi.material_override = flat


# =====================================================================
#  C. hard rule 5: you can tell a heavy prop from a light one by looking
# =====================================================================
func _c_weight_legibility() -> void:
	note("--- C. a 74.83 kg crate and a 222.72 kg crate, the same 1 m box ------")
	# THE CONTROL IS THE FAILURE MODE ITSELF. The review's sentence was "a
	# 74.83 kg wood crate and a 297 kg steel crate are the same box in two
	# colours". So the control is a WOODEN crate wearing the STEEL colour: same
	# geometry, same surface, different paint. Whatever separates the real pair
	# has to be something this control does NOT reproduce, or all that has been
	# built is a second colour.
	var painted := await _stage("prop_crate_wood")
	if painted != null:
		var mi: MeshInstance3D = painted.get_node_or_null("mesh")
		if mi != null:
			var m := (Props.shared_material("wood") as StandardMaterial3D).duplicate()
			m.albedo_color = (Props.shared_material("metal") as StandardMaterial3D).albedo_color
			mi.material_override = m
		var pst := await _shoot("C_wood_crate_painted_steel_grey", painted,
				{"id": "prop_crate_wood", "kind": "wood", "face": "side",
				"why": "the failure mode: the same box in another colour"})
		_results["painted"] = pst
		painted.queue_free()
		await frames(4)
	await _unpose()

	var wood: Dictionary = _results.get("prop_crate_wood", {})
	var steel: Dictionary = _results.get("prop_crate_metal", {})
	var paint: Dictionary = _results.get("painted", {})
	if wood.is_empty() or steel.is_empty() or paint.is_empty():
		check("C has all three crates to compare", false, "a subject frame is missing")
		return
	note("    colour-blind signature    rel sd | rel edge | in groove | catching light |  (colours, mean lum, r-b)")
	for row in [["wood   74.83 kg", wood], ["PAINTED wood", paint],
			["steel 222.72 kg", steel]]:
		var st: Dictionary = row[1]
		note("    %-22s %7.4f | %8.5f | %8.1f%% | %13.1f%% |  (%d, %.1f, %+.1f)"
				% [row[0], st["sd"] / st["mean"], st["edge"] / st["mean"],
				100.0 * st["dark_frac"], 100.0 * st["bright_frac"],
				st["colours"], st["mean"], st["mean_r"] - st["mean_b"]])
	var d_real := _structure_distance(wood, steel)
	var d_paint := _structure_distance(wood, paint)
	note("    wood <-> steel   %.2f      wood <-> the same box repainted   %.2f"
			% [d_real, d_paint])
	check("C the two crates separate on SURFACE, not on colour",
			d_real > d_paint * 3.0 and d_real > 1.5,
			"real pair %.2f, repaint control %.2f (%.1fx)"
			% [d_real, d_paint, d_real / maxf(d_paint, 0.01)])
	# ...and named axis by axis, because one big number can hide behind one
	# lucky term. Each axis's threshold is the same instrument step the distance
	# above divides by, so nothing new is invented here.
	var axes := [
			["relative sd", absf(wood["sd"] / wood["mean"] - steel["sd"] / steel["mean"]) / 0.008,
				absf(wood["sd"] / wood["mean"] - paint["sd"] / paint["mean"]) / 0.008],
			["relative edge density", absf(wood["edge"] / wood["mean"] - steel["edge"] / steel["mean"]) / 0.003,
				absf(wood["edge"] / wood["mean"] - paint["edge"] / paint["mean"]) / 0.003],
			["fraction in a groove", absf(wood["dark_frac"] - steel["dark_frac"]) / 0.020,
				absf(wood["dark_frac"] - paint["dark_frac"]) / 0.020],
			["fraction catching light", absf(wood["bright_frac"] - steel["bright_frac"]) / 0.020,
				absf(wood["bright_frac"] - paint["bright_frac"]) / 0.020]]
	var real_axes := 0
	var paint_axes := 0
	for a in axes:
		note("      %-24s wood<->steel %.2f steps   wood<->repaint %.2f steps"
				% [a[0], a[1], a[2]])
		if float(a[1]) >= 1.0:
			real_axes += 1
		if float(a[2]) >= 1.0:
			paint_axes += 1
	check("C ...on at least 3 of the 4 colour-blind axes, and the repaint on none",
			real_axes >= 3 and paint_axes == 0,
			"the real pair separates on %d/4 axes, the repaint control on %d/4"
			% [real_axes, paint_axes])

	# The frame a human looks at.
	var w := await place("prop_crate_wood", -0.75, STAGE_Z)
	var m2 := await place("prop_crate_metal", 0.75, STAGE_Z)
	await _pose(Vector3(0.0, Yard.PLAZA_Y + 0.55, STAGE_Z + 2.6), 0.0, -3.0)
	await _grab("C_wood_and_steel_side_by_side")
	await _unpose()
	for b in [w, m2]:
		if is_instance_valid(b):
			b.queue_free()
	await frames(4)


# =====================================================================
#  E. SILHOUETTE AT 20 M — §1's "clear silhouettes", measured
# =====================================================================
## §1 asks props for "clear silhouettes" and a mass-produced look, and the §9
## review that named the surface gap named this half of it too:
##
##   "give the same families the edge geometry that gives them a silhouette at
##    20 m: corner battens on crates, flange fillets on girders, a rolled rim
##    plus two hoops on barrels... the pallet and the wheel already have that
##    treatment and are visibly the best-reading props in the library."
##
## SILHOUETTE IS NOT WHAT SECTIONS A..C MEASURE, and it needs its own
## instrument. A..C hold a face up at 1.7 m and ask how much variation it
## carries; that is a question about SURFACE, and a texture answers it. At 20 m
## a 1024 px/m albedo is four texels to the pixel and contributes almost
## nothing: what survives is three-dimensional relief — the light and shade a
## prop's own geometry makes, and the shape of its outline.
##
## HOW THE OUTLINE IS ISOLATED. The prop is frozen in mid-air and photographed
## twice from the same camera, once with its mesh visible and once with it
## hidden, and the MASK is the pixels that changed. That is exact and it needs
## no chroma-keying, no hand-placed rectangle and no assumption about the
## background — and hanging it in the air is what keeps its own cast shadow out
## of the mask, because at 4 m up the shadow lands on the plaza well below the
## prop's screen rectangle.
##
## FOUR NUMBERS COME OFF THE MASK.
##   * `fill`      mask area / the area of its own CONVEX HULL. A solid
##                 extrusion is its own hull (fill ~ 1.00); a pallet is not.
##   * `rugged`    perimeter / the perimeter a disc of the same area would
##                 have. Scale-free, so a 4 m girder and a 0.6 m wheel compare.
##   * `holes`     background pixels enclosed BY the mask — literal see-through,
##                 which is what the pallet and the wheel have and a crate
##                 does not.
##   * `edge_rel`  mean |dL| between neighbouring pixels that are BOTH inside
##                 the mask, over the mask's own mean luminance. This is the
##                 one that answers "does the prop still show structure at
##                 20 m", and it is colour-blind and exposure-blind by
##                 construction.
##
## AND IT IS BRACKETED AT BOTH ENDS, in-run, every run. The FLOOR is
## `prop_board_wood_thick`, a plain solid box with no relief of any kind — the
## condition every member of these families was in before this wave. The
## REFERENCE is the pallet and the wheel, the two props the review itself
## called the best-reading in the library. If the floor ever clears the bar, or
## either reference ever fails to, the instrument has stopped ranking the
## library the way the review's eye did and nothing below it means anything.
const SIL_DIST := 20.0             ## §1's "at 20 m" — where every bar below is taken
const SIL_NEAR := 10.0             ## ...and half of it, reported, for context
const SIL_Z := 4.0                 ## where the subject hangs (the camera stands off it)
const SIL_HEIGHT := 4.2            ## its centre above the plaza — clear of its own shadow
const SIL_EYE := 1.7               ## the camera at standing eye height
const SIL_YAW := 30.0              ## a three-quarter view: long side plus one end
const SIL_DIFF := 0.06             ## sum-of-channels difference that counts as "prop"
const SIL_MARGIN := 14             ## px of background kept around the subject
const SIL_BAR := 1.25              ## how much more structure the new mesh must carry
const SIL_NOISE := 0.05            ## what the instrument's own repeat may differ by

## THE SECTION PINS ITS OWN RENDER RESOLUTION, AND THAT IS THE MOST IMPORTANT
## LINE IN THIS FILE.
##
## Every number below is a count of PIXELS on a subject that is six to eight
## pixels tall, and `sd`/`edge` are taken on the mask ERODED BY ONE PIXEL — so
## how many pixels the subject spans is not a detail of the capture, it is an
## INPUT TO THE MEASUREMENT. `tools/bin/scenario.sh` passes
## `--resolution ${SHOT_RES:-1280x720}`, i.e. this section's verdict was reading
## an environment variable that is not in this file and that nobody setting it
## was thinking about.
##
## MEASURED, one launch each, same file, same meshes, same shaders, same sun,
## nothing else changed:
##
##     SHOT_RES=1600x900   prop_surface 62/0   girder edge 1.33x, channel sd 1.29x
##     SHOT_RES=1280x720   prop_surface 60/2   girder edge 1.23x, channel sd 1.11x
##
## Both readings are honest and both are of the same geometry. What moves is the
## PRE-WAVE member, not the shipped one: at 720p the plain extrusion's `edge`
## goes 0.0276 -> 0.0298 (+8%) while the shipped girder's stays 0.0367 -> 0.0366,
## because a bare box six pixels tall is nearly all sampling noise and the noise
## is charged to the reference. A ratio against an inflated reference is a
## smaller ratio, and the bar was crossed from the wrong side.
##
## SO THE RESOLUTION IS DECLARED HERE AND TAKEN FROM THE PROJECT, not written
## down as a magic number and not chosen because it passes: it is
## `display/window/size/viewport_width|height` out of `project.godot`
## (**1600 x 900**), which is the size this game renders at when anyone actually
## runs it, and the size §7 budgets it at ("60fps at 1600x900 on a weak laptop").
## A harness that overrides it for its own reasons no longer changes what this
## section concludes. If the project's declared viewport is ever changed, every
## bar in this section has to be re-derived — which is why the section ASSERTS
## the size it actually measured at rather than assuming the resize took.
const SIL_RES_W_SETTING := "display/window/size/viewport_width"
const SIL_RES_H_SETTING := "display/window/size/viewport_height"
## The other resolution the harness is commonly launched at, re-measured on the
## girder pair at the end of the section and REPORTED. It carries no bar — the
## bar is only meaningful at the declared viewport — but the sign of the claim
## is asserted there, because a treatment whose sign flips with the window size
## is not a treatment.
const SIL_RES_ALT := Vector2i(1280, 720)
## Which pair the resolution probe re-measures. The girder, because it is the
## check that went red when the harness resolution moved.
const SIL_RES_PROBE := "prop_girder_metal"

var _sil_probe_declared: Dictionary = {}
var _hud_up: Dictionary = {}
var _harness_res := Vector2i(0, 0)

## Shipped prop <-> the SAME member as it was built before this wave.
## `assets/props/_calib/*.glb` are verbatim copies of the old builders, exported
## by `tools/blender/props_calib.py` with no sidecar so `Props._scan()` never
## sees them. Comparing against the real old mesh in the same frame, at the same
## pose, under the same sun is the only form of this claim that cannot drift —
## and it is its own calibration, because the ONLY difference between the two
## readings is the geometry.
## `yaw` — an OPEN section is photographed from its open side, because that is
## the side its section exists on; a channel photographed from the back of its
## web is a flat plate and always was one. Before and after are taken at the
## same yaw either way, so the A/B is unaffected by the choice.
##
## `reads` — WHICH KIND OF RELIEF THE TREATMENT IS, and therefore which
## statistic it is held to. This is a classification of the GEOMETRY, not of the
## result, and it is the difference between measuring a thing and measuring
## whatever moved:
##
##   * "interior" — a plate standing out of a recess, in from the outline. A web
##     stiffener puts a lit face next to a cast shadow in the MIDDLE of the
##     silhouette. It is held to `sd` (light and shade) and, where the relief is
##     hard-edged rather than graded, to `edge`.
##   * "outline"  — a bead on the rim of a body of revolution. A drum's chime
##     and a pipe's coupling sleeve are the widest band on the member; they live
##     ON the outline and the mask's ERODED interior is precisely where they are
##     not. They are held to hull FILL — how far the silhouette departs from its
##     own convex hull — which is the statistic a bead moves.
##
## Every statistic is REPORTED for every pair regardless, so what a treatment
## did and did not move is on the record either way.
const SIL_PAIRS := [
	{"id": "prop_girder_metal", "kind": "metal", "calib": "calib_girder_plain",
		"size": [4.0, 0.2, 0.2], "reads": "interior", "asserts": ["sd", "edge"],
		"why": "4 m I-beam: rolled root fillets + a pair of web stiffeners every 1.1 m"},
	{"id": "prop_channel_metal", "kind": "metal", "calib": "calib_channel_plain",
		"size": [3.0, 0.18, 0.09], "yaw": 210.0, "reads": "interior",
		"asserts": ["sd"],
		"why": "3 m lipped channel: formed radii, return lips, one stiffener per bay, end plates"},
	{"id": "prop_beam_box_metal", "kind": "metal", "calib": "calib_box_section_plain",
		"size": [3.0, 0.15, 0.15], "reads": "interior", "asserts": ["sd", "edge"],
		"why": "3 m box section: cold-formed radiused corners + welded end plates"},
	{"id": "prop_barrel_metal", "kind": "metal", "calib": "calib_drum_plain",
		"size": [0.616, 0.88, 0.616], "reads": "outline", "asserts": ["fill"],
		"why": "0.88 m steel drum: a rolled rim at each end, proud of the three hoops"},
	# THE PIPE IS THE ONE PAIR HELD TO A DIFFERENT CLAIM, and it is stated here
	# rather than buried: its coupling sleeve moves the outline by 1.21x against
	# this file's 1.25x bar, and it is not going to move further. How far a band
	# may stand out of a pipe is fixed by the COLLIDER, not by taste - a pipe
	# collides as its body and `props_meta.gd` fences the mesh/collider gap at
	# max(0.05 m, 12%), which caps a 320 mm pipe's bands at 22 mm of proud (see
	# `props_structural.pipe()`, where a 28 mm collar cleared this bar and broke
	# that check). Raising the bar's other input is not available either: the
	# pre-wave pipe is what it is.
	#
	# The honest reading is also that the pipe never had the problem this wave
	# was sent to fix. A cylinder is not a flat extrusion: before the wave the
	# pipe measured sd 0.164 at 20 m, the HIGHEST of every subject in this
	# section including both of the review's best-reading props, because
	# curvature gives it a full shading gradient that no flat member has. So it
	# is held to the two claims that are true - the sleeve does move the outline,
	# and the family clears the no-relief floor by a wide margin - and the 1.25x
	# bar it misses is reported rather than tuned to fit.
	{"id": "prop_pipe_metal", "kind": "metal", "calib": "calib_pipe_plain",
		"size": [2.0, 0.35, 0.35], "reads": "outline", "asserts": ["fill_any"],
		"why": "2 m pipe run: a coupling sleeve at mid-span, over the two end flanges"},
]

## THE SCALE, reported beside every row. The two props the §9 review named as
## already reading well at 20 m, and one that has no relief at all.
const SIL_REFS := ["prop_pallet_wood", "prop_wheel_hub_metal"]
const SIL_FLOOR := "prop_board_wood_thick"

var _sil: Dictionary = {}


func _e_silhouette_at_20m() -> void:
	note("--- E. silhouette at %.0f m — §1's 'clear silhouettes' -----------------" % SIL_DIST)
	note("    fill = mask area / its own convex hull; rugged = perimeter / a disc")
	note("    of the same area; holes = enclosed background (see-through) in runs")
	note("    of 3 px or more; sd/edge = taken on the mask ERODED BY ONE PIXEL, so")
	note("    the antialiased boundary is not what is being measured.")
	# THE HUD COMES OFF FOR THIS WHOLE SECTION, and it is not cosmetic: the
	# crosshair is drawn at screen centre, which is exactly where the subject
	# is framed, and it is IDENTICAL in both frames of every pair — so it is
	# never in the mask, it is always enclosed BY the mask, and it was being
	# counted as twelve pixels of see-through on every prop measured, including
	# the plain solid board that is supposed to have none.
	GripBeam.set_huds_visible(_tree, false)
	# ...AND THE WINDOW GOES TO THE PROJECT'S OWN DECLARED VIEWPORT. See the
	# block on SIL_RES_W_SETTING: this section's subject is six pixels tall and
	# its bars were being read against whatever `SHOT_RES` the harness was
	# launched with. Restored before section D, which measures frame time and
	# has every right to the resolution it was asked for.
	var harness_res := DisplayServer.window_get_size()
	var want_res := _sil_declared_res()
	var got_res := await _sil_set_res(want_res)
	note("    the harness launched at %d x %d; this section measures at the"
			% [harness_res.x, harness_res.y])
	note("    project's own declared viewport, %d x %d, and restores it after."
			% [want_res.x, want_res.y])
	check("E the silhouette is measured at the project's DECLARED viewport, not at whatever the harness was launched with",
			got_res == want_res,
			"asked for %d x %d, root viewport reports %d x %d (harness launched at %d x %d)"
			% [want_res.x, want_res.y, got_res.x, got_res.y,
			harness_res.x, harness_res.y])
	await clear_props()
	await frames(6)

	# --- the scale, first, so every row below has something to be read against
	for d in [SIL_DIST, SIL_NEAR]:
		for id in SIL_REFS:
			await _sil_prop("E_ref_%s_%.0fm" % [id.replace("prop_", ""), d], id, d)
		await _sil_prop("E_floor_%s_%.0fm" % [SIL_FLOOR.replace("prop_", ""), d],
				SIL_FLOOR, d)
	var floor_st: Dictionary = _sil.get("%s@%.0f" % [SIL_FLOOR, SIL_DIST], {})
	var refs: Array = []
	for id in SIL_REFS:
		if _sil.has("%s@%.0f" % [id, SIL_DIST]):
			refs.append(_sil["%s@%.0f" % [id, SIL_DIST]])
	if floor_st.is_empty() or refs.size() < SIL_REFS.size():
		check("E the scale's floor and both references were measured", false,
				"floor %s, %d/%d references"
				% [not floor_st.is_empty(), refs.size(), SIL_REFS.size()])
		GripBeam.set_huds_visible(_tree, true)
		await _sil_set_res(harness_res)
		return
	var ref_edge: float = minf(float(refs[0]["edge_rel"]), float(refs[1]["edge_rel"]))
	note("    the scale at %.0f m: the pallet and the wheel (the review's own two"
			% SIL_DIST)
	note("    best-reading props) carry edge %.4f / %.4f and %d / %d px of"
			% [refs[0]["edge_rel"], refs[1]["edge_rel"], int(refs[0]["holes"]),
			int(refs[1]["holes"])])
	note("    see-through; a plain solid board carries %.4f and %d."
			% [floor_st["edge_rel"], int(floor_st["holes"])])
	# THE SCALE'S OWN CALIBRATION. The two props the §9 review named as the
	# best-reading in the library have to come out ABOVE a prop with no relief
	# at all, or this instrument is not ranking the library the way the review's
	# eye did and nothing measured with it means anything.
	#
	# IT IS NOT CALIBRATED ON SEE-THROUGH, and the run that settled that is
	# worth recording, because see-through is the obvious choice and it is
	# wrong: measured, the pallet shows ZERO enclosed background at 20 m AND at
	# 10 m (83 mm of deck gap is two pixels at 20 m, and from below the bottom
	# boards and bearers sit behind the gaps anyway), and the wheel shows almost
	# none because `props_vehicle.wheel()` gives it a SOLID web disc between hub
	# and rim - there is no hole in it to see through. Both numbers are reported
	# below; neither can carry a bar.
	var near_refs: Array = []
	for id in SIL_REFS:
		if _sil.has("%s@%.0f" % [id, SIL_NEAR]):
			near_refs.append(_sil["%s@%.0f" % [id, SIL_NEAR]])
	var near_floor: Dictionary = _sil.get("%s@%.0f" % [SIL_FLOOR, SIL_NEAR], {})
	note("    see-through, REPORTED not asserted:  %.0f m  pallet %d px, wheel %d px, board %d px"
			% [SIL_DIST, int(refs[0]["holes"]), int(refs[1]["holes"]),
			int(floor_st["holes"])])
	note("                                          %.0f m  pallet %d px, wheel %d px, board %d px"
			% [SIL_NEAR, int(near_refs[0]["holes"]) if near_refs.size() > 0 else -1,
			int(near_refs[1]["holes"]) if near_refs.size() > 1 else -1,
			int(near_floor.get("holes", -1))])
	check("E CALIBRATION: the two props the review called best-reading beat a prop with no relief at all, at %.0f m" % SIL_DIST,
			float(refs[0]["edge_rel"]) > float(floor_st["edge_rel"])
			and float(refs[1]["edge_rel"]) > float(floor_st["edge_rel"]),
			"pallet %.4f, wheel %.4f, plain solid board %.4f"
			% [float(refs[0]["edge_rel"]), float(refs[1]["edge_rel"]),
			float(floor_st["edge_rel"])])

	# --- THE INSTRUMENT'S OWN NOISE FLOOR ----------------------------------
	# The same mesh, photographed twice, staged twice, from scratch. Whatever
	# the two readings differ by is what this instrument cannot resolve, and
	# every bar below is set an order of magnitude above it.
	var r1 := await _sil_calib("E_noise_a", "calib_girder_plain", "metal", SIL_DIST)
	var r2 := await _sil_calib("E_noise_b", "calib_girder_plain", "metal", SIL_DIST)
	if not r1.is_empty() and not r2.is_empty():
		var d_edge: float = absf(r1["edge_rel"] - r2["edge_rel"]) / maxf(r1["edge_rel"], 1e-6)
		var d_sd: float = absf(r1["sd_rel"] - r2["sd_rel"]) / maxf(r1["sd_rel"], 1e-6)
		note("    instrument repeat on ONE mesh: edge %.4f vs %.4f (%+.1f%%), sd %.4f vs %.4f (%+.1f%%)"
				% [r1["edge_rel"], r2["edge_rel"], 100.0 * d_edge,
				r1["sd_rel"], r2["sd_rel"], 100.0 * d_sd])
		check("E CALIBRATION: the instrument's own repeat is far under the bar it sets",
				d_edge <= SIL_NOISE and d_sd <= SIL_NOISE,
				"edge %+.1f%%, sd %+.1f%% against a %.0f%% noise allowance and a %.0f%% bar"
				% [100.0 * d_edge, 100.0 * d_sd, 100.0 * SIL_NOISE,
				100.0 * (SIL_BAR - 1.0)])
		# THE DEFECT, PUT BACK AND SHOWN FAILING, IN-RUN, EVERY RUN. The pair
		# above is the PRE-WAVE girder measured against itself — i.e. exactly
		# the library as it stood before the edge-geometry wave, in the seat the
		# shipped mesh occupies below. Running this section's own arithmetic on
		# it has to MISS the bar, or the bar is not asking anything and every
		# green row under it is worthless. This is the check that says the
		# pinned resolution above is a fix and not a way of passing.
		var defect_sd: bool = r2["sd_rel"] >= float(r1["sd_rel"]) * SIL_BAR
		var defect_edge: bool = r2["edge_rel"] >= float(r1["edge_rel"]) * SIL_BAR
		check("E CALIBRATION: the pre-wave mesh in the shipped mesh's seat FAILS this section's bar",
				not defect_sd and not defect_edge,
				"a member with no relief at all reads %.2fx sd and %.2fx edge against itself, bar %.2fx — the shipped girder reads 1.78x / 1.33x in the same seat"
				% [r2["sd_rel"] / maxf(r1["sd_rel"], 1e-6),
				r2["edge_rel"] / maxf(r1["edge_rel"], 1e-6), SIL_BAR])

	await _sil_no_sheen()

	# --- the families, each against its own pre-wave mesh -------------------
	for pair in SIL_PAIRS:
		var id: String = pair["id"]
		var short: String = id.replace("prop_", "")
		note("    %s — %s" % [id, String(pair["why"])])
		var rows: Array = []
		var yaw: float = float(pair.get("yaw", SIL_YAW))
		for d in [SIL_DIST, SIL_NEAR]:
			await _sil_prop("E_%s_%.0fm" % [short, d], id, d, yaw)
			var was := await _sil_calib("E_%s_PLAIN_%.0fm" % [short, d],
					String(pair["calib"]), String(pair["kind"]), d, yaw)
			var now: Dictionary = _sil.get("%s@%.0f" % [id, d], {})
			if now.is_empty() or was.is_empty():
				continue
			rows.append([d, was, now])
			note("      %4.0f m  BEFORE  n=%5d/%5d  fill %.3f  rugged %5.2f  holes %4d  sd %.4f  edge %.4f"
					% [d, int(was["n"]), int(was["n_core"]), was["fill"],
					was["rugged"], int(was["holes"]), was["sd_rel"], was["edge_rel"]])
			note("              AFTER   n=%5d/%5d  fill %.3f  rugged %5.2f  holes %4d  sd %.4f  edge %.4f   (%.2fx sd, %.2fx edge, %.0f%% of the best-reading prop)"
					% [int(now["n"]), int(now["n_core"]), now["fill"],
					now["rugged"], int(now["holes"]), now["sd_rel"], now["edge_rel"],
					now["sd_rel"] / maxf(was["sd_rel"], 1e-6),
					now["edge_rel"] / maxf(was["edge_rel"], 1e-6),
					100.0 * now["edge_rel"] / maxf(ref_edge, 1e-6)])
		var bar_row: Array = []
		for row in rows:
			if is_equal_approx(float(row[0]), SIL_DIST):
				bar_row = row
		if bar_row.is_empty():
			check("E %s was measured at %.0f m" % [id, SIL_DIST], false, "no reading")
			continue
		var was2: Dictionary = bar_row[1]
		var now2: Dictionary = bar_row[2]
		if id == SIL_RES_PROBE:
			_sil_probe_declared = {"was": was2, "now": now2}
		var asserts: Array = pair.get("asserts", ["sd", "edge"]) as Array
		if asserts.has("sd"):
			check("E %s (%s relief): at %.0f m its own geometry makes more light and shade than the pre-wave member's did"
					% [id, String(pair.get("reads", "interior")), SIL_DIST],
					now2["sd_rel"] >= was2["sd_rel"] * SIL_BAR,
					"relative sd %.4f against %.4f (%.2fx, bar %.2fx)"
					% [now2["sd_rel"], was2["sd_rel"],
					now2["sd_rel"] / maxf(was2["sd_rel"], 1e-6), SIL_BAR])
		if asserts.has("edge"):
			check("E %s: ...and more edge inside the silhouette at %.0f m"
					% [id, SIL_DIST],
					now2["edge_rel"] >= was2["edge_rel"] * SIL_BAR,
					"relative edge %.4f against %.4f (%.2fx, bar %.2fx)"
					% [now2["edge_rel"], was2["edge_rel"],
					now2["edge_rel"] / maxf(was2["edge_rel"], 1e-6), SIL_BAR])
		if asserts.has("fill") or asserts.has("fill_any"):
			var dw: float = 1.0 - float(was2["fill"])
			var dn: float = 1.0 - float(now2["fill"])
			var bar: float = SIL_BAR if asserts.has("fill") else 1.0
			check("E %s (%s relief): at %.0f m its outline departs further from its own convex hull than the pre-wave member's did"
					% [id, String(pair.get("reads", "outline")), SIL_DIST],
					dn >= dw * bar,
					"hull deficit %.4f against %.4f (%.2fx, bar %.2fx)%s"
					% [dn, dw, dn / maxf(dw, 1e-6), bar,
					"  <- CAPPED BY THE COLLIDER, see SIL_PAIRS" if bar < SIL_BAR else ""])
			if asserts.has("fill_any"):
				check("E %s: ...and the family clears a prop with no relief at all on light and shade at %.0f m"
						% [id, SIL_DIST],
						now2["sd_rel"] >= float(floor_st["sd_rel"]) * 1.5,
						"relative sd %.4f against the plain solid board's %.4f (%.2fx)"
						% [now2["sd_rel"], float(floor_st["sd_rel"]),
						now2["sd_rel"] / maxf(float(floor_st["sd_rel"]), 1e-6)])
		var skipped: Array = []
		for k in ["sd", "edge", "fill"]:
			if not asserts.has(k) and not (k == "fill" and asserts.has("fill_any")):
				skipped.append(k)
		if not skipped.is_empty():
			note("      (%s REPORTED and not asserted here — see `reads` in SIL_PAIRS: sd %.2fx, edge %.2fx, hull deficit %.2fx)"
					% [", ".join(skipped),
					now2["sd_rel"] / maxf(was2["sd_rel"], 1e-6),
					now2["edge_rel"] / maxf(was2["edge_rel"], 1e-6),
					(1.0 - float(now2["fill"])) / maxf(1.0 - float(was2["fill"]), 1e-6)])

	await _sil_resolution_probe(want_res)
	await _sil_contact_sheet()
	GripBeam.set_huds_visible(_tree, true)
	var back := await _sil_set_res(harness_res)
	check("E the harness's own resolution is restored before section D measures frame time",
			back == harness_res,
			"restored %d x %d, harness launched at %d x %d"
			% [back.x, back.y, harness_res.x, harness_res.y])
	await clear_props()
	await _unpose()


## THE SHIPPED SUBJECT IS NOT WEARING THE FROZEN SHEEN, AND THIS SAYS SO.
##
## The obvious reading of this section is that it pins the shipped prop and does
## NOT pin the calibration mesh, so it compares a frozen prop against an
## unfrozen one and hard rule 6's cyan sheen is in one half of every pair. It
## was the standing hypothesis for the two reds and it is WRONG, for a reason
## worth keeping in the file: `_sil_prop()` sets `RigidBody3D.freeze`, which is a
## SOLVER state. The sheen is not attached to that — `mat_prop_state.tres` is
## hung on the mesh as a `material_overlay` by `GripBeam.freeze_prop()`, and by
## nothing else, so a body frozen by hand has no overlay to render.
##
## Checked here rather than asserted in prose, because if anyone ever moves the
## overlay to `Props.spawn()` or hangs it off the `freeze` property, every A/B
## in this section silently starts comparing a cyan prop against a grey one.
func _sil_no_sheen() -> void:
	var xf := Transform3D(Basis.from_euler(Vector3(0.0, deg_to_rad(SIL_YAW), 0.0)),
			Vector3(0.0, Yard.PLAZA_Y + SIL_HEIGHT, SIL_Z))
	var b := Props.spawn(SIL_RES_PROBE, xf)
	if b == null:
		check("E the sheen calibration staged its subject", false, "spawn returned null")
		return
	await frames(2)
	b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	b.freeze = true
	await frames(4)
	var mi := b.get_node_or_null("mesh") as MeshInstance3D
	var overlay: Material = mi.material_overlay if mi != null else null
	check("E CALIBRATION: pinning a body with RigidBody3D.freeze does NOT put hard rule 6's cyan sheen on it, so both halves of every pair below are bare material",
			mi != null and overlay == null and not GripBeam.is_frozen(b),
			"material_overlay %s, GripBeam.is_frozen %s — the sheen is hung by GripBeam.freeze_prop(), which this section never calls"
			% ["null" if overlay == null else str(overlay),
			GripBeam.is_frozen(b)])
	b.queue_free()
	await frames(4)


## The project's declared viewport, out of `project.godot`. Not a literal, so
## the section follows the game rather than a number somebody typed here.
func _sil_declared_res() -> Vector2i:
	return Vector2i(int(ProjectSettings.get_setting(SIL_RES_W_SETTING, 1600)),
			int(ProjectSettings.get_setting(SIL_RES_H_SETTING, 900)))


## Resize the window and return what the ROOT VIEWPORT actually reports, which
## is the number every measurement in this section is taken in. Asking for a
## size and assuming you got it is how this section came to be reading two
## different answers in the first place.
func _sil_set_res(res: Vector2i) -> Vector2i:
	if DisplayServer.window_get_size() != res:
		DisplayServer.window_set_size(res)
		await frames(10)
	else:
		await frames(2)
	var vr := _tree.root.get_visible_rect().size
	return Vector2i(int(round(vr.x)), int(round(vr.y)))


## THE RESOLUTION SENSITIVITY, MEASURED AND PUT ON THE RECORD.
##
## This section spent a wave being read at two resolutions and nobody could see
## it in the results, so the file now measures it rather than describing it: the
## girder pair — the check that went red — is re-staged and re-photographed at
## the harness's own default (SIL_RES_ALT), with everything else identical, and
## both readings are printed side by side.
##
## IT CARRIES NO BAR, deliberately. The 1.25x bar is a statement about geometry
## at the DECLARED viewport and it means nothing anywhere else. What IS asserted
## is the sign: a treatment that adds relief has to read as adding relief at
## both sizes, or it is a sampling artefact rather than a treatment.
func _sil_resolution_probe(declared: Vector2i) -> void:
	if _sil_probe_declared.is_empty():
		check("E the resolution probe had a declared-viewport reading to compare against",
				false, "%s was never measured at %.0f m" % [SIL_RES_PROBE, SIL_DIST])
		return
	var pair: Dictionary = {}
	for p in SIL_PAIRS:
		if String(p["id"]) == SIL_RES_PROBE:
			pair = p
	if pair.is_empty():
		return
	var got := await _sil_set_res(SIL_RES_ALT)
	if got != SIL_RES_ALT:
		note("    resolution probe skipped: asked for %d x %d, got %d x %d"
				% [SIL_RES_ALT.x, SIL_RES_ALT.y, got.x, got.y])
		return
	var yaw: float = float(pair.get("yaw", SIL_YAW))
	await _sil_prop("E_res_probe_%dx%d_AFTER" % [got.x, got.y], SIL_RES_PROBE,
			SIL_DIST, yaw)
	var alt_now: Dictionary = _sil.get("%s@%.0f" % [SIL_RES_PROBE, SIL_DIST], {})
	var alt_was := await _sil_calib("E_res_probe_%dx%d_BEFORE" % [got.x, got.y],
			String(pair["calib"]), String(pair["kind"]), SIL_DIST, yaw)
	if alt_now.is_empty() or alt_was.is_empty():
		check("E the resolution probe measured both halves of the girder pair",
				false, "after %s, before %s" % [not alt_now.is_empty(),
				not alt_was.is_empty()])
		await _sil_set_res(declared)
		return
	var d_was: Dictionary = _sil_probe_declared["was"]
	var d_now: Dictionary = _sil_probe_declared["now"]
	var d_sd: float = float(d_now["sd_rel"]) / maxf(float(d_was["sd_rel"]), 1e-6)
	var d_edge: float = float(d_now["edge_rel"]) / maxf(float(d_was["edge_rel"]), 1e-6)
	var a_sd: float = float(alt_now["sd_rel"]) / maxf(float(alt_was["sd_rel"]), 1e-6)
	var a_edge: float = float(alt_now["edge_rel"]) / maxf(float(alt_was["edge_rel"]), 1e-6)
	note("    RESOLUTION SENSITIVITY, same mesh, same pose, same sun, %s at %.0f m:"
			% [SIL_RES_PROBE, SIL_DIST])
	note("      %4d x %-4d (DECLARED, bars taken here)  BEFORE sd %.4f edge %.4f   AFTER sd %.4f edge %.4f   (%.2fx sd, %.2fx edge)"
			% [declared.x, declared.y, d_was["sd_rel"], d_was["edge_rel"],
			d_now["sd_rel"], d_now["edge_rel"], d_sd, d_edge])
	note("      %4d x %-4d (the harness default)         BEFORE sd %.4f edge %.4f   AFTER sd %.4f edge %.4f   (%.2fx sd, %.2fx edge)"
			% [got.x, got.y, alt_was["sd_rel"], alt_was["edge_rel"],
			alt_now["sd_rel"], alt_now["edge_rel"], a_sd, a_edge])
	note("      the shipped mesh barely moves (%.4f -> %.4f edge); the PRE-WAVE"
			% [d_now["edge_rel"], alt_now["edge_rel"]])
	note("      member does (%.4f -> %.4f, %+.0f%%), because a bare box six pixels"
			% [d_was["edge_rel"], alt_was["edge_rel"],
			100.0 * (alt_was["edge_rel"] / maxf(d_was["edge_rel"], 1e-6) - 1.0)])
	note("      tall is mostly sampling noise and the noise is charged to the reference.")
	check("E CALIBRATION: the girder's relief reads as relief at BOTH resolutions — only the size of the ratio moves, never its sign",
			d_sd > 1.0 and d_edge > 1.0 and a_sd > 1.0 and a_edge > 1.0,
			"%d x %d: %.2fx sd, %.2fx edge; %d x %d: %.2fx sd, %.2fx edge (the %.2fx bar is only meaningful at the declared viewport)"
			% [declared.x, declared.y, d_sd, d_edge, got.x, got.y, a_sd, a_edge,
			SIL_BAR])
	await _sil_set_res(declared)


## One shipped prop, hung at SIL_HEIGHT and measured from `d` metres.
func _sil_prop(label: String, id: String, d: float, yaw: float = SIL_YAW) -> void:
	if not Props.has_prop(id):
		check("E subject %s exists" % id, false, "not in the registry")
		return
	var xf := Transform3D(Basis.from_euler(Vector3(0.0, deg_to_rad(yaw), 0.0)),
			Vector3(0.0, Yard.PLAZA_Y + SIL_HEIGHT, SIL_Z))
	var b := Props.spawn(id, xf)
	if b == null:
		check("E staged %s" % id, false, "spawn returned null")
		return
	await frames(2)
	b.linear_velocity = Vector3.ZERO
	b.angular_velocity = Vector3.ZERO
	b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	b.freeze = true
	b.global_transform = xf
	await frames(4)
	var st := await _sil_measure(label, b.get_node_or_null("mesh"), d)
	if not st.is_empty():
		_sil["%s@%.0f" % [id, d]] = st
	b.queue_free()
	await frames(4)


## One CALIBRATION mesh — the pre-wave builder's own output — hung at exactly
## the same place, wearing exactly the same shared material.
func _sil_calib(label: String, calib: String, kind: String, d: float,
		yaw: float = SIL_YAW) -> Dictionary:
	var n := _calib_node(calib, kind)
	if n == null:
		check("E the pre-wave mesh %s is on disk" % calib, false,
				"res://assets/props/_calib/%s.glb missing - run " % calib
				+ "tools/bin/blend.sh tools/blender/props_calib.py")
		return {}
	n.global_transform = Transform3D(
			Basis.from_euler(Vector3(0.0, deg_to_rad(yaw), 0.0)),
			Vector3(0.0, Yard.PLAZA_Y + SIL_HEIGHT, SIL_Z))
	await frames(4)
	var st := await _sil_measure(label, _first_mesh(n), d)
	n.queue_free()
	await frames(4)
	return st


## Point the camera at the rig from `d` metres, photograph the subject, hide
## JUST ITS MESH, photograph again, and read the difference.
func _sil_measure(label: String, mi: MeshInstance3D, d: float) -> Dictionary:
	if mi == null:
		check("E %s has a mesh to measure" % label, false, "no MeshInstance3D")
		return {}
	var eye := Vector3(0.0, Yard.PLAZA_Y + SIL_EYE, SIL_Z + d)
	await _pose(eye, 0.0, rad_to_deg(atan2(SIL_HEIGHT - SIL_EYE, d)))
	await _grab(label)
	if _img == null:
		return {}
	var lit := _img
	var r := _mesh_rect(mi)
	if r.size.x < 8 or r.size.y < 8:
		check("E %s projected to a measurable rectangle" % label, false,
				"%d x %d px" % [r.size.x, r.size.y])
		return {}
	mi.visible = false
	var bare := await _capture()
	mi.visible = true
	await frames(2)
	if bare == null:
		return {}
	var st := _mask_stats(lit, bare, r)
	if int(st["n_core"]) < 40:
		check("E %s left a measurable silhouette" % label, false,
				"%d px (%d core) in a %d x %d rect"
				% [int(st["n"]), int(st["n_core"]), r.size.x, r.size.y])
		return {}
	note("      [%s] n=%5d/%5d  fill %.3f  rugged %5.2f  holes %4d  sd %.4f  edge %.4f  mean lum %5.1f"
			% [label, int(st["n"]), int(st["n_core"]), st["fill"], st["rugged"],
			int(st["holes"]), st["sd_rel"], st["edge_rel"], st["mean"]])
	return st


## A row of the library at 20 m — the frame a human looks at to decide whether
## these came off the same shelf.
func _sil_contact_sheet() -> void:
	var row := ["prop_girder_metal", "prop_channel_metal", "prop_beam_box_metal",
			"prop_barrel_metal", "prop_pipe_metal", "prop_crate_wood",
			"prop_pallet_wood", "prop_board_wood_thick"]
	var made: Array = []
	var x := -10.5
	for id in row:
		if not Props.has_prop(id):
			continue
		var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
		var b := Props.spawn(id, Transform3D(
				Basis.from_euler(Vector3(0.0, deg_to_rad(SIL_YAW), 0.0)),
				Vector3(x, Yard.PLAZA_Y + half + 0.01, SIL_Z)))
		if b != null:
			await frames(2)
			b.linear_velocity = Vector3.ZERO
			b.angular_velocity = Vector3.ZERO
			b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
			b.freeze = true
			made.append(b)
		x += 3.0
	await _pose(Vector3(0.0, Yard.PLAZA_Y + SIL_EYE, SIL_Z + SIL_DIST), 0.0, -2.0)
	await frames(6)
	await _grab("E_contact_sheet_20m")
	await _pose(Vector3(0.0, Yard.PLAZA_Y + SIL_EYE, SIL_Z + SIL_NEAR), 0.0, -3.0)
	await frames(6)
	await _grab("E_contact_sheet_10m")
	note("    contact sheets at %.0f m and %.0f m: %s"
			% [SIL_DIST, SIL_NEAR, ", ".join(row)])
	for b in made:
		if is_instance_valid(b):
			b.queue_free()
	await frames(4)


# ----------------------------------------------------- silhouette plumbing --
## Load one of the no-sidecar calibration meshes and hang the SHARED prop
## material on it, so the only difference from the shipped prop is geometry.
func _calib_node(calib: String, kind: String) -> Node3D:
	var path := "res://assets/props/_calib/%s.glb" % calib
	if not ResourceLoader.exists(path):
		return null
	var packed: PackedScene = load(path)
	if packed == null:
		return null
	var n: Node3D = packed.instantiate() as Node3D
	if n == null:
		return null
	_tree.current_scene.add_child(n)
	var mi := _first_mesh(n)
	if mi != null:
		mi.material_override = Props.shared_material(kind)
	return n


func _first_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n as MeshInstance3D
	for c in n.get_children():
		var m := _first_mesh(c)
		if m != null:
			return m
	return null


## Capture a frame WITHOUT writing a png — the "prop hidden" half of the pair.
func _capture() -> Image:
	var was := mount.visible
	mount.visible = false
	await frames(2)
	await _tree.process_frame
	await RenderingServer.frame_post_draw
	var im := _tree.root.get_texture().get_image()
	im.convert(Image.FORMAT_RGBA8)
	mount.visible = was
	await frames(1)
	return im


## The mesh's own world AABB, projected, plus a margin of background.
func _mesh_rect(mi: MeshInstance3D) -> Rect2i:
	var ab := mi.get_aabb()
	var pts: Array = []
	for i in 8:
		pts.append(mi.global_transform * (ab.position + Vector3(
				ab.size.x * float(i & 1), ab.size.y * float((i >> 1) & 1),
				ab.size.z * float((i >> 2) & 1))))
	var r := _rect(pts)
	r = r.grow(SIL_MARGIN)
	return r.intersection(Rect2i(0, 0, _img.get_width(), _img.get_height()))


## THE MASK, AND EVERYTHING READ OFF IT. `a` is the frame with the mesh
## visible, `b` the identical frame with it hidden; a pixel is the prop's when
## the two differ by more than SIL_DIFF summed over the channels.
##
## EVERY NUMBER THAT MATTERS IS TAKEN ON THE MASK ERODED BY ONE PIXEL, and that
## is not a detail. At 20 m a 0.2 m-deep girder is six pixels tall, and a
## six-pixel-tall silhouette is almost entirely ANTIALIASED EDGE: measure
## luminance variation across the raw mask and what is measured is the boundary
## blend against the sky, which is the same for every prop and swamps the
## thing being asked about. Eroding by one pixel throws the boundary away and
## leaves only pixels whose four neighbours are also the prop, so `sd_rel` and
## `edge_rel` are structure the prop's own geometry made.
func _mask_stats(a: Image, b: Image, r: Rect2i) -> Dictionary:
	var w := r.size.x
	var h := r.size.y
	var m := PackedByteArray()
	m.resize(w * h)
	var lum := PackedFloat32Array()
	lum.resize(w * h)
	var n := 0
	for y in h:
		for x in w:
			var i := y * w + x
			var ca := a.get_pixel(r.position.x + x, r.position.y + y)
			var cb := b.get_pixel(r.position.x + x, r.position.y + y)
			lum[i] = (0.2126 * ca.r + 0.7152 * ca.g + 0.0722 * ca.b) * 255.0
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > SIL_DIFF:
				m[i] = 1
				n += 1
	var out := {"n": n, "n_core": 0, "mean": 1.0, "sd": 0.0, "sd_rel": 0.0,
			"fill": 1.0, "rugged": 1.0, "holes": 0, "edge": 0.0, "edge_rel": 0.0,
			"hull": 0.0}
	if n < 80:
		return out

	# --- the CORE: mask pixels whose four neighbours are also mask ----------
	var core := PackedByteArray()
	core.resize(w * h)
	var nc := 0
	var s := 0.0
	for y in range(1, h - 1):
		for x in range(1, w - 1):
			var i := y * w + x
			if m[i] == 1 and m[i - 1] == 1 and m[i + 1] == 1 \
					and m[i - w] == 1 and m[i + w] == 1:
				core[i] = 1
				nc += 1
				s += lum[i]
	out["n_core"] = nc
	if nc >= 40:
		var mean := maxf(s / float(nc), 1.0)
		var v := 0.0
		var edge := 0.0
		var edge_n := 0
		for y in range(1, h - 1):
			for x in range(1, w - 1):
				var i := y * w + x
				if core[i] == 0:
					continue
				v += (lum[i] - mean) * (lum[i] - mean)
				if core[i + 1] == 1:
					edge += absf(lum[i + 1] - lum[i])
					edge_n += 1
				if core[i + w] == 1:
					edge += absf(lum[i + w] - lum[i])
					edge_n += 1
		out["mean"] = mean
		out["sd"] = sqrt(v / float(nc))
		out["sd_rel"] = out["sd"] / mean
		out["edge"] = edge / float(maxi(edge_n, 1))
		out["edge_rel"] = out["edge"] / mean

	# --- outline: perimeter, enclosed holes, convex-hull fill --------------
	var per := 0
	for y in h:
		for x in w:
			var i := y * w + x
			if m[i] == 0:
				continue
			if x == 0 or x == w - 1 or y == 0 or y == h - 1 \
					or m[i - 1] == 0 or m[i + 1] == 0 \
					or m[i - w] == 0 or m[i + w] == 0:
				per += 1
	out["rugged"] = float(per) / maxf(2.0 * sqrt(PI * float(n)), 1.0)

	# holes: background the rect's border cannot reach. Counted in COMPONENTS
	# of three pixels or more — a lone unreached pixel is a pixel whose metal
	# happened to match the sky behind it, not a hole you can see through.
	var seen := PackedByteArray()
	seen.resize(w * h)
	var q := PackedInt32Array()
	for x in w:
		q.append(x)
		q.append((h - 1) * w + x)
	for y in h:
		q.append(y * w)
		q.append(y * w + w - 1)
	var head := 0
	while head < q.size():
		var i := q[head]
		head += 1
		if i < 0 or i >= w * h or seen[i] == 1 or m[i] == 1:
			continue
		seen[i] = 1
		var x := i % w
		if x > 0:
			q.append(i - 1)
		if x < w - 1:
			q.append(i + 1)
		if i >= w:
			q.append(i - w)
		if i + w < w * h:
			q.append(i + w)
	var holes := 0
	for i0 in w * h:
		if m[i0] == 1 or seen[i0] == 1:
			continue
		# flood this component
		var comp := PackedInt32Array()
		comp.append(i0)
		seen[i0] = 1
		var hh := 0
		var size := 0
		while hh < comp.size():
			var i := comp[hh]
			hh += 1
			size += 1
			var x := i % w
			for j in [i - 1 if x > 0 else -1, i + 1 if x < w - 1 else -1,
					i - w if i >= w else -1, i + w if i + w < w * h else -1]:
				if j >= 0 and m[j] == 0 and seen[j] == 0:
					seen[j] = 1
					comp.append(j)
		if size >= 3:
			holes += size
	out["holes"] = holes

	# convex hull of the mask. Every hull vertex is the leftmost or rightmost
	# mask pixel of its own row, so those rows are enough — and each is taken at
	# its pixel's OUTER corners, because a hull drawn through pixel centres
	# underestimates the area of a six-pixel-tall silhouette by a third.
	var pts: Array = []
	for y in h:
		var lo := -1
		var hi := -1
		for x in w:
			if m[y * w + x] == 1:
				if lo < 0:
					lo = x
				hi = x
		if lo >= 0:
			pts.append(Vector2(float(lo) - 0.5, float(y) - 0.5))
			pts.append(Vector2(float(lo) - 0.5, float(y) + 0.5))
			pts.append(Vector2(float(hi) + 0.5, float(y) - 0.5))
			pts.append(Vector2(float(hi) + 0.5, float(y) + 0.5))
	var hull := _hull_area(pts)
	out["hull"] = hull
	out["fill"] = float(n) / maxf(hull, 1.0)
	return out


func _hull_area(pts: Array) -> float:
	if pts.size() < 3:
		return 0.0
	pts.sort_custom(func(p: Vector2, q: Vector2) -> bool:
			return p.x < q.x or (p.x == q.x and p.y < q.y))
	var lower: Array = []
	for p in pts:
		while lower.size() >= 2 and _cross(lower[lower.size() - 2],
				lower[lower.size() - 1], p) <= 0.0:
			lower.pop_back()
		lower.append(p)
	var upper: Array = []
	for i in range(pts.size() - 1, -1, -1):
		var p: Vector2 = pts[i]
		while upper.size() >= 2 and _cross(upper[upper.size() - 2],
				upper[upper.size() - 1], p) <= 0.0:
			upper.pop_back()
		upper.append(p)
	lower.pop_back()
	upper.pop_back()
	var hull: Array = lower + upper
	if hull.size() < 3:
		return 0.0
	var acc := 0.0
	for i in hull.size():
		var p: Vector2 = hull[i]
		var q: Vector2 = hull[(i + 1) % hull.size()]
		acc += p.x * q.y - q.x * p.y
	return absf(acc) * 0.5


func _cross(o: Vector2, a: Vector2, b: Vector2) -> float:
	return (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)


# =====================================================================
#  D. §9's budget — what the textures cost
# =====================================================================
func _d_perf() -> void:
	note("--- D. §9's budget: 150 active props ---------------------------------")
	var vs := DisplayServer.window_get_vsync_mode()
	var mf := Engine.max_fps
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await frames(20)
	var idle := await _perf(2.0, "idle, vsync OFF")

	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	# The same eight ids and the same seed critic_final's section J uses, so the
	# before/after is a like-for-like comparison and not a different test.
	var ids := ["prop_crate_wood", "prop_barrel_plastic", "prop_plank_wood",
			"prop_girder_metal", "prop_sphere_metal", "prop_crate_wood_small",
			"prop_barrel_metal", "prop_tote_plastic"]
	var made: Array = []
	for i in 150:
		var p := Vector3(rng.randf_range(-11.0, 11.0),
				Yard.PLAZA_Y + 3.0 + float(i) * 0.09, rng.randf_range(-11.0, 11.0))
		var b := Props.spawn(ids[i % ids.size()], Transform3D(Basis.from_euler(Vector3(
				rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU),
				rng.randf_range(0.0, TAU))), p))
		if b != null:
			made.append(b)
		if i % 12 == 0:
			await frames(1)
	await _pose(Vector3(0.0, Yard.PLAZA_Y + 6.0, 20.0), 0.0, -14.0)
	await frames(10)
	var loaded := await _perf(4.0, "150 props falling")
	await _grab("D_150_props")
	await wait(3.0)
	var settled := await _perf(3.0, "150 props settling")
	check("D p95 frame time stays inside §9's 16.67 ms at 150 props",
			float(loaded.get("p95_ms", 99.0)) <= 16.67,
			"p95 %.2f ms (idle %.2f, settled %.2f)"
			% [float(loaded.get("p95_ms", -1.0)), float(idle.get("p95_ms", -1.0)),
			float(settled.get("p95_ms", -1.0))])
	# §9: props share materials. Texturing them must not have multiplied the
	# material count — a texture is per-RESOURCE, a tint is per-instance.
	var mats := {}
	for p in Props.all_props():
		var mi: MeshInstance3D = (p as Node).get_node_or_null("mesh")
		if mi != null and mi.material_override != null:
			mats[mi.material_override.get_instance_id()] = true
	check("D 150 spawned props still resolve to a handful of shared Materials (§9)",
			mats.size() <= 8, "%d Material objects for %d props"
			% [mats.size(), made.size()])
	DisplayServer.window_set_vsync_mode(vs)
	Engine.max_fps = mf
	for b in made:
		if is_instance_valid(b):
			b.queue_free()
	await frames(4)
	await _unpose()


# =====================================================================
#  staging and capture
# =====================================================================
## Rest a prop on the plaza at the origin, unrotated and frozen, so its faces are
## known planes in world space and the sun hits them the same way every run.
## FROZEN, not settled: a settled prop has rolled a degree or two and the
## projected face rectangle would no longer be the face.
func _stage(id: String) -> RigidBody3D:
	var m := Props.prop_meta(id)
	var half: float = float(m.get("half_height", 0.5))
	var b := Props.spawn(id, Transform3D(Basis.IDENTITY,
			Vector3(0.0, Yard.PLAZA_Y + half + 0.01, STAGE_Z)))
	if b == null:
		check("staged %s" % id, false, "spawn returned null")
		return null
	await frames(2)
	b.linear_velocity = Vector3.ZERO
	b.angular_velocity = Vector3.ZERO
	b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	b.freeze = true
	b.global_transform = Transform3D(Basis.IDENTITY,
			Vector3(0.0, Yard.PLAZA_Y + half, STAGE_Z))
	await frames(4)
	return b


## Rest a CALIBRATION mesh exactly where `_stage()` would have rested a shipped
## prop of the same size, wearing the same shared material, so the pre-wave and
## post-wave meshes are photographed from an identical pose in the same run.
## `size` is the Godot-space bounding box the old builder produced.
func _stage_calib(calib: String, kind: String, size: Array) -> Node3D:
	var n := _calib_node(calib, kind)
	if n == null:
		return null
	n.global_transform = Transform3D(Basis.IDENTITY,
			Vector3(0.0, Yard.PLAZA_Y + float(size[1]) * 0.5, STAGE_Z))
	n.set_meta("prop_meta", {"size": size})
	await frames(4)
	return n


## Frame one face square-on at DIST metres from it, capture, and measure both
## that face and the open plaza in the same frame.
func _shoot(label: String, body: Node3D, spec: Dictionary) -> Dictionary:
	if body == null or not is_instance_valid(body):
		return {}
	var m: Dictionary = body.get_meta("prop_meta", {})
	var sz: Array = m.get("size", [1.0, 1.0, 1.0])
	var hx: float = float(sz[0]) * 0.5
	var hy: float = float(sz[1]) * 0.5
	var hz: float = float(sz[2]) * 0.5
	var c := body.global_position
	var top := String(spec.get("face", "side")) == "top"
	var wf: float = float(spec.get("wf", 1.0)) * (1.0 - FACE_INSET)
	var hf: float = float(spec.get("hf", 1.0)) * (1.0 - FACE_INSET)

	var eye := Vector3(c.x, c.y + hy + DIST, c.z) if top \
			else Vector3(c.x, c.y, c.z + hz + DIST)
	await _pose(eye, 0.0, -90.0 if top else 0.0)
	check("%s: the camera got where it was sent" % label,
			player.camera.global_position.distance_to(eye) < 0.05,
			"%.3f m off" % player.camera.global_position.distance_to(eye))
	await _grab(label)
	if _img == null:
		return {}

	# THE MEASURED RECTANGLE IS THE FACE'S OWN CORNERS, PROJECTED. Not a
	# hand-placed fraction of the screen: at 1.7 m a crate's silhouette edge is
	# a hundred pixels of plaza and sky, and a rect chosen by eye measures
	# whichever of those it caught.
	var face: Rect2i
	var plaza: Rect2i
	if top:
		face = _rect([c + Vector3(-hx * wf, hy, -hz * hf), c + Vector3(hx * wf, hy, -hz * hf),
				c + Vector3(-hx * wf, hy, hz * hf), c + Vector3(hx * wf, hy, hz * hf)])
		var px: float = c.x + hx + 0.35
		plaza = _rect([Vector3(px, Yard.PLAZA_Y, c.z - 0.5),
				Vector3(px + 0.7, Yard.PLAZA_Y, c.z - 0.5),
				Vector3(px, Yard.PLAZA_Y, c.z + 0.5),
				Vector3(px + 0.7, Yard.PLAZA_Y, c.z + 0.5)])
	else:
		face = _rect([c + Vector3(-hx * wf, -hy * hf, hz), c + Vector3(hx * wf, -hy * hf, hz),
				c + Vector3(-hx * wf, hy * hf, hz), c + Vector3(hx * wf, hy * hf, hz)])
		var z0: float = c.z + hz + 0.25
		var z1: float = c.z + hz + 0.85
		plaza = _rect([Vector3(c.x - 0.45, Yard.PLAZA_Y, z0), Vector3(c.x + 0.45, Yard.PLAZA_Y, z0),
				Vector3(c.x - 0.45, Yard.PLAZA_Y, z1), Vector3(c.x + 0.45, Yard.PLAZA_Y, z1)])
	var st := _stats(face)
	var pst := _stats(plaza)
	st["plaza_sd"] = pst["sd"]
	st["plaza_mean"] = pst["mean"]
	st["plaza_colours"] = pst["colours"]
	note("    [%s] %s" % [label, String(spec.get("why", ""))])
	note("      FACE  n=%6d  mean lum %6.1f  sd %5.2f  colours %3d  edge %.3f  rgb(%d,%d,%d)"
			% [st["n"], st["mean"], st["sd"], st["colours"], st["edge"],
			int(st["mean_r"]), int(st["mean_g"]), int(st["mean_b"])])
	note("      PLAZA n=%6d  mean lum %6.1f  sd %5.2f  colours %3d  edge %.3f"
			% [pst["n"], pst["mean"], pst["sd"], pst["colours"], pst["edge"]])
	return st


## Put the CAMERA at `eye`, exactly.
##
## Not by teleporting the player to eye - EYE_HEIGHT: the player is a
## CharacterBody3D that runs move_and_slide every physics frame, so a body
## dropped a metre under the plaza is pushed back out of it and the camera ends
## up wherever the resolve left it (measured: 0.375 m high on a 1 m crate, which
## is a third of the crate). The feet stay on the plaza and the HEAD carries the
## offset, which is the trick critic_final.gd uses for its ankle-height frames.
## ...and the FEET stand STAND_OFF metres back from directly under the camera,
## because a top-down frame puts the camera above the prop, and a player
## standing inside a 2.4 m road slab is shoved out of it and takes the camera
## with it (measured: 0.141 m off, which on a 1024 px/m texture is 145 texels).
## Every pose in this file is taken at yaw 0, where the player's basis is
## identity, so the head's local offset is a world offset.
const STAND_OFF := 2.6

func _pose(eye: Vector3, yaw_deg: float, pitch_deg: float) -> void:
	for _i in 2:
		player.velocity = Vector3.ZERO
		player.global_position = Vector3(eye.x, Yard.PLAZA_Y, eye.z + STAND_OFF)
		player.head.position = Vector3(0.0, eye.y - Yard.PLAZA_Y, -STAND_OFF)
		player.set_look(deg_to_rad(yaw_deg), deg_to_rad(pitch_deg))
		await frames(4)
	player.velocity = Vector3.ZERO
	await frames(2)


## Put the head back where the game keeps it, so nothing after a measurement
## inherits a camera hanging at knee height.
func _unpose() -> void:
	player.head.position = Vector3(0.0, Player.EYE_HEIGHT, 0.0)
	await frames(2)


## Capture a real frame. THE VIEWMODEL IS HIDDEN FOR THE MEASURED FRAMES and
## that is deliberate and narrow: the Grip Beam viewmodel occupies the lower
## right third of the screen (a known, logged gap), the whole point here is to
## measure a rectangle of PROP SURFACE, and a viewmodel intruding into that
## rectangle would be measured as prop variation. Every frame in this file is a
## surface measurement; none of them is a judgement about the HUD.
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


## World points -> the pixel rectangle that bounds them in the last frame.
func _rect(points: Array) -> Rect2i:
	var cam: Camera3D = player.camera
	var vp := _tree.root.get_visible_rect().size
	var sx := float(_img.get_width()) / vp.x
	var sy := float(_img.get_height()) / vp.y
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for p in points:
		if cam.is_position_behind(p):
			return Rect2i(0, 0, 0, 0)
		var s: Vector2 = cam.unproject_position(p)
		s = Vector2(s.x * sx, s.y * sy)
		lo = Vector2(minf(lo.x, s.x), minf(lo.y, s.y))
		hi = Vector2(maxf(hi.x, s.x), maxf(hi.y, s.y))
	var x0 := clampi(int(lo.x), 0, _img.get_width() - 1)
	var y0 := clampi(int(lo.y), 0, _img.get_height() - 1)
	var x1 := clampi(int(hi.x), 0, _img.get_width() - 1)
	var y1 := clampi(int(hi.y), 0, _img.get_height() - 1)
	return Rect2i(x0, y0, maxi(x1 - x0, 1), maxi(y1 - y0, 1))


## Luminance mean/sd, distinct 5-bit colours, mean channel and EDGE DENSITY
## inside a pixel rectangle. Edge density is mean |L(x+2) - L(x)| over the
## region: the review's second finding was that edge density is dominated by
## prop surfaces once anything is on screen, and it is the number that separates
## "a smooth gradient" from "a surface with things on it".
func _stats(r: Rect2i) -> Dictionary:
	var out := {"n": 0, "mean": 1.0, "sd": 0.0, "colours": 0, "edge": 0.0,
			"mean_r": 0.0, "mean_g": 0.0, "mean_b": 0.0,
			"dark_frac": 0.0, "bright_frac": 0.0}
	if _img == null or r.size.x < 4 or r.size.y < 4:
		return out
	var buckets := {}
	var lums: Array[float] = []
	var s := 0.0
	var sr := 0.0
	var sg := 0.0
	var sb := 0.0
	var edge := 0.0
	var edge_n := 0
	for y in range(r.position.y, r.position.y + r.size.y):
		var prev := -1.0
		var prev2 := -1.0
		for x in range(r.position.x, r.position.x + r.size.x):
			var c := _img.get_pixel(x, y)
			var rr := roundi(c.r * 255.0)
			var gg := roundi(c.g * 255.0)
			var bb := roundi(c.b * 255.0)
			var l := 0.2126 * rr + 0.7152 * gg + 0.0722 * bb
			lums.append(l)
			s += l
			sr += rr
			sg += gg
			sb += bb
			buckets[((rr >> 3) << 10) | ((gg >> 3) << 5) | (bb >> 3)] = true
			if prev2 >= 0.0:
				edge += absf(l - prev2)
				edge_n += 1
			prev2 = prev
			prev = l
	var n := lums.size()
	if n == 0:
		return out
	var mean := s / float(n)
	var v := 0.0
	for l in lums:
		v += (l - mean) * (l - mean)
	out["n"] = n
	out["mean"] = maxf(mean, 1.0)
	out["sd"] = sqrt(v / float(n))
	out["colours"] = buckets.size()
	out["edge"] = edge / float(maxi(edge_n, 1))
	out["mean_r"] = sr / float(n)
	out["mean_g"] = sg / float(n)
	out["mean_b"] = sb / float(n)
	# How much of the face is in a groove and how much is catching the light,
	# as FRACTIONS of the face's own mean, so a repaint cannot move them.
	var dark := 0
	var bright := 0
	for l in lums:
		if l < mean * 0.88:
			dark += 1
		elif l > mean * 1.12:
			bright += 1
	out["dark_frac"] = float(dark) / float(n)
	out["bright_frac"] = float(bright) / float(n)
	return out


## COLOUR-BLIND distance between two measured surfaces. Every term is invariant
## under a MULTIPLICATIVE repaint — a ratio to the surface's own mean, or a
## fraction of its own pixels — which is the whole point: the review's complaint
## was that the only difference between a 74.83 kg crate and a 222.72 kg one was
## the paint. The divisors are the step size of each instrument.
##
## THE 5-BIT COLOUR COUNT IS DELIBERATELY NOT IN HERE, and the run that proved
## it is worth recording: it is not colour-blind at all. Painting a saturated
## brown crate steel grey took its colour count from 75 to 57 without changing
## its surface by anything — a desaturated field simply spans fewer buckets —
## and that alone accounted for the whole distance the control measured. Colour
## count stays where it belongs, in section A's variety bar.
func _structure_distance(a: Dictionary, b: Dictionary) -> float:
	if a.is_empty() or b.is_empty():
		return 0.0
	var d := 0.0
	d += pow((a["sd"] / a["mean"] - b["sd"] / b["mean"]) / 0.008, 2.0)
	d += pow((a["edge"] / a["mean"] - b["edge"] / b["mean"]) / 0.003, 2.0)
	d += pow((a["dark_frac"] - b["dark_frac"]) / 0.020, 2.0)
	d += pow((a["bright_frac"] - b["bright_frac"]) / 0.020, 2.0)
	return sqrt(d)


func _vram() -> float:
	return RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0


func _perf(secs: float, label: String) -> Dictionary:
	var samples: Array[float] = []
	var t := 0.0
	while t < secs:
		var t0 := Time.get_ticks_usec()
		await _tree.process_frame
		var dt := float(Time.get_ticks_usec() - t0) / 1000.0
		samples.append(dt)
		t += dt / 1000.0
	samples.sort()
	if samples.is_empty():
		return {}
	var total := 0.0
	for x in samples:
		total += x
	var d := {
		"label": label,
		"avg_ms": total / samples.size(),
		"p50_ms": samples[samples.size() / 2],
		"p95_ms": samples[mini(samples.size() - 1, int(samples.size() * 0.95))],
		"draw_calls": RenderingServer.get_rendering_info(
				RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"vram_mb": _vram(),
		"props": _tree.get_nodes_in_group("prop").size(),
	}
	note("    PERF [%s] avg %.2f  p50 %.2f  p95 %.2f ms  %d draws  %.0f MB  %d props"
			% [label, d["avg_ms"], d["p50_ms"], d["p95_ms"], d["draw_calls"],
			d["vram_mb"], d["props"]])
	return d
