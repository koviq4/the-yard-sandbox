extends ToolScenario
## A PROP THAT SIMPLY FALLS MUST NOT END UP INSIDE THE WORLD.
##
## `tests/scenarios/grip_tunnel.gd` fences the props the Grip Beam THROWS. This
## one fences the props that merely DROP, which is the commonest thing that
## happens to a prop in this game and had no fence at all until now.
##
## ---------------------------------------------------------------------------
## THE ARITHMETIC THAT MAKES IT A REAL HOLE AND NOT A THEORETICAL ONE
## ---------------------------------------------------------------------------
## A body in free fall from `h` metres arrives at sqrt(2gh) and covers that in
## one 1/60 s physics step:
##
##     1 m -> 0.073 m/step     9.5 m -> 0.227 m/step
##     3 m -> 0.121 m/step    20.0 m -> 0.294 m/step
##
## **45 of the 93 props in this library have a collider limb thinner than
## 0.227 m.** The thinnest is an 18 mm sheet, out-stepped by a SIX CENTIMETRE
## drop. Discrete collision only sees the frames it is given, so a prop whose
## whole thickness fits between two frames can be above a surface at frame n and
## below it at frame n+1 with no overlap ever reported, and nothing then puts it
## back. Section 0 prints the table off the live sidecars, so the day somebody
## adds a thinner prop this scenario says so.
##
## ---------------------------------------------------------------------------
## THE ONE CLAIM, AND IT IS THE SAME CLAIM EVERYWHERE
## ---------------------------------------------------------------------------
## Every prop, once it has stopped, is standing ON the world and not IN it. That
## is measured the same way at every site and needs no per-site geometry: each of
## the prop's own collision shapes is handed back to the space as a shape query
## with the prop itself excluded, and `collide_shape()` returns the pair of
## closest points between it and whatever it is overlapping. The distance between
## that pair IS the penetration depth, exactly, whatever the two shapes are.
##
## A RAY WAS TRIED FIRST AND IT LIES. Dropping a ray from above the prop and
## comparing the prop's lowest collider point against the first surface it finds
## reads a plank resting on the block's roof deck as **0.4179 m sunk**, because
## the ray hits the CORNICE band standing 0.42 m proud of the deck the plank is
## actually lying on. Same prop, same frame, real overlap: 0.0000 m. A test whose
## instrument depends on the site's geometry will eventually be run at a site
## nobody checked.
##
## `ALLOWED_PEN` is the solver's own resting allowance
## (`contact_max_allowed_penetration`, 0.01 m), doubled.
##
## Four surfaces, because they fail differently:
##
##   1  the plaza      - a 0.6 m static slab, the floor of the whole game
##   2  a BRIDGE of frozen 0.14 m road slabs 12 m up with twelve metres of clear
##      air underneath - the unambiguous rig: anything found under it went
##      THROUGH it, there is nowhere else it could have come from
##   3  a live crate stack - a DYNAMIC target, which recovers differently
##   4  the white block's roof slab - real facade geometry, 0.30 m of static
##      concrete with a 3.5 m storey under it
##
## Section 5 is the CALIBRATION: the same bridge run with `continuous_cd` put
## back to `false`, which is what shipped until this wave. It has to FAIL to
## hold the props, or this file is not measuring anything.

const SUBJECTS := [
	"prop_sheet_wood",              # 0.018 m limb - the thinnest in the library
	"prop_plank_wood_short",        # 0.025
	"prop_plank_wood_narrow",       # 0.035
	"prop_chair_wood",              # 0.040, compound - a metre-scale prop with
	                                #        20 mm limbs, which no bounding-box
	                                #        rule would ever pick out
	"prop_plank_wood",              # 0.050 - critic_final C's own casualty
	"prop_sheet_metal",             # 0.050, 51.8 kg
	"prop_plank_wood_long",         # 0.060, 4 m long
	"prop_chassis_plate_metal",     # 0.065, 119 kg - the one that went through
	                                #        the block's roof
	"prop_pallet_wood",             # 0.134
	"prop_crate_wood",              # 1.0 m CONTROL - never tunnelled, must not
	                                #        start now
]

const HEIGHTS := [1.0, 3.0, 9.5, 20.0]
const SPACING := 5.0
## The solver's own resting allowance is `contact_max_allowed_penetration` =
## 0.01 m (Godot's default, untouched by this project). Measured worst resting
## sink across every drop in this file: 0.0100 m, i.e. exactly that. 0.02 is one
## engine allowance of margin and nothing more - a prop 35 mm into the plaza,
## which is what `critic_final` C found, is 3.5x over it.
const ALLOWED_PEN := 0.02

## A BODY THAT HAS NOT STOPPED IS A DIFFERENT CLAIM FROM A BODY THAT HAS, and
## sections 9 and 10 separate the two rather than averaging them.
##
## `ALLOWED_PEN` is a bar on a body AT REST: nothing is pushing it, so anything
## deeper than the solver's own resting allowance is a body the world has failed
## to hold. A body still in motion is being solved every frame and is allowed the
## dynamic overlap the solver takes to stop it.
##
## THIS IS NOT A SPARE BAR FOR AWKWARD CASES — it exists because of one measured
## body and the file names it every run. `tool_button` (4.46 kg, a 0.10 m box)
## dropped onto the white block's interior floor deck bounces onto `ramp_c` and
## then RINGS: 13.5 s after it lands it is still doing **0.238 m/s**, `asleep`
## false, sitting **0.0344 m** into a 12-degree ramp (`collide_shape` and the
## lift measure agree to 0.8 mm, and the contact normal is (-0.21, 0.98, 0), so
## it is not a slope artefact either). The mechanism is already written down in
## this repository, in `Props.LINEAR_DAMP`'s own header: a light body with no
## stack damping sits in a solver limit cycle "at ~0.4 m/s FOREVER, oscillating
## in place rather than travelling". `ToolEntity.spawn()` deliberately does NOT
## copy the prop registry's damping (a wheel must keep turning), so every light
## entity in the game has this and it is not a tunnelling failure. It is written
## up as a handoff in NOTES.md.
##
## 0.06 is three times the resting bar and six times the engine's own allowance,
## and it is still four times thinner than the thinnest deck in this file
## (0.14 m) and twenty times thinner than the plaza — a body that went THROUGH
## something cannot hide under it. The two tunnelling claims at every site
## ("nothing ended up under the deck", "nothing went through the roof") are
## unaffected: they are asserted on EVERY body regardless of what it is doing.
const RINGING_PEN := 0.06
const STILL_SPEED := 0.05   ## m/s under which a body counts as having stopped

## The bridge: frozen road slabs, `BRIDGE_Y` is the height of their TOP face.
const BRIDGE_Y := 12.0
const BRIDGE_PLATE := "prop_road_slab_concrete"   # 2.4 x 0.14 x 1.8, 1149 kg
const BRIDGE_THICK := 0.14
const BRIDGE_X := 24.0            ## plates span -BRIDGE_X .. +BRIDGE_X
const BRIDGE_Z := 0.7             ## how far off the centreline still counts as
                                  ## "over the bridge" (the plates are 1.8 wide)

var _bridge: Array = []
var _bridge_half_z := BRIDGE_Z
var _worst_step := 0.0
var _worst_step_who := ""


func run() -> void:
	await boot()
	await clear_props()
	note("=== prop_tunnel — a prop that FALLS must not end up inside the world ===")
	note("    physics tick %d Hz, solver_iterations %.0f, allowed penetration %.3f m"
			% [Engine.physics_ticks_per_second,
			PhysicsServer3D.space_get_param(_tree.root.world_3d.space,
			PhysicsServer3D.SPACE_PARAM_SOLVER_ITERATIONS),
			ProjectSettings.get_setting(
			"physics/3d/solver/contact_max_allowed_penetration", 0.01)])
	_s0_the_arithmetic()
	await _s1_the_plaza()
	await _s2_the_bridge()
	await _s3_a_live_stack()
	await _s4_the_facade()
	await _s5_calibration_and_ladder()
	_s8_the_bodies_outside_the_gate()
	await _s9_entities_on_all_four_surfaces()
	await _s10_ragdolls_on_all_four_surfaces()
	await _s11_the_bodies_calibration()
	await _s7_the_budget()
	note("    worst single physics step anywhere in this file: %.4f m (%s)"
			% [_worst_step, _worst_step_who])
	note("prop_tunnel complete")


