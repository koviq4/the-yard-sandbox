extends ToolScenario

## STACKING — the most basic verb in a physics sandbox, and the thing the
## free-play wave named as standing between this game and being fun.
##
## ---------------------------------------------------------------------------
## WHAT THE REPORTED BUG ACTUALLY WAS: THE PROBE STOOD ON THE PLAZA'S CORNER
## ---------------------------------------------------------------------------
## `freeplay_seams` section H drops a 1 m crate onto a 1.5 m crate at
## **(30, 30)**. The plaza is a 60 x 60 m slab centred on the origin, so (30, 30)
## is its CORNER: a 1.5 m crate spawned there has one quarter of its footprint on
## the slab and three quarters over a 0.2 m step down to the grass, with its
## centre of mass outside the supported quarter. It tips off the step, comes to
## rest leaning, and anything on its lid slides down the lean. That is the whole
## of the "two-second slide", and it is where the base's "0.21 m across the
## plaza" came from — the same 0.21 m appears in every run because it is the
## geometry of the step, not the physics of the impact. The control that made it
## look like a prop-on-prop problem was taken at (30, 34), which is not the
## plaza at all: it is 4 m out onto the grass, which is flat.
##
## On clean slab, at Godot's DEFAULT 16 solver iterations, measured in one launch
## against 96 (a throwaway probe scenario this wave ran and then deleted):
##
##                                      iters 16          iters 96
##     drop on centre, sleeping base    0.000 m           0.000 m
##     ...released overlapping 0.10 m   0.000 m           0.000 m
##     ...released 0.15 m off centre    0.150 m           0.150 m
##     223 kg metal crate on the wood   0.002 m           0.000 m
##     4-high mixed tower               4/4 standing      4/4 standing
##     6-high crate tower               6/6, 0.002 m      6/6, 0.031 m
##     **AT THE PLAZA CORNER**          **0.572 m**       **0.000 m**
##     **4-high tower at the corner**   **0/4, 5.25 m**   **4/4, 0.002 m**
##
## ---------------------------------------------------------------------------
## SO WHAT DID CHANGE, AND WHY
## ---------------------------------------------------------------------------
## Two things, and neither is what the handoff guessed.
##
## **1. `physics/3d/solver/solver_iterations` 16 -> 96.** It buys nothing on flat
## clean ground and it is the difference between a tower standing and a tower
## scattering 5.2 m when the base is on AWKWARD SUPPORT — a slab edge, a curb, a
## kerb prop, a ramp, a cart deck. Sixteen iterations cannot push a 292 kg
## three-link load back through a partially-supported base: at the corner the
## crates OVERLAP by 0.111 m at the worst frame and the pair rocks to 16.5 deg.
## Measured cost, 150 awake props raining onto the plaza (the same motion at
## every setting, so the numbers compare), on the PHYSICS step, which vsync
## cannot hide: 1.953 ms at 16, 1.901 at 64, 2.112 at 96, 2.140 at 128 — inside a
## 16.6 ms frame. Everything else the handoff listed as a suspect was swept and
## eliminated: contact bias (0.8 / 0.30 / 0.05 — no effect at all), contact max
## separation, contact recycle radius, allowed penetration, bounce, `can_sleep`,
## the physics tick rate (90 and 120 Hz are WORSE than 60 Hz with more
## iterations), and the `linear_damp 0.1 / angular_damp 0.5` an earlier wave
## added — deleting it entirely moves the corner slide from 0.528 m to 0.532 m,
## i.e. not at all. Friction moves the number (1.0 on both bodies: 0.53 -> 0.35)
## and is not the cause; it is left alone because `contraption_cart.gd`'s
## steering derivation is a friction-circle argument with a 29% margin.
##
## **2. Every cylinder collider gained the square prism inscribed in it.** No
## iteration count stacks a drum: a steel barrel set down on a steel crate tilts
## 9.5 deg and settles crooked at 16 AND at 96 iterations, on clean ground, with
## no drop at all — while the same body with a BOX collider is perfect, and so
## are a sphere and a convex traffic cone. A 24-sided convex prism fails
## identically, so it is not CylinderShape3D; it is how many candidate face
## normals GodotPhysics3D's SAT solver has to choose between before it can build
## a face-face manifold. The derivation, the alternatives that failed, and the
## proof that rolling is unaffected are in `scripts/props/prop_registry.gd`.
## Drum on a steel crate, clean ground: **9.52 deg of tilt -> 0.00 deg**.
##
## ---------------------------------------------------------------------------
## SECTION 0 IS A CALIBRATION, NOT A TEST
## ---------------------------------------------------------------------------
## Most of the bars below are met by a stock Godot project, because most of them
## were never broken. So section 0 puts BOTH changes back the way they were — the
## solver to 16 for a tower on awkward support, and a drum's `col_core` disabled
## — and shows each one missing a bar by an order of magnitude. If somebody
## reverts either, section 0 goes green and the section it guards goes red.

