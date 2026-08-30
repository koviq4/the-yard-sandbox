extends WeaponTool
class_name PuntTool

## THE PUNT RIG — a pneumatic ram that shoves things, and can drag one light
## thing back to you and hold it there.
##
##     LMB   PUNT. One impulse along the crosshair into whatever is under it.
##     RMB   PULL. Hold it and a light prop comes to you and rides in front of
##           you; let go and it drops. LMB while holding punts THAT, hard, from
##           where it is.
##
## =====================================================================
##  IT IS AN IMPULSE, AND THAT IS THE WHOLE DESIGN
## =====================================================================
## A punt delivers `PUNT_MOMENTUM` newton-seconds. Nothing else. So
##
##     delta-v = momentum / mass
##
## and the mass relationship is not a curve somebody tuned, it is division: the
## game's 74.83 kg crate leaves at 8.69 m/s, the 760 kg concrete ramp at
## 0.855 m/s, and the ratio between them is the ratio of their masses to the
## fourth decimal. `tests/scenarios/weapon_punt.gd` asserts `m * dv` is the same
## number for both, which is a much stronger claim than "the heavy one went less
## far" and cannot be satisfied by a fudge.
##
## THE ONE CLAMP, AND WHY IT HAS TO EXIST. Division by a small mass goes to
## infinity: 650 N·s into a 3 kg plank is 217 m/s, which is 3.6 metres per
## physics step, and the whole `Props.CCD_MIN_LIMB` wave exists because a body
## that moves more than about 0.3 m in one step goes through the world.
## `PUNT_MAX_DV` is the same clamp `DynamiteLink.MAX_DELTA_V` is and is set the
## same way — under `GripBeam.MAX_SPEED`, which `grip_tunnel` has already proved
## the world survives. It engages below `PUNT_MOMENTUM / PUNT_MAX_DV` = 46.4 kg,
## i.e. on planks and cones and nothing else in the library, and the scenario
## measures where it starts biting rather than assuming.
##
## =====================================================================
##  WHAT A PUNT MEANS TO EACH KIND OF THING IN THE WORLD
## =====================================================================
## One number goes out — momentum — and every receiver already knew what to do
## with it before this tool existed:
##
##   * A PROP takes the impulse AT THE HIT POINT, so a shot into the corner of
##     a crate spins it. `WeaponTool.deliver()` is the one function that does it.
##   * AN EXPLOSIVE BARREL goes off, and NOTHING HERE KNOWS THAT. The barrel
##     watches its own velocity for `trigger_speed` (5.5 m/s in its sidecar) and
##     a default punt hands its 53.6 kg 12.1 m/s. It detonates through
##     `DynamiteLink.explode()`, the game's one blast, because it always did.
##   * A PERSON goes through `WeaponTool.strike_ragdoll()`, which is the ONE
##     door every weapon in this wave uses — momentum into
##     `Civilian.struck_at()`, the same reading a thrown crate has always gone
##     through, and then `Ragdoll.shove()` for the throw. This file does not
##     call `hurt()` and does not know what health is.
##   * A DRONE is a prop (group `prop`), so it takes the impulse, and its own
##     delta-v reading turns that into damage. Also not this file's business.
##
## =====================================================================
##  THE PULL IS A FORCE LIMIT, NOT A MASS WHITELIST
## =====================================================================
## `PULL_FORCE` is what the rig can hold, in newtons, and the honest consequence
## is that it cannot lift anything heavier than `PULL_FORCE / g` = about 163 kg.
## That is refused OUT LOUD rather than silently sagging (hard rule 6: the hint
## line says "too heavy for the rig" and names the mass), because a tool that
## looks like it grabbed something and then drops it teaches nothing.
##
## It is deliberately a much weaker hand than the Grip Beam's: the beam is a
## construction instrument allowed 900 m/s² and it can carry the 1,149 kg road
## slab; this can carry a crate. Two devices that both carry everything would be
## one device.

const KIND := "punt"

## Newton-seconds. 650 puts the game's own crate at 8.69 m/s, which is a 7.7 m
## flat arc off the plaza and about the distance a person can throw one — big
## enough to be the point of the tool, small enough that the yard keeps its
## props (§6's pond is shallow "so sunk contraptions can be retrieved").
const FORCE_MIN := 200.0
const FORCE_MAX := 1400.0
const FORCE_STEP := 50.0
const FORCE_DEFAULT := 650.0

