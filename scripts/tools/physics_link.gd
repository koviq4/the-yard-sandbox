extends ToolConstraint
class_name PhysicsLink

## ONE PROP'S OWN GRAVITY, FRICTION AND BOUNCE — and a tag on it saying so.
##
## `body_a` is the prop. `body_b` is null: these are relationships between a
## prop and the WORLD's own numbers, so `physics` joins
## `SandboxState.SINGLE_KINDS` beside the Keep-Upright, the Trail and the Fire.
##
## ===========================================================================
##  GRAVITY IS A MULTIPLIER, AND IT COMPOSES WITH THE WORLD BY CONSTRUCTION
## ===========================================================================
## The environment wave made gravity adjustable and its handoff is explicit
## about what that cost: three separate tool files still believe in Earth
## because they hold `const GRAVITY := 9.8`. **This file holds no gravity
## constant at all.**
##
## `RigidBody3D.gravity_scale` multiplies whatever gravity the body receives
## from the space it is in — and what `YardEnv._apply_gravity()` writes is
## exactly that: an `Area3D` with `SPACE_OVERRIDE_REPLACE` covering the map,
## plus `ProjectSettings.default_gravity`. So a prop at 0.5 falls at half of
## whatever the world is set to:
##
##     Earth  9.80 -> 4.90        Moon   1.62 -> 0.81
##     Zero   0.00 -> 0.00        Heavy 19.60 -> 9.80
##
## That is not an arrangement between two files, it is one multiplication in the
## solver, and `tests/scenarios/tool_physprops.gd` measures a real dropped crate
## against `WorldGravity.world_g() * gravity` at all four presets. **A per-prop
## gravity written as an absolute m/s^2 would have been the fourth file in the
## handoff's list**, and it would fight the panel rather than compose with it.
##
## ===========================================================================
##  FRICTION IS A MULTIPLIER TOO, AND FOR THE SAME REASON — IT RAINS HERE
## ===========================================================================
## `Props.set_friction_scale()` is how weather works: every prop in the game
## shares ONE `PhysicsMaterial` per material kind, and rain writes 0.55 of the
## authored friction onto all four of them at once. A per-prop override that
## wrote an absolute friction would be a prop that does not get wet.
##
## So a prop with this device gets a `PhysicsMaterial` OF ITS OWN whose friction
## is recomputed every physics frame as
##
##     Props.PHYSICS_PROFILE[kind].friction  x  Props.friction_scale()  x  mu
##
## — the library's own number for what it is made of, times how wet the world
## is, times the player's multiplier. Change the material with the Colour tool
## and the base moves; start the rain and the middle term moves; neither needs a
## line here. The per-prop material is the one resource this file allocates, and
## it is bounded by "props the player has explicitly given a device to".
##
## BOUNCE IS THE ONE ABSOLUTE, deliberately. §5's four kinds sit at 0.03 to 0.32
## and a player who wants a bouncy crate wants a number, not "eleven times
## wood"; the range 0.00..0.95 covers dead to nearly-elastic on every prop in
## the library. It is initialised from the prop's own material so a fresh device
## changes nothing until you move something.
##
## ===========================================================================
##  §2 HARD RULE 5: "IF YOU MAKE A CRATE FRICTIONLESS IT MUST LOOK LIKE IT"
## ===========================================================================
## It cannot look like it — a frictionless wooden crate is a wooden crate — and
## that is exactly the case the rule anticipates, so the tool SAYS SO instead. A
## prop with this device wears a TAG: a small plate on the face you clicked with
## three bars on it, whose lengths are the three values and whose colours are
## §3's (beam blue for gravity, plastic yellow for friction, green for bounce).
## A bar at nothing is a value at nothing. And the tool's hint line prints all
## three as numbers whenever the crosshair is on a prop that has one, which is
## the same contract the Keep-Upright's hint has.
##
## ===========================================================================
##  IT DRIVES THE BODY THE SOLVER SIMULATES
## ===========================================================================
## `WeldLink.root_of()`, re-derived whenever the weld graph re-roots underneath
## us — `upright_link.gd` and `thruster_link.gd` both do this and both say why:
## a welded member has no colliders of its own and is driven by a
## `RemoteTransform3D`, so `gravity_scale` and `physics_material_override`
## written on it would do nothing at all. Bolt one to a member of a cart and it
## is the CART whose gravity changes, which is the only reading that does
## anything, and the hint line says which prop is really being driven.