const AT := Vector3(10.0, 0.0, 8.0)

## THE PLAZA'S CORNER, on purpose — the awkward-support case the solver setting
## exists for, and the spot the free-play wave measured at without meaning to.
const EDGE := Vector3(30.0, 0.0, 30.0)

## The bars, multiplied out from what is measured on the shipped build; the
## measured value is quoted in every check's detail so a drift shows up long
## before a failure does.
const CENTRE_TOL := 0.05        ## measured 0.000 m
const BASE_TOL := 0.03          ## measured 0.000 m
const TOWER_TOL := 0.08         ## measured 0.003 m worst member (0.031 six high)
const TOWER_TILT := 4.0         ## measured 0.05 deg worst member

const TOWER := ["prop_crate_wood_large", "prop_crate_metal", "prop_crate_wood",
		"prop_crate_wood_small"]
const PILE := [
	"prop_crate_wood", "prop_crate_wood_small", "prop_barrel_metal",
	"prop_tote_plastic", "prop_crate_wood_long", "prop_barrel_plastic",
	"prop_girder_metal_short", "prop_cone_traffic", "prop_crate_wood_flat",
	"prop_sphere_wood", "prop_barrel_plastic_small", "prop_kerb_concrete",
]

var space: RID
var _shipped_iters := 96.0


func run() -> void:
	await boot()
	space = _tree.root.world_3d.space
	_shipped_iters = PhysicsServer3D.space_get_param(
			space, PhysicsServer3D.SPACE_PARAM_SOLVER_ITERATIONS)
	note("solver_iterations in the running game = %.0f" % _shipped_iters)
	check("the project ships more solver iterations than Godot's default 16",
			_shipped_iters >= 64.0, "%.0f" % _shipped_iters)

	await s0_the_bar_is_not_free()
	await s1_the_ground_control()
	await s2_crate_on_crate()
	await s3_mixed_materials_and_masses()
	await s4_a_tower()
	await s5_a_nudge()
	await s6_awkward_support()
	await s7_a_pile_still_settles()
	await clear_props()


