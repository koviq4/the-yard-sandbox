extends ToolScenario

## THE PHYSICS TOOL — one prop's own gravity, friction and bounciness.
##
##   A. one click fits it, RMB puts the prop back, and the hint reads all three
##   B. GRAVITY IS REAL: a dropped crate's measured acceleration is
##      `WorldGravity.world_g() x the multiplier`, at three settings
##   C. IT COMPOSES WITH EVERY WORLD PRESET — earth, moon, zero and heavy — which
##      is the thing an absolute m/s^2 could not do
##   D. FRICTION IS REAL: the same shove slides measurably further at 0.2x
##   E. BOUNCE IS REAL: the same drop rebounds measurably higher at 0.90
##   F. AND IT COMPOSES WITH THE RAIN, because friction is a multiplier on the
##      shared material and not a replacement for it
##   G. §2 HARD RULE 5: you cannot see that a crate is frictionless, so the prop
##      wears a tag whose three bars ARE the three values, and the HUD says so
##   H. fling with the beam, delete, undo, cleanup, save and load

const SLOT := "tool_physprops_test"
const DROP := 14.0               ## metres above the plaza for the gravity drops

var crate: RigidBody3D
var link: PhysicsLink
var _env: YardEnv


func run() -> void:
	await boot()
	_env = YardEnv.of(_tree)
	await a_fit_one()
	await g_the_tag()
	await b_gravity_is_real()
	await c_it_composes_with_the_world()
	await d_friction_is_real()
	await e_bounce_is_real()
	await f_it_composes_with_the_rain()
	await h_lifecycle()
	if _env != null:
		_env.reset()
	await frames(4)
	note("tool_physprops complete")


func _links() -> Array:
	return links_of(PhysicsLink.KIND)


func _first() -> PhysicsLink:
	var all := _links()
	return all[0] as PhysicsLink if not all.is_empty() else null


# =====================================================================
#  A. one click
# =====================================================================
func a_fit_one() -> void:
	note("--- A. one click fits the device ------------------------------------")
	check("A Physics is on the belt", await pick_tool("Physics"),
			"belt: %s" % [tool_names()])
	var t := mount.active() as PhysicsTool
	if not check("A ...and it is a PhysicsTool", t != null):
		return
	crate = await place("prop_crate_wood", 0.0, 0.0)
	if not check("A a crate", crate != null):
		return
	var found := await aim_from_ring(crate, 3.4)
	check("A the crosshair is on the crate", found)
	await frames(2)
	check("A the ghost shows what the click will take", mount.ghost_visible())
	note("    hint before the click: %s" % t.tool_hint())
	var zaps_before := zaps().size()
	await click(MOUSE_BUTTON_LEFT)
	await frames(4)
	link = _first()
	check("A one click made one device", _links().size() == 1,
			"%d links" % _links().size())
	check("A ...and it zapped", zaps().size() > zaps_before)
	if not check("A the device is live", link != null):
		return
	check("A it is on the crate, with one end", link.body_a == crate
			and link.body_b == null)
	note("    hint with the device under the crosshair: %s" % t.tool_hint())
	# A FRESH DEVICE MUST CHANGE NOTHING until a setting is moved: the bounce
	# comes from the prop's own material, not from a number typed here.
	link.reset()
	await frames(2)
	check("A a reset device leaves the prop exactly as it was made",
			link.is_default() and is_equal_approx(link.effective_bounce(),
					PhysicsLink.base_bounce(crate)),
			"g %.2f mu %.2f e %.3f against the material's %.3f"
					% [link.gravity, link.friction, link.effective_bounce(),
					PhysicsLink.base_bounce(crate)])
	check("A ...and the friction it hands the solver is the library's own",
			absf(link.effective_friction() - PhysicsLink.base_friction(crate)) < 1e-4,
			"%.4f against %.4f" % [link.effective_friction(),
					PhysicsLink.base_friction(crate)])

	# A SECOND CLICK PUSHES THE SETTINGS rather than stacking a second device.
	t.set_setting("gravity", 0.5)
	t.set_setting("friction", 2.0)
	t.set_setting("bounce", 0.40)
	await click(MOUSE_BUTTON_LEFT)
	await frames(4)
	check("A a second click does not stack a second device", _links().size() == 1,
			"%d" % _links().size())
	check("A ...it pushes the tool's settings onto the one that is there",
			is_equal_approx(link.gravity, 0.5) and is_equal_approx(link.friction, 2.0)
					and is_equal_approx(link.bounce, 0.40),
			"%.2f / %.2f / %.2f" % [link.gravity, link.friction, link.bounce])
	# RMB puts the prop back and takes the tag with it.
	var was_scale := crate.gravity_scale
	await click(MOUSE_BUTTON_RIGHT)
	await frames(4)
	check("A RMB puts the prop back the way it was made", _links().is_empty(),
			"%d devices" % _links().size())
	check("A ...and really hands the body back its own gravity scale",
			is_equal_approx(crate.gravity_scale, 1.0),
			"gravity_scale %.2f (was %.2f under the device)"
					% [crate.gravity_scale, was_scale])
	await click(MOUSE_BUTTON_LEFT)
	await frames(4)
	link = _first()
	check("A ...and LMB fits a fresh one", link != null)


