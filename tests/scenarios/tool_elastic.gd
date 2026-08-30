extends ToolScenario
## THE ELASTIC: Hooke's law on the running game, and a damping range that is
## proved non-divergent rather than assumed to be.
##
## The brief for this tool named one failure by name — "it must not be a
## catapult at any setting in its range" — because this project has already
## shipped that bug once. `balloon_link.gd`'s `_damping()` carries the
## post-mortem: a coefficient sized for the whole balloon-plus-load oscillator
## but applied to the balloon alone integrated at `c*dt/m = 1.97`, one step from
## divergence, and flung the pair to y = 79 m and y = -73 m in about a second.
## `contraption_hover.gd` answered the same question for the Hoverball by
## MEASURING its whole range, and section C is that measurement for a spring:
## forty-three cells of (prop x stiffness x damping), every one displaced by a
## metre and watched, with the peak excursion compared against the metre it was
## given — a passive spring can never exceed it.
##
## Section B is the other half of the claim. A spring that is stable and does not
## obey `F = -kx` is a damper with delusions, so the resting sag is measured at
## three stiffnesses against `m*g/k` computed with nothing running, and the same
## sag is measured across the damping range to prove that winding the damper does
## not move where the load hangs (it did, by 8.5%, before `elastic_link.gd`
## carried this step's gravity into the implicit solve).
##
## Sections D..H are what every constraint in this game is held to: it survives
## the Grip Beam, it goes when a prop goes, Z brings it back, and it comes out of
## a save slot the same object.

const CRATE := "prop_crate_wood"
const PLANK := "prop_plank_wood_short"          ## 3.0 kg - the library's lightest board
const SLAB := "prop_road_slab_concrete"         ## 1,149 kg - its heaviest
const SLOT := "elastic_test"

## The damping range, walked END TO END including both limits, because "at any
## setting in its range" is the claim.
const ZETAS := [0.0, 0.2, 0.35, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0]

## How far each cell of the sweep pulls the spring before letting go, metres,
## and how long it is then watched. 2.5 s is two and a half periods of the
## softest cell that oscillates at all and 150 physics steps of the stiffest —
## an explicit scheme past its stability limit doubles its excursion every step
## or two, so nothing can hide in a window this long.
const PULL := 1.0
const WATCH := 2.5

const ANCHOR_Y := 5.0                           ## metres over the plaza
const LOAD_Y := 2.2

var anchor: RigidBody3D
var load_body: RigidBody3D
var link: ElasticLink


func run() -> void:
	await boot()
	await a_make_one()
	await b_hookes_law()
	await c_the_whole_damping_range()
	await d_it_pulls_back()
	await e_the_beam()
	await f_removal()
	await g_undo()
	await h_save_and_load()
	await clear_props()
	note("tool_elastic complete")


func _link_of() -> ElasticLink:
	for c in ToolConstraint.all(_tree):
		if c is ElasticLink:
			return c as ElasticLink
	return null


func _g() -> float:
	return WorldGravity.world_g()