# =====================================================================
#  0. the calibration: put the old setting back and miss the bar
# =====================================================================
func s0_the_bar_is_not_free() -> void:
	note("--- 0. put both changes back and miss the bars -----------------------")

	# (a) THE SOLVER. On clean slab 16 iterations is indistinguishable from 96,
	# so the calibration has to be the case the setting is actually for: a tower
	# whose base is on awkward support. At the plaza's corner it scatters.
	_iters(16)
	var t := await _build_tower(TOWER, EDGE)
	await _hold(5.0)
	var st := _tower_state(t["bodies"], t["marks"])
	_iters(int(_shipped_iters))
	note("    at 16 iterations, a 4-high tower on the plaza's corner: drift %.3f m, tilt %.2f deg, %d/4 at height"
			% [st["drift"], st["tilt"], st["standing"]])
	check("AT 16 ITERATIONS A TOWER ON AWKWARD SUPPORT COLLAPSES (so section 6 bites)",
			int(st["standing"]) < TOWER.size(),
			"%d/4 left at height, worst member %.2f m away" % [st["standing"], st["drift"]])
	await clear_props()

	# (b) THE INSCRIBED PRISM, switched off at the body, on CLEAN slab so the
	# corner cannot be doing the work.
	var d := await _drop_on_base("prop_crate_metal", "prop_barrel_metal",
			{"no_core": true})
	note("    with the drum's col_core disabled: %.3f m off, tilted %.2f deg"
			% [d["off"], d["tilt"]])
	check("WITHOUT ITS INSCRIBED PRISM A DRUM SETTLES CROOKED (so section 3 bites)",
			float(d["tilt"]) > 3.0,
			"tilted %.2f deg against the 3 deg bar section 3 holds it to" % d["tilt"])


# =====================================================================
#  1. the control: the ground was never the problem
# =====================================================================
func s1_the_ground_control() -> void:
	note("--- 1. onto the plaza -----------------------------------------------")
	await clear_props()
	var solo := Props.spawn("prop_crate_wood", Transform3D(Basis.IDENTITY,
			Vector3(AT.x, Yard.PLAZA_Y + 0.80, AT.z)))
	await frames(4)
	var at := solo.global_position
	await settle([solo], 6.0)
	var moved := _flat2(solo.global_position, at)
	check("a crate dropped onto the plaza stays where it was dropped",
			moved < 0.02, "%.4f m" % moved)
	await clear_props()


# =====================================================================
#  2. the headline: a crate on a crate, dead centre
# =====================================================================
func s2_crate_on_crate() -> void:
	note("--- 2. a crate on a crate -------------------------------------------")
	for cfg in [{"label": "onto a SLEEPING base"},
			{"label": "onto an AWAKE base", "wake": true},
			{"label": "onto a FROZEN base", "frozen": true}]:
		var r := await _drop_on_base("prop_crate_wood_large", "prop_crate_wood", cfg)
		var label: String = cfg["label"]
		note("    %s: %.4f m off the axis, %.4f m above the base's centre, base moved %.4f m, rocked %.2f deg, overlapped %.4f m"
				% [label, r["off"], r["up"], r["shift"], r["tilt"], r["pen"]])
		check("%s: the crate settles where it lands" % label,
				float(r["off"]) < CENTRE_TOL,
				"%.4f m off centre, bar %.3f" % [r["off"], CENTRE_TOL])
		check("%s: and it is flush on the lid" % label,
				absf(float(r["up"]) - 1.25) < 0.03,
				"%.4f m above the base's centre, flush is 1.25" % r["up"])
		if not bool(cfg.get("frozen", false)):
			check("%s: and the crate underneath is not shoved" % label,
					float(r["shift"]) < BASE_TOL,
					"%.4f m, bar %.3f" % [r["shift"], BASE_TOL])
			check("%s: and the pair does not rock" % label,
					float(r["tilt"]) < 3.0, "%.2f deg peak" % r["tilt"])
	await _look_at(Vector3(AT.x, Yard.PLAZA_Y + 1.1, AT.z), 5.0)
	await shot("crate_on_crate")


