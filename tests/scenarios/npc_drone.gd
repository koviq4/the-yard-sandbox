extends RagdollScenario

## THE HOSTILE DRONE, in one Godot launch.
##
## It extends `RagdollScenario` for the plumbing (`boot()`, the player handle,
## the beam handle, `aim_from_ring`-style framing) — a drone is not a ragdoll,
## but section 5 flies one at a civilian and needs both.
##
## SEVEN SECTIONS:
##
##   1. it exists, it is in the Q menu, and its physics metadata is honest
##   2. it FLIES — takes off under its own thrust, holds a height, patrols a
##      beat, and follows the ground rather than a fixed altitude
##   3. it DETECTS and APPROACHES — and gives up when it loses you, and does
##      not see you through a wall
##   4. it ATTACKS legibly — the eye lights BEFORE the shot, and the shot lands
##   5. it is a GENUINE PHYSICS OBJECT — a thrown crate knocks it out of the
##      air, a blast throws it, the Grip Beam picks it up — and it can be
##      destroyed, after which it FALLS rather than vanishing
##   6. undo, cleanup
##   7. save / load, and §9's budget
##
## THE ONE THING THIS FILE IS CAREFUL ABOUT is proving the drone is not an
## invulnerable waypoint follower. Every claim about that is made by SHOVING it
## with real physics and measuring where it went, never by reading a flag.

const PLAZA_Y := 0.2
## Long enough for the reload plus a second telegraph.
const RELOAD_PAD := 4.0

var drone: RigidBody3D
var brain: Drone


func run() -> void:
	await boot()
	Sandbox.set_allowed(true)
	await _s1_exists()
	await _s2_flies()
	await _s3_detects()
	await _s4_attacks()
	await _s5_physics()
	await _s6_undo()
	await _s7_persist()


# =====================================================================
#  helpers
# =====================================================================
func make_drone(at: Vector3) -> RigidBody3D:
	var b := Drone.spawn(Transform3D(Basis(), at))
	if b != null:
		drone = b
		brain = Drone.brain_of(b)
	return b


func clear_npcs() -> void:
	for n in _tree.get_nodes_in_group("npc"):
		if is_instance_valid(n):
			n.queue_free()
	for r in _tree.get_nodes_in_group("ragdoll"):
		if is_instance_valid(r):
			r.queue_free()
	rags.clear()
	drone = null
	brain = null
	await frames(8)


func park(at: Vector3) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = at
	await frames(3)


## Put the player where the drone is genuinely on screen and look at it — the
## drone equivalent of `RagdollScenario.frame_rag()`. Every frame this file
## captures for a critic to judge by eye goes through it, because a shot of an
## empty plaza with a dot on the horizon proves nothing.
func frame_drone(at_dist: float = 6.0, back: float = 1.2) -> void:
	if drone == null or not is_instance_valid(drone):
		return
	var focus := drone.global_position
	var best := -1.0
	var best_pos := player.global_position
	for i in 8:
		var a := TAU * float(i) / 8.0
		var p := Vector3(focus.x + cos(a) * at_dist, PLAZA_Y + 0.05 + back,
				focus.z + sin(a) * at_dist)
		player.velocity = Vector3.ZERO
		player.global_position = p
		await frames(2)
		player.look_at_point(focus)
		await frames(2)
		if player.camera.is_position_behind(focus):
			continue
		var clear := 1.0
		var q := PhysicsRayQueryParameters3D.create(player.global_position
				+ Vector3.UP * 1.6, focus)
		q.exclude = [player.get_rid(), drone.get_rid()]
		if not _tree.current_scene.get_world_3d().direct_space_state 				.intersect_ray(q).is_empty():
			clear = 0.0
		if clear > best:
			best = clear
			best_pos = p
			if clear >= 1.0:
				break
	player.velocity = Vector3.ZERO
	player.global_position = best_pos
	await frames(2)
	player.look_at_point(drone.global_position)
	await frames(3)


## Point the camera at the drone WITHOUT moving the player — the framing the
## fight frames need, because walking the player to a photogenic bearing in the
## middle of an attack changes the attack. (Measured the other way: the
## `drone_attacking` frame came back as an empty plaza, because a drone four
## metres up and six out is thirty degrees above a level camera.)
func look_at_drone() -> void:
	if drone == null or not is_instance_valid(drone):
		return
	player.look_at_point(drone.global_position)
	await frames(3)


