extends RefCounted
class_name Faction

## WHO IS ON WHOSE SIDE — the whole faction model, in one file.
##
## Before this wave the Yard had two NPCs and they ignored each other: you could
## spawn eight civilians and a drone and nothing happened, because the civilian
## only ever looked at the player and the drone only ever looked at the player.
## A faction is the one piece of state that turns a crowd into a fight, and it is
## deliberately tiny — an id on a node, a table of who hates whom, and one ray.
##
##     Faction.of(node)                 -> "civil" / "red_crew" / ...
##     Faction.set_on(node, id)         -> stamps it (a meta, so it saves)
##     Faction.hostile(a, b)            -> bool, and it is SYMMETRIC
##     Faction.enemies(tree, id)        -> every live body of a hostile faction
##     Faction.can_see(from, to, ...)   -> one ray, respecting the world
##
## WHY A META AND NOT A FIELD. A civilian is a `Ragdoll` and a drone is a
## `RigidBody3D` with a brain hung off it; they have no common base class and
## never will (that is the design `civilian.gd` and `drone.gd` both argue for at
## length). `set_meta` works on both, is what `npc_kind` already uses, and comes
## back out of a save slot for free on the drone's side because `ToolEntity`
## carries metas. The two NPC files keep a typed `faction` field as well and
## write it through here, so nothing reads the meta in a hot loop.
##
## WHY HOSTILITY IS SYMMETRIC AND STORED ONE WAY. A table where A hates B but B
## does not hate A is a table somebody will get half-right, and the failure mode
## is an NPC that gets shot in the back for ever without turning round. So each
## faction lists who it is against and `hostile()` reads the pair BOTH ways —
## which means the machines' single "against: everybody" line is also what makes
## everybody against the machines.
##
## §2 HARD RULE 6: A FACTION IS A STATE, SO IT HAS TO BE VISIBLE. Every faction
## carries a §3 colour and the two crews carry a whole outfit in it. A crew's
## shirt and trousers are an INSTANCE MATERIAL OVERRIDE on the same skinned
## humanoid every ragdoll in this game wears — the exact mechanism
## `Ragdoll._apply_outfit()` already uses for §3's three workwear tones, which
## §3 sanctions in as many words ("A recoloured prop uses a material instance
## override"). No new mesh, no new .glb, and a yard of Red Crew owns two
## Materials rather than two per man.
##
## The two crews are the §3 PLASTIC hues (`#c94f3d` and `#3d6ec9`) because they
## are the only pair in the palette that is genuinely saturated and genuinely
## opposite — the workwear tones are all muted and three of them are within
## twenty degrees of hue of each other, which is exactly the "row of identical
## blue figures" problem `Ragdoll.preview_mesh()`'s header records. Neutral
## staff keep the muted workwear, so the saturated pair reads as "picked a side"
## against a background of people who did not.

# ------------------------------------------------------------------- the ids --
const NEUTRAL := "civil"
const RED := "red_crew"
const BLUE := "blue_crew"
const MACHINE := "machine"

## The whole model. `against` is read both ways — see the header.
##
##   name    what the menu and the HUD call it
##   hex     §3 colour, for anything that has to draw the faction
##   shirt / pants / boots
##           the outfit a HUMANOID of this faction wears, as an instance
##           override. Absent means "wear the §3 workwear you were spawned in",
##           which is what keeps the neutral civilian exactly as it was.
##   against who this faction fights
const DEFS := {
	NEUTRAL: {
		"name": "Yard Staff",
		"hex": "#5c6e4a",
		"against": [MACHINE],
	},
	RED: {
		"name": "Red Crew",
		"hex": "#c94f3d",
		"shirt": "#c94f3d", "pants": "#6e4a52", "boots": "#4a4c52",
		"against": [BLUE, MACHINE],
	},
	BLUE: {
		"name": "Blue Crew",
		"hex": "#3d6ec9",
		"shirt": "#3d6ec9", "pants": "#3d5a80", "boots": "#4a4c52",
		"against": [RED, MACHINE],
	},
	MACHINE: {
		"name": "Sentry Net",
		"hex": "#d9b83a",
		"against": [NEUTRAL, RED, BLUE],
	},
}

