extends VehicleScenario

## NPC FACTIONS — a spawned crowd fights instead of ignoring each other.
## Plus the cockpit/driving HUD, which is in this file because §9's budget and
## `RESUME.md`'s launch discipline both say the cost is per LAUNCH: one Godot
## start covers both halves of this wave.
##
## It extends `VehicleScenario` (and so `ToolScenario`) because the SECOND half
## needs the whole "walk up to a machine, press E, drive it" apparatus that wave
## paid for, and the first half needs props, the beam and the tool belt. The
## handful of ragdoll measurements it wants are small and are written here.
##
## TEN SECTIONS:
##
##   A  the model — the hostility table itself, and the §3 colours
##   B  a crowd FIGHTS, and never targets its own side (sampled every frame)
##   C  line of sight: a wall you built out of the construction kit stops it
##   D  friendly fire never escalates; a NEUTRAL who hits you makes a grudge
##   E  the thrower picks a prop up and lobs it, and the physics does the rest
##   F  first class in the sandbox: grabbable, freezable, undoable, cleanable,
##      and carried by save/load with its side and its role
##   G  you can tell the sides apart FROM A CAPTURED FRAME, by pixel
##   H  §9's budget with a real battle running
##   I  the cockpit HUD: sit in the buggy and the Grip Beam is stowed
##   J  the same machine with a wing on it says FLY, and the rows change
##
## WHAT "NEVER TARGETS ITS OWN SIDE" IS MEASURED AS. Not "at the end of the
## fight nobody had hit a friendly" — that is a coin toss you can win. Section B
## samples EVERY fighter's `threat()` and `last_hit()` on EVERY frame of a
## twelve-second battle and counts the frames on which either was a member of
## the sampler's own faction. The bar is zero out of several thousand.

const PLAZA_Y := 0.2
const SLOT := "faction_test"

var fighters: Array[Fighter] = []
var drones: Array[RigidBody3D] = []
var civs: Array[Civilian] = []


func run() -> void:
	await boot()
	Sandbox.set_allowed(true)
	await _a_the_model()
	await _b_a_crowd_fights()
	await _c_line_of_sight()
	await _d_friendly_fire()
	await _e_the_thrower()
	await _f_first_class()
	await _g_you_can_see_the_sides()
	await _h_the_budget()
	await _i_the_cockpit()
	await _j_flying_and_the_prompt()
	await _clear_npcs()


# =====================================================================
#  helpers
# =====================================================================
func make_fighter(at: Vector3, faction_id: String, role: String,
		yaw_deg: float = 0.0) -> Fighter:
	var f := Fighter.make(Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), at),
			faction_id, role, null, true)
	if f != null:
		fighters.append(f)
	return f


func make_civ(at: Vector3, faction_id: String = Faction.NEUTRAL) -> Civilian:
	var c := Civilian.create(Transform3D(Basis(), at), "", null, true, faction_id)
	if c != null:
		civs.append(c)
	return c


func make_drone(at: Vector3) -> RigidBody3D:
	var b := Drone.spawn(Transform3D(Basis(), at))
	if b != null:
		drones.append(b)
	return b


func _clear_npcs() -> void:
	for n in _tree.get_nodes_in_group(Ragdoll.GROUP):
		if is_instance_valid(n):
			n.queue_free()
	for n in _tree.get_nodes_in_group(Drone.DRONE_GROUP):
		if is_instance_valid(n):
			n.queue_free()
	fighters.clear()
	civs.clear()
	drones.clear()
	await frames(8)


func _park(at: Vector3) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = at
	await frames(3)


## The REAL frame period in milliseconds, averaged and worst, over `n` rendered
## frames — the same measurement `harness.gd` writes into perf.json and the same
## one `npc_civilian`'s budget section uses, so the two tables are comparable.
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


## The average colour of a patch of screen, or alpha < 0 if the patch is off it.
func _patch(img: Image, px: Vector2, r: int) -> Color:
	var x0 := int(px.x) - r
	var y0 := int(px.y) - r
	if x0 < 0 or y0 < 0 or x0 + r * 2 >= img.get_width() or y0 + r * 2 >= img.get_height():
		return Color(0.0, 0.0, 0.0, -1.0)
	var acc := Color(0.0, 0.0, 0.0)
	var n := 0
	for y in range(y0, y0 + r * 2 + 1):
		for x in range(x0, x0 + r * 2 + 1):
			acc += img.get_pixel(x, y)
			n += 1
	return Color(acc.r / n, acc.g / n, acc.b / n)


## WHAT COLOUR THIS PERSON'S CHEST IS ON THE SCREEN. Sampled as a grid over the
## torso body's own projected extent and reduced by the MEDIAN of `r - b`, which
## is the axis the two crews are separated along — a mean would be dragged by
## one background pixel at the silhouette edge, and the median cannot be.
func _chest_colour(rag: Ragdoll, img: Image) -> Color:
	var torso := rag.limb("torso")
	if torso == null or not is_instance_valid(torso):
		return Color(0.0, 0.0, 0.0, -1.0)
	var axis := torso.global_basis.y
	var side := torso.global_basis.x
	var cols: Array[Color] = []
	var keys: Array[float] = []
	for t in [-0.5, -0.25, 0.0, 0.25, 0.5]:
		for s in [-0.45, -0.22, 0.0, 0.22, 0.45]:
			var p := torso.global_position + axis * (0.34 * float(t)) \
					+ side * (0.32 * float(s))
			if player.camera.is_position_behind(p):
				continue
			var c := _patch(img, player.camera.unproject_position(p), 1)
			if c.a < 0.0:
				continue
			cols.append(c)
			keys.append(c.r - c.b)
	if cols.is_empty():
		return Color(0.0, 0.0, 0.0, -1.0)
	var order := keys.duplicate()
	order.sort()
	var mid: float = order[order.size() / 2]
	for i in keys.size():
		if is_equal_approx(keys[i], mid):
			return cols[i]
	return cols[0]