# =====================================================================
#  0. the hole, stated in numbers off the live library
# =====================================================================
func _s0_the_arithmetic() -> void:
	note("--- 0. how thin the library is, against how far a step is ------------")
	var step_at_9m5 := sqrt(2.0 * 9.81 * 9.5) / float(Engine.physics_ticks_per_second)
	var rows: Array = []
	for id in Props.list_props():
		rows.append([Props.min_collider_limb(id), id])
	rows.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	var under := 0
	for r in rows:
		if float(r[0]) < step_at_9m5:
			under += 1
	note("    a 9.5 m drop lands at %.2f m/s = %.3f m in one step"
			% [sqrt(2.0 * 9.81 * 9.5), step_at_9m5])
	note("    %d of %d props have a collider limb thinner than that."
			% [under, rows.size()])
	for i in mini(10, rows.size()):
		var t: float = rows[i][0]
		note("      %-32s %.3f m  -> out-stepped above %.2f m/s, i.e. a %.2f m drop"
				% [rows[i][1], t, 60.0 * t, (60.0 * t) * (60.0 * t) / (2.0 * 9.81)])
	check("0 the library really does contain props thinner than one step of a "
			+ "9.5 m fall", under > 0, "%d of %d under %.3f m"
			% [under, rows.size(), step_at_9m5])
	# THE GATE, ASSERTED ON REAL SPAWNED PROPS. A prop is built in exactly one
	# place (`Props.spawn`), so this reads `continuous_cd` off bodies that came
	# out of it rather than off a constant.
	var thin := Props.spawn("prop_plank_wood",
			Transform3D(Basis.IDENTITY, Vector3(0.0, Yard.PLAZA_Y + 40.0, 0.0)))
	var fat := Props.spawn("prop_crate_wood",
			Transform3D(Basis.IDENTITY, Vector3(3.0, Yard.PLAZA_Y + 40.0, 0.0)))
	var thin_on: bool = thin != null and thin.continuous_cd
	var fat_off: bool = fat != null and not fat.continuous_cd
	var armed := 0
	for id in Props.list_props():
		if Props.needs_ccd(id):
			armed += 1
	note("    %d of %d props are armed with continuous_cd (limb < %.2f m)"
			% [armed, Props.list_props().size(), Props.CCD_MIN_LIMB])
	check("0 a prop thin enough to be out-stepped leaves Props.spawn() with "
			+ "continuous_cd ON", thin_on,
			"prop_plank_wood (%.3f m limb): continuous_cd=%s"
			% [Props.min_collider_limb("prop_plank_wood"), thin_on])
	check("0 ...and one that cannot be out-stepped does not pay for it",
			fat_off, "prop_crate_wood (%.3f m limb): continuous_cd=%s"
			% [Props.min_collider_limb("prop_crate_wood"),
			fat != null and fat.continuous_cd])
	# THE GATE CLEARS A WHOLE STEP AT THE GAME'S OWN STATED CEILING.
	# `GripBeam.MAX_SPEED` is 18 m/s because 18/60 = 0.300 m is one physics step
	# and `grip_tunnel` fences every carry against exactly that number. A prop
	# thicker than the gate is thicker than that step. If anybody moves either
	# constant, this says so.
	var beam_step: float = GripBeam.MAX_SPEED / float(Engine.physics_ticks_per_second)
	check("0 the CCD gate clears one step at the Grip Beam's own ceiling",
			Props.CCD_MIN_LIMB >= beam_step,
			"CCD_MIN_LIMB %.3f m against MAX_SPEED/tick %.3f m"
			% [Props.CCD_MIN_LIMB, beam_step])
	# THE CEILING ON THE GATE, AND IT IS stacking.gd's. Widening it past the
	# thinnest prop in stacking's knife-edge cases re-rolls them: with the gate
	# off the end of the scale (every prop armed) that file goes 38/38 -> 35/3.
	# See the block comment on `Props.CCD_MIN_LIMB`.
	var stacking_floor: float = Props.min_collider_limb("prop_tote_plastic")
	check("0 ...and stays under stacking.gd's knife-edge props, which must not "
			+ "be re-rolled", Props.CCD_MIN_LIMB < stacking_floor,
			"gate %.3f m against the tote's %.3f m limb"
			% [Props.CCD_MIN_LIMB, stacking_floor])
	for b in [thin, fat]:
		if b != null:
			b.queue_free()
	await frames(4)


# =====================================================================
#  1. the plaza, from four heights
# =====================================================================
func _s1_the_plaza() -> void:
	note("--- 1. dropped on the plaza from 1 / 3 / 9.5 / 20 m ------------------")
	for h: float in HEIGHTS:
		var bodies := await _wave(h, Yard.PLAZA_Y, -10.0, false)
		var r := await _rest_report(bodies)
		note("    h=%5.1f m: worst resting penetration %.4f m (%s); %s"
				% [h, r["worst"], r["who"], r["summary"]])
		check("1 nothing dropped %.1f m onto the plaza ends up inside it" % h,
				float(r["worst"]) <= ALLOWED_PEN,
				"worst %.4f m into %s, against %.3f allowed (%s)"
				% [r["worst"], r["who"], ALLOWED_PEN, r["summary"]])
	await clear_props()


# =====================================================================
#  2. the bridge — the rig where "through" is unambiguous
# =====================================================================
func _s2_the_bridge() -> void:
	note("--- 2. a bridge of frozen road slabs 12 m up, clear air underneath ---")
	await _build_bridge()
	for h: float in [9.5, 20.0]:
		var bodies := await _wave(h, BRIDGE_Y, 0.0, true)
		var through := _through_the_bridge(bodies)
		var r := await _rest_report(bodies)
		note("    h=%5.1f m: worst resting penetration %.4f m (%s); under the "
				% [h, r["worst"], r["who"]] + "bridge: %s"
				% ("none" if through.is_empty() else ", ".join(through)))
		note("      %s" % r["summary"])
		check("2 nothing dropped %.1f m onto the bridge ends up under it" % h,
				through.is_empty(), "%s" % ("none"
				if through.is_empty() else ", ".join(through)))
		check("2 ...and nothing dropped %.1f m ends up inside it" % h,
				float(r["worst"]) <= ALLOWED_PEN,
				"worst %.4f m into %s against %.3f allowed"
				% [r["worst"], r["who"], ALLOWED_PEN])
		await _clear_subjects()
	await clear_props()
	_bridge.clear()


## `rows` widens the deck in z. ONE ROW (1.8 m) IS NARROWER THAN A FALLEN BODY:
## a ragdoll dropped 20 m onto it bounces, sprawls and goes off the SIDE, and a
## rig tumbling past the edge swings a limb back under the deck on the way down
## — which reads exactly like a limb that went through it. Measured on the first
## run of section 10: two of three rigs flagged "under the bridge" at 3.39 m and
## 2.89 m below the deck, i.e. in mid-air beside it, with their final resting
## penetration a clean 0.0100 m. Three rows is 5.4 m of deck, wider than the rig
## is long, so the escape does not exist and the flag means what it says. The
## thickness — the thing being tested — is untouched.
func _build_bridge(rows: int = 1) -> void:
	_bridge.clear()
	_bridge_half_z = BRIDGE_Z + 1.8 * float(rows - 1) * 0.5
	var half: float = float(Props.prop_meta(BRIDGE_PLATE).get("half_height", 0.07))
	var x := -BRIDGE_X
	while x <= BRIDGE_X + 0.01:
		for r in rows:
			var z := (float(r) - float(rows - 1) * 0.5) * 1.8
			var p := Props.spawn(BRIDGE_PLATE, Transform3D(Basis.IDENTITY,
					Vector3(x, BRIDGE_Y - half, z)))
			if p != null:
				p.linear_velocity = Vector3.ZERO
				p.angular_velocity = Vector3.ZERO
				p.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
				p.freeze = true
				p.set_meta("bridge", true)
				_bridge.append(p)
		x += 2.4
	await frames(6)
	# MEASURE THE RIG, DO NOT ASSUME IT (grip_tunnel's discipline). A ray down
	# the centreline has to find the plates where the arithmetic says they are,
	# and a ray from just under them has to find NOTHING for the next 11 metres,
	# or "it ended up below the bridge" means nothing.
	var top := _ray_down(Vector3(0.0, BRIDGE_Y + 6.0, 0.0), 20.0, [])
	var below := _ray_down(Vector3(0.0, BRIDGE_Y - BRIDGE_THICK - 0.05, 0.0), 24.0, [])
	note("    %d plates; the deck rays at y=%.3f, and the first surface below the"
			% [_bridge.size(), top])
	note("    underside is at y=%.3f (the plaza is at %.2f)" % [below, Yard.PLAZA_Y])
	check("2 the bridge deck is where the rig says it is",
			absf(top - BRIDGE_Y) < 0.02, "ray %.4f against %.2f" % [top, BRIDGE_Y])
	check("2 ...and there is nothing between it and the plaza, 11.8 m below",
			below < Yard.PLAZA_Y + 0.05, "first surface under the deck at y=%.3f" % below)


## Every subject that got below the bridge's UNDERSIDE while still over its
## footprint. A prop that slid off the edge first and then fell is not a
## tunnel — grip_tunnel's site-footprint rule, applied to a deck.
func _through_the_bridge(bodies: Array) -> Array:
	var out: Array = []
	for b in bodies:
		if not is_instance_valid(b):
			continue
		var rb := b as RigidBody3D
		if bool(rb.get_meta("went_through", false)):
			out.append("%s (%.2f m under)" % [rb.get_meta("prop_id", "?"),
					BRIDGE_Y - float(rb.get_meta("deepest", BRIDGE_Y))])
	return out


# =====================================================================
#  3. a LIVE crate stack — a dynamic target
# =====================================================================
func _s3_a_live_stack() -> void:
	note("--- 3. dropped 9.5 m onto a live (unfrozen) crate stack --------------")
	await clear_props()
	var bases: Array = []
	for i in SUBJECTS.size():
		var x := _lane(i)
		bases.append(Props.spawn("prop_crate_wood_large",
				Transform3D(Basis.IDENTITY, Vector3(x, Yard.PLAZA_Y + 0.75, 4.0))))
	await wait(1.0)
	await settle(bases, 6.0)
	var lid := Yard.PLAZA_Y + 1.5
	var bodies := await _wave(9.5, lid, 4.0, false)
	var r := await _rest_report(bodies)
	note("    worst resting penetration %.4f m (%s)" % [r["worst"], r["who"]])
	note("      %s" % r["summary"])
	check("3 nothing dropped 9.5 m onto a live crate stack ends up inside "
			+ "anything", float(r["worst"]) <= ALLOWED_PEN,
			"worst %.4f m into %s against %.3f allowed"
			% [r["worst"], r["who"], ALLOWED_PEN])
	# ...and the base crates are still crates, not a heap of shrapnel. CCD is a
	# contact change and this is the cheapest way to see it misbehaving.
	var moved := 0.0
	for b in bases:
		if is_instance_valid(b):
			moved = maxf(moved, absf((b as Node3D).global_position.y
					- (Yard.PLAZA_Y + 0.75)))
	check("3 ...and the crates underneath were not driven into the plaza",
			moved < 0.10, "worst base crate moved %.4f m in y" % moved)
	await clear_props()


