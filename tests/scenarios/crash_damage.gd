extends EntityScenario

## A CRASH COSTS THE PILOT SOMETHING NOW, AND A LANDING DOES NOT.
##
## The seated-impact wave closed the opposite hole — the machine you are riding
## is never a blow — and left this one open in writing:
##
##     "A CRASH STILL COSTS THE PILOT NOTHING. `_watch_fall()` fills its ring
##     from `host.velocity`, which is zero while seated, so flying into the
##     ground at 40 m/s does nothing."
##
## It also said why it was left: `contraption_plane` lands from 18 m inside a
## 92/0 run and a bouncy landing would throw the pilot out from under four
## checks still measuring him. So it was landed BEHIND a plane run (94/0 with
## the fix on disk, section K rewritten to measure the thing it was always
## about) and this file is the direct evidence, on a machine simple enough that
## every number in it can be read off the arithmetic.
##
## THE RIG is a chair welded to a 119 kg chassis plate — the "seated on a
## machine" case, not the "sitting on a chair" one, because a welded member has
## no body of its own and everything interesting happens at the weld ROOT. It is
## frozen, put where it is wanted, given a velocity and let go, so each case is
## exactly one number rather than a flight.
##
## FIVE CASES, and three of them are guards that exist because the naive version
## of this fix got them wrong on the running game:
##
##   1. **40 m/s into the plaza costs you the seat.** Knocked down, reason "a
##      hard landing", thrown clear rather than left limp in the seat.
##   2. **A NORMAL LANDING DOES NOT.** A shallow approach — fast forward, gently
##      down — touches the concrete and costs nothing, because what is measured
##      is the delta-v and a shallow landing has almost none.
##   3. **FREEZING THE MACHINE IN MID-AIR IS NOT A CRASH.** A frozen body's
##      `linear_velocity` is a stale field, not a speed. Before the guard,
##      freezing the aeroplane at 52 m with the pilot in it read as **45.75 m/s
##      of hard landing** three times in one `contraption_plane` run.
##   4. **TURNING IS NOT CRASHING.** The fall watch reads the machine's CENTRE
##      and not the seat POINT, because a seat a metre out from a machine
##      turning at 8 rad/s has a velocity vector that swings through 8 m/s while
##      the machine is not accelerating at all. Before that, a hard pull-up read
##      as **16.02 m/s of hard landing** at 35 m of altitude.
##   5. **AND THE STANDING PLAYER IS UNCHANGED**, which is the whole point of
##      using `frame_velocity()`: it IS `host.velocity` when you are on your
##      feet. A 6 m drop still puts you down and a 1 m drop still does not.

const START := Vector3(0.0, PLAZA, 12.0)

var _chair: RigidBody3D
var _plate: RigidBody3D
var _logic: EntityChair
var _pi: PlayerImpact
var _root: RigidBody3D


func run() -> void:
	await boot()
	_pi = PlayerImpact.of(player)
	if not check("the player carries a PlayerImpact", _pi != null):
		return
	await _t_the_rig()
	if _root == null:
		return
	await _t_a_crash()
	await _t_a_landing()
	await _t_a_freeze_is_not_a_crash()
	await _t_a_turn_is_not_a_crash()
	await _t_on_foot_is_unchanged()
	await clear_made()
	note("crash_damage complete")


# =====================================================================
#  the rig
# =====================================================================
func _t_the_rig() -> void:
	note("--- the rig ---------------------------------------------------------")
	_chair = await place("ent_chair", START, 0.0)
	if not check("a chair spawns", _chair != null):
		return
	_plate = Props.spawn("prop_chassis_plate_metal",
			Transform3D(Basis.IDENTITY, START + Vector3(1.4, 0.35, 0.0)))
	if not check("a chassis plate spawns", _plate != null):
		return
	made.append(_plate)
	await settle([_chair, _plate], 8.0)
	var link := WeldLink.weld(_plate, _chair, world)
	await frames(4)
	_root = WeldLink.root_of(_chair)
	check("the chair is welded to the plate", link != null and _root != null
			and _root != _chair, "root is %s" % (_root.name if _root else "-"))
	_logic = SandboxEntity.logic(_chair) as EntityChair
	check("the chair carries seating behaviour", _logic != null)
	if _root == null or _logic == null:
		return
	note("    %.1f kg of machine under the seat" % _root.mass)
	await settle([_root], 8.0)


