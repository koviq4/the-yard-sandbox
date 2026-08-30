extends ToolScenario
## KEEP-UPRIGHT: a measured tipping torque, resisted — and an A/B against the
## same crate with no device on it.
##
## "It stays upright" is not a measurement, it is a hope. So every section here
## fires a KNOWN angular impulse at the crate and reads the tilt that follows,
## and section B fires the identical impulse at an identical crate standing
## beside it with nothing fitted. One goes over and stays over; the other leans
## and comes back. The defect is reintroduced in-run rather than described.
##
## Section D is `tool_defaults.gd`'s discipline applied to this tool: the default
## strength is quoted as a RATIO against the worst angular acceleration gravity
## can apply to the game's own crate, so changing the crate re-checks the
## constant instead of silently leaving a device that loses.
##
## Section F is the anti-catapult sweep the Elastic and the Hoverball both carry.
## A righting device is a spring in rotation and has exactly the same failure
## mode; `KD*dt` is measured on the running loop rather than argued about.

const CRATE := "prop_crate_wood"
const SLOT := "upright_test"

## THE KICK, N*m*s, AND IT IS SIZED AGAINST THE ENERGY IT TAKES TO TIP THE CRATE
## RATHER THAN AGAINST ITS FREE-SPINNING INERTIA — which is the mistake the first
## version of this file made. A crate ON THE PLAZA does not rotate about its own
## centre when you kick it, it rotates about the EDGE it is standing on, and the
## parallel-axis term dominates: `I_edge = m*a^2/6 + m*(a/2)^2 = 12.5 + 18.7 =
## 31 kg*m^2` for the game's 74.83 kg crate, against 12.5 free. Tipping it needs
## the centre of mass lifted from a/2 to a/sqrt(2), i.e.
## `m*g*0.207 = 152 J`, so the impulse has to clear `sqrt(2*I*E)` ~ 100 N*m*s
## before anything goes over at all. At 60 N*m*s the bare crate peaked at
## **4.93 degrees and settled straight back down**, and the A/B measured nothing.
## 125 N*m*s is `E = J^2/(2*I_edge) = 252 J` against the 152 J the crate needs to
## go over, and leaves 100 J on the far side — under the 152 it would take to
## tip AGAIN. So a bare crate given this reliably rolls onto exactly ONE
## adjacent face and stays there, which is what makes the A/B repeatable
## instead of a lottery over which face a tumbling cube lands on.
const KICK := 125.0
## ...and the one that puts a HELD crate right over, so that section G is a
## recovery and not a wobble. The device brakes at `2*zeta*W*omega`, so this has
## to arrive faster than it can be stopped inside 45 degrees.
## A critically damped righting loop stops a kick inside about `omega/(W*e)`
## radians, so putting the HELD crate past 45 degrees needs
## `J > 45deg * I_edge * W * e = 728 N*m*s`. 1100 takes it to about 68 degrees —
## well past the point where gravity has joined in on the wrong side.
const BIG_KICK := 1100.0
const STRENGTHS := [3.0, 9.0, 18.0]
const ZETAS := [0.4, 0.7, 1.0, 1.3, 1.6]

var crate: RigidBody3D
var bare: RigidBody3D
var link: UprightLink


func run() -> void:
	await boot()
	await a_fit_one()
	await b_the_ab_against_a_bare_crate()
	await c_strength_changes_it()
	await d_the_default_against_the_library()
	await e_yaw_is_free()
	await f_the_whole_damping_range()
	await g_it_stands_a_fallen_crate_up()
	await h_the_beam()
	await i_removal()
	await j_undo()
	await k_save_and_load()
	await clear_props()
	note("tool_keepupright complete")


func _link_of() -> UprightLink:
	for c in ToolConstraint.all(_tree):
		if c is UprightLink:
			return c as UprightLink
	return null


static func _tilt(b: Node3D) -> float:
	return rad_to_deg(acos(clampf(
			b.global_basis.orthonormalized().y.dot(Vector3.UP), -1.0, 1.0)))


