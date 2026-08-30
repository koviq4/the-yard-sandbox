extends AudioScenario

## THE MACHINE-GUN TEST. §7: "Below a small velocity threshold, silence — a
## settling pile must not machine-gun."
##
## Twelve real props are dropped into one heap and left to find their own rest.
## Everything about it is the real game: real gravity, real contacts, the
## registry's own stack damping, the same impact detector the rest of the game
## uses. What is counted is voices.
##
## FIVE THINGS ARE ASSERTED and they fail in different ways:
##
##   * a HARD CAP on total impact voices for the whole pile.
##   * a PER-BODY CAP. Machine-gunning is one object chattering, so the tightest
##     statement of the rule is "no single prop is allowed to be the source of
##     more than PER_BODY_CAP voices in the whole run", however many props there
##     are. That is the check that would catch a solver limit cycle at any
##     scale; the total is only its sum.
##   * a DENSITY CAP. No BURST_WINDOW-second window may contain more than
##     BURST_CAP voices — a burst of clicks is a density, not a total, and a
##     pile that made 24 voices in 24 separate moments is not the failure §7
##     describes while one that made 12 in a tenth of a second is.
##   * SILENCE ONCE IT IS SETTLING. From the moment the heap stops moving in
##     any interesting way, nothing may make a sound at all.
##   * a CONCURRENCY CEILING on the pool's impact share.
##
## The measured figure on this pile is about 2 voices per prop, and that is the
## honest number rather than a suspiciously flattering one: the twelve are
## dropped in a rising spiral, so most of them land ON the heap and then topple
## off it onto the plaza, which really is two separate impacts a player would
## expect to hear. What they are not is two impacts a tenth of a second apart.

## Twelve props, mixed materials and masses, so the test is a real pile and not
## twelve copies of one crate.
const PILE := [
	"prop_crate_wood", "prop_crate_wood_small", "prop_barrel_metal",
	"prop_tote_plastic", "prop_crate_wood_long", "prop_barrel_plastic",
	"prop_girder_metal_short", "prop_cone_traffic", "prop_crate_wood_flat",
	"prop_sphere_wood", "prop_barrel_plastic_small", "prop_kerb_concrete",
]

## The totals. Measured at 24 (gentle) and 27 (hard) on this pile; the caps sit
## just above so a regression that doubles the chatter fails immediately.
const VOICE_CAP := 28
## ...and the same pile dropped from head height, where more of it bounces.
const HIGH_CAP := 34
## No ONE prop may be the source of more than this many voices in a whole run.
const PER_BODY_CAP := 4
## THE DENSITY CHECK IS THE LIMITER'S OWN CONTRACT, not a number typed in here.
## `Sfx` refuses more than RATE_MAX impact voices in any RATE_WINDOW, so if the
## brake works then no window of that length anywhere in the run may hold more
## than RATE_MAX events — and if it is ever quietly loosened, this fails without
## anyone having to remember to update the test. A second, looser statement in
## plain human terms is checked underneath: no whole second may hold more than
## SECOND_CAP, i.e. the pile may clatter but it may not chatter.
const SECOND_CAP := 14


func run() -> void:
	await boot()
	await clear_props()
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 15.0),
			Vector3(0.0, Yard.PLAZA_Y + 0.8, 0.0))

	var n_low := await _pile("gentle", 0.9, VOICE_CAP)
	await clear_props()
	await frames(10)
	var n_high := await _pile("hard", 4.0, HIGH_CAP)

	note("total impact voices: %d gentle, %d hard, for %d props each" % [
			n_low, n_high, PILE.size()])
	check("the voice pool is still the same pool it started as",
			Sfx.pool_size() <= Sfx.MAX_VOICES,
			"%d players of a cap of %d" % [Sfx.pool_size(), Sfx.MAX_VOICES])
	await clear_props()