## Sit down, wherever the machine happens to be.
##
## NOT `EntityScenario.walk_to()`, and the reason is worth writing down: that
## helper compares `under_crosshair()` — the body the RAY hit — against the body
## it was asked for, and a WELD IS A MERGE. Every member's colliders are
## duplicated onto the group root, so a ray at a chair bolted to a plate comes
## back as the plate and `walk_to(chair)` can never succeed. `EntityInteract`
## itself has no such problem (it calls `WeldLink.resolve_part()`), which is why
## the loop below asks the GAME's own prompt whether there is a seat under the
## crosshair rather than asking the ray. That is a better question anyway.
func sit() -> bool:
	if _logic.occupied():
		return true
	var hud := interact()
	if hud == null:
		return false
	var saved_layer := player.collision_layer
	var saved_mask := player.collision_mask
	player.collision_layer = 0
	player.collision_mask = 0
	player.set_physics_process(false)
	var focus := _chair.global_position + Vector3(0.0, 0.15, 0.0)
	var found := false
	for r in [1.5, 2.0, 2.7]:
		if found:
			break
		for i in 16:
			var a := TAU * float(i) / 16.0
			player.velocity = Vector3.ZERO
			player.global_position = _chair.global_position \
					+ Vector3(cos(a) * r, 0.0, sin(a) * r)
			player.global_position.y = PLAZA + 0.05
			await frames(2)
			player.look_at_point(focus)
			await frames(3)
			if hud.prompt_text() == "SIT":
				found = true
				break
	player.collision_layer = saved_layer
	player.collision_mask = saved_mask
	player.set_physics_process(true)
	player.velocity = Vector3.ZERO
	await frames(3)
	if not found or hud.prompt_text() != "SIT":
		note("    (could not get a SIT prompt on the chair; last prompt '%s')"
				% hud.prompt_text())
		return false
	await press_use()
	await frames(3)
	return _logic.occupied()


## Put the machine back on the plaza, upright, empty of momentum, and get the
## player back into it. Everything that follows starts from here.
func reset_rig() -> void:
	if _pi.is_down():
		await _stand_the_player_up()
	_root.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	_root.freeze = true
	await frames(2)
	_root.global_transform = Transform3D(Basis.IDENTITY,
			Vector3(START.x, PLAZA + 1.0, START.z))
	_root.linear_velocity = Vector3.ZERO
	_root.angular_velocity = Vector3.ZERO
	await frames(2)
	_root.freeze = false
	_root.sleeping = false
	await settle([_root], 10.0)


func _stand_the_player_up() -> void:
	var t := 0.0
	while _pi.is_down() and t < 8.0:
		await key(KEY_W, true)
		await frames(4)
		await key(KEY_W, false)
		await frames(6)
		t += 0.2
	await frames(6)


## Freeze the machine, put it at `h` metres over the plaza, let it go with
## `v` metres a second, and watch for `frames_n` physics frames. Returns
## {knocked, dv, speed, seated_at_end}.
func launch(h: float, v: Vector3, frames_n: int) -> Dictionary:
	var knocks0 := _pi.times_knocked()
	_root.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	_root.freeze = true
	await frames(2)
	_root.global_transform = Transform3D(Basis.IDENTITY,
			Vector3(START.x, PLAZA + h, START.z))
	await frames(2)
	_root.freeze = false
	_root.sleeping = false
	_root.linear_velocity = v
	_root.angular_velocity = Vector3.ZERO
	var peak := 0.0
	var worst_dv := 0.0
	for i in frames_n:
		await _tree.physics_frame
		peak = maxf(peak, _root.linear_velocity.length())
		worst_dv = maxf(worst_dv, _pi.last_fall_dv())
	return {"knocked": _pi.times_knocked() > knocks0, "dv": worst_dv,
			"speed": peak, "seated": _logic.occupied(),
			"reason": _pi.last_reason()}


# =====================================================================
#  1. FLYING INTO THE GROUND AT 40 m/s COSTS YOU THE SEAT
# =====================================================================
func _t_a_crash() -> void:
	note("--- 1. a crash ------------------------------------------------------")
	await reset_rig()
	if not check("seated for the crash", await sit()):
		return
	# 15 m of air so the ring is full of the real speed long before the ground
	# arrives, and 40 m/s straight down: the delta-v of the impact IS 40.
	var r := await launch(15.0, Vector3(0.0, -40.0, 0.0), 90)
	note("    the machine hit the plaza at %.1f m/s; the fall watch read %.1f m/s "
			% [r["speed"], r["dv"]] + "against a %.1f m/s bar; reason: '%s'"
			% [PlayerImpact.FALL_DV, r["reason"]])
	check("FLYING INTO THE GROUND AT 40 m/s COSTS THE PILOT THE SEAT",
			bool(r["knocked"]), "knocked=%s, reason '%s'"
			% [r["knocked"], r["reason"]])
	check("...and it is read as a LANDING, not as a blow from the machine",
			String(r["reason"]).contains("landing"), String(r["reason"]))
	check("...at something like the speed it actually arrived at",
			float(r["dv"]) > 30.0, "%.1f m/s of delta-v" % r["dv"])
	check("...and he is out of the seat rather than limp in it",
			not bool(r["seated"]) and EntityInteract.seated_in == null,
			"seated=%s" % r["seated"])
	check("...thrown clear, with the machine's own velocity in the throw",
			_pi.last_eject().length() > 1.0, "%s" % [_pi.last_eject()])
	await shot("crashed")
	await _stand_the_player_up()
	check("...and he gets up again", not _pi.is_down())


