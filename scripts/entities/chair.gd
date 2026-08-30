extends Node
class_name EntityChair

## THE CHAIR YOU CAN ACTUALLY SIT IN, and get out of again.
##
## Press E at it and you are on it: the player stops walking and rides the seat,
## wherever the chair goes. Press E, SPACE or ESCAPE and you stand up beside it.
##
## HOW IT SEATS SOMEBODY WITHOUT TOUCHING player.gd, which belongs to the camera
## wave. Three things happen and they undo cleanly:
##
##  1. `set_physics_process(false)` — the controller stops running, so gravity,
##     friction and the step-up logic all stop having opinions about where the
##     player is. Look still works: that lives in `_unhandled_input`, and a
##     player who cannot look around while sitting down is a player in a box.
##  2. The capsule's `collision_layer` and `collision_mask` go to 0 for the
##     duration. A seated player's capsule hangs half a metre through the seat
##     (the eye has to end up at sitting height, and the capsule's origin is at
##     the feet), and a solid body buried in the chair would fight the chair's
##     own collider forever. Restored exactly on the way out.
##  3. `_process` copies the seat's transform onto the player every frame, so
##     the chair can be shoved, welded to a cart or blown up with you on it and
##     you go with it. That is the whole reason a chair is worth having in a
##     physics sandbox.
##
## GETTING OUT IS NOT OPTIONAL, it is not a guess, and IT MUST NOT THROW THE
## CHAIR. `dismount` in the sidecar is authored in Blender beside the seat; the
## exit point is swept for anything solid — the chair very much included — before
## you are put there, and if a chair wedged in a corner leaves nowhere clear the
## fallback is still a point OUTSIDE it rather than its own origin. The player
## and the chair also hold a collision exception for the length of the sit, which
## is what actually stops the dismount from launching it; see `_make_solid_again`
## and the wave note in NOTES.md for the measurement that made that necessary.
##
## =====================================================================
##  THE MACHINE YOU ARE RIDING, AND WHAT IT IS TRAVELLING AT
## =====================================================================
## `ride_bodies()` and `seat_velocity()` exist because something outside this
## file has to be able to ask "what am I sitting on, and how fast is it going".
## `PlayerImpact` asks both on every blow: a prop that IS the machine is not a
## prop that has hit you, and a prop that is merely keeping station with the
## machine has not hit you either. Before that reading existed, an aeroplane's
## own 125 kg weld root at 40 m/s read as a 5,000 kg*m/s assault on its pilot
## against a 55 kg*m/s bar, sixteen times in one test section.
##
## Both are answered from the WELD GRAPH and the CONSTRAINT graph rather than
## from a list: the machine is `WeldLink.root_of(the seat)` plus everything one
## constraint hop away from that root, which is how a wheel, a wing panel, a
## hinged tailgate and a roped trailer are all "the thing I am riding" without
## this file knowing what any of them are.
##
## =====================================================================
##  AND IF THE RIDER IS KNOCKED OUT WHILE SITTING DOWN — `eject()`
## =====================================================================
## `seated AND down` used to be a state nothing had a story for: the player went
## limp while `EntityInteract.seated_in` still pointed here, so this file went on
## `_ride()`-ing a capsule that `PlayerImpact._run_down()` was simultaneously
## pinning under a pelvis, and the machine dragged eleven ragdoll limbs along the
## concrete. The story is now THROWN CLEAR — the same swept dismount an ordinary
## GET UP uses, plus the machine's own velocity and a pop up and away, so you
## leave the seat tumbling and the machine drives off without you.

signal sat(who: Node)
signal stood(who: Node)

var _body: RigidBody3D
var _rider: Player = null
var _seat := Vector3(0.0, 0.35, 0.0)
var _dismount := Vector3(0.75, -0.45, 0.3)
var _face := Vector3(0.0, 0.0, 1.0)
var _saved_layer := 0
var _saved_mask := 0

## Which ring position the last dismount used, for a scenario to report. A chair
## that throws itself across the yard on standing up is a bug that shows up as
## "the next test could not aim at the chair", so the exit deserves a witness.
var last_exit := ""

## The eye sits this far above the seat surface. A seated adult's eye is about
## 0.75 m above the seat; the player's origin is at the FEET and the camera is
## Player.EYE_HEIGHT above that, so the origin goes below the seat by the
## difference. Nothing here is a magic number: both halves are measured.
const EYE_ABOVE_SEAT := 0.75

