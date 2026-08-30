extends Scenario
## CRITIC — the V toggle and the third-person beam, driven the way a player
## drives it rather than as a set of static poses.
##
##   1  toggle V WHILE holding, WHILE rotating, and mid-freeze
##   2  aim parity: is the carry distance and the grabbed body identical in both?
##   3  the beam in third person - measured in PIXELS off real frames, by
##      capturing the same frame twice with GripBeam.show_beam() latched off,
##      which is the only honest way to count it
##   4  the camera at extremes: straight up, straight down, backed into a wall,
##      standing in the screenshot room doorway
##   5  the arm collapse, and whether the body ever occludes the crosshair
##
## The pixel counting is a diff against a beam-off capture of the SAME pose, so
## it cannot be fooled by sky, glow on the prop, or the crosshair.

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

	await _t1_toggle_while_busy()
	await _t2_aim_parity()
	await _t3_beam_pixels()
	await _t4_camera_extremes()
	await _t5_state_visibility()
	await _t6_third_person_look_down()

	note("critic_grip_views complete")


# =====================================================================
#  1. toggling V in the middle of things
# =====================================================================
func _t1_toggle_while_busy() -> void:
	note("--- 1. pressing V while busy ---------------------------------------")
	await _first_person()
	var crate := await _place("prop_crate_wood")
	await _stand(Vector3(0.0, 0.0, 4.0), crate)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	check("1 grabbed the crate in first person", _beam.held_body() == crate)
	await look(Vector2(0.0, -160.0), 10)
	await wait(1.4)

	# --- V while simply holding -------------------------------------------
	var before := _carry_offset(crate)
	var b0 := crate.global_basis.orthonormalized()
	await tap(KEY_V)
	var worst := 0.0
	var t := 0.0
	while t < 1.4:
		await _tree.physics_frame
		t += 1.0 / 60.0
		worst = maxf(worst, (_carry_offset(crate) - before).length())
	note("    V while holding: the crate's camera-space offset moved at most %.4f m"
			% worst)
	note("    and its orientation by %.4f deg; view_blend now %.2f"
			% [_delta_deg(b0, crate.global_basis.orthonormalized()), _player.view_blend()])
	check("1 pressing V while carrying does not jolt the prop", worst < 0.25,
			"worst camera-space excursion %.4f m" % worst)
	check("1 ...and does not drop it", _beam.held_body() == crate)
	check("1 ...and we really are in third person", _player.view_blend() > 0.99,
			"view_blend %.3f" % _player.view_blend())
	await shot("third_person_carry")

	# --- V while ROTATING with E ------------------------------------------
	# V is not consumed by the tool, so it fires while E has the mouse. The
	# question is whether the prop's target orientation survives the swap.
	await key(KEY_E, true)
	await look(Vector2(70.0, 0.0), 8)
	var b1 := crate.global_basis.orthonormalized()
	await tap(KEY_V)
	await look(Vector2(70.0, 0.0), 8)
	await key(KEY_E, false)
	await wait(1.2)
	var turned := _delta_deg(b1, crate.global_basis.orthonormalized())
	note("    V pressed mid-E-rotation: the prop turned a further %.2f deg; the two"
			% turned)
	note("    halves of the drag were the same size, so a clean handover is ~2x the")
	note("    first half. view_blend %.2f, held=%s"
			% [_player.view_blend(), _beam.held_body() == crate])
	check("1 pressing V mid-rotation keeps the prop", _beam.held_body() == crate)
	check("1 ...and does not spin it wildly", turned < 90.0, "%.2f deg" % turned)
	await shot("V_mid_rotation")

	# --- V mid-freeze ------------------------------------------------------
	await _first_person()
	await wait(0.6)
	var pos := crate.global_position
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await tap(KEY_V)                       # same frame-ish as the freeze
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await wait(1.2)
	note("    V pressed on the freeze frame: frozen=%s, moved %.4f m, view_blend %.2f"
			% [GripBeam.is_frozen(crate), crate.global_position.distance_to(pos),
			_player.view_blend()])
	check("1 freezing and toggling the view on the same frame still freezes",
			GripBeam.is_frozen(crate))
	check("1 ...and the prop still hangs where it was",
			crate.global_position.distance_to(pos) < 0.10,
			"moved %.4f m" % crate.global_position.distance_to(pos))
	await shot("frozen_in_third_person")
	await _first_person()
	await _clear()