# =====================================================================
#  G. hard rule 5: the tag
# =====================================================================
func g_the_tag() -> void:
	if link == null:
		return
	note("--- G. hard rule 5: the prop wears a tag ----------------------------")
	link.set_gravity(PhysicsLink.G_MAX)
	link.set_friction(0.0)
	link.set_bounce(PhysicsLink.E_MAX * 0.5)
	await frames(4)
	var bars := link.bar_lengths()
	note("    at gravity %.1f / friction %.1f / bounce %.2f the three bars are "
			% [link.gravity, link.friction, link.bounce]
			+ "%s m" % [bars])
	check("G the tag is drawn on the prop", link.tag_visible())
	check("G ...and it has three bars", bars.size() == 3, "%d" % bars.size())
	if bars.size() != 3:
		return
	check("G the gravity bar is at the top of its range",
			absf(float(bars[0]) - PhysicsLink.BAR_MAX) < 0.01,
			"%.3f of %.3f m" % [bars[0], PhysicsLink.BAR_MAX])
	check("G ...the friction bar is at nothing, because the friction IS nothing",
			float(bars[1]) < 0.02, "%.3f m" % bars[1])
	check("G ...and the bounce bar is halfway", absf(float(bars[2])
			- PhysicsLink.BAR_MAX * 0.5) < 0.02, "%.3f m" % bars[2])
	# ...and the bars MOVE with the values, which is what makes it a readout.
	link.set_friction(PhysicsLink.MU_MAX)
	await frames(3)
	var bars2 := link.bar_lengths()
	check("G winding the friction up lengthens its bar",
			float(bars2[1]) > float(bars[1]) + 0.2,
			"%.3f -> %.3f m" % [bars[1], bars2[1]])
	# ...and the HUD says the numbers, which is the rule's own escape clause.
	await pick_tool("Physics")
	if await aim_from_ring(crate, 3.2):
		await frames(3)
		var hint := (mount.active() as PhysicsTool).tool_hint()
		note("    the hint line reads: %s" % hint)
		check("G the HUD prints the gravity, the friction AND the bounce",
				hint.contains("gravity") and hint.contains("friction")
						and hint.contains("bounce"), hint)
		check("G ...and prints the gravity in m/s2 as well as as a multiplier",
				hint.contains("m/s2"), hint)
	await stand(crate.global_position + Vector3(1.8, 0.9, 1.8),
			crate.global_position)
	await shot("the_tag")
	link.reset()
	await frames(3)