# =====================================================================
#  2. A NORMAL LANDING DOES NOT
# =====================================================================
func _t_a_landing() -> void:
	note("--- 2. a normal landing ---------------------------------------------")
	await reset_rig()
	if not check("seated for the landing", await sit()):
		return
	# The shape of a real approach: quick forward, gently down. The same total
	# SPEED as a crash would be no use as a distinction — `contraption_plane`
	# touches down at 21.5 m/s and walks away from it — so what is measured is
	# the delta-v, and a shallow landing has almost none.
	var r := await launch(0.5, Vector3(0.0, -3.0, 16.0), 150)
	note("    touched down off a 16.0 m/s approach at -3.0 m/s of descent; "
			+ "the fall watch's worst reading was %.2f m/s against a %.1f m/s bar"
			% [r["dv"], PlayerImpact.FALL_DV])
	check("A NORMAL LANDING COSTS THE PILOT NOTHING",
			not bool(r["knocked"]) and bool(r["seated"]),
			"knocked=%s seated=%s reason '%s'"
			% [r["knocked"], r["seated"], r["reason"]])
	check("...and it is not close to the bar either",
			float(r["dv"]) < PlayerImpact.FALL_DV * 0.6,
			"%.2f m/s against %.1f" % [r["dv"], PlayerImpact.FALL_DV])
	await shot("landed")


# =====================================================================
#  3. FREEZING THE MACHINE IN MID-AIR IS NOT A CRASH
# =====================================================================
## The defect is reintroduced on every run: the machine is doing 40 m/s and is
## then FROZEN in mid-air, which is what the Grip Beam does, what a save does,
## and what `contraption_plane._reset_to_runway()` does. A frozen body reports a
## `linear_velocity` of zero, so without the guard the ring reads 40 -> 0 and
## the pilot is thrown out of a machine that is standing still in the sky.
func _t_a_freeze_is_not_a_crash() -> void:
	note("--- 3. a freeze is not a crash --------------------------------------")
	await reset_rig()
	if not check("seated for the freeze", await sit()):
		return
	var knocks0 := _pi.times_knocked()
	_root.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	_root.freeze = true
	await frames(2)
	_root.global_transform = Transform3D(Basis.IDENTITY,
			Vector3(START.x, PLAZA + 30.0, START.z))
	await frames(2)
	_root.freeze = false
	_root.sleeping = false
	_root.linear_velocity = Vector3(0.0, -40.0, 0.0)
	for i in 20:
		await _tree.physics_frame
	var flying := _root.linear_velocity.length()
	check("the machine really was doing forty metres a second", flying > 35.0,
			"%.1f m/s" % flying)
	# ...and now somebody freezes it, mid-air, mid-dive.
	_root.freeze = true
	for i in 40:
		await _tree.physics_frame
	note("    frozen at %.1f m up while doing %.1f m/s; the fall watch read "
			% [_root.global_position.y - PLAZA, flying]
			+ "%.2f m/s" % _pi.last_fall_dv())
	check("FREEZING A MACHINE IN MID-AIR IS NOT A CRASH",
			_pi.times_knocked() == knocks0 and _logic.occupied(),
			"knocks %d -> %d, seated=%s, reason '%s'"
			% [knocks0, _pi.times_knocked(), _logic.occupied(), _pi.last_reason()])
	# Put it back on the ground before letting go of it, or the teardown of this
	# section is a seventeen-metre crash in its own right — which is correct
	# behaviour and not what the next section is measuring.
	_root.global_transform = Transform3D(Basis.IDENTITY,
			Vector3(START.x, PLAZA + 0.4, START.z))
	_root.linear_velocity = Vector3.ZERO
	await frames(2)
	_root.freeze = false
	_root.sleeping = false
	await settle([_root], 10.0)


