extends ToolScenario

## THE EMITTER TOOL — a bottle that puffs an effect on a timer.
##
## THE CHECK THAT MATTERS HERE IS THE PIXEL ONE. A free-play wave found EVERY
## smoke puff in this game back-face culled — thrusters emitting nothing visible
## while `live_particles()` cheerfully returned 22 — so this file never asks the
## effect how it is doing. It photographs the plume, switches it off, waits for
## the last puff to die, photographs the same view again, and DIFFERENCES the
## two inside the rectangle the plume actually occupies. A plume that is being
## thrown away by the rasteriser scores zero on that and cannot fake it.
##
##   A. the tool, the ghost, one real click, and the plume starts
##   B. THE PARTICLES ARE VISIBLE FROM OUTSIDE — measured as pixels
##   C. all three effects draw, and each is its own colour
##   D. the timer is a timer: the rate setting is the rate it emits at
##   E. it is POOLED — the array never grows, whatever the rate
##   F. §2 hard rule 4 on the one additive effect (sparks)
##   G. THE PARTICLES DIE WITH THE EMITTER — the Remover, and the pixels agree
##   H. it rides a contraption, and it switches off visibly (hard rule 6)
##   I. fling with the beam, delete, undo, cleanup, save and load

const SLOT := "tool_emitter_test"
const CEIL := Vector3i(242, 243, 240)

var crate: RigidBody3D
var link: EmitterLink


func run() -> void:
	await boot()
	await a_place_one()
	await b_visible_from_outside()
	await c_three_effects()
	await d_the_timer()
	await e_pooled()
	await f_hard_rule_four()
	await h_rides_and_switches()
	await g_dies_with_the_emitter()
	await i_lifecycle()
	note("tool_emitter complete")


func _links() -> Array:
	return links_of(EmitterLink.KIND)


func _first() -> EmitterLink:
	var all := _links()
	return all[0] as EmitterLink if not all.is_empty() else null


# =====================================================================
#  A. one real click
# =====================================================================
func a_place_one() -> void:
	note("--- A. the tool, the ghost and one real click -----------------------")
	check("A the Emitter is on the belt", await pick_tool("Emitter"),
			"belt: %s" % [tool_names()])
	var t := mount.active() as EmitterTool
	if not check("A ...and it is an EmitterTool", t != null):
		return
	check("A the entity it places exists", ToolEntity.has("tool_emitter"),
			"run tools/bin/blend.sh tools/blender/tool_utility.py, then import.sh")

	crate = await place("prop_crate_wood", 0.0, 0.0)
	if not check("A a crate to bolt it to", crate != null):
		return
	var hit := await aim_face(crate, Vector3.RIGHT)
	if not check("A the crosshair is on the crate's +X face", not hit.is_empty()):
		return
	await frames(2)
	check("A the ghost shows where the bottle will land", mount.ghost_visible())
	note("    hint before the click: %s" % t.tool_hint())
	var zaps_before := zaps().size()
	await click(MOUSE_BUTTON_LEFT)
	await frames(6)
	link = _first()
	check("A one click made one emitter", _links().size() == 1,
			"%d links" % _links().size())
	check("A ...and it zapped", zaps().size() > zaps_before)
	if not check("A the link is live", link != null):
		return
	check("A it is bolted to the crate", link.body_b == crate)
	check("A it starts running", link.on and link.fx() != null and link.fx().running(),
			"on=%s" % link.on)
	var n: Vector3 = hit.get("normal", Vector3.RIGHT)
	check("A the plume leaves along the face normal",
			link.plume_direction().dot(n) > 0.999,
			"%s vs %s" % [link.plume_direction(), n])
	await wait(1.2)
	check("A ...and there are particles in the air within a second",
			link.live_particles() > 0, "%d live" % link.live_particles())


