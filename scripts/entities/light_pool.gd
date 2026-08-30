extends RefCounted
class_name LightPool

## THE REASON A YARD FULL OF LAMPS DOES NOT BREAK §4.
##
## ART_DIRECTION.md §4: "Total realtime light count <= 8". The Yard already
## spends five of those — the sun, the screenshot room's hanging omni, and three
## fluorescent strips inside the white building — and `world_smoke.gd` counts
## every `Light3D` in the tree and fails the build if there are more than eight.
## A lamp entity that made its own light would blow that budget on the fourth
## one spawned, and quietly, because nothing in the game would look wrong until
## an audit ran.
##
## So lamps do not own lights. They BORROW one from a pool of `CAP`, and a lamp
## that cannot get one still lights its own bulb surface (hard rule 6 is
## satisfied by the emissive; what it loses is the light it casts on the ground).
## Lights are made on demand and freed when the last lamp gives one back, so a
## scene with no lamps switched on has exactly the five the Yard built.
##
## =====================================================================
##  CAP IS 3, AND THE COMMENT THAT USED TO BE HERE PREDICTED WHY
## =====================================================================
## It read: *"CAP is 2, not 3: the last slot stays free for whatever comes
## next."* The utility wave IS whatever came next — `lamp_tool.gd` places an
## aimable floodlight, and a placeable light with a budget of "whatever the
## E-key work lamps have not taken" is a tool that mostly does nothing. So the
## last slot is spent, deliberately and exactly once:
##
##     1 sun + 3 interior strips + 1 screenshot-room omni + CAP 3 = 8
##
## which is §4's number on the nose. **There is no slot left.** Anything that
## wants a realtime light after this has to take one from here, not add one, and
## `world_smoke`'s "realtime light count <= 8" is what will say so.
##
## =====================================================================
##  WHAT HAPPENS WHEN THE PLAYER LIGHTS A NINTH LAMP
## =====================================================================
## **The newest lamp wins and the oldest is DEMOTED, visibly.** Three policies
## were possible and only one of them is a toy:
##
##   * *refuse* — the ninth lamp silently does not light. That is what this file
##     used to do, and it is defensible for an E-key fixture standing in the
##     yard (you switched a lamp on; some other lamp already had the light). It
##     is indefensible for a TOOL: the player just aimed and clicked, and the
##     thing they placed did nothing, at the far end of the map from whatever is
##     holding the slot.
##   * *nearest three to the camera* — re-evaluated every frame, so lights pop on
##     and off as you walk. It needs hysteresis, it needs a distance sort every
##     frame, and it makes a lamp you deliberately placed on a contraption go out
##     when the contraption drives away, which is the opposite of what a lamp on
##     a contraption is for.
##   * *most recently lit wins* — this. It is one line of policy ("the queue is
##     in acquisition order; evict the head"), it never changes its mind on its
##     own, and it is reversible by exactly the gesture that caused it: light the
##     demoted lamp again and it takes the slot back.
##
## **A DEMOTION IS NOT SILENT** (hard rule 6): the owner is told, through the
## `on_revoke` Callable it handed in, the moment its light is taken. `LampLink`
## drops its lens from the lit emission to a dim standby one and says so in the
## tool's hint line; `EntityLamp` simply forgets the light, which is the state
## its own header already documents as "lit but not lighting".
##
## `in_use()`, `capacity()` and `holders()` are the readouts a scenario uses to
## prove the cap holds under abuse rather than trusting that it does.

## See the header. Do not raise this without deleting a light somewhere else.
const CAP := 3
const GROUP := "pooled_light"

## A LIGHT MUST NOT LIGHT ITS OWN FIXTURE, and a work lamp needs its own layer to
## say so. `Yard.FIXTURE_LAYER` (visual layer 2) already exists for the interior
## strips and the screenshot room's housing, but EVERY light in the yard clears
## that bit — the SUN included — which is right for a fitting that lives indoors
## and wrong for a lamp standing on the plaza at noon: it would go flat and
## sunless. So the lamps get visual layer 3, which only the POOLED lights are
## barred from. The sun's cull mask (`Yard.LIGHT_CULL_MASK`) still contains it,
## so a lamp is lit by the sun exactly as its own mast and base always were.
##
## What it costs, stated plainly: one lamp does not light another lamp's housing.
## What it buys: the shade and the lens collar of a lit lamp are no longer being
## illuminated by a bulb 0.21 m away, where Godot's `pow(distance, -attenuation)`
## term multiplies the energy by ~4.7x. Measured before this existed, on a real
## carry frame: **3,327 pure-#ffffff pixels on one lamp**, i.e. the single
## brightest thing in the yard and a flat hard-rule-4 failure.
const FIXTURE_LAYER := 4                  ## visual layer 3
const CULL_MASK := 0xFFFFF & ~(2 | FIXTURE_LAYER)

## A WORK LAMP IS A FILL LIGHT, NOT A SECOND SUN. The sun itself runs at
## `light_specular` 0.6 (see scenes/atmosphere.tscn) and the spawn-menu thumbnail
## key light at 0.10, both for the same reason: a specular highlight is the part
## of a light that clips first, because its peak is roughly `F0/(pi*a^2)` and
## does not care how modest the diffuse term is. 0.25 keeps a wet-looking sheen
## on the metal it stands beside and takes the grazing highlight off the plaza.
const SPECULAR := 0.25

