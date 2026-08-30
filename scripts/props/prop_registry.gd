extends Node

## Autoload `Props` — the ONE way a physics prop enters the world.
##
## At startup it scans `assets/props/*.meta.json` (written by the Blender export
## scripts in tools/blender/) and caches, per prop: its mesh, its collision shape
## spec, its mass and its material kind. `spawn()` then assembles a RigidBody3D
## that agrees with all four.
##
## Nothing else in the game should ever `new()` a RigidBody3D for a prop: every
## later system (spawn menu, duplicator, save/load, undo) goes through here, so
## props are guaranteed to be in the `prop` group and to carry `prop_id` and
## `material_kind` metadata that tools can query.
##
##     Props.list_props()            -> PackedStringArray of ids
##     Props.prop_meta(id)           -> Dictionary (a copy; mutate freely)
##     Props.spawn(id, transform)    -> RigidBody3D, already in the tree
##     Props.props_in_family(family) -> PackedStringArray ("crate", "barrel",
##                                      "girder", "pipe", "plank", "furniture",
##                                      "road", "sphere", "ramp", "vehicle")
##
## (The metadata accessor is `prop_meta`, not `get_meta`: every Node already has
## Object.get_meta(StringName, Variant), and GDScript refuses to let a script
## override a native method.)
##
## NOTE: the sidecars are plain .json next to the .glb. Running from source that
## is all that is needed; an exported build must add "*.meta.json" to the export
## filter or this scan comes back empty.

const PROP_DIR := "res://assets/props"
const PROP_GROUP := "prop"

## The collider kinds a sidecar may name for a single shape. "compound" wraps a
## list of these; see _add_colliders().
const KNOWN_SHAPES := ["box", "cylinder", "sphere", "convex"]

## See the note in spawn(): these are what stop a settled stack micro-jittering.
const LINEAR_DAMP := 0.1
const ANGULAR_DAMP := 0.5

## WHY PROPS STACK, AND WHY IT IS NOT CONFIGURED HERE.
##
## Nothing in this file makes a crate stay on a crate. The setting that does is
## `physics/3d/solver/solver_iterations` in project.godot, raised from Godot's
## default 16 to 96.
##
## Sixteen iterations is enough for one dynamic body resting on the STATIC world
## and nowhere near enough for a dynamic body resting on a dynamic body resting
## on the static world. Measured on these props at 16: a 74.8 kg 1 m wood crate
## dropped 0.30 m onto the dead centre of a 216.8 kg 1.5 m crate OVERLAPPED it by
## 0.111 m at the worst frame, the pair rocked to 16.5 deg while that overlap was
## being pushed out, and the top crate slid 0.53 m down the tilting lid while the
## base was shoved 0.21 m across the plaza. A four-high tower fell over
## completely. The same crate dropped on the plaza moved 0.000 m, which is why it
## looked like a prop-on-prop bug rather than a solver setting.
##
## At 96 the same drop lands 0.000 m off centre and the tower drifts 0.018 m.
## The knee for THAT pair is 20, but it is a bad number to ship: a 223 kg steel
## crate on a 217 kg wood one is still 1.68 m off at 48 iterations and 0.011 m at
## 64, a base that was woken four frames earlier needs 48, and 96 is also where a
## settling twelve-prop pile is FASTEST (6.7 s against 11.9 s at 32).
## `tests/scenarios/stacking.gd` carries the sweep, the numbers, the eliminated
## suspects and a calibration section that puts 16 back and shows the bar missed.
##
## Every knob in THIS file was swept as a suspect and none of them is the cause —
## in particular, deleting LINEAR_DAMP/ANGULAR_DAMP entirely changes the slide
## from 0.528 m to 0.532 m. They are still here for the reason they were added
## (the settled-pile limit cycle below), not for stacking.

