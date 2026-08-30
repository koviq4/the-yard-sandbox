extends ToolScenario
## THE CONSTRUCTION KIT — the module, the pieces, and a building made out of them.
##
## The player asked for this in as many words: *"I should also be able to build
## homes / construction stuff as well."* The library had 93 props and not one of
## them was part of a BUILDING, and nothing snapped into place.
##
## `tools/blender/props_build.py` ships fifteen pieces and this file is the fence
## around the one thing that makes them a kit rather than fifteen more props:
##
##     **MODULE = 1.00 m in plan; EVERY extent is a whole number of 0.25 m;
##       WALL_T = SLAB_T = POST = 0.25 m; WALL_H = 2.75 m; STOREY = 3.00 m.**
##
## Section A audits every piece against that, plus mass, collider and CCD, the
## way `props_meta` audits the whole library. Section B proves the module is
## REAL — that a storey assembled at the module's own coordinates comes out with
## zero gap at every joint, because if the arithmetic does not close then no
## amount of snapping will. Section C walks the player through the doorway,
## which is the check a box collider cannot pass. Sections D..F build a shed with
## the game's own tools and the build snap, weld it and hit it.

const MODULE := 1.00
const MINOR := 0.25             ## §2 hard rule 3's minor graduation
const WALL_T := 0.25
const WALL_H := 2.75
const SLAB_T := 0.25
const STOREY := WALL_H + SLAB_T
const DOOR_W := 1.00
const DOOR_H := 2.00

const PIECES := ["prop_build_wall", "prop_build_wall_half", "prop_build_wall_low",
	"prop_build_door", "prop_build_window", "prop_build_wall_metal",
	"prop_build_floor", "prop_build_floor_half", "prop_build_slab",
	"prop_build_post", "prop_build_lintel", "prop_build_stair",
	"prop_build_ramp", "prop_build_roof", "prop_build_railing"]

## Flush means flush. A joint wider than this is a seam a player would see.
const FLUSH_TOL := 0.005

var _mass_table: Array = []


func run() -> void:
	await boot()
	await a_the_module()
	await b_the_module_is_real()
	await c_you_can_walk_through_the_doorway()
	await d_the_family_in_one_frame()
	await e_build_a_shed()
	await f_weld_it_and_hit_it()
	await g_what_a_building_costs()
	note("construction complete")


