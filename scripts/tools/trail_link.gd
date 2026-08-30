extends ToolConstraint
class_name TrailLink

## A RIBBON BEHIND A MOVING PROP — the cheapest thing in this belt and the one
## that changes how the most physics reads.
##
## `body_a` is the prop. `body_b` is null: a trail is a relationship between a
## prop and its own history, so it joins `SandboxState.SINGLE_KINDS` beside the
## Keep-Upright, whose header states the pattern.
##
## ---------------------------------------------------------------------------
## WHY A PROP WITH A TRAIL ON IT READS DIFFERENTLY
## ---------------------------------------------------------------------------
## §1: "everything visual serves readability of motion". A thrown crate is a
## brown box that is somewhere else each frame; the same crate with a ribbon
## behind it has a VISIBLE ARC, and an arc is the thing a player is actually
## trying to judge. A spinner turning at 17 rad/s looks like a blur and with a
## trail on one arm it looks like a circle. Nothing else in this game shows you
## a path.
##
## ---------------------------------------------------------------------------
## THE ANCHOR IS THE POINT YOU CLICKED, NOT THE PROP'S CENTRE
## ---------------------------------------------------------------------------
## Carried in the prop's own frame, exactly as `UprightLink.mount_local` is, and
## for a reason that matters here more: a trail anchored at the centre of a
## spinning arm draws a small circle, and one anchored where you clicked draws
## the arc the TIP is really taking. You aim the ribbon by choosing where to
## click, which is the same aiming gesture the Lamp uses.
##
## ---------------------------------------------------------------------------
## THE LENGTH IS IN METRES OF PATH, WHICH IS WHY IT IS HONEST
## ---------------------------------------------------------------------------
## The obvious implementation is "keep the last N samples", and it lies: at a
## fixed sample rate the ribbon behind a fast prop is ten times longer than the
## one behind a slow prop, so the setting means nothing you can predict. This
## keeps a running total of the path length and drops points off the TAIL until
## the total is under `length`. Set it to 6 m and the ribbon is 6 m of path,
## whatever the prop is doing — `tests/scenarios/tool_trail.gd` measures the
## drawn polyline against the setting at three speeds.
##
## ---------------------------------------------------------------------------
## IT IS CHEAP, AND THE COST IS STATED
## ---------------------------------------------------------------------------
## One `ImmediateMesh`, `MAX_POINTS` samples, `2 * (MAX_POINTS - 1)` triangles,
## rebuilt in `_process`. There is no physics in this file at all — it reads a
## transform and writes vertices. `tool_trail.gd` measures the frame time with
## twelve of them running on moving props against the same scene with none, and
## the number is in NOTES.md rather than in an adjective.

const KIND := "trail"

## §3's palette, and nothing else. These are the plastic and balloon hues plus
## the beam blue, which is the set the Colour tool and the Balloon already draw
## from — a trail in a hue this game does not otherwise contain would be the one
## thing on screen that is off-palette.
const HUES := ["#c94f3d", "#3d6ec9", "#d9b83a", "#3fa66b", "#e05c6e", "#3db8f2"]
const HUE_NAMES := ["red", "blue", "yellow", "green", "rose", "beam blue"]

const LENGTH_MIN := 0.5           ## metres of path drawn
const LENGTH_MAX := 14.0
const LENGTH_STEP := 0.5
## Six metres is a thrown crate's whole arc at the speed the Grip Beam lets go
## at, and about a turn and a half of a `contraption_spinner` arm. Long enough
## to read as a path, short enough not to bury the prop that made it.
const LENGTH_DEFAULT := 6.0

const WIDTH_MIN := 0.03           ## metres, at the head
const WIDTH_MAX := 0.40
const WIDTH_STEP := 0.02
const WIDTH_DEFAULT := 0.10

