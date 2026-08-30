extends Scenario
class_name EntityScenario

## Shared plumbing for the four `entity_*` scenarios.
##
## Everything here exists so that an entity check is a check on the GAME and not
## on the scenario: `walk_to()` puts the player in front of a thing and proves
## the crosshair is on it before pressing anything, `press_use()` drives a real
## E through the real input path, and `surface_colour()` reads the entity's own
## pixels off a captured frame rather than asking the code whether it thinks it
## switched something on.

const PLAZA := 0.2

var world: Node3D
var player: Player
var beam: GripBeam
var made: Array[RigidBody3D] = []


func boot() -> void:
	world = _tree.current_scene
	player = world.get_node("Player")
	beam = player.get_node_or_null("Head/Camera3D/ToolMount/GripBeam")
	await frames(6)


func place(id: String, at: Vector3, yaw_deg: float = 0.0) -> RigidBody3D:
	var b := SandboxEntity.drop_at(id, at.x, at.y, at.z, yaw_deg)
	if b != null:
		made.append(b)
	await frames(4)
	return b


## Drop `b` from the cleanup list. NOT `made.erase(b)`: by the time anything
## wants to forget a barrel the barrel has usually just blown itself up, and
## erasing a freed object out of a TYPED array trips Godot's element validator
## and prints a red engine error into an otherwise green run.
func forget(b) -> void:
	var keep: Array[RigidBody3D] = []
	for e in made:
		if is_instance_valid(e) and e != b:
			keep.append(e)
	made = keep


func clear_made() -> void:
	for b in made:
		if is_instance_valid(b):
			b.queue_free()
	made.clear()
	await frames(2)


func interact() -> EntityInteract:
	for n in _tree.get_nodes_in_group(EntityInteract.GROUP):
		return n as EntityInteract
	return null


# ------------------------------------------------------------------- aiming --
## Stand `dist` metres from `body` on a bearing that actually sees it, look at
## it, and confirm the crosshair is on it. Returns false if no bearing works —
## which is a real failure and never a silent one.
func walk_to(body: RigidBody3D, dist: float = 1.6, aim_at: Vector3 = Vector3.INF) -> bool:
	# THE STAND-OFF IS COMPUTED, NOT TYPED IN, AND THAT IS THE WHOLE BUG THIS
	# FUNCTION ONCE HAD. It teleports the player around the thing it wants to
	# look at, and one of the radii it tried (dist - 0.4, i.e. 0.9 m) put the
	# player capsule INSIDE the chair. A CharacterBody3D that materialises inside
	# a 20 kg rigid body is depenetrated by the solver, which is a colossal
	# shove: measured, the chair was launched 69 metres up the yard, the loop
	# chased it, kicked it again, and the scenario finally reported "could not
	# aim at the chair" about a chair the game had never had a problem with.
	# Nothing that stands within the body's own footprint plus a player's radius
	# is offered as a viewpoint any more.
	var span := 0.5
	var pm: Variant = body.get_meta("prop_meta", null)
	if pm is Dictionary and (pm as Dictionary).has("size"):
		var s: Array = (pm as Dictionary)["size"]
		span = 0.5 * Vector2(float(s[0]), float(s[2])).length()
	var floor_r := span + 0.85
	var began := body.global_position

	# TWO AIM POINTS, because a chair is not a box. Its collider is four legs, a
	# seat and a back, so a ray aimed just above its origin passes clean between
	# the legs from some bearings. Aiming at the caller's point first keeps the
	# old behaviour; falling back to the body's own origin puts the ray through
	# the solid middle of anything.
	var focuses: Array[Vector3] = []
	if aim_at != Vector3.INF:
		focuses.append(aim_at)
	focuses.append(body.global_position)
	var radii: Array[float] = []
	for want in [dist, dist + 0.5, dist + 1.1, dist + 1.9]:
		var r := maxf(float(want), floor_r)
		if not radii.has(r):
			radii.append(r)
	# ...AND THE SEARCH ITSELF IS MADE INTANGIBLE FOR ITS DURATION, which is the
	# other half of the same lesson. Even a stand-off that clears the collider on
	# paper puts a solid capsule down next to a 20 kg chair ninety-six times in
	# eight seconds, and one grazing contact is all it takes: measured, the chair
	# left at about 6 m/s and was 53 m up the yard by the time the search gave
	# up. Choosing where to stand is a CAMERA operation, and a camera has no
	# business shoving the thing it is trying to photograph. Layer, mask and the
	# controller all come back before this function returns anything, so every
	# check that follows is made against the ordinary, solid player.
	var saved_layer := player.collision_layer
	var saved_mask := player.collision_mask
	player.collision_layer = 0
	player.collision_mask = 0
	player.set_physics_process(false)
	player.velocity = Vector3.ZERO

	var found := false
	var last: PhysicsBody3D = null
	for focus_i in focuses.size():
		if found:
			break
		for r in radii:
			if found:
				break
			for i in 12:
				var a := TAU * float(i) / 12.0
				var focus: Vector3 = focuses[focus_i]
				var p := body.global_position + Vector3(cos(a) * r, 0.0, sin(a) * r)
				player.velocity = Vector3.ZERO
				player.global_position = Vector3(p.x, PLAZA + 0.05, p.z)
				await frames(2)
				player.look_at_point(focus)
				await frames(3)
				last = under_crosshair()
				if last == body:
					await frames(3)
					if under_crosshair() == body:
						found = true
						break
	player.collision_layer = saved_layer
	player.collision_mask = saved_mask
	player.set_physics_process(true)
	player.velocity = Vector3.ZERO
	await frames(3)
	if found:
		return under_crosshair() == body
	note("    (walk_to: never got %s under the crosshair from %d viewpoints at %.2f m and out; it is at %s, up axis %.2f, and it has moved %.2f m since the search started. The last thing the ray hit was %s)"
			% [body.name, radii.size() * 12 * focuses.size(), floor_r,
			body.global_position, body.global_basis.y.dot(Vector3.UP),
			began.distance_to(body.global_position),
			last.name if last != null else "nothing"])
	return false


func under_crosshair() -> PhysicsBody3D:
	var from: Vector3 = player.aim_origin()
	var to: Vector3 = from + player.aim_dir() * 6.0
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [player.get_rid()]
	var hit := world.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return null
	return SandboxTool.body_of_collider(hit.get("collider"))


func press_use() -> void:
	await tap(KEY_E)
	await frames(3)


# ------------------------------------------------------------------- pixels --
## The average colour of a patch of screen at a world point. Used to prove that
## a lamp which says it is on has actually changed any pixels.
func point_colour(at: Vector3, r: int = 3) -> Color:
	await _tree.process_frame
	await RenderingServer.frame_post_draw
	var img := _tree.root.get_texture().get_image()
	if player.camera.is_position_behind(at):
		return Color(0.0, 0.0, 0.0, -1.0)
	var px: Vector2 = player.camera.unproject_position(at)
	var x0 := int(px.x) - r
	var y0 := int(px.y) - r
	if x0 < 0 or y0 < 0 or x0 + r * 2 >= img.get_width() or y0 + r * 2 >= img.get_height():
		return Color(0.0, 0.0, 0.0, -1.0)
	var acc := Color(0.0, 0.0, 0.0)
	var n := 0
	for y in range(y0, y0 + r * 2 + 1):
		for x in range(x0, x0 + r * 2 + 1):
			acc += img.get_pixel(x, y)
			n += 1
	return Color(acc.r / n, acc.g / n, acc.b / n)


func hexof(c: Color) -> String:
	return "rgb(%d,%d,%d)" % [c.r8, c.g8, c.b8]


func luma(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
