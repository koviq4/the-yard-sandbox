extends Node3D

## `Sfx` — THE ONE PLACE SOUND HAPPENS. Autoload. Owns the buses, the voice
## pool, the ducking, the impact detector and every signal connection from the
## rest of the game.
##
## It is an autoload for the same reason `Sandbox` is: it has to be listening
## before the first prop exists, it must survive whatever the scene tree does to
## itself, and every scenario gets it without editing main.tscn.
##
## ================================ THE FIVE RULES ==========================
##
## 1. **NOTHING POLLS THE GAME'S LOGIC.** Every sound is hung on a signal that
##    was already there: `GripBeam.grabbed/released/froze/thawed`,
##    `ToolManager.tool_fired`, `SandboxTool.attached`, `SpawnMenu.opened/
##    closed/spawned`, `ContextMenu.opened/closed`, `Sandbox.cleaned/loaded/
##    undone`. Not one line was added to a tool to make a noise. The one thing
##    that IS swept per physics frame is prop velocity, and only because
##    "how fast was it going the instant before it hit" is not a signal
##    anything emits (see IMPACTS below).
##
## 2. **NOTHING LOOPS AFTER ITS EMITTER IS GONE.** §7's last line. A looping
##    voice is an `AudioStreamPlayer3D` CHILD OF THE THING MAKING IT — the held
##    prop for the beam hum, the ThrusterLink for the jet — so a delete, an
##    undo, a cleanup or a load frees the sound with the object, by the same
##    `queue_free()`, with no bookkeeping to get wrong. On top of that,
##    `_process` sweeps the loop register for orphans, and `Sandbox.cleaned` /
##    `Sandbox.loaded` call `silence_all()`. Three independent guarantees,
##    because this is the failure the brief names first.
##
## 3. **THE VOICE COUNT IS CAPPED, ALWAYS.** §9's budget is a frame-time budget
##    and audio spends it too. `MAX_VOICES` one-shot players are pooled and
##    reused forever; a 400-prop cleanup cannot allocate 400 of anything. When
##    the pool is full the quietest, oldest voice is stolen — and if the new
##    sound is quieter than the one it would evict, the new sound is simply not
##    played. Silence is cheaper than a wrong steal.
##
## 4. **THE MIX HAS HEADROOM.** Two buses: `Sfx` carries everything, `Blast`
##    carries explosions only and is never ducked. A detonation pulls `Sfx`
##    down by DUCK_DB and releases it over DUCK_RELEASE, which is §7's
##    "everything ducks slightly under an explosion". Every generated buffer is
##    normalised to 0.94 and every voice is played BELOW 0 dB, so nothing
##    clips.
##
## 5. **THE TESTS READ THE GRAPH, NOT THE AIR.** A builder cannot listen to
##    their own work here. So every play() records what it did — key, pitch,
##    volume, position, the mass and speed that produced it — into a rolling
##    log that `tests/scenarios/audio_*.gd` asserts on, and the pool, the loop
##    register and the duck level are all readable.
##
## ================================== IMPACTS ===============================
##
## Two things have to be true at once and neither is free:
##
##   * **the sound must know the impact speed.** `body_entered` fires AFTER the
##    solver has already resolved the collision, so the body's velocity at that
##    moment is the post-bounce one — a crate landing at 6 m/s reports 0.4. So
##    every prop's velocity is recorded at the top of each physics frame, and
##    the impact uses the value from BEFORE the step that produced the contact.
##
##   * **a settling pile must not machine-gun.** Three independent brakes:
##    a velocity floor (MIN_SPEED), a PER-BODY cooldown that DOUBLES with every
##    repeat inside QUIET_RESET seconds (so the first bounce is loud, the
##    second is allowed, and the twelfth is not), and a global rate limit.
##    Measured in `tests/scenarios/audio_pile.gd` with a real twelve-prop pile.
##
## Contact monitoring is switched on from here, on the bodies this file already
## watches — no edit to `Props.spawn()`. Note that `GripBeam._grab()` saves and
## restores `contact_monitor` around a carry, so it hands back the value we set
## and a carried prop still clonks when you swing it into a wall.

const BUS_MASTER := "Master"
const BUS_SFX := "Sfx"
const BUS_BLAST := "Blast"

