extends Civilian
class_name Fighter

## SOMEBODY WHO FIGHTS BACK, ON THE GROUND.
##
## Before this wave the drone was the only thing in the Yard with any hostility
## in it, and it only ever looked at the player: a crowd of civilians was a crowd
## of people politely walking round each other. A `Fighter` is a `Civilian` that
## has a side and does something about it — and it is a SUBCLASS for exactly the
## reason `Civilian` is a subclass of `Ragdoll`:
##
##     Ragdoll     eleven jointed bodies, undo, cleanup, save/load, the beam
##     Civilian    ...that walks, notices, goes limp with its momentum, gets up
##     Fighter     ...that has a faction and closes on the other one
##
## Nothing below re-implements a limb, a joint, a walk cycle, a transition or a
## damage rule. `Sandbox.cleanup()` takes a fighter away, `Z` takes it back out,
## a save slot carries its pose, the Grip Beam picks it up by one arm and it goes
## limp when you do — all of that is inherited and none of it is written twice.
##
##     Fighter.make(xform, Faction.RED, Fighter.BRAWLER)
##     f.state_name()   -> "walk" / "hunt" / "strike" / "fetch" / "limp" / ...
##     f.role()         -> "brawler" / "thrower"
##
## ===================================================================
##  TWO ROLES, AND WHY THE SECOND ONE IS THE INTERESTING ONE
## ===================================================================
## §1 says the comedy comes from RAGDOLLS AND PHYSICS, not from a stylised art
## style. So the two roles are both physics and neither is a damage number
## pretending to be a fight:
##
##   BRAWLER — closes to arm's length, telegraphs, and swings. What lands is
##     `struck_at()`, the ONE momentum reading `civilian.gd` argues for at
##     length, plus a real impulse on the rig it hit — so a man who is knocked
##     down is knocked down BY the punch, tumbling the way the punch pushed him,
##     and the same swing knocks a drone out of the air through the drone's own
##     delta-v damage reading with no new rule anywhere.
##
##   THROWER — walks to the nearest loose prop, HAULS IT UP off the ground on a
##     spring (the same controller `drone.gd` flies on), carries it, and lobs it
##     on a solved ballistic arc at somebody it can see. Everything that happens
##     after the crate leaves his hands is the physics engine: it can miss, it
##     can bounce, it can hit one of his own side, it can land in the pond. The
##     damage is the civilian's existing hitbox — `mass x closing speed` — so a
##     thrown barrel and a thrown plank hurt exactly as much as their momentum
##     says they should, and nobody had to invent a "thrown object" rule.
##
## The thrower is why a fight in this yard is worth watching: two brawlers is a
## scuffle, but a brawler charging through a barrel that another man threw at
## somebody else is the sandbox doing the storytelling.
##
## ===================================================================
##  WHAT IT WILL NOT DO
## ===================================================================
##   * IT NEVER TARGETS ITS OWN SIDE. Targets come from `Faction.enemies()`,
##     which is a filter on the hostility table and cannot return a friendly.
##     A blow that lands on a friendly (a stray crate, a blast) is recorded and
##     IGNORED — see `Civilian._note_attacker()` — because a crowd fight is full
##     of strays and a faction that turns on itself is not a faction.
##   * IT NEVER SEES THROUGH THE WORLD. Every target has to pass
##     `Faction.can_see()`, which is the ray `drone.gd` has always cast: a dev
##     wall, a building, or a wall you built out of the construction kit breaks
##     it, with no line about walls in this file.
##   * IT DOES NOT HIT A MAN WHO IS DOWN. `Faction.is_live()` drops anything
##     that is limp or falling out of the sky, so a fight ends instead of
##     becoming a beating.
##
## ===================================================================
##  §9: WHAT IT COSTS
## ===================================================================
## Everything `Civilian` costs, plus: one bounded look every `SEE_EVERY` physics
## frames (at most `SEE_MAX_RAYS` rays, and the candidates are distance-filtered
## before any ray is spent), one spring while a thrower is actually carrying
## something, and a prop scan that only runs when a thrower has no prop and its
## reload is up. A fighter with nobody to fight is a civilian, exactly.

# --------------------------------------------------------------- the roles --
const BRAWLER := "brawler"
const THROWER := "thrower"
const ROLES := [BRAWLER, THROWER]

const ROLE_NAME := {BRAWLER: "Brawler", THROWER: "Thrower"}

const FIGHTER_GROUP := "npc_fighter"

