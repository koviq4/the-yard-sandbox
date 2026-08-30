extends ToolScenario
## THE DEFAULTS, MEASURED AGAINST EACH OTHER RATHER THAN ONE AT A TIME.
##
## Every tool_*.gd scenario proves its own tool works AT SOME SETTING. None of
## them asks the question a new player actually asks, which is whether the tool
## does anything useful AT THE SETTING IT ARRIVES ON — and the answer, twice, has
## been no:
##
##   * a **450 N** Thruster lost to four wheels' `IDLE_BRAKE` (528 N the other
##     way) and could not lift the game's own 74.83 kg crate (800 N with the jet
##     itself). Measured by the second free-play wave at **0.27 m in 2.5 s**;
##   * a **120 kg** Balloon could not raise that same crate off the plaza, which
##     an earlier wave found and fixed, with nothing to stop it regressing.
##
## Both are the same fault: a default chosen against an idea ("lifts 45 kg",
## "enough for a light prop") instead of against the library the game ships and
## the other tools it has to work alongside. So this file is the RELATIONS, and
## it asserts them as RATIOS. Change `IDLE_BRAKE`, `TORQUE_DEFAULT`, the wheel's
## radius or the crate's mass and this scenario re-checks every default that
## leans on them, rather than one of them quietly becoming a broken tool again.
##
## Section A is arithmetic, cheap and exact. Sections B..F go and do it with the
## real tools at the real defaults, in one launch.

const PLAZA := 0.2
const RAIL_Y := 0.5
const DECK_Y := 0.6325
const RAIL_Z := 0.5
const WHEEL_X := 0.5

## The prop the library actually hands a new player: it is the first tile in the
## menu's first family, and it is what every one of these defaults is measured
## against.
const CRATE := "prop_crate_wood"

var deck: RigidBody3D
var rail_l: RigidBody3D
var rail_r: RigidBody3D


func run() -> void:
	await boot()
	a_the_relations()
	await b_a_jet_lifts_the_crate()
	await c_a_jet_beats_four_wheels()
	await d_a_balloon_lifts_the_crate()
	await e_a_charge_scatters_a_stack()
	await f_a_rope_at_its_default_slack()
	note("tool_defaults complete")


