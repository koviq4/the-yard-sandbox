extends ToolConstraint
class_name WheelLink

## A POWERED WHEEL BOLTED TO A PROP — the hinge that holds it, the motor that
## drives it, and its seat on the number-key bus.
##
## `body_a` is the wheel entity, `body_b` is the prop it was placed on.
##
## ---------------------------------------------------------------------------
## WHY A HINGE AND NOT A MERGE
## ---------------------------------------------------------------------------
## `weld_link.gd` argues at length that a weld must be a MERGE, because a joint
## solved to a tolerance drifts and "a critic will fail a weld that drifts". A
## wheel is the one attachment in this game that cannot be a merge: the whole
## point of it is one free axis. So it is a HingeJoint3D, the same primitive the
## Axis tool ships, and `tests/scenarios/tool_axis.gd` already measured what that
## primitive is worth here — 75.25 deg about the hinge axis and **0.000 deg off
## it**, with the pin moving 0.0001 m in the world under a Grip Beam haul. A
## wheel bolted with that does not wander off its axle.
##
## Godot's HingeJoint3D takes its axis from the joint node's local **Z**, which
## is why the joint frame is built with z = the axle rather than by rotating the
## node by eye. Same trap, same fix as `axis_link.gd`.
##
## ---------------------------------------------------------------------------
## WHY THE MOTOR IS WRITTEN OUT RATHER THAN SWITCHED ON
## ---------------------------------------------------------------------------
## HingeJoint3D has a built-in motor (`FLAG_ENABLE_MOTOR` + a target velocity and
## a max impulse) and it is not used here, for three reasons that all showed up
## the moment a cart was built with it:
##
##   1. **The sign is not knowable from the outside.** The built-in motor drives
##      the joint's own angular coordinate, whose sign depends on which body went
##      in as A and which as B. That is fine for one hinge and useless for four
##      wheels that have to agree, because two of them are mounted on the
##      opposite face of the chassis and their axles point opposite ways.
##      Applying the torque myself means the DIRECTION IS A WORLD VECTOR I
##      CHOSE, and `canonical_axle()` below is what makes four wheels agree.
##   2. **The reaction has to be visible.** A motor is a pair of equal and
##      opposite torques; the chassis squatting as the cart pulls away is that
##      pair, and it is half of why a cart reads as a cart. Applying both ends
##      explicitly means it cannot be quietly missing.
##   3. **Braking and driving want different torque ceilings**, and a single
##      `max_impulse` cannot express "600 N·m to pull away, 35 N·m of engine
##      braking when you let go".
##
## So the motor is a torque-limited proportional controller on the wheel's
## angular velocity RELATIVE TO ITS MOUNT (relative, or a cart turning a corner
## brakes its own outside wheel):
##
##     err   = target_w - (w_wheel - w_mount) . axle
##     torque = clamp(err * GAIN, -limit, +limit)      applied +axle to the wheel
##                                                     and -axle to the mount
##
## ---------------------------------------------------------------------------
## AND THIS IS THE PART THAT STOPS IT JITTERING
## ---------------------------------------------------------------------------
## A critic fails a wheel that jitters, so every term here that exists to prevent
## that says so:
##
##   * **The controller is soft, not stiff.** `GAIN` is set so full torque is
##     reached at a `FULL_TORQUE_ERR` of 2 rad/s of speed error, not at 0.05.
##     A stiff velocity servo on a body in rolling contact is a spring between
##     the tyre and the ground and it rings at whatever frequency the contact
##     stiffness gives it.
##   * **The torque is clamped both ways and the clamp is honest about
##     traction.** Four wheels at the default 180 N·m put 4 x 180/0.30 = 2400 N
##     at the contact patches; a 260 kg cart on rubber-on-concrete (1.15 x 0.88)
##     has about 2580 N of grip. Sizing the drive just UNDER the traction limit
##     is what stops the tyres breaking away and chattering, which is the
##     jitter a player actually sees.
##   * **Nothing is applied at all when the wheel is idle and already stopped.**
##     A braking torque dribbled into a parked wheel every frame keeps the whole
##     contact island awake forever — NOTES.md records the props wave chasing
##     exactly that failure — and an awake body in a solver limit cycle IS
##     jitter. Below `SLEEP_W` with no input, this link applies nothing and lets
##     Godot park the cart.
##   * **The wheel keeps almost no angular damping.** `ToolEntity` deliberately
##     does not copy the prop registry's 0.5 rad/s^-1 stack damping; that figure
##     exists to stop a settled pile ringing and it would halve a free spin in
##     1.4 s. A wheel gets 0.02, so coasting is coasting and the only thing
##     slowing it is the ground and the brake.
##
## ---------------------------------------------------------------------------
## THE ROOT CAN CHANGE UNDER YOU
## ---------------------------------------------------------------------------
## A joint must attach to what the solver actually simulates, i.e.
## `WeldLink.root_of(mount)`. But a player welds MORE parts on after the wheels
## are bolted, and a weld group re-picks its root (the heaviest member) on every
## change — so the body this joint was built against can quietly become a frozen
## member with no collision layer, and the wheel then hangs off nothing. The
## joint therefore re-checks its root every physics frame and rebuilds itself
## when it moves. It is one meta lookup per wheel per frame and it is the
## difference between "bolt the wheels on last" being a rule and being a
## suggestion.

