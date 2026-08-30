extends Ragdoll
class_name PlayerAvatar

## THE PLAYER'S THIRD-PERSON BODY — the SAME rigged humanoid the ragdolls and the
## civilians are, animated from what the player is actually DOING.
##
## It replaces `assets/character/player_body.glb`, the blockout the first camera
## wave shipped as a placeholder and which every wave since has flagged: no walk
## cycle, arms frozen forward, so the Grip Beam left the hands at exactly the
## right place and the hands never moved.
##
## =====================================================================
##  WHY IT IS A `Ragdoll` SUBCLASS (and what had to be UNDONE to make that safe)
## =====================================================================
## The same argument `civilian.gd` makes: the rig, the eleven bodies, the ten
## joints, the outfit machinery, `joint_gap()`, `settled()`, `all_finite()` and —
## above all — the bind-pose fix in `_begin_simulation()` are things that must
## not exist twice. A second copy is a second set of bugs.
##
## BUT A `Ragdoll` IS A SANDBOX OBJECT AND THE PLAYER'S BODY MUST NOT BE. Three
## things have to be taken back off, and each is a real bug if it is not:
##
##   1. **group `ragdoll`** — otherwise `SandboxState.capture_ragdolls()` saves
##      the player's own body into every slot and `UndoStack` offers to undo it.
##   2. **the `Sandbox.cleaned` hook** — `Ragdoll._build()` connects a lambda
##      that `queue_free()`s the rig when X clears the yard. Left connected, X
##      DELETES THE PLAYER'S BODY. It is disconnected by walking the signal's
##      own connection list, because the callable is an anonymous lambda and
##      there is no other handle on it. `cleanup_connections()` reports the
##      count so a scenario can assert it is zero.
##   3. **the eleven bodies' collision layers and masks** — zeroed while the
##      avatar is animated. The blockout was a pure visual, and every physics
##      measurement in this project (carry-distance parity, `grip_third_carry`'s
##      0.300 m keep-out, the step-up pass, the camera probe) was taken against
##      a player whose only collider is the capsule in `player.tscn`. Eleven
##      kinematic — i.e. infinite-mass — limbs swinging through a prop stack
##      would move all of them. They get their layers back the instant the rig
##      is handed to the solver, and lose them again on the way out.
##
## `Ragdoll.place()` is deliberately NOT used: that is the factory that tells the
## session a ragdoll was spawned. `attach()` builds the rig directly.
##
## =====================================================================
##  THE ANIMATION IS PROCEDURAL, AND THAT IS A CHOICE WITH REASONS
## =====================================================================
## Hard rule 1 says every asset comes from a re-runnable Blender script, and the
## rig and the skinned mesh do (`tools/blender/ragdoll_humanoid.py`). The MOTION
## is computed here rather than exported as clips, because three of the four
## things this body has to do cannot be done by playing one:
##
##   * **the gait must match the DIRECTION OF TRAVEL.** A clip library needs
##     forward / back / left / right and every diagonal, blended. Here the leg
##     swing is a VECTOR in the ground plane whose two components are the
##     player's own forward and lateral speed, so a diagonal is a diagonal for
##     free and walking backwards is the same cycle with a negative amplitude —
##     not a forward walk played sideways.
##   * **the arms must follow the aim through the full +-89 degrees of pitch.**
##     That is a continuous one-dimensional input; a clip would be a blend
##     between a "look up" and a "look down" pose, i.e. this arithmetic with an
##     authoring step in front of it.
##   * **the handover into ragdoll has to carry momentum.** `civilian.gd` proved
##     that works when the limbs' world transforms are differentiated AS THEY
##     MOVE, which means the pose has to be produced inside `_physics_process` —
##     which is where this runs.
##
## The cycle is DISTANCE-DRIVEN — one stride is `stride_length()` metres, never a
## fixed number of seconds — so the feet do not skate at any speed. And the speed
## that drives it is MEASURED DISPLACEMENT, not input: the host's own world
## motion minus `get_platform_velocity()`. That is what keeps it right when you
## are shoved by a prop, carried on your own cart, or landing from a fall.
## Pressing W is not evidence that you are moving, and this file never reads a
## key.

# ------------------------------------------------------------------- gait ----
## THE STRIDE IS NOT A TUNED NUMBER, IT IS THE LEG'S OWN GEOMETRY — and that is
## what stops the feet skating.
##
## A hip swinging +-A about a leg of length L moves the foot `2 L sin A` relative
## to the pelvis, and over one full cycle each leg takes one stance, so the body
## advances `4 L sin A` per cycle. Drive the cycle by distance travelled with
## that as the period and a planted foot is planted: the pelvis moves forward at
## exactly the rate the stance leg's foot moves backward under it.
##
## L is read out of the rig's OWN sidecar (`upper_leg` + `lower_leg` capsule
## heights, 0.420 + 0.400 = 0.820 m), so re-proportioning the character in
## Blender re-derives the gait instead of silently breaking it. A is the
## RESULTANT of the two swing components below, which is what makes a sidestep
## skate-free too: a pure strafe swings the hips `HIP_ABDUCT` sideways and
## therefore has a shorter stride, and the arithmetic knows that without being
## told.
##
## `player_anim.gd` measures the residual skate and re-measures it with
## STRIDE_GAIN set to 2, which is the same gait with the wrong stride, as the
## calibration that proves the check bites.
static var STRIDE_GAIN := 1.0      ## 1.0 in play; a scenario sweeps it
const STRIDE_MIN := 0.55           ## floor, so a near-zero amplitude cannot make
                                   ## the phase run away
const HIP_SWING := 27.0            ## degrees, peak, along the direction of travel
const HIP_SWING_SPRINT := 38.0
const HIP_ABDUCT := 19.0           ## degrees, peak, of the SIDEWAYS component
const KNEE_BEND := 52.0            ## flexion at the top of the swing
const KNEE_BEND_SPRINT := 72.0
const KNEE_STANCE := 6.0           ## a walking leg is never quite straight
const BOB := 0.030                 ## metres, twice per stride
const SWAY_DEG := 3.2              ## pelvis roll, once per stride
const TORSO_TWIST := 7.0
const STRAFE_LEAN := 7.0           ## degrees the body banks into a sidestep
const TURN_LEAN := 5.0             ## ...and into a turn
const SPRINT_LEAN := 6.0
## THE HELD TOOL RIDES THE STRIDE — and this is the amplitude that survives the
## FOLD. `_solve_hold()` brings the tool arm in across the body (and, at its most
## contorted, moves degrees off the shoulder onto the elbow) to put the tool
## where the off hand can reach it, and every one of those shortens the radius
## the wrist swings on. The check that catches it is `player_anim` B, "every limb
## that should swing DOES, by more than 12 cm", measured as the forearm's
## peak-to-peak travel in the pelvis's own frame — and it had **4% of margin**
## before this wave (0.1244 m against 0.12). The most folded candidate took it to
## 0.1135 and turned it red. 8.5 puts the shipped pose at **0.1374 m**, i.e. 15%
## of margin, and the number that decides it is the LINEAR one the check measures
## rather than the angle typed here.
const ARM_RIDE := 8.5              ## the held tool rides the stride

## Above this the figure is walking rather than standing. Deliberately low: a
## player being nudged across the plaza by a crate at 0.4 m/s should be seen to
## take steps, because they are.
const MOVE_FLOOR := 0.12           ## m/s
const SPRINT_AT := 0.80            ## fraction of the walk->sprint speed span

# ------------------------------------------------------------------- air ----
const JUMP_TUCK := 32.0            ## extra knee flexion at the top of a jump
const JUMP_HIP := 16.0             ## ...and the knees come up with it
const FALL_REACH := 20.0           ## how far the legs reach down on the way down
const AIR_BLEND := 7.0             ## 1/s, how fast the air pose comes in
const LAND_TIME := 0.36            ## the crouch after an arrival
const LAND_MAX_DIP := 28.0         ## knee flexion at the worst landing
const LAND_REF_SPEED := 12.0       ## the impact speed that produces it

# ------------------------------------------------------------------ idle ----
const IDLE_BREATH := 3.1           ## seconds per breath
const IDLE_SWAY := 1.6             ## degrees

# ------------------------------------------------------------------- aim ----
## HOW A PITCH ANGLE BECOMES AN ARM, and why the shares add to one.
##
## A pose is stated as FLEXION about the character's own right axis, positive
## forward, measured from the bone's rest direction — so an upper arm hanging
## straight down is 0 and one pointing straight forward is 90. The forearm
## carries on from wherever the upper arm finished, so the direction the HANDS
## (and therefore the tool) point is the sum of everything above them:
##
##     tool pitch = torso flexion + shoulder flexion + elbow flexion - 90
##
## The hold pose is HOLD_SHOULDER + AIM_ELBOW = 90, so at zero pitch the tool
## points at the horizon; aim up by theta and the two shares below add exactly
## theta more. `player_anim.gd` measures the tool's own forward vector against
## the aim ray, because the claim is arithmetic and therefore checkable.
##
## The split is not free choice either. All of it on the shoulder puts a
## straight-up aim at 68 + 89 = 157 degrees of shoulder flexion, past the 150 the
## rig's own sidecar allows — and the rig has to stay inside its authored limits,
## or the handover into the solver would begin by violating them.
const AIM_TORSO := 0.20            ## share of the aim pitch the spine takes
const AIM_SHOULDER := 0.80         ## ...and the shoulder
const AIM_HEAD := 0.60             ## the head looks further than the spine bends

## THE SPLIT BETWEEN SHOULDER AND ELBOW IS WHAT SETS THE TOOL'S HEIGHT, and the
## SUM is what sets where it points. 68 + 22 = 90 was tried first and read as a
## man holding a pistol out at head height, with the tool drawn across his own
## skull — photographed. 40 + 50 is the same 90, so the tool still points along
## the aim, but the elbow is properly bent and the hands come down to the chest
## at about 1.20 m on a 1.78 m figure, which is where a two-handed device is
## actually carried. It also buys headroom at the top of the aim range: a
## straight-up aim now needs 104 degrees of shoulder against the sidecar's 150,
## where the old split needed 132.
const HOLD_SHOULDER := 40.0
const AIM_ELBOW := 50.0
## The right arm comes in onto the centreline. THIS IS NO LONGER THE SHIPPED
## ANGLE — `_solve_hold()` searches it (see THE TWO-HANDED HOLD) and this is now
## the search's starting point and the FLAT baseline `off_hand_flat()` reproduces
## the old reach against, in the same launch, every run.
const HOLD_ARM_IN_R := 6.0

