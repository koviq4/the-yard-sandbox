extends Node3D
class_name ThrusterFx

## THE FLAME AND THE SMOKE — §3's "Thruster flame `#ffb84a` → `#f25c3d`, with
## grey smoke puffs", and §9's "particles are pooled and die with the thruster".
##
## POOLED, LITERALLY. Both arrays are allocated once in `_ready()` and never
## grow: a particle that dies is a slot that gets reused, and when every slot is
## busy the OLDEST is recycled rather than a new one being made. So a thruster
## held down for ten minutes allocates exactly `FLAME + SMOKE` dictionaries in
## total, and a spinner with six thrusters on it has a bounded, knowable cost.
## And because this node is a CHILD OF THE THRUSTER BODY, the pool dies with the
## thruster - there is no global particle manager to leak into and nothing to
## unregister.
##
## WHY GEOMETRY AND NOT GPUParticles3D. The same argument tool_zap.gd makes, plus
## one more: this effect has to be aimed along an arbitrary world axis that
## changes every frame as the contraption it is bolted to spins, and a
## ParticleProcessMaterial's direction is a resource property, so aiming it means
## a material per thruster. Here it is a vector.
##
## THE PARTICLES LIVE IN WORLD SPACE even though the node hangs off the thruster,
## which is the difference between exhaust and a party streamer. A puff that was
## emitted a third of a second ago belongs where the nozzle WAS, so on a spinner
## the smoke lays down a visible spiral and the flame trails behind the nozzle.
## Both mesh instances are therefore `top_level` with an identity transform and
## world-space vertices, the same way rope_link.gd draws its catenary.
##
## THREE LAYERS, because one alone does not read as a jet:
##   1. a CONE at the throat, redrawn every frame, whose length tracks the power
##      setting - this is the part that says "this is on";
##   2. FLAME particles streaming out of it, hot at the throat and cooling to
##      `#f25c3d`, which is what gives the jet its flicker;
##   3. SMOKE puffs, slower, expanding, drifting, and alpha-blended rather than
##      additive (see mat_thruster_smoke.tres).
##
## BRIGHTNESS. §4 gives the flame the range above `glow_hdr_threshold` 1.5 and
## hard rule 4 forbids a pure white pixel. `CORE_ENERGY` crosses the threshold on
## luminance while the blue channel — starved to 0.069 linear by §3's own hex —
## stays around 115/255, and the shader's `cross_fade` confines the clipped part
## to a thin centreline. tests/scenarios/tool_thruster.gd counts #ffffff pixels
## in a real firing frame; it must stay at 0.

const FLAME := 40                  ## pool size, flame particles
const SMOKE := 20                  ## pool size, smoke puffs

## §3's two flame hexes as LINEAR triples — the shader's `tint` is white and the
## colour arrives in vertex COLOR, which Godot does not convert. See NOTES.md on
## the project's two colour-space conventions.
const HOT := Vector3(1.0, 0.4793, 0.0685)      ## #ffb84a
const COOL := Vector3(0.8880, 0.1071, 0.0466)  ## #f25c3d
const SMOKE_GREY := Color(0.30, 0.30, 0.31)

const CORE_ENERGY := 2.6           ## see BRIGHTNESS above
const FLAME_ENERGY := 1.9
const CORE_LEN := 0.55             ## metres of cone at full power, at
                                   ## ThrusterLink.FX_REFERENCE_N (NOT at the
                                   ## default; see that constant)
const CORE_R := 0.070              ## a little wider than the 50 mm bore, so
                                   ## the flame reads as leaving the nozzle
                                   ## rather than as a wire coming out of it
const FLAME_LIFE := 0.16
const FLAME_SPEED := 7.5           ## m/s out of the throat
const FLAME_SIZE := 0.075
const SMOKE_LIFE := 1.15
const SMOKE_SPEED := 2.2
const SMOKE_SIZE := 0.130
const SMOKE_GROW := 0.62           ## metres of radius gained per second
const SMOKE_RISE := 0.55           ## m/s of buoyant drift
const FLAME_RATE := 120.0          ## particles per second at full power
const SMOKE_RATE := 24.0

static var _flame_mat: Material = preload("res://assets/materials/mat_thruster_flame.tres")
static var _smoke_mat: Material = preload("res://assets/materials/mat_thruster_smoke.tres")