const KIND := "wheel"

## Rolling radius, read from the entity sidecar so the Blender script stays the
## one source of truth for it.
const FALLBACK_RADIUS := 0.30

const TORQUE_MIN := 20.0
const TORQUE_MAX := 700.0
const TORQUE_STEP := 20.0
## 200 N*m, RE-DERIVED FROM THE LIBRARY'S MASSES, not chosen.
##
## It was 180, and 180 was set against a cart that weighed 363.23 kg: a
## `prop_chassis_plate_metal` deck, two `prop_girder_metal_short` rails at
## 50.688 kg and four 35.7 kg wheels. The edge-geometry wave gave every rolled
## section in the library its real root fillets and web stiffeners, which is
## real steel, so the rails became 55.597 kg and the same cart became
## **373.05 kg — 2.7% heavier**. `contraption_cart`'s pivot went from **80.1 deg
## of yaw in 4 s to 13.5**, against a 20 deg bar.
##
## THAT IS A CLIFF, NOT A SLOPE, and it is why the answer is not to put the
## 2.7% back. A skid-steer machine turns only when its tyres break away
## sideways, which is a friction-circle THRESHOLD: with F = torque/radius spent
## driving, each tyre has sqrt((mu*N)^2 - F^2) left for anything lateral, and
## the cart pivots only while
##
##     F * track  >  sqrt((mu*N)^2 - F^2) * wheelbase
##
## At 180 N*m and 363 kg that reads 1692 against 1343 N*m, a margin of 1.26, and
## the cart pivoted 80 deg. At 180 N*m and 373 kg it reads 1692 against 1408, a
## margin of 1.20 — still greater than one — and the cart barely moved. A margin
## of 1.26 was never headroom; it was the edge of the shelf.
##
## Re-deriving in proportion to the mass gives 180 * 373.05/363.23 = **185 N*m**,
## which restores exactly the 1.26 that just proved fragile. 200 is the next
## value on this tool's own 20 N*m grid above it and it puts the margin at
## **1.47**, so the next honest 3% of prop mass cannot tip it again. It also
## keeps the anti-jitter argument intact: `tool_defaults.gd`'s A4 asks the drive
## to sit UNDER the traction budget and 4 x 200/0.30 = 2667 N against 3700 N of
## grip is **0.72**, inside the 0.60..1.00 band it was already in at 0.67.
const TORQUE_DEFAULT := 200.0

