extends SpawnMenuScenario

## THE RAGDOLLS AND ENTITIES TABS: REGISTERED, DRAWN, AND CLICKABLE.
##
## A ragdoll that only a scenario can call `Ragdoll.spawn()` on is a ragdoll the
## player does not have. §8's spawn menu is the only door into this game's
## content, so the wave that builds a thing is not finished until the thing is
## behind that door — which is what this file measures, from the outside, the
## way a player reaches it: click the tab, look at the tiles, click a tile, and
## find the right object standing in the yard.
##
## NOTHING HERE REACHES INTO THE MENU TO MAKE SOMETHING HAPPEN. Every question
## asked of `SpawnMenu` is geometry ("where on the screen is that tile") and
## every action goes through synthesized mouse input, so a tile that is drawn
## but cannot be clicked fails here rather than passing on the strength of the
## registration call having been made.
##
## The one tab that IS still empty is checked for exactly that, and against
## `SpawnCatalog` rather than against a list written here: Saves has no wave
## behind it yet and the menu must keep saying so honestly (see the `PROMISE`
## comment in scripts/ui/spawn_catalog.gd) instead of drawing tiles that spawn
## nothing.
##
## NPCs USED TO BE IN THAT SENTENCE. The NPC wave put a wandering civilian and a
## hostile drone behind that tab through the same `SpawnCatalog.add()` seam, so
## the honest thing to assert about it is no longer "it is empty" but the same
## thing sections 2 and 3 assert about the other two: click the tab, click each
## tile, and find the right NPC standing in the yard. That is section 3b.

## The vehicle wave added `ent_buggy` to `SandboxEntity.IDS`, so the tab holds
## five. Listed out longhand rather than read from `SandboxEntity.IDS` on
## purpose: this file's job is to catch a tab that quietly lost an entry, and a
## check written against the same constant the menu is filled from could not.
const ENTITY_IDS := ["ent_radio", "ent_lamp", "ent_chair", "ent_barrel_explosive",
	"ent_buggy"]

## The NPC wave's two, by the ids `Civilian.register()` and `Drone.register()`
## use, and the `npc_kind` meta each stamps on what it makes. Written out rather
## than read from the catalog so a tab that quietly lost one fails here.
const NPC_IDS := {"npc_civilian": "civilian", "npc_drone": "drone"}


## FINISH THE PLACEMENT. A tile arms a ghost at the crosshair and shuts the
## panel (SpawnMenu's decision 6); the left mouse button is what actually puts
## the thing in the world, and the right one hands that button back to the tool
## belt. Returns false if nothing was armed, so a tile that silently did nothing
## still fails the check that follows it.
## `reopen` because a tile click now SHUTS the panel: a loop that clicks one
## tile after another has to bring it back, and the one caller that wants to
## look at what it spawned does not.
func place_armed(m: SpawnMenu, id: String, reopen: bool = true) -> bool:
	if m.placing_key() != id:
		return false
	await world_click(MOUSE_BUTTON_LEFT)
	await frames(4)
	await world_click(MOUSE_BUTTON_RIGHT)
	await frames(3)
	if reopen and not m.is_open():
		await tap_q()
		await frames(3)
	return true


func run() -> void:
	await frames(4)
	var m := menu()
	var p := player()
	if not check("the spawn menu is in the scene", m != null):
		return

	# Somewhere with plaza under the crosshair, so a ghost has ground to sit on.
	p.velocity = Vector3.ZERO
	p.global_position = Vector3(-6.0, 0.25, 12.0)
	await frames(2)
	p.set_look(deg_to_rad(200.0), deg_to_rad(-30.0))
	await tap_q()
	await frames(3)
	if not check("the menu is open", m.is_open()):
		return

	await _test_registration()
	await _test_the_ragdolls_tab(m, p)
	await _test_the_entities_tab(m, p)
	await _test_the_npcs_tab(m, p)
	await _test_the_tabs_with_nothing_behind_them_yet(m)

	await key(KEY_Q, true)
	await key(KEY_Q, false)
	await frames(2)
	check("the menu closes again", not m.is_open())
	note("spawn_menu_spawnables complete")


