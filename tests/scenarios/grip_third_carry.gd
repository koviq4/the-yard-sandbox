extends ToolScenario
## THIRD PERSON PUTS THE PROP INSIDE THE PLAYER — measured, and it does not.
##
## The second free-play wave's frame is
## `progress/shots/freeplay_yard_09_g02_heavy_third_person.png`: a 760 kg
## concrete ramp held at the beam's minimum range sits at the blockout's chest,
## half inside it, with the third-person beam's own hoops drawn over the top.
## The weight channel is legible; the OBJECT is not.
##
## THE KEEP-OUT ALREADY EXISTS AND IS DELIBERATELY TOO SMALL FOR THIS.
## `GripBeam._keepout_radius()` projects a held prop out of a cylinder around the
## player using the prop's NARROW cross-section, and its comment says why: "a 4 m
## girder held broadside overlaps you by its 0.1 m half-thickness, and pushing
## its centre 2 m away because it happens to be long would shove every girder
## across the plaza". That is right in FIRST person, where you cannot see
## yourself and an overlap costs nothing.
##
## In third person you are looking at your own avatar, so an overlap is the whole
## picture. This measures the worst penetration of the player's capsule by the
## prop's own box, in both views, at the beam's minimum range, on the three props
## that show it: the ramp from the reported frame, a long girder, and a crate.
##
## AND THE ANSWER IS THAT THE PROP IS NOT INSIDE YOU. Measured here, at the
## beam's minimum range with the prop levelled and the camera level: the 760 kg
## ramp clears the player's capsule by **0.300 m**, the girder by 0.301 m and the
## crate by 1.100 m, and the numbers are IDENTICAL in both views — which they
## must be, because the beam aims from the head in both (see `_aim_origin()`).
##
## What is actually wrong is one step further on and this file measures that too:
## **the avatar is between the camera and the prop.** The third-person camera sat
## 3 m directly behind the head with a 0.62 m shoulder offset, the carry point is
## 1.45 m directly in front of it, and at eye level the blockout's own head is
## drawn in the middle of the thing you are carrying — along with the whole beam, which never emerges from
## behind the torso. See `progress/shots/grip_third_carry_02_ramp_concrete_third.png`.
## That is a CAMERA composition problem, not a beam one, and the fix every
## third-person game uses is a shoulder offset. Fixing it in the beam instead —
## holding the prop out to one side — would undo the thing the alignment wave
## just landed, which is that a prop goes where the crosshair is.
##
## So: the geometric checks below are guards (nobody may "fix" the framing by
## pushing the prop into the player), and the occlusion figure is reported as a
## measurement for whoever owns `player.gd`'s camera arm.

const CLEAR := 0.02             ## metres of daylight we insist on in third person

## WHAT THE OLD CAMERA MEASURED, per prop, at `TP_SHOULDER` (0.62, 0.16, 0) and
## `TP_ARM` 3.0 — the numbers this file reported as a handoff and which
## `tests/scenarios/tp_camera_tune.gd` reproduces as the first cell of its grid
## on every run. Kept here so the improvement is asserted against a measurement
## rather than against a remembered sentence.
const BEFORE := {
	"prop_ramp_concrete": 0.42,
	"prop_girder_metal_short": 0.38,
	"prop_crate_wood": 0.42,
}
## The bars. Set under every prop's measured value at the shipped camera and
## above every prop's value at the old one, so they catch a camera going back
## rather than tracking whatever the current one happens to produce. The
## PER-PROP one is set by the 760 kg ramp, which is the weakest subject by a
## long way (50%, against the girder's 88%): it is 1.8 m wide and held 0.30 m off
## the capsule, so there is simply a lot of it behind the player at any camera
## angle the sweep found. The MEAN bar is the headline.
const SEEN_BAR := 0.45
const SEEN_MEAN_BAR := 0.60

var _rows: Array = []


func run() -> void:
	await boot()
	for id in ["prop_ramp_concrete", "prop_girder_metal_short", "prop_crate_wood"]:
		await _both_views(id)
	_report()
	note("grip_third_carry complete")


