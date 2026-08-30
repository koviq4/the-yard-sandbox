extends ToolConstraint
class_name DynamiteLink

## A CHARGE, ARMED TO A NUMBER KEY — and what happens when you press it.
##
## `body_a` is the charge entity. `body_b` is the prop it was stuck to, or null
## when it was stuck to the world (a charge on the plaza under a stack of crates
## is the whole point of the tool, so unlike the Wheel and Thruster this one does
## not require a prop).
##
## ---------------------------------------------------------------------------
## THE BLAST IS AN IMPULSE FIELD, AND IT IS APPLIED PER PIECE
## ---------------------------------------------------------------------------
## Every physics body within `radius` gets
##
##     J = STRENGTH * falloff(d) * direction_from_the_charge
##
## with `falloff(d) = (1 - d/R)^2` — zero at the edge, no discontinuity, and no
## singularity at the centre, which an inverse-square field has and which throws
## anything unlucky enough to be standing at the origin into orbit.
##
## THE IMPULSE IS COMPUTED PER MEMBER AND SUMMED ONTO THE ROOT. A welded
## assembly is ONE simulated body (see weld_link.gd), so a naive "for every prop
## in range, push its root" would hit a five-crate bridge five times with five
## impulses all through the root's centre of mass, which is both five times too
## much force and no torque at all. Instead each member's own position gives its
## own impulse and its own lever arm, and those are accumulated onto the body the
## solver actually owns. A bridge hit at one end therefore cartwheels, which is
## what an explosion does to a bridge.
##
## ---------------------------------------------------------------------------
## WELDS BREAK, AND THEY BREAK FIRST
## ---------------------------------------------------------------------------
## The brief asks that "welds within the blast can break", and the ORDER matters
## more than the rule: welds are cut BEFORE any impulse is applied, so the pieces
## are already separate bodies when the force arrives and they fly apart
## individually. Cut them afterwards and the whole assembly first accelerates as
## one lump and only then falls to bits, which reads as a bug.
##
## `WeldLink.rebuild_all()` runs deferred (a weld group cannot be dissolved from
## inside the notification that a weld is going), so the impulse pass is deferred
## behind it — queued after, therefore run after.
##
## A weld breaks when the impulse the blast would put across it exceeds
## `BREAK_IMPULSE` scaled by the weld's own mass, i.e. a light bracket lets go
## and a pair of 300 kg girders does not. That is a threshold, not a coin flip:
## the same charge at the same distance always breaks the same welds.
##
## ---------------------------------------------------------------------------
## WHAT IT DOES NOT DO
## ---------------------------------------------------------------------------
## There is no line-of-sight test — a crate behind a wall is thrown as if the
## wall were not there. Adding one is a ray per body per blast and is the obvious
## next step; it is left out here because the yard's walls are few and the
## shadowing would mostly hide the effect rather than improve it.

const KIND := "charge"

const RADIUS_MIN := 2.0
const RADIUS_MAX := 16.0
const RADIUS_STEP := 1.0
const RADIUS_DEFAULT := 6.0

## Newton-seconds at the centre of the blast, on a body of any mass.
##
## THE FIRST NUMBER HERE WAS 4,800 AND IT WAS FIVE TIMES TOO BIG. Its own comment
## claimed it "throws a crate stack convincingly without launching anything out
## of the map", and the arithmetic in the same comment says otherwise: 64 m/s on
## a 75 kg crate is a ballistic range of four hundred metres across a yard that
## is three hundred wide. §6 cares about this — the pond is deliberately shallow
## "so sunk contraptions can be retrieved, not lost" — and a charge that deletes
## your build by scattering it past the hills is not a toy, it is a cleanup tool.
##
## 1,800 N·s puts the game's 74.8 kg crate at 15.4 m/s a metre from a 6 m charge,
## which is a 24 m arc: right across the plaza, plainly violent, still findable.
const STRENGTH_MIN := 200.0
const STRENGTH_MAX := 8000.0
const STRENGTH_STEP := 200.0
const STRENGTH_DEFAULT := 1800.0

