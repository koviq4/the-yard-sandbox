extends Node3D
class_name Ragdoll

## THE RAGDOLL — an 11-body PhysicalBone3D humanoid (ART_DIRECTION.md §5).
##
## `tools/blender/ragdoll_humanoid.py` exports two things: a skinned mesh on an
## 11-bone armature, and a sidecar (`assets/ragdoll/ragdoll_humanoid.meta.json`)
## that states, in GODOT SPACE, every physics body's shape/centre/axis/mass and
## every joint's position, frame axes and per-axis angular limits in degrees.
## This file is the other half: it reads that sidecar and assembles the rig.
##
##     Ragdoll.spawn(Transform3D(basis, feet_position))          -> Ragdoll
##     Ragdoll.spawn(xform, "yard_olive")                        -> Ragdoll
##     rag.limbs()            -> Array[PhysicalBone3D], 11 of them
##     rag.limb("lower_arm_r")-> one of them
##     rag.settled(tree, t)   -> await; Scenario.settle() cannot see these bodies
##     rag.bend("lower_leg_r")-> signed flexion of a limb against its parent, deg
##     rag.all_finite()       -> false the instant anything goes NaN
##
## THE FOUR THINGS GODOT 4.7 MAKES YOU GET RIGHT, all of them already paid for
## once in tests/scenarios/grip_limb.gd and NOTES.md:
##
##  1. `bone_name` MUST be set AFTER the PhysicalBone3D is a child of the
##     Skeleton3D. The setter resolves the name against its parent skeleton and
##     silently resolves to -1 when there isn't one, and then no joints are ever
##     built — you get eleven loose boxes that look exactly like a rig.
##  2. `physical_bones_start_simulation_on([...])` DOES NOT EXIST. Only the
##     no-argument `physical_bones_start_simulation()` does.
##  3. `Scenario.settle()` only inspects RigidBody3D, so it returns true on its
##     tenth frame no matter what a ragdoll is doing. `settled()` below is the
##     replacement and everything ragdoll-shaped must use it.
##  4. Freezing a limb by putting its body into BODY_MODE_STATIC breaks the
##     joint hanging off it. `freeze_limb()` uses BODY_MODE_KINEMATIC, which is
##     the mode the solver treats as infinite mass but still a live body.
##
## AND THE ONE THIS FILE ADDS: a ragdoll is ONE skinned MeshInstance3D drawn
## from the Skeleton3D, so a limb owns no mesh and `GripBeam` — which finds a
## body's MeshInstance3D children to tint — would tint nothing. Every limb
## therefore carries a `state` shell: a mesh the size of its own collision
## capsule wearing `mat_limb_proxy.tres`, which adds zero to the frame until the
## beam hangs the state overlay on it. Hard rule 6 then lands on a ragdoll limb
## through the SAME code path a crate uses, with no branch in the tool.

const META_PATH := "res://assets/ragdoll/ragdoll_humanoid.meta.json"
const GROUP := "ragdoll"
const LIMB_GROUP := "ragdoll_limb"

## Shells are grown past the collision solid so the tint reads as a sheath
## AROUND the limb rather than fighting the skin for the same pixels. 0.024 m
## rather than the 0.012 it started at, because the visible geometry is not the
## collision capsule: the shoulder ball is 0.072 m where the arm capsule is
## 0.055, so a thin shell left the parts of the limb a player actually looks at
## sticking out through it, and the measured sheen came out at a fifth of the
## swing the same shader gives a crate.
const SHELL_MARGIN := 0.024

const PROXY_MAT := "res://assets/materials/mat_limb_proxy.tres"

## Damping. A ragdoll with none of it never stops twitching (the same limit
## cycle Props.LINEAR_DAMP was measured to cure on a prop stack), and a ragdoll
## with too much falls like it is underwater. These are the values the drop
## tuning landed on: a fall still reads as a fall, and a heap is asleep.
## PARKING A HEAP. §7 asks for aggressive sleep thresholds and this is where a
## ragdoll earns them. Eleven jointed bodies lying on each other are a stiff
## system, and Godot parks a contact ISLAND all together or not at all: measured,
## a rig dropped three metres out of a hang landed correctly, folded, in a heap
## 0.26 m high — and then RANG, still doing 0.12 m/s after twelve seconds and
## 0.09 after twenty, because the island sits just above the engine's own 0.1 m/s
## sleep threshold and every limb keeps nudging its neighbours awake. Left alone
## it would rock for a minute, and eleven bodies that never sleep are eleven
## bodies the solver pays for on every frame of a yard that §7 wants to hold 150.
##
## So the rig parks itself, on the same argument `RagdollScenario.calm()` makes
## about a pendulum: the honest question is not "is every limb still to a
## millimetre" but "is this heap GOING anywhere", which is amplitude, not speed.
## Half a second in which the centre of the whole rig travels under 4 mm and no
## limb is doing more than 0.3 m/s is a heap that has arrived. Sleeping is not
## freezing: the solver wakes any of these bodies on contact, and every path that
## disturbs a ragdoll on purpose — `wake()`, `shove()`, `spin()`, the beam's
## grab, a blast's impulses — wakes it too.
const PARK_SPEED := 0.30       ## m/s; above this nothing is parked
const PARK_TRAVEL := 0.004     ## m the rig's centre may wander over the window
## THREE SECONDS, and the length is the whole safety argument. A rig that is
## still being played with is never quiet for three seconds: `rest()` returns
## the moment a heap is genuinely still, so every scenario and every player
## interaction happens on an AWAKE rig, exactly as before this watchdog existed,
## and only a heap nobody has touched since gets parked. Half a second was tried
## first and it parked heaps out from under the tests themselves - which changed
## nothing physically, but changed the pose a fling started from, and a ragdoll
## whipped round on the beam is a chaotic enough system that a different starting
## pose is a different landing.
const PARK_WINDOW := 180       ## physics frames in the window (three seconds)

const LIMB_LINEAR_DAMP := 0.14
const LIMB_ANGULAR_DAMP := 1.25
const LIMB_FRICTION := 0.85
const LIMB_BOUNCE := 0.0

## Limits are solved, not enforced exactly, so a joint under a real impact
## overshoots its stop for a frame or two. This is the honest allowance a check
## on "a knee never inverts" has to make; measured overshoot under a dynamite
## blast is well inside it.
const LIMIT_SLACK_DEG := 12.0

static var _meta_cache: Dictionary = {}
static var _serial := 0

var outfit: String = ""
var skeleton: Skeleton3D
var model: Node3D
var mesh_instance: MeshInstance3D
var _park: Array[Vector3] = []          ## the parking watchdog's window

