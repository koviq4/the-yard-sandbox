extends RefCounted
class_name SandboxState

## THE SERIALISER: a live sandbox <-> a plain Dictionary, and back again.
##
## ONE serialiser, THREE callers, and that is the whole reason this file exists
## as its own class rather than as private methods of the save system:
##
##   * **save/load** writes the Dictionary to `user://saves/<slot>.json`;
##   * **cleanup** captures the whole world before it clears it, so the clear is
##     itself undoable;
##   * **undo of a removal** captures the one prop that is about to be deleted
##     plus everything that would die with it, in the same shape, so bringing a
##     removed crate back is the same code as loading a slot with one crate in
##     it.
##
## If those three had their own answers to "what is a prop's state", two of them
## would be wrong about the frozen flag within a wave.
##
## =====================================================================
##  WHAT IS SAVED, AND WHAT DELIBERATELY IS NOT
## =====================================================================
## Saved: every body in group `prop` (which by ToolEntity's design includes the
## wheels, thrusters, balloons, buttons and charges) with its id, transform,
## linear and angular velocity, frozen flag, 45-degree alignment latch, and any
## mass / material / colour the player overrode with the C menu; and every
## constraint in group `constraint` with the handful of fields its own factory
## needs to be rebuilt - which is exactly what NOTES.md promised a save wave
## would find waiting for it.
##
## NOT saved: the player's own position, the tool in their hands, the tool
## settings, and the transient state of the binding bus (which key is held down
## this instant). A slot is a description of the WORLD, not of the session; the
## number-key BINDINGS are saved, because those live on the actuators and are
## part of the contraption.
##
## =====================================================================
##  THE TWO ORDERING RULES, both of which cost a debugging session to find
## =====================================================================
## **1. WELDS FIRST, EVERYTHING ELSE AFTER.** A joint attaches to
## `WeldLink.root_of()`, i.e. to the body the solver actually simulates for a
## welded prop. Rebuild a hinge before the weld that decides who the root is and
## the hinge is attached to a body that is about to stop being simulated. So the
## restore sorts by `_ORDER` and welds go down first.
##
## **2. A SUB-LINK IS NOT A LINK.** A ThrusterLink makes its own WeldLink, a
## BalloonLink makes its own RopeLink, and a ButtonLink and a DynamiteLink each
## make a WeldLink - all of which are in group `constraint` and all of which
## would otherwise be saved a second time in their own right and rebuilt as
## duplicates on top of the ones their owner makes. They are recognised by
## having exactly the same pair of ends as an entity link, and skipped.

## 2 — added `rags`, the ragdolls. Bumped rather than made optional: a slot from
## version 1 has no way to say "there were no ragdolls in this yard" as opposed
## to "this build could not see them", and the reader refuses a version it does
## not know rather than half-restoring it (`Sandbox.load_slot`).
##
## 3 — added `env`: the time of day, the weather and the gravity preset. Bumped
## for the same reason 2 was, and with the same consequence, which is worth
## stating plainly: a version-2 slot on disk is now refused whole. The Yard the
## player saved WAS at noon on Earth (there was no way for it not to be), so
## nothing is lost that could not be restored by loading and re-saving, and a
## silently-half-read slot is the failure mode this format was versioned to
## avoid in the first place.
##
## `env` is written by `capture()` — the whole world — and NOT by
## `capture_removal()` or `capture_assembly()`, which are the undo stack's and
## the Duplicator's snapshots of a few props. That is the mechanism behind the
## rule `env_panel.gd`'s header states and `environment.gd` asserts: **Z never
## touches the environment**, because the entries Z replays do not contain one.
const VERSION := 3

## The kinds whose `body_a` is an entity the link OWNS and frees on the way out
## (see each link's `_unwind`). Everything about how those are captured,
## restored and cascaded follows from that one fact.
## The utility wave adds three more: a floodlight, an emitter and a camera are
## each a fitting the link spawned and frees, exactly like a thruster.
const ENTITY_KINDS := ["wheel", "thruster", "balloon", "button", "charge",
		"lamp", "emitter", "camera"]

## The kinds whose SECOND END IS NOT A PROP. `upright` holds one prop against
## the world's own vertical, so `body_b` is legitimately null and a saved entry
## with `b = -1` is complete rather than dangling. Kept separate from
## ENTITY_KINDS because that list means something else entirely (body_a is an
## entity the link owns and frees), and conflating the two would make an Upright
## cascade a removal the way a wheel does.
## ...and the utility wave adds three more one-ended devices for the same
## reason: a trail, a fire and a physical-properties override are all
## relationships between ONE prop and something that is not a prop (a ribbon of
## its own history, a fire, and the world's own gravity and friction).
const SINGLE_KINDS := ["upright", "trail", "fire", "physics"]

## =====================================================================
##  A WORLD ANCHOR IS A POINT, NOT A BODY ID
## =====================================================================
## `SINGLE_KINDS` above solves "this constraint has one end". The world-endpoint
## wave needs the OTHER shape: a constraint with two real ends, one of which is
## not a prop and therefore has no index into the `props` array.
##
## A `WorldAnchor` (see world_anchor.gd) is an invisible frozen `RigidBody3D`
## nailed to the point the player clicked. It is deliberately NOT in group
## `prop`, so `capture()` never writes one and `restore()` never spawns one as a
## body — which is right, because a save that carried anchors as props would put
## invisible massless crates in the yard and count them in every prop tally in
## the game.
##
## So an anchored end is written as the index `WORLD` in place of a prop index,
## plus THE WORLD POINT ITSELF in `aw` / `bw`. On restore the point is handed
## back to `WorldAnchor.make()` and the ordinary factory is called with the
## fresh anchor, so `make_link()` needed not one line of change: a rope tied to
## the plaza comes back tied to the same square metre of plaza whatever else
## moved, because a world coordinate is the one thing in a save file that cannot
## go stale.
##
## `rebase()` transforms `aw`/`bw` along with the hinge pivots and the ball
## socket anchors, which is what makes a Duplicator paste of a world-anchored
## contraption re-anchor at the pasted location instead of dragging every copy
## back to the original's floor.
const WORLD := -2

## Rebuild order. Lower goes first; see ordering rule 1.
const _ORDER := {
	"weld": 0, "nocollide": 1,
	"wheel": 2, "thruster": 2, "balloon": 2, "button": 2, "charge": 2,
	"rope": 3, "axis": 3, "ballsocket": 3,
	## The constraint wave. All five go in the same pass as the rope and the
	## hinge — they attach to whatever the solver simulates, so the welds
	## (order 0) and the tool entities (order 2) have to exist first.
	"elastic": 3, "slider": 3, "pulley": 3, "winch": 3, "upright": 3,
	## The utility wave. The three fittings go in the entity pass (they are
	## welded to props, so the welds must already exist); the three one-ended
	## devices go with the rest of the constraints.
	"lamp": 2, "emitter": 2, "camera": 2,
	"trail": 3, "fire": 3, "physics": 3,
}