# =====================================================================
#  2. does the beam aim identically in both views?
# =====================================================================
func _t2_aim_parity() -> void:
	note("--- 2. aim parity, first vs third ----------------------------------")
	var res_fp := await _grab_run(false)
	var res_tp := await _grab_run(true)
	note("    first person: hold_dist %.4f m, grab point %.3f m from the head"
			% [res_fp["dist"], res_fp["from_head"]])
	note("    third person: hold_dist %.4f m, grab point %.3f m from the head"
			% [res_tp["dist"], res_tp["from_head"]])
	note("    third person: beam start is %.4f m from the hand muzzle, %.3f m from"
			% [res_tp["beam_from_hand"], res_tp["beam_from_muzzle"]])
	note("    the viewmodel emitter")
	note("    first person: beam start is %.4f m from the viewmodel emitter"
			% res_fp["beam_from_muzzle"])
	check("2 the carry distance is the same in both views",
			absf(res_fp["dist"] - res_tp["dist"]) < 0.02,
			"%.4f m vs %.4f m" % [res_fp["dist"], res_tp["dist"]])
	check("2 in third person the beam leaves the HANDS",
			res_tp["beam_from_hand"] < 0.01, "%.4f m from the hand muzzle"
			% res_tp["beam_from_hand"])
	check("2 in first person it leaves the viewmodel emitter",
			res_fp["beam_from_muzzle"] < 0.01, "%.4f m" % res_fp["beam_from_muzzle"])
	check("2 both views grabbed the same body", res_fp["ok"] and res_tp["ok"])


func _grab_run(third: bool) -> Dictionary:
	if third:
		await _third_person()
	else:
		await _first_person()
	var crate := await _place("prop_crate_wood")
	await _stand(Vector3(0.0, 0.0, 4.0), crate)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	var ok := _beam.held_body() == crate
	var d := _beam.hold_distance()
	var from_head := _beam.grab_point().distance_to(_player.aim_origin())
	var start := _beam.beam_origin()
	var out := {
		"ok": ok, "dist": d, "from_head": from_head,
		"beam_from_hand": start.distance_to(_player.beam_origin()),
		"beam_from_muzzle": start.distance_to(
				(_beam.get_node("Rig/Muzzle") as Node3D).global_position),
	}
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()
	return out


# =====================================================================
#  3. how much beam do you actually SEE?
# =====================================================================
## Capture the identical pose twice - once with the beam drawn, once with
## GripBeam.show_beam(false) latched - and count the pixels that changed. That
## number is the beam, and nothing else.
func _t3_beam_pixels() -> void:
	note("--- 3. beam pixels on real frames ----------------------------------")
	var fp := await _beam_pixels(false)
	var tp := await _beam_pixels(true)
	note("    first person: %d beam pixels (%.3f %% of the frame), mean added"
			% [fp["px"], fp["pct"]])
	note("                  luminance over the beam %.1f/255, peak %.1f"
			% [fp["mean"], fp["peak"]])
	note("    third person: %d beam pixels (%.3f %% of the frame), mean added"
			% [tp["px"], tp["pct"]])
	note("                  luminance over the beam %.1f/255, peak %.1f"
			% [tp["mean"], tp["peak"]])
	note("    ratio first/third = %.2fx  (the builder's own figure: 2920 vs 368"
			% (float(fp["px"]) / maxf(float(tp["px"]), 1.0)))
	note("     = 7.9x, self-described as 'genuinely weak' and unsolved)")
	check("3 the beam is visible at all in first person", int(fp["px"]) > 400,
			"%d px" % int(fp["px"]))
	check("3 the beam is visible at all in third person", int(tp["px"]) > 400,
			"%d px" % int(tp["px"]))
	# A tool whose signature effect is 8x weaker in one of its two shipped views
	# is not the same tool in both.
	note("    pure-#ffffff pixels the beam itself added: %d in first person, %d in"
			% [int(fp["white"]), int(tp["white"])])
	note("    third person (hard rule 4 allows none)")
	check("3 the beam writes no pure white in first person (hard rule 4)",
			int(fp["white"]) == 0, "%d pixels at #ffffff" % int(fp["white"]))
	check("3 ...nor in third person, where the hoops cross a sunlit prop",
			int(tp["white"]) == 0, "%d pixels at #ffffff" % int(tp["white"]))
	check("3 the third-person beam is within 3x of the first-person one",
			float(fp["px"]) / maxf(float(tp["px"]), 1.0) <= 3.0,
			"%.2fx" % (float(fp["px"]) / maxf(float(tp["px"]), 1.0)))


