extends EntityScenario

## THE EXPLOSIVE BARREL — it goes off when it is hit, it uses the DYNAMITE'S
## blast, and one sets off the next.
##
## The check that matters most is the boring-sounding one: that the blast is the
## same blast. The brief asks for the existing dynamite code to be reused rather
## than a second explosion written, so this measures a crate thrown by a barrel
## against the same crate thrown by an actual planted charge of the same radius
## and strength, and insists the two agree. Two implementations could not.

## The gap two bangs must be more than, for the row to be "a run of bangs rather
## than one frame of noise". 1.5 physics ticks: a tick is the finest interval the
## simulation has, so anything at or under one tick IS the same frame, and half a
## tick of slack costs nothing. The healthy row runs at ~9 ticks per link.
const CASCADE_GAP := 1.5 / 60.0

var _barrel: RigidBody3D

## The cascade's clock. A member and not a local because the `detonated` handlers
## that stamp it are lambdas, and a GDScript lambda captures a local by value.
var _clock := 0.0


## Seconds of SIMULATED time since physics tick `f0`, off the engine's own tick
## counter. See the long comment in `_test_they_chain()` for why nothing here
## may count its own frames.
func _since(f0: int) -> float:
	return float(Engine.get_physics_frames() - f0) \
			/ float(Engine.physics_ticks_per_second)


func run() -> void:
	await boot()
	await _test_spawn()
	await _test_impact_sets_it_off()
	await _test_the_blast_is_the_dynamite_blast()
	await _test_they_chain()
	await clear_made()
	note("entity_barrel complete")


func _test_spawn() -> void:
	note("--- 1. a barrel on the plaza ----------------------------------------")
	_barrel = await place("ent_barrel_explosive", Vector3(-20.0, PLAZA, -20.0))
	check("an explosive barrel spawns", _barrel != null)
	if _barrel == null:
		return
	var m := SandboxEntity.meta("ent_barrel_explosive")
	note("    %.2f kg, %s, %d tris, collision %s, blast r=%.1f j=%.0f, trigger %.1f m/s"
			% [_barrel.mass, m["material"], int(m["tris"]),
			(m["collision"] as Dictionary)["shape"],
			float(m["blast_radius"]), float(m["blast_strength"]),
			float(m["trigger_speed"])])
	check("...with a mass measured off its own steel, not typed in",
			_barrel.mass > 15.0 and _barrel.mass < 90.0, "%.3f kg" % _barrel.mass)
	check("...and a cylinder collider like every other drum in the yard",
			String((m["collision"] as Dictionary)["shape"]) == "cylinder")
	# THE ROLLED RIM, AND THE TWO THINGS THAT MAKE IT ONE.
	#
	# This was the only barrel-shaped object in the game without a rim: the
	# edge-geometry wave rebuilt all eight library drums and could not touch
	# entity assets. It has the same rim now, at the same proportions
	# (`props_containers.RIM_R_FACTOR` 1.8 x the rib's radius), and the claim is
	# a measurement rather than a look:
	#
	#   1. A RIM HAS TO REACH THE OUTLINE. That wave's own first attempt sat
	#      flush with the hoops, changed the drum's silhouette at 20 m by ONE
	#      PERCENT and was thrown away — a rim at the hoops' radius never reaches
	#      the outline, and building one that does not is building nothing. So
	#      the mesh's radial extent must now stand PROUD of the collider.
	#   2. AND IT MAY NOT REACH TOO FAR. A drum collides as its BODY, because one
	#      that collides as its widest ring is a drum you cannot rest anything
	#      against, and the mesh/collider gap is fenced at max(0.05 m, 12%) of the
	#      extent. Solving that for a band of proud `p` on radius `r` gives
	#      p <= max(0.025, 0.136 r).
	var sz: Array = m.get("size", [0.6, 0.9, 0.6])
	var col: Dictionary = m["collision"]
	var col_r: float = float(col.get("radius", 0.3))
	var proud: float = float(sz[0]) * 0.5 - col_r
	var ceiling: float = maxf(0.025, 0.136 * col_r)
	note("    the rolled rim stands %.4f m proud of the %.3f m collider "
			% [proud, col_r] + "(mesh %.4f m across); the collider-bounds "
			% float(sz[0]) + "ceiling is %.4f m" % ceiling)
	check("...and its rolled rim REACHES the outline, which is the only kind "
			+ "that is a rim", proud > 0.02,
			"%.4f m proud of a %.3f m collider" % [proud, col_r])
	check("...without breaking the mesh/collider bound a drum has to keep",
			proud <= ceiling, "%.4f m proud against a %.4f m ceiling on r=%.3f"
			% [proud, ceiling, col_r])
	var logic := SandboxEntity.logic(_barrel) as EntityExplosiveBarrel
	check("it carries its behaviour", logic != null)
	check("...and it is live", logic != null and logic.live())
	var settled := await settle([_barrel], 8.0)
	check("it settles standing on the plaza", settled)
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(-20.0, PLAZA + 0.05, -14.0)
	await frames(2)
	player.look_at_point(_barrel.global_position)
	await frames(3)
	await shot("standing")
	check("a barrel nobody has touched has NOT gone off",
			is_instance_valid(_barrel) and logic.live(),
			"it detonated on its own")


