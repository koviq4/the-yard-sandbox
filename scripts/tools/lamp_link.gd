extends ToolConstraint
class_name LampLink

## A FLOODLIGHT BOLTED TO SOMETHING — the mount, the pooled light, and the two
## states a lamp in this game is allowed to be in.
##
## `body_a` is the floodlight entity, `body_b` is the prop it was placed on (or
## null, for one stuck to the world). It is WELDED, for the three reasons
## `thruster_link.gd`'s header lists in full — zero drift, the right body gets
## driven, and a blast that cuts the weld leaves a loose lamp rolling about
## still lit — so a lamp rides a contraption without a line written here.
##
## ---------------------------------------------------------------------------
## TWO THINGS LIGHT UP AND THEY ARE NOT THE SAME THING (`lamp.gd`'s rule)
## ---------------------------------------------------------------------------
## The LENS goes emissive. That costs nothing, every floodlight in the world
## gets it, and it is hard rule 6: a lamp that is switched on looks switched on
## from any angle, whatever else is true.
##
## The SpotLight3D that actually throws light on the yard comes out of
## `LightPool`, which caps the WHOLE GAME at `LightPool.CAP` borrowed lights
## because §4 caps the realtime count at eight and the Yard has already spent
## five. When the pool is full the newest lamp takes the oldest one's slot (that
## file's header argues the policy); the lamp that lost it is **demoted, not
## switched off**, and says so three ways:
##
##   * its lens drops from `EMISSION_ON` to `EMISSION_STANDBY`, so you can see
##     which of the lamps in front of you is the one that stopped casting;
##   * `casting()` returns false, which is what the tool's hint line reads;
##   * it keeps its place in the queue, so switching it off and on again takes
##     the slot back — one gesture, and it is the same gesture that lost it.
##
## ---------------------------------------------------------------------------
## THERE IS NO VISIBLE BEAM CONE, AND THAT IS DELIBERATE
## ---------------------------------------------------------------------------
## §2 hard rule 4 has been broken five times by five separate waves, every one
## of them by a new bright source — a sun disc, interior fluorescents, a lamp
## fitting, additive beam hoops, a muzzle flash. An additive cone hanging in the
## air in front of a floodlight would be the sixth, and it would buy nothing: the
## state "this lamp is casting" is already legible from the pool of light on the
## ground, which is the thing a work lamp is FOR. The lens emission carries the
## on/standby distinction and nothing in this file draws into the frame above
## §2.4's `#f2f3f0` ceiling.
##
## ---------------------------------------------------------------------------
## THE AIM
## ---------------------------------------------------------------------------
## `place_tool.gd`'s rule puts the fitting's local +X on the surface normal, so
## a floodlight throws its cone straight out of the face you clicked. `tilt`
## then rakes the beam down from that by up to 70 degrees, about the fitting's
## own local Z — which is the horizontal, because `PlaceTool.place_basis()` pins
## the roll to world up. That is what lets you bolt one to a wall at head height
## and light the floor in front of it instead of the building opposite.
##
## The light is a CHILD of the entity body, so it follows the fitting for free
## and there is no per-frame pose code. A welded member's node is one physics
## step stale (thruster_link.gd's third header block) and for a light that is
## invisible; for a force it would not be.

const KIND := "lamp"

## §2.4's brightest permitted value, as the emission colour. The ALBEDO stays
## the baked off-white — `lamp.gd`'s measured argument, in one line: a white
## albedo on an upward-facing face clips §2.4 in plain sunlight before anything
## is switched on at all.
const HEX_EMIT := "#f2f3f0"
const EMISSION_ON := 0.80
## Demoted: lit, but not lighting. Low enough to read as "this one is not the
## one doing the work" beside a lamp at 0.80, high enough not to read as OFF.
const EMISSION_STANDBY := 0.22

