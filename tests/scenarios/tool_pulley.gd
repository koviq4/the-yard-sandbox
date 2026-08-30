extends ToolScenario
## THE PULLEY: one rope of fixed length over a fixed wheel, so that one prop
## rising really does lower another.
##
## The claim is a CONSERVATION law — `|pa - P| + |pb - P|` may not exceed the
## rope there is — so that is what is measured, every physics frame, while two
## unequal crates race each other. On top of it the rig is an **Atwood machine**,
## the oldest test in mechanics: two masses over a pulley accelerate at
## `(m1 - m2) * g / (m1 + m2)`, and that number is arithmetic done with nothing
## running. If the coupling were faked — if each end were simply a rope to a
## fixed point — the heavy crate would fall at g and the light one would not move
## at all, and both halves of this section would say so.
##
## §1's "ropes sag" applies to a pulley as much as to a rope, and section D reads
## the DRAWN curve to prove that a slack pulley hangs in a catenary. It is the
## same solved curve `rope_link.gd` hangs, reached through `curve_sample()`,
## because two copies of that arithmetic would be one copy too many.

const HEAVY := "prop_crate_wood"                ## 74.83 kg
const LIGHT := "prop_crate_wood_flat"           ## 57.73 kg
const SLOT := "pulley_test"

const GANTRY_Y := 10.0                          ## metres over the plaza
const LOAD_Y := 4.5
const OFFSET := 1.1                             ## how far each crate hangs off centre

var gantry: RigidBody3D
var heavy: RigidBody3D
var light: RigidBody3D
var link: PulleyLink


func run() -> void:
	await boot()
	await a_three_clicks()
	await b_the_rope_is_conserved()
	await c_the_atwood_machine()
	await d_it_sags()
	await e_the_beam()
	await f_removal()
	await g_undo()
	await h_save_and_load()
	await clear_props()
	note("tool_pulley complete")


func _link_of() -> PulleyLink:
	for c in ToolConstraint.all(_tree):
		if c is PulleyLink:
			return c as PulleyLink
	return null


func _hold(bodies: Array, on: bool) -> void:
	for b in bodies:
		if b != null and is_instance_valid(b):
			b.linear_velocity = Vector3.ZERO
			b.angular_velocity = Vector3.ZERO
			b.freeze = on
			b.sleeping = false
	await frames(3)


# =====================================================================
#  A. three clicks
# =====================================================================
func a_three_clicks() -> void:
	note("--- A. prop, sheave, prop ------------------------------------------")
	gantry = await place_frozen(HEAVY, Vector3(0.0, Yard.PLAZA_Y + GANTRY_Y, 0.0))
	heavy = Props.spawn(HEAVY, Transform3D(Basis.IDENTITY,
			Vector3(-OFFSET, Yard.PLAZA_Y + LOAD_Y, 0.0)))
	light = Props.spawn(LIGHT, Transform3D(Basis.IDENTITY,
			Vector3(OFFSET, Yard.PLAZA_Y + LOAD_Y, 0.0)))
	await frames(2)
	await _hold([heavy, light], true)

	var got := await pick_tool("Pulley")
	check("A the belt has the Pulley", got, mount.active_name())
	var t := mount.active()
	check("A the HUD names the setting - and = will move",
			_hud_shows_first_setting(t), mount.hud().shown_setting())
	var hint0 := t.tool_hint()
	note("    hint before any click: %s" % hint0)
	check("A the empty hint says all THREE clicks", hint0.contains("over"),
			hint0)

	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 7.0),
			Vector3(-OFFSET, Yard.PLAZA_Y + LOAD_Y, 0.0))
	var c1 := await click_prop(heavy, 4.6)
	check("A clicked the heavy crate", c1)
	var hint1 := t.tool_hint()
	note("    hint after the first click: %s" % hint1)
	check("A the hint now asks for the SHEAVE and not for prop B",
			hint1.contains("runs OVER"), hint1)

	# The middle click may land on anything at all; here it is the underside of a
	# frozen crate, which is what a gantry is.
	await aim_at(gantry.global_position)
	var on_gantry := prop_under_crosshair() == gantry
	check("A the crosshair reached the gantry", on_gantry,
			"%s" % [prop_under_crosshair()])
	if not on_gantry:
		if not await aim_from_ring(gantry, 5.0):
			check("A could not aim at the gantry from anywhere", false)
			return
	var sheave_want: Vector3 = mount.aim().get("position", Vector3.ZERO)
	await click(MOUSE_BUTTON_LEFT)
	await frames(3)
	var hint2 := t.tool_hint()
	note("    hint after the sheave: %s" % hint2)
	check("A the hint now asks for prop B", hint2.contains("prop B"), hint2)
	# Look at prop B first: the pending cord runs from the sheave to wherever the
	# crosshair is now, and it has not moved since the sheave click, so the cord
	# is of zero length there and correctly not drawn.
	await aim_at(light.global_position)
	await frames(2)
	check("A ...and a pending cord is drawn from the sheave",
			mount.ghost_link_visible())

	var c3 := await click_prop(light, 4.6)
	check("A clicked the light crate", c3)
	await frames(6)
	link = _link_of()
	if not check("A a pulley exists", link != null):
		return
	note("    sheave at %s, total rope %.4f m (legs %.4f + %.4f)"
			% [link.sheave, link.length, link.leg_a(), link.leg_b()])
	check("A the sheave is where the middle click landed",
			link.sheave.distance_to(sheave_want) < 0.05,
			"%s vs %s" % [link.sheave, sheave_want])
	check("A §1's constraint render: the WHEEL is really drawn",
			link.wheel_visible())
	check("A it went on the undo stack", Sandbox.undo_depth() > 0,
			"%s" % [Sandbox.undo_labels()])
	check("A the rope starts taut-ish (default slack is short)",
			link.slack_now() < 0.4,
			"%.4f m of slack" % link.slack_now())
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 11.0),
			Vector3(0.0, Yard.PLAZA_Y + GANTRY_Y - 2.0, 0.0))
	await frames(6)
	await shot("pulley_rigged")