# =====================================================================
#  B. gravity is real
# =====================================================================
func b_gravity_is_real() -> void:
	note("--- B. the gravity multiplier, measured on a real drop --------------")
	await clear_props()
	link = null
	var box := await place("prop_crate_wood", -14.0, 0.0)
	if not check("B a crate to drop", box != null):
		return
	crate = box
	link = PhysicsLink.fit(box, box.global_position + Vector3(0.0, 0.5, 0.0),
			world)
	if not check("B a device on it", link != null):
		return
	for entry in [0.5, 1.0, 2.0]:
		var m := float(entry)
		link.set_gravity(m)
		await frames(3)
		var a := await _measured_g(box)
		var want := WorldGravity.world_g() * m
		note("    gravity %.1fx: measured %.3f m/s2 against world_g %.2f x %.1f "
				% [m, a, WorldGravity.world_g(), m] + "= %.3f (%.1f%%)"
				% [want, 100.0 * a / maxf(want, 0.001)])
		check("B a %.1fx prop falls at %.1fx the world's gravity" % [m, m],
				absf(a - want) < maxf(want * 0.10, 0.05),
				"%.3f against %.3f m/s2" % [a, want])
	# ...and zero really means zero.
	link.set_gravity(0.0)
	await frames(3)
	var a0 := await _measured_g(box)
	note("    gravity 0.0x: measured %.4f m/s2, and the crate is still up there"
			% a0)
	check("B gravity 0 really is zero, not a slow drift", absf(a0) < 0.05,
			"%.4f m/s2" % a0)
	link.set_gravity(1.0)
	await frames(3)


# =====================================================================
#  C. it composes with every world preset
# =====================================================================
func c_it_composes_with_the_world() -> void:
	if link == null or _env == null:
		return
	note("--- C. it composes with EVERY world gravity preset -------------------")
	var box := link.body_a as RigidBody3D
	var mult := 0.5
	link.set_gravity(mult)
	var rows: Array = []
	var bad := 0
	for id in WorldGravity.PRESET_ORDER:
		check("C the '%s' preset is set" % id, _env.set_gravity_preset(String(id)))
		await frames(6)
		var world_g := WorldGravity.world_g()
		var want := world_g * mult
		var a := await _measured_g(box)
		var ok := absf(a - want) < maxf(want * 0.10, 0.06)
		if not ok:
			bad += 1
		rows.append("%-5s world %.2f -> %.1fx = %.3f, measured %.3f%s"
				% [id, world_g, mult, want, a, "" if ok else "   <-- OFF"])
		check("C a %.1fx prop under '%s' falls at %.3f m/s2" % [mult, id, want],
				ok, "measured %.3f against %.3f" % [a, want])
	for r in rows:
		note("    %s" % r)
	check("C every preset composes", bad == 0, "%d of %d off"
			% [bad, WorldGravity.PRESET_ORDER.size()])
	# ...and the tool's own readout agrees with the world at every preset, which
	# is what the hint line promises.
	var agree := true
	for id in WorldGravity.PRESET_ORDER:
		_env.set_gravity_preset(String(id))
		await frames(2)
		if absf(link.effective_gravity() - WorldGravity.world_g() * mult) > 1e-4:
			agree = false
	check("C ...and the tool's own m/s2 readout tracks the world at every preset",
			agree)
	_env.set_gravity_preset("earth")
	await frames(6)
	link.set_gravity(1.0)
	await frames(3)


# =====================================================================
#  D. friction is real
# =====================================================================
func d_friction_is_real() -> void:
	note("--- D. the friction multiplier, measured as slide distance ----------")
	await clear_props()
	link = null
	var box := await place("prop_crate_wood", -14.0, 6.0)
	if not check("D a crate to shove", box != null):
		return
	crate = box
	link = PhysicsLink.fit(box, box.global_position + Vector3(0.0, 0.5, 0.0),
			world)
	if not check("D a device on it", link != null):
		return
	var slides: Array = []
	for entry in [2.5, 1.0, 0.2]:
		var mu := float(entry)
		link.set_friction(mu)
		await frames(4)
		var d := await _slide(box, 4.0)
		slides.append(d)
		note("    friction %.1fx (solver sees %.3f): a 4 m/s shove slid %.3f m"
				% [mu, link.effective_friction(), d])
		check("D friction %.1fx gives a real slide" % mu, d > 0.0, "%.3f m" % d)
	check("D a slippery crate slides further than a normal one",
			float(slides[2]) > float(slides[1]) * 1.5,
			"%.3f m at 0.2x against %.3f m at 1.0x" % [slides[2], slides[1]])
	check("D ...and a grippy one slides less",
			float(slides[0]) < float(slides[1]) * 0.8,
			"%.3f m at 2.5x against %.3f m at 1.0x" % [slides[0], slides[1]])
	note("    slide distance is monotonic in the setting: %.3f / %.3f / %.3f m "
			% [slides[0], slides[1], slides[2]] + "at 2.5x / 1.0x / 0.2x")
	link.set_friction(1.0)
	await frames(3)


