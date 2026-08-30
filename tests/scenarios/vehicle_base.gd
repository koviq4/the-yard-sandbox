extends ToolScenario
class_name VehicleScenario

## Shared plumbing for `vehicle` and `vehicle_tune`.
##
## It extends `ToolScenario` rather than `EntityScenario` because a vehicle is a
## TOOL-shaped subject — it is welded to, wheeled, grabbed, frozen and
## duplicated — and GDScript has single inheritance. The three things
## `EntityScenario` has that are wanted here (walk up to it, prove the crosshair
## is on it, press E) are re-stated below in the four lines they take.

const PLAZA := 0.2                      ## Yard.PLAZA_Y
const BUGGY := "ent_buggy"

## The player-built cart's dimensions, at the heights `contraption_cart.gd`
## derived and defends: the rails one wheel radius above the concrete so a wheel
## bolted to a rail's outer face lands with its tread EXACTLY on the plaza, and
## a track wider than the wheelbase so the thing can scrub round at all.
const RAIL_Y := 0.5
const DECK_Y := 0.6325
const RAIL_Z := 0.5
const WHEEL_X := 0.5

var buggy: RigidBody3D
var cart_deck: RigidBody3D
var cart_seat: RigidBody3D


# =====================================================================
#  spawning and parking
# =====================================================================
## Put a buggy on the plaza at (x, z), standing on its wheels, and let it settle.
func spawn_buggy(x: float, z: float, yaw_deg: float = 0.0) -> RigidBody3D:
	var b := SandboxEntity.drop_at(BUGGY, x, PLAZA, z, yaw_deg)
	await frames(6)
	if b != null:
		await settle(machine(b), 6.0)
	buggy = b
	return b


func seat_of(b: RigidBody3D) -> SeatDrive:
	return SandboxEntity.logic(b) as SeatDrive


func seat() -> SeatDrive:
	return seat_of(buggy)


func wheels_of(b: RigidBody3D) -> Array:
	var out: Array = []
	for w in Vehicle.wheels_of(b):
		out.append(w)
	return out


## Every rigid body that makes up a machine: the chassis (or weld root) and
## every wheel bolted to it.
func machine(b: RigidBody3D) -> Array:
	var out: Array = []
	if b == null or not is_instance_valid(b):
		return out
	var root := WeldLink.root_of(b)
	out.append(root if root != null else b)
	for w in Vehicle.wheels_of(b):
		if is_instance_valid(w) and w.body_a != null and is_instance_valid(w.body_a):
			out.append(w.body_a)
	return out


## MOVE THE WHOLE MACHINE BY ONE RIGID TRANSFORM — chassis and wheels together.
## Applying the SAME transform to every body leaves every relative pose
## untouched, so the four hinges are exactly as they were; moving the chassis
## alone would leave four wheels behind on joints that then tear it apart.
## (`contraption_cart.teleport()` is the same manoeuvre and the same argument.)
func park(b: RigidBody3D, to: Vector3, facing: Vector3, level: bool = true) -> void:
	for pass_i in 2:
		await _park_once(b, to, facing, level)
		if not level:
			return
		var got := Vehicle.forward_of(b)
		if got.length() < 0.01 or got.dot(facing.normalized()) > 0.9:
			return
		note("    (park: pass %d left %s facing %s, wanted %s — parking again)"
				% [pass_i, b.name, got, facing])
	# Two passes and still not pointing the right way is worth saying out loud
	# rather than silently driving a test the wrong way up a ramp.
	note("    (park: %s ended facing %s, wanted %s)"
			% [b.name, Vehicle.forward_of(b), facing])


