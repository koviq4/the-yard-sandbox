extends Node3D
class_name HelpScreen

## HOW TO PLAY (H, or F1, and a row in the spawn menu) — the screen that teaches
## the game.
##
##   +----------------------------------------------------------------------+
##   | HOW TO PLAY                        [H] close  [Esc] close  [wheel] .. |
##   +-------------+--------------------------------------------------------+
##   | Controls    |  MOVING                                                 |
##   | The tools   |   [W]   Walk forward.                                   |
##   | Gestures    |   [S]   Walk back.                                      |
##   | First cart  |  ...                                                    |
##   +-------------+--------------------------------------------------------+
##   | Nothing pauses while this is open.        4 sections   [wheel] scroll |
##   +----------------------------------------------------------------------+
##
## =====================================================================
##  WHY THIS EXISTS
## =====================================================================
##
## Seventeen bound actions, plus Q, E, Shift+E, R, 1-9 and Escape, and until now
## NOTHING in the game said any of it out loud. Free play and two critics all
## landed on the same finding independently: the gestures this sandbox is built
## around are undiscoverable. Two of them are worse than undiscoverable, because
## trying the obvious thing gives you a WRONG answer that looks like a bug:
##
##   * pressing `1` on a four-wheel cart drives one side and the cart goes
##     almost straight, which reads as "steering is broken". It is a skid-steer:
##     `1 + 4` counter-rotates the sides and it pivots. The arithmetic is in
##     `tests/scenarios/contraption_cart.gd`'s header and the margin is 29%.
##   * pressing `Shift+E` after you have carried a crate somewhere rounds it to
##     the nearest 45 degrees *from wherever it is now*, which can stand it on a
##     corner. It has to be the first thing you press after you pick it up.
##
## =====================================================================
##  THE ONE RULE THIS FILE FOLLOWS: NOTHING HERE IS A SECOND COPY
## =====================================================================
##
## A help screen that lists controls is a help screen that goes stale, silently,
## the first time somebody rebinds a key or adds a tool. So every list on this
## screen is READ FROM THE THING IT DESCRIBES, at the moment it is drawn:
##
##   the control list   `InputMap.get_actions()` and `action_get_events()` —
##                      the key printed is the key the engine will fire on. Add
##                      an action to project.godot and it appears here.
##   the tool list      `ToolManager.tools()`, live, the same source the spawn
##                      menu's right-hand column reads.
##   the raw keys       the CONSTANTS the code branches on: `SpawnMenu.KEY_OPEN`,
##                      `GripBeam.KEY_ROTATE/KEY_SNAP/KEY_UNFREEZE`,
##                      `ToolBindings.KEY_BASE` and `ToolBindings.SLOTS`. Those
##                      four scripts read the same constants in their input
##                      handlers, so the screen cannot print a key the game does
##                      not answer to.
##
## What IS written down here is the ENGLISH — one sentence per action, per tool,
## per gesture. That is the only part a program cannot derive. And it fails
## LOUDLY rather than silently: an action or a tool with no sentence is drawn in
## the list with `(no description — add one to help_screen.gd)` next to it, and
## `tests/scenarios/ui_help.gd` fails on it. Adding the fifteenth tool without
## describing it breaks the suite; it does not quietly vanish from the manual.
##
## =====================================================================
##  §8, TO THE LETTER
## =====================================================================
##
## Slate panel `#2b2e33` at 90% on §2.4's darkest scrim, text `#e8eaed`,
## selection and key chips in the beam's `#3db8f2`, 6 px corners, one border
## grey. Three type sizes and no fourth — 18 for the title and the section
## headings, 14 for everything you read, 12 for the key chips and the footer —
## and hierarchy carried by the second WEIGHT rather than by a fourth size.
## Words, never glyphs that need a legend. **The game never pauses**:
## `get_tree().paused` is not touched, physics runs at full rate behind the
## panel, and a crate you dropped is still falling while you read. What the
## screen DOES take is the movement keys, the same as the spawn menu, so
## scrolling does not walk you into the pond.

# =====================================================================
#  the palette — §3, and nothing else
# =====================================================================
const COL_PANEL := Color8(43, 46, 51, 230)      ## §3 HUD/UI panel #2b2e33 @ 90%
const COL_SCRIM := Color8(31, 33, 38, 170)      ## §2.4 darkest value, behind it
const COL_BORDER := Color8(63, 67, 74)
const COL_TEXT := Color8(232, 234, 237)         ## §3 UI text #e8eaed
const COL_DIM := Color8(232, 234, 237, 175)
const COL_FAINT := Color8(232, 234, 237, 95)
const COL_ACCENT := Color8(61, 184, 242)        ## §3 UI accent/selection #3db8f2
const COL_WELL := Color8(34, 36, 41, 210)
const COL_TILE := Color8(54, 58, 65, 235)
const COL_CHIP := Color8(61, 184, 242, 38)
const COL_WARN := Color8(217, 142, 58)          ## §3 dev orange: a missing line

# =====================================================================
#  type — §8's 18/14/12, as the cap heights the rest of this UI is laid out in
# =====================================================================
const SIZE_TITLE := UiScale.TITLE
const SIZE_BODY := UiScale.BODY
const SIZE_SMALL := UiScale.SMALL

# =====================================================================
#  layout
# =====================================================================
## The panel's inset from the screen edge. It does NOT scale with `UiScale.F` —
## a bigger UI must not sit further from the edge — and it came DOWN with the
## scaling wave for the reason `spawn_menu.gd`'s own MARGIN did: at 40 px it
## spends 80 px of a 720 px window on nothing, and this panel is screen-bound at
## that height, so every one of those pixels came straight off the reading area.
const MARGIN := 24.0
const HEADER_H := 50.0 * UiScale.F
const FOOTER_H := 32.0 * UiScale.F
const TAB_W := 208.0 * UiScale.F
const PAD := 16.0 * UiScale.F
const RADIUS := 6
const RADIUS_SMALL := 4
const TAB_ROW_H := 34.0 * UiScale.F
const KEY_COL := 128.0 * UiScale.F          ## width of the key-chip column in a control row
const TUTORIAL_H := 34.0 * UiScale.F        ## the "Start the tutorial" row at the foot of the tabs
const CHIP_H := 19.0 * UiScale.F
const SCROLL_STEP := 68.0 * UiScale.F
## THE LONGEST LINE OF PROSE THIS SCREEN WILL SET, in px. The body is 944 px
## wide at 1280x720 and wider at 1600x900, and 14 px type across all of it is
## about 150 characters a line — far past the measure a reader can track back
## from the end of one line to the start of the next. Capped at roughly 78
## characters, which is what the Gestures paragraphs needed when they were read
## off a real frame rather than argued about.
const MAX_MEASURE := 660.0 * UiScale.F
## ...and because the measure is capped, so is the PANEL. Let it stretch to a
## 1600x900 window and the body is 1264 px of slate with 660 px of type down the
## left of it, which reads as a layout that broke rather than as a margin. 1200
## is exactly what a 1280x720 window already gives at MARGIN, so the small
## window is unchanged and the large one gets a centred panel.
const MAX_PANEL_W := 1200.0 * UiScale.F

const SECTIONS := ["controls", "tools", "gestures", "cart"]
const SECTION_LABEL := {
	"controls": "Controls", "tools": "The tools",
	"gestures": "Gestures", "cart": "Your first cart",
}

## Actions the spawn menu and this screen both hold down for you while they are
## open, so reading does not walk you somewhere.
const EATEN_ACTIONS := ["move_forward", "move_back", "move_left", "move_right",
		"jump", "sprint"]

