extends Node
class_name PlayerImpact

## THE PLAYER CAN BE KNOCKED DOWN NOW, AND GETS STRAIGHT BACK UP.
##
## `PlayerAvatar.go_limp()` and `PlayerAvatar.recover()` have existed since the
## animation wave and NOTHING HAS EVER CALLED THEM. That wave built the whole
## handover — momentum carried into the solver, the pose read back out of the
## bodies, the root moved under the pelvis so the get-up is not a teleport — and
## left it unwired, because at the time nothing in the world could hurt anybody.
## This is the wire.
##
## =====================================================================
##  THE PLAYER HAS NO HEALTH, AND THAT IS THE DESIGN
## =====================================================================
## He has the civilian's KNOCKDOWN rule and not its DEATH rule. Concretely:
## every blow is read as momentum and put through `Civilian.damage_from_momentum()`
## — the one function, with the one threshold (55 kg·m/s) and the one rate
## (0.32 damage per kg·m/s) — and if what comes back would knock a civilian off
## its feet (`Civilian.KNOCK_DAMAGE`), it knocks you off yours. The number is
## then thrown away. There is no pool, no bar, no regeneration and no death.
##
## That is not a shortcut, it is what the brief asks for: "no goals, no score",
## and the drone's own comment already argued that "a sandbox that killed you
## would need a respawn, a HUD and a difficulty curve nobody asked for". What
## was missing was not death, it was CONSEQUENCE — being hit by the crate you
## threw should do something, and now it puts you on the floor for a second and
## a half.
##
## GETTING UP IS IMMEDIATE AND CHEAP, and it is the thing this file is most
## careful about. `DOWN_MIN` is 0.9 s; after that ANY movement key gets you up
## at once, and if you press nothing you get up on your own as soon as the body
## has stopped rolling. You never lose control for longer than it takes to
## watch yourself land.
##
## =====================================================================
##  FOUR THINGS CAN KNOCK YOU DOWN AND THEY ARE ALL ONE READING
## =====================================================================
##   1. A PROP HITS YOU — an `Area3D` on the capsule, `mass * relative speed`,
##      exactly `Civilian._on_hitbox_entered()`'s reading.
##   2. YOU LAND TOO HARD — delta-v over a four-frame window with free fall
##      subtracted, exactly `Civilian._watch_violence()`'s reading, against the
##      player's own floor (see FALL_DV: it has to be one, and the arithmetic
##      for why is there).
##   3. A BLAST CATCHES YOU — `DynamiteLink._shove()` calls `hit_by_blast()`
##      with the impulse it would have given a prop at that distance. Before
##      this wave a charge at your feet did NOTHING to the player at all.
##   4. A WEAPON, ANY WEAPON, through 1 or 3 — nothing here knows what a slug is.
##
## =====================================================================
##  WHAT HAPPENS TO THE CONTROLLER WHILE YOU ARE DOWN
## =====================================================================
## The chair's trick, which is already in the game and already tested:
## `Player.set_physics_process(false)` plus a zeroed collision layer/mask, so
## the capsule stops walking, stops falling and stops pushing things about while
## the eleven ragdoll bodies do the work. The capsule is then MOVED each frame
## to stand under the pelvis, so the camera is looking at your own body rather
## than at the spot you were standing when you were hit — and so that when
## `recover()` hands the position back, it hands back somewhere sensible.
##
## AND THE VIEW GOES TO THIRD PERSON, because a first-person camera bolted to a
## capsule that is no longer where your body is shows you nothing. It is put
## back to whatever it was when you get up.
##
## =====================================================================
##  WHAT "SOMETHING HIT ME" MEANS WHEN YOU ARE SITTING DOWN
## =====================================================================
## A blow is `mass * CLOSING SPEED`, and the closing speed is measured against
## the frame the body is actually travelling in. Standing up that frame is
## `host.velocity`. SEATED IT IS THE SEAT'S, and the difference is the whole of
## this section: `host.velocity` is never written while somebody is seated (that
## is how `EntityChair` suspends the controller — it zeroes it every frame), so
## every reading taken in the standing frame silently uses ZERO for a pilot doing
## forty metres a second.
##
## Measured before this, on the aeroplane `contraption_plane` builds: the
## machine's own 125 kg weld root, at rest relative to the man strapped into it,
## read as **125 x 40 = 5,000 kg*m/s** against a 55 kg*m/s bar, reason string
## "hit by a prop". The pilot was knocked out of his own aeroplane SIXTEEN TIMES
## in one test section and the machine then dragged eleven ragdoll limbs down the
## runway. `EntityChair` and `SeatDrive._on_sat()` both hold
## `add_collision_exception_with()` against those bodies, and that excuses two
## bodies from the SOLVER and does nothing whatever to an `Area3D`'s monitoring.
##
## SO A SEATED PLAYER IS NOT IMMUNE — HE IS READ IN THE RIGHT FRAME. Two rules,
## and both of them are needed:
##
##   1. **The machine you are riding is never a blow.** `EntityChair.ride_bodies()`
##      — the seat, its weld root, and everything one constraint hop from that
##      root (wheels, wing panels, a hinged flap, a roped trailer). Not because
##      those are safe, but because a rigid body's `linear_velocity` is its
##      CENTRE's: a buggy pivoting on the spot has a centre doing nothing and a
##      seat a metre out doing 3 m/s, which is 1,000 kg*m/s of imaginary assault
##      every time you turn on the spot. Identity is the only honest answer for
##      the thing you are bolted to.
##   2. **Everything else closes on the SEAT.** A crate keeping station beside
##      your aeroplane at 40 m/s is doing 0 m/s relative to you and does not hurt
##      you; the same crate standing still while you fly into it is doing 40 m/s
##      relative to you and puts you on the floor, which is exactly right — you
##      flew into a crate. Nothing about the threshold, the curve or the reading
##      changes: it is `Civilian.damage_from_momentum()` on both sides, as it was.
##
## `momentum_from()` is that reading, in one public function, so a scenario can
## ask it of a machine and of a crate in the same second rather than trusting
## that a hitbox happened to fire.
##
## =====================================================================
##  AND IF YOU ARE KNOCKED DOWN WHILE SEATED, YOU ARE THROWN CLEAR
## =====================================================================
## `seated AND down` was a state neither file had a story for. Now the seat is
## left BEFORE the body goes limp (`EntityChair.eject()`), and the eleven limbs
## are thrown with the machine's own velocity plus a pop up and away and a
## forward tumble — so being blown out of a driving seat by a crate looks like
## being blown out of a driving seat, the machine drives off without you, and you
## are back on your feet a second and a half later like any other knockdown.
## Nothing is dragged, nothing is pinned, and `EntityInteract.seated_in` is null
## the moment you are down.

