extends Ragdoll
class_name Civilian

## THE WANDERING CIVILIAN — a ragdoll that is alive until it isn't.
##
## It is the SAME 11-body rig `scripts/ragdoll/ragdoll.gd` builds, the same
## skinned humanoid out of `tools/blender/ragdoll_humanoid.py`, in the same three
## §3 outfits. Nothing about the character is new; what is new is that most of
## the time its eleven bodies are KINEMATIC and driven by a walk cycle, and that
## it can hand them back to the solver mid-stride without a seam.
##
##     Civilian.create(xform, outfit_id)   -> Civilian, walking
##     civ.go_limp("blast")                -> ragdoll, carrying its momentum
##     civ.hurt(35.0, from)                -> knocked down; gets up if it lives
##     civ.state_name()                    -> "walk" / "watch" / "flee" /
##                                            "limp" / "getup" / "dead"
##
## ===================================================================
##  WHY IT IS A SUBCLASS OF Ragdoll AND NOT A THING THAT OWNS ONE
## ===================================================================
## Because everything in this game that knows what a ragdoll is then works on a
## civilian for free and NOTHING had to be special-cased: `Sandbox.cleanup()`
## takes it away, `UndoStack._undo_ragdoll()` takes it back out on Z,
## `SandboxState.capture_ragdolls()` saves all eleven limb poses, the Grip Beam
## grabs it limb by limb and tints the limb it took, `Ragdoll.freeze_limb()`
## pins one, `DynamiteLink._shove_ragdolls()` throws it. A composition design
## would have had to teach each of those about a second wrapper node, and every
## one of them is another wave's file.
##
## ===================================================================
##  THE TRANSITION, WHICH IS THE WHOLE POINT
## ===================================================================
## Godot gives us exactly the seam we need and no more:
## `Skeleton3D.physical_bones_stop_simulation()` puts every `PhysicalBone3D`
## into KINEMATIC mode following its bone, and `..._start_simulation()` hands
## the same bodies back to the solver AT THE POSE THEY ARE ALREADY IN. So
## POSITION continuity is free. What is NOT free, and what makes the difference
## between a body that keeps going and a body that drops on the spot, is
## MOMENTUM: a kinematic body has no velocity to inherit.
##
## So `_track_limbs()` keeps every limb's world transform from the previous
## physics frame while the civilian is animated, and `go_limp()` differentiates
## it — linear from the origin delta, angular from the basis delta as an
## axis-angle — and pushes both through `PhysicsServer3D.body_set_state()`
## on the frame simulation starts. A civilian shot while walking keeps walking
## for a step and then folds. One shot in the air and it tumbles the way it was
## already turning.
##
## GETTING UP IS THE SAME PROBLEM BACKWARDS, and it is where this kind of NPC
## usually teleports. `physical_bones_stop_simulation()` on its own snaps the
## skeleton back to whatever the animation pose happens to be — a body lying
## face down stands to attention in one frame. So:
##
##   1. the CURRENT pose is read back out of the physics bodies, not out of the
##      skeleton (`bone_global = skel_global^-1 * pb_global * body_offset^-1`,
##      which is the exact inverse of what PhysicalBone3D writes, so it does not
##      matter which API the simulator uses internally);
##   2. simulation stops and the ROOT is moved to stand under the pelvis — and
##      the captured pelvis pose is pre-multiplied by `new_skel^-1 * old_skel`
##      so moving the root changes NOTHING in world space. That one line is the
##      difference between a get-up and a teleport;
##   3. the eleven local poses are then SLERPED to the standing rest pose over
##      GETUP_TIME with an ease, and the kinematic bodies follow them frame by
##      frame. There is no instant anywhere in it: the largest single-frame limb
##      displacement across the whole transition is what `npc_civilian.gd`
##      measures.
##
## ===================================================================
##  WHY THERE IS A CharacterBody3D IN HERE
## ===================================================================
## An animated ragdoll's limbs are kinematic, i.e. infinite mass: walk one into
## a dev wall and it goes THROUGH, because nothing stops a kinematic body. The
## brief's "does not walk through walls" therefore cannot be an AI promise, it
## has to be a physics one — so the civilian is MOVED by a 0.34 m
## `CharacterBody3D` capsule with `move_and_slide()` and the same step-up pass
## `player.gd` uses for curbs, and the rig is hung on wherever that capsule
## ended up. The AI steers; the engine decides what is passable.
##
## ===================================================================
##  §9: WHAT THIS COSTS PER FRAME
## ===================================================================
## One `move_and_slide`, eleven `set_bone_pose_rotation` calls, and a state
## machine. The obstacle rays are cast every AVOID_EVERY physics frames, not
## every frame, and only while actually walking. A limp civilian runs no AI at
## all — it is eleven ordinary bodies and `Ragdoll`'s own parking watchdog puts
## them to sleep. `Npcs.MAX_CIVILIANS` caps the count.

# ---------------------------------------------------------------- the mover --
const CAPSULE_RADIUS := 0.34
const CAPSULE_HEIGHT := 1.68          ## the humanoid is 1.78 m; leave the head clear
## Earth. Read through `WorldGravity.player_g()` so a civilian falls at the
## same rate the player does whatever the settings panel is set to.
const GRAVITY := 18.0                 ## player.gd's figure, so a civilian and a
                                      ## player fall off the same ledge together
const MAX_FALL := 60.0
const STEP_HEIGHT := 0.45             ## the plaza lip is 0.20 m; the ramps' are less
const STEP_MIN_PROGRESS := 0.5

# ------------------------------------------------------------------- speeds --
const WALK_SPEED := 1.35              ## a stroll. §1's deadpan, not a jog
const FLEE_SPEED := 3.6
const TURN_RATE := 4.5                ## rad/s the body yaws toward its heading
const ACCEL := 8.0

# ------------------------------------------------------------------ wander --
const HOME_RADIUS := 22.0             ## how far it strays from where it spawned
## ...and the longest SINGLE leg of the wander. HOME_RADIUS on its own let a
## civilian pick one destination twenty-two metres away and march to it in a
## dead straight line for sixteen seconds, which is containment without any
## wandering in it (measured: 17.8 m of path and 0 degrees of turning). Nine
## metres is about seven seconds of walking, so a minute of watching is half a
## dozen decisions rather than one.
const LEG_MAX := 9.0
const ARRIVE_DIST := 1.1
const PAUSE_MIN := 0.6
const PAUSE_MAX := 2.4
const TARGET_TRIES := 8

## Obstacle probes. Three rays, chest height, cast every N physics frames while
## walking — 10 Hz is plenty for a body doing 1.35 m/s and it is a fifth of the
## cost of doing it every frame (§9).
const AVOID_EVERY := 6
const AVOID_LEN := 2.4
const AVOID_SPREAD_DEG := 34.0
const AVOID_HEIGHT := 1.0

## NOBODY IN THIS GAME SWIMS. The Yard's pond surface is at y = -0.35 and its bed
## at -1.55, and it is the only hole a wandering body could walk into; the grass
## is 0.00 and the plaza 0.20, so "ground below this line is water" is a true
## statement about this map and a cheap one to test. It is enforced twice — once
## when a destination is CHOSEN and once by a probe ahead of the feet, because a
## civilian shoved toward the shore by a blast never chose anything.
const WATER_Y := -0.10
## ...and the same probe refuses a step into a hole or off the edge of the world:
## ground that is missing, or this far below the feet, is not walked into.
const DROP_LIMIT := 0.9
const EDGE_LOOK := 1.3

## Stuck watchdog: a civilian that wants to walk and has not moved is a
## civilian wedged in a corner, and it should choose somewhere else rather than
## push at the wall for the rest of the session.
const STUCK_WINDOW := 1.6
const STUCK_TRAVEL := 0.25

# ---------------------------------------------------------------- factions --
## WHO THIS PERSON IS ON THE SIDE OF, and what it can see of the other side.
## The model itself is `scripts/npc/faction.gd`; what lives here is the two
## cheap questions an NPC asks about it every few frames.
##
## §9: THE PERCEPTION IS RATE-LIMITED EXACTLY LIKE THE OBSTACLE PROBE, and for
## the same reason that file gives — 6-7 Hz is plenty for a body doing 1.35 m/s
## and it is a ninth of the cost of asking every frame. The candidate list is
## then SORTED BY DISTANCE and only the nearest `SEE_MAX_RAYS` are actually
## ray-cast, so a yard full of enemies costs a BOUNDED number of rays per look
## rather than one per enemy.
const SEE_EVERY := 9
const SEE_MAX_RAYS := 4
const EYE_HEIGHT := 1.55              ## the rig is 1.78 m; this is eye level

## How far a plain civilian looks for something that frightens it. Shorter than
## a fighter's, because a civilian is not scanning for a fight, it is noticing
## one — and a yard where every bystander bolts the moment a drone lifts off at
## the far fence reads as a panic rather than as a place people work in.
const THREAT_SIGHT := 15.0

## A grudge: somebody who is NOT on a hostile side hit us anyway. It expires,
## because a sandbox where one stray crate makes a man follow you for the rest
## of the session is a sandbox nobody can put a crate down in.
const GRUDGE_TIME := 12.0

# ------------------------------------------------------------ the player ----
const NOTICE_DIST := 5.0              ## stops and looks at you
const PERSONAL_DIST := 1.7            ## ...and backs off inside this
const WATCH_TIME := 1.8

# ------------------------------------------------------------------ alarm ----
const FLEE_TIME := 4.5

# ------------------------------------------------------------------ damage --
const MAX_HEALTH := 100.0
## Damage at or above this knocks the civilian off its feet even if it survives.
const KNOCK_DAMAGE := 12.0
## An impact is read the way `explosive_barrel.gd` reads one: momentum, not
## speed. 60 kg·m/s is a 15 kg barrel at 4 m/s, or the game's 75 kg crate at
## 0.8 — i.e. thrown, not nudged.
const IMPACT_MOMENTUM := 55.0
const IMPACT_TO_DAMAGE := 0.32        ## damage per (kg·m/s) over the threshold