# ------------------------------------------------------------- the outfit ---
## §3 GIVES RAGDOLL CLOTHING THREE TONES AND FORBIDS INVENTING HUES, so the
## player's outfit is a fourth PERMUTATION of the same three plus the bible's
## `dev_reg` — which is exactly how the rig's own three outfits are built (see
## the `outfits` block in `tools/blender/ragdoll_humanoid.py`). It is not IN the
## sidecar because it is not spawnable: putting it there would add a fourth tile
## to the Q menu's Ragdolls tab for a character nobody can place.
const PLAYER_SHIRT := "#5c6e4a"
const PLAYER_PANTS := "#4a4c52"
const PLAYER_BOOTS := "#6e4a52"

## How far past the wrist the fist is. The rest of the offset is DERIVED from
## the sidecar's own capsule rather than typed — see `_build_hand_mount()`.
const HAND_PAST_WRIST := 0.055
## How far forward of the fist the beam is seen to leave. The Grip Beam's model
## is 0.63 m from grip heel to emitter ring and it is held with the grip in the
## fist, so the ring lands about here.
const MUZZLE_FORWARD := 0.33

# ---------------------------------------------------------------- runtime ---
enum { ST_IDLE, ST_WALK, ST_SPRINT, ST_JUMP, ST_FALL, ST_LAND, ST_LIMP, ST_GETUP }
const STATE_NAMES := ["idle", "walk", "sprint", "jump", "fall", "land", "limp", "getup"]

const GETUP_TIME := 1.15
const AVATAR_GROUP := "player_avatar"

var host: CharacterBody3D                ## the Player this body belongs to
var hand: Node3D                         ## the tool mount, in the right fist
var hand_muzzle: Node3D                  ## where a beam is SEEN to leave

var walk_speed := 5.0                    ## pushed in by player.gd — see set_speeds()
var sprint_speed := 8.2

var _state := ST_IDLE
var _cycle := 0.0                        ## gait phase, 0..1, distance-driven
var _breath := 0.0
var _speed := 0.0                        ## horizontal ground speed, m/s
var _fwd := 0.0                          ## ...resolved along the facing
var _side := 0.0                         ## ...and across it
var _air := 0.0                          ## 0 on the ground, 1 fully airborne
var _land_t := 0.0
var _land_amount := 0.0
var _turn := 0.0                         ## rad/s of yaw, smoothed, for the bank
var _prev_yaw := 0.0
var _aim_pitch := 0.0                    ## radians, what the head is looking at
var _prev_pos := Vector3.ZERO
var _have_prev := false
var _vel := Vector3.ZERO                 ## MEASURED, not `CharacterBody3D.velocity`
var _was_on_floor := true
var _fall_speed := 0.0                   ## the worst downward speed of this fall
var _getup_t := 0.0
var _from_pose: Dictionary = {}
var _to_pose: Dictionary = {}

# bone bookkeeping, resolved once
var _bidx: Dictionary = {}
var _rest_q: Dictionary = {}
var _rest_g: Dictionary = {}
var _sk_right := Vector3.RIGHT
var _sk_up := Vector3.UP
var _sk_fwd := Vector3.FORWARD

# the momentum handover — civilian.gd's mechanism, and its reasons
var _prev_xf: Dictionary = {}
var _lv: Dictionary = {}
var _av: Dictionary = {}
var _limp_v0 := Vector3.ZERO

var _meshes: Array[MeshInstance3D] = []
var _shown := true
var _leg_length := 0.82                  ## hip to ankle, MEASURED off the sidecar
## The left arm's reach across to the tool, SOLVED at build. See `_solve_left_arm`.
## THE HOLD POSE IS SOLVED TOO NOW — see `_solve_hold()`. A spine twist, how far
## the right arm brings the tool in across the body, and how the 90 degrees of
## shoulder+elbow are split between them.
var _hold_twist := 0.0
var _hold_in_r := HOLD_ARM_IN_R
var _hold_split := 0.0
var _hold_deficit := -1.0
var _arm_reach_l := 0.54
var _hold_clearance := -1.0
var _arm_relaxed := false

var _arm_l_side := 0.0
var _arm_l_lift := 0.0
var _arm_l_elbow := AIM_ELBOW
## Which sign of `side` brings an arm IN toward the centreline on this rig,
## measured rather than assumed. See `_measure_arm_signs()`.
var _arm_r_sign := 1.0
## bone -> half the sidecar's capsule height. Read once; `_solve_left_arm()` asks
## for it a couple of thousand times.
var _half: Dictionary = {}


# =====================================================================
#  build
# =====================================================================
## Build the avatar under `player`, WITHOUT going through `Ragdoll.place()` —
## see the header. Returns null and leaves nothing behind if the sidecar is
## missing, so a broken import degrades to "no body" rather than to a crash.
static func attach(player: CharacterBody3D) -> PlayerAvatar:
	var m := Ragdoll.meta()
	if m.is_empty():
		push_error("PlayerAvatar: no ragdoll sidecar (run tools/bin/import.sh)")
		return null
	var av := PlayerAvatar.new()
	av.name = "Avatar"
	av.host = player
	player.add_child(av)
	av.transform = Transform3D.IDENTITY
	av._build(m)
	return av


## The two speeds the gait is scaled against, pushed IN by `player.gd` rather
## than read out of it. `Player` names `PlayerAvatar`; if this file named
## `Player` back, the two scripts would be a compile-time reference cycle — the
## trap NOTES.md records the Multi-Tool wave paying for once.
func set_speeds(walk: float, sprint: float) -> void:
	walk_speed = maxf(walk, 0.1)
	sprint_speed = maxf(sprint, walk_speed + 0.1)


func _build(m: Dictionary) -> void:
	super._build(m)
	if skeleton == null:
		return
	add_to_group(AVATAR_GROUP)

	# --- 1 & 2: stop being a sandbox object -------------------------------
	remove_from_group(Ragdoll.GROUP)
	set_meta("ragdoll", false)
	set_meta("player_avatar", true)
	_disconnect_cleanup()

	# --- the pose engine ---------------------------------------------------
	_resolve_bones()
	_read_body_dims()
	_measure_leg()
	_dress_player()

	# ALIVE MEANS ANIMATED. `Ragdoll._build()` has just started the simulation,
	# and it has to: the ten joints only exist once the simulator has run. Stop
	# it again immediately and the joints stay made while every PhysicalBone3D
	# drops into KINEMATIC mode following its bone — which is exactly the state
	# a walk cycle needs, and is one call away from being a ragdoll again.
	skeleton.physical_bones_stop_simulation()
	_set_limb_collision(false)

	_build_hand_mount()
	_calibrate_hand()
	_measure_arm_signs()
	_solve_hold()
	_solve_left_arm()
	_collect_meshes(self, _meshes)
	_prev_pos = _host_pos()
	_prev_yaw = global_rotation.y
	_apply_pose(1.0 / 60.0)
	_track_limbs(1.0 / 60.0)
	set_shown(false)
	set_physics_process(true)


## `Ragdoll._build()` connects an ANONYMOUS LAMBDA to `Sandbox.cleaned` that
## frees the rig. For every other ragdoll in the game that is right; for the
## player's own body it means pressing X deletes the character. There is no
## handle on a lambda, so the connection is found the only way it can be: ask
## the signal who is connected to it and drop the ones whose callable belongs
## to this node.
func _disconnect_cleanup() -> int:
	var sandbox := get_node_or_null("/root/Sandbox")
	if sandbox == null or not sandbox.has_signal("cleaned"):
		return 0
	var n := 0
	for c in sandbox.get_signal_connection_list("cleaned"):
		var cb: Callable = (c as Dictionary)["callable"]
		if cb.get_object() == self:
			sandbox.disconnect("cleaned", cb)
			n += 1
	return n


## Is anything still wired to delete this body when the yard is cleared? A
## scenario asserts this is zero — the cheapest possible statement of "X does
## not take the player's body away".
func cleanup_connections() -> int:
	var sandbox := get_node_or_null("/root/Sandbox")
	if sandbox == null or not sandbox.has_signal("cleaned"):
		return 0
	var n := 0
	for c in sandbox.get_signal_connection_list("cleaned"):
		if ((c as Dictionary)["callable"] as Callable).get_object() == self:
			n += 1
	return n


## §3's workwear tones, in a permutation none of the three spawnable outfits
## uses, so the player is not wearing a civilian's shirt.
func _dress_player() -> void:
	var by_slot := {"shirt": PLAYER_SHIRT, "pants": PLAYER_PANTS,
			"boots": PLAYER_BOOTS}
	var mesh := mesh_instance.mesh
	for i in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i)
		var mat_name := "" if mat == null else String(mat.resource_name)
		for slot in by_slot:
			if mat_name.contains(String(slot)):
				mesh_instance.set_surface_override_material(i,
						Ragdoll._outfit_material(mat, String(by_slot[slot])))
	outfit = "player"
	set_meta("ragdoll_outfit", "player")


## The torso box's half-extents and the off forearm's capsule radius, both off
## the rig's own sidecar. See `_arm_torso_gap()`.
var _torso_half := Vector3(0.17, 0.175, 0.11)
var _fore_r := 0.048

func _read_body_dims() -> void:
	for entry in (Ragdoll.meta().get("bodies", []) as Array):
		var d: Dictionary = entry
		var b := String(d.get("bone", ""))
		if b == "torso" and d.has("size"):
			var sz: Array = d["size"]
			_torso_half = Vector3(float(sz[0]), float(sz[1]), float(sz[2])) * 0.5
		elif b == "lower_arm_l":
			_fore_r = float(d.get("radius", 0.048))


