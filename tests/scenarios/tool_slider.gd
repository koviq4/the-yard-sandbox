extends ToolScenario
## THE SLIDER: free on one axis, rigid on the other five, held to the hinge's bar.
##
## `tool_axis.gd` sets the standard this file is measured against — it fires the
## same angular impulse about each of three axes in turn and reports **75.25 deg
## about the hinge and 0.000 deg off it**. A slider is that claim with three more
## degrees of freedom locked, so the rig is the same shape: the same push is
## given along the rail and across it, and the same torque is given about all
## three axes, and what must move moves a long way while what must not moves by
## nothing at all.
##
## THE PISTON IS HORIZONTAL AND THAT IS THE POINT. Gravity is then permanently
## perpendicular to the rail, so the carriage hanging in mid-air unsupported for
## five seconds IS the off-axis measurement — the constraint is being asked to
## carry 733 N the whole time and every millimetre it gives shows up in the
## number. A vertical lift would have had gravity pointing along the free axis,
## where it proves nothing.
##
## Sections F..J are what every constraint here is held to: it survives the Grip
## Beam, it goes when a prop goes, Z brings it back, and it comes out of a save
## slot on the same stroke at the same place.

const CRATE := "prop_crate_wood"
const SLOT := "slider_test"

const RIG_Y := 1.5                     ## metres over the plaza
const BASE_X := 0.0
const CAR_X := 2.2
const STROKE := 6.0                    ## metres of travel this rig is built with

## The bars, copied from tool_axis.gd rather than invented: the free axis must
## give a lot and the locked ones must give essentially nothing.
const FREE_MIN := 1.0                  ## metres the rail must give
const RIGID_MAX := 0.002               ## ...and the most, in metres, the others may
const RIGID_DEG := 0.05                ## ...and in degrees

var base: RigidBody3D
var car: RigidBody3D
var link: SliderLink
var face_normal := Vector3.RIGHT


func run() -> void:
	await boot()
	await a_build_the_piston()
	await b_free_along_the_rail()
	await c_rigid_across_it()
	await d_it_cannot_turn()
	await e_the_end_stops_and_friction()
	await f_the_beam()
	await g_removal()
	await h_undo()
	await i_save_and_load()
	await clear_props()
	note("tool_slider complete")


func _link_of() -> SliderLink:
	for c in ToolConstraint.all(_tree):
		if c is SliderLink:
			return c as SliderLink
	return null