# =====================================================================
#  A. the model
# =====================================================================
func _a_the_model() -> void:
	note("--- A. the faction model --------------------------------------------")
	var ids := Faction.ids()
	note("    factions: %s" % ", ".join(PackedStringArray(ids)))
	check("there are at least three sides in the world",
			ids.size() >= 3, "%d" % ids.size())

	# HOSTILITY IS SYMMETRIC AND NOBODY IS AGAINST THEMSELVES. Asserted over the
	# WHOLE table rather than on the pair this wave happens to ship, so a third
	# crew added later cannot be added half-way round.
	var asym := PackedStringArray()
	var self_hate := PackedStringArray()
	for a in ids:
		for b in ids:
			if Faction.hostile(String(a), String(b)) \
					!= Faction.hostile(String(b), String(a)):
				asym.append("%s/%s" % [a, b])
		if Faction.hostile(String(a), String(a)):
			self_hate.append(String(a))
	check("hostility is symmetric across the whole table", asym.is_empty(),
			"asymmetric: %s" % ", ".join(asym))
	check("nobody is hostile to their own side", self_hate.is_empty(),
			"self-hostile: %s" % ", ".join(self_hate))

	check("THE TWO CREWS ARE HOSTILE TO EACH OTHER",
			Faction.hostile(Faction.RED, Faction.BLUE))
	check("...and the machines are against everybody",
			Faction.hostile(Faction.MACHINE, Faction.RED)
			and Faction.hostile(Faction.MACHINE, Faction.BLUE)
			and Faction.hostile(Faction.MACHINE, Faction.NEUTRAL))
	check("...and the neutral staff quarrel with nobody but the machines",
			not Faction.hostile(Faction.NEUTRAL, Faction.RED)
			and not Faction.hostile(Faction.NEUTRAL, Faction.BLUE))

	# §3: the two crews wear PALETTE colours, and the pair is genuinely far
	# apart. `#c94f3d` and `#3d6ec9` are the plastic-prop hues in the bible's
	# table; the separation is asserted rather than eyeballed because section G
	# is going to read it off a screen.
	var red := Faction.colour(Faction.RED)
	var blue := Faction.colour(Faction.BLUE)
	check("the crews' colours are §3's plastic hues",
			red.to_html(false) == "c94f3d" and blue.to_html(false) == "3d6ec9",
			"%s / %s" % [red.to_html(false), blue.to_html(false)])
	var sep := absf((red.r - red.b) - (blue.r - blue.b))
	check("...and they are far apart on the red-blue axis", sep > 0.9,
			"separation %.3f" % sep)
	# Hard rule 4: nothing pure black and nothing pure white anywhere.
	var bad := PackedStringArray()
	for id in ids:
		var c := Faction.colour(String(id))
		if c.r >= 0.949 and c.g >= 0.949 and c.b >= 0.949:
			bad.append(String(id))
		if c.r <= 0.06 and c.g <= 0.06 and c.b <= 0.06:
			bad.append(String(id))
	check("no faction colour breaks hard rule 4", bad.is_empty(),
			"offenders: %s" % ", ".join(bad))

	# The Q menu.
	var entries := SpawnCatalog.entries("npcs")
	var names := PackedStringArray()
	for e in entries:
		names.append(String(e["id"]))
	note("    NPCs tab: %s" % ", ".join(names))
	var want := PackedStringArray()
	for crew in Faction.CREWS:
		for role in Fighter.ROLES:
			want.append("npc_%s_%s" % [crew, role])
	var missing := PackedStringArray()
	for w in want:
		if not names.has(w):
			missing.append(String(w))
	check("EVERY CREW AND ROLE IS IN THE Q MENU", missing.is_empty(),
			"missing: %s" % ", ".join(missing))
	check("...and the civilian and the drone are still there",
			names.has("npc_civilian") and names.has("npc_drone"))

	# The CREW tile's OWN callable makes one — the tile is not a decoration.
	var crew_tile: Dictionary = {}
	for e in entries:
		if String(e["id"]).begins_with("npc_%s" % Faction.RED):
			crew_tile = e
			break
	check("there is a crew tile to click", not crew_tile.is_empty())
	var made: Node3D = null
	if not crew_tile.is_empty():
		made = (crew_tile["spawn"] as Callable).call(
				Transform3D(Basis(), Vector3(-14.0, PLAZA_Y, -14.0))) as Node3D
	check("the crew tile's own callable makes somebody on that crew",
			made != null and made is Fighter
			and (made as Fighter).faction == Faction.RED,
			"got %s" % ("null" if made == null else made.get_class()))
	if made != null:
		var mf := made as Fighter
		note("    the tile made a %s %s" % [mf.faction_name(), mf.role()])
		made.queue_free()
	await frames(6)
	Sandbox._undo.clear()


# =====================================================================
#  B. a crowd fights
# =====================================================================
func _b_a_crowd_fights() -> void:
	note("--- B. a spawned crowd fights ---------------------------------------")
	await _clear_npcs()
	await _park(Vector3(0.0, PLAZA_Y + 0.05, 34.0))
	player.look_at_point(Vector3(0.0, 1.0, 0.0))

	# Three a side, facing each other across fourteen metres of plaza, plus two
	# bystanders who are on nobody's side.
	for i in 3:
		make_fighter(Vector3(-7.0, PLAZA_Y, -4.0 + 4.0 * float(i)), Faction.RED,
				Fighter.BRAWLER, 90.0)
		make_fighter(Vector3(7.0, PLAZA_Y, -4.0 + 4.0 * float(i)), Faction.BLUE,
				Fighter.BRAWLER, -90.0)
	make_civ(Vector3(0.0, PLAZA_Y, 12.0))
	make_civ(Vector3(3.0, PLAZA_Y, 13.0))
	await frames(10)
	check("six fighters and two bystanders are in the yard",
			fighters.size() == 6 and civs.size() == 2,
			"%d fighters, %d civilians" % [fighters.size(), civs.size()])
	await shot("crowd_before")

	# EVERY FRAME, EVERY FIGHTER. See the header.
	var caught_a_swing := false
	var _bearing := deg_to_rad(60.0)
	var frames_n := 0
	var friendly_target := 0
	var friendly_hit := 0
	var engaged := 0
	var states := {}
	var t := 0.0
	while t < 12.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		frames_n += 1
		for f in fighters:
			if not is_instance_valid(f):
				continue
			states[f.state_name()] = int(states.get(f.state_name(), 0)) + 1
			var th := f.threat()
			if th != null and is_instance_valid(th):
				engaged += 1
				if Faction.of(th) == f.faction:
					friendly_target += 1
			var lh := f.last_hit()
			if lh != null and is_instance_valid(lh) and Faction.of(lh) == f.faction:
				friendly_hit += 1
		# TWO FRAMES OF THE SAME FIGHT: one from where a player would stand to
		# watch it, and one from ten metres, because the first frame this wave
		# captured was taken from 34 m and six people at 34 m are six smudges.
		# §1 says the comedy comes from the ragdolls, and a frame that cannot
		# show a ragdoll cannot be judged.
		# ONE FRAME OF AN ACTUAL BLOW. A frame taken on a stopwatch catches a
		# lull as often as not; this one waits for somebody to be mid-swing and
		# photographs THAT, which is the thing §1 says the comedy lives in.
		if not caught_a_swing and t > 3.0:
			for f in fighters:
				if is_instance_valid(f) and f.is_attacking():
					caught_a_swing = true
					await _park(f.global_position
							+ Vector3(cos(_bearing) * 4.4, 0.05 - PLAZA_Y + PLAZA_Y,
							sin(_bearing) * 4.4))
					player.look_at_point(f.global_position + Vector3.UP * 1.1)
					await shot("crowd_swing")
					break
		if int(t * 60.0) == 200:
			await _park(Vector3(0.0, PLAZA_Y + 0.05, 11.0))
			player.look_at_point(Vector3(0.0, 1.0, 0.0))
			await shot("crowd_fight_close")
		if int(t * 60.0) == 380:
			await _park(Vector3(-9.0, PLAZA_Y + 0.05, 9.0))
			player.look_at_point(Vector3(0.0, 0.9, 0.0))
			await shot("crowd_fight")
	await shot("crowd_after")

	note("    %d frames sampled, %d fighter-frames with a target" % [frames_n, engaged])
	note("    states seen: %s" % str(states))
	check("THE CROWD ACTUALLY ENGAGED — somebody had a target",
			engaged > frames_n, "%d fighter-frames of %d frames"
			% [engaged, frames_n * fighters.size()])
	check("NOT ONE FIGHTER EVER TARGETED ITS OWN SIDE", friendly_target == 0,
			"%d fighter-frames out of %d" % [friendly_target, frames_n * 6])
	check("...and not one ever landed a blow on its own side", friendly_hit == 0,
			"%d fighter-frames" % friendly_hit)

	var swings := 0
	var downs := 0
	var hurt_n := 0
	for f in fighters:
		if not is_instance_valid(f):
			continue
		swings += f.swings()
		downs += f.times_downed()
		if f.health < Civilian.MAX_HEALTH:
			hurt_n += 1
	note("    %d swings thrown, %d knockdowns, %d of 6 took damage"
			% [swings, downs, hurt_n])
	check("BLOWS WERE THROWN", swings > 0, "%d swings" % swings)
	check("...and people went down", downs > 0, "%d knockdowns" % downs)
	check("...and the damage landed on somebody", hurt_n > 0,
			"%d of 6 below full health" % hurt_n)
	check("...and a blow was caught on camera", caught_a_swing,
			"no fighter was mid-swing on any sampled frame after 3 s")

	# STATES: a fight is HUNT and STRIKE, not six people wandering.
	check("the crowd spent its time hunting and striking, not wandering",
			int(states.get("hunt", 0)) + int(states.get("strike", 0))
			> int(states.get("walk", 0)),
			"hunt %d + strike %d vs walk %d" % [int(states.get("hunt", 0)),
			int(states.get("strike", 0)), int(states.get("walk", 0))])

	# THE BYSTANDERS ARE NOT IN IT. They are `civil`, hostile to nobody in the
	# yard, so they should have no target and no damage at all.
	var civ_targets := 0
	var civ_hurt := 0
	for c in civs:
		if not is_instance_valid(c):
			continue
		if c.threat() != null:
			civ_targets += 1
		if c.health < Civilian.MAX_HEALTH:
			civ_hurt += 1
	check("the neutral bystanders never joined in", civ_targets == 0,
			"%d of %d had a target" % [civ_targets, civs.size()])
	note("    %d of %d bystanders were caught by a stray" % [civ_hurt, civs.size()])