## VIOLENCE HURTS, WHATEVER ITS SOURCE. A limp civilian watches its own pelvis
## for a sudden change in velocity, exactly the way `explosive_barrel.gd` and
## `drone.gd` read an impact — over four frames, with free fall subtracted, so a
## body falling has not been hit and a body that went 10 -> 1 in three frames
## has. That one reading is a blast, a hard landing, a crate, a girder dropped
## on it and a drone's shot, without a hook for any of them: before it existed a
## point-blank dynamite charge knocked a civilian flat and left it on FULL
## HEALTH, so it stood straight back up (photographed - the "blast settled"
## frame was a man standing on the plaza).
##
## `LIMP_DAMAGE_PER_MS` is set by what a bomb has to do, the same way the
## drone's is — and the figure is the PELVIS's, not the rig's.
## `DynamiteLink.RAGDOLL_DELTA_V` caps a blast at 16 m/s across a whole ragdoll,
## but the impulse is distributed by each limb's own distance and the pelvis is
## the heaviest body in the rig, so the most a charge at a civilian's FEET was
## ever measured putting through it is 11.8-12.7 m/s over four runs. At 10 per
## m/s that is 68-77 damage and the civilian stood back up out of the crater; at
## 14 it was 95-108, i.e. lethal on some runs and not others, which is worse.
## The floor is therefore `100 / (11.8 - 5)` = 14.7, and 16 clears it on the
## worst measurement with margin. The fall curve that falls out of the same
## number is reasonable on its own terms and was not tuned separately: a
## three-metre fall arrives at 7.7 m/s and costs 43, five metres costs 78, and
## anything past about six and a half metres is fatal.
const LIMP_HIT_WINDOW := 4
const LIMP_HIT_DELTA_V := 5.0
const LIMP_DAMAGE_PER_MS := 16.0
const LIMP_BEAM_GRACE := 0.4

## How long it lies there before it tries to stand, and how still it has to be.
const DOWN_MIN_TIME := 2.6
const CALM_SPEED := 0.45
const CALM_FRAMES := 24
const GETUP_TIME := 1.15

# ------------------------------------------------------------------- gait ----
## Stride geometry. The cycle is driven by DISTANCE TRAVELLED, not by time, so
## the feet never skate: one full cycle is STRIDE metres whatever the speed.
const STRIDE := 1.45
const HIP_SWING := 26.0               ## degrees, peak, forward/back
const KNEE_BEND := 46.0               ## degrees of flexion at the top of the swing
const KNEE_STANCE := 7.0              ## a walking leg is never quite straight
const ARM_SWING := 17.0
const ELBOW_BEND := 18.0
const TORSO_LEAN := 5.0
const TORSO_TWIST := 6.0
const BOB := 0.028                    ## metres, twice per stride
const SWAY_DEG := 3.0

const IDLE_BREATH := 2.2              ## seconds per breath
const IDLE_SWAY := 1.4                ## degrees

enum { WALK, WATCH, FLEE, LIMP, GETUP, DEAD }

const STATE_NAMES := ["walk", "watch", "flee", "limp", "getup", "dead"]

const NPC_GROUP := "npc"
const CIVILIAN_GROUP := "npc_civilian"

static var _civ_serial := 0

# ----------------------------------------------------------------- runtime ---
var mover: CharacterBody3D
var health := MAX_HEALTH
var home := Vector3.ZERO

## The side this person is on. Written through `set_faction()` so the meta the
## rest of the game reads (`Faction.of()`) and the clothes it wears can never
## disagree with the field.
var faction := Faction.NEUTRAL

## The nearest hostile this NPC can SEE right now, or null. Refreshed every
## `SEE_EVERY` physics frames while it is on its feet; never while it is limp,
## because a body on the floor is not looking at anything.
var _threat: Node = null
var _see_n := 0
## Somebody with no quarrel with us who hit us anyway. See `GRUDGE_TIME`.
var _grudge: Node = null
var _grudge_t := 0.0
var _last_attacker: Node = null

var _state: int = WALK
var _heading := Vector3.FORWARD       ## unit, horizontal, where it wants to go
var _facing := 0.0                    ## yaw, radians, what the body is turned to
var _target := Vector3.ZERO
var _pause_t := 0.0
var _watch_t := 0.0
var _flee_t := 0.0
var _limp_t := 0.0
var _calm := 0
var _getup_t := 0.0
var _avoid_n := 0
var _avoid_turn := 0.0
var _stuck_t := 0.0
var _stuck_at := Vector3.ZERO
var _cycle := 0.0                     ## gait phase, 0..1
var _speed := 0.0
var _breath := 0.0
var _last_limp_reason := ""
var _downs := 0                       ## how many times it has been knocked down

## The pose blend the get-up runs, bone name -> [from_basis, from_origin].
var _from_pose: Dictionary = {}

## Previous frame's limb world transforms — the ONLY source of the momentum the
## transition hands to the solver. See the header.
var _prev_xf: Dictionary = {}
var _prev_dt := 1.0 / 60.0
## The velocity the pelvis was actually HANDED at the transition. Kept so the
## momentum handover can be measured from outside rather than inferred — a limp
## body that drops straight down instead of carrying its walk is the single
## most common way this feature is faked.
var _limp_v0 := Vector3.ZERO
## Each limb's velocity, differentiated ON THE FRAME IT HAPPENS.
##
## THE FIRST VERSION DIFFERENCED THE TRANSFORMS AT `go_limp()` TIME AND HANDED
## THE SOLVER ZERO. `_prev_xf` is written at the END of `_run_alive`, i.e. after
## this frame's motion, and `go_limp()` is reached from a `physics_frame`
## listener or a deferred blast callback — both of which run BEFORE the next
## `_physics_process`. So "now" and "last frame" were the same transform and the
## measured handover was 0.02 m/s on a body walking at 1.34. Differentiating as
## the motion happens is correct whenever `go_limp()` is called from.
var _lv: Dictionary = {}
var _av: Dictionary = {}

## Bone bookkeeping, resolved once at spawn.
var _bidx: Dictionary = {}            ## bone name -> index
var _rest_q: Dictionary = {}          ## bone name -> rest LOCAL rotation
var _rest_g: Dictionary = {}          ## bone name -> rest GLOBAL basis (skeleton space)
var _sk_right := Vector3.RIGHT
var _sk_up := Vector3.UP
var _sk_fwd := Vector3.FORWARD

var _player: CharacterBody3D
var _step_t := 0.0                    ## footstep gate
var _thud_armed := false
var _dv_ring: Array[Vector3] = []
var _beam_grace := 0.0


# =====================================================================
#  the per-frame cost, MEASURED
# =====================================================================
## §9 budgets a weak laptop and says the AI runs every frame, so "is it fast
## enough" has to be a number rather than an opinion — and when it is not fast
## enough, the answer has to name the line rather than the feature. `profile`
## is off in play and costs one bool test per call; `npc_civilian.gd` turns it
## on for a crowd and prints microseconds per frame per civilian, per stage.
## Same argument `grip_tune.gd` makes for making its spring constants static:
## a measurement that lives in a scenario cannot rot.
static var profile := false
static var prof: Dictionary = {}


static func prof_reset() -> void:
	prof = {"think": 0.0, "drive": 0.0, "pose": 0.0, "flush": 0.0,
			"track": 0.0, "frames": 0.0}


static func _prof(key: String, t0: int) -> void:
	prof[key] = float(prof.get(key, 0.0)) + float(Time.get_ticks_usec() - t0)


## "think 120 us | drive 3400 us | ..." — totals divided by the frames counted.
static func prof_text() -> String:
	var n := maxf(float(prof.get("frames", 0.0)), 1.0)
	var out := PackedStringArray()
	for k in ["think", "drive", "pose", "flush", "track"]:
		out.append("%s %.0f us" % [k, float(prof.get(k, 0.0)) / n])
	return " | ".join(out)


# =====================================================================
#  the autoload, reached BY PATH
# =====================================================================
## `Npcs` calls `Civilian.register()` and names `Civilian.CIVILIAN_GROUP`, so a
## `Npcs.` in this file closes a compile-time reference cycle between the two
## scripts — the trap `NOTES.md` records the Multi-Tool wave paying for once
## ("keep the arrows pointing one way"). The autoload is a node in the tree and
## can be reached like one; `ragdoll.gd` already talks to `Sandbox` this way for
## exactly this reason.
static func npcs() -> Node:
	var loop := Engine.get_main_loop() as SceneTree
	return loop.root.get_node_or_null("Npcs") if loop != null else null


static func npcs_allow(group: String) -> bool:
	var h := npcs()
	return true if h == null else bool(h.call("room_for", group))


static func npcs_player(tree: SceneTree) -> CharacterBody3D:
	var h := npcs()
	return null if h == null else h.call("player", tree) as CharacterBody3D


# =====================================================================
#  spawn
# =====================================================================
## Places the civilian's FEET, exactly like `Ragdoll.spawn()`.
static func create(xform: Transform3D = Transform3D.IDENTITY, outfit_id: String = "",
		parent: Node = null, force: bool = false,
		faction_id: String = Faction.NEUTRAL) -> Civilian:
	# The cap is a §9 budget on what a PLAYER can pile up, not a censor on the
	# world coming back: a save slot or an undo must restore exactly what was
	# in it, so those paths pass `force`.
	if not force and not npcs_allow(CIVILIAN_GROUP):
		return null
	_civ_serial += 1
	var id := outfit_id
	if id == "":
		# One per §3 tone in turn, so a crowd is not three of the same person.
		var outs := outfits()
		if outs.size() > 0:
			id = String(outs[(_civ_serial - 1) % outs.size()])
	var c := Ragdoll.place(Civilian.new(), xform, id, parent, "npc_civilian") as Civilian
	if c != null:
		c.set_faction(faction_id)
	return c


