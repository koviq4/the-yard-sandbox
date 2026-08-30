extends ToolConstraint
class_name HoverLink

## A HOVERBALL BOLTED TO A PROP — it holds whatever it is on at a height you set,
## and the number keys move that height while you are flying.
##
## `body_a` is the hoverball entity, `body_b` is the prop it was placed on.
##
## ---------------------------------------------------------------------------
## IT IS WELDED, LIKE THE THRUSTER AND THE WING
## ---------------------------------------------------------------------------
## `WeldLink.weld()` merges the ball into the prop's group, so the lift is
## applied to `WeldLink.root_of()` — the body the solver simulates — AT THE
## BALL'S OWN POSITION. That offset is not an implementation detail, it is the
## whole behaviour: one ball on the corner of a crate tips it and hangs it off
## that corner; four balls at four corners hold a platform level; and none of
## that had to be written, because applying a force at an offset is a torque.
##
## ---------------------------------------------------------------------------
## THE CONTROLLER, AND WHY IT CANNOT BE A CATAPULT
## ---------------------------------------------------------------------------
## An earlier wave's balloon shipped a damper that was, at one end of its
## setting range, an energy SOURCE: the coefficient was sized for the whole
## balloon-plus-load oscillator but applied to the balloon alone, so a 5 kg
## balloon on a 75 kg crate integrated at `c*dt/m = 1.97` — one step from
## divergence — and the pair flung itself to y = 79 m and y = -73 m in about a
## second. `balloon_link.gd`'s `_damping()` carries the measurement. The lesson
## is not "clamp the damper"; it is **size the force against the mass it is
## actually applied to**.
##
## So this controller is written in terms of the mass it is really pushing:
##
##     share = root.mass / (number of hoverballs on that root)
##     err   = target_height - ball_height
##     F     = share * (g + KP*err - KD*v_y)      KP = W^2, KD = 2*zeta*W
##
## `share` is the whole point. The `g` term makes a ball at its target hold
## exactly its portion of the machine's weight, so the equilibrium is the
## height you set and not some balance point that moves with the load — put a
## crate on a hovering platform and it settles back to the same height. And
## because the force is proportional to the mass it acts on, the acceleration
## the machine sees is `g + KP*err - KD*v` REGARDLESS of what it weighs: a
## 13 kg crate and a 1,149 kg road slab settle in the same time, with the same
## damping, with nothing re-tuned. The only thing mass changes is whether the
## force clips against the `lift` setting.
##
## The stability bound falls out of the same substitution. The damping force on
## the root is `share*KD*v = (m_root/n)*KD*v`, so what the integrator sees is
## `KD/n` — and explicit integration is unconditionally unstable past
## `KD*dt/n = 2`. At the shipped `W = 2.4` and `zeta` up to 2.5 that is
## `KD = 12`, i.e. `KD*dt = 0.20` with one ball, a factor of ten of margin. The
## clamp below is still there, and `contraption_hover` asserts the ratio every
## run, because the balloon's number was also comfortable until somebody moved
## a setting.
##
## ---------------------------------------------------------------------------
## THE HEIGHT IS ABOVE THE GROUND UNDER IT, NOT ABOVE THE WORLD ORIGIN
## ---------------------------------------------------------------------------
## Measured off a real downward ray at build time. "Four metres up" has to mean
## four metres of air under you or the setting is a coordinate rather than a
## height, and the Yard's grass, plaza and building roofs are all at different
## heights. It is latched at placement rather than re-measured every frame: a
## ball that re-levelled itself as it passed over the pond would be an autopilot,
## and a machine that climbed on its own every time it crossed the plaza's 0.2 m
## lip would be unflyable.

const KIND := "hover"

const HEIGHT_MIN := 0.5            ## metres above the ground under it
const HEIGHT_MAX := 60.0
const HEIGHT_STEP := 0.5
## Head height plus a bit: high enough that a hovering platform is plainly
## flying rather than resting, low enough to walk under and to get back onto.
const HEIGHT_DEFAULT := 4.0

