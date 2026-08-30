extends RefCounted
class_name AudioSynth

## EVERY SOUND IN THIS GAME IS ARITHMETIC. ART_DIRECTION.md §7: "All audio is
## generated in code (no sample files)". There is no assets/audio/*.wav on disk
## and there never will be one — this file is the whole instrument, and
## `audio_bank.gd` is the score. Nothing here downloads, decodes or imports
## anything; a buffer of floats goes in, an `AudioStreamWAV` comes out.
##
## THE PRIMITIVES, and why these and not others:
##
##   * `modal()` — a sum of exponentially decaying sinusoids. A struck solid IS
##     a modal oscillator: the partials are the body's resonant modes, their
##     decay times are how fast that material dissipates energy, and their
##     spacing is what tells a listener wood from steel. So material honesty
##     (hard rule 5) is not a mixing decision here, it is four different tables
##     of (frequency, amplitude, decay) — see audio_bank.gd.
##   * `noise()` + `resonator()` — the transient. A real impact starts with a
##     broadband crack before the modes take over; concrete's "grit" is that
##     crack band-limited and let run a little longer.
##   * `sweep()` — a chirp for the tool zaps and the beam's release whoop.
##   * the one-pole filters — dullness. A "dull tok" is a bright tok with its
##     top taken off, which is exactly what a lowpass is.
##
## DETERMINISM IS LOAD-BEARING. Every generator that uses noise seeds its own
## RandomNumberGenerator from a constant, so key "impact_wood" produces the same
## bytes on every run. `audio_tools.gd` asserts that the unfreeze sample is the
## exact reverse of the freeze sample; that check is only meaningful if the two
## are generated from a repeatable source.
##
## FORMAT. 16-bit mono PCM at RATE. 16-bit because `AudioStreamWAV` supports
## it natively with no import step, mono because every voice in this game is an
## `AudioStreamPlayer3D` and Godot spatialises mono properly. RATE is 32000:
## it puts the Nyquist limit at 16 kHz, above every partial the metal voice
## uses (4.8 kHz), and costs 40% less memory and generation time than 44100.

const RATE := 32000

## Full-scale is 0.94 rather than 1.0. Hard rule for the mix: nothing clips.
## A sample generated to exactly 1.0 clips the moment two voices overlap or a
## pitch_scale above 1 resamples through an interpolator that overshoots.
const HEADROOM := 0.94