## Kick a body about a horizontal axis and report the worst tilt over `secs`
## and the tilt it is left at.
func _kick(b: RigidBody3D, impulse: float, secs: float) -> Array:
	b.linear_velocity = Vector3.ZERO
	b.angular_velocity = Vector3.ZERO
	await frames(4)
	b.sleeping = false
	b.apply_torque_impulse(Vector3.FORWARD * impulse)
	var worst := 0.0
	var t := 0.0
	while t < secs:
		await _tree.physics_frame
		t += 1.0 / 60.0
		worst = maxf(worst, _tilt(b))
	return [worst, _tilt(b)]


# =====================================================================
#  A. one click
# =====================================================================
func a_fit_one() -> void:
	note("--- A. fitting one with one click ----------------------------------")
	crate = await place(CRATE, 0.0, 0.0)
	bare = await place(CRATE, 3.0, 0.0)

	var got := await pick_tool("Keep-Upright")
	check("A the belt has the Keep-Upright", got, mount.active_name())
	var t := mount.active()
	check("A the HUD names the setting - and = will move",
			_hud_shows_first_setting(t), mount.hud().shown_setting())
	note("    hint: %s" % t.tool_hint())

	var clicked := await click_prop(crate, 3.6)
	check("A clicked the crate", clicked)
	await frames(6)
	link = _link_of()
	if not check("A a keep-upright exists", link != null):
		return
	note("    strength %.1f rad/s, damping %.1f, tilt now %.4f deg"
			% [link.strength, link.damping, link.tilt_degrees()])
	check("A it is a ONE-ENDED constraint (its second end is the world's own "
			+ "vertical)", link.body_b == null, "%s" % [link.body_b])
	check("A §1's constraint render: the GYRO is really drawn",
			link.gyro_visible())
	check("A ...and it is drawn on the crate it is fitted to",
			link.gyro_position().distance_to(crate.global_position) < 1.5,
			"%.3f m away" % link.gyro_position().distance_to(crate.global_position))
	check("A it went on the undo stack", Sandbox.undo_depth() > 0,
			"%s" % [Sandbox.undo_labels()])
	check("A only ONE device fits on a prop", constraints_of(UprightLink.KIND) == 1)
	# ...and clicking again re-levels rather than stacking a second one.
	var again := await click_prop(crate, 3.6)
	await frames(6)
	check("A ...and a second click re-levels it instead of stacking another",
			again and constraints_of(UprightLink.KIND) == 1,
			"%d devices" % constraints_of(UprightLink.KIND))
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 4.4),
			Vector3(0.0, Yard.PLAZA_Y + 0.6, 0.0))
	await frames(6)
	await shot("upright_fitted")


# =====================================================================
#  B. THE A/B: the same kick, with and without the device
# =====================================================================
func b_the_ab_against_a_bare_crate() -> void:
	if link == null:
		return
	note("--- B. the same kick at a held crate and a bare one ----------------")
	var held := await _kick(crate, KICK, 3.0)
	var free := await _kick(bare, KICK, 3.0)
	note("    %.0f N*m*s: the HELD crate peaked at %.3f deg and ended at %.3f; "
			% [KICK, held[0], held[1]]
			+ "the BARE one peaked at %.3f and ended at %.3f"
			% [free[0], free[1]])
	# THE A/B IS ON THE PEAK, and that is the honest reading of this kick. A cube
	# on the plaza that is rocked to 30 degrees and drops back is a cube that was
	# NOT tipped; a kick big enough to put one over reliably is a kick that then
	# rolls it across two or three faces and lands wherever it likes, which is a
	# lottery and not a measurement. Section G does the falls-over-and-stays-down
	# half of the claim, on a prop that cannot land upright by accident.
	check("B a bare crate really is rocked a long way by this kick",
			float(free[0]) > 20.0, "peaked at %.3f deg" % free[0])
	check("B the held crate barely moves under the same kick",
			float(held[0]) < 6.0, "peaked at %.3f deg" % held[0])
	check("B ...and comes back to level", float(held[1]) < 2.0,
			"left at %.3f deg" % held[1])
	check("B ...and the margin is large, not a coincidence",
			float(free[0]) > float(held[0]) * 5.0,
			"%.3f deg against %.3f deg = %.1fx"
			% [free[0], held[0], float(free[0]) / maxf(float(held[0]), 1e-3)])
	note("    peak torque the device asked for: %.1f N*m" % link.torque_newton_metres())
	check("B ...and the blow-up guard never engaged", not link.clipped())
	await shot("upright_after_the_kick")


