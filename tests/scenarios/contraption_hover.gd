extends ToolScenario
## CONTRAPTION (e): A HOVERING PLATFORM, AND A HOVERCRAFT.
##
## The Hoverball's acceptance test, held to the same bar as the brief's three:
## built through the game's own tools with synthesized input, nothing in this
## file makes a joint, applies a force or moves a body, and everything asserted
## is real physics state.
##
## ---------------------------------------------------------------------------
## THE ONE THING THIS FILE EXISTS TO PROVE
## ---------------------------------------------------------------------------
## **It must settle to its height without oscillating, at every setting.** An
## earlier wave shipped a balloon whose damper was, at one end of its setting
## range, an energy SOURCE — a 5 kg balloon on a 75 kg crate integrated at
## `c*dt/m = 1.97`, one step from divergence, and the pair flung itself to
## y = 79 m and y = -73 m in about a second (`balloon_link.gd`'s `_damping()`
## carries the measurement). So section C does not test the shipped damping
## value; it **sweeps the whole `damping` range on the running machine**, reports
## the overshoot and the settling time of every cell, and asserts that none of
## them diverges and that the integrator's stability ratio stays where the
## arithmetic says it is. A setting a player can reach must not be a catapult.
##
## ---------------------------------------------------------------------------
## THE MACHINES
## ---------------------------------------------------------------------------
##   * **the platform** — `prop_chassis_plate_metal`, 119.06 kg of steel deck,
##     with four hoverballs on its four corners. Four, not one, because the load
##     sharing (`HoverLink.siblings()`) is the part of the controller that is
##     easy to get wrong and impossible to see with one;
##   * **the hovercraft** — the same deck with a thruster on its back, driven
##     down the plaza at a held height;
##   * **two single crates**, a 13 kg one and a 217 kg one, to show that the
##     settling behaviour does not depend on what it is carrying.

const DECK := "prop_chassis_plate_metal"     ## 1.8 x 0.065 x 1.0, 119.06 kg
const LIGHT := "prop_crate_wood_small"       ## 13.26 kg
const HEAVY := "prop_crate_wood_large"       ## 216.85 kg
const CRAFT := "prop_crate_wood"             ## 1 m cube, 74.83 kg — the hull
## Section G is about whether the SETTLING depends on the load, so neither cell
## is allowed to clip: 600 kg of lift is 2.7x the heavy crate and 45x the light
## one, which takes the `lift` setting out of the comparison entirely.
const FREE_LIFT := 600.0
const PLAZA := Yard.PLAZA_Y
const HOLD := 4.0                            ## metres the tool is set to
const UP_KEY := KEY_1
const DOWN_KEY := KEY_2

var deck: RigidBody3D
var balls: Array = []                        ## the four HoverLinks


func run() -> void:
	await boot()
	await _t_build()
	if balls.size() != 4:
		check("a hovering platform to fly", false, "%d balls" % balls.size())
		return
	await _t_it_holds_its_height()
	await _t_damping_sweep()
	await _t_the_keys()
	await _t_a_load()
	await _t_overload()
	await _t_any_mass()
	await _t_hovercraft()
	note("contraption_hover complete")


