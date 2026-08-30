extends "res://tests/scenarios/contraption_plane.gd"

## THE AEROPLANE'S THREE SETTINGS, SWEPT ON THE RUNNING MACHINE IN ONE LAUNCH.
##
## Same shape as `vehicle_tune` beside `vehicle`: it inherits the aeroplane
## `contraption_plane.gd` builds — the same parts, the same tools, the same
## synthesized clicks — and then flies it over a grid of the three numbers a
## player turns with `-` and `=` before placing a panel or a jet:
##
##   * the TAILPLANE's rigging incidence, which is what TRIMS it;
##   * the MAIN WING's rigging incidence, which is the takeoff SPEED;
##   * the JET's power, which decides whether it can take off at all.
##
## Nothing here ships. What ships is the constants at the top of
## `contraption_plane.gd`, and this file is where they came from.
##
## ---------------------------------------------------------------------------
## THE TRIM IS SWEPT AS A GLIDE, NOT AS A TAKEOFF, AND THAT IS THE WHOLE POINT
## ---------------------------------------------------------------------------
## The version of this sweep that shipped inside `contraption_plane` scored each
## tailplane rig on the pitch rate left over after a POWERED takeoff, and it
## picked -4 degrees — a rig that trims the machine nose-up at an angle of
## attack of eighteen degrees, four past its own stall. It scored well because a
## stalled aeroplane oscillating about its stall has a LOW MEAN pitch rate: the
## nose comes up, the wing lets go, the nose drops, and the average of the two
## is near zero. The measurement was of a crash.
##
## Trim is a property of the AIRFRAME and has nothing to do with the engine, so
## it is measured with the engine off, over a window opened and closed at the
## same airspeed (see `_glide()`'s header). A stalled cell cannot fake the angle
## of attack it settles at, how separated the flow over it is, or how far it
## glides for its drop.

const TAIL_SWEEP: Array[float] = [2.0, 4.0, 6.0, 8.0]
const MAIN_SWEEP: Array[float] = [5.0, 8.0]
const POWER_SWEEP: Array[float] = [1100.0, 1200.0]

var best_tail := 0.0


func run() -> void:
	await boot()
	await _build()
	if wings.size() != 5:
		check("an aeroplane to sweep", false, "%d wings" % wings.size())
		return
	await _sweep_trim()
	await _sweep_main()
	await _sweep_power()
	note("plane_tune complete")


# =====================================================================
#  A. THE TAILPLANE RIG — swept as a glide, engine irrelevant
# =====================================================================
func _sweep_trim() -> void:
	note("--- A. tailplane rig, swept as a glide -----------------------------")
	var rows := PackedStringArray()
	var best := -1e9
	for tau in TAIL_SWEEP:
		for w in tails:
			(w as WingLink).incidence = tau
		var g := await _glide(15.0)
		rows.append("%+.1f: alpha %.1f (max %.1f) sigma %.2f  pitch %+.1f deg/s  L/D %.2f (energy %.2f, matched %s)  %.1f m/s"
				% [tau, float(g["alpha"]), float(g["alpha_max"]), float(g["sigma"]),
				float(g["pitch"]), float(g["ratio"]), float(g["ratio_e"]),
				g.get("matched", false), float(g["v"])])
		if float(g["sigma"]) < 0.25 and float(g["alpha_max"]) < WingLink.STALL_DEG \
				and float(g["ratio"]) > best:
			best = float(g["ratio"])
			best_tail = tau
	for r in rows:
		note("    " + r)
	note("    -> best tailplane rig %+.1f deg at %.2f : 1" % [best_tail, best])
	for w in tails:
		(w as WingLink).incidence = best_tail
	check("some tailplane rig glides it unstalled", best > 0.0,
			"best %+.1f deg, %.2f : 1" % [best_tail, best])


# =====================================================================
#  B. THE MAIN WING RIG — the glide again, at the chosen trim
# =====================================================================
func _sweep_main() -> void:
	note("--- B. main wing rig, at the chosen trim ---------------------------")
	var rows := PackedStringArray()
	for rig in MAIN_SWEEP:
		for w in lifters:
			(w as WingLink).incidence = rig
		var g := await _glide(15.0)
		rows.append("%.0f: alpha %.1f sigma %.2f  L/D %.2f (energy %.2f)  launched %.1f m/s"
				% [rig, float(g["alpha"]), float(g["sigma"]), float(g["ratio"]),
				float(g["ratio_e"]), float(g["v"])])
	for r in rows:
		note("    " + r)
	for w in lifters:
		(w as WingLink).incidence = MAIN_RIG


# =====================================================================
#  C. THE JET — take off inside the plaza, then hold the climb attitude
# =====================================================================
func _sweep_power() -> void:
	note("--- C. jet power, flown with the climb-attitude hold ---------------")
	var rows := PackedStringArray()
	for p in POWER_SWEEP:
		var jl := _thruster_link()
		if jl == null:
			break
		jl.power = p
		await _reset_to_runway()
		var r := await _fly([RUN_KEY], 10.0, {"rotate_at": ROTATE_AT, "trace": true})
		var c := await _fly([], 3.0, {})
		rows.append("%.0f N: off at %.1f m/s after %.1f m (%.1f s), climb %.1f m, alpha mean %.1f max %.1f, ended y %.1f, 3 s later %.1f"
				% [p, float(r["v_at_liftoff"]), float(r["run_at_liftoff"]),
				float(r["t_liftoff"]), float(r["climb"]), float(r["alpha_mean"]),
				float(r["alpha_max"]), float(r["y_end"]), float(c["y_end"])])
	for r in rows:
		note("    " + r)
	var jl2 := _thruster_link()
	if jl2 != null:
		jl2.power = ThrusterLink.POWER_DEFAULT
	check("the jet sweep ran", not rows.is_empty(), "%d cells" % rows.size())