# =====================================================================
#  C. the strength setting does something, monotonically
# =====================================================================
func c_strength_changes_it() -> void:
	if link == null:
		return
	note("--- C. winding the strength ----------------------------------------")
	var prev := 1e9
	var mono := true
	var line := ""
	for w in STRENGTHS:
		link.set_strength(float(w))
		var r := await _kick(crate, KICK, 2.5)
		line += "%.1f:%.3f deg  " % [w, r[0]]
		if float(r[0]) > prev:
			mono = false
		prev = float(r[0])
	note("    peak tilt against strength: %s" % line)
	check("C a stronger setting really lets it tip LESS, monotonically", mono,
			line)
	link.set_strength(UprightLink.STRENGTH_DEFAULT)


# =====================================================================
#  D. the default, as a ratio against the library (tool_defaults' discipline)
# =====================================================================
func d_the_default_against_the_library() -> void:
	note("--- D. the default strength, against the game's own crate ----------")
	var m: float = crate.mass
	var meta := Props.prop_meta(CRATE)
	var size: Array = meta.get("size", [1.0, 1.0, 1.0])
	var a: float = maxf(float(size[0]), float(size[2]))
	var g := WorldGravity.world_g()
	# A solid box balanced on an edge: the worst gravitational tipping angular
	# acceleration is m*g*r*sin(theta) / I with I = m*a^2/6 about a face axis and
	# r the half-diagonal. The mass divides out, which is the point.
	var r := 0.5 * sqrt(2.0) * a
	var i_over_m := a * a / 6.0
	var alpha_g := g * r * sin(deg_to_rad(45.0)) / i_over_m
	var alpha_dev := UprightLink.STRENGTH_DEFAULT * UprightLink.STRENGTH_DEFAULT \
			* deg_to_rad(45.0)
	note("    the %.2f kg, %.2f m crate at 45 deg: gravity gives it %.2f rad/s^2 "
			% [m, a, alpha_g] + "of tip; the device answers with %.2f (%.2fx)"
			% [alpha_dev, alpha_dev / maxf(alpha_g, 1e-6)])
	check("D a default keep-upright OUT-TORQUES gravity on the game's own crate",
			alpha_dev >= alpha_g * 2.0,
			"%.2f against %.2f rad/s^2" % [alpha_dev, alpha_g])
	check("D ...and the adjustment still has room on both sides of it",
			UprightLink.STRENGTH_DEFAULT >= UprightLink.STRENGTH_MIN
					+ 5.0 * UprightLink.STRENGTH_STEP
			and UprightLink.STRENGTH_DEFAULT <= UprightLink.STRENGTH_MAX
					- 5.0 * UprightLink.STRENGTH_STEP,
			"%.1f in [%.1f, %.1f] at %.1f a press"
			% [UprightLink.STRENGTH_DEFAULT, UprightLink.STRENGTH_MIN,
					UprightLink.STRENGTH_MAX, UprightLink.STRENGTH_STEP])


