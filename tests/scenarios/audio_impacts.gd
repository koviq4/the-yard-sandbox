extends AudioScenario

## HARD RULE 5, MEASURED. "Wood looks and SOUNDS like wood, metal like metal."
##
## Two halves:
##
##   PART A analyses the shipped bytes of the four material streams and asserts
##   the ordering a listener is supposed to hear — metal is the brightest and
##   the longest-ringing by a wide margin, plastic is the deadest, concrete is
##   the lowest-pitched. Nothing here is a matter of taste: every claim is a
##   number out of `analyse()`, printed in the notes so a human with speakers
##   can check the measurement against their ears.
##
##   PART B drops real props off the real plaza and reads the voices the game
##   actually chose: the right stream per material, pitch falling with mass,
##   pitch and loudness rising with impact speed, and — the one that keeps a
##   settling pile quiet — no player at all below the velocity floor.

const MATS := ["wood", "metal", "plastic", "concrete"]

## One box per material, chosen so they land rather than bounce and roll.
const DROP := {
	"wood": "prop_crate_wood",              #  74.83 kg
	"metal": "prop_crate_metal",            # 222.72 kg
	"plastic": "prop_tote_plastic",         #  14.20 kg
	"concrete": "prop_kerb_concrete",       #  84.08 kg
}

var _a: Dictionary = {}


