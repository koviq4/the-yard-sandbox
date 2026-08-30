extends Node3D
class_name ExplosionFx

## WHAT A DETONATION LOOKS LIKE — a fireball, a shock ring, and the smoke it
## leaves behind.
##
## Built out of geometry for the same reasons `tool_zap.gd` gives (a scenario has
## to be able to PROVE it fired, and a node in a known group with a known
## lifetime is something a test can see), and it borrows both of that file's
## materials rather than inventing a third look: the fireball and the ring are
## §3's thruster-flame hexes on the additive tool-fx shader, and the smoke is the
## thruster's alpha-blended grey. An explosion in this game is a thruster's fire
## all at once, which is also what one is.
##
## FOUR THINGS, in the order the eye reads them:
##   1. a FLASH — one camera-facing disc, hot `#ffb84a`, up in two frames and
##      gone in six, which is what makes the event feel instantaneous;
##   2. the FIREBALL — a bigger disc growing to about half the blast radius and
##      cooling to `#f25c3d` as it goes, over a quarter of a second;
##   3. a SHOCK RING lying flat on the ground plane, expanding to the FULL blast
##      radius, which is the only part that tells you HOW BIG the blast was —
##      i.e. which props were in it and which were not. That is hard rule 6
##      applied to a force field: the radius has to be visible or a player can
##      never learn the tool.
##   4. SMOKE, pooled and expanding, for a second and a half afterwards.
##
## Everything is in WORLD space on `top_level` mesh instances, because the thing
## that exploded is gone by frame two and the smoke has to stay where the blast
## was.

const GROUP := "explosion_fx"

const LIFE := 1.9                  ## whole effect, seconds
const FLASH_LIFE := 0.12
const BALL_LIFE := 0.30
const RING_LIFE := 0.42
const SMOKE_LIFE := 1.55
const SMOKE_PUFFS := 22

const HOT := Vector3(1.0, 0.4793, 0.0685)      ## §3 #ffb84a, linear
const COOL := Vector3(0.8880, 0.1071, 0.0466)  ## §3 #f25c3d, linear
const SMOKE_GREY := Color(0.26, 0.26, 0.27)
## Same budget rule as the flame: over glow_hdr_threshold 1.5 on luminance, with
## a starved blue channel so hard rule 4's pure white stays out of reach, and the
## shader's cross_fade keeping the clipped part to a centreline.
const ENERGY := 2.9
const RING_W := 0.32               ## band thickness as a fraction of the radius

static var _fire_mat: Material = preload("res://assets/materials/mat_thruster_flame.tres")
static var _smoke_mat: Material = preload("res://assets/materials/mat_thruster_smoke.tres")

var radius := 5.0
var _t := 0.0
var _fire: MeshInstance3D
var _smoke: MeshInstance3D
var _fire_mesh: ImmediateMesh
var _smoke_mesh: ImmediateMesh
var _puffs: Array[Dictionary] = []


static func blast(host: Node, point: Vector3, r: float) -> ExplosionFx:
	if host == null or not host.is_inside_tree():
		return null
	var fx := ExplosionFx.new()
	fx.radius = maxf(r, 0.5)
	var parent: Node = host.get_tree().current_scene
	if parent == null:
		parent = host.get_tree().root
	parent.add_child(fx)
	fx.global_position = point
	return fx


func _ready() -> void:
	add_to_group(GROUP)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in SMOKE_PUFFS:
		# Fired off in a rough sphere, biased upward: a blast throws its smoke
		# out and then it rises.
		var d := Vector3(rng.randfn(0.0, 1.0), rng.randfn(0.0, 1.0) + 0.9,
				rng.randfn(0.0, 1.0)).normalized()
		_puffs.append({
			"delay": rng.randf_range(0.0, 0.22),
			"v": d * (radius * rng.randf_range(0.35, 1.0)),
			"r": radius * rng.randf_range(0.10, 0.20),
		})
	_fire_mesh = ImmediateMesh.new()
	_fire = _layer(_fire_mesh, _fire_mat)
	_fire.set_instance_shader_parameter("cross_fade", 1.0)
	_smoke_mesh = ImmediateMesh.new()
	_smoke = _layer(_smoke_mesh, _smoke_mat)
	_redraw()