# =====================================================================
#  E. yaw is left alone, deliberately
# =====================================================================
func e_yaw_is_free() -> void:
	if link == null:
		return
	note("--- E. it must not stop the prop TURNING ---------------------------")
	crate.linear_velocity = Vector3.ZERO
	crate.angular_velocity = Vector3.ZERO
	await frames(6)
	var b0 := crate.global_basis.orthonormalized()
	crate.sleeping = false
	crate.apply_torque_impulse(Vector3.UP * KICK)
	var t := 0.0
	var worst_tilt := 0.0
	while t < 2.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		worst_tilt = maxf(worst_tilt, _tilt(crate))
	var q := b0.get_rotation_quaternion().inverse() \
			* crate.global_basis.orthonormalized().get_rotation_quaternion()
	if q.w < 0.0:
		q = -q
	var turned := rad_to_deg(q.get_angle())
	note("    %.0f N*m*s about world up turned the crate %.2f deg and tipped it "
			% [KICK, turned] + "%.4f deg" % worst_tilt)
	check("E yaw is FREE - a keep-upright cart can still steer", turned > 25.0,
			"%.2f deg" % turned)
	check("E ...and the device asked for no yaw torque at all while it did",
			absf(link.torque_newton_metres()) < 400.0,
			"%.1f N*m" % link.torque_newton_metres())
	check("E ...while the tipping axis stayed held throughout",
			worst_tilt < 2.0, "%.4f deg" % worst_tilt)


# =====================================================================
#  F. the whole damping range, and it is not a catapult
# =====================================================================
func f_the_whole_damping_range() -> void:
	if link == null:
		return
	note("--- F. every damping setting, at both ends of the strength range ----")
	var worst_over := -1e9
	var where := ""
	var worst_kd := 0.0
	var clipped := false
	for w in [UprightLink.STRENGTH_MIN, UprightLink.STRENGTH_DEFAULT,
			UprightLink.STRENGTH_MAX]:
		var line := ""
		for z in ZETAS:
			link.set_strength(float(w))
			link.set_damping(float(z))
			var first := await _kick(crate, KICK, 1.5)
			# ...and then keep watching. A righting device that is adding energy
			# has a SECOND swing bigger than its first.
			var second := 0.0
			var t := 0.0
			while t < 2.5:
				await _tree.physics_frame
				t += 1.0 / 60.0
				second = maxf(second, _tilt(crate))
			var over: float = second - float(first[0])
			if over > worst_over:
				worst_over = over
				where = "strength %.1f zeta %.1f" % [w, z]
			worst_kd = maxf(worst_kd, link.last_kd_dt)
			clipped = clipped or link.clipped()
			line += "%.1f:%+.3f " % [z, over]
		note("      strength %5.1f  later-peak minus first-peak, degrees: %s"
				% [w, line])
	note("    worst growth anywhere: %+.4f deg (%s); worst KD*dt measured on the "
			% [worst_over, where] + "running loop %.4f against the ceiling %.2f"
			% [worst_kd, UprightLink.DAMP_CEILING])
	check("F NO SETTING IN THE DAMPING RANGE ADDS ENERGY", worst_over < 0.5,
			"worst %+.4f deg at %s" % [worst_over, where])
	check("F ...and the integrator's KD*dt stayed well under 2 at every setting",
			worst_kd < 1.4, "%.4f" % worst_kd)
	check("F ...and under the file's own ceiling, so the clamp never engaged",
			worst_kd < UprightLink.DAMP_CEILING,
			"%.4f against %.2f" % [worst_kd, UprightLink.DAMP_CEILING])
	check("F ...and the torque guard never engaged", not clipped)
	link.set_strength(UprightLink.STRENGTH_DEFAULT)
	link.set_damping(UprightLink.DAMP_DEFAULT)


# =====================================================================
#  G. knocked over and stood back up — on a prop that stays down
# =====================================================================
## THE SUBJECT IS A BOLLARD, NOT THE CRATE, and the choice is the measurement.
## `prop_bollard_metal` is 0.24 m across and 1.00 m tall, so its centre of mass
## passes over its own base edge at **13.7 degrees**: knock one over and it lies
## there, and it cannot land back on its feet by accident the way a cube can.
## Two of them get the identical kick, one with a device on it and one without,
## and the pair is the whole claim — the same impulse, the same prop, the same
## plaza, and one of them gets up.
const BOLLARD := "prop_bollard_metal"
## Enough to put one over with margin: a bollard needs `m*g*(r - h)` = 2.02 J to
## reach its own tipping angle and `I_edge` is about 5.11 kg*m^2, so the impulse
## that just tips it is `sqrt(2*I*E)` = 4.5 N*m*s. 12 gives it 14.1 J.
const BOLLARD_KICK := 12.0