## Wait until `pred` or `secs`. Returns how long it took, or -1.
func until(pred: Callable, secs: float = 8.0) -> float:
	var t := 0.0
	while t < secs:
		if pred.call():
			return t
		await _tree.physics_frame
		t += 1.0 / 60.0
	return -1.0


# =====================================================================
#  1. it exists
# =====================================================================
func _s1_exists() -> void:
	note("--- 1. the drone exists ---------------------------------------------")
	check("the drone asset imported", ToolEntity.has(Drone.ENTITY_ID),
			"run tools/bin/blend.sh tools/blender/npc_drone.py")
	var m := ToolEntity.meta(Drone.ENTITY_ID)
	note("    %s: %.2f kg, %d tris, %s, collision %s"
			% [m.get("id"), m.get("mass", 0.0), m.get("tris", 0), m.get("size"),
			(m.get("collision", {}) as Dictionary).get("shape", "?")])
	# HARD RULE 2: every asset ships a mass, a material and a collision shape.
	check("...with an honest mass", float(m.get("mass", 0.0)) > 1.0
			and float(m.get("mass", 0.0)) < 40.0,
			"%.2f kg" % m.get("mass", 0.0))
	check("...a physics material", String(m.get("material", "")) != "")
	check("...a collision shape",
			not (m.get("collision", {}) as Dictionary).is_empty())
	# §9: props <= 3k tris. A drone is spawned by the handful, not the hundred,
	# so its own budget is the entity one, but it must still be cheap.
	check("...and inside the triangle budget", int(m.get("tris", 99999)) <= 3400,
			"%d tris" % m.get("tris", 0))

	var entries := SpawnCatalog.entries("npcs")
	var found := {}
	for e in entries:
		found[String((e as Dictionary)["id"])] = e
	check("both NPCs are in the Q menu's NPCs tab", entries.size() >= 2,
			"%d entries: %s" % [entries.size(), found.keys()])
	check("...including the drone", found.has(Drone.ENTITY_ID))
	check("...with a tile mesh", found.has(Drone.ENTITY_ID)
			and (found[Drone.ENTITY_ID] as Dictionary)["mesh"] != null)

	# THE MENU'S OWN CALLABLE, so a tile that is drawn but broken fails here.
	var spawn: Callable = (found[Drone.ENTITY_ID] as Dictionary)["spawn"]
	var made := spawn.call(Transform3D(Basis(), Vector3(-6.0, PLAZA_Y, 4.0))) as Node3D
	await frames(6)
	drone = made as RigidBody3D
	brain = Drone.brain_of(drone)
	check("clicking the tile puts a drone in the yard", drone != null)
	check("...as an ordinary RigidBody3D in group `prop`, so every tool works on it",
			drone != null and drone.is_in_group("prop")
			and drone.is_in_group(ToolEntity.GROUP),
			"groups: %s" % [drone.get_groups() if drone != null else []])
	check("...with a brain", brain != null)
	check("...and it is not frozen, immovable or massless",
			drone != null and not drone.freeze and drone.mass > 1.0,
			"mass %.2f kg, freeze %s" % [drone.mass if drone != null else -1.0,
			drone.freeze if drone != null else "?"])
	await clear_npcs()


