extends Node3D
class_name EmitterFx

## THE PLUME — §9's "particles are pooled and die with the emitter", and §2 hard
## rule 6's "if you can't SEE the state, it doesn't exist" applied to a device
## whose entire output is the effect.
##
## POOLED, LITERALLY, and the argument is `thruster_fx.gd`'s because this is the
## same machine one nozzle along: `PUFFS` dictionaries are allocated once in
## `_ready()` and the array never grows. A particle that dies is a slot that gets
## reused; when every slot is busy the OLDEST is recycled rather than a new one
## being made. An emitter left running for ten minutes allocates exactly `PUFFS`
## dictionaries in total, and twenty emitters cost twenty times a bounded thing
## rather than an unbounded thing.
##
## AND IT DIES WITH THE EMITTER because it is a CHILD OF THE EMITTER'S BODY.
## There is no global particle manager to leak into and nothing to unregister:
## `EmitterLink._unwind()` frees the fitting, the fitting takes this node, and
## this node is where every live particle's position is stored. A Remover click,
## an undo, a cleanup, a dynamite blast and a save being loaded over the top all
## stop the plume by exactly the same mechanism that removes the device.
##
## ---------------------------------------------------------------------------
## THE PARTICLES LIVE IN WORLD SPACE
## ---------------------------------------------------------------------------
## ...even though the node hangs off the emitter, which is the difference between
## a plume and a party streamer: a puff emitted a second ago belongs where the
## nozzle WAS, so an emitter on a spinner lays down a visible spiral. The mesh
## instances are `top_level` with an identity transform and world-space vertices,
## the same way `rope_link.gd` draws its catenary and `thruster_fx.gd` its smoke.
##
## ---------------------------------------------------------------------------
## THREE EFFECTS, AND WHY EACH ONE IS DRAWN THE WAY IT IS
## ---------------------------------------------------------------------------
##   * **SMOKE** — §3's thruster smoke grey, alpha-blended, slow, expanding,
##     buoyant. It OCCLUDES what is behind it, which is what smoke does; drawing
##     it additively makes grey puffs that brighten the sky.
##   * **STEAM** — the same surface, paler (§3's `#d8d4c8` cord off-white, NOT
##     white — hard rule 4 has no exemption for a particle), shorter-lived,
##     rising harder and growing faster.
##   * **SPARKS** — small, hot, and the only additive layer here, on §3's
##     thruster-flame pair `#ffb84a -> #f25c3d`. They fall under gravity, which
##     is what tells them apart from a flame at a glance. `SPARK_ENERGY` is set
##     against §4's `glow_hdr_threshold` of 1.5 and `tool_emitter.gd`'s scenario
##     counts pure-white pixels in a real frame; it must stay at 0.
##
## ALL THREE ARE DRAWN CULL-DISABLED, through `mat_thruster_smoke.tres` and
## `mat_thruster_flame.tres`. That resource's own header records the bug: a
## camera-facing billboard built as `pos-a-b, pos+a-b, pos+a+b, pos-a+b` comes
## out BACK-facing, and for a whole wave every smoke puff in this game was being
## thrown away by the rasteriser while the code cheerfully reported them alive.
## Counting particles is not looking at them.

## Pool size. 80 slots at the maximum rate of 30/s is a 2.67 s window, longer
## than the longest life below (2.20 s), so the pool never has to recycle a LIVE
## particle at any setting the tool offers — which is what keeps the plume from
## visibly truncating when a player winds the rate up.
const PUFFS := 80

const SMOKE := 0
const STEAM := 1
const SPARKS := 2
const EFFECTS := ["smoke", "steam", "sparks"]

## §3, as LINEAR triples where the surface is additive and as sRGB Colors where
## it is alpha-blended. (NOTES.md on the project's two colour-space conventions:
## vertex COLOR is not converted by Godot.)
const SMOKE_GREY := Color(0.30, 0.30, 0.31)      ## thruster smoke, §3
const STEAM_PALE := Color(0.78, 0.76, 0.72)      ## #d8d4c8, NOT white
const HOT := Vector3(1.0, 0.4793, 0.0685)        ## #ffb84a
const COOL := Vector3(0.8880, 0.1071, 0.0466)    ## #f25c3d

## Below §4's glow_hdr_threshold of 1.5 on every channel, so an emitter's sparks
## do not bloom: §4 hands the glow to "the Grip Beam, tool zaps and thruster
## flames" and an emitter is none of the three.
const SPARK_ENERGY := 1.40

