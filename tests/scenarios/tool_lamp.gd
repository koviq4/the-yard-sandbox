extends ToolScenario

## THE LAMP TOOL — a placeable floodlight you aim, and the light budget it has
## to live inside.
##
## Nine things are proved and every one of them is measured on the running game
## rather than read off the code:
##
##   A. the tool is on the belt, the ghost shows where the fitting will land,
##      and a real click bolts one to the face the crosshair was on;
##   B. IT ACTUALLY LIGHTS A SURFACE. Not "a SpotLight3D exists" — the plaza
##      under the beam is photographed with the lamp off and on and the
##      luminance is differenced, at night, where the sun cannot be doing it;
##   C. it rides what it is bolted to, because it is welded;
##   D. §2 HARD RULE 4, at the brightness ceiling and a metre off a wall in
##      plain noon sun: zero pure-white pixels and zero above §2.4's `#f2f3f0`,
##      on the lit wall AND on the fitting itself;
##   E. §4's CAP HOLDS UNDER ABUSE — four lamps, then a hundred switch
##      operations, and at no point are there more than eight Light3D in the
##      tree or more than `LightPool.CAP` borrowed;
##   F. the demotion is VISIBLE and REVERSIBLE (hard rule 6): the lamp that lost
##      the slot drops its lens emission and takes it back when you switch it;
##   G. every setting moves something measurable — the beam really tilts, the
##      cone really widens, the reach really reaches;
##   H. the beam is CULLED FROM ITS OWN FITTING, which is the bug that cost the
##      work lamp 3,327 pure-white pixels;
##   I. fling with the beam, delete, undo, cleanup, save and load.

const SLOT := "tool_lamp_test"
## §2.4's ceiling, per channel. `palette_audit.gd` and `environment.gd` both
## read it as "all three channels over", which is the convention this file keeps
## rather than inventing a stricter one: §3's own clouds are `#f0f2f4`, whose
## blue is 244, so a single-channel test would fail the sky.
const CEIL := Vector3i(242, 243, 240)

var crate: RigidBody3D
var link: LampLink
var lamps: Array[LampLink] = []


func run() -> void:
	await boot()
	await a_place_one()
	await b_it_lights_the_ground()
	await c_it_rides_the_prop()
	await d_hard_rule_four()
	await e_the_cap_holds()
	await f_demotion_is_visible()
	await g_the_settings_move_things()
	await i_lifecycle()
	note("tool_lamp complete")


func _links() -> Array:
	return links_of(LampLink.KIND)


func _first_link() -> LampLink:
	var all := _links()
	return all[0] as LampLink if not all.is_empty() else null


