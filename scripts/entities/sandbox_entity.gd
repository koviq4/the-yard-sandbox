extends RefCounted
class_name SandboxEntity

## THE FOUR SPAWNABLE ENTITIES — radio, lamp, sittable chair, explosive barrel.
##
## `tools/blender/entity_props.py` exports them to `assets/entities/` with the
## same sidecar shape a tool entity has, so they load through `ToolEntity` and
## arrive as ordinary `RigidBody3D`s in group `prop`. That is the whole reason
## nothing had to be special-cased: the Grip Beam picks a radio up, the Remover
## deletes a lamp, the Weld tool bolts a chair to a girder, the dynamite blast
## throws a barrel, the C menu recolours any of them, save/load persists them.
##
## What this file adds on top of `ToolEntity.spawn()` is the BEHAVIOUR: each
## entity gets one child node carrying its logic, chosen by the `interact` field
## its own sidecar declares. That keeps the decision in the asset script (where
## the geometry that supports it lives) rather than in a match statement here
## that could silently drift from it.
##
##     SandboxEntity.spawn("ent_lamp", xform)     -> RigidBody3D, already live
##     SandboxEntity.logic(body)                  -> the behaviour node, or null
##     SandboxEntity.register(...)                -> put all four in the Q menu
##
## `spawn()` places the entity's ORIGIN, which the export convention puts at the
## bounding-box centre — so to stand one on the ground at height y, spawn it at
## `y + SandboxEntity.half_height(id)`. `drop_at()` does that for you.

const GROUP := "sandbox_entity"

## In the order the ENTITIES tab should list them. The buggy is last because it
## is the biggest thing on the tab by a long way and a menu that opens on it
## would be a menu whose first tile is 2.5 m long.
const IDS := ["ent_radio", "ent_lamp", "ent_chair", "ent_barrel_explosive",
	"ent_buggy"]

const LOGIC := {
	"toggle": {"ent_radio": "res://scripts/entities/radio.gd",
			"ent_lamp": "res://scripts/entities/lamp.gd"},
	"sit": {"ent_chair": "res://scripts/entities/chair.gd"},
	"explode": {"ent_barrel_explosive": "res://scripts/entities/explosive_barrel.gd"},
	"drive": {"ent_buggy": "res://scripts/entities/seat_drive.gd"},
}

## ...AND THE LIBRARY PROPS THAT CARRY BEHAVIOUR OF THEIR OWN.
##
## `prop_seat_block_plastic` has been in the Vehicle Parts family since the
## props wave and has always been a seat-shaped rock: you could weld it to a
## cart and then stand next to it. It is the ONE prop in the library whose whole
## reason for existing is to be sat in, so it gets the same seating behaviour
## the vehicle does — which turns any contraption a player welds it onto into a
## machine they can drive from the inside.
##
## Keyed by `prop_id` and deliberately tiny: a prop with a script is a thing
## other systems (the Duplicator, the Remover, save/load) have to keep working,
## and every entry here is a promise about all of them. `adopt()` attaches these
## lazily, the same way it repairs a restored entity, so a yard full of seat
## blocks costs nothing until somebody looks at one.
const PROP_LOGIC := {
	"prop_seat_block_plastic": "res://scripts/entities/seat_drive.gd",
}


static func meta(id: String) -> Dictionary:
	return ToolEntity.meta(id)


static func half_height(id: String) -> float:
	return ToolEntity.num(id, "half_height", 0.5)


static func display_name(id: String) -> String:
	return String(ToolEntity.meta(id).get("display_name", id))