## The two states a `Civilian` does not have. They continue the base enum, and
## `Civilian._physics_process`'s `match` already routes anything that is not
## LIMP / DEAD / GETUP through `_run_alive()`, so no dispatch had to change.
const HUNT := 6
const STRIKE := 7
const FETCH := 8
const EXTRA_STATES := ["hunt", "strike", "fetch"]

# ------------------------------------------------------------- perception --
## A fighter is LOOKING for a fight, so it sees further than a bystander who is
## only noticing one. 30 m is a little over the drone's `LOSE` distance, which
## keeps the three-way engagement ranges in the same register.
const FIGHT_SIGHT := 30.0
const CHARGE_SPEED := 3.4             ## `Civilian.FLEE_SPEED` is 3.6; a charge is
                                      ## a run, not a sprint away from something

# ------------------------------------------------------------------ melee --
const REACH := 2.0                    ## metres, centre to centre, at which it swings
const SWING_TIME := 0.62              ## the whole action
const SWING_HIT := 0.30               ## ...and when in it the blow lands
const SWING_COOL := 0.85
## WHAT A PUNCH IS WORTH, IN THE GAME'S OWN CURRENCY. `Civilian` reads every
## blow as momentum: nothing under `IMPACT_MOMENTUM` (55 kg·m/s) happened at
## all, and above it the damage is `(m - 55) * 0.32` with a floor at
## `KNOCK_DAMAGE`. 170 is therefore (170 - 55) * 0.32 = **36.8 damage**, which
## is a knockdown (it clears the 12 floor) and takes three landed blows to put
## a 100-health man out — i.e. a fight is an EXCHANGE and not an execution.
## Stated as momentum rather than as damage on purpose: it is the same number a
## thrown crate and a drone's bolt are measured in, so a punch can be compared
## with them instead of being a private rule.
const PUNCH_MOMENTUM := 170.0
## ...and what the punch does PHYSICALLY, which is the half §1 cares about.
## Capped as a DELTA-V rather than as an impulse for the reason
## `Drone.SHOT_MAX_DELTA_V` gives: 240 N·s is a shove on a 79 kg man and a
## cannon on a 6.65 kg airframe.
const PUNCH_IMPULSE := 260.0
const PUNCH_MAX_DELTA_V := 7.0

# ----------------------------------------------------------------- throwing --
const THROW_TIME := 0.70
const THROW_HIT := 0.42               ## when in the action the prop leaves
const THROW_COOL := 2.6
const THROW_MIN := 4.5                ## it will not lob at somebody in its face
const THROW_MAX := 20.0
const THROW_SPEED := 12.0             ## horizontal m/s of the lob
const THROW_SPIN := 6.0

## What a man can pick up. The lower bound stops a thrower fixating on a
## 0.4 kg cone; the upper is what one person can plausibly haul and also what
## keeps a hit an EXCHANGE — a 30 kg drum at 12 m/s is 360 kg·m/s, i.e.
## (360 - 55) * 0.32 = 97 damage, one hit from lethal and not past it.
const CARRY_MIN_MASS := 3.0
const CARRY_MAX_MASS := 32.0
const FETCH_SEARCH := 14.0            ## how far it will walk for something to throw
const PICKUP_DIST := 1.5              ## ...and how close it has to get to lift it

## THE HAUL, WHICH IS A SPRING AND NOT A TELEPORT. Same argument `drone.gd`
## makes for its rotors: setting a body's transform every frame makes it
## infinitely stiff and un-physical, and the whole point of this NPC is that
## everything it does goes through the solver. `F = k*(want - here) - c*v + m*g`,
## clamped, exactly as the drone flies.
## Tuned as a lift and not as a catapult: at 46 m/s^2 the load arrived at the
## hands doing about 9 m/s, which is a barrel being thrown UPWARDS through its
## own carrier. 22 is a bit over twice gravity — a hard, believable heave — and
## the load reaches the hands at about 3 m/s.
const HAUL_K := 40.0
const HAUL_C := 13.0
const HAUL_MAX_ACCEL := 26.0

## HOW LONG HE HEAVES BEFORE HE MAY THROW, and this is a VISUAL constant with a
## measurement behind it. Without it, `_take()` and `_begin("throw")` happened on
## consecutive frames and the barrel left 0.42 s later having risen 0.73 m of the
## 1.42 m it needed — so the frame this wave captured of a "throw" was a man
## standing over a barrel that was still on the ground, waving. It reads as
## telekinesis, which is the one thing §1 says this game must never look like.
##
## 0.85 s is what the spring needs to bring a 16 kg barrel from the plaza into
## the hands and stop it there, and it buys the throw a shape as well: he picks
## it up, carries it a couple of paces toward whoever he is after, and then lobs
## it. The scenario measures the height the load is at THE MOMENT IT LEAVES and
## fails if it is not in his hands.
const HEAVE_TIME := 0.85
## WHERE THE HANDS ARE. `HOLD_FWD` is not a taste number: the mover capsule is
## `CAPSULE_RADIUS` = 0.34 m and a throwable prop is up to about 0.3 m across, so
## anything under ~0.65 m holds the load INSIDE the carrier. It was 0.55, and the
## consequence was violent — see `_release_carry()`.
const HOLD_UP := 1.62                 ## where the hands are, metres above the feet
const HOLD_FWD := 0.95
const HAUL_LOST := 3.2                ## drop it if it gets this far from the hands

