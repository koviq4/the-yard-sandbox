extends ToolScenario

## THE IGNITE TOOL — a prop on fire.
##
##   A. one click lights it, RMB puts it out, and the hint says what will burn
##   B. IT BURNS OUT ON A TIMER, and §5's materials decide how long
##   C. IT SPREADS, and only to what will take it
##   D. IT HURTS PEOPLE THROUGH THE GAME'S ONE DAMAGE CURVE — asserted against
##      `Civilian.damage_from_momentum()` computed independently, and against
##      `Fighter.PUNCH_MOMENTUM`, so a rebalance of the punch re-checks the fire
##   E. IT POPS AN EXPLOSIVE BARREL, through the barrel's own fuse and therefore
##      through `DynamiteLink.explode()` — there is no second explosion here
##   F. §2 hard rule 4 on a real burning frame, two metres away
##   G. the flames render and die with the fire, in pixels
##   H. fling with the beam, delete, undo, cleanup, save and load

const SLOT := "tool_ignite_test"
const CEIL := Vector3i(242, 243, 240)

var crate: RigidBody3D
var link: FireLink


func run() -> void:
	await boot()
	await a_light_one()
	await g_it_renders()
	await f_hard_rule_four()
	await b_it_burns_out()
	await c_it_spreads()
	await d_it_hurts()
	await e_it_pops_a_barrel()
	await h_lifecycle()
	note("tool_ignite complete")


func _fires() -> Array:
	return links_of(FireLink.KIND)


func _first() -> FireLink:
	var all := _fires()
	return all[0] as FireLink if not all.is_empty() else null


func _put_them_all_out() -> void:
	for f in _fires():
		(f as FireLink).extinguish()
	await frames(6)


# =====================================================================
#  A. one click
# =====================================================================
func a_light_one() -> void:
	note("--- A. one click sets it alight -------------------------------------")
	check("A Ignite is on the belt", await pick_tool("Ignite"),
			"belt: %s" % [tool_names()])
	var t := mount.active() as IgniteTool
	if not check("A ...and it is an IgniteTool", t != null):
		return
	crate = await place("prop_crate_wood", 0.0, 0.0)
	if not check("A a crate", crate != null):
		return
	var found := await aim_from_ring(crate, 3.4)
	check("A the crosshair is on the crate", found)
	await frames(2)
	check("A the ghost shows what the click will take (hard rule 6)",
			mount.ghost_visible())
	note("    hint on a WOODEN crate:   %s" % t.tool_hint())
	var zaps_before := zaps().size()
	await click(MOUSE_BUTTON_LEFT)
	await frames(6)
	link = _first()
	check("A one click lit one fire", _fires().size() == 1,
			"%d fires" % _fires().size())
	check("A ...and it zapped", zaps().size() > zaps_before)
	if not check("A the fire is live", link != null):
		return
	check("A it is on the crate, and has one end", link.body_a == crate
			and link.body_b == null)
	check("A ...and it is burning", link.burning() and link.remaining() > 1.0,
			"%.2f s left" % link.remaining())
	await wait(0.8)
	check("A ...and there are flames in the air",
			link.live_particles() > 0, "%d particles" % link.live_particles())

	# A SECOND CLICK MUST NOT STACK A SECOND FIRE.
	await click(MOUSE_BUTTON_LEFT)
	await frames(4)
	check("A a second click does not stack a second fire", _fires().size() == 1,
			"%d fires" % _fires().size())
	# RMB puts it out, LMB lights it again.
	await click(MOUSE_BUTTON_RIGHT)
	await frames(6)
	check("A RMB puts it out", _fires().is_empty(), "%d fires" % _fires().size())
	await click(MOUSE_BUTTON_LEFT)
	await frames(4)
	link = _first()
	check("A ...and LMB lights it again", link != null)