const KIND := "physics"

const G_MIN := 0.0
const G_MAX := 3.0
const G_STEP := 0.1
const G_DEFAULT := 1.0

const MU_MIN := 0.0
const MU_MAX := 3.0
const MU_STEP := 0.1
const MU_DEFAULT := 1.0

const E_MIN := 0.0
const E_MAX := 0.95
const E_STEP := 0.05

## The tag. Sized to read at the ten metres a builder stands at without hiding
## the prop it is bolted to — the same bar `upright_link.gd`'s gyro is held to.
const PLATE_W := 0.34
const PLATE_H := 0.24
const PLATE_T := 0.012
const BAR_T := 0.030
const BAR_MAX := 0.26              ## metres of bar at the top of a range
const BAR_GAP := 0.070

## §3, and nothing invented: the beam/accent blue, the plastic yellow and the
## balloon green.
const HUE_G := "#3db8f2"
const HUE_MU := "#d9b83a"
const HUE_E := "#3fa66b"

static var _plate_mat: Material = preload("res://assets/materials/mat_prop_metal.tres")

var mount_local := Vector3.ZERO     ## where the tag sits, in body_a's frame
var gravity := G_DEFAULT            ## x world gravity
var friction := MU_DEFAULT          ## x the material's own, x how wet it is
var bounce := 0.06                  ## absolute; set from the prop on fit

var _root: RigidBody3D
var _mat: PhysicsMaterial
## EVERY BODY THIS DEVICE HAS EVER WRITTEN TO, AND WHAT IT LOOKED LIKE BEFORE.
##
## Recorded ONCE per body, and that word is the whole fix. The first version
## re-read the "original" every time `_recache()` adopted a root — and
## `WeldLink.root_of()` can hand back null for a frame while the weld graph is
## being rebuilt, so the next frame re-adopted the SAME body and recorded the
## value this device had just written as its original. RMB then "restored" a
## crate to 0.50x gravity. It failed one run in three, which is exactly how a
## bug like this gets shipped.
var _originals: Dictionary = {}
var _plate: MeshInstance3D
var _bars: Array[MeshInstance3D] = []
var _bar_mats: Array[Material] = []
var _last_mu := -1.0


# =====================================================================
#  construction
# =====================================================================
static func fit(prop: RigidBody3D, at: Vector3, host: Node,
		g: float = G_DEFAULT, mu: float = MU_DEFAULT,
		e: float = -1.0) -> PhysicsLink:
	if prop == null or not is_instance_valid(prop) or not prop.is_inside_tree():
		return null
	var l := PhysicsLink.new()
	l.kind = KIND
	l.name = "physics_link"
	l.gravity = clampf(g, G_MIN, G_MAX)
	l.friction = clampf(mu, MU_MIN, MU_MAX)
	# -1 means "whatever this prop is made of", which is what a fresh device
	# has to mean: fitting one must change nothing until a setting is moved.
	l.bounce = clampf(e, E_MIN, E_MAX) if e >= 0.0 else base_bounce(prop)
	l.mount_local = prop.global_transform.affine_inverse() * at
	l.attach(prop, null, host)
	return l


static func on_prop(prop: Node) -> PhysicsLink:
	for c in ToolConstraint.for_body(prop):
		if c is PhysicsLink:
			return c as PhysicsLink
	return null


## The library's own friction for whatever this prop is made of, BEFORE the
## weather and before the player. Read out of the registry rather than copied.
static func base_friction(prop: Node) -> float:
	var kind := SandboxProp.kind_of(prop)
	var profile: Dictionary = Props.PHYSICS_PROFILE.get(kind, {})
	return float(profile.get("friction", 0.6))


static func base_bounce(prop: Node) -> float:
	var kind := SandboxProp.kind_of(prop)
	var profile: Dictionary = Props.PHYSICS_PROFILE.get(kind, {})
	return float(profile.get("bounce", 0.05))


func _build() -> void:
	if body_a == null or not is_instance_valid(body_a):
		break_now()
		return
	_mat = PhysicsMaterial.new()
	_mat.resource_name = "physics_tool_override"
	# AFTER the material exists: `_recache()` adopts the root and immediately
	# calls `_apply()`, which needs something to write the friction into.
	_recache()
	if _root == null:
		break_now()
		return
	_build_tag()
	_redraw()