var _bones: Dictionary = {}          # bone name -> PhysicalBone3D
var _order: PackedStringArray = []
var _spec: Dictionary = {}           # bone name -> the sidecar's limit dict
var _body_xf: Dictionary = {}        # bone name -> body frame at rest, skel space
## THE FACE. channel id -> value. Bipolar channels run -1..+1 (lowered..raised);
## a channel with no negative shape runs 0..+1. Empty means every channel is at
## zero, which is the deadpan the mesh is modelled in.
var _face: Dictionary = {}
var _face_shape_index: Dictionary = {}   # shape name -> blend shape index

var _flex_parent: Dictionary = {}    # bone name -> flexion axis in the PARENT's frame
var _anchor_parent: Dictionary = {}  # bone name -> the joint point in the PARENT body's frame


# =====================================================================
#  the sidecar
# =====================================================================
static func meta() -> Dictionary:
	if _meta_cache.is_empty():
		var text := FileAccess.get_file_as_string(META_PATH)
		if text.is_empty():
			push_error("Ragdoll: cannot read %s (run tools/bin/blend.sh tools/blender/ragdoll_humanoid.py)" % META_PATH)
			return {}
		var parsed: Variant = JSON.parse_string(text)
		if typeof(parsed) != TYPE_DICTIONARY:
			push_error("Ragdoll: %s is not a JSON object" % META_PATH)
			return {}
		_meta_cache = parsed
	return _meta_cache


## The outfit ids §3's three clothing tones give us, in sidecar order.
static func outfits() -> PackedStringArray:
	var out := PackedStringArray()
	for o in (meta().get("outfits", []) as Array):
		out.append(String((o as Dictionary)["id"]))
	return out


static func outfit_name(id: String) -> String:
	for o in (meta().get("outfits", []) as Array):
		var d: Dictionary = o
		if String(d["id"]) == id:
			return String(d["name"])
	return id


## The bind-pose mesh, for the spawn menu's tile thumbnail and nothing else.
## THE TILE HAS TO SHOW WHICH OUTFIT IT IS. The three menu tiles are the same
## humanoid three times, and with the bare bind-pose mesh they were three
## IDENTICAL blue figures with different captions — the tab drew the labels
## "YARD BLUE / YARD MAROON / YARD OLIVE" over one picture, which is a menu that
## lies about its contents in exactly the way §8's "thumbnails auto-rendered
## from the actual models" is meant to prevent. A tinted ragdoll gets its colour
## from SURFACE OVERRIDES on the instance (see `_apply_outfit`), and a thumbnail
## renderer is handed a Mesh and no instance — so the outfit is baked into a
## copy of the mesh instead, out of the SAME cached materials the real ragdoll
## wears. Three small mesh copies exist for the life of the process; the surface
## materials are shared with every ragdoll in the yard.
static func preview_mesh(outfit_id: String = "") -> Mesh:
	var packed: PackedScene = load(String(meta().get("mesh", "")))
	if packed == null:
		return null
	var root := packed.instantiate()
	var mi := _find_mesh(root)
	var m: Mesh = mi.mesh if mi != null else null
	root.free()
	if m == null or outfit_id == "":
		return m
	var want: Dictionary = {}
	for o in (meta().get("outfits", []) as Array):
		if String((o as Dictionary)["id"]) == outfit_id:
			want = o
			break
	if want.is_empty():
		return m
	var tinted := m.duplicate() as Mesh
	for i in tinted.get_surface_count():
		var mat := tinted.surface_get_material(i)
		var mat_name := "" if mat == null else String(mat.resource_name)
		for slot in ["shirt", "pants", "boots"]:
			if mat_name.contains(slot):
				tinted.surface_set_material(i, _outfit_material(mat, String(want[slot])))
	return tinted


# =====================================================================
#  the spawn menu
# =====================================================================
## ONE CALL PER OUTFIT, exactly the shape `SpawnCatalog`'s header specifies, so
## the RAGDOLLS tab fills itself and nothing in `scripts/ui/` is touched.
##
## Three tiles rather than one, because §3 gives ragdoll clothing three tones
## and a tab with a single grey tile called "Ragdoll" tells a player less than a
## row of three people in different workwear. The tile thumbnail renders the
## bind pose, which is a figure standing up — the last time it ever will be.
static func register() -> void:
	if meta().is_empty():
		return
	for entry in (meta().get("outfits", []) as Array):
		var d: Dictionary = entry
		var id := String(d["id"])
		var mesh := preview_mesh(id)
		SpawnCatalog.add("ragdolls", "ragdoll_%s" % id, String(d["name"]),
				func(xform: Transform3D) -> Node3D:
					# The menu's ghost sits where a PROP's centre would go; a
					# ragdoll's origin is at its FEET, so it is dropped in from
					# the ghost's height rather than buried under it. It falls
					# a few centimetres and lands, which is the correct first
					# thing for a ragdoll to do.
					var at := xform
					at.origin.y += 0.9
					return spawn(at, id),
				mesh, "Ragdolls")


# =====================================================================
#  spawn
# =====================================================================
## `xform` places the ragdoll's FEET, matching the export's origin, so
## `Ragdoll.spawn(Transform3D(Basis(), Vector3(x, Yard.PLAZA_Y, z)))` stands one
## on the plaza. `outfit` is one of `outfits()`; "" takes the first.
static func spawn(xform: Transform3D = Transform3D.IDENTITY, outfit_id: String = "",
		parent: Node = null) -> Ragdoll:
	return place(Ragdoll.new(), xform, outfit_id, parent, "ragdoll")


## THE SAME FACTORY, WITH THE INSTANCE HANDED IN — so a SUBCLASS of Ragdoll can
## be built by exactly this code rather than by a copy of it. The NPC wave's
## `Civilian` is one: it is a ragdoll that also walks, and everything below
## (the sidecar, the skinned model, the eleven bodies, the ten joints, the undo
## entry, the cleanup hook) has to be identical or a civilian would be a second
## kind of ragdoll with its own bugs. `_build()` is the seam a subclass extends.
##
## Nothing else changed: `spawn()` above is this call with a plain `Ragdoll`.
static func place(rag: Ragdoll, xform: Transform3D = Transform3D.IDENTITY,
		outfit_id: String = "", parent: Node = null, prefix: String = "ragdoll") -> Ragdoll:
	var m := meta()
	if m.is_empty():
		rag.free()
		return null
	_serial += 1
	rag.name = "%s_%03d" % [prefix, _serial]
	rag.outfit = outfit_id if outfit_id != "" else String((m["outfits"][0] as Dictionary)["id"])

	var host := parent
	if host == null:
		var scene := (Engine.get_main_loop() as SceneTree).current_scene
		host = scene.get_node_or_null("PropRoot") if scene != null else null
		if host == null:
			host = scene
	if host == null:
		push_error("Ragdoll.place: nothing to parent to")
		rag.free()
		return null
	host.add_child(rag)
	rag.global_transform = xform
	rag._build(m)
	# TELL THE SESSION, so Z after a ragdoll spawn takes it back out again. This
	# is the one place a rig is ever made, which is what makes one line here
	# cover the Q menu, every scenario and anything a later wave adds — exactly
	# the way `Props.spawned` covers every prop. Reached by node path rather than
	# by class for the same reason the `cleaned` hook below is: this file must
	# not depend on the sandbox, and the sandbox already depends on this one.
	# `record_ragdoll_spawn()` is a no-op while a load or an undo is rebuilding.
	var session := rag.get_node_or_null("/root/Sandbox")
	if session != null and session.has_method("record_ragdoll_spawn"):
		session.call("record_ragdoll_spawn", rag)
	return rag


