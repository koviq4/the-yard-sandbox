extends Scenario
## GRIP BEAM — FREEZE MID-FALL, AND THE SHIMMER YOU CAN ACTUALLY SEE.
##
## ART_DIRECTION.md hard rule 6: "Frozen props get a brief cyan shimmer and a
## faint steady sheen... If you can't SEE the state, it doesn't exist." So this
## scenario does not check that a shader parameter was assigned - it reads the
## PIXELS the running game drew on the frozen prop and compares them against the
## pixels the same prop drew, from the same camera, one frame after it was thawed.
##
## THE SAMPLE IS HONEST ABOUT ITS OWN GEOMETRY. The prop's centre is projected
## with Camera3D.unproject_position() and a box well inside its silhouette is
## averaged, so the numbers are the prop and never the sky behind it. The "plain"
## reference is taken 2 physics frames after R, during which a crate falls 5 mm -
## i.e. the same pixels, the same light, the same everything except the state.

const FLASH_TOL := 0.4      ## seconds after freezing that the flash is still up

var _player: Player
var _world: Node3D
var _beam: GripBeam
var _cam: Camera3D


func run() -> void:
	_world = _tree.current_scene
	_player = _world.get_node("Player")
	_cam = _player.camera
	_beam = _player.get_node("Head/Camera3D/ToolMount/GripBeam")
	await frames(6)

	await _test_freeze_midfall()
	await _test_frozen_is_solid()

	note("grip_freeze complete")