## ...and a ceiling on the SPEED any one body may be given, whatever it weighs.
## The impulse is mass-independent, which is right — a blast does not ask what
## it is pushing — but it means a 14 kg barrel at the epicentre would leave at
## 127 m/s and never be seen again. 28 m/s is an 80 m arc: the far end of the
## plaza, or the pond. It only ever engages on light props very close in, so the
## falloff a player learns the tool from is untouched.
const MAX_DELTA_V := 28.0

## Fraction of the impulse applied as SPIN rather than as a shove. Zero looks
## wrong: a real blast tumbles what it throws, and a crate that translates
## without rotating reads as a lift rather than an explosion.
##
## AND FOR A LONG TIME IT *WAS* ZERO, for every prop that was not part of a
## welded assembly. The spin share was applied at the piece's own position, which
## for a single body IS its centre of mass, so the lever arm was the zero vector
## and `tool_dynamite` measured **0.1 degrees** of rotation on a crate the blast
## had just thrown seventeen metres.
##
## Offsetting the application point along the blast direction does not fix it
## either — a force through the centre of mass is a force through the centre of
## mass whichever side of it you push from. What actually tumbles a crate is that
## the blast is stronger near the GROUND, where it reflects, than over the top of
## the box: the pressure centroid sits BELOW the centre of mass, and the crate
## goes end over end away from the charge. So the spin share is applied at
## `centre - up * half_height`, which is deterministic, needs no random numbers,
## produces no torque at all on something directly overhead (correct — that one
## is simply launched), and gives a 1 m crate a metre from a default charge about
## 16 rad/s of tumble.
## THE TWO CEILINGS A RAGDOLL NEEDS THAT A CRATE DOES NOT.
##
## `MAX_DELTA_V` (28 m/s) is tuned for a prop: one rigid body, one impulse, and
## a 24 m arc across the plaza. Handing the same figure to a ragdoll reads as a
## cannon rather than a blast - measured, a body a metre and a half from a
## default charge cleared forty metres and landed at the pond. 16 m/s throws it
## right off its feet, tumbling, and puts it down eight or ten metres away,
## which is what an explosion does to a person.
##
## `LIMB_DELTA_V` is the per-limb ceiling; see the comment where it is applied.
const RAGDOLL_DELTA_V := 16.0
const LIMB_DELTA_V := 22.0

const SPIN_SHARE := 0.35
## Impulse per kilogram of the lighter welded member, above which a weld inside
## the blast lets go — i.e. the metres per second of differential velocity the
## joint can take before it tears.
##
## 26 was tuned against the old 4,800 N·s charge and is unreachable now: it asked
## for 1,945 N·s across a weld between two of the game's crates, and the whole
## charge is 1,800. A weld that can never break is not a weld that "can break",
## which is what the brief asks for. At 6.0 the same pair lets go anywhere inside
## about half the radius and holds outside it, and a 13 kg bracket lets go right
## out to the edge — which is the "light bracket yes, pair of girders no"
## behaviour this constant was always meant to express.
const BREAK_IMPULSE := 6.0
## A charge is a body like any other and the blast throws it too — except it is
## about to be deleted, so it is skipped. Everything else within the radius,
## including OTHER charges, is fair game: chain detonation falls out for free
## because a charge caught in a blast is thrown, not triggered. (Sympathetic
## detonation would be a nice thing to add and is deliberately not here — a
## chain reaction the player did not ask for is a chain reaction they cannot
## undo.)

var radius := RADIUS_DEFAULT
var strength := STRENGTH_DEFAULT
var slot := 1

var _weld: WeldLink
var _bus: ToolBindings
var _armed := true
var _last_drive := 0.0
var _fired := false


