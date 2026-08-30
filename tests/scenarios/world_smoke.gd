extends Scenario
## The Yard, proven from inside the running game.
##
##  1. the player spawns standing on the plaza slab
##  2. ART_DIRECTION.md §6's LANDMARK RULE: from the middle of the plaza every
##     one of the five landmarks has clear line of sight and lands in frame
##  3. walking actually moves the player
##  4. both the launch ramp and the building's interior ramp actually gain height
##  5. §4/§9's lighting budget: exactly one sun, <= 8 realtime lights

const LANDMARK_ORDER := ["white_block", "test_walls", "half_pipe", "pond", "screenshot_room"]

var _player: Player
var _yard: Yard



## THIS SCENARIO IS ABOUT THE WORLD, so it runs in the FURNISHED yard — §7's
## clutter is exactly what a badly-placed crate would break here. Set in
## `_init` and not in `run()`: the harness reads it straight after `setup()`.
func _init() -> void:
	keeps_yard_clutter = true

func run() -> void:
	var world: Node3D = _tree.current_scene
	_player = world.get_node("Player")
	_yard = world.get_node("Yard")
	await frames(6)

	await _check_spawn()
	await _check_landmarks()
	await _check_walking()
	await _check_ramp("launch ramp", _yard.launch_ramp_base(), 5.0, 2.5)
	await _check_ramp("building interior ramp", _yard.interior_ramp_base(), 5.0, 2.5)
	await _roof_shot()
	await _screenshot_room()
	_check_lights(world)


## The screenshot room has one job: photograph a prop with nothing else lighting
## it. Prove it is actually sealed (no sun leak) and actually usable.
func _screenshot_room() -> void:
	var c := Vector3(Yard.SR_CX, Yard.PLAZA_Y, Yard.SR_CZ)
	await _place(Transform3D(Basis.IDENTITY, c + Vector3(0.0, 0.05, 3.6)))
	await wait(0.4)
	check("the player can stand inside the screenshot room", _player.is_on_floor(),
			"pos=%s" % _player.global_position)

	# Sealed? Fire a ray from the middle of the room straight at the sun. If it
	# leaves the box, daylight gets in and the room is useless.
	var sun: DirectionalLight3D = _tree.root.find_children("*", "DirectionalLight3D", true, false)[0]
	var to_sun := sun.global_transform.basis.z   # a DirectionalLight3D shines along -Z
	var eye := c + Vector3(0.0, 2.0, 0.0)
	var q := PhysicsRayQueryParameters3D.create(eye, eye + to_sun * 60.0)
	q.exclude = [_player.get_rid()]
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(q)
	check("the screenshot room is sealed against the sun", not hit.is_empty()
			and eye.distance_to(hit.get("position", eye)) < 8.0,
			"first hit at %.2f m (%s)" % [eye.distance_to(hit.get("position", eye)),
			hit.get("collider", "NOTHING - daylight leaks in")])

	var crate := Props.spawn("prop_crate_wood",
			Transform3D(Basis(Vector3.UP, deg_to_rad(24.0)), c + Vector3(0.0, 1.6, 0.0)))
	await wait(0.4)
	await settle([crate], 6.0)
	_player.look_at_point(c + Vector3(0.0, 0.5, 0.0))
	await frames(3)
	await shot("in_the_screenshot_room")


## The "drop a contraption off the roof" view: three storeys up, looking back
## across the plaza. If this frame is not readable the building has no purpose.
func _roof_shot() -> void:
	var roof_y := Yard.PLAZA_Y + Yard.B_FLOOR_H * 3.0
	await _place(Transform3D(Basis.IDENTITY,
			Vector3(18.0, roof_y + 0.4, Yard.B_Z1 - 3.0)))
	await wait(0.6)
	check("the roof is solid ground", _player.is_on_floor()
			and absf(_player.global_position.y - roof_y) < 0.15,
			"y=%.2f roof=%.2f on_floor=%s" % [_player.global_position.y, roof_y,
			_player.is_on_floor()])
	_player.set_look(deg_to_rad(190.0), deg_to_rad(-16.0))
	await frames(3)
	await shot("from_the_roof")


# ---------------------------------------------------------------- spawn -----
func _check_spawn() -> void:
	await _place(_yard.player_spawn())
	await wait(0.6)
	var p: Vector3 = _player.global_position
	check("player spawns standing on the plaza slab",
			_player.is_on_floor() and absf(p.y - Yard.PLAZA_Y) < 0.12,
			"y=%.3f plaza_top=%.2f on_floor=%s" % [p.y, Yard.PLAZA_Y, _player.is_on_floor()])
	check("spawn is inside the 60x60 plaza",
			absf(p.x) <= Yard.PLAZA_HALF and absf(p.z) <= Yard.PLAZA_HALF,
			"pos=%s" % p)


