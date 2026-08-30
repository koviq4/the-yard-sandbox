extends ToolScenario
## HARD RULE 4 ON THE THIRD-PERSON GRIP BEAM — "no pure black and no pure white".
##
## A §9 review measured a live breach and named the frame:
##
##   critic_final_D02, the third-person carry of a LIGHT prop:
##     185 px above #f2f3f0, 25 of them PURE #ffffff,
##     inside a 55 x 92 px box at (734,424)..(788,515), centroid (750,449).
##   critic_final_D01, the HEAVY carry in the same view:
##     322 px above #f2f3f0, 0 of them pure white.
##
## and diagnosed it as additive crowding: the beam's hoops and grip collars are
## additive on one shared material, third person looks down the beam's own axis
## so they all project as concentric circles about one centre, and where several
## land on the same screen ring the sum passes 1.0. Green and blue clip first
## with red lagging, which matches the beam's red-starved palette.
##
## An earlier wave already fixed the END-ON CROWDING case with
## GripBeam.RING_CROWD_GAIN, which conserves the total additive energy as the
## hoop count goes 4 -> 8 with load. This is the other case, and both ends of it
## are measured here: the LIGHT carry must reach zero pure white, and the HEAVY
## carry must come down off 322 px above the §2.4 ceiling.
##
## WHAT MAKES THIS FILE MORE THAN A PIXEL COUNT: it takes the frame apart. The
## same pose is photographed with each additive group hidden in turn — the
## travelling hoops, the grip collars, the core, the halo — so the breach is
## ATTRIBUTED rather than guessed at, and the attribution is re-run every time.

const CARRY := 5.2               ## critic_final's own carry distance
const HEAVY := "prop_ramp_concrete"
const LIGHT := "prop_plank_wood_short"

## THE SWEEP. beam.gdshader's own header says where the headroom is: "#3db8f2 is
## red-starved (linear r = 0.047), which is what lets the beam blow past the glow
## threshold on luminance while its RED channel stays far below 255 - i.e. it
## blooms without ever producing the pure white hard rule 4 forbids. Keep any
## energy increase on the blue-dominant colours."
##
## Pure white needs ALL THREE channels at 255, and so does §2.4's #f2f3f0
## ceiling. The hoops' hot centre line is `core_color`, a near-white #d0f0ff, and
## it is the only thing in the beam that carries a big RED component. So the
## sweep runs the ring's core_color from that white toward the beam's own blue,
## with an energy-only candidate as the control — because dimming is the obvious
## lever and it costs beam pixels, which are the weight channel's read.
const SWEEP := [
	{"name": "AS SHIPPED        (.16,.50,1) e0.72", "core": Vector3(0.16, 0.50, 1.0), "energy": 0.72},
	# THE DEFECT, REINTRODUCED. This is the core_color the material carried when
	# the review measured the breach, and the two checks at the bottom of run()
	# assert it still produces one. If it ever stops, the bars above have stopped
	# measuring anything.
	{"name": "REINTRODUCED      #d0f0ff e0.72", "core": Vector3(0.63076, 0.87137, 1.0), "energy": 0.72},
	# ...and the control that proves the lever is the COLOUR and not the energy.
	{"name": "control: dim only #d0f0ff e0.55", "core": Vector3(0.63076, 0.87137, 1.0), "energy": 0.55},
	{"name": "half way          (.40,.72,1) e0.72", "core": Vector3(0.40, 0.72, 1.0), "energy": 0.72},
	{"name": "one step short    (.25,.60,1) e0.72", "core": Vector3(0.25, 0.60, 1.0), "energy": 0.72},
]

var _img: Image = null
var _rows: Array = []
var _ring_mat: ShaderMaterial = null