# =====================================================================
#  4. TURNING IS NOT CRASHING
# =====================================================================
## The seat POINT's velocity is `v_com + w x r`, so a machine that merely TURNS
## swings the seat's velocity vector without accelerating anything. That is the
## right frame for reading a closing speed and the wrong one for reading an
## impact, and this is the measurement that says so: the seat's velocity vector
## moves far more than the machine's does, and the pilot stays put.
func _t_a_turn_is_not_a_crash() -> void:
	note("--- 4. a turn is not a crash ----------------------------------------")
	await reset_rig()
	if not check("seated for the turn", await sit()):
		return
	var knocks0 := _pi.times_knocked()
	_root.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	_root.freeze = true
	await frames(2)
	_root.global_transform = Transform3D(Basis.IDENTITY,
			Vector3(START.x, PLAZA + 25.0, START.z))
	await frames(2)
	_root.freeze = false
	_root.sleeping = false
	_root.gravity_scale = 0.0            ## so this measures the TURN and nothing else
	_root.linear_velocity = Vector3(12.0, 0.0, 0.0)
	_root.angular_velocity = Vector3(0.0, 8.0, 0.0)
	var seat_swing := 0.0
	var centre_swing := 0.0
	var prev_seat := _logic.seat_velocity()
	var prev_centre := _logic.machine_velocity()
	var worst_dv := 0.0
	for i in 90:
		await _tree.physics_frame
		_root.angular_velocity = Vector3(0.0, 8.0, 0.0)
		var sv := _logic.seat_velocity()
		var cv := _logic.machine_velocity()
		seat_swing = maxf(seat_swing, (sv - prev_seat).length() * 60.0 / 3.0)
		centre_swing = maxf(centre_swing, (cv - prev_centre).length() * 60.0 / 3.0)
		prev_seat = sv
		prev_centre = cv
		worst_dv = maxf(worst_dv, _pi.last_fall_dv())
	note("    spinning at 8 rad/s: the SEAT's velocity vector swings %.1f m/s "
			% seat_swing + "per 3 frames against the CENTRE's %.1f; the fall "
			% centre_swing + "watch read %.2f m/s against a %.1f m/s bar"
			% [worst_dv, PlayerImpact.FALL_DV])
	check("a spinning seat really does swing far more than its machine does",
			seat_swing > centre_swing * 3.0,
			"%.2f m/s against %.2f m/s" % [seat_swing, centre_swing])
	check("TURNING THE MACHINE IS NOT CRASHING IT",
			_pi.times_knocked() == knocks0 and _logic.occupied(),
			"knocks %d -> %d, seated=%s, reason '%s'"
			% [knocks0, _pi.times_knocked(), _logic.occupied(), _pi.last_reason()])
	check("...and the reading stayed well under the bar",
			worst_dv < PlayerImpact.FALL_DV * 0.5,
			"%.2f m/s against %.1f" % [worst_dv, PlayerImpact.FALL_DV])
	_root.gravity_scale = 1.0
	_root.angular_velocity = Vector3.ZERO
	_root.freeze = true
	await frames(2)


# =====================================================================
#  5. AND THE MAN ON HIS FEET IS EXACTLY WHERE HE WAS
# =====================================================================
## `frame_velocity()` IS `host.velocity` when nobody is seated, so this half of
## the model is unchanged by construction — which is a claim worth measuring
## rather than asserting, because the whole fix lives in the line that fills
## this ring.
func _t_on_foot_is_unchanged() -> void:
	note("--- 5. on foot ------------------------------------------------------")
	if _logic.occupied():
		await press_use()
		await frames(4)
	_root.freeze = true
	await frames(2)

	# A drop off a crate: nothing.
	var knocks0 := _pi.times_knocked()
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(-14.0, PLAZA + 1.0, 0.0)
	for i in 90:
		await _tree.physics_frame
	note("    a 1.0 m drop: the fall watch read %.2f m/s" % _pi.last_fall_dv())
	check("a 1 m drop still costs a man on his feet nothing",
			_pi.times_knocked() == knocks0 and not _pi.is_down(),
			"knocks %d -> %d" % [knocks0, _pi.times_knocked()])

	# Off the roof of the white block: still a knockdown.
	knocks0 = _pi.times_knocked()
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(-14.0, PLAZA + 12.0, 0.0)
	for i in 150:
		await _tree.physics_frame
	note("    a 12 m drop: the fall watch read %.2f m/s" % _pi.last_fall_dv())
	check("...and a 12 m drop still puts him on the floor",
			_pi.times_knocked() > knocks0, "knocks %d -> %d"
			% [knocks0, _pi.times_knocked()])
	await _stand_the_player_up()
	check("...and he gets up again", not _pi.is_down())