# =====================================================================
#  B. the pixels
# =====================================================================
func b_visible_from_outside() -> void:
	if link == null:
		return
	note("--- B. the plume is visible from outside, in pixels -----------------")
	link.set_rate(18.0)
	link.set_plume(1.6)
	await wait(1.6)
	var box := link.plume_aabb()
	var centre := box.get_center()
	note("    the plume occupies %.2f x %.2f x %.2f m centred on %s"
			% [box.size.x, box.size.y, box.size.z, centre])
	check("B the plume has real extent in the world", box.size.length() > 0.5,
			"%.2f m across" % box.size.length())
	# A viewpoint square-on to the plume, far enough back to see all of it.
	var d := link.plume_direction()
	var side := d.cross(Vector3.UP)
	if side.length_squared() < 1e-4:
		side = Vector3.RIGHT
	side = side.normalized()
	await stand(Vector3(centre.x, Yard.PLAZA_Y + 0.05, centre.z) + side * 5.0, centre)
	await frames(4)
	var rect := _screen_rect(box, 40)
	var on_img := await grab_frame()
	link.set_on(false)
	# The longest puff life is 1.60 s; give the last one time to die.
	await wait(2.4)
	var off_img := await grab_frame()
	var n := _diff_in_rect(on_img, off_img, rect)
	note("    %d px of a %d x %d window changed when the plume stopped"
			% [n, int(rect.size.x), int(rect.size.y)])
	check("B the plume PUTS PIXELS ON THE SCREEN (not back-face culled)",
			n > 400, "%d px changed" % n)
	check("B ...and stopping it really empties the air",
			link.live_particles() == 0, "%d still live" % link.live_particles())
	await shot("plume_off")
	link.set_on(true)
	await wait(1.6)
	await shot("plume_on")


# =====================================================================
#  C. three effects
# =====================================================================
func c_three_effects() -> void:
	if link == null:
		return
	note("--- C. smoke, steam and sparks -------------------------------------")
	var box := link.plume_aabb()
	var centre := box.get_center() if box.size.length() > 0.1 else link.nozzle_position()
	var d := link.plume_direction()
	var side := d.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	await stand(Vector3(centre.x, Yard.PLAZA_Y + 0.05, centre.z) + side * 5.0, centre)
	await frames(3)
	link.set_on(false)
	await wait(2.4)
	var bare := await grab_frame()
	var seen: Array = []
	for e in EmitterFx.EFFECTS.size():
		link.set_effect(e)
		link.set_on(true)
		await wait(1.5)
		var img := await grab_frame()
		var rect := _screen_rect(link.plume_aabb(), 40)
		var n := _diff_in_rect(bare, img, rect)
		var tone := _mean_in_rect(img, rect)
		seen.append(n)
		note("    %-7s %4d px against the bare plaza, mean rgb(%.3f, %.3f, %.3f)"
				% [EmitterFx.effect_name(e), n, tone.r, tone.g, tone.b])
		check("C the %s effect draws" % EmitterFx.effect_name(e), n > 300,
				"%d px" % n)
		await shot("effect_%s" % EmitterFx.effect_name(e))
		link.set_on(false)
		await wait(2.4)
	link.set_effect(EmitterFx.SMOKE)
	link.set_on(true)
	await frames(2)


# =====================================================================
#  D. the timer
# =====================================================================
func d_the_timer() -> void:
	if link == null:
		return
	note("--- D. the rate setting IS the rate ---------------------------------")
	for entry in [4.0, 12.0, 24.0]:
		var hz := float(entry)
		link.set_rate(hz)
		await frames(4)
		var n0 := link.emitted()
		var t0 := Time.get_ticks_usec()
		await wait(2.0)
		var elapsed := float(Time.get_ticks_usec() - t0) / 1e6
		var got := float(link.emitted() - n0)
		var want := hz * elapsed
		note("    %.0f/s asked for: %.0f puffs in %.3f s, arithmetic says %.1f (%.1f%%)"
				% [hz, got, elapsed, want, 100.0 * got / maxf(want, 0.01)])
		check("D at %.0f a second it really emits %.0f a second" % [hz, hz],
				absf(got - want) <= maxf(2.0, want * 0.06),
				"%.0f against %.1f" % [got, want])
	link.set_rate(EmitterLink.RATE_DEFAULT)