# =====================================================================
#  A. build it with the real tool
# =====================================================================
func a_build_the_piston() -> void:
	note("--- A. a horizontal piston, built with the real tool ---------------")
	var y := Yard.PLAZA_Y + RIG_Y
	base = await place_frozen(CRATE, Vector3(BASE_X, y, 0.0))
	car = Props.spawn(CRATE, Transform3D(Basis.IDENTITY, Vector3(CAR_X, y, 0.0)))
	await frames(2)
	car.linear_velocity = Vector3.ZERO
	car.freeze = true
	await frames(2)

	var got := await pick_tool("Slider")
	check("A the belt has the Slider", got, mount.active_name())
	var t := mount.active()
	check("A the HUD names the setting - and = will move",
			_hud_shows_first_setting(t), mount.hud().shown_setting())
	# A LONGER STROKE THAN THE DEFAULT, set through the tool's own setting path
	# so this is the spawn menu's slider and not a poke at a field.
	t.set_setting("travel", STROKE)
	check("A the stroke setting took", absf(float(t.settings()[0]["value"])
			- STROKE) < 0.01, "%s" % [t.settings()[0]])
	# THE DEFAULT IS SET AGAINST THE LIBRARY, like every other tool's: a lift
	# built out of the game's own 1.00 m crate has to go somewhere.
	var crate_h: float = 2.0 * float(Props.prop_meta(CRATE).get("half_height", 0.5))
	note("    default stroke %.2f m against the crate's own %.2f m height = %.2fx"
			% [SliderLink.TRAVEL_DEFAULT, crate_h,
					SliderLink.TRAVEL_DEFAULT / maxf(crate_h, 1e-3)])
	check("A a default slider's stroke is at least two crate-heights",
			SliderLink.TRAVEL_DEFAULT >= crate_h * 2.0,
			"%.2f m against %.2f m" % [SliderLink.TRAVEL_DEFAULT, crate_h])

	var a := await click_prop(base, 4.2)
	check("A clicked the frozen base", a)
	# The SECOND click decides the axis: it is the normal of the face the
	# crosshair is on. Read it off the ray first, so the check below is "the rail
	# went through the face I clicked" and not an assumption.
	var hit := await aim_face(car, Vector3.RIGHT)
	if not check("A found the carriage's +X face with the crosshair",
			not hit.is_empty()):
		return
	face_normal = hit.get("normal", Vector3.RIGHT)
	note("    the crosshair is on a face whose normal is %s" % face_normal)
	# The pending cord is checked HERE and not straight after the first click:
	# it runs from prop A's click point to wherever the crosshair is now, and
	# immediately after that click the crosshair has not moved, so the cord is
	# correctly of zero length and correctly not drawn.
	check("A the tool is visibly half-done (a pending cord is drawn)",
			mount.ghost_link_visible(), t.tool_hint())
	await click(MOUSE_BUTTON_LEFT)
	await frames(6)
	link = _link_of()
	if not check("A a slider exists", link != null):
		return
	note("    stroke %.2f m, friction %.1f /s, axis %s"
			% [link.travel, link.friction, link.world_axis()])
	check("A the slide axis IS the normal of the face that was clicked",
			link.world_axis().dot(face_normal.normalized()) > 0.99,
			"axis %s vs face normal %s" % [link.world_axis(), face_normal])
	check("A §1's constraint render: the RAIL is really drawn",
			link.rail_visible())
	check("A ...and the collar is on the carriage's own click point",
			link.collar_position().distance_to(link.carriage_point()) < 0.02,
			"%.4f m apart" % link.collar_position().distance_to(link.carriage_point()))
	check("A it went on the undo stack", Sandbox.undo_depth() > 0,
			"%s" % [Sandbox.undo_labels()])

	car.freeze = false
	car.sleeping = false
	await stand(Vector3(CAR_X + 1.0, Yard.PLAZA_Y + 0.05, 6.4),
			Vector3(CAR_X * 0.5, y, 0.0))
	await frames(6)
	await shot("slider_piston")


# =====================================================================
#  B. the rail is free — and gravity is not on it
# =====================================================================
func b_free_along_the_rail() -> void:
	if link == null:
		return
	note("--- B. a push ALONG the rail ---------------------------------------")
	var axis := link.world_axis()
	var s0 := link.travel_now()
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.sleeping = false
	car.apply_central_impulse(axis * 150.0)
	var worst_off := 0.0
	var t := 0.0
	while t < 1.2:
		await _tree.physics_frame
		t += 1.0 / 60.0
		worst_off = maxf(worst_off, link.off_axis())
	var moved := link.travel_now() - s0
	note("    150 N*s along the rail moved the carriage %.4f m; worst distance "
			% moved + "off the rail during the run %.6f m" % worst_off)
	check("B the carriage slides FREELY along its own axis", absf(moved) > FREE_MIN,
			"%.4f m" % moved)
	check("B ...without ever leaving the rail", worst_off < RIGID_MAX,
			"%.6f m off" % worst_off)
	await shot("slider_extended")