# =====================================================================
#  spawn
# =====================================================================
static func spawn(id: String, xform: Transform3D = Transform3D.IDENTITY,
		parent: Node = null) -> RigidBody3D:
	if not ToolEntity.has(id):
		push_error("SandboxEntity.spawn: unknown entity '%s' - run tools/bin/blend.sh "
				% id + "tools/blender/entity_props.py then tools/bin/import.sh")
		return null
	var host := parent
	if host == null:
		var scene := (Engine.get_main_loop() as SceneTree).current_scene
		host = scene.get_node_or_null("PropRoot") if scene != null else null
		if host == null:
			host = scene
	if host == null:
		push_error("SandboxEntity.spawn: nothing to parent '%s' to" % id)
		return null

	# STAND IT ON ITS WHEELS, NOT ON ITS MESH. Every caller of this function —
	# the Q menu's ghost, `drop_at()`, a scenario — places the origin at
	# `half_height` above the surface, because that is the export convention for
	# everything else in the game. A vehicle's wheels hang BELOW its mesh, so
	# `ride_height` is the honest number and the difference is added here, once,
	# rather than in three callers.
	if Vehicle.is_vehicle(id):
		xform.origin += Vector3.UP * (Vehicle.ride_height(id) - half_height(id))
	var body := ToolEntity.spawn(id, xform, host)
	if body == null:
		return null
	adopt(body)
	# One interaction handler for the whole scene, made on demand the same way
	# ToolBindings makes its bus. Nothing has to remember to add it to main.tscn.
	EntityInteract.ensure(host)
	# TELL THE SESSION, so Z after spawning a radio/lamp/chair/barrel from the Q
	# menu takes it back out again. `Props.spawned` is the one hook `Sandbox`
	# records a body on, and `ToolEntity.spawn()` deliberately does not fire it —
	# it is the loader the TOOLS use, and a wheel or a thruster is undone through
	# the LINK that owns it rather than as a spawn of its own. These four own
	# themselves, so they announce themselves here, exactly the way `Drone.spawn()`
	# already does and for the same reason. Safe against a restore: a save slot
	# and an undone removal both rebuild an entity through `ToolEntity.spawn()`
	# directly (see `SandboxState.spawn_body`), which never reaches this factory,
	# and `Sandbox` ignores the signal while it is not recording anyway.
	Props.spawned.emit(body, id)
	# A VEHICLE ARRIVES WITH ITS WHEELS ON, and only on this path. See the
	# header of `vehicle.gd`: a save file and a Duplicator paste both rebuild
	# the wheels from the graph they captured and come in through
	# `ToolEntity.spawn()` instead, so this cannot double them.
	if Vehicle.is_vehicle(id):
		Vehicle.fit_wheels(body)
	return body


## GIVE AN ENTITY ITS BEHAVIOUR BACK, whoever put it in the world.
##
## `spawn()` is not the only way one of these arrives: a save file restores an
## entity through `ToolEntity.spawn()` directly (`SandboxProp` recognises them
## by their `entity_id`), and so does undoing a removal. Neither knows anything
## about a logic node, so without this a lamp that came back from a slot would
## be a lamp-shaped rock. `EntityInteract` calls it on anything `ent_*` it finds
## under the crosshair without one, which makes the repair automatic and costs
## nothing until somebody actually looks at a loaded lamp.
##
## Idempotent: an entity that already has its behaviour is left alone.
static func adopt(body: RigidBody3D) -> Node:
	if body == null or not is_instance_valid(body):
		return null
	var existing := body.get_node_or_null("logic")
	if existing != null:
		return existing
	var id := String(body.get_meta("entity_id", ""))
	var path := ""
	if id.begins_with("ent_"):
		# GROUP is for ENTITIES ONLY. A library prop that grows a behaviour is
		# still a library prop, and four scenarios count `SandboxEntity.all()`
		# to mean "the things the ENTITIES tab put in the yard".
		if not body.is_in_group(GROUP):
			body.add_to_group(GROUP)
		var kind := String(ToolEntity.meta(id).get("interact", ""))
		path = String((LOGIC.get(kind, {}) as Dictionary).get(id, ""))
	else:
		path = String(PROP_LOGIC.get(String(body.get_meta("prop_id", "")), ""))
	if path == "":
		return null
	var script: GDScript = load(path)
	if script == null:
		return null
	var node: Node = script.new()
	node.name = "logic"
	body.add_child(node)
	# The handler that draws "[E] SIT" and calls `use()` is made on demand, and a
	# restored world may have no live entity that ever made one. Adopting an
	# entity without it gives you a chair you cannot sit in.
	if body.is_inside_tree():
		EntityInteract.ensure(body)
	return node