# =====================================================================
#  1. right-click freezes it where it is - mid-fall - and R thaws it
# =====================================================================
func _test_freeze_midfall() -> void:
	note("--- 1. freeze a prop in MID-FALL ----------------------------------")
	var crate := Props.spawn("prop_crate_wood",
			Transform3D(Basis.IDENTITY, Vector3(0.0, Yard.PLAZA_Y + 8.0, 0.0)))
	_player.velocity = Vector3.ZERO
	_player.global_position = Vector3(0.0, Yard.PLAZA_Y + 0.05, 5.0)
	await frames(3)

	# Track it down with the crosshair and latch it while it is still falling.
	var caught := false
	for i in 240:
		_player.look_at_point(crate.global_position)
		await _tree.physics_frame
		if crate.global_position.y < Yard.PLAZA_Y + 3.6:
			caught = true
			break
	var v_before: float = crate.linear_velocity.y
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(1)
	check("caught the crate while it was still falling", caught and v_before < -3.0,
			"it was doing %.2f m/s downward when the beam latched" % v_before)
	check("the beam latched the falling crate", _beam.held_body() == crate)

	# Right-click: freeze and let go, in one action.
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await frames(2)
	var frozen_at := crate.global_position
	check("right-click released the beam", _beam.held_body() == null)
	check("the crate is frozen", crate.freeze and GripBeam.is_frozen(crate),
			"freeze=%s meta=%s" % [crate.freeze, GripBeam.is_frozen(crate)])
	check("it froze in MID-AIR, not on the ground", frozen_at.y > Yard.PLAZA_Y + 1.5,
			"frozen at y=%.3f, plaza is %.2f" % [frozen_at.y, Yard.PLAZA_Y])

	# --- HARD RULE 6, IN PIXELS --------------------------------------------
	# Fix the camera here and do not move it again until all three samples are in.
	_player.velocity = Vector3.ZERO
	_player.global_position = Vector3(3.4, Yard.PLAZA_Y + 0.05, 4.6)
	await frames(2)
	_player.look_at_point(frozen_at)
	await frames(3)
	var flash := await _prop_patch(crate, "frozen_flash")

	await wait(1.2)                       # FLASH_TIME is 0.40 s: long gone
	var sheen := await _prop_patch(crate, "frozen_sheen_hanging_in_midair")

	# THE CALIBRATION FOR THE HARD-RULE-5 CHECK BELOW, THROUGH THE REAL
	# RENDERER. `prop_state.gdshader`'s face weights are put back to the flat
	# 0.20 wash it shipped with (no crystal mask, 0.85 rim) and the same frozen
	# crate is re-photographed from the same fixed camera. The strengthened
	# "still reads as WOOD" check has to catch that and miss this one; the whole
	# argument, and the four-material classification behind it, is in
	# tests/scenarios/prop_frozen.gd.
	var mat := GripBeam.MAT_STATE
	var keep := [mat.get_shader_parameter("face_base"),
			mat.get_shader_parameter("face_frost"),
			mat.get_shader_parameter("rim_gain")]
	mat.set_shader_parameter("face_base", 0.20)
	mat.set_shader_parameter("face_frost", 0.0)
	mat.set_shader_parameter("rim_gain", 0.85)
	await frames(2)
	var old_wash := await _prop_patch(crate, "sheen_OLD_FLAT_WASH_calibration")
	mat.set_shader_parameter("face_base", keep[0])
	mat.set_shader_parameter("face_frost", keep[1])
	mat.set_shader_parameter("rim_gain", keep[2])
	await frames(2)

	# 2.5 s of gravity later it must not have moved at all.
	await wait(1.3)
	var drift := frozen_at.distance_to(crate.global_position)
	note("    frozen at y=%.4f; 2.5 s later y=%.4f (drift %.6f m)"
			% [frozen_at.y, crate.global_position.y, drift])
	check("a frozen prop hangs in mid-air with gravity on", drift < 0.001,
			"%.6f m of drift over 2.5 s" % drift)

	# --- R unfreezes what you are pointing at -------------------------------
	note("--- 2. R unfreezes what you are pointing at ------------------------")
	var y_frozen := crate.global_position.y
	await tap(KEY_R)
	await frames(2)
	check("R cleared the frozen state",
			not crate.freeze and not GripBeam.is_frozen(crate), "freeze=%s" % crate.freeze)
	# The plain reference: same pixels, same light, 2 frames of falling later.
	var plain := await _prop_patch(crate, "thawed_plain")

	note("    the crate, in pixels, from one fixed camera:")
	for pair in [["flash  ", flash], ["sheen  ", sheen], ["oldwash", old_wash],
			["plain  ", plain]]:
		var s: Dictionary = pair[1]
		note("      %s rgb(%3d,%3d,%3d)   blue-excess (b-r) %+.3f   luma %.3f"
				% [pair[0], int(s["r"]), int(s["g"]), int(s["b"]),
				float(s["be"]), float(s["luma"])])
	note("    (the crate's own albedo is the wood hex #a07a4a, i.e. strongly")
	note("    RED-dominant, so any positive blue-excess is the cyan state overlay)")

	check("the freeze FLASH is visible on the prop's own pixels (hard rule 6)",
			float(flash["be"]) - float(plain["be"]) > 0.25,
			"blue-excess %+.3f frozen-flashing vs %+.3f plain, a swing of %+.3f"
			% [float(flash["be"]), float(plain["be"]),
			float(flash["be"]) - float(plain["be"])])
	check("...and it is a FLASH: brighter than the steady state it decays to",
			float(flash["luma"]) > float(sheen["luma"]) + 0.08,
			"luma %.3f flashing vs %.3f after it settles"
			% [float(flash["luma"]), float(sheen["luma"])])
	check("the faint steady SHEEN is still visible once the flash has gone",
			float(sheen["be"]) - float(plain["be"]) > 0.04,
			"blue-excess %+.3f frozen vs %+.3f thawed, a swing of %+.3f"
			% [float(sheen["be"]), float(plain["be"]),
			float(sheen["be"]) - float(plain["be"])])
	# HARD RULE 5, AND IT ASKS FOR THE WHOLE ORDERING NOW, NOT JUST r > b.
	# `r > b` is a bar a sage grey passes: the wash this replaced measured
	# rgb(150,152,138) on a flat crate and rgb(150,159,147) on this one, both of
	# them GREEN-dominant, i.e. not a colour any wood in §3 comes in — and both
	# of them cleared `r > b`. Wood is r > g > b or it is not wood.
	check("...but faint: a frozen crate still reads as WOOD, not as a blue box",
			float(sheen["r"]) > float(sheen["g"])
					and float(sheen["g"]) > float(sheen["b"]),
			"rgb(%d,%d,%d) - still r > g > b, the only ordering §3's wood "
			% [int(sheen["r"]), int(sheen["g"]), int(sheen["b"])]
			+ "#a07a4a comes in (hard rule 5)")
	check("[calibration] ...and the flat wash it replaced does NOT",
			not (float(old_wash["r"]) > float(old_wash["g"])
					and float(old_wash["g"]) > float(old_wash["b"])),
			"the same crate, same camera, face weights back at 0.20 flat: "
			+ "rgb(%d,%d,%d)" % [int(old_wash["r"]), int(old_wash["g"]),
					int(old_wash["b"])])

	await wait(0.7)
	var fell := y_frozen - crate.global_position.y
	note("    after R it fell %.2f m in 0.7 s" % fell)
	check("an unfrozen prop falls again", fell > 1.0, "%.2f m in 0.7 s" % fell)
	await settle([crate], 8.0)
	check_near("...and lands back on the plaza", crate.global_position.y,
			Yard.PLAZA_Y + 0.5, 0.06)
	await shot("thawed_and_landed")
	await _clear()