# =====================================================================
#  E. bounce is real
# =====================================================================
func e_bounce_is_real() -> void:
	note("--- E. the bounce setting, measured as rebound height ---------------")
	await clear_props()
	link = null
	# A SPHERE, because a box lands on a corner and turns the drop into a
	# tumble; what is being measured is restitution, not topple.
	var ball := Props.spawn("prop_sphere_plastic", Transform3D(Basis.IDENTITY,
			Vector3(-14.0, Yard.PLAZA_Y + 3.0, 10.0)))
	if not check("E a ball to drop", ball != null):
		return
	crate = ball
	await settle([ball], 6.0)
	link = PhysicsLink.fit(ball, ball.global_position + Vector3(0.0, 0.2, 0.0),
			world)
	if not check("E a device on it", link != null):
		return
	var heights: Array = []
	for entry in [0.0, 0.45, 0.90]:
		var e := float(entry)
		link.set_bounce(e)
		await frames(4)
		var h := await _rebound(ball, 3.0)
		heights.append(h)
		note("    bounce %.2f: dropped from 3.00 m, rebounded %.3f m" % [e, h])
	check("E a dead prop barely rebounds", float(heights[0]) < 0.35,
			"%.3f m at bounce 0.00" % heights[0])
	check("E a bouncy one rebounds much higher",
			float(heights[2]) > float(heights[0]) + 0.6,
			"%.3f m at 0.90 against %.3f m at 0.00" % [heights[2], heights[0]])
	check("E ...and the middle setting lands in between",
			float(heights[1]) > float(heights[0])
					and float(heights[1]) < float(heights[2]),
			"%.3f / %.3f / %.3f m" % [heights[0], heights[1], heights[2]])
	link.set_bounce(PhysicsLink.base_bounce(ball))
	await frames(3)


# =====================================================================
#  F. it composes with the rain
# =====================================================================
func f_it_composes_with_the_rain() -> void:
	if link == null or _env == null:
		return
	note("--- F. and it composes with the weather ------------------------------")
	link.set_friction(2.0)
	await frames(3)
	var dry := link.effective_friction()
	var base := PhysicsLink.base_friction(link.body_a)
	check("F the weather starts dry", is_equal_approx(Props.friction_scale(), 1.0),
			"%.3f" % Props.friction_scale())
	check("F ...and a 2.0x device hands the solver twice the library's number",
			absf(dry - base * 2.0) < 1e-4, "%.4f against %.4f" % [dry, base * 2.0])
	check("F ...it rains", _env.set_weather("rain"))
	await frames(8)
	var wet := link.effective_friction()
	note("    %s at 2.0x: dry %.4f, wet %.4f (world scale %.2f, RAIN_FRICTION %.2f)"
			% [SandboxProp.kind_of(link.body_a), dry, wet,
			Props.friction_scale(), YardEnv.RAIN_FRICTION])
	check("F a prop with a device on it STILL GETS WET",
			absf(wet - base * 2.0 * YardEnv.RAIN_FRICTION) < 1e-3,
			"%.4f against %.4f" % [wet, base * 2.0 * YardEnv.RAIN_FRICTION])
	check("F ...which is a real change, not a rounding one",
			wet < dry * 0.7, "%.4f -> %.4f" % [dry, wet])
	_env.set_weather("clear")
	await frames(8)
	check("F ...and it dries out again",
			absf(link.effective_friction() - dry) < 1e-4,
			"%.4f against %.4f" % [link.effective_friction(), dry])
	link.set_friction(1.0)
	await frames(3)


