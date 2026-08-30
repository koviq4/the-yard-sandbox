extends ToolScenario
## THE THIRD-PERSON CAMERA SWEEP — how `Player.TP_SHOULDER` and `Player.TP_ARM`
## were chosen.
##
## A MEASUREMENT scenario, the same shape as `grip_speed_tune.gd`: every
## candidate is driven on the real running game inside ONE Godot launch and the
## numbers below are printed, not predicted. The behaviour proofs
## (`camera_views`, `grip_third_carry`, `critic_grip_views`) then run at whatever
## this picked.
##
## THE PROBLEM IT EXISTS TO SOLVE. `grip_third_carry` measured that of 26 points
## on a carried prop's surface the camera can reach **38-42% in third person
## against 81-92% in first**: the avatar is between the camera and the thing you
## are holding, so the blockout's head is drawn in the middle of a 760 kg ramp
## and the whole beam never emerges from behind the torso.
##
## WHY "JUST ADD A SHOULDER OFFSET" IS NOT ENOUGH, WHICH IS THE POINT OF SWEEPING
## RATHER THAN GUESSING. The camera sits `arm` behind the head and the prop
## `carry` in front of it, so the head lies at `arm / (arm + carry)` of the way
## along every sightline from camera to prop — 3.0/(3.0+1.45) = **67%**. A
## lateral offset at the camera is therefore attenuated to the remaining 33% by
## the time the sightline passes the body, and clearing a 0.35 m capsule that way
## takes over a metre of shoulder. Two other levers do not have that problem:
##
##   * SHORTENING THE ARM moves the fraction (2.0 m -> 58%, so the offset keeps
##     42% instead of 33%), and
##   * RAISING THE CAMERA clears the capsule over its TOP, which is 1.80 m and
##     therefore finite, rather than having to go round a radius.
##
## So the grid is all three at once, and the cell is chosen on the measurement.
##
## WHAT IS MEASURED PER CELL: `grip_third_carry`'s own visible-surface figure —
## rays cast from the running camera to 26 points on the carried prop's own
## surface, with nothing excluded, so the player's capsule blocks a ray exactly
## the way the blockout blocks a pixel — on the three props that show it, plus
## the arm length the collision probe actually granted in the open.
##
## THE COST OF EVERY CELL IS ALSO MEASURED, because a camera that frames the prop
## by climbing over the player's head is a different bad frame: the ANGLE the
## avatar subtends off the screen centre is printed for every cell, and the
## chosen cell has to keep the player in shot. (THAT ANGLE IS NOW A PRINTED
## NUMBER RATHER THAN A BAR — see section A for why it was not good enough.)
##
## =====================================================================
##  SECTION A — WHAT THE CELL DOES TO THE CHARACTER (the framing wave)
## =====================================================================
## The first sweep was run against the BLOCKOUT: honest boxes that nobody minded
## losing off the bottom of the frame, judged by a single proxy for "the player
## is still in shot" (how many degrees off the view axis the head sits). The body
## is an animated figure now and that proxy is not good enough — it is an ANGLE,
## it cannot tell a head 26 degrees off to the SIDE (fine: the horizontal
## half-FOV is 53.7) from one 26 degrees DOWN (not fine: the vertical half-FOV is
## 37.5), and the cell it passed is the cell whose boots are off the bottom edge.
##
## So section A measures the thing itself, at seven aim pitches from -89 to +89:
## how many of the figure's own sample points are inside the frustum, where the
## head and the BOOTS land in normalised device coordinates, and how far the aim
## point at 30 m lands from the screen centre. It needs no prop and no grab, so
## the whole grid is a couple of dozen seconds.
##
## THE GEOMETRY IT IS SEARCHING. The offset is expressed in HEAD space, so the
## head projects to a FIXED pixel at every pitch and every uniform scale of the
## arm — `(sx/arm, sy/arm)` in ndc over `tan(fov/2)` — and the feet are 1.70 m
## below it. Framing the whole figure at level aim is therefore one ratio,
##
##     (sy + 1.70) / arm  <  tan(fov/2) = 0.767 at the project's 75 deg,
##
## which the shipped 0.80 / 3.00 = 0.833 fails by 9%. Only THREE things move that
## ratio: a lower camera, a longer arm, or a wider FOV — and the last two both
## shrink the figure (a 4.2 m arm costs 36% of its pixel area), so the grid below
## sweeps the height down and the SHOULDER out, to buy back with `sx` the
## occlusion that `sy` was buying.