const GROUP := "help_screen"

# =====================================================================
#  THE ENGLISH — the only part of this screen that is written down
# =====================================================================
## One sentence per bound action. The KEY is never in here: it is read off the
## live InputMap. An action missing from this table is drawn in warning orange
## and fails ui_help.gd.
const ACTION_TEXT := {
	"move_forward": "Walk forward.",
	"move_back": "Walk back.",
	"move_left": "Step left.",
	"move_right": "Step right.",
	"jump": "Jump. You do not need it to get onto a crate — you step up anything knee-high on your own.",
	"sprint": "Sprint. It is also the modifier that makes the Grip Beam snap to 45 degrees.",
	"toggle_view": "Switch between first and third person. The beam is drawn in both.",
	"tool_next": "Next tool on the belt.",
	"tool_prev": "Previous tool on the belt.",
	"tool_swap": "Jump between the Grip Beam and whichever Multi-Tool mode you used last.",
	"tool_setting_up": "Raise the active tool's first setting — rope slack, wheel torque, balloon lift.",
	"tool_setting_down": "Lower the active tool's first setting.",
	"undo": "Undo the last thing you made, one step at a time. It knows about welds and ropes you cannot see.",
	"cleanup": "Clear everything you have spawned. It asks first; press it again inside two seconds to confirm.",
	"context_menu": "Hold it for a small panel on the prop under the crosshair: freeze, mass, material, colour, remove.",
	"quicksave": "Save the whole scene, contraptions and constraints included.",
	"quickload": "Load it back. A saved cart drives exactly as far as it did before you saved it.",
	"help": "Open and close this screen.",
	"controls": "Show and hide the controls card down the right-hand edge — the "
			+ "twelve keys that matter, readable while you are still holding a crate.",
	"tutorial": "Start (or stop) the guided tutorial: it walks you through moving, "
			+ "spawning, carrying, freezing, welding, undo, and building a cart "
			+ "that drives, checking each step off as you really do it.",
	"environment": "Open the environment panel: move the sun from dawn through "
			+ "noon to dusk and night, pick the weather, and change gravity to "
			+ "the Moon and back. The game boots at noon on Earth and one click "
			+ "puts it back there. Undo does not touch it; Reset does.",
}

## The order the control list groups actions in. Anything the InputMap has that
## is not named here still appears, under "Anything else" — an action cannot
## fall off this screen by not being on this list.
const GROUPS := [
	["Moving and looking", ["move_forward", "move_back", "move_left",
			"move_right", "jump", "sprint", "toggle_view"]],
	["The tool belt", ["tool_prev", "tool_next", "tool_swap",
			"tool_setting_down", "tool_setting_up"]],
	["The sandbox", ["undo", "cleanup", "context_menu", "quicksave",
			"quickload", "help", "controls", "tutorial", "environment"]],
]

## One sentence per tool, keyed by `SandboxTool.tool_name()` — the same string
## the HUD and the Multi-Tool's screen print, so a renamed tool loses its
## description loudly instead of quietly.
const TOOL_TEXT := {
	"Grip Beam": "Your hands. Hold the left mouse button to pick a prop up and carry it, and the mouse wheel to push it away or pull it in. Heavy things trail behind the crosshair; that is weight, not lag.",
	"Weld": "Sticks two props together as one rigid body. Click prop A, then prop B. There is no drift — a welded joint measures 0.000000 m of it.",
	"Rope": "Hangs a rope between the two points you click. Slack is a setting, and the rope really sags.",
	"Axis": "A hinge. Click prop A, then prop B, and B swings about the axis through the face you clicked.",
	"Ball Socket": "A joint that turns every way at once, like a shoulder. Click prop A, then prop B.",
	"No-Collide": "Makes two props ignore each other so they can overlap. Click prop A, then prop B.",
	"Elastic": "A spring between the two points you click. It stretches and pulls back, and the coil really opens as it does — you can read the load off it. The stiffness is a setting and the mouse wheel sets the damping; at zero it bounces for a while, wound up it settles at once.",
	"Slider": "Locks a prop so it can only slide along one line and cannot turn at all: a lift, a piston, a drawer. Click the rail, then click the FACE of the prop that should ride on it — the rod comes out of that face. The stroke is a setting and the mouse wheel adds friction, so a lift can stay where you push it.",
	"Pulley": "Three clicks: a prop, the point the rope runs over, then a second prop. One rope of fixed length over a fixed wheel, so whatever one end gains the other loses — hang a heavy crate against a light one and watch.",
	"Winch": "A rope whose length you drive. Its number key reels in and the next one pays out, so you can hoist a crate to a gantry and hold it there. Pick the key with the mouse wheel before you make it; the drum at the first end turns as it hauls.",
	"Keep-Upright": "One click, and the prop stands up and stays up. It holds the way up you left it and leaves turning alone, so a cart with one on it can still steer. Click again to re-level it as it is standing now; right-click takes it off.",
	"Wheel": "Bolts a driven wheel onto the face you click. Pick its number key with the mouse wheel FIRST — that is the key that will spin it.",
	"Thruster": "Bolts a rocket on, pointing out of the face you click, so the push goes into the prop. It burns while its number key is held.",
	"Balloon": "Ties a balloon to a prop on a length of string. Lift is a setting; enough of them and a crate floats away.",
	"Hoverball": "Bolts a ball on that holds whatever it is attached to at a set height — a hovercraft, a floating platform, a base over the pond. Its number key raises the height and the next one lowers it, in the air, while you are flying. The dashed blue column shows the height it is holding; the downwash under it turns red when it cannot lift what you have bolted it to.",
	"Wing": "Bolts an aerofoil onto the face you click, sticking straight out of it. It makes lift out of AIRSPEED and ANGLE OF ATTACK, and it stalls if you pull too hard — the tufts on it go red when it does. The mouse wheel picks what it answers to: fixed, pitch, roll or yaw. Wings, a thruster and a seat make an aeroplane.",
	"Lamp": "Bolts an aimable floodlight onto the face you click, or onto the ground. It throws its cone straight out of that face, and the tilt setting rakes it downwards so you can stick one on a wall and light the floor. Bolt one to a cart and it drives with the cart. The yard can only afford three lit at once, and the hint line counts them: light a fourth and the oldest one drops to standby, dim but still there.",
	"Emitter": "Bolts a bottle on that puffs smoke, steam or sparks out of the face you click, on a timer you set. The rate and the plume are settings; right-click switches one off. The particles are pooled, so a yard full of emitters costs what one costs, and they die the moment the emitter does.",
	"Trail": "One click, and the prop leaves a coloured ribbon behind it. Length and colour are settings — pick a colour off the palette with the mouse wheel. A thrown crate or a spinner reads completely differently with one on. Right-click takes it off.",
	"Ignite": "One click sets a prop on fire. It burns for a while and goes out, and while it burns it spreads to whatever is close enough — wood and plastic catch, steel and concrete barely do. It hurts anybody standing in it, by exactly the same reading a thrown crate uses, and it sets off an explosive barrel. Right-click puts it out.",
	"Camera": "Bolts a camera on that looks out of the face you click, and shows you what it sees in the corner of the screen. Right-click cycles which camera the corner is showing and switches the picture off again. Put one on the back of a cart and drive it by looking at both at once; the red lamp on top says which camera you are watching.",
	"Physics": "Changes ONE prop's gravity, friction and bounciness, each on its own. Gravity is a multiplier on whatever the world is set to, so a prop at half gravity is half of Earth or half of the Moon, whichever you are in. The tag bolted to the prop shows all three at a glance, because a frictionless crate looks exactly like an ordinary one. Right-click puts it back to the way it was made.",
	"Button": "A cap you can walk up to and press. Bind it to a number key and it fires whatever else is on that key, so a machine can have a switch.",
	"Dynamite": "Sticks a charge on a prop. Its number key lights the fuse; right-click sets off every charge at once.",
	"Colour": "Left-click paints. Right-click changes the MATERIAL, which changes the mass, the friction and the sound as well as the colour — a wooden crate turns into a 374 kg steel one. The wheel picks the material.",
	"Duplicator": "Click a contraption and it copies the whole thing — every prop, every weld, every wheel. Click again to paste a working copy.",
	"Remover": "Deletes the prop under the crosshair. One click, and undo brings it back.",
	"Punt Rig": "A pneumatic ram. Left-click PUNTS whatever you are pointing at, and what it delivers is momentum, so the same shove sends a 75 kg crate eight metres a second and a 760 kg ramp less than one. Hold right-click instead and a light prop comes to you and rides in front of you; left-click while you are holding it and it goes. It cannot lift more than about 160 kg — the hint line says so before you try.",
	"Slug Pistol": "Fires a 0.90 kg steel slug at 150 metres a second. That is 135 newton-seconds into whatever it hits, applied where it hits, so a crate spins and a road slab barely notices. It goes through the shell of an explosive barrel. There is no ammunition in this game; what a shot costs you is the time it takes to cycle and the recoil, which really moves you and really moves your aim.",
	"Slug Rifle": "The pistol's slug, twice over, out of a much longer barrel: 2.10 kg at 152 metres a second, 319 newton-seconds. One round turns the game's crate over and one round is enough for an explosive barrel. It cycles for more than a second and it shoves you back a metre a second while it does, which is the whole of what it costs.",
	"Yard Sledge": "An eight-kilo head on a shaft. It hits harder than either gun — 176 newton-seconds — and it reaches two and a half metres, and it cannot breach an explosive barrel because a hammer has no energy density behind it. The blow lands part way down the swing, so something that steps out of reach in that quarter second is missed.",
}