## THROWN CLEAR (see the header). Up and away from the seat, ON TOP of whatever
## the machine was already doing. 3.0 m/s of lift is a 0.46 m hop at the yard's
## gravity — enough to clear the seat back you were sitting against and nowhere
## near enough to be a launch — and 2.5 m/s outward covers the machine's own
## half-width in the fifth of a second before the limbs start falling.
const EJECT_UP := 3.0
const EJECT_OUT := 2.5
## How fast the body tumbles as it leaves, about the axis across the throw. A
## body that leaves a moving seat with no spin at all looks like a mannequin
## being placed beside the vehicle rather than a driver being bucked out of it.
const EJECT_SPIN := 5.0


func _ready() -> void:
	_body = get_parent() as RigidBody3D
	var m := ToolEntity.meta(String(_body.get_meta("entity_id", "ent_chair")))
	_seat = _v(m.get("seat_at", [0.0, 0.35, 0.0]), _seat)
	_dismount = _v(m.get("dismount", [0.75, -0.45, 0.3]), _dismount)
	_face = _v(m.get("face_dir", [0.0, 0.0, 1.0]), _face)
	set_process(false)


func _exit_tree() -> void:
	if _rider != null:
		_release()


func prompt() -> String:
	return "GET UP" if _rider != null else "SIT"


func use(who: Node = null) -> void:
	if _rider != null:
		_release()
	elif who is Player:
		_seat_player(who as Player)


func occupied() -> bool:
	return _rider != null and is_instance_valid(_rider)


func rider() -> Player:
	return _rider


## The body this seat is bolted to. Public because `PlayerImpact` has to be able
## to tell the machine it is riding from a crate that has been thrown at it.
func body() -> RigidBody3D:
	return _body


## EVERY BODY THAT IS PART OF THE MACHINE THIS SEAT IS ON.
##
## The seat itself, the weld root it belongs to (a welded member has no collider
## of its own — see `WeldLink._absorb` — so the root is what an `Area3D` actually
## sees), and everything one constraint hop from that root: the wheels, the wing
## panels, a hinged flap, a roped trailer. One hop is deliberate and is the
## honest cost line: a machine towing a machine towing a crate is not walked to
## the end.
func ride_bodies() -> Array[RigidBody3D]:
	var out: Array[RigidBody3D] = []
	if _body == null or not is_instance_valid(_body) or not _body.is_inside_tree():
		return out
	var root := WeldLink.root_of(_body)
	out.append(_body)
	if root != null and root != _body:
		out.append(root)
	if root == null:
		return out
	for c in ToolConstraint.all(_body.get_tree()):
		var link := c as ToolConstraint
		if link == null or not is_instance_valid(link):
			continue
		var ra := WeldLink.root_of(link.body_a)
		var rb := WeldLink.root_of(link.body_b)
		var other: RigidBody3D = null
		if ra == root and rb != null and rb != root:
			other = rb
		elif rb == root and ra != null and ra != root:
			other = ra
		if other != null and not out.has(other):
			out.append(other)
	return out


## HOW FAST THE SEAT ITSELF IS TRAVELLING, at the seat point rather than at the
## machine's centre of mass. The difference is not a rounding error: a 345 kg
## buggy pivoting on the spot has a centre-of-mass velocity of nearly nothing
## while the seat a metre out from it is doing 3 m/s, and a blow is read as a
## CLOSING speed against this.
func seat_velocity() -> Vector3:
	if _body == null or not is_instance_valid(_body):
		return Vector3.ZERO
	var root := WeldLink.root_of(_body)
	if root == null or not is_instance_valid(root):
		return Vector3.ZERO
	var arm := (_body.global_transform * _seat) - root.global_position
	return root.linear_velocity + root.angular_velocity.cross(arm)


## THE VELOCITY OF THE MACHINE, AT ITS CENTRE — NOT of the seat point.
##
## `seat_velocity()` above is the seat POINT (`v_com + w x r`), and that is the
## right frame for reading a CLOSING SPEED: a crate keeping station beside your
## aeroplane is doing nothing to you, and the same crate standing still while
## you fly into it is doing forty metres a second to you.
##
## It is the WRONG frame for "did this machine just hit something", and the
## difference is rotation. A seat a metre out from the centre of a machine
## turning at 10 rad/s has a velocity VECTOR that swings through 10 m/s while
## the machine's centre is not accelerating at all — so an aeroplane in a spin,
## or a buggy pivoting on the spot, reads as an impact it never had. That is
## the same argument `PlayerImpact`'s header already makes for excluding the
## machine you are riding by IDENTITY, one derivative along.
##
## An impact decelerates the whole machine. A turn does not. So the fall watch
## reads this and the blow reading reads `seat_velocity()`, and neither is a
## compromise between the two.
func machine_velocity() -> Vector3:
	if _body == null or not is_instance_valid(_body):
		return Vector3.ZERO
	var root := WeldLink.root_of(_body)
	if root == null or not is_instance_valid(root):
		return Vector3.ZERO
	return root.linear_velocity


