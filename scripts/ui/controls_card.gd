extends Node
class_name ControlsCard

## THE CONTROLS CARD — the answer to "I have no clue what to press".
##
##   +--------------------------------------+
##   |  NEW HERE?                           |   <- only on a first launch
##   |  Nothing is hidden. These are the    |
##   |  keys; [T] walks you through one     |
##   |  machine, start to finish.           |
##   +--------------------------------------+
##   |  CONTROLS                            |
##   |  [W A S D]  Walk                     |
##   |  [Mouse]    Look around              |
##   |  [Q]        Tap it: the spawn menu   |
##   |  ...                                 |
##   |  [H]        The full manual          |
##   |  [T]        Guided tutorial          |
##   +--------------------------------------+
##   |  [K] hides this. Press it any time.  |
##   +--------------------------------------+
##
## =====================================================================
##  WHY THIS EXISTS, WHEN THERE IS ALREADY A MANUAL
## =====================================================================
##
## `HelpScreen` is a good manual and it was invisible: it is four pages behind a
## key nobody had been told about. The player who paid for this wave said both
## halves of the problem out loud — "put the controls somewhere so I know what
## to press", and "there should be a tutorial". Three things follow from that,
## and this file is two of them:
##
##   1. A NEW PLAYER MUST NOT HAVE TO BE TOLD. So on a launch where this game
##      has never been dismissed before, the card comes up on its own, with a
##      greeting band naming the two doors (the manual, and the tutorial). It is
##      the first thing on the screen and it cannot be missed.
##   2. THE REFERENCE HAS TO BE GLANCEABLE WHILE PLAYING. The manual takes the
##      mouse and covers the middle of the screen; you cannot read it and hold a
##      crate at the same time. This is twelve rows down the right-hand edge, it
##      never takes the mouse, and the world is untouched behind it.
##   3. ...and it must go away and come back. One key (`controls`, K as
##      shipped) toggles it, the card says so in its own footer, and dismissing
##      it writes a marker so it does not greet a returning player again.
##
## The third thing is `scripts/ui/tutorial.gd`.
##
## =====================================================================
##  NOTHING ON THIS CARD IS TYPED
## =====================================================================
##
## Same rule as the manual, for the same reason: every key here is read from the
## live InputMap through `KeyNames`, or from the CONSTANT the owning script
## branches on (`SpawnMenu.KEY_OPEN`, `GripBeam.KEY_SNAP/KEY_ROTATE/
## KEY_UNFREEZE`). Rebind `undo` and this card says the new key on the next
## frame. `tests/scenarios/tutorial.gd` re-derives every row straight from the
## InputMap and fails on any disagreement.
##
## The only literals are "Mouse" and "Wheel", which are not in the input map at
## all — `Player._unhandled_input` reads `InputEventMouseMotion` and
## `ToolManager._unhandled_input` reads the wheel buttons directly. They are
## the two rows a rebind cannot move.
##
## =====================================================================
##  §8, AND WHAT IT DOES NOT DO
## =====================================================================
##
## Slate `#2b2e33` at 90% with one grey border and 6 px corners, text `#e8eaed`,
## key chips and the two doors in the beam's `#3db8f2`, §8's 18/14/12 as the cap
## heights the rest of this UI is laid out in, and `UiFont` for every glyph.
##
## It is drawn down the RIGHT EDGE, vertically centred. §8 spends all four
## corners already — bindings top left, tool name bottom right, contextual hints
## bottom left, toasts — so a fifth panel that wanted a corner would have to
## take one. The right edge between the corners is the space §8 leaves, and it
## is where a reference wants to be anyway: out of the crosshair, out of the
## line of the thing you are carrying, and readable without moving your eyes off
## the middle of the screen.
##
## THE GAME NEVER PAUSES and this card never takes the mouse: `MOUSE_FILTER_IGNORE`
## on the Control, no `get_tree().paused`, no `release_mouse()`. You can read it
## while carrying a crate, which is the entire point of it not being the manual.

const GROUP := "controls_card"

# =====================================================================
#  the palette — §3, and nothing else
# =====================================================================
const COL_PANEL := Color8(43, 46, 51, 230)      ## §3 HUD/UI panel #2b2e33 @ 90%
const COL_BORDER := Color8(63, 67, 74)
const COL_TEXT := Color8(232, 234, 237)         ## §3 UI text #e8eaed
const COL_DIM := Color8(232, 234, 237, 175)
const COL_FAINT := Color8(232, 234, 237, 105)
const COL_ACCENT := Color8(61, 184, 242)        ## §3 UI accent/selection #3db8f2
const COL_CHIP := Color8(61, 184, 242, 38)
const COL_GREET := Color8(61, 184, 242, 28)

