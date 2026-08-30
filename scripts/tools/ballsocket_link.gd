extends ToolConstraint
class_name BallSocketLink

## THE BALL SOCKET — a point constraint. The two props are pinned together at
## one point and are free to rotate about it on all three axes. This is the
## joint a rope would be if a rope were rigid: it takes load in every direction
## but resists no rotation at all.
##
## Godot's PinJoint3D is exactly this, so unlike the weld there is nothing to
## invent: the whole job is picking the anchor, rendering the ball (hard rule 6),
## and cleaning up when either end is removed.
##
## Rendered as a visible steel ball at the anchor, riding with body B. Without it
## you cannot tell a ball socket from a weld until you push one of the props, and
## §1 asks for constraints you can SEE.

const BALL_R := 0.075
const COLLAR_R := 0.032
const COLLAR_LEN := 0.16

static var _mat: Material = preload("res://assets/materials/mat_prop_metal.tres")

var anchor := Vector3.ZERO
var _local := Transform3D.IDENTITY
var _vis: Node3D
var _joint: PinJoint3D


static func socket(a: RigidBody3D, b: RigidBody3D, at: Vector3, host: Node) -> BallSocketLink:
	if a == null or b == null or a == b:
		return null
	if not is_instance_valid(a) or not is_instance_valid(b):
		return null
	var l := BallSocketLink.new()
	l.kind = "ballsocket"
	l.name = "ballsocket_link"
	l.anchor = at
	l.attach(a, b, host)
	return l


func _build() -> void:
	var ra := WeldLink.root_of(body_a)
	var rb := WeldLink.root_of(body_b)
	if ra == null or rb == null:
		break_now()
		return
	_joint = PinJoint3D.new()
	_joint.name = "pin"
	add_child(_joint)
	_joint.global_position = anchor
	_joint.node_a = _joint.get_path_to(ra)
	_joint.node_b = _joint.get_path_to(rb)

	_vis = Node3D.new()
	_vis.name = "ball"
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = BALL_R
	sm.height = BALL_R * 2.0
	sm.radial_segments = 12
	sm.rings = 6
	ball.mesh = sm
	ball.material_override = _mat
	_vis.add_child(ball)
	# A short collar so the ball reads as a fitting bolted to something rather
	# than a sphere floating in the seam between two crates.
	var collar := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = COLLAR_R
	cm.bottom_radius = COLLAR_R
	cm.height = COLLAR_LEN
	cm.radial_segments = 8
	cm.rings = 0
	collar.mesh = cm
	collar.material_override = _mat
	_vis.add_child(collar)
	add_child(_vis)
	_vis.top_level = true
	_vis.global_position = anchor
	_local = body_b.global_transform.affine_inverse() * _vis.global_transform


func _process(_delta: float) -> void:
	if _vis != null and body_b != null and is_instance_valid(body_b):
		_vis.global_transform = body_b.global_transform * _local


## Is the ball actually drawn? (hard rule 6, checked rather than assumed)
func ball_visible() -> bool:
	return _vis != null and _vis.is_inside_tree() and _vis.visible


func world_anchor() -> Vector3:
	if body_b == null or not is_instance_valid(body_b):
		return anchor
	return (body_b.global_transform * _local).origin
