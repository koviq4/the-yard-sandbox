extends SpawnMenuScenario

## THE PROPS TAB: THE WHOLE LIBRARY, GROUPED, AND A CLICK THAT LANDS WHERE THE
## GHOST SAID IT WOULD.
##
## The drift check is the important one. `SpawnMenu` never keeps a list of prop
## ids — it asks `Props` on every rebuild — and this scenario is what makes that
## a promise rather than a claim: it compares the ids the menu actually DREW
## against `Props.list_props()` in both directions, so a prop added to the
## library and not to the menu fails here, and so does a menu entry for a prop
## that no longer exists.

## Pinned on purpose: a prop that vanishes is a regression, and a prop that
## appears without a wave meaning it to is one too.
const LIBRARY_SIZE := 108


func run() -> void:
	await frames(4)
	var m := menu()
	var p := player()
	if not check("the spawn menu is in the scene", m != null):
		return

	# Look down at the plaza so the crosshair has ground under it.
	p.set_look(p.yaw, deg_to_rad(-27.0))
	await tap_q()
	await frames(2)
	check("the menu is open", m.is_open())
	check("the props tab is the one that opens", m.active_tab() == "props")

	# ------------------------------------------------- 1. the whole library ---
	var listed := m.listed_ids()
	var library := Props.list_props()
	# THE COUNT IS PINNED, and it moves only when a wave adds props ON PURPOSE.
	# 93 for eight family scripts; the construction wave's `props_build.py` added
	# fifteen (walls, openings, floors, stairs, ramps, a roof, a railing).
	check("the library is the %d props the brief describes" % LIBRARY_SIZE,
			library.size() == LIBRARY_SIZE,
			"Props.list_props() -> %d" % library.size())
	check("the props tab lists every prop in the library",
			listed.size() == library.size(),
			"menu drew %d tiles, library has %d" % [listed.size(), library.size()])

	var seen := {}
	var dupes := 0
	var strays := 0
	for id in listed:
		if seen.has(id):
			dupes += 1
		seen[id] = true
		if not Props.has_prop(id):
			strays += 1
			note("menu listed an id the registry does not have: %s" % id)
	check("no tile is drawn twice", dupes == 0, "%d duplicates" % dupes)
	check("every listed id is one Props.list_props() returns", strays == 0,
			"%d strays" % strays)

	var missing := PackedStringArray()
	for id in library:
		if not seen.has(id):
			missing.append(id)
	check("no prop in the library is missing from the menu", missing.is_empty(),
			"missing: %s" % ", ".join(missing) if not missing.is_empty() else "none")

	# ------------------------------------------------------ 2. the grouping ---
	var groups := m.listed_groups()
	check("the props are grouped, not one flat wall", groups.size() >= 8,
			"%d headings: %s" % [groups.size(), ", ".join(groups)])
	check("there is one heading per family in the library",
			groups.size() == Props.families().size(),
			"%d headings vs %d families" % [groups.size(), Props.families().size()])
	# ...and the tiles under a heading really are that family: walk the drawn
	# order and check every id belongs to the family whose heading it follows.
	var wrong := 0
	var fam_of_heading := {}
	for f in Props.families():
		fam_of_heading[_heading_for(f, m)] = f
	var current := ""
	for c in _walk(m):
		if c[0] == "group":
			current = String(fam_of_heading.get(c[1], ""))
		elif current != "":
			if String(Props.prop_meta(c[1]).get("family", "")) != current:
				wrong += 1
	check("every tile sits under its own family's heading", wrong == 0,
			"%d misfiled" % wrong)

	# -------------------------------------------------- 3. real thumbnails ----
	# §8 asks for tiles "auto-rendered from the actual models". Wait for the
	# render pool to drain, then prove the images are really pictures of
	# something and not 192x192 of nothing.
	var t := m.thumbs()
	var waited := 0.0
	while t.pending() > 0 and waited < 12.0:
		await wait(0.25)
		waited += 0.25
	note("thumbnails: %d ready, %d pending after %.1f s" % [t.ready_count(), t.pending(), waited])
	check("a thumbnail was rendered for every prop", t.ready_count() >= library.size(),
			"%d of %d" % [t.ready_count(), library.size()])
	var blank := 0
	var checked := 0
	for id in ["prop_crate_wood", "prop_barrel_plastic", "prop_sphere_metal",
			"prop_girder_metal", "prop_cone_traffic"]:
		var tex: Texture2D = t.prop_texture(id)
		if tex == null:
			blank += 1
			continue
		checked += 1
		var img := tex.get_image()
		var opaque := 0
		for y in range(0, img.get_height(), 4):
			for x in range(0, img.get_width(), 4):
				if img.get_pixel(x, y).a > 0.5:
					opaque += 1
		var frac := float(opaque) / float((img.get_width() / 4) * (img.get_height() / 4))
		note("%s thumbnail covers %.1f%% of its tile" % [id, frac * 100.0])
		if frac < 0.04:
			blank += 1
	check("the sampled thumbnails are pictures of a model, not empty frames",
			blank == 0 and checked == 5, "%d blank of %d" % [blank, checked])

	# Hard rule 4 applies to a thumbnail as much as to the yard: a 192x192
	# render of a steel drum will happily put a specular highlight at 255 and
	# then the menu contains pure white. Every thumbnail in the library, every
	# pixel, measured.
	var peak := 0.0
	var peak_id := ""
	for id in library:
		var tex2: Texture2D = t.prop_texture(id)
		if tex2 == null:
			continue
		var im := tex2.get_image()
		for y in range(0, im.get_height(), 2):
			for x in range(0, im.get_width(), 2):
				var c := im.get_pixel(x, y)
				if c.a < 0.5:
					continue
				var hi: float = maxf(maxf(c.r, c.g), c.b)
				if hi > peak:
					peak = hi
					peak_id = id
	note("brightest thumbnail pixel in the whole library: %.1f/255 (%s)"
			% [peak * 255.0, peak_id])
	check("no thumbnail breaks hard rule 4's #f2f3f0 ceiling", peak * 255.0 <= 243.5,
			"%.1f/255 on %s" % [peak * 255.0, peak_id])

	await shot("props_tab")

	# -------------------------------------------------------- 4. the filter ---
	await type_text("BARREL")
	await frames(3)
	var filtered := m.listed_ids()
	var off := 0
	for id in filtered:
		if not (id.contains("barrel") or String(Props.prop_meta(id).get("display_name", ""))
				.to_lower().contains("barrel")):
			off += 1
	check("typing filters the grid instantly", filtered.size() > 0
			and filtered.size() < listed.size(),
			"%d of %d tiles left" % [filtered.size(), listed.size()])
	check("everything the filter left really matches", off == 0, "%d off-target" % off)
	await shot("filtered_barrel")

	# ---- 4b. AND GETTING OUT OF IT IS ONE GESTURE ---------------------------
	# The player said it plainly: *"the typing bar should be easier to clear out
	# tbh."* Backspace-per-character still works and is checked below, but the
	# box now offers a clear pip and Escape, and both are checked on the drawn
	# geometry rather than by calling the handler.
	var cr := m.clear_rect()
	check("a filter with something in it offers a clear control",
			cr.size.x > 0.0, str(cr))
	check("...inside the panel, where the box is",
			m.panel_rect().encloses(cr) and m.filter_text() != "",
			"pip %s, panel %s" % [cr, m.panel_rect()])
	# A HIT TARGET, not a decoration: §8's UI is 25% bigger than it was and a
	# control you have to aim at is a control nobody uses.
	check("...and it is big enough to hit without aiming",
			cr.size.x >= 24.0 and cr.size.y >= 24.0,
			"%.1f x %.1f px" % [cr.size.x, cr.size.y])
	check("the box says how to clear it, in the live key's own name",
			m.clear_hint().contains(KeyNames.code_name(KEY_ESCAPE))
			and m.clear_hint() != "", m.clear_hint())
	await click_at(cr.get_center())
	await frames(3)
	check("ONE CLICK ON THE PIP EMPTIES THE BOX", m.filter_text() == "",
			"'%s'" % m.filter_text())
	check("...and the whole library comes back",
			m.listed_ids().size() == library.size(),
			"%d tiles" % m.listed_ids().size())
	check("...and the pip goes away with the text it cleared",
			m.clear_rect().size.x == 0.0, str(m.clear_rect()))
	await shot("filter_cleared")

	# ...and the same thing on Escape, which must clear BEFORE it closes.
	await type_text("girder")
	await frames(3)
	check("typed again", m.filter_text() == "girder", m.filter_text())
	await tap(KEY_ESCAPE)
	await frames(3)
	check("ESCAPE EMPTIES THE BOX FIRST", m.filter_text() == "" and m.is_open(),
			"filter='%s' open=%s" % [m.filter_text(), m.is_open()])
	check("...and the grid is whole again",
			m.listed_ids().size() == library.size(),
			"%d tiles" % m.listed_ids().size())
	await tap(KEY_ESCAPE)
	await frames(3)
	check("...and the NEXT Escape is the one that closes the panel",
			not m.is_open())
	await tap_q()
	await frames(3)

	# ---- 4c. EVERY BOUND LETTER IS STILL TYPEABLE ---------------------------
	# A previous wave found you could not type an `h` into this box, because `H`
	# opened the manual over the panel and ate the rest of the word. The panel
	# keys have since moved to H / K / T / O and B / L quicksave and quickload,
	# so this walks every letter the InputMap now claims and types it.
	var bound := PackedStringArray()
	for act in InputMap.get_actions():
		for ev in InputMap.action_get_events(act):
			if not (ev is InputEventKey):
				continue
			var code: int = (ev as InputEventKey).physical_keycode
			if code == 0:
				code = (ev as InputEventKey).keycode
			if code >= KEY_A and code <= KEY_Z:
				var ch := char(code).to_lower()
				if not bound.has(ch):
					bound.append(ch)
	note("letters currently bound to an action: %s" % [", ".join(bound)])
	var dropped := PackedStringArray()
	for ch in bound:
		m.clear_filter()
		await frames(2)
		await type_text(ch)
		await frames(2)
		if m.filter_text() != ch:
			dropped.append("%s -> '%s'" % [ch, m.filter_text()])
			note("    '%s' dropped: open=%s tab=%s name_focus=%s placing='%s' armed='%s'"
					% [ch, m.is_open(), m.active_tab(), m.name_focused(),
							m.placing_key(), m.armed_id()])
	check("every letter bound to an action can still be typed into the filter",
			dropped.is_empty(), "dropped: %s" % [", ".join(dropped)])
	m.clear_filter()
	await frames(3)

	# ...and Backspace, one character at a time, still does what it always did.
	await type_text("BARREL")
	await frames(3)
	for i in 6:
		await tap(KEY_BACKSPACE)
	await frames(3)
	check("clearing the filter brings the library back",
			m.listed_ids().size() == library.size(),
			"%d tiles" % m.listed_ids().size())

	check("the menu is still open after all that typing", m.is_open(),
			"open=%s placing='%s'" % [m.is_open(), m.placing_key()])
	check("...and nothing armed itself along the way", m.placing_key() == "",
			m.placing_key())

	# ------------------------------- 5. the ghost, then the click, then the ---
	#                                    prop, in that order and in that place
	var want := "prop_barrel_plastic"
	m.reveal(want)
	await frames(2)
	var r := m.tile_rect(want)
	if not check("the tile for %s is on screen" % want, r.size.x > 0.0
			and r.position.x > 0.0 and r.position.y > 0.0, str(r)):
		return
	await move_to(r.get_center())
	await frames(4)
	check("hovering a tile arms it", m.armed_id() == want, m.armed_id())
	check("the ghost preview appears BEFORE the click", m.ghost_visible())
	var ghost_at: Vector3 = m.ghost_transform().origin
	note("ghost sitting at %s" % ghost_at)
	check("the ghost is somewhere in front of the player, on the ground",
			ghost_at.distance_to(p.global_position) < 12.0 and ghost_at.y < 3.0,
			"%.2f m away, y=%.2f" % [ghost_at.distance_to(p.global_position), ghost_at.y])
	await shot("ghost_armed")

	var before := _tree.get_nodes_in_group("prop").size()
	await click_at(r.get_center())
	await frames(3)
	# THE CLICK ARMS IT; IT DOES NOT DROP IT. See SpawnMenu's decision 6 — the
	# ghost this scenario has been measuring for a year was always behind the
	# panel at the one moment it mattered, so the panel gets out of the way.
	check("clicking the tile shuts the panel and hands you the prop",
			not m.is_open() and m.placing_key() == want,
			"open=%s placing='%s'" % [m.is_open(), m.placing_key()])
	check("...and NOTHING has been spawned yet",
			_tree.get_nodes_in_group("prop").size() == before,
			"%d -> %d" % [before, _tree.get_nodes_in_group("prop").size()])
	check("...but the ghost of that exact prop is standing in the world",
			m.ghost_visible() and m.armed_id() == want,
			"visible=%s armed=%s" % [m.ghost_visible(), m.armed_id()])
	check("...and there is a line on screen saying what to do with it",
			m.place_hud_visible())
	# THE FRAME THE PLAYER ASKED FOR: the ghost in the world, panel shut.
	await shot("armed_ghost_no_panel")

	# ...AND IT FOLLOWS THE CROSSHAIR. Turn, and the ghost has to come with you.
	var was_at := m.ghost_transform().origin
	p.set_look(p.yaw + deg_to_rad(35.0), p.pitch)
	await frames(5)
	var now_at := m.ghost_transform().origin
	check("the ghost follows the crosshair with the panel shut",
			now_at.distance_to(was_at) > 0.5,
			"moved %.2f m when the view turned" % now_at.distance_to(was_at))
	p.set_look(p.yaw - deg_to_rad(35.0), p.pitch)
	await frames(5)
	ghost_at = m.ghost_transform().origin

	await world_click(MOUSE_BUTTON_LEFT)
	await frames(3)
	var after := _tree.get_nodes_in_group("prop")
	check("the placing click spawns exactly one prop", after.size() == before + 1,
			"%d -> %d" % [before, after.size()])
	check("...and it stays armed so you can lay another",
			m.placing_key() == want and m.placed_count() == 1,
			"placing='%s' placed=%d" % [m.placing_key(), m.placed_count()])
	var made: RigidBody3D = null
	for b in after:
		if b.get_meta("prop_id", "") == want:
			made = b
	if not check("...and it is the prop that was clicked", made != null, want):
		return
	check_vec_near("the prop appears where the ghost was", made.global_position,
			ghost_at, 0.06)
	var settled := await settle([made], 6.0)
	check("the spawned prop settles under real physics", settled)
	check("it comes to rest where the ghost was standing, not somewhere else",
			Vector2(made.global_position.x - ghost_at.x,
					made.global_position.z - ghost_at.z).length() < 0.5,
			"drifted %.3f m horizontally while settling"
			% Vector2(made.global_position.x - ghost_at.x,
					made.global_position.z - ghost_at.z).length())
	await shot("spawned")

	# ---- 5b. AND IT IS UNDONE EXACTLY AS A SPAWNED PROP ALWAYS WAS ---------
	# The placement goes through `Props.spawn()` and nothing else, so the undo
	# stack cannot tell a placed prop from one the old click dropped. Proved
	# rather than argued: one entry, one press of Z, gone.
	var depth := Sandbox.undo_depth()
	var n_before := _tree.get_nodes_in_group("prop").size()
	await world_click(MOUSE_BUTTON_LEFT)
	await frames(4)
	check("a second placing click is ONE more undo step",
			Sandbox.undo_depth() == depth + 1,
			"%d -> %d: %s" % [depth, Sandbox.undo_depth(), Sandbox.undo_labels()])
	check("...and one more prop", _tree.get_nodes_in_group("prop").size() == n_before + 1,
			"%d -> %d" % [n_before, _tree.get_nodes_in_group("prop").size()])
	await tap(KEY_Z)
	await frames(6)
	check("ONE PRESS OF Z TAKES A PLACED PROP BACK OFF",
			_tree.get_nodes_in_group("prop").size() == n_before
			and Sandbox.undo_depth() == depth,
			"%d props, depth %d" % [_tree.get_nodes_in_group("prop").size(),
					Sandbox.undo_depth()])

	# RMB puts the armed prop away and hands the left button back.
	await world_click(MOUSE_BUTTON_RIGHT)
	await frames(4)
	check("RMB cancels the placement", m.placing_key() == ""
			and not m.place_hud_visible(),
			"placing='%s' hud=%s" % [m.placing_key(), m.place_hud_visible()])
	check("...and the ghost is gone with it", not m.ghost_visible())
	var n_after_cancel := _tree.get_nodes_in_group("prop").size()
	await world_click(MOUSE_BUTTON_LEFT)
	await frames(4)
	check("...so a click in the yard no longer places anything",
			_tree.get_nodes_in_group("prop").size() == n_after_cancel,
			"%d -> %d" % [n_after_cancel, _tree.get_nodes_in_group("prop").size()])

	# Clicking the well between tiles must do nothing at all.
	await tap_q()
	await frames(3)
	check("the menu is open again", m.is_open())
	var n0 := _tree.get_nodes_in_group("prop").size()
	await click_at(Vector2(m.panel_rect().position.x + 210.0, m.panel_rect().end.y - 60.0))
	await frames(2)
	check("clicking empty grid space spawns nothing",
			_tree.get_nodes_in_group("prop").size() == n0)
	check("...and arms nothing", m.placing_key() == "", m.placing_key())

	# ------------------------------------------ 6. the OTHER tabs, honestly ---
	# THIS USED TO CHECK ALL FOUR NON-PROP TABS FOR EMPTINESS, and it was right
	# when it was written: no wave had filled any of them, and the menu's job was
	# to say so rather than to draw tiles that spawn nothing. THREE of them have
	# since been filled — the ragdoll in its three outfits, the four entities,
	# and (the NPC wave) the wandering civilian and the hostile drone, all
	# through `SpawnCatalog.add()` — so the honest version of this check is per
	# tab: only Saves still has nothing behind it and must still admit it, while
	# Ragdolls, Entities and NPCs must now be NON-empty. What they contain, and
	# that clicking a tile really spawns it, belongs to
	# `spawn_menu_spawnables.gd`; all that is asserted here is that the menu and
	# `SpawnCatalog` agree with each other, tab by tab, whichever way round.
	#
	# THE NPCs LINE WAS THE LAST STALE ONE and it read `registered == 0` against
	# 2. Note what it did NOT say: the tab was never drawing anything it could
	# not spawn — `listed_ids()` and `SpawnCatalog.count()` have agreed the whole
	# time, and that IS the check above, green throughout. What was stale was the
	# claim that the right number is zero.
	for tab in ["ragdolls", "entities", "npcs", "saves"]:
		var tr := m.tab_rect(tab)
		if not check("the %s tab has a row to click" % tab, tr.size.x > 0.0):
			continue
		await click_at(tr.get_center())
		await frames(3)
		check("the %s tab opens" % tab, m.active_tab() == tab, m.active_tab())
		var registered := SpawnCatalog.count(tab)
		check("the %s tab draws exactly what is registered for it" % tab,
				m.listed_ids().size() == registered,
				"%d tiles drawn, %d registered"
				% [m.listed_ids().size(), registered])
		if tab in ["ragdolls", "entities", "npcs"]:
			check("...and the %s tab is no longer empty" % tab, registered > 0,
					"%d registered" % registered)
		else:
			check("...and the %s tab shows nothing it cannot actually spawn" % tab,
					registered == 0 and m.listed_ids().is_empty(),
					"%d registered" % registered)
	await shot("empty_tab_npcs")

	await key(KEY_Q, true)
	await key(KEY_Q, false)
	await frames(2)
	check("the menu closes again", not m.is_open())


## The heading text the menu draws for a family, derived the same way the menu
## does - so this scenario cannot pass by hard-coding the labels.
func _heading_for(family: String, m: SpawnMenu) -> String:
	return String(SpawnMenu.FAMILY_LABEL.get(family, family.capitalize())).to_upper()


## The drawn order as [kind, text-or-id] pairs.
func _walk(m: SpawnMenu) -> Array:
	var out: Array = []
	var ids := m.listed_ids()
	var groups := m.listed_groups()
	# listed_ids()/listed_groups() each preserve draw order; interleave them by
	# walking the families in the order the menu draws them.
	var gi := 0
	var ii := 0
	for g in groups:
		out.append(["group", g])
		var fam := ""
		for f in Props.families():
			if _heading_for(f, m) == g:
				fam = f
		var n := Props.props_in_family(fam).size()
		for k in n:
			if ii < ids.size():
				out.append(["tile", ids[ii]])
				ii += 1
		gi += 1
	return out
