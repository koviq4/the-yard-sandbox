extends Node
class_name Drone

## THE HOSTILE DRONE — a four-rotor sentry that patrols, notices you, closes in,
## shoots, and can be knocked out of the sky.
##
## IT IS A `RigidBody3D` IN GROUP `prop`, AND THAT IS THE WHOLE DESIGN. The mesh
## comes off `tools/blender/npc_drone.py` through `ToolEntity`, exactly like the
## wheel, the balloon and the explosive barrel, so the drone arrives as an
## ordinary physics body with an honest measured mass (6.65 kg) and a cylinder
## collider — which means the Grip Beam picks it out of the air, the Remover
## deletes it, a dynamite blast throws it, the C menu recolours it, and undo,
## cleanup and save/load carry it, with **no code in this file for any of it**.
##
## THIS FILE IS ONLY THE BRAIN. It is the `logic` child node the same way
## `radio.gd` and `explosive_barrel.gd` are, and everything it does is force and
## torque applied to a body the solver owns:
##
##     Drone.spawn(xform)          -> RigidBody3D, powering up
##     Drone.adopt(body)           -> give a loaded/undone drone its brain back
##     brain.state_name()          -> "patrol" / "chase" / "attack" / "falling"
##     brain.health                -> 100 down to 0
##
## §7's "a genuine physics object, knockable out of the air by a thrown crate or
## a blast, not an invulnerable waypoint follower" is therefore true by
## construction rather than by promise: there is no scripted path, no immunity
## and no teleport anywhere in here. The drone asks for a position, a PD
## controller turns the error into a force, and the force fights gravity,
## collisions, the Grip Beam and everything else on equal terms. Shove it and it
## is genuinely shoved; it then flies back, which is what makes it read as a
## machine rather than as an animation.
##
## THE FLIGHT MODEL, and why it is a spring rather than a velocity
## ---------------------------------------------------------------
## Setting `linear_velocity` every frame would make the drone infinitely stiff:
## a crate would bounce off it and it would not move a millimetre, which is the
## exact failure §7 names. So it is `F = k*(want - here) - c*v + m*g`, clamped
## to `MAX_ACCEL`, applied with `apply_central_force`. The clamp is what makes it
## KNOCKABLE: a shove big enough to exceed what its rotors can undo carries it
## away, and it visibly labours back. `MAX_ACCEL` is 14 m/s^2 against gravity's
## 9.8 — a real quadrotor's thrust-to-weight, and the reason a crate wins.
##
## §9: WHAT IT COSTS. One spring, one torque and a state machine per physics
## frame; the line-of-sight ray runs every `SEE_EVERY` frames and only while
## something is worth looking at. `Npcs.MAX_DRONES` caps the count.

const ENTITY_ID := "npc_drone"
const DRONE_GROUP := "npc_drone"
const NPC_GROUP := "npc"

# ------------------------------------------------------------------ flight --
const HOVER_K := 2.6              ## spring stiffness toward the wanted point, 1/s^2 scale
const HOVER_C := 2.9              ## damping. Under-damped reads as a machine hunting
const MAX_ACCEL := 14.0           ## m/s^2 of thrust. Gravity is 9.8: T/W ~ 1.43
const MAX_SPEED := 9.0
const YAW_K := 5.5
const YAW_C := 2.2
const LEVEL_K := 9.0              ## how hard it fights being tipped over
const LEVEL_C := 3.0

## Rotors do not work in mud. Enough damping that a shoved drone sheds the shove
## over about a second rather than sailing on, which is also what stops the
## spring ringing.
const LINEAR_DAMP := 0.55
const ANGULAR_DAMP := 2.4

# ------------------------------------------------------------------ patrol --
const PATROL_R := 11.0            ## radius of the beat it flies around `home`
const PATROL_ARRIVE := 2.2
const PATROL_POINTS := 5
## IT STOPS AT EACH WAYPOINT AND LOOKS. A drone that flies a continuous circuit
## reads as a thing on rails; one that arrives, holds station for a moment and
## then moves on reads as a thing that is searching — and the pause is also the
## moment a player gets to line a crate up on it, which is the fight this NPC is
## supposed to have.
const PATROL_DWELL := 1.7

