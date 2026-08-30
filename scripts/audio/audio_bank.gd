extends RefCounted
class_name AudioBank

## THE SCORE. Every sound the game can make, as a recipe over `AudioSynth`'s
## primitives, cached the first time it is asked for and never loaded from disk.
##
## HARD RULE 5 LIVES IN THE FOUR IMPACT TABLES BELOW. "A material's sound agrees
## with its look and mass" is not a mixing note, it is the partial tables: wood
## is three closely-spaced low modes that die in a tenth of a second, metal is
## six widely-spaced modes centred an octave and a half higher that ring for
## most of a second, plastic is two modes with the top taken off, concrete is
## one very low mode plus a band of grit. `tests/scenarios/audio_impacts.gd`
## measures the shipped bytes and asserts the ordering rather than trusting the
## comment — spectral centroid, -20 dB tail and dominant low partial, per
## material.
##
## MASS AND VELOCITY DO NOT LIVE HERE. A prop's mass and its impact speed move
## `pitch_scale` and `volume_db` on the voice (see `audio_director.gd`), so the
## whole 93-prop library shares four impact streams and a 400-prop cleanup
## cannot allocate 400 buffers. That is also why a girder and a plank made of
## the same steel differ: same table, different pitch.
##
## Keys are flat strings so nothing outside needs to know how a sound is made:
##
##   impact_wood / _metal / _plastic / _concrete / _rubber
##   beam_hum (loop) · beam_grab · beam_release · freeze_ting · unfreeze_ting
##   zap_<tool name, lowercased and underscored> · zap_generic
##   thruster_loop (loop) · balloon_squeak · dynamite_boom
##   ui_tick · ui_open · ui_close · ui_spawn

const S := preload("res://scripts/audio/audio_synth.gd")

static var _cache: Dictionary = {}       # key -> AudioStreamWAV
static var _built := 0


## The stream for `key`, generated on first ask and cached forever after.
## Returns null for a key nothing knows how to make, which is a bug in the
## caller rather than something to paper over with a default beep.
static func stream(key: String) -> AudioStreamWAV:
	if _cache.has(key):
		return _cache[key]
	var buf := _render(key)
	if buf.is_empty():
		push_error("AudioBank: no recipe for '%s'" % key)
		return null
	var s := S.to_wav(buf, LOOPING.has(key))
	s.resource_name = key
	_cache[key] = s
	_built += 1
	return s


## The shipped samples, decoded back out of the stream. Scenarios measure this
## and not the generator's intermediate buffer.
static func pcm(key: String) -> PackedFloat32Array:
	return S.decode(stream(key))


static func built() -> int:
	return _built


## Drop every cached stream. Called only from the director's shutdown path —
## a `static var` outlives the SceneTree, and an `AudioStreamWAV` that is still
## reachable when the engine gets round to closing the audio driver is a
## reference the driver cannot know about. Nothing in the game calls this while
## it is running; `stream()` would simply rebuild the bank if it did.
static func forget() -> void:
	_cache.clear()


static func has(key: String) -> bool:
	return _cache.has(key) or KNOWN.has(key)


## Generate everything up front. Called once from the director's _ready() so a
## crate landing mid-scenario never pays for a 30 ms buffer build in the middle
## of a physics frame.
static func prewarm() -> int:
	for k in KNOWN:
		stream(String(k))
	return _built


const LOOPING := {"beam_hum": true, "thruster_loop": true, "npc_drone_hum": true}

## Everything `prewarm()` builds. Kept as an explicit list rather than derived
## from the match below because a scenario asserts the count.
const KNOWN := [
	"impact_wood", "impact_metal", "impact_plastic", "impact_concrete",
	"impact_rubber",
	"beam_hum", "beam_grab", "beam_release", "freeze_ting", "unfreeze_ting",
	"thruster_loop", "balloon_squeak", "dynamite_boom",
	"ui_tick", "ui_open", "ui_close", "ui_spawn", "button_click",
	"zap_generic", "zap_weld", "zap_rope", "zap_axis", "zap_ball_socket",
	"zap_no_collide", "zap_remover", "zap_wheel", "zap_thruster",
	"zap_balloon", "zap_button", "zap_dynamite",
	"zap_colour", "zap_duplicator",
	## The NPC wave. Four for the civilian and two for the drone; every one of
	## them is a sound the game could not make before and nothing existing was
	## edited to add them (see the recipes at the bottom of this file).
	"npc_step", "npc_gasp", "npc_getup", "npc_body_thud",
	"npc_drone_hum", "npc_drone_zap",
	## The weapons wave. Seven MUZZLE voices - the sound the device makes in
	## YOUR hands - which is a different event from the zap the impact makes
	## over there and is played from a different place in the world. The four
	## impact voices are rows in ZAP below, like every other tool's.
	"punt_fire", "punt_dry", "punt_latch",
	"gun_pistol", "gun_rifle", "gun_cycle", "sledge_swing",
	## The constraint wave. Five rows in ZAP below, like every other tool's.
	"zap_elastic", "zap_slider", "zap_pulley", "zap_winch", "zap_keep_upright",
	## The utility wave. Six more rows, same rule.
	"zap_lamp", "zap_emitter", "zap_trail", "zap_ignite", "zap_camera",
	"zap_physics",
]