# =====================================================================
#  A. every piece, against the module
# =====================================================================
func a_the_module() -> void:
	note("--- A. the module ----------------------------------------------------")
	var fam := Props.props_in_family("build")
	check("there is a `build` family and it is the whole kit",
			fam.size() == PIECES.size(),
			"%d pieces: %s" % [fam.size(), ", ".join(fam)])
	var missing: Array = []
	for id in PIECES:
		if not Props.has_prop(id):
			missing.append(id)
	if not check("every piece the kit promises is registered", missing.is_empty(),
			", ".join(missing)):
		return

	var off_grid: Array = []
	var bad_mass: Array = []
	var bad_bounds: Array = []
	var bad_shadow: Array = []
	var bad_mat: Array = []
	var no_ccd: Array = []
	var thinnest := 9.9
	for id in PIECES:
		var m := Props.prop_meta(id)
		var sz: Array = m["size"]
		# --- EVERY EXTENT IS A WHOLE NUMBER OF 0.25 m ----------------------
		for i in 3:
			var v := float(sz[i])
			if absf(v / MINOR - roundf(v / MINOR)) > 1e-4:
				off_grid.append("%s axis %d = %.4f" % [id, i, v])
		# --- mass is density x measured volume, never typed in -------------
		var implied := float(m["mass"]) / maxf(float(m["volume"]), 1e-9)
		var densities := {"wood": 480.0, "metal": 2400.0, "plastic": 320.0,
				"concrete": 1900.0}
		var want_density: float = densities[String(m["material"])]
		if absf(implied - want_density) > 1.0:
			bad_mass.append("%s implies %.0f kg/m3" % [id, implied])
		_mass_table.append("%-24s %-8s %8.2f kg  %s"
				% [id.trim_prefix("prop_build_"), m["material"], float(m["mass"]),
				str(sz)])

		# --- the real body -------------------------------------------------
		var body := Props.spawn(id, Transform3D(Basis.IDENTITY,
				Vector3(0.0, 500.0, 0.0)))
		body.freeze = true
		var mi: MeshInstance3D = body.get_node_or_null("mesh")
		if mi == null or mi.mesh == null:
			bad_bounds.append("%s has no mesh" % id)
			body.queue_free()
			continue
		if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			bad_shadow.append(id)
		# §5's material set, shared — the SAME object every other prop of that
		# kind is wearing, not a copy.
		if mi.material_override != Props.shared_material(String(m["material"])):
			bad_mat.append(id)
		var mesh_box := _xform_aabb(mi.mesh.get_aabb(), mi.transform)
		var col: Variant = _collider_aabb(body)
		if col == null:
			bad_bounds.append("%s has no collider" % id)
		else:
			var why := _bounds_mismatch(col as AABB, mesh_box)
			if why != "":
				bad_bounds.append("%s: %s" % [id, why])
		var limb := Props.min_collider_limb(id)
		thinnest = minf(thinnest, limb)
		if limb < Props.CCD_MIN_LIMB and not body.continuous_cd:
			no_ccd.append("%s limb %.3f m" % [id, limb])
		body.queue_free()
	await frames(2)

	check("EVERY piece's bounding box is a whole number of 0.25 m on every axis",
			off_grid.is_empty(), "; ".join(off_grid))
	check("every piece's mass is its density x its measured mesh volume",
			bad_mass.is_empty(), "; ".join(bad_mass))
	check("every piece's collider bounds match its mesh bounds",
			bad_bounds.is_empty(), "; ".join(bad_bounds))
	check("every piece casts a shadow (hard rule 7)", bad_shadow.is_empty(),
			", ".join(bad_shadow))
	check("every piece wears the SHARED §5 material for its kind (§9)",
			bad_mat.is_empty(), ", ".join(bad_mat))
	# THE CCD GATE IS EXACTLY WHAT THIS FAMILY IS FOR: a 0.25 m panel is thinner
	# than a 9.5 m fall's physics step (0.227 m is one step at 60 Hz), which is
	# the case `Props.CCD_MIN_LIMB` was measured for.
	check("every thin piece is armed with continuous collision (the CCD gate)",
			no_ccd.is_empty(), "unarmed: %s" % ", ".join(no_ccd))
	note("    thinnest collider limb in the kit: %.3f m, against the %.2f m gate"
			% [thinnest, Props.CCD_MIN_LIMB])

	# --- the module's own relations, stated as checks ---------------------
	var wall := Props.prop_meta("prop_build_wall")["size"] as Array
	var door := Props.prop_meta("prop_build_door")["size"] as Array
	var win := Props.prop_meta("prop_build_window")["size"] as Array
	var floor_ := Props.prop_meta("prop_build_floor")["size"] as Array
	var slab := Props.prop_meta("prop_build_slab")["size"] as Array
	var post := Props.prop_meta("prop_build_post")["size"] as Array
	check("a wall panel is one module x one module x one storey-of-wall",
			is_equal_approx(float(wall[0]), 2.0 * MODULE)
			and is_equal_approx(float(wall[1]), WALL_H)
			and is_equal_approx(float(wall[2]), WALL_T),
			"%s" % [wall])
	check("the doorway and the window ARE wall panels — same box, to the mm",
			Vector3(door[0], door[1], door[2]).is_equal_approx(
					Vector3(wall[0], wall[1], wall[2]))
			and Vector3(win[0], win[1], win[2]).is_equal_approx(
					Vector3(wall[0], wall[1], wall[2])),
			"door %s, window %s, wall %s" % [door, win, wall])
	check("a floor deck, a concrete slab, a wall and a post share ONE thickness",
			is_equal_approx(float(floor_[1]), WALL_T)
			and is_equal_approx(float(slab[1]), WALL_T)
			and is_equal_approx(float(post[0]), WALL_T)
			and is_equal_approx(float(post[2]), WALL_T),
			"deck %.3f, slab %.3f, post %.3f x %.3f, wall %.3f"
			% [float(floor_[1]), float(slab[1]), float(post[0]), float(post[2]),
			float(wall[2])])
	check("a wall plus its floor IS the storey, exactly 3 modules",
			is_equal_approx(WALL_H + SLAB_T, 3.0 * MODULE)
			and is_equal_approx(float(post[1]), WALL_H),
			"%.3f + %.3f = %.3f m, post %.3f m tall"
			% [WALL_H, SLAB_T, STOREY, float(post[1])])
	var stair := Props.prop_meta("prop_build_stair")["size"] as Array
	var ramp := Props.prop_meta("prop_build_ramp")["size"] as Array
	check("the stair flight and the build ramp are the SAME box, so they swap",
			Vector3(stair[0], stair[1], stair[2]).is_equal_approx(
					Vector3(ramp[0], ramp[1], ramp[2]))
			and is_equal_approx(float(stair[1]) * 3.0, STOREY),
			"stair %s, ramp %s; three of either climbs %.2f m"
			% [stair, ramp, float(stair[1]) * 3.0])

	# --- the openings are HOLES, in the collider as well ------------------
	for id in ["prop_build_door", "prop_build_window"]:
		var spec: Dictionary = Props.prop_meta(id)["collision"]
		check("%s collides as a compound, not as one box" % id,
				String(spec.get("shape", "")) == "compound",
				String(spec.get("shape", "")))
	# The clear opening, measured off the collider parts rather than asserted
	# from the Blender constants: the two jambs' inner faces.
	var clear := _door_clear_width()
	check("the doorway's clear opening is %.2f m — wider than the player" % DOOR_W,
			absf(clear - DOOR_W) < 0.01
			and clear > Player.CAPSULE_RADIUS * 2.0 + 0.2,
			"%.3f m clear against a %.2f m capsule" % [clear,
			Player.CAPSULE_RADIUS * 2.0])

	note("--- the kit, by weight -----------------------------------------------")
	for row in _mass_table:
		note("    " + row)


# =====================================================================
#  B. the module is REAL: a storey assembled on its own coordinates
# =====================================================================
## Arithmetic before gestures. If two decks laid at their own module spacing do
## not butt to zero, then no snapping in the world will make a building out of
## them — so this measures the JOINTS of a hand-laid storey, with the pieces
## frozen so the answer is the geometry and not the solver.
func b_the_module_is_real() -> void:
	note("--- B. two decks, a wall on them, a storey above ----------------------")
	await clear_props()
	var y0 := Yard.PLAZA_Y + SLAB_T * 0.5
	var a := await _pin("prop_build_floor", Vector3(-1.0, y0, 0.0))
	var b := await _pin("prop_build_floor", Vector3(1.0, y0, 0.0))
	var seam := _gap(a, b, Vector3.RIGHT)
	check("two floor decks laid one module apart butt with NO seam",
			absf(seam) <= FLUSH_TOL, "%.5f m between their facing edges" % seam)

	# A wall standing on the deck, its outer face flush with the deck's edge.
	var deck_top := y0 + SLAB_T * 0.5
	var w := await _pin("prop_build_wall",
			Vector3(-1.0, deck_top + WALL_H * 0.5, -1.0 + WALL_T * 0.5))
	var stand := absf((w.global_position.y - WALL_H * 0.5) - deck_top)
	check("a wall stands on the deck with no gap under it",
			stand <= FLUSH_TOL, "%.5f m between the wall's foot and the deck top"
			% stand)
	var face := absf((w.global_position.z - WALL_T * 0.5) - (-1.0))
	check("...and its outer face is flush with the deck's own edge",
			face <= FLUSH_TOL, "%.5f m" % face)

	# The next storey: the same deck, exactly STOREY above the first.
	var c := await _pin("prop_build_floor", Vector3(-1.0, y0 + STOREY, 0.0))
	var head := (c.global_position.y - SLAB_T * 0.5) - (w.global_position.y + WALL_H * 0.5)
	check("the storey closes: the next floor lands exactly on the wall head",
			absf(head) <= FLUSH_TOL,
			"%.5f m between the wall head and the soffit above" % head)
	note("    a storey is +%.3f m and nothing else" % STOREY)

	# A doorway panel dropped into the same hole as a wall panel.
	var d := await _pin("prop_build_door",
			Vector3(1.0, deck_top + WALL_H * 0.5, -1.0 + WALL_T * 0.5))
	var side := _gap(w, d, Vector3.RIGHT)
	check("a doorway panel drops into the wall run with no seam either side",
			absf(side) <= FLUSH_TOL, "%.5f m" % side)
	await stand_and_look(Vector3(6.0, Yard.PLAZA_Y + 1.6, 7.0),
			Vector3(0.0, deck_top + 1.2, 0.0))
	await shot("b01_one_storey_by_arithmetic")


