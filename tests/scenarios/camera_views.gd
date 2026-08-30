extends ToolScenario
## FIRST PERSON <-> THIRD PERSON, AND THE GRIP BEAM IN BOTH.
##
## V toggles the view. The camera is the same Camera3D either way - it is a child
## of the player's Head and only its local POSITION changes - which is what keeps
## the aim line identical between the two modes. See the header of player.gd.
##
## THE FOUR THINGS THAT CAN GO WRONG, ALL CHECKED HERE ON THE RUNNING GAME:
##
##   1. the toggle does not toggle
##   2. the camera clips into walls instead of pulling in
##   3. there is nothing to look at, or the body shows up in first person
##   4. THE TOOL. In third person the grab ray must still start at the head, so
##      the crosshair and the grab point agree and the carry distance does not
##      gain the 3 m of camera arm; and the beam must be SEEN to leave the
##      player's hands, not the camera hanging behind them.
##   5. AND YOU HAVE TO BE ABLE TO SEE IT AND USE IT. The player's own report was
##      "in third person I also don't see the weapons / can't use them any more",
##      and the first half of that was literally true: the viewmodel was switched
##      off back here and the blockout body it was hidden in favour of held
##      nothing. Sections 5 and 6 are that complaint turned into measurements -
##      the tool is drawn IN THE HAND (pixels, and a transform), the Multi-Tool's
##      screen is legible enough to tell one tool from another (pixels), and
##      every one of the fourteen tools is FIRED from third person through real
##      clicks.
##
## Pixel claims are measured by diffing two captures of the identical pose with
## the thing in question switched off, so "the body is visible" and "the beam is
## visible" are counts of pixels the game actually drew, not assumptions.

var _player: Player
var _world: Node3D
var _beam: GripBeam
var _cam: Camera3D
var _body_meshes: Array[MeshInstance3D] = []


func run() -> void:
	_world = _tree.current_scene
	_player = _world.get_node("Player")
	_cam = _player.camera
	_beam = _player.get_node("Head/Camera3D/ToolMount/GripBeam")
	await boot()
	_collect(_player.body, _body_meshes)
	check("the player has a third-person body to show", _body_meshes.size() > 0,
			"%d MeshInstance3D under Player/Body" % _body_meshes.size())
	await frames(6)

	await _test_toggle()
	await _test_body_visible()
	await _test_framing()
	await _test_camera_collision()
	await _test_crosshair_marks_the_ray()
	await _test_beam_in_both_views()
	await _test_tool_in_the_hands()
	await _test_every_tool_from_third_person()

	note("camera_views complete")


# =====================================================================
#  1. V toggles, and eases rather than snapping
# =====================================================================
func _test_toggle() -> void:
	note("--- 1. V toggles the view -----------------------------------------")
	await _stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 6.0), 180.0, -6.0)
	check("the game starts in first person", not _player.is_third_person(),
			"third_person=%s" % _player.is_third_person())
	var fp_offset := _cam.global_position.distance_to(_player.aim_origin())
	check("...with the camera exactly on the head", fp_offset < 0.01,
			"camera is %.4f m from the aim origin" % fp_offset)
	await shot("first_person")

	await tap(KEY_V)
	await frames(2)
	check("V switches to third person", _player.is_third_person())
	# One frame after the keypress the ease must have started but NOT finished -
	# a camera that teleports 3 m backwards in a frame is a cut, not a view change.
	var mid := _player.view_blend()
	note("    one frame after V the blend is %.3f (0 = first, 1 = third)" % mid)
	check("...and it EASES rather than snapping", mid > 0.0 and mid < 0.95,
			"blend %.3f two frames in" % mid)
	await wait(1.0)
	check("...and arrives", is_equal_approx(_player.view_blend(), 1.0),
			"blend %.4f" % _player.view_blend())

	var back := _cam.global_position - _player.aim_origin()
	var fwd := _player.aim_dir()
	var behind := back.dot(-fwd)
	note("    third-person camera sits %.2f m from the head, %.2f m of that BEHIND it"
			% [back.length(), behind])
	check("the third-person camera is genuinely behind the player",
			behind > 2.0, "%.2f m behind" % behind)
	check("...and off to one side, over the shoulder",
			absf(back.dot(_cam.global_basis.x)) > 0.25,
			"%.2f m of lateral offset" % absf(back.dot(_cam.global_basis.x)))
	await shot("third_person")

	# AIMING IS UNCHANGED. Same head, same direction, in both views.
	var aim_tp := _player.aim_origin()
	var dir_tp := _player.aim_dir()
	await tap(KEY_V)
	await wait(1.0)
	check("V switches back to first person", not _player.is_third_person())
	check("...and back", is_equal_approx(_player.view_blend(), 0.0),
			"blend %.4f" % _player.view_blend())
	check("the aim origin is the SAME in both views - it is the head, not the camera",
			aim_tp.distance_to(_player.aim_origin()) < 0.001,
			"third person %s vs first person %s" % [aim_tp, _player.aim_origin()])
	check("...and so is the aim direction",
			dir_tp.distance_to(_player.aim_dir()) < 0.001,
			"%s vs %s" % [dir_tp, _player.aim_dir()])