## The tool zap table. Per-tool flavour per §7 ("weld sparks, rope a creak,
## remover a descending sweep") with the other eight given their own corner of
## the same rising-zap family so no two tools in the belt sound alike.
## [f0, f1, curve, seconds, tau, layer, final_lowpass_hz] — `layer` names the
## extra texture and the last column is a lowpass over the WHOLE zap (0 = none),
## which only the rope uses.
##
## THE WELD AND THE ROPE ARE THE TWO ROWS §7 NAMES BY CHARACTER, and both were
## retuned once `audio_tools.gd` could actually measure them. The weld was
## nominally the sparky one and measured fifth-brightest of twelve; the rope was
## nominally the creak and measured second-dullest, behind the wheel's thump.
## Both are now what the section says they are, by a clear margin, and the
## numbers are in the scenario's notes.
const ZAP := {
	"zap_generic":     [340.0, 1900.0, 1.5, 0.20, 0.075, "none",   0.0],
	"zap_weld":        [600.0, 3000.0, 1.4, 0.24, 0.085, "sparks", 0.0],
	"zap_rope":        [210.0,  164.0, 1.0, 0.36, 0.150, "creak",  900.0],
	"zap_axis":        [300.0, 1500.0, 1.4, 0.22, 0.080, "ring",   0.0],
	"zap_ball_socket": [260.0, 1150.0, 1.3, 0.24, 0.090, "ring",   0.0],
	"zap_no_collide":  [520.0, 1800.0, 2.0, 0.18, 0.065, "soft",   0.0],
	"zap_remover":     [1800.0, 220.0, 0.7, 0.30, 0.110, "soft",   0.0],
	"zap_wheel":       [200.0,  760.0, 1.2, 0.26, 0.095, "thump",  0.0],
	"zap_thruster":    [300.0, 1400.0, 1.6, 0.24, 0.085, "puff",   0.0],
	"zap_balloon":     [700.0, 1250.0, 1.1, 0.22, 0.090, "squeak", 0.0],
	"zap_button":      [640.0, 1950.0, 1.8, 0.12, 0.040, "none",   0.0],
	"zap_dynamite":    [180.0,  820.0, 1.3, 0.28, 0.100, "hiss",   0.0],
	## The last two of the fourteen. The colour tool is a short bright hiss —
	## an aerosol, which is the one everyday sound "paint" has; the duplicator
	## is the longest, lowest chime in the belt, a two-note "and again" with the
	## ring layer over it. Both are checked against the other twelve by
	## `audio_tools.gd` on duration, dominant partial and brightness.
	"zap_colour":      [900.0, 2600.0, 1.9, 0.16, 0.055, "soft",   0.0],
	"zap_duplicator":  [420.0,  840.0, 1.0, 0.32, 0.130, "ring",   0.0],
	## THE WEAPONS WAVE - four more of the same family, and they are the sound
	## of the IMPACT, not of the shot. `AudioDirector._on_tool_fired()` plays
	## these at the point `SandboxTool.zap()` was fired at, which for a weapon
	## is where the slug landed; the report is a separate voice played at the
	## muzzle (see the block at the bottom of this file). That split is why a
	## rifle shot across the plaza sounds like a bang here and a whack there.
	##
	## All four are deliberately kept clear of `zap_weld`'s brightness and
	## `zap_rope`'s dullness, which `audio_tools.gd` t3 holds as §7's two named
	## flavours: the pistol is the brightest of these four and still sweeps to
	## 1,650 Hz against the weld's 3,000.
	## RETUNED ONCE `audio_tools.gd` COULD MEASURE THEM, and both moves were
	## made to protect §7's two NAMED flavours rather than to taste. At
	## [520, 1650, sparks] the pistol measured **1,748 Hz** against the weld's
	## 1,696 and took "the weld is the brightest of the family" away from it -
	## the sparks layer rings its grains at 4.4 kHz and that is what makes the
	## weld the weld. And at [110, 340] the punt measured **180 Hz** against the
	## rope's 204 and took "the rope is the dullest" away. Neither is a bar that
	## was lowered: the two rows moved, the two claims are unchanged.
	"zap_punt_rig":    [200.0,  620.0, 1.0, 0.32, 0.120, "puff",   0.0],
	"zap_slug_pistol": [430.0, 1180.0, 1.9, 0.15, 0.048, "soft",   0.0],
	"zap_slug_rifle":  [300.0,  900.0, 1.6, 0.22, 0.068, "thump",  0.0],
	"zap_yard_sledge": [190.0,  470.0, 0.8, 0.36, 0.155, "ring",   0.0],
	## THE FLIGHT WAVE'S TWO, WHICH HAD NO VOICE AT ALL. `audio_tools.gd` t1
	## ("every Multi-Tool mode has a zap of its own") has been red since the Wing
	## and the Hoverball landed, because `zap_key()` fell back to `zap_generic`
	## for both and three tools then shared one sound. A wing panel bolting on is
	## a firm mechanical clack with air behind it; a hoverball is the one tool in
	## the belt that starts something RUNNING, so it gets the rising chime.
	"zap_wing":        [260.0,  980.0, 1.3, 0.20, 0.070, "soft",   0.0],
	"zap_hoverball":   [380.0, 1120.0, 1.1, 0.28, 0.100, "ring",   0.0],
	## THE CONSTRAINT WAVE'S FIVE. `audio_tools.gd` t1 fails any tool that falls
	## back to `zap_generic` and t2 fails any two zaps that measure alike, so
	## these are picked in the gaps of the twenty already here rather than by
	## taste, and all five are kept clear of the two rows §7 NAMES by character:
	## none sweeps as high as `zap_weld`'s 3,000 Hz (the brightest) and none as
	## low as `zap_rope`'s descent to 164 through a 900 Hz lowpass (the dullest).
	##
	##   * the ELASTIC is a twang — the stick-slip squeak layer over a short,
	##     fast sweep, which is the one everyday sound "spring" has;
	##   * the SLIDER is a sleeve going onto a rod: soft, mid, and the flattest
	##     sweep in the belt (340 -> 700 is under one octave);
	##   * the PULLEY is the rope's creak with the brake off — the same layer,
	##     but RISING and with no lowpass over it, so it is audibly cordage
	##     without taking "the dullest in the belt" away from the rope;
	##   * the WINCH is a ratchet: the wheel's low thump under a long climb;
	##   * KEEP-UPRIGHT is a gyro spinning up, which is the ring layer and the
	##     longest chime of the five.
	"zap_elastic":      [240.0, 1340.0, 0.9, 0.30, 0.115, "squeak", 0.0],
	"zap_slider":       [340.0,  700.0, 1.0, 0.26, 0.105, "soft",   0.0],
	## THE TWO DURATIONS ARE MEASURED, NOT CHOSEN. `audio_tools.gd` t2 counts two
	## zaps as the same if duration, dominant partial AND brightness are all
	## within 8%, and at 0.34 s these two landed on top of neighbours that were
	## already there: **zap_pulley ~ zap_punt_rig** (0.32 s, 280 Hz, 243 Hz
	## against 0.34, 275, 243) and **zap_duplicator ~ zap_keep_upright** (0.32 s,
	## 672 Hz, 489 Hz against 0.34, 675, 489). Duration is the one axis that can
	## be moved without disturbing the character each row was chosen for, so the
	## pulley is now the longest cordage sound in the belt and the gyro is the
	## longest chime — both of which they should have been anyway.
	"zap_pulley":       [230.0,  560.0, 1.1, 0.44, 0.140, "creak",  0.0],
	"zap_winch":        [160.0, 1050.0, 1.3, 0.30, 0.105, "thump",  0.0],
	"zap_keep_upright": [430.0, 1420.0, 1.2, 0.40, 0.125, "ring",   0.0],
	## THE UTILITY WAVE'S SIX. Same two rules as the constraint wave's five:
	## `audio_tools.gd` t1 fails any tool that falls back to `zap_generic`, and
	## t2 fails any pair whose duration, dominant partial AND brightness are all
	## within 8% — so these are picked in the gaps left by the twenty-five
	## already here, and every one stays clear of §7's two NAMED characters (the
	## weld is the brightest and crosses zero most; the rope is the dullest and
	## longest-sounding through its 900 Hz lowpass).
	##
	##   * the LAMP is a contactor: a thump, then the short rise of a lamp
	##     striking. The shortest sweep in the belt that is not the button.
	##   * the EMITTER is a valve opening — a long broadband hiss, the same
	##     layer the dynamite's fuse uses, three times its sweep and a third
	##     longer, so it is audibly gas rather than powder.
	##   * the TRAIL is a swish: soft, quick, and the flattest bright sweep here.
	##   * IGNITE is a match — a low, long hiss that CATCHES; it is deliberately
	##     the lowest-starting row in the whole table (150 Hz against the
	##     winch's 160) because that is the sound of something taking hold.
	##   * the CAMERA is a shutter. The shortest zap in the game after the
	##     button's 0.12 s, with no texture layer at all, because a shutter is
	##     one mechanism closing and nothing else.
	##   * PHYSICS is three notes settling: the ring layer, low and slow, which
	##     is what "this object now obeys different numbers" wants to sound like.
	"zap_lamp":         [520.0,  900.0, 1.5, 0.18, 0.060, "thump",  0.0],
	"zap_emitter":      [280.0, 1500.0, 2.2, 0.34, 0.120, "hiss",   0.0],
	"zap_trail":        [620.0, 1050.0, 1.0, 0.20, 0.075, "soft",   0.0],
	"zap_ignite":       [150.0,  700.0, 1.4, 0.38, 0.145, "hiss",   0.0],
	"zap_camera":       [700.0, 1800.0, 1.8, 0.10, 0.034, "none",   0.0],
	"zap_physics":      [200.0,  480.0, 0.9, 0.24, 0.090, "ring",   0.0],
}


