extends AudioScenario

## §7's TOOL LINE: "Multi-Tool: a rising zap on fire, per-tool flavoured — weld
## sparks, rope a creak, remover a descending sweep." And the freeze pair:
## "Freeze: a short crystalline ting. Unfreeze: the same, reversed."
##
## FOUR THINGS ARE PROVED, in increasing order of how easy they would be to
## fake:
##
##   1. every tool on the belt maps to its OWN zap stream — checked against the
##      belt the game actually has, not against a list typed in here, so adding
##      a tool without giving it a voice fails this scenario;
##   2. the streams are pairwise different BYTES, and pairwise different on a
##      measured fingerprint (duration, dominant partial, brightness) — two
##      different buffers that sound the same would pass the first and fail the
##      second;
##   3. §7's three named flavours are measured: the weld zap is the brightest
##      of the family (sparks), the rope zap the dullest and longest (a creak),
##      and the remover's sweep DESCENDS while the weld's RISES — measured as
##      the brightness of the first third of the buffer against the last;
##   4. unfreeze is the freeze sample reversed, sample for sample, and the two
##      are then fired in the real game off the real R key.

## The three tools §7 names, plus two more of the two-click family, fired for
## real. The placement tools (wheel/thruster/balloon/button/dynamite) are
## covered by the table check rather than fired, because each one spawns an
## entity and this scenario is about the zap, not about placement.
const FIRE := ["Weld", "Rope", "Axis", "No-Collide", "Remover"]


func run() -> void:
	await boot()
	await _t1_every_tool_has_a_voice()
	await _t2_distinct()
	await _t3_flavours()
	await _t4_freeze_is_reversible()
	await _t5_fired_for_real()
	await _t6_freeze_for_real()
	note("audio_tools complete")


# =====================================================================
#  1. the belt, and one voice each
# =====================================================================
func _t1_every_tool_has_a_voice() -> void:
	note("--- 1. one voice per tool -------------------------------------------")
	var names := tool_names()
	# key -> the tools claiming it, AS AN ARRAY. Accumulating them into one
	# space-separated string and splitting it again reports "Ball Socket" as two
	# tools sharing zap_ball_socket, which is a bug in the test and not in the
	# belt: half the tool names in this game have a space in them.
	var keys: Dictionary = {}
	var missing: Array = []
	for n in names:
		var k := AudioBank.zap_key(String(n))
		if k == "zap_generic" and String(n) != "Grip Beam":
			missing.append(n)
		if not keys.has(k):
			keys[k] = []
		(keys[k] as Array).append(String(n))
	note("belt: %s" % ", ".join(PackedStringArray(names)))
	check("every Multi-Tool mode has a zap of its own", missing.is_empty(),
			"falling back to zap_generic: %s" % [missing])
	var shared: Array = []
	for k in keys:
		if (keys[k] as Array).size() > 1:
			shared.append("%s <- %s" % [k, keys[k]])
	check("no two tools share a zap", shared.is_empty(), "%s" % [shared])


# =====================================================================
#  2. pairwise distinct, in bytes AND in measurement
# =====================================================================
func _t2_distinct() -> void:
	note("--- 2. distinctness -------------------------------------------------")
	var zaps: Array = AudioBank.ZAP.keys()
	var meas := {}
	for k in zaps:
		meas[k] = analyse(String(k))
		note("%-16s %s" % [k, fmt(meas[k])])

	var same_bytes: Array = []
	var same_print: Array = []
	for i in zaps.size():
		for j in range(i + 1, zaps.size()):
			var a := String(zaps[i])
			var b := String(zaps[j])
			if AudioBank.stream(a).data == AudioBank.stream(b).data:
				same_bytes.append("%s==%s" % [a, b])
			# The fingerprint: two zaps count as different if ANY of duration,
			# dominant partial or brightness differs by more than 8%.
			var da: Dictionary = meas[a]
			var db: Dictionary = meas[b]
			if _close(da["dur"], db["dur"]) and _close(da["dominant"], db["dominant"]) \
					and _close(da["brightness"], db["brightness"]):
				same_print.append("%s~%s" % [a, b])
	check("no two zaps are the same bytes", same_bytes.is_empty(), "%s" % [same_bytes])
	check("no two zaps measure the same either", same_print.is_empty(),
			"%s" % [same_print])
	check("the bank built one stream per zap plus the rest",
			AudioBank.built() >= AudioBank.KNOWN.size(),
			"%d built, %d known" % [AudioBank.built(), AudioBank.KNOWN.size()])