# =====================================================================
#  B. the rope is conserved, frame by frame
# =====================================================================
func b_the_rope_is_conserved() -> void:
	if link == null:
		return
	note("--- B. |A to P| + |P to B| never exceeds the rope -------------------")
	var l := link.length
	await _hold([heavy, light], false)
	var worst := -1e9
	var t := 0.0
	while t < 2.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		worst = maxf(worst, link.rope_out() - l)
	note("    over two seconds of the pair running: worst overrun %+.5f m on a %.4f m rope"
			% [worst, l])
	check("B the rope's total length is conserved", worst < 0.02,
			"%+.5f m over" % worst)
	check("B ...and it is under load (the rope reports itself taut)",
			link.is_taut())


# =====================================================================
#  C. THE ATWOOD MACHINE
# =====================================================================
func c_the_atwood_machine() -> void:
	if link == null:
		return
	note("--- C. one prop rising lowers the other ----------------------------")
	await _hold([heavy, light], true)
	heavy.global_position = Vector3(-OFFSET, Yard.PLAZA_Y + LOAD_Y, 0.0)
	light.global_position = Vector3(OFFSET, Yard.PLAZA_Y + LOAD_Y, 0.0)
	await frames(3)
	# EXACTLY TAUT, not "plus a hair". The sum of the two legs IS the rope that
	# is paid out, so any slack left in at the start is taken up during the run
	# and lands in the leg-exchange figure below: at +0.05 m of slack the two
	# legs came out 0.0574 m apart, which is that 0.05 m plus the constraint's
	# own 0.016 m of stretch under load, and nothing else.
	link.length = link.leg_a() + link.leg_b()
	var m1: float = heavy.mass
	var m2: float = light.mass
	var g := WorldGravity.world_g()
	var a_want := (m1 - m2) * g / (m1 + m2)
	var leg_deg := rad_to_deg(acos(clampf(
			(link.sheave - link.point_a()).normalized().dot(Vector3.UP),
			-1.0, 1.0)))
	note("    %.2f kg against %.2f kg over one wheel: Atwood says %.4f m/s^2; the legs hang %.1f deg off vertical"
			% [m1, m2, a_want, leg_deg])

	var y1 := heavy.global_position.y
	var y2 := light.global_position.y
	var la0 := link.leg_a()
	var lb0 := link.leg_b()
	await _hold([heavy, light], false)
	var t := 0.0
	var worst_over := -1e9
	while t < 1.8:
		await _tree.physics_frame
		t += 1.0 / 60.0
		worst_over = maxf(worst_over, link.rope_out() - link.length)
	var d1 := y1 - heavy.global_position.y            # + = the heavy one went down
	var d2 := light.global_position.y - y2            # + = the light one went up
	var dla := link.leg_a() - la0
	var dlb := link.leg_b() - lb0
	note("    after %.2f s: the heavy crate fell %.4f m and the light one rose %.4f m"
			% [t, d1, d2])
	check("C the heavy prop went DOWN", d1 > 0.5, "%.4f m" % d1)
	check("C ...and the light one went UP by the same rope", d2 > 0.5,
			"%.4f m" % d2)
	# THE CONSERVED QUANTITY IS THE ROPE, NOT THE HEIGHT, and the difference is
	# the 13.6 degrees the legs hang off vertical: a leg that lengthens by a
	# metre lowers its crate by a metre times a cosine that is itself changing as
	# the crate swings in under the sheave. So the "it is one rope" claim is made
	# on the ROPE — what one leg gains the other loses, to the millimetre — and
	# the heights are reported beside it rather than asserted against each other.
	note("    leg A grew %+.4f m while leg B lost %+.4f m (sum %+.5f m); the rope "
			% [dla, dlb, dla + dlb] + "was never more than %+.5f m past its own "
			% worst_over + "%.4f m" % link.length)
	check("C what one leg gains the other loses - it is ONE rope over one wheel",
			absf(dla + dlb) < 0.03, "%+.5f m" % (dla + dlb))
	check("C ...and the rope never went past its own length while it ran",
			worst_over < 0.03, "%+.5f m on %.2f m" % [worst_over, link.length])
	var a_got := 2.0 * d1 / (t * t)
	note("    measured acceleration %.4f m/s^2 against Atwood's %.4f (%.1f%%)"
			% [a_got, a_want, 100.0 * a_got / maxf(a_want, 1e-6)])
	check("C the pair accelerates at (m1-m2)g/(m1+m2), not at g",
			absf(a_got - a_want) < a_want * 0.30,
			"%.4f against %.4f m/s^2" % [a_got, a_want])
	check("C ...and that is nowhere near free fall, which is what a fake "
			+ "coupling would give", a_got < g * 0.35,
			"%.4f m/s^2 against g = %.4f" % [a_got, g])
	await shot("pulley_running")


