extends CharacterBody3D
class_name Player

## First-person player. Deliberately crisp rather than floaty: high ground
## acceleration, hard friction, a short snappy jump, and a step-up pass so curbs,
## the plaza lip and ramp lips never stop you dead.
##
## Tools and viewmodels attach to $Head/Camera3D/ToolMount. The Grip Beam
## (scenes/grip_beam.tscn) hangs there.
##
## =====================================================================
##  TWO VIEWS, ONE AIM LINE
## =====================================================================
## V toggles first person and an over-the-shoulder third person. The camera is
## the SAME Camera3D in both: it is a child of $Head, it never rotates on its
## own, and all that changes is its local POSITION - zero in first person, out
## along +Z (backwards) past the shoulder in third.
##
## THAT IS THE WHOLE TRICK, AND IT IS WHY AIMING KEEPS WORKING. Because the
## camera only ever slides along the head's own -Z axis, the ray through screen
## centre is the SAME LINE in both views: the line through the head, pointing
## where the head points. So a tool that aims from `aim_origin()` along
## `aim_dir()` is correct in both views and correct at every moment of the blend
## between them, including while the collision probe is dragging the camera in
## and out. Nothing has to special-case the mode. What must NOT be done - and is
## the usual way this is got wrong - is aiming from the camera's own position:
## 3 m behind the player, that ray starts behind your own head, so the crosshair
## and the grab point stop agreeing and the carry distance is 3 m too long.
##
## The camera pulls in when something is between it and the head: a sphere is
## cast from the head to the wanted camera position and the arm is shortened to
## the safe fraction. It pulls in INSTANTLY (a camera that eases into a wall is
## a camera that is inside the wall for four frames) and eases back out.

# ------------------------------------------------------------------ tuning --
const EYE_HEIGHT := 1.70          ## camera height above the feet
const CAPSULE_HEIGHT := 1.80
const CAPSULE_RADIUS := 0.35

const WALK_SPEED := 5.0
const SPRINT_SPEED := 8.2
const GROUND_ACCEL := 65.0        ## m/s^2 - reaches walk speed in ~0.08 s
const GROUND_FRICTION := 55.0
const AIR_ACCEL := 14.0
const AIR_DRAG := 1.2
const JUMP_VELOCITY := 6.0        ## ~1.0 m of hang with GRAVITY below
## EARTH. Heavier than real g on purpose: physics-demo snappy, and
## `JUMP_VELOCITY` above is tuned to it. It is no longer read directly by
## `_physics_process` — the settings panel can put the player on the Moon — but
## it is still the number that defines Earth, and `WorldGravity.PLAYER_G` is
## asserted equal to it every run by `tests/scenarios/environment.gd`, so the
## two cannot drift apart in silence.
const GRAVITY := 18.0             ## heavier than real g: physics-demo snappy
const MAX_FALL := 60.0

const STEP_HEIGHT := 0.45         ## curbs, plaza lip, ramp lips
const STEP_MIN_PROGRESS := 0.5    ## fraction of intended motion below which we try a step

const MOUSE_SENSITIVITY := 0.0022 ## radians per pixel
const PITCH_LIMIT := deg_to_rad(89.0)