func _build(m: Dictionary) -> void:
	add_to_group(GROUP)
	set_meta("ragdoll", true)

	var packed: PackedScene = load(String(m["mesh"]))
	if packed == null:
		push_error("Ragdoll: cannot load %s (did you run tools/bin/import.sh?)" % m["mesh"])
		return
	model = packed.instantiate() as Node3D
	model.name = "model"
	add_child(model)

	skeleton = _find_skeleton(model)
	mesh_instance = _find_mesh(model)
	if skeleton == null or mesh_instance == null:
		push_error("Ragdoll: %s has no Skeleton3D / MeshInstance3D" % m["mesh"])
		return
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON   # hard rule 7
	# A skinned mesh is culled against the BIND pose's box. A ragdoll spends its
	# whole life a long way from that box, and a culled ragdoll is an invisible
	# one - so give the renderer the slack the rig can actually reach.
	mesh_instance.extra_cull_margin = 3.0
	_apply_outfit(m)
	_build_face(m)

	# The sidecar's numbers are in the .glb ROOT's space (feet at the origin);
	# every offset a PhysicalBone3D wants is in SKELETON space. One transform
	# converts, and it is composed from the node transforms rather than from
	# global_transform so this works whether or not we are in the tree yet.
	var to_skel := _relative(skeleton, model).affine_inverse()

	for entry in (m["bodies"] as Array):
		_add_limb(entry as Dictionary, to_skel)
	_order = PackedStringArray(_bones.keys())

	# The joints are only built when simulation starts, and a body that is
	# already touching its neighbour when that happens is a body the solver has
	# to push apart — which is what "the ragdoll exploded on spawn" actually is.
	# Parent/child pairs overlap by design (a capsule caps at the joint), so
	# they never collide with each other.
	for entry in (m["bodies"] as Array):
		var d: Dictionary = entry
		var parent_name := String(d.get("parent", ""))
		if parent_name != "" and _bones.has(parent_name):
			(_bones[d["bone"]] as PhysicalBone3D).add_collision_exception_with(_bones[parent_name])

	skeleton.physical_bones_start_simulation()
	_arm_ccd()
	set_physics_process(true)

	# X CLEANS THE YARD, AND THAT HAS TO INCLUDE THE BODIES. `Sandbox.cleanup()`
	# sweeps group `prop`, and a ragdoll is deliberately not in it - it is not a
	# RigidBody3D and every "for p in group prop" in the game would have to grow
	# a null check. So the ragdoll listens for the cleanup instead and takes
	# itself away, which is one line here rather than an edit to a wave this one
	# does not own. (Undo does not bring it back; that is logged in NOTES.md.)
	var sandbox := get_node_or_null("/root/Sandbox")
	if sandbox != null and sandbox.has_signal("cleaned"):
		sandbox.cleaned.connect(func(_n: int) -> void: queue_free())


## SHOULD A RAGDOLL LIMB CARRY CCD? THE ARITHMETIC SAYS YES AND THE WORLD SAYS
## NO, AND THE WORLD WINS.
##
## The tunnelling wave armed `Props.spawn()` for props whose thinnest collider
## limb is under `Props.CCD_MIN_LIMB`, and flagged in its own handoff that limbs
## were outside the gate and that "a forearm is thinner than most of what I
## armed". Measured off this rig's own sidecar, that is exactly right — ALL
## ELEVEN bodies are under the gate and TEN of them are under the 0.200 m cliff
## that wave measured off the world:
##
##     lower_arm 0.096   upper_arm 0.110   lower_leg 0.136   upper_leg 0.164
##     head 0.196        pelvis 0.210      torso 0.220
##
## A 0.096 m forearm is thinner than the 0.120 m board that went clean through a
## 0.14 m deck in that wave's ladder, and a body dropped from 9.5 m moves 0.227 m
## in one 1/60 s step — two and a half times the forearm's whole thickness.
##
## THREE THINGS GODOT 4.7 MAKES YOU GET RIGHT HERE, and they are why this is a
## function rather than a line in `_add_limb()`:
##
##  1. **`PhysicalBone3D` HAS NO `continuous_cd`.** It is a `PhysicsBody3D`, not
##     a `RigidBody3D`, and the property does not exist on it. The flag is set
##     through the server —
##     `PhysicsServer3D.body_set_enable_continuous_collision_detection()` — on
##     the body's own RID, which is the same flag the RigidBody3D property
##     writes.
##  2. **AFTER `physical_bones_start_simulation()`, not before.** Starting the
##     simulation is what puts these bodies into the space and builds the joints
##     (see trap 1 in this file's header, which is the same shape of mistake:
##     configuring a bone before the engine has the thing you are configuring).
##  3. **It is ASSERTED, not assumed.** `body_is_continuous_collision_detection_enabled()`
##     reads the flag back, so `ragdoll_ccd()` below can be checked from a
##     scenario rather than trusted — there is no property to inspect in the
##     inspector and nothing else would ever notice it silently failing.
##
## AND THE ANSWER, MEASURED IN BOTH DIRECTIONS, IS **NO**. `LIMB_CCD` is false.
##
## The arithmetic above is correct and it is not what happens. A ragdoll was
## dropped onto `prop_tunnel`'s own rig — a 0.14 m deck twelve metres up with
## clear air under it — from 20 m AND from 45 m, with the server flag read back
## to prove it really was off:
##
##     flag OFF, 45 m   under the deck at rest: NONE
##                      deepest excursion below the deck: 0.000 m
##                      worst resting limb penetration: 0.0117 m
##     flag ON,  20 m   identical, to four decimal places
##
## A LIMB NEVER TRAVELS ALONE. Eleven bodies arrive across a 1.8 m span on the
## same frame and three of them (torso 0.220, pelvis 0.210, head 0.196) are
## thicker than the step; whichever lands first takes the contact, the island
## solves together, and the joints hold the thin ones to it. The thing the
## arithmetic describes — a 0.096 m body meeting a 0.14 m deck at 0.33 m per
## step with nothing else touching — is not a state an intact rig is ever in.
##
## AND IT IS NOT FREE. Turning it on costs a check in `npc_civilian`, measured
## as a clean A/B in two consecutive launches with this one line as the only
## difference:
##
##     limbs armed    npc_civilian 115/2 — "[blast] a charge at its feet is
##                    lethal" reads health 53 and "...and it stays down" reads
##                    the head back at 1.82 m
##     limbs unarmed  npc_civilian 117/0
##
## `Civilian._watch_violence()` reads damage off the PELVIS'S VELOCITY over a
## rolling window, and a swept contact changes the shape of that trace: the same
## charge is registered as a different number of smaller hits, and a point-blank
## detonation stops being fatal. That is a real behaviour the game asserts, given
## up for a hazard that does not measurably exist.
##
## So the machinery stays, the flag does not, and BOTH halves are re-measured
## every run: `prop_tunnel` section 10 drops rigs on all four surfaces and
## section 11 repeats the bridge drop from 45 m with the flag forced ON, so the
## day a rig does start going through a deck, the file says so instead of this
## comment.
##
## The gate would be `Props.CCD_MIN_LIMB` itself and not a copy of the number,
## for the reason argued in `tool_entity.gd`: one balance constant, one place.
const LIMB_CCD := false


