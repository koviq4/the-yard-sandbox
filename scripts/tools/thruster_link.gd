extends ToolConstraint
class_name ThrusterLink

## A THRUSTER BOLTED TO A PROP — the mount, the force, the flame, and its seat on
## the number-key bus.
##
## `body_a` is the thruster entity, `body_b` is the prop it was placed on.
##
## ---------------------------------------------------------------------------
## IT IS WELDED, AND THAT IS WHY IT IS ONLY THIRTY LINES OF PHYSICS
## ---------------------------------------------------------------------------
## A thruster is rigidly attached to what it pushes, so it uses the weld system
## rather than a joint of its own: `WeldLink.weld()` merges the thruster into the
## prop's group exactly as if a player had welded them, which buys three things
## for free and none of them are re-implemented here.
##
##   * **Zero drift.** weld_link.gd's whole argument — a welded member is a rigid
##     offset of one transform, so a thruster cannot slowly rotate on its mount
##     and start pushing somewhere else. On a spinner at 20 rad/s that matters
##     more than anywhere else in the game.
##   * **The force goes to the right body.** Thrust is applied to
##     `WeldLink.root_of()`, i.e. to whatever the solver actually simulates for
##     the whole assembly, at the thruster's own world position — which is what
##     makes a thruster on the end of an arm a TORQUE and one through the centre
##     of mass a shove. Nothing had to be written for that; it is what applying a
##     force at an offset means.
##   * **Blowing a contraption apart works.** Dynamite breaks welds within its
##     radius, and a thruster whose weld is broken becomes a loose rocket that
##     flies off on its own, still burning, because `root_of()` then returns the
##     thruster itself. That is emergent, not special-cased.
##
## ---------------------------------------------------------------------------
## THE FLAME FIRES ONE WAY AND THE FORCE PUSHES THE OTHER
## ---------------------------------------------------------------------------
## The exhaust leaves along the thruster's local +X, which `place_tool.gd` has
## aligned with the surface normal — so the flame comes OUT of the face you stuck
## it on, and the force is `-X`, INTO that face. Stick one on the underside of a
## crate and the crate goes up. That is Newton's third law made visible, and it
## is the only rule a player needs to predict what a thruster will do before
## placing it: the ghost shows which way the nozzle points.
##
## ---------------------------------------------------------------------------
## THE POSE IS CACHED IN THE ROOT'S FRAME, NOT READ OFF THE THRUSTER NODE
## ---------------------------------------------------------------------------
## A welded member's node is driven by a `RemoteTransform3D` hanging off the
## root, so its `global_transform` is one step behind the body the solver moved.
## At walking pace that is nothing; on a spinner turning at 20 rad/s it is 19
## degrees of thrust direction error every frame, which would make the "spins
## about the expected axis" claim quietly false. So the thruster's pose is stored
## ONCE relative to the root and recomposed from the root's live transform every
## physics frame, which is exact.

const KIND := "thruster"