# --------------------------------------------------------------- the views --
## Where the third-person camera wants to sit, in HEAD space: over the right
## shoulder and a little up, then straight back. +Z is backwards (the camera
## looks along -Z), so ARM is how far behind the head it hangs.
##
## THESE TWO ARE `static var`, NOT `const`, FOR THE SAME REASON `GripBeam`'s six
## tuning numbers are: `tests/scenarios/tp_camera_tune.gd` sweeps the whole grid
## inside ONE Godot launch and prints what each cell buys, and a `const` cannot
## be swept. Nothing in the game writes them; the sweep restores them before it
## exits and asserts that it did.
##
## AND THEY WERE SWEPT, NOT CHOSEN. The alignment wave measured that of 26 points
## on a carried prop's surface the camera could reach **38-42% in third person
## against 81-92% in first** — the blockout's own head is drawn in the middle of
## what you are holding, and so is the whole beam. The reason a bigger shoulder
## offset alone cannot fix that is geometric and worth writing down: the head
## sits at `arm / (arm + carry)` of the way along the sightline from the camera
## to the prop, so at a 3 m arm and a 1.45 m carry it is **67% of the way there**
## and a lateral offset is attenuated to the remaining 33% by the time it reaches
## the body. Clearing a 0.35 m capsule that way needs over a metre of shoulder.
## Shortening the arm moves that fraction (at 2.0 m it is 58%, so the offset
## keeps 42%) and RAISING the camera clears the capsule over its TOP, which is
## 1.80 m and therefore finite — which is why the answer is all three at once.
##
## THE GRID, MEASURED (visible surface of a carried prop, 26 rays, the player's
## own capsule blocking, mean of a ramp / a girder / a crate; and how far off the
## screen centre the avatar then sits):
##
##     arm   sx    sy  | visible | avatar off-centre
##     3.00 0.62 0.16  |   41%   |  12.0 deg   <- what this shipped as
##     3.00 0.62 0.80  |   63%   |  18.6 deg
##     3.00 0.95 0.80  |   63%   |  22.5 deg
##     3.00 1.25 0.50  |   64%   |  24.2 deg
##     3.00 1.25 0.80  |   69%   |  26.3 deg   <- shipped
##     2.00 1.25 0.50  |   68%   |  33.9 deg
##     1.70 1.25 0.80  |   71%   |  41.1 deg
##
## 1.25 / 0.80 / 3.00 is the best cell that still keeps the player COMFORTABLY in
## shot. The last two rows buy one or two more points of prop by pushing the
## avatar most of the way to the frame edge, which is a different bad picture,
## and the ARM is left at 3.00 on purpose: every collision-probe number in
## `camera_views` (the dev wall, the sealed room, the interior ramp, the swing
## gate) is measured in that regime, and this change has no business moving it.
##
## THE SECOND SWEEP (the framing wave) ADDED THE THING THE FIRST ONE COULD NOT
## SEE: what the CHARACTER looks like from that cell. The blockout the first grid
## was judged against was a box nobody minded losing off the bottom of the frame,
## and its cost metric was a single ANGLE - how far off the view axis the head
## sits - which cannot tell 26 degrees SIDEWAYS (fine: the horizontal half-FOV is
## 53.7) from 26 degrees DOWN (not fine: the vertical half-FOV is 37.5). The cell
## it picked is the cell whose boots are off the bottom edge.
##
## FRAMING THE WHOLE FIGURE AT LEVEL AIM IS ONE RATIO. The offset is expressed in
## HEAD space, so the head projects to a FIXED pixel at every pitch, and the feet
## are 1.70 m below it:
##
##     (TP_SHOULDER.y + 1.70) / TP_ARM  <  tan(fov/2) = 0.767 at 75 deg
##
## 0.80 / 3.00 = 0.833 fails it by 9% - measured, the soles land at ndc -1.086 -
## and 0.35 / 3.20 = 0.641 clears it with the soles at -0.835.
##
## THE SECOND GRID, MEASURED IN ONE LAUNCH (`tp_camera_tune.gd`). "figure drawn"
## is the body's own pixels in a 1600x900 frame, which is the cost of a longer
## arm that no raycast metric can see:
##
##     arm   sx    sy  | ramp girder crate | mean | boots@0 | figure drawn
##     3.00 0.62 0.16  |  42%   35%   42%  |  40% |  -0.808 | 29,968 px  <- pre-2024 camera
##     3.00 1.25 0.80  |  50%   81%   69%  |  67% |  -1.086 | 19,976 px  <- BOOTS OFF FRAME
##     3.00 1.85 0.20  |  50%   77%   69%  |  65% |  -0.825 | 32,612 px
##     3.20 1.55 0.60  |  42%   77%   65%  |  62% |  -0.937 | 22,644 px
##     3.20 1.85 0.60  |  46%   81%   81%  |  69% |  -0.937 | 23,676 px
##     3.20 1.85 0.35  |  46%   85%   77%  |  69% |  -0.835 | 28,572 px  <- shipped
##     3.20 2.15 0.35  |  38%   77%   73%  |  63% |  -0.835 | 29,228 px
##     3.20 2.15 0.60  |  54%   73%   73%  |  67% |  -0.937 | 24,824 px
##     3.40 1.85 0.60  |  46%   81%   65%  |  64% |  -0.882 | 23,224 px
##     3.60 1.85 0.80  |  46%   77%   73%  |  65% |  -0.905 | 19,660 px
##     2.40 1.25 0.45  |  46%   77%   73%  |  65% |  -1.167 | 30,840 px
##
## THE ARM GREW 0.20 m AND THE FIGURE GOT BIGGER ANYWAY - 19,976 -> 28,572 drawn
## pixels - because the cell it replaced was throwing the boots away. That is why
## the arm was allowed to move at all: the first sweep left it at 3.00 to protect
## `camera_views`' collision numbers and the "genuinely behind the player" bar
## (behind > 2.0), and both are measured in metres set by the WALL rather than by
## the arm, so 3.20 costs neither. Every cell in the grid above frames the whole
## figure at level aim except the two marked; the mean carried-prop figure is
## held at the 69% the occlusion sweep bought, and the HEIGHT that was buying it
## has been traded for SHOULDER (1.25 -> 1.85) to pay for it.
static var TP_SHOULDER := Vector3(1.85, 0.35, 0.0)
static var TP_ARM := 3.2
## The probe sphere. Bigger than the camera's 0.05 near plane by a wide margin,
## so the near plane can never poke through the surface the probe stopped at.
const TP_PROBE_R := 0.24
## Below this much of the arm the camera is basically inside the player, so the
## body goes shadows-only rather than filling the frame with the back of a head.
const TP_BODY_CUTOFF := 0.62
const VIEW_RATE := 9.0            ## how fast the view eases over, 1/s
const ARM_RETURN_RATE := 2.2      ## how fast the arm eases back OUT, fraction/s

