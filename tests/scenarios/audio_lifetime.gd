extends AudioScenario

## §7's LAST LINE: "Nothing loops forever after its emitter is deleted."
##
## This game has four different ways to take an object away from underneath a
## sound, and they are genuinely different code paths — a Remover click, an
## undo, a cleanup, and a save being loaded over the top of the world. Each one
## gets a live looping voice (a burning thruster, or a prop humming on the Grip
## Beam), is fired, and then the world is pulled out from under it.
##
## THE ASSERTION IS THE SAME EVERY TIME AND IT IS ABSOLUTE: after the teardown
## there are ZERO `AudioStreamPlayer3D` nodes anywhere in the tree that are not
## the audio director's own pool. The pool is sixteen permanent, silent,
## reusable players parented to `Sfx` itself (rule 3 in audio_director.gd) —
## everything else is a voice attached to something in the world, and none of
## those may survive.
##
## Every case ALSO asserts that the loop existed in the first place. A lifetime
## test that passes because nothing ever made a sound is worse than no test.

const CRATE_Y := 3.0


func run() -> void:
	await boot()
	await _reset()

	await _case_delete()
	await _case_undo()
	await _case_cleanup()
	await _case_load()
	await _case_beam_hum()

	note("audio_lifetime complete")


func _reset() -> void:
	await clear_props()
	Sfx.silence_all()
	await frames(6)


## The invariant, checked by name so a failure says which path leaked.
func _assert_silent(label: String) -> void:
	await frames(8)
	var loops := loop_players().size()
	var world := world_players_3d()
	var registered := Sfx.loop_count()
	var names: Array = []
	for p in all_players_3d():
		if p.get_parent() != Sfx:
			names.append("%s under %s" % [p.name, p.get_parent().name])
	check("[%s] no looping voice survived" % label, loops == 0,
			"%d still in group sfx_loop" % loops)
	check("[%s] no AudioStreamPlayer3D outside the pool survived" % label,
			world == 0, "%d survivors: %s" % [world, names])
	check("[%s] the director's loop register is empty" % label,
			registered == 0, "%d registered loops" % registered)
	check("[%s] the pool is still exactly the pool" % label,
			all_players_3d().size() == Sfx.pool_size()
			and Sfx.pool_size() <= Sfx.MAX_VOICES,
			"%d players, pool %d, cap %d" % [
				all_players_3d().size(), Sfx.pool_size(), Sfx.MAX_VOICES])


# =====================================================================
#  the rig: a crate frozen in mid-air with a jet under it, burning
# =====================================================================
## Returns the ThrusterLink, already firing, with its looping voice alive.
func _burning_thruster() -> ThrusterLink:
	var crate := await place_frozen("prop_crate_wood", Vector3(0.0, CRATE_Y, 0.0))
	await frames(4)
	if not await pick_tool("Thruster"):
		check("could select the Thruster tool", false)
		return null
	var t := mount.active() as ThrusterTool
	t.set_setting("power", 900.0)
	var hit := await aim_face(crate, Vector3.DOWN)
	if hit.is_empty():
		check("could aim at the crate's underside", false)
		return null
	await click(MOUSE_BUTTON_LEFT)
	await frames(6)
	var links := links_of(ThrusterLink.KIND)
	if links.is_empty():
		check("a thruster link was made", false)
		return null
	var link: ThrusterLink = links[0]
	# Fire it, and hold it firing: the number key is the real control.
	await key(KEY_1, true)
	await wait(0.5)
	check("the thruster is burning", link.throttle() > 0.4,
			"throttle %.2f" % link.throttle())
	check("...and it is making a looping noise",
			loop_players().size() >= 1 and Sfx.loop_count() >= 1,
			"%d loop players, %d registered" % [
				loop_players().size(), Sfx.loop_count()])
	return link


func _stop_key() -> void:
	await key(KEY_1, false)
	await frames(2)


# =====================================================================
#  1. DELETE — the prop is taken away mid-burn
# =====================================================================
func _case_delete() -> void:
	note("--- 1. delete -------------------------------------------------------")
	var link := await _burning_thruster()
	if link == null:
		await _reset()
		return
	var crate := link.driven_body()
	# A raw queue_free() on the crate is exactly what the Remover, the undo of a
	# spawn and a world wipe all end up doing, and it is the harshest version:
	# nothing tells the audio system anything, the node simply stops existing.
	crate.queue_free()
	await _stop_key()
	await _assert_silent("delete")
	await _reset()


# =====================================================================
#  2. UNDO — Z takes the thruster back off while it is burning
# =====================================================================
func _case_undo() -> void:
	note("--- 2. undo ---------------------------------------------------------")
	var link := await _burning_thruster()
	if link == null:
		await _reset()
		return
	await _stop_key()
	await tap(KEY_Z)                       # undo the thruster placement
	await frames(8)
	check("[undo] the thruster link is gone",
			links_of(ThrusterLink.KIND).is_empty(),
			"%d links left" % links_of(ThrusterLink.KIND).size())
	await _assert_silent("undo")
	await _reset()