## Pool size. 16 concurrent 3D voices is more than a listener can separate and
## roughly 2% of a frame on this laptop; the pile and budget scenarios prove it
## is never exceeded.
const MAX_VOICES := 16
## ...of which impacts may hold this many. A pile must not be able to starve
## the tool zap or the beam.
const MAX_IMPACT_VOICES := 8
## Looping voices (beam hum + thrusters). A contraption with more thrusters than
## this gets the loudest ones.
const MAX_LOOPS := 10
## The rolling event log the scenarios read.
const LOG_MAX := 400

# ------------------------------------------------------------- impacts ----
## Below this relative speed an impact is silent. §7: "a settling pile must not
## machine-gun". 1.15 m/s is a 7 cm drop — you cannot see it land either.
const MIN_SPEED := 1.15
## The speed the loudness curve tops out at.
const LOUD_SPEED := 11.0
## First cooldown after a body makes a noise; doubles per repeat, four times.
const COOL_BASE := 0.09
const COOL_DOUBLINGS := 3
## A body quiet for this long is no longer "settling" and its streak resets.
const QUIET_RESET := 1.2
## Two bodies hitting each other are ONE impact, not two.
const PAIR_WINDOW := 0.08
## Global brake: at most this many impact voices may start in RATE_WINDOW.
## MEASURED, NOT GUESSED, and twice. At 3-per-0.12 s the twelve-prop pile in
## audio_pile.gd put NINE voices inside four tenths of a second — 22 clicks a
## second, which is exactly the burst §7 forbids. 4-per-0.28 s brought that to
## seven, still audibly a rattle. 3 per 0.25 s is the setting that ships: it
## caps the sustained impact rate at TWELVE A SECOND and, because the limiter
## is a sliding window, it also gives a hard guarantee that no 0.25 s of game
## time anywhere can ever contain more than three impact voices — which is
## what `audio_pile.gd` asserts, against these two constants rather than
## against a number typed into the test.
##
## It is a GLOBAL brake on impacts only. Tool zaps, the beam and the boom do
## not pass through it, so a detonation still cracks at full rate over the top
## of whatever the debris is doing.
const RATE_MAX := 3
const RATE_WINDOW := 0.25

## The mass an impact is "normal" at. Pitch is REF_MASS/mass to the MASS_ALPHA.
const REF_MASS := 25.0
const MASS_ALPHA := 0.23
const PITCH_FLOOR := 0.55
const PITCH_CEIL := 1.85

# ---------------------------------------------------------------- mixing ---
const DUCK_DB := -8.5              ## §7: "everything ducks SLIGHTLY"
const DUCK_HOLD := 0.22
const DUCK_RELEASE := 0.85

const IMPACT_DB_MIN := -30.0
const IMPACT_DB_MAX := -5.0
const UNIT_IMPACT := 5.0
const UNIT_TOOL := 4.5
const UNIT_BEAM := 3.5
const UNIT_JET := 6.0
const UNIT_BLAST := 34.0
const MAX_DIST_NEAR := 70.0
const MAX_DIST_BLAST := 260.0

var _pool: Array[AudioStreamPlayer3D] = []
var _voice: Dictionary = {}        # instance id -> {key, kind, db, at, prio}
var _ui_pool: Array[AudioStreamPlayer] = []
var _loops: Array = []             # [{player, key, host, kind}]
var _log: Array = []
var _peak_voices := 0
var _now := 0.0
var _duck := 0.0
var _duck_hold := 0.0
var _sfx_bus := 0
var _blast_bus := 0

var _watch: Dictionary = {}        # body id -> {v, hit, streak}
var _pairs: Dictionary = {}
var _rate: Array = []
var _prune_t := 0.0
var _hook_t := 999.0
var _hums: Dictionary = {}         # GripBeam id -> {player, body, beam, pos}
var _hooked: Dictionary = {}
var _muted := false
var _gen_us := 0


func _ready() -> void:
	name = "Sfx"
	process_priority = -50
	_make_buses()
	var t0 := Time.get_ticks_usec()
	AudioBank.prewarm()
	_gen_us = Time.get_ticks_usec() - t0
	print("[SFX] generated %d streams in %.1f ms" % [AudioBank.built(), _gen_us / 1000.0])


# =====================================================================
#  buses — built in code so the project needs no default_bus_layout.tres
# =====================================================================
func _make_buses() -> void:
	_sfx_bus = _bus(BUS_SFX)
	_blast_bus = _bus(BUS_BLAST)


func _bus(bus_name: String) -> int:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		return idx
	idx = AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, BUS_MASTER)
	AudioServer.set_bus_volume_db(idx, 0.0)
	return idx


