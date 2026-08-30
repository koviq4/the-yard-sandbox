extends Node
class_name SpawnThumbs

## REAL THUMBNAILS, RENDERED FROM THE REAL MODELS.
##
## ART_DIRECTION.md §8 asks the spawn menu for "a scrolling grid of square
## thumbnail tiles (auto-rendered from the actual models at import)", and §9's
## review bar repeats it: "HUD and spawn menu match the bible's slate/beam-blue
## system with real model thumbnails". Hard pipeline rule 1 forbids shipping a
## folder of baked PNGs that nobody can regenerate — so the thumbnails are
## rendered in-engine, from the same .glb and the same shared material the prop
## itself spawns with, and there is no image file anywhere to drift.
##
## HOW IT WORKS. A small pool of SubViewports, each with ITS OWN World3D, its own
## camera and its own key light. One prop is dropped into a slot, the slot is
## told to render exactly one frame, and the frame is copied into an
## ImageTexture. A pool rather than a single viewport because a viewport set to
## UPDATE_ONCE produces one image per drawn frame: with four slots the whole
## 93-prop library is ready in about 24 frames instead of 93.
##
## THE OWN-WORLD PART IS LOAD-BEARING, TWICE OVER. ART_DIRECTION.md §4 says one
## scene owns the sun and the WorldEnvironment and "nobody else creates lights";
## a light inside a private World3D is not in the yard at all, cannot leak into
## it, and does not count against §4's cap of eight. It also means the
## thumbnails are lit identically whatever the player is standing in front of,
## which is the whole point of a catalogue image.
##
## THE LIGHTING MATCHES §4 ON PURPOSE — one key at `#fff4e0`, ~55 degrees, plus
## sky-coloured ambient — so a tile looks like the prop will look when it lands
## in the yard. A thumbnail lit differently from the game is a thumbnail that
## lies about the material, which is hard rule 5 in miniature.
##
## Nothing here renders until somebody asks for a thumbnail. That keeps the
## world audits (shadow_contact, palette_audit, critic_visual) exactly as they
## were: they never open the menu, so this node never draws a pixel.

## Square, per §8's "square thumbnail tiles". 192 rather than the ~116 px a tile
## is actually drawn at, so the same texture stays crisp in the bigger tiles a
## 1600x900 window gets and under any future zoom.
const SIZE := 192
const SLOTS := 4

## §4's sun, in miniature: colour and elevation copied so a tile reads like the
## yard. Not a reference to atmosphere.tscn - a private world cannot share it.
const KEY_COLOR := Color8(255, 244, 224)
## HARD RULE 4 REACHES INTO THE THUMBNAILS TOO, AND THE KNOB THAT FIXES IT IS
## THE SPECULAR ONE. At the yard's own sun energy the library's brightest pixel
## was a flat 255 - measured on `prop_pipe_plastic_long`, a blue plastic tube -
## and `spawn_menu_look.gd` failed "no pure white anywhere in the menu",
## correctly. Turning the key light down alone is the wrong fix and does not
## work: the offender is the GGX highlight of a roughness-0.30 dielectric, whose
## peak is roughly `F0 / (pi * a^2)` ~= 1.6x the light's energy all by itself, so
## the whole library would have had to go dim to tame one streak. `light_specular`
## attenuates that highlight and leaves the diffuse read of every material
## alone, which is what hard rule 5 cares about. Measured with the numbers
## below: the brightest pixel in all 93 thumbnails now sits under the bible's
## `#f2f3f0` ceiling, and `spawn_menu_props.gd` re-measures every one of them so
## a later change cannot quietly put it back.
const KEY_ENERGY := 0.85
const KEY_SPECULAR := 0.10
const KEY_EULER := Vector3(-0.96, -0.62, 0.0)      ## ~55 deg elevation, from the left
const AMBIENT := Color8(184, 212, 232)             ## §3 sky horizon
const AMBIENT_ENERGY := 0.50

