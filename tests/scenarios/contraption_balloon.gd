extends ToolScenario
## CONTRAPTION (c): A BALLOON-LIFTED CRATE.
##
## The third of BRIEF.md's three non-negotiable contraptions, and the one whose
## whole difficulty is in the word "plausibly": anything can be made to go up.
## What this file proves is that it goes up, STOPS, and stays stopped — and that
## it does so for a reason a player can predict and steer, not because a timer
## ran out.
##
## ---------------------------------------------------------------------------
## THE MACHINE, AND WHY IT IS TWO BALLOONS AND NOT ONE
## ---------------------------------------------------------------------------
##       prop_crate_wood            1 m, 74.8 kg — the payload
##       2 x prop_crate_wood_small  0.5 m, 13.3 kg — welded on as outriggers,
##                                  ONE ON EACH SIDE, so the lift is carrying an
##                                  ASSEMBLY and not a single body
##       2 x tool_balloon           one on each end of the crate's lid
##                                  -> 101.4 kg of payload under 520 kg of lift
##
## THE OUTRIGGERS ARE SYMMETRIC AND THAT IS NOT DECORATION. Two balloons on one
## rigid body are a statically indeterminate pair, and their share of the load is
## decided by their ALTITUDE, not by a solver: shift the centre of mass 0.12 m
## off the midpoint of the two strings and the arithmetic wants the near balloon
## to carry 584 N and the far one 279 N — which in an exponential atmosphere
## means they must hang **4.4 m apart in height**, i.e. the crate ends up dangling
## sideways off one string. One ballast crate welded to one side does that. Two,
## one per side, do not.
##
## One balloon on one crate is a test of the tool, and `tool_balloon.gd` already
## is that. A CONTRAPTION is the case the tool has to survive but was not written
## for: two independent lift sources, on two strings, sharing one welded load
## whose mass neither of them was configured against. Each balloon's damping is
## computed from the load it thinks it is carrying, and here each is carrying
## half of it — so if that arithmetic were fragile, two balloons on one crate is
## where it would ring, and the "does not porpoise" check below is the one that
## would catch it.
##
## It also gives the honest picture: a crate hanging level under two balloons is
## a contraption, and a crate hanging under one is a party decoration.
##
## ---------------------------------------------------------------------------
## BUILT THROUGH THE TOOLS
## ---------------------------------------------------------------------------
## The ballast is welded on with two clicks of the Weld tool; each balloon is one
## click of the Balloon tool with the lift set on the tool first. Nothing here
## makes a joint, applies a force, or moves a body.

const CRATE := "prop_crate_wood"
const BALLAST := "prop_crate_wood_small"
const BALLAST_X := 0.80                 ## crate half 0.50 + ballast half 0.25
const MOUNT_X := 0.34                   ## the two string anchors on the lid;
                                        ## 0.68 m apart against a 0.62 m envelope
const LIFT := 260.0                     ## kg per balloon
const RISE_TIMEOUT := 20.0

var crate: RigidBody3D
var ballast_l: RigidBody3D
var ballast_r: RigidBody3D
var lifts: Array = []                   ## the two BalloonLinks
var weld_rel_l := Transform3D.IDENTITY  ## the pose the weld has to hold
var weld_rel_r := Transform3D.IDENTITY


func run() -> void:
	await boot()
	await _build()
	await _t_it_leaves_the_ground()
	await _t_equilibrium()
	await _t_still_a_contraption()
	note("contraption_balloon complete")


