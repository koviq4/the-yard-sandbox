extends Control
class_name GripCrosshair

## THE GRIP BEAM'S CROSSHAIR — ART_DIRECTION.md §8: "crosshair dot (swaps to a
## small grab icon when the beam latches)", drawn in the bible's UI colours, and
## the brief's one extra requirement on top: it DILATES slightly when the thing
## under it can actually be grabbed.
##
## Three states, and you can tell them apart without reading a label:
##
##   nothing grabbable   a plain dot
##   grabbable           the dot swells and four ticks fan out around it,
##                       in beam blue (#3db8f2, §3's "UI accent - matches the beam")
##   latched             the ticks close in, square up, and a thin ring appears:
##                       the "grab icon" §8 asks for
##
## WHY IT IS DRAWN AND NOT A TEXTURE. Hard pipeline rule 1 says every asset comes
## from a re-runnable script; a crosshair is four arcs and a dot, so the drawing
## code IS the script and there is no PNG to regenerate or drift. It also means
## the dilation is continuous rather than a two-frame sprite swap.
##
## LEGIBILITY. This sits over a saturated blue sky at the top of the frame and
## over warm grey concrete at the bottom, so the dot is drawn on a dark halo
## (§3's HUD slate #2b2e33) - without it the white dot vanishes into a cloud.
##
## The tool owns this node; nothing else drives it. GripBeam.show_hud(false) hides
## it for the scenarios whose job is to measure world pixels - see the comment on
## GripBeam.show_hud().

const COL_DOT := Color8(232, 234, 237)      ## §3 UI text
const COL_HALO := Color8(43, 46, 51, 150)   ## §3 HUD panel slate, semi
const COL_BEAM := Color8(61, 184, 242)      ## §3 UI accent / Grip Beam

const DOT_R := 2.0                          ## px, resting
const DOT_GROW := 1.3                       ## px added at full dilation
const TICK_LEN := 3.2
const TICK_W := 1.7
const HOVER_R := 5.6                        ## tick inner radius when hovering
const LATCH_R := 3.6                        ## ...and when latched: it closes in
const RING_R := 7.4
const RATE := 9.0                           ## how fast the dilation animates, 1/s
## How fast the dot slides to a new focus point, px/s. See set_focus().
const FOCUS_RATE := 2200.0

var _dilate := 0.0    ## 0 = nothing grabbable under the crosshair, 1 = something is
var _latch := 0.0     ## 0 = empty-handed, 1 = holding
var _focus := Vector2(-1.0, -1.0)   ## where the aim ray lands on screen, px


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## THE DOT IS DRAWN WHERE THE RAY ACTUALLY LANDS, NOT AT SCREEN CENTRE.
##
## In FIRST person those are the same pixel and always were: the aim ray starts
## at the camera and runs along its forward, so it projects to the exact centre.
## In THIRD person they are not. The camera hangs off the head on a shoulder
## offset while the ray still starts at the HEAD (`Player.aim_origin()`, which
## `camera_views` asserts is identical in both views), so a dot pinned to the
## centre points at something the beam will not grab — 12 degrees out at the old
## 0.62 m shoulder, and the offset had to grow TWICE for the avatar to stop
## standing in front of the prop you are carrying and then to stop standing on
## the bottom edge of the frame (0.62 -> 1.25 -> 1.85 m; see Player.TP_SHOULDER
## and tests/scenarios/tp_camera_tune.gd). Measured on the same crate in
## `camera_views` 3b, a centre-pinned dot is **141 px** wrong at the shipped
## camera where it was 91 px at the one before it, so the honest dot is worth
## MORE now, not less — and `camera_views` holds it to 0.0 px of the ray's own
## landing point at nine pitches from -89 to +89.
##
## So GripBeam hands over the world point its own ray hit and the dot is drawn on
## that point's projection. "The prop goes where the crosshair is" then survives
## the camera move instead of being paid for by it — and it is a stronger claim
## than before, because the dot is now on the pixel the ray hits at whatever
## distance rather than being right only at infinity.
##
## It SLIDES rather than jumping: sweeping the aim off a near crate and onto the
## far wall moves the landing point several degrees, and a dot that teleports
## there reads as a glitch. FOCUS_RATE is fast enough to keep up with ordinary
## aiming and slow enough to look like a laser dot rather than a cut.
func set_focus(screen_px: Vector2, delta: float) -> void:
	if _focus.x < 0.0:
		_focus = screen_px       # first frame: no slide, just be right
	else:
		var step := FOCUS_RATE * delta
		_focus = Vector2(move_toward(_focus.x, screen_px.x, step),
				move_toward(_focus.y, screen_px.y, step))
	queue_redraw()


## Driven once a frame by GripBeam. `held` implies grabbable, so the dot stays
## swollen while you carry something.
func set_state(hover: bool, held: bool, delta: float) -> void:
	var d0 := _dilate
	var l0 := _latch
	_dilate = move_toward(_dilate, 1.0 if (hover or held) else 0.0, RATE * delta)
	_latch = move_toward(_latch, 1.0 if held else 0.0, RATE * delta)
	if not is_equal_approx(d0, _dilate) or not is_equal_approx(l0, _latch):
		queue_redraw()


## Where the dot is actually being drawn, in pixels. `camera_views` reads this
## rather than trusting the value that was pushed in, because the dot SLIDES.
func focus_px() -> Vector2:
	return _focus if _focus.x >= 0.0 else size * 0.5


func _draw() -> void:
	var c := _focus if _focus.x >= 0.0 else size * 0.5
	var r := DOT_R + DOT_GROW * _dilate

	# The dot, on its dark halo so it survives both sky and concrete.
	draw_circle(c, r + 1.4, COL_HALO, true, -1.0, true)
	draw_circle(c, r, COL_DOT, true, -1.0, true)

	if _dilate <= 0.01:
		return

	# Four ticks. They fan out at 45 degrees while you are merely pointing at
	# something and square up onto the axes as the beam latches, so "aiming at a
	# prop" and "holding a prop" are different shapes and not just different sizes.
	var inner: float = lerpf(HOVER_R, LATCH_R, _latch)
	var a0: float = lerpf(PI * 0.25, 0.0, _latch)
	var col := Color(COL_BEAM, _dilate)
	for i in 4:
		var a: float = a0 + float(i) * PI * 0.5
		var dir := Vector2(cos(a), sin(a))
		draw_line(c + dir * inner, c + dir * (inner + TICK_LEN), col, TICK_W, true)

	# The latched ring - the "grab icon".
	if _latch > 0.01:
		draw_arc(c, RING_R, 0.0, TAU, 28, Color(COL_BEAM, _latch * 0.85), 1.4, true)