## See the header. Under GripBeam.MAX_SPEED (18.0), which `grip_tunnel` has
## already driven props into walls at.
const PUNT_MAX_DV := 14.0

## A shove is a close-range gesture. Past this the ram has nothing to push
## against and the click does nothing but hiss, which is the correct feedback.
const PUNT_REACH := 6.5
## Seconds to re-pressurise. The only cost a punt has, and it is visible three
## ways (the coil, the hint line, `ready_fraction()`).
const PUNT_CYCLE := 0.55

const PULL_REACH := 11.0
## Newtons the rig can hold. 1600 N lifts 163 kg at Earth's g and leaves the
## game's 74.8 kg crate 11.6 m/s² of spare authority - brisk, but nothing like
## the beam's 900.
const PULL_FORCE := 1600.0
const HOLD_DIST := 2.6
## Critically damped, at a frequency well under the beam's 26: this is a loose
## carry that visibly lags, not a construction clamp.
const HOLD_FREQ := 7.0
const HOLD_ANGULAR_DAMP := 3.0

## A held prop punted goes at the same momentum plus what the hold was already
## doing. Nothing extra: the ram does not know it is holding something.

var force := FORCE_DEFAULT

var _held: PhysicsBody3D = null
var _held_meshes: Array[MeshInstance3D] = []
var _held_saved := {}
var _cycle := 0.0
var _last_dv := 0.0                ## the delta-v the last punt delivered
var _last_target: PhysicsBody3D = null
var _punts := 0

static var MAT_STATE: ShaderMaterial = preload("res://assets/materials/mat_prop_state.tres")


# =====================================================================
#  identity
# =====================================================================
func tool_name() -> String:
	return "Punt Rig"

func tool_id() -> String:
	return KIND

func viewmodel_path() -> String:
	return "res://assets/viewmodels/viewmodel_puntrig.glb"

## Printed by tools/blender/viewmodel_puntrig.py - keep the two in step.
func muzzle_local() -> Vector3:
	return Vector3(0.0, 0.086, -0.365)

func vm_pos() -> Vector3:
	return Vector3(0.150, -0.112, -0.180)

func vm_rot_deg() -> Vector3:
	return Vector3(9.0, 10.0, 7.0)

func vm_scale() -> float:
	return 0.39


## THE ONE HONEST COMPROMISE, and it is the Multi-Tool's. Held at arm's length
## in front of a body the camera is three metres behind, this 0.43 m device
## drew **228 pixels** — measured, on a real third-person frame, by
## photographing the same pose with the tool switched off and differencing the
## two. That is a smudge, and §5 and hard rule 6 both want the device readable.
## At 1.30 it is 0.56 m, which sits between its own real size and the Grip
## Beam's 0.63 m chassis, so the two still read as one family of tool. The
## FIRST-PERSON pose is untouched.
func tp_scale() -> float:
	return 1.30

func tp_hold_pos() -> Vector3:
	return Vector3(-0.070, -0.042, 0.052)


func ready_fraction() -> float:
	return 1.0 - clampf(_cycle / PUNT_CYCLE, 0.0, 1.0)


func tool_hint() -> String:
	if _cycle > 0.0:
		return "cycling  -  %.0f%% pressure" % (ready_fraction() * 100.0)
	if _held != null and is_instance_valid(_held):
		return "LMB punts %s away  -  release RMB to drop" % _name_of(_held)
	var b := _pull_candidate()
	if b == null:
		return "LMB punts what you point at  -  hold RMB to pull one in"
	var m: float = _mass_of(b)
	if m > lift_limit():
		return "%s, %.0f kg  -  too heavy for the rig, but LMB still punts it" \
				% [_name_of(b), m]
	return "%s, %.0f kg  -  LMB punts, hold RMB to pull it in" % [_name_of(b), m]


## The heaviest thing the rig can hold up, in kg, at the CURRENT world gravity.
## Read live so the number in the hint is true on the Moon as well.
func lift_limit() -> float:
	return PULL_FORCE / maxf(WorldGravity.world_g(), 0.05)