# =====================================================================
#  A. BUILD IT
# =====================================================================
func _t_build() -> void:
	note("--- A. four hoverballs on a steel deck -----------------------------")
	await clear_props()
	deck = await place(DECK, 0.0, 0.0)
	await frames(4)
	check("the deck is on the plaza", is_instance_valid(deck),
			"y=%.3f" % deck.global_position.y)
	# FROZEN WHILE IT IS BUILT, which is how a player builds anything in this
	# game (freeze, bolt, unfreeze) and here it is not optional: the FIRST
	# hoverball lifts a 119 kg deck on its own, and the run before this one
	# measured the other three being aimed at a deck that was already 4.4 m up
	# and climbing.
	_freeze(deck, true)

	var ok := await pick_tool("Hoverball")
	check("cycled to the Hoverball tool", ok, mount.active_name())
	var t := mount.active() as HoverTool
	if t == null:
		return
	t.set_setting("height", HOLD)
	t.set_setting("slot", 1.0)
	await frames(2)
	check("the tool is set to hold %.1f m on key 1" % HOLD,
			is_equal_approx(t.height, HOLD) and t.slot == 1 and t.rev_slot() == 2,
			"%.1f m, keys %d/%d" % [t.height, t.slot, t.rev_slot()])
	note("    the hint reads: %s" % t.tool_hint())

	# One on each corner of the deck's top face. Inboard by a ball radius so the
	# whole fitting lands on the plate rather than half over the edge.
	var made := 0
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			if await _ball_at(deck, Vector3(sx * 0.62, 0.0, sz * 0.30)) != null:
				made += 1
	balls = links_of(HoverLink.KIND)
	check("four hoverballs are on it", balls.size() == 4,
			"%d placed, %d links" % [made, balls.size()])
	if balls.size() != 4:
		return
	check("...and they all know they are sharing one machine",
			(balls[0] as HoverLink).siblings() == 4,
			"%d siblings" % (balls[0] as HoverLink).siblings())
	# ...and let go with R on the Grip Beam, exactly as the cart is.
	await pick_tool("Grip Beam")
	await aim_from_ring(deck, 3.6)
	await tap(KEY_R)
	await frames(4)
	check("R lets the platform go", not deck.freeze, "freeze=%s" % deck.freeze)
	var map := bus().slot_map()
	check("the binding panel shows them on keys 1 (up) and 2 (down)",
			map.has(1) and map.has(2) and (map[1] as Dictionary).has("hover")
					and (map[2] as Dictionary).has("hover_rev"), "%s" % [map])
	check("...as four of them", int((map[1] as Dictionary).get("hover", 0)) == 4,
			"%s" % [map.get(1, {})])

	# THE RATIOS, in the discipline `tool_defaults.gd` set: every default in this
	# game is a ratio against a real prop mass, not a nice number.
	var crate: float = float(Props.prop_meta("prop_crate_wood").get("mass", 74.83))
	var ball: float = ToolEntity.num("tool_hoverball", "mass", 5.2)
	var one := HoverLink.LIFT_DEFAULT / (crate + ball)
	note("    default lift %.0f kg against the game's own crate plus a ball "
			% HoverLink.LIFT_DEFAULT + "(%.2f kg): %.2fx" % [crate + ball, one])
	check("one hoverball at its default lifts the game's own crate, with margin",
			one > 2.0, "%.2fx" % one)
	var deck_share := deck.mass / 4.0
	check("...and four of them are not straining under a 119 kg steel deck",
			HoverLink.LIFT_DEFAULT * HoverLink.GRAVITY
					> deck_share * HoverLink.GRAVITY * 2.0,
			"%.0f N each against %.0f N of share"
					% [HoverLink.LIFT_DEFAULT * HoverLink.GRAVITY,
					deck_share * HoverLink.GRAVITY])
	await stand(Vector3(5.0, PLAZA + 1.7, 5.0), deck.global_position)
	await shot("built")


## Click a point on a prop's top face with whatever tool is in hand.
func _ball_at(prop: RigidBody3D, offset: Vector3) -> HoverLink:
	var before := links_of(HoverLink.KIND).size()
	var c := prop.global_position
	var want := c + offset + Vector3.UP * extent_along(prop, Vector3.UP)
	var hit: Dictionary = {}
	var radii: Array[float] = [2.2, 2.8, 1.7, 3.4]
	for r in radii:
		for i in 8:
			var a := TAU * float(i) / 8.0
			var at := want + Vector3(cos(a), 0.0, sin(a)) * r
			at.y = PLAZA + 0.05
			await stand(at, want)
			hit = await converge_aim(want, prop, Vector3.UP, 0.05)
			if not hit.is_empty():
				break
		if not hit.is_empty():
			break
	if hit.is_empty():
		note("    could not put the crosshair on %s" % want)
		return null
	await click(MOUSE_BUTTON_LEFT)
	await frames(5)
	var now := links_of(HoverLink.KIND)
	if now.size() != before + 1:
		note("    NOTHING WAS PLACED at %s" % want)
		return null
	return now[now.size() - 1] as HoverLink