# ------------------------------------------------------------ the other side --
## THE DRONE IS A FACTION NOW, AND IT USED TO BE A GRUDGE AGAINST ONE MAN.
##
## Everything below said "the player" and meant it: `_can_see_player`,
## `to_player`, a chase target read off `_player`. That was right when the
## player was the only thing in the Yard worth flying at, and it is why a
## spawned crowd stood around ignoring each other. What changed is only the
## QUESTION — "who, of the people I am against, can I see" instead of "can I see
## you" — and `Faction.enemies()` answers it with the player included, because
## anything with no faction reads as `civil` and the machines are against
## `civil`. So a drone with nobody else in the yard behaves exactly as it did.
##
## The look is bounded the same way `Civilian`'s is: candidates are filtered by
## distance, sorted, and at most `SEE_MAX_LOOKS` rays are spent — so a
## three-cornered fight costs a drone the same as one man did.
const MACHINE_FACTION := Faction.MACHINE
const SEE_MAX_LOOKS := 4

const SIGHT := 22.0               ## it notices something inside this, with line of sight
const LOSE := 30.0                ## ...and gives up outside this
const STANDOFF := 6.5             ## how close it comes before it stops closing
const SEE_EVERY := 8              ## physics frames between line-of-sight rays

# ------------------------------------------------------------------ attack --
const WINDUP := 0.75              ## seconds of telegraph before it fires
const RELOAD := 2.1
const SHOT_RANGE := 14.0
## N*s into whatever it hits, and a ceiling on what that may do to it. The
## impulse alone would be an unfair weapon: 90 N*s is a shove on the game's
## 75 kg crate and a cannon on a 1.6 kg forearm, which is the exact failure
## `DynamiteLink.MAX_DELTA_V` exists to stop one impulse along.
const SHOT_IMPULSE := 90.0
const SHOT_MAX_DELTA_V := 6.0
const SHOT_DAMAGE := 26.0         ## ...and what that does to a civilian
const TRACER_LIFE := 0.10

# ------------------------------------------------------------------ damage --
## An impact is read the way `explosive_barrel.gd` reads one and for the same
## reason: DELTA-V over a short window, not speed, because a drone flying at
## 9 m/s has not hit anything and one that went 9 -> 1 in three frames has.
## Contact impulses are read as a second signal so that a drone pinned against a
## wall or frozen still takes damage from being shot at.
const HIT_WINDOW := 4
## m/s over the window before it counts. The drone's OWN rotors can produce
## 0.70 m/s over four frames (`MAX_ACCEL` / 60 * 3) and that is subtracted
## exactly, so this is a margin over the SOLVER's noise rather than over the
## controller — low enough that a crate which visibly knocks the drone about
## also hurts it, which is the whole point of the thing being a physics object.
const HIT_DELTA_V := 2.2
## Health per (m/s) of delta-v over the line, and the number is set by what
## a point-blank dynamite charge has to do. `DynamiteLink.MAX_DELTA_V` is 28,
## so the hardest hit anything in this game can take is (28 - 3.2) * this: at
## 3.4 that came to 84 and a charge 1.7 m away left the drone alive on 18
## health, which is a bomb that does not destroy a 6.65 kg airframe. At 4.6 the
## same charge is 114 and kills it, while the game's 13 kg crate at 13 m/s is
## about a third of its health — two or three good throws.
const DAMAGE_PER_MS := 4.6
const BEAM_GRACE := 0.35          ## seconds after the beam lets go before impacts count

## Below this it is dead but still in the air: rotors out, tumbling, trailing
## smoke, and it detonates when it arrives. That fall is the whole reason the
## drone is a rigid body.
const FALL_SPIN := 7.0

enum { PATROL, CHASE, ATTACK, FALLING, GONE }
const STATE_NAMES := ["patrol", "chase", "attack", "falling", "gone"]

const HEX_EYE_IDLE := "#c94f3d"     ## §3 plastic red
const HEX_EYE_HOT := "#f2d43d"      ## §3 Multi-Tool zap yellow — it is about to fire
const EYE_EMISSION_IDLE := 0.9
const EYE_EMISSION_HOT := 3.2

## How many drones may hold one of `AudioDirector`'s ten looping voices at once.
const MAX_HUM_LOOPS := 2
static var _hum_loops := 0

var health := 100.0
var home := Vector3.ZERO
var patrol_height := 4.2