# =====================================================================
#  BUILD IT
# =====================================================================
func _build() -> void:
	note("--- building the lifted crate ---------------------------------------")
	await clear_props()
	crate = await place(CRATE, 0.0, 0.0)
	ballast_l = await place(BALLAST, -BALLAST_X, 0.0)
	ballast_r = await place(BALLAST, BALLAST_X, 0.0)
	await frames(4)
	check("the crate and both outriggers are on the plaza",
			is_instance_valid(crate) and is_instance_valid(ballast_l)
					and is_instance_valid(ballast_r))

	var ok := await pick_tool("Weld")
	check("cycled to the Weld tool", ok, mount.active_name())
	check("the left outrigger is welded on", await _weld(crate, ballast_l))
	check("the right outrigger is welded on", await _weld(crate, ballast_r))
	var root := WeldLink.root_of(crate)
	check("...so the lift will be carrying ONE body",
			root != null and root == WeldLink.root_of(ballast_l)
					and root == WeldLink.root_of(ballast_r), "root=%s" % [root])
	if root == null:
		return
	weld_rel_l = relative(crate, ballast_l)
	weld_rel_r = relative(crate, ballast_r)
	note("    payload: %.1f kg (crate %.1f + two outriggers)" % [root.mass, crate.mass])

	ok = await pick_tool("Balloon")
	check("cycled to the Balloon tool", ok, mount.active_name())
	var t := mount.active() as BalloonTool
	t.set_setting("lift", LIFT)
	t.set_setting("string", 2.0)
	await frames(2)
	check("the tool is set to %.0f kg on a 2 m string" % LIFT,
			is_equal_approx(t.lift, LIFT) and is_equal_approx(t.string_len, 2.0),
			"%.0f kg / %.1f m" % [t.lift, t.string_len])

	# One balloon toward each end of the lid, symmetric about the assembly's
	# centre of mass. `MOUNT_X` is what keeps two 0.62 m envelopes from sharing a
	# space.
	check("the first balloon is tied on", await _balloon(-MOUNT_X, "left"))
	await scroll(true, 1)                        # §3's next hue
	await frames(2)
	check("the second balloon is tied on", await _balloon(MOUNT_X, "right"))
	lifts = links_of(BalloonLink.KIND)
	check("two balloons are on it", lifts.size() == 2, "%d" % lifts.size())
	if lifts.size() != 2:
		return
	check("...on two strings", constraints_of("rope") == 2,
			"%d ropes" % constraints_of("rope"))
	check("...and they are different colours",
			(lifts[0] as BalloonLink).hue != (lifts[1] as BalloonLink).hue,
			"%d / %d" % [(lifts[0] as BalloonLink).hue, (lifts[1] as BalloonLink).hue])
	await stand(Vector3(5.5, Yard.PLAZA_Y + 1.6, 5.5), crate.global_position)
	await shot("built")


## Weld A to B with two real clicks of the Weld tool.
func _weld(a: RigidBody3D, b: RigidBody3D) -> bool:
	var before := constraints_of("weld")
	if not await click_prop(a, 4.0):
		return false
	if not await click_prop(b, 4.0):
		return false
	await frames(4)
	return constraints_of("weld") == before + 1


## Tie one balloon to the crate's lid, `along` metres from its centre.
func _balloon(along: float, tag: String) -> bool:
	var before := links_of(BalloonLink.KIND).size()
	var c := crate.global_position
	var want := Vector3(c.x + along, c.y + extent_along(crate, Vector3.UP), c.z)
	var hit: Dictionary = {}
	var radii: Array[float] = [2.1, 2.7, 1.6, 3.2]
	for r in radii:
		for i in 8:
			var a := TAU * float(i) / 8.0
			var at := want + Vector3(cos(a), 0.0, sin(a)) * r
			at.y = Yard.PLAZA_Y + 0.05
			await stand(at, want)
			hit = await converge_aim(want, crate, Vector3.UP, 0.09)
			if not hit.is_empty():
				break
		if not hit.is_empty():
			break
	if hit.is_empty():
		note("    %s: could not put the crosshair on the lid at x=%.2f" % [tag, along])
		return false
	await click(MOUSE_BUTTON_LEFT)
	await frames(6)
	var made := links_of(BalloonLink.KIND).size() == before + 1
	note("    %s balloon: clicked %s, %s" % [tag, hit["position"],
			"tied" if made else "NOTHING WAS MADE"])
	return made


