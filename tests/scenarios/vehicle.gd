extends VehicleScenario

## THE VEHICLE YOU SIT IN AND DRIVE.
##
## Walk up to it, get in, drive it, steer it, brake it, reverse it, get out.
## Then everything that stops it being a toy bolted on beside the sandbox: it is
## a real physics body, it drives the real map, and it is first-class in undo,
## cleanup, save/load, the C menu, the colour tool and the Duplicator.
##
## And the piece that matters more than the prefab: **a seat you weld onto a
## cart you built, and then drive that cart from inside it.** Section I builds a
## cart with the game's own tools — real Weld clicks, real Wheel clicks — welds
## a `prop_seat_block_plastic` to its deck, sits in it and drives it. Nothing
## about the machine in section I is a vehicle asset; it is ordinary library
## props plus the same seating code the buggy uses.
##
## Nothing in this file sets a drive value, makes a joint or moves a wheel. Every
## metre travelled is W, S, A or D through the real input path, and every metre
## the number keys move is 1/2/3/4 through the same bus a hand-built cart uses.

const SLOT := "buggy_slot"

var _uid := 0
var _drive_baseline := 0.0


func run() -> void:
	await boot()
	await clear_props()
	Sandbox.cleanup()
	await frames(4)
	await a_it_is_a_machine()
	await b_get_in()
	await c_drive_brake_reverse()
	await d_steer()
	await e_get_out()
	await f_the_map()
	await g_a_real_physics_body()
	await h_the_sandbox()
	await i_a_seat_you_welded_on()
	await j_the_machine_is_not_hitting_you()
	note("vehicle complete")


# =====================================================================
#  A. it is a machine, and it is standing on its wheels
# =====================================================================
func a_it_is_a_machine() -> void:
	note("--- A. the machine ---------------------------------------------------")
	check("the buggy is registered in the Q menu's ENTITIES tab",
			_catalog_has(BUGGY), "%s" % [_catalog_ids()])
	var b := await spawn_buggy(0.0, -12.0)
	if not check("a buggy spawns", b != null):
		return
	var m := ToolEntity.meta(BUGGY)
	var ws := wheels_of(b)
	var total := b.mass
	for w in ws:
		total += ((w as WheelLink).body_a as RigidBody3D).mass
	note("    %s: chassis %.2f kg + %d wheels = %.2f kg all up, %d tris"
			% [String(m.get("display_name", BUGGY)), b.mass, ws.size(), total,
			int(m.get("tris", 0))])
	note("    track %.3f m, wheelbase %.3f m (ratio %.3f), ground clearance %.3f m"
			% [float(m.get("track", 0.0)), float(m.get("wheelbase", 1.0)),
			float(m.get("track", 0.0)) / maxf(float(m.get("wheelbase", 1.0)), 1e-3),
			b.global_position.y - float(m.get("half_height", 0.5)) - PLAZA])
	check("...with four powered wheels on it", ws.size() == 4, "%d" % ws.size())

	# THE COLLIDER MATCHES THE MESH. Nine boxes on the nine structural members,
	# and the envelope of the nine has to be the mesh's own bounding box — a
	# vehicle whose collider is a single hull would have a solid footwell.
	var spec: Dictionary = m.get("collision", {})
	var parts: Array = spec.get("parts", [])
	check("its collider is a compound of real members, not one hull",
			String(spec.get("shape", "")) == "compound" and parts.size() >= 6,
			"%s x%d" % [spec.get("shape", "?"), parts.size()])
	var lo := Vector3(1e9, 1e9, 1e9)
	var hi := -lo
	for p in parts:
		var part: Dictionary = p
		var sz: Array = part.get("size", [0, 0, 0])
		var off: Array = part.get("offset", [0, 0, 0])
		var c := Vector3(float(off[0]), float(off[1]), float(off[2]))
		var h := Vector3(float(sz[0]), float(sz[1]), float(sz[2])) * 0.5
		lo = Vector3(minf(lo.x, c.x - h.x), minf(lo.y, c.y - h.y), minf(lo.z, c.z - h.z))
		hi = Vector3(maxf(hi.x, c.x + h.x), maxf(hi.y, c.y + h.y), maxf(hi.z, c.z + h.z))
	var mesh_size := Vector3(float(m["size"][0]), float(m["size"][1]), float(m["size"][2]))
	var col_size := hi - lo
	note("    mesh bbox %s, collider envelope %s" % [mesh_size, col_size])
	check("...and the collider envelope IS the mesh's bounding box",
			(col_size - mesh_size).length() < 0.08,
			"off by %s" % (col_size - mesh_size))

	# The colour §3 asks for, read off a real frame rather than off the sidecar.
	await stand(b.global_position + Vector3(3.6, 1.35, -3.2), b.global_position)
	await frames(4)
	await shot("a01_the_buggy")

	var bm := bus().slot_map()
	note("    binding panel: %s" % [bm])
	check("its two sides are on the cart's own key pairs, so it is an RC car too",
			bm.has(1) and bm.has(2) and bm.has(3) and bm.has(4), "%s" % [bm])
	# ...and the number keys really move it, with nobody in the seat.
	var r := await drive(b, [KEY_1, KEY_3], 2.0)
	note("    2 s on keys 1+3 with nobody aboard: %.2f m" % r["flat"])
	check("the number keys drive it from outside, like any cart",
			float(r["flat"]) > 3.0, "%.2f m in 2 s" % r["flat"])
	await settle(machine(b), 6.0)


func _catalog_ids() -> Array:
	var out: Array = []
	for e in SpawnCatalog.entries("entities"):
		out.append(String(e["id"]))
	return out


func _catalog_has(id: String) -> bool:
	return _catalog_ids().has(id)


# =====================================================================
#  B. E gets you in
# =====================================================================
func b_get_in() -> void:
	note("--- B. getting in ----------------------------------------------------")
	var s := seat()
	if not check("the buggy carries a driver's seat", s != null):
		return
	await park(buggy, Vector3(0.0, buggy.global_position.y, -12.0), Vector3.BACK)
	await settle(machine(buggy), 5.0)
	var ok := await walk_to(buggy, seat_point(buggy) + Vector3.UP * 0.05)
	check("a viewpoint exists with the machine under the crosshair", ok)
	var hud := interact()
	await frames(3)
	check("it offers to be DRIVEN", hud != null and hud.prompt_text() == "DRIVE",
			"prompt=%s" % (hud.prompt_text() if hud else "-"))
	await shot("b01_walked_up_to_it")

	var stood_at := player.global_position
	await press_use()
	check("E puts the player in the seat", s.occupied() and s.rider() == player)
	if not s.occupied():
		return
	check("...and the interaction handler knows who is seated",
			EntityInteract.seated_in == s)
	var eye := player.eye_position().y
	var sy := seat_point(buggy).y
	note("    seat surface y=%.3f, eye y=%.3f (%.3f above it)" % [sy, eye, eye - sy])
	check("THE PLAYER IS SITTING IN IT, not standing in it",
			eye - sy > 0.5 and eye - sy < 1.0, "%.3f m above the seat" % (eye - sy))
	check("...and over the seat rather than beside it",
			Vector2(player.global_position.x - seat_point(buggy).x,
					player.global_position.z - seat_point(buggy).z).length() < 0.3,
			"%.3f m off the seat"
			% Vector2(player.global_position.x - seat_point(buggy).x,
					player.global_position.z - seat_point(buggy).z).length())
	check("...and somewhere other than where they were standing",
			stood_at.distance_to(player.global_position) > 0.4)
	check("...in third person, which is the only way to see what you are driving",
			player.is_third_person())
	# HOW MUCH THIRD PERSON THE DRIVER ACTUALLY GETS. The camera arm is a sphere
	# cast from the head to 3 m behind and 1.25 m over the right shoulder, and
	# the driver's head is INSIDE the machine, so some of that arm is spent on
	# the machine's own seat back. Reported rather than asserted: the arm belongs
	# to `player.gd` and to another wave, and this is the number whoever tunes it
	# next will want.
	await frames(20)
	note("    seated third person: blend %.2f, the camera sits %.2f m from the head"
			% [player.view_blend(),
			player.camera.global_position.distance_to(player.head.global_position)])
	await frames(24)
	await shot("b02_in_the_seat")

	# Looking around must still work — a driver who cannot look is in a box.
	#
	# THE MOUSE HAS TO BE CAPTURED FOR THAT TO MEAN ANYTHING, and it is not
	# always: `Player._unhandled_input` ignores motion when it is not, and a run
	# that measured 37.8 degrees was followed by one that measured 0.0 with no
	# code change in between. A real player driving always has it captured, so
	# the state is reported and then established rather than assumed.
	note("    the mouse was %s when the drive started"
			% ("captured" if player.mouse_captured else "NOT captured"))
	if not player.mouse_captured:
		player.capture_mouse()
		await frames(2)
	var yaw0 := player.yaw
	await look(Vector2(300.0, 0.0), 8)
	note("    looking around while driving moved the view %.1f deg"
			% rad_to_deg(absf(player.yaw - yaw0)))
	check("you can still look around while driving",
			absf(player.yaw - yaw0) > 0.3, "%.4f rad" % absf(player.yaw - yaw0))
	await look(Vector2(-300.0, 0.0), 8)

	# THE PROMPT IS ON THE SCREEN, AND IT IS ON THE SCREEN WHERE IT WAS DESIGNED
	# TO BE. `EntityInteract` is a Control parented to a Node3D, so its
	# `PRESET_FULL_RECT` resolved against nothing and `size` stayed (0, 0): the
	# seated player's "[E] Get out" was drawn hard against the top-left corner
	# with its first glyphs off the left edge and the rest of it under the
	# bindings panel. It was found by READING A COCKPIT FRAME, not by a check —
	# so there is a check now, and it is about the RECT rather than the string.
	var ei := EntityInteract.ensure(_tree.current_scene)
	await frames(2)
	var pr: Rect2 = ei.prompt_rect() if ei != null else Rect2()
	var vp: Rect2 = _tree.root.get_visible_rect()
	note("    the prompt '%s' is drawn at %s in a %s viewport"
			% [ei.prompt_text() if ei != null else "", pr, vp.size])
	check("the seated player's prompt is drawn on the screen",
			pr.size.x > 1.0 and vp.encloses(pr), "%s inside %s" % [pr, vp])
	check("...under the crosshair, where it was designed to be, and not in the "
			+ "corner under the bindings panel",
			absf(pr.get_center().x - vp.size.x * 0.5) < 2.0
					and pr.position.y > vp.size.y * 0.4,
			"centre x %.1f against %.1f, top y %.1f"
					% [pr.get_center().x, vp.size.x * 0.5, pr.position.y])


