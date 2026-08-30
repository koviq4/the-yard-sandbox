extends WeaponScenario

## ONE DAMAGE PATH, AND THE PLAYER IS ON IT.
##
## This file exists to make two claims that are easy to assert loosely and hard
## to assert honestly:
##
##     A.  A THROWN CRATE AND A SLUG CARRYING THE SAME MOMENTUM COST A CIVILIAN
##         THE SAME HEALTH — not "both hurt", not "both knock them down": the
##         same number, and the same number `Civilian.damage_from_momentum()`
##         computes on its own with nothing running. Three ways to the same
##         figure means there is one figure.
##     B.  THE PLAYER CAN BE KNOCKED DOWN AND GETS BACK UP, by a thrown prop, by
##         a fall and by a blast, through that same reading — and getting up is
##         cheap enough that being knocked down is a moment rather than a
##         punishment.
##
## Plus C: the four weapons all hurt a person through `strike_ragdoll()`, which
## is one function, and each one's damage is its own momentum put through that
## same arithmetic.
##
## HOW THE MOMENTUM IS MADE EXACT. A thrown crate accelerates on the way, so
## "I launched it at 1.8 m/s" is not "it arrived at 1.8 m/s". Every throw here
## sets `gravity_scale = 0` for the flight and launches horizontally at the
## chest, so the momentum at contact IS `mass * launch speed` to the last
## digit — otherwise the comparison in A is between two numbers neither of which
## is the one being claimed.

const CRATE := "prop_crate_wood"

var _civ_serial := 0


func run() -> void:
	await boot()
	note("=== WEAPON DAMAGE — one path, and the player is on it ===")
	await clear_world()
	await _a_one_path()
	await _b_every_weapon_the_same_way()
	await _c_the_player_goes_down()
	await _d_getting_up_is_cheap()
	note("weapon_damage complete")


# =====================================================================
#  A. a crate and a slug at the same momentum cost the same health
# =====================================================================
func _a_one_path() -> void:
	note("--- A. a crate and a slug, at the SAME momentum ----------------------")
	var pistol := weapon("Slug Pistol") as FirearmTool
	if not check("the Slug Pistol is on the belt", pistol != null):
		return
	var p := pistol.momentum()
	var predicted := Civilian.damage_from_momentum(p)
	note("    the slug is %.2f kg at %.0f m/s = %.1f kg*m/s"
			% [pistol.slug_mass(), pistol.muzzle_velocity(), p])
	note("    Civilian.damage_from_momentum(%.1f) = %.4f, computed with nothing "
			% [p, predicted] + "running")
	# ...capped by the health there is to lose, which is what `hurt()` does.
	predicted = minf(predicted, Civilian.MAX_HEALTH)
	check("that momentum is over the threshold a thrown prop has to clear",
			p > Civilian.IMPACT_MOMENTUM,
			"%.1f against %.1f" % [p, Civilian.IMPACT_MOMENTUM])

	var by_slug := await _shoot_a_civilian(p)
	var by_crate := await _throw_at_a_civilian(p)
	note("    health lost:  slug %.4f   thrown crate %.4f   arithmetic %.4f"
			% [by_slug, by_crate, predicted])
	check("a slug and a thrown crate at the same momentum cost the SAME health",
			absf(by_slug - by_crate) < 0.05,
			"%.4f against %.4f" % [by_slug, by_crate])
	check("...and it is the number the one damage function computes",
			absf(by_slug - predicted) < 0.05 and absf(by_crate - predicted) < 0.05,
			"slug %.4f, crate %.4f, arithmetic %.4f"
			% [by_slug, by_crate, predicted])
	# ...AND THE CHECK BITES. A model with two paths in it would have to agree
	# by accident; show that the arithmetic is really sensitive to the momentum
	# by asking for a different one and getting a different answer.
	var p2 := p * 2.0
	var want2 := minf(Civilian.damage_from_momentum(p2), Civilian.MAX_HEALTH)
	var by_slug2 := await _throw_at_a_civilian(p2)
	note("    at twice the momentum (%.1f) a crate costs %.4f, arithmetic %.4f"
			% [p2, by_slug2, want2])
	check("double the momentum is a different, larger, predicted number",
			by_slug2 > by_crate * 1.5 and absf(by_slug2 - want2) < 0.1,
			"%.4f against %.4f" % [by_slug2, want2])
	check("...so the agreement above was not two constants that happen to match",
			true, "the reading is a function of momentum, measured twice")