# =====================================================================
#  A. two clicks, and a coil you can see
# =====================================================================
func a_make_one() -> void:
	note("--- A. making one with the real tool --------------------------------")
	var y := Yard.PLAZA_Y + ANCHOR_Y
	anchor = await place_frozen(CRATE, Vector3(-2.0, y, 0.0))
	load_body = Props.spawn(CRATE, Transform3D(Basis.IDENTITY,
			Vector3(-2.0, Yard.PLAZA_Y + LOAD_Y, 0.0)))
	await frames(2)
	load_body.freeze = true
	await frames(2)

	var picked_tool := await pick_tool("Elastic")
	check("A the belt has the Elastic", picked_tool, mount.active_name())
	check("A the HUD names the setting - and = will move",
			_hud_shows_first_setting(mount.active()),
			mount.hud().shown_setting())
	note("    hint: %s" % mount.active().tool_hint())

	var a := await click_prop(anchor, 4.2)
	check("A clicked the frozen anchor", a)
	# LOOK SOMEWHERE ELSE FIRST. The pending cord runs from the point clicked on
	# prop A to wherever the crosshair is NOW, and the crosshair has not moved
	# since the click — a cord of zero length is correctly not drawn, and testing
	# for it there would be testing the wrong frame.
	await aim_at(load_body.global_position)
	await frames(2)
	check("A the tool is visibly half-done (a pending cord is drawn)",
			mount.ghost_link_visible(), mount.active().tool_hint())
	var b := await click_prop(load_body, 4.2)
	check("A clicked the load", b)
	await frames(6)
	link = _link_of()
	if not check("A an elastic exists", link != null):
		return
	note("    rest length %.4f m, %.0f N/m, zeta %.2f"
			% [link.rest, link.stiffness, link.damping])
	check("A its rest length is the gap between the two clicks",
			absf(link.rest - link.span()) < 0.02,
			"rest %.4f m, span %.4f m" % [link.rest, link.span()])
	check("A §1's constraint render: the COIL is really drawn", link.coil_visible())
	var mid := link.point_on_coil(0.5)
	check("A ...and the drawn coil runs between the two props",
			mid.distance_to((link.point_a() + link.point_b()) * 0.5) < 0.5,
			"coil mid %s vs chord mid %s"
					% [mid, (link.point_a() + link.point_b()) * 0.5])
	check("A a fresh elastic is at rest (it does not yank the prop)",
			absf(link.extension()) < 0.02, "%.4f m of extension" % link.extension())
	check("A it went on the undo stack", Sandbox.undo_depth() > 0,
			"%s" % [Sandbox.undo_labels()])

	load_body.freeze = false
	load_body.sleeping = false
	await frames(4)
	await stand(Vector3(-2.0, Yard.PLAZA_Y + 0.05, 5.6),
			Vector3(-2.0, y - 1.6, 0.0))
	await wait(3.0)
	await shot("elastic_hanging")


# =====================================================================
#  B. F = -kx, on the running game
# =====================================================================
## FROM HERE ON THE RIG HANGS CENTRE TO CENTRE, and that is a measurement
## decision rather than a convenience. A click lands on a FACE, so the elastic
## section A made pulls on a point 0.5 m off the crate's centre line: the crate
## then hangs as a PENDULUM as well as a spring, and a pendulum swinging on a
## spring is undamped in the one direction this section is not measuring. The
## object under test is identical — same class, same factory, the one section A
## drove with the mouse — it is only tied on the axis so that "how far did it
## stretch" is not contaminated by "how far did it swing".
func b_hookes_law() -> void:
	note("--- B. Hooke's law -------------------------------------------------")
	var body := await _swap_load(CRATE)
	if body == null or link == null:
		return
	var m: float = body.mass
	var g := _g()
	note("    the load is %.3f kg, g is %.3f m/s^2, the spring is %.3f m long"
			% [m, g, link.rest])

	var rows: Array = []
	for k in [1200.0, 3000.0, 8000.0]:
		var got := await _equilibrium(float(k), 1.0)
		var want := m * g / float(k)
		rows.append([float(k), got, want])
		note("    %6.0f N/m -> sag %.4f m, arithmetic says %.4f m (%.1f%%)"
				% [k, got, want, 100.0 * got / maxf(want, 1e-6)])
		check_near("B a %.0f N/m elastic sags m*g/k under the crate" % k,
				got, want, want * 0.06)

	var r0: Array = rows[0]
	var r2: Array = rows[2]
	var ratio: float = float(r0[1]) / maxf(float(r2[1]), 1e-6)
	var want_ratio: float = float(r2[0]) / float(r0[0])
	note("    sag at 1200 N/m over sag at 8000 N/m = %.3f, stiffness ratio %.3f"
			% [ratio, want_ratio])
	check_near("B the sag is inversely proportional to the stiffness",
			ratio, want_ratio, want_ratio * 0.08)

	# THE DAMPING SETTING MUST NOT MOVE THE RESTING HEIGHT. See the long note in
	# elastic_link.gd: without this step's gravity carried into the implicit
	# solve it moves it by 8.5% at the default and 23% at critical, so this is a
	# real defect that was found and closed rather than a formality.
	var sags: Array = []
	for z in [0.0, 0.5, 1.0, 2.0]:
		sags.append(await _equilibrium(ElasticLink.STIFF_DEFAULT, float(z)))
	note("    sag at zeta 0.00 / 0.50 / 1.00 / 2.00: %.4f  %.4f  %.4f  %.4f m"
			% sags)
	var lo: float = sags.min()
	var hi: float = sags.max()
	check("B winding the DAMPING does not move where the load hangs",
			hi - lo < 0.005,
			"%.4f m of spread over the whole damping range" % (hi - lo))

	# And the force the solver applied IS k * extension.
	link.stiffness = ElasticLink.STIFF_DEFAULT
	link.damping = ElasticLink.DAMP_DEFAULT
	var worst := 0.0
	for _i in 90:
		await _tree.physics_frame
		worst = maxf(worst, absf(link.force_newtons() - link.hooke_force()))
	note("    worst |applied force - k*x| over 1.5 s at rest: %.3f N, "
			% worst + "against %.1f N of load" % link.hooke_force())
	check("B the force the solver applies IS k times the extension",
			worst < maxf(absf(link.hooke_force()) * 0.05, 5.0),
			"%.3f N" % worst)
	check("B ...and the blow-up guard never engaged", not link.last_clipped)