## The gestures people provably get wrong. This is the reason the screen exists;
## everything else on it is a reference.
const GESTURES := [
	["A machine you built can go on a shelf and still be there tomorrow.",
		"Point at any part of something you have built — one prop of it is "
		+ "enough — and press Q. The DUPES tab has already worked out what the "
		+ "whole machine is: every prop joined to the one you are looking at by "
		+ "any weld, rope, hinge, ball socket or no-collide, plus the wheels, "
		+ "thrusters, balloons, buttons and charges bolted to it, with the "
		+ "number keys they are bound to. Give it a name, click SAVE, and it is "
		+ "written into your own files. Click its tile any time after that — "
		+ "tomorrow, next month, on a build where the crates weigh something "
		+ "different — and the panel gets out of the way and hands you a "
		+ "translucent copy of the whole machine that follows your crosshair. "
		+ "Click to put it down, and again to put down another. One press of Z "
		+ "takes the whole thing back out; the copy on the shelf stays."],
	["Hold C on somebody's face, not just on a crate.",
		"The context menu is 'the thing under your crosshair', and a ragdoll is "
		+ "a thing under your crosshair. Point at any part of a person — one of "
		+ "your own ragdolls, a wandering civilian, a Red Crew brawler — hold C, "
		+ "and instead of mass and material you get BROWS, EYES, MOUTH and JAW, "
		+ "with a row of named looks above them and a way back to deadpan below. "
		+ "It is a small range on purpose. This game's comedy comes out of the "
		+ "physics, so the face is there to be dry about what the physics just "
		+ "did to it, and the whole travel of every control is under three "
		+ "centimetres on a man who is one metre seventy-eight."],
	["One key does not turn a cart. Press 1 and 4 together.",
		"A four-wheel cart has no steering rack. It is a skid-steer: it turns by "
		+ "driving one side forward while the other side runs back. Build it the "
		+ "way the walkthrough does and the left pair is on 1 (2 in reverse) and "
		+ "the right pair on 3 (4 in reverse), so 1 and 3 together go forward, 2 "
		+ "and 4 go back, and 1 and 4 PIVOT IT ON THE SPOT. Driving one side on "
		+ "its own is a long lazy curve, not a turn — the tyres have more "
		+ "sideways grip than that side has torque, and the cart mostly goes "
		+ "straight. That is physics, not a broken wheel."],
	["Press Shift+E the MOMENT you pick something up.",
		"Holding E while you carry a prop lets you turn it with the mouse. "
		+ "Adding Shift rounds it to the nearest 45 degrees on every axis — "
		+ "which is how you get a crate that sits flat and a plank that lines up "
		+ "with a wall. The catch is that it rounds from wherever the prop is "
		+ "NOW. Snap it the instant it leaves the ground, while it is still "
		+ "square, and it stays square; snap it after you have swung it across "
		+ "the yard and it will happily set the crate down on its corner."],
	["Ctrl+E squares a part to the MACHINE, not to the world.",
		"Shift+E rounds to the world's 45 degree grid, which is the right answer "
		+ "on open ground and the wrong one the moment you are building on "
		+ "something: drive a cart and it comes to rest pointing wherever it "
		+ "likes, and rounding the next girder to the world puts it up to 22 "
		+ "degrees away from square with the cart. Hold Ctrl instead, while you "
		+ "are carrying, and the prop under the crosshair lights up with a blue "
		+ "cross along its own axes, a ghost shows you exactly where the thing "
		+ "in your hands would land, and the line bottom left names what you "
		+ "are squaring to. Add E and it goes there. Point at the ground and "
		+ "there is nothing to square to, so Ctrl+E is simply Shift+E — the "
		+ "plaza IS the world grid."],
	["Right-click freezes, and it lands where you POINTED.",
		"While you are carrying something, the right mouse button freezes it "
		+ "in mid-air, and mid-fall, which is the point. Freeze the first crate "
		+ "of a stack and everything you put on top of it behaves. Heavy props "
		+ "trail behind the crosshair while you carry them, so freezing pulls "
		+ "that last bit of slack out and pins the prop where you were AIMING "
		+ "rather than where it had got to — unless it is already resting on "
		+ "something, in which case it stays exactly where it is. Point at "
		+ "anything frozen and press R to let it go again. A frozen prop wears "
		+ "a faint cyan sheen so you can tell at a glance."],
	["Two-click tools want prop A, then prop B.",
		"Weld, Rope, Axis, Ball Socket and No-Collide all take two clicks. The "
		+ "first click picks up prop A and the tool then says so, bottom left, "
		+ "until you give it prop B. Right-click cancels a half-finished one. If "
		+ "nothing seems to be happening, read that line — you are probably one "
		+ "click into something."],
	["The Duplicator's ghost staying up is not a bug.",
		"After you paste a copy the blue ghost is still there, following the "
		+ "crosshair, because the usual thing to want next is a second copy. Lay "
		+ "a row of pasted carts by clicking along the ground. Right-click drops "
		+ "the copy and puts the ghost away."],
	["An aeroplane is flown on W A S D, and S is UP.",
		"Weld a seat to something with wings on it, press E, and the prompt "
		+ "reads FLY instead of DRIVE. From there the movement keys are a "
		+ "stick, not a direction: S pulls the nose UP and W puts it DOWN, "
		+ "which is the one place in this game where W is not the way you are "
		+ "going. A and D roll it — and they work the rudder at the same time, "
		+ "so one key flies a coordinated turn. The number keys still do what "
		+ "they did on the ground: the jet on key 1 is your throttle, and a "
		+ "hoverball's pair raises and lowers the height it is holding while "
		+ "you fly. The MOUSE is your head and not the stick. Look out over "
		+ "your own wing while you fly it: the tufts lie flat when the wing is "
		+ "working and go red when it stalls, and the streamer off the tip "
		+ "tells you how hard it is pulling. If the machine has wheels as well "
		+ "they simply roll — an undercarriage is not driven, so taxi it on "
		+ "the jet."],
	["Heavy props lag the beam, on purpose.",
		"The Grip Beam is not a rigid stick. A 3 kg plank tracks the crosshair "
		+ "almost exactly; a 760 kg concrete ramp swings behind it and takes a "
		+ "moment to catch up, and the beam itself sags and thickens under the "
		+ "load. That difference is how you judge what something weighs before "
		+ "you drop it on your cart. Nothing you can carry is slower than you "
		+ "are, so it will always come with you."],
]