# =====================================================================
#  1. the registration itself
# =====================================================================
func _test_registration() -> void:
	note("--- 1. what registered itself into the catalog ----------------------")
	var rag := SpawnCatalog.entries("ragdolls")
	var ent := SpawnCatalog.entries("entities")
	var rn := PackedStringArray()
	for e in rag:
		rn.append("%s (%s)" % [e["id"], e["name"]])
	var en := PackedStringArray()
	for e in ent:
		en.append("%s (%s)" % [e["id"], e["name"]])
	note("    ragdolls: %s" % ", ".join(rn))
	note("    entities: %s" % ", ".join(en))

	# §5 asks for "a few outfits" and the brief for "a generic humanoid in a few
	# outfits"; §3 gives exactly three workwear tones, and there is one entry per
	# tone. Checked against Ragdoll's own sidecar, not against a number here, so
	# a fourth outfit added in Blender fails this until it is registered too.
	check("THE RAGDOLLS TAB HAS SOMETHING IN IT", rag.size() > 0,
			"SpawnCatalog.count(ragdolls) = %d" % rag.size())
	check("...one entry per outfit the rig actually ships",
			rag.size() == Ragdoll.outfits().size(),
			"%d entries vs %d outfits" % [rag.size(), Ragdoll.outfits().size()])
	check("...and 'a few outfits' is more than one", rag.size() >= 3,
			"%d" % rag.size())
	var missing := PackedStringArray()
	for o in Ragdoll.outfits():
		var found := false
		for e in rag:
			if String(e["id"]) == "ragdoll_%s" % o:
				found = true
		if not found:
			missing.append(o)
	check("...covering every outfit by name", missing.is_empty(),
			"not registered: %s" % ", ".join(missing))

	check("THE ENTITIES TAB HAS ALL FIVE", ent.size() == ENTITY_IDS.size(),
			"%d entries" % ent.size())
	var lost := PackedStringArray()
	for id in ENTITY_IDS:
		var found := false
		for e in ent:
			if String(e["id"]) == id:
				found = true
		if not found:
			lost.append(id)
	check("...the radio, the lamp, the chair and the explosive barrel",
			lost.is_empty(), "not registered: %s" % ", ".join(lost))

	# A tile with no mesh draws a neutral placeholder — honest, but it means the
	# player is picking from labels. §8 asks for thumbnails "auto-rendered from
	# the actual models".
	var meshless := PackedStringArray()
	for e in rag + ent:
		if e.get("mesh") == null:
			meshless.append(String(e["id"]))
	check("every entry hands the menu a real mesh to render a thumbnail from",
			meshless.is_empty(), "no mesh: %s" % ", ".join(meshless))