func run() -> void:
	await boot()
	note("stream generation took %.1f ms for %d streams" % [
			Sfx.generation_ms(), AudioBank.built()])

	# =============================================================== PART A ==
	for m in MATS:
		_a[m] = analyse("impact_" + m)
		note("impact_%-9s %s" % [m, fmt(_a[m])])

	# --- four genuinely different sounds, not one sound four times ---
	var distinct := true
	for i in MATS.size():
		for j in range(i + 1, MATS.size()):
			var da := AudioBank.stream("impact_" + MATS[i]).data
			var db := AudioBank.stream("impact_" + MATS[j]).data
			if da == db:
				distinct = false
	check("each material has its own stream", distinct,
			"pairwise byte comparison of the four AudioStreamWAVs")

	# --- METAL RINGS, and it is the only one that does ---
	var mb: float = _a["metal"]["brightness"]
	for m in ["wood", "plastic", "concrete"]:
		var ob: float = _a[m]["brightness"]
		check("metal is at least 2x brighter than %s" % m, mb >= ob * 2.0,
				"metal %.0f Hz vs %s %.0f Hz (x%.2f)" % [mb, m, ob, mb / maxf(ob, 1.0)])
	var mt: float = _a["metal"]["tail"]
	for m in ["wood", "plastic", "concrete"]:
		var ot: float = _a[m]["tail"]
		check("metal rings at least 4x longer than %s" % m, mt >= ot * 4.0,
				"metal %.3f s vs %s %.3f s (x%.1f)" % [mt, m, ot, mt / maxf(ot, 1e-4)])

	# --- the pitch ordering: concrete thuds lowest, metal clangs highest ---
	var dom := {}
	for m in MATS:
		dom[m] = float(_a[m]["dominant"])
	check("concrete has the lowest dominant partial",
			dom["concrete"] < dom["wood"] and dom["concrete"] < dom["plastic"]
			and dom["concrete"] < dom["metal"],
			"concrete %.0f  wood %.0f  plastic %.0f  metal %.0f" % [
				dom["concrete"], dom["wood"], dom["plastic"], dom["metal"]])
	check("wood sits between concrete and plastic",
			dom["wood"] > dom["concrete"] and dom["wood"] < dom["plastic"],
			"%.0f Hz" % dom["wood"])
	check("metal has the highest dominant partial",
			dom["metal"] > dom["plastic"] * 2.0,
			"metal %.0f vs plastic %.0f" % [dom["metal"], dom["plastic"]])

	# --- "a dull tok": plastic dies first ---
	var pt: float = _a["plastic"]["tail"]
	check("plastic has the shortest tail of the four",
			pt < _a["wood"]["tail"] and pt < _a["concrete"]["tail"] and pt < mt,
			"plastic %.3f s, next shortest %.3f s" % [pt,
				minf(_a["wood"]["tail"], _a["concrete"]["tail"])])

	# --- nothing clips, everything is normalised to the same headroom ---
	for m in MATS:
		var pk: float = _a[m]["peak"]
		check("impact_%s is normalised and does not clip" % m,
				pk > 0.90 and pk <= 0.95, "peak %.4f" % pk)

	# --- the two §7 pairs that are NOT impacts, measured here too ---
	var grab := analyse("beam_grab")
	var rel := analyse("beam_release")
	note("beam_grab   %s" % fmt(grab))
	note("beam_release %s" % fmt(rel))
	check("the grab thunk is low and soft", float(grab["dominant"]) < 220.0,
			"dominant %.0f Hz" % grab["dominant"])

	await shot("bank_measured")

	# =============================================================== PART B ==
	await clear_props()
	# WELL OUT OF THE DROP LANE. The first run of this scenario stood the player
	# at (6, 0) and the concrete probe — which drops at exactly x = 6 — landed on
	# his head instead of on the plaza, so the one material whose thud is the
	# whole point of the "flat" claim made no sound at all.
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 14.0),
			Vector3(0.0, Yard.PLAZA_Y + 0.5, 0.0))

	# --- the right stream for the right material, from a real fall ---
	var seen := {}
	var x := -6.0
	for m in MATS:
		arm()
		var b := drop(DROP[m], x, 0.0, 1.8)
		await wait(0.9)
		await settle([b], 4.0)
		var ev := impacts()
		var keys: Array = []
		for e in ev:
			keys.append(String((e as Dictionary).get("key", "")))
		seen[m] = ev
		check("a falling %s prop plays impact_%s" % [m, m],
				keys.has("impact_" + m), "voices: %s" % [keys])
		check("one landing is one voice, not a burst (%s)" % m,
				ev.size() >= 1 and ev.size() <= 2,
				"%d impact voices for one drop" % ev.size())
		if not ev.is_empty():
			var e0: Dictionary = ev[0]
			note("%-9s mass %.1f kg  impact %.2f m/s  pitch %.3f  %.1f dB" % [
					m, float(e0.get("mass", 0.0)), float(e0.get("speed", 0.0)),
					float(e0.get("pitch", 0.0)), float(e0.get("db", 0.0))])
		x += 4.0
	await clear_props()

	# --- MASS MOVES THE PITCH: same material, same drop, 16x the mass ---
	arm()
	var light := drop("prop_crate_wood_small", -4.0, 4.0, 1.8)   # 13.26 kg
	await wait(0.9)
	await settle([light], 4.0)
	var light_ev := impacts()
	arm()
	var heavy := drop("prop_crate_wood_large", 4.0, 4.0, 1.8)    # 216.85 kg
	await wait(0.9)
	await settle([heavy], 4.0)
	var heavy_ev := impacts()
	if light_ev.is_empty() or heavy_ev.is_empty():
		check("both mass probes made a sound", false,
				"light=%d heavy=%d" % [light_ev.size(), heavy_ev.size()])
	else:
		var lp := float((light_ev[0] as Dictionary).get("pitch", 0.0))
		var hp := float((heavy_ev[0] as Dictionary).get("pitch", 0.0))
		var lm := float((light_ev[0] as Dictionary).get("mass", 0.0))
		var hm := float((heavy_ev[0] as Dictionary).get("mass", 0.0))
		note("13 kg crate pitch %.3f, 217 kg crate pitch %.3f" % [lp, hp])
		check("a heavier prop of the same wood sounds lower",
				hp < lp * 0.80,
				"%.1f kg -> %.3f  vs  %.1f kg -> %.3f" % [lm, lp, hm, hp])
	await clear_props()

	# --- VELOCITY MOVES THE PITCH AND THE LEVEL: one prop, two heights ---
	arm()
	var slow := drop("prop_crate_wood", 0.0, -5.0, 0.16)
	await wait(0.9)
	await settle([slow], 4.0)
	var slow_ev := impacts()
	arm()
	var fast := drop("prop_crate_wood", 0.0, 5.0, 3.2)
	await wait(1.2)
	await settle([fast], 4.0)
	var fast_ev := impacts()
	if slow_ev.is_empty() or fast_ev.is_empty():
		check("both velocity probes made a sound", false,
				"slow=%d fast=%d" % [slow_ev.size(), fast_ev.size()])
	else:
		var s0: Dictionary = slow_ev[0]
		var f0: Dictionary = fast_ev[0]
		note("0.16 m drop: %.2f m/s pitch %.3f %.1f dB   |   3.2 m drop: %.2f m/s pitch %.3f %.1f dB" % [
				float(s0.get("speed", 0.0)), float(s0.get("pitch", 0.0)), float(s0.get("db", 0.0)),
				float(f0.get("speed", 0.0)), float(f0.get("pitch", 0.0)), float(f0.get("db", 0.0))])
		check("the harder impact is measurably faster",
				float(f0.get("speed", 0.0)) > float(s0.get("speed", 0.0)) * 2.0,
				"%.2f vs %.2f m/s" % [float(f0.get("speed", 0.0)), float(s0.get("speed", 0.0))])
		check("the harder impact plays higher",
				float(f0.get("pitch", 0.0)) > float(s0.get("pitch", 0.0)) * 1.06,
				"pitch %.3f vs %.3f" % [float(f0.get("pitch", 0.0)), float(s0.get("pitch", 0.0))])
		check("the harder impact plays louder",
				float(f0.get("db", 0.0)) > float(s0.get("db", 0.0)) + 5.0,
				"%.1f dB vs %.1f dB" % [float(f0.get("db", 0.0)), float(s0.get("db", 0.0))])
	await clear_props()

	# --- BELOW THE FLOOR THERE IS NO PLAYER AT ALL ---
	arm()
	var nudged: Array = []
	for i in 4:
		nudged.append(drop("prop_crate_wood_small", -3.0 + float(i) * 2.0, 8.0, 0.015))
	await wait(1.2)
	await settle(nudged, 4.0)
	var quiet := impacts()
	var speeds: Array = []
	for e in quiet:
		speeds.append("%.2f" % float((e as Dictionary).get("speed", 0.0)))
	check("four props set down gently produce no impact voice at all",
			quiet.is_empty(), "%d voices, speeds %s (floor %.2f m/s)" % [
				quiet.size(), speeds, Sfx.MIN_SPEED])
	check("...and no voice was merely dropped by the budget either",
			Sfx.events().is_empty(), "%d events of any kind" % Sfx.events().size())

	await shot("impacts_done")
	await clear_props()
	check("the voice pool never grew past its cap",
			Sfx.pool_size() <= Sfx.MAX_VOICES,
			"%d of %d" % [Sfx.pool_size(), Sfx.MAX_VOICES])