# =====================================================================
#  G. the flames render, and they die with the fire
# =====================================================================
func g_it_renders() -> void:
	if link == null:
		return
	note("--- G. the flames render, and go with the fire ----------------------")
	await wait(1.0)
	var box := link.fire_aabb()
	var centre := box.get_center() if box.size.length() > 0.1 else crate.global_position
	await stand(Vector3(centre.x + 4.2, Yard.PLAZA_Y + 0.9, centre.z + 1.4), centre)
	await frames(4)
	var rect := _screen_rect(box.grow(0.4), 40)
	var lit := await grab_frame()
	var live := link.live_particles()
	await shot("burning")
	link.extinguish()
	await frames(8)
	var out := await grab_frame()
	var n := _diff_in_rect(lit, out, rect)
	note("    %d live particles; %d px of a %d x %d window changed when the fire "
			% [live, n, int(rect.size.x), int(rect.size.y)] + "went out")
	check("G the flames PUT PIXELS ON THE SCREEN", n > 400, "%d px" % n)
	check("G ...and putting it out removes them all", _fires().is_empty())
	# ...and back on for the next section.
	link = FireLink.light(crate, world, 30.0, 0.0)
	await wait(0.9)
	check("G it can be relit", link != null and link.live_particles() > 0)


# =====================================================================
#  F. hard rule 4 on a burning frame
# =====================================================================
func f_hard_rule_four() -> void:
	if link == null:
		return
	note("--- F. hard rule 4, two metres from a fire --------------------------")
	await wait(1.0)
	var box := link.fire_aabb()
	var centre := box.get_center() if box.size.length() > 0.1 else crate.global_position
	await stand(Vector3(centre.x + 2.0, Yard.PLAZA_Y + 0.05, centre.z + 0.8), centre)
	await frames(5)
	var img := await grab_frame()
	var white := ToolScenario.white_pixels(img)
	var rect := _screen_rect(box.grow(0.4), 30)
	var over := _over_ceiling_in(img, rect)
	note("    %d live particles at two metres: %d pure #ffffff in the whole "
			% [link.live_particles(), white]
			+ "frame, %d over §2.4's ceiling in the fire, brightest pixel in it "
			% over[0] + "rgb(%d,%d,%d)" % [over[1], over[2], over[3]])
	check("F a fire puts no pure-white pixel in the frame", white == 0,
			"%d px" % white)
	check("F ...and nothing in the flames goes over §2.4's #f2f3f0",
			over[0] == 0, "%d px, brightest rgb(%d,%d,%d)"
					% [over[0], over[1], over[2], over[3]])
	check("F ...and there really was a fire in shot", link.live_particles() > 8,
			"%d particles" % link.live_particles())
	check("F ...and the flame energy is under §4's glow threshold of 1.5",
			FireFx.FLAME_ENERGY < 1.5, "%.2f" % FireFx.FLAME_ENERGY)
	await shot("rule4_fire")
	await _put_them_all_out()


# =====================================================================
#  B. it burns out, and §5 decides how fast
# =====================================================================
func b_it_burns_out() -> void:
	note("--- B. it burns out, and the material decides how fast --------------")
	await clear_props()
	# A wooden crate and a concrete slab, lit for the same nominal time.
	var wood := await place("prop_crate_wood", -3.0, 0.0)
	var conc := await place("prop_barrier_concrete", 3.0, 0.0)
	if wood == null or conc == null:
		check("B two props to burn", false)
		return
	var a := FireLink.light(wood, world, 4.0, 0.0)
	var b := FireLink.light(conc, world, 4.0, 0.0)
	if a == null or b == null:
		check("B two fires", false)
		return
	note("    wood fuel %.2f -> %.2f s; concrete fuel %.2f -> %.2f s"
			% [a.fuel(), a.total_time(), b.fuel(), b.total_time()])
	check("B §5: wood burns better than concrete", a.fuel() > b.fuel() * 2.0,
			"%.2f against %.2f" % [a.fuel(), b.fuel()])
	check("B ...so the same setting gives a longer fire on wood",
			a.total_time() > b.total_time() * 2.0,
			"%.2f s against %.2f s" % [a.total_time(), b.total_time()])
	var t0 := Time.get_ticks_usec()
	var conc_out := -1.0
	var wood_out := -1.0
	var t := 0.0
	while t < 8.0 and (wood_out < 0.0 or conc_out < 0.0):
		await frames(1)
		t = float(Time.get_ticks_usec() - t0) / 1e6
		if conc_out < 0.0 and not is_instance_valid(b):
			conc_out = t
		if wood_out < 0.0 and not is_instance_valid(a):
			wood_out = t
	note("    measured on the clock: the concrete fire went out at %.2f s, the "
			% conc_out + "wooden one at %.2f s" % wood_out)
	check("B the concrete fire really went out, on time", conc_out > 0.0
			and absf(conc_out - 4.0 * FireLink.FUEL["concrete"]) < 0.35,
			"%.2f s against %.2f" % [conc_out, 4.0 * FireLink.FUEL["concrete"]])
	check("B the wooden fire really went out, on time", wood_out > 0.0
			and absf(wood_out - 4.0 * FireLink.FUEL["wood"]) < 0.35,
			"%.2f s against %.2f" % [wood_out, 4.0 * FireLink.FUEL["wood"]])
	check("B ...and nothing is left burning", _fires().is_empty(),
			"%d fires" % _fires().size())


