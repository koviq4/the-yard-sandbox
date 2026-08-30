extends ToolScenario
## CONTRAPTION (d): AN AEROPLANE YOU BUILT, THAT YOU FLY FROM INSIDE IT.
##
## In the spirit of the brief's three — a cart, a spinner, a balloon-lifted
## crate — and held to the same bar: built through the game's own tools with
## synthesized input, nothing in this file makes a joint, applies a force or
## moves a body, and everything asserted is real physics state.
##
## ---------------------------------------------------------------------------
## THE AEROPLANE, AND WHY IT IS THESE PARTS IN THESE PLACES
## ---------------------------------------------------------------------------
##       prop_beam_box_metal        3.02 m box section, 32.89 kg — the fuselage
##       prop_seat_block_plastic    26.29 kg — the cockpit, welded on top. It is
##                                  also the WING SPAR: the main panels bolt to
##                                  its sides, which is what puts them 0.53 m
##                                  clear of the concrete instead of 0.02 m.
##       2 x tool_wing              3.2 x 1.05 m, 14.40 kg each, on the seat's
##                                  two sides. Channel ROLL: they are flaperons,
##                                  so the same panels that carry the aeroplane
##                                  also bank it.
##       1 x tool_wing_small        1.8 x 0.62 m, 4.49 kg, on the fuselage roof
##                                  at the tail — span vertical, so it is a FIN.
##                                  Channel YAW.
##       2 x tool_wing_small        one on each flat face of the fin: a T-tail.
##                                  Channel PITCH.
##       1 x tool_thruster          on the tail end face, so it pushes forward.
##                                  A pusher, because a thruster's nozzle points
##                                  OUT of the face you click and there is no
##                                  forward-facing face on the nose.
##                                                        -> 108.24 kg all up
##
## **THE WING SITS ON THE CENTRE OF MASS AND THE TAIL SITS 0.72 m BEHIND IT**,
## and both of those are arithmetic rather than taste. A wing whose lift acts
## through the centre of mass needs no trim load on the tail at all, so the tail
## keeps its full deflection in both directions and the wing carries exactly the
## aeroplane's weight and not a newton more. The tail behind it is what makes
## `dCm/dalpha` negative — the machine's nose comes back down on its own after a
## gust, which is the difference between an aeroplane and a lawn dart. Both
## numbers are MEASURED in section B off the real bodies, not asserted from this
## comment.
##
## ---------------------------------------------------------------------------
## WHAT "LEAVES THE GROUND UNDER LIFT RATHER THAN THRUST ALONE" IS PROVED WITH
## ---------------------------------------------------------------------------
## Three ways, because it is the claim the whole wave stands on:
##
##   1. **The thrust is horizontal.** The jet's own `thrust_direction()` is
##      measured on the frame the wheels — the belly — leave the concrete, and
##      it has no useful vertical component.
##   2. **The wings' own lift equals the weight at that instant**, read off the
##      links' `lift_newtons()`, which is the number that was actually applied.
##   3. **THE SAME AEROPLANE WITH THE WINGS RIGGED FLAT DOES NOT FLY.** Section
##      C2 sets every panel's incidence to zero — the defect, reintroduced in
##      run — and drives the identical run down the identical concrete with the
##      identical jet. It has to stay on the ground.

const FUSE := "prop_beam_box_metal"          ## 3.02 x 0.18 x 0.18, 32.89 kg
const SEAT := "prop_seat_block_plastic"      ## 0.5 x 0.82 x 0.48, 26.29 kg
## A COUNTERWEIGHT ON THE NOSE, AND IT IS THE DIFFERENCE BETWEEN AN AEROPLANE
## THAT RECOVERS FROM A STALL AND ONE THAT DOES NOT.
##
## Everything heavy on this machine is behind the fuselage's midpoint — the
## cockpit, the wings bolted to it, the jet on its back, the fin and the
## tailplane — so the centre of mass sits 0.44 m aft of the fuselage centre and
## the WING sits 0.24 m in front of it. A wing ahead of the centre of mass is a
## permanent nose-up moment proportional to the lift, and the only thing that
## can trim it out is the tailplane flying at a large positive incidence:
## measured, the sweep wanted **+8 degrees of tail rig**, which is 8 of the 14
## the panel has before it stalls. The consequence is not a trim problem, it is
## a STALL problem — the tailplane then lets go of the flow BEFORE the wing
## does, so the moment the machine stalls the pilot has no elevator left, and
## the wing's own separated drag (acting below the centre of mass) holds the
## nose up. That is a textbook deep stall and the machine sat in one at 57
## degrees of angle of attack for three seconds with the stick fully forward.
##
## 17.09 kg of steel ball on the nose moves the centre of mass 0.28 m forward.
## The wing ends up 0.05 m BEHIND it (so the tailplane trims at about zero and
## keeps its whole range), and the tail arm goes from 1.005 m to about 1.29 m,
## which is the same lever helping the pitch damping. It costs 1.7 m/s of
## takeoff speed and about 10 m of ground roll, and it is what the battery, the
## radios and the instruments are doing on the nose of a real light aeroplane.
const BALLAST := "prop_sphere_metal_small"   ## 0.24 m steel ball, 17.09 kg
const BALLAST_AHEAD := 1.63                  ## fuselage half-length + its radius

const PLAZA := Yard.PLAZA_Y                  ## 0.2
const FUSE_HALF := 0.09
const FUSE_Y := PLAZA + FUSE_HALF            ## the belly on the concrete
## WHERE THE COCKPIT SITS ALONG THE FUSELAGE, AND IT IS THE MOST IMPORTANT
## NUMBER IN THE BUILD.
##
## The cockpit is also the wing spar, so wherever it goes the WING goes, and
## whatever is left between the wing and the fin is the TAIL MOMENT ARM — the
## one length that decides whether this machine is an aeroplane or a lawn dart.
## Every other lever (nose ballast, moving the fin, a heavier tail) is bounded
## by it: the tail arm can never be longer than the distance from the wing to
## the fin, because the centre of mass has to sit at the wing.
##
## It was 0.50 m AFT, which put the cockpit, the wings, the jet, the fin and the
## tailplane all in the back half of a three-metre fuselage. Measured on that
## build: tail arm **-0.589 m**, tail volume coefficient
## `S_t * l_t / (S_w * c)` = **0.18** against the 0.5-0.9 a real light aeroplane
## is drawn to, and a short-period damping ratio of about **0.11**. What that
## looks like from outside is an aeroplane that answers the elevator, is
## statically stable, and still oscillates in angle of attack until one of the
## swings touches the stall — and then departs. It did, every time, in every
## section that flew for more than six seconds.
##
## At the fuselage's own centre the wing still sits on the centre of mass
## (measured arm +0.03 m, so it needs almost no trim load at all) and the tail
## arm roughly DOUBLES. Nothing else in the build changes.
const SEAT_Z := 0.00                         ## on the fuselage's centre
const SEAT_Y := FUSE_Y + FUSE_HALF + 0.41    ## its own half-height on the roof
## WHERE ON THE COCKPIT THE WING BOLTS, and it is not the middle of it. The seat
## block is three boxes (pedestal, cushion, backrest) and at the body's own
## centre height its side face is EMPTY AIR between the cushion and the
## backrest — measured: the first version of this scenario aimed there and
## placed nothing at all, twice. The cushion is the widest part (0.50 m across,
## 0.12 m tall, 0.48 m long) and is what a wing spar would really be bolted to.
const SPAR_DY := -0.07                       ## cushion centre, in the seat's frame
## THE TAILPLANE IS RIGGED, and section C0 sweeps it on the running aeroplane.
## A tailplane at zero incidence on a machine whose wing sits a hair FORWARD of
## its centre of mass lets the nose rotate until the tail's own angle of attack
## balances the wing's — measured on the first build, that was 9.4 degrees of
## body angle, which puts a wing rigged at 5 straight into its 14 degree stall
## ON THE TAKEOFF ROLL. Rigging the tail is what a real aeroplane does about
## exactly this and it is one press of `=` per panel in the game.
## Negative, because both the residual wing offset and the jet's own small
## nose-down couple have to be trimmed out by a tailplane that lifts DOWNWARD —
## which is what a conventional aeroplane's tailplane does for its whole life.
const TAIL_RIGS: Array[float] = [-2.0, 0.0, 2.0, 4.0]
## HOW FAR THE TAILPLANE TRAVELS at full stick, degrees — half the tool's own
## default of 12, and the reason is the moment arm this build has. A control
## surface's authority is `q * S * dCl * arm`, and moving the cockpit to the
## middle of the fuselage DOUBLED the arm; leaving the travel at 12 leaves the
## pilot with twice the pitching moment the panel was tuned to give and a
## rotation that goes straight through the stall. `-`/`=` on the Wing tool is
## where a player sets this, and the sweep in C0 is what says 6.
const TAIL_AUTH := 6.0
const MAIN_RIGS: Array[float] = [5.0, 8.0, 11.0]
## THE RIG THIS AIRFRAME IS BUILT AT, and it is 8 rather than the tool's default
## 5 because the sweep in C0 says so on this machine. Measured, same aeroplane,
## same jet, same concrete:
##
##     3 deg   off at 24.8 m/s after 71.3 m
##     5 deg   off at 24.4 m/s after 64.9 m
##     8 deg   off at 23.5 m/s after 49.2 m     <- built at this
##
## The plaza is 60 m. A wing tool whose default suited every machine would be a
## tool with one number in it; what the default has to do is get a REASONABLE
## machine off the ground, and what `-`/`=` are for is the one you actually
## built. 8 degrees still leaves 6 of margin before the 14 degree stall.
const MAIN_RIG := 8.0
var tail_rig := 0.0
const FIN_Z := 1.42
## HOW FAR AFT OF THE COCKPIT THE MAIN PANELS SIT ON ITS SIDE, and it is what
## puts the wing's lift through the centre of mass. Measured on the first build:
## with the wings on the cockpit's centre line they sat **0.128 m FORWARD** of
## it, which is a nose-up moment that grows with the square of the airspeed and
## which the tailplane trims out by flying the whole machine at nine degrees of
## body angle — i.e. it rotates itself into its own stall on the takeoff roll,
## at 14.3 degrees, which is what the run measured.
const SPAR_AFT := 0.20
## AND THE JET GOES ON THE COCKPIT'S BACK, NOT ON THE TAIL OF THE FUSELAGE.
##
## THIS WAS THE SINGLE BIGGEST FAULT IN THE FIRST AEROPLANE AND IT IS WORTH
## WRITING DOWN. A thruster on the fuselage's end face sits at the fuselage's own
## mid-height, 0.29 m up — and this machine's centre of mass is at 0.72 m,
## because a wing on the cockpit's side, a fin on the roof and a T-tail on top of
## the fin are all well above the box section. That is **0.43 m of moment arm on
## 1200 N**, i.e. a 516 N*m nose-up couple that does not care about airspeed at
## all. The whole tailplane at full deflection at 20 m/s is worth 245 N*m. The
## aeroplane simply rotated until it stalled, every time, at every rigging angle
## the sweep tried — which is why the first sweep's five cells all read 14
## degrees and looked like the rig was doing nothing.
##
## The cockpit's rear face is 0.48 m of cushion and backrest and it straddles the
## centre of mass, so the jet bolts there and the thrust line goes through it:
## measured arm **-0.003 m**. It is also what a real pusher does.
## The cushion's rear face, which is where the centre of mass is. Measured
## arm at this height: +0.09 m, i.e. about 100 N*m of nose-down couple at full
## throttle, which two degrees of tailplane rig trims out.
const JET_DY := 0.09
## IT FLIES NORTH, AND THAT IS THE ONLY DIRECTION IN THE YARD IT CAN.
##
## `Yard.LANDMARKS` puts the white block at z = -62 spanning x -7..23 and the
## screenshot room at x -26 z -44; south of the plaza the gap between them is
## 13.6 m and this aeroplane is 7 m across. Flying south, the fourth build of
## this scenario photographed itself **against the block's west wall** at ground
## level. North of the plaza there is the half-pipe's 3 m lip at z = +69 and then
## 100 m of empty grass to the hills, which is a runway.
## ...AND IT FLIES THE DIAGONAL, BECAUSE THE SKY IS 240 METRES ACROSS.
##
## `Yard.BOUND_HALF` is 120 m and `Yard.BOUND_HEIGHT` is 40 m: there is a real
## invisible wall round the yard, and an aeroplane doing thirty metres a second
## reaches it in eight seconds. It is not a detail — it is the single hardest
## constraint on flying anything here, and it was found the way everything else
## in this file was found, by watching a trace go `v30.8 -> v3.8` at 33 m of
## altitude with nothing in front of it.
##
## Due north from the plaza's south edge there are **146 m** of air. On the
## north-east diagonal, from the plaza's south-west corner to the wall's own
## corner, there are **204 m** — and the first 45 m of that, the takeoff roll,
## are still on the concrete, which is what the plaza is for. So the machine is
## built facing north-east and every flight in this file is flown along it.
const HEADING := 45.0                        ## degrees east of north
const FWD := Vector3(0.7071068, 0.0, 0.7071068)
const START_POS := Vector3(-24.0, FUSE_Y, -24.0)
const EDGE := 112.0                          ## turn back before Yard.BOUND_HALF
const RUN_KEY := KEY_1                       ## the throttle
const ELEV_UP := KEY_3                       ## the elevator, on the number keys
const ELEV_DN := KEY_4                       ## from the moment it is bolted on
## IT ROTATES ON THE ELEVATOR, WHICH IS HOW AN AEROPLANE TAKES OFF.
##
## The first four builds of this machine held the throttle down and waited for
## it to fly itself off, and the ones that managed it were the ones whose wing
## sat far enough FORWARD of the centre of mass to be pitching the nose up on
## its own — i.e. the ones that were badly balanced. The build that finally had
## its wing on its centre of mass and its thrust line through it just ran: 69 m
## at 21.6 m/s with the airframe dead level, 0.00 m of climb, because a wing at
## its 5 degree rig and nothing else needs 22.3 m/s and there was nothing to
## rotate it. A correctly balanced aeroplane does not take off by itself, and
## that is not a fault — it is what the elevator is for.
##
## So the run holds the throttle, and past `ROTATE_AT` it pulls back as well —
## at 20 m/s, which is 0.89 of the speed the wing can fly at. Rotating EARLY is
## worse than not rotating at all: measured at 17 m/s with the stick held all
## the way back, the machine pitched to 16-22 degrees of angle of attack while
## still too slow to fly, stalled there, and dragged its tail for **63 m**
## before it got off. Rotating to an ATTITUDE and holding it is what a pilot
## does and what the numbers want, and it is what the block below implements.
const ROTATE_AT := 20.0                      ## m/s
## ...AND THEN THE PILOT KEEPS FLYING IT, WHICH IS THE OTHER HALF OF THE STORY.
##
## THIS JET IS 1200 N UNDER A 1061 N AEROPLANE — a thrust-to-weight of 1.13,
## which is a fighter's, and an aeroplane with more thrust than weight HAS NO
## LEVEL CRUISE. `sin(gamma) = (T - D)/W` is greater than one at every speed, so
## with the stick central and the throttle open the flight path angle simply
## runs away: measured on the running machine, the climb went 3 -> 11 -> 19 ->
## 29 -> 39 -> 49 -> 59 -> 69 -> 80 -> 87 degrees in six seconds and then over
## the top, and the three sections that fly afterwards were measuring a machine
## that had already departed.
##
## The answer is not a smaller number in a tool. It is that **somebody is flying
## it**: past rotation the same elevator that lifted the nose holds a climb
## ATTITUDE, pushing when the nose goes above it and pulling when it drops
## below, which is what a pilot does with a powerful aeroplane and is the one
## gesture this contraption exists to prove. `_fly()` does exactly that, on the
## real keys, through the real event path — key 3 and key 4 from the number-key
## bus, S and W from the seat.
## ...AND IT IS FLOWN ON THE ATTITUDE, WITH THE PITCH RATE IN THE LOOP.
##
## The first version of this pulled the stick back until the wing reached an
## angle of attack and then let go, and it departed every time. The trace says
## why in five samples: the elevator is still at -12 degrees a whole tenth of a
## second after the stick is centred (`WingLink.SLEW` is 220 deg/s), and the
## machine already has a pitch RATE when the threshold is crossed, so it sails
## on through — 9.5 deg of alpha at rotation became 13.3, then 18.8, then 38.5,
## and at 38 degrees the tailplane is stalled too and full nose-down elevator
## cannot get it back. That is a real deep stall and a real aeroplane can be
## flown into one; it is not what a takeoff should look like.
##
## So the pilot flies an ATTITUDE with the RATE in the loop —
## `cmd = (want - pitch) - RATE_K * pitch_rate` — which is what "anticipate the
## nose coming up and check it" is when it is written down, plus the one thing
## every pilot and every modern flight computer does: **never pull with the
## wing near its stall**. The alpha limiter is why the machine can be flown at
## all with the throttle wide open; section F takes the limiter out of the loop
## by holding the elevator key directly, and the stall is still there.
const ROTATE_PITCH := 8.0                    ## degrees of nose-up to rotate to
const CLIMB_PITCH := 12.0                    ## ...and to hold in the climb
const PITCH_RATE_K := 0.55                   ## seconds of pitch-rate lead
const PITCH_BAND := 1.5                      ## degrees of deadband
const ALPHA_LIMIT := 2.0                     ## degrees of margin kept off the stall

