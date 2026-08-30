extends RefCounted
class_name ToolEntity

## THE LOADER FOR THE THINGS TOOLS SPAWN — the wheel, the thruster, the balloon,
## the button, the charge.
##
## These are NOT props and deliberately do not live in `assets/props/`:
##   * the `Props` registry is the 93-prop library, its scenarios count it, and
##     a tool entity appearing in the spawn menu next to the crates would be a
##     lie about what the library is;
##   * an entity carries numbers a prop sidecar has no field for (a wheel's
##     rolling radius, a thruster's nozzle mouth, a button's cap travel);
##   * an entity is MULTI-MATERIAL, which props are forbidden from being (see
##     the header of tools/blender/props_lib.py) because a prop wears one shared
##     `.tres` over its whole mesh.
##
## They export to `assets/entities/` from `tools/blender/tool_*.py` with a
## sidecar of the same SHAPE the prop registry reads, so this file is a thin
## loader rather than a second registry, and anyone who knows one knows both.
##
## SPAWNED ENTITIES ARE IN GROUP `prop` ON PURPOSE, and that is the single most
## useful decision in this file. It means every tool that already exists works on
## them for free and nothing had to be special-cased: the Grip Beam picks up a
## balloon, the Remover deletes a wheel, the Weld tool bolts a thruster to a
## girder, the no-collide and the rope take them as ends, and the dynamite blast
## throws them. A sandbox where the player's own tools stop working the moment
## they point at a thruster is a sandbox with two classes of object in it.
## `entity_id` metadata and the `tool_entity` group tell the entity tools apart
## from library props where it matters.
##
##     ToolEntity.meta("tool_wheel")            -> Dictionary (a copy)
##     ToolEntity.spawn("tool_wheel", xform)    -> RigidBody3D, already in tree

const DIR := "res://assets/entities"
## ...AND THE NPC WAVE'S OWN DIRECTORY. `assets/npc/npc_drone` is exactly this
## kind of asset — multi-material, baked, sidecar of the prop shape, exported by
## `tool_lib.py` — and loading it through here is what puts it in group `prop`
## and therefore makes every tool, undo, cleanup and save/load work on it with
## no code at all (see the header). It lives in its own directory because that
## directory belongs to the wave that made it, not because it is different.
const DIRS := ["res://assets/entities", "res://assets/npc"]
const GROUP := "tool_entity"
const PROP_GROUP := "prop"

## Friction/bounce per physics kind. The four from the prop registry, verbatim so
## an entity resting on a crate behaves like a crate resting on a crate, plus the
## two only an entity is made of. Duplicated rather than imported because
## `scripts/props/prop_registry.gd` belongs to the props wave and this file must
## not reach into it.
const PHYSICS_PROFILE := {
	"wood": {"friction": 0.62, "bounce": 0.06},
	"metal": {"friction": 0.38, "bounce": 0.16},
	"plastic": {"friction": 0.48, "bounce": 0.32},
	"concrete": {"friction": 0.88, "bounce": 0.03},
	## A driven wheel that cannot grip is a wheel that spins on the spot. 1.15
	## against the plaza's 0.88 is a loaded tyre on dry concrete, and it is what
	## keeps four wheels' worth of drive torque under the traction limit rather
	## than over it (see the arithmetic in wheel_link.gd).
	"rubber": {"friction": 1.15, "bounce": 0.05},
	"latex": {"friction": 0.55, "bounce": 0.42},
}

static var _meta: Dictionary = {}
static var _mesh_cache: Dictionary = {}
static var _shape_cache: Dictionary = {}
static var _phys_cache: Dictionary = {}
static var _scanned := false
static var _serial := 0


# =====================================================================
#  the sidecars
# =====================================================================
static func _scan() -> void:
	if _scanned:
		return
	_scanned = true
	for d in DIRS:
		var base := String(d)
		var dir := DirAccess.open(base)
		if dir == null:
			if base == DIR:
				push_error("ToolEntity: cannot open %s - run tools/bin/blend.sh on the tool_*.py scripts, then tools/bin/import.sh" % base)
			continue
		for f in dir.get_files():
			if not f.ends_with(".meta.json"):
				continue
			var text := FileAccess.get_file_as_string("%s/%s" % [base, f])
			var parsed: Variant = JSON.parse_string(text)
			if typeof(parsed) != TYPE_DICTIONARY:
				push_error("ToolEntity: %s is not a JSON object" % f)
				continue
			var m: Dictionary = parsed
			var id := String(m.get("id", f.replace(".meta.json", "")))
			if not ResourceLoader.exists(String(m.get("mesh", ""))):
				push_error("ToolEntity: %s mesh missing: %s - did you run tools/bin/import.sh?"
						% [id, m.get("mesh", "")])
				continue
			_meta[id] = m
	var ids := PackedStringArray(_meta.keys())
	ids.sort()
	print("[ToolEntity] %d entities: %s" % [ids.size(), ", ".join(ids)])


