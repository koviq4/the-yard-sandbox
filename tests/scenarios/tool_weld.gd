extends ToolScenario
## THE HEADLINE TEST: a weld that does not drift.
##
## The brief: "they must behave as one rigid body: a critic will fail a weld that
## drifts, so assert the relative transform between two welded props stays fixed
## over time and under impact."
##
## So this measures the relative transform of crate B in crate A's frame, and
## then does everything a player would do to break it: carries the pair around on
## the Grip Beam, whips it, throws it, drops it eight metres onto concrete, and
## lands a third prop on top of it. The tolerances are TIGHT on purpose (1 mm and
## 0.01 degrees) because weld_link.gd does not make a stiff joint, it merges the
## two props into one rigid body, so the honest expected answer is exactly zero
## and anything else means the merge came apart.
##
## A zero-drift check is easy to pass by accident with two props that never MOVE,
## so every phase also asserts the assembly actually went somewhere and that it
## is a live simulating body rather than a frozen one.

const DRIFT_M := 0.001         ## 1 mm
const DRIFT_DEG := 0.01

var _rel0 := Transform3D.IDENTITY
var _worst_m := 0.0
var _worst_deg := 0.0


func run() -> void:
	await boot()
	await _t1_weld_two_crates()
	await _t2_carry_and_whip()
	await _t3_throw_and_impact()
	await _t4_landed_on()
	await _t5_three_in_a_chain()
	await _t6_removing_a_member()
	await _t7_can_the_measurement_still_see_drift()
	note("WORST DRIFT OVER THE WHOLE RUN: %.6f m, %.6f deg" % [_worst_m, _worst_deg])
	note("tool_weld complete")


func _measure(label: String, a: Node3D, b: Node3D) -> Array:
	var d := drift(_rel0, relative(a, b))
	_worst_m = maxf(_worst_m, d[0])
	_worst_deg = maxf(_worst_deg, d[1])
	note("    %-34s drift %.6f m / %.6f deg" % [label, d[0], d[1]])
	return d


# =====================================================================
#  1. make the weld
# =====================================================================
var _a: RigidBody3D
var _b: RigidBody3D


func _t1_weld_two_crates() -> void:
	note("--- 1. welding two crates -------------------------------------------")
	_a = await place("prop_crate_wood", -0.55, 0.0)
	_b = await place("prop_crate_wood", 0.55, 0.0)
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 4.0), _a.global_position)
	var pos_a := _a.global_position
	var pos_b := _b.global_position

	var ok := await pick_tool("Weld")
	check("the Weld tool is in hand", ok, mount.active_name())
	var got_a := await click_point(_a.global_position)
	check("clicked the first crate", got_a == _a)
	var got_b := await click_point(_b.global_position)
	check("clicked the second crate", got_b == _b)
	await frames(4)

	check("a weld constraint exists", constraints_of("weld") == 1,
			"%d welds" % constraints_of("weld"))
	check("welding does not move either prop",
			_a.global_position.distance_to(pos_a) < 0.01
			and _b.global_position.distance_to(pos_b) < 0.01,
			"a moved %.4f m, b moved %.4f m" % [_a.global_position.distance_to(pos_a),
					_b.global_position.distance_to(pos_b)])
	check("both are recognised as welded",
			WeldLink.is_welded(_a) and WeldLink.is_welded(_b))
	var root := WeldLink.root_of(_a)
	check("...into ONE simulated body", root == WeldLink.root_of(_b) and not root.freeze,
			"root=%s frozen=%s" % [root.name, root.freeze])
	check("...whose mass is the sum of the two", absf(root.mass - 149.668) < 0.5,
			"assembly mass %.3f kg (2 x 74.834)" % root.mass)
	_rel0 = relative(_a, _b)
	await shot("welded_pair")