# =====================================================================
#  1. IT LEAVES THE GROUND
# =====================================================================
func _t_it_leaves_the_ground() -> void:
	note("--- 1. it leaves the ground -----------------------------------------")
	if lifts.size() != 2:
		check("a balloon rig to fly", false)
		return
	var root := WeldLink.root_of(crate)
	var y0 := crate.global_position.y
	var want := (lifts[0] as BalloonLink).predicted_ceiling()
	note("    %.1f kg under %.0f kg of lift: predicted balloon ceiling %.2f m"
			% [root.mass, LIFT * 2.0, want])

	var t := 0.0
	var t_off := -1.0
	var peak_v := 0.0
	var shot_taken := false
	while t < RISE_TIMEOUT:
		await _tree.physics_frame
		t += 1.0 / 60.0
		peak_v = maxf(peak_v, root.linear_velocity.y)
		if t_off < 0.0 and crate.global_position.y > y0 + 0.5:
			t_off = t
		if not shot_taken and t > 1.6:
			shot_taken = true
			await aim_at(crate.global_position)
			await shot("rising")
		# NO BREAK ON `linear_velocity`. A taut string takes the lift back out
		# every frame, so the velocity field of a balloon that provably is not
		# moving still reads a tenth of a metre per second (tool_balloon.gd's
		# test 3 measures it). The climb is settled in `_t_equilibrium` on
		# POSITION instead; this loop just flies it.
	note("    off the ground at t=%.2f s, peak climb %.2f m/s, crate at y=%.3f "
			% [t_off, peak_v, crate.global_position.y]
			+ "after %.1f s (started at %.3f)" % [t, y0])

	check("the crate leaves the ground", crate.global_position.y > y0 + 2.0,
			"%.2f m of lift" % (crate.global_position.y - y0))
	check("...promptly, not after a minute of thinking about it",
			t_off > 0.0 and t_off < 4.0, "%.2f s" % t_off)
	check("...and it rises rather than being teleported",
			peak_v > 0.5 and peak_v < 12.0, "%.2f m/s peak climb" % peak_v)
	check("...carrying both outriggers with it",
			ballast_l.global_position.y > y0 + 1.5
					and ballast_r.global_position.y > y0 + 1.5,
			"outriggers at y=%.3f / %.3f"
					% [ballast_l.global_position.y, ballast_r.global_position.y])
	check("...and it hangs level rather than on one corner",
			rad_to_deg(root.global_basis.y.angle_to(Vector3.UP)) < 25.0,
			"%.1f deg off level"
					% rad_to_deg(root.global_basis.y.angle_to(Vector3.UP)))
	await shot("aloft")