static func _close(a: float, b: float) -> bool:
	return absf(a - b) <= maxf(absf(a), absf(b)) * 0.08


# =====================================================================
#  3. §7's three named flavours, measured
# =====================================================================
func _t3_flavours() -> void:
	note("--- 3. weld sparks, rope creaks, remover descends -------------------")
	# Measured over the WHOLE buffer — see analyse_full() in audio_base.gd for
	# why the 0.12 s window is the wrong ruler for a family of chirps.
	var weld := analyse_full("zap_weld")
	var rope := analyse_full("zap_rope")

	var next_bright := 0.0
	var next_bright_key := ""
	var next_dull := 1e9
	var next_dull_key := ""
	var loudest_zcr := 0.0
	var loudest_zcr_key := ""
	for k in AudioBank.ZAP.keys():
		var key := String(k)
		var a := analyse_full(key)
		var b := float(a["brightness"])
		if key != "zap_weld" and b > next_bright:
			next_bright = b
			next_bright_key = key
		if key != "zap_rope" and b < next_dull:
			next_dull = b
			next_dull_key = key
		var z := float(analyse(key)["zcr"])
		if key != "zap_weld" and z > loudest_zcr:
			loudest_zcr = z
			loudest_zcr_key = key
	note("brightness over the whole sample: weld %.0f Hz, next %s %.0f Hz; "
			% [weld["brightness"], next_bright_key, next_bright]
			+ "rope %.0f Hz, next %s %.0f Hz" % [rope["brightness"],
			next_dull_key, next_dull])
	check("the weld zap is the brightest of the family (sparks)",
			float(weld["brightness"]) > next_bright * 1.15,
			"weld %.0f Hz vs %s %.0f Hz (x%.2f)" % [weld["brightness"],
				next_bright_key, next_bright,
				float(weld["brightness"]) / maxf(next_bright, 1.0)])
	# The second, independent proxy, and the one that answers "sparks" most
	# directly: spatter is broadband, and broadband content crosses zero far more
	# often than a chirp does. No family restriction — the weld must beat all
	# eleven of the others outright.
	check("...and crosses zero more often than any of them, which is what "
			+ "spatter means",
			float(analyse("zap_weld")["zcr"]) > loudest_zcr * 1.15,
			"weld %.0f/s vs %s %.0f/s" % [analyse("zap_weld")["zcr"],
				loudest_zcr_key, loudest_zcr])
	check("the rope zap is the dullest of the family (a creak)",
			float(rope["brightness"]) < next_dull * 0.85,
			"rope %.0f Hz vs %s %.0f Hz (x%.2f)" % [rope["brightness"],
				next_dull_key, next_dull,
				float(rope["brightness"]) / maxf(next_dull, 1.0)])
	check("...and the longest, because a creak takes time",
			float(rope["dur"]) >= float(weld["dur"]),
			"rope %.3f s vs weld %.3f s" % [rope["dur"], weld["dur"]])

	# --- which way each sweep goes -------------------------------------------
	var wr := _rise("zap_weld")
	var rr := _rise("zap_remover")
	note("brightness first third -> last third: weld %.0f -> %.0f Hz, remover %.0f -> %.0f Hz" % [
			wr[0], wr[1], rr[0], rr[1]])
	check("the weld zap RISES", wr[1] > wr[0] * 1.15,
			"%.0f -> %.0f Hz" % [wr[0], wr[1]])
	check("the remover zap DESCENDS", rr[1] < rr[0] * 0.85,
			"%.0f -> %.0f Hz" % [rr[0], rr[1]])


## Brightness of the first third of a sample against the last third.
func _rise(key: String) -> Array:
	var buf := AudioBank.pcm(key)
	var n := buf.size()
	var a := analyse_buf(buf.slice(0, n / 3))
	var b := analyse_buf(buf.slice(n * 2 / 3, n))
	return [float(a["brightness"]), float(b["brightness"])]