## Is a link with no `body_b` a complete link?
static func _one_ended(k: String) -> bool:
	return ENTITY_KINDS.has(k) or SINGLE_KINDS.has(k)


# =====================================================================
#  capture
# =====================================================================
## The whole sandbox as a Dictionary. JSON-safe: no Objects anywhere.
static func capture(tree: SceneTree) -> Dictionary:
	var bodies: Array = []
	var index := {}
	for p in tree.get_nodes_in_group("prop"):
		var rb := p as RigidBody3D
		if rb == null or not is_instance_valid(rb) or rb.is_queued_for_deletion():
			continue
		index[rb] = bodies.size()
		bodies.append(capture_body(rb))
	var out := {
		"version": VERSION,
		"props": bodies,
		"links": capture_links(tree.get_nodes_in_group(ToolConstraint.GROUP), index),
		"rags": capture_ragdolls(tree),
	}
	# THE ENVIRONMENT RIDES WITH THE SCENE. A contraption built to be dropped
	# off the roof at dusk in the rain is a different thing from the same
	# contraption at noon, and a save that lost that lost half of what the
	# player set up. Three fields; see `YardEnv.capture()`.
	var env := YardEnv.of(tree)
	if env != null:
		out["env"] = env.capture()
	return out


## One prop, in the shape `spawn_body()` reads back.
static func capture_body(b: RigidBody3D) -> Dictionary:
	var d := {
		"id": SandboxProp.prop_id(b),
		"entity": SandboxProp.is_entity(b),
		# The session id, carried through a save file and through a removal
		# snapshot so the undo stack can still name this prop after it has been
		# destroyed and rebuilt. See SandboxProp.META_UID.
		"uid": SandboxProp.ensure_uid(b),
		"x": _pack_xform(b.global_transform),
	}
	# A frozen body's velocity fields hold whatever they held when it froze; a
	# save that restored those would launch the contraption on load.
	if not b.freeze:
		if b.linear_velocity.length_squared() > 1e-8:
			d["lv"] = _pack_v3(b.linear_velocity)
		if b.angular_velocity.length_squared() > 1e-8:
			d["av"] = _pack_v3(b.angular_velocity)
	if GripBeam.is_frozen(b):
		d["frozen"] = true
	if b.get_meta(GripBeam.ALIGNED_META, false):
		d["aligned"] = true
		# ...and, for a prop squared to another prop with Ctrl+E, the FRAME it
		# was squared in. Without it a girder aligned to a cart comes back
		# measured against the world, reads 19 degrees out, and loses its latch
		# on the first re-grab. Optional: a world snap writes nothing, and a
		# version-2 file that predates this simply has no field.
		if b.has_meta(GripBeam.ALIGN_REF_META):
			d["alignref"] = _pack_xform(
					Transform3D(GripBeam.align_ref_of(b), Vector3.ZERO))
	# Only what the player actually changed. A save file with a mass field on
	# every prop is a save file that silently pins the library's own numbers.
	if b.has_meta(SandboxProp.META_MASS):
		d["mass"] = SandboxProp.mass_of(b)
	if b.has_meta(SandboxProp.META_KIND):
		d["kind"] = SandboxProp.kind_of(b)
	if b.has_meta(SandboxProp.META_TINT):
		d["tint"] = SandboxProp.tint_of(b)
	return d


## The constraints among `links` whose two ends are both in `index`.
## `index` maps a body to its position in the props array; a link with an end
## that is not there (a prop that was excluded, a freed body) is dropped rather
## than saved with a dangling reference. `b` of -1 is legitimate and means "no
## second end" - a button or a charge stuck to the world itself.
static func capture_links(links: Array, index: Dictionary) -> Array:
	var pairs := _entity_pairs(links)
	var out: Array = []
	for c in links:
		var l := c as ToolConstraint
		if l == null or not is_instance_valid(l) or l.is_queued_for_deletion():
			continue
		if not _ORDER.has(l.kind):
			continue
		if _is_sub_link(l, pairs):
			continue
		if l.body_a == null or not is_instance_valid(l.body_a):
			continue
		var d := {"kind": l.kind, "uid": SandboxProp.ensure_uid(l), "b": -1}
		if WorldAnchor.is_anchor(l.body_a):
			d["a"] = WORLD
			d["aw"] = _pack_v3(WorldAnchor.point_of(l.body_a))
		elif index.has(l.body_a):
			d["a"] = int(index[l.body_a])
		else:
			continue
		if l.body_b != null and is_instance_valid(l.body_b):
			if WorldAnchor.is_anchor(l.body_b):
				d["b"] = WORLD
				d["bw"] = _pack_v3(WorldAnchor.point_of(l.body_b))
			elif index.has(l.body_b):
				d["b"] = int(index[l.body_b])
			else:
				continue
		elif not _one_ended(l.kind):
			continue                     # a two-ended constraint with one end
		_capture_fields(l, d)
		out.append(d)
	out.sort_custom(func(x, y): return int(_ORDER[x["kind"]]) < int(_ORDER[y["kind"]]))
	return out


