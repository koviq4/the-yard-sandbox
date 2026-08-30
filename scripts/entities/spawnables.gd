extends Node

## Autoload `Spawnables` — the one place the ragdoll and the four entities put
## themselves into the Q menu.
##
## `SpawnCatalog`'s header specifies the integration in three lines and promises
## that "nothing in scripts/ui/ needs to be edited"; this is where those lines
## are called from. It exists as an autoload for one reason: `SpawnCatalog.add()`
## has to be called by SOMETHING at boot, and the two obvious candidates were
## both wrong — `scripts/world/main.gd` belongs to the spawn-menu wave and was
## being edited in parallel, and a `_static_init()` on `Ragdoll` only runs when
## something already references `Ragdoll`, which before the menu opens is
## nothing at all.
##
## It registers and then does nothing for the rest of the session. If a later
## wave adds NPCs, one more line goes here.
##
## HANDOFF: this makes the RAGDOLLS and ENTITIES tabs non-empty, which is the
## point — and `tests/scenarios/spawn_menu_props.gd` currently checks that all
## four non-prop tabs contain nothing clickable. That check was correct when it
## was written and is now describing the state the menu was built to leave
## behind. See the `## Handoff` note in NOTES.md.

func _ready() -> void:
	Ragdoll.register()
	SandboxEntity.register()
	WeaponTool.register()
	print("[Spawnables] ragdolls x%d, entities x%d, weapons x%d"
			% [SpawnCatalog.count("ragdolls"), SpawnCatalog.count("entities"),
			SpawnCatalog.count("weapons")])