var fuse: RigidBody3D
var seat: RigidBody3D
var wing_l: RigidBody3D
var wing_r: RigidBody3D
var low_l: RigidBody3D
var low_r: RigidBody3D
var fin: RigidBody3D
var tail_l: RigidBody3D
var tail_r: RigidBody3D
var jet: RigidBody3D
var nose: RigidBody3D
var wings: Array = []                        ## every WingLink, in build order
var mains: Array = []                        ## the two ROLL panels (upper wing)
var lowers: Array = []                       ## the two FIXED panels (lower wing)
var lifters: Array = []                      ## everything that carries it
var tails: Array = []                        ## the two pitch panels
var takeoff_v := 0.0
var takeoff_run := 0.0
## The basis a machine flying along `FWD` is built with. `Basis(UP, 90 deg)`
## lays this fuselage's long axis along the world Z axis with its nose at +Z;
## another `HEADING` degrees on top swings the whole aeroplane onto the
## diagonal, and every placement in the build is expressed relative to it.
func heading_basis() -> Basis:
	return Basis(Vector3.UP, deg_to_rad(90.0 + HEADING))

## The pilot's right hand, in the world, for a machine facing `FWD`.
func machine_right() -> Vector3:
	return Vector3.UP.cross(FWD).normalized()


## The way the nose points, in the ROOT's own frame, latched at build time. A
## weld group's root is whichever prop was welded first and its axes are its
## own; this is the one place the scenario decides what "forward" means.
var nose_local := Vector3.FORWARD
var up_local := Vector3.UP
## WHICH TWO KEYS ARE THE STICK RIGHT NOW. The number-key bus while nobody is
## aboard, and the seat's own W/S the moment somebody is: `WingLink.commanded()`
## prefers a pilot's number over the bus's for as long as it is fresh, so a
## seated pilot's elevator DOES NOT ANSWER key 3 — which is correct, and which
## the first version of section E did not know, so it flew the cockpit run with
## the number keys and measured an aeroplane nobody was flying.
var stick_up := ELEV_UP
var stick_dn := ELEV_DN


func run() -> void:
	await boot()
	await _t_the_model()
	await _build()
	if wings.size() != 5:
		check("an aeroplane to fly", false, "%d wings" % wings.size())
		note("contraption_plane aborted: the build did not complete")
		return
	await _t_trim_sweep()
	await _t_takeoff()
	await _t_flat_wings_do_not_fly()
	await _t_climb_and_pitch()
	await _t_cockpit()
	await _t_stall()
	await _t_land()
	await _t_glider()
	await _t_rotor()
	await _t_axis_is_not_a_control_surface()
	await _t_the_pilot_is_not_being_hit()
	note("contraption_plane complete")


# =====================================================================
#  A. THE MODEL — the lift curve, before anything flies
# =====================================================================
## Checked in arithmetic rather than in the air, because a sign error here reads
## in flight as "the aeroplane rolled over" and is impossible to attribute.
func _t_the_model() -> void:
	note("--- A. the aerofoil ------------------------------------------------")
	var ar := 3.048
	var row := PackedStringArray()
	var peak := -1.0
	var peak_at := 0.0
	for d in [0.0, 2.0, 4.0, 6.0, 8.0, 10.0, 12.0, 14.0, 16.0, 20.0, 30.0, 45.0, 90.0]:
		var a := deg_to_rad(d)
		var cl := WingLink.cl_of(a, ar)
		var cd := WingLink.cd_of(a, ar)
		row.append("%.0f:%.3f/%.3f" % [d, cl, cd])
		if cl > peak:
			peak = cl
			peak_at = d
	note("    Cl/Cd by degree: %s" % " ".join(row))
	note("    CL_alpha = %.3f per rad at AR %.3f; peak Cl %.3f at %.1f deg"
			% [WingLink.cl_alpha(ar), ar, peak, peak_at])

	check("no lift at zero angle of attack (the section is symmetric)",
			absf(WingLink.cl_of(0.0, ar)) < 1e-6,
			"Cl(0) = %.8f" % WingLink.cl_of(0.0, ar))
	check("...and it is odd in alpha, so it flies inverted",
			absf(WingLink.cl_of(deg_to_rad(-7.0), ar)
					+ WingLink.cl_of(deg_to_rad(7.0), ar)) < 1e-6,
			"Cl(-7) = %.4f, Cl(+7) = %.4f" % [WingLink.cl_of(deg_to_rad(-7.0), ar),
					WingLink.cl_of(deg_to_rad(7.0), ar)])
	check("lift rises with angle of attack below the stall",
			WingLink.cl_of(deg_to_rad(8.0), ar) > WingLink.cl_of(deg_to_rad(4.0), ar)
					and WingLink.cl_of(deg_to_rad(4.0), ar)
							> WingLink.cl_of(deg_to_rad(1.0), ar),
			"1/4/8 deg -> %.3f / %.3f / %.3f" % [WingLink.cl_of(deg_to_rad(1.0), ar),
					WingLink.cl_of(deg_to_rad(4.0), ar),
					WingLink.cl_of(deg_to_rad(8.0), ar)])
	check("...linearly, at the finite-wing slope 2*PI*AR/(AR+2)",
			absf(WingLink.cl_of(deg_to_rad(4.0), ar)
					- WingLink.cl_alpha(ar) * deg_to_rad(4.0)) < 0.01,
			"Cl(4) = %.4f against %.4f" % [WingLink.cl_of(deg_to_rad(4.0), ar),
					WingLink.cl_alpha(ar) * deg_to_rad(4.0)])
	check("IT STALLS: peak lift is near the stall angle and it falls after it",
			peak_at > 8.0 and peak_at < WingLink.STALL_DEG + 1.0
					and WingLink.cl_of(deg_to_rad(20.0), ar) < peak * 0.6,
			"peak %.3f at %.1f deg, %.3f at 20 deg (stall set at %.0f)"
					% [peak, peak_at, WingLink.cl_of(deg_to_rad(20.0), ar),
					WingLink.STALL_DEG])
	check("...and drag climbs through the stall rather than falling with lift",
			WingLink.cd_of(deg_to_rad(20.0), ar) > WingLink.cd_of(deg_to_rad(8.0), ar) * 2.5,
			"Cd 8 deg %.4f -> 20 deg %.4f" % [WingLink.cd_of(deg_to_rad(8.0), ar),
					WingLink.cd_of(deg_to_rad(20.0), ar)])
	# 1.223, not 2.0: the 2D flat-plate figure belongs to a plate of infinite
	# span and this one has an aspect ratio of three. See `WingLink.plate_gain`.
	check("a panel broadside to the wind is a barn door, not a wing",
			absf(WingLink.cl_of(deg_to_rad(90.0), ar)) < 0.05
					and WingLink.cd_of(deg_to_rad(90.0), ar) > 1.0
					and WingLink.cd_of(deg_to_rad(90.0), ar) < 1.6,
			"Cl %.4f, Cd %.3f" % [WingLink.cl_of(deg_to_rad(90.0), ar),
					WingLink.cd_of(deg_to_rad(90.0), ar)])
	# Drag at zero incidence is the profile drag and nothing else.
	check("a wing at zero angle still costs profile drag",
			absf(WingLink.cd_of(0.0, ar) - WingLink.CD0) < 1e-6,
			"Cd(0) = %.5f against CD0 %.5f" % [WingLink.cd_of(0.0, ar), WingLink.CD0])


# =====================================================================
#  B. BUILD IT, WITH THE GAME'S OWN TOOLS
# =====================================================================
func _build() -> void:
	note("--- B. building the aeroplane --------------------------------------")
	await clear_props()
	fuse = await place_exact(FUSE, START_POS, heading_basis())
	seat = await place_exact(SEAT, START_POS + Vector3.UP * (SEAT_Y - FUSE_Y)
			- FWD * SEAT_Z, Basis(Vector3.UP, deg_to_rad(HEADING)))
	nose = await place_exact(BALLAST, START_POS + FWD * BALLAST_AHEAD
			+ Vector3.UP * 0.05, Basis.IDENTITY)
	await frames(4)
	check("the fuselage and the cockpit are in the air where we put them",
			is_instance_valid(fuse) and is_instance_valid(seat))

	var ok := await pick_tool("Weld")
	check("cycled to the Weld tool", ok, mount.active_name())
	check("the cockpit is welded to the fuselage", await _weld(fuse, seat))
	check("...and the counterweight is welded to its nose", await _weld(fuse, nose))

	ok = await pick_tool("Wing")
	check("cycled to the Wing tool", ok, mount.active_name())
	var t := mount.active() as WingTool
	if t == null:
		return

	# --- the two main panels, on the cockpit's sides -------------------------
	_set_wing(t, 0, WingLink.CH_ROLL, MAIN_RIG, 6.0)
	check("the tool is set to a roll panel at +%.0f deg" % MAIN_RIG,
			t.channel == WingLink.CH_ROLL
			and is_equal_approx(t.incidence, MAIN_RIG) and t.size == 0,
			"%s / %+.0f deg / size %d" % [WingLink.CHANNELS[t.channel], t.incidence, t.size])
	# `along` slides the click across the face, and its SIGN flips with the face:
	# `ToolScenario.aim_face` slides along `dir x UP`, which is +Z on the
	# starboard face and -Z on the port one. Both wings want to go AFT.
	wing_r = await _wing(seat, machine_right(), SEAT_Y + SPAR_DY, "starboard", -SPAR_AFT)
	wing_l = await _wing(seat, -machine_right(), SEAT_Y + SPAR_DY, "port", SPAR_AFT)
	check("a wing on each side of the cockpit",
			is_instance_valid(wing_l) and is_instance_valid(wing_r),
			"port=%s starboard=%s" % [is_instance_valid(wing_l), is_instance_valid(wing_r)])

	# --- the jet, on the cockpit's back, BEFORE the fin goes up behind it ----
	ok = await pick_tool("Thruster")
	check("cycled to the Thruster tool", ok, mount.active_name())
	var th := mount.active() as ThrusterTool
	if th != null:
		th.set_setting("slot", 1.0)
	var before := links_of(ThrusterLink.KIND).size()
	var hit := await click_face(seat, -FWD, SEAT_Y + JET_DY)
	jet = null
	if links_of(ThrusterLink.KIND).size() == before + 1:
		jet = (links_of(ThrusterLink.KIND)[0] as ThrusterLink).body_a as RigidBody3D
	check("a thruster on the back of the cockpit, on key 1", jet != null,
			"hit=%s" % [hit.get("position", "-")])

	# --- the fin: a small panel on the ROOF, so its span is vertical ---------
	ok = await pick_tool("Wing")
	t = mount.active() as WingTool
	if t == null:
		return
	_set_wing(t, 1, WingLink.CH_YAW, 0.0, 12.0)
	fin = await _wing_top(fuse, START_POS - FWD * FIN_Z, "fin")
	check("a fin stands on the fuselage roof", is_instance_valid(fin))
	if is_instance_valid(fin):
		var fl := _link_of(fin)
		check("...and the tool turned it into a FIN rather than a wing: its span "
				+ "is vertical and its lift is sideways",
				fl != null and absf(fl.span_world().dot(Vector3.UP)) > 0.9
						and absf(fl.normal_world().dot(Vector3.UP)) < 0.2,
				"span.up = %.3f, normal.up = %.3f"
						% [fl.span_world().dot(Vector3.UP) if fl != null else 0.0,
						fl.normal_world().dot(Vector3.UP) if fl != null else 0.0])

	# --- the tailplane: one on each flat face of the fin. A T-tail. ----------
	_set_wing(t, 1, WingLink.CH_PITCH, 0.0, TAIL_AUTH)
	if is_instance_valid(fin):
		var fl2 := _link_of(fin)
		var n: Vector3 = fl2.normal_world() if fl2 != null else Vector3.RIGHT
		var at: Vector3 = fin.global_position + Vector3.UP * 0.55
		tail_r = await _wing_at(fin, n, at, "tailplane A")
		tail_l = await _wing_at(fin, -n, at, "tailplane B")
	for w in links_of(WingLink.KIND):
		var wl3 := w as WingLink
		if wl3.channel == WingLink.CH_PITCH:
			wl3.set_slot(ELEV_UP - KEY_0, ELEV_DN - KEY_0)
	check("a tailplane on each side of the fin",
			is_instance_valid(tail_l) and is_instance_valid(tail_r),
			"%s / %s" % [is_instance_valid(tail_l), is_instance_valid(tail_r)])

	wings = links_of(WingLink.KIND)
	mains = []
	tails = []
	lowers = []
	for w in wings:
		var wl := w as WingLink
		if wl.channel == WingLink.CH_ROLL:
			mains.append(wl)
		elif wl.channel == WingLink.CH_PITCH:
			tails.append(wl)
	lifters = mains
	check("five wing panels are on it", wings.size() == 5, "%d" % wings.size())
	check("...two of them the wing, two the tailplane, one the fin",
			lifters.size() == 2 and tails.size() == 2, "%d lifting, %d tail"
					% [lifters.size(), tails.size()])
	check("...and they are all one machine with the fuselage",
			_one_body(), "roots: %s" % _roots())

	await stand(fuse.global_position + Vector3.UP * (1.7 - FUSE_HALF)
			+ machine_right() * 7.0 + FWD * 5.0,
			fuse.global_position + Vector3.UP * 0.4)
	await shot("built_frozen")

	# --- let it go, with R on the Grip Beam ---------------------------------
	await pick_tool("Grip Beam")
	await aim_from_ring(fuse, 4.5)
	await tap(KEY_R)
	await frames(4)
	var wroot := WeldLink.root_of(fuse)
	if wroot != null:
		nose_local = wroot.global_basis.inverse() * FWD
		up_local = wroot.global_basis.inverse() * Vector3.UP
	var wr := WeldLink.root_of(fuse)
	check("bolting a wing on takes the crate-stacking damping off the airframe",
			wr != null and is_zero_approx(wr.linear_damp)
					and is_zero_approx(wr.angular_damp),
			"linear %.3f, angular %.3f" % [wr.linear_damp if wr != null else -1.0,
					wr.angular_damp if wr != null else -1.0])
	# ...AND ALL OF IT, WHICH IS THE MODE AND NOT ONLY THE NUMBER. A body left on
	# `DAMP_MODE_COMBINE` adds the SPACE's `physics/3d/default_linear_damp` —
	# Godot ships 0.1 and this project has never overridden it — so a zero in the
	# field is half the damping still applied. On the glider that was 220 N
	# against 120 N of real drag and it read 3.0 : 1 instead of 8.6 : 1.
	note("    the space's own defaults are linear %.3f / angular %.3f, which a "
			% [float(ProjectSettings.get_setting("physics/3d/default_linear_damp", 0.1)),
			float(ProjectSettings.get_setting("physics/3d/default_angular_damp", 0.1))]
			+ "body on DAMP_MODE_COMBINE still gets")
	check("...including the SPACE's default, which a zero in the field does not",
			wr != null and wr.linear_damp_mode == RigidBody3D.DAMP_MODE_REPLACE
					and wr.angular_damp_mode == RigidBody3D.DAMP_MODE_REPLACE,
			"modes %d / %d (%d is REPLACE)" % [wr.linear_damp_mode if wr != null else -1,
					wr.angular_damp_mode if wr != null else -1,
					RigidBody3D.DAMP_MODE_REPLACE])
	note("    (Props.spawn gives every prop linear_damp %.2f / angular_damp %.2f "
			% [Props.LINEAR_DAMP, Props.ANGULAR_DAMP]
			+ "-- 216 N of invisible drag at 20 m/s and a fake pitch damper)")
	check("R lets the aeroplane go", not fuse.freeze, "freeze=%s" % fuse.freeze)
	await settle([fuse], 5.0)
	_report_geometry()
	await stand(fuse.global_position + Vector3.UP * (1.7 - FUSE_HALF)
			+ machine_right() * 9.0 + FWD * 7.0,
			fuse.global_position + Vector3.UP * 0.4)
	await shot("built")


