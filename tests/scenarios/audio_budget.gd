extends AudioScenario

## §9's BUDGET, APPLIED TO AUDIO, and §7's mix line.
##
## "Pool players and cap concurrent voices; the machine is a weak laptop... A
## 400-prop cleanup must not spawn 400 players." And: "everything ducks slightly
## under an explosion. Nothing clips."
##
## FOUR ABUSES:
##
##   1. FORTY PROPS DROPPED AT ONCE from four metres, which is the loudest
##      moment this game can produce without a charge in it. The pool is
##      sampled EVERY FRAME through the whole thing; it may never exceed
##      MAX_VOICES, and the number of player NODES may never exceed the pool.
##   2. A HUNDRED PLAYS IN ONE FRAME, called straight at the director. This is
##      not something the game does — it is the API being attacked directly, so
##      that the cap is proved to be in the pool rather than in the game's own
##      good manners.
##   3. TWENTY LOOPS REQUESTED where ten are allowed, and the refusals counted.
##   4. A CHARGE, for the duck: the Sfx bus must drop, the Blast bus must not,
##      and the mix must come back up on its own.
##   5. FOUR HUNDRED PROPS, CLEANED UP. The brief's own worst case, and the
##      reason the pool exists at all. A hundred and fifty of them are dropped
##      live (§9's stated budget figure, and the loudest legal moment in the
##      game) and the other two hundred and fifty are spawned frozen, which is
##      what a yard full of a builder's frozen scaffolding actually looks like
##      and costs the solver nothing. Then the whole four hundred go at once.
##
## Plus the flat statement that no generated buffer anywhere in the bank reaches
## full scale, which is the only way "nothing clips" can be checked without ears.

const HERD := 40


func run() -> void:
	await boot()
	await _t1_no_buffer_clips()
	await _t2_forty_props()
	await _t3_hammer_the_api()
	await _t4_loop_cap()
	await _t5_the_duck()
	await _t6_four_hundred()
	note("audio_budget complete")


# =====================================================================
#  1. nothing in the bank can clip
# =====================================================================
func _t1_no_buffer_clips() -> void:
	note("--- 1. headroom -----------------------------------------------------")
	var worst := 0.0
	var worst_key := ""
	var quietest := 1.0
	for k in AudioBank.KNOWN:
		var key := String(k)
		var pk := float(analyse(key)["peak"])
		if pk > worst:
			worst = pk
			worst_key = key
		quietest = minf(quietest, pk)
	note("loudest buffer in the bank: %s at %.4f of full scale" % [worst_key, worst])
	check("no generated buffer reaches full scale",
			worst <= 0.95, "%s peaks at %.4f" % [worst_key, worst])
	check("...and none is so quiet it must be turned up to be heard",
			quietest >= 0.60, "quietest peak %.4f" % quietest)
	check("every key in the bank actually rendered",
			AudioBank.built() >= AudioBank.KNOWN.size(),
			"%d of %d" % [AudioBank.built(), AudioBank.KNOWN.size()])


# =====================================================================
#  2. forty props, dropped at once
# =====================================================================
func _t2_forty_props() -> void:
	note("--- 2. forty props --------------------------------------------------")
	await clear_props()
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 18.0),
			Vector3(0.0, Yard.PLAZA_Y + 1.0, 0.0))
	arm()
	var ids := Props.list_props()
	var bodies: Array = []
	for i in HERD:
		var id := String(ids[(i * 7) % ids.size()])
		var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
		var a := TAU * float(i) / float(HERD)
		bodies.append(Props.spawn(id, Transform3D(Basis.IDENTITY, Vector3(
				cos(a) * (1.5 + 0.9 * float(i % 4)),
				Yard.PLAZA_Y + half + 4.0 + 0.25 * float(i),
				sin(a) * (1.5 + 0.9 * float(i % 4))))))
		if (i % 8) == 7:
			await frames(1)

	var worst_live := 0
	var worst_nodes := 0
	var t := 0.0
	while t < 6.0:
		await frames(1)
		t += 1.0 / 60.0
		worst_live = maxi(worst_live, Sfx.active_voices())
		worst_nodes = maxi(worst_nodes, all_players_3d().size())
	await settle(bodies, 12.0)

	note("%d props: peak %d voices playing at once, %d player nodes, %d impact events" % [
			HERD, worst_live, worst_nodes, impacts().size()])
	check("forty props never exceed the concurrent voice cap",
			worst_live <= Sfx.MAX_VOICES,
			"peak %d of %d" % [worst_live, Sfx.MAX_VOICES])
	check("...and never allocate more players than the pool",
			worst_nodes <= Sfx.MAX_VOICES,
			"peak %d nodes, cap %d" % [worst_nodes, Sfx.MAX_VOICES])
	check("the director's own high-water mark agrees",
			Sfx.peak_voices() <= Sfx.MAX_VOICES,
			"%d" % Sfx.peak_voices())
	await shot("forty_props")

	# --- and the cleanup of them all: 40 removals, still no new players ---
	var before := all_players_3d().size()
	await clear_props()
	await frames(20)
	check("clearing forty props allocates nothing",
			all_players_3d().size() <= maxi(before, Sfx.pool_size()),
			"%d -> %d players" % [before, all_players_3d().size()])
	check("...and leaves no loop behind", loop_players().is_empty(),
			"%d loops" % loop_players().size())