func _test_impact_sets_it_off() -> void:
	note("--- 2. hit it hard and it goes off ----------------------------------")
	# A 155 kg steel ball, fired at it flat rather than dropped on it. Dropping
	# is the weaker test: the plaza takes most of the blow and the barrel's own
	# velocity barely changes, which is exactly the case the trigger is written
	# NOT to fire on. Sideways is what a player does to a barrel.
	var ball := Props.spawn("prop_sphere_metal",
			Transform3D(Basis.IDENTITY, _barrel.global_position + Vector3(0.0, 0.15, 5.0)))
	check("something heavy to throw at it", ball != null)
	if ball == null:
		return
	var fx_before := _tree.get_nodes_in_group(ExplosionFx.GROUP).size()
	ball.gravity_scale = 0.0
	# TWO FRAMES BETWEEN THE SPAWN AND THE SHOVE. An impulse applied on the same
	# frame a RigidBody3D is added to the tree goes nowhere - the first version
	# of this fired a 155 kg ball at the barrel and the ball never left the spot
	# it was created at, which read exactly like a barrel that refuses to
	# detonate. Letting it exist for a physics step first is the whole fix, and
	# the velocity is noted below so a future run can never mistake the two
	# failures for each other again.
	await frames(2)
	ball.sleeping = false
	ball.apply_central_impulse(Vector3(0.0, 0.0, -1.0) * ball.mass * 13.0)
	await _tree.physics_frame
	note("    the ball left the muzzle at %.1f m/s" % ball.linear_velocity.length())
	var logic := SandboxEntity.logic(_barrel) as EntityExplosiveBarrel
	var closest := 1e9
	var t := 0.0
	var boom := false
	while t < 3.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		if is_instance_valid(ball) and is_instance_valid(_barrel):
			closest = minf(closest,
					ball.global_position.distance_to(_barrel.global_position))
		if _tree.get_nodes_in_group(ExplosionFx.GROUP).size() > fx_before:
			boom = true
			break
	var peak := logic.peak_impact() if is_instance_valid(logic) else -1.0
	note("    the ball closed to %.2f m of it; the hardest hit the barrel felt was %.2f m/s of delta-v against a %.1f m/s trigger"
			% [closest, peak,
			float(SandboxEntity.meta("ent_barrel_explosive")["trigger_speed"])])
	note("    it detonated %.2f s after the ball was fired at it" % t)
	check("A HARD IMPACT DETONATES IT", boom, "3 s and nothing happened")
	await frames(3)
	await shot("detonated")
	await wait(0.6)
	check("...and the barrel is gone", not is_instance_valid(_barrel)
			or _barrel.is_queued_for_deletion())
	forget(_barrel)
	if is_instance_valid(ball):
		ball.queue_free()
	await frames(2)


