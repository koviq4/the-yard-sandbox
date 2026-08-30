extends Control
class_name ToolHud

## §8's "active-tool name bottom-right" and its "contextual key hints
## bottom-left", which is why this draws TWO panels and not one. The first pass
## put the hint under the name in the right-hand panel; §8 names both corners
## explicitly and a HUD that puts the key hints in the wrong one is a HUD a
## critic reads as somebody else's.
##
## Drawn, not assembled from Labels, for the same reason the crosshair is: this
## is a HUD, not a form, and every rect on it is computed from the text it
## holds. The type is `UiFont` — §8's shipped geometric sans — with the tool
## name in the BOLD and its setting and hint in the regular, so the three lines
## of this HUD rank without three different sizes.
##
## WHAT IT SHOWS, and why each line earns its pixels:
##   TOOL NAME   bottom right. Which of the fourteen tools is in your hands. §8.
##   SETTING     under the name. The active tool's first setting and its value,
##               so "- / =" have visible feedback. The spawn menu wave renders
##               the full list.
##   HINT        bottom LEFT. What the next click does. A two-click tool that has
##               taken your first click MUST say so somewhere you are looking -
##               hard rule 6 again, in text this time.
##   DOORS       a rule under the setting, and then the two or three keys that
##               open everything else: the manual, the controls card, the guided
##               tutorial. ALWAYS DRAWN, in every session, beside the one panel a
##               player is already looking at to see which tool is in their hand.
##
## WHY THE DOORS ARE HERE AND NOT IN A CORNER OF THEIR OWN. The player who paid
## for this wave said "I have no clue what to press" about a game that had a
## four-page manual on a key the whole time. A key nobody is told about is a key
## that does not exist, and §8 has no free corner left - bindings top left, tool
## name bottom right, hints bottom left, toasts. So the doors ride along with
## the panel that is already the answer to "what am I holding": three chips, 12
## px, dim, in the corner your eye goes to anyway. Their key names come off the
## live InputMap through `KeyNames`, never typed - see that file's header for
## why the call does not go to `HelpScreen`.
##
## COLOURS ARE §3, EXACTLY: panel `#2b2e33` at 90%, text `#e8eaed`, accent
## `#3db8f2` (the same blue as the beam and the crosshair, which is the point -
## §8 calls it "UI accent/selection ... matches the beam").
##
## The accent bar flashes wide for half a second when you switch tools. That is
## not decoration: switching is the one HUD event that happens while you are
## looking at the middle of the screen, and a panel that only changes its text
## in the corner is a panel you do not notice changing.

const COL_PANEL := Color8(43, 46, 51, 230)     ## §3 HUD panel #2b2e33 @ 90%
const COL_TEXT := Color8(232, 234, 237)        ## §3 UI text
const COL_DIM := Color8(232, 234, 237, 150)
const COL_ACCENT := Color8(61, 184, 242)       ## §3 UI accent / Grip Beam

const MARGIN := 18.0        ## px from the screen edge
const PAD := 12.0 * UiScale.F
const NAME_SIZE := 15.0 * UiScale.F
const LINE_SIZE := 9.5 * UiScale.F
const BAR_W := 3.0
const GAP := 9.0 * UiScale.F
const MIN_W := 150.0 * UiScale.F
const DOOR_SIZE := 8.6 * UiScale.F          ## §8's 12 px, as a cap height
const DOOR_GAP_IN := 5.0 * UiScale.F        ## between a door's key and its word
const DOOR_GAP_OUT := 13.0 * UiScale.F      ## between one door and the next
const DOOR_RULE := 9.0 * UiScale.F          ## space above the hairline that separates them

## The three ways out of the game and into learning it, in the order a lost
## player wants them: what do I press (the card), what does everything do (the
## manual), show me (the tutorial). An action that is not bound is simply not
## drawn, so removing one from project.godot removes it from the HUD rather
## than printing a chip with no key on it.
const DOORS := [["controls", "Controls"], ["help", "Manual"],
		["tutorial", "Tutorial"]]

var _name := ""
var _hint := ""
var _setting := ""
var _flash := 0.0
var _panel: StyleBoxFlat


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel = StyleBoxFlat.new()
	_panel.bg_color = COL_PANEL
	_panel.corner_radius_top_left = 4
	_panel.corner_radius_top_right = 4
	_panel.corner_radius_bottom_left = 4
	_panel.corner_radius_bottom_right = 4


## Driven once a frame by ToolManager. `flash` runs 1 -> 0 after a tool switch.
func set_tool(tool_name: String, hint: String, setting: String, flash: float) -> void:
	var dirty := tool_name != _name or hint != _hint or setting != _setting \
			or not is_equal_approx(flash, _flash)
	_name = tool_name
	_hint = hint
	_setting = setting
	_flash = clampf(flash, 0.0, 1.0)
	if dirty:
		queue_redraw()