## IS THE MACHINE THIS SEAT IS ON BEING HELD STILL RATHER THAN SIMULATED?
##
## `RigidBody3D.freeze` — the Grip Beam's freeze, a loader putting a saved world
## back, a scenario resetting a machine to the runway. A frozen body's
## `linear_velocity` field holds whatever it held on the frame it was frozen, so
## for as long as this is true the honest answer to "how fast is this seat
## going" is not a number at all, and anything computed from one is arithmetic
## on a stale sample.
##
## `PlayerImpact._watch_fall()` is the caller and the reason: its ring is a
## trajectory, and a body somebody has taken out of the simulation has no
## trajectory. Freezing your own aeroplane in mid-air while you are strapped
## into it is not a crash, and before this it read as 45.8 m/s of one.
func seat_static() -> bool:
	if _body == null or not is_instance_valid(_body):
		return true
	var root := WeldLink.root_of(_body)
	if root == null or not is_instance_valid(root):
		return true
	return root.freeze


## THROWN CLEAR OF THE SEAT — see the header. `PlayerImpact.knock_down()` calls
## this the instant before it hands the body to the ragdoll, and the velocity
## returned is what the eleven limbs are thrown with.
##
## It is `_release()`'s dismount with two differences and no third: the capsule
## gets its collision layer back SYNCHRONOUSLY (the caller is about to zero it
## for the duration of the knockdown, and a layer restored a frame later would be
## restored on top of that), and you leave with the machine's velocity plus a pop
## instead of standing still. Everything that makes an ordinary dismount safe —
## the swept exit point, the collision exception held until the capsule is
## provably clear, the `stood` signal that parks a `SeatDrive`'s throttle — is
## the same call it always was.
func eject() -> Vector3:
	var p := _rider
	if p == null or not is_instance_valid(p) or _body == null \
			or not is_instance_valid(_body):
		return Vector3.ZERO
	var v := seat_velocity()
	_rider = null
	set_process(false)
	EntityInteract.seated_in = null
	var at := _exit_point(p)
	var out := at - _body.global_position
	out.y = 0.0
	out = out.normalized() if out.length() > 0.01 else Vector3.UP
	p.global_position = at
	p.collision_layer = _saved_layer
	p.collision_mask = _saved_mask
	p.velocity = v + out * EJECT_OUT + Vector3.UP * EJECT_UP
	p.set_physics_process(true)
	last_exit += " (THROWN CLEAR at %.2f m/s, the seat was doing %.2f)" \
			% [p.velocity.length(), v.length()]
	_drop_exception_when_clear(p)
	stood.emit(p)
	return p.velocity


## The spin a thrown body leaves with: a forward tumble about the axis across
## the throw, so it rolls the way it is going.
func eject_spin(v: Vector3) -> Vector3:
	var flat := Vector3(v.x, 0.0, v.z)
	if flat.length() < 0.05:
		return Vector3.ZERO
	return Vector3.UP.cross(flat.normalized()) * EJECT_SPIN


