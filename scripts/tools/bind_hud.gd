extends Control
class_name BindHud

## THE BINDING PANEL — hard rule 6 applied to a wire.
##
## "If you can't SEE the state, it doesn't exist" is usually read as being about
## props, but a binding is a physics state too: four wheels and two thrusters
## answering to number keys is a machine whose entire control surface is
## invisible unless something draws it. Without this panel the only way to learn
## what key 3 does is to press key 3 and watch what moves — which on a cart with
## a stuck wheel is exactly the diagnosis you cannot make.
##
## So: one line per occupied slot, top-LEFT.
##
##     1  ▸  4 WHEELS
##     2  ▸  2 THRUSTERS
##     5  ▸  1 CHARGE
##
## The slot number sits in a square chip; the chip fills with §3's accent blue
## `#3db8f2` and the row's text goes to full white for as long as that slot is
## being driven, whether by the keyboard or by a button somebody walked into. A
## row that lights up when you press a key is the difference between "the cart
## is broken" and "that wheel is not on this key".
##
## WHY TOP-LEFT. §8 assigns bottom-right to the active tool, bottom-left to the
## contextual key hints and top-right to the undo/cleanup toasts. Top-left is
## the one corner the bible leaves free, and it is the right one anyway: this is
## persistent machine state, not a transient notification, and it belongs where
## it can be read without competing with the crosshair.
##
## Drawn with `UiFont` — §8's generated geometric sans — and §3's exact
## colours, like every other HUD surface in this project. The slot digit is set
## in the bold so a chip reads as a KEY at a glance and not as a word.

const COL_PANEL := Color8(43, 46, 51, 230)     ## §3 HUD panel #2b2e33 @ 90%
const COL_TEXT := Color8(232, 234, 237)        ## §3 UI text
const COL_DIM := Color8(232, 234, 237, 165)
const COL_ACCENT := Color8(61, 184, 242)       ## §3 UI accent / Grip Beam
const COL_CHIP := Color8(232, 234, 237, 40)

const MARGIN := 18.0
const PAD := 11.0 * UiScale.F
const ROW_H := 21.0 * UiScale.F
const TEXT_SIZE := 9.5 * UiScale.F
const TITLE_SIZE := 8.0 * UiScale.F
const CHIP := 15.0 * UiScale.F
const GAP := 10.0 * UiScale.F
const MIN_W := 138.0 * UiScale.F

## Plural forms. "1 WHEELS" reads like a bug in the HUD rather than a count.
const LABEL := {
	"wheel": ["wheel", "wheels"],
	"wheel_rev": ["wheel rev", "wheels rev"],
	"thruster": ["thruster", "thrusters"],
	"thruster_rev": ["thruster rev", "thrusters rev"],
	"wing": ["wing", "wings"],
	"wing_rev": ["wing rev", "wings rev"],
	"hover": ["hoverball up", "hoverballs up"],
	"hover_rev": ["hoverball down", "hoverballs down"],
	"charge": ["charge", "charges"],
	"button": ["button", "buttons"],
	## The Winch, which is the constraint wave's one actuator. Named by what the
	## key DOES rather than by the device, like the hoverball's two rows above:
	## "3 winches in" tells you what pressing 3 will do and "3 winches" does not.
	"winch": ["winch in", "winches in"],
	"winch_rev": ["winch out", "winches out"],
}

var _map: Dictionary = {}          ## slot -> {kind: count}
var _active: Dictionary = {}       ## slot -> true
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


## Driven once a frame by ToolBindings. Redraws only when something changed —
## this panel is static most of the time and a Control that queue_redraw()s every
## frame is a Control that costs a draw call every frame.
func set_state(map: Dictionary, active: Dictionary) -> void:
	if map == _map and active == _active:
		return
	_map = map.duplicate(true)
	_active = active.duplicate()
	queue_redraw()


## What the panel is showing. Scenarios read this rather than trusting that the
## code which set it ran.
func rows() -> Array:
	var slots: Array = _map.keys()
	slots.sort()
	var out: Array = []
	for s in slots:
		out.append("%d %s" % [s, _row_text(_map[s])])
	return out


func slot_lit(slot: int) -> bool:
	return _active.has(slot)


static func _row_text(kinds: Dictionary) -> String:
	var parts := PackedStringArray()
	var keys: Array = kinds.keys()
	keys.sort()
	for k in keys:
		var n := int(kinds[k])
		var names: Array = LABEL.get(k, [String(k), String(k) + "s"])
		parts.append("%d %s" % [n, names[0] if n == 1 else names[1]])
	return "  ".join(parts)


func _draw() -> void:
	if _map.is_empty():
		return
	var slots: Array = _map.keys()
	slots.sort()

	var w := MIN_W
	for s in slots:
		w = maxf(w, CHIP + GAP + UiFont.measure(_row_text(_map[s]), TEXT_SIZE) + PAD * 2.0)
	var h := PAD * 2.0 + TITLE_SIZE + 6.0 + ROW_H * slots.size()
	var r := Rect2(MARGIN, MARGIN, w, h)
	draw_style_box(_panel, r)

	UiFont.draw_text(self, "BINDINGS",
			Vector2(r.position.x + PAD, r.position.y + PAD + TITLE_SIZE),
			TITLE_SIZE, COL_DIM, UiFont.BOLD)

	var y := r.position.y + PAD + TITLE_SIZE + 6.0
	for s in slots:
		var lit: bool = _active.has(s)
		var chip := Rect2(r.position.x + PAD, y + (ROW_H - CHIP) * 0.5, CHIP, CHIP)
		draw_rect(chip, COL_ACCENT if lit else COL_CHIP, true)
		var digit := str(s)
		var dw := UiFont.measure(digit, TEXT_SIZE, UiFont.BOLD)
		UiFont.draw_text(self, digit,
				Vector2(chip.position.x + (CHIP - dw) * 0.5,
						chip.position.y + CHIP * 0.5 + TEXT_SIZE * 0.5),
				TEXT_SIZE, COL_PANEL if lit else COL_TEXT, UiFont.BOLD)
		UiFont.draw_text(self, _row_text(_map[s]),
				Vector2(chip.position.x + CHIP + GAP, y + ROW_H * 0.5 + TEXT_SIZE * 0.5),
				TEXT_SIZE, COL_TEXT if lit else COL_DIM)
		y += ROW_H