# =====================================================================
#  A. the relations, as arithmetic
# =====================================================================
func a_the_relations() -> void:
	note("--- A. the numbers, against each other -------------------------------")
	var crate_kg: float = float(Props.prop_meta(CRATE).get("mass", 0.0))
	var jet_kg := ToolEntity.num("tool_thruster", "mass", 0.0)
	var wheel_r := ToolEntity.num("tool_wheel", "radius", WheelLink.FALLBACK_RADIUS)
	check("the library still has the crate every default here is set against",
			crate_kg > 1.0 and jet_kg > 0.0 and wheel_r > 0.05,
			"crate %.2f kg, jet %.2f kg, tyre %.3f m" % [crate_kg, jet_kg, wheel_r])

	# --- 1. a Thruster against the crate it is bolted to --------------------
	var hover_n := (crate_kg + jet_kg) * 9.8
	var lift_ratio := ThrusterLink.POWER_DEFAULT / hover_n
	note("    a default jet is %.0f N; hovering the crate it is bolted to takes"
			% ThrusterLink.POWER_DEFAULT)
	note("    %.0f N (%.2f + %.2f kg) -> %.2fx" % [hover_n, crate_kg, jet_kg, lift_ratio])
	check("A1 a jet at its default power LIFTS the game's own crate",
			lift_ratio >= 1.25,
			"%.0f N against %.0f N of weight = %.2fx"
			% [ThrusterLink.POWER_DEFAULT, hover_n, lift_ratio])

	# --- 2. a Thruster against the vehicle it is bolted to ------------------
	# `IDLE_BRAKE` is a fraction of the wheel's own torque, and four wheels apply
	# it in the direction the jet is pushing against.
	var brake_n := 4.0 * WheelLink.IDLE_BRAKE * WheelLink.TORQUE_DEFAULT / wheel_r
	var drive_ratio := ThrusterLink.POWER_DEFAULT / brake_n
	note("    four wheels' idle brake is 4 x %.2f x %.0f Nm / %.2f m = %.0f N"
			% [WheelLink.IDLE_BRAKE, WheelLink.TORQUE_DEFAULT, wheel_r, brake_n])
	note("    the default jet is %.0f N -> %.2fx"
			% [ThrusterLink.POWER_DEFAULT, drive_ratio])
	check("A2 a jet at its default power OUT-PULLS four wheels' engine braking",
			drive_ratio >= 1.5,
			"%.0f N against %.0f N = %.2fx"
			% [ThrusterLink.POWER_DEFAULT, brake_n, drive_ratio])
	# ...AND IT IS STILL WINDABLE BOTH WAYS. A default that has been pushed up
	# against its own ceiling is a setting nobody can use.
	check("A2 ...and the adjustment still has room on both sides of it",
			ThrusterLink.POWER_DEFAULT >= ThrusterLink.POWER_MIN
					+ 10.0 * ThrusterLink.POWER_STEP
			and ThrusterLink.POWER_DEFAULT <= ThrusterLink.POWER_MAX
					- 10.0 * ThrusterLink.POWER_STEP,
			"%.0f N in [%.0f, %.0f] at %.0f N a press"
			% [ThrusterLink.POWER_DEFAULT, ThrusterLink.POWER_MIN,
					ThrusterLink.POWER_MAX, ThrusterLink.POWER_STEP])

	# --- 2b. THE FLAME'S SIZE IS NOT ALLOWED TO RIDE ON THE DEFAULT --------
	# `thruster_fx.gd` draws the flame as `sqrt(power / reference)` so a jet's
	# setting is visible without opening a menu. That reference used to be
	# `POWER_DEFAULT` itself, which meant raising the default shrank every flame
	# in the game: measured, `tool_thruster`'s 1400 N rig fell from 578 warm
	# pixels to 190 against a bar of 200, and the settable range of flame sizes
	# compressed from 0.45..2.36 to 0.45..1.44. What has to hold is that the
	# range a player can reach is still a range they can SEE.
	var fx_lo := clampf(sqrt(ThrusterLink.POWER_MIN / ThrusterLink.FX_REFERENCE_N),
			0.45, 2.4)
	var fx_hi := clampf(sqrt(ThrusterLink.POWER_MAX / ThrusterLink.FX_REFERENCE_N),
			0.45, 2.4)
	var fx_def := clampf(sqrt(ThrusterLink.POWER_DEFAULT / ThrusterLink.FX_REFERENCE_N),
			0.45, 2.4)
	note("    the flame is %.2fx at %.0f N, %.2fx at the default and %.2fx at %.0f N"
			% [fx_lo, ThrusterLink.POWER_MIN, fx_def, fx_hi, ThrusterLink.POWER_MAX])
	check("A2b winding the power still visibly changes the size of the flame",
			fx_hi / fx_lo >= 2.5, "%.2fx to %.2fx = %.2f" % [fx_lo, fx_hi, fx_hi / fx_lo])
	check("A2b ...and the default jet draws a bigger flame than a minimum one",
			fx_def > fx_lo * 1.5, "%.2fx against %.2fx" % [fx_def, fx_lo])

	# --- 3. a Balloon against the crate it is tied to ----------------------
	var lift_kg := BalloonLink.LIFT_DEFAULT
	note("    a default balloon lifts %.0f kg; the crate is %.2f kg -> %.2fx"
			% [lift_kg, crate_kg, lift_kg / crate_kg])
	check("A3 a balloon at its default lift RAISES the game's own crate",
			lift_kg / crate_kg >= 2.0,
			"%.0f kg of lift on a %.2f kg crate = %.2fx"
			% [lift_kg, crate_kg, lift_kg / crate_kg])

	# --- 4. the Wheel against its own traction ----------------------------
	# `wheel_link.gd`'s anti-jitter argument: the drive has to sit just UNDER the
	# grip budget, because a tyre that breaks away chatters. That is a RANGE, and
	# both ends of it are a fault - too high chatters, too low cannot pull away.
	var cart_kg := 2.0 * float(Props.prop_meta("prop_girder_metal_short").get("mass", 50.0)) \
			+ float(Props.prop_meta("prop_chassis_plate_metal").get("mass", 119.0)) \
			+ 4.0 * ToolEntity.num("tool_wheel", "mass", 35.7)
	var drive_n := 4.0 * WheelLink.TORQUE_DEFAULT / wheel_r
	var grip_n := cart_kg * 9.8 * 1.15 * 0.88      ## rubber x concrete
	note("    four wheels drive %.0f N; a %.0f kg cart has %.0f N of grip -> %.2f"
			% [drive_n, cart_kg, grip_n, drive_n / grip_n])
	check("A4 the wheel's default torque sits just UNDER its traction budget",
			drive_n / grip_n > 0.60 and drive_n / grip_n < 1.00,
			"%.0f N of drive against %.0f N of grip = %.2f"
			% [drive_n, grip_n, drive_n / grip_n])

	# --- 5. a Rope's default slack against the props it ties --------------
	# The setting is metres of rope BEYOND the straight line, so what makes it
	# right or wrong is the size of the things being tied. Under half a crate and
	# the rope is a rigid bar with no sag to see; over about two crates and
	# nothing you tie is held anywhere near where you tied it.
	var rope := mount.tools()[maxi(mount.index_of_name("Rope"), 0)] as SandboxTool
	var slack := float(rope.get("slack"))
	var crate_m: float = float((Props.prop_meta(CRATE).get("size", [1.0]) as Array)[0])
	note("    default rope slack %.2f m against a %.2f m crate -> %.2f crates"
			% [slack, crate_m, slack / crate_m])
	check("A5 the rope's default slack is between half a crate and two crates",
			slack / crate_m > 0.5 and slack / crate_m < 2.0,
			"%.2f m of slack, crate %.2f m" % [slack, crate_m])

	# --- 6. a charge against the crate it is stuck to ---------------------
	# The impulse is quoted in N*s, so what it is worth is a DELTA-V on the thing
	# it is stuck to. Under a couple of m/s and a stack of crates shrugs.
	var dv := DynamiteLink.STRENGTH_DEFAULT / crate_kg
	note("    a default charge is %.0f N*s -> %.1f m/s on a %.2f kg crate"
			% [DynamiteLink.STRENGTH_DEFAULT, dv, crate_kg])
	check("A6 a charge at its default strength really throws the game's own crate",
			dv >= 6.0, "%.1f m/s of delta-v" % dv)

	# --- 7. the Wing against the stall it has, and against the runway ------
	# A WING'S DEFAULTS ARE TWO ANGLES AND ONE AREA, and all three are set
	# against the same thing: `WingLink.STALL_DEG`, the angle at which the flow
	# over the panel separates. A rig that arrives near the stall is a wing that
	# drops the machine on its first gust; a control travel that cannot REACH
	# the stall is hard rule 6 broken (a physics state you cannot get to is a
	# state that does not exist); and a travel that can stall a panel rigged
	# FLAT means a player who presses a number key once is at the stall with no
	# warning.
	var rig := WingLink.INCIDENCE_DEFAULT
	var auth := WingLink.AUTHORITY_DEFAULT
	note("    a default panel is rigged at %.0f deg with %.0f deg of travel, "
			% [rig, auth] + "against a %.0f deg stall -> rig %.2f, rig+travel "
			% [WingLink.STALL_DEG, rig / WingLink.STALL_DEG]
			+ "%.2f, travel %.2f" % [(rig + auth) / WingLink.STALL_DEG,
			auth / WingLink.STALL_DEG])
	check("A7 the wing's default rig leaves most of the stall angle in hand",
			rig / WingLink.STALL_DEG > 0.15 and rig / WingLink.STALL_DEG < 0.60,
			"%.0f deg of rig against a %.0f deg stall = %.2f"
			% [rig, WingLink.STALL_DEG, rig / WingLink.STALL_DEG])
	check("A7 ...and full stick from that rig CAN reach the stall on purpose",
			(rig + auth) / WingLink.STALL_DEG >= 1.1,
			"%.0f + %.0f deg against %.0f deg = %.2f"
			% [rig, auth, WingLink.STALL_DEG, (rig + auth) / WingLink.STALL_DEG])
	check("A7 ...while a panel rigged FLAT cannot be stalled by the stick alone",
			auth < WingLink.STALL_DEG, "%.0f deg of travel against %.0f deg"
			% [auth, WingLink.STALL_DEG])

	# --- 7b. the Wing's AREA against the crate, the jet and the plaza ------
	# The size of the panel is not a taste: it is the only thing that decides
	# whether the aeroplane a player can build gets off the ground before it
	# runs out of concrete. So the relation is a RUNWAY LENGTH — two default
	# panels carrying the game's own crate and their own weight, pushed by a
	# default jet, against the plaza's 60 m. Friction is taken at its WORST
	# (the full weight on the belly for the whole roll, when in fact the wings
	# unload it as the speed builds), so this arithmetic is pessimistic by
	# design and `contraption_plane` measures the real thing at 48.05 m.
	var wing_kg := ToolEntity.num("tool_wing", "mass", 14.4)
	var wing_s := ToolEntity.num("tool_wing", "area", 3.36)
	var pair_kg := crate_kg + 2.0 * wing_kg
	var cl := WingLink.cl_of(deg_to_rad(rig), 3.048)
	var v_fly := sqrt(pair_kg * 9.8
			/ maxf(0.5 * WingLink.AIR_DENSITY * 2.0 * wing_s * cl, 0.01))
	# wood on concrete, the same product A4 uses for rubber on concrete
	var mu := 0.62 * 0.88
	var accel := (ThrusterLink.POWER_DEFAULT - mu * pair_kg * 9.8) / pair_kg
	var run := (v_fly * v_fly) / maxf(2.0 * accel, 0.01)
	note("    two default panels (%.2f m2 each) under %.2f kg fly at %.1f m/s; "
			% [wing_s, pair_kg, v_fly] + "a default jet gives %.2f m/s2 through "
			% accel + "the worst friction, so the roll is %.1f m = %.2f plazas"
			% [run, run / 60.0])
	check("A7b the wing is big enough to fly the crate off the plaza",
			accel > 0.0 and run / 60.0 < 1.5,
			"%.1f m of roll against a 60 m plaza = %.2f" % [run, run / 60.0])

	# --- 8. the Hoverball against the crate, the balloon and the player ----
	var hov := HoverLink.LIFT_DEFAULT
	note("    a default hoverball holds %.0f kg at %.1f m; the crate is %.2f kg "
			% [hov, HoverLink.HEIGHT_DEFAULT, crate_kg] + "and a default balloon "
			+ "lifts %.0f kg" % BalloonLink.LIFT_DEFAULT)
	check("A8 a hoverball at its default lift HOLDS UP the game's own crate",
			hov / crate_kg >= 2.0, "%.0f kg on a %.2f kg crate = %.2fx"
			% [hov, crate_kg, hov / crate_kg])
	# THE TWO TOOLS THAT HOLD SOMETHING UP HAVE TO AGREE WITH EACH OTHER. A
	# player who has used the Balloon and then picks up the Hoverball is
	# entitled to find that it lifts about the same sort of thing; a factor of
	# two either way is a different tool wearing the same promise.
	check("A8 ...and it lifts about what a balloon lifts, which is what a "
			+ "player who has used one expects of the other",
			hov / BalloonLink.LIFT_DEFAULT > 0.5
					and hov / BalloonLink.LIFT_DEFAULT < 2.0,
			"%.0f kg against the balloon's %.0f kg = %.2fx"
			% [hov, BalloonLink.LIFT_DEFAULT, hov / BalloonLink.LIFT_DEFAULT])
	# The default HEIGHT is what a hovering platform is for: you walk under it.
	check("A8 ...and its default height clears the player's own head",
			HoverLink.HEIGHT_DEFAULT / Player.CAPSULE_HEIGHT >= 1.5,
			"%.1f m against a %.2f m player = %.2fx"
			% [HoverLink.HEIGHT_DEFAULT, Player.CAPSULE_HEIGHT,
			HoverLink.HEIGHT_DEFAULT / Player.CAPSULE_HEIGHT])
	check("A8 ...and both settings are still windable both ways",
			HoverLink.LIFT_DEFAULT >= HoverLink.LIFT_MIN
					and HoverLink.LIFT_DEFAULT <= HoverLink.LIFT_MAX * 0.75
					and HoverLink.HEIGHT_DEFAULT >= HoverLink.HEIGHT_MIN * 2.0
					and HoverLink.HEIGHT_DEFAULT <= HoverLink.HEIGHT_MAX * 0.75,
			"%.0f kg in [%.0f, %.0f], %.1f m in [%.1f, %.1f]"
			% [HoverLink.LIFT_DEFAULT, HoverLink.LIFT_MIN, HoverLink.LIFT_MAX,
			HoverLink.HEIGHT_DEFAULT, HoverLink.HEIGHT_MIN, HoverLink.HEIGHT_MAX])

	# =====================================================================
	#  9-13. THE CONSTRAINT WAVE'S FIVE, AGAINST THE SAME CRATE
	# =====================================================================
	# Same discipline as everything above it: each default is quoted as a RATIO
	# against the library the game ships, so changing the crate's mass or its
	# size re-checks all five instead of quietly leaving a broken tool behind.
	var g := WorldGravity.world_g()
	var crate_h: float = 2.0 * float(Props.prop_meta(CRATE).get("half_height", 0.5))

	# --- 9. the Elastic -----------------------------------------------------
	# A spring's whole visible state is how far it is from its rest length, so
	# the number that matters is the SAG it gives the game's own crate: too
	# stiff and it is a rigid bar with a coil painted on it, too soft and the
	# crate is on the floor.
	var sag := crate_kg * g / ElasticLink.STIFF_DEFAULT
	note("    a default %.0f N/m elastic under the %.2f kg crate sags %.4f m, "
			% [ElasticLink.STIFF_DEFAULT, crate_kg, sag]
			+ "which is %.2f of the crate's own %.2f m height"
			% [sag / crate_h, crate_h])
	check("A9 a default elastic's sag under the crate is VISIBLE but not a drop",
			sag > 0.08 and sag < crate_h * 0.5,
			"%.4f m on a %.2f m crate" % [sag, crate_h])
	check("A9 ...and the stiffness is still windable both ways",
			ElasticLink.STIFF_DEFAULT >= ElasticLink.STIFF_MIN
					+ 10.0 * ElasticLink.STIFF_STEP
			and ElasticLink.STIFF_DEFAULT <= ElasticLink.STIFF_MAX
					- 10.0 * ElasticLink.STIFF_STEP,
			"%.0f N/m in [%.0f, %.0f] at %.0f a press"
			% [ElasticLink.STIFF_DEFAULT, ElasticLink.STIFF_MIN,
					ElasticLink.STIFF_MAX, ElasticLink.STIFF_STEP])
	# ...and zero damping is IN the range on purpose: `tool_elastic` proves the
	# solver does not grow an undamped spring, which is the claim this tool has
	# to earn rather than dodge.
	check("A9 ...and the damping range reaches an undamped spring at one end "
			+ "and past critical at the other",
			ElasticLink.DAMP_MIN <= 0.0 and ElasticLink.DAMP_MAX >= 1.5,
			"[%.2f, %.2f]" % [ElasticLink.DAMP_MIN, ElasticLink.DAMP_MAX])

	# --- 10. the Slider -----------------------------------------------------
	note("    a default slider's stroke is %.2f m against the crate's own %.2f m"
			% [SliderLink.TRAVEL_DEFAULT, crate_h])
	check("A10 a default slider's stroke is at least two crate-heights, so a "
			+ "lift built out of the library goes somewhere",
			SliderLink.TRAVEL_DEFAULT >= crate_h * 2.0,
			"%.2f m against %.2f m = %.2fx"
			% [SliderLink.TRAVEL_DEFAULT, crate_h,
					SliderLink.TRAVEL_DEFAULT / maxf(crate_h, 1e-3)])
	check("A10 ...and it arrives FRICTIONLESS, which is what 'freely' means",
			is_equal_approx(SliderLink.FRICTION_DEFAULT, 0.0),
			"%.2f /s" % SliderLink.FRICTION_DEFAULT)

	# --- 11. the Pulley -----------------------------------------------------
	# The Rope's slack is 1.25 m because a rope you can swing on is the point of
	# a rope. A pulley that is slack is not yet a pulley, so its default is short
	# — and the two are the same setting with the same units, so the relation
	# between them is the thing to assert.
	var rope_tool := mount.get_node_or_null("MultiTool/RopeTool") as RopeTool
	var rope_slack: float = rope_tool.slack if rope_tool != null else 1.25
	note("    a default pulley has %.2f m of slack against the Rope's %.2f m"
			% [PulleyLink.SLACK_DEFAULT, rope_slack])
	check("A11 a default pulley is far tighter than a default rope, because "
			+ "the two ends have to be coupled from the first frame",
			PulleyLink.SLACK_DEFAULT < crate_h * 0.5
					and PulleyLink.SLACK_DEFAULT < rope_slack * 0.5,
			"%.2f m against a %.2f m crate and the rope's %.2f m"
			% [PulleyLink.SLACK_DEFAULT, crate_h, rope_slack])

	# --- 12. the Winch ------------------------------------------------------
	var lift_time := crate_h / WinchLink.SPEED_DEFAULT
	note("    a default winch lifts the crate its own height in %.2f s; the "
			% lift_time + "Hoverball moves its set point at %.1f m/s"
			% HoverLink.CLIMB_RATE)
	check("A12 a default winch lifts the game's own crate its own height in "
			+ "about a second - fast enough to see, slow enough to place with",
			lift_time > 0.4 and lift_time < 2.0, "%.2f s" % lift_time)
	# ...and it is SLOWER than the hoverball's climb, which is not an accident:
	# a hoverball moves a SET POINT that a controller then chases, while a winch
	# moves the cable itself and the load follows it exactly.
	check("A12 ...and it is gentler than the Hoverball's climb rate",
			WinchLink.SPEED_DEFAULT < HoverLink.CLIMB_RATE,
			"%.1f m/s against %.1f m/s"
			% [WinchLink.SPEED_DEFAULT, HoverLink.CLIMB_RATE])
	check("A12 ...and the cable's floor is above the rope solver's own slop",
			WinchLink.LEN_MIN > RopeLink.SLOP * 10.0,
			"%.2f m against %.3f m of slop"
			% [WinchLink.LEN_MIN, RopeLink.SLOP])

	# --- 13. Keep-Upright ---------------------------------------------------
	# The worst angular acceleration gravity can apply to the crate: balanced on
	# an edge at 45 degrees, with a solid cube's I = m*a^2/6 about a face axis.
	# The mass divides out, which is why the loop is written in acceleration.
	var alpha_g := g * (0.5 * sqrt(2.0) * crate_h) * sin(deg_to_rad(45.0)) \
			/ (crate_h * crate_h / 6.0)
	var alpha_dev := UprightLink.STRENGTH_DEFAULT * UprightLink.STRENGTH_DEFAULT \
			* deg_to_rad(45.0)
	note("    at 45 deg gravity gives the crate %.2f rad/s2 of tip and a default "
			% alpha_g + "keep-upright answers with %.2f (%.2fx)"
			% [alpha_dev, alpha_dev / maxf(alpha_g, 1e-6)])
	check("A13 a default keep-upright OUT-TORQUES gravity on the game's own "
			+ "crate", alpha_dev >= alpha_g * 2.0,
			"%.2f against %.2f rad/s2" % [alpha_dev, alpha_g])
	check("A13 ...and it arrives critically damped, because a righting device "
			+ "that overshoots is the wobble it exists to remove",
			is_equal_approx(UprightLink.DAMP_DEFAULT, 1.0),
			"%.2f" % UprightLink.DAMP_DEFAULT)
	check("A13 ...and its strongest setting is still nowhere near the "
			+ "integrator's own limit",
			2.0 * UprightLink.DAMP_MAX * UprightLink.STRENGTH_MAX / 60.0 < 2.0,
			"KD*dt = %.4f at the corner of the range"
			% (2.0 * UprightLink.DAMP_MAX * UprightLink.STRENGTH_MAX / 60.0))

	# ====================================================================
	#  THE UTILITY WAVE'S SIX. Same rule as everything above: every default
	#  here is a RATIO against something the game already ships, so moving
	#  that thing re-checks the default rather than quietly breaking it.
	# ====================================================================

	# --- 14. Lamp -----------------------------------------------------------
	# The brightness default IS the work lamp's own `light_energy`, which is not
	# a taste number: `entity_props.py` derives it from §2.4's headroom (sunlit
	# plaza ~0.60 of scene linear against a 1.32 ceiling) and `entity_lamp.gd`
	# re-measures it over forty patches of concrete every run. A floodlight that
	# arrived brighter than the fixture the yard already audits would be a
	# hard-rule-4 breach nobody had measured.
	var work_lamp_e := ToolEntity.num("ent_lamp", "light_energy", 0.0)
	var work_lamp_r := ToolEntity.num("ent_lamp", "light_range", 0.0)
	note("    the work lamp is audited at energy %.2f over range %.1f m; the "
			% [work_lamp_e, work_lamp_r] + "floodlight arrives at %.2f over %.1f m"
			% [LampLink.ENERGY_DEFAULT, LampLink.RANGE_DEFAULT])
	check("A14 a floodlight arrives at the brightness the work lamp is AUDITED "
			+ "at", is_equal_approx(LampLink.ENERGY_DEFAULT, work_lamp_e),
			"%.2f against %.2f" % [LampLink.ENERGY_DEFAULT, work_lamp_e])
	check("A14 ...and it throws further than a lamp standing on the floor, "
			+ "because it is aimed",
			LampLink.RANGE_DEFAULT > work_lamp_r * 1.3,
			"%.1f m against %.1f m" % [LampLink.RANGE_DEFAULT, work_lamp_r])
	# §4's whole budget, on one line: the pool may never take the count past 8.
	check("A14 ...and the pool it borrows from cannot break §4's light budget",
			1 + 3 + 1 + LightPool.CAP <= 8,
			"1 sun + 3 interior + 1 screenshot room + CAP %d" % LightPool.CAP)

	# --- 15. Emitter --------------------------------------------------------
	# The rate has to fill the plume without exhausting the pool: `rate x life`
	# is how many puffs are alive at once, and the pool is `EmitterFx.PUFFS`.
	var live_smoke := EmitterLink.RATE_DEFAULT * float(EmitterFx.PROFILE[EmitterFx.SMOKE][0])
	var live_max := EmitterLink.RATE_MAX * float(EmitterFx.PROFILE[EmitterFx.SMOKE][0])
	note("    at the default %.0f/s a smoke plume holds %.1f puffs of a %d-slot "
			% [EmitterLink.RATE_DEFAULT, live_smoke, EmitterFx.PUFFS]
			+ "pool; the fastest setting holds %.1f" % live_max)
	check("A15 the default rate fills a plume rather than dribbling",
			live_smoke > float(EmitterFx.PUFFS) * 0.15,
			"%.1f of %d slots" % [live_smoke, EmitterFx.PUFFS])
	check("A15 ...and the FASTEST setting still fits in the pool, so no setting "
			+ "recycles a live puff", live_max <= float(EmitterFx.PUFFS),
			"%.1f against %d slots" % [live_max, EmitterFx.PUFFS])

	# --- 16. Trail ----------------------------------------------------------
	# A ribbon the buffer cannot hold is a length setting that lies. The floor
	# is `MAX_POINTS x MIN_STEP` — what a prop moving slowly enough to lay a
	# point every minimum step can accumulate.
	var buffer_m := float(TrailLink.MAX_POINTS) * TrailLink.MIN_STEP
	note("    a %d-point buffer at a %.2f m minimum step holds %.2f m of path; "
			% [TrailLink.MAX_POINTS, TrailLink.MIN_STEP, buffer_m]
			+ "the default length is %.1f m" % TrailLink.LENGTH_DEFAULT)
	check("A16 the DEFAULT trail length is one the buffer can actually deliver, "
			+ "at any speed", TrailLink.LENGTH_DEFAULT <= buffer_m,
			"%.1f m asked for, %.2f m of buffer"
			% [TrailLink.LENGTH_DEFAULT, buffer_m])
	check("A16 ...and it is several crate-lengths, so a thrown crate draws an "
			+ "arc rather than a smudge",
			TrailLink.LENGTH_DEFAULT > crate_h * 4.0,
			"%.1f m against a %.2f m crate" % [TrailLink.LENGTH_DEFAULT, crate_h])
	check("A16 ...and every hue it offers is a §3 palette hex",
			TrailLink.HUES.size() == TrailLink.HUE_NAMES.size()
					and TrailLink.HUES.has("#3db8f2"),
			"%s" % [TrailLink.HUES])

	# --- 17. Ignite ---------------------------------------------------------
	# A fire that goes out before it can spread twice is a spread setting nobody
	# would ever see work.
	var jumps := FireLink.TIME_DEFAULT / FireLink.SPREAD_TICK
	var punch := Civilian.damage_from_momentum(Fighter.PUNCH_MOMENTUM)
	var burn := Civilian.damage_from_momentum(FireLink.BURN_MOMENTUM)
	note("    a default fire lasts %.0f s = %.1f spread ticks; a second in it "
			% [FireLink.TIME_DEFAULT, jumps] + "costs %.2f health against a "
			% burn + "brawler's %.2f (%.2f of a punch), i.e. %.1f s to put a "
			% [punch, burn / punch, Civilian.MAX_HEALTH / burn] + "person out")
	check("A17 a default fire lives long enough to spread several times",
			jumps >= 4.0, "%.1f ticks" % jumps)
	check("A17 ...and its damage is the game's ONE curve, not a second number",
			is_equal_approx(FireLink.damage_per_second(), burn),
			"%.4f against %.4f" % [FireLink.damage_per_second(), burn])
	check("A17 ...sized as a real fraction of the one blow a person is already "
			+ "measured against", burn / punch > 0.25 and burn / punch < 0.75,
			"%.3f of a punch" % (burn / punch))
	check("A17 ...and §5 is honest in both directions: steel does not catch",
			float(FireLink.FUEL["metal"]) < FireLink.SPREAD_FUEL
					and float(FireLink.FUEL["wood"]) >= FireLink.SPREAD_FUEL,
			"metal %.2f, wood %.2f, gate %.2f" % [FireLink.FUEL["metal"],
					FireLink.FUEL["wood"], FireLink.SPREAD_FUEL])

	# --- 18. Camera ---------------------------------------------------------
	# A fixed camera you cannot turn should see MORE than the player, not less.
	var player_fov := player.camera.fov
	note("    the player's own camera is %.0f deg; a placed camera arrives at "
			% player_fov + "%.0f deg and renders %d x %d = %d px"
			% [CameraLink.FOV_DEFAULT, CameraLink.FEED_W, CameraLink.FEED_H,
			CameraLink.FEED_W * CameraLink.FEED_H])
	check("A18 a fixed camera arrives WIDER than the player's own, because it "
			+ "cannot be turned", CameraLink.FOV_DEFAULT > player_fov,
			"%.0f deg against %.0f" % [CameraLink.FOV_DEFAULT, player_fov])
	check("A18 ...and the feed is a small fraction of a frame, so §9's second "
			+ "pass stays a second pass",
			float(CameraLink.FEED_W * CameraLink.FEED_H) / (1280.0 * 720.0) < 0.12,
			"%.1f%% of a 1280x720 frame" % (100.0
					* float(CameraLink.FEED_W * CameraLink.FEED_H) / (1280.0 * 720.0)))

	# --- 19. Physics --------------------------------------------------------
	# The per-prop knobs have to REACH past what the world panel can already do,
	# or the tool is a worse copy of F4.
	note("    the world's heaviest preset is %.2fx and the tool reaches %.1fx; "
			% [float(WorldGravity.PRESETS["heavy"]), PhysicsLink.G_MAX]
			+ "wood is mu %.2f and the tool reaches %.2f, against a driven "
			% [float(Props.PHYSICS_PROFILE["wood"]["friction"]),
			float(Props.PHYSICS_PROFILE["wood"]["friction"]) * PhysicsLink.MU_MAX]
			+ "tyre's %.2f" % float(ToolEntity.PHYSICS_PROFILE["rubber"]["friction"]))
	check("A19 the per-prop gravity arrives NEUTRAL, so fitting a device "
			+ "changes nothing", is_equal_approx(PhysicsLink.G_DEFAULT, 1.0)
					and is_equal_approx(PhysicsLink.MU_DEFAULT, 1.0),
			"%.2f / %.2f" % [PhysicsLink.G_DEFAULT, PhysicsLink.MU_DEFAULT])
	check("A19 ...and it reaches past the world panel's own heaviest preset",
			PhysicsLink.G_MAX > float(WorldGravity.PRESETS["heavy"]),
			"%.1fx against %.2fx" % [PhysicsLink.G_MAX,
					WorldGravity.PRESETS["heavy"]])
	check("A19 ...and past a driven tyre's grip, which is the grippiest thing "
			+ "in the game",
			float(Props.PHYSICS_PROFILE["wood"]["friction"]) * PhysicsLink.MU_MAX
					> float(ToolEntity.PHYSICS_PROFILE["rubber"]["friction"]),
			"%.2f against %.2f"
			% [float(Props.PHYSICS_PROFILE["wood"]["friction"]) * PhysicsLink.MU_MAX,
					ToolEntity.PHYSICS_PROFILE["rubber"]["friction"]])
	check("A19 ...and its bounce range covers every material the library ships",
			PhysicsLink.E_MIN <= 0.03 and PhysicsLink.E_MAX
					> float(Props.PHYSICS_PROFILE["plastic"]["bounce"]) * 2.0,
			"%.2f..%.2f against concrete %.2f and plastic %.2f"
			% [PhysicsLink.E_MIN, PhysicsLink.E_MAX,
					Props.PHYSICS_PROFILE["concrete"]["bounce"],
					Props.PHYSICS_PROFILE["plastic"]["bounce"]])


