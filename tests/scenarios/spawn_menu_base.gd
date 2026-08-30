extends Scenario
class_name SpawnMenuScenario

## Shared plumbing for the spawn-menu scenarios, in the spirit of
## tests/scenarios/tool_base.gd.
##
## The one thing worth explaining: `Scenario.click()` puts every synthesized
## click at the centre of the screen, which is exactly right for a tool that
## fires down the crosshair and useless for a menu, where the whole question is
## WHICH tile you hit. `click_at()` below drives the real GUI the way a mouse
## does — a motion event to the point first, so the Control under it takes mouse
## focus and its hover state updates, then press and release at the same point.
##
## Nothing here reaches into the menu to make something happen. The only methods
## it calls on SpawnMenu are geometry questions (`tile_rect`, `tool_rect`,
## `reveal`) — where on the screen is the thing a player would click. The
## clicking itself always goes through Input, so a menu that draws a tile it
## cannot actually be clicked on still fails.

func menu() -> SpawnMenu:
	var scene := _tree.current_scene
	if scene == null:
		return null
	return scene.get_node_or_null("SpawnMenu") as SpawnMenu


func player() -> Player:
	var scene := _tree.current_scene
	return scene.get_node_or_null("Player") as Player if scene != null else null


func manager() -> ToolManager:
	for n in _tree.get_nodes_in_group("tool_manager"):
		return n as ToolManager
	return null


func screen() -> Vector2:
	return _tree.root.get_visible_rect().size


# ------------------------------------------------------------- the mouse ----
func move_to(pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.relative = Vector2.ZERO
	e.screen_relative = Vector2.ZERO
	Input.parse_input_event(e)
	await _tree.process_frame


func click_at(pos: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	await move_to(pos)
	await frames(1)
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		Input.parse_input_event(e)
		await _tree.process_frame
	await frames(1)


## A click of a mouse button with the menu SHUT — the placement gesture. Goes
## through Input like everything else here, so a place-mode that did not really
## take the button would let the click through to the tool belt and be caught.
func world_click(button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = pressed
		e.position = screen() * 0.5
		e.global_position = e.position
		Input.parse_input_event(e)
		await _tree.process_frame
	await frames(2)


## Press, drag through `steps` points, release. The settings sliders need this;
## a slider you can only click the ends of is not a slider.
func drag(from: Vector2, to: Vector2, steps: int = 6) -> void:
	await move_to(from)
	var d := InputEventMouseButton.new()
	d.button_index = MOUSE_BUTTON_LEFT
	d.pressed = true
	d.position = from
	d.global_position = from
	Input.parse_input_event(d)
	await _tree.process_frame
	for i in steps:
		await move_to(from.lerp(to, float(i + 1) / float(steps)))
	var u := InputEventMouseButton.new()
	u.button_index = MOUSE_BUTTON_LEFT
	u.pressed = false
	u.position = to
	u.global_position = to
	Input.parse_input_event(u)
	await _tree.process_frame


# ---------------------------------------------------------- the keyboard ----
## Hold Q long enough that releasing it closes the menu (the press-and-hold
## gesture), then release.
##
## THE 0.45 s THIS USED TO WAIT IS NO LONGER A HOLD. `SpawnMenu.STICKY_HOLD` was
## 0.28 s, which is inside the duration of an ordinary deliberate key press —
## which is precisely the bug this wave was sent to fix — and it is 0.70 s now.
## A synthesized event never carries `echo`, so this fallback is the only signal
## the menu gets from a scenario and the wait has to clear it. Derived from the
## constant rather than typed, so a future tuning move cannot silently turn every
## "hold" in the suite back into a tap.
func hold_q_open() -> void:
	await key(KEY_Q, true)
	await wait(SpawnMenu.STICKY_HOLD + 0.25)


func release_q() -> void:
	await key(KEY_Q, false)
	await frames(3)


## The tap gesture: the menu sticks open so you can type into the filter.
func tap_q() -> void:
	await key(KEY_Q, true)
	await frames(2)
	await key(KEY_Q, false)
	await frames(2)


## Real typed characters. `Scenario.key()` never sets `unicode`, so it cannot
## drive a text field; the filter box reads the same `unicode` field a physical
## keyboard fills in.
func type_text(text: String) -> void:
	for i in text.length():
		var c := text[i]
		for pressed in [true, false]:
			var e := InputEventKey.new()
			e.keycode = c.to_upper().unicode_at(0) as Key
			e.physical_keycode = e.keycode
			e.unicode = c.unicode_at(0)
			e.pressed = pressed
			Input.parse_input_event(e)
			await _tree.process_frame


# ------------------------------------------------------------ pixel tools ---
## The mean colour of a wxh patch, read off a real captured frame.
static func patch(img: Image, at: Vector2i, w: int = 6, h: int = 6) -> Color:
	var r := 0.0
	var g := 0.0
	var b := 0.0
	var n := 0
	for y in range(at.y, mini(at.y + h, img.get_height())):
		for x in range(at.x, mini(at.x + w, img.get_width())):
			var c := img.get_pixel(x, y)
			r += c.r
			g += c.g
			b += c.b
			n += 1
	if n == 0:
		return Color.BLACK
	return Color(r / n, g / n, b / n)


## Distance in 0-255 units between two colours, max channel.
static func chan_dist(a: Color, b: Color) -> float:
	return maxf(maxf(absf(a.r - b.r), absf(a.g - b.g)), absf(a.b - b.b)) * 255.0


static func hex(c: Color) -> String:
	return "#%02x%02x%02x" % [int(round(c.r * 255.0)), int(round(c.g * 255.0)),
			int(round(c.b * 255.0))]


## Grab a frame without writing a png. `shot()` is for the record; this is for
## the checks that measure.
func frame() -> Image:
	await _tree.process_frame
	await RenderingServer.frame_post_draw
	return _tree.root.get_texture().get_image()