# =====================================================================
#  C. line of sight
# =====================================================================
func _c_line_of_sight() -> void:
	note("--- C. NPCs do not see through the world ----------------------------")
	await _clear_npcs()
	await clear_props()
	await _park(Vector3(0.0, PLAZA_Y + 0.05, 30.0))

	# A WALL YOU COULD HAVE BUILT: six `prop_build_wall` panels off the
	# construction kit, three wide and two high, frozen so it stands on its own.
	# 6.0 m x 5.5 m, right across the sightline.
	var wall: Array[RigidBody3D] = []
	for i in 3:
		for j in 2:
			var w := await place_frozen("prop_build_wall",
					Vector3(-2.0 + 2.0 * float(i), PLAZA_Y + 1.375 + 2.75 * float(j), 0.0))
			if w != null:
				wall.append(w)
	check("a wall of six construction panels is standing", wall.size() == 6,
			"%d panels" % wall.size())

	var red := make_fighter(Vector3(0.0, PLAZA_Y, -6.0), Faction.RED,
			Fighter.BRAWLER, 180.0)
	var blue := make_fighter(Vector3(0.0, PLAZA_Y, 6.0), Faction.BLUE,
			Fighter.BRAWLER, 0.0)
	if red == null or blue == null:
		check("two fighters either side of the wall", false)
		return
	# Held on the spot: this is a sightline measurement, not a chase, and a
	# wander that strolls round the end of a 6 m wall would be measuring the
	# wander. `stand_still()` only holds a WALKING civilian — the moment either
	# of them acquires a target it charges regardless, which is exactly what the
	# second half of this section needs.
	red.stand_still(4.0)
	blue.stand_still(4.0)
	# Long enough for several perception passes (one every 9 physics frames) and
	# short enough that neither has walked round six metres of wall.
	await wait(0.9)
	var blocked_r := red.threat()
	var blocked_b := blue.threat()
	note("    with the wall up:  red sees %s, blue sees %s"
			% [_who(blocked_r), _who(blocked_b)])
	check("A WALL YOU BUILT BREAKS LINE OF SIGHT — red cannot see blue",
			blocked_r == null, "red's target: %s" % _who(blocked_r))
	check("...and blue cannot see red", blocked_b == null,
			"blue's target: %s" % _who(blocked_b))
	await shot("los_wall_up")

	# ...AND IT IS THE WALL AND NOT THE DISTANCE. Twelve metres apart is well
	# inside `Fighter.FIGHT_SIGHT` (30 m), which is what taking the wall away
	# proves in the same run rather than by argument.
	for w in wall:
		if is_instance_valid(w):
			w.queue_free()
	await frames(4)
	await wait(0.9)
	var seen_r := red.threat()
	var seen_b := blue.threat()
	note("    wall removed:      red sees %s, blue sees %s"
			% [_who(seen_r), _who(seen_b)])
	check("TAKE THE WALL AWAY AND THEY SEE EACH OTHER AT ONCE",
			seen_r == blue or seen_b == red,
			"red -> %s, blue -> %s" % [_who(seen_r), _who(seen_b)])
	check("...and what they see is the OTHER side",
			(seen_r == null or Faction.of(seen_r) != red.faction)
			and (seen_b == null or Faction.of(seen_b) != blue.faction))
	await shot("los_wall_gone")

	# THE DRONE ASKS THE SAME QUESTION. It always could see through nothing, and
	# this proves the shared helper did not lose that when it was generalised.
	await _clear_npcs()
	await clear_props()
	var wall2: Array[RigidBody3D] = []
	for i in 3:
		for j in 3:
			var w2 := await place_frozen("prop_build_wall",
					Vector3(-2.0 + 2.0 * float(i), PLAZA_Y + 1.375 + 2.75 * float(j), 0.0))
			if w2 != null:
				wall2.append(w2)
	await _park(Vector3(0.0, PLAZA_Y + 0.05, 5.0))
	var db := make_drone(Vector3(0.0, PLAZA_Y + 2.0, -5.0))
	var brain := Drone.brain_of(db)
	if brain != null:
		brain.home = Vector3(0.0, PLAZA_Y + 3.0, -5.0)
		brain.patrol_height = 2.4
		await wait(1.6)
		check("a drone cannot see the player through that wall either",
				not brain.sees_player(), "state %s, sees=%s"
				% [brain.state_name(), brain.sees_player()])
		for w in wall2:
			if is_instance_valid(w):
				w.queue_free()
		await frames(4)
		await wait(1.6)
		check("...and finds them the moment it comes down", brain.sees_player(),
				"state %s" % brain.state_name())
	await _clear_npcs()
	await clear_props()


func _who(n: Node) -> String:
	if n == null or not is_instance_valid(n):
		return "nobody"
	return "%s (%s)" % [n.name, Faction.display_name(Faction.of(n))]


# =====================================================================
#  D. friendly fire, and the grudge
# =====================================================================
func _d_friendly_fire() -> void:
	note("--- D. friendly fire never escalates --------------------------------")
	await _clear_npcs()
	await _park(Vector3(0.0, PLAZA_Y + 0.05, 40.0))
	var a := make_fighter(Vector3(-3.0, PLAZA_Y, 0.0), Faction.RED, Fighter.BRAWLER)
	var mate := make_fighter(Vector3(-5.0, PLAZA_Y, 0.0), Faction.RED, Fighter.BRAWLER)
	var foe := make_fighter(Vector3(8.0, PLAZA_Y, 0.0), Faction.BLUE, Fighter.BRAWLER)
	if a == null or mate == null or foe == null:
		check("three fighters for the friendly-fire test", false)
		return
	await wait(0.6)
	check("a red fighter's target is the BLUE one and not his mate",
			a.threat() == foe, "target: %s" % _who(a.threat()))

	# A BLOW FROM A FRIENDLY. Below `KNOCK_DAMAGE`, so it startles rather than
	# knocking him over and he is still standing to be asked afterwards.
	a.hurt(5.0, mate.global_position, mate)
	await frames(4)
	check("A BLOW FROM HIS OWN SIDE MAKES NO GRUDGE", a.grudge() == null,
			"grudge: %s" % _who(a.grudge()))
	check("...and he was hit (this is not a no-op)", a.health < Civilian.MAX_HEALTH,
			"health %.1f" % a.health)
	await wait(0.4)
	check("...and he is still after the blue one", a.threat() == foe,
			"target: %s" % _who(a.threat()))

	# A BLOW FROM SOMEBODY ON NO SIDE. That is the player, and it is the one
	# thing that turns a crew against them.
	#
	# THE BLUE ONE IS TAKEN OFF THE BOARD FIRST, and the reason is worth stating:
	# targeting is NEAREST-VISIBLE-ENEMY, so with a blue fighter charging in the
	# grudge test would be measuring which of two legitimate targets happened to
	# be closer. Found the hard way — the first run of this section read "target:
	# Blue Crew (the player is 6.6 m away, the blue one 0.6 m)", which is the
	# right answer to a question this section was not trying to ask.
	foe.queue_free()
	await frames(6)
	await _park(Vector3(-3.0, PLAZA_Y + 0.05, 4.0))
	await frames(3)
	check("the player is on nobody's side", Faction.of(player) == Faction.NEUTRAL,
			Faction.of(player))
	check("...and no crew is hostile to that side",
			not Faction.hostile(Faction.RED, Faction.of(player)))
	a.hurt(5.0, player.global_position, player)
	await frames(4)
	check("A BLOW FROM A NEUTRAL DOES MAKE A GRUDGE", a.grudge() == player,
			"grudge: %s" % _who(a.grudge()))
	await wait(0.8)
	check("...and the grudge becomes a target — the player, who is on no side",
			a.threat() == player, "target: %s (the player is %.1f m away)"
			% [_who(a.threat()), a.global_position.distance_to(player.global_position)])
	check("...while his own mate, standing just as close, is not",
			a.threat() != mate, "target: %s" % _who(a.threat()))
	note("    the grudge expires after %.0f s (Civilian.GRUDGE_TIME)"
			% Civilian.GRUDGE_TIME)
	await _clear_npcs()