const POWER_MIN := 50.0
const POWER_MAX := 2500.0
const POWER_STEP := 50.0
## =====================================================================
##  THE DEFAULT IS SET AGAINST THE OTHER TOOLS, NOT AGAINST A NICE NUMBER
## =====================================================================
## It was 450 N, chosen as "lifts 45 kg on its own", and 45 kg is not a number
## this game contains. Two of the three things a player bolts a jet to beat it:
##
##   * **The game's own crate.** `prop_crate_wood` is 74.83 kg and the thruster
##     entity is another 6.79, so hovering it takes **800 N**. At 450 the jet
##     stuck to the bottom of a crate did not lift the crate — the same failure
##     the Balloon tool had at 120 kg of lift and for the same reason: the
##     default was set against an idea rather than against the library.
##   * **A four-wheel cart.** `WheelLink.IDLE_BRAKE` is 0.22 of `TORQUE_DEFAULT`
##     180 N*m, which through a 0.30 m tyre is 132 N per wheel and **528 N**
##     across four of them, in the opposite direction, the moment the cart is
##     rolling. 450 N against 528 N is a jet that starts the cart and is then
##     held still by its own vehicle. `freeplay_manual` measured it: **0.27 m in
##     2.5 s at 450 N against 5.42 m at 1500 N**, same jet, same face — and the
##     manual had to tell you to wind the power up before placing it, which is a
##     manual apologising for a default.
##
## 1200 N clears both with margin and neither by accident:
##
##     vs the crate     1200 / 800  = 1.50x   -> ~4.9 m/s^2 of climb
##     vs four brakes   1200 / 528  = 2.27x   -> ~1.8 m/s^2 on a 370 kg cart
##
## `tests/scenarios/tool_defaults.gd` asserts both RATIOS, not both numbers, so
## changing `IDLE_BRAKE`, `TORQUE_DEFAULT`, the wheel radius or the crate's mass
## re-checks this constant rather than silently unbalancing it. `-`/`=` still
## reach 50 N (24 presses down) and 2500 N (26 up), so the adjustment is where it
## always was — but the default no longer reads as a broken tool.
const POWER_DEFAULT := 1200.0
## THE POWER THE FLAME WAS TUNED AT, AND IT IS NOT `POWER_DEFAULT`.
##
## `thruster_fx.gd` scales the flame as `sqrt(power / reference)` so that a
## 2,000 N jet and a 200 N one do not draw the same candle (hard rule 6 applied
## to a number in a menu), and `CORE_LEN` — 0.55 m of cone — is the length that
## was eyeballed against a real frame at 450 N.
##
## That reference used to BE `POWER_DEFAULT`, which meant the default jet always
## drew exactly the tuned flame and everything else was drawn relative to
## whatever the default happened to be. Raising the default from 450 N to 1200 N
## therefore shrank every jet in the game by sqrt(450/1200) = 0.61x without
## anybody asking for it: `tool_thruster`'s 1400 N rig went from **578 warm
## pixels on the screen to 190**, against a bar of 200, and the flame's whole
## settable range compressed from 0.45..2.36 to 0.45..1.44. A tuning constant
## that moves when a balance constant moves is not a tuning constant.
##
## So it is its own number now, pinned to the frame it was tuned against. The
## default jet draws sqrt(1200/450) = 1.63x the reference cone, which is what a
## 1200 N jet should look like next to a 450 N one.
const FX_REFERENCE_N := 450.0
## How fast the jet spools up and down, 1/s. Not zero: an instant on/off looks
## like a light switch rather than a motor, and a step change in force on a
## contraption at rest is a kick the solver has to absorb in one frame.
const SPOOL_UP := 9.0
const SPOOL_DOWN := 6.0

var power := POWER_DEFAULT
var slot := 1

var _weld: WeldLink
var _fx: ThrusterFx
var _bus: ToolBindings
var _root: RigidBody3D
var _local := Transform3D.IDENTITY   ## the thruster's pose in the root's frame
var _nozzle_local := Vector3.RIGHT
var _drive := 0.0
var _throttle := 0.0                 ## the spooled value the flame and force use
var _jet_sfx: AudioStreamPlayer3D = null   ## §7's looping filtered noise


# =====================================================================
#  construction
# =====================================================================
static func mount(thruster: RigidBody3D, prop: RigidBody3D, host: Node,
		slot_key: int, newtons: float) -> ThrusterLink:
	if thruster == null or prop == null or thruster == prop:
		return null
	if not is_instance_valid(thruster) or not is_instance_valid(prop):
		return null
	var l := ThrusterLink.new()
	l.kind = KIND
	l.name = "thruster_link"
	l.slot = clampi(slot_key, 0, ToolBindings.SLOTS)
	l.power = clampf(newtons, POWER_MIN, POWER_MAX)
	l.attach(thruster, prop, host)
	return l


func _build() -> void:
	var t := body_a as RigidBody3D
	if t == null or body_b == null:
		break_now()
		return
	_nozzle_local = ToolEntity.point(ToolEntity.id_of(t), "nozzle_local",
			Vector3(0.17, 0.0, 0.0))
	_weld = WeldLink.weld(t, body_b as RigidBody3D, self)
	if _weld == null:
		break_now()
		return
	_recache()

	_fx = ThrusterFx.new()
	_fx.name = "jet"
	t.add_child(_fx)

	_bus = ToolBindings.bus(self)
	if _bus != null:
		_bus.bind(self)


## Re-derive the thruster's pose in whatever body the solver now simulates for
## it. Called at build time and whenever the weld graph re-roots underneath us.
func _recache() -> void:
	_root = WeldLink.root_of(body_a)
	if _root == null or not is_instance_valid(_root):
		return
	_local = _root.global_transform.affine_inverse() \
			* (body_a as Node3D).global_transform


func _unwind() -> void:
	if _bus != null and is_instance_valid(_bus):
		_bus.unbind(self)
	if _weld != null and is_instance_valid(_weld):
		_weld.break_now()
	# The thruster is OUR entity, spawned as one half of this link; it has no
	# independent existence, so it goes when the link goes.
	if body_a != null and is_instance_valid(body_a) and not body_a.is_queued_for_deletion():
		body_a.queue_free()