## True inverse-square. Godot's default `omni_attenuation` is 1.0, which is a
## deliberately SOFTER-than-physical falloff and is fine for a fitting hung
## 2.5 m up; this one hangs 1.05 m over the concrete, where the difference is the
## whole §2.4 problem. At 2.0 the pool is tighter and brighter in the middle,
## which is also what a shaded work lamp looks like.
const ATTENUATION := 2.0

## The floodlight's own falloff. A SPOT is aimed, so unlike the work lamp it is
## routinely pointed at something a metre away — and the whole §2.4 budget is
## spent in the first metre of a `pow(1 - d/range, a)` curve. 2.0 is the same
## true-inverse-square argument the omni makes, one light type along.
const SPOT_ATTENUATION := 2.0
## How sharply the cone's edge falls off. 0.4 is a soft-edged work floodlight
## rather than a theatre spot; a hard edge on an untextured lens reads as a
## rendering artefact rather than as a beam.
const SPOT_ANGLE_ATTENUATION := 0.4

static var _out: Dictionary = {}         ## Light3D -> {owner, revoke}
static var _order: Array = []            ## the same lights, oldest first


## Hang an omni light on `host`. `on_revoke` is called (with no arguments) if a
## later borrower takes this light back; see the header.
##
## The first four arguments are exactly the signature `EntityLamp` has always
## called, so this stayed source-compatible when the pool grew a policy.
static func take(host: Node3D, at: Vector3, light_range: float,
		energy: float, on_revoke: Callable = Callable()) -> OmniLight3D:
	if host == null or not host.is_inside_tree():
		return null
	_make_room()
	var l := OmniLight3D.new()
	l.omni_range = light_range
	l.omni_attenuation = ATTENUATION
	_dress(l, host, at, energy, on_revoke)
	return l


## Hang an aimed SPOT light on `host`, shining along the host's local -Z.
##
## -Z AND NOT +X, WHICH THE ENTITY POINTS ALONG. Godot's `SpotLight3D` shines
## down its own -Z and there is no property to change that, so `LampLink` gives
## the light a basis of its own rather than inheriting the fitting's; this
## function takes the direction it is to shine in and builds that basis, so no
## caller has to remember which way a Godot light faces.
static func take_spot(host: Node3D, at: Vector3, dir: Vector3, light_range: float,
		energy: float, angle_deg: float,
		on_revoke: Callable = Callable()) -> SpotLight3D:
	if host == null or not host.is_inside_tree():
		return null
	_make_room()
	var l := SpotLight3D.new()
	l.spot_range = light_range
	l.spot_attenuation = SPOT_ATTENUATION
	l.spot_angle = clampf(angle_deg, 1.0, 89.0)
	l.spot_angle_attenuation = SPOT_ANGLE_ATTENUATION
	_dress(l, host, at, energy, on_revoke)
	aim_spot(l, dir)
	return l


## Point a live pooled spot along `dir`, in the parent's own space. Called every
## frame by a lamp riding a contraption, so it is deliberately allocation-free.
static func aim_spot(l: SpotLight3D, dir: Vector3) -> void:
	if l == null or not is_instance_valid(l):
		return
	var z := -dir
	if z.length_squared() < 1e-8:
		z = Vector3.BACK
	z = z.normalized()
	var up := Vector3.UP
	if absf(z.dot(up)) > 0.99:
		up = Vector3.FORWARD
	var x := up.cross(z).normalized()
	var y := z.cross(x).normalized()
	l.basis = Basis(x, y, z)


static func _dress(l: Light3D, host: Node3D, at: Vector3, energy: float,
		on_revoke: Callable) -> void:
	l.name = "pooled_light"
	l.add_to_group(GROUP)
	l.light_color = Color("#fff4e0")       ## the sun's colour, §4
	l.light_energy = energy
	l.light_specular = SPECULAR
	l.light_cull_mask = CULL_MASK
	# One shadow-caster besides the sun is the screenshot room's, by §4's own
	# words. A work lamp is a fill light, not a second sun.
	l.shadow_enabled = false
	host.add_child(l)
	l.position = at
	_out[l] = {"owner": host, "revoke": on_revoke}
	_order.append(l)


## Evict the oldest borrower if the pool is full. See the header for why the
## policy is "oldest goes" and not "newest is refused".
static func _make_room() -> void:
	_sweep()
	while _order.size() >= CAP:
		_revoke(_order[0])


static func _revoke(l: Object) -> void:
	var entry: Variant = _out.get(l, null)
	_order.erase(l)
	_out.erase(l)
	if entry is Dictionary:
		var cb: Variant = (entry as Dictionary).get("revoke")
		if cb is Callable and (cb as Callable).is_valid():
			(cb as Callable).call()
	if is_instance_valid(l):
		(l as Node).queue_free()


static func give_back(l: Light3D) -> void:
	if l == null:
		return
	_out.erase(l)
	_order.erase(l)
	if is_instance_valid(l):
		l.queue_free()


static func in_use() -> int:
	_sweep()
	return _order.size()


static func capacity() -> int:
	return CAP


## The nodes currently holding one of the pool's lights, oldest first. A
## scenario reads this to prove WHICH lamp lost its slot, not just how many did.
static func holders() -> Array:
	_sweep()
	var out: Array = []
	for l in _order:
		var e: Dictionary = _out[l]
		if is_instance_valid(e["owner"]):
			out.append(e["owner"])
	return out


static func _sweep() -> void:
	for l in _order.duplicate():
		if not is_instance_valid(l) or not is_instance_valid((_out[l] as Dictionary)["owner"]):
			_out.erase(l)
			_order.erase(l)