func _park_once(b: RigidBody3D, to: Vector3, facing: Vector3,
		level: bool) -> void:
	var bodies := machine(b)
	if bodies.is_empty():
		return
	var chassis: RigidBody3D = bodies[0]
	for x in bodies:
		var rb := x as RigidBody3D
		rb.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		rb.freeze = true
	await frames(2)

	# LEVEL IT FIRST, AND THAT IS NOT COSMETIC. A test rig that moves a machine
	# to the next test site has to put it down ON ITS WHEELS; leaving whatever
	# attitude the last manoeuvre finished in makes every later measurement a
	# measurement of that instead. Measured, twice: the launch-ramp run ends with
	# the buggy CLEARING THE LIP at 6.6 m/s — `contraption_cart.gd`'s header
	# records the same jump landing a cart on its roof on six attempts out of
	# twelve — so the interior-ramp section that followed it parked an upside
	# down machine on a ramp and read **0.00 m travelled** twice in a row.
	var rot := Basis.IDENTITY
	if level:
		var up := chassis.global_basis.y
		var ax := up.cross(Vector3.UP)
		if ax.length() > 1e-4:
			rot = Basis(ax.normalized(), up.angle_to(Vector3.UP))
		elif up.dot(Vector3.UP) < 0.0:
			rot = Basis(chassis.global_basis.x.normalized(), PI)
	var f := Vehicle.forward_of(b)
	if f.length() < 0.01:
		f = -chassis.global_basis.z
	var lf := rot * f
	lf.y = 0.0
	if lf.length() < 1e-3:
		lf = Vector3.BACK
	lf = lf.normalized()
	rot = Basis(Vector3.UP, atan2(facing.x, facing.z) - atan2(lf.x, lf.z)) * rot

	var c := chassis.global_position
	var t := Transform3D(rot, to - rot * c)
	for x in bodies:
		var rb := x as RigidBody3D
		rb.linear_velocity = Vector3.ZERO
		rb.angular_velocity = Vector3.ZERO
		rb.global_transform = t * rb.global_transform
	await frames(2)
	for x in bodies:
		(x as RigidBody3D).freeze = false
	await frames(4)


## THE HEIGHT OF WHATEVER IS UNDER (x, z), by a real ray rather than by
## arithmetic on the map's constants. Every `park()` in these files needs
## "the surface + this machine's ride height", and the surfaces it needs it for
## are the grass, the plaza, a 12 degree ramp and the floor of a building whose
## first storey is 3.5 m over the ground — so `from_y` is a parameter and not a
## number: a ray started above a building's roof measures the roof.
func ground_at(x: float, z: float, from_y: float = 12.0) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z),
			Vector3(x, from_y - 80.0, z))
	q.exclude = [player.get_rid()]
	var hit := world.get_world_3d().direct_space_state.intersect_ray(q)
	return float((hit["position"] as Vector3).y) if not hit.is_empty() else 0.0


## One line describing where a machine is standing and how it is standing there.
## Every "it did not move" failure in this file so far has been a PLACEMENT
## failure, so the placement is reported before the manoeuvre rather than
## reconstructed from the result afterwards.
func stance(b: RigidBody3D) -> String:
	var root := WeldLink.root_of(b)
	if root == null or not is_instance_valid(root):
		return "(gone)"
	var lo := 1e9
	var hi := -1e9
	for w in Vehicle.wheels_of(b):
		var wb := w.body_a as RigidBody3D
		if wb == null or not is_instance_valid(wb):
			continue
		lo = minf(lo, wb.global_position.y - w.radius)
		hi = maxf(hi, wb.global_position.y - w.radius)
	return ("at %s, up %.3f, forward %s, %d wheels with treads between y=%.3f and "
			% [root.global_position, root.global_basis.y.dot(Vector3.UP),
			Vehicle.forward_of(b), Vehicle.wheels_of(b).size(), lo]
			+ "y=%.3f over ground at y=%.3f, %.3f m/s"
			% [hi, ground_at(root.global_position.x, root.global_position.z,
			root.global_position.y + 3.0), root.linear_velocity.length()])