func _test_the_blast_is_the_dynamite_blast() -> void:
	note("--- 3. it is the DYNAMITE's blast, not a second one ------------------")
	# Same crate, same distance, same radius and strength: once thrown by a
	# barrel and once by a planted charge. Two implementations would not agree.
	#
	# ---------------------------------------------------------------------
	# AND BOTH SIDES ARE RUN AT THE SAME PLACE. THAT WAS THE BUG.
	# ---------------------------------------------------------------------
	# This used to set the barrel off at `here` and the charge off 40 m away,
	# and compare HOW FAR THE CRATE TRAVELLED. How far a blasted crate travels
	# is only half a fact about the blast: the other half is what it slides
	# along and what it runs into afterwards, and those two sites are not the
	# same ground. Measured, with the barrel and the charge each run at BOTH
	# sites in one launch:
	#
	#   at (-30, -30), the plaza's own corner : barrel 4.368 m, charge 4.360 m
	#   at ( 10, -30), open slab              : barrel 19.399 m, charge 19.158 m
	#
	# The two blasts agree to 0.2% and 1.2% at their own sites and disagree by
	# 4.4x across sites, so the shipped cross-site comparison was measuring the
	# GROUND. It read 4.368 against 19.158 and failed, correctly, as a
	# measurement of nothing. (It passed once because the two sites used to
	# happen to give similar numbers, not because it was controlled.)
	#
	# Both pairs are kept and both are asserted: one blast, two very different
	# pieces of yard, and it has to be the same blast at each.
	var r := float(SandboxEntity.meta("ent_barrel_explosive")["blast_radius"])
	var j := float(SandboxEntity.meta("ent_barrel_explosive")["blast_strength"])
	var sites := [Vector3(-30.0, PLAZA, -30.0), Vector3(10.0, PLAZA, -30.0)]
	var firsts: Array[float] = []
	for site in sites:
		var by_barrel := await _throw_a_crate(site, r, j, true)
		var by_charge := await _throw_a_crate(site, r, j, false)
		firsts.append(by_barrel)
		note("    at %s: a crate 2 m away travelled %.3f m when a BARREL went"
				% [site, by_barrel])
		note("    off, and %.3f m when a planted CHARGE of the same radius and"
				% by_charge)
		note("    strength did")
		check("a barrel actually throws things (at %.0f, %.0f)"
				% [site.x, site.z], by_barrel > 1.0, "%.3f m" % by_barrel)
		check("...exactly as far as the dynamite does - it is the same blast "
				+ "(at %.0f, %.0f)" % [site.x, site.z],
				absf(by_barrel - by_charge) < maxf(0.35, by_barrel * 0.12),
				"barrel %.3f m vs charge %.3f m" % [by_barrel, by_charge])

	# THE CALIBRATION. "The two agree" is worth nothing unless the instrument
	# can tell two blasts APART, so the same crate at the same spot is thrown by
	# a charge of HALF the strength and the comparison has to reject it.
	var half := await _throw_a_crate(sites[1], r, j * 0.5, false)
	var full: float = firsts[1]
	note("    CALIBRATION: half the strength (%0.f N*s) at the same spot threw it"
			% (j * 0.5))
	note("    %.3f m against the full charge's %.3f m" % [half, full])
	check("3b CALIBRATION: the same comparison REJECTS a blast of half the "
			+ "strength, so it is an instrument and not a formality",
			absf(full - half) >= maxf(0.35, full * 0.12),
			"%.3f m vs %.3f m, a gap of %.3f against a %.3f m tolerance"
			% [full, half, absf(full - half), maxf(0.35, full * 0.12)])


## Put a crate 2 m from a blast of the given radius/strength and report how far
## it ends up. `by_barrel` picks which of the two things sets the blast off.
func _throw_a_crate(at: Vector3, r: float, j: float, by_barrel: bool) -> float:
	var crate := Props.spawn("prop_crate_wood",
			Transform3D(Basis.IDENTITY, at + Vector3(2.0, 0.55, 0.0)))
	await settle([crate], 6.0)
	var from := crate.global_position
	note("      the crate settled at %s, %.2f kg" % [from, crate.mass])
	if by_barrel:
		var b := await place("ent_barrel_explosive", at, 0.0)
		await settle([b], 6.0)
		# WHERE THE BLAST ACTUALLY WENT OFF, not where it was asked to. The two
		# sides of this comparison are only comparable if the charge and the
		# barrel are the same distance from the crate when they go, and a barrel
		# is a rolling drum that has to settle first.
		note("      the barrel came to rest %.3f m from the crate (asked for %.3f)"
				% [b.global_position.distance_to(from), at.distance_to(from)])
		var lg := SandboxEntity.logic(b) as EntityExplosiveBarrel
		note("      its blast is r=%.1f j=%.0f" % [lg.radius, lg.strength])
		lg.damage()
	else:
		var charge := ToolEntity.spawn("tool_dynamite",
				Transform3D(Basis.IDENTITY, at + Vector3(0.0, 0.463, 0.0)),
				world.get_node("PropRoot"))
		var link := DynamiteLink.plant(charge, null, world, 1, r, j)
		await frames(3)
		note("      the charge sits %.3f m from the crate"
				% charge.global_position.distance_to(from))
		link.detonate()
	# THE SPEED THE BLAST HANDED THE CRATE, sampled over the frames the deferred
	# impulse pass lands in. "It travelled less far" and "it was pushed less
	# hard" are two different failures and the distance alone cannot tell them
	# apart — a crate that leaves at the same speed and stops sooner has hit
	# something, which is a fact about the yard, not about the blast.
	var peak_v := 0.0
	for _i in 24:
		await _tree.physics_frame
		if is_instance_valid(crate):
			peak_v = maxf(peak_v, crate.linear_velocity.length())
	await settle([crate], 10.0)
	var went := from.distance_to(crate.global_position)
	note("      it left at %.2f m/s and came to rest at %s, %.3f m away"
			% [peak_v, crate.global_position, went])
	crate.queue_free()
	await frames(2)
	return went


