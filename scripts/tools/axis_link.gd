extends ToolConstraint
class_name AxisLink

## THE AXIS (HINGE) — two props pinned so they can only rotate about one axis,
## AND THE PIN IS DRAWN, because §1 says so in as many words: "visible constraint
## renders (ropes sag, welds spark once, hinges show a pin)".
##
## WHICH AXIS: the surface normal of the face you clicked on the SECOND prop, and
## the pivot is that click point. That is "the axis you clicked along" - you put
## the crosshair on the face the pin should go through and the pin goes through
## it, perpendicular to that face. Clicking the top of a crate gives you a
## turntable; clicking its side gives you a door.
##
## Godot's HingeJoint3D takes its axis from the joint node's local **Z**, which
## is why `_frame_basis()` builds a basis with z = the clicked normal rather than
## rotating the node by eye.
##
## `exclude_nodes_from_collision` stays ON (the Joint3D default). Two props
## hinged face-to-face are in permanent contact by construction, and leaving them
## colliding means the hinge spends every frame fighting a contact it can never
## resolve - the joint reads as sticky and the "rotates freely" the brief asks
## for is simply not true. They still collide with everything else in the yard.

const PIN_LEN := 0.42                 ## metres of pin sticking through the joint
const PIN_R := 0.034
const CAP_R := 0.058
const CAP_LEN := 0.05

static var _mat: Material = preload("res://assets/materials/mat_prop_metal.tres")

var axis := Vector3.UP                ## world hinge axis at creation
var pivot := Vector3.ZERO             ## world pivot at creation
var _pin_local := Transform3D.IDENTITY  ## pin pose in body_b's frame
var _pin: Node3D
var _joint: HingeJoint3D


static func hinge(a: RigidBody3D, b: RigidBody3D, at: Vector3, ax: Vector3,
		host: Node) -> AxisLink:
	if a == null or b == null or a == b:
		return null
	if not is_instance_valid(a) or not is_instance_valid(b):
		return null
	var l := AxisLink.new()
	l.kind = "axis"
	l.name = "axis_link"
	l.pivot = at
	l.axis = ax.normalized() if ax.length() > 0.01 else Vector3.UP
	l.attach(a, b, host)
	return l


## A basis whose Z is the hinge axis (Godot's HingeJoint3D convention).
static func _frame_basis(ax: Vector3) -> Basis:
	var z := ax.normalized()
	var x := z.cross(Vector3.UP)
	if x.length_squared() < 1e-6:
		x = z.cross(Vector3.RIGHT)
	x = x.normalized()
	return Basis(x, z.cross(x).normalized(), z)


func _build() -> void:
	var ra := WeldLink.root_of(body_a)
	var rb := WeldLink.root_of(body_b)
	if ra == null or rb == null:
		break_now()
		return
	_joint = HingeJoint3D.new()
	_joint.name = "hinge"
	add_child(_joint)
	_joint.global_transform = Transform3D(_frame_basis(axis), pivot)
	_joint.node_a = _joint.get_path_to(ra)
	_joint.node_b = _joint.get_path_to(rb)

	_pin = _build_pin()
	add_child(_pin)
	_pin.top_level = true
	_pin.global_transform = Transform3D(_frame_basis(axis), pivot)
	_pin_local = body_b.global_transform.affine_inverse() * _pin.global_transform


## A stubby steel pin with a head at each end, drawn along the joint's local Z.
func _build_pin() -> Node3D:
	var root := Node3D.new()
	root.name = "pin"
	var shaft := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = PIN_R
	cyl.bottom_radius = PIN_R
	cyl.height = PIN_LEN
	cyl.radial_segments = 10
	cyl.rings = 0
	shaft.mesh = cyl
	# CylinderMesh runs along Y; the hinge axis is the frame's Z.
	shaft.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	root.add_child(shaft)
	for s in [-1.0, 1.0]:
		var cap := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = CAP_R
		cm.bottom_radius = CAP_R
		cm.height = CAP_LEN
		cm.radial_segments = 10
		cm.rings = 0
		cap.mesh = cm
		cap.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		cap.position = Vector3(0.0, 0.0, s * (PIN_LEN * 0.5 - CAP_LEN * 0.2))
		root.add_child(cap)
	for m in [shaft] + root.get_children().slice(1):
		if m is MeshInstance3D:
			(m as MeshInstance3D).material_override = _mat
			(m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return root


func _process(_delta: float) -> void:
	# The pin rides with body B, which is the prop whose face it went through.
	if _pin != null and body_b != null and is_instance_valid(body_b):
		_pin.global_transform = body_b.global_transform * _pin_local


## Is the pin actually being drawn? §1 asks for it by name, so a scenario checks
## it rather than trusting that _build_pin() ran.
func pin_visible() -> bool:
	return _pin != null and _pin.is_inside_tree() and _pin.visible


func pin_position() -> Vector3:
	return _pin.global_position if _pin != null else pivot


## World hinge axis right now (it turns with the props).
func world_axis() -> Vector3:
	if body_b == null or not is_instance_valid(body_b):
		return axis
	return (body_b.global_transform * _pin_local).basis.z.normalized()