## The few numbers each link's own factory cannot re-derive.
static func _capture_fields(l: ToolConstraint, d: Dictionary) -> void:
	match l.kind:
		"rope":
			var r := l as RopeLink
			d["la"] = _pack_v3(r.local_a)
			d["lb"] = _pack_v3(r.local_b)
			d["len"] = r.length
		"axis":
			var a := l as AxisLink
			# The pin's CURRENT world pose, not the one it was built at: the
			# assembly may have been driven half way across the yard since, and
			# every body is restored where it is now.
			d["pivot"] = _pack_v3(a.pin_position())
			d["axis"] = _pack_v3(a.world_axis())
		"ballsocket":
			d["anchor"] = _pack_v3((l as BallSocketLink).world_anchor())
		## ------------------------------------------------ the constraint wave
		"elastic":
			var el := l as ElasticLink
			d["la"] = _pack_v3(el.local_a)
			d["lb"] = _pack_v3(el.local_b)
			d["rest"] = el.rest
			d["k"] = el.stiffness
			d["zeta"] = el.damping
		"slider":
			var sl := l as SliderLink
			# THE CARRIAGE POINT, not the middle of the stroke, and that is not
			# a detail: `SliderLink.slide()` reads BOTH the rail anchor and the
			# riding point on prop B out of the one world point it is handed, so
			# the point written here has to be one that is really ON prop B.
			# Where the middle of the stroke was is recovered from `s` below.
			# Current pose rather than the creation pose, like the hinge's pivot
			# above: the machine may have been driven half way across the yard.
			d["anchor"] = _pack_v3(sl.carriage_point())
			d["axis"] = _pack_v3(sl.world_axis())
			d["travel"] = sl.travel
			d["friction"] = sl.friction
			# ...and WHERE ON THE STROKE the carriage is, which the factory
			# cannot re-derive: `slide()` puts s = 0 wherever the carriage is
			# when it is called, so a lift saved at the top of its travel would
			# come back believing the top was the middle.
			d["s"] = sl.travel_now()
		"pulley":
			var pl := l as PulleyLink
			d["la"] = _pack_v3(pl.local_a)
			d["lb"] = _pack_v3(pl.local_b)
			d["anchor"] = _pack_v3(pl.sheave)
			d["len"] = pl.length
		"winch":
			var wl := l as WinchLink
			d["la"] = _pack_v3(wl.local_a)
			d["lb"] = _pack_v3(wl.local_b)
			# The cable AS IT IS NOW, not as it was rigged: a winch saved with a
			# crate hauled up to the gantry must not hand it back on the floor.
			d["len"] = wl.length
			d["speed"] = wl.speed
			d["slot"] = wl.slot
			d["back"] = wl.slot_back
		"upright":
			var ul := l as UprightLink
			d["mount"] = _pack_v3(ul.mount_local)
			d["up"] = _pack_v3(ul.up_local)
			d["strength"] = ul.strength
			d["zeta"] = ul.damping
		"wheel":
			var w := l as WheelLink
			d["slot"] = w.slot
			d["back"] = w.slot_back
			d["torque"] = w.torque
			d["speed"] = w.top_speed
			d["flip"] = w.flip
		"thruster":
			var t := l as ThrusterLink
			d["slot"] = t.slot
			d["power"] = t.power
		"balloon":
			var b := l as BalloonLink
			d["slot"] = 0
			d["lift"] = b.lift_kg
			d["string"] = b.string_len
			d["hue"] = b.hue
			# Where the string is tied ON THE PROP, read off the live rope so it
			# survives the prop having moved since the balloon was tied on.
			var rope := b.rope()
			var live := rope != null and is_instance_valid(rope)
			d["anchor"] = _pack_v3(rope.point_b() if live else b._anchor)
			# ...AND THE STRING'S OWN LENGTH. A balloon builds its own rope from
			# "where the neck is now to where the anchor is now, plus 6 cm of
			# slack", which is right when you tie one on and wrong when you load
			# one: a balloon that has risen 6 cm since it was tied would come
			# back on a rope 6 cm longer and settle 6 cm higher, every load.
			# Measured at exactly that: 1.4640 m saved, 1.5280 m rebuilt.
			if live:
				d["rope_len"] = rope.length
		"button":
			d["slot"] = (l as ButtonLink).slot
		"charge":
			var c := l as DynamiteLink
			d["slot"] = c.slot
			d["radius"] = c.radius
			d["strength"] = c.strength
		## ------------------------------------------------- the utility wave
		"lamp":
			var lp := l as LampLink
			d["energy"] = lp.energy
			d["spread"] = lp.spread
			d["tilt"] = lp.tilt
			d["reach"] = lp.reach
			# WHETHER IT IS SWITCHED ON, and not whether it is CASTING. Those
			# are different states (see lamp_link.gd): a lamp demoted by the
			# pool is still on, and a save that wrote `casting()` would come
			# back with the lamps the player switched on quietly off.
			d["on"] = lp.on
		"emitter":
			var em := l as EmitterLink
			d["rate"] = em.rate
			d["plume"] = em.plume
			d["fx"] = em.effect
			d["on"] = em.on
		"trail":
			var tr := l as TrailLink
			# The anchor in the prop's own frame, so a trail on a spinner arm
			# comes back on the same arm and not at the hub. The recorded PATH
			# is deliberately not saved: it is where the prop has been, and a
			# loaded scene has not been anywhere yet.
			d["anchor"] = _pack_v3(tr.anchor_local)
			d["len"] = tr.length
			d["w"] = tr.width
			d["hue"] = tr.hue
		"fire":
			var fl := l as FireLink
			d["time"] = fl.burn_time
			d["spread"] = fl.spread
			# HOW LONG IT HAS ALREADY BURNT. A save taken twelve seconds into a
			# twelve-second fire that came back with a fresh clock would be a
			# save file that relights the yard every time it is loaded.
			d["elapsed"] = fl.elapsed
		"camera":
			var cl := l as CameraLink
			d["fov"] = cl.fov
			# WHICH CAMERA THE CORNER WAS SHOWING. There is one feed in the
			# game, so this is at most one `true` in the whole file, and a
			# scene saved while you were watching the far end of the yard comes
			# back watching it.
			d["watch"] = cl.watching()
		"physics":
			var ph := l as PhysicsLink
			d["mount"] = _pack_v3(ph.mount_local)
			d["g"] = ph.gravity
			d["mu"] = ph.friction
			d["e"] = ph.bounce


## (body_a, body_b) of every entity link, as a set of unordered pairs. See
## ordering rule 2 in the header.
static func _entity_pairs(links: Array) -> Dictionary:
	var out := {}
	for c in links:
		var l := c as ToolConstraint
		if l == null or not is_instance_valid(l) or not ENTITY_KINDS.has(l.kind):
			continue
		if l.body_a == null or l.body_b == null:
			continue
		out[_pair_key(l.body_a, l.body_b)] = true
	return out


static func _is_sub_link(l: ToolConstraint, pairs: Dictionary) -> bool:
	if l.kind != "weld" and l.kind != "rope":
		return false
	if l.body_a == null or l.body_b == null:
		return false
	return pairs.has(_pair_key(l.body_a, l.body_b))


static func _pair_key(a: Node, b: Node) -> String:
	var ia := a.get_instance_id()
	var ib := b.get_instance_id()
	return "%d|%d" % [mini(ia, ib), maxi(ia, ib)]