# =====================================================================
#  2. the ragdolls tab, clicked
# =====================================================================
func _test_the_ragdolls_tab(m: SpawnMenu, p: Player) -> void:
	note("--- 2. the RAGDOLLS tab, opened and clicked -------------------------")
	var tr := m.tab_rect("ragdolls")
	if not check("the ragdolls tab has a row to click", tr.size.x > 0.0):
		return
	await click_at(tr.get_center())
	await frames(4)
	check("the ragdolls tab opens", m.active_tab() == "ragdolls", m.active_tab())

	var listed := m.listed_ids()
	note("    the tab drew %d tiles: %s" % [listed.size(), ", ".join(listed)])
	check("IT IS NOT THE EMPTY STATE ANY MORE - the tab draws tiles",
			listed.size() > 0, "%d tiles" % listed.size())
	check("...one per registered outfit",
			listed.size() == SpawnCatalog.count("ragdolls"),
			"%d drawn vs %d registered"
			% [listed.size(), SpawnCatalog.count("ragdolls")])
	await shot("ragdolls_tab")

	var want := "ragdoll_%s" % Ragdoll.outfits()[1]
	m.reveal(want)
	await frames(2)
	var r := m.tile_rect(want)
	if not check("the tile for %s is on screen" % want,
			r.size.x > 0.0 and r.position.x > 0.0 and r.position.y > 0.0, str(r)):
		return
	await move_to(r.get_center())
	await frames(4)
	check("hovering the tile arms it", m.armed_id() == want, m.armed_id())
	check("...and a ghost preview appears before the click", m.ghost_visible())
	var ghost_at := m.ghost_transform().origin
	await shot("ragdoll_ghost")

	var before := _tree.get_nodes_in_group(Ragdoll.GROUP).size()
	await click_at(r.get_center())
	await frames(3)
	check("clicking the tile shuts the panel and arms the ragdoll",
			not m.is_open() and m.placing_key() == want,
			"open=%s placing='%s'" % [m.is_open(), m.placing_key()])
	check("...as a ghost standing in the world with the panel gone",
			m.ghost_visible(), "ghost_visible=%s" % m.ghost_visible())
	# NOT reopened: the next thing this section does is look at the heap with
	# the panel out of the way, and the tile click already shut it.
	var placed := await place_armed(m, want, false)
	check("...and the placing click is what spawns it", placed)
	await frames(3)
	var rags := _tree.get_nodes_in_group(Ragdoll.GROUP)
	check("PLACING IT SPAWNS A RAGDOLL", rags.size() == before + 1,
			"%d -> %d in group '%s'" % [before, rags.size(), Ragdoll.GROUP])
	if rags.is_empty():
		return
	var made := rags[rags.size() - 1] as Ragdoll
	if not check("...and what arrived is a Ragdoll node", made != null):
		return
	check("...wearing the outfit that was clicked",
			made.outfit == Ragdoll.outfits()[1],
			"clicked %s, got %s" % [Ragdoll.outfits()[1], made.outfit])
	check("...with all eleven bodies", made.limbs().size() == 11,
			"%d limbs" % made.limbs().size())
	var where := made.centre()
	note("    it arrived at %s; the ghost was at %s (%.2f m apart on the floor)"
			% [where, ghost_at,
			Vector2(where.x - ghost_at.x, where.z - ghost_at.z).length()])
	check("...standing where the ghost was, not somewhere else",
			Vector2(where.x - ghost_at.x, where.z - ghost_at.z).length() < 1.0,
			"%.2f m from the ghost"
			% Vector2(where.x - ghost_at.x, where.z - ghost_at.z).length())

	# It has to survive being dropped in, or the menu spawns a broken thing.
	var settled := await made.settled(_tree, 10.0)
	check("the spawned ragdoll settles under real physics", settled,
			"fastest limb still doing %.3f m/s" % made.max_speed())
	check("...and nothing about it went NaN", made.all_finite())
	var gap := made.worst_joint_gap()
	check("...and every joint held while it landed", float(gap["gap"]) < 0.03,
			"worst is %s at %.4f m" % [gap["bone"], gap["gap"]])
	# Look at it WITH THE MENU SHUT, because a heap is judged by eye and the
	# panel covers two thirds of the screen. It is ALREADY shut — clicking the
	# tile is what shut it (SpawnMenu's decision 6) — so there is nothing to
	# press here any more. Reopened at the end, since the entities tab is next.
	check("the tile click left the panel out of the way for the look",
			not m.is_open())
	# WHERE IT IS NOW, not where it arrived. `where` was read the frame it was
	# dropped in, which is 1.7 m above the plaza — aiming the camera there points
	# it at the sky over an empty patch of concrete.
	var heap := made.centre()
	p.velocity = Vector3.ZERO
	p.global_position = Vector3(heap.x + 2.4, 0.25, heap.z + 1.6)
	await frames(2)
	p.look_at_point(heap)
	await frames(3)
	await shot("ragdoll_from_the_menu")
	made.queue_free()
	await frames(2)
	await tap_q()
	await frames(3)
	check("the menu comes back after the look", m.is_open())