# =====================================================================
#  2. there is a body, and only in third person
# =====================================================================
func _test_body_visible() -> void:
	note("--- 2. the player body ---------------------------------------------")
	await _stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 6.0), 180.0, -4.0)

	var drawn_fp := 0
	for m in _body_meshes:
		if m.visible:
			drawn_fp += 1
	check("the body is not drawn in first person", drawn_fp == 0,
			"%d of %d body meshes visible" % [drawn_fp, _body_meshes.size()])

	await tap(KEY_V)
	await wait(1.0)
	# THIS CHECK IS INVERTED FROM WHAT IT USED TO BE, because the tool was fixed
	# rather than the check. It used to read "the viewmodel is HIDDEN in third
	# person", which was correct when the tool had nowhere else to go: the rig is
	# a child of the camera mount, so with the camera 3 m behind the player it
	# swung around the world on the end of the arm. It goes into the avatar's
	# hand now (`GripBeam.TP_HOLD_POS`), so the correct assertion is that it is
	# still drawn AND that it is drawn in the hand. Section 5 counts the pixels;
	# this is the mechanism.
	check("the tool is still drawn in third person", _beam.rig.visible,
			"GripBeam Rig.visible=%s" % _beam.rig.visible)
	check("...and in the HAND, not on the camera mount", _beam.held_in_hand(),
			"rig.top_level=%s" % _beam.rig.top_level)

	var f := await _footprint_of_body("third_person_body")
	note("    the body paints %d pixels of the frame; their mean colour is"
			% int(f["px"]))
	note("    rgb(%d,%d,%d) against §3's workwear #3d5a80 / #5c6e4a / #6e4a52"
			% [int(f["r"]), int(f["g"]), int(f["b"])])
	check("the player body is actually VISIBLE in third person (pixels, not faith)",
			int(f["px"]) > 8000, "%d pixels" % int(f["px"]))
	check("...and it reads as the workwear palette, not as sky or plaza",
			int(f["r"]) < 150 and int(f["g"]) < 160 and int(f["b"]) < 180,
			"mean rgb(%d,%d,%d)" % [int(f["r"]), int(f["g"]), int(f["b"])])

	await tap(KEY_V)
	await wait(1.0)
	drawn_fp = 0
	for m in _body_meshes:
		if m.visible:
			drawn_fp += 1
	check("...and it goes away again on the way back to first person",
			drawn_fp == 0, "%d meshes still visible" % drawn_fp)
	check("...and the viewmodel goes back onto the camera mount",
			_beam.rig.visible and not _beam.rig.top_level,
			"visible=%s top_level=%s" % [_beam.rig.visible, _beam.rig.top_level])


## Capture the pose twice - body off, body on - and count what changed.
func _footprint_of_body(label: String) -> Dictionary:
	for m in _body_meshes:
		m.visible = false
	await frames(3)
	await RenderingServer.frame_post_draw
	var bare := _tree.root.get_texture().get_image()
	for m in _body_meshes:
		m.visible = true
	await frames(3)
	await shot(label)
	var lit := _tree.root.get_texture().get_image()

	var px := 0
	var acc := Color(0, 0, 0)
	for y in lit.get_height():
		for x in lit.get_width():
			var a := bare.get_pixel(x, y)
			var b := lit.get_pixel(x, y)
			if maxf(maxf(absf(b.r - a.r), absf(b.g - a.g)), absf(b.b - a.b)) > 0.04:
				px += 1
				acc += b
	if px > 0:
		acc /= float(px)
	return {"px": px, "r": acc.r * 255.0, "g": acc.g * 255.0, "b": acc.b * 255.0}


# =====================================================================
#  2b. THE FIGURE IS FRAMED, AND AT EVERY AIM PITCH
# =====================================================================
## THE FRAME THIS SECTION EXISTS FOR IS `player_anim_07_aiming_up.png`: sky, a
## crosshair, and no character. Two separate faults made it, and both are checked
## here rather than remembered.
##
##  1. THE ARM IS A RIGID ORBIT IN HEAD SPACE, so at +89 degrees of aim the
##     camera wanted to be 3.2 m almost straight down from an eye 1.70 m up -
##     underground. The collision probe collapsed it, `_best_swing()` rotated the
##     stub up over the shoulder because the blocker was a floor, and what was
##     left was under `TP_BODY_CUTOFF`, so the avatar switched off as well.
##     `Player.tp_offset()` now scales the whole offset instead, which keeps the
##     camera above ground WITHOUT rotating it - and because projection is
##     invariant under scaling, the figure does not move on the screen when it
##     happens.
##  2. AT LEVEL AIM THE BOOTS WERE OFF THE BOTTOM EDGE. `(sy + 1.70) / arm` was
##     0.833 against a `tan(fov/2)` of 0.767. See `tp_camera_tune.gd` section A.
##
## Measured two ways at each of five pitches, because a geometric claim and a
## drawn frame can disagree: the FIGURE'S OWN SAMPLE POINTS against the frustum,
## and the PIXELS the body actually paints (captured twice with the meshes off
## and on, exactly as section 2 does it).
const FRAME_PITCHES := [-89.0, -45.0, 0.0, 45.0, 89.0]
## The whole figure, boots included, at level aim.
const FIGURE_LEVEL := 13
## ...and at the extremes the camera is at hip height looking at the sky, so the
## legs are genuinely BEHIND the lens. Head, torso and the arm holding the tool
## are what has to survive, which is 4 of the 13 points.
const FIGURE_MIN := 4
## And it has to be DRAWN, not merely inside a frustum.
const FIGURE_PX_MIN := 2000