# =====================================================================
#  C. W drives it, S brakes and reverses it
# =====================================================================
func c_drive_brake_reverse() -> void:
	note("--- C. drive, brake, reverse -----------------------------------------")
	var s := seat()
	if s == null or not s.occupied():
		check("seated for the drive test", false)
		return
	await park(buggy, Vector3(0.0, buggy.global_position.y, -14.0), Vector3.BACK)
	await settle(machine(buggy), 5.0)
	var f0 := Vehicle.forward_of(buggy)

	var r := await drive(buggy, [KEY_W], 4.0)
	var went: Vector3 = r["delta"]
	var along := went.dot(f0)
	var across := (went - f0 * along).length()
	_drive_baseline = float(r["flat"])
	note("    4 s on W: %.2f m, %.2f m of it along the nose, %.2f m sideways"
			% [r["flat"], along, across])
	note("    mean %.2f m/s, peak %.2f m/s, tilt %.1f deg, deck ripple %.4f m"
			% [r["speed"], r["peak"], r["tilt"], float(r["y_hi"]) - float(r["y_lo"])])

	# ...and what the seat actually ASKED the wheels for, sampled while a key is
	# still down rather than after it was let go.
	await key(KEY_W, true)
	await wait(0.5)
	note("    with W held the seat asks throttle=%.2f left=%.2f right=%.2f"
			% [s.last_throttle, s.last_left, s.last_right])
	var asked_ok := s.last_throttle > 0.9 and s.last_left > 0.9 and s.last_right > 0.9
	await key(KEY_W, false)
	await frames(2)
	check("...and W really is what the seat is reading", asked_ok,
			"throttle=%.2f left=%.2f right=%.2f"
			% [s.last_throttle, s.last_left, s.last_right])
	await settle(machine(buggy), 5.0)
	check("W DRIVES IT A REAL DISTANCE", float(r["flat"]) > 14.0,
			"%.2f m in 4 s" % r["flat"])
	check("...in the direction it is pointing", along > float(r["dist"]) * 0.95,
			"%.2f m along a %.2f m trip" % [along, r["dist"]])
	check("...and it gets up to a real speed", float(r["peak"]) > 5.0,
			"%.2f m/s peak" % r["peak"])
	var rim: float = Vehicle.SPEED_DEFAULT * 0.30
	check("...without exceeding its own wheels' rim speed",
			float(r["peak"]) < rim * 1.12,
			"%.2f m/s against %.2f" % [r["peak"], rim])
	check("...and it does not bounce as it rolls",
			float(r["y_hi"]) - float(r["y_lo"]) < 0.05,
			"%.4f m of ripple" % (float(r["y_hi"]) - float(r["y_lo"])))

	# THE BRAKE. S while rolling forward asks the servo for reverse, so it
	# spends its whole torque budget opposing the motion it can see — which is
	# what a brake is. It is on a movement key and needs no explanation.
	var root := WeldLink.root_of(buggy)
	var v0 := root.linear_velocity.length()
	var p0 := root.global_position
	await key(KEY_W, true)
	await wait(2.5)
	v0 = root.linear_velocity.length()
	p0 = root.global_position
	await key(KEY_W, false)
	await key(KEY_S, true)
	var t := 0.0
	while t < 4.0 and root.linear_velocity.length() > 0.3:
		await _tree.physics_frame
		t += 1.0 / 60.0
	await key(KEY_S, false)
	var stop_d := Vector2(root.global_position.x - p0.x,
			root.global_position.z - p0.z).length()
	note("    S from %.2f m/s stopped it in %.2f s and %.2f m" % [v0, t, stop_d])
	check("S BRAKES IT", t < 2.5 and root.linear_velocity.length() < 0.6,
			"%.2f s, ended at %.3f m/s" % [t, root.linear_velocity.length()])
	check("...in a distance a driver can judge", stop_d < 6.0, "%.2f m" % stop_d)
	await settle(machine(buggy), 4.0)

	# ...and then S keeps going, into reverse.
	var f := Vehicle.forward_of(buggy)
	var rr := await drive(buggy, [KEY_S], 3.0)
	var back := (rr["delta"] as Vector3).dot(f)
	note("    3 s on S from rest: %.2f m, %.2f m of it BACKWARDS" % [rr["flat"], -back])
	check("S REVERSES IT", back < -4.0, "%.2f m along the nose" % back)
	await settle(machine(buggy), 5.0)