var _role := BRAWLER

## The action in flight: "" / "swing" / "throw", how far into it we are, and
## whether the one moment inside it that DOES something has happened yet.
var _act := ""
var _act_t := 0.0
var _act_done := false
var _cool := 0.0

## The prop a thrower is walking to, and the one it has in its hands.
var _fetch: RigidBody3D = null
var _carry: RigidBody3D = null
var _excepted: Array[RigidBody3D] = []

var _swings := 0
var _throws := 0
var _last_hit: Node = null
## The prop that has just left this fighter's hands, and how long it stays its
## own. See `_ignores_impact()`.
var _thrown: RigidBody3D = null
var _thrown_t := 0.0
## THE LAST THROW, RECORDED ON THE FRAME IT HAPPENS.
##
## `tests/scenarios/npc_factions.gd` measured this from outside first and got
## "6.58 m of lift, 11.93 m from his hands" for a throw that was fine: the
## scenario's sampling loop `await`s a screenshot in the middle of the window,
## screenshots take frames, and the release happened inside the gap. That is the
## fourth instrument in this project caught reading a number after the thing it
## measures had stopped happening (`RESUME.md` lists the other three). An
## instrument that has to be inside the event belongs inside the object.
var _last_throw: Dictionary = {}
const THROWN_GRACE := 0.6

## A prop that has been put down or thrown and is still holding this fighter's
## collision exceptions until it is provably clear of him. See `_release_carry`.
var _clearing: RigidBody3D = null
var _clearing_t := 0.0
const CLEAR_TIME := 1.2
const CLEAR_DIST := 1.5


# =====================================================================
#  spawn
# =====================================================================
## `xform` places the fighter's FEET, exactly like `Ragdoll.spawn()` and
## `Civilian.create()`.
static func make(xform: Transform3D = Transform3D.IDENTITY,
		faction_id: String = Faction.RED, role: String = BRAWLER,
		parent: Node = null, force: bool = false) -> Fighter:
	# The cap splits the same way `Civilian.create()`'s does: a budget on what a
	# player can pile up is not a licence to lose what a save slot held.
	if not force and not npcs_allow(FIGHTER_GROUP):
		return null
	var f := Ragdoll.place(Fighter.new(), xform, "", parent, "npc_fighter") as Fighter
	if f == null:
		return null
	f._role = role if ROLES.has(role) else BRAWLER
	f.set_meta("npc_role", f._role)
	f.set_faction(faction_id)
	return f


## The Q menu's NPCs tab: one tile per crew per role, grouped under the crew's
## own name so the tab reads as two sides rather than as four strangers. Both
## lists are walked rather than typed out, so a third crew in `Faction.DEFS` and
## `Faction.CREWS` is four lines of data and no code.
static func register() -> void:
	if meta().is_empty():
		return
	for crew in Faction.CREWS:
		var fid := String(crew)
		for role in ROLES:
			var rid := String(role)
			SpawnCatalog.add("npcs", "npc_%s_%s" % [fid, rid],
					"%s %s" % [Faction.display_name(fid), ROLE_NAME[rid]],
					func(xform: Transform3D) -> Node3D:
						# The menu's ghost sits where a PROP's centre would go
						# and a person's origin is at their feet, so it is
						# dropped in from the ghost's height — the same two
						# lines `Ragdoll.register()` and `Civilian.register()`
						# both use, for the same reason.
						var at := xform
						at.origin.y += 0.9
						return make(at, fid, rid),
					_crew_preview(fid), Faction.display_name(fid))