# =====================================================================
#  type — §8's 18 / 14 / 12, as cap heights (see ui_font.gd)
# =====================================================================
const SIZE_TITLE := UiScale.TITLE
const SIZE_BODY := UiScale.BODY
const SIZE_SMALL := UiScale.SMALL

# =====================================================================
#  layout
# =====================================================================
const MARGIN := 18.0            ## the tool HUD's margin, so the chrome lines up
const PAD := 14.0 * UiScale.F
const RADIUS := 6
const RADIUS_SMALL := 3
## WIDE ENOUGH FOR THE LONGEST SENTENCE ON IT, MEASURED. "Hold to pick a prop
## up, or fire the tool" is 39 characters and the face sets it at ~247 px at
## §8's 12 px, so the text column has to clear that or the card overflows its
## own border — which is exactly what the first frame of it did.
## `tests/scenarios/ui_help.gd` measures every row against the column it is
## drawn in, so a sentence added later cannot quietly run off the edge again.
const WIDTH := 372.0 * UiScale.F
const KEY_COL := 88.0 * UiScale.F           ## the key-chip column
const CHIP_H := 18.0 * UiScale.F
const ROW_H := 23.0 * UiScale.F
const ROW_PAD := 6.0 * UiScale.F            ## added to a row that had to wrap
const HEAD_H := 26.0 * UiScale.F
const FOOT_H := 26.0 * UiScale.F
## Clearance kept above the bottom-right tool panel, which is ~78 px tall with a
## setting line on it. The card is centred; on a short window it slides up.
const TOOL_PANEL_CLEAR := 96.0 * UiScale.F

## Where the "have they seen this" marker lives. A file rather than a setting so
## that deleting it — which is what a fresh install looks like — is the only
## thing needed to get the greeting back, and so `tests/scenarios/tutorial.gd`
## can drive the real first-launch path instead of a flag that only it sets.
const SEEN_PATH := "user://yard_seen_controls.cfg"

signal opened()
signal closed()

var _layer: CanvasLayer
var _card: Control

var _open := false
var _greet := false
var _allowed := true
var _rows_cache: Array = []


class Region extends Control:
	var draw_fn: Callable
	func _draw() -> void:
		if draw_fn.is_valid():
			draw_fn.call(self)


func _ready() -> void:
	add_to_group(GROUP)
	# The same overlay switch every other surface this game draws answers, so
	# the scenarios that measure world pixels get a frame with none of it in.
	add_to_group("tool_overlay")
	_layer = CanvasLayer.new()
	_layer.name = "ControlsCardLayer"
	# Above the tool HUD (9) and below the crosshair (10): a reference down the
	# right edge must never be drawn over the dot you aim with.
	_layer.layer = 8
	add_child(_layer)

	_card = Region.new()
	_card.name = "Card"
	(_card as Region).draw_fn = _draw_card
	_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	# IGNORE, not STOP. This is a HUD, not a panel: it must not swallow the
	# button-up that tells the Grip Beam to put a crate down, and it must not
	# take the mouse away from the game while you read it.
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_card)
	_layer.visible = false

	# THE FIRST-LAUNCH GREETING, through the real decision. Gated on not being
	# under a scenario so that 104 scripted tests do not each open a panel they
	# never asked for; `boot_greeting()` itself is the whole decision and a
	# scenario calls it directly, which is why the gate is one line here and not
	# a branch inside the thing being tested.
	if Harness.scenario_name == "":
		boot_greeting()


# =====================================================================
#  first launch
# =====================================================================
## Has this game ever had its controls card dismissed?
static func first_run_pending() -> bool:
	return not FileAccess.file_exists(SEEN_PATH)


## Remember that they have seen it. Called when the card is dismissed and when
## either of the two doors on it is actually used — a player who has opened the
## manual does not need to be greeted again.
static func mark_seen() -> void:
	var c := ConfigFile.new()
	c.set_value("ui", "seen_controls", true)
	c.save(SEEN_PATH)


## For a scenario that needs the first launch back. Nothing in the game calls it.
static func forget_seen() -> void:
	if FileAccess.file_exists(SEEN_PATH):
		DirAccess.remove_absolute(SEEN_PATH)