func _unwind() -> void:
	# STOP DRIVING BEFORE PUTTING ANYTHING BACK, and this is the second half of
	# the same bug the `_originals` comment describes. `break_now()` calls
	# `_unwind()` and then `queue_free()`, and a queued node is not a freed node:
	# its `_physics_process` still runs for the rest of the frame, and `_apply()`
	# cheerfully wrote the device's gravity scale straight back over the value
	# that had just been restored. Measured: one run in two, RMB left a crate at
	# 0.50x. Godot's own `set_physics_process(false)` is the whole fix.
	set_physics_process(false)
	set_process(false)
	# Put every body this device touched back the way it was FOUND. A device you
	# take off has to leave nothing behind, or a crate you experimented on stays
	# slippery for ever — and a device that re-rooted while it was fitted has
	# touched more than one body.
	for b in _originals.keys():
		_restore(b as RigidBody3D)
	_originals.clear()


func _restore(b: RigidBody3D) -> void:
	if b == null or not is_instance_valid(b) or not _originals.has(b):
		return
	var was: Dictionary = _originals[b]
	b.gravity_scale = float(was["scale"])
	b.physics_material_override = was["mat"] as PhysicsMaterial
	b.sleeping = false


## Re-derive the body the solver actually simulates for this prop. See the
## header; the same shape `UprightLink._recache()` has.
func _recache() -> void:
	var next := WeldLink.root_of(body_a)
	if next == _root:
		return
	# Hand the OLD root back what it came with before adopting a new one.
	_restore(_root)
	_root = next
	if _root != null and is_instance_valid(_root):
		# ...and record what THIS body looked like, once and only once. See the
		# comment on `_originals`.
		if not _originals.has(_root):
			_originals[_root] = {"scale": _root.gravity_scale,
					"mat": _root.physics_material_override}
		_last_mu = -1.0
		_apply()


# =====================================================================
#  settings
# =====================================================================
func set_gravity(g: float) -> void:
	gravity = clampf(g, G_MIN, G_MAX)
	_apply()


func set_friction(mu: float) -> void:
	friction = clampf(mu, MU_MIN, MU_MAX)
	_last_mu = -1.0
	_apply()


func set_bounce(e: float) -> void:
	bounce = clampf(e, E_MIN, E_MAX)
	_last_mu = -1.0
	_apply()


## Back to the way the prop was made. What RMB does.
func reset() -> void:
	gravity = G_DEFAULT
	friction = MU_DEFAULT
	bounce = base_bounce(body_a)
	_last_mu = -1.0
	_apply()


func is_default() -> bool:
	return is_equal_approx(gravity, G_DEFAULT) \
			and is_equal_approx(friction, MU_DEFAULT) \
			and is_equal_approx(bounce, base_bounce(body_a))


func _apply() -> void:
	if _root == null or not is_instance_valid(_root) or _mat == null:
		return
	_root.gravity_scale = gravity
	# THE WHOLE COMPOSITION, ON ONE LINE. See the header.
	var mu := base_friction(body_a) * Props.friction_scale() * friction
	if not is_equal_approx(mu, _last_mu):
		_mat.friction = mu
		_last_mu = mu
	_mat.bounce = bounce
	_mat.rough = SandboxProp.kind_of(body_a) == "concrete"
	if _root.physics_material_override != _mat:
		_root.physics_material_override = _mat
	# A settled body integrates nothing, so a crate that is asleep would keep
	# its old gravity until something nudged it. (hover_link.gd, same note.)
	_root.sleeping = false


# =====================================================================
#  readouts
# =====================================================================
## The gravity this prop is actually falling under, in m/s^2 — the world's
## current figure times the multiplier. What the hint line prints and what the
## scenario measures a real drop against.
func effective_gravity() -> float:
	return WorldGravity.world_g() * gravity


## The friction the solver is using: the library's number for this material,
## times how wet the world is, times the player's multiplier.
func effective_friction() -> float:
	return base_friction(body_a) * Props.friction_scale() * friction


func effective_bounce() -> float:
	return bounce


func driven_body() -> RigidBody3D:
	return _root


func tag_visible() -> bool:
	return _plate != null and is_instance_valid(_plate) and _plate.visible


func tag_position() -> Vector3:
	if body_a == null or not is_instance_valid(body_a):
		return Vector3.ZERO
	return (body_a as Node3D).global_transform * mount_local


