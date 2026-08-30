extends RefCounted
class_name SpawnCatalog

## THE REGISTRY THE SPAWN MENU'S NON-PROP TABS READ.
##
## The props tab needs nothing: it reads `Props.list_props()` live, so it can
## never drift from the library. The other four tabs — Ragdolls, Entities, NPCs
## and Saves — have nothing behind them yet, because the waves that own those
## things have not run. This file is the seam between those waves and the menu,
## and it is deliberately three functions wide:
##
##     func _ready() -> void:
##         SpawnCatalog.add("npcs", "npc_civilian", "Wandering Civilian",
##                 func(xform: Transform3D) -> Node3D:
##                     return Civilian.spawn(xform),
##                 preload("res://assets/npc/civilian.glb"))
##
## That is the entire integration. The menu picks the entry up the next time it
## is opened: it renders a thumbnail from `mesh` the same way a prop tile does,
## it shows `display_name`, and clicking it calls `spawn` with the transform the
## ghost preview is sitting at. Nothing in scripts/ui/ needs to be edited, and
## nothing here knows what a ragdoll is.
##
## UNTIL A WAVE CALLS add(), THE TAB IS HONESTLY EMPTY. The menu draws a
## placeholder that says so and names this file. Faking entries that spawn
## nothing would be worse than an empty tab — a player who clicks "Radio" and
## gets silence learns that the menu lies.
##
## STATIC, NOT AN AUTOLOAD, on purpose: adding an autoload means editing
## project.godot, which two agents working in parallel would both rewrite.
## Static state on a class_name script is process-global in exactly the same way
## and costs nobody a merge.
##
## `group` is the optional sub-heading a tab groups its entries under, the way
## the props tab groups by family ("Utility", "Hostile", ...). Leave it "" and
## the entries land in one ungrouped run.

## The tabs the menu shows besides Props, in the order §8 lists them.
##
## WEAPONS IS THE ONE §8 DOES NOT NAME, and it is here because the genre it
## names does: Garry's Mod's spawn menu has a Weapons tab, and until this wave
## the drone was the only thing in this world that could hurt anything, so three
## ragdoll outfits, a civilian with a full limp/get-up damage model and an
## explosive barrel had no reason to exist. It sits after NPCs and before Saves.
const TABS := ["ragdolls", "entities", "npcs", "weapons", "saves"]

## What the menu tells the player each empty tab is waiting for. Kept here so
## the wave that fills a tab in deletes one line and everything agrees — and the
## ragdoll and entity lines are gone because those two waves have landed:
## `Spawnables` registers the humanoid in its three §3 outfits and all four
## entities at boot, so neither tab reaches the empty state any more. A tab with
## no line left is a tab nobody is promising anything about, which is the
## correct thing to say about a tab that is full.
const PROMISE := {
	"saves": "Named save slots for the whole scene.",
}

static var _entries: Dictionary = {}      ## tab -> Array[Dictionary]


## Register one spawnable thing. `spawn` is called as `spawn(xform)` and must
## return the Node3D it made (or null if it could not). `mesh` is optional and
## only used for the tile thumbnail and the ghost preview; pass null and the
## menu draws a neutral placeholder tile instead of pretending to know the shape.
## `ghost` is whether the menu should draw the §3 spawn ghost at the crosshair
## for this entry. TRUE for everything that appears IN the world, which is
## everything the first four tabs hold. FALSE for the Weapons tab, whose tiles
## do not put an object on the ground at all — they put a tool in your hands —
## and where a translucent box hanging in mid-air would be a straight lie about
## what the click is going to do (hard rule 6 cuts both ways: a state that is
## not there must not be drawn either).
static func add(tab: String, id: String, display_name: String, spawn: Callable,
		mesh: Mesh = null, group: String = "", ghost: bool = true) -> void:
	if not TABS.has(tab):
		push_error("SpawnCatalog.add: unknown tab '%s' (want one of %s)" % [tab, TABS])
		return
	if not spawn.is_valid():
		push_error("SpawnCatalog.add: '%s' has no spawn callable" % id)
		return
	var list: Array = _entries.get(tab, [])
	for e in list:
		if String(e["id"]) == id:
			push_warning("SpawnCatalog.add: '%s' already registered in '%s'" % [id, tab])
			return
	list.append({
		"tab": tab, "id": id, "name": display_name,
		"spawn": spawn, "mesh": mesh, "group": group, "ghost": ghost,
	})
	_entries[tab] = list


## Everything registered under `tab`, in registration order.
static func entries(tab: String) -> Array:
	return (_entries.get(tab, []) as Array).duplicate()


static func count(tab: String) -> int:
	return (_entries.get(tab, []) as Array).size()


## Only for tests that need a clean slate.
static func clear(tab: String = "") -> void:
	if tab == "":
		_entries.clear()
	else:
		_entries.erase(tab)