# =====================================================================
#  the frame
# =====================================================================
func _process(delta: float) -> void:
	_now += delta
	_update_duck(delta)
	_sweep_loops()
	_update_hums()
	_hook_t += delta
	if _hook_t >= 0.35:
		_hook_t = 0.0
		_hook_signals()
	var live := active_voices()
	_peak_voices = maxi(_peak_voices, live)


func _update_duck(delta: float) -> void:
	if _duck >= -0.01:
		return
	if _duck_hold > 0.0:
		_duck_hold -= delta
		return
	# Exponential release toward 0 dB, plus a floor step so it provably lands.
	_duck = minf(_duck * exp(-delta / (DUCK_RELEASE / 3.0)) + delta * 0.5, 0.0)
	if _duck > -0.05:
		_duck = 0.0
	AudioServer.set_bus_volume_db(_sfx_bus, _duck)


## THE ONE SAFE WAY TO GET A PLAYER BACK OUT OF A REGISTER. Everything in
## `_loops` and `_hums` is a reference to a node some other system may have
## freed a frame ago, and a freed object survives in a Variant as a poisoned
## value that throws the moment it is assigned to a typed variable. So: check
## first, cast second, never the other way round.
static func _live_player(v: Variant) -> AudioStreamPlayer3D:
	if not is_instance_valid(v):
		return null
	return v as AudioStreamPlayer3D


## §7's last line, enforced every frame regardless of who deleted what.
func _sweep_loops() -> void:
	var i := _loops.size() - 1
	while i >= 0:
		var e: Dictionary = _loops[i]
		# READ THESE UNTYPED. A `var p: AudioStreamPlayer3D = e.get("player")`
		# on an entry whose player has already been freed does not give null —
		# it raises "Trying to assign invalid previously freed instance" and
		# ABORTS THIS FUNCTION, which is exactly how the loop register filled up
		# with dead entries that no sweep could ever reach. Measured: after four
		# teardowns the register held four ghosts. `is_instance_valid()` is the
		# only safe thing to do with a Variant that may hold a freed object.
		var p := _live_player(e.get("player"))
		var hv: Variant = e.get("host")
		var host: Node = hv if is_instance_valid(hv) else null
		var dead := p == null
		if not dead:
			dead = host == null or not is_instance_valid(host) \
					or host.is_queued_for_deletion() or not host.is_inside_tree()
		if dead:
			if is_instance_valid(p):
				p.stop()
				p.queue_free()
			_loops.remove_at(i)
		i -= 1


# =====================================================================
#  hooking the rest of the game up — lazily, because tools, menus and the
#  Sandbox session all appear at different points in the boot.
# =====================================================================
func _hook_signals() -> void:
	var tree := get_tree()
	if tree == null:
		return
	for n in tree.get_nodes_in_group("grip_beam"):
		if _mark(n):
			n.connect("grabbed", _on_grabbed.bind(n))
			n.connect("released", _on_released.bind(n))
			n.connect("froze", _on_froze)
			n.connect("thawed", _on_thawed)
	for n in tree.get_nodes_in_group("tool_manager"):
		if _mark(n):
			n.connect("tool_fired", _on_tool_fired)
	for n in tree.get_nodes_in_group("tool_overlay"):
		if not n.has_signal("opened") or not n.has_signal("closed"):
			continue
		if _mark(n):
			n.connect("opened", _on_ui_open)
			n.connect("closed", _on_ui_close)
			if n.has_signal("spawned"):
				n.connect("spawned", _on_ui_spawned)
	var sb := get_node_or_null("/root/Sandbox")
	if sb != null and _mark(sb):
		sb.connect("cleaned", _on_world_wiped)
		sb.connect("loaded", _on_world_loaded)
		sb.connect("undone", _on_undone)


func _mark(n: Object) -> bool:
	var id := n.get_instance_id()
	if _hooked.has(id):
		return false
	_hooked[id] = true
	return true


# =====================================================================
#  the Grip Beam  (§7: hum / thunk / whoop, and the freeze ting)
# =====================================================================
func _on_grabbed(body: PhysicsBody3D, point: Vector3, beam: Node) -> void:
	play("beam_grab", point, {"kind": "beam", "db": -9.0, "unit": UNIT_BEAM})
	if body == null or not is_instance_valid(body):
		return
	var p := loop_on("beam_hum", body as Node3D,
			{"kind": "beam", "db": -16.0, "unit": UNIT_BEAM})
	if p != null:
		_hums[beam.get_instance_id()] = {
			"player": p, "body": body, "beam": beam,
			"pos": (body as Node3D).global_position,
		}


