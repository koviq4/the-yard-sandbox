extends Scenario
## The prop system, proven from inside the running game, on the SIX CORE PROPS.
##
## It spawns them above the plaza and asserts that each one falls, settles, and
## comes to rest at a height its own metadata predicts; that the RigidBody's mass
## is exactly what the sidecar says; that the implied densities line up with the
## material kinds (ART_DIRECTION.md hard rule 5 — a metal-looking crate that
## floats like plastic fails); and that a crate casts a shadow you can measure in
## the frame buffer (hard rule 7).
##
## SCOPE. This used to spawn "every prop the registry knows about", which was
## fine at six and is not fine at ninety-odd: a row of every prop at 6 m spacing
## is half a kilometre long and lands in the hills. The library grew, so the
## coverage split:
##
##   props_smoke          - these six, plus the frame-buffer shadow check
##   props_meta           - all 93: sidecars, masses, sizes, collider bounds
##   props_library_a..d   - all 93 in quarters: spawn, fall, settle, rest height
##   props_contact_sheet  - all 93 laid out and photographed, plus a pile
##
## The six here are the ones the grip-beam scenarios are tuned against
## (a 14.2 kg barrel, a 155.5 kg ball, a 760 kg wedge), so they keep a scenario
## of their own that fails fast and on its own terms.

const DROP_HEIGHT := 3.0
const SPACING := 6.0
const REST_TOLERANCE := 0.30   ## generous enough to allow a prop to settle on its side

## The densities the Blender exporter derived masses from (tools/blender/_common.py).
const EXPECTED_DENSITY := {"plastic": 320.0, "wood": 480.0, "concrete": 1900.0, "metal": 2400.0}