# =====================================================================
#  C. every other direction is rigid — including the one gravity is on
# =====================================================================
func c_rigid_across_it() -> void:
	if link == null:
		return
	note("--- C. the same push ACROSS the rail, and five seconds of gravity --")
	var axis := link.world_axis()
	var perp1 := axis.cross(Vector3.UP)
	if perp1.length() < 0.1:
		perp1 = axis.cross(Vector3.FORWARD)
	perp1 = perp1.normalized()
	var perp2 := axis.cross(perp1).normalized()

	for pair in [["perpendicular A", perp1], ["perpendicular B", perp2]]:
		var label: String = pair[0]
		var d: Vector3 = pair[1]
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
		await frames(4)
		var p0 := link.carriage_point()
		car.sleeping = false
		car.apply_central_impulse(d * 150.0)
		var worst := 0.0
		var t := 0.0
		while t < 1.0:
			await _tree.physics_frame
			t += 1.0 / 60.0
			worst = maxf(worst, link.off_axis())
		var e := link.carriage_point() - p0
		var off := (e - axis * e.dot(axis)).length()
		note("    %s: the carriage moved %.6f m off the rail (worst during the "
				% [label, off] + "run %.6f m)" % worst)
		check("C the slider is RIGID across %s" % label,
				off < RIGID_MAX and worst < RIGID_MAX,
				"%.6f m, worst %.6f m" % [off, worst])

	# ...AND GRAVITY IS A PUSH ACROSS THE RAIL THAT NEVER STOPS. The carriage is
	# 74.8 kg hanging in mid-air off a horizontal rod: it is being asked for
	# 733 N for five seconds, and every millimetre it gives is in this number.
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	await frames(4)
	var y0: float = car.global_position.y
	var worst_g := 0.0
	var t2 := 0.0
	while t2 < 5.0:
		await _tree.physics_frame
		t2 += 1.0 / 60.0
		worst_g = maxf(worst_g, link.off_axis())
	var drop: float = y0 - car.global_position.y
	note("    five seconds of gravity on a %.2f kg carriage: it dropped %.6f m "
			% [car.mass, drop] + "and the worst distance off the rail was %.6f m"
			% worst_g)
	check("C the carriage hangs in mid-air on a horizontal rail and does not sag",
			absf(drop) < RIGID_MAX and worst_g < RIGID_MAX,
			"dropped %.6f m, worst %.6f m off" % [drop, worst_g])
	check("C ...and it is still on the plaza's level, not on the plaza",
			car.global_position.y > Yard.PLAZA_Y + 1.0,
			"y = %.3f" % car.global_position.y)


# =====================================================================
#  D. and it cannot turn at all
# =====================================================================
func d_it_cannot_turn() -> void:
	if link == null:
		return
	note("--- D. a torque about each of the three axes -----------------------")
	var axis := link.world_axis()
	var perp1 := axis.cross(Vector3.UP)
	if perp1.length() < 0.1:
		perp1 = axis.cross(Vector3.FORWARD)
	perp1 = perp1.normalized()
	var worst := 0.0
	var which := ""
	for pair in [["the rail's own axis", axis], ["perpendicular A", perp1],
			["perpendicular B", axis.cross(perp1).normalized()]]:
		var label: String = pair[0]
		var d: Vector3 = pair[1]
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
		await frames(4)
		car.sleeping = false
		car.apply_torque_impulse(d * 900.0)
		var w := 0.0
		var t := 0.0
		while t < 1.0:
			await _tree.physics_frame
			t += 1.0 / 60.0
			w = maxf(w, link.rotation_error_deg())
		note("    900 N*m*s about %s: worst rotation %.6f deg" % [label, w])
		if w > worst:
			worst = w
			which = label
	check("D the carriage cannot turn on its rail, about ANY axis",
			worst < RIGID_DEG, "worst %.6f deg about %s" % [worst, which])
	car.angular_velocity = Vector3.ZERO


