extends ToolScenario
## NO-COLLIDE: the two props you clicked pass through each other, and go on
## colliding with everything else.
##
## BOTH HALVES ARE TESTED, and the second one is the one a lazy implementation
## fails: turning off a prop's collision layer would make it "pass through" the
## other prop and also through the plaza, which is not the feature. So this runs
## the SAME manoeuvre twice - drive one crate into another with the Grip Beam -
## once with no-collide and once without, and compares. The control is what makes
## the measurement mean anything: without the tool the crates cannot get closer
## than about a crate's width, and with it their centres coincide.

## THE MEASUREMENT IS A SEPARATING-AXIS GAP, NOT A CENTRE DISTANCE. Two 1 m
## crates are interpenetrating exactly when the largest of |dx|, |dy|, |dz| is
## under 1 m - a centre distance of 1.05 m can be either "touching, side by side"
## or "one corner inside the other", and only the axis form tells them apart.
## MEASURED, both of them. Driving a crate into a plain crate with the beam at
## full authority - the player walking into it, the beam refusing to give up -
## bulldozed the target 13.9 m across the plaza and STILL never closed the axis
## gap below 0.703 m: an impulse solver lets a hard shove sink a few tens of
## centimetres in and then pushes it back out. The same manoeuvre through a
## no-collide closed to 0.060 m and moved the target 0.000 m. Two populations an
## order of magnitude apart, so the thresholds sit in the gap between them.
const OVERLAP_MAX := 0.30     ## largest axis gap below this = they are inside each other
const CONTROL_MIN := 0.55     ## ...and above this = solid crates, merely squashed


func run() -> void:
	await boot()
	var control := await _drive_together(false)
	var overlap := await _drive_together(true)
	note("--- summary --------------------------------------------------------")
	note("    plain crates: %.3f m; no-collided crates: %.3f m (1.00 m = just touching)"
			% [control, overlap])
	check("without the tool, two crates cannot occupy the same place",
			control > CONTROL_MIN, "smallest axis gap %.3f m" % control)
	check("...and the difference is an order of magnitude, not a tolerance",
			control > overlap * 4.0, "%.3f m vs %.3f m" % [control, overlap])
	check("WITH the tool, they pass straight through each other",
			overlap < OVERLAP_MAX, "smallest axis gap %.3f m" % overlap)
	await _t3_ground()
	await _t4_cleanup()
	note("tool_nocollide complete")


var _a: RigidBody3D
var _b: RigidBody3D


## Put two crates out, optionally no-collide them, then use the Grip Beam to
## drive one into the other. Returns how close their centres got.
func _drive_together(use_tool: bool) -> float:
	note("--- driving one crate into another (%s) ----------------"
			% ("no-collided" if use_tool else "control, no tool"))
	await clear_props()
	_a = await place("prop_crate_wood", -1.6, 0.0)
	_b = await place("prop_crate_wood", 1.6, 0.0)
	await stand(Vector3(-1.6, Yard.PLAZA_Y + 0.05, 4.2), _a.global_position)
	if use_tool:
		await pick_tool("No-Collide")
		var c1 := await click_point(_a.global_position)
		check("clicked the first crate", c1 == _a,
				"landed on %s" % (c1.name if c1 else "<nothing>"))
		var c2 := await click_point(_b.global_position)
		check("clicked the second crate", c2 == _b,
				"landed on %s" % (c2.name if c2 else "<nothing>"))
		await frames(4)
		check("a no-collide link exists", constraints_of("nocollide") == 1,
				"%d links" % constraints_of("nocollide"))

	await pick_tool("Grip Beam")
	await aim_at(_a.global_position)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	if beam.held_body() != _a:
		check("grabbed the crate to drive with", false, "held nothing")
		return 99.0
	var b_start := _b.global_position
	var closest := 99.0
	# Pull the crate in close and then WALK INTO the other one. Merely aiming at
	# the second crate is not enough: the beam holds its load a fixed distance
	# from the player, so the carried crate stops short and the measurement says
	# nothing. Walking closes that distance until the player's own capsule is up
	# against the target and the carried crate is inside it.
	await scroll(false, 6)
	var t := 0.0
	await key(KEY_W, true)
	while t < 3.4:
		player.look_at_point(_b.global_position)
		await _tree.physics_frame
		t += 1.0 / 60.0
		var d: Vector3 = (_a.global_position - _b.global_position).abs()
		closest = minf(closest, maxf(d.x, maxf(d.y, d.z)))
	await key(KEY_W, false)
	note("    smallest separating-axis gap %.4f m; the second crate was shoved %.3f m"
			% [closest, b_start.distance_to(_b.global_position)])
	var shoved := b_start.distance_to(_b.global_position)
	if use_tool:
		check("...and the second crate was not shoved out of the way at all",
				shoved < 0.25, "it moved %.3f m" % shoved)
		await shot("crates_passing_through_each_other")
	else:
		check("the control really did collide (the target got bulldozed)",
				shoved > 1.0, "it moved %.3f m" % shoved)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(4)
	return closest


# =====================================================================
#  ...but they still collide with the world
# =====================================================================
func _t3_ground() -> void:
	note("--- but they still collide with everything else ---------------------")
	await settle([_a, _b], 8.0)
	var half := 0.5
	note("    after settling: a y=%.3f  b y=%.3f  (plaza top y=%.3f)"
			% [_a.global_position.y, _b.global_position.y, Yard.PLAZA_Y])
	check("a no-collided prop still rests ON the plaza, not through it",
			_a.global_position.y > Yard.PLAZA_Y + half - 0.12
			and _b.global_position.y > Yard.PLAZA_Y + half - 0.12,
			"a y=%.3f b y=%.3f" % [_a.global_position.y, _b.global_position.y])

	# ...and a THIRD prop still collides with both of them.
	var ball := Props.spawn("prop_sphere_metal", Transform3D(Basis.IDENTITY,
			_a.global_position + Vector3(0.0, 3.0, 0.0)))
	await settle([ball, _a], 9.0)
	note("    a steel ball dropped on one of them rests at y=%.3f" % ball.global_position.y)
	check("...and a third prop still collides with a no-collided one",
			ball.global_position.y > _a.global_position.y + 0.2,
			"ball y=%.3f vs crate y=%.3f" % [ball.global_position.y, _a.global_position.y])
	await shot("nocollided_pair_on_the_plaza")
	ball.queue_free()
	await frames(4)


func _t4_cleanup() -> void:
	note("--- removing one end ------------------------------------------------")
	await pick_tool("Remover")
	var found := await aim_from_ring(_b, 3.6)
	check("found the crate to remove", found)
	await click(MOUSE_BUTTON_LEFT)
	await frames(10)
	check("the prop is gone", not is_instance_valid(_b))
	check("...and the no-collide link went with it", constraints_of("nocollide") == 0,
			"%d left" % constraints_of("nocollide"))
	await frames(20)
	await clear_props()