# =====================================================================
#  D. A and D steer it
# =====================================================================
func d_steer() -> void:
	note("--- D. steering ------------------------------------------------------")
	var s := seat()
	if s == null or not s.occupied():
		check("seated for the steering test", false)
		return
	await park(buggy, Vector3(-4.0, buggy.global_position.y, -14.0), Vector3.BACK)
	await settle(machine(buggy), 5.0)

	var r := await drive(buggy, [KEY_W, KEY_D], 4.0)
	var rad := turn_radius(r["path"] as Array)
	note("    4 s on W+D: %.1f deg of yaw (%.1f deg/s), turning circle radius %.2f m, "
			% [r["yaw_abs"], float(r["yaw_abs"]) / 4.0, rad]
			+ "travelled %.2f m, tilt %.1f deg" % [r["flat"], r["tilt"]])
	check("W+D STEERS IT THROUGH A MEASURED TURN", float(r["yaw_abs"]) > 60.0,
			"%.1f deg of yaw in 4 s" % r["yaw_abs"])
	check("...on a circle tight enough to use indoors", rad < 5.0,
			"%.2f m of turning radius" % rad)
	check("...without tipping over", float(r["tilt"]) < 12.0,
			"%.1f deg of tilt" % r["tilt"])
	await settle(machine(buggy), 5.0)

	# A is the same manoeuvre the other way, and the SIGN has to be opposite or
	# the derivation of which side is which is wrong.
	var right_turn: float = r["yaw"]
	# FOUR SECONDS, THE SAME AS D GOT. Three was not a fair comparison: the
	# machine goes into the A run from wherever the D run and its settle left it,
	# and one run measured 26.8 deg against D's 108.2 purely on the shorter clock.
	var l := await drive(buggy, [KEY_W, KEY_A], 4.0)
	note("    4 s on W+A: %.1f deg of yaw (D turned %.1f in the same time)"
			% [l["yaw"], right_turn])
	check("A turns it the OTHER way", signf(float(l["yaw"])) != signf(right_turn)
			and absf(float(l["yaw"])) > 30.0,
			"A %.1f deg, D %.1f deg" % [l["yaw"], right_turn])
	await settle(machine(buggy), 5.0)

	# ...and with the throttle shut the two sides counter-rotate and it turns
	# inside its own length.
	#
	# THE MACHINE HAS TO BE STOPPED FIRST, AND `settle()` IS NOT ENOUGH TO SAY
	# THAT IT IS. `SeatDrive` picks `PIVOT_GAIN` over `STEER_GAIN` on one
	# question — "is anything moving" — and its bar is `CREEP` = 0.4 m/s, eight
	# times `settle()`'s 0.05. But `settle()` treats a SLEEPING body as at rest
	# and returns its bool into nothing, so a five-second call that timed out
	# with the buggy still rolling looked exactly like one that succeeded, and
	# the pivot measured afterwards was not a pivot at all: two runs on the same
	# build read **67.9 deg with the centre moving 3.42 m** and **10.9 deg with
	# it moving 5.72 m** against a good run's 286.4 deg over 1.07 m — a machine
	# driving a long curve on `STEER_GAIN`, which is what the gain is FOR at
	# speed. `at_rest()` asks the question the harness has for exactly this
	# ("did anything MOVE over a whole second"), and the precondition is
	# asserted rather than hoped for, so a machine that will not stop fails
	# HERE, where the reason is legible, instead of downstream as a broken
	# pivot.
	# AND IT IS PARKED BACK ON ITS MARK FIRST, THE WAY `vehicle_tune` SWEEPS IT.
	# The W+A run before this one puts 140 degrees of yaw and several metres of
	# scrub into the machine and leaves it wherever that ended — which on the
	# runs this check went red on was most of the way to the slab's edge. The
	# tuner parks between every cell and reads **226.6 deg** for the shipped
	# `PIVOT_GAIN` on this same buggy on this same build; the sweep's WORST cell
	# is 125.4. So the pivot is measured from the same mark and the same heading
	# the steering was, and what varies between them is the input and nothing
	# else.
	await park(buggy, Vector3(-4.0, buggy.global_position.y, -14.0), Vector3.BACK)
	var rest := await at_rest(machine(buggy), 12.0)
	var root_b := machine(buggy)[0] as RigidBody3D
	var creep: float = root_b.linear_velocity.length() if root_b != null else 0.0
	note("    before the pivot: %s; the machine is doing %.3f m/s against "
			% [Scenario.rest_text(rest), creep]
			+ "SeatDrive.CREEP = %.2f, parked at %s" % [SeatDrive.CREEP,
			root_b.global_position if root_b != null else Vector3.ZERO])
	check("the machine is genuinely stopped before the pivot is measured",
			bool(rest["ok"]) and creep < SeatDrive.CREEP * 0.25,
			"%.3f m/s against a %.2f m/s bar" % [creep, SeatDrive.CREEP * 0.25])
	var p := await drive(buggy, [KEY_D], 3.0)
	note("    3 s on D alone: %.1f deg (%.1f deg/s), the centre moved %.2f m"
			% [p["yaw_abs"], float(p["yaw_abs"]) / 3.0, p["flat"]])
	check("D alone spins it on the spot", float(p["yaw_abs"]) > 90.0,
			"%.1f deg" % p["yaw_abs"])
	# ...AND IT IS A TURN, NOT A DRIVE, said as the RATIO it actually is rather
	# than as a number of metres. A pivot is four tyres scrubbing sideways and
	# where the centre ends up is genuinely chaotic — `vehicle_tune`'s own sweep
	# read 2.75 m and this run read 5.11 m for the same gain, so any absolute bar
	# in that range is a coin toss. What is NOT chaotic, and is what the claim
	# actually means, is that a pivot covers a fraction of the ground the same
	# three seconds of throttle would: measured in the same run, against the same
	# machine, on the line above.
	var open_throttle := _drive_baseline * 0.75          ## 3 s of the 4 s run
	note("    ...against %.2f m for the same 3 s with the throttle open"
			% open_throttle)
	check("...on the spot rather than driving off",
			float(p["flat"]) < open_throttle * 0.40,
			"%.2f m while pivoting against %.2f m driving (%.0f%%)"
			% [p["flat"], open_throttle,
			100.0 * float(p["flat"]) / maxf(open_throttle, 0.001)])
	await settle(machine(buggy), 5.0)

	# THE PICTURE: mid-corner, from beside the machine.
	var f := Vehicle.forward_of(buggy)
	var side := f.cross(Vector3.UP).normalized()
	await park(buggy, Vector3(-4.0, buggy.global_position.y, -14.0), Vector3.BACK)
	await settle(machine(buggy), 4.0)
	await key(KEY_W, true)
	await key(KEY_D, true)
	await wait(1.5)
	await shot("d01_mid_corner_from_the_seat")
	await key(KEY_W, false)
	await key(KEY_D, false)
	await settle(machine(buggy), 5.0)
	await shot("d02_after_the_corner")


# =====================================================================
#  E. and E gets you out again, without launching anything
# =====================================================================
func e_get_out() -> void:
	note("--- E. getting out ---------------------------------------------------")
	var s := seat()
	if s == null or not s.occupied():
		check("seated for the dismount test", false)
		return
	var root := WeldLink.root_of(buggy)
	var hud := interact()
	await frames(3)
	check("the prompt offers a way out",
			hud != null and hud.prompt_text() == "GET OUT",
			"prompt=%s" % (hud.prompt_text() if hud else "-"))
	await get_out()
	check("E stands the player up", not s.occupied())
	check("...and clears the seated flag", EntityInteract.seated_in == null)
	await frames(6)
	var gap := Vector2(player.global_position.x - buggy.global_position.x,
			player.global_position.z - buggy.global_position.z).length()
	note("    stood up %.2f m from the machine (exit: %s)" % [gap, s.last_exit])
	note("    the machine is doing %.3f m/s, the player %.3f m/s"
			% [root.linear_velocity.length(), player.velocity.length()])
	check("GETTING OUT DOES NOT LAUNCH THE MACHINE",
			root.linear_velocity.length() < 1.0,
			"it left at %.3f m/s" % root.linear_velocity.length())
	check("...AND DOES NOT LAUNCH THE PLAYER", player.velocity.length() < 4.0,
			"the player left at %.3f m/s" % player.velocity.length())
	check("you end up BESIDE it, not inside it", gap > 1.0, "%.2f m away" % gap)
	check("...and on the ground", absf(player.global_position.y - PLAZA) < 0.8,
			"feet at y=%.3f" % player.global_position.y)
	check("...and the machine is still on its wheels",
			root.global_basis.y.dot(Vector3.UP) > 0.9,
			"up axis %.3f" % root.global_basis.y.dot(Vector3.UP))
	check("...and third person went back to what it was",
			not player.is_third_person(), "third=%s" % player.is_third_person())
	await shot("e01_stood_up")

	# WALK AWAY, not into it: `entity_chair.gd` records what walking a 5 m/s
	# capsule into what you just got out of costs.
	var away := player.global_position - buggy.global_position
	player.set_look(atan2(-away.x, -away.z), 0.0)
	await frames(3)
	var before := player.global_position
	await hold(KEY_W, 0.8)
	note("    holding W after getting out moved the player %.2f m"
			% before.distance_to(player.global_position))
	check("you can walk again", before.distance_to(player.global_position) > 0.6,
			"%.3f m" % before.distance_to(player.global_position))
	await settle(machine(buggy), 4.0)

	# ...and W with nobody in the seat must move the PLAYER and not the machine.
	var was := buggy.global_position
	await hold(KEY_W, 0.8)
	check("W does nothing to an empty machine",
			was.distance_to(buggy.global_position) < 0.2,
			"it moved %.3f m" % was.distance_to(buggy.global_position))


