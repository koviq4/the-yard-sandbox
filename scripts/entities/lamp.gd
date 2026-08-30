extends Node
class_name EntityLamp

## THE WORK LAMP. Press E: the bulb lights and it throws light on the ground.
##
## TWO THINGS LIGHT UP AND THEY ARE NOT THE SAME THING. The bulb SURFACE goes
## emissive — that is hard rule 6, it costs nothing, and every lamp in the world
## gets it. The OmniLight3D that actually illuminates the yard comes out of
## `LightPool`, which caps the whole game at `LightPool.CAP` of them because §4
## caps the realtime light count at eight and the Yard has already spent five. A lamp
## that cannot get one still switches on and still looks switched on; what it
## loses is the pool of light on the floor. That degradation is deliberate and
## `lit_by_pool()` reports it, so a scenario can tell the two apart.
##
## The light sits INSIDE the shade (the sidecar's `light_at`, authored in
## Blender), so it reads as coming from the fitting rather than from the air.
## It does NOT cast a shadow — §4 gives the yard one shadow-caster besides the
## sun and spends it on the screenshot room — so the shade does not actually
## occlude the pool on the floor; what the geometry buys is the position, not a
## cone.

signal switched(on: bool)

## ---------------------------------------------------------------------------
## THE LIT BULB IS AN EMISSION ON A GREY ALBEDO, NOT A WHITE ONE, AND THAT IS
## THE SAME ARGUMENT `assets/materials/mat_lamp.tres` ALREADY MAKES.
## ---------------------------------------------------------------------------
## This used to switch the albedo to `#f2f3f0` AND turn on a 1.1 emission of the
## same colour, on a surface that the pooled light was also blasting from 0.21 m
## away. Measured on a real carry frame: **3,327 pure-#ffffff pixels** on one
## lamp — the brightest thing in the yard by a mile, a flat hard-rule-4 failure,
## and over `glow_hdr_threshold` 1.5, which §4 reserves for the Grip Beam, the
## tool zaps and the thruster flames.
##
## Three things fix it and none of them is "make the lamp look off":
##   * the albedo stays the §3 trim grey in BOTH states. A real fitting's body is
##     not white, and a white albedo on an upward-facing face clips §2.4 in plain
##     sunlight before anything is switched on at all (the facade wave's rule:
##     UPWARD-FACING SURFACES ARE NEVER WHITE);
##   * the state is carried entirely by the EMISSION, which is what hard rule 6
##     wants anyway — "if you can't SEE the state, it doesn't exist";
##   * `SPECULAR_DISABLED`, exactly as `mat_lamp.tres` uses it: a diffuser seen
##     at a grazing angle takes the Fresnel term to 1 and returns the whole sky
##     IBL on top of its own emission, which is a single-pixel clip that nothing
##     else can prevent.
## ...and `LightPool` no longer lets a pooled light illuminate a lamp at all.
##
## 0.45 IS DERIVED, NOT DIALLED. The lens collar renders `rgb(176,180,183)` unlit,
## i.e. 0.652 of scene-linear before the 0.7 tonemap exposure; adding
## `0.887 * E` (the emission colour in linear) and re-encoding puts the collar at
## about 223/255 at E = 0.45 and an up-facing lens face at about 238 — under
## §2.4's 242 with the horizontal's own ~1.30x gain already in it, and 1.05 of
## scene linear against the 1.5 glow threshold, so it does not bloom.
const HEX_ON := "#f2f3f0"                ## §2.4's brightest permitted value
const HEX_OFF := "#8a8d92"               ## §3 building trim: the fitting's body
const EMISSION := 0.80

var on := false
var _body: RigidBody3D
var _light: OmniLight3D


func _ready() -> void:
	_body = get_parent() as RigidBody3D
	_shroud()
	_paint()


## PUT THE FITTING ON THE LAYER THE POOLED LIGHTS CANNOT REACH. Godot's omni
## falloff carries a `pow(distance, -attenuation)` term, and this bulb sits about
## 0.21 m from its own lens collar and 0.05 m from the inside of its own shade —
## a ~4.7x multiplier no energy setting can survive. `Yard.FIXTURE_LAYER` cannot
## be used for this: every light in the yard clears that bit, the SUN included,
## which is right for a fluorescent strip indoors and would leave a lamp standing
## on the plaza at noon completely sunless. `LightPool.FIXTURE_LAYER` is barred
## only to the pooled lights. See the block in `light_pool.gd`.
func _shroud() -> void:
	if _body == null:
		return
	for mi in _body.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).layers = LightPool.FIXTURE_LAYER


func _exit_tree() -> void:
	LightPool.give_back(_light)
	_light = null


func prompt() -> String:
	return "SWITCH OFF" if on else "SWITCH ON"


func use(_who: Node = null) -> void:
	set_on(not on)


func set_on(v: bool) -> void:
	if v == on:
		return
	on = v
	_paint()
	if on:
		var m := ToolEntity.meta(String(_body.get_meta("entity_id", "ent_lamp")))
		var at: Array = m.get("light_at", [0.0, 0.4, 0.0])
		# The last argument is the revoke callback the pool grew when the
		# utility wave's Floodlight joined it: with a policy of "the most
		# recently lit lamp wins", this lamp's light can be taken away by
		# somebody else's, and a stale `_light` pointing at a freed node is how
		# `lit_by_pool()` would start lying. Forgetting it is the whole
		# response — this file's own header already documents "lit but not
		# lighting" as a state a lamp is allowed to be in.
		_light = LightPool.take(_body,
				Vector3(float(at[0]), float(at[1]), float(at[2])),
				float(m.get("light_range", 7.5)),
				float(m.get("light_energy", 2.6)),
				func() -> void: _light = null)
	else:
		LightPool.give_back(_light)
		_light = null
	if _body != null:
		_body.set_meta("lamp_on", on)
	switched.emit(on)


## True when this lamp got one of the pool's lights. False means it is lit but
## not lighting — see the header.
func lit_by_pool() -> bool:
	return _light != null and is_instance_valid(_light)


func _paint() -> void:
	if _body == null:
		return
	SandboxEntity.paint_surface(_body, "bulb", "lamp_bulb_on" if on else "lamp_bulb_off",
			func(base: Material) -> Material:
				var m := SandboxEntity.derive_std(base)
				m.albedo_color = Color(HEX_OFF)
				m.emission_enabled = on
				m.emission = Color(HEX_ON)
				m.emission_energy_multiplier = EMISSION
				m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
				# A DIFFUSER IS MATTE. The Blender group is authored at
				# roughness 0.15 because it is the glass of an unlit bulb; lit,
				# it is a lampshade lens, and a sharp mirror lobe on it returns
				# the sky IBL straight into the ceiling on top of the emission.
				# `mat_lamp.tres` makes the same call at 0.9 for the same reason.
				m.roughness = 0.9
				m.resource_name = "ent_lamp_bulb_%s" % ("on" if on else "off")
				return m)