# =====================================================================
#  2. carry the pair on the Grip Beam and whip it about
# =====================================================================
func _t2_carry_and_whip() -> void:
	note("--- 2. carried and whipped on the Grip Beam -------------------------")
	await pick_tool("Grip Beam")
	await aim_at(_a.global_position)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	var held := beam.held_body()
	check("the beam picks the whole assembly up by one crate",
			held == WeldLink.root_of(_a), "held %s" % (held.name if held else "<none>"))
	var start_b := _b.global_position

	await look(Vector2(0.0, -190.0), 10)      # lift
	await wait(0.8)
	_measure("carried, lifted", _a, _b)
	# A real whip: 120 degrees of yaw in a third of a second, then back.
	await look(Vector2(deg_to_rad(120.0) / Player.MOUSE_SENSITIVITY, 0.0), 12)
	await wait(0.35)
	var d_whip := _measure("mid-whip", _a, _b)
	await look(Vector2(-deg_to_rad(120.0) / Player.MOUSE_SENSITIVITY, 40.0), 12)
	await wait(0.9)
	var d_after := _measure("after the whip", _a, _b)
	var travelled := start_b.distance_to(_b.global_position)
	note("    the second crate travelled %.2f m while this happened" % travelled)
	check("the assembly really moved (this is not a test of two parked crates)",
			travelled > 1.0, "%.2f m" % travelled)
	check("no drift while carried and whipped",
			d_whip[0] <= DRIFT_M and d_whip[1] <= DRIFT_DEG
			and d_after[0] <= DRIFT_M and d_after[1] <= DRIFT_DEG,
			"worst %.6f m / %.6f deg" % [maxf(d_whip[0], d_after[0]),
					maxf(d_whip[1], d_after[1])])
	await shot("welded_pair_carried")
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(2)


# =====================================================================
#  3. thrown, and dropped from height onto concrete
# =====================================================================
func _t3_throw_and_impact() -> void:
	note("--- 3. thrown, then dropped 8 m onto the plaza ----------------------")
	await settle([WeldLink.root_of(_a)], 8.0)
	var d_land := _measure("after being thrown and landing", _a, _b)
	check("no drift after the throw and the landing",
			d_land[0] <= DRIFT_M and d_land[1] <= DRIFT_DEG,
			"%.6f m / %.6f deg" % [d_land[0], d_land[1]])
	check("...and both crates are still above the plaza (the compound collider "
			+ "is real)",
			_a.global_position.y > Yard.PLAZA_Y - 0.05
			and _b.global_position.y > Yard.PLAZA_Y - 0.05,
			"a y=%.3f b y=%.3f plaza y=%.3f" % [_a.global_position.y,
					_b.global_position.y, Yard.PLAZA_Y])

	# A hard impact: lift it eight metres and let go.
	var root := WeldLink.root_of(_a)
	await stand(Vector3(_a.global_position.x, Yard.PLAZA_Y + 0.05,
			_a.global_position.z + 3.2), _a.global_position)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	if beam.held_body() != root:
		check("re-grabbed the assembly to lift it", false, "not held")
		return
	await look(Vector2(0.0, -260.0), 12)
	await scroll(true, 6)
	await wait(1.6)
	var top := _a.global_position.y
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	var peak_v := 0.0
	var t := 0.0
	while t < 2.6:
		await _tree.physics_frame
		t += 1.0 / 60.0
		peak_v = maxf(peak_v, root.linear_velocity.length())
	await settle([root], 8.0)
	note("    dropped from y=%.2f, peak speed %.2f m/s" % [top, peak_v])
	check("the drop was a real impact", peak_v > 6.0, "%.2f m/s" % peak_v)
	var d_slam := _measure("after slamming into the plaza", _a, _b)
	check("NO DRIFT AFTER A HARD IMPACT",
			d_slam[0] <= DRIFT_M and d_slam[1] <= DRIFT_DEG,
			"%.6f m / %.6f deg" % [d_slam[0], d_slam[1]])
	await shot("welded_pair_after_impact")


# =====================================================================
#  4. something heavy dropped on top of it
# =====================================================================
func _t4_landed_on() -> void:
	note("--- 4. a steel ball dropped on the welded pair ----------------------")
	var ball := Props.spawn("prop_sphere_metal", Transform3D(Basis.IDENTITY,
			_a.global_position + Vector3(0.0, 5.0, 0.0)))
	await settle([ball, WeldLink.root_of(_a)], 9.0)
	var d := _measure("after a 155 kg ball landed on it", _a, _b)
	check("no drift under a dropped load", d[0] <= DRIFT_M and d[1] <= DRIFT_DEG,
			"%.6f m / %.6f deg" % [d[0], d[1]])
	ball.queue_free()
	await frames(3)


