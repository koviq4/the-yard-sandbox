extends Scenario
## THE WHITE BUILDINGS' FACADE — geometry, and the collision that has to keep up.
##
## A visual critic measured the white walls at 7 distinct colour buckets in 5,400
## samples, std 3.50, and then named the fix precisely:
##
##   "at rgb(224,226,221) it reads as clean painted concrete, which IS what §3
##    asks for. They're beating us on GEOMETRY - window reveals, mullions,
##    cornices, a garage void. Adding albedo noise here would be the wrong fix."
##
## `critic_surfaces` owns the measurement of that (its white-wall RELIEF check).
## THIS file owns the half a picture cannot show: that every new piece of the
## facade is solid. A window reveal a player can walk into, a cornice a crate
## passes through or a plinth that is a decal are all bugs a screenshot passes.
##
## The instrument is deliberately blunt and layout-agnostic: it does NOT know
## where the bays are, it fires a dense grid of rays at each facade from outside
## and asserts two things that must hold whatever the layout is —
##
##   1. every ray HITS something, and
##   2. no hit is deeper than the STRUCTURAL wall plane, i.e. the glazing at the
##      back of a reveal always has 0.4 m of solid StaticBody3D behind it.
##
## ...and then throws real props at the pieces that stand proud (cornice,
## plinth, downpipe) and walks the player at the openings and over the roof.
##
## Run: SHOT_RES=1600x900 <runner> facade --timeout=300

var _player: Player
var _yard: Yard
var _world: Node3D
var _spawned: Array = []


func run() -> void:
	_world = _tree.current_scene
	_player = _world.get_node("Player")
	_yard = _world.get_node("Yard")
	await frames(6)

	_ray_audit()
	await _reveal_is_not_a_doorway()
	await _things_that_stand_proud()
	await _the_ramps_and_the_roof()
	await _frames_to_look_at()
	_cleanup()
	note("facade complete")


# =====================================================================
#  1. EVERY FACADE IS SOLID, AND NOTHING IS DEEPER THAN THE WALL BEHIND
# =====================================================================
## `outer` is the STRUCTURAL wall plane on `axis`; `sign` is the outward
## direction. A ray fired inward from 4 m out must hit, and its hit must not be
## past `outer` — the skin stands F_RECESS proud, so a legal hit is anywhere in
## [outer, outer + F_RECESS*sign], and a hit past `outer` means the ray found a
## hole and went inside.
func _ray_wall(label: String, axis: int, outer: float, sign: float,
		span0: float, span1: float, y0: float, y1: float) -> void:
	var space := _player.get_world_3d().direct_space_state
	var misses := 0
	var through := 0
	var worst := 0.0
	var worst_at := Vector3.ZERO
	var n := 0
	var proud_min := 999.0
	var proud_max := -999.0
	var u := span0
	while u <= span1 + 0.001:
		var y := y0
		while y <= y1 + 0.001:
			var p := Vector3.ZERO
			p.y = y
			if axis == 0:
				p.x = outer
				p.z = u
			else:
				p.z = outer
				p.x = u
			var from := p
			from[axis] = outer + sign * 4.0
			var to := p
			to[axis] = outer - sign * 0.6      # 0.6 m PAST the structural plane
			var q := PhysicsRayQueryParameters3D.create(from, to)
			q.exclude = [_player.get_rid()]
			var hit := space.intersect_ray(q)
			n += 1
			y += 0.30
			if hit.is_empty():
				misses += 1
				worst_at = p
				continue
			var d: float = (float(hit.position[axis]) - outer) * sign
			proud_min = minf(proud_min, d)
			proud_max = maxf(proud_max, d)
			if d < -0.02:
				through += 1
				if -d > worst:
					worst = -d
					worst_at = hit.position
		u += 0.30
	note("    [RAY] %-28s %d rays, proud of the structural plane %.3f .. %.3f m"
			% [label, n, proud_min, proud_max])
	check("%s: every ray into the facade hits solid geometry" % label, misses == 0,
			"%d of %d rays found nothing (last at %s)" % [misses, n, worst_at])
	check("%s: no ray gets past the structural wall behind the reveals" % label,
			through == 0,
			"%d of %d rays went %.3f m past the plane (worst at %s)"
					% [through, n, worst, worst_at])


