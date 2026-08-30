extends Scenario
class_name RagdollScenario

## Shared plumbing for the four ragdoll scenarios (drop / grab / freeze / abuse).
##
## Two things live here because getting either of them wrong makes a scenario
## lie rather than fail:
##
##  * WAITING. `Scenario.settle()` only inspects RigidBody3D. A ragdoll is
##    eleven PhysicalBone3D, so settle() sees nothing moving and returns true on
##    its tenth frame however violently the rig is tumbling. `rest()` below
##    forwards to `Ragdoll.settled()`, which watches the limbs' real positions.
##  * LOOKING. A heap is judged by eye, so every scenario has to be able to put
##    the camera somewhere the heap is actually in frame. `frame_rag()` walks a
##    ring of bearings and picks the one with the most of the rig in front of
##    the camera, then aims at the pile's centre rather than at the pelvis,
##    which after a fall can be underneath everything else.

const PLAZA := 0.2                      ## Yard.PLAZA_Y, restated so a scenario
                                        ## that never touches the Yard still works

var world: Node3D
var player: Player
var beam: GripBeam
var rags: Array[Ragdoll] = []


func boot() -> void:
	world = _tree.current_scene
	player = world.get_node("Player")
	beam = player.get_node_or_null("Head/Camera3D/ToolMount/GripBeam")
	await frames(6)
	note("physics engine: %s" % ProjectSettings.get_setting(
			"physics/3d/physics_engine", "(project default)"))


func make_rag(feet: Vector3, outfit: String = "", yaw_deg: float = 0.0) -> Ragdoll:
	var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), feet)
	var rag := Ragdoll.spawn(xf, outfit)
	if rag != null:
		rags.append(rag)
	return rag


func drop_all() -> void:
	for r in rags:
		if is_instance_valid(r):
			r.queue_free()
	rags.clear()
	await frames(2)


# ------------------------------------------------------------------ waiting --
## A RAGDOLL HANGING FROM ONE FROZEN LIMB IS A PENDULUM, and a pendulum with
## this much damping decays but does not stop: measured, it is still doing
## 0.05-0.09 m/s after twelve seconds and would be doing something after sixty.
## `rest()` wants every limb still to a millimetre and is the right question for
## a heap on the floor; for a hanging rig the honest question is whether the
## swing has died down to nothing you could see, which is what this asks.
## MEASURED AS AMPLITUDE, NOT AS SPEED, and the first version got that wrong.
## "Every limb under 0.12 m/s for thirty consecutive frames" reports failure at
## 0.0186 m/s, because one foot brushing the ground for a single frame resets
## the counter and the run never accumulates thirty. What "the swing has died
## down" actually means is that the body is not GOING anywhere: this watches the
## peak-to-peak travel of the pelvis over a one-second window and asks for it to
## be under `amp`. A single-frame twitch cannot move that number.
func calm(rag: Ragdoll, timeout: float = 14.0, amp: float = 0.03) -> bool:
	const WINDOW := 60
	var ring: Array[Vector3] = []
	var t := 0.0
	while t < timeout:
		await _tree.physics_frame
		t += 1.0 / 60.0
		ring.append(rag.centre())
		if ring.size() > WINDOW:
			ring.remove_at(0)
		if ring.size() < WINDOW:
			continue
		var lo := ring[0]
		var hi := ring[0]
		for p in ring:
			lo = Vector3(minf(lo.x, p.x), minf(lo.y, p.y), minf(lo.z, p.z))
			hi = Vector3(maxf(hi.x, p.x), maxf(hi.y, p.y), maxf(hi.z, p.z))
		if (hi - lo).length() <= amp:
			return true
	var last := rag.centre()
	note("    (still swinging after %.0f s; %.4f m/s, centre at %s)"
			% [timeout, rag.max_speed(), last])
	return false


func rest(rag: Ragdoll, timeout: float = 9.0) -> bool:
	var ok := await rag.settled(_tree, timeout)
	if not ok:
		note("    (did not settle inside %.0f s; the fastest limb is still doing %.4f m/s)"
				% [timeout, rag.max_speed()])
	return ok