# =====================================================================
#  E. pooled
# =====================================================================
func e_pooled() -> void:
	if link == null:
		return
	note("--- E. §9: the pool never grows -------------------------------------")
	link.set_rate(EmitterLink.RATE_MAX)
	link.set_plume(EmitterLink.PLUME_MAX)
	var worst := 0
	var t := 0.0
	while t < 4.0:
		await frames(1)
		t += 1.0 / 60.0
		worst = maxi(worst, link.live_particles())
	note("    four seconds at %.0f/s: %d puffs emitted, most ever alive at once %d, "
			% [EmitterLink.RATE_MAX, link.emitted(), worst]
			+ "pool size %d" % EmitterFx.PUFFS)
	check("E the live count never exceeds the pool", worst <= EmitterFx.PUFFS,
			"peaked at %d of %d" % [worst, EmitterFx.PUFFS])
	check("E ...and the pool is being used, not idling",
			worst > EmitterFx.PUFFS / 3, "peaked at %d" % worst)
	check("E ...and far more puffs have been emitted than the pool holds",
			link.emitted() > EmitterFx.PUFFS * 2,
			"%d emitted from %d slots" % [link.emitted(), EmitterFx.PUFFS])
	link.set_rate(EmitterLink.RATE_DEFAULT)
	link.set_plume(EmitterLink.PLUME_DEFAULT)


# =====================================================================
#  F. hard rule 4 on the additive effect
# =====================================================================
func f_hard_rule_four() -> void:
	if link == null:
		return
	note("--- F. hard rule 4, on the sparks ----------------------------------")
	link.set_effect(EmitterFx.SPARKS)
	link.set_rate(EmitterLink.RATE_MAX)
	link.set_plume(EmitterLink.PLUME_MAX)
	link.set_on(true)
	await wait(1.5)
	var box := link.plume_aabb()
	var centre := box.get_center() if box.size.length() > 0.1 else link.nozzle_position()
	var d := link.plume_direction()
	var side := d.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	# CLOSE. A spark seen from two metres is the worst case an additive
	# particle has, because the puffs overlap and add.
	await stand(Vector3(centre.x, Yard.PLAZA_Y + 0.05, centre.z) + side * 2.0, centre)
	await frames(4)
	var img := await grab_frame()
	var white := ToolScenario.white_pixels(img)
	var rect := _screen_rect(box, 60)
	var over := _over_ceiling_in(img, rect)
	note("    %d live sparks two metres away: %d pure #ffffff, %d over §2.4's "
			% [link.live_particles(), white, over[0]]
			+ "ceiling, brightest pixel in the plume rgb(%d,%d,%d)"
			% [over[1], over[2], over[3]])
	check("F sparks put no pure-white pixel in the frame", white == 0,
			"%d px" % white)
	check("F ...and nothing in the plume goes over §2.4's #f2f3f0",
			over[0] == 0, "%d px, brightest rgb(%d,%d,%d)"
					% [over[0], over[1], over[2], over[3]])
	check("F ...and there really were sparks in shot", link.live_particles() > 5,
			"%d live" % link.live_particles())
	await shot("sparks_close")
	link.set_effect(EmitterFx.SMOKE)
	link.set_rate(EmitterLink.RATE_DEFAULT)
	link.set_plume(EmitterLink.PLUME_DEFAULT)
	await frames(2)


# =====================================================================
#  H. it rides, and it switches off visibly
# =====================================================================
func h_rides_and_switches() -> void:
	if link == null or crate == null or not is_instance_valid(crate):
		return
	note("--- H. it rides the prop, and OFF looks off -------------------------")
	var body := link.body_a as RigidBody3D
	var before := ToolScenario.relative(crate, body)
	var n0 := link.nozzle_position()
	crate.sleeping = false
	crate.apply_central_impulse(Vector3(0.0, 0.0, -240.0))
	await frames(2)
	await settle([crate, body], 6.0)
	var dr := ToolScenario.drift(before, ToolScenario.relative(crate, body))
	note("    the bottle drifted %.6f m / %.4f deg on its mount while the crate "
			% [dr[0], dr[1]] + "moved %.2f m"
			% link.nozzle_position().distance_to(n0))
	check("H the emitter went with the crate",
			link.nozzle_position().distance_to(n0) > 0.4)
	check("H ...rigidly", dr[0] < 0.002 and dr[1] < 0.05,
			"%.6f m / %.4f deg" % [dr[0], dr[1]])
	check("H ...and it is still puffing", link.live_particles() > 0,
			"%d live" % link.live_particles())

	# HARD RULE 6: the fitting itself has to say whether it is running.
	var e_on := _band_emission(link)
	# RMB is the real gesture, so use it.
	await pick_tool("Emitter")
	var aimed := await aim_from_ring(body, 2.6)
	if not aimed:
		aimed = await aim_from_ring(crate, 3.4)
	if aimed:
		await click(MOUSE_BUTTON_RIGHT)
		await frames(4)
	var e_off := _band_emission(link)
	note("    hazard band emission: running %.2f, stopped %.2f" % [e_on, e_off])
	check("H a running emitter's bands are lit", e_on > 0.2, "%.2f" % e_on)
	check("H ...and a stopped one's are not", e_off <= 0.001, "%.2f" % e_off)
	check("H ...and RMB is what stopped it", not link.on)
	link.set_on(true)
	await frames(2)