func run() -> void:
	await boot()
	note("=== BEAM WHITE — hard rule 4 on the third-person carry ===")
	await clear_props()
	await pick_tool("Grip Beam")
	await _third_person()

	_ring_mat = load("res://assets/materials/mat_beam_ring.tres") as ShaderMaterial
	check("the ring material loaded", _ring_mat != null)
	await _case("heavy", HEAVY)
	await _case("light", LIGHT)

	note("--- the attribution, both carries ------------------------------------")
	note("    %-28s %8s %8s %10s" % ["frame", "#ffffff", ">#f2f3f0", "brightest"])
	for r in _rows:
		note("    %-28s %8d %8d %10.1f" % [r["label"], r["white"], r["over"], r["max"]])

	var lw := _row("light: everything on")
	var hw := _row("heavy: everything on")
	check("D02's breach is closed: the LIGHT third-person carry has no pure white",
			int(lw.get("white", 999)) == 0,
			"%d pure #ffffff, %d above #f2f3f0" % [lw.get("white", -1), lw.get("over", -1)])
	check("...and the HEAVY carry has none either",
			int(hw.get("white", 999)) == 0,
			"%d pure #ffffff, %d above #f2f3f0" % [hw.get("white", -1), hw.get("over", -1)])
	# §2.4's ceiling is #f2f3f0 and the review's heavy carry sat 322 px over it.
	# The beam is allowed to be the brightest thing in the game (§4 gives it the
	# glow) but it may not sit ON the ceiling by the hundred.
	check("...and neither carry parks hundreds of pixels above §2.4's ceiling",
			int(lw.get("over", 9999)) <= 40 and int(hw.get("over", 9999)) <= 40,
			"light %d, heavy %d above #f2f3f0" % [lw.get("over", -1), hw.get("over", -1)])

	# THE DEFECT, REINTRODUCED AND RE-CAUGHT, ON EVERY RUN. The sweep above puts
	# the pre-fix core_color back on the shared material for nine frames of the
	# same live carry; if that no longer produces the breach the review measured,
	# these bars are not bars.
	for tag in ["light", "heavy"]:
		var bad := _row("%s | REINTRODUCED      #d0f0ff e0.72" % tag)
		var good := _row("%s | AS SHIPPED        (.16,.50,1) e0.72" % tag)
		note("    %-6s  shipped %d white / %d over   <-  reintroduced %d white / %d over"
				% [tag, good.get("white", -1), good.get("over", -1),
				bad.get("white", -1), bad.get("over", -1)])
	var rl := _row("light | REINTRODUCED      #d0f0ff e0.72")
	var sl := _row("light | AS SHIPPED        (.16,.50,1) e0.72")
	# HARD RULE 4 SAYS "NO PURE WHITE", SO THE CALIBRATION IS "ANY", NOT "TWENTY".
	#
	# This asked for >= 20 white pixels until the third-person camera moved, and
	# the count fell to 7 for a reason this file's own header predicts: the breach
	# is END-ON ADDITIVE CROWDING — "third person looks down the beam's own axis
	# so the hoops all project as concentric circles about one centre". The camera
	# now sits 1.25 m to the side and 0.80 m above the head instead of 0.62/0.16
	# (see Player.TP_SHOULDER and tests/scenarios/tp_camera_tune.gd), so it is no
	# longer ON that axis and fewer hoops land on the same screen ring. The
	# mechanism is intact and so is the breach; only its size moved.
	#
	# The replacement is a THREE-part claim and is anchored at both ends, which
	# the bare count was not: the old colour breaches, the shipped colour does
	# not, and the old colour also parks a crowd of pixels on §2.4's ceiling that
	# the shipped one does not. A calibration that only counted the bad case would
	# have passed just as happily if the shipped case had started breaching too.
	check("CALIBRATION: putting the old #d0f0ff hot line back breaks hard rule 4 again",
			int(rl.get("white", 0)) > 0 and int(sl.get("white", 1)) == 0
					and int(rl.get("over", 0)) >= int(sl.get("over", 0)) + 20,
			"pre-fix core_color: %d pure #ffffff and %d above #f2f3f0; shipped: "
			% [rl.get("white", -1), rl.get("over", -1)]
			+ "%d and %d" % [sl.get("white", -1), sl.get("over", -1)])
	# ...AND THE CONTROL THAT PROVES THE LEVER IS THE COLOUR AND NOT THE ENERGY.
	#
	# READ ON §2.4's CEILING, NOT ON PURE WHITE, AND THAT IS DELIBERATE. Dimming
	# the old colour 24% sits right at the edge of producing a pure-white pixel —
	# measured across two runs of this file it gave 1 and then 0 — because the
	# hoops TRAVEL and the worst of nine samples depends on where the train was.
	# A check that flips on the phase of an animation is worse than no check.
	# What is NOT phase-marginal, on either carry and on both runs, is that the
	# dimmed old colour still parks pixels above #f2f3f0 (7-15 of them) where the
	# shipped colour parks none at all. Same claim — dimming does not fix it —
	# read off the clause of hard rule 4 that has a signal.
	var cl := _row("light | control: dim only #d0f0ff e0.55")
	var ch := _row("heavy | control: dim only #d0f0ff e0.55")
	var sh := _row("heavy | AS SHIPPED        (.16,.50,1) e0.72")
	var dim_over: int = int(cl.get("over", 0)) + int(ch.get("over", 0))
	var ship_over: int = int(sl.get("over", 9)) + int(sh.get("over", 9))
	check("CALIBRATION: ...and dimming it 24% instead does NOT fix it",
			dim_over >= 5 and ship_over == 0,
			"at energy 0.55 the old colour still puts %d px above #f2f3f0 across "
			% dim_over + "the two carries (peaks %.1f / %.1f); the shipped colour "
			% [float(cl.get("max", -1.0)), float(ch.get("max", -1.0))]
			+ "puts %d (peaks %.1f / %.1f)"
			% [ship_over, float(sl.get("max", -1.0)), float(sh.get("max", -1.0))])
	note("beam_white complete: %d frames" % shots.size())


