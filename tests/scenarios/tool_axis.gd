extends ToolScenario
## THE AXIS TOOL: free on one axis, rigid on the other two, and a pin you can see.
##
## The claim the brief makes is a physical one, so it is measured physically:
## the same angular impulse is fired at the hinged prop about each of the three
## axes in turn, and the rotation it produces is decomposed into the component
## ABOUT the hinge and the component off it. A hinge that is free everywhere is a
## ball socket; a hinge that is free nowhere is a weld; this asserts the one axis
## moves a long way and the other two barely move at all.
##
## §1 also asks hinges to "show a pin", so the pin's existence is checked too -
## and checked as a node that is really in the tree and visible, not as an
## intention in the code.

const KICK := 900.0        ## N*m*s of angular impulse per test
const FREE_MIN := 25.0     ## degrees the hinge axis must give
const RIGID_MAX := 3.0     ## ...and the most the other two may


func run() -> void:
	await boot()
	await _t1_hinge_and_pin()
	await _t2_free_axis()
	await _t3_rigid_axes()
	await _t4_survives_the_beam()
	await _t5_cleanup()
	note("tool_axis complete")


var _anchor: RigidBody3D
var _door: RigidBody3D
var _link: AxisLink


func _link_of() -> AxisLink:
	for c in ToolConstraint.all(_tree):
		if c is AxisLink:
			return c
	return null


## Rotation of `b` since `from`, split into the component about `axis` and the
## component off it, both in degrees.
static func _split(from: Basis, b: Node3D, axis: Vector3) -> Array:
	var q := from.get_rotation_quaternion().inverse() \
			* b.global_basis.orthonormalized().get_rotation_quaternion()
	if q.w < 0.0:
		q = -q
	var ang := q.get_angle()
	if ang < 1e-6:
		return [0.0, 0.0]
	var v := q.get_axis().normalized() * ang
	var on := v.dot(axis.normalized())
	var off := (v - axis.normalized() * on).length()
	return [rad_to_deg(absf(on)), rad_to_deg(off)]


# =====================================================================
#  1. make the hinge
# =====================================================================
func _t1_hinge_and_pin() -> void:
	note("--- 1. hinging a crate to a frozen anchor ---------------------------")
	var y := Yard.PLAZA_Y + 2.4
	_anchor = await place_frozen("prop_crate_wood", Vector3(-1.05, y, 0.0))
	_door = Props.spawn("prop_crate_wood", Transform3D(Basis.IDENTITY,
			Vector3(0.02, y, 0.0)))
	await frames(2)
	_door.freeze = true
	await frames(2)
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 5.0), Vector3(0.0, y, 0.0))
	await pick_tool("Axis")
	var c1 := await click_point(_anchor.global_position)
	check("clicked the anchor", c1 == _anchor,
			"landed on %s" % (c1.name if c1 else "<nothing>"))
	# The SECOND click decides the axis: it is the NORMAL OF THE FACE the
	# crosshair is on. Read that normal off the ray before clicking, so the check
	# below is "the pin went through the face I clicked" rather than an
	# assumption about which face the ray happened to reach.
	await aim_at(_door.global_position)
	var face_normal: Vector3 = mount.aim().get("normal", Vector3.UP)
	note("    the crosshair is on a face whose normal is %s" % face_normal)
	var c2 := await click_point(_door.global_position)
	check("clicked the crate to hinge", c2 == _door,
			"landed on %s" % (c2.name if c2 else "<nothing>"))
	await frames(6)
	_link = _link_of()
	check("a hinge exists", _link != null)
	if _link == null:
		return
	note("    hinge axis %s, pivot %s" % [_link.axis, _link.pivot])
	check("the hinge axis IS the normal of the face that was clicked",
			_link.axis.dot(face_normal.normalized()) > 0.99,
			"axis %s vs face normal %s" % [_link.axis, face_normal])
	check("§1's PIN is really drawn", _link.pin_visible())
	_door.freeze = false
	_door.sleeping = false
	await frames(4)
	await shot("hinge_with_pin")


