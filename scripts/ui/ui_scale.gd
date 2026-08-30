extends RefCounted
class_name UiScale

## THE ONE PLACE THE UI'S SIZE IS DECIDED.
##
## The player who paid for this wave said the panels are too small to read while
## playing, and they are right: every surface in this game was laid out in
## `StrokeFont` cap heights back when the HUD was the only thing on the screen,
## and §8's 18 / 14 / 12 px are small type on a 1280x720 window seen from sofa
## distance — the contextual hint line and the door chips are 12 px, which is
## the size of a footnote.
##
## =====================================================================
##  WHY THIS IS A CONSTANT AND NOT A TRANSFORM
## =====================================================================
##
## The obvious way to make a UI bigger in Godot is to scale the CanvasLayer, or
## to turn on the window's `content_scale_factor`. Both were rejected, and for
## reasons that are specific to this project rather than general taste:
##
##   * A CANVAS TRANSFORM SCALES THE RASTERISED GLYPH. `UiFont` draws through a
##     real `FontFile`, which caches one rasterisation per INTEGER px size; a
##     1.25x canvas transform takes 12 px art and stretches it, and
##     `tests/scenarios/ui_font.gd` measures exactly the thing that ruins —
##     stems that reach full colour and counters that do not fill in. Scaling
##     the NUMBER instead means the face is re-rasterised at 15 px and is
##     crisper than it was before, not softer.
##   * `content_scale_factor` MOVES THE MOUSE. Godot transforms input through
##     the same stretch, and `Player._unhandled_input` and `GripBeam` both read
##     `InputEventMouseMotion.relative` — so turning it on would divide the look
##     sensitivity of the whole game by the UI's scale factor, and every
##     scenario that drives the camera by pixels would be measuring a different
##     game. The UI's size is not allowed to be a gameplay change.
##
## So the scale is applied where the layout is DECLARED. Every type size, pad,
## row height, panel width, chip and hit-target in `scripts/ui/` is declared as
## a base number times `F`, at its `const`, and every use site — drawing,
## measurement, hit-testing, the rect accessors the scenarios click through —
## follows for free because it was already derived from those constants.
##
## =====================================================================
##  WHAT DOES *NOT* SCALE, AND WHY
## =====================================================================
##
##   * **The inset from the screen edge.** A bigger UI must not sit further from
##     the edge — and on the two panels that already fill the window (the manual
##     and the spawn menu) that inset is precisely the room the bigger type
##     needs. `MARGIN` stays where it is in every file.
##   * **Corner radii and border weights.** §8 fixes them and the brief keeps
##     them fixed: a 6 px corner is a 6 px corner at any type size, and a
##     hairline rule that grew to 1.25 px would land on a half pixel.
##   * **Anything measured in metres, seconds or newtons.** This file is about
##     pixels.
##
## =====================================================================
##  THE THREE SIZES
## =====================================================================
##
## §8's type ladder is three sizes and no fourth, and it is expressed in CAP
## HEIGHTS because that is the contract `UiFont.draw_text()` takes (see its
## header). The base triple is unchanged; `F` moves all three together, so the
## ladder keeps its ratios and the hierarchy still reads.
##
##     base    13.0 / 10.1 /  8.6  ->  18 / 14 / 12 px
##     at 1.25 16.25 / 12.63 / 10.75 -> 23 / 18 / 15 px
##
## `tests/scenarios/ui_font.gd` asserts the conversion on the pixels, and
## `tests/scenarios/ui_help.gd` asserts that the surfaces use these three and
## no fourth.

## The factor. One number, and the only one to change to resize the whole UI.
##
## 1.25 was chosen by looking at real frames at 1280x720 and 1600x900, not
## calculated: it is the smallest step that makes the in-play hint line and the
## door chips read at a glance (12 px -> 15 px) while leaving the 31-tool belt
## room to lay out in two columns inside a 720 px window. Anything past ~1.35
## and the spawn menu's grid drops below three tiles across at 720p.
const F := 1.25

## §8's three sizes, as the cap heights the whole UI is laid out in.
const BASE_TITLE := 13.0        ## §8's 18 px
const BASE_BODY := 10.1         ## §8's 14 px
const BASE_SMALL := 8.6         ## §8's 12 px

const TITLE := BASE_TITLE * F
const BODY := BASE_BODY * F
const SMALL := BASE_SMALL * F


## A base pixel figure at the UI's scale. For the handful of places that want a
## scaled number inline rather than at a `const` — a box that has to hold a line
## of type, a gap that has to grow with it.
static func s(v: float) -> float:
	return v * F


## ...and one rounded to a whole pixel, for a rect that must land on the grid.
static func px(v: float) -> float:
	return roundf(v * F)


## The three sizes, largest first. A scenario asserts that every surface's type
## ladder IS this one.
static func ladder() -> PackedFloat32Array:
	return PackedFloat32Array([TITLE, BODY, SMALL])