# =====================================================================
#  WHAT KIND OF PERSON THIS IS — the seam a subclass extends
# =====================================================================
## `Fighter` (scripts/npc/fighter.gd) is a `Civilian` that also fights, in
## exactly the way a `Civilian` is a `Ragdoll` that also walks: everything in
## this file — the eleven bodies, the walk cycle, the limp/get-up transition,
## the momentum damage model, undo, cleanup, save/load, the Grip Beam — has to
## be identical or a fighter would be a second kind of person with its own bugs.
## The methods below are every place this file needed to stop hard-coding
## "civilian", and they are the whole of the extension surface.
func _kind_group() -> String:
	return CIVILIAN_GROUP


func _kind_name() -> String:
	return "civilian"


## The state ids this NPC can be in, as words. A subclass with extra states
## appends to it; `state_name()` reads this rather than `STATE_NAMES` directly.
func _all_state_names() -> Array:
	return STATE_NAMES


## THE SIDE AND THE CLOTHES, WRITTEN TOGETHER SO THEY CANNOT DISAGREE (§2.6).
## The colours are an instance material override on the SAME skinned humanoid —
## the mechanism `Ragdoll._apply_outfit()` already uses for §3's three workwear
## tones, and the one §3 names for a recolour. A faction with no outfit in the
## table (the neutral staff, the machines) keeps whatever it was spawned in,
## which is what leaves the wandering civilian byte for byte as it was.
func set_faction(id: String) -> void:
	faction = id if Faction.is_faction(id) else Faction.NEUTRAL
	Faction.set_on(self, faction)
	_wear_faction()


func _wear_faction() -> void:
	if mesh_instance == null or not is_instance_valid(mesh_instance):
		return
	var d := Faction.def(faction)
	if not d.has("shirt"):
		return
	var mesh := mesh_instance.mesh
	if mesh == null:
		return
	for i in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i)
		var mat_name := "" if mat == null else String(mat.resource_name)
		for slot in ["shirt", "pants", "boots"]:
			var key := String(slot)
			if mat_name.contains(key) and d.has(key):
				mesh_instance.set_surface_override_material(i,
						Ragdoll._outfit_material(mat, String(d[key])))


# =====================================================================
#  coming back out of a save slot as the RIGHT kind of person
# =====================================================================
## `SandboxState.spawn_ragdoll()` has one line that says "this record is an NPC,
## make one". Before this wave there was exactly one kind of NPC ragdoll and
## that line named it; there are three now and there will be more.
##
## A REGISTRY RATHER THAN A `match` ON A KIND NAME, because `Fighter extends
## Civilian`: a `Fighter.` in this file would be a base class naming its own
## subclass, which is a cyclic dependency GDScript cannot resolve. `Npcs._ready()`
## registers the makers — it already references both files, which is why it
## exists (see its header).
static var _restorers: Dictionary = {}


static func register_kind(kind: String, maker: Callable) -> void:
	if maker.is_valid():
		_restorers[kind] = maker


## `npc` is the blob `npc_capture()` wrote. `force` is implied: a slot must come
## back whole, and the population cap is a budget on what a player can pile up
## rather than a reason to lose somebody who was already in the yard.
static func restore(npc: Dictionary, xform: Transform3D, outfit_id: String,
		parent: Node = null) -> Civilian:
	var kind := String(npc.get("kind", "civilian"))
	if _restorers.has(kind):
		return (_restorers[kind] as Callable).call(npc, xform, outfit_id, parent) as Civilian
	return create(xform, outfit_id, parent, true,
			String(npc.get("faction", Faction.NEUTRAL)))


## The Q menu's NPCs tab. One tile: three outfits would be three tiles of the
## same behaviour, and unlike the RAGDOLLS tab (where the outfit IS the choice)
## what a player is picking here is a person, not a shirt — so the outfit
## rotates and the tile says "Civilian".
static func register() -> void:
	if meta().is_empty():
		return
	SpawnCatalog.add("npcs", "npc_civilian", "Wandering Civilian",
			func(xform: Transform3D) -> Node3D:
				# The menu's ghost sits where a PROP's centre would go and a
				# civilian's origin is at its feet, so it is dropped in from the
				# ghost's height, exactly as `Ragdoll.register()` does.
				var at := xform
				at.origin.y += 0.9
				return create(at),
			preview_mesh(String(outfits()[0]) if outfits().size() > 0 else ""),
			"People")


func _build(m: Dictionary) -> void:
	super._build(m)
	if skeleton == null:
		return
	add_to_group(NPC_GROUP)
	add_to_group(_kind_group())
	set_meta("npc_kind", _kind_name())
	set_faction(faction)

	_resolve_bones()
	_build_mover()

	home = global_position
	_facing = global_basis.get_euler().y
	_heading = -global_basis.z
	_heading.y = 0.0
	_heading = _heading.normalized() if _heading.length() > 0.01 else Vector3.FORWARD
	_target = home
	_pick_target()

	# ALIVE MEANS ANIMATED. `Ragdoll._build()` has just STARTED simulation, and
	# it has to: the ten joints are only built when the simulator runs, so a rig
	# that never simulated is eleven loose bodies. Stopping it again immediately
	# leaves the joints made and puts every `PhysicalBone3D` into KINEMATIC mode
	# following its own bone — which is exactly the state a walk cycle needs and
	# is one call away from being a ragdoll again.
	skeleton.physical_bones_stop_simulation()
	_state = WALK
	_animate()
	_track_limbs(1.0 / 60.0)
	_build_hitbox()

	# LOUD EVENTS AND THE BEAM. Both arrive as signals somebody else already
	# emits: a blast calls `npc_knocked()` through `DynamiteLink`, and a Grip
	# Beam latching onto one of our limbs is `GripBeam.grabbed`. Nothing polls.
	for b in get_tree().get_nodes_in_group(GripBeam.GROUP):
		var beam := b as GripBeam
		if beam != null and not beam.grabbed.is_connected(_on_beam_grabbed):
			beam.grabbed.connect(_on_beam_grabbed)


func _resolve_bones() -> void:
	# The sidecar's numbers are in the .glb ROOT's space; the bone poses are in
	# SKELETON space. This is the same conversion `Ragdoll._build()` makes, and
	# it is what turns "the character's right" into an axis the gait can rotate
	# a bone about.
	var to_skel := _relative(skeleton, model).affine_inverse()
	_sk_right = (to_skel.basis * Vector3.RIGHT).normalized()
	_sk_up = (to_skel.basis * Vector3.UP).normalized()
	_sk_fwd = (to_skel.basis * Vector3.FORWARD).normalized()
	for n in limb_names():
		var bone_name := String(n)
		var idx := skeleton.find_bone(bone_name)
		if idx < 0:
			continue
		_bidx[bone_name] = idx
		_rest_q[bone_name] = skeleton.get_bone_rest(idx).basis.get_rotation_quaternion()
		_rest_g[bone_name] = skeleton.get_bone_global_rest(idx).basis.orthonormalized()


func _build_mover() -> void:
	mover = CharacterBody3D.new()
	mover.name = "mover"
	# TOP LEVEL, because the rig hangs off the mover and not the other way
	# round: `_physics_process` reads where `move_and_slide()` ended up and puts
	# the civilian's feet there. A mover that inherited our transform while we
	# were being driven from it would be a loop.
	mover.top_level = true
	mover.motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	mover.floor_max_angle = deg_to_rad(50.0)
	mover.floor_snap_length = 0.35
	mover.slide_on_ceiling = false
	# LAYER 0, MASK 1, AND THAT IS NOT A TYPO. `collision_mask` is what the
	# capsule collides WITH, so mask 1 is what makes a wall a wall; `collision_
	# layer` is what can SEE it, and a capsule that could be seen would be the
	# first thing every ray in the game hit. The Grip Beam, the Multi-Tool and
	# the C menu all aim with one ray at the crosshair and take whatever body it
	# returns — and a 1.68 m capsule wrapped round the whole civilian sits in
	# front of every limb, so with the capsule on a visible layer the beam could
	# never grab an arm: measured, `aim_at_limb()` could not find a single
	# viewpoint from which the crosshair was on a forearm. Invisible to rays,
	# solid against the world.
	mover.collision_layer = 0
	mover.collision_mask = 1
	var col := CollisionShape3D.new()
	col.name = "col"
	var cap := CapsuleShape3D.new()
	cap.radius = CAPSULE_RADIUS
	cap.height = CAPSULE_HEIGHT
	col.shape = cap
	col.position = Vector3(0.0, CAPSULE_HEIGHT * 0.5, 0.0)
	mover.add_child(col)
	add_child(mover)
	mover.global_transform = Transform3D(Basis(), global_position)
	# The eleven kinematic limbs live inside the capsule. Without this they
	# fight it every frame and the civilian shudders on the spot.
	for b in limbs():
		mover.add_collision_exception_with(b)


# =====================================================================
#  the frame
# =====================================================================
func _physics_process(delta: float) -> void:
	if _bones.is_empty() or skeleton == null:
		return
	match _state:
		LIMP, DEAD:
			# Eleven ordinary bodies. `Ragdoll`'s parking watchdog owns them,
			# and this is the ONLY state in which any AI cost is zero.
			super._physics_process(delta)
			_limp_t += delta
			_watch_landing()
			_watch_violence(delta)
			if _state == LIMP:
				_maybe_get_up(delta)
		GETUP:
			_run_getup(delta)
		_:
			_run_alive(delta)


# =====================================================================
#  alive: steer, move, walk
# =====================================================================
func _run_alive(delta: float) -> void:
	if not profile:
		_think(delta)
		_drive(delta)
		_animate()
		_track_limbs(delta)
		return
	var t := Time.get_ticks_usec()
	_think(delta)
	_prof("think", t)
	t = Time.get_ticks_usec()
	_drive(delta)
	_prof("drive", t)
	t = Time.get_ticks_usec()
	_pose()
	_prof("pose", t)
	t = Time.get_ticks_usec()
	_flush_pose()
	_prof("flush", t)
	t = Time.get_ticks_usec()
	_track_limbs(delta)
	_prof("track", t)
	prof["frames"] = float(prof.get("frames", 0.0)) + 1.0


