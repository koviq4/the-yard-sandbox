extends Node
class_name EnvPanel

## THE ENVIRONMENT PANEL (O, or F4, and a row in the spawn menu's tab column).
##
##   +-------------------------------------------------------------+
##   |  THE ENVIRONMENT                              [O]   close   |
##   +-------------------------------------------------------------+
##   |  TIME OF DAY                            12:00   Noon        |
##   |  [Dawn] [Morning] [Noon] [Afternoon] [Dusk] [Night]         |
##   |  |------------------O--------------------------------|      |
##   |  The sun is 55.0 deg up ... crisp shadows, noon light.      |
##   |  WEATHER                                                    |
##   |  [Clear] [Overcast] [Fog] [Rain]                            |
##   |  The bible's sky: puffy flat-bottomed clouds ...            |
##   |  GRAVITY                                                    |
##   |  [Earth] [Moon] [Zero] [Heavy]                              |
##   |  9.8 m/s^2. A crate dropped 10 m lands in 1.43 s ...        |
##   +-------------------------------------------------------------+
##   |  [ Reset to the bible's noon ]   Z does not undo this.      |
##   +-------------------------------------------------------------+
##
## =====================================================================
##  NOTHING ON IT IS A COPY
## =====================================================================
##
## Same rule as `HelpScreen` and `ControlsCard`, and for the same reason a wave
## found four false statements in the manual by EXECUTING it: every string on
## this panel is derived at draw time from the thing it describes.
##
##   the clock, the sun angle   `YardEnv.clock_text()`, `sun_elevation_deg()`,
##                              `sun_azimuth_deg()` — read off the same arc that
##                              positions the light, not off a table
##   which chip is lit          `YardEnv.time_preset()` / `.weather` /
##                              `WorldGravity.preset`, live
##   the gravity read-out       `WorldGravity.world_g()` and `player_g()`, and
##                              the fall time is `sqrt(2h/g)` computed, not typed
##   the key in the corner      the live InputMap through `KeyNames`
##   whether Reset is offered   `YardEnv.is_default()`
##
## `lines()` returns everything the panel says, so `environment.gd` can assert
## the sentences against the live state rather than against a screenshot.
##
## =====================================================================
##  THE GAME NEVER PAUSES, AND Z DOES NOT UNDO THIS
## =====================================================================
##
## `get_tree().paused` is not touched here, exactly as in the manual and the
## spawn menu: a crate you dropped is still falling while you move the sun.
##
## And the environment is deliberately NOT on the undo stack. `Sandbox`'s Z is a
## CONSTRUCTION history — "the last thing you MADE" — and `sandbox_state.gd`'s
## own header draws the line this follows: a slot is "a description of the
## WORLD, not of the session". The tool in your hands, the view you are in and
## the tool's settings are all off the stack for the same reason. If weather
## were on it, a player who nudged the sun and then built five things would have
## to press Z six times to get their build back, and the sixth press would be a
## surprise. The environment has a better answer than a hidden one: an explicit
## Reset, on this panel, which puts every axis back to the bible's noon in one
## click. **The footer says so**, because a rule the player cannot see is a bug.
## `environment.gd` asserts both halves: Z after a weather change undoes the
## SPAWN and leaves the weather, and X clears the props and leaves the weather.

const GROUP := "env_panel"

# =====================================================================
#  the palette — §3, and nothing else
# =====================================================================
const COL_PANEL := Color8(43, 46, 51, 230)      ## §3 HUD/UI panel #2b2e33 @ 90%
const COL_SCRIM := Color8(31, 33, 38, 150)      ## §2.4 darkest value, behind it
const COL_BORDER := Color8(63, 67, 74)
const COL_TEXT := Color8(232, 234, 237)         ## §3 UI text #e8eaed
const COL_DIM := Color8(232, 234, 237, 175)
const COL_FAINT := Color8(232, 234, 237, 100)
const COL_ACCENT := Color8(61, 184, 242)        ## §3 UI accent/selection #3db8f2
const COL_CHIP := Color8(54, 58, 65, 235)
const COL_CHIP_HOT := Color8(66, 71, 79, 245)
const COL_CHIP_ON := Color8(61, 184, 242, 46)
const COL_WELL := Color8(34, 36, 41, 210)

# =====================================================================
#  type — §8's 18 / 14 / 12, as cap heights (see ui_font.gd)
# =====================================================================
const SIZE_TITLE := UiScale.TITLE
const SIZE_BODY := UiScale.BODY
const SIZE_SMALL := UiScale.SMALL