func _ray_audit() -> void:
	var roof: float = Yard.PLAZA_Y + Yard.B_FLOOR_H * 3.0
	# The block: north, west and east. (The south face is §6's open garage void.)
	_ray_wall("block north wall", 2, Yard.B_Z0, -1.0,
			Yard.B_X0 + 0.3, Yard.B_X1 - 0.3, Yard.PLAZA_Y + 0.2, roof - 0.2)
	_ray_wall("block west wall", 0, Yard.B_X0, -1.0,
			Yard.B_Z0 + 0.3, Yard.B_Z1 - 0.3, Yard.PLAZA_Y + 0.2, roof - 0.2)
	_ray_wall("block east wall", 0, Yard.B_X1, 1.0,
			Yard.B_Z0 + 0.3, Yard.B_Z1 - 0.3, Yard.PLAZA_Y + 0.2, roof - 0.2)
	# The shed critic_surfaces photographs, on its plaza-facing face.
	_ray_wall("west shed south wall", 2, -63.0, 1.0,
			-30.6, -17.4, Yard.PLAZA_Y + 0.2, 4.5)


# =====================================================================
#  2. A REVEAL IS NOT A DOORWAY
# =====================================================================
## Walk the player straight at the middle of a ground-floor opening on the west
## wall. The reveal is 0.30 m deep and the wall behind it is 0.40 m of solid
## StaticBody3D; if the punched frame were decoration the player would walk into
## the building three storeys of window at a time.
func _reveal_is_not_a_doorway() -> void:
	# z = -71.21 is the centre of a west-wall BAY, worked out from the same
	# arithmetic yard.gd uses (6 bays of 2.4 m in 22.6 m). Walking at a bay is
	# the hard case: at a pier the player would stop on the frame skin whatever
	# the openings did.
	var z := -71.21
	_player.set_physics_process(true)
	_player.velocity = Vector3.ZERO
	_player.global_transform = Transform3D(Basis.from_euler(
			Vector3(0.0, deg_to_rad(-90.0), 0.0)), Vector3(Yard.B_X0 - 3.5, Yard.PLAZA_Y, z))
	_player.set_look(deg_to_rad(-90.0), 0.0)
	await frames(4)
	await key(KEY_W, true)
	await wait(2.2)
	await key(KEY_W, false)
	await wait(0.4)
	var x: float = _player.global_position.x
	var skin: float = Yard.B_X0 - Yard.F_RECESS
	note("    walking at a west-wall opening stopped the player at x=%.3f "
			% x + "(frame skin x=%.2f, structural wall x=%.2f, capsule r=%.2f)"
			% [skin, Yard.B_X0, Player.CAPSULE_RADIUS])
	check("the player stops on the FRAME SKIN, not on the wall behind it",
			x <= skin - Player.CAPSULE_RADIUS + 0.10,
			"player x=%.3f, needed <= %.3f. A skin with no collider would let "
					% [x, skin - Player.CAPSULE_RADIUS + 0.10]
					+ "the player reach x=%.2f." % (Yard.B_X0 - Player.CAPSULE_RADIUS))
	check("the player never gets inside the block through a window",
			x < Yard.B_X0, "player x=%.3f, wall x=%.2f" % [x, Yard.B_X0])