## =====================================================================
##  THE SETTINGS, AND WHY THE BRIGHTNESS CEILING IS WHERE IT IS
## =====================================================================
## `ENERGY_DEFAULT` is the work lamp's own `light_energy`, and that number is
## not a taste: `entity_props.py` derives it from §2.4's headroom and
## `entity_lamp.gd` re-measures it every run over forty patches of plaza. Sunlit
## plaza sits at about 0.60 of scene linear and 2.4's ceiling is 1.32 after the
## 0.7 tonemap exposure, so a lamp may add at most about 0.72 anywhere a player
## can see, and 1.6 spends about 0.59 of that at a metre.
##
## A SPOT SPENDS IT FASTER THAN AN OMNI, which is the one thing that had to be
## re-derived rather than copied. The same energy through a 34-degree cone is
## concentrated by roughly `2/(1 - cos(theta))` = 12.7x against an isotropic
## point... except that Godot's spot does NOT renormalise by solid angle: its
## `light_energy` is the same radiometric quantity as the omni's and the cone
## only MASKS it. So the concentration factor is 1.0 and the ceiling is the
## omni's ceiling. That is asserted rather than assumed —
## `tests/scenarios/tool_lamp.gd` section D photographs a lamp 1.1 m off a wall
## at `ENERGY_MAX` and counts every pixel over `#f2f3f0`.
const ENERGY_MIN := 0.4
const ENERGY_MAX := 2.4
const ENERGY_STEP := 0.2
const ENERGY_DEFAULT := 1.6

const SPREAD_MIN := 12.0          ## degrees, half-angle of the cone
const SPREAD_MAX := 70.0
const SPREAD_STEP := 2.0
const SPREAD_DEFAULT := 34.0

const TILT_MIN := 0.0             ## degrees the beam is raked down from the normal
const TILT_MAX := 70.0
const TILT_STEP := 5.0
const TILT_DEFAULT := 0.0

## Metres. The floor of the pool's `pow(1 - d/range, 2)` falloff, so it is also
## how far the light reaches at all.
const RANGE_MIN := 4.0
const RANGE_MAX := 18.0
const RANGE_STEP := 1.0
const RANGE_DEFAULT := 12.0

var energy := ENERGY_DEFAULT
var spread := SPREAD_DEFAULT
var tilt := TILT_DEFAULT
var reach := RANGE_DEFAULT
var on := true

var _weld: WeldLink
var _light: SpotLight3D
var _light_at := Vector3(0.103, 0.0, 0.0)


# =====================================================================
#  construction
# =====================================================================
static func fit(lamp: RigidBody3D, prop: RigidBody3D, host: Node,
		e: float = ENERGY_DEFAULT, deg: float = SPREAD_DEFAULT,
		rake: float = TILT_DEFAULT, r: float = RANGE_DEFAULT,
		lit: bool = true) -> LampLink:
	if lamp == null or not is_instance_valid(lamp):
		return null
	var l := LampLink.new()
	l.kind = KIND
	l.name = "lamp_link"
	l.energy = clampf(e, ENERGY_MIN, ENERGY_MAX)
	l.spread = clampf(deg, SPREAD_MIN, SPREAD_MAX)
	l.tilt = clampf(rake, TILT_MIN, TILT_MAX)
	l.reach = clampf(r, RANGE_MIN, RANGE_MAX)
	l.on = lit
	l.attach(lamp, prop, host)
	return l


## The link fitted to this floodlight, if any. One per fitting by construction.
static func on_entity(body: Node) -> LampLink:
	for c in ToolConstraint.for_body(body):
		if c is LampLink:
			return c as LampLink
	return null


func _build() -> void:
	var b := body_a as RigidBody3D
	if b == null:
		break_now()
		return
	_light_at = ToolEntity.point(ToolEntity.id_of(b), "light_at",
			Vector3(0.103, 0.0, 0.0))
	_shroud(b)
	if body_b != null and is_instance_valid(body_b):
		_weld = WeldLink.weld(b, body_b as RigidBody3D, self)
	else:
		# Stuck to the world: nothing to weld to, so it stays where it was put.
		# Frozen the way the Grip Beam freezes a prop and flagged the same way,
		# so R thaws it and save/load sees one kind of frozen rather than two.
		# (`button_link.gd` makes the same call for the same reason.)
		b.linear_velocity = Vector3.ZERO
		b.angular_velocity = Vector3.ZERO
		b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		b.freeze = true
		b.set_meta("gripbeam_frozen", true)
	_apply()


## PUT THE FITTING ON THE LAYER THE POOLED LIGHTS CANNOT REACH. Godot's falloff
## carries a `pow(1 - d/range, attenuation)` term and this bulb sits 5 mm behind
## its own lens; `light_pool.gd`'s header records the 3,327 pure-white pixels
## that cost the work lamp before this existed. The SUN still lights the
## fitting, which `Yard.FIXTURE_LAYER` would not have allowed.
static func _shroud(b: RigidBody3D) -> void:
	for mi in b.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).layers = LightPool.FIXTURE_LAYER