# =====================================================================
#  E. the thrower
# =====================================================================
func _e_the_thrower() -> void:
	note("--- E. a thrower picks something up and lobs it ---------------------")
	await _clear_npcs()
	await clear_props()
	# SIDE ON TO THE THROW, at eight metres. The first frame this section took
	# was from 26 m down the plaza and the barrel in flight was four pixels.
	await _park(Vector3(-2.0, PLAZA_Y + 0.05, 9.0))
	player.look_at_point(Vector3(-1.0, 1.4, 0.0))

	var ammo := await place("prop_barrel_plastic", -6.0, 1.5)
	check("there is something loose to throw", ammo != null,
			"%.2f kg" % (ammo.mass if ammo != null else -1.0))
	var thrower := make_fighter(Vector3(-8.0, PLAZA_Y, 0.0), Faction.RED,
			Fighter.THROWER, 90.0)
	# THE TARGET IS A BLUE-FACTION CIVILIAN, not a brawler: a civilian on a crew
	# is hostile to the other crew and RUNS rather than charging, which keeps the
	# thrower at throwing range for the length of the test — and incidentally
	# proves that a faction is a property of a PERSON and not of the fighter
	# class.
	# SEVENTEEN METRES, and the distance is chosen rather than convenient: it is
	# inside `Fighter.FIGHT_SIGHT` (30 m) and inside `THROW_MAX` (20 m), but
	# OUTSIDE `Civilian.THREAT_SIGHT` (15 m) — so the thrower can see the target
	# and the target cannot see the thrower, and does not spend the test running.
	var mark := make_civ(Vector3(9.0, PLAZA_Y, 0.0), Faction.BLUE)
	if thrower == null or mark == null or ammo == null:
		check("a thrower, a target and a barrel", false)
		return

	var carried := false
	var lifted := 0.0
	var peak := 0.0
	var start := ammo.global_position
	var trace := PackedStringArray()
	var shot_raise := false
	var shot_fly := false
	var throw_t := -1.0
	var along_max := -1e9
	var bearing := mark.global_position - start
	bearing.y = 0.0
	var last_state := ""
	var t := 0.0
	while t < 11.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		if not is_instance_valid(thrower) or not is_instance_valid(ammo):
			break
		# A TRACE, so a failure names the frame it went wrong on rather than
		# leaving the next reader to guess. This section has already caught one
		# invisible bug (see `Civilian._ignores_impact`).
		var now_state := "%s carry=%s act=%s hp=%.0f" % [thrower.state_name(),
				thrower.carrying() != null, thrower.is_attacking(), thrower.health]
		if now_state != last_state and trace.size() < 24:
			trace.append("%5.2fs  %s" % [t, now_state])
			last_state = now_state
		# The two moments worth a photograph: the barrel over his head, and the
		# barrel in the air. Both triggered on the state itself, never on a
		# stopwatch — `RESUME.md` records four instruments in this project
		# reading a number after the thing they measure had stopped happening.
		if not shot_raise and thrower.carrying() != null \
				and ammo.global_position.y - start.y > 0.85:
			shot_raise = true
			player.look_at_point(thrower.hold_point())
			await shot("thrower_raise")
		if shot_raise and not shot_fly and thrower.throws() > 0 and t > 0.0:
			shot_fly = true
			await wait(0.30)
			player.look_at_point(ammo.global_position)
			await shot("thrower_release")
		if thrower.carrying() != null:
			carried = true
			lifted = maxf(lifted, ammo.global_position.y - start.y)
		peak = maxf(peak, ammo.linear_velocity.length())
		var went_now := ammo.global_position - start
		went_now.y = 0.0
		if bearing.length() > 0.1:
			along_max = maxf(along_max, went_now.dot(bearing.normalized()))
		# LET THE THROW FINISH ITS FLIGHT. The first version broke the loop the
		# moment the barrel was 4 m from where it started, which is about a
		# twentieth of a second after it leaves his hands — so "how far did it
		# go toward the target" was measured on a barrel that had not gone
		# anywhere yet (3.39 m of a 15.1 m bearing, on a throw that was fine).
		if thrower.throws() > 0 and throw_t < 0.0:
			throw_t = t
		if throw_t >= 0.0 and t > throw_t + 1.8:
			break
	await shot("thrower")
	for line in trace:
		note("      " + String(line))

	note("    carried=%s lifted %.2f m, peak speed %.2f m/s, %d throws, travelled %.2f m"
			% [carried, lifted, peak, thrower.throws(),
			ammo.global_position.distance_to(start)])
	check("THE THROWER PICKED THE BARREL UP OFF THE GROUND", carried and lifted > 0.4,
			"carried=%s, lifted %.2f m" % [carried, lifted])
	check("...AND THREW IT", thrower.throws() > 0, "%d throws" % thrower.throws())
	# MEASURED BY THE NPC ITSELF, ON THE FRAME THE LOAD LEFT. Read from outside,
	# this section's own screenshot `await`s put the sample eleven metres and
	# several frames late — see `Fighter._last_throw`.
	var lt := thrower.last_throw()
	note("    at the instant it left: %.2f m off the ground, %.2f m from his hands,"
			% [float(lt.get("lift", -1.0)), float(lt.get("gap", -1.0))]
			+ " %.1f m/s, %.0f kg·m/s"
			% [float(lt.get("speed", 0.0)), float(lt.get("momentum", 0.0))])
	check("...AND IT WAS IN HIS HANDS WHEN IT LEFT, not on the ground",
			float(lt.get("lift", -1.0)) > 0.9 and float(lt.get("gap", 99.0)) < 0.6,
			"%.2f m of lift, %.2f m from the hold point"
			% [float(lt.get("lift", -1.0)), float(lt.get("gap", -1.0))])
	check("...and it was aimed at the person it is against",
			lt.get("target", null) == mark,
			"aimed at %s" % _who(lt.get("target", null) as Node))
	check("...and it left at a speed that means something",
			peak > Fighter.THROW_SPEED * 0.5, "%.2f m/s peak" % peak)
	# THE FURTHEST THE BARREL EVER GOT along the bearing to the target, sampled
	# every frame — not where it happened to be when the loop ended, which after
	# a bounce is a number about the bounce.
	check("...IN THE DIRECTION OF SOMEBODY IT IS AGAINST", along_max > 6.0,
			"it reached %.2f m along the %.1f m bearing to the target"
			% [along_max, bearing.length()])
	check("...and the momentum it carried is the game's own reading",
			Civilian.damage_from_momentum(ammo.mass * peak) > 0.0,
			"%.1f kg·m/s -> %.1f damage" % [ammo.mass * peak,
			Civilian.damage_from_momentum(ammo.mass * peak)])

	# A thrower with nothing to pick up is not a broken NPC — it charges.
	await _clear_npcs()
	await clear_props()
	var bare := make_fighter(Vector3(-8.0, PLAZA_Y, 0.0), Faction.RED,
			Fighter.THROWER, 90.0)
	var foe2 := make_fighter(Vector3(6.0, PLAZA_Y, 0.0), Faction.BLUE,
			Fighter.BRAWLER, -90.0)
	if bare != null and foe2 != null:
		var d0 := bare.global_position.distance_to(foe2.global_position)
		await wait(3.0)
		var d1 := bare.global_position.distance_to(foe2.global_position)
		check("a thrower with an empty yard closes in instead of standing still",
				d1 < d0 - 1.0, "%.2f m -> %.2f m" % [d0, d1])
	await _clear_npcs()
	await clear_props()