func _on_released(body: PhysicsBody3D, _v: Vector3, beam: Node) -> void:
	var key := beam.get_instance_id()
	var at := Vector3.ZERO
	if _hums.has(key):
		var e: Dictionary = _hums[key]
		at = e.get("pos", Vector3.ZERO)
		var p := _live_player(e.get("player"))
		if p != null:
			at = p.global_position
			stop_loop(p)
		_hums.erase(key)
	if body != null and is_instance_valid(body):
		at = (body as Node3D).global_position
	play("beam_release", at, {"kind": "beam", "db": -10.0, "unit": UNIT_BEAM})


## The hum's pitch. §7: "pitch rising slightly with the mass of what's on the
## beam"; §8: "beam hum that pitches up with load". Both, and they are two
## different terms — the mass is the standing load, the tracking error is the
## instantaneous one (the metres the prop is trailing the target, which is the
## same number the beam's own brightness is driven from, so the sound and the
## picture cannot disagree).
func _update_hums() -> void:
	for key in _hums.keys():
		var e: Dictionary = _hums[key]
		var p := _live_player(e.get("player"))     # untyped read; see _sweep_loops
		var body: Variant = e.get("body")
		var beam: Variant = e.get("beam")
		if p == null or not is_instance_valid(body) \
				or not is_instance_valid(beam) or beam.held_body() != body:
			if p != null:
				stop_loop(p)
			_hums.erase(key)
			continue
		e["pos"] = (body as Node3D).global_position
		var m := 10.0
		if body is RigidBody3D:
			m = maxf((body as RigidBody3D).mass, 0.1)
		var strain := clampf(beam.tracking_error() / 1.2, 0.0, 1.0)
		p.pitch_scale = hum_pitch(m) * (1.0 + 0.12 * strain)
		p.volume_db = -16.0 + 4.0 * strain


## THE PITCH THE LIVE HUM VOICE IS ACTUALLY RUNNING AT for this beam, or 0.0 if
## it is not humming. §7's "pitch rising slightly with the mass of what's on the
## beam" is only real if the mass reaches the VOICE, not merely the static curve
## below, and a check that calls hum_pitch() directly would pass with the whole
## of _update_hums() deleted. tests/scenarios/critic_grip_weight.gd case 3 reads
## this on a real carry, standing still, with a 3 kg plank and a 760 kg ramp.
func hum_pitch_live(beam: Node) -> float:
	if beam == null or not is_instance_valid(beam):
		return 0.0
	var key := beam.get_instance_id()
	if not _hums.has(key):
		return 0.0
	var p := _live_player((_hums[key] as Dictionary).get("player"))
	return p.pitch_scale if p != null else 0.0


## 5 kg -> 0.80, 25 kg -> 1.00, 200 kg -> 1.28, 800 kg -> 1.45. Deliberately a
## narrow range: §7 says the pitch rises SLIGHTLY. 3 kg -> 0.72 and 760 kg ->
## 1.44, i.e. an octave across the library, which critic_grip_weight measures on
## the running voice rather than assuming.
static func hum_pitch(mass: float) -> float:
	return clampf(1.0 + 0.30 * (log(maxf(mass, 0.1) / REF_MASS) / log(10.0)),
			0.70, 1.55)


func _on_froze(body: PhysicsBody3D) -> void:
	if body != null and is_instance_valid(body):
		play("freeze_ting", (body as Node3D).global_position,
				{"kind": "state", "db": -13.0, "unit": UNIT_BEAM})


func _on_thawed(body: PhysicsBody3D) -> void:
	if body != null and is_instance_valid(body):
		play("unfreeze_ting", (body as Node3D).global_position,
				{"kind": "state", "db": -13.0, "unit": UNIT_BEAM})


# =====================================================================
#  the Multi-Tool  (§7: "a rising zap on fire, per-tool flavoured")
# =====================================================================
func _on_tool_fired(tool_name: String, point: Vector3) -> void:
	play(AudioBank.zap_key(tool_name), point,
			{"kind": "tool", "db": -8.0, "unit": UNIT_TOOL, "tool": tool_name})


# =====================================================================
#  the UI  (§8: "soft UI ticks")
# =====================================================================
func _on_ui_open() -> void:
	play_ui("ui_open", -14.0)

func _on_ui_close() -> void:
	play_ui("ui_close", -15.0)

func _on_ui_spawned(_id: String, _node: Node) -> void:
	play_ui("ui_spawn", -13.0)

func _on_undone(_text: String) -> void:
	play_ui("ui_tick", -15.0)