# ------------------------------------------------------------------ looking --
## Put the player where the heap is genuinely on screen. Tries a ring of
## bearings and keeps the one that puts the most limbs inside the frustum;
## aiming is at the CENTRE OF THE PILE, not at the pelvis, because a pelvis at
## the bottom of a heap points the camera at the ground.
func frame_rag(rag: Ragdoll, dist: float = 2.8, back: float = 0.0) -> void:
	var box := rag.bounds()
	var focus := box.get_center()
	var best := -1
	var best_pos := Vector3.ZERO
	for i in 12:
		var a := TAU * float(i) / 12.0
		var p := focus + Vector3(cos(a) * dist, 0.0, sin(a) * dist)
		p.y = maxf(focus.y, PLAZA) + back
		player.velocity = Vector3.ZERO
		player.global_position = Vector3(p.x, PLAZA + 0.05 + back, p.z)
		await frames(2)
		player.look_at_point(focus)
		await frames(2)
		var seen := 0
		for b in rag.limbs():
			if not player.camera.is_position_behind(b.global_position):
				seen += 1
		if seen > best:
			best = seen
			best_pos = player.global_position
	player.velocity = Vector3.ZERO
	player.global_position = best_pos
	await frames(2)
	player.look_at_point(rag.bounds().get_center())
	await frames(3)


# --------------------------------------------------------------- assertions --
## The five things that make a heap a heap. Reported as one line of numbers and
## then checked, so a run that fails says WHY without anyone re-reading a frame.
func report(rag: Ragdoll, tag: String) -> Dictionary:
	var box := rag.bounds()
	var top := -1e9
	var low := 1e9
	for b in rag.limbs():
		top = maxf(top, b.global_position.y)
		low = minf(low, b.global_position.y)
	var stretch := rag.worst_joint_gap()
	var d := {
		"top": top - PLAZA,
		"low": low - PLAZA,
		"spread": Vector2(box.size.x, box.size.z).length(),
		"pelvis_y": rag.limb("pelvis").global_position.y - PLAZA,
		"stretch": float(stretch["gap"]),
		"stretch_bone": String(stretch["bone"]),
		"knee_r": rag.bend("lower_leg_r"), "knee_l": rag.bend("lower_leg_l"),
		"elbow_r": rag.bend("lower_arm_r"), "elbow_l": rag.bend("lower_arm_l"),
	}
	note("    [%s] highest limb %.2f m, pelvis %.2f m, footprint %.2f m, worst joint pull-apart %.4f m (%s)"
			% [tag, d.top, d.pelvis_y, d.spread, d.stretch, d.stretch_bone])
	note("    [%s] knees %+.1f / %+.1f deg, elbows %+.1f / %+.1f deg (knees live in [%s], elbows in [%s])"
			% [tag, d.knee_r, d.knee_l, d.elbow_r, d.elbow_l,
			_range_text(rag.bend_limits("lower_leg_r")),
			_range_text(rag.bend_limits("lower_arm_r"))])
	return d


func _range_text(v: Vector2) -> String:
	return "%.0f..%.0f" % [v.x, v.y]


## KNEES AND ELBOWS NEVER INVERT. Measured as the SIGNED flexion about the
## joint's own axis, not the unsigned angle between two segments — a knee bent
## 30 degrees the right way and 30 the wrong way give the same unsigned answer,
## which is exactly the failure this is supposed to catch.
##
## The allowance is `Ragdoll.LIMIT_SLACK_DEG`: a constraint solver holds a stop
## approximately, so a limb that has just taken a blast overshoots it for a
## frame or two. Anything past that is a joint that is not doing its job.
func check_hinges(rag: Ragdoll, tag: String) -> bool:
	var ok := true
	var slack := Ragdoll.LIMIT_SLACK_DEG
	for side in ["r", "l"]:
		var knee := rag.bend("lower_leg_" + side)
		var klim := rag.bend_limits("lower_leg_" + side)
		ok = check("[%s] the %s knee did not bend backwards" % [tag, side],
				knee <= klim.y + slack and knee >= klim.x - slack,
				"%+.2f deg, limit %s, slack %.0f" % [knee, _range_text(klim), slack]) and ok
		var elbow := rag.bend("lower_arm_" + side)
		var elim := rag.bend_limits("lower_arm_" + side)
		ok = check("[%s] the %s elbow did not bend backwards" % [tag, side],
				elbow >= elim.x - slack and elbow <= elim.y + slack,
				"%+.2f deg, limit %s, slack %.0f" % [elbow, _range_text(elim), slack]) and ok
	return ok