const LIFT_MIN := 20.0             ## kg it can hold up
const LIFT_MAX := 1500.0
const LIFT_STEP := 25.0
## =====================================================================
##  THE DEFAULT IS SET AGAINST THE LIBRARY, LIKE THE JET'S AND THE BALLOON'S
## =====================================================================
## Two things a player bolts one of these to, and the number has to clear both:
##
##   * **The game's own crate.** `prop_crate_wood` is 74.83 kg and the ball is
##     another 5.20, so holding one up takes 784 N = 80 kg of lift. A default
##     that could not do that would teach the player the tool is broken, which
##     is exactly the fault `ThrusterLink.POWER_DEFAULT` was raised to fix.
##   * **The headroom a controller needs.** The force is not `weight`, it is
##     `share*(g + KP*err - KD*v)`, and on a ball switched on two metres below
##     its target `KP*err` is `5.76*2 = 11.5 m/s^2` — MORE than g. A cap sized
##     to the weight alone would clip the whole transient and the thing would
##     crawl up to its height instead of rising to it.
##
## 240 kg is 3.0x the crate-plus-ball figure, which covers both: it lifts three
## crates at a standstill and still has 2.9 m/s^2 of acceleration in hand on
## one. `tests/scenarios/contraption_hover.gd` asserts both RATIOS rather than
## the number, so changing the crate's mass or the ball's re-checks this
## constant instead of silently unbalancing it.
const LIFT_DEFAULT := 240.0

const DAMP_MIN := 0.3              ## zeta
const DAMP_MAX := 2.5
const DAMP_STEP := 0.1
## Just under critical. Deadbeat (1.0) reads as a lift; a hair of overshoot
## reads as a thing holding itself up. The same argument, and the same value,
## `BalloonLink.ZETA` makes.
const DAMP_DEFAULT := 0.92

## Natural frequency of the height loop, rad/s. 2.4 puts the settling time
## (four time constants at critical damping) at about 1.7 s, which is fast
## enough that changing the height with a number key feels connected and slow
## enough that a 1,149 kg road slab does not snatch.
const OMEGA := 2.4
## Metres per second the height moves while a number key is held. 3.0 crosses
## the useful range in a few seconds and is slower than the loop can follow, so
## the machine tracks the key rather than chasing it.
const CLIMB_RATE := 3.0
## WHAT THE BALL CAN PUSH, quoted the way the setting is quoted: a rating in
## kilogrammes times Earth's g. It is a property of the HARDWARE and does not
## move when the world's gravity does — a ball that can push 2,450 N pushes
## 2,450 N on the moon too, which is why a hoverball lifts MORE there rather
## than the same.
const GRAVITY := 9.8

## ...AND WHAT IT HAS TO HOLD UP AGAINST, which is not the same number and is
## not a constant at all. `scripts/world/world_gravity.gd` landed beside this
## wave with a settings panel that scales the whole world's g, and its own
## header names `HoverLink.GRAVITY` as one of two places that had not been told.
## The loop below compensates for real gravity and then adds the PD term, so
## reading it live is the difference between a hoverball that holds its height
## on the moon and one that fires the machine into the sky.
static func world_gravity() -> float:
	return WorldGravity.world_g()
## The integrator's hard ceiling on the damping term. See the header: this is
## `KD*dt/n < 2` written as a coefficient, with the same margin the balloon's
## clamp has, and it never engages at any setting this tool offers.
const DAMP_CEILING := 1.6

var height := HEIGHT_DEFAULT       ## metres above the ground under it
var lift_kg := LIFT_DEFAULT
var damping := DAMP_DEFAULT
var slot := 1                      ## number key that raises it
var slot_back := 2                 ## ...and the one that lowers it

var _weld: WeldLink
var _bus: ToolBindings
var _root: RigidBody3D
var _local := Transform3D.IDENTITY
var _ball_local := Vector3.ZERO
var _ground := 0.0                 ## world y of the ground under it, at build
var _target := 0.0                 ## world y the ball is being held at
var _drive := 0.0
var _fx: HoverFx