## Stand one on a surface at height `y`, facing `yaw_deg`.
static func drop_at(id: String, x: float, y: float, z: float,
		yaw_deg: float = 0.0, parent: Node = null) -> RigidBody3D:
	var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)),
			Vector3(x, y + half_height(id), z))
	return spawn(id, xf, parent)


## The behaviour node hanging off an entity, if it has one.
static func logic(body: Node) -> Node:
	if body == null or not is_instance_valid(body):
		return null
	return body.get_node_or_null("logic")


## Every live entity, whoever spawned it.
static func all(tree: SceneTree) -> Array:
	return tree.get_nodes_in_group(GROUP)


# =====================================================================
#  the spawn menu
# =====================================================================
## ONE CALL, THE ONE THE SPAWN MENU WAVE ASKED FOR. `SpawnCatalog`'s header
## specifies exactly this shape and promises that "nothing in scripts/ui/ needs
## to be edited"; this is that promise being cashed for the ENTITIES tab, and
## `scripts/ragdoll/ragdoll.gd` is cashed the same way for RAGDOLLS.
static func register() -> void:
	for entry in IDS:
		var id := String(entry)
		if not ToolEntity.has(id):
			continue
		var mesh := _preview_mesh(id)
		SpawnCatalog.add("entities", id, display_name(id),
				func(xform: Transform3D) -> Node3D: return spawn(id, xform),
				mesh, "Entities")


static func _preview_mesh(id: String) -> Mesh:
	var packed: PackedScene = load(String(ToolEntity.meta(id).get("mesh", "")))
	if packed == null:
		return null
	var root := packed.instantiate()
	var mi := _find_mesh(root)
	var m: Mesh = mi.mesh if mi != null else null
	root.free()
	return m


static func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		return n as MeshInstance3D
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null


# =====================================================================
#  shared: recolouring ONE surface of a baked entity
# =====================================================================
## Every one of these entities has a state you must be able to SEE (hard rule
## 6): a radio that is on, a lamp that is lit. The sidecar names the surface
## that carries it (`lit_surface`), and both switch it by overriding that
## surface's material on the INSTANCE — never by editing the baked one, which is
## shared by every copy of that entity in the world.
##
## The overrides are derived once per (entity, state) and cached statically, so
## twelve lamps own two materials between them, exactly the way
## `Props._shared_material()` handles prop tints.
static var _surface_mats: Dictionary = {}


static func surface_index(body: RigidBody3D, want: String) -> int:
	var mi := _find_mesh(body)
	if mi == null or mi.mesh == null:
		return -1
	var names: Array = ToolEntity.meta(String(body.get_meta("entity_id", ""))).get("surfaces", [])
	for i in mi.mesh.get_surface_count():
		var mat := mi.mesh.surface_get_material(i)
		if mat != null and String(mat.resource_name).contains(want):
			return i
	# Fall back on the sidecar's declared slot order, which is the order the
	# groups were joined in and therefore the order glTF wrote the primitives.
	var at := names.find(want)
	return at if at >= 0 and at < mi.mesh.get_surface_count() else -1


static func mesh_of(body: RigidBody3D) -> MeshInstance3D:
	return _find_mesh(body)


## Paint one surface. `key` names the cached variant; `make` builds it the first
## time anyone asks. Returns false if the entity has no such surface.
static func paint_surface(body: RigidBody3D, want: String, key: String,
		make: Callable) -> bool:
	var mi := _find_mesh(body)
	if mi == null:
		return false
	var idx := surface_index(body, want)
	if idx < 0:
		return false
	if not _surface_mats.has(key):
		var base := mi.mesh.surface_get_material(idx)
		_surface_mats[key] = make.call(base)
	mi.set_surface_override_material(idx, _surface_mats[key])
	return true


## A StandardMaterial3D copy of a baked surface material, or a fresh one if the
## surface has something else on it. Every entity that switches a surface starts
## from the baked material rather than from nothing, so the roughness, metallic
## and specular the Blender script chose survive the switch — only the albedo
## and the emission change.
static func derive_std(base: Material) -> StandardMaterial3D:
	var std := base as StandardMaterial3D
	if std != null:
		return std.duplicate() as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.roughness = 0.35
	return m