# =====================================================================
#  construction
# =====================================================================
static func plant(charge: RigidBody3D, prop: RigidBody3D, host: Node,
		slot_key: int, r: float, j: float) -> DynamiteLink:
	if charge == null or not is_instance_valid(charge):
		return null
	var l := DynamiteLink.new()
	l.kind = KIND
	l.name = "dynamite_link"
	l.slot = clampi(slot_key, 1, ToolBindings.SLOTS)
	l.radius = clampf(r, RADIUS_MIN, RADIUS_MAX)
	l.strength = clampf(j, STRENGTH_MIN, STRENGTH_MAX)
	l.attach(charge, prop, host)
	return l


func _build() -> void:
	var c := body_a as RigidBody3D
	if c == null:
		break_now()
		return
	if body_b != null and is_instance_valid(body_b):
		_weld = WeldLink.weld(c, body_b as RigidBody3D, self)
	else:
		c.linear_velocity = Vector3.ZERO
		c.angular_velocity = Vector3.ZERO
		c.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		c.freeze = true
		c.set_meta("gripbeam_frozen", true)
	_bus = ToolBindings.bus(self)
	if _bus != null:
		_bus.bind(self)


func _unwind() -> void:
	if _bus != null and is_instance_valid(_bus):
		_bus.unbind(self)
	if _weld != null and is_instance_valid(_weld):
		_weld.break_now()
	if body_a != null and is_instance_valid(body_a) and not body_a.is_queued_for_deletion():
		body_a.queue_free()


# =====================================================================
#  the binding contract
# =====================================================================
func bind_key() -> int:
	return slot

func bind_kind() -> String:
	return "charge"

## EDGE-TRIGGERED, unlike every other actuator on the bus. The bus hands out a
## level every frame because that is the right protocol for a motor; a charge
## wants the moment the key went down, so it keeps the previous value. One line,
## where the alternative is an event protocol for everybody.
func set_drive(v: float) -> void:
	if v > 0.5 and _last_drive <= 0.5:
		detonate()
	_last_drive = v

func set_slot(s: int) -> void:
	slot = clampi(s, 1, ToolBindings.SLOTS)
	if _bus != null and is_instance_valid(_bus):
		_bus.slots_changed.emit()


func armed() -> bool:
	return _armed and not _fired


# =====================================================================
#  the bang
# =====================================================================
func detonate() -> void:
	if _fired or not is_inside_tree():
		return
	if body_a == null or not is_instance_valid(body_a):
		return
	_fired = true
	var centre: Vector3 = (body_a as Node3D).global_position
	explode(self, centre, radius, strength, body_a, _weld)
	# THE ORDER INSIDE explode() IS THE WHOLE DESIGN, and the charge must still
	# be alive to queue it. The weld cut queues `WeldLink`'s deferred rebuild;
	# the impulse pass goes behind it so the pieces are separate bodies when the
	# force arrives; and only then does the charge remove itself. Calling
	# `break_now()` here instead would `queue_free()` this node in the same frame
	# as the deferred call bound to it, which is a race nobody should have to
	# think about twice.
	if body_a != null and is_instance_valid(body_a):
		(body_a as Node3D).visible = false      # it is gone as far as the eye knows
	_consume.call_deferred()