# =====================================================================
#  2. the hinge axis is free
# =====================================================================
func _t2_free_axis() -> void:
	if _link == null:
		return
	note("--- 2. a kick about the hinge axis ----------------------------------")
	var axis := _link.world_axis()
	var b0 := _door.global_basis.orthonormalized()
	var p0 := _link.pin_position()
	_door.sleeping = false
	_door.apply_torque_impulse(axis * KICK)
	var t := 0.0
	while t < 1.2:
		await _tree.physics_frame
		t += 1.0 / 60.0
	var s := _split(b0, _door, axis)
	note("    turned %.2f deg about the hinge, %.2f deg off it" % [s[0], s[1]])
	check("the hinge rotates FREELY on its own axis", s[0] > FREE_MIN,
			"%.2f deg" % s[0])
	check("...without wandering off it", s[1] < RIGID_MAX, "%.2f deg off" % s[1])
	# The PIVOT, not the crate's centre. The pin is on the crate's face, so a
	# crate that swings 169 degrees about it moves its own centre most of a metre
	# and is behaving perfectly; what must not move is the pin.
	check("...and the pivot holds (the crate did not slide off the pin)",
			_link.pin_position().distance_to(p0) < 0.06,
			"the pin moved %.4f m" % _link.pin_position().distance_to(p0))
	await shot("hinge_swung_open")


# =====================================================================
#  3. the other two axes are rigid
# =====================================================================
func _t3_rigid_axes() -> void:
	if _link == null:
		return
	note("--- 3. the same kick about the other two axes -----------------------")
	var axis := _link.world_axis()
	var perp1 := axis.cross(Vector3.RIGHT)
	if perp1.length() < 0.1:
		perp1 = axis.cross(Vector3.FORWARD)
	perp1 = perp1.normalized()
	var perp2 := axis.cross(perp1).normalized()
	for pair in [["perpendicular A", perp1], ["perpendicular B", perp2]]:
		var name: String = pair[0]
		var ax: Vector3 = pair[1]
		_door.linear_velocity = Vector3.ZERO
		_door.angular_velocity = Vector3.ZERO
		await frames(4)
		var b0 := _door.global_basis.orthonormalized()
		_door.sleeping = false
		_door.apply_torque_impulse(ax * KICK)
		var t := 0.0
		var worst := 0.0
		while t < 1.0:
			await _tree.physics_frame
			t += 1.0 / 60.0
			worst = maxf(worst, _split(b0, _door, axis)[1])
		note("    %s: worst off-axis rotation %.3f deg" % [name, worst])
		check("the hinge is RIGID about %s" % name, worst < RIGID_MAX,
				"%.3f deg" % worst)


# =====================================================================
#  4. the Grip Beam cannot tear it off
# =====================================================================
func _t4_survives_the_beam() -> void:
	if _link == null:
		return
	note("--- 4. hauling on the hinged crate with the Grip Beam ---------------")
	var pivot0 := _link.pin_position()
	await pick_tool("Grip Beam")
	var found := await aim_from_ring(_door, 3.4)
	check("found the hinged crate with the crosshair", found)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	var t := 0.0
	await key(KEY_S, true)
	while t < 2.4:
		await _tree.physics_frame
		t += 1.0 / 60.0
	await key(KEY_S, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(30)
	var moved := _link.pin_position().distance_to(pivot0)
	note("    the pin moved %.4f m in the world while it was hauled on" % moved)
	check("the hinge holds under the beam (the pin stays put)", moved < 0.25,
			"%.4f m" % moved)
	check("...and the hinge still exists", constraints_of("axis") == 1)
	await shot("hinge_under_load")


# =====================================================================
#  5. cleanup
# =====================================================================
func _t5_cleanup() -> void:
	note("--- 5. removing a hinged prop ---------------------------------------")
	await pick_tool("Remover")
	var found := await aim_from_ring(_door, 3.4)
	check("found the hinged crate to remove", found)
	await click(MOUSE_BUTTON_LEFT)
	await frames(10)
	check("the hinged prop is gone", not is_instance_valid(_door))
	check("...and the hinge went with it", constraints_of("axis") == 0,
			"%d hinges left" % constraints_of("axis"))
	await frames(20)
	await clear_props()
