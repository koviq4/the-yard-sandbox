extends VehicleScenario

## THE HANDLING SWEEP — every constant the Yard Buggy drives on, measured in ONE
## Godot launch, on the real machine, through the real keys.
##
## Nothing in `seat_drive.gd` or in the buggy's own bind slots was chosen by
## reasoning about it. This file drives the same machine over the same 4-second
## run with each candidate value in turn and prints what each one buys, and the
## numbers it prints are what NOTES.md records. It exists as its own scenario
## for the same reason `grip_speed_tune` and `tp_camera_tune` do: a sweep is not
## a regression test, it is the evidence for one, and it must be re-runnable
## when somebody changes a mass.
##
## THE FOUR THINGS BEING SWEPT
##   torque      WheelLink.torque, per wheel, N*m
##   top speed   WheelLink.top_speed, rad/s at the rim (x 0.30 m = m/s)
##   STEER_GAIN  how much authority A/D take from the throttle while rolling
##   PIVOT_GAIN  ...and with the throttle shut, where the two sides counter-rotate
##
## WHAT IS MEASURED FOR EACH CELL
##   distance in 4 s from rest, peak speed, the braking distance on S, the
##   radius of the circle W+D actually drew (fitted through three samples of the
##   real path, not derived from the steering numbers), and the yaw rate of a
##   pivot on the spot.

const RUN := 4.0                        ## seconds of throttle per cell
const TURN := 4.0
const PIVOT := 3.0
const LANE_Z := -14.0                   ## a clear run up the middle of the plaza
const LANE_X := 0.0

var _rows: Array = []


func run() -> void:
	await boot()
	await clear_props()
	await a_it_stands_up()
	await b_you_can_get_in()
	await c_drive_sweep()
	await d_steer_sweep()
	await d2_the_heavy_case()
	await e_summary()
	note("vehicle_tune complete")


# =====================================================================
#  A. it exists, it has wheels, and it is standing on them
# =====================================================================
func a_it_stands_up() -> void:
	note("--- A. the machine ---------------------------------------------------")
	check("the buggy is in the entity library", ToolEntity.has(BUGGY))
	var m := ToolEntity.meta(BUGGY)
	note("    sidecar: mass %.2f kg, %d tris, size %s, ride_height %.3f"
			% [float(m.get("mass", 0.0)), int(m.get("tris", 0)), m.get("size", []),
			float(m.get("ride_height", 0.0))])
	note("    track %.3f m, wheelbase %.3f m, ratio %.3f"
			% [float(m.get("track", 0.0)), float(m.get("wheelbase", 1.0)),
			float(m.get("track", 0.0)) / maxf(float(m.get("wheelbase", 1.0)), 0.001)])

	var b := await spawn_buggy(LANE_X, LANE_Z + 4.0)
	if not check("a buggy spawns", b != null):
		return
	var ws := wheels_of(b)
	check("...with four wheels bolted to it", ws.size() == 4, "%d" % ws.size())
	var total := b.mass
	for w in ws:
		total += (w as WheelLink).body_a.mass
	note("    all up: %.2f kg (chassis %.2f + %d wheels)" % [total, b.mass, ws.size()])

	var lo := 1e9
	for w in ws:
		var wb := (w as WheelLink).body_a as RigidBody3D
		lo = minf(lo, wb.global_position.y - (w as WheelLink).radius)
	note("    lowest tread sits at y=%.4f, the plaza is at %.2f" % [lo, PLAZA])
	check("it stands ON its wheels rather than in the concrete",
			absf(lo - PLAZA) < 0.06, "%.4f m of penetration/float" % (lo - PLAZA))
	var clearance := 1e9
	var mm := ToolEntity.meta(BUGGY)
	clearance = b.global_position.y - float(mm.get("half_height", 0.5)) - PLAZA
	note("    frame ground clearance %.3f m (the plaza lip is 0.2 m)" % clearance)
	check("it clears the plaza's own 0.2 m lip", clearance > 0.24,
			"%.3f m" % clearance)

	# THE BIND SLOTS: a vehicle nobody is sitting in is still a cart.
	var bm := bus().slot_map()
	note("    binding panel: %s" % [bm])
	check("the two sides land on the cart's own key pairs",
			bm.has(1) and bm.has(2) and bm.has(3) and bm.has(4), "%s" % [bm])
	await stand(b.global_position + Vector3(4.2, 1.4, -3.6), b.global_position)
	await shot("a01_the_buggy")