## =====================================================================
##  THE ARM SWINGS UP AND OVER RATHER THAN COLLAPSING DOWN ITS OWN AXIS
## =====================================================================
## Shortening the arm along its own axis is the SAFE degradation - the camera is
## never inside geometry - but it is not the nice one, and in two ordinary poses
## it is bad enough to take third person away from you entirely:
##
##  - LOOKING STRAIGHT UP. The arm hangs along the head's +Z, and at +89 deg of
##    pitch that axis points almost straight DOWN. From an eye 1.70 m off the
##    ground there is nowhere for a 3 m arm to go: measured, critic_grip_views
##    case 4 got 1.486 m of 3.00, which is under TP_BODY_CUTOFF, so the blockout
##    switched off as well and the frame came back as bare sky.
##  - BACKED INTO A WALL. Measured 0.30 m against a dev wall, i.e. very nearly
##    first person, with the body switched off for the same reason.
##
## So when the straight-back position is blocked, the arm is ROTATED TOWARD WORLD
## UP - up and over the shoulder - and the ordinary probe then decides how far it
## reaches along that new direction. The search is a handful of shape casts, and
## it only runs when the straight-back cast came back short, so an unobstructed
## camera costs exactly what it did before. TP_SWING_MAX_DEG is deliberately far
## short of vertical: a camera allowed to swing all the way overhead would find
## open sky above every wall and stop pulling in at all, which is the behaviour
## the collision probe exists to produce.
##
## IT ONLY SWINGS OUT OF A FLOOR, NOT OVER A WALL, and that gate is the whole
## reason this is safe. The first version swung out of anything, and measured, it
## put the camera 3.068 m out and 2.5 m up at a dev wall the player was standing
## 0.45 m from - i.e. clean over the top of the wall and onto its FAR SIDE, which
## is precisely the failure the collision probe exists to prevent. So the blocker
## is classified first (a ray down the arm gives its normal) and the arm rises
## only when what stopped it is ground: floor normal up, swing out of it; wall
## normal sideways, pull straight in exactly as before.
const TP_SWING_MAX_DEG := 55.0
const TP_SWING_FLOOR_DOT := 0.55  ## normal.y above this counts as ground to rise out of
const TP_SWING_STEPS := 4         ## candidate angles tried between 0 and the max
const TP_SWING_ACCEPT := 0.92     ## a candidate this free is taken immediately
## Up fast, down slow - the same argument as the arm itself. A camera that eases
## INTO a wall is inside the wall for the length of the ease.
const TP_SWING_RETURN := 60.0     ## degrees per second the swing eases back down