# =====================================================================
#  3. it is not the 1 m-on-1.5 m case that was fixed
# =====================================================================
## Every pairing crosses a material boundary or a big mass ratio, which is where
## a friction- or mass-ratio-shaped bug would still be hiding.
func s3_mixed_materials_and_masses() -> void:
	note("--- 3. mixed props, materials and masses ----------------------------")
	var pairs := [
		["prop_crate_wood_large", "prop_crate_metal"],     # 217 wood <- 223 metal
		["prop_crate_metal", "prop_tote_plastic"],         # 223 metal <- light plastic
		["prop_crate_wood", "prop_kerb_concrete"],         # 75 wood <- concrete
		["prop_crate_metal", "prop_crate_wood_large"],     # 223 metal <- 217 wood, wider than its base
		["prop_pallet_wood", "prop_crate_wood_small"],     # a thin pallet under a crate
		["prop_crate_metal", "prop_barrel_metal"],         # a cylinder on a box
		["prop_barrel_metal", "prop_crate_wood_small"],    # a box on a cylinder
		["prop_crate_wood_large", "prop_barrel_plastic"],  # a plastic drum on wood
		["prop_crate_metal", "prop_sphere_metal"],         # a ball on a lid
	]
	for p in pairs:
		var r := await _drop_on_base(p[0], p[1], {})
		note("    %s on %s: %.4f m off, base moved %.4f m, rocked %.2f deg"
				% [p[1], p[0], r["off"], r["shift"], r["tilt"]])
		check("%s stacks on %s" % [p[1], p[0]],
				float(r["off"]) < 0.12 and float(r["shift"]) < 0.06
						and float(r["tilt"]) < 3.0,
				"%.4f m off, base moved %.4f m, settled %.2f deg out of level"
				% [r["off"], r["shift"], r["tilt"]])


# =====================================================================
#  4. a tower you can build on
# =====================================================================
func s4_a_tower() -> void:
	note("--- 4. a four-high tower --------------------------------------------")
	var built := await _build_tower(TOWER, AT)
	var bodies: Array = built["bodies"]
	var marks: Array = built["marks"]
	await _hold(5.0)
	var a := _tower_state(bodies, marks)
	note("    5 s after it was built: worst drift %.4f m, worst tilt %.2f deg, %d/%d at height"
			% [a["drift"], a["tilt"], a["standing"], bodies.size()])
	check("a four-high tower is still standing five seconds later",
			int(a["standing"]) == bodies.size(),
			"%d/%d at height" % [a["standing"], bodies.size()])
	check("...and no part of it has moved off its mark",
			float(a["drift"]) < TOWER_TOL,
			"worst %.4f m, bar %.3f" % [a["drift"], TOWER_TOL])
	check("...and nothing in it is leaning",
			float(a["tilt"]) < TOWER_TILT,
			"worst %.2f deg, bar %.1f" % [a["tilt"], TOWER_TILT])
	await _look_at(Vector3(AT.x, Yard.PLAZA_Y + 2.0, AT.z), 7.0)
	await shot("tower")
	await _hold(5.0)
	var b := _tower_state(bodies, marks)
	note("    5 s more: worst drift %.4f m, worst tilt %.2f deg, %d/%d at height"
			% [b["drift"], b["tilt"], b["standing"], bodies.size()])
	check("...and it is still there five seconds after that",
			int(b["standing"]) == bodies.size() and float(b["drift"]) < TOWER_TOL * 1.5,
			"%d/%d at height, worst drift %.4f m" % [b["standing"], bodies.size(), b["drift"]])
	# CREEP, not scatter: the interesting number is how much it moved in the
	# SECOND window, because a stack that is quietly sliding fails a builder
	# slowly rather than immediately.
	var creep := 0.0
	for i in bodies.size():
		creep = maxf(creep, _flat2((bodies[i] as Node3D).global_position, (a["where"] as Array)[i] as Vector3))
	check("...and it is not creeping", creep < 0.005,
			"worst member moved %.5f m in five seconds of rest" % creep)
	await clear_props()

	# ...AND A STACK OF DRUMS, which is the other thing everybody tries and the
	# case the inscribed prism exists for.
	var drums := await _build_tower(
			["prop_barrel_metal", "prop_barrel_plastic", "prop_barrel_metal"], AT)
	await _hold(5.0)
	var s2 := _tower_state(drums["bodies"], drums["marks"])
	note("    three drums, 5 s later: worst drift %.4f m, worst tilt %.2f deg, %d/3 at height"
			% [s2["drift"], s2["tilt"], s2["standing"]])
	check("three drums stack three high and stay there",
			int(s2["standing"]) == 3 and float(s2["drift"]) < TOWER_TOL,
			"%d/3 at height, worst drift %.4f m, worst tilt %.2f deg"
			% [s2["standing"], s2["drift"], s2["tilt"]])
	await _look_at(Vector3(AT.x, Yard.PLAZA_Y + 1.4, AT.z), 6.0)
	await shot("drums")
	await clear_props()