## WHICH PROPS GET CONTINUOUS COLLISION DETECTION, AND WHY IT IS NOT ALL OF THEM.
##
## A prop can only be stepped clean past a surface if it is THIN: the step has to
## cover the prop's own thickness AND the surface's before discrete collision can
## miss the pair entirely. So the gate is the prop's THINNEST COLLIDER LIMB, not
## its bounding box — a chair, a shelf and a desk are all metre-scale props with
## 20 mm limbs, and every one of them tunnels.
##
## 0.40 m IS THE MIDDLE OF A WINDOW WITH A MEASURED FLOOR AND A MEASURED CEILING.
##
##   FLOOR — `tests/scenarios/prop_tunnel.gd` section 6 drops a ladder of
##   thirteen props of rising thinnest-limb, 0.120 m to 0.472 m, from 20 m onto
##   a 0.14 m deck with CCD OFF, and reads off where the cliff actually is:
##   **0.200 m** (`prop_girder_metal_short`), with everything above it holding.
##   The arithmetic alone predicts 0.154 m (0.294 m of step less the deck); the
##   world is worse than the arithmetic because a prop that lands on an edge or a
##   corner presents less than its limb. That is exactly why the number is
##   measured and not derived. 0.40 is **2.0x** it, and it also clears one whole
##   step at the game's own stated ceiling (`GripBeam.MAX_SPEED` 18 m/s = 0.300 m
##   a step, which `grip_tunnel` fences every carry against).
##
##   CEILING — turning it on for EVERYTHING was tried first and shipped for
##   exactly one measurement: `tests/scenarios/stacking.gd` went **38/38 ->
##   35/3**. CCD grows a body's broadphase AABB by its motion, which changes
##   which pairs exist and in what order they are solved, and three of stacking's
##   cases are knife-edges that re-roll on that alone — above all the crate
##   balanced on the plaza's CORNER, whose centre of mass sits exactly over the
##   corner point (0.5409 m off and the base shoved 0.2107 m, against 0.0000 m).
##   Not one of those props is thin: the thinnest limb among them is the tote's
##   **0.472 m**. Anything at or under that puts all three back untouched.
##
## So the window is [0.200, 0.472] and this sits in it with margin at both ends.
## `prop_tunnel` asserts both walls every run, off the live library, so a later
## wave that adds a thinner prop or tightens this for performance is told.
const CCD_MIN_LIMB := 0.40

## Friction/bounce per material kind. These are the physical half of hard rule 5
## ("materials are honest"): the same kinds that pick the albedo pick the feel.
const PHYSICS_PROFILE := {
	"wood": {"friction": 0.62, "bounce": 0.06},
	"metal": {"friction": 0.38, "bounce": 0.16},
	"plastic": {"friction": 0.48, "bounce": 0.32},
	"concrete": {"friction": 0.88, "bounce": 0.03},
}

## Shared prop materials (§9: props share materials, they never get a new
## resource each). A prop whose sidecar sets "shared_material": false keeps
## whatever its .glb baked instead.
##
## TINTS. §3 gives plastic three hues and the yard has painted steel in it, so a
## sidecar may carry "tint": "#3d6ec9". That does NOT get its own .tres. The
## tinted variant is derived once, at runtime, from the kind's shared resource
## and cached in `_mat_cache` under "<kind>|<hex>", then hung on the prop's
## MeshInstance3D as a `material_override` — an instance-level override of a
## shared material, which is exactly what §9 asks for. Every blue barrel, blue
## pipe and blue tote in the world therefore points at ONE Material, and the
## whole library needs at most 4 kinds + 3 hues = 7 material objects however
## many hundred props are spawned. Only `albedo_color` is touched: roughness,
## metallic and the metal specular argument stay whatever the .tres committed.
## THE PROP ALBEDO TEXTURES ARE NEUTRAL MULTIPLIERS, SO EVERY COLOUR PAYS A GAIN.
##
## tools/blender/prop_textures.py generates one albedo map per material kind
## (§5: planked wood, brushed metal, moulded plastic, speckled concrete). Those
## maps may not carry a colour, because §3 gives plastic three hues, the sidecars
## carry tints and the Colour tool paints any prop any palette colour — all of it
## by setting `albedo_color` on an instance override of the shared material (§9).
## A texture that carried the colour would render a blue barrel as blue x red.
##
## So each map is a per-channel LINEAR multiplier whose mean is fitted to exactly
## 0.80, and the colour lives entirely in `albedo_color`. Each .tres already has
## its own albedo pre-divided by that mean. A TINT does not: it arrives as a raw
## §3 hex, so it has to be multiplied by the same reciprocal here, or a blue
## barrel renders 20% dark next to an untinted grey one that does not.
##
## 1 / 0.80 = 1.25, and it is applied in LINEAR space because that is the space
## the shader multiplies in. Godot linearises albedo_color, so the result is
## re-encoded on the way back out.
const TEXTURE_GAIN := 1.25

