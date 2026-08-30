extends EntityScenario

## THE WORK LAMP — switches on, and the yard gets brighter where it is pointing.
##
## The interesting check here is the one about §4's budget. A lamp that made its
## own OmniLight3D would look fine and quietly break "total realtime light count
## <= 8" on the fourth one spawned, which `world_smoke.gd` audits and which
## nothing in the game would show you. So this spawns THREE lamps against a pool
## of two, switches all three on, and insists that the third one still lights
## its own bulb while the light count stays inside the budget.

var _lamp: RigidBody3D


func run() -> void:
	await boot()
	await _test_spawn()
	await _test_switch()
	await _test_the_light_budget()
	await clear_made()
	note("entity_lamp complete")


func _test_spawn() -> void:
	note("--- 1. it spawns and stands up --------------------------------------")
	_lamp = await place("ent_lamp", Vector3(-3.0, PLAZA, 5.0))
	check("a lamp spawns", _lamp != null)
	if _lamp == null:
		return
	var m := SandboxEntity.meta("ent_lamp")
	note("    %.2f kg, %s, %d tris, collision %s, %.2f m tall"
			% [_lamp.mass, m["material"], int(m["tris"]),
			(m["collision"] as Dictionary)["shape"], float(m["size"][1])])
	check("...with an honest mass", _lamp.mass > 4.0 and _lamp.mass < 40.0,
			"%.3f kg" % _lamp.mass)
	check("...and a compound collider rather than one lying box",
			String((m["collision"] as Dictionary)["shape"]) == "compound")
	var settled := await settle([_lamp], 8.0)
	check("it settles", settled)
	# A lamp is a mast on a weighted disc; it must stand, not lie down.
	var up := _lamp.global_basis.y.dot(Vector3.UP)
	note("    it came to rest %.1f degrees off vertical" % rad_to_deg(acos(clampf(up, -1.0, 1.0))))
	check("...standing up rather than falling over", up > 0.9,
			"its own up axis is %.3f of world up" % up)


func _test_switch() -> void:
	note("--- 2. E lights it, and it lights the ground ------------------------")
	var logic := SandboxEntity.logic(_lamp) as EntityLamp
	check("it starts off", not logic.on)
	var got := await walk_to(_lamp, 1.5,
			_lamp.global_position + Vector3(0.0, 0.35, 0.0))
	check("a viewpoint exists with the lamp under the crosshair", got)
	if not got:
		return
	var hud := interact()
	await frames(3)
	check("it offers to switch on", hud != null and hud.prompt_text() == "SWITCH ON",
			"prompt=%s" % (hud.prompt_text() if hud else "-"))
	await shot("prompt_off")

	# Two reads, same camera, same sleeping lamp: the bulb, and a patch of
	# plaza right under it. The first is hard rule 6, the second is the point of
	# a lamp.
	var top: float = float(SandboxEntity.meta("ent_lamp")["size"][1]) * 0.5
	# The lens collar, published by the export: the bulb itself is inside the
	# shade and no angle a 1.70 m player has can see it.
	var tell: Array = SandboxEntity.meta("ent_lamp")["tell_at"]
	var bulb: Vector3 = _lamp.global_transform * Vector3(
			float(tell[0]), float(tell[1]), float(tell[2]))
	var floor_at := _lamp.global_position + Vector3(0.40, -top + 0.02, 0.22)
	var bulb_off := await point_colour(bulb, 2)
	var floor_off := await point_colour(floor_at, 4)
	await press_use()
	check("E switched it on", logic.on)
	check("...and it got one of the pool's lights", logic.lit_by_pool())
	await frames(4)
	var bulb_on := await point_colour(bulb, 2)
	var floor_on := await point_colour(floor_at, 4)
	note("    lens %s -> %s" % [hexof(bulb_off), hexof(bulb_on)])
	note("    the plaza under it %s -> %s" % [hexof(floor_off), hexof(floor_on)])
	check("hard rule 6: the lamp's lens is visibly lit",
			luma(bulb_on) - luma(bulb_off) > 0.06,
			"luminance moved %+.4f" % (luma(bulb_on) - luma(bulb_off)))
	check("...and the light actually falls on the ground",
			luma(floor_on) - luma(floor_off) > 0.008,
			"the plaza moved %+.5f" % (luma(floor_on) - luma(floor_off)))
	check("...without blowing past §2.4's brightest value on the concrete",
			floor_on.r8 <= 246 and floor_on.g8 <= 246 and floor_on.b8 <= 246,
			"brightest channel %d" % maxi(maxi(floor_on.r8, floor_on.g8), floor_on.b8))
	await shot("lit")
	await _test_the_fitting_is_not_the_brightest_thing_in_the_yard()

	await press_use()
	check("E switches it off", not logic.on)
	check("...and gives the light back to the pool", not logic.lit_by_pool())
	await frames(4)
	var back := await point_colour(bulb, 2)
	check("the lens goes dark again", luma(back) < luma(bulb_on) - 0.04,
			"%.4f against %.4f lit" % [luma(back), luma(bulb_on)])


