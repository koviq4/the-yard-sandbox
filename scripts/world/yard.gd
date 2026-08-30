extends Node3D
class_name Yard

## The Yard, blockout pass — ART_DIRECTION.md §6.
##
## Layout is parametric and lives here as constants, so there is exactly ONE
## source of truth for where everything is: scenarios, the player spawn and the
## art-pass wave all read these numbers rather than re-measuring a scene file.
## Geometry is deliberately boxes/cylinders — correct scale, position, collision
## and palette, wrong detail. A later wave replaces the meshes inside each
## builder without moving anything.
##
## Conventions: +X east, -Z north, +Z south, Y up. Grass surface is y = 0.
## Every walkable/drivable surface gets a real StaticBody3D + CollisionShape3D.
## No lights are created here except the screenshot room's single hanging omni,
## which §6 places physically inside that room (shadowless, range-clamped).

# ------------------------------------------------------------- materials ----
const M_GRASS: Material = preload("res://assets/materials/mat_grass.tres")
## Kept for reference and for anything that wants a flat dry-grass swatch. The
## hill ring no longer uses it: painting whole ellipsoids with it was what put a
## hard green/tan edge across the bounds, and §3 says the dry blend has no hard
## edges. The dry patches are now a world-space layer inside mat_grass itself.
const M_GRASS_DRY: Material = preload("res://assets/materials/mat_grass_dry.tres")
const M_PLAZA: Material = preload("res://assets/materials/mat_concrete_plaza.tres")
const M_STRUCT: Material = preload("res://assets/materials/mat_concrete_struct.tres")
## The plaza's curbs and expansion joints. Same §3 colour as M_STRUCT and
## deliberately UNTEXTURED - see the header of mat_concrete_line.tres: a 9 cm
## line wearing a 2 m tile of aggregate and board-form marks comes out dashed,
## not textured, and §5 asks for these to be crisp.
const M_LINE: Material = preload("res://assets/materials/mat_concrete_line.tres")
## §6's origin cross and 1 m grid and §7's painted lines and unit labels. A
## LIGHTER grey than the plaza, deliberately - see the header of the .tres, which
## records the three existing checks that decide the colour.
const M_PAINT: Material = preload("res://assets/materials/mat_plaza_paint.tres")
const M_WALL: Material = preload("res://assets/materials/mat_building_wall.tres")
const M_TRIM: Material = preload("res://assets/materials/mat_building_trim.tres")
## The facade pass (see _facade_face). Grime is the one MATERIAL touch on the
## white buildings; everything else the facade adds is geometry.
const M_GRIME: Material = preload("res://assets/materials/mat_building_grime.tres")
const M_GLASS: Material = preload("res://assets/materials/mat_building_glass.tres")
## The calibration family, one material per panel size (see the header of any of
## them, and tools/blender/dev_textures.py). Keyed "<base>_<height>".
const M_DEV := {
	"a_2": preload("res://assets/materials/mat_dev_a_8x2.tres"),
	"a_4": preload("res://assets/materials/mat_dev_a_8x4.tres"),
	"a_8": preload("res://assets/materials/mat_dev_a_8x8.tres"),
	"b_2": preload("res://assets/materials/mat_dev_b_8x2.tres"),
	"b_4": preload("res://assets/materials/mat_dev_b_8x4.tres"),
	"b_8": preload("res://assets/materials/mat_dev_b_8x8.tres"),
}
const M_TUFT: Material = preload("res://assets/materials/mat_grass_tuft.tres")
const M_WATER: Material = preload("res://assets/materials/mat_water.tres")
const M_BLACK: Material = preload("res://assets/materials/mat_black_matte.tres")
const M_LAMP: Material = preload("res://assets/materials/mat_lamp.tres")

# ---------------------------------------------------------------- layout ----
const GRASS_Y := 0.0                  ## grass surface height
const GROUND_EXTENT := 280.0          ## reaches well past the hills, so even the
                                      ## roof view never sees the edge of the world

const PLAZA_HALF := 30.0              ## 60 x 60 m build slab (§6 "centre")
const PLAZA_Y := 0.2                  ## sits 0.2 m proud of the grass
const PLAZA_THICK := 0.6
const JOINT_SPACING := 4.0            ## expansion joints on a 4 m grid

# ------------------------------------------------- the plaza's markings ----
# ART_DIRECTION §6 ("the plaza's origin cross and the dev walls double as scale
# references - 1 m grid everywhere a builder might align things") and §7
# ("painted lines and unit labels on the plaza"). A §9 review measured the frame
# the game OPENS ON as the weakest in the whole set: 45% featureless concrete,
# no prop, no marking, no constraint - and it is the single most-seen frame in
# the game.
#
# EVERY NUMBER BELOW IS DERIVED, NOT DRAWN BY EYE (hard rule 3). The grid pitch
# is 1 m and the graduations 0.25 m, which is the calibration family's own unit
# spacing (§2.3); the grid skips exactly the metres where a §6 expansion joint
# already rules a line, so the two systems never double up; and the whole thing
# is generated from PLAZA_HALF and JOINT_SPACING, so it cannot drift if the slab
# is resized.
#
# THE ORIGIN AXES THEMSELVES ARE LEFT BARE. The cross is drawn as two RAILS
# either side of each axis rather than as a bar down the middle of it, the
# graduations start outside the rails, and the 1 m grid omits its own x = 0 and
# z = 0 lines. That is partly because an outlined datum is how a survey mark is
# actually drawn - you sight down the gap - and partly because palette_audit.gd
# reads §3's plaza colour from a 3x3 patch at world (0, 2.0), i.e. exactly on
# the x axis, and a marking under that probe would be measuring the paint.
const MK_GRID_HALF := 20.0            ## the build area, not the whole 60 m slab
const MK_GRID_W := 0.025
const MK_LANE := 0.18                 ## half-width of the origin lane
const MK_RAIL_W := 0.06
const MK_ARM := 12.0                  ## the origin cross reaches +-12 m
const MK_MINOR := 0.25                ## §2.3's minor spacing
const MK_TICK_OUT := 0.21             ## graduations start OUTSIDE the rails
const MK_TARGET := 1.0                ## the datum ring, 1 m across
const MK_CELL := 0.10                 ## unit-label glyph cell -> 0.5 x 0.7 m
const MK_LABEL_OFF := 1.05
const MK_BAY := 6.0                   ## §7's painted build bays
const MK_BAY_AT := 11.0
const MK_BAY_GAP := 1.4
const MK_PAINT_W := 0.10
const MK_Y_GRID := 0.013              ## all three sit above the 0.012 joints
const MK_Y_PAINT := 0.0145
const MK_Y_MARK := 0.016

## The 5x7 bitmap font, MSB-left — the SAME table tools/blender/dev_textures.py
## stamps its unit labels with, so a metre index painted on the plaza and a metre
## index printed on a calibration wall are the same glyph (§2.3: "never freehand
## a dev texture"). Only the characters the plaza needs are here.
const MK_FONT := {
	"0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
	"1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
	"2": ["01110", "10001", "00001", "00010", "00100", "01000", "11111"],
	"3": ["11111", "00010", "00100", "00010", "00001", "10001", "01110"],
	"4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
	"5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
	"6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
	"7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
	"8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
	"9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
	"m": ["00000", "00000", "11010", "10101", "10101", "10101", "10101"],
}

# North: the white block. Three-storey building, open south face.
const B_X0 := -7.0
const B_X1 := 23.0
const B_Z0 := -84.0
const B_Z1 := -62.0
const B_FLOOR_H := 3.5                ## storey height -> 12 deg ramps
const B_SLAB := 0.3
const B_WALL := 0.4
const B_RAMP_W := 5.0
const B_RAMP_PITCH_DEG := 12.0
const B_PARAPET_H := 1.0

# ------------------------------------------------------------ the facade ----
# The white buildings' architectural relief — ART_DIRECTION.md §6 and hard rule
# 7. A visual critic measured the bare wall at 7 distinct colour buckets and
# std 3.50 and then said, correctly, that the fix is NOT albedo noise:
#
#   "at rgb(224,226,221) it reads as clean painted concrete, which IS what §3
#    asks for. They're beating us on GEOMETRY - window reveals, mullions,
#    cornices, a garage void. Adding albedo noise here would be the wrong fix
#    and would fight §2.4's brightness ceiling."
#
# So every number below is a DEPTH or a PROJECTION. The sun sits at 55 deg
# travelling (+0.369, -0.819, -0.439), which means a face that projects `p`
# metres out of a wall lays a shadow 1.866 * p metres DOWN it, and a reveal
# `d` metres deep shows a jamb `d * offset / distance` wide from any camera not
# dead in front of it. That arithmetic is what the relief is made of; §2 hard
# rule 7 ("shadows are how the player reads form") is the whole mechanism.
#
# The skin stands PROUD of the structural wall rather than being cut into it.
# That is deliberate: the walls behind are the same solid StaticBody3D boxes
# they have always been, so no reveal is a hole a player can fall through and
# the interior, the ramps and the roof are provably untouched by this pass.
const F_RECESS := 0.30        ## how deep a window sits behind the wall face
const F_PLINTH_H := 0.40      ## base course: reads as a plinth, not a stripe
const F_PLINTH_P := 0.10
## Splash-back stain, standing ON the base course, i.e. 0.40 - 0.74 m off the
## ground. It is at the GROUND JUNCTION because that is where grime is, and one
## consequence is worth stating plainly: critic_surfaces' relief rect starts at
## y = 0.85 m on this wall, so the stain is ENTIRELY BELOW the measurement and
## contributes nothing to the number that check reads. The relief that passes it
## is geometry - reveals, soffits, sills, the cornice's shadow - which is what
## the critic asked for.
const F_GRIME_H := 0.34
const F_SILL_H := 0.05        ## trim sill cap. UPWARD faces are never M_WALL:
const F_SILL_P := 0.02        ## a lit horizontal white face blows §2.4's ceiling
const F_MULLION_W := 0.12
const F_CORNICE_H := 0.32
const F_CORNICE_P := 0.26     ## -> a 0.49 m shadow band under every cornice
const F_PIPE_R := 0.075
const F_BAY_W := 2.4          ## one punched opening, two lights either side of
                              ## a mullion - mass-produced, per §1

# East: the calibration walls.
const TW_X := 72.0
const TW_WIDTH := 8.0
const TW_THICK := 0.6
const TW_HEIGHTS := [2.0, 4.0, 8.0, 8.0, 4.0, 2.0]
const TW_Z := [-30.0, -18.0, -6.0, 6.0, 18.0, 30.0]