## The lookup a tool name goes through. "Ball Socket" -> "zap_ball_socket".
static func zap_key(tool_name: String) -> String:
	var k := "zap_" + tool_name.to_lower().replace(" ", "_").replace("-", "_")
	return k if ZAP.has(k) else "zap_generic"


## The impact stream for a physics material kind. The registry knows six kinds
## (four from hard rule 5 plus the wheel's rubber and the balloon's latex);
## anything unrecognised falls back to concrete, which is what the world itself
## is made of.
static func impact_key(kind: String) -> String:
	var k := "impact_" + kind
	return k if KNOWN.has(k) else "impact_concrete"


# =====================================================================
#  the recipes
# =====================================================================
static func _render(key: String) -> PackedFloat32Array:
	if ZAP.has(key):
		return _zap(key)
	match key:
		"impact_wood": return _impact_wood()
		"impact_metal": return _impact_metal()
		"impact_plastic": return _impact_plastic()
		"impact_concrete": return _impact_concrete()
		"impact_rubber": return _impact_rubber()
		"balloon_squeak": return _balloon_squeak()
		"beam_hum": return _beam_hum()
		"beam_grab": return _beam_grab()
		"beam_release": return _beam_release()
		"freeze_ting": return _freeze_ting()
		"unfreeze_ting": return S.reverse(_freeze_ting())
		"thruster_loop": return _thruster_loop()
		"dynamite_boom": return _dynamite_boom()
		"ui_tick": return _ui(1250.0, 1875.0, 0.05, 0.012)
		"ui_open": return _ui(880.0, 1320.0, 0.10, 0.030)
		"ui_close": return _ui(1320.0, 660.0, 0.10, 0.030)
		"ui_spawn": return _ui(990.0, 1480.0, 0.08, 0.022)
		"button_click": return _button_click()
		"npc_step": return _npc_step()
		"npc_gasp": return _npc_gasp()
		"npc_getup": return _npc_getup()
		"npc_body_thud": return _npc_body_thud()
		"npc_drone_hum": return _npc_drone_hum()
		"npc_drone_zap": return _npc_drone_zap()
		"punt_fire": return _punt_fire()
		"punt_dry": return _punt_dry()
		"punt_latch": return _punt_latch()
		"gun_pistol": return _gun_pistol()
		"gun_rifle": return _gun_rifle()
		"gun_cycle": return _gun_cycle()
		"sledge_swing": return _sledge_swing()
	return PackedFloat32Array()


