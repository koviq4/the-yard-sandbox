extends Node3D

## Root scene. Loads exactly four things: the Atmosphere rig (which owns the sun
## and the WorldEnvironment), the Yard, the player, and the spawn menu. Props are
## spawned at runtime through the `Props` autoload and land under PropRoot.
##
## THE `DEBUG_SCATTER` BLOCK THAT USED TO LIVE HERE IS GONE. It laid ten props
## out on the plaza at start and dropped a random one on `G`, and it existed for
## exactly one reason: the Grip Beam and the Multi-Tool had to be hand-testable
## before there was any way to put a prop in the world. `scenes/spawn_menu.tscn`
## is that way now - hold Q, pick a prop, click - so the scaffolding is deleted
## rather than left switched off. It also took `shadow_contact.gd`'s last failure
## with it: that scenario samples a 7x5 lattice of "open ground" around the plaza
## origin for shadow acne, and three of the scattered props were standing inside
## the lattice casting perfectly correct shadows onto it.
##
## The menu is instanced HERE rather than inside scenes/player.tscn on purpose.
## It is not a viewmodel and it does not belong to the tool belt: it outlives any
## one tool, it needs the whole scene tree (Props, ToolManager, the player) and
## it draws a ghost into the WORLD, not into the player's hands.

const SPAWN_MENU := preload("res://scenes/spawn_menu.tscn")
## The manual (H / F1, and the "How to play" row in the spawn menu). Instanced
## here beside the spawn menu and for the same reasons: it outlives any one
## tool, it reads the whole scene tree (the live ToolManager, the player), and
## it is not a viewmodel.
const HELP_SCREEN := preload("res://scenes/help_screen.tscn")
## The controls card (the right-hand reference, and the first-launch greeting)
## and the guided tutorial. Here for the same three reasons as the two above:
## they outlive any one tool, they read the whole scene tree, and neither is a
## viewmodel. The tutorial in particular WATCHES the world — every prop, every
## constraint, the live tool belt — so it cannot live inside the tool belt it is
## teaching you to use.
const CONTROLS_CARD := preload("res://scenes/controls_card.tscn")
const TUTORIAL := preload("res://scenes/tutorial.tscn")
## The environment panel (O / F4, and a row in the spawn menu's tab column). Here
## for the same three reasons as the four above: it outlives any one tool, it
## reads the whole scene tree — the Atmosphere node, the live gravity, the
## player it has to hand the mouse back to — and it is not a viewmodel. It does
## NOT own the sun: it asks `YardEnv`, which is the Atmosphere, per §4.
const ENV_PANEL := preload("res://scenes/env_panel.tscn")

@onready var yard: Yard = $Yard
@onready var player: Player = $Player
@onready var prop_root: Node3D = $PropRoot

var spawn_menu: SpawnMenu
var help_screen: HelpScreen
var controls_card: ControlsCard
var tutorial: Tutorial
var env_panel: EnvPanel


func _ready() -> void:
	var spawn := yard.player_spawn()
	player.global_transform = spawn
	player.set_look(spawn.basis.get_euler().y, 0.0)
	spawn_menu = SPAWN_MENU.instantiate()
	spawn_menu.name = "SpawnMenu"
	add_child(spawn_menu)
	help_screen = HELP_SCREEN.instantiate()
	help_screen.name = "HelpScreen"
	add_child(help_screen)
	# ORDER MATTERS BY EXACTLY ONE THING: the card greets a first-time player in
	# its own _ready(), and the manual and the tutorial have to be in the tree
	# before it names their keys. Both are above.
	tutorial = TUTORIAL.instantiate()
	tutorial.name = "Tutorial"
	add_child(tutorial)
	env_panel = ENV_PANEL.instantiate()
	env_panel.name = "EnvPanel"
	add_child(env_panel)
	controls_card = CONTROLS_CARD.instantiate()
	controls_card.name = "ControlsCard"
	add_child(controls_card)
	# §7'S DENSITY RULE. Ordinary physics props, in the margins of the map, laid
	# out by `YardClutter` — read its header for where they are, why none of them
	# is on the plaza slab, and why cleanup takes them like anything else. This
	# is NOT the DEBUG_SCATTER block above: nothing lands inside a lattice any
	# scenario samples, and it is not scaffolding for a tool that has no other
	# way to get a prop into the world.
	YardClutter.place(get_tree(), prop_root)
	# ...and park it once it has seated. See `YardClutter.park()`: a body cannot
	# be put to sleep on the frame it is created.
	var settle_timer := get_tree().create_timer(YardClutter.PARK_DELAY)
	settle_timer.timeout.connect(func() -> void: YardClutter.park(get_tree()))