## Nothing is NaN and no joint has pulled apart. Both halves of "it did not
## explode", and the second is the one a screenshot cannot show you.
func check_intact(rag: Ragdoll, tag: String, tol: float = 0.03) -> bool:
	var fin := check("[%s] every limb is a finite number" % tag, rag.all_finite())
	var st := rag.worst_joint_gap()
	var held := check("[%s] every joint still holds its two ends together" % tag,
			float(st["gap"]) <= tol,
			"worst is %s: its two sockets are %.4f m apart (tolerance %.3f m)"
			% [st["bone"], st["gap"], tol])
	return fin and held


# ------------------------------------------------------------------- aiming --
## Walk a ring of viewpoints (two radii, two eye heights) and stop at the first
## one from which the crosshair really is on `want`. Returns false if none work.
##
## SEARCHING RATHER THAN ASSUMING is not laziness: where a ragdoll's forearm
## ends up is decided by the solver, not by the scenario, so a fixed camera pose
## hits it on some runs and misses on others - a flaky test, not a flaky tool.
## It is also the only honest way to ask "does the beam take what the crosshair
## is on": the crosshair has to demonstrably be on it first.
func aim_at_limb(want: Node3D, radii: Array = [2.6, 1.9, 3.4]) -> bool:
	if want == null:
		return false
	for rr in radii:
		var r := float(rr)
		for i in 8:
			var a := TAU * float(i) / 8.0
			var p := want.global_position + Vector3(cos(a) * r, 0.0, sin(a) * r)
			player.velocity = Vector3.ZERO
			player.global_position = Vector3(p.x, PLAZA + 0.05, p.z)
			await frames(2)
			player.look_at_point(want.global_position)
			await frames(3)
			if ray_target() == want:
				# A few more frames so the tool's own hover ray has run at this
				# pose, then re-confirm nothing drifted while it did.
				await frames(4)
				if ray_target() == want:
					note("    found %s from bearing %.0f deg at %.1f m"
							% [want.name, rad_to_deg(a), r])
					return true
	return false


## What the crosshair is really on, computed independently of the tool.
func ray_target() -> PhysicsBody3D:
	var from: Vector3 = player.aim_origin()
	var to: Vector3 = from + player.aim_dir() * GripBeam.MAX_REACH
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [player.get_rid()]
	var hit := world.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return null
	return GripBeam.target_of(hit.get("collider"))