# =====================================================================
#  C. a doorway you can walk through
# =====================================================================
## The check a box collider cannot pass, and the reason the panel is a compound.
func c_you_can_walk_through_the_doorway() -> void:
	note("--- C. through the door ----------------------------------------------")
	await clear_props()
	var y := Yard.PLAZA_Y + WALL_H * 0.5
	var panel := await _pin("prop_build_door", Vector3(0.0, y, 0.0))
	# Stand square to the panel, two metres back, and walk.
	await stand_and_look(Vector3(0.0, Yard.PLAZA_Y + 0.05, 2.5),
			Vector3(0.0, Yard.PLAZA_Y + 1.2, -6.0))
	var z0 := player.global_position.z
	await shot("c01_facing_the_doorway")
	await key(KEY_W, true)
	await wait(2.2)
	await key(KEY_W, false)
	await frames(4)
	var z1 := player.global_position.z
	check("the player walks THROUGH the doorway",
			z1 < -0.6 and absf(player.global_position.x) < 0.6,
			"z %.2f -> %.2f, x %.2f" % [z0, z1, player.global_position.x])
	await shot("c02_through_it")

	# ...and the panel itself is still a wall: the same walk into its solid half.
	await stand_and_look(Vector3(-0.75, Yard.PLAZA_Y + 0.05, 2.5),
			Vector3(-0.75, Yard.PLAZA_Y + 1.2, -6.0))
	var z2 := player.global_position.z
	await key(KEY_W, true)
	await wait(2.2)
	await key(KEY_W, false)
	await frames(4)
	check("...and is stopped dead by the wall beside it — it is not a doorway "
			+ "everywhere", player.global_position.z > 0.1,
			"walked from z=%.2f to z=%.2f" % [z2, player.global_position.z])
	if is_instance_valid(panel):
		panel.queue_free()
	await frames(2)


# =====================================================================
#  D. the whole kit in one frame
# =====================================================================
func d_the_family_in_one_frame() -> void:
	note("--- D. the contact sheet ---------------------------------------------")
	await clear_props()
	var made: Array = []
	var x := -13.0
	for id in PIECES:
		var m := Props.prop_meta(id)
		var sz: Array = m["size"]
		var b := Props.spawn(id, Transform3D(Basis.IDENTITY,
				Vector3(x + float(sz[0]) * 0.5, Yard.PLAZA_Y + float(m["half_height"]) + 0.02, 0.0)))
		made.append(b)
		x += float(sz[0]) + 0.6
	await frames(4)
	for b in made:
		b.linear_velocity = Vector3.ZERO
		b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		b.freeze = true
	await frames(4)
	check("all %d pieces stand up on the plaza" % PIECES.size(),
			made.size() == PIECES.size(), "%d spawned" % made.size())
	await stand_and_look(Vector3(0.0, Yard.PLAZA_Y + 4.5, 17.0),
			Vector3(0.0, Yard.PLAZA_Y + 1.2, 0.0))
	await shot("d01_the_construction_kit")


# =====================================================================
#  E. A SHED, BUILT WITH THE GAME'S OWN TOOLS
# =====================================================================
## Not spawned at computed transforms — CARRIED and PINNED, through the real
## Grip Beam, the real build snap and the real right mouse button, exactly as a
## player does it. Section B proved the arithmetic closes; this proves the
## GESTURE closes, which is a different claim and the one that matters.
##
## THE SHED. A 2.50 m square outside, 2.00 m clear inside, 2.75 m to the eaves:
##
##     * a 2.00 x 2.00 m floor deck on the plaza at the origin, put down on the
##       WORLD grid because it is the first piece and there is nothing to snap
##       to yet;
##     * four wall panels, each set FLUSH AGAINST ONE EDGE FACE OF THE DECK, so
##       they stand on the plaza around it with their inner faces on its edges.
##       One of them is the doorway panel;
##     * a corner post in one of the four 0.25 m holes the corners leave — which
##       is the piece that hole was designed for;
##     * the gable roof unit on the wall heads.
##
## FOUR 2.00 m PANELS CANNOT ENCLOSE A 2.00 m ROOM WITHOUT LEAVING THOSE CORNER
## HOLES, and that is arithmetic rather than a shortcoming: laid on a 2.50 m ring
## they meet edge to edge at each corner with a 0.25 x 0.25 m gap, which is
## exactly one wall thickness — one corner post. It is the same reason the roof
## unit is 2.50 m and not 2.00.
const SHED_HALF := 1.0                  ## the deck: 2.00 x 2.00 m
const SHED_RING := 1.125                ## a wall's centreline, deck edge + T/2
const EAVES := 2.75

var _deck: RigidBody3D
var _walls: Array[RigidBody3D] = []
var _post: RigidBody3D
var _roof: RigidBody3D
var _members: Array = []