# =====================================================================
#  C. it spreads, and only to what will take it
# =====================================================================
func c_it_spreads() -> void:
	note("--- C. it spreads, and only to what will take it --------------------")
	await clear_props()
	# A row of wooden crates a metre apart, a steel one at the end, and one
	# wooden crate well out of reach as the control.
	var row: Array[RigidBody3D] = []
	for i in 4:
		var c := await place("prop_crate_wood", -6.0 + float(i) * 1.35, -6.0)
		if c != null:
			row.append(c)
	var steel := await place("prop_crate_metal", -6.0 + 4.0 * 1.35, -6.0)
	var far := await place("prop_crate_wood", 6.0, -6.0)
	check("C the row is built", row.size() == 4 and steel != null and far != null,
			"%d wooden, steel=%s, control=%s" % [row.size(), steel != null,
					far != null])
	if row.size() < 4:
		return
	var first := FireLink.light(row[0], world, 30.0, 1.75)
	if not check("C the first crate is alight", first != null):
		return
	# SPREAD_TICK is 1.2 s and the row is three jumps long.
	await wait(6.0)
	var alight: Array = []
	for c in row:
		alight.append(FireLink.on_prop(c) != null)
	note("    after six seconds: wooden row %s, steel crate alight=%s, the "
			% [alight, FireLink.on_prop(steel) != null]
			+ "control 12 m away alight=%s" % (FireLink.on_prop(far) != null))
	note("    the first fire says it lit %d others" % first.spread_count())
	check("C the fire jumped along the wooden row",
			alight == [true, true, true, true], "%s" % [alight])
	check("C ...and the first fire counted the ones it lit",
			first.spread_count() >= 1, "%d" % first.spread_count())
	# §5: steel does not catch. `FireLink.FUEL["metal"]` is under SPREAD_FUEL.
	check("C §5: the STEEL crate did not catch", FireLink.on_prop(steel) == null,
			"fuel %.2f against the %.2f a fire needs to jump"
					% [FireLink.FUEL["metal"], FireLink.SPREAD_FUEL])
	check("C ...and a wooden crate twelve metres away did not either",
			FireLink.on_prop(far) == null)
	await stand(Vector3(-3.0, Yard.PLAZA_Y + 1.5, 0.0),
			Vector3(-4.0, Yard.PLAZA_Y + 0.6, -6.0))
	await shot("spreading")

	# ...and a fire with the spread wound to zero stays put. Same row, one jump
	# radius apart, so only the setting can be the difference.
	await _put_them_all_out()
	await frames(30)
	var lone := FireLink.light(row[0], world, 30.0, 0.0)
	await wait(4.0)
	var jumped := 0
	for i in range(1, row.size()):
		if FireLink.on_prop(row[i]) != null:
			jumped += 1
	check("C spread 0 m really means it stays where you put it", jumped == 0,
			"%d neighbours caught" % jumped)
	check("C ...and the lone fire is still burning", lone != null
			and is_instance_valid(lone) and lone.burning())
	await _put_them_all_out()