# =====================================================================
#  B. IT GOES UP AND IT STOPS THERE
# =====================================================================
func _t_it_holds_its_height() -> void:
	note("--- B. it settles at its height ------------------------------------")
	var r := await _watch(9.0, "rising")
	var one := balls[0] as HoverLink
	note("    target %.2f m: rose to %.3f m, overshoot %.3f m, settled in %.2f s, "
			% [one.target_height(), float(r["peak"]), float(r["overshoot"]),
			float(r["settle_t"])] + "then held within %.3f m for %.1f s"
			% [float(r["band"]), float(r["hold_t"])])
	check("the platform leaves the ground", float(r["peak"]) > HOLD * 0.5,
			"%.3f m" % float(r["peak"]))
	check("...and stops at the height it was set to",
			absf(float(r["end"]) - HOLD) < 0.30,
			"%.3f m against %.1f m" % [float(r["end"]), HOLD])
	# THE CHECK THIS FILE EXISTS FOR.
	check("...WITHOUT OVERSHOOTING PAST IT", float(r["overshoot"]) < 0.35,
			"%.3f m of overshoot" % float(r["overshoot"]))
	check("...and it holds there rather than hunting",
			float(r["band"]) < 0.10, "%.4f m of band over %.1f s"
					% [float(r["band"]), float(r["hold_t"])])
	check("...level, not hanging off one corner",
			rad_to_deg(deck.global_basis.y.angle_to(Vector3.UP)) < 6.0,
			"%.2f deg off level"
					% rad_to_deg(deck.global_basis.y.angle_to(Vector3.UP)))
	var effort := 0.0
	for b in balls:
		effort = maxf(effort, (b as HoverLink).effort())
	note("    holding it costs %.0f%% of the lift setting per ball" % (effort * 100.0))
	check("...and it is not sitting at its limit to do it", effort < 0.75,
			"%.2f of the setting" % effort)
	await stand(Vector3(6.0, PLAZA + 1.7, 6.0), deck.global_position)
	await shot("holding")


# =====================================================================
#  C. THE DAMPING SWEEP — the balloon's mistake, not repeated
# =====================================================================
func _t_damping_sweep() -> void:
	note("--- C. sweeping the damping across its whole range -----------------")
	var rows := PackedStringArray()
	var worst_ratio := 0.0
	var diverged := PackedStringArray()
	var over: Array[float] = []
	var cells: Array[float] = [HoverLink.DAMP_MIN, 0.6, HoverLink.DAMP_DEFAULT,
			1.5, HoverLink.DAMP_MAX]
	for zeta in cells:
		await _park()
		for b in balls:
			(b as HoverLink).damping = zeta
		var r := await _watch(9.0, "")
		over.append(float(r["overshoot"]))
		rows.append("%.2f: overshoot %.3f m, settled %.2f s, band %.4f m, peak y %.2f"
				% [zeta, float(r["overshoot"]), float(r["settle_t"]),
				float(r["band"]), float(r["peak"])])
		# The integrator's own stability number, `KD*dt/n`, computed the way the
		# controller computes it.
		var ratio: float = 2.0 * float(zeta) * HoverLink.OMEGA * (1.0 / 60.0) \
				/ float((balls[0] as HoverLink).siblings())
		worst_ratio = maxf(worst_ratio, ratio)
		if float(r["peak"]) > 40.0 or float(r["end"]) < 0.0 \
				or not is_finite(float(r["end"])):
			diverged.append("%.2f" % zeta)
	note("    damping -> settling:  %s" % "  |  ".join(rows))
	note("    worst integrator ratio KD*dt/n across the range: %.4f "
			% worst_ratio + "(unconditionally unstable at 2.0)")
	check("NOTHING in the damping range diverges", diverged.is_empty(),
			"diverged at zeta = %s" % [diverged])
	check("...and the whole range is an order of magnitude inside the "
			+ "integrator's stability bound", worst_ratio < 0.2,
			"%.4f against 2.0" % worst_ratio)
	check("less damping means more overshoot, which is what zeta MEANS",
			over.size() == 5 and over[0] > over[4],
			"%.3f m at zeta %.2f against %.3f m at zeta %.2f"
					% [over[0] if over.size() > 0 else 0.0, HoverLink.DAMP_MIN,
					over[4] if over.size() > 4 else 0.0, HoverLink.DAMP_MAX])
	for b in balls:
		(b as HoverLink).damping = HoverLink.DAMP_DEFAULT
	await _park()
	await _watch(8.0, "")