func e_build_a_shed() -> void:
	note("--- E. a shed, built with the beam and the build snap ------------------")
	await clear_props()
	await pick_tool("Grip Beam")
	if beam.place_snapping():
		await tap(KEY_G)
	await frames(4)

	# --- 1. the floor, on the world grid ----------------------------------
	_deck = await _carry_and_pin("prop_build_floor", 0.0,
			Vector3(5.0, 0.0, 5.0),
			Vector3(4.5, Yard.PLAZA_Y + 0.05, 4.5),
			Vector3(0.0, Yard.PLAZA_Y, 0.0), "ground", null, false,
			Vector3(0.0, Yard.PLAZA_Y + SLAB_T * 0.5 + GripBeam.SNAP_SEAM, 0.0))
	if not check("the floor deck is down", _deck != null):
		return
	var d := _deck.global_position
	note("    the deck landed at %s" % [d])
	check("...on the plaza, on the metre grid",
			absf(d.y - (Yard.PLAZA_Y + SLAB_T * 0.5)) <= FLUSH_TOL
			and _on_lattice(d.x) <= FLUSH_TOL and _on_lattice(d.z) <= FLUSH_TOL,
			"y=%.4f (want %.4f, the 2 mm seam included), x %.4f and z %.4f off "
			% [d.y, Yard.PLAZA_Y + SLAB_T * 0.5, _on_lattice(d.x), _on_lattice(d.z)]
			+ "the 0.25 m lattice")

	# --- 2. four walls, each flush against one edge of the deck -----------
	# Each is aimed at the middle of the deck's own edge face, from outside it.
	var plan := [
		{"id": "prop_build_wall", "yaw": 0.0, "n": Vector3.FORWARD},
		{"id": "prop_build_wall", "yaw": 90.0, "n": Vector3.RIGHT},
		{"id": "prop_build_wall", "yaw": 0.0, "n": Vector3.BACK},
		{"id": "prop_build_door", "yaw": 90.0, "n": Vector3.LEFT},
	]
	for i in plan.size():
		var p: Dictionary = plan[i]
		var n: Vector3 = p["n"]
		# Read off where the deck ACTUALLY landed rather than where it was asked
		# to: this section is about the tool's answers, so nothing downstream may
		# assume an answer upstream did not give.
		var face := _deck.global_position + n * SHED_HALF
		var start := n * 7.0 + n.cross(Vector3.UP) * 2.0
		start.y = 0.0
		var at := face + n * 3.6
		at.y = Yard.PLAZA_Y + 0.05
		# Where this panel belongs: its inner face on the deck's edge (the 2 mm
		# seam included) and its foot on the plaza, level with the deck's own
		# underside.
		var want := _deck.global_position + n * (SHED_HALF + WALL_T * 0.5
				+ GripBeam.SNAP_SEAM)
		want.y = _deck.global_position.y - SLAB_T * 0.5 + WALL_H * 0.5
		var w := await _carry_and_pin(String(p["id"]), deg_to_rad(float(p["yaw"])),
				start, at, face, "face", _deck, false, want)
		if w != null:
			_walls.append(w)
	if not check("all four walls are up", _walls.size() == 4,
			"%d of 4" % _walls.size()):
		return

	# --- 3. a corner post in the hole four panels leave -------------------
	# Aimed at the end face of the first wall, in the corner it shares with the
	# second — the 0.25 m gap the module says is exactly a post.
	var w0 := _walls[0]
	var corner := w0.global_position + Vector3.RIGHT * (WALL_W * 0.5)
	corner.y = Yard.PLAZA_Y + 1.3
	var post_at := corner + Vector3(3.4, 0.0, 0.0)
	post_at.y = Yard.PLAZA_Y + 0.05
	var want_post := w0.global_position
	want_post.x += WALL_W * 0.5 + WALL_T * 0.5 + GripBeam.SNAP_SEAM
	_post = await _carry_and_pin("prop_build_post", 0.0,
			Vector3(6.0, 0.0, -6.0), post_at, corner, "face", w0, false, want_post)
	check("a corner post drops into the hole the four panels leave",
			_post != null, "%s" % [_post])

	# --- 4. the roof ------------------------------------------------------
	# THE ONE PLACEMENT THAT NEEDS THE BUILDER OFF THE GROUND. A wall head is a
	# horizontal face 2.95 m up and a ray from a 1.75 m eye can never reach the
	# top of it — in the game you would stand on something (the kit ships stairs
	# and a ramp for exactly that); the rig holds the player at that height
	# instead, because this section is about the SNAP and not about ladders. It
	# is a real wrinkle and it is written up in the handoff.
	var head := _walls[0].global_position
	head.y = _walls[0].global_position.y + _half_along(_walls[0], Vector3.UP)
	var roof_h: float = float((Props.prop_meta("prop_build_roof")["size"] as Array)[1])
	var want_roof := Vector3(_deck.global_position.x,
			head.y + roof_h * 0.5 + GripBeam.SNAP_SEAM, _deck.global_position.z)
	_roof = await _carry_and_pin("prop_build_roof", 0.0,
			Vector3(0.0, 0.0, -5.0),
			head + Vector3(0.0, 2.2, -3.4), head, "face", _walls[0], true,
			want_roof, head + Vector3(0.0, 2.2, 0.0))
	check("the roof is on", _roof != null, "%s" % [_roof])

	_members = [_deck, _post, _roof]
	for w in _walls:
		_members.append(w)
	_members = _members.filter(func(b): return b != null and is_instance_valid(b))
	await _measure_the_shed("as built")
	await _shed_portrait("e01")