# =====================================================================
#  layout
# =====================================================================
const WIDTH := 596.0 * UiScale.F
const PAD := 18.0 * UiScale.F
const RADIUS := 6
const RADIUS_SMALL := 4
const HEADER_H := 46.0 * UiScale.F
const SECTION_GAP := 16.0 * UiScale.F
const HEAD_H := 24.0 * UiScale.F
const CHIP_H := 26.0 * UiScale.F
const CHIP_GAP := 7.0 * UiScale.F
const CHIP_PAD := 13.0 * UiScale.F
const TRACK_H := 6.0 * UiScale.F
const SLIDER_H := 26.0 * UiScale.F
const KNOB_W := 9.0 * UiScale.F
const FOOT_H := 44.0 * UiScale.F
## The footer sits on its OWN row under the Reset button rather than beside it.
## The first frame of this panel put them on one line and the sentence ran
## straight over the button — the same overflow `ui_help.gd` measures every row
## of the controls card against. `environment.gd` now measures both.
const FOOT_LINE_H := 20.0 * UiScale.F
const BUTTON_W := 210.0 * UiScale.F
const BUTTON_H := 28.0 * UiScale.F

signal opened()
signal closed()

var _layer: CanvasLayer
var _chrome: Control

var _open := false
var _allowed := true
var _dragging := false

var _player: Player = null
var _manager: ToolManager = null
var _saved_yaw := 0.0
var _saved_pitch := 0.0
var _settle := 0

var _panel_rect := Rect2()
var _slider_rect := Rect2()
var _reset_rect := Rect2()
var _footer_rect := Rect2()
var _chips: Array = []              ## [{section, id, rect}]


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
	_layer.name = "EnvPanelLayer"
	# The manual's 11: this is a panel you read and click, not something you aim
	# past, so it goes over the crosshair.
	_layer.layer = 11
	add_child(_layer)

	_chrome = Region.new()
	_chrome.name = "Chrome"
	(_chrome as Region).draw_fn = _draw_panel
	(_chrome as Region).input_fn = _panel_input
	_chrome.set_anchors_preset(Control.PRESET_FULL_RECT)
	# STOP, not IGNORE — the trap spawn_menu.gd's header documents: a click on a
	# chip must not also reach ToolManager and fire the held tool into the yard.
	_chrome.mouse_filter = Control.MOUSE_FILTER_STOP
	_layer.add_child(_chrome)
	_layer.visible = false


# =====================================================================
#  open / close
# =====================================================================
func is_open() -> bool:
	return _open


func open() -> void:
	if _open or not _allowed:
		return
	_resolve()
	_open = true
	# A full-screen MOUSE_FILTER_STOP Control can swallow a tool's button-up and
	# leave the Grip Beam holding a crate it will never be told to drop.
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
	GripBeam.set_huds_visible(get_tree(), false)
	_layer.visible = true
	_chrome.queue_redraw()
	opened.emit()


func close() -> void:
	if not _open:
		return
	_open = false
	_dragging = false
	_layer.visible = false
	if _allowed:
		GripBeam.set_huds_visible(get_tree(), true)
	if _player != null:
		_player.capture_mouse()
		# Godot's transition out of MOUSE_MODE_CAPTURED and back delivers one
		# large relative motion, and it does not always arrive on this frame —
		# `help_screen.gd`'s close() carries the measurement. Same fix: write
		# the saved aim back for a few frames. `environment.gd` fails on a jump
		# of 0.0005 rad.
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


func _resolve() -> void:
	if _player == null or not is_instance_valid(_player):
		var list := get_tree().get_nodes_in_group("player")
		if list.is_empty():
			var found := get_tree().root.find_children("*", "Player", true, false)
			if not found.is_empty():
				_player = found[0] as Player
		else:
			_player = list[0] as Player
	if _manager == null or not is_instance_valid(_manager):
		var m := get_tree().get_nodes_in_group(ToolManager.GROUP)
		if not m.is_empty():
			_manager = m[0] as ToolManager


func _process(_delta: float) -> void:
	if _settle > 0 and _player != null:
		_player.set_look(_saved_yaw, _saved_pitch)
		_settle -= 1
	if _open:
		_chrome.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("environment"):
		toggle()
		get_viewport().set_input_as_handled()
	elif _open and event is InputEventKey and (event as InputEventKey).pressed \
			and (event as InputEventKey).keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


