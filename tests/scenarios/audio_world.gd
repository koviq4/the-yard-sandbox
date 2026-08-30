extends AudioScenario

## THE PARTS OF §7 AND §8 THAT ARE NOT THE MULTI-TOOL, THE IMPACTS OR THE
## LIFETIME GUARANTEE — i.e. everything the other four audio scenarios leave
## uncovered.
##
##   * **"Thruster: looping filtered noise, volume tracking throttle."** The
##     tracking is the claim, and it is the one thing a static analysis of the
##     buffer cannot see. So the jet is spooled up for real off its number key
##     and (throttle, volume, pitch) is sampled every frame on the way up: the
##     volume must be MONOTONE in the throttle, must span a range worth having,
##     and must be LINEAR in it — checked against a line fitted through the
##     first and last sample, so no constant from `thruster_link.gd` is copied
##     into this file and a re-tuned curve does not silently pass.
##   * **"Balloon: a rubbery squeak on spawn and on collision."** Both halves,
##     with the collision driven by a real contact at a real speed. The balloon
##     is the one body in the game that OVERRIDES its material's impact voice
##     (its shell is `rubber`, like a tyre, and a tyre thump is not a squeak),
##     so the override itself is asserted as well as its effect.
##   * **§8's "soft UI ticks"**, on both menus, driven off Q and C, plus the
##     undo tick on Z — and the two properties that make a tick a tick: it is
##     SHORT, it is QUIETER than everything else in the bank, and it is NOT
##     positional (a menu is not somewhere in the yard, so it must not come out
##     of an `AudioStreamPlayer3D`).

const CRATE := "prop_crate_wood"


func run() -> void:
	await boot()
	await _t1_ui_waveforms()
	await _t2_ui_driven()
	await _t3_thruster_tracks_throttle()
	await _t4_balloon()
	note("audio_world complete")


# =====================================================================
#  1. what a "soft UI tick" has to be, measured
# =====================================================================
const UI_KEYS := ["ui_tick", "ui_open", "ui_close", "ui_spawn"]

func _t1_ui_waveforms() -> void:
	note("--- 1. the UI ticks, as waveforms -----------------------------------")
	var loudest_ui := 0.0
	var longest_ui := 0.0
	for k in UI_KEYS:
		var a := analyse(String(k))
		note("%-10s %s" % [k, fmt(a)])
		loudest_ui = maxf(loudest_ui, float(a["peak"]))
		longest_ui = maxf(longest_ui, float(a["dur"]))
	check("every UI tick is short", longest_ui <= 0.12,
			"longest %.3f s" % longest_ui)
	# The whole bank is normalised, so "soft" cannot be a mixing note here — it
	# has to be in the buffer, and it is: `_ui()` normalises to 0.72 where
	# everything else goes to 0.94.
	var loudest_other := 0.0
	for k in AudioBank.KNOWN:
		if UI_KEYS.has(String(k)):
			continue
		loudest_other = maxf(loudest_other, float(analyse(String(k))["peak"]))
	check("...and softer in the buffer than anything else in the bank",
			loudest_ui < loudest_other - 0.05,
			"UI peaks at %.3f, the rest at %.3f" % [loudest_ui, loudest_other])
	var same: Array = []
	for i in UI_KEYS.size():
		for j in range(i + 1, UI_KEYS.size()):
			if AudioBank.stream(String(UI_KEYS[i])).data \
					== AudioBank.stream(String(UI_KEYS[j])).data:
				same.append("%s==%s" % [UI_KEYS[i], UI_KEYS[j]])
	check("no two UI ticks are the same sound", same.is_empty(), "%s" % [same])
	# open goes up, close comes back down — the pair a player learns without
	# being told which is which.
	var op := _slope("ui_open")
	var cl := _slope("ui_close")
	note("ui_open %.0f -> %.0f Hz, ui_close %.0f -> %.0f Hz" % [op[0], op[1], cl[0], cl[1]])
	check("ui_open rises and ui_close falls",
			op[1] > op[0] * 1.10 and cl[1] < cl[0] * 0.90,
			"open %.0f->%.0f, close %.0f->%.0f" % [op[0], op[1], cl[0], cl[1]])


func _slope(key: String) -> Array:
	var b := AudioBank.pcm(key)
	var n := b.size()
	return [float(analyse_buf(b.slice(0, n / 3))["brightness"]),
			float(analyse_buf(b.slice(n * 2 / 3, n))["brightness"])]