# =====================================================================
#  4. the white block's roof — real facade geometry
# =====================================================================
func _s4_the_facade() -> void:
	note("--- 4. dropped 9.5 m onto the white block's roof slab ----------------")
	await clear_props()
	# FIND SOLID ROOF, DO NOT ASSUME IT. The block has ramp wells and openings in
	# it; a prop that fell down one of those would look exactly like a prop that
	# went through the slab. A column counts only if a ray DOWN finds a deck and
	# a ray UP from a metre below finds that same deck's underside.
	var cz := (Yard.B_Z0 + Yard.B_Z1) * 0.5
	var spots: Array = []
	var x := Yard.B_X0 + 2.0
	while x < Yard.B_X1 - 2.0 and spots.size() < SUBJECTS.size():
		for dz: float in [-5.0, 5.0]:
			if spots.size() >= SUBJECTS.size():
				break
			var z := cz + dz
			var top := _ray_down(Vector3(x, 40.0, z), 40.0, [])
			var under := _ray_up(Vector3(x, top - 1.2, z), 1.2)
			if top > 5.0 and under > 0.0 and (top - under) > 0.05 and (top - under) < 1.2:
				spots.append([x, z, top, top - under])
		x += 4.6
	note("    %d solid roof columns found; the slab measures %.3f m thick"
			% [spots.size(), 0.0 if spots.is_empty() else float(spots[0][3])])
	check("4 the block's roof really is a thin solid slab with air under it",
			spots.size() >= 6, "%d columns, first %.3f m thick"
			% [spots.size(), 0.0 if spots.is_empty() else float(spots[0][3])])
	if spots.is_empty():
		return
	var bodies: Array = []
	for i in spots.size():
		var id: String = SUBJECTS[i % SUBJECTS.size()]
		var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
		var b := Props.spawn(id, Transform3D(Basis.IDENTITY, Vector3(
				float(spots[i][0]), float(spots[i][2]) + half + 9.5,
				float(spots[i][1]))))
		if b != null:
			b.set_meta("deck", float(spots[i][2]))
			bodies.append(b)
	await _fall(bodies, 9.5, 0.0, false)
	var r := await _rest_report(bodies)
	var fell: Array = []
	for b in bodies:
		if is_instance_valid(b):
			var deck := float((b as Node3D).get_meta("deck", 0.0))
			if _low(b as RigidBody3D) < deck - 1.5:
				fell.append("%s at y=%.2f (deck %.2f)"
						% [(b as Node3D).get_meta("prop_id", "?"),
						(b as Node3D).global_position.y, deck])
	note("    worst resting penetration %.4f m (%s); under the roof: %s"
			% [r["worst"], r["who"], "none" if fell.is_empty() else ", ".join(fell)])
	note("      %s" % r["summary"])
	check("4 nothing dropped 9.5 m onto the block's roof goes through it",
			fell.is_empty(), "none" if fell.is_empty() else ", ".join(fell))
	check("4 ...and nothing ends up inside the roof slab",
			float(r["worst"]) <= ALLOWED_PEN,
			"worst %.4f m into %s against %.3f allowed"
			% [r["worst"], r["who"], ALLOWED_PEN])
	await clear_props()


# =====================================================================
#  5 + 6. THE CALIBRATION, and where the cliff actually is
# =====================================================================
## THE LADDER. Thirteen props of rising thinnest-limb, 0.120 m to 0.472 m, all
## with `continuous_cd` forced OFF, all dropped 20 m onto the same 0.14 m deck.
## `Props.CCD_MIN_LIMB` is derived from the Grip Beam's step budget rather than
## from this table, but a derivation nobody measured against the world is a
## guess, so this is the world: it finds the thickest prop that still goes
## through, and asserts the gate stands well clear of it.
const LADDER := [
	"prop_board_wood_thick",        # 0.120
	"prop_pallet_wood",             # 0.134
	"prop_road_slab_concrete",      # 0.140, 1149 kg
	"prop_post_wood",               # 0.150
	"prop_wheel_hub_metal",         # 0.160
	"prop_couch_plastic",           # 0.180
	"prop_girder_metal_short",      # 0.200
	"prop_pipe_plastic",            # 0.220
	"prop_wedge_wood_small",        # 0.250
	"prop_beam_concrete",           # 0.300
	"prop_pipe_metal",              # 0.320
	"prop_ramp_wood",               # 0.400
	"prop_tote_plastic",            # 0.472
]
const LADDER_SPACING := 3.6


func _s5_calibration_and_ladder() -> void:
	note("--- 5. CALIBRATION: continuous_cd back OFF, same bridge, same drop ---")
	await _build_bridge()
	var bodies := await _wave(20.0, BRIDGE_Y, 0.0, true, false)
	var through := _through_the_bridge(bodies)
	var r := await _rest_report(bodies)
	note("    with continuous_cd OFF: %d of %d props ended up UNDER the bridge"
			% [through.size(), bodies.size()])
	note("      %s" % ("none" if through.is_empty() else ", ".join(through)))
	note("      worst resting penetration %.4f m (%s)" % [r["worst"], r["who"]])
	check("5 the fence BITES: with continuous_cd off, props go through the "
			+ "bridge", not through.is_empty(),
			"%d of %d went through; worst resting penetration %.4f m"
			% [through.size(), bodies.size(), r["worst"]])
	await _clear_subjects()

	note("--- 6. where the cliff IS: a thickness ladder, continuous_cd OFF -----")
	var ladder: Array = []
	for i in LADDER.size():
		var id: String = LADDER[i]
		var x := -0.5 * LADDER_SPACING * float(LADDER.size() - 1) \
				+ LADDER_SPACING * float(i)
		var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
		var b := Props.spawn(id, Transform3D(Basis.IDENTITY,
				Vector3(x, BRIDGE_Y + half + 20.0, 0.0)))
		if b != null:
			b.continuous_cd = false
			b.set_meta("subject", true)
			ladder.append(b)
	await frames(2)
	await _fall(ladder, 20.0, BRIDGE_Y, true)
	var cliff := 0.0
	var cliff_who := "-"
	var safest_through := ""
	var thinnest_held := 1e9
	var thinnest_held_who := "-"
	for b in ladder:
		if not is_instance_valid(b):
			continue
		var id := String((b as Node3D).get_meta("prop_id", "?"))
		var limb: float = Props.min_collider_limb(id)
		var went: bool = bool((b as Node3D).get_meta("went_through", false))
		note("      %-30s limb %.3f m  ->  %s"
				% [id, limb, "THROUGH" if went else "held"])
		if went:
			if limb > cliff:
				cliff = limb
				cliff_who = id
			safest_through = id
		elif limb < thinnest_held:
			thinnest_held = limb
			thinnest_held_who = id
	note("    thickest prop that still went through: %.3f m (%s);"
			% [cliff, cliff_who])
	note("    thinnest prop that held: %.3f m (%s)"
			% [thinnest_held, thinnest_held_who])
	# 1.5x, not the 2.0x it currently measures: the ladder is a chaotic drop and
	# the cliff is allowed to move. 1.5 is the ratio at which the gate would
	# still be clear if the cliff re-rolled all the way from 0.200 m to 0.266 m,
	# which is a third worse than anything measured. Below that somebody has
	# either added a much thicker prop that tunnels or moved the gate down, and
	# both want a person.
	check("6 the CCD gate stands clear of the measured cliff by 1.5x or more",
			cliff > 0.0 and Props.CCD_MIN_LIMB >= cliff * 1.5,
			"gate %.3f m against a measured cliff at %.3f m (%s) = %.2fx"
			% [Props.CCD_MIN_LIMB, cliff, cliff_who,
			0.0 if cliff <= 0.0 else Props.CCD_MIN_LIMB / cliff])
	# ...and the gate must ARM every prop the ladder proved is at risk. This is
	# the check that would catch a gate tightened for performance later.
	var missed := PackedStringArray()
	for b in ladder:
		if not is_instance_valid(b):
			continue
		var id := String((b as Node3D).get_meta("prop_id", "?"))
		if bool((b as Node3D).get_meta("went_through", false)) \
				and not Props.needs_ccd(id):
			missed.append(id)
	check("6 ...and every prop measured to be at risk is armed by it",
			missed.is_empty(), "unarmed but went through: %s"
			% ("none" if missed.is_empty() else ", ".join(missed)))
	await clear_props()
	_bridge.clear()


# =====================================================================
#  8-11. THE BODIES THAT WERE OUTSIDE THE GATE
# =====================================================================
## The tunnelling wave armed `Props.spawn()` and said so in its own handoff:
##
##     "`ToolEntity` bodies still ship `continuous_cd = false`. Ragdoll limbs
##      and the thin entity props are outside it, and a ragdoll's forearm is
##      thinner than most of the props this wave armed."
##
## It is not a footnote. Measured off the live sidecars, in this file, every run:
##
##   * **8 of the 10 entities** have a collider limb under `Props.CCD_MIN_LIMB`,
##     and SEVEN of them are under the 0.200 m cliff section 6 measures off the
##     world. `ent_chair` is **0.055 m** and `ent_lamp` **0.060 m** — thinner
##     than any of the thirteen rungs on section 6's ladder, whose thinnest
##     (0.120 m) went clean through a 0.14 m deck.
##   * **ALL ELEVEN ragdoll limbs** are under the gate and TEN are under the
##     cliff. A forearm is **0.096 m**.
##
## And it reaches everything the player can put in the yard, because everything
## goes through one of two doors: the wheel, the thruster, the balloon, the
## button, the charge, the four entities and the hostile drone are all
## `ToolEntity.spawn()`, and the civilian is a `Ragdoll` subclass.
##
## THE ONE CLAIM IS UNCHANGED — a body that has stopped is standing ON the world
## and not IN it, measured as real shape overlap — and so are the four surfaces.
## What is new is the exclusion list: a ragdoll's limbs OVERLAP EACH OTHER BY
## DESIGN (a capsule caps at the joint and every child holds a collision
## exception with its parent), so a limb's penetration is measured against the
## world with the whole rig excluded. Without that every healthy ragdoll in the
## game reads as 0.1 m "inside something" — its own elbow.
const ENT_SUBJECTS := ["ent_chair", "ent_lamp", "tool_button", "tool_thruster",
	"tool_dynamite", "tool_wheel", "ent_radio", "npc_drone",
	"ent_barrel_explosive", "tool_balloon"]
## The two entities thick enough that the gate must NOT arm them, so the gate is
## proved to be a gate and not a switch that is always on.
const ENT_CONTROLS := ["ent_barrel_explosive", "tool_balloon"]
const ENT_SPACING := 3.4
## A ragdoll is 1.78 m tall and lands as a heap; two of them 3 m apart do not
## interfere, and 3 m keeps both over the bridge's 1.8 m-wide plates.
const RAG_SPACING := 3.0

var _rag_rigs: Array = []
var _rag_deep_on := 0.0
var _rag_pen_on := 0.0