# =====================================================================
#  F. first class in the sandbox
# =====================================================================
func _f_first_class() -> void:
	note("--- F. it is a first-class object in the sandbox --------------------")
	await _clear_npcs()
	await clear_props()
	Sandbox._undo.clear()

	# --- the Grip Beam takes it limb by limb --------------------------------
	var f := make_fighter(Vector3(0.0, PLAZA_Y, 0.0), Faction.RED, Fighter.BRAWLER)
	if f == null:
		check("a fighter to grab", false)
		return
	f.stand_still(6.0)
	await wait(0.4)
	var arm := f.limb("lower_arm_r")
	var got := false
	for i in 10:
		var a := TAU * float(i) / 10.0
		await stand(Vector3(f.global_position.x + cos(a) * 2.3, PLAZA_Y + 0.05,
				f.global_position.z + sin(a) * 2.3), arm.global_position)
		await frames(2)
		var hit := mount.aim(3.5)
		if Ragdoll.of_limb(hit.get("collider") as Node) == f:
			got = true
			break
	check("the crosshair can be put on one of its limbs", got)
	if got:
		await mouse_button(MOUSE_BUTTON_LEFT, true)
		await frames(6)
		var held := beam.held_body()
		check("THE GRIP BEAM GRABS A FIGHTER LIMB BY LIMB",
				held != null and Ragdoll.of_limb(held) == f,
				"held: %s" % ("nothing" if held == null else held.name))
		check("...and being grabbed makes it go limp, like any person",
				f.is_limp(), "state %s" % f.state_name())
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await frames(6)

	# --- freezing a limb ----------------------------------------------------
	await rest_a_moment(f)
	f.freeze_limb("torso", true)
	await frames(4)
	var anchor: Vector3 = f.limb("torso").global_position
	await wait(0.8)
	var moved := anchor.distance_to(f.limb("torso").global_position)
	check("A FROZEN LIMB IS ANCHORED", f.frozen_limbs().has("torso") and moved < 0.01,
			"frozen: %s, moved %.5f m" % [str(f.frozen_limbs()), moved])
	f.freeze_limb("torso", false)
	await frames(4)

	# --- undo ---------------------------------------------------------------
	await _clear_npcs()
	Sandbox._undo.clear()
	var u := make_fighter(Vector3(2.0, PLAZA_Y, 2.0), Faction.BLUE, Fighter.THROWER)
	await frames(6)
	check("spawning a fighter is on the undo stack", Sandbox.undo_depth() >= 1,
			"stack: %s" % [Sandbox.undo_labels()])
	Sandbox.undo()
	await frames(10)
	check("ONE PRESS OF Z TAKES IT AWAY",
			_tree.get_nodes_in_group(Fighter.FIGHTER_GROUP).is_empty(),
			"%d left" % _tree.get_nodes_in_group(Fighter.FIGHTER_GROUP).size())
	fighters.clear()

	# --- cleanup ------------------------------------------------------------
	make_fighter(Vector3(2.0, PLAZA_Y, 2.0), Faction.RED, Fighter.BRAWLER)
	make_fighter(Vector3(4.0, PLAZA_Y, 2.0), Faction.BLUE, Fighter.BRAWLER)
	await frames(6)
	Sandbox.cleanup()
	await frames(10)
	check("CLEANUP CLEARS THEM TOO",
			_tree.get_nodes_in_group(Fighter.FIGHTER_GROUP).is_empty(),
			"%d left" % _tree.get_nodes_in_group(Fighter.FIGHTER_GROUP).size())
	fighters.clear()
	Sandbox._undo.clear()

	# --- save / load --------------------------------------------------------
	var a := make_fighter(Vector3(-2.0, PLAZA_Y, -2.0), Faction.RED, Fighter.BRAWLER)
	var b := make_fighter(Vector3(2.0, PLAZA_Y, -2.0), Faction.BLUE, Fighter.THROWER)
	var c := make_civ(Vector3(0.0, PLAZA_Y, -5.0))
	await wait(0.6)
	if a != null:
		a.health = 61.0
	check("the slot saves with the crowd in it", Sandbox.save_slot(SLOT))
	Sandbox.cleanup()
	await frames(10)
	fighters.clear()
	civs.clear()
	check("the slot loads", Sandbox.load_slot(SLOT))
	await frames(12)
	var back: Array = _tree.get_nodes_in_group(Fighter.FIGHTER_GROUP)
	var back_civ: Array = _tree.get_nodes_in_group(Civilian.CIVILIAN_GROUP)
	check("BOTH FIGHTERS CAME BACK AS FIGHTERS", back.size() == 2,
			"%d back" % back.size())
	check("...and the bystander came back as a civilian", back_civ.size() == 1,
			"%d back" % back_civ.size())
	var seen := {}
	var healths := {}
	for n in back:
		var ff := n as Fighter
		if ff == null:
			continue
		seen["%s/%s" % [ff.faction, ff.role()]] = true
		healths[ff.faction] = ff.health
	note("    reloaded: %s" % str(seen.keys()))
	check("...WEARING THE SAME SIDE AND DOING THE SAME JOB",
			seen.has("%s/%s" % [Faction.RED, Fighter.BRAWLER])
			and seen.has("%s/%s" % [Faction.BLUE, Fighter.THROWER]),
			str(seen.keys()))
	check("...and carrying their health across",
			absf(float(healths.get(Faction.RED, 0.0)) - 61.0) < 0.5,
			"red came back on %.1f" % float(healths.get(Faction.RED, -1.0)))
	# ...AND THE SHIRT IS BACK ON. A restored fighter whose faction survived the
	# slot but whose outfit did not would be a side you cannot see (§2.6).
	var painted := true
	for n in back:
		var ff2 := n as Fighter
		if ff2 == null or ff2.mesh_instance == null:
			continue
		var any := false
		for i in ff2.mesh_instance.mesh.get_surface_count():
			var ov := ff2.mesh_instance.get_surface_override_material(i)
			var std := ov as StandardMaterial3D
			if std != null and std.albedo_color.is_equal_approx(
					Faction.colour(ff2.faction)):
				any = true
		if not any:
			painted = false
	check("...and wearing their colours, not just carrying the id", painted)
	Sandbox.cleanup()
	await frames(8)
	fighters.clear()
	civs.clear()
	Sandbox._undo.clear()


func rest_a_moment(rag: Ragdoll) -> void:
	var t := 0.0
	while t < 4.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		if rag.max_speed() < 0.4:
			return