# =====================================================================
#  A. the belt, the ghost, the click
# =====================================================================
func a_place_one() -> void:
	note("--- A. the tool, the ghost and one real click -----------------------")
	check("A the Lamp is on the belt", await pick_tool("Lamp"),
			"belt: %s" % [tool_names()])
	var t := mount.active() as LampTool
	if not check("A ...and it is a LampTool", t != null):
		return
	check("A the entity it places exists", ToolEntity.has("tool_lamp"),
			"run tools/bin/blend.sh tools/blender/tool_utility.py, then import.sh")
	note("    hint with nothing under the crosshair: %s" % t.tool_hint())

	crate = await place("prop_crate_wood", 0.0, 0.0)
	if not check("A a crate to bolt it to", crate != null):
		return
	# The +X face, so the beam leaves along +X and the viewpoint the harness
	# picks (out along +X) is BEHIND the fitting rather than in front of it.
	var hit := await aim_face(crate, Vector3.RIGHT)
	if not check("A the crosshair is on the crate's +X face", not hit.is_empty()):
		return
	await frames(2)
	check("A the ghost shows where the fitting will land (hard rule 6)",
			mount.ghost_visible(), "ghost_visible=%s" % mount.ghost_visible())
	var ghost_x := mount.ghost_transform()
	note("    hint before the click: %s" % t.tool_hint())

	var zaps_before := zaps().size()
	await click(MOUSE_BUTTON_LEFT)
	await frames(6)
	link = _first_link()
	check("A one click made one lamp", _links().size() == 1,
			"%d links" % _links().size())
	check("A ...and it zapped like every other tool", zaps().size() > zaps_before)
	if not check("A the link is live", link != null):
		return
	var body := link.body_a as RigidBody3D
	check("A the fitting is a tool_lamp entity",
			ToolEntity.is_entity(body, "tool_lamp"),
			"id=%s" % ToolEntity.id_of(body))
	check("A it landed where the ghost said it would",
			body.global_position.distance_to(ghost_x.origin) < 0.06,
			"%.4f m from the ghost" % body.global_position.distance_to(ghost_x.origin))
	check("A it is bolted to the crate", link.body_b == crate)
	check("A it is on, and casting", link.on and link.casting(),
			"on=%s casting=%s" % [link.on, link.casting()])
	# §2 rule 6 in the aim: the beam leaves along the face's own normal.
	var n: Vector3 = hit.get("normal", Vector3.RIGHT)
	check("A the beam leaves along the face normal", link.beam_direction().dot(n) > 0.999,
			"beam %s vs normal %s" % [link.beam_direction(), n])
	await stand(Vector3(3.0, Yard.PLAZA_Y + 0.05, 2.6), crate.global_position)
	await shot("placed")


# =====================================================================
#  B. it lights the ground, and the sun is not doing it
# =====================================================================
func b_it_lights_the_ground() -> void:
	if link == null:
		return
	note("--- B. it really lights a surface ----------------------------------")
	# Rake the beam down so it lands on the plaza a metre or two out, then
	# photograph that patch of concrete with the lamp off and on. AT NIGHT: at
	# noon the sun contributes about 0.60 of scene linear to the same patch and
	# a difference measured against that is a difference measured against the
	# sun.
	link.set_tilt(50.0)
	await frames(2)
	var hit := link.beam_hit()
	if not check("B the beam lands on something", not hit.is_empty()):
		return
	var spot: Vector3 = hit["position"]
	note("    the beam lands %.2f m from the lens, at %s"
			% [link.lens_position().distance_to(spot), spot])

	var env := YardEnv.of(_tree)
	if env != null:
		env.set_hour(22.0)
	await frames(8)
	await stand(spot + Vector3(0.0, 0.0, 3.2) + Vector3(0.0, 1.1, 0.0), spot)
	link.set_on(false)
	await frames(6)
	var off_img := await grab_frame()
	var off_l := _luma_at(off_img, spot)
	link.set_on(true)
	await frames(6)
	var on_img := await grab_frame()
	var on_l := _luma_at(on_img, spot)
	var side := link.beam_direction()
	side.y = 0.0
	side = side.normalized() if side.length() > 0.1 else Vector3.RIGHT
	var away := _luma_at(on_img, spot + side * 6.0)
	note("    plaza under the beam: %.1f unlit -> %.1f lit; the same plaza 6 m "
			% [off_l, on_l] + "along it %.1f" % away)
	check("B the floodlight lights the ground it is pointed at",
			on_l > off_l + 12.0, "%.1f -> %.1f" % [off_l, on_l])
	check("B ...and it is a POOLED light, so §4's cap still holds",
			link.casting() and _light_count() <= 8,
			"casting=%s, %d Light3D" % [link.casting(), _light_count()])
	check("B ...and it does not light the whole yard",
			away < 0.0 or away < on_l - 8.0,
			"under the beam %.1f, six metres along %.1f" % [on_l, away])
	await shot("night_beam")
	if env != null:
		env.reset()
	await frames(6)
	link.set_tilt(LampLink.TILT_DEFAULT)
	await frames(2)