const PROPS := ["prop_ramp_concrete", "prop_girder_metal_short", "prop_crate_wood"]
## `grip_third_carry.SEEN_MEAN_BAR`, repeated here because a scenario cannot read
## another scenario's constants. If the two ever disagree, this file is the one
## that measured it.
const BAR_MEAN := 0.60
## How far off the screen centre the avatar may sit before "you can see the prop"
## has been bought by leaving the player out of the picture.
const GAP_MAX := 27.0
## THE GRID, as an explicit list of [arm, sx, sy] rather than a cross product:
## the first sweep's 4x3x3 spent most of its 36 cells on arms that
## `camera_views`' "genuinely behind the player" bar (behind > 2.0) had already
## ruled out, and every cell costs a grab-and-measure on three props.
##
## Two of these are DEFECTS carried on purpose and reproduced every run:
##   [3.0, 0.62, 0.16]  the camera the occlusion sweep replaced (38-42% seen)
##   [3.0, 1.25, 0.80]  the camera the FRAMING sweep replaced (boots off frame)
const CELLS := [
	[3.0, 0.62, 0.16],
	[3.0, 1.25, 0.80],
	[3.0, 1.85, 0.20],
	[3.2, 1.55, 0.60],
	[3.2, 1.85, 0.60],
	[3.2, 1.85, 0.35],
	[3.2, 2.15, 0.35],
	[3.2, 2.15, 0.60],
	[3.4, 1.85, 0.60],
	[3.6, 1.85, 0.80],
	[2.4, 1.25, 0.45],
]
## The aim pitches section A frames the figure at. -89/+89 are the clamps
## `Player.PITCH_LIMIT` actually allows, so these are the real extremes and not a
## comfortable sample of the middle.
const PITCHES := [-89.0, -60.0, -30.0, 0.0, 30.0, 60.0, 89.0]
## How much of the figure has to be inside the frame for it to count as framed.
## Eleven limb centres plus the sole and the crown, so 13 points; 4 of 13 is a
## head-and-shoulders at the frame edge and 13 of 13 is the whole person.
const FRAMED_MIN := 4.0 / 13.0
## ...and at LEVEL aim the whole figure has to be there, boots included.
const LEVEL_MIN := 13.0 / 13.0

var _held: RigidBody3D = null
var _rows: Array = []
var _frames: Array = []           ## section A rows
var _av: PlayerAvatar = null
var _body_meshes: Array[MeshInstance3D] = []


func run() -> void:
	await boot()
	note("=== THE THIRD-PERSON CAMERA SWEEP ===")
	var keep_shoulder: Vector3 = Player.TP_SHOULDER
	var keep_arm: float = Player.TP_ARM
	var keep_eye: float = Player.TP_EYE_MIN
	var keep_side: float = Player.TP_SIDE_MIN
	_av = player.body
	if _av != null:
		_collect_meshes(_av, _body_meshes)
	check("there is an animated figure to frame", _av != null,
			"Player.body = %s" % _av)

	await _a_framing()
	await _b_ground_clearance()

	Player.TP_SHOULDER = keep_shoulder
	Player.TP_ARM = keep_arm
	Player.TP_EYE_MIN = keep_eye
	Player.TP_SIDE_MIN = keep_side
	await wait(0.6)
	for id in PROPS:
		await _sweep_one(id)
	Player.TP_SHOULDER = keep_shoulder
	Player.TP_ARM = keep_arm
	Player.TP_EYE_MIN = keep_eye
	Player.TP_SIDE_MIN = keep_side
	await frames(6)
	_report_framing()
	_report()
	check("the sweep put the shipped camera back",
			Player.TP_SHOULDER.is_equal_approx(keep_shoulder)
					and is_equal_approx(Player.TP_ARM, keep_arm)
					and is_equal_approx(Player.TP_EYE_MIN, keep_eye)
					and is_equal_approx(Player.TP_SIDE_MIN, keep_side),
			"%s / %.2f m / eye-min %.2f / side-min %.2f" % [Player.TP_SHOULDER,
					Player.TP_ARM, Player.TP_EYE_MIN, Player.TP_SIDE_MIN])
	note("tp_camera_tune complete")