## Every joint in the finished shed, measured rather than assumed.
func _measure_the_shed(label: String) -> void:
	note("    --- the joints, %s ---" % label)
	var worst_deck := 0.0
	var worst_foot := 0.0
	var worst_square := 0.0
	for w in _walls:
		if not is_instance_valid(w):
			continue
		# the wall's inner face against the deck's matching edge
		var n := (w.global_position - _deck.global_position)
		n.y = 0.0
		n = _cardinal(n)
		var g := absf((w.global_position - n * _half_along(w, n)).dot(n)
				- (_deck.global_position + n * _half_along(_deck, n)).dot(n))
		worst_deck = maxf(worst_deck, g)
		worst_foot = maxf(worst_foot,
				absf((w.global_position.y - _half_along(w, Vector3.UP)) - Yard.PLAZA_Y))
		worst_square = maxf(worst_square, GripBeam.out_of_square(
				w.global_basis, _deck.global_basis.orthonormalized()))
	check("[%s] every wall's inner face is FLUSH with the deck's edge" % label,
			worst_deck <= FLUSH_TOL, "worst joint %.5f m" % worst_deck)
	check("[%s] every wall stands on the plaza with no gap under it" % label,
			worst_foot <= FLUSH_TOL, "worst foot %.5f m" % worst_foot)
	check("[%s] every wall is square with the floor it stands on" % label,
			worst_square <= 1.0, "worst %.4f deg" % worst_square)

	# the four wall heads are one level line, which is what a roof needs
	var lo := 1e9
	var hi := -1e9
	for w in _walls:
		if not is_instance_valid(w):
			continue
		var top: float = w.global_position.y + _half_along(w, Vector3.UP)
		lo = minf(lo, top)
		hi = maxf(hi, top)
	check("[%s] the four wall heads are one level line" % label,
			hi - lo <= FLUSH_TOL, "%.5f m between the highest and the lowest"
			% (hi - lo))

	# the ring really is 2.50 m square outside — the module, in the world
	var ex := _ring_extent(Vector3.RIGHT)
	var ez := _ring_extent(Vector3.BACK)
	# ...plus one 2 mm seam on each side, which is the snap's own standoff and is
	# in the number on purpose rather than hidden in a tolerance.
	var want_ring := 2.0 * SHED_RING + WALL_T + 2.0 * GripBeam.SNAP_SEAM
	check("[%s] the four panels enclose a %.3f m square, to the millimetre"
			% [label, want_ring],
			absf(ex - want_ring) <= FLUSH_TOL and absf(ez - want_ring) <= FLUSH_TOL,
			"%.4f x %.4f m outside" % [ex, ez])

	if is_instance_valid(_post):
		var pw := _corner_fit()
		check("[%s] the corner post fills the hole with no daylight either side"
				% label, pw <= FLUSH_TOL * 2.0,
				"worst %.5f m of gap beside the post" % pw)
	if is_instance_valid(_roof):
		var seat: float = (_roof.global_position.y - _half_along(_roof, Vector3.UP)) \
				- (_walls[0].global_position.y + _half_along(_walls[0], Vector3.UP))
		check("[%s] the roof sits FLUSH on the wall heads" % label,
				absf(seat) <= FLUSH_TOL, "%.5f m" % seat)
		var over := absf(_roof.global_position.x - _deck.global_position.x) \
				+ absf(_roof.global_position.z - _deck.global_position.z)
		check("[%s] ...and centred over the room, not hanging off it" % label,
				over <= FLUSH_TOL * 2.0, "%.5f m off centre" % over)


func _shed_portrait(tag: String) -> void:
	# From outside, from the doorway side, and from within.
	await stand_and_look(Vector3(5.2, Yard.PLAZA_Y + 1.7, 5.2),
			Vector3(0.0, Yard.PLAZA_Y + 1.6, 0.0))
	await shot("%s_the_shed_from_outside" % tag)
	await stand_and_look(Vector3(-5.6, Yard.PLAZA_Y + 1.6, 0.0),
			Vector3(0.0, Yard.PLAZA_Y + 1.4, 0.0))
	await shot("%s_the_doorway" % tag)
	await stand_and_look(Vector3(0.55, Yard.PLAZA_Y + 1.6, 0.55),
			Vector3(-0.9, Yard.PLAZA_Y + 1.9, -0.9))
	await shot("%s_from_inside" % tag)


# =====================================================================
#  F. weld it, thaw it, and hit it
# =====================================================================
func f_weld_it_and_hit_it() -> void:
	note("--- F. welded, thawed, and hit ---------------------------------------")
	if _members.size() < 6:
		check("there is a shed to weld", false, "%d members" % _members.size())
		return
	if not await pick_tool("Weld"):
		check("the Weld tool is on the belt", false, mount.active_name())
		return
	var before := constraints_of("weld")
	var welds := 0
	for w in _walls:
		if await _weld_pair(_deck, w):
			welds += 1
	if is_instance_valid(_post):
		if await _weld_pair(_walls[0], _post):
			welds += 1
	if is_instance_valid(_roof):
		if await _weld_pair(_walls[0], _roof):
			welds += 1
	check("every piece is welded to its neighbour",
			constraints_of("weld") - before == welds and welds >= 6,
			"%d welds made" % welds)
	var root := GripBeam.weld_root_of(_deck)
	var group := 0
	for m in _members:
		if GripBeam.weld_root_of(m) == root:
			group += 1
	check("...and the shed is ONE body as far as the solver is concerned",
			group == _members.size(), "%d of %d members on one weld root"
			% [group, _members.size()])

	# --- thaw it: it has to stand up on its own ---------------------------
	await pick_tool("Grip Beam")
	if await aim_from_ring(_deck as RigidBody3D, 5.0):
		await tap(KEY_R)
	await frames(6)
	var rest := await at_rest(_members, 8.0)
	check("the shed stands up on its own once it is thawed",
			rest.get("ok", false), Scenario.rest_text(rest))
	await _measure_the_shed("thawed")

	# --- and then hit it --------------------------------------------------
	# A 155 kg steel ball at 16 m/s into the wall beside the doorway. The claim
	# is not that a shed is immovable; it is that it stays a shed.
	var marks := {}
	for m in _members:
		marks[m] = _deck.global_transform.affine_inverse() * (m as Node3D).global_transform
	var ball := Props.spawn("prop_sphere_metal", Transform3D(Basis.IDENTITY,
			Vector3(0.0, Yard.PLAZA_Y + 1.4, 9.0)))
	await frames(2)
	ball.linear_velocity = Vector3(0.0, 0.0, -16.0)
	await wait(1.6)
	var after := await at_rest(_members, 10.0)
	var worst := 0.0
	var lost := 0
	for m in _members:
		if not is_instance_valid(m):
			lost += 1
			continue
		if GripBeam.weld_root_of(m) != GripBeam.weld_root_of(_deck):
			lost += 1
		var now := _deck.global_transform.affine_inverse() * (m as Node3D).global_transform
		worst = maxf(worst, (now.origin - (marks[m] as Transform3D).origin).length())
	note("    the shed moved %.3f m and turned %.2f deg where it was hit"
			% [_deck.global_position.distance_to(Vector3(0.0, _deck.global_position.y, 0.0)),
			GripBeam.out_of_square(_deck.global_basis)])
	check("nothing came off the shed when it was hit",
			lost == 0 and worst <= 0.002,
			"%d members loose, worst member moved %.5f m relative to the floor"
			% [lost, worst])
	check("...and it comes back to rest as one thing",
			after.get("ok", false), Scenario.rest_text(after))
	await stand_and_look(Vector3(5.2, Yard.PLAZA_Y + 1.7, 5.2),
			_deck.global_position + Vector3(0.0, 1.4, 0.0))
	await shot("f01_after_the_hit")
	if is_instance_valid(ball):
		ball.queue_free()