# =====================================================================
#  H. fling, delete, undo, cleanup, save, load
# =====================================================================
func h_lifecycle() -> void:
	note("--- H. fling, remove, undo, cleanup, save, load ---------------------")
	await clear_props()
	link = null
	crate = await place("prop_crate_wood", 3.0, 3.0)
	if not check("H a fresh crate", crate != null):
		return
	await pick_tool("Physics")
	var t := mount.active() as PhysicsTool
	t.set_setting("gravity", 0.4)
	t.set_setting("friction", 0.3)
	t.set_setting("bounce", 0.65)
	if await aim_from_ring(crate, 3.4):
		await click(MOUSE_BUTTON_LEFT)
	await frames(4)
	link = _first()
	if not check("H the device is fitted", link != null):
		return

	# Flung with the Grip Beam — and a 0.4x crate really does hang in the air
	# longer than a 1.0x one would.
	await pick_tool("Grip Beam")
	if await aim_from_ring(crate, 3.6):
		await mouse_button(MOUSE_BUTTON_LEFT, true)
		await frames(3)
		await look(Vector2(0.0, -190.0), 10)
		await wait(0.8)
		await look(Vector2(260.0, 0.0), 8)
		await wait(0.4)
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await wait(1.4)
		check("H the device survived being flung", _links().size() == 1,
				"%d devices" % _links().size())
		check("H ...and the crate is still on its own gravity",
				is_equal_approx(WeldLink.root_of(crate).gravity_scale, 0.4),
				"gravity_scale %.2f" % WeldLink.root_of(crate).gravity_scale)
	await settle([crate], 8.0)

	# Removed.
	await pick_tool("Remover")
	if await aim_from_ring(crate, 3.6):
		await click(MOUSE_BUTTON_LEFT)
	await frames(12)
	check("H removing the prop took the device with it", _links().is_empty(),
			"%d devices" % _links().size())

	# Undone.
	var undone: Dictionary = Sandbox.undo()
	await frames(14)
	note("    undo said: %s" % undone.get("text", ""))
	link = _first()
	check("H Z brings the prop and its device back", link != null)
	if link == null:
		return
	check("H ...with the settings it had",
			is_equal_approx(link.gravity, 0.4) and is_equal_approx(link.friction, 0.3)
					and is_equal_approx(link.bounce, 0.65),
			"%.2f / %.2f / %.2f" % [link.gravity, link.friction, link.bounce])

	# Saved, cleaned, loaded.
	var mount0 := link.mount_local
	check("H the slot saves", Sandbox.save_slot(SLOT))
	Sandbox.cleanup()
	await frames(12)
	check("H cleanup took the device with it", _links().is_empty(),
			"%d devices" % _links().size())
	check("H the slot loads", Sandbox.load_slot(SLOT))
	await frames(16)
	link = _first()
	if not check("H a device came back", link != null):
		return
	note("    reloaded: gravity %.2fx, friction %.2fx, bounce %.2f, tag at %s"
			% [link.gravity, link.friction, link.bounce, link.mount_local])
	check_near("H the gravity survived the round trip", link.gravity, 0.4, 0.001)
	check_near("H ...and the friction", link.friction, 0.3, 0.001)
	check_near("H ...and the bounce", link.bounce, 0.65, 0.001)
	check("H ...and the tag is where it was put",
			link.mount_local.distance_to(mount0) < 0.01,
			"%s vs %s" % [link.mount_local, mount0])
	check("H ...and the loaded device really drives the body",
			is_equal_approx(WeldLink.root_of(link.body_a).gravity_scale, 0.4),
			"gravity_scale %.2f" % WeldLink.root_of(link.body_a).gravity_scale)
	check("H ...and the tag is drawn again", link.tag_visible())
	await stand((link.body_a as Node3D).global_position + Vector3(1.8, 0.9, 1.8),
			(link.body_a as Node3D).global_position)
	await shot("loaded")


