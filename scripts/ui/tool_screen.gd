extends Control
class_name ToolScreen

## THE MULTI-TOOL'S READOUT — §5, "a boxy handheld with a live screen texture
## that names the active tool". Rendered into a 256x128 SubViewport and hung on
## the `viewmodel_multitool_screen` quad, so the name on the device and the name
## on the HUD are the same string from the same source and cannot disagree.
##
## It is a small industrial LCD, so it is drawn like one: a dark slate field,
## a rule under a small header, the tool name filling the width, and the active
## setting on the bottom line. Set in `UiFont` — §8's shipped geometric sans —
## like everything else this game draws: a device screen in a different face
## from the HUD two inches away from it would read as a bug, not as a device.
##
## COLOURS are §3's UI set exactly: panel `#2b2e33`, text `#e8eaed`, accent
## `#3db8f2`. The screen is UNSHADED in the material, so what is drawn here is
## what the player sees — no value on it may approach #ffffff (hard rule 4), and
## `#e8eaed` at 232/255 is the brightest thing on it by design.

const W := 256
const H := 128

const COL_BG := Color8(31, 33, 38)          ## §2.4's darkest permitted value
const COL_FIELD := Color8(43, 46, 51)       ## §3 HUD panel slate
const COL_TEXT := Color8(232, 234, 237)     ## §3 UI text
const COL_DIM := Color8(232, 234, 237, 130)
const COL_ACCENT := Color8(61, 184, 242)    ## §3 UI accent

var _name := ""
var _setting := ""
var _flash := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(W, H)
	size = Vector2(W, H)


func set_readout(tool_name: String, setting: String, flash: float) -> void:
	if tool_name == _name and setting == _setting and is_equal_approx(flash, _flash):
		return
	_name = tool_name
	_setting = setting
	_flash = clampf(flash, 0.0, 1.0)
	queue_redraw()


func readout_name() -> String:
	return _name

func readout_setting() -> String:
	return _setting


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(W, H)), COL_BG, true)
	draw_rect(Rect2(Vector2(6, 6), Vector2(W - 12, H - 12)), COL_FIELD, true)

	# Header + rule. The header names the device, so a player who has never seen
	# the tool before knows what they are holding as well as what mode it is in.
	UiFont.draw_text(self, "MULTI-TOOL", Vector2(16, 30), 11.0, COL_DIM, UiFont.BOLD)
	draw_rect(Rect2(Vector2(16, 38), Vector2(W - 32, 2.0)),
			Color(COL_ACCENT, 0.55 + 0.45 * _flash), true)

	# The name, shrunk to fit rather than clipped: "BALL SOCKET" is the longest
	# label the six construction tools produce and the eight to come will not be
	# shorter.
	var size := 30.0
	while size > 12.0 and UiFont.measure(_name, size, UiFont.BOLD) > float(W - 34):
		size -= 1.0
	UiFont.draw_text(self, _name, Vector2(17, 38.0 + 14.0 + size), size, COL_TEXT,
			UiFont.BOLD)

	if _setting != "":
		UiFont.draw_text(self, _setting, Vector2(17, H - 18), 10.5, COL_ACCENT)