# =====================================================================
#  G. you can see whose side somebody is on
# =====================================================================
func _g_you_can_see_the_sides() -> void:
	note("--- G. the sides are readable from a captured frame ------------------")
	await _clear_npcs()
	await clear_props()
	# THE TOOL BELT IS OUT OF THE FRAME for this measurement, exactly as
	# `palette_audit` and `shadow_contact` take it out: the viewmodel and the
	# crosshair are held in front of the lens and are not the Yard.
	GripBeam.set_viewmodels_visible(_tree, false)

	var red := make_fighter(Vector3(-1.4, PLAZA_Y, 0.0), Faction.RED,
			Fighter.BRAWLER, 180.0)
	var blue := make_fighter(Vector3(1.4, PLAZA_Y, 0.0), Faction.BLUE,
			Fighter.BRAWLER, 180.0)
	var grey := make_civ(Vector3(4.2, PLAZA_Y, 0.0))
	if red == null or blue == null or grey == null:
		check("a red, a blue and a bystander to photograph", false)
		GripBeam.set_viewmodels_visible(_tree, true)
		return
	# THE AI IS SWITCHED OFF FOR THE PHOTOGRAPH, and it has to be: a red and a
	# blue fighter 2.8 m apart are hostile by construction and would spend this
	# section knocking each other over, which is a fine thing for section B to
	# measure and a useless thing to point a colorimeter at. `_build()` has
	# already applied the idle pose and the outfit, so what is frozen here is a
	# man standing still in his own clothes.
	await frames(6)
	for who in [red, blue, grey]:
		(who as Node).set_physics_process(false)
	await _park(Vector3(1.4, PLAZA_Y + 0.05, 6.6))
	await frames(3)
	player.look_at_point(Vector3(1.4, 1.25, 0.0))
	await frames(6)

	var img := await grab_frame()
	var cr := _chest_colour(red, img)
	var cb := _chest_colour(blue, img)
	var cg := _chest_colour(grey, img)
	await shot("sides")
	note("    red crew chest  rgb(%.3f, %.3f, %.3f)" % [cr.r, cr.g, cr.b])
	note("    blue crew chest rgb(%.3f, %.3f, %.3f)" % [cb.r, cb.g, cb.b])
	note("    bystander chest rgb(%.3f, %.3f, %.3f)" % [cg.r, cg.g, cg.b])
	check("all three chests were actually sampled",
			cr.a >= 0.0 and cb.a >= 0.0 and cg.a >= 0.0)
	check("THE RED CREW READS RED ON THE SCREEN", cr.r - cr.b > 0.08,
			"r - b = %.3f" % (cr.r - cr.b))
	check("THE BLUE CREW READS BLUE ON THE SCREEN", cb.b - cb.r > 0.08,
			"b - r = %.3f" % (cb.b - cb.r))
	var gap := (cr.r - cr.b) - (cb.r - cb.b)
	check("...AND THE TWO ARE UNMISTAKABLE SIDE BY SIDE, WITH NO LEGEND",
			gap > 0.25, "the two chests are %.3f apart on the red-blue axis" % gap)
	# The bystander must not be mistakable for either crew: a muted workwear
	# tone has to sit clearly INSIDE the gap the two saturated ones open.
	var k_grey := cg.r - cg.b
	check("...and a neutral bystander is neither", absf(k_grey - (cr.r - cr.b)) > 0.10
			and absf(k_grey - (cb.r - cb.b)) > 0.10,
			"bystander %.3f, red %.3f, blue %.3f"
			% [k_grey, cr.r - cr.b, cb.r - cb.b])
	# Hard rule 4 on the frame the crews are in.
	check("no pure white anywhere in that frame", white_pixels(img) == 0,
			"%d pure-white px" % white_pixels(img))
	GripBeam.set_viewmodels_visible(_tree, true)
	await _clear_npcs()


# =====================================================================
#  H. the budget, with a real battle running
# =====================================================================
func _h_the_budget() -> void:
	note("--- H. §9's frame budget with a crowd fight in it --------------------")
	await _clear_npcs()
	await clear_props()
	await _park(Vector3(0.0, PLAZA_Y + 0.05, 26.0))
	player.look_at_point(Vector3(0.0, 1.2, 0.0))
	var empty := await _frame_ms(90)
	note("    empty yard ............................ %6.2f ms  (%4.1f fps)"
			% [empty.x, 1000.0 / empty.x])

	# EIGHT CIVILIANS, which is the figure `npc_civilian`'s own budget section
	# reports, so the two tables can be laid beside each other.
	for i in 8:
		var a := TAU * float(i) / 8.0
		make_civ(Vector3(cos(a) * 9.0, PLAZA_Y, sin(a) * 9.0))
	await frames(40)
	var eight := await _frame_ms(90)
	note("    8 wandering civilians ................. %6.2f ms  (%4.1f fps)"
			% [eight.x, 1000.0 / eight.x])
	await _clear_npcs()

	# ...AND THEN A REAL FIGHT: four a side (`Npcs.MAX_FIGHTERS`), half of them
	# throwers, with twenty crates on the plaza for them to pick up and two
	# drones over the top hunting everybody. That is the worst case this wave
	# can produce.
	for i in 20:
		var a2 := TAU * float(i) / 20.0
		Props.spawn("prop_crate_wood_small", Transform3D(Basis(),
				Vector3(cos(a2) * 6.0, PLAZA_Y + 0.4, sin(a2) * 6.0)))
	for i in 4:
		make_fighter(Vector3(-9.0, PLAZA_Y, -4.5 + 3.0 * float(i)), Faction.RED,
				Fighter.BRAWLER if i < 2 else Fighter.THROWER, 90.0)
		make_fighter(Vector3(9.0, PLAZA_Y, -4.5 + 3.0 * float(i)), Faction.BLUE,
				Fighter.BRAWLER if i < 2 else Fighter.THROWER, -90.0)
	make_drone(Vector3(-4.0, PLAZA_Y + 3.0, 6.0))
	make_drone(Vector3(4.0, PLAZA_Y + 3.0, -6.0))
	await frames(40)
	check("the yard takes a full crew on each side", fighters.size() == 8,
			"%d fighters (cap %d)" % [fighters.size(), Npcs.MAX_FIGHTERS])
	var extra := Fighter.make(Transform3D(Basis(), Vector3(0.0, PLAZA_Y, 0.0)),
			Faction.RED, Fighter.BRAWLER)
	check("...and refuses one over the cap", extra == null,
			"cap %d" % Npcs.MAX_FIGHTERS)

	var battle := await _frame_ms(120)
	await shot("battle")
	note("    8 fighters + 2 drones + 20 crates ..... %6.2f ms  (%4.1f fps, worst %.2f)"
			% [battle.x, 1000.0 / battle.x, battle.y])
	note("    => the fight costs %.2f ms over an empty yard, and %.2f ms over"
			% [battle.x - empty.x, battle.x - eight.x]
			+ " the eight civilians `npc_civilian` measures")

	# WHERE THE TIME GOES, measured rather than guessed — the same instrument
	# `npc_civilian` uses, and a fighter IS a civilian so it counts them all.
	Civilian.prof_reset()
	Civilian.profile = true
	await _frame_ms(60)
	Civilian.profile = false
	note("    script, per person per frame: %s" % Civilian.prof_text())

	var alive := 0
	var finite := true
	for f in fighters:
		if not is_instance_valid(f):
			continue
		alive += 1
		if not f.all_finite():
			finite = false
	check("every rig in the battle is still finite", finite, "%d alive" % alive)
	check("A REAL CROWD FIGHT STAYS INSIDE §9'S FRAME BUDGET", battle.x <= 17.5,
			"%.2f ms with 8 fighters (88 jointed bodies), 2 drones and 20 crates; "
			% battle.x + "empty yard %.2f ms" % empty.x)
	await _clear_npcs()
	await clear_props()