# ------------------------------------------------------------------- pixels --
## THE COLOUR OF ONE LIMB, off a real captured frame.
##
## Hard rule 6 is about what a player SEES, so "the overlay material is
## assigned" is not evidence — it is the code agreeing with itself. This
## unprojects a grid of points spread over the limb's own body and returns the
## MEDIAN of the patches it reads.
##
## The median, and the 44-pixel hole in the middle of the screen, are both there
## for the same reason: while a limb is held, the beam is drawn ON TOP of it,
## converging on the crosshair. A mean over the whole limb would partly be
## measuring the beam rather than the limb's tint, so samples near the crosshair
## are dropped and the rest are taken by median, which a handful of beam pixels
## cannot move. (`ragdoll_freeze.gd` measures the frozen sheen the same way with
## no beam anywhere in the frame, which is the confound-free version of this.)
func limb_colour(b: PhysicalBone3D, patch: int = 2, min_px: float = 15.0) -> Color:
	await _tree.process_frame
	await RenderingServer.frame_post_draw
	var img := _tree.root.get_texture().get_image()
	var size := Vector2(img.get_width(), img.get_height())
	var centre_px := size * 0.5
	var axis := b.global_basis.y
	var half := _limb_half_length(b)
	var side := b.global_basis.x * _limb_radius(b)
	var samples: Array[float] = []
	var cols: Array[Color] = []
	# EVERY SAMPLE IS READ FIRST AND FILTERED SECOND, and that ordering is the
	# whole of this function's history. The crosshair hole started at 44 px, then
	# 15, and BOTH numbers swallowed a limb whole on some pose — a forearm the
	# beam is holding is BY DEFINITION under the crosshair and is only ~45 px
	# long on screen at 2.6 m — and the measurement then came back rgb(0,0,0),
	# which looks like a reading and is not one. A scenario that silently
	# measures nothing is worse than one that measures something contaminated.
	# So the hole is now a PREFERENCE: samples away from the crosshair are used
	# when there are enough of them, and when there are not, the limb is read
	# anyway and the median is left to deal with the beam drawn over it.
	var all_cols: Array[Color] = []
	var far_cols: Array[Color] = []
	for t in [-0.6, -0.42, -0.25, -0.1, 0.1, 0.25, 0.42, 0.6]:
		for s in [-0.8, -0.4, 0.0, 0.4, 0.8]:
			var world_p := b.global_position + axis * (half * float(t)) + side * float(s)
			if player.camera.is_position_behind(world_p):
				continue
			var px: Vector2 = player.camera.unproject_position(world_p)
			var c := _patch(img, px, patch)
			if c.a < 0.0:
				continue
			all_cols.append(c)
			if px.distance_to(centre_px) >= min_px:
				far_cols.append(c)
	# Four is the fewest the median is worth taking over; below that the disc has
	# eaten the limb and the unfiltered set is the honest one.
	var use: Array[Color] = far_cols if far_cols.size() >= 4 else all_cols
	if use.size() < all_cols.size():
		note("    (limb_colour: %s is under the crosshair - %d of %d samples kept)"
				% [b.name, use.size(), all_cols.size()])
	for c in use:
		cols.append(c)
		samples.append(c.b - c.r)
	if cols.is_empty():
		note("    (limb_colour found no sampleable pixels on %s at all)" % b.name)
		return Color(0.0, 0.0, 0.0)
	var order := samples.duplicate()
	order.sort()
	var mid: float = order[order.size() / 2]
	for i in samples.size():
		if is_equal_approx(samples[i], mid):
			return cols[i]
	return cols[0]


func _patch(img: Image, px: Vector2, r: int) -> Color:
	# A sample that lands within `r` of the frame edge shrinks its patch rather
	# than being thrown away: dropping it is how a limb at the edge of the screen
	# used to end up with no samples at all.
	while r > 0 and (int(px.x) - r < 0 or int(px.y) - r < 0
			or int(px.x) + r >= img.get_width() or int(px.y) + r >= img.get_height()):
		r -= 1
	var x0 := int(px.x) - r
	var y0 := int(px.y) - r
	if x0 < 0 or y0 < 0 or x0 + r * 2 >= img.get_width() or y0 + r * 2 >= img.get_height():
		return Color(0.0, 0.0, 0.0, -1.0)
	var acc := Color(0.0, 0.0, 0.0)
	var n := 0
	for y in range(y0, y0 + r * 2 + 1):
		for x in range(x0, x0 + r * 2 + 1):
			var c := img.get_pixel(x, y)
			acc += c
			n += 1
	return Color(acc.r / n, acc.g / n, acc.b / n)


func _limb_half_length(b: PhysicalBone3D) -> float:
	var cs := b.get_node_or_null("col") as CollisionShape3D
	if cs == null:
		return 0.1
	if cs.shape is CapsuleShape3D:
		return (cs.shape as CapsuleShape3D).height * 0.5
	if cs.shape is BoxShape3D:
		return (cs.shape as BoxShape3D).size.y * 0.5
	return 0.1


func _limb_radius(b: PhysicalBone3D) -> float:
	var cs := b.get_node_or_null("col") as CollisionShape3D
	if cs == null:
		return 0.05
	if cs.shape is CapsuleShape3D:
		return (cs.shape as CapsuleShape3D).radius
	if cs.shape is BoxShape3D:
		return (cs.shape as BoxShape3D).size.x * 0.5
	return 0.05
