extends Node
class_name EntityExplosiveBarrel

## THE EXPLOSIVE BARREL. Hit it hard enough and it goes off.
##
## IT DOES NOT HAVE AN EXPLOSION OF ITS OWN, and that is the whole design. The
## brief is explicit — "reusing the existing dynamite blast code rather than a
## second implementation" — so detonating calls `DynamiteLink.explode()`, which
## is the code the Dynamite tool has always run: the same `(1 - d/R)^2` falloff,
## the same per-piece impulses summed onto welded roots, the same speed ceiling,
## the same weld-cutting order, the same `ExplosionFx` fireball and `ToolZap`
## spark burst, and (new this wave) the same per-limb throw for ragdolls. Two
## blast implementations would mean two answers to "how far does that go", and
## the second one would be wrong.
##
## WHAT COUNTS AS "DAMAGED OR SHOT". There is no gun in this game, so the honest
## reading is IMPACT: the barrel watches its own velocity and goes off when the
## frame-to-frame change exceeds `trigger_speed` from its sidecar. That covers
## everything a player can actually do to it — dropping it off the roof, hurling
## it with the Grip Beam, driving the cart into it, running a thruster into it,
## or hitting it with another barrel. `damage()` is the door for anything later
## that wants to set one off directly.
##
## AND THEY CHAIN. A barrel inside another barrel's blast is a barrel that has
## been hit hard, so it lights too — after a short fuse, so a stack goes off as
## a run of bangs rather than one frame of noise. That is the single most fun
## thing this entity can do and it costs one group check.
##
## THE FUSE ONLY SURVIVES BECAUSE THE FIREBALL EXISTS A FRAME BEFORE THE BLAST'S
## IMPULSE DOES. See the comment beside the chain loop in `_physics_process`:
## a blast throws its neighbour hard enough to trip the impact trigger on its
## own, and if that got there first the fuse would never run.

signal armed_changed(live: bool)
signal detonated(at: Vector3)

const FUSE := 0.14                       ## seconds between chained detonations
const CHAIN_GROUP := "explosive_barrel"

## THE IMPACT IS MEASURED OVER FOUR PHYSICS FRAMES, NOT ONE, and that is the
## whole bug this constant fixes. A 155 kg ball hitting a 53.6 kg barrel at
## 13 m/s hands it about 9.7 m/s of delta-v — comfortably over the 5.5 m/s the
## sidecar asks for — but the constraint solver does not deliver it in one step.
## It spreads the contact over three or four, so the per-frame change peaks
## around 3 m/s, never crosses the line, and a barrel took a direct hit from a
## steel cannonball and sat there. Sixty-seven milliseconds is still far shorter
## than any push a player can apply on purpose.
const IMPACT_FRAMES := 4

var radius := 7.0
var strength := 2600.0
var trigger_speed := 7.5

var _body: RigidBody3D
var _ring: Array[Vector3] = []
var _contact_ring: Array[Vector3] = []
var _gravity := 9.8
var _peak := 0.0                         ## biggest impact seen, for diagnostics
var _fired := false
var _fuse := -1.0

## WHAT LIT THIS BARREL: "impact", "chain", "damage", or "" while it is live.
## Diagnostics, and `entity_barrel` reads it: "a cascade" is a claim about WHY
## each bang happened as much as about when, and a row that chains by having its
## members hurled into each other is a different machine from a row that chains
## on fuses. Costs one string assignment per detonation.
var cause := ""


func _ready() -> void:
	_body = get_parent() as RigidBody3D
	_body.add_to_group(CHAIN_GROUP)
	var m := ToolEntity.meta(String(_body.get_meta("entity_id", "ent_barrel_explosive")))
	radius = float(m.get("blast_radius", radius))
	strength = float(m.get("blast_strength", strength))
	trigger_speed = float(m.get("trigger_speed", trigger_speed))
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	# Contacts have to be reported for the second half of the impact test to see
	# anything; four is enough for a drum standing on a floor and being hit.
	_body.contact_monitor = true
	_body.max_contacts_reported = maxi(_body.max_contacts_reported, 4)
	_ring = [_body.linear_velocity]
	set_physics_process(true)


## The largest impact this barrel has taken, in m/s of delta-v. Diagnostics only
## — a scenario that fails "a hard impact sets it off" should be able to say how
## hard the hit it delivered actually was.
func peak_impact() -> float:
	return _peak


func prompt() -> String:
	return "" if _fired else ""


## Not interactable by hand. Setting one off by pressing E at it would be a
## suicide button, and the fun is in hitting it with something.
func use(_who: Node = null) -> void:
	pass


func live() -> bool:
	return not _fired


## The door for anything that wants to set one off directly.
func damage(_amount: float = 1.0) -> void:
	_light(0.0, "damage")