# =====================================================================
#  2. IT STOPS THERE — the part a constant force cannot do
# =====================================================================
func _t_equilibrium() -> void:
	note("--- 2. equilibrium --------------------------------------------------")
	if lifts.size() != 2:
		return
	var root := WeldLink.root_of(crate)

	# WAIT FOR THE CLIMB TO STOP, measured on position over a rolling one-second
	# window, before starting the clock on "is it at rest". An exponential
	# approach has no instant at which it is DONE, so a fixed wait either wastes
	# ten seconds or measures the tail of the climb and calls it drift — the
	# first version of this file measured 0.0479 m/s against a 0.05 bar for
	# exactly that reason.
	var wait_t := 0.0
	var mark := crate.global_position.y
	var mark_t := 0.0
	var rate := 1.0
	while wait_t < 30.0:
		await _tree.physics_frame
		wait_t += 1.0 / 60.0
		if wait_t - mark_t >= 1.0:
			rate = (crate.global_position.y - mark) / (wait_t - mark_t)
			mark = crate.global_position.y
			mark_t = wait_t
			if absf(rate) < 0.02:
				break
	note("    climb died away after %.1f s (last window %.4f m/s)" % [wait_t, rate])

	var y_a := crate.global_position.y
	var lo := 1e9
	var hi := -1e9
	# Six seconds of just watching it hang. Position, not velocity: a taut string
	# takes the lift straight back out every frame, so the velocity FIELD reads
	# non-zero on a body that provably does not move (tool_balloon.gd's test 3
	# carries the measurement).
	var t := 0.0
	while t < 6.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		lo = minf(lo, crate.global_position.y)
		hi = maxf(hi, crate.global_position.y)
	var y_b := crate.global_position.y
	var drift := (y_b - y_a) / 6.0
	note("    six seconds hanging: y %.3f -> %.3f (%.4f m/s of drift), "
			% [y_a, y_b, drift] + "band %.4f m" % (hi - lo))

	check("it is at rest six seconds later", absf(drift) < 0.02,
			"%.4f m/s of drift" % drift)
	check("...and not bobbing", hi - lo < 0.15, "%.4f m of bob" % (hi - lo))
	check("...still well clear of the ground",
			crate.global_position.y - 0.5 > Yard.PLAZA_Y + 1.5,
			"crate bottom at y=%.3f" % (crate.global_position.y - 0.5))

	# THE CEILING IS A REAL PREDICTION, not a timeout. Two balloons share one
	# load, so each carries half of it — and half the load is a higher ceiling
	# than the whole of it, by exactly `SCALE_HEIGHT * ln 2`.
	var one := (lifts[0] as BalloonLink)
	var solo := BalloonLink.SCALE_HEIGHT * log(LIFT / maxf(root.mass, 0.001))
	var pair := BalloonLink.SCALE_HEIGHT * log(LIFT / maxf(root.mass * 0.5, 0.001))
	var got := (one.body_a as Node3D).global_position.y
	note("    one balloon alone would stop at %.2f m; two sharing the load, "
			% solo + "%.2f m. Measured: %.2f m." % [pair, got])
	check("two balloons lift it higher than one could", got > solo + 1.0,
			"%.2f m against %.2f m" % [got, solo])
	check("...and land on the shared-load ceiling the atmosphere predicts",
			absf(got - pair) < 1.0, "%.2f m against %.2f m" % [got, pair])
	# And the mechanism is visible: both strings are carrying.
	var taut := 0
	for l in lifts:
		if (l as BalloonLink).rope().is_taut():
			taut += 1
	check("both strings are taut, so both balloons are doing work", taut == 2,
			"%d of 2" % taut)


# =====================================================================
#  3. IT IS STILL THE THING WE BUILT
# =====================================================================
func _t_still_a_contraption() -> void:
	note("--- 3. still a contraption ------------------------------------------")
	check("the crate is still there", is_instance_valid(crate))
	check("both outriggers are still welded on", constraints_of("weld") == 2
			and WeldLink.root_of(ballast_l) == WeldLink.root_of(crate)
			and WeldLink.root_of(ballast_r) == WeldLink.root_of(crate),
			"%d welds" % constraints_of("weld"))
	check("both balloons are still on it", links_of(BalloonLink.KIND).size() == 2,
			"%d" % links_of(BalloonLink.KIND).size())
	check("...on two strings", constraints_of("rope") == 2,
			"%d ropes" % constraints_of("rope"))
	# The weld is a merge, so this is structurally zero — checked because this is
	# the contraption that hangs a weld in mid-air off two springs for a minute.
	var dl := drift(relative(crate, ballast_l), weld_rel_l)
	var dr := drift(relative(crate, ballast_r), weld_rel_r)
	check("neither weld has drifted",
			dl[0] < 0.002 and dl[1] < 0.05 and dr[0] < 0.002 and dr[1] < 0.05,
			"%.6f m / %.4f deg and %.6f m / %.4f deg" % [dl[0], dl[1], dr[0], dr[1]])

	await stand(Vector3(8.0, Yard.PLAZA_Y + 1.6, 8.0), crate.global_position)
	await shot("hanging")
	await clear_props()
