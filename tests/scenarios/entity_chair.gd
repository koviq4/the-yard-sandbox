extends EntityScenario

## THE CHAIR — and the only claim that matters is that it actually seats the
## player and lets them out again.
##
## "Seats" is four measurements, not one: the eye ends up at sitting height, the
## walk keys stop moving you, looking around still works, and the chair carries
## you if it moves. "Lets you out" is the other four: E gets you up, so do SPACE
## and ESCAPE, you end up beside the chair rather than inside it, and you can
## walk again.

var _chair: RigidBody3D


func run() -> void:
	await boot()
	await _test_spawn()
	await _test_sit()
	await _test_riding()
	await _test_get_up()
	await _test_the_other_exits()
	await _test_seated_impact()
	await clear_made()
	note("entity_chair complete")


func _test_spawn() -> void:
	note("--- 1. a chair on the plaza -----------------------------------------")
	_chair = await place("ent_chair", Vector3(5.0, PLAZA, -6.0), 35.0)
	check("a chair spawns", _chair != null)
	if _chair == null:
		return
	var m := SandboxEntity.meta("ent_chair")
	note("    %.2f kg, %s, %d tris, collision %s"
			% [_chair.mass, m["material"], int(m["tris"]),
			(m["collision"] as Dictionary)["shape"]])
	check("...with an honest mass", _chair.mass > 5.0 and _chair.mass < 45.0,
			"%.3f kg" % _chair.mass)
	check("...and a compound collider, so a crate fits under the seat",
			String((m["collision"] as Dictionary)["shape"]) == "compound")
	var settled := await settle([_chair], 8.0)
	check("it settles on its feet", settled)
	check("...the right way up", _chair.global_basis.y.dot(Vector3.UP) > 0.9,
			"up axis %.3f" % _chair.global_basis.y.dot(Vector3.UP))


func _test_sit() -> void:
	note("--- 2. E sits you in it ---------------------------------------------")
	var logic := SandboxEntity.logic(_chair) as EntityChair
	check("the chair carries seating behaviour", logic != null)
	if logic == null:
		return
	var got := await walk_to(_chair, 1.3,
			_chair.global_position + Vector3(0.0, 0.15, 0.0))
	check("a viewpoint exists with the chair under the crosshair", got)
	if not got:
		return
	var hud := interact()
	await frames(3)
	check("it offers a seat", hud != null and hud.prompt_text() == "SIT",
			"prompt=%s" % (hud.prompt_text() if hud else "-"))
	await shot("prompt_sit")

	var stood_at := player.global_position
	await press_use()
	check("E seats the player", logic.occupied() and logic.rider() == player)
	check("...and the interaction handler knows who is seated",
			EntityInteract.seated_in == logic)
	var eye := player.eye_position().y
	var sa: Array = SandboxEntity.meta("ent_chair")["seat_at"]
	var seat_y: float = (_chair.global_transform * Vector3(
			float(sa[0]), float(sa[1]), float(sa[2]))).y
	note("    the seat surface is at y=%.3f and the eye ended up at y=%.3f (%.3f above it)"
			% [seat_y, eye, eye - seat_y])
	check("THE PLAYER IS SITTING, not standing in the chair",
			eye - seat_y > 0.5 and eye - seat_y < 1.0,
			"the eye is %.3f m above the seat; a seated adult's is about 0.75"
			% (eye - seat_y))
	check("...and is over the seat, not beside it",
			Vector2(player.global_position.x - _chair.global_position.x,
					player.global_position.z - _chair.global_position.z).length() < 0.3,
			"%.3f m off the chair's axis"
			% Vector2(player.global_position.x - _chair.global_position.x,
					player.global_position.z - _chair.global_position.z).length())
	check("...and somewhere other than where they were standing",
			stood_at.distance_to(player.global_position) > 0.2)
	await shot("seated")

	# A chair you cannot get out of is a trap, and a chair that will not let you
	# LOOK is nearly as bad.
	var yaw0 := player.yaw
	await look(Vector2(300.0, 0.0), 8)
	note("    looking around while seated moved the view %.1f degrees"
			% rad_to_deg(absf(player.yaw - yaw0)))
	check("you can still look around while sitting down",
			absf(player.yaw - yaw0) > 0.3, "%.4f rad" % absf(player.yaw - yaw0))

	# ...and the walk keys must do nothing at all.
	var before := player.global_position
	await key(KEY_W, true)
	await wait(0.8)
	await key(KEY_W, false)
	await frames(2)
	note("    holding W for 0.8 s moved the seated player %.4f m"
			% before.distance_to(player.global_position))
	check("the walk keys do not move a seated player",
			before.distance_to(player.global_position) < 0.02,
			"it moved %.4f m" % before.distance_to(player.global_position))


