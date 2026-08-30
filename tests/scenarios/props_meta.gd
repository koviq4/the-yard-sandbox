extends Scenario
## EVERY prop in the library, audited against its own metadata — no physics, so
## this stays fast enough to cover all of them in one run while the
## `props_library_*` scenarios do the slow settling in quarters.
##
## What it proves, per prop:
##   * the sidecar is complete and its mass really is DENSITY x the measured mesh
##     volume (ART_DIRECTION.md hard rule 5 — no invented numbers);
##   * the spawned RigidBody3D carries that mass, that material, the group and
##     the metadata other systems key off;
##   * the sidecar's `size` is the mesh's ACTUAL bounding box, not a hopeful
##     number, and `half_height` follows from it;
##   * the collider's combined bounds match the mesh's bounds — which is how you
##     catch a pipe colliding as a box, a cylinder rotated onto the wrong axis,
##     or a compound whose parts were rebased wrong when the origin was centred.
##
## And across the library: the four material densities rank correctly, the same
## ball in four materials has four believable masses, triangle counts are inside
## §9's budget, and the whole library resolves to a handful of shared Material
## objects rather than one per prop (§9 again).

## Per axis, the collider may miss or overhang the mesh by this much before it
## counts as a mismatch. Absolute floor for small props, 12% for large ones —
## loose enough for the deliberate details that live outside the collider (a
## barrel's rolling hoops, a pipe's flanges, a locker's door handle), tight
## enough that a wrong-axis cylinder or a box-instead-of-cylinder is impossible
## to hide: those are wrong by a factor, not by a hoop.
const BOUND_TOL_ABS := 0.05
const BOUND_TOL_REL := 0.12

const EXPECTED_DENSITY := {"plastic": 320.0, "wood": 480.0, "concrete": 1900.0, "metal": 2400.0}
const MIN_PROPS := 60
const TRI_BUDGET := 3000
## §9 "props share materials": 4 kinds x (base + at most 3 palette tints).
const MAX_MATERIAL_OBJECTS := 16

var _materials_seen: Dictionary = {}


