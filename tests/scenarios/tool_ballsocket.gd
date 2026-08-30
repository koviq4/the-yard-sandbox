extends ToolScenario
## THE BALL SOCKET: a point constraint. Free to rotate on ALL THREE axes, and
## holding the two props together at one point on every one of them.
##
## The test is the mirror image of tool_axis.gd's, deliberately: the same kick is
## fired about all three axes, and where the hinge had to move on one and refuse
## the other two, the socket has to move on all three. Then the anchor point is
## measured to prove it is still a JOINT and not just a loose prop - the two
## attach points have to stay coincident while it is swung about and while the
## Grip Beam hauls on it.

const KICK := 700.0
const FREE_MIN := 15.0     ## degrees each axis must give


func run() -> void:
	await boot()
	await _t1_socket()
	await _t2_free_on_all_axes()
	await _t3_holds()
	await _t4_cleanup()
	note("tool_ballsocket complete")


var _anchor: RigidBody3D
var _swing: RigidBody3D
var _link: BallSocketLink


func _link_of() -> BallSocketLink:
	for c in ToolConstraint.all(_tree):
		if c is BallSocketLink:
			return c
	return null


func _t1_socket() -> void:
	note("--- 1. socketing a crate to a frozen anchor -------------------------")
	var y := Yard.PLAZA_Y + 3.0
	_anchor = await place_frozen("prop_crate_wood", Vector3(-1.05, y, 0.0))
	_swing = Props.spawn("prop_crate_wood", Transform3D(Basis.IDENTITY,
			Vector3(0.02, y, 0.0)))
	await frames(2)
	_swing.freeze = true
	await frames(2)
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 5.2), Vector3(0.0, y, 0.0))
	await pick_tool("Ball Socket")
	var c1 := await click_point(_anchor.global_position)
	check("clicked the anchor", c1 == _anchor,
			"landed on %s" % (c1.name if c1 else "<nothing>"))
	var c2 := await click_point(_swing.global_position)
	check("clicked the crate to hang", c2 == _swing,
			"landed on %s" % (c2.name if c2 else "<nothing>"))
	await frames(6)
	_link = _link_of()
	check("a ball socket exists", _link != null)
	if _link == null:
		return
	check("the BALL is really drawn", _link.ball_visible())
	_swing.freeze = false
	_swing.sleeping = false
	await frames(4)
	await shot("ball_socket")


func _t2_free_on_all_axes() -> void:
	if _link == null:
		return
	note("--- 2. the same kick about all three axes ---------------------------")
	for pair in [["X", Vector3.RIGHT], ["Y", Vector3.UP], ["Z", Vector3.BACK]]:
		var label: String = pair[0]
		var ax: Vector3 = pair[1]
		_swing.linear_velocity = Vector3.ZERO
		_swing.angular_velocity = Vector3.ZERO
		await frames(6)
		var b0 := _swing.global_basis.orthonormalized()
		_swing.sleeping = false
		_swing.apply_torque_impulse(ax * KICK)
		var worst := 0.0
		var t := 0.0
		while t < 1.0:
			await _tree.physics_frame
			t += 1.0 / 60.0
			worst = maxf(worst, rad_to_deg(absf(
					b0.get_rotation_quaternion().angle_to(
					_swing.global_basis.orthonormalized().get_rotation_quaternion()))))
		note("    kicked about %s: rotated %.2f deg" % [label, worst])
		check("the socket rotates freely about %s" % label, worst > FREE_MIN,
				"%.2f deg" % worst)
	await shot("ball_socket_swung")


func _t3_holds() -> void:
	if _link == null:
		return
	note("--- 3. it is a joint, not a loose prop ------------------------------")
	# The two attach points must stay in the same place in the world.
	var on_a: Vector3 = _anchor.global_transform * (
			_anchor.global_transform.affine_inverse() * _link.anchor)
	var worst := 0.0
	await pick_tool("Grip Beam")
	var found := await aim_from_ring(_swing, 3.4)
	check("found the hanging crate", found)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	await key(KEY_S, true)
	var t := 0.0
	while t < 2.4:
		await _tree.physics_frame
		t += 1.0 / 60.0
		worst = maxf(worst, _link.world_anchor().distance_to(on_a))
	await key(KEY_S, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(40)
	var settled := _link.world_anchor().distance_to(on_a)
	note("    the socket separated by at most %.4f m while hauled on, %.4f m after"
			% [worst, settled])
	check("the ball socket holds the two props together", worst < 0.30,
			"%.4f m of separation at worst" % worst)
	check("...and closes back up", settled < 0.08, "%.4f m" % settled)
	await shot("ball_socket_under_load")


func _t4_cleanup() -> void:
	note("--- 4. removing an end ----------------------------------------------")
	await pick_tool("Remover")
	var found := await aim_from_ring(_swing, 3.4)
	check("found the crate to remove", found)
	await click(MOUSE_BUTTON_LEFT)
	await frames(10)
	check("the prop is gone", not is_instance_valid(_swing))
	check("...and the ball socket went with it", constraints_of("ballsocket") == 0,
			"%d left" % constraints_of("ballsocket"))
	await frames(20)
	await clear_props()