func _arm_ccd() -> void:
	for bn in _bones:
		var pb: PhysicalBone3D = _bones[bn]
		if not is_instance_valid(pb):
			continue
		PhysicsServer3D.body_set_enable_continuous_collision_detection(
				pb.get_rid(),
				LIMB_CCD and limb_min_limb(pb) < Props.CCD_MIN_LIMB)


## The thinnest dimension of a limb's own collision solid, in metres — the same
## question `Props.min_collider_limb()` asks of a prop's sidecar, asked of the
## shape the rig actually built.
static func limb_min_limb(pb: PhysicalBone3D) -> float:
	if pb == null or not is_instance_valid(pb):
		return 1.0
	var cs := pb.get_node_or_null("col") as CollisionShape3D
	var sh: Shape3D = cs.shape if cs != null else null
	if sh is BoxShape3D:
		var s := (sh as BoxShape3D).size
		return minf(s.x, minf(s.y, s.z))
	if sh is CapsuleShape3D:
		var c := sh as CapsuleShape3D
		return minf(2.0 * c.radius, c.height)
	if sh is SphereShape3D:
		return 2.0 * (sh as SphereShape3D).radius
	if sh is CylinderShape3D:
		var cy := sh as CylinderShape3D
		return minf(2.0 * cy.radius, cy.height)
	return 1.0


## What the physics server says about a limb, read back rather than assumed.
static func ragdoll_ccd(pb: PhysicalBone3D) -> bool:
	if pb == null or not is_instance_valid(pb):
		return false
	return PhysicsServer3D.body_is_continuous_collision_detection_enabled(pb.get_rid())


func _add_limb(d: Dictionary, to_skel: Transform3D) -> void:
	var bone_name := String(d["bone"])
	var idx := skeleton.find_bone(bone_name)
	if idx < 0:
		push_error("Ragdoll: %s has no bone '%s'" % [META_PATH, bone_name])
		return

	var axis := _v3(d["axis"])
	var body_xf := to_skel * Transform3D(_basis_from_y(axis), _v3(d["centre"]))
	var rest := skeleton.get_bone_global_rest(idx)

	var pb := PhysicalBone3D.new()
	pb.name = bone_name

	var cs := CollisionShape3D.new()
	cs.name = "col"
	cs.shape = _shape(d)
	pb.add_child(cs)

	# Hard rule 6's carrier. See the header.
	var shell := MeshInstance3D.new()
	shell.name = "state"
	shell.mesh = _shell_mesh(d)
	shell.material_override = load(PROXY_MAT)
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pb.add_child(shell)

	skeleton.add_child(pb)          # FIRST. See trap 1 in the header.
	pb.bone_name = bone_name
	pb.mass = maxf(0.05, float(d["mass"]))
	pb.friction = LIMB_FRICTION
	pb.bounce = LIMB_BOUNCE
	pb.linear_damp = LIMB_LINEAR_DAMP
	pb.angular_damp = LIMB_ANGULAR_DAMP
	pb.can_sleep = true
	pb.body_offset = rest.affine_inverse() * body_xf

	var joint: Variant = d.get("joint", null)
	if joint == null:
		pb.joint_type = PhysicalBone3D.JOINT_TYPE_NONE
	else:
		_configure_joint(pb, joint as Dictionary, body_xf, to_skel)

	pb.add_to_group(LIMB_GROUP)
	pb.set_meta("ragdoll_bone", bone_name)
	_bones[bone_name] = pb
	_body_xf[bone_name] = body_xf


## THE JOINT. `joint_offset` is the joint's frame expressed in THIS BODY's local
## space (Godot then re-expresses the same world frame in the parent's space for
## the other end), so both the position and the ORIENTATION of the stop live
## here. The sidecar hands over two world axes:
##
##     x  down the child limb  — the twist axis
##     z  the character's right — the flexion axis
##
## so a rotation about z swings the limb forward, which is why a knee's z range
## is negative-only and an elbow's is positive-only. Every joint is a 6DOF
## because that is the only one of Godot's five whose three axes are named and
## independent: a cone twist would have to guess which axis the engine calls the
## twist, and a hinge cannot say "and 15 degrees of tibial rotation".
func _configure_joint(pb: PhysicalBone3D, j: Dictionary, body_xf: Transform3D,
		to_skel: Transform3D) -> void:
	pb.joint_type = PhysicalBone3D.JOINT_TYPE_6DOF
	var jx := (to_skel.basis * _v3(j["x"])).normalized()
	var jz := (to_skel.basis * _v3(j["z"])).normalized()
	jz = (jz - jx * jz.dot(jx))
	if jz.length() < 0.01:
		jz = jx.cross(Vector3.UP)
		if jz.length() < 0.01:
			jz = jx.cross(Vector3.RIGHT)
	jz = jz.normalized()
	var jy := jz.cross(jx)
	var frame := Transform3D(Basis(jx, jy, jz), to_skel * _v3(j["pos"]))
	pb.joint_offset = body_xf.affine_inverse() * frame
	# The flexion axis, kept in the PARENT body's frame. `bend()` measures the
	# child against the parent, so the axis it measures about has to be the
	# parent's, not the child's - otherwise a twisted limb reports a bend it
	# does not have.
	var bone_name := String(pb.name)
	var parent_xf: Transform3D = _body_xf.get(_parent_of(bone_name), body_xf)
	_flex_parent[bone_name] = (parent_xf.basis.inverse() * frame.basis.z).normalized()
	# ...and the joint POINT in the parent's frame, so `joint_gap()` can ask the
	# only question that means "the rig is still in one piece": are the two ends
	# of this joint still in the same place?
	_anchor_parent[bone_name] = parent_xf.affine_inverse() * frame.origin

	var lim: Dictionary = j["limits"]
	for a in ["x", "y", "z"]:
		var axis := String(a)
		var pair: Array = lim[axis]
		pb.set("joint_constraints/%s/angular_limit_enabled" % axis, true)
		pb.set("joint_constraints/%s/angular_limit_lower" % axis, float(pair[0]))
		pb.set("joint_constraints/%s/angular_limit_upper" % axis, float(pair[1]))
		# THE ANGULAR STOPS WERE TIGHTENED ONCE AND PUT BACK. softness 0.85 /
		# erp 0.8 does hold an elbow that softness 0.5 lets fold 40 degrees past
		# full flexion when the beam whips the body round by that forearm - but
		# it buys it with the same currency the LINEAR experiment below was
		# rejected for: measured on the identical run, the worst socket
		# separation after a 10 m drop went from 0.0023 m to 0.0403 m and a
		# dynamite blast pulled an elbow's two ends 0.0608 m apart. A rig that
		# holds its hinges by coming apart at the sockets is not holding
		# anything. 0.5/0.5 stays.
		pb.set("joint_constraints/%s/angular_limit_softness" % axis, 0.5)
		pb.set("joint_constraints/%s/angular_damping" % axis, 1.0)
		pb.set("joint_constraints/%s/angular_restitution" % axis, 0.0)
		pb.set("joint_constraints/%s/erp" % axis, 0.5)
		# TRANSLATION IS LOCKED: a limb that can slide out of its socket is a
		# limb that will, the first time a blast hits it.
		#
		# AND THE SOFTNESS/ERP ARE LEFT AT THEIR DEFAULTS ON PURPOSE. It looks
		# obvious that a joint holds harder with `linear_limit_softness` at 1.0
		# and `erp` at 0.9, and it was tried: measured against this default,
		# a hanging ragdoll's elbow went from 0.0015 m of socket separation to
		# 0.062 m, a 9 m drop from 0.0039 m to 0.22 m, and a dynamite blast tore
		# the rig 12.7 m apart. In this solver 1.0 is the SOFT end of that
		# parameter, not the rigid one. The numbers above are what the defaults
		# actually deliver, and they are the reason nothing here is "tuned".
		pb.set("joint_constraints/%s/linear_limit_enabled" % axis, true)
		pb.set("joint_constraints/%s/linear_limit_lower" % axis, 0.0)
		pb.set("joint_constraints/%s/linear_limit_upper" % axis, 0.0)
	_spec[pb.name] = lim