func _think(delta: float) -> void:
	var me := global_position
	_player = npcs_player(get_tree())
	_grudge_t = maxf(_grudge_t - delta, 0.0)
	if _grudge_t <= 0.0:
		_grudge = null

	# 0. THE OTHER SIDE. One look every SEE_EVERY frames, then whatever this
	#    kind of person does about what it saw — a civilian runs, a fighter
	#    goes for it. Both live in `_react_to_threat()`.
	_see_n += 1
	if _see_n >= SEE_EVERY:
		_see_n = 0
		_scan_threat()
	if _react_to_threat(delta):
		return

	# 1. THE PLAYER. Somebody standing in front of you is the loudest thing in
	#    a civilian's world; it stops and looks, and gives ground if you crowd
	#    it. Cheap: one distance test.
	if _state != FLEE and _player != null and is_instance_valid(_player):
		var to_player := _player.global_position - me
		to_player.y = 0.0
		var d := to_player.length()
		if d < NOTICE_DIST:
			_watch_t = WATCH_TIME
			if _state == WALK:
				_state = WATCH
			_heading = to_player.normalized() if d > 0.05 else _heading
			if d < PERSONAL_DIST:
				_heading = -_heading          # back away, still facing you
	if _state == WATCH:
		_watch_t -= delta
		if _watch_t <= 0.0:
			_state = WALK
			_pause_t = 0.0
			_pick_target()

	# 2. THE ALARM. Set by `alarm()` when something loud happens.
	if _state == FLEE:
		_flee_t -= delta
		if _flee_t <= 0.0:
			_state = WALK
			_pick_target()

	if _state != WALK:
		return

	# 3. WANDER.
	if _pause_t > 0.0:
		_pause_t -= delta
		return
	var to_target := _target - me
	to_target.y = 0.0
	if to_target.length() < ARRIVE_DIST:
		_pause_t = randf_range(PAUSE_MIN, PAUSE_MAX)
		_pick_target()
		return
	_heading = to_target.normalized()

	# 4. OBSTACLES. Not every frame — see AVOID_EVERY.
	_avoid_n += 1
	if _avoid_n >= AVOID_EVERY:
		_avoid_n = 0
		_avoid_turn = _probe()
	if absf(_avoid_turn) > 0.001:
		_heading = _heading.rotated(Vector3.UP, _avoid_turn)

	# 5. STUCK.
	_stuck_t += delta
	if _stuck_t >= STUCK_WINDOW:
		if _stuck_at.distance_to(me) < STUCK_TRAVEL:
			_pick_target()
			_avoid_turn = 0.0
		_stuck_at = me
		_stuck_t = 0.0


## Three rays at chest height. Returns the yaw correction, radians, to add to
## the heading: away from whichever side is blocked, hard round if both are.
func _probe() -> float:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP * AVOID_HEIGHT
	var spread := deg_to_rad(AVOID_SPREAD_DEG)
	var excl := _excl()
	var free_left := _ray_free(space, from, _heading.rotated(Vector3.UP, spread), excl)
	var free_mid := _ray_free(space, from, _heading, excl)
	var free_right := _ray_free(space, from, _heading.rotated(Vector3.UP, -spread), excl)
	if free_mid >= 0.999 and free_left >= 0.999 and free_right >= 0.999:
		return 0.0
	if free_left < 0.35 and free_right < 0.35 and free_mid < 0.5:
		# Boxed in. Turn round and choose somewhere else to be.
		_pick_target()
		return PI
	# Steer toward the roomier side, in proportion to how blocked we are.
	var bias := free_left - free_right
	var urgency := clampf(1.0 - free_mid, 0.0, 1.0)
	return signf(bias) * spread * (0.7 + urgency)


static func _ray_free(space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3,
		excl: Array[RID]) -> float:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * AVOID_LEN)
	q.exclude = excl
	q.collide_with_areas = false
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return 1.0
	return float(hit.get("position", from).distance_to(from)) / AVOID_LEN


## Public wrapper for `_pick_target()`, so a scenario can sample the wander's
## choices without reaching into a private method.
func pick_target_now() -> void:
	_pick_target()


## Somewhere to walk to, within HOME_RADIUS, on ground that is actually there
## and roughly level with here — which is what keeps a civilian out of the pond
## (1.55 m deep) and off the edge of the world without a navmesh or a hand-drawn
## boundary. It is a ray down; if it finds nothing, that direction is not walked.
func _pick_target() -> void:
	var here := global_position
	var space := get_world_3d().direct_space_state
	for i in TARGET_TRIES:
		var a := randf() * TAU
		var r := randf_range(3.5, LEG_MAX)
		# From HERE, not from home — a walk is a sequence of short legs — but
		# rejected if it would leave the home circle, which is what keeps a
		# civilian in the part of the yard it belongs to.
		var p := global_position + Vector3(cos(a) * r, 0.0, sin(a) * r)
		if home.distance_to(p) > HOME_RADIUS:
			continue
		var y := _ground_y(space, p)
		if is_nan(y):
			continue
		if y < WATER_Y:
			continue                       # the pond
		if absf(y - here.y) > 1.6:
			continue
		_target = Vector3(p.x, y, p.z)
		_stuck_at = here
		_stuck_t = 0.0
		return
	# Nowhere to go: stand still for a moment and ask again.
	_target = here
	_pause_t = PAUSE_MAX


## IS THERE SOMETHING TO STAND ON A STRIDE THAT WAY? One ray. See `_drive`.
func _foot_safe(dir: Vector3) -> bool:
	var ahead := global_position + dir.normalized() * EDGE_LOOK
	var gy := _ground_y(get_world_3d().direct_space_state, ahead)
	if is_nan(gy):
		return false
	return gy >= WATER_Y and gy >= global_position.y - DROP_LIMIT


## Every RID belonging to this civilian — the capsule and the eleven limbs. A
## probe that can see its own body reports a wall everywhere.
func _excl() -> Array[RID]:
	var out: Array[RID] = []
	if mover != null and is_instance_valid(mover):
		out.append(mover.get_rid())
	for b in limbs():
		if is_instance_valid(b):
			out.append(b.get_rid())
	return out


func _ground_y(space: PhysicsDirectSpaceState3D, at: Vector3) -> float:
	var from := Vector3(at.x, maxf(global_position.y, at.y) + 3.0, at.z)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 14.0)
	q.exclude = _excl()
	q.collide_with_areas = false
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return NAN
	return float((hit["position"] as Vector3).y)


## HOW FAST THIS NPC WANTS TO GO, THIS FRAME. Split out of `_drive()` so that a
## subclass with states of its own (`Fighter`'s HUNT and STRIKE) can answer for
## them without owning a copy of the capsule, the step-up, the pond veto or the
## gait.
func _desired_speed() -> float:
	match _state:
		WALK:
			return 0.0 if _pause_t > 0.0 else WALK_SPEED
		FLEE:
			return FLEE_SPEED
		WATCH:
			# Standing your ground, unless the player is inside PERSONAL_DIST,
			# in which case `_think` has already flipped the heading.
			var close := false
			if _player != null and is_instance_valid(_player):
				var d := _player.global_position - global_position
				d.y = 0.0
				close = d.length() < PERSONAL_DIST
			return WALK_SPEED * 0.8 if close else 0.0
	return 0.0


## Turn the heading into motion, through the capsule, so a wall is a wall.
func _drive(delta: float) -> void:
	var want := _desired_speed()

	var flat := Vector2(_heading.x, _heading.z)
	if flat.length() > 0.01:
		var target_yaw := atan2(-_heading.x, -_heading.z)
		_facing = _turn_toward(_facing, target_yaw, TURN_RATE * delta)

	_speed = move_toward(_speed, want, ACCEL * delta)
	# THE GROUND AHEAD IS A VETO, NOT A HINT, and the difference is the whole
	# check. Steering away from the pond every sixth frame while the heading is
	# re-derived from the destination every frame is an oscillation, and a
	# civilian driven at the water oscillated its way 8 m in and got its feet to
	# y = -0.65 (measured). One ray a stride in front of the feet, every frame:
	# missing ground is the edge of the world, ground under WATER_Y is the pond,
	# and either one means this civilian does not move forward this frame. It
	# still TURNS, so it walks out of the situation rather than standing in it.
	var v := mover.velocity
	if _speed > 0.05 and not _foot_safe(_heading):
		_speed = 0.0
		_avoid_turn = PI
		_pick_target()
	var go := _heading.normalized() * _speed
	v.x = go.x
	v.z = go.z
	if mover.is_on_floor():
		v.y = -1.0
	else:
		v.y = maxf(v.y - WorldGravity.player_g() * delta, -MAX_FALL)
	mover.velocity = v
	var before := mover.global_position
	var intended := Vector3(v.x, 0.0, v.z) * delta
	mover.move_and_slide()
	_step_up(before, intended)

	# THE RIG HANGS OFF WHEREVER THE CAPSULE ENDED UP. A small vertical bob is
	# added here rather than to the pelvis bone: it moves the whole body, which
	# is what a walk actually does, and it costs nothing.
	var bob := 0.0
	if _speed > 0.15:
		bob = sin(_cycle * TAU * 2.0) * BOB
	global_transform = Transform3D(Basis(Vector3.UP, _facing),
			mover.global_position + Vector3.UP * bob)

	# The gait is driven by DISTANCE, so the feet never skate.
	var travelled := Vector2(mover.global_position.x - before.x,
			mover.global_position.z - before.z).length()
	if _speed > 0.05:
		_cycle = fposmod(_cycle + travelled / STRIDE, 1.0)
	_footstep(travelled)