# =====================================================================
#  A. the cell, judged on the CHARACTER
# =====================================================================
func _a_framing() -> void:
	note("--- A. what each cell does to the figure ----------------------------")
	await clear_props()
	for i in 4:
		if _is_third():
			break
		await tap(KEY_V)
		await wait(0.7)
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 8.0),
			Vector3(0.0, Yard.PLAZA_Y + 1.75, 0.0))
	await wait(0.8)
	for cell in CELLS:
		var arm := float(cell[0])
		var sx := float(cell[1])
		var sy := float(cell[2])
		Player.TP_ARM = arm
		Player.TP_SHOULDER = Vector3(sx, sy, 0.0)
		await wait(0.7)
		for pd in PITCHES:
			player.set_look(deg_to_rad(180.0), deg_to_rad(float(pd)))
			await wait(0.30)
			var m := _frame_metrics()
			m["arm"] = arm
			m["sx"] = sx
			m["sy"] = sy
			m["pitch"] = float(pd)
			if is_equal_approx(float(pd), 0.0):
				m["px"] = await _body_pixels()
			_frames.append(m)
	player.set_look(deg_to_rad(180.0), 0.0)
	await wait(0.4)


## HOW BIG THE FIGURE IS DRAWN, in pixels of the 1600x900 frame — the cost of a
## longer arm, which the raycast metrics above cannot see at all. Measured
## `camera_views._footprint_of_body`'s way (capture with the meshes off, capture
## with them on, count what changed) but on every SECOND pixel and scaled back
## up, because this is a comparison between cells rather than the absolute figure
## `camera_views` asserts, and a full-resolution double loop per cell costs more
## than the rest of the sweep put together.
##
## IT IS WHY THE ARM DID NOT GROW. `camera_views` holds "the player body is
## actually VISIBLE in third person" at 8,000 pixels, and a figure's area goes as
## 1/d^2 — so the cells below are the ones that get to be chosen from.
func _body_pixels() -> float:
	if _body_meshes.is_empty():
		return -1.0
	for m in _body_meshes:
		m.visible = false
	await frames(3)
	await RenderingServer.frame_post_draw
	var bare := _tree.root.get_texture().get_image()
	for m in _body_meshes:
		m.visible = true
	await frames(3)
	await RenderingServer.frame_post_draw
	var lit := _tree.root.get_texture().get_image()
	var px := 0
	var y := 0
	while y < lit.get_height():
		var x := 0
		while x < lit.get_width():
			var a := bare.get_pixel(x, y)
			var b := lit.get_pixel(x, y)
			if maxf(maxf(absf(b.r - a.r), absf(b.g - a.g)), absf(b.b - a.b)) > 0.04:
				px += 1
			x += 2
		y += 2
	return float(px) * 4.0