# =====================================================================
#  B. a jet, at its default, on the crate it is bolted to
# =====================================================================
func b_a_jet_lifts_the_crate() -> void:
	note("--- B. a default jet under a crate -----------------------------------")
	await clear_props()
	# FROZEN IN MID-AIR, WHICH IS THE GESTURE THE MANUAL TEACHES FOR THIS.
	# A crate sitting on the plaza has no clickable underside, and holding it up
	# with the beam is not an option — holding and placing are the same hand.
	# So: freeze it in the air, bolt the jet to the face pointing at the ground,
	# hold the key, and let it go.
	# HIGH ENOUGH TO SEE UNDER. The player's eye is 1.85 m off the plaza, so a
	# crate frozen at chest height has an underside nobody can put a crosshair
	# on — the first version of this rig froze it at 1.9 m and every viewpoint
	# `aim_face()` tried was ABOVE the face it was asking for.
	var crate := await place_frozen(CRATE, Vector3(0.0, PLAZA + 3.2, 0.0))
	if not check("a crate frozen in the air to bolt a jet under", crate != null):
		return
	if not await pick_tool("Thruster"):
		check("the Thruster tool is on the belt", false, mount.active_name())
		return
	var t: SandboxTool = mount.active()
	check("B the tool arrives on its default power, untouched",
			is_equal_approx(float(t.get("power")), ThrusterLink.POWER_DEFAULT),
			"%.0f N" % float(t.get("power")))
	# No `want_y`: the default is the prop's own centre height, and `aim_face()`
	# then walks out to the face along `d` itself.
	var hit := await aim_face(crate, Vector3.DOWN)
	if not check("B the jet went on the crate's underside", not hit.is_empty(), ""):
		return
	await click(MOUSE_BUTTON_LEFT)
	await frames(6)
	if not check("B one thruster is on it", links_of("thruster").size() == 1,
			"%d" % links_of("thruster").size()):
		return
	await shot("b01_jet_under_a_frozen_crate")

	# Light it first so the jet is spooled (SPOOL_UP is 9/s and an instant
	# on/off would read as a light switch), THEN let the crate go.
	await pick_tool("Grip Beam")
	if not await aim_from_ring(crate, 3.6):
		await aim_at(crate.global_position)
	await key(KEY_1, true)
	await wait(0.6)
	var y0 := crate.global_position.y
	await tap(KEY_R)
	await wait(2.0)
	var rose := crate.global_position.y - y0
	await key(KEY_1, false)
	await frames(4)
	note("    a default %.0f N jet under the %.2f kg crate raised it %.2f m in 2 s"
			% [ThrusterLink.POWER_DEFAULT,
					float(Props.prop_meta(CRATE).get("mass", 0.0)), rose])
	check("B ...and R really let it go", not GripBeam.is_frozen(crate), "")
	check("B A DEFAULT JET LIFTS THE GAME'S OWN CRATE AGAINST GRAVITY",
			rose > 1.0, "%.2f m in 2 s" % rose)
	await shot("b02_crate_under_thrust")