## The tile thumbnail: the bind-pose humanoid WEARING THE CREW'S COLOURS.
##
## `Ragdoll.preview_mesh()`'s header records why this matters — a thumbnail
## renderer is handed a Mesh and no instance, and a crew's colour lives in
## instance overrides, so a tab of four tiles would otherwise be four identical
## blue figures under four different captions. The outfit is baked into a copy
## of the mesh out of the SAME cached materials the real fighter wears, so the
## menu shows the side you are about to spawn.
static func _crew_preview(faction_id: String) -> Mesh:
	var base := preview_mesh()
	var d := Faction.def(faction_id)
	if base == null or not d.has("shirt"):
		return base
	var tinted := base.duplicate() as Mesh
	for i in tinted.get_surface_count():
		var mat := tinted.surface_get_material(i)
		var mat_name := "" if mat == null else String(mat.resource_name)
		for slot in ["shirt", "pants", "boots"]:
			var key := String(slot)
			if mat_name.contains(key) and d.has(key):
				tinted.surface_set_material(i,
						Ragdoll._outfit_material(mat, String(d[key])))
	return tinted


# =====================================================================
#  the four seams `Civilian` left open
# =====================================================================
func _kind_group() -> String:
	return FIGHTER_GROUP


func _kind_name() -> String:
	return "fighter"


func _all_state_names() -> Array:
	return STATE_NAMES + EXTRA_STATES


func threat_sight() -> float:
	return FIGHT_SIGHT


func role() -> String:
	return _role


func _build(m: Dictionary) -> void:
	super._build(m)
	set_meta("npc_role", _role)


# =====================================================================
#  the fight
# =====================================================================
## `Civilian._think()` calls this on every frame it is on its feet, right after
## the perception pass has written `_threat`. Returning true means "this frame is
## decided" — no wandering, no stopping to look at the player, no obstacle probe
## fighting the charge for the heading.
func _react_to_threat(delta: float) -> bool:
	_cool = maxf(_cool - delta, 0.0)
	_thrown_t = maxf(_thrown_t - delta, 0.0)
	_tick_clearing(delta)
	_hold_carry(delta)

	# 1. An action already in flight is committed. A swing you can cancel is a
	#    swing with no telegraph, and the telegraph is the fight (§2.6).
	if _act != "":
		_run_action(delta)
		return true

	var who := _threat
	if who == null or not is_instance_valid(who) or not Faction.is_live(who):
		_threat = null
		return _stand_down()

	var mark := Faction.mark_of(who)
	var flat := mark - global_position
	flat.y = 0.0
	var d := flat.length()
	_heading = flat.normalized() if d > 0.05 else _heading

	# 2. Arm's length: swing, whatever the role. A thrower with somebody in his
	#    face does not stand there trying to lob a barrel over their head.
	if d <= REACH:
		if _cool <= 0.0:
			_begin("swing")
		else:
			_state = STRIKE
		return true

	# 3. A thrower with something in its hands, at a range worth lobbing from.
	if _role == THROWER and _carry != null and is_instance_valid(_carry):
		if d >= THROW_MIN and d <= THROW_MAX and _cool <= 0.0:
			_begin("throw")
			return true
		# Too close to lob and too far to hit: back off rather than close in,
		# which is what makes the two roles read differently from across the yard.
		if d < THROW_MIN:
			_heading = -_heading
		_state = HUNT
		return true

	# 4. A thrower with empty hands looks for something to pick up. If there is
	#    nothing within reach of the fight it charges like a brawler, which is
	#    also what happens on bare plaza — a role that stops working when the
	#    yard is tidy would be a role that mostly does not work.
	if _role == THROWER and _cool <= 0.0 and _seek_prop(d):
		return true

	_state = HUNT
	_avoid_while_hunting()
	return true


## A CHARGE STILL HAS TO GET ROUND THINGS. `Civilian._think()`'s obstacle probe
## lives in the wander branch this method has just skipped, so a fighter running
## at somebody through a building would push at the wall for ever. It is the
## SAME probe, at the same rate — three chest-height rays every `AVOID_EVERY`
## frames — so a fighter and a bystander negotiate the yard identically.
func _avoid_while_hunting() -> void:
	_avoid_n += 1
	if _avoid_n >= AVOID_EVERY:
		_avoid_n = 0
		_avoid_turn = _probe()
	if absf(_avoid_turn) > 0.001:
		_heading = _heading.rotated(Vector3.UP, _avoid_turn)


## Nothing to fight. Hand the frame back to the wander — but only once, so a
## fighter standing over the man it just put down goes back to walking rather
## than re-picking a destination every frame.
func _stand_down() -> bool:
	if _state == HUNT or _state == STRIKE or _state == FETCH:
		_state = WALK
		_pause_t = randf_range(0.3, 1.0)
		_pick_target()
	_release_carry()
	return false


func _begin(what: String) -> void:
	_act = what
	_act_t = 0.0
	_act_done = false
	_state = STRIKE