## The sample buffer, and it is 128 rather than 96 because `tool_defaults.gd`
## found the wrong end of it. A SLOW prop lays a point every `MIN_STEP`, so the
## longest ribbon the buffer can hold at a crawl is `MAX_POINTS * MIN_STEP` —
## which at 96 was **5.76 m, under the 6.00 m DEFAULT LENGTH**. A default that
## the buffer cannot deliver is a default that quietly lies on exactly the props
## a trail is most useful on. At 128 the floor is 7.68 m.
##
## What is still true at the TOP of the range: a 14 m trail on a prop moving at
## walking pace needs 234 points and gets 128, so it draws about 7.7 m. That is
## a real limit and it is stated rather than hidden — at any speed worth putting
## a trail on (a throw, a fall, a spinner) the points are laid a whole frame's
## travel apart and the length setting is what binds. `tool_trail`'s section D
## measures 11.0 m of ribbon held through 60 points on a falling crate.
const MAX_POINTS := 128
## Metres the anchor must move before another point is laid down. Without it a
## prop standing still fills the buffer with 96 copies of one position and the
## ribbon disappears the moment it starts moving again.
const MIN_STEP := 0.06

## The bead drawn at the anchor, in metres. Hard rule 6: a trail fitted to a
## prop that is not moving has no ribbon to show, and a device you cannot see is
## a device that does not exist. The bead is always there.
const BEAD_R := 0.055

static var _mat: Material = preload("res://assets/materials/mat_fx_ribbon.tres")

var anchor_local := Vector3.ZERO
var length := LENGTH_DEFAULT
var width := WIDTH_DEFAULT
var hue := 0

var _pts: Array[Vector3] = []
var _mesh: ImmediateMesh
var _mi: MeshInstance3D
var _path := 0.0                  ## metres currently held in `_pts`


# =====================================================================
#  construction
# =====================================================================
static func fit(prop: RigidBody3D, at: Vector3, host: Node,
		metres: float = LENGTH_DEFAULT, w: float = WIDTH_DEFAULT,
		colour: int = 0) -> TrailLink:
	if prop == null or not is_instance_valid(prop) or not prop.is_inside_tree():
		return null
	var l := TrailLink.new()
	l.kind = KIND
	l.name = "trail_link"
	l.length = clampf(metres, LENGTH_MIN, LENGTH_MAX)
	l.width = clampf(w, WIDTH_MIN, WIDTH_MAX)
	l.hue = posmod(colour, HUES.size())
	l.anchor_local = prop.global_transform.affine_inverse() * at
	l.attach(prop, null, host)
	return l


## One per prop: two ribbons from the same point is not a brighter ribbon, it is
## z-fighting. The tool re-anchors the existing one instead.
static func on_prop(prop: Node) -> TrailLink:
	for c in ToolConstraint.for_body(prop):
		if c is TrailLink:
			return c as TrailLink
	return null


func _build() -> void:
	if body_a == null or not is_instance_valid(body_a):
		break_now()
		return
	_mesh = ImmediateMesh.new()
	_mi = MeshInstance3D.new()
	_mi.name = "ribbon"
	_mi.mesh = _mesh
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# WORLD SPACE, like every other trailing effect in this project: a point the
	# prop passed through a second ago belongs where the prop WAS.
	_mi.top_level = true
	_mi.extra_cull_margin = 32.0
	add_child(_mi)
	_mi.global_transform = Transform3D.IDENTITY
	_pts.append(head_point())


func _unwind() -> void:
	_pts.clear()


# =====================================================================
#  settings and readouts
# =====================================================================
func set_length(m: float) -> void:
	length = clampf(m, LENGTH_MIN, LENGTH_MAX)
	_trim()


func set_width(w: float) -> void:
	width = clampf(w, WIDTH_MIN, WIDTH_MAX)


func set_hue(i: int) -> void:
	hue = posmod(i, HUES.size())


func hex() -> String:
	return String(HUES[posmod(hue, HUES.size())])


func hue_name() -> String:
	return String(HUE_NAMES[posmod(hue, HUE_NAMES.size())])


## Where the ribbon is being drawn FROM, right now.
func head_point() -> Vector3:
	if body_a == null or not is_instance_valid(body_a):
		return Vector3.ZERO
	return (body_a as Node3D).global_transform * anchor_local


## The polyline the ribbon is actually drawn through — the readout a scenario
## measures the length setting against.
func points() -> Array[Vector3]:
	return _pts


## Metres of path currently held. Never more than `length`.
func path_length() -> float:
	return _path


func ribbon_visible() -> bool:
	return _mi != null and is_instance_valid(_mi) and _mi.visible


## Re-anchor to a new point on the same prop, and start the ribbon again from
## there. What a second click does.
func reanchor(at: Vector3) -> void:
	if body_a == null or not is_instance_valid(body_a):
		return
	anchor_local = (body_a as Node3D).global_transform.affine_inverse() * at
	_pts.clear()
	_path = 0.0
	_pts.append(head_point())