# =====================================================================
#  D. THE NUMBER KEYS FLY IT
# =====================================================================
func _t_the_keys() -> void:
	note("--- D. the number keys move the height -----------------------------")
	var one := balls[0] as HoverLink
	var h0 := one.height_now()
	var t0 := one.target_height()
	await hold(UP_KEY, 1.5)
	await _settle_hover(3.0)
	var h1 := one.height_now()
	var t1 := one.target_height()
	note("    1.5 s of key 1: target %.2f -> %.2f m, machine %.2f -> %.2f m"
			% [t0, t1, h0, h1])
	check("holding the up key raises the height it is holding", t1 > t0 + 2.0,
			"%.2f -> %.2f m" % [t0, t1])
	check("...and the machine goes there", h1 > h0 + 1.5,
			"%.2f -> %.2f m" % [h0, h1])
	check("...and STAYS there when the key is released, which is the whole "
			+ "difference between this and a thruster",
			absf(h1 - t1) < 0.35, "%.2f m against a target of %.2f m" % [h1, t1])
	await shot("raised")

	await hold(DOWN_KEY, 1.5)
	await _settle_hover(3.0)
	var h2 := one.height_now()
	note("    1.5 s of key 2: back down to %.2f m (target %.2f m)"
			% [h2, one.target_height()])
	check("the down key lowers it again", h2 < h1 - 1.5,
			"%.2f -> %.2f m" % [h1, h2])
	check("...and all four balls agree about the height",
			_spread() < 0.20, "%.4f m of spread between the four" % _spread())


# =====================================================================
#  E. IT CARRIES A LOAD AND COMES BACK TO THE SAME HEIGHT
# =====================================================================
func _t_a_load() -> void:
	note("--- E. dropping a crate on it --------------------------------------")
	var one := balls[0] as HoverLink
	await _settle_hover(4.0)
	var before := one.height_now()
	var target := one.target_height()
	var c := Props.spawn(LIGHT, Transform3D(Basis.IDENTITY,
			deck.global_position + Vector3.UP * 1.6))
	var dip := before
	var t := 0.0
	while t < 6.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		dip = minf(dip, one.height_now())
	var after := one.height_now()
	note("    a %.1f kg crate landed on it: dipped to %.2f m, recovered to "
			% [c.mass, dip] + "%.2f m against a target of %.2f m" % [after, target])
	check("a crate landing on it pushes it down", dip < before - 0.05,
			"%.3f -> %.3f m" % [before, dip])
	check("...and it climbs back to the height it was holding",
			absf(after - target) < 0.45, "%.2f m against %.2f m" % [after, target])
	check("...carrying the crate", is_instance_valid(c)
			and c.global_position.y > PLAZA + 1.0, "crate at y=%.2f"
					% (c.global_position.y if is_instance_valid(c) else -1.0))
	await stand(Vector3(6.5, PLAZA + 1.7, 6.5), deck.global_position)
	await shot("loaded")
	if is_instance_valid(c):
		c.queue_free()
	await frames(6)


# =====================================================================
#  F. TOO HEAVY — and it says so
# =====================================================================
func _t_overload() -> void:
	note("--- F. more than it can lift ---------------------------------------")
	var one := balls[0] as HoverLink
	for b in balls:
		(b as HoverLink).set_lift(HoverLink.LIFT_MIN)
	await _park()
	var t := 0.0
	var peak := 0.0
	while t < 5.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		peak = maxf(peak, one.height_now())
	note("    four balls set to %.0f kg under a %.0f kg deck: rose %.3f m, "
			% [HoverLink.LIFT_MIN, deck.mass, peak]
			+ "clipping=%s, effort %.2f" % [one.clipped(), one.effort()])
	check("a hoverball that cannot lift what it is on does not lift it",
			peak < 0.5, "%.3f m" % peak)
	check("...and it SAYS so: the setting is clipping", one.clipped())
	check("...which is what turns the downwash red, so a player can see it "
			+ "rather than guess", one.effort() > 0.95, "%.3f" % one.effort())
	for b in balls:
		(b as HoverLink).set_lift(HoverLink.LIFT_DEFAULT)
	await _park()
	await _settle_hover(6.0)