# =====================================================================
#  THE STATE — every line read from the thing it describes
# =====================================================================
func env() -> YardEnv:
	return YardEnv.of(get_tree())


func time_text() -> String:
	var e := env()
	if e == null:
		return ""
	var id := e.time_preset()
	var label: String = String(YardEnv.TIME_LABEL[id]) if id != "" else "-"
	return "%s   %s" % [e.clock_text(), label]


## The sentence under the time row. It names what a player can SEE — the sun's
## angle and where the light is coming from — because that is the thing the
## slider actually moves.
func time_blurb() -> String:
	var e := env()
	if e == null:
		return ""
	var elev := e.sun_elevation_deg()
	var az := e.sun_azimuth_deg()
	var side := "east" if az > 0.0 else "west"
	if e.is_night():
		return ("The sun is %.1f deg below the horizon. The moon is %.1f deg up "
				+ "and the shadows are its own.") % [-elev, e.light_elevation_deg()]
	return "The sun is %.1f deg up, %.1f deg %s of south." % [elev, absf(az), side]


func weather_blurb() -> String:
	var e := env()
	if e == null:
		return ""
	return String(YardEnv.WEATHER_BLURB.get(e.weather, ""))


## The width a sentence on this panel is set in.
func text_width() -> float:
	return WIDTH - PAD * 2.0


## The lines the weather sentence breaks into. The panel GROWS by however many
## there are rather than drawing the first and dropping the rest, which is what
## the first version did — "the buildings across the plaza lose" was the whole
## of a sentence that ends "their edges".
func weather_lines() -> PackedStringArray:
	return UiFont.wrap(weather_blurb(), SIZE_SMALL, text_width())


## The gravity read-out, computed rather than typed: `sqrt(2h/g)` for a 10 m
## drop, which is the number `environment.gd` measures against a real crate.
func gravity_blurb() -> String:
	var g := WorldGravity.world_g()
	if g <= 0.0:
		return "Zero. Nothing falls; a crate you let go of stays where you left it."
	var t := WorldGravity.fall_time(10.0)
	return "%.2f m/s2. A crate dropped 10 m lands in %.2f s. You fall at %.1f m/s2." \
			% [g, t, WorldGravity.player_g()]


func reset_text() -> String:
	return "Reset to the bible's noon"


func footer_text() -> String:
	var k := KeyNames.first_key_for("undo")
	if k == "":
		return "Reset puts every one of these back."
	return "%s does not undo this - Reset does. Nothing pauses while this is open." % k


## Everything the panel says, in draw order. A scenario asserts these against
## the live state instead of against a screenshot.
func lines() -> PackedStringArray:
	return PackedStringArray([
		"THE ENVIRONMENT", time_text(), time_blurb(),
		weather_blurb(), gravity_blurb(), reset_text(), footer_text(),
	])


# =====================================================================
#  where things are, so a scenario clicks real pixels
# =====================================================================
func chip_rect(section: String, id: String) -> Rect2:
	for c in _chips:
		if String(c["section"]) == section and String(c["id"]) == id:
			return c["rect"]
	return Rect2()


func slider_rect() -> Rect2:
	return _slider_rect


func reset_rect() -> Rect2:
	return _reset_rect


## Where the footer sentence is actually drawn, so a scenario can prove it does
## not sit on top of the Reset button. It did, in the first frame of this panel.
func footer_rect() -> Rect2:
	return _footer_rect


func panel_rect() -> Rect2:
	return _panel_rect


# =====================================================================
#  input
# =====================================================================
func _panel_input(event: InputEvent) -> void:
	var e := env()
	if e == null:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if not mb.pressed:
			_dragging = false
			return
		if _reset_rect.has_point(mb.position):
			e.reset()
			return
		for c in _chips:
			if not (c["rect"] as Rect2).has_point(mb.position):
				continue
			match String(c["section"]):
				"time": e.set_time_preset(String(c["id"]))
				"weather": e.set_weather(String(c["id"]))
				"gravity": e.set_gravity_preset(String(c["id"]))
			return
		if _slider_rect.has_point(mb.position):
			_dragging = true
			_scrub(mb.position.x)
	elif event is InputEventMouseMotion and _dragging:
		_scrub((event as InputEventMouseMotion).position.x)