# =====================================================================
#  outfits
# =====================================================================
## §3 gives ragdoll clothing three tones and no more, so an outfit is a
## recolour of the shirt / pants / boots SURFACES of the one shared mesh. Each
## (surface, hex) pair is derived once into a material and cached statically, so
## a yard full of ragdolls in three outfits owns nine materials, not nine per
## ragdoll — the same rule Props._shared_material() follows for prop tints.
static var _outfit_mats: Dictionary = {}


func _apply_outfit(m: Dictionary) -> void:
	var want: Dictionary = {}
	for o in (m.get("outfits", []) as Array):
		if String((o as Dictionary)["id"]) == outfit:
			want = o
			break
	if want.is_empty():
		return
	var by_slot := {"shirt": "shirt", "pants": "pants", "boots": "boots"}
	var mesh := mesh_instance.mesh
	for i in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i)
		var mat_name := "" if mat == null else String(mat.resource_name)
		for slot in by_slot:
			if not mat_name.contains(slot):
				continue
			var hex := String(want[slot])
			mesh_instance.set_surface_override_material(i, _outfit_material(mat, hex))
	set_meta("ragdoll_outfit", outfit)


# =====================================================================
#  THE FACE — §5's "friendly-neutral face", and now a poseable one
# =====================================================================
## WHAT EXISTED BEFORE THIS: two eyes, two brows, a nose and a mouth, built by
## `tools/blender/ragdoll_humanoid.py` on the surface of the skull ellipsoid,
## JOINED into the same single skinned mesh as the boots and weighted to the
## `head` bone. A face you could photograph and could not move — which is why a
## previous wave flagged Faceposer as needing "a face rig the ragdoll does not
## have yet".
##
## WHAT IT IS NOW: seven morph targets on that same mesh, authored in the same
## re-runnable script (hard rule 1), driven through FOUR channels.
##
##   brow   -1 lowered ... 0 level ... +1 raised
##   eyes   -1 shut    ... 0 open  ... +1 wide
##   mouth  -1 frown   ... 0 flat  ... +1 smile
##   jaw     0 shut    ...           ... +1 open
##
## THREE THINGS THAT MAKE THIS WORK ON EVERYTHING, not just on a plain ragdoll:
##
##  1. **It is a property of the MeshInstance3D, not of the Mesh.** Blend shape
##     WEIGHTS are per-instance and the Mesh is shared, so twenty ragdolls in
##     the yard wear twenty expressions and cost one mesh. `Civilian` and
##     `Fighter` extend `Ragdoll` and get all of it with no line written there.
##  2. **`BLEND_SHAPE_MODE_NORMALIZED`, set explicitly, and the arithmetic is
##     why.** Godot's glTF importer stores a morph target as an ABSOLUTE array
##     of vertex positions, not as the delta glTF carried — read it back with
##     `surface_get_blend_shape_arrays()` and the untouched vertices are exactly
##     the base mesh's. NORMALIZED is the mode that matches that storage:
##     `v = base*(1 - sum w) + sum(w_i * shape_i)`, and since every `shape_i` is
##     `base + d_i`, two channels at once give `base + d_1 + d_2` — additive and
##     exact, at any weights. RELATIVE, which assumes deltas, computes
##     `base + w*shape` and adds a whole second copy of the vertex's position:
##     setting one channel to 1.0 threw the entire head across the frame and
##     changed **1,292 of 1,296** pixels of a face window that should have moved
##     a brow. It is set here rather than left to the importer's default so the
##     day somebody re-exports the mesh, this file still says which arithmetic
##     it is relying on.
##  3. **The shapes are looked up BY NAME out of the sidecar**, never by index.
##     The Blender script states the order and the meaning; this file states
##     neither, so adding an eighth shape cannot silently rotate the meaning of
##     the other seven.
##
## §1 IS THE BUDGET: deadpan, not cartoon. Nothing moves further than 30 mm on a
## 1.78 m figure and no feature changes shape — a brow goes up and down, an eye
## narrows, a mouth curves, a jaw drops. There is no tongue, no cheek and no
## wrinkle, and there is no channel that can make this face mug at you.
func _build_face(m: Dictionary) -> void:
	_face_shape_index.clear()
	if mesh_instance == null or mesh_instance.mesh == null:
		return
	var mesh := mesh_instance.mesh
	for i in mesh.get_blend_shape_count():
		_face_shape_index[String(mesh.get_blend_shape_name(i))] = i
	if _face_shape_index.is_empty():
		return
	# See note 2. The Mesh is shared, so this is set once for every ragdoll in
	# the process and is idempotent.
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	_apply_face()


## The channel table, straight out of the sidecar the Blender script wrote.
## [{id, name, neg, pos}] — `neg` is "" for a channel that only goes one way.
static func face_channels() -> Array:
	return ((meta().get("face", {}) as Dictionary).get("channels", []) as Array)


