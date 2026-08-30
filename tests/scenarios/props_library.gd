extends Scenario
## Base for `props_library_a`/`_b`/`_c`/`_d`: drops one quarter of the library on
## the plaza and proves every prop in that quarter is a working physics object.
##
## Split into quarters on purpose. `props_smoke` at six props already needed
## `--timeout=380`; ninety-odd props settling in one launch would be a
## twenty-minute scenario that fails as a single opaque unit. Four scenarios of
## ~24 props each fail small and re-run fast. `props_meta` covers all 93 in one
## go for everything that does not need the simulation.
##
## THE RESTING-HEIGHT CHECK IS ON THE MESH, NOT ON `half_height`. A prop dropped
## flat is expected to stay flat, and it is checked against `PLAZA_Y +
## half_height` when it does — but a wheel hub is authored standing on its tread
## (it has to be: it rolls about its own X) and a chair can settle onto a leg, so
## the check that applies to EVERY prop in every orientation is "the bottom of
## its mesh is resting on the plaza surface". That catches the two failures that
## actually matter — sinking into the slab, and hovering above it — without
## needing to predict which way each prop lands.

const SPACING := 11.0          ## > 2x the longest prop's half-length (the 8 m girder)
const COLS := 5
const DROP := 0.75             ## enough to be a real fall, low enough not to topple
## 30 s, measured: a plastic barrel (bounce 0.32) dropped 0.75 m tips onto its
## side, and a cylinder lying on a flat plaza takes a while to stop rocking. At
## 16 s a slice reliably timed out with everything already under 0.12 m/s.
const SETTLE_TIMEOUT := 30.0
## The mesh bottom may sit this far below the plaza (a barrel's rolling hoops and
## a pipe's flanges stand proud of the collider by 15 mm on purpose) or this far
## above it.
const SINK_TOL := 0.06
const FLOAT_TOL := 0.10
const UPRIGHT_TOL := 0.18      ## |y - (PLAZA_Y + half_height)| for a prop that stayed flat

var slice_index := 0
var slice_count := 1