# =====================================================================
#  5. a stack survives being nudged
# =====================================================================
func s5_a_nudge() -> void:
	note("--- 5. shove it ------------------------------------------------------")
	# WHAT COUNTS AS A NUDGE, AND WHY THE HARD YANK IS A NOTE AND NOT A BAR.
	# A stack has to survive being walked into and being pushed along. It does
	# NOT have to survive its bottom crate being kicked out from under it, and a
	# check that demanded that would be asking physics to be wrong: at wood-on-
	# wood friction the crates above can only accelerate at mu*g = 3.8 m/s^2, so
	# a base yanked hard enough leaves them behind by construction. The
	# characterisation below measures where that line actually falls, every run,
	# so a regression that moves it shows up in the notes even though only the
	# two nudges are bars.
	await _nudge_top(0.60)
	await _nudge_base(0.80, true)
	await _nudge_base(2.50, false)
	await _never_sleeps()
	await clear_props()


## A STACK THAT IS NEVER ALLOWED TO SLEEP MUST NOT WALK. Everything above is
## measured on a stack the engine is free to park, and parking a body hides any
## amount of slow creep. A stack on a driven cart, or one being jostled by
## anything at all, never gets parked — so this holds the same tower open for
## eight seconds with `can_sleep = false` and measures how far it gets.
func _never_sleeps() -> void:
	await clear_props()
	await frames(4)
	var ids := ["prop_crate_wood_large", "prop_crate_wood", "prop_crate_wood_small"]
	var built := await _build_tower(ids, AT)
	var bodies: Array = built["bodies"]
	var marks: Array = built["marks"]
	for b in bodies:
		(b as RigidBody3D).can_sleep = false
		(b as RigidBody3D).sleeping = false
	var trace := PackedStringArray()
	var t := 0.0
	var next := 2.0
	while t < 8.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		if t >= next:
			next += 2.0
			trace.append("%.4f" % _tower_state(bodies, marks)["drift"])
	var st := _tower_state(bodies, marks)
	note("    kept awake for 8 s: drift at 2/4/6/8 s = %s, worst tilt %.2f deg, %d/%d at height"
			% [", ".join(trace), st["tilt"], st["standing"], bodies.size()])
	check("a stack that is never allowed to sleep does not walk",
			int(st["standing"]) == bodies.size() and float(st["drift"]) < 0.05,
			"%d/%d at height, worst drift %.4f m over eight awake seconds"
			% [st["standing"], bodies.size(), st["drift"]])
	await clear_props()


## Walk into the TOP of a three-high stack. It may slide; it may not come down.
func _nudge_top(speed: float) -> void:
	var ids := ["prop_crate_wood_large", "prop_crate_wood", "prop_crate_wood_small"]
	var built := await _build_tower(ids, AT)
	var bodies: Array = built["bodies"]
	var marks: Array = built["marks"]
	await _hold(1.5)
	var top: RigidBody3D = bodies[bodies.size() - 1]
	top.sleeping = false
	top.apply_central_impulse(Vector3(speed * top.mass, 0.0, 0.0))
	await _hold(3.0)
	await settle(bodies, 6.0)
	var st := _tower_state(bodies, marks)
	var slid := _flat2(top.global_position, (bodies[0] as Node3D).global_position)
	note("    shoved the TOP crate at %.2f m/s: it slid %.3f m off the axis, %d/%d still at height"
			% [speed, slid, st["standing"], bodies.size()])
	check("a stack survives being walked into at %.1f m/s" % speed,
			int(st["standing"]) == bodies.size() and slid < 0.35,
			"%d/%d at height, top %.3f m off the axis"
			% [st["standing"], bodies.size(), slid])
	await clear_props()


