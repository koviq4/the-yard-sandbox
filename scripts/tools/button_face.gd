extends Control
class_name ButtonFace

## THE NUMBER ON A BUTTON'S CAP. A 64x64 Control rendered once into a
## SubViewport and hung on a quad in front of the cap (see button_link.gd).
##
## Hard rule 6 again, and the case for it is the strongest of any HUD surface in
## the game: a bank of buttons wired to different slots is otherwise a row of
## identical lumps, and the player has to press each one to find out what it
## does. One glyph fixes that.
##
## Set in `UiFont` — §8's shipped geometric sans — in the BOLD, because at 64 px
## across a button cap this glyph has to read from across the plaza and the
## regular's pen is drawn for a 12 px label.

const COL_FACE := Color8(43, 46, 51)        ## §3 HUD panel slate
const COL_TEXT := Color8(242, 212, 61)      ## §3 Multi-Tool zap yellow

var _slot := 1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func set_slot(n: int) -> void:
	_slot = n
	queue_redraw()


func slot() -> int:
	return _slot


func _draw() -> void:
	# The SubViewport's own size, not this Control's: a Control created in code
	# has a 0x0 rect on its first frame, which is exactly the frame UPDATE_ONCE
	# renders. (The same trap tool_hud.gd's _draw() documents.)
	var vp := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vp), COL_FACE, true)
	var size := vp.y * 0.62
	var text := str(_slot)
	var w := UiFont.measure(text, size, UiFont.BOLD)
	UiFont.draw_text(self, text,
			Vector2((vp.x - w) * 0.5, vp.y * 0.5 + size * 0.5), size, COL_TEXT,
			UiFont.BOLD)