# =====================================================================
#  B. E gets you in, and the frames a human looks at
# =====================================================================
func b_you_can_get_in() -> void:
	note("--- B. getting in ----------------------------------------------------")
	var s := seat()
	if not check("the buggy carries seating behaviour", s != null):
		return
	var ok := await walk_to(buggy, seat_point(buggy) + Vector3.UP * 0.05)
	check("a viewpoint exists with the machine under the crosshair", ok)
	var hud := interact()
	await frames(3)
	note("    the prompt reads '%s'" % (hud.prompt_text() if hud else "-"))
	check("it offers a DRIVE, not a SIT", hud != null and hud.prompt_text() == "DRIVE",
			"prompt=%s" % (hud.prompt_text() if hud else "-"))
	await shot("b01_prompt")

	await press_use()
	check("E puts the player in the seat", s.occupied())
	if not s.occupied():
		return
	var eye := player.eye_position().y
	var sy := seat_point(buggy).y
	note("    the seat surface is at y=%.3f, the eye at y=%.3f (%.3f above it)"
			% [sy, eye, eye - sy])
	check("the player is SITTING in it", eye - sy > 0.5 and eye - sy < 1.0,
			"%.3f m above the seat" % (eye - sy))
	check("...and third person came on by itself", player.is_third_person(),
			"third_person=%s" % player.is_third_person())
	await frames(30)
	await shot("b02_seated_third_person")
	# ...and what the driver sees with the camera on the eye.
	await tap(KEY_V)
	await frames(30)
	check("V still works while seated", not player.is_third_person())
	await shot("b03_from_the_driver_s_seat")
	await tap(KEY_V)
	await frames(24)
	check("...and back", player.is_third_person())


# =====================================================================
#  C. torque and top speed
# =====================================================================
func c_drive_sweep() -> void:
	note("--- C. torque x top speed --------------------------------------------")
	var s := seat()
	if s == null or not s.occupied():
		check("seated for the drive sweep", false)
		return
	var grid := [[200.0, 16.0], [260.0, 16.0], [200.0, 22.0], [260.0, 22.0],
			[340.0, 22.0]]
	for cell in grid:
		var t := float(cell[0])
		var v := float(cell[1])
		_set_wheels(t, v)
		await park(buggy, Vector3(LANE_X, buggy.global_position.y, LANE_Z),
				Vector3.BACK)
		await settle(machine(buggy), 4.0)
		var r := await drive(buggy, [KEY_W], RUN)
		# ...and then the brake, which is S: the servo is asked for reverse and
		# spends its whole torque budget opposing the motion it can see.
		var p0: Vector3 = buggy.global_position
		var stopped := await _brake()
		var stop_d: float = Vector2(buggy.global_position.x - p0.x,
				buggy.global_position.z - p0.z).length()
		await settle(machine(buggy), 3.0)
		_rows.append({"kind": "drive", "torque": t, "speed": v,
				"dist": float(r["flat"]), "peak": float(r["peak"]),
				"tilt": float(r["tilt"]), "brake_t": stopped, "brake_d": stop_d})
		note("    torque %5.0f  top %4.1f rad/s (%.2f m/s) : %6.2f m in %.0f s, "
				% [t, v, v * 0.30, r["flat"], RUN]
				+ "peak %5.2f m/s, stops in %.2f s / %.2f m, tilt %.1f deg"
				% [r["peak"], stopped, stop_d, r["tilt"]])
	check("every cell of the torque sweep drove the machine somewhere",
			_all("drive", "dist", 6.0), _table("drive"))


func _brake() -> float:
	await key(KEY_S, true)
	var t := 0.0
	var root := WeldLink.root_of(buggy)
	while t < 4.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		if root == null or not is_instance_valid(root):
			break
		if root.linear_velocity.length() < 0.25:
			break
	await key(KEY_S, false)
	await frames(2)
	return t