# =====================================================================
#  the removal snapshot  (undo of a Remover click / a context-menu remove)
# =====================================================================
## Everything that dies when `prop` is removed, captured so it can come back:
## the prop itself, every tool entity that would go with it, and every
## constraint that touches any of them - INCLUDING the ones whose other end
## survives, which are recorded against the LIVE node rather than against an
## index into the snapshot.
##
## This is the only place a state Dictionary holds an Object. It is never
## written to disk; it lives on the undo stack until it is used or dropped.
static func capture_removal(prop: RigidBody3D) -> Dictionary:
	var doomed := dying_with(prop)
	var index := {}
	var bodies: Array = []
	for b in doomed:
		index[b] = bodies.size()
		bodies.append(capture_body(b))
	# Anything at the far end of a constraint that is NOT dying goes in as a
	# live reference, so the rebuilt rope reconnects to the crate it was tied to
	# rather than to a copy of it.
	var links: Array = []
	var seen := {}
	var pairs := _entity_pairs(ToolConstraint.all(prop.get_tree()))
	for b in doomed:
		for c in ToolConstraint.for_body(b):
			var l := c as ToolConstraint
			if l == null or seen.has(l) or not _ORDER.has(l.kind) or _is_sub_link(l, pairs):
				continue
			seen[l] = true
			for e in [l.body_a, l.body_b]:
				if e != null and is_instance_valid(e) and not index.has(e):
					index[e] = bodies.size()
					bodies.append({"live": e})
			if l.body_a == null:
				continue
			var d := {"kind": l.kind, "uid": SandboxProp.ensure_uid(l), "b": -1}
			# An anchored end is a POINT and survives the removal on its own
			# terms — the anchor itself is freed with the link (see
			# `ToolConstraint.break_now`), and Z rebuilds a fresh one there.
			if WorldAnchor.is_anchor(l.body_a):
				d["a"] = WORLD
				d["aw"] = _pack_v3(WorldAnchor.point_of(l.body_a))
			elif index.has(l.body_a):
				d["a"] = int(index[l.body_a])
			else:
				continue
			if WorldAnchor.is_anchor(l.body_b):
				d["b"] = WORLD
				d["bw"] = _pack_v3(WorldAnchor.point_of(l.body_b))
			elif l.body_b != null and index.has(l.body_b):
				d["b"] = int(index[l.body_b])
			elif not _one_ended(l.kind):
				continue
			_capture_fields(l, d)
			links.append(d)
	links.sort_custom(func(x, y): return int(_ORDER[x["kind"]]) < int(_ORDER[y["kind"]]))
	return {"version": VERSION, "props": bodies, "links": links}


## The transitive closure of "removing this also removes that". A tool entity is
## owned by its link and freed by it (`_unwind` in wheel/thruster/balloon/
## button/dynamite link), so taking the crate takes the wheels bolted to it.
static func dying_with(prop: RigidBody3D) -> Array:
	var out: Array = []
	if prop == null or not is_instance_valid(prop) or not prop.is_inside_tree():
		return out
	var seen := {prop: true}
	var queue: Array = [prop]
	while not queue.is_empty():
		var cur: RigidBody3D = queue.pop_back()
		out.append(cur)
		for c in ToolConstraint.for_body(cur):
			var l := c as ToolConstraint
			if l == null or not ENTITY_KINDS.has(l.kind):
				continue
			var ent := l.body_a as RigidBody3D
			if ent != null and is_instance_valid(ent) and not seen.has(ent):
				seen[ent] = true
				queue.append(ent)
	return out


# =====================================================================
#  ragdolls
# =====================================================================
## A RAGDOLL IS NOT A PROP, AND THAT IS WHY IT WAS INVISIBLE HERE.
##
## It is not a `RigidBody3D` and it is deliberately not in group `prop` (every
## `for p in group prop` in the game would need a null check), so `capture()`
## walked straight past one and a slot saved with three ragdolls in the yard
## came back with none. They get their own array rather than being forced into
## `props`, because almost nothing about them is shaped like a prop: there is no
## prop id, no single transform that means anything, and eleven bodies where a
## prop has one.
##
## **THE POSE IS THE POINT.** §9's interaction bar is "pose and freeze a ragdoll
## limb by limb", and a save that restored a ragdoll's ROOT transform would put
## a bind-pose mannequin back where a carefully posed body used to be — which is
## worse than not saving it at all, because it looks like it worked. So every
## limb's own world transform, its two velocities and its frozen flag are
## carried, and a rig that was hanging by one pinned wrist comes back hanging by
## that wrist.
static func capture_ragdolls(tree: SceneTree) -> Array:
	var out: Array = []
	for r in tree.get_nodes_in_group("ragdoll"):
		var rag := r as Ragdoll
		if rag == null or not is_instance_valid(rag) or rag.is_queued_for_deletion():
			continue
		out.append(capture_ragdoll(rag))
	return out


static func capture_ragdoll(rag: Ragdoll) -> Dictionary:
	var limbs: Array = []
	for name in rag.limb_names():
		var pb := rag.limb(String(name))
		if pb == null or not is_instance_valid(pb):
			continue
		var e := {"b": String(name), "x": _pack_xform(pb.global_transform)}
		# A frozen limb is KINEMATIC, and a kinematic body's velocity fields hold
		# whatever they held when it was pinned. Restoring those would fling the
		# rig off its own frozen wrist on the first frame after the thaw — the
		# same trap `capture_body()` avoids for a frozen prop, one body type
		# along.
		# ...AND NEITHER DOES A SLEEPING ONE, for the same reason one frame along:
		# Godot does not zero the velocity fields when it PARKS a body either
		# (NOTES.md records the same trap costing `settle()` a false negative),
		# so a heap that has provably stopped still reports whatever it happened
		# to hold on its last simulated frame. Saving those makes "was this body
		# moving when the slot was written" unanswerable, and a restored corpse
		# that is woken to bleed the difference off creeps several centimetres
		# where the original sat still.
		if not GripBeam.is_frozen(pb) and not bool(PhysicsServer3D.body_get_state(
				pb.get_rid(), PhysicsServer3D.BODY_STATE_SLEEPING)):
			if pb.linear_velocity.length_squared() > 1e-8:
				e["lv"] = _pack_v3(pb.linear_velocity)
			if pb.angular_velocity.length_squared() > 1e-8:
				e["av"] = _pack_v3(pb.angular_velocity)
		elif GripBeam.is_frozen(pb):
			e["frozen"] = true
		limbs.append(e)
	var d := {
		"outfit": rag.outfit,
		"uid": SandboxProp.ensure_uid(rag),
		"x": _pack_xform(rag.global_transform),
		"limbs": limbs,
	}
	# THE FACE, and only when it is not the deadpan the mesh is modelled in.
	# `Ragdoll.face_state()` leaves out every channel sitting at zero, so a yard
	# full of ordinary ragdolls writes no face keys at all and a slot from
	# before this wave reads back as a face at rest — which is exactly what it
	# held. Four floats, optional, no version bump: same argument as `npc`.
	if rag.has_method("face_state"):
		var f: Dictionary = rag.call("face_state")
		if not f.is_empty():
			d["face"] = f
	# AN NPC IS A RAGDOLL THAT IS ALSO SOMETHING ELSE, and the something else is
	# four numbers. `Civilian` (scripts/npc/) is a subclass of `Ragdoll`, which
	# is what makes cleanup, undo, the Grip Beam and the eleven-limb pose above
	# work on it with no code at all; all it adds here is its own health, state
	# and wander home. Recognised by DUCK TYPING rather than by class so this
	# file gains no dependency on the NPC wave, and OPTIONAL rather than a
	# version bump: a v2 slot has no `npc` key and reads back as a plain
	# ragdoll, which is exactly what it held.
	if rag.has_method("npc_capture"):
		d["npc"] = rag.call("npc_capture")
	return d