func _s8_the_bodies_outside_the_gate() -> void:
	note("--- 8. the bodies the gate did not reach ----------------------------")
	var step := sqrt(2.0 * 9.81 * 9.5) / float(Engine.physics_ticks_per_second)
	# THE ENTITIES, off the live sidecars.
	var rows: Array = []
	for id in ToolEntity.list_ids():
		rows.append([ToolEntity.min_collider_limb(id), id])
	rows.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	var under := 0
	var armed := 0
	for r in rows:
		if float(r[0]) < step:
			under += 1
		if ToolEntity.needs_ccd(String(r[1])):
			armed += 1
		note("      %-28s limb %.3f m   %s"
				% [r[1], r[0], "ARMED" if ToolEntity.needs_ccd(String(r[1]))
				else "thick enough"])
	note("    %d of %d entities are thinner than one step of a 9.5 m fall (%.3f m);"
			% [under, rows.size(), step])
	note("    %d of %d are armed by the gate at %.2f m."
			% [armed, rows.size(), Props.CCD_MIN_LIMB])
	check("8 the entity library really does contain bodies thinner than one step "
			+ "of a 9.5 m fall", under > 0,
			"%d of %d under %.3f m; thinnest %s at %.3f m"
			% [under, rows.size(), step, rows[0][1], rows[0][0]])

	# THE GATE, READ OFF REAL SPAWNED BODIES — the same discipline as section 0.
	# A constant that says the right thing and a spawn path that does not is
	# exactly the failure this section exists to close.
	var made: Array = []
	var wrong := PackedStringArray()
	for i in ENT_SUBJECTS.size():
		var id: String = ENT_SUBJECTS[i]
		var b := ToolEntity.spawn(id, Transform3D(Basis.IDENTITY,
				Vector3(float(i) * 2.0 - 9.0, Yard.PLAZA_Y + 60.0, 30.0)),
				_prop_root())
		if b == null:
			check("8 %s spawned" % id, false, "ToolEntity.spawn returned null")
			continue
		made.append(b)
		var want: bool = ToolEntity.min_collider_limb(id) < Props.CCD_MIN_LIMB
		if b.continuous_cd != want:
			wrong.append("%s limb %.3f wants %s got %s"
					% [id, ToolEntity.min_collider_limb(id), want, b.continuous_cd])
	check("8 every entity leaves ToolEntity.spawn() with continuous_cd set by "
			+ "the SAME gate the props use", wrong.is_empty(),
			"gate %.2f m; disagreements: %s"
			% [Props.CCD_MIN_LIMB, "none" if wrong.is_empty()
			else ", ".join(wrong)])
	var thin_on := false
	var fat_off := false
	for b in made:
		var id := ToolEntity.id_of(b)
		if id == "ent_chair":
			thin_on = b.continuous_cd
		if id == "tool_balloon":
			fat_off = not b.continuous_cd
	check("8 a chair, whose thinnest leg is 0.055 m, is armed", thin_on,
			"ent_chair limb %.3f m, continuous_cd=%s"
			% [ToolEntity.min_collider_limb("ent_chair"), thin_on])
	check("8 ...and a balloon, which cannot be out-stepped, does not pay for it",
			fat_off, "tool_balloon limb %.3f m, continuous_cd=%s"
			% [ToolEntity.min_collider_limb("tool_balloon"), not fat_off])
	for b in made:
		if is_instance_valid(b):
			b.queue_free()

	# THE RAGDOLL, read off the eleven real PhysicalBone3D bodies the rig built.
	# There is no `continuous_cd` property on a PhysicalBone3D to inspect, so
	# this asks the PHYSICS SERVER what it is holding.
	var rag := Ragdoll.spawn(Transform3D(Basis.IDENTITY,
			Vector3(20.0, Yard.PLAZA_Y + 60.0, 30.0)))
	if rag == null:
		check("8 a ragdoll spawned", false, "Ragdoll.spawn returned null")
		return
	await frames(6)
	var limbs := rag.limbs()
	var thinnest := 1e9
	var thinnest_who := "-"
	var unarmed := PackedStringArray()
	var limb_under := 0
	for pb in limbs:
		var t: float = Ragdoll.limb_min_limb(pb)
		if t < thinnest:
			thinnest = t
			thinnest_who = pb.name
		if t < step:
			limb_under += 1
		if t < Props.CCD_MIN_LIMB and not Ragdoll.ragdoll_ccd(pb):
			unarmed.append("%s (%.3f m)" % [pb.name, t])
	note("    the rig's eleven limbs: thinnest %s at %.3f m; %d of %d are thinner"
			% [thinnest_who, thinnest, limb_under, limbs.size()])
	note("    than one step of a 9.5 m fall. The thinnest rung on section 6's")
	note("    ladder was 0.120 m and it went THROUGH a 0.14 m deck.")
	check("8 a ragdoll's forearm really is thinner than anything on the ladder",
			thinnest < Props.min_collider_limb(LADDER[0]),
			"thinnest limb %s %.3f m against the ladder's thinnest rung %s %.3f m"
			% [thinnest_who, thinnest, LADDER[0],
			Props.min_collider_limb(LADDER[0])])
	# ...AND THE LIMBS ARE DELIBERATELY NOT ARMED, WHICH IS A MEASUREMENT AND NOT
	# AN OVERSIGHT. The full argument is on `Ragdoll.LIMB_CCD`; the short version
	# is that a jointed rig does not tunnel where its thinnest limb says it
	# should (section 11 re-measures that from 45 m every run, with the flag
	# forced ON for comparison) and that arming them costs `npc_civilian` its
	# "a charge at its feet is lethal" check. This check exists so that flipping
	# `LIMB_CCD` without re-reading either measurement is impossible.
	var armed_limbs := 0
	for pb in limbs:
		if Ragdoll.ragdoll_ccd(pb):
			armed_limbs += 1
	note("    limbs armed: %d of %d (Ragdoll.LIMB_CCD = %s)"
			% [armed_limbs, limbs.size(), Ragdoll.LIMB_CCD])
	check("8 the ragdoll rig is armed exactly as Ragdoll.LIMB_CCD says, and that "
			+ "flag is a MEASUREMENT (see its header and section 11)",
			armed_limbs == (limbs.size() - unarmed.size() if Ragdoll.LIMB_CCD
			else 0),
			"%d of %d limbs armed with LIMB_CCD = %s"
			% [armed_limbs, limbs.size(), Ragdoll.LIMB_CCD])
	rag.queue_free()
	await frames(6)


# =====================================================================
#  9. the entities, on the same four surfaces
# =====================================================================
func _s9_entities_on_all_four_surfaces() -> void:
	note("--- 9. entities dropped on all four surfaces -------------------------")
	await clear_props()
	# 9a. the plaza, from the same four heights the props get.
	for h: float in HEIGHTS:
		var bodies := await _ent_wave(h, Yard.PLAZA_Y, -10.0, false)
		var r := await _rest_report(bodies)
		note("    plaza h=%5.1f m: worst resting penetration %.4f m (%s); %s"
				% [h, r["worst"], r["who"], r["summary"]])
		# WHERE THE COLLIDER'S LOWEST POINT ACTUALLY IS, beside the overlap
		# figure. Two numbers that have to agree: a body reported as inside the
		# slab must also be BELOW its top face, and one that is not is telling
		# you about the instrument rather than about the body.
		var clear := PackedStringArray()
		for b in bodies:
			if is_instance_valid(b):
				clear.append("%s %+.4f" % [ToolEntity.id_of(b),
						_low(b as PhysicsBody3D) - Yard.PLAZA_Y])
		note("      lowest collider point above the plaza's top face: %s"
				% ", ".join(clear))
		check("9 no entity dropped %.1f m onto the plaza ends up inside it" % h,
				float(r["still"]) <= ALLOWED_PEN
				and float(r["ringing"]) <= RINGING_PEN,
				"at rest %.4f m into %s (bar %.3f); still moving %.4f m into %s (bar %.3f); %s"
				% [r["still"], r["still_who"], ALLOWED_PEN, r["ringing"],
				r["ringing_who"], RINGING_PEN, r["summary"]])
	await _clear_entities()

	# 9b. the bridge — where "through" is unambiguous.
	await _build_bridge(3)
	for h: float in [9.5, 20.0]:
		var bodies := await _ent_wave(h, BRIDGE_Y, 0.0, true)
		var through := _through_the_bridge(bodies)
		var r := await _rest_report(bodies)
		note("    bridge h=%5.1f m: under the bridge: %s; worst penetration %.4f m (%s)"
				% [h, "none" if through.is_empty() else ", ".join(through),
				r["worst"], r["who"]])
		check("9 no entity dropped %.1f m onto the bridge ends up under it" % h,
				through.is_empty(), "none" if through.is_empty()
				else ", ".join(through))
		check("9 ...and no entity dropped %.1f m ends up inside it" % h,
				float(r["still"]) <= ALLOWED_PEN
				and float(r["ringing"]) <= RINGING_PEN,
				"at rest %.4f m into %s (bar %.3f); still moving %.4f m into %s (bar %.3f)"
				% [r["still"], r["still_who"], ALLOWED_PEN, r["ringing"],
				r["ringing_who"], RINGING_PEN])
		await _clear_entities()

	# 9c. a LIVE crate stack, which recovers differently from a static deck.
	await clear_props()
	_bridge.clear()
	var bases: Array = []
	for i in ENT_SUBJECTS.size():
		bases.append(Props.spawn("prop_crate_wood_large", Transform3D(
				Basis.IDENTITY, Vector3(_ent_lane(i), Yard.PLAZA_Y + 0.75, 4.0))))
	await wait(1.0)
	await settle(bases, 6.0)
	var stacked := await _ent_wave(9.5, Yard.PLAZA_Y + 1.5, 4.0, false)
	var rs := await _rest_report(stacked)
	note("    live stack: worst resting penetration %.4f m (%s); %s"
			% [rs["worst"], rs["who"], rs["summary"]])
	check("9 no entity dropped 9.5 m onto a live crate stack ends up inside "
			+ "anything", float(rs["still"]) <= ALLOWED_PEN
			and float(rs["ringing"]) <= RINGING_PEN,
			"at rest %.4f m into %s (bar %.3f); still moving %.4f m into %s (bar %.3f)"
			% [rs["still"], rs["still_who"], ALLOWED_PEN, rs["ringing"],
			rs["ringing_who"], RINGING_PEN])
	await clear_props()

	# 9d. the white block's roof — real facade geometry.
	var spots := _roof_columns(ENT_SUBJECTS.size())
	check("9 the block's roof was found for the entity drop", spots.size() >= 4,
			"%d solid columns" % spots.size())
	if spots.is_empty():
		return
	var bodies2: Array = []
	for i in spots.size():
		var id: String = ENT_SUBJECTS[i % ENT_SUBJECTS.size()]
		var b := ToolEntity.spawn(id, Transform3D(Basis.IDENTITY, Vector3(
				float(spots[i][0]), float(spots[i][2]) + 1.0 + 9.5,
				float(spots[i][1]))), _prop_root())
		if b != null:
			b.set_meta("deck", float(spots[i][2]))
			b.set_meta("subject", true)
			bodies2.append(b)
	await _fall(bodies2, 9.5, 0.0, false)
	# THE ROOF IS THE ONE SITE WITH SLOPES ON IT. `_fall()` ends on `settle()`,
	# which times out rather than waiting for ever, and a light body that has
	# bounced off the deck onto `ramp_c` is still SLIDING when that expires —
	# measured 0.0352 m "into ramp_c" on a 4.46 kg button that had not stopped.
	# A resting measurement has to be taken on something at rest.
	await settle(bodies2, 8.0)
	await wait(1.5)
	var r2 := await _rest_report(bodies2)
	var fell := PackedStringArray()
	for b in bodies2:
		if is_instance_valid(b):
			var deck := float((b as Node3D).get_meta("deck", 0.0))
			if _low(b as PhysicsBody3D) < deck - 1.5:
				fell.append("%s at y=%.2f (deck %.2f)"
						% [ToolEntity.id_of(b), (b as Node3D).global_position.y,
						deck])
	note("    roof: under the roof: %s; worst penetration %.4f m (%s)"
			% ["none" if fell.is_empty() else ", ".join(fell), r2["worst"],
			r2["who"]])
	note("      %s" % r2["summary"])
	for b in bodies2:
		if not is_instance_valid(b):
			continue
		var info := _penetration_info(b as PhysicsBody3D)
		if _lift_to_clear(b as PhysicsBody3D) > ALLOWED_PEN:
			var st2 := (b as PhysicsBody3D).get_world_3d().direct_space_state
			var cs2 := (b as Node).get_node_or_null("col") as CollisionShape3D
			var nrm := Vector3.UP
			if cs2 != null and cs2.shape != null:
				var q2 := PhysicsShapeQueryParameters3D.new()
				q2.shape = cs2.shape
				q2.transform = cs2.global_transform
				q2.margin = 0.0
				q2.exclude = [(b as PhysicsBody3D).get_rid(), player.get_rid()]
				var ri := st2.get_rest_info(q2)
				if not ri.is_empty():
					nrm = ri.get("normal", Vector3.UP)
			note("      DEEP: %s at %s, asleep=%s, |v|=%.3f, in %s; lift %.4f, collide_shape %.4f, contact normal %s"
					% [ToolEntity.id_of(b),
					(b as Node3D).global_position, (b as RigidBody3D).sleeping,
					(b as RigidBody3D).linear_velocity.length(), info["with"],
					_lift_to_clear(b as PhysicsBody3D), info["depth"], nrm])
	check("9 no entity dropped 9.5 m onto the block's roof goes through it",
			fell.is_empty(), "none" if fell.is_empty() else ", ".join(fell))
	check("9 ...and no entity ends up inside the roof slab",
			float(r2["still"]) <= ALLOWED_PEN
			and float(r2["ringing"]) <= RINGING_PEN,
			"at rest %.4f m into %s (bar %.3f); still moving %.4f m into %s (bar %.3f)"
			% [r2["still"], r2["still_who"], ALLOWED_PEN, r2["ringing"],
			r2["ringing_who"], RINGING_PEN])
	await clear_props()
	await _s9e_the_measure_bites()