const SHARED_MATERIAL := {
	"wood": "res://assets/materials/mat_prop_wood.tres",
	"metal": "res://assets/materials/mat_prop_metal.tres",
	"plastic": "res://assets/materials/mat_prop_plastic.tres",
	"concrete": "res://assets/materials/mat_prop_concrete.tres",
}

var _meta: Dictionary = {}          # id -> Dictionary
var _ids: PackedStringArray = []
var _mesh_cache: Dictionary = {}    # id -> {mesh, xform}
var _shape_cache: Dictionary = {}   # id -> Shape3D
var _phys_cache: Dictionary = {}    # kind -> PhysicsMaterial
var _mat_cache: Dictionary = {}     # kind -> Material
var _thin_cache: Dictionary = {}   # id -> thinnest collider limb, metres
var _serial := 0
## How much grip the world has right now. 1.0 is dry; the rain sets it to
## `YardEnv.RAIN_FRICTION`. See set_friction_scale().
var _friction_scale := 1.0

## EVERY PROP THAT ENTERS THE WORLD ANNOUNCES ITSELF. The undo stack has to know
## that a spawn happened without the spawner having to remember to tell it, and
## polling the `prop` group every frame to diff it would be both slower and a
## lie about ordering. One signal on the one spawn path covers the spawn menu,
## the scenarios and anything a later wave adds. Emitted AFTER the body is in the
## tree at its final transform, so a listener can read it.
signal spawned(body: RigidBody3D, id: String)


func _ready() -> void:
	_scan()


# ------------------------------------------------------------------- scan ----
func _scan() -> void:
	_meta.clear()
	var dir := DirAccess.open(PROP_DIR)
	if dir == null:
		push_error("Props: cannot open %s" % PROP_DIR)
		return
	for f in dir.get_files():
		if not f.ends_with(".meta.json"):
			continue
		var path := "%s/%s" % [PROP_DIR, f]
		var text := FileAccess.get_file_as_string(path)
		if text.is_empty():
			push_error("Props: empty sidecar %s" % path)
			continue
		var parsed: Variant = JSON.parse_string(text)
		if typeof(parsed) != TYPE_DICTIONARY:
			push_error("Props: %s is not a JSON object" % path)
			continue
		var m: Dictionary = parsed
		var id: String = m.get("id", f.replace(".meta.json", ""))
		if not _validate(id, m):
			continue
		m["id"] = id
		_meta[id] = m
	_ids = PackedStringArray(_meta.keys())
	_ids.sort()
	# 90-odd ids is a wall of text in every log; report the shape of the library
	# instead. `Props.props_in_family()` is there when you want the names.
	var per_family := {}
	var per_kind := {}
	for id in _ids:
		var mm: Dictionary = _meta[id]
		var fam := String(mm.get("family", "misc"))
		per_family[fam] = int(per_family.get(fam, 0)) + 1
		per_kind[mm["material"]] = int(per_kind.get(mm["material"], 0)) + 1
	var fparts := PackedStringArray()
	for k in families():
		fparts.append("%s x%d" % [k, per_family[k]])
	var kparts := PackedStringArray()
	for k in ["wood", "metal", "plastic", "concrete"]:
		if per_kind.has(k):
			kparts.append("%s x%d" % [k, per_kind[k]])
	print("[Props] %d props | %s | %s" % [_ids.size(), ", ".join(fparts), ", ".join(kparts)])


func _validate(id: String, m: Dictionary) -> bool:
	for key in ["mesh", "material", "mass", "collision"]:
		if not m.has(key):
			push_error("Props: %s sidecar is missing '%s'" % [id, key])
			return false
	if not PHYSICS_PROFILE.has(m["material"]):
		push_error("Props: %s has unknown material kind '%s'" % [id, m["material"]])
		return false
	if float(m["mass"]) <= 0.0:
		push_error("Props: %s has non-positive mass" % id)
		return false
	if not ResourceLoader.exists(m["mesh"]):
		push_error("Props: %s mesh missing: %s (did you run tools/bin/import.sh?)"
				% [id, m["mesh"]])
		return false
	if typeof(m["collision"]) != TYPE_DICTIONARY:
		push_error("Props: %s collision spec is not an object" % id)
		return false
	var spec: Dictionary = m["collision"]
	var shape_kind := String(spec.get("shape", ""))
	if shape_kind == "compound":
		var parts: Variant = spec.get("parts", null)
		if not (parts is Array) or (parts as Array).is_empty():
			push_error("Props: %s is a compound with no parts" % id)
			return false
		for p in parts:
			if String((p as Dictionary).get("shape", "")) not in KNOWN_SHAPES:
				push_error("Props: %s has a compound part with an unknown shape" % id)
				return false
	elif shape_kind not in KNOWN_SHAPES:
		push_error("Props: %s has unknown collision shape '%s'" % [id, shape_kind])
		return false
	return true