## ONE BLAST, WHOEVER SET IT OFF.
##
## The explosive barrel (`scripts/entities/explosive_barrel.gd`) is a second
## thing in the game that explodes, and the brief is explicit that it must reuse
## this rather than grow an explosion of its own — two blast implementations
## means two falloff curves, two speed ceilings and two answers to "does it
## throw a ragdoll". So `detonate()` above is now simply this call plus the
## bookkeeping that belongs to a planted charge; everything a bang IS lives
## here, and every line of it came from `detonate()` unchanged.
##
##   `host`  a node in the tree the effects hang off (it may free itself after)
##   `skip`  a body the impulse pass must not push (the charge's own entity)
##   `spare` a weld the cut must not break (the weld holding the charge on)
static func explode(host: Node, centre: Vector3, r: float, j: float,
		skip: Node = null, spare: WeldLink = null) -> void:
	if host == null or not host.is_inside_tree():
		return
	ExplosionFx.blast(host, centre, r)
	# §7: "Dynamite: a low boom with a long tail", and "everything ducks slightly
	# under an explosion". `Sfx.boom()` is both halves at once — it plays on the
	# Blast bus, the one bus the duck does not touch, and pulls the Sfx bus down
	# on its way past. It is a POOLED voice rather than a child of anything here,
	# because `_consume()` frees the charge a frame later and a two-second boom
	# hung off it would be cut off after two frames.
	var sfx := host.get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.boom(centre, r)
	# The tool zap on top of the fireball, scaled up: the same spark burst every
	# other tool in the game fires, which is what ties a detonation to the rest
	# of the toolkit rather than making it a separate visual language.
	ToolZap.burst(host, centre, Vector3.UP, minf(r * 0.55, 3.2))
	# A BANG IS THE LOUDEST EVENT IN THIS GAME AND SOMEBODY SHOULD REACT TO IT.
	# Every explosion in the yard routes through this function - the tool, the
	# explosive barrel and a drone coming down - so one call here is every NPC
	# in earshot flinching and running, and nothing anywhere polls for blasts.
	# By node path, not by class, so this file gains no dependency on the NPC
	# wave (the same reason `ragdoll.gd` reaches `Sandbox` this way).
	var npcs := host.get_node_or_null("/root/Npcs")
	if npcs != null and npcs.has_method("loud"):
		npcs.call("loud", centre, maxf(r * 3.5, 20.0))
	_cut_welds_at(host.get_tree(), centre, r, j, spare)
	_shove.call_deferred(host.get_tree(), centre, r, j, skip)


## The charge is spent. Runs after the impulse pass, so the blast is not applying
## force through a body that has already been freed.
func _consume() -> void:
	break_now()


## Cut every weld whose midpoint is inside the blast and whose lighter end is
## light enough to be torn off. Collected first, broken second: `break_now()`
## mutates the graph these were read from.
func _cut_welds(centre: Vector3) -> void:
	_cut_welds_at(get_tree(), centre, radius, strength, _weld)


static func _cut_welds_at(tree: SceneTree, centre: Vector3, radius: float,
		strength: float, spare: WeldLink) -> void:
	var doomed: Array = []
	for c in ToolConstraint.all(tree):
		var w := c as WeldLink
		if w == null or w == spare or not w.ends_alive():
			continue
		var a := (w.body_a as Node3D).global_position
		var b := (w.body_b as Node3D).global_position
		var mid := (a + b) * 0.5
		var d := centre.distance_to(mid)
		if d >= radius:
			continue
		var j := strength * falloff(d, radius)
		var light: float = minf((w.body_a as RigidBody3D).mass,
				(w.body_b as RigidBody3D).mass)
		if j > BREAK_IMPULSE * maxf(light, 0.1):
			doomed.append(w)
	for w in doomed:
		(w as WeldLink).break_now()