var _power := 0.0                  ## 0..1, how hard the jet is running
var _flame: Array[Dictionary] = []
var _smoke: Array[Dictionary] = []
var _flame_mi: MeshInstance3D
var _smoke_mi: MeshInstance3D
var _flame_mesh: ImmediateMesh
var _smoke_mesh: ImmediateMesh
var _rng := RandomNumberGenerator.new()
var _flame_budget := 0.0
var _smoke_budget := 0.0
var _nozzle := Vector3.ZERO        ## world position of the throat, this frame
var _dir := Vector3.RIGHT          ## world exhaust direction, this frame
## THE FLAME GROWS WITH THE POWER SETTING, which is hard rule 6 applied to a
## number in a menu: a 2,000 N jet and a 200 N jet that draw the same candle are
## a setting the player cannot see. Scaled as the square root, because thrust
## goes as the exhaust area and the flame is read as a length.
var _size := 1.0


func _ready() -> void:
	_rng.randomize()
	for i in FLAME:
		_flame.append({"t": 1e9, "p": Vector3.ZERO, "v": Vector3.ZERO, "s": 0.0})
	for i in SMOKE:
		_smoke.append({"t": 1e9, "p": Vector3.ZERO, "v": Vector3.ZERO, "s": 0.0})
	_flame_mesh = ImmediateMesh.new()
	_flame_mi = _layer(_flame_mesh, _flame_mat)
	_flame_mi.set_instance_shader_parameter("cross_fade", 1.0)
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


## Driven by ThrusterLink every frame: where the throat is, which way the
## exhaust goes, and how hard (0..1).
func set_jet(nozzle: Vector3, dir: Vector3, power: float,
		size: float = 1.0) -> void:
	_nozzle = nozzle
	_dir = dir.normalized() if dir.length_squared() > 1e-6 else Vector3.RIGHT
	_power = clampf(power, 0.0, 1.0)
	_size = clampf(size, 0.45, 2.4)


## Is anything being drawn right now? A scenario reads this rather than trusting
## that the code which sets it ran.
func live_particles() -> int:
	var n := 0
	for p in _flame:
		if float(p["t"]) < FLAME_LIFE:
			n += 1
	for p in _smoke:
		if float(p["t"]) < SMOKE_LIFE:
			n += 1
	return n


func firing() -> bool:
	return _power > 0.01


func _process(delta: float) -> void:
	_emit(delta)
	_age(delta)
	_redraw()


# =====================================================================
#  the pool
# =====================================================================
func _emit(delta: float) -> void:
	if _power <= 0.01:
		return
	_flame_budget += FLAME_RATE * _power * delta
	while _flame_budget >= 1.0:
		_flame_budget -= 1.0
		_spawn(_flame, FLAME_LIFE,
				_dir * (FLAME_SPEED * _size * _rng.randf_range(0.65, 1.15) * _power)
						+ _scatter(0.9 * _size),
				FLAME_SIZE * _size * _rng.randf_range(0.7, 1.25))
	_smoke_budget += SMOKE_RATE * _power * delta
	while _smoke_budget >= 1.0:
		_smoke_budget -= 1.0
		_spawn(_smoke, SMOKE_LIFE,
				_dir * (SMOKE_SPEED * _size * _rng.randf_range(0.6, 1.1) * _power)
						+ _scatter(0.55 * _size),
				SMOKE_SIZE * _size * _rng.randf_range(0.8, 1.3))


func _scatter(amount: float) -> Vector3:
	return Vector3(_rng.randfn(0.0, amount), _rng.randfn(0.0, amount),
			_rng.randfn(0.0, amount))


## Take the first dead slot; if every slot is busy, recycle the OLDEST. Never
## grows the array — that is what makes this a pool rather than a list.
func _spawn(pool: Array[Dictionary], life: float, v: Vector3, size: float) -> void:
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
	# Started a little way down the throat so the particles emerge from inside
	# the cone rather than popping into existence in front of it.
	p["p"] = _nozzle + _dir * (CORE_R * 0.4)
	p["v"] = v
	p["s"] = size


func _age(delta: float) -> void:
	for p in _flame:
		if float(p["t"]) >= FLAME_LIFE:
			continue
		p["t"] = float(p["t"]) + delta
		p["p"] = (p["p"] as Vector3) + (p["v"] as Vector3) * delta
		p["v"] = (p["v"] as Vector3) * (1.0 - 6.0 * delta)     # drag
	for p in _smoke:
		if float(p["t"]) >= SMOKE_LIFE:
			continue
		p["t"] = float(p["t"]) + delta
		p["p"] = (p["p"] as Vector3) + (p["v"] as Vector3) * delta
		p["v"] = (p["v"] as Vector3) * (1.0 - 1.9 * delta) \
				+ Vector3.UP * (SMOKE_RISE * delta)


# =====================================================================
#  drawing
# =====================================================================
func _redraw() -> void:
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam != null else _nozzle + Vector3(0, 0, 6)
	_draw_flame(eye)
	_draw_smoke(eye)