## Put the load exactly where `m*g/k` says it should hang, let go with no
## velocity, and average the extension over the second half of two seconds.
##
## This is the right instrument and `settle()` is not: at zeta = 0 the spring is
## genuinely undamped and NEVER settles, so a velocity-based wait would time out
## on the one setting the check most needs to cover. Placing the load at the
## PREDICTED equilibrium turns the measurement into "does it stay there", and if
## it does not, the mean of what follows is the real equilibrium anyway.
func _equilibrium(k: float, zeta: float) -> float:
	link.stiffness = k
	link.damping = zeta
	var m: float = load_body.mass
	load_body.linear_velocity = Vector3.ZERO
	load_body.angular_velocity = Vector3.ZERO
	load_body.global_position = anchor.global_position \
			+ Vector3.DOWN * (link.rest + m * _g() / k)
	load_body.sleeping = false
	await frames(2)
	var t := 0.0
	var sum := 0.0
	var n := 0
	while t < 2.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		if t > 1.0:
			sum += link.extension()
			n += 1
	return sum / maxf(float(n), 1.0)


# =====================================================================
#  C. THE WHOLE DAMPING RANGE, AND IT IS NOT A CATAPULT ANYWHERE IN IT
# =====================================================================
## C1 is the stability question on its own terms and C2 is the plain-language
## one; both are here because neither alone is the claim.
##
## **C1 SWITCHES THE LOAD'S GRAVITY OFF, and that is the honest way to ask.**
## The question "can this damper add energy" is about the HOMOGENEOUS system:
## displace the spring, let go, and see whether the excursion ever exceeds the
## one you put in. Gravity adds a constant offset to that — `m*g/k` — which at
## the softest setting in the range is 3.67 m of sag on the game's own crate and
## 56 m on a road slab, so a rig that left it on would spend the sweep measuring
## the plaza catching the load rather than the spring holding it. Nothing else in
## the loop changes and the solver is not told, so energy the numerical scheme
## created would show up here exactly as it would with gravity on. Section B does
## the gravity case at three stiffnesses and four dampings, and C2 does it again
## over the whole damping range on the real hanging rig.
func c_the_whole_damping_range() -> void:
	note("--- C1. every damping setting, three props, gravity off ------------")
	var worst_gain := -1e9
	var worst_where := ""
	var clipped_any := false
	var bad := 0
	var cells := 0

	# The crate gets the whole range at all three stiffnesses; the lightest and
	# the heaviest props in the library get the ENDS of both ranges, which is
	# where an explicit scheme would break first — `omega*dt` is largest on the
	# lightest prop at the stiffest setting.
	var plan: Array = [
		[CRATE, [ElasticLink.STIFF_MIN, ElasticLink.STIFF_DEFAULT,
				ElasticLink.STIFF_MAX], ZETAS],
		[PLANK, [ElasticLink.STIFF_MIN, ElasticLink.STIFF_MAX],
				[0.0, 0.5, 1.0, 1.5, 2.0]],
		[SLAB, [ElasticLink.STIFF_MAX], [0.0, 1.0, 2.0]],
	]
	for row in plan:
		var prop_id: String = row[0]
		var body := await _swap_load(prop_id)
		if body == null or link == null:
			continue
		body.gravity_scale = 0.0
		note("    --- %s, %.2f kg ---" % [prop_id, body.mass])
		for k in row[1]:
			var line := ""
			for z in row[2]:
				link.stiffness = float(k)
				link.damping = float(z)
				var r := await _ring_test()
				cells += 1
				var gain: float = float(r["peak"]) - PULL
				if gain > worst_gain:
					worst_gain = gain
					worst_where = "%s k=%.0f zeta=%.2f (omega*dt %.3f)" \
							% [prop_id, k, z, link.omega() / 60.0]
				clipped_any = clipped_any or bool(r["clipped"])
				if not bool(r["finite"]):
					bad += 1
				line += "%.2f:%+.3f " % [z, gain]
			note("      k=%6.0f  omega*dt %.3f   peak minus pull, metres:  %s"
					% [k, link.omega() / 60.0, line])

	note("    %d cells; worst energy gain anywhere: %+.4f m  (%s)"
			% [cells, worst_gain, worst_where])
	check("C1 NO SETTING IN THE DAMPING RANGE ADDS ENERGY - the excursion never "
			+ "exceeds the metre it was pulled by, on any prop at any stiffness",
			worst_gain < 0.03,
			"worst %+.4f m at %s over %d cells" % [worst_gain, worst_where, cells])
	check("C1 ...and nothing went non-finite or off the map", bad == 0,
			"%d cells did" % bad)
	check("C1 ...and the blow-up guard never engaged once in the sweep",
			not clipped_any)

	# --- C2: the same range, hanging, with gravity ON -----------------------
	note("--- C2. the whole range again, hanging, gravity ON -----------------")
	var body2 := await _swap_load(CRATE)
	if body2 == null or link == null:
		return
	var top := anchor.global_position.y
	var worst_high := -1e9
	var worst_low := 1e9
	for z in ZETAS:
		link.stiffness = ElasticLink.STIFF_DEFAULT
		link.damping = float(z)
		body2.linear_velocity = Vector3.ZERO
		body2.angular_velocity = Vector3.ZERO
		body2.global_position = anchor.global_position \
				+ Vector3.DOWN * (link.rest + PULL)
		body2.sleeping = false
		await frames(2)
		var t := 0.0
		var hi := -1e9
		var lo := 1e9
		while t < WATCH:
			await _tree.physics_frame
			t += 1.0 / 60.0
			hi = maxf(hi, body2.global_position.y)
			lo = minf(lo, body2.global_position.y)
		worst_high = maxf(worst_high, hi)
		worst_low = minf(worst_low, lo)
		note("      zeta %.2f: the crate stayed between y = %.3f and %.3f"
				% [z, lo, hi])
	note("    over the whole range: never above %.3f, never below %.3f; the "
			% [worst_high, worst_low] + "anchor is at %.3f and the plaza at %.3f"
			% [top, Yard.PLAZA_Y])
	check("C2 no setting flings the crate above the thing it is hung from",
			worst_high < top, "%.3f vs %.3f" % [worst_high, top])
	check("C2 ...nor drives it through the plaza",
			worst_low > Yard.PLAZA_Y - 0.05, "%.3f" % worst_low)

	await _swap_load(CRATE)
	if link != null:
		link.stiffness = ElasticLink.STIFF_DEFAULT
		link.damping = ElasticLink.DAMP_DEFAULT