var _body: RigidBody3D
var _state: int = PATROL
var _leg := 0
var _dwell := 0.0
var _target := Vector3.ZERO
var _windup := 0.0
var _reload := 0.0
var _see_n := 0
var _sees := false
var _sees_player := false
## WHAT IT IS AFTER. Null when it is on its beat. The player is one of the
## things this can hold, which is why nothing about the chase had to be
## special-cased for them.
var _who: Node = null
var _player: CharacterBody3D
var _held := false
var _held_t := 0.0
var _vel_ring: Array[Vector3] = []
var _hum: AudioStreamPlayer3D
var _has_hum := false
var _eye_hot := 0.0
var _eye_step := -99
var _shots := 0
var _tracer: MeshInstance3D
var _tracer_t := 0.0
var _fall_t := 0.0

signal fired(at: Vector3)
signal destroyed(at: Vector3)


# =====================================================================
#  spawn / adopt
# =====================================================================
## `xform` places the drone's ORIGIN, which the export convention puts at the
## bounding-box centre. It arrives switched on and flies up to `patrol_height`
## on its own thrust — there is no teleport into position.
static func spawn(xform: Transform3D = Transform3D.IDENTITY,
		parent: Node = null) -> RigidBody3D:
	if not ToolEntity.has(ENTITY_ID):
		push_error("Drone.spawn: no %s - run tools/bin/blend.sh tools/blender/npc_drone.py"
				% ENTITY_ID + " then tools/bin/import.sh")
		return null
	var host := parent
	if host == null:
		var scene := (Engine.get_main_loop() as SceneTree).current_scene
		host = scene.get_node_or_null("PropRoot") if scene != null else null
		if host == null:
			host = scene
	if host == null:
		return null
	# THE CAP IS CHECKED HERE AND NOT IN `_ready`, because `adopt()` is also how
	# a save slot and an undo put a drone back and those must restore exactly
	# what was in them — a budget on what a player can pile up is not a licence
	# to lose what was already in the yard. `Civilian.create()` splits the same
	# way. (`Civilian.npcs_allow` rather than `Npcs.` so this file does not
	# close a reference cycle with the autoload that calls `Drone.register()`.)
	if not Civilian.npcs_allow(DRONE_GROUP):
		return null
	var body := ToolEntity.spawn(ENTITY_ID, xform, host)
	if body == null:
		return null
	adopt(body)
	# TELL THE SESSION, so Z after a drone spawn takes it back out again.
	# `Props.spawned` is the one recording hook `Sandbox` listens on for a body,
	# and `ToolEntity.spawn()` does not fire it — it is the loader the TOOLS use,
	# and a wheel or a thruster is undone through the LINK that owns it rather
	# than as a spawn of its own. A drone owns itself, so it announces itself
	# here, exactly the way `Props.spawn()` does at the end of its own factory
	# and `Ragdoll.spawn()` does through `record_ragdoll_spawn`.
	# HANDOFF: the four Q-menu entities (radio, lamp, chair, explosive barrel)
	# have the same hole and nobody has noticed - spawning one from the menu is
	# not on the undo stack. One line in `SandboxEntity.spawn()` closes it.
	Props.spawned.emit(body, ENTITY_ID)
	return body


## Give a drone its brain. Idempotent — one that already has a `logic` child is
## left alone. This is what `Npcs.adopt_all()` calls after a load or an undo:
## both rebuild the body through `ToolEntity.spawn()`, which knows nothing about
## behaviour, exactly the way `SandboxEntity.adopt()` repairs a loaded lamp.
static func adopt(body: RigidBody3D) -> Drone:
	if body == null or not is_instance_valid(body):
		return null
	if String(body.get_meta("entity_id", "")) != ENTITY_ID:
		return null
	var existing := body.get_node_or_null("logic")
	if existing != null:
		return existing as Drone
	var brain := Drone.new()
	brain.name = "logic"
	body.add_child(brain)
	return brain


static func brain_of(body: Node) -> Drone:
	if body == null or not is_instance_valid(body):
		return null
	return body.get_node_or_null("logic") as Drone


## Every live drone.
static func all(tree: SceneTree) -> Array:
	return tree.get_nodes_in_group(DRONE_GROUP)


## The Q menu's NPCs tab.
static func register() -> void:
	if not ToolEntity.has(ENTITY_ID):
		return
	SpawnCatalog.add("npcs", ENTITY_ID, String(ToolEntity.meta(ENTITY_ID)
			.get("display_name", "Hostile Drone")),
			func(xform: Transform3D) -> Node3D:
				# The ghost sits on the surface under the crosshair; the drone's
				# origin is its bounding-box centre, so it is lifted by its own
				# half-height and takes off from there under its own power.
				var at := xform
				at.origin.y += ToolEntity.num(ENTITY_ID, "half_height", 0.14) + 0.05
				return spawn(at),
			SandboxEntity._preview_mesh(ENTITY_ID), "Hostile")