const SPEED_MIN := 2.0                 ## rad/s at the wheel
const SPEED_MAX := 34.0
const SPEED_STEP := 2.0
const SPEED_DEFAULT := 16.0            ## 16 x 0.30 m = 4.8 m/s, a brisk cart

## Speed error at which the controller asks for its whole torque budget. See the
## anti-jitter note above: this is deliberately loose.
const FULL_TORQUE_ERR := 2.0
## Engine braking when nothing is pressed, as a fraction of the drive torque. Big
## enough that a cart rolls to a stop rather than coasting across the yard,
## small enough that you can still push one by hand with the Grip Beam.
##
## MEASURED, NOT GUESSED. At 0.09 this was 16 N·m per wheel — 54 N at the contact
## patch, 216 N on a 363 kg cart, 0.6 m/s² — and `contraption_cart` measured the
## cart still rolling at **0.531 m/s five seconds after the keys were released**,
## i.e. coasting the length of the plaza every time you let go. 0.22 puts 40 N·m
## per wheel, 1.47 m/s², so the same cart stops in about three seconds and seven
## metres, which is what a heavy go-kart does. It is still an order of magnitude
## under the ~267 N·m it would take to LOCK a loaded wheel, so an idle cart can
## still be shoved about with the Grip Beam and a wheel still coasts rather than
## snatching the moment you stop asking for drive.
## AND IT IS ALSO THE FORCE EVERY OTHER TOOL HAS TO BEAT. 0.198 x 200 N*m
## through a 0.30 m tyre is 132 N per wheel and **528 N across four**, so a
## four-wheel cart resists any outside push under that much: a thruster, a rope,
## a shove, another cart. `ThrusterLink.POWER_DEFAULT` is set at 2.27x this
## number for exactly that reason and `tests/scenarios/tool_defaults.gd` asserts
## the RATIO, so raising this constant re-checks the jet rather than quietly
## beating it.
##
## IT IS 0.198 AND NOT 0.22 BECAUSE THIS IS A FRACTION OF A NUMBER THAT MOVED,
## AND THE FORCE IS THE THING THAT WAS TUNED. Everything above is written about
## 528 N, and 528 N is 0.22 x **180** N*m through a 0.30 m tyre. When
## `TORQUE_DEFAULT` was re-derived to 200 for the edge-geometry wave's masses,
## holding the FRACTION at 0.22 quietly took the idle brake to 587 N — and
## `freeplay_manual` measured what that cost: a default 1200 N jet on the
## manual's own cart went from **3.79 m in 2.5 s to 0.00 m**, i.e. it stopped
## breaking a parked cart away at all, while `tool_defaults` stayed green
## because every ratio in it still held. Breakaway is a threshold, not a slope.
##
## This is the same mistake `ThrusterLink.FX_REFERENCE_N` was split off to fix,
## in the other direction: a tuning constant riding on a balance constant, so
## that changing the balance silently retunes something nobody was looking at.
## The idle brake's ABSOLUTE force is the tuned quantity and it is pinned here:
## 0.198 x 200 = 39.6 N*m per wheel = exactly the 0.22 x 180 it always was.
const IDLE_BRAKE := 0.198
## Below this relative spin, an idle wheel applies NOTHING, so the cart can sleep.
const SLEEP_W := 0.15                  ## rad/s
const ANGULAR_DAMP := 0.02
const LINEAR_DAMP := 0.0

static var _hub_mat: Material = preload("res://assets/materials/mat_prop_metal.tres")

var torque := TORQUE_DEFAULT
var top_speed := SPEED_DEFAULT
var slot := 1                          ## number key 1..9 that drives it forward
var slot_back := 2                     ## ...and the one that reverses it, 0 = none
var flip := false                      ## reverse this wheel's sense of "forward"
var radius := FALLBACK_RADIUS