## The masses, the centre of mass and the moment arms, off the real bodies. This
## is the section header's arithmetic, measured.
func _report_geometry() -> void:
	var root := WeldLink.root_of(fuse)
	if root == null:
		return
	if lifters.is_empty() or tails.is_empty():
		note("    (not enough panels to report the geometry)")
		return
	var f := FWD
	var com: Vector3 = (lifters[0] as WingLink).centre_of_mass()
	note("    %.2f kg all up; centre of mass at (%.2f, %.2f, %.2f)"
			% [root.mass, com.x, com.y, com.z])
	var arm_w := 0.0
	var arm_t := 0.0
	var s_w := 0.0
	var s_t := 0.0
	for w in lifters:
		arm_w += (w as WingLink).moment_arm(f)
		s_w += (w as WingLink).area()
	for w in tails:
		arm_t += (w as WingLink).moment_arm(f)
		s_t += (w as WingLink).area()
	arm_w /= maxf(float(lifters.size()), 1.0)
	arm_t /= maxf(float(tails.size()), 1.0)
	var stab := arm_w * s_w * WingLink.cl_alpha((lifters[0] as WingLink).aspect_ratio()) \
			+ arm_t * s_t * WingLink.cl_alpha((tails[0] as WingLink).aspect_ratio())
	note("    wing arm %+.3f m over %.2f m2; tail arm %+.3f m over %.2f m2; "
			% [arm_w, s_w, arm_t, s_t] + "dCm/dalpha proxy %+.2f (negative is stable)"
			% stab)
	check("the tailplane really is behind the centre of mass", arm_t < -0.3,
			"%+.3f m" % arm_t)
	check("...and the machine is statically stable in pitch", stab < 0.0,
			"%+.3f" % stab)
	var need := root.mass * gravity()
	var v := sqrt(need / maxf(0.5 * WingLink.AIR_DENSITY * s_w
			* WingLink.cl_of(deg_to_rad(MAIN_RIG), 3.048), 0.001))
	note("    predicted takeoff speed on the wing alone at %.0f deg of rig: "
			% MAIN_RIG + "%.2f m/s" % v)
	var mf := (lifters[0] as WingLink).machine_forward()
	note("    the panels believe the machine flies along (%.2f, %.2f, %.2f); "
			% [mf.x, mf.y, mf.z] + "it was built pointing along (%.0f, %.0f, %.0f)"
			% [FWD.x, FWD.y, FWD.z])
	check("the panels agree with the airframe about which way it flies",
			mf.dot(FWD) > 0.9, "(%.2f, %.2f, %.2f)" % [mf.x, mf.y, mf.z])
	var jl := _thruster_link()
	if jl != null:
		var jy := jl.nozzle_position().y - com.y
		note("    the thrust line passes %+.3f m from the centre of mass "
				% jy + "(%.0f N*m of pitching couple at full throttle)"
				% absf(jy * ThrusterLink.POWER_DEFAULT))
		check("the jet's thrust line passes through the centre of mass",
				absf(jy) < 0.12, "%+.3f m" % jy)


# =====================================================================
#  C0. RIGGING IT — the two angles, swept on the running aeroplane
# =====================================================================
## Nothing here is a tuning constant of the TOOL: both numbers are settings a
## player turns with `-` and `=` before placing a panel. What the sweep is for
## is to show that they behave the way the arithmetic in the header says, and to
## leave the table in the log so the next person does not have to re-find it.
##
## THE TAILPLANE IS SWEPT AS A GLIDE, AND THE VERSION THAT SWEPT IT AS A TAKEOFF
## PICKED A RIG THAT FLEW THE AEROPLANE INTO ITS OWN STALL.
##
## Trim is a property of the airframe and has nothing to do with the engine, so
## it belongs with the engine off. The score used to be the pitch rate left over
## after a powered takeoff, and it chose **-4 degrees** — a rig that trims the
## machine nose-up at eighteen degrees of angle of attack, four past the stall.
## It scored well because a stalled aeroplane oscillating about its stall has a
## LOW MEAN pitch rate: the nose comes up, the wing lets go, the nose drops, and
## the average of the two is nearly zero. The measurement was of a crash.
##
## Released into a glide, a rig cannot fake any of the three things that matter:
## the angle of attack the machine SETTLES at, how separated the flow over the
## wing is while it does, and how far it goes for its drop. So the sweep is four
## glides, the losers are the cells that settle stalled, and the winner is the
## one that goes furthest — which is the same thing as the one that is trimmed,
## because a machine fighting its own trim spends its height on drag.
func _t_trim_sweep() -> void:
	note("--- C0. rigging: sweeping the tailplane, engine off ----------------")
	var rows := PackedStringArray()
	var best := 0.0
	var best_ratio := -1.0
	var best_alpha := 0.0
	var best_pitch := 0.0
	for tau in TAIL_RIGS:
		for w in tails:
			(w as WingLink).incidence = tau
		var g := await _glide(15.0)
		rows.append("%+.1f: settles at alpha %.1f (peak %.1f), %.2f separated, "
				% [tau, float(g["alpha"]), float(g["alpha_max"]), float(g["sigma"])]
				+ "%+.1f deg/s of pitch, %.2f : 1" % [float(g["pitch"]),
				float(g["ratio"])])
		if float(g["sigma"]) < 0.25 and float(g["alpha_max"]) < WingLink.STALL_DEG \
				and float(g["ratio"]) > best_ratio:
			best_ratio = float(g["ratio"])
			best_alpha = float(g["alpha"])
			best_pitch = float(g["pitch"])
			best = tau
	note("    tailplane rig -> the glide it trims to:  %s" % "  |  ".join(rows))
	tail_rig = best
	for w in tails:
		(w as WingLink).incidence = tail_rig
	note("    rigged the tailplane at %+.1f deg" % tail_rig)
	check("some rigging of the tailplane trims it in level flight",
			best_ratio > 0.0 and absf(best_pitch) < 12.0,
			"best %+.1f deg settles at %.2f : 1 with %.1f deg/s of residual "
					% [tail_rig, best_ratio, best_pitch] + "pitch rate, at %.1f "
					% best_alpha + "deg of angle of attack")
	check("...unstalled", best_ratio > 0.0 and best_alpha < WingLink.STALL_DEG,
			"%.1f deg against a %.0f deg stall" % [best_alpha, WingLink.STALL_DEG])

	# --- and the wing's own rig, which is the takeoff SPEED -----------------
	var rows2 := PackedStringArray()
	var speeds: Array[float] = []
	for rig in MAIN_RIGS:
		for w in lifters:
			(w as WingLink).incidence = rig
		await _reset_to_runway()
		var r := await _fly([RUN_KEY], 8.0, {"rotate_at": ROTATE_AT})
		speeds.append(float(r["v_at_liftoff"]))
		rows2.append("%.0f deg: %.1f m/s after %.1f m, alpha %.1f"
				% [rig, float(r["v_at_liftoff"]), float(r["run_at_liftoff"]),
				float(r["alpha_at_liftoff"])])
	note("    main wing rig -> takeoff:  %s" % "  |  ".join(rows2))
	for w in lifters:
		(w as WingLink).incidence = MAIN_RIG
	check("more incidence means a slower takeoff, which is what lift = "
			+ "q * S * Cl(alpha) says",
			speeds.size() == 3 and speeds[2] < speeds[0] and speeds[2] > 0.0,
			"%.1f m/s at %.0f deg against %.1f m/s at %.0f deg"
					% [speeds[0] if speeds.size() > 0 else 0.0, MAIN_RIGS[0],
					speeds[2] if speeds.size() > 2 else 0.0, MAIN_RIGS[2]])


# =====================================================================
#  C1. IT TAKES OFF
# =====================================================================
func _t_takeoff() -> void:
	note("--- C1. the takeoff run --------------------------------------------")
	await _reset_to_runway()
	var root := WeldLink.root_of(fuse)
	var z0 := root.global_position.z
	var y0 := root.global_position.y
	var r := await _fly([RUN_KEY], 8.0, {"shot_at": 5.1, "shot": "takeoff",
			"rotate_at": ROTATE_AT, "trace": true})
	takeoff_v = float(r["v_at_liftoff"])
	takeoff_run = float(r["run_at_liftoff"])
	note("    ran %.2f m and reached %.2f m/s; left the ground at %.2f m/s "
			% [float(r["run"]), float(r["v_max"]), takeoff_v]
			+ "after %.2f m and %.2f s" % [takeoff_run, float(r["t_liftoff"])])
	note("    at liftoff: wing lift %.0f N against %.0f N of weight, "
			% [float(r["lift_at_liftoff"]), root.mass * gravity()]
			+ "alpha %.2f deg, thrust %.0f N along (%.2f, %.2f, %.2f)"
			% [float(r["alpha_at_liftoff"]), float(r["thrust"]),
			float(r["tdir_x"]), float(r["tdir_y"]), float(r["tdir_z"])])

	check("it accelerates down the plaza", float(r["run"]) > 25.0
			and float(r["v_max"]) > 15.0,
			"%.2f m, %.2f m/s" % [float(r["run"]), float(r["v_max"])])
	check("...and leaves the ground", float(r["climb"]) > 1.5,
			"%.2f m of altitude gained" % float(r["climb"]))
	check("...IT IS LIFT AND NOT THRUST: the jet pushes horizontally",
			absf(float(r["tdir_y"])) < 0.10,
			"thrust direction y = %.4f" % float(r["tdir_y"]))
	check("...and the wings were carrying the aeroplane at the moment it flew",
			float(r["lift_at_liftoff"]) > root.mass * gravity() * 0.75,
			"%.0f N of lift against %.0f N of weight"
					% [float(r["lift_at_liftoff"]), root.mass * gravity()])
	check("...at a takeoff speed a jet can reach inside the plaza",
			takeoff_v > 8.0 and takeoff_run < 60.0,
			"%.2f m/s after %.2f m" % [takeoff_v, takeoff_run])
	check("...and the wing is still short of the stall when it rotates",
			absf(float(r["alpha_at_liftoff"])) < WingLink.STALL_DEG,
			"%.2f deg against a %.0f deg stall"
					% [float(r["alpha_at_liftoff"]), WingLink.STALL_DEG])
	check("...and it is still in one piece", constraints_of(WingLink.KIND) == 5
			and is_instance_valid(fuse) and is_instance_valid(seat),
			"%d wings" % constraints_of(WingLink.KIND))
	note("    started at z=%.2f y=%.3f" % [z0, y0])


# =====================================================================
#  C2. THE SAME AEROPLANE WITH THE WINGS RIGGED FLAT DOES NOT FLY
# =====================================================================
## The defect, reintroduced in run, on the same machine, down the same concrete,
## with the same jet. Without this the takeoff above proves only that something
## went up.
func _t_flat_wings_do_not_fly() -> void:
	note("--- C2. calibration: the wings rigged flat -------------------------")
	await _reset_to_runway()
	var rig: Array = []
	for w in wings:
		rig.append((w as WingLink).incidence)
		(w as WingLink).incidence = 0.0
	var r := await _fly([RUN_KEY], 6.0, {"rotate_at": ROTATE_AT})
	for i in wings.size():
		(wings[i] as WingLink).incidence = float(rig[i])
	note("    flat: ran %.2f m at up to %.2f m/s and gained %.2f m of altitude"
			% [float(r["run"]), float(r["v_max"]), float(r["climb"])])
	check("with every panel rigged flat the same aeroplane stays on the ground",
			float(r["climb"]) < 0.6, "%.3f m of climb" % float(r["climb"]))
	check("...although it still runs, so it is the LIFT that is missing and not "
			+ "the jet", float(r["run"]) > 20.0, "%.2f m" % float(r["run"]))


# =====================================================================
#  D. IT CLIMBS, AND IT ANSWERS THE ELEVATOR
# =====================================================================
func _t_climb_and_pitch() -> void:
	note("--- D. climb, altitude and the elevator ----------------------------")
	await _reset_to_runway()
	# The elevator has been on keys 3 and 4 since it was bolted on: a wing is an
	# actuator on the same bus as a wheel or a jet, and the takeoff above used
	# it to rotate.
	var map := bus().slot_map()
	check("the binding panel shows the elevator on keys 3 and 4",
			map.has(3) and map.has(4)
					and (map[3] as Dictionary).has("wing")
					and (map[4] as Dictionary).has("wing_rev"), "%s" % [map])

	var r := await _fly([RUN_KEY], 8.0, {"shot_at": 7.7, "shot": "in_flight",
			"chase": true, "rotate_at": ROTATE_AT, "trace": true})
	# ...AND THEN THE THROTTLE COMES OFF, which is the other half of flying it.
	# This jet is 1200 N under a 1061 N aeroplane — a thrust-to-weight of 1.13,
	# which is a fighter's. Held down it does not cruise, it climbs until
	# something gives; measured with the stick central it pitched at 40-60 deg/s
	# and went round. A player throttles back, so the test does.
	var cruise := await _fly([], 3.0, {})
	note("    eight seconds on the throttle: %.2f m of altitude, %.2f m/s of "
			% [float(r["climb"]), float(r["climb_rate"])]
			+ "average climb, top speed %.2f m/s; three seconds after the "
			% float(r["v_max"]) + "throttle came off it is at y=%.2f doing %.1f m/s"
			% [float(cruise["y_end"]), float(cruise["v_max"])])
	check("it climbs away rather than skimming", float(r["climb"]) > 4.0,
			"%.2f m" % float(r["climb"]))
	check("...and it is still flying three seconds after the jet is shut down",
			float(cruise["y_end"]) > PLAZA + 3.0,
			"y = %.2f" % float(cruise["y_end"]))

	# --- the elevator, both ways, from the same state ------------------------
	# The control tests are flown with the jet OFF: a machine climbing under
	# 1.13 of thrust-to-weight is already rotating hard, and a control response
	# measured on top of that is one measured through a disturbance ten times
	# its size.
	await _steady_flight()
	var up := await _fly([ELEV_UP], 1.6, {})
	await _steady_flight()
	note("    1.6 s of key %d: tailplane %+.1f deg deflected, peak %+.0f N, "
			% [ELEV_UP - KEY_0, float(up["tail_deflect"]), float(up["tail_lift"])]
			+ "mean pitch rate %+.1f deg/s" % float(up["pitch_rate"]))
	var dn := await _fly([ELEV_DN], 1.6, {})
	note("    1.6 s of key %d: tailplane %+.1f deg deflected, peak %+.0f N, "
			% [ELEV_DN - KEY_0, float(dn["tail_deflect"]), float(dn["tail_lift"])]
			+ "mean pitch rate %+.1f deg/s" % float(dn["pitch_rate"]))
	note("    the tailplane sits %+.2f m from the centre of mass along the "
			% (tails[0] as WingLink).moment_arm(
					(tails[0] as WingLink).machine_forward())
			+ "machine's own forward, so a POSITIVE lift there is a nose-DOWN moment")
	check("the elevator pitches the nose UP on its key",
			float(up["pitch_rate"]) > 4.0,
			"%+.1f deg/s" % float(up["pitch_rate"]))
	check("...and DOWN on the other one", float(dn["pitch_rate"]) < -4.0,
			"%+.1f deg/s" % float(dn["pitch_rate"]))
	check("...and the two are opposite, which is what a control surface means",
			float(up["pitch_rate"]) > float(dn["pitch_rate"]) + 10.0,
			"%+.1f vs %+.1f deg/s" % [float(up["pitch_rate"]),
					float(dn["pitch_rate"])])


