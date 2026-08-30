extends Node3D
class_name HoverFx

## WHAT HEIGHT THIS BALL IS HOLDING, AND HOW HARD IT IS WORKING — hard rule 6
## applied to a set point.
##
## A hoverball's state is two numbers you cannot see: the height it is trying to
## hold, and how much of its `lift` setting that is costing. Without a picture,
## a machine that will not climb looks identical to one that is already at its
## height, one whose key is not bound, and one that is simply too heavy — and
## telling those apart is the whole skill the tool teaches.
##
## Three things, and nothing else:
##
##   1. **A DASHED COLUMN** from the ball down (or up) to the height it is
##      holding, drawn as two crossed vertical ribbons so it reads from any
##      bearing without needing to know where the camera is. When the machine is
##      AT its height the column is a stub; when you hold the key it stretches,
##      which is what makes "the key moves the target, the ball chases it" a
##      thing you can watch rather than a thing in a manual.
##   2. **A RING ON THE TARGET PLANE**, so the height is a place in the world
##      and not just the end of a line. Four hoverballs on a platform draw four
##      rings at the same altitude, which is what "level" looks like.
##   3. **DOWNWASH** under the ball: rings that fall away and fade, whose size
##      and opacity are the EFFORT — `force / (lift setting)`, the same number
##      `HoverLink.effort()` reports. They go to §3's ember when the setting is
##      CLIPPING, which is the tool telling you it cannot hold what you have
##      bolted it to. That is the one failure a player will meet and it should
##      not need a HUD to read.
##
## §3's colours: ghost blue `#4a90d9` for the held height (it is a preview of
## where the machine is going, which is exactly what the ghost colour means in
## this project), beam blue `#3db8f2` for the working downwash, and thruster
## ember `#f25c3d` for a ball at its limit. Alpha-blended, never additive — §4
## reserves the bloom for the beam, the zaps and the flames.

const COL_HELD := Color8(74, 144, 217)     ## §3 ghost preview
const COL_WORK := Color8(61, 184, 242)     ## §3 Grip Beam / UI accent
const COL_LIMIT := Color8(242, 92, 61)     ## §3 thruster flame, cool end

const DASH := 0.34                 ## metres of ribbon per dash
const GAP := 0.22
const COL_W := 0.022               ## half-width of the column ribbons
const RING_R := 0.52
const RING_W := 0.045
const RING_SEGS := 20
const WASH_RINGS := 3
const WASH_FALL := 1.5             ## m/s the downwash rings drop
const WASH_SPAN := 0.9             ## metres they fall before recycling
const WASH_R0 := 0.16
const WASH_R1 := 0.44
const MIN_EFFORT := 0.02

static var _mat: Material = preload("res://assets/materials/mat_fx_ribbon.tres")

var _mi: MeshInstance3D
var _mesh: ImmediateMesh
var _t := 0.0

var _ball := Vector3.ZERO
var _target := 0.0
var _ground := 0.0
var _effort := 0.0
var _clipped := false


func _ready() -> void:
	_mesh = ImmediateMesh.new()
	_mi = MeshInstance3D.new()
	_mi.name = "hover_field"
	_mi.mesh = _mesh
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_mi.top_level = true
	_mi.transform = Transform3D.IDENTITY
	add_child(_mi)


## Driven every rendered frame by `HoverLink`.
func set_field(ball: Vector3, target_y: float, ground_y: float,
		effort: float, clipped: bool) -> void:
	_ball = ball
	_target = target_y
	_ground = ground_y
	_effort = clampf(effort, 0.0, 1.0)
	_clipped = clipped


## What a scenario reads instead of trusting that the code which set it ran.
func work_colour() -> Color:
	return COL_LIMIT if _clipped else COL_WORK

func column_length() -> float:
	return absf(_target - _ball.y)


func _process(delta: float) -> void:
	_t += delta
	_redraw()


func _redraw() -> void:
	_mesh.clear_surfaces()
	_mi.visible = true
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _mat)
	_draw_column()
	_draw_ring(_target, RING_R, RING_W, _held_colour(0.55))
	_draw_wash()
	_mesh.surface_end()


func _held_colour(a: float) -> Color:
	var c := COL_LIMIT if _clipped else COL_HELD
	c.a = a
	return c


## The dashed column between where it is and where it is being held.
func _draw_column() -> void:
	var y0: float = _ball.y
	var y1: float = _target
	var span := absf(y1 - y0)
	if span < 0.02:
		return
	var dir := signf(y1 - y0)
	var col := _held_colour(0.5)
	var n := 0.0
	while n < span:
		var a := minf(n + DASH, span)
		var p0 := Vector3(_ball.x, y0 + dir * n, _ball.z)
		var p1 := Vector3(_ball.x, y0 + dir * a, _ball.z)
		_quad(p0 + Vector3(-COL_W, 0.0, 0.0), p0 + Vector3(COL_W, 0.0, 0.0),
				p1 + Vector3(COL_W, 0.0, 0.0), p1 + Vector3(-COL_W, 0.0, 0.0),
				col, col)
		_quad(p0 + Vector3(0.0, 0.0, -COL_W), p0 + Vector3(0.0, 0.0, COL_W),
				p1 + Vector3(0.0, 0.0, COL_W), p1 + Vector3(0.0, 0.0, -COL_W),
				col, col)
		n += DASH + GAP


## A flat annulus in the horizontal plane at `y`, centred under the ball.
func _draw_ring(y: float, radius: float, width: float, col: Color) -> void:
	if col.a <= 0.004 or radius <= 0.0:
		return
	var c := Vector3(_ball.x, y, _ball.z)
	for i in RING_SEGS:
		var a0 := TAU * float(i) / float(RING_SEGS)
		var a1 := TAU * float(i + 1) / float(RING_SEGS)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		_quad(c + d0 * (radius - width), c + d0 * (radius + width),
				c + d1 * (radius + width), c + d1 * (radius - width), col, col)


## Rings falling away under the ball. Size and opacity ARE the effort.
func _draw_wash() -> void:
	if _effort < MIN_EFFORT:
		return
	var base := COL_LIMIT if _clipped else COL_WORK
	for i in WASH_RINGS:
		var phase := fposmod(_t * WASH_FALL / WASH_SPAN + float(i) / float(WASH_RINGS), 1.0)
		var y := _ball.y - 0.22 - phase * WASH_SPAN
		var r := lerpf(WASH_R0, WASH_R1, phase) * (0.55 + 0.45 * _effort)
		var c := base
		c.a = 0.42 * _effort * (1.0 - phase)
		_draw_ring(y, r, 0.030, c)


func _quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3,
		c0: Color, c1: Color) -> void:
	_mesh.surface_set_color(c0)
	_mesh.surface_add_vertex(p0)
	_mesh.surface_set_color(c0)
	_mesh.surface_add_vertex(p1)
	_mesh.surface_set_color(c1)
	_mesh.surface_add_vertex(p2)

	_mesh.surface_set_color(c0)
	_mesh.surface_add_vertex(p0)
	_mesh.surface_set_color(c1)
	_mesh.surface_add_vertex(p2)
	_mesh.surface_set_color(c1)
	_mesh.surface_add_vertex(p3)