## The two that FIGHT each other on the ground, in menu order. The Q menu and
## `tests/scenarios/npc_factions.gd` both walk this rather than typing the pair
## out, so adding a third crew is one entry in `DEFS` and one id here.
const CREWS := [RED, BLUE]

const META := "npc_faction"


# =====================================================================
#  the table
# =====================================================================
static func def(id: String) -> Dictionary:
	return DEFS.get(id, DEFS[NEUTRAL])


static func ids() -> Array:
	return DEFS.keys()


static func display_name(id: String) -> String:
	return String(def(id).get("name", id))


static func colour(id: String) -> Color:
	return Color(String(def(id).get("hex", "#e8eaed")))


static func is_faction(id: String) -> bool:
	return DEFS.has(id)


## SYMMETRIC, AND READ BOTH WAYS. See the header.
static func hostile(a: String, b: String) -> bool:
	if a == "" or b == "" or a == b:
		return false
	if not DEFS.has(a) or not DEFS.has(b):
		return false
	return (def(a)["against"] as Array).has(b) or (def(b)["against"] as Array).has(a)


# =====================================================================
#  stamping a node
# =====================================================================
static func set_on(n: Node, id: String) -> void:
	if n == null or not is_instance_valid(n):
		return
	n.set_meta(META, id if DEFS.has(id) else NEUTRAL)


## The faction of anything at all — an NPC, a ragdoll limb, the player, a crate.
## Walks up from a limb to the rig that owns it and from a drone's brain to its
## body, because a ray comes back holding whichever collider it hit.
##
## ANYTHING WITH NO FACTION IS NEUTRAL, not "no side": the player, a stray
## ragdoll and a crate all read `civil`, which is what makes the machines
## hostile to the player without a line of code about the player anywhere.
static func of(n: Node) -> String:
	if n == null or not is_instance_valid(n):
		return ""
	var here := n
	for _i in 4:
		if here == null or not is_instance_valid(here):
			break
		if here.has_meta(META):
			return String(here.get_meta(META))
		var rag := Ragdoll.of_limb(here)
		if rag != null and rag != here and rag.has_meta(META):
			return String(rag.get_meta(META))
		here = here.get_parent()
	return NEUTRAL


## The NODE that carries the faction — the rig, not the forearm; the drone's
## body, not its brain. This is what a target list holds and what an attacker
## hits, so it has to be the same object from both directions.
static func owner_of(n: Node) -> Node:
	if n == null or not is_instance_valid(n):
		return null
	var rag := Ragdoll.of_limb(n)
	if rag != null:
		return rag
	var here := n
	for _i in 4:
		if here == null or not is_instance_valid(here):
			break
		if here.has_meta(META):
			return here
		here = here.get_parent()
	return n


# =====================================================================
#  who is there to fight
# =====================================================================
## Every live NPC hostile to `mine`, plus the player when the player's own
## faction is hostile to it. Sweeps group `npc` and nothing else, so the cost is
## the population and not the yard.
##
## `Npcs.GROUP` is repeated as a bare string on purpose: `Npcs` calls
## `Civilian.register()`, `Civilian` reaches this file, and a `Npcs.` here would
## close the compile-time reference cycle `civilian.gd`'s header records the
## Multi-Tool wave paying for once.
static func enemies(tree: SceneTree, mine: String, include_player: bool = true) -> Array:
	var out: Array = []
	if tree == null:
		return out
	for n in tree.get_nodes_in_group("npc"):
		if not is_instance_valid(n):
			continue
		if not hostile(mine, of(n)):
			continue
		if not is_live(n):
			continue
		out.append(n)
	if include_player and hostile(mine, NEUTRAL):
		var p := player_of(tree)
		if p != null:
			out.append(p)
	return out


