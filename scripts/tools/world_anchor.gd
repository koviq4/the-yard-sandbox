extends RigidBody3D
class_name WorldAnchor

## THE WORLD AS AN ENDPOINT — the body that is not a body.
##
## ---------------------------------------------------------------------------
## THE BUG THIS FILE EXISTS FOR
## ---------------------------------------------------------------------------
## `TwoClickTool.picked()` used to return nothing unless the ray struck a
## `RigidBody3D` in group `prop`. The Yard's floor, plaza, walls, ramps, dev
## panels and building are `StaticBody3D`s, so clicking any of them did
## ABSOLUTELY NOTHING — no zap, no hint change, no ghost, no error. A player
## reported it as *"the second click doesn't take"*, which is exactly what a
## silently-ignored click looks like from the outside, and as *"it also doesn't
## show up from the floor"*, which is the other half of the same hole: with the
## world unable to be an endpoint you could not hang a rope from a ceiling, bolt
## a hinge to a wall, or winch against the ground.
##
## ---------------------------------------------------------------------------
## WHY A BODY AND NOT A SPECIAL CASE IN EVERY LINK
## ---------------------------------------------------------------------------
## The alternative was to teach nine link types to hold `null` at one end and
## fall back to a stored world point: nine copies of "which end is real", nine
## `if body_a == null` branches inside nine solvers, and a `Joint3D` that still
## needs *something* to name in `node_a`. Every one of those files is measured
## green (the rope's solved catenary, the weld's 0.000000 m drift, the hinge's
## 75.25 deg on-axis / 0.000 off) and none of them should be reopened to add a
## world anchor.
##
## So the world END is handed to them as a REAL `RigidBody3D` that happens to be
## nailed down:
##
##   * `freeze = true` with `FREEZE_MODE_STATIC`, so every solver in the game
##     that already asks `body.freeze` — `RopeLink._inv_mass`, `ElasticLink`,
##     `SliderLink`, `WinchLink` — reads it as INFINITE MASS with no edit. That
##     path is the one "tie a crate to a frozen crate" already used, which is
##     why an anchored rope needed no arithmetic of its own;
##   * **NO CollisionShape3D at all**, which is what makes it invisible to
##     physics and to the crosshair: a `CollisionObject3D` with no shapes is
##     never hit by a ray and never generates a contact. You cannot click one,
##     grab one, weld to one by accident or trip over one;
##   * the DEFAULT collision layer/mask (1/1) even so, because
##     `WeldLink._absorb()` copies a prop's shapes ONTO the weld-group root and
##     a root on layer 0 would collide with nothing — a crate welded to a wall
##     that you could walk through. It has no shapes until a weld gives it some.
##   * `gripbeam_frozen` stamped on it, because `WeldLink._restore()` asks
##     `GripBeam.is_frozen()` whether a body the group is giving up should stay
##     frozen, and an anchor that thawed on a weld rebuild would start falling.
##
## ---------------------------------------------------------------------------
## MASS, AND WHY IT IS ENORMOUS
## ---------------------------------------------------------------------------
## `freeze` already makes it immovable, so the number is irrelevant to the
## simulation. It matters for exactly one thing: `WeldLink.rebuild_all()` sorts
## a weld group's members by mass and makes the heaviest the ROOT. The anchor
## must win that sort or a girder welded to a wall would make the GIRDER the
## root and the wall would be dragged along behind it. `1e9` kg is "the world",
## and it is compared against `prop_slab_concrete` at 1,149 kg.
##
## ---------------------------------------------------------------------------
## LIFETIME: OWNED BY THE CONSTRAINTS THAT NAME IT, AND COUNTED HERE
## ---------------------------------------------------------------------------
## An anchor is made on the click that needs it and dies when nothing points at
## it any more. `ToolConstraint._ready()` claims both of its ends and
## `break_now()` lets both go; `TwoClickTool` lets go of one it made for a click
## that was then cancelled or refused. That is what makes an anchored constraint
## undoable and cleanable like any other, and what stops a removed prop leaving
## an invisible frozen body standing in the yard for the rest of the session.
##
## THE OWNERS ARE COUNTED IN THIS FILE RATHER THAN LOOKED UP IN THE CONSTRAINT
## GRAPH, and that is a deliberate structural choice, not a micro-optimisation.
## Asking `ToolConstraint.for_body(self)` would have been three fewer lines and
## would have closed a script cycle — `tool_constraint.gd` has to name this class
## to release its ends, so this class naming that one back is exactly the loop
## `sandbox_tool.gd`'s header records Godot resolving badly. Counting owners here
## makes every arrow point one way: `ToolConstraint` -> `WorldAnchor` -> nothing.
##
## Owners are held as INSTANCE IDS and never as references: an owner that is
## freed without letting go (there is no such path today, and there should not
## have to be a promise that there never will be) leaves a stale id that costs
## nothing, where a stale `Object` would be a dangling reference.