func _unwind() -> void:
	_release()
	if _weld != null and is_instance_valid(_weld):
		_weld.break_now()
	# The floodlight is OUR entity, spawned as one half of this link; it has no
	# independent existence, so it goes when the link goes.
	if body_a != null and is_instance_valid(body_a) and not body_a.is_queued_for_deletion():
		body_a.queue_free()


# =====================================================================
#  the light
# =====================================================================
## The beam direction in the fitting's own frame: +X raked down towards -Y by
## `tilt`. See the header for why -Y is "down" here.
func beam_local() -> Vector3:
	var t := deg_to_rad(tilt)
	return Vector3(cos(t), -sin(t), 0.0)


## The beam direction in the world.
func beam_direction() -> Vector3:
	if body_a == null or not is_instance_valid(body_a):
		return Vector3.FORWARD
	return ((body_a as Node3D).global_basis * beam_local()).normalized()


func lens_position() -> Vector3:
	if body_a == null or not is_instance_valid(body_a):
		return Vector3.ZERO
	return (body_a as Node3D).global_transform * _light_at


## Is this lamp holding one of the pool's lights RIGHT NOW? False on a lamp that
## is switched on but was demoted when somebody lit a newer one.
func casting() -> bool:
	return on and _light != null and is_instance_valid(_light)


func set_on(v: bool) -> void:
	if v == on:
		return
	on = v
	_apply()


func set_energy(v: float) -> void:
	energy = clampf(v, ENERGY_MIN, ENERGY_MAX)
	if casting():
		_light.light_energy = energy


func set_spread(v: float) -> void:
	spread = clampf(v, SPREAD_MIN, SPREAD_MAX)
	if casting():
		_light.spot_angle = spread


func set_tilt(v: float) -> void:
	tilt = clampf(v, TILT_MIN, TILT_MAX)
	if casting():
		LightPool.aim_spot(_light, beam_local())


func set_reach(v: float) -> void:
	reach = clampf(v, RANGE_MIN, RANGE_MAX)
	if casting():
		_light.spot_range = reach


## Take a light, or give one back, so that the pool matches `on`.
func _apply() -> void:
	if on:
		if _light == null or not is_instance_valid(_light):
			_light = LightPool.take_spot(body_a as Node3D, _light_at, beam_local(),
					reach, energy, spread, _on_revoked)
	else:
		_release()
	_paint()


func _release() -> void:
	if _light != null and is_instance_valid(_light):
		LightPool.give_back(_light)
	_light = null


## Somebody else lit a lamp and the pool handed our slot to them. We stay ON —
## see the header — and the lens says so.
func _on_revoked() -> void:
	_light = null
	_paint()


# =====================================================================
#  the picture (hard rule 6)
# =====================================================================
func _paint() -> void:
	var b := body_a as RigidBody3D
	if b == null or not is_instance_valid(b):
		return
	var e := 0.0
	if on:
		e = EMISSION_ON if casting() else EMISSION_STANDBY
	var key := "lamp_lens_%d" % int(round(e * 100.0))
	SandboxEntity.paint_surface(b, "lens", key,
			func(base: Material) -> Material:
				var m := SandboxEntity.derive_std(base)
				m.emission_enabled = e > 0.0
				m.emission = Color(HEX_EMIT)
				m.emission_energy_multiplier = e
				# A DIFFUSER IS MATTE, and `mat_lamp.tres` and `lamp.gd` both
				# make this call for the same measured reason: a sharp mirror
				# lobe on a lens seen at a grazing angle takes the Fresnel term
				# to 1 and returns the whole sky IBL on top of the emission,
				# which is a single-pixel §2.4 clip nothing else can prevent.
				m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
				m.roughness = 0.9
				m.resource_name = "tool_lamp_lens_%.2f" % e
				return m)


# =====================================================================
#  readouts
# =====================================================================
func driven_body() -> RigidBody3D:
	return WeldLink.root_of(body_a)


## Where the beam lands, and on what — the number `tool_lamp.gd` samples to
## prove the lamp is lighting a real surface rather than the air.
func beam_hit() -> Dictionary:
	if body_a == null or not is_instance_valid(body_a) or not is_inside_tree():
		return {}
	var from := lens_position()
	var q := PhysicsRayQueryParameters3D.create(from, from + beam_direction() * reach)
	q.exclude = [body_a.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)