const GROUP := "player_impact"
## The group `DynamiteLink._shove()` looks for. A bare string on both sides so
## neither file has to name the other's script.
const BLAST_GROUP := "blast_target"

## The player, in kilogrammes. Nothing in this project had a figure for it
## before, and two things now need one: the recoil a shot puts into you
## (`FirearmTool._recoil_player`) and the momentum a blast hands you. 80 kg is
## the mass of the humanoid the avatar is built from — `Ragdoll`'s eleven bodies
## sum to about that — so it is the rig's own number rather than an invented one.
const MASS := 80.0

## SEE THE HEADER: the reading is the civilian's, the FLOOR is the player's, and
## here is why it has to be.
##
## `Civilian.LIMP_HIT_DELTA_V` is 5.0 m/s, which knocks a civilian down off a
## 0.7 m drop. `Player.JUMP_VELOCITY` is 6.0 m/s and `Player.GRAVITY` is 18.0,
## so a player lands from HIS OWN JUMP at 6.0 m/s, every time, several times a
## minute. A model that used the civilian's floor would be measuring the jump
## button. 13.0 m/s is 2.17x that — a 4.7 m drop at this gravity, which is off
## the roof of the white building and not off a crate — and it is the one number
## in this file that is not the civilian's.
const FALL_DV := 13.0
const FALL_WINDOW := 4