# -------------------------------------------------------------- public api ---
func list_props() -> PackedStringArray:
	return _ids.duplicate()


func has_prop(id: String) -> bool:
	return _meta.has(id)


func prop_meta(id: String) -> Dictionary:
	if not _meta.has(id):
		return {}
	return (_meta[id] as Dictionary).duplicate(true)


## Ids in one family, sorted. The families are set by the Blender family scripts
## (tools/blender/props_*.py) and are what a spawn menu's category tabs want.
func props_in_family(family: String) -> PackedStringArray:
	var out := PackedStringArray()
	for id in _ids:
		if String((_meta[id] as Dictionary).get("family", "misc")) == family:
			out.append(id)
	return out


## Every family present, sorted.
func families() -> PackedStringArray:
	var seen := {}
	for id in _ids:
		seen[String((_meta[id] as Dictionary).get("family", "misc"))] = true
	var out := PackedStringArray(seen.keys())
	out.sort()
	return out


## Build a live physics prop. `xform` places the prop's ORIGIN, which the export
## convention puts at the bounding-box centre — so to rest a prop on a surface at
## height `y`, spawn it at `y + prop_meta(id).half_height`.
## Defaults to parenting under a "PropRoot" node in the running scene if there is
## one, otherwise under the scene root.
func spawn(id: String, xform: Transform3D = Transform3D.IDENTITY,
		parent: Node = null) -> RigidBody3D:
	if not _meta.has(id):
		push_error("Props.spawn: unknown prop '%s'" % id)
		return null
	var m: Dictionary = _meta[id]
	var kind: String = m["material"]

	var body := RigidBody3D.new()
	_serial += 1
	body.name = "%s_%03d" % [id, _serial]
	body.mass = float(m["mass"])
	body.physics_material_override = _physics_material(kind)
	body.can_sleep = true
	# A PROP THAT SIMPLY FALLS MUST NOT END UP INSIDE THE WORLD.
	#
	# `GripBeam` has turned this on for the prop it is CARRYING since the day it
	# was written, because 18 m/s is 0.30 m in one 1/60 s step and a swung crate
	# would go through a wall. Nothing did it for a prop that is merely DROPPED,
	# and dropping is the commonest thing that happens to a prop in this game.
	#
	# THE ARITHMETIC. A body in free fall from `h` metres arrives at sqrt(2gh)
	# and covers that over 1/60 s: 0.073 m from 1 m, 0.121 m from 3 m, 0.227 m
	# from 9.5 m, 0.294 m from 20 m. **45 of the 93 props in this library have a
	# collider limb thinner than 0.227 m** and the thinnest — an 18 mm sheet — is
	# out-stepped by a 6 cm drop. Discrete collision only sees the frames it is
	# given, so a prop whose whole thickness fits between two frames can be above
	# a surface at frame n and below it at frame n+1 with no overlap ever
	# reported, and nothing then puts it back.
	#
	# MEASURED, `tests/scenarios/prop_tunnel.gd` section 5, which reintroduces
	# the defect on every run: dropped 20 m onto a 0.14 m deck with 11.8 m of
	# clear air under it, **eight of ten thin props go clean through and land on
	# the plaza**. With this line, none of them do. A 119 kg 65 mm chassis plate
	# dropped 9.5 m onto the white block's roof slab ended 3.68 m BELOW it,
	# through 0.30 m of static concrete; now it lands on the roof and stays.
	#
	# Which props this arms, and why not all of them, is the block comment on
	# `CCD_MIN_LIMB` above — it has a measured floor and a measured ceiling.
	#
	# WHAT IT COSTS. Nothing measurable. §9's budget rig — 150 props raining onto
	# the plaza, vsync off — reads **avg 5.99 -> 6.00 ms, p95 7.55 -> 7.65 ms,
	# physics step 1.776 -> 1.774 ms**, because GodotPhysics3D gates its own CCD
	# per shape PAIR: `GodotBodyPair3D::_test_ccd` early-outs unless the motion
	# this step exceeds 0.3x the shape's own extent along it, so the cast only
	# ever runs on the frames that need it.
	body.continuous_cd = _needs_ccd(id)
	# STACK DAMPING - measured, not taste. Without it a 12-prop plaza pile never
	# comes to rest: the heavy props park at ~0.00005 m/s but the light thin ones
	# (a 2.0 x 0.05 x 0.3 m plank, a cylinder barrel) sit in a solver limit cycle
	# at ~0.4 m/s and ~1.3 rad/s FOREVER, oscillating in place rather than
	# travelling, and because Godot sleeps whole contact islands those two keep
	# all twelve bodies awake indefinitely. Measured with these values instead:
	# every body in the same pile is asleep within 6 s and moves 0.00000 m after
	# that. 0.1/0.5 is the gentlest pair tested that gets there - a thrown crate
	# still loses only ~10% of its speed per second, so nothing about a
	# contraption's behaviour is dulled, but a stack stops ringing.
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_COMBINE
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_COMBINE
	body.linear_damp = LINEAR_DAMP
	body.angular_damp = ANGULAR_DAMP
	body.add_to_group(PROP_GROUP)
	body.set_meta("prop_id", id)
	body.set_meta("material_kind", kind)
	body.set_meta("prop_meta", m)

	var entry := _mesh_entry(id)
	if entry.mesh != null:
		var mi := MeshInstance3D.new()
		mi.name = "mesh"
		mi.mesh = entry.mesh
		mi.transform = entry.xform
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON  # hard rule 7
		if bool(m.get("shared_material", true)):
			var shared := _shared_material(kind, String(m.get("tint", "")))
			if shared != null:
				mi.material_override = shared
		body.add_child(mi)

	_add_colliders(body, id, m)

	var host := parent
	if host == null:
		var scene := get_tree().current_scene
		host = scene.get_node_or_null("PropRoot") if scene != null else null
		if host == null:
			host = scene
	if host == null:
		push_error("Props.spawn: no parent to attach '%s' to" % id)
		body.free()
		return null
	host.add_child(body)
	body.global_transform = xform
	spawned.emit(body, id)
	return body