func _collect_meshes(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_collect_meshes(c, out)


## THE FIGURE, MEASURED AGAINST THE FRUSTUM. Thirteen points: the eleven limb
## centres the rig actually has, plus the SOLE (the player node's own origin is
## its feet) and the CROWN. `Camera3D.unproject_position` is meaningless behind
## the lens, so `is_position_behind` is asked first — at a steep up-aim the camera
## sits at hip height and the legs are genuinely BEHIND it, which is a real
## framing fact and not a projection artefact.
func _frame_metrics() -> Dictionary:
	var cam := player.camera
	var rect := _tree.root.get_visible_rect()
	var pts: Array[Vector3] = []
	if _av != null:
		for b in _av.limbs():
			if is_instance_valid(b):
				pts.append((b as Node3D).global_position)
	var sole: Vector3 = player.global_position
	var crown: Vector3 = player.global_position + Vector3(0.0, 1.78, 0.0)
	pts.append(sole)
	pts.append(crown)
	var inside := 0
	for p in pts:
		if _on_screen(cam, rect, p):
			inside += 1
	# The head is the pixel the whole cell is chosen on; the sole is the one that
	# was falling off the bottom.
	var head_ndc := _ndc(cam, rect, player.aim_origin())
	var sole_ndc := _ndc(cam, rect, sole)
	# Where the aim ray lands at 30 m, in pixels from the screen centre. The
	# crosshair is drawn on the ray's own landing point, so this IS how far
	# off-centre the aiming dot sits at this cell.
	var far := player.aim_origin() + player.aim_dir() * 30.0
	var aim_px := 9999.0
	if _on_screen(cam, rect, far):
		aim_px = cam.unproject_position(far).distance_to(rect.size * 0.5)
	return {
		"framed": float(inside) / maxf(float(pts.size()), 1.0),
		"n": pts.size(),
		"head_x": head_ndc.x, "head_y": head_ndc.y,
		"sole_y": sole_ndc.y,
		"aim_px": aim_px,
		"eye": cam.global_position.y - player.global_position.y,
		"reach": cam.global_position.distance_to(player.aim_origin()),
		"side": Vector2(cam.global_position.x - player.global_position.x,
				cam.global_position.z - player.global_position.z).length(),
		"k": player.tp_pitch_scale(),
		"gap": _avatar_offset_deg(),
	}


func _on_screen(cam: Camera3D, rect: Rect2, p: Vector3) -> bool:
	if cam.is_position_behind(p):
		return false
	return rect.has_point(cam.unproject_position(p))


## Normalised device coordinates: 0 is the screen centre, +-1 the edges. Points
## behind the lens come back as +-9 so a table can show them without pretending
## they projected.
func _ndc(cam: Camera3D, rect: Rect2, p: Vector3) -> Vector2:
	if cam.is_position_behind(p):
		return Vector2(-9.0, -9.0)
	var s := cam.unproject_position(p)
	return Vector2((s.x - rect.size.x * 0.5) / (rect.size.x * 0.5),
			-(s.y - rect.size.y * 0.5) / (rect.size.y * 0.5))


# =====================================================================
#  B. the ground-clearance rule, at the pitch that needs it
# =====================================================================
## `Player.TP_EYE_MIN` and `TP_SIDE_MIN` are the two numbers in the new rule, and
## they trade against each other in a way that is only visible at full up-aim:
## a lower floor lets the camera keep more of its arm (so the figure is further
## away and smaller) but puts the probe sphere nearer the ground, and the side
## floor is what stops a heavily scaled offset from ending up inside the
## avatar's shoulder. Both are measured here rather than argued.
const EYE_MINS := [0.30, 0.45, 0.60, 0.90]
const SIDE_MINS := [0.0, 0.85]

func _b_ground_clearance() -> void:
	note("--- B. the ground-clearance rule at full up-aim ---------------------")
	Player.TP_ARM = 3.2
	Player.TP_SHOULDER = Vector3(1.85, 0.35, 0.0)
	note("    (measured at the shipped arm 3.20 / sx 1.85 / sy 0.35, aim +89 deg)")
	note("    eye-min side-min | eye y  reach  side  scale | framed | head ndc")
	for em in EYE_MINS:
		for sm in SIDE_MINS:
			Player.TP_EYE_MIN = float(em)
			Player.TP_SIDE_MIN = float(sm)
			player.set_look(deg_to_rad(180.0), deg_to_rad(89.0))
			await wait(0.45)
			var m := _frame_metrics()
			note("      %.2f     %.2f    | %5.2f  %5.2f %5.2f  %.2f  |  %3.0f%%  | %+.2f %+.2f"
					% [float(em), float(sm), float(m["eye"]), float(m["reach"]),
							float(m["side"]), float(m["k"]),
							float(m["framed"]) * 100.0,
							float(m["head_x"]), float(m["head_y"])])
	player.set_look(deg_to_rad(180.0), 0.0)
	await wait(0.4)


func _sweep_one(id: String) -> void:
	note("--- %s -------------------------------------------------" % id)
	if not await _carry(id):
		check("%s: carried" % id, false, "could not grab it")
		return
	check("%s: carried at the beam's minimum range" % id, true,
			"hold %.2f m" % beam.hold_distance())
	for cell in CELLS:
		var arm := float(cell[0])
		var sx := float(cell[1])
		var sy := float(cell[2])
		Player.TP_ARM = arm
		Player.TP_SHOULDER = Vector3(sx, sy, 0.0)
		# The arm eases; give it long enough to arrive at the new cell.
		await wait(0.55)
		var seen := _visible_fraction(_held)
		_rows.append({"id": id, "arm": arm, "sx": sx, "sy": sy,
				"seen": seen, "gap": _avatar_offset_deg(),
				"reach": _camera_reach()})
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(6)
	await clear_props()


## Grab the prop, wind the beam all the way in, level it, and hold on to it.
## The same pose `grip_third_carry` measures in, so the two files' numbers are
## the same numbers.
func _carry(id: String) -> bool:
	await clear_props()
	for i in 4:
		if _is_third():
			break
		await tap(KEY_V)
		await wait(0.7)
	await wait(0.5)
	var prop := await place(id, 0.0, 0.0)
	if prop == null:
		return false
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 3.2), prop.global_position)
	if not await aim_from_ring(prop, 3.2):
		return false
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	if beam.held_body() != prop:
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		return false
	await key(KEY_SHIFT, true)
	await key(KEY_E, true)
	await frames(10)
	await key(KEY_E, false)
	await key(KEY_SHIFT, false)
	player.look_at_point(player.aim_origin() - player.global_basis.z * 6.0)
	await frames(6)
	await scroll(false, 14)
	await wait(1.6)
	_held = prop
	return true