func _on_world_wiped(_count: int) -> void:
	silence_all()

func _on_world_loaded(_slot: String, _count: int) -> void:
	silence_all()


# =====================================================================
#  the public voice API
# =====================================================================
## Fire a one-shot at a world position. `opts`: kind, db, pitch, unit, max_dist,
## bus, plus anything a caller wants recorded in the log. Returns the voice, or
## null when the budget refused it.
func play(key: String, at: Vector3, opts: Dictionary = {}) -> AudioStreamPlayer3D:
	if _muted:
		return null
	var stream := AudioBank.stream(key)
	if stream == null:
		return null
	var kind := String(opts.get("kind", "misc"))
	var db := float(opts.get("db", -10.0))
	var p := _acquire(kind, db)
	if p == null:
		_record(key, kind, at, opts, null, true)
		return null
	p.stream = stream
	p.global_position = at
	p.pitch_scale = clampf(float(opts.get("pitch", 1.0)), 0.05, 4.0)
	p.volume_db = db
	p.unit_size = float(opts.get("unit", UNIT_IMPACT))
	p.max_distance = float(opts.get("max_dist", MAX_DIST_NEAR))
	p.bus = String(opts.get("bus", BUS_SFX))
	p.play()
	# `until` IS THE BUSY FLAG, and `p.playing` alone is not enough. A hundred
	# play() calls inside ONE frame all see the same `_now`, and if the second
	# call reads a stale `playing` off the voice the first call just started it
	# hands the same player out again and the cap never engages. The stream's
	# own length, divided by the pitch it is being played at, is exactly how
	# long this voice is spoken for.
	var secs := 0.0
	if stream.get_length() > 0.0:
		secs = stream.get_length() / maxf(p.pitch_scale, 0.05)
	_voice[p.get_instance_id()] = {"key": key, "kind": kind, "db": db,
			"at": _now, "until": _now + secs}
	_record(key, kind, at, opts, p, false)
	return p


## A LOOPING VOICE, PARENTED TO WHAT IS MAKING IT. That parentage IS the
## lifetime guarantee (rule 2 above) — do not "improve" this into a pooled
## player that follows a target, because then a `queue_free()` somewhere else in
## the game leaves a hum in an empty yard.
func loop_on(key: String, host: Node3D, opts: Dictionary = {}) -> AudioStreamPlayer3D:
	if _muted or host == null or not is_instance_valid(host):
		return null
	var stream := AudioBank.stream(key)
	if stream == null:
		return null
	if _loops.size() >= MAX_LOOPS:
		return null
	var p := AudioStreamPlayer3D.new()
	p.name = "sfx_%s" % key
	p.stream = stream
	p.bus = String(opts.get("bus", BUS_SFX))
	p.volume_db = float(opts.get("db", -14.0))
	p.pitch_scale = clampf(float(opts.get("pitch", 1.0)), 0.05, 4.0)
	p.unit_size = float(opts.get("unit", UNIT_BEAM))
	p.max_distance = float(opts.get("max_dist", MAX_DIST_NEAR))
	p.add_to_group(GROUP_LOOP)
	host.add_child(p)
	if opts.has("offset"):
		p.position = opts["offset"]
	p.play()
	_loops.append({"player": p, "key": key, "host": host,
			"kind": String(opts.get("kind", "loop"))})
	_record(key, String(opts.get("kind", "loop")), host.global_position, opts, p, false)
	return p


const GROUP_LOOP := "sfx_loop"
const GROUP_VOICE := "sfx_voice"


func stop_loop(p: AudioStreamPlayer3D) -> void:
	for i in _loops.size():
		if (_loops[i] as Dictionary).get("player") == p:
			_loops.remove_at(i)
			break
	if is_instance_valid(p):
		p.stop()
		p.queue_free()


## THE BANG, and the only thing that ducks the rest of the mix.
func boom(at: Vector3, radius: float = 6.0) -> AudioStreamPlayer3D:
	var scale := clampf(radius / 6.0, 0.4, 2.6)
	var p := play("dynamite_boom", at, {
		"kind": "blast", "bus": BUS_BLAST,
		"db": -2.0, "pitch": clampf(1.18 - 0.22 * scale, 0.6, 1.3),
		"unit": UNIT_BLAST * scale, "max_dist": MAX_DIST_BLAST,
	})
	duck()
	return p


