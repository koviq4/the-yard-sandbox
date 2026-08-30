extends Node3D
class_name FireFx

## A PROP ON FIRE — §3's flame pair `#ffb84a -> #f25c3d` with grey smoke over it,
## pooled the way every other effect in this belt is pooled.
##
## The pools are allocated once and never grow (`thruster_fx.gd`'s argument, and
## `emitter_fx.gd`'s), and the whole node is a CHILD OF THE LINK, so a fire that
## is put out, undone, cleaned up or loaded over takes its particles with it.
##
## ---------------------------------------------------------------------------
## THE FLAMES COME OFF THE PROP'S OWN SURFACE, NOT OUT OF A POINT
## ---------------------------------------------------------------------------
## A fire drawn from one origin is a candle, however many particles it has. This
## one seeds each flame at a random point on the prop's own bounding box — the
## sidecar's `size`, the same envelope `ToolScenario.extent_along()` reads — so a
## burning plank is a line of fire and a burning road slab is a sheet of it, with
## no per-prop tuning anywhere. The particles then live in WORLD space, so a
## burning crate that is thrown leaves its flames trailing behind it.
##
## ---------------------------------------------------------------------------
## §2 HARD RULE 4, WHICH FIVE WAVES HAVE NOW BROKEN WITH A NEW BRIGHT SOURCE
## ---------------------------------------------------------------------------
## A fire is an additive effect and therefore a candidate for the sixth. Three
## things keep it inside §2.4, and `tests/scenarios/tool_ignite.gd` measures all
## three on a real frame from two metres:
##
##   * `FLAME_ENERGY` is 1.30, under §4's `glow_hdr_threshold` of 1.5, so a fire
##     does not bloom. §4 hands the glow to "the Grip Beam, tool zaps and
##     thruster flames" and a burning crate is not on that list;
##   * both flame hexes are BLUE-STARVED (linear b = 0.069 and 0.047), which is
##     the same trick the beam, the zap and the thruster flame all play: the
##     effect can be bright on luminance while its blue channel stays far from
##     255, so what clips first is never white;
##   * the flames are drawn as soft-edged fans (`ExplosionFx.soft_puff`), whose
##     centre is the only part at full brightness — a flat quad at one value
##     writes the same number to every one of its pixels, which is exactly how
##     the zap became white before `cross_fade` existed.

const FLAMES := 44
const SMOKES := 20

## §3's flame pair as LINEAR triples (vertex COLOR is not converted by Godot).
const HOT := Vector3(1.0, 0.4793, 0.0685)      ## #ffb84a
const COOL := Vector3(0.8880, 0.1071, 0.0466)  ## #f25c3d
const SMOKE_GREY := Color(0.26, 0.25, 0.25)

const FLAME_ENERGY := 1.30                     ## see the header
const FLAME_LIFE := 0.62
const FLAME_RISE := 1.9                        ## m/s up out of the surface
const FLAME_SIZE := 0.135
const FLAME_RATE := 34.0                       ## particles/second at full size
const SMOKE_LIFE := 1.90
const SMOKE_RISE := 1.35
const SMOKE_SIZE := 0.150
const SMOKE_GROW := 0.55
const SMOKE_RATE := 7.0

static var _flame_mat: Material = preload("res://assets/materials/mat_thruster_flame.tres")
static var _smoke_mat: Material = preload("res://assets/materials/mat_thruster_smoke.tres")

var _flames: Array[Dictionary] = []
var _smoke: Array[Dictionary] = []
var _flame_mesh: ImmediateMesh
var _smoke_mesh: ImmediateMesh
var _flame_mi: MeshInstance3D
var _smoke_mi: MeshInstance3D
var _rng := RandomNumberGenerator.new()
var _fb := 0.0
var _sb := 0.0
var _burning := false
var _intensity := 1.0                          ## 0..1, dies away as it burns out
var _xform := Transform3D.IDENTITY              ## the prop's pose, this frame
var _half := Vector3(0.5, 0.5, 0.5)             ## its half-extents, its own frame


func _ready() -> void:
	_rng.randomize()
	for i in FLAMES:
		_flames.append({"t": 1e9, "p": Vector3.ZERO, "v": Vector3.ZERO, "s": 0.0})
	for i in SMOKES:
		_smoke.append({"t": 1e9, "p": Vector3.ZERO, "v": Vector3.ZERO, "s": 0.0})
	_flame_mesh = ImmediateMesh.new()
	_flame_mi = _layer(_flame_mesh, _flame_mat)
	_smoke_mesh = ImmediateMesh.new()
	_smoke_mi = _layer(_smoke_mesh, _smoke_mat)