# =====================================================================
#  E. the end stops, and the friction setting
# =====================================================================
func e_the_end_stops_and_friction() -> void:
	if link == null:
		return
	note("--- E. the end stops and the friction setting ----------------------")
	var axis := link.world_axis()
	var half := link.travel * 0.5
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.sleeping = false
	car.apply_central_impulse(axis * 900.0)          # ~12 m/s at the stop
	var t := 0.0
	var furthest := -1e9
	while t < 2.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		furthest = maxf(furthest, link.travel_now())
	note("    a 12 m/s shove reached %.4f m along a stroke whose stop is at "
			% furthest + "%.4f m" % half)
	check("E the carriage is stopped by the end of its own stroke",
			furthest <= half + 0.01, "%.4f m against %.4f m" % [furthest, half])
	check("E ...and it really got there (the stop is not the middle)",
			furthest > half - 0.05, "%.4f m" % furthest)
	check("E ...and the link says it is at a stop", link.at_stop())

	# FRICTION. At 0 the same shove keeps the carriage moving for a second; wound
	# up, it stops it inside a few frames. Set through the tool's own path.
	var tool_ref := mount.get_node_or_null("MultiTool/SliderTool") as SliderTool
	for f in [0.0, SliderLink.FRICTION_MAX]:
		link.friction = float(f)
		car.linear_velocity = Vector3.ZERO
		await frames(4)
		var p0 := link.travel_now()
		car.sleeping = false
		car.apply_central_impulse(-axis * 200.0)
		var t2 := 0.0
		while t2 < 1.0:
			await _tree.physics_frame
			t2 += 1.0 / 60.0
		var d := absf(link.travel_now() - p0)
		note("    friction %.1f /s: the same 200 N*s shove ran %.4f m in a second"
				% [f, d])
		if f == 0.0:
			check("E at friction 0 the carriage slides FREELY", d > 2.0,
					"%.4f m" % d)
		else:
			check("E ...and wound up it holds position instead", d < 0.6,
					"%.4f m" % d)
	link.friction = 0.0
	if tool_ref != null:
		tool_ref.set_setting("friction", 0.0)
	car.linear_velocity = Vector3.ZERO
	await frames(4)