func run() -> void:
	var world: Node3D = _tree.current_scene
	var player: Player = world.get_node("Player")
	await frames(6)

	const CORE := ["prop_crate_wood", "prop_plank_wood", "prop_barrel_plastic",
			"prop_girder_metal", "prop_sphere_metal", "prop_ramp_concrete"]
	var all := Props.list_props()
	check("the registry loaded the whole library", all.size() >= 60,
			"%d props across %s" % [all.size(), ", ".join(Props.families())])
	var ids: Array = []
	var missing: Array = []
	for id in CORE:
		if Props.has_prop(id):
			ids.append(id)
		else:
			missing.append(id)
	check("the six core props are all still registered", missing.is_empty(),
			", ".join(missing))

	# --- spawn a row of everything, above the plaza -------------------------
	var bodies: Array = []
	var start := -(float(ids.size()) - 1.0) * 0.5 * SPACING
	for i in ids.size():
		var id: String = ids[i]
		var pos := Vector3(start + i * SPACING, Yard.PLAZA_Y + DROP_HEIGHT, 0.0)
		var body := Props.spawn(id, Transform3D(Basis.IDENTITY, pos))
		check("spawned %s" % id, body != null)
		if body == null:
			continue
		bodies.append(body)

		var m := Props.prop_meta(id)
		check("%s mass matches its metadata" % id,
				is_equal_approx(body.mass, float(m["mass"])),
				"body=%.3f kg meta=%.3f kg" % [body.mass, float(m["mass"])])
		check("%s is in the \"prop\" group" % id, body.is_in_group("prop"))
		check("%s carries prop_id + material_kind metadata" % id,
				body.get_meta("prop_id", "") == id
				and body.get_meta("material_kind", "") == m["material"],
				"prop_id=%s kind=%s" % [body.get_meta("prop_id", "?"),
				body.get_meta("material_kind", "?")])
		var pm: PhysicsMaterial = body.physics_material_override
		check("%s has a %s PhysicsMaterial" % [id, m["material"]], pm != null,
				"friction=%.2f bounce=%.2f" % [pm.friction if pm else -1.0,
				pm.bounce if pm else -1.0])
		check("%s has a collision shape" % id,
				body.get_node_or_null("col") != null
				and (body.get_node("col") as CollisionShape3D).shape != null,
				"shape=%s (spec %s)" % [
					(body.get_node("col") as CollisionShape3D).shape.get_class()
						if body.get_node_or_null("col") else "none",
					(m["collision"] as Dictionary).get("shape", "?")])

	player.global_position = Vector3(0.0, Yard.PLAZA_Y + 0.05, 16.0)
	player.velocity = Vector3.ZERO
	player.look_at_point(Vector3(0.0, 1.0, 0.0))
	await frames(3)
	await shot("spawned")

	# --- they must actually fall and settle ---------------------------------
	var y0: Dictionary = {}
	for b in bodies:
		y0[b] = b.global_position.y
	# settle() reports "settled" on its first physics frame if nothing has begun
	# moving yet, so let gravity get hold of the props before asking.
	await wait(0.3)
	var settled := await settle(bodies, 14.0)
	check("every prop comes to rest", settled, "settle() timed out" if not settled else "")

	for b in bodies:
		var id: String = b.get_meta("prop_id")
		var m := Props.prop_meta(id)
		var half := float(m.get("half_height", 0.5))
		var y1: float = b.global_position.y
		check("%s fell" % id, y1 < float(y0[b]) - 1.0,
				"y %.2f -> %.2f" % [float(y0[b]), y1])
		check("%s did not fall through the plaza" % id, y1 > Yard.PLAZA_Y - 0.05,
				"y=%.3f plaza_top=%.2f" % [y1, Yard.PLAZA_Y])
		check_near("%s rests at a plausible height" % id, y1, Yard.PLAZA_Y + half,
				REST_TOLERANCE)
		check("%s is asleep or still" % id,
				b.linear_velocity.length() < 0.1,
				"|v|=%.4f" % b.linear_velocity.length())

	# --- masses are honest --------------------------------------------------
	var by_kind: Dictionary = {}
	for b in bodies:
		var id: String = b.get_meta("prop_id")
		var m := Props.prop_meta(id)
		var kind: String = m["material"]
		var vol := float(m["volume"])
		var implied := float(m["mass"]) / vol
		by_kind[kind] = implied
		check_near("%s density = %s density" % [id, kind], implied,
				EXPECTED_DENSITY[kind], 1.0)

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
	check("densities rank plastic < wood < concrete < metal", monotonic,
			", ".join(report))

	# Two props of comparable size must differ in mass by material.
	var sphere := Props.prop_meta("prop_sphere_metal")
	var crate := Props.prop_meta("prop_crate_wood")
	check("the 0.5 m steel ball outweighs the 1 m wooden crate",
			float(sphere["mass"]) > float(crate["mass"]),
			"ball %.1f kg (%.3f m3) vs crate %.1f kg (%.3f m3)"
			% [float(sphere["mass"]), float(sphere["volume"]),
			float(crate["mass"]), float(crate["volume"])])

	# --- hard rule 7: "no shadowless props, ever" ---------------------------
	# Stand PERPENDICULAR to the sun: the props stay side-lit (so their material
	# colours still read) while their shadows rake across the plaza toward the
	# side of frame. Then read the actual frame buffer at a point that is provably
	# inside the crate's cast shadow but outside the crate's own footprint, and
	# compare it with clean plaza. A renderer with shadows off cannot pass this.
	var sun: DirectionalLight3D = _tree.root.find_children(
			"*", "DirectionalLight3D", true, false)[0]
	var to_sun := sun.global_transform.basis.z           # local +Z points at the sun
	var sun_h := Vector3(to_sun.x, 0.0, to_sun.z).normalized()
	var side := sun_h.rotated(Vector3.UP, PI * 0.5)

	var crate_body: RigidBody3D = null
	for b in bodies:
		if b.get_meta("prop_id") == "prop_crate_wood":
			crate_body = b
	var cp: Vector3 = crate_body.global_position
	var ground := Vector3(cp.x, Yard.PLAZA_Y + 0.005, cp.z)
	# 1.0 m along the anti-sun axis: past the 0.5 m half-width of the crate (so it
	# is not the crate itself we sample) but well inside the ~1.3 m the shadow of
	# a 1 m box reaches at 55 degrees of sun elevation.
	var shadow_pt := ground - sun_h * 1.0
	var control_pt := ground - sun_h * 4.0

	player.global_position = ground + side * 9.0 + Vector3(0.0, 0.05, 0.0)
	player.velocity = Vector3.ZERO
	player.look_at_point(ground + Vector3(0.0, 0.45, 0.0))
	await frames(3)
	await shot("at_rest_low")

	await frames(1)
	await RenderingServer.frame_post_draw
	var img := _tree.root.get_texture().get_image()
	var sp := player.camera.unproject_position(shadow_pt)
	var cpx := player.camera.unproject_position(control_pt)
	var rect := Rect2(Vector2.ZERO, Vector2(img.get_width() - 1, img.get_height() - 1))
	if rect.has_point(sp) and rect.has_point(cpx):
		var lum_shadow := img.get_pixelv(Vector2i(sp)).get_luminance()
		var lum_plaza := img.get_pixelv(Vector2i(cpx)).get_luminance()
		check("the crate casts a shadow you can actually see (hard rule 7)",
				lum_shadow < lum_plaza * 0.82,
				"shadow luma %.3f at %s vs lit plaza %.3f at %s (%.0f%% as bright)"
				% [lum_shadow, sp, lum_plaza, cpx,
				100.0 * lum_shadow / maxf(lum_plaza, 0.0001)])
		check("the shadow is not pure black (hard rule 4)", lum_shadow > 0.06,
				"shadow luma %.3f" % lum_shadow)
	else:
		check("shadow sample points are on screen", false,
				"shadow=%s control=%s" % [sp, cpx])

	# --- the money shot -----------------------------------------------------
	player.global_position = Vector3(0.0, Yard.PLAZA_Y + 0.05, 0.0) + side * 20.0
	player.velocity = Vector3.ZERO
	player.look_at_point(Vector3(0.0, 0.6, 0.0))
	await frames(3)
	await shot("at_rest")