# =====================================================================
#  C. it rides what it is bolted to
# =====================================================================
func c_it_rides_the_prop() -> void:
	if link == null or crate == null:
		return
	note("--- C. a lamp rides a contraption ----------------------------------")
	var body := link.body_a as RigidBody3D
	var before := ToolScenario.relative(crate, body)
	var lens0 := link.lens_position()
	var p0 := crate.global_position
	crate.sleeping = false
	crate.apply_central_impulse(Vector3(0.0, 0.0, -240.0))
	await frames(2)
	await settle([crate, body], 6.0)
	var moved := crate.global_position.distance_to(p0)
	var d := ToolScenario.drift(before, ToolScenario.relative(crate, body))
	note("    the crate travelled %.2f m; the fitting drifted %.6f m / %.4f deg "
			% [moved, d[0], d[1]] + "on its mount")
	check("C the crate moved", moved > 0.5, "%.2f m" % moved)
	check("C the lamp went with it", link.lens_position().distance_to(lens0) > 0.4,
			"the lens moved %.2f m" % link.lens_position().distance_to(lens0))
	check("C ...rigidly, with no drift on the mount", d[0] < 0.002 and d[1] < 0.05,
			"%.6f m / %.4f deg" % [d[0], d[1]])
	check("C ...and it is still casting", link.casting())


# =====================================================================
#  D. §2 hard rule 4, at the ceiling and a metre off a wall
# =====================================================================
func d_hard_rule_four() -> void:
	if link == null:
		return
	note("--- D. hard rule 4, at the brightness ceiling -----------------------")
	# Wind everything to the worst case a player can reach: maximum brightness,
	# the tightest cone (the most concentrated), and a wall put right in front
	# of it. In plain noon sun, which is the light the plaza is ALREADY carrying.
	link.set_energy(LampLink.ENERGY_MAX)
	link.set_spread(LampLink.SPREAD_MIN)
	link.set_tilt(0.0)
	link.set_reach(LampLink.RANGE_MIN)
	await frames(2)
	var lens := link.lens_position()
	var dir := link.beam_direction()
	# A CRATE AND NOT A WALL PANEL, because a box has no orientation to get
	# wrong: `place_frozen` puts a prop's CENTRE at a point, so a 1 m crate
	# centred 1.35 m out puts its near face 0.85 m off the lens whichever way
	# the lamp happens to be pointing after section C threw it about.
	var wall := await place_frozen("prop_crate_wood", lens + dir * 1.35)
	await frames(6)
	var hit := link.beam_hit()
	var spot: Vector3 = hit.get("position", lens + dir * 0.85)
	note("    the target face is %.2f m off the lens; the beam lands on %s"
			% [lens.distance_to(spot), hit.get("collider", null)])
	var side := dir.cross(Vector3.UP)
	if side.length_squared() < 1e-4:
		side = Vector3.RIGHT
	side = side.normalized()
	await stand(Vector3(spot.x, Yard.PLAZA_Y + 0.05, spot.z) + side * 2.3
			- dir * 0.4, spot)
	await frames(4)
	var img := await grab_frame()
	var white := ToolScenario.white_pixels(img)
	var over := _over_ceiling(img)
	var lit := _luma_at(img, spot)
	var near := _over_ceiling_near(img, spot, 180)
	note("    lit face at %.1f/255; whole frame: %d pure #ffffff, %d over §2.4's "
			% [lit, white, over[0]] + "ceiling (worst single channel %d/255 at %s)"
			% [over[1], over[2]])
	note("    within 180 px of the lit spot: %d over the ceiling, worst pixel "
			% near[0] + "rgb(%d,%d,%d)" % [near[1], near[2], near[3]])
	check("D no pure-white pixel anywhere in the frame (hard rule 4)",
			white == 0, "%d px" % white)
	check("D ...and nothing over §2.4's #f2f3f0 ceiling either",
			over[0] == 0, "%d px, worst %d/255" % [over[0], over[1]])
	check("D ...and the target IS lit, so that was not a dark frame",
			lit > 60.0, "%.1f/255" % lit)
	# THE FRAME-WIDE TEST CANNOT TELL A BREACHING LAMP FROM A BRIGHT SKY, so the
	# same rule is applied again to the 361 x 361 px window around the point the
	# beam actually lands on. Nothing in that window is sky.
	check("D ...and nothing in the lit patch itself is over the ceiling",
			near[0] == 0, "%d px, worst rgb(%d,%d,%d)"
					% [near[0], near[1], near[2], near[3]])
	await shot("rule4_wall")

	# H, folded in here because it is the same frame: the fitting is on the
	# layer the pooled lights cannot reach, so a lamp never lights its own lens
	# collar from 5 mm away.
	note("--- H. a lamp does not light its own fitting -----------------------")
	var body := link.body_a as RigidBody3D
	var layers_ok := true
	for mi in body.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).layers != LightPool.FIXTURE_LAYER:
			layers_ok = false
	check("H the fitting is on LightPool.FIXTURE_LAYER", layers_ok,
			"visual layer 3, barred to every pooled light")
	var pooled_mask_ok := true
	for l in _tree.get_nodes_in_group(LightPool.GROUP):
		if int((l as Light3D).light_cull_mask) & LightPool.FIXTURE_LAYER != 0:
			pooled_mask_ok = false
	check("H ...and every pooled light's cull mask clears it", pooled_mask_ok)
	await stand(Vector3(lens.x, Yard.PLAZA_Y + 0.05, lens.z) + side * 1.3
			- dir * 1.1, lens)
	await frames(3)
	var close := await grab_frame()
	check("H no pure white on the fitting itself",
			ToolScenario.white_pixels(close) == 0,
			"%d px" % ToolScenario.white_pixels(close))
	await shot("rule4_fitting")

	if wall != null:
		Sandbox.remove_prop(wall)
	link.set_energy(LampLink.ENERGY_DEFAULT)
	link.set_spread(LampLink.SPREAD_DEFAULT)
	link.set_reach(LampLink.RANGE_DEFAULT)
	await frames(6)


