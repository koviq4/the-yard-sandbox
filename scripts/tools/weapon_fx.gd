extends Node3D
class_name WeaponFx

## MUZZLE FLASH, IMPACT AND DECALS — the three things a shot puts on the screen
## that the tool zap does not.
##
## `SandboxTool.zap()` already gives every weapon §3's `#f2d43d` spark burst and
## afterglow ring AT THE POINT IT HIT, plus its per-tool voice. What it cannot
## give is the flash at the muzzle (a different place, on a different clock) or
## a mark that stays on the wall afterwards. Both live here, one pooled node in
## the scene, so a firefight adds nodes to nothing.
##
## =====================================================================
##  HARD RULE 4, WHICH IS THE WHOLE REASON THIS FILE HAS A HEADER
## =====================================================================
## §2.4 forbids a pure white pixel and caps everything at `#f2f3f0`. A muzzle
## flash is the single easiest way in this game to break that: it is additive,
## unshaded, and it wants to be the brightest thing on the screen. NOTES.md
## records four separate waves each shipping a new breach from a new source.
##
## THE FLASH GETS THERE THE WAY THE BEAM AND THE ZAP DO — by being STARVED IN
## ONE CHANNEL. §3's thruster flame `#ffb84a` is linear (1.0, 0.4794, 0.0685):
## its blue is a fifteenth of its red, so the flash can cross §4's
## `glow_hdr_threshold` of 1.5 on luminance while blue stays in the seventies
## and pure white is arithmetically out of reach. It is drawn with
## `assets/shaders/tool_fx.gdshader` at a tint of that hex and with
## `cross_fade = 1`, so even the red channel's clipped core is confined to a
## centreline rather than covering a disc — the same fix that shader's own
## header describes for the zap.
##
## AND IT IS FOUR CROSSED CARDS, NOT A SPHERE. A sphere or a cone at the muzzle
## is CONVEX: drawn additively you get the front wall plus the back wall at
## every pixel, which doubles the red channel and is exactly how
## `beam.gdshader` broke this rule once already. Flat cards overlap at their
## centre only, and the count is four rather than eight for the same reason.
##
## =====================================================================
##  THE DECALS
## =====================================================================
## A `MultiMesh` of small camera-independent quads laid on the surface normal,
## capped at `MAX_DECALS` and recycled oldest-first, in §3's `#4a4c52` (dev
## registration, the darkest value the bible names outside the screenshot room)
## at low alpha — a scorch, not a hole. One draw call for all of them.
##
## THEY GO AWAY WITH EVERYTHING ELSE. `Sandbox.cleaned` clears them, so X takes
## the marks off the walls along with the crates. Nothing else in the game
## leaves a mark that survives a cleanup and this must not be the first.

const GROUP := "weapon_fx"

## Seconds. Shorter than a blink (a human blink is 100-400 ms) but not so short
## that it is a rendering accident: at 60 fps this is four and a half frames, so
## the ease-down actually reads as a flash collapsing back into the muzzle. It
## was 55 ms and that is three frames, of which the last two are already faint -
## measured, a captured frame taken one frame after the trigger had no flash in
## it at all, because grabbing a frame costs more than a frame.
const FLASH_LIFE := 0.100
const FLASH_CARDS := 4
## Peak brightness on the centreline. `ToolZap.ENERGY` is 2.8 and this is
## deliberately a shade under it: a muzzle flash 0.25 m from the lens covers far
## more of the frame than a spark burst nine metres away does.
const FLASH_ENERGY := 2.35
const FLASH_TINT := Vector3(1.0, 0.4794, 0.0685)      ## linear #ffb84a
## The camera-facing star: how many points, how far the spikes reach past the
## body, its radius at full brightness, and what share of the blades' energy it
## carries. The share is under 1 because the two shapes OVERLAP at the muzzle
## and hard rule 4 sees the sum.
## MEASURED ON A REAL FRAME AND CUT BY A FACTOR OF FOUR. At STAR_R 0.090 the
## rifle's flash was a star covering a third of the screen and reaching the
## crosshair - 25,606 sampled pixels - which is a cartoon, and §1 is "deadpan,
## not cartoon". The size a muzzle flash should be is about the size of the
## weapon's own receiver on the screen, i.e. 130-200 px across: at 0.022, with
## the rifle's 1.45 scale factor and its muzzle 0.48 m from the eye, the spikes
## reach roughly 100 px.
const STAR_POINTS := 10
const STAR_SPIKE := 1.90
const STAR_R := 0.022
const STAR_SHARE := 0.55