# =====================================================================
#  I. the cockpit: sit down and the tool is stowed
# =====================================================================
func _i_the_cockpit() -> void:
	note("--- I. the driving HUD ----------------------------------------------")
	await _clear_npcs()
	await clear_props()
	await _park(Vector3(0.0, PLAZA_Y + 0.05, 6.0))
	var b := await spawn_buggy(0.0, 0.0, 0.0)
	if b == null:
		check("a buggy to drive", false)
		return
	await wait(0.6)

	# The state BEFORE, so the restore can be checked against something real.
	var beam_before := beam.rig.visible
	var hud := mount.hud()
	var hud_before := hud.visible
	check("the Grip Beam is in your hands while you are on your feet", beam_before)
	check("...and §8's tool panel is up", hud_before)

	var got_in := await get_in(b)
	check("you can get into the buggy", got_in)
	if not got_in:
		return
	await frames(10)
	var vh := VehicleHud.find(_tree)
	check("THE COCKPIT HUD EXISTS THE MOMENT YOU SIT DOWN", vh != null)
	if vh == null:
		await get_out()
		return
	check("...and it knows it is active", vh.is_active())

	# 1. THE TOOL IS OUT OF THE WAY.
	check("THE GRIP BEAM IS NOT IN THE DRIVER'S HANDS", not beam.rig.visible,
			"rig.visible=%s" % beam.rig.visible)
	check("...nor is the Multi-Tool's device", not device.device_visible())
	check("...and the tool panel and its crate hint are gone", not hud.visible,
			"'%s' / '%s'" % [hud.shown_name(), hud.shown_hint()])
	check("...which is a stow and not a delete", vh.is_stowed())

	# 2. THE HUD SAYS WHAT THE CONTROLS DO NOW.
	var seat_now := seat()
	check("the seat is a driving seat", seat_now != null and not seat_now.is_aircraft(),
			"aircraft=%s" % (seat_now.is_aircraft() if seat_now != null else "?"))
	note("    title: %s" % vh.shown_title())
	note("    rows:  %s" % vh.shown_text())
	note("    line:  %s" % vh.shown_line())
	check("IT SAYS DRIVING", vh.shown_title() == "DRIVING", vh.shown_title())
	var text := vh.shown_text()
	check("...and there is no crate hint anywhere in it",
			not text.to_lower().contains("grab") and not text.to_lower().contains("kg"),
			text)
	# A CONTROL THAT DOES NOTHING MUST NOT BE OFFERED. A seated driver's number
	# keys cannot move a wheel — `_physics_process()` writes `set_pilot()` to
	# every wheel every frame and `WheelLink.commanded()` prefers it — so a
	# buggy, whose only bound parts are its four wheels, gets no number-key row
	# at all. (The bindings panel top left still shows them, correctly: it is
	# describing the machine, not the seat.)
	check("IT DOES NOT OFFER YOU THE NUMBER KEYS FOR THE WHEELS THE SEAT DRIVES",
			not text.to_lower().contains("wheel"), text)
	check("...and the bindings panel still reports them, because that panel is"
			+ " about the machine", not bus().slot_map().is_empty(),
			"%d slots on the bus" % bus().slot_map().size())

	# THE COLUMNS DO NOT OVERLAP. Found by reading the first cockpit frame this
	# wave captured, in which "E / Space / Esc" ran straight through "Get out".
	var col := vh.key_column()
	check("the key column is wide enough for the longest key it draws",
			col.y > col.x, "widest key %.1f px, column %.1f px" % [col.x, col.y])

	# 3. EVERY KEY IT NAMES IS THE LIVE INPUT MAP'S, not a literal. Asserted by
	#    reading the SAME source the panel read — if somebody rebinds forward,
	#    both move together and this check still passes, which is the point.
	var fwd := KeyNames.first_key_for("move_forward")
	var back := KeyNames.first_key_for("move_back")
	var right := KeyNames.first_key_for("move_right")
	note("    live input map: forward=%s back=%s right=%s" % [fwd, back, right])
	check("the forward key it names is the one bound to move_forward",
			_row_key_for(vh, "drive forward") == fwd,
			"panel says '%s', InputMap says '%s'"
			% [_row_key_for(vh, "drive forward"), fwd])
	check("the brake key it names is the one bound to move_back",
			_row_key_for(vh, "brake") == back,
			"panel says '%s', InputMap says '%s'" % [_row_key_for(vh, "brake"), back])

	# 4. THE WAY OUT IS THE KEY HANDLER'S OWN LIST.
	var exits := PackedStringArray()
	for k in EntityInteract.EXIT_KEYS:
		exits.append(KeyNames.code_name(int(k)))
	check("IT TELLS YOU HOW TO GET OUT, off the handler's own key list",
			_row_key_for(vh, "get out") == " / ".join(exits),
			"panel says '%s', handler accepts '%s'"
			% [_row_key_for(vh, "get out"), " / ".join(exits)])

	# 5. THE STEER ROW IS LIVE STATE. Stopped, A/D pivot; rolling, they curve —
	#    and `SeatDrive.pivoting()` is the branch the machine itself takes.
	await frames(6)
	var stopped_text := vh.shown_text().to_lower()
	check("stopped, it says the machine PIVOTS on the spot",
			stopped_text.contains("pivot") and seat_now.pivoting(),
			"pivoting=%s, rows: %s" % [seat_now.pivoting(), vh.shown_text()])
	await shot("cockpit_drive_stopped")
	var run_res := await drive(b, [KEY_W], 2.2)
	await frames(4)
	var moving_text := vh.shown_text().to_lower()
	note("    after %.2f m of driving: %s" % [float(run_res.get("dist", 0.0)),
			vh.shown_text()])
	note("    instrument line: %s" % vh.shown_line())
	check("...and once it is rolling the SAME row says steer",
			moving_text.contains("steer") and not moving_text.contains("pivot"),
			"rows: %s" % vh.shown_text())
	check("...which is the branch the machine is taking, not a guess",
			not seat_now.pivoting())
	await shot("cockpit_drive_moving")

	# 6. THE PANEL IS ON THE SCREEN, in §8's corner. The bug this wave was asked
	#    to verify is exactly a Control drawn off the edge, so the rect is
	#    asserted rather than assumed.
	var vp := _tree.root.get_visible_rect().size
	var pr := vh.panel_rect()
	check("the cockpit panel is inside the frame",
			pr.size.x > 0.0 and pr.position.x >= 0.0 and pr.position.y >= 0.0
			and pr.end.x <= vp.x + 0.5 and pr.end.y <= vp.y + 0.5,
			"rect %s in a %s viewport" % [pr, vp])
	check("...in §8's bottom-right corner",
			pr.get_center().x > vp.x * 0.5 and pr.get_center().y > vp.y * 0.5,
			"centre %s" % pr.get_center())

	# 7. THE INTERACT PROMPT, which the flight wave reported off the left edge.
	var ei := interact()
	check("the interact prompt is up while you are seated",
			ei != null and ei.prompt_text() != "",
			"'%s'" % (ei.prompt_text() if ei != null else "-"))
	var er := ei.prompt_rect()
	check("THE '[E] GET OUT' PROMPT IS NOT OFF THE LEFT EDGE ANY MORE",
			er.position.x > 0.0 and er.end.x < vp.x,
			"rect %s in a %s viewport" % [er, vp])
	check("...and it is centred under the crosshair",
			absf(er.get_center().x - vp.x * 0.5) < 2.0,
			"centre x %.1f, want %.1f" % [er.get_center().x, vp.x * 0.5])
	check("...because the Control has the viewport's size",
			ei.size.is_equal_approx(vp), "size %s, viewport %s" % [ei.size, vp])

	# 8. AND STANDING UP PUTS EVERYTHING BACK.
	await get_out()
	await frames(14)
	check("GETTING OUT PUTS THE TOOL BACK IN YOUR HANDS", beam.rig.visible)
	check("...and §8's tool panel with it", hud.visible)
	check("...and the cockpit HUD stands down", not vh.is_active()
			and vh.shown_title() == "", "title '%s'" % vh.shown_title())
	await shot("cockpit_out")