## player.gd's step-up, minus the view code: replay a blocked move lifted, then
## drop back on. Without it the 0.20 m plaza lip is a wall to a 1.35 m/s walk.
func _step_up(before: Vector3, intended: Vector3) -> void:
	var moved := mover.global_position - before
	moved.y = 0.0
	if intended.length() < 0.0005 or moved.length() >= intended.length() * STEP_MIN_PROGRESS:
		return
	var after_plain := mover.global_position
	mover.global_position = before
	var up_hit := mover.move_and_collide(Vector3.UP * STEP_HEIGHT)
	var lifted: float = STEP_HEIGHT if up_hit == null else up_hit.get_travel().y
	if lifted < 0.02:
		mover.global_position = after_plain
		return
	mover.move_and_collide(intended)
	var stepped := mover.global_position - before
	stepped.y = 0.0
	if stepped.length() <= moved.length() + 0.001:
		mover.global_position = after_plain
		return
	mover.move_and_collide(Vector3.DOWN * (lifted + 0.02))


static func _turn_toward(from: float, to: float, max_step: float) -> float:
	var d := wrapf(to - from, -PI, PI)
	return from + clampf(d, -max_step, max_step)


# =====================================================================
#  the walk cycle
# =====================================================================
## Every bone's pose is a rotation about an axis stated in SKELETON space and
## re-expressed in the bone's own rest frame — so nothing here depends on which
## way Blender happened to roll a bone, and the same three axes drive all
## eleven. `flex` is about the character's RIGHT: positive swings a limb
## forward, which is why a knee's is negative and an elbow's positive, exactly
## as the rig sidecar's `z` limits are written.
func _animate() -> void:
	_pose()
	_flush_pose()


func _pose() -> void:
	if _speed > 0.15:
		_walk_pose()
	else:
		_idle_pose()


## PUSH THE POSE DOWN THE SKELETON NOW, not whenever Godot next feels like it.
## The eleven `PhysicalBone3D`s read their bone's global pose in their own
## internal physics notification, which runs AFTER this node's — so without the
## flush the bodies are always one frame behind the pose, and the momentum
## `go_limp()` differentiates out of them is one frame stale as well.
func _flush_pose() -> void:
	skeleton.force_update_bone_child_transform(0)


func _walk_pose() -> void:
	var p := _cycle * TAU
	var swing_r := sin(p)
	var swing_l := sin(p + PI)
	var gain := clampf(_speed / WALK_SPEED, 0.35, 2.0)

	# Hips: the classic counter-swing. Knee flexes on the way THROUGH (the leg
	# has to shorten to clear the ground), which is the half of a walk that a
	# pure sine on the hip alone always misses.
	_bone("upper_leg_r", HIP_SWING * swing_r * gain)
	_bone("upper_leg_l", HIP_SWING * swing_l * gain)
	_bone("lower_leg_r", -(KNEE_STANCE + KNEE_BEND * maxf(0.0, sin(p + PI * 0.75))) * gain)
	_bone("lower_leg_l", -(KNEE_STANCE + KNEE_BEND * maxf(0.0, sin(p + PI * 1.75))) * gain)

	# Arms counter the legs — right arm forward with the LEFT leg.
	_bone("upper_arm_r", ARM_SWING * swing_l * gain, 6.0)
	_bone("upper_arm_l", ARM_SWING * swing_r * gain, -6.0)
	_bone("lower_arm_r", ELBOW_BEND)
	_bone("lower_arm_l", ELBOW_BEND)

	# A walking body leans in and rocks about its own spine; the head stays
	# level, which is the cheapest thing that makes a figure look alive.
	_bone("pelvis", 0.0, SWAY_DEG * sin(p), 0.0)
	_bone("torso", TORSO_LEAN, 0.0, TORSO_TWIST * swing_l * gain)
	_bone("head", -TORSO_LEAN * 0.6, 0.0, -TORSO_TWIST * 0.5 * swing_l)


func _idle_pose() -> void:
	_breath = fposmod(_breath + (1.0 / 60.0) / IDLE_BREATH, 1.0)
	var b := sin(_breath * TAU)
	for n in ["upper_leg_r", "upper_leg_l"]:
		_bone(String(n), 0.0)
	_bone("lower_leg_r", -KNEE_STANCE * 0.5)
	_bone("lower_leg_l", -KNEE_STANCE * 0.5)
	_bone("upper_arm_r", IDLE_SWAY * b, 5.0)
	_bone("upper_arm_l", IDLE_SWAY * b, -5.0)
	_bone("lower_arm_r", ELBOW_BEND * 0.5)
	_bone("lower_arm_l", ELBOW_BEND * 0.5)
	_bone("pelvis", 0.0)
	_bone("torso", 1.0 + b * 1.2)
	_bone("head", -b * 1.0)


func _bone(bone_name: String, flex_deg: float, side_deg: float = 0.0,
		twist_deg: float = 0.0) -> void:
	var idx: int = int(_bidx.get(bone_name, -1))
	if idx < 0:
		return
	# ALWAYS WRITTEN, even when every angle is zero: a bone left unset would
	# keep whatever the get-up blend last put in it, and the idle pose would
	# quietly inherit the pose of the heap the civilian stood up out of.
	var inv := (_rest_g[bone_name] as Basis).inverse()
	var q := Quaternion.IDENTITY
	if absf(flex_deg) > 0.0001:
		q *= Quaternion((inv * _sk_right).normalized(), deg_to_rad(flex_deg))
	if absf(side_deg) > 0.0001:
		q *= Quaternion((inv * _sk_fwd).normalized(), deg_to_rad(side_deg))
	if absf(twist_deg) > 0.0001:
		q *= Quaternion((inv * _sk_up).normalized(), deg_to_rad(twist_deg))
	skeleton.set_bone_pose_rotation(idx, (_rest_q[bone_name] as Quaternion) * q)
	skeleton.set_bone_pose_position(idx, skeleton.get_bone_rest(idx).origin)


## A footstep on each plant. Gated on distance, so it cannot machine-gun and it
## slows down when the civilian does.
func _footstep(travelled: float) -> void:
	if _speed < 0.2:
		_step_t = 0.0
		return
	_step_t += travelled
	if _step_t < STRIDE * 0.5:
		return
	_step_t = 0.0
	Sfx.play("npc_step", global_position + Vector3.UP * 0.05,
			{"kind": "npc", "db": -19.0, "unit": 3.0, "max_dist": 26.0,
			"pitch": randf_range(0.92, 1.08)})


# =====================================================================
#  bodies <-> bone poses
# =====================================================================
## WHERE THE ELEVEN BODIES ARE, EXPRESSED AS BONE GLOBAL POSES — the exact
## inverse of what `PhysicalBone3D` writes when it drives a bone
## (`pb.global = skel.global * bone_global_pose * body_offset`). Read off the
## BODIES rather than off the skeleton on purpose: it does not matter which API
## the physical-bone simulator writes its results with, or whether it is running
## at all.
func _bone_poses_from_bodies() -> Dictionary:
	var inv := skeleton.global_transform.affine_inverse()
	var out: Dictionary = {}
	for b in limbs():
		if is_instance_valid(b):
			out[b.name] = inv * b.global_transform * b.body_offset.affine_inverse()
	return out


## ...and back onto the skeleton, as LOCAL poses down the bone hierarchy.
## `delta` is applied to the ROOT bone only, which is how a change of the
## rig's own transform is absorbed without anything moving in world space.
func _apply_bone_poses(pose: Dictionary, delta: Transform3D = Transform3D.IDENTITY) -> void:
	for n in limb_names():
		var bone_name := String(n)
		var idx: int = int(_bidx.get(bone_name, -1))
		if idx < 0 or not pose.has(bone_name):
			continue
		var g: Transform3D = pose[bone_name]
		var parent_name := _parent_of(bone_name)
		var local: Transform3D
		if parent_name == "" or not pose.has(parent_name):
			local = delta * g
		else:
			local = (pose[parent_name] as Transform3D).affine_inverse() * g
		skeleton.set_bone_pose_position(idx, local.origin)
		skeleton.set_bone_pose_rotation(idx,
				local.basis.orthonormalized().get_rotation_quaternion())
	skeleton.force_update_bone_child_transform(0)


# =====================================================================
#  handing the rig back to the solver
# =====================================================================
## HAND THE ELEVEN BODIES TO THE SOLVER WITH ANATOMICALLY CORRECT JOINTS, and
## then put them in `target`. Every path that turns this civilian back into a
## ragdoll goes through here — going limp, and coming back out of a save slot.
##
## **GODOT RE-ZEROES EVERY JOINT LIMIT AT THE POSE SIMULATION STARTS FROM**, and
## this is the single most expensive thing this file knows. `PhysicalBone3D::
## _reload_joint()` builds each 6DOF from the two bodies' CURRENT world
## transforms, so whatever pose the rig is in at that instant becomes the
## joint's zero. Start the simulation on a walking pose and the knee's
## [-150, +6] silently becomes [-130, +26] — a knee that can now hyperextend
## 26 degrees — and start it on the idle stance and then teleport eleven bodies
## into a saved heap and the solver violently rotates every limb back inside the
## re-zeroed range: measured, the worst limb moved **2.17 m** across a save/load
## round trip, and under a dynamite blast the rig pulled its sockets 0.25 m
## apart against a plain ragdoll's 0.14 m on the same charge.
##
## The joint's POSITION constraint does not have this problem: `local_a`'s origin
## is the joint point in the parent's frame, and every pose this rig can reach
## was reached by rotating limbs ABOUT their joints, so the sockets coincide at
## the bind pose and at every other pose alike. That is what makes the fix safe:
## reset the skeleton to the BIND pose, start the simulation there — so all ten
## joints bake the ranges `tools/blender/ragdoll_humanoid.py` authored — and then
## teleport the bodies into the pose they are actually meant to be in. Nothing is
## ever rendered in the bind pose: this runs inside one call, before any frame.
func _begin_simulation(target: Dictionary) -> void:
	for i in skeleton.get_bone_count():
		skeleton.reset_bone_pose(i)
	skeleton.force_update_bone_child_transform(0)
	skeleton.physical_bones_start_simulation()
	for b in limbs():
		if not is_instance_valid(b) or not target.has(b.name):
			continue
		var xf: Transform3D = target[b.name]
		b.global_transform = xf
		PhysicsServer3D.body_set_state(b.get_rid(),
				PhysicsServer3D.BODY_STATE_TRANSFORM, xf)