## =====================================================================
##  THE ARM SHORTENS WHEN THE AIM WOULD DRIVE IT INTO THE GROUND
## =====================================================================
## The offset above is stated in HEAD space and the head PITCHES, so the arm is a
## rigid orbit: at +89 degrees of aim the wanted camera position is 3.2 m almost
## straight DOWN from an eye 1.70 m off the floor, i.e. 1.5 m underground. What
## then happened was the collision probe's business - it collapsed the arm, the
## floor classifier let `_best_swing()` rotate what was left up over the
## shoulder, and the camera ended up beside the player's ear pointing at the sky
## with `_arm` under `TP_BODY_CUTOFF`, so THE BODY SWITCHED OFF AS WELL.
## `progress/shots/player_anim_07_aiming_up.png` is that frame: sky, a crosshair,
## and no character at all.
##
## THE ONE PROPERTY WORTH PROTECTING IS THAT THE ORBIT IS RIGID. Because the
## offset is expressed in head space, anything rigidly attached to the head - the
## head itself - projects to the SAME PIXEL at every aim pitch, and a UNIFORM
## SCALE of the offset does not move that pixel either (projection is invariant
## under scaling the camera-space position of a point). So the fix is a scale and
## not a rotation: shrink the whole offset by the fraction that keeps the eye
## `TP_EYE_MIN` above the player's own feet, and the avatar stays exactly where it
## was on the screen while the camera comes in close enough to stay above ground.
## Rotating instead - which is what the swing does - moves the avatar off the
## screen: at +89 deg an arm held at its full 3.2 m has to rise to within 23 deg
## of the horizontal to clear the floor, which puts the player 69 deg off the view
## axis against a 37.5 deg half-FOV.
##
## AND IT COSTS NOTHING IN THE RANGE PEOPLE ACTUALLY AIM IN. The scale only
## engages once the orbit's own vertical drop exceeds the budget - with
## TP_SHOULDER.y 0.35, TP_ARM 3.20 and TP_EYE_MIN 0.45 that is beyond 22 deg of
## up-pitch, and it is 1.00 at every pitch `camera_views` and `grip_third_carry`
## measure in.
##
## TP_SIDE_MIN is the one part that is not a uniform scale. Scaled all the way
## down, a shoulder offset would follow the arm in and the camera would end up
## rubbing the avatar's arm; the lateral component therefore stops shrinking at
## TP_SIDE_MIN. Both are `static var` so `tp_camera_tune.gd` can sweep them in the
## same launch as the cell, and section B of that file is the grid they came off:
##
##     eye-min side-min | eye above feet  arm  lateral | figure in frame at +89
##       0.30    0.00   |     0.30 m     1.64   0.86   |   62%
##       0.30    0.85   |     0.30 m     1.66   0.90   |   62%
##       0.45    0.00   |     0.45 m     1.47   0.77   |   62%   <- shipped regime
##       0.45    0.85   |     0.45 m     1.53   0.89   |   54%
##       0.60    0.85   |     0.60 m     1.41   0.88   |   54%
##       0.90    0.85   |     0.90 m     1.18   0.87   |   38%
##
## A HIGHER FLOOR IS WORSE, WHICH IS THE OPPOSITE OF THE INTUITION: the higher the
## eye has to stay, the harder the offset has to shrink to keep it there, and the
## closer the camera ends up to the figure. 0.30 keeps the most arm but leaves the
## 0.24 m probe sphere 0.06 m off the ground, where any unevenness collapses it,
## so 0.45 is the floor and TP_SIDE_MIN is set where it does NOT bind at the
## shipped cell (which reaches 0.72 m of lateral on its own) - it is a guard for a
## narrower shoulder, and the table above is what it costs when it does bind.
static var TP_EYE_MIN := 0.45     ## metres above the player's feet the eye may not go below
static var TP_SIDE_MIN := 0.70    ## metres of shoulder offset kept when the arm scales down
const TP_PITCH_MIN_K := 0.20      ## the offset never scales below this fraction

