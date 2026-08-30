extends ToolConstraint
class_name BalloonLink

## A BALLOON ON A STRING — the lift, the air it is floating in, and the catenary
## that ties it to whatever it is carrying.
##
## `body_a` is the balloon entity, `body_b` is the prop it is tied to.
##
## ---------------------------------------------------------------------------
## THE STRING IS THE EXISTING ROPE, NOT A SECOND ONE
## ---------------------------------------------------------------------------
## `RopeLink` is already a solved catenary and a one-sided distance constraint
## that has been measured to 0.0167 m of stretch under a 75 kg crate, and its
## header carries three hard-won lessons about writing a constraint against
## Godot's impulse API. Writing a second cable here would have thrown all of that
## away for a rope that hangs from the top instead of the bottom. So a balloon
## OWNS a RopeLink: the string sags when the balloon is not pulling and goes
## straight when it is, which is the clearest read in the game of whether a
## balloon is doing anything.
##
## ---------------------------------------------------------------------------
## WHY THE BALLOON REACHES A CEILING INSTEAD OF LEAVING
## ---------------------------------------------------------------------------
## The brief asks for a balloon-lifted crate that "reaches a stable equilibrium
## rather than accelerating away or oscillating". A constant upward force cannot
## do that — it either loses to gravity and never lifts, or wins and leaves the
## map. So the lift falls off with altitude the way a real one does, through an
## exponential atmosphere:
##
##     lift(y) = LIFT * exp(-y / SCALE_HEIGHT)
##
## which puts the equilibrium at `y = SCALE_HEIGHT * ln(LIFT_kg / load_kg)` — a
## real, predictable ceiling that moves when you change the setting, and a
## restoring force either side of it. Turn the lift up and the crate goes higher;
## overload the balloon and it never leaves the ground. Both are legible from the
## one number on the HUD.
##
## ---------------------------------------------------------------------------
## AND WHY IT DOES NOT PORPOISE, WHICH IS THE OTHER HALF OF THE BRIEF
## ---------------------------------------------------------------------------
## An exponential atmosphere is a spring, so a balloon in one is an oscillator:
## the restoring gradient at equilibrium is `dF/dy = -load_weight / SCALE_HEIGHT`
## and an undamped 75 kg crate on a 6 m scale height bobs with a six-second
## period, forever. The drag term is therefore NOT a guessed number — it is
## computed at runtime as the CRITICAL DAMPING COEFFICIENT for the mass the
## balloon is actually carrying:
##
##     w  = sqrt(load_weight / (SCALE_HEIGHT * total_mass))
##     c  = 2 * ZETA * total_mass * w
##
## so the same balloon lifting a plank and lifting a girder both settle without
## overshoot, and nothing has to be re-tuned per load. ZETA is just under 1
## because a hair of overshoot reads as a balloon and perfect deadbeat reads as a
## lift.
##
## ---------------------------------------------------------------------------
## THE BALLOON'S RIGID-BODY MASS IS NOT ITS SHELL MASS, AND THAT IS DELIBERATE
## ---------------------------------------------------------------------------
## The envelope really is 0.68 kg of latex (measured, in `tool_balloon.py`), and
## a 0.68 kg body with 1.5 kN of lift in it accelerates at 2,200 m/s^2 — it
## crosses the whole string in one physics frame, and the rope then has to take
## 18 m/s out of it every frame for ever. The result is a string that visibly
## buzzes and a solver doing a great deal of work to stand still.
##
## Physically, a balloon does not accelerate like its skin: it drags its own
## volume of air with it, and this one is dragging a lift's worth. So the body
## carries an ADDED MASS proportional to the lift it is set to, its own weight is
## folded into that lift figure (which is why `gravity_scale` is 0 and the
## setting reads in kilograms of LIFT rather than newtons of force), and the
## string becomes a well-conditioned constraint between two comparable masses.
## The visible cost is that a balloon hauled about with the Grip Beam feels
## heavier than a party balloon; the alternative was a string that rings.

const KIND := "balloon"