## Every live prop, whoever spawned it.
func all_props() -> Array:
	return get_tree().get_nodes_in_group(PROP_GROUP)


## THE TWO CACHES, OPENED UP — because a second cache is a second blue.
## The C context menu re-materials and re-tints a prop that is already in the
## world, and a save/load restores one that was. Both need exactly the resources
## `spawn()` would have handed the prop, out of the SAME caches: §9 asks for one
## Material per (kind, hue) in the whole game, and a caller that built its own
## StandardMaterial3D would quietly double every one of them. These two are
## thin, deliberate accessors for `_shared_material()` / `_physics_material()`
## and add no state of their own.
func shared_material(kind: String, tint: String = "") -> Material:
	return _shared_material(kind, tint)


func physics_material(kind: String) -> PhysicsMaterial:
	return _physics_material(kind)


## HOW WET THE WORLD IS, as one multiplier on every prop's friction.
##
## `YardEnv` calls this with `YardEnv.RAIN_FRICTION` when it starts raining and
## with `1.0` when it stops. It works because §5's "materials are honest" was
## implemented by SHARING one PhysicsMaterial per material kind (see
## `_physics_material`): there are four of them in the whole game, every prop
## in the world points at the one for its kind, and writing `friction` on it
## reaches all 150 of them on the next physics frame with no iteration and no
## per-body state to get out of sync.
##
## Each value is recomputed from `PHYSICS_PROFILE` rather than scaled from
## whatever it currently holds, so `set_friction_scale(1.0)` restores the
## authored floats exactly — not "back to about 0.62" but back to the same
## float — however many times it has been called in between. `bounce` is
## untouched: water on concrete does not make a crate bouncier.
func set_friction_scale(f: float) -> void:
	_friction_scale = maxf(f, 0.0)
	for kind in PHYSICS_PROFILE:
		if _phys_cache.has(kind):
			var profile: Dictionary = PHYSICS_PROFILE[kind]
			(_phys_cache[kind] as PhysicsMaterial).friction = \
					float(profile["friction"]) * _friction_scale


## What the last call set. 1.0 is dry.
func friction_scale() -> float:
	return _friction_scale