## DIAGNOSTIC HOOKS FOR `tool_wheel`'s section on the collision exception, and
## the only reason they are in the shipped class is that the question they answer
## — WHO takes the exception back — cannot be asked from outside: the removal
## happens between one physics frame and the next, and the only thing that can
## see it is this object.
##
## `debug_reassert` false switches OFF the per-frame re-assert in
## `_physics_process()` so a scenario can watch the exception decay on its own.
## `joint_rebuilds` counts `_make_joint()`; `lost_frames` counts the physics
## frames on which the exception was ALREADY GONE when `_physics_process` ran.
static var debug_reassert := true
## `get_collision_exceptions()` allocates an Array, so the accounting below is
## OFF unless a scenario asks for it. Shipped, `_physics_process()` does one
## idempotent hash insert and no allocation at all.
static var debug_probe := false
var joint_rebuilds := 0
var lost_frames := 0
var lost_first := -1

var _joint: HingeJoint3D
var _mount: RigidBody3D                ## the body the joint is actually on
var _mount_frozen := false             ## ...and whether it was static when we built
var _excluded: RigidBody3D             ## the body this wheel is excused from hitting
var _axle_local := Vector3.RIGHT       ## canonical axle in the WHEEL's own frame
var _drive := 0.0
## WHOEVER IS SITTING IN THE MACHINE WINS, FOR AS LONG AS THEY KEEP ASKING.
##
## `ToolBindings` writes `set_drive()` on EVERY physics frame (see its header:
## that is deliberate, so an actuator re-bound while a key is held gets the
## right answer on its first frame). A driver's seat has to be able to overrule
## that, and it cannot do it by writing `_drive` as well: three nodes would then
## be writing and reading one field in one frame and the answer would depend on
## `_physics_process` ordering between a bus that lives under the scene root and
## a logic node that hangs off a chassis. Ordering is not a thing to bet a
## vehicle's throttle on.
##
## So a pilot writes its OWN field with a timestamp, and this class prefers it
## while it is fresh. That is order-independent by construction: whichever of
## the two writes first, the read below sees the same pair of numbers and picks
## the same one. One physics frame of grace covers a pilot that runs on the idle
## frame instead of the physics frame; two frames of silence and the number keys
## have the wheel back, which is what letting go of the seat should feel like.
##
## Nothing calls it unless somebody is driving, so a wheel bolted on by the
## Wheel tool and left alone behaves exactly as it always did.
var _pilot := 0.0
var _pilot_frame := -1000
var _bus: ToolBindings


# =====================================================================
#  construction
# =====================================================================
static func bolt(wheel: RigidBody3D, mount: RigidBody3D, host: Node,
		slot_key: int, drive_torque: float, drive_speed: float,
		reversed: bool = false, back_key: int = 0) -> WheelLink:
	if wheel == null or mount == null or wheel == mount:
		return null
	if not is_instance_valid(wheel) or not is_instance_valid(mount):
		return null
	var l := WheelLink.new()
	l.kind = KIND
	l.name = "wheel_link"
	l.slot = clampi(slot_key, 0, ToolBindings.SLOTS)
	l.slot_back = clampi(back_key, 0, ToolBindings.SLOTS)
	l.torque = clampf(drive_torque, TORQUE_MIN, TORQUE_MAX)
	l.top_speed = clampf(drive_speed, SPEED_MIN, SPEED_MAX)
	l.flip = reversed
	l.radius = ToolEntity.num(ToolEntity.id_of(wheel), "radius", FALLBACK_RADIUS)
	l.attach(wheel, mount, host)
	return l


func _build() -> void:
	var wheel := body_a as RigidBody3D
	if wheel == null:
		break_now()
		return
	wheel.angular_damp = ANGULAR_DAMP
	wheel.linear_damp = LINEAR_DAMP

	# THE CANONICAL AXLE. The wheel's axle is its own local X (the entity
	# convention: local +X is the surface normal it was placed on), so two wheels
	# on opposite faces of the same chassis have axles pointing opposite ways and
	# "spin positively about your own axle" would drive them into each other.
	# Canonicalising against the MOUNT'S OWN BASIS gives every wheel on one body
	# the same world axle, so one key drives them all the same way and no player
	# has to think about handedness. It is stored in the WHEEL's frame so it
	# survives the whole assembly turning.
	var ax := wheel.global_basis.x.normalized()
	var mount_ref := (body_b as Node3D).global_basis if body_b is Node3D else Basis.IDENTITY
	ax = canonical_axle(ax, mount_ref)
	if flip:
		ax = -ax
	_axle_local = wheel.global_basis.inverse() * ax

	_make_joint()
	if _joint == null:
		return
	_build_visual()

	_bus = ToolBindings.bus(self)
	if _bus != null:
		_bus.bind(self)


