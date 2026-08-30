extends Control
class_name CameraPip

## THE PICTURE-IN-PICTURE — what a placed camera is looking at, drawn in the
## corner of the screen in §8's slate-and-beam-blue system.
##
## ONE OF THESE EXISTS IN THE WHOLE GAME, however many cameras are placed, and
## `camera_link.gd` owns it. That is not an optimisation, it is the UX decision:
## see that file's header for why a picture-in-picture beats a view TOGGLE, and
## why only one camera at a time is live.
##
## §8 PLACEMENT. The HUD's tool panel is bottom-right, the hint line is
## bottom-left and the toasts stack top-right, so the feed goes TOP-LEFT, which
## is the one corner of this game's screen that has never had anything in it.
## The panel is §3's `#2b2e33` at 90%, the border is the beam blue that §8 gives
## to "active/selection", and the title is UI text at the HUD's own cap height.
##
## THE NAME IS `CameraPip` AND NOT `CameraFeed` FOR A FLAT REASON: Godot has a
## native `CameraFeed` (the CameraServer's webcam feed), and a `class_name` that
## collides with a native class is refused with "Class CameraFeed hides a native
## class" — which then cascades into `preload()` returning null and 919 lines of
## "Cannot call method 'new' on a null value" in the engine log.
##
## IT JOINS `ToolManager.OVERLAY_GROUP`, so `set_overlays_visible(false)` takes
## it out of the frame along with the HUD, the ghost and the viewmodels. Every
## scenario that measures WORLD pixels — `palette_audit`, `shadow_contact`,
## `critic_visual` — calls that, and a live camera feed pasted over the top left
## of the plaza would break all three.

const GROUP := "tool_overlay"

## The feed's size on screen. 16:9, and it is the SubViewport's own resolution
## scaled 1:1 so the picture is never resampled — see `camera_link.gd` for why
## the render target is small.
const FEED := Vector2(320.0, 180.0)
const MARGIN := 16.0
const BAR := 22.0 * UiScale.F                     ## the title strip above the picture
const PAD := 4.0

const SLATE := Color("#2b2e33")       ## §3 HUD panel
const ACCENT := Color("#3db8f2")      ## §3 UI accent / the beam
const TEXT := Color("#e8eaed")        ## §3 UI text
const TITLE_CAP := 9.5 * UiScale.F                ## the HUD's small cap height

var feed: Texture2D = null
var title := ""
var live := false

var _allowed := true
var _panel: StyleBoxFlat


func _ready() -> void:
	add_to_group(GROUP)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel = StyleBoxFlat.new()
	_panel.bg_color = Color(SLATE.r, SLATE.g, SLATE.b, 0.90)
	_panel.set_corner_radius_all(6)
	_panel.border_color = ACCENT
	_panel.set_border_width_all(2)
	visible = false


## `ToolManager._set_overlays()` calls this on everything in OVERLAY_GROUP.
func set_allowed(on: bool) -> void:
	_allowed = on
	_sync()


func show_feed(tex: Texture2D, name: String) -> void:
	feed = tex
	title = name
	live = tex != null
	_sync()
	queue_redraw()


func hide_feed() -> void:
	feed = null
	live = false
	_sync()
	queue_redraw()


func _sync() -> void:
	visible = live and _allowed


## The rectangle the picture occupies, in screen pixels. A scenario reads this
## rather than assuming the layout, and samples inside it to prove the feed is
## showing the right view.
func feed_rect() -> Rect2:
	return Rect2(Vector2(MARGIN + PAD, MARGIN + BAR), FEED)


func panel_rect() -> Rect2:
	return Rect2(Vector2(MARGIN, MARGIN),
			FEED + Vector2(PAD * 2.0, BAR + PAD))


func _process(_d: float) -> void:
	if live:
		queue_redraw()


func _draw() -> void:
	if not live or feed == null:
		return
	draw_style_box(_panel, panel_rect())
	var r := feed_rect()
	draw_texture_rect(feed, r, false)
	# A hairline round the picture itself, so the feed reads as a screen set
	# into the panel rather than as a hole cut in it.
	draw_rect(r.grow(1.0), Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.55), false, 1.0)
	UiFont.draw_text(self, title,
			Vector2(MARGIN + PAD + 2.0, MARGIN + BAR - 7.0), TITLE_CAP, TEXT)
	# The live dot, beam blue, at the right end of the title strip — the same
	# "this is on" tell the camera's own tally lamp carries in the world.
	draw_circle(Vector2(MARGIN + PAD + FEED.x - 8.0, MARGIN + BAR * 0.5 - 1.0),
			3.5, ACCENT)