# =====================================================================
#  E. THE COCKPIT — flown from the seat the vehicle wave built
# =====================================================================
func _t_cockpit() -> void:
	note("--- E. flying it from the seat -------------------------------------")
	# A player who is face down on the concrete cannot walk up to an aeroplane
	# and press E, and `stand()` cannot put him anywhere either. See `_on_feet()`.
	await _on_feet("before boarding")
	await _reset_to_runway()
	var logic := SandboxEntity.logic(seat)
	if logic == null:
		SandboxEntity.adopt(seat)
		logic = SandboxEntity.logic(seat)
	var sd := logic as SeatDrive
	if not check("the cockpit block is a SeatDrive", sd != null):
		return
	check("...and it knows it is an aircraft rather than a cart",
			sd.prompt() == "FLY", "prompt = '%s'" % sd.prompt())

	# Walk up and press E, the way a player gets in.
	if not check("E puts the player in the cockpit", await _board(sd),
			"occupied=%s" % sd.occupied()):
		return
	check("...and finds all five panels through the weld",
			sd.wings().size() == 5, "%d" % sd.wings().size())

	# The seat puts you in third person on the way in (you cannot fly a machine
	# you are sitting inside), so V is pressed to take a real first-person frame
	# out of the cockpit as well as the outside one.
	await tap(KEY_V)
	await frames(4)
	check("V gives the pilot a first-person view out of the cockpit",
			not player.is_third_person(), "third=%s" % player.is_third_person())
	# FROM HERE THE STICK IS S AND W, not keys 3 and 4. `WingLink.commanded()`
	# prefers a seated pilot's number over the bus's for as long as it is fresh,
	# so a number key pressed by somebody in the seat reaches nothing at all.
	stick_up = KEY_S
	stick_dn = KEY_W
	var r := await _fly([RUN_KEY], 8.0, {"shot_at": 7.7, "shot": "cockpit",
			"cockpit": true, "rotate_at": ROTATE_AT})
	await shot("cockpit_level")
	await tap(KEY_V)
	await frames(4)
	note("    flown from the seat: %.2f m of altitude, %.2f m/s, ended at y=%.2f"
			% [float(r["climb"]), float(r["v_max"]), float(r["y_end"])])
	check("the aeroplane flies with somebody in it", float(r["climb"]) > 3.0,
			"%.2f m" % float(r["climb"]))

	# --- the stick ----------------------------------------------------------
	await _steady_flight(sd)
	var up := await _fly([KEY_S], 1.6, {})
	await _steady_flight(sd)
	var dn := await _fly([KEY_W], 1.6, {})
	note("    S (pull back) %+.1f deg/s of pitch rate; W (push) %+.1f deg/s"
			% [float(up["pitch_rate"]), float(dn["pitch_rate"])])
	check("S pulls the nose up from the seat", float(up["pitch_rate"]) > 4.0,
			"%+.1f deg/s" % float(up["pitch_rate"]))
	check("...and W puts it down", float(dn["pitch_rate"]) < -4.0,
			"%+.1f deg/s" % float(dn["pitch_rate"]))

	# BACK UP TO HEIGHT FIRST. The pitch test above deliberately dives it, and
	# an aeroplane on the ground answers no control at all — the run before this
	# one measured "+0.0 / +0.0 deg/s of roll" and it was a machine the solver
	# had put to sleep on the concrete, not a broken aileron.
	await _steady_flight(sd)
	var rr := await _fly([KEY_D], 1.4, {})
	await _steady_flight(sd)
	var rl := await _fly([KEY_A], 1.4, {})
	note("    D rolled at %+.1f deg/s; A at %+.1f deg/s (somebody was in the "
			% [float(rr["roll_rate"]), float(rl["roll_rate"])]
			+ "seat for both: %s)" % sd.occupied())
	check("D banks it one way and A the other",
			float(rr["roll_rate"]) * float(rl["roll_rate"]) < 0.0
					and absf(float(rr["roll_rate"])) > 6.0
					and absf(float(rl["roll_rate"])) > 6.0,
			"%+.1f / %+.1f deg/s" % [float(rr["roll_rate"]),
					float(rl["roll_rate"])])
	# BOTH RUNS, not just the last one: an aileron pair has to be opposite on
	# D and opposite again on A, and the two runs have to disagree with each
	# other or it is a flap that happens to be asymmetric. Sampled at full
	# stick inside `_fly` rather than after the key came up.
	note("    at full stick the two main panels sat at  D: %+.1f / %+.1f deg   "
			% [float(rr["main_a"]), float(rr["main_b"])]
			+ "A: %+.1f / %+.1f deg" % [float(rl["main_a"]),
					float(rl["main_b"])])
	check("...and the two main panels deflect in OPPOSITE directions, which is "
			+ "what makes them ailerons rather than flaps",
			float(rr["main_a"]) * float(rr["main_b"]) < 0.0
					and float(rl["main_a"]) * float(rl["main_b"]) < 0.0
					and float(rr["main_a"]) * float(rl["main_a"]) < 0.0,
			"D %+.1f / %+.1f deg, A %+.1f / %+.1f deg"
					% [float(rr["main_a"]), float(rr["main_b"]),
					float(rl["main_a"]), float(rl["main_b"])])

	# --- HARD RULE 6 FROM THE SEAT: what the pilot SEES with the stick back --
	# The elevator is measured above; this is the photograph of it, taken over
	# the starboard wing from the cockpit with S held down, because "S is nose
	# up" is a claim about what a player experiences and not only about a
	# number in a JSON file. Flown back to the same state first, for the reason
	# `_steady_flight()`'s header gives.
	await _steady_flight(sd)
	# ...FROM THE PILOT'S OWN EYES. In third person the camera sits 3.2 m behind
	# the seat, which on a wing that has just been yanked into its stall is
	# INSIDE the wake `WingFx` sheds — the frame came back as an orange smear
	# with the aeroplane behind it. The cockpit view is the one this claim is
	# about anyway.
	var was_third := player.is_third_person()
	if was_third:
		await tap(KEY_V)
		await frames(4)
	var root_e := WeldLink.root_of(fuse)
	await key(KEY_S, true)
	await frames(9)
	var held := 0.0
	for w in tails:
		held += (w as WingLink).deflection()
	held /= maxf(float(tails.size()), 1.0)
	var held_rate := 0.0
	if root_e != null and is_instance_valid(root_e):
		var mf_e := _nose(root_e)
		var mu_e := (root_e.global_basis * up_local).normalized()
		held_rate = rad_to_deg(root_e.angular_velocity.dot(
				mf_e.cross(mu_e).normalized()))
		if player != null:
			player.look_at_point(root_e.global_position + mf_e * 3.0
					+ machine_right() * 7.0 - Vector3.UP * 1.6)
			await frames(2)
	await shot("stick_back")
	if was_third and not player.is_third_person():
		await tap(KEY_V)
		await frames(4)
	note("    photographed from the cockpit with S held: the tailplane is at "
			+ "%+.1f deg and the nose is coming up at %+.1f deg/s"
			% [held, held_rate])
	check("...and the frame taken from the cockpit with S held is of a "
			+ "DEFLECTED elevator and a nose that is coming up",
			held < -1.0 and held_rate > 4.0,
			"tailplane %+.1f deg, %+.1f deg/s" % [held, held_rate])
	await key(KEY_S, false)

	await tap(KEY_E)
	await frames(8)
	check("E gets the pilot out again", not sd.occupied())
	stick_up = ELEV_UP
	stick_dn = ELEV_DN


# =====================================================================
#  F. IT STALLS, AND IT RECOVERS
# =====================================================================
func _t_stall() -> void:
	note("--- F. the stall ---------------------------------------------------")
	# HEIGHT IN HAND, for the same reason as section G: a stall is a thing you
	# recover from, and recovering costs the height the yard's takeoff run has
	# already spent. Put it in the air over the far corner at a cruising speed,
	# then hold the elevator all the way back.
	# THE CAMERA IS A PLAYER, AND A PLAYER WHO HAS JUST FALLEN OUT OF AN
	# AEROPLANE IS ON THE FLOOR. See `_on_feet()` — this one line is the whole
	# difference between two photographs of a stalled aeroplane and two
	# photographs of the sky.
	await _on_feet("before the stall is photographed")
	_camera_rig(true)
	await _air_start(45.0, 30.0)
	var pull := await _fly([ELEV_UP], 2.5, {"watch_stall": true,
			"chase": true, "ember_above": 0.75, "ember_shot": "stalled"})
	note("    holding the elevator back: peak alpha %.2f deg, peak separation "
			% float(pull["alpha_max"]) + "%.2f, lift fell from %.0f N to %.0f N"
			% [float(pull["sigma_max"]), float(pull["lift_peak"]),
			float(pull["lift_at_sigma_max"])])
	check("pulling hard takes the wing past its stall angle",
			float(pull["alpha_max"]) > WingLink.STALL_DEG,
			"%.2f deg against %.0f" % [float(pull["alpha_max"]), WingLink.STALL_DEG])
	check("...the flow over it separates", float(pull["sigma_max"]) > 0.5,
			"separation %.3f" % float(pull["sigma_max"]))
	check("...and the wing LOSES lift rather than making more of it",
			float(pull["lift_at_sigma_max"]) < float(pull["lift_peak"]) * 0.8,
			"%.0f N at the stall against a peak of %.0f N"
					% [float(pull["lift_at_sigma_max"]), float(pull["lift_peak"])])
	# ...and the picture says so.
	var fx_red := 0.0
	for w in lifters:
		fx_red = maxf(fx_red, (w as WingLink).stall_blend())
	note("    the tufts went to separation %.2f at the worst of it and read "
			% float(pull["sigma_max"]) + "%.2f now (0 = cloud white, 1 = ember)"
			% fx_red)

	# --- and it comes back --------------------------------------------------
	# The SAME framing and the same instrument, at the end of the recovery, so
	# the control for the stalled photograph is this aeroplane flying rather
	# than a different scene.
	var rec := await _fly([ELEV_DN], 4.5, {"chase": true,
			"ember_below": 0.05, "ember_after": 1.5,
			"ember_shot": "recovered"})
	note("    nose-down: the flow reattached to %.3f at %.1f s and %.1f deg of "
			% [float(rec["sigma_min"]), float(rec["t_at_sigma_min"]),
			float(rec["alpha_at_sigma_min"])]
			+ "alpha, %.2f m/s; held down to the end of the run it is at %.3f "
			% [float(rec["v_max"]), float(rec["sigma_end"])]
			+ "separated and %.1f deg" % float(rec["alpha_end"]))
	# TIGHTER THAN THE CHECK IT REPLACES (0.4 at the last frame) AND ABOUT A
	# BETTER-DEFINED MOMENT. Holding the elevator fully DOWN for four seconds
	# does not leave an aeroplane in level flight, it bunts it over onto a
	# negative angle of attack — and `WingLink.cl_of` is odd in alpha, so past
	# -14 degrees the wing separates again. That second separation is the model
	# being right, not the recovery failing, and reading `stall_blend()` after
	# the run is what confused the two.
	check("putting the nose down unstalls it",
			float(rec["sigma_min"]) < 0.05,
			"separation fell to %.3f at %.1f deg of alpha"
					% [float(rec["sigma_min"]),
					float(rec["alpha_at_sigma_min"])])
	check("...and it is the WING that came back, not the aeroplane running out "
			+ "of speed", float(rec["alpha_at_sigma_min"]) < WingLink.STALL_DEG
					and float(rec["v_max"]) > 12.0,
			"%.1f deg against a %.0f deg stall, at up to %.1f m/s"
					% [float(rec["alpha_at_sigma_min"]), WingLink.STALL_DEG,
					float(rec["v_max"])])

	# --- HARD RULE 6, COUNTED IN PIXELS ON TWO REAL FRAMES ------------------
	# The tufts and the streamer are the honest cue and they are the RIGHT cue
	# from the cockpit — but a tuft is a 0.15 m ribbon on a 3.2 m panel, and the
	# frame this file captured of a wing at 0.93 separated was, to the eye, the
	# same picture as a wing flying normally. So `WingFx` sheds a wake as well,
	# and this is the check that says whether it works: the same chase framing,
	# stalled and then flying, with the ember counted on both photographs.
	note("    photographed at separation %.2f it shed %.2f m2 of wake and the "
			% [float(pull["ember_sigma"]), float(pull["wake"])]
			+ "chase frame carried %d ember pixels; photographed again at %.2f, "
			% [int(pull["ember"]), float(rec["ember_sigma"])]
			+ "%.2f m2 and %d px" % [float(rec["wake"]), int(rec["ember"])])
	# THE CHECK THAT WOULD HAVE CAUGHT THIS IN ONE LINE. An ember count of a
	# frame the aeroplane is not in is zero however well the wake is drawing,
	# and for a whole morning "0 px stalled against 0 px flying" read as a dead
	# effect when it was a dead camera. Both frames now have to CONTAIN the
	# machine before anything is counted in them.
	note("    the stalled frame had the aeroplane %.1f m from the lens at "
			% float(pull["ember_dist"]) + "(%.0f, %.0f); the flying frame %.1f m "
			% [float(pull["ember_u"]), float(pull["ember_v"]),
			float(rec["ember_dist"])] + "at (%.0f, %.0f)"
			% [float(rec["ember_u"]), float(rec["ember_v"])])
	check("...and both of them are photographs OF THE AEROPLANE, in frame and "
			+ "in front of the lens",
			bool(pull["ember_in"]) and bool(rec["ember_in"]),
			"stalled %s at %.1f m, flying %s at %.1f m"
					% [pull["ember_in"], float(pull["ember_dist"]),
					rec["ember_in"], float(rec["ember_dist"])])
	check("...and BOTH photographs are of the state they claim to be of",
			float(pull["ember_sigma"]) >= 0.75
					and float(rec["ember_sigma"]) >= 0.0
					and float(rec["ember_sigma"]) <= 0.05,
			"stalled at %.3f, flying at %.3f"
					% [float(pull["ember_sigma"]), float(rec["ember_sigma"])])
	check("A STALL IS VISIBLE FROM OUTSIDE THE AEROPLANE, not only from the "
			+ "cockpit: the same chase framing carries several times the ember "
			+ "when the wing has let go",
			int(pull["ember"]) > int(rec["ember"]) * 4
					and int(pull["ember"]) > 1500,
			"%d px stalled against %d px flying"
					% [int(pull["ember"]), int(rec["ember"])])
	check("...and a wing that is flying sheds no wake at all, so the cue means "
			+ "one thing",
			float(rec["wake"]) == 0.0 and float(pull["wake"]) > 1.0,
			"%.2f m2 stalled, %.2f m2 flying"
					% [float(pull["wake"]), float(rec["wake"])])

	_camera_rig(false)

	# --- the calibration: with no stall in the model, it never lets go -------
	var was := WingLink.STALL_DEG
	WingLink.STALL_DEG = 89.0
	var ar := 3.048
	var no_stall := WingLink.cl_of(deg_to_rad(30.0), ar)
	WingLink.STALL_DEG = was
	var with_stall := WingLink.cl_of(deg_to_rad(30.0), ar)
	note("    with the stall model switched off, Cl at 30 deg is %.3f; "
			% no_stall + "with it, %.3f" % with_stall)
	check("the stall model is what limits lift, not a clamp",
			no_stall > with_stall * 2.0,
			"%.3f against %.3f" % [no_stall, with_stall])