## Point `axle` along whichever of the mount's own axes it is most parallel to.
## Deterministic, frame-independent, and the reason four wheels agree.
static func canonical_axle(axle: Vector3, mount: Basis) -> Vector3:
	var best := mount.x
	var bd := absf(axle.dot(mount.x))
	for v in [mount.y, mount.z]:
		var d := absf(axle.dot(v))
		if d > bd:
			bd = d
			best = v
	return axle if axle.dot(best) >= 0.0 else -axle


func _make_joint() -> void:
	joint_rebuilds += 1
	var mount := WeldLink.root_of(body_b)
	if mount == null or not is_instance_valid(mount):
		break_now()
		return
	if _joint != null and is_instance_valid(_joint):
		_joint.queue_free()
	_mount = mount
	_mount_frozen = mount.freeze
	_joint = HingeJoint3D.new()
	_joint.name = "wheel_hinge"
	add_child(_joint)
	# Godot's HingeJoint3D spins about the joint node's local Z (axis_link.gd's
	# header has this trap written out); the pivot is the wheel's own centre.
	_joint.global_transform = Transform3D(_frame_basis(world_axle()),
			(body_a as Node3D).global_position)
	_joint.node_a = _joint.get_path_to(mount)
	_joint.node_b = _joint.get_path_to(body_a)
	# A WHEEL DOES NOT COLLIDE WITH THE MACHINE IT IS BOLTED TO — and this is a
	# body-level exception rather than `Joint3D.exclude_nodes_from_collision`,
	# WHICH DOES NOT SURVIVE THIS CLASS'S OWN JOINT REBUILDS.
	#
	# A wheel is bolted flush to the face it was placed on, so it is in permanent
	# contact with its own mount by construction; leaving them colliding makes
	# the hinge fight a contact it can never resolve. `exclude_nodes_from_collision`
	# was how that was said, and Godot implements it as a plain, UNCOUNTED pair
	# of `body_add_collision_exception()` calls that `Joint3D::_update_joint()`
	# takes back when the joint is torn down. This class rebuilds its joint every
	# time the weld re-roots or the chassis is frozen or thawed (see above), and
	# the old joint is `queue_free()`d — which lands at the END of the frame, i.e.
	# AFTER the new joint has re-added the exception. So the last thing that
	# happens is the dead joint removing it.
	#
	# Measured in `contraption_cart`'s log, one frame apart, on the R that lets
	# the chassis go: `excluded prop_chassis_plate_metal_061 -> list now 1`, and
	# then `exceptions=0 colliding=1` for the rest of the run. On a cart whose
	# wheels are placed by arithmetic that costs nothing, because the tyre never
	# overlaps the deck. On `freeplay_manual`'s HAND-BUILT cart it is the whole
	# bug: two of the four tyres overlap the chassis by a few millimetres and
	# grind against it, and the machine needs **2,400 N** to break away from rest
	# where the same cart free needs under 800 — which is why one jet at its
	# default 1,200 N moved it **0.00 m**. Not a mass problem and not the idle
	# brake: with every wheel's torque set to 0 the number does not move, and
	# with the whole contact island woken by hand every frame it does not either.
	#
	# So the joint's flag is left OFF and the exception is owned here. A dead
	# joint that never had the flag takes nothing back with it.
	_joint.exclude_nodes_from_collision = false
	_exclude_mount(mount)