## Pull everything on the Sfx bus down, then let it back up. Called by boom();
## exposed so a later wave (a big water splash, a collapsing stack) can use the
## same gesture rather than inventing a second one.
func duck(amount_db: float = DUCK_DB) -> void:
	_duck = minf(_duck, amount_db)
	_duck_hold = DUCK_HOLD
	AudioServer.set_bus_volume_db(_sfx_bus, _duck)


## Stop every voice and free every loop, right now. The nuclear option behind
## cleanup and load.
func silence_all() -> void:
	for v in _pool:
		if is_instance_valid(v):
			v.stop()
	_voice.clear()
	for e in _loops:
		var lp := _live_player((e as Dictionary).get("player"))
		if lp != null:
			lp.stop()
			lp.queue_free()
	_loops.clear()
	_hums.clear()
	for u in _ui_pool:
		if is_instance_valid(u):
			u.stop()


# =====================================================================
#  the pool
# =====================================================================
func _acquire(kind: String, db: float) -> AudioStreamPlayer3D:
	if kind == "impact" and _count_kind("impact") >= MAX_IMPACT_VOICES:
		return _steal("impact", db)
	for idle in _pool:
		if is_instance_valid(idle) and not _busy(idle):
			return idle
	if _pool.size() < MAX_VOICES:
		var fresh := AudioStreamPlayer3D.new()
		fresh.name = "voice_%02d" % _pool.size()
		fresh.add_to_group(GROUP_VOICE)
		fresh.max_polyphony = 1
		add_child(fresh)
		_pool.append(fresh)
		return fresh
	return _steal("", db)


## Take the voice with the lowest claim on the pool: quietest first, oldest as
## the tie-break. Refuses if the new sound is quieter than what it would evict —
## stealing a loud clang to play a distant tick is worse than dropping the tick.
func _steal(kind: String, db: float) -> AudioStreamPlayer3D:
	var best: AudioStreamPlayer3D = null
	var best_db := 1e9
	var best_at := 1e9
	for v in _pool:
		if not is_instance_valid(v) or not _busy(v):
			continue
		var e: Dictionary = _voice.get(v.get_instance_id(), {})
		if kind != "" and String(e.get("kind", "")) != kind:
			continue
		var edb := float(e.get("db", 0.0))
		var eat := float(e.get("at", 0.0))
		if edb < best_db or (is_equal_approx(edb, best_db) and eat < best_at):
			best = v
			best_db = edb
			best_at = eat
	if best == null:
		return null
	if db < best_db - 0.001:
		return null
	best.stop()
	_voice.erase(best.get_instance_id())
	return best


## Is this pool voice still spoken for? See the note in play().
func _busy(p: AudioStreamPlayer3D) -> bool:
	if p.playing:
		return true
	var e: Dictionary = _voice.get(p.get_instance_id(), {})
	return _now < float(e.get("until", -1.0))


func _count_kind(kind: String) -> int:
	var n := 0
	for v in _pool:
		if is_instance_valid(v) and _busy(v) \
				and String((_voice.get(v.get_instance_id(), {}) as Dictionary).get("kind", "")) == kind:
			n += 1
	return n


## The UI ticks are NOT positional — a menu is not somewhere in the yard.
func play_ui(key: String, db: float = -14.0) -> AudioStreamPlayer:
	if _muted:
		return null
	var stream := AudioBank.stream(key)
	if stream == null:
		return null
	var p: AudioStreamPlayer = null
	for c in _ui_pool:
		if is_instance_valid(c) and not c.playing:
			p = c
			break

	if p == null:
		if _ui_pool.size() >= 4:
			p = _ui_pool[0]
			p.stop()
		else:
			p = AudioStreamPlayer.new()
			p.name = "ui_%d" % _ui_pool.size()
			p.bus = BUS_SFX
			add_child(p)
			_ui_pool.append(p)
	p.stream = stream
	p.volume_db = db
	p.play()
	_record(key, "ui", Vector3.ZERO, {}, null, false)
	return p


# =====================================================================
#  IMPACTS — the velocity sweep, the contact hook and the three brakes
# =====================================================================
func _physics_process(delta: float) -> void:
	var tree := get_tree()
	if tree == null:
		return
	_prune_t += delta
	for n in tree.get_nodes_in_group("prop"):
		var rb := n as RigidBody3D
		if rb == null or rb.is_queued_for_deletion():
			continue
		var id := rb.get_instance_id()
		var e: Dictionary = _watch.get(id, {})
		if e.is_empty():
			e = {"v": Vector3.ZERO, "hit": -99.0, "streak": 0}
			_watch[id] = e
			_arm(rb)
		e["v"] = rb.linear_velocity
	if _prune_t >= 2.0:
		_prune_t = 0.0
		_prune()