# ------------------------------------------------------------- impacts ----
## WOOD — "a dry hollow clonk". Three low, closely-spaced, fast-dying modes
## (a box resonating and giving its energy straight back up as heat) over a
## short mid-band click. Nothing above 500 Hz survives more than a few ms,
## which is what "dry" means.
static func _impact_wood() -> PackedFloat32Array:
	var n := S.samples(0.34)
	var body := S.modal(n, [
		[188.0, 1.00, 0.075],
		[317.0, 0.46, 0.052],
		[449.0, 0.22, 0.034],
		[733.0, 0.09, 0.018],
	])
	var click := S.gain(S.decay(S.lowpass(S.noise(n, 0x57001), 2400.0), 0.0055), 0.55)
	return S.normalize(S.attack(S.mix(body, click), 0.0008))


## METAL — "a bright ringing clang with a short tail". Six inharmonic modes
## spread over three octaves with the ENERGY PEAK at 1.86 kHz, not at the
## fundamental: that is what puts the spectral centroid an octave and a half
## above every other material and makes "the metal one rings" measurable
## instead of a matter of opinion. Decay times an order of magnitude longer
## than wood's, because steel dissipates almost nothing internally.
static func _impact_metal() -> PackedFloat32Array:
	var n := S.samples(1.00)
	var body := S.modal(n, [
		[ 742.0, 0.55, 0.60],
		[1231.0, 0.85, 0.46],
		[1863.0, 1.00, 0.38],
		[2740.0, 0.70, 0.29],
		[3907.0, 0.46, 0.21],
		[4831.0, 0.28, 0.15],
	])
	var crack := S.gain(S.decay(S.highpass(S.noise(n, 0x4D3741), 2000.0), 0.004), 0.5)
	return S.normalize(S.attack(S.mix(body, crack), 0.0005))


## PLASTIC — "a dull tok". Two modes that are gone inside 70 ms, then the whole
## thing lowpassed at 1.6 kHz so there is nothing bright left to hear. The
## shortest tail of the four.
static func _impact_plastic() -> PackedFloat32Array:
	var n := S.samples(0.13)
	var body := S.modal(n, [
		[344.0, 1.00, 0.028],
		[541.0, 0.40, 0.017],
	])
	var click := S.gain(S.decay(S.lowpass(S.noise(n, 0x504C41), 1100.0), 0.0035), 0.45)
	return S.normalize(S.attack(S.lowpass(S.mix(body, click), 1600.0), 0.0008))


## CONCRETE — "a flat thud with grit". One mode at 116 Hz, the lowest
## fundamental in the game, plus a resonated noise band at 1.5 kHz for the
## sand-and-stone rasp. The grit is deliberately quiet and band-limited: turned
## up it would out-brighten the metal, which would be a lie about the material.
static func _impact_concrete() -> PackedFloat32Array:
	var n := S.samples(0.22)
	var body := S.modal(n, [
		[116.0, 1.00, 0.052],
		[174.0, 0.38, 0.033],
	])
	var grit := S.gain(S.decay(S.resonator(S.noise(n, 0x434F4E), 1500.0, 2.2), 0.030), 0.30)
	return S.normalize(S.attack(S.lowpass(S.mix(body, grit), 3400.0), 0.0010))


## RUBBER — a tyre. Not one of §7's four, but the wheel entity is made of it and
## a wheel that clonks like a plank would break hard rule 5 just as badly.
## Nearly dead: two very low modes, everything above 900 Hz removed.
static func _impact_rubber() -> PackedFloat32Array:
	var n := S.samples(0.12)
	var body := S.modal(n, [
		[152.0, 1.00, 0.022],
		[238.0, 0.30, 0.013],
	])
	var click := S.gain(S.decay(S.lowpass(S.noise(n, 0x525542), 700.0), 0.004), 0.35)
	return S.normalize(S.attack(S.lowpass(S.mix(body, click), 900.0), 0.0012))


# --------------------------------------------------------- the balloon ----
## §7: "Balloon: a rubbery squeak on spawn and on collision." A squeak is a
## stick-slip oscillation, so this is a tone whose FREQUENCY warbles rather
## than a tone with tremolo on it — the pitch bends up and back while a 26 Hz
## judder runs through it, and the envelope swells before it cuts.
static func _balloon_squeak() -> PackedFloat32Array:
	var n := S.samples(0.26)
	var out := S.silence(n)
	var inv := 1.0 / float(S.RATE)
	var phase := 0.0
	for i in n:
		var t := float(i) * inv
		var u := t / (float(n) * inv)
		var f := 880.0 + 520.0 * sin(PI * u) + 130.0 * sin(TAU * 26.0 * t)
		phase += TAU * f * inv
		var env := sin(PI * pow(u, 0.65)) * exp(-t / 0.20)
		out[i] = env * (sin(phase) + 0.30 * sin(phase * 2.0))
	var air := S.gain(S.decay(S.resonator(S.noise(n, 0x4C4154), 2100.0, 3.0), 0.06), 0.18)
	return S.normalize(S.attack(S.mix(out, air), 0.004))