## Drop the twelve into a heap from `height`, watch it settle, and count.
func _pile(label: String, height: float, cap: int) -> int:
	arm()
	var bodies: Array = []
	var peak_impacts := 0
	for i in PILE.size():
		var a := TAU * float(i) / float(PILE.size())
		var r := 0.55 + 0.35 * float(i % 3)
		var id: String = PILE[i]
		var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
		var b := Props.spawn(id, Transform3D(Basis.IDENTITY, Vector3(
				cos(a) * r, Yard.PLAZA_Y + half + height + 0.42 * float(i),
				sin(a) * r)))
		bodies.append(b)
		await frames(3)

	# --- the landing window: everything is allowed to make noise here ---
	var t := 0.0
	while t < 3.0:
		await frames(1)
		t += 1.0 / 60.0
		peak_impacts = maxi(peak_impacts, _impact_voices())
	var during_landing := impacts().size()

	# --- the settling window: nothing may ---
	var settled := await settle(bodies, 14.0)
	var before_quiet := impacts().size()
	await wait(2.5)
	var after_quiet := impacts().size()

	var live := 0
	for b in bodies:
		if is_instance_valid(b):
			live += 1
	check("[%s] all twelve props are still in the world" % label, live == 12,
			"%d of 12" % live)
	check("[%s] the pile came to rest" % label, settled, "settle() timed out" if not settled else "")
	note("[%s] %d voices while landing, %d by the time it settled, %d after 2.5 s more" % [
			label, during_landing, before_quiet, after_quiet])
	note("[%s] %.2f impact voices per prop" % [label, float(after_quiet) / 12.0])

	check("[%s] twelve props settling stay under the voice cap" % label,
			after_quiet < cap,
			"%d impact voices, cap %d (%.2f per prop)" % [
				after_quiet, cap, float(after_quiet) / 12.0])
	# --- the two statements of "not a machine gun" that do not depend on N ---
	var per_body := {}
	var worst := 0
	var times: Array = []
	for e in impacts():
		var d: Dictionary = e
		var bid: int = int(d.get("body", 0))
		per_body[bid] = int(per_body.get(bid, 0)) + 1
		worst = maxi(worst, int(per_body[bid]))
		times.append(float(d.get("t", 0.0)))
	times.sort()
	var densest := _densest(times, Sfx.RATE_WINDOW)
	var per_second := _densest(times, 1.0)
	check("[%s] no single prop chatters" % label, worst <= PER_BODY_CAP,
			"the noisiest prop of %d made %d voices, cap %d" % [
				per_body.size(), worst, PER_BODY_CAP])
	check("[%s] the rate limiter's own guarantee holds" % label,
			densest <= Sfx.RATE_MAX,
			"densest %.2f s window held %d voices, limiter allows %d" % [
				Sfx.RATE_WINDOW, densest, Sfx.RATE_MAX])
	check("[%s] no burst of clicks" % label, per_second <= SECOND_CAP,
			"densest second held %d voices, cap %d" % [per_second, SECOND_CAP])
	note("[%s] noisiest prop %d voices; densest %.2f s = %d, densest second = %d" % [
			label, worst, Sfx.RATE_WINDOW, densest, per_second])

	check("[%s] a settled pile is SILENT" % label,
			after_quiet == before_quiet,
			"%d new voices in 2.5 s of a pile at rest" % (after_quiet - before_quiet))
	check("[%s] impacts never took more than their share of the pool" % label,
			peak_impacts <= Sfx.MAX_IMPACT_VOICES,
			"peak %d concurrent impact voices, cap %d" % [
				peak_impacts, Sfx.MAX_IMPACT_VOICES])
	await shot("pile_" + label)
	return after_quiet


## The most events any window of `w` seconds contains.
func _densest(times: Array, w: float) -> int:
	var best := 0
	for i in times.size():
		var m := 0
		for j in range(i, times.size()):
			if float(times[j]) - float(times[i]) <= w:
				m += 1
			else:
				break
		best = maxi(best, m)
	return best


## How many pool voices are playing an impact right now.
func _impact_voices() -> int:
	var n := 0
	for node in Sfx.players_in_tree():
		var p := node as AudioStreamPlayer3D
		if p == null or p.get_parent() != Sfx or not p.playing:
			continue
		var st: AudioStream = p.stream
		if st != null and st.resource_name.begins_with("impact_"):
			n += 1
	return n
