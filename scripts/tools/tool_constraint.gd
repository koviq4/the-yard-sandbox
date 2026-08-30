extends Node3D
class_name ToolConstraint

## A CONSTRAINT THE PLAYER MADE, AND ITS PICTURE. Base class for the weld link,
## the rope, the hinge, the ball socket and the no-collide pair.
##
## Three things every constraint in this game owes you, and this class exists so
## that no subclass can forget any of them:
##
## 1. **IT RENDERS.** ART_DIRECTION.md §1: "visible constraint renders (ropes
##    sag, welds spark once, hinges show a pin)"; hard rule 6: "if you can't SEE
##    the state, it doesn't exist". A subclass draws its own picture in
##    `_build_visual()`.
## 2. **IT CLEANS ITSELF UP.** The moment either end is removed — by the Remover,
##    by an undo, by a scenario clearing the yard — the constraint frees itself.
##    Godot leaves a Joint3D pointing at a freed body pushing errors every frame,
##    so this is not tidiness, it is the difference between a working Remover and
##    a console full of red.
## 3. **IT IS FINDABLE.** Everything here is in group GROUP, carries `kind`, and
##    can be listed by body. Save/load, undo and the duplicator all need to walk
##    the constraint graph, and they should not each invent a registry.
##
## Constraints live under a `ConstraintRoot` node created on demand in the
## running scene, NOT under either prop: a constraint that hung off body A would
## be destroyed by A's removal before it could tidy up after itself, and would
## move with A in the scene tree for no reason.

const GROUP := "constraint"
const ROOT_NAME := "ConstraintRoot"

## Emitted just before this constraint tears itself down, whatever the cause.
signal broken(kind: String, a: Node, b: Node)

var kind := "constraint"
var body_a: PhysicsBody3D = null
var body_b: PhysicsBody3D = null


## Where constraints are parented. Created the first time anything asks, so a
## scenario that builds its own scene gets one without editing main.tscn.
static func root_for(host: Node) -> Node3D:
	if host == null or not host.is_inside_tree():
		return null
	var scene := host.get_tree().current_scene
	if scene == null:
		scene = host.get_tree().root
	var r := scene.get_node_or_null(ROOT_NAME) as Node3D
	if r == null:
		r = Node3D.new()
		r.name = ROOT_NAME
		scene.add_child(r)
	return r


static func all(tree: SceneTree) -> Array:
	return tree.get_nodes_in_group(GROUP)


## Every constraint with `body` at either end.
static func for_body(body: Node) -> Array:
	var out: Array = []
	if body == null or not body.is_inside_tree():
		return out
	for c in body.get_tree().get_nodes_in_group(GROUP):
		var tc := c as ToolConstraint
		if tc != null and (tc.body_a == body or tc.body_b == body):
			out.append(tc)
	return out


static func count_of_kind(tree: SceneTree, k: String) -> int:
	var n := 0
	for c in tree.get_nodes_in_group(GROUP):
		if (c as ToolConstraint).kind == k:
			n += 1
	return n


## Subclasses call this from their own factory instead of add_child()ing by hand.
func attach(a: PhysicsBody3D, b: PhysicsBody3D, host: Node) -> ToolConstraint:
	body_a = a
	body_b = b
	var r := root_for(host)
	if r == null:
		free()
		return null
	r.add_child(self)
	return self


func _ready() -> void:
	add_to_group(GROUP)
	for b in [body_a, body_b]:
		# AN END THAT IS THE WORLD IS OWNED BY THIS LINK. `WorldAnchor` counts
		# its owners rather than walking the constraint graph (see its header for
		# why the arrow points that way), so the claim has to be made here — one
		# place, for every constraint in the game, including the ones the world
		# wave never opened.
		WorldAnchor.claim(b, self)
		if b != null and is_instance_valid(b):
			# tree_exiting rather than tree_exited: the body is still alive here,
			# so a subclass can read its transform/velocity while unwinding.
			if not b.tree_exiting.is_connected(_on_end_removed):
				b.tree_exiting.connect(_on_end_removed)
	_build()


func _on_end_removed() -> void:
	break_now()