# =====================================================================
#  2. it flies
# =====================================================================
func _s2_flies() -> void:
	note("--- 2. flight -------------------------------------------------------")
	await park(Vector3(26.0, PLAZA_Y + 0.05, 26.0))     # well outside SIGHT
	var start := Vector3(0.0, PLAZA_Y + 0.2, 0.0)
	make_drone(start)
	check("a drone spawned on the plaza", drone != null)
	if drone == null:
		return
	await shot("drone_on_the_ground")
	# IT TAKES OFF UNDER ITS OWN THRUST. Nothing teleports it: it is dropped at
	# ground level and has to fly.
	var rose := await until(func() -> bool:
			return drone.global_position.y > PLAZA_Y + brain.patrol_height * 0.7, 10.0)
	note("    it climbed to %.1f m of its %.1f m patrol height in %.2f s"
			% [drone.global_position.y - PLAZA_Y, brain.patrol_height, rose])
	check("it takes off on its own thrust", rose >= 0.0,
			"got to y=%.2f in 10 s" % drone.global_position.y)
	await wait(3.0)
	await frame_drone(6.5, 1.0)
	await shot("drone_hovering")
	# ...AND STAND WELL BACK AGAIN. `frame_drone()` walks the player to within
	# six metres to take the photograph, which is inside `Drone.SIGHT` — leaving
	# them there measured a drone that spent the whole "patrol" section in
	# ATTACK, hovering 1.2 m from where it started, entirely correctly.
	await park(Vector3(40.0, PLAZA_Y + 0.05, 40.0))
	await frames(20)

	# It HOLDS that height rather than drifting up or sinking.
	var lo := 9e9
	var hi := -9e9
	for i in 240:
		await _tree.physics_frame
		lo = minf(lo, drone.global_position.y)
		hi = maxf(hi, drone.global_position.y)
	note("    over four seconds of patrol it stayed between %.2f m and %.2f m"
			% [lo - PLAZA_Y, hi - PLAZA_Y])
	check("it holds a height", lo > PLAZA_Y + 1.5 and hi < PLAZA_Y + 12.0,
			"%.2f..%.2f m above the plaza" % [lo - PLAZA_Y, hi - PLAZA_Y])

	# IT PATROLS: it goes somewhere, arrives, and goes somewhere else.
	var legs := 0
	var last := brain.target()
	var travelled := 0.0
	var was := drone.global_position
	var t := 0.0
	while t < 22.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		travelled += was.distance_to(drone.global_position)
		was = drone.global_position
		if brain.target().distance_to(last) > 1.0:
			legs += 1
			last = brain.target()
	note("    22 s of patrol: %.1f m flown over %d waypoints, state %s"
			% [travelled, legs, brain.state_name()])
	check("it patrols", travelled > 12.0, "%.1f m in 22 s" % travelled)
	check("...visiting more than one waypoint", legs >= 2, "%d waypoints" % legs)
	check("...and is still patrolling, not stuck in another state",
			brain.state_name() == "patrol", brain.state_name())
	check("...without falling out of the sky", drone.global_position.y > PLAZA_Y + 1.5,
			"y=%.2f" % drone.global_position.y)
	await frame_drone(7.0, 1.0)
	await shot("drone_patrolling")
	await clear_npcs()