# =====================================================================
#  the transition — animated -> ragdoll
# =====================================================================
## Every limb's world transform from LAST frame, which is the only place the
## momentum a limp body inherits can come from. Kept for the animated states
## only; once the solver owns the bodies it keeps their velocities itself.
func _track_limbs(delta: float) -> void:
	var dt := maxf(delta, 1.0 / 240.0)
	_prev_dt = dt
	for b in limbs():
		if not is_instance_valid(b):
			continue
		var now := b.global_transform
		if _prev_xf.has(b.name):
			var was: Transform3D = _prev_xf[b.name]
			_lv[b.name] = ((now.origin - was.origin) / dt).limit_length(24.0)
			_av[b.name] = _spin_between(was.basis, now.basis, dt).limit_length(26.0)
		_prev_xf[b.name] = now


## The angular velocity that takes basis `a` to basis `b` in `dt`, as an
## axis-angle vector.
static func _spin_between(a: Basis, b: Basis, dt: float) -> Vector3:
	var dq := (b.orthonormalized() * a.orthonormalized().inverse()).get_rotation_quaternion()
	var w := clampf(absf(dq.w), -1.0, 1.0)
	var ang := 2.0 * acos(w)
	var sn := sqrt(maxf(1.0 - w * w, 0.0))
	if sn <= 1e-5 or ang <= 1e-5:
		return Vector3.ZERO
	var axis := Vector3(dq.x, dq.y, dq.z) / sn
	if dq.w < 0.0:
		axis = -axis
	return axis * (ang / dt)


## GO LIMP. Position continuity is free (the bodies are already where the bones
## put them); momentum is not, and this is where it is handed over.
func go_limp(reason: String = "") -> void:
	if _state == LIMP or _state == DEAD:
		return
	_last_limp_reason = reason
	_state = DEAD if health <= 0.0 else LIMP
	_limp_t = 0.0
	_calm = 0
	_downs += 1
	_thud_armed = true
	_from_pose.clear()
	# SEED THE VIOLENCE WINDOW WITH THE VELOCITY IT HAD A MOMENT AGO. The blast
	# that knocks a civilian down applies its impulses in the SAME deferred pass
	# as `npc_knocked()`, so by the time `_watch_violence()` takes its first
	# sample the body is already doing sixteen metres a second and the window
	# only ever sees the decay. Measured without this: a charge at a civilian's
	# feet threw it TWENTY-ONE METRES and cost it 2 health.
	_dv_ring.clear()
	for _i in LIMP_HIT_WINDOW - 1:
		_dv_ring.append(_limp_v0)

	# The capsule stops existing for as long as the body is on the floor: a
	# 1.68 m collider standing where a folded ragdoll lies would hold the rig
	# off the ground and props out of it.
	_mover_active(false)

	# The pose the walk cycle left the bodies in IS the pose they carry on from —
	# that is what makes the switch invisible — but the joints are baked at the
	# bind pose on the way through. See `_begin_simulation`.
	var target: Dictionary = {}
	for b in limbs():
		if is_instance_valid(b):
			target[b.name] = b.global_transform
	_begin_simulation(target)

	for b in limbs():
		if not is_instance_valid(b):
			continue
		var rid := b.get_rid()
		var lv: Vector3 = _lv.get(b.name, Vector3.ZERO)
		var av: Vector3 = _av.get(b.name, Vector3.ZERO)
		if b.name == StringName("pelvis"):
			_limp_v0 = lv
		PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, lv)
		PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, av)
		PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_SLEEPING, false)
	Sfx.play("npc_gasp", global_position + Vector3.UP * 1.5,
			{"kind": "npc", "db": -13.0, "unit": 5.0, "max_dist": 40.0})


## The blast's hook — `DynamiteLink._shove_ragdolls()` calls this BEFORE it
## applies its impulses, so they land on bodies the solver owns rather than on
## eleven kinematic ones that would ignore them entirely.
func npc_knocked(at: Vector3 = Vector3.INF, damage: float = 0.0) -> void:
	if damage > 0.0:
		hurt(damage, at)
	elif _state != LIMP and _state != DEAD:
		go_limp("blast")


## Damage. Under KNOCK_DAMAGE it only startles; at or over it, the civilian
## goes down and gets up again if it is still alive.
func hurt(amount: float, from: Vector3 = Vector3.INF, by: Node = null) -> void:
	if _state == DEAD:
		return
	_note_attacker(by)
	health = maxf(health - amount, 0.0)
	if health <= 0.0:
		go_limp("killed")
		return
	if amount >= KNOCK_DAMAGE:
		go_limp("hurt")
	elif _state != LIMP and _state != GETUP:
		flee_from(from)


## Something loud happened. Everything within `radius` flinches and runs.
## SWEEPS `npc`, NOT `npc_civilian`. Every PERSON in this game is a `Civilian`
## subclass and every one of them should flinch at a bang; the two crews simply
## answer `flee_from()` differently (a fighter with somebody to fight stands its
## ground — see `Fighter.flee_from`). Drones are in the same group and are
## filtered out by the cast, exactly as they were before.
static func alarm(tree: SceneTree, at: Vector3, radius: float = 26.0) -> int:
	var n := 0
	for c in tree.get_nodes_in_group(NPC_GROUP):
		var civ := c as Civilian
		if civ == null or not is_instance_valid(civ):
			continue
		if civ.global_position.distance_to(at) > radius:
			continue
		if civ.flee_from(at):
			n += 1
	return n


func flee_from(at: Vector3) -> bool:
	if _state == LIMP or _state == DEAD or _state == GETUP:
		return false
	var away := global_position - at
	away.y = 0.0
	if away.length() < 0.05:
		away = -global_basis.z
		away.y = 0.0
	_heading = away.normalized()
	_state = FLEE
	_flee_t = FLEE_TIME
	_pause_t = 0.0
	_target = global_position + _heading * HOME_RADIUS
	return true


# =====================================================================
#  the other side
# =====================================================================
## WHAT THIS NPC CAN SEE OF THE PEOPLE IT IS AGAINST — one look, every
## `SEE_EVERY` physics frames, bounded to `SEE_MAX_RAYS` rays.
##
## THE ORDER MATTERS AND IT IS WHY THIS IS NOT A ONE-LINER. Candidates are
## filtered by DISTANCE first (a float compare), sorted, and only then is a ray
## spent on the nearest few — so the expensive question is asked about the
## enemies that could plausibly be the answer, and never more than four times.
## `Faction.can_see()` is the same ray `drone.gd` has always cast at the player:
## anything that is not the target standing between us is COVER, so a dev wall,
## a building and a wall out of the construction kit all break line of sight
## without one line about walls anywhere.
func _scan_threat() -> void:
	_threat = null
	if _state == LIMP or _state == DEAD or _state == GETUP:
		return
	var here := global_position
	var reach := threat_sight()
	var near: Array = []
	for e in Faction.enemies(get_tree(), faction):
		var n3 := e as Node3D
		if n3 == null:
			continue
		var d := here.distance_to(n3.global_position)
		if d > reach:
			continue
		near.append([d, e])
	# ...AND THE GRUDGE. Somebody on no side of ours who hit us anyway is a
	# target for as long as the grudge lasts, however friendly their faction is.
	# It is added to the SAME list rather than short-circuiting the scan, so a
	# grudge does not make an NPC ignore a genuine enemy standing closer.
	if _grudge != null and is_instance_valid(_grudge) and Faction.is_live(_grudge):
		var g3 := _grudge as Node3D
		if g3 != null and here.distance_to(g3.global_position) <= reach:
			near.append([here.distance_to(g3.global_position), _grudge])
	if near.is_empty():
		return
	near.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	var space := get_world_3d().direct_space_state
	var eye := eye_point()
	var excl := _excl()
	for i in mini(near.size(), SEE_MAX_RAYS):
		var who: Node = (near[i] as Array)[1]
		if Faction.can_see(space, eye, who, excl, reach):
			_threat = who
			return


## Where this person looks FROM. Off the capsule rather than off the head bone,
## because the head bone is wherever the walk cycle put it and an eye that bobs
## is an eye that intermittently sees over a wall.
func eye_point() -> Vector3:
	return global_position + Vector3.UP * EYE_HEIGHT


## How far this kind of person looks. A subclass that is hunting looks further.
func threat_sight() -> float:
	return THREAT_SIGHT


## WHAT THIS NPC DOES ABOUT SOMETHING IT CAN SEE AND IS AGAINST. Returning true
## means "I have decided this frame"; a plain civilian never does — it sets the
## FLEE state and lets the rest of `_think` run its own timer, which is the
## behaviour that was already there, now aimed at something real instead of at
## the last bang. `Fighter` overrides this and goes the other way.
func _react_to_threat(_delta: float) -> bool:
	if _threat == null or not is_instance_valid(_threat):
		return false
	if _state != WALK and _state != WATCH:
		return false
	var n3 := _threat as Node3D
	if n3 == null:
		return false
	flee_from(n3.global_position)
	return false


## WHO HIT US, and whether that is worth taking personally.
##
## FRIENDLY FIRE NEVER ESCALATES, and that is the whole reason this is a method
## rather than a line. A crowd fight is full of stray crates and blast waves; if
## being hit by one of your own turned you against your own side, a Red Crew
## would tear itself apart the first time somebody threw a barrel and the
## faction system would be decorative. So a blow from a friendly is recorded and
## ignored, a blow from somebody already hostile changes nothing (we are already
## coming), and only a blow from a NEUTRAL — the player, a bystander — makes a
## grudge. That is what makes punting a crate into a Red Crew brawler a decision
## you have made rather than a thing that happened.
func _note_attacker(by: Node) -> void:
	var who := Faction.owner_of(by) if by != null else null
	if who == null or who == self or not is_instance_valid(who):
		return
	_last_attacker = who
	var theirs := Faction.of(who)
	if theirs == faction or Faction.hostile(faction, theirs):
		return
	_grudge = who
	_grudge_t = GRUDGE_TIME