static func list_ids() -> PackedStringArray:
	_scan()
	var ids := PackedStringArray(_meta.keys())
	ids.sort()
	return ids


static func has(id: String) -> bool:
	_scan()
	return _meta.has(id)


static func meta(id: String) -> Dictionary:
	_scan()
	if not _meta.has(id):
		return {}
	return (_meta[id] as Dictionary).duplicate(true)


## One number out of a sidecar, with a default. The tools read their tuned
## geometry (nozzle mouth, cap travel, rolling radius) through here so a change
## in Blender lands in the game without a matching edit in GDScript.
static func num(id: String, key: String, fallback: float) -> float:
	_scan()
	var m: Dictionary = _meta.get(id, {})
	return float(m.get(key, fallback))


## The entity's thinnest collider limb, in metres, straight off the sidecar the
## Blender export wrote. The sidecar grammar here is the prop registry's grammar
## (see the header), so this is `Props.min_collider_limb()` reading an entity's
## copy of the same fields — public because `prop_tunnel` must not have to
## re-derive it from a copy of this arithmetic.
static func min_collider_limb(id: String) -> float:
	_scan()
	if not _meta.has(id):
		return 1.0
	var m: Dictionary = _meta[id]
	var spec: Dictionary = m.get("collision", {})
	var out := 1e9
	if String(spec.get("shape", "")) == "compound":
		for part in spec.get("parts", []):
			out = minf(out, _limb_of(m, part as Dictionary))
	else:
		out = _limb_of(m, spec)
	return 1.0 if out > 1e8 else out


static func _limb_of(m: Dictionary, spec: Dictionary) -> float:
	match String(spec.get("shape", "box")):
		"box":
			var s: Array = spec.get("size", m.get("size", [1.0, 1.0, 1.0]))
			return minf(float(s[0]), minf(float(s[1]), float(s[2])))
		"cylinder":
			return minf(2.0 * float(spec.get("radius", 0.5)),
					float(spec.get("height", 1.0)))
		"sphere":
			return 2.0 * float(spec.get("radius", 0.5))
		_:
			# A convex hull has no limb to read, so the mesh envelope stands in.
			var sz: Array = m.get("size", [1.0, 1.0, 1.0])
			return minf(float(sz[0]), minf(float(sz[1]), float(sz[2])))


## The same question `Props.needs_ccd()` answers, against the same threshold.
static func needs_ccd(id: String) -> bool:
	return min_collider_limb(id) < Props.CCD_MIN_LIMB


static func point(id: String, key: String, fallback: Vector3) -> Vector3:
	_scan()
	var m: Dictionary = _meta.get(id, {})
	var v: Variant = m.get(key, null)
	if v is Array and (v as Array).size() == 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return fallback


# =====================================================================
#  spawning
# =====================================================================
## Build a live entity body. `xform` places its ORIGIN, which the export
## convention puts at the bounding-box centre — and whose local +X is the
## surface normal it is meant to be mounted along (see the header of
## tools/blender/tool_wheel.py; every entity in this game shares that rule).
static func spawn(id: String, xform: Transform3D, host: Node,
		mass_scale: float = 1.0) -> RigidBody3D:
	_scan()
	if not _meta.has(id):
		push_error("ToolEntity.spawn: unknown entity '%s'" % id)
		return null
	var m: Dictionary = _meta[id]
	var kind := String(m.get("material", "metal"))

	var body := RigidBody3D.new()
	_serial += 1
	body.name = "%s_%03d" % [id, _serial]
	body.mass = maxf(float(m.get("mass", 1.0)) * mass_scale, 0.05)
	body.physics_material_override = _physics_material(kind)
	body.can_sleep = true
	# AN ENTITY THAT FALLS MUST NOT END UP INSIDE THE WORLD EITHER.
	#
	# The tunnelling wave armed `Props.spawn()` and said in its own handoff that
	# it had not armed this file. That gap was not small: measured off the live
	# sidecars, **8 of the 10 entities in the game have a collider limb under
	# `Props.CCD_MIN_LIMB`**, and seven of them are under the 0.200 m cliff that
	# wave MEASURED — a chair leg is **0.055 m** and a lamp's column **0.060 m**,
	# against a plank of 0.120 m that went clean through a 0.14 m deck in its
	# ladder. A 9.5 m drop moves a body 0.227 m in one 1/60 s step.
	#
	#     ent_chair 0.055   ent_lamp 0.060   tool_button 0.100
	#     tool_thruster 0.130   tool_dynamite 0.141   tool_wheel 0.160
	#     ent_radio 0.180   npc_drone 0.290 | ent_barrel_explosive 0.600
	#     tool_balloon 0.620
	#
	# THE GATE IS `Props.CCD_MIN_LIMB` ITSELF, not a copy of the number. This
	# file duplicates `PHYSICS_PROFILE` on purpose (see its header) because those
	# are per-material facts an entity extends with two kinds of its own; a CCD
	# threshold is a BALANCE constant with a measured floor (the 0.200 m cliff)
	# and a measured ceiling (stacking's 0.472 m), and this repository has twice
	# paid for a second copy of a balance constant — `IDLE_BRAKE` riding on
	# `TORQUE_DEFAULT`, and the thruster's FX gain riding on its power. One
	# number, one place, or a wave that moves the floor arms the props and leaves
	# the wheels behind.
	body.continuous_cd = needs_ccd(id)
	# The prop registry's stack damping is deliberately NOT copied here. Its
	# 0.5 angular damp exists to stop a settled pile of thin props ringing, and
	# it halves a free spin in 1.4 s — which is the exact opposite of what the
	# one body in this game whose job is to keep turning wants. Each link sets
	# its own; see wheel_link.gd and balloon_link.gd, which both argue for
	# theirs.
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_COMBINE
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_COMBINE
	body.linear_damp = 0.05
	body.angular_damp = 0.10
	body.add_to_group(GROUP)
	body.add_to_group(PROP_GROUP)     # see the header: every existing tool works
	body.set_meta("entity_id", id)
	body.set_meta("prop_id", id)
	body.set_meta("material_kind", kind)
	body.set_meta("prop_meta", m)

	var mi := _mesh_instance(id, m)
	if mi != null:
		body.add_child(mi)
	_add_colliders(body, id, m)

	var parent := host
	if parent == null:
		push_error("ToolEntity.spawn: no parent for '%s'" % id)
		body.free()
		return null
	parent.add_child(body)
	body.global_transform = xform
	return body