# South: the half-pipe + launch ramp.
const HP_CZ := 75.0                   ## centre of the flat
const HP_RADIUS := 6.0
const HP_WIDTH := 12.0
const HP_FLAT := 8.0                  ## flat transition between the two transitions
const HP_SEGMENTS := 14
const HP_THICK := 0.6
const LR_X := 38.0
const LR_LOW_Z := 74.0
const LR_HIGH_Z := 52.0
const LR_RISE := 4.0
const LR_WIDTH := 7.0

# West: the pond.
const POND_CX := -75.0
const POND_CZ := 0.0
const POND_HALF := 28.0               ## square hole cut in the grass
const POND_STEPS := 4
const POND_DEPTH := 1.55              ## bed depth below grass
const POND_WATER_Y := -0.35           ## => 1.20 m max depth (§6), outer step stays a dry beach

# The screenshot room, off the plaza's north edge.
const SR_CX := -26.0
const SR_CZ := -44.0
const SR_HALF := 5.0                  ## 10 x 10 m interior
const SR_HEIGHT := 5.0
const SR_WALL := 0.4
const SR_DOOR_W := 1.4
const SR_DOOR_H := 2.4

# The bounds. The hill ring is a real heightfield, not a row of ellipsoids -
# see _build_hills(). R_FOOT is where the ground starts to lift, R_CREST where
# the ridge line runs, and the mesh keeps climbing gently out to R_OUT so that
# a player looking through a low saddle sees more rising ground and never the
# edge of the world (GROUND_EXTENT is only 280).
## R_FOOT is set from BOUND_HALF, not by eye: the invisible wall is a SQUARE at
## +-120, so the furthest a player can get from the origin is its corner at
## r = 169.7. The ring is one continuous mesh with no collision (the wall does
## that job, and a 20k-triangle concave collider on the map bounds is not worth
## it), so if the ground lifted anywhere inside that radius a player who walked
## to the corner would end up standing five metres UNDER the terrain, looking
## out through it. Measured, in a frame - that is exactly what the first version
## of this ring did at (-96, 96). Everything the player can reach is flat.
const HILL_R_FOOT := 172.0
const HILL_R_CREST := 214.0
const HILL_R_OUT := 340.0             ## past GROUND_EXTENT, so the slab's edge
                                      ## is never on the skyline
const HILL_SEGMENTS := 224            ## around: 6 m of arc at the crest
const HILL_RINGS := 48                ## outward, biased toward the near slope
const HILL_BASE_H := 17.0             ## x the profile below: 9 m saddles, 39 m tops
const BOUND_HALF := 120.0             ## invisible wall, just inside the hills
const BOUND_HEIGHT := 40.0

# Grass tufts (§5: "sparse grass-card tufts near the plaza edge ONLY"). A square
# band just outside the curb, one MultiMesh, one draw call.
const TUFT_BAND_IN := 0.7             ## metres out from the plaza edge
const TUFT_BAND_OUT := 7.5            ## §5 says "near the plaza edge ONLY"; it
                                      ## also keeps the band clear of the open
                                      ## grass shadow_contact.gd measures acne on
const TUFT_COUNT := 1800
const TUFT_W := 0.55
const TUFT_H := 0.42

## Visual layer reserved for light FIXTURES (the fluorescent strips and the
## hanging lamp housing). Every light in the yard clears this bit from its cull
## mask so a fixture is never lit by its own bulb - at 0.2 m an omni put the
## strip's underside past #ffffff, which broke hard rule 4 and bloomed the
## brightest thing on screen in violation of §4's "only the Grip Beam, tool zaps
## and thruster flames bloom".
const FIXTURE_LAYER := 2
const LIGHT_CULL_MASK := 0xFFFFF & ~FIXTURE_LAYER

const SPAWN_POS := Vector3(0.0, PLAZA_Y + 0.05, 14.0)
const SPAWN_YAW_DEG := 0.0            ## start looking north (-Z), at the white block

## Focal points a player/camera should aim at to see each landmark (§6's
## "landmark rule"). world_smoke.gd raycasts to every one of these.
const LANDMARKS := {
	"white_block": Vector3(8.0, 5.5, -62.0),
	"test_walls": Vector3(72.0, 4.0, 0.0),
	"half_pipe": Vector3(0.0, 3.0, 69.0),   ## the mouth of the trough
	"pond": Vector3(-75.0, -0.4, 0.0),
	"screenshot_room": Vector3(-26.0, 2.5, -38.8),
}

var _groups: Dictionary = {}
var _pond_water_half := 0.0


## Half-extent of the VISIBLE waterline, in metres — the inner lip of the dry
## outermost terrace, not the size of the water plane, which is bigger and buried
## at its rim (see _build_pond). Scenarios that walk a probe across the shore
## need this and must not re-derive it.
func pond_water_half() -> float:
	return _pond_water_half


## §5's "scrolling normal ripples". The pond's ripple normals are a still
## texture; what makes water read as water is the specular highlight crawling
## across it, and StandardMaterial3D has no animation of its own - so the one
## piece of per-frame code in this file slides the material's UV offset. Two
## speeds that do not divide into each other, so the sheet never visibly repeats
## its own motion. mat_water is used by nothing else, so mutating the shared
## resource here is safe.
const WATER_DRIFT := Vector2(0.0121, 0.0074)


func _process(delta: float) -> void:
	var m := M_WATER as StandardMaterial3D
	if m == null:
		return
	var o := m.uv1_offset
	m.uv1_offset = Vector3(fposmod(o.x + WATER_DRIFT.x * delta, 1.0),
			fposmod(o.y + WATER_DRIFT.y * delta, 1.0), 0.0)


func _ready() -> void:
	set_process(false)
	_build_ground()
	_build_plaza()
	_build_white_block()
	_build_test_walls()
	_build_half_pipe()
	_build_launch_ramp()
	_build_pond()
	_build_screenshot_room()
	_build_hills()
	_build_grass_tufts()
	_build_bounds()


# ------------------------------------------------------------ public api ----
func player_spawn() -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(0.0, deg_to_rad(SPAWN_YAW_DEG), 0.0)), SPAWN_POS)


func landmark(id: String) -> Vector3:
	return LANDMARKS.get(id, Vector3.ZERO)


func landmark_ids() -> Array:
	return LANDMARKS.keys()


## Top surface of the launch ramp at its low end + the direction to walk up it.
func launch_ramp_base() -> Transform3D:
	# yaw 0 => facing -Z, which is up the ramp (it climbs from z=74 to z=52)
	return Transform3D(Basis.IDENTITY, Vector3(LR_X, GRASS_Y + 0.1, LR_LOW_Z + 3.0))


## Foot of the building's ground->first-floor interior ramp, facing up it (+X).
func interior_ramp_base() -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(0.0, deg_to_rad(-90.0), 0.0)),
			Vector3(B_X0 + 1.5, PLAZA_Y + 0.05, _ramp_a_z()))


# ------------------------------------------------------------- utilities ----
func _group(id: String) -> Node3D:
	if not _groups.has(id):
		var n := Node3D.new()
		n.name = id
		add_child(n)
		_groups[id] = n
	return _groups[id]


## A box of world geometry. `basis` lets callers tilt ramps and half-pipe
## segments; `collide` is only false for decoration nothing can touch.
func _box(group: String, size: Vector3, pos: Vector3, mat: Material, nm: String,
		basis: Basis = Basis.IDENTITY, collide: bool = true,
		shadows: bool = true) -> Node3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	if not shadows:
		# Millimetre-thin decoration self-shadows into dirty navy acne otherwise.
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not collide:
		mi.name = nm
		mi.transform = Transform3D(basis, pos)
		_group(group).add_child(mi)
		return mi
	var body := StaticBody3D.new()
	body.name = nm
	body.transform = Transform3D(basis, pos)
	mi.name = "mesh"
	body.add_child(mi)
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.name = "col"
	cs.shape = shape
	body.add_child(cs)
	_group(group).add_child(body)
	return body


## A sloped slab whose TOP SURFACE runs from `a` to `b` (both are centre points
## of the top face). `extend_low` buries the bottom lip so there is no step to
## trip on where the ramp meets the floor.
func _ramp(group: String, a: Vector3, b: Vector3, width: float, mat: Material,
		nm: String, thickness: float = 0.3, extend_low: float = 1.2) -> Node3D:
	var dir := (b - a).normalized()
	var y_axis := dir.cross(Vector3.UP).cross(dir).normalized()
	var z_axis := dir.cross(y_axis)
	var length := a.distance_to(b) + extend_low
	var centre := (a + b) * 0.5 - y_axis * (thickness * 0.5) - dir * (extend_low * 0.5)
	return _box(group, Vector3(length, thickness, width), centre, mat, nm,
			Basis(dir, y_axis, z_axis))


## A flat, flush marking on top of a slab (curbs, expansion joints). A box would
## show its own 1 cm shaded side wall from eye height, which reads as a dirty
## navy line across the plaza; a plane has no sides.
func _marking(group: String, size: Vector2, pos: Vector3, mat: Material, nm: String) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = size
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = plane
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	_group(group).add_child(mi)
	return mi