# --------------------------------------------------------------- internals ---
func _physics_material(kind: String) -> PhysicsMaterial:
	if not _phys_cache.has(kind):
		var p := PhysicsMaterial.new()
		var profile: Dictionary = PHYSICS_PROFILE.get(kind, {"friction": 0.6, "bounce": 0.05})
		# `_friction_scale` is applied HERE as well as in set_friction_scale(),
		# because the cache is lazy: the first plastic prop of the session may
		# well be spawned after it started raining, and a prop that arrived in
		# the rain must be as slippery as the ones already out in it.
		p.friction = float(profile["friction"]) * _friction_scale
		p.bounce = profile["bounce"]
		p.rough = kind == "concrete"
		_phys_cache[kind] = p
	return _phys_cache[kind]


func _shared_material(kind: String, tint: String = "") -> Material:
	var key := kind if tint.is_empty() else "%s|%s" % [kind, tint]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var path: String = SHARED_MATERIAL.get(kind, "")
	var base: Material = load(path) if path != "" and ResourceLoader.exists(path) else null
	if tint.is_empty() or base == null:
		_mat_cache[key] = base
		return base
	# One derived resource per (kind, hue), shared by every prop that asks for
	# it — see the comment on SHARED_MATERIAL. Never written to disk.
	var derived := (base as StandardMaterial3D).duplicate() as StandardMaterial3D
	derived.resource_name = "%s_tint_%s" % [(base as Resource).resource_name, tint.substr(1)]
	derived.albedo_color = tinted_albedo(tint)
	_mat_cache[key] = derived
	return derived


## A §3 hex as an `albedo_color`, carrying TEXTURE_GAIN. Public because the
## spawn menu's thumbnail renderer derives the same tinted variants and has to
## agree with what the world will show, and because anything else that ever
## paints a prop must go through one place (see TEXTURE_GAIN).
static func tinted_albedo(hex: String) -> Color:
	var lin := Color(hex).srgb_to_linear()
	return Color(minf(lin.r * TEXTURE_GAIN, 1.0), minf(lin.g * TEXTURE_GAIN, 1.0),
			minf(lin.b * TEXTURE_GAIN, 1.0), 1.0).linear_to_srgb()


## Pull the Mesh resource straight out of the .glb rather than instancing its
## scene, so a spawned prop is RigidBody3D -> MeshInstance3D + CollisionShape3D
## with no imported wrapper nodes in between.
func _mesh_entry(id: String) -> Dictionary:
	if _mesh_cache.has(id):
		return _mesh_cache[id]
	var entry := {"mesh": null, "xform": Transform3D.IDENTITY}
	var packed: PackedScene = load((_meta[id] as Dictionary)["mesh"])
	if packed != null:
		var root: Node = packed.instantiate()
		var found := _find_mesh(root, Transform3D.IDENTITY)
		if found.mesh == null:
			push_error("Props: no MeshInstance3D inside %s" % id)
		entry = found
		root.free()
	_mesh_cache[id] = entry
	return entry


func _find_mesh(node: Node, accum: Transform3D) -> Dictionary:
	var here := accum
	if node is Node3D:
		here = accum * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return {"mesh": (node as MeshInstance3D).mesh, "xform": here}
	for c in node.get_children():
		var r := _find_mesh(c, here)
		if r.mesh != null:
			return r
	return {"mesh": null, "xform": Transform3D.IDENTITY}


## Hang the prop's collider(s) on the body.
##
## A prop's sidecar carries ONE of:
##   {"shape": "box"|"cylinder"|"sphere"|"convex", ...}   - a single collider
##   {"shape": "compound", "parts": [ <single specs> ]}   - several
##
## `compound` exists because a single envelope box is a lie for a lot of the
## library: a table whose collider is a solid 1.6 x 0.9 x 0.75 m block is a table
## you cannot slide a crate under, an L-shaped road corner would have its notch
## filled in, and a pipe elbow would collide as a cube. Those props ship a list
## of boxes/cylinders instead, one per limb, which is still §7's "simple
## collision shapes" — several boxes are far cheaper for the solver than one
## 32-vertex hull.
##
## Every part may carry "offset" (metres, prop-local) and "rot" (degrees, XYZ
## Euler). `rot` matters for CYLINDERS: Godot's CylinderShape3D always runs
## along its own +Y, so a pipe lying along the prop's X needs [0, 0, 90] or it
## collides as a capsule standing on end through the middle of the mesh. The
## Blender side (tools/blender/props_lib.py) emits these; nothing is hand-typed.
func _add_colliders(body: RigidBody3D, id: String, m: Dictionary) -> void:
	var spec: Dictionary = m["collision"]
	if String(spec.get("shape", "box")) == "compound":
		var parts: Array = spec.get("parts", [])
		if parts.is_empty():
			push_error("Props: %s is a compound with no parts" % id)
		for i in parts.size():
			var part: Dictionary = parts[i]
			var cs := CollisionShape3D.new()
			# The first stays "col" so every existing caller that looks up
			# get_node("col") still finds a real collider.
			cs.name = "col" if i == 0 else "col_%d" % i
			cs.shape = _sub_shape(id, "%s#%d" % [id, i], part)
			_place_collider(cs, part)
			body.add_child(cs)
			_add_cylinder_core(body, "%s#%d" % [id, i], part, cs, i)
		return
	var single := CollisionShape3D.new()
	single.name = "col"
	single.shape = _shape(id, m)
	_place_collider(single, spec)
	body.add_child(single)
	_add_cylinder_core(body, id, spec, single, 0)