# =====================================================================
#  3. THE PIECES THAT STAND PROUD CATCH REAL PROPS
# =====================================================================
## A single ray, fired at a piece that oversails the wall, hits at a KNOWN
## distance in front of the structural plane or it does not hit that piece at
## all. That is the whole test: a cornice with no collider is not "slightly
## wrong", it is a ray landing 0.26 m further in, on the wall behind it.
func _proud(label: String, axis: int, outer: float, sign: float,
		p: Vector3, want: float) -> void:
	var from := p
	from[axis] = outer + sign * 4.0
	var to := p
	to[axis] = outer - sign * 0.6
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [_player.get_rid()]
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		check("%s has a collider" % label, false, "the ray hit nothing at all")
		return
	var d: float = (float(hit.position[axis]) - outer) * sign
	note("    [PROUD] %-26s ray stopped %.3f m proud of the wall (needed %.2f)"
			% [label, d, want])
	check("%s has a collider standing proud of the wall" % label, d >= want,
			"hit %.3f m proud, needed >= %.2f m - a hit at ~0.30 is the frame "
					% [d, want] + "skin and a hit at ~0.00 is the wall behind")


func _things_that_stand_proud() -> void:
	var roof: float = Yard.PLAZA_Y + Yard.B_FLOOR_H * 3.0
	var r: float = Yard.F_RECESS
	var x0: float = Yard.B_X0
	# The west wall, at z = -73 (the centre pier, where its downpipe hangs).
	_proud("the cornice", 0, x0, -1.0, Vector3(0, roof - Yard.F_CORNICE_H * 0.5, -70.0),
			r + Yard.F_CORNICE_P - 0.04)
	_proud("the base course", 0, x0, -1.0,
			Vector3(0, Yard.PLAZA_Y + Yard.F_PLINTH_H * 0.5, -70.0),
			r + Yard.F_PLINTH_P - 0.04)
	_proud("a downpipe", 0, x0, -1.0, Vector3(0, 5.0, -73.0),
			r + Yard.F_PIPE_R * 1.4)
	# A pier between two openings: the frame skin itself.
	_proud("the punched frame skin", 0, x0, -1.0, Vector3(0, 1.9, -71.21 + 1.786),
			r - 0.04)

	# ...and one REAL prop, fired at the wall rather than reasoned about, so the
	# whole chain (mesh -> shape -> StaticBody3D -> broadphase) is exercised.
	var slug: RigidBody3D = Props.spawn("prop_crate_wood",
			Transform3D(Basis.IDENTITY, Vector3(x0 - 4.0, 1.9, -73.0)))
	if slug != null:
		_spawned.append(slug)
		slug.linear_velocity = Vector3(11.0, 0.0, 0.0)
		await wait(1.2)
		var px: float = slug.global_position.x
		note("    [PROP] crate fired east at 11 m/s from x=%.2f, now x=%.2f"
				% [x0 - 4.0, px])
		check("a crate fired at the facade at 11 m/s stops outside the wall",
				px < x0 - 0.2,
				"crate x=%.3f, structural wall x=%.2f" % [px, x0])

	# A prop dropped INTO an opening must not end up inside the building.
	var drop: RigidBody3D = Props.spawn("prop_crate_wood",
			Transform3D(Basis.IDENTITY, Vector3(x0 - r - 0.55, 3.2, -71.21)))
	if drop != null:
		_spawned.append(drop)
		await settle([drop], 6.0)
		var p: Vector3 = drop.global_position
		note("    [PROP] crate dropped at a ground-floor opening rested at "
				+ "(%.2f, %.2f, %.2f)" % [p.x, p.y, p.z])
		check("a prop dropped at an opening does not end up inside the block",
				p.x < x0, "crate x=%.3f, wall x=%.2f" % [p.x, x0])


