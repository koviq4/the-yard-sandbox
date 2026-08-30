extends WeaponTool
class_name SledgeTool

## THE YARD SLEDGE — the melee option, and the only weapon in the game with no
## mechanism in it at all.
##
## An 8.0 kg head arriving at 22 m/s: **176 N·s** and **1.9 kJ**. Those are the
## same two numbers a slug carries, read the same way by the same functions, and
## the difference between this and the guns is entirely what those numbers are:
##
##     more MOMENTUM than a pistol round (176 against 135), so it shifts a crate
##     harder and hurts a person more;
##     a fifth of the ENERGY (1.9 kJ against 10.1), so it does NOT go through
##     the shell of an explosive barrel — see `WeaponTool.PIERCE_ENERGY`. You
##     can still set one off with it, but only by hitting it hard enough to trip
##     the barrel's own impact trigger, which at 176 N·s on 53.6 kg is 3.3 m/s
##     against a 5.5 m/s trigger: not quite. You have to hit it twice, or hit it
##     with something already moving.
##
## That is the whole design of a melee weapon here. It is not "the weak one" and
## it is not "the one you use when you run out" — there is no ammunition (see
## the header of firearm_tool.gd) — it is the one that hits hardest and cannot
## breach anything, at arm's length, for free.
##
## THE SWING IS REAL TIME AND THE BLOW LANDS PART WAY THROUGH IT. `SWING_TIME`
## of arc, with the ray cast at `IMPACT_AT`, so the head is already coming down
## when it connects and a target that walks out of reach in that window is
## missed. The model swings in both views through `swing_basis()`.

const KIND := "sledge"

## The head, in kilogrammes, and how fast its face is going at the bottom of the
## arc. A real sledgehammer is 4-7 kg swung at 15-25 m/s; this is a heavy one
## swung well, which is what the yard's own maintenance hammer would be.
const HEAD_MASS := 8.0
const TIP_SPEED := 22.0

const REACH := 2.4
## Seconds of arc, and how far into it the head arrives. A hammer that connects
## on the frame you click is a button, not a swing.
const SWING_TIME := 0.46
const IMPACT_AT := 0.24
## ...and how long you are getting it back over your shoulder afterwards.
const RECOVER := 0.34

## Where the head starts and finishes, in degrees of pitch about the device's
## own X. Negative is over the shoulder.
const SWING_FROM := -46.0
const SWING_TO := 62.0

## The head is a plate on a stick and it may throw a light prop faster than a
## pistol round does; still well under `GripBeam.MAX_SPEED` (18.0).
const IMPACT_MAX_DV := 8.0


var _swing := 0.0                 ## seconds left in the arc, 0 = at rest
var _cool := 0.0
var _struck := false
var _swings := 0
var _last: Dictionary = {}


func tool_name() -> String:
	return "Yard Sledge"

func tool_id() -> String:
	return KIND

func viewmodel_path() -> String:
	return "res://assets/viewmodels/viewmodel_yardsledge.glb"

## Printed by tools/blender/viewmodel_firearms.py - keep the two in step. It is
## the STRIKE FACE and not a muzzle: the effects come off the end of the head.
func muzzle_local() -> Vector3:
	return Vector3(0.0, 0.0, -0.780)

## 0.78 m of hammer. Held low and canted across so the head is in shot without
## the shaft crossing the middle of the screen.
func vm_pos() -> Vector3:
	return Vector3(0.190, -0.150, -0.120)

func vm_rot_deg() -> Vector3:
	return Vector3(-16.0, 16.0, 10.0)

func vm_scale() -> float:
	return 0.42

func tp_scale() -> float:
	return 1.0

func tp_hold_pos() -> Vector3:
	return Vector3(-0.060, -0.030, 0.030)


## How far the head gets. A METHOD as well as a constant, because the harness
## asks a tool how far it works: `camera_views.gd` drives every tool on the belt
## from third person and stands where a ray-based tool wants to stand, which is
## outside a hammer's arc.
func reach() -> float:
	return REACH


func momentum() -> float:
	return HEAD_MASS * TIP_SPEED

func energy() -> float:
	return 0.5 * HEAD_MASS * TIP_SPEED * TIP_SPEED


func ready_fraction() -> float:
	var busy := _swing + _cool
	var total := SWING_TIME + RECOVER
	return 1.0 - clampf(busy / total, 0.0, 1.0)


func tool_hint() -> String:
	if _swing > 0.0:
		return "swinging"
	if _cool > 0.0:
		return "recovering"
	var b := aimed_body()
	if b == null:
		return "LMB swings  -  %.0f kg head, %.0f N*s" % [HEAD_MASS, momentum()]
	return "LMB swings  -  %.0f N*s into what you are pointing at" % momentum()


func settings() -> Array:
	return []


## The arc, in the device's own frame, applied in BOTH views by the base class.
func swing_basis() -> Basis:
	if _swing <= 0.0:
		return Basis.IDENTITY
	var u := 1.0 - clampf(_swing / SWING_TIME, 0.0, 1.0)
	# Ease in hard, out soft: a hammer accelerates through the blow and is then
	# carried past it by its own weight.
	var e := u * u * (3.0 - 2.0 * u)
	return Basis.from_euler(Vector3(deg_to_rad(lerpf(SWING_FROM, SWING_TO, e)),
			0.0, 0.0))


func primary_fire() -> void:
	if _swing > 0.0 or _cool > 0.0:
		return
	_swing = SWING_TIME
	_struck = false
	_swings += 1
	Sfx.play("sledge_swing", muzzle_position(), {"kind": "tool", "db": -13.0,
			"unit": 4.0, "max_dist": 40.0})


func weapon_tick(delta: float) -> void:
	if _swing > 0.0:
		_swing = maxf(_swing - delta, 0.0)
		# THE BLOW LANDS PART WAY DOWN THE ARC, on a clock and not on a frame
		# count, so it is the same swing at 30 fps and at 120.
		if not _struck and _swing <= SWING_TIME - IMPACT_AT:
			_struck = true
			_strike()
		if _swing <= 0.0:
			_cool = RECOVER
		return
	_cool = maxf(_cool - delta, 0.0)


func _strike() -> void:
	kick(0.8)
	var dir := aim_direction()
	_last = land(shot_ray(REACH), dir, momentum(), energy(), IMPACT_MAX_DV, 1.1)
	if String(_last.get("kind", "none")) == "none":
		return
	# The recoil of a hammer that CONNECTS: it stops your arm, it does not push
	# you back. A quarter of a slug's kick, and no aim throw at all.
	kick(1.0)


func on_deselected() -> void:
	super.on_deselected()
	_swing = 0.0
	_cool = 0.0
	_struck = false


# ------------------------------------------------------- what tests ask -----
func swings() -> int:
	return _swings

func last_hit() -> Dictionary:
	return _last

func is_swinging() -> bool:
	return _swing > 0.0
