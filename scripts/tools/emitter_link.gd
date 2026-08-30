extends ToolConstraint
class_name EmitterLink

## AN EMITTER BOLTED TO SOMETHING — the mount, the timer, and the plume.
##
## `body_a` is the emitter fitting, `body_b` is the prop it was placed on (or
## null, for one stuck to the world). It is WELDED, for `thruster_link.gd`'s
## three reasons, so an emitter rides a contraption and a blast that cuts the
## weld leaves a loose bottle rolling about still puffing.
##
## ---------------------------------------------------------------------------
## THE PLUME IS A CHILD OF THE FITTING, AND THAT IS THE WHOLE LIFETIME STORY
## ---------------------------------------------------------------------------
## §9 asks for pooled particles that die with their emitter. `EmitterFx` is
## `add_child`ed to `body_a`, and `_unwind()` frees `body_a` — so the Remover,
## an undo, a cleanup, a dynamite blast and a save being loaded over the top all
## stop the plume by exactly the mechanism that removes the device. There is
## nothing to unregister and no global particle list to leak into.
##
## ---------------------------------------------------------------------------
## IT IS A TIMER, AND THE TIMER IS THE SETTING
## ---------------------------------------------------------------------------
## `rate` is particles per second, 1 to 30, and it is the FIRST setting so `-`
## and `=` reach it. That is the axis a player actually wants: the difference
## between a wisp coming off a vent and a machine that is about to catch fire.
## The mouse wheel picks WHICH effect, because there are only three of them and
## a wheel through a short ring is the gesture the Colour tool already uses for
## exactly that shape of choice.
##
## ---------------------------------------------------------------------------
## HARD RULE 6: AN EMITTER THAT IS SWITCHED OFF LOOKS SWITCHED OFF
## ---------------------------------------------------------------------------
## A device whose only output is particles is invisible the moment you stop it,
## which is precisely the state rule 6 exists for. So the fitting's two hazard
## bands go emissive while it is running and plain when it is not — the emission
## is §3's own `#d9b83a` at a low multiplier, well under §4's glow threshold, so
## a running emitter reads at ten metres without adding a bloom source.

const KIND := "emitter"

const RATE_MIN := 1.0             ## particles per second
const RATE_MAX := 30.0
const RATE_STEP := 1.0
## Eight a second is the rate at which a `PLUME_DEFAULT` puff pool reads as a
## continuous plume rather than as a string of separate blobs: a smoke puff
## lives 1.60 s and grows to about 1.0 m across, so eight of them overlap by
## roughly a diameter. Faster looks like a fire; slower looks like a fault.
const RATE_DEFAULT := 8.0

const PLUME_MIN := 0.4            ## a multiplier on speed and puff size
const PLUME_MAX := 2.6
const PLUME_STEP := 0.2
const PLUME_DEFAULT := 1.0

## §3's plastic yellow, which is what the bands are baked as. Emissive at a
## multiplier chosen the way `lamp.gd` chose its own: high enough to read as
## LIT against the same hue unlit, low enough that the surface never approaches
## §2.4's ceiling and nowhere near §4's glow threshold of 1.5.
const BAND_HEX := "#d9b83a"
const BAND_EMISSION := 0.55

var rate := RATE_DEFAULT
var plume := PLUME_DEFAULT
var effect := EmitterFx.SMOKE
var on := true

var _weld: WeldLink
var _fx: EmitterFx
var _nozzle_local := Vector3(0.124, 0.0, 0.0)


# =====================================================================
#  construction
# =====================================================================
static func fit(emitter: RigidBody3D, prop: RigidBody3D, host: Node,
		hz: float = RATE_DEFAULT, size: float = PLUME_DEFAULT,
		fx: int = EmitterFx.SMOKE, running: bool = true) -> EmitterLink:
	if emitter == null or not is_instance_valid(emitter):
		return null
	var l := EmitterLink.new()
	l.kind = KIND
	l.name = "emitter_link"
	l.rate = clampf(hz, RATE_MIN, RATE_MAX)
	l.plume = clampf(size, PLUME_MIN, PLUME_MAX)
	l.effect = clampi(fx, 0, EmitterFx.EFFECTS.size() - 1)
	l.on = running
	l.attach(emitter, prop, host)
	return l