func _test_they_chain() -> void:
	note("--- 4. one sets off the next ----------------------------------------")
	var row: Array[RigidBody3D] = []
	for i in 4:
		# FIVE METRES APART, not touching. The blast radius is 7 m, so a tight
		# row would put every barrel inside the FIRST fireball and the whole
		# thing would light on one fuse - which proves nothing about chaining.
		# At 5 m each barrel can only reach its neighbour, so what you get is a
		# cascade, and the timing below is what measures that it is one.
		var b := await place("ent_barrel_explosive",
				Vector3(20.0 + i * 5.0, PLAZA, 18.0))
		if b != null:
			row.append(b)
	await settle(row, 8.0)
	check("a row of four barrels", row.size() == 4)
	if row.size() != 4:
		return
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(27.5, PLAZA + 0.05, 34.0)
	await frames(2)
	player.look_at_point(row[1].global_position)
	await frames(3)
	await shot("the_row")

	# EVERY BARREL IS TIMED SEPARATELY, because "a cascade" is a claim about the
	# gaps between the bangs and not about the total. The first version of this
	# checked only when the LAST one went and expected three whole fuses' worth
	# (0.42 s) — but a real row does not chain by fuse alone: the first blast
	# throws its neighbour bodily into the one after it, which is a hard impact
	# and lights that one early. The run came in at 0.30 s and failed a threshold
	# that was measuring the wrong thing. What "a run of bangs rather than one
	# frame of noise" means is that no two went off together and the row took
	# real time to burn through, and that is what is measured here.
	#
	# ---------------------------------------------------------------------
	# AND THE CLOCK IT IS MEASURED ON IS `Engine.get_physics_frames()`, NOT A
	# HAND-COUNTED ONE. THAT WAS THE BUG.
	# ---------------------------------------------------------------------
	# This test used to add 1/60 s per turn of its own `await _tree.physics_frame`
	# loop — and took FOUR SCREENSHOTS from inside that loop, in the window
	# 0.20 < t < 0.30, i.e. in the middle of the cascade it was timing. A `shot()`
	# reads back and PNG-encodes a whole 1280x720 frame, which takes long enough
	# that the engine runs a burst of catch-up physics ticks afterwards; the loop
	# counted one. So the clock STOPPED while the barrels kept burning, and the
	# last two bangs of a perfectly healthy 0.15 s-per-link cascade were stamped
	# 0.02 s apart. Measured that way: 0.00 / 0.17 / 0.23 / 0.25, which fails a
	# 1.5-frame bar. Nothing was wrong with the barrels — `entity_barrel` was
	# reporting its own screenshots as a physics result, which is also why the
	# NPC wave's A/B (with its code removed) reproduced it "identically to the
	# millisecond": the distortion is deterministic.
	#
	# `Engine.get_physics_frames()` is the engine's own tick counter. It cannot
	# be desynchronised by anything the scenario does with its own frames, and
	# the fuse is `delta`-driven, so ticks are exactly the units the fuse is in.
	var f0 := Engine.get_physics_frames()
	var lit: Array[float] = []
	var why: Array[String] = []
	for i in row.size():
		var lg := SandboxEntity.logic(row[i]) as EntityExplosiveBarrel
		var n := i
		lg.detonated.connect(func(at: Vector3) -> void:
			var t := _since(f0)
			lit.append(t)
			# WHY each one went. A row that chains because the blast HURLS its
			# neighbours into each other is a different machine from a row that
			# chains on fuses, and the timings alone cannot tell the two apart.
			# `EntityExplosiveBarrel.cause` is set at the moment the barrel is
			# lit and never after, so this is the reason and not a later blast.
			why.append("#%d %-7s at x=%6.2f t=%.3f s" % [n, lg.cause, at.x, t]))
	note("    the row stands at x = %s" % ", ".join(
			PackedStringArray(row.map(func(b: RigidBody3D) -> String:
				return "%.2f" % b.global_position.x))))
	(SandboxEntity.logic(row[0]) as EntityExplosiveBarrel).damage()
	var gone := 0
	var shot_taken := false
	while _since(f0) < 4.0:
		await _tree.physics_frame
		gone = 0
		for b in row:
			if not is_instance_valid(b) or b.is_queued_for_deletion():
				gone += 1
		# ONE frame of the row mid-burn. It is safe to take now — the clock is
		# the engine's — but one is also all the evidence a picture can give.
		if not shot_taken and gone >= 2:
			shot_taken = true
			await shot("chaining")
		if gone == 4:
			break
	var when := ""
	for x in lit:
		when += "%.3f " % x
	note("    %d of 4 went off, at t = %s(s), the last at t=%.3f s"
			% [gone, when, _since(f0)])
	for w in why:
		note("      %s" % w)
	note("    (FUSE is %.2f s = %.1f physics ticks)"
			% [EntityExplosiveBarrel.FUSE,
			EntityExplosiveBarrel.FUSE * float(Engine.physics_ticks_per_second)])
	check("SETTING OFF ONE SETS OFF THE WHOLE ROW", gone == 4,
			"%d of 4 detonated in 4 s" % gone)
	var apart := true
	var chained := 0
	for i in range(1, lit.size()):
		if lit[i] - lit[i - 1] < CASCADE_GAP:
			apart = false
	for w in why:
		if w.contains("chain"):
			chained += 1
	check("...as a CASCADE rather than all in one frame",
			lit.size() == 4 and apart and lit[lit.size() - 1] - lit[0] > 0.20,
			"detonation times were %s(s)" % when)
	# ...AND IT IS A CHAIN OF FUSES, NOT A CHAIN OF COLLISIONS. The blast throws
	# its neighbour hard enough to trip the impact trigger on its own, so "they
	# all went off" is true of a row that simply knocked itself over too. Three
	# of the four have to report `cause == "chain"`; the first is `damage`.
	check("...and every barrel after the first was lit by the BLAST, on its fuse",
			chained == 3, "%d of 3 report cause=chain; causes were %s"
			% [chained, ", ".join(why)])
	await wait(0.8)
	await shot("after_the_row")
	for b in row:
		forget(b)
	await _calibrate_the_cascade_clock()