static func _mass_of(b: PhysicsBody3D) -> float:
	if b is RigidBody3D:
		return (WeldLink.root_of(b as RigidBody3D) as RigidBody3D).mass
	if b is PhysicalBone3D:
		var rag := Ragdoll.of_limb(b)
		if rag != null:
			var t := 0.0
			for l in rag.limbs():
				t += l.mass
			return t
	return 0.0


static func _name_of(b: PhysicsBody3D) -> String:
	if b is PhysicalBone3D:
		return "a body"
	if b != null and b.has_meta("prop_meta"):
		var pm: Variant = b.get_meta("prop_meta")
		if pm is Dictionary:
			return String((pm as Dictionary).get("display_name", "it"))
	return "it"


# =====================================================================
#  settings
# =====================================================================
func settings() -> Array:
	return [{"key": "force", "label": "punt", "value": force,
			"min": FORCE_MIN, "max": FORCE_MAX, "step": FORCE_STEP,
			"unit": " ns", "fmt": "%.0f"}]


func set_setting(key: String, value: Variant) -> void:
	if key == "force":
		force = clampf(float(value), FORCE_MIN, FORCE_MAX)


# =====================================================================
#  the ghost (hard rule 6)
# =====================================================================
func ghost() -> Dictionary:
	if _held != null and is_instance_valid(_held):
		return {"link": ghost_link(muzzle_position(), (_held as Node3D).global_position)}
	var b := _pull_candidate()
	if b == null:
		return {}
	return ghost_of_body(b)


# =====================================================================
#  firing
# =====================================================================
func primary_fire() -> void:
	if _cycle > 0.0:
		return
	if _held != null and is_instance_valid(_held):
		_punt_held()
		return
	var hit := shot_ray(PUNT_REACH)
	var dir := aim_direction()
	_cycle = PUNT_CYCLE
	kick(1.0)
	if hit.is_empty():
		# Nothing in range. The ram still fires - a hiss and a kick, and the
		# player learns the reach from it.
		Sfx.play("punt_dry", muzzle_position(), {"kind": "tool", "db": -16.0})
		return
	var at: Vector3 = hit["position"]
	var body := body_of_collider(hit.get("collider"))
	_shove(body, dir, at, force)
	zap(at, hit.get("normal", Vector3.UP), 0.9)
	Sfx.play("punt_fire", muzzle_position(), {"kind": "tool", "db": -6.0,
			"unit": 8.0, "max_dist": 90.0})


func secondary_fire() -> void:
	if _held != null:
		return
	var hit := shot_ray(PULL_REACH)
	if hit.is_empty():
		return
	var body := body_of_collider(hit.get("collider"))
	if body == null:
		return
	if _mass_of(body) > lift_limit():
		return
	_latch(body, hit["position"] as Vector3)


func secondary_release() -> void:
	_drop()


## THE PUNT'S ONE OUTPUT. Everything it can hit is here and every branch hands
## the same number to something that already existed.
func _shove(body: PhysicsBody3D, dir: Vector3, at: Vector3, momentum: float) -> void:
	_last_target = body
	_last_dv = 0.0
	_punts += 1
	if body == null:
		return
	if body is PhysicalBone3D:
		# THE SHARED DOOR. A punt hurts a person exactly the way a slug does,
		# because it is the same function — see WeaponTool.strike_ragdoll().
		_last_dv = strike_ragdoll(body as PhysicalBone3D, momentum, dir, at)
		return
	var rb := body as RigidBody3D
	if rb != null:
		_last_dv = deliver(rb, momentum, dir, at, PUNT_MAX_DV)


func _punt_held() -> void:
	var b := _held
	var at: Vector3 = (b as Node3D).global_position
	var dir := aim_direction()
	_drop()
	_cycle = PUNT_CYCLE
	kick(1.0)
	_shove(b, dir, at, force)
	zap(at, -dir, 0.9)
	Sfx.play("punt_fire", muzzle_position(), {"kind": "tool", "db": -6.0,
			"unit": 8.0, "max_dist": 90.0})