func _resolve_bones() -> void:
	var to_skel := Ragdoll._relative(skeleton, model).affine_inverse()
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


## THE TOOL MOUNT IS A CHILD OF THE RIGHT FOREARM BODY, not of a BoneAttachment3D
## and not of the skeleton. That one decision is what makes a held tool correct
## in BOTH modes with no branch: while the avatar is animated the
## `PhysicalBone3D` follows its bone, and while the rig is limp the bone follows
## the body — so a tool parented to the body is in the hand either way.
##
## The POSITION is derived from the sidecar rather than typed: `_basis_from_y()`
## puts every limb's own axis on its local +Y, and the sidecar states that
## capsule's height, so the wrist is half of it out and the fist is
## HAND_PAST_WRIST beyond that.
func _build_hand_mount() -> void:
	var fore := limb("lower_arm_r")
	if fore == null:
		push_error("PlayerAvatar: the rig has no lower_arm_r to hang a tool on")
		return
	var half := 0.13
	for entry in (Ragdoll.meta().get("bodies", []) as Array):
		var d: Dictionary = entry
		if String(d.get("bone", "")) == "lower_arm_r":
			half = float(d.get("height", 0.26)) * 0.5
			break
	hand = Node3D.new()
	hand.name = "hand_r"
	hand.position = Vector3(0.0, half + HAND_PAST_WRIST, 0.0)
	fore.add_child(hand)

	hand_muzzle = Node3D.new()
	hand_muzzle.name = "HandMuzzle"
	hand_muzzle.position = Vector3(0.0, 0.0, -MUZZLE_FORWARD)
	hand.add_child(hand_muzzle)


## THE MOUNT'S ORIENTATION IS MEASURED, NOT GUESSED. Which way a bone is rolled
## is a fact about how Blender happened to author it, and hand-typing a rotation
## against it is the classic thing that is wrong once and then wrong forever. So
## it is solved: pose the body at zero aim pitch, work out where the forearm BODY
## is at that pose, and store the local rotation that turns the mount to the
## frame a held tool wants — forward along the body's own -Z, up along its +Y.
## From then on the mount is rigid on the forearm and inherits everything the arm
## does, which is why the tool tracks the aim exactly rather than approximately.
##
## IT DOES NOT ASK THE `PhysicalBone3D` WHERE IT IS, and that cost a run. A
## kinematic physical bone follows its bone inside its OWN physics notification,
## so at build time — before any physics frame — every body is still sitting in
## the BIND pose whatever the skeleton says. Calibrating against that put the
## mount 88.6 degrees out and the measured aim sweep read `aim + 88.6` all the
## way up to the asin singularity. So the body's transform is COMPUTED from the
## bone instead, with the identity `PhysicalBone3D` itself uses:
##
##     pb.global = skel.global * bone_global_pose * body_offset
func _calibrate_hand() -> void:
	var fore := limb("lower_arm_r")
	var idx: int = int(_bidx.get("lower_arm_r", -1))
	if hand == null or fore == null or idx < 0:
		return
	var saved := _aim_pitch
	_aim_pitch = 0.0
	_apply_pose(1.0 / 60.0)
	var pb_g := skeleton.global_transform * skeleton.get_bone_global_pose(idx) \
			* fore.body_offset
	hand.transform = Transform3D(
			pb_g.basis.orthonormalized().inverse() * global_basis.orthonormalized(),
			hand.position)
	_aim_pitch = saved
	_apply_pose(1.0 / 60.0)


## WHERE A BONE'S OWN SEGMENT IS, in SKELETON space, computed off the skeleton's
## pose cache rather than off the `PhysicalBone3D` node — which, before a physics
## frame has run, is still sitting in the bind pose whatever the bones say. This
## is the same identity `_calibrate_hand()` uses:
##
##     body_pose = bone_global_pose * body_offset,  and the segment runs +-Y of it
##
## `t` is 0 at the joint end and 1 at the far end, so `_seg("lower_arm_l", 1.0)`
## is the left wrist.
func _seg(bone_name: String, t: float) -> Vector3:
	var b := limb(bone_name)
	var idx: int = int(_bidx.get(bone_name, -1))
	if b == null or idx < 0:
		return Vector3.ZERO
	var half: float = float(_half.get(bone_name, 0.13))
	var body := skeleton.get_bone_global_pose(idx) * b.body_offset
	return body.origin + body.basis.y.normalized() * (half * (2.0 * t - 1.0))


## WHERE THE OFF HAND SHOULD BE, in skeleton space. Not a fixed point on the
## tool: the nearest point ON THE TOOL'S AXIS to the left shoulder, clamped to
## the tool's own length. That is where a person's off hand goes — as far forward
## as is comfortable and no further — and it means the target moves correctly
## when the aim swings the tool up or down.
func _foregrip() -> Vector3:
	var idx: int = int(_bidx.get("lower_arm_r", -1))
	var fore := limb("lower_arm_r")
	if idx < 0 or fore == null or hand == null:
		return Vector3.ZERO
	var mount := skeleton.get_bone_global_pose(idx) * fore.body_offset * hand.transform
	var a := mount.origin
	var b := mount * Vector3(0.0, 0.0, -TOOL_LENGTH)
	var sh := _seg("upper_arm_l", 0.0)
	var d := b - a
	var t := clampf((sh - a).dot(d) / maxf(d.length_squared(), 1e-6), 0.0, 1.0)
	return a + d * t


## IS A CANDIDATE POSE ANATOMICALLY SANE? The solver minimises a distance, and a
## distance on its own will happily bury the whole arm inside the chest to shave
## a centimetre off it — measured, and photographed: the first solve chose 48
## degrees across the body and the left arm disappeared into the torso. So the
## search rejects any pose whose wrist is not out in FRONT of the chest.
func _arm_pose_sane() -> bool:
	var wrist := _seg("lower_arm_l", 1.0)
	var chest := _seg("torso", 0.5)
	if (wrist - chest).dot(_sk_fwd) < ARM_MIN_FORWARD:
		return false
	return _arm_torso_gap() > 0.0


## AND THE FOREARM MUST NOT BE INSIDE THE RIBS, which "the wrist is out in front"
## does not cover: an arm reaching ACROSS the body can put its wrist a clear
## 0.25 m in front of the chest with its ELBOW buried in it.
##
## THAT IS NOT COSMETIC, IT IS THE RAGDOLL HANDOVER. The limbs get their collision
## layers back the frame `go_limp()` runs, and adjacent bones are joint-excluded
## from each other but a FOREARM AND A TORSO ARE TWO BONES APART — so a forearm
## posed inside the chest is a deep overlap the solver's first job is to throw
## out. Measured on the pose this replaced: the off elbow's socket separated
## **0.3536 m** through the fall against `player_anim`'s 0.12 m bar, while a
## plain ragdoll thrown the same way read 0.0244.
##
## Positive is daylight. The torso is a BOX in the sidecar (0.34 x 0.35 x 0.22),
## so the test is a box test in the torso body's own frame, inflated by the
## forearm capsule's radius.
func _arm_torso_gap() -> float:
	var idx: int = int(_bidx.get("torso", -1))
	var tb := limb("torso")
	if idx < 0 or tb == null:
		return 1.0
	var inv := (skeleton.get_bone_global_pose(idx) * tb.body_offset).affine_inverse()
	var half := _torso_half + Vector3.ONE * _fore_r
	var worst := 1e9
	for i in 5:
		var p: Vector3 = inv * _seg("lower_arm_l", float(i) / 4.0)
		# Distance to the box: positive outside, negative inside. Only the
		# outside branch has to be exact - inside, the deepest axis will do.
		var d := Vector3(absf(p.x) - half.x, absf(p.y) - half.y, absf(p.z) - half.z)
		var g := 0.0
		if d.x > 0.0 or d.y > 0.0 or d.z > 0.0:
			g = Vector3(maxf(d.x, 0.0), maxf(d.y, 0.0), maxf(d.z, 0.0)).length()
		else:
			g = maxf(maxf(d.x, d.y), d.z)
		worst = minf(worst, g)
	return worst


## WHICH WAY IS "IN"? A `side` rotation is about the character's forward axis, and
## whether a positive angle abducts or adducts a given arm depends on the sign of
## the cross product, i.e. on which side of the body the bone is — a fact about
## the rig, not a thing to type in. So it is measured: pose the arm at +6 degrees
## and see whether the wrist moved toward the centreline or away from it.
func _measure_arm_signs() -> void:
	var saved := _aim_pitch
	_aim_pitch = 0.0
	_arm_r_sign = 1.0
	_apply_pose(1.0 / 60.0)
	var out := absf(_seg("lower_arm_r", 1.0).x)
	_arm_r_sign = -1.0
	_apply_pose(1.0 / 60.0)
	var flipped := absf(_seg("lower_arm_r", 1.0).x)
	if out < flipped:
		_arm_r_sign = 1.0
	_aim_pitch = saved


## THE OFF HAND, SOLVED. Two angles — how far the left shoulder swings across the
## body and how far the elbow folds — searched on a coarse grid for the pair that
## puts the left wrist closest to the tool's fore-grip, then refined once. It runs
## ONCE, at build, on a rig posed at zero aim pitch; the geometry is stated in the
## shoulder's own frame, so the answer holds as the whole arm swings with the aim.
const SOLVE_SIDE_MAX := 42.0
const SOLVE_ELBOW_MIN := 18.0
const SOLVE_ELBOW_MAX := 126.0
const SOLVE_LIFT_MAX := 24.0
## The tool's own length, grip heel to emitter ring — the segment the off hand
## may sit anywhere along. (`GripBeam`'s model is 0.63 m; a shorter device simply
## puts the off hand nearer the fist.)
const TOOL_LENGTH := 0.55
## How far in front of the chest the off hand's wrist has to stay. See
## `_arm_pose_sane()`.
const ARM_MIN_FORWARD := 0.22
## Wrist-to-tool distance at which the hand is ON the device: the fist extends
## `HAND_PAST_WRIST` past the wrist, so anything inside this is a grip and the
## extra reach a straighter arm would buy is worth nothing.
const GRIP_OK := 0.055