# =====================================================================
#  C. a jet, at its default, against four wheels at theirs
# =====================================================================
## THE CASE THE SECOND FREE-PLAY WAVE MEASURED, run at both ends in one launch:
## the default jet, and then the same jet wound all the way DOWN with `-`. The
## second is the calibration - it is roughly where the old 450 N default sat
## relative to the brake, and it proves the brake is still there and still real
## rather than that this check has simply been made easy.
func c_a_jet_beats_four_wheels() -> void:
	note("--- C. a default jet against four wheels' idle brake -----------------")
	await clear_props()
	if not await _build_cart():
		return
	var strong := await _jet_run(ThrusterLink.POWER_DEFAULT)
	note("    a DEFAULT %.0f N jet drove the cart %.2f m in 2.5 s"
			% [ThrusterLink.POWER_DEFAULT, strong])
	check("C A DEFAULT JET DRIVES THE CART IT IS BOLTED TO",
			strong > 2.0, "%.2f m in 2.5 s" % strong)
	await shot("c01_default_jet_drives_it")

	var weak := await _jet_run(ThrusterLink.POWER_MIN)
	note("    the same jet wound down to %.0f N with '-' moved it %.2f m"
			% [ThrusterLink.POWER_MIN, weak])
	check("C ...and the engine braking it is beating is still there",
			weak < 1.0, "%.2f m in 2.5 s at %.0f N"
			% [weak, ThrusterLink.POWER_MIN])
	check("C ...so the default is a CHOICE, not a free pass",
			strong > weak * 3.0, "%.2f m against %.2f m" % [strong, weak])

	# ...and the wheels themselves, at their own defaults, on the same machine.
	await pick_tool("Grip Beam")
	await settle([deck], 6.0)
	var p0 := deck.global_position
	await _hold_keys([KEY_1, KEY_3], 3.0)
	var drove := Vector2(deck.global_position.x - p0.x,
			deck.global_position.z - p0.z).length()
	var v_release := deck.linear_velocity.length()
	note("    at its default torque the cart drove %.2f m in 3 s (%.2f m/s at"
			% [drove, v_release])
	note("    the moment the keys came up)")
	check("C the wheel's default torque drives the cart it is bolted to",
			drove > 4.0, "%.2f m in 3 s" % drove)
	# AND IT STOPS. That is what `IDLE_BRAKE` is for and it is the reason the
	# thruster has to be as strong as it is, so the two live in one check.
	var p1 := deck.global_position
	await wait(3.0)
	var coast := Vector2(deck.global_position.x - p1.x,
			deck.global_position.z - p1.z).length()
	note("    ...and it coasted %.2f m in the three seconds after that, ending at"
			% coast)
	note("    %.2f m/s" % deck.linear_velocity.length())
	# THE BAR IS THE DRIVE, NOT A NUMBER. `IDLE_BRAKE`'s own comment predicts
	# "about three seconds and seven metres" for this cart, and what makes that
	# the right behaviour rather than an arbitrary one is that it is well under
	# what the cart covers UNDER POWER in the same three seconds — a brake that
	# let it coast as far as it drove would not be a brake.
	check("C ...and the same default brake stops it rather than letting it coast",
			coast < drove * 0.75 and deck.linear_velocity.length() < 0.6,
			"%.2f m of coast against %.2f m of drive, %.2f m/s left"
			% [coast, drove, deck.linear_velocity.length()])
	await c2_the_breakaway()