# =====================================================================
#  life
# =====================================================================
func _ready() -> void:
	_body = get_parent() as RigidBody3D
	if _body == null:
		return
	_body.add_to_group(DRONE_GROUP)
	_body.add_to_group(NPC_GROUP)
	_body.set_meta("npc_kind", "drone")
	# §2.6 AND THE TARGETING, IN ONE LINE. The meta is what `Faction.of()` reads,
	# so a drone is a legitimate target for both crews and both crews are
	# legitimate targets for it, symmetrically, off one table.
	Faction.set_on(_body, MACHINE_FACTION)
	_body.can_sleep = false          # a hovering body must never be parked
	_body.linear_damp_mode = RigidBody3D.DAMP_MODE_COMBINE
	_body.angular_damp_mode = RigidBody3D.DAMP_MODE_COMBINE
	_body.linear_damp = LINEAR_DAMP
	_body.angular_damp = ANGULAR_DAMP
	_body.contact_monitor = true
	_body.max_contacts_reported = maxi(_body.max_contacts_reported, 4)

	health = ToolEntity.num(ENTITY_ID, "health", 100.0)
	patrol_height = ToolEntity.num(ENTITY_ID, "patrol_height", 4.2)
	if home == Vector3.ZERO:
		home = _body.global_position
		home.y = _ground_y(home) + patrol_height
	_target = home
	_paint_eye(0.0)
	_start_hum()

	# THE BEAM IS A HAND, NOT A HIT. A drone being carried must not fight the
	# tool that is carrying it (two springs pulling at one body is a shudder,
	# not a struggle) and must not read its own carry acceleration as damage —
	# `GripBeam.MAX_ACCEL` is 900 m/s^2, which over the impact window is sixty
	# metres a second of delta-v, i.e. instant death the first time anybody
	# picked one up. Both are one signal each.
	for b in get_tree().get_nodes_in_group(GripBeam.GROUP):
		var beam := b as GripBeam
		if beam == null:
			continue
		beam.grabbed.connect(_on_grabbed)
		beam.released.connect(_on_released)
	set_physics_process(true)


func _exit_tree() -> void:
	_stop_hum()


func _on_grabbed(body: PhysicsBody3D, _p: Vector3) -> void:
	if body == _body:
		_held = true
		_held_t = 0.0


func _on_released(body: PhysicsBody3D, _v: Vector3) -> void:
	if body == _body:
		_held = false
		_held_t = BEAM_GRACE


# =====================================================================
#  the frame
# =====================================================================
func _physics_process(delta: float) -> void:
	if _body == null or not is_instance_valid(_body):
		return
	_tick_tracer(delta)
	_held_t = maxf(_held_t - delta, 0.0)
	_watch_impacts(delta)

	if _state == FALLING:
		_fall(delta)
		return
	if _state == GONE:
		return
	if _held:
		# Carried. It keeps looking at you, and its eye stays lit, but the
		# rotors are off: fighting the beam would be a shudder, not a struggle.
		_paint_eye(_eye_hot)
		return

	_think(delta)
	_fly(delta)
	_aim(delta)


