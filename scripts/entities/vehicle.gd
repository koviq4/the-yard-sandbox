extends RefCounted
class_name Vehicle

## THE FACTORY THAT PUTS THE WHEELS ON A SPAWNABLE VEHICLE.
##
## A vehicle in this game is not a special kind of object. It is:
##
##     one ToolEntity chassis  (group `prop`, honest mass, real colliders)
##   + four ToolEntity wheels  (the SAME `tool_wheel` the Wheel tool bolts on)
##   + four WheelLinks         (the SAME hinge + motor, the same number keys)
##   + one `logic` node        (`SeatDrive`, which is the chair plus a throttle)
##
## Every one of those five already exists and every one of them is already
## first-class in undo, cleanup, save/load, the C menu, the colour tool and the
## Duplicator. That is the entire design and it is why this file is short: a
## vehicle that needed new save code or new undo code would be a vehicle that
## was bolted on beside the sandbox instead of made out of it.
##
## WHERE THE WHEELS GO IS THE MESH'S BUSINESS, NOT THIS FILE'S. The Blender
## script publishes `axles` (four points in Godot axes, relative to the body's
## own origin, already standing off the rail face by the wheel's half-width plus
## the placement clearance) and `axle_normals` (which way is outboard at each).
## Moving a wheel is an edit to `tools/blender/vehicle_buggy.py` and a re-run,
## with no matching edit here — the same discipline `PlaceTool.half_x()` uses to
## read a thruster's length out of its sidecar.
##
## WHY `fit_wheels()` IS CALLED FROM THE FACTORY AND NOWHERE ELSE. A vehicle
## arrives in the world three ways and only ONE of them wants wheels built from
## the sidecar:
##
##   * spawned from the Q menu / `SandboxEntity.spawn()` -> yes, build them;
##   * restored from a save slot or an undone removal -> NO. The wheels are
##     ordinary props in the file and their links are ordinary links; the
##     serialiser rebuilds both, with whatever torque, speed and bind keys the
##     player had set. Building a second set here would double them.
##   * pasted by the Duplicator -> NO, for exactly the same reason: a paste is
##     a restore of a captured graph.
##
## The restore path goes through `ToolEntity.spawn()` and never through
## `SandboxEntity.spawn()`, which is the seam that makes that distinction free.

## Which entities are vehicles, i.e. arrive with their own wheels. Read off the
## sidecar rather than listed here, so a second vehicle asset needs no edit.
static func is_vehicle(id: String) -> bool:
	var m := ToolEntity.meta(id)
	var a: Variant = m.get("axles", null)
	return a is Array and not (a as Array).is_empty()


## A VEHICLE'S OWN TOP SPEED, and why it is not `WheelLink.SPEED_DEFAULT`.
##
## The Wheel tool's 16 rad/s (4.8 m/s) is the right default for a wheel you bolt
## onto a crate: it is the speed a hand-built cart should potter about at, and
## `tool_defaults` holds it against three other tools. A machine you SIT IN and
## drive across a 300 m map is a different object, and 4.8 m/s is a long walk.
##
## 22 rad/s = 6.60 m/s, swept in `vehicle_tune.gd` on this machine:
##
##     top speed      4 s from rest   peak      brakes on S in
##     16 rad/s          17.14 m     4.74 m/s   0.85 s / 2.13 m
##     22 rad/s          22.54 m     6.52 m/s   1.18 s / 3.94 m
##
## THE TORQUE IS LEFT AT THE TOOL'S 200 N*m, and that is a budget decision, not
## laziness. 260 bought 3% more distance and a 10% shorter stop, and it puts
## 4 x 260/0.30 = 3,467 N at the contact patches against this machine's
## 4 x 1.012 x 844 = 3,418 N of grip — a drive/traction ratio of **1.01**,
## outside the 0.60..1.00 band `tool_defaults` A4 holds the tool to and on the
## wrong side of the line `wheel_link.gd`'s anti-jitter argument draws. At 200 it
## is 0.78. Speed is free; torque past the traction limit is chatter.
const SPEED_DEFAULT := 22.0