## Weld a seat block onto the cart `_build_cart()` made, facing along it, and
## let the chassis go. Returns the seat.
##
## FACING ALONG THE CART, not across it: the seat block's sidecar has no
## `face_dir`, so `SeatDrive` defaults it to the prop's own +Z, and the deck's
## long axis is its X. Nothing depends on this being right — the seated view
## follows the machine's yaw as a delta — but a driver facing sideways is a
## silly picture.
func weld_seat_to_cart() -> RigidBody3D:
	cart_seat = await place_exact("prop_seat_block_plastic",
			Vector3(-0.35, DECK_Y + 0.0325 + 0.41, 0.0),
			Basis(Vector3.UP, deg_to_rad(90.0)))
	if not await pick_tool("Weld"):
		return null
	var before := constraints_of("weld")
	var ok := await click_prop(cart_seat, 4.2)
	ok = ok and await click_prop(cart_deck, 4.6)
	await frames(6)
	if constraints_of("weld") != before + 1:
		note("    (the seat weld did not take: %d -> %d)"
				% [before, constraints_of("weld")])
	await pick_tool("Grip Beam")
	if await aim_from_ring(cart_deck, 4.4):
		await tap(KEY_R)
	await frames(6)
	await settle([cart_deck], 6.0)
	return cart_seat


# =====================================================================
#  getting in
# =====================================================================
func interact() -> EntityInteract:
	for n in _tree.get_nodes_in_group(EntityInteract.GROUP):
		return n as EntityInteract
	return null


func press_use() -> void:
	await tap(KEY_E)
	await frames(4)


## What the crosshair is on, by the same ray `EntityInteract` casts.
func aim_body() -> PhysicsBody3D:
	var from: Vector3 = player.aim_origin()
	var q := PhysicsRayQueryParameters3D.create(from, from + player.aim_dir() * 6.0)
	q.exclude = [player.get_rid()]
	var hit := world.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return null
	var body := SandboxTool.body_of_collider(hit.get("collider"))
	return WeldLink.resolve_part(hit, body) as PhysicsBody3D


## STAND WHERE THE PROMPT COMES UP, and prove it did. The player is made
## intangible for the search for the reason `EntityScenario.walk_to()` records
## at length: choosing a viewpoint is a camera operation, and putting a solid
## capsule down 96 times next to a 345 kg machine will eventually shove it.
##
## `focus` is the world point to aim at — for a vehicle that is the SEAT, not
## the origin, because the origin of a machine with a hole through the middle of
## it is in the hole.
func walk_to(target: RigidBody3D, focus: Vector3, dist: float = 2.4) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var saved_layer := player.collision_layer
	var saved_mask := player.collision_mask
	player.collision_layer = 0
	player.collision_mask = 0
	player.set_physics_process(false)
	player.velocity = Vector3.ZERO
	var found := false
	for r in [dist, dist + 0.6, dist + 1.2, dist - 0.5]:
		if found:
			break
		for i in 16:
			var a := TAU * float(i) / 16.0
			player.velocity = Vector3.ZERO
			player.global_position = Vector3(focus.x + cos(a) * r, PLAZA + 0.05,
					focus.z + sin(a) * r)
			await frames(2)
			player.look_at_point(focus)
			await frames(3)
			if aim_body() == target:
				await frames(2)
				if aim_body() == target:
					found = true
					break
	player.collision_layer = saved_layer
	player.collision_mask = saved_mask
	player.set_physics_process(true)
	player.velocity = Vector3.ZERO
	await frames(3)
	return found and aim_body() == target


## Where the seat surface is in the world, from the sidecar the seating code
## reads — so a test that aims at "the seat" and the code that puts you on it
## can never be looking at two different places.
func seat_point(b: RigidBody3D) -> Vector3:
	var m := ToolEntity.meta(String(b.get_meta("entity_id", "")))
	if m.is_empty():
		m = Props.prop_meta(String(b.get_meta("prop_id", "")))
	var a: Variant = m.get("seat_at", null)
	var local := Vector3.ZERO
	if a is Array and (a as Array).size() == 3:
		var v: Array = a
		local = Vector3(float(v[0]), float(v[1]), float(v[2]))
	elif b.has_meta("prop_meta"):
		local = SeatDrive._v(SeatDrive._cushion_top(b.get_meta("prop_meta")), Vector3.ZERO)
	return b.global_transform * local