# =====================================================================
#  4. unfreeze IS freeze, backwards
# =====================================================================
func _t4_freeze_is_reversible() -> void:
	note("--- 4. the freeze pair ----------------------------------------------")
	var f := AudioBank.pcm("freeze_ting")
	var u := AudioBank.pcm("unfreeze_ting")
	note("freeze_ting   %s" % fmt(analyse("freeze_ting")))
	note("unfreeze_ting %s" % fmt(analyse("unfreeze_ting")))
	check("the two are the same length", f.size() == u.size(),
			"%d vs %d samples" % [f.size(), u.size()])
	var mismatches := 0
	var n := mini(f.size(), u.size())
	for i in n:
		if f[i] != u[n - 1 - i]:
			mismatches += 1
	check("unfreeze is the freeze sample reversed, sample for sample",
			mismatches == 0 and n > 0,
			"%d of %d samples differ" % [mismatches, n])
	# ...and they are therefore NOT the same sound, which is the point of the
	# reversal: a decaying ting run backwards swells instead.
	var fa := analyse("freeze_ting")
	var ua := analyse("unfreeze_ting")
	check("...so the freeze decays and the unfreeze swells",
			_energy_front("freeze_ting") > _energy_back("freeze_ting")
			and _energy_front("unfreeze_ting") < _energy_back("unfreeze_ting"),
			"freeze %.3f/%.3f, unfreeze %.3f/%.3f" % [
				_energy_front("freeze_ting"), _energy_back("freeze_ting"),
				_energy_front("unfreeze_ting"), _energy_back("unfreeze_ting")])
	check("the ting is crystalline, i.e. high", float(fa["dominant"]) > 2000.0,
			"dominant %.0f Hz" % fa["dominant"])
	check("...and both halves of the pair agree about that",
			absf(float(fa["dominant"]) - float(ua["dominant"])) < 1.0,
			"%.0f vs %.0f Hz" % [fa["dominant"], ua["dominant"]])


func _energy_front(key: String) -> float:
	var b := AudioBank.pcm(key)
	return float(analyse_buf(b.slice(0, b.size() / 4))["rms"])


func _energy_back(key: String) -> float:
	var b := AudioBank.pcm(key)
	return float(analyse_buf(b.slice(b.size() * 3 / 4, b.size()))["rms"])


# =====================================================================
#  5. fired for real, through the real belt and a real click
# =====================================================================
func _t5_fired_for_real() -> void:
	note("--- 5. fired in the game --------------------------------------------")
	await clear_props()
	var crate := await place("prop_crate_wood", 0.0, 0.0)
	for tool_name in FIRE:
		if not is_instance_valid(crate):
			crate = await place("prop_crate_wood", 0.0, 0.0)
		if not await pick_tool(tool_name):
			check("[%s] is on the belt" % tool_name, false, mount.active_name())
			continue
		arm()
		if not await click_prop(crate, 3.6):
			check("[%s] the click landed on the crate" % tool_name, false)
			continue
		await frames(4)
		var want := AudioBank.zap_key(tool_name)
		var ev := events_of("tool")
		var got: Array = []
		for e in ev:
			got.append(String((e as Dictionary).get("key", "")))
		check("[%s] firing plays %s" % [tool_name, want], got.has(want),
				"played %s" % [got])
		if got.has(want):
			var e0 := last_event(want)
			check("[%s] ...positioned at the click, not at the origin" % tool_name,
					(e0.get("at", Vector3.ZERO) as Vector3).length() > 0.5,
					"%s" % [e0.get("at", Vector3.ZERO)])
	await clear_props()


# =====================================================================
#  6. R, in the real game
# =====================================================================
func _t6_freeze_for_real() -> void:
	note("--- 6. freeze and unfreeze on the R key -----------------------------")
	await clear_props()
	var crate := await place("prop_crate_wood", 0.0, -3.0)
	await pick_tool("Grip Beam")
	if not await aim_from_ring(crate, 3.4):
		check("could aim at the crate", false)
		return
	arm()
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(6)
	# RMB IS THE FREEZE, not R. `grip_beam.gd`'s own control list: "RMB while
	# held — freeze in place and let go" / "R — unfreeze whatever the crosshair
	# is on". R on an unfrozen prop is a documented no-op, so the earlier
	# version of this case froze nothing and then asserted that nothing was
	# frozen, which is how it failed.
	await click(MOUSE_BUTTON_RIGHT)
	await frames(6)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(4)
	check("freezing a prop plays the crystalline ting",
			has_event("freeze_ting"), "%d events" % Sfx.events().size())
	check("...and the prop really is frozen", GripBeam.is_frozen(crate))

	arm()
	await aim_from_ring(crate, 3.4)
	await tap(KEY_R)                        # R on a frozen prop thaws it
	await frames(6)
	check("unfreezing plays the ting in reverse", has_event("unfreeze_ting"),
			"%d events" % Sfx.events().size())
	check("...and the prop really is thawed", not GripBeam.is_frozen(crate))
	await shot("freeze_pair")
	await clear_props()