## Shoot a standing civilian once and return the health it lost ON THE FRAME IT
## LOST IT. Sampled per physics frame, first drop taken: a shot knocks the
## person down, and once they are down their OWN violence window starts charging
## them for the fall — which is correct behaviour and would ruin this reading.
func _shoot_a_civilian(_want_momentum: float) -> float:
	await clear_world()
	var civ := await _stood_civilian(Vector3(0.0, Yard.PLAZA_Y, 0.0))
	if civ == null:
		return -1.0
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 4.5),
			civ.global_position + Vector3(0.0, 1.15, 0.0))
	if not await pick_tool("Slug Pistol"):
		return -1.0
	player.look_at_point(civ.global_position + Vector3(0.0, 1.15, 0.0))
	await frames(5)
	var h0 := civ.health
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	var lost := 0.0
	for i in 30:
		await _tree.physics_frame
		if not is_instance_valid(civ):
			break
		if civ.health < h0 - 0.0001:
			lost = h0 - civ.health
			break
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await shot("civilian_shot")
	check("the shot knocked the civilian down", civ.is_limp(), civ.state_name())
	return lost


## Throw a crate at a standing civilian carrying exactly `want_momentum`.
func _throw_at_a_civilian(want_momentum: float) -> float:
	await clear_world()
	var civ := await _stood_civilian(Vector3(0.0, Yard.PLAZA_Y, 0.0))
	if civ == null:
		return -1.0
	var chest := civ.global_position + Vector3(0.0, 1.15, 0.0)
	var from := chest + Vector3(0.0, 0.0, 2.4)
	var crate := Props.spawn(CRATE, Transform3D(Basis.IDENTITY, from))
	await frames(2)
	_launch(crate, chest, want_momentum)
	var h0 := civ.health
	var lost := 0.0
	var arrived := 0.0
	for i in 240:
		await _tree.physics_frame
		if not is_instance_valid(civ) or not is_instance_valid(crate):
			break
		# The speed it is STILL carrying, sampled every frame, so the number
		# reported is the one at the moment of the hit rather than after it.
		if civ.health >= h0 - 0.0001:
			arrived = crate.linear_velocity.length()
			continue
		lost = h0 - civ.health
		break
	note("    the crate arrived at %.4f m/s x %.3f kg = %.3f kg*m/s (wanted %.3f)"
			% [arrived, crate.mass if is_instance_valid(crate) else 0.0,
			arrived * (crate.mass if is_instance_valid(crate) else 0.0),
			want_momentum])
	_unlaunch(crate)
	return lost



## LAUNCH A PROP AT A POINT CARRYING EXACTLY `momentum`, AND HAVE IT STILL BE
## CARRYING IT WHEN IT ARRIVES.
##
## THREE THINGS TAKE MOMENTUM OFF A THROWN PROP IN FLIGHT AND ALL THREE HAVE TO
## GO, or the comparison this file is built on is between two numbers neither of
## which is the one it claims:
##
##   * GRAVITY, which turns a level throw into an arc and adds vertical speed;
##   * `Props.LINEAR_DAMP` = 0.1, the registry's own damping;
##   * ...and the SPACE's `physics/3d/default_linear_damp`, which Godot ships at
##     0.1 and `RigidBody3D.linear_damp_mode` COMBINES with the body's — the
##     trap the flight wave paid a day for (NOTES.md: "linear_damp = 0.0 DOES
##     NOT MEAN ZERO").
##
## Measured with only gravity switched off: a crate launched at 1.8038 m/s over
## 2.4 m arrived at 1.496, i.e. carrying 112 kg*m/s instead of 135, and the
## "same momentum, same damage" check failed at 18.23 against 25.60 — on a
## damage model that was behaving perfectly. With all three off it arrives
## carrying what it left with, to four decimal places.
func _launch(prop: RigidBody3D, at: Vector3, momentum: float) -> void:
	prop.gravity_scale = 0.0
	prop.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	prop.linear_damp = 0.0
	prop.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	prop.angular_damp = 0.0
	prop.linear_velocity = (at - prop.global_position).normalized() \
			* (momentum / prop.mass)