# =====================================================================
#  C2. THE RATIO THIS FILE DID NOT HAVE: STARTING A PARKED MACHINE
# =====================================================================
## A1 and A2 are ARITHMETIC — the jet against a crate's weight, and the jet
## against four wheels' idle brake worked out from `IDLE_BRAKE`, `TORQUE_DEFAULT`
## and the tyre radius. Both held at 39/39 through the whole of the wave in which
## **a default jet stopped moving `freeplay_manual`'s cart at all**, because
## neither of them is the quantity that actually decides whether pressing 5 does
## anything: the STATIC HOLD of a parked machine. It is not the idle brake —
## `wheel_link.gd` applies literally nothing while a wheel is parked and its
## drive is zero — and it is not the mass either; it is whatever the machine's
## own contacts happen to add up to, which no constant in this repository
## contains and no ratio here covered.
##
## So it is measured, on the game's own cart, by holding the jet on and walking
## its power UP from the bottom of the range until the cart moves. That number is
## then the thing `POWER_DEFAULT` is held against, exactly as A1 holds it against
## the crate's weight. A machine whose contacts get stickier — a heavier deck, a
## grippier tyre, a wheel placed where it fouls the chassis — moves this number
## and this check, instead of quietly turning key 5 into a dead key.
const BREAKAWAY_MARGIN := 1.5
const BREAKAWAY_FLOOR := 100.0
const BREAKAWAY_STEP := 100.0