## Per effect: [life s, speed m/s, size m, growth m/s, buoyancy m/s^2, drag 1/s]
##
## THE FIRST VALUES HERE WERE TUNED BY READING A CAPTURED FRAME AND THEY WERE
## WRONG. At `speed 2.4, buoyancy 0.55, drag 1.9` the smoke left the nozzle
## faster than it could pile up and the plume rendered as a thin grey SMEAR
## drifting sideways — 27,671 changed pixels, so the effect was provably being
## drawn, and it still did not read as smoke. What makes a plume is puffs
## OVERLAPPING: slower out of the nozzle, more drag to stop them, and enough
## buoyancy to turn the drift into a column.
const PROFILE := {
	SMOKE:  [2.20, 1.7, 0.165, 0.50, 0.95, 2.4],
	STEAM:  [1.20, 2.3, 0.135, 0.90, 2.20, 3.0],
	## SPARKS ARE THIN, AND THAT IS THE SECOND THING A CAPTURED FRAME CORRECTED.
	## At 0.022 m of half-width they drew as flat peach RECTANGLES lying on the
	## plaza: additive light spread over a large area of an already-sunlit
	## surface is pale by arithmetic, whatever its energy. A spark reads by
	## CONTRAST, so it has to be small — and it has to still be in the air, which
	## is why the life came down to 0.42 s (9.8 m/s^2 for that long is 0.86 m of
	## fall, i.e. it burns out about level with the nozzle).
	SPARKS: [0.42, 9.0, 0.009, -0.004, -9.8, 0.5],
}

## How much of a spark's own path is drawn behind it, in seconds of travel. A
## spark is the one particle here that is read as a STREAK rather than as a
## puff, and 0.055 s at 9 m/s is a 50 cm dash — long enough to have a direction,
## short enough to still be a spark rather than a tracer.
const SPARK_TRAIL := 0.055

static var _smoke_mat: Material = preload("res://assets/materials/mat_thruster_smoke.tres")
static var _flame_mat: Material = preload("res://assets/materials/mat_thruster_flame.tres")

var effect := SMOKE
var _rate := 8.0                   ## particles per second
var _scale := 1.0                  ## the tool's plume setting
var _running := false
var _nozzle := Vector3.ZERO
var _dir := Vector3.RIGHT
var _pool: Array[Dictionary] = []
var _mesh: ImmediateMesh
var _mi: MeshInstance3D
var _budget := 0.0
var _emitted := 0                  ## lifetime count, for the scenario
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	for i in PUFFS:
		_pool.append({"t": 1e9, "p": Vector3.ZERO, "v": Vector3.ZERO, "s": 0.0})
	_mesh = ImmediateMesh.new()
	_mi = MeshInstance3D.new()
	_mi.name = "plume"
	_mi.mesh = _mesh
	_mi.material_override = _smoke_mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_mi.top_level = true
	_mi.extra_cull_margin = 24.0
	add_child(_mi)
	_mi.global_transform = Transform3D.IDENTITY


## Driven by `EmitterLink` every frame: where the nozzle is, which way it points,
## whether it is running, how fast and how big.
func set_jet(nozzle: Vector3, dir: Vector3, running: bool, rate: float,
		size: float) -> void:
	_nozzle = nozzle
	_dir = dir.normalized() if dir.length_squared() > 1e-6 else Vector3.RIGHT
	_running = running
	_rate = maxf(rate, 0.0)
	_scale = clampf(size, 0.4, 2.6)


func set_effect(e: int) -> void:
	if e == effect:
		return
	effect = clampi(e, 0, EFFECTS.size() - 1)
	# Kill what is in the air rather than letting sparks turn into smoke halfway
	# across the plaza: the two are drawn on different surfaces.
	for p in _pool:
		p["t"] = 1e9
	_mi.material_override = _flame_mat if effect == SPARKS else _smoke_mat


static func effect_name(e: int) -> String:
	return String(EFFECTS[clampi(e, 0, EFFECTS.size() - 1)])


# =====================================================================
#  readouts — a scenario reads these rather than trusting the code that sets them
# =====================================================================
func live_particles() -> int:
	var life: float = PROFILE[effect][0]
	var n := 0
	for p in _pool:
		if float(p["t"]) < life:
			n += 1
	return n


func emitted() -> int:
	return _emitted


func running() -> bool:
	return _running


## The world-space AABB the live particles occupy. `tool_emitter.gd` uses it to
## put a camera somewhere the plume is actually in shot.
func plume_aabb() -> AABB:
	var life: float = PROFILE[effect][0]
	var box := AABB()
	var first := true
	for p in _pool:
		if float(p["t"]) >= life:
			continue
		if first:
			box = AABB(p["p"] as Vector3, Vector3.ZERO)
			first = false
		else:
			box = box.expand(p["p"] as Vector3)
	return box


# =====================================================================
#  the pool
# =====================================================================
func _process(delta: float) -> void:
	_emit(delta)
	_age(delta)
	_redraw()


func _emit(delta: float) -> void:
	if not _running or _rate <= 0.0:
		return
	var prof: Array = PROFILE[effect]
	_budget += _rate * delta
	while _budget >= 1.0:
		_budget -= 1.0
		var speed: float = float(prof[1]) * _scale * _rng.randf_range(0.7, 1.25)
		var spread: float = 0.30 if effect != SPARKS else 0.55
		var v := _dir * speed + _scatter(spread * _scale * float(prof[1]) * 0.25)
		_spawn(float(prof[0]), v, float(prof[2]) * _scale * _rng.randf_range(0.8, 1.3))