## Put one ragdoll back, in its pose, with its frozen limbs still frozen.
##
## THE ORDER HERE IS THE WHOLE FUNCTION, and each step is load-bearing:
##
##  1. `Ragdoll.spawn()` builds the rig and starts simulation. It arrives in the
##     BIND pose — standing to attention — wherever the root transform puts it.
##  2. Every limb is then teleported to its saved world transform. The node's
##     `global_transform` is set AND the same transform is pushed through
##     `PhysicsServer3D.body_set_state()`: a `PhysicalBone3D` that is already
##     simulating is driven BY the server, so assigning the node alone is
##     overwritten on the next step and the rig snaps back to the bind pose.
##  3. The velocities go on after the transforms, because moving a body through
##     the server does not preserve them.
##  4. **THE FREEZES GO ON LAST**, for the same reason the props' do: a limb put
##     into `BODY_MODE_KINEMATIC` before it has been moved is a limb the server
##     will not move.
static func spawn_ragdoll(host: Node, d: Dictionary) -> Ragdoll:
	var root_xf := _unpack_xform(d.get("x", []))
	var parent := _prop_root(host)
	var rag: Ragdoll = null
	var npc: Dictionary = d.get("npc", {})
	if npc.is_empty():
		rag = Ragdoll.spawn(root_xf, String(d.get("outfit", "")), parent)
	else:
		# See `capture_ragdoll()`. `force` because a slot must come back whole:
		# the population cap is a budget on what a player can pile up, not a
		# reason to lose someone who was already in the yard.
		# ...AND AS THE RIGHT KIND OF PERSON. There is more than one now (the
		# faction wave adds the two crews' brawlers and throwers), so the class
		# to build comes out of the record through `Civilian.restore()`'s
		# registry rather than being named here. `force` is implied by it: a
		# slot must come back whole, and the population cap is a budget on what
		# a player can pile up rather than a reason to lose somebody who was
		# already in the yard.
		rag = Civilian.restore(npc, root_xf, String(d.get("outfit", "")), parent)
	if rag == null:
		return null
	SandboxProp.claim_uid(rag, int(d.get("uid", 0)))
	# ...AND THE STATE GOES ON BEFORE THE LIMBS, not after. A civilian that was
	# WALKING has eleven KINEMATIC bodies, and a kinematic body is driven by its
	# bone — so the teleport below would be overwritten on the next step and a
	# body saved lying in the grass would stand up. `npc_restore_begin()` hands
	# the bodies back to the solver first when the slot says it was down.
	if not npc.is_empty() and rag.has_method("npc_restore_begin"):
		rag.call("npc_restore_begin", npc)
	var limbs: Array = d.get("limbs", [])
	for e in limbs:
		var le: Dictionary = e
		var pb := rag.limb(String(le.get("b", "")))
		if pb == null or not is_instance_valid(pb):
			continue
		var xf := _unpack_xform(le.get("x", []))
		pb.global_transform = xf
		var rid := pb.get_rid()
		PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
		PhysicsServer3D.body_set_state(rid,
				PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, _unpack_v3(le.get("lv", [])))
		PhysicsServer3D.body_set_state(rid,
				PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, _unpack_v3(le.get("av", [])))
	for e in limbs:
		var le2: Dictionary = e
		if not bool(le2.get("frozen", false)):
			continue
		var pb2 := rag.limb(String(le2.get("b", "")))
		if pb2 != null and is_instance_valid(pb2):
			Ragdoll.set_limb_frozen(pb2, true)
	# The whole record goes through, not just the `npc` blob: an NPC that was
	# lying down has its simulation STARTED in there rather than up in
	# `npc_restore_begin`, so that every joint is baked at the pose the slot
	# holds — and starting it clears the velocities this function just wrote,
	# so it needs them again. See `Civilian.npc_restore_end`.
	if not npc.is_empty() and rag.has_method("npc_restore_end"):
		rag.call("npc_restore_end", npc, d)
	# THE FACE LAST, and it can go anywhere: a morph weight is a property of the
	# MeshInstance3D and nothing in the physics rebuild above touches it. After
	# `npc_restore_end` rather than before only because that call can re-enter
	# the rig, and a reader expects the last line of a restore to be the last
	# thing that happens.
	if d.has("face") and rag.has_method("set_face_state"):
		rag.call("set_face_state", d["face"] as Dictionary)
	return rag


# =====================================================================
#  one assembly, lifted out of the world  (the Duplicator)
# =====================================================================
## EVERY PROP CONNECTED TO THIS ONE BY ANY CONSTRAINT, transitively — the
## connected component of the whole constraint graph, not just the weld graph.
##
## `WeldLink.group_of()` already walks the WELD component and is what the weld
## system itself uses; this is deliberately wider, because "duplicate this
## contraption" means the machine, and a machine is welds AND ropes AND hinges
## AND ball sockets AND no-collides AND the wheels, thrusters, balloons, buttons
## and charges bolted to it. A cart whose four wheels were left behind is not a
## copy of a cart.
static func assembly_of(prop: RigidBody3D) -> Array:
	var out: Array = []
	if prop == null or not is_instance_valid(prop) or not prop.is_inside_tree():
		return out
	var seen := {prop: true}
	var queue: Array = [prop]
	while not queue.is_empty():
		var cur: RigidBody3D = queue.pop_back()
		out.append(cur)
		for c in ToolConstraint.for_body(cur):
			var l := c as ToolConstraint
			if l == null or not _ORDER.has(l.kind):
				continue
			for e in [l.body_a, l.body_b]:
				var rb := e as RigidBody3D
				if rb != null and is_instance_valid(rb) and rb.is_in_group("prop") \
						and not seen.has(rb):
					seen[rb] = true
					queue.append(rb)
	return out


## The whole assembly as a Dictionary that `restore()` can rebuild, with every
## transform expressed RELATIVE to the assembly's own footprint anchor: the
## centre of its bounding box in X and Z, and the very bottom of it in Y. Paste
## it at a point on the ground and it stands on that point.
##
## THREE THINGS ARE DELIBERATELY STRIPPED, and each of them would be a bug:
##   * the session ids — a copy that claimed the original's `sandbox_uid` would
##     make `by_uid()` ambiguous, and one undo entry would reach for the wrong
##     crate. The copies take fresh ids the first time anybody asks;
##   * the velocities — duplicating a cart that is doing 4 m/s should not fire a
##     second cart across the plaza. A copy is placed, not launched;
##   * nothing else. The frozen flag, the 45-degree alignment latch, the
##     colour/material/mass overrides and every link's own settings and
##     number-key bindings all come along, which is what makes the copy a
##     working machine rather than a model of one.
static func capture_assembly(prop: RigidBody3D) -> Dictionary:
	var bodies := assembly_of(prop)
	if bodies.is_empty():
		return {}
	var index := {}
	var props: Array = []
	for b in bodies:
		index[b] = props.size()
		var d := capture_body(b as RigidBody3D)
		d.erase("uid")
		d.erase("lv")
		d.erase("av")
		props.append(d)
	var links := capture_links(ToolConstraint.all(prop.get_tree()), index)
	for l in links:
		(l as Dictionary).erase("uid")
	var anchor := Transform3D(Basis.IDENTITY, footprint_anchor(bodies))
	var data := {"version": VERSION, "props": props, "links": links}
	return rebase(data, anchor.affine_inverse())