## Tear this constraint down. Safe to call twice.
##
## AND IT TAKES ITS WORLD ANCHORS WITH IT. An end that is a `WorldAnchor` is a
## body this constraint made and nothing else in the game knows about, so it is
## freed here — which is what makes an anchored constraint undoable and
## cleanable like any other, and what stops "remove the one prop a rope is tied
## to" leaving an invisible frozen body standing in the yard for the rest of the
## session. `release()` is a no-op on an ordinary prop and refuses to free an
## anchor that some OTHER constraint still names, so it is safe to call on both
## ends without asking which (if either) was the world.
func break_now() -> void:
	if is_queued_for_deletion():
		return
	broken.emit(kind, body_a, body_b)
	_unwind()
	var a := body_a
	var b := body_b
	queue_free()
	WorldAnchor.release(a, self)
	WorldAnchor.release(b, self)



## Subclass hook: build the joint and its picture.
func _build() -> void:
	pass

## Subclass hook: undo anything done to the bodies themselves (collision
## exceptions, freezes, merged shapes). The joint node itself goes with us.
func _unwind() -> void:
	pass


## Both ends still alive?
func ends_alive() -> bool:
	return body_a != null and is_instance_valid(body_a) \
			and body_b != null and is_instance_valid(body_b)


# ---------------------------------------------------------------- helpers ---
## A thin cylinder mesh between two world points, in `mat`. Used for ropes,
## pins, ghost cords and no-collide links — the one shape every constraint here
## needed to draw.
static func make_cord(mesh_instance: MeshInstance3D, a: Vector3, b: Vector3,
		radius: float) -> void:
	var d := b - a
	var len := d.length()
	if len < 1e-4:
		mesh_instance.visible = false
		return
	mesh_instance.visible = true
	var y := d / len
	var x := y.cross(Vector3.UP)
	if x.length_squared() < 1e-6:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	var z := x.cross(y).normalized()
	mesh_instance.global_transform = Transform3D(
			Basis(x * radius * 2.0, y * len, z * radius * 2.0), a + d * 0.5)


## A SWEPT TUBE THROUGH A POLYLINE, written into an ImmediateMesh. The second
## shape this file's clients all needed: a rope leg, a spring's helix and a
## winch's cable are all "a tube along a curve", and three copies of the same
## triangle loop is three places for a normal to be wrong.
##
## `rope_link.gd` keeps its own copy deliberately. It is the oldest and most
## measured drawing code in the project (`tool_rope` reads the DRAWN curve to
## prove the sag), and re-pointing it at a new shared function would put a
## green file's pixels at risk for no behaviour gained. New links use this.
static func build_tube(mesh: ImmediateMesh, pts: Array, radius: float,
		sides: int = 5) -> void:
	mesh.clear_surfaces()
	if pts.size() < 2:
		return
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in pts.size() - 1:
		var p0: Vector3 = pts[i]
		var p1: Vector3 = pts[i + 1]
		var seg := p1 - p0
		if seg.length() < 1e-6:
			continue
		seg = seg.normalized()
		var u := seg.cross(Vector3.UP)
		if u.length_squared() < 1e-6:
			u = seg.cross(Vector3.RIGHT)
		u = u.normalized()
		var w := u.cross(seg).normalized()
		for s in sides:
			var a0 := TAU * float(s) / float(sides)
			var a1 := TAU * float(s + 1) / float(sides)
			var n0 := u * cos(a0) + w * sin(a0)
			var n1 := u * cos(a1) + w * sin(a1)
			var q0 := p0 + n0 * radius
			var q1 := p0 + n1 * radius
			var q2 := p1 + n1 * radius
			var q3 := p1 + n0 * radius
			mesh.surface_set_normal(n0); mesh.surface_add_vertex(q0)
			mesh.surface_set_normal(n1); mesh.surface_add_vertex(q1)
			mesh.surface_set_normal(n1); mesh.surface_add_vertex(q2)
			mesh.surface_set_normal(n0); mesh.surface_add_vertex(q0)
			mesh.surface_set_normal(n1); mesh.surface_add_vertex(q2)
			mesh.surface_set_normal(n0); mesh.surface_add_vertex(q3)
	mesh.surface_end()