func _test_framing() -> void:
	note("--- 2b. the figure is framed through the full aim range -------------")
	if not _player.is_third_person():
		await tap(KEY_V)
		await wait(1.0)
	await _stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 8.0), 180.0, 0.0)
	await wait(1.2)
	var full: float = _player.tp_offset().length()
	note("    pitch |  in frame | body px | tool px | eye above feet | arm | scale")
	var worst_pts := 99
	var worst_px := 999999
	var worst_pitch := 0.0
	var level_pts := 0
	var level_sole := -9.0
	for pd in FRAME_PITCHES:
		_player.set_look(deg_to_rad(180.0), deg_to_rad(float(pd)))
		await wait(0.55)
		var pts := _figure_points_in_frame()
		var px := await _footprint_of("body", _body_meshes)
		var tool := await _footprint_of("tool", [_beam.rig] as Array)
		var reach := _cam.global_position.distance_to(_player.aim_origin())
		var wanted: float = _player.tp_offset().length()
		note("    %+5.0f | %2d of %2d | %7d | %7d | %10.2f m | %.2f m | %.2f"
				% [float(pd), pts, FIGURE_LEVEL, px, tool,
						_cam.global_position.y - _player.global_position.y,
						reach, _player.tp_pitch_scale()])
		if pts < worst_pts:
			worst_pts = pts
			worst_pitch = float(pd)
		worst_px = mini(worst_px, px)
		if is_equal_approx(float(pd), 0.0):
			level_pts = pts
			level_sole = _sole_ndc()
			await shot("figure_at_level_aim")
		elif is_equal_approx(float(pd), 89.0):
			await shot("figure_aiming_straight_up")
		elif is_equal_approx(float(pd), -89.0):
			await shot("figure_aiming_straight_down")
		# THE ARM IS NOT BEING COLLAPSED BY THE AIM. Out here nothing is behind
		# the player, so any shortfall against what `tp_offset()` asked for is
		# the collision probe reacting to the camera being driven at the floor -
		# which is the mechanism that used to end with the body switched off.
		check("aiming %+.0f deg does not make the collision probe pull the arm in"
				% float(pd), reach > wanted - 0.20,
				"the camera is %.2f m from the head against the %.2f m the pitch "
				% [reach, wanted] + "asked for")
		check("...and the body is still drawn at %+.0f deg" % float(pd),
				_player.body.is_shown(), "PlayerAvatar.is_shown()=%s"
				% _player.body.is_shown())
	_player.set_look(deg_to_rad(180.0), 0.0)
	await wait(0.6)

	check("at level aim the WHOLE figure is in frame, boots included",
			level_pts >= FIGURE_LEVEL and level_sole > -1.0,
			"%d of %d sample points inside the frustum; the soles land at ndc "
			% [level_pts, FIGURE_LEVEL] + "%+.3f, where -1.000 is the bottom edge"
			% level_sole)
	check("...and the figure never leaves the frame anywhere in the aim range",
			worst_pts >= FIGURE_MIN,
			"worst is %+.0f deg with %d of %d points in frame, against a %d bar"
			% [worst_pitch, worst_pts, FIGURE_LEVEL, FIGURE_MIN])
	check("...and it is DRAWN there, not just inside a frustum",
			worst_px >= FIGURE_PX_MIN,
			"the thinnest of the five frames paints %d body pixels" % worst_px)

	# THE DEFECT, REINTRODUCED IN THE SAME LAUNCH. Put the camera back on the
	# cell the animation wave shipped and take the same measurement: the boots
	# leave the bottom of the frame and the whole figure count drops.
	var keep_s: Vector3 = Player.TP_SHOULDER
	var keep_a: float = Player.TP_ARM
	Player.TP_SHOULDER = Vector3(1.25, 0.80, 0.0)
	Player.TP_ARM = 3.0
	_player.set_look(deg_to_rad(180.0), 0.0)
	await wait(1.2)
	var old_pts := _figure_points_in_frame()
	var old_sole := _sole_ndc()
	Player.TP_SHOULDER = keep_s
	Player.TP_ARM = keep_a
	await wait(1.2)
	check("[calibration] the camera this replaced cut the boots off the frame",
			old_sole <= -1.0 and old_pts < FIGURE_LEVEL,
			"1.25 / 0.80 / 3.00 puts the soles at ndc %+.3f and only %d of %d "
			% [old_sole, old_pts, FIGURE_LEVEL] + "points in frame, against "
			+ "%.2f / %.2f / %.2f's %+.3f and %d"
			% [keep_s.x, keep_s.y, keep_a, level_sole, level_pts])


## The figure's own sample points, counted against the frustum: the eleven limb
## centres the rig has, plus the SOLE (the player node's origin is its feet) and
## the CROWN. `unproject_position` is meaningless behind the lens, so
## `is_position_behind` is asked first.
func _figure_points_in_frame() -> int:
	var rect := _tree.root.get_visible_rect()
	var n := 0
	for p in _figure_points():
		if not _cam.is_position_behind(p) and rect.has_point(_cam.unproject_position(p)):
			n += 1
	return n


func _figure_points() -> Array[Vector3]:
	var pts: Array[Vector3] = []
	if _player.body != null:
		for b in _player.body.limbs():
			if is_instance_valid(b):
				pts.append((b as Node3D).global_position)
	pts.append(_player.global_position)
	pts.append(_player.global_position + Vector3(0.0, 1.78, 0.0))
	return pts


## Where the soles land vertically, 0 = screen centre, -1 = the bottom edge.
func _sole_ndc() -> float:
	if _cam.is_position_behind(_player.global_position):
		return -9.0
	var rect := _tree.root.get_visible_rect()
	var y := _cam.unproject_position(_player.global_position).y
	return -(y - rect.size.y * 0.5) / (rect.size.y * 0.5)


## Section 2's footprint diff, generalised to any set of nodes with `visible`.
func _footprint_of(_label: String, nodes: Array) -> int:
	var was: Array[bool] = []
	for n in nodes:
		was.append(bool((n as Node3D).visible))
		(n as Node3D).visible = false
	await frames(3)
	await RenderingServer.frame_post_draw
	var bare := _tree.root.get_texture().get_image()
	for i in nodes.size():
		(nodes[i] as Node3D).visible = was[i]
	await frames(3)
	await RenderingServer.frame_post_draw
	var lit := _tree.root.get_texture().get_image()
	var px := 0
	for y in lit.get_height():
		for x in lit.get_width():
			var a := bare.get_pixel(x, y)
			var b := lit.get_pixel(x, y)
			if maxf(maxf(absf(b.r - a.r), absf(b.g - a.g)), absf(b.b - a.b)) > 0.04:
				px += 1
	return px


