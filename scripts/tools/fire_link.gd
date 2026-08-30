extends ToolConstraint
class_name FireLink

## A PROP ON FIRE. It burns for a while, it spreads to what is near it, it
## hurts people who stand in it, it sets off explosive barrels, and then it goes
## out.
##
## `body_a` is the burning prop. `body_b` is null: being on fire is a
## relationship between a prop and the world, so `fire` joins
## `SandboxState.SINGLE_KINDS` beside the Keep-Upright and the Trail.
##
## ---------------------------------------------------------------------------
## THERE IS ONE DAMAGE NUMBER IN THIS GAME AND THIS FILE DOES NOT ADD A SECOND
## ---------------------------------------------------------------------------
## `Civilian.damage_from_momentum()` is the whole model — "momentum in, damage
## out" — and the weapons wave proved it by measuring a slug and a thrown crate
## at equal momentum and getting the same 25.6000 health off both. A fire that
## invented `FIRE_DAMAGE_PER_SECOND` would be the second number, and the first
## thing anyone would notice is that being on fire and being hit by a crate
## cannot be compared.
##
## So a fire delivers a BLOW, once a second, of `BURN_MOMENTUM` kg·m/s, straight
## through that one function:
##
##     damage_from_momentum(110) = (110 - 55) * 0.32 = 17.60 health a second
##
## and `110` is not a dialled number either — it is set against the one blow in
## this game that a person is already measured against. `Fighter.PUNCH_MOMENTUM`
## is 170 kg·m/s = 36.8 damage, so a second in a fire is **0.48 of a punch**, and
## a person standing in one goes down on the first second (17.60 is over
## `Civilian.KNOCK_DAMAGE`) and is out after **5.7 s**.
## `tests/scenarios/tool_ignite.gd` asserts that RATIO against `PUNCH_MOMENTUM`
## rather than the number, so a rebalance of the punch re-checks this constant.
##
## `hurt()` and not `struck_at()`, and that is deliberate: `struck_at()` returns
## early for anybody who is already LIMP, which is right for a punch (you cannot
## be punched off your feet twice) and wrong for a fire (lying in one is worse,
## not safer). `hurt()` is the same curve one call further in.
##
## ---------------------------------------------------------------------------
## AND ONE EXPLOSION PATH
## ---------------------------------------------------------------------------
## `dynamite_link.gd`'s header states the rule — two blast implementations means
## two falloff curves and two answers to "does it throw a ragdoll" — and the
## explosive barrel already obeys it. A fire therefore does not explode anything
## itself: it calls the barrel's own `damage()`, which lights its own fuse and
## ends in `DynamiteLink.explode()`. A fire lit under a stack of barrels is a
## chain reaction with nothing written here about chains.
##
## ---------------------------------------------------------------------------
## HARD RULE 5: WHAT BURNS, AND FOR HOW LONG
## ---------------------------------------------------------------------------
## "Materials are honest — a metal-looking crate that floats like plastic fails."
## Steel does not burn, and a tool that made a steel girder blaze for twelve
## seconds would be exactly that failure with the sign flipped. `FUEL` is a
## multiplier on the burn time per material kind, read off the SAME
## `material_kind` meta the impact sounds and the friction come from — so a
## wooden crate the player turned to metal with the Colour tool stops burning
## well, with no code here that knows the Colour tool exists.
##
## Anything can be LIT (the player asked for it and refusing a click is worse
## than a short fire); what differs is how long it stays lit and whether the
## fire will jump off it. A concrete slab smoulders for a fifth of the time and
## spreads to nothing.

const KIND := "fire"

## Burn time, in seconds, before `FUEL`. `-`/`=` reach both ends.
const TIME_MIN := 3.0
const TIME_MAX := 40.0
const TIME_STEP := 1.0
## Twelve seconds is long enough to walk round a burning contraption and watch
## it spread twice at the default radius (`SPREAD_TICK` is 1.2 s), and short
## enough that a yard you set alight tidies itself up while you are still
## looking at it.
const TIME_DEFAULT := 12.0

## How far the fire will jump, in metres, measured surface to surface. 0 is a
## legal and useful setting: a fire that stays exactly where you put it.
const SPREAD_MIN := 0.0
const SPREAD_MAX := 5.0
const SPREAD_STEP := 0.25
const SPREAD_DEFAULT := 1.75

## Per §5's four kinds plus the two only an entity is made of. A multiplier on
## the burn time, and the gate on whether the fire will jump off this prop at
## all (anything under `SPREAD_FUEL` cannot pass it on).
const FUEL := {
	"wood": 1.0, "plastic": 0.75, "rubber": 0.9, "latex": 0.6,
	"metal": 0.22, "concrete": 0.18,
}
const SPREAD_FUEL := 0.5

## Seconds between spread attempts and between damage ticks. Two clocks, because
## they are two different rates and sharing one would tie the damage rate to the
## spread rate for no reason.
const SPREAD_TICK := 1.2
const DAMAGE_TICK := 1.0