# =====================================================================
#  D. it hurts people, through the one damage curve
# =====================================================================
func d_it_hurts() -> void:
	note("--- D. it hurts, through the game's ONE damage reading ---------------")
	await clear_props()
	for r in _tree.get_nodes_in_group("ragdoll"):
		(r as Node).queue_free()
	await frames(6)

	# THE ARITHMETIC FIRST, computed independently of the fire.
	var want := Civilian.damage_from_momentum(FireLink.BURN_MOMENTUM)
	note("    a second in a fire is a blow of %.1f kg*m/s; "
			% FireLink.BURN_MOMENTUM
			+ "Civilian.damage_from_momentum() reads %.4f health for it" % want)
	check("D the fire's damage IS damage_from_momentum(), computed on its own",
			absf(FireLink.damage_per_second() - want) < 1e-6,
			"%.4f against %.4f" % [FireLink.damage_per_second(), want])
	check("D ...and it is over Civilian.KNOCK_DAMAGE, so a fire puts you down",
			want >= Civilian.KNOCK_DAMAGE,
			"%.2f against %.2f" % [want, Civilian.KNOCK_DAMAGE])
	var punch := Civilian.damage_from_momentum(Fighter.PUNCH_MOMENTUM)
	note("    against the one blow a person is already measured against: a "
			+ "brawler's punch is %.1f kg*m/s = %.2f health, so a second in a "
			% [Fighter.PUNCH_MOMENTUM, punch]
			+ "fire is %.2f of a punch" % (want / punch))
	check("D the burn rate is a real fraction of a punch, not a free number",
			want / punch > 0.25 and want / punch < 0.75,
			"%.3f of a punch" % (want / punch))

	# ...AND NOW ON A REAL PERSON.
	# THE CRATE GOES DOWN FIRST AND THE PERSON STANDS BESIDE IT AFTERWARDS.
	# The other order kills them: dropping a 74.8 kg crate 0.6 m from a
	# civilian's head lands on them, and the impact model reads that the way it
	# reads any other 74.8 kg crate. This section measured `alive=false,
	# state=dead, health=0.0` before the fire had even been lit — and then
	# correctly reported that a fire does not burn a corpse.
	var spot := Vector3(-24.0, Yard.PLAZA_Y, -24.0)
	var plank := Props.spawn("prop_crate_wood",
			Transform3D(Basis.IDENTITY, spot + Vector3(0.0, 0.55, 0.0)))
	await settle([plank], 6.0)
	var civ := Civilian.create(Transform3D(Basis.IDENTITY,
			spot + Vector3(1.15, 0.0, 0.0)), "", null, true)
	if not check("D a civilian to stand in it", civ != null):
		return
	await frames(20)
	# A CIVILIAN WANDERS, and that is what this section measured on its first
	# run: 0 damage ticks from a fire the person was standing 1.19 m from when
	# the clock started, because by the first tick they had walked away.
	# `stand_still()` is the NPC's own control for exactly this.
	civ.stand_still(8.0)
	await frames(4)
	var h0 := civ.health
	var fire := FireLink.light(plank, world, 30.0, 0.0)
	if not check("D the crate beside them is alight", fire != null):
		return
	var in_group := 0
	var is_member := false
	for n in _tree.get_nodes_in_group(Civilian.NPC_GROUP):
		in_group += 1
		if n == civ:
			is_member = true
	note("    the civilian stands %.2f m from the fire's centre; its harm radius "
			% civ.global_position.distance_to(plank.global_position)
			+ "is %.2f m" % fire.harm_radius())
	note("    group '%s' holds %d node(s); this civilian is in it: %s; alive=%s "
			% [Civilian.NPC_GROUP, in_group, is_member, civ.is_alive()]
			+ "state=%s health=%.1f" % [civ.state_name(), civ.health])
	check("D the civilian is in the group a fire looks people up in", is_member,
			"%d in '%s'" % [in_group, Civilian.NPC_GROUP])
	var t0 := Time.get_ticks_usec()
	var walked := 0.0
	var stood := civ.global_position
	while float(Time.get_ticks_usec() - t0) / 1e6 < 3.2:
		await frames(1)
		walked = maxf(walked, civ.global_position.distance_to(stood))
	var secs := float(Time.get_ticks_usec() - t0) / 1e6
	note("    they moved at most %.2f m from where they were standing" % walked)
	var lost := h0 - civ.health
	var ticks := fire.damaged_count()
	note("    %.2f s in the fire: %d damage ticks, %.2f health lost (%.2f a tick)"
			% [secs, ticks, lost, lost / maxf(float(ticks), 1.0)])
	check("D the fire really burnt them", lost > 0.0, "%.2f health" % lost)
	check("D ...and every tick cost exactly damage_from_momentum(BURN_MOMENTUM)",
			ticks > 0 and absf(lost / float(ticks) - want) < 0.01,
			"%.4f a tick against %.4f" % [lost / maxf(float(ticks), 1.0), want])
	# KNOCKED DOWN, NOT "IS DOWN RIGHT NOW". `damage_from_momentum(110) = 17.60`
	# is over `Civilian.KNOCK_DAMAGE`, so the first tick puts them on the floor —
	# and a civilian that is still alive GETS BACK UP, which is its own rule and
	# means `is_limp()` reads false a second later through no fault of the fire.
	# `times_downed()` is the counter that cannot go stale.
	check("D ...and it knocked them down", civ.times_downed() > 0,
			"downed %d times, state %s" % [civ.times_downed(), civ.state_name()])
	await shot("burning_civilian")
	fire.extinguish()
	await frames(4)
	# ...and out of the fire, nothing happens. The other half of the claim.
	if civ.is_alive():
		var away := Props.spawn("prop_crate_wood", Transform3D(Basis.IDENTITY,
				spot + Vector3(9.0, 0.55, 0.0)))
		await frames(6)
		civ.stand_still(6.0)
		await frames(2)
		var h1 := civ.health
		var f2 := FireLink.light(away, world, 30.0, 0.0)
		await wait(2.5)
		note("    a fire nine metres away over 2.5 s cost them %.2f health"
				% (h1 - civ.health))
		check("D ...and a fire they are NOT standing in costs them nothing",
				absf(civ.health - h1) < 0.001, "%.3f health" % (h1 - civ.health))
		if f2 != null and is_instance_valid(f2):
			f2.extinguish()
	for r in _tree.get_nodes_in_group("ragdoll"):
		(r as Node).queue_free()
	await _put_them_all_out()