# =====================================================================
#  F. the Grip Beam
# =====================================================================
func f_the_beam() -> void:
	if link == null:
		return
	note("--- F. grabbing and flinging the carriage --------------------------")
	await pick_tool("Grip Beam")
	var found := await aim_from_ring(car, 3.6)
	check("F found the carriage with the crosshair", found)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	var worst_off := 0.0
	var worst_deg := 0.0
	# Haul it about: back, forward, and turn the whole body while holding it.
	for step in [[KEY_S, 1.0], [KEY_W, 1.0], [KEY_A, 0.8], [KEY_D, 0.8]]:
		await key(int(step[0]) as Key, true)
		var t := 0.0
		while t < float(step[1]):
			await _tree.physics_frame
			t += 1.0 / 60.0
			worst_off = maxf(worst_off, link.off_axis())
			worst_deg = maxf(worst_deg, link.rotation_error_deg())
		await key(int(step[0]) as Key, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(30)
	# THE BOUND IS ARITHMETIC AND IT IS THE BEAM'S OWN. Everything else in this
	# file measures a carriage that nothing is fighting, and gets 0.000009 m. The
	# beam is different in kind: it is a spring in its own `_physics_process`
	# whose blow-up guard is `GripBeam.MAX_ACCEL`, and a force applied to a body
	# is invisible to every other node until the server integrates it — the
	# constraint cannot see it and cannot pre-empt it. So the carriage is snapped
	# back onto the rail every single step and the most it can ever be off is ONE
	# STEP of that spring, `a*dt^2`. That is what is checked, plus the thing that
	# actually matters: nothing is left over when the beam lets go.
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var bound := GripBeam.MAX_ACCEL * dt * dt
	note("    hauled on for 3.6 s: worst %.6f m off the rail (one step of the "
			% worst_off + "beam's own %.0f m/s^2 guard is %.4f m), worst %.6f deg"
			% [GripBeam.MAX_ACCEL, bound, worst_deg])
	check("F the beam cannot pull the carriage further off its rail than one "
			+ "step of its own spring", worst_off < bound,
			"%.6f m against %.4f m" % [worst_off, bound])
	note("    with the beam let go, the carriage is %.6f m off the rail"
			% link.off_axis())
	check("F ...and nothing is left over once it lets go",
			link.off_axis() < RIGID_MAX, "%.6f m" % link.off_axis())
	check("F ...nor twist it on it", worst_deg < RIGID_DEG, "%.6f deg" % worst_deg)
	check("F ...and the slider survived", constraints_of(SliderLink.KIND) == 1,
			"%d sliders" % constraints_of(SliderLink.KIND))
	await shot("slider_after_the_beam")


# =====================================================================
#  G. remove a member
# =====================================================================
func g_removal() -> void:
	note("--- G. removing the carriage ---------------------------------------")
	await pick_tool("Remover")
	var found := await aim_from_ring(car, 3.6)
	check("G found the carriage to remove", found)
	await click(MOUSE_BUTTON_LEFT)
	await frames(12)
	check("G the carriage is gone", not is_instance_valid(car))
	check("G ...and the slider went with it",
			constraints_of(SliderLink.KIND) == 0,
			"%d left" % constraints_of(SliderLink.KIND))


# =====================================================================
#  H. undo
# =====================================================================
func h_undo() -> void:
	note("--- H. Z brings it back --------------------------------------------")
	var r := Sandbox.undo()
	await frames(12)
	note("    undo said: %s" % r.get("text", ""))
	check("H undo restored the carriage and the slider on it",
			constraints_of(SliderLink.KIND) == 1,
			"%d sliders after Z" % constraints_of(SliderLink.KIND))
	link = _link_of()
	if link == null:
		return
	car = link.body_b as RigidBody3D
	check("H ...and the rail is drawn again", link.rail_visible())


# =====================================================================
#  I. save and load
# =====================================================================
func i_save_and_load() -> void:
	if link == null:
		return
	note("--- I. a save slot -------------------------------------------------")
	# Park the carriage AWAY from the middle of its stroke, which is the case a
	# naive save gets wrong: `slide()` puts s = 0 wherever the carriage is when
	# it is called, so a lift saved at the top of its travel would come back
	# believing the top was the middle and would have half a stroke each way
	# from there.
	car.linear_velocity = Vector3.ZERO
	car.sleeping = false
	car.apply_central_impulse(-link.world_axis() * 160.0)
	await wait(1.0)
	car.linear_velocity = Vector3.ZERO
	await frames(6)
	link.friction = 3.0
	await frames(6)
	var s0 := link.travel_now()
	var travel0 := link.travel
	var fric0 := link.friction
	var axis0 := link.world_axis()
	var car_pos := car.global_position
	note("    saving with the carriage %.4f m off the middle of a %.2f m stroke"
			% [s0, travel0])
	check("I ...and it really is off the middle", absf(s0) > 0.3, "%.4f m" % s0)
	check("I the slot saves", Sandbox.save_slot(SLOT))
	Sandbox.cleanup()
	await frames(10)
	check("I ...and cleanup took the slider with it",
			constraints_of(SliderLink.KIND) == 0)
	check("I the slot loads", Sandbox.load_slot(SLOT))
	await frames(12)
	link = _link_of()
	if not check("I a slider came back", link != null):
		return
	note("    stroke %.2f -> %.2f, friction %.1f -> %.1f, s %.4f -> %.4f"
			% [travel0, link.travel, fric0, link.friction, s0, link.travel_now()])
	check_near("I the stroke survived the round trip", link.travel, travel0, 0.01)
	check_near("I ...and the friction", link.friction, fric0, 0.01)
	check("I ...and the AXIS", link.world_axis().dot(axis0) > 0.999,
			"%s vs %s" % [link.world_axis(), axis0])
	check_near("I ...and WHERE ON THE STROKE the carriage was",
			link.travel_now(), s0, 0.02)
	var lb := link.body_b as RigidBody3D
	if lb != null:
		check_vec_near("I ...and the carriage itself is where it was",
				lb.global_position, car_pos, 0.03)
	check("I ...and the rail is drawn", link.rail_visible())
	await shot("slider_loaded")