# =====================================================================
#  E. §4's cap, under abuse
# =====================================================================
func e_the_cap_holds() -> void:
	note("--- E. the pool's cap, under abuse ---------------------------------")
	await pick_tool("Lamp")
	lamps.clear()
	if link != null:
		lamps.append(link)
	# Three more, each bolted on with a real click, so there are four lamps
	# competing for three lights.
	for i in 3:
		# SPACED ALONG Z, NOT ALONG X. `aim_face(c, RIGHT)` stands the player out
		# along +X from the crate, so a row of crates along X puts each one's
		# neighbour between the player and the face — measured: two of three
		# placements failed to converge before this line moved.
		var c := await place("prop_crate_wood", -4.0, 6.0 + float(i) * 3.0)
		if c == null:
			continue
		var hit := await click_face(c, Vector3.RIGHT)
		if hit.is_empty():
			note("    could not aim at crate %d's +X face" % i)
			continue
		var made := _first_link()
		for l in _links():
			if not lamps.has(l):
				made = l as LampLink
		if made != null and not lamps.has(made):
			lamps.append(made)
	note("    %d floodlights placed, %d Light3D in the tree, %d borrowed"
			% [lamps.size(), _light_count(), LightPool.in_use()])
	check("E four lamps went in", lamps.size() == 4, "%d" % lamps.size())
	check("E §4: the realtime light count is still <= 8", _light_count() <= 8,
			"%d lights: %s" % [_light_count(), _light_names()])
	check("E ...and exactly LightPool.CAP of them are borrowed",
			LightPool.in_use() == LightPool.CAP,
			"%d borrowed, cap %d" % [LightPool.in_use(), LightPool.CAP])
	var casting := 0
	for l in lamps:
		if (l as LampLink).casting():
			casting += 1
	check("E every lamp is switched ON, whether or not it got a light",
			_all_on(), "%d of %d on" % [_count_on(), lamps.size()])
	check("E ...but only CAP of them are casting", casting == LightPool.CAP,
			"%d casting" % casting)

	# ABUSE: a hundred switch operations in a random order, checking the
	# invariant after every single one. This is the check that would have caught
	# a pool that leaked a light on eviction.
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var worst_lights := 0
	var worst_borrowed := 0
	var breaches := 0
	for i in 100:
		var l := lamps[rng.randi_range(0, lamps.size() - 1)] as LampLink
		l.set_on(not l.on)
		# ONE FRAME PER OPERATION, and it is not padding: `queue_free()` lands at
		# the END of a frame, so a hundred switches inside one frame leave a
		# hundred already-revoked lights still hanging in the tree and
		# `_light_count()` reads 56 for a pool that never lent more than three.
		# The invariant this section exists to test is about the RENDERER's light
		# count, so it has to be read on frames the renderer saw.
		await frames(1)
		worst_lights = maxi(worst_lights, _light_count())
		worst_borrowed = maxi(worst_borrowed, LightPool.in_use())
		if _light_count() > 8 or LightPool.in_use() > LightPool.CAP:
			breaches += 1
	await frames(6)
	note("    after 100 switch operations: worst light count %d, worst borrowed %d"
			% [worst_lights, worst_borrowed])
	check("E the light count never went over 8 in a hundred operations",
			worst_lights <= 8, "peaked at %d" % worst_lights)
	check("E ...and the pool never lent more than its cap",
			worst_borrowed <= LightPool.CAP, "peaked at %d" % worst_borrowed)
	check("E ...so nothing leaked", breaches == 0, "%d breaches" % breaches)
	for l in lamps:
		(l as LampLink).set_on(true)
	await frames(6)
	check("E switching them all on again still respects the cap",
			LightPool.in_use() == LightPool.CAP and _light_count() <= 8,
			"%d borrowed, %d lights" % [LightPool.in_use(), _light_count()])
	await stand(Vector3(-1.0, Yard.PLAZA_Y + 1.4, 9.5),
			Vector3(-5.7, Yard.PLAZA_Y + 0.5, 6.0))
	await shot("four_lamps")