func _test_riding() -> void:
	note("--- 3. the chair carries you ----------------------------------------")
	var logic := SandboxEntity.logic(_chair) as EntityChair
	if logic == null or not logic.occupied():
		check("still seated for the ride test", false)
		return
	var chair0 := _chair.global_position
	var me0 := player.global_position
	_chair.sleeping = false
	_chair.apply_central_impulse(Vector3(1.0, 0.25, 0.6).normalized() * _chair.mass * 3.4)
	await wait(1.0)
	var chair_moved := chair0.distance_to(_chair.global_position)
	var me_moved := me0.distance_to(player.global_position)
	note("    the chair travelled %.3f m and took the player %.3f m with it"
			% [chair_moved, me_moved])
	check("a shoved chair really moves", chair_moved > 0.3, "%.3f m" % chair_moved)
	check("...and the player rides it", absf(me_moved - chair_moved) < 0.25,
			"chair %.3f m, player %.3f m" % [chair_moved, me_moved])
	await shot("riding")
	await settle([_chair], 6.0)


func _test_get_up() -> void:
	note("--- 4. E gets you out again -----------------------------------------")
	var logic := SandboxEntity.logic(_chair) as EntityChair
	var hud := interact()
	await frames(3)
	check("the prompt offers a way out",
			hud != null and hud.prompt_text() == "GET UP",
			"prompt=%s" % (hud.prompt_text() if hud else "-"))
	await press_use()
	check("E stands the player up", not logic.occupied())
	check("...and clears the seated flag", EntityInteract.seated_in == null)
	await frames(4)
	var gap := Vector2(player.global_position.x - _chair.global_position.x,
			player.global_position.z - _chair.global_position.z).length()
	note("    stood up %.3f m to one side of the chair, feet at y=%.3f (exit: %s)"
			% [gap, player.global_position.y, logic.last_exit])
	# GETTING OUT MUST NOT THROW THE CHAIR, and it used to. A dismount point
	# chosen without looking at the chair put the player's capsule inside it, the
	# solver ejected them both, and a 20 kg chair left at 32 m/s.
	note("    the chair is doing %.3f m/s after the dismount"
			% _chair.linear_velocity.length())
	check("STANDING UP DOES NOT PUNT THE CHAIR ACROSS THE YARD",
			_chair.linear_velocity.length() < 1.0,
			"it left at %.3f m/s" % _chair.linear_velocity.length())
	check("you end up BESIDE the chair, not inside it", gap > 0.35,
			"%.3f m away" % gap)
	check("...and on the ground", absf(player.global_position.y - PLAZA) < 0.6,
			"feet at y=%.3f, plaza at %.2f" % [player.global_position.y, PLAZA])

	# WALK AWAY FROM THE CHAIR, NOT THROUGH IT. Standing up leaves the player
	# facing the chair — they were looking at it to press E — so the first
	# version of this held W and drove the player straight into it at 5 m/s. A
	# CharacterBody3D walking into a 20 kg rigid body is depenetrated by the
	# solver every frame, which tipped the chair on its side and punted it
	# fifteen metres up the yard; the NEXT test then reported that it could not
	# aim at the chair, which was true and had nothing to do with the chair. The
	# claim being made here is "you can walk again", and walking away proves it
	# exactly as well.
	var away := player.global_position - _chair.global_position
	player.set_look(atan2(-away.x, -away.z), 0.0)
	await frames(3)
	var before := player.global_position
	await key(KEY_W, true)
	await wait(0.8)
	await key(KEY_W, false)
	await frames(2)
	note("    holding W after standing up moved the player %.3f m, away from the chair"
			% before.distance_to(player.global_position))
	check("you can walk again", before.distance_to(player.global_position) > 0.6,
			"it moved %.3f m" % before.distance_to(player.global_position))
	check("...and the chair is still standing where it was left",
			_chair.global_basis.y.dot(Vector3.UP) > 0.9,
			"up axis %.3f" % _chair.global_basis.y.dot(Vector3.UP))
	await shot("stood_up")
	await settle([_chair], 4.0)