## Where a captured assembly is measured from: bounding-box centre in X and Z,
## the lowest point of any of its colliders in Y. Read off the COLLISION shapes
## rather than the meshes, because that is what will actually rest on the
## ground, and the two differ by the margin a wheel's tread has on its rim.
static func footprint_anchor(bodies: Array) -> Vector3:
	var box := collider_bounds(bodies)
	var c := box.get_center()
	return Vector3(c.x, box.position.y, c.z)


## The world AABB of every collider in `bodies`. Shapes the weld system merged
## onto a group root are SKIPPED — they are copies of a member's own shapes and
## that member is in the list in its own right, so counting them would be
## counting the same box twice (harmless for an AABB, but it would also count
## the shapes of a member that is NOT in this assembly, which is not).
static func collider_bounds(bodies: Array) -> AABB:
	var box := AABB()
	var first := true
	for b in bodies:
		var rb := b as RigidBody3D
		if rb == null or not is_instance_valid(rb):
			continue
		for ch in rb.get_children():
			var cs := ch as CollisionShape3D
			if cs == null or cs.shape == null or cs.disabled:
				continue
			if String(cs.name).begins_with(WeldLink.PREFIX):
				continue
			var half := _shape_half_extent(cs.shape)
			var xf := rb.global_transform * cs.transform
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					for sz in [-1.0, 1.0]:
						var p: Vector3 = xf * Vector3(half.x * sx, half.y * sy, half.z * sz)
						if first:
							box = AABB(p, Vector3.ZERO)
							first = false
						else:
							box = box.expand(p)
	return box


static func _shape_half_extent(sh: Shape3D) -> Vector3:
	if sh is BoxShape3D:
		return (sh as BoxShape3D).size * 0.5
	if sh is SphereShape3D:
		return Vector3.ONE * (sh as SphereShape3D).radius
	if sh is CylinderShape3D:
		var c := sh as CylinderShape3D
		return Vector3(c.radius, c.height * 0.5, c.radius)
	if sh is CapsuleShape3D:
		var k := sh as CapsuleShape3D
		return Vector3(k.radius, k.height * 0.5, k.radius)
	if sh is ConvexPolygonShape3D:
		var h := Vector3.ZERO
		for p in (sh as ConvexPolygonShape3D).points:
			h = Vector3(maxf(h.x, absf(p.x)), maxf(h.y, absf(p.y)), maxf(h.z, absf(p.z)))
		return h
	return Vector3.ONE * 0.25


## MOVE A WHOLE CAPTURED WORLD BY ONE RIGID TRANSFORM. Used twice by the
## Duplicator: once with the inverse of the anchor to make a capture relative,
## and once with the paste pose to put it back down somewhere else.
##
## THE PROP TRANSFORMS ARE NOT THE ONLY THING IN WORLD SPACE, and that is the
## trap. A hinge's pivot and axis, a ball socket's anchor and a balloon's tie
## point are all captured as WORLD coordinates (see `_capture_fields`), so a
## copy whose bodies moved and whose pivots did not would rebuild every hinge
## back at the original's location and tear itself apart on the first frame.
## A rope's `la`/`lb` are LOCAL to their two bodies and are correctly left
## alone. Returns a deep copy; the input is untouched.
static func rebase(data: Dictionary, t: Transform3D) -> Dictionary:
	var out: Dictionary = data.duplicate(true)
	for e in out.get("props", []):
		var d: Dictionary = e
		if d.has("x"):
			d["x"] = _pack_xform(t * _unpack_xform(d["x"]))
	for e in out.get("links", []):
		var d: Dictionary = e
		# `aw`/`bw` are world anchors and move with the assembly for the same
		# reason a hinge pivot does: a copy whose bodies moved and whose anchor
		# did not would be tethered back to the original's patch of floor.
		for key in ["pivot", "anchor", "aw", "bw"]:
			if d.has(key):
				d[key] = _pack_v3(t * _unpack_v3(d[key]))
		if d.has("axis"):
			d["axis"] = _pack_v3((t.basis * _unpack_v3(d["axis"])).normalized())
	return out


# =====================================================================
#  restore
# =====================================================================
## Rebuild everything in `data` into the running tree. Returns
## {"bodies": [RigidBody3D], "links": [ToolConstraint]} - the bodies in the same
## order as `data.props`, so a caller can pair them up.
##
## Nothing here is deferred and nothing waits a frame: the whole world comes
## back inside one call, which is what makes "load a slot" a single event rather
## than a contraption assembling itself over the next few frames in front of the
## player.
static func restore(host: Node, data: Dictionary) -> Dictionary:
	var bodies: Array = []
	var props: Array = data.get("props", [])
	for e in props:
		var d: Dictionary = e
		if d.has("live"):
			var live: Variant = d["live"]
			bodies.append(live if live != null and is_instance_valid(live) else null)
		else:
			bodies.append(spawn_body(host, d))

	var links: Array = []
	for e in data.get("links", []):
		var d: Dictionary = e
		var ia := int(d.get("a", -1))
		var ib := int(d.get("b", -1))
		# THE ANCHORS ARE MADE HERE AND NOT IN `make_link()`, so that every
		# factory below goes on receiving two ordinary `RigidBody3D`s. See the
		# note on `WORLD` at the top of this file.
		var a: RigidBody3D = WorldAnchor.make(_unpack_v3(d.get("aw", [])), host) \
				if ia == WORLD else _at(bodies, ia)
		var b: RigidBody3D = WorldAnchor.make(_unpack_v3(d.get("bw", [])), host) \
				if ib == WORLD else _at(bodies, ib)
		var ok := a != null and (b != null or _one_ended(String(d.get("kind", ""))))
		var l := make_link(host, d, a, b) if ok else null
		if l != null:
			SandboxProp.claim_uid(l, int(d.get("uid", 0)))
			links.append(l)
		else:
			# A link that was refused (or never attempted) must not leave the
			# anchors it would have owned standing in the yard.
			WorldAnchor.release(a)
			WorldAnchor.release(b)

	# THE FREEZE GOES ON LAST, and it has to. A weld freezes its non-root
	# members itself (weld_link.gd), and `WeldLink._restore()` asks
	# `GripBeam.is_frozen()` whether a member the group is giving up should stay
	# frozen - so the flag has to be on the body before any later rebuild, while
	# the visible freeze (the flash and the sheen, hard rule 6) must come after
	# the welds have finished moving masses around. Setting the meta during
	# spawn and doing the freeze itself here is what makes both true.
	for i in props.size():
		var d: Dictionary = props[i]
		if d.has("live") or not bool(d.get("frozen", false)):
			continue
		var body: RigidBody3D = bodies[i]
		if body != null and is_instance_valid(body):
			GripBeam.set_frozen(host.get_tree(), body, true)

	# THE ENVIRONMENT, if this snapshot is a whole world and not an undo entry.
	# `capture_removal()` and `capture_assembly()` never write the key, so an
	# undo and a Duplicator paste cannot move the sun — see the note on VERSION.
	if data.has("env"):
		var env := YardEnv.of(host.get_tree())
		if env != null:
			env.restore(data["env"] as Dictionary)

	# The ragdolls last of all. They touch nothing else in the world — no
	# constraint can name one — so where they go in the order is free, and after
	# the props is where a reader expects them.
	var rags: Array = []
	for e in data.get("rags", []):
		var rag := spawn_ragdoll(host, e as Dictionary)
		if rag != null:
			rags.append(rag)
	return {"bodies": bodies, "links": links, "rags": rags}


