extends EntityScenario

## THE RADIO — spawns, is an honest physics prop, switches on and off with E,
## and you can SEE which it is.

var _radio: RigidBody3D


func run() -> void:
	await boot()
	await _test_spawn()
	await _test_switch()
	await _test_it_is_a_prop_too()
	await clear_made()
	note("entity_radio complete")


func _test_spawn() -> void:
	note("--- 1. it spawns, with honest physics metadata ----------------------")
	_radio = await place("ent_radio", Vector3(2.0, PLAZA, 4.0), 200.0)
	check("a radio spawns", _radio != null)
	if _radio == null:
		return
	var m := SandboxEntity.meta("ent_radio")
	note("    %.2f kg, %s, %d tris, collision %s"
			% [_radio.mass, m["material"], int(m["tris"]),
			(m["collision"] as Dictionary)["shape"]])
	check("...with a mass derived from its own volume, not typed in",
			_radio.mass > 0.5 and _radio.mass < 12.0, "%.3f kg" % _radio.mass)
	check("...a physics material that agrees with what it looks like",
			String(m["material"]) == "plastic", "%s" % m["material"])
	check("...and a collision shape", _radio.get_node_or_null("col") != null)
	check("it is in group prop, so every existing tool works on it",
			_radio.is_in_group("prop"))
	check("...and in group sandbox_entity, so the E handler can find it",
			_radio.is_in_group(SandboxEntity.GROUP))
	check("it carries its behaviour", SandboxEntity.logic(_radio) is EntityRadio)
	var settled := await settle([_radio], 6.0)
	check("it settles on the plaza", settled)
	check("...the right way up and not sunk into it",
			_radio.global_position.y > PLAZA and _radio.global_position.y < PLAZA + 0.5,
			"y=%.3f" % _radio.global_position.y)


func _test_switch() -> void:
	note("--- 2. E switches it on, and the dial says so -----------------------")
	var logic := SandboxEntity.logic(_radio) as EntityRadio
	check("it starts switched off", not logic.on)
	var got := await walk_to(_radio, 1.2)
	check("a viewpoint exists with the radio under the crosshair", got)
	if not got:
		return
	var hud := interact()
	check("the interaction handler exists", hud != null)
	await frames(3)
	check("...and it offers to switch the radio on",
			hud != null and hud.prompt_text() == "SWITCH ON",
			"prompt=%s" % (hud.prompt_text() if hud else "-"))
	await shot("prompt_off")

	# THE DIAL, ON PIXELS. The camera does not move between the two reads and
	# the radio is asleep, so the only thing that can change is the dial.
	# The exact point the export published as the on/off tell - see the note in
	# tools/blender/entity_props.py. Guessing it lands on the case.
	var tell: Array = SandboxEntity.meta("ent_radio")["tell_at"]
	var dial: Vector3 = _radio.global_transform * Vector3(
			float(tell[0]), float(tell[1]), float(tell[2]))
	var before := await point_colour(dial)
	await press_use()
	check("E switched it on", logic.on)
	check("...and the prompt changed to match",
			hud.prompt_text() == "SWITCH OFF", "prompt=%s" % hud.prompt_text())
	await frames(3)
	var after := await point_colour(dial)
	note("    the tuning dial read %s off, %s on" % [hexof(before), hexof(after)])
	var lift := luma(after) - luma(before)
	check("hard rule 6: the dial is visibly lit when the radio is on",
			lift > 0.05, "luminance moved %+.4f" % lift)
	check("...without going past §2.4's brightest value",
			after.r8 <= 246 and after.g8 <= 246 and after.b8 <= 246,
			"brightest channel %d" % maxi(maxi(after.r8, after.g8), after.b8))
	await shot("switched_on")

	await press_use()
	check("E switches it off again", not logic.on)
	await frames(3)
	var off_again := await point_colour(dial)
	note("    and back to %s" % hexof(off_again))
	check("...and the dial goes dark again",
			luma(off_again) < luma(after) - 0.03,
			"%.4f against %.4f lit" % [luma(off_again), luma(after)])


func _test_it_is_a_prop_too() -> void:
	note("--- 3. it is a physics prop like everything else --------------------")
	var logic := SandboxEntity.logic(_radio) as EntityRadio
	logic.set_on(true)
	var before := _radio.global_position
	_radio.sleeping = false
	# THROWN, NOT LOBBED STRAIGHT UP. The first version of this pushed the radio
	# along +Y only, and a body launched straight up off a flat plaza lands where
	# it took off from: it measured 0.003 m of travel and correctly failed a
	# check that was asking whether the thing moves. A throw has a sideways
	# component, which is also what "somewhere else" means to a player.
	_radio.apply_central_impulse(Vector3(2.6, 3.2, -1.4) * _radio.mass)
	await wait(0.35)
	await shot("thrown")
	var landed := await settle([_radio], 8.0)
	check("a radio you throw comes down again", landed)
	check("...somewhere else", before.distance_to(_radio.global_position) > 0.05,
			"it moved %.3f m" % before.distance_to(_radio.global_position))
	check("...and it is still switched on afterwards", logic.on)
	check("nothing about it went NaN",
			is_finite(_radio.global_position.x) and is_finite(_radio.global_position.y))