# =====================================================================
#  D. the steering gains, at the speed the machine actually ships at
# =====================================================================
## THE FIRST PASS OF THIS SWEEP FOUND A CLIFF RATHER THAN A SLOPE, and the cliff
## was a bug: at `STEER_GAIN` 1.00 the inside side lands on exactly
## `throttle - steer` = 0.000, which drops into `WheelLink`'s idle band and gets
## 19.8% of the drive torque instead of all of it. Measured, that value drove
## **13.84 m dead straight with 0.1 deg of yaw** between neighbours that turned
## 100 and 130 degrees. `SeatDrive.DEAD` closes it, so this pass can sweep past
## 1.0 into the range where the inside side really counter-rotates — which is
## what a zero-turn machine does at full lock, and which the heavier
## player-built cart in section E turns out to need.
func d_steer_sweep() -> void:
	note("--- D. STEER_GAIN and PIVOT_GAIN, at the shipped top speed ------------")
	var s := seat()
	if s == null or not s.occupied():
		check("seated for the steering sweep", false)
		return
	_set_wheels(WheelLink.TORQUE_DEFAULT, Vehicle.SPEED_DEFAULT)
	var was_steer := SeatDrive.STEER_GAIN
	var was_pivot := SeatDrive.PIVOT_GAIN
	for gain in [0.65, 0.85, 1.15, 1.45]:
		SeatDrive.STEER_GAIN = gain
		await park(buggy, Vector3(LANE_X, buggy.global_position.y, LANE_Z),
				Vector3.BACK)
		await settle(machine(buggy), 4.0)
		var r := await drive(buggy, [KEY_W, KEY_D], TURN)
		var rad := turn_radius(r["path"] as Array)
		await settle(machine(buggy), 3.0)
		_rows.append({"kind": "steer", "gain": gain, "yaw": float(r["yaw_abs"]),
				"radius": rad, "dist": float(r["flat"]), "tilt": float(r["tilt"])})
		note("    STEER_GAIN %.2f : W+D for %.0f s -> %6.1f deg of yaw (%.1f deg/s), "
				% [gain, TURN, r["yaw_abs"], float(r["yaw_abs"]) / TURN]
				+ "turning circle radius %5.2f m, travelled %.2f m, tilt %.1f deg"
				% [rad, r["flat"], r["tilt"]])
	SeatDrive.STEER_GAIN = was_steer

	# THE PIVOT. What matters is not the yaw rate — three gains were within 5% of
	# each other on the first pass — but how far the machine WANDERS while it
	# spins, because a pivot is supposed to happen where you are standing.
	for gain in [0.45, 0.62, 0.85]:
		SeatDrive.PIVOT_GAIN = gain
		await park(buggy, Vector3(LANE_X, buggy.global_position.y, LANE_Z),
				Vector3.BACK)
		await settle(machine(buggy), 4.0)
		var r := await drive(buggy, [KEY_D], PIVOT)
		await settle(machine(buggy), 3.0)
		_rows.append({"kind": "pivot", "gain": gain, "yaw": float(r["yaw_abs"]),
				"dist": float(r["flat"]), "tilt": float(r["tilt"])})
		note("    PIVOT_GAIN %.2f : D alone for %.0f s -> %6.1f deg (%.1f deg/s), "
				% [gain, PIVOT, r["yaw_abs"], float(r["yaw_abs"]) / PIVOT]
				+ "centre moved %.2f m, tilt %.1f deg" % [r["flat"], r["tilt"]])
	SeatDrive.PIVOT_GAIN = was_pivot

	check("a steering gain exists that turns the machine",
			_best("steer", "yaw") > 60.0, _table("steer"))
	check("...and a pivot gain that spins it on the spot without wandering",
			_pivot_ok(), _table("pivot"))

	# The picture: mid-corner, from outside.
	await park(buggy, Vector3(LANE_X, buggy.global_position.y, LANE_Z),
			Vector3.BACK)
	await settle(machine(buggy), 4.0)
	await key(KEY_W, true)
	await key(KEY_D, true)
	await wait(1.6)
	await shot("d01_mid_corner")
	await key(KEY_W, false)
	await key(KEY_D, false)
	await settle(machine(buggy), 5.0)
	await get_out()
	check("and you can get out again", not seat().occupied())
	var root := WeldLink.root_of(buggy)
	note("    the machine is doing %.3f m/s after the dismount"
			% root.linear_velocity.length())
	check("GETTING OUT DOES NOT LAUNCH IT", root.linear_velocity.length() < 1.0,
			"%.3f m/s" % root.linear_velocity.length())
	await shot("d02_stood_up")


func _pivot_ok() -> bool:
	for r in _rows:
		if String(r["kind"]) == "pivot" and float(r["yaw"]) > 90.0 \
				and float(r["dist"]) < 3.0:
			return true
	return false