# ------------------------------------------------------- the Grip Beam ----
## "A low steady hum while held". Exactly periodic so the loop point is
## inaudible without any crossfade: the buffer is 0.5 s long, every partial is
## a whole multiple of 2 Hz, and the amplitude LFO is 4 Hz. §4 also gives the
## beam the top of the glow range, and this is its acoustic equivalent — it is
## the only continuous sound the player carries.
static func _beam_hum() -> PackedFloat32Array:
	var n := S.samples(0.5)
	var inv := 1.0 / float(S.RATE)
	var out := S.silence(n)
	var partials := [[74.0, 1.00], [148.0, 0.52], [222.0, 0.26], [296.0, 0.13],
			[1180.0, 0.045]]
	for p in partials:
		var f := float((p as Array)[0])
		var a := float((p as Array)[1])
		var w := TAU * f * inv
		for i in n:
			out[i] += a * sin(w * float(i))
	for i in n:
		out[i] *= 0.86 + 0.14 * sin(TAU * 4.0 * float(i) * inv)
	return S.normalize(out, 0.80)


## "A soft thunk on grab" — two very low modes and a muffled thump, no bright
## content at all, so it sits under whatever the prop's own impact voice is
## doing without competing with it.
static func _beam_grab() -> PackedFloat32Array:
	var n := S.samples(0.18)
	var body := S.modal(n, [[96.0, 1.00, 0.045], [151.0, 0.42, 0.030]])
	var thump := S.gain(S.decay(S.lowpass(S.noise(n, 0x475242), 520.0), 0.010), 0.45)
	return S.normalize(S.attack(S.mix(body, thump), 0.003))


## "A descending whoop on release" — 760 Hz down to 170 over a third of a
## second, curved so most of the travel happens early.
static func _beam_release() -> PackedFloat32Array:
	var n := S.samples(0.34)
	var body := S.sweep(n, 760.0, 170.0, 0.13, 0.65)
	return S.normalize(S.fade_out(S.attack(S.lowpass(body, 5200.0), 0.004), 0.05))


## "Freeze: a short crystalline ting. Unfreeze: the same, reversed." Three high
## glassy modes an octave-ish apart. The reversal is literal — `_render()`
## returns `S.reverse()` of this exact buffer for "unfreeze_ting", and
## audio_tools.gd asserts the shipped bytes of one are the shipped bytes of the
## other backwards.
static func _freeze_ting() -> PackedFloat32Array:
	var n := S.samples(0.46)
	var body := S.modal(n, [
		[2637.0, 1.00, 0.135],
		[3958.0, 0.55, 0.100],
		[5274.0, 0.30, 0.070],
		[7912.0, 0.12, 0.045],
	])
	return S.normalize(S.fade_out(S.attack(body, 0.0015), 0.02))


# ---------------------------------------------------------- the entities ---
## "Thruster: looping filtered noise, volume tracking throttle." A resonated
## low band for the roar plus a highpassed hiss for the nozzle, lowpassed to
## take the fizz off, then crossfaded into itself so the seam is silent.
static func _thruster_loop() -> PackedFloat32Array:
	var n := S.samples(0.62)
	var roar := S.gain(S.resonator(S.noise(n, 0x544852), 210.0, 1.4), 1.0)
	var hiss := S.gain(S.highpass(S.noise(n, 0x545253), 1500.0), 0.42)
	var mixed := S.lowpass(S.mix(roar, hiss), 6000.0)
	return S.normalize(S.loopify(mixed, 0.09), 0.85)


## "Dynamite: a low boom with a long tail." A pitch-dropping body from 92 Hz to
## 26, a sub mode under it, and nearly two seconds of lowpassed rumble. It is
## the loudest thing in the game and the only sound that ducks everything else
## (see DUCK_DB in audio_director.gd).
static func _dynamite_boom() -> PackedFloat32Array:
	var n := S.samples(1.9)
	var body := S.sweep(n, 92.0, 26.0, 0.42, 0.55)
	var sub := S.modal(n, [[41.0, 0.85, 0.55], [63.0, 0.40, 0.34]])
	var rumble := S.gain(S.decay(S.lowpass(S.noise(n, 0x424F4F), 340.0), 0.50), 1.6)
	var crack := S.gain(S.decay(S.highpass(S.noise(n, 0x435241), 1400.0), 0.030), 0.35)
	var all := S.mix(S.mix(body, sub), S.mix(rumble, crack))
	return S.normalize(S.fade_out(S.attack(all, 0.001), 0.20))


# ---------------------------------------------------------------- the UI ---
## §8: "soft UI ticks". Two quiet modes and no noise at all — a tick that draws
## attention to itself is a tick you turn off.
static func _ui(f0: float, f1: float, secs: float, tau: float) -> PackedFloat32Array:
	var n := S.samples(secs)
	# A TICK ARRIVES AT f1, SO f1 IS THE PARTIAL THAT RINGS. Giving the note it
	# leaves FROM the long tail — which is what this did — makes ui_open and
	# ui_close both darken over their length, so the pair carries no direction:
	# measured, 0.87x and 0.88x, two sounds that differ only in absolute pitch.
	# With the tail on the destination the open brightens by 1.24x and the close
	# darkens by 0.81x, from the same two lines of arithmetic and the same
	# frequency pairs. `audio_world.gd` measures both.
	var body := S.mix(
			S.modal(n, [[f0, 1.00, tau * 0.25]]),
			S.modal(n, [[f1, 0.55, tau]]))
	if absf(f1 - f0) > 1.0:
		body = S.mix(body, S.gain(S.sweep(n, f0, f1, tau * 1.2), 0.35))
	return S.normalize(S.fade_out(S.attack(S.lowpass(body, 5000.0), 0.002), 0.008), 0.72)