func c2_the_breakaway() -> void:
	note("--- C2. what it takes to start a PARKED cart -------------------------")
	await pick_tool("Grip Beam")
	await settle([deck], 6.0)
	if not await _freeze_assembly():
		note("    could not freeze the cart to fit the probe jet")
	if not await pick_tool("Thruster"):
		return
	var t: SandboxTool = mount.active()
	for i in 12:
		if int(t.get("slot")) == 5:
			break
		await scroll(true, 1)
	var fwd := deck.global_basis.x
	fwd.y = 0.0
	fwd = fwd.normalized()
	var hit := await aim_face(deck, -fwd, deck.global_position.y)
	if hit.is_empty():
		hit = await aim_face(deck, fwd, deck.global_position.y)
	if hit.is_empty():
		check("C2 a probe jet could be bolted to the cart", false, "aim failed")
		return
	await click(MOUSE_BUTTON_LEFT)
	await frames(6)
	var links := links_of("thruster")
	if links.is_empty():
		check("C2 a probe jet could be bolted to the cart", false, "no thruster")
		return
	var link := links[0] as ThrusterLink
	await pick_tool("Grip Beam")
	if not await aim_from_ring(deck, 4.4):
		await aim_at(deck.global_position)
	await tap(KEY_R)
	await frames(8)
	# LET IT PARK PROPERLY. `settle()` returns on ten quiet frames, which is
	# sooner than a body actually falls asleep, and this measurement is about a
	# machine that has been standing still — so it is given the time to become
	# one.
	await settle([deck], 8.0)
	await wait(1.5)
	var start := deck.global_position
	var broke := 0.0
	await key(KEY_5, true)
	var n := BREAKAWAY_FLOOR
	while n <= ThrusterLink.POWER_MAX:
		link.set("power", n)
		var el := 0.0
		while el < 0.5:
			await _tree.physics_frame
			el += 1.0 / 60.0
		if deck.global_position.distance_to(start) > 0.10:
			broke = n
			break
		n += BREAKAWAY_STEP
	await key(KEY_5, false)
	await frames(10)
	var wheel_r := ToolEntity.num("tool_wheel", "radius", WheelLink.FALLBACK_RADIUS)
	var brake_n := 4.0 * WheelLink.IDLE_BRAKE * WheelLink.TORQUE_DEFAULT / wheel_r
	note("    the parked cart first moved at %.0f N; four wheels' idle brake is"
			% broke)
	note("    %.0f N and the default jet is %.0f N -> %.2fx the breakaway"
			% [brake_n, ThrusterLink.POWER_DEFAULT,
			0.0 if broke <= 0.0 else ThrusterLink.POWER_DEFAULT / broke])
	check("C2 the cart HAS a measurable static breakaway", broke > 0.0,
			"%.0f N" % broke)
	check("C2 A DEFAULT JET BREAKS A PARKED CART AWAY FROM REST, with margin",
			broke > 0.0 and ThrusterLink.POWER_DEFAULT >= broke * BREAKAWAY_MARGIN,
			"%.0f N against a measured %.0f N breakaway = %.2fx, bar %.2fx"
			% [ThrusterLink.POWER_DEFAULT, broke,
			0.0 if broke <= 0.0 else ThrusterLink.POWER_DEFAULT / broke,
			BREAKAWAY_MARGIN])
	# ...AND THE CALIBRATION. If the breakaway were under the smallest jet the
	# menu can make, this check could never fail and would be measuring nothing.
	check("C2 ...and it is a real threshold, not a free pass",
			broke > ThrusterLink.POWER_MIN,
			"breakaway %.0f N against the weakest jet the tool can make, %.0f N"
			% [broke, ThrusterLink.POWER_MIN])
	for i in 5:
		if links_of("thruster").is_empty():
			break
		await tap(KEY_Z)
		await frames(10)
	await settle([deck], 6.0)