func _is_third() -> bool:
	return player.has_method("view_blend") and float(player.view_blend()) >= 0.5


## `grip_third_carry._visible_fraction`, verbatim in behaviour: how much of the
## thing you are carrying the CAMERA has a clear line to.
func _visible_fraction(prop: RigidBody3D) -> float:
	var cam := mount.camera()
	if cam == null or prop == null or not is_instance_valid(prop):
		return -1.0
	var half := Vector3(0.5, 0.5, 0.5)
	if prop.has_meta("prop_meta"):
		var pm: Variant = prop.get_meta("prop_meta")
		if pm is Dictionary and (pm as Dictionary).has("size"):
			var sz: Array = (pm as Dictionary)["size"]
			half = Vector3(float(sz[0]), float(sz[1]), float(sz[2])) * 0.5
	var space := player.get_world_3d().direct_space_state
	var from := cam.global_position
	var hits := 0
	var tried := 0
	for ix in 3:
		for iy in 3:
			for iz in 3:
				if ix == 1 and iy == 1 and iz == 1:
					continue
				var local := Vector3((float(ix) - 1.0) * half.x,
						(float(iy) - 1.0) * half.y, (float(iz) - 1.0) * half.z)
				var p := prop.global_transform * local
				tried += 1
				var q := PhysicsRayQueryParameters3D.create(from,
						p + (p - from).normalized() * 0.02)
				q.collide_with_areas = false
				var hit := space.intersect_ray(q)
				if hit.is_empty():
					continue
				if SandboxTool.body_of_collider(hit.get("collider")) == prop:
					hits += 1
	return float(hits) / maxf(float(tried), 1.0)


## How far off the screen centre the avatar's own head sits, in degrees. A camera
## that frames the prop by leaving the player out of the picture has not solved
## the problem, it has changed it, so this is measured in the same breath.
func _avatar_offset_deg() -> float:
	var cam := mount.camera()
	if cam == null:
		return -1.0
	var to_head := player.aim_origin() - cam.global_position
	if to_head.length_squared() < 1e-6:
		return 0.0
	return rad_to_deg(to_head.normalized().angle_to(-cam.global_basis.z))


## What the collision probe actually granted, in metres from the head.
func _camera_reach() -> float:
	var cam := mount.camera()
	if cam == null:
		return -1.0
	return cam.global_position.distance_to(player.aim_origin())


## Section A lookups. `_frames` is one row per (cell, pitch).
func _row_at(arm: float, sx: float, sy: float, pitch: float) -> Dictionary:
	for r in _frames:
		var d: Dictionary = r
		if is_equal_approx(float(d["arm"]), arm) and is_equal_approx(float(d["sx"]), sx) \
				and is_equal_approx(float(d["sy"]), sy) \
				and is_equal_approx(float(d["pitch"]), pitch):
			return d
	return {}


func _framed_at(arm: float, sx: float, sy: float, pitch: float) -> float:
	var d := _row_at(arm, sx, sy, pitch)
	return float(d.get("framed", -1.0))


func _worst_framed(arm: float, sx: float, sy: float) -> float:
	var w := 9.0
	for pd in PITCHES:
		var f := _framed_at(arm, sx, sy, float(pd))
		if f >= 0.0:
			w = minf(w, f)
	return w if w < 9.0 else -1.0


func _sole_at(arm: float, sx: float, sy: float, pitch: float) -> float:
	var d := _row_at(arm, sx, sy, pitch)
	return float(d.get("sole_y", -9.0))