# =====================================================================
#  F. it drives the map
# =====================================================================
func f_the_map() -> void:
	note("--- F. the plaza lip, the curb, the launch ramp, the interior ramp ----")
	var s := seat()
	if s == null:
		return

	# --- 1. UP THE PLAZA'S OWN 0.2 m LIP, from the grass. The slab is 60 m
	# square and stands 0.2 m proud; a machine that stops dead at its own build
	# area's edge is a machine that lives on the plaza for ever.
	await park(buggy, Vector3(0.0, Yard.GRASS_Y + Vehicle.ride_height(BUGGY) + 0.06,
			34.0), Vector3.FORWARD)
	await settle(machine(buggy), 5.0)
	note("    on the grass 4 m off the slab, the machine is %s" % stance(buggy))
	if not await get_in(buggy):
		check("got back in for the map runs", false)
		return
	note("    seated=%s; %s" % [seat().occupied(), stance(buggy)])
	note("    driving the lip: third=%s blend %.2f, camera %.2f m from the head"
			% [player.is_third_person(), player.view_blend(),
			player.camera.global_position.distance_to(player.head.global_position)])
	var y0 := WeldLink.root_of(buggy).global_position.y
	await key(KEY_W, true)
	await wait(0.4)
	note("    0.4 s in: the seat asks throttle=%.2f left=%.2f right=%.2f; %s"
			% [seat().last_throttle, seat().last_left, seat().last_right,
			stance(buggy)])
	await key(KEY_W, false)
	await frames(2)
	var r := await drive(buggy, [KEY_W], 3.0)
	var y1 := WeldLink.root_of(buggy).global_position.y
	note("    at the plaza edge: drove %.2f m, rose %.3f m (the lip is 0.2 m), "
			% [r["flat"], y1 - y0] + "tilt %.1f deg" % r["tilt"])
	check("IT DRIVES UP THE PLAZA'S 0.2 m LIP WITHOUT STOPPING DEAD",
			float(r["flat"]) > 6.0 and y1 - y0 > 0.15,
			"%.2f m travelled, %.3f m of climb" % [r["flat"], y1 - y0])
	await shot("f01_over_the_lip")
	await settle(machine(buggy), 4.0)

	# --- 2. UP THE LAUNCH RAMP, under its own power, still on its wheels.
	var yard: Yard = world.get_node("Yard")
	var base := yard.launch_ramp_base()
	await park(buggy, Vector3(base.origin.x,
			Yard.GRASS_Y + Vehicle.ride_height(BUGGY) + 0.06, base.origin.z),
			Vector3.FORWARD)
	await settle(machine(buggy), 5.0)
	var root := WeldLink.root_of(buggy)
	var ry0 := root.global_position.y
	var rz0 := root.global_position.z
	var rr := await drive(buggy, [KEY_W], 4.0)
	var ry1 := root.global_position.y
	note("    4 s up the launch ramp: y %.3f -> %.3f (%.2f m of climb), z %.1f -> %.1f"
			% [ry0, ry1, ry1 - ry0, rz0, root.global_position.z])
	check("IT CLIMBS THE LAUNCH RAMP UNDER ITS OWN POWER", ry1 > ry0 + 2.0,
			"%.2f m of climb" % (ry1 - ry0))
	check("...still on its wheels",
			rad_to_deg(root.global_basis.y.angle_to(Vector3.UP)) < 25.0,
			"%.1f deg off level"
			% rad_to_deg(root.global_basis.y.angle_to(Vector3.UP)))
	check("...and still in one piece", wheels_of(buggy).size() == 4,
			"%d wheels" % wheels_of(buggy).size())
	await shot("f02_on_the_launch_ramp")
	await settle(machine(buggy), 6.0)

	# --- 3. UP THE BUILDING'S INTERIOR RAMP, which is 12 degrees and 5 m wide.
	#
	# IT IS PUT ON THE RAMP AND NOT IN FRONT OF IT, because there is no room in
	# front of it. `interior_ramp_base()` publishes the foot at `B_X0 + 1.5` =
	# -5.5, the wall's inner face is at `B_X0 + B_WALL` = -6.6, and the ramp's
	# own extended toe reaches back to about -5.2: that is 1.4 m of floor for a
	# 2.5 m machine. The first run of this section parked there and measured
	# **0.00 m travelled** — a buggy with its rear bumper 0.15 m inside a wall.
	#
	# The height comes from a RAY rather than from the map's constants, cast
	# from 3.2 m so it measures the ramp and not the first-floor slab 3.5 m
	# overhead, and the machine is dropped onto it from 0.25 m up because
	# `park()` only applies a yaw and a level machine on a 12 degree slope has to
	# find its own attitude.
	var ib := yard.interior_ramp_base()
	# WHERE THE RAMP ACTUALLY IS, measured rather than assumed. `_ramp()` builds
	# a sloped box whose top face is the surface; a ray from 3.2 m is under the
	# first floor (3.5 m) and over the ramp everywhere along it.
	var probe := PackedStringArray()
	for dx in [1.0, 2.5, 4.0, 6.0, 8.0]:
		probe.append("%.1f:%.3f" % [ib.origin.x + dx,
				ground_at(ib.origin.x + dx, ib.origin.z, 3.2)])
	note("    the interior ramp's surface along +X: %s" % ", ".join(probe))
	var ramp_x := ib.origin.x + 6.0
	var ramp_z := ib.origin.z
	var surf := ground_at(ramp_x, ramp_z, 3.2)
	await park(buggy, Vector3(ramp_x, surf + Vehicle.ride_height(BUGGY) + 0.20,
			ramp_z), Vector3.RIGHT)
	# NOT `settle()`, AND NOT LONG: the idle brake is 528 N against the 703 N of
	# gravity a 345 kg machine feels down a 12 degree slope, so a parked buggy
	# creeps backwards down a ramp for ever and never settles. Half a second is
	# enough for it to land on its wheels and not enough for it to go anywhere.
	await wait(0.55)
	root = WeldLink.root_of(buggy)
	note("    parked on the ramp at %s, up axis %.3f, seated=%s"
			% [root.global_position, root.global_basis.y.dot(Vector3.UP),
			s.occupied()])
	var iy0 := root.global_position.y
	var ix0 := root.global_position.x
	var ir := await drive(buggy, [KEY_W], 3.0)
	var iy1 := root.global_position.y
	note("    3 s up the building's interior ramp: y %.3f -> %.3f (%.2f m), "
			% [iy0, iy1, iy1 - iy0] + "x %.2f -> %.2f, travelled %.2f m, tilt %.1f deg"
			% [ix0, root.global_position.x, ir["flat"], ir["tilt"]])
	check("IT CLIMBS THE BUILDING'S INTERIOR RAMP", iy1 > iy0 + 1.0,
			"%.2f m of climb" % (iy1 - iy0))
	await shot("f03_inside_the_building")
	await get_out()
	await frames(6)


# =====================================================================
#  G. it is a real physics body
# =====================================================================
func g_a_real_physics_body() -> void:
	note("--- G. blast it, flip it, pick it up ---------------------------------")
	await park(buggy, Vector3(0.0, PLAZA + Vehicle.ride_height(BUGGY), -6.0),
			Vector3.BACK)
	await settle(machine(buggy), 5.0)
	var root := WeldLink.root_of(buggy)

	# --- IT IS KNOCKABLE BY A BLAST. The same blast the dynamite and the
	# explosive barrel both go through, at its default radius and strength.
	var at := root.global_position
	await stand(at + Vector3(9.0, 2.2, 6.0), at)
	var before := at
	DynamiteLink.explode(world, at + Vector3(1.6, -0.2, 0.0),
			DynamiteLink.RADIUS_DEFAULT, DynamiteLink.STRENGTH_DEFAULT)
	await frames(4)
	await shot("g01_blast")
	await settle(machine(buggy), 8.0)
	var moved := before.distance_to(root.global_position)
	var up := root.global_basis.y.dot(Vector3.UP)
	note("    a default charge 1.6 m away threw it %.2f m; it came down with its "
			% moved + "up axis at %.3f" % up)
	check("A BLAST KNOCKS IT ABOUT", moved > 0.5, "%.2f m" % moved)
	check("...and it survives it in one piece",
			is_instance_valid(root) and wheels_of(buggy).size() == 4,
			"%d wheels" % wheels_of(buggy).size())

	# --- IT CAN BE RIGHTED WITH THE GRIP BEAM. Put it back on clean plaza first
	# (the blast throws it fifteen metres) and roll it over — but only if the
	# blast has not already done that, which on the run this check was written
	# for it had: a default charge at 1.6 m left it on its roof at -0.965.
	await park(buggy, Vector3(0.0, PLAZA + Vehicle.ride_height(BUGGY), -6.0),
			Vector3.BACK)
	await settle(machine(buggy), 6.0)
	if WeldLink.root_of(buggy).global_basis.y.dot(Vector3.UP) > 0.5:
		await _flip(buggy)
		await settle(machine(buggy), 6.0)
	var flipped := WeldLink.root_of(buggy).global_basis.y.dot(Vector3.UP)
	note("    rolled over: up axis %.3f" % flipped)
	check("(it really is not on its wheels before we right it)", flipped < 0.5,
			"up axis %.3f" % flipped)
	await shot("g02_rolled_over")
	var righted := await _right_with_beam(buggy)
	await settle(machine(buggy), 8.0)
	root = WeldLink.root_of(buggy)
	var back_up: float = root.global_basis.y.dot(Vector3.UP) if is_instance_valid(root) else -1.0
	note("    after the Grip Beam: up axis %.3f (%s)"
			% [back_up, "righted" if righted else "gave up"])
	check("THE GRIP BEAM RIGHTS IT", back_up > 0.85, "up axis %.3f" % back_up)
	await shot("g03_righted")

	# ...and it still drives, which is the only proof that mattered.
	await park(buggy, Vector3(0.0, PLAZA + Vehicle.ride_height(BUGGY), -14.0),
			Vector3.BACK)
	await settle(machine(buggy), 5.0)
	if await get_in(buggy):
		var r := await drive(buggy, [KEY_W], 3.0)
		note("    blown up, flipped and righted, it still drives %.2f m in 3 s"
				% r["flat"])
		check("...and it still drives afterwards", float(r["flat"]) > 8.0,
				"%.2f m in 3 s" % r["flat"])
		await settle(machine(buggy), 5.0)
		await get_out()
		await frames(6)
	else:
		check("...and it still drives afterwards", false, "could not get back in")

	# --- AND IT FREEZES like anything else. RMB freezes what the beam is
	# HOLDING (`GripBeam.secondary_fire()` is one line and it is gated on
	# `_held`), so this is grab, pin, let go — which is exactly how a player
	# freezes a machine in mid-air to bolt something to it.
	await pick_tool("Grip Beam")
	if await aim_from_ring(buggy, 4.4):
		await mouse_button(MOUSE_BUTTON_LEFT, true)
		await frames(8)
		var latched := beam.held_body() != null
		check("the Grip Beam picks the whole machine up", latched,
				"held=%s" % beam.held_body())
		await mouse_button(MOUSE_BUTTON_RIGHT, true)
		await frames(2)
		await mouse_button(MOUSE_BUTTON_RIGHT, false)
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await frames(8)
		var pinned := WeldLink.root_of(buggy)
		check("...and RMB freezes it in mid-air", GripBeam.is_frozen(pinned),
				"frozen=%s freeze=%s" % [GripBeam.is_frozen(pinned), pinned.freeze])
		await shot("g04_frozen")
		if await aim_from_ring(pinned, 4.4):
			await tap(KEY_R)
		await frames(8)
		check("...and R lets it go again", not GripBeam.is_frozen(WeldLink.root_of(buggy)),
				"frozen=%s" % GripBeam.is_frozen(WeldLink.root_of(buggy)))
	else:
		check("the Grip Beam picks the whole machine up", false, "no viewpoint on it")
	await settle(machine(buggy), 5.0)


