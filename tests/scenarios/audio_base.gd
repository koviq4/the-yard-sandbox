extends ToolScenario
class_name AudioScenario

## SHARED PLUMBING FOR THE audio_* SCENARIOS, and a short argument about what
## an audio test can honestly assert.
##
## A builder cannot listen to their own work here — the game runs under a
## scripted harness and the only thing that comes back is a JSON file. So none
## of these scenarios claim a sound is *good*. They claim two kinds of thing,
## both of which are facts:
##
##   1. **THE AUDIO GRAPH IS WHAT IT SHOULD BE.** Which stream was chosen, at
##      what pitch, at what volume, on which bus, how many players exist, which
##      of them are looping, and whether any of them survived a delete. All of
##      that is read off `Sfx` and off the SceneTree.
##
##   2. **THE WAVEFORM MEASURES WHAT IT CLAIMS.** "Metal is brighter than wood"
##      is not an intention here, it is `brightness()` over the shipped 16-bit
##      bytes of `impact_metal` against the same figure for `impact_wood`. Same
##      for the ring-out time and the dominant partial. `analyse()` below is the
##      whole measuring kit and every number in the report comes out of it.
##
## THE THREE MEASURES, and why each one is defensible:
##
##   * `brightness` — a spectral centroid over 40 log-spaced probe frequencies
##     from 60 Hz to 14 kHz, evaluated by a rotating-phasor correlation (a
##     Goertzel, so there is no trig in the inner loop and 12 streams can be
##     analysed inside a scenario). Log spacing means equal resolution per
##     octave, which is how hearing works; the number is in Hz and a doubling
##     is an octave of extra top end.
##   * `tail` — the time from the start of the sample to the LAST sample that
##     is still within 20 dB of the peak. That is "how long it rings", and it
##     is the one measurement that separates a clang from a clonk regardless of
##     what pitch either is played at.
##   * `dominant` — the probe frequency carrying the most energy. For the four
##     impact materials this is the fundamental mode, so "concrete is the
##     lowest-pitched of the four" becomes a number.
##
## Everything is measured on `AudioBank.pcm(key)`, which decodes the actual
## `AudioStreamWAV.data` the game plays. Not the generator's float buffer — the
## bytes.

const RATE := 32000
## The analysis window. Long enough to hold every attack transient and the
## first sixth of the metal ring; short enough that 40 probes over a dozen
## streams is a fraction of a second of scenario time.
const WINDOW := 0.12
const PROBE_LO := 60.0
const PROBE_HI := 14000.0
const PROBE_N := 40


## Measure one bank key. Returns {n, dur, peak, rms, tail, zcr, brightness,
## dominant, spectrum}.
var _memo: Dictionary = {}

func analyse(key: String) -> Dictionary:
	if _memo.has(key):
		return _memo[key]
	var a := analyse_buf(AudioBank.pcm(key))
	_memo[key] = a
	return a


## THE SAME MEASUREMENT OVER THE WHOLE SAMPLE, and the reason there are two.
##
## `WINDOW` is a COST limit, not a claim about hearing: forty probes over a
## dozen streams is a fraction of a scenario, forty probes over all of them is
## not. It is the right choice for the impact family, where every stream starts
## with its transient and the four are 0.13-1.0 s long — the window sees the
## part that differs.
##
## It is the WRONG choice for "which of the twelve tool zaps is the brightest
## sound", because the zaps are chirps: 0.12 s of a 0.36 s creak is a third of
## it, and 0.12 s of a sweep that STARTS at 1.8 kHz and ends at 220 measures the
## bright end and throws the rest away. So the two family-wide flavour claims in
## audio_tools.gd are made over the whole buffer, and everything else keeps the
## window it has always used.
func analyse_full(key: String) -> Dictionary:
	var mk := key + "|full"
	if _memo.has(mk):
		return _memo[mk]
	var b := AudioBank.pcm(key)
	var a := analyse_buf(b, float(b.size()) / float(RATE))
	_memo[mk] = a
	return a