func _test_the_light_budget() -> void:
	note("--- 3. §4 caps realtime lights at 8, and three lamps do not break it -")
	var extra: Array[RigidBody3D] = []
	for i in 3:
		var l := await place("ent_lamp", Vector3(-6.0 + i * 1.6, PLAZA, 8.0))
		if l != null:
			extra.append(l)
	await settle(extra, 8.0)
	check("three more lamps spawn", extra.size() == 3)
	var lit := 0
	var pooled := 0
	for l in extra:
		var lg := SandboxEntity.logic(l) as EntityLamp
		lg.set_on(true)
		if lg.on:
			lit += 1
		if lg.lit_by_pool():
			pooled += 1
	await frames(4)
	var lights := _tree.root.find_children("*", "Light3D", true, false)
	var names := PackedStringArray()
	for l in lights:
		names.append((l as Node).name)
	note("    %d lamps switched on, %d holding a pooled light, %d Light3D in the tree: %s"
			% [lit, pooled, lights.size(), ", ".join(names)])
	check("every lamp switches on, whether or not it gets a light", lit == 3,
			"%d of 3" % lit)
	check("...but only LightPool.CAP of them own a light",
			pooled == LightPool.CAP, "%d pooled, cap is %d" % [pooled, LightPool.CAP])
	check("§4: the realtime light count is still <= 8", lights.size() <= 8,
			"%d lights: %s" % [lights.size(), ", ".join(names)])
	player.global_position = Vector3(-4.0, PLAZA + 0.05, 12.0)
	await frames(2)
	player.look_at_point(Vector3(-4.0, PLAZA + 0.6, 8.0))
	await frames(3)
	await shot("three_lamps")
	for l in extra:
		(SandboxEntity.logic(l) as EntityLamp).set_on(false)
	await frames(2)
	check("switching them all off returns every light to the pool",
			LightPool.in_use() == 0, "%d still out" % LightPool.in_use())


# =====================================================================
#  §2.4 ON THE FITTING ITSELF, AND ON THE GROUND ALL ROUND IT
# =====================================================================
## HARD RULE 4 EXEMPTS NOTHING, INCLUDING A LIGHT. The check in section 2 reads
## ONE projected point of concrete; these read the whole fitting and a grid of
## the plaza around it, which is where both halves of this bug were hiding.
##
## THE FITTING IS MEASURED BY DIFFERENCE, not by a rectangle. A rectangle round
## the lamp contains plaza, sky and the crosshair, and "the brightest pixel in
## it" then answers a question about whichever of those is winning. So: one
## frame with the fitting's meshes visible, one with them hidden, and the pixels
## that DIFFER are the fitting — exactly the mask `surface_detail._tuft_band()`
## uses, and exact rather than approximate.
##
## THE CALIBRATION IS THE DEFECT PUT BACK, IN THE SAME LAUNCH, WITH NO GAME CODE
## CHANGED: the fitting's meshes go back onto the default visual layer, which is
## the state before the fix, and the same measurement has to FAIL.
func _test_the_fitting_is_not_the_brightest_thing_in_the_yard() -> void:
	note("--- 2b. §2.4 on the FITTING and on the ground round it ---------------")
	var m := await _measure_lamp()
	note("    the fitting is %d px of the frame; brightest rgb(%d,%d,%d), %d of"
			% [int(m["n"]), int(m["r"]), int(m["g"]), int(m["b"]), int(m["white"])])
	note("    them pure white")
	if not check("the lamp is on screen to be measured", int(m["n"]) > 200,
			"%d pixels" % int(m["n"])):
		return
	check("hard rule 4: a LIT lamp puts no pure-white pixel on the screen",
			int(m["white"]) == 0, "%d pure-#ffffff pixels on the fitting"
			% int(m["white"]))
	check("...and nothing on the fitting passes §2.4's brightest value either",
			int(m["max"]) <= 246, "brightest channel %d" % int(m["max"]))

	# ---- and the plaza all round it, not just one projected point ----------
	var g := await _brightest_plaza()
	note("    the brightest plaza sample within 2 m of the mast is rgb(%d,%d,%d)"
			% [int(g["r"]), int(g["g"]), int(g["b"])])
	note("    at %.2f m out, of %d samples" % [float(g["d"]), int(g["n"])])
	check("§2.4 holds on the concrete EVERYWHERE round the lamp, not just at the "
			+ "one point section 2 projects",
			int(g["max"]) <= 246, "brightest channel %d at %.2f m from the mast"
			% [int(g["max"]), float(g["d"])])

	# ---- the calibration: let the bulb light its own fitting again ----------
	# DONE FROM THE LIGHT'S SIDE, not the mesh's. Flipping a MeshInstance3D's
	# `layers` at runtime while it is paired with a light walks straight into a
	# Godot 4.7 renderer bug — "BUG, indexing did not unpair geometries from
	# light" out of `renderer_scene_cull.cpp`, followed by a SIGSEGV a few frames
	# later, reproduced twice. Widening the LIGHT's cull mask is the same
	# experiment from the other end and is safe.
	var pooled: OmniLight3D = null
	for n in _tree.get_nodes_in_group(LightPool.GROUP):
		if (n as Node3D).get_parent() == _lamp:
			pooled = n as OmniLight3D
	if not check("the lamp's pooled light is reachable for the calibration",
			pooled != null):
		return
	var mask := pooled.light_cull_mask
	pooled.light_cull_mask = 0xFFFFF
	await frames(4)
	var bad := await _measure_lamp()
	pooled.light_cull_mask = mask
	await frames(4)
	note("    with the fitting back on the default layer, i.e. lit by its own")
	note("    bulb from 0.21 m: brightest rgb(%d,%d,%d), %d pure-white pixels"
			% [int(bad["r"]), int(bad["g"]), int(bad["b"]), int(bad["white"])])
	check("2b CALIBRATION: letting the bulb light its own fitting again DOES "
			+ "blow the ceiling, so the two checks above are instruments",
			int(bad["white"]) > 0 and int(bad["max"]) > 246,
			"%d pure-white pixels, brightest channel %d"
			% [int(bad["white"]), int(bad["max"])])
	var back := await _measure_lamp()
	check("...and the fitting is back inside the ceiling afterwards",
			int(back["white"]) == 0 and int(back["max"]) <= 246,
			"%d pure-white pixels, brightest %d"
			% [int(back["white"]), int(back["max"])])