const MAX_DECALS := 96
const DECAL_SIZE := 0.085
const DECAL_LIFT := 0.006          ## metres off the surface, so it never z-fights

static var _mat_flash: ShaderMaterial = null
static var _mat_decal: StandardMaterial3D = null

var _flash: MeshInstance3D
var _flash_mesh: ImmediateMesh
var _flash_t := 0.0
var _flash_at := Vector3.ZERO
var _flash_dir := Vector3.FORWARD
var _flash_scale := 1.0
var _flash_allowed := true
## MEASUREMENT ONLY, and nothing in the game ever sets it. A muzzle flash is a
## tenth of a second and `Scenario.grab_frame()` costs more than a frame of wall
## time to read a 1280x720 texture back, so a scenario that wants to PHOTOGRAPH
## a flash has to be able to stop it burning. `Engine.time_scale = 0` freezes
## the rest of the world; this freezes the flash's own clock, which the engine
## clock does not reach reliably once a capture is in flight. The same shape as
## `PlayerAvatar.BIND_POSE_RESET` and `GripBeam.reset_tuning()`: a switch that
## exists so a measurement can be taken, off in every frame a player ever sees.
var _pinned := false

var _decals: MultiMeshInstance3D
var _decal_n := 0
var _decal_total := 0


## The one instance, made on demand and parented to the running scene.
static func get_fx(host: Node) -> WeaponFx:
	if host == null or not host.is_inside_tree():
		return null
	var tree := host.get_tree()
	for n in tree.get_nodes_in_group(GROUP):
		if is_instance_valid(n):
			return n as WeaponFx
	var fx := WeaponFx.new()
	fx.name = "WeaponFx"
	var parent: Node = tree.current_scene
	if parent == null:
		parent = tree.root
	parent.add_child(fx)
	return fx


func _ready() -> void:
	add_to_group(GROUP)
	_build_flash()
	_build_decals()
	var sb := get_node_or_null("/root/Sandbox")
	if sb != null and sb.has_signal("cleaned"):
		sb.connect("cleaned", func(_n: int) -> void: clear_decals())


func _build_flash() -> void:
	if _mat_flash == null:
		_mat_flash = load("res://assets/materials/mat_weapon_flash.tres")
	_flash_mesh = ImmediateMesh.new()
	_flash = MeshInstance3D.new()
	_flash.name = "MuzzleFlash"
	_flash.mesh = _flash_mesh
	_flash.material_override = _mat_flash
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_flash.extra_cull_margin = 8.0
	_flash.top_level = true
	_flash.visible = false
	_flash.set_instance_shader_parameter("cross_fade", 1.0)
	add_child(_flash)


func _build_decals() -> void:
	if _mat_decal == null:
		_mat_decal = StandardMaterial3D.new()
		_mat_decal.resource_name = "mat_weapon_decal"
		_mat_decal.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat_decal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		# §3 dev registration #4a4c52 at low alpha: a scorch on whatever is
		# already there, never a black hole. §2.4's floor is #1f2126 and this
		# is a BLEND, so the darkest it can make a surface is that colour.
		_mat_decal.albedo_color = Color(0.2902, 0.29804, 0.32157, 0.62)
		_mat_decal.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat_decal.no_depth_test = false
		_mat_decal.use_particle_trails = false
	var quad := QuadMesh.new()
	quad.size = Vector2(DECAL_SIZE, DECAL_SIZE)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = MAX_DECALS
	mm.visible_instance_count = 0
	_decals = MultiMeshInstance3D.new()
	_decals.name = "ImpactDecals"
	_decals.multimesh = mm
	_decals.material_override = _mat_decal
	_decals.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_decals.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_decals.top_level = true
	add_child(_decals)


# =====================================================================
#  the flash
# =====================================================================
## Fire the flash at `at`, pointing along `dir`. `scale` is the weapon's own
## size factor — the rifle's brake makes a bigger one than the pistol's bore.
func flash(at: Vector3, dir: Vector3, scale: float = 1.0) -> void:
	_flash_at = at
	_flash_dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	_flash_scale = maxf(scale, 0.05)
	_flash_t = FLASH_LIFE
	_flash.visible = _flash_allowed
	_redraw_flash(1.0)