# =====================================================================
#  D2. THE SAME SWEEP ON THE HEAVY CASE: a cart the player built, with a seat
# =====================================================================
## The prefab buggy is 344.68 kg with its track deliberately 18% wider than its
## wheelbase. A cart somebody builds out of library parts is neither: the
## canonical one is a chassis plate, two short girders and four wheels, and with
## a seat block welded on it comes out **over 400 kg** on a 1.41 m track and a
## 1.00 m wheelbase. That is a different point on the friction circle, and a
## steering gain tuned only on the buggy is a gain tuned on the easy machine.
##
## So the same four gains are swept again on the machine the player actually
## builds, and the shipped number has to work on BOTH.
func d2_the_heavy_case() -> void:
	note("--- D2. the same gains on a cart built out of library parts ----------")
	await clear_props()
	Sandbox.cleanup()
	await frames(6)
	if not await _build_cart():
		check("a player-built cart to sweep on", false, "the build failed")
		return
	if await weld_seat_to_cart() == null:
		check("a seat welded to it", false)
		return
	var root := WeldLink.root_of(cart_deck)
	var total := root.mass
	for w in Vehicle.wheels_of(cart_deck):
		total += (w.body_a as RigidBody3D).mass
	note("    the built cart with a seat on it: %.2f kg all up (root %.2f + wheels)"
			% [total, root.mass])
	# THE LOGIC NODE DOES NOT EXIST UNTIL SOMEBODY LOOKS AT THE SEAT. It is
	# adopted lazily by `EntityInteract`, exactly the way a restored entity is
	# (see `SandboxEntity.adopt()`), so it has to be fetched AFTER the walk-up
	# and not before it. The first run of this file read it first, got null, and
	# reported "could not get into the seat" about a seat it was sitting in.
	var got := await get_in_seat(cart_seat)
	var s := SandboxEntity.logic(cart_seat) as SeatDrive
	check("could get into the cart's own seat", got and s != null and s.occupied(),
			"got=%s logic=%s" % [got, s])
	if not got:
		return

	var was := SeatDrive.STEER_GAIN
	for gain in [0.85, 1.15, 1.45]:
		SeatDrive.STEER_GAIN = gain
		await park(cart_deck, Vector3(LANE_X, cart_deck.global_position.y, LANE_Z),
				Vector3.BACK)
		await settle([cart_deck], 4.0)
		var r := await drive(cart_deck, [KEY_W, KEY_D], TURN)
		await settle([cart_deck], 3.0)
		_rows.append({"kind": "cart", "gain": gain, "yaw": float(r["yaw_abs"]),
				"dist": float(r["flat"]), "tilt": float(r["tilt"])})
		note("    (built cart) STEER_GAIN %.2f : %6.1f deg of yaw in %.0f s, "
				% [gain, r["yaw_abs"], TURN]
				+ "travelled %.2f m, tilt %.1f deg" % [r["flat"], r["tilt"]])
	SeatDrive.STEER_GAIN = was
	# THE BAR IS 25 DEGREES IN FOUR SECONDS, and it is set where it is because of
	# what the losing cells do rather than where the winning one lands: the two
	# gains either side of the shipped 1.15 turn this machine **0.7 deg and
	# 5.1 deg**, so anything above about ten separates "it turns" from "it goes
	# straight" unambiguously. 25 is a quarter of a right angle of heading change
	# under a driver's hands, which is a turn by any reading, and it keeps a
	# factor of five over the cells that fail.
	check("A GAIN EXISTS THAT ALSO TURNS THE HEAVY PLAYER-BUILT CART",
			_best("cart", "yaw") > 25.0, _table("cart"))
	await shot("d03_the_built_cart")
	await get_out()


# =====================================================================
#  E. the table
# =====================================================================
func e_summary() -> void:
	note("--- E. the sweep, in one place ---------------------------------------")
	for kind in ["drive", "steer", "pivot", "cart"]:
		note("    %s: %s" % [kind, _table(kind)])


func _set_wheels(t: float, v: float) -> void:
	for w in wheels_of(buggy):
		(w as WheelLink).torque = t
		(w as WheelLink).top_speed = v


func _all(kind: String, field: String, bar: float) -> bool:
	var any := false
	for r in _rows:
		if String(r["kind"]) != kind:
			continue
		any = true
		if float(r[field]) < bar:
			return false
	return any


func _best(kind: String, field: String) -> float:
	var best := -1e9
	for r in _rows:
		if String(r["kind"]) == kind:
			best = maxf(best, float(r[field]))
	return best


func _table(kind: String) -> String:
	var out := PackedStringArray()
	for r in _rows:
		if String(r["kind"]) != kind:
			continue
		var bits := PackedStringArray()
		for k in r.keys():
			if String(k) == "kind":
				continue
			bits.append("%s=%.2f" % [k, float(r[k])])
		out.append("{" + " ".join(bits) + "}")
	return " ".join(out)