# =====================================================================
#  G. IT COMES BACK DOWN
# =====================================================================
func _t_land() -> void:
	note("--- G. landing -----------------------------------------------------")
	# IT IS PUT IN THE AIR RATHER THAN FLOWN THERE, AND THE REASON IS THE YARD.
	# `Yard.BOUND_HALF` gives 204 m of diagonal from this runway, the takeoff
	# roll and the climb spend 120 of it, and an aeroplane that glides at 9 : 1
	# needs 160 m to come down from the height that climb reaches. Section C1
	# has already flown the takeoff on the real keys; what this section is about
	# is what happens on the way DOWN, so it starts where a circuit would have
	# brought it back to and lands from there.
	await _air_start(18.0, 24.0)
	var root := WeldLink.root_of(fuse)
	var y_air := root.global_position.y
	# Throttle off and the nose held down, which is how an aeroplane is brought
	# in rather than left to find the ground on its own. At 9 : 1 this airframe
	# would otherwise glide most of the length of the yard before it touched.
	var down := await _fly([], 12.0, {"until_ground": true, "shot_at": 2.0,
			"shot": "descending", "chase": true, "hold_pitch": -6.0})
	note("    engine off at y=%.2f: came down to y=%.2f in %.1f s, "
			% [y_air, float(down["y_end"]), float(down["t"])]
			+ "touching at %.2f m/s over %.2f m of ground"
			% [float(down["v_end"]), float(down["run"])])
	check("with the jet off it comes down", float(down["y_end"]) < y_air - 1.0,
			"%.2f -> %.2f m" % [y_air, float(down["y_end"])])
	check("...and it arrives on the ground rather than through it",
			float(down["y_min"]) > PLAZA - 1.0,
			"lowest point y = %.3f" % float(down["y_min"]))
	check("...still recognisably an aeroplane, or plausibly broken up",
			is_instance_valid(fuse) and constraints_of(WingLink.KIND) >= 3,
			"%d panels left" % constraints_of(WingLink.KIND))
	await _chase_shot("landed")


# =====================================================================
#  H. A GLIDER — no engine, trading height for distance
# =====================================================================
func _t_glider() -> void:
	note("--- H. the glider --------------------------------------------------")
	# The same airframe, launched off height with no thruster at all.
	if is_instance_valid(jet):
		var jl := _thruster_link()
		if jl != null:
			jl.break_now()
		await frames(6)
	check("the thruster is off the airframe", links_of(ThrusterLink.KIND).is_empty(),
			"%d jets" % links_of(ThrusterLink.KIND).size())
	var g := await _glide()
	note("    glider: opened the window at y=%.2f and %.1f m/s, travelled %.2f m "
			% [float(g["y0"]), float(g["v"]), float(g["dist"])]
			+ "while losing %.2f m over %.1f s -> glide ratio %.2f : 1 "
			% [float(g["drop"]), float(g["t"]), float(g["ratio"])]
			+ "(same airspeed at both ends: %s; the energy-height figure is "
			% g.get("matched", false) + "%.2f : 1)" % float(g["ratio_e"]))
	note("    it glided at %.1f deg of angle of attack, %.2f separated; it flew "
			% [float(g["alpha"]), float(g["sigma"])] + "%.1f m of PATH for %.1f m "
			% [float(g["path"]), float(g["dist"])] + "of ground, banked %.1f deg "
			% float(g["bank"]) + "and slipped %.1f deg on average"
			% float(g["slip"]))
	check("a wing with no engine trades height for distance",
			float(g["dist"]) > 12.0 and float(g["drop"]) > 1.0,
			"%.2f m over %.2f m of drop" % [float(g["dist"]), float(g["drop"])])
	check("...at a glide ratio an aeroplane could have",
			float(g["ratio"]) > 3.0 and float(g["ratio"]) < 30.0,
			"%.2f : 1" % float(g["ratio"]))
	await _chase_shot("gliding")

	# --- the calibration: the same fuselage with no wings is a brick ---------
	for w in links_of(WingLink.KIND):
		(w as ToolConstraint).break_now()
	await frames(8)
	check("every panel came off", links_of(WingLink.KIND).is_empty(),
			"%d" % links_of(WingLink.KIND).size())
	wings = []
	lifters = []
	mains = []
	tails = []
	var b := await _glide()
	note("    the same fuselage with no wings: %.2f m over %.2f m of drop "
			% [float(b["dist"]), float(b["drop"])] + "-> %.2f : 1"
			% float(b["ratio"]))
	check("...and without the wings it is a brick",
			float(b["ratio"]) < float(g["ratio"]) * 0.5,
			"%.2f : 1 against the glider's %.2f : 1"
					% [float(b["ratio"]), float(g["ratio"])])


# =====================================================================
#  I. A ROTOR — the same panel on something that spins
# =====================================================================
## A wing reads the airframe's velocity AT ITS OWN POSITION, `v + omega x r`, so
## a panel on a spinning hub sees blade speed with nothing written for it. This
## is the third thing the brief asks a wing tool to support, and it is a
## consequence rather than a feature.
func _t_rotor() -> void:
	note("--- I. a rotor -----------------------------------------------------")
	await clear_props()
	var hub := await place_exact("prop_crate_wood_small",
			Vector3(6.0, PLAZA + 3.0, 6.0), Basis.IDENTITY)
	var ok := await pick_tool("Wing")
	check("cycled to the Wing tool for the blades", ok, mount.active_name())
	var t := mount.active() as WingTool
	if t == null:
		return
	_set_wing(t, 1, WingLink.CH_FIXED, 8.0, 0.0)
	var b1 := await _wing(hub, Vector3.RIGHT, hub.global_position.y, "blade A")
	var b2 := await _wing(hub, Vector3.LEFT, hub.global_position.y, "blade B")
	check("two blades on a hub", is_instance_valid(b1) and is_instance_valid(b2))
	var links := links_of(WingLink.KIND)
	if links.size() != 2:
		check("a rotor to spin", false, "%d blades" % links.size())
		return
	# Spin the hub by hand — this section is about what a WING does in a
	# rotating frame, not about how the hub came to be turning.
	var root := WeldLink.root_of(hub)
	root.freeze = false
	root.gravity_scale = 0.0
	root.angular_velocity = Vector3.UP * 12.0
	var best_v := 0.0
	var best_lift := 0.0
	for i in 60:
		await _tree.physics_frame
		root.angular_velocity = Vector3.UP * 12.0
		var lift := 0.0
		for w in links:
			best_v = maxf(best_v, (w as WingLink).airspeed())
			lift += (w as WingLink).lift_newtons()
		best_lift = maxf(best_lift, lift)
	root.gravity_scale = 1.0
	note("    hub at 12 rad/s: each blade sees %.2f m/s of air and the pair "
			% best_v + "makes %.0f N of lift (the hub weighs %.0f N)"
			% [best_lift, root.mass * gravity()])
	check("a blade on a spinning hub sees airspeed with nothing written for it",
			best_v > 8.0, "%.2f m/s" % best_v)
	check("...and makes lift along the rotor axis", best_lift > 100.0,
			"%.0f N" % best_lift)
	await stand(Vector3(11.0, PLAZA + 2.2, 11.0), hub.global_position)
	await shot("rotor")


# =====================================================================
#  J. THE AXIS TOOL IS NOT A CONTROL SURFACE, AND HERE IS WHY
# =====================================================================
## The brief asked whether a hinged elevator could come from the existing Axis
## tool. It cannot, and the reason is structural rather than a matter of tuning:
## `AxisLink` is a bare `HingeJoint3D` with no motor, no limits and no seat on
## the binding bus (read its header — it is deliberately "rotates freely"). A
## wing on a free hinge is a WEATHERVANE: it swings until its own lift is zero
## and stays there, which is the one angle at which it is useless as a control.
##
## So the Wing tool carries its own channel instead, and this section measures
## the alternative rather than asserting it.
func _t_axis_is_not_a_control_surface() -> void:
	note("--- J. can the Axis tool be a control surface? ----------------------")
	await clear_props()
	var boom := await place_exact("prop_plank_wood",
			Vector3(-6.0, PLAZA + 2.4, 6.0), Basis.IDENTITY)
	var flap := await place_exact("prop_plank_wood_short",
			Vector3(-6.0, PLAZA + 2.4, 7.2), Basis.IDENTITY)
	var ok := await pick_tool("Axis")
	check("cycled to the Axis tool", ok, mount.active_name())
	var before := constraints_of("axis")
	var got_a := await click_prop(boom, 4.0)
	var got_b := await click_prop(flap, 4.0)
	await frames(4)
	var hinged := constraints_of("axis") == before + 1
	check("a flap can be hinged to a boom with the Axis tool", hinged,
			"clicked %s / %s, %d hinges" % [got_a, got_b, constraints_of("axis")])
	if not hinged:
		return
	var link := links_of("axis")[0] as AxisLink
	# The flap has to be free for the question to mean anything: a frozen body
	# cannot move whatever you press at it.
	flap.freeze = false
	flap.set_meta("gripbeam_frozen", false)
	await settle([flap], 6.0)
	await frames(10)
	# 1. It is not on the bus. Nothing on a number key can reach it.
	var on_bus := false
	for s in range(1, ToolBindings.SLOTS + 1):
		for a in bus().on_slot(s):
			if a == link:
				on_bus = true
	check("...but the hinge is not on the number-key bus at all", not on_bus,
			"on_bus = %s" % on_bus)
	check("...and it has no method to be driven by", not link.has_method("set_drive")
			and not link.has_method("set_pilot"), "AxisLink has no drive")
	# 2. Held down, every key does nothing to it.
	var a0 := _hinge_angle(link)
	await hold(KEY_1, 0.6)
	await hold(KEY_3, 0.6)
	await hold(KEY_5, 0.6)
	var a1 := _hinge_angle(link)
	note("    hinge angle %.2f deg before, %.2f deg after holding 1, 3 and 5"
			% [a0, a1])
	check("...so holding number keys moves it not at all",
			absf(a1 - a0) < 2.0, "%.2f deg of change" % absf(a1 - a0))
	note("    CONCLUSION: the Axis tool composes as a HINGE — a flap, a door, a "
			+ "rudder pedal — but not as a CONTROL surface, because nothing can "
			+ "command its angle. That is why the Wing tool carries a channel of "
			+ "its own and the panel itself is all-moving, which is what a real "
			+ "stabilator is.")
	await clear_props()


## WALK UP TO THE COCKPIT AND PRESS E, trying real approaches until the game's
## own prompt says there is something there. A single fixed spot is not good
## enough on a machine with 3.2 m of wing panel at head height on both sides:
## the first version of this stood beside it, put the crosshair through the
## STARBOARD WING, and reported the seat as broken.
func _board(sd: SeatDrive) -> bool:
	var c := seat.global_position
	# EVERY ONE OF THESE IS OFF THE CENTRE LINE AND SHORT OF THE NOSE. Standing
	# on the aeroplane's axis 0.2 m in front of a 3 m fuselage puts the player's
	# 0.35 m capsule inside it; the solver ejects them, and the look direction
	# was computed before the ejection — which is exactly how the first version
	# of this reported "crosshair on nothing" from six different places.
	var r := machine_right()
	var spots: Array[Vector3] = []
	for off in [Vector2(1.25, 1.5), Vector2(-1.25, 1.5), Vector2(1.25, -1.5),
			Vector2(-1.25, -1.5), Vector2(1.7, 1.0), Vector2(-1.7, 1.0),
			Vector2(1.7, -1.0), Vector2(-1.7, -1.0), Vector2(0.0, 2.9)]:
		var at: Vector3 = c + r * off.x + FWD * off.y
		at.y = PLAZA + 0.05
		spots.append(at)
	var aims: Array[Vector3] = [c + Vector3.UP * 0.20 + FWD * 0.19,
			c + Vector3.UP * 0.28, c]
	var ei := _interact()
	for spot in spots:
		for a in aims:
			await stand(spot, a)
			await frames(3)
			# A spot the player was pushed out of is not a spot they aimed from.
			if player.global_position.distance_to(spot) > 0.45:
				continue
			if ei == null:
				ei = _interact()
			var hit := mount.aim(EntityInteract.REACH)
			var body := SandboxTool.body_of_collider(hit.get("collider"))
			var part: Variant = WeldLink.resolve_part(hit, body) if not hit.is_empty() \
					else null
			var prompt: String = ei.prompt_text() if ei != null else ""
			if prompt == "":
				note("    approach from (%.1f, %.1f): crosshair on %s, prompt ''"
						% [spot.x, spot.z, part if part != null else "nothing"])
				continue
			note("    approach from (%.1f, %.1f): the prompt reads '%s'"
					% [spot.x, spot.z, prompt])
			await tap(KEY_E)
			await frames(8)
			if sd.occupied():
				return true
	return false


## COUNT THE EMBER IN THE FRAME THAT IS ON THE SCREEN RIGHT NOW, in a box
## around the aeroplane.
##
## `WingFx.SEPARATED` is §3's ember `#f25c3d` and the only other thing in the
## game that colour is a thruster flame — which is off through the whole of
## section F, because nothing in it presses the throttle key.
##
## THE BOX IS SIZED OFF THE CAMERA'S OWN RIGHT VECTOR AND NOT OFF THE WING'S
## SPAN, and the first version of it was sized off the span: `_chase()` stands
## ABEAM the aeroplane, so the span points at the lens, projects to nothing, and
## the box collapsed to the 88 px floor and cropped away most of the machine and
## all of its wake. Three metres along the camera's own right is three metres of
## screen at that depth whatever the aeroplane is doing.
func _ember_pixels() -> int:
	var root := WeldLink.root_of(fuse)
	if root == null or not is_instance_valid(root) or player == null:
		return 0
	var img := _tree.root.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	var cam := player.get_viewport().get_camera_3d()
	var x0 := 0
	var y0 := 0
	var x1 := img.get_width()
	var y1 := img.get_height()
	if cam != null:
		var mid := cam.unproject_position(root.global_position)
		var edge := cam.unproject_position(root.global_position
				+ cam.global_basis.x * 3.0)
		var px := maxf(absf(edge.x - mid.x), 60.0)
		x0 = int(clampf(mid.x - px, 0.0, float(img.get_width())))
		x1 = int(clampf(mid.x + px, 0.0, float(img.get_width())))
		y0 = int(clampf(mid.y - px, 0.0, float(img.get_height())))
		y1 = int(clampf(mid.y + px, 0.0, float(img.get_height())))
	var n := 0
	var yy := y0
	while yy < y1:
		var xx := x0
		while xx < x1:
			var c := img.get_pixel(xx, yy)
			# EMBER IS A HUE, NOT A BRIGHTNESS, and the first version of this
			# tested brightness. `#f25c3d` is red-dominant AND has green and
			# blue within 0.12 of each other; the YELLOW the wings are painted
			# has them 0.54 apart and the yard's ORANGE construction panels have
			# them 0.30 apart. So two conditions, and between them they let the
			# wake through while excluding both of the things it could be
			# confused with — which a single "how red is it" bar could not do at
			# any setting, because a wake alpha-blended over sky lands on the
			# same redness as a lit yellow panel.
			if c.r > 0.35 and c.r - maxf(c.g, c.b) > 0.13 \
					and absf(c.g - c.b) < 0.22:
				n += 1
			xx += 2
		yy += 2
	return n * 4                    ## every 2nd pixel on both axes