# =====================================================================
#  4. THE ROOF AND THE RAMPS STILL WORK
# =====================================================================
## The facade moved the parapet out onto the new wall line and carried the roof
## plate out to meet it. If that seam were wrong the player would fall through a
## 0.3 m slot at the roof edge, three storeys up.
func _the_ramps_and_the_roof() -> void:
	var roof: float = Yard.PLAZA_Y + Yard.B_FLOOR_H * 3.0
	# The parapet now sits ON the new wall line (x = B_X0 - F_RECESS .. B_X0), so
	# the roof deck runs right up to its inner face with no slot between them.
	# These three stand the player hard against that seam.
	for c in [["roof deck at the west parapet", Vector3(Yard.B_X0 + 0.45, roof + 0.6, -70.0)],
			["roof deck at the north parapet", Vector3(6.0, roof + 0.6, Yard.B_Z0 + 0.45)],
			["roof deck", Vector3(10.0, roof + 0.6, -66.0)]]:
		_player.velocity = Vector3.ZERO
		_player.global_transform = Transform3D(Basis.IDENTITY, c[1])
		await wait(0.8)
		var p: Vector3 = _player.global_position
		check("%s is solid ground" % c[0],
				_player.is_on_floor() and absf(p.y - roof) < 0.2,
				"y=%.3f roof=%.2f on_floor=%s" % [p.y, roof, _player.is_on_floor()])

	# The interior ramp the player actually climbs, re-measured after the pass.
	var base: Transform3D = _yard.interior_ramp_base()
	_player.velocity = Vector3.ZERO
	_player.global_transform = base
	_player.set_look(base.basis.get_euler().y, 0.0)
	await wait(0.6)
	var y0: float = _player.global_position.y
	await key(KEY_W, true)
	await wait(5.0)
	await key(KEY_W, false)
	await wait(0.5)
	var y1: float = _player.global_position.y
	check("the interior ramp still climbs a storey", y1 - y0 > 2.5,
			"y %.2f -> %.2f (gain %.2f m)" % [y0, y1, y1 - y0])


# =====================================================================
#  5. FRAMES, AND WHAT THEY COST
# =====================================================================
func _frames_to_look_at() -> void:
	GripBeam.set_huds_visible(_tree, false)
	GripBeam.set_viewmodels_visible(_tree, false)
	var roof: float = Yard.PLAZA_Y + Yard.B_FLOOR_H * 3.0

	await _look(Vector3(4.0, Yard.PLAZA_Y + 1.6, -30.0), Vector3(8.0, 6.0, -62.0))
	await _drawn("block_from_the_plaza")

	await _look(Vector3(-18.0, Yard.PLAZA_Y + 1.6, -55.0), Vector3(-7.0, 6.0, -74.0))
	await _drawn("block_west_wall_oblique")

	await _look(Vector3(Yard.B_X0 - 6.0, 2.6, -73.0), Vector3(Yard.B_X0, 2.2, -73.0))
	await _drawn("reveal_close")

	await _look(Vector3(2.0, Yard.PLAZA_Y + 1.6, -68.0), Vector3(18.0, 4.6, -76.0))
	await _drawn("inside_on_the_ramp")

	await _look(Vector3(18.0, roof + 1.6, -66.0), Vector3(0.0, Yard.PLAZA_Y, 10.0))
	await _drawn("from_the_roof")

	await _look(Vector3(-24.0, Yard.PLAZA_Y + 1.7, -50.0), Vector3(-22.0, 3.0, -63.0))
	await _drawn("the_west_shed")

	await _look(Vector3(30.0, 26.0, 4.0), Vector3(4.0, 4.0, -70.0))
	await _drawn("the_north_end_from_above")

	GripBeam.set_huds_visible(_tree, true)
	GripBeam.set_viewmodels_visible(_tree, true)


func _look(eye: Vector3, target: Vector3) -> void:
	_player.set_physics_process(false)
	_player.velocity = Vector3.ZERO
	_player.global_transform = Transform3D(Basis.IDENTITY, eye)
	_player.look_at_point(target)
	await frames(4)


func _drawn(label: String) -> void:
	await shot(label)
	await frames(2)
	note("    [DRAW] %-28s %d draw calls, %.0f MB video"
			% [label,
			RenderingServer.get_rendering_info(
					RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(
					RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0])


func _cleanup() -> void:
	for b in _spawned:
		if is_instance_valid(b):
			b.queue_free()
	_spawned.clear()