func _think(delta: float) -> void:
	_player = Civilian.npcs_player(get_tree())
	_reload = maxf(_reload - delta, 0.0)

	_see_n += 1
	if _see_n >= SEE_EVERY:
		_see_n = 0
		_look()

	var to_target := Vector3.ZERO
	var dist := 1e9
	if _who != null and is_instance_valid(_who):
		to_target = Faction.mark_of(_who) - _body.global_position
		dist = to_target.length()

	match _state:
		PATROL:
			if _sees and dist < SIGHT:
				_state = CHASE
				return
			if _dwell > 0.0:
				_dwell -= delta
				if _dwell <= 0.0:
					_next_leg()
			elif _body.global_position.distance_to(_target) < PATROL_ARRIVE:
				# Arrived. It holds on the WAYPOINT rather than on wherever it
				# happened to cross the arrival radius — the first version
				# latched `_target` to the body's current position, which is up
				# to PATROL_ARRIVE metres BELOW the patrol height on the way up,
				# and the drone then held that lower altitude for the rest of
				# its life (measured: it hovered at 2.6-3.0 m of a 4.2 m beat).
				_dwell = PATROL_DWELL
		CHASE:
			if not _sees or dist > LOSE or not Faction.is_live(_who):
				_state = PATROL
				_who = null
				_sees = false
				_sees_player = false
				_next_leg()
				return
			# Stand off at STANDOFF metres, at its patrol height ABOVE the
			# target's feet — a drone that flew to head height would be a
			# punchbag, and one directly overhead cannot be seen. The base point
			# is the target's ORIGIN and not the chest mark it aims at, because
			# that is the number this expression was tuned against.
			var flat := Vector3(to_target.x, 0.0, to_target.z)
			var out := flat.normalized() if flat.length() > 0.3 else Vector3.FORWARD
			_target = (_who as Node3D).global_position - out * STANDOFF \
					+ Vector3.UP * (patrol_height * 0.62)
			if dist < SHOT_RANGE and _reload <= 0.0:
				_state = ATTACK
				_windup = 0.0
		ATTACK:
			if not _sees or dist > SHOT_RANGE * 1.25:
				_state = CHASE
				_windup = 0.0
				_paint_eye(0.0)
				return
			_windup += delta
			# THE TELEGRAPH IS THE WHOLE FIGHT. Hard rule 6: the eye ramps from
			# §3's plastic red to the zap yellow every tool in this game fires,
			# so "it is about to shoot" is visible from across the plaza and a
			# player has three quarters of a second to put a crate between them.
			_paint_eye(clampf(_windup / WINDUP, 0.0, 1.0))
			if _windup >= WINDUP:
				_shoot()
				_windup = 0.0
				_reload = RELOAD
				_state = CHASE


func _next_leg() -> void:
	_dwell = 0.0
	_leg = (_leg + 1) % PATROL_POINTS
	var a := TAU * float(_leg) / float(PATROL_POINTS)
	var p := home + Vector3(cos(a) * PATROL_R, 0.0, sin(a) * PATROL_R)
	# The beat follows the ground: a flat altitude over a yard with a hill in it
	# is a drone that flies into the hill.
	p.y = _ground_y(p) + patrol_height
	_target = p


## THE SPRING. See the header for why this is a force and not a velocity.
func _fly(delta: float) -> void:
	var here := _body.global_position
	var v := _body.linear_velocity
	var err := _target - here
	var a := err * HOVER_K - v * HOVER_C
	# Gravity is cancelled inside the controller rather than by switching
	# `gravity_scale` off, exactly the way `GripBeam` does it: a drone whose
	# rotors stop is an ordinary falling body from the first frame, with nothing
	# to switch back on.
	a += Vector3.UP * 9.8
	if a.length() > MAX_ACCEL:
		a = a.normalized() * MAX_ACCEL
	_body.apply_central_force(a * _body.mass)
	# The speed ceiling is a ceiling on the CONTROLLER, not on the body: a drone
	# thrown by a blast is allowed to go as fast as the blast threw it.
	if v.length() > MAX_SPEED and v.dot(err) > 0.0:
		_body.apply_central_force(-v.normalized() * _body.mass * 6.0)
	_body.sleeping = false


## Point the eye at what it is interested in, and stay level. Torque, through the
## body's own inertia, so a drone that has been knocked over rights itself at a
## believable rate instead of snapping upright.
func _aim(delta: float) -> void:
	var look := _target
	if (_state == CHASE or _state == ATTACK) and _who != null \
			and is_instance_valid(_who):
		look = Faction.mark_of(_who)
	var flat := look - _body.global_position
	flat.y = 0.0
	var basis := _body.global_basis
	var torque := Vector3.ZERO
	if flat.length() > 0.4:
		var want := atan2(-flat.x, -flat.z)
		var have := basis.get_euler().y
		torque.y = wrapf(want - have, -PI, PI) * YAW_K \
				- _body.angular_velocity.y * YAW_C
	# Levelling: the shortest rotation that takes the drone's own up back to
	# world up, as a torque about that rotation's axis.
	var up := basis.y
	var axis := up.cross(Vector3.UP)
	if axis.length() > 1e-4:
		var ang := up.angle_to(Vector3.UP)
		var t := axis.normalized() * (ang * LEVEL_K)
		t -= Vector3(_body.angular_velocity.x, 0.0, _body.angular_velocity.z) * LEVEL_C
		torque += t
	_body.apply_torque(torque * _body.mass * 0.42)