func _run_action(delta: float) -> void:
	_act_t += delta
	var span := SWING_TIME if _act == "swing" else THROW_TIME
	var at := SWING_HIT if _act == "swing" else THROW_HIT
	# Keep facing what you are hitting: a punch that lands sideways is a punch
	# nobody can read.
	var who := _threat
	if who != null and is_instance_valid(who):
		var flat := Faction.mark_of(who) - global_position
		flat.y = 0.0
		if flat.length() > 0.05:
			_heading = flat.normalized()
	if not _act_done and _act_t >= at:
		_act_done = true
		if _act == "swing":
			_land_swing()
		else:
			_let_go()
	if _act_t >= span:
		_cool = SWING_COOL if _act == "swing" else THROW_COOL
		_act = ""
		_act_t = 0.0
		_state = HUNT


# =====================================================================
#  a punch
# =====================================================================
func _land_swing() -> void:
	_swings += 1
	var who := _threat
	if who == null or not is_instance_valid(who) or not Faction.is_live(who):
		return
	var mark := Faction.mark_of(who)
	# IT CAN MISS. The blow is resolved where the fist arrives, not where the
	# swing started, so somebody who walked out of reach during the telegraph is
	# not hit — which is the whole reason the telegraph is 0.30 s long.
	if global_position.distance_to(mark) > REACH * 1.35:
		return
	var dir := mark - (global_position + Vector3.UP * 1.3)
	if dir.length() < 0.05:
		dir = -global_basis.z
	dir = dir.normalized()
	# Up and away: a punch that only pushes horizontally slides a ragdoll along
	# the ground, and a ragdoll that tumbles is the entire point (§1).
	dir = (dir + Vector3.UP * 0.45).normalized()
	_last_hit = who
	# A LANDED BLOW MAKES A NOISE AND A MISS DOES NOT, which is the only audible
	# difference between the two and is therefore the one that has to exist.
	# `npc_body_thud` is the game's own "a person arrives hard" voice, pitched
	# up: a new sample for a punch would be a second sound saying the same thing.
	Sfx.play("npc_body_thud", mark, {"kind": "impact", "db": -11.0, "unit": 4.0,
			"max_dist": 34.0, "pitch": randf_range(1.25, 1.42)})
	_deal(who, dir, mark, PUNCH_MOMENTUM, PUNCH_IMPULSE)


## THE ONE PLACE THIS NPC HURTS ANYTHING, and every branch of it forwards into a
## rule that already existed:
##
##   a person   `Civilian.struck_at()` — the momentum model, thresholds, floor
##              and knockdown included — and then a real impulse on the rig, so
##              the fall is the punch and not an animation.
##   a drone    an impulse, capped as a delta-v, which `Drone._watch_impacts()`
##              reads as damage on its own. No second damage number exists.
##   a ragdoll  a shove. There is nothing to hurt.
##   the player a shove, and NOT damage: `drone.gd`'s header has the argument
##              (there is no health in this game and a sandbox that killed you
##              would need a respawn, a HUD and a difficulty curve nobody asked
##              for), and the weapons wave owns the player's own damage wiring.
func _deal(who: Node, dir: Vector3, at: Vector3, momentum: float, impulse: float) -> void:
	var civ := who as Civilian
	if civ != null:
		civ.struck_at(momentum, global_position, self)
		# `struck_at` -> `hurt` -> `go_limp` runs synchronously, so by here the
		# rig is eleven bodies the solver owns and the impulse lands on them.
		civ.shove(dir * impulse, at)
		return
	var rb := who as RigidBody3D
	if rb != null:
		var j := minf(impulse, rb.mass * PUNCH_MAX_DELTA_V)
		rb.apply_impulse(dir * j, at - rb.global_position)
		return
	var rag := who as Ragdoll
	if rag != null:
		rag.shove(dir * impulse, at)
		return
	var p := who as CharacterBody3D
	if p != null and p.has_method("move_and_slide"):
		p.velocity += dir * 5.0 + Vector3.UP * 1.6


# =====================================================================
#  finding, hauling and throwing a prop
# =====================================================================
## Walk to the nearest thing worth throwing, and pick it up when you get there.
## Returns true if this frame was spent on it.
func _seek_prop(_enemy_dist: float) -> bool:
	if _fetch == null or not _throwable(_fetch):
		_fetch = _nearest_prop()
	if _fetch == null:
		return false
	var flat := _fetch.global_position - global_position
	flat.y = 0.0
	if flat.length() > PICKUP_DIST:
		_heading = flat.normalized()
		_state = FETCH
		return true
	_take(_fetch)
	_fetch = null
	_state = HUNT
	return true