## How long you are down before you may get up, and how still the body has to be
## if you are not pressing anything.
const DOWN_MIN := 0.9
const CALM_SPEED := 0.9
const CALM_FRAMES := 8
## ...and a ceiling, so a body wedged under a crate cannot hold you for ever.
const DOWN_MAX := 6.0

const HITBOX_MARGIN := 0.06

## How long the thrown body is excused from the machine it was thrown out of.
## Long enough for the two to separate at the ejection speed, short enough that
## you can be run over by your own buggy a moment later, which is funny.
const EJECT_CLEAR := 0.8

var host: CharacterBody3D
var _area: Area3D
var _ring: Array[Vector3] = []
var _down := false
var _down_t := 0.0
var _calm := 0
var _was_third := false
var _saved_layer := 0
var _saved_mask := 0
var _knocks := 0
var _last_momentum := 0.0
var _last_reason := ""
## What the last knockdown threw the body out of a seat at, for a scenario to
## read. Zero when the last knockdown was not an ejection.
var _last_eject := Vector3.ZERO
## The frame `_ring` is being filled in — the seat, or null for standing. See
## `_watch_fall()`.
var _ring_frame: Node = null
var _last_fall_dv := 0.0


static func attach(player: CharacterBody3D) -> PlayerImpact:
	var pi := PlayerImpact.new()
	pi.name = "Impact"
	pi.host = player
	player.add_child(pi)
	return pi


func _ready() -> void:
	add_to_group(GROUP)
	if host != null:
		host.add_to_group(BLAST_GROUP)
	_build_hitbox()
	set_physics_process(true)


## THE SAME SHAPE `Civilian._build_hitbox()` MAKES, one body type along: an
## Area3D, because §9 says the game runs on a weak laptop and "is anything
## touching me" is a question the physics engine is already answering for free.
func _build_hitbox() -> void:
	if host == null:
		return
	_area = Area3D.new()
	_area.name = "hitbox"
	_area.monitorable = false
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35 + HITBOX_MARGIN
	cap.height = 1.80
	col.shape = cap
	col.position = Vector3(0.0, 0.90, 0.0)
	_area.add_child(col)
	host.add_child(_area)
	_area.body_entered.connect(_on_hit)


# =====================================================================
#  the four doors, all carrying kg·m/s
# =====================================================================
func _on_hit(body: Node3D) -> void:
	var rb := body as RigidBody3D
	if rb == null or not is_instance_valid(rb) or not rb.is_in_group("prop"):
		return
	if _down:
		return
	var m := momentum_from(rb)
	if m <= 0.0:
		return
	struck_at(m, rb.global_position, "hit by a prop")


## WHAT A BLOW FROM `rb` READS AS, in kg*m/s. See the header: `mass * closing
## speed`, closing on whatever frame the player is actually travelling in, and
## exactly 0.0 for the machine he is riding. Public so a scenario can take the
## reading directly instead of hoping an `Area3D` fires while it is watching.
func momentum_from(rb: RigidBody3D) -> float:
	if rb == null or not is_instance_valid(rb):
		return 0.0
	var s := seat()
	if s != null:
		for b in s.call("ride_bodies") as Array:
			if b == rb:
				return 0.0
	return rb.mass * (rb.linear_velocity - frame_velocity()).length()


## THE FRAME THE BLOW IS READ IN — the seat's while you are in one, the
## controller's otherwise. See the header for why a seated player's own
## `host.velocity` is not an answer.
func frame_velocity() -> Vector3:
	var s := seat()
	if s != null:
		return s.call("seat_velocity") as Vector3
	return host.velocity if host != null else Vector3.ZERO


## The seat this player is riding, or null.
##
## `EntityInteract.seated_in` is the game's one answer to "is somebody sitting
## down" — `VehicleHud` reads the same field — and it is duck-typed here for the
## same reason the avatar is two functions down: this file asks the entity layer
## one question and must not import it to do so.
func seat() -> Node:
	var s: Node = EntityInteract.seated_in
	if s == null or not is_instance_valid(s):
		return null
	if not s.has_method("ride_bodies") or not s.has_method("seat_velocity"):
		return null
	if s.has_method("rider") and s.call("rider") != host:
		return null
	return s