func _row(label: String) -> Dictionary:
	for r in _rows:
		if String(r["label"]) == label:
			return r
	return {}


# =====================================================================
#  one carry, taken apart
# =====================================================================
func _case(tag: String, id: String) -> void:
	note("--- %s: %s -----------------------------------------------------" % [tag, id])
	var body := await place(id, 0.0, 0.0)
	await _carry(body, CARRY)
	check("%s latched" % tag, beam.held_body() == body, "held=%s" % [beam.held_body()])
	player.look_at_point(body.global_position)
	await frames(4)
	note("    %.2f kg, mass_load %.3f, view_blend %.2f"
			% [body.mass, GripBeam.mass_load(body.mass), player.view_blend()])

	await _measure("%s: everything on" % tag, "%s_01_all" % tag)
	# One group at a time, so the sum is attributed and not guessed at.
	_show(beam._rings, false)
	await _measure("%s: hoops hidden" % tag, "%s_02_no_hoops" % tag)
	_show(beam._rings, true)
	_show(beam._collars, false)
	await _measure("%s: collars hidden" % tag, "%s_03_no_collars" % tag)
	_show(beam._collars, true)
	_show(beam._core_segs, false)
	await _measure("%s: core hidden" % tag, "%s_04_no_core" % tag)
	_show(beam._core_segs, true)
	_show(beam._halo_segs, false)
	await _measure("%s: halo hidden" % tag, "%s_05_no_halo" % tag)
	_show(beam._halo_segs, true)
	await frames(2)

	# --- the sweep, on the SAME carry, so nothing but the material moves ----
	if _ring_mat != null:
		var base_core: Vector3 = _ring_mat.get_shader_parameter("core_color")
		var base_energy: float = float(_ring_mat.get_shader_parameter("energy"))
		for c in SWEEP:
			_ring_mat.set_shader_parameter("core_color", c["core"])
			_ring_mat.set_shader_parameter("energy", c["energy"])
			await _measure("%s | %s" % [tag, c["name"]], "")
		_ring_mat.set_shader_parameter("core_color", base_core)
		_ring_mat.set_shader_parameter("energy", base_energy)
		await frames(2)

	await _drop()
	await frames(4)
	if is_instance_valid(body):
		body.queue_free()
	await frames(4)


## Hide or restore one additive group WITHOUT going through the tool, so the
## carry itself is untouched: the beam keeps updating, the prop keeps being
## held, and only what reaches the framebuffer changes.
## `visible` cannot be used for this: the beam rewrites it every frame for the
## hoops that are not live at the current load. The group is moved out of the
## camera's cull mask instead, which nothing in the tool touches.
func _show(group: Array, on: bool) -> void:
	for mi in group:
		if is_instance_valid(mi):
			(mi as MeshInstance3D).layers = 1 if on else (1 << 18)