func run() -> void:
	var world: Node3D = _tree.current_scene
	var player: Player = world.get_node("Player")
	await frames(6)

	var all := Props.list_props()
	var per := int(ceil(float(all.size()) / float(slice_count)))
	var lo := slice_index * per
	var hi := mini(all.size(), lo + per)
	var ids: Array = []
	for i in range(lo, hi):
		ids.append(all[i])
	check("slice %d/%d has props to test" % [slice_index + 1, slice_count],
			not ids.is_empty(), "%d of %d: %s .. %s"
			% [ids.size(), all.size(), ids[0] if ids.size() else "-",
			ids[-1] if ids.size() else "-"])

	# --- spawn the grid ---------------------------------------------------
	var bodies: Array = []
	var start_y: Dictionary = {}
	var spawn_fail: Array = []
	for i in ids.size():
		var id: String = ids[i]
		var m := Props.prop_meta(id)
		var half := float(m.get("half_height", 0.5))
		var col := i % COLS
		var row := i / COLS
		var pos := Vector3((col - (COLS - 1) * 0.5) * SPACING,
				Yard.PLAZA_Y + half + DROP,
				(row - (COLS - 1) * 0.5) * SPACING)
		var body := Props.spawn(id, Transform3D(Basis.IDENTITY, pos))
		if body == null:
			spawn_fail.append(id)
			continue
		bodies.append(body)
		start_y[body] = body.global_position.y
	check("every prop in the slice spawned", spawn_fail.is_empty(),
			", ".join(spawn_fail))

	# --- masses come straight off the sidecar -----------------------------
	var mass_bad: Array = []
	for b in bodies:
		var id: String = b.get_meta("prop_id")
		var m := Props.prop_meta(id)
		if not is_equal_approx(b.mass, float(m["mass"])):
			mass_bad.append("%s body %.2f vs meta %.2f" % [id, b.mass, float(m["mass"])])
	check("every body's mass is its sidecar's mass", mass_bad.is_empty(),
			"; ".join(mass_bad))

	player.global_position = Vector3(0.0, Yard.PLAZA_Y + 0.05, 34.0)
	player.velocity = Vector3.ZERO
	player.look_at_point(Vector3(0.0, 1.2, 0.0))
	await frames(3)
	await shot("dropped")

	# --- fall, then settle -------------------------------------------------
	# settle() reports "settled" on its first physics frame if nothing has begun
	# moving yet, so let gravity get hold of them before asking.
	await wait(0.3)
	var settled := await settle(bodies, SETTLE_TIMEOUT)
	check("every prop in the slice comes to rest", settled,
			("still awake after %.0f s: %s" % [SETTLE_TIMEOUT, _restless(bodies)])
			if not settled else "")

	var not_fallen: Array = []
	var sunk: Array = []
	var floating: Array = []
	var wrong_height: Array = []
	var still_moving: Array = []
	var toppled: Array = []

	for b in bodies:
		var id: String = b.get_meta("prop_id")
		var m := Props.prop_meta(id)
		var half := float(m.get("half_height", 0.5))
		var y: float = b.global_position.y

		if y > float(start_y[b]) - DROP * 0.5:
			not_fallen.append("%s y %.2f -> %.2f" % [id, float(start_y[b]), y])
		if b.linear_velocity.length() > 0.12 and not b.sleeping:
			still_moving.append("%s |v|=%.3f" % [id, b.linear_velocity.length()])

		# Where the mesh actually ends up, whichever way it landed. This walks
		# the REAL vertices rather than the mesh AABB's eight corners: a barrel
		# that has tipped onto its side has an AABB whose rotated corners dip
		# 0.11 m below the cylinder's actual lowest point, which reads as
		# "sank into the plaza" when nothing sank at all.
		var mi: MeshInstance3D = b.get_node_or_null("mesh")
		var bottom := y - half
		if mi != null and mi.mesh != null:
			bottom = _mesh_bottom(mi)
		if bottom < Yard.PLAZA_Y - SINK_TOL:
			sunk.append("%s bottom %.3f, plaza %.2f" % [id, bottom, Yard.PLAZA_Y])
		elif bottom > Yard.PLAZA_Y + FLOAT_TOL:
			floating.append("%s bottom %.3f, plaza %.2f" % [id, bottom, Yard.PLAZA_Y])

		# a prop that landed the way it was dropped must be at the height its
		# own metadata predicts
		var tilt := rad_to_deg(b.global_transform.basis.y.angle_to(Vector3.UP))
		if tilt < 12.0:
			if absf(y - (Yard.PLAZA_Y + half)) > UPRIGHT_TOL:
				wrong_height.append("%s y=%.3f want %.3f" % [id, y, Yard.PLAZA_Y + half])
		else:
			toppled.append("%s (%.0f deg)" % [id, tilt])

	check("every prop fell", not_fallen.is_empty(), "; ".join(not_fallen))
	check("no prop sank into the plaza", sunk.is_empty(), "; ".join(sunk))
	check("no prop is left hovering above the plaza", floating.is_empty(),
			"; ".join(floating))
	check("every prop that landed flat rests at the height its metadata predicts",
			wrong_height.is_empty(), "; ".join(wrong_height))
	check("every prop is asleep or still", still_moving.is_empty(),
			"; ".join(still_moving))
	if not toppled.is_empty():
		note("settled onto another face (expected for wheels and tall thin props): %s"
				% ", ".join(toppled))

	player.global_position = Vector3(26.0, Yard.PLAZA_Y + 3.2, 34.0)
	player.velocity = Vector3.ZERO
	player.look_at_point(Vector3(0.0, 0.5, 0.0))
	await frames(3)
	await shot("at_rest")


## Lowest point of a MeshInstance3D's real geometry, in world space.
func _mesh_bottom(mi: MeshInstance3D) -> float:
	var xf := mi.global_transform
	var lowest := INF
	for v in mi.mesh.get_faces():
		lowest = minf(lowest, (xf * v).y)
	return lowest


## Which bodies settle() is still unhappy about, and by how much — a bare
## "timed out" tells you nothing about which prop to go and fix.
func _restless(bodies: Array) -> String:
	var out: Array = []
	for b in bodies:
		if not (b is RigidBody3D) or (b as RigidBody3D).sleeping:
			continue
		var lv: float = (b as RigidBody3D).linear_velocity.length()
		var av: float = (b as RigidBody3D).angular_velocity.length()
		if lv > 0.05 or av > 0.05:
			out.append("%s |v|=%.3f |w|=%.3f" % [b.get_meta("prop_id"), lv, av])
	return "; ".join(out) if not out.is_empty() else "(nothing over eps this frame)"