## =====================================================================
##  THE THIRD-PERSON BODY IS A REAL ANIMATED FIGURE NOW
## =====================================================================
## It was a blockout (`tools/blender/player_body.py`): honest boxes, correct
## height, no motion at all. `PlayerAvatar` replaces it with the SAME rigged
## humanoid the ragdolls and civilians are, animated from what the player is
## measurably doing rather than from what they are pressing. It is built in code
## rather than instanced from the scene because it is one shared rig
## (`assets/ragdoll/ragdoll_humanoid.glb` + its sidecar), because it has to be
## un-registered from the sandbox on the way in (see that file's header), and
## because the tool mount has to be hung on a bone the .tscn cannot name.
##
## It hangs off the Player, not off the Head, so it yaws with the player and does
## NOT pitch with the aim - a body that pitched would fold in half every time you
## looked at your feet. The AIM instead reaches the arms, through the avatar's
## own pose (`PlayerAvatar.AIM_SHOULDER`), which is what makes the Grip Beam
## legible from behind.
##
## `body` is kept as the name for it: every scenario that already reaches the
## third-person figure does so through `Player.body`.
@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
## Attachment point for viewmodels and tools. Intentionally empty.
@onready var tool_mount: Node3D = $Head/Camera3D/ToolMount
var body: PlayerAvatar
## Reads what hits you and hands the avatar to the solver. See player_impact.gd.
var impact: PlayerImpact

var yaw := 0.0
var pitch := 0.0
var mouse_captured := false
var third_person := false
var _view := 0.0                  ## 0 = first person, 1 = third, eased
var _arm := 1.0                   ## how much of TP_ARM the world lets us have
var _swing := 0.0                 ## degrees the arm is rotated toward world up
var _probe: SphereShape3D
var _body_shown := true


func _ready() -> void:
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.35
	floor_stop_on_slope = true
	slide_on_ceiling = true
	head.position = Vector3(0.0, EYE_HEIGHT, 0.0)
	yaw = rotation.y
	_probe = SphereShape3D.new()
	_probe.radius = TP_PROBE_R
	body = PlayerAvatar.attach(self)
	if body != null:
		body.set_speeds(WALK_SPEED, SPRINT_SPEED)
	# THE DAMAGE MODEL. `PlayerAvatar.go_limp()` and `recover()` have existed
	# since the animation wave with nothing calling them; `PlayerImpact` is what
	# calls them. It owns the whole of it — the hitbox, the fall window, the
	# blast hook and the suspension — so this file gains one line and no state.
	impact = PlayerImpact.attach(self)
	# The body is fully OFF in first person - not SHADOWS_ONLY. The camera at
	# EYE_HEIGHT 1.70 sits INSIDE the avatar's head, so it has to go one way or
	# the other; the reason it is not left casting is that shadow_contact.gd and
	# palette_audit.gd are CALIBRATED against a yard with no player shadow in it -
	# shadow_contact counts dark pixels in a screen rectangle against a 6% budget,
	# and palette_audit reads 3x3 patches of plaza a metre or two from the
	# player's feet, which is exactly where a 1.78 m body's shadow lands at a
	# 55 degree sun. Turning it on is a one-line change plus a re-run of those two
	# audits. NOTES.md carries it.
	_set_body_shown(false)
	capture_mouse()


func capture_mouse() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	mouse_captured = true


func release_mouse() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	mouse_captured = false


## Aim without synthesizing mouse motion. Scenarios use this to frame a shot
## deterministically; real input still goes through _unhandled_input.
func set_look(yaw_rad: float, pitch_rad: float) -> void:
	yaw = yaw_rad
	pitch = clampf(pitch_rad, -PITCH_LIMIT, PITCH_LIMIT)
	_apply_look()


func look_at_point(target: Vector3) -> void:
	var eye := global_position + Vector3(0.0, EYE_HEIGHT, 0.0)
	var d := target - eye
	set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))


func eye_position() -> Vector3:
	return global_position + Vector3(0.0, EYE_HEIGHT, 0.0)