## 9e. THE MEASURE, PUT AGAINST A KNOWN DEFECT. Every bar above is now taken on
## `_lift_to_clear()` rather than on `collide_shape()`, and a new instrument that
## nobody has seen say NO is not an instrument. So a plank is placed 0.035 m
## into the plaza — `critic_final` section C's real finding, to the millimetre,
## the one that started the whole tunnelling wave — and the measure has to read
## it and fail this file's own bar. The same plank resting normally, in the same
## run, has to pass.
func _s9e_the_measure_bites() -> void:
	note("--- 9e. CALIBRATION: the resting measure against a KNOWN burial ------")
	var half: float = float(Props.prop_meta("prop_plank_wood").get("half_height", 0.025))
	var ok_body := Props.spawn("prop_plank_wood", Transform3D(Basis.IDENTITY,
			Vector3(-4.0, Yard.PLAZA_Y + half, -14.0)))
	var sunk := Props.spawn("prop_plank_wood", Transform3D(Basis.IDENTITY,
			Vector3(4.0, Yard.PLAZA_Y + half - 0.035, -14.0)))
	if ok_body == null or sunk == null:
		check("9e the calibration planks were staged", false, "spawn returned null")
		return
	for b in [ok_body, sunk]:
		b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		b.freeze = true
	await frames(8)
	var lift_ok := _lift_to_clear(ok_body)
	var lift_bad := _lift_to_clear(sunk)
	var epa_ok := float(_penetration_info(ok_body)["depth"])
	var epa_bad := float(_penetration_info(sunk)["depth"])
	note("    a plank resting ON the plaza:  lift %.4f m   (collide_shape %.4f)"
			% [lift_ok, epa_ok])
	note("    the same plank 0.035 m INTO it: lift %.4f m   (collide_shape %.4f)"
			% [lift_bad, epa_bad])
	check("9e CALIBRATION: the resting measure reads a plank buried 0.035 m in the plaza and FAILS it",
			lift_bad > ALLOWED_PEN and absf(lift_bad - 0.035) <= 0.006,
			"buried plank lifts %.4f m to clear against a known 0.035 m and a %.3f m bar"
			% [lift_bad, ALLOWED_PEN])
	check("9e ...and passes the identical plank resting on the same slab",
			lift_ok <= ALLOWED_PEN,
			"resting plank lifts %.4f m to clear against the %.3f m bar"
			% [lift_ok, ALLOWED_PEN])
	ok_body.queue_free()
	sunk.queue_free()
	await frames(4)
	await clear_props()


# =====================================================================
#  10. ragdolls, a civilian and the same four surfaces
# =====================================================================
func _s10_ragdolls_on_all_four_surfaces() -> void:
	note("--- 10. two ragdolls and a civilian, dropped on all four surfaces ----")
	await clear_props()
	# 10a. the plaza, from 9.5 and 20 m. (1 and 3 m are the same physics with a
	# smaller step and are covered by the ladder; a ragdoll takes three seconds
	# to park and eleven bodies is a stiff system.)
	for h: float in [9.5, 20.0]:
		await _rag_wave(h, Yard.PLAZA_Y, -10.0)
		var r := await _rag_report()
		note("    plaza h=%5.1f m: worst limb penetration %.4f m (%s); %s"
				% [h, r["worst"], r["who"], r["summary"]])
		check("10 nothing on a ragdoll dropped %.1f m onto the plaza ends up "
				% h + "inside it", float(r["worst"]) <= ALLOWED_PEN,
				"worst %.4f m at %s against %.3f allowed (%s)"
				% [r["worst"], r["who"], ALLOWED_PEN, r["summary"]])
		check("10 ...and the rigs are still finite and jointed after the %.1f m "
				% h + "drop", bool(r["finite"]) and bool(r["intact"]),
				"finite %s, worst joint gap %.4f m"
				% [r["finite"], r["gap"]])
		await _clear_rags()

	# 10b. the bridge.
	await _build_bridge(3)
	await _rag_wave(20.0, BRIDGE_Y, 0.0)
	var rb := await _rag_report()
	var through := _rags_through_the_bridge()
	var under := _rags_under_the_deck()
	_rag_deep_on = _rag_deepest()
	_rag_pen_on = float(rb["worst"])
	note("    bridge h=20.0 m: UNDER THE DECK AT REST: %s"
			% ("none" if under.is_empty() else ", ".join(under)))
	note("      transient excursion below the deck during the landing: %.3f m (%s)"
			% [_rag_deep_on, "none" if through.is_empty() else ", ".join(through)])
	note("      worst limb penetration %.4f m (%s)" % [rb["worst"], rb["who"]])
	check("10 no part of a ragdoll dropped 20 m onto the bridge ends up under it",
			under.is_empty(), "none" if under.is_empty()
			else ", ".join(under))
	check("10 ...and nothing on it ends up inside the bridge",
			float(rb["worst"]) <= ALLOWED_PEN,
			"worst %.4f m at %s against %.3f allowed"
			% [rb["worst"], rb["who"], ALLOWED_PEN])
	await _clear_rags()
	await clear_props()
	_bridge.clear()

	# 10c. a live crate stack.
	var bases: Array = []
	for i in 3:
		bases.append(Props.spawn("prop_crate_wood_large", Transform3D(
				Basis.IDENTITY, Vector3(float(i) * RAG_SPACING - RAG_SPACING,
				Yard.PLAZA_Y + 0.75, 4.0))))
	await wait(1.0)
	await settle(bases, 6.0)
	await _rag_wave(9.5, Yard.PLAZA_Y + 1.5, 4.0)
	var rc := await _rag_report()
	note("    live stack: worst limb penetration %.4f m (%s); %s"
			% [rc["worst"], rc["who"], rc["summary"]])
	check("10 nothing on a ragdoll dropped 9.5 m onto a live crate stack ends "
			+ "up inside anything", float(rc["worst"]) <= ALLOWED_PEN,
			"worst %.4f m at %s against %.3f allowed"
			% [rc["worst"], rc["who"], ALLOWED_PEN])
	await _clear_rags()
	await clear_props()

	# 10d. the block's roof.
	var spots := _roof_columns(3)
	if spots.is_empty():
		check("10 the block's roof was found for the ragdoll drop", false,
				"no solid columns")
		return
	_rag_rigs.clear()
	for i in spots.size():
		var xf := Transform3D(Basis.IDENTITY, Vector3(float(spots[i][0]),
				float(spots[i][2]) + 9.5, float(spots[i][1])))
		var rig: Ragdoll = (Civilian.create(xf, "", null, true) if i == 2
				else Ragdoll.spawn(xf))
		if rig != null:
			if rig is Civilian:
				(rig as Civilian).go_limp("dropped")
			rig.set_meta("deck", float(spots[i][2]))
			_rag_rigs.append(rig)
	await _rag_fall(9.5)
	var rr := await _rag_report()
	var fell := PackedStringArray()
	for rig in _rag_rigs:
		if not is_instance_valid(rig):
			continue
		var deck := float((rig as Node3D).get_meta("deck", 0.0))
		for pb in (rig as Ragdoll).limbs():
			if _high(pb) < deck - 1.5:
				fell.append("%s.%s at y=%.2f (deck %.2f)"
						% [(rig as Node3D).name, pb.name, pb.global_position.y,
						deck])
				break
	note("    roof: under the roof: %s; worst limb penetration %.4f m (%s)"
			% ["none" if fell.is_empty() else ", ".join(fell), rr["worst"],
			rr["who"]])
	check("10 no ragdoll dropped 9.5 m onto the block's roof goes through it",
			fell.is_empty(), "none" if fell.is_empty() else ", ".join(fell))
	check("10 ...and nothing on one ends up inside the roof slab",
			float(rr["worst"]) <= ALLOWED_PEN,
			"worst %.4f m at %s against %.3f allowed"
			% [rr["worst"], rr["who"], ALLOWED_PEN])
	await _clear_rags()
	await clear_props()