# =====================================================================
func _seat_player(p: Player) -> void:
	if EntityInteract.seated_in != null:
		return
	_rider = p
	_saved_layer = p.collision_layer
	_saved_mask = p.collision_mask
	p.velocity = Vector3.ZERO
	p.collision_layer = 0
	p.collision_mask = 0
	p.set_physics_process(false)
	# AND THE TWO OF THEM ARE EXCUSED FROM EACH OTHER FOR THE WHOLE SIT. Zeroing
	# the layer already hides the buried capsule from the solver, but the moment
	# it comes back is a moment when the engine has a brand new pair to think
	# about and one of the two has just teleported — measured, that single frame
	# was worth 24 m/s to a 20 kg chair, launched straight up, with the player
	# demonstrably a metre and a half away and not touching it. An explicit
	# exception makes the question unaskable instead of arguing about the answer,
	# and it is lifted below as soon as the player is provably clear of the chair.
	p.add_collision_exception_with(_body)
	EntityInteract.seated_in = self
	# THE COCKPIT HUD, MADE ON DEMAND EXACTLY LIKE THE INTERACT PROMPT. A seated
	# player must not be left holding a Grip Beam across the lower right of a
	# windscreen with a hint line about grabbing crates; `VehicleHud` stows the
	# tool belt and draws what the machine's own controls do. It watches
	# `EntityInteract.seated_in`, so this one line is the whole integration and
	# `_release()` needs no counterpart.
	VehicleHud.ensure(self)
	set_process(true)
	_ride()
	# Face the way the chair does, but leave the pitch alone: a player who was
	# looking at the chair to press E is looking down, and snapping their head
	# level is a jolt nobody asked for.
	var f := _body.global_basis * _face
	p.set_look(atan2(-f.x, -f.z), p.pitch)
	sat.emit(p)


func _release() -> void:
	var p := _rider
	_rider = null
	set_process(false)
	EntityInteract.seated_in = null
	if p == null or not is_instance_valid(p):
		return
	# MOVED FIRST, MADE SOLID A PHYSICS FRAME LATER. A seated player's capsule is
	# buried in the chair — the eye has to reach sitting height and the origin is
	# at the feet — and handing that capsule its collision layer back in the same
	# breath as the teleport gives the solver one step in which a player and a
	# chair occupy the same cubic metre. It resolves that the only way it can:
	# measured, a 20 kg chair left at 32 m/s, on its side, and was ninety metres
	# up the yard by the end of the test. The teleport is an idle-frame edit and
	# the solver runs on the physics frame, so waiting for one puts the capsule
	# somewhere legal BEFORE anything can push against it.
	var was := p.global_position
	var at := _exit_point(p)
	p.global_position = at
	p.velocity = Vector3.ZERO
	p.set_physics_process(true)
	last_exit += " (from %.2f,%.2f,%.2f to %.2f,%.2f,%.2f, %.2f m from the chair)" % [
			was.x, was.y, was.z, at.x, at.y, at.z,
			Vector2(at.x - _body.global_position.x,
					at.z - _body.global_position.z).length()]
	_make_solid_again(p, _saved_layer, _saved_mask)
	stood.emit(p)


func _make_solid_again(p: Player, layer: int, mask: int) -> void:
	await get_tree().physics_frame
	if not is_instance_valid(p):
		return
	p.collision_layer = layer
	p.collision_mask = mask
	await _drop_exception_when_clear(p)


## ...and the exception comes off only once the capsule and the chair are
## demonstrably not sharing any space. A second is far longer than a dismount
## needs and short enough that a player cannot walk somewhere and notice they
## can stand inside the chair they just left. Split out of `_make_solid_again`
## unchanged so `eject()` — which hands the layer back synchronously — holds the
## exception for exactly as long as an ordinary dismount does.
func _drop_exception_when_clear(p: Player) -> void:
	for i in 60:
		await get_tree().physics_frame
		if not is_instance_valid(p) or not is_instance_valid(_body):
			return
		if not _capsule_touches_chair(p):
			break
	if is_instance_valid(p) and is_instance_valid(_body):
		p.remove_collision_exception_with(_body)


func _capsule_touches_chair(p: Player) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = Player.CAPSULE_RADIUS + 0.02
	shape.height = Player.CAPSULE_HEIGHT
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY,
			p.global_position + Vector3.UP * (Player.CAPSULE_HEIGHT * 0.5))
	q.exclude = [p.get_rid()]
	for hit in _body.get_world_3d().direct_space_state.intersect_shape(q, 8):
		if hit.get("collider") == _body:
			return true
	return false


func _process(_delta: float) -> void:
	if _rider == null or not is_instance_valid(_rider) or not is_instance_valid(_body):
		_release()
		return
	_ride()


func _ride() -> void:
	var seat_world: Vector3 = _body.global_transform * _seat
	_rider.velocity = Vector3.ZERO
	_rider.global_position = seat_world \
			+ Vector3.UP * (EYE_ABOVE_SEAT - Player.EYE_HEIGHT)