## The impulse pass, deferred so the weld rebuild that `_cut_welds` queued has
## already run and the pieces are separate bodies by the time they are pushed.
static func _shove(tree: SceneTree, centre: Vector3, r: float, j0: float,
		skip: Node) -> void:
	if tree == null:
		return
	# member -> its own impulse, accumulated onto the body the solver simulates.
	var per_root := {}
	for n in tree.get_nodes_in_group("prop"):
		var b := n as RigidBody3D
		if b == null or not is_instance_valid(b) or b == skip:
			continue
		if b.is_queued_for_deletion():
			continue
		var p := b.global_position
		var d := centre.distance_to(p)
		if d >= r:
			continue
		var root := WeldLink.root_of(b)
		if root == null or root.freeze or root.is_queued_for_deletion():
			continue
		var dir := p - centre
		# A body sitting exactly on the charge has no direction to be thrown in;
		# up is the honest answer and is also what happens.
		dir = dir.normalized() if dir.length() > 0.05 else Vector3.UP
		var j: Vector3 = dir * (j0 * falloff(d, r))
		if not per_root.has(root):
			per_root[root] = []
		(per_root[root] as Array).append([j, p, b])
	for root in per_root.keys():
		var rb := root as RigidBody3D
		if rb == null or not is_instance_valid(rb):
			continue
		rb.sleeping = false
		# THE SPEED CEILING IS APPLIED TO THE WHOLE BODY'S SHARE, not per piece:
		# a five-crate assembly gets five impulses and it is their SUM that
		# decides how fast it leaves. Scaling them all by one factor keeps the
		# tumble the individual lever arms produce.
		var total := Vector3.ZERO
		for entry in per_root[root]:
			total += entry[0] as Vector3
		var scale := 1.0
		var dv := total.length() / maxf(rb.mass, 0.001)
		if dv > MAX_DELTA_V:
			scale = MAX_DELTA_V / dv
		for entry in per_root[root]:
			var j: Vector3 = (entry[0] as Vector3) * scale
			var at: Vector3 = entry[1]
			# Split: most of it through the centre of mass as a shove, the rest
			# at the piece's own position and BELOW it, where a ground-reflected
			# blast really pushes, so the thing goes end over end. See the note
			# on SPIN_SHARE for why the drop is what makes it turn at all.
			var arm := at - rb.global_position - Vector3.UP * _half_height(entry[2])
			rb.apply_central_impulse(j * (1.0 - SPIN_SHARE))
			rb.apply_impulse(j * SPIN_SHARE, arm)
	_shove_ragdolls(tree, centre, r, j0)
	_shove_player(tree, centre, r, j0)


## RAGDOLLS ARE THROWN TOO, and they are thrown LIMB BY LIMB.
##
## The pass above walks group `prop`, which a PhysicalBone3D is not in — so
## before ragdolls existed a charge under a body did nothing at all. NOTES.md
## left this as the ragdoll wave's decision and said the hook was one group
## check; this is that check, plus the two things that make it behave.
##
## Each limb gets its OWN impulse from its OWN distance, which is what makes a
## blast at the feet flip a body heels-over-head instead of sliding it. But the
## speed ceiling is applied to the RAGDOLL, not the limb: scale every limb's
## impulse by one factor derived from the whole rig's mass, or a 1.6 kg forearm
## takes `MAX_DELTA_V` on its own and the arm tries to leave without the body.
## Frozen (kinematic) limbs are skipped — a frozen limb is a held pose, and a
## blast that quietly unfreezes it would be a lie about the state.
static func _shove_ragdolls(tree: SceneTree, centre: Vector3, r: float, j0: float) -> void:
	var per_rag := {}
	for n in tree.get_nodes_in_group(Ragdoll.LIMB_GROUP):
		var b := n as PhysicalBone3D
		if b == null or not is_instance_valid(b) or b.is_queued_for_deletion():
			continue
		if b.has_meta("gripbeam_frozen") and bool(b.get_meta("gripbeam_frozen")):
			continue
		var rag := Ragdoll.of_limb(b)
		if rag == null:
			continue
		var p := b.global_position
		var d := centre.distance_to(p)
		if d >= r:
			continue
		var dir := p - centre
		dir = dir.normalized() if dir.length() > 0.05 else Vector3.UP
		if not per_rag.has(rag):
			per_rag[rag] = []
		(per_rag[rag] as Array).append([dir * (j0 * falloff(d, r)), b])
	for rag_key in per_rag.keys():
		var rag := rag_key as Ragdoll
		if rag == null or not is_instance_valid(rag):
			continue
		# AN NPC HAS TO BE KNOCKED DOWN BEFORE IT CAN BE THROWN. A living
		# civilian's eleven bodies are KINEMATIC (it is animated, see
		# scripts/npc/civilian.gd), and an impulse on a kinematic body does
		# nothing at all — so without this a charge under someone's feet was a
		# firework, exactly as it was for every ragdoll before this function
		# existed. Duck-typed, so this file gains no dependency on the NPC wave.
		if rag.has_method("npc_knocked"):
			rag.call("npc_knocked", centre, 0.0)
		rag.wake()
		var total := Vector3.ZERO
		var mass := 0.0
		for b in rag.limbs():
			mass += b.mass
		for entry in per_rag[rag]:
			total += entry[0] as Vector3
		var scale := 1.0
		var dv := total.length() / maxf(mass, 0.001)
		if dv > RAGDOLL_DELTA_V:
			scale = RAGDOLL_DELTA_V / dv
		for entry in per_rag[rag]:
			var limb := entry[1] as PhysicalBone3D
			var j: Vector3 = (entry[0] as Vector3) * scale
			# ...AND THEN AGAIN, PER LIMB. The rig-wide ceiling above is not
			# enough on its own: the falloff is computed from each limb's own
			# distance, so a forearm a metre from the charge collects an
			# impulse sized for the whole body and, at 1.65 kg, leaves at 260
			# m/s - four metres in one physics step. The joint cannot hold that
			# and the ragdoll visibly stretches for a few frames before it
			# snaps back (photographed once, and that is why this line exists).
			var limb_dv := j.length() / maxf(limb.mass, 0.001)
			if limb_dv > LIMB_DELTA_V:
				j *= LIMB_DELTA_V / limb_dv
			limb.apply_central_impulse(j)