## A BLAST. `DynamiteLink._shove()` hands over the impulse it would have given a
## prop at this distance; the momentum IS that impulse, and the velocity it
## implies is what the body is thrown with.
func hit_by_blast(impulse: Vector3) -> void:
	var j := impulse.length()
	if j <= 0.0:
		return
	var dir := impulse / j
	# The same ceiling a ragdoll gets from a blast, for the same reason: the
	# player is a ragdoll the moment this lands.
	var dv := minf(j / MASS, DynamiteLink.RAGDOLL_DELTA_V)
	if host != null and not _down:
		host.velocity = dir * dv
	struck_at(j, (host.global_position if host != null else Vector3.ZERO) - dir,
			"a blast")


## THE ONE READING. Momentum in; `Civilian.damage_from_momentum()` decides
## whether it counts, using the one threshold and the one rate; anything that
## would knock a civilian off its feet knocks the player off his. The number
## itself is discarded — there is no health here (see the header).
func struck_at(momentum: float, _from: Vector3 = Vector3.INF,
		reason: String = "") -> void:
	_last_momentum = momentum
	if _down:
		return
	if Civilian.damage_from_momentum(momentum) < Civilian.KNOCK_DAMAGE:
		return
	knock_down(reason)


# =====================================================================
#  down and up
# =====================================================================
func knock_down(reason: String = "") -> void:
	if _down or host == null or not is_instance_valid(host):
		return
	var av: Object = host.get("body")
	if av == null or not av.has_method("go_limp"):
		return
	if bool(av.call("is_limp")):
		return
	# THROWN CLEAR FIRST (see the header). The seat is left before the body is
	# handed to the solver, so `EntityInteract.seated_in` is already null by the
	# time anything can ask, the chair stops `_ride()`-ing a capsule that is
	# about to be pinned under a pelvis, and a `SeatDrive` parks its throttle
	# through the `stood` signal it already emits.
	_last_eject = Vector3.ZERO
	var ride: Array = []
	var s := seat()
	if s != null and s.has_method("eject"):
		ride = s.call("ride_bodies") as Array
		_last_eject = s.call("eject") as Vector3
	_down = true
	_down_t = 0.0
	_calm = 0
	_knocks += 1
	_last_reason = reason
	# The chair's suspension, which is already in the game: the controller stops
	# running and the capsule stops colliding, so the eleven ragdoll bodies own
	# the physics for as long as you are on the floor.
	host.set_physics_process(false)
	_saved_layer = host.collision_layer
	_saved_mask = host.collision_mask
	host.collision_layer = 0
	host.collision_mask = 0
	_was_third = bool(host.get("third_person"))
	if not _was_third and host.has_method("toggle_view"):
		host.call("toggle_view")
	av.call("go_limp", reason)
	if _last_eject != Vector3.ZERO and av.has_method("fling"):
		# The limbs carry the machine's velocity because the rig tracks its own
		# world motion — but they carry it as an accident of when the last
		# tracking pass ran, and they carry none of the pop or the tumble. So it
		# is written rather than inherited, and `last_eject()` reports it.
		var spin := Vector3.ZERO
		if s.has_method("eject_spin"):
			spin = s.call("eject_spin", _last_eject) as Vector3
		av.call("fling", _last_eject, spin)
		if not ride.is_empty() and av.has_method("excuse_limbs_from"):
			av.call("excuse_limbs_from", ride, true)
			_release_limbs(av, ride)
	Sfx.play("npc_gasp", host.global_position + Vector3.UP * 1.5,
			{"kind": "npc", "db": -14.0, "unit": 5.0, "max_dist": 30.0})


## A body thrown out of a moving machine is born a metre from it and would
## otherwise be batted by it on its first frame — which is the "dragged along
## the concrete" this whole section exists to end. The excuse is temporary and
## short on purpose: it buys the separation, not immunity.
func _release_limbs(av: Object, ride: Array) -> void:
	await get_tree().create_timer(EJECT_CLEAR).timeout
	if av != null and is_instance_valid(av as Node) and av.has_method("excuse_limbs_from"):
		av.call("excuse_limbs_from", ride, false)