# ------------------------------------------------- THE TWO-HANDED HOLD ------
## §5 CALLS THE GRIP BEAM "A CHUNKY TWO-HANDED EMITTER" AND THE OFF HAND COULD
## NOT REACH IT. Measured off this rig's own sidecar rather than argued: the
## shoulders are **0.390 m** apart, an arm (upper + fore) is **0.540 m**, and the
## right fist — which is where the tool's grip is, by construction — sat
## **0.705 m** from the LEFT shoulder. There is no pose of a 0.540 m arm that
## reaches 0.705 m, so no amount of searching flexion, abduction and elbow could
## ever have closed it; the best the arm-only solve managed was 0.203 m, which is
## a hand held out near the tool rather than a hand ON it.
##
## SO THE TOOL IS BROUGHT TO THE HANDS INSTEAD OF THE HAND TO THE TOOL, which is
## what the animation wave's own handoff said it would take. Three things move
## the fist, a fourth decides which of them is worth spending, and every one is
## chosen by the search below rather than typed:
##
##  1. A SPINE TWIST. The rig has no clavicle, so the only shoulder-girdle
##     freedom available is the torso bone. Twisting it swings the OFF shoulder
##     forward and the tool shoulder back — 0.195 m of half-span each way — and
##     that is the single biggest term. The HEAD takes the same twist straight
##     back off, so the character still looks where it aims.
##  2. THE RIGHT ARM COMES IN ACROSS THE BODY. That rotation is about the body's
##     FORWARD axis, so it barely yaws the tool at all — it rolls it, and the
##     roll is absorbed for free (see 4).
##  3. THE 90 DEGREES OF SHOULDER + ELBOW ARE RE-SPLIT. The SUM is what points
##     the tool (`torso + shoulder + elbow - 90 = aim pitch`), so moving degrees
##     from the shoulder to the elbow leaves the aim arithmetic untouched and
##     only folds the fist back towards the chest.
##  4. AND THE MOUNT IS RE-CALIBRATED ONTO WHATEVER POSE WON. `_calibrate_hand()`
##     orients the mount to the BODY's own frame at zero aim pitch, so the tool
##     points along the body's forward with the body's up EXACTLY, whatever the
##     arm had to do to get there. That is why (1)-(3) cost nothing in aim.
##
##  5. AND THE CAMERA HAS TO BE ABLE TO SEE THE DEVICE. Every one of (1)-(3)
##     drags the tool towards the sternum and the third-person camera is over
##     the OTHER shoulder, so the first version won its grip by hiding the tool
##     behind the torso — `camera_views` measured the Grip Beam fall from 2,171
##     to 958 drawn pixels. `_tool_clearance()` is therefore part of the
##     objective and outranks effort by an order of magnitude; with it in, the
##     search spends an 18 degree spine twist it had otherwise declined and the
##     tool comes back to 1,904 px.
##
## The search is 504 candidates, each posed for real, and it runs ONCE at build.
## The objective is the reach DEFICIT — how far the nearest point on the tool is
## beyond what the off arm can actually cover — until that CLOSES, and then what
## the camera can see of the device, with effort as the tie-break. A hard gate on
## the aim identity holds at -80 / 0 / +80 degrees throughout, so this cannot buy
## a grip with the thing the arms were animated for in the first place.
const SOLVE_TWISTS := [0.0, 6.0, 12.0, 18.0, 24.0, -6.0, -12.0, -18.0, -24.0]
const SOLVE_INS := [0.0, 6.0, 12.0, 18.0, 24.0, 30.0, 36.0]
const SOLVE_SPLITS := [0.0, 6.0, 12.0, 18.0, 24.0, 30.0, 36.0, 42.0]
## How much of the arm's straight-line length counts as reachable, and how far
## past it still counts as a grip.
##
## THE PLATEAU IS THE POINT. Without one the search has no reason to stop: the
## objective is a distance, distances always get smaller with more contortion,
## and the first version duly picked the most extreme cell in the grid (36 deg of
## arm-in, 18 deg of split, both at their clamps) for the last two millimetres —
## and paid for it in `player_anim` B, where folding the elbow shortens the
## radius the wrist swings on and the forearm's walk travel fell from 0.1244 to
## 0.1135 m against a 0.12 m bar. So anything that gets the tool within
## GRIP_SLACK of the off arm's reach counts as CLOSED, and among the poses that
## close it the MILDEST wins. 0.02 m is under half the 0.055 m the fist itself
## extends past the wrist, so a wrist that close has the hand on the device.
const REACH_SAFE := 1.0
const GRIP_SLACK := 0.02
## The tool must still track the aim this well at the extremes, or the candidate
## is thrown away however well it reaches. `player_anim` holds the shipped pose
## to 12 degrees over nine pitches; this is the build-time gate under it.
const AIM_TOL_BUILD := 10.0


func _solve_hold() -> void:
	_measure_arm_reach()
	var saved := _aim_pitch
	var best_cost := 1e9
	var best := Vector3(_hold_twist, _hold_in_r, _hold_split)
	var best_deficit := -1.0
	for tw in SOLVE_TWISTS:
		for inr in SOLVE_INS:
			for sp in SOLVE_SPLITS:
				_hold_twist = float(tw)
				_hold_in_r = float(inr)
				_hold_split = float(sp)
				# The mount has to be re-solved for every candidate, because the
				# roll and yaw it absorbs are the candidate's own.
				_calibrate_hand()
				if not _hold_pose_sane():
					continue
				if _tool_aim_error() > AIM_TOL_BUILD:
					continue
				var deficit := _hold_reach_deficit()
				# Effort, so that among the poses that DO close it, the mildest
				# wins rather than the most contorted one in the grid.
				var effort := absf(float(tw)) * 0.010 + float(inr) * 0.006 \
						+ float(sp) * 0.004
				# AND THE CAMERA HAS TO BE ABLE TO SEE THE THING. Every lever
				# that brings the tool within reach also brings it TOWARDS the
				# body, and the third-person camera is over the far shoulder
				# looking through exactly that gap: measured, the first pose that
				# closed the grip took the Grip Beam from 2,171 to 958 drawn
				# pixels in `camera_views`, which is most of what the animation
				# wave landed. So clearance is part of the objective and it
				# outranks effort by an order of magnitude.
				var clear := _tool_clearance()
				var cost := effort - clear * 2.0 + _hold_extreme_penalty()
				if deficit > GRIP_SLACK:
					cost += deficit * 100.0
				if cost < best_cost:
					best_cost = cost
					best_deficit = deficit
					best = Vector3(float(tw), float(inr), float(sp))
	_hold_twist = best.x
	_hold_in_r = best.y
	_hold_split = best.z
	_hold_deficit = best_deficit
	_calibrate_hand()
	_hold_clearance = _tool_clearance()
	_aim_pitch = saved
	_apply_pose(1.0 / 60.0)


## How far the nearest point on the tool is BEYOND the off arm's reach, in
## metres. Zero means a grip is geometrically available and it is then the left
## arm solve's job to find it.
func _hold_reach_deficit() -> float:
	_aim_pitch = 0.0
	_apply_pose(1.0 / 60.0)
	var sh := _seg("upper_arm_l", 0.0)
	return maxf(0.0, sh.distance_to(_foregrip()) - left_arm_reach() * REACH_SAFE)


## Straight-line reach of the off arm: shoulder JOINT to WRIST with the elbow
## straight, POSED and measured rather than added up out of the sidecar. Summing
## the two capsule heights is the obvious thing and it is wrong by the joint
## spacing at the elbow and by how far the fore capsule runs past the wrist — it
## reads 0.540 m where the arm really covers more, which is enough to make a
## reachable target look unreachable and stop the search early.
func left_arm_reach() -> float:
	return _arm_reach_l


func _measure_arm_reach() -> void:
	var saved := _aim_pitch
	var s_side := _arm_l_side
	var s_elbow := _arm_l_elbow
	var s_lift := _arm_l_lift
	_aim_pitch = 0.0
	_arm_l_side = 0.0
	_arm_l_elbow = 0.0
	_arm_l_lift = 0.0
	_apply_pose(1.0 / 60.0)
	_arm_reach_l = _seg("upper_arm_l", 0.0).distance_to(_seg("lower_arm_l", 1.0))
	_arm_l_side = s_side
	_arm_l_elbow = s_elbow
	_arm_l_lift = s_lift
	_aim_pitch = saved
	_apply_pose(1.0 / 60.0)


## Is the TOOL hand out in front of the chest? `_arm_pose_sane()` asks this of
## the off hand; a hold pose can just as easily bury the tool arm in the ribs to
## win a centimetre, and a device held inside your own chest is not a hold.
func _hold_pose_sane() -> bool:
	_aim_pitch = 0.0
	_apply_pose(1.0 / 60.0)
	var chest := _seg("torso", 0.5)
	return (_fist_pose().origin - chest).dot(_sk_fwd) >= ARM_MIN_FORWARD


## The tool mount, in SKELETON space, computed off the pose cache — the identity
## `PhysicalBone3D` itself uses, because at build time no physics frame has run
## and the bodies are all still in the bind pose. See `_calibrate_hand()`.
func _fist_pose() -> Transform3D:
	var idx: int = int(_bidx.get("lower_arm_r", -1))
	var fore := limb("lower_arm_r")
	if idx < 0 or fore == null or hand == null:
		return Transform3D.IDENTITY
	return skeleton.get_bone_global_pose(idx) * fore.body_offset * hand.transform


## Worst error between where the tool points and where the aim points, over the
## range, in degrees. atan2 rather than asin: asin saturates at +-90 and would
## hide a fold-over instead of reporting one.
func _tool_aim_error() -> float:
	var worst := 0.0
	for want in [-80.0, 0.0, 80.0]:
		_aim_pitch = deg_to_rad(float(want))
		_apply_pose(1.0 / 60.0)
		var f := (-(skeleton.global_transform.basis * _fist_pose().basis).z).normalized()
		var have := rad_to_deg(atan2(f.y, Vector2(f.x, f.z).length()))
		worst = maxf(worst, absf(have - float(want)))
	return worst