static func face_channel(id: String) -> Dictionary:
	for c in face_channels():
		if String((c as Dictionary)["id"]) == id:
			return c
	return {}


## Is a channel bipolar (-1..+1) or one-way (0..+1)?
static func face_bipolar(id: String) -> bool:
	return String(face_channel(id).get("neg", "")) != ""


## Does this build's mesh actually carry the morph targets the sidecar names?
## A scenario asks this rather than trusting that the .glb was re-exported.
func has_face() -> bool:
	return not _face_shape_index.is_empty()


func face_shapes() -> PackedStringArray:
	var out := PackedStringArray()
	for c in (meta().get("face", {}) as Dictionary).get("shapes", []):
		out.append(String(c))
	return out


func face_value(id: String) -> float:
	return float(_face.get(id, 0.0))


## Set one channel. Clamped to the channel's own range; a one-way channel
## cannot be driven negative, because there is no shape there to drive.
func set_face(id: String, v: float) -> void:
	var ch := face_channel(id)
	if ch.is_empty():
		return
	var lo := -1.0 if String(ch.get("neg", "")) != "" else 0.0
	_face[id] = clampf(v, lo, 1.0)
	_apply_face()


## Every channel at once, in the shape save/load carries. Unknown ids are
## ignored rather than stored, so a slot from a build with a channel this one
## does not have restores the channels they share.
func set_face_state(d: Dictionary) -> void:
	for id in d:
		if not face_channel(String(id)).is_empty():
			_face[String(id)] = clampf(float(d[id]), -1.0, 1.0)
	_apply_face()


## What to save. Channels sitting at zero are LEFT OUT — a deadpan face is the
## default and writing four zeros into every ragdoll in every slot would make
## the common case the expensive one.
func face_state() -> Dictionary:
	var out := {}
	for id in _face:
		if not is_zero_approx(float(_face[id])):
			out[id] = float(_face[id])
	return out


func face_is_neutral() -> bool:
	return face_state().is_empty()


func clear_face() -> void:
	_face.clear()
	_apply_face()


## Push the four channels onto the seven morph targets. A bipolar channel drives
## ONE of its two shapes and zeroes the other, so the two can never both be up —
## which is the whole reason the player is given four controls and not seven.
func _apply_face() -> void:
	if mesh_instance == null or _face_shape_index.is_empty():
		return
	for c in face_channels():
		var ch: Dictionary = c
		var v := face_value(String(ch["id"]))
		_set_shape(String(ch.get("pos", "")), maxf(v, 0.0))
		_set_shape(String(ch.get("neg", "")), maxf(-v, 0.0))


func _set_shape(shape_name: String, w: float) -> void:
	if shape_name == "" or not _face_shape_index.has(shape_name):
		return
	mesh_instance.set_blend_shape_value(int(_face_shape_index[shape_name]), w)


## What the renderer is actually being told, for a scenario that wants to check
## the channels reached the mesh rather than the dictionary.
func face_shape_weight(shape_name: String) -> float:
	if mesh_instance == null or not _face_shape_index.has(shape_name):
		return -1.0
	return mesh_instance.get_blend_shape_value(int(_face_shape_index[shape_name]))


## NAMED LOOKS, and they are deliberately dry. §1 says the comedy comes from the
## ragdolls and the physics, not from a stylised face, so there is no grin, no
## rage and no wink here: these are the five faces a person makes while standing
## in a yard being thrown about by a gravity gun.
const LOOKS := {
	"neutral": {},
	"blink": {"eyes": -1.0},
	"wary": {"brow": -0.55, "eyes": -0.35, "mouth": -0.2},
	"startled": {"brow": 0.85, "eyes": 0.9, "jaw": 0.55},
	"gormless": {"brow": 0.25, "eyes": 0.15, "jaw": 0.35},
	"unimpressed": {"brow": -0.7, "eyes": -0.15, "mouth": -0.35},
}
const LOOK_ORDER := ["neutral", "blink", "wary", "startled", "gormless",
		"unimpressed"]


func set_look(id: String) -> bool:
	if not LOOKS.has(id):
		return false
	_face.clear()
	set_face_state(LOOKS[id] as Dictionary)
	return true


## Which named look this face is currently wearing, or "" for something the
## player dialled in themselves.
func current_look() -> String:
	var now := face_state()
	for id in LOOK_ORDER:
		var want: Dictionary = LOOKS[id]
		var same := want.size() == now.size()
		if same:
			for k in want:
				if not now.has(k) or absf(float(now[k]) - float(want[k])) > 0.001:
					same = false
					break
		if same:
			return String(id)
	return ""


static func _outfit_material(base: Material, hex: String) -> Material:
	var key := "%s|%s" % ["" if base == null else base.resource_name, hex]
	if _outfit_mats.has(key):
		return _outfit_mats[key]
	var std := base as StandardMaterial3D
	var derived: StandardMaterial3D
	if std != null:
		derived = std.duplicate() as StandardMaterial3D
	else:
		derived = StandardMaterial3D.new()
		derived.roughness = 0.8
	derived.resource_name = "rag_%s" % hex.substr(1)
	derived.albedo_color = Color(hex)
	_outfit_mats[key] = derived
	return derived


# =====================================================================
#  public api
# =====================================================================
func limbs() -> Array[PhysicalBone3D]:
	var out: Array[PhysicalBone3D] = []
	for n in _order:
		out.append(_bones[n])
	return out


func limb(bone_name: String) -> PhysicalBone3D:
	return _bones.get(bone_name, null)


func limb_names() -> PackedStringArray:
	return _order.duplicate()


## Where the ragdoll IS, for a camera that wants to look at it. The pelvis is
## the honest answer: it is the heaviest single body and it is what a heap is
## piled around.
func centre() -> Vector3:
	var p := limb("pelvis")
	return p.global_position if p != null else global_position


## The axis-aligned world bounds of the whole rig. `height()` off this is what
## says "it landed in a heap" rather than "it is standing up".
func bounds() -> AABB:
	var box := AABB()
	var first := true
	for b in limbs():
		if not is_instance_valid(b):
			continue
		if first:
			box = AABB(b.global_position, Vector3.ZERO)
			first = false
		else:
			box = box.expand(b.global_position)
	return box


## The whole point of a settle helper: Scenario.settle() cannot see these
## bodies at all (they are not RigidBody3D) and answers true on frame ten.
func settled(tree: SceneTree, timeout: float = 8.0, eps: float = 0.0015,
		quiet_needed: int = 20) -> bool:
	var last: Array[Vector3] = []
	for b in limbs():
		last.append(b.global_position)
	var quiet := 0
	var t := 0.0
	while t < timeout:
		await tree.physics_frame
		t += 1.0 / 60.0
		# A SLEEPING RIG IS AT REST, whatever its velocity fields say - the same
		# reading `Scenario.settle()` argues for at length on a RigidBody3D, and
		# for the same reason: Godot does not zero the velocities when it parks a
		# body. Eleven jointed bodies are one contact island, so they sleep
		# together or not at all, which makes this an all-or-nothing test rather
		# than a per-limb one.
		if asleep():
			return true
		var worst := 0.0
		var live := limbs()
		for i in live.size():
			if i >= last.size():
				break
			worst = maxf(worst, last[i].distance_to(live[i].global_position))
			last[i] = live[i].global_position
		if worst < eps:
			quiet += 1
			if quiet >= quiet_needed:
				return true
		else:
			quiet = 0
	return false