## Roll the whole machine onto its roof, as one rigid transform.
func _flip(b: RigidBody3D) -> void:
	var bodies := machine(b)
	if bodies.is_empty():
		return
	for x in bodies:
		(x as RigidBody3D).freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		(x as RigidBody3D).freeze = true
	await frames(2)
	var c: Vector3 = (bodies[0] as Node3D).global_position
	var axis := Vehicle.forward_of(b)
	if axis.length() < 0.1:
		axis = Vector3.FORWARD
	var rot := Basis(axis.normalized(), deg_to_rad(115.0))
	var t := Transform3D(rot, c + Vector3.UP * 1.1 - rot * c)
	for x in bodies:
		var rb := x as RigidBody3D
		rb.linear_velocity = Vector3.ZERO
		rb.angular_velocity = Vector3.ZERO
		rb.global_transform = t * rb.global_transform
	await frames(2)
	for x in bodies:
		(x as RigidBody3D).freeze = false
	await frames(4)


## RIGHT IT THE WAY A PLAYER DOES: latch it with the beam, lift it clear of the
## ground by looking up, then hold E and sweep the mouse until its up axis is
## pointing at the sky again, and let go. Nothing here writes a transform; it is
## LMB, E and mouse motion through the real event path, closed-loop on what the
## machine's own up axis is actually doing.
func _right_with_beam(b: RigidBody3D) -> bool:
	await pick_tool("Grip Beam")
	for attempt in 3:
		var root := WeldLink.root_of(b)
		if root == null or not is_instance_valid(root):
			return false
		if root.global_basis.y.dot(Vector3.UP) > 0.90:
			return true
		if not await aim_from_ring(root, 4.6):
			note("    (righting %d: no viewpoint put the crosshair on it)" % attempt)
			continue
		await mouse_button(MOUSE_BUTTON_LEFT, true)
		await frames(8)
		if beam.held_body() == null:
			note("    (righting %d: the beam did not latch — %s under the crosshair)"
					% [attempt, prop_under_crosshair()])
			await mouse_button(MOUSE_BUTTON_LEFT, false)
			await frames(4)
			continue
		# Up and clear of the concrete first, then roll it.
		await look(Vector2(0.0, -150.0), 8)
		await wait(0.8)
		var best := -1.0
		await key(KEY_E, true)
		for i in 60:
			await look(Vector2(0.0, 40.0), 2)
			await frames(3)
			var held := beam.held_body()
			if held == null:
				break
			var up := (held as Node3D).global_basis.y.dot(Vector3.UP)
			best = maxf(best, up)
			if up > 0.90:
				break
		await key(KEY_E, false)
		await frames(4)
		# ...AND THEN SHIFT+E, which is the gesture that actually finishes the
		# job. E on a mouse sweep gets a 345 kg machine ROUGHLY upright — three
		# attempts in one run all peaked at 0.93 and then dropped it back on its
		# roof, because "roughly" is not a state you can let go of. Shift+E
		# rounds the held body onto the world's own 45 degree grid, which from
		# 0.93 is exactly upright, and it is one of the six gestures the manual
		# teaches. Nothing here writes a transform; it is Shift, E and the same
		# angular spring.
		await key(KEY_SHIFT, true)
		await frames(6)
		await key(KEY_E, true)
		await frames(18)
		await key(KEY_E, false)
		await key(KEY_SHIFT, false)
		await wait(1.2)
		var squared := beam.held_body()
		if squared != null:
			best = maxf(best, (squared as Node3D).global_basis.y.dot(Vector3.UP))
		note("    (righting %d: E reached up=%.3f, Shift+E left it at %.3f)"
				% [attempt, best,
				(squared as Node3D).global_basis.y.dot(Vector3.UP) if squared else -9.0])
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await frames(8)
		await settle(machine(b), 6.0)
		var now := WeldLink.root_of(b)
		if now != null and is_instance_valid(now) \
				and now.global_basis.y.dot(Vector3.UP) > 0.90:
			return true
	return false