## Replace the hanging prop and re-hang the elastic centre to centre, so every
## cell of the sweep starts from the same picture.
##
## THIS ONE PLACE CALLS THE LINK'S FACTORY DIRECTLY rather than clicking, and it
## is a rig and not the subject: section A makes an elastic through the real
## crosshair and the real mouse button, and forty-three cells of that would be
## forty-three minutes.
func _swap_load(id: String) -> RigidBody3D:
	if link != null and is_instance_valid(link):
		link.break_now()
	if load_body != null and is_instance_valid(load_body):
		load_body.queue_free()
	await frames(4)
	load_body = Props.spawn(id, Transform3D(Basis.IDENTITY,
			Vector3(-2.0, Yard.PLAZA_Y + LOAD_Y, 0.0)))
	await frames(2)
	if load_body == null:
		return null
	load_body.linear_velocity = Vector3.ZERO
	load_body.angular_velocity = Vector3.ZERO
	link = ElasticLink.stretch(anchor, anchor.global_position,
			load_body, load_body.global_position,
			ElasticLink.STIFF_DEFAULT, ElasticLink.DAMP_DEFAULT, world)
	await frames(2)
	return load_body


## One cell: pull the load PULL metres off the rest length, release, and record
## the biggest |extension| that follows. A passive spring can never exceed the
## displacement it was given; anything that does has been handed energy by the
## integrator.
func _ring_test() -> Dictionary:
	load_body.linear_velocity = Vector3.ZERO
	load_body.angular_velocity = Vector3.ZERO
	load_body.global_position = anchor.global_position \
			+ Vector3.DOWN * (link.rest + PULL)
	load_body.sleeping = false
	link.last_clipped = false
	await frames(2)
	var peak := 0.0
	var clipped := false
	var finite := true
	var t := 0.0
	while t < WATCH:
		await _tree.physics_frame
		t += 1.0 / 60.0
		var e := absf(link.extension())
		if not is_finite(e) or e > 200.0:
			finite = false
			peak = 200.0
			break
		peak = maxf(peak, e)
		clipped = clipped or link.last_clipped
	return {"peak": peak, "clipped": clipped, "finite": finite}