const GROUP := "world_anchor"
const ROOT_NAME := "AnchorRoot"

## See the header. Nothing reads this as a physical quantity.
const ANCHOR_MASS := 1.0e9

var _owners: Array[int] = []


## Where anchors are parented. A sibling of `ConstraintRoot` and created the
## same way, so a scenario that builds its own scene gets one for free.
##
## NOT under `PropRoot`: everything that walks the yard's props walks that node
## or group `prop`, and an anchor is neither. NOT under the constraint that owns
## it either — `ToolConstraint.attach()` is what puts a link in the tree, and the
## anchor has to be a live `PhysicsBody3D` BEFORE `attach()` runs, because
## `_build()` is where the joints are made.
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


## An anchor nailed to `point`, ready to be handed to any link factory.
##
## The basis is IDENTITY on purpose. Every link stores its attach point in its
## end's local frame (`RopeLink.local_a`, `ElasticLink.local_a`, ...), so an
## identity anchor makes that local point the world point itself — which is what
## lets `SandboxState` save an anchored end as three floats and rebuild it
## exactly where it was.
static func make(point: Vector3, host: Node) -> WorldAnchor:
	var parent := root_for(host)
	if parent == null:
		return null
	var a := WorldAnchor.new()
	a.name = "world_anchor"
	a.mass = ANCHOR_MASS
	a.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	a.freeze = true
	a.can_sleep = false
	a.gravity_scale = 0.0
	# See the header: no shapes, but the ordinary layer/mask, for the day a weld
	# copies a prop's shapes onto it.
	a.collision_layer = 1
	a.collision_mask = 1
	# `WeldLink._restore()` reads this to decide whether to thaw a body the weld
	# group is giving up. An anchor must never thaw.
	a.set_meta("gripbeam_frozen", true)
	parent.add_child(a)
	a.global_transform = Transform3D(Basis.IDENTITY, point)
	a.add_to_group(GROUP)
	return a


static func is_anchor(n: Variant) -> bool:
	return n != null and n is WorldAnchor and is_instance_valid(n as Node)


## The world point this anchor holds. The one number that has to survive a
## save/load, and the one `SandboxState` writes.
static func point_of(n: Variant) -> Vector3:
	return (n as Node3D).global_position if is_anchor(n) else Vector3.ZERO


static func all(tree: SceneTree) -> Array:
	return tree.get_nodes_in_group(GROUP) if tree != null else []


## Is anything still hanging off this anchor?
func held() -> bool:
	return not _owners.is_empty()


func owner_count() -> int:
	return _owners.size()


# =====================================================================
#  ownership
# =====================================================================
## `owner` now depends on this anchor. Safe on anything: callers pass both ends
## of a link without checking which (if either) was the world.
static func claim(n: Variant, owner: Node) -> void:
	if not is_anchor(n) or owner == null:
		return
	var a := n as WorldAnchor
	var id := owner.get_instance_id()
	if not a._owners.has(id):
		a._owners.append(id)


## `owner` (or nobody, for a click that was cancelled before any link took it)
## is done with this anchor. The anchor is freed the moment the last owner lets
## go, and never before — a bare `release(a)` on an anchor a link is already
## using leaves it alone, which is what makes the failed-commit path in
## `TwoClickTool` safe to call unconditionally.
static func release(n: Variant, owner: Node = null) -> void:
	if not is_anchor(n):
		return
	var a := n as WorldAnchor
	if owner != null:
		a._owners.erase(owner.get_instance_id())
	if a.held() or a.is_queued_for_deletion():
		return
	# Out of the tree first, for `Sandbox._wipe()`'s own reason: a queued node is
	# still in its groups until the end of the frame, and a load that rebuilt
	# while the old anchors were still listed would count them twice.
	var p := a.get_parent()
	if p != null:
		p.remove_child(a)
	a.queue_free()


## Every anchor nothing hangs off any more. `Sandbox._wipe()` sweeps with this
## so a cleanup cannot leave one behind, and a scenario asserts it is empty.
static func orphans(tree: SceneTree) -> Array:
	var out: Array = []
	for n in all(tree):
		var a := n as WorldAnchor
		if a != null and is_instance_valid(a) and not a.is_queued_for_deletion() \
				and not a.held():
			out.append(a)
	return out