## Walk up to a machine and get in. Returns true only if the game really seated
## the player.
func get_in(b: RigidBody3D) -> bool:
	if not await walk_to(b, seat_point(b) + Vector3.UP * 0.05):
		note("    (get_in: no viewpoint put the crosshair on %s)" % b.name)
		return false
	await frames(3)
	await press_use()
	var s := seat_of(b)
	return s != null and s.occupied()


## Get into a SEAT that is not itself the machine — a seat block welded onto a
## cart. The focus is the seat's own cushion and the stand-off is closer,
## because a 0.5 m seat in the middle of a 1.8 m deck is a smaller target than a
## whole vehicle.
func get_in_seat(seat_body: RigidBody3D) -> bool:
	if not await walk_to(seat_body, seat_point(seat_body) + Vector3.UP * 0.05, 2.2):
		note("    (get_in_seat: no viewpoint put the crosshair on %s)"
				% seat_body.name)
		return false
	await frames(3)
	await press_use()
	var s := SandboxEntity.logic(seat_body) as SeatDrive
	return s != null and s.occupied()


func get_out() -> void:
	await press_use()
	await frames(6)


# =====================================================================
#  driving
# =====================================================================
## Hold a set of keys for `seconds` while sampling the machine.
## Returns {dist, flat, delta, speed, peak, yaw, tilt, y_lo, y_hi, path}.
func drive(b: RigidBody3D, keys: Array, seconds: float) -> Dictionary:
	var root := WeldLink.root_of(b)
	if root == null:
		root = b
	var p0 := root.global_position
	var f0 := Vehicle.forward_of(b)
	var peak := 0.0
	var tilt := 0.0
	var y_lo := 1e9
	var y_hi := -1e9
	var yaw_total := 0.0
	var yaw_prev := atan2(f0.x, f0.z)
	var up0 := root.global_basis.y
	var path: Array = []
	for k in keys:
		await key(int(k) as Key, true)
	var n := int(seconds * 60.0)
	for i in n:
		await _tree.physics_frame
		if not is_instance_valid(root):
			break
		peak = maxf(peak, root.linear_velocity.length())
		tilt = maxf(tilt, rad_to_deg(root.global_basis.y.angle_to(up0)))
		y_lo = minf(y_lo, root.global_position.y)
		y_hi = maxf(y_hi, root.global_position.y)
		var f := Vehicle.forward_of(b)
		if f.length() > 0.01:
			var yn := atan2(f.x, f.z)
			yaw_total += wrapf(yn - yaw_prev, -PI, PI)
			yaw_prev = yn
		if i % 6 == 0:
			path.append(root.global_position)
	for k in keys:
		await key(int(k) as Key, false)
	await frames(2)
	var d := root.global_position - p0
	return {"dist": d.length(), "flat": Vector2(d.x, d.z).length(), "delta": d,
			"speed": d.length() / seconds, "peak": peak, "tilt": tilt,
			"y_lo": y_lo, "y_hi": y_hi, "path": path,
			"yaw": rad_to_deg(yaw_total), "yaw_abs": rad_to_deg(absf(yaw_total)),
			"end_speed": root.linear_velocity.length() if is_instance_valid(root) else 0.0}