## MEASURED OVER A WHOLE CYCLE OF THE BEAM'S OWN ANIMATION, and the run that
## forced that is worth recording: the first version of this file took ONE frame
## per configuration and reported that hiding the hoops made the breach WORSE
## (0 pure white -> 6, 60 -> 117). That is not physical for an additive layer.
## The hoops TRAVEL — RING_SPEED is 0.80 runs of the beam per second, and the
## shader ripples on top — so two single frames taken a few hundred milliseconds
## apart are two different pictures, and the "attribution" was measuring the
## phase of the animation rather than the contribution of the group.
##
## Every number below is therefore the WORST of `SAMPLES` frames spread across
## CYCLE seconds, which is a full pass of the hoop train plus a margin. The
## window is the beam's own grab point +- HALF px: every bright pixel any
## configuration produced in the earlier full-frame scans landed inside a
## 106 x 137 box there, and scanning 1600 x 900 two hundred times in GDScript is
## minutes of wall clock for pixels that are provably sky.
const CYCLE := 1.45
const SAMPLES := 9
const HALF := 240


func _measure(label: String, shot_label: String) -> void:
	var white := 0
	var over := 0
	var mx := 0.0
	var lo := Vector2i(1 << 20, 1 << 20)
	var hi := Vector2i(-1, -1)
	var took := false
	for k in SAMPLES:
		await wait(CYCLE / float(SAMPLES))
		await _tree.process_frame
		await RenderingServer.frame_post_draw
		_img = _tree.root.get_texture().get_image()
		_img.convert(Image.FORMAT_RGBA8)
		if shot_label != "" and not took:
			took = true
			await shot(shot_label)
		var r2 := _window()
		var w := _img.get_width()
		var d := _img.get_data()
		var fw := 0
		var fo := 0
		for y in range(r2.position.y, r2.position.y + r2.size.y):
			var row := y * w * 4
			for x in range(r2.position.x, r2.position.x + r2.size.x):
				var i := row + x * 4
				var rr: int = d[i]
				var gg: int = d[i + 1]
				var bb: int = d[i + 2]
				var l := 0.2126 * rr + 0.7152 * gg + 0.0722 * bb
				if l > mx:
					mx = l
				if rr > 242 and gg > 243 and bb > 240:
					fo += 1
					lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
					hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
					if rr == 255 and gg == 255 and bb == 255:
						fw += 1
		white = maxi(white, fw)
		over = maxi(over, fo)
	var row2 := {"label": label, "white": white, "over": over, "max": mx}
	_rows.append(row2)
	if over > 0:
		note("    [%-40s] worst frame: %4d white, %4d over, box (%d,%d)..(%d,%d)"
				% [label, white, over, lo.x, lo.y, hi.x, hi.y])
	else:
		note("    [%-40s] worst frame: %4d white, nothing above #f2f3f0"
				% [label, white])


## The pixels the beam can possibly reach: a box about the grab point.
func _window() -> Rect2i:
	var cam: Camera3D = player.camera
	var held := beam.held_body()
	var target: Vector3 = held.global_position if held != null \
			else player.global_position
	var vp := _tree.root.get_visible_rect().size
	var sx := float(_img.get_width()) / vp.x
	var sy := float(_img.get_height()) / vp.y
	var c := Vector2(_img.get_width() * 0.5, _img.get_height() * 0.5)
	if not cam.is_position_behind(target):
		var p := cam.unproject_position(target)
		c = Vector2(p.x * sx, p.y * sy)
	var x0 := clampi(int(c.x) - HALF, 0, _img.get_width() - 8)
	var y0 := clampi(int(c.y) - HALF, 0, _img.get_height() - 8)
	var x1 := clampi(int(c.x) + HALF, x0 + 8, _img.get_width())
	var y1 := clampi(int(c.y) + HALF, y0 + 8, _img.get_height())
	return Rect2i(x0, y0, x1 - x0, y1 - y0)


# =====================================================================
#  critic_final's own carry, verbatim, so the frames are comparable
# =====================================================================
func _carry(body: Node3D, dist: float) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = body.global_position + Vector3(0.0, 0.0, dist) \
			- Vector3(0.0, body.global_position.y - Yard.PLAZA_Y - 0.05, 0.0)
	await frames(2)
	player.look_at_point(body.global_position)
	await frames(3)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	await look(Vector2(0.0, -150.0), 10)
	await wait(1.4)


func _drop() -> void:
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(3)


func _third_person() -> void:
	if player.view_blend() < 0.99:
		await tap(KEY_V)
		await wait(0.8)