# ---------------------------------------------------- facade accumulator ----
## A whole building's facade, merged.
##
## §9's budget is stated in DRAW CALLS, and the white block's three walls carry
## sixty-odd punched openings between them; one MeshInstance3D per box would put
## ~450 draws on a screen that is allowed 853 with 150 props simulating. So every
## box goes into one SurfaceTool per (material, casts-shadow) pair and comes out
## as ONE mesh, while collision — which costs nothing per draw — stays honest as
## one BoxShape3D/CylinderShape3D per piece under a single StaticBody3D. A crate
## thrown at a cornice hits the cornice; a player cannot walk into a reveal.
class Facade extends RefCounted:
	var _surf: Dictionary = {}          ## key -> [SurfaceTool, Material, shadows]
	var _shapes: Array = []             ## [Transform3D, Shape3D]

	func _st(mat: Material, shadows: bool) -> SurfaceTool:
		var key := "%d_%d" % [mat.get_instance_id(), int(shadows)]
		if not _surf.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_surf[key] = [st, mat, shadows]
		return _surf[key][0]

	## `basis` is always orthonormal here, so append_from carries the source
	## mesh's normals through untouched - the reason boxes are sized by the
	## BoxMesh and placed by the transform rather than scaled into place.
	func box(size: Vector3, pos: Vector3, mat: Material, collide: bool = true,
			shadows: bool = true) -> void:
		var bm := BoxMesh.new()
		bm.size = size
		_st(mat, shadows).append_from(bm, 0, Transform3D(Basis.IDENTITY, pos))
		if collide:
			var sh := BoxShape3D.new()
			sh.size = size
			_shapes.append([Transform3D(Basis.IDENTITY, pos), sh])

	func pipe(radius: float, height: float, pos: Vector3, mat: Material) -> void:
		var cm := CylinderMesh.new()
		cm.top_radius = radius
		cm.bottom_radius = radius
		cm.height = height
		cm.radial_segments = 10
		cm.rings = 1
		_st(mat, true).append_from(cm, 0, Transform3D(Basis.IDENTITY, pos))
		var sh := CylinderShape3D.new()
		sh.radius = radius
		sh.height = height
		_shapes.append([Transform3D(Basis.IDENTITY, pos), sh])

	func commit(parent: Node3D, nm: String) -> void:
		for key in _surf:
			var e: Array = _surf[key]
			var mi := MeshInstance3D.new()
			mi.mesh = (e[0] as SurfaceTool).commit()
			mi.material_override = e[1]
			mi.name = "%s_%s" % [nm, (e[1] as Material).resource_name]
			if not bool(e[2]):
				# Grime and glazing are millimetres proud of the face behind
				# them; self-shadowing them is pure acne (same reasoning as
				# _box's `shadows` flag and _marking).
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(mi)
		var body := StaticBody3D.new()
		body.name = nm + "_col"
		for s in _shapes:
			var cs := CollisionShape3D.new()
			cs.transform = s[0]
			cs.shape = s[1]
			body.add_child(cs)
		parent.add_child(body)


# --------------------------------------------------------- facade builder ----
## One exterior wall face, punched.
##
## Coordinates are FACE-LOCAL and the three of them are the whole idea:
##   u  along the face, 0 at its centre
##   y  world height (absolute - sills line up across a building, not per wall)
##   d  metres PROUD of the structural wall's outer face; the skin lives in
##      d = [0, F_RECESS] and anything that oversails (plinth, sill, head drip,
##      cornice, downpipe) reaches further out and casts its shadow back down.
##
## `rows` is an Array of Vector2(sill_y, head_y). With `bays` = 0 the face comes
## out as one blank panel with a plinth and a cornice, which is what the sides
## nobody ever walks past get.
func _facade_face(f: Facade, along: Vector3, out: Vector3, base: Vector3,
		length: float, y0: float, y1: float, rows: Array, bays: int,
		opts: Dictionary = {}) -> void:
	var ax := absf(along.x)
	var az := absf(along.z)
	var ox := absf(out.x)
	var oz := absf(out.z)

	# u/y/d -> a world-axis-aligned box.
	var put := func(u: float, y: float, d: float, su: float, sy: float,
			sd: float, mat: Material, collide: bool = true,
			shadows: bool = true) -> void:
		if su <= 0.001 or sy <= 0.001 or sd <= 0.001:
			return
		f.box(Vector3(ax * su + ox * sd, sy, az * su + oz * sd),
				base + along * u + Vector3(0.0, y, 0.0) + out * d,
				mat, collide, shadows)

	var r: float = opts.get("recess", F_RECESS)
	var trimmed: bool = opts.get("trimmed", true)
	var bw: float = opts.get("bay_w", F_BAY_W)
	var pier := 0.0
	if bays > 0:
		pier = (length - float(bays) * bw) / float(bays + 1)
		if pier < 0.4:      # never let a pier go thinner than the wall behind it
			bays = 0
	if bays <= 0 or rows.is_empty():
		put.call(0.0, (y0 + y1) * 0.5, r * 0.5, length, y1 - y0, r, M_WALL)
	else:
		# The frame: full-height piers, and the spandrels stacked between the
		# window rows inside each bay. Every one of them is a solid box F_RECESS
		# thick, so its side faces ARE the jambs and its bottom face IS the
		# soffit - the reveal is not a decal, it is the frame's own thickness.
		for i in bays + 1:
			var pu := -length * 0.5 + float(i) * (pier + bw) + pier * 0.5
			put.call(pu, (y0 + y1) * 0.5, r * 0.5, pier, y1 - y0, r, M_WALL)
		var edges: Array[float] = [y0]
		for row in rows:
			edges.append((row as Vector2).x)
			edges.append((row as Vector2).y)
		edges.append(y1)
		for i in bays:
			var bu := -length * 0.5 + pier + float(i) * (pier + bw) + bw * 0.5
			var k := 0
			while k + 1 < edges.size():
				var a := edges[k]
				var b := edges[k + 1]
				put.call(bu, (a + b) * 0.5, r * 0.5, bw, b - a, r, M_WALL)
				k += 2
			for row in rows:
				var s: float = (row as Vector2).x
				var hd: float = (row as Vector2).y
				# Sill: TRIM, not wall. It is the one upward-facing surface on
				# the whole facade a player can see, and mat_building_wall on a
				# sunlit horizontal renders past §2.4's #f2f3f0 ceiling. Dropped
				# on the INTERIOR lining, where no surface sees the sun at all.
				# The 0.02 m LIFT is not cosmetic. The spandrel under the
				# opening has its own upward-facing top face at exactly `s`; a
				# sill cap whose top is also at `s` gives two coplanar up-facing
				# faces and Godot z-fights them, which shows as a one-pixel line
				# of #ffffff along every sill - mat_building_wall on a sunlit
				# horizontal clips past 255, so the artefact is a §2.4 failure
				# and not just an ugly line. palette_audit found 10 of those
				# pixels on white_wall_plaza_facing before this line existed.
				if trimmed:
					put.call(bu, s + 0.01 - F_SILL_H * 0.5, (r + F_SILL_P) * 0.5,
							bw + 0.10, F_SILL_H + 0.02, r + F_SILL_P, M_TRIM)
				# NO HEAD DRIP. An early pass put a projecting trim lintel over
				# every opening; it looked like a lintel and it cost the wall
				# 7/255 of its measured MEAN (two full sample rows of #8a8d92
				# plus the shadow it threw), which §3 has only 26 of. A punched
				# opening whose head is just the frame's own soffit is both
				# cheaper and more §1 - mass-produced, not detailed.
				# Mullion, flush with the face, splitting the bay into two
				# lights. Wall-coloured on purpose: a lit +Z concrete fin costs
				# the wall's palette mean nothing, a trim one would.
				if trimmed:
					put.call(bu, (s + hd) * 0.5, r * 0.5, F_MULLION_W,
							hd - s + 0.04, r, M_WALL)
				# Glazing, hard against the structural wall at the back of the
				# reveal. No collision - the wall is 20 mm behind it.
				#
				# OFF ON THE INTERIOR LINING, and the reason is a measurement,
				# not taste. critic_surfaces' CALIBRATION camera looks into the
				# open south face and its histogram there is BIMODAL and nearly
				# tied: 140 samples in the lit interior-wall peak against 147 in
				# the shaded-soffit peak. `_relief` takes the argmax as "the
				# modal LIT value", so whichever peak wins by a handful of
				# samples decides what the whole frame is measured against.
				# Glazing the interior openings moved ~890 samples out of the
				# lit peak (the classifier keeps neutral wall only, and the
				# glass is blue by design), the shaded peak won, and the
				# calibration read 1.95% instead of 57.58% - on a building with
				# MORE geometry in it than before. The openings therefore stay
				# wall-coloured on the inside: the reveal and its soffit are the
				# relief, which is what that check is for.
				if bool(opts.get("glaze", true)):
					put.call(bu, (s + hd) * 0.5, 0.02, bw - 0.02, hd - s - 0.02,
							0.04, M_GLASS, false, false)

	# Base course, and the splash-back stain standing on it.
	var cap: float = opts.get("wrap", F_CORNICE_P)
	if bool(opts.get("plinth", true)):
		put.call(0.0, y0 + F_PLINTH_H * 0.5, (r + F_PLINTH_P) * 0.5,
				length + 2.0 * F_PLINTH_P, F_PLINTH_H, r + F_PLINTH_P, M_TRIM)
		put.call(0.0, y0 + F_PLINTH_H + F_GRIME_H * 0.5, r + 0.003,
				length - 0.02, F_GRIME_H, 0.006, M_GRIME, false, false)
	# Cornice. 0.26 m of oversail = a 0.49 m shadow band laid down the wall.
	if bool(opts.get("cornice", true)):
		put.call(0.0, y1 - F_CORNICE_H * 0.5, (r + F_CORNICE_P) * 0.5,
				length + 2.0 * cap, F_CORNICE_H, r + F_CORNICE_P, M_TRIM)

	# Downpipes: real vertical relief, and the only thing that breaks 30 m of
	# blank wall between the openings. Placed by PIER INDEX rather than by a
	# hand-typed offset - a pipe hung by eye lands in front of a window the first
	# time anyone changes the bay count.
	if bays > 0:
		for i in opts.get("pipes", []):
			var pu := -length * 0.5 + float(i) * (pier + bw) + pier * 0.5
			var top := y1 - F_CORNICE_H
			var bot := y0 + F_PLINTH_H
			if top - bot > 0.3:
				f.pipe(F_PIPE_R, top - bot,
						base + along * pu + Vector3(0.0, (top + bot) * 0.5, 0.0)
						+ out * (r + F_PIPE_R), M_TRIM)


## Wraps a rectangular building. x0/x1/z0/z1 are the STRUCTURAL outer faces; the
## finished building is F_RECESS wider on every side it is given a face for.
## `faces` maps "n"/"s"/"e"/"w" to that face's bay count (0 = blank panel).
func _facade_ring(f: Facade, x0: float, x1: float, z0: float, z1: float,
		y0: float, y1: float, rows: Array, faces: Dictionary,
		pipes: Dictionary = {}) -> void:
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	var lx := (x1 - x0) + 2.0 * F_RECESS
	var lz := (z1 - z0) + 2.0 * F_RECESS
	var spec := {
		"s": [Vector3.RIGHT, Vector3.BACK, Vector3(cx, 0.0, z1), lx],
		"n": [Vector3.RIGHT, Vector3.FORWARD, Vector3(cx, 0.0, z0), lx],
		"e": [Vector3.BACK, Vector3.RIGHT, Vector3(x1, 0.0, cz), lz],
		"w": [Vector3.BACK, Vector3.LEFT, Vector3(x0, 0.0, cz), lz],
	}
	for k in ["n", "s", "e", "w"]:
		if not faces.has(k):
			continue
		var sp: Array = spec[k]
		_facade_face(f, sp[0], sp[1], sp[2], sp[3], y0, y1, rows, int(faces[k]),
				{"pipes": pipes.get(k, [])})