# =====================================================================
#  3. the API attacked directly
# =====================================================================
func _t3_hammer_the_api() -> void:
	note("--- 3. a hundred plays in one frame ---------------------------------")
	arm()
	var made := 0
	var refused := 0
	for i in 100:
		var p := Sfx.play("impact_metal", Vector3(float(i) * 0.1, 1.0, 0.0),
				{"kind": "impact", "db": -20.0 + float(i % 7)})
		if p == null:
			refused += 1
		else:
			made += 1
	await frames(1)
	note("100 plays in one frame: %d took a voice, %d were refused" % [made, refused])
	check("the pool refused what it could not carry", refused > 0,
			"%d refused of 100" % refused)
	check("the pool never grew past its cap", Sfx.pool_size() <= Sfx.MAX_VOICES,
			"%d players" % Sfx.pool_size())
	check("no more than the impact share was ever playing",
			Sfx.active_voices() <= Sfx.MAX_VOICES,
			"%d playing" % Sfx.active_voices())
	var dropped := 0
	for e in Sfx.events():
		if bool((e as Dictionary).get("dropped", false)):
			dropped += 1
	check("every refusal was recorded rather than silently swallowed",
			dropped == refused, "%d recorded, %d refused" % [dropped, refused])
	Sfx.silence_all()
	await frames(4)


# =====================================================================
#  4. the loop cap
# =====================================================================
func _t4_loop_cap() -> void:
	note("--- 4. twenty loops, ten allowed ------------------------------------")
	await clear_props()
	var hosts: Array = []
	var made := 0
	for i in 20:
		var h := Node3D.new()
		h.name = "loop_host_%d" % i
		_tree.current_scene.add_child(h)
		hosts.append(h)
		if Sfx.loop_on("thruster_loop", h, {"kind": "test", "db": -40.0}) != null:
			made += 1
	await frames(4)
	note("20 loop requests: %d granted, %d refused" % [made, 20 - made])
	check("the loop budget holds", Sfx.loop_count() <= Sfx.MAX_LOOPS,
			"%d loops, cap %d" % [Sfx.loop_count(), Sfx.MAX_LOOPS])
	check("...and it granted as many as it is allowed to",
			made == Sfx.MAX_LOOPS, "%d of %d" % [made, Sfx.MAX_LOOPS])

	# Now delete the hosts and prove the sweep reclaims every one of them.
	for h in hosts:
		(h as Node).queue_free()
	await frames(12)
	check("deleting the hosts frees every looping voice",
			Sfx.loop_count() == 0 and loop_players().is_empty(),
			"%d registered, %d in group" % [Sfx.loop_count(), loop_players().size()])
	check("...leaving nothing but the pool", world_players_3d() == 0,
			"%d players outside the pool" % world_players_3d())


# =====================================================================
#  5. the duck
# =====================================================================
func _t5_the_duck() -> void:
	note("--- 5. the duck -----------------------------------------------------")
	await clear_props()
	await frames(6)
	var rest := Sfx.duck_db()
	check("the mix sits at unity when nothing is exploding",
			absf(rest) < 0.05, "Sfx bus at %.2f dB" % rest)

	arm()
	Sfx.boom(Vector3(0.0, Yard.PLAZA_Y + 1.0, 0.0), 6.0)
	await frames(2)
	var ducked := Sfx.duck_db()
	note("Sfx bus: %.2f dB at rest -> %.2f dB under the blast" % [rest, ducked])
	check("an explosion ducks everything else", ducked <= -3.0,
			"%.2f dB" % ducked)
	check("...but only slightly, per §7", ducked >= -14.0, "%.2f dB" % ducked)
	check("the blast itself is NOT on the ducked bus",
			AudioServer.get_bus_volume_db(
					AudioServer.get_bus_index(Sfx.BUS_BLAST)) >= -0.05,
			"Blast bus at %.2f dB" % AudioServer.get_bus_volume_db(
					AudioServer.get_bus_index(Sfx.BUS_BLAST)))
	var e := last_event("dynamite_boom")
	check("the boom played on the Blast bus", not e.is_empty(),
			"%s" % [e.get("key", "nothing")])

	# ...and it comes back up on its own.
	await wait(2.6)
	var back := Sfx.duck_db()
	note("Sfx bus back to %.2f dB after 2.6 s" % back)
	check("the mix recovers by itself", absf(back) < 0.5, "%.2f dB" % back)

	# The boom's own waveform, since §7 asks for a long tail specifically.
	var boom := analyse("dynamite_boom")
	note("dynamite_boom %s" % fmt(boom))
	check("the boom is low", float(boom["dominant"]) < 200.0,
			"dominant %.0f Hz" % boom["dominant"])
	check("...and has a long tail", float(boom["tail"]) > 1.0,
			"tail %.3f s" % boom["tail"])
	await frames(6)
	Sfx.silence_all()