## THE BOOT DECISION, in one function, so the thing a scenario drives is the
## thing the game runs. Returns true if it put the greeting up.
func boot_greeting() -> bool:
	if not first_run_pending():
		return false
	open(true)
	return _open


# =====================================================================
#  open / close
# =====================================================================
func is_open() -> bool:
	return _open

## Is the greeting band up? It is only ever up on a launch that has never
## dismissed the card.
func is_greeting() -> bool:
	return _open and _greet


func open(greet: bool = false) -> void:
	if not _allowed:
		return
	_greet = greet
	if _open:
		_card.queue_redraw()
		return
	_open = true
	_layer.visible = true
	_card.queue_redraw()
	opened.emit()


func close() -> void:
	if not _open:
		return
	_open = false
	_greet = false
	_layer.visible = false
	# Dismissing it is the act that says "I have seen this".
	mark_seen()
	closed.emit()


func toggle() -> void:
	if _open:
		close()
	else:
		open(false)


## ToolManager.set_overlays_visible() reaches this through `tool_overlay`.
func set_allowed(on: bool) -> void:
	_allowed = on
	if _layer != null:
		_layer.visible = on and _open


func panel_rect() -> Rect2:
	return _panel_rect


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("controls"):
		toggle()
		get_viewport().set_input_as_handled()


# =====================================================================
#  THE ROWS — every one of them read from the running game
# =====================================================================
## [{keys, text, door}]. `door` marks the two rows that lead somewhere else, so
## they can be drawn in the accent: they are the reason a new player who finds
## this card finds everything else.
func rows() -> Array:
	var out: Array = []
	out.append(_row(KeyNames.chord_of(["move_forward", "move_left",
			"move_back", "move_right"]), "Walk"))
	# The two rows a rebind cannot move: the game reads raw mouse motion and raw
	# wheel buttons, not actions. See the header.
	out.append(_row("Mouse", "Look around"))
	out.append(_row(KeyNames.code_name(SpawnMenu.KEY_OPEN),
			"Tap it: props, tools, saves"))
	out.append(_row(KeyNames.mouse_short(MOUSE_BUTTON_LEFT),
			"Hold to pick a prop up, or fire the tool"))
	out.append(_row("Wheel", "Push what you hold away, pull it in"))
	out.append(_row(KeyNames.mouse_short(MOUSE_BUTTON_RIGHT),
			"Freeze it, in mid-air"))
	out.append(_row(KeyNames.code_name(GripBeam.KEY_UNFREEZE),
			"Unfreeze whatever you point at"))
	out.append(_row("%s+%s" % [KeyNames.code_name(GripBeam.KEY_SNAP),
			KeyNames.code_name(GripBeam.KEY_ROTATE)],
			"Turn what you hold, square to the world"))
	out.append(_row(KeyNames.chord_of(["tool_prev", "tool_next"]),
			"Change tool"))
	out.append(_row(KeyNames.first_key_for("undo"), "Undo the last thing you made"))
	out.append(_row(KeyNames.first_key_for("help"), "The full manual", true))
	out.append(_row(KeyNames.first_key_for("tutorial"),
			"Teach me: build a cart, step by step", true))
	return out


static func _row(keys: String, text: String, door: bool = false) -> Dictionary:
	return {"keys": keys, "text": text, "door": door}


## What the footer says, live — the card has to name its own key or it is a
## panel you cannot get back.
func footer_text() -> String:
	var k := KeyNames.first_key_for("controls")
	if k == "":
		return "This card has no key bound to it."
	return "%s hides this, and brings it back." % k


func greeting_lines() -> PackedStringArray:
	return PackedStringArray([
		"Nothing here is hidden behind a menu. These are the keys.",
		"%s opens the full manual. %s teaches you a machine." % [
			KeyNames.first_key_for("help"), KeyNames.first_key_for("tutorial")],
	])


# =====================================================================
#  drawing
# =====================================================================
var _panel_rect := Rect2()