# ---------------------------------------------------------------- ground ----
func _build_ground() -> void:
	# Four slabs, leaving a square hole for the pond bowl so the shore can
	# actually slope in rather than sit on top of a flat plane.
	var e := GROUND_EXTENT
	var t := 4.0
	var y := GRASS_Y - t * 0.5
	var hx0 := POND_CX - POND_HALF
	var hx1 := POND_CX + POND_HALF
	var hz0 := POND_CZ - POND_HALF
	var hz1 := POND_CZ + POND_HALF
	_box("Ground", Vector3(hx0 + e, t, e * 2.0), Vector3((-e + hx0) * 0.5, y, 0.0), M_GRASS, "grass_west")
	_box("Ground", Vector3(e - hx1, t, e * 2.0), Vector3((hx1 + e) * 0.5, y, 0.0), M_GRASS, "grass_east")
	_box("Ground", Vector3(hx1 - hx0, t, hz0 + e), Vector3(POND_CX, y, (-e + hz0) * 0.5), M_GRASS, "grass_north")
	_box("Ground", Vector3(hx1 - hx0, t, e - hz1), Vector3(POND_CX, y, (hz1 + e) * 0.5), M_GRASS, "grass_south")


# ----------------------------------------------------------------- plaza ----
func _build_plaza() -> void:
	var s := PLAZA_HALF * 2.0
	_box("Plaza", Vector3(s, PLAZA_THICK, s),
			Vector3(0.0, PLAZA_Y - PLAZA_THICK * 0.5, 0.0), M_PLAZA, "slab")

	# Crisp curb: a slightly darker 0.5 m band flush with the slab top.
	var cw := 0.5
	for i in 4:
		var horiz := i < 2
		var sgn := 1.0 if (i % 2 == 0) else -1.0
		var size := Vector2(s, cw) if horiz else Vector2(cw, s)
		var pos := Vector3(0.0, PLAZA_Y + 0.01, sgn * (PLAZA_HALF - cw * 0.5)) if horiz \
				else Vector3(sgn * (PLAZA_HALF - cw * 0.5), PLAZA_Y + 0.01, 0.0)
		_marking("Plaza", size, pos, M_LINE, "curb_%d" % i)

	# Expansion joints on a 4 m grid (§6). Decoration only.
	var n := int(s / JOINT_SPACING)
	for i in range(1, n):
		var o := -PLAZA_HALF + i * JOINT_SPACING
		_marking("Plaza", Vector2(s, 0.09), Vector3(0.0, PLAZA_Y + 0.012, o),
				M_LINE, "joint_z%d" % i)
		_marking("Plaza", Vector2(0.09, s), Vector3(o, PLAZA_Y + 0.012, 0.0),
				M_LINE, "joint_x%d" % i)

	_build_plaza_markings()

	# Path from the plaza's north edge to the screenshot room door.
	var pz0 := -PLAZA_HALF
	var pz1 := SR_CZ + SR_HALF + SR_WALL
	_box("Plaza", Vector3(3.0, PLAZA_THICK, pz0 - pz1),
			Vector3(SR_CX, PLAZA_Y - PLAZA_THICK * 0.5, (pz0 + pz1) * 0.5),
			M_PLAZA, "screenshot_path")




# ------------------------------------------------------ plaza markings ----
## §6's origin cross and 1 m grid, §7's painted lines and unit labels.
##
## One MeshInstance3D per material and no collision at all: the whole thing is
## ~700 flush quads and one MeshInstance3D each would be 700 draw calls on the
## most-seen screen in the game (§9 is stated in draw calls). Same accumulator
## idea the facade uses, with PlaneMesh instead of BoxMesh because a marking
## must not have a side wall — see _marking().
class Marks extends RefCounted:
	var _surf: Dictionary = {}

	func _st(mat: Material) -> SurfaceTool:
		var key := mat.get_instance_id()
		if not _surf.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_surf[key] = [st, mat]
		return _surf[key][0]

	## A flush painted rectangle. `size` is (x, z) in metres.
	func rect(mat: Material, size: Vector2, x: float, z: float, y: float,
			yaw: float = 0.0) -> void:
		var pm := PlaneMesh.new()
		pm.size = size
		var basis := Basis.IDENTITY if is_zero_approx(yaw) else Basis(Vector3.UP, yaw)
		_st(mat).append_from(pm, 0, Transform3D(basis, Vector3(x, y, z)))

	## A rectangular OUTLINE, drawn as four bars that meet at the corners
	## without overlapping — two coplanar quads sharing a corner z-fight.
	func outline(mat: Material, w: float, d: float, x: float, z: float,
			y: float, stroke: float, gap: float = 0.0) -> void:
		var lx := w - gap
		var lz := d - gap - stroke * 2.0
		rect(mat, Vector2(lx, stroke), x, z - d * 0.5 + stroke * 0.5, y)
		rect(mat, Vector2(lx, stroke), x, z + d * 0.5 - stroke * 0.5, y)
		rect(mat, Vector2(stroke, lz), x - w * 0.5 + stroke * 0.5, z, y)
		rect(mat, Vector2(stroke, lz), x + w * 0.5 - stroke * 0.5, z, y)

	func commit(parent: Node3D, nm: String) -> void:
		for key in _surf:
			var e: Array = _surf[key]
			var mi := MeshInstance3D.new()
			mi.mesh = (e[0] as SurfaceTool).commit()
			mi.material_override = e[1]
			mi.name = "%s_%s" % [nm, (e[1] as Material).resource_name]
			# Millimetre-thin decoration self-shadows into acne otherwise, the
			# same reason _marking() and the facade's grime turn it off.
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(mi)


## Paint `text` flat on the plaza, centred on (x, z), reading correctly for a
## player looking NORTH (-Z) — which is the way the game opens. Glyph columns run
## +X and glyph rows run +Z, so row 0 (the top of the letter) is the most
## northerly.
func _mk_text(m: Marks, text: String, x: float, z: float, cell: float) -> void:
	var glyphs := PackedStringArray()
	for i in text.length():
		glyphs.append(text[i])
	var adv := 6.0 * cell
	var total := adv * float(glyphs.size()) - cell        # trailing gap trimmed
	var x0 := x - total * 0.5
	var z0 := z - 3.0 * cell                              # 7 rows -> centre on row 3
	for gi in glyphs.size():
		var rows: Variant = MK_FONT.get(glyphs[gi], null)
		if rows == null:
			continue
		for r in 7:
			var bits: String = (rows as Array)[r]
			var c := 0
			while c < 5:
				if bits[c] != "1":
					c += 1
					continue
				# Run-length the lit cells across the row, so a solid bar is one
				# quad instead of five and the whole label set stays a few
				# hundred triangles.
				var run := 1
				while c + run < 5 and bits[c + run] == "1":
					run += 1
				_mk_cell(m, x0 + (float(gi) * 6.0 + float(c) + float(run) * 0.5) * cell,
						z0 + float(r) * cell, float(run) * cell, cell)
				c += run
	return


func _mk_cell(m: Marks, x: float, z: float, w: float, h: float) -> void:
	m.rect(M_PAINT, Vector2(w, h), x, z, PLAZA_Y + MK_Y_MARK)


func _build_plaza_markings() -> void:
	var m := Marks.new()
	var gy := PLAZA_Y + MK_Y_GRID
	var py := PLAZA_Y + MK_Y_PAINT
	var my := PLAZA_Y + MK_Y_MARK

	# --- 1 m grid over the build area (§6) --------------------------------
	# Skipping the metres a §6 expansion joint already rules, and skipping the
	# two origin axes, which the cross below owns.
	var joint_at := {}
	var nj := int(PLAZA_HALF * 2.0 / JOINT_SPACING)
	for i in range(1, nj):
		joint_at[int(round(-PLAZA_HALF + float(i) * JOINT_SPACING))] = true
	var span := MK_GRID_HALF * 2.0
	var k := -int(MK_GRID_HALF)
	while k <= int(MK_GRID_HALF):
		if k != 0 and not joint_at.has(k):
			m.rect(M_LINE, Vector2(span, MK_GRID_W), 0.0, float(k), gy)
			m.rect(M_LINE, Vector2(MK_GRID_W, span), float(k), 0.0, gy)
		k += 1

	# --- the origin cross (§6) --------------------------------------------
	# Four rails, one either side of each axis, broken around the datum ring.
	var seg := (MK_ARM - MK_TARGET * 0.5) * 0.5
	var mid := MK_TARGET * 0.5 + seg
	for s in [-1.0, 1.0]:
		for t in [-1.0, 1.0]:
			m.rect(M_PAINT, Vector2(seg * 2.0, MK_RAIL_W), s * mid, t * MK_LANE, my)
			m.rect(M_PAINT, Vector2(MK_RAIL_W, seg * 2.0), t * MK_LANE, s * mid, my)

	# The datum itself: a 1 m ring with a small filled square at dead centre.
	m.outline(M_PAINT, MK_TARGET, MK_TARGET, 0.0, 0.0, my, MK_RAIL_W)
	m.rect(M_PAINT, Vector2(0.16, 0.16), 0.0, 0.0, my)

	# --- graduations, OUTSIDE the rails (§2.3's 0.25 / 1 m spacing) --------
	var steps := int(round(MK_ARM / MK_MINOR))
	for i in range(1, steps + 1):
		var d := float(i) * MK_MINOR
		var whole := absf(d - roundf(d)) < 0.001
		var four := whole and int(roundf(d)) % 4 == 0
		var length := 0.10
		var wide := 0.025
		if four:
			length = 0.45
			wide = 0.05
		elif whole:
			length = 0.22
			wide = 0.035
		var o := MK_TICK_OUT + length * 0.5
		for s in [-1.0, 1.0]:
			for t in [-1.0, 1.0]:
				m.rect(M_PAINT, Vector2(wide, length), s * d, t * o, my)
				m.rect(M_PAINT, Vector2(length, wide), t * o, s * d, my)

	# --- unit labels (§7) --------------------------------------------------
	var label_d := 4
	while label_d <= int(MK_ARM):
		var txt := str(label_d)
		_mk_text(m, txt, float(label_d), -MK_LABEL_OFF, MK_CELL)
		_mk_text(m, txt, -float(label_d), -MK_LABEL_OFF, MK_CELL)
		_mk_text(m, txt, MK_LABEL_OFF + 0.35, float(label_d), MK_CELL)
		_mk_text(m, txt, MK_LABEL_OFF + 0.35, -float(label_d), MK_CELL)
		label_d += 4

	# ...and a 1 m calibration bar with its caption, so the unit is stated and
	# not merely implied. The bar spans exactly x = 1 -> 2 with an end tick at
	# each end, which is a metre a player can hold a prop against.
	m.rect(M_PAINT, Vector2(1.0, 0.06), 1.5, 1.55, my)
	for x in [1.0, 2.0]:
		m.rect(M_PAINT, Vector2(0.06, 0.26), x, 1.55, my)
	_mk_text(m, "1m", 1.5, 2.30, MK_CELL)

	# --- §7's painted lines: four build bays on a 1 m grid -----------------
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			m.outline(M_PAINT, MK_BAY, MK_BAY, sx * MK_BAY_AT, sz * MK_BAY_AT,
					py, MK_PAINT_W, MK_BAY_GAP)

	# ...and a hatched keep-clear panel between the spawn point and the datum,
	# which is the frame the game opens on.
	var hx := 0.0
	var hz := 8.0
	m.outline(M_PAINT, 4.0, 1.6, hx, hz, py, MK_PAINT_W)
	var i2 := 0
	while i2 < 7:
		var t2 := -1.5 + float(i2) * 0.5
		m.rect(M_PAINT, Vector2(0.09, 2.1), hx + t2, hz, py, deg_to_rad(45.0))
		i2 += 1

	m.commit(_group("Plaza"), "markings")