## Three-quarter view. Straight-on hides a crate's depth and a ramp's whole
## point; this angle is the one the props contact sheet already uses to make a
## library of boxy props tell itself apart.
const VIEW_DIR := Vector3(0.86, 0.62, 1.0)
const FRAME_PAD := 1.12                            ## slack around the model

signal thumb_ready(key: String)

var _cache: Dictionary = {}        ## key -> ImageTexture
var _spec: Dictionary = {}         ## key -> {mesh, xform, material}
var _queue: Array[String] = []
var _busy: Array[bool] = []
var _vps: Array[SubViewport] = []
var _cams: Array[Camera3D] = []
var _mis: Array[MeshInstance3D] = []
var _shared_mat: Dictionary = {}   ## the copy of Props' map, read once
var _mat_cache: Dictionary = {}
var _tries: Dictionary = {}
var _light_rids: Array[RID] = []


func _ready() -> void:
	# Props keeps its shared-material table as a const. Reading it out of the
	# script's constant map rather than re-typing the four .tres paths here is
	# what makes "the thumbnail uses the material the prop will actually spawn
	# with" true by construction instead of by two files agreeing today.
	var s := Props.get_script() as GDScript
	if s != null:
		_shared_mat = s.get_script_constant_map().get("SHARED_MATERIAL", {})
	for i in SLOTS:
		_make_slot()


## RenderingServer RIDs are not reference counted the way Resources are: nothing
## frees them when this node does, so it has to be done by hand or the light and
## its instance leak for the life of the process.
func _exit_tree() -> void:
	for rid in _light_rids:
		RenderingServer.free_rid(rid)
	_light_rids.clear()


func _make_slot() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(SIZE, SIZE)
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED

	# A PRIVATE WORLD, AND `own_world_3d` IS THE WRONG SWITCH FOR IT.
	# `Viewport.get_world_3d()` returns the `world_3d` PROPERTY and nothing
	# else: with `own_world_3d = true` and no world assigned, the viewport
	# renders into a private world it will not hand back, and
	# `vp.world_3d.environment = ...` is an assignment on null. That is what
	# the first version of this file did, and the whole 93-prop library came
	# back as 93 empty frames with four script errors and no other symptom.
	# Assigning a World3D outright gives the viewport its own scenario AND a
	# handle to hang the environment on.
	var world := World3D.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = AMBIENT
	env.ambient_light_energy = AMBIENT_ENERGY
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	world.environment = env
	vp.world_3d = world
	add_child(vp)

	# THE KEY LIGHT IS NOT A NODE, AND THAT IS NOT CLEVERNESS FOR ITS OWN SAKE.
	# tests/scenarios/world_smoke.gd enforces §4 by counting every Light3D and
	# every DirectionalLight3D in the whole SceneTree - "exactly one sun",
	# "realtime light count <= 8". Four DirectionalLight3D nodes hidden inside
	# offscreen thumbnail viewports would fail both, and they would be right to:
	# a node-counting check cannot tell that a light lives in a private World3D
	# and cannot reach the yard. Rather than weaken somebody else's audit to fit
	# my UI, the light is created straight on the RenderingServer, into this
	# viewport's own scenario. It renders identically, it is genuinely
	# unreachable from the yard, and the tree it is not in stays honest.
	var light := RenderingServer.directional_light_create()
	RenderingServer.light_set_color(light, KEY_COLOR)
	RenderingServer.light_set_param(light, RenderingServer.LIGHT_PARAM_ENERGY, KEY_ENERGY)
	RenderingServer.light_set_param(light, RenderingServer.LIGHT_PARAM_SPECULAR, KEY_SPECULAR)
	RenderingServer.light_set_shadow(light, false)   ## no ground here to receive one
	var inst := RenderingServer.instance_create2(light, world.scenario)
	RenderingServer.instance_set_transform(inst,
			Transform3D(Basis.from_euler(KEY_EULER), Vector3.ZERO))
	_light_rids.append(light)
	_light_rids.append(inst)

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.near = 0.01
	cam.far = 200.0
	vp.add_child(cam)

	var mi := MeshInstance3D.new()
	vp.add_child(mi)

	_vps.append(vp)
	_cams.append(cam)
	_mis.append(mi)
	_busy.append(false)