func _draw_card(ci: CanvasItem) -> void:
	var vp := ci.get_viewport_rect().size
	var rs := rows()
	_rows_cache = rs

	var greet_h := 0.0
	var greet_lines := PackedStringArray()
	if _greet:
		for line in greeting_lines():
			for wrapped in UiFont.wrap(line, SIZE_SMALL, WIDTH - PAD * 2.0):
				greet_lines.append(wrapped)
		greet_h = 12.0 + SIZE_TITLE + 10.0 \
				+ float(greet_lines.size()) * UiFont.line_step(SIZE_SMALL) + 12.0

	var rows_h := 0.0
	for entry in rs:
		rows_h += _row_height(entry)
	var h := PAD + greet_h + HEAD_H + rows_h + FOOT_H + PAD * 0.5
	var x := vp.x - MARGIN - WIDTH
	var y: float = roundf((vp.y - h) * 0.5)
	# Centred, unless centring would put it over the bottom-right tool panel on
	# a short window, in which case it slides up until it clears.
	y = minf(y, vp.y - MARGIN - TOOL_PANEL_CLEAR - h)
	y = maxf(y, MARGIN)
	_panel_rect = Rect2(x, y, WIDTH, h)
	ci.draw_style_box(_box(COL_PANEL, RADIUS, COL_BORDER), _panel_rect)

	var cy := y + PAD

	if _greet:
		var band := Rect2(x + PAD * 0.5, cy - 4.0, WIDTH - PAD, greet_h)
		ci.draw_style_box(_box(COL_GREET, RADIUS_SMALL, COL_ACCENT), band)
		cy += 8.0
		UiFont.draw_text(ci, "NEW HERE?", Vector2(x + PAD, cy + SIZE_TITLE),
				SIZE_TITLE, COL_ACCENT, UiFont.BOLD)
		cy += SIZE_TITLE + 10.0
		for line in greet_lines:
			UiFont.draw_text(ci, line, Vector2(x + PAD, cy + SIZE_SMALL),
					SIZE_SMALL, COL_DIM)
			cy += UiFont.line_step(SIZE_SMALL)
		cy += 14.0

	UiFont.draw_text(ci, "CONTROLS", Vector2(x + PAD, cy + SIZE_SMALL),
			SIZE_SMALL, COL_FAINT, UiFont.BOLD)
	cy += HEAD_H

	for entry in rs:
		var r: Dictionary = entry
		_draw_row(ci, r, x, cy)
		cy += _row_height(r)

	cy += 4.0
	ci.draw_line(Vector2(x + PAD, cy), Vector2(x + WIDTH - PAD, cy), COL_BORDER, 1.0)
	cy += 8.0
	UiFont.draw_text(ci, footer_text(), Vector2(x + PAD, cy + SIZE_SMALL),
			SIZE_SMALL, COL_FAINT)


## The width a row's sentence has to fit in. A scenario asks the same question.
func text_width() -> float:
	return WIDTH - PAD * 2.0 - KEY_COL


## The lines a row's sentence breaks into. One, for every sentence on the card
## as it stands; the wrap is here so that the card grows a row rather than
## spilling over its own border if a later sentence is longer.
func row_lines(r: Dictionary) -> PackedStringArray:
	return UiFont.wrap(String(r["text"]), SIZE_SMALL, text_width())


func _row_height(r: Dictionary) -> float:
	var n := row_lines(r).size()
	if n <= 1:
		return ROW_H
	return float(n) * UiFont.line_step(SIZE_SMALL) + ROW_PAD


func _draw_row(ci: CanvasItem, r: Dictionary, x: float, y: float) -> void:
	var keys := String(r["keys"])
	var door := bool(r["door"])
	if keys != "":
		var cw: float = minf(KEY_COL - 10.0,
				UiFont.measure(keys, SIZE_SMALL, UiFont.BOLD) + 14.0)
		var chip := Rect2(x + PAD, y + (ROW_H - CHIP_H) * 0.5, cw, CHIP_H)
		ci.draw_style_box(_box(COL_CHIP, RADIUS_SMALL, COL_ACCENT), chip)
		UiFont.draw_text(ci, keys,
				Vector2(chip.position.x + 7.0,
						chip.position.y + (CHIP_H + SIZE_SMALL) * 0.5 - 1.0),
				SIZE_SMALL, COL_ACCENT, UiFont.BOLD)
	# The two doors are set in the second WEIGHT rather than a fourth size —
	# §8's hierarchy rule, and the same trick the manual's tab column uses.
	var lines := row_lines(r)
	var ty := y + (ROW_H + SIZE_SMALL) * 0.5 - 1.0
	if lines.size() > 1:
		ty = y + SIZE_SMALL + 2.0
	for line in lines:
		UiFont.draw_text(ci, line, Vector2(x + PAD + KEY_COL, ty), SIZE_SMALL,
				COL_TEXT if door else COL_DIM,
				UiFont.BOLD if door else UiFont.REGULAR)
		ty += UiFont.line_step(SIZE_SMALL)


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