func _apply_look() -> void:
	rotation.y = yaw
	head.rotation.x = pitch


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and mouse_captured:
		yaw -= event.relative.x * MOUSE_SENSITIVITY
		pitch = clampf(pitch - event.relative.y * MOUSE_SENSITIVITY, -PITCH_LIMIT, PITCH_LIMIT)
		_apply_look()
	elif event.is_action_pressed("toggle_view"):
		toggle_view()
	elif event.is_action_pressed("ui_cancel"):
		release_mouse()
	elif event is InputEventMouseButton and event.pressed and not mouse_captured:
		capture_mouse()


func _physics_process(delta: float) -> void:
	var wish := Vector2(
		Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
		Input.get_action_strength("move_back") - Input.get_action_strength("move_forward"))
	if wish.length_squared() > 1.0:
		wish = wish.normalized()
	var dir := (transform.basis * Vector3(wish.x, 0.0, wish.y))
	dir.y = 0.0
	if dir.length_squared() > 0.0:
		dir = dir.normalized() * wish.length()

	var speed := SPRINT_SPEED if Input.is_action_pressed("sprint") else WALK_SPEED
	var target := dir * speed
	var flat := Vector3(velocity.x, 0.0, velocity.z)

	if is_on_floor():
		if dir.length() > 0.01:
			flat = flat.move_toward(target, GROUND_ACCEL * delta)
		else:
			flat = flat.move_toward(Vector3.ZERO, GROUND_FRICTION * delta)
		if Input.is_action_just_pressed("jump"):
			velocity.y = JUMP_VELOCITY
		else:
			velocity.y = minf(velocity.y, 0.0)
	else:
		if dir.length() > 0.01:
			# Air control: steer, but never add speed beyond the ground target.
			var wanted := flat.move_toward(target, AIR_ACCEL * delta)
			if wanted.length() > maxf(flat.length(), speed):
				wanted = wanted.normalized() * maxf(flat.length(), speed)
			flat = wanted
		else:
			flat = flat.move_toward(Vector3.ZERO, AIR_DRAG * delta)
		velocity.y = maxf(velocity.y - WorldGravity.player_g() * delta, -MAX_FALL)

	velocity.x = flat.x
	velocity.z = flat.z

	var was_on_floor := is_on_floor()
	var before := global_position
	var pre_velocity := velocity
	var intended := Vector3(velocity.x, 0.0, velocity.z) * delta
	move_and_slide()

	if was_on_floor and intended.length() > 0.001:
		_try_step_up(before, intended, pre_velocity)


## If the horizontal move was blocked by something no taller than STEP_HEIGHT,
## replay it lifted, then drop back down. This is what makes curbs and the lips
## at the top/bottom of ramps walkable instead of walls.
func _try_step_up(before: Vector3, intended: Vector3, pre_velocity: Vector3) -> void:
	var moved := global_position - before
	moved.y = 0.0
	if moved.length() >= intended.length() * STEP_MIN_PROGRESS:
		return

	# Restore the pre-slide velocity: move_and_slide() has already scrubbed the
	# component into the ledge, and we want it back once we are on top of it.
	var saved_velocity := Vector3(pre_velocity.x, velocity.y, pre_velocity.z)
	var after_plain := global_position

	global_position = before
	var up_hit := move_and_collide(Vector3.UP * STEP_HEIGHT)
	var lifted: float = STEP_HEIGHT if up_hit == null else up_hit.get_travel().y
	if lifted < 0.02:
		global_position = after_plain
		velocity = saved_velocity
		return

	move_and_collide(intended)
	var stepped := global_position - before
	stepped.y = 0.0
	if stepped.length() <= moved.length() + 0.001:
		# The obstruction is taller than a step; nothing gained.
		global_position = after_plain
		velocity = saved_velocity
		return

	# Settle back onto whatever we climbed onto.
	move_and_collide(Vector3.DOWN * (lifted + 0.02))
	velocity = saved_velocity


# =====================================================================
#  the two views
# =====================================================================
func toggle_view() -> void:
	third_person = not third_person


func is_third_person() -> bool:
	return third_person