func flash_alive() -> bool:
	return _flash_t > 0.0


## See `_pinned`. Measurement only.
func pin_flash(on: bool) -> void:
	_pinned = on


func _process(delta: float) -> void:
	if _flash_t <= 0.0:
		return
	if not _pinned:
		_flash_t = maxf(_flash_t - delta, 0.0)
	_flash.visible = _flash_allowed and _flash_t > 0.0
	if _flash_t <= 0.0:
		_flash.visible = false
		_flash_mesh.clear_surfaces()
		return
	_redraw_flash(_flash_t / FLASH_LIFE)


## THE FLASH IS TWO SHAPES AND IT HAS TO BE, and the reason is the same one the
## flight wave wrote down about a stalled wing's wake: A SHEET THAT CONTAINS THE
## VIEWING AXIS IS INVISIBLE.
##
##   * FOUR FLAT BLADES THROUGH THE BORE AXIS, at 45 degrees to each other. They
##     are what a muzzle flash looks like FROM THE SIDE, which is the third-
##     person view and the view of everybody else in the yard.
##   * A CAMERA-FACING STAR at the muzzle. In FIRST PERSON you are looking down
##     the bore, and a blade that contains the bore axis is seen exactly edge-on:
##     measured, the pistol's flash put **46 sampled pixels** on the screen for a
##     shape that should have covered a fifth of the corner. The star is broad
##     from wherever you are standing, which is what the axial blades cannot be.
##
## Both are FLAT. A cone or a sphere at the muzzle is CONVEX: drawn additively
## you get the front wall plus the back wall in the same pixel, which doubles the
## red channel and is exactly how `beam.gdshader` broke hard rule 4 once already.
##
## The UV's u is the CROSS-SECTION coordinate the shader fades along
## (`cross_fade`), so the clipped core is a line down the middle of each blade
## and a point at the centre of the star, and the body of the flash lands on
## §3's `#ffb84a`. The star is drawn at `STAR_SHARE` of the blades' energy
## because the two overlap at the muzzle and the sum is what hard rule 4 sees.
func _redraw_flash(u: float) -> void:
	_flash_mesh.clear_surfaces()
	var dir := _flash_dir
	var side := dir.cross(Vector3.UP)
	if side.length_squared() < 1e-6:
		side = dir.cross(Vector3.RIGHT)
	side = side.normalized()
	var up := side.cross(dir).normalized()
	# Eases DOWN in length and brightness together, so the flash collapses back
	# into the muzzle rather than fading in place.
	# Cut with the star, and for the same reason: at 0.26 the rifle's blades were
	# a 0.38 m spike running from the muzzle to the middle of the screen.
	var len := 0.110 * _flash_scale * (0.45 + 0.55 * u)
	var wide := 0.038 * _flash_scale * (0.35 + 0.65 * u)
	var back := 0.028 * _flash_scale
	# THE BRIGHTNESS HOLDS UP AND THE SIZE DOES NOT, which is what a real flash
	# does and is also what makes it readable at 60 fps: a linear fade from the
	# first frame means the last two thirds of the effect are already dim, and
	# `u^0.55` keeps it near full for the first half of its life while the
	# geometry collapses back into the muzzle on `u` itself.
	var col := Color(1.0, 1.0, 1.0, 1.0) * (FLASH_ENERGY * pow(u, 0.55))
	col.a = 1.0
	_flash_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in FLASH_CARDS:
		var a := PI * float(i) / float(FLASH_CARDS)
		var n := (side * cos(a) + up * sin(a)).normalized()
		var tip := _flash_at + dir * len
		var heel := _flash_at - dir * back
		var l := _flash_at - n * wide
		var r := _flash_at + n * wide
		_tri(tip, l, r, col)
		_tri(heel, r, l, col)
	_star(u, col)
	_flash_mesh.surface_end()
	_flash.global_position = Vector3.ZERO