static func _at(bodies: Array, i: int) -> RigidBody3D:
	if i < 0 or i >= bodies.size():
		return null
	var b: Variant = bodies[i]
	return b as RigidBody3D if b != null and is_instance_valid(b) else null


## One prop or tool entity, back where it was, wearing what it wore.
static func spawn_body(host: Node, d: Dictionary) -> RigidBody3D:
	var id := String(d.get("id", ""))
	if id == "":
		return null
	var xform := _unpack_xform(d.get("x", []))
	var body: RigidBody3D = null
	if bool(d.get("entity", false)):
		var parent: Node = _prop_root(host)
		body = ToolEntity.spawn(id, xform, parent)
		# A RESTORED ENTITY ARRIVES AS A BODY WITH NO BEHAVIOUR, because
		# `ToolEntity.spawn()` is the loader the TOOLS use and knows nothing
		# about a `logic` node. `SandboxEntity.adopt()` is id-gated (`ent_*`
		# only) and idempotent, so a wheel, a thruster and a drone pass straight
		# through it — the drone is repaired by `Npcs.adopt_all()`, which is the
		# same fix one wave along.
		#
		# It used to be left to `EntityInteract`, which adopts an entity the
		# first time somebody LOOKS at one. That is enough for a lamp and not
		# enough for anything else: measured in `freeplay_session_b`, a slot
		# saved with four entities came back with FOUR PROPS AND ZERO ENTITIES —
		# `SandboxEntity.all()` found none of them, a loaded explosive barrel had
		# no impact detector and so could not be set off by anything, and a
		# pasted copy of one had the same hole (a paste goes through this
		# function too, and fires none of the signals `Npcs` listens on).
		SandboxEntity.adopt(body)
	else:
		if not Props.has_prop(id):
			push_error("SandboxState: save names a prop that is not in the library: %s" % id)
			return null
		body = Props.spawn(id, xform)
	if body == null:
		return null
	SandboxProp.claim_uid(body, int(d.get("uid", 0)))
	if d.has("kind"):
		SandboxProp.set_kind(body, String(d["kind"]))
	if d.has("tint"):
		SandboxProp.set_tint(body, String(d["tint"]))
	if d.has("mass"):
		SandboxProp.set_mass(body, float(d["mass"]))
	if d.has("lv"):
		body.linear_velocity = _unpack_v3(d["lv"])
	if d.has("av"):
		body.angular_velocity = _unpack_v3(d["av"])
	if bool(d.get("aligned", false)):
		body.set_meta(GripBeam.ALIGNED_META, true)
		if d.has("alignref"):
			body.set_meta(GripBeam.ALIGN_REF_META,
					_unpack_xform(d["alignref"]).basis)
	if bool(d.get("frozen", false)):
		# The flag now, the freeze itself at the end of restore() - see there.
		body.set_meta("gripbeam_frozen", true)
	return body


static func _prop_root(host: Node) -> Node:
	var scene := host.get_tree().current_scene
	if scene == null:
		return host
	var r := scene.get_node_or_null("PropRoot")
	return r if r != null else scene