func analyse_buf(buf: PackedFloat32Array, win: float = WINDOW) -> Dictionary:
	var n := buf.size()
	if n == 0:
		return {"n": 0, "dur": 0.0, "peak": 0.0, "rms": 0.0, "tail": 0.0,
				"zcr": 0.0, "brightness": 0.0, "dominant": 0.0, "spectrum": []}
	var pk := 0.0
	var sum_sq := 0.0
	for v in buf:
		pk = maxf(pk, absf(v))
		sum_sq += v * v

	# --- ring-out: the last sample still within 20 dB of the peak ---
	var floor_v := pk * 0.1
	var last := 0
	for i in range(n - 1, -1, -1):
		if absf(buf[i]) > floor_v:
			last = i
			break

	# --- zero crossings per second, a cheap independent brightness proxy ---
	var zc := 0
	for i in range(1, n):
		if (buf[i] >= 0.0) != (buf[i - 1] >= 0.0):
			zc += 1

	var spec := spectrum(buf, win)
	var num := 0.0
	var den := 0.0
	var best_mag := -1.0
	var best_f := 0.0
	for e in spec:
		var f := float((e as Array)[0])
		var m := float((e as Array)[1])
		num += f * m
		den += m
		if m > best_mag:
			best_mag = m
			best_f = f

	return {
		"n": n,
		"dur": float(n) / float(RATE),
		"peak": pk,
		"rms": sqrt(sum_sq / float(n)),
		"tail": float(last) / float(RATE),
		"zcr": float(zc) / (float(n) / float(RATE)),
		"brightness": (num / den) if den > 0.0 else 0.0,
		"dominant": best_f,
		"spectrum": spec,
	}


## Magnitude at PROBE_N log-spaced frequencies over the first WINDOW seconds.
## Returns [[freq, magnitude], ...]. The phasor is renormalised every 512
## samples so accumulated rounding cannot tilt the spectrum.
func spectrum(buf: PackedFloat32Array, win: float = WINDOW) -> Array:
	var n := mini(buf.size(), int(win * RATE))
	var out: Array = []
	if n < 32:
		return out
	var step: float = pow(PROBE_HI / PROBE_LO, 1.0 / float(PROBE_N - 1))
	var f := PROBE_LO
	for _b in PROBE_N:
		var w := TAU * f / float(RATE)
		var c := cos(w)
		var s := sin(w)
		var cr := 1.0
		var ci := 0.0
		var re := 0.0
		var im := 0.0
		for i in n:
			re += buf[i] * cr
			im += buf[i] * ci
			var nr := cr * c - ci * s
			ci = cr * s + ci * c
			cr = nr
			if (i & 511) == 511:
				var mag := sqrt(cr * cr + ci * ci)
				if mag > 1e-9:
					cr /= mag
					ci /= mag
		out.append([f, sqrt(re * re + im * im) / float(n)])
		f *= step
	return out


func fmt(a: Dictionary) -> String:
	return "dur=%.3fs peak=%.3f tail=%.3fs bright=%.0fHz dom=%.0fHz zcr=%.0f/s" % [
		a.get("dur", 0.0), a.get("peak", 0.0), a.get("tail", 0.0),
		a.get("brightness", 0.0), a.get("dominant", 0.0), a.get("zcr", 0.0)]


# =====================================================================
#  driving the audio system
# =====================================================================
## Wipe the event log and start counting voices from here.
func arm() -> void:
	Sfx.clear_events()


## Every impact event recorded since the last arm().
func impacts() -> Array:
	return Sfx.events("impact")


func events_of(kind: String) -> Array:
	return Sfx.events(kind)


## The last event with this key, or {}.
func last_event(key: String) -> Dictionary:
	var all := Sfx.events()
	for i in range(all.size() - 1, -1, -1):
		if String((all[i] as Dictionary).get("key", "")) == key:
			return all[i]
	return {}


func has_event(key: String) -> bool:
	return not last_event(key).is_empty()


## Drop a prop from `height` above the plaza and let it land. Returns the body.
## Nothing about the impact is faked — the prop falls under gravity, hits the
## real plaza collider, and whatever the contact monitor reports is what the
## audio system hears.
func drop(id: String, x: float, z: float, height: float) -> RigidBody3D:
	var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
	var b := Props.spawn(id, Transform3D(Basis.IDENTITY,
			Vector3(x, Yard.PLAZA_Y + half + height, z)))
	return b


## Every looping voice in the tree, however it got there.
func loop_players() -> Array:
	return _tree.get_nodes_in_group("sfx_loop")


## Every AudioStreamPlayer3D in the tree, pool voices included.
func all_players_3d() -> Array:
	return Sfx.players_in_tree()


## Pool voices are permanent by design (rule 3 in audio_director.gd); what must
## never survive a deletion is a player attached to something in the world.
## This is that count, and it is what the lifetime scenario asserts is zero.
func world_players_3d() -> int:
	var n := 0
	for p in all_players_3d():
		if p.get_parent() != Sfx:
			n += 1
	return n