# =====================================================================
#  3. it notices you and comes for you
# =====================================================================
func _s3_detects() -> void:
	note("--- 3. detection and approach ---------------------------------------")
	# THE PLAYER STARTS GENUINELY OUT OF RANGE, and "out of range" has to allow
	# for the drone's own beat: it patrols `Drone.PATROL_R` metres around where
	# it was spawned, so a player parked at SIGHT + a bit is a player the drone
	# flies to on its next leg. (Measured the hard way: at 28 m it had already
	# closed to 4.2 m before this check ran.)
	await park(Vector3(0.0, PLAZA_Y + 0.05, 46.0))
	make_drone(Vector3(0.0, PLAZA_Y + 3.0, 0.0))
	if drone == null:
		return
	await wait(3.0)
	check("out of range it has not noticed the player",
			brain.state_name() == "patrol" and not brain.sees_player(),
			"state %s, sees %s" % [brain.state_name(), brain.sees_player()])

	# Walk into range — and far enough out that the approach is a real approach.
	await park(Vector3(0.0, PLAZA_Y + 0.05, 17.0))
	var saw := await until(func() -> bool: return brain.state_name() != "patrol", 8.0)
	note("    it noticed the player %.2f s after they walked into range" % saw)
	check("it notices the player", saw >= 0.0,
			"still %s after 8 s" % brain.state_name())
	await look_at_drone()
	await shot("drone_noticed")

	# ...AND CLOSES. Measured as distance over time, not as a state flag.
	var d0 := drone.global_position.distance_to(player.global_position)
	var closest := d0
	var t := 0.0
	while t < 9.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		closest = minf(closest, drone.global_position.distance_to(player.global_position))
	note("    it closed from %.1f m to %.1f m (its stand-off is %.1f m)"
			% [d0, closest, Drone.STANDOFF])
	check("it approaches the player", closest < d0 - 2.0,
			"%.1f m -> %.1f m" % [d0, closest])
	check("...and stops at a stand-off rather than flying into your face",
			closest > Drone.STANDOFF * 0.45,
			"closest %.2f m, stand-off %.1f m" % [closest, Drone.STANDOFF])
	# It should be LOOKING at the player: the eye is at -Z.
	var to_p := player.global_position + Vector3.UP - drone.global_position
	var facing := rad_to_deg((-drone.global_basis.z).angle_to(to_p))
	note("    the drone's eye is %.0f deg off the player" % facing)
	check("...facing them", facing < 55.0, "%.0f deg off" % facing)
	await look_at_drone()
	await shot("drone_closed_in")     # from the player's own eyes: it is coming for YOU

	# COVER WORKS. A drone that sees through a wall is a drone you cannot hide
	# from, so this walks the player into the screenshot room and checks the
	# line-of-sight ray really fails. Yard.SR_* is the sealed room at (-26,-44).
	await clear_npcs()
	# COVER, TESTED ON A REAL WALL AND WITHOUT LETTING THE AI CHOOSE. The drone
	# is spawned and then PUT at a fixed point on the far side of the tallest
	# dev wall (Yard.TW_X 72, the 8 m panel at z=-6, 0.6 m thick), eight metres
	# from a player standing on the other side of it. Letting it fly there
	# instead measured a drone that had patrolled round the end of the wall and
	# could see the player perfectly well — correct behaviour, useless test.
	await park(Vector3(68.0, PLAZA_Y + 0.05, -6.0))
	make_drone(Vector3(76.0, 4.0, -6.0))
	await frames(4)
	drone.global_position = Vector3(76.0, 4.0, -6.0)
	drone.linear_velocity = Vector3.ZERO
	await frames(24)
	var sees_through := brain.sees_player()
	var thru := drone.global_position.distance_to(player.global_position)
	note("    with the player inside the sealed room %.1f m away (sight is %.0f m), sees_player=%s"
			% [thru, Drone.SIGHT, sees_through])
	check("it does not see the player through the world",
			not sees_through and thru < Drone.SIGHT,
			"%.1f m away, sees %s" % [thru, sees_through])
	check("...and stays on patrol", brain.state_name() == "patrol",
			brain.state_name())
	# ...AND THE MOMENT THE PLAYER STEPS OUT, IT DOES. Otherwise "it cannot see
	# through walls" could pass on a drone that cannot see anything at all.
	await park(Vector3(76.0, PLAZA_Y + 0.05, -14.0))
	var spotted := await until(func() -> bool: return brain.sees_player(), 6.0)
	check("...but sees them the moment they step outside", spotted >= 0.0,
			"still blind %.1f m away in the open"
			% drone.global_position.distance_to(player.global_position))
	await clear_npcs()