# =====================================================================
#  H. it is first-class in the sandbox
# =====================================================================
func h_the_sandbox() -> void:
	note("--- H. undo, cleanup, the C menu, colour, the Duplicator, save/load ---")
	await clear_props()
	Sandbox.cleanup()
	await frames(6)

	# --- ONE Z TAKES THE WHOLE MACHINE BACK OUT, not five.
	var depth := Sandbox.undo_depth()
	var b := await spawn_buggy(0.0, -10.0)
	check("spawning it puts exactly ONE step on the undo stack",
			Sandbox.undo_depth() == depth + 1,
			"%d -> %d: %s" % [depth, Sandbox.undo_depth(), Sandbox.undo_labels()])
	var props := Props.all_props().size()
	note("    the yard now holds %d props (chassis + 4 wheels) and %d constraints"
			% [props, ToolConstraint.all(_tree).size()])
	await tap(KEY_Z)
	await frames(8)
	check("ONE PRESS OF Z REMOVES THE WHOLE MACHINE, wheels and all",
			Props.all_props().is_empty() and ToolConstraint.all(_tree).is_empty(),
			"%d props, %d constraints left" % [Props.all_props().size(),
					ToolConstraint.all(_tree).size()])

	# --- CLEANUP.
	b = await spawn_buggy(0.0, -10.0)
	Sandbox.cleanup()
	await frames(8)
	check("cleanup takes it too", Props.all_props().is_empty()
			and ToolConstraint.all(_tree).is_empty(),
			"%d props, %d constraints" % [Props.all_props().size(),
					ToolConstraint.all(_tree).size()])
	check("...and no wheel of it is left bound to a number key",
			bus().slot_map().is_empty(), "%s" % [bus().slot_map()])

	# --- THE C MENU knows what it is and what it weighs.
	b = await spawn_buggy(0.0, -10.0)
	await settle(machine(b), 5.0)
	if await aim_from_ring(b, 4.6):
		await tap(KEY_C)
		await frames(6)
		var cm := Sandbox.context_menu()
		check("the C menu opens on the machine",
				cm != null and cm.is_open() and cm.target() == b,
				"open=%s target=%s" % [cm != null and cm.is_open(),
						cm.target() if cm != null else null])
		await shot("h01_context_menu")
		await tap(KEY_ESCAPE)
		await frames(4)
		if cm != null and cm.is_open():
			await tap(KEY_C)
			await frames(4)
	else:
		check("the C menu opens on the machine", false, "no viewpoint on it")

	# --- COLOUR / MATERIAL. RMB re-materials it; LMB does not paint it, and
	# that is the ENTITY pipeline's rule rather than anything about a vehicle:
	# `SandboxProp.can_repaint()` refuses every `ent_*` and `tool_*` body in the
	# game, because an entity is multi-material and wears BAKED materials rather
	# than one shared `.tres` (see `tool_lib.py`'s header). The chair is carried
	# alongside as the calibration, so this check is a statement about the
	# pipeline and not a special case somebody wrote for the buggy.
	var chair := SandboxEntity.drop_at("ent_chair", 5.0, PLAZA, -10.0)
	await frames(6)
	note("    can_repaint: buggy=%s chair=%s, an ordinary crate=%s"
			% [SandboxProp.can_repaint(b), SandboxProp.can_repaint(chair),
			SandboxProp.can_repaint(Props.spawn("prop_crate_wood_small",
					Transform3D(Basis.IDENTITY, Vector3(8.0, PLAZA + 1.0, -10.0))))])
	check("it is exactly as paintable as every other entity in the game",
			SandboxProp.can_repaint(b) == SandboxProp.can_repaint(chair),
			"buggy=%s chair=%s" % [SandboxProp.can_repaint(b),
					SandboxProp.can_repaint(chair)])
	if await pick_tool("Colour"):
		var kind_was := SandboxProp.kind_of(b)
		# THE MOUSE WHEEL PICKS THE MATERIAL (that is what the tool spends the
		# wheel on), and it has to be moved OFF the machine's own kind first:
		# `ColourTool.secondary_fire()` returns early when the prop already
		# wears the material the tool is holding, and the buggy is steel while
		# the tool happens to start on metal. The first run of this section read
		# "metal -> metal, 201.78 -> 201.78 kg" and was measuring that early
		# return rather than the tool.
		for i in 6:
			if (mount.active() as ColourTool).material_name() != kind_was:
				break
			await scroll(true, 1)
			await frames(2)
		note("    the Colour tool is holding '%s' against the machine's '%s'"
				% [(mount.active() as ColourTool).material_name(), kind_was])
		if await aim_from_ring(b, 4.6):
			# RMB is the material half of the tool. It moves albedo, friction,
			# impact voice AND mass, so it is checked on the mass.
			var mass_was := b.mass
			await click(MOUSE_BUTTON_RIGHT)
			await frames(8)
			note("    material %s -> %s, mass %.2f -> %.2f kg"
					% [kind_was, SandboxProp.kind_of(b), mass_was, b.mass])
			check("the Colour tool RE-MATERIALS it, mass and all",
					SandboxProp.kind_of(b) != kind_was and absf(b.mass - mass_was) > 1.0,
					"%s -> %s, %.2f -> %.2f kg" % [kind_was,
							SandboxProp.kind_of(b), mass_was, b.mass])
			# ...and one press of Z puts it back, so the change is a sandbox
			# change and not a one-way edit.
			await tap(KEY_Z)
			await frames(8)
			check("...and Z puts it back", SandboxProp.kind_of(b) == kind_was,
					"%s" % SandboxProp.kind_of(b))
		else:
			check("the Colour tool RE-MATERIALS it, mass and all", false,
					"could not aim at it")
	for junk in Props.all_props():
		if SandboxProp.prop_id(junk) == "prop_crate_wood_small" \
				or ToolEntity.id_of(junk) == "ent_chair":
			junk.queue_free()
	await frames(4)
	await pick_tool("Grip Beam")

	# --- THE DUPLICATOR copies the whole machine.
	if await pick_tool("Duplicator"):
		var dup := mount.active() as DuplicatorTool
		var p_before := Props.all_props().size()
		var l_before := ToolConstraint.all(_tree).size()
		if await aim_from_ring(b, 5.0):
			await click(MOUSE_BUTTON_LEFT)
			await frames(6)
			check("ONE CLICK COPIES THE WHOLE VEHICLE",
					dup != null and dup.has_copy()
					and dup.copied_parts() == p_before,
					"%d of %d parts" % [dup.copied_parts() if dup else -1, p_before])
			var target := Vector3(6.0, PLAZA, -10.0)
			await stand(target - Vector3(0.0, 0.0, 5.0)
					+ Vector3(0.0, PLAZA + 1.6, 0.0), target)
			await frames(6)
			await click(MOUSE_BUTTON_LEFT)
			await frames(12)
			check("...and pasting it doubles the machine",
					Props.all_props().size() == p_before * 2
					and ToolConstraint.all(_tree).size() == l_before * 2,
					"%d props, %d links" % [Props.all_props().size(),
							ToolConstraint.all(_tree).size()])
			await shot("h02_duplicated")
		else:
			check("ONE CLICK COPIES THE WHOLE VEHICLE", false, "no viewpoint")
	await pick_tool("Grip Beam")

	# --- SAVE, CLEAR, LOAD — AND DRIVE THE ONE THAT CAME BACK.
	await clear_props()
	Sandbox.cleanup()
	await frames(6)
	b = await spawn_buggy(0.0, -14.0)
	await park(b, Vector3(0.0, PLAZA + Vehicle.ride_height(BUGGY), -14.0),
			Vector3.BACK)
	await settle(machine(b), 5.0)
	_uid = SandboxProp.ensure_uid(b)
	check("it saves to a named slot", Sandbox.save_slot(SLOT))
	Sandbox.cleanup()
	await frames(8)
	check("...and the yard is empty again", Props.all_props().is_empty())
	check("the slot loads", Sandbox.load_slot(SLOT))
	await frames(10)
	buggy = SandboxProp.by_uid(_tree, "prop", _uid) as RigidBody3D
	if not check("the machine came back, and is the same machine", buggy != null):
		return
	var ws := wheels_of(buggy)
	check("...with all four wheels back on it", ws.size() == 4, "%d" % ws.size())
	var map := bus().slot_map()
	check("...and both sides back on their number keys",
			map.has(1) and map.has(3), "%s" % [map])
	await settle(machine(buggy), 6.0)
	check("...standing on its tyres rather than on its belly",
			absf(buggy.global_position.y - (PLAZA + Vehicle.ride_height(BUGGY))) < 0.08,
			"y=%.4f, spawned at %.4f"
			% [buggy.global_position.y, PLAZA + Vehicle.ride_height(BUGGY)])
	# ...AND IT IS STILL A VEHICLE, not a cart. The `logic` node is not in the
	# save file; `SandboxState.spawn_body()` adopts it back on the way in.
	var s := seat()
	check("...and it is still something you can get into",
			s != null and s is SeatDrive, "logic=%s" % [SandboxEntity.logic(buggy)])
	await shot("h03_loaded")
	if s != null and await get_in(buggy):
		var r := await drive(buggy, [KEY_W], 4.0)
		note("    4 s on W AFTER the load: %.2f m against %.2f m before it (%.1f%%)"
				% [r["flat"], _drive_baseline,
				100.0 * float(r["flat"]) / maxf(_drive_baseline, 0.001)])
		check("A SAVED VEHICLE IS STILL DRIVABLE AFTER LOADING",
				float(r["flat"]) > _drive_baseline * 0.85,
				"%.2f m against %.2f m" % [r["flat"], _drive_baseline])
		await settle(machine(buggy), 5.0)
		await get_out()
		await frames(6)
	else:
		check("A SAVED VEHICLE IS STILL DRIVABLE AFTER LOADING", false,
				"could not get into the loaded machine")