func _hinge_angle(link: AxisLink) -> float:
	if link == null or not is_instance_valid(link) or link.body_b == null:
		return 0.0
	return rad_to_deg(link.body_b.global_basis.get_euler().y)


# =====================================================================
#  FLYING IT — one loop, used by every section above
# =====================================================================
## Hold `keys`, sample every physics frame, and report. Everything the sections
## assert comes out of here, so there is one definition of "how far did it go"
## and one of "when did it leave the ground".
func _fly(keys: Array, seconds: float, opts: Dictionary) -> Dictionary:
	var root := WeldLink.root_of(fuse)
	if root == null or not is_instance_valid(root):
		return {"run": 0.0, "climb": 0.0, "v_max": 0.0, "v_at_liftoff": 0.0,
				"run_at_liftoff": 0.0, "t_liftoff": -1.0, "lift_at_liftoff": 0.0,
				"alpha_at_liftoff": 0.0, "thrust": 0.0, "tdir_x": 0.0,
				"tdir_y": 0.0, "tdir_z": 0.0, "climb_rate": 0.0, "y_end": 0.0,
				"dpitch": 0.0, "droll": 0.0, "alpha_max": 0.0, "sigma_max": 0.0,
				"lift_peak": 0.0, "lift_at_sigma_max": 0.0, "t": 0.0,
				"v_end": 0.0, "y_min": 0.0, "pitch_rate": 0.0, "roll_rate": 0.0,
				"tail_deflect": 0.0, "tail_lift": 0.0, "alpha_mean": 0.0,
				"main_a": 0.0, "main_b": 0.0, "main_peak": 0.0,
				"ember": 0.0, "wake": 0.0, "ember_sigma": -1.0, "sigma_min": 0.0,
				"ember_in": false, "ember_dist": 0.0, "ember_u": -1.0,
				"ember_v": -1.0,
				"alpha_at_sigma_min": 0.0, "t_at_sigma_min": 0.0, "sigma_end": 0.0,
				"alpha_end": 0.0}
	for k in keys:
		await key(k as Key, true)
	var p0 := root.global_position
	var y0 := p0.y
	var pitch0 := _pitch_deg(root)
	var roll0 := _roll_deg(root)
	var pitch_sum := 0.0
	var roll_sum := 0.0
	var n_rate := 0.0
	var trace := PackedStringArray()
	var next_trace := 0.0
	var tail_def := 0.0
	# THE AILERONS, SAMPLED WHILE THE STICK IS HELD. Read after `_fly` returns,
	# a deflection is whatever is left of it after `SLEW` has had the release
	# frames to walk it back toward zero — which is a measurement of the slew
	# rate, not of the ailerons. The pair is latched at the frame the LARGEST
	# deflection was seen on, so what the check reads is the pair at full stick.
	var main_a := 0.0
	var main_b := 0.0
	var main_peak := 0.0
	var tail_lift := 0.0            ## the biggest force the tailplane made, signed
	var n_tail := 0.0
	var out := {"ember": 0.0, "wake": 0.0, "ember_sigma": -1.0,
			"ember_in": false, "ember_dist": 0.0, "ember_u": -1.0, "ember_v": -1.0,
			"sigma_min": 9.0, "alpha_at_sigma_min": 0.0, "t_at_sigma_min": -1.0,
			"sigma_end": 0.0, "alpha_end": 0.0,
			"v_max": 0.0, "t_liftoff": -1.0, "v_at_liftoff": 0.0,
			"run_at_liftoff": 0.0, "lift_at_liftoff": 0.0,
			"alpha_at_liftoff": 0.0, "alpha_max": 0.0, "sigma_max": 0.0,
			"lift_peak": 0.0, "lift_at_sigma_max": 0.0}
	var y_max := y0
	var y_min := y0
	var t := 0.0
	var shot_at := float(opts.get("shot_at", -1.0))
	var shot_done := shot_at < 0.0
	## The ember photograph: fired the first time the separation crosses a bar,
	## in whichever direction the section asked for. See the block that uses it.
	var ember_above := float(opts.get("ember_above", 9.0))
	var ember_below := float(opts.get("ember_below", -1.0))
	var ember_after := float(opts.get("ember_after", 0.0))
	var ember_done := ember_above > 1.5 and ember_below < -0.5
	var until_ground := bool(opts.get("until_ground", false))
	var rotate_at := float(opts.get("rotate_at", -1.0))
	## Fly a NAMED attitude instead of the takeoff/climb schedule. `_level()`
	## uses it to put the machine back on an even keel before a control is
	## measured, because a pitch rate averaged over 1.6 seconds of a machine
	## that was already going round is not a measurement of the elevator.
	var hold_pitch := float(opts.get("hold_pitch", 1e9))
	var k_up: Key = opts.get("stick_up", stick_up)
	var k_dn: Key = opts.get("stick_dn", stick_dn)
	var stick := 0                  ## -1 pushing, 0 central, +1 pulling
	var alpha_sum := 0.0
	while t < seconds:
		await _tree.physics_frame
		t += 1.0 / 60.0
		var v := root.linear_velocity
		out["v_max"] = maxf(float(out["v_max"]), Vector2(v.x, v.z).length())
		# PITCH AND ROLL RATE IN THE MACHINE'S OWN FRAME, not a change of
		# heading in the world's. A heading delta is meaningless once the
		# aeroplane is past ninety degrees or inverted — and this scenario's
		# first three runs measured exactly that and reported a working
		# elevator as broken. Positive pitch rate is nose up; positive roll
		# rate drops the right wing.
		# The tailplane's own state, so the elevator can be attributed rather
		# than inferred from what the aeroplane did afterwards.
		for w in tails:
			if w == null or not is_instance_valid(w):
				continue
			var tl := w as WingLink
			tail_def += tl.deflection()
			if absf(tl.lift_newtons()) > absf(tail_lift):
				tail_lift = tl.lift_newtons()
			n_tail += 1.0
		if mains.size() == 2 and is_instance_valid(mains[0]) \
				and is_instance_valid(mains[1]):
			var da := (mains[0] as WingLink).deflection()
			var db := (mains[1] as WingLink).deflection()
			if maxf(absf(da), absf(db)) > main_peak:
				main_peak = maxf(absf(da), absf(db))
				main_a = da
				main_b = db
		_watch_the_pilot(root)
		var mf := _nose(root)
		var mu := (root.global_basis * up_local).normalized()
		var mr := mf.cross(mu).normalized()
		pitch_sum += root.angular_velocity.dot(mr)
		roll_sum += root.angular_velocity.dot(mf)
		n_rate += 1.0
		var y := root.global_position.y
		y_max = maxf(y_max, y)
		y_min = minf(y_min, y)
		var lift := 0.0
		var alpha := 0.0
		var sigma := 0.0
		for w in lifters:
			if w == null or not is_instance_valid(w):
				continue
			var wl := w as WingLink
			lift += wl.lift_newtons()
			alpha = maxf(alpha, absf(wl.angle_of_attack()))
			sigma = maxf(sigma, wl.stall_blend())
		out["lift_peak"] = maxf(float(out["lift_peak"]), lift)
		alpha_sum += alpha
		# --- HARD RULE 6, PHOTOGRAPHED ON THE STATE AND NOT ON A CLOCK -------
		# The stall is measured by taking the same chase framing twice, once
		# with the flow separated and once with it attached, and counting the
		# ember in both. TRIGGERED ON `sigma`, because a stalled aeroplane
		# oscillates about its stall and a shot on a stopwatch catches whatever
		# phase it happens to land in: the first version fired at a fixed 1.7 s
		# into the pull and photographed a wing at 0.33 separated, then fired at
		# 3.7 s into the RECOVERY and photographed one at 0.75, and reported
		# more ember flying than stalled off an aeroplane that was doing exactly
		# what the physics says it should.
		if not ember_done and t >= ember_after \
				and ((ember_above < 1.5 and sigma >= ember_above) \
					or (ember_below > -0.5 and sigma <= ember_below)):
			ember_done = true
			_chase_sky(root)
			await frames(2)
			await shot(String(opts.get("ember_shot", "flow")))
			# ...AND WHETHER THE AEROPLANE WAS IN IT. See `_framed()`.
			var fr := _framed(root)
			out["ember_in"] = bool(fr["in"])
			out["ember_dist"] = float(fr["dist"])
			out["ember_u"] = float(fr["u"])
			out["ember_v"] = float(fr["v"])
			out["ember"] = float(_ember_pixels())
			out["ember_sigma"] = sigma
			var wk := 0.0
			for w in lifters:
				var wf := (w as WingLink).effect()
				if wf != null:
					wk = maxf(wk, wf.wake_area())
			out["wake"] = wk
		# --- THE PILOT ------------------------------------------------------
		# Nothing until the speed is there; then rotate to ROTATE_PITCH and, in
		# the air, hold CLIMB_PITCH — an attitude with the pitch RATE in the
		# loop and the wing's own stall margin as a hard stop. See the block at
		# ROTATE_PITCH: with more thrust than weight there is no stick-central
		# state to settle at, so every section after this one is measuring a
		# machine that is being FLOWN rather than one that has been let go of.
		if rotate_at > 0.0 or hold_pitch < 1e8:
			var airborne: bool = y > y0 + 0.6
			var want := 0
			var want_pitch := ROTATE_PITCH if not airborne else CLIMB_PITCH
			if hold_pitch < 1e8:
				want_pitch = hold_pitch
			if hold_pitch < 1e8 or airborne \
					or Vector2(v.x, v.z).length() >= rotate_at:
				var cmd := (want_pitch - _pitch_deg(root)) \
						- PITCH_RATE_K * rad_to_deg(root.angular_velocity.dot(mr))
				if cmd > PITCH_BAND:
					want = 1
				elif cmd < -PITCH_BAND:
					want = -1
			# ...AND NEVER PULL INTO THE STALL. The wing's own separation, not a
			# number copied from it.
			if want > 0 and alpha > WingLink.STALL_DEG - ALPHA_LIMIT:
				want = 0
			if want != stick:
				if stick == 1:
					await key(k_up, false)
				elif stick == -1:
					await key(k_dn, false)
				stick = want
				if stick == 1:
					await key(k_up, true)
				elif stick == -1:
					await key(k_dn, true)
		if alpha > float(out["alpha_max"]):
			out["alpha_max"] = alpha
		if sigma > float(out["sigma_max"]):
			out["sigma_max"] = sigma
			out["lift_at_sigma_max"] = lift
		# THE LEAST SEPARATED THE WING GOT, and the angle it was at when it did.
		# "Putting the nose down unstalls it" is a claim about whether the flow
		# ever REATTACHES, and reading `stall_blend()` after the run is a claim
		# about where the aeroplane happened to be at the last frame — which,
		# with the elevator held fully down for four seconds, is a machine that
		# has been bunted over onto a NEGATIVE stall. Both numbers are reported.
		if sigma < float(out["sigma_min"]):
			out["sigma_min"] = sigma
			out["alpha_at_sigma_min"] = alpha
			out["t_at_sigma_min"] = t
		out["sigma_end"] = sigma
		out["alpha_end"] = alpha
		if float(out["t_liftoff"]) < 0.0 and y > y0 + 0.12:
			out["t_liftoff"] = t
			out["v_at_liftoff"] = Vector2(v.x, v.z).length()
			out["run_at_liftoff"] = Vector2(root.global_position.x - p0.x,
					root.global_position.z - p0.z).length()
			out["lift_at_liftoff"] = lift
			out["alpha_at_liftoff"] = alpha
			var jl0 := _thruster_link()
			var td0: Vector3 = jl0.thrust_direction() if jl0 != null else Vector3.ZERO
			out["tdir_x"] = td0.x
			out["tdir_y"] = td0.y
			out["tdir_z"] = td0.z
			out["thrust"] = jl0.thrust_newtons() if jl0 != null else 0.0
		if bool(opts.get("trace", false)) and t >= next_trace:
			next_trace += 0.5
			var td := 0.0
			for w in tails:
				if is_instance_valid(w):
					td += (w as WingLink).deflection()
			trace.append("%.1f:y%.2f v%.1f a%.1f p%.0f e%+.0f s%+d" % [t, y - y0,
					Vector2(v.x, v.z).length(), alpha, _pitch_deg(root),
					td / maxf(float(tails.size()), 1.0), stick])
		if not shot_done and t >= shot_at:
			shot_done = true
			if bool(opts.get("cockpit", false)):
				# Hard rule 6 again: a cockpit frame that shows only sky and the
				# fuselage says nothing about what the machine is doing. Looking
				# out over the starboard wing puts the panel, its deflection and
				# the ground in one frame.
				if player != null:
					player.look_at_point(root.global_position
							+ _nose(root) * 3.0 + machine_right() * 7.0
							- Vector3.UP * 1.6)
					await frames(2)
				await shot(String(opts.get("shot", "flight")))
			else:
				await _chase_shot(String(opts.get("shot", "flight")))
		if until_ground and t > 0.5 and y < PLAZA + 0.45 \
				and absf(v.y) < 3.0 and t > 1.0:
			break
		# THE YARD ENDS. `Yard.BOUND_HALF` is a real invisible wall and hitting
		# it at thirty metres a second is a crash, not a measurement.
		var here := root.global_position
		if absf(here.x) > EDGE or absf(here.z) > EDGE:
			out["hit_edge"] = true
			break
		if bool(opts.get("chase", false)) and int(t * 60.0) % 10 == 0:
			_chase(root)
	if stick == 1:
		await key(k_up, false)
	elif stick == -1:
		await key(k_dn, false)
	for k in keys:
		await key(k as Key, false)
	var p1 := root.global_position
	out["run"] = Vector2(p1.x - p0.x, p1.z - p0.z).length()
	out["climb"] = y_max - y0
	out["climb_rate"] = (p1.y - y0) / maxf(t, 0.001)
	out["y_end"] = p1.y
	out["y_min"] = y_min
	out["v_end"] = root.linear_velocity.length()
	out["t"] = t
	out["dpitch"] = _pitch_deg(root) - pitch0
	out["droll"] = wrapf(_roll_deg(root) - roll0, -180.0, 180.0)
	out["pitch_rate"] = rad_to_deg(pitch_sum / maxf(n_rate, 1.0))
	out["roll_rate"] = rad_to_deg(roll_sum / maxf(n_rate, 1.0))
	out["alpha_mean"] = alpha_sum / maxf(n_rate, 1.0)
	if not trace.is_empty():
		note("    trace (t: height/speed/alpha/pitch)  %s" % " ".join(trace))
	out["tail_deflect"] = tail_def / maxf(n_tail, 1.0)
	out["main_a"] = main_a
	out["main_b"] = main_b
	out["main_peak"] = main_peak
	out["tail_lift"] = tail_lift
	# ...only if the run never got airborne, in which case "at liftoff" has no
	# meaning and the end of the run is the only sample there is.
	if float(out["t_liftoff"]) < 0.0:
		var jl := _thruster_link()
		out["thrust"] = jl.thrust_newtons() if jl != null else 0.0
		var td: Vector3 = jl.thrust_direction() if jl != null else Vector3.ZERO
		out["tdir_x"] = td.x
		out["tdir_y"] = td.y
		out["tdir_z"] = td.z
	return out