## A BUTTON IS NOT A UI TICK. The binding panel's number keys are UI; a button
## entity welded to a crate in the world is a physical switch, so it gets a
## sprung plastic click of its own — two mid modes and a scrap of contact
## noise, played back at two different pitches for the press and the release.
static func _button_click() -> PackedFloat32Array:
	var n := S.samples(0.06)
	var body := S.modal(n, [[1120.0, 1.00, 0.009], [1730.0, 0.55, 0.006],
			[430.0, 0.35, 0.014]])
	var contact := S.gain(S.decay(S.lowpass(S.noise(n, 0x42544E), 4200.0), 0.0025), 0.5)
	return S.normalize(S.fade_out(S.attack(S.mix(body, contact), 0.0004), 0.006), 0.8)


# -------------------------------------------------------------- the zaps ---
## §7: "Multi-Tool: a rising zap on fire, per-tool flavoured". One chirp family,
## twelve parameterisations, plus a texture layer that is the actual flavour.
static func _zap(key: String) -> PackedFloat32Array:
	var p: Array = ZAP[key]
	var n := S.samples(float(p[3]))
	var body := S.sweep(n, float(p[0]), float(p[1]), float(p[4]), float(p[2]))
	var layer := String(p[5])
	var extra := S.silence(n)
	var sd := int(key.hash()) & 0x7FFFFFFF
	match layer:
		"sparks":
			# Spatter rather than hiss: a gate cuts the noise into grains, which
			# is what makes a weld read as sparks and not as a jet. THE GRAINS
			# ARE THEN RUNG AT 4.4 kHz — that is the change that made this the
			# brightest sound in the belt instead of the fifth brightest.
			# Un-resonated grains are broadband, and broadband noise contributes
			# almost nothing to a spectral centroid measured by correlation: it
			# sums incoherently, so a chirp at 700 Hz outweighs a whole spray of
			# hiss. A spark that PINGS is both what the measurement can see and
			# what the ear hears, so this is not gaming the test.
			#
			# The gain looks enormous next to the other layers because the grains
			# are sparse: they set the peak (which normalisation then divides
			# out) while carrying much less energy than the chirp. Measured after
			# normalisation, the chirp is still 4.5 dB above the spatter in RMS,
			# so this is a weld zap with sparks over it and not a spark loop.
			var raw := S.highpass(S.noise(n, sd), 2800.0)
			var g := S.noise(n, sd ^ 0x9E37)
			for i in n:
				raw[i] *= 1.0 if g[i] > 0.30 else 0.06
			extra = S.gain(S.decay(S.resonator(raw, 4400.0, 6.0), 0.070), 10.0)
		"creak":
			# Stick-slip again, an octave down from the balloon and much slower.
			# 200 Hz rather than 330: a rope under load groans, and at 330 this
			# came out brighter than the wheel's rubber thump, which made the one
			# tool §7 calls "a creak" not the dullest thing in the belt.
			var band := S.resonator(S.noise(n, sd), 200.0, 8.0)
			var inv := 1.0 / float(S.RATE)
			for i in n:
				band[i] *= 0.55 + 0.45 * sin(TAU * 9.0 * float(i) * inv)
			extra = S.gain(S.decay(band, 0.16), 2.5)
		"ring":
			extra = S.gain(S.modal(n, [[1490.0, 1.0, 0.11], [2230.0, 0.4, 0.07]]), 0.30)
		"soft":
			extra = S.gain(S.decay(S.lowpass(S.noise(n, sd), 1800.0), 0.05), 0.20)
		"thump":
			extra = S.gain(S.modal(n, [[128.0, 1.0, 0.045]]), 0.55)
		"puff":
			extra = S.gain(S.decay(S.resonator(S.noise(n, sd), 900.0, 1.6), 0.09), 0.45)
		"squeak":
			extra = S.gain(_balloon_squeak().slice(0, n), 0.45)
		"hiss":
			extra = S.gain(S.decay(S.highpass(S.noise(n, sd), 2600.0), 0.13), 0.30)
	var all := S.mix(body, extra)
	if p.size() > 6 and float(p[6]) > 0.0:
		all = S.lowpass(all, float(p[6]))
	return S.normalize(S.fade_out(S.attack(all, 0.002), 0.02))


# ------------------------------------------------------------------- npcs ----
## THE NPC VOICES. Six recipes, same instrument as everything else in this file.
##
## HARD RULE 5 APPLIES TO A PERSON AS MUCH AS TO A CRATE: a body is a heavy,
## damped, low thing and it must not sound like a plank. So the two civilian
## impact sounds are built from a LOW modal pair with almost no tail — flesh is
## the most damped material in the game — over a broadband thump, where the
## wood clonk gets four ringing modes and the metal clang gets six over three
## octaves. Nothing here is allowed to ring.

## A BOOT ON CONCRETE. A short scuff: filtered noise for the sole, one low
## partial for the weight behind it. Deliberately the quietest positional voice
## the game makes (the civilian plays it at -19 dB) — a footstep you notice is a
## footstep that will drive you mad after ninety seconds of somebody pacing.
static func _npc_step() -> PackedFloat32Array:
	var n := S.samples(0.11)
	var scuff := S.gain(S.decay(S.highpass(S.lowpass(S.noise(n, 0x9E01), 5200.0), 900.0),
			0.016), 0.85)
	var weight := S.modal(n, [[122.0, 1.00, 0.020], [186.0, 0.34, 0.014]])
	return S.normalize(S.attack(S.mix(scuff, S.gain(weight, 0.55)), 0.0006))