# =====================================================================
#  I. THE PART THAT MATTERS MORE: a seat you welded onto your own cart
# =====================================================================
## Nothing in this section is a vehicle asset. It is `contraption_cart.gd`'s
## machine — a chassis plate, two girders and four `tool_wheel`s placed by real
## clicks — plus `prop_seat_block_plastic`, which has been in the Vehicle Parts
## family since the props wave and until now was a seat-shaped rock.
func i_a_seat_you_welded_on() -> void:
	note("--- I. weld a seat to a cart you built, and drive it -----------------")
	# GET OUT OF WHATEVER YOU ARE SITTING IN FIRST, and prove it. A seated
	# player is pinned onto the seat by `EntityChair._ride()` on every idle
	# frame, so `aim_face()` — which places the player at four stand-offs and
	# looks — cannot move at all, and every wheel placement in the build below
	# reports "no viewpoint put the crosshair on that face" about a face nothing
	# was wrong with. One run of this file lost the whole section that way.
	if EntityInteract.seated_in != null:
		note("    (still seated at the top of section I; getting out first)")
		await get_out()
	check("nothing is sitting in anything when the build starts",
			EntityInteract.seated_in == null, "%s" % EntityInteract.seated_in)
	await clear_props()
	Sandbox.cleanup()
	await frames(12)
	check("...and the yard is empty for the build",
			Props.all_props().is_empty() and ToolConstraint.all(_tree).is_empty(),
			"%d props, %d constraints" % [Props.all_props().size(),
					ToolConstraint.all(_tree).size()])
	if not await _build_cart():
		check("a player-built cart to put a seat on", false, "the build failed")
		return

	# --- THE SEAT, welded on with the real Weld tool, two clicks.
	# FACING ALONG THE CART, not across it. The seat block's sidecar has no
	# `face_dir`, so `SeatDrive` defaults it to the prop's own +Z; the deck's
	# long axis is its X, so the seat goes on a quarter turn round. Nothing
	# depends on this being right — the seated view follows the machine's yaw as
	# a delta — but a driver facing sideways is a silly picture.
	cart_seat = await place_exact("prop_seat_block_plastic",
			Vector3(-0.35, DECK_Y + 0.0325 + 0.41, 0.0),
			Basis(Vector3.UP, deg_to_rad(90.0)))
	check("a seat block is in the air over the deck", cart_seat != null)
	if not await pick_tool("Weld"):
		check("cycled to the Weld tool", false)
		return
	var before := constraints_of("weld")
	var ok := await click_prop(cart_seat, 4.2)
	ok = ok and await click_prop(cart_deck, 4.6)
	await frames(6)
	check("THE SEAT WELDS ONTO THE CART", constraints_of("weld") == before + 1,
			"%d -> %d welds" % [before, constraints_of("weld")])
	check("...so it is one simulated body with the chassis",
			WeldLink.root_of(cart_seat) == WeldLink.root_of(cart_deck),
			"roots %s / %s" % [WeldLink.root_of(cart_seat),
					WeldLink.root_of(cart_deck)])

	# --- LET THE CHASSIS GO with R, the way a player finishes a cart.
	await pick_tool("Grip Beam")
	if await aim_from_ring(cart_deck, 4.4):
		await tap(KEY_R)
	await frames(6)
	await settle(machine(cart_deck), 6.0)
	check("R lets the finished cart go", not WeldLink.root_of(cart_deck).freeze)
	await stand(cart_deck.global_position + Vector3(4.0, 1.4, -3.2),
			cart_deck.global_position)
	await shot("i01_the_cart_with_a_seat")

	# --- SIT IN IT. The seat is a library prop and a welded member, so this is
	# the whole point: the crosshair has to resolve through the merged collider
	# back to the seat, and the seat has to find the wheels on the same weld
	# root.
	var got := await walk_to(cart_seat, seat_point(cart_seat) + Vector3.UP * 0.05,
			2.2)
	check("a viewpoint exists with the welded SEAT under the crosshair", got)
	var hud := interact()
	await frames(3)
	note("    the prompt on a seat welded to a wheeled cart reads '%s'"
			% (hud.prompt_text() if hud else "-"))
	check("A SEAT WELDED TO A WHEELED CART OFFERS TO BE DRIVEN",
			hud != null and hud.prompt_text() == "DRIVE",
			"prompt=%s" % (hud.prompt_text() if hud else "-"))
	await press_use()
	var s := SandboxEntity.logic(cart_seat) as SeatDrive
	check("E puts the player in the seat you welded on",
			s != null and s.occupied())
	if s == null or not s.occupied():
		return
	note("    it found %d wheels on the same weld root" % s.wheels().size())
	check("...and it drives the wheels welded to the SAME machine",
			s.wheels().size() == 4, "%d wheels" % s.wheels().size())
	var eye := player.eye_position().y
	var sy := seat_point(cart_seat).y
	check("...with the player sitting on it", eye - sy > 0.5 and eye - sy < 1.0,
			"%.3f m above the seat" % (eye - sy))
	await frames(24)
	await shot("i02_driving_your_own_cart")

	# --- AND DRIVE IT, on W and D.
	var r := await drive(cart_deck, [KEY_W], 3.0)
	note("    3 s on W in a cart the player built: %.2f m (%.2f m/s, peak %.2f)"
			% [r["flat"], r["speed"], r["peak"]])
	check("YOU CAN DRIVE A CART YOU BUILT, FROM INSIDE IT",
			float(r["flat"]) > 6.0, "%.2f m in 3 s" % r["flat"])
	await settle(machine(cart_deck), 6.0)
	# W+D ON THE HEAVY CASE, and the bar is set where the sweep says this
	# machine lives rather than where the buggy does. A cart built out of
	# library parts with a seat on it is **413.95 kg on a 1.41 m track and a
	# 1.00 m wheelbase**, against the buggy's 344.68 kg on 1.532/1.300 — a much
	# worse point on the friction circle, and `vehicle_tune.gd`'s D2 measured
	# the whole gain sweep on it: 0.7 deg at 0.85, **39.8 deg at the shipped
	# 1.15**, 5.1 deg at 1.45. A throttle-open turn on this machine is a real
	# turn and a marginal one, so it is asserted as a real turn and the HARD
	# manoeuvre is asserted separately below, where it belongs.
	var t := await drive(cart_deck, [KEY_W, KEY_D], 4.0)
	note("    4 s on W+D in the built cart: %.1f deg of yaw, %.2f m travelled"
			% [t["yaw_abs"], t["flat"]])
	check("...and steer it", float(t["yaw_abs"]) > 15.0,
			"%.1f deg of yaw in 4 s" % t["yaw_abs"])
	await settle(machine(cart_deck), 6.0)
	# ...and the hard turn, which on any skid-steer machine is the pivot: let
	# off the throttle and the two sides counter-rotate. It is the same gesture
	# `1 + 4` is on the number keys, on the key the driver's hand is already on.
	var pv := await drive(cart_deck, [KEY_D], 3.0)
	note("    3 s on D alone in the built cart: %.1f deg (%.1f deg/s), centre moved %.2f m"
			% [pv["yaw_abs"], float(pv["yaw_abs"]) / 3.0, pv["flat"]])
	check("...and pivot it on the spot, which is how you turn one of these hard",
			float(pv["yaw_abs"]) > 60.0, "%.1f deg in 3 s" % pv["yaw_abs"])
	await settle(machine(cart_deck), 6.0)
	await shot("i03_after_the_drive")

	# --- AND GET OUT WITHOUT THROWING YOUR OWN CART ACROSS THE YARD.
	# SETTLE THE WHOLE MACHINE, WHEELS INCLUDED. `settle()` on the deck alone
	# returns as soon as the DECK is quiet, and a cart whose tyres are still
	# turning under it is not at rest — it is a machine waiting for one more
	# contact to grip. The dismount check below is about what STANDING UP does,
	# so what the cart was doing beforehand has to be nothing.
	var rest := await at_rest(machine(cart_deck), 8.0)
	note("    before getting out: %s" % Scenario.rest_text(rest))
	var root := WeldLink.root_of(cart_seat)
	var before_v := root.linear_velocity.length()
	var before_at := root.global_position
	await get_out()
	# ...AND WATCH FOR THE PUSH RATHER THAN SAMPLING AFTER IT. If a dismount
	# ever does throw a machine, the frame it happens on and where the player
	# was standing at the time is the whole diagnosis.
	var worst := 0.0
	var worst_frame := -1
	var worst_gap := 0.0
	for i in 40:
		await _tree.physics_frame
		if not is_instance_valid(root):
			break
		var v := root.linear_velocity.length()
		if v > worst:
			worst = v
			worst_frame = i
			worst_gap = player.global_position.distance_to(root.global_position)
	var went := root.global_position - before_at if is_instance_valid(root) \
			else Vector3.ZERO
	var away := (before_at - player.global_position)
	away.y = 0.0
	note("    the cart peaked at %.3f m/s on physics frame %d after E, with the "
			% [worst, worst_frame] + "player %.2f m from its root" % worst_gap)
	note("    ...and it went %s, which is %s the player (dot %.2f with the "
			% [went, "AWAY FROM" if went.dot(away.normalized()) > 0.0 else "TOWARDS",
			went.normalized().dot(away.normalized()) if went.length() > 1e-3 else 0.0]
			+ "away-from-player direction)")
	await frames(8)
	check("E gets you out of your own cart", not s.occupied())
	# BOTH SIDES OF THE CLAIM. "Standing up did not launch it" is a statement
	# about a CHANGE, and a cart that was already rolling when you got out is a
	# different fact from one that was thrown by the dismount.
	note("    the cart was doing %.3f m/s before the dismount and %.3f m/s after, "
			% [before_v, root.linear_velocity.length()]
			+ "and moved %.3f m in between (exit: %s)"
			% [before_at.distance_to(root.global_position), s.last_exit])
	check("...without launching it", root.linear_velocity.length() < 1.5,
			"%.3f m/s (it was doing %.3f m/s before)"
			% [root.linear_velocity.length(), before_v])
	var gap := Vector2(player.global_position.x - root.global_position.x,
			player.global_position.z - root.global_position.z).length()
	check("...and you end up beside the cart", gap > 1.0, "%.2f m" % gap)
	await shot("i04_out_of_your_own_cart")