## The player, without this file knowing what a player is. `Npcs` already caches
## the answer for exactly this reason; reached by node path for the reason above.
static func player_of(tree: SceneTree) -> Node3D:
	if tree == null:
		return null
	var h := tree.root.get_node_or_null("Npcs")
	if h == null:
		return null
	return h.call("player", tree) as Node3D


## IS THIS WORTH SHOOTING AT? A civilian on the floor and a drone falling out of
## the sky are both still in group `npc`, and an NPC that keeps hammering a body
## that has already lost is the single most common way a crowd fight stops being
## funny and starts being grim. Both NPC families answer `is_alive()`; a
## civilian additionally answers `is_limp()`, and a limp one is out of the fight
## whether or not it is dead.
static func is_live(n: Node) -> bool:
	if n == null or not is_instance_valid(n):
		return false
	if n.has_method("is_limp") and bool(n.call("is_limp")):
		return false
	if n.has_method("is_alive"):
		return bool(n.call("is_alive"))
	var brain := n.get_node_or_null("logic")
	if brain != null and brain.has_method("is_alive"):
		return bool(brain.call("is_alive"))
	return true


## Where you aim at somebody: the middle of the chest for a person, the middle
## of the body for anything else. Read off the thing itself rather than from a
## table, so it is right for a drone hovering at 4 m and for a man on a ramp.
static func mark_of(n: Node) -> Vector3:
	if n == null or not is_instance_valid(n):
		return Vector3.INF
	var rag := n as Ragdoll
	if rag != null:
		var chest := rag.limb("torso")
		if chest != null and is_instance_valid(chest):
			return chest.global_position
		return rag.centre()
	var n3 := n as Node3D
	if n3 == null:
		return Vector3.INF
	if n3 is CharacterBody3D:
		return n3.global_position + Vector3.UP * 1.15
	return n3.global_position


# =====================================================================
#  seeing
# =====================================================================
## ONE RAY, AND THE WORLD IS ALLOWED TO WIN.
##
## `drone.gd` already had this shape for the player and its header has the
## argument: anything that is not the target standing between us is COVER, which
## is what makes hiding behind a crate a real move rather than a hopeful one.
## Generalised here so that every NPC in the game asks the question the same way
## and nobody grows a second, laxer copy.
##
## `exclude` is the looker's own colliders — without them every NPC reports a
## wall at zero metres, because the first thing its own eye ray hits is its own
## chest. The TARGET is not excluded: it has to be what the ray lands on, or a
## dev wall behind it would read as clear line of sight.
static func can_see(space: PhysicsDirectSpaceState3D, from: Vector3, target: Node,
		exclude: Array[RID], max_dist: float = 1e9) -> bool:
	if space == null or target == null or not is_instance_valid(target):
		return false
	var to := mark_of(target)
	if to == Vector3.INF:
		return false
	if from.distance_to(to) > max_dist:
		return false
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = exclude
	q.collide_with_areas = false
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return true
	var what := hit.get("collider") as Node
	if what == null:
		return false
	# The ray may land on a forearm, on a drone's hull or on the target itself;
	# all three are the target. Anything else between us is cover.
	return owner_of(what) == target or what == target


## Every RID a ragdoll occupies — the eleven limbs. A looker passes its own so
## its eye ray does not stop inside its own ribs.
static func rids_of(n: Node) -> Array[RID]:
	var out: Array[RID] = []
	if n == null or not is_instance_valid(n):
		return out
	var rag := n as Ragdoll
	if rag != null:
		for b in rag.limbs():
			if is_instance_valid(b):
				out.append(b.get_rid())
		return out
	var pb := n as PhysicsBody3D
	if pb != null:
		out.append(pb.get_rid())
	return out