# =====================================================================
#  measurement
# =====================================================================
## THE ACCELERATION A PROP IS REALLY FALLING AT, m/s^2.
##
## TWO THINGS ABOUT THIS INSTRUMENT ARE LOAD-BEARING and the first version of it
## had neither, which made the MOON preset read 1.034 m/s^2 against an expected
## 0.810 while earth and heavy were within 3%.
##
##  1. **THE WINDOW IS COUNTED IN PHYSICS FRAMES, EXACTLY.** `frames()` waits on
##     `process_frame`, so "wait four frames and then sixteen physics frames" is
##     a window of 16 OR 17 steps depending on where in the step the sample
##     landed — 6% of the answer, and all of it at the small end of the range.
##     `Engine.get_physics_frames()` and `physics_ticks_per_second` make it
##     exact.
##  2. **THE BODY IS GIVEN TIME TO BE FOUND BY THE GRAVITY AREA.** What actually
##     integrates a non-Earth world is an `Area3D` with `SPACE_OVERRIDE_REPLACE`
##     (`YardEnv._apply_gravity()`); the SPACE itself still holds Godot's 9.8,
##     because `ProjectSettings.default_gravity` is read once at start-up. A
##     body that has just been teleported takes a step or two to be re-detected
##     by that area, and every one of those steps falls at Earth. On the Moon
##     one such step is a quarter of the whole measurement.
##
## `Props.LINEAR_DAMP` (0.1) is NOT corrected for. Its fractional bias is
## `damp x t_mid`, which is about 4% over this window at every gravity — it is
## inside the 10% these checks allow, it is in the same direction everywhere,
## and correcting for it would be an instrument that agrees with the theory by
## construction.
func _measured_g(b: RigidBody3D) -> float:
	b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	b.freeze = true
	b.global_position = Vector3(b.global_position.x, Yard.PLAZA_Y + DROP,
			b.global_position.z)
	b.linear_velocity = Vector3.ZERO
	b.angular_velocity = Vector3.ZERO
	await frames(6)
	b.freeze = false
	b.sleeping = false
	# Settle into the gravity area before the clock starts. See note 2.
	for i in 10:
		await _tree.physics_frame
	var v0 := b.linear_velocity.y
	var f0 := Engine.get_physics_frames()
	for i in 24:
		await _tree.physics_frame
	var v1 := b.linear_velocity.y
	var f1 := Engine.get_physics_frames()
	await frames(1)
	var dt := float(f1 - f0) / float(Engine.physics_ticks_per_second)
	if dt <= 0.0:
		return 0.0
	return (v0 - v1) / dt


## How far a prop slides from a standing start when it is given `v` m/s along X.
func _slide(b: RigidBody3D, v: float) -> float:
	b.freeze = false
	b.global_position = Vector3(-14.0, Yard.PLAZA_Y + 0.52, b.global_position.z)
	b.linear_velocity = Vector3.ZERO
	b.angular_velocity = Vector3.ZERO
	await settle([b], 6.0)
	var start := b.global_position
	b.sleeping = false
	b.linear_velocity = Vector3(v, 0.0, 0.0)
	await frames(2)
	await settle([b], 8.0)
	return Vector3(b.global_position.x - start.x, 0.0,
			b.global_position.z - start.z).length()


## Drop a prop from `h` metres over the plaza and return the highest point it
## reaches on the way back up, measured from where it came to rest.
func _rebound(b: RigidBody3D, h: float) -> float:
	b.freeze = false
	b.global_position = Vector3(b.global_position.x, Yard.PLAZA_Y + h,
			b.global_position.z)
	b.linear_velocity = Vector3.ZERO
	b.angular_velocity = Vector3.ZERO
	await frames(4)
	b.sleeping = false
	# Down, then up: watch until it is rising again, then to the top of the arc.
	var t := 0.0
	var hit := false
	var peak := -1e9
	var floor_y := 1e9
	while t < 4.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		var y := b.global_position.y
		if not hit:
			floor_y = minf(floor_y, y)
			if b.linear_velocity.y > 0.2:
				hit = true
		else:
			peak = maxf(peak, y)
			if b.linear_velocity.y < 0.0 and peak > floor_y + 0.02:
				break
	if not hit:
		return 0.0
	return maxf(peak - floor_y, 0.0)