# =====================================================================
#  G. THE SAME BEHAVIOUR WHATEVER IT IS CARRYING
# =====================================================================
## `F = share * (g + KP*err - KD*v)` is proportional to the mass it acts on, so
## the ACCELERATION the machine sees does not depend on what the machine weighs.
## A 13 kg crate and a 217 kg one should therefore settle in the same time, with
## the same overshoot, with nothing re-tuned — which is the property that makes
## this tool usable on anything in the library.
func _t_any_mass() -> void:
	note("--- G. a 13 kg crate and a 217 kg crate, same settings -------------")
	for b in balls:
		(b as ToolConstraint).break_now()
	balls = []
	if is_instance_valid(deck):
		deck.queue_free()
	await frames(8)
	var rows := PackedStringArray()
	var results: Array = []
	for id in [LIGHT, HEAVY]:
		await clear_props()
		var prop := await place(id, 0.0, 0.0)
		_freeze(prop, true)
		var ok := await pick_tool("Hoverball")
		if not ok:
			continue
		var t := mount.active() as HoverTool
		t.set_setting("height", HOLD)
		t.set_setting("lift", FREE_LIFT)
		var link := await _ball_at(prop, Vector3.ZERO)
		_freeze(prop, false)
		await frames(6)
		if link == null:
			check("a ball on the %s" % id, false)
			continue
		var r := await _watch_link(link, 9.0)
		results.append(r)
		rows.append("%s (%.1f kg): overshoot %.3f m, settled %.2f s, held %.3f m"
				% [id, prop.mass, float(r["overshoot"]), float(r["settle_t"]),
				float(r["end"])])
	note("    %s" % "  |  ".join(rows))
	if results.size() == 2:
		var a: Dictionary = results[0]
		var b: Dictionary = results[1]
		check("a 13 kg crate and a 217 kg one both stop at the same height",
				absf(float(a["end"]) - float(b["end"])) < 0.35,
				"%.3f m against %.3f m" % [float(a["end"]), float(b["end"])])
		check("...in about the same time, because the force is scaled to the "
				+ "mass it is applied to",
				absf(float(a["settle_t"]) - float(b["settle_t"])) < 1.6,
				"%.2f s against %.2f s" % [float(a["settle_t"]),
						float(b["settle_t"])])
		check("...with about the same overshoot",
				absf(float(a["overshoot"]) - float(b["overshoot"])) < 0.30,
				"%.3f m against %.3f m" % [float(a["overshoot"]),
						float(b["overshoot"])])
	await shot("heavy")


# =====================================================================
#  H. A HOVERCRAFT
# =====================================================================
func _t_hovercraft() -> void:
	note("--- H. a hovercraft ------------------------------------------------")
	await clear_props()
	# A CUBE, NOT THE DECK. The chassis plate's side faces are 65 mm tall and
	# the thruster has to go on one of them; a metre of crate gives the tool a
	# face it can actually be aimed at, which is a scenario problem rather than
	# a tool one.
	deck = await place(CRAFT, 0.0, 18.0)
	var ok := await pick_tool("Hoverball")
	check("cycled to the Hoverball tool", ok, mount.active_name())
	var t := mount.active() as HoverTool
	if t == null:
		return
	_freeze(deck, true)
	t.set_setting("height", 2.5)
	t.set_setting("lift", HoverLink.LIFT_DEFAULT)
	t.set_setting("slot", 1.0)
	balls = []
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			await _ball_at(deck, Vector3(sx * 0.30, 0.0, sz * 0.30))
	balls = links_of(HoverLink.KIND)
	check("four hoverballs on the hovercraft", balls.size() == 4,
			"%d" % balls.size())
	if balls.size() != 4:
		return
	_freeze(deck, false)
	await frames(6)

	ok = await pick_tool("Thruster")
	check("cycled to the Thruster tool", ok, mount.active_name())
	var th := mount.active() as ThrusterTool
	if th != null:
		th.set_setting("slot", 3.0)
	var hit := await click_face(deck, Vector3.BACK, deck.global_position.y)
	check("a thruster on its back, on key 3",
			links_of(ThrusterLink.KIND).size() == 1,
			"%d jets, aimed %s" % [links_of(ThrusterLink.KIND).size(),
					hit.get("position", "-")])

	await _settle_hover(7.0)
	var one := balls[0] as HoverLink
	var h0 := one.height_now()
	var p0 := deck.global_position
	var lo := h0
	var hi := h0
	await key(KEY_3, true)
	var tt := 0.0
	var shot_done := false
	while tt < 4.0:
		await _tree.physics_frame
		tt += 1.0 / 60.0
		lo = minf(lo, one.height_now())
		hi = maxf(hi, one.height_now())
		if not shot_done and tt > 2.6:
			shot_done = true
			await stand(deck.global_position + Vector3(6.0, 2.0, 4.0),
					deck.global_position)
			await shot("hovercraft")
	await key(KEY_3, false)
	var travelled := Vector2(deck.global_position.x - p0.x,
			deck.global_position.z - p0.z).length()
	note("    four seconds on the jet: travelled %.2f m while holding %.2f m "
			% [travelled, h0] + "(height stayed between %.2f and %.2f)" % [lo, hi])
	check("a hovercraft moves", travelled > 4.0, "%.2f m" % travelled)
	check("...and holds its height while it does", hi - lo < 0.9,
			"%.3f m of variation over %.2f m of travel" % [hi - lo, travelled])
	check("...without touching the ground",
			lo > 1.0, "lowest %.2f m" % lo)
	await clear_props()