## 0 while in first person, 1 in third, and everything in between during the
## ease. Tools read this to decide where to draw themselves.
func view_blend() -> float:
	return _view


## WHERE A TOOL AIMS FROM. The head, in both views - see the header. This is the
## single most important line in this file for the Grip Beam's correctness.
func aim_origin() -> Vector3:
	return head.global_position


## Where a tool aims. The camera never rotates independently of the head, so its
## forward IS the head's forward, in both views and throughout the blend.
func aim_dir() -> Vector3:
	return -camera.global_basis.z


## Where the beam should be SEEN to come from in third person: the avatar's
## hands. (Aiming still comes from aim_origin() - the beam is drawn from the
## hands to the prop, which is what a bystander would see, while the ray that
## decided what got grabbed is the crosshair's.)
##
## THIS IS NO LONGER A CONSTANT. It used to be `HAND_MUZZLE`, a fixed offset
## printed by the blockout's Blender script, and it never moved: the beam left
## the hands at exactly the right place and the hands never followed your aim.
## It is now a node in the avatar's right fist, so aiming up moves it.
func beam_origin() -> Vector3:
	return body.muzzle_position() if body != null else \
			global_position + Vector3(0.0, 1.166, 0.0)


## Where a HELD TOOL sits in third person, and which way it points: the avatar's
## right hand. `GripBeam` and `MultiTool` put their viewmodels here instead of
## hiding them, which is what makes the tool visible in third person.
func hand_transform() -> Transform3D:
	return body.hand_transform() if body != null else \
			Transform3D(global_basis, global_position + Vector3(0.0, 1.4, 0.0))


func has_avatar() -> bool:
	return body != null and is_instance_valid(body)


func _process(delta: float) -> void:
	_update_view(delta)


func _update_view(delta: float) -> void:
	var want := 1.0 if third_person else 0.0
	# Frame-rate independent ease, with a snap at the end so it truly arrives and
	# `view_blend()` is exactly 0 or 1 when it is settled.
	_view = lerpf(_view, want, 1.0 - exp(-VIEW_RATE * delta))
	if absf(_view - want) < 0.002:
		_view = want

	var wanted := tp_offset()
	# Pick a direction first (see THE ARM SWINGS UP AND OVER), then measure how
	# far the world lets the arm reach along it.
	var swing := _best_swing(wanted)
	if swing > _swing:
		_swing = swing
	else:
		_swing = move_toward(_swing, swing, TP_SWING_RETURN * delta)
	var offset := _swung(wanted, _swing)
	var frac := _probe_arm(offset)
	# In fast, out slow. A camera that eases INTO a wall is inside the wall for
	# the length of the ease; a camera that snaps back out the moment a doorway
	# clears pops. So the pull-in is immediate and only the return is smoothed.
	if frac < _arm:
		_arm = frac
	else:
		_arm = move_toward(_arm, frac, ARM_RETURN_RATE * delta)

	camera.position = Vector3.ZERO.lerp(offset * _arm, _ease(_view))
	_set_body_shown(_view > 0.5 and _arm > TP_BODY_CUTOFF)


## WHERE THE CAMERA WANTS TO SIT, in HEAD space, before the world gets a say.
## `TP_SHOULDER + (0,0,TP_ARM)` scaled down by whatever it takes to keep the eye
## `TP_EYE_MIN` above the player's own feet at the current aim pitch - see THE ARM
## SHORTENS WHEN THE AIM WOULD DRIVE IT INTO THE GROUND. Public because
## `tp_camera_tune.gd` and `camera_views.gd` measure the scale directly, and
## because `camera_views` needs the unobstructed length to compare a pull-in
## against.
##
## The height is measured from `global_position` (the player's FEET) rather than
## from a ray, so it is right on a ramp, a rooftop and a moving platform, and it
## costs nothing. Anything the arm then runs into is still the probe's job.
func tp_offset() -> Vector3:
	var wanted := TP_SHOULDER + Vector3(0.0, 0.0, TP_ARM)
	# How far the orbit drops the eye at this pitch. +Z of head space is BACK, so
	# pitching UP (positive) swings it down.
	var drop := TP_ARM * sin(pitch) - TP_SHOULDER.y * cos(pitch)
	var budget := EYE_HEIGHT - TP_EYE_MIN
	if drop <= budget:
		return wanted
	var k := clampf(budget / maxf(drop, 0.001), TP_PITCH_MIN_K, 1.0)
	var out := wanted * k
	# The shoulder offset stops shrinking, so a close camera is still beside the
	# figure rather than inside it.
	out.x = signf(wanted.x) * maxf(absf(out.x), minf(absf(wanted.x), TP_SIDE_MIN))
	return out