# ------------------------------------------------------------ landmarks -----
func _check_landmarks() -> void:
	# Stand in the exact middle of the plaza; §6 measures the rule from there.
	await _place(Transform3D(Basis.IDENTITY, Vector3(0.0, Yard.PLAZA_Y + 0.05, 0.0)))
	await wait(0.5)

	var bearings: Array = []
	for id in LANDMARK_ORDER:
		var target: Vector3 = _yard.landmark(id)
		_player.look_at_point(target)
		await frames(3)

		var eye: Vector3 = _player.eye_position()
		var space := _player.get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(eye, target)
		q.exclude = [_player.get_rid()]
		var hit := space.intersect_ray(q)
		var dist := eye.distance_to(target)
		var reached := dist
		if not hit.is_empty():
			reached = eye.distance_to(hit.position)
		# Clear if nothing blocks, or if the only thing we hit IS the landmark.
		var clear := hit.is_empty() or reached >= dist * 0.92
		var in_frame: bool = _player.camera.is_position_in_frustum(target)

		check("landmark rule: %s is unobstructed from the plaza centre" % id, clear,
				"dist=%.1fm first_hit=%.1fm (%s)" % [dist, reached,
				hit.get("collider", "nothing")])
		check("landmark rule: %s is in frame when faced" % id, in_frame,
				"yaw=%.1f deg" % rad_to_deg(_player.yaw))
		bearings.append("%s @ %.0f deg" % [id, rad_to_deg(_player.yaw)])
		await shot(id)

	note("bearings from plaza centre (0 deg = north): " + ", ".join(bearings))

	# A wide plaza establishing shot for the visual critic.
	_player.set_look(deg_to_rad(-28.0), deg_to_rad(-4.0))
	await frames(3)
	await shot("plaza_wide")


# -------------------------------------------------------------- movement ----
func _check_walking() -> void:
	await _place(Transform3D(Basis.IDENTITY, Vector3(0.0, Yard.PLAZA_Y + 0.05, 10.0)))
	await wait(0.4)
	var p0: Vector3 = _player.global_position
	await key(KEY_W, true)
	await wait(1.5)
	await key(KEY_W, false)
	await wait(0.4)
	var p1: Vector3 = _player.global_position
	var walked := Vector2(p1.x - p0.x, p1.z - p0.z).length()
	check("walking forward moves the player", walked > 4.0,
			"moved %.2f m in 1.5 s (%s -> %s)" % [walked, p0, p1])
	check("walking stayed on the plaza (no fall-through)", p1.y > Yard.PLAZA_Y - 0.1,
			"y=%.3f" % p1.y)

	# Sprint must be meaningfully faster than a walk.
	await _place(Transform3D(Basis.IDENTITY, Vector3(0.0, Yard.PLAZA_Y + 0.05, 10.0)))
	await wait(0.4)
	p0 = _player.global_position
	await key(KEY_SHIFT, true)
	await key(KEY_W, true)
	await wait(1.5)
	await key(KEY_W, false)
	await key(KEY_SHIFT, false)
	await wait(0.4)
	p1 = _player.global_position
	var sprinted := Vector2(p1.x - p0.x, p1.z - p0.z).length()
	check("sprint is faster than a walk", sprinted > walked + 2.0,
			"sprint %.2f m vs walk %.2f m" % [sprinted, walked])


# ----------------------------------------------------------------- ramps ----
func _check_ramp(label: String, base: Transform3D, hold: float, min_gain: float) -> void:
	await _place(base)
	await wait(0.6)
	var y0: float = _player.global_position.y
	await key(KEY_W, true)
	await wait(hold)
	await key(KEY_W, false)
	await wait(0.5)
	var y1: float = _player.global_position.y
	check("player walks up the %s" % label, y1 - y0 > min_gain,
			"y %.2f -> %.2f (gain %.2f m, needed %.2f)" % [y0, y1, y1 - y0, min_gain])
	# Look back down the way we came: framing the wall we stopped against proves
	# nothing, framing the climb proves the height was real.
	_player.set_look(base.basis.get_euler().y + PI, deg_to_rad(-20.0))
	await frames(3)
	await shot(label.replace(" ", "_"))


# ---------------------------------------------------------------- lights ----
func _check_lights(world: Node) -> void:
	var lights := _tree.root.find_children("*", "Light3D", true, false)
	var suns := 0
	var names: Array = []
	for l in lights:
		names.append("%s(%s)" % [l.name, l.get_class()])
		if l is DirectionalLight3D:
			suns += 1
	check("exactly one sun", suns == 1, "DirectionalLight3D count=%d" % suns)
	check("realtime light count <= 8", lights.size() <= 8,
			"%d lights: %s" % [lights.size(), ", ".join(names)])

	# ART_DIRECTION.md §9: the sun, plus ONE named exception - the screenshot
	# room's hanging fixture, which has to cast or every subject in that room
	# floats (hard rule 7). Anything else casting a shadow is drift.
	var casters: Array = []
	for l in lights:
		if l.shadow_enabled and not (l is DirectionalLight3D):
			casters.append(str(l.name))
	check("only the sun and the screenshot room's RoomLight cast shadows (§9)",
			casters == ["RoomLight"], "non-sun shadow casters=%s" % str(casters))

	var envs := _tree.root.find_children("*", "WorldEnvironment", true, false)
	check("exactly one WorldEnvironment", envs.size() == 1, "count=%d" % envs.size())


# ------------------------------------------------------------- utilities ----
func _place(t: Transform3D) -> void:
	_player.velocity = Vector3.ZERO
	_player.global_transform = t
	_player.set_look(t.basis.get_euler().y, 0.0)
	await frames(3)