func _physics_process(delta: float) -> void:
	if _body == null or not is_instance_valid(_body):
		return
	if _fuse >= 0.0:
		_fuse -= delta
		if _fuse <= 0.0:
			_fuse = -1.0
			_go()
		return
	if _fired:
		return

	# THE IMPACT TEST IS ON DELTA-V, not on speed. A barrel doing 12 m/s through
	# the air is a barrel somebody threw and it has not hit anything yet; a
	# barrel that went from 12 to 2 has hit the plaza. The same number therefore
	# catches it being hit BY something, which is what a stack of them being run
	# over by the cart looks like.
	#
	# FREE FALL IS SUBTRACTED rather than tolerated. Over a four-frame window
	# gravity alone moves the velocity by 0.65 m/s, which is only an eighth of
	# the trigger — but taking it out exactly means the window can be widened
	# later without the margin quietly closing.
	#
	# A BARREL IN THE BEAM IS BEING CARRIED, NOT HIT, and is the one case the
	# window has to be blind to. The Grip Beam's spring is allowed 900 m/s^2,
	# which over this window is 60 m/s of delta-v — so without this, the first
	# thing a player ever does with an explosive barrel, pick it up, would
	# detonate it in their face. The rings restart on release, so THROWING one at
	# a wall still goes off on arrival, which is the fun version anyway. The
	# chain test below still runs: a carried barrel inside a blast still lights.
	if _held_by_beam():
		_ring = [_body.linear_velocity]
		_contact_ring.clear()
	else:
		var v := _body.linear_velocity
		_ring.append(v)
		while _ring.size() > IMPACT_FRAMES + 1:
			_ring.remove_at(0)
		var span := _ring.size() - 1
		if span > 0:
			var free_fall := Vector3.DOWN * _gravity * _body.gravity_scale * delta * float(span)
			var hit := ((v - _ring[0]) - free_fall).length()
			# The second half: an impulse arriving through a CONTACT. The delta-v
			# test cannot see a hit on a barrel that is frozen, welded down or
			# jammed against a wall — the barrel never moves, so its velocity
			# never changes — and being unable to shoot a pinned barrel would be
			# the one case a player would certainly try.
			hit = maxf(hit, _contact_impact())
			_peak = maxf(_peak, hit)
			if hit > trigger_speed:
				_light(0.0, "impact %.1f m/s" % hit)
				return

	# Chain: anything nearby that has already gone off lights this one too.
	#
	# THIS RUNS AFTER THE IMPACT TEST AND IT STILL WINS THE RACE, which is worth
	# writing down because it looks like it should not. A blast both lights its
	# neighbour and THROWS it, hard enough to trip the impact trigger on its own
	# (the neighbour of a 7 m / 2600 N*s barrel at 4.4 m collects 8.4 m/s of
	# delta-v against a 5.5 m/s trigger) — so if the impact path got there first
	# the fuse would never run and a row would collapse into two frames. It does
	# not, and the reason is ordering inside `DynamiteLink.explode()`:
	# `ExplosionFx.blast()` is called SYNCHRONOUSLY and `_shove()` is deferred,
	# so the fireball exists on the frame of the bang while the impulse arrives
	# at the end of it — and the impact test needs four frames of accumulated
	# delta-v where this needs one. Measured, every barrel in a chained row
	# reports `cause == "chain"`. Anyone making `_shove()` synchronous, or
	# widening `IMPACT_FRAMES` to one, has to move this block above the impact
	# test or the cascade goes away.
	for n in get_tree().get_nodes_in_group(ExplosionFx.GROUP):
		var fx := n as ExplosionFx
		if fx == null or not is_instance_valid(fx):
			continue
		if fx.age() > 0.25:
			continue
		if fx.global_position.distance_to(_body.global_position) < fx.radius:
			_light(FUSE, "chain")
			return


## The net impulse arriving through contacts over the same window, expressed as
## the delta-v it would give this barrel if nothing were holding it. A drum
## standing still on the plaza reads its own weight, 0.65 m/s over four frames,
## which is an eighth of the softest trigger any sidecar asks for.
func _contact_impact() -> float:
	var st := PhysicsServer3D.body_get_direct_state(_body.get_rid())
	var j := Vector3.ZERO
	if st != null:
		for i in st.get_contact_count():
			j += st.get_contact_impulse(i)
	_contact_ring.append(j)
	while _contact_ring.size() > IMPACT_FRAMES:
		_contact_ring.remove_at(0)
	var total := Vector3.ZERO
	for e in _contact_ring:
		total += e
	return total.length() / maxf(_body.mass, 0.001)


func _held_by_beam() -> bool:
	for n in get_tree().get_nodes_in_group(GripBeam.GROUP):
		var g := n as GripBeam
		if g != null and g.held_body() == _body:
			return true
	return false


## `why` is recorded ONLY when the call actually takes. Assigning it at the call
## site instead was wrong and cost a debugging pass: a barrel with a fuse already
## running still sees every fireball that reaches it afterwards, so `cause` was
## being overwritten with the LAST blast that washed over it rather than the one
## that lit it — which made a clean fuse cascade read as if each barrel had been
## lit by its immediate neighbour a couple of frames earlier.
func _light(fuse: float, why: String) -> void:
	if _fired or _fuse >= 0.0:
		return
	cause = why
	if fuse > 0.0:
		_fuse = fuse
		return
	_go()


func _go() -> void:
	if _fired or _body == null or not is_instance_valid(_body):
		return
	_fired = true
	var at := _body.global_position
	# The host has to outlive the call, and the barrel is about to be freed - so
	# the effects hang off the scene the barrel was in, exactly as a spent charge
	# hangs its fireball off the world rather than off itself.
	var host: Node = _body.get_parent()
	_body.visible = false
	DynamiteLink.explode(host, at, radius, strength, _body)
	detonated.emit(at)
	armed_changed.emit(false)
	# One frame behind the deferred impulse pass, so the blast is not pushing a
	# body that has already been freed. Same reasoning as DynamiteLink._consume.
	_free_body.call_deferred()


func _free_body() -> void:
	if is_instance_valid(_body):
		_body.queue_free()