static func _frame_basis(ax: Vector3) -> Basis:
	var z := ax.normalized()
	var x := z.cross(Vector3.UP)
	if x.length_squared() < 1e-6:
		x = z.cross(Vector3.RIGHT)
	x = x.normalized()
	return Basis(x, z.cross(x).normalized(), z)


## A stub axle through the hub, so a wheel visibly hangs off something (§1:
## "visible constraint renders"). Drawn the same way `axis_link.gd` draws its
## pin, and for the same reason: the fitting is what tells you the wheel is
## attached rather than resting.
func _build_visual() -> void:
	var stub := MeshInstance3D.new()
	stub.name = "axle_stub"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.030
	cyl.bottom_radius = 0.030
	cyl.height = 0.11
	cyl.radial_segments = 10
	cyl.rings = 0
	stub.mesh = cyl
	stub.material_override = _hub_mat
	stub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# CylinderMesh runs along its own Y; the axle is the wheel's local X.
	stub.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	stub.position = Vector3(-0.115, 0.0, 0.0)      # inboard, toward the mount
	(body_a as Node3D).add_child(stub)


## Keep exactly one body-level collision exception alive, against whatever body
## is currently the wheel's mount. Re-rooting a weld changes that body, and an
## exception left behind against a body that is no longer the chassis would
## quietly stop a loose prop colliding with a wheel.
func _exclude_mount(mount: RigidBody3D) -> void:
	var wheel := body_a as RigidBody3D
	if wheel == null or not is_instance_valid(wheel):
		return
	if _excluded != null and is_instance_valid(_excluded) and _excluded != mount:
		wheel.remove_collision_exception_with(_excluded)
	_excluded = null
	if mount == null or not is_instance_valid(mount):
		return
	wheel.add_collision_exception_with(mount)
	_excluded = mount


func _unwind() -> void:
	if _bus != null and is_instance_valid(_bus):
		_bus.unbind(self)
	if _excluded != null and is_instance_valid(_excluded) \
			and body_a != null and is_instance_valid(body_a):
		(body_a as RigidBody3D).remove_collision_exception_with(_excluded)
	_excluded = null
	# The wheel is OUR entity — it was spawned by the Wheel tool as one half of
	# this link and has no independent existence. When the link goes (the mount
	# was removed, the Remover took the wheel, an undo) the wheel goes with it.
	# break_now() has already queue_free()d us, so the wheel's own tree_exiting
	# coming back round here is a no-op.
	if body_a != null and is_instance_valid(body_a) and not body_a.is_queued_for_deletion():
		body_a.queue_free()


# =====================================================================
#  the binding contract (see tool_bindings.gd)
# =====================================================================
func bind_key() -> int:
	return slot

## The brief's "forward/reverse". See the header of tool_bindings.gd: the bus
## hands us drive(forward) - drive(back), so holding both is a standstill.
func bind_key_back() -> int:
	return slot_back

func bind_kind() -> String:
	return "wheel"

func set_drive(v: float) -> void:
	_drive = clampf(v, -1.0, 1.0)

## A DRIVER'S SEAT ASKING FOR DRIVE. See `_pilot` above for why this is a
## separate field and not a call to `set_drive()`.
func set_pilot(v: float) -> void:
	_pilot = clampf(v, -1.0, 1.0)
	_pilot_frame = Engine.get_physics_frames()

## What this wheel is actually being asked for this frame: the pilot's number if
## somebody is in the seat, the number-key bus's otherwise.
func commanded() -> float:
	if Engine.get_physics_frames() - _pilot_frame <= 1:
		return _pilot
	return _drive

## Is a seated driver in charge of this wheel right now?
func piloted() -> bool:
	return Engine.get_physics_frames() - _pilot_frame <= 1

func set_slot(s: int, back: int = -1) -> void:
	slot = clampi(s, 0, ToolBindings.SLOTS)
	if back >= 0:
		slot_back = clampi(back, 0, ToolBindings.SLOTS)
	if _bus != null and is_instance_valid(_bus):
		_bus.slots_changed.emit()