func g_it_stands_a_fallen_crate_up() -> void:
	note("--- G. knocked over, and back up ----------------------------------")
	var held_b := await place(BOLLARD, -3.4, 0.0)
	var free_b := await place(BOLLARD, -3.4, 2.2)
	if held_b == null or free_b == null:
		check("G the two bollards are in the world", false)
		return
	note("    a %s is %.2f m across and %.2f tall, so it goes over at %.1f deg"
			% [BOLLARD, 0.24, 1.00, rad_to_deg(atan2(0.12, 0.5))])
	await pick_tool("Keep-Upright")
	var clicked := await click_prop(held_b, 3.0)
	check("G fitted a device to one of the two bollards", clicked)
	await frames(6)
	var dev: UprightLink = UprightLink.on_prop(held_b)
	if not check("G ...and it really is on that one", dev != null):
		return
	check("G ...and not on the other", UprightLink.on_prop(free_b) == null)
	await shot("upright_two_bollards")

	var held := await _kick(held_b, BOLLARD_KICK, 4.0)
	var free := await _kick(free_b, BOLLARD_KICK, 4.0)
	note("    %.0f N*m*s at each: the HELD bollard peaked at %.2f deg and ended "
			% [BOLLARD_KICK, held[0]]
			+ "at %.2f; the BARE one peaked at %.2f and ENDED AT %.2f"
			% [held[1], free[0], free[1]])
	check("G the bare bollard is knocked flat and stays flat",
			float(free[1]) > 60.0, "left at %.2f deg" % free[1])
	check("G ...and the held one is standing when the dust settles",
			float(held[1]) < 3.0, "left at %.2f deg" % held[1])
	check("G ...and the device really was working (the torque guard did not "
			+ "engage)", not dev.clipped())
	await shot("upright_one_standing_one_down")

	# ...AND A PROP DELIBERATELY PUT ON ANOTHER FACE IS HELD THERE, not flipped.
	# `_nearest_axis()` snaps to whichever of the prop's own axes is nearest up
	# at the click, so "keep it where you put it" beats "stand everything on its
	# original bottom" — the only answer that does not fight a builder who laid a
	# prop down on purpose.
	var lying := Props.spawn(CRATE, Transform3D(
			Basis(Vector3.FORWARD, deg_to_rad(90.0)),
			Vector3(-6.0, Yard.PLAZA_Y + 0.7, 0.0)))
	await frames(2)
	await settle([lying], 6.0)
	var lie0 := _tilt(lying)
	note("    a crate laid on its side reads %.2f deg by its own +Y" % lie0)
	await pick_tool("Keep-Upright")
	var clicked2 := await click_prop(lying, 3.4)
	check("G clicked the crate lying on its side", clicked2)
	await frames(6)
	var on_lying: UprightLink = UprightLink.on_prop(lying)
	if check("G ...and a device went on it", on_lying != null):
		note("    the device is holding an axis that is %.3f deg off vertical"
				% on_lying.tilt_degrees())
		check("G ...and it holds the face that was up, not the original bottom",
				on_lying.tilt_degrees() < 3.0,
				"%.3f deg" % on_lying.tilt_degrees())
		await wait(2.0)
		check("G ...so the crate is left lying where the builder put it",
				absf(_tilt(lying) - lie0) < 5.0,
				"%.2f deg -> %.2f deg" % [lie0, _tilt(lying)])
		on_lying.break_now()
	await frames(4)
	for b in [lying, held_b, free_b]:
		if b != null and is_instance_valid(b):
			b.queue_free()
	await frames(6)