func _scrub(x: float) -> void:
	var e := env()
	if e == null or _slider_rect.size.x <= 0.0:
		return
	var f := clampf((x - _slider_rect.position.x) / _slider_rect.size.x, 0.0, 1.0)
	# Quarter-hours. A continuous float would mean the slider can never be put
	# back on noon by hand, and noon is the one position that has to be exact.
	e.set_hour(roundf(f * 24.0 * 4.0) / 4.0)


# =====================================================================
#  drawing
# =====================================================================
func _draw_panel(ci: CanvasItem) -> void:
	var e := env()
	if e == null:
		return
	var vp := ci.get_viewport_rect().size
	ci.draw_rect(Rect2(Vector2.ZERO, vp), COL_SCRIM, true)
	_chips.clear()

	var wlines := weather_lines()
	var weather_h: float = maxf(1.0, float(wlines.size())) * UiFont.line_step(SIZE_SMALL)
	var h := HEADER_H \
			+ HEAD_H + CHIP_H + 8.0 + SLIDER_H + 6.0 + SIZE_SMALL + SECTION_GAP \
			+ HEAD_H + CHIP_H + 8.0 + weather_h + SECTION_GAP \
			+ HEAD_H + CHIP_H + 8.0 + SIZE_SMALL + SECTION_GAP \
			+ FOOT_H + FOOT_LINE_H + PAD
	var x := roundf((vp.x - WIDTH) * 0.5)
	var y := roundf((vp.y - h) * 0.5)
	_panel_rect = Rect2(x, y, WIDTH, h)
	ci.draw_style_box(_box(COL_PANEL, RADIUS, COL_BORDER), _panel_rect)

	# ------------------------------------------------------------- header ---
	var cy := y + PAD
	UiFont.draw_text(ci, "THE ENVIRONMENT", Vector2(x + PAD, cy + SIZE_TITLE),
			SIZE_TITLE, COL_TEXT, UiFont.BOLD)
	var k := KeyNames.first_key_for("environment")
	if k != "":
		var s := "%s  close" % k
		UiFont.draw_text(ci, s,
				Vector2(x + WIDTH - PAD - UiFont.measure(s, SIZE_SMALL), cy + SIZE_TITLE),
				SIZE_SMALL, COL_FAINT)
	cy += HEADER_H - PAD
	ci.draw_line(Vector2(x + PAD, cy), Vector2(x + WIDTH - PAD, cy), COL_BORDER, 1.0)
	cy += 12.0

	# -------------------------------------------------------- time of day ---
	_head(ci, "TIME OF DAY", x, cy, time_text())
	cy += HEAD_H
	var ids: Array = []
	for id in YardEnv.TIME_ORDER:
		ids.append([id, String(YardEnv.TIME_LABEL[id])])
	cy = _chip_row(ci, "time", ids, e.time_preset(), x, cy)
	cy += 8.0
	# The slider. Its track spans a whole day, and the tick under noon is drawn
	# because noon is the position the rest of this project is measured at.
	_slider_rect = Rect2(x + PAD, cy, WIDTH - PAD * 2.0, SLIDER_H)
	var ty := cy + (SLIDER_H - TRACK_H) * 0.5
	ci.draw_style_box(_box(COL_WELL, 3, COL_BORDER),
			Rect2(_slider_rect.position.x, ty, _slider_rect.size.x, TRACK_H))
	var noon_x := _slider_rect.position.x + _slider_rect.size.x * (YardEnv.NOON / 24.0)
	ci.draw_line(Vector2(noon_x, ty - 5.0), Vector2(noon_x, ty + TRACK_H + 5.0),
			COL_FAINT, 1.0)
	var kx := _slider_rect.position.x + _slider_rect.size.x * (e.hour / 24.0)
	ci.draw_style_box(_box(COL_ACCENT, 2),
			Rect2(kx - KNOB_W * 0.5, cy + 2.0, KNOB_W, SLIDER_H - 4.0))
	cy += SLIDER_H + 6.0
	UiFont.draw_text(ci, time_blurb(), Vector2(x + PAD, cy + SIZE_SMALL),
			SIZE_SMALL, COL_DIM)
	cy += SIZE_SMALL + SECTION_GAP

	# ------------------------------------------------------------ weather ---
	_head(ci, "WEATHER", x, cy, "")
	cy += HEAD_H
	ids = []
	for id in YardEnv.WEATHER_ORDER:
		ids.append([id, String(YardEnv.WEATHER_LABEL[id])])
	cy = _chip_row(ci, "weather", ids, e.weather, x, cy)
	cy += 8.0
	var wy := cy
	for line in wlines:
		UiFont.draw_text(ci, line, Vector2(x + PAD, wy + SIZE_SMALL), SIZE_SMALL, COL_DIM)
		wy += UiFont.line_step(SIZE_SMALL)
	cy += weather_h + SECTION_GAP

	# ------------------------------------------------------------ gravity ---
	_head(ci, "GRAVITY", x, cy, "")
	cy += HEAD_H
	ids = []
	for id in WorldGravity.PRESET_ORDER:
		ids.append([id, String(WorldGravity.PRESET_LABEL[id])])
	cy = _chip_row(ci, "gravity", ids, WorldGravity.preset, x, cy)
	cy += 8.0
	UiFont.draw_text(ci, gravity_blurb(), Vector2(x + PAD, cy + SIZE_SMALL),
			SIZE_SMALL, COL_DIM)
	cy += SIZE_SMALL + SECTION_GAP

	# --------------------------------------------------------------- foot ---
	ci.draw_line(Vector2(x + PAD, cy), Vector2(x + WIDTH - PAD, cy), COL_BORDER, 1.0)
	cy += 12.0
	_reset_rect = Rect2(x + PAD, cy, BUTTON_W, BUTTON_H)
	var at_default := e.is_default()
	var hot := _reset_rect.has_point(_chrome.get_local_mouse_position())
	ci.draw_style_box(_box(COL_CHIP_ON if hot and not at_default else COL_CHIP,
			RADIUS_SMALL, COL_BORDER if at_default else COL_ACCENT), _reset_rect)
	UiFont.draw_text(ci, reset_text(),
			Vector2(_reset_rect.position.x + 12.0,
					_reset_rect.position.y + (BUTTON_H + SIZE_SMALL) * 0.5 - 1.0),
			SIZE_SMALL, COL_FAINT if at_default else COL_ACCENT, UiFont.BOLD)
	var fb := _reset_rect.end.y + FOOT_LINE_H - 4.0
	_footer_rect = Rect2(x + PAD, fb - SIZE_SMALL,
			UiFont.measure(footer_text(), SIZE_SMALL), SIZE_SMALL)
	UiFont.draw_text(ci, footer_text(), Vector2(x + PAD, fb), SIZE_SMALL, COL_FAINT)