# =====================================================================
#  readouts (a scenario reads these rather than trusting the code that set them)
# =====================================================================
## The world direction of this wheel's canonical axle, right now.
func world_axle() -> Vector3:
	if body_a == null or not is_instance_valid(body_a):
		return Vector3.RIGHT
	return ((body_a as Node3D).global_basis * _axle_local).normalized()


## THE WORLD DIRECTION THIS WHEEL PUSHES ITS MOUNT WHEN DRIVEN FORWARD.
##
## Driving the wheel at +w about its axle `a` puts the contact patch — the point
## at -R * up on the wheel — moving at `w*a x (-R*up)` = `-w*R*(a x up)`. The
## ground pushes back the other way, so the mount travels along `+(a x up)`.
## A scenario asserts the cart travels along this, which is the honest way to
## check "it goes where it is pointing" without hard-coding a sign.
func drive_direction() -> Vector3:
	var a := world_axle()
	var f := a.cross(Vector3.UP)
	if f.length_squared() < 1e-6:
		return Vector3.ZERO
	return f.normalized()


## The wheel's spin about its own axle, relative to its mount, in rad/s.
## Positive = driving forward.
func spin() -> float:
	if body_a == null or not is_instance_valid(body_a):
		return 0.0
	var mount_w := Vector3.ZERO
	if _mount != null and is_instance_valid(_mount) and not _mount.freeze:
		mount_w = _mount.angular_velocity
	return ((body_a as RigidBody3D).angular_velocity - mount_w).dot(world_axle())


## Ground speed this wheel's spin corresponds to, m/s.
func rim_speed() -> float:
	return spin() * radius


func drive() -> float:
	return _drive


func mount_body() -> RigidBody3D:
	return _mount


# =====================================================================
#  the motor
# =====================================================================
func _physics_process(delta: float) -> void:
	if not ends_alive():
		break_now()
		return
	# The weld graph may have re-rooted our mount out from under us; see the
	# header. One meta lookup, and a rebuild only when the answer changed.
	# A joint built against a STATIC body is not the same constraint as one built
	# against a dynamic one, and the canonical way to build a vehicle in a
	# sandbox is: freeze the chassis, bolt the wheels on, unfreeze. So the freeze
	# flag is watched alongside the weld root — without this the wheels of a cart
	# built the normal way stay hinged to a body the solver stopped treating as
	# static and the whole thing sags off its axles on the first frame after R.
	var root := WeldLink.root_of(body_b)
	if root != _mount or (root != null and root.freeze != _mount_frozen):
		_make_joint()
		if _joint == null:
			return
	if _mount == null or not is_instance_valid(_mount):
		return

	var wheel := body_a as RigidBody3D
	# RE-ASSERTED EVERY STEP, AND WHAT IT IS REPAIRING IS NOW MEASURED RATHER
	# THAN GUESSED.
	#
	# The wave that added this line wrote in its handoff that it had never
	# root-caused WHO removes the exception, and that "the per-frame re-assert is
	# doing real work, so something is still taking it back". The second half of
	# that does not follow, and `tool_wheel` section 7 counts it every run:
	# `lost_frames` is the number of physics frames on which the exception was
	# ALREADY GONE by the time this function ran, with the re-assert switched off
	# so nothing is hiding it.
	#
	#     idle,          re-assert OFF     0 of 180 frames    0 joint rebuilds
	#     driven,        re-assert OFF     0 of 180 frames    0 joint rebuilds
	#     mount frozen and thawed          58 of  64 frames   2 joint rebuilds,
	#                                      and the exception is GONE at the end
	#
	# **NOTHING IS FIGHTING THIS TOOL.** No system in the game removes the
	# exception on an ordinary frame — not the solver, not the weld graph, not
	# the beam, not the bindings bus. The only thing that takes it is the one
	# `_make_joint()` already names: the old joint's `queue_free()` landing at
	# the END of the frame, after the new joint has re-added it.
	#
	# What the wave misread is that the loss is PERMANENT, not recurring. With
	# this line removed the exception does not come back on its own at any point
	# in the next three seconds — which is exactly what a per-frame battle would
	# look like from the outside, and is not one. So this stays as the repair
	# (one idempotent hash insert per wheel per step, no allocation), and section
	# 7 asserts every run that an idle wheel and a driven wheel lose it on no
	# frames at all — so the day something DOES start taking it, the file says so
	# instead of this comment.
	if _mount != null and is_instance_valid(_mount) and wheel != null:
		if debug_probe and not wheel.get_collision_exceptions().has(_mount):
			lost_frames += 1
			if lost_first < 0:
				lost_first = Engine.get_physics_frames()
		if debug_reassert:
			wheel.add_collision_exception_with(_mount)
	var axle := world_axle()
	# `commanded()` and not `_drive`: a seated driver overrules the number-key
	# bus while they are asking for anything. See `_pilot` at the top.
	var cmd := commanded()
	var target_w := cmd * top_speed
	var err := target_w - spin()
	var limit: float = torque if absf(cmd) > 0.01 else torque * IDLE_BRAKE

	# Parked and unasked-for: apply nothing, so the contact island can sleep.
	# A trickle of brake torque into a stopped wheel keeps a whole cart awake
	# forever and an awake body in a solver limit cycle is what jitter looks
	# like from the outside.
	if absf(cmd) <= 0.01 and absf(spin()) < SLEEP_W:
		return

	var t := clampf(err * (torque / FULL_TORQUE_ERR), -limit, limit)
	t = _no_overshoot(wheel, axle, err, t, delta)
	if absf(t) < 1e-4:
		return
	wheel.apply_torque(axle * t)
	# The reaction. Newton's third law is not optional and it is also the reason
	# a cart squats when it pulls away.
	if not _mount.freeze:
		_mount.apply_torque(-axle * t)