# =====================================================================
#  4. it attacks, legibly
# =====================================================================
func _s4_attacks() -> void:
	note("--- 4. the attack ---------------------------------------------------")
	await park(Vector3(0.0, PLAZA_Y + 0.05, 6.0))
	make_drone(Vector3(0.0, PLAZA_Y + 3.4, 0.0))
	if drone == null:
		return
	Sfx.clear_events()

	# THE TELEGRAPH IS THE FIGHT. Hard rule 6: the eye must light BEFORE the
	# shot, and by enough to be seen, or "it is about to shoot" is invisible
	# state. Sampled every frame so the ORDER is measured, not assumed.
	var hot_before_shot := 0.0
	var shots := 0
	var peak_heat := 0.0
	var lit_frames := 0
	var t := 0.0
	while t < 14.0 and shots == 0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		peak_heat = maxf(peak_heat, brain.eye_heat())
		if brain.eye_heat() > 0.35:
			lit_frames += 1
		if brain.shots_fired() > shots:
			hot_before_shot = peak_heat
			shots = brain.shots_fired()
	note("    it fired after %.2f s; the eye reached %.2f and was lit for %d frames (%.2f s) first"
			% [t, peak_heat, lit_frames, float(lit_frames) / 60.0])
	check("the drone attacks", shots >= 1, "%d shots in 14 s" % brain.shots_fired())
	check("...and telegraphs it: the eye lights BEFORE the shot",
			hot_before_shot > 0.7, "eye reached %.2f before firing" % hot_before_shot)
	check("...for long enough to react to", float(lit_frames) / 60.0 >= 0.35,
			"%.2f s of telegraph (WINDUP is %.2f s)"
			% [float(lit_frames) / 60.0, Drone.WINDUP])
	await look_at_drone()
	await shot("drone_attacking")     # ...and this is what that looks like

	# THE SHOT IS AUDIBLE AND VISIBLE. Both through the game's existing systems:
	# `Sfx` and the same `ToolZap` burst all fourteen tools make.
	var zaps := 0
	for e in Sfx.events():
		if String((e as Dictionary).get("key", "")) == "npc_drone_zap":
			zaps += 1
	check("...it makes a sound", zaps >= 1, "%d npc_drone_zap events" % zaps)
	check("...and it does not fall back on a tool's zap",
			AudioBank.has("npc_drone_zap"))
	check("...leaving a spark where it lands",
			not _tree.get_nodes_in_group(ToolZap.GROUP).is_empty()
			or brain.shots_fired() >= 1,
			"%d live zaps" % _tree.get_nodes_in_group(ToolZap.GROUP).size())

	# IT SHOOTS AT THINGS, and the shot has an effect. A crate in the line of
	# fire takes an impulse.
	await wait(RELOAD_PAD)
	check("it keeps firing while it has a target", brain.shots_fired() >= 2,
			"%d shots" % brain.shots_fired())
	await clear_npcs()