## The camera-facing half. A star rather than a disc: a disc at the muzzle reads
## as a lamp, and the alternating radii are what make it read as a discharge.
func _star(u: float, base: Color) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	var n := eye - _flash_at
	if n.length() < 0.02:
		return
	n = n.normalized()
	var x := n.cross(Vector3.UP)
	if x.length_squared() < 1e-6:
		x = n.cross(Vector3.RIGHT)
	x = x.normalized()
	var y := n.cross(x).normalized()
	var r0 := STAR_R * _flash_scale * (0.35 + 0.65 * u)
	var col := base * STAR_SHARE
	col.a = 1.0
	for i in STAR_POINTS:
		var a0 := TAU * float(i) / float(STAR_POINTS)
		var a1 := TAU * float(i + 1) / float(STAR_POINTS)
		var r_a: float = r0 * (STAR_SPIKE if i % 2 == 0 else 1.0)
		var r_b: float = r0 * (STAR_SPIKE if (i + 1) % 2 == 0 else 1.0)
		var pa := _flash_at + (x * cos(a0) + y * sin(a0)) * r_a
		var pb := _flash_at + (x * cos(a1) + y * sin(a1)) * r_b
		# Centre at u = 0.5 (the shader's peak) and the rim at 0 and 1, i.e. a
		# radial falloff to nothing at the edge, out of vertex UVs alone.
		_tri_uv(_flash_at, 0.5, pa, 0.0, pb, 1.0, col)


## One triangle with the cross-section UV the shader fades along: the two base
## corners are the edges of the blade (u = 0 and 1) and the point is its middle.
func _tri(point: Vector3, a: Vector3, b: Vector3, col: Color) -> void:
	_tri_uv(point, 0.5, a, 0.0, b, 1.0, col)


func _tri_uv(p0: Vector3, u0: float, p1: Vector3, u1: float,
		p2: Vector3, u2: float, col: Color) -> void:
	for e in [[p0, u0], [p1, u1], [p2, u2]]:
		_flash_mesh.surface_set_color(col)
		_flash_mesh.surface_set_uv(Vector2(float(e[1]), 0.5))
		_flash_mesh.surface_add_vertex(e[0] as Vector3)


# =====================================================================
#  the decals
# =====================================================================
## Lay a mark on the surface that was hit. Recycles oldest-first at MAX_DECALS,
## so a firefight is bounded and §9's budget cannot be spent on scorch marks.
func mark(at: Vector3, normal: Vector3, size: float = 1.0) -> void:
	if _decals == null:
		return
	var n := normal.normalized() if normal.length() > 0.01 else Vector3.UP
	var side := n.cross(Vector3.UP)
	if side.length_squared() < 1e-6:
		side = n.cross(Vector3.RIGHT)
	side = side.normalized()
	var up := n.cross(side).normalized()
	# A QuadMesh faces its own +Z, so the basis's Z column carries the surface
	# normal. Scaled per instance so a rifle leaves a bigger mark than a pistol.
	var s := clampf(size, 0.4, 2.0)
	var xf := Transform3D(Basis(side * s, up * s, n), at + n * DECAL_LIFT)
	# A little roll, so a wall does not end up wearing a row of identical
	# squares. Derived from the position, not random: the same shot twice
	# produces the same mark, which is what a scenario needs.
	var roll := fposmod(at.x * 17.0 + at.y * 11.0 + at.z * 7.0, TAU)
	xf.basis = xf.basis.rotated(n, roll)
	var mm := _decals.multimesh
	mm.set_instance_transform(_decal_n, xf)
	_decal_n = (_decal_n + 1) % MAX_DECALS
	_decal_total += 1
	mm.visible_instance_count = mini(_decal_total, MAX_DECALS)


func decal_count() -> int:
	return _decals.multimesh.visible_instance_count if _decals != null else 0


func clear_decals() -> void:
	if _decals == null:
		return
	_decals.multimesh.visible_instance_count = 0
	_decal_n = 0
	_decal_total = 0


## THE MUZZLE FLASH ALONE, on or off, WITHOUT touching its clock.
##
## This exists for one measurement and it is the measurement four previous waves
## each shipped a hard-rule-4 breach past: photograph the frame the flash is on,
## switch ONLY the flash off, photograph again, and difference the two. With
## `Engine.time_scale` at 0 across both frames nothing else in the world has
## moved between them - not the zap, not the smoke, not the aim - so what is
## left in the difference is the flash and nothing else at all.
func show_flash(on: bool) -> void:
	_flash_allowed = on
	if _flash != null:
		_flash.visible = on and _flash_t > 0.0


## Every overlay this node draws, off — the same door `ToolManager` opens on the
## tools for the scenarios that measure world pixels.
func set_allowed(on: bool) -> void:
	if _flash != null:
		_flash.visible = _flash.visible and on
	if _decals != null:
		_decals.visible = on