func _test_the_other_exits() -> void:
	note("--- 5. SPACE and ESCAPE get you out too -----------------------------")
	var logic := SandboxEntity.logic(_chair) as EntityChair
	for code in [KEY_SPACE, KEY_ESCAPE]:
		var got := await walk_to(_chair, 1.3,
				_chair.global_position + Vector3(0.0, 0.15, 0.0))
		if not got:
			check("could aim at the chair again", false)
			return
		note("    [%s] before sitting: chair at %s, %.2f m/s, up %.2f"
				% [OS.get_keycode_string(code), _chair.global_position,
				_chair.linear_velocity.length(), _chair.global_basis.y.dot(Vector3.UP)])
		await press_use()
		if not logic.occupied():
			check("sat down again for the %s test" % OS.get_keycode_string(code), false)
			return
		note("    [%s] seated: chair at %s, %.2f m/s, player at %s"
				% [OS.get_keycode_string(code), _chair.global_position,
				_chair.linear_velocity.length(), player.global_position])
		await tap(code)
		await frames(3)
		note("    [%s] stood: chair at %s, %.2f m/s, up %.2f; player at %s (exit: %s)"
				% [OS.get_keycode_string(code), _chair.global_position,
				_chair.linear_velocity.length(),
				_chair.global_basis.y.dot(Vector3.UP), player.global_position,
				logic.last_exit])
		check("%s gets you out of the chair" % OS.get_keycode_string(code),
				not logic.occupied())
		check("...and hands the player back their collider",
				player.collision_layer != 0 and player.is_physics_processing(),
				"layer=%d physics=%s" % [player.collision_layer, player.is_physics_processing()])