# =====================================================================
#  D. a balloon, at its default, on the crate it is tied to
# =====================================================================
func d_a_balloon_lifts_the_crate() -> void:
	note("--- D. a default balloon on a crate ----------------------------------")
	await clear_props()
	var crate := await place(CRATE, 0.0, 0.0)
	if not check("a crate to tie a balloon to", crate != null):
		return
	if not await pick_tool("Balloon"):
		check("the Balloon tool is on the belt", false, mount.active_name())
		return
	var t: SandboxTool = mount.active()
	check("D the tool arrives on its default lift, untouched",
			is_equal_approx(float(t.get("lift")), BalloonLink.LIFT_DEFAULT),
			"%.0f kg" % float(t.get("lift")))
	var top := await click_top(crate)
	if not check("D the balloon went on the crate's top face", not top.is_empty(), ""):
		return
	await frames(8)
	if not check("D one balloon is tied on", links_of("balloon").size() == 1,
			"%d" % links_of("balloon").size()):
		return
	var y0 := crate.global_position.y
	await wait(6.0)
	var rose := crate.global_position.y - y0
	note("    a default %.0f kg balloon raised the %.2f kg crate %.2f m in 6 s"
			% [BalloonLink.LIFT_DEFAULT,
					float(Props.prop_meta(CRATE).get("mass", 0.0)), rose])
	check("D A DEFAULT BALLOON GETS THE GAME'S OWN CRATE OFF THE GROUND",
			rose > 1.0, "%.2f m in 6 s" % rose)
	await shot("d01_balloon_on_the_crate")


# =====================================================================
#  E. a charge, at its default, in a stack of the game's own crates
# =====================================================================
func e_a_charge_scatters_a_stack() -> void:
	note("--- E. a default charge in a crate stack -----------------------------")
	await clear_props()
	var half: float = float(Props.prop_meta(CRATE).get("half_height", 0.5))
	var stack: Array = []
	for i in 3:
		var b := Props.spawn(CRATE, Transform3D(Basis.IDENTITY,
				Vector3(0.0, PLAZA + half + 0.02 + float(i) * (half * 2.0 + 0.01), 0.0)))
		stack.append(b)
		await frames(3)
	await settle(stack, 8.0)
	var before: Array = []
	for b in stack:
		before.append((b as RigidBody3D).global_position)
	if not await pick_tool("Dynamite"):
		check("the Dynamite tool is on the belt", false, mount.active_name())
		return
	var t: SandboxTool = mount.active()
	check("E the tool arrives on its default strength and radius, untouched",
			is_equal_approx(float(t.get("strength")), DynamiteLink.STRENGTH_DEFAULT)
			and is_equal_approx(float(t.get("radius")), DynamiteLink.RADIUS_DEFAULT),
			"%.0f Ns / %.1f m"
			% [float(t.get("strength")), float(t.get("radius"))])
	if not await click_prop(stack[0] as RigidBody3D, 4.0):
		check("E a charge went on the bottom crate", false, "")
		return
	await frames(6)
	if not check("E a charge is stuck to the bottom crate",
			links_of("charge").size() == 1, "%d" % links_of("charge").size()):
		return
	await tap(KEY_1)
	await wait(3.5)
	var moved := 0.0
	for i in stack.size():
		var b := stack[i] as RigidBody3D
		if is_instance_valid(b):
			moved = maxf(moved, before[i].distance_to(b.global_position))
	note("    a default %.0f Ns / %.1f m charge threw the furthest crate %.2f m"
			% [DynamiteLink.STRENGTH_DEFAULT, DynamiteLink.RADIUS_DEFAULT, moved])
	check("E A DEFAULT CHARGE SCATTERS A STACK OF THE GAME'S OWN CRATES",
			moved > 3.0, "the furthest went %.2f m" % moved)
	await shot("e01_stack_blown")


# =====================================================================
#  F. a rope, at its default slack
# =====================================================================
## The Rope's default is the one setting here with no measured failure behind
## it, so the bar is what "slack" is supposed to mean rather than a guess at a
## number: enough rope that it visibly SAGS (§1 asks for that in as many words),
## and few enough metres that it still HOLDS what you tied.
func f_a_rope_at_its_default_slack() -> void:
	note("--- F. a rope at its default slack -----------------------------------")
	await clear_props()
	var anchor := await place_frozen("prop_crate_metal",
			Vector3(0.0, PLAZA + 3.2, 0.0))
	var hung := await place(CRATE, 0.0, 1.4)
	if not check("something to tie, and something to tie it to",
			anchor != null and hung != null):
		return
	if not await pick_tool("Rope"):
		check("the Rope tool is on the belt", false, mount.active_name())
		return
	var t: SandboxTool = mount.active()
	var slack := float(t.get("slack"))
	if not await click_prop(anchor, 5.0):
		return
	if not await click_prop(hung, 4.0):
		return
	await frames(8)
	if not check("F a rope is tied", constraints_of("rope") == 1,
			"%d ropes" % constraints_of("rope")):
		return
	# WHAT THE SETTING MEANS, READ OFF THE ROPE ITSELF rather than off the tool:
	# `slack` is metres of rope BEYOND the straight line between the two clicks,
	# so the link the tool built has to be exactly that long. A default that
	# quietly resolved to a taut bar would leave §1's "ropes sag" untrue for
	# everybody who never touched the setting.
	var link: RopeLink = null
	for c in ToolConstraint.all(_tree):
		if c is RopeLink:
			link = c as RopeLink
	if not check("F the rope link is there to measure", link != null, ""):
		return
	var span := link.point_a().distance_to(link.point_b())
	note("    tied across %.2f m with the default %.2f m of slack; the rope the"
			% [span, slack])
	note("    tool built is %.2f m long" % link.length)
	check("F the default slack really is metres of rope BEYOND the straight line",
			absf(link.length - (span + slack)) < 0.15,
			"%.3f m of rope against %.3f m of span + %.2f m of slack"
			% [link.length, span, slack])
	# ...and it HOLDS. Let the crate hang free and it must not end up further
	# from the anchor than there is rope.
	await pick_tool("Grip Beam")
	if not await beam_lift(hung, 3.0):
		note("    could not lift the hung crate; measuring it where it is")
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await wait(5.0)
	await settle([hung], 8.0)
	var held := link.point_a().distance_to(link.point_b())
	note("    dropped from 3.0 m it settles %.2f m from the anchor" % held)
	check("F the rope HOLDS what you tied at its default slack",
			held < link.length + 0.25,
			"%.2f m apart against a %.2f m rope" % [held, link.length])
	check("F ...and there is real slack in it to sag with (§1)",
			slack > 0.5, "%.2f m" % slack)
	await shot("f01_rope_at_default_slack")