func _both_views(id: String) -> void:
	note("--- %s ------------------------------------------------" % id)
	var fp := await _carry_close(id, false)
	var tp := await _carry_close(id, true)
	_rows.append({"id": id, "fp": fp, "tp": tp})
	note("    first person: the prop's box comes within %.3f m of the player's"
			% float(fp.get("gap", 9.9)))
	note("    capsule (negative = inside it); third person: %.3f m"
			% float(tp.get("gap", 9.9)))
	check("%s: in THIRD person the carried prop clears the player" % id,
			float(tp.get("gap", -9.9)) >= CLEAR,
			"%.4f m of daylight (first person: %.4f m)"
			% [float(tp.get("gap", -9.9)), float(fp.get("gap", -9.9))])
	# THE SAME NUMBER IN BOTH VIEWS, which is the carry-distance parity claim
	# `critic_grip_views` makes, re-measured on the geometry rather than on the
	# hold distance: the beam aims from the HEAD in both views, so it cannot
	# hold a prop somewhere different because of where the camera is.
	check("%s: ...and it is the same distance out in both views" % id,
			absf(float(tp.get("gap", 0.0)) - float(fp.get("gap", 9.9))) < 0.02,
			"%.4f m vs %.4f m"
			% [float(fp.get("gap", 9.9)), float(tp.get("gap", 9.9))])
	# AND WHAT WAS ACTUALLY WRONG, as a number — now a BAR rather than a note.
	note("    of 26 points on its surface the camera can see %.0f%% in first"
			% (float(fp.get("seen", 0.0)) * 100.0))
	note("    person and %.0f%% in third (it was %.0f%% before the camera moved)"
			% [float(tp.get("seen", 0.0)) * 100.0, float(BEFORE.get(id, 0.0)) * 100.0])
	check("%s: you can see most of what you are carrying in third person" % id,
			float(tp.get("seen", -1.0)) >= SEEN_BAR,
			"%.0f%% of its surface points are reachable from the camera, against a "
			% (float(tp.get("seen", 0.0)) * 100.0)
			+ "%.0f%% bar and the %.0f%% this measured at the old 0.62/0.16/3.00 camera"
			% [SEEN_BAR * 100.0, float(BEFORE.get(id, 0.0)) * 100.0])
	check("%s: ...and that is better than the camera it replaced" % id,
			float(tp.get("seen", -1.0)) > float(BEFORE.get(id, 1.0)),
			"%.0f%% against %.0f%%" % [float(tp.get("seen", 0.0)) * 100.0,
					float(BEFORE.get(id, 0.0)) * 100.0])


## Grab the prop, wind the beam all the way in with the wheel, and measure.
func _carry_close(id: String, third: bool) -> Dictionary:
	await clear_props()
	await _view(third)
	var prop := await place(id, 0.0, 0.0)
	if prop == null:
		return {}
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 3.2), prop.global_position)
	if not await aim_from_ring(prop, 3.2):
		return {}
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	if beam.held_body() != prop:
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		return {}
	# Level it and look level, so this is the ordinary "carrying something in
	# front of me" pose the reported frame was taken in.
	await key(KEY_SHIFT, true)
	await key(KEY_E, true)
	await frames(10)
	await key(KEY_E, false)
	await key(KEY_SHIFT, false)
	player.look_at_point(player.aim_origin() - player.global_basis.z * 6.0)
	await frames(6)
	# All the way in.
	await scroll(false, 14)
	await wait(1.6)
	var gap := _capsule_gap(prop)
	var dist := beam.hold_distance()
	var seen := _visible_fraction(prop)
	await shot("%s_%s" % [id.trim_prefix("prop_"), "third" if third else "first"])
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(6)
	return {"gap": gap, "dist": dist, "seen": seen}


## HOW MUCH OF THE THING YOU ARE CARRYING YOU CAN ACTUALLY SEE, as a fraction of
## sample points on its own surface that the camera has a clear line to. Cast
## from the CAMERA (not from the head — this is a question about the picture),
## with nothing excluded, so the player's own capsule blocks a ray exactly the
## way the blockout blocks a pixel.
func _visible_fraction(prop: RigidBody3D) -> float:
	var cam := mount.camera()
	if cam == null:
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
					continue        # the centre is inside; nothing to see
				var local := Vector3(
						(float(ix) - 1.0) * half.x,
						(float(iy) - 1.0) * half.y,
						(float(iz) - 1.0) * half.z)
				var p := prop.global_transform * local
				tried += 1
				var q := PhysicsRayQueryParameters3D.create(from, p
						+ (p - from).normalized() * 0.02)
				q.collide_with_areas = false
				var hit := space.intersect_ray(q)
				if hit.is_empty():
					continue
				if SandboxTool.body_of_collider(hit.get("collider")) == prop:
					hits += 1
	return float(hits) / maxf(float(tried), 1.0)