## Somewhere clear beside the chair, checked rather than assumed.
##
## THE CHAIR IS NOT EXCLUDED FROM THE SWEEP ANY MORE, AND THAT WAS A REAL BUG.
## The first version tested a sphere at the dismount offset with both the player
## AND the chair excluded, which meant "is this spot clear?" was asked of a spot
## that could be half inside the chair's own backrest — and it was: measured, the
## player materialised solid inside the chair, the solver ejected the two of
## them, and standing up punted a 20 kg chair across the yard on its side at
## about 7 m/s. Getting out of a chair must not throw the chair.
##
## The probe is also the player's actual CAPSULE rather than a sphere at its
## waist (a sphere never saw the backrest at all), trimmed 3 cm in radius and
## lifted 5 cm off the floor so that merely STANDING on the plaza is not itself
## read as an obstruction, and the ring is walked at three distances so a chair
## in a corner still has somewhere to put you.
##
## AND IT IS BUILT IN WORLD SPACE, NOT IN THE CHAIR'S. `_dismount` is authored in
## Blender as "0.75 m to the chair's right, 0.45 m down" — which is only "beside
## the chair" while the chair is upright. Run the same offset through the basis
## of a chair lying on its side and it points into the floor or through the seat,
## which is exactly the state the chair reaches after one bad dismount, so the
## next dismount is worse and the thing rockets off the map. So the DIRECTION is
## taken from the chair's yaw alone, the DISTANCE is floored at the chair's own
## footprint plus a player's radius, and the HEIGHT is whatever the ground under
## that spot actually is.
func _exit_point(p: Player) -> Vector3:
	var space := _body.get_world_3d().direct_space_state
	var shape := CapsuleShape3D.new()
	shape.radius = Player.CAPSULE_RADIUS - 0.03
	shape.height = Player.CAPSULE_HEIGHT - 0.10

	var b := _body.global_basis
	var fwd := Vector3(b.z.x, 0.0, b.z.z)
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.BACK
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var flat := right * _dismount.x + fwd * _dismount.z
	var dir := flat.normalized() if flat.length() > 0.01 else right
	# HALF A METRE OF AIR, not a hair's breadth. The probe below is honest but it
	# is a snapshot: measured, a player put down with 0.20 m of clearance drifted
	# 0.27 m in the three frames it took the controller to settle onto the floor,
	# grazed the chair, and the solver threw a 20 kg chair at 16 m/s. Standing up
	# has to leave a gap that survives the settle, not one that only holds in the
	# frame the query was made.
	var clear_of := _footprint() + Player.CAPSULE_RADIUS + 0.55
	var fallback := _stand_at(space, _body.global_position + dir * (clear_of * 1.8), p)
	last_exit = "nothing clear"
	for out in [1.0, 1.5, 2.1]:
		var d := maxf(flat.length(), clear_of) * float(out)
		for turn in [0.0, 90.0, 180.0, 270.0]:
			var at := _stand_at(space,
					_body.global_position
					+ (Basis(Vector3.UP, deg_to_rad(turn)) * dir) * d, p)
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = shape
			q.transform = Transform3D(Basis.IDENTITY,
					at + Vector3.UP * (Player.CAPSULE_HEIGHT * 0.5 + 0.05))
			q.exclude = [p.get_rid()]
			if space.intersect_shape(q, 1).is_empty():
				last_exit = "clear %.2f m out, bearing %.0f" % [d, turn]
				return at
	# Nowhere is clear — a chair wedged in a corner. The fallback is still well
	# OUTSIDE the chair, which the chair's own origin (the first version's
	# fallback) emphatically was not: being pushed out of a wall costs the player
	# a shove, being put inside the chair costs the chair.
	return fallback


## The chair's own half-diagonal on the floor, from its sidecar.
func _footprint() -> float:
	var m := ToolEntity.meta(String(_body.get_meta("entity_id", "ent_chair")))
	var s: Variant = m.get("size", null)
	if s is Array and (s as Array).size() == 3:
		var a: Array = s
		return 0.5 * Vector2(float(a[0]), float(a[2])).length()
	return 0.35


## `at` with its height replaced by whatever the player would be standing on
## there. The chair is excluded: its seat is not a floor to be dropped onto.
func _stand_at(space: PhysicsDirectSpaceState3D, at: Vector3, p: Player) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(
			at + Vector3.UP * 2.5, at - Vector3.UP * 3.0)
	q.exclude = [p.get_rid(), _body.get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return at
	return hit["position"] as Vector3


static func _v(a: Variant, fallback: Vector3) -> Vector3:
	if a is Array and (a as Array).size() == 3:
		var arr: Array = a
		return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return fallback