func _beam_pixels(third: bool) -> Dictionary:
	if third:
		await _third_person()
	else:
		await _first_person()
	var crate := await _place("prop_crate_wood")
	await _stand(Vector3(0.0, 0.0, 4.2), crate)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	await look(Vector2(0.0, -150.0), 10)
	await wait(1.6)
	# a little off-axis, so third person is not being judged dead end-on only
	await look(Vector2(90.0, 0.0), 8)
	await wait(1.2)
	GripBeam.set_huds_visible(_tree, false)
	await frames(2)
	var on := await _grab_image("beam_on_%s" % ("tp" if third else "fp"))
	_beam.show_beam(false)
	await frames(3)
	var off := await _grab_image("beam_off_%s" % ("tp" if third else "fp"))
	_beam.show_beam(true)
	GripBeam.set_huds_visible(_tree, true)
	await frames(2)

	var w := on.get_width()
	var h := on.get_height()
	var px := 0
	var sum := 0.0
	var peak := 0.0
	# HARD RULE 4 counted on the same pair of frames, because the beam is the one
	# thing in this game allowed above the glow threshold and an ADDITIVE effect
	# crossing an already-bright surface is exactly how #ffffff gets written.
	# Counted on BOTH frames so a sun or a cloud that is already clipping cannot
	# be blamed on the beam - only pixels the beam pushed over the line count.
	var white_on := 0
	var white_off := 0
	for y in range(0, h):
		for x in range(0, w):
			var a := on.get_pixel(x, y)
			var b := off.get_pixel(x, y)
			if a.r >= 0.996 and a.g >= 0.996 and a.b >= 0.996:
				white_on += 1
			if b.r >= 0.996 and b.g >= 0.996 and b.b >= 0.996:
				white_off += 1
			var d := (a.r - b.r) + (a.g - b.g) + (a.b - b.b)
			if d > 0.06:
				px += 1
				sum += d * 85.0
				peak = maxf(peak, d * 85.0)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _clear()
	return {"px": px, "pct": 100.0 * float(px) / float(w * h),
			"mean": sum / maxf(float(px), 1.0), "peak": peak,
			"white": maxi(white_on - white_off, 0)}


func _grab_image(label: String) -> Image:
	await _tree.process_frame
	await RenderingServer.frame_post_draw
	var img := _tree.root.get_texture().get_image()
	var rel := "progress/shots/%s_%s.png" % [name, label]
	img.save_png("res://" + rel)
	shots.append(rel)
	return img