func _draw_flame(eye: Vector3) -> void:
	_flame_mesh.clear_surfaces()
	var quads: Array = []
	# 1. the core cone, redrawn every frame while the jet is on.
	if _power > 0.01:
		var tip := _nozzle + _dir * (CORE_LEN * _size * (0.45 + 0.55 * _power))
		var side := _dir.cross(eye - _nozzle)
		if side.length_squared() > 1e-8:
			side = side.normalized() * (CORE_R * _size * (0.6 + 0.4 * _power))
			var e := CORE_ENERGY * _power
			quads.append([_nozzle + side, _nozzle - side, tip, tip,
					_lin(HOT, e), _lin(COOL, e * 0.85)])
	# 2. the particles.
	for p in _flame:
		var t := float(p["t"])
		if t >= FLAME_LIFE:
			continue
		var u := t / FLAME_LIFE
		var pos: Vector3 = p["p"]
		var r: float = float(p["s"]) * (1.0 - u * 0.7)
		var to_eye := (eye - pos).normalized()
		var a := to_eye.cross(_dir)
		if a.length_squared() < 1e-8:
			a = to_eye.cross(Vector3.UP)
		a = a.normalized() * r
		var b := to_eye.cross(a).normalized() * r
		var col := _lin(HOT.lerp(COOL, u), FLAME_ENERGY * (1.0 - u) * (1.0 - u))
		quads.append([pos - a - b, pos + a - b, pos + a + b, pos - a + b, col, col])
	if quads.is_empty():
		return
	_flame_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for q in quads:
		_quad(_flame_mesh, q[0], q[1], q[2], q[3], q[4], q[5])
	_flame_mesh.surface_end()


func _draw_smoke(eye: Vector3) -> void:
	_smoke_mesh.clear_surfaces()
	# NOT "is there a live puff" but "is there a puff `soft_puff` will actually
	# DRAW". It refuses anything under `col.a <= 0.001` (explosion_fx.gd), so a
	# frame in which every remaining puff has faded to nothing opened a surface,
	# added no vertices, and `surface_end()` logged
	# `No vertices were added, surface can't be created` — an ERROR line in the
	# engine log on any run with a jet that has stopped firing. The test is the
	# same arithmetic the loop below uses, so the two cannot disagree.
	var any := false
	for p in _smoke:
		if _puff_alpha(float(p["t"])) > 0.0:
			any = true
			break
	if not any:
		return
	_smoke_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in _smoke:
		var t := float(p["t"])
		if t >= SMOKE_LIFE:
			continue
		var pos: Vector3 = p["p"]
		var r: float = float(p["s"]) + SMOKE_GROW * t
		# The fade is `_puff_alpha()`, which is also what decided this frame was
		# worth opening a surface for.
		#
		# A FAN, NOT A QUAD: `mat_thruster_smoke.tres` carries the whole argument
		# in its header. Short version - the material has no texture, so a flat
		# billboard quad is a visible grey rectangle, and the only place a soft
		# edge can come from is the geometry. `ExplosionFx.soft_puff()` is the one
		# answer to "what does a puff look like" for both drawers.
		var alpha := _puff_alpha(t)
		if alpha <= 0.0:
			continue
		ExplosionFx.soft_puff(_smoke_mesh, pos, eye, r,
				Color(SMOKE_GREY.r, SMOKE_GREY.g, SMOKE_GREY.b, alpha))
	_smoke_mesh.surface_end()


## What `_draw_smoke` will pass as `col.a` for a puff `t` seconds old, or 0.0 if
## `ExplosionFx.soft_puff` would refuse it. Fades IN over the first fifth of its
## life so a puff does not appear at full opacity in mid-air, then out.
static func _puff_alpha(t: float) -> float:
	if t >= SMOKE_LIFE:
		return 0.0
	var u := t / SMOKE_LIFE
	var a := minf(u * 5.0, 1.0) * (1.0 - u) * 0.95
	return a if a > 0.001 else 0.0


## Two triangles with a colour at each end and the cross-section UV the shader's
## `cross_fade` reads (0 and 1 at the edges, so the clipped core is a thin line).
static func _quad(m: ImmediateMesh, p0: Vector3, p1: Vector3, p2: Vector3,
		p3: Vector3, c0: Color, c1: Color) -> void:
	var pts := [p0, p1, p2, p0, p2, p3]
	var cols := [c0, c0, c1, c0, c1, c1]
	var uvs := [0.0, 1.0, 1.0, 0.0, 1.0, 0.0]
	for i in 6:
		m.surface_set_color(cols[i])
		m.surface_set_uv(Vector2(uvs[i], 0.0))
		m.surface_add_vertex(pts[i])


static func _lin(c: Vector3, energy: float) -> Color:
	return Color(c.x * energy, c.y * energy, c.z * energy, 1.0)