func _weld_pair(a: Node, b: Node) -> bool:
	var before := constraints_of("weld")
	if not await click_prop(a as RigidBody3D, 5.0):
		return false
	if not await click_prop(b as RigidBody3D, 5.0):
		return false
	await frames(4)
	return constraints_of("weld") == before + 1


# =====================================================================
#  G. what a building costs (§9)
# =====================================================================
## §9's budget is 60 fps at 1600x900 with 150+ active props, and a house is a
## lot of props — so the question this answers is not "does the game still run"
## (it is vsync-locked at 16.67 ms and would answer yes to anything) but "does a
## construction piece cost more than the prop it replaces". It is therefore
## measured as a RATIO against 150 of the library's own wooden crates, in the
## same launch, on the same camera, both raining onto the same plaza. A bar
## against 16.67 ms would be a bar against the display.
func g_what_a_building_costs() -> void:
	note("--- G. the frame budget ----------------------------------------------")
	await stand_and_look(Vector3(9.0, Yard.PLAZA_Y + 1.7, 9.0),
			Vector3(0.0, Yard.PLAZA_Y + 1.4, 0.0))
	var one := await _perf(3.0)
	note("    one welded shed (%d pieces) standing in frame: p50 %.2f ms, p95 %.2f ms"
			% [_members.size(), one["p50"], one["p95"]])

	var crates := await _rain(["prop_crate_wood"], "150 wooden crates")
	var kit := await _rain(PIECES, "150 construction pieces")
	var r50 := float(kit["p50"]) / maxf(float(crates["p50"]), 0.001)
	var r95 := float(kit["p95"]) / maxf(float(crates["p95"]), 0.001)
	note("    crates  p50 %.2f  p95 %.2f  |  construction  p50 %.2f  p95 %.2f"
			% [crates["p50"], crates["p95"], kit["p50"], kit["p95"]])
	check("a yard of construction pieces costs what a yard of crates costs",
			r50 <= 1.05 and r95 <= 1.25,
			"p50 x%.3f, p95 x%.3f of the crate rig" % [r50, r95])
	check("...and both are inside §9's frame budget",
			float(kit["p95"]) <= 20.0 and float(crates["p95"]) <= 20.0,
			"kit p95 %.2f ms, crates p95 %.2f ms" % [kit["p95"], crates["p95"]])


## 150 props of the given kinds, dropped onto the plaza, sampled while they are
## still falling — §9 states its budget in ACTIVE props, and a settled yard is
## not one.
func _rain(ids: Array, label: String) -> Dictionary:
	var extra: Array = []
	var i := 0
	while Props.all_props().size() < 150 and i < 200:
		var id: String = ids[i % ids.size()]
		var a := TAU * float(i) * 0.31
		extra.append(Props.spawn(id, Transform3D(Basis(Vector3.UP, a),
				Vector3(cos(a) * (5.0 + float(i) * 0.06),
						Yard.PLAZA_Y + 7.0 + float(i) * 0.22,
						sin(a) * (5.0 + float(i) * 0.06)))))
		i += 1
		if i % 10 == 0:
			await frames(1)
	await frames(4)
	var d := await _perf(4.0)
	note("    [%s] %d props in the world" % [label, Props.all_props().size()])
	await shot("g_%s" % label.replace(" ", "_"))
	for b in extra:
		if is_instance_valid(b):
			b.queue_free()
	await frames(6)
	return d


func _perf(secs: float) -> Dictionary:
	var s: Array[float] = []
	var t := 0.0
	while t < secs:
		var t0 := Time.get_ticks_usec()
		await _tree.process_frame
		var dt := float(Time.get_ticks_usec() - t0) / 1000.0
		s.append(dt)
		t += dt / 1000.0
	s.sort()
	if s.is_empty():
		return {"p50": 0.0, "p95": 0.0}
	return {"p50": s[s.size() / 2],
			"p95": s[mini(s.size() - 1, int(float(s.size()) * 0.95))]}