func _head(ci: CanvasItem, label: String, x: float, y: float, right: String) -> void:
	UiFont.draw_text(ci, label, Vector2(x + PAD, y + SIZE_SMALL), SIZE_SMALL,
			COL_FAINT, UiFont.BOLD)
	if right != "":
		UiFont.draw_text(ci, right,
				Vector2(x + WIDTH - PAD - UiFont.measure(right, SIZE_BODY, UiFont.BOLD),
						y + SIZE_SMALL),
				SIZE_BODY, COL_ACCENT, UiFont.BOLD)


## One row of chips. `on` is the id that is currently selected — read live by
## the caller, never remembered here.
func _chip_row(ci: CanvasItem, section: String, ids: Array, on: String,
		x: float, y: float) -> float:
	var cx := x + PAD
	var mouse := _chrome.get_local_mouse_position()
	for entry in ids:
		var id := String((entry as Array)[0])
		var label := String((entry as Array)[1])
		var w := UiFont.measure(label, SIZE_SMALL, UiFont.BOLD) + CHIP_PAD * 2.0
		var r := Rect2(cx, y, w, CHIP_H)
		var lit := id == on
		var hover := r.has_point(mouse)
		ci.draw_style_box(_box(COL_CHIP_ON if lit else (COL_CHIP_HOT if hover else COL_CHIP),
				RADIUS_SMALL, COL_ACCENT if lit else COL_BORDER), r)
		UiFont.draw_text(ci, label,
				Vector2(cx + CHIP_PAD, y + (CHIP_H + SIZE_SMALL) * 0.5 - 1.0),
				SIZE_SMALL, COL_ACCENT if lit else COL_DIM,
				UiFont.BOLD if lit else UiFont.REGULAR)
		_chips.append({"section": section, "id": id, "rect": r})
		cx += w + CHIP_GAP
	return y + CHIP_H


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


## The one panel in the tree. The spawn menu's row and any scenario find it here.
static func of(tree: SceneTree) -> EnvPanel:
	var list := tree.get_nodes_in_group(GROUP)
	return list[0] as EnvPanel if not list.is_empty() else null