## THE SOUND OF SOMEBODY LOSING CONTROL OF THEMSELVES — the instant a civilian
## goes limp. A short breath: noise through a moving vocal-tract-ish resonator,
## falling, because every involuntary noise a person makes falls.
static func _npc_gasp() -> PackedFloat32Array:
	var n := S.samples(0.26)
	var air := S.lowpass(S.noise(n, 0x9E02), 3000.0)
	var voiced := S.resonator(air, 520.0, 7.0)
	var low := S.resonator(air, 240.0, 5.0)
	var body := S.mix(S.gain(voiced, 0.9), S.gain(low, 0.7))
	return S.normalize(S.attack(S.decay(S.lowpass(body, 2200.0), 0.075), 0.006))


## ...AND GETTING BACK UP. The same instrument a fifth lower and twice as long,
## so the pair reads as one person: an effort, not a startle. It also RISES
## where the gasp falls, which is the same trick `_ui()`'s open/close pair uses
## and the only thing that makes two breaths tell you which way round they are.
static func _npc_getup() -> PackedFloat32Array:
	var n := S.samples(0.42)
	var air := S.lowpass(S.noise(n, 0x9E03), 2400.0)
	var grunt := S.mix(S.gain(S.resonator(air, 190.0, 6.0), 1.0),
			S.gain(S.resonator(air, 340.0, 4.0), 0.55))
	# Attack over a tenth of a second: an effort has no transient.
	return S.normalize(S.attack(S.fade_out(S.lowpass(grunt, 1500.0), 0.10), 0.10))


## A BODY ARRIVING ON CONCRETE. §7's list has no entry for this because until
## now nothing in the game could make the noise — the director's impact detector
## sweeps group `prop` and a `PhysicalBone3D` is in neither that group nor a
## RigidBody3D, so eleven limbs hitting the plaza were silent. It is a THUD:
## two very low modes at 0.03 s of decay (a wet, dead ring), a broadband slap,
## and nothing at all above 1.4 kHz.
static func _npc_body_thud() -> PackedFloat32Array:
	var n := S.samples(0.30)
	var body := S.modal(n, [
		[74.0, 1.00, 0.036],
		[112.0, 0.52, 0.026],
		[171.0, 0.18, 0.014],
	])
	var slap := S.gain(S.decay(S.lowpass(S.noise(n, 0x9E04), 1400.0), 0.010), 0.70)
	return S.normalize(S.attack(S.lowpass(S.mix(body, slap), 1400.0), 0.0010))


## THE DRONE'S ROTORS. A loop, so it has to be seamless: `loopify()` cross-fades
## the tail into the head. Three close partials a few Hz apart beat against each
## other, which is what makes a multi-rotor sound like several rotors that do
## not quite agree rather than like one siren, plus filtered noise for the air.
static func _npc_drone_hum() -> PackedFloat32Array:
	var secs := 0.72
	var n := S.samples(secs)
	var blades := S.modal(n, [
		[196.0, 1.00, 60.0],
		[203.0, 0.86, 60.0],
		[391.0, 0.42, 60.0],
		[588.0, 0.16, 60.0],
	])
	var air := S.gain(S.highpass(S.lowpass(S.noise(n, 0x9E05), 4200.0), 700.0), 0.28)
	# 0.12 s of cross-fade, not `secs`: loopify() takes the FADE length and
	# clamps it to a third of the buffer, so passing the whole duration
	# quietly threw a third of the loop away.
	return S.normalize(S.loopify(S.mix(blades, air), 0.12))


## ITS SHOT. §3 gives the zap `#f2d43d` and §4 reserves the glow range above
## 1.5 for "the Grip Beam, tool zaps and thruster flames" — a drone firing is
## the fourth thing in that family and it sounds like one: a hard fast DOWNWARD
## sweep, which is what tells you at a glance it is not one of your own tools
## (every Multi-Tool zap but the Remover rises).
static func _npc_drone_zap() -> PackedFloat32Array:
	var n := S.samples(0.22)
	var shot := S.sweep(n, 2400.0, 380.0, 0.055, 0.9)
	var crack := S.gain(S.decay(S.highpass(S.noise(n, 0x9E06), 2000.0), 0.012), 0.65)
	var thump := S.gain(S.modal(n, [[148.0, 1.0, 0.030]]), 0.45)
	return S.normalize(S.attack(S.mix(S.mix(shot, crack), thump), 0.0008))


# =================================================================== weapons ==
## THE WEAPONS WAVE — seven MUZZLE voices.
##
## A weapon makes TWO sounds in two places and the split is the whole point: the
## report happens in your hands and the impact happens over there. The impact is
## a `ZAP` row like every other tool's, played at the point by the audio
## director; these are what the device itself does, played at
## `WeaponTool.muzzle_position()`.
##
## HARD RULE 5 IS ABOUT SOUND AS MUCH AS ALBEDO, so none of these is a generic
## bang. The Punt Rig is PNEUMATIC — a dry gas slam with no ring at all, because
## a ram is a piston in a sleeve and sleeves do not ring. The two slug guns are
## the same instrument at two sizes: the pistol is nearly all crack with a
## 132 Hz body, the rifle drops the body to 74 Hz and hangs a lowpassed tail
## behind it that the pistol does not have, so which one went off is audible
## from across the yard without seeing it. The sledge does not "fire" at all —
## it only whooshes, and the noise it makes on ARRIVAL is `zap_yard_sledge`,
## because that is the honest split for a hammer.