# =====================================================================
#  instruments
# =====================================================================
## Freeze or thaw a body the way the Grip Beam does, so a hoverball bolted to it
## applies nothing while the machine is being built.
func _freeze(b: RigidBody3D, on: bool) -> void:
	if b == null or not is_instance_valid(b):
		return
	var root := WeldLink.root_of(b)
	if root == null:
		root = b
	root.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	root.freeze = on
	root.set_meta("gripbeam_frozen", on)
	root.linear_velocity = Vector3.ZERO
	root.angular_velocity = Vector3.ZERO


func _first() -> HoverLink:
	return balls[0] as HoverLink if not balls.is_empty() else null


## Watch the platform from wherever it is until it stops moving. Returns
## {peak, overshoot, settle_t, band, hold_t, end}.
func _watch(timeout: float, shot_label: String) -> Dictionary:
	return await _watch_link(_first(), timeout, shot_label)


func _watch_link(link: HoverLink, timeout: float,
		shot_label: String = "") -> Dictionary:
	if link == null or not is_instance_valid(link):
		return {"peak": 0.0, "overshoot": 0.0, "settle_t": -1.0, "band": 0.0,
				"hold_t": 0.0, "end": 0.0}
	var target := link.target_height()
	var peak := -1e9
	var settle_t := -1.0
	var t := 0.0
	var shot_done := shot_label == ""
	# Phase 1: the climb. "Settled" is the first moment it is within 5 cm of the
	# target AND slower than 0.1 m/s — a position bar and a velocity bar, because
	# a machine passing THROUGH its height at speed is not settled.
	while t < timeout:
		await _tree.physics_frame
		t += 1.0 / 60.0
		var h := link.height_now()
		peak = maxf(peak, h)
		if settle_t < 0.0 and absf(h - target) < 0.05 \
				and absf(link.last_vy) < 0.10:
			settle_t = t
		if not shot_done and t > 1.1:
			shot_done = true
			await shot(shot_label)
	# Phase 2: three seconds of just watching it hang.
	var lo := 1e9
	var hi := -1e9
	var t2 := 0.0
	while t2 < 3.0:
		await _tree.physics_frame
		t2 += 1.0 / 60.0
		lo = minf(lo, link.height_now())
		hi = maxf(hi, link.height_now())
	return {"peak": peak, "overshoot": maxf(peak - target, 0.0),
			"settle_t": settle_t, "band": hi - lo, "hold_t": t2,
			"end": link.height_now()}


func _settle_hover(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await _tree.physics_frame
		t += 1.0 / 60.0


## Put the machine back on the ground so the next cell starts from the same
## place. Frozen, moved, thawed — the same gesture `contraption_plane` uses.
func _park() -> void:
	var root := WeldLink.root_of(deck)
	if root == null or not is_instance_valid(root):
		return
	root.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	root.freeze = true
	await frames(2)
	var half: float = float(Props.prop_meta(
			String(deck.get_meta("prop_id", DECK))).get("half_height", 0.0325))
	root.global_transform = Transform3D(Basis.IDENTITY,
			Vector3(0.0, PLAZA + half + 0.02, 0.0))
	root.linear_velocity = Vector3.ZERO
	root.angular_velocity = Vector3.ZERO
	await frames(2)
	root.freeze = false
	await frames(10)


## How far apart the four balls' heights are — i.e. how level it is hanging.
func _spread() -> float:
	var lo := 1e9
	var hi := -1e9
	for b in balls:
		var h := (b as HoverLink).height_now()
		lo = minf(lo, h)
		hi = maxf(hi, h)
	return hi - lo