## How much of the full arm the aim pitch is currently allowing, 0..1. A
## measurement hook: `tp_camera_tune` prints it per pitch and `camera_views`
## asserts it is exactly 1 everywhere the rest of its numbers were taken.
func tp_pitch_scale() -> float:
	var full := (TP_SHOULDER + Vector3(0.0, 0.0, TP_ARM)).length()
	return tp_offset().length() / maxf(full, 0.001)


## `wanted` rotated `deg` degrees toward WORLD up, in head space. The axis is
## perpendicular to both, so the arm keeps its length and simply rises; at zero
## it is the identity, which is what an unobstructed camera gets.
func _swung(wanted: Vector3, deg: float) -> Vector3:
	if absf(deg) < 0.01:
		return wanted
	# World up expressed in head space. The head only pitches, so this is the
	# pitch rotation applied backwards to (0,1,0).
	var up_local := Vector3(0.0, cos(head.rotation.x), -sin(head.rotation.x))
	var axis := wanted.cross(up_local)
	if axis.length_squared() < 1e-8:
		return wanted
	return wanted.rotated(axis.normalized(), deg_to_rad(deg))


## How far the arm has to rotate toward world up to find room. Zero - and no
## extra casts at all - whenever the straight-back position is already clear.
func _best_swing(wanted: Vector3) -> float:
	if _view <= 0.0:
		return 0.0
	var f0 := _probe_arm(wanted)
	if f0 >= TP_SWING_ACCEPT:
		return 0.0
	if not _blocked_by_floor(wanted):
		return 0.0
	var best_a := 0.0
	var best_f := f0
	for i in range(1, TP_SWING_STEPS + 1):
		var a := TP_SWING_MAX_DEG * float(i) / float(TP_SWING_STEPS)
		var f := _probe_arm(_swung(wanted, a))
		# 0.02 of hysteresis, so a candidate that is no better than straight back
		# never wins and the camera does not drift off the shoulder for nothing.
		if f > best_f + 0.02:
			best_f = f
			best_a = a
		if best_f >= TP_SWING_ACCEPT:
			break
	return best_a


## Is the thing the arm ran into a FLOOR? A ray down the arm, because cast_motion
## reports a fraction and not a normal. A ray that hits nothing (the sphere caught
## a corner the ray slipped past) counts as "not a floor", which is the
## conservative answer: no swing, pull straight in, behave exactly as before.
func _blocked_by_floor(wanted: Vector3) -> bool:
	var from := head.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from + head.global_basis * wanted)
	q.exclude = [get_rid()]
	q.collide_with_areas = false
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return false
	return float((hit["normal"] as Vector3).y) > TP_SWING_FLOOR_DOT


## Sphere-cast from the head to where the camera wants to be; return the fraction
## of that motion that is free. A shape cast rather than a ray because a ray
## slips through the corner of a doorway and a camera does not.
func _probe_arm(wanted: Vector3) -> float:
	if _view <= 0.0:
		return 1.0
	var from := head.global_position
	var motion := head.global_basis * wanted
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _probe
	q.transform = Transform3D(Basis.IDENTITY, from)
	q.motion = motion
	q.exclude = [get_rid()]
	q.collide_with_areas = false
	var res := get_world_3d().direct_space_state.cast_motion(q)
	if res.is_empty():
		return 1.0
	return clampf(res[0], 0.0, 1.0)


## Smoothstep, so the swap between views accelerates out of one and decelerates
## into the other instead of running at a constant rate.
func _ease(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)


func _set_body_shown(on: bool) -> void:
	if on == _body_shown:
		return
	_body_shown = on
	if body != null and is_instance_valid(body):
		body.set_shown(on)