# =====================================================================
#  3. the entities tab, all four clicked
# =====================================================================
func _test_the_entities_tab(m: SpawnMenu, p: Player) -> void:
	note("--- 3. the ENTITIES tab: five tiles, five clicks --------------------")
	p.velocity = Vector3.ZERO
	p.global_position = Vector3(-6.0, 0.25, 12.0)
	await frames(2)
	p.set_look(deg_to_rad(200.0), deg_to_rad(-30.0))
	await frames(2)
	var tr := m.tab_rect("entities")
	if not check("the entities tab has a row to click", tr.size.x > 0.0):
		return
	await click_at(tr.get_center())
	await frames(4)
	check("the entities tab opens", m.active_tab() == "entities", m.active_tab())
	var listed := m.listed_ids()
	note("    the tab drew %d tiles: %s" % [listed.size(), ", ".join(listed)])
	check("IT IS NOT THE EMPTY STATE ANY MORE - the tab draws tiles",
			listed.size() == ENTITY_IDS.size(), "%d tiles" % listed.size())
	await shot("entities_tab")

	var spawned: Array[RigidBody3D] = []
	for id in ENTITY_IDS:
		m.reveal(id)
		await frames(2)
		var r := m.tile_rect(id)
		if not check("the tile for %s is on screen" % id, r.size.x > 0.0, str(r)):
			continue
		await move_to(r.get_center())
		await frames(3)
		var before := _tree.get_nodes_in_group(SandboxEntity.GROUP).size()
		await click_at(r.get_center())
		await frames(3)
		if not check("clicking %s arms it and shuts the panel" % id,
				not m.is_open() and m.placing_key() == id,
				"open=%s placing='%s'" % [m.is_open(), m.placing_key()]):
			continue
		if not check("...and placing it works", await place_armed(m, id)):
			continue
		await frames(3)
		var now := _tree.get_nodes_in_group(SandboxEntity.GROUP)
		if not check("placing %s spawns exactly one entity" % id,
				now.size() == before + 1, "%d -> %d" % [before, now.size()]):
			continue
		var made := now[now.size() - 1] as RigidBody3D
		check("...and it is a %s and not something else" % id,
				String(made.get_meta("entity_id", "")) == id,
				"got %s" % made.get_meta("entity_id", "-"))
		check("...carrying its behaviour, so E does something to it",
				SandboxEntity.logic(made) != null)
		spawned.append(made)
		# Space them out so the entities are not spawned into each other. 3.0 m
		# rather than the 1.6 this used before the vehicle wave: `ent_buggy` is
		# 2.50 m long, and two of the five landing on top of each other is a
		# "does it settle" failure that says nothing about the menu.
		p.global_position += Vector3(3.0, 0.0, 0.0)
		await frames(2)
		p.look_at_point(p.global_position + Vector3(-1.0, -0.8, -1.0))
		await frames(2)

	check("ALL FIVE ENTITIES CAME OUT OF THE MENU",
			spawned.size() == ENTITY_IDS.size(),
			"%d of %d" % [spawned.size(), ENTITY_IDS.size()])
	# `settle()` FIRST, AND `at_rest()` IF IT SAYS NO — and the second instrument
	# is not a softer bar, it is the RIGHT question for a body on wheels.
	#
	# `settle()` asks a VELOCITY question: under 0.05 m/s AND under 0.05 rad/s
	# for ten consecutive frames. `Scenario.at_rest()`'s own header spells out why
	# that is the wrong bar for anything round — "a rolling body's spin is its
	# speed over its radius", so a 0.30 m tyre creeping at a centimetre every five
	# frames reports several times the angular bar for ever. The vehicle wave put
	# `ent_buggy` on this tab: a 344 kg machine on four free wheels, dropped from
	# the ghost, which rolls to a stop on its idle brake instead of thudding down
	# like a crate. It failed `settle()` at 10 s and it has not gone anywhere.
	#
	# So: pass on either, and PRINT BOTH, so a body that is genuinely travelling
	# still fails (`at_rest()` fails a body that moves 0.02 m in a whole second
	# or leaves the area) and one that is merely round does not.
	var settled := await settle(spawned, 12.0)
	var rest := await at_rest(spawned, 8.0, 0.02, 15.0, 1.0)
	note("    settle()=%s; %s" % [settled, Scenario.rest_text(rest)])
	check("...and every one of them settles under real physics",
			settled or bool(rest["ok"]),
			"settle()=%s, at_rest()=%s" % [settled, rest["ok"]])
	var barrel: RigidBody3D = null
	for b in spawned:
		if String(b.get_meta("entity_id", "")) == "ent_barrel_explosive":
			barrel = b
	check("...and the explosive barrel did NOT go off being spawned",
			barrel != null and is_instance_valid(barrel)
			and (SandboxEntity.logic(barrel) as EntityExplosiveBarrel).live())

	p.velocity = Vector3.ZERO
	p.global_position = Vector3(-6.0, 0.25, 16.5)
	await frames(2)
	if not spawned.is_empty():
		p.look_at_point(spawned[spawned.size() / 2].global_position)
	await frames(3)
	await shot("entities_from_the_menu")
	for b in spawned:
		if is_instance_valid(b):
			b.queue_free()
	await frames(2)