func _prune() -> void:
	for id in _watch.keys():
		if not is_instance_valid(instance_from_id(int(id))):
			_watch.erase(id)
	for k in _pairs.keys():
		if _now - float(_pairs[k]) > 2.0:
			_pairs.erase(k)
	for hid in _hooked.keys():
		if not is_instance_valid(instance_from_id(int(hid))):
			_hooked.erase(hid)


## Switch a prop's contact reporting on, once, and remember that we did.
func _arm(rb: RigidBody3D) -> void:
	if rb.has_meta("sfx_armed"):
		return
	rb.set_meta("sfx_armed", true)
	rb.max_contacts_reported = maxi(rb.max_contacts_reported, 4)
	rb.contact_monitor = true
	rb.body_entered.connect(_on_contact.bind(rb))


func _on_contact(other: Node, rb: RigidBody3D) -> void:
	if _muted or rb == null or not is_instance_valid(rb) or rb.is_queued_for_deletion():
		return
	var id := rb.get_instance_id()
	var e: Dictionary = _watch.get(id, {})
	if e.is_empty():
		return

	# --- speed: the velocity from BEFORE the step that made this contact ---
	var v: Vector3 = e.get("v", Vector3.ZERO)
	var ov := Vector3.ZERO
	if other is RigidBody3D and not (other as RigidBody3D).freeze:
		var oe: Dictionary = _watch.get(other.get_instance_id(), {})
		ov = oe.get("v", (other as RigidBody3D).linear_velocity)
	var speed := (v - ov).length()
	if speed < MIN_SPEED:
		return

	# --- brake 1: one impact per PAIR, not one per body ---
	if other != null and is_instance_valid(other):
		var a := mini(id, other.get_instance_id())
		var b := maxi(id, other.get_instance_id())
		var pk := "%d|%d" % [a, b]
		if _now - float(_pairs.get(pk, -99.0)) < PAIR_WINDOW:
			return
		_pairs[pk] = _now

	# --- brake 2: per-body cooldown, doubling while it keeps happening ---
	var gap := _now - float(e.get("hit", -99.0))
	var streak := int(e.get("streak", 0))
	if gap < COOL_BASE * pow(2.0, float(mini(streak, COOL_DOUBLINGS))):
		return
	e["streak"] = 0 if gap > QUIET_RESET else streak + 1
	e["hit"] = _now

	# --- brake 3: a global ceiling on new impact voices per window ---
	while not _rate.is_empty() and _now - float(_rate[0]) > RATE_WINDOW:
		_rate.remove_at(0)
	if _rate.size() >= RATE_MAX:
		return
	_rate.append(_now)

	var mass := maxf(rb.mass, 0.1)
	var kind := String(rb.get_meta("material_kind", "concrete"))
	# A BODY MAY NAME ITS OWN VOICE. The balloon's shell is `rubber` like the
	# wheel's tyre, but §7 wants a rubbery SQUEAK off a balloon and a dead thump
	# off a tyre — so `balloon_link.gd` stamps `sfx_impact` on its shell and the
	# decision lives with the object rather than as a special case in here.
	var key := String(rb.get_meta("sfx_impact", "")) 
	if key == "" or not AudioBank.has(key):
		key = AudioBank.impact_key(kind)
	play(key, rb.global_position, {
		"kind": "impact",
		"pitch": impact_pitch(mass, speed),
		"db": impact_db(mass, speed),
		"unit": UNIT_IMPACT,
		"material": kind, "mass": mass, "speed": speed,
		"body": id,
	})


## HARD RULE 5, AS ARITHMETIC. Mass sets where the voice sits — a 4 kg cone is
## most of an octave above a 300 kg girder made of the same steel — and speed
## nudges it up on top of that, because a harder strike excites the higher
## modes. Both terms are logarithmic, so the whole 1 kg..900 kg library maps
## into a range a listener can actually hear as "heavy" and "light".
static func impact_pitch(mass: float, speed: float) -> float:
	var m := pow(REF_MASS / maxf(mass, 0.1), MASS_ALPHA)
	var v := 0.90 + 0.30 * clampf((speed - MIN_SPEED) / (LOUD_SPEED - MIN_SPEED), 0.0, 1.0)
	return clampf(m * v, PITCH_FLOOR, PITCH_CEIL)