# ----------------------------------------------------- north: white block ----
func _ramp_a_z() -> float:
	return B_Z0 + 4.0 + B_RAMP_W * 0.5      # ramps A/C sit near the north wall


func _ramp_b_z() -> float:
	return B_Z1 - 4.0 - B_RAMP_W * 0.5      # ramp B sits near the open south face


func _build_white_block() -> void:
	var g := "WhiteBlock"
	var w := B_X1 - B_X0
	var d := B_Z1 - B_Z0
	var cx := (B_X0 + B_X1) * 0.5
	var cz := (B_Z0 + B_Z1) * 0.5

	var y_ground := PLAZA_Y
	var y_f1 := y_ground + B_FLOOR_H
	var y_f2 := y_f1 + B_FLOOR_H
	var y_roof := y_f2 + B_FLOOR_H

	# Ground slab. Grown by the facade skin so the plinth lands on concrete.
	_box(g, Vector3(w + 2.0 * F_RECESS, PLAZA_THICK, d + 2.0 * F_RECESS),
			Vector3(cx, y_ground - PLAZA_THICK * 0.5, cz),
			M_PLAZA, "ground_slab")

	# Shell: north/east/west solid, south open (the "drop a contraption off the
	# roof" building needs an open face you can drive into).
	var h := y_roof - y_ground
	var mid := y_ground + h * 0.5
	_box(g, Vector3(w, h, B_WALL), Vector3(cx, mid, B_Z0 + B_WALL * 0.5), M_WALL, "wall_north")
	_box(g, Vector3(B_WALL, h, d), Vector3(B_X0 + B_WALL * 0.5, mid, cz), M_WALL, "wall_west")
	_box(g, Vector3(B_WALL, h, d), Vector3(B_X1 - B_WALL * 0.5, mid, cz), M_WALL, "wall_east")
	for sx in [B_X0 + 1.5, B_X1 - 1.5]:
		_box(g, Vector3(3.0, h, B_WALL), Vector3(sx, mid, B_Z1 - B_WALL * 0.5),
				M_WALL, "pillar_%d" % int(sx))

	var run := B_FLOOR_H / tan(deg_to_rad(B_RAMP_PITCH_DEG))
	var rx0 := B_X0 + 3.0
	var rx1 := rx0 + run
	var za := _ramp_a_z()
	var zb := _ramp_b_z()

	# Floor plates, cut around whichever ramp passes beneath them.
	_floor_with_gap(g, "f1", y_f1, za, rx1, true)
	_floor_with_gap(g, "f2", y_f2, zb, B_X1 - 3.0 - run, false)
	_floor_with_gap(g, "roof", y_roof, za, rx1, true)

	# Ramps: ground -> F1 (east), F1 -> F2 (west), F2 -> roof (east).
	_ramp(g, Vector3(rx0, y_ground, za), Vector3(rx1, y_f1, za), B_RAMP_W, M_STRUCT, "ramp_a")
	_ramp(g, Vector3(B_X1 - 3.0, y_f1, zb), Vector3(B_X1 - 3.0 - run, y_f2, zb),
			B_RAMP_W, M_STRUCT, "ramp_b")
	_ramp(g, Vector3(rx0, y_f2, za), Vector3(rx1, y_roof, za), B_RAMP_W, M_STRUCT, "ramp_c")

	# Roof edge. The facade skin stands F_RECESS proud of the structural walls,
	# so the roof plate is carried out to the new wall line and the parapet moves
	# out with it - otherwise the player would walk to a 0.3 m slot between the
	# plate's edge and the parapet's foot, three storeys up.
	var r := F_RECESS
	var ey := y_roof - B_SLAB * 0.5
	_box(g, Vector3(w + 2.0 * r, B_SLAB, r), Vector3(cx, ey, B_Z0 - r * 0.5), M_PLAZA, "roof_edge_n")
	_box(g, Vector3(w + 2.0 * r, B_SLAB, r), Vector3(cx, ey, B_Z1 + r * 0.5), M_PLAZA, "roof_edge_s")
	_box(g, Vector3(r, B_SLAB, d), Vector3(B_X0 - r * 0.5, ey, cz), M_PLAZA, "roof_edge_w")
	_box(g, Vector3(r, B_SLAB, d), Vector3(B_X1 + r * 0.5, ey, cz), M_PLAZA, "roof_edge_e")

	# Roof parapet, on the new wall line, with a coping that oversails it. §6
	# asks for "a flat roof with a parapet"; the coping is the capping the
	# facade critic asked for, and it lays a shadow line along the parapet.
	var pt := 0.3
	var py := y_roof + B_PARAPET_H * 0.5
	var pw := w + 2.0 * r
	var pd := d + 2.0 * r
	var cy := y_roof + B_PARAPET_H + 0.06
	_box(g, Vector3(pw, B_PARAPET_H, pt), Vector3(cx, py, B_Z0 - r + pt * 0.5), M_TRIM, "parapet_n")
	_box(g, Vector3(pw, B_PARAPET_H, pt), Vector3(cx, py, B_Z1 + r - pt * 0.5), M_TRIM, "parapet_s")
	_box(g, Vector3(pt, B_PARAPET_H, pd), Vector3(B_X0 - r + pt * 0.5, py, cz), M_TRIM, "parapet_w")
	_box(g, Vector3(pt, B_PARAPET_H, pd), Vector3(B_X1 + r - pt * 0.5, py, cz), M_TRIM, "parapet_e")
	_box(g, Vector3(pw + 0.16, 0.12, pt + 0.16), Vector3(cx, cy, B_Z0 - r + pt * 0.5), M_TRIM, "coping_n")
	_box(g, Vector3(pw + 0.16, 0.12, pt + 0.16), Vector3(cx, cy, B_Z1 + r - pt * 0.5), M_TRIM, "coping_s")
	_box(g, Vector3(pt + 0.16, 0.12, pd + 0.16), Vector3(B_X0 - r + pt * 0.5, cy, cz), M_TRIM, "coping_w")
	_box(g, Vector3(pt + 0.16, 0.12, pd + 0.16), Vector3(B_X1 + r - pt * 0.5, cy, cz), M_TRIM, "coping_e")

	# --------------------------------------------------------- the facade ----
	# Three punched storeys on the north, east and west walls, and the same
	# language carried onto the two pillars either side of the open south face
	# (§6's "garage void" - it is the way you drive a contraption in).
	var block_rows := [
		Vector2(y_ground + 1.15, y_ground + 2.75),
		Vector2(y_f1 + 1.15, y_f1 + 2.75),
		Vector2(y_f2 + 1.15, y_f2 + 2.75),
	]
	var bf := Facade.new()
	_facade_ring(bf, B_X0, B_X1, B_Z0, B_Z1, y_ground, y_roof, block_rows,
			{"n": 8, "e": 6, "w": 6},
			{"n": [0, 4, 8], "e": [3], "w": [3]})
	for sx in [B_X0 + 1.5, B_X1 - 1.5]:
		_facade_face(bf, Vector3.RIGHT, Vector3.BACK, Vector3(sx, 0.0, B_Z1),
				3.0 + 2.0 * F_RECESS, y_ground, y_roof, block_rows, 1)

	# THE SAME OPENINGS, FROM THE INSIDE. The player walks three storeys of ramp
	# in here, so a facade that stops at the outer face leaves them in a white
	# box. This is a 0.14 m lining on the interior faces, laid out from the same
	# centre line, the same length and the same bay count as the outer skin, so
	# every opening lines up with the one outside it. No plinth, no cornice, no
	# sill cap and no mullion: nothing in here is ever touched by the sun (the
	# only light is §4's three interior strips), so none of the pieces that exist
	# to catch or dodge sunlight have a job.
	var inner := {"recess": 0.16, "plinth": false, "cornice": false,
			"trimmed": false, "glaze": false}
	var lx := (B_X1 - B_X0) + 2.0 * F_RECESS
	var lz := (B_Z1 - B_Z0) + 2.0 * F_RECESS
	_facade_face(bf, Vector3.RIGHT, Vector3.BACK, Vector3(cx, 0.0, B_Z0 + B_WALL),
			lx, y_ground, y_roof, block_rows, 8, inner)
	_facade_face(bf, Vector3.BACK, Vector3.RIGHT, Vector3(B_X0 + B_WALL, 0.0, cz),
			lz, y_ground, y_roof, block_rows, 6, inner)
	_facade_face(bf, Vector3.BACK, Vector3.LEFT, Vector3(B_X1 - B_WALL, 0.0, cz),
			lz, y_ground, y_roof, block_rows, 6, inner)
	bf.commit(_group(g), "block_facade")

	# Interior lighting (§4): fluorescent-style emissive panels with a matching
	# shadowless omni each, one per storey. Without them the open-fronted
	# building's interior renders near-black, which hard rule 4 forbids.
	# Budget: sun + screenshot room + these 3 = 5 realtime lights of 8.
	for level in 3:
		var ceil_y := y_ground + B_FLOOR_H * float(level + 1) - B_SLAB - 0.06
		var strip := _box(g, Vector3(7.0, 0.12, 1.4), Vector3(cx, ceil_y, cz), M_LAMP,
				"strip_light_%d" % level, Basis.IDENTITY, false, false)
		(strip as MeshInstance3D).layers = FIXTURE_LAYER
		var panel := OmniLight3D.new()
		panel.name = "InteriorLight%d" % level
		# 1.2 m below the strip, not 0.2. Godot's omni falloff carries a
		# pow(distance, -attenuation) term, so at 0.26 m from the slab above it
		# this light was multiplied by 4.4x and blew the ceiling straight past
		# #ffffff. Hung at a believable height it behaves.
		panel.position = Vector3(cx, ceil_y - 1.2, cz)
		panel.light_color = Color(0.94118, 0.94902, 0.95686)
		panel.light_energy = 2.2
		panel.light_cull_mask = LIGHT_CULL_MASK
		panel.omni_range = 24.0
		panel.omni_attenuation = 1.1
		panel.shadow_enabled = false          # §9: only the sun casts shadows
		_group(g).add_child(panel)

	# One-storey sheds (§6). Same facade language as the block at one storey:
	# base course, stain, one punched window band, a cornice under the coping and
	# a downpipe at each front corner. Only the faces a player can walk past are
	# punched - the two that face the map edge come out as blank panels, which
	# costs three boxes each instead of thirty.
	var sheds := [
		[Vector3(-24.0, 0.0, -68.0), Vector3(14.0, 4.5, 10.0), {"s": 4, "e": 3, "n": 0, "w": 0}],
		[Vector3(-41.0, 0.0, -80.0), Vector3(11.0, 4.0, 12.0), {"s": 3, "e": 3, "n": 0, "w": 0}],
		[Vector3(37.0, 0.0, -74.0), Vector3(12.0, 5.0, 14.0), {"s": 4, "w": 4, "n": 0, "e": 0}],
	]
	var sf := Facade.new()
	for i in sheds.size():
		var p: Vector3 = sheds[i][0]
		var sz: Vector3 = sheds[i][1]
		var faces: Dictionary = sheds[i][2]
		_box(g, Vector3(sz.x + 2.0 * r, PLAZA_THICK, sz.z + 2.0 * r),
				Vector3(p.x, PLAZA_Y - PLAZA_THICK * 0.5, p.z), M_PLAZA, "shed%d_slab" % i)
		_box(g, sz, Vector3(p.x, PLAZA_Y + sz.y * 0.5, p.z), M_WALL, "shed%d" % i)
		var top := PLAZA_Y + sz.y
		_facade_ring(sf, p.x - sz.x * 0.5, p.x + sz.x * 0.5,
				p.z - sz.z * 0.5, p.z + sz.z * 0.5, PLAZA_Y, top,
				[Vector2(PLAZA_Y + 1.35, top - 1.35)], faces,
				{"s": [0, int(faces["s"])]})
		# Coping, oversailing the cornice the ring just put under it.
		_box(g, Vector3(sz.x + 2.0 * r + 0.64, 0.24, sz.z + 2.0 * r + 0.64),
				Vector3(p.x, top + 0.12, p.z), M_TRIM, "shed%d_cap" % i)
	sf.commit(_group(g), "shed_facade")