## Live readouts — what was ACTUALLY applied on the last physics step.
var last_force := 0.0              ## newtons
var last_err := 0.0                ## metres, target minus actual
var last_vy := 0.0
var last_clipped := false          ## did the `lift` setting bite?


# =====================================================================
#  construction
# =====================================================================
static func mount(ball: RigidBody3D, prop: RigidBody3D, host: Node,
		h: float, kg: float, zeta: float, key: int, key_back: int) -> HoverLink:
	if ball == null or prop == null or ball == prop:
		return null
	if not is_instance_valid(ball) or not is_instance_valid(prop):
		return null
	var l := HoverLink.new()
	l.kind = KIND
	l.name = "hover_link"
	l.height = clampf(h, HEIGHT_MIN, HEIGHT_MAX)
	l.lift_kg = clampf(kg, LIFT_MIN, LIFT_MAX)
	l.damping = clampf(zeta, DAMP_MIN, DAMP_MAX)
	l.slot = clampi(key, 0, ToolBindings.SLOTS)
	l.slot_back = clampi(key_back, 0, ToolBindings.SLOTS)
	l.attach(ball, prop, host)
	return l


func _build() -> void:
	var b := body_a as RigidBody3D
	if b == null or body_b == null:
		break_now()
		return
	_ball_local = ToolEntity.point(ToolEntity.id_of(b), "ball_local", Vector3.ZERO)
	_weld = WeldLink.weld(b, body_b as RigidBody3D, self)
	if _weld == null:
		break_now()
		return
	_recache()
	_ground = _ground_under(ball_position())
	_target = _ground + height

	_fx = HoverFx.new()
	_fx.name = "field"
	b.add_child(_fx)

	_bus = ToolBindings.bus(self)
	if _bus != null:
		_bus.bind(self)


func _unwind() -> void:
	if _bus != null and is_instance_valid(_bus):
		_bus.unbind(self)
	if _weld != null and is_instance_valid(_weld):
		_weld.break_now()
	if body_a != null and is_instance_valid(body_a) and not body_a.is_queued_for_deletion():
		body_a.queue_free()


func _recache() -> void:
	_root = WeldLink.root_of(body_a)
	if _root == null or not is_instance_valid(_root):
		return
	_local = _root.global_transform.affine_inverse() \
			* (body_a as Node3D).global_transform


## The height of whatever is under a point, by a real ray. Falls back to the
## plaza rather than to zero: a ball placed over the pond or off the edge of the
## map must not decide the ground is at the world origin.
func _ground_under(from: Vector3) -> float:
	if not is_inside_tree():
		return Yard.PLAZA_Y
	var q := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.5,
			from - Vector3.UP * 120.0)
	q.exclude = _exclusions()
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return Yard.PLAZA_Y
	return (hit["position"] as Vector3).y


## The machine itself, so the ray measures the GROUND and not the crate the ball
## is bolted to.
func _exclusions() -> Array[RID]:
	var out: Array[RID] = []
	if _root != null and is_instance_valid(_root):
		out.append(_root.get_rid())
		for m in WeldLink.group_of(_root):
			if m is PhysicsBody3D and is_instance_valid(m):
				out.append((m as PhysicsBody3D).get_rid())
	return out


# =====================================================================
#  the binding contract (see tool_bindings.gd)
# =====================================================================
func bind_key() -> int:
	return slot

func bind_key_back() -> int:
	return slot_back

func bind_kind() -> String:
	return "hover"

## -1, 0 or +1, every physics frame. It moves the TARGET rather than adding
## force: a key that added thrust would make the machine climb for as long as it
## was held and then fall back, which is a thruster. This is a height you set
## and the machine holds, so the key is a winch and not a throttle — and letting
## go leaves it exactly where it was, in the air, which is the behaviour that
## makes a hovering platform useful.
func set_drive(v: float) -> void:
	_drive = clampf(v, -1.0, 1.0)

func set_slot(s: int, back: int = -1) -> void:
	slot = clampi(s, 0, ToolBindings.SLOTS)
	if back >= 0:
		slot_back = clampi(back, 0, ToolBindings.SLOTS)
	if _bus != null and is_instance_valid(_bus):
		_bus.slots_changed.emit()