# =====================================================================
#  3. a frozen prop is real geometry, not a ghost
# =====================================================================
## Freeze a crate in mid-air, then drop another one on top of it. If the frozen
## one were merely being held still by a script it would be pushed; if it is
## properly static the second crate lands ON it and stays up there.
func _test_frozen_is_solid() -> void:
	note("--- 3. a frozen prop holds weight ---------------------------------")
	var crate := Props.spawn("prop_crate_wood",
			Transform3D(Basis.IDENTITY, Vector3(0.0, Yard.PLAZA_Y + 6.0, 0.0)))
	_player.velocity = Vector3.ZERO
	_player.global_position = Vector3(0.0, Yard.PLAZA_Y + 0.05, 5.0)
	await frames(3)
	for i in 240:
		_player.look_at_point(crate.global_position)
		await _tree.physics_frame
		if crate.global_position.y < Yard.PLAZA_Y + 3.0:
			break
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(2)
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await frames(2)
	var base := crate.global_position
	check("froze a crate in mid-air to stand on", GripBeam.is_frozen(crate),
			"at y=%.2f" % base.y)

	var ball := Props.spawn("prop_sphere_metal", Transform3D(Basis.IDENTITY,
			base + Vector3(0.0, 2.2, 0.0)))
	await wait(1.6)
	await settle([ball], 6.0)
	note("    dropped a %.0f kg steel ball onto it; ball rests at y=%.3f,"
			% [ball.mass, ball.global_position.y])
	note("    frozen crate is still at y=%.3f (it started at %.3f)"
			% [crate.global_position.y, base.y])
	check("a 155 kg ball dropped on a frozen crate does not move it",
			base.distance_to(crate.global_position) < 0.002,
			"crate moved %.5f m" % base.distance_to(crate.global_position))
	check("...and the ball comes to rest ON TOP of it, in mid-air",
			ball.global_position.y > base.y + 0.6,
			"ball y=%.3f, crate top y=%.3f" % [ball.global_position.y, base.y + 0.5])
	await shot("ball_resting_on_a_frozen_crate")
	await _clear()


# =====================================================================
#  plumbing
# =====================================================================
## Average a box of real pixels well inside the prop's silhouette. Returns the
## mean colour, its blue-excess (b - r, the axis a cyan overlay moves along) and
## its luma.
func _prop_patch(body: Node3D, label: String) -> Dictionary:
	await shot(label)
	var img := _tree.root.get_texture().get_image()
	var vp := _tree.root.get_visible_rect().size
	var s := _cam.unproject_position(body.global_position)
	var cx := int(clampf(s.x / vp.x, 0.0, 0.9999) * float(img.get_width()))
	var cy := int(clampf(s.y / vp.y, 0.0, 0.9999) * float(img.get_height()))
	# The crate is 1 m across at ~4.5 m, which is ~150 px wide at 1280; a 40 px
	# box on its centre is comfortably inside the silhouette.
	var acc := Color(0, 0, 0)
	var n := 0
	for y in range(cy - 20, cy + 20):
		for x in range(cx - 20, cx + 20):
			acc += img.get_pixel(clampi(x, 0, img.get_width() - 1),
					clampi(y, 0, img.get_height() - 1))
			n += 1
	acc /= float(n)
	return {
		"r": acc.r * 255.0, "g": acc.g * 255.0, "b": acc.b * 255.0,
		"be": acc.b - acc.r,
		"luma": 0.2126 * acc.r + 0.7152 * acc.g + 0.0722 * acc.b,
	}


func _clear() -> void:
	for p in Props.all_props():
		p.queue_free()
	await frames(4)