# =====================================================================
#  6. THE THING YOU ARE SITTING IN IS NOT A THING THAT HAS HIT YOU
# =====================================================================
## This section exists because the hole it closes was open for a day and cost
## another wave two green checks and a morning, and NOTHING WOULD HAVE CAUGHT IT
## IN THIS FILE: every check above rides a chair that is barely moving.
##
## `PlayerImpact` hangs an `Area3D` on the player's capsule and reads every
## `RigidBody3D` in group `prop` that enters it as `mass * relative speed`. A
## seated player's capsule is buried in the chair by construction (the eye has to
## reach sitting height and the origin is at the feet), `host.velocity` is zeroed
## every frame while somebody is seated, and `add_collision_exception_with()` —
## which this file holds against the chair for the whole sit — excuses two bodies
## from the SOLVER and does nothing at all to an `Area3D`. So a moving chair read
## as an assault on the person riding it, and a 20 kg chair only has to be doing
## 2.75 m/s to clear the 55 kg*m/s bar.
##
## Four claims, and the third is as important as the first two: not injured by
## the chair, not injured by the CART the chair is welded to, still injured by a
## crate that genuinely hits him, and thrown clear rather than dragged when he is.
func _test_seated_impact() -> void:
	note("--- 6. a moving seat does not injure the man in it -------------------")
	var pi := PlayerImpact.of(player)
	if not check("the player carries a PlayerImpact to be fooled", pi != null):
		return
	var logic := SandboxEntity.logic(_chair) as EntityChair
	if logic == null:
		check("the chair still carries seating behaviour", false)
		return

	# --- A. the plain chair, shoved hard, with somebody in it ------------
	var got := await walk_to(_chair, 1.3,
			_chair.global_position + Vector3(0.0, 0.15, 0.0))
	if not check("could sit down again for the impact test", got):
		return
	await press_use()
	if not check("seated for the impact test", logic.occupied()):
		return
	var knocks0 := pi.times_knocked()
	_chair.sleeping = false
	_chair.apply_central_impulse(Vector3(1.0, 0.0, 0.35).normalized()
			* _chair.mass * 8.0)
	var fastest := 0.0
	var worst := 0.0
	var counterfactual := 0.0
	for i in 60:
		await _tree.physics_frame
		if not logic.occupied():
			break
		var v := _chair.linear_velocity.length()
		fastest = maxf(fastest, v)
		worst = maxf(worst, pi.momentum_from(_chair))
		counterfactual = maxf(counterfactual, _chair.mass * v)
	note("    the chair reached %.2f m/s with the player in it; the reading was "
			% fastest + "%.1f kg*m/s, and mass x speed would have been %.1f"
			% [worst, counterfactual])
	check("A MOVING CHAIR IS NOT A BLOW TO THE MAN SITTING IN IT",
			worst == 0.0, "%.3f kg*m/s read" % worst)
	check("...and the shove was hard enough to have knocked him down before",
			counterfactual > Civilian.IMPACT_MOMENTUM * 2.0,
			"%.1f kg*m/s against the %.1f kg*m/s bar = %.1f damage"
			% [counterfactual, Civilian.IMPACT_MOMENTUM,
			Civilian.damage_from_momentum(counterfactual)])
	check("...so nothing knocked him down", pi.times_knocked() == knocks0,
			"knocks %d -> %d, last: %s"
			% [knocks0, pi.times_knocked(), pi.last_reason()])
	check("...and he is still in the chair", logic.occupied())
	await settle([_chair], 6.0)

	# --- B. ...welded to a cart, which is a different body ---------------
	# THE CASE THE PREVIOUS WAVE EXPLICITLY FLAGGED AS STILL BROKEN. A welded
	# member has no collision layer of its own (`WeldLink._absorb`), so the body
	# an `Area3D` actually sees is the WELD ROOT, and a fix written against the
	# seat's own body would have missed it entirely. `ride_bodies()` answers from
	# the weld graph for exactly this reason.
	var plate := Props.spawn("prop_chassis_plate_metal", Transform3D(
			Basis.IDENTITY, _chair.global_position + Vector3(1.6, 0.4, 0.0)))
	if plate == null:
		check("a cart to weld the chair to", false)
		return
	made.append(plate)
	await settle([plate], 6.0)
	var link := WeldLink.weld(plate, _chair, world)
	await frames(4)
	var root := WeldLink.root_of(_chair)
	check("the chair is welded to a cart", link != null and root != null
			and root != _chair, "root is %s" % (root.name if root else "-"))
	if root == null or root == _chair:
		return
	var ride: Array = logic.ride_bodies()
	var names := ""
	for b in ride:
		names += ("" if names == "" else ", ") + String(b.name)
	check("...and the seat knows the cart is part of what it is riding",
			ride.has(root), "%d bodies: %s" % [ride.size(), names])
	knocks0 = pi.times_knocked()
	root.sleeping = false
	root.apply_central_impulse(Vector3(1.0, 0.0, 0.35).normalized()
			* root.mass * 8.0)
	fastest = 0.0
	worst = 0.0
	counterfactual = 0.0
	for i in 60:
		await _tree.physics_frame
		if not logic.occupied():
			break
		var v := root.linear_velocity.length()
		fastest = maxf(fastest, v)
		worst = maxf(worst, pi.momentum_from(root))
		counterfactual = maxf(counterfactual, root.mass * v)
	note("    the %.0f kg cart reached %.2f m/s under the seated player; the "
			% [root.mass, fastest] + "reading was %.1f kg*m/s against a mass x "
			% worst + "speed of %.1f" % counterfactual)
	check("A CART THE CHAIR IS WELDED TO IS NOT A BLOW EITHER",
			worst == 0.0, "%.3f kg*m/s read" % worst)
	check("...and that cart could have knocked him down many times over",
			counterfactual > Civilian.IMPACT_MOMENTUM * 5.0,
			"%.1f kg*m/s = %.1f damage on the one curve"
			% [counterfactual, Civilian.damage_from_momentum(counterfactual)])
	check("...so nothing knocked him down", pi.times_knocked() == knocks0,
			"knocks %d -> %d" % [knocks0, pi.times_knocked()])
	await shot("riding_a_welded_cart")
	await settle([root], 8.0)

	# --- C. ...and he is NOT invulnerable ---------------------------------
	# The patch this replaced switched the hitbox off for the length of the sit,
	# which made a seated driver immune to everything. That is not the claim
	# being made here and it must not be true: the frame changed, the reading did
	# not. A crate that closes on the seat at speed still costs you the seat.
	if not logic.occupied():
		check("still seated for the genuine-blow test", false)
		return
	var chest := player.global_position + Vector3(0.0, 1.15, 0.0)
	var aim := (player.global_basis * Vector3(0.0, 0.0, -1.0)).normalized()
	var crate := Props.spawn("prop_crate_wood",
			Transform3D(Basis.IDENTITY, chest + aim * 3.5))
	made.append(crate)
	await frames(2)
	var reading := crate.mass * 3.0
	note("    a %.1f kg crate closing at 3.0 m/s = %.0f kg*m/s -> %.1f damage"
			% [crate.mass, reading, Civilian.damage_from_momentum(reading)])
	crate.gravity_scale = 0.0
	crate.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	crate.linear_damp = 0.0
	crate.linear_velocity = (chest - crate.global_position).normalized() * 3.0
	var seat_v := logic.seat_velocity()
	var down := false
	for i in 180:
		await _tree.physics_frame
		if pi.is_down():
			down = true
			break
	crate.gravity_scale = 1.0
	crate.linear_damp_mode = RigidBody3D.DAMP_MODE_COMBINE
	crate.linear_damp = Props.LINEAR_DAMP
	check("A CRATE THAT GENUINELY HITS A SEATED PLAYER STILL PUTS HIM DOWN",
			down, "momentum read %.1f kg*m/s (the seat was doing %.2f m/s)"
			% [pi.last_momentum(), seat_v.length()])

	# --- D. `seated AND down` has a story: THROWN CLEAR -------------------
	if down:
		check("...and he is out of the chair, not limp in it",
				EntityInteract.seated_in == null and not logic.occupied(),
				"seated_in=%s occupied=%s"
				% [EntityInteract.seated_in, logic.occupied()])
		check("...and the avatar really went limp", player.body.is_limp(),
				player.body.state_name())
		var thrown := pi.last_eject()
		note("    thrown clear at %.2f m/s (%s), the seat was doing %.2f m/s"
				% [thrown.length(), thrown, seat_v.length()])
		check("...THROWN CLEAR, up and away, rather than dropped in place",
				thrown.length() > 1.0 and thrown.y > 0.5,
				"%.2f m/s, %.2f m/s of it upward" % [thrown.length(), thrown.y])
		await frames(30)
		await shot("thrown_out_of_the_chair")
		var pelvis := player.body.limb("pelvis") as Node3D
		var gap := 0.0
		if pelvis != null:
			gap = Vector2(pelvis.global_position.x - _chair.global_position.x,
					pelvis.global_position.z - _chair.global_position.z).length()
		note("    a second later the body is %.2f m from the chair" % gap)
		check("...and he is NOT being dragged along inside the chair", gap > 0.5,
				"%.2f m away" % gap)
		var up := false
		for i in 480:
			await _tree.physics_frame
			if not pi.is_down():
				up = true
				break
		check("...and he gets straight back up, on his feet and playing",
				up and player.is_physics_processing()
				and player.collision_layer != 0,
				"layer=%d physics=%s" % [player.collision_layer,
				player.is_physics_processing()])
		await wait(0.5)
		await shot("back_on_his_feet")