# =====================================================================
#  readouts
# =====================================================================
func pose() -> Transform3D:
	if _root != null and is_instance_valid(_root):
		return _root.global_transform * _local
	if body_a != null and is_instance_valid(body_a):
		return (body_a as Node3D).global_transform
	return Transform3D.IDENTITY

func ball_position() -> Vector3:
	return pose() * _ball_local

## The world height it is holding.
func target_y() -> float:
	return _target

## ...and the same thing as the setting reads: metres of air under it.
func target_height() -> float:
	return _target - _ground

func height_now() -> float:
	return ball_position().y - _ground

func ground_y() -> float:
	return _ground

func force_newtons() -> float:
	return last_force

## 0..1 — how much of the `lift` setting is being spent right now. This is what
## `hover_fx.gd` draws the downwash from, so the picture and the number are one
## quantity.
func effort() -> float:
	return clampf(last_force / maxf(lift_kg * GRAVITY, 1.0), 0.0, 1.0)

func clipped() -> bool:
	return last_clipped

func driven_body() -> RigidBody3D:
	return _root

func set_height(h: float) -> void:
	height = clampf(h, HEIGHT_MIN, HEIGHT_MAX)
	_target = _ground + height

func set_lift(kg: float) -> void:
	lift_kg = clampf(kg, LIFT_MIN, LIFT_MAX)


## How many hoverballs are holding up the same machine. The load is shared
## between them, which is what lets four on a platform behave like one on a
## crate. Counted rather than cached: a player bolts the fourth one on while the
## other three are already flying.
func siblings() -> int:
	if _root == null or not is_instance_valid(_root) or not is_inside_tree():
		return 1
	var n := 0
	for c in get_tree().get_nodes_in_group(ToolConstraint.GROUP):
		var h := c as HoverLink
		if h != null and is_instance_valid(h) and h.driven_body() == _root:
			n += 1
	return maxi(n, 1)


# =====================================================================
#  the controller
# =====================================================================
func _physics_process(delta: float) -> void:
	if not ends_alive():
		break_now()
		return
	var root := WeldLink.root_of(body_a)
	if root != _root:
		_recache()
	if _root == null or not is_instance_valid(_root):
		return

	# The key is a winch on the height, not a throttle on the force.
	if absf(_drive) > 0.01:
		height = clampf(height + _drive * CLIMB_RATE * delta,
				HEIGHT_MIN, HEIGHT_MAX)
		_target = _ground + height

	if _root.freeze:
		last_force = 0.0
		return

	var p := ball_position()
	# The velocity OF THE MACHINE AT THE BALL, not of the machine's origin, so a
	# platform that is rocking has its rocking damped rather than its average.
	var v := _root.linear_velocity \
			+ _root.angular_velocity.cross(p - _root.global_position)
	last_err = _target - p.y
	last_vy = v.y

	var share := _root.mass / float(siblings())
	var kp := OMEGA * OMEGA
	var kd := 2.0 * damping * OMEGA
	# See the header. Never engages at any setting this tool offers; it is here
	# so that raising OMEGA or DAMP_MAX cannot quietly make a catapult.
	if delta > 0.0:
		kd = minf(kd, DAMP_CEILING * float(siblings()) / delta)
	var want := share * (world_gravity() + kp * last_err - kd * last_vy)
	var cap := lift_kg * GRAVITY
	last_clipped = want > cap or want < 0.0
	last_force = clampf(want, 0.0, cap)
	if last_force <= 0.001:
		return
	# A HOVERING MACHINE MUST NOT BE PARKED BY THE ISLAND HEURISTIC. A body the
	# solver has put to sleep does not integrate the force below, so a platform
	# that reached its height and went quiet would simply stop being held up.
	_root.sleeping = false
	_root.apply_force(Vector3.UP * last_force, p - _root.global_position)


func _process(_d: float) -> void:
	if _fx == null or not ends_alive():
		return
	_fx.set_field(ball_position(), _target, _ground, effort(), last_clipped)