# =====================================================================
#  5. a chain of three
# =====================================================================
func _t5_three_in_a_chain() -> void:
	note("--- 5. a third crate welded onto the pair ---------------------------")
	# BESIDE the pair, not behind it. The first pass put the third crate 1.15 m
	# further from the camera than the first, so the ray to its centre went
	# through the assembly and the second click landed on the prop it had
	# already picked - the tool correctly refused, and the scenario blamed the
	# tool. Clicks are verified against the intended prop now.
	var side := (_a.global_position - _b.global_position).normalized() * 2.6
	side.y = 0.0
	var c := await place("prop_crate_wood", _a.global_position.x + side.x,
			_a.global_position.z + side.z)
	var mid := (_a.global_position + c.global_position) * 0.5
	await stand(Vector3(mid.x, Yard.PLAZA_Y + 0.05, mid.z + 5.0), mid)
	await pick_tool("Weld")
	var p1 := await click_point(_a.global_position)
	check("the first click landed on the welded pair", p1 == _a or p1 == _b,
			"landed on %s" % (p1.name if p1 else "<nothing>"))
	var p2 := await click_point(c.global_position)
	check("the second click landed on the new crate", p2 == c,
			"landed on %s" % (p2.name if p2 else "<nothing>"))
	await frames(4)
	check("a second weld edge exists", constraints_of("weld") == 2,
			"%d welds" % constraints_of("weld"))
	check("all three are one group", WeldLink.group_of(_b).size() == 3,
			"%d in the group" % WeldLink.group_of(_b).size())
	var root := WeldLink.root_of(_a)
	check("...and one simulated body", WeldLink.root_of(_b) == root
			and WeldLink.root_of(c) == root)
	var rel_ac := relative(_a, c)
	await pick_tool("Grip Beam")
	await aim_at(_b.global_position)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	await look(Vector2(deg_to_rad(70.0) / Player.MOUSE_SENSITIVITY, -150.0), 12)
	await wait(1.2)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await settle([root], 9.0)
	var d_ab := _measure("A-B after flinging the chain", _a, _b)
	var d_ac := drift(rel_ac, relative(_a, c))
	note("    A-C drift %.6f m / %.6f deg" % [d_ac[0], d_ac[1]])
	check("a three-prop weld holds too",
			d_ab[0] <= DRIFT_M and d_ac[0] <= DRIFT_M
			and d_ab[1] <= DRIFT_DEG and d_ac[1] <= DRIFT_DEG,
			"A-B %.6f m, A-C %.6f m" % [d_ab[0], d_ac[0]])
	await shot("three_welded_crates")


# =====================================================================
#  6. take a member out of the middle
# =====================================================================
func _t6_removing_a_member() -> void:
	note("--- 6. removing a welded prop ---------------------------------------")
	var group := WeldLink.group_of(_a)
	check("the group is three before the removal", group.size() == 3)
	await pick_tool("Remover")
	var found := await aim_from_ring(_a)
	check("found a viewpoint with the crosshair on the crate to remove", found,
			"crosshair is on %s" % (prop_under_crosshair().name
					if prop_under_crosshair() else "<nothing>"))
	await click(MOUSE_BUTTON_LEFT)
	await frames(10)
	check("the welded prop is gone", not is_instance_valid(_a))
	# A was welded to BOTH of the others, so removing it takes both edges and the
	# remaining two crates are no longer welded to each other at all.
	check("...and both of its weld edges went with it", constraints_of("weld") == 0,
			"%d welds left" % constraints_of("weld"))
	if not is_instance_valid(_b):
		check("...and the OTHER crates survived", false, "b was freed too")
		return
	check("...and the survivors are live rigid bodies again",
			not _b.freeze and _b.collision_layer != 0,
			"b frozen=%s layer=%d" % [_b.freeze, _b.collision_layer])
	var landed := await settle([_b], 8.0)
	check("...that settle normally", landed and _b.global_position.y > Yard.PLAZA_Y - 0.05,
			"b y=%.3f" % _b.global_position.y)
	await shot("after_removing_a_welded_prop")
	await clear_props()