# =====================================================================
#  D. it stretches, and it pulls back
# =====================================================================
func d_it_pulls_back() -> void:
	if link == null:
		return
	note("--- D. stretch it and let go ---------------------------------------")
	load_body.gravity_scale = 1.0
	var e_eq := await _equilibrium(ElasticLink.STIFF_DEFAULT,
			ElasticLink.DAMP_DEFAULT)
	var y0: float = load_body.global_position.y
	var r0 := link.coil_radius()
	load_body.global_position += Vector3.DOWN * 1.30
	load_body.linear_velocity = Vector3.ZERO
	load_body.sleeping = false
	await frames(3)
	var e1 := link.extension()
	var r1 := link.coil_radius()
	note("    pulled down 1.30 m: extension %.4f -> %.4f m, drawn coil radius "
			% [e_eq, e1] + "%.4f -> %.4f m" % [r0, r1])
	check("D pulling the prop away really stretches the spring",
			e1 > e_eq + 1.0, "%.4f m -> %.4f m" % [e_eq, e1])
	check("D ...and the DRAWN coil necks as it does, so you can see the load",
			r1 < r0 * 0.85, "%.4f m -> %.4f m" % [r0, r1])
	check("D ...and it is pulling the ends together, not pushing them apart",
			link.force_newtons() > 0.0, "%.1f N" % link.force_newtons())
	await shot("elastic_stretched")

	await settle([load_body], 10.0)
	var y2: float = load_body.global_position.y
	note("    let go: came back to %.3f m; it was hanging at %.3f m" % [y2, y0])
	check("D it pulls back to where it was hanging", absf(y2 - y0) < 0.06,
			"%.4f m out" % absf(y2 - y0))
	await shot("elastic_recovered")