## THE LIBRARY IS THE AMMUNITION. Group `prop` is every crate, drum, plank,
## girder and construction piece in the game, so a thrower uses whatever the
## player happened to leave lying about — which is why this reads as a fight in
## a yard rather than as a spawner.
func _nearest_prop() -> RigidBody3D:
	var best: RigidBody3D = null
	var best_d := FETCH_SEARCH
	for b in get_tree().get_nodes_in_group("prop"):
		var rb := b as RigidBody3D
		if not _throwable(rb):
			continue
		var d := global_position.distance_to(rb.global_position)
		if d >= best_d:
			continue
		best_d = d
		best = rb
	return best


func _throwable(rb: RigidBody3D) -> bool:
	if rb == null or not is_instance_valid(rb) or not rb.is_inside_tree():
		return false
	if rb == _carry:
		return false
	if rb.freeze:
		return false                       # frozen on purpose by somebody
	if rb.mass < CARRY_MIN_MASS or rb.mass > CARRY_MAX_MASS:
		return false
	# ONLY THE LIBRARY. A `ToolEntity` body carries `entity_id` — that is the
	# wheel, the thruster, the balloon, the hoverball, the button, the charge,
	# the buggy, the lamp, the radio, the explosive barrel and the drone itself.
	# Pulling the tyre off somebody's parked cart would be funny exactly once,
	# and picking up a live charge would not be funny at all.
	if rb.has_meta("entity_id"):
		return false
	# A WELDED MEMBER IS PART OF A MACHINE SOMEBODY BUILT. `WeldLink.root_of()`
	# is the same question `SeatDrive` asks to find its own wheels; a body that
	# is its own root is loose.
	if WeldLink.root_of(rb) != rb:
		return false
	return true


## Take it in both hands. The collision exceptions are the load-bearing half:
## an animated fighter's eleven limbs are KINEMATIC, i.e. infinite mass, so a
## 30 kg drum held at chest height fights them every frame and the man shudders
## on the spot — the same failure `Civilian._build_mover()` records for its own
## capsule, one body along.
func _take(rb: RigidBody3D) -> void:
	if rb == null or not is_instance_valid(rb):
		return
	_carry = rb
	_excepted.clear()
	for b in limbs():
		if is_instance_valid(b):
			rb.add_collision_exception_with(b)
	if mover != null and is_instance_valid(mover):
		rb.add_collision_exception_with(mover)
	_excepted.append(rb)
	rb.sleeping = false
	# See HEAVE_TIME. `_cool` already gates the throw, so the heave costs no
	# second timer and no second state.
	_cool = maxf(_cool, HEAVE_TIME)


## LET GO OF IT — BUT NOT OF THE COLLISION EXCEPTIONS, NOT YET.
##
## THIS IS THE SECOND TIME THIS FILE HAS BEEN BITTEN BY THE FACT THAT AN
## ANIMATED FIGHTER'S LIMBS ARE KINEMATIC, I.E. INFINITE MASS. The load is held
## at the hands, which is inside the carrier's own capsule at any sensible hold
## distance, and the exceptions are what stop the two fighting. Dropping them on
## the same frame the prop is released hands the solver a 16 kg barrel deeply
## penetrating an infinite-mass body, and it resolves that the only way it can:
## **measured, a barrel thrown at 13.5 m/s reached 29.9 m/s and travelled 52 m,
## the wrong way** — a throw that was perfectly aimed (0.53 m from his hands,
## 219 kg·m/s at the target's chest) and arrived nowhere near anybody.
##
## So the exceptions come off when the prop is CLEAR — 1.5 m from the carrier's
## chest, or after `CLEAR_TIME`, whichever is first. A thrown barrel covers that
## in a tenth of a second; one that is simply dropped takes the timeout, which is
## also right (it is lying at his feet and he should be able to walk off it).
func _release_carry() -> void:
	if _carry == null or not is_instance_valid(_carry):
		_carry = null
		_excepted.clear()
		return
	_drop_clearing()                   # whatever was clearing before, now
	_clearing = _carry
	_clearing_t = CLEAR_TIME
	_carry = null
	_excepted.clear()


func _drop_clearing() -> void:
	if _clearing == null:
		return
	if is_instance_valid(_clearing):
		for b in limbs():
			if is_instance_valid(b):
				_clearing.remove_collision_exception_with(b)
		if mover != null and is_instance_valid(mover):
			_clearing.remove_collision_exception_with(mover)
	_clearing = null


func _tick_clearing(delta: float) -> void:
	if _clearing == null:
		return
	if not is_instance_valid(_clearing):
		_clearing = null
		return
	_clearing_t -= delta
	var chest := global_position + Vector3.UP * 1.0
	if _clearing_t <= 0.0 \
			or _clearing.global_position.distance_to(chest) > CLEAR_DIST:
		_drop_clearing()


