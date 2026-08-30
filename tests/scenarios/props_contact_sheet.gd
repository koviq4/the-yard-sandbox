extends Scenario
## THE CONTACT SHEET. Every prop in the library, laid out on the plaza like
## stock on a warehouse floor, photographed from four angles — then a heap of
## assorted props dumped in a pile.
##
## This scenario asserts almost nothing. Its output is the FRAMES, and its job
## is to make the one question a builder cannot answer from a passing test
## answerable: does this read as one coherent prop set that came off the same
## shelf (ART_DIRECTION.md §1), or as ninety unrelated objects? Coherence beats
## individual brilliance, and coherence is only visible side by side.
##
## Layout is a greedy shelf pack: props are sorted by family, then laid along
## rows running east-west with a fixed gap, starting a new row when the current
## one runs out of plaza. Each prop's row position comes from its own sidecar
## `size`, so nothing ever overlaps and an 8 m girder gets the room it needs.

const ROW_HALF := 26.0        ## rows run x = -26 .. +26
const GAP := 0.9              ## between neighbours in a row
const ROW_GAP := 1.6          ## between rows
const Z0 := -22.0


func run() -> void:
	var world: Node3D = _tree.current_scene
	var player: Player = world.get_node("Player")
	GripBeam.set_viewmodels_visible(_tree, false)
	await frames(6)

	var ids := _sorted_ids()
	var placed := 0
	var bodies: Array = []
	var x := -ROW_HALF
	var z := Z0
	var row_depth := 0.0
	for id in ids:
		var m := Props.prop_meta(id)
		var sz: Array = m["size"]
		var w := float(sz[0])
		var d := float(sz[2])
		if x + w > ROW_HALF:
			x = -ROW_HALF
			z += row_depth + ROW_GAP
			row_depth = 0.0
		var pos := Vector3(x + w * 0.5, Yard.PLAZA_Y + float(m["half_height"]) + 0.02,
				z + d * 0.5)
		var b := Props.spawn(id, Transform3D(Basis.IDENTITY, pos))
		if b != null:
			bodies.append(b)
			placed += 1
		x += w + GAP
		row_depth = maxf(row_depth, d)
	check("every prop is on the shelf", placed == ids.size(),
			"%d of %d, %.1f m of rows deep" % [placed, ids.size(), z - Z0])
	note("shelf occupies z %.1f .. %.1f" % [Z0, z + row_depth])

	await wait(0.5)
	var settled := await settle(bodies, 35.0)
	# settle() reads linear/angular velocity, and NOTES.md (wave 1, confirmed
	# again by this wave's barrel probe) is emphatic that those readouts are not
	# proof: a body Godot has provably parked keeps reporting whatever the solver
	# held on its last simulated frame, and a body wedged in a pile inherits its
	# island's restlessness. What "at rest" MEANS is that it does not move, so
	# that is what is checked. 10 mm over 5 s = 2 mm/s, well under the ~6 mm/s a
	# genuinely creeping prop showed.
	var parked := await _parked(bodies, 5.0)
	check("nothing on the shelf is still moving after it settles", parked["ok"],
			parked["detail"])
	note("shelf: settle() said %s; worst real movement %.5f m over 5 s (%s)"
			% [settled, float(parked["worst"]), parked["worst_id"]])

	# --- the four frames a critic actually looks at -----------------------
	var mid_z := (Z0 + z + row_depth) * 0.5
	await _cam(Vector3(0.0, Yard.PLAZA_Y + 14.0, mid_z + 30.0),
			Vector3(0.0, Yard.PLAZA_Y, mid_z), "shelf_overview")
	await _cam(Vector3(-24.0, Yard.PLAZA_Y + 2.4, mid_z + 13.0),
			Vector3(2.0, Yard.PLAZA_Y + 0.5, mid_z - 1.0), "shelf_from_the_west")
	await _cam(Vector3(23.0, Yard.PLAZA_Y + 2.4, mid_z - 13.0),
			Vector3(-3.0, Yard.PLAZA_Y + 0.5, mid_z + 1.0), "shelf_from_the_east")
	# Stand well back rather than in the front row: at 5 m the nearest crate is
	# half the frame and you learn nothing about the set.
	await _cam(Vector3(0.0, Yard.PLAZA_Y + 1.65, Z0 + 24.0),
			Vector3(0.0, Yard.PLAZA_Y + 1.0, mid_z), "shelf_at_eye_level")

	# --- and a pile, which is how props are actually seen -----------------
	for b in bodies:
		if is_instance_valid(b):
			b.queue_free()
	await frames(4)

	var pile_ids := [
		"prop_crate_wood", "prop_crate_wood_small", "prop_crate_wood_large",
		"prop_crate_metal", "prop_pallet_wood", "prop_tote_plastic",
		"prop_barrel_plastic", "prop_barrel_metal", "prop_barrel_explosive",
		"prop_barrel_plastic_squat", "prop_plank_wood", "prop_plank_wood_long",
		"prop_sheet_wood", "prop_girder_metal", "prop_beam_box_metal",
		"prop_pipe_metal", "prop_pipe_elbow_metal", "prop_pipe_concrete",
		"prop_chair_wood", "prop_table_wood", "prop_locker_metal",
		"prop_cone_traffic", "prop_bollard_metal", "prop_kerb_concrete",
		"prop_sphere_metal", "prop_sphere_wood", "prop_ramp_concrete",
		"prop_wheel_hub_metal", "prop_chassis_plate_metal", "prop_seat_block_plastic",
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 20260823
	var pile: Array = []
	for i in pile_ids.size():
		var id: String = pile_ids[i]
		if not Props.has_prop(id):
			continue
		var a := rng.randf() * TAU
		var rad := rng.randf_range(0.0, 3.4)
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.7, 0.7),
				rng.randf_range(0.0, TAU), rng.randf_range(-0.7, 0.7)))
		var p := Vector3(cos(a) * rad, Yard.PLAZA_Y + 2.6 + i * 0.55, sin(a) * rad)
		var body := Props.spawn(id, Transform3D(b, p))
		if body != null:
			pile.append(body)
		await frames(5)
	check("the pile spawned", pile.size() >= 25, "%d bodies" % pile.size())
	# 45 s, not 30: thirty props dropped into a heap end up leaning on each other,
	# and an interlocked pile takes far longer to quieten than a grid of props
	# each standing on flat plaza. Same displacement check as the shelf, and for
	# the same reason - a plank wedged under a crate reports |w| = 3 rad/s while
	# provably moving nothing.
	await wait(1.0)
	var pile_rest := await settle(pile, 45.0)
	# A HEAP IS NOT A SHELF, and it gets a different number for a stated reason.
	# On the shelf every prop stands alone on flat plaza, so "at rest" means
	# 0.000 m and PARKED_TOL (10 mm / 5 s) is the right bar. Inside an
	# interlocked pile, a 4 m plank wedged under a crate sits in the thin-prop
	# solver limit cycle NOTES.md documented in wave 1 and creeps ~15 mm/s;
	# eliminating that would mean re-tuning Props.ANGULAR_DAMP, which the same
	# note explicitly warns against. So the pile's claim is the weaker but still
	# real one - NOTHING IS ESCAPING THE HEAP - at 100 mm / 5 s, and every
	# prop's residual is reported rather than hidden.
	var pile_parked := await _parked(pile, 5.0, 0.100)
	check("nothing is sliding out of the pile (<20 mm/s after 45 s)",
			pile_parked["ok"], pile_parked["detail"])
	note("pile residual creep: %s" % pile_parked["all"])
	note("pile: settle() said %s; worst real movement %.5f m over 5 s (%s)"
			% [pile_rest, float(pile_parked["worst"]), pile_parked["worst_id"]])

	await _cam(Vector3(9.0, Yard.PLAZA_Y + 3.2, 9.0), Vector3(0.0, Yard.PLAZA_Y + 0.6, 0.0),
			"pile_three_quarter")
	await _cam(Vector3(0.0, Yard.PLAZA_Y + 1.65, 7.5), Vector3(0.0, Yard.PLAZA_Y + 0.8, 0.0),
			"pile_at_eye_level")

	GripBeam.set_viewmodels_visible(_tree, true)