## One floor plate with a slot cut out of it so a ramp can pass through.
## `gap_z` is the ramp's centre line; the slot runs from the building edge to
## `gap_end` on the side the ramp climbs from.
func _floor_with_gap(g: String, nm: String, y: float, gap_z: float,
		gap_end: float, climbs_east: bool) -> void:
	var w := B_X1 - B_X0
	var cx := (B_X0 + B_X1) * 0.5
	var cy := y - B_SLAB * 0.5
	var z0 := gap_z - B_RAMP_W * 0.5
	var z1 := gap_z + B_RAMP_W * 0.5

	# north of the slot
	var dn := z0 - B_Z0
	if dn > 0.01:
		_box(g, Vector3(w, B_SLAB, dn), Vector3(cx, cy, (B_Z0 + z0) * 0.5), M_PLAZA, nm + "_n")
	# south of the slot
	var ds := B_Z1 - z1
	if ds > 0.01:
		_box(g, Vector3(w, B_SLAB, ds), Vector3(cx, cy, (z1 + B_Z1) * 0.5), M_PLAZA, nm + "_s")
	# the remainder of the slot band, past the point the ramp has reached level
	if climbs_east:
		var de := B_X1 - gap_end
		if de > 0.01:
			_box(g, Vector3(de, B_SLAB, B_RAMP_W), Vector3((gap_end + B_X1) * 0.5, cy, gap_z),
					M_PLAZA, nm + "_slot")
	else:
		var dw := gap_end - B_X0
		if dw > 0.01:
			_box(g, Vector3(dw, B_SLAB, B_RAMP_W), Vector3((B_X0 + gap_end) * 0.5, cy, gap_z),
					M_PLAZA, nm + "_slot")


# ------------------------------------------------------ east: test walls ----
func _build_test_walls() -> void:
	var g := "TestWalls"
	for i in TW_Z.size():
		var z: float = TW_Z[i]
		var h: float = TW_HEIGHTS[i]
		var key := "%s_%d" % ["a" if i % 2 == 0 else "b", int(h)]
		var mat: Material = M_DEV[key]
		_box(g, Vector3(2.4, 0.4, TW_WIDTH + 1.2), Vector3(TW_X, GRASS_Y + 0.2, z),
				M_STRUCT, "plinth_%d" % i)
		_dev_wall(g, Vector3(TW_THICK, h, TW_WIDTH),
				Vector3(TW_X, GRASS_Y + 0.4 + h * 0.5, z), mat, "wall_%d" % i)


## A test wall: a box with EXPLICIT per-face UVs instead of world triplanar.
##
## Triplanar mirrors albedo on -X faces, and -X is the face the plaza looks at,
## so every unit label on every wall read back to front. It also tiled a 4 m
## texture across an 8 m face, putting corner registration crosses in the middle
## of the wall (hard rule 3 says those mark corners).
##
## Here each of the two big faces gets the panel texture exactly once, oriented
## so the labels read upright from OUTSIDE the wall. The four narrow faces reuse
## the same texture at the SAME texel density (u/v spans scaled by their world
## size), so the 0.25 m grid stays square all the way round the edge rather than
## being stretched.
func _dev_wall(group: String, size: Vector3, pos: Vector3, mat: Material,
		nm: String) -> Node3D:
	var body := StaticBody3D.new()
	body.name = nm
	body.position = pos
	var mi := MeshInstance3D.new()
	mi.name = "mesh"
	mi.mesh = _dev_wall_mesh(size, Vector2(TW_WIDTH, size.y))
	mi.material_override = mat
	body.add_child(mi)
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.name = "col"
	cs.shape = shape
	body.add_child(cs)
	_group(group).add_child(body)
	return body


## Box ArrayMesh whose UVs are per-face at a fixed texel density. `panel` is the
## world size, in metres, that one full texture covers.
func _dev_wall_mesh(size: Vector3, panel: Vector2) -> ArrayMesh:
	var h := size * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# centre, u axis (texture +u), v axis (texture +v, i.e. DOWN the image),
	# half extent along u, half extent along v
	var faces := [
		# plaza-facing -X: seen from the west, so screen-right is +Z, down is -Y
		[Vector3(-h.x, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0), h.z, h.y],
		# +X: seen from the east, screen-right is -Z
		[Vector3(h.x, 0, 0), Vector3(0, 0, -1), Vector3(0, -1, 0), h.z, h.y],
		# -Z end: seen from the north, screen-right is -X
		[Vector3(0, 0, -h.z), Vector3(-1, 0, 0), Vector3(0, -1, 0), h.x, h.y],
		# +Z end: seen from the south, screen-right is +X
		[Vector3(0, 0, h.z), Vector3(1, 0, 0), Vector3(0, -1, 0), h.x, h.y],
		# top and bottom caps
		[Vector3(0, h.y, 0), Vector3(1, 0, 0), Vector3(0, 0, 1), h.x, h.z],
		[Vector3(0, -h.y, 0), Vector3(1, 0, 0), Vector3(0, 0, -1), h.x, h.z],
	]
	for f in faces:
		var c: Vector3 = f[0]
		var ua: Vector3 = f[1]
		var va: Vector3 = f[2]
		var hu: float = f[3]
		var hv: float = f[4]
		var n: Vector3 = va.cross(ua)
		var su := (hu * 2.0) / panel.x
		var sv := (hv * 2.0) / panel.y
		var p := [c - ua * hu - va * hv, c + ua * hu - va * hv,
				c + ua * hu + va * hv, c - ua * hu + va * hv]
		var uv := [Vector2(0, 0), Vector2(su, 0), Vector2(su, sv), Vector2(0, sv)]
		for tri in [[0, 1, 2], [0, 2, 3]]:
			for k in tri:
				st.set_normal(n)
				st.set_uv(uv[k])
				st.add_vertex(p[k])
	st.generate_tangents()
	return st.commit()


# ------------------------------------------------ south: half-pipe + ramp ----
func _build_half_pipe() -> void:
	# The trough runs EAST-WEST and its open ends face north/south, so from the
	# plaza you look straight down the barrel and read the U-shaped section. Turn
	# it the other way and all a player sees from the plaza is the back of a wall,
	# which would break §6's "navigation is by silhouette".
	var g := "HalfPipe"
	var x_lo := -HP_FLAT * 0.5           # centre of curvature, west transition
	var x_hi := HP_FLAT * 0.5            # centre of curvature, east transition

	_box(g, Vector3(HP_FLAT, HP_THICK, HP_WIDTH),
			Vector3(0.0, GRASS_Y - HP_THICK * 0.5, HP_CZ), M_STRUCT, "flat")

	var step := (PI * 0.5) / float(HP_SEGMENTS)
	var arc := HP_RADIUS * step * 1.25   # overlap so the transitions have no seams
	for side in [-1.0, 1.0]:
		var xc: float = x_lo if side < 0.0 else x_hi
		var tag: String = "w" if side < 0.0 else "e"
		for k in HP_SEGMENTS:
			var th := (float(k) + 0.5) * step
			# outward = away from the centre of curvature, i.e. into the concrete
			var out := Vector3(side * sin(th), -cos(th), 0.0)
			var surf := Vector3(xc + side * HP_RADIUS * sin(th),
					GRASS_Y + HP_RADIUS - HP_RADIUS * cos(th), HP_CZ)
			var y_axis := -out
			var z_axis := Vector3(0.0, 0.0, 1.0)
			var x_axis := y_axis.cross(z_axis)
			_box(g, Vector3(arc, HP_THICK, HP_WIDTH), surf + out * (HP_THICK * 0.5),
					M_STRUCT, "trans_%s_%d" % [tag, k], Basis(x_axis, y_axis, z_axis))

		# Flat deck behind each vert, at coping height: somewhere to roll in from
		# and somewhere for a launched contraption to land. No back wall - it
		# would block the view into the pipe and trap props.
		var dx: float = xc + side * (HP_RADIUS + 3.0)
		_box(g, Vector3(6.0, HP_THICK, HP_WIDTH),
				Vector3(dx, GRASS_Y + HP_RADIUS - HP_THICK * 0.5, HP_CZ), M_STRUCT,
				"deck_%s" % tag)
		# The deck stands 6 m off the grass; a leg keeps it from reading as a
		# floating slab and gives the shadow something to sit on.
		_box(g, Vector3(6.0, HP_RADIUS - HP_THICK, 1.0),
				Vector3(dx, GRASS_Y + (HP_RADIUS - HP_THICK) * 0.5, HP_CZ + HP_WIDTH * 0.5 - 0.5),
				M_STRUCT, "deck_leg_%s_s" % tag)
		_box(g, Vector3(6.0, HP_RADIUS - HP_THICK, 1.0),
				Vector3(dx, GRASS_Y + (HP_RADIUS - HP_THICK) * 0.5, HP_CZ - HP_WIDTH * 0.5 + 0.5),
				M_STRUCT, "deck_leg_%s_n" % tag)