## The walkthrough. Numbered, in the order a person does them, and it builds the
## machine `tests/scenarios/contraption_cart.gd` builds — with the tools, by
## hand — so the steps are not a guess about what would work.
const STEPS := [
	"Stand on the concrete plaza, near the painted origin cross. You want flat ground for this.",
	"Tap Q for the spawn menu, pick Vehicle Parts, and click the Chassis Plate. The panel gets out of the way and the plate follows your crosshair as a blue outline: click again to put it down. That is your deck.",
	"Right-click to put the outline away, then aim at the deck and hold the left mouse button to pick it up, and press Shift+E straight away so it is square. Lift it to about waist height and right-click to FREEZE it in the air. Building on a frozen chassis is the whole trick.",
	"Spawn two Short Steel Girders from Girders & Beams — the tile arms one, and each click of the left mouse button lays another, so you get both without re-opening the menu. Carry each one under an edge of the deck with the beam and right-click to freeze it there — you cannot hold a girder and weld it at the same time, because the beam and the Multi-Tool are the same hand. Then switch to Weld and click the girder, then the deck. Twice.",
	"Switch to the Wheel tool with the [ and ] keys. Before you place anything, scroll the mouse wheel until the hint says key 1 — that is the number key this wheel will answer to.",
	"Click the outer face of the left rail near its front end, then again near its back end. Both left wheels are now on 1, and 2 reverses them.",
	"Scroll the wheel twice to move to key 3, then click the right rail's outer face at both ends. Now the right pair answers to 3, and 4 reverses it. The panel top-left lists all four rows.",
	"Point at the chassis and press R to unfreeze it. It should settle onto its four wheels without a bounce.",
	"Hold 1 and 3 together to drive forward, 2 and 4 to reverse. To turn, hold 1 and 4 — one side forward, the other back. One key on its own will not turn it.",
	"Aim it at the launch ramp. That is the game.",
]

# =====================================================================
#  state
# =====================================================================
signal opened()
signal closed()

var _layer: CanvasLayer
var _chrome: Control
var _body: Control

var _open := false
var _allowed := true
var _section := "controls"
var _scroll := 0.0
var _content_h := 0.0
var _tab_rects: Array = []          ## [{id, rect}]
## The "Start the tutorial" row at the foot of the tab column. See _draw_tabs().
var _tutorial_rect := Rect2()
var _panel_rect := Rect2()
var _body_rect := Rect2()

var _player: Player = null
var _manager: ToolManager = null
var _saved_yaw := 0.0
var _saved_pitch := 0.0
## Frames left to keep writing the saved aim back after a close. See close().
var _settle := 0


# =====================================================================
#  a drawn region — the same shape spawn_menu.gd and context_menu.gd use
# =====================================================================
class Region extends Control:
	var draw_fn: Callable
	var input_fn: Callable

	func _draw() -> void:
		if draw_fn.is_valid():
			draw_fn.call(self)

	func _gui_input(event: InputEvent) -> void:
		if input_fn.is_valid():
			input_fn.call(event)


func _ready() -> void:
	add_to_group(GROUP)
	# The same overlay switch every other surface this game draws answers, so
	# the scenarios that measure world pixels get a frame with none of it in.
	add_to_group("tool_overlay")
	_layer = CanvasLayer.new()
	_layer.name = "HelpLayer"
	# ABOVE the crosshair's 10: this is the one panel in the game that should
	# cover the middle of the screen, because you are reading it, not aiming.
	_layer.layer = 11
	add_child(_layer)

	_chrome = Region.new()
	_chrome.name = "Chrome"
	(_chrome as Region).draw_fn = _draw_chrome
	(_chrome as Region).input_fn = _chrome_input
	_chrome.set_anchors_preset(Control.PRESET_FULL_RECT)
	# STOP, not IGNORE: a click meant for a tab must not also reach ToolManager
	# and fire the held tool into the yard, and must not let Player re-capture
	# the mouse. This is the trap spawn_menu.gd's header documents.
	_chrome.mouse_filter = Control.MOUSE_FILTER_STOP
	_layer.add_child(_chrome)

	_body = Region.new()
	_body.name = "Body"
	(_body as Region).draw_fn = _draw_body
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.clip_contents = true
	_chrome.add_child(_body)

	_layer.visible = false


# =====================================================================
#  open / close
# =====================================================================
func is_open() -> bool:
	return _open


## The screen the spawn menu's "How to play" row opens, and the screen H and F1
## open. `section` picks which tab you land on.
func open(section: String = "") -> void:
	if _open or not _allowed:
		return
	_resolve()
	if section != "" and SECTIONS.has(section):
		_section = section
	_scroll = 0.0
	_open = true
	# A full-screen MOUSE_FILTER_STOP Control can swallow a tool's button-up and
	# leave the Grip Beam holding a crate it will never be told to drop. Same
	# fix the spawn menu made: opening a panel puts the crate down.
	if _manager != null:
		var t := _manager.active()
		if t != null:
			t.primary_release()
			t.secondary_release()
	if _player != null:
		_saved_yaw = _player.yaw
		_saved_pitch = _player.pitch
		_player.release_mouse()
		Input.warp_mouse(_chrome.get_viewport_rect().size * 0.5)
	# The tool HUD sits at the screen edge on a lower CanvasLayer, so the panel
	# does not cover it and the scrim only dims it: "hold lmb to grab" printed
	# at a third of its brightness under a manual is neither readable nor gone.
	# The crosshair goes with it — you are reading, not aiming.
	GripBeam.set_huds_visible(get_tree(), false)
	_layer.visible = true
	_chrome.queue_redraw()
	_body.queue_redraw()
	opened.emit()


func close() -> void:
	if not _open:
		return
	_open = false
	_layer.visible = false
	# ...and only put the HUD back if we are ALLOWED to have one. `set_allowed`
	# clears the flag before it calls close(), so a scenario that switched every
	# overlay off while the manual happened to be up does not get them switched
	# back on by the manual closing.
	if _allowed:
		GripBeam.set_huds_visible(get_tree(), true)
	if _player != null:
		_player.capture_mouse()
		# Godot's transition out of MOUSE_MODE_CAPTURED and back delivers one
		# large relative motion, which kicks the aim a couple of degrees every
		# time you open a panel. The spawn menu and the context menu write the
		# saved aim back ONCE, here, and get away with it — but the kick does
		# not always arrive on this frame. Measured: the same close, same build,
		# passed one run at 0.000000 rad and the next at 0.066 rad (3.8 deg),
		# which is a race and not a fix. So the aim is written back for the next
		# few frames as well, which costs nothing (a real mouse movement inside
		# 50 ms of releasing the manual is not a movement anyone meant) and
		# cannot lose. `ui_help.gd` fails on a jump of 0.0005 rad.
		_player.set_look(_saved_yaw, _saved_pitch)
		_settle = 4
	closed.emit()


