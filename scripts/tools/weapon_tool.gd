extends SandboxTool
class_name WeaponTool

## THE WEAPONS' SHARED HALF — everything that is true of a held device rather
## than of one weapon.
##
## A weapon in this game is a `SandboxTool` on the existing belt and nothing
## else. It is not a new kind of object, it does not get its own input handler,
## and it does not know what a viewmodel scene is: `ToolManager` finds it, hands
## it the mouse, draws its ghost, its zap, its name and its hint, and this class
## puts a model in the player's hands in BOTH views. What each subclass writes
## is what happens when the trigger goes.
##
##     PuntTool     the shove device   (punt_tool.gd)
##     FirearmTool  the two slug guns  (firearm_tool.gd -> slug_pistol/rifle)
##     SledgeTool   the melee option   (sledge_tool.gd)
##
## =====================================================================
##  WHY THE MODEL IS LOADED HERE AND NOT INSTANCED IN THE SCENE
## =====================================================================
## `grip_beam.tscn` and `multi_tool.tscn` each instance their own .glb under a
## `Rig/Model` node. That is right when there is ONE device per scene; with four
## weapons it would mean four scenes whose only content is a path, and four more
## places for a pose to drift out of step with the Blender script that printed
## it. So `viewmodel_path()` is a method, the rig is built in `_ready()`, and
## `scenes/weapons.tscn` is four bare `Node3D`s with four scripts on them —
## exactly the "adding a tool is adding a child node" contract
## `scenes/multi_tool.tscn` documents.
##
## =====================================================================
##  BOTH VIEWS, AND IT IS THE SAME MODEL IN BOTH
## =====================================================================
## Copied in shape from `MultiTool._place_rig()`, deliberately, because the
## animation wave's argument holds for a weapon word for word: hiding the device
## in third person is what "in third person I can't see the weapons / can't use
## them any more" feels like from the outside. First person is the tuned
## camera-space pose below; past `view_blend() >= 0.5` the rig goes `top_level`
## and hangs off `Player.hand_transform()`, at world scale, casting a shadow
## (hard rule 7 — out there it is a thing in the world).
##
## =====================================================================
##  HARD RULE 6: THE STATE IS ON THE TOOL AND IN THE HUD
## =====================================================================
## Every weapon here has exactly one hidden variable — whether it is ready to
## fire — and it is shown three ways: the coil ring on the model burns when the
## weapon is charged and guts out while it cycles, `tool_hint()` says "cycling"
## in words, and `ready_fraction()` is what the scenarios assert. There is no
## ammunition (see the header of `firearm_tool.gd` for why), so readiness is the
## whole of a weapon's state and there is nothing else to draw.

## The amber the whole weapon family wears. §3 gives it to the thruster flame;
## §3 also says derive from the palette and never invent a hue, and this is the
## one palette family that already means STORED ENERGY. The beam keeps
## `#3db8f2`, the Multi-Tool keeps `#f2d43d`, and "the amber tool is the one
## that hurts things" is then learnable from the corner of the frame.
const HEX_AMBER := "#ffb84a"
const HEX_EMBER := "#f25c3d"

## Group every weapon joins, so a scenario finds one without knowing where the
## player scene hangs it, and so `ToolManager`'s overlay switch can reach it.
const GROUP := "weapon"

const MAT_BODY: Material = preload("res://assets/materials/mat_viewmodel_body.tres")
const MAT_GRIP: Material = preload("res://assets/materials/mat_viewmodel_grip.tres")
const MAT_COIL: ShaderMaterial = preload("res://assets/materials/mat_weapon_coil.tres")

## How fast the coil reads back up to charged once a shot has cycled.
const COIL_RATE := 6.0
const SWAY_GAIN := 0.026
const SWAY_LAG := 11.0