## The smallest distance between the prop's own oriented box and the player's
## capsule axis, minus the capsule radius. Negative means the prop is INSIDE the
## player. Solved on the box rather than on a bounding sphere, or a 1.6 m ramp
## would read as a 0.94 m sphere and the answer would be about the wrong shape.
func _capsule_gap(prop: RigidBody3D) -> float:
	var half := Vector3(0.5, 0.5, 0.5)
	if prop.has_meta("prop_meta"):
		var pm: Variant = prop.get_meta("prop_meta")
		if pm is Dictionary and (pm as Dictionary).has("size"):
			var s: Array = (pm as Dictionary)["size"]
			half = Vector3(float(s[0]), float(s[1]), float(s[2])) * 0.5
	var b := prop.global_basis.orthonormalized()
	var feet := player.global_position.y
	var top := feet + Player.CAPSULE_HEIGHT
	var best := 1e9
	# Sample the capsule's axis and project each sample into the box's frame.
	for i in 41:
		var y: float = lerpf(feet + Player.CAPSULE_RADIUS,
				top - Player.CAPSULE_RADIUS, float(i) / 40.0)
		var p := Vector3(player.global_position.x, y, player.global_position.z)
		var local := b.inverse() * (p - prop.global_position)
		var d := Vector3(
				maxf(absf(local.x) - half.x, 0.0),
				maxf(absf(local.y) - half.y, 0.0),
				maxf(absf(local.z) - half.z, 0.0))
		var outside := d.length()
		var inside := minf(minf(half.x - absf(local.x), half.y - absf(local.y)),
				half.z - absf(local.z))
		var signed := outside if outside > 0.0 else -maxf(inside, 0.0)
		best = minf(best, signed)
	return best - Player.CAPSULE_RADIUS


func _view(third: bool) -> void:
	for i in 4:
		if _is_third() == third:
			break
		await tap(KEY_V)
		await wait(0.7)
	await wait(0.5)


func _is_third() -> bool:
	return player.has_method("view_blend") and float(player.view_blend()) >= 0.5


func _report() -> void:
	note("=====================================================================")
	note("  daylight between a carried prop and the player, at the beam's")
	note("  minimum range (negative = the prop is inside you):")
	for r in _rows:
		var d: Dictionary = r
		note("    %-28s first %.3f m   third %.3f m"
				% [String(d["id"]), float((d["fp"] as Dictionary).get("gap", 9.9)),
						float((d["tp"] as Dictionary).get("gap", 9.9))])
	note("  ...and how much of it the CAMERA can see, which WAS the real fault:")
	var mean := 0.0
	var was := 0.0
	for r in _rows:
		var d: Dictionary = r
		var tp: float = float((d["tp"] as Dictionary).get("seen", 0.0))
		mean += tp
		was += float(BEFORE.get(String(d["id"]), 0.0))
		note("    %-28s first %3.0f%%     third %3.0f%%   (was %3.0f%%)"
				% [String(d["id"]),
						float((d["fp"] as Dictionary).get("seen", 0.0)) * 100.0,
						tp * 100.0, float(BEFORE.get(String(d["id"]), 0.0)) * 100.0])
	mean /= maxf(float(_rows.size()), 1.0)
	was /= maxf(float(_rows.size()), 1.0)
	note("    MEAN                                       %3.0f%%   (was %3.0f%%)"
			% [mean * 100.0, was * 100.0])
	check("across the three props the camera reaches most of what you carry",
			mean >= SEEN_MEAN_BAR,
			"%.0f%% mean visible surface against a %.0f%% bar; the camera this "
			% [mean * 100.0, SEEN_MEAN_BAR * 100.0]
			+ "replaced measured %.0f%% on the same three props" % (was * 100.0))
	note("=====================================================================")