# =====================================================================
#  sources
# =====================================================================
static func silence(n: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(maxi(n, 0))
	return out


## White noise in [-1, 1], from a named seed so the same key is the same bytes.
static func noise(n: int, seed_value: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out := PackedFloat32Array()
	out.resize(maxi(n, 0))
	for i in out.size():
		out[i] = rng.randf_range(-1.0, 1.0)
	return out


## A sum of exponentially decaying sinusoids — the sound of a struck solid.
## `partials` is an Array of [freq_hz, amplitude, tau_seconds] (an optional
## fourth element is a starting phase in radians).
static func modal(n: int, partials: Array) -> PackedFloat32Array:
	var out := silence(n)
	var inv := 1.0 / float(RATE)
	for p in partials:
		var a: Array = p
		var f := float(a[0])
		var amp := float(a[1])
		var tau := maxf(float(a[2]), 1e-4)
		var ph := float(a[3]) if a.size() > 3 else 0.0
		var w := TAU * f * inv
		var k := -inv / tau
		for i in n:
			out[i] += amp * exp(k * float(i)) * sin(w * float(i) + ph)
	return out


## A chirp from f0 to f1 over the whole buffer. `curve` shapes the sweep:
## 1.0 linear in frequency, >1 spends longer low (a "rising zap" that takes off
## at the end), <1 the reverse.
static func sweep(n: int, f0: float, f1: float, tau: float,
		curve: float = 1.0) -> PackedFloat32Array:
	var out := silence(n)
	var inv := 1.0 / float(RATE)
	var phase := 0.0
	for i in n:
		var u := float(i) / maxf(float(n - 1), 1.0)
		var f: float = lerpf(f0, f1, pow(u, curve))
		phase += TAU * f * inv
		out[i] = exp(-float(i) * inv / maxf(tau, 1e-4)) * sin(phase)
	return out


# =====================================================================
#  shaping
# =====================================================================
## One-pole lowpass. `cutoff` in Hz.
static func lowpass(buf: PackedFloat32Array, cutoff: float) -> PackedFloat32Array:
	var x := exp(-TAU * maxf(cutoff, 1.0) / float(RATE))
	var a := 1.0 - x
	var y := 0.0
	var out := buf.duplicate()
	for i in out.size():
		y = a * out[i] + x * y
		out[i] = y
	return out


## One-pole highpass, as the complement of the lowpass above.
static func highpass(buf: PackedFloat32Array, cutoff: float) -> PackedFloat32Array:
	var lp := lowpass(buf, cutoff)
	var out := buf.duplicate()
	for i in out.size():
		out[i] -= lp[i]
	return out


## A two-pole resonant bandpass — the "grit" filter. `q` is the resonance;
## 4-12 reads as a ringing band, above that it starts to sound like a mode.
static func resonator(buf: PackedFloat32Array, freq: float, q: float) -> PackedFloat32Array:
	var w := TAU * maxf(freq, 1.0) / float(RATE)
	var r := exp(-w / (2.0 * maxf(q, 0.5)))
	var a1 := 2.0 * r * cos(w)
	var a2 := -r * r
	var g := (1.0 - r) * sqrt(1.0 + r * r - 2.0 * r * cos(2.0 * w))
	var out := buf.duplicate()
	var y1 := 0.0
	var y2 := 0.0
	for i in out.size():
		var y := g * out[i] + a1 * y1 + a2 * y2
		out[i] = y
		y2 = y1
		y1 = y
	return out


## Multiply in an exponential decay of time constant `tau`.
static func decay(buf: PackedFloat32Array, tau: float) -> PackedFloat32Array:
	var out := buf.duplicate()
	var k := -1.0 / (float(RATE) * maxf(tau, 1e-4))
	for i in out.size():
		out[i] *= exp(k * float(i))
	return out


## Round off the first `seconds` so the buffer does not start on a step. A
## sample that begins at full amplitude clicks on every play, and the click is
## broadband — it would show up in the brightness measurement as a material
## property that is really an artefact.
static func attack(buf: PackedFloat32Array, seconds: float) -> PackedFloat32Array:
	var out := buf.duplicate()
	var n := mini(int(seconds * RATE), out.size())
	for i in n:
		var u := float(i) / maxf(float(n), 1.0)
		out[i] *= u * u * (3.0 - 2.0 * u)          # smoothstep
	return out


## ...and the same at the end, so a truncated tail does not click either.
static func fade_out(buf: PackedFloat32Array, seconds: float) -> PackedFloat32Array:
	var out := buf.duplicate()
	var n := mini(int(seconds * RATE), out.size())
	var last := out.size() - 1
	for i in n:
		var u := float(i) / maxf(float(n), 1.0)
		out[last - i] *= u * u * (3.0 - 2.0 * u)
	return out


static func gain(buf: PackedFloat32Array, g: float) -> PackedFloat32Array:
	var out := buf.duplicate()
	for i in out.size():
		out[i] *= g
	return out


## Sample-wise sum. The shorter buffer is treated as zero past its end.
static func mix(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var n := maxi(a.size(), b.size())
	var out := silence(n)
	for i in a.size():
		out[i] = a[i]
	for i in b.size():
		out[i] += b[i]
	return out


static func peak(buf: PackedFloat32Array) -> float:
	var p := 0.0
	for v in buf:
		p = maxf(p, absf(v))
	return p


## Scale so the loudest sample sits at `to`. Every stream in the bank is
## normalised, so the relative loudness of two sounds is a mixing decision made
## in `audio_director.gd` in decibels, not an accident of how many partials the
## generator happened to sum.
static func normalize(buf: PackedFloat32Array, to: float = HEADROOM) -> PackedFloat32Array:
	var p := peak(buf)
	if p < 1e-6:
		return buf.duplicate()
	return gain(buf, to / p)


static func reverse(buf: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(buf.size())
	var last := buf.size() - 1
	for i in buf.size():
		out[i] = buf[last - i]
	return out


## MAKE A BUFFER SEAMLESS. A looped noise or hum whose end does not meet its
## start ticks once per loop, which on the thruster (a 0.4 s loop) is a
## metronome. Crossfading the last `seconds` into an equal length taken from
## just before the head makes the join continuous. The returned buffer is
## shorter by that fade.
static func loopify(buf: PackedFloat32Array, seconds: float) -> PackedFloat32Array:
	var f := mini(int(seconds * RATE), buf.size() / 3)
	if f <= 1:
		return buf.duplicate()
	var n := buf.size() - f
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = buf[i]
	for i in f:
		var u := float(i) / float(f)
		out[i] = lerpf(buf[n + i], buf[i], u)
	return out


# =====================================================================
#  packaging
# =====================================================================
## Floats -> a playable 16-bit mono AudioStreamWAV.
static func to_wav(buf: PackedFloat32Array, looped: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for i in buf.size():
		var v := int(round(clampf(buf[i], -1.0, 1.0) * 32767.0))
		v = clampi(v, -32768, 32767)
		if v < 0:
			v += 65536
		bytes[i * 2] = v & 0xFF
		bytes[i * 2 + 1] = (v >> 8) & 0xFF
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = bytes
	if looped:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = maxi(buf.size() - 1, 1)
	return s


## The inverse, so a scenario measures WHAT SHIPS rather than what the generator
## meant. Every waveform assertion in tests/scenarios/audio_*.gd decodes the
## real `AudioStreamWAV.data` through this.
static func decode(stream: AudioStreamWAV) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if stream == null or stream.format != AudioStreamWAV.FORMAT_16_BITS:
		return out
	var bytes := stream.data
	var n := bytes.size() / 2
	out.resize(n)
	for i in n:
		var v: int = bytes[i * 2] | (bytes[i * 2 + 1] << 8)
		if v >= 32768:
			v -= 65536
		out[i] = float(v) / 32767.0
	return out


static func seconds(buf: PackedFloat32Array) -> float:
	return float(buf.size()) / float(RATE)


static func samples(secs: float) -> int:
	return maxi(int(secs * RATE), 1)