## THE BLOW A SECOND IN A FIRE DELIVERS, in kg·m/s, through
## `Civilian.damage_from_momentum()`. See the header: this is 0.48 of
## `Fighter.PUNCH_MOMENTUM` and it is the ONLY damage number this file contains.
const BURN_MOMENTUM := 110.0

## How far outside the burning prop's own envelope the fire reaches, in metres —
## for damage, for barrels and for spreading. A fire is not a point, so
## everything here is measured from the prop's SURFACE.
const REACH := 1.0

## The fire's last fifth is drawn dying rather than switched off, so "it burnt
## out" is something you watch rather than something that happens between two
## frames (hard rule 6).
const FADE := 0.20

var burn_time := TIME_DEFAULT          ## seconds, BEFORE the fuel multiplier
var spread := SPREAD_DEFAULT
var elapsed := 0.0

var _fx: FireFx
var _half := Vector3(0.5, 0.5, 0.5)
var _fuel := 1.0
var _spread_t := 0.0
var _damage_t := 0.0
var _spread_count := 0
var _damaged := 0


# =====================================================================
#  construction
# =====================================================================
static func light(prop: RigidBody3D, host: Node, seconds: float = TIME_DEFAULT,
		radius: float = SPREAD_DEFAULT) -> FireLink:
	if prop == null or not is_instance_valid(prop) or not prop.is_inside_tree():
		return null
	var l := FireLink.new()
	l.kind = KIND
	l.name = "fire_link"
	l.burn_time = clampf(seconds, TIME_MIN, TIME_MAX)
	l.spread = clampf(radius, SPREAD_MIN, SPREAD_MAX)
	l.attach(prop, null, host)
	return l


## Already alight? One fire per prop: a second one is not a hotter fire, it is
## two clocks disagreeing about when it goes out.
static func on_prop(prop: Node) -> FireLink:
	for c in ToolConstraint.for_body(prop):
		if c is FireLink:
			return c as FireLink
	return null


## How well a prop burns, out of the SAME `material_kind` meta the impact voice
## and the friction are read from. See the header.
static func fuel_of(prop: Node) -> float:
	return float(FUEL.get(SandboxProp.kind_of(prop), 0.6))


## Half-extents of a prop's own envelope, from its sidecar. The same field
## `ToolScenario.extent_along()` reads; a prop with no sidecar gets a 0.5 m box,
## which is the library's median and is never far wrong.
static func half_extents(prop: Node) -> Vector3:
	if prop != null and is_instance_valid(prop) and prop.has_meta("prop_meta"):
		var pm: Variant = prop.get_meta("prop_meta")
		if pm is Dictionary and (pm as Dictionary).has("size"):
			var a: Array = (pm as Dictionary)["size"]
			return Vector3(float(a[0]), float(a[1]), float(a[2])) * 0.5
	return Vector3(0.5, 0.5, 0.5)


func _build() -> void:
	var p := body_a as RigidBody3D
	if p == null or not is_instance_valid(p):
		break_now()
		return
	_half = half_extents(p)
	_fuel = fuel_of(p)
	# A BARREL DOES NOT BURN, IT GOES OFF. Lighting one directly is the same
	# event as a fire reaching one, and it ends where every other explosion in
	# this game ends: the barrel's own `damage()` -> its fuse ->
	# `DynamiteLink.explode()`. Nothing here explodes anything.
	if _fire_the_barrel(p):
		break_now.call_deferred()
		return
	_fx = FireFx.new()
	_fx.name = "flames"
	add_child(_fx)
	_push_fx()


func _unwind() -> void:
	# The FX node is our child; freeing this link takes it and every particle in
	# it. There is no global particle list to unregister from.
	pass


# =====================================================================
#  readouts
# =====================================================================
## How long this fire will burn in total, fuel included.
func total_time() -> float:
	return burn_time * _fuel


func remaining() -> float:
	return maxf(total_time() - elapsed, 0.0)


## 0..1 — how hard it is burning right now. Full until the last `FADE` of its
## life, then down to nothing, so a fire visibly dies.
func intensity() -> float:
	var total := total_time()
	if total <= 0.0:
		return 0.0
	var left := remaining() / total
	return clampf(left / FADE, 0.0, 1.0)


func burning() -> bool:
	return remaining() > 0.0


func fuel() -> float:
	return _fuel


## Metres from the prop's centre that this fire reaches — its own envelope plus
## `REACH`. What the damage, the barrels and the spread are all measured with.
func harm_radius() -> float:
	return _half.length() + REACH


func spread_radius() -> float:
	return _half.length() + REACH + spread


func live_particles() -> int:
	return _fx.live_particles() if _fx != null and is_instance_valid(_fx) else 0


func fire_aabb() -> AABB:
	return _fx.fire_aabb() if _fx != null and is_instance_valid(_fx) else AABB()