## What the panel is showing right now. tests/scenarios/tool_framework.gd reads
## these rather than trusting that the code which sets them ran.
func shown_name() -> String:
	return _name

func shown_setting() -> String:
	return _setting

func shown_hint() -> String:
	return _hint


func _draw() -> void:
	if _name == "":
		return
	# The VIEWPORT's rect, not our own: this Control is created in code under a
	# CanvasLayer, and a Control whose rect has not been laid out yet is 0x0,
	# which puts the panels off the top-left corner of the screen where nobody
	# will ever see them. The viewport rect is correct from the first frame.
	var vp := get_viewport_rect().size
	_draw_tool_panel(vp)
	_draw_hint_panel(vp)


## The doors that are actually bound right now, as [key, word] pairs.
## Scenarios read this rather than trusting that the code which drew it ran.
func doors() -> Array:
	var out: Array = []
	for entry in DOORS:
		var pair: Array = entry
		var k := KeyNames.first_key_for(String(pair[0]))
		if k != "":
			out.append([k, String(pair[1])])
	return out


func _doors_width(list: Array) -> float:
	var total := 0.0
	for pair in list:
		total += UiFont.measure(String(pair[0]), DOOR_SIZE, UiFont.BOLD) \
				+ DOOR_GAP_IN + UiFont.measure(String(pair[1]), DOOR_SIZE) \
				+ DOOR_GAP_OUT
	return maxf(0.0, total - DOOR_GAP_OUT)


## Bottom right: the active tool, its setting, and the way out (§8).
func _draw_tool_panel(vp: Vector2) -> void:
	var has_setting := _setting != ""
	var door_list := doors()
	var w := maxf(MIN_W, UiFont.measure(_name, NAME_SIZE, UiFont.BOLD))
	if has_setting:
		w = maxf(w, UiFont.measure(_setting, LINE_SIZE))
	w = maxf(w, _doors_width(door_list))
	w += PAD * 2.0 + BAR_W + GAP
	var h := PAD * 2.0 + NAME_SIZE + (LINE_SIZE + 7.0 if has_setting else 0.0)
	if not door_list.is_empty():
		h += DOOR_RULE + 8.0 + DOOR_SIZE
	var r := Rect2(vp.x - MARGIN - w, vp.y - MARGIN - h, w, h)
	draw_style_box(_panel, r)

	# The accent bar down the left edge, which grows for the switch flash.
	var bar_h: float = r.size.y - PAD * 0.8
	var grow: float = 1.0 + 1.6 * _flash
	draw_rect(Rect2(r.position.x + PAD * 0.55,
			r.position.y + (r.size.y - bar_h) * 0.5,
			BAR_W * grow, bar_h),
			Color(COL_ACCENT, 0.55 + 0.45 * _flash), true)

	var x := r.position.x + PAD + BAR_W + GAP
	var y := r.position.y + PAD + NAME_SIZE
	UiFont.draw_text(self, _name, Vector2(x, y), NAME_SIZE, COL_TEXT, UiFont.BOLD)
	if has_setting:
		y += LINE_SIZE + 7.0
		UiFont.draw_text(self, _setting, Vector2(x, y), LINE_SIZE, COL_ACCENT)
	if door_list.is_empty():
		return
	# A hairline, so the doors read as a separate register from the tool's own
	# state rather than as a third line about the tool.
	var ry := y + DOOR_RULE
	draw_line(Vector2(x, ry), Vector2(r.end.x - PAD, ry), Color(COL_DIM, 0.30), 1.0)
	var dy := ry + 8.0 + DOOR_SIZE
	var dx := x
	for pair in door_list:
		dx = UiFont.draw_text(self, String(pair[0]), Vector2(dx, dy),
				DOOR_SIZE, COL_ACCENT, UiFont.BOLD)
		dx += DOOR_GAP_IN
		dx = UiFont.draw_text(self, String(pair[1]), Vector2(dx, dy),
				DOOR_SIZE, COL_DIM)
		dx += DOOR_GAP_OUT


## Bottom left: what the next click does (§8's "contextual key hints").
func _draw_hint_panel(vp: Vector2) -> void:
	if _hint == "":
		return
	var hint := UiFont.sentence(_hint)
	var w := UiFont.measure(hint, LINE_SIZE) + PAD * 2.0
	var h := PAD * 1.5 + LINE_SIZE
	var r := Rect2(MARGIN, vp.y - MARGIN - h, w, h)
	draw_style_box(_panel, r)
	UiFont.draw_text(self, hint,
			Vector2(r.position.x + PAD, r.position.y + PAD * 0.75 + LINE_SIZE),
			LINE_SIZE, COL_DIM)