## Every live entity, whoever spawned it.
static func all(tree: SceneTree) -> Array:
	return tree.get_nodes_in_group(GROUP)


static func id_of(body: Node) -> String:
	if body == null or not is_instance_valid(body) or not body.has_meta("entity_id"):
		return ""
	return String(body.get_meta("entity_id"))


static func is_entity(body: Node, id: String = "") -> bool:
	var got := id_of(body)
	return got != "" and (id == "" or got == id)


# =====================================================================
#  mesh + materials
# =====================================================================
## The entity's whole mesh as ONE MeshInstance3D with several surfaces — which
## is what lets `SandboxTool.ghost_of_body()` and the Remover's collapse copy an
## entity wholesale, exactly as they do a prop.
##
## SHARED MATERIALS WHERE THERE IS ONE. The sidecar's `shared_materials` maps a
## baked Blender material name to the game's shared `.tres`, and a surface whose
## material carries that name gets the real shared resource as a SURFACE
## OVERRIDE (§9: instance-level overrides of shared materials, never a duplicate
## per object). So an entity's steel is the same Material object as every steel
## prop in the yard. If the glTF round trip loses a name nothing happens and the
## baked material stands, which is already tuned to render the same hex — this
## is an upgrade, never a dependency.
static func _mesh_instance(id: String, m: Dictionary) -> MeshInstance3D:
	var entry := _mesh_entry(id, m)
	var mesh: Mesh = entry.get("mesh")
	if mesh == null:
		return null
	var mi := MeshInstance3D.new()
	mi.name = "mesh"
	mi.mesh = mesh
	mi.transform = entry.get("xform", Transform3D.IDENTITY)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON   # hard rule 7
	var shared: Dictionary = m.get("shared_materials", {})
	if not shared.is_empty():
		for i in mesh.get_surface_count():
			var sm := mesh.surface_get_material(i)
			if sm == null:
				continue
			var key := _material_key(sm.resource_name)
			if key != "" and shared.has(key):
				var path := String(shared[key])
				if ResourceLoader.exists(path):
					mi.set_surface_override_material(i, load(path))
	return mi


## Blender names the material `ent_metal`; the glTF importer may hand it back as
## `ent_metal`, `ent_metal_001` or with the mesh name appended. This reduces it
## to the GROUP NAME — `metal`, `plastic_r`, `cord` — which is the key
## `tool_lib.emit()` writes into the sidecar's `shared_materials`.
##
## TWO BUGS LIVED HERE AND BETWEEN THEM NO ENTITY IN THE GAME HAD EVER PICKED UP
## A SHARED `.tres`. The sidecar map is keyed by the GROUP name and this returned
## the `ent_`-PREFIXED name, so `shared.has(key)` was false for every surface of
## every entity — ten of them, silently wearing their baked Blender materials
## instead of the game's own §5 material set. And the pattern was
## `^(ent_[a-z]+)`, which stops at the first underscore, so even with the prefix
## agreed the two-word groups (`plastic_r`) would still have missed. The vehicle
## wave found the first of those and worked around it rather than fixing it.
##
## The pattern now takes letters and inner underscores and stops at the first
## digit or dot, which is exactly where a Blender/Godot uniquifying suffix
## (".001", "_001") starts.
static func _material_key(n: String) -> String:
	var idx := n.find("ent_")
	if idx < 0:
		return ""
	var tail := n.substr(idx + 4)
	var re := RegEx.new()
	re.compile("^([a-z]+(?:_[a-z]+)*)")
	var mt := re.search(tail)
	return mt.get_string(1) if mt != null else ""