# ------------------------------------------------------------- readouts -----
## What this NPC can see and is against, right now. A scenario reads this rather
## than inferring a target from which way somebody happens to be walking.
func threat() -> Node:
	return _threat


func grudge() -> Node:
	return _grudge


func last_attacker() -> Node:
	return _last_attacker


func faction_name() -> String:
	return Faction.display_name(faction)


func _on_beam_grabbed(body: PhysicsBody3D, _point: Vector3) -> void:
	# THE BEAM TAKES A LIMB, AND A LIMB IT CAN MOVE HAS TO BE A LIVE ONE.
	# While the civilian is animated its limbs are KINEMATIC — infinite mass —
	# so the beam's spring would push at it forever and the civilian would keep
	# walking with the beam stuck to its arm. Grabbing a person makes them go
	# limp, which is also the only reading of the gesture that is not funny for
	# the wrong reason.
	if body == null or not is_instance_valid(body):
		return
	if Ragdoll.of_limb(body) != self:
		return
	if _state == LIMP or _state == DEAD:
		return
	go_limp("grabbed")


# =====================================================================
#  the transition back — ragdoll -> animated
# =====================================================================
func _maybe_get_up(delta: float) -> void:
	if health <= 0.0:
		return
	if _limp_t < DOWN_MIN_TIME:
		return
	if not frozen_limbs().is_empty():
		return                                   # somebody pinned it on purpose
	for b in limbs():
		if not bool(b.can_sleep):
			return                               # the beam is still holding it
	if max_speed() > CALM_SPEED:
		_calm = 0
		return
	_calm += 1
	if _calm < CALM_FRAMES:
		return
	_start_getup(delta)


## Step 1 and 2 of the header's three. Reading the pose out of the BODIES rather
## than out of the skeleton is what makes this independent of whichever API the
## physical-bone simulator writes with.
func _start_getup(_delta: float) -> void:
	var skel_before := skeleton.global_transform
	var pose := _bone_poses_from_bodies()

	skeleton.physical_bones_stop_simulation()

	# Stand the ROOT under the pelvis, on the ground, facing the way the body is
	# lying. The bone poses are then rebased so that this move changes nothing
	# in world space — see the header.
	var pelvis := limb("pelvis")
	var p := pelvis.global_position if pelvis != null else global_position
	var space := get_world_3d().direct_space_state
	var gy := _ground_y(space, p)
	if is_nan(gy):
		gy = global_position.y
	var fwd := -pelvis.global_basis.y if pelvis != null else -global_basis.z
	fwd.y = 0.0
	if fwd.length() < 0.15:
		fwd = -global_basis.z
		fwd.y = 0.0
	if fwd.length() < 0.05:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	_facing = atan2(-fwd.x, -fwd.z)
	_heading = fwd
	global_transform = Transform3D(Basis(Vector3.UP, _facing), Vector3(p.x, gy, p.z))

	var delta_xf := skeleton.global_transform.affine_inverse() * skel_before
	_apply_bone_poses(pose, delta_xf)
	_from_pose.clear()
	for n in limb_names():
		var bone_name := String(n)
		var idx: int = int(_bidx.get(bone_name, -1))
		if idx >= 0:
			_from_pose[bone_name] = skeleton.get_bone_pose(idx)

	_state = GETUP
	_getup_t = 0.0
	_speed = 0.0
	_cycle = 0.0
	_apply_getup(0.0)
	_track_limbs(1.0 / 60.0)
	Sfx.play("npc_getup", global_position + Vector3.UP * 0.6,
			{"kind": "npc", "db": -16.0, "unit": 4.0, "max_dist": 30.0})


func _run_getup(delta: float) -> void:
	_getup_t += delta
	var t := clampf(_getup_t / GETUP_TIME, 0.0, 1.0)
	_apply_getup(t * t * (3.0 - 2.0 * t))       # smoothstep: no kick at either end
	_track_limbs(delta)
	if t < 1.0:
		return
	# On its feet. Put the capsule back where the body now is, then walk.
	_mover_active(true)
	_state = WALK
	_pause_t = randf_range(0.4, 1.0)
	_pick_target()


func _apply_getup(t: float) -> void:
	for n in limb_names():
		var bone_name := String(n)
		var idx: int = int(_bidx.get(bone_name, -1))
		if idx < 0 or not _from_pose.has(bone_name):
			continue
		var from: Transform3D = _from_pose[bone_name]
		var rest := skeleton.get_bone_rest(idx)
		var q := from.basis.get_rotation_quaternion().normalized() \
				.slerp(rest.basis.get_rotation_quaternion().normalized(), t)
		skeleton.set_bone_pose_rotation(idx, q)
		skeleton.set_bone_pose_position(idx, from.origin.lerp(rest.origin, t))
	skeleton.force_update_bone_child_transform(0)


func _mover_active(on: bool) -> void:
	if mover == null or not is_instance_valid(mover):
		return
	if on:
		mover.global_transform = Transform3D(Basis(), global_position)
		mover.velocity = Vector3.ZERO
	mover.collision_layer = 0            # see `_build_mover`
	mover.collision_mask = 1 if on else 0
	mover.set_physics_process(on)


# =====================================================================
#  a body hitting the ground
# =====================================================================
## A ragdoll is silent in this game — the audio director sweeps group `prop` and
## a `PhysicalBone3D` is in neither that group nor a RigidBody3D. A person
## hitting concrete is the one sound this NPC cannot do without, so the civilian
## reports its own: one thud, on the first hard arrival after it goes limp.
func _watch_landing() -> void:
	if not _thud_armed:
		return
	var fast := max_speed()
	if fast > 2.2:
		return                                   # still on the way down
	if _limp_t < 0.12:
		return
	_thud_armed = false
	Sfx.play("npc_body_thud", centre(),
			{"kind": "impact", "db": -8.0, "unit": 6.0, "max_dist": 45.0})


# =====================================================================
#  violence
# =====================================================================
## SEE `LIMP_HIT_DELTA_V`. The pelvis is the honest place to read it: it is the
## heaviest single body and the one a whole-rig impulse is distributed about, so
## it does not spike when one forearm catches on something.
func _watch_violence(delta: float) -> void:
	var pelvis := limb("pelvis")
	if pelvis == null or not is_instance_valid(pelvis):
		return
	# THE GRIP BEAM IS ALLOWED 900 m/s^2 AND IS NOT AN ASSAULT. Without this the
	# first thing anybody does with a civilian - pick one up - kills them.
	var held := false
	for b in limbs():
		if not bool(b.can_sleep):
			held = true
			break
	if held:
		_beam_grace = LIMP_BEAM_GRACE
		_dv_ring.clear()
		return
	_beam_grace = maxf(_beam_grace - delta, 0.0)
	_dv_ring.append(pelvis.linear_velocity)
	while _dv_ring.size() > LIMP_HIT_WINDOW:
		_dv_ring.remove_at(0)
	if _beam_grace > 0.0 or _dv_ring.size() < LIMP_HIT_WINDOW or health <= 0.0:
		return
	var dv := _dv_ring[_dv_ring.size() - 1] - _dv_ring[0]
	# Free fall is subtracted EXACTLY rather than tolerated: three frames of
	# gravity is 0.49 m/s and a body dropping is not a body being hit. It is the
	# LIVE world gravity and not a literal 9.8, because "exactly" stops being
	# true the moment a player picks the Moon off the settings panel: this ring
	# holds a ragdoll's own limbs, which fall at `WorldGravity.world_g()`, and
	# subtracting Earth's g from a Moon fall hands the heuristic 0.41 m/s of
	# invented delta-v every window and hurts a civilian for standing still in a
	# lift. Identical to the shipped behaviour at the default, where
	# `world_g()` IS 9.8.
	dv.y += WorldGravity.world_g() * delta * float(LIMP_HIT_WINDOW - 1)
	var m := dv.length()
	if m <= LIMP_HIT_DELTA_V:
		return
	_dv_ring.clear()
	health = maxf(health - (m - LIMP_HIT_DELTA_V) * LIMP_DAMAGE_PER_MS, 0.0)
	if health <= 0.0:
		_state = DEAD


# =====================================================================
#  what a prop hitting it means
# =====================================================================
## HIT BY A PROP. An `Area3D` rather than a per-frame sweep, because §9 says the
## AI runs every frame on a weak laptop and "is anything near me" is a question
## the physics engine is already answering for free. Momentum, not speed —
## exactly the reading `explosive_barrel.gd` argues for: a crate doing 12 m/s
## through the air has not hit anything.
func _build_hitbox() -> void:
	var area := Area3D.new()
	area.name = "hitbox"
	area.monitorable = false
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = CAPSULE_RADIUS + 0.06
	cap.height = CAPSULE_HEIGHT
	col.shape = cap
	col.position = Vector3(0.0, CAPSULE_HEIGHT * 0.5, 0.0)
	area.add_child(col)
	add_child(area)
	area.body_entered.connect(_on_hitbox_entered)


## A PROP THIS PERSON IS HOLDING IS NOT A PROP THAT HIT THEM, and the hitbox
## cannot work that out for itself: `add_collision_exception_with()` excuses two
## bodies from the SOLVER and has no effect at all on an `Area3D`'s monitoring,
## so a `Fighter` hauling a barrel up to chest height entered its own hitbox
## with the barrel doing 9 m/s and read 150 kg·m/s of assault.
##
## Measured before this existed, and it is a good illustration of why §1 says
## the comedy comes from physics: the thrower picked the barrel up, knocked
## ITSELF unconscious with it, fell over, got up, and did it again — **carried
## the barrel, lifted it 0.61 m and threw it 0 times in eleven seconds**. It was
## also completely invisible from the code, which is why the scenario reads the
## throw count rather than the intention.
##
## Always false here: a plain civilian never carries anything.
func _ignores_impact(_rb: RigidBody3D) -> bool:
	return false