# =====================================================================
#  6. four hundred props, cleaned up in one go
# =====================================================================
## THE NUMBER IS THE BRIEF'S: "a 400-prop cleanup must not spawn 400 players".
## It is checked three ways — the node count before and after, the pool's own
## size, and the count of AudioStreamPlayer3Ds that are not the pool's — because
## "no new players" is the claim and a pooled player that got reused is not a
## new player.
const HERD_LIVE := 150
const HERD_FROZEN := 250


func _t6_four_hundred() -> void:
	note("--- 6. four hundred props ------------------------------------------")
	await clear_props()
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 26.0),
			Vector3(0.0, Yard.PLAZA_Y + 1.0, 0.0))
	await frames(4)
	arm()
	var ids := Props.list_props()
	var live: Array = []

	# --- 150 dropped, for real, from a height that will actually sound ---
	for i in HERD_LIVE:
		var id := String(ids[(i * 11) % ids.size()])
		var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
		var col := i % 15
		var row := int(i / 15)
		live.append(Props.spawn(id, Transform3D(Basis.IDENTITY, Vector3(
				-10.5 + 1.5 * float(col),
				Yard.PLAZA_Y + half + 2.4 + 0.05 * float(i % 15),
				-10.5 + 1.5 * float(row)))))
		if (i % 10) == 9:
			await frames(1)

	var worst_live := 0
	var worst_nodes := 0
	for _f in 240:
		await frames(1)
		worst_live = maxi(worst_live, Sfx.active_voices())
		worst_nodes = maxi(worst_nodes, all_players_3d().size())
	note("%d props landing at once: peak %d voices, %d player nodes, %d impacts" % [
			HERD_LIVE, worst_live, worst_nodes, impacts().size()])
	check("a hundred and fifty props landing stay inside the voice cap",
			worst_live <= Sfx.MAX_VOICES,
			"peak %d of %d" % [worst_live, Sfx.MAX_VOICES])
	check("...and the impact share of the pool is still respected",
			worst_nodes <= Sfx.MAX_VOICES,
			"peak %d nodes, cap %d" % [worst_nodes, Sfx.MAX_VOICES])
	check("...and something actually landed, so this is not a silent pass",
			impacts().size() > 0, "%d impact events" % impacts().size())

	# --- and 250 more, frozen, to make up the four hundred ---
	for i in HERD_FROZEN:
		var id := String(ids[(i * 13) % ids.size()])
		var b := Props.spawn(id, Transform3D(Basis.IDENTITY, Vector3(
				18.0 + 1.1 * float(i % 25),
				Yard.PLAZA_Y + 1.0 + 1.1 * float(int(i / 25)),
				-14.0 + 1.1 * float(i % 11))))
		b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		b.freeze = true
		if (i % 25) == 24:
			await frames(1)
	await frames(6)
	var total := Props.all_props().size()
	note("the yard now holds %d props" % total)
	check("four hundred props are really in the yard",
			total >= HERD_LIVE + HERD_FROZEN - 4,
			"%d of %d" % [total, HERD_LIVE + HERD_FROZEN])

	var players_before := all_players_3d().size()
	var pool_before := Sfx.pool_size()
	# `Sandbox.cleanup()` is what the X,X keys reach; audio_lifetime drives the
	# keys themselves, so this calls the shared path directly and keeps the
	# measurement about the four hundred rather than about key repeat.
	var removed := Sandbox.cleanup()
	await frames(30)
	note("cleanup removed %d props; players %d -> %d, pool %d -> %d" % [
			removed, players_before, all_players_3d().size(),
			pool_before, Sfx.pool_size()])
	check("the cleanup really took the four hundred away",
			Props.all_props().is_empty() and removed >= HERD_LIVE + HERD_FROZEN - 4,
			"%d removed, %d left" % [removed, Props.all_props().size()])
	check("a four-hundred-prop cleanup allocates no new player",
			all_players_3d().size() <= players_before,
			"%d -> %d players" % [players_before, all_players_3d().size()])
	check("...and the pool did not grow either",
			Sfx.pool_size() <= maxi(pool_before, 1) and Sfx.pool_size() <= Sfx.MAX_VOICES,
			"%d -> %d of %d" % [pool_before, Sfx.pool_size(), Sfx.MAX_VOICES])
	check("...and nothing at all is left outside the pool",
			world_players_3d() == 0 and loop_players().is_empty(),
			"%d outside the pool, %d loops" % [
				world_players_3d(), loop_players().size()])
	await shot("four_hundred_cleaned")
	Sfx.silence_all()
	await frames(4)