## THE INSTRUMENT ABOVE HAS TO BE ABLE TO SEE "ALL IN ONE FRAME", or the check it
## feeds is a check that cannot fail — and this file has already been caught once
## reporting a healthy cascade as a collapsed one, so the bar is not taken on
## trust.
##
## So: an identical row of four, every one of them lit BY HAND on the same
## physics frame. That is exactly the failure mode the check exists to catch, it
## needs no defect reintroduced anywhere in the game, and it runs every time.
## The assertion is the opposite of the one above: the four bangs must land
## inside `CASCADE_GAP` of each other, i.e. the timing instrument really does
## report a simultaneous row as simultaneous.
func _calibrate_the_cascade_clock() -> void:
	note("--- 4b. CALIBRATION: the same clock, on a row lit all at once --------")
	var row: Array[RigidBody3D] = []
	for i in 4:
		var b := await place("ent_barrel_explosive",
				Vector3(-20.0 + i * 5.0, PLAZA, 34.0))
		if b != null:
			row.append(b)
	await settle(row, 8.0)
	if not check("a second row of four barrels", row.size() == 4):
		return
	var f0 := Engine.get_physics_frames()
	var lit: Array[float] = []
	for b in row:
		var lg := SandboxEntity.logic(b) as EntityExplosiveBarrel
		lg.detonated.connect(func(_at: Vector3) -> void: lit.append(_since(f0)))
	# All four on ONE frame, before a single physics step runs.
	for b in row:
		(SandboxEntity.logic(b) as EntityExplosiveBarrel).damage()
	var gone := 0
	while _since(f0) < 2.0:
		await _tree.physics_frame
		gone = 0
		for b in row:
			if not is_instance_valid(b) or b.is_queued_for_deletion():
				gone += 1
		if gone == 4:
			break
	var when := ""
	for x in lit:
		when += "%.3f " % x
	var spread := 0.0
	if lit.size() >= 2:
		spread = lit[lit.size() - 1] - lit[0]
	note("    all four lit on one frame went off at t = %s(s), spread %.3f s"
			% [when, spread])
	check("4b CALIBRATION: a row lit all at once is REPORTED as all at once, so "
			+ "the cascade bar above is an instrument that fires",
			lit.size() == 4 and spread < CASCADE_GAP,
			"spread %.3f s against a %.3f s bar; times were %s(s)"
			% [spread, CASCADE_GAP, when])
	await wait(0.6)
	for b in row:
		forget(b)