func _on_hitbox_entered(body: Node3D) -> void:
	var rb := body as RigidBody3D
	if rb == null or not is_instance_valid(rb) or not rb.is_in_group("prop"):
		return
	if _ignores_impact(rb):
		return
	var rel := rb.linear_velocity
	if mover != null and is_instance_valid(mover):
		rel -= mover.velocity
	struck_by(rb, rb.mass * rel.length())


func struck_by(body: RigidBody3D, momentum: float) -> void:
	struck_at(momentum, body.global_position)


## THE ONE MOMENTUM READING, WITH THE BODY THAT DELIVERED IT TAKEN OUT OF IT.
##
## `struck_by()` above needed a `RigidBody3D` for one reason only: to say WHERE
## the blow came from. That was fine while a thrown prop was the only thing in
## this game that could hit anybody. The weapons wave adds three more sources
## with no rigid body behind them at all — a hitscan slug, a hammer head and a
## pneumatic ram — and the wrong way to add them is a second entry point with a
## second threshold and a second damage rate, which is how a game ends up with
## a crate that hurts differently from a bullet carrying the same momentum.
##
## So the arithmetic moved down one level, `struck_by()` became a two-line
## forward to it, and everything that hits a person in this game now arrives
## here carrying kg·m/s. `tests/scenarios/weapon_damage.gd` proves it by
## measuring the health a thrown crate costs and the health a slug costs AT THE
## SAME MOMENTUM and asserting they are the same number, and by comparing both
## against `damage_from_momentum()` computed on its own.
func struck_at(momentum: float, from: Vector3 = Vector3.INF, by: Node = null) -> void:
	if _state == LIMP or _state == DEAD or _state == GETUP:
		return
	var dmg := damage_from_momentum(momentum)
	if dmg <= 0.0:
		return
	hurt(dmg, from, by)


## MOMENTUM IN, DAMAGE OUT, and this is the whole model. Below the threshold
## nothing happened; above it the damage is linear in the excess, with a FLOOR
## at `KNOCK_DAMAGE` so that anything hard enough to count at all is hard enough
## to put a person on the floor. Zero means "not a blow".
##
## Static and public because it is the definition, not an implementation detail:
## `PlayerImpact` reads it for the player's knockdown rule and the weapons read
## it through `struck_at()`, and none of the three carries a copy of 55 or 0.32.
static func damage_from_momentum(momentum: float) -> float:
	if momentum < IMPACT_MOMENTUM:
		return 0.0
	return maxf((momentum - IMPACT_MOMENTUM) * IMPACT_TO_DAMAGE, KNOCK_DAMAGE)


# =====================================================================
#  state, for the HUD, the scenarios and the save file
# =====================================================================
func state_name() -> String:
	var names := _all_state_names()
	return String(names[_state]) if _state >= 0 and _state < names.size() else "?"


func is_limp() -> bool:
	return _state == LIMP or _state == DEAD


func is_alive() -> bool:
	return health > 0.0


func times_downed() -> int:
	return _downs


## The pelvis velocity the solver was handed on the frame this civilian went
## limp. See `_limp_v0`.
func limp_velocity() -> Vector3:
	return _limp_v0


func walk_target() -> Vector3:
	return _target


## Stand still for a moment, still facing where it faces. The wander uses it
## between destinations; a scenario uses it so the crosshair has something that
## is not moving to land on.
func stand_still(secs: float) -> void:
	if _state == WALK:
		_pause_t = maxf(_pause_t, secs)


## WALK AT THAT, WHATEVER IS IN THE WAY. Used by `npc_civilian.gd` to drive a
## civilian into a wall on purpose: the wander would find its way round, and
## what has to be proved is that the ENGINE stops it, not that the AI avoids it.
func force_walk_to(where: Vector3) -> void:
	_state = WALK
	_pause_t = 0.0
	_avoid_turn = 0.0
	_target = where
	var d := where - global_position
	d.y = 0.0
	if d.length() > 0.01:
		_heading = d.normalized()


func speed() -> float:
	return _speed


## What a save slot carries beyond the eleven limb poses `SandboxState` already
## writes for every ragdoll. Small on purpose: a civilian's pose IS its state,
## and everything else here is four numbers.
static func _arr3(a: Variant) -> Vector3:
	var arr: Array = a if a is Array else []
	if arr.size() != 3:
		return Vector3.ZERO
	return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))


func npc_capture() -> Dictionary:
	return {
		"kind": _kind_name(),
		"faction": faction,
		"state": _state,
		"health": health,
		"home": [home.x, home.y, home.z],
		"facing": _facing,
		"downs": _downs,
	}


## ...AND BACK, IN TWO HALVES, AND THE SPLIT IS THE WHOLE POINT.
##
## `SandboxState.spawn_ragdoll()` builds the rig and then TELEPORTS all eleven
## bodies to their saved world transforms. A civilian that was walking has
## eleven KINEMATIC bodies at that moment, and a kinematic body is driven by its
## bone: the teleport is overwritten on the very next step and the rig snaps
## back to the pose the gait wants. So the state has to be re-established
## BEFORE the limbs are placed (`npc_restore_begin` — which hands the bodies to
## the solver if the slot says this one was lying down) and finished AFTER
## (`npc_restore_end`). A civilian saved mid-stride comes back mid-stride; one
## saved face down in the grass comes back face down, in its pose.
func npc_restore_begin(d: Dictionary) -> void:
	set_faction(String(d.get("faction", faction)))
	health = float(d.get("health", MAX_HEALTH))
	_downs = int(d.get("downs", 0))
	var h: Array = d.get("home", [])
	if h.size() == 3:
		home = Vector3(float(h[0]), float(h[1]), float(h[2]))
	_facing = float(d.get("facing", _facing))
	var want := int(d.get("state", WALK))
	if want == LIMP or want == DEAD:
		_state = want
		_limp_t = DOWN_MIN_TIME
		_calm = 0
		_thud_armed = false
		_mover_active(false)
		# ...AND SIMULATION IS **NOT** STARTED HERE. See `npc_restore_end`.
	else:
		_state = WALK
		_mover_active(true)


## `rag` is the whole ragdoll record, `limbs` and all, because this is where the
## simulation is started and starting it costs the velocities.
##
## THE JOINTS ARE BAKED AT WHATEVER POSE THE BODIES ARE IN WHEN SIMULATION
## STARTS. Godot computes each joint's frame in the PARENT's space from the two
## bodies' CURRENT world transforms, so a rig whose simulation is started on one
## pose and then teleported into another hands the solver ten joints that
## disagree with where its bodies are, and it yanks them until they agree:
## measured, the worst limb moved 0.53 m across a save/load round trip against
## 0.002 m for a plain ragdoll on the same path, and resetting the SKELETON to
## the bind pose first did not fix it (the bodies are only moved to their bones
## on the next physics tick, and there is no tick between the two calls).
##
## So the order is: leave the bodies KINEMATIC while `SandboxState` teleports
## them into the saved pose, start the simulation HERE — with every body already
## exactly where the slot says it was, so every joint bakes correct — and write
## the velocities back afterwards, because starting the simulation clears them.
func npc_restore_end(_d: Dictionary, rag: Dictionary = {}) -> void:
	if _state == LIMP or _state == DEAD:
		# `SandboxState` has just teleported eleven KINEMATIC bodies into the
		# pose the slot holds; that pose is the target, and the joints are baked
		# at the bind pose on the way. See `_begin_simulation`.
		var target: Dictionary = {}
		for b in limbs():
			if is_instance_valid(b):
				target[b.name] = b.global_transform
		_begin_simulation(target)
		var moving := false
		for e in (rag.get("limbs", []) as Array):
			var le: Dictionary = e
			var pb := limb(String(le.get("b", "")))
			if pb == null or not is_instance_valid(pb):
				continue
			# A SLEEPING BODY'S VELOCITY FIELDS ARE NOT ZERO — Godot does not
			# clear them when it parks one, which NOTES.md records costing an
			# earlier wave a `settle()` false negative — so "the slot carries a
			# velocity" is not "this body was moving". The threshold is the
			# engine's own sleep speed.
			if _arr3(le.get("lv", [])).length() > 0.10 \
					or _arr3(le.get("av", [])).length() > 0.40:
				moving = true
			PhysicsServer3D.body_set_state(pb.get_rid(),
					PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, _arr3(le.get("lv", [])))
			PhysicsServer3D.body_set_state(pb.get_rid(),
					PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, _arr3(le.get("av", [])))
		# A BODY THAT WAS ASLEEP WHEN IT WAS SAVED GOES BACK TO SLEEP.
		# `capture_ragdoll()` writes no `lv`/`av` at all for a limb that was not
		# moving, so "the slot holds no velocities" is exactly "this heap had
		# stopped". Restoring it AWAKE is what makes a loaded corpse creep:
		# a parked island holds whatever residual constraint error it went to
		# sleep with, and waking it lets the solver take that error out —
		# measured, 0.055 m of drift in the third of a second after a load on a
		# body that had provably been asleep before the save. Anything that
		# touches it (a crate, a blast, the beam) wakes it exactly as before.
		if not moving:
			for b in limbs():
				if is_instance_valid(b):
					PhysicsServer3D.body_set_state(b.get_rid(),
							PhysicsServer3D.BODY_STATE_SLEEPING, true)
		return
	global_transform = Transform3D(Basis(Vector3.UP, _facing), global_position)
	_mover_active(true)
	_heading = -global_basis.z
	_heading.y = 0.0
	_heading = _heading.normalized() if _heading.length() > 0.01 else Vector3.FORWARD
	_pick_target()
	_animate()
	_track_limbs(1.0 / 60.0)