# =====================================================================
#  3. the camera pulls in instead of going through the world
# =====================================================================
## Three places that break a naive orbit camera: back flat against a dev wall,
## inside the sealed screenshot room, and on the white block's interior ramp.
##
## THE BASELINE IS THE FULL ARM LENGTH, NOT TP_ARM. The camera hangs at
## TP_SHOULDER + (0,0,TP_ARM), so with a 0.62 m shoulder offset the unobstructed
## distance from the head is 3.068 m, not 3.0 - and the first version of this
## check compared against 3.0 and quietly passed a camera that had not moved at
## all. Same mistake in the other direction as the crosshair check: measure the
## thing, do not assume the number.
func _test_camera_collision() -> void:
	note("--- 3. the camera pulls in rather than clipping --------------------")
	if not _player.is_third_person():
		await tap(KEY_V)
		await wait(1.0)
	var full: float = (Player.TP_SHOULDER + Vector3(0.0, 0.0, Player.TP_ARM)).length()
	note("    unobstructed, the camera sits %.3f m from the head" % full)

	# --- back flat against a dev wall ---------------------------------------
	# yaw +90 deg faces -X, so the wall at +X is BEHIND the player and the arm
	# wants to go straight into it.
	var wall_face: float = Yard.TW_X - Yard.TW_THICK * 0.5
	await _stand(Vector3(wall_face - 0.55, Yard.GRASS_Y + 0.05, 4.0), 90.0, 0.0)
	await wait(0.5)
	var arm_wall := _cam.global_position.distance_to(_player.aim_origin())
	note("    back to a dev wall (face x=%.2f, player x=%.2f, facing -X): arm %.2f m"
			% [wall_face, _player.global_position.x, arm_wall])
	check("with a wall behind you the camera pulls IN",
			arm_wall < full - 0.8, "%.2f m of arm against an unobstructed %.2f m"
			% [arm_wall, full])
	check("...and does not end up on the far side of it",
			_cam.global_position.x < wall_face,
			"camera x=%.3f, wall face x=%.2f" % [_cam.global_position.x, wall_face])
	check("...and can still see the player", _line_of_sight_clear(),
			"a ray from the head to the camera hits nothing")
	check("...and is not standing inside anything",
			not _camera_embedded(), "sphere overlap at the camera position")
	await shot("camera_pulled_in_at_a_wall")

	# --- inside the sealed screenshot room -----------------------------------
	# 10 x 10 m interior with 0.4 m walls. Face -X so a SIDE wall is behind the
	# player: the first version stood a metre off the +Z face and faced -Z, which
	# put the doorway directly behind and sent the camera cleanly out through it -
	# correct behaviour, useless test. The side walls have no opening.
	await _stand(Vector3(Yard.SR_CX + 4.0, Yard.PLAZA_Y + 0.05, Yard.SR_CZ),
			90.0, 0.0)
	await wait(0.6)
	var arm_room := _cam.global_position.distance_to(_player.aim_origin())
	note("    in the screenshot room at x=%.2f facing -X (side wall at x=%.2f):"
			% [_player.global_position.x, Yard.SR_CX + Yard.SR_HALF])
	note("    arm %.2f m; a ray straight back hits %s"
			% [arm_room, _behind_the_player()])
	check("the camera pulls in inside a sealed room too", arm_room < full - 0.8,
			"%.2f m of arm" % arm_room)
	check("...and keeps line of sight to the player", _line_of_sight_clear())
	check("...and is not inside the wall", not _camera_embedded())
	await shot("camera_inside_the_screenshot_room")

	# --- on the white block's interior ramp ----------------------------------
	# The same spot critic_visual.gd stands on, so it is known-good ground.
	var run_len: float = Yard.B_FLOOR_H / tan(deg_to_rad(Yard.B_RAMP_PITCH_DEG))
	var in_x: float = Yard.B_X0 + 3.0 + run_len * 0.45
	var in_z: float = Yard.B_Z0 + 4.0 + Yard.B_RAMP_W * 0.5
	var in_y: float = Yard.PLAZA_Y + Yard.B_FLOOR_H * 0.45 + 0.15
	await _stand(Vector3(in_x, in_y, in_z), -90.0, 0.0)
	await wait(0.6)
	var arm_in := _cam.global_position.distance_to(_player.aim_origin())
	note("    on the white block's interior ramp at (%.1f, %.1f, %.1f): arm %.2f m"
			% [in_x, in_y, in_z, arm_in])
	check("the camera keeps line of sight to the player on the interior ramp",
			_line_of_sight_clear(), "arm %.2f m" % arm_in)
	check("...and never ends up embedded in the ramp or the ceiling",
			not _camera_embedded(), "arm %.2f m" % arm_in)

	# --- and it comes back out when the space opens up ----------------------
	await _stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 10.0), 180.0, 0.0)
	await wait(2.0)
	var arm_open := _cam.global_position.distance_to(_player.aim_origin())
	note("    back out on the open plaza the arm recovers to %.2f m of %.2f m"
			% [arm_open, full])
	check("out in the open the arm returns to full length", arm_open > full - 0.15,
			"%.2f m of an unobstructed %.2f m" % [arm_open, full])

	await tap(KEY_V)
	await wait(1.0)


## What is directly behind the player, for when a pull-in check fails and the
## question is "was there anything there at all?".
func _behind_the_player() -> String:
	var from: Vector3 = _player.aim_origin()
	var to: Vector3 = from - _player.aim_dir() * (Player.TP_ARM + 0.5)
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [_player.get_rid()]
	var hit := _world.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return "nothing (open space)"
	return "%s at %.2f m" % [hit.get("collider").name,
			from.distance_to(hit.get("position"))]


## Is the camera physically inside something? A sphere the size of the collision
## probe, at the camera position, must not overlap any body but the player.
func _camera_embedded() -> bool:
	var sphere := SphereShape3D.new()
	sphere.radius = Player.TP_PROBE_R * 0.7
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sphere
	q.transform = Transform3D(Basis.IDENTITY, _cam.global_position)
	q.exclude = [_player.get_rid()]
	q.collide_with_areas = false
	return not _world.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Is there anything between the player's head and the camera? If a ray from one
## to the other hits geometry, the camera is looking through a wall.
func _line_of_sight_clear() -> bool:
	var q := PhysicsRayQueryParameters3D.create(_player.aim_origin(),
			_cam.global_position)
	q.exclude = [_player.get_rid()]
	return _world.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# =====================================================================
#  3b. THE CROSSHAIR IS DRAWN ON THE PIXEL THE RAY HITS, IN BOTH VIEWS
# =====================================================================
## In first person the aim ray starts at the camera, so it projects to the exact
## screen centre and a centred dot is right for free. In third person the camera
## hangs off the head on `Player.TP_SHOULDER` while the ray still starts at the
## HEAD (which section 1 asserts), so a dot pinned to the centre points at
## something the beam will not grab. It was 12 degrees out at the 0.62 m shoulder
## this shipped with, and would have been worse at the 1.25 m one the occlusion
## sweep chose, so `GripCrosshair` now draws the dot on the ray's own landing
## point.
##
## The check reads the dot's ACTUAL drawn position (`focus_px()`), projects the
## world point the beam says its ray hit, and asks the two to agree in pixels —
## and then measures how far a CENTRED dot would have been from the same point,
## which is the defect being fixed, reproduced every run.
const CROSSHAIR_PX := 3.0        ## how close the dot has to be, in pixels