var rig: Node3D
var _model: Node3D
var _player: CharacterBody3D
var _camera: Camera3D
var _allowed := true
var _idle_xform := Transform3D.IDENTITY
var _sway := Vector2.ZERO
var _last_yaw := 0.0
var _last_pitch := 0.0
var _recoil := 0.0                 ## 0..1, eased down; drives the pose kick
var _coil := 1.0                   ## what the coil is showing, eased
var _in_hand := false


# =====================================================================
#  what a subclass supplies
# =====================================================================
func viewmodel_path() -> String:
	return ""

## Where the device sits in camera space, in metres. Same budget the Grip Beam's
## VM_POS comment sets out: the bottom-right corner, clear of the centre column
## and of the top half, and inside the player capsule's 0.35 m radius so the
## nose cannot poke through a wall you are standing flat against.
func vm_pos() -> Vector3:
	return Vector3(0.150, -0.115, -0.185)

func vm_rot_deg() -> Vector3:
	return Vector3(8.0, 9.0, 6.0)

func vm_scale() -> float:
	return 0.40

func tp_hold_pos() -> Vector3:
	return Vector3(-0.060, -0.040, 0.050)

func tp_hold_rot_deg() -> Vector3:
	return Vector3.ZERO

## 1.0 because these are modelled at real tool scale, like the Grip Beam. See
## the THE TOOL IN THIRD PERSON block in grip_beam.gd.
func tp_scale() -> float:
	return 1.0

## The muzzle / working face in the model's own space, printed by the Blender
## script that built it. Keep the two in step.
func muzzle_local() -> Vector3:
	return Vector3.ZERO

## 0 while the weapon is cycling, 1 when it will fire on the next click.
## Subclasses override; the base is always ready.
func ready_fraction() -> float:
	return 1.0


# =====================================================================
#  boot
# =====================================================================
func _ready() -> void:
	add_to_group(GROUP)
	_camera = _find_up("Camera3D") as Camera3D
	_player = _find_up("CharacterBody3D") as CharacterBody3D
	rig = Node3D.new()
	rig.name = "Rig"
	add_child(rig)
	_build_model()
	_pose_first_person()
	_idle_xform = rig.transform
	rig.visible = false
	if _player != null:
		_last_yaw = _player.rotation.y


func _build_model() -> void:
	var path := viewmodel_path()
	if path == "" or not ResourceLoader.exists(path):
		push_error("%s: viewmodel '%s' missing - run tools/bin/blend.sh then import.sh"
				% [tool_name(), path])
		return
	var packed: PackedScene = load(path)
	if packed == null:
		return
	_model = packed.instantiate() as Node3D
	_model.name = "Model"
	rig.add_child(_model)
	var meshes: Array[MeshInstance3D] = []
	_collect(_model, meshes)
	if meshes.is_empty():
		push_error("%s: '%s' has no meshes - run tools/bin/import.sh" % [tool_name(), path])
		return
	for mi in meshes:
		var n := mi.name.to_lower()
		if n.contains("coil"):
			mi.material_override = MAT_COIL
		elif n.contains("grip"):
			mi.material_override = MAT_GRIP
		else:
			mi.material_override = MAT_BODY
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED


func _collect(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		_collect(c, out)


func _find_up(cls: String) -> Node:
	var n := get_parent()
	while n != null:
		if n.is_class(cls):
			return n
		n = n.get_parent()
	return null


func _pose_first_person() -> void:
	var r := vm_rot_deg()
	var b := Basis.from_euler(Vector3(deg_to_rad(r.x), deg_to_rad(r.y), deg_to_rad(r.z)))
	rig.transform = Transform3D(b.scaled(Vector3.ONE * vm_scale()), vm_pos())


# =====================================================================
#  where the shot comes from
# =====================================================================
## The working face of the device, in world space — the ram plate, the muzzle,
## the hammer head. Used to DRAW from; the ray itself always starts at
## `Player.aim_origin()`, which is the head, in both views (see player.gd).
func muzzle_position() -> Vector3:
	if _model == null or not is_instance_valid(_model):
		return global_position
	return _model.global_transform * muzzle_local()


## Where the weapon points, for effects. The aim, never the model: the model is
## canted for composition and a flash that came out along its own axis would
## drift off the crosshair.
func aim_direction() -> Vector3:
	if _player != null and _player.has_method("aim_dir"):
		return _player.aim_dir()
	if _camera != null:
		return -_camera.global_basis.z
	return Vector3.FORWARD


# =====================================================================
#  visibility
# =====================================================================
func on_selected() -> void:
	_recoil = 0.0
	if rig != null:
		rig.visible = _allowed

func on_deselected() -> void:
	if rig != null:
		rig.visible = false


## `ToolManager._set_overlays()` calls this on every tool that has it — the
## scenarios whose job is to measure world pixels hide everything the belt draws
## into the frame.
func show_device(on: bool) -> void:
	_allowed = on
	if rig != null:
		rig.visible = on and is_active()


## Is the device being drawn in the avatar's hand rather than on the camera?
func held_in_hand() -> bool:
	return rig != null and rig.top_level and rig.visible


func device_visible() -> bool:
	return rig != null and rig.visible


## The world-space box the model occupies. A scenario projects this to say how
## big the device is ON THE SCREEN, which is a claim about geometry rather than
## about contrast — and these devices are §3's `#8a8d92` cast grey held against
## a `#b0aea6` plaza, so a difference-of-frames pixel count under-reports them
## badly (measured: a 0.86 m rifle plainly visible in a captured frame changes
## about 900 pixels, because most of it differs from the floor behind it by
## three or four levels).
func model_aabb() -> AABB:
	if _model == null or not is_instance_valid(_model):
		return AABB()
	var meshes: Array[MeshInstance3D] = []
	_collect(_model, meshes)
	var out := AABB()
	var first := true
	for mi in meshes:
		var b := mi.global_transform * mi.get_aabb()
		if first:
			out = b
			first = false
		else:
			out = out.merge(b)
	return out


func _third_person() -> bool:
	return _player != null and _player.has_method("view_blend") \
			and float(_player.view_blend()) >= 0.5


func _set_shadows(on: bool) -> void:
	if _model == null:
		return
	var meshes: Array[MeshInstance3D] = []
	_collect(_model, meshes)
	for mi in meshes:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# =====================================================================
#  per frame
# =====================================================================
func _process(delta: float) -> void:
	if rig == null:
		return
	var on := is_active() and _allowed
	rig.visible = on
	_recoil = maxf(_recoil - delta * 5.5, 0.0)
	_coil = move_toward(_coil, ready_fraction(), COIL_RATE * delta)
	# ONE SHARED MATERIAL, FOUR WEAPONS, so only the one in your hands may drive
	# it. Writing it unconditionally means whichever weapon `_process` reaches
	# last decides what the coil in the corner of the frame is showing, and three
	# of the four are always fully charged because nobody has fired them - which
	# is a readout that is right three quarters of the time and unfalsifiable.
	if on:
		MAT_COIL.set_shader_parameter("charge", _coil)
	weapon_tick(delta)
	if not on:
		# Keep the sway integrator honest without posing an invisible model.
		_last_yaw = _player.rotation.y if _player != null else 0.0
		_last_pitch = _camera.global_rotation.x if _camera != null else 0.0
		return
	_place_rig(delta)


## Subclass hook, called every frame while this tool exists (not only while it
## is held — a weapon that is holding a prop has to keep holding it if you look
## away, and a cycling weapon has to finish cycling if you switch tools).
func weapon_tick(_delta: float) -> void:
	pass


func kick(amount: float = 1.0) -> void:
	_recoil = clampf(maxf(_recoil, amount), 0.0, 1.0)


func _place_rig(delta: float) -> void:
	var yaw: float = _player.rotation.y if _player != null else 0.0
	var pitch: float = _camera.global_rotation.x if _camera != null else 0.0
	var dyaw := wrapf(yaw - _last_yaw, -PI, PI)
	var dpitch := pitch - _last_pitch
	_last_yaw = yaw
	_last_pitch = pitch
	var want := Vector2(clampf(dyaw / maxf(delta, 0.0001), -6.0, 6.0),
			clampf(dpitch / maxf(delta, 0.0001), -6.0, 6.0))
	_sway = _sway.lerp(want, clampf(SWAY_LAG * delta, 0.0, 1.0))

	if _third_person() and _player != null and _player.has_method("hand_transform"):
		if not rig.top_level:
			rig.top_level = true
			_in_hand = true
			_set_shadows(true)
		var r := tp_hold_rot_deg()
		var hold := Transform3D((Basis.from_euler(Vector3(
				deg_to_rad(r.x), deg_to_rad(r.y), deg_to_rad(r.z))) * swing_basis())
				.scaled(Vector3.ONE * tp_scale()), tp_hold_pos())
		rig.global_transform = (_player.hand_transform() as Transform3D) * hold
		return
	if rig.top_level:
		rig.top_level = false
		_in_hand = false
		_set_shadows(false)
		_pose_first_person()
		_idle_xform = rig.transform

	# The kick. Back along the device's own axis and nose-up, which is what a
	# recoiling tool does and is also the one motion that cannot be confused
	# with the sway.
	var t := _idle_xform
	var bob := sin(Time.get_ticks_msec() * 0.0013) * 0.0015
	var off := Vector3(_sway.x * SWAY_GAIN, -_sway.y * SWAY_GAIN + bob, 0.055 * _recoil)
	var tilt := Basis.from_euler(Vector3(0.22 * _recoil - 0.003 * _sway.y,
			-0.0036 * _sway.x, 0.003 * _sway.x))
	t.basis = _idle_xform.basis * tilt * swing_basis()
	t.origin = _idle_xform.origin + _idle_xform.basis.orthonormalized() * off
	rig.transform = t


## AN EXTRA ROTATION IN THE DEVICE'S OWN FRAME, applied in BOTH views from the
## one place. Identity for everything with a trigger; the Yard Sledge drives it,
## because a hammer that does not visibly swing is a hitscan weapon with a
## hammer painted on it, and hard rule 6 asks for the state to be readable at a
## glance. Folded into the pose rather than animated on the node so the
## first-person pose (rebuilt from `_idle_xform` every frame) and the
## third-person hold (rebuilt from `hand_transform()` every frame) cannot
## disagree about where the head is.
func swing_basis() -> Basis:
	return Basis.IDENTITY


# =====================================================================
#  what the weapons all need from the world
# =====================================================================
## The crosshair ray, to `reach` metres. `ToolManager.aim()` caches one ray per
## frame at ONE reach, and a rifle reaching 90 m through the same cache as a
## ghost preview at 14 m would thrash it — so this asks the manager for its own
## reach and lets the cache do what it does.
func shot_ray(reach: float) -> Dictionary:
	return manager.aim(reach) if manager != null else {}


## Every weapon in this wave delivers ONE number into the world: momentum, in
## kg·m/s (= N·s of impulse). This applies it, and it is the only place any of
## them touches a body.
##
## `cap_dv` is the per-body speed ceiling. It is not a fudge and it is not
## optional: the impulse is mass-independent (correct — a slug does not ask what
## it is hitting), and `Props.CCD_MIN_LIMB`'s whole wave exists because a body
## that moves more than ~0.3 m in one physics step goes through the world. A
## 3 kg plank taking 650 N·s would leave at 217 m/s, which is 3.6 m per step.
## `DynamiteLink.MAX_DELTA_V` is the same clamp for the same reason.
##
## Returns the delta-v actually delivered, so a scenario can assert the
## arithmetic rather than the intention.
static func deliver(body: RigidBody3D, momentum: float, dir: Vector3,
		at: Vector3, cap_dv: float) -> float:
	if body == null or not is_instance_valid(body) or body.is_queued_for_deletion():
		return 0.0
	var root := WeldLink.root_of(body)
	if root == null or not is_instance_valid(root):
		root = body
	if root.freeze:
		return 0.0
	var j := minf(momentum, root.mass * cap_dv)
	root.sleeping = false
	# At the HIT POINT, not through the centre of mass: a shot into the corner
	# of a crate spins it, which is the whole reason this is a physics sandbox
	# and not a damage number.
	root.apply_impulse(dir.normalized() * j, at - root.global_position)
	return j / maxf(root.mass, 0.001)


## HITTING A PERSON. Every weapon in this wave goes through this function and
## nothing else in it touches a ragdoll, so "the punt, the pistol, the rifle and
## the hammer all hurt people the same way" is a fact about the call graph and
## not a promise in a comment.
##
## THE TWO HALVES ARE DAMAGE AND PHYSICS, IN THAT ORDER, AND NEITHER IS NEW:
##
##   1. `Civilian.struck_at()` — the momentum reading a thrown crate has always
##      gone through. THIS FILE DOES NOT KNOW WHAT HEALTH IS: it hands over
##      kg·m/s and the civilian decides. A blow big enough to count knocks the
##      person down, which is what makes step 2 possible at all.
##   2. `Ragdoll.shove()` — the impulse, spread by mass share with each limb's
##      own lever arm, so the whole body leaves and tumbles instead of one
##      forearm departing on its own.
##
## ORDER IS LOAD-BEARING and it is `DynamiteLink._shove_ragdolls()`'s order for
## `DynamiteLink._shove_ragdolls()`'s reason: a LIVING civilian's eleven bodies
## are KINEMATIC — infinite mass — and an impulse on a kinematic body does
## nothing at all. Knock them down first or the shot is a firework.
##
## AND WHEN THE PERSON IS ALREADY ON THE FLOOR, step 1 does nothing on purpose:
## `struck_at()` refuses a limp body, and the delta-v this shove produces is
## read instead by the civilian's OWN violence window, which is the same
## reading a fall and a blast go through. One event, one charge, either way.
##
## The ceilings are `DynamiteLink`'s, not new ones: there is one answer in this
## game to "how fast may a human body be made to travel" and a second copy of it
## would drift. Returns the delta-v the whole rig was given.
static func strike_ragdoll(limb: PhysicalBone3D, momentum: float, dir: Vector3,
		at: Vector3) -> float:
	var rag := Ragdoll.of_limb(limb)
	if rag == null or not is_instance_valid(rag):
		return 0.0
	if rag.has_method("struck_at"):
		rag.call("struck_at", momentum, at)
	elif rag.has_method("npc_knocked"):
		rag.call("npc_knocked", at, 0.0)
	var total := 0.0
	for b in rag.limbs():
		total += b.mass
	if total <= 0.0:
		return 0.0
	var j := minf(momentum, total * DynamiteLink.RAGDOLL_DELTA_V)
	rag.shove(dir.normalized() * j, at)
	return j / total


# =====================================================================
#  THE WEAPONS TAB (§8's spawn menu, one row per device)
# =====================================================================
## What the Q menu's Weapons tab shows, in the order it shows it.
##
## `tool` MUST be the `tool_name()` of a `WeaponTool` that is really on the belt
## — this table and `scenes/weapons.tscn` are the two halves of one fact, and
## `tests/scenarios/weapon_punt.gd` asserts every row here resolves to a live
## tool so the two cannot drift apart silently.
##
## A WEAPONS TILE DOES NOT SPAWN ANYTHING. Every other tab puts an object on the
## ground at the crosshair; this one puts a device in your hands, which is what
## the tab means in this genre and the only reading that makes sense for a tool
## on a belt. So the `spawn` callable selects the tool and returns it (a
## `SandboxTool` IS a Node3D, so the catalog's contract is met exactly), and the
## entry is registered with `ghost = false` so the menu draws no phantom crate
## in mid-air for something that is never going to be there.
const CATALOG := [
	{"id": "weapon_punt_rig", "tool": "Punt Rig", "group": "Yard equipment",
		"model": "res://assets/viewmodels/viewmodel_puntrig.glb"},
	{"id": "weapon_yard_sledge", "tool": "Yard Sledge", "group": "Yard equipment",
		"model": "res://assets/viewmodels/viewmodel_yardsledge.glb"},
	{"id": "weapon_slug_pistol", "tool": "Slug Pistol", "group": "Slug drivers",
		"model": "res://assets/viewmodels/viewmodel_slugpistol.glb"},
	{"id": "weapon_slug_rifle", "tool": "Slug Rifle", "group": "Slug drivers",
		"model": "res://assets/viewmodels/viewmodel_slugrifle.glb"},
]


static func register() -> void:
	for row in CATALOG:
		var e: Dictionary = row
		var want := String(e["tool"])
		SpawnCatalog.add("weapons", String(e["id"]), want,
				func(_xf: Transform3D) -> Node3D: return equip(want),
				_tile_mesh(String(e["model"])), String(e["group"]), false)


## Put `want` in the player's hands. Reaches the belt through its group rather
## than through a node path, because the callable this is called from is stored
## in a process-global registry and outlives any particular player scene.
static func equip(want: String) -> Node3D:
	var loop := Engine.get_main_loop()
	if not (loop is SceneTree):
		return null
	for n in (loop as SceneTree).get_nodes_in_group(ToolManager.GROUP):
		var m := n as ToolManager
		if m == null:
			continue
		var i := m.index_of_name(want)
		if i >= 0:
			m.select(i)
			return m.active()
	return null


## The tile thumbnail: the device's own model, rendered by the menu the same way
## a prop tile is (§8, "auto-rendered from the actual models at import"). The
## first mesh in the .glb is the CHASSIS in all of these — the grip and the coil
## are separate objects so Godot can hang a material on each — which is the
## silhouette a player recognises.
static func _tile_mesh(path: String) -> Mesh:
	if path == "" or not ResourceLoader.exists(path):
		return null
	var packed: PackedScene = load(path)
	if packed == null:
		return null
	var root := packed.instantiate()
	var m := _first_mesh(root)
	root.free()
	return m


static func _first_mesh(n: Node) -> Mesh:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		return (n as MeshInstance3D).mesh
	for c in n.get_children():
		var r := _first_mesh(c)
		if r != null:
			return r
	return null


## Every weapon on the belt, for a scenario.
static func all(tree: SceneTree) -> Array:
	var out: Array = []
	for n in tree.get_nodes_in_group(GROUP):
		out.append(n)
	return out


# =====================================================================
#  WHAT A HIT MEANS — one function, every weapon, every kind of target
# =====================================================================
## Joules at which a slug goes THROUGH the shell of an explosive barrel rather
## than merely shoving it.
##
## THIS IS THE ONE PLACE IN THE WAVE WHERE MOMENTUM IS THE WRONG CURRENCY AND
## THE FILE SAYS SO. Everything else a weapon does is momentum, because
## everything else is about making mass move. A pierce is not: it is energy
## delivered through a small area into a thin steel shell, and the honest
## consequence of using energy here is a rule a player can learn in two shots —
##
##     Slug Pistol  0.90 kg at 150 m/s  =  10,125 J   goes through
##     Slug Rifle   2.10 kg at 152 m/s  =  24,259 J   goes through
##     Yard Sledge  8.00 kg at  22 m/s  =   1,936 J   does NOT
##     Punt Rig     a plate, no point at all          does NOT
##
## — so a gun pops a barrel and a hammer or a ram only sets one off by throwing
## it hard enough to trip the barrel's OWN impact trigger. Both routes end in
## `DynamiteLink.explode()`, the game's one blast; neither is a second
## explosion, and this file never mentions a barrel by name.
const PIERCE_ENERGY := 4000.0


## Land a shot. `hit` is a raycast result (possibly empty), `momentum` is N·s,
## `energy` is joules, `cap_dv` is the per-body speed ceiling on the impulse and
## `decal` scales the mark left behind.
##
## Returns {kind, dv, at, normal} where `kind` is one of
## "none" / "world" / "prop" / "pierced" / "ragdoll".
func land(hit: Dictionary, dir: Vector3, momentum: float, energy: float,
		cap_dv: float, decal: float = 1.0) -> Dictionary:
	if hit.is_empty():
		return {"kind": "none", "dv": 0.0, "at": Vector3.ZERO, "normal": Vector3.UP}
	var at: Vector3 = hit["position"]
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	var body := body_of_collider(hit.get("collider"))
	# §3's spark burst and afterglow ring, and with them this weapon's own
	# impact voice - `AudioDirector` plays `AudioBank.zap_key(tool_name())` on
	# the `fired` signal `zap()` emits. Same vocabulary as all fourteen tools.
	zap(at, normal, 0.75)
	var fx := WeaponFx.get_fx(self)

	if body is PhysicalBone3D:
		var dv := strike_ragdoll(body as PhysicalBone3D, momentum, dir, at)
		Sfx.play("npc_body_thud", at, {"kind": "npc", "db": -11.0, "unit": 5.0,
				"max_dist": 45.0})
		return {"kind": "ragdoll", "dv": dv, "at": at, "normal": normal}

	var rb := body as RigidBody3D
	if rb != null:
		# A PIERCE, before the impulse: anything carrying a `damage()` method is
		# something that can be broken by being shot, and it should break as the
		# slug arrives rather than after being shoved. Duck-typed on the `logic`
		# child every SandboxEntity hangs its behaviour on, so this file gains no
		# dependency on the entity wave.
		var pierced := false
		var logic := rb.get_node_or_null("logic")
		if logic != null and logic.has_method("damage") and energy >= PIERCE_ENERGY:
			logic.call("damage", energy)
			pierced = true
		var dv := deliver(rb, momentum, dir, at, cap_dv)
		_impact_voice(rb, at)
		return {"kind": "pierced" if pierced else "prop", "dv": dv, "at": at,
				"normal": normal}

	# STATIC WORLD, and it is the only thing that gets a lasting mark.
	#
	# THE HONEST LIMITATION, WRITTEN DOWN: the decals are one world-space
	# MultiMesh, so a mark laid on a prop would hang in the air the moment the
	# prop moved - and in this game everything moves. Marking only what cannot
	# move is the version that is never wrong. Doing it properly needs a decal
	# child per prop and a lifetime for it; nobody has built that.
	if fx != null:
		fx.mark(at, normal, decal)
	_impact_voice(null, at)
	return {"kind": "world", "dv": 0.0, "at": at, "normal": normal}


## HARD RULE 5 AT THE POINT OF IMPACT: wood sounds like wood. The material's own
## clonk out of `AudioBank`, quietly, under the weapon's zap - so a slug into a
## wooden crate and the same slug into a steel girder are audibly different
## events without a single new recipe being written for the weapons.
func _impact_voice(body: Node, at: Vector3) -> void:
	var kind := "concrete"
	if body != null and is_instance_valid(body):
		if body.has_meta("prop_meta"):
			var pm: Variant = body.get_meta("prop_meta")
			if pm is Dictionary:
				kind = String((pm as Dictionary).get("material", kind))
		elif body.has_meta("entity_id"):
			kind = String(ToolEntity.meta(String(body.get_meta("entity_id")))
					.get("material", kind))
	Sfx.play(AudioBank.impact_key(kind), at,
			{"kind": "impact", "db": -12.0, "unit": 5.0, "max_dist": 70.0})