# =====================================================================
#  F. the demotion is visible and reversible (hard rule 6)
# =====================================================================
func f_demotion_is_visible() -> void:
	if lamps.size() < 4:
		return
	note("--- F. the lamp that lost the slot says so -------------------------")
	# Switch every lamp off, then on in a known order, so the queue is known.
	for l in lamps:
		(l as LampLink).set_on(false)
	await frames(4)
	check("F switching them all off returns every light to the pool",
			LightPool.in_use() == 0, "%d still out" % LightPool.in_use())
	for l in lamps:
		(l as LampLink).set_on(true)
		await frames(1)
	var oldest := lamps[0] as LampLink
	var newest := lamps[3] as LampLink
	note("    lit in order; oldest casting=%s, newest casting=%s"
			% [oldest.casting(), newest.casting()])
	check("F the FOURTH lamp lit takes the slot", newest.casting())
	check("F ...and the first is demoted, not switched off",
			oldest.on and not oldest.casting(),
			"on=%s casting=%s" % [oldest.on, oldest.casting()])
	# HARD RULE 6: the demotion has to be visible, and here that is the lens.
	var e_demoted := _lens_emission(oldest)
	var e_casting := _lens_emission(newest)
	note("    lens emission: demoted %.2f, casting %.2f" % [e_demoted, e_casting])
	check("F the demoted lamp's lens is visibly dimmer", e_demoted < e_casting * 0.5,
			"%.2f vs %.2f" % [e_demoted, e_casting])
	check("F ...and it is not simply dark either", e_demoted > 0.05,
			"%.2f" % e_demoted)
	# ...and it is reversible by the gesture that lost it.
	oldest.set_on(false)
	oldest.set_on(true)
	await frames(3)
	check("F switching the demoted lamp takes the slot back", oldest.casting())
	check("F ...and the cap still holds", LightPool.in_use() == LightPool.CAP
			and _light_count() <= 8,
			"%d borrowed, %d lights" % [LightPool.in_use(), _light_count()])

	# Tidy: leave one lamp for the rest of the run.
	for i in range(1, lamps.size()):
		var l := lamps[i] as LampLink
		var b := l.body_a as RigidBody3D
		l.break_now()
		if is_instance_valid(b):
			b.queue_free()
	await frames(8)
	link = _first_link()