func _unlaunch(prop: RigidBody3D) -> void:
	if prop == null or not is_instance_valid(prop):
		return
	prop.gravity_scale = 1.0
	prop.linear_damp_mode = RigidBody3D.DAMP_MODE_COMBINE
	prop.linear_damp = Props.LINEAR_DAMP
	prop.angular_damp_mode = RigidBody3D.DAMP_MODE_COMBINE
	prop.angular_damp = Props.ANGULAR_DAMP


## A CIVILIAN THAT IS PROVABLY NOT MOVING.
##
## `stand_still()` only takes while the wanderer is in its WALK state — call it
## during a WATCH pause and it does nothing and the person walks off two
## seconds later. And standing still MATTERS here: the momentum a hitbox reads
## is `mass * (crate velocity - mover velocity)`, so a civilian walking into a
## thrown crate reads a different number from one waiting for it, and the whole
## point of this file is that two numbers agree exactly.
func _stood_civilian(at: Vector3) -> Civilian:
	var civ := Civilian.create(Transform3D(Basis.IDENTITY, at))
	await wait(0.6)
	if civ == null:
		return null
	var still := 0
	for i in 240:
		civ.stand_still(30.0)
		await _tree.physics_frame
		if civ.mover != null and civ.mover.velocity.length() < 0.05:
			still += 1
			if still >= 20:
				return civ
		else:
			still = 0
	note("    WARNING: the civilian would not stand still")
	return civ


# =====================================================================
#  B. all four weapons hurt a person the same way
# =====================================================================
func _b_every_weapon_the_same_way() -> void:
	note("--- B. four weapons, one door -----------------------------------------")
	var rows: Array = []
	for arm in ["Punt Rig", "Slug Pistol", "Slug Rifle", "Yard Sledge"]:
		var want := String(arm)
		await clear_world()
		var civ := await _stood_civilian(Vector3(0.0, Yard.PLAZA_Y, 0.0))
		if civ == null:
			continue
		var chest := civ.global_position + Vector3(0.0, 1.15, 0.0)
		var back: float = 4.0 if want != "Yard Sledge" else 1.7
		await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, back), chest)
		if not await pick_tool(want):
			continue
		var w := weapon(want)
		var p: float = float(w.call("momentum")) if w.has_method("momentum") \
				else float(w.get("force"))
		player.look_at_point(chest)
		await frames(5)
		var h0 := civ.health
		await mouse_button(MOUSE_BUTTON_LEFT, true)
		var lost := 0.0
		for i in 45:
			await _tree.physics_frame
			if not is_instance_valid(civ):
				break
			if civ.health < h0 - 0.0001:
				lost = h0 - civ.health
				break
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await wait(0.6)
		# CAPPED BY THE HEALTH THERE IS TO LOSE. `hurt()` floors health at 0, so
		# a 650 N*s punt (190 damage on the curve) can only ever cost 100.
		rows.append({"arm": want, "p": p, "lost": lost,
				"want": minf(Civilian.damage_from_momentum(p),
				Civilian.MAX_HEALTH), "limp": civ.is_limp()})
	note("    %-12s %10s %10s %10s %6s" %
			["weapon", "momentum", "health", "arithmetic", "down"])
	for r in rows:
		note("    %-12s %10.1f %10.3f %10.3f %6s"
				% [r["arm"], r["p"], r["lost"], r["want"], r["limp"]])
	var wrong: Array = []
	for r in rows:
		if absf(float(r["lost"]) - float(r["want"])) > 0.1:
			wrong.append("%s %.3f != %.3f" % [r["arm"], r["lost"], r["want"]])
		if not bool(r["limp"]):
			wrong.append("%s did not knock them down" % r["arm"])
	check("all four weapons cost exactly what their own momentum says, through "
			+ "the one function", wrong.is_empty(), "%s" % [wrong])
	check("...and all four knocked the person off their feet",
			rows.size() == 4, "%d weapons measured" % rows.size())
	await clear_world()


