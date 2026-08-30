extends Node3D
class_name ToolZap

## THE SATISFYING ZAP — ART_DIRECTION.md §3, "Multi-Tool zap #f2d43d: spark
## burst + afterglow ring", and §4, which reserves everything above
## glow_hdr_threshold 1.5 for "the Grip Beam, tool zaps and thruster flames".
## Every tool fires exactly this; nothing else in scripts/tools/ draws an effect.
##
##     ToolZap.burst(some_node_in_the_tree, world_point, surface_normal)
##
## It parents itself into the scene, plays for LIFE seconds and frees itself.
##
## WHY IT IS BUILT FROM GEOMETRY AND NOT A PARTICLE SYSTEM. Two reasons, both
## practical. (1) A GPUParticles3D needs a ParticleProcessMaterial resource per
## variation and cannot be aimed at an arbitrary surface normal without one; this
## is fourteen sparks and one ring, which is 30 triangles rebuilt per frame in
## GDScript and costs nothing. (2) A scenario has to be able to PROVE the zap
## fired, and a node in a known group with a known lifetime is something a test
## can see; a particle burst is not.
##
## BRIGHTNESS. NOTES.md is emphatic that the environment tops out at 1.28 linear
## and that only tools may cross 1.5. The sparks and the ring are additive and
## unshaded at an energy that crosses the glow threshold on LUMINANCE, in a
## yellow whose blue channel is starved (#f2d43d linear b = 0.055) — the same
## trick the beam plays in the opposite direction — so the zap blooms without
## putting a pixel at the pure #ffffff hard rule 4 forbids.

const GROUP := "tool_zap"

const LIFE := 0.42                 ## seconds, whole effect
const SPARKS := 16
const SPARK_SPEED := 3.4           ## m/s at t=0, eased down
const SPARK_LEN := 0.17            ## metres of streak at full speed
const SPARK_W := 0.027             ## half-width of a spark quad, metres
const RING_R0 := 0.10              ## ring radius at t=0
const RING_R1 := 0.62              ## ...and at the end of its life
const RING_LIFE := 0.34
const RING_W := 0.055              ## ring band thickness, metres
## Peak brightness on the CENTRELINE of a spark or a ring band; the shader fades
## it out across the width (see `cross_fade` in tool_fx.gdshader). Luminance at
## this energy is 2.8 * 0.663 = 1.86, over glow_hdr_threshold 1.5, so the core
## line blooms - while the body of the effect stays on §3's `#f2d43d` and the
## blue channel never leaves the low 80s, so hard rule 4's pure white is out of
## reach. tests/scenarios/tool_framework.gd counts #ffffff pixels in a real zap
## frame; it must stay at 0.
const ENERGY := 2.8

static var _mat: ShaderMaterial = preload("res://assets/materials/mat_tool_zap.tres")

var _t := 0.0
var _scale := 1.0
var _normal := Vector3.UP
var _dirs: Array[Vector3] = []
var _speeds: Array[float] = []
var _sparks: MeshInstance3D
var _ring: MeshInstance3D
var _spark_mesh: ImmediateMesh
var _ring_mesh: ImmediateMesh


## Fire a zap at a world point. `host` is any node in the running tree; the zap
## parents itself to that node's scene root so it is not dragged around by a
## moving prop.
static func burst(host: Node, point: Vector3, normal: Vector3 = Vector3.UP,
		scale: float = 1.0) -> ToolZap:
	if host == null or not host.is_inside_tree():
		return null
	var z := ToolZap.new()
	z._scale = maxf(scale, 0.05)
	z._normal = normal.normalized() if normal.length() > 0.01 else Vector3.UP
	var parent: Node = host.get_tree().current_scene
	if parent == null:
		parent = host.get_tree().root
	parent.add_child(z)
	z.global_position = point
	return z


func _ready() -> void:
	add_to_group(GROUP)
	# A tangent frame on the surface we hit, so the ring lies ON the surface
	# rather than intersecting it, and the sparks fan away from it.
	var up := _normal
	var tangent := up.cross(Vector3.UP)
	if tangent.length_squared() < 1e-5:
		tangent = up.cross(Vector3.RIGHT)
	tangent = tangent.normalized()
	var bitan := up.cross(tangent).normalized()

	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in SPARKS:
		var a := TAU * (float(i) + rng.randf() * 0.7) / float(SPARKS)
		# Biased into the hemisphere the surface faces: a spark that goes into
		# the crate it just welded is a spark you never see.
		var lift := rng.randf_range(0.15, 1.0)
		var d := (tangent * cos(a) + bitan * sin(a)) * (1.0 - lift * 0.55) + up * lift
		_dirs.append(d.normalized())
		_speeds.append(SPARK_SPEED * rng.randf_range(0.55, 1.0))

	_spark_mesh = ImmediateMesh.new()
	_sparks = _fx_node(_spark_mesh)
	_ring_mesh = ImmediateMesh.new()
	_ring = _fx_node(_ring_mesh)
	# Both carry a meaningful cross-section UV; the shader fades across it.
	_sparks.set_instance_shader_parameter("cross_fade", 1.0)
	_ring.set_instance_shader_parameter("cross_fade", 1.0)
	# LOCAL transform, and NOT top_level. The first version set the ring's
	# global_transform and THEN turned top_level on, which makes Godot reinterpret
	# the node's LOCAL transform as its global one - so every afterglow ring in
	# the game was drawn at the world origin and no player ever saw one. (The
	# sparks were fine: they are built in the parent's local space.) This zap node
	# already sits at the zap point with an identity basis, so all the ring needs
	# is its own tangent frame in local space.
	_ring.transform = Transform3D(Basis(tangent, up, bitan), Vector3.ZERO)
	_redraw(0.0)