## WHAT YOU ARE HOLDING HAS NOT HIT YOU. See `Civilian._ignores_impact()` for
## the measurement — this override is the whole of the fix.
func _ignores_impact(rb: RigidBody3D) -> bool:
	if rb == null:
		return false
	if rb == _carry or rb == _clearing:
		return true
	return rb == _thrown and _thrown_t > 0.0


## A MAN CARRYING A BARREL AT CHEST HEIGHT CANNOT SEE PAST IT, and that was a
## real bug rather than a feature: `Civilian._excl()` lists the looker's own
## colliders so its eye ray does not stop inside its own ribs, and a prop held
## 0.55 m in front of the face at 1.62 m is squarely on that ray. Measured
## before this override: a thrower picked a barrel up, immediately lost sight of
## the man it was about to throw it at, `_stand_down()` dropped the barrel, and
## it did that over and over — **carried the barrel, lifted it 0.60 m, and threw
## it 0 times in eleven seconds**.
##
## The same list is what the obstacle probe and the ground ray use, and
## excluding what you are carrying is right for all three.
func _excl() -> Array[RID]:
	var out := super()
	if _carry != null and is_instance_valid(_carry):
		out.append(_carry.get_rid())
	return out


## Where the hands are, in world space.
func hold_point() -> Vector3:
	return global_position + Vector3.UP * HOLD_UP + (-global_basis.z) * HOLD_FWD


## THE HAUL. A spring, clamped, with gravity cancelled inside the controller —
## `drone.gd`'s flight model exactly, and for the same reason: the prop stays a
## body the solver owns, so the Grip Beam can take it out of a man's hands and a
## blast can blow it out of them.
func _hold_carry(delta: float) -> void:
	if _carry == null:
		return
	if not is_instance_valid(_carry) or not _throwable_still(_carry):
		_release_carry()
		return
	var want := hold_point()
	var here := _carry.global_position
	if here.distance_to(want) > HAUL_LOST:
		_release_carry()                   # somebody took it, or it got away
		return
	var a := (want - here) * HAUL_K - _carry.linear_velocity * HAUL_C
	a += Vector3.UP * WorldGravity.world_g()
	if a.length() > HAUL_MAX_ACCEL:
		a = a.normalized() * HAUL_MAX_ACCEL
	_carry.apply_central_force(a * _carry.mass)
	_carry.sleeping = false
	# It keeps the prop upright-ish so the throw reads as a throw and not as a
	# tumble that happens to travel.
	_carry.angular_velocity = _carry.angular_velocity * maxf(0.0, 1.0 - 6.0 * delta)


func _throwable_still(rb: RigidBody3D) -> bool:
	return is_instance_valid(rb) and rb.is_inside_tree() and not rb.freeze


## THE LOB, SOLVED RATHER THAN GUESSED. Given a flight time `t` the launch
## velocity that puts a ballistic body exactly on a point is
##
##     v = (to - from) / t + 0.5 * g * t * UP
##
## which is the parabola, not an approximation of it. `t` comes from a chosen
## horizontal speed, so a longer throw is a higher arc at the same effort —
## which is what a person does. `g` is read LIVE from `WorldGravity`, so a
## thrower on the Moon preset lobs a Moon arc rather than an Earth one.
func _let_go() -> void:
	var rb := _carry
	if rb == null or not is_instance_valid(rb):
		_release_carry()
		return
	var who := _threat
	var to: Vector3 = Faction.mark_of(who) if who != null and is_instance_valid(who) \
			else global_position + (-global_basis.z) * 10.0
	if to == Vector3.INF:
		to = global_position + (-global_basis.z) * 10.0
	var from := rb.global_position
	var flat := to - from
	flat.y = 0.0
	var t := clampf(flat.length() / THROW_SPEED, 0.25, 2.2)
	var g := WorldGravity.world_g()
	var v := (to - from) / t + Vector3.UP * (0.5 * g * t)
	# ON THE FRAME IT LEAVES. `hold_point()` is where the hands are, so `gap` is
	# "was it actually in his hands", and `lift` is how far off the ground.
	var hands := hold_point()
	_last_throw = {
		"from": from,
		"to": to,
		"gap": from.distance_to(hands),
		"lift": from.y - global_position.y,
		"speed": v.length(),
		"mass": rb.mass,
		"momentum": rb.mass * v.length(),
		"target": who,
	}
	_release_carry()
	_thrown = rb
	_thrown_t = THROWN_GRACE
	rb.linear_velocity = Vector3.ZERO
	rb.apply_central_impulse(v * rb.mass)
	rb.angular_velocity = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0),
			randf_range(-1.0, 1.0)).normalized() * THROW_SPIN
	_throws += 1
	Sfx.play("npc_gasp", global_position + Vector3.UP * 1.4,
			{"kind": "npc", "db": -16.0, "unit": 4.0, "max_dist": 32.0,
			"pitch": randf_range(0.85, 0.95)})