# =====================================================================
#  seeing
# =====================================================================
## THE NEAREST THING IT IS AGAINST THAT IT CAN ACTUALLY SEE.
##
## The ray is `Faction.can_see()`, which is this file's own old ray moved into
## the faction model unchanged: anything that is not the target standing between
## us is COVER, which is what makes hiding behind a crate — or behind a wall you
## built — a real move rather than a hopeful one. The distance filter and the
## sort are what keep the cost bounded when there are eight people in the yard
## instead of one; at most `SEE_MAX_LOOKS` rays are spent per look.
func _look() -> void:
	_who = null
	_sees = false
	_sees_player = false
	if _body == null or not is_instance_valid(_body):
		return
	var from := _muzzle()
	var near: Array = []
	for e in Faction.enemies(get_tree(), MACHINE_FACTION):
		var n3 := e as Node3D
		if n3 == null:
			continue
		var d := from.distance_to(Faction.mark_of(e))
		if d > SIGHT:
			continue
		near.append([d, e])
	if near.is_empty():
		return
	near.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	var space := _body.get_world_3d().direct_space_state
	var excl: Array[RID] = [_body.get_rid()]
	for i in mini(near.size(), SEE_MAX_LOOKS):
		var who: Node = (near[i] as Array)[1]
		if Faction.can_see(space, from, who, excl, SIGHT):
			_who = who
			_sees = true
			_sees_player = who == _player
			return


func _muzzle() -> Vector3:
	var local := ToolEntity.point(ENTITY_ID, "muzzle", Vector3(0.0, 0.0, -0.23))
	return _body.global_transform * local


# =====================================================================
#  shooting
# =====================================================================
## ONE RAY, ONE ZAP, ONE IMPULSE. It is hitscan on purpose: a drone that lobbed
## a slow projectile would be a drone you never notice hitting you, and the
## whole point of the WINDUP above is that the shot is the consequence of a
## telegraph you were given time to answer. What lands is an impulse and a
## `ToolZap` burst — the same spark the player's own fourteen tools make, so a
## drone shot reads as part of this game's vocabulary rather than a new one.
func _shoot() -> void:
	var from := _muzzle()
	var to := from + (-_body.global_basis.z) * SHOT_RANGE
	if _who != null and is_instance_valid(_who):
		to = Faction.mark_of(_who)
		var d := to - from
		if d.length() > SHOT_RANGE:
			to = from + d.normalized() * SHOT_RANGE
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [_body.get_rid()]
	q.collide_with_areas = false
	var hit := _body.get_world_3d().direct_space_state.intersect_ray(q)
	var land: Vector3 = hit.get("position", to) if not hit.is_empty() else to
	var normal: Vector3 = hit.get("normal", Vector3.UP) if not hit.is_empty() else Vector3.UP

	_shots += 1
	_draw_tracer(from, land)
	ToolZap.burst(get_tree().current_scene, land, normal, 0.85)
	Sfx.play("npc_drone_zap", from, {"kind": "npc", "db": -7.0, "unit": 7.0,
			"max_dist": 60.0})
	fired.emit(land)

	if hit.is_empty():
		return
	var what: Object = hit.get("collider")
	var dir := (land - from).normalized()
	# A PROP takes an impulse. A CIVILIAN takes damage through the one call that
	# already knows how to knock one down. THE PLAYER is shoved and not damaged,
	# because there is no health in this game and a sandbox that killed you
	# would need a respawn, a HUD and a difficulty curve nobody asked for.
	var rb := what as RigidBody3D
	if rb != null and rb.is_in_group("prop"):
		var j := minf(SHOT_IMPULSE, rb.mass * SHOT_MAX_DELTA_V)
		rb.apply_impulse(dir * j, land - rb.global_position)
		return
	var limb := what as PhysicalBone3D
	if limb != null:
		var rag := Ragdoll.of_limb(limb)
		if rag != null and rag.has_method("hurt"):
			# ...WITH THE SHOOTER NAMED. `Civilian.hurt()` records who hit it so
			# that a blow from somebody with no quarrel is a grudge and a blow
			# from a friendly is ignored. A drone naming itself is what stops a
			# crew man it winged from deciding one of his own did it.
			rag.call("hurt", SHOT_DAMAGE, from, _body)
		elif rag != null:
			rag.shove(dir * SHOT_IMPULSE * 0.4, land)
		return
	var player := what as CharacterBody3D
	if player != null and player.has_method("move_and_slide"):
		player.velocity += dir * 4.5 + Vector3.UP * 1.4