## Rebuild one constraint through the SAME factory the tool calls. Nothing here
## reaches inside a link to set a field the factory does not take - if a save
## can produce a link the tools cannot, the two have already drifted.
static func make_link(host: Node, d: Dictionary, a: RigidBody3D,
		b: RigidBody3D) -> ToolConstraint:
	match String(d.get("kind", "")):
		"weld":
			return WeldLink.weld(a, b, host)
		"nocollide":
			return NoCollideLink.pair(a, b, host)
		"rope":
			# `tie()` derives the length from the two click points plus slack,
			# which is right when a player makes a rope and wrong when a save
			# restores one: a rope saved while TAUT has ends further apart than
			# its own length, and a negative slack would be clamped to zero and
			# hand back a rope a few centimetres longer every time the slot was
			# loaded. So the length is written back exactly as it was saved.
			var r := RopeLink.tie(a, a.global_transform * _unpack_v3(d.get("la", [])),
					b, b.global_transform * _unpack_v3(d.get("lb", [])), 0.0, host)
			if r != null:
				r.length = maxf(float(d.get("len", r.length)), 0.05)
			return r
		"axis":
			return AxisLink.hinge(a, b, _unpack_v3(d.get("pivot", [])),
					_unpack_v3(d.get("axis", [])), host)
		"ballsocket":
			return BallSocketLink.socket(a, b, _unpack_v3(d.get("anchor", [])), host)
		## ------------------------------------------------ the constraint wave
		"elastic":
			# Same trap as the rope's `len`: `stretch()` takes the rest length
			# from the gap between the two click points, which is right when a
			# player makes one and wrong when a save restores one — an elastic
			# saved while STRETCHED would come back longer every load.
			var el := ElasticLink.stretch(
					a, a.global_transform * _unpack_v3(d.get("la", [])),
					b, b.global_transform * _unpack_v3(d.get("lb", [])),
					float(d.get("k", ElasticLink.STIFF_DEFAULT)),
					float(d.get("zeta", ElasticLink.DAMP_DEFAULT)), host)
			if el != null:
				el.rest = maxf(float(d.get("rest", el.rest)), 0.05)
			return el
		"slider":
			# `slide()` reads the carriage point out of the anchor it is given,
			# so the anchor written above is where the CARRIAGE was, not the
			# middle of the stroke. Put the middle back afterwards.
			var sl := SliderLink.slide(a, b, _unpack_v3(d.get("anchor", [])),
					_unpack_v3(d.get("axis", [])), host,
					float(d.get("travel", SliderLink.TRAVEL_DEFAULT)),
					float(d.get("friction", SliderLink.FRICTION_DEFAULT)))
			if sl != null and d.has("s"):
				sl.anchor_local -= sl.axis_local * float(d["s"])
			return sl
		"pulley":
			var pl := PulleyLink.rig(
					a, a.global_transform * _unpack_v3(d.get("la", [])),
					b, b.global_transform * _unpack_v3(d.get("lb", [])),
					_unpack_v3(d.get("anchor", [])), 0.0, host)
			if pl != null:
				pl.length = maxf(float(d.get("len", pl.length)), 0.10)
			return pl
		"winch":
			var wl := WinchLink.reel(
					a, a.global_transform * _unpack_v3(d.get("la", [])),
					b, b.global_transform * _unpack_v3(d.get("lb", [])), 0.0, host,
					float(d.get("speed", WinchLink.SPEED_DEFAULT)),
					int(d.get("slot", 1)), int(d.get("back", 2)))
			if wl != null:
				wl.length = clampf(float(d.get("len", wl.length)),
						WinchLink.LEN_MIN, WinchLink.LEN_MAX)
			return wl
		"upright":
			var ul := UprightLink.fit(a,
					a.global_transform * _unpack_v3(d.get("mount", [])), host,
					float(d.get("strength", UprightLink.STRENGTH_DEFAULT)),
					float(d.get("zeta", UprightLink.DAMP_DEFAULT)))
			if ul != null and d.has("up"):
				# The axis it was holding, not the one that happens to be
				# nearest up now: a prop saved lying on its side must come back
				# holding the same face up and stand itself back up.
				ul.up_local = _unpack_v3(d["up"]).normalized()
				ul._recache()
			return ul
		"wheel":
			return WheelLink.bolt(a, b, host, int(d.get("slot", 1)),
					float(d.get("torque", WheelLink.TORQUE_DEFAULT)),
					float(d.get("speed", WheelLink.SPEED_DEFAULT)),
					bool(d.get("flip", false)), int(d.get("back", 0)))
		"thruster":
			return ThrusterLink.mount(a, b, host, int(d.get("slot", 1)),
					float(d.get("power", ThrusterLink.POWER_DEFAULT)))
		"balloon":
			var bl := BalloonLink.tether(a, b, _unpack_v3(d.get("anchor", [])), host,
					float(d.get("lift", BalloonLink.LIFT_DEFAULT)),
					float(d.get("string", BalloonLink.STRING_DEFAULT)),
					int(d.get("hue", 0)))
			# See the note in _capture_fields: the string it rebuilds for itself
			# is as long as the gap happens to be right now, not as long as the
			# one that was saved.
			if bl != null and d.has("rope_len"):
				var r2 := bl.rope()
				if r2 != null and is_instance_valid(r2):
					r2.length = maxf(float(d["rope_len"]), 0.05)
			return bl
		"button":
			return ButtonLink.fit(a, b, host, int(d.get("slot", 1)))
		"charge":
			return DynamiteLink.plant(a, b, host, int(d.get("slot", 1)),
					float(d.get("radius", DynamiteLink.RADIUS_DEFAULT)),
					float(d.get("strength", DynamiteLink.STRENGTH_DEFAULT)))
		## ------------------------------------------------- the utility wave
		"lamp":
			return LampLink.fit(a, b, host,
					float(d.get("energy", LampLink.ENERGY_DEFAULT)),
					float(d.get("spread", LampLink.SPREAD_DEFAULT)),
					float(d.get("tilt", LampLink.TILT_DEFAULT)),
					float(d.get("reach", LampLink.RANGE_DEFAULT)),
					bool(d.get("on", true)))
		"trail":
			return TrailLink.fit(a,
					a.global_transform * _unpack_v3(d.get("anchor", [])), host,
					float(d.get("len", TrailLink.LENGTH_DEFAULT)),
					float(d.get("w", TrailLink.WIDTH_DEFAULT)),
					int(d.get("hue", 0)))
		"fire":
			var fl2 := FireLink.light(a, host,
					float(d.get("time", FireLink.TIME_DEFAULT)),
					float(d.get("spread", FireLink.SPREAD_DEFAULT)))
			if fl2 != null:
				fl2.elapsed = maxf(float(d.get("elapsed", 0.0)), 0.0)
			return fl2
		"camera":
			return CameraLink.fit(a, b, host,
					float(d.get("fov", CameraLink.FOV_DEFAULT)),
					bool(d.get("watch", false)))
		"physics":
			return PhysicsLink.fit(a,
					a.global_transform * _unpack_v3(d.get("mount", [])), host,
					float(d.get("g", PhysicsLink.G_DEFAULT)),
					float(d.get("mu", PhysicsLink.MU_DEFAULT)),
					float(d.get("e", -1.0)))
		"emitter":
			return EmitterLink.fit(a, b, host,
					float(d.get("rate", EmitterLink.RATE_DEFAULT)),
					float(d.get("plume", EmitterLink.PLUME_DEFAULT)),
					int(d.get("fx", EmitterFx.SMOKE)),
					bool(d.get("on", true)))
	return null


# =====================================================================
#  reading a capture WITHOUT rebuilding it
# =====================================================================
## Where one captured prop entry sits. The Dupes tab draws a saved contraption
## twice before anything is spawned - as the ghost that follows the crosshair
## and as the tile picture - and both need the pose of every part out of a
## Dictionary that may have come off the disk in a different process, where
## there is no node to ask. Public because a reader that unpacked the "x" field
## itself would be a second opinion about the format's own layout.
static func xform_of(prop_entry: Dictionary) -> Transform3D:
	return _unpack_xform(prop_entry.get("x", []))


# =====================================================================
#  packing
# =====================================================================
static func _pack_v3(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


static func _unpack_v3(a: Variant) -> Vector3:
	if a is Array and (a as Array).size() == 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


static func _pack_xform(t: Transform3D) -> Array:
	return [t.basis.x.x, t.basis.x.y, t.basis.x.z,
			t.basis.y.x, t.basis.y.y, t.basis.y.z,
			t.basis.z.x, t.basis.z.y, t.basis.z.z,
			t.origin.x, t.origin.y, t.origin.z]


static func _unpack_xform(a: Variant) -> Transform3D:
	if a is Array and (a as Array).size() == 12:
		return Transform3D(
				Basis(Vector3(float(a[0]), float(a[1]), float(a[2])),
						Vector3(float(a[3]), float(a[4]), float(a[5])),
						Vector3(float(a[6]), float(a[7]), float(a[8]))),
				Vector3(float(a[9]), float(a[10]), float(a[11])))
	return Transform3D.IDENTITY