# =====================================================================
#  4. the camera at the extremes
# =====================================================================
func _t4_camera_extremes() -> void:
	note("--- 4. where does the third-person camera go? ----------------------")
	await _third_person()
	_player.velocity = Vector3.ZERO
	_player.global_position = Vector3(0.0, Yard.PLAZA_Y + 0.05, 0.0)
	_player.set_look(0.0, 0.0)
	await wait(1.2)
	var open_arm := _arm_len()
	note("    open plaza, level: camera %.3f m behind the head (TP_ARM %.2f)"
			% [open_arm, Player.TP_ARM])

	# straight up
	_player.set_look(0.0, deg_to_rad(89.0))
	await wait(1.2)
	var up_arm := _arm_len()
	var up_y := _cam.global_position.y
	note("    looking straight UP: arm %.3f m, camera y=%.3f (ground y=%.2f)"
			% [up_arm, up_y, Yard.PLAZA_Y])
	await shot("tp_looking_up")
	check("4 looking straight up does not put the camera underground",
			up_y > Yard.PLAZA_Y - 0.05, "camera y=%.3f" % up_y)
	# THIS CHECK USED TO READ `up_arm > TP_BODY_CUTOFF * TP_ARM` AND IT WAS A
	# PROXY. What it was written to catch is the thing this file photographed
	# against the blockout and the animation wave photographed again against the
	# avatar: aim straight up, the rigid orbit drives the camera underground, the
	# probe collapses the arm, `_best_swing()` rotates the stub up over the
	# shoulder, `_arm` drops under `TP_BODY_CUTOFF` and THE BODY SWITCHES OFF —
	# `player_anim_07_aiming_up.png` was bare sky. An arm LENGTH is not that
	# claim. It cannot see whether the body is drawn, and it cannot see whether
	# the figure is in the frame; it only says the camera is far away, which the
	# framing wave's `Player.tp_offset()` deliberately stops being true, because
	# staying above ground at +89 degrees means coming IN rather than swinging up.
	#
	# So the proxy is replaced by the three things it stood for — the body is
	# drawn, the camera is genuinely outside the player, and the figure is
	# actually in shot — and the DEFECT IS PUT BACK IN THE SAME RUN below, which
	# the length bar never did.
	var up_shown: bool = _player.body != null and _player.body.is_shown()
	var up_seen := _figure_in_frame()
	note("    ...body drawn=%s, %d of %d of the figure in frame, camera %.2f m "
			% [up_shown, up_seen, _figure_points().size(), up_arm]
			+ "from the head and %.2f m off the body's own axis"
			% Vector2(_cam.global_position.x - _player.global_position.x,
					_cam.global_position.z - _player.global_position.z).length())
	check("4 ...and third person survives it as third person",
			up_shown and up_arm > 0.90 and up_seen >= 4,
			"body drawn=%s, arm %.3f m from the head, %d of %d figure points in "
			% [up_shown, up_arm, up_seen, _figure_points().size()]
			+ "frame (bars: drawn, 0.90 m, 4 points)")

	# THE DEFECT, REINTRODUCED IN THIS RUN. `Player.TP_EYE_MIN` is the whole
	# ground rule; put it out of reach and the orbit goes back to being rigid,
	# which is the camera that made the bare-sky frame.
	var keep_eye: float = Player.TP_EYE_MIN
	Player.TP_EYE_MIN = -10.0
	await wait(1.4)
	var bad_y := _cam.global_position.y
	var bad_arm := _arm_len()
	var bad_shown: bool = _player.body != null and _player.body.is_shown()
	var bad_seen := _figure_in_frame()
	note("    [calibration] with the ground rule off: camera y=%.3f (ground %.2f), "
			% [bad_y, Yard.PLAZA_Y] + "arm %.3f m, body drawn=%s, %d figure points"
			% [bad_arm, bad_shown, bad_seen])
	check("4 [calibration] ...and with the ground rule switched off the SAME aim "
			+ "takes the body off the screen", not bad_shown or bad_seen < 4,
			"body drawn=%s with %d of %d figure points in frame, at an arm of "
			% [bad_shown, bad_seen, _figure_points().size()]
			+ "%.3f m and a camera %.3f m off the ground"
			% [bad_arm, bad_y - Yard.PLAZA_Y])
	Player.TP_EYE_MIN = keep_eye
	await wait(1.4)

	# straight down
	_player.set_look(0.0, deg_to_rad(-89.0))
	await wait(1.2)
	var dn_arm := _arm_len()
	note("    looking straight DOWN: arm %.3f m, camera y=%.3f"
			% [dn_arm, _cam.global_position.y])
	await shot("tp_looking_down")
	check("4 looking straight down keeps a third-person camera",
			dn_arm > Player.TP_BODY_CUTOFF * Player.TP_ARM,
			"arm %.3f m of %.2f" % [dn_arm, Player.TP_ARM])

	# backed into a dev wall
	_player.set_look(0.0, 0.0)
	var wall_face: float = Yard.TW_X - Yard.TW_THICK * 0.5
	_player.global_position = Vector3(wall_face - 0.45, Yard.GRASS_Y + 0.05, -6.0)
	_player.set_look(-PI * 0.5, 0.0)     # face away from the wall, wall behind
	await wait(1.4)
	var wall_arm := _arm_len()
	note("    backed against the dev wall: arm %.3f m (builder measured 0.30)"
			% wall_arm)
	check("4 the camera does not end up inside the dev wall",
			not _camera_in_geometry(), "camera at %s" % _cam.global_position)
	await shot("tp_against_a_wall")

	# standing in the screenshot room doorway
	_player.global_position = Vector3(Yard.SR_CX, Yard.GRASS_Y + 0.05,
			Yard.SR_CZ + Yard.SR_HALF + 0.2)
	_player.set_look(PI, 0.0)             # looking into the room, wall behind
	await wait(1.4)
	note("    in the doorway looking in: arm %.3f m, camera at %s"
			% [_arm_len(), _cam.global_position])
	check("4 the camera does not end up inside the doorway lintel",
			not _camera_in_geometry(), "camera at %s" % _cam.global_position)
	await shot("tp_in_the_doorway")
	await _first_person()