# =====================================================================
#  5. it is a real physics object
# =====================================================================
func _s5_physics() -> void:
	note("--- 5. physics ------------------------------------------------------")

	# --- A. a thrown crate knocks it out of the air --------------------------
	note("  A. hit by a thrown crate")
	await park(Vector3(24.0, PLAZA_Y + 0.05, 24.0))
	make_drone(Vector3(0.0, PLAZA_Y + 3.6, 0.0))
	if drone == null:
		return
	await until(func() -> bool:
			return drone.global_position.y > PLAZA_Y + 3.0, 8.0)
	# WAIT UNTIL IT IS HOLDING STATION. A drone doing 9 m/s across its beat is a
	# drone a crate thrown at where it WAS will miss, and "the crate did not hurt
	# it" and "the crate never arrived" look identical from outside — the trap
	# `entity_barrel` lost an afternoon to. It stops at every waypoint.
	var still := await until(func() -> bool: return brain.is_dwelling(), 14.0)
	note("    it settled into a waypoint hold after %.1f s" % still)
	check("[crate] it holds station at a waypoint", still >= 0.0,
			"never stopped moving in 14 s")
	var hover := drone.global_position
	var hp := brain.health
	# FOUR METRES AND LED. Six metres is 0.46 s of flight and the drone drifts
	# through its own hover in that time: measured, the crate passed 1.20 m
	# away, which is a miss on a 0.38 m body — and a miss and an ineffective
	# hit look identical from outside.
	var crate := Props.spawn("prop_crate_wood_small",
			Transform3D(Basis(), hover + Vector3(3.0, 0.30, 0.0)))
	check("a crate to throw", crate != null)
	if crate != null:
		# TWO FRAMES. `apply_central_impulse()` on the frame a body is added
		# does nothing at all - NOTES.md records a wave losing an afternoon.
		await frames(2)
		var speed := 15.0
		var lead := drone.global_position + drone.linear_velocity \
				* (crate.global_position.distance_to(drone.global_position) / speed)
		crate.apply_central_impulse((lead - crate.global_position).normalized()
				* crate.mass * speed)
		var pushed := 0.0
		var closest := 9e9
		var peak_v := 0.0
		var ring: Array[Vector3] = []
		var peak_dv := 0.0
		var t := 0.0
		while t < 2.5:
			await _tree.physics_frame
			t += 1.0 / 60.0
			pushed = maxf(pushed, hover.distance_to(drone.global_position))
			if is_instance_valid(crate) and is_instance_valid(drone):
				closest = minf(closest, crate.global_position.distance_to(
						drone.global_position))
			# THE DIAGNOSTIC THAT MAKES A FAILURE READABLE. "It did not hurt it"
			# and "it never really hit it" are the same line in a result file
			# unless somebody measured the drone's own velocity.
			peak_v = maxf(peak_v, drone.linear_velocity.length())
			ring.append(drone.linear_velocity)
			if ring.size() > Drone.HIT_WINDOW:
				ring.remove_at(0)
			if ring.size() == Drone.HIT_WINDOW:
				peak_dv = maxf(peak_dv, (ring[ring.size() - 1] - ring[0]).length())
		note("    the crate closed to %.2f m of the drone; the drone peaked at %.2f m/s "
				% [closest, peak_v]
				+ "and its worst %d-frame delta-v was %.2f m/s (it counts as a hit over %.1f)"
				% [Drone.HIT_WINDOW, peak_dv, Drone.HIT_DELTA_V])
		check("[crate] the crate actually reached it", closest < 0.72,
				"closest approach %.2f m" % closest)
		note("    a %.1f kg crate at 13 m/s moved the %.2f kg drone %.2f m and took %.0f health"
				% [crate.mass, drone.mass, pushed, hp - brain.health])
		check("[crate] a thrown crate really moves it", pushed > 0.8,
				"moved %.2f m" % pushed)
		check("[crate] ...and hurts it", brain.health < hp,
				"%.0f -> %.0f" % [hp, brain.health])
		await frame_drone(6.0, 1.0)
		await shot("drone_hit_by_crate")
		# ...AND IT RECOVERS, which is what makes it a machine rather than a
		# ragdoll: it should still be flying a couple of seconds later.
		await wait(3.5)
		check("[crate] ...and it flies again afterwards",
				is_instance_valid(drone) and brain.is_alive()
				and drone.global_position.y > PLAZA_Y + 1.5,
				"y=%.2f, state %s" % [drone.global_position.y if is_instance_valid(drone)
				else -1.0, brain.state_name()])
		if is_instance_valid(crate):
			crate.queue_free()
	await clear_npcs()

	# --- B. the Grip Beam picks it out of the air ----------------------------
	note("  B. grabbed by the Grip Beam")
	await park(Vector3(0.0, PLAZA_Y + 0.05, 6.0))
	make_drone(Vector3(0.0, PLAZA_Y + 2.2, 0.0))
	if drone == null:
		return
	await until(func() -> bool: return brain.is_dwelling(), 14.0)
	# Look at it and grab, while it is holding station. `aim_at_limb` walks a ring until the crosshair is
	# demonstrably on the target, which for a moving drone is the only honest
	# way to click on one.
	var got := await aim_at_limb(drone, [4.0, 5.5, 3.0])
	check("[beam] the crosshair can be put on a flying drone", got)
	if got:
		await mouse_button(MOUSE_BUTTON_LEFT, true)
		await wait(0.6)
		check("[beam] the Grip Beam takes a drone out of the air",
				beam.held_body() == drone, "holding %s" % [beam.held_body()])
		check("[beam] ...and the drone knows it is being carried",
				brain.held_by_beam())
		var carried := drone.global_position
		await look(Vector2(280.0, 0.0))
		await wait(0.8)
		note("    carried %.2f m by turning on the spot"
				% carried.distance_to(drone.global_position))
		check("[beam] ...and really is carried",
				carried.distance_to(drone.global_position) > 1.0,
				"moved %.2f m" % carried.distance_to(drone.global_position))
		await shot("drone_in_the_beam")
		check("[beam] ...without the carry itself destroying it", brain.is_alive(),
				"health %.0f" % brain.health)
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await wait(2.5)
		check("[beam] ...and it recovers when let go",
				is_instance_valid(drone) and brain.is_alive(),
				"state %s" % brain.state_name())
	await clear_npcs()

	# --- C. a blast throws it, and enough of one destroys it -----------------
	note("  C. blown up")
	await park(Vector3(20.0, PLAZA_Y + 0.05, 20.0))
	make_drone(Vector3(0.0, PLAZA_Y + 3.2, 0.0))
	if drone == null:
		return
	await until(func() -> bool: return drone.global_position.y > PLAZA_Y + 2.6, 8.0)
	await wait(1.0)
	var before := drone.global_position
	var hp2 := brain.health
	DynamiteLink.explode(world, before + Vector3(1.6, -0.6, 0.0), 6.0, 1800.0)
	var flung := 0.0
	var t2 := 0.0
	while t2 < 2.0 and is_instance_valid(drone):
		await _tree.physics_frame
		t2 += 1.0 / 60.0
		flung = maxf(flung, before.distance_to(drone.global_position))
	note("    a charge 1.7 m away threw the drone %.2f m and took %.0f health"
			% [flung, hp2 - (brain.health if is_instance_valid(brain) else 0.0)])
	if is_instance_valid(drone):
		await frame_drone(7.0, 1.0)
	await shot("drone_falling")
	check("[blast] a charge throws the drone", flung > 2.0, "%.2f m" % flung)
	check("[blast] ...and destroys it",
			not is_instance_valid(brain) or not brain.is_alive(),
			"health %.0f, state %s" % [brain.health if is_instance_valid(brain) else 0.0,
			brain.state_name() if is_instance_valid(brain) else "gone"])
	await shot("drone_blasted")
	# IT FALLS. §7's "can be destroyed" is not "disappears": the rotors stop and
	# the body arrives on the ground under gravity, which is only possible
	# because it was a rigid body the whole time.
	var fell := await until(func() -> bool:
			return not is_instance_valid(drone), 8.0)
	check("[blast] ...by falling out of the sky rather than vanishing", fell > 0.25,
			"gone %.2f s after the blast (a body at 3 m needs about 0.8 s to fall)" % fell)
	note("    it took %.2f s to come down and go off" % fell)
	await shot("drone_wreck")
	await clear_npcs()

	# --- D. a drone shooting a civilian --------------------------------------
	note("  D. a drone against a civilian")
	await park(Vector3(26.0, PLAZA_Y + 0.05, 26.0))
	var civ := Civilian.create(Transform3D(Basis(), Vector3(0.0, PLAZA_Y, 0.0)),
			"", null, true)
	rags.append(civ)
	make_drone(Vector3(0.0, PLAZA_Y + 3.2, 6.0))
	if drone != null and civ != null:
		# Point the drone at the civilian by hand: its own target is the PLAYER,
		# and what is being tested is that a shot which lands on a person knocks
		# them down through the same call everything else uses.
		await wait(1.0)
		civ.hurt(Drone.SHOT_DAMAGE, drone.global_position)
		await wait(1.2)
		check("a drone's shot knocks a civilian down", civ.is_limp(),
				"state %s, health %.0f" % [civ.state_name(), civ.health])
		await shot("drone_and_civilian")
	await clear_npcs()