# =====================================================================
#  2. the menus, driven
# =====================================================================
func _t2_ui_driven() -> void:
	note("--- 2. the menus, on Q and C ----------------------------------------")
	await clear_props()
	await frames(4)

	# --- the spawn menu, press-and-hold ---
	arm()
	await key(KEY_Q, true)
	await wait(0.45)
	var opened := events_of("ui").size()
	check("holding Q ticks the spawn menu open", has_event("ui_open"),
			"%d ui events" % opened)
	check("...and the tick came out of a NON-positional player",
			_ui_players() > 0 and _positional_ui() == 0,
			"%d plain players, %d 3D" % [_ui_players(), _positional_ui()])

	# --- letting go of a HELD key closes it, and that ticks too ---
	# Taken BEFORE the tile click now: clicking a tile arms a placement and
	# shuts the panel itself (SpawnMenu's decision 6), so the release that used
	# to close the menu has nothing left to close.
	# ...AND THE KEY HAS TO HAVE BEEN HELD PAST `SpawnMenu.STICKY_HOLD` (0.70 s)
	# for the release to BE the hold gesture. The 0.45 s above is a TAP now,
	# which latches the panel open and ticks nothing.
	await wait(SpawnMenu.STICKY_HOLD)
	arm()
	await key(KEY_Q, false)
	await frames(6)
	check("letting Q go ticks it closed", has_event("ui_close"),
			"ui events: %s" % [_keys_of(events_of("ui"))])

	# --- and a real tile click, then the click that puts it down ---
	await key(KEY_Q, true)
	await frames(2)
	await key(KEY_Q, false)
	await frames(4)
	var menu := _spawn_menu()
	if menu != null and menu.is_open():
		menu.reveal(CRATE)
		await frames(4)
		var r := menu.tile_rect(CRATE)
		if r.size.x > 0.0:
			await _click_at(r.position + r.size * 0.5)
			await frames(6)
			arm()
			var before := Props.all_props().size()
			await _world_click(MOUSE_BUTTON_LEFT)
			await frames(6)
			check("clicking a tile then placing it really spawned a prop",
					Props.all_props().size() == before + 1,
					"%d -> %d props" % [before, Props.all_props().size()])
			check("...and it ticked", has_event("ui_spawn"),
					"ui events: %s" % [_keys_of(events_of("ui"))])
			await _world_click(MOUSE_BUTTON_RIGHT)
			await frames(4)
		else:
			check("the wooden crate's tile is on screen", false, "%s" % r)
	else:
		check("the spawn menu opened", false)

	# --- the context menu, on C ---
	# `ContextMenu.open()` REFUSES TO OPEN ON NOTHING, so the crosshair has to be
	# demonstrably on the crate before C is pressed or this measures the refusal
	# rather than the tick. aim_from_ring() walks viewpoints until it is.
	await clear_props()
	var crate := await place(CRATE, 0.0, -3.0)
	var aimed := await aim_from_ring(crate, 3.4)
	check("the crosshair is on the crate before C", aimed
			and prop_under_crosshair() == crate,
			"crosshair on %s" % [prop_under_crosshair()])
	var cm := Sandbox.context_menu()
	arm()
	await tap(KEY_C)
	await frames(8)
	check("C opens the context menu", cm != null and cm.is_open(),
			"open=%s" % [cm != null and cm.is_open()])
	check("...and ticks", has_event("ui_open"),
			"ui events: %s" % [_keys_of(events_of("ui"))])
	arm()
	await tap(KEY_C)
	await frames(8)
	check("C again closes it", cm != null and not cm.is_open(),
			"open=%s" % [cm != null and cm.is_open()])
	check("...and ticks it closed", has_event("ui_close"),
			"ui events: %s" % [_keys_of(events_of("ui"))])

	# --- the undo tick ---
	check("there is something on the undo stack to tick for",
			Sandbox.undo_depth() > 0, "%d deep" % Sandbox.undo_depth())
	arm()
	await tap(KEY_Z)
	await frames(8)
	check("Z ticks", has_event("ui_tick"),
			"ui events: %s" % [_keys_of(events_of("ui"))])

	check("the UI never took a positional voice",
			_positional_ui() == 0, "%d 3D UI voices" % _positional_ui())
	check("...and the UI player pool is small and bounded",
			_ui_players() > 0 and _ui_players() <= 4,
			"%d plain AudioStreamPlayers" % _ui_players())
	await clear_props()


func _spawn_menu() -> SpawnMenu:
	var scene := _tree.current_scene
	return scene.get_node_or_null("SpawnMenu") as SpawnMenu if scene != null else null