## The parking watchdog. See PARK_SPEED above for why it exists.
func _physics_process(_delta: float) -> void:
	if _bones.is_empty():
		return
	# A posed rig hanging from a pinned limb is a PENDULUM, not a heap, and one
	# the player put there on purpose. It never gets parked underneath them.
	if not frozen_limbs().is_empty():
		_park.clear()
		return

	var live := limbs()
	var sleeping := 0
	var held := false
	for b in live:
		if not bool(b.can_sleep):
			held = true
		if bool(PhysicsServer3D.body_get_state(b.get_rid(),
				PhysicsServer3D.BODY_STATE_SLEEPING)):
			sleeping += 1
	if sleeping == live.size() and not held:
		return                                   # parked, and nobody wants it
	# ONE DISTURBED LIMB WAKES ALL ELEVEN. A parked heap is one contact island,
	# but the Grip Beam wakes only the limb it grabbed — and dragging a forearm
	# whose ten neighbours are still asleep pulls the elbow through its own stop:
	# measured, an arm flung at 14 m/s came back with the elbow at -175 degrees
	# against a [-6..145] limit, on a rig that was otherwise intact. A mixed
	# island is never a resting state, so anything that touches one limb un-parks
	# the rest before the joints have to argue about it.
	if sleeping > 0:
		wake()
		_park.clear()
		return
	if held or max_speed() > PARK_SPEED:
		_park.clear()
		return
	_park.append(centre())
	while _park.size() > PARK_WINDOW:
		_park.remove_at(0)
	if _park.size() < PARK_WINDOW:
		return
	var lo: Vector3 = _park[0]
	var hi: Vector3 = _park[0]
	for p in _park:
		lo = Vector3(minf(lo.x, p.x), minf(lo.y, p.y), minf(lo.z, p.z))
		hi = Vector3(maxf(hi.x, p.x), maxf(hi.y, p.y), maxf(hi.z, p.z))
	if (hi - lo).length() > PARK_TRAVEL:
		return
	for b in limbs():
		b.linear_velocity = Vector3.ZERO
		b.angular_velocity = Vector3.ZERO
		PhysicsServer3D.body_set_state(b.get_rid(),
				PhysicsServer3D.BODY_STATE_SLEEPING, true)
	_park.clear()


## Every limb parked by the solver. A frozen (kinematic) limb does not count
## against it - it is not asleep, it is pinned, and it is not going anywhere.
func asleep() -> bool:
	for b in limbs():
		if b.has_meta("gripbeam_frozen") and bool(b.get_meta("gripbeam_frozen")):
			continue
		if not bool(PhysicsServer3D.body_get_state(b.get_rid(),
				PhysicsServer3D.BODY_STATE_SLEEPING)):
			return false
	return true


## The fastest limb, m/s. What a settle that ran out of time should report.
func max_speed() -> float:
	var v := 0.0
	for b in limbs():
		v = maxf(v, b.linear_velocity.length())
	return v


## Every limb's position and orientation is a real number. (Not `is_finite`:
## that is a global function this class would otherwise shadow for itself.)
func all_finite() -> bool:
	for b in limbs():
		if not is_instance_valid(b):
			return false
		var t := b.global_transform
		for v in [t.origin, t.basis.x, t.basis.y, t.basis.z]:
			if not (is_finite(v.x) and is_finite(v.y) and is_finite(v.z)):
				return false
		var lv: Vector3 = b.linear_velocity
		if not (is_finite(lv.x) and is_finite(lv.y) and is_finite(lv.z)):
			return false
	return true


## SIGNED FLEXION OF A LIMB AGAINST ITS PARENT, in degrees, in the joint's own
## frame — the measurement "a knee must never invert" actually needs.
##
## It is NOT the unsigned angle between two segments: a knee bent 30 degrees the
## right way and 30 degrees the wrong way both read 30. So this takes the angle
## about the joint's world flexion axis, signed, which is the same number the
## sidecar's `z` limits are written in. Positive swings the limb forward.
func bend(bone_name: String) -> float:
	var b := limb(bone_name)
	if b == null:
		return 0.0
	var parent_name := _parent_of(bone_name)
	var p := limb(parent_name)
	if p == null:
		return 0.0
	var flex: Vector3 = _flex_parent.get(bone_name, Vector3.RIGHT)
	var axis := (p.global_basis * flex).normalized()
	var a := _limb_dir(p)
	var c := _limb_dir(b)
	return rad_to_deg(atan2(axis.dot(a.cross(c)), a.dot(c)))


## The range the sidecar authored for that joint's flexion axis, degrees.
func bend_limits(bone_name: String) -> Vector2:
	var lim: Variant = _spec.get(bone_name, null)
	if lim == null:
		return Vector2.ZERO
	var pair: Array = (lim as Dictionary)["z"]
	return Vector2(float(pair[0]), float(pair[1]))


# =====================================================================
#  freeze one limb, leave the rest hanging
# =====================================================================
## §9's interaction bar: "pose and freeze a ragdoll limb by limb". KINEMATIC,
## not STATIC — see trap 4 in the header. A kinematic body has infinite mass to
## the solver but is still a live body, so the joints hanging off it keep
## working and the rest of the ragdoll dangles from the frozen arm.
func freeze_limb(bone_name: String, on: bool = true) -> void:
	var b := limb(bone_name)
	if b == null:
		return
	set_limb_frozen(b, on)


## THROUGH THE ONE FREEZE, NOT A SECOND ONE. `GripBeam.set_frozen()` is where a
## prop's freeze lives - the cyan flash, the steady sheen, the `gripbeam_frozen`
## meta - and a limb has to produce the SAME state or hard rule 6 is true when
## you press R and a lie when the context menu or a scenario does it. The beam's
## own freeze already knows a PhysicalBone3D needs BODY_MODE_KINEMATIC rather
## than STATIC (see the comment there); this only supplies the fallback for a
## tree with no beam in it, and wakes the limb again on the way out.
static func set_limb_frozen(b: PhysicalBone3D, on: bool) -> void:
	if b == null or not is_instance_valid(b):
		return
	if on:
		b.linear_velocity = Vector3.ZERO
		b.angular_velocity = Vector3.ZERO
	var tree := b.get_tree()
	var beams := tree.get_nodes_in_group(GripBeam.GROUP) if tree != null else []
	if not beams.is_empty():
		GripBeam.set_frozen(tree, b, on)
	elif on:
		PhysicsServer3D.body_set_mode(b.get_rid(), PhysicsServer3D.BODY_MODE_KINEMATIC)
		b.set_meta("gripbeam_frozen", true)
	else:
		PhysicsServer3D.body_set_mode(b.get_rid(), PhysicsServer3D.BODY_MODE_RIGID)
		b.set_meta("gripbeam_frozen", false)
	if not on:
		PhysicsServer3D.body_set_state(b.get_rid(),
				PhysicsServer3D.BODY_STATE_SLEEPING, false)