# =====================================================================
#  E. it pops an explosive barrel, through the ONE explosion path
# =====================================================================
func e_it_pops_a_barrel() -> void:
	note("--- E. it sets off an explosive barrel ------------------------------")
	await clear_props()
	var barrel := SandboxEntity.spawn("ent_barrel_explosive",
			Transform3D(Basis.IDENTITY, Vector3(-30.0, Yard.PLAZA_Y + 0.6, 8.0)))
	if not check("E a barrel", barrel != null):
		return
	await settle([barrel], 6.0)
	var logic := SandboxEntity.logic(barrel) as EntityExplosiveBarrel
	check("E it is live before we start", logic != null and logic.live())
	var crate2 := Props.spawn("prop_crate_wood", Transform3D(Basis.IDENTITY,
			barrel.global_position + Vector3(0.9, 0.0, 0.0)))
	await settle([crate2], 6.0)
	var blasts0 := _tree.get_nodes_in_group(ExplosionFx.GROUP).size()
	await stand(Vector3(-30.0, Yard.PLAZA_Y + 1.6, 18.0), barrel.global_position)
	await frames(4)
	var fire := FireLink.light(crate2, world, 30.0, 0.0)
	if not check("E the crate beside it is alight", fire != null):
		return
	var t0 := Time.get_ticks_usec()
	var popped := false
	while float(Time.get_ticks_usec() - t0) / 1e6 < 4.0:
		await frames(1)
		if not is_instance_valid(barrel) or (logic != null and not logic.live()):
			popped = true
			break
	var secs := float(Time.get_ticks_usec() - t0) / 1e6
	await frames(6)
	var blasts := _tree.get_nodes_in_group(ExplosionFx.GROUP).size()
	note("    the barrel went off %.2f s after the crate beside it caught; "
			% secs + "%d -> %d live blast effects" % [blasts0, blasts])
	check("E the fire set the barrel off", popped, "%.2f s" % secs)
	check("E ...through THE explosion path, so there is a real blast effect",
			blasts > blasts0, "%d -> %d" % [blasts0, blasts])
	await shot("barrel_popped")

	# ...and lighting a barrel DIRECTLY does the same thing, not a burning barrel.
	await _put_them_all_out()
	await clear_props()
	# WELL CLEAR OF THE FIRST BLAST. At six metres the second barrel was inside
	# the first one's radius and had already gone off in the chain before this
	# section could light it — the log said so, with a freed-object error.
	await frames(30)
	var b2 := SandboxEntity.spawn("ent_barrel_explosive",
			Transform3D(Basis.IDENTITY, Vector3(-30.0, Yard.PLAZA_Y + 0.6, 34.0)))
	await settle([b2], 6.0)
	if not check("E a second barrel, well clear of the first blast",
			is_instance_valid(b2)):
		return
	var l2 := SandboxEntity.logic(b2) as EntityExplosiveBarrel
	check("E ...and it is live before we light it", l2 != null and l2.live())
	var direct := FireLink.light(b2, world, 30.0, 0.0)
	await frames(20)
	note("    lighting a barrel directly: it is %s and the fire link is %s"
			% ["gone" if not is_instance_valid(b2) or (l2 != null and is_instance_valid(l2) and not l2.live())
					else "still there",
			"gone" if direct == null or not is_instance_valid(direct) else "still there"])
	check("E lighting a barrel DIRECTLY sets it off rather than making it burn",
			not is_instance_valid(b2)
					or (l2 != null and is_instance_valid(l2) and not l2.live()))
	check("E ...and leaves no fire behind on a barrel that no longer exists",
			_fires().is_empty(), "%d fires" % _fires().size())
	await frames(20)