## HOW MUCH OF THE TOOL THE THIRD-PERSON CAMERA CAN SEE, as a fraction of five
## points spread along the device: a sightline from where `Player`'s camera
## actually sits to each point either clears the player's own capsule or it does
## not. The same subject and the same 0.35 m radius `grip_third_carry` measures a
## carried prop against, computed analytically because at build time the limbs
## have no colliders and no physics frame has run.
##
## THIS IS THE COUNTERWEIGHT TO THE REACH. Every lever that gets the tool within
## the off arm's reach also drags it in front of the sternum, and the camera is
## over the OTHER shoulder — so without this term the search happily wins a grip
## by hiding the device behind the torso, which is the complaint the animation
## wave closed ("in third person I also don't see the weapons").
func _tool_clearance() -> float:
	var mount := _fist_pose()
	var cam := _seg("head", 1.0) \
			+ _sk_right * Player.TP_SHOULDER.x \
			+ _sk_up * Player.TP_SHOULDER.y \
			- _sk_fwd * Player.TP_ARM
	var pel := _seg("pelvis", 0.5)
	var a0 := pel - _sk_up * 0.9
	var a1 := pel + _sk_up * 0.9
	var clear := 0
	for i in 5:
		var p: Vector3 = mount * Vector3(0.0, 0.0, -TOOL_LENGTH * float(i) / 4.0)
		if _seg_dist(cam, p, a0, a1) > Player.CAPSULE_RADIUS:
			clear += 1
	return float(clear) / 5.0


## Closest approach between a sightline and the body's own axis. The SIGHTLINE is
## sampled (33 points, ~0.12 m apart over a 4 m arm) and the axis is solved
## exactly, which is accurate to well under the 0.35 m radius being compared
## against without needing the closed form's four degenerate cases.
static func _seg_dist(p0: Vector3, p1: Vector3, q0: Vector3, q1: Vector3) -> float:
	var d := q1 - q0
	var len2 := maxf(d.length_squared(), 1e-9)
	var best := 1e9
	for i in 33:
		var a: Vector3 = p0.lerp(p1, float(i) / 32.0)
		var t := clampf((a - q0).dot(d) / len2, 0.0, 1.0)
		best = minf(best, a.distance_squared_to(q0 + d * t))
	return sqrt(best)


## AND THE ARM MUST NOT END UP BEHIND YOU WHEN YOU AIM DOWN. Moving degrees off
## the shoulder onto the elbow is free in the aim arithmetic (the SUM is what
## points the tool) but not free in the pose: at -80 degrees of aim the shoulder
## flexion is `HOLD_SHOULDER - split - 64`, so a large split swings the whole
## upper arm behind the torso and the character reads as carrying the device
## under his own armpit. `_arm_pose_sane()` and `_hold_pose_sane()` both judge the
## rest pose and cannot see it, so it is a cost rather than a gate — a gate that
## rejected every candidate would leave the solve silently at the flat pose.
const ARM_MIN_BACK := -0.02

func _hold_extreme_penalty() -> float:
	var saved := _aim_pitch
	_aim_pitch = deg_to_rad(-80.0)
	_apply_pose(1.0 / 60.0)
	var fwd := (_fist_pose().origin - _seg("torso", 0.5)).dot(_sk_fwd)
	_aim_pitch = saved
	return maxf(0.0, ARM_MIN_BACK - fwd) * 20.0


## What the hold solve chose: twist, arm-in, split — in degrees. A scenario
## asserts it rather than trusting it.
func hold_solution() -> Vector3:
	return Vector3(_hold_twist, _hold_in_r, _hold_split)


## What the hold pose it replaced could reach. Re-measured on demand with the
## twist, arm-in and split all zeroed, so the improvement is a RATIO taken in the
## same launch rather than a remembered sentence. Restores the solved pose.
func off_hand_flat() -> Dictionary:
	var tw := _hold_twist
	var inr := _hold_in_r
	var sp := _hold_split
	_hold_twist = 0.0
	_hold_in_r = HOLD_ARM_IN_R
	_hold_split = 0.0
	_calibrate_hand()
	_apply_pose(1.0 / 60.0)
	var out := {
		"error": off_hand_error(),
		"to_foregrip": _seg("upper_arm_l", 0.0).distance_to(_foregrip()),
	}
	_hold_twist = tw
	_hold_in_r = inr
	_hold_split = sp
	_calibrate_hand()
	_apply_pose(1.0 / 60.0)
	return out


func _solve_left_arm() -> void:
	var saved := _aim_pitch
	_aim_pitch = 0.0
	var best := 1e9
	var best_s := 0.0
	var best_e := AIM_ELBOW
	var best_l := 0.0
	for si in range(-7, 8):
		for ei in range(0, 19):
			for li in range(-3, 4):
				_arm_l_side = float(si) * 6.0
				_arm_l_elbow = SOLVE_ELBOW_MIN + float(ei) * 6.0
				_arm_l_lift = float(li) * 6.0
				if absf(_arm_l_side) > SOLVE_SIDE_MAX \
						or _arm_l_elbow > SOLVE_ELBOW_MAX \
						or absf(_arm_l_lift) > SOLVE_LIFT_MAX:
					continue
				_apply_pose(1.0 / 60.0)
				if not _arm_pose_sane():
					continue
				var d := _seg("lower_arm_l", 1.0).distance_to(_foregrip())
				if d < best:
					best = d
					best_s = _arm_l_side
					best_e = _arm_l_elbow
					best_l = _arm_l_lift
	# AND AMONG THE POSES THAT ACTUALLY GRIP, THE MOST BENT ELBOW WINS.
	# Minimising a distance alone always chooses the STRAIGHTEST arm, because a
	# straight arm reaches furthest — and a straight limb chain is the one that
	# takes a landing straight through its socket. Measured: the straightest
	# solve (18 deg of elbow) separated the off elbow 0.1755 m through the
	# ragdoll handover against `player_anim`'s 0.12 m bar. The fist extends
	# 0.055 m past the wrist, so anything inside GRIP_OK has the hand on the
	# device and the extra reach is worth nothing; the bend is worth something.
	if best <= GRIP_OK:
		var bent := best_e
		var bent_s := best_s
		var bent_l := best_l
		for si in range(-7, 8):
			for ei in range(0, 19):
				for li in range(-3, 4):
					_arm_l_side = float(si) * 6.0
					_arm_l_elbow = SOLVE_ELBOW_MIN + float(ei) * 6.0
					_arm_l_lift = float(li) * 6.0
					if _arm_l_elbow <= bent or absf(_arm_l_side) > SOLVE_SIDE_MAX \
							or _arm_l_elbow > SOLVE_ELBOW_MAX \
							or absf(_arm_l_lift) > SOLVE_LIFT_MAX:
						continue
					_apply_pose(1.0 / 60.0)
					if not _arm_pose_sane():
						continue
					if _seg("lower_arm_l", 1.0).distance_to(_foregrip()) > GRIP_OK:
						continue
					bent = _arm_l_elbow
					bent_s = _arm_l_side
					bent_l = _arm_l_lift
		best_e = bent
		best_s = bent_s
		best_l = bent_l

	if best > 1e8:
		# Nothing cleared the ribs. Rather than silently keep the neutral arm,
		# fall back to the old test and record that it happened.
		_arm_relaxed = true
		for si in range(-7, 8):
			for ei in range(0, 19):
				for li in range(-3, 4):
					_arm_l_side = float(si) * 6.0
					_arm_l_elbow = SOLVE_ELBOW_MIN + float(ei) * 6.0
					_arm_l_lift = float(li) * 6.0
					if absf(_arm_l_side) > SOLVE_SIDE_MAX \
							or _arm_l_elbow > SOLVE_ELBOW_MAX \
							or absf(_arm_l_lift) > SOLVE_LIFT_MAX:
						continue
					_apply_pose(1.0 / 60.0)
					var wrist := _seg("lower_arm_l", 1.0)
					if (wrist - _seg("torso", 0.5)).dot(_sk_fwd) < ARM_MIN_FORWARD:
						continue
					var d2 := wrist.distance_to(_foregrip())
					if d2 < best:
						best = d2
						best_s = _arm_l_side
						best_e = _arm_l_elbow
						best_l = _arm_l_lift
	_arm_l_side = best_s
	_arm_l_elbow = best_e
	_arm_l_lift = best_l
	_aim_pitch = saved
	_apply_pose(1.0 / 60.0)


## How close the off hand gets to the tool, in metres — what the solver achieved.
## A scenario asserts it rather than trusting it.
func off_hand_error() -> float:
	return _seg("lower_arm_l", 1.0).distance_to(_foregrip())


## THE OFF HAND'S GEOMETRY, in the skeleton's own frame. Everything a scenario
## needs to say WHY the reach does or does not close, rather than only how far
## short it fell: how far apart the shoulders are, how long the arm actually is,
## and how far the fist and the fore-grip are from the off shoulder. All of it is
## read off the rig's own sidecar and pose cache, so it moves if the rig does.
func off_hand_geometry() -> Dictionary:
	var sh_l := _seg("upper_arm_l", 0.0)
	var sh_r := _seg("upper_arm_r", 0.0)
	var wrist := _seg("lower_arm_l", 1.0)
	var grip := _foregrip()
	var fist := Vector3.ZERO
	var idx: int = int(_bidx.get("lower_arm_r", -1))
	var fore := limb("lower_arm_r")
	if idx >= 0 and fore != null and hand != null:
		fist = (skeleton.get_bone_global_pose(idx) * fore.body_offset
				* hand.transform).origin
	var upper: float = float(_half.get("upper_arm_l", 0.13)) * 2.0
	var lower: float = float(_half.get("lower_arm_l", 0.13)) * 2.0
	return {
		"shoulder_l": sh_l, "shoulder_r": sh_r, "wrist_l": wrist,
		"foregrip": grip, "fist_r": fist,
		"shoulder_gap": sh_l.distance_to(sh_r),
		"arm_reach": upper + lower,
		"to_foregrip": sh_l.distance_to(grip),
		"to_fist": sh_l.distance_to(fist),
		"error": wrist.distance_to(grip),
		"reach": _arm_reach_l,
		"deficit": _hold_deficit,
		"clearance": _hold_clearance,
		"torso_gap": _arm_torso_gap(),
		"relaxed": _arm_relaxed,
		"hold": Vector3(_hold_twist, _hold_in_r, _hold_split),
	}