func toggle() -> void:
	if _open:
		close()
	else:
		open()


## ToolManager.set_overlays_visible() reaches this through `tool_overlay`.
func set_allowed(on: bool) -> void:
	_allowed = on
	if not on and _open:
		close()


func section() -> String:
	return _section


func set_section(id: String) -> void:
	if not SECTIONS.has(id) or id == _section:
		return
	_section = id
	_scroll = 0.0
	_chrome.queue_redraw()
	_body.queue_redraw()


## Where a tab row is on the screen, so a scenario clicks real pixels.
func tab_rect(id: String) -> Rect2:
	for t in _tab_rects:
		if String(t["id"]) == id:
			return t["rect"]
	return Rect2()


func panel_rect() -> Rect2:
	return _panel_rect


## Where the "Start the tutorial" row is, so a scenario clicks real pixels.
func tutorial_rect() -> Rect2:
	return _tutorial_rect


## Close the manual and hand over to the guided tutorial.
##
## REACHED THROUGH ITS GROUP, as a bare string, and never by naming the class.
## `Tutorial` reads `HelpScreen.STEPS` — the walkthrough is written once and
## executed rather than copied — so a hard reference back the other way would
## close a script cycle. This is the idiom `tool_manager.gd` uses for its device
## and overlay groups, and its header explains why.
func start_tutorial() -> void:
	close()
	for n in get_tree().get_nodes_in_group("tutorial"):
		if n.has_method("start"):
			n.call("start")
			return


func _resolve() -> void:
	if _player == null or not is_instance_valid(_player):
		var scene := get_tree().current_scene
		if scene != null:
			_player = scene.get_node_or_null("Player") as Player
	if _manager == null or not is_instance_valid(_manager):
		for n in get_tree().get_nodes_in_group("tool_manager"):
			_manager = n as ToolManager


# =====================================================================
#  input
# =====================================================================
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("help"):
		toggle()
		get_viewport().set_input_as_handled()
		return
	if not _open:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
		return
	# While the manual is up it owns the keyboard. The context menu would
	# otherwise open behind it, on a lower CanvasLayer, invisible and holding a
	# prop hostage.
	if event.is_action_pressed("context_menu"):
		get_viewport().set_input_as_handled()


func _chrome_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			return
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_scroll_by(-SCROLL_STEP)
				return
			MOUSE_BUTTON_WHEEL_DOWN:
				_scroll_by(SCROLL_STEP)
				return
			MOUSE_BUTTON_LEFT:
				# The tutorial row first: it is drawn inside the tab column and
				# it is the one row there that closes this screen.
				if _tutorial_rect.has_point(mb.position):
					start_tutorial()
					return
				for t in _tab_rects:
					if (t["rect"] as Rect2).has_point(mb.position):
						set_section(String(t["id"]))
						return
				# A click outside the panel dismisses it, like every floating
				# panel anywhere.
				if not _panel_rect.has_point(mb.position):
					close()


func _scroll_by(dy: float) -> void:
	var max_scroll: float = maxf(0.0, _content_h - _body_rect.size.y)
	var was := _scroll
	_scroll = clampf(_scroll + dy, 0.0, max_scroll)
	if not is_equal_approx(was, _scroll):
		_body.queue_redraw()


func _process(_delta: float) -> void:
	if _settle > 0:
		_settle -= 1
		if _player != null and is_instance_valid(_player):
			_player.set_look(_saved_yaw, _saved_pitch)
	if not _open:
		return
	# THE GAME NEVER PAUSES. `get_tree().paused` is not touched — what this does
	# is release the movement keys every frame so scrolling the manual does not
	# walk you into the pond. Physics, thrusters, fuses and falling crates all
	# keep running behind the panel.
	for a in EATEN_ACTIONS:
		if InputMap.has_action(a):
			Input.action_release(a)


# =====================================================================
#  THE LIVE LISTS
# =====================================================================
## Every key bound to `action`, as the words a player would say. Read off the
## InputMap, so the key printed is the key the engine fires on.
## THESE FOUR MOVED TO `scripts/ui/key_names.gd` AND ARE KEPT AS DELEGATES.
##
## Three more surfaces need the same answer now — the controls card, the tool
## HUD's "how to play" chip and every line the guided tutorial speaks — and two
## of those are drawn from inside the tool belt, where calling into this file
## would close the script cycle `GripBeam -> ToolManager -> ToolHud ->
## HelpScreen -> GripBeam`. So the arithmetic lives in a class that references
## nothing, and these names, which four scenarios and the spawn menu already
## call, still mean exactly what they always meant.
static func keys_for(action: String) -> String:
	return KeyNames.keys_for(action)


static func key_name(e: InputEventKey) -> String:
	return KeyNames.key_name(e)


static func code_name(code: int) -> String:
	return KeyNames.code_name(code)


static func mouse_name(button: int) -> String:
	return KeyNames.mouse_name(button)


## Every action the game binds, grouped, with its live keys and its sentence.
## Actions Godot ships with (`ui_*`) are not the game's controls and are left
## out; everything else in the InputMap is here, described or not.
func control_rows() -> Array:
	var seen := {}
	var out: Array = []
	for entry in GROUPS:
		var group := String((entry as Array)[0])
		for a in ((entry as Array)[1] as Array):
			var action := String(a)
			if not InputMap.has_action(action):
				continue
			seen[action] = true
			out.append(_control_row(group, action))
	var leftovers: Array = []
	for a in InputMap.get_actions():
		var action := String(a)
		if action.begins_with("ui_") or seen.has(action):
			continue
		leftovers.append(action)
	leftovers.sort()
	for action in leftovers:
		out.append(_control_row("Anything else", String(action)))
	return out


func _control_row(group: String, action: String) -> Dictionary:
	return {
		"group": group,
		"action": action,
		"keys": keys_for(action),
		"text": String(ACTION_TEXT.get(action, "")),
		"described": ACTION_TEXT.has(action),
	}