## The shot itself, drawn. A thin additive line from the muzzle to what it hit,
## up for TRACER_LIFE seconds. `top_level` so it does not ride the drone's own
## tumble, and it wears the zap's own §3 yellow.
func _draw_tracer(from: Vector3, to: Vector3) -> void:
	if _tracer == null or not is_instance_valid(_tracer):
		_tracer = MeshInstance3D.new()
		_tracer.name = "tracer"
		_tracer.top_level = true
		_tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tracer.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.018
		cyl.bottom_radius = 0.018
		cyl.height = 1.0
		cyl.radial_segments = 5
		cyl.rings = 0
		_tracer.mesh = cyl
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(HEX_EYE_HOT)
		mat.emission_enabled = true
		mat.emission = Color(HEX_EYE_HOT)
		mat.emission_energy_multiplier = 2.2
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_tracer.material_override = mat
		_body.add_child(_tracer)
	var mid := (from + to) * 0.5
	var len := maxf(from.distance_to(to), 0.05)
	var dir := (to - from).normalized()
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x := up.cross(dir).normalized()
	var z := x.cross(dir).normalized()
	# The cylinder's length runs along its own +Y, so the basis's Y COLUMN
	# carries the length. `Basis.scaled()` scales in world axes and would have
	# stretched the tracer sideways whenever it was not fired straight up.
	_tracer.global_transform = Transform3D(Basis(x, dir * len, z), mid)
	_tracer.visible = true
	_tracer_t = TRACER_LIFE


func _tick_tracer(delta: float) -> void:
	if _tracer == null or not is_instance_valid(_tracer) or not _tracer.visible:
		return
	_tracer_t -= delta
	if _tracer_t <= 0.0:
		_tracer.visible = false


# =====================================================================
#  taking damage
# =====================================================================
## DELTA-V OVER FOUR FRAMES, plus contact impulses as a second signal. Both
## halves are `explosive_barrel.gd`'s argument, one body type along: the solver
## spreads a real contact over three or four steps so a one-frame test never
## sees it, and a drone that is frozen or wedged never changes velocity at all,
## so the impulse reading is the only one that catches shooting a pinned one.
func _watch_impacts(delta: float) -> void:
	if _state == GONE or _body == null:
		return
	_vel_ring.append(_body.linear_velocity)
	while _vel_ring.size() > HIT_WINDOW:
		_vel_ring.remove_at(0)
	if _held or _held_t > 0.0:
		return                        # the beam is allowed 900 m/s^2. See _ready.
	if _vel_ring.size() < HIT_WINDOW:
		return
	# The controller's own thrust is subtracted: a drone accelerating hard under
	# its own rotors has not been hit by anything.
	var dv := (_vel_ring[_vel_ring.size() - 1] - _vel_ring[0]).length()
	dv -= MAX_ACCEL * delta * float(HIT_WINDOW - 1)
	var impulse := 0.0
	var st := PhysicsServer3D.body_get_direct_state(_body.get_rid())
	if st != null:
		for i in st.get_contact_count():
			impulse = maxf(impulse, st.get_contact_impulse(i).length())
	var from_impulse := impulse / maxf(_body.mass, 0.1)
	var worst := maxf(dv, from_impulse)
	if worst <= HIT_DELTA_V:
		return
	hurt((worst - HIT_DELTA_V) * DAMAGE_PER_MS)
	_vel_ring.clear()


func hurt(amount: float) -> void:
	if _state == FALLING or _state == GONE or amount <= 0.0:
		return
	health = maxf(health - amount, 0.0)
	if health <= 0.0:
		_die()


## ROTORS OUT. It is not removed, it FALLS — which is the whole reason the drone
## is a rigid body and not a waypoint follower, and it is the one moment a
## player gets to watch physics do the storytelling. It detonates when it
## arrives, through the game's ONE explosion.
func _die() -> void:
	_state = FALLING
	_fall_t = 0.0
	_stop_hum()
	_paint_eye(0.0, true)
	_body.angular_velocity += Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0),
			randf_range(-1.0, 1.0)).normalized() * FALL_SPIN
	_body.angular_damp = 0.15
	_body.linear_damp = 0.02