func left_arm_solution() -> Vector3:
	return Vector3(_arm_l_side, _arm_l_elbow, _arm_l_lift)


## THE SAME MEASUREMENT WITH THE OFF ARM LEFT NEUTRAL — a plain mirror of the
## right arm, reaching for nothing. That is the pose this solve exists to
## improve on, so a scenario asks for both and the improvement is a ratio rather
## than a claim. The solved pose is restored before returning.
func off_hand_error_neutral() -> float:
	var sv := _arm_l_side
	var ev := _arm_l_elbow
	var lv := _arm_l_lift
	_arm_l_side = 0.0
	_arm_l_elbow = AIM_ELBOW
	_arm_l_lift = 0.0
	_apply_pose(1.0 / 60.0)
	var d := off_hand_error()
	_arm_l_side = sv
	_arm_l_elbow = ev
	_arm_l_lift = lv
	_apply_pose(1.0 / 60.0)
	return d


## Every limb's collision layer and mask. OFF while the avatar is an animation
## (see the header, point 3); ON the moment the solver owns the bodies.
##
## AND EVERY LIMB IS EXCLUDED FROM THE PLAYER'S OWN CAPSULE, which is not a
## nicety. The player's collider is a 1.80 m capsule standing exactly where this
## rig is, so the frame the limbs get their layers back, eleven bodies are all
## deeply inside an immovable one — and the solver's answer to that is to throw
## them out of it. Measured without the exception: the sockets came 0.891 m
## apart, a hip ended 150.6 degrees past its authored limit, and the get-up that
## followed moved a limb 6.5 m in one frame.
func _set_limb_collision(on: bool) -> void:
	for b in limbs():
		if not is_instance_valid(b):
			continue
		b.collision_layer = 1 if on else 0
		b.collision_mask = 1 if on else 0
		if host != null and is_instance_valid(host):
			if on:
				b.add_collision_exception_with(host)
			else:
				b.remove_collision_exception_with(host)