## Loudness is mostly speed, with a small mass term so a girder landing lands
## harder than a cone at the same speed.
static func impact_db(mass: float, speed: float) -> float:
	var u := clampf(log(1.0 + speed) / log(1.0 + LOUD_SPEED), 0.0, 1.0)
	var m := clampf(log(maxf(mass, 0.1) / REF_MASS) / log(20.0), -1.0, 1.0)
	return clampf(lerpf(IMPACT_DB_MIN, IMPACT_DB_MAX, u) + 3.0 * m,
			IMPACT_DB_MIN, IMPACT_DB_MAX)


# =====================================================================
#  what the scenarios read
# =====================================================================
func _record(key: String, kind: String, at: Vector3, opts: Dictionary,
		p: AudioStreamPlayer3D, dropped: bool) -> void:
	var e := {
		"key": key, "kind": kind, "at": at, "t": _now, "dropped": dropped,
		"pitch": (p.pitch_scale if p != null else float(opts.get("pitch", 1.0))),
		"db": (p.volume_db if p != null else float(opts.get("db", 0.0))),
		"player": p,
	}
	for f in ["material", "mass", "speed", "tool", "body"]:
		if opts.has(f):
			e[f] = opts[f]
	_log.append(e)
	if _log.size() > LOG_MAX:
		_log.remove_at(0)


## Every recorded event, newest last. `kind` filters ("impact", "tool", "beam",
## "state", "ui", "blast", "loop").
func events(kind: String = "") -> Array:
	if kind == "":
		return _log.duplicate()
	var out: Array = []
	for e in _log:
		if String((e as Dictionary).get("kind", "")) == kind:
			out.append(e)
	return out


func clear_events() -> void:
	_log.clear()
	_peak_voices = active_voices()


func active_voices() -> int:
	var n := 0
	for v in _pool:
		if is_instance_valid(v) and v.playing:
			n += 1
	return n


func peak_voices() -> int:
	return _peak_voices


func pool_size() -> int:
	return _pool.size()


func loop_count() -> int:
	return _loops.size()


## Every AudioStreamPlayer3D anywhere in the tree — pool voices included. The
## lifetime scenario asserts this never exceeds the pool after a wipe.
func players_in_tree() -> Array:
	var out: Array = []
	_collect(get_tree().root, out)
	return out


func _collect(n: Node, out: Array) -> void:
	if n is AudioStreamPlayer3D:
		out.append(n)
	for c in n.get_children():
		_collect(c, out)


func orphan_loops() -> int:
	var n := 0
	for lp in get_tree().get_nodes_in_group(GROUP_LOOP):
		if not is_instance_valid(lp):
			continue
		var host := lp.get_parent()
		if host == null or not is_instance_valid(host) or host.is_queued_for_deletion():
			n += 1
	return n


func duck_db() -> float:
	return AudioServer.get_bus_volume_db(_sfx_bus)


func generation_ms() -> float:
	return _gen_us / 1000.0


func set_muted(on: bool) -> void:
	_muted = on
	if on:
		silence_all()


func watched() -> int:
	return _watch.size()


# =====================================================================
#  shutdown
# =====================================================================
## THE PROCESS HAS TO BE ABLE TO DIE. Godot tears the AudioServer down in
## `Main::cleanup()`, i.e. AFTER the SceneTree has finished with its nodes but
## while GDScript's static storage is still holding references — and this file
## is the only thing in the project that keeps a table of `AudioStreamWAV`s in
## a `static var` and hands live playbacks to two dozen players. NOTES.md
## records the symptom (`recursive_mutex lock failed` and an unkillable process
## after `[HARNESS_DONE]`); this is the cheap half of the fix: by the time the
## engine gets to the audio driver, nothing here is playing, no player still
## points at a stream, and the bank's cache is empty.
##
## EXIT_TREE and not PREDELETE, because `get_tree()` is already gone by the
## latter and half of what follows would be a null dereference.
func _notification(what: int) -> void:
	if what != NOTIFICATION_EXIT_TREE and what != NOTIFICATION_WM_CLOSE_REQUEST:
		return
	set_process(false)
	set_physics_process(false)
	for v in _pool:
		if is_instance_valid(v):
			v.stop()
			v.stream = null
	for u in _ui_pool:
		if is_instance_valid(u):
			u.stop()
			u.stream = null
	for e in _loops:
		var lp := _live_player((e as Dictionary).get("player"))
		if lp != null:
			lp.stop()
			lp.stream = null
	_loops.clear()
	_hums.clear()
	_voice.clear()
	_watch.clear()
	AudioBank.forget()