func _scatter(amount: float) -> Vector3:
	return Vector3(_rng.randfn(0.0, amount), _rng.randfn(0.0, amount),
			_rng.randfn(0.0, amount))


## Take the first dead slot; if every slot is busy, recycle the OLDEST. Never
## grows the array — that is what makes this a pool rather than a list.
func _spawn(life: float, v: Vector3, size: float) -> void:
	var pick := -1
	var oldest := -1.0
	for i in _pool.size():
		var t := float(_pool[i]["t"])
		if t >= life:
			pick = i
			break
		if t > oldest:
			oldest = t
			pick = i
	var p: Dictionary = _pool[pick]
	p["t"] = 0.0
	p["p"] = _nozzle + _dir * 0.02
	p["v"] = v
	p["s"] = size
	_emitted += 1


func _age(delta: float) -> void:
	var prof: Array = PROFILE[effect]
	var life := float(prof[0])
	var buoy := float(prof[4])
	var drag := float(prof[5])
	for p in _pool:
		if float(p["t"]) >= life:
			continue
		p["t"] = float(p["t"]) + delta
		p["p"] = (p["p"] as Vector3) + (p["v"] as Vector3) * delta
		p["v"] = (p["v"] as Vector3) * maxf(1.0 - drag * delta, 0.0) \
				+ Vector3.UP * (buoy * delta)


# =====================================================================
#  drawing
# =====================================================================
func _redraw() -> void:
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam != null else _nozzle + Vector3(0, 0, 6)
	_mesh.clear_surfaces()
	var prof: Array = PROFILE[effect]
	var life := float(prof[0])
	var grow := float(prof[3])
	# NOT "is there a live puff" but "is there a puff the drawer will actually
	# ADD A VERTEX FOR". `ExplosionFx.soft_puff()` refuses anything under
	# `col.a <= 0.001`, and a `surface_begin`/`surface_end` pair with no vertices
	# between them logs `No vertices were added, surface can't be created` — an
	# ERROR line in the engine log. thruster_fx.gd paid for this one first.
	var any := false
	for p in _pool:
		if _alpha(float(p["t"]), life) > 0.0:
			any = true
			break
	if not any:
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in _pool:
		var t := float(p["t"])
		if t >= life:
			continue
		var a := _alpha(t, life)
		if a <= 0.0:
			continue
		var pos: Vector3 = p["p"]
		var r: float = maxf(float(p["s"]) + grow * t, 0.004)
		if effect == SPARKS:
			# A STREAK, NOT A PUFF, AND THAT WAS A REAL FIX. Drawn as a fan the
			# sparks came out as soft peach discs lying on the plaza — a
			# captured frame settled it. A spark is a moving hot point and what
			# the eye reads is the LINE it drew while the shutter was open, so
			# it is drawn along its own velocity, hot at the head and dark at
			# the tail. Additive, so the colour IS the brightness.
			var u := t / life
			var c := HOT.lerp(COOL, u) * (SPARK_ENERGY * a)
			var tail: Vector3 = pos - (p["v"] as Vector3) * SPARK_TRAIL
			_streak(_mesh, pos, tail, eye, r, Color(c.x, c.y, c.z, 1.0))
		else:
			var base: Color = STEAM_PALE if effect == STEAM else SMOKE_GREY
			ExplosionFx.soft_puff(_mesh, pos, eye, r,
					Color(base.r, base.g, base.b, a))
	_mesh.surface_end()


## A camera-facing quad from `head` to `tail`, `r` wide, fading to nothing at
## the tail. The one shape a puff cannot make: a particle with a direction.
static func _streak(mesh: ImmediateMesh, head: Vector3, tail: Vector3,
		eye: Vector3, r: float, col: Color) -> void:
	if r <= 0.0:
		return
	var axis := head - tail
	if axis.length_squared() < 1e-10:
		axis = Vector3.UP * 1e-3
	var mid := (head + tail) * 0.5
	var to_eye := eye - mid
	var w := axis.cross(to_eye)
	if w.length_squared() < 1e-12:
		w = axis.cross(Vector3.RIGHT)
	if w.length_squared() < 1e-12:
		return
	w = w.normalized() * r
	var dim := Color(col.r * 0.15, col.g * 0.15, col.b * 0.15, col.a)
	# Two triangles, head end at full brightness, tail end nearly out.
	var pts := [head - w, head + w, tail + w, head - w, tail + w, tail - w]
	var cols := [col, col, dim, col, dim, dim]
	for i in 6:
		mesh.surface_set_color(cols[i])
		mesh.surface_set_uv(Vector2.ZERO)
		mesh.surface_add_vertex(pts[i])


## Fades IN over the first fifth of a puff's life so it does not appear at full
## opacity in mid-air, then out. The same shape `ThrusterFx._puff_alpha()` uses,
## and the same reason it is a function: the drawer and the "is this frame worth
## opening a surface for" test must not be able to disagree.
static func _alpha(t: float, life: float) -> float:
	if t >= life or life <= 0.0:
		return 0.0
	var u := t / life
	var a := minf(u * 5.0, 1.0) * (1.0 - u) * 0.92
	return a if a > 0.001 else 0.0