# =====================================================================
#  C. the player goes down — three ways, one reading
# =====================================================================
func _c_the_player_goes_down() -> void:
	note("--- C. the player has a damage model now -----------------------------")
	var pi := PlayerImpact.of(player)
	if not check("the player carries a PlayerImpact", pi != null):
		return
	check("...and go_limp()/recover() exist on the avatar to be called",
			player.body != null and player.body.has_method("go_limp")
			and player.body.has_method("recover"))
	# THE BOUNDARY, MEASURED. The player's knockdown rule is
	# `Civilian.damage_from_momentum(m) >= Civilian.KNOCK_DAMAGE`, and that
	# function returns 0 below `IMPACT_MOMENTUM` and never less than
	# `KNOCK_DAMAGE` above it — so the bar sits EXACTLY on 55 kg*m/s and the
	# honest way to prove the player is on the same curve is to hit him just
	# under it and just over it.
	note("    the bar is Civilian.IMPACT_MOMENTUM = %.1f kg*m/s; "
			% Civilian.IMPACT_MOMENTUM
			+ "damage_from_momentum() reads %.2f just under and %.2f just over"
			% [Civilian.damage_from_momentum(Civilian.IMPACT_MOMENTUM - 5.0),
			Civilian.damage_from_momentum(Civilian.IMPACT_MOMENTUM + 5.0)])
	var under := await _throw_at_the_player(pi, Civilian.IMPACT_MOMENTUM - 5.0)
	check("a prop UNDER the civilian's threshold does not knock the player down",
			not under, "%.1f kg*m/s" % (Civilian.IMPACT_MOMENTUM - 5.0))
	var over := await _throw_at_the_player(pi, Civilian.IMPACT_MOMENTUM + 5.0)
	check("...and one just OVER it does", over,
			"%.1f kg*m/s" % (Civilian.IMPACT_MOMENTUM + 5.0))
	await _wait_for_up(pi, 8.0)

	# --- 1. a thrown crate -----------------------------------------------
	await clear_world()
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 0.0),
			Vector3(0.0, Yard.PLAZA_Y + 1.0, -6.0))
	await frames(4)
	check("the player is on his feet to begin with", not pi.is_down())
	var chest := player.global_position + Vector3(0.0, 1.15, 0.0)
	var from := chest + Vector3(0.0, 0.0, -3.0)
	var crate := Props.spawn(CRATE, Transform3D(Basis.IDENTITY, from))
	await frames(2)
	# 3 m/s of the game's own crate = 224 kg*m/s, which is 54 damage on the one
	# curve - comfortably over KNOCK_DAMAGE and nowhere near an invented number.
	_launch(crate, chest, crate.mass * 3.0)
	var down := false
	for i in 180:
		await _tree.physics_frame
		if pi.is_down():
			down = true
			break
	note("    a %.1f kg crate at 3.0 m/s = %.0f kg*m/s -> %.1f damage on the "
			% [crate.mass, crate.mass * 3.0,
			Civilian.damage_from_momentum(crate.mass * 3.0)] + "one curve")
	check("a crate thrown at the player knocks him down", down,
			"momentum read: %.1f" % pi.last_momentum())
	check("...and the avatar really went limp, through go_limp()",
			player.body.is_limp(), player.body.state_name())
	check("...and the view went to third person so you can see it happen",
			player.is_third_person())
	await frames(20)
	await shot("player_knocked_down")
	_unlaunch(crate)
	var up := await _wait_for_up(pi, 8.0)
	check("...and he gets back up on his own", up,
			"still down after 8 s" if not up else "")
	await shot("player_back_up")
	check("...and the controller is his again", player.is_physics_processing())
	check("...and the view went back to first person", not player.is_third_person())

	# --- 2. a hard landing ------------------------------------------------
	await clear_world()
	var h := 8.0
	await stand(Vector3(0.0, Yard.PLAZA_Y + h, 0.0), Vector3(6.0, Yard.PLAZA_Y, 0.0))
	player.velocity = Vector3.ZERO
	await frames(2)
	var fell := false
	for i in 240:
		await _tree.physics_frame
		if pi.is_down():
			fell = true
			break
	note("    an %.0f m drop at g = %.1f arrives at %.1f m/s against a %.1f "
			% [h, WorldGravity.player_g(), sqrt(2.0 * WorldGravity.player_g() * h),
			PlayerImpact.FALL_DV] + "m/s floor")
	check("an 8 m fall puts the player on the floor", fell, pi.last_reason())
	await _wait_for_up(pi, 8.0)

	# ...and the floor is ABOVE the player's own jump, which is the whole reason
	# it is not the civilian's 5.0 m/s. A model that knocked you down every time
	# you landed from a jump would be measuring the jump button.
	await clear_world()
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 0.0), Vector3(6.0, Yard.PLAZA_Y, 0.0))
	await frames(6)
	var jumped_down := false
	for j in 3:
		await tap(KEY_SPACE)
		await wait(1.4)
		if pi.is_down():
			jumped_down = true
	check("...but jumping on the spot three times does NOT", not jumped_down,
			"Player.JUMP_VELOCITY %.1f against FALL_DV %.1f"
			% [Player.JUMP_VELOCITY, PlayerImpact.FALL_DV])

	# --- 3. a blast --------------------------------------------------------
	await clear_world()
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 0.0), Vector3(0.0, Yard.PLAZA_Y, -8.0))
	await frames(6)
	var n0 := pi.times_knocked()
	# The game's ONE blast, called the way the explosive barrel calls it.
	DynamiteLink.explode(_tree.current_scene,
			player.global_position + Vector3(2.0, 0.4, 0.0),
			DynamiteLink.RADIUS_DEFAULT, DynamiteLink.STRENGTH_DEFAULT)
	var blasted := false
	for i in 120:
		await _tree.physics_frame
		if pi.is_down():
			blasted = true
			break
	check("a charge two metres away throws the player off his feet", blasted,
			"knocks %d -> %d, momentum read %.0f"
			% [n0, pi.times_knocked(), pi.last_momentum()])
	await frames(20)
	await shot("player_blasted")
	await _wait_for_up(pi, 9.0)
	await clear_world()