# =====================================================================
#  H. fling, delete, undo, cleanup, save, load
# =====================================================================
func h_lifecycle() -> void:
	note("--- H. fling, remove, undo, cleanup, save, load ---------------------")
	await clear_props()
	crate = await place("prop_crate_wood", 4.0, 4.0)
	if not check("H a fresh crate", crate != null):
		return
	await pick_tool("Ignite")
	var t := mount.active() as IgniteTool
	t.set_setting("time", 30.0)
	t.set_setting("spread", 0.0)
	if await aim_from_ring(crate, 3.4):
		await click(MOUSE_BUTTON_LEFT)
	await frames(6)
	link = _first()
	if not check("H it is alight", link != null):
		return

	# Flung with the Grip Beam: the fire has to travel with the prop.
	await pick_tool("Grip Beam")
	if await aim_from_ring(crate, 3.6):
		await mouse_button(MOUSE_BUTTON_LEFT, true)
		await frames(3)
		await look(Vector2(0.0, -190.0), 10)
		await wait(0.8)
		await look(Vector2(260.0, 0.0), 8)
		await wait(0.4)
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await wait(1.2)
		check("H the fire survived being flung", _fires().size() == 1,
				"%d fires" % _fires().size())
		var box := link.fire_aabb()
		check("H ...and the flames went with it",
				box.get_center().distance_to(crate.global_position) < 3.0,
				"%.2f m from the crate" % box.get_center()
						.distance_to(crate.global_position))
	await settle([crate], 6.0)

	# Removed.
	await pick_tool("Remover")
	var aimed := await aim_from_ring(crate, 3.6)
	check("H the burning crate can be aimed at for removal", aimed)
	if aimed:
		await click(MOUSE_BUTTON_LEFT)
	await frames(12)
	note("    after the Remover click: the crate is %s, %d fires left, undo "
			% ["gone" if not is_instance_valid(crate) else "still there",
			_fires().size()] + "stack %s" % [Sandbox.undo_labels()])
	check("H removing the prop put the fire out", _fires().is_empty(),
			"%d fires" % _fires().size())

	# Undone.
	var r := Sandbox.undo()
	await frames(14)
	note("    undo said: %s" % r.get("text", ""))
	link = _first()
	check("H Z brings the prop and its fire back", link != null)
	if link == null:
		return

	# Saved, cleaned, loaded.
	link.set_burn_time(26.0)
	link.set_spread(2.5)
	await wait(0.6)
	var elapsed0 := link.elapsed
	check("H the slot saves", Sandbox.save_slot(SLOT))
	Sandbox.cleanup()
	await frames(12)
	check("H cleanup put the fire out", _fires().is_empty(),
			"%d fires" % _fires().size())
	check("H the slot loads", Sandbox.load_slot(SLOT))
	await frames(16)
	link = _first()
	if not check("H a fire came back", link != null):
		return
	note("    reloaded: %.0f s burn, %.2f m spread, %.2f s already elapsed "
			% [link.burn_time, link.spread, link.elapsed]
			+ "(saved at %.2f)" % elapsed0)
	check_near("H the burn time survived the round trip", link.burn_time, 26.0, 0.01)
	check_near("H ...and the spread", link.spread, 2.5, 0.01)
	check("H ...and the clock, so a saved fire does not start again",
			link.elapsed >= elapsed0 - 0.05,
			"%.2f against %.2f" % [link.elapsed, elapsed0])
	await wait(0.9)
	check("H ...and the loaded fire is really burning",
			link.live_particles() > 0, "%d particles" % link.live_particles())
	var c := link.fire_aabb().get_center()
	await stand(Vector3(c.x + 3.4, Yard.PLAZA_Y + 0.8, c.z + 1.4), c)
	await shot("loaded")
	await _put_them_all_out()