## THE STABILISER THAT MAKES ROUND PROPS STACK, AND WHY IT IS A SECOND SHAPE
## RATHER THAN A DIFFERENT ONE.
##
## Raising the solver's iteration count fixes every BOX-on-box case (see the
## block comment above), and does nothing at all for a drum: a steel barrel set
## down on a steel crate's lid tips smoothly from 0 to 90 degrees over about 1.6
## seconds and rolls off, at 96 iterations AND at 512, and with NO DROP AT ALL —
## so it is not the solver. Measured in the same launch:
##
##     drum on the PLAZA (a STATIC box)          tilt 0.02 deg   perfect
##     drum on a CRATE  (a DYNAMIC box)          tilt 96.6 deg   falls off
##     drum on a FROZEN crate                    tilt 18.3 deg   recovers
##     the SAME BODY with a BOX collider         tilt 0.10 deg   perfect
##     a tall narrow BOX of the drum's silhouette tilt 0.10 deg  perfect
##     a sphere, and a convex traffic cone       tilt 0.11/0.32  perfect
##     a 24-sided convex PRISM (not a cylinder)  tilt 95.9 deg   falls off
##
## So it is narrowphase, and it is about the number of candidate face normals,
## not about CylinderShape3D specifically: GodotPhysics3D's SAT solver only
## builds a proper multi-point face-face manifold when the best separating axis
## is unambiguously a face normal. Against a round cap — a cylinder's, or a
## 24-gon's — the axis is a near-tie between dozens of nearly-parallel normals,
## it picks a degenerate one, and a one- or two-point contact under a body's
## centre of mass is a pivot. Four well-separated normals (a box) never ties.
##
## The fix is to guarantee that a box-box manifold EXISTS in the pair, without
## taking the cylinder away — a barrel that will not roll is not a barrel. Every
## cylinder collider gets the SQUARE PRISM INSCRIBED IN IT as a sibling shape:
## its four corner edges lie exactly ON the cylinder's surface and its faces lie
## strictly inside, so it can never touch anything the cylinder is not already
## touching while the prop is rolling on its side, and its flat cap is coplanar
## with the cylinder's cap, so a prop standing on a lid gets a four-point
## box-box manifold. Measured before -> after, at 96 iterations:
##
##     drum dropped 0.30 m on a steel crate   2.153 m off -> 0.001 m
##     a crate dropped on a drum's lid        1.369 m off -> 0.002 m
##     a plastic drum on a 1.5 m wood crate   0.634 m off -> 0.002 m
##     a drum shoved along the plaza rolls     3.45 m     -> 3.54 m
##     a pipe shoved along the plaza rolls     3.45 m     -> 3.25 m
##
## KNOWN LIMIT: a drum DROPPED from 0.30 m onto another DRUM still topples — the
## bad cylinder-cylinder pair is still in the pair list beside the good box-box
## one. Drums PLACED on drums (which is what the Grip Beam does, at 0.000 m/s)
## stack three high and stay: 0.010 m of drift over five seconds.
##
## The shape is named `col_core*`; `col` is still the real collider, so every
## caller that looks up `get_node("col")` is untouched, and everything that walks
## the CollisionShape3D children and merges their bounds (props_meta's collider
## audit, `SandboxState.collider_bounds`, `WeldLink`'s merge) sees a shape that
## is strictly inside one it already had.
const CORE_PREFIX := "col_core"