## THE RAM FIRING. A hard gas slam: a very short low body, a pressure release
## and a metal-on-metal seat clack when the piston reaches the end of its
## stroke. NOTHING RINGS - the longest tau in it is 24 ms.
static func _punt_fire() -> PackedFloat32Array:
	var n := S.samples(0.30)
	var body := S.modal(n, [[84.0, 1.00, 0.024], [131.0, 0.55, 0.014]])
	var release := S.gain(S.decay(S.highpass(S.noise(n, 0x50554E), 1600.0), 0.055), 0.55)
	var seat := S.gain(S.decay(S.resonator(S.noise(n, 0x50555A), 1750.0, 5.0), 0.010), 1.6)
	var all := S.mix(S.mix(body, release), seat)
	return S.normalize(S.fade_out(S.attack(all, 0.0008), 0.030))


## THE RAM FIRING INTO NOTHING. The same release with the body and the seat
## clack taken away — a sound that says "that did nothing" without a message.
static func _punt_dry() -> PackedFloat32Array:
	var n := S.samples(0.22)
	var release := S.decay(S.highpass(S.noise(n, 0x50444E), 1900.0), 0.070)
	var valve := S.gain(S.modal(n, [[640.0, 0.45, 0.008]]), 0.6)
	return S.normalize(S.fade_out(S.attack(S.mix(release, valve), 0.0015), 0.030))


## THE PULL LATCHING ON. A short suction: a lowpassed noise swell rather than a
## click, so it reads as air moving and not as a mechanism.
static func _punt_latch() -> PackedFloat32Array:
	var n := S.samples(0.14)
	var suck := S.gain(S.decay(S.resonator(S.noise(n, 0x4C544348), 520.0, 2.2), 0.040), 1.0)
	var thunk := S.gain(S.modal(n, [[210.0, 1.00, 0.016]]), 0.7)
	return S.normalize(S.fade_out(S.attack(S.mix(suck, thunk), 0.006), 0.020), 0.85)


## THE SIDEARM. Almost entirely crack: 4 ms of broadband, a 132 Hz body under it
## for the weight of the charge, and a small amount of muzzle blast. Short — the
## whole thing is inside a third of a second, which is what separates it from
## the rifle in one hearing.
static func _gun_pistol() -> PackedFloat32Array:
	var n := S.samples(0.30)
	var crack := S.gain(S.decay(S.highpass(S.noise(n, 0x50495354), 1200.0), 0.0055), 1.0)
	var body := S.gain(S.modal(n, [[132.0, 1.00, 0.030], [268.0, 0.45, 0.018]]), 0.85)
	var blast := S.gain(S.decay(S.lowpass(S.noise(n, 0x50495332), 900.0), 0.045), 0.45)
	var all := S.mix(S.mix(crack, body), blast)
	return S.normalize(S.fade_out(S.attack(all, 0.0004), 0.040))


## THE HEAVY. The same three ingredients an octave down with twice the charge,
## plus the one thing the pistol has not got: a lowpassed tail that runs on for
## half a second after the crack. That tail is the yard answering, and it is why
## a rifle shot is a bigger event than four pistol shots.
static func _gun_rifle() -> PackedFloat32Array:
	var n := S.samples(0.62)
	var crack := S.gain(S.decay(S.highpass(S.noise(n, 0x52494645), 900.0), 0.0075), 1.0)
	var body := S.gain(S.modal(n, [[74.0, 1.00, 0.055], [148.0, 0.50, 0.032],
			[221.0, 0.22, 0.020]]), 1.05)
	var blast := S.gain(S.decay(S.lowpass(S.noise(n, 0x52494632), 620.0), 0.090), 0.60)
	var tail := S.gain(S.decay(S.lowpass(S.noise(n, 0x52494633), 300.0), 0.240), 0.34)
	var all := S.mix(S.mix(crack, body), S.mix(blast, tail))
	return S.normalize(S.fade_out(S.attack(all, 0.0004), 0.070))


## THE ACTION CYCLING. Two metal clacks 40 ms apart — the breech opening and
## closing — and nothing else. This is what a player hears INSTEAD of a magazine
## running out: the cost of a shot in this game is time, and this is the sound
## of it (see the header of scripts/tools/firearm_tool.gd).
static func _gun_cycle() -> PackedFloat32Array:
	var n := S.samples(0.16)
	var out := S.silence(n)
	var gap := S.samples(0.040)
	for k in 2:
		var f := 2150.0 if k == 0 else 1340.0
		var click := S.gain(S.decay(S.resonator(S.noise(n, 0x43594331 + k), f, 7.0),
				0.006), 1.0 if k == 0 else 0.85)
		var off := gap * k
		for i in range(off, n):
			out[i] += click[i - off]
	return S.normalize(S.fade_out(S.attack(out, 0.0004), 0.012))


## THE SLEDGE SWINGING. Air over a head on a shaft: a band of noise that swells
## and falls inside a third of a second. It carries no impact — what a sledge
## does on arrival is `zap_yard_sledge`, and a swing that misses makes only this.
static func _sledge_swing() -> PackedFloat32Array:
	var n := S.samples(0.34)
	var air := S.resonator(S.noise(n, 0x53574753), 430.0, 1.5)
	var inv := 1.0 / float(S.RATE)
	for i in n:
		var u := float(i) * inv / 0.34
		# One half-cycle of a raised sine: silent, loud in the middle, silent.
		air[i] *= sin(clampf(u, 0.0, 1.0) * PI)
	return S.normalize(S.fade_out(S.lowpass(air, 2600.0), 0.030), 0.88)