## A click at a screen POSITION. `Scenario.click()` always fires at the centre
## of the screen, which is right for a tool and useless for a menu tile.
func _click_at(pos: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = pos
	m.global_position = pos
	Input.parse_input_event(m)
	await frames(2)
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		Input.parse_input_event(e)
		await frames(1)
	await frames(2)


## A click of a mouse button with the menu SHUT: the placement gesture.
func _world_click(button: MouseButton) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = pressed
		e.position = _tree.root.get_visible_rect().size * 0.5
		e.global_position = e.position
		Input.parse_input_event(e)
		await frames(1)
	await frames(2)


## Plain (non-positional) players hanging off the director — the UI pool.
func _ui_players() -> int:
	var n := 0
	for c in Sfx.get_children():
		if c is AudioStreamPlayer:
			n += 1
	return n


## Any UI stream that got played through a 3D voice would be a bug: it would be
## somewhere in the yard, and a menu is not.
func _positional_ui() -> int:
	var n := 0
	for p in all_players_3d():
		var a := p as AudioStreamPlayer3D
		if a != null and a.stream != null and UI_KEYS.has(String(a.stream.resource_name)):
			n += 1
	return n


func _keys_of(evs: Array) -> Array:
	var out: Array = []
	for e in evs:
		out.append(String((e as Dictionary).get("key", "")))
	return out


# =====================================================================
#  3. "volume tracking throttle"
# =====================================================================
func _t3_thruster_tracks_throttle() -> void:
	note("--- 3. the thruster's loop tracks the throttle -----------------------")
	await clear_props()
	var crate := await place_frozen(CRATE, Vector3(0.0, 3.0, 0.0))
	await frames(4)
	if not await pick_tool("Thruster"):
		check("could select the Thruster tool", false, mount.active_name())
		return
	var t := mount.active() as ThrusterTool
	t.set_setting("power", 900.0)
	var hit := await aim_face(crate, Vector3.DOWN)
	if hit.is_empty():
		check("could aim at the crate's underside", false)
		return
	await click(MOUSE_BUTTON_LEFT)
	await frames(6)
	var links := links_of(ThrusterLink.KIND)
	if not check("a thruster went on", not links.is_empty()):
		return
	var link: ThrusterLink = links[0]

	# --- spool up, sampling every frame -------------------------------------
	#
	# SAMPLED ONE FRAME BEHIND, AND THAT IS NOT A FUDGE. `_throttle` advances in
	# `ThrusterLink._physics_process()`; the voice's level is written in
	# `_process()`, from whatever the throttle was when it ran. So the level a
	# frame carries belongs to the throttle at the START of that frame, and
	# pairing it with the throttle read at the END measures Godot's frame
	# ordering instead of the audio — worth 3.3 dB here, because SPOOL_UP is
	# 9.0/s and one frame is a seventh of the whole ramp.
	var pairs: Array = []          # [throttle, volume_db, pitch]
	await key(KEY_1, true)
	var prev := link.throttle()
	for _f in 90:
		await frames(1)
		var p := _jet_player()
		if p != null and prev > 0.01:
			pairs.append([prev, p.volume_db, p.pitch_scale])
		prev = link.throttle()
		if prev > 0.9995:
			break
	await frames(2)
	var final_p := _jet_player()
	if final_p != null:
		pairs.append([link.throttle(), final_p.volume_db, final_p.pitch_scale])
	var table: Array = []
	for s in pairs:
		table.append("%.3f:%.2fdB" % [s[0], s[1]])
	note("throttle -> volume, frame by frame: %s" % ", ".join(PackedStringArray(table)))

	# SPOOL_UP is 9.0/s, so the whole ramp is 0.11 s — seven frames at 60 Hz, and
	# there is no more resolution to be had than one sample per frame.
	check("the jet spooled up and was audible the whole way", pairs.size() >= 5,
			"%d samples" % pairs.size())
	if pairs.size() < 5:
		await key(KEY_1, false)
		return

	var lo: Array = pairs[0]
	var hi: Array = pairs[pairs.size() - 1]
	note("throttle %.3f -> %.3f, volume %.2f -> %.2f dB, pitch %.3f -> %.3f over %d samples" % [
			lo[0], hi[0], lo[1], hi[1], lo[2], hi[2], pairs.size()])

	var backwards := 0
	for i in range(1, pairs.size()):
		if float(pairs[i][0]) > float(pairs[i - 1][0]) + 1e-4 \
				and float(pairs[i][1]) < float(pairs[i - 1][1]) - 0.01:
			backwards += 1
	check("the jet never gets quieter as the throttle rises", backwards == 0,
			"%d samples went the wrong way" % backwards)
	check("...over the whole of the throttle's range, not a sliver of it",
			float(hi[0]) - float(lo[0]) > 0.6,
			"throttle swept %.3f -> %.3f" % [lo[0], hi[0]])
	check("...and the range is worth having, not a token fade",
			float(hi[1]) - float(lo[1]) > 15.0,
			"%.2f dB of travel" % (float(hi[1]) - float(lo[1])))

	# LINEAR in the throttle, fitted through the two ends. No constant from
	# thruster_link.gd is copied here: the line is the game's own endpoints, and
	# what is being asserted is that everything between them lies ON it.
	var worst := 0.0
	for s in pairs:
		var u := (float(s[0]) - float(lo[0])) / maxf(float(hi[0]) - float(lo[0]), 1e-6)
		worst = maxf(worst, absf(float(s[1]) - lerpf(float(lo[1]), float(hi[1]), u)))
	check("the volume is LINEAR in the throttle, not a step", worst < 1.0,
			"worst departure from the fitted line %.3f dB" % worst)
	check("...and the pitch rises with it too, so it spools rather than fades",
			float(hi[2]) > float(lo[2]) * 1.02,
			"%.3f -> %.3f" % [lo[2], hi[2]])

	# --- throttle back: a parked thruster must give its voice up -------------
	await key(KEY_1, false)
	await wait(1.6)
	check("throttling back releases the looping voice, it is not left silent",
			_jet_player() == null and Sfx.loop_count() == 0,
			"%d registered loops" % Sfx.loop_count())
	check("...and the thruster really is parked",
			link.throttle() < 0.02, "throttle %.3f" % link.throttle())
	await clear_props()
	await frames(6)


func _jet_player() -> AudioStreamPlayer3D:
	for p in loop_players():
		var a := p as AudioStreamPlayer3D
		if a != null and a.stream != null \
				and String(a.stream.resource_name) == "thruster_loop":
			return a
	return null


# =====================================================================
#  4. the balloon: a squeak on spawn AND on collision
# =====================================================================
func _t4_balloon() -> void:
	note("--- 4. the balloon squeaks -------------------------------------------")
	await clear_props()
	var crate := await place(CRATE, 0.0, 0.0)
	if not await pick_tool("Balloon"):
		check("could select the Balloon tool", false, mount.active_name())
		return
	arm()
	var hit := await click_top(crate)
	await frames(8)
	var links := links_of(BalloonLink.KIND)
	if not check("a balloon went on", not links.is_empty() and not hit.is_empty(),
			"%d links" % links.size()):
		return
	var link: BalloonLink = links[0]
	check("[spawn] tying a balloon on squeaks", has_event("balloon_squeak"),
			"events: %s" % [_keys_of(Sfx.events())])

	var shell := link.body_a as RigidBody3D
	if not check("the balloon has a shell body", shell != null):
		return
	check("the shell OVERRIDES its material's impact voice",
			String(shell.get_meta("sfx_impact", "")) == "balloon_squeak",
			"sfx_impact=%s, material=%s" % [
				shell.get_meta("sfx_impact", "(none)"),
				shell.get_meta("material_kind", "(none)")])
	# ...and that override is worth having, i.e. the two are audibly different.
	var sq := analyse("balloon_squeak")
	var rb := analyse("impact_rubber")
	note("balloon_squeak %s" % fmt(sq))
	note("impact_rubber  %s" % fmt(rb))
	check("a squeak and a tyre thump are not the same sound",
			float(sq["dominant"]) > float(rb["dominant"]) * 2.0
			and float(sq["dur"]) > float(rb["dur"]),
			"squeak %.0f Hz / %.3f s vs rubber %.0f Hz / %.3f s" % [
				sq["dominant"], sq["dur"], rb["dominant"], rb["dur"]])

	# --- the collision half ---------------------------------------------------
	# Only the initial condition is scripted. The contact, the speed the director
	# measures for it, the velocity floor, the cooldown and the choice of voice
	# are all the running game's.
	await wait(1.0)
	arm()
	shell.global_position = Vector3(shell.global_position.x,
			Yard.PLAZA_Y + 2.4, shell.global_position.z)
	shell.linear_velocity = Vector3(0.0, -7.0, 0.0)
	var heard := false
	for _f in 150:
		await frames(1)
		for e in impacts():
			if String((e as Dictionary).get("key", "")) == "balloon_squeak":
				heard = true
				break
		if heard:
			break
	var got := _keys_of(impacts())
	check("[collision] a balloon driven into the plaza squeaks rather than thumps",
			heard, "impact voices: %s" % [got])
	if heard:
		var e := last_event("balloon_squeak")
		check("...and it was a real impact, with a real speed on it",
				float(e.get("speed", 0.0)) >= Sfx.MIN_SPEED,
				"%.2f m/s (floor %.2f)" % [e.get("speed", 0.0), Sfx.MIN_SPEED])
	await shot("balloon")
	await clear_props()
	await frames(6)