# =====================================================================
#  the binding contract (see tool_bindings.gd)
# =====================================================================
func bind_key() -> int:
	return slot

func bind_kind() -> String:
	return "thruster"

## A jet has no reverse — it has a nozzle, and it points where it points. So no
## `bind_key_back()`, and the bus hands us 0 or +1. A player who wants the other
## direction places a second thruster facing the other way, which is what you
## would do with a real one.
func set_drive(v: float) -> void:
	_drive = clampf(v, 0.0, 1.0)

func set_slot(s: int) -> void:
	slot = clampi(s, 0, ToolBindings.SLOTS)
	if _bus != null and is_instance_valid(_bus):
		_bus.slots_changed.emit()


# =====================================================================
#  readouts
# =====================================================================
## 0..1 — the spooled throttle, which is what is actually being applied.
func throttle() -> float:
	return _throttle

func thrust_newtons() -> float:
	return power * _throttle

## World direction the exhaust leaves along. The force is the opposite of this.
func exhaust_direction() -> Vector3:
	return _pose().basis.x.normalized()

func thrust_direction() -> Vector3:
	return -exhaust_direction()

func nozzle_position() -> Vector3:
	return _pose() * _nozzle_local

func firing() -> bool:
	return _fx != null and _fx.firing()

func flame_particles() -> int:
	return _fx.live_particles() if _fx != null else 0

func driven_body() -> RigidBody3D:
	return _root


func _pose() -> Transform3D:
	if _root != null and is_instance_valid(_root):
		return _root.global_transform * _local
	if body_a != null and is_instance_valid(body_a):
		return (body_a as Node3D).global_transform
	return Transform3D.IDENTITY


# =====================================================================
#  the jet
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

	var rate: float = SPOOL_UP if _drive > _throttle else SPOOL_DOWN
	_throttle = move_toward(_throttle, _drive, rate * delta)
	if _throttle <= 0.001:
		return
	if _root.freeze:
		return
	var pose := _pose()
	# Applied AT THE NOZZLE, not at the body's origin: a thruster on the end of
	# an arm has to be a torque.
	_root.apply_force(-pose.basis.x.normalized() * (power * _throttle),
			(pose * _nozzle_local) - _root.global_position)


func _process(_delta: float) -> void:
	if not ends_alive():
		return
	_jet_audio()
	if _fx == null:
		return
	var pose := _pose()
	_fx.set_jet(pose * _nozzle_local, pose.basis.x.normalized(), _throttle,
			sqrt(power / FX_REFERENCE_N))


# =====================================================================
#  the sound of it  (ART_DIRECTION.md §7)
# =====================================================================
## "Thruster: looping filtered noise, volume tracking throttle."
##
## THE VOICE IS A CHILD OF THIS NODE, and that parentage is the whole reason
## §7's "nothing loops forever after its emitter is deleted" holds for the
## thruster: `break_now()` queue_free()s this link, which takes the player with
## it, so a Remover click, an undo, a cleanup and a save being loaded over the
## top all silence the jet by exactly the same mechanism that removes it. There
## is no unregister to forget.
##
## It is also started and stopped rather than left running at zero volume: a
## parked thruster should not hold one of the audio director's ten looping
## voices, or a four-thruster contraption plus a carried prop would run the
## budget out while making no sound at all.
func _jet_audio() -> void:
	if _throttle <= 0.002:
		# `!= null` is not enough: the director's own sweep may already have
		# freed this player (the prop it was welded to went away), and a freed
		# object in a typed field is not null — it throws when it is passed on.
		if is_instance_valid(_jet_sfx):
			Sfx.stop_loop(_jet_sfx)
		_jet_sfx = null
		return
	if _jet_sfx == null or not is_instance_valid(_jet_sfx):
		_jet_sfx = Sfx.loop_on("thruster_loop", self,
				{"kind": "jet", "db": -34.0, "unit": Sfx.UNIT_JET})
		if _jet_sfx == null:
			return                     # the loop budget said no; try again later
	_jet_sfx.global_position = nozzle_position()
	# Volume tracks throttle over 26 dB, which is the whole audible range of the
	# spool rather than a token fade. Pitch rises a little with throttle and a
	# lot with the thruster's POWER setting, so a 2500 N jet is audibly a bigger
	# engine than a 50 N one and not just a louder copy of it.
	_jet_sfx.volume_db = lerpf(-34.0, -8.0, clampf(_throttle, 0.0, 1.0))
	_jet_sfx.pitch_scale = clampf(
			(0.74 + 0.34 * _throttle) / sqrt(power / POWER_DEFAULT), 0.55, 1.6)