func _layer(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.top_level = true
	mi.extra_cull_margin = 32.0
	add_child(mi)
	mi.global_transform = Transform3D.IDENTITY
	return mi


## How far through its life this blast is, 0..1. A scenario reads it.
func age() -> float:
	return clampf(_t / LIFE, 0.0, 1.0)


func _process(delta: float) -> void:
	_t += delta
	if _t >= LIFE:
		queue_free()
		return
	_redraw()


func _redraw() -> void:
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam != null else global_position + Vector3(0, 0, 20)
	_draw_fire(eye)
	_draw_smoke(eye)


func _draw_fire(eye: Vector3) -> void:
	_fire_mesh.clear_surfaces()
	# RING_LIFE is the longest of the three, so nothing is drawn past it. The
	# guard is here rather than around each piece because surface_begin/end with
	# no vertices in between is an engine error, once per frame.
	if _t >= RING_LIFE:
		return
	_fire_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	if _t < FLASH_LIFE:
		var u := _t / FLASH_LIFE
		_emit_disc(_disc(global_position, eye,
				radius * (0.18 + 0.30 * u), _col(HOT, ENERGY * (1.0 - u))))
	if _t < BALL_LIFE:
		var u := _t / BALL_LIFE
		var fade := (1.0 - u) * (1.0 - u)
		_emit_disc(_disc(global_position + Vector3.UP * (radius * 0.10 * u), eye,
				radius * (0.16 + 0.38 * sqrt(u)),
				_col(HOT.lerp(COOL, u), ENERGY * 0.75 * fade)))
	# THE SHOCK RING, flat, out to the real blast radius - the one part of this
	# effect that carries information rather than drama: it is how a player
	# learns which props were inside the blast and which were not.
	var ru := _t / RING_LIFE
	var rfade := (1.0 - ru) * (1.0 - ru)
	var r := radius * sqrt(ru)
	var w := radius * RING_W * (1.0 - ru * 0.6)
	var col := _col(HOT.lerp(COOL, ru), ENERGY * 0.55 * rfade)
	const SEG := 34
	var lift := Vector3(0.0, 0.03, 0.0)
	for i in SEG:
		var a0 := TAU * float(i) / float(SEG)
		var a1 := TAU * float(i + 1) / float(SEG)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var p00 := global_position + d0 * maxf(r - w, 0.0) + lift
		var p01 := global_position + d0 * (r + w) + lift
		var p11 := global_position + d1 * (r + w) + lift
		var p10 := global_position + d1 * maxf(r - w, 0.0) + lift
		for v in [[p00, 0.0], [p01, 1.0], [p11, 1.0],
				[p00, 0.0], [p11, 1.0], [p10, 0.0]]:
			_fire_mesh.surface_set_color(col)
			_fire_mesh.surface_set_uv(Vector2(v[1], 0.0))
			_fire_mesh.surface_add_vertex(v[0])
	_fire_mesh.surface_end()


func _emit_disc(tris: Array) -> void:
	for tri in tris:
		_fire_mesh.surface_set_color(tri[1])
		_fire_mesh.surface_set_uv(tri[2])
		_fire_mesh.surface_add_vertex(tri[0])


## THE FADE, AND ALSO WHAT DECIDES A FRAME IS WORTH OPENING A SURFACE FOR.
##
## Found by the weapons wave, and it is `thruster_fx.gd`'s bug one file along -
## NOTES.md records that one being fixed the same way. The liveness test below
## used to be "is this puff inside its life", while `soft_puff()` REFUSES
## anything with `col.a <= 0.001`; so on the last frames of a detonation, when
## every remaining puff has faded past that, `surface_begin()` was called,
## nothing was added, and `surface_end()` printed
## "No vertices were added, surface can't be created" into the engine log.
## Every blast in the game did it once. The liveness test is now the SAME
## arithmetic the draw loop uses, which is the only form that cannot drift.
static func _smoke_alpha(t: float) -> float:
	if t <= 0.0 or t >= SMOKE_LIFE:
		return 0.0
	var u := t / SMOKE_LIFE
	# The centre alpha is up from 0.62, because a fan fades to nothing at the
	# rim where the old quad was flat all the way to its corners: the same
	# peak would have made a visibly thinner cloud than the one this file's
	# numbers were chosen for.
	return minf(u * 6.0, 1.0) * (1.0 - u) * 0.80


func _draw_smoke(eye: Vector3) -> void:
	_smoke_mesh.clear_surfaces()
	var any := false
	for p in _puffs:
		if _smoke_alpha(_t - float(p["delay"])) > 0.001:
			any = true
			break
	if not any:
		return
	_smoke_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in _puffs:
		var t := _t - float(p["delay"])
		if t <= 0.0 or t >= SMOKE_LIFE:
			continue
		var alpha := _smoke_alpha(t)
		if alpha <= 0.001:
			continue
		var u := t / SMOKE_LIFE
		# Thrown out fast and dragged to a stop, then drifting up.
		var travel := (1.0 - exp(-3.0 * t)) / 3.0
		var pos: Vector3 = global_position + (p["v"] as Vector3) * travel \
				+ Vector3.UP * (0.7 * t * t)
		var r: float = float(p["r"]) * (1.0 + 1.6 * u)
		soft_puff(_smoke_mesh, pos, eye, r,
				Color(SMOKE_GREY.r, SMOKE_GREY.g, SMOKE_GREY.b, alpha))
	_smoke_mesh.surface_end()


## A camera-facing disc, as six-vertex triangle pairs of [pos, colour, uv].
## A SOFT ROUND PUFF OF SMOKE, emitted straight into `mesh`.
##
## Public and static because `thruster_fx.gd` draws the same thing out of the
## same material and there must not be two answers to "what does a puff look
## like".
##
## IT IS A FAN AND NOT A QUAD, and that is the second half of the smoke fix.
## `mat_thruster_smoke.tres` has no texture (hard rule 1: every texture in this
## project comes out of a Blender script) and is a StandardMaterial3D, so the
## only place a soft edge can come from is the geometry. A billboard QUAD with
## one flat vertex colour is a visible grey RECTANGLE — which is exactly what a
## detonation looked like the moment the culling was fixed and the puffs started
## drawing at all. A fan with the centre at full alpha and the rim at zero is a
## linear radial falloff, i.e. a round puff with no edge, out of nothing but
## vertex colour.
const PUFF_SEGMENTS := 10


static func soft_puff(mesh: ImmediateMesh, centre: Vector3, eye: Vector3,
		r: float, col: Color) -> void:
	if r <= 0.0 or col.a <= 0.001:
		return
	var to_eye := (eye - centre).normalized()
	var a := to_eye.cross(Vector3.UP)
	if a.length_squared() < 1e-8:
		a = to_eye.cross(Vector3.RIGHT)
	a = a.normalized() * r
	var b := to_eye.cross(a).normalized() * r
	var rim := Color(col.r, col.g, col.b, 0.0)
	for i in PUFF_SEGMENTS:
		var t0 := TAU * float(i) / float(PUFF_SEGMENTS)
		var t1 := TAU * float(i + 1) / float(PUFF_SEGMENTS)
		var p0 := centre + a * cos(t0) + b * sin(t0)
		var p1 := centre + a * cos(t1) + b * sin(t1)
		for v in [[centre, col], [p0, rim], [p1, rim]]:
			mesh.surface_set_color(v[1])
			mesh.surface_set_uv(Vector2.ZERO)
			mesh.surface_add_vertex(v[0])


static func _disc(centre: Vector3, eye: Vector3, r: float, col: Color) -> Array:
	var to_eye := (eye - centre).normalized()
	var a := to_eye.cross(Vector3.UP)
	if a.length_squared() < 1e-8:
		a = to_eye.cross(Vector3.RIGHT)
	a = a.normalized() * r
	var b := to_eye.cross(a).normalized() * r
	var p0 := centre - a - b
	var p1 := centre + a - b
	var p2 := centre + a + b
	var p3 := centre - a + b
	return [[p0, col, Vector2(0, 0)], [p1, col, Vector2(1, 0)], [p2, col, Vector2(1, 0)],
			[p0, col, Vector2(0, 0)], [p2, col, Vector2(1, 0)], [p3, col, Vector2(0, 0)]]


static func _col(c: Vector3, energy: float) -> Color:
	var e := maxf(energy, 0.0)
	return Color(c.x * e, c.y * e, c.z * e, 1.0)