## AND THE PLAYER IS THROWN TOO, which he never was before the weapons wave.
##
## The pass above walks group `prop` and the one before it walks ragdoll limbs;
## the player is a `CharacterBody3D` and is in neither, so a charge at your own
## feet was a firework — the same hole ragdolls had before `_shove_ragdolls()`
## was written, and closed the same way. He is reached through a GROUP and a
## DUCK-TYPED method, so this file gains no dependency on the player wave, and
## the impulse handed over is the identical `j0 * falloff(d, r)` a prop at that
## distance would get. What it MEANS is `PlayerImpact`'s business: it decides
## whether that is enough to put you on the floor, using the same momentum
## reading a thrown crate goes through.
static func _shove_player(tree: SceneTree, centre: Vector3, r: float,
		j0: float) -> void:
	for n in tree.get_nodes_in_group("blast_target"):
		var who := n as Node3D
		if who == null or not is_instance_valid(who):
			continue
		var p := who.global_position + Vector3.UP * 0.9   # the chest, not the feet
		var d := centre.distance_to(p)
		if d >= r:
			continue
		var dir := p - centre
		dir = dir.normalized() if dir.length() > 0.05 else Vector3.UP
		var hit := who.get_node_or_null("Impact")
		if hit != null and hit.has_method("hit_by_blast"):
			hit.call("hit_by_blast", dir * (j0 * falloff(d, r)))


## Zero at the edge, 1 at the centre, smooth in between, and — unlike an inverse
## square — finite at the origin.
static func falloff(d: float, r: float) -> float:
	if r <= 0.0:
		return 0.0
	var u := clampf(1.0 - d / r, 0.0, 1.0)
	return u * u


func _physics_process(_delta: float) -> void:
	if _fired:
		return
	if body_a == null or not is_instance_valid(body_a):
		break_now()
		return
	if body_b != null and not is_instance_valid(body_b):
		break_now()


## How far below a prop's centre the blast pushes, from its own sidecar. Clamped
## because the arm is a lever on a very large impulse and a 4 m girder should not
## get four times the tumble of a crate for being long.
static func _half_height(body: Variant) -> float:
	var n := body as Node
	if n == null or not is_instance_valid(n) or not n.has_meta("prop_meta"):
		return 0.30
	var pm: Variant = n.get_meta("prop_meta")
	if not (pm is Dictionary) or not (pm as Dictionary).has("size"):
		return 0.30
	var a: Array = (pm as Dictionary)["size"]
	return clampf(float(a[1]) * 0.5, 0.10, 0.80)