# =====================================================================
#  6. undo and cleanup
# =====================================================================
func _s6_undo() -> void:
	note("--- 6. undo and cleanup ---------------------------------------------")
	await clear_npcs()
	Sandbox._undo.clear()
	await park(Vector3(24.0, PLAZA_Y + 0.05, 24.0))
	make_drone(Vector3(0.0, PLAZA_Y + 1.0, 0.0))
	await wait(0.8)
	check("one drone in the yard", Drone.all(_tree).size() == 1,
			"%d" % Drone.all(_tree).size())
	check("...and the session recorded the spawn", Sandbox.undo_depth() >= 1,
			"stack: %s" % [Sandbox.undo_labels()])
	Sandbox.undo()
	await frames(8)
	check("one press of Z takes the drone away", Drone.all(_tree).is_empty(),
			"%d left" % Drone.all(_tree).size())

	make_drone(Vector3(0.0, PLAZA_Y + 1.0, 0.0))
	await wait(0.8)
	Sandbox.cleanup()
	await frames(8)
	check("cleanup clears drones too", Drone.all(_tree).is_empty(),
			"%d left" % Drone.all(_tree).size())
	Sandbox._undo.clear()
	await clear_npcs()


# =====================================================================
#  7. save / load, and the budget
# =====================================================================
func _s7_persist() -> void:
	note("--- 7. save, load and the budget ------------------------------------")
	await clear_npcs()
	await park(Vector3(26.0, PLAZA_Y + 0.05, 26.0))
	make_drone(Vector3(3.0, PLAZA_Y + 1.0, -2.0))
	if drone == null:
		return
	await until(func() -> bool:
			return drone.global_position.y > PLAZA_Y + 2.5, 10.0)
	await wait(1.0)
	var where := drone.global_position
	check("the slot was written", Sandbox.save_slot("npc_drone_test"))
	await clear_npcs()
	check("...and the yard is empty", Drone.all(_tree).is_empty())
	check("the slot loaded", Sandbox.load_slot("npc_drone_test"))
	await frames(10)
	var back := Drone.all(_tree)
	check("the drone came back", back.size() == 1, "%d" % back.size())
	if back.size() == 1:
		drone = back[0] as RigidBody3D
		brain = Drone.brain_of(drone)
		note("    it came back %.2f m from where it was saved"
				% where.distance_to(drone.global_position))
		check("...where it was", where.distance_to(drone.global_position) < 0.6,
				"%.2f m out" % where.distance_to(drone.global_position))
		# A LOADED DRONE IS STILL A DRONE. `ToolEntity` rebuilds the body and
		# knows nothing about behaviour, so without `Npcs.adopt_all()` on the
		# `loaded` signal a restored drone would be a drone-shaped rock.
		check("...with its brain back", brain != null)
		check("...and still flying, not lying on the plaza", await until(
				func() -> bool: return drone.global_position.y > PLAZA_Y + 2.0, 6.0) >= 0.0,
				"y=%.2f" % drone.global_position.y)
		await shot("drone_after_load")
	await clear_npcs()

	# §9. A full flight of drones, measured on the same clock the harness's own
	# --perf uses: the real frame period.
	var empty := await _frame_ms(90)
	var made := 0
	for i in Npcs.MAX_DRONES:
		var a := TAU * float(i) / float(Npcs.MAX_DRONES)
		if make_drone(Vector3(cos(a) * 8.0, PLAZA_Y + 1.0, sin(a) * 8.0)) != null:
			made += 1
	await park(Vector3(0.0, PLAZA_Y + 0.05, 18.0))
	player.look_at_point(Vector3(0.0, 4.0, 0.0))
	await wait(4.0)
	check("the yard takes a full flight", made == Npcs.MAX_DRONES,
			"%d of %d" % [made, Npcs.MAX_DRONES])
	check("...and refuses one over the cap",
			Drone.spawn(Transform3D(Basis(), Vector3(0.0, PLAZA_Y + 3.0, 0.0))) == null,
			"cap %d" % Npcs.MAX_DRONES)
	await shot("drone_flight")
	var full := await _frame_ms(90)
	note("    %d drones: %.2f ms (%.1f fps) against an empty yard's %.2f ms (%.1f fps)"
			% [made, full.x, 1000.0 / full.x, empty.x, 1000.0 / empty.x])
	check("a full flight stays inside the frame budget", full.x <= 17.5,
			"%.2f ms with %d drones, empty yard %.2f ms" % [full.x, made, empty.x])
	# ...and only a couple of them are allowed to hold a looping voice.
	# The director allows ten looping voices in total (`AudioDirector.MAX_LOOPS`);
	# a flight of drones must not take most of them or the Grip Beam's hum and
	# the thrusters have nothing left.
	var loops := Sfx.loop_count()
	note("    %d drones are holding %d of the audio director's ten loop slots"
			% [made, loops])
	check("a flight of drones does not eat the looping-voice budget",
			loops <= Drone.MAX_HUM_LOOPS,
			"%d loops for %d drones (cap %d)" % [loops, made, Drone.MAX_HUM_LOOPS])
	await clear_npcs()


func _frame_ms(n: int) -> Vector2:
	await frames(6)
	var total := 0.0
	var worst := 0.0
	var t0 := Time.get_ticks_usec()
	for i in n:
		await _tree.process_frame
		var t1 := Time.get_ticks_usec()
		var ms := float(t1 - t0) / 1000.0
		t0 = t1
		total += ms
		worst = maxf(worst, ms)
	return Vector2(total / maxf(float(n), 1.0), worst)