# =====================================================================
#  G. the particles die with the emitter
# =====================================================================
func g_dies_with_the_emitter() -> void:
	if link == null:
		return
	note("--- G. §9: the particles die with the emitter -----------------------")
	link.set_rate(20.0)
	link.set_plume(1.6)
	await wait(1.6)
	var box := link.plume_aabb()
	var centre := box.get_center()
	var d := link.plume_direction()
	var side := d.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	await stand(Vector3(centre.x, Yard.PLAZA_Y + 0.05, centre.z) + side * 5.0, centre)
	await frames(4)
	var rect := _screen_rect(box, 40)
	var before := await grab_frame()
	var live_before := link.live_particles()
	var fxn := link.fx()

	# Remove the FITTING with the Remover — a real click on the bottle itself.
	await pick_tool("Remover")
	var body := link.body_a as RigidBody3D
	var aimed := await aim_from_ring(body, 2.4)
	check("G the bottle can be aimed at", aimed)
	if aimed:
		await click(MOUSE_BUTTON_LEFT)
	await frames(10)
	check("G removing the fitting removed the link", _links().is_empty(),
			"%d links" % _links().size())
	check("G ...and the effect node went with it", not is_instance_valid(fxn))
	await frames(4)
	var after := await grab_frame()
	var n := _diff_in_rect(before, after, rect)
	note("    %d live puffs before the click; %d px of the plume's own window "
			% [live_before, n] + "changed the instant it was removed")
	check("G the plume vanished IN THE SAME FRAME, in pixels", n > 300,
			"%d px" % n)
	check("G ...and no orphaned fitting was left", entities("tool_emitter").is_empty(),
			"%d fittings" % entities("tool_emitter").size())
	await shot("removed")

	# Undo brings the crate, the fitting and the plume back.
	var r := Sandbox.undo()
	await frames(14)
	note("    undo said: %s" % r.get("text", ""))
	link = _first()
	check("G Z brings the emitter back", link != null)
	if link != null:
		await wait(1.0)
		check("G ...and it is puffing again", link.live_particles() > 0,
				"%d live" % link.live_particles())


# =====================================================================
#  I. fling, cleanup, save, load
# =====================================================================
func i_lifecycle() -> void:
	if link == null:
		return
	note("--- I. fling, cleanup, save, load ----------------------------------")
	crate = link.body_b as RigidBody3D
	if crate == null or not is_instance_valid(crate):
		crate = WeldLink.root_of(link.body_a)
	await pick_tool("Grip Beam")
	var found := await aim_from_ring(crate, 3.6)
	check("I the beam can latch a crate with an emitter on it", found)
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
		check("I the emitter survived being flung", _links().size() == 1,
				"%d links" % _links().size())
		link = _first()
		check("I ...and it is still puffing",
				link != null and link.live_particles() > 0)

	if link == null:
		return
	link.set_rate(17.0)
	link.set_plume(1.8)
	link.set_effect(EmitterFx.STEAM)
	await frames(3)
	check("I the slot saves", Sandbox.save_slot(SLOT))
	Sandbox.cleanup()
	await frames(12)
	check("I cleanup took the emitter with it", _links().is_empty(),
			"%d links" % _links().size())
	check("I the slot loads", Sandbox.load_slot(SLOT))
	await frames(16)
	link = _first()
	if not check("I an emitter came back", link != null):
		return
	note("    reloaded: %s at %.0f/s, plume %.1fx, on=%s"
			% [link.effect_name(), link.rate, link.plume, link.on])
	check_near("I the rate survived the round trip", link.rate, 17.0, 0.01)
	check_near("I ...and the plume size", link.plume, 1.8, 0.01)
	check("I ...and the effect", link.effect == EmitterFx.STEAM,
			"%s" % link.effect_name())
	await wait(1.2)
	check("I ...and the loaded emitter is emitting", link.live_particles() > 0,
			"%d live" % link.live_particles())
	var c := link.plume_aabb().get_center()
	var side := link.plume_direction().cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	await stand(Vector3(c.x, Yard.PLAZA_Y + 0.05, c.z) + side * 4.5, c)
	await shot("loaded")