func _collect_meshes(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		_collect_meshes(c, out)


## Shown in third person, hidden in first — the same rule (and the same reason)
## `player.gd` applied to the blockout: the camera sits at EYE_HEIGHT 1.70, i.e.
## inside this head, and `shadow_contact.gd` / `palette_audit.gd` are calibrated
## against a yard with no player shadow in it.
## ONLY THE SKINNED MESH CASTS. `Ragdoll._add_limb()` hangs a `state` shell on
## every limb for hard rule 6 — an additive pass that adds zero until the Grip
## Beam drops a tint on it — and those shells are the collision capsules plus a
## 24 mm margin, not the character. Turning shadow casting on for them would put
## eleven fat capsules' worth of shadow under a figure that already has one.
## They follow the visibility so a tinted limb cannot show through in first
## person; the shadow stays where `Ragdoll` put it, off.
func set_shown(on: bool) -> void:
	if on == _shown:
		return
	_shown = on
	for m in _meshes:
		m.visible = on
		if m == mesh_instance:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on \
					else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func is_shown() -> bool:
	return _shown


func _host_pos() -> Vector3:
	return host.global_position if host != null and is_instance_valid(host) \
			else global_position


# =====================================================================
#  per frame
# =====================================================================
func _physics_process(delta: float) -> void:
	if _bones.is_empty() or skeleton == null:
		return
	match _state:
		ST_LIMP:
			super._physics_process(delta)
		ST_GETUP:
			_run_getup(delta)
		_:
			# SITTING DOWN IS NOT WALKING. `EntityChair` seats the player by
			# suspending `Player._physics_process` and copying the seat's
			# transform onto it every frame — so a body measuring displacement
			# would see a shoved or welded chair carrying it across the plaza and
			# start taking steps, and `is_on_floor()` on a suspended controller
			# reads false, which is the FALL pose. Neither is a thing a seated
			# person does. Held at idle instead; the arms still follow the aim,
			# because looking around is the one thing the chair leaves you.
			if host != null and is_instance_valid(host) \
					and not host.is_physics_processing():
				_speed = 0.0
				_fwd = 0.0
				_side = 0.0
				_air = 0.0
				_land_t = 0.0
				_state = ST_IDLE
				_have_prev = false
				if host.has_method("aim_dir"):
					var d: Vector3 = host.aim_dir()
					_aim_pitch = asin(clampf(d.y, -1.0, 1.0))
				_apply_pose(delta)
				_track_limbs(delta)
				return
			_measure(delta)
			_apply_pose(delta)
			_track_limbs(delta)


## WHAT THE PLAYER IS ACTUALLY DOING, measured — never read off the input map.
##
## The speed is differentiated from the HOST's own world position (not this
## node's: this node bobs, and a bob differentiated back into the gait that
## produced it is a feedback loop) and then the PLATFORM's velocity is taken off
## it. That difference is what separates "moving" from "moving relative to the
## ground you are standing on": standing still on your own driving cart is
## standing still, being shoved across the plaza by a crate is walking, and the
## legs say so in both cases.
func _measure(delta: float) -> void:
	var dt := maxf(delta, 1.0 / 240.0)
	var pos := _host_pos()
	if _have_prev:
		_vel = (pos - _prev_pos) / dt
	else:
		_vel = Vector3.ZERO
		_have_prev = true
	_prev_pos = pos

	var ground := _vel
	if host != null and is_instance_valid(host):
		ground -= host.get_platform_velocity()
	ground.y = 0.0
	_speed = ground.length()

	var b := global_basis
	_fwd = ground.dot(-b.z)
	_side = ground.dot(b.x)

	var on_floor := host != null and is_instance_valid(host) and host.is_on_floor()
	var rising := _vel.y > 0.6

	# THE AIR STATE IS BLENDED, NOT SWITCHED. A single-frame loss of floor
	# contact walking over the plaza's expansion joints would otherwise flick the
	# figure into a jump pose every few steps.
	_air = move_toward(_air, 0.0 if on_floor else 1.0, AIR_BLEND * delta)

	if not on_floor:
		_fall_speed = maxf(_fall_speed, -_vel.y)
	if on_floor and not _was_on_floor:
		# ARRIVAL. The dip is sized by the speed the fall actually reached, so
		# stepping off a curb is a flexed knee and a nine-metre drop is a crouch.
		_land_amount = clampf(_fall_speed / LAND_REF_SPEED, 0.0, 1.0)
		if _land_amount > 0.04:
			_land_t = LAND_TIME
		_fall_speed = 0.0
	_was_on_floor = on_floor
	_land_t = maxf(_land_t - delta, 0.0)

	# The yaw rate, for the bank into a turn. Differentiated off this node's own
	# world yaw, which is the player's: the avatar is a child of the Player and
	# yaws with it (and, like the blockout, does NOT pitch with the aim — a body
	# that pitched would fold in half every time you looked at your feet).
	var yaw := global_rotation.y
	var rate := wrapf(yaw - _prev_yaw, -PI, PI) / dt
	_prev_yaw = yaw
	_turn = lerpf(_turn, clampf(rate, -6.0, 6.0), clampf(6.0 * dt, 0.0, 1.0))

	if host != null and is_instance_valid(host) and host.has_method("aim_dir"):
		var d: Vector3 = host.aim_dir()
		_aim_pitch = asin(clampf(d.y, -1.0, 1.0))

	# THE CYCLE IS DRIVEN BY DISTANCE. One stride is `stride_length()` metres
	# whatever the speed, so a planted foot stays planted. In the air it ticks
	# over slowly on a clock instead — there is no ground to measure against.
	if _air >= 0.5:
		_cycle = fposmod(_cycle + delta * 0.35, 1.0)
	elif _speed > MOVE_FLOOR:
		_cycle = fposmod(_cycle + (_speed * dt) / stride_length(), 1.0)

	_state = _classify(on_floor, rising)


func _classify(on_floor: bool, rising: bool) -> int:
	if not on_floor:
		return ST_JUMP if rising else ST_FALL
	if _land_t > 0.0 and _speed < 1.5:
		return ST_LAND
	if _speed <= MOVE_FLOOR:
		return ST_IDLE
	return ST_SPRINT if _speed >= sprint_threshold() else ST_WALK


func sprint_threshold() -> float:
	return walk_speed + (sprint_speed - walk_speed) * SPRINT_AT


## How long one stride is, in metres: `4 L sin A`, where L is the rig's own leg
## and A is the resultant swing amplitude this frame. See the block at the top.
func stride_length() -> float:
	return maxf(STRIDE_MIN, 4.0 * _leg_length * sin(deg_to_rad(swing_amplitude()))) \
			* STRIDE_GAIN


## The peak hip excursion this frame, in degrees, as the magnitude of the swing
## VECTOR — forward component along the flexion axis, lateral along abduction.
func swing_amplitude() -> float:
	var unit := maxf(_speed, 0.001)
	var sprint_mix := clampf((_speed - sprint_threshold()) / 2.2, 0.0, 1.0)
	var swing := lerpf(HIP_SWING, HIP_SWING_SPRINT, sprint_mix)
	return Vector2(swing * (_fwd / unit), HIP_ABDUCT * (_side / unit)).length()


## Hip to ankle, out of the sidecar's own capsule heights. Nothing here is typed.
func _measure_leg() -> void:
	var total := 0.0
	for entry in (Ragdoll.meta().get("bodies", []) as Array):
		var d: Dictionary = entry
		var n := String(d.get("bone", ""))
		_half[n] = float(d.get("height", 0.26)) * 0.5
		if n == "upper_leg_r" or n == "lower_leg_r":
			total += float(d.get("height", 0.0))
	if total > 0.2:
		_leg_length = total


func leg_length() -> float:
	return _leg_length


# =====================================================================
#  the pose
# =====================================================================
## Everything below writes FLEXION / SIDE / TWIST in degrees about the
## character's own three axes and lets `_bone()` re-express them in whichever
## frame Blender happened to leave the bone in. Nothing here knows about bone
## roll, and the same three axes drive all eleven bones.
func _apply_pose(delta: float) -> void:
	var ground := 1.0 - _air
	var p := _cycle * TAU
	var moving := clampf((_speed - MOVE_FLOOR) / 1.2, 0.0, 1.0) * ground
	var sprint_mix := clampf((_speed - sprint_threshold()) / 2.2, 0.0, 1.0)
	var swing := lerpf(HIP_SWING, HIP_SWING_SPRINT, sprint_mix)
	var bend := lerpf(KNEE_BEND, KNEE_BEND_SPRINT, sprint_mix)

	# ---- the legs ---------------------------------------------------------
	# THE DIRECTION OF TRAVEL IS THE AMPLITUDE, and that is the whole answer to
	# "strafing must not read as a forward walk played sideways". The swing is a
	# VECTOR: its forward component drives the hip's FLEXION and its lateral one
	# the hip's ABDUCTION, each scaled by the player's own signed speed along
	# that axis. Walk backwards and the flexion amplitude goes negative, so the
	# legs reach behind and pull instead of reaching ahead and braking; sidestep
	# and they swing across the body; go diagonally and you get both, in the
	# right ratio, with no blend tree and no extra clips.
	var unit := maxf(_speed, 0.001)
	var a_fwd := swing * (_fwd / unit) * moving
	var a_side := HIP_ABDUCT * (_side / unit) * moving
	# Which leg leads. A pure sidestep has no forward component to take a sign
	# from, so the lateral one decides instead.
	var sgn := 1.0
	if absf(a_fwd) >= 1.0:
		sgn = signf(a_fwd)
	elif absf(a_side) >= 0.2:
		sgn = signf(a_side)

	var s_r := sin(p)
	var s_l := sin(p + PI)
	# The knee flexes on the way THROUGH — the leg has to shorten to clear the
	# ground — which is the half of a walk a pure sine on the hip always misses.
	# The swing-through is where the hip angle is changing fastest IN THE
	# DIRECTION OF TRAVEL, so the sign comes along too and a backwards walk
	# lifts its feet on the correct beat instead of scuffing them.
	var lift_r := maxf(0.0, sgn * cos(p + PI * 0.25))
	var lift_l := maxf(0.0, sgn * cos(p + PI * 1.25))

	var land_dip := 0.0
	if _land_t > 0.0:
		land_dip = LAND_MAX_DIP * _land_amount * (_land_t / LAND_TIME)
	var jump_mix := _air if _state == ST_JUMP else 0.0
	var fall_mix := _air if _state == ST_FALL else 0.0

	_bone("upper_leg_r", a_fwd * s_r + JUMP_HIP * jump_mix - FALL_REACH * fall_mix * 0.30,
			a_side * s_r, 0.0)
	_bone("upper_leg_l", a_fwd * s_l + JUMP_HIP * jump_mix - FALL_REACH * fall_mix * 0.30,
			a_side * s_l, 0.0)
	_bone("lower_leg_r",
			-(KNEE_STANCE + bend * lift_r * moving + land_dip + JUMP_TUCK * jump_mix
			+ 6.0 * fall_mix), 0.0, 0.0)
	_bone("lower_leg_l",
			-(KNEE_STANCE + bend * lift_l * moving + land_dip + JUMP_TUCK * jump_mix
			+ 6.0 * fall_mix), 0.0, 0.0)

	# ---- the spine, the head, and the aim ---------------------------------
	var pitch_deg := rad_to_deg(_aim_pitch)
	var lean := SPRINT_LEAN * sprint_mix + 2.0 * clampf(_fwd / 8.0, -1.0, 1.0)
	var bank := STRAFE_LEAN * clampf(_side / 5.0, -1.0, 1.0) \
			+ TURN_LEAN * clampf(_turn / 3.0, -1.0, 1.0)

	_bone("pelvis", -land_dip * 0.30, SWAY_DEG * sin(p) * moving + bank * 0.4, 0.0)
	# THE SPINE CARRIES A CONSTANT TWIST WHILE THE TOOL IS HELD, and the head
	# takes it straight back off again so you still look where you aim. That
	# twist is the shoulder-girdle freedom this rig has no clavicle for: it
	# swings the OFF shoulder forward, which is most of the reach the off hand
	# was missing. `_solve_hold()` chose how much.
	_bone("torso", AIM_TORSO * pitch_deg + lean - land_dip * 0.25, bank * 0.6,
			TORSO_TWIST * s_l * moving + _hold_twist)
	_bone("head", (AIM_HEAD - AIM_TORSO) * pitch_deg - lean * 0.8, 0.0,
			-TORSO_TWIST * 0.4 * s_l * moving - _hold_twist)

	# ---- the arms ---------------------------------------------------------
	# Both hands are on the tool (§5 calls the Grip Beam "a chunky two-handed
	# emitter"), so they do NOT counter-swing the way a free arm does — a figure
	# that swung its arms while carrying one would read as a person who has put
	# it down. What they do instead is RIDE the stride, so the tool rises and
	# falls with the body, and FOLLOW THE AIM, which is the thing that was asked
	# for and the thing that makes the beam legible from behind.
	var ride := ARM_RIDE * sin(p * 2.0) * moving
	var breath := 0.0
	if _state == ST_IDLE:
		_breath = fposmod(_breath + delta / IDLE_BREATH, 1.0)
		breath = sin(_breath * TAU) * IDLE_SWAY
	# `_hold_split` moves degrees from the shoulder to the elbow. The SUM is what
	# points the tool (see the identity at the top of this file), so the split
	# leaves the aim arithmetic exactly alone and only brings the fist in towards
	# the chest, where the other hand can get to it.
	var sh := HOLD_SHOULDER - _hold_split + AIM_SHOULDER * pitch_deg + ride + breath
	# A fall throws the arms up a little; a landing absorbs into them.
	sh += 10.0 * fall_mix - land_dip * 0.25
	_bone("upper_arm_r", sh, _hold_in_r * _arm_r_sign, 0.0)
	# THE LEFT ARM IS SOLVED, NOT POSED. Both hands are on one tool and the tool
	# is on the RIGHT forearm, so the left hand has to reach across to its
	# fore-grip — and which way a shoulder's abduction axis points, and how far
	# it has to go, are facts about the rig rather than opinions. `_solve_left_arm()`
	# searches the two angles once at build and keeps the answer.
	_bone("upper_arm_l", sh + _arm_l_lift, _arm_l_side, 0.0)
	_bone("lower_arm_r", AIM_ELBOW + _hold_split - ride * 0.5, 0.0, 0.0)
	_bone("lower_arm_l", _arm_l_elbow - ride * 0.5, 0.0, 0.0)

	# The body BOBS as a whole rather than at the pelvis bone: that is what a
	# walk actually does, and it costs nothing. Deliberately NOT differentiated
	# back into `_measure` — see the note there.
	#
	# NOT WHILE `top_level`. During a get-up this node's `transform` IS its world
	# transform, so writing a local bob into it would teleport the whole rig to
	# the world origin.
	if not top_level:
		position = Vector3(0.0, sin(p * 2.0) * BOB * moving - land_dip * 0.004, 0.0)

	_flush_pose()


## PUSH THE POSE DOWN THE SKELETON NOW. The eleven `PhysicalBone3D`s read their
## bone's global pose inside their own physics notification, which runs AFTER
## this node's — so without the flush the bodies are one frame behind the pose,
## and the momentum `go_limp()` differentiates out of them is one frame stale.
func _flush_pose() -> void:
	skeleton.force_update_bone_child_transform(0)


func _bone(bone_name: String, flex_deg: float, side_deg: float = 0.0,
		twist_deg: float = 0.0) -> void:
	var idx: int = int(_bidx.get(bone_name, -1))
	if idx < 0:
		return
	# ALWAYS WRITTEN, even when every angle is zero: a bone left unset keeps
	# whatever the get-up blend last put in it, and the idle pose would quietly
	# inherit the pose of the heap the body stood up out of.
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


# =====================================================================
#  the momentum handover — civilian.gd's mechanism, and its reasons
# =====================================================================
## Every limb's world transform from LAST frame, differentiated AS THE MOTION
## HAPPENS. Doing it at `go_limp()` time instead hands the solver zero: this is
## written at the end of the animated frame, and `go_limp()` is reached from
## somewhere that runs before the next one.
func _track_limbs(delta: float) -> void:
	var dt := maxf(delta, 1.0 / 240.0)
	for b in limbs():
		if not is_instance_valid(b):
			continue
		var now := b.global_transform
		if _prev_xf.has(b.name):
			var was: Transform3D = _prev_xf[b.name]
			_lv[b.name] = ((now.origin - was.origin) / dt).limit_length(24.0)
			_av[b.name] = _spin(was.basis, now.basis, dt).limit_length(26.0)
		_prev_xf[b.name] = now


## The angular velocity that takes basis `a` to basis `b` in `dt`, as an
## axis-angle vector.
static func _spin(a: Basis, b: Basis, dt: float) -> Vector3:
	var dq := (b.orthonormalized() * a.orthonormalized().inverse()).get_rotation_quaternion()
	var w := clampf(absf(dq.w), -1.0, 1.0)
	var ang := 2.0 * acos(w)
	var sn := sqrt(maxf(1.0 - w * w, 0.0))
	if sn <= 1e-5 or ang <= 1e-5:
		return Vector3.ZERO
	var axis := Vector3(dq.x, dq.y, dq.z) / sn
	if dq.w < 0.0:
		axis = -axis
	return axis.normalized() * (ang / dt)


## HAND THE ELEVEN BODIES TO THE SOLVER WITH THE JOINT LIMITS THE SIDECAR
## AUTHORED. Godot rebuilds every 6DOF from the two bodies' CURRENT world
## transforms when simulation starts, so whatever pose the rig is in AT THAT
## INSTANT becomes the joint's zero — start on a walking pose and the knee's
## authored [-150, +6] silently becomes a knee that hyperextends 26 degrees. So:
## reset to the BIND pose, start there so all ten joints bake the authored
## ranges, then teleport the bodies into the pose they are meant to be in. Safe
## because the joint's POSITION constraint is pose-independent — every pose this
## rig reaches was reached by rotating limbs ABOUT their joints. Nothing is ever
## rendered in the bind pose: this all runs inside one call, before any frame.
## `static var`, not `const`, for the same reason `GripBeam`'s tuning constants
## are: `player_anim.gd` turns it OFF inside one launch to reintroduce the defect
## and show the check bite, then puts it back and asserts that it did. Nothing in
## the game ever writes it.
static var BIND_POSE_RESET := true


func _begin_simulation(target: Dictionary) -> void:
	if BIND_POSE_RESET:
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


## Hand the body to the solver, carrying the momentum it had. The pose the
## animation left the limbs in IS the pose they carry on from — that is what
## makes the switch invisible — and the rig goes TOP LEVEL so that the player
## capsule walking away (or being teleported by a scenario) cannot drag a corpse
## along behind it.
func go_limp(_reason: String = "") -> void:
	if _state == ST_LIMP or _state == ST_GETUP:
		return
	_state = ST_LIMP
	_from_pose.clear()
	var keep := global_transform
	top_level = true
	global_transform = keep
	_set_limb_collision(true)

	var target: Dictionary = {}
	for b in limbs():
		if is_instance_valid(b):
			target[b.name] = b.global_transform
	_begin_simulation(target)

	for b in limbs():
		if not is_instance_valid(b):
			continue
		var lv: Vector3 = _lv.get(b.name, Vector3.ZERO)
		var av: Vector3 = _av.get(b.name, Vector3.ZERO)
		if b.name == StringName("pelvis"):
			_limp_v0 = lv
		var rid := b.get_rid()
		PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, lv)
		PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, av)
		PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_SLEEPING, false)