func _physics_process(delta: float) -> void:
	if host == null or not is_instance_valid(host):
		return
	if _down:
		_run_down(delta)
		return
	_watch_fall(delta)


## FREE FALL SUBTRACTED EXACTLY, not tolerated — `Civilian._watch_violence()`'s
## own argument, and its own reason for reading the LIVE gravity rather than a
## literal: subtracting Earth's g from a Moon fall invents delta-v every window.
##
## =====================================================================
##  A CRASH COSTS THE PILOT SOMETHING NOW, AND THAT IS ONE LINE
## =====================================================================
## This ring used to be filled from `host.velocity`, which is **zeroed every
## frame while somebody is seated** (that is how `EntityChair` suspends the
## controller), so flying an aeroplane into the ground at 40 m/s cost the man in
## it exactly nothing: the ring read four zeros, the delta-v read zero, and
## `_on_hit()` never fired either because the ground is not a `RigidBody3D` in
## group `prop`. The seated-impact wave left it out deliberately and wrote the
## fix down; this is it.
##
## `frame_velocity()` IS `host.velocity` when you are standing — the free-fall
## case is byte-for-byte what it was — and it is the SEAT POINT's velocity
## (`v_com + w x r`, `EntityChair.seat_velocity()`) when you are sitting in
## something. So a crash is read as exactly the delta-v it is: the machine
## stops, the seat stops with it, and the man strapped into the seat takes the
## same reading a man who fell off the roof takes. Nothing about the threshold,
## the window or the arithmetic changed.
##
## TWO THINGS HAD TO COME WITH IT, and neither is optional:
##
##  * **THE `g` YOU SUBTRACT IS THE `g` THE FRAME IS FALLING AT.** A standing
##    player falls at `Player.GRAVITY` (18.0, "heavier than real g: physics-demo
##    snappy"); a seat is a rigid body and falls at `WorldGravity.world_g()`.
##    Subtracting 18 from a frame accelerating at 9.8 invents 0.14 m/s of
##    delta-v every window, in the direction that reads as a blow, for as long
##    as the aeroplane is descending.
##  * **THE RING IS CLEARED WHEN THE FRAME CHANGES.** Getting into a moving
##    vehicle, or being thrown out of one, swaps `frame_velocity()`'s answer
##    between two frames that are metres a second apart, and four samples
##    straddling that swap are a delta-v that never happened. Sitting down is
##    not a car crash.
func _watch_fall(delta: float) -> void:
	# The frame this ring is measured in, by identity. A change of seat (in,
	# out, or from one machine to another) invalidates every sample in it.
	var s := seat()
	if s != _ring_frame:
		_ring_frame = s
		_ring.clear()
	# ...and a frame that is not being SIMULATED has no trajectory at all. A
	# frozen body's `linear_velocity` is a stale field, not a speed, so a
	# machine held still — by the Grip Beam, by a loader, by a scenario putting
	# an aeroplane back on the runway — must not leave a sample in this ring.
	# Measured before this guard: freezing the aeroplane at 52 m with the pilot
	# in it read as **45.75 m/s of hard landing** and put him out of the seat,
	# three times in one `contraption_plane` run.
	if s != null and s.has_method("seat_static") and bool(s.call("seat_static")):
		_ring.clear()
		return
	_ring.append(_fall_velocity(s))
	while _ring.size() > FALL_WINDOW:
		_ring.remove_at(0)
	if _ring.size() < FALL_WINDOW:
		return
	var dv := _ring[_ring.size() - 1] - _ring[0]
	var g := WorldGravity.world_g() if s != null else WorldGravity.player_g()
	dv.y += g * delta * float(FALL_WINDOW - 1)
	_last_fall_dv = dv.length()
	if dv.length() <= FALL_DV:
		return
	_ring.clear()
	knock_down("a hard landing at %.1f m/s" % dv.length())