## THE FITTING'S OWN PIXELS, by difference. Returns the brightest channel, the
## brightest pixel's colour, the pure-white count and how many pixels the mask
## caught (so a lamp that has wandered off screen fails loudly instead of
## reporting a spotless zero).
func _measure_lamp() -> Dictionary:
	var meshes := _lamp.find_children("*", "MeshInstance3D", true, false)
	var lit := await _frame()
	for mi in meshes:
		(mi as MeshInstance3D).visible = false
	await frames(2)
	var without := await _frame()
	for mi in meshes:
		(mi as MeshInstance3D).visible = true
	await frames(2)
	var white := 0
	var best := 0
	var bc := Color(0, 0, 0)
	var n := 0
	for y in lit.get_height():
		for x in lit.get_width():
			var a := lit.get_pixel(x, y)
			var b := without.get_pixel(x, y)
			# A pixel the fitting owns. 4/255 of difference is well above the
			# renderer's own dither and well below anything the shade does.
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.016:
				continue
			n += 1
			if a.r >= 0.996 and a.g >= 0.996 and a.b >= 0.996:
				white += 1
			var hi := maxi(maxi(a.r8, a.g8), a.b8)
			if hi > best:
				best = hi
				bc = a
	return {"white": white, "max": best, "r": bc.r8, "g": bc.g8, "b": bc.b8,
			"n": n}


## THE BRIGHTEST PATCH OF PLAZA ANYWHERE NEAR THE LAMP. A point light 1.05 m over
## concrete does not put its maximum where a scenario happens to project one
## sample, and `mat_concrete_plaza` carries an `albedo_color` above 1.0 so its
## bright texels are brighter than its calibrated mean. Eight directions, five
## radii, read through the same `point_colour()` instrument section 2 uses.
func _brightest_plaza() -> Dictionary:
	var top: float = float(SandboxEntity.meta("ent_lamp")["size"][1]) * 0.5
	var y := _lamp.global_position.y - top + 0.02
	var best := 0
	var bc := Color(0, 0, 0)
	var bd := 0.0
	var n := 0
	for ring in [0.30, 0.60, 1.00, 1.50, 2.00]:
		for i in 8:
			var a := TAU * float(i) / 8.0
			var p := Vector3(_lamp.global_position.x + cos(a) * ring, y,
					_lamp.global_position.z + sin(a) * ring)
			var c := await point_colour(p, 2)
			if c.a < 0.0:
				continue
			n += 1
			var hi := maxi(maxi(c.r8, c.g8), c.b8)
			if hi > best:
				best = hi
				bc = c
				bd = ring
	return {"max": best, "r": bc.r8, "g": bc.g8, "b": bc.b8, "d": bd, "n": n}


func _frame() -> Image:
	await _tree.process_frame
	await RenderingServer.frame_post_draw
	return _tree.root.get_texture().get_image()