## The velocity the pelvis was HANDED at the transition, kept so the handover can
## be measured from outside rather than inferred — a body that drops straight
## down instead of carrying its walk is the commonest way this is faked.
func limp_velocity() -> Vector3:
	return _limp_v0


## THROWN, NOT DROPPED — the limp body handed a velocity of somebody else's
## choosing. `PlayerImpact` calls this when a knockdown takes a rider out of a
## seat: the eleven limbs leave with the machine's own velocity plus the pop the
## seat threw them with, as ONE rigid tumble (`v + w x r` about the pelvis)
## rather than eleven bodies all translating alike, which is the difference
## between a person being bucked out of a buggy and a mannequin being slid off
## the back of one.
##
## Only ever called on a body that is already limp; it writes through
## `PhysicsServer3D` for the same reason `go_limp()` does — the bodies were
## handed to the solver on this same frame and `linear_velocity` is not read back
## until the next one.
func fling(v: Vector3, spin: Vector3 = Vector3.ZERO) -> void:
	if _state != ST_LIMP:
		return
	var pelvis := limb("pelvis")
	var centre: Vector3 = pelvis.global_position if pelvis != null \
			else global_position
	for b in limbs():
		if not is_instance_valid(b):
			continue
		var lv := v + spin.cross(b.global_position - centre)
		var rid := b.get_rid()
		PhysicsServer3D.body_set_state(rid,
				PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, lv.limit_length(24.0))
		PhysicsServer3D.body_set_state(rid,
				PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, spin.limit_length(26.0))
		PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_SLEEPING, false)
	_limp_v0 = v


## Excuse every limb from a list of bodies, or take the excuse back. The same
## gesture `_set_limb_collision()` uses against the player's own capsule, for the
## same reason one level out: a body thrown out of a moving machine is born
## beside the machine, and eleven limbs batted by the thing they were just riding
## is the dragging this was built to end. `PlayerImpact` holds it for
## `EJECT_CLEAR` seconds and no longer.
func excuse_limbs_from(bodies: Array, on: bool) -> void:
	for b in limbs():
		if not is_instance_valid(b):
			continue
		for o in bodies:
			var other := o as PhysicsBody3D
			if other == null or not is_instance_valid(other):
				continue
			if on:
				b.add_collision_exception_with(other)
			else:
				b.remove_collision_exception_with(other)


## ...AND BACK, which is where this kind of thing usually teleports. Three steps,
## the same three `civilian.gd` measured: read the CURRENT pose out of the
## BODIES (not the skeleton — it does not matter which API the simulator wrote
## with); stop the simulation and move the root to stand under the pelvis, with
## the captured pose pre-multiplied by `new^-1 * old` so the move changes NOTHING
## in world space; then slerp eleven local poses to the standing rest pose over
## GETUP_TIME. There is no instant anywhere in it.
func recover() -> void:
	if _state != ST_LIMP:
		return
	var skel_before := skeleton.global_transform
	var pose := _bone_poses_from_bodies()
	skeleton.physical_bones_stop_simulation()
	_set_limb_collision(false)

	var pelvis := limb("pelvis")
	var p := pelvis.global_position if pelvis != null else global_position
	var gy := _ground_under(p)
	var fwd := -global_basis.z
	fwd.y = 0.0
	if fwd.length() < 0.05:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	global_transform = Transform3D(Basis(Vector3.UP, atan2(-fwd.x, -fwd.z)),
			Vector3(p.x, gy, p.z))

	var delta_xf := skeleton.global_transform.affine_inverse() * skel_before
	_apply_bone_poses(pose, delta_xf)
	_from_pose.clear()
	for n in limb_names():
		var bone_name := String(n)
		var idx: int = int(_bidx.get(bone_name, -1))
		if idx >= 0:
			_from_pose[bone_name] = skeleton.get_bone_pose(idx)
	_state = ST_GETUP
	_getup_t = 0.0
	_apply_getup(0.0)
	_track_limbs(1.0 / 60.0)


func _ground_under(at: Vector3) -> float:
	var from := at + Vector3.UP * 1.2
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 6.0)
	q.collide_with_areas = false
	if host != null and is_instance_valid(host):
		q.exclude = [host.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return at.y
	return float((hit["position"] as Vector3).y)


func _bone_poses_from_bodies() -> Dictionary:
	var inv := skeleton.global_transform.affine_inverse()
	var out: Dictionary = {}
	for b in limbs():
		if is_instance_valid(b):
			out[b.name] = inv * b.global_transform * b.body_offset.affine_inverse()
	return out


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


## THE TARGET OF THE BLEND IS THE POSE THE ANIMATION WOULD BE HOLDING, not the
## skeleton's bind pose, and that is not a detail. The bind pose has the arms
## hanging at the sides; the idle pose has them up on the tool at 68 degrees of
## shoulder. Blending to the bind pose and then handing over to the animation put
## a 0.606 m jump on the hands in the frame the get-up finished — measured, and
## the only discontinuity left anywhere in the transition. It is recomputed every
## frame rather than captured once, so a player who aims somewhere else while
## getting up is stood up aiming there.
func _run_getup(delta: float) -> void:
	_getup_t += delta
	var t := clampf(_getup_t / GETUP_TIME, 0.0, 1.0)
	var was := _state
	_state = ST_IDLE
	_speed = 0.0
	_air = 0.0
	_land_t = 0.0
	_apply_pose(delta)
	_state = was
	_to_pose.clear()
	for n in limb_names():
		var bone_name := String(n)
		var idx: int = int(_bidx.get(bone_name, -1))
		if idx >= 0:
			_to_pose[bone_name] = skeleton.get_bone_pose(idx)
	_apply_getup(t * t * (3.0 - 2.0 * t))       # smoothstep: no kick at either end
	_track_limbs(delta)
	if t < 1.0:
		return
	# ON ITS FEET. Hand the body back to the player: the PLAYER moves to where
	# the body stood up, not the other way round — a body that got up over there
	# and then snapped back under a capsule that never moved is the teleport this
	# whole routine exists to avoid.
	var stood := global_transform
	if host != null and is_instance_valid(host):
		host.velocity = Vector3.ZERO
		host.global_position = stood.origin
	top_level = false
	transform = Transform3D.IDENTITY
	_state = ST_IDLE
	_have_prev = false
	_prev_pos = _host_pos()
	_prev_yaw = global_rotation.y
	# NO re-pose here: `_run_getup` has just written the idle pose and blended
	# all the way onto it, so the skeleton is already where `_apply_pose` would
	# put it. Calling it again is what used to produce the jump this comment's
	# sibling above describes.


func _apply_getup(t: float) -> void:
	for n in limb_names():
		var bone_name := String(n)
		var idx: int = int(_bidx.get(bone_name, -1))
		if idx < 0 or not _from_pose.has(bone_name):
			continue
		var from: Transform3D = _from_pose[bone_name]
		var to: Transform3D = _to_pose.get(bone_name, skeleton.get_bone_rest(idx))
		var q := from.basis.get_rotation_quaternion().normalized() \
				.slerp(to.basis.get_rotation_quaternion().normalized(), t)
		skeleton.set_bone_pose_rotation(idx, q)
		skeleton.set_bone_pose_position(idx, from.origin.lerp(to.origin, t))
	skeleton.force_update_bone_child_transform(0)


# =====================================================================
#  what a scenario asks
# =====================================================================
func state_name() -> String:
	return STATE_NAMES[_state]


func is_limp() -> bool:
	return _state == ST_LIMP


func is_animated() -> bool:
	return _state != ST_LIMP


func cycle() -> float:
	return _cycle


func ground_speed() -> float:
	return _speed


## The player's own ground velocity resolved onto the body's facing:
## x = across (positive to the body's right), y = along (positive forward).
func travel() -> Vector2:
	return Vector2(_side, _fwd)


func measured_velocity() -> Vector3:
	return _vel


func air_blend() -> float:
	return _air


func aim_pitch() -> float:
	return _aim_pitch


## Where a held tool sits and which way it points, in world space. The tool is
## parented here, so this is the truth about it rather than a prediction of it.
func hand_transform() -> Transform3D:
	return hand.global_transform if hand != null else global_transform


func muzzle_position() -> Vector3:
	return hand_muzzle.global_position if hand_muzzle != null else global_position