func _fx_node(mesh: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.extra_cull_margin = 2.0
	add_child(mi)
	return mi


func _process(delta: float) -> void:
	_t += delta
	if _t >= LIFE:
		queue_free()
		return
	_redraw(_t)


## How far through its life this zap is, 0..1. A scenario reads it.
func age() -> float:
	return clampf(_t / LIFE, 0.0, 1.0)


func _redraw(t: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam != null else global_position + Vector3(0, 0, 5)
	_draw_sparks(t, eye)
	_draw_ring(t)


## Camera-facing quads, built in GDScript against the live camera. A streak is
## the segment the spark covered over the last frame, widened toward the eye —
## which is what a spark actually looks like and what a billboarded point does
## not.
func _draw_sparks(t: float, eye: Vector3) -> void:
	_spark_mesh.clear_surfaces()
	var u := clampf(t / LIFE, 0.0, 1.0)
	if u >= 1.0:
		return
	var fade := (1.0 - u) * (1.0 - u)
	# Collected first, THEN opened: at t = 0 every spark has zero length, and
	# surface_begin/surface_end with no vertices in between is an engine error
	# ("No vertices were added, surface can't be created") once per zap.
	var tris: Array[Vector3] = []
	var uvs: Array[float] = []
	for i in _dirs.size():
		# Ballistic-ish: fast out, dragged down. Position is the integral of a
		# speed that decays, so the streaks bunch up as they die.
		var travel: float = _speeds[i] * _scale * (1.0 - exp(-4.5 * t)) / 4.5
		var head: Vector3 = _dirs[i] * travel + Vector3.DOWN * (1.6 * t * t)
		var back: Vector3 = _dirs[i] * maxf(travel - SPARK_LEN * _scale * fade, 0.0) \
				+ Vector3.DOWN * (1.6 * t * t)
		var world_head := global_position + head
		var axis := head - back
		if axis.length() < 1e-5:
			continue
		var to_eye := (eye - world_head).normalized()
		var side := axis.normalized().cross(to_eye)
		if side.length() < 1e-5:
			continue
		side = side.normalized() * SPARK_W * _scale * fade
		var a := back + side
		var b := back - side
		var c := head - side * 0.25
		var d := head + side * 0.25
		# UV.x is the cross-section: 0 and 1 at the edges, the shader's fade
		# peaks halfway between. UV.y is unused.
		for pair in [[a, 0.0], [b, 1.0], [c, 1.0], [a, 0.0], [c, 1.0], [d, 0.0]]:
			tris.append(pair[0])
			uvs.append(pair[1])
	if tris.is_empty():
		return
	_spark_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_spark_mesh.surface_set_color(Color(ENERGY * fade, ENERGY * fade, ENERGY * fade, 1.0))
	for i in tris.size():
		_spark_mesh.surface_set_uv(Vector2(uvs[i], 0.0))
		_spark_mesh.surface_add_vertex(tris[i])
	_spark_mesh.surface_end()


## The afterglow ring: a flat annulus on the surface, expanding and fading.
func _draw_ring(t: float) -> void:
	_ring_mesh.clear_surfaces()
	var u := clampf(t / RING_LIFE, 0.0, 1.0)
	if u >= 1.0:
		return
	var fade := (1.0 - u) * (1.0 - u) * 1.15
	var r: float = lerpf(RING_R0, RING_R1, sqrt(u)) * _scale
	var w := RING_W * _scale * (1.0 - u * 0.45)
	const SEG := 26
	_ring_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	_ring_mesh.surface_set_color(Color(ENERGY * fade, ENERGY * fade, ENERGY * fade, 1.0))
	for i in SEG + 1:
		var a := TAU * float(i) / float(SEG)
		var dir := Vector3(cos(a), 0.0, sin(a))
		# Lifted a hair off the surface so it does not z-fight the thing it
		# just welded.
		_ring_mesh.surface_set_uv(Vector2(0.0, 0.0))
		_ring_mesh.surface_add_vertex(dir * (r - w) + Vector3(0.0, 0.012, 0.0))
		_ring_mesh.surface_set_uv(Vector2(1.0, 0.0))
		_ring_mesh.surface_add_vertex(dir * (r + w) + Vector3(0.0, 0.012, 0.0))
	_ring_mesh.surface_end()