## The key column of the first row whose words contain `needle`.
func _row_key_for(vh: VehicleHud, needle: String) -> String:
	for r in vh.shown_rows():
		var d: Dictionary = r
		if String(d.get("text", "")).to_lower().contains(needle.to_lower()):
			return String(d.get("keys", ""))
	return ""


# =====================================================================
#  J. the same seat, with a wing on it
# =====================================================================
func _j_flying_and_the_prompt() -> void:
	note("--- J. the flying HUD -----------------------------------------------")
	# A FRESH MACHINE, not the one section I drove eleven metres. `park()` places
	# a chassis ORIGIN, and a buggy whose origin is put on the plaza is a buggy
	# half-buried in it — which is why the first run of this section could not
	# find a viewpoint that put the crosshair on it. `spawn_buggy()` knows the
	# ride height; re-spawning is two lines and reproduces section I's own
	# known-good setup exactly.
	if buggy != null and is_instance_valid(buggy):
		for x in machine(buggy):
			if is_instance_valid(x):
				(x as Node).queue_free()
		await frames(6)
	var b := await spawn_buggy(0.0, 0.0, 0.0)
	if b == null:
		check("a machine to put a wing on", false)
		return
	await wait(0.5)

	# A MACHINE WITH WINGS IS AN AIRCRAFT — `SeatDrive`'s own rule, and the whole
	# point of testing it this way is that the HUD's branch is the SEAT's branch.
	# One panel is enough to make that true; this section is about what the
	# cockpit SAYS, and `contraption_plane` is where an aeroplane is flown.
	# GET IN FIRST, AND BOLT THE WING ON WHILE SOMEBODY IS SITTING THERE.
	#
	# That order is not convenience, it is a better test: `SeatDrive` re-derives
	# its wings every `RESCAN` seconds while you are seated, so a machine that
	# grows a wing under the driver has to become an aircraft under the driver —
	# and the HUD, which reads `is_aircraft()` and remembers nothing, has to
	# follow it. (It also keeps a 3.2 m panel out of the way of the ray
	# `walk_to()` has to land on the seat, which is what failed the first time
	# this section was run.)
	var got_in := await get_in(b)
	check("you can get into the machine", got_in)
	if not got_in:
		return
	await frames(10)
	var vh := VehicleHud.find(_tree)
	var s := seat()
	check("it is a DRIVING seat before the wing goes on",
			vh.shown_title() == "DRIVING" and s != null and not s.is_aircraft(),
			"'%s', %d wings" % [vh.shown_title(),
			(s.wings().size() if s != null else -1)])

	var wing := ToolEntity.spawn("tool_wing", Transform3D(Basis(),
			b.global_position + b.global_basis.y * 1.15 - b.global_basis.z * 1.1),
			world.get_node_or_null("PropRoot"))
	check("a wing panel to bolt on", wing != null)
	if wing == null:
		await get_out()
		return
	var link := WingLink.mount(wing, b, world, 5.0, 1.0, WingLink.CH_PITCH, 0, 0,
			-b.global_basis.z)
	check("the wing is bolted to the machine", link != null)
	# `SeatDrive.RESCAN` is 0.4 s; give it two passes and a frame to draw.
	await wait(1.0)
	await frames(4)
	check("THE MACHINE BECAME AN AIRCRAFT UNDER THE DRIVER",
			s != null and s.is_aircraft(),
			"%d wings" % (s.wings().size() if s != null else -1))
	note("    title: %s" % vh.shown_title())
	note("    rows:  %s" % vh.shown_text())
	note("    line:  %s" % vh.shown_line())
	check("THE HUD SWITCHED TO A FLYING CONTEXT ON ITS OWN",
			vh.shown_title() == "FLYING", vh.shown_title())

	# THE STICK, AND THE ONE THING EVERY PILOT GETS WRONG. The flight wave's
	# scheme is "S nose up, W nose down"; what is asserted is that the panel's
	# nose-up key is the key bound to the action `SeatDrive.FLY_SCHEME` names as
	# the positive pitch input — i.e. the panel is read out of the table `_fly()`
	# executes, and cannot say one thing while the aeroplane does another.
	var up_action := String(SeatDrive.FLY_SCHEME[0]["pos"])
	var down_action := String(SeatDrive.FLY_SCHEME[0]["neg"])
	check("the scheme's positive pitch input is the BACK key (a stick)",
			up_action == "move_back", up_action)
	check("NOSE UP IS THE KEY BOUND TO %s" % up_action,
			_row_key_for(vh, "nose up") == KeyNames.first_key_for(up_action),
			"panel '%s', InputMap '%s'" % [_row_key_for(vh, "nose up"),
			KeyNames.first_key_for(up_action)])
	check("...and nose down is the key bound to %s" % down_action,
			_row_key_for(vh, "nose down") == KeyNames.first_key_for(down_action),
			"panel '%s', InputMap '%s'" % [_row_key_for(vh, "nose down"),
			KeyNames.first_key_for(down_action)])
	check("...and A/D are named as roll AND rudder together",
			vh.shown_text().to_lower().contains("roll and rudder"),
			vh.shown_text())
	check("the flying panel does not offer you a steering wheel",
			not vh.shown_text().to_lower().contains("steer right"),
			vh.shown_text())
	check("...and the tool is still stowed in the cockpit", not beam.rig.visible
			and vh.is_stowed())
	check("the instrument line reads airspeed, climb and height",
			vh.shown_line().contains("m/s") and vh.shown_line().contains("climb"),
			vh.shown_line())
	await shot("cockpit_fly")

	# THE NUMBER-KEY ROW IS THE LIVE BUS. Bolting a thruster on and binding it
	# to a slot has to make the row appear, and it has to name what is on it.
	var before_text := vh.shown_text()
	var before_rows := vh.shown_rows().size()
	var had_thruster := before_text.to_lower().contains("thruster")
	var jet := ToolEntity.spawn("tool_thruster", Transform3D(Basis(),
			b.global_position + Vector3(0.0, 1.4, 0.6)),
			world.get_node_or_null("PropRoot"))
	var tl: ThrusterLink = null
	if jet != null:
		tl = ThrusterLink.mount(jet, b, world, 1, ThrusterLink.POWER_DEFAULT)
	await frames(12)
	if tl != null:
		note("    with a thruster on key 1: %s" % vh.shown_text())
		# THE ROW WAS ALREADY THERE, because four `WheelLink`s are on the number
		# keys the moment you spawn a buggy — which is itself the point: the row
		# is read out of the live bus rather than from a list of what a wave
		# thought a machine might carry. What has to change is its CONTENTS.
		check("BOLTING A THRUSTER ON ADDS THE NUMBER-KEY ROW, off the live bus",
				vh.shown_text() != before_text
				and vh.shown_rows().size() == before_rows + 1,
				"%d rows -> %d\n    before: %s\n    after:  %s"
				% [before_rows, vh.shown_rows().size(), before_text,
				vh.shown_text()])
		check("...and it names what is actually on the key, in the bindings"
				+ " panel's own words",
				vh.shown_text().to_lower().contains("thruster")
				and not had_thruster, vh.shown_text())
		check("...and STILL does not offer the wheels, which the stick owns",
				not vh.shown_text().to_lower().contains("wheel"), vh.shown_text())
	await get_out()
	await frames(12)
	check("you can get out of the aeroplane and the tool comes back",
			beam.rig.visible)
	# ...AND THE PROMPT A PLAYER STANDING BESIDE IT READS. `SeatDrive.prompt()`
	# walks the same weld graph the HUD's branch came from, so a machine the HUD
	# called FLYING must offer FLY and not DRIVE.
	check("THE PROMPT ON IT NOW READS FLY AND NOT DRIVE",
			s != null and s.prompt() == "FLY",
			"prompt '%s'" % (s.prompt() if s != null else "-"))
	Sandbox.cleanup()
	await frames(10)