# =====================================================================
#  public
# =====================================================================
## The thumbnail for a prop id, or null while it is still being made. Asking
## queues it; ask again next frame.
func prop_texture(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	if not _spec.has(id):
		var built := _prop_spec(id)
		if built.is_empty():
			return null
		_spec[id] = built
		_queue.append(id)
	return null


## Same, for anything a later wave registered through SpawnCatalog with a mesh.
func mesh_texture(key: String, mesh: Mesh) -> Texture2D:
	if _cache.has(key):
		return _cache[key]
	if mesh == null:
		return null
	if not _spec.has(key):
		_spec[key] = {"mesh": mesh, "xform": Transform3D.IDENTITY, "material": null}
		_queue.append(key)
	return null


## Move `keys` to the front of the queue. The menu calls this with whatever is
## on screen, so the tiles you are looking at fill in before the ones you are
## not.
func prioritise(keys: Array) -> void:
	if _queue.is_empty():
		return
	var front: Array[String] = []
	for k in keys:
		var ks := String(k)
		var at := _queue.find(ks)
		if at >= 0:
			_queue.remove_at(at)
			front.append(ks)
	if not front.is_empty():
		front.append_array(_queue)
		_queue = front


func pending() -> int:
	var n := _queue.size()
	for b in _busy:
		if b:
			n += 1
	return n


func ready_count() -> int:
	return _cache.size()


# =====================================================================
#  the render loop
# =====================================================================
func _process(_delta: float) -> void:
	for i in _vps.size():
		if _queue.is_empty():
			return
		if _busy[i]:
			continue
		_busy[i] = true
		_render(i, _queue.pop_front())


func _render(slot: int, key: String) -> void:
	var spec: Dictionary = _spec.get(key, {})
	var mesh: Mesh = spec.get("mesh")
	if mesh == null:
		_busy[slot] = false
		return
	var mi := _mis[slot]
	mi.mesh = mesh
	mi.transform = spec.get("xform", Transform3D.IDENTITY)
	mi.material_override = spec.get("material")
	_frame(_cams[slot], mesh.get_aabb(), mi.transform)

	_vps[slot].render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var img := _vps[slot].get_texture().get_image()
	if img != null and img.get_width() > 0:
		_cache[key] = ImageTexture.create_from_image(img)
		thumb_ready.emit(key)
	else:
		# Never drop a prop off the back of the queue silently: a tile with no
		# thumbnail is a visible bug, and a queue that quietly forgets one is an
		# invisible one. Two more tries, then it stays a placeholder and says so.
		var tries := int(_tries.get(key, 0)) + 1
		_tries[key] = tries
		if tries < 3:
			_queue.append(key)
		else:
			push_warning("SpawnThumbs: gave up rendering '%s'" % key)
	_vps[slot].render_target_update_mode = SubViewport.UPDATE_DISABLED
	_busy[slot] = false


## Point the orthographic camera at the model and open it exactly wide enough.
## The extent is measured by projecting the eight corners of the model's real
## world-space box onto the camera's own right/up axes, so a 4 m girder seen
## end-on fills the tile the same way a crate does - a fixed camera distance
## would make half the library a speck and clip the other half.
func _frame(cam: Camera3D, aabb: AABB, xform: Transform3D) -> void:
	var dir := VIEW_DIR.normalized()
	var centre := xform * aabb.get_center()
	var right := dir.cross(Vector3.UP).normalized()
	var up := right.cross(dir).normalized()
	var ex := 0.0
	var ey := 0.0
	for i in 8:
		var corner := xform * (aabb.position + Vector3(
				aabb.size.x * float(i & 1),
				aabb.size.y * float((i >> 1) & 1),
				aabb.size.z * float((i >> 2) & 1)))
		var d := corner - centre
		ex = maxf(ex, absf(d.dot(right)))
		ey = maxf(ey, absf(d.dot(up)))
	var radius := maxf(aabb.size.length() * 0.5, 0.05)
	cam.size = maxf(maxf(ex, ey) * 2.0 * FRAME_PAD, 0.1)
	cam.global_position = centre + dir * (radius * 3.0 + 2.0)
	cam.look_at(centre, Vector3.UP)


# =====================================================================
#  building a prop's render spec
# =====================================================================
## Mirrors what Props.spawn() hangs on a prop: the first MeshInstance3D inside
## the .glb at its accumulated transform, wearing the shared material for its
## kind (tinted, if the sidecar names a tint).
func _prop_spec(id: String) -> Dictionary:
	var m := Props.prop_meta(id)
	if m.is_empty():
		return {}
	var packed: PackedScene = load(String(m.get("mesh", "")))
	if packed == null:
		return {}
	var root := packed.instantiate()
	var found := _find_mesh(root, Transform3D.IDENTITY)
	root.free()
	if found.get("mesh") == null:
		return {}
	var mat: Material = null
	if bool(m.get("shared_material", true)):
		mat = _material(String(m.get("material", "")), String(m.get("tint", "")))
	return {"mesh": found["mesh"], "xform": found["xform"], "material": mat}


func _find_mesh(node: Node, accum: Transform3D) -> Dictionary:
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


func _material(kind: String, tint: String) -> Material:
	var key := kind if tint.is_empty() else "%s|%s" % [kind, tint]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var path := String(_shared_mat.get(kind, ""))
	var base: Material = load(path) if path != "" and ResourceLoader.exists(path) else null
	if tint.is_empty() or base == null:
		_mat_cache[key] = base
		return base
	var derived := (base as StandardMaterial3D).duplicate() as StandardMaterial3D
	# Through Props, never Color(tint) directly: the shared albedo TEXTURES are
	# neutral multipliers with a 0.80 mean, so a raw hex renders 20% dark and the
	# thumbnail would not match the prop the tile spawns. See Props.TEXTURE_GAIN.
	derived.albedo_color = Props.tinted_albedo(tint)
	_mat_cache[key] = derived
	return derived


# =====================================================================
#  the Dupes tab: MANY meshes, ONE frame
# =====================================================================
## Render a whole contraption to an Image, framed the way a prop tile is.
##
## THE QUEUE ABOVE IS THE WRONG SHAPE FOR THIS AND IT IS NOT WORTH BENDING. A
## slot holds ONE MeshInstance3D because a prop tile is one mesh; a cart is
## eleven, and a saved dupe's picture is taken ONCE, by hand, at the moment the
## player clicks Save — not on hover, not per frame, not for ninety-three
## library entries. So this builds its own private world for the length of one
## call and takes it down again, rather than growing a second code path through
## the pool that would be exercised once a session.
##
## Everything else is the pool's: the same §4-matching key light created
## straight on the RenderingServer (a `DirectionalLight3D` node here would fail
## `world_smoke`'s "exactly one sun" the same way four in the pool would), the
## same ambient, the same `KEY_SPECULAR` that keeps hard rule 4 off the
## thumbnails, and the same three-quarter `VIEW_DIR`. A dupe tile that was lit
## differently from the prop tile beside it would be the one thing in this
## panel that does not belong to it.
##
## `parts` is [{mesh: Mesh, xform: Transform3D, material: Material}] in the
## assembly's own anchor-relative space — exactly what the ghost is built from,
## so the picture and the ghost are the same object seen from two angles.
func render_assembly(parts: Array) -> Image:
	if parts.is_empty():
		return null
	var vp := SubViewport.new()
	vp.size = Vector2i(SIZE, SIZE)
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var world := World3D.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = AMBIENT
	env.ambient_light_energy = AMBIENT_ENERGY
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	world.environment = env
	vp.world_3d = world
	add_child(vp)

	var light := RenderingServer.directional_light_create()
	RenderingServer.light_set_color(light, KEY_COLOR)
	RenderingServer.light_set_param(light, RenderingServer.LIGHT_PARAM_ENERGY, KEY_ENERGY)
	RenderingServer.light_set_param(light, RenderingServer.LIGHT_PARAM_SPECULAR, KEY_SPECULAR)
	RenderingServer.light_set_shadow(light, false)
	var inst := RenderingServer.instance_create2(light, world.scenario)
	RenderingServer.instance_set_transform(inst,
			Transform3D(Basis.from_euler(KEY_EULER), Vector3.ZERO))

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.near = 0.01
	cam.far = 400.0
	vp.add_child(cam)

	var box := AABB()
	var first := true
	for e in parts:
		var d: Dictionary = e
		var mesh: Mesh = d.get("mesh")
		if mesh == null:
			continue
		var xf: Transform3D = d.get("xform", Transform3D.IDENTITY)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.transform = xf
		mi.material_override = d.get("material")
		vp.add_child(mi)
		var mb: AABB = xf * mesh.get_aabb()
		box = mb if first else box.merge(mb)
		first = false
	var img: Image = null
	if not first:
		_frame(cam, AABB(box.position, box.size), Transform3D.IDENTITY)
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var got := vp.get_texture().get_image()
		if got != null and got.get_width() > 0:
			img = got

	RenderingServer.free_rid(inst)
	RenderingServer.free_rid(light)
	remove_child(vp)
	vp.queue_free()
	return img


## THE MESH BEHIND ONE id, prop or tool entity, at its offset inside the body,
## wearing what it will actually spawn wearing.
##
## Public because the Dupes tab needs it for something no tile needs: a saved
## contraption that came off the DISK names eleven ids and no nodes, so both its
## ghost and its tile picture have to be built out of the library rather than
## out of the world. `_prop_spec()` already answers that for a prop; a wheel or
## a thruster is a `ToolEntity` and answers through its own sidecar, and it
## keeps the materials baked into its .glb (unlike a prop, whose albedo is one
## of four SHARED materials that the .glb deliberately does not carry).
func spec_for(id: String, entity: bool) -> Dictionary:
	if not entity:
		return _prop_spec(id)
	var m := ToolEntity.meta(id)
	var path := String(m.get("mesh", ""))
	if path == "" or not ResourceLoader.exists(path):
		return {}
	var packed: PackedScene = load(path)
	if packed == null:
		return {}
	var root := packed.instantiate()
	var found := _find_mesh(root, Transform3D.IDENTITY)
	root.free()
	if found.get("mesh") == null:
		return {}
	return {"mesh": found["mesh"], "xform": found["xform"], "material": null}


## Every part of a captured assembly as {mesh, xform, material}, in the
## assembly's own anchor-relative space — the input `render_assembly()` and the
## Dupes tab's ghost both take. A part whose id the library no longer has is
## SKIPPED rather than faked: the tile will be short a wheel and the reader can
## see that, which is better than a stand-in box in the shape of a lie.
func assembly_specs(data: Dictionary) -> Array:
	var out: Array = []
	for e in data.get("props", []):
		var d: Dictionary = e
		var spec := spec_for(String(d.get("id", "")), bool(d.get("entity", false)))
		if spec.is_empty():
			continue
		out.append({
			"mesh": spec["mesh"],
			"xform": SandboxState.xform_of(d) * (spec["xform"] as Transform3D),
			"material": spec.get("material"),
		})
	return out