## The keys the game reads RAW, outside the InputMap. Every one of them is
## printed from the constant the owning script branches on, so this list cannot
## name a key the game does not answer to.
func raw_rows() -> Array:
	var slot_lo := code_name(ToolBindings.KEY_BASE)
	var slot_hi := code_name(ToolBindings.KEY_BASE + ToolBindings.SLOTS - 1)
	return [
		{"group": "Your hands and the menu", "keys": code_name(SpawnMenu.KEY_OPEN),
			"probe": SpawnMenu.KEY_OPEN,
			# READ LIVE, not typed. This line said "93 props" for as long as the
			# library had 93 in it and would have gone on saying so; the
			# construction wave added fifteen and the manual would have been
			# wrong the moment it landed.
			"text": "Tap it for the spawn menu: %d props, ragdolls, entities and NPCs, "
				% Props.list_props().size()
				+ "with the tool belt and its settings down the right. The panel stays "
				+ "open when you let go, so you can type in the filter; hold the key "
				+ "down instead and it is a peek that closes when you release. Click a "
				+ "tile and the panel gets out of the way and hands you a blue outline "
				+ "of the thing at your crosshair: left mouse puts it down, right mouse "
				+ "puts it back, and it stays in your hand so you can lay a row."},
		{"group": "Your hands and the menu", "keys": "Left mouse", "probe": 0,
			"text": "Fire the tool in your hands. The Grip Beam carries for as long as "
				+ "you hold it down."},
		{"group": "Your hands and the menu", "keys": "Right mouse", "probe": 0,
			"text": "The tool's second action. On the Grip Beam it FREEZES what you are "
				+ "carrying, in mid-air; on a two-click tool it cancels."},
		{"group": "Your hands and the menu", "keys": "Mouse wheel", "probe": 0,
			"text": "Push a carried prop away and pull it in. Empty-handed it cycles "
				+ "the tool belt, and in a tool's settings it picks the number key."},
		{"group": "Carrying a prop", "keys": code_name(GripBeam.KEY_ROTATE),
			"probe": GripBeam.KEY_ROTATE,
			"text": "Hold it while carrying and the mouse turns the prop instead of "
				+ "your head."},
		{"group": "Carrying a prop",
			"keys": "%s+%s" % [code_name(GripBeam.KEY_SNAP), code_name(GripBeam.KEY_ROTATE)],
			"probe": GripBeam.KEY_SNAP,
			"text": "The same, but rounded to the nearest 45 degrees on every axis. "
				+ "Press it the moment you pick something up — see Gestures."},
		{"group": "Carrying a prop",
			"keys": "%s+%s" % [code_name(GripBeam.KEY_ALIGN), code_name(GripBeam.KEY_ROTATE)],
			"probe": GripBeam.KEY_ALIGN,
			"text": "Rounded to 45 degrees of the PROP UNDER THE CROSSHAIR instead of "
				+ "the world, so a part can be squared to a machine that is parked at "
				+ "any old angle. Hold the modifier on its own first and the game shows "
				+ "you which prop and where it would go — see Gestures."},
		{"group": "Carrying a prop", "keys": code_name(GripBeam.KEY_SNAP_PLACE),
			"probe": GripBeam.KEY_SNAP_PLACE,
			"text": "BUILD SNAP on and off. With it on, whatever you are carrying "
				+ "rides to a placement that sits FLUSH against the face you are "
				+ "pointing at — walls meet walls, floors meet floors — and a blue "
				+ "ghost shows you exactly where it will land before you pin it "
				+ "with the right mouse button. Point at nothing and it lands on "
				+ "the plaza's own metre grid instead. Press it again for freehand."},
		{"group": "Carrying a prop", "keys": code_name(GripBeam.KEY_UNFREEZE),
			"probe": GripBeam.KEY_UNFREEZE,
			"text": "Unfreeze whatever you are pointing at."},
		{"group": "Driving what you built", "keys": "%s to %s" % [slot_lo, slot_hi],
			"probe": ToolBindings.KEY_BASE,
			"text": "Drive everything bound to that number: wheels turn, thrusters "
				+ "burn, fuses light. The panel top-left lists which key holds what, "
				+ "and lights up the row you are pressing."},
		{"group": "Driving what you built", "keys": code_name(KEY_ESCAPE),
			"probe": KEY_ESCAPE,
			"text": "Close this screen, or any panel that is open."},
	]


## The live tool belt, in belt order, each with its sentence.
func tool_rows() -> Array:
	_resolve()
	var out: Array = []
	if _manager == null:
		return out
	for t in _manager.tools():
		var n := t.tool_name()
		out.append({"name": n, "text": String(TOOL_TEXT.get(n, "")),
				"described": TOOL_TEXT.has(n),
				"hint": t.tool_hint(), "settings": t.settings().size()})
	return out


## Anything the screen has to admit it cannot explain. ui_help.gd fails on a
## non-empty list, which is how the fifteenth tool gets a sentence.
func undescribed() -> PackedStringArray:
	var out := PackedStringArray()
	for r in control_rows():
		if not bool((r as Dictionary)["described"]):
			out.append("action:" + String((r as Dictionary)["action"]))
	for r in tool_rows():
		if not bool((r as Dictionary)["described"]):
			out.append("tool:" + String((r as Dictionary)["name"]))
	return out


func steps() -> Array:
	return STEPS.duplicate()


func gestures() -> Array:
	return GESTURES.duplicate()


## Every line of body text this screen will draw for the active section, in
## order. Scenarios read this rather than trying to OCR a panel.
func body_lines() -> PackedStringArray:
	var out := PackedStringArray()
	for b in _blocks():
		var d: Dictionary = b
		var t := String(d.get("text", ""))
		if t != "":
			out.append(t)
	return out


# =====================================================================
#  the content, as blocks — one description, laid out and drawn by one pass
# =====================================================================
func _blocks() -> Array:
	match _section:
		"controls":
			return _blocks_controls()
		"tools":
			return _blocks_tools()
		"gestures":
			return _blocks_gestures()
		_:
			return _blocks_cart()


func _blocks_controls() -> Array:
	var out: Array = []
	var group := ""
	for entry in control_rows() + raw_rows():
		var r: Dictionary = entry
		var g := String(r["group"])
		if g != group:
			group = g
			out.append({"kind": "h", "text": g})
		out.append({"kind": "key", "keys": String(r["keys"]),
				"text": _described(r), "warn": not bool(r.get("described", true))})
	out.append({"kind": "gap"})
	out.append({"kind": "p", "dim": true,
			"text": "Every key above is read out of the running game as this "
			+ "screen is drawn — the bound ones from the input map, the rest "
			+ "from the constants the tools themselves branch on. Rebind "
			+ "something and this list changes with it."})
	return out


func _described(r: Dictionary) -> String:
	var t := String(r.get("text", ""))
	if t != "":
		return t
	return "(no description — add one to scripts/ui/help_screen.gd)"


func _blocks_tools() -> Array:
	var out: Array = []
	out.append({"kind": "h", "text": "The belt, in the order [ and ] cycle it"})
	var rows := tool_rows()
	if rows.is_empty():
		out.append({"kind": "p", "text": "The tool belt is not in the scene."})
		return out
	for entry in rows:
		var r: Dictionary = entry
		out.append({"kind": "term", "term": String(r["name"]),
				"text": _described(r), "warn": not bool(r["described"])})
	out.append({"kind": "gap"})
	out.append({"kind": "p", "dim": true,
			"text": "Weld, Rope, Axis, Ball Socket and No-Collide take two "
			+ "clicks: prop A, then prop B. Wheel, Thruster, Button and "
			+ "Dynamite each answer to a number key you pick with the mouse "
			+ "wheel BEFORE you place them. Everything a tool is about to do is "
			+ "written along the bottom left of the screen while you hold it."})
	return out


func _blocks_gestures() -> Array:
	var out: Array = []
	# THE COUNT IS COUNTED, not typed. This paragraph said "six" for exactly as
	# long as there were six, and the seventh would have made the screen's own
	# opening sentence the next thing on it that lied.
	out.append({"kind": "p", "dim": true,
			"text": "%d things this sandbox does that are not guessable, most "
			% GESTURES.size()
			+ "of which look like faults until somebody tells you otherwise."})
	out.append({"kind": "gap"})
	for g in GESTURES:
		out.append({"kind": "h", "text": String((g as Array)[0])})
		out.append({"kind": "p", "text": String((g as Array)[1])})
		out.append({"kind": "gap"})
	return out