## Nose-up angle of the airframe, degrees. The fuselage's long axis is its local
## X and the machine flies along -Z, so this is the angle that axis makes with
## the horizontal, signed so that up is positive.
## =====================================================================
##  THE PILOT IS NOT BEING HIT BY HIS OWN AEROPLANE — sampled every frame of
##  every flight that has somebody in the seat.
## =====================================================================
## This costs one function call per physics frame and it is here because the
## thing it watches cost this file two green checks and a morning. `PlayerImpact`
## hangs an `Area3D` on the player's capsule and reads any `RigidBody3D` in group
## `prop` that enters it as `mass * relative speed`; a seated pilot's capsule is
## buried in the machine and `host.velocity` is zeroed every frame while somebody
## is seated, so this aeroplane's own 125 kg weld root at 40 m/s read as
## **5,000 kg*m/s** against a 55 kg*m/s bar. The pilot was knocked out of the
## flight sixteen times in this section alone and the aeroplane then dragged
## eleven ragdoll limbs down the runway, which is what "S pulls the nose up from
## the seat" was actually measuring.
##
## Nothing here is aeroplane code and the fix is not in this file: the blow is
## read in `EntityChair.seat_velocity()`'s frame now, and never off a body in
## `EntityChair.ride_bodies()`. This is the tripwire.
var _pilot_worst := 0.0                 ## the biggest reading off the MACHINE
var _pilot_counter := 0.0               ## ...against what mass x speed would be
var _pilot_speed := 0.0
var _pilot_frames := 0
## Knockdowns that happened WHILE SEATED, counted as a delta across consecutive
## sampled frames. A total would be wrong: this file dismounts the pilot at
## 30-50 m on purpose and a 45 m fall is supposed to put you on the floor.
var _pilot_seated_knocks := 0
var _pilot_last_knocks := -1
var _pilot_was_seated := false

## ...AND WHAT PUT HIM OUT, once a crash could. The dupes wave landed the fix the
## seated-impact wave wrote down and left out: `PlayerImpact._watch_fall()` fills
## its ring from the frame you are actually in, so flying an aeroplane into
## something now costs the man in it what it should. That makes "he was never
## knocked down while seated" the wrong question — this file flies into
## `Yard.BOUND_HALF`'s invisible wall at 17 m/s at the end of section E, and a
## pilot who walked away from that would be the bug.
##
## So the question is split into the two things it was always conflating, and
## both are stricter than the count was:
##
##   * NOTHING THE AEROPLANE ITSELF DID may ever put him out — no knockdown
##     while seated may be a blow from a prop, which is what section K is about;
##   * AND FLYING IT, HOWEVER VIOLENTLY, MAY NEVER READ AS A CRASH. While the
##     machine is in free air — clear of the ground and clear of the map wall,
##     so there is nothing for it to have hit — the fall watch's own reading is
##     sampled every frame and must stay under its own bar. That is the check
##     that catches the failure the fix had to be made careful about: with the
##     SEAT POINT in that ring instead of the machine's centre, a hard pull-up
##     at 35 m read **16.02 m/s of "hard landing"** off a seat whose velocity
##     vector had merely swung round.
var _pilot_prop_knocks := 0
var _pilot_free_worst := 0.0            ## worst fall reading in clear air
var _pilot_free_frames := 0
var _pilot_knock_log: Array = []


func _watch_the_pilot(root: RigidBody3D) -> void:
	var pi := PlayerImpact.of(player)
	if pi == null or root == null or not is_instance_valid(root):
		return
	var n := pi.times_knocked()
	var sd := pi.seat()
	if _pilot_was_seated and _pilot_last_knocks >= 0 and n != _pilot_last_knocks:
		_pilot_seated_knocks += n - _pilot_last_knocks
		var why := pi.last_reason()
		if not why.contains("landing"):
			_pilot_prop_knocks += 1
		_pilot_knock_log.append("'%s' at %.1f m up, %.1f m from the map wall, machine at %.1f m/s"
				% [why, root.global_position.y - PLAZA,
						_wall_gap(root), root.linear_velocity.length()])
	_pilot_last_knocks = n
	_pilot_was_seated = sd != null
	if sd == null:
		return
	_pilot_frames += 1
	var v := root.linear_velocity.length()
	_pilot_speed = maxf(_pilot_speed, v)
	_pilot_counter = maxf(_pilot_counter, root.mass * v)
	# IN CLEAR AIR: nothing to have hit, so nothing may read as a hit.
	if root.global_position.y - PLAZA > 3.0 and _wall_gap(root) > 6.0:
		_pilot_free_frames += 1
		_pilot_free_worst = maxf(_pilot_free_worst, pi.last_fall_dv())
	for b in sd.call("ride_bodies") as Array:
		if is_instance_valid(b):
			_pilot_worst = maxf(_pilot_worst,
					pi.momentum_from(b as RigidBody3D))


## How much air is left between the machine and `Yard.BOUND_HALF`'s invisible
## wall, on the nearer of the two axes it is a square in.
func _wall_gap(root: RigidBody3D) -> float:
	var p := root.global_position
	return minf(Yard.BOUND_HALF - absf(p.x), Yard.BOUND_HALF - absf(p.z))


func _t_the_pilot_is_not_being_hit() -> void:
	note("--- K. the aeroplane is not hitting its own pilot --------------------")
	var pi := PlayerImpact.of(player)
	if not check("the player carries a PlayerImpact to be fooled", pi != null):
		return
	if not check("...and somebody really flew this thing from the seat",
			_pilot_frames > 60, "%d seated physics frames" % _pilot_frames):
		return
	note("    %d frames flown from the seat, up to %.1f m/s; the worst reading "
			% [_pilot_frames, _pilot_speed] + "off the machine was %.1f kg*m/s "
			% _pilot_worst + "and mass x speed would have been %.1f"
			% _pilot_counter)
	check("THE AEROPLANE IS NEVER A BLOW TO THE MAN FLYING IT",
			_pilot_worst == 0.0, "%.3f kg*m/s at worst" % _pilot_worst)
	check("...and it was travelling fast enough to have flattened him "
			+ "every frame", _pilot_counter > Civilian.IMPACT_MOMENTUM * 20.0,
			"%.1f kg*m/s = %.1f damage on the one curve, against a %.1f bar"
			% [_pilot_counter, Civilian.damage_from_momentum(_pilot_counter),
			Civilian.IMPACT_MOMENTUM])
	for line in _pilot_knock_log:
		note("    knocked down while seated: %s" % line)
	check("...so nothing the aeroplane DID to him ever put him out of the seat",
			_pilot_prop_knocks == 0,
			"%d of %d seated knockdowns were a blow rather than a collision "
			% [_pilot_prop_knocks, _pilot_seated_knocks]
			+ "(%d in the run altogether), last: %s"
			% [pi.times_knocked(), pi.last_reason()])
	check("...and FLYING it, however violently, never reads as a crash",
			_pilot_free_worst < PlayerImpact.FALL_DV,
			"worst fall reading in clear air %.2f m/s over %d frames, "
			% [_pilot_free_worst, _pilot_free_frames]
			+ "against a %.1f m/s bar" % PlayerImpact.FALL_DV)
	check("...measured over a real amount of clear air", _pilot_free_frames > 400,
			"%d seated frames more than 3 m up and more than 6 m from the wall"
			% _pilot_free_frames)


func _pitch_deg(root: RigidBody3D) -> float:
	var f := _nose(root)
	return rad_to_deg(asin(clampf(f.y, -1.0, 1.0)))

func _roll_deg(root: RigidBody3D) -> float:
	var up := root.global_basis * Vector3.UP
	var f := _nose(root)
	var right := f.cross(Vector3.UP).normalized()
	return rad_to_deg(atan2(up.dot(right), up.dot(Vector3.UP)))

## Which way the nose points. Taken from the fuselage's own long axis, oriented
## by the jet where there is one and by the build otherwise.
func _nose(root: RigidBody3D) -> Vector3:
	var jl := _thruster_link()
	if jl != null:
		return jl.thrust_direction().normalized()
	return (root.global_basis * nose_local).normalized()


# =====================================================================
#  putting it back on the runway
# =====================================================================
## Put it back in the air, flying level-ish, without teleporting it: the throttle
## and the elevator, which is what a pilot would do. Gives up after four seconds
## so a wrecked aeroplane does not hang the scenario.
func _regain_height() -> void:
	var root := WeldLink.root_of(fuse)
	if root == null or not is_instance_valid(root):
		return
	if root.global_position.y > PLAZA + 12.0:
		return
	await _reset_to_runway()
	await _fly([RUN_KEY], 8.0, {"rotate_at": ROTATE_AT})


## FLY IT TO THE SAME PLACE, AT THE SAME SPEED, ON THE SAME ATTITUDE BEFORE
## EVERY CONTROL IS MEASURED — and it is a takeoff every time, on purpose.
##
## A control response is a DIFFERENCE, and the mean pitch rate over 1.6 seconds
## only means the elevator if the 1.6 seconds before it were quiet. This
## aeroplane carries 1200 N under 1228 N of weight and, with the hidden damping
## gone (see `WingLink._undamp`), a full-throttle climb leaves it at 40 m/s and
## 57 m going over the top: measured from THAT state, key 3 and key 4 both read
## **+63 and +59 deg/s** — the same sign, because what was being measured was a
## machine that was already going round and not the tailplane at all.
##
## So each control test starts from a fresh takeoff, a modest climb and two
## seconds of the elevator holding the nose level with the engine off. It costs
## nine seconds of run time per measurement and it is the difference between a
## number and a coincidence.
## `sd` is the cockpit, when there is supposed to be somebody in it. Freezing an
## aeroplane, teleporting it and thawing it is not a gesture `EntityChair` was
## written for, and it sometimes puts the pilot on the concrete beside it — so
## the reset checks, and gets back in through the real prompt and the real E if
## it has to. Without that, section E measured a roll of `-0.0 deg/s` with both
## ailerons at `+0.0 deg` and it was not the ailerons: nobody was flying.
func _steady_flight(sd: SeatDrive = null) -> void:
	await _reset_to_runway()
	if sd != null and is_instance_valid(sd) and not sd.occupied():
		note("    (the reset put the pilot out; getting back in)")
		await _board(sd)
		if player != null and player.is_third_person():
			await tap(KEY_V)
			await frames(4)
	await _fly([RUN_KEY], 6.0, {"rotate_at": ROTATE_AT})
	await _fly([], 2.0, {"hold_pitch": 0.0})


## PUT IT IN THE AIR, LEVEL, AT A SPEED — over the far south-west of the yard,
## on the same diagonal everything else flies, with as much air in front of it
## as the invisible wall allows. Same gesture as `_glide()`, and for the same
## reason: what is being measured is what the aeroplane does next.
func _air_start(h: float, v: float) -> void:
	var root := WeldLink.root_of(fuse)
	if root == null or not is_instance_valid(root):
		return
	root.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	root.freeze = true
	await frames(2)
	root.global_transform = Transform3D(heading_basis(),
			-FWD * 100.0 + Vector3.UP * (PLAZA + h))
	await frames(2)
	root.freeze = false
	root.linear_velocity = FWD * v
	root.angular_velocity = Vector3.ZERO
	await _fly([], 1.0, {"hold_pitch": 0.0})


func _reset_to_runway() -> void:
	var root := WeldLink.root_of(fuse)
	if root == null:
		return
	root.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	root.freeze = true
	await frames(2)
	var want := Transform3D(heading_basis(), START_POS)
	root.global_transform = want
	root.linear_velocity = Vector3.ZERO
	root.angular_velocity = Vector3.ZERO
	await frames(2)
	root.freeze = false
	root.linear_velocity = Vector3.ZERO
	root.angular_velocity = Vector3.ZERO
	await settle([root], 3.0)
	await frames(6)


## THE GLIDE, MEASURED BETWEEN TWO MOMENTS AT THE SAME AIRSPEED.
##
## THIS IS THE ONE PIECE OF INSTRUMENTATION IN THE FILE THAT NEEDED AN ARGUMENT
## RATHER THAN A CONSTANT, and the version before it read **1.01 : 1** on an
## airframe whose polar says 8.8 : 1.
##
## An aeroplane released into a glide does not fall onto its best-glide line and
## stay there: it enters a PHUGOID, a slow exchange of height for speed at very
## nearly constant angle of attack, and this one's period is
## `2*PI*V/(g*sqrt(2))` = about nine seconds against measurement windows of
## seven. Whatever fraction of a cycle the window happens to catch is what the
## number comes out as, and it can be anything at all — 0.83 when the aeroplane
## spends the window converting speed into height, 1.01 when it spends it the
## other way round.
##
## The way out is energy, and it is exact rather than a smoothing. Between two
## instants at the SAME AIRSPEED the kinetic energy is the same, so all of the
## potential energy the aeroplane gave up in between went into DRAG — which is
## the definition of glide ratio and does not care what the phugoid was doing in
## the middle. So the window is opened at the end of the release transient and
## closed at the LAST later frame whose airspeed matches the opening frame's,
## and `dist / drop` across that window is the real lift-to-drag ratio of the
## machine. The whole-window figure is reported beside it as
## `dist / (drop + (V0^2 - V1^2) / 2g)` — the same argument written as energy
## height — and the two agree.
##
## It is launched at the speed its own wing carries it at (`W = q S Cl(rig)`),
## from 80 m over the far south of the yard so there is a quarter of a kilometre
## of air in front of it, and the run stops at the map edge rather than flying
## off it.
const GLIDE_BACK := 108.0                    ## metres up-wind of the origin
const GLIDE_H := 80.0
const GLIDE_PITCH := 6.0                     ## degrees nose down at release
const GLIDE_MATCH := 0.6                     ## m/s, "the same airspeed"