func _layer(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.top_level = true
	mi.extra_cull_margin = 24.0
	add_child(mi)
	mi.global_transform = Transform3D.IDENTITY
	return mi


## Driven by `FireLink` every frame: where the burning prop is, how big it is,
## whether it is still alight and how hard.
func set_fire(xform: Transform3D, half: Vector3, burning: bool,
		intensity: float) -> void:
	_xform = xform
	_half = half
	_burning = burning
	_intensity = clampf(intensity, 0.0, 1.0)


func live_particles() -> int:
	var n := 0
	for p in _flames:
		if float(p["t"]) < FLAME_LIFE:
			n += 1
	for p in _smoke:
		if float(p["t"]) < SMOKE_LIFE:
			n += 1
	return n


func burning() -> bool:
	return _burning


## The world AABB the live flames and smoke occupy — where a camera has to look
## to see the fire.
func fire_aabb() -> AABB:
	var box := AABB()
	var first := true
	for pool in [_flames, _smoke]:
		for p in pool:
			if float(p["t"]) > 1e8:
				continue
			if first:
				box = AABB(p["p"] as Vector3, Vector3.ZERO)
				first = false
			else:
				box = box.expand(p["p"] as Vector3)
	return box


func _process(delta: float) -> void:
	_emit(delta)
	_age(delta)
	_redraw()


# =====================================================================
#  the pools
# =====================================================================
## The area of the prop scales the rate: a burning road slab makes more fire
## than a burning stool, which is what a player expects and what stops one
## constant looking wrong on half the library.
func _area_gain() -> float:
	var a := 4.0 * (_half.x * _half.z + _half.x * _half.y + _half.y * _half.z)
	return clampf(sqrt(maxf(a, 0.05)) / 1.2, 0.45, 2.6)


func _emit(delta: float) -> void:
	if not _burning or _intensity <= 0.01:
		return
	var gain := _area_gain() * _intensity
	_fb += FLAME_RATE * gain * delta
	while _fb >= 1.0:
		_fb -= 1.0
		_spawn(_flames, FLAME_LIFE, _surface_point(),
				Vector3.UP * (FLAME_RISE * _rng.randf_range(0.6, 1.35))
						+ _scatter(0.55),
				FLAME_SIZE * _area_gain() * _rng.randf_range(0.7, 1.3))
	_sb += SMOKE_RATE * gain * delta
	while _sb >= 1.0:
		_sb -= 1.0
		_spawn(_smoke, SMOKE_LIFE,
				_surface_point() + Vector3.UP * (_half.y * 0.8 + 0.25),
				Vector3.UP * (SMOKE_RISE * _rng.randf_range(0.7, 1.2))
						+ _scatter(0.35),
				SMOKE_SIZE * _area_gain() * _rng.randf_range(0.8, 1.35))


## A random point on the prop's own bounding box, in world space. See the header
## for why a fire is seeded over a surface rather than out of a point.
func _surface_point() -> Vector3:
	var l := Vector3(
			_rng.randf_range(-_half.x, _half.x),
			_rng.randf_range(-_half.y * 0.4, _half.y),
			_rng.randf_range(-_half.z, _half.z))
	return _xform * l


func _scatter(a: float) -> Vector3:
	return Vector3(_rng.randfn(0.0, a), _rng.randfn(0.0, a * 0.4),
			_rng.randfn(0.0, a))


func _spawn(pool: Array[Dictionary], life: float, at: Vector3, v: Vector3,
		size: float) -> void:
	var pick := -1
	var oldest := -1.0
	for i in pool.size():
		var t := float(pool[i]["t"])
		if t >= life:
			pick = i
			break
		if t > oldest:
			oldest = t
			pick = i
	var p: Dictionary = pool[pick]
	p["t"] = 0.0
	p["p"] = at
	p["v"] = v
	p["s"] = size


func _age(delta: float) -> void:
	for p in _flames:
		if float(p["t"]) >= FLAME_LIFE:
			continue
		p["t"] = float(p["t"]) + delta
		p["p"] = (p["p"] as Vector3) + (p["v"] as Vector3) * delta
		p["v"] = (p["v"] as Vector3) * (1.0 - 2.2 * delta) \
				+ Vector3.UP * (2.4 * delta)
	for p in _smoke:
		if float(p["t"]) >= SMOKE_LIFE:
			continue
		p["t"] = float(p["t"]) + delta
		p["p"] = (p["p"] as Vector3) + (p["v"] as Vector3) * delta
		p["v"] = (p["v"] as Vector3) * (1.0 - 1.1 * delta) \
				+ Vector3.UP * (0.5 * delta)


# =====================================================================
#  drawing
# =====================================================================
func _redraw() -> void:
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam != null else _xform.origin + Vector3(0, 3, 6)
	_draw_pool(_flame_mesh, _flames, FLAME_LIFE, eye, true)
	_draw_pool(_smoke_mesh, _smoke, SMOKE_LIFE, eye, false)


func _draw_pool(mesh: ImmediateMesh, pool: Array[Dictionary], life: float,
		eye: Vector3, hot: bool) -> void:
	mesh.clear_surfaces()
	# "Is there a puff the drawer will add a vertex for", not "is there a live
	# puff" — an empty surface logs an engine ERROR line. thruster_fx.gd paid
	# for this one.
	var any := false
	for p in pool:
		if _alpha(float(p["t"]), life) > 0.0:
			any = true
			break
	if not any:
		return
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in pool:
		var t := float(p["t"])
		if t >= life:
			continue
		var a := _alpha(t, life)
		if a <= 0.0:
			continue
		var u := t / life
		var pos: Vector3 = p["p"]
		if hot:
			# Flames SHRINK as they rise and cool; smoke grows.
			var r: float = float(p["s"]) * (1.0 - u * 0.55)
			var c := HOT.lerp(COOL, clampf(u * 1.4, 0.0, 1.0)) * (FLAME_ENERGY * a)
			ExplosionFx.soft_puff(mesh, pos, eye, r, Color(c.x, c.y, c.z, 1.0))
		else:
			var r2: float = float(p["s"]) + SMOKE_GROW * t
			ExplosionFx.soft_puff(mesh, pos, eye, r2,
					Color(SMOKE_GREY.r, SMOKE_GREY.g, SMOKE_GREY.b, a * 0.8))
	mesh.surface_end()


static func _alpha(t: float, life: float) -> float:
	if t >= life or life <= 0.0:
		return 0.0
	var u := t / life
	var a := minf(u * 6.0, 1.0) * (1.0 - u * u) * 0.95
	return a if a > 0.001 else 0.0