# =====================================================================
#  G. every setting moves something
# =====================================================================
func g_the_settings_move_things() -> void:
	if link == null:
		return
	note("--- G. the settings, measured --------------------------------------")
	await pick_tool("Lamp")
	var t := mount.active() as LampTool
	check("G the HUD names the first setting", _hud_shows_first_setting(t),
			"HUD says '%s'" % mount.hud().shown_setting())
	var keys: Array = []
	for s in t.settings():
		keys.append(String((s as Dictionary)["key"]))
	check("G it offers brightness, spread, tilt and range",
			keys == ["brightness", "spread", "tilt", "range"], "%s" % [keys])

	# The wheel really moves the spread, through the real event path.
	var s0 := t.spread
	await scroll(true, 3)
	note("    spread %.0f -> %.0f deg after three wheel-ups" % [s0, t.spread])
	check("G the mouse wheel winds the spread",
			absf(t.spread - (s0 + 3.0 * LampLink.SPREAD_STEP)) < 0.01,
			"%.0f -> %.0f" % [s0, t.spread])
	# ...and `=` moves the brightness.
	var e0 := t.energy
	await tap(KEY_EQUAL)
	check("G '=' winds the brightness",
			t.energy > e0 or is_equal_approx(e0, LampLink.ENERGY_MAX),
			"%.1f -> %.1f" % [e0, t.energy])

	# TILT: the beam really rakes down, and the ray really lands nearer.
	link.set_tilt(0.0)
	await frames(2)
	var flat := link.beam_direction()
	link.set_tilt(60.0)
	await frames(2)
	var raked := link.beam_direction()
	var deg := rad_to_deg(acos(clampf(flat.dot(raked), -1.0, 1.0)))
	note("    tilt 0 -> 60 deg turned the beam by %.2f deg; it now points %.2f "
			% [deg, rad_to_deg(asin(-raked.y))] + "deg below horizontal")
	check("G tilt really rakes the beam, by the number it says",
			absf(deg - 60.0) < 0.5, "%.2f deg" % deg)
	check("G ...downwards", raked.y < flat.y - 0.5, "%.3f -> %.3f" % [flat.y, raked.y])

	# SPREAD and RANGE reach the live light rather than only the tool.
	link.set_spread(70.0)
	link.set_reach(18.0)
	await frames(2)
	var lit := _live_light(link)
	check("G the spread reaches the live light",
			lit != null and absf(lit.spot_angle - 70.0) < 0.01,
			"%s" % [lit.spot_angle if lit else "no light"])
	check("G ...and so does the range",
			lit != null and absf(lit.spot_range - 18.0) < 0.01,
			"%s" % [lit.spot_range if lit else "no light"])
	check("G ...and the pooled light casts no shadow (§9's one exception is "
			+ "the screenshot room)", lit != null and not lit.shadow_enabled)
	link.set_tilt(LampLink.TILT_DEFAULT)
	link.set_spread(LampLink.SPREAD_DEFAULT)
	link.set_reach(LampLink.RANGE_DEFAULT)
	await frames(2)