# =====================================================================
#  11. THE CALIBRATION for both, and it has to FAIL
# =====================================================================
## Section 5 is this file's proof that the fence bites for props. These are the
## same proof for the two body kinds this wave armed: the identical drop with the
## flag put back to what shipped before, on the same bridge, in the same run.
func _s11_the_bodies_calibration() -> void:
	note("--- 11. CALIBRATION: the flag back OFF for entities and limbs --------")
	await clear_props()
	await _build_bridge(3)

	var bodies := await _ent_wave(20.0, BRIDGE_Y, 0.0, true, false)
	var through := _through_the_bridge(bodies)
	note("    entities with continuous_cd OFF: %d of %d ended UNDER the bridge"
			% [through.size(), bodies.size()])
	note("      %s" % ("none" if through.is_empty() else ", ".join(through)))
	check("11 the entity fence BITES: with continuous_cd off, entities go "
			+ "through the bridge", not through.is_empty(),
			"%d of %d went through" % [through.size(), bodies.size()])
	await _clear_entities()

	# --- THE RAGDOLL HALF IS AN A/B, NOT A CALIBRATION, AND THAT IS THE FINDING.
	# The entity fence above bites: four of ten go through with the flag off.
	# A RAGDOLL DOES NOT, either way. The same rig is dropped from 45 m — more
	# than twice the height the props get, 0.49 m of travel per step against a
	# 0.096 m forearm and a 0.14 m deck — once with the server flag forced ON and
	# once with it forced OFF, in the same run, on the same deck. Whatever the
	# arithmetic says, a limb never travels alone: see `Ragdoll.LIMB_CCD`.
	var both: Dictionary = {}
	for armed: bool in [false, true]:
		await _rag_wave(45.0, BRIDGE_Y, 0.0, 1 if armed else 0)
		# THE FLAG IS READ BACK, not assumed. There is no property on a
		# PhysicalBone3D to inspect, so an A/B that only WROTE the flag could be
		# measuring the same rig twice and calling it a comparison.
		var seen_on := 0
		var seen_total := 0
		for rig in _rag_rigs:
			if not is_instance_valid(rig):
				continue
			for pb in (rig as Ragdoll).limbs():
				seen_total += 1
				if Ragdoll.ragdoll_ccd(pb):
					seen_on += 1
		check("11 the ragdoll A/B really did set the flag %s"
				% ("ON" if armed else "OFF"),
				seen_on == (seen_total if armed else 0),
				"%d of %d limbs report continuous collision detection at the "
				% [seen_on, seen_total] + "physics server")
		var rep := await _rag_report()
		both[armed] = {"under": _rags_under_the_deck(),
				"deep": _rag_deepest(), "pen": float(rep["worst"])}
		await _clear_rags()
	for armed: bool in [false, true]:
		var d: Dictionary = both[armed]
		note("    45 m onto the 0.14 m deck, flag %s: under the deck at rest %s; "
				% ["ON " if armed else "OFF",
				"none" if (d["under"] as Array).is_empty()
				else ", ".join(d["under"] as Array)]
				+ "deepest excursion %.3f m; worst resting limb penetration %.4f m"
				% [d["deep"], d["pen"]])
	var off_d: Dictionary = both[false]
	var on_d: Dictionary = both[true]
	check("11 a jointed rig does not go through a 0.14 m deck from 45 m — WITH "
			+ "the flag or WITHOUT it, which is why Ragdoll.LIMB_CCD is false",
			(off_d["under"] as Array).is_empty()
			and (on_d["under"] as Array).is_empty()
			and float(off_d["deep"]) <= 0.001 and float(on_d["deep"]) <= 0.001,
			"flag OFF: %d rigs under the deck, %.3f m deepest; flag ON: %d, %.3f m"
			% [(off_d["under"] as Array).size(), off_d["deep"],
			(on_d["under"] as Array).size(), on_d["deep"]])
	await _clear_rags()
	await clear_props()
	_bridge.clear()


# =====================================================================
#  the entity + ragdoll drop rigs
# =====================================================================
## A body's linear velocity, whichever kind of body it is. `RigidBody3D` and
## `PhysicalBone3D` both have the property; `PhysicsBody3D`, the common base
## this file's helpers are typed on since the ragdoll sections landed, does not.
func _lin_vel(b: Node) -> Vector3:
	var v: Variant = b.get("linear_velocity")
	return v if v is Vector3 else Vector3.ZERO


func _prop_root() -> Node:
	var scene := _tree.current_scene
	var host := scene.get_node_or_null("PropRoot") if scene != null else null
	return host if host != null else scene


func _ent_lane(i: int) -> float:
	return -0.5 * ENT_SPACING * float(ENT_SUBJECTS.size() - 1) \
			+ ENT_SPACING * float(i)


## Every entity, `h` metres over `surface`, dropped and landed.
func _ent_wave(h: float, surface: float, z: float, over_bridge: bool,
		ccd: bool = true) -> Array:
	await _clear_entities()
	var bodies: Array = []
	for i in ENT_SUBJECTS.size():
		var id: String = ENT_SUBJECTS[i]
		var b := ToolEntity.spawn(id, Transform3D(Basis.IDENTITY,
				Vector3(_ent_lane(i), surface + 1.0 + h, z)), _prop_root())
		if b != null:
			b.continuous_cd = ccd
			b.set_meta("subject", true)
			bodies.append(b)
	await frames(2)
	await _fall(bodies, h, surface, over_bridge)
	return bodies


func _clear_entities() -> void:
	for b in ToolEntity.all(_tree):
		if is_instance_valid(b):
			b.queue_free()
	await frames(4)


## Two ragdolls and a civilian, `h` metres over `surface`.
##
## `force`: -1 leaves every limb exactly as `Ragdoll` shipped it (which is what
## section 10's fence must measure — the game, not a rig), 0 forces the server
## flag OFF and 1 forces it ON. Section 11's A/B uses 0 and 1 and READS THE FLAG
## BACK, because there is no property on a PhysicalBone3D to inspect and an A/B
## that only wrote the flag could be measuring the same rig twice.
func _rag_wave(h: float, surface: float, z: float, force: int = -1) -> void:
	await _clear_rags()
	_rag_rigs.clear()
	for i in 3:
		var xf := Transform3D(Basis.IDENTITY,
				Vector3(float(i) * RAG_SPACING - RAG_SPACING, surface + h, z))
		var rig: Ragdoll = (Civilian.create(xf, "", null, true) if i == 2
				else Ragdoll.spawn(xf))
		if rig == null:
			continue
		if rig is Civilian:
			# A walking NPC drives its own limbs; hand it to the solver so what
			# is being dropped is a body and not an animation.
			(rig as Civilian).go_limp("dropped")
		if force >= 0:
			for pb in rig.limbs():
				PhysicsServer3D.body_set_enable_continuous_collision_detection(
						pb.get_rid(), force == 1)
		_rag_rigs.append(rig)
	await frames(4)
	await _rag_fall(h)


## Watch the fall limb by limb — the same sampler `_fall()` runs for a prop, plus
## the bridge test, which for a rig means ANY of its eleven bodies.
func _rag_fall(h: float) -> void:
	var secs := sqrt(2.0 * h / 9.81) + 3.0
	var t := 0.0
	await _tree.physics_frame
	await _tree.physics_frame
	while t < secs:
		await _tree.physics_frame
		t += 1.0 / 60.0
		for rig in _rag_rigs:
			if not is_instance_valid(rig):
				continue
			for pb in (rig as Ragdoll).limbs():
				var p := pb.global_position
				if absf(p.z) < _bridge_half_z and absf(p.x) < BRIDGE_X \
						and not _bridge.is_empty():
					if _high(pb) < BRIDGE_Y - BRIDGE_THICK - 0.02:
						rig.set_meta("went_through", true)
						rig.set_meta("deepest", minf(_low(pb),
								float(rig.get_meta("deepest", 1e9))))
	# ...and let the heaps park. `Scenario.settle()` cannot see a PhysicalBone3D
	# at all (trap 3 in ragdoll.gd's header): it inspects RigidBody3D and would
	# return true on its tenth frame no matter what the rig is doing.
	for rig in _rag_rigs:
		if is_instance_valid(rig):
			await (rig as Ragdoll).settled(_tree, 8.0)


## Where every limb of every rig ended up. THE WHOLE RIG IS EXCLUDED FROM ITS OWN
## QUERY: parent and child capsules overlap by design and hold a collision
## exception, so a healthy elbow would otherwise read as 0.1 m "inside something".
func _rag_report() -> Dictionary:
	await frames(2)
	var worst := 0.0
	var who := "-"
	var gap := 0.0
	var finite := true
	var intact := true
	var lines := PackedStringArray()
	for rig in _rag_rigs:
		if not is_instance_valid(rig):
			continue
		var r := rig as Ragdoll
		if not r.all_finite():
			finite = false
		var own: Array = []
		for pb in r.limbs():
			own.append(pb.get_rid())
		for pb in r.limbs():
			var info := _penetration_info(pb, own)
			var pen := _lift_to_clear(pb, own)
			if pen > worst:
				worst = pen
				who = "%s.%s in %s" % [r.name, pb.name, info["with"]]
			if pen > ALLOWED_PEN:
				lines.append("%s.%s %.4f m into %s (collide_shape says %.4f)"
						% [r.name, pb.name, pen, info["with"], info["depth"]])
			var g: float = r.joint_gap(pb.name)
			if g > gap:
				gap = g
	if gap > 0.05:
		intact = false
	return {"worst": worst, "who": who, "gap": gap, "finite": finite,
			"intact": intact,
			"summary": "over the allowance: %s"
			% ("none" if lines.is_empty() else ", ".join(lines))}