# =====================================================================
#  J. THE MACHINE YOU ARE DRIVING IS NOT A PROP THAT HAS HIT YOU
# =====================================================================
## `PlayerImpact` hangs an `Area3D` on the player's capsule and reads every
## `RigidBody3D` in group `prop` that enters it as `mass * relative speed`. A
## seated driver's capsule is buried in the machine, and `host.velocity` is
## zeroed every frame while somebody is seated — so before the reading was taken
## in the SEAT's frame, this buggy's own 202 kg chassis at 6.5 m/s read as a
## 1,300 kg*m/s assault on its driver against a 55 kg*m/s bar. It was found on an
## aeroplane and it was never the aeroplane's: nothing here is vehicle code.
##
## AND A ROTATING MACHINE IS THE CASE A VELOCITY COMPARISON ALONE MISSES. A rigid
## body's `linear_velocity` is its CENTRE's; pivot this buggy on the spot and the
## centre is doing nothing at all while the seat a metre out from it is doing
## metres a second, which reads as an assault every time you turn. That is why
## the machine's own bodies are excluded by IDENTITY (`ride_bodies()`) and not
## merely measured in the right frame — both halves are checked below.
func j_the_machine_is_not_hitting_you() -> void:
	note("--- J. driving the thing does not injure the driver -------------------")
	var pi := PlayerImpact.of(player)
	if not check("the player carries a PlayerImpact to be fooled", pi != null):
		return
	if buggy == null or not is_instance_valid(buggy):
		buggy = await spawn_buggy(0.0, -12.0)
	if buggy == null:
		check("a buggy to drive", false)
		return
	await park(buggy, Vector3(0.0, buggy.global_position.y, -14.0), Vector3.BACK)
	await settle(machine(buggy), 6.0)
	if not await get_in(buggy):
		check("got into the buggy for the impact test", false)
		return
	var sd := seat()
	var root := WeldLink.root_of(buggy)
	var mine: Array = sd.ride_bodies()
	note("    the seat calls %d bodies part of what it is riding" % mine.size())
	check("the seat counts the chassis and all four wheels as itself",
			mine.has(root) and mine.size() >= 5,
			"%d bodies, chassis %s" % [mine.size(), mine.has(root)])

	# --- driving it flat out ---------------------------------------------
	var knocks0 := pi.times_knocked()
	var worst := 0.0
	var counterfactual := 0.0
	var fastest := 0.0
	await key(KEY_W, true)
	for i in 240:
		await _tree.physics_frame
		var v := root.linear_velocity.length()
		fastest = maxf(fastest, v)
		for b in mine:
			if is_instance_valid(b):
				worst = maxf(worst, pi.momentum_from(b as RigidBody3D))
		counterfactual = maxf(counterfactual, root.mass * v)
	await key(KEY_W, false)
	note("    4 s on W: %.2f m/s peak, worst reading off the machine %.1f kg*m/s"
			% [fastest, worst] + ", mass x speed would be %.1f" % counterfactual)
	check("DRIVING THE BUGGY IS NOT A BLOW TO THE MAN DRIVING IT",
			worst == 0.0, "%.3f kg*m/s read" % worst)
	check("...and it was going fast enough to have flattened him before",
			counterfactual > Civilian.IMPACT_MOMENTUM * 5.0,
			"%.1f kg*m/s = %.1f damage on the one curve"
			% [counterfactual, Civilian.damage_from_momentum(counterfactual)])
	check("...so nothing knocked him down", pi.times_knocked() == knocks0,
			"knocks %d -> %d, last: %s"
			% [knocks0, pi.times_knocked(), pi.last_reason()])
	check("...and he is still driving", sd.occupied())

	# --- and pivoting on the spot, which is the case a frame alone misses --
	await coast_to_rest(buggy, 6.0)
	var seat_fastest := 0.0
	var centre_fastest := 0.0
	var frame_only := 0.0
	worst = 0.0
	await key(KEY_D, true)
	for i in 150:
		await _tree.physics_frame
		var sv := sd.seat_velocity()
		seat_fastest = maxf(seat_fastest, sv.length())
		centre_fastest = maxf(centre_fastest, root.linear_velocity.length())
		# WHAT THE FRAME RULE ALONE WOULD HAVE READ off the chassis: the same
		# `mass * closing speed` with the machine NOT excluded by identity. This
		# is the number the second half of the fix exists to refuse.
		frame_only = maxf(frame_only,
				root.mass * (root.linear_velocity - sv).length())
		for b in mine:
			if is_instance_valid(b):
				worst = maxf(worst, pi.momentum_from(b as RigidBody3D))
	await key(KEY_D, false)
	note("    pivoting on D: the seat reached %.2f m/s and the chassis centre "
			% seat_fastest + "%.2f m/s, %.2f m/s apart at worst"
			% [centre_fastest, frame_only / root.mass])
	check("...and a PIVOT is not a blow either", worst == 0.0,
			"%.3f kg*m/s read" % worst)
	check("...which measuring the SEAT'S frame alone would not have managed: "
			+ "the chassis centre and the seat are not the same velocity",
			frame_only > Civilian.IMPACT_MOMENTUM,
			"the frame rule alone reads %.1f kg*m/s off the machine's own "
			% frame_only + "chassis during a pivot, against a %.1f bar"
			% Civilian.IMPACT_MOMENTUM)
	await coast_to_rest(buggy, 6.0)

	# --- KNOCKED OUT OF A MOVING VEHICLE ---------------------------------
	# A crate hanging at the driver's head height in the buggy's path — a low
	# gantry, in effect. It is not frozen and it is not the machine, so what the
	# hitbox reads is the honest closing speed of a 75 kg crate the driver is
	# about to drive his own face into, and the buggy carries on without him.
	if not sd.occupied():
		check("still seated for the ejection test", false)
		return
	# Back on its mark and pointing down the plaza, so the crate below is placed
	# somewhere there is nine metres of runway rather than wherever the pivot
	# happened to leave the nose.
	await park(buggy, Vector3(0.0, buggy.global_position.y, -20.0), Vector3.BACK)
	await settle(machine(buggy), 6.0)
	await frames(4)
	var fwd := Vehicle.forward_of(buggy)
	var head := player.global_position + Vector3(0.0, 1.15, 0.0)
	var crate := Props.spawn("prop_crate_wood",
			Transform3D(Basis.IDENTITY, head + fwd * 9.0))
	if crate == null:
		check("a crate to drive into", false)
		return
	crate.gravity_scale = 0.0
	crate.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	crate.linear_damp = 0.0
	crate.linear_velocity = Vector3.ZERO
	# THE CRATE IS EXCUSED FROM THE MACHINE, AND THAT IS THE RIG RATHER THAN A
	# CHEAT. The first version of this drove the buggy at a hanging crate and
	# nothing happened, correctly: the nose reached it 1.2 m before the driver
	# did, shoved it to 6.5 m/s, and by the time it reached the man it was
	# keeping station with him and closing at nothing. The claim being measured
	# is what a blow does to the DRIVER, so the billiards is taken out of it —
	# and an `Area3D` does not honour a collision exception, which is the entire
	# lesson of this wave, so the hitbox reads the crate exactly as it always did.
	for b in mine:
		if is_instance_valid(b):
			crate.add_collision_exception_with(b as PhysicsBody3D)
	await frames(4)
	var knocks1 := pi.times_knocked()
	var hit_at := 0.0
	var seat_v := Vector3.ZERO
	await key(KEY_W, true)
	for i in 300:
		await _tree.physics_frame
		if not pi.is_down():
			seat_v = sd.seat_velocity()
			hit_at = root.linear_velocity.length()
			continue
		break
	await key(KEY_W, false)
	var down := pi.is_down()
	note("    the buggy was doing %.2f m/s and the seat %.2f m/s when it "
			% [hit_at, seat_v.length()] + "connected; reading %.1f kg*m/s (%s)"
			% [pi.last_momentum(), pi.last_reason()])
	check("DRIVING INTO SOMETHING AT HEAD HEIGHT STILL KNOCKS THE DRIVER DOWN",
			down and pi.times_knocked() == knocks1 + 1,
			"knocks %d -> %d" % [knocks1, pi.times_knocked()])
	if not down:
		crate.queue_free()
		return
	var thrown := pi.last_eject()
	note("    thrown clear at %.2f m/s %s" % [thrown.length(), thrown])
	check("...and he leaves the seat rather than going limp in it",
			EntityInteract.seated_in == null and not sd.occupied(),
			"seated_in=%s occupied=%s" % [EntityInteract.seated_in, sd.occupied()])
	check("...carrying the machine's own speed out with him",
			thrown.length() > maxf(seat_v.length(), 1.0) and thrown.y > 0.5,
			"%.2f m/s out against a seat doing %.2f m/s"
			% [thrown.length(), seat_v.length()])
	await frames(18)
	await shot("knocked_out_of_a_moving_buggy")
	var pelvis := player.body.limb("pelvis") as Node3D
	var gap0 := 0.0
	if pelvis != null:
		gap0 = pelvis.global_position.distance_to(root.global_position)
	await wait(1.2)
	var gap1 := 0.0
	if pelvis != null and is_instance_valid(pelvis):
		gap1 = pelvis.global_position.distance_to(root.global_position)
	note("    the body was %.2f m from the buggy when it left and %.2f m a "
			% [gap0, gap1] + "second later")
	check("...AND HE IS NOT DRAGGED ALONG BY THE MACHINE", gap1 > 0.8,
			"%.2f m from the buggy" % gap1)
	await shot("the_buggy_carried_on_without_him")
	var up := false
	for i in 600:
		await _tree.physics_frame
		if not pi.is_down():
			up = true
			break
	check("...and he gets back up on his own, playing again",
			up and player.is_physics_processing() and player.collision_layer != 0,
			"layer=%d physics=%s"
			% [player.collision_layer, player.is_physics_processing()])
	crate.gravity_scale = 1.0
	crate.linear_damp_mode = RigidBody3D.DAMP_MODE_COMBINE
	crate.linear_damp = Props.LINEAR_DAMP
	await frames(2)
	crate.queue_free()
	await frames(2)