# =====================================================================
#  I. fling, delete, undo, cleanup, save, load
# =====================================================================
func i_lifecycle() -> void:
	if link == null:
		return
	note("--- I. fling, remove, undo, cleanup, save, load ---------------------")
	crate = link.body_b as RigidBody3D
	if crate == null or not is_instance_valid(crate):
		crate = WeldLink.root_of(link.body_a)

	# --- flung with the Grip Beam, which is the real gesture ---------------
	await pick_tool("Grip Beam")
	var found := await aim_from_ring(crate, 3.6)
	check("I the beam can latch the crate a lamp is bolted to", found)
	if found:
		var p0 := crate.global_position
		await mouse_button(MOUSE_BUTTON_LEFT, true)
		await frames(3)
		await look(Vector2(0.0, -190.0), 10)
		await wait(0.8)
		await look(Vector2(260.0, 0.0), 8)
		await wait(0.5)
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await wait(1.4)
		await settle([crate], 6.0)
		note("    the crate was carried and dropped %.2f m from where it started"
				% crate.global_position.distance_to(p0))
		check("I the lamp survived being flung",
				_links().size() == 1 and _first_link() != null,
				"%d links" % _links().size())
		link = _first_link()
		check("I ...and it is still casting", link != null and link.casting())

	# --- removed with the Remover -----------------------------------------
	await pick_tool("Remover")
	var lights_before := _light_count()
	var ok := await aim_from_ring(crate, 3.6)
	check("I the crate can be aimed at for removal", ok)
	if ok:
		await click(MOUSE_BUTTON_LEFT)
	await frames(14)
	check("I removing the crate took the lamp with it", _links().is_empty(),
			"%d links left" % _links().size())
	check("I ...and gave its light back to the pool",
			_light_count() < lights_before or LightPool.in_use() == 0,
			"%d lights (was %d), %d borrowed"
					% [_light_count(), lights_before, LightPool.in_use()])
	check("I ...and left no orphaned fitting",
			entities("tool_lamp").is_empty(),
			"%d fittings" % entities("tool_lamp").size())

	# --- undo --------------------------------------------------------------
	var r := Sandbox.undo()
	await frames(14)
	note("    undo said: %s" % r.get("text", ""))
	check("I Z brings the crate and the lamp back", _links().size() == 1,
			"%d links after Z" % _links().size())
	link = _first_link()
	check("I ...switched on", link != null and link.on)

	# --- save, cleanup, load ----------------------------------------------
	if link == null:
		return
	link.set_energy(2.0)
	link.set_spread(46.0)
	link.set_tilt(25.0)
	link.set_reach(9.0)
	await frames(3)
	var aim0 := link.beam_direction()
	check("I the slot saves", Sandbox.save_slot(SLOT))
	Sandbox.cleanup()
	await frames(12)
	check("I cleanup took the lamp with it", _links().is_empty(),
			"%d links" % _links().size())
	check("I ...and the pool is empty again", LightPool.in_use() == 0,
			"%d still out" % LightPool.in_use())
	check("I the slot loads", Sandbox.load_slot(SLOT))
	await frames(16)
	link = _first_link()
	if not check("I a lamp came back", link != null):
		return
	note("    reloaded: %.1f bright, %.0f deg spread, %.0f deg tilt, %.0f m range"
			% [link.energy, link.spread, link.tilt, link.reach])
	check_near("I the brightness survived the round trip", link.energy, 2.0, 0.01)
	check_near("I ...and the spread", link.spread, 46.0, 0.01)
	check_near("I ...and the tilt", link.tilt, 25.0, 0.01)
	check_near("I ...and the range", link.reach, 9.0, 0.01)
	check("I ...and the beam points the same way",
			link.beam_direction().dot(aim0) > 0.999,
			"%s vs %s" % [link.beam_direction(), aim0])
	check("I ...and the loaded lamp is casting again", link.casting())
	check("I ...and §4's cap is intact after a load", _light_count() <= 8,
			"%d lights" % _light_count())
	await stand(link.lens_position() + Vector3(2.4, 0.9, 2.4), link.lens_position())
	await shot("loaded")


# =====================================================================
#  helpers
# =====================================================================
func _light_count() -> int:
	return _tree.root.find_children("*", "Light3D", true, false).size()