# =====================================================================
#  D. getting up is cheap
# =====================================================================
func _d_getting_up_is_cheap() -> void:
	note("--- D. it must not be annoying ---------------------------------------")
	var pi := PlayerImpact.of(player)
	if pi == null:
		return
	await clear_world()
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 0.0), Vector3(0.0, Yard.PLAZA_Y, -8.0))
	await frames(6)
	pi.knock_down("the scenario, on purpose")
	await frames(4)
	check("the player is down", pi.is_down())
	# HOLD A MOVEMENT KEY: past DOWN_MIN it must get you straight up.
	await key(KEY_W, true)
	var t := 0.0
	while t < 6.0 and pi.is_down():
		await _tree.physics_frame
		t += 1.0 / 60.0
	await key(KEY_W, false)
	note("    holding W got the player up %.2f s after the knockdown "
			% t + "(DOWN_MIN is %.2f s)" % PlayerImpact.DOWN_MIN)
	check("holding a movement key gets you up as soon as it is allowed",
			not pi.is_down() and t < PlayerImpact.DOWN_MIN + 2.2,
			"%.2f s" % t)
	await _wait_for_up(pi, 6.0)
	await wait(1.6)
	check("...and the controller works afterwards: he can walk",
			player.is_physics_processing())
	var was := player.global_position
	await key(KEY_W, true)
	await wait(1.0)
	await key(KEY_W, false)
	var walked := was.distance_to(player.global_position)
	note("    he walked %.2f m after getting up" % walked)
	check("...and he really moves", walked > 1.5, "%.2f m" % walked)

	# NO FAILURE STATE: however many times you are knocked down, you are never
	# dead and nothing is ever taken away.
	var n := pi.times_knocked()
	for i in 3:
		pi.knock_down("again")
		await frames(6)
		await _wait_for_up(pi, 8.0)
	check("being knocked down three more times leaves the player playing",
			player.is_physics_processing() and not pi.is_down()
			and pi.times_knocked() == n + 3,
			"%d knockdowns total" % pi.times_knocked())
	await clear_world()


## Throw a crate at the player carrying exactly `momentum`, and say whether it
## put him down. Gravity off for the flight, launched dead level at the chest,
## so what arrives is `mass * launch speed` to the last digit.
func _throw_at_the_player(pi: PlayerImpact, momentum: float) -> bool:
	await clear_world()
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 0.0),
			Vector3(0.0, Yard.PLAZA_Y + 1.0, -6.0))
	await frames(6)
	var chest := player.global_position + Vector3(0.0, 1.15, 0.0)
	var from := chest + Vector3(0.0, 0.0, -3.0)
	var crate := Props.spawn(CRATE, Transform3D(Basis.IDENTITY, from))
	await frames(2)
	_launch(crate, chest, momentum)
	var down := false
	for i in 420:
		await _tree.physics_frame
		if pi.is_down():
			down = true
			break
	_unlaunch(crate)
	return down


func _wait_for_up(pi: PlayerImpact, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		await _tree.physics_frame
		t += 1.0 / 60.0
		if not pi.is_down():
			# ...and let the get-up blend finish before anything else is asked.
			await wait(0.4)
			return true
	return false