## Push the BASE along. At a nudge the whole stack rides with it.
func _nudge_base(speed: float, is_a_bar: bool) -> void:
	var ids := ["prop_crate_wood_large", "prop_crate_wood", "prop_crate_wood_small"]
	var built := await _build_tower(ids, AT)
	var bodies: Array = built["bodies"]
	var marks: Array = built["marks"]
	await _hold(1.5)
	var base: RigidBody3D = bodies[0]
	base.sleeping = false
	base.apply_central_impulse(Vector3(speed * base.mass, 0.0, 0.0))
	await _hold(4.0)
	await settle(bodies, 6.0)
	var moved := _flat2(base.global_position, marks[0] as Vector3)
	var st := _tower_state(bodies, marks)
	var worst := 0.0
	for b in bodies:
		worst = maxf(worst, _flat2((b as Node3D).global_position, base.global_position))
	note("    shoved the BASE at %.2f m/s: it travelled %.3f m, worst member %.3f m off its axis, %d/%d still at height"
			% [speed, moved, worst, st["standing"], bodies.size()])
	if is_a_bar:
		check("a stack rides along when its base is nudged at %.2f m/s" % speed,
				int(st["standing"]) == bodies.size() and worst < 0.35,
				"%d/%d at height, worst member %.3f m off the base"
				% [st["standing"], bodies.size(), worst])
		check("...and the nudge really moved it (so this is not a no-op)",
				moved > 0.01, "the base travelled %.3f m" % moved)
		await _look_at(base.global_position + Vector3.UP * 1.5, 6.0)
		await shot("nudged")
	await clear_props()


# =====================================================================
#  6. awkward support: the plaza's own edge
# =====================================================================
## THE CASE THE SOLVER SETTING EXISTS FOR, and the exact spot the free-play
## wave's repro stood on. A 1.5 m crate centred on the corner of the slab has
## three quarters of its footprint over a 0.2 m step down to the grass. A
## builder does this constantly — on curbs, on kerb props, on ramps, on the
## half-pipe lip, on a cart deck — so it is a requirement, not a curiosity.
func s6_awkward_support() -> void:
	note("--- 6. on the plaza's own edge ---------------------------------------")
	var r := await _drop_on_base("prop_crate_wood_large", "prop_crate_wood",
			{"at": EDGE})
	note("    a crate dropped on a crate standing on the slab's corner: %.4f m off, base moved %.4f m, rocked %.2f deg"
			% [r["off"], r["shift"], r["tilt"]])
	check("a stack whose base is on the plaza's edge still stacks",
			float(r["off"]) < 0.15 and float(r["shift"]) < 0.10,
			"%.4f m off centre, base moved %.4f m" % [r["off"], r["shift"]])

	var t := await _build_tower(TOWER, EDGE)
	await _hold(5.0)
	var st := _tower_state(t["bodies"], t["marks"])
	note("    a 4-high tower on the corner: drift %.4f m, tilt %.2f deg, %d/4 at height"
			% [st["drift"], st["tilt"], st["standing"]])
	check("...and a four-high tower there stays up",
			int(st["standing"]) == TOWER.size() and float(st["drift"]) < 0.15,
			"%d/4 at height, worst drift %.4f m" % [st["standing"], st["drift"]])
	await _look_at(Vector3(EDGE.x, Yard.PLAZA_Y + 2.0, EDGE.z), 7.0)
	await shot("edge_tower")
	await clear_props()