func _light_names() -> String:
	var names := PackedStringArray()
	for l in _tree.root.find_children("*", "Light3D", true, false):
		names.append(String((l as Node).name))
	return ", ".join(names)


func _live_light(l: LampLink) -> SpotLight3D:
	var b := l.body_a as Node
	if b == null or not is_instance_valid(b):
		return null
	for c in b.get_children():
		if c is SpotLight3D:
			return c as SpotLight3D
	return null


func _lens_emission(l: LampLink) -> float:
	var b := l.body_a as RigidBody3D
	if b == null or not is_instance_valid(b):
		return -1.0
	var mi := SandboxEntity.mesh_of(b)
	var idx := SandboxEntity.surface_index(b, "lens")
	if mi == null or idx < 0:
		return -1.0
	var m := mi.get_surface_override_material(idx) as StandardMaterial3D
	if m == null or not m.emission_enabled:
		return 0.0
	return m.emission_energy_multiplier


func _all_on() -> bool:
	return _count_on() == lamps.size()


func _count_on() -> int:
	var n := 0
	for l in lamps:
		if (l as LampLink).on:
			n += 1
	return n


## Mean luminance of a 3x3 patch at a world point, 0..255. environment.gd's.
func _luma_at(img: Image, w: Vector3) -> float:
	var cam: Camera3D = player.camera
	if cam.is_position_behind(w):
		return -1.0
	var s := cam.unproject_position(w)
	var vp := _tree.root.get_visible_rect().size
	var cx := int(clampf(s.x / vp.x, 0.0, 0.9999) * float(img.get_width()))
	var cy := int(clampf(s.y / vp.y, 0.0, 0.9999) * float(img.get_height()))
	var acc := 0.0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var c := img.get_pixel(clampi(cx + dx, 0, img.get_width() - 1),
					clampi(cy + dy, 0, img.get_height() - 1))
			acc += (0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b) * 255.0
	return acc / 9.0


## [count over §2.4's ceiling, worst single channel seen, where]. Sampled every
## second pixel in both axes, the same density `ToolScenario.white_pixels()`
## uses, and the same all-three-channels rule `palette_audit.gd` applies.
func _over_ceiling(img: Image) -> Array:
	var n := 0
	var worst := 0
	var where := Vector2i.ZERO
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			var r := int(c.r * 255.0)
			var g := int(c.g * 255.0)
			var b := int(c.b * 255.0)
			var hi := maxi(r, maxi(g, b))
			if hi > worst:
				worst = hi
				where = Vector2i(x, y)
			if r > CEIL.x and g > CEIL.y and b > CEIL.z:
				n += 1
	return [n, worst, where]


## The same audit, restricted to a square window around a world point — so the
## answer is about the LAMP and not about §3's own clouds, whose blue is 244.
## Returns [count, worst r, worst g, worst b] of the brightest pixel in it.
func _over_ceiling_near(img: Image, w: Vector3, half: int) -> Array:
	var cam: Camera3D = player.camera
	if cam.is_position_behind(w):
		return [0, 0, 0, 0]
	var sv := cam.unproject_position(w)
	var vp := _tree.root.get_visible_rect().size
	var cx := int(clampf(sv.x / vp.x, 0.0, 0.9999) * float(img.get_width()))
	var cy := int(clampf(sv.y / vp.y, 0.0, 0.9999) * float(img.get_height()))
	var n := 0
	var best := 0
	var out := [0, 0, 0, 0]
	for y in range(maxi(cy - half, 0), mini(cy + half, img.get_height())):
		for x in range(maxi(cx - half, 0), mini(cx + half, img.get_width())):
			var c := img.get_pixel(x, y)
			var r := int(c.r * 255.0)
			var g := int(c.g * 255.0)
			var b := int(c.b * 255.0)
			if r + g + b > best:
				best = r + g + b
				out = [0, r, g, b]
			if r > CEIL.x and g > CEIL.y and b > CEIL.z:
				n += 1
	out[0] = n
	return out