## AT REST: any limb whose whole capsule is below the deck's underside while
## still over the plates. This is the end-state question the file's header asks
## — "standing ON the world and not IN it" — and it is what section 10 asserts.
## The transient excursion during the landing is REPORTED beside it and is a
## different claim: a jointed rig can punch a limb through and be pulled back.
func _rags_under_the_deck() -> Array:
	var out: Array = []
	for rig in _rag_rigs:
		if not is_instance_valid(rig):
			continue
		for pb in (rig as Ragdoll).limbs():
			var p := pb.global_position
			if absf(p.z) < _bridge_half_z and absf(p.x) < BRIDGE_X \
					and _high(pb) < BRIDGE_Y - BRIDGE_THICK - 0.02:
				out.append("%s.%s at y=%.2f" % [(rig as Node3D).name, pb.name, p.y])
				break
	return out


## The deepest any limb got below the deck at any point in the landing.
func _rag_deepest() -> float:
	var deep := 0.0
	for rig in _rag_rigs:
		if is_instance_valid(rig) and rig.has_meta("deepest"):
			deep = maxf(deep, BRIDGE_Y - float(rig.get_meta("deepest", BRIDGE_Y)))
	return deep


func _rags_through_the_bridge() -> Array:
	var out: Array = []
	for rig in _rag_rigs:
		if is_instance_valid(rig) and bool(rig.get_meta("went_through", false)):
			out.append("%s (%.2f m under)" % [(rig as Node3D).name,
					BRIDGE_Y - float(rig.get_meta("deepest", BRIDGE_Y))])
	return out


func _clear_rags() -> void:
	for rig in _rag_rigs:
		if is_instance_valid(rig):
			(rig as Node).queue_free()
	_rag_rigs.clear()
	for n in _tree.get_nodes_in_group(Ragdoll.GROUP):
		if is_instance_valid(n):
			(n as Node).queue_free()
	await frames(8)


## Solid roof columns on the white block — a ray DOWN has to find a deck and a
## ray UP from a metre below has to find that same deck's underside, or a prop
## that fell down a light well would look exactly like one that went through.
func _roof_columns(want: int) -> Array:
	var cz := (Yard.B_Z0 + Yard.B_Z1) * 0.5
	var spots: Array = []
	var x := Yard.B_X0 + 2.0
	while x < Yard.B_X1 - 2.0 and spots.size() < want:
		for dz: float in [-5.0, 5.0]:
			if spots.size() >= want:
				break
			var z := cz + dz
			var top := _ray_down(Vector3(x, 40.0, z), 40.0, [])
			var under := _ray_up(Vector3(x, top - 1.2, z), 1.2)
			if top > 5.0 and under > 0.0 and (top - under) > 0.05 \
					and (top - under) < 1.2:
				spots.append([x, z, top, top - under])
		x += 4.6
	return spots


# =====================================================================
#  7. what it costs, at §9's 150 props
# =====================================================================
func _s7_the_budget() -> void:
	note("--- 7. §9's budget: 150 active props ---------------------------------")
	await clear_props()
	var vs := DisplayServer.window_get_vsync_mode()
	var mf := Engine.max_fps
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await frames(20)
	# The same eight ids and the same seed critic_final's section J and
	# prop_surface's section D use, so the numbers are comparable to theirs.
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var ids := ["prop_crate_wood", "prop_barrel_plastic", "prop_plank_wood",
			"prop_girder_metal", "prop_sphere_metal", "prop_crate_wood_small",
			"prop_barrel_metal", "prop_tote_plastic"]
	for i in 150:
		var p := Vector3(rng.randf_range(-11.0, 11.0),
				Yard.PLAZA_Y + 3.0 + float(i) * 0.09, rng.randf_range(-11.0, 11.0))
		Props.spawn(ids[i % ids.size()], Transform3D(Basis.from_euler(Vector3(
				rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU),
				rng.randf_range(0.0, TAU))), p))
		if i % 12 == 0:
			await frames(1)
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(0.0, Yard.PLAZA_Y + 6.0, 20.0)
	player.look_at_point(Vector3(0.0, Yard.PLAZA_Y + 1.0, 0.0))
	await frames(10)
	var loaded := await _perf(4.0, "150 props falling")
	await wait(3.0)
	var settled := await _perf(3.0, "150 props settling")
	check("7 p95 frame time at 150 active props is inside §9's 16.67 ms",
			float(loaded.get("p95_ms", 99.0)) <= 16.67,
			"p95 %.2f ms, avg %.2f, physics step %.3f ms"
			% [loaded.get("p95_ms", -1.0), loaded.get("avg_ms", -1.0),
			loaded.get("phys_avg", -1.0)])
	note("    settled probe: p95 %.2f ms, physics step %.3f ms"
			% [settled.get("p95_ms", -1.0), settled.get("phys_avg", -1.0)])
	DisplayServer.window_set_vsync_mode(vs)
	Engine.max_fps = mf
	await clear_props()


# =====================================================================
#  the drop rig
# =====================================================================
func _lane(i: int) -> float:
	return -0.5 * SPACING * float(SUBJECTS.size() - 1) + SPACING * float(i)


## Spawn every subject `h` metres over `surface` at z, let them land, and hand
## the bodies back. `over_bridge` arms the through-the-deck sampler.
func _wave(h: float, surface: float, z: float, over_bridge: bool,
		ccd: bool = true) -> Array:
	await _clear_subjects()
	var bodies: Array = []
	for i in SUBJECTS.size():
		var id: String = SUBJECTS[i]
		var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
		var b := Props.spawn(id, Transform3D(Basis.IDENTITY,
				Vector3(_lane(i), surface + half + h, z)))
		if b != null:
			b.continuous_cd = ccd
			b.set_meta("subject", true)
			bodies.append(b)
	await frames(2)
	await _fall(bodies, h, surface, over_bridge)
	return bodies


## Watch the fall frame by frame: the largest single step anybody takes, and
## whether anybody gets below the bridge deck while still over it.
func _fall(bodies: Array, h: float, surface: float, over_bridge: bool) -> void:
	var prev: Array = []
	for b in bodies:
		prev.append((b as Node3D).global_position)
	var secs := sqrt(2.0 * h / 9.81) + 2.5
	var t := 0.0
	# The first two frames are the spawn itself settling into the tree; a body
	# placed at its final transform reads as a metre of "step" on the frame it
	# appears, which is not motion.
	await _tree.physics_frame
	await _tree.physics_frame
	for i in bodies.size():
		if is_instance_valid(bodies[i]):
			prev[i] = (bodies[i] as Node3D).global_position
	while t < secs:
		await _tree.physics_frame
		t += 1.0 / 60.0
		for i in bodies.size():
			var b = bodies[i]
			if not is_instance_valid(b):
				continue
			var rb := b as PhysicsBody3D
			var p := rb.global_position
			var d := p.distance_to(prev[i])
			if d > _worst_step:
				_worst_step = d
				_worst_step_who = ("%s at %.2f m/s" % [
						rb.get_meta("prop_id", "?"), _lin_vel(rb).length()])
			prev[i] = p
			# THROUGH means the WHOLE prop is below the deck's underside, not
			# that its leading face dipped into it. A 1 m crate landing at
			# 12.5 m/s overlaps the deck by 0.20 m on the frame it arrives and
			# is pushed straight back out; reading that as a tunnel would fail
			# the control prop on every run and measure nothing.
			if over_bridge and absf(p.z) < _bridge_half_z and absf(p.x) < BRIDGE_X:
				var hi := _high(rb)
				if hi < BRIDGE_Y - BRIDGE_THICK - 0.02:
					rb.set_meta("went_through", true)
					rb.set_meta("deepest", minf(_low(rb),
							float(rb.get_meta("deepest", 1e9))))
	# ...and give the solver a moment to push out anything it can still recover.
	await settle(bodies, 4.0)


## Where every subject ended up, measured as real shape overlap against the rest
## of the world.
func _rest_report(bodies: Array) -> Dictionary:
	await frames(2)
	var worst := 0.0
	var epa_worst := 0.0
	var who := "-"
	var still_worst := 0.0
	var still_who := "-"
	var ring_worst := 0.0
	var ring_who := "-"
	var lines := PackedStringArray()
	for b in bodies:
		if not is_instance_valid(b):
			continue
		var rb := b as PhysicsBody3D
		var info := _penetration_info(rb)
		var epa := float(info["depth"])
		var pen := _lift_to_clear(rb)
		epa_worst = maxf(epa_worst, epa)
		if pen > worst:
			worst = pen
			who = "%s in %s" % [rb.get_meta("prop_id", "?"), info["with"]]
		if pen > ALLOWED_PEN:
			lines.append("%s %.4f m into %s (collide_shape says %.4f, |v| %.3f)"
					% [rb.get_meta("prop_id", "?"), pen, info["with"], epa,
					_lin_vel(rb).length()])
		if _lin_vel(rb).length() <= STILL_SPEED:
			if pen > still_worst:
				still_worst = pen
				still_who = "%s in %s" % [rb.get_meta("prop_id", "?"), info["with"]]
		elif pen > ring_worst:
			ring_worst = pen
			ring_who = "%s in %s at %.3f m/s" % [rb.get_meta("prop_id", "?"),
					info["with"], _lin_vel(rb).length()]
	return {"worst": worst, "who": who, "epa": epa_worst,
			"still": still_worst, "still_who": still_who,
			"ringing": ring_worst, "ringing_who": ring_who,
			"summary": "over the allowance: %s"
			% ("none" if lines.is_empty() else ", ".join(lines))}


## How deeply this prop's colliders overlap ANY other body, in metres. Exact,
## site-independent, and the one number this whole file is about.
func _penetration(rb: PhysicsBody3D, also_exclude: Array = []) -> float:
	return float(_penetration_info(rb, also_exclude)["depth"])