func _test_crosshair_marks_the_ray() -> void:
	note("--- 3b. the crosshair marks what the ray actually hits ---------------")
	var crate := await _place_prop("prop_crate_wood")
	if _player.is_third_person():
		await tap(KEY_V)
		await wait(1.0)
	await _stand(Vector3(crate.global_position.x, Yard.PLAZA_Y + 0.05,
			crate.global_position.z + 5.0), 0.0, 0.0)
	_player.look_at_point(crate.global_position)
	await frames(6)
	var centre: Vector2 = _tree.root.get_visible_rect().size * 0.5

	# --- first person: the dot is the centre, and the ray lands there ---------
	await wait(0.6)
	var fp_hit: Vector3 = _beam.aim_point()
	var fp_dot: Vector2 = _beam.crosshair.focus_px()
	var fp_proj: Vector2 = _cam.unproject_position(fp_hit)
	note("    first person:  ray lands at %s -> %.1f, %.1f px; the dot is at %.1f, %.1f"
			% [fp_hit, fp_proj.x, fp_proj.y, fp_dot.x, fp_dot.y])
	check("first person: the crosshair is on the point the ray hits",
			fp_dot.distance_to(fp_proj) <= CROSSHAIR_PX,
			"%.1f px apart" % fp_dot.distance_to(fp_proj))
	check("...and in first person that IS the screen centre",
			fp_proj.distance_to(centre) <= CROSSHAIR_PX,
			"%.1f px from centre" % fp_proj.distance_to(centre))
	check("...and the ray really landed on the crate",
			fp_hit.distance_to(crate.global_position) < 1.2,
			"%.2f m from the crate's centre"
			% fp_hit.distance_to(crate.global_position))

	# --- third person: it follows the ray off the centre ---------------------
	await tap(KEY_V)
	await wait(1.6)
	var tp_hit: Vector3 = _beam.aim_point()
	var tp_proj: Vector2 = _cam.unproject_position(tp_hit)
	var tp_dot: Vector2 = _beam.crosshair.focus_px()
	var off := tp_proj.distance_to(centre)
	note("    third person: ray lands at %s -> %.1f, %.1f px; the dot is at %.1f, %.1f"
			% [tp_hit, tp_proj.x, tp_proj.y, tp_dot.x, tp_dot.y])
	note("    a dot pinned to the screen centre would be %.0f px away from it" % off)
	check("third person: the crosshair still marks the point the ray hits",
			tp_dot.distance_to(tp_proj) <= CROSSHAIR_PX,
			"%.1f px apart" % tp_dot.distance_to(tp_proj))
	check("...and it really landed on the crate in this view too",
			tp_hit.distance_to(crate.global_position) < 1.2,
			"%.2f m from the crate's centre"
			% tp_hit.distance_to(crate.global_position))
	# THE DEFECT, REPRODUCED: the old centred dot, measured against the same ray.
	check("[calibration] ...where a centre-pinned dot would MISS it",
			off > CROSSHAIR_PX * 6.0,
			"the screen centre is %.0f px from where the ray lands, on a %d px "
			% [off, int(_tree.root.get_visible_rect().size.x)]
			+ "wide frame - that is what the dot used to be drawn at")
	await shot("crosshair_third_person")

	# --- AND AT EVERY PITCH, NOT JUST THE ONE THE CAMERA WAS TUNED AT ---------
	# The framing wave made the arm SCALE with the aim pitch (see 2b), which
	# moves the camera - and the dot is drawn on the projection of the ray's
	# landing point, so if the two ever came apart it would be here. Nine
	# pitches across the whole range `Player.PITCH_LIMIT` allows.
	var worst := 0.0
	var worst_p := 0.0
	var off_screen := 0
	var furthest := 0.0
	var rect := _tree.root.get_visible_rect()
	for i in 9:
		var pd := -89.0 + 22.25 * float(i)
		_player.set_look(_player.yaw, deg_to_rad(pd))
		# The dot SLIDES at FOCUS_RATE; give it time to arrive at the new point.
		await wait(0.7)
		var hit: Vector3 = _beam.aim_point()
		var proj: Vector2 = _cam.unproject_position(hit)
		var dot: Vector2 = _beam.crosshair.focus_px()
		var d := dot.distance_to(proj)
		if d > worst:
			worst = d
			worst_p = pd
		if not rect.has_point(dot) or _cam.is_position_behind(hit):
			off_screen += 1
		furthest = maxf(furthest, proj.distance_to(rect.size * 0.5))
		note("    aim %+6.1f deg: ray lands %5.1f m out -> %6.1f, %6.1f px; dot %6.1f, %6.1f"
				% [pd, _player.aim_origin().distance_to(hit), proj.x, proj.y,
						dot.x, dot.y])
	check("the crosshair marks the ray at EVERY pitch, not only at level aim",
			worst <= CROSSHAIR_PX,
			"worst disagreement over -89..+89 is %.1f px at %+.0f deg (tol %.0f)"
			% [worst, worst_p, CROSSHAIR_PX])
	check("...and the dot never leaves the frame doing it", off_screen == 0,
			"%d of 9 pitches put the dot off screen; the furthest the landing "
			% off_screen + "point gets from centre is %.0f px of a %d px frame"
			% [furthest, int(rect.size.x)])
	_player.set_look(_player.yaw, 0.0)
	await wait(0.7)

	await tap(KEY_V)
	await wait(1.0)
	if is_instance_valid(crate):
		crate.queue_free()
	await frames(4)