# =====================================================================
#  7. and a settling pile still settles
# =====================================================================
## THE REGRESSION IN THE OTHER DIRECTION. `audio_pile` and `critic_visual` both
## assert that a heap of twelve mixed props comes to rest and stays silent, and
## that only works because of the `linear_damp 0.1 / angular_damp 0.5` an earlier
## wave added to kill a solver limit cycle. More iterations must not undo it.
##
## PILE_SETTLE IS THE INSTRUMENT'S PATIENCE, NOT THE CLAIM, and it was raised
## from 14 s once, with a measurement. The edge-geometry wave gave the library's
## rolled sections and drums their real fillets, stiffeners and rolled rims, and
## therefore their real mass: of these twelve props `prop_barrel_metal` gained
## 20.8% (68.506 -> 82.776 kg), `prop_girder_metal_short` 9.7% and the two
## plastic drums about 10% each, which is roughly 8% on the heap. The heap is
## dropped from up to 5.5 m, so a heavier heap carries more momentum into
## itself and takes longer to go quiet: it stopped clearing 14 s, while still
## reporting 12/12 ASLEEP two and a half seconds later. Nothing about the
## colliders moved — every drum still collides as `Ccyl(r, h)` on its BODY, the
## rims are outside it — and the drums' own sections of this file are untouched
## and green (three stacked drums drift 0.0003 m; a drum kept awake for 8 s
## drifts 0.0001 m), so the props are not restless, the heap is just heavier.
##
## 20 s is 1.4x the window that used to hold, against 8% more mass. It is a
## CEILING and the note below prints the number that matters, so a heap that
## starts creeping toward it is visible long before this check goes red.
const PILE_SETTLE := 20.0

func s7_a_pile_still_settles() -> void:
	note("--- 7. twelve props still settle ------------------------------------")
	await clear_props()
	var bodies: Array = []
	for i in PILE.size():
		var a := TAU * float(i) / float(PILE.size())
		var r := 0.55 + 0.35 * float(i % 3)
		var id: String = PILE[i]
		var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
		bodies.append(Props.spawn(id, Transform3D(Basis.IDENTITY, Vector3(
				AT.x + cos(a) * r, Yard.PLAZA_Y + half + 0.9 + 0.42 * float(i),
				AT.z + sin(a) * r))))
		await frames(3)
	var t0 := Time.get_ticks_msec()
	var settled := await settle(bodies, PILE_SETTLE)
	var secs := float(Time.get_ticks_msec() - t0) / 1000.0
	var where := []
	for b in bodies:
		where.append((b as Node3D).global_position)
	await wait(2.5)
	var drift := 0.0
	var asleep := 0
	for i in bodies.size():
		drift = maxf(drift, (bodies[i] as Node3D).global_position.distance_to(where[i]))
		if (bodies[i] as RigidBody3D).sleeping:
			asleep += 1
	note("    settled=%s in %.1f s, %d/%d asleep, worst drift after rest %.5f m"
			% [settled, secs, asleep, bodies.size(), drift])
	check("a twelve-prop pile still comes to rest", settled,
			"%.1f s of a %.0f s window" % [secs, PILE_SETTLE])
	check("...and every one of them is asleep", asleep == bodies.size(),
			"%d/%d" % [asleep, bodies.size()])
	# 0.0025 m measured: `settle()` returns on ten quiet frames, so the last one
	# or two props are still parking when the positions are taken.
	check("...and a pile at rest does not creep", drift < 0.010, "%.5f m" % drift)
	await clear_props()


# =====================================================================
#  helpers
# =====================================================================
func _iters(n: int) -> void:
	PhysicsServer3D.space_set_param(space,
			PhysicsServer3D.SPACE_PARAM_SOLVER_ITERATIONS, n)