# =====================================================================
#  the builder's hands
# =====================================================================
## ONE PIECE, PLACED THE WAY A PLAYER PLACES IT: spawn it where the pieces are
## stacked, pick it up with the beam, walk round to where you can see the face
## you want it against, look at that face, let the snap take it, and pin it with
## the right mouse button. Nothing here calls a tool method to make something
## happen.
func _carry_and_pin(id: String, yaw: float, from: Vector3, stand_at: Vector3,
		look_at: Vector3, want_kind: String, want_ref: Node,
		hover: bool = false, want_at: Vector3 = Vector3.INF,
		approach: Vector3 = Vector3.INF) -> RigidBody3D:
	var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
	var start := from
	start.y = Yard.PLAZA_Y + half + 0.02
	var b := Props.spawn(id, Transform3D(Basis(Vector3.UP, yaw), start))
	await frames(2)
	b.linear_velocity = Vector3.ZERO
	b.angular_velocity = Vector3.ZERO
	b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	b.freeze = true
	b.set_meta("gripbeam_frozen", true)
	b.global_transform = Transform3D(Basis(Vector3.UP, yaw), start)
	await frames(4)
	if not await aim_from_ring(b, 3.6):
		check("could not get the crosshair onto %s" % id, false, "")
		b.queue_free()
		return null
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	if beam.held_body() != b:
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		check("the beam did not latch %s" % id, false, "")
		return null
	if not beam.place_snapping():
		await tap(KEY_G)
		await frames(4)

	# LIFT IT CLEAR FIRST, when it has to come down onto something. A roof unit
	# hauled sideways out of the yard arrives against the wall heads at whatever
	# angle it was swinging at, and an angular spring working against a contact
	# and 220 kg of friction does not right it — measured, it sat **111 degrees**
	# from square for six seconds and pinned there. Held in open air for a beat
	# first it squares up with nothing to fight, and then comes down on the heads
	# already true. It is what a builder does with a crane, for the same reason.
	if approach != Vector3.INF:
		for i in 24:
			await _plant(stand_at, approach, hover)
	# walk to the viewpoint and hold the piece a little short of the face
	for pass_ in 14:
		await _plant(stand_at, look_at, hover)
		if beam.held_body() != b:
			break
		var head: Vector3 = player.aim_origin()
		var want_d := clampf(head.distance_to(look_at) - 1.0,
				GripBeam.MIN_DIST, GripBeam.MAX_DIST)
		var have := beam.hold_distance()
		if absf(have - want_d) > 0.28:
			await scroll(want_d > have, 1)
		else:
			break
	# --- STEER UNTIL THE GHOST IS WHERE YOU WANT IT ------------------------
	# This is the loop a player runs with their eyes: the blue ghost shows the
	# placement, and you shuffle until it is the one you meant. The snap is
	# quantised in 0.25 m steps and it anchors on where the piece is being held,
	# so the correction is simply "move by the difference" and it converges in a
	# pass or two.
	if want_at != Vector3.INF:
		for i in 12:
			await _plant(stand_at, look_at, hover)
			if beam.snap_kind() == "":
				continue
			var d := want_at - beam.target_transform().origin
			if d.length() < 0.01:
				break
			stand_at += d
	# ...and then hold still while the snap and the spring converge
	# A PIECE IS PINNED WHEN IT HAS ARRIVED, not when it is nearly there. The
	# freeze will close a residual (PLACE_SNAP_MAX / _DEG) but only if the shape
	# query says the destination is empty, and a panel still half a degree out is
	# a panel whose corner is in the concrete — measured, a wall pinned 0.76 deg
	# early put the ring 22 mm out of square. So this waits for both.
	for i in 70:
		await _plant(stand_at, look_at, hover)
		var xf := beam.target_transform()
		var off := rad_to_deg(absf(b.global_basis.orthonormalized()
				.get_rotation_quaternion().angle_to(xf.basis.get_rotation_quaternion())))
		if beam.snap_kind() == want_kind \
				and (want_ref == null or beam.snap_reference() == want_ref) \
				and b.global_position.distance_to(xf.origin) < 0.004 and off < 0.20:
			break
	var got_kind := beam.snap_kind()
	var got_ref := beam.snap_reference()
	var want_xf := beam.target_transform()
	var lag_m := b.global_position.distance_to(want_xf.origin)
	var lag_deg := rad_to_deg(absf(b.global_basis.orthonormalized()
			.get_rotation_quaternion().angle_to(
					want_xf.basis.get_rotation_quaternion())))
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await frames(2)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(8)
	var corr := beam.last_place_correction()
	note("      %s -> %s  (%.4f deg off the world grid); at RMB it was %.4f m / "
			% [id, b.global_position, GripBeam.out_of_square(b.global_basis), lag_m])
	note("      %.2f deg behind, the freeze closed %.4f m / %.2f deg, frozen=%s"
			% [lag_deg, corr.x, corr.y, GripBeam.is_frozen(b)])
	check("%s was placed by the build snap (%s)" % [id, want_kind],
			got_kind == want_kind
			and (want_ref == null or got_ref == want_ref),
			"kind=%s reference=%s (wanted %s / %s)"
			% [got_kind, got_ref, want_kind, want_ref])
	return b


## Stand (or, for the roof, hover) at a point and look at another. Re-asserted
## every frame: the player is a CharacterBody3D and gravity is still on.
func _plant(at: Vector3, look: Vector3, hover: bool) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = at
	if not hover:
		player.global_position.y = at.y
	await frames(2)
	player.look_at_point(look)
	await frames(3)
	if hover:
		player.velocity = Vector3.ZERO
		player.global_position = at


# ------------------------------------------------------------------ maths ---
const WALL_W := 2.0

static func _on_lattice(v: float) -> float:
	return absf(v / MINOR - roundf(v / MINOR)) * MINOR


static func _cardinal(v: Vector3) -> Vector3:
	var a := absf(v.x)
	var b := absf(v.z)
	if a >= b:
		return Vector3.RIGHT * signf(v.x)
	return Vector3.BACK * signf(v.z)


## The outer extent of the four-wall ring along `axis`.
func _ring_extent(axis: Vector3) -> float:
	var lo := 1e9
	var hi := -1e9
	for w in _walls:
		if not is_instance_valid(w):
			continue
		var c: float = w.global_position.dot(axis)
		var h := _half_along(w, axis)
		lo = minf(lo, c - h)
		hi = maxf(hi, c + h)
	return hi - lo