# =====================================================================
#  4. THE GRIP BEAM WORKS IN BOTH VIEWS
# =====================================================================
func _test_beam_in_both_views() -> void:
	note("--- 4. the Grip Beam in both views ---------------------------------")
	var crate := await _place_prop("prop_crate_wood")
	await _stand(crate.global_position + Vector3(0.0, 0.0, 4.0)
			- Vector3(0.0, crate.global_position.y - Yard.PLAZA_Y - 0.05, 0.0),
			0.0, 0.0)
	_player.look_at_point(crate.global_position)
	await frames(4)

	# --- first person --------------------------------------------------------
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(2)
	check("first person: left-click grabs the crate", _beam.held_body() == crate)
	await look(Vector2(0.0, -150.0), 10)
	await wait(1.2)
	var dist_fp := _player.aim_origin().distance_to(crate.global_position)
	var muzzle_fp := _beam.beam_origin().distance_to(_cam.global_position)
	note("    first person: carried %.2f m from the head; the beam leaves a point"
			% dist_fp)
	note("    %.3f m from the camera (i.e. the viewmodel's emitter)" % muzzle_fp)
	check("...and the beam leaves the viewmodel, right at the lens",
			muzzle_fp < 0.6, "beam origin is %.3f m from the camera" % muzzle_fp)
	var beam_fp := await _beam_footprint("beam_first_person")

	# --- switch views WHILE HOLDING -----------------------------------------
	await tap(KEY_V)
	await wait(1.2)
	check("the prop is still held after switching view", _beam.held_body() == crate,
			"held=%s" % _beam.held_body())
	var dist_tp := _player.aim_origin().distance_to(crate.global_position)
	note("    third person: carried %.2f m from the head (it was %.2f m in first"
			% [dist_tp, dist_fp])
	note("    person - if the ray had moved to the camera this would be ~3 m more)")
	check("THE CARRY DISTANCE DOES NOT GAIN THE CAMERA ARM",
			absf(dist_tp - dist_fp) < 0.35,
			"%.2f m in third person vs %.2f m in first" % [dist_tp, dist_fp])

	var from_hands := _beam.beam_origin().distance_to(_player.beam_origin())
	var from_cam := _beam.beam_origin().distance_to(_cam.global_position)
	note("    the beam now leaves a point %.3f m from the player's hands and %.3f m"
			% [from_hands, from_cam])
	note("    from the camera - i.e. it comes out of the body, not out of the lens")
	check("in third person the beam leaves the player's HANDS",
			from_hands < 0.15, "%.3f m from the hand muzzle" % from_hands)
	check("...and not the camera", from_cam > 2.0,
			"%.3f m from the camera" % from_cam)
	var beam_tp := await _beam_footprint("beam_third_person")

	# THIRD PERSON IS THE HARD CASE FOR THE BEAM and the number says so. The
	# camera looks ALONG the aim line and the beam runs along that same line from
	# the hands, so it is seen almost exactly end-on, with the player's body and
	# the carried prop in front of most of it. Swinging the view does not help:
	# camera, player and prop all yaw together, so the geometry is identical -
	# measured, 175 px before and 175 px after a 33 degree swing, to the pixel.
	# The fix is in the tool (the beam thickens with view_blend), not in the test.
	note("    beam pixels drawn: %d in first person, %d in third (the beam is seen"
			% [int(beam_fp), int(beam_tp)])
	note("    end-on from behind the player, so third person will always be lower)")
	check("the beam is actually RENDERED in first person", int(beam_fp) > 1000,
			"%d px" % int(beam_fp))
	check("...and is legibly rendered in third person too", int(beam_tp) > 350,
			"%d px (it was 175 before the beam was widened with camera distance)"
			% int(beam_tp))

	# --- and it still works as a tool from back here -------------------------
	var p0 := crate.global_position
	await look(Vector2(-200.0, 0.0), 10)
	await wait(1.2)
	var moved := p0.distance_to(crate.global_position)
	note("    a further 26 deg look in third person carried the crate %.2f m" % moved)
	check("aiming still carries the prop in third person", moved > 1.0,
			"%.2f m" % moved)
	await shot("carrying_in_third_person")

	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(2)
	check("...and releasing still drops it", _beam.held_body() == null)

	# --- grabbing FROM SCRATCH in third person -------------------------------
	await settle([crate], 8.0)
	_player.velocity = Vector3.ZERO
	_player.global_position = crate.global_position + Vector3(0.0, 0.0, 4.0) \
			- Vector3(0.0, crate.global_position.y - Yard.PLAZA_Y - 0.05, 0.0)
	await frames(2)
	_player.look_at_point(crate.global_position)
	await frames(4)
	await wait(0.4)
	check("the crosshair still finds a prop in third person",
			_beam.hovered_body() == crate,
			"hover=%s" % (_beam.hovered_body().name if _beam.hovered_body() else "nothing"))
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	check("...and a fresh grab works from third person", _beam.held_body() == crate,
			"held=%s" % _beam.held_body())
	var dist_new := _player.aim_origin().distance_to(crate.global_position)
	check("...at a sane distance, not out at the end of the camera arm",
			dist_new < GripBeam.MAX_DIST + 0.8,
			"%.2f m from the head (MAX_DIST %.2f)" % [dist_new, GripBeam.MAX_DIST])
	await shot("grabbed_from_third_person")
	await mouse_button(MOUSE_BUTTON_LEFT, false)

	await tap(KEY_V)
	await wait(1.0)
	await _clear()


## Count the pixels the beam meshes paint, by capturing the same frame with them
## hidden and with them shown.
## Uses GripBeam.show_beam(), not `visible = false` on the meshes: the tool
## rewrites their visibility every frame it is carrying something, so a raw
## visible-toggle comes back with the beam still in the "off" capture.
func _beam_footprint(label: String) -> int:
	_beam.show_beam(false)
	await frames(3)
	await RenderingServer.frame_post_draw
	var bare := _tree.root.get_texture().get_image()
	_beam.show_beam(true)
	await frames(3)
	await shot(label)
	var lit := _tree.root.get_texture().get_image()
	var px := 0
	for y in lit.get_height():
		for x in lit.get_width():
			var a := bare.get_pixel(x, y)
			var b := lit.get_pixel(x, y)
			if maxf(maxf(absf(b.r - a.r), absf(b.g - a.g)), absf(b.b - a.b)) > 0.04:
				px += 1
	return px


# =====================================================================
#  plumbing
# =====================================================================
func _stand(pos: Vector3, yaw_deg: float, pitch_deg: float) -> void:
	_player.velocity = Vector3.ZERO
	_player.global_position = pos
	_player.set_look(deg_to_rad(yaw_deg), deg_to_rad(pitch_deg))
	await frames(4)
	_player.global_position = pos
	_player.set_look(deg_to_rad(yaw_deg), deg_to_rad(pitch_deg))
	await frames(4)


func _place_prop(id: String) -> RigidBody3D:
	var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
	var b := Props.spawn(id, Transform3D(Basis.IDENTITY,
			Vector3(0.0, Yard.PLAZA_Y + half + 0.02, 0.0)))
	await wait(0.3)
	await settle([b], 6.0)
	return b


func _clear() -> void:
	for p in Props.all_props():
		p.queue_free()
	await frames(4)