func run() -> void:
	await frames(4)
	var ids := Props.list_props()
	check("the library has at least %d props" % MIN_PROPS, ids.size() >= MIN_PROPS,
			"%d props" % ids.size())

	var families := Props.families()
	var want_families := ["barrel", "build", "crate", "furniture", "girder",
			"pipe", "plank", "ramp", "road", "sphere", "vehicle"]
	for f in want_families:
		var n := Props.props_in_family(f).size()
		check("family \"%s\" is populated" % f, n >= 4, "%d props" % n)
	note("families: %s" % ", ".join(families))

	var bad_mass: Array = []
	var bad_bounds: Array = []
	var bad_size: Array = []
	var bad_tris: Array = []
	var bad_meta: Array = []
	var by_kind: Dictionary = {}
	var lightest := {"id": "", "mass": 1e9}
	var heaviest := {"id": "", "mass": -1.0}

	for i in ids.size():
		var id: String = ids[i]
		var m := Props.prop_meta(id)

		# --- sidecar is complete and internally consistent -----------------
		var ok_meta := true
		for key in ["display_name", "family", "material", "mass", "volume",
				"density", "size", "half_height", "collision", "tris"]:
			if not m.has(key):
				ok_meta = false
		if ok_meta:
			var sz: Array = m["size"]
			if not is_equal_approx(float(m["half_height"]), float(sz[1]) * 0.5):
				ok_meta = false
		if not ok_meta:
			bad_meta.append(id)

		# --- mass is density x measured volume, never a typed-in number ----
		var kind: String = m["material"]
		var vol := float(m["volume"])
		var implied := float(m["mass"]) / maxf(vol, 1e-9)
		if absf(implied - EXPECTED_DENSITY[kind]) > 1.0:
			bad_mass.append("%s implies %.0f kg/m3, %s is %.0f"
					% [id, implied, kind, EXPECTED_DENSITY[kind]])
		by_kind[kind] = implied

		if int(m["tris"]) > TRI_BUDGET:
			bad_tris.append("%s %d tris" % [id, int(m["tris"])])

		if float(m["mass"]) < lightest["mass"]:
			lightest = {"id": id, "mass": float(m["mass"])}
		if float(m["mass"]) > heaviest["mass"]:
			heaviest = {"id": id, "mass": float(m["mass"])}

		# --- spawn it and audit the real body ------------------------------
		var body := Props.spawn(id, Transform3D(Basis.IDENTITY,
				Vector3(0.0, 400.0 + i * 3.0, 0.0)))
		if body == null:
			bad_meta.append("%s FAILED TO SPAWN" % id)
			continue
		body.freeze = true

		if not is_equal_approx(body.mass, float(m["mass"])) \
				or body.get_meta("prop_id", "") != id \
				or body.get_meta("material_kind", "") != kind \
				or not body.is_in_group("prop") \
				or body.physics_material_override == null:
			bad_meta.append("%s body/meta mismatch" % id)

		var mi: MeshInstance3D = body.get_node_or_null("mesh")
		if mi == null or mi.mesh == null:
			bad_meta.append("%s has no mesh" % id)
			body.queue_free()
			continue
		if mi.material_override != null:
			_materials_seen[mi.material_override.get_instance_id()] = true
		if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			bad_meta.append("%s casts no shadow (hard rule 7)" % id)

		var mesh_box := _xform_aabb(mi.mesh.get_aabb(), mi.transform)
		var sz2: Array = m["size"]
		var want_size := Vector3(sz2[0], sz2[1], sz2[2])
		if (mesh_box.size - want_size).length() > 0.02:
			bad_size.append("%s sidecar says %s, mesh is %s"
					% [id, want_size, mesh_box.size])

		var col_box: Variant = _collider_aabb(body)
		if col_box == null:
			bad_bounds.append("%s has no collider" % id)
		else:
			var cb: AABB = col_box
			var why := _bounds_mismatch(cb, mesh_box)
			if why != "":
				bad_bounds.append("%s: %s (collider %s at %s, mesh %s at %s)"
						% [id, why, cb.size, cb.position, mesh_box.size, mesh_box.position])

		body.queue_free()
		if i % 8 == 7:
			await frames(1)

	await frames(2)

	check("every prop's sidecar is complete and its body agrees with it",
			bad_meta.is_empty(), ", ".join(bad_meta))
	check("every prop's mass is its density x its measured mesh volume",
			bad_mass.is_empty(), "; ".join(bad_mass))
	check("every prop's sidecar size is its real mesh bounding box",
			bad_size.is_empty(), "; ".join(bad_size))
	check("every prop's collider bounds match its mesh bounds",
			bad_bounds.is_empty(), "; ".join(bad_bounds))
	check("every prop is inside the %d-triangle budget (§9)" % TRI_BUDGET,
			bad_tris.is_empty(), ", ".join(bad_tris))

	# --- §9: props SHARE materials --------------------------------------
	check("the whole library resolves to a handful of shared Materials (§9)",
			_materials_seen.size() <= MAX_MATERIAL_OBJECTS,
			"%d distinct Material objects for %d props"
			% [_materials_seen.size(), ids.size()])

	# --- densities rank, and the mass range is wide ----------------------
	var order := ["plastic", "wood", "concrete", "metal"]
	var monotonic := true
	var report: Array = []
	for i in order.size():
		if not by_kind.has(order[i]):
			continue
		report.append("%s=%.0f" % [order[i], float(by_kind[order[i]])])
		if i > 0 and by_kind.has(order[i - 1]) \
				and float(by_kind[order[i]]) <= float(by_kind[order[i - 1]]):
			monotonic = false
	check("densities rank plastic < wood < concrete < metal", monotonic, ", ".join(report))

	check("the library spans a real weight range", heaviest["mass"] / lightest["mass"] > 100.0,
			"%s %.1f kg .. %s %.0f kg (x%.0f)"
			% [lightest["id"], lightest["mass"], heaviest["id"], heaviest["mass"],
			heaviest["mass"] / lightest["mass"]])
	check("the lightest prop is a two-hand throw, not a feather",
			lightest["mass"] >= 1.0 and lightest["mass"] <= 6.0,
			"%s = %.2f kg" % [lightest["id"], lightest["mass"]])

	# --- the four-material ball set: same shape, four honest weights -----
	var balls := ["prop_sphere_plastic", "prop_sphere_wood",
			"prop_sphere_concrete", "prop_sphere_metal"]
	var prev := 0.0
	var ball_ok := true
	var ball_report: Array = []
	var ball_sizes_ok := true
	for b in balls:
		var bm := Props.prop_meta(b)
		if bm.is_empty():
			ball_ok = false
			continue
		ball_report.append("%s %.1f kg" % [b.replace("prop_sphere_", ""), float(bm["mass"])])
		if float(bm["mass"]) <= prev:
			ball_ok = false
		prev = float(bm["mass"])
		if not is_equal_approx(float((bm["size"] as Array)[0]), 0.5):
			ball_sizes_ok = false
	check("the 500 mm ball exists in all four materials at the same size",
			ball_sizes_ok and ball_report.size() == 4, ", ".join(ball_report))
	check("the same ball weighs plastic < wood < concrete < metal", ball_ok,
			", ".join(ball_report))

	# --- the same barrier in concrete and in plastic ---------------------
	var bc := Props.prop_meta("prop_barrier_concrete")
	var bp := Props.prop_meta("prop_barrier_plastic")
	check("the concrete barrier vastly outweighs the plastic one of the same size",
			float(bc["mass"]) > float(bp["mass"]) * 20.0,
			"concrete %.0f kg vs plastic %.1f kg" % [float(bc["mass"]), float(bp["mass"])])

	# --- collision kinds are actually used -------------------------------
	var kinds: Dictionary = {}
	for id in ids:
		var k := String((Props.prop_meta(id)["collision"] as Dictionary).get("shape", "?"))
		kinds[k] = int(kinds.get(k, 0)) + 1
	for want in ["box", "cylinder", "sphere", "convex", "compound"]:
		check("the library uses \"%s\" colliders" % want, kinds.has(want),
				"%d" % int(kinds.get(want, 0)))
	note("collider kinds: %s" % str(kinds))

	# --- a pipe must NOT collide as a box --------------------------------
	for id in Props.props_in_family("pipe"):
		var shape := String((Props.prop_meta(id)["collision"] as Dictionary).get("shape", "?"))
		check("%s collides as a cylinder, not a box" % id,
				shape == "cylinder" or shape == "compound", shape)

	note("%d props | lightest %s %.2f kg | heaviest %s %.0f kg"
			% [ids.size(), lightest["id"], lightest["mass"],
			heaviest["id"], heaviest["mass"]])


# ------------------------------------------------------------------ util ----
func _xform_aabb(box: AABB, xf: Transform3D) -> AABB:
	var out := AABB(xf * box.position, Vector3.ZERO)
	for i in 8:
		out = out.expand(xf * box.get_endpoint(i))
	return out


func _collider_aabb(body: RigidBody3D) -> Variant:
	var out: Variant = null
	for c in body.get_children():
		if not (c is CollisionShape3D):
			continue
		var cs := c as CollisionShape3D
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


func _bounds_mismatch(col: AABB, mesh: AABB) -> String:
	for axis in 3:
		var tol := maxf(BOUND_TOL_ABS, BOUND_TOL_REL * mesh.size[axis])
		if absf(col.size[axis] - mesh.size[axis]) > tol:
			return "axis %d extent %.3f vs mesh %.3f (tol %.3f)" % [axis, col.size[axis], mesh.size[axis], tol]
		var dc := absf(col.get_center()[axis] - mesh.get_center()[axis])
		if dc > tol:
			return "axis %d centre off by %.3f (tol %.3f)" % [axis, dc, tol]
	return ""