## The worst daylight between the corner post and the two panels it sits between.
## A post is BESIDE a panel when it is touching along one axis and overlapping
## along the other; the daylight is then the error along the touching axis. The
## first version of this measured both axes and reported the 0.25 m the two
## pieces are apart along the axis they are LINED UP on, which is not a gap.
func _corner_fit() -> float:
	var worst := 0.0
	for w in _walls:
		if not is_instance_valid(w):
			continue
		var d := _post.global_position - w.global_position
		var best := 1e9
		var other := 0.0
		for axis in [Vector3.RIGHT, Vector3.BACK]:
			var sep := absf(d.dot(axis))
			var touch := _half_along(_post, axis) + _half_along(w, axis)
			var e := sep - touch
			if absf(e) < absf(best):
				best = e
				var o: Vector3 = Vector3.BACK if axis == Vector3.RIGHT else Vector3.RIGHT
				other = absf(d.dot(o)) - (_half_along(_post, o) + _half_along(w, o))
		if best < 1e8 and other < 0.0:      # touching on one axis, overlapping on the other
			worst = maxf(worst, absf(best))
	return worst


# =====================================================================
#  plumbing
# =====================================================================
## Spawn a piece at an EXACT transform and pin it there, so a measurement is of
## the geometry rather than of the solver.
func _pin(id: String, at: Vector3, basis: Basis = Basis.IDENTITY) -> RigidBody3D:
	var b := Props.spawn(id, Transform3D(basis, at))
	await frames(2)
	b.linear_velocity = Vector3.ZERO
	b.angular_velocity = Vector3.ZERO
	b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	b.freeze = true
	b.set_meta("gripbeam_frozen", true)
	b.global_transform = Transform3D(basis, at)
	await frames(2)
	return b


## The signed gap between two axis-aligned props along `axis`: the distance from
## the nearer one's far face to the farther one's near face. Zero is flush;
## positive is a gap; negative is an overlap.
func _gap(a: RigidBody3D, b: RigidBody3D, axis: Vector3) -> float:
	var lo := a
	var hi := b
	if b.global_position.dot(axis) < a.global_position.dot(axis):
		lo = b
		hi = a
	var ea := _half_along(lo, axis)
	var eb := _half_along(hi, axis)
	return (hi.global_position.dot(axis) - eb) - (lo.global_position.dot(axis) + ea)


func _half_along(b: RigidBody3D, axis: Vector3) -> float:
	var sz := _size_of(b)
	var g := b.global_basis
	return absf(g.x.dot(axis)) * sz.x * 0.5 + absf(g.y.dot(axis)) * sz.y * 0.5 \
			+ absf(g.z.dot(axis)) * sz.z * 0.5


static func _size_of(b: Node) -> Vector3:
	if b.has_meta("prop_meta"):
		var pm: Variant = b.get_meta("prop_meta")
		if pm is Dictionary and (pm as Dictionary).has("size"):
			var s: Array = (pm as Dictionary)["size"]
			return Vector3(s[0], s[1], s[2])
	return Vector3.ONE


func stand_and_look(at: Vector3, look: Vector3) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = at
	await frames(2)
	player.look_at_point(look)
	await frames(6)


## The clear width between the doorway compound's two jamb boxes, read off the
## sidecar rather than asserted from the Blender source.
func _door_clear_width() -> float:
	var spec: Dictionary = Props.prop_meta("prop_build_door")["collision"]
	var lo := -9.9
	var hi := 9.9
	for p in (spec.get("parts", []) as Array):
		var d := p as Dictionary
		if String(d.get("shape", "")) != "box":
			continue
		var s: Array = d["size"]
		# A jamb is full height; the head is not.
		if float(s[1]) < WALL_H - 0.01:
			continue
		var off: Vector3 = Vector3.ZERO
		if d.has("offset"):
			var o: Array = d["offset"]
			off = Vector3(o[0], o[1], o[2])
		if off.x < 0.0:
			lo = maxf(lo, off.x + float(s[0]) * 0.5)
		else:
			hi = minf(hi, off.x - float(s[0]) * 0.5)
	return hi - lo


func _xform_aabb(box: AABB, xf: Transform3D) -> AABB:
	var out := AABB(xf * box.position, Vector3.ZERO)
	for i in 8:
		out = out.expand(xf * box.get_endpoint(i))
	return out


func _collider_aabb(body: RigidBody3D) -> Variant:
	var out: Variant = null
	for c in body.get_children():
		var cs := c as CollisionShape3D
		if cs == null:
			continue
		var local: Variant = _shape_aabb(cs.shape)
		if local == null:
			continue
		var world := _xform_aabb(local, cs.transform)
		out = world if out == null else (out as AABB).merge(world)
	return out


func _shape_aabb(sh: Shape3D) -> Variant:
	if sh is BoxShape3D:
		var s := (sh as BoxShape3D).size
		return AABB(-s * 0.5, s)
	if sh is SphereShape3D:
		var r := (sh as SphereShape3D).radius
		return AABB(Vector3(-r, -r, -r), Vector3(r, r, r) * 2.0)
	if sh is CylinderShape3D:
		var cy := sh as CylinderShape3D
		return AABB(Vector3(-cy.radius, -cy.height * 0.5, -cy.radius),
				Vector3(cy.radius * 2.0, cy.height, cy.radius * 2.0))
	if sh is ConvexPolygonShape3D:
		var pts := (sh as ConvexPolygonShape3D).points
		if pts.is_empty():
			return null
		var a := AABB(pts[0], Vector3.ZERO)
		for p in pts:
			a = a.expand(p)
		return a
	return null


## props_meta.gd's tolerance, unchanged: absolute floor for small props, 12% for
## large ones.
func _bounds_mismatch(col: AABB, mesh: AABB) -> String:
	for axis in 3:
		var tol := maxf(0.05, 0.12 * mesh.size[axis])
		if absf(col.size[axis] - mesh.size[axis]) > tol:
			return "axis %d extent %.3f vs mesh %.3f" % [axis, col.size[axis], mesh.size[axis]]
		if absf(col.get_center()[axis] - mesh.get_center()[axis]) > tol:
			return "axis %d centre off by %.3f" % [axis,
					absf(col.get_center()[axis] - mesh.get_center()[axis])]
	return ""