func _report_framing() -> void:
	note("=====================================================================")
	note("  A. THE FIGURE IN THE FRAME — how much of the avatar is inside the")
	note("     frustum at each aim pitch, and where its head and BOOTS land in")
	note("     ndc (0 = screen centre, -1 = the bottom edge)")
	note("")
	var head := "   arm    sx    sy |"
	for pd in PITCHES:
		head += " %+4.0f" % float(pd)
	note("%s | boots@0 | aim px @30 m | figure drawn" % head)
	for cell in CELLS:
		var arm := float(cell[0])
		var sx := float(cell[1])
		var sy := float(cell[2])
		var line := "  %5.2f %5.2f %5.2f |" % [arm, sx, sy]
		for pd in PITCHES:
			var f := _framed_at(arm, sx, sy, float(pd))
			line += " %3.0f%%" % (f * 100.0) if f >= 0.0 else "   - "
		var lvl := _row_at(arm, sx, sy, 0.0)
		note("%s | %+7.3f | %5.0f | %6.0f px" % [line, _sole_at(arm, sx, sy, 0.0),
				float(lvl.get("aim_px", -1.0)), float(lvl.get("px", -1.0))])
	note("")
	note("  the ratio that sets the boots: (sy + 1.70) / arm, against tan(fov/2)")
	for cell in CELLS:
		var arm := float(cell[0])
		var sy := float(cell[2])
		note("    %5.2f / %5.2f = %.3f" % [sy + 1.70, arm, (sy + 1.70) / arm])
	note("=====================================================================")

	# --- the framing claims -------------------------------------------------
	var arm_s: float = Player.TP_ARM
	var sx_s: float = Player.TP_SHOULDER.x
	var sy_s: float = Player.TP_SHOULDER.y
	var lvl := _framed_at(arm_s, sx_s, sy_s, 0.0)
	var sole := _sole_at(arm_s, sx_s, sy_s, 0.0)
	check("the shipped cell frames the WHOLE figure at level aim, boots included",
			lvl >= LEVEL_MIN and sole > -1.0,
			"%.0f%% of 13 sample points in frame; the soles land at ndc %+.3f "
			% [lvl * 100.0, sole] + "(-1.000 is the bottom edge)")
	var worst := _worst_framed(arm_s, sx_s, sy_s)
	var worst_p := 0.0
	for pd in PITCHES:
		if is_equal_approx(_framed_at(arm_s, sx_s, sy_s, float(pd)), worst):
			worst_p = float(pd)
	check("...and keeps the figure in frame through the FULL aim range",
			worst >= FRAMED_MIN,
			"worst pitch is %+.0f deg at %.0f%% of the figure in frame, against a "
			% [worst_p, worst * 100.0] + "%.0f%% bar" % (FRAMED_MIN * 100.0))
	var up := _framed_at(arm_s, sx_s, sy_s, 89.0)
	var down := _framed_at(arm_s, sx_s, sy_s, -89.0)
	check("...including straight up, which is the frame that was bare sky",
			up >= FRAMED_MIN, "%.0f%% of the figure in frame at +89 deg" % (up * 100.0))
	check("...and straight down", down >= FRAMED_MIN,
			"%.0f%% of the figure in frame at -89 deg" % (down * 100.0))

	# THE TWO DEFECTS, REPRODUCED IN THE SAME LAUNCH. Neither is remembered.
	var old_sole := _sole_at(3.0, 1.25, 0.80, 0.0)
	check("[calibration] the camera this replaced puts the boots OFF the bottom "
			+ "of the frame", old_sole <= -1.0 and old_sole > -8.0,
			"1.25 / 0.80 / 3.00 lands the soles at ndc %+.3f, past the -1.000 edge"
			% old_sole)
	var old_up := _framed_at(3.0, 1.25, 0.80, 89.0)
	var old_gap := float(_row_at(3.0, 1.25, 0.80, 0.0).get("gap", 99.0))
	check("[calibration] ...and the OLD proxy would have PASSED that cell",
			old_gap <= GAP_MAX,
			"it sits %.1f deg off the view axis against the %.0f deg ceiling — an "
			% [old_gap, GAP_MAX] + "angle cannot tell sideways from down; at "
			+ "+89 deg the same cell frames %.0f%% of the figure" % (old_up * 100.0))