static func on_entity(body: Node) -> EmitterLink:
	for c in ToolConstraint.for_body(body):
		if c is EmitterLink:
			return c as EmitterLink
	return null


func _build() -> void:
	var b := body_a as RigidBody3D
	if b == null:
		break_now()
		return
	_nozzle_local = ToolEntity.point(ToolEntity.id_of(b), "nozzle_local",
			Vector3(0.124, 0.0, 0.0))
	if body_b != null and is_instance_valid(body_b):
		_weld = WeldLink.weld(b, body_b as RigidBody3D, self)
	else:
		# Stuck to the world: frozen where it was put, the Grip Beam's way, so R
		# thaws it (`button_link.gd` and `lamp_link.gd` make the same call).
		b.linear_velocity = Vector3.ZERO
		b.angular_velocity = Vector3.ZERO
		b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		b.freeze = true
		b.set_meta("gripbeam_frozen", true)
	_fx = EmitterFx.new()
	_fx.name = "plume"
	b.add_child(_fx)
	_fx.set_effect(effect)
	_paint()


func _unwind() -> void:
	if _weld != null and is_instance_valid(_weld):
		_weld.break_now()
	# The fitting is OUR entity and the plume is its child, so both go here.
	if body_a != null and is_instance_valid(body_a) and not body_a.is_queued_for_deletion():
		body_a.queue_free()


# =====================================================================
#  the plume
# =====================================================================
func nozzle_position() -> Vector3:
	if body_a == null or not is_instance_valid(body_a):
		return Vector3.ZERO
	return (body_a as Node3D).global_transform * _nozzle_local


func plume_direction() -> Vector3:
	if body_a == null or not is_instance_valid(body_a):
		return Vector3.RIGHT
	return (body_a as Node3D).global_basis.x.normalized()


func _process(_d: float) -> void:
	if _fx == null or not is_instance_valid(_fx) or not ends_alive_here():
		return
	_fx.set_jet(nozzle_position(), plume_direction(), on, rate, plume)


## `ends_alive()` asks about BOTH ends, and this link legitimately has one when
## it is stuck to the world. Only `body_a` has to be alive for a plume.
func ends_alive_here() -> bool:
	return body_a != null and is_instance_valid(body_a)


# =====================================================================
#  settings
# =====================================================================
func set_rate(v: float) -> void:
	rate = clampf(v, RATE_MIN, RATE_MAX)


func set_plume(v: float) -> void:
	plume = clampf(v, PLUME_MIN, PLUME_MAX)


func set_effect(e: int) -> void:
	effect = clampi(e, 0, EmitterFx.EFFECTS.size() - 1)
	if _fx != null and is_instance_valid(_fx):
		_fx.set_effect(effect)


func set_on(v: bool) -> void:
	if v == on:
		return
	on = v
	_paint()


# =====================================================================
#  readouts
# =====================================================================
func live_particles() -> int:
	return _fx.live_particles() if _fx != null and is_instance_valid(_fx) else 0


func emitted() -> int:
	return _fx.emitted() if _fx != null and is_instance_valid(_fx) else 0


func plume_aabb() -> AABB:
	return _fx.plume_aabb() if _fx != null and is_instance_valid(_fx) else AABB()


func effect_name() -> String:
	return EmitterFx.effect_name(effect)


func fx() -> EmitterFx:
	return _fx


# =====================================================================
#  the picture (hard rule 6)
# =====================================================================
func _paint() -> void:
	var b := body_a as RigidBody3D
	if b == null or not is_instance_valid(b):
		return
	var e := BAND_EMISSION if on else 0.0
	SandboxEntity.paint_surface(b, "hazard",
			"emitter_band_%s" % ("on" if on else "off"),
			func(base: Material) -> Material:
				var m := SandboxEntity.derive_std(base)
				m.emission_enabled = on
				m.emission = Color(BAND_HEX)
				m.emission_energy_multiplier = e
				m.resource_name = "tool_emitter_band_%s" % ("on" if on else "off")
				return m)