# =====================================================================
#  moving, posing, and going down
# =====================================================================
func _desired_speed() -> float:
	match _state:
		HUNT:
			return CHARGE_SPEED
		FETCH:
			return CHARGE_SPEED * 0.8
		STRIKE:
			return 0.0
	return super()


## THE TELEGRAPH, DRAWN. §2.6: if you cannot SEE the state it does not exist,
## and a punch you cannot see coming is a punch that reads as a bug.
##
## The arm cocks back over the first `SWING_HIT` seconds and drives through in
## the remainder, with the torso twisting into it — written AFTER `super()` so
## it overwrites whatever the walk cycle put in those three bones rather than
## fighting it. A thrower's action is the same shape upwards: the prop is
## already visibly over his shoulder on the spring, so the arms follow it.
func _pose() -> void:
	super()
	if _act == "":
		if _carry != null and is_instance_valid(_carry):
			# Carrying: both arms up and forward, which is also what stops the
			# walk cycle swinging them through the crate.
			_bone("upper_arm_r", 78.0, 14.0)
			_bone("upper_arm_l", 78.0, -14.0)
			_bone("lower_arm_r", 46.0)
			_bone("lower_arm_l", 46.0)
		return
	var span := SWING_TIME if _act == "swing" else THROW_TIME
	var at := SWING_HIT if _act == "swing" else THROW_HIT
	var t := clampf(_act_t / maxf(span, 0.01), 0.0, 1.0)
	var k := clampf(at / maxf(span, 0.01), 0.05, 0.95)
	var drive := 0.0
	if t <= k:
		drive = -(t / k)                        # cock back
	else:
		drive = (t - k) / maxf(1.0 - k, 0.01)   # through
	if _act == "swing":
		_bone("upper_arm_r", 30.0 + 95.0 * drive, 18.0)
		_bone("lower_arm_r", 68.0 - 46.0 * maxf(drive, 0.0))
		_bone("torso", TORSO_LEAN + 6.0 * drive, 0.0, -16.0 * drive)
	else:
		_bone("upper_arm_r", 70.0 + 60.0 * drive, 16.0)
		_bone("upper_arm_l", 70.0 + 60.0 * drive, -16.0)
		_bone("lower_arm_r", 50.0 - 30.0 * maxf(drive, 0.0))
		_bone("lower_arm_l", 50.0 - 30.0 * maxf(drive, 0.0))
		_bone("torso", TORSO_LEAN - 8.0 * drive, 0.0, 0.0)


## A FIGHTER WITH SOMEBODY TO FIGHT DOES NOT RUN FROM A BANG. `Civilian.alarm()`
## sweeps every person in the yard when something goes off, which is right for a
## bystander and wrong for a man mid-swing — and a crowd fight that scatters the
## first time a barrel goes up is a crowd fight nobody gets to watch. It still
## runs from a blast when it has nobody in sight, which is what keeps it a person.
func flee_from(at: Vector3) -> bool:
	if _threat != null and is_instance_valid(_threat) and Faction.is_live(_threat):
		return false
	return super(at)


## Going down drops what you were holding, and the crate falls where you were —
## which is exactly what should happen and costs one line.
func go_limp(reason: String = "") -> void:
	_release_carry()
	_fetch = null
	_act = ""
	_act_t = 0.0
	super(reason)


func _exit_tree() -> void:
	_release_carry()
	_drop_clearing()


# =====================================================================
#  readouts and persistence
# =====================================================================
func swings() -> int:
	return _swings


func throws() -> int:
	return _throws


## What the last throw was, measured on the frame it left. See `_last_throw`.
func last_throw() -> Dictionary:
	return _last_throw.duplicate()


func carrying() -> RigidBody3D:
	return _carry


func last_hit() -> Node:
	return _last_hit


func is_attacking() -> bool:
	return _act != ""


func npc_capture() -> Dictionary:
	var d := super()
	d["role"] = _role
	return d


func npc_restore_begin(d: Dictionary) -> void:
	_role = String(d.get("role", BRAWLER))
	if not ROLES.has(_role):
		_role = BRAWLER
	set_meta("npc_role", _role)
	super(d)