func _blocks_cart() -> Array:
	var out: Array = []
	out.append({"kind": "h", "text": "Build a cart that drives"})
	out.append({"kind": "p", "dim": true,
			"text": "Ten steps, about five minutes. It is the same machine the "
			+ "test suite builds with the same tools, so every step below is "
			+ "one that provably works."})
	out.append({"kind": "gap"})
	for i in STEPS.size():
		out.append({"kind": "step", "n": i + 1, "text": String(STEPS[i])})
	out.append({"kind": "gap"})
	out.append({"kind": "h", "text": "Then what"})
	out.append({"kind": "p",
			"text": "Weld a girder across the front and go and hit something — "
			+ "carry it up to the deck, hold Ctrl to light up the cart's own "
			+ "axes, and Ctrl+E to square the girder to them however the cart "
			+ "happens to be parked. "
			+ "Bolt a Thruster to the back on key 5 and hold it down the "
			+ "straight — one jet at its default power out-pulls all four "
			+ "wheels' engine braking, and = winds it up further before you "
			+ "place it if that is still not silly enough. "
			+ "Duplicate the whole cart and drive two. Save it, clear "
			+ "the yard, and load it back — it drives exactly as far as it did "
			+ "before."})
	return out


# =====================================================================
#  drawing
# =====================================================================
func _draw_chrome(ci: CanvasItem) -> void:
	var vp := ci.get_viewport_rect().size
	var pw: float = minf(vp.x - MARGIN * 2.0, MAX_PANEL_W)
	_panel_rect = Rect2(roundf((vp.x - pw) * 0.5), MARGIN, pw, vp.y - MARGIN * 2.0)
	var p := _panel_rect

	# The scrim first, so the panel's own 90% lands on a known dark value and
	# not on whatever happened to be behind it. The world keeps rendering: this
	# is a dim, not a curtain.
	ci.draw_rect(Rect2(Vector2.ZERO, vp), COL_SCRIM, true)
	ci.draw_style_box(_box(COL_PANEL, RADIUS, COL_BORDER), p)

	var head_y := p.position.y + HEADER_H
	var foot_y := p.end.y - FOOTER_H
	ci.draw_line(Vector2(p.position.x + 1.0, head_y), Vector2(p.end.x - 1.0, head_y),
			COL_BORDER, 1.0)
	ci.draw_line(Vector2(p.position.x + 1.0, foot_y), Vector2(p.end.x - 1.0, foot_y),
			COL_BORDER, 1.0)
	ci.draw_line(Vector2(p.position.x + TAB_W, head_y + 1.0),
			Vector2(p.position.x + TAB_W, foot_y - 1.0), COL_BORDER, 1.0)

	# Title. The one piece of 18 px type on the panel, in the bold.
	var base := p.position.y + (HEADER_H + SIZE_TITLE) * 0.5 - 1.0
	UiFont.draw_text(ci, "HOW TO PLAY", Vector2(p.position.x + PAD + 4.0, base),
			SIZE_TITLE, COL_TEXT, UiFont.BOLD)
	_draw_hints(ci, [[keys_for("help"), "Close"], ["Esc", "Close"],
			["Wheel", "Scroll"]], p.end.x - PAD - 4.0, base)

	_draw_tabs(ci, p, head_y, foot_y)

	# Footer: the one thing about this screen a player might not expect.
	var fy := foot_y + (FOOTER_H + SIZE_SMALL) * 0.5 - 1.0
	UiFont.draw_text(ci, "Nothing pauses while this is open — whatever you "
			+ "dropped is still falling.",
			Vector2(p.position.x + PAD + 4.0, fy), SIZE_SMALL, COL_DIM)
	var right := "%s  %d of %d" % [String(SECTION_LABEL[_section]),
			SECTIONS.find(_section) + 1, SECTIONS.size()]
	UiFont.draw_text(ci, right,
			Vector2(p.end.x - PAD - 4.0 - UiFont.measure(right, SIZE_SMALL), fy),
			SIZE_SMALL, COL_FAINT)

	# The body is a child Control so it can clip; place it, then let it draw.
	_body_rect = Rect2(p.position.x + TAB_W + PAD, head_y + PAD,
			p.size.x - TAB_W - PAD * 3.0, foot_y - head_y - PAD * 2.0)
	_body.position = _body_rect.position
	_body.size = _body_rect.size
	_body.queue_redraw()


func _draw_tabs(ci: CanvasItem, p: Rect2, head_y: float, _foot_y: float) -> void:
	_tab_rects.clear()
	var y := head_y + PAD
	for entry in SECTIONS:
		var id := String(entry)
		var r := Rect2(p.position.x + PAD * 0.5, y, TAB_W - PAD, TAB_ROW_H)
		_tab_rects.append({"id": id, "rect": r})
		var on := id == _section
		if on:
			ci.draw_style_box(_box(COL_TILE, RADIUS_SMALL), r)
			# §8: "the active ... highlighted in beam blue". A 4 px solid bar,
			# the same shape the spawn menu marks its active tab with.
			ci.draw_rect(Rect2(r.position.x, r.position.y + 4.0, 4.0, r.size.y - 8.0),
					COL_ACCENT, true)
		UiFont.draw_text(ci, String(SECTION_LABEL[id]),
				Vector2(r.position.x + 16.0, r.position.y + (r.size.y + SIZE_BODY) * 0.5 - 1.0),
				SIZE_BODY, COL_ACCENT if on else COL_DIM,
				UiFont.BOLD if on else UiFont.REGULAR)
		y += TAB_ROW_H + 2.0

	# What the four sections are for, under them, so the column is not dead
	# slate and so a reader knows where to go without clicking all four.
	y += 14.0
	ci.draw_line(Vector2(p.position.x + PAD * 0.5, y),
			Vector2(p.position.x + TAB_W - PAD * 0.5, y), COL_BORDER, 1.0)
	y += 20.0
	UiFont.draw_text(ci, "IF YOU READ ONE", Vector2(p.position.x + PAD, y),
			SIZE_SMALL, COL_FAINT, UiFont.BOLD)
	y += 20.0
	# THE COUNT IS COUNTED, like the one at the head of the Gestures section and
	# for the same reason: this sentence said "six" for as long as there were
	# six, the seventh gesture landed with the alignment wave, and the manual's
	# own advice about itself was then wrong by one.
	for line in UiFont.wrap("Read Gestures. It is the %d things that are not "
			% GESTURES.size()
			+ "guessable, and most of them look like bugs until you know.",
			SIZE_SMALL, TAB_W - PAD * 2.0):
		UiFont.draw_text(ci, line, Vector2(p.position.x + PAD, y), SIZE_SMALL, COL_DIM)
		y += UiFont.line_step(SIZE_SMALL)

	# THE OTHER DOOR. A manual is READING; the tutorial is DOING, and the player
	# this wave exists for asked for both in the same breath ("there should be a
	# tutorial on how to use things actually"). Outlined rather than filled,
	# like the spawn menu's "How to play" row and for the same reason: it is the
	# one row in this column that does not change what you are reading — it
	# takes you somewhere else.
	#
	# UNDER THE BLURB, NOT AT THE FOOT OF THE COLUMN, and that is a measured
	# constraint rather than a taste one: `ui_help.gd` samples bare panel slate
	# at (panel.x + 100, panel.end.y - 90) to prove §8's `#2b2e33`, and a row
	# anchored to the foot lands in that 14 px patch and turns it into a tile.
	# The check is right and the row moved.
	y += 16.0
	var ty := y
	_tutorial_rect = Rect2(p.position.x + PAD * 0.5, ty, TAB_W - PAD, TUTORIAL_H)
	ci.draw_style_box(_box(Color(COL_TILE, 0.35), RADIUS_SMALL, COL_ACCENT),
			_tutorial_rect)
	UiFont.draw_text(ci, "Start the tutorial",
			Vector2(_tutorial_rect.position.x + 12.0,
					_tutorial_rect.position.y + (TUTORIAL_H + SIZE_BODY) * 0.5 - 1.0),
			SIZE_BODY, COL_ACCENT, UiFont.BOLD)
	var tk := keys_for("tutorial")
	if tk != "":
		UiFont.draw_text(ci, tk,
				Vector2(_tutorial_rect.end.x - 10.0 - UiFont.measure(tk, SIZE_SMALL),
						_tutorial_rect.position.y + (TUTORIAL_H + SIZE_SMALL) * 0.5 - 1.0),
				SIZE_SMALL, COL_DIM)