## Bolt one `tool_wheel` at every point the chassis's sidecar publishes.
##
## Returns the WheelLinks it made, in sidecar order. Idempotent: a chassis that
## already has wheels on it is left alone, so calling this twice — or on a body
## a save file has just rebuilt with its wheels in place — cannot double them.
static func fit_wheels(chassis: RigidBody3D,
		torque: float = WheelLink.TORQUE_DEFAULT,
		speed: float = SPEED_DEFAULT) -> Array[WheelLink]:
	var out: Array[WheelLink] = []
	if chassis == null or not is_instance_valid(chassis) or not chassis.is_inside_tree():
		return out
	for c in ToolConstraint.for_body(chassis):
		if (c as ToolConstraint).kind == WheelLink.KIND:
			return out                      # already has them; see the header
	var id := ToolEntity.id_of(chassis)
	var m := ToolEntity.meta(id)
	var pts: Array = m.get("axles", [])
	var ns: Array = m.get("axle_normals", [])
	if pts.is_empty():
		return out
	var host: Node = chassis.get_parent()
	for i in pts.size():
		var p := _v3(pts[i])
		var n := _v3(ns[i]) if i < ns.size() else Vector3.RIGHT
		var xf := chassis.global_transform * Transform3D(mount_basis(n), p)
		var wheel := ToolEntity.spawn("tool_wheel", xf, host)
		if wheel == null:
			continue
		var link := WheelLink.bolt(wheel, chassis, chassis, 1, torque, speed,
				false, 2)
		if link == null:
			wheel.queue_free()
			continue
		out.append(link)
	_assign_sides(chassis, out)
	return out


## THE TWO SIDES GET THE TWO PAIRS OF KEYS THE CART USES: the driver's left on
## 1 (reverse 2), the driver's right on 3 (reverse 4). So a vehicle nobody is
## sitting in is driven from outside exactly like a cart you built yourself —
## `1 + 3` forward, `2 + 4` back, `1 + 4` to spin it on the spot — and the
## binding panel shows all four rows the moment it is spawned.
##
## Which side is which is DERIVED, never indexed: see `SeatDrive`'s header for
## the derivation that `+axle` is the driver's left.
static func _assign_sides(chassis: RigidBody3D, links: Array[WheelLink]) -> void:
	for l in links:
		if not is_instance_valid(l) or l.body_a == null:
			continue
		var side := ((l.body_a as Node3D).global_position
				- chassis.global_position).dot(l.world_axle())
		if side >= 0.0:
			l.set_slot(1, 2)
		else:
			l.set_slot(3, 4)


## A basis whose X is `normal` with its roll about that axis pinned to world up.
## The same rule and the same reason as `PlaceTool.place_basis()` — a placement
## whose roll depended on which way somebody was facing would give two wheels on
## one axle colliders thirty degrees apart — written out here rather than
## imported so this file does not reach into the tool belt.
static func mount_basis(normal: Vector3) -> Basis:
	var x := normal.normalized()
	if x.length_squared() < 0.5:
		x = Vector3.RIGHT
	var up := Vector3.UP
	if absf(x.dot(up)) > 0.98:
		up = Vector3.FORWARD
	var z := x.cross(up).normalized()
	var y := z.cross(x).normalized()
	return Basis(x, y, z)


## How far a vehicle's ORIGIN sits above the ground it is standing on. Not
## `half_height`: the export convention centres the origin on the MESH bounding
## box and the wheels hang below the mesh, so a vehicle dropped at
## `half_height` arrives with its tyres a wheel's radius underground.
static func ride_height(id: String) -> float:
	return ToolEntity.num(id, "ride_height", ToolEntity.num(id, "half_height", 0.5))


static func _v3(a: Variant) -> Vector3:
	if a is Array and (a as Array).size() == 3:
		var v: Array = a
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return Vector3.ZERO


# =====================================================================
#  readouts
# =====================================================================
## Every WheelLink bolted to `chassis` (or to whatever it is welded to).
static func wheels_of(chassis: RigidBody3D) -> Array[WheelLink]:
	var out: Array[WheelLink] = []
	if chassis == null or not is_instance_valid(chassis) or not chassis.is_inside_tree():
		return out
	var root := WeldLink.root_of(chassis)
	for c in ToolConstraint.all(chassis.get_tree()):
		var w := c as WheelLink
		if w == null or w.kind != WheelLink.KIND or not is_instance_valid(w):
			continue
		if w.body_b != null and is_instance_valid(w.body_b) \
				and WeldLink.root_of(w.body_b) == root:
			out.append(w)
	return out


## The direction the wheels agree they push this machine, right now.
static func forward_of(chassis: RigidBody3D) -> Vector3:
	var f := Vector3.ZERO
	for w in wheels_of(chassis):
		f += w.drive_direction()
	return f.normalized() if f.length() > 0.01 else Vector3.ZERO