## Do these bodies MOVE over `window` seconds? Returns
## {ok, detail, worst, worst_id}. This is the honest form of "at rest" — see the
## comment at the call site.
const PARKED_TOL := 0.010

func _parked(bodies: Array, window: float, tol: float = PARKED_TOL) -> Dictionary:
	var before: Dictionary = {}
	for b in bodies:
		if is_instance_valid(b):
			before[b] = (b as Node3D).global_position
	await wait(window)
	var movers: Array = []
	var moved_any: Array = []
	var worst := 0.0
	var worst_id := "-"
	for b in bodies:
		if not is_instance_valid(b) or not before.has(b):
			continue
		var d: float = (before[b] as Vector3).distance_to((b as Node3D).global_position)
		if d > worst:
			worst = d
			worst_id = String(b.get_meta("prop_id"))
		if d > 0.001:
			moved_any.append("%s %.1f mm/s" % [b.get_meta("prop_id"), d / window * 1000.0])
		if d > tol:
			movers.append("%s moved %.4f m in %.0f s (|v|=%.3f |w|=%.3f)"
					% [b.get_meta("prop_id"), d, window,
					(b as RigidBody3D).linear_velocity.length(),
					(b as RigidBody3D).angular_velocity.length()])
	return {"ok": movers.is_empty(), "detail": "; ".join(movers),
			"worst": worst, "worst_id": worst_id,
			"all": ", ".join(moved_any) if not moved_any.is_empty() else "everything is at 0.0 mm/s"}


## Sorted by family, then by footprint, so a row reads as a family lined up by
## size rather than as alphabetical noise.
func _sorted_ids() -> Array:
	var out: Array = []
	for id in Props.list_props():
		var m := Props.prop_meta(id)
		var sz: Array = m["size"]
		out.append({"id": id, "family": String(m.get("family", "misc")),
				"w": float(sz[0]) * float(sz[2])})
	out.sort_custom(func(a, b):
		if a["family"] != b["family"]:
			return a["family"] < b["family"]
		return a["w"] < b["w"])
	var ids: Array = []
	for e in out:
		ids.append(e["id"])
	return ids


## A free camera, because several of these viewpoints are above head height and
## the player is a CharacterBody3D that would simply fall out of them.
func _cam(from: Vector3, look_at: Vector3, label: String) -> void:
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 500.0
	_tree.current_scene.add_child(cam)
	cam.global_position = from
	cam.look_at(look_at, Vector3.UP)
	cam.make_current()
	await frames(3)
	await shot(label)
	cam.queue_free()
	await frames(2)
	var player: Player = _tree.current_scene.get_node("Player")
	player.camera.make_current()
	await frames(1)