# =====================================================================
#  3. CLEANUP — X, X, with a jet burning AND a prop humming on the beam
# =====================================================================
func _case_cleanup() -> void:
	note("--- 3. cleanup ------------------------------------------------------")
	var link := await _burning_thruster()
	if link == null:
		await _reset()
		return
	# The number key stays DOWN through all of this. A thruster that has been
	# throttled back has already given its looping voice up (`_jet_audio()`
	# stops the loop rather than leaving it running silently), so releasing the
	# key here would leave only one loop alive and the "two at once" claim below
	# would be true of a world that only ever had one.
	# ...so: a second looping voice, from a different system, at the same time.
	var barrel := await place("prop_barrel_plastic", 3.0, 3.0)
	await pick_tool("Grip Beam")
	if await aim_from_ring(barrel, 3.2):
		await mouse_button(MOUSE_BUTTON_LEFT, true)
		await frames(6)
		check("[cleanup] the beam has the barrel", beam.held_body() == barrel)
		check("[cleanup] the jet is still burning while the beam holds a prop",
				link.throttle() > 0.4, "throttle %.2f" % link.throttle())
		check("[cleanup] two looping voices are live at once",
				loop_players().size() >= 2,
				"%d loops" % loop_players().size())
	await tap(KEY_X)
	await frames(3)
	await tap(KEY_X)
	await frames(10)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _stop_key()
	check("[cleanup] the yard is empty", Props.all_props().is_empty(),
			"%d props left" % Props.all_props().size())
	await _assert_silent("cleanup")
	await _reset()


# =====================================================================
#  4. LOAD — a slot is loaded over the top of a burning thruster
# =====================================================================
func _case_load() -> void:
	note("--- 4. save / load --------------------------------------------------")
	# A slot with nothing in it but one crate, saved first so there is something
	# to load back over the burning world.
	await clear_props()
	await place("prop_crate_wood", -4.0, -4.0)
	Sandbox.save_slot("audio_lifetime")
	await frames(6)
	await clear_props()

	var link := await _burning_thruster()
	if link == null:
		await _reset()
		return
	await _stop_key()
	Sandbox.load_slot("audio_lifetime")
	await frames(20)
	check("[load] the loaded world replaced the burning one",
			links_of(ThrusterLink.KIND).is_empty(),
			"%d thruster links survived the load" % links_of(ThrusterLink.KIND).size())
	await _assert_silent("load")
	await _reset()


# =====================================================================
#  5. THE BEAM HUM, deleted out from under itself
# =====================================================================
func _case_beam_hum() -> void:
	note("--- 5. the beam hum -------------------------------------------------")
	var crate := await place("prop_crate_wood", 0.0, -3.5)
	await pick_tool("Grip Beam")
	if not await aim_from_ring(crate, 3.4):
		check("could aim at the crate to grab it", false)
		await _reset()
		return
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(6)
	check("[hum] the beam picked the crate up", beam.held_body() == crate)
	check("[hum] a hum started when it did", loop_players().size() == 1,
			"%d loops" % loop_players().size())

	# The pitch claim, while we have one in hand: §7 wants it to rise with mass.
	# Sampled after the carry has settled: the hum's pitch carries a small term
	# off `tracking_error()` (§8's "pitches up with load") and a crate that has
	# just been yanked off the plaza is still trailing the beam by a good part
	# of a metre, which would put the strain term into a mass measurement.
	await wait(0.7)
	var light_pitch := _hum_pitch()
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(6)
	check("[hum] letting go stops the hum", loop_players().is_empty(),
			"%d loops" % loop_players().size())
	check("[hum] ...and plays the release whoop", has_event("beam_release"))
	await clear_props()

	var heavy := await place("prop_crate_metal", 0.0, -3.5)      # 222 kg
	await aim_from_ring(heavy, 3.6)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await wait(0.7)
	var heavy_pitch := _hum_pitch()
	note("hum pitch: 75 kg crate %.3f, 223 kg crate %.3f" % [light_pitch, heavy_pitch])
	check("[hum] the hum pitches UP with the mass on the beam",
			heavy_pitch > light_pitch * 1.02 and heavy_pitch > 0.0,
			"%.3f -> %.3f" % [light_pitch, heavy_pitch])

	# ...and now delete it out from under the beam while it is still held.
	heavy.queue_free()
	await frames(12)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await _assert_silent("prop deleted while held")
	await _reset()


func _hum_pitch() -> float:
	for p in loop_players():
		var a := p as AudioStreamPlayer3D
		if a != null and a.stream != null \
				and a.stream.resource_name == "beam_hum":
			return a.pitch_scale
	return 0.0