# =====================================================================
#  D. and the legs sag (§1)
# =====================================================================
func d_it_sags() -> void:
	if link == null:
		return
	note("--- D. slack legs hang in a catenary -------------------------------")
	await _hold([heavy, light], true)
	heavy.global_position = Vector3(-OFFSET, Yard.PLAZA_Y + LOAD_Y, 0.0)
	light.global_position = Vector3(OFFSET, Yard.PLAZA_Y + LOAD_Y, 0.0)
	await frames(3)
	link.length = link.leg_a() + link.leg_b() + 3.0
	await frames(3)
	var pa := link.point_a()
	var chord := (pa + link.sheave) * 0.5
	var drawn := link.point_on_rope(0.25)             # the middle of leg A
	note("    with 3 m of slack in it, the middle of leg A is drawn at y = %.4f "
			% drawn.y + "against the straight chord's %.4f" % chord.y)
	check("D §1: a slack pulley leg SAGS below its own chord",
			drawn.y < chord.y - 0.20,
			"%.4f vs %.4f" % [drawn.y, chord.y])
	await shot("pulley_slack")
	link.length = link.leg_a() + link.leg_b() + 0.05
	await _hold([heavy, light], false)
	await frames(6)


# =====================================================================
#  E. the Grip Beam
# =====================================================================
func e_the_beam() -> void:
	if link == null:
		return
	note("--- E. hauling one end down with the Grip Beam ---------------------")
	await _hold([heavy, light], true)
	heavy.global_position = Vector3(-OFFSET, Yard.PLAZA_Y + 3.0, 0.0)
	light.global_position = Vector3(OFFSET, Yard.PLAZA_Y + 3.0, 0.0)
	await frames(3)
	link.length = link.leg_a() + link.leg_b() + 0.05
	await _hold([heavy, light], false)
	await frames(6)

	var y2 := light.global_position.y
	await pick_tool("Grip Beam")
	var found := await aim_from_ring(heavy, 3.8)
	check("E found the heavy crate with the crosshair", found)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	# Look down and walk back: the beam drags the crate towards the plaza.
	player.look_at_point(heavy.global_position + Vector3.DOWN * 2.5)
	await key(KEY_S, true)
	var worst := -1e9
	var t := 0.0
	while t < 2.2:
		await _tree.physics_frame
		t += 1.0 / 60.0
		worst = maxf(worst, link.rope_out() - link.length)
	await key(KEY_S, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(20)
	var rose: float = light.global_position.y - y2
	# THE BOUND IS THE BEAM'S OWN, exactly as in `tool_slider.gd` section F: the
	# beam is a spring in its own `_physics_process` whose blow-up guard is
	# `GripBeam.MAX_ACCEL`, and a force applied to a body is invisible to every
	# other node until the server integrates it. `rope_link.gd`'s own header says
	# the same thing in as many words — the position projection is a backstop for
	# "a force applied to the prop AFTER this node has run". So the rope can be
	# out by at most one step of that spring while it is being hauled on, and
	# must be back on its own length once the beam lets go.
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var bound := GripBeam.MAX_ACCEL * dt * dt
	note("    while the beam hauled one end, the other rose %.4f m; worst rope overrun %+.5f m (one step of the beam's own %.0f m/s^2 guard is %.4f m)"
			% [rose, worst, GripBeam.MAX_ACCEL, bound])
	check("E hauling on one end with the beam raises the other", rose > 0.3,
			"%.4f m" % rose)
	check("E ...and the rope was never out by more than one step of the beam's "
			+ "own spring while it did", worst < bound,
			"%+.5f m against %.4f m" % [worst, bound])
	await frames(60)
	note("    with the beam let go the rope is %+.5f m off its own length"
			% (link.rope_out() - link.length))
	check("E ...and nothing is left over once it lets go",
			link.rope_out() - link.length < 0.02,
			"%+.5f m" % (link.rope_out() - link.length))
	check("E ...and the pulley survived", constraints_of(PulleyLink.KIND) == 1,
			"%d pulleys" % constraints_of(PulleyLink.KIND))
	check("E ...and the wheel is still drawn", link.wheel_visible())
	await shot("pulley_hauled")


# =====================================================================
#  F. remove a member
# =====================================================================
func f_removal() -> void:
	note("--- F. removing one of the two props -------------------------------")
	await pick_tool("Remover")
	var found := await aim_from_ring(light, 3.8)
	check("F found the light crate to remove", found)
	await click(MOUSE_BUTTON_LEFT)
	await frames(12)
	check("F the prop is gone", not is_instance_valid(light))
	check("F ...and the pulley went with it",
			constraints_of(PulleyLink.KIND) == 0,
			"%d left" % constraints_of(PulleyLink.KIND))


# =====================================================================
#  G. undo
# =====================================================================
func g_undo() -> void:
	note("--- G. Z brings it back --------------------------------------------")
	var r := Sandbox.undo()
	await frames(12)
	note("    undo said: %s" % r.get("text", ""))
	check("G undo restored the prop and the pulley on it",
			constraints_of(PulleyLink.KIND) == 1,
			"%d pulleys after Z" % constraints_of(PulleyLink.KIND))
	link = _link_of()
	if link == null:
		return
	heavy = link.body_a as RigidBody3D
	light = link.body_b as RigidBody3D
	check("G ...and the wheel is drawn again", link.wheel_visible())


# =====================================================================
#  H. save and load
# =====================================================================
func h_save_and_load() -> void:
	if link == null:
		return
	note("--- H. a save slot -------------------------------------------------")
	# SETTLE THE RIG FIRST. Section E leaves the rope over-extended (the beam was
	# hauling on it when the section ended), and a rope saved over-extended comes
	# back over-extended and snaps — which is correct behaviour and is not what
	# this section is about. Put the pair back on a rope that is the length it
	# says it is, then freeze, then save.
	await _hold([heavy, light], true)
	heavy.global_position = Vector3(-OFFSET, Yard.PLAZA_Y + 3.5, 0.0)
	light.global_position = Vector3(OFFSET, Yard.PLAZA_Y + 3.5, 0.0)
	await frames(3)
	link.length = link.leg_a() + link.leg_b() + 0.05
	await _hold([heavy, light], false)
	await wait(0.6)
	await _hold([heavy, light], true)
	var len0 := link.length
	var sheave0 := link.sheave
	var out0 := link.rope_out()
	note("    saving on %.4f m of rope with %.4f m of it paid out"
			% [len0, out0])
	check("H ...and the rig really is on its own length before the save",
			absf(out0 - len0) < 0.2, "%+.5f m" % (out0 - len0))
	check("H the slot saves", Sandbox.save_slot(SLOT))
	Sandbox.cleanup()
	await frames(10)
	check("H ...and cleanup took the pulley with it",
			constraints_of(PulleyLink.KIND) == 0)
	check("H the slot loads", Sandbox.load_slot(SLOT))
	await frames(2)
	link = _link_of()
	if not check("H a pulley came back", link != null):
		return
	note("    straight off the load: A at %s (leg %.4f), B at %s (leg %.4f)"
			% [link.point_a(), link.leg_a(), link.point_b(), link.leg_b()])
	note("    rope %.4f -> %.4f m, sheave %s -> %s"
			% [len0, link.length, sheave0, link.sheave])
	check_near("H the ROPE LENGTH survived the round trip", link.length, len0,
			0.005)
	check_vec_near("H ...and the sheave is at the same fixed point",
			link.sheave, sheave0, 0.01)
	note("    the two legs measure %.4f m against the %.4f m they did before"
			% [link.rope_out(), out0])
	check_near("H ...and the two legs are still the length they were",
			link.rope_out(), out0, 0.05)
	# ...and the machine runs afterwards. A restored pulley whose props were
	# saved LIVE starts moving the moment the slot loads (that is what an Atwood
	# pair does), so this is reported rather than asserted against the frozen
	# figure above.
	await wait(0.6)
	note("    0.6 s later it has run on to %.4f m of rope out, %+.5f m past its "
			% [link.rope_out(), link.rope_out() - link.length] + "own length")
	check("H ...and the rope still holds after the load",
			link.rope_out() - link.length < 0.05,
			"%+.5f m" % (link.rope_out() - link.length))
	check("H ...and the wheel is drawn", link.wheel_visible())
	await shot("pulley_loaded")