## THE VELOCITY THE FALL WATCH TRACKS, which is NOT the one a blow is read
## against, and the two must not be conflated:
##
##   * a BLOW is `mass * closing speed` against the SEAT POINT
##     (`frame_velocity()` / `EntityChair.seat_velocity()`), because a crate
##     keeping station beside your aeroplane at 40 m/s is doing nothing to you;
##   * a CRASH is the machine's own CENTRE changing speed
##     (`EntityChair.machine_velocity()`), because an impact decelerates the
##     whole machine and a TURN does not.
##
## Measured with the seat point in this ring instead: the aeroplane's own stall
## and tumble read **16.06 m/s of "hard landing" at 34.9 m of altitude**, from a
## seat whose velocity vector had swung from `(16.6, 4.5, -1.6)` to
## `(6.0, 1.6, -13.4)` — the same speed, pointing somewhere else — while the
## machine's centre had done nothing of the kind. A pilot thrown out of his
## aeroplane for turning is not a crash model.
func _fall_velocity(s: Node) -> Vector3:
	if s != null and s.has_method("machine_velocity"):
		return s.call("machine_velocity") as Vector3
	if s != null:
		return frame_velocity()
	return host.velocity if host != null else Vector3.ZERO


## What the last fall watch measured, whether or not it was enough to matter.
## A scenario reads this rather than inferring the arithmetic from a knockdown
## that did or did not happen.
func last_fall_dv() -> float:
	return _last_fall_dv


func _run_down(delta: float) -> void:
	_down_t += delta
	var av: Object = host.get("body")
	if av == null or not is_instance_valid(av as Node):
		_stand_up()
		return
	# THE CAPSULE FOLLOWS THE BODY. The avatar goes `top_level` while limp, so
	# moving the host does not drag it — this is purely so the camera orbits
	# where you actually are and so `recover()` hands the position back from
	# somewhere sensible.
	var pelvis: Object = av.call("limb", "pelvis")
	if pelvis != null and is_instance_valid(pelvis as Node):
		var p: Vector3 = (pelvis as Node3D).global_position
		host.global_position = Vector3(p.x, p.y - 0.55, p.z)
	if bool(av.call("state_name") == "getup"):
		return
	if not bool(av.call("is_limp")):
		_stand_up()
		return
	if _down_t < DOWN_MIN:
		return
	# ANY MOVEMENT KEY GETS YOU UP AT ONCE. This is the line that decides whether
	# being knocked down is a moment of comedy or an annoyance.
	var pressed := Input.is_action_pressed("move_forward") \
			or Input.is_action_pressed("move_back") \
			or Input.is_action_pressed("move_left") \
			or Input.is_action_pressed("move_right") \
			or Input.is_action_pressed("jump")
	if not pressed and _down_t < DOWN_MAX:
		if float(av.call("max_speed")) > CALM_SPEED:
			_calm = 0
			return
		_calm += 1
		if _calm < CALM_FRAMES:
			return
	av.call("recover")
	Sfx.play("npc_getup", host.global_position + Vector3.UP * 0.8,
			{"kind": "npc", "db": -16.0, "unit": 4.0, "max_dist": 26.0})


## The avatar has finished its get-up and has already moved the host to where it
## stood up (see `PlayerAvatar._run_getup`). Give the controller back.
func _stand_up() -> void:
	_ring_frame = null
	if not _down:
		return
	_down = false
	_ring.clear()
	host.collision_layer = _saved_layer
	host.collision_mask = _saved_mask
	host.velocity = Vector3.ZERO
	host.set_physics_process(true)
	if not _was_third and bool(host.get("third_person")) and host.has_method("toggle_view"):
		host.call("toggle_view")


# =====================================================================
#  what a scenario asks
# =====================================================================
func is_down() -> bool:
	return _down

func times_knocked() -> int:
	return _knocks

func down_for() -> float:
	return _down_t if _down else 0.0

func last_momentum() -> float:
	return _last_momentum

func last_reason() -> String:
	return _last_reason


## The velocity the last knockdown threw the body out of a seat at, or zero if
## it was not an ejection.
func last_eject() -> Vector3:
	return _last_eject


## Every live one, for a scenario or for `DynamiteLink`.
static func of(player: Node) -> PlayerImpact:
	return player.get_node_or_null("Impact") as PlayerImpact if player != null else null