func _fall(delta: float) -> void:
	_fall_t += delta
	# It is dead when it lands, or after four seconds if it lands on something
	# that keeps it moving. `is_on_floor` is a CharacterBody3D idea; a rigid
	# body's version of "it arrived" is that it has stopped falling.
	var landed := _body.linear_velocity.y > -0.6 and _fall_t > 0.25
	if not landed and _fall_t < 5.0:
		return
	_state = GONE
	var at := _body.global_position
	destroyed.emit(at)
	# THE GAME'S ONE EXPLOSION, exactly as `ent_barrel_explosive` uses it. The
	# blast throws props and ragdolls, cuts welds, makes the bang, ducks the mix
	# and tells every NPC in earshot — all of that is `DynamiteLink.explode()`
	# and none of it is written twice.
	DynamiteLink.explode(get_tree().current_scene, at,
			ToolEntity.num(ENTITY_ID, "blast_radius", 2.6),
			ToolEntity.num(ENTITY_ID, "blast_strength", 520.0), _body)
	_body.queue_free()


# =====================================================================
#  hard rule 6: the eye
# =====================================================================
## `hot` 0..1 ramps the eye from §3's plastic red to the zap yellow. Two cached
## materials for the whole game, the way `SandboxEntity.paint_surface()` and
## `Props._shared_material()` both do it — a yard of drones owns two Materials,
## not two per drone. The ramp is quantised into six steps for exactly that
## reason: a continuous lerp would need a Material per drone per frame.
func _paint_eye(hot: float, dead: bool = false) -> void:
	var step := -1 if dead else int(round(clampf(hot, 0.0, 1.0) * 5.0))
	_eye_hot = clampf(hot, 0.0, 1.0)
	if step == _eye_step:
		return
	_eye_step = step
	var f := float(maxi(step, 0)) / 5.0
	var col := Color(HEX_EYE_IDLE).lerp(Color(HEX_EYE_HOT), f)
	var energy := lerpf(EYE_EMISSION_IDLE, EYE_EMISSION_HOT, f)
	if dead:
		col = Color(HEX_EYE_IDLE).darkened(0.55)
		energy = 0.0
	var key := "drone_eye_%d%s" % [step, "_dead" if dead else ""]
	SandboxEntity.paint_surface(_body, "eye", key, func(base: Material) -> Material:
		var m := SandboxEntity.derive_std(base)
		m.albedo_color = col
		m.emission_enabled = energy > 0.0
		m.emission = col
		m.emission_energy_multiplier = energy
		return m)


# =====================================================================
#  sound
# =====================================================================
## §7's rotors. AT MOST `MAX_HUM_LOOPS` of them hold one of the audio
## director's ten looping voices: four hums would take nearly half the loop
## budget and leave the Grip Beam and the thrusters fighting for the rest, and
## the ones you can hear are the ones nearest you anyway.
func _start_hum() -> void:
	if _hum != null or _hum_loops >= MAX_HUM_LOOPS:
		return
	_hum = Sfx.loop_on("npc_drone_hum", _body, {"db": -17.0, "unit": 5.0,
			"max_dist": 45.0, "pitch": randf_range(0.94, 1.06)})
	if _hum != null:
		_has_hum = true
		_hum_loops += 1


func _stop_hum() -> void:
	if _hum != null and is_instance_valid(_hum):
		Sfx.stop_loop(_hum)
	if _has_hum:
		_hum_loops = maxi(_hum_loops - 1, 0)
		_has_hum = false
	_hum = null


# =====================================================================
#  helpers / readouts
# =====================================================================
func _ground_y(at: Vector3) -> float:
	var from := Vector3(at.x, at.y + 40.0, at.z)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 90.0)
	q.exclude = [_body.get_rid()] if _body != null else []
	q.collide_with_areas = false
	var hit := _body.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return 0.0
	return float((hit["position"] as Vector3).y)


func state_name() -> String:
	return STATE_NAMES[_state]


## STILL EXACTLY THE OLD QUESTION, which is why it is still here: "can it see
## YOU". `_sees` on its own is now "can it see whatever it is after", and four
## checks in `tests/scenarios/npc_drone.gd` mean the first thing.
func sees_player() -> bool:
	return _sees_player


## Whether it can see the thing it is currently after, whoever that is.
func sees_target() -> bool:
	return _sees


## What it is after. Null on patrol.
func target_node() -> Node:
	return _who


func faction() -> String:
	return MACHINE_FACTION


func target() -> Vector3:
	return _target


## Holding station at a waypoint. A scenario that wants to throw something at a
## drone waits for this; so does a player.
func is_dwelling() -> bool:
	return _dwell > 0.0


func shots_fired() -> int:
	return _shots


func windup() -> float:
	return _windup


func eye_heat() -> float:
	return _eye_hot


func is_alive() -> bool:
	return _state != FALLING and _state != GONE


func held_by_beam() -> bool:
	return _held