func _add_cylinder_core(body: RigidBody3D, cache_key: String, spec: Dictionary,
		cs: CollisionShape3D, index: int) -> void:
	if String(spec.get("shape", "")) != "cylinder":
		return
	var cyl := cs.shape as CylinderShape3D
	if cyl == null:
		return
	var core := CollisionShape3D.new()
	core.name = CORE_PREFIX if index == 0 else "%s_%d" % [CORE_PREFIX, index]
	core.shape = _core_shape(cache_key, cyl)
	core.transform = cs.transform
	body.add_child(core)


## HOW FAR INSIDE THE CYLINDER THE CORE SITS. The square inscribed in a circle
## of radius r has side r*sqrt(2) and puts its four corners exactly ON the
## circle — which is the one place they must not be. A barrel lying on its side
## then rolls on the cylinder AND on the core's corner edge at the same instant,
## two shapes reporting a contact at the same point, and a twelve-prop pile with
## three barrels in it stopped settling: `audio_pile` measured `settle()` timing
## out at 14 s where it had taken 11.4. Pulling the corners in to 0.90 r makes
## the core strictly interior everywhere around the barrel while leaving its flat
## CAP exactly coplanar with the cylinder's — which is the only face that has to
## be flush, because standing on a lid is the whole point of it.
const CORE_INSET := 0.90


func _core_shape(cache_key: String, cyl: CylinderShape3D) -> Shape3D:
	var key := cache_key + "|core"
	if _shape_cache.has(key):
		return _shape_cache[key]
	var b := BoxShape3D.new()
	var side := cyl.radius * sqrt(2.0) * CORE_INSET
	b.size = Vector3(side, cyl.height, side)
	_shape_cache[key] = b
	return b


## The prop's thinnest collider limb, in metres, straight off the sidecar the
## Blender export wrote — the same number `props_meta` audits and `prop_tunnel`
## tabulates. Public because a scenario that wants to know which props are at
## risk must not have to re-derive it from a copy of this arithmetic.
func min_collider_limb(id: String) -> float:
	if _thin_cache.has(id):
		return _thin_cache[id]
	var out := 1e9
	if _meta.has(id):
		var spec: Dictionary = (_meta[id] as Dictionary).get("collision", {})
		if String(spec.get("shape", "")) == "compound":
			for part in spec.get("parts", []):
				out = minf(out, _limb_of(id, part))
		else:
			out = _limb_of(id, spec)
	if out > 1e8:
		out = 1.0
	_thin_cache[id] = out
	return out


func _limb_of(id: String, spec: Dictionary) -> float:
	var m: Dictionary = _meta.get(id, {})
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


func needs_ccd(id: String) -> bool:
	return _needs_ccd(id)


func _needs_ccd(id: String) -> bool:
	return min_collider_limb(id) < CCD_MIN_LIMB


func _place_collider(cs: CollisionShape3D, spec: Dictionary) -> void:
	var off: Variant = spec.get("offset", null)
	if off is Array and (off as Array).size() == 3:
		cs.position = Vector3(off[0], off[1], off[2])
	var rot: Variant = spec.get("rot", null)
	if rot is Array and (rot as Array).size() == 3:
		cs.rotation = Vector3(deg_to_rad(rot[0]), deg_to_rad(rot[1]), deg_to_rad(rot[2]))


func _shape(id: String, m: Dictionary) -> Shape3D:
	return _sub_shape(id, id, m["collision"])


func _sub_shape(id: String, cache_key: String, spec: Dictionary) -> Shape3D:
	if _shape_cache.has(cache_key):
		return _shape_cache[cache_key]
	var kind: String = spec.get("shape", "box")
	var shape: Shape3D = null
	match kind:
		"box":
			var s: Array = spec.get("size", (_meta[id] as Dictionary).get("size", [1.0, 1.0, 1.0]))
			var b := BoxShape3D.new()
			b.size = Vector3(s[0], s[1], s[2])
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
			var mesh: Mesh = _mesh_entry(id).mesh
			if mesh != null:
				shape = mesh.create_convex_shape(true, false)
		_:
			push_error("Props: %s has unknown collision shape '%s'" % [id, kind])
	if shape == null:
		push_error("Props: %s falling back to a unit box collider" % id)
		var fb := BoxShape3D.new()
		fb.size = Vector3.ONE
		shape = fb
	_shape_cache[cache_key] = shape
	return shape