func _draw_hints(ci: CanvasItem, pairs: Array, right: float, y: float) -> void:
	const GAP_IN := 6.0
	const GAP_OUT := 20.0
	var total := 0.0
	for pair in pairs:
		total += UiFont.measure("[%s]" % pair[0], SIZE_SMALL, UiFont.BOLD) + GAP_IN \
				+ UiFont.measure(String(pair[1]), SIZE_SMALL) + GAP_OUT
	var x := right - (total - GAP_OUT)
	for pair in pairs:
		x = UiFont.draw_text(ci, "[%s]" % pair[0], Vector2(x, y), SIZE_SMALL,
				COL_ACCENT, UiFont.BOLD)
		x += GAP_IN
		x = UiFont.draw_text(ci, String(pair[1]), Vector2(x, y), SIZE_SMALL, COL_DIM)
		x += GAP_OUT


func _draw_body(ci: CanvasItem) -> void:
	_content_h = _run(ci, _body.size.x, -_scroll)
	_draw_scrollbar(ci)


## ONE PASS lays the content out AND draws it. Called with a null CanvasItem it
## only measures, which is how the scrollbar knows the content height without a
## second copy of the layout arithmetic to get out of step.
func _run(ci: CanvasItem, w: float, y0: float) -> float:
	var y := y0
	# Capped, not the full body width: see MAX_MEASURE.
	var text_w: float = minf(w - 18.0, MAX_MEASURE)
	for entry in _blocks():
		var b: Dictionary = entry
		match String(b.get("kind", "p")):
			"gap":
				y += 12.0
			"h":
				y += 10.0
				if ci != null:
					UiFont.draw_text(ci, String(b["text"]), Vector2(0.0, y + SIZE_TITLE),
							SIZE_TITLE, COL_TEXT, UiFont.BOLD)
				y += SIZE_TITLE + 12.0
			"p":
				var col: Color = COL_FAINT if bool(b.get("dim", false)) else COL_DIM
				for line in UiFont.wrap(String(b["text"]), SIZE_BODY, text_w):
					if ci != null:
						UiFont.draw_text(ci, line, Vector2(0.0, y + SIZE_BODY),
								SIZE_BODY, col)
					y += UiFont.line_step(SIZE_BODY)
				y += 4.0
			"key":
				y = _row_key(ci, b, y, text_w)
			"term":
				y = _row_term(ci, b, y, text_w)
			"step":
				y = _row_step(ci, b, y, text_w)
	return y - y0


## A control row: the key on a chip, the sentence beside it. The chip is a solid
## patch of §3's accent wash rather than a glyph, because §8 asks for words and
## not for a legend, and because a key you can see the edges of reads as a key.
func _row_key(ci: CanvasItem, b: Dictionary, y: float, w: float) -> float:
	var keys := String(b["keys"])
	var lines := UiFont.wrap(String(b["text"]), SIZE_BODY, w - KEY_COL)
	var h: float = maxf(CHIP_H + 4.0, float(lines.size()) * UiFont.line_step(SIZE_BODY) + 4.0)
	if ci != null and keys != "":
		var cw: float = minf(KEY_COL - 12.0,
				UiFont.measure(keys, SIZE_SMALL, UiFont.BOLD) + 14.0)
		var chip := Rect2(0.0, y + 1.0, cw, CHIP_H)
		ci.draw_style_box(_box(COL_CHIP, 3, COL_ACCENT), chip)
		UiFont.draw_text(ci, keys, Vector2(7.0, chip.position.y + (CHIP_H + SIZE_SMALL) * 0.5 - 1.0),
				SIZE_SMALL, COL_ACCENT, UiFont.BOLD)
	if ci != null:
		var ty := y
		var col: Color = COL_WARN if bool(b.get("warn", false)) else COL_TEXT
		for line in lines:
			UiFont.draw_text(ci, line, Vector2(KEY_COL, ty + SIZE_BODY), SIZE_BODY, col)
			ty += UiFont.line_step(SIZE_BODY)
	return y + h + 5.0


## A tool row: the name in the bold, the sentence under it. Not a chip column —
## a tool's name is a word, not a key, and putting it in a key chip would say
## the wrong thing.
func _row_term(ci: CanvasItem, b: Dictionary, y: float, w: float) -> float:
	if ci != null:
		UiFont.draw_text(ci, String(b["term"]), Vector2(0.0, y + SIZE_BODY),
				SIZE_BODY, COL_ACCENT, UiFont.BOLD)
	y += UiFont.line_step(SIZE_BODY)
	var col: Color = COL_WARN if bool(b.get("warn", false)) else COL_DIM
	for line in UiFont.wrap(String(b["text"]), SIZE_BODY, w - 18.0):
		if ci != null:
			UiFont.draw_text(ci, line, Vector2(18.0, y + SIZE_BODY), SIZE_BODY, col)
		y += UiFont.line_step(SIZE_BODY)
	return y + 9.0


func _row_step(ci: CanvasItem, b: Dictionary, y: float, w: float) -> float:
	var n := "%d" % int(b["n"])
	if ci != null:
		var chip := Rect2(0.0, y + 1.0, CHIP_H + 4.0, CHIP_H)
		ci.draw_style_box(_box(COL_CHIP, 3, COL_ACCENT), chip)
		var nw := UiFont.measure(n, SIZE_SMALL, UiFont.BOLD)
		UiFont.draw_text(ci, n, Vector2(chip.position.x + (chip.size.x - nw) * 0.5,
				chip.position.y + (CHIP_H + SIZE_SMALL) * 0.5 - 1.0),
				SIZE_SMALL, COL_ACCENT, UiFont.BOLD)
	var x := CHIP_H + 18.0
	var ty := y
	for line in UiFont.wrap(String(b["text"]), SIZE_BODY, w - x):
		if ci != null:
			UiFont.draw_text(ci, line, Vector2(x, ty + SIZE_BODY), SIZE_BODY, COL_TEXT)
		ty += UiFont.line_step(SIZE_BODY)
	return maxf(ty, y + CHIP_H + 2.0) + 7.0


func _draw_scrollbar(ci: CanvasItem) -> void:
	var view := _body.size.y
	if _content_h <= view:
		return
	var x := _body.size.x - 4.0
	ci.draw_rect(Rect2(x, 0.0, 4.0, view), COL_WELL, true)
	var f: float = clampf(view / _content_h, 0.06, 1.0)
	var t: float = clampf(_scroll / maxf(1.0, _content_h - view), 0.0, 1.0)
	var hh := view * f
	ci.draw_rect(Rect2(x, (view - hh) * t, 4.0, hh), COL_ACCENT, true)


func _box(fill: Color, radius: int, border: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = fill
	b.corner_radius_top_left = radius
	b.corner_radius_top_right = radius
	b.corner_radius_bottom_left = radius
	b.corner_radius_bottom_right = radius
	if border.a > 0.0:
		b.border_color = border
		b.set_border_width_all(1)
	return b