static func _mesh_entry(id: String, m: Dictionary) -> Dictionary:
	if _mesh_cache.has(id):
		return _mesh_cache[id]
	var entry := {"mesh": null, "xform": Transform3D.IDENTITY}
	var packed: PackedScene = load(String(m.get("mesh", "")))
	if packed != null:
		var root: Node = packed.instantiate()
		entry = _find_mesh(root, Transform3D.IDENTITY)
		if entry.get("mesh") == null:
			push_error("ToolEntity: no MeshInstance3D inside %s" % id)
		root.free()
	_mesh_cache[id] = entry
	return entry


static func _find_mesh(node: Node, accum: Transform3D) -> Dictionary:
	var here := accum
	if node is Node3D:
		here = accum * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return {"mesh": (node as MeshInstance3D).mesh, "xform": here}
	for c in node.get_children():
		var r := _find_mesh(c, here)
		if r.get("mesh") != null:
			return r
	return {"mesh": null, "xform": Transform3D.IDENTITY}


static func _physics_material(kind: String) -> PhysicsMaterial:
	if not _phys_cache.has(kind):
		var p := PhysicsMaterial.new()
		var profile: Dictionary = PHYSICS_PROFILE.get(kind, {"friction": 0.6, "bounce": 0.05})
		p.friction = profile["friction"]
		p.bounce = profile["bounce"]
		p.rough = kind == "concrete" or kind == "rubber"
		_phys_cache[kind] = p
	return _phys_cache[kind]


# =====================================================================
#  colliders — the same sidecar grammar the prop registry reads
# =====================================================================
static func _add_colliders(body: RigidBody3D, id: String, m: Dictionary) -> void:
	var spec: Dictionary = m.get("collision", {"shape": "box"})
	if String(spec.get("shape", "box")) == "compound":
		var parts: Array = spec.get("parts", [])
		for i in parts.size():
			var cs := CollisionShape3D.new()
			cs.name = "col" if i == 0 else "col_%d" % i
			cs.shape = _sub_shape("%s#%d" % [id, i], id, m, parts[i])
			_place(cs, parts[i])
			body.add_child(cs)
		return
	var single := CollisionShape3D.new()
	single.name = "col"
	single.shape = _sub_shape(id, id, m, spec)
	_place(single, spec)
	body.add_child(single)


static func _place(cs: CollisionShape3D, spec: Dictionary) -> void:
	var off: Variant = spec.get("offset", null)
	if off is Array and (off as Array).size() == 3:
		cs.position = Vector3(off[0], off[1], off[2])
	var rot: Variant = spec.get("rot", null)
	if rot is Array and (rot as Array).size() == 3:
		cs.rotation = Vector3(deg_to_rad(rot[0]), deg_to_rad(rot[1]), deg_to_rad(rot[2]))


static func _sub_shape(cache_key: String, id: String, m: Dictionary,
		spec: Dictionary) -> Shape3D:
	if _shape_cache.has(cache_key):
		return _shape_cache[cache_key]
	var shape: Shape3D = null
	match String(spec.get("shape", "box")):
		"box":
			var s: Array = spec.get("size", m.get("size", [1.0, 1.0, 1.0]))
			var b := BoxShape3D.new()
			b.size = Vector3(float(s[0]), float(s[1]), float(s[2]))
			shape = b
		"cylinder":
			var c := CylinderShape3D.new()
			c.radius = float(spec.get("radius", 0.5))
			c.height = float(spec.get("height", 1.0))
			shape = c
		"sphere":
			var sp := SphereShape3D.new()
			sp.radius = float(spec.get("radius", 0.5))
			shape = sp
		"convex":
			var mesh: Mesh = _mesh_entry(id, m).get("mesh")
			if mesh != null:
				shape = mesh.create_convex_shape(true, false)
		_:
			push_error("ToolEntity: %s has unknown collision shape '%s'"
					% [id, spec.get("shape", "")])
	if shape == null:
		push_error("ToolEntity: %s falling back to a unit box collider" % id)
		var fb := BoxShape3D.new()
		fb.size = Vector3.ONE
		shape = fb
	_shape_cache[cache_key] = shape
	return shape