# =====================================================================
#  5. HARD RULE 6 — can you SEE the state?
# =====================================================================
## "If you can't SEE the state, it doesn't exist." Measured on the crate's own
## pixels, from one fixed camera, using a mask built from the PLAIN frame so
## every state is averaged over the identical set of pixels. Both the builder's
## volunteered weaknesses are in here: the tint face-on, the tint at a glancing
## angle, and the frozen sheen.
func _t5_state_visibility() -> void:
	note("--- 5. hard rule 6: grabbed tint and frozen sheen, on real pixels ---")
	await _first_person()
	var crate := await _place("prop_crate_wood")
	_player.velocity = Vector3.ZERO
	_player.global_position = Vector3(0.0, Yard.PLAZA_Y + 0.05, 3.0)
	await frames(2)
	_player.look_at_point(crate.global_position)
	await frames(4)
	GripBeam.set_viewmodels_visible(_tree, false)
	await frames(3)
	var plain := await _grab_image("state_plain")
	var mask := _wood_mask(plain)
	note("    mask: %d crate pixels found in the plain frame" % mask.size())
	if mask.size() < 500:
		check("5 found the crate in frame to measure it", false,
				"only %d pixels" % mask.size())
		GripBeam.set_viewmodels_visible(_tree, true)
		await _clear()
		return
	var c_plain := _mean(plain, mask)

	# grabbed, square to the camera
	GripBeam.set_viewmodels_visible(_tree, true)
	await frames(2)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	await wait(0.8)
	GripBeam.set_viewmodels_visible(_tree, false)
	await frames(3)
	var grabbed_face := await _grab_image("state_grabbed_faceon")
	var c_grab := _mean(grabbed_face, mask)

	# grabbed, turned 35 deg so we are looking at it at a glancing angle
	GripBeam.set_viewmodels_visible(_tree, true)
	await frames(2)
	await key(KEY_E, true)
	await look(Vector2(deg_to_rad(35.0) / GripBeam.ROT_SENS, 0.0), 10)
	await key(KEY_E, false)
	await wait(1.2)
	GripBeam.set_viewmodels_visible(_tree, false)
	await frames(3)
	var grabbed_edge := await _grab_image("state_grabbed_glancing")
	var mask_edge := _wood_or_tinted_mask(grabbed_edge)
	var c_edge := _mean(grabbed_edge, mask_edge)

	# frozen
	GripBeam.set_viewmodels_visible(_tree, true)
	await frames(2)
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(2)
	GripBeam.set_viewmodels_visible(_tree, false)
	await frames(1)
	var flash := await _grab_image("state_freeze_flash")
	var c_flash := _mean(flash, mask_edge)
	await wait(1.2)
	var steady := await _grab_image("state_frozen_steady")
	var c_frozen := _mean(steady, mask_edge)
	GripBeam.set_viewmodels_visible(_tree, true)

	note("    plain wood            rgb(%3.0f,%3.0f,%3.0f)  blue-excess %+.3f"
			% [c_plain.r * 255.0, c_plain.g * 255.0, c_plain.b * 255.0,
			c_plain.b - c_plain.r])
	note("    GRABBED, face-on      rgb(%3.0f,%3.0f,%3.0f)  blue-excess %+.3f  (delta %.1f/255)"
			% [c_grab.r * 255.0, c_grab.g * 255.0, c_grab.b * 255.0,
			c_grab.b - c_grab.r, _rgb_dist(c_grab, c_plain) * 255.0])
	note("    GRABBED, 35 deg round rgb(%3.0f,%3.0f,%3.0f)  blue-excess %+.3f"
			% [c_edge.r * 255.0, c_edge.g * 255.0, c_edge.b * 255.0,
			c_edge.b - c_edge.r])
	note("    FROZEN flash          rgb(%3.0f,%3.0f,%3.0f)  blue-excess %+.3f"
			% [c_flash.r * 255.0, c_flash.g * 255.0, c_flash.b * 255.0,
			c_flash.b - c_flash.r])
	note("    FROZEN steady sheen   rgb(%3.0f,%3.0f,%3.0f)  blue-excess %+.3f"
			% [c_frozen.r * 255.0, c_frozen.g * 255.0, c_frozen.b * 255.0,
			c_frozen.b - c_frozen.r])

	# A colour shift you cannot see is not a visible state. 8/255 is roughly the
	# threshold at which a flat-shaded surface reads as a different colour.
	var d_face := _rgb_dist(c_grab, c_plain) * 255.0
	check("5 a GRABBED prop is visibly tinted when it is square to you",
			d_face >= 8.0, "the whole crate shifted %.1f/255 - rgb(%.0f,%.0f,%.0f)"
			% [d_face, c_plain.r * 255.0, c_plain.g * 255.0, c_plain.b * 255.0]
			+ " -> rgb(%.0f,%.0f,%.0f)" % [c_grab.r * 255.0, c_grab.g * 255.0,
			c_grab.b * 255.0])
	check("5 ...and the tint is blue, not just brighter",
			(c_grab.b - c_grab.r) - (c_plain.b - c_plain.r) >= 0.04,
			"blue-excess %+.3f -> %+.3f"
			% [c_plain.b - c_plain.r, c_grab.b - c_grab.r])
	check("5 a FROZEN prop still reads as wood (hard rule 5)",
			c_frozen.r - c_frozen.b > 0.02,
			"rgb(%.0f,%.0f,%.0f) - red minus blue %+.3f; at or below 0 it is grey"
			% [c_frozen.r * 255.0, c_frozen.g * 255.0, c_frozen.b * 255.0,
			c_frozen.r - c_frozen.b])
	await shot("state_summary")
	await _clear()


