extends Node

## Autoload `Npcs` — the NPCs tab, the population cap, and the two questions
## every NPC in this game asks ("where is the player", "is there room for me").
##
## It is the NPC wave's answer to `Spawnables`, and it exists for the same two
## reasons that file gives: `SpawnCatalog.add()` has to be CALLED by something
## at boot, and a `_static_init()` on `Civilian` only runs once something has
## already referenced `Civilian`, which before the menu opens is nothing.
##
## WHY THE CAP LIVES HERE AND NOT IN THE TWO NPC FILES. ART_DIRECTION §9 budgets
## a weak laptop with 150 physics props, and an NPC is not a prop: a civilian is
## eleven jointed bodies AND a capsule AND a walk cycle AND a state machine that
## runs every frame, and a drone is a body that flies itself. The honest ceiling
## is small and it has to be ONE number that both of them and the Q menu agree
## on, or the menu will happily let a player spawn forty of something the frame
## budget cannot carry. `room_for()` is the gate; every spawn path goes through
## it except a save/load or an undo, which must restore exactly what was in the
## slot (see `Civilian.create`'s `force`).

## Measured against §9's budget on this machine — see the perf numbers in
## NOTES.md. Eight civilians is 88 jointed bodies before a single crate is
## spawned, which is already over half of §7's 150-body figure.
const MAX_CIVILIANS := 8
const MAX_DRONES := 4
## ...and the two crews. A fighter costs what a civilian costs (it IS a
## civilian, plus a bounded look and, for a thrower, one spring), so the cap is
## the same shape: `tests/scenarios/npc_factions.gd` measures a real 4-a-side
## battle with drones over it and reports the frame time it found.
const MAX_FIGHTERS := 8

const GROUP := "npc"


func _ready() -> void:
	Civilian.register()
	Fighter.register()
	Drone.register()
	# HOW A SAVE SLOT KNOWS WHICH KIND OF PERSON TO REBUILD. `Civilian.restore()`
	# is a registry rather than a `match`, because a base class cannot name its
	# own subclass in GDScript (`Fighter extends Civilian`). This file already
	# references both, which is exactly why it is the one that registers.
	Civilian.register_kind("fighter",
			func(npc: Dictionary, xf: Transform3D, outfit: String,
					parent: Node) -> Civilian:
				var f := Fighter.make(xf,
						String(npc.get("faction", Faction.RED)),
						String(npc.get("role", Fighter.BRAWLER)), parent, true)
				return f)
	# A LOADED OR UNDONE DRONE HAS NO BRAIN UNTIL SOMEBODY GIVES IT ONE.
	# A drone is a `ToolEntity` body in group `prop`, which is what makes undo,
	# cleanup, save/load, the Grip Beam and the C menu work on it with no code
	# at all — but those paths rebuild it through `ToolEntity.spawn()`, which
	# knows nothing about behaviour. `SandboxEntity.adopt()` solves the same
	# problem for a lamp by waiting until the player looks at it; a drone that
	# waits to be looked at is a drone lying on the plaza, so it is adopted the
	# moment the world changes. Two signals, no polling.
	var sandbox := get_node_or_null("/root/Sandbox")
	if sandbox != null:
		if sandbox.has_signal("loaded"):
			sandbox.loaded.connect(func(_slot: String, _n: int) -> void: adopt_all())
		if sandbox.has_signal("undone"):
			sandbox.undone.connect(func(_text: String) -> void: adopt_all())
	print("[Npcs] npcs x%d  factions x%d" % [SpawnCatalog.count("npcs"),
			Faction.ids().size()])


## Give every drone in the yard its brain back. Idempotent — `Drone.adopt()`
## leaves one that already has a `logic` child alone.
func adopt_all() -> int:
	var n := 0
	for b in get_tree().get_nodes_in_group("prop"):
		var rb := b as RigidBody3D
		if rb == null or not is_instance_valid(rb):
			continue
		if String(rb.get_meta("entity_id", "")) != Drone.ENTITY_ID:
			continue
		if Drone.adopt(rb) != null:
			n += 1
	return n


# =====================================================================
#  the cap
# =====================================================================
func count(group: String) -> int:
	return get_tree().get_nodes_in_group(group).size()


func cap(group: String) -> int:
	match group:
		Civilian.CIVILIAN_GROUP: return MAX_CIVILIANS
		Fighter.FIGHTER_GROUP: return MAX_FIGHTERS
		Drone.DRONE_GROUP: return MAX_DRONES
	return 0


## True if one more of `group` fits. Says so in a toast when it does not,
## because a Q-menu tile that silently does nothing is a menu that lies.
func room_for(group: String) -> bool:
	var limit := cap(group)
	if limit <= 0:
		return true
	if count(group) < limit:
		return true
	var sandbox := get_node_or_null("/root/Sandbox")
	if sandbox != null and sandbox.has_method("toast"):
		sandbox.call("toast", "npc limit reached  (%d)" % limit, true)
	return false


# =====================================================================
#  the player
# =====================================================================
## THE ONE PLACE ANY NPC ASKS WHERE THE PLAYER IS. Cached by instance id, so a
## civilian's per-frame "is anybody near me" is a dictionary read rather than a
## tree walk. The player is not in a group and `scripts/player/player.gd`
## belongs to the camera wave, so this resolves by node rather than by adding
## one there.
var _player: CharacterBody3D


func player(tree: SceneTree) -> CharacterBody3D:
	if _player != null and is_instance_valid(_player) and _player.is_inside_tree():
		return _player
	_player = null
	var scene := tree.current_scene
	if scene == null:
		return null
	var direct := scene.get_node_or_null("Player")
	if direct is CharacterBody3D:
		_player = direct as CharacterBody3D
		return _player
	for n in scene.find_children("*", "CharacterBody3D", true, false):
		# A civilian's own mover is a CharacterBody3D too; the player is the one
		# that is not inside an NPC.
		if Ragdoll.of_limb(n) != null or (n as Node).get_parent() is Civilian:
			continue
		_player = n as CharacterBody3D
		return _player
	return null


# =====================================================================
#  loud events
# =====================================================================
## Something went bang. Everything that can hear it reacts; nothing polls for
## explosions. Called from `DynamiteLink.explode()`, which is the one place
## every blast in this game goes through (the tool, the barrel and a drone
## coming down all route into it).
func loud(at: Vector3, radius: float = 26.0) -> int:
	return Civilian.alarm(get_tree(), at, radius)