## THE RADIUS OF THE CIRCLE A TURN ACTUALLY DREW, from the sampled path rather
## than from the steering numbers. Fitted the honest way: the circle through the
## first, middle and last sample. A straight line comes back as a huge number,
## which is the correct answer for "how tight did it turn".
static func turn_radius(path: Array) -> float:
	if path.size() < 3:
		return INF
	var a: Vector3 = path[0]
	var b: Vector3 = path[path.size() / 2]
	var c: Vector3 = path[path.size() - 1]
	var ax := a.x
	var ay := a.z
	var bx := b.x
	var by := b.z
	var cx := c.x
	var cy := c.z
	var d := 2.0 * (ax * (by - cy) + bx * (cy - ay) + cx * (ay - by))
	if absf(d) < 1e-6:
		return INF
	var ux := ((ax * ax + ay * ay) * (by - cy) + (bx * bx + by * by) * (cy - ay)
			+ (cx * cx + cy * cy) * (ay - by)) / d
	var uy := ((ax * ax + ay * ay) * (cx - bx) + (bx * bx + by * by) * (ax - cx)
			+ (cx * cx + cy * cy) * (bx - ax)) / d
	return Vector2(ax - ux, ay - uy).length()


## Bring a machine to a halt and say how long it took to stop itself.
func coast_to_rest(b: RigidBody3D, timeout: float = 8.0) -> float:
	var root := WeldLink.root_of(b)
	if root == null:
		root = b
	var t := 0.0
	while t < timeout:
		await _tree.physics_frame
		t += 1.0 / 60.0
		if not is_instance_valid(root):
			return t
		if root.linear_velocity.length() < 0.15:
			return t
	return t


# =====================================================================
#  the cart, built with the game's own tools
# =====================================================================
func _build_cart() -> bool:
	var rail_l := await place_exact("prop_girder_metal_short",
			Vector3(0.0, RAIL_Y, -RAIL_Z))
	var rail_r := await place_exact("prop_girder_metal_short",
			Vector3(0.0, RAIL_Y, RAIL_Z))
	cart_deck = await place_exact("prop_chassis_plate_metal",
			Vector3(0.0, DECK_Y, 0.0))
	await frames(4)
	if not await pick_tool("Weld"):
		return false
	for rail in [rail_l, rail_r]:
		if not await click_prop(cart_deck, 4.2):
			return false
		if not await click_prop(rail, 4.2):
			return false
		await frames(4)
	if constraints_of("weld") != 2:
		note("    (the cart build made %d welds, wanted 2)" % constraints_of("weld"))
		return false
	if not await pick_tool("Wheel"):
		return false
	if not await _wheel(rail_l, Vector3.FORWARD, WHEEL_X):
		return false
	if not await _wheel(rail_l, Vector3.FORWARD, -WHEEL_X):
		return false
	await scroll(true, 2)
	await frames(2)
	if not await _wheel(rail_r, Vector3.BACK, -WHEEL_X):
		return false
	if not await _wheel(rail_r, Vector3.BACK, WHEEL_X):
		return false
	var ws := links_of(WheelLink.KIND)
	check("the cart is built: 2 welds, 4 wheels, all placed with real clicks",
			ws.size() == 4 and constraints_of("weld") == 2,
			"%d wheels, %d welds" % [ws.size(), constraints_of("weld")])
	return ws.size() == 4


## Freeze a chassis part on the frame it is spawned — `contraption_cart.gd`'s
## `place_exact()` and its argument: two rendered frames of gravity is 8 mm of
## sag and an assembly built 8 mm out of square.
func place_exact(id: String, at: Vector3,
		basis: Basis = Basis.IDENTITY) -> RigidBody3D:
	var b := Props.spawn(id, Transform3D(basis, at))
	b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	b.freeze = true
	b.set_meta("gripbeam_frozen", true)
	await frames(2)
	b.global_transform = Transform3D(basis, at)
	await frames(2)
	return b


func _wheel(rail: RigidBody3D, face: Vector3, along: float) -> bool:
	var before := links_of(WheelLink.KIND).size()
	var hit := await aim_face(rail, face, RAIL_Y, along)
	if hit.is_empty():
		note("    (wheel placement: no viewpoint put the crosshair on that face)")
		return false
	await click(MOUSE_BUTTON_LEFT)
	await frames(6)
	return links_of(WheelLink.KIND).size() == before + 1