## Pixels in the frame that look like this project's wood prop, i.e. the crate.
func _wood_mask(img: Image) -> PackedVector2Array:
	var out := PackedVector2Array()
	for y in range(0, img.get_height()):
		for x in range(0, img.get_width()):
			var c := img.get_pixel(x, y)
			if c.r > 0.42 and c.r - c.b > 0.15 and c.r - c.g > 0.05 and c.b < 0.62:
				out.append(Vector2(x, y))
	return out


## The same, loosened enough to still find the crate once it is tinted.
func _wood_or_tinted_mask(img: Image) -> PackedVector2Array:
	var out := PackedVector2Array()
	for y in range(0, img.get_height()):
		for x in range(0, img.get_width()):
			var c := img.get_pixel(x, y)
			if c.r > 0.35 and c.g > 0.25 and c.g < 0.85 and absf(c.r - c.g) < 0.45 \
					and c.b < 0.80 and not (c.b > c.r + 0.10 and c.g > c.r + 0.10):
				out.append(Vector2(x, y))
	return out


## RGB distance between two colours. Godot 4's Color has no length(), which is
## why this scenario never ran: it failed to PARSE, the harness could not
## `new()` it, and the run sat there until the wall clock killed it. The two call
## sites wanted a Euclidean colour distance and that is exactly what this is - no
## check is changed by it.
static func _rgb_dist(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


func _mean(img: Image, mask: PackedVector2Array) -> Color:
	var r := 0.0
	var g := 0.0
	var b := 0.0
	for p in mask:
		var c := img.get_pixel(int(p.x), int(p.y))
		r += c.r
		g += c.g
		b += c.b
	var n := maxf(float(mask.size()), 1.0)
	return Color(r / n, g / n, b / n)


# =====================================================================
#  6. the thing you cannot see in first person
# =====================================================================
## critic_grip_abuse measured that pointing straight down parks the carried prop
## 0.21 m from the player's own axis - i.e. inside their 0.35 m capsule, which
## the grab has excluded from collision. In first person you never see it. In
## third person you are looking straight at it.
func _t6_third_person_look_down() -> void:
	note("--- 6. looking straight down while carrying, in THIRD person -------")
	await _third_person()
	var crate := await _place("prop_crate_wood")
	await _stand(Vector3(0.0, 0.0, 3.4), crate)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	check("6 grabbed the crate in third person", _beam.held_body() == crate)
	await wait(0.8)
	_player.set_look(_player.yaw, deg_to_rad(-89.0))
	await wait(2.0)
	var flat := Vector2(crate.global_position.x - _player.global_position.x,
			crate.global_position.z - _player.global_position.z).length()
	note("    crate ended %.3f m from the player's own axis (capsule r %.2f), at"
			% [flat, Player.CAPSULE_RADIUS])
	note("    y=%.3f (the player's feet are at y=%.3f). The camera arm is %.2f m."
			% [crate.global_position.y, _player.global_position.y, _arm_len()])
	check("6 the carried prop does not end up inside the player's own legs",
			flat > Player.CAPSULE_RADIUS, "%.3f m from the axis" % flat)
	await shot("tp_carry_looking_down")
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _first_person()
	await _clear()


## The figure's own sample points against the frustum: the eleven limb centres
## the rig has, plus the SOLE (the player node's origin is its feet) and the
## CROWN. `unproject_position` is meaningless behind the lens, so
## `is_position_behind` is asked first.
func _figure_points() -> Array[Vector3]:
	var pts: Array[Vector3] = []
	if _player.body != null:
		for b in _player.body.limbs():
			if is_instance_valid(b):
				pts.append((b as Node3D).global_position)
	pts.append(_player.global_position)
	pts.append(_player.global_position + Vector3(0.0, 1.78, 0.0))
	return pts


func _figure_in_frame() -> int:
	var rect := _tree.root.get_visible_rect()
	var n := 0
	for p in _figure_points():
		if not _cam.is_position_behind(p) and rect.has_point(_cam.unproject_position(p)):
			n += 1
	return n


func _arm_len() -> float:
	return _cam.global_position.distance_to(_player.aim_origin())


## A sphere the size of the camera's probe, at the camera, overlapping anything.
func _camera_in_geometry() -> bool:
	var sh := SphereShape3D.new()
	sh.radius = 0.12
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.transform = Transform3D(Basis.IDENTITY, _cam.global_position)
	q.exclude = [_player.get_rid()]
	q.collide_with_areas = false
	return not _player.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


# =====================================================================
#  plumbing
# =====================================================================
func _first_person() -> void:
	if _player.is_third_person():
		await tap(KEY_V)
	var t := 0.0
	while _player.view_blend() > 0.0001 and t < 2.0:
		await _tree.process_frame
		t += 1.0 / 60.0


func _third_person() -> void:
	if not _player.is_third_person():
		await tap(KEY_V)
	var t := 0.0
	while _player.view_blend() < 0.9999 and t < 2.0:
		await _tree.process_frame
		t += 1.0 / 60.0


func _carry_offset(body: Node3D) -> Vector3:
	return _cam.global_basis.orthonormalized().inverse() \
			* (body.global_position - _player.aim_origin())


func _delta_deg(a: Basis, b: Basis) -> float:
	return rad_to_deg(absf(a.get_rotation_quaternion().angle_to(
			b.get_rotation_quaternion())))


func _place(id: String) -> RigidBody3D:
	var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
	var b := Props.spawn(id, Transform3D(Basis.IDENTITY,
			Vector3(0.0, Yard.PLAZA_Y + half + 0.02, 0.0)))
	await wait(0.3)
	await settle([b], 6.0)
	return b


func _stand(offset: Vector3, at: Node3D) -> void:
	_player.velocity = Vector3.ZERO
	_player.global_position = at.global_position + offset \
			- Vector3(0.0, at.global_position.y - Yard.PLAZA_Y - 0.05, 0.0)
	await frames(2)
	_player.look_at_point(at.global_position)
	await frames(3)


func _clear() -> void:
	for p in Props.all_props():
		p.queue_free()
	await frames(4)