# =====================================================================
#  7. CAN THIS SCENARIO STILL SEE DRIFT AT ALL?
# =====================================================================
## Every "no drift" check above is an assertion that a number came back small,
## and a broken instrument returns small numbers too. This case is the
## calibration: it shows the measurement resolving rotations far below the
## tolerance, and then shows it catching a REAL constraint creeping - a Godot
## 6DOF joint, locked on all six axes, which is precisely the stiff-spring
## constraint WeldLink refuses to use.
##
## It exists because `ToolScenario.drift()` was changed. It used to be
## `Quaternion.angle_to` = `2*acos(|dot|)`, sampled next to dot = 1 where acos
## has an infinite derivative, and it reported this scenario's own three-crate
## merge at 0.039565 deg of rotation while the same pair's origins had moved
## 0.000000 m - a rotation that would have shifted C's origin, 2.6 m from A's, by
## 1.8 mm. The formula is `2*atan2(|v|, |w|)` now. No tolerance moved.
func _t7_can_the_measurement_still_see_drift() -> void:
	note("--- 7. calibrating the drift measurement itself ---------------------")

	# --- (a) known rotations, resolved -----------------------------------
	var base := Transform3D(Basis.from_euler(Vector3(0.31, -0.72, 0.19)),
			Vector3(2.5, 1.1, -0.4))
	var axis := Vector3(0.577, 0.577, 0.577).normalized()
	var worst_err := 0.0
	for deg in [0.005, 0.05, 0.5, 5.0]:
		var t1 := Transform3D(base.basis * Basis(axis, deg_to_rad(deg)), base.origin)
		var d := drift(base, t1)
		# The formula this replaced, on the identical pair of transforms.
		var acos_way := rad_to_deg(absf(base.basis.get_rotation_quaternion()
				.angle_to(t1.basis.get_rotation_quaternion())))
		worst_err = maxf(worst_err, absf(d[1] - deg))
		note("    a real %.3f deg rotation reads %.6f deg (the acos formula this"
				% [deg, d[1]])
		note("    replaced reads %.6f deg on the same pair)" % acos_way)
	check("7 drift() resolves rotations far below the 0.01 deg tolerance",
			worst_err < 0.002, "worst error %.6f deg across 0.005..5.0 deg"
			% worst_err)
	var same := drift(base, base)
	note("    a transform against ITSELF reads %.8f m / %.8f deg" % [same[0], same[1]])
	check("7 ...and reports zero for no rotation at all", same[1] < 0.0005,
			"%.8f deg" % same[1])

	# --- (b) a real Godot joint, which is what a weld must not be ---------
	var a := await place("prop_crate_wood", -8.0, 0.0)
	var b := await place("prop_crate_wood", -8.0, 1.05)
	var j := Generic6DOFJoint3D.new()
	self_world().add_child(j)
	j.global_transform = Transform3D(Basis.IDENTITY,
			(a.global_position + b.global_position) * 0.5)
	for setter in ["x", "y", "z"]:
		j.call("set_flag_" + setter, Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
		j.call("set_flag_" + setter, Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
		j.call("set_param_" + setter, Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, 0.0)
		j.call("set_param_" + setter, Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, 0.0)
		j.call("set_param_" + setter, Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, 0.0)
		j.call("set_param_" + setter, Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, 0.0)
	j.node_a = j.get_path_to(a)
	j.node_b = j.get_path_to(b)
	await frames(6)
	var rel0 := relative(a, b)
	check("7 the jointed pair starts where it was put",
			drift(rel0, relative(a, b))[1] < 0.001)

	# The same abuse the merge shrugs off in cases 2 and 3.
	await pick_tool("Grip Beam")
	await stand(Vector3(a.global_position.x, Yard.PLAZA_Y + 0.05,
			a.global_position.z + 4.0), a.global_position)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	var got: bool = beam.held_body() == a or beam.held_body() == b
	await look(Vector2(0.0, -200.0), 10)
	await wait(0.9)
	var worst := drift(rel0, relative(a, b))
	await look(Vector2(deg_to_rad(120.0) / Player.MOUSE_SENSITIVITY, 0.0), 12)
	await wait(0.35)
	worst = _worst_of(worst, drift(rel0, relative(a, b)))
	await look(Vector2(-deg_to_rad(120.0) / Player.MOUSE_SENSITIVITY, 40.0), 12)
	await wait(0.6)
	worst = _worst_of(worst, drift(rel0, relative(a, b)))
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	var t := 0.0
	while t < 3.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		worst = _worst_of(worst, drift(rel0, relative(a, b)))
	note("    the jointed pair was picked up: %s" % got)
	note("    WORST DRIFT OF A LOCKED GODOT 6DOF JOINT: %.6f m / %.6f deg"
			% [worst[0], worst[1]])
	note("    ...against the merge's 0.000000 m / 0.000000 deg through the same")
	note("    abuse. This is why weld_link.gd merges instead of constraining.")
	check("7 a locked Godot joint DOES drift, and this measurement catches it",
			worst[0] > DRIFT_M or worst[1] > DRIFT_DEG,
			"%.6f m / %.6f deg against tolerances of %.3f m / %.3f deg"
			% [worst[0], worst[1], DRIFT_M, DRIFT_DEG])
	await shot("a_real_joint_drifts")
	j.queue_free()
	await frames(3)
	await clear_props()


func _worst_of(a: Array, b: Array) -> Array:
	return [maxf(a[0], b[0]), maxf(a[1], b[1])]


## The running world, for parenting a joint into.
func self_world() -> Node:
	return _tree.current_scene
