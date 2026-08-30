extends ToolConstraint
class_name NoCollideLink

## NO-COLLIDE — the two props you clicked pass through each other and go on
## colliding with everything else.
##
## Mechanically this is two `add_collision_exception_with` calls and their
## removal, which is a five-line class. The reason it is a ToolConstraint like
## every other link is the OTHER two thirds of the contract: it has to clean
## itself up when either prop is removed (an exception naming a freed body is a
## dangling reference), and it has to be VISIBLE.
##
## Hard rule 6 is the awkward one here: a no-collide has no natural picture, and
## the honest failure mode is a player who cannot tell why two crates are sitting
## inside each other. So the pair is joined by a thin translucent cord in §3's
## ghost blue (#4a90d9 @ 50%) - the same colour the game already uses for "this
## is a preview, not a solid", which is exactly what the relationship is. It is
## deliberately thin: this is a label, not a rope.
##
## The exception is applied to whatever the solver actually simulates for each
## end (WeldLink.root_of), because an exception on a welded member - a body with
## no collision layer at all - would do nothing.

const CORD_R := 0.012

static var _mat: Material = preload("res://assets/materials/mat_ghost.tres")

var _cord: MeshInstance3D
var _pa: PhysicsBody3D
var _pb: PhysicsBody3D


static func pair(a: RigidBody3D, b: RigidBody3D, host: Node) -> NoCollideLink:
	if a == null or b == null or a == b:
		return null
	if not is_instance_valid(a) or not is_instance_valid(b):
		return null
	for c in ToolConstraint.for_body(a):
		if c is NoCollideLink and (c.body_a == b or c.body_b == b):
			return null
	var l := NoCollideLink.new()
	l.kind = "nocollide"
	l.name = "nocollide_link"
	l.attach(a, b, host)
	return l


func _build() -> void:
	_pa = WeldLink.root_of(body_a)
	_pb = WeldLink.root_of(body_b)
	if _pa == null or _pb == null:
		break_now()
		return
	_pa.add_collision_exception_with(_pb)
	_pb.add_collision_exception_with(_pa)

	_cord = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.5
	cyl.height = 1.0
	cyl.radial_segments = 6
	cyl.rings = 0
	_cord.mesh = cyl
	_cord.material_override = _mat
	_cord.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cord.top_level = true
	_cord.extra_cull_margin = 8.0
	add_child(_cord)


func _unwind() -> void:
	if _pa != null and is_instance_valid(_pa) and _pb != null and is_instance_valid(_pb):
		_pa.remove_collision_exception_with(_pb)
		_pb.remove_collision_exception_with(_pa)


func _process(_delta: float) -> void:
	if _cord == null:
		return
	if not ends_alive():
		return
	ToolConstraint.make_cord(_cord, body_a.global_position, body_b.global_position, CORD_R)