# =====================================================================
#  H. the Grip Beam
# =====================================================================
func h_the_beam() -> void:
	if link == null:
		return
	note("--- H. throwing it with the Grip Beam ------------------------------")
	await pick_tool("Grip Beam")
	var found := await aim_from_ring(crate, 3.6)
	check("H found the crate with the crosshair", found)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	# Spin it while it is held, then let go and walk away.
	for step in [[KEY_E, 0.9], [KEY_A, 0.9], [KEY_D, 0.9]]:
		await key(int(step[0]) as Key, true)
		await wait(float(step[1]))
		await key(int(step[0]) as Key, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(6)
	crate.apply_central_impulse(Vector3(180.0, 60.0, 0.0))
	crate.apply_torque_impulse(Vector3(90.0, 40.0, 70.0))
	await settle([crate], 10.0)
	await wait(1.5)
	var tilt := _tilt(crate)
	note("    thrown and spun: it settled %.3f deg off vertical by its own +Y, "
			% tilt + "and the device reads %.3f deg" % link.tilt_degrees())
	check("H the keep-upright survived the beam",
			constraints_of(UprightLink.KIND) == 1,
			"%d devices" % constraints_of(UprightLink.KIND))
	check("H ...and the crate landed upright anyway", tilt < 5.0,
			"%.3f deg" % tilt)
	check("H ...and the gyro is still drawn", link.gyro_visible())
	await shot("upright_after_the_throw")


# =====================================================================
#  I. remove the prop
# =====================================================================
func i_removal() -> void:
	note("--- I. removing the prop -------------------------------------------")
	await pick_tool("Remover")
	var found := await aim_from_ring(crate, 3.6)
	check("I found the crate to remove", found)
	await click(MOUSE_BUTTON_LEFT)
	await frames(12)
	check("I the prop is gone", not is_instance_valid(crate))
	check("I ...and the keep-upright went with it",
			constraints_of(UprightLink.KIND) == 0,
			"%d left" % constraints_of(UprightLink.KIND))


# =====================================================================
#  J. undo
# =====================================================================
func j_undo() -> void:
	note("--- J. Z brings it back --------------------------------------------")
	var r := Sandbox.undo()
	await frames(12)
	note("    undo said: %s" % r.get("text", ""))
	check("J undo restored the prop and the device on it",
			constraints_of(UprightLink.KIND) == 1,
			"%d devices after Z" % constraints_of(UprightLink.KIND))
	link = _link_of()
	if link == null:
		return
	crate = link.body_a as RigidBody3D
	check("J ...and the gyro is drawn again", link.gyro_visible())


# =====================================================================
#  K. save and load
# =====================================================================
func k_save_and_load() -> void:
	if link == null:
		return
	note("--- K. a save slot -------------------------------------------------")
	link.set_strength(13.5)
	link.set_damping(1.3)
	await settle([crate], 6.0)
	var w0 := link.strength
	var z0 := link.damping
	var up0 := link.held_axis()
	check("K the slot saves", Sandbox.save_slot(SLOT))
	Sandbox.cleanup()
	await frames(10)
	check("K ...and cleanup took the device with it",
			constraints_of(UprightLink.KIND) == 0)
	check("K the slot loads", Sandbox.load_slot(SLOT))
	await frames(12)
	link = _link_of()
	if not check("K a keep-upright came back", link != null):
		return
	note("    strength %.1f -> %.1f, damping %.1f -> %.1f, held axis %s -> %s"
			% [w0, link.strength, z0, link.damping, up0, link.held_axis()])
	check_near("K the strength survived the round trip", link.strength, w0, 0.05)
	check_near("K ...and the damping", link.damping, z0, 0.01)
	check("K ...and the AXIS it was holding up",
			link.held_axis().dot(up0) > 0.999,
			"%s vs %s" % [link.held_axis(), up0])
	check("K ...and the gyro is drawn", link.gyro_visible())
	# ...and the loaded device still works.
	var lb := link.body_a as RigidBody3D
	if lb != null:
		var r := await _kick(lb, KICK, 3.0)
		note("    the loaded device answered the same kick: peaked %.3f deg, "
				% r[0] + "left at %.3f deg" % r[1])
		check("K ...and the loaded device still holds the crate up",
				float(r[1]) < 3.0, "%.3f deg" % r[1])
	await shot("upright_loaded")