# =====================================================================
#  sampling
# =====================================================================
## Sampled on the PHYSICS clock and not the render clock, so the ribbon behind a
## prop is the path the solver actually moved it along rather than a resampling
## of it at whatever frame rate the machine happens to be running at.
func _physics_process(_delta: float) -> void:
	if body_a == null or not is_instance_valid(body_a):
		break_now()
		return
	var p := head_point()
	if _pts.is_empty():
		_pts.append(p)
		return
	var last: Vector3 = _pts[_pts.size() - 1]
	var d := p.distance_to(last)
	if d < MIN_STEP:
		return
	_pts.append(p)
	_path += d
	if _pts.size() > MAX_POINTS:
		_drop_tail()
	_trim()


## Drop points off the TAIL until the held path is under `length`. See the
## header: this is what makes the setting mean metres.
func _trim() -> void:
	while _pts.size() > 2 and _path > length:
		_drop_tail()


func _drop_tail() -> void:
	if _pts.size() < 2:
		return
	_path = maxf(_path - _pts[0].distance_to(_pts[1]), 0.0)
	_pts.remove_at(0)


# =====================================================================
#  drawing
# =====================================================================
func _process(_d: float) -> void:
	if _mesh == null or body_a == null or not is_instance_valid(body_a):
		return
	_redraw()


func _redraw() -> void:
	_mesh.clear_surfaces()
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam != null else head_point() + Vector3(0, 4, 6)
	var col := Color(hex())
	# The live head, so the ribbon reaches the prop rather than stopping at the
	# last sample up to MIN_STEP behind it.
	var pts := _pts.duplicate()
	var live := head_point()
	if pts.is_empty() or pts[pts.size() - 1].distance_to(live) > 1e-4:
		pts.append(live)

	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	# THE BEAD FIRST, so a trail on a prop that has not moved is still visible
	# (hard rule 6). It is the one part of this drawing that never disappears.
	ExplosionFx.soft_puff(_mesh, live, eye, BEAD_R,
			Color(col.r, col.g, col.b, 0.85))
	if pts.size() >= 2:
		_ribbon(pts, eye, col)
	_mesh.surface_end()
	_mi.visible = true


## A camera-facing strip through the polyline, tapering and fading to nothing at
## the tail. Two triangles per segment; `MAX_POINTS` is 96, so this is at most
## 190 triangles for a whole trail.
func _ribbon(pts: Array, eye: Vector3, col: Color) -> void:
	var n := pts.size()
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	var prev_a := 0.0
	for i in n:
		var p: Vector3 = pts[i]
		var t := float(i) / float(n - 1)          ## 0 at the tail, 1 at the head
		var dir: Vector3
		if i == 0:
			dir = (pts[1] as Vector3) - p
		elif i == n - 1:
			dir = p - (pts[i - 1] as Vector3)
		else:
			dir = (pts[i + 1] as Vector3) - (pts[i - 1] as Vector3)
		if dir.length_squared() < 1e-10:
			dir = Vector3.FORWARD
		var side := dir.cross(eye - p)
		if side.length_squared() < 1e-12:
			side = dir.cross(Vector3.UP)
		if side.length_squared() < 1e-12:
			continue
		# Tapered: full width at the head, a quarter of it at the tail, so the
		# ribbon reads as having a direction rather than as a stripe.
		var w := width * (0.25 + 0.75 * t) * 0.5
		side = side.normalized() * w
		var l := p + side
		var r := p - side
		var a: float = 0.90 * t * t
		if i > 0:
			_quad(prev_l, prev_r, r, l, col, prev_a, a)
		prev_l = l
		prev_r = r
		prev_a = a


func _quad(a0: Vector3, b0: Vector3, b1: Vector3, a1: Vector3, col: Color,
		alpha0: float, alpha1: float) -> void:
	var c0 := Color(col.r, col.g, col.b, alpha0)
	var c1 := Color(col.r, col.g, col.b, alpha1)
	var pts := [a0, b0, b1, a0, b1, a1]
	var cols := [c0, c0, c1, c0, c1, c1]
	for i in 6:
		_mesh.surface_set_color(cols[i])
		_mesh.surface_set_uv(Vector2.ZERO)
		_mesh.surface_add_vertex(pts[i])