## The three bars' lengths in metres, in order — the readout that proves the tag
## is showing what the device is doing rather than a fixed picture.
func bar_lengths() -> Array:
	var out: Array = []
	for b in _bars:
		if b != null and is_instance_valid(b):
			# The bar runs along its own basis X — `scale` would report the
			# 30 mm thickness, which is the same for all three.
			out.append(b.global_basis.x.length())
	return out


func _physics_process(_delta: float) -> void:
	if body_a == null or not is_instance_valid(body_a):
		break_now()
		return
	if WeldLink.root_of(body_a) != _root:
		_recache()
	# The weather moves `Props.friction_scale()` under us; re-deriving is two
	# multiplications and one comparison, and it is what keeps a prop with a
	# device on it as wet as every prop without one.
	_apply()


# =====================================================================
#  the tag (§2 hard rule 5 and hard rule 6 — see the header)
# =====================================================================
func _build_tag() -> void:
	_plate = _slab("plate", _plate_mat)
	var hues: Array[String] = [HUE_G, HUE_MU, HUE_E]
	for i in 3:
		var m := Props.shared_material("plastic", hues[i])
		_bar_mats.append(m)
		_bars.append(_slab("bar_%d" % i, m))


func _slab(n: String, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	var c := BoxMesh.new()
	# A UNIT box, scaled by the caller — `make_cord()`'s own convention, and the
	# reason `upright_link.gd` spells it out: a mesh that carries its own size
	# and is then scaled comes out at the PRODUCT. The slider's 30 mm rail
	# rendered at 1.8 mm that way.
	c.size = Vector3.ONE
	mi.mesh = c
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON   # hard rule 7
	mi.extra_cull_margin = 2.0
	mi.top_level = true
	add_child(mi)
	return mi


func _process(_d: float) -> void:
	if body_a == null or not is_instance_valid(body_a):
		return
	_redraw()


func _redraw() -> void:
	if _plate == null or not is_instance_valid(_plate):
		return
	var b := body_a as Node3D
	if b == null or not is_instance_valid(b):
		return
	# The tag stands on the face it was fitted to, in the prop's own frame, so
	# it turns with the prop the way a real label would.
	var basis := b.global_basis.orthonormalized()
	var at := b.global_transform * mount_local
	# Which way is "out" from the prop at the mount point: the mount offset
	# itself, snapped to the nearest body axis, so the plate lies ON a face.
	var out := _nearest_axis(mount_local)
	var up := Vector3.UP
	var wo := (basis * out).normalized()
	if absf(wo.dot(up)) > 0.9:
		up = (basis * Vector3.BACK).normalized()
	var side := up.cross(wo).normalized()
	up = wo.cross(side).normalized()

	var face := at + wo * (PLATE_T * 0.5 + 0.004)
	_plate.global_transform = Transform3D(
			Basis(side * PLATE_W, up * PLATE_H, wo * PLATE_T), face)
	_plate.visible = true

	var values := [gravity / G_MAX, friction / MU_MAX, bounce / E_MAX]
	for i in _bars.size():
		var bar := _bars[i]
		if bar == null or not is_instance_valid(bar):
			continue
		var len: float = maxf(BAR_MAX * clampf(float(values[i]), 0.0, 1.0), 0.008)
		var y := (1.0 - float(i)) * BAR_GAP
		# Left-aligned on the plate, so the three bars read as a bar chart and
		# a bar at nothing is visibly at nothing.
		var centre := face + wo * (PLATE_T * 0.5 + BAR_T * 0.5) + up * y \
				+ side * (len * 0.5 - PLATE_W * 0.5 + 0.02)
		bar.global_transform = Transform3D(
				Basis(side * len, up * BAR_T, wo * BAR_T), centre)
		bar.visible = true


## The prop axis the mount point is nearest to — which face the tag lies on.
static func _nearest_axis(v: Vector3) -> Vector3:
	# A click that landed exactly on the prop's own origin has no face to lie
	# on; up is the honest answer and is also where a label would go.
	if v.length_squared() < 1e-8:
		return Vector3.UP
	var a := absf(v.x)
	var b := absf(v.y)
	var c := absf(v.z)
	if a >= b and a >= c:
		return Vector3(1.0 if v.x >= 0.0 else -1.0, 0.0, 0.0)
	if b >= c:
		return Vector3(0.0, 1.0 if v.y >= 0.0 else -1.0, 0.0)
	return Vector3(0.0, 0.0, 1.0 if v.z >= 0.0 else -1.0)