## Every limb at once. Used to hold a pose for a photograph and by the C menu's
## "freeze" on a ragdoll, where freezing one limb of eleven is not what anybody
## pointing at a ragdoll means.
func freeze_all(on: bool = true) -> void:
	for b in limbs():
		set_limb_frozen(b, on)


func frozen_limbs() -> PackedStringArray:
	var out := PackedStringArray()
	for n in _order:
		var b: PhysicalBone3D = _bones[n]
		if b.has_meta("gripbeam_frozen") and bool(b.get_meta("gripbeam_frozen")):
			out.append(n)
	return out


## Wake the whole rig — a frozen limb thaws, everything gets a nudge out of
## sleep. Used by the abuse paths and by the context menu.
func wake() -> void:
	for b in limbs():
		PhysicsServer3D.body_set_state(b.get_rid(),
				PhysicsServer3D.BODY_STATE_SLEEPING, false)


## SPIN THE WHOLE RIG, as one rigid body, about its own centre.
##
## THIS IS WHAT MAKES A FALL LOOK LIKE A FALL. In free fall every limb takes the
## same gravitational acceleration, so a ragdoll pushed with a pure translation
## keeps whatever pose it started in the whole way down — physically correct and
## visually dead: it arrives at the ground still standing to attention. Real
## falls start with a topple, i.e. angular momentum, and once the rig is turning
## its own limbs swing out against their stops on the way. So `spin()` adds a
## rigid-body rotation (the angular part to every limb, the matching v = w x r to
## every limb's velocity) rather than a torque on the torso, which would only
## twist the spine joint and leave the legs behind.
func spin(omega: Vector3) -> void:
	wake()
	var c := centre()
	for b in limbs():
		b.angular_velocity += omega
		b.linear_velocity += omega.cross(b.global_position - c)


## An impulse on the whole body, distributed by mass, so a fling looks like one
## push rather than one limb being torn off.
func shove(impulse: Vector3, at: Vector3 = Vector3.INF) -> void:
	wake()
	var total := 0.0
	for b in limbs():
		total += b.mass
	if total <= 0.0:
		return
	for b in limbs():
		var share := impulse * (b.mass / total)
		if at == Vector3.INF:
			b.apply_central_impulse(share)
		else:
			b.apply_impulse(share, at - b.global_position)


## THE ONLY HONEST "IS THE RIG STILL IN ONE PIECE" TEST: how far apart the two
## ENDS OF A JOINT have drifted, in metres. Every joint locks all three
## translation axes, so a healthy elbow keeps the forearm's socket and the upper
## arm's socket in exactly the same place however far the elbow is bent.
##
## The tempting measurement — the distance between the two bodies' CENTRES —
## is not a test of anything: bend the elbow to 145 degrees and those centres
## legitimately close from 0.27 m to 0.09 m. Measuring that reports a "stretch"
## of 18 cm on a joint that is behaving perfectly, which is exactly what the
## first version of this file did.
func joint_gap(bone_name: String) -> float:
	var b := limb(bone_name)
	var p := limb(_parent_of(bone_name))
	if b == null or p == null or not _anchor_parent.has(bone_name):
		return 0.0
	var here := b.global_transform * b.joint_offset.origin
	var there: Vector3 = p.global_transform * (_anchor_parent[bone_name] as Vector3)
	return here.distance_to(there)


## The worst of the ten, with its name, so a failure says which joint let go.
func worst_joint_gap() -> Dictionary:
	var worst := {"bone": "", "gap": 0.0}
	for n in _order:
		var g := joint_gap(n)
		if g > float(worst["gap"]):
			worst = {"bone": n, "gap": g}
	return worst


# =====================================================================
#  helpers
# =====================================================================
static func of_limb(node: Node) -> Ragdoll:
	var n := node
	while n != null:
		if n is Ragdoll:
			return n as Ragdoll
		n = n.get_parent()
	return null


func _parent_of(bone_name: String) -> String:
	for entry in (meta().get("bodies", []) as Array):
		var d: Dictionary = entry
		if String(d["bone"]) == bone_name:
			return String(d.get("parent", ""))
	return ""


## A limb's own long axis in world space. `_basis_from_y` built every body's
## frame with +Y along the limb (and, for the two boxes, up the spine), so the
## body's own +Y column IS the segment direction, whatever it has rotated to.
func _limb_dir(b: PhysicalBone3D) -> Vector3:
	return b.global_basis.y.normalized()


func _shape(d: Dictionary) -> Shape3D:
	if String(d["shape"]) == "box":
		var s: Array = d["size"]
		var box := BoxShape3D.new()
		box.size = Vector3(s[0], s[1], s[2])
		return box
	var cap := CapsuleShape3D.new()
	cap.radius = float(d["radius"])
	cap.height = maxf(float(d["height"]), cap.radius * 2.0 + 0.001)
	return cap


func _shell_mesh(d: Dictionary) -> Mesh:
	if String(d["shape"]) == "box":
		var s: Array = d["size"]
		var box := BoxMesh.new()
		box.size = Vector3(s[0], s[1], s[2]) + Vector3.ONE * (SHELL_MARGIN * 2.0)
		return box
	var cap := CapsuleMesh.new()
	cap.radius = float(d["radius"]) + SHELL_MARGIN
	cap.height = maxf(float(d["height"]) + SHELL_MARGIN * 2.0, cap.radius * 2.0 + 0.001)
	cap.radial_segments = 10
	cap.rings = 3
	return cap


static func _v3(a: Variant) -> Vector3:
	var arr: Array = a
	return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))


## An orthonormal basis whose +Y is `y` — the axis a CapsuleShape3D runs along.
static func _basis_from_y(y_axis: Vector3) -> Basis:
	var y := y_axis.normalized()
	var ref := Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.FORWARD
	var x := ref.cross(y).normalized()
	var z := x.cross(y)
	return Basis(x, y, z)


## `child`'s transform expressed in `ancestor`'s space, composed from node
## transforms so it is correct before anything is in the tree.
static func _relative(child: Node3D, ancestor: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node3D = child
	while n != null and n != ancestor:
		t = n.transform * t
		n = n.get_parent() as Node3D
	return t


static func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n as Skeleton3D
	for c in n.get_children():
		var s := _find_skeleton(c)
		if s != null:
			return s
	return null


static func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		return n as MeshInstance3D
	for c in n.get_children():
		var m := _find_mesh(c)
		if m != null:
			return m
	return null