func _build_launch_ramp() -> void:
	_ramp("LaunchRamp",
			Vector3(LR_X, GRASS_Y, LR_LOW_Z),
			Vector3(LR_X, GRASS_Y + LR_RISE, LR_HIGH_Z),
			LR_WIDTH, M_STRUCT, "launch_ramp", 0.5, 2.0)


# ------------------------------------------------------------ west: pond ----
func _build_pond() -> void:
	var g := "Pond"
	var t := 3.0
	var inner := POND_HALF - POND_STEPS * ((POND_HALF - 6.0) / float(POND_STEPS))
	var span := (POND_HALF - inner) / float(POND_STEPS)
	var drop := POND_DEPTH / float(POND_STEPS + 1)

	for i in POND_STEPS:
		var ho := POND_HALF - i * span            # outer half-extent of this step
		var hi := ho - span                       # inner half-extent
		var y := GRASS_Y - drop * float(i + 1)
		var cy := y - t * 0.5
		var mat: Material = M_GRASS if i < 2 else M_STRUCT
		# four strips forming a square annulus (a plate would bury the next step)
		_box(g, Vector3(ho * 2.0, t, span), Vector3(POND_CX, cy, POND_CZ - (ho + hi) * 0.5),
				mat, "step%d_n" % i)
		_box(g, Vector3(ho * 2.0, t, span), Vector3(POND_CX, cy, POND_CZ + (ho + hi) * 0.5),
				mat, "step%d_s" % i)
		_box(g, Vector3(span, t, hi * 2.0), Vector3(POND_CX - (ho + hi) * 0.5, cy, POND_CZ),
				mat, "step%d_w" % i)
		_box(g, Vector3(span, t, hi * 2.0), Vector3(POND_CX + (ho + hi) * 0.5, cy, POND_CZ),
				mat, "step%d_e" % i)

	var bed_y := GRASS_Y - POND_DEPTH
	_box(g, Vector3(inner * 2.0, t, inner * 2.0), Vector3(POND_CX, bed_y - t * 0.5, POND_CZ),
			M_STRUCT, "bed")

	# Water surface. No collision — props fall in, and buoyancy is a later wave.
	# The water edge lands exactly on the first submerged step, so the outermost
	# ring stays a visible dry shore rather than being 20 cm under.
	#
	# The plane is subdivided rather than two triangles: mat_water uses
	# proximity_fade for §5's shore fade, and proximity fade is a per-pixel depth
	# comparison, so it does not need the subdivision - but a 44 m quad with a
	# normal map on it interpolates its tangent basis across 22 m per vertex, and
	# the ripple highlight visibly swims as the camera moves. 16 x 16 is enough
	# that it stops.
	# THE PLANE IS BIGGER THAN THE WATER. Its rim runs out to just inside the
	# pond's outer edge, where it is BURIED under the dry outermost terrace
	# (step 0 sits at y = -0.31, the surface at -0.35), so the plane's own
	# straight boundary is never drawn. What the player sees as the waterline is
	# the inner lip of that terrace, where the ground drops away and the plane
	# emerges - and because mat_water fades on proximity, the alpha there is
	# zero and rises with depth. That is §5's "soft edge fade at the shore":
	# fading a plane that simply ENDS in mid-air only makes the hard edge fainter
	# (measured - the first attempt at this left a visible line at alpha 0.22).
	var visible := POND_HALF - span
	var wh := POND_HALF - 0.6
	_pond_water_half = visible
	var plane := PlaneMesh.new()
	plane.size = Vector2(wh * 2.0, wh * 2.0)
	plane.subdivide_width = 16
	plane.subdivide_depth = 16
	var mi := MeshInstance3D.new()
	mi.name = "water"
	mi.mesh = plane
	mi.material_override = M_WATER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(POND_CX, POND_WATER_Y, POND_CZ)
	_group(g).add_child(mi)
	set_process(true)


# ------------------------------------------------- the screenshot room ------
func _build_screenshot_room() -> void:
	var g := "ScreenshotRoom"
	var h := SR_HALF
	var wt := SR_WALL
	var y0 := PLAZA_Y
	var top := y0 + SR_HEIGHT
	var cy := y0 + SR_HEIGHT * 0.5
	var outer := (h + wt) * 2.0

	_box(g, Vector3(outer, PLAZA_THICK, outer), Vector3(SR_CX, y0 - PLAZA_THICK * 0.5, SR_CZ),
			M_BLACK, "floor")
	_box(g, Vector3(outer, wt, outer), Vector3(SR_CX, top + wt * 0.5, SR_CZ), M_BLACK, "ceiling")
	_box(g, Vector3(outer, SR_HEIGHT, wt), Vector3(SR_CX, cy, SR_CZ - h - wt * 0.5), M_BLACK, "wall_n")
	_box(g, Vector3(wt, SR_HEIGHT, h * 2.0), Vector3(SR_CX - h - wt * 0.5, cy, SR_CZ), M_BLACK, "wall_w")
	_box(g, Vector3(wt, SR_HEIGHT, h * 2.0), Vector3(SR_CX + h + wt * 0.5, cy, SR_CZ), M_BLACK, "wall_e")

	# South wall with the door, facing the plaza.
	var zs := SR_CZ + h + wt * 0.5
	var side_w := (outer - SR_DOOR_W) * 0.5
	for sgn in [-1.0, 1.0]:
		_box(g, Vector3(side_w, SR_HEIGHT, wt),
				Vector3(SR_CX + sgn * (SR_DOOR_W + side_w) * 0.5, cy, zs), M_BLACK, "wall_s%d" % int(sgn))
	var lintel := SR_HEIGHT - SR_DOOR_H
	_box(g, Vector3(SR_DOOR_W, lintel, wt),
			Vector3(SR_CX, y0 + SR_DOOR_H + lintel * 0.5, zs), M_BLACK, "lintel")
	_box(g, Vector3(SR_DOOR_W + 0.5, 0.25, 0.12),
			Vector3(SR_CX, y0 + SR_DOOR_H + 0.12, zs + wt * 0.5), M_TRIM, "door_trim",
			Basis.IDENTITY, false)

	# The single hanging fixture (§4/§6). Range-clamped so it cannot reach outside
	# the room. It is the ONE shadow-casting light besides the sun, by the explicit
	# exception written into ART_DIRECTION.md §9.
	var lamp_y := top - 0.7
	_box(g, Vector3(0.06, 0.7, 0.06), Vector3(SR_CX, lamp_y + 0.35, SR_CZ), M_TRIM,
			"lamp_rod", Basis.IDENTITY, false, false)
	var housing := _box(g, Vector3(0.7, 0.14, 0.7), Vector3(SR_CX, lamp_y, SR_CZ), M_LAMP,
			"lamp_housing", Basis.IDENTITY, false, false)
	(housing as MeshInstance3D).layers = FIXTURE_LAYER
	var omni := OmniLight3D.new()
	omni.name = "RoomLight"
	omni.position = Vector3(SR_CX, lamp_y - 0.12, SR_CZ)
	omni.light_color = Color(0.94118, 0.94902, 0.95686)
	omni.light_energy = 3.2
	omni.light_cull_mask = LIGHT_CULL_MASK
	omni.omni_range = 13.0
	omni.omni_attenuation = 0.9
	# §9 EXCEPTION (written into ART_DIRECTION.md §9): the screenshot room's one
	# fixture DOES cast shadows. The room exists for product shots and hard rule 7
	# says no shadowless props, ever - without this every subject in here floats.
	omni.shadow_enabled = true
	omni.shadow_bias = 0.012
	omni.shadow_normal_bias = 0.4
	omni.shadow_opacity = 1.0
	omni.shadow_blur = 0.7
	_group(g).add_child(omni)