# =====================================================================
#  3b. the NPCs tab, clicked
# =====================================================================
func _test_the_npcs_tab(m: SpawnMenu, p: Player) -> void:
	note("--- 3b. the NPCs tab, opened and clicked ----------------------------")
	var reg := SpawnCatalog.entries("npcs")
	var rn := PackedStringArray()
	for e in reg:
		rn.append("%s (%s)" % [e["id"], e["name"]])
	note("    npcs: %s" % ", ".join(rn))
	check("THE NPCs TAB HAS SOMETHING IN IT", reg.size() > 0,
			"SpawnCatalog.count(npcs) = %d" % reg.size())
	var absent := PackedStringArray()
	for id in NPC_IDS.keys():
		var found := false
		for e in reg:
			if String(e["id"]) == id:
				found = true
		if not found:
			absent.append(String(id))
	check("...the wandering civilian and the hostile drone", absent.is_empty(),
			"not registered: %s" % ", ".join(absent))

	p.velocity = Vector3.ZERO
	p.global_position = Vector3(-6.0, 0.25, 12.0)
	await frames(2)
	p.set_look(deg_to_rad(200.0), deg_to_rad(-30.0))
	await frames(2)
	var tr := m.tab_rect("npcs")
	if not check("the npcs tab has a row to click", tr.size.x > 0.0):
		return
	await click_at(tr.get_center())
	await frames(4)
	check("the npcs tab opens", m.active_tab() == "npcs", m.active_tab())
	var listed := m.listed_ids()
	note("    the tab drew %d tiles: %s" % [listed.size(), ", ".join(listed)])
	check("IT IS NOT THE EMPTY STATE ANY MORE - the tab draws tiles",
			listed.size() == reg.size(), "%d tiles, %d registered"
			% [listed.size(), reg.size()])
	await shot("npcs_tab")

	var made: Array[Node] = []
	for id in NPC_IDS.keys():
		var sid := String(id)
		m.reveal(sid)
		await frames(2)
		var r := m.tile_rect(sid)
		if not check("the tile for %s is on screen" % sid, r.size.x > 0.0, str(r)):
			continue
		await move_to(r.get_center())
		await frames(3)
		var before := _tree.get_nodes_in_group(Npcs.GROUP).size()
		await click_at(r.get_center())
		await frames(4)
		if not check("clicking %s arms it and shuts the panel" % sid,
				not m.is_open() and m.placing_key() == sid,
				"open=%s placing='%s'" % [m.is_open(), m.placing_key()]):
			continue
		if not check("...and placing it works", await place_armed(m, sid)):
			continue
		await frames(4)
		var now := _tree.get_nodes_in_group(Npcs.GROUP)
		if not check("placing %s spawns exactly one NPC" % sid,
				now.size() == before + 1, "%d -> %d" % [before, now.size()]):
			continue
		var n := now[now.size() - 1] as Node
		check("...and it is a %s and not something else" % sid,
				String(n.get_meta("npc_kind", "")) == String(NPC_IDS[id]),
				"npc_kind=%s" % n.get_meta("npc_kind", "-"))
		made.append(n)
		p.global_position += Vector3(2.2, 0.0, 0.0)
		await frames(2)
		p.look_at_point(p.global_position + Vector3(-1.0, -0.8, -1.0))
		await frames(2)
	check("BOTH NPCs CAME OUT OF THE MENU", made.size() == NPC_IDS.size(),
			"%d of %d" % [made.size(), NPC_IDS.size()])
	# A civilian is eleven jointed bodies and a drone is one flying one, so
	# "it is alive" is a different question for each. Both are asked of the
	# object the CLICK produced, not of a class.
	for n in made:
		var kind := String(n.get_meta("npc_kind", ""))
		if kind == "civilian":
			var rag := n as Ragdoll
			check("...the civilian arrived with its whole rig",
					rag != null and rag.limbs().size() == 11,
					"%d limbs" % (rag.limbs().size() if rag != null else -1))
		elif kind == "drone":
			var rb := n as RigidBody3D
			check("...the drone arrived as an ordinary physics body in group prop",
					rb != null and rb.is_in_group("prop"),
					"%s" % ("null" if rb == null else str(rb.get_groups())))
	await frames(30)
	await shot("npcs_from_the_menu")
	for n in made:
		if is_instance_valid(n):
			n.queue_free()
	await frames(4)


# =====================================================================
#  4. the tab that is still honestly empty
# =====================================================================
func _test_the_tabs_with_nothing_behind_them_yet(m: SpawnMenu) -> void:
	note("--- 4. Saves is still honestly empty --------------------------------")
	for tab in ["saves"]:
		var tr := m.tab_rect(tab)
		if not check("the %s tab has a row to click" % tab, tr.size.x > 0.0):
			continue
		await click_at(tr.get_center())
		await frames(3)
		check("the %s tab opens" % tab, m.active_tab() == tab, m.active_tab())
		check("the %s tab shows nothing it cannot actually spawn" % tab,
				m.listed_ids().is_empty(), "%d entries" % m.listed_ids().size())
		check("...and it says so, rather than drawing dead tiles",
				SpawnCatalog.count(tab) == 0, "%d" % SpawnCatalog.count(tab))
	await shot("empty_tab_saves")