## How many other props this fire has lit, and how many people it has burnt —
## the two counters a scenario reads instead of inferring them.
func spread_count() -> int:
	return _spread_count


func damaged_count() -> int:
	return _damaged


## The damage one second in a fire does, through the game's ONE curve. Static
## and public because it is a claim, not an implementation detail: the scenario
## checks it against `Civilian.damage_from_momentum()` computed on its own.
static func damage_per_second() -> float:
	return Civilian.damage_from_momentum(BURN_MOMENTUM)


func set_burn_time(s: float) -> void:
	burn_time = clampf(s, TIME_MIN, TIME_MAX)


func set_spread(r: float) -> void:
	spread = clampf(r, SPREAD_MIN, SPREAD_MAX)


## Put it out. What RMB does, and what the fire does to itself when it is spent.
func extinguish() -> void:
	break_now()


# =====================================================================
#  the burn
# =====================================================================
func _physics_process(delta: float) -> void:
	var p := body_a as RigidBody3D
	if p == null or not is_instance_valid(p):
		break_now()
		return
	elapsed += delta
	if elapsed >= total_time():
		break_now()
		return
	_damage_t += delta
	if _damage_t >= DAMAGE_TICK:
		_damage_t -= DAMAGE_TICK
		_burn_people()
		_check_barrels()
	_spread_t += delta
	if _spread_t >= SPREAD_TICK:
		_spread_t -= SPREAD_TICK
		_try_spread()


func _process(_d: float) -> void:
	_push_fx()


func _push_fx() -> void:
	if _fx == null or not is_instance_valid(_fx):
		return
	var p := body_a as Node3D
	if p == null or not is_instance_valid(p):
		return
	_fx.set_fire(p.global_transform, _half, burning(), intensity())


# ---------------------------------------------------------------- people ----
## Everybody standing in the fire takes a blow of `BURN_MOMENTUM`, through the
## game's ONE damage curve. See the header for why this is `hurt()` and not
## `struck_at()`.
func _burn_people() -> void:
	var centre := _centre()
	var r := harm_radius()
	for n in get_tree().get_nodes_in_group(Civilian.NPC_GROUP):
		var civ := n as Civilian
		if civ == null or not is_instance_valid(civ) or not civ.is_alive():
			continue
		if civ.global_position.distance_to(centre) > r + Civilian.CAPSULE_RADIUS:
			continue
		civ.hurt(Civilian.damage_from_momentum(BURN_MOMENTUM), centre, self)
		_damaged += 1


# --------------------------------------------------------------- barrels ----
## Any live explosive barrel in the fire goes off — through its OWN `damage()`,
## which lights its fuse and ends in `DynamiteLink.explode()`. See the header.
func _check_barrels() -> void:
	var centre := _centre()
	var r := harm_radius()
	for n in get_tree().get_nodes_in_group(EntityExplosiveBarrel.CHAIN_GROUP):
		var b := n as Node3D
		if b == null or not is_instance_valid(b) or b == body_a:
			continue
		if b.global_position.distance_to(centre) > r + 0.5:
			continue
		var logic := SandboxEntity.logic(b) as EntityExplosiveBarrel
		if logic != null and logic.live():
			logic.damage()


## Light a barrel we were fitted to directly, and say whether we did.
func _fire_the_barrel(p: RigidBody3D) -> bool:
	if not p.is_in_group(EntityExplosiveBarrel.CHAIN_GROUP):
		return false
	var logic := SandboxEntity.logic(p) as EntityExplosiveBarrel
	if logic == null or not logic.live():
		return false
	logic.damage()
	return true


# ---------------------------------------------------------------- spread ----
## Jump to whatever is close enough and will take. Deliberately DETERMINISTIC —
## no dice — because a spread you cannot predict is a spread you cannot build
## with, and because a scenario that has to run a fire twenty times to see it
## jump is a scenario nobody will keep green.
func _try_spread() -> void:
	if spread <= 0.0 or _fuel < SPREAD_FUEL:
		return
	var centre := _centre()
	var r := spread_radius()
	for n in get_tree().get_nodes_in_group("prop"):
		var other := n as RigidBody3D
		if other == null or not is_instance_valid(other) or other == body_a:
			continue
		if other.is_queued_for_deletion():
			continue
		# Surface to surface, not centre to centre: a 4 m road slab whose middle
		# is six metres away may still be touching the fire.
		var gap := centre.distance_to(other.global_position) \
				- half_extents(other).length()
		if gap > r:
			continue
		if on_prop(other) != null:
			continue
		if fuel_of(other) < SPREAD_FUEL:
			continue                   # steel and concrete do not catch
		# The fire that spreads is the same fire one prop along: same settings,
		# fresh clock. Its own fuel then decides how long it lasts.
		if FireLink.light(other, self, burn_time, spread) != null:
			_spread_count += 1


func _centre() -> Vector3:
	var p := body_a as Node3D
	return p.global_position if p != null and is_instance_valid(p) else Vector3.ZERO
