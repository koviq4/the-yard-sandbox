extends SandboxTool
class_name PlaceTool

## THE SHAPE THE FIVE ENTITY TOOLS SHARE: point at a surface, click, and a thing
## appears ON that surface, correctly oriented to it, attached to whatever you
## clicked. Wheel, Thruster, Balloon, Button and Dynamite differ only in what
## they spawn and how it attaches, so everything else — the aiming, the
## orientation, the standoff, the ghost, the rejection of a bad target, the zap —
## lives here once. `TwoClickTool` is the same idea for the A-then-B tools.
##
## ONE ORIENTATION RULE FOR EVERY ENTITY IN THE GAME: **local +X is the surface
## normal**. The wheel's axle is its local X, the thruster's nozzle points along
## its local X, the button's cap pushes along its local X, the balloon's neck
## hangs off its -X. So `_place_basis()` is written once, and "correctly oriented
## to the surface you clicked" is true by construction rather than by five
## separate guesses. tools/blender/tool_wheel.py's header states the rule from
## the modelling end.
##
## THE ROLL ABOUT THE NORMAL IS PINNED TO WORLD UP, not left to whatever the
## cross product happens to produce. Every one of these entities is at least
## rotationally symmetric about X, so roll is invisible on the model — but it is
## NOT invisible in the physics: it decides which way the collider's box axes
## lie, and a placement that rolls differently depending on which way you were
## facing gives you two wheels on the same axle whose colliders are 30 degrees
## apart. Pinning it to up means clicking the same face twice gives the same
## answer twice.
##
## STANDOFF. The entity's origin is its bounding-box centre (the export
## convention), so seating it flush against the surface means pushing it out
## along the normal by half its own X extent. That is read from the sidecar, not
## typed in, so re-running the Blender script with a longer thruster moves the
## thruster out by the right amount with no edit here.
##
## HARD RULE 6, TWICE OVER:
##   * the ghost is the ENTITY'S OWN MESH at the exact transform the click will
##     use, in §3's `#4a90d9` at 50%, so what you see is what you get — not a
##     highlight of the prop underneath, which would tell you nothing about
##     which way the thing is going to point;
##   * when the target is not something this tool can attach to, the ghost is
##     WITHDRAWN and the hint says why. A ghost that is drawn on a click that
##     will do nothing is worse than no ghost.

## Metres of clearance between the entity and the surface it is mounted on.
## Not zero: two colliders exactly coincident at a face is the one contact
## configuration solvers disagree about, and 4 mm is under the width of the
## shadow the entity casts on its own mount.
const CLEARANCE := 0.004

var _ghost_cache: Mesh = null

## What this tool spawns. Subclasses override.
func entity_id() -> String:
	return ""

## Extra distance along the normal, beyond the entity's own half-extent. The
## balloon uses it to float above the surface on its string; everything else
## sits on the surface.
func standoff() -> float:
	return 0.0

## Can this tool attach to static world geometry, or does it need a prop?
## A button and a charge on the plaza floor are real sandbox moves; a wheel or a
## thruster bolted to the world is not a thing.
func allows_world() -> bool:
	return false


func tool_hint() -> String:
	var t := target()
	if t.is_empty():
		return "point at a surface"
	if t.get("prop") == null and not allows_world():
		return "needs a prop  -  the world will not hold it"
	return "click to place"


# =====================================================================
#  the target
# =====================================================================
## What the crosshair is on: {point, normal, prop, body}. `prop` is null when
## the crosshair is on static world geometry — which some of these tools accept
## and some do not. A hit on a welded assembly resolves back to the INDIVIDUAL
## prop whose face you clicked (WeldLink.resolve_part), so a thruster lands on
## the crate you pointed at and not on whichever member the solver made root.
func target() -> Dictionary:
	var hit := aim()
	if hit.is_empty():
		return {}
	var out := {
		"point": hit["position"] as Vector3,
		"normal": (hit.get("normal", Vector3.UP) as Vector3),
		"prop": null,
		"body": null,
	}
	var body := body_of_collider(hit.get("collider"))
	if body != null:
		out["body"] = body
		var part := WeldLink.resolve_part(hit, body)
		if part is RigidBody3D and part.is_in_group("prop"):
			out["prop"] = part
	return out


func can_place(t: Dictionary) -> bool:
	if t.is_empty():
		return false
	if t.get("prop") == null and not allows_world():
		return false
	return ToolEntity.has(entity_id())


# =====================================================================
#  the placement transform
# =====================================================================
## A basis whose X is the surface normal and whose roll about it is pinned to
## world up. See the header for why the roll is pinned rather than free.
static func place_basis(normal: Vector3) -> Basis:
	var x := normal.normalized()
	if x.length_squared() < 0.5:
		x = Vector3.UP
	var up := Vector3.UP
	# On a floor or a ceiling the normal IS up, so up cannot be the reference.
	if absf(x.dot(up)) > 0.98:
		up = Vector3.FORWARD
	var z := x.cross(up).normalized()
	var y := z.cross(x).normalized()
	return Basis(x, y, z)


## How far the entity's centre has to stand off the surface for it to sit flush.
func half_x() -> float:
	var m := ToolEntity.meta(entity_id())
	var s: Variant = m.get("size", null)
	if s is Array and (s as Array).size() == 3:
		return float(s[0]) * 0.5
	return 0.1


func place_transform(t: Dictionary) -> Transform3D:
	var n: Vector3 = t.get("normal", Vector3.UP)
	var p: Vector3 = t.get("point", Vector3.ZERO)
	return Transform3D(place_basis(n), p + n.normalized() * (half_x() + CLEARANCE + standoff()))


# =====================================================================
#  the ghost (§2 hard rule 6, §3 "#4a90d9 @ 50%")
# =====================================================================
func ghost() -> Dictionary:
	var t := target()
	if not can_place(t):
		return {}
	var mi := _ghost_mesh()
	if mi == null:
		return {}
	return {"mesh": mi, "xform": place_transform(t)}


func _ghost_mesh() -> Mesh:
	if _ghost_cache != null:
		return _ghost_cache
	var probe := ToolEntity.meta(entity_id())
	var path := String(probe.get("mesh", ""))
	if path == "" or not ResourceLoader.exists(path):
		return null
	var packed: PackedScene = load(path)
	if packed == null:
		return null
	var root: Node = packed.instantiate()
	_ghost_cache = _first_mesh(root)
	root.free()
	return _ghost_cache


static func _first_mesh(n: Node) -> Mesh:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		return (n as MeshInstance3D).mesh
	for c in n.get_children():
		var m := _first_mesh(c)
		if m != null:
			return m
	return null


# =====================================================================
#  firing
# =====================================================================
func primary_fire() -> void:
	var t := target()
	if not can_place(t):
		return
	var xform := place_transform(t)
	var host: Node = get_tree().current_scene
	if host == null:
		return
	var root := host.get_node_or_null("PropRoot")
	var body := ToolEntity.spawn(entity_id(), xform, root if root != null else host)
	if body == null:
		return
	if not _attach(body, t):
		body.queue_free()
		return
	zap(t["point"] as Vector3, t["normal"], 1.0)


## Subclass hook: wire the freshly spawned entity to what it was placed on.
## Return false to abort the placement (the entity is then removed again).
func _attach(_entity: RigidBody3D, _t: Dictionary) -> bool:
	return true


## The bus, made on demand. Every bindable tool goes through here.
func bindings() -> ToolBindings:
	return ToolBindings.bus(self)