const LIFT_MIN := 5.0              ## kg of lift
const LIFT_MAX := 600.0
## 5 kg was 119 presses of `=` to cross the range, which is not a setting, it is
## a chore. 20 kg crosses it in 30 and is still finer than the difference between
## any two props in the library.
const LIFT_STEP := 20.0
## THE DEFAULT HAS TO LIFT THE GAME'S OWN CRATE, and at 120 kg it did not.
##
## The ceiling is `SCALE_HEIGHT * ln(lift / load)`, so 120 kg on the 74.8 kg
## `prop_crate_wood` put the BALLOON at 2.83 m — and the balloon's neck, its
## 1.46 m of string and the crate's own half-height eat 2.32 m of that, so the
## crate's equilibrium was 0.51 m, i.e. BELOW where it was already sitting on the
## plaza. A balloon whose default setting cannot get the default crate off the
## ground teaches the player that the tool does not work.
##
## 250 kg puts the ceiling at 6*ln(3.34) = 7.23 m and the crate at about 4.9 m —
## plainly airborne, in one camera shot, and still nowhere near lifting the
## 760 kg concrete ramp. The cost is the added mass (0.30 x lift, see below), so
## the default balloon is a 75 kg body: heavy in the Grip Beam, but the
## alternative is a string that rings.
const LIFT_DEFAULT := 250.0

const STRING_MIN := 0.4            ## metres from the surface to the neck
const STRING_MAX := 6.0
const STRING_STEP := 0.2
const STRING_DEFAULT := 1.4

## Metres of altitude per e-fold of lift. 6 m puts a 2:1 overloaded balloon about
## 4 m up — high enough to be plainly airborne over the plaza, low enough that
## the whole event fits in one camera shot.
const SCALE_HEIGHT := 6.0
const GRAVITY := 9.8               ## the RigidBody default; lift is quoted in kg
const ZETA := 0.92                 ## see the damping note above
const ADDED_MASS := 0.30           ## kg of body mass per kg of lift
## The string is tied a hair long so it starts slack and visibly goes taut as
## the balloon takes up the load — hard rule 6 applied to "is it lifting yet".
const STRING_SLACK := 0.06

## §3 gives the balloon three hues and they are all used: the tool cycles them so
## a raft of balloons is not a wall of one colour. Derived once from the baked
## envelope material and shared, exactly as the prop registry shares its tints.
const HUES := [Color("#e05c6e"), Color("#4a90d9"), Color("#3fa66b")]
static var _hue_cache: Dictionary = {}

var lift_kg := LIFT_DEFAULT
var string_len := STRING_DEFAULT
var hue := 0

var _rope: RopeLink
var _shell_mass := 1.0


# =====================================================================
#  construction
# =====================================================================
static func tether(balloon: RigidBody3D, prop: RigidBody3D, anchor: Vector3,
		host: Node, kg: float, length: float, colour: int) -> BalloonLink:
	if balloon == null or prop == null or balloon == prop:
		return null
	if not is_instance_valid(balloon) or not is_instance_valid(prop):
		return null
	var l := BalloonLink.new()
	l.kind = KIND
	l.name = "balloon_link"
	l.lift_kg = clampf(kg, LIFT_MIN, LIFT_MAX)
	l.string_len = clampf(length, STRING_MIN, STRING_MAX)
	l.hue = posmod(colour, HUES.size())
	l._anchor = anchor
	l.attach(balloon, prop, host)
	return l


var _anchor := Vector3.ZERO         ## world tie point on the prop, at build time


func _build() -> void:
	var b := body_a as RigidBody3D
	if b == null or body_b == null:
		break_now()
		return
	_shell_mass = float(ToolEntity.num(ToolEntity.id_of(b), "mass", b.mass))
	# §7: "Balloon: a rubbery squeak on spawn and on collision."
	#
	# THE COLLISION HALF IS ONE LINE OF METADATA. The shell's physics material is
	# `rubber`, the same as the wheel's tyre, and the audio director picks an
	# impact voice off that kind — which would give a balloon the wheel's dead
	# thump. `sfx_impact` lets a body name its own voice, so the decision that a
	# balloon squeaks lives here, in the balloon, rather than as a special case
	# inside the audio system. Everything else about the impact — the velocity
	# floor, the cooldown, the pitch off mass and speed — is the shared path.
	b.set_meta("sfx_impact", "balloon_squeak")
	Sfx.play("balloon_squeak", b.global_position,
			{"kind": "entity", "db": -12.0, "pitch": 1.0,
			"unit": 4.0, "material": "latex"})
	b.gravity_scale = 0.0            # its weight is inside the lift figure
	b.can_sleep = false              # a body with no gravity and a force on it
	                                 # must not be parked by the island heuristic
	_apply_mass()
	_paint()

	var neck := b.global_transform * ToolEntity.point(ToolEntity.id_of(b),
			"neck_local", Vector3(-0.3565, 0.0, 0.0))
	_rope = RopeLink.tie(b, neck, body_b as RigidBody3D, _anchor,
			STRING_SLACK, self)
	if _rope == null:
		break_now()
		return


func _unwind() -> void:
	if _rope != null and is_instance_valid(_rope):
		_rope.break_now()
	if body_a != null and is_instance_valid(body_a) and not body_a.is_queued_for_deletion():
		body_a.queue_free()