## Drop `top_id` from 0.30 m onto the dead centre of `base_id`'s lid and report
## what happened. `cfg`: {"wake": true} pokes the base awake first,
## {"frozen": true} freezes it — the old workaround, which must still work.
func _drop_on_base(base_id: String, top_id: String, cfg: Dictionary) -> Dictionary:
	await clear_props()
	await frames(4)
	var b_half: float = float(Props.prop_meta(base_id).get("half_height", 0.5))
	var t_half: float = float(Props.prop_meta(top_id).get("half_height", 0.5))
	var spot: Vector3 = cfg.get("at", AT)
	var base := Props.spawn(base_id, Transform3D(Basis.IDENTITY,
			Vector3(spot.x, Yard.PLAZA_Y + b_half + 0.01, spot.z)))
	await frames(4)
	await settle([base], 5.0)
	if bool(cfg.get("wake", false)):
		base.sleeping = false
		await frames(4)
	if bool(cfg.get("frozen", false)):
		base.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		base.freeze = true
		await frames(4)
	var base_at := base.global_position
	var flush := b_half + t_half
	var top := Props.spawn(top_id, Transform3D(Basis.IDENTITY,
			base_at + Vector3.UP * (flush + 0.30)))
	if bool(cfg.get("no_core", false)):
		_disable_cores(top)
		_disable_cores(base)
	await frames(2)
	var tilt := 0.0
	var pen := 0.0
	var t := 0.0
	while t < 3.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		tilt = maxf(tilt, rad_to_deg(base.global_basis.y.angle_to(Vector3.UP)))
		tilt = maxf(tilt, rad_to_deg(top.global_basis.y.angle_to(Vector3.UP)))
		pen = maxf(pen, flush - (top.global_position.y - base.global_position.y))
	await settle([top, base], 6.0)
	return {
		"off": _flat2(top.global_position, base.global_position),
		"up": top.global_position.y - base.global_position.y,
		"shift": _flat2(base.global_position, base_at),
		"tilt": tilt,
		"pen": pen,
		"flush": flush,
	}


## Stand a tower up from the ground with a 5 mm gap between the parts — the
## smallest honest way to build one without reaching past physics, and the same
## thing a builder does with the beam, minus the beam.
func _build_tower(ids: Array, at: Vector3) -> Dictionary:
	await clear_props()
	await frames(4)
	var bodies: Array = []
	var marks: Array = []
	var y := Yard.PLAZA_Y
	for id in ids:
		var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
		var pos := Vector3(at.x, y + half + 0.005, at.z)
		bodies.append(Props.spawn(id, Transform3D(Basis.IDENTITY, pos)))
		marks.append(pos)
		y = pos.y + half
		await frames(2)
	return {"bodies": bodies, "marks": marks}


func _hold(secs: float) -> void:
	var t := 0.0
	while t < secs:
		await _tree.physics_frame
		t += 1.0 / 60.0


func _tower_state(bodies: Array, marks: Array) -> Dictionary:
	var drift := 0.0
	var tilt := 0.0
	var standing := 0
	var where := []
	for i in bodies.size():
		var b: RigidBody3D = bodies[i]
		var m: Vector3 = marks[i]
		where.append(b.global_position)
		drift = maxf(drift, _flat2(b.global_position, m))
		tilt = maxf(tilt, rad_to_deg(b.global_basis.y.angle_to(Vector3.UP)))
		if absf(b.global_position.y - m.y) < 0.12:
			standing += 1
	return {"drift": drift, "tilt": tilt, "standing": standing, "where": where}


## Switch off the inscribed-prism stabilisers on a body, putting it back to the
## collider it had before this wave. Section 0 only.
static func _disable_cores(b: Node) -> void:
	if b == null or not is_instance_valid(b):
		return
	for c in b.get_children():
		if c is CollisionShape3D and String(c.name).begins_with("col_core"):
			(c as CollisionShape3D).disabled = true


static func _flat2(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _look_at(at: Vector3, back: float) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(at.x, Yard.PLAZA_Y + 1.6, at.z + back)
	await frames(2)
	player.look_at_point(at)
	await frames(3)