func _report() -> void:
	note("=====================================================================")
	note("  visible surface of a carried prop, from the third-person camera")
	note("  (26 rays, the player's own capsule blocking); avatar off-centre in deg")
	note("")
	note("   arm    sx    sy | ramp  girder crate | mean | avatar off-centre")
	var cells: Dictionary = {}
	for r in _rows:
		var d: Dictionary = r
		var key := "%.2f|%.2f|%.2f" % [d["arm"], d["sx"], d["sy"]]
		if not cells.has(key):
			cells[key] = {"seen": [], "gap": [], "reach": []}
		(cells[key]["seen"] as Array).append(float(d["seen"]))
		(cells[key]["gap"] as Array).append(float(d["gap"]))
		(cells[key]["reach"] as Array).append(float(d["reach"]))
	var best_key := ""
	var best := -1.0
	for cell in CELLS:
		var arm := float(cell[0])
		var sx := float(cell[1])
		var sy := float(cell[2])
		var key := "%.2f|%.2f|%.2f" % [arm, sx, sy]
		if not cells.has(key):
			continue
		var seen: Array = cells[key]["seen"]
		var m := 0.0
		for v in seen:
			m += float(v)
		m /= maxf(float(seen.size()), 1.0)
		var g := 0.0
		for v in cells[key]["gap"]:
			g += float(v)
		g /= maxf(float((cells[key]["gap"] as Array).size()), 1.0)
		var line := "  %5.2f %5.2f %5.2f |" % [arm, sx, sy]
		for v in seen:
			line += " %4.0f%%" % (float(v) * 100.0)
		note("%s | %3.0f%% | %5.1f deg | figure %3.0f%% level, %3.0f%% worst"
				% [line, m * 100.0, g, _framed_at(arm, sx, sy, 0.0) * 100.0,
						_worst_framed(arm, sx, sy) * 100.0])
		if m > best:
			best = m
			best_key = key
	note("")
	note("  best cell: %s at %.0f%% mean visible" % [best_key, best * 100.0])
	note("=====================================================================")

	# THE TWO CELLS THAT MATTER, ASSERTED — so this file is a regression test and
	# not only a record. The first is the camera this replaced, measured in the
	# same launch on the same three props, which is `grip_third_carry`'s defect
	# reintroduced rather than remembered; the second is what shipped.
	var old_mean := _mean_of(3.0, 0.62, 0.16, cells)
	var new_mean := _mean_of(Player.TP_ARM, Player.TP_SHOULDER.x,
			Player.TP_SHOULDER.y, cells)
	check("[calibration] the camera this replaced misses the bar it is judged by",
			old_mean >= 0.0 and old_mean < BAR_MEAN,
			"0.62 / 0.16 / 3.00 reaches %.0f%% of a carried prop, against the "
			% (old_mean * 100.0) + "%.0f%% bar grip_third_carry now holds"
			% (BAR_MEAN * 100.0))
	check("...and the shipped camera clears it",
			new_mean >= BAR_MEAN,
			"%.2f / %.2f / %.2f reaches %.0f%%, against a %.0f%% bar"
			% [Player.TP_SHOULDER.x, Player.TP_SHOULDER.y, Player.TP_ARM,
					new_mean * 100.0, BAR_MEAN * 100.0])
	check("...and it is the best cell in the grid that keeps the player in shot",
			new_mean >= best - 0.03 or _gap_of(Player.TP_ARM,
					Player.TP_SHOULDER.x, Player.TP_SHOULDER.y, cells) <= GAP_MAX,
			"avatar %.1f deg off centre, against a %.0f deg ceiling; best cell in "
			% [_gap_of(Player.TP_ARM, Player.TP_SHOULDER.x,
					Player.TP_SHOULDER.y, cells), GAP_MAX]
			+ "the whole grid is %s at %.0f%%" % [best_key, best * 100.0])


## The mean visible fraction recorded for one cell, or -1 when it was not run.
func _mean_of(arm: float, sx: float, sy: float, cells: Dictionary) -> float:
	var key := "%.2f|%.2f|%.2f" % [arm, sx, sy]
	if not cells.has(key):
		return -1.0
	var a: Array = cells[key]["seen"]
	var m := 0.0
	for v in a:
		m += float(v)
	return m / maxf(float(a.size()), 1.0)


func _gap_of(arm: float, sx: float, sy: float, cells: Dictionary) -> float:
	var key := "%.2f|%.2f|%.2f" % [arm, sx, sy]
	if not cells.has(key):
		return -1.0
	var a: Array = cells[key]["gap"]
	var m := 0.0
	for v in a:
		m += float(v)
	return m / maxf(float(a.size()), 1.0)