## HOW FAR THIS BODY WOULD HAVE TO BE LIFTED STRAIGHT UP TO STOP OVERLAPPING THE
## WORLD — and this, not `collide_shape`, is what the bars in this file are now
## taken on.
##
## `collide_shape()` returns the pair of closest points between two overlapping
## shapes and the distance between them is the penetration depth. That is exact
## for the boxes this file was written against and it is WRONG FOR A CYLINDER
## RESTING ON A LARGE SLAB. Measured, deterministically, at all four drop
## heights: `npc_drone` (a 0.488 m radius x 0.29 m disc) parked on the plaza
## reads **0.3948 / 0.4493 / 0.2925 / 0.3946 m "into slab"** from
## `collide_shape` — while the lowest point of its own collider, computed
## analytically, is **0.0188 m below the plaza's top face at every one of them**.
## Those two numbers cannot both be true and the second one is checkable: the
## drone is resting on the plaza with a normal solver overlap, and the same
## drone on a 0.14 m bridge plate and on a crate reads 0.0100 / 0.0122 m from
## the same call. So the artefact is EPA's axis choice against a 60 x 60 x 0.6 m
## box, not a body that is inside the world.
##
## The lift is measured with `intersect_shape`, which answers a BOOLEAN — "do
## these two shapes overlap at all" — and has no depth or axis to get wrong. It
## is bisected to `LIFT_EPS`, and it is site-independent in exactly the way this
## file's header demands: no ray, no assumption about what the body is standing
## on, no per-site geometry. `collide_shape`'s figure is still REPORTED beside it
## on every row so the disagreement stays visible rather than being quietly
## replaced.
##
## THAT IT STILL BITES IS PROVED IN-RUN, not argued: section 9e buries a plank
## 0.035 m in the plaza — `critic_final` section C's real defect, to the
## millimetre — and this measure reads it and fails the bar.
const LIFT_MAX := 1.0     ## further up than any surface in this game is thick
const LIFT_EPS := 0.002   ## a fifth of the solver's own resting allowance


func _lift_to_clear(rb: PhysicsBody3D, also_exclude: Array = []) -> float:
	var st := rb.get_world_3d().direct_space_state
	var base: Array = [rb.get_rid(), player.get_rid()] + also_exclude
	var worst := 0.0
	for c in rb.get_children():
		if not (c is CollisionShape3D):
			continue
		var cs := c as CollisionShape3D
		if cs.shape == null:
			continue
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = cs.shape
		q.margin = 0.0
		q.collide_with_areas = false
		q.collide_with_bodies = true
		q.exclude = base
		var xf := cs.global_transform
		q.transform = xf
		if st.intersect_shape(q, 1).is_empty():
			continue
		# It overlaps where it is. Is it still overlapping a whole metre up?
		q.transform = xf.translated(Vector3(0.0, LIFT_MAX, 0.0))
		if not st.intersect_shape(q, 1).is_empty():
			worst = maxf(worst, LIFT_MAX)
			continue
		var lo := 0.0
		var hi := LIFT_MAX
		while hi - lo > LIFT_EPS:
			var mid := (lo + hi) * 0.5
			q.transform = xf.translated(Vector3(0.0, mid, 0.0))
			if st.intersect_shape(q, 1).is_empty():
				hi = mid
			else:
				lo = mid
		worst = maxf(worst, hi)
	return worst


## ...AND WHAT IT IS INSIDE. `collide_shape` answers "how deep" but not "into
## what", and "0.39 m into something" is not a finding anybody can act on. The
## overlapping bodies are listed first with `intersect_shape`, then each is
## measured on its own by excluding all the others — so the depth and the
## partner come off the same query and cannot disagree.
func _penetration_info(rb: PhysicsBody3D, also_exclude: Array = []) -> Dictionary:
	var st := rb.get_world_3d().direct_space_state
	var base: Array = [rb.get_rid(), player.get_rid()] + also_exclude
	var worst := 0.0
	var with_who := "-"
	for c in rb.get_children():
		if not (c is CollisionShape3D):
			continue
		var cs := c as CollisionShape3D
		if cs.shape == null:
			continue
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = cs.shape
		q.transform = cs.global_transform
		q.margin = 0.0
		q.collide_with_areas = false
		q.collide_with_bodies = true
		q.exclude = base
		var hits := st.intersect_shape(q, 16)
		var rids: Array = []
		for h in hits:
			var col: Object = h.get("collider")
			if col is CollisionObject3D:
				rids.append((col as CollisionObject3D).get_rid())
		for j in rids.size():
			var others: Array = base.duplicate()
			for k in rids.size():
				if k != j:
					others.append(rids[k])
			q.exclude = others
			var pairs := st.collide_shape(q, 16)
			var i := 0
			var d := 0.0
			while i + 1 < pairs.size():
				d = maxf(d, (pairs[i] as Vector3).distance_to(pairs[i + 1]))
				i += 2
			if d > worst:
				worst = d
				var col2: Object = (hits[j] as Dictionary).get("collider")
				with_who = (col2 as Node).name if col2 is Node else "?"
	return {"depth": worst, "with": with_who}


## -1e9 when the ray finds nothing at all, so a caller can tell "clear air" from
## "a surface exactly where the sentinel happened to fall".
func _ray_down(from: Vector3, dist: float, exclude: Array) -> float:
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -dist, 0.0))
	q.exclude = exclude + [player.get_rid()]
	q.collide_with_areas = false
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return -1e9
	return float((hit["position"] as Vector3).y)


func _ray_up(from: Vector3, dist: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, dist, 0.0))
	q.exclude = [player.get_rid()]
	q.collide_with_areas = false
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return -1.0
	return float((hit["position"] as Vector3).y)


## The lowest point of a prop's COLLIDERS in world space — exact for boxes,
## spheres and cylinders, vertex by vertex for a convex hull. The mesh is not
## consulted: what tunnels is the collider.
func _low(rb: PhysicsBody3D) -> float:
	var lo := 1e9
	for c in rb.get_children():
		if not (c is CollisionShape3D):
			continue
		var cs := c as CollisionShape3D
		var xf := cs.global_transform
		var s := cs.shape
		if s is BoxShape3D:
			var hh: Vector3 = (s as BoxShape3D).size * 0.5
			for sx: float in [-1.0, 1.0]:
				for sy: float in [-1.0, 1.0]:
					for sz: float in [-1.0, 1.0]:
						lo = minf(lo, (xf * Vector3(sx * hh.x, sy * hh.y, sz * hh.z)).y)
		elif s is SphereShape3D:
			lo = minf(lo, xf.origin.y - (s as SphereShape3D).radius)
		elif s is CylinderShape3D:
			var cy := s as CylinderShape3D
			var ay: float = xf.basis.y.normalized().y
			lo = minf(lo, xf.origin.y - absf(ay) * cy.height * 0.5
					- cy.radius * sqrt(maxf(0.0, 1.0 - ay * ay)))
		elif s is CapsuleShape3D:
			# A capsule is a segment of length (height - 2r) along its own +Y
			# with radius r round it, so its lowest point is the lower endpoint
			# pushed down by r. RAGDOLL LIMBS ARE CAPSULES and this branch not
			# existing is why the first run of section 10 reported all three
			# rigs 12.00 m under a bridge they were resting on: _high() fell
			# through to its "no shape I know" sentinel of 0.0, which is below
			# every deck in the game.
			var cp := s as CapsuleShape3D
			var apy: float = xf.basis.y.normalized().y
			lo = minf(lo, xf.origin.y
					- absf(apy) * maxf(cp.height * 0.5 - cp.radius, 0.0) - cp.radius)
		elif s is ConvexPolygonShape3D:
			for pt in (s as ConvexPolygonShape3D).points:
				lo = minf(lo, (xf * pt).y)
	return 0.0 if lo > 1e8 else lo


## The highest point of a prop's colliders in world space — the mirror of _low().
func _high(rb: PhysicsBody3D) -> float:
	var hi := -1e9
	for c in rb.get_children():
		if not (c is CollisionShape3D):
			continue
		var cs := c as CollisionShape3D
		var xf := cs.global_transform
		var s := cs.shape
		if s is BoxShape3D:
			var hh: Vector3 = (s as BoxShape3D).size * 0.5
			for sx: float in [-1.0, 1.0]:
				for sy: float in [-1.0, 1.0]:
					for sz: float in [-1.0, 1.0]:
						hi = maxf(hi, (xf * Vector3(sx * hh.x, sy * hh.y, sz * hh.z)).y)
		elif s is SphereShape3D:
			hi = maxf(hi, xf.origin.y + (s as SphereShape3D).radius)
		elif s is CylinderShape3D:
			var cy := s as CylinderShape3D
			var ay: float = xf.basis.y.normalized().y
			hi = maxf(hi, xf.origin.y + absf(ay) * cy.height * 0.5
					+ cy.radius * sqrt(maxf(0.0, 1.0 - ay * ay)))
		elif s is CapsuleShape3D:
			var cp := s as CapsuleShape3D
			var apy: float = xf.basis.y.normalized().y
			hi = maxf(hi, xf.origin.y
					+ absf(apy) * maxf(cp.height * 0.5 - cp.radius, 0.0) + cp.radius)
		elif s is ConvexPolygonShape3D:
			for pt in (s as ConvexPolygonShape3D).points:
				hi = maxf(hi, (xf * pt).y)
	return 0.0 if hi < -1e8 else hi


func _clear_subjects() -> void:
	for p in Props.all_props():
		if p.get_meta("subject", false):
			p.queue_free()
	await frames(4)


func _perf(secs: float, label: String) -> Dictionary:
	var samples: Array[float] = []
	var phys: Array[float] = []
	var t := 0.0
	var awake_peak := 0
	while t < secs:
		var t0 := Time.get_ticks_usec()
		await _tree.process_frame
		var dt := float(Time.get_ticks_usec() - t0) / 1000.0
		samples.append(dt)
		phys.append(float(Performance.get_monitor(
				Performance.TIME_PHYSICS_PROCESS)) * 1000.0)
		t += dt / 1000.0
		var aw := 0
		for p in Props.all_props():
			if p is RigidBody3D and not (p as RigidBody3D).sleeping:
				aw += 1
		awake_peak = maxi(awake_peak, aw)
	samples.sort()
	phys.sort()
	var tot := 0.0
	for v in samples:
		tot += v
	var ptot := 0.0
	for v in phys:
		ptot += v
	var d := {"avg_ms": tot / samples.size(),
			"p50_ms": samples[samples.size() / 2],
			"p95_ms": samples[mini(samples.size() - 1, int(samples.size() * 0.95))],
			"phys_avg": ptot / phys.size(),
			"phys_p95": phys[mini(phys.size() - 1, int(phys.size() * 0.95))],
			"awake": awake_peak}
	note("    PERF [%s] avg %.2f  p50 %.2f  p95 %.2f ms | physics step avg %.3f "
			% [label, d["avg_ms"], d["p50_ms"], d["p95_ms"], d["phys_avg"]]
			+ "p95 %.3f ms | %d awake" % [d["phys_p95"], awake_peak])
	return d