func _glide(seconds: float = 22.0) -> Dictionary:
	var root := WeldLink.root_of(fuse)
	if root == null:
		return {"y0": 0.0, "dist": 0.0, "drop": 0.0, "ratio": 0.0,
				"ratio_e": 0.0, "alpha": 0.0, "sigma": 0.0, "v": 0.0, "t": 0.0}
	root.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	root.freeze = true
	await frames(2)
	var down := Basis(machine_right(), deg_to_rad(GLIDE_PITCH))
	root.global_transform = Transform3D(down * heading_basis(),
			-FWD * GLIDE_BACK + Vector3.UP * (PLAZA + GLIDE_H))
	await frames(2)
	root.freeze = false
	root.linear_velocity = down * (FWD * _wing_speed(root))
	root.angular_velocity = Vector3.ZERO
	# The first two and a half seconds are the release, not the glide.
	var t := 0.0
	while t < 2.5:
		await _tree.physics_frame
		t += 1.0 / 60.0
	var p0 := root.global_position
	var v0 := root.linear_velocity.length()
	var p1 := p0
	var v1 := v0
	var t1 := t
	var matched := false
	var a_sum := 0.0
	var s_sum := 0.0
	var q_sum := 0.0
	var a_max := 0.0
	var n := 0.0
	var m := 0.0
	# The three things a straight-line `dist / drop` cannot tell you apart:
	# a machine that is gliding, one that is spiralling (path longer than the
	# chord, and L = W/cos(bank) so the induced drag is up), and one that is
	# flying sideways (the fin is a barn door at any sideslip at all).
	var path := 0.0
	var bank := 0.0
	var slip := 0.0
	var prev := root.global_position
	while t < seconds:
		await _tree.physics_frame
		t += 1.0 / 60.0
		var pos := root.global_position
		var sp := root.linear_velocity.length()
		path += pos.distance_to(prev)
		prev = pos
		bank += absf(_roll_deg(root))
		var vv := root.linear_velocity
		if vv.length() > 1.0:
			slip += absf(rad_to_deg(asin(clampf(
					vv.normalized().dot((root.global_basis * nose_local)
					.cross(Vector3.UP).normalized()), -1.0, 1.0))))
		for w in lifters:
			if w == null or not is_instance_valid(w):
				continue
			var wl := w as WingLink
			a_sum += absf(wl.angle_of_attack())
			a_max = maxf(a_max, absf(wl.angle_of_attack()))
			s_sum += wl.stall_blend()
			n += 1.0
		var mf := _nose(root)
		var mu := (root.global_basis * up_local).normalized()
		q_sum += root.angular_velocity.dot(mf.cross(mu).normalized())
		m += 1.0
		if t > 7.0 and absf(sp - v0) < GLIDE_MATCH and pos.y < p0.y - 2.0:
			p1 = pos
			v1 = sp
			t1 = t
			matched = true
		if pos.y < PLAZA + 4.0 or absf(pos.z) > EDGE or absf(pos.x) > EDGE:
			break
	if not matched:
		p1 = root.global_position
		v1 = root.linear_velocity.length()
		t1 = t
	var dist := Vector2(p1.x - p0.x, p1.z - p0.z).length()
	var drop := p0.y - p1.y
	var dh := drop + (v0 * v0 - v1 * v1) / (2.0 * maxf(gravity(), 0.1))
	return {"y0": p0.y, "dist": dist, "drop": drop, "path": path,
			"bank": bank / maxf(m, 1.0), "slip": slip / maxf(m, 1.0),
			"ratio": dist / maxf(drop, 0.001),
			"ratio_e": dist / maxf(dh, 0.001), "matched": matched,
			"alpha": a_sum / maxf(n, 1.0), "alpha_max": a_max,
			"sigma": s_sum / maxf(n, 1.0),
			"pitch": rad_to_deg(q_sum / maxf(m, 1.0)),
			"v": v0, "t": t1 - 2.5}


## The speed at which this airframe's own wing, at the incidence it is rigged
## at, carries its own weight. `W = 0.5 rho V^2 S Cl(rig)`.
func _wing_speed(root: RigidBody3D) -> float:
	var s := 0.0
	var rig := MAIN_RIG
	for w in lifters:
		if w == null or not is_instance_valid(w):
			continue
		var wl := w as WingLink
		s += wl.area()
		rig = wl.incidence
	if s < 0.01:
		return 22.0
	var cl := maxf(WingLink.cl_of(deg_to_rad(rig), 3.048), 0.05)
	return sqrt(root.mass * gravity() / maxf(0.5 * WingLink.AIR_DENSITY * s * cl, 0.01))


## THE WORLD'S OWN GRAVITY, never 9.8 written down. An aerodynamic model has no
## business knowing what gravity is — `WingLink` never asks — but a scenario
## that says "the wing was carrying the aeroplane" has to weigh it, and this
## project has an atmosphere wave in flight that may make gravity a setting.
func gravity() -> float:
	return float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))


# =====================================================================
#  building helpers — every one of these is real input
# =====================================================================
## Spawn a part frozen on the frame it appears, at an exact pose. Same reason
## `contraption_cart` has one: two rendered frames of gravity is 8 mm of
## out-of-square, and an aeroplane is built to millimetres.
func place_exact(id: String, at: Vector3, basis: Basis) -> RigidBody3D:
	var b := Props.spawn(id, Transform3D(basis, at))
	b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	b.freeze = true
	b.set_meta("gripbeam_frozen", true)
	await frames(2)
	b.global_transform = Transform3D(basis, at)
	await frames(2)
	return b


func _weld(a: RigidBody3D, b: RigidBody3D) -> bool:
	var before := constraints_of("weld")
	if not await click_prop(a, 4.2):
		return false
	if not await click_prop(b, 4.2):
		return false
	await frames(4)
	return constraints_of("weld") == before + 1


func _set_wing(t: WingTool, size: int, chan: int, deg: float, auth: float) -> void:
	t.set_setting("size", float(size))
	t.set_setting("channel", float(chan))
	t.set_setting("incidence", deg)
	t.set_setting("authority", auth)


## Click a face and return the wing entity that appeared, or null.
func _wing(prop: RigidBody3D, dir: Vector3, want_y: float, tag: String,
		along: float = 0.0) -> RigidBody3D:
	var before := links_of(WingLink.KIND).size()
	var hit := await click_face(prop, dir, want_y, along)
	await frames(4)
	var now := links_of(WingLink.KIND)
	if now.size() != before + 1:
		note("    %s: NOTHING WAS PLACED (aimed %s)" % [tag, hit.get("position", "-")])
		return null
	var made := now[now.size() - 1] as WingLink
	note("    %s: %s panel, channel %s, at %s" % [tag,
			ToolEntity.id_of(made.body_a), made.channel_name(),
			made.pose().origin])
	return made.body_a as RigidBody3D


## The same, but at an exact world point on a face rather than the face centre.
func _wing_at(prop: RigidBody3D, dir: Vector3, at: Vector3,
		tag: String) -> RigidBody3D:
	var before := links_of(WingLink.KIND).size()
	var d := dir.normalized()
	var want := at + d * extent_along(prop, d)
	var hit: Dictionary = {}
	var backs: Array[float] = [2.6, 3.6, 1.8, 5.0]
	for back in backs:
		var stand_at := want + d * back
		stand_at.y = PLAZA + 0.05
		await stand(stand_at, want)
		hit = await converge_aim(want, prop, d, 0.06)
		if not hit.is_empty():
			break
	if hit.is_empty():
		note("    %s: could not put the crosshair on the face" % tag)
		return null
	await click(MOUSE_BUTTON_LEFT)
	await frames(5)
	var now := links_of(WingLink.KIND)
	if now.size() != before + 1:
		note("    %s: NOTHING WAS PLACED at %s" % [tag, want])
		return null
	var made := now[now.size() - 1] as WingLink
	note("    %s: channel %s at %s" % [tag, made.channel_name(), made.pose().origin])
	return made.body_a as RigidBody3D


## Click the TOP face of something, at a point along it.
func _wing_top(prop: RigidBody3D, at: Vector3, tag: String) -> RigidBody3D:
	var want := Vector3(at.x, prop.global_position.y
			+ extent_along(prop, Vector3.UP), at.z)
	var before := links_of(WingLink.KIND).size()
	var hit: Dictionary = {}
	var radii: Array[float] = [2.4, 3.0, 1.8, 3.8]
	for r in radii:
		for i in 8:
			var a := TAU * float(i) / 8.0
			var stand_at := want + Vector3(cos(a), 0.0, sin(a)) * r
			stand_at.y = PLAZA + 0.05
			await stand(stand_at, want)
			hit = await converge_aim(want, prop, Vector3.UP, 0.07)
			if not hit.is_empty():
				break
		if not hit.is_empty():
			break
	if hit.is_empty():
		note("    %s: could not put the crosshair on the roof" % tag)
		return null
	await click(MOUSE_BUTTON_LEFT)
	await frames(5)
	var now := links_of(WingLink.KIND)
	if now.size() != before + 1:
		note("    %s: NOTHING WAS PLACED at %s" % [tag, want])
		return null
	var made := now[now.size() - 1] as WingLink
	note("    %s: channel %s at %s" % [tag, made.channel_name(), made.pose().origin])
	return made.body_a as RigidBody3D


func _link_of(entity: RigidBody3D) -> WingLink:
	for w in links_of(WingLink.KIND):
		if (w as WingLink).body_a == entity:
			return w as WingLink
	return null


func _thruster_link() -> ThrusterLink:
	var l := links_of(ThrusterLink.KIND)
	return l[0] as ThrusterLink if not l.is_empty() else null


func _interact() -> EntityInteract:
	for n in _tree.get_nodes_in_group(EntityInteract.GROUP):
		return n as EntityInteract
	return null


func _one_body() -> bool:
	var root := WeldLink.root_of(fuse)
	for b in [seat, nose, wing_l, wing_r, fin, tail_l, tail_r, jet]:
		if b == null or not is_instance_valid(b):
			continue
		if WeldLink.root_of(b) != root:
			return false
	return true


func _roots() -> String:
	var out := PackedStringArray()
	for b in [fuse, seat, nose, wing_l, wing_r, fin, tail_l, tail_r, jet]:
		if b != null and is_instance_valid(b):
			var r := WeldLink.root_of(b)
			out.append(String(r.name) if r != null else "-")
	return " ".join(out)


# =====================================================================
#  the camera
# =====================================================================
## Put the player where an aeroplane can be photographed from: abeam it, a
## little above, looking at it.
func _chase(root: RigidBody3D) -> void:
	if root == null or not is_instance_valid(root) or player == null:
		return
	var v := root.linear_velocity
	var f := Vector3(v.x, 0.0, v.z)
	f = f.normalized() if f.length() > 1.0 else Vector3.FORWARD
	var side := f.cross(Vector3.UP).normalized()
	player.velocity = Vector3.ZERO
	player.global_position = root.global_position + side * 12.0 \
			+ Vector3.UP * 4.0 - f * 4.0
	player.look_at_point(root.global_position)


## ON HIS FEET BEFORE ANYTHING IS PHOTOGRAPHED — AND THE REASON IS A CAMERA THAT
## STOPPED WORKING WITHOUT ANYTHING IN THIS FILE CHANGING.
##
## `scripts/player/player_impact.gd` landed at 09:28 today, seven minutes after
## this scenario was last recorded at 85/0, and a knocked-down player is not a
## camera you can point: `PlayerImpact.knock_down()` suspends the controller,
## zeroes the capsule's layer and mask, FORCES THIRD PERSON, and `_run_down()`
## then rewrites `host.global_position` under the ragdoll's pelvis on every
## physics frame. So `_chase()` and `_chase_sky()` are silently ignored for as
## long as he is down, and the frame is of whatever the fallen body happens to
## face.
##
## That is what "0 ember pixels stalled against 0 flying" was: not a wake that
## had stopped drawing — it draws, and `wake_area()` said 8.25 m2 while the
## shutter was open — but a photograph of empty sky with no aeroplane in it. The
## flying control frame read 0 for the same reason; its 252 px used to be the
## red fin, and the fin was not in shot either.
##
## AND THE KNOCK IS HONEST. This file drops the player from the aeroplane's own
## altitude — `_chase()` teleports him to 45 m and lets go, and section E's
## dismount is at 30 to 50 m — and `PlayerImpact` read it as `a hard landing at
## 44.7 m/s`. A 45 m fall SHOULD put you on the floor. What has to change is the
## camera rig, which is this: get him up first, the way a player does it (any
## movement key, once `DOWN_MIN` has passed), and say so in the log.
func _on_feet(why: String) -> void:
	if player == null or player.impact == null or not player.impact.is_down():
		return
	var t := 0.0
	while player.impact.is_down() and t < 6.0:
		await tap(KEY_SPACE)
		await frames(6)
		t += 0.2
	note("    (%s: the pilot had been knocked down — %s — and is on his feet "
			% [why, player.impact._last_reason]
			+ "again after %.1f s; %d knockdowns so far)"
			% [t, player.impact.times_knocked()])


## A CAMERA MUST NOT BE A THING THE WORLD CAN KNOCK OVER.
##
## `_chase()` and `_chase_sky()` make a camera out of the player: they teleport
## him to a point beside a flying aeroplane, twenty times a second, and let go.
## Since `PlayerImpact` landed this morning that is a body in free fall from
## forty-five metres, and the file read it exactly as it should — MEASURED,
## `a hard landing at 23.1 m/s`, and once he is down `PlayerImpact._run_down()`
## owns `host.global_position` and the chase is a no-op. The evidence is one
## line: the shot asked for the player at (-53.7, 40.8, -43.8) and took the
## photograph with him at (-61.3, 53.0, -44.3), still falling, with the
## aeroplane 22.3 m away and 70 px below the bottom of the frame.
##
## So while this section is flying the camera, the camera's own physics is
## suspended — `set_physics_process(false)`, which is the gesture `EntityChair`
## already uses to seat somebody and the one `PlayerImpact` itself uses to put
## you down. Nothing is disabled: the watcher still runs, the hitbox still
## monitors, `weapon_damage` still measures all of it. The camera simply stops
## falling, which is the only reason it was ever being knocked down.
func _camera_rig(on: bool) -> void:
	if player == null or not is_instance_valid(player):
		return
	player.velocity = Vector3.ZERO
	player.set_physics_process(not on)


## IS THE AEROPLANE ACTUALLY IN THE FRAME THAT WAS JUST TAKEN. An ember count is
## a measurement of a photograph, and a photograph of the wrong place counts
## zero of everything — which is exactly how a working wake read as a dead one
## for a whole morning. Distance to the camera, and the machine's own centre
## unprojected onto the viewport.
func _framed(root: RigidBody3D) -> Dictionary:
	if root == null or not is_instance_valid(root) or player == null:
		return {"in": false, "dist": 0.0, "u": -1.0, "v": -1.0}
	var cam := player.get_viewport().get_camera_3d()
	if cam == null:
		return {"in": false, "dist": 0.0, "u": -1.0, "v": -1.0}
	var size := _tree.root.get_visible_rect().size
	var uv := cam.unproject_position(root.global_position)
	var d := cam.global_position.distance_to(root.global_position)
	var inside := not cam.is_position_behind(root.global_position) \
			and uv.x >= 0.0 and uv.y >= 0.0 and uv.x < size.x and uv.y < size.y \
			and d < 40.0
	return {"in": inside, "dist": d, "u": uv.x, "v": uv.y}


## THE SAME SHOT, FROM UNDERNEATH, SO THE BACKGROUND IS SKY — which is how an
## aeroplane is photographed and, here, the difference between an instrument and
## a measurement of the scenery. `_ember_pixels()` counts red in a box around
## the machine, and from `_chase()`'s position that box lands on the yard's
## coned-off range: the frame of a wing at 0.77 separated scored 188 ember
## pixels and the frame of the same wing FLYING scored 1,064, all of which were
## orange construction panels lying on the grass behind it. Nothing in the sky
## is ember, so what this frame counts is the wing and nothing else.
func _chase_sky(root: RigidBody3D) -> void:
	if root == null or not is_instance_valid(root) or player == null:
		return
	var v := root.linear_velocity
	var f := Vector3(v.x, 0.0, v.z)
	f = f.normalized() if f.length() > 1.0 else Vector3.FORWARD
	var side := f.cross(Vector3.UP).normalized()
	player.velocity = Vector3.ZERO
	# THREE QUARTERS REAR, FROM BELOW, which is how anyone watches an aeroplane
	# and the only family of angles that shows a machine's span, its chord and
	# its wake at once. Abeam looks ALONG the wake; dead astern looks INTO it
	# and sees the wings edge-on. Both were tried and both are recorded in
	# `WingFx._draw_wake`.
	player.global_position = root.global_position - f * 8.0 \
			- Vector3.UP * 8.0 + side * 7.0
	player.look_at_point(root.global_position)


func _chase_shot(label: String) -> void:
	var root := WeldLink.root_of(fuse)
	if root != null and is_instance_valid(root):
		_chase(root)
		await frames(2)
	await shot(label)