func _apply_mass() -> void:
	var b := body_a as RigidBody3D
	if b != null and is_instance_valid(b):
		b.mass = maxf(_shell_mass, lift_kg * ADDED_MASS)


## §3's three balloon hues, as an instance-level override of the surface whose
## baked material is the envelope. One shared Material per hue, however many
## balloons are in the air.
func _paint() -> void:
	var mi := SandboxTool.mesh_of(body_a)
	if mi == null or mi.mesh == null:
		return
	var col: Color = HUES[posmod(hue, HUES.size())]
	for i in mi.mesh.get_surface_count():
		var base := mi.mesh.surface_get_material(i)
		if base == null or not base.resource_name.contains("balloon"):
			continue
		mi.set_surface_override_material(i, _hue_material(base, col))


static func _hue_material(base: Material, col: Color) -> Material:
	var key := col.to_html(false)
	if _hue_cache.has(key):
		return _hue_cache[key]
	var m := (base as StandardMaterial3D).duplicate() as StandardMaterial3D
	m.resource_name = "mat_balloon_%s" % key
	m.albedo_color = col
	_hue_cache[key] = m
	return m


# =====================================================================
#  readouts
# =====================================================================
func rope() -> RopeLink:
	return _rope

## The body the balloon is actually carrying (the weld root of the tied prop).
func load_body() -> RigidBody3D:
	return WeldLink.root_of(body_b)

## Newtons of lift at the balloon's current altitude.
func lift_now() -> float:
	return lift_kg * GRAVITY * air_density(_height())

## The altitude this balloon will settle at, metres above the ground, given what
## it is currently carrying. A scenario checks the measured equilibrium against
## this rather than against a number typed into the test.
func predicted_ceiling() -> float:
	var load := load_body()
	if load == null or load.freeze or load.mass <= 0.0:
		return SCALE_HEIGHT * 6.0
	return SCALE_HEIGHT * log(maxf(lift_kg / load.mass, 1.0001))

func set_lift(kg: float) -> void:
	lift_kg = clampf(kg, LIFT_MIN, LIFT_MAX)
	_apply_mass()


static func air_density(y: float) -> float:
	return exp(-maxf(y, 0.0) / SCALE_HEIGHT)


func _height() -> float:
	return (body_a as Node3D).global_position.y if body_a != null \
			and is_instance_valid(body_a) else 0.0


# =====================================================================
#  the lift
# =====================================================================
func _physics_process(delta: float) -> void:
	if not ends_alive():
		break_now()
		return
	var b := body_a as RigidBody3D
	if b == null or b.freeze:
		return
	b.apply_central_force(Vector3.UP * lift_now())

	# Critical-ish damping for whatever it is carrying. Recomputed every frame
	# because the load can change under it — a crate gets welded to another
	# crate, or the rope is cut and there is suddenly nothing on the end.
	var load := load_body()
	var load_mass: float = load.mass if load != null and not load.freeze else 0.0
	var total := b.mass + load_mass
	var w := sqrt(maxf(load_mass * GRAVITY, 1.0) / (SCALE_HEIGHT * maxf(total, 0.01)))
	b.apply_central_force(-b.linear_velocity * _damping(b, total, w, delta))


## A DAMPER MAY BRING A BODY TO REST. IT MAY NOT THROW IT BACKWARDS.
##
## The coefficient above is sized for the WHOLE system (balloon + load) because
## that is the oscillator whose ringing it exists to kill — but the force is
## applied to the BALLOON alone, so what the balloon actually experiences is
## `c / m_balloon`, and explicit integration is unconditionally unstable once
## `c * dt / m` passes 2.
##
## The balloon's mass is `ADDED_MASS * lift`, so that ratio blows up exactly when
## a small balloon is tied to a big load — which is not a corner case, it is
## "turn the lift down on something heavy". MEASURED, before this clamp: a 5 kg
## balloon on the 74.8 kg crate gave `c/m*dt` = 1.97, one step from divergence,
## and `tool_balloon` watched the pair fling itself to **y = 79 m and y = -73 m**
## in about a second.
##
## `m/dt` is the coefficient that removes exactly all of the velocity in one
## step and no more; anything past it is the damper adding energy. At the default
## 250 kg of lift the honest coefficient is 249 against a ceiling of 4,500, so
## this never engages in ordinary use — it only stops the pathological end of the
## setting range from being a catapult.
static func _damping(b: RigidBody3D, total: float, w: float, delta: float) -> float:
	var c := 2.0 * ZETA * total * w
	if delta <= 0.0:
		return c
	return minf(c, b.mass / delta)