# =====================================================================
#  E. the Grip Beam
# =====================================================================
func e_the_beam() -> void:
	if link == null:
		return
	note("--- E. hauling on it with the Grip Beam ----------------------------")
	var was := constraints_of(ElasticLink.KIND)
	await pick_tool("Grip Beam")
	var found := await aim_from_ring(load_body, 3.6)
	check("E found the hanging prop with the crosshair", found)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	await key(KEY_S, true)
	var t := 0.0
	var peak := 0.0
	while t < 2.4:
		await _tree.physics_frame
		t += 1.0 / 60.0
		peak = maxf(peak, link.extension())
	await key(KEY_S, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	note("    the beam stretched it to %.3f m of extension" % peak)
	check("E the beam really loaded the spring", peak > 0.4, "%.3f m" % peak)
	check("E ...and the elastic survived being flung",
			is_instance_valid(link) and constraints_of(ElasticLink.KIND) == was,
			"%d elastics" % constraints_of(ElasticLink.KIND))
	await wait(5.0)
	check("E ...and it still holds the prop up off the plaza afterwards",
			load_body.global_position.y > Yard.PLAZA_Y + 0.8,
			"the load is at y = %.3f" % load_body.global_position.y)
	check("E ...and the coil is still drawn", link.coil_visible())


# =====================================================================
#  F. remove a member
# =====================================================================
func f_removal() -> void:
	note("--- F. removing a prop the elastic is on ---------------------------")
	await pick_tool("Remover")
	var found := await aim_from_ring(load_body, 3.6)
	check("F found the hanging prop to remove", found)
	await click(MOUSE_BUTTON_LEFT)
	await frames(12)
	check("F the prop is gone", not is_instance_valid(load_body))
	check("F ...and the elastic went with it",
			constraints_of(ElasticLink.KIND) == 0,
			"%d left" % constraints_of(ElasticLink.KIND))


# =====================================================================
#  G. undo
# =====================================================================
func g_undo() -> void:
	note("--- G. Z brings it back --------------------------------------------")
	var r := Sandbox.undo()
	await frames(12)
	note("    undo said: %s" % r.get("text", ""))
	check("G undo restored the prop and the elastic on it",
			constraints_of(ElasticLink.KIND) == 1,
			"%d elastics after Z" % constraints_of(ElasticLink.KIND))
	link = _link_of()
	if link == null:
		return
	load_body = link.body_b as RigidBody3D
	if load_body == anchor:
		load_body = link.body_a as RigidBody3D
	note("    the restored elastic is %.0f N/m, zeta %.2f, rest %.4f m"
			% [link.stiffness, link.damping, link.rest])
	check("G ...and it is drawn again", link.coil_visible())


# =====================================================================
#  H. save and load
# =====================================================================
func h_save_and_load() -> void:
	if link == null:
		return
	note("--- H. a save slot -------------------------------------------------")
	link.stiffness = 5400.0
	link.damping = 1.15
	load_body.sleeping = false
	await settle([load_body], 8.0)
	var rest0 := link.rest
	var k0 := link.stiffness
	var z0 := link.damping
	var sag0 := link.extension()
	var y0: float = load_body.global_position.y
	check("H the slot saves", Sandbox.save_slot(SLOT))
	Sandbox.cleanup()
	await frames(10)
	check("H ...and cleanup took the elastic with it",
			constraints_of(ElasticLink.KIND) == 0)
	check("H the slot loads", Sandbox.load_slot(SLOT))
	await frames(12)
	link = _link_of()
	if not check("H an elastic came back", link != null):
		return
	note("    rest %.4f -> %.4f, k %.0f -> %.0f, zeta %.2f -> %.2f"
			% [rest0, link.rest, k0, link.stiffness, z0, link.damping])
	check_near("H the REST LENGTH survived the round trip", link.rest, rest0, 0.003)
	check_near("H ...and the stiffness", link.stiffness, k0, 0.5)
	check_near("H ...and the damping", link.damping, z0, 0.01)
	check("H ...and it is drawn", link.coil_visible())
	var lb := link.body_b as RigidBody3D
	if lb != null and lb.freeze:
		lb = link.body_a as RigidBody3D
	if lb != null:
		lb.sleeping = false
		await settle([lb], 10.0)
		note("    the load hung at %.4f m before the save and %.4f m after"
				% [y0, lb.global_position.y])
		check_near("H ...and the load hangs at the same height as before",
				lb.global_position.y, y0, 0.05)
		note("    sag %.4f -> %.4f m" % [sag0, link.extension()])
		check_near("H ...on the same sag", link.extension(), sag0, 0.02)
	await shot("elastic_loaded")