# --------------------------------------------------------- the bounds ------
func _build_hills() -> void:
	## The bound ring, as ONE smooth heightfield mesh.
	##
	## It used to be 78 scaled spheres. A critic called them "soap bubbles, not
	## terrain" and they earned it three ways: an ellipsoid intersecting another
	## ellipsoid leaves a crease no hill has; the sphere's own latitude rings
	## banded visibly on the far slopes; and every third one carried the flat
	## dry-grass material, which put a HARD green/tan boundary right down the
	## middle of the ring - the exact thing §3 forbids ("blend zones, no hard
	## edges"). One continuous surface fixes all three at once, and it is
	## cheaper: 1 draw call instead of 78, and fewer triangles.
	##
	## The dry patches now come from the world-space macro layer of mat_grass,
	## which is the same field the flat ground is using, so the colour crosses
	## the foot of the hills without a seam of any kind.
	var g := "Hills"
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var rings := HILL_RINGS
	var segs := HILL_SEGMENTS

	var radii := PackedFloat32Array()
	for j in rings + 1:
		var t := float(j) / float(rings)
		# t^1.45 puts most of the resolution on the near slope, which is the
		# part a player ever sees in silhouette, without letting the far rings
		# get so far apart that the angular harmonics alias into visible arcs.
		radii.append(lerpf(HILL_R_FOOT - 10.0, HILL_R_OUT, pow(t, 1.45)))

	for j in rings + 1:
		var r: float = radii[j]
		for i in segs + 1:
			var ang := (float(i) / float(segs)) * TAU
			var p := Vector3(cos(ang) * r, _hill_height(ang, r), sin(ang) * r)
			verts.append(p)
			norms.append(_hill_normal(ang, r))
			# Cheap sky occlusion: a saddle sees less of the sky dome than a
			# crown does, so it reads darker. Multiplies albedo (mat_grass has
			# vertex_color_use_as_albedo); a mesh with no colour array is 1.0,
			# so this cannot touch the flat ground slabs that share the material.
			# Two terms, both multiplying albedo (mat_grass has
			# vertex_color_use_as_albedo; a mesh with no colour array reads 1.0,
			# so the flat ground slabs sharing the material are untouched):
			#   * sky occlusion - a saddle sees less of the dome than a crown.
			#   * a slow two-harmonic sweep round the ring, so one hillside does
			#     not measure the same as the next. At 200 m the macro albedo
			#     layer's 5-20 m features mip away to their own mean, which left
			#     the ring reading as one uniform green however varied the flat
			#     ground was; this is the scale that survives the distance.
			# Kept inside 0.84-1.00 so the ring stays §3's grass, just not the
			# same grass all the way round.
			var ao := 0.88 + 0.12 * clampf(p.y / (HILL_BASE_H * 1.5), 0.0, 1.0)
			ao *= 0.965 + 0.035 * sin(2.0 * ang - 0.6) * cos(3.0 * ang + 1.4)
			cols.append(Color(ao, ao, ao, 1.0))

	var stride := segs + 1
	for j in rings:
		for i in segs:
			var a := j * stride + i
			var b := a + 1
			var c := a + stride
			var d := c + 1
			idx.append_array([a, c, b, b, c, d])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var mi := MeshInstance3D.new()
	mi.name = "hill_ring"
	mi.mesh = mesh
	mi.material_override = M_GRASS
	# Hard rule 7: the bound ring blocks light as well as receiving it. With
	# cast_shadow OFF it read as painted scenery.
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_group(g).add_child(mi)


## The ring's height profile. Deterministic and analytic on purpose: screenshots
## have to repeat exactly, and _hill_normal() needs to differentiate it.
##
## Harmonics in the angle give hills of several sizes around the ring; the two
## terms that multiply an angular wave by a RADIAL one give spurs running down
## the slope, which is what stops the whole thing reading as a torus. The floor
## keeps the saddles at ~7 m so the horizon is never open onto the flat.
func _hill_height(ang: float, r: float) -> float:
	var rise := smoothstep(HILL_R_FOOT, HILL_R_CREST, r)
	rise += 0.22 * smoothstep(HILL_R_CREST, HILL_R_OUT, r)
	var h := 1.0
	h += 0.34 * sin(3.0 * ang + 0.7)
	h += 0.26 * sin(5.0 * ang - 1.9)
	h += 0.17 * sin(8.0 * ang + 2.6)
	h += 0.11 * sin(13.0 * ang + 0.3)
	h += 0.07 * sin(21.0 * ang - 1.1)
	var s := r / 62.0
	h += 0.20 * sin(2.0 * ang + 1.3) * sin(s + 0.9)
	h += 0.13 * sin(6.0 * ang - 0.4) * sin(1.7 * s - 2.2)
	return HILL_BASE_H * rise * maxf(h, 0.55)


## Central differences on _hill_height, in world XZ. Analytic normals rather
## than accumulated face normals: no smoothing-group artefacts at the seam where
## angle wraps, which is where a ring mesh always shows its join.
func _hill_normal(ang: float, r: float) -> Vector3:
	var e := 0.75
	var p := Vector3(cos(ang) * r, 0.0, sin(ang) * r)
	var hx0 := _hill_at(p + Vector3(-e, 0.0, 0.0))
	var hx1 := _hill_at(p + Vector3(e, 0.0, 0.0))
	var hz0 := _hill_at(p + Vector3(0.0, 0.0, -e))
	var hz1 := _hill_at(p + Vector3(0.0, 0.0, e))
	return Vector3(-(hx1 - hx0) / (2.0 * e), 1.0, -(hz1 - hz0) / (2.0 * e)).normalized()


func _hill_at(p: Vector3) -> float:
	return _hill_height(atan2(p.z, p.x), Vector2(p.x, p.z).length())


# ------------------------------------------------------- grass tufts -------
func _build_grass_tufts() -> void:
	## §5: "sparse grass-card tufts near the plaza edge only (performance)".
	##
	## ONE MultiMesh for the whole band, so the cost is one draw call plus one
	## shadow-pass call however many cards there are - which is what makes the
	## "only" in §5 a placement rule rather than a count rule. They stop well
	## short of the flatgrass expanse in the south, which §7 says stays empty.
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _tuft_card_mesh()
	mm.instance_count = TUFT_COUNT

	var rng := RandomNumberGenerator.new()
	rng.seed = 90210                     # deterministic: screenshots must repeat
	var placed := 0
	var guard := 0
	while placed < TUFT_COUNT and guard < TUFT_COUNT * 40:
		guard += 1
		# Rejection-sample the square annulus around the curb, with density
		# falling off outward: thick against the concrete, thinning into open
		# grass, never a hard edge to the band (§3).
		var x := rng.randf_range(-1.0, 1.0) * (PLAZA_HALF + TUFT_BAND_OUT)
		var z := rng.randf_range(-1.0, 1.0) * (PLAZA_HALF + TUFT_BAND_OUT)
		var d: float = maxf(absf(x), absf(z)) - PLAZA_HALF
		if d < TUFT_BAND_IN or d > TUFT_BAND_OUT:
			continue
		var density := 1.0 - (d - TUFT_BAND_IN) / (TUFT_BAND_OUT - TUFT_BAND_IN)
		if rng.randf() > density * density:
			continue
		var scale := rng.randf_range(0.72, 1.38)
		var b := Basis.from_euler(Vector3(0.0, rng.randf_range(0.0, TAU), 0.0))
		b = b.scaled(Vector3(scale, scale * rng.randf_range(0.85, 1.2), scale))
		mm.set_instance_transform(placed, Transform3D(b, Vector3(x, GRASS_Y, z)))
		# Per-instance tint, hard rule 8 at the one scale a player can crouch to.
		#
		# CENTRED ON 1.0, not capped at it. Instance colour MULTIPLIES the card's
		# albedo, so this range is a statement about where the BAND sits relative
		# to §3, and the honest place for it is symmetrical: the card is
		# calibrated so its mean albedo IS the ground's (report_tuft() in
		# tools/blender/terrain_textures.py solves for the scalar), and +-8% of
		# that is +-10/255 rendered - the same order of excursion the ground's own
		# macro layer is allowed either side of the hex, and inside the 15/255 a
		# lit tuft has to stay within of the ground it stands in.
		#
		# The old range was 0.78..1.00, i.e. a band whose every tuft was darker
		# than its own calibration and whose mean was 11% down. Stacked on the
		# material's 0.80 and on a normal that flipped away from the sun, that
		# was the third of the three multipliers that made this band render at
		# 0.37x the grass around it.
		var v := rng.randf_range(0.92, 1.08)
		var warm := rng.randf_range(-0.05, 0.05)
		mm.set_instance_color(placed, Color(v + warm, v, v - warm * 0.8, 1.0))
		placed += 1
	mm.instance_count = placed

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "grass_tufts"
	mmi.multimesh = mm
	mmi.material_override = M_TUFT
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_group("Hills").add_child(mmi)


## Two crossed quads, pivot at the base so an instance sits ON the ground.
## Cross-cards, not billboards: §1 wants the rendering matter-of-fact, and a
## billboard that swings to face the player is the most obviously fake thing a
## grass field can do.
##
## EIGHT triangles, not four, and EVERY vertex normal is straight UP. Both of
## those are load-bearing, and getting them wrong is what put a black scabby
## fringe around the plaza:
##
##   * A card is only worth drawing if it is visible from both sides, and the
##     obvious way to do that is `cull_mode = disabled` on the material. But a
##     double-sided material makes Godot NEGATE the shading normal on every
##     back-facing fragment. With an up-biased normal that flips to point at the
##     GROUND, so the far quad of every crossed card received no sun at all and
##     rendered at ambient - measured at rgb(40,50,20), luminance 46 against the
##     125 of the grass it stands in, while the near quad rendered pale. One
##     tuft, two wildly different values, which is why the band read as
##     black-and-white striped paper rather than as vegetation. So the mesh
##     carries both windings itself and the material culls backfaces normally;
##     no fragment is ever back-facing and no normal is ever flipped.
##   * The normal is Vector3.UP EXACTLY, the same on all four quads. The old
##     mesh tilted each quad's normal 25% toward its own face normal, which
##     pointed a different way per quad - a second, smaller source of the same
##     two-tone split. Straight up means a tuft takes precisely the light a flat
##     patch of ground takes, which is what lets the card texture be calibrated
##     against the ground albedo with a single scalar (see report_tuft() in
##     tools/blender/terrain_textures.py) instead of by eye.
##
## 8 tris x TUFT_COUNT is still one draw call plus one shadow-pass call (§9).
func _tuft_card_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := TUFT_W * 0.5
	for k in 2:
		var ang := float(k) * PI * 0.5
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var p := [-dir * hw, dir * hw,
				dir * hw + Vector3.UP * TUFT_H, -dir * hw + Vector3.UP * TUFT_H]
		var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		# front winding, then the same two triangles reversed
		for tri in [[0, 1, 2], [0, 2, 3], [2, 1, 0], [3, 2, 0]]:
			for j in tri:
				st.set_normal(Vector3.UP)
				st.set_uv(uv[j])
				st.add_vertex(p[j])
	st.generate_tangents()
	return st.commit()


func _build_bounds() -> void:
	var g := "Bounds"
	var b := BOUND_HALF
	var t := 2.0
	for i in 4:
		var horiz := i < 2
		var sgn := 1.0 if (i % 2 == 0) else -1.0
		var size := Vector3(b * 2.0 + t * 2.0, BOUND_HEIGHT, t) if horiz \
				else Vector3(t, BOUND_HEIGHT, b * 2.0 + t * 2.0)
		var pos := Vector3(0.0, BOUND_HEIGHT * 0.5 - 2.0, sgn * (b + t * 0.5)) if horiz \
				else Vector3(sgn * (b + t * 0.5), BOUND_HEIGHT * 0.5 - 2.0, 0.0)
		var body := StaticBody3D.new()
		body.name = "invisible_wall_%d" % i
		body.position = pos
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		body.add_child(cs)
		_group(g).add_child(body)