# =====================================================================
#  the hold
# =====================================================================
func _pull_candidate() -> PhysicsBody3D:
	var hit := shot_ray(PULL_REACH)
	if hit.is_empty():
		return null
	return body_of_collider(hit.get("collider"))


func _latch(body: PhysicsBody3D, _at: Vector3) -> void:
	if body is PhysicalBone3D:
		var rag := Ragdoll.of_limb(body)
		if rag != null and rag.has_method("npc_knocked"):
			rag.call("npc_knocked", body.global_position, 0.0)
	var target: PhysicsBody3D = body
	if body is RigidBody3D:
		var root := WeldLink.root_of(body as RigidBody3D)
		if root != null:
			target = root
	if target.get("freeze"):
		return
	_held = target
	_held_saved = {
		"can_sleep": target.get("can_sleep"),
		"angular_damp": target.get("angular_damp"),
	}
	target.set("can_sleep", false)
	target.set("angular_damp", HOLD_ANGULAR_DAMP)
	if _player != null:
		target.add_collision_exception_with(_player)
	# Hard rule 6, §3: "grabbed props tint along the beam color". The same shared
	# overlay the Grip Beam hangs, and the same instance uniforms - a grabbed
	# prop looks grabbed whichever hand took it.
	_held_meshes.clear()
	for c in target.get_children():
		if c is MeshInstance3D:
			_held_meshes.append(c as MeshInstance3D)
	var is_limb := 1.0 if target is PhysicalBone3D else 0.0
	for m in _held_meshes:
		m.material_overlay = MAT_STATE
		m.set_instance_shader_parameter("shell", is_limb)
		m.set_instance_shader_parameter("grab", 1.0)
	Sfx.play("punt_latch", muzzle_position(), {"kind": "tool", "db": -13.0})


func _drop() -> void:
	if _held == null or not is_instance_valid(_held):
		_held = null
		_held_meshes.clear()
		return
	_held.set("can_sleep", bool(_held_saved.get("can_sleep", true)))
	_held.set("angular_damp", float(_held_saved.get("angular_damp", 0.5)))
	if _player != null:
		_held.remove_collision_exception_with(_player)
	for m in _held_meshes:
		if is_instance_valid(m):
			m.set_instance_shader_parameter("shell", 0.0)
			m.set_instance_shader_parameter("grab", 0.0)
			m.material_overlay = null
	_held_meshes.clear()
	_held = null


func on_deselected() -> void:
	super.on_deselected()
	_drop()


func _physics_process(delta: float) -> void:
	if _held == null:
		return
	if not is_instance_valid(_held) or _held.is_queued_for_deletion():
		_held = null
		_held_meshes.clear()
		return
	if _held.get("freeze"):
		_drop()
		return
	var origin: Vector3 = _player.aim_origin() if _player != null \
			and _player.has_method("aim_origin") else global_position
	var target := origin + aim_direction() * HOLD_DIST
	var pos: Vector3 = (_held as Node3D).global_position
	var vel: Vector3 = _held.get("linear_velocity")
	var mass: float = maxf(float(_held.get("mass")), 0.001)
	# Critically damped spring, plus the gravity the solver is about to apply.
	var a := (target - pos) * (HOLD_FREQ * HOLD_FREQ) - vel * (2.0 * HOLD_FREQ)
	a += Vector3.UP * WorldGravity.world_g()
	var a_max := PULL_FORCE / mass
	if a.length() > a_max:
		a = a.normalized() * a_max
	_held.set("linear_velocity", vel + a * delta)
	# Break the hold if the prop has been dragged away from where it should be -
	# it is jammed against something, and a rig that hauls on a wedged crate for
	# ever is a rig that never lets go.
	if pos.distance_to(target) > HOLD_DIST * 2.4:
		_drop()


func weapon_tick(delta: float) -> void:
	_cycle = maxf(_cycle - delta, 0.0)


# =====================================================================
#  what the scenarios ask
# =====================================================================
func is_holding() -> bool:
	return _held != null and is_instance_valid(_held)

func held_body() -> PhysicsBody3D:
	return _held

func last_punt_dv() -> float:
	return _last_dv

func last_punt_target() -> PhysicsBody3D:
	return _last_target

func punts_fired() -> int:
	return _punts

func cycle_left() -> float:
	return _cycle