# =====================================================================
#  helpers
# =====================================================================
func _band_emission(l: EmitterLink) -> float:
	var b := l.body_a as RigidBody3D
	if b == null or not is_instance_valid(b):
		return -1.0
	var mi := SandboxEntity.mesh_of(b)
	var idx := SandboxEntity.surface_index(b, "hazard")
	if mi == null or idx < 0:
		return -1.0
	var m := mi.get_surface_override_material(idx) as StandardMaterial3D
	if m == null or not m.emission_enabled:
		return 0.0
	return m.emission_energy_multiplier


## The screen rectangle a world AABB projects into, padded, clamped to the
## frame. Every pixel test here is restricted to it, so a cloud drifting across
## the sky can never be read as a puff.
func _screen_rect(box: AABB, pad: int) -> Rect2i:
	var cam: Camera3D = player.camera
	var vp := _tree.root.get_visible_rect().size
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for i in 8:
		var c := box.get_endpoint(i)
		if cam.is_position_behind(c):
			continue
		var s := cam.unproject_position(c)
		lo = Vector2(minf(lo.x, s.x), minf(lo.y, s.y))
		hi = Vector2(maxf(hi.x, s.x), maxf(hi.y, s.y))
	if lo.x > hi.x:
		return Rect2i(0, 0, 0, 0)
	var x0 := clampi(int(lo.x) - pad, 0, int(vp.x) - 1)
	var y0 := clampi(int(lo.y) - pad, 0, int(vp.y) - 1)
	var x1 := clampi(int(hi.x) + pad, 0, int(vp.x) - 1)
	var y1 := clampi(int(hi.y) + pad, 0, int(vp.y) - 1)
	return Rect2i(x0, y0, maxi(x1 - x0, 0), maxi(y1 - y0, 0))


## How many pixels of `rect` differ between two frames by more than a threshold
## no compression or dither can produce. Sampled every pixel: these windows are
## small and a plume can be thin.
func _diff_in_rect(a: Image, b: Image, rect: Rect2i) -> int:
	if rect.size.x <= 0 or rect.size.y <= 0:
		return 0
	var w := mini(a.get_width(), b.get_width())
	var h := mini(a.get_height(), b.get_height())
	var n := 0
	for y in range(rect.position.y, mini(rect.position.y + rect.size.y, h)):
		for x in range(rect.position.x, mini(rect.position.x + rect.size.x, w)):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.05:
				n += 1
	return n


func _mean_in_rect(img: Image, rect: Rect2i) -> Color:
	if rect.size.x <= 0 or rect.size.y <= 0:
		return Color.BLACK
	var acc := Vector3.ZERO
	var n := 0
	for y in range(rect.position.y, mini(rect.position.y + rect.size.y, img.get_height())):
		for x in range(rect.position.x, mini(rect.position.x + rect.size.x, img.get_width())):
			var c := img.get_pixel(x, y)
			acc += Vector3(c.r, c.g, c.b)
			n += 1
	if n == 0:
		return Color.BLACK
	acc /= float(n)
	return Color(acc.x, acc.y, acc.z)


## [count over §2.4's ceiling, and the brightest pixel's r, g, b] inside a
## rectangle. The all-three-channels rule `palette_audit.gd` uses.
func _over_ceiling_in(img: Image, rect: Rect2i) -> Array:
	var n := 0
	var best := -1
	var out := [0, 0, 0, 0]
	if rect.size.x <= 0 or rect.size.y <= 0:
		return out
	for y in range(rect.position.y, mini(rect.position.y + rect.size.y, img.get_height())):
		for x in range(rect.position.x, mini(rect.position.x + rect.size.x, img.get_width())):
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