func _collect(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		_collect(c, out)


# =====================================================================
#  5. THE TOOL IS IN THE PLAYER'S HANDS IN THIRD PERSON
# =====================================================================
## "In third person I also don't see the weapons." Both halves of the fix are
## measured here rather than asserted: WHERE the tool is (its emitter against the
## avatar's own declared hand point, two independent things that have to agree)
## and WHETHER IT IS DRAWN (pixels, by capturing the same pose twice with the
## tool switched off).
##
## The Multi-Tool's screen gets one more question, because §5 asks for "a live
## screen texture that names the active tool" and a readout you cannot read is
## decoration: the rendered pixels of the device must DIFFER between two tools.
## That is the testable form of "readable enough to tell which tool is active" —
## it does not care what font is on it, only that a player looking at the frame
## is receiving different information for Weld and for Rope.
const SCREEN_DIFF_PX := 40

func _test_tool_in_the_hands() -> void:
	note("--- 5. the tool is in the player's hands in third person -------------")
	await _clear()
	await _stand(Vector3(-10.0, Yard.PLAZA_Y + 0.05, 8.0), 180.0, -4.0)
	if not _player.is_third_person():
		await tap(KEY_V)
		await wait(1.2)

	# --- the Grip Beam -----------------------------------------------------
	await pick_tool("Grip Beam")
	await wait(0.4)
	var hand: Transform3D = _player.hand_transform()
	var emitter: Vector3 = _beam.muzzle.global_position
	var from_hand := emitter.distance_to(hand.origin)
	var from_cam := emitter.distance_to(_cam.global_position)
	note("    the Grip Beam's emitter ring sits %.3f m from the avatar's hand and"
			% from_hand)
	note("    %.3f m from the camera; the model is 0.63 m long" % from_cam)
	check("the Grip Beam is HELD: its emitter is within the tool's own length of "
			+ "the hand", from_hand < 0.70, "%.3f m" % from_hand)
	check("...and nowhere near the camera", from_cam > 2.0, "%.3f m" % from_cam)
	check("...and the tool agrees with where the player says the beam leaves",
			emitter.distance_to(_player.beam_origin()) < 0.30,
			"%.3f m between the model's emitter ring and Player.beam_origin()"
			% emitter.distance_to(_player.beam_origin()))
	var beam_px := await _tool_footprint("tool_in_hand_gripbeam")
	note("    the Grip Beam paints %d pixels of the third-person frame" % beam_px)
	check("the Grip Beam is VISIBLE in third person (pixels, not faith)",
			beam_px > 900, "%d px" % beam_px)

	# --- the Multi-Tool ----------------------------------------------------
	await pick_tool("Weld")
	await wait(0.5)
	check("switching to the Multi-Tool puts THAT in the hand instead",
			device.held_in_hand() and not _beam.rig.visible,
			"device in hand=%s, beam visible=%s"
			% [device.held_in_hand(), _beam.rig.visible])
	var dev_hand: Vector3 = device.muzzle_position()
	var dh := dev_hand.distance_to((_player.hand_transform() as Transform3D).origin)
	note("    the Multi-Tool's emitter nub is %.3f m from the hand" % dh)
	check("the Multi-Tool is held too", dh < 0.70, "%.3f m" % dh)
	var dev_px := await _tool_footprint("tool_in_hand_multitool")
	note("    the Multi-Tool paints %d pixels of the third-person frame" % dev_px)
	check("the Multi-Tool is VISIBLE in third person", dev_px > 700,
			"%d px" % dev_px)

	# --- the screen says which tool ---------------------------------------
	var weld := await _device_pixels("screen_weld")
	check("the device's screen names the tool it is holding", device.screen_text()
			.to_lower().contains("weld"), "screen reads '%s'" % device.screen_text())
	await pick_tool("Rope")
	await wait(0.6)
	var rope := await _device_pixels("screen_rope")
	check("...and it changes when the tool does", device.screen_text()
			.to_lower().contains("rope"), "screen reads '%s'" % device.screen_text())
	var diff := _diff_px(weld, rope)
	note("    the device's own pixels differ on %d of the frame between WELD and "
			% diff + "ROPE - i.e. a player looking at the character can tell which")
	note("    tool is in their hands without opening anything")
	check("the screen is legible enough to TELL WELD FROM ROPE in third person",
			diff >= SCREEN_DIFF_PX,
			"%d pixels differ (bar %d); the device is drawn at MultiTool.TP_SCALE "
					% [diff, SCREEN_DIFF_PX] + "%.2f" % MultiTool.TP_SCALE)
	await pick_tool("Grip Beam")
	await wait(0.4)


## Capture the pose twice - overlays off, overlays on - and count what changed
## INSIDE A BOX AROUND THE HAND. `GripBeam.set_viewmodels_visible()` is the only
## honest switch (setting `visible = false` on the rig comes back with the tool
## still drawn, because both tools rewrite their own visibility every frame), but
## it also takes the crosshair and the bottom-right HUD panel with it - so a
## whole-frame diff counts the HUD as "the tool" and reads 26,000 px. The box is
## centred on the avatar's own hand and is 320 px across at any resolution, which
## is about twice the tool's own footprint at a 3 m camera arm.
const HAND_BOX_PX := 160

func _tool_footprint(label: String) -> int:
	GripBeam.set_viewmodels_visible(_tree, false)
	await frames(3)
	await RenderingServer.frame_post_draw
	var bare := _tree.root.get_texture().get_image()
	GripBeam.set_viewmodels_visible(_tree, true)
	await frames(3)
	await shot(label)
	var lit := _tree.root.get_texture().get_image()
	var c: Vector2 = _cam.unproject_position(
			(_player.hand_transform() as Transform3D).origin)
	var x0 := clampi(int(c.x) - HAND_BOX_PX, 0, lit.get_width() - 1)
	var y0 := clampi(int(c.y) - HAND_BOX_PX, 0, lit.get_height() - 1)
	var x1 := clampi(int(c.x) + HAND_BOX_PX, 0, lit.get_width())
	var y1 := clampi(int(c.y) + HAND_BOX_PX, 0, lit.get_height())
	var px := 0
	for y in range(y0, y1):
		for x in range(x0, x1):
			var a := bare.get_pixel(x, y)
			var b := lit.get_pixel(x, y)
			if maxf(maxf(absf(b.r - a.r), absf(b.g - a.g)), absf(b.b - a.b)) > 0.04:
				px += 1
	return px


## The rendered pixels of the DEVICE ITSELF, cropped to its own screen rectangle
## so the comparison cannot accidentally be measuring the plaza behind it. The
## rectangle is projected from the model's own screen quad, so it follows the
## device wherever the hand puts it.
func _device_pixels(label: String) -> Image:
	await frames(3)
	await shot(label)
	var img := _tree.root.get_texture().get_image()
	var c: Vector2 = _cam.unproject_position(device.muzzle_position())
	var r := 46
	var x0 := clampi(int(c.x) - r, 0, img.get_width() - 1)
	var y0 := clampi(int(c.y) - r, 0, img.get_height() - 1)
	var w := clampi(r * 2, 1, img.get_width() - x0)
	var h := clampi(r * 2, 1, img.get_height() - y0)
	return img.get_region(Rect2i(x0, y0, w, h))


func _diff_px(a: Image, b: Image) -> int:
	if a == null or b == null or a.get_width() != b.get_width():
		return 0
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			if maxf(maxf(absf(p.r - q.r), absf(p.g - q.g)), absf(p.b - q.b)) > 0.06:
				n += 1
	return n


# =====================================================================
#  6. EVERY TOOL FIRES FROM THIRD PERSON
# =====================================================================
## "...can't use them any more." A test that asserts the BEAM works is not the
## same as a player being able to use the belt, so this drives all fourteen from
## back here with real clicks on real props and counts what the belt says it did.
##
## The proof is `ToolManager.tool_fired`, which every SandboxTool re-emits
## through the manager, plus the outcome for the four whose effect is easiest to
## read wrongly (the beam grabs, the weld makes a constraint, the remover deletes,
## the colour tool repaints). Two clicks are sent to every tool because half the
## belt is two-click: a one-click tool simply fires twice.
var _fired: Array[String] = []

func _test_every_tool_from_third_person() -> void:
	note("--- 6. every tool fires from third person ---------------------------")
	await _clear()
	if not _player.is_third_person():
		await tap(KEY_V)
		await wait(1.2)
	mount.tool_fired.connect(func(n: String, _p: Vector3) -> void: _fired.append(n))

	var names := tool_names()
	note("    the belt has %d tools: %s" % [names.size(), ", ".join(names)])
	check("§9's fourteen tools are on the belt", names.size() >= 14,
			"%d tools" % names.size())

	var worked: Array[String] = []
	var failed: Array[String] = []
	for n in names:
		var tool_name := String(n)
		var ok := await _fire_from_third_person(tool_name)
		if ok:
			worked.append(tool_name)
		else:
			failed.append(tool_name)
	note("    fired from third person: %s" % ", ".join(worked))
	check("EVERY tool on the belt is usable in third person", failed.is_empty(),
			"%d of %d worked; these did not: %s"
			% [worked.size(), names.size(),
					"none" if failed.is_empty() else ", ".join(failed)])
	await _clear()
	await tap(KEY_V)
	await wait(1.0)


func _fire_from_third_person(tool_name: String) -> bool:
	await _clear()
	var a := await _place_prop_at("prop_crate_wood", Vector3(-8.0, 0.0, 4.0))
	var b := await _place_prop_at("prop_crate_wood", Vector3(-8.0, 0.0, 6.2))
	await _stand(Vector3(-8.0, Yard.PLAZA_Y + 0.05, 10.5), 0.0, 0.0)
	if not await pick_tool(tool_name):
		return false
	# A MELEE TOOL HAS A REACH AND THIS RIG STANDS OUTSIDE IT. The viewpoint
	# above is 4.3-6.5 m from the two crates, which is right for the fourteen
	# tools that work down a ray and wrong for the one that swings a 0.78 m
	# hammer 2.4 m. A tool that DECLARES its own reach is driven from inside it;
	# nothing else about this case moves, and the claim ("every tool on the belt
	# is usable in third person") is unchanged - it is the method that was
	# assuming range.
	var ring := 4.6
	var live := mount.active()
	if live != null and live.has_method("reach"):
		var r := float(live.call("reach"))
		if r < 4.0 and is_instance_valid(a):
			ring = maxf(r * 0.55, 1.2)
			await _stand(a.global_position
					+ Vector3(0.0, Yard.PLAZA_Y + 0.05 - a.global_position.y, ring),
					0.0, 0.0)
	_fired.clear()
	var painted_before := Color(0, 0, 0)
	if tool_name.to_lower().contains("colour") and is_instance_valid(a):
		painted_before = _albedo_of(a)

	if tool_name == "Grip Beam":
		# THE NEAR CRATE, and that is not arbitrary. The two are 2.2 m apart on
		# the same line out of the player's eye, so a ray aimed at the far one
		# passes straight through the near one at 1.29 m - inside its 1.7 m top -
		# and the beam correctly grabs what the crosshair is actually on. Aiming
		# at the far crate and asserting the far crate came back was a bug in
		# this scenario, not in the tool.
		_player.look_at_point(b.global_position)
		await frames(6)
		await mouse_button(MOUSE_BUTTON_LEFT, true)
		await frames(4)
		var held := _beam.held_body()
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await frames(3)
		return held == b

	var links_before := ToolConstraint.all(_tree).size()
	var props_before := Props.all_props().size()
	if is_instance_valid(a):
		await click_prop(a, ring)
	if is_instance_valid(b):
		await click_prop(b, ring)
	# 0.9 s, not 0.5: the Yard Sledge's blow lands 0.24 s into a 0.46 s arc and
	# then recovers for 0.34 more, so a 0.5 s window catches the first swing and
	# eats the second.
	await wait(0.9)

	if not _fired.is_empty():
		return true
	# Two tools do their work without the belt's own signal being the readable
	# part of it, so their OUTCOME is the proof instead.
	if ToolConstraint.all(_tree).size() > links_before:
		return true
	if Props.all_props().size() != props_before:
		return true
	if tool_name.to_lower().contains("colour") and is_instance_valid(a):
		return _albedo_of(a) != painted_before
	return false


func _albedo_of(p: RigidBody3D) -> Color:
	var out := Color(0, 0, 0)
	var meshes: Array[MeshInstance3D] = []
	_collect(p, meshes)
	for m in meshes:
		var mat := m.get_surface_override_material(0) as StandardMaterial3D
		if mat != null:
			return mat.albedo_color
	return out


func _place_prop_at(id: String, at: Vector3) -> RigidBody3D:
	var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
	var b := Props.spawn(id, Transform3D(Basis.IDENTITY,
			Vector3(at.x, Yard.PLAZA_Y + half + 0.02, at.z)))
	await wait(0.3)
	await settle([b], 5.0)
	return b