# =====================================================================
#  helpers
# =====================================================================
func _screen_rect(box: AABB, pad: int) -> Rect2i:
	var cam: Camera3D = player.camera
	var vp := _tree.root.get_visible_rect().size
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for i in 8:
		var c := box.get_endpoint(i)
		if cam.is_position_behind(c):
			continue
		var s := cam.unproject_position(c)
		lo = Vector2(minf(lo.x, s.x), minf(lo.y, s.y))
		hi = Vector2(maxf(hi.x, s.x), maxf(hi.y, s.y))
	if lo.x > hi.x:
		return Rect2i(0, 0, 0, 0)
	var x0 := clampi(int(lo.x) - pad, 0, int(vp.x) - 1)
	var y0 := clampi(int(lo.y) - pad, 0, int(vp.y) - 1)
	var x1 := clampi(int(hi.x) + pad, 0, int(vp.x) - 1)
	var y1 := clampi(int(hi.y) + pad, 0, int(vp.y) - 1)
	return Rect2i(x0, y0, maxi(x1 - x0, 0), maxi(y1 - y0, 0))


func _diff_in_rect(a: Image, b: Image, rect: Rect2i) -> int:
	if rect.size.x <= 0 or rect.size.y <= 0:
		return 0
	var w := mini(a.get_width(), b.get_width())
	var h := mini(a.get_height(), b.get_height())
	var n := 0
	for y in range(rect.position.y, mini(rect.position.y + rect.size.y, h)):
		for x in range(rect.position.x, mini(rect.position.x + rect.size.x, w)):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.05:
				n += 1
	return n


func _over_ceiling_in(img: Image, rect: Rect2i) -> Array:
	var n := 0
	var best := -1
	var out := [0, 0, 0, 0]
	if rect.size.x <= 0 or rect.size.y <= 0:
		return out
	for y in range(rect.position.y, mini(rect.position.y + rect.size.y, img.get_height())):
		for x in range(rect.position.x, mini(rect.position.x + rect.size.x, img.get_width())):
			var c := img.get_pixel(x, y)
			var r := int(c.r * 255.0)
			var g := int(c.g * 255.0)
			var b := int(c.b * 255.0)
			if r + g + b > best:
				best = r + g + b
				out = [0, r, g, b]
			if r > CEIL.x and g > CEIL.y and b > CEIL.z:
				n += 1
	out[0] = n
	return out