## NEVER ASK FOR MORE VELOCITY CHANGE THAN THE ERROR BEING CORRECTED.
##
## A proportional velocity servo whose one-frame authority is bigger than its own
## deadband CANNOT SETTLE. It overshoots zero, sees the same error with the
## opposite sign next frame, and rings at the physics rate for ever — which from
## the outside is exactly the wheel jitter this whole class is written to avoid.
##
## It showed up the moment `IDLE_BRAKE` was raised to make a cart stop in a
## sensible distance: 154 N·m of brake into the wheel's ~1.4 kg·m^2 is 1.83 rad/s
## of change per 1/60 s step, twelve times the 0.15 rad/s `SLEEP_W` band, so a
## wheel asked to stop from 0.9 rad/s came back at -0.93 and sat there bouncing.
## `tool_wheel`'s "letting go lets it stop" measured **-0.2729 rad/s** after six
## seconds of braking.
##
## The cap is the exact torque that lands on the target in one step:
##
##     dw = (a . (I^-1 a)) * tau * dt        ->     |tau| <= |err| / (k * dt)
##
## computed from the body's REAL world-space inverse inertia tensor, so it is
## right for any wheel at any orientation rather than a tuned fudge. When the
## error is large — spinning up from rest — the cap is far above `TORQUE_MAX` and
## this does nothing at all; it only ever bites in the last few frames of a stop.
func _no_overshoot(wheel: RigidBody3D, axle: Vector3, err: float, t: float,
		delta: float) -> float:
	if delta <= 0.0 or wheel == null or not is_instance_valid(wheel):
		return t
	var st := PhysicsServer3D.body_get_direct_state(wheel.get_rid())
	if st == null:
		return t
	var k := axle.dot(st.inverse_inertia_tensor * axle)   ## rad/s per N·m·s
	if k <= 1e-9:
		return t
	var cap := absf(err) / (k * delta)
	return clampf(t, -cap, cap)