# =====================================================================
#  plumbing
# =====================================================================
## Pick a prop up with the beam and hold it at `to_y`, without letting go.
func beam_lift(prop: RigidBody3D, to_y: float) -> bool:
	if not await aim_from_ring(prop, 3.4):
		return false
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	if beam.held_body() != prop:
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		return false
	var mark := Vector3(prop.global_position.x, to_y, prop.global_position.z)
	for i in 14:
		player.look_at_point(mark)
		await frames(6)
		if beam.held_body() != prop:
			return false
		if absf(prop.global_position.y - to_y) < 0.25:
			break
	await wait(0.5)
	return beam.held_body() == prop


## Bolt one jet to the cart's deck at `newtons`, run it on key 5 for 2.5 s, then
## take it off again with Z. The power is set through the tool's own `-`/`=`
## path so what is measured is the number a player can actually reach.
func _jet_run(newtons: float) -> float:
	await pick_tool("Grip Beam")
	await settle([deck], 6.0)
	if not await _freeze_assembly():
		note("    could not freeze the cart to fit the jet")
	if not await pick_tool("Thruster"):
		return 0.0
	var t: SandboxTool = mount.active()
	for i in 12:
		if int(t.get("slot")) == 5:
			break
		await scroll(true, 1)
	for i in 80:
		if absf(float(t.get("power")) - newtons) < ThrusterLink.POWER_STEP * 0.5:
			break
		await tap(KEY_EQUAL if float(t.get("power")) < newtons else KEY_MINUS)
		await frames(2)
	# The deck's own long axis is the way the cart faces; the jet goes on the
	# back of it so the push is along that axis.
	var fwd := deck.global_basis.x
	fwd.y = 0.0
	fwd = fwd.normalized()
	var hit := await aim_face(deck, -fwd, deck.global_position.y)
	if hit.is_empty():
		hit = await aim_face(deck, fwd, deck.global_position.y)
	if hit.is_empty():
		check("a jet could be bolted to the cart at %.0f N" % newtons, false, "")
		return 0.0
	await click(MOUSE_BUTTON_LEFT)
	await frames(6)
	if links_of("thruster").is_empty():
		check("a jet could be bolted to the cart at %.0f N" % newtons, false,
				"the click made no thruster")
		return 0.0
	await pick_tool("Grip Beam")
	if not await aim_from_ring(deck, 4.4):
		await aim_at(deck.global_position)
	await tap(KEY_R)
	await frames(8)
	await settle([deck], 8.0)
	var p0 := deck.global_position
	await _hold_keys([KEY_5], 2.5)
	var went := Vector2(deck.global_position.x - p0.x,
			deck.global_position.z - p0.z).length()
	# Take it back off so the next run is the same machine.
	for i in 5:
		if links_of("thruster").is_empty():
			break
		await tap(KEY_Z)
		await frames(10)
	await settle([deck], 6.0)
	return went


func _freeze_assembly() -> bool:
	if not await aim_from_ring(deck, 4.4):
		return false
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(6)
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await frames(2)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(8)
	return GripBeam.is_frozen(deck)


func _hold_keys(keys: Array, secs: float) -> void:
	for k in keys:
		await key(int(k) as Key, true)
	await wait(secs)
	for k in keys:
		await key(int(k) as Key, false)
	await frames(4)


func _build_cart() -> bool:
	rail_l = await _place_exact("prop_girder_metal_short",
			Vector3(0.0, RAIL_Y, -RAIL_Z))
	rail_r = await _place_exact("prop_girder_metal_short",
			Vector3(0.0, RAIL_Y, RAIL_Z))
	deck = await _place_exact("prop_chassis_plate_metal",
			Vector3(0.0, DECK_Y, 0.0))
	await frames(4)
	if not await pick_tool("Weld"):
		return check("the Weld tool is on the belt", false, mount.active_name())
	var ok := await _weld(deck, rail_l)
	ok = ok and await _weld(deck, rail_r)
	if not check("the chassis is welded together", ok,
			"%d welds" % constraints_of("weld")):
		return false
	if not await pick_tool("Wheel"):
		return check("the Wheel tool is on the belt", false, mount.active_name())
	var t: SandboxTool = mount.active()
	check("the wheel tool arrives on its default torque, untouched",
			is_equal_approx(float(t.get("torque")), WheelLink.TORQUE_DEFAULT),
			"%.0f nm" % float(t.get("torque")))
	var placed := 0
	if await _bolt_wheel(rail_l, Vector3.FORWARD, WHEEL_X):
		placed += 1
	if await _bolt_wheel(rail_l, Vector3.FORWARD, -WHEEL_X):
		placed += 1
	await scroll(true, 2)
	await frames(2)
	if await _bolt_wheel(rail_r, Vector3.BACK, -WHEEL_X):
		placed += 1
	if await _bolt_wheel(rail_r, Vector3.BACK, WHEEL_X):
		placed += 1
	if not check("the cart has its four wheels", placed == 4,
			"%d placed" % placed):
		return false
	await pick_tool("Grip Beam")
	await aim_from_ring(deck, 4.0)
	await tap(KEY_R)
	await frames(4)
	await settle([deck], 5.0)
	return check("the cart is on its wheels", not deck.freeze,
			"deck at y=%.4f" % deck.global_position.y)


func _place_exact(id: String, at: Vector3) -> RigidBody3D:
	var b := Props.spawn(id, Transform3D(Basis.IDENTITY, at))
	b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	b.freeze = true
	b.set_meta("gripbeam_frozen", true)
	await frames(2)
	b.global_transform = Transform3D(Basis.IDENTITY, at)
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


func _bolt_wheel(rail: RigidBody3D, face: Vector3, along: float) -> bool:
	var before := links_of(WheelLink.KIND).size()
	var hit := await aim_face(rail, face, RAIL_Y, along)
	if hit.is_empty():
		return false
	await click(MOUSE_BUTTON_LEFT)
	await frames(6)
	return links_of(WheelLink.KIND).size() == before + 1
