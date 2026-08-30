extends Control
class_name VehicleHud

## THE HUD OF THE MACHINE YOU ARE SITTING IN — and the reason the Grip Beam is
## not in the pilot's hands any more.
##
## The flight wave's own report named this its biggest remaining gap, in as many
## words: *"You fly an aeroplane while holding a gravity gun that eats the
## lower-right third of the cockpit, and the hint line still reads 'Beam box
## metal, 33 kg — hold LMB to grab'. Nothing in the HUD switches to a flying
## context."* Both halves are this file.
##
## WHAT IT DOES, THE MOMENT YOU SIT DOWN
## ---------------------------------------------------------------------------
##   1. STOWS THE TOOL. The viewmodel goes away (and with it the crosshair, which
##      is a reticle for a tool nobody is holding), the Multi-Tool's device goes
##      away, any weapon device goes away, and §8's bottom-right tool panel and
##      bottom-left hint line go with them. Nothing is destroyed and nothing is
##      switched off: it is the same latch `shadow_contact` and `palette_audit`
##      throw when they want to photograph the world, restored exactly on the
##      way out of the seat.
##   2. DRAWS WHAT THE CONTROLS DO NOW, in the corner the tool panel just left.
##   3. DRAWS THE MACHINE'S OWN NUMBERS bottom left, where the hint line was.
##
## EVERY STRING COMES FROM LIVE STATE, AND THAT IS NOT A STYLE POINT.
## `freeplay_manual` found the in-game manual lying in FOUR PLACES because its
## walkthrough had never been executed — a false sentence cannot be found by
## reading it. So:
##
##   * which scheme is drawn is `SeatDrive.is_aircraft()`, i.e. whether the weld
##     graph carries any `WingLink`s — the same question the prompt asks and the
##     same one `_physics_process()` branches on;
##   * the rows are `SeatDrive.control_rows()`, rendered out of the very tables
##     `_fly()` and the drive branch execute (`DRIVE_SCHEME` / `FLY_SCHEME`);
##   * every key name is `KeyNames.first_key_for()` on the live InputMap, so a
##     player who rebound their movement is told the keys they rebound it to;
##   * A/D says PIVOT or STEER according to `SeatDrive.pivoting()`, which is the
##     branch the machine is taking THIS FRAME;
##   * the number-key row is read out of the live `ToolBindings` bus and is
##     simply absent when nothing is bound;
##   * the ways out are `EntityInteract.EXIT_KEYS`, the list the key handler
##     itself tests against;
##   * the instrument line is the welded root's own velocity and a ray to the
##     ground.
##
## There is no sentence in this file that a scenario cannot check against the
## thing it describes, which is what `tests/scenarios/npc_factions.gd` section H
## does.
##
## §8: COLOURS AND CORNERS ARE THE EXISTING SYSTEM. Panel `#2b2e33` at 90%, text
## `#e8eaed`, accent `#3db8f2` — the same three `ToolHud`, `BindHud` and
## `EntityInteract` use. It occupies the two corners the tool belt has vacated
## and touches neither the top-left bindings panel (which is still the honest
## place to read the number keys) nor the top-right toasts.

const NODE_NAME := "VehicleHud"
const GROUP := "vehicle_hud"

const COL_PANEL := Color8(43, 46, 51, 230)     ## §3 HUD panel #2b2e33 @ 90%
const COL_TEXT := Color8(232, 234, 237)        ## §3 UI text
const COL_DIM := Color8(232, 234, 237, 160)
const COL_ACCENT := Color8(61, 184, 242)       ## §3 UI accent / Grip Beam

const MARGIN := 18.0
const PAD := 12.0 * UiScale.F
const TITLE_SIZE := 15.0 * UiScale.F
const ROW_SIZE := 9.5 * UiScale.F
const ROW_STEP := 17.0 * UiScale.F
## The MINIMUM width of the key column. The real width is the widest key string
## the panel is actually drawing plus `KEY_GAP` — found by reading a cockpit
## frame, in which "E / Space / Esc" ran straight through "Get out".
const KEY_MIN_W := 52.0 * UiScale.F
const KEY_GAP := 16.0 * UiScale.F
const BAR_W := 3.0
const GAP := 9.0 * UiScale.F
const MIN_W := 250.0 * UiScale.F

## How often the stow is re-asserted while somebody is seated. It is a latch, so
## once is enough in the ordinary case — but `ToolManager.set_overlays_visible()`
## is a global switch another system may throw for its own reasons, and a pilot
## whose gravity gun reappeared halfway down the runway would have no way to put
## it back. Six times a second costs four `visible` writes.
const REASSERT_FRAMES := 10

var _seat: Node = null                 ## the EntityChair / SeatDrive we are in
var _stowed := false
var _tick := 0
var _rows: Array = []
var _title := ""
var _line := ""
var _allowed := true
var _layer: CanvasLayer


# =====================================================================
#  one per scene, made on demand
# =====================================================================
## The same shape `EntityInteract.ensure()` uses, and for the same reason: this
## must not require an edit to `scenes/main.tscn`, which another wave owns.
static func ensure(host: Node) -> VehicleHud:
	var tree := host.get_tree()
	if tree == null:
		return null
	for n in tree.get_nodes_in_group(GROUP):
		return n as VehicleHud
	var scene: Node = tree.current_scene
	if scene == null:
		return null
	var found := scene.get_node_or_null(NODE_NAME)
	if found != null:
		return found as VehicleHud
	# ITS OWN CanvasLayer, because a `Control` parented to a `Node3D` has no rect
	# — that is the bug `EntityInteract._fit()`'s header is a monument to, and
	# the cheapest way not to repeat it is to give this one a layout parent that
	# actually exists.
	var layer := CanvasLayer.new()
	layer.name = NODE_NAME + "Layer"
	layer.layer = 9                    # with the tool panel, under the crosshair
	scene.add_child(layer)
	var me := VehicleHud.new()
	me.name = NODE_NAME
	me._layer = layer
	layer.add_child(me)
	return me


static func find(tree: SceneTree) -> VehicleHud:
	if tree == null:
		return null
	for n in tree.get_nodes_in_group(GROUP):
		return n as VehicleHud
	return null


func _ready() -> void:
	add_to_group(GROUP)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	z_index = 30


func _exit_tree() -> void:
	# NEVER LEAVE THE TOOL STOWED. A scene torn down mid-drive would otherwise
	# hand the next one an invisible Grip Beam and no HUD.
	if _stowed:
		_stow(false)


# =====================================================================
#  the frame
# =====================================================================
func _process(_delta: float) -> void:
	var seat := EntityInteract.seated_in
	if seat != null and not is_instance_valid(seat):
		seat = null
	if seat != _seat:
		_seat = seat
		_stow(seat != null)
		_tick = 0
	if _seat == null:
		if _title != "" or not _rows.is_empty():
			_title = ""
			_rows = []
			_line = ""
			queue_redraw()
		return
	_tick += 1
	if _tick % REASSERT_FRAMES == 0:
		_stow(true)                    # see REASSERT_FRAMES
	_refresh()


func _refresh() -> void:
	var was := "%s|%s|%s" % [_title, _line, shown_text()]
	_title = _title_of(_seat)
	_rows = _rows_of(_seat)
	_line = _line_of(_seat)
	# The rows carry LIVE words — A/D reads "steer" or "pivot" depending on what
	# the machine is doing this frame — so a same-length list is not a same
	# list. One string compare a frame decides it, and the instrument line
	# changes on nearly every frame the machine is moving anyway.
	if was != "%s|%s|%s" % [_title, _line, shown_text()]:
		queue_redraw()


## WHAT THE MACHINE IS, out of the seat's own `prompt()` — the one sentence
## `SeatDrive` already computes by walking the weld graph, so the HUD's headline
## and the "[E] FLY" prompt you pressed to get in can never disagree.
func _title_of(seat: Node) -> String:
	var drive := seat as SeatDrive
	if drive != null:
		return "FLYING" if drive.is_aircraft() else "DRIVING"
	return "SEATED"


func _rows_of(seat: Node) -> Array:
	var out: Array = []
	var drive := seat as SeatDrive
	if drive != null:
		out = drive.control_rows()
	# THE WAY OUT, off the key handler's own list. Last, because it is the row
	# you want when you have finished rather than the one you want first.
	var outs := PackedStringArray()
	for k in EntityInteract.EXIT_KEYS:
		outs.append(KeyNames.code_name(int(k)))
	out.append({"keys": " / ".join(outs), "text": "Get out"})
	return out


## The instrument line. A vehicle gets its ground speed; an aircraft gets
## airspeed, climb and height above the ground, because those are the three
## numbers a pilot with no artificial horizon actually needs.
func _line_of(seat: Node) -> String:
	var drive := seat as SeatDrive
	if drive == null:
		return ""
	var r := drive.readout()
	if r.is_empty():
		return ""
	if bool(r.get("aircraft", false)):
		var agl := float(r.get("agl", -1.0))
		return "%.1f m/s   %+.1f m/s climb   %s   %d wings" % [
				float(r["speed"]), float(r["climb"]),
				("%.1f m up" % agl) if agl >= 0.0 else "no ground below",
				int(r.get("wings", 0))]
	return "%.1f m/s   %d wheels%s" % [float(r["ground_speed"]),
			int(r.get("wheels", 0)),
			"   pivoting" if drive.pivoting() else ""]


# =====================================================================
#  stowing the tool
# =====================================================================
## PUT THE TOOL AWAY, FROM OUTSIDE THE TOOL BELT.
##
## Everything here is a public call that already existed and is already used by
## the world-pixel audits, which is deliberate: `scripts/tools/` belongs to
## another wave and this file must not reach into it.
##
##   `GripBeam.show_viewmodel()`  latches `_vm_allowed`, which `_update_rig()`
##                                ANDs into `rig.visible` every frame — so it
##                                survives the third-person hand mount as well
##                                as the first-person one — and takes the
##                                crosshair with it.
##   `set_allowed()` on the device group   the Multi-Tool's rig.
##   `show_device()` on each tool          anything a later wave hangs in the
##                                frame (the weapons wave's viewmodels).
##   `ToolManager.set_huds_visible()`      §8's bottom-right tool panel and
##                                bottom-left hint line, and nothing else — the
##                                bindings panel, the toasts and the interact
##                                prompt all stay exactly where they were.
func _stow(on: bool) -> void:
	var tree := get_tree()
	if tree == null:
		return
	_stowed = on
	for b in tree.get_nodes_in_group(GripBeam.GROUP):
		var beam := b as GripBeam
		if beam != null and is_instance_valid(beam):
			beam.show_viewmodel(not on)
	for d in tree.get_nodes_in_group(ToolManager.DEVICE_GROUP):
		if d.has_method("set_allowed"):
			d.call("set_allowed", not on)
	for m in tree.get_nodes_in_group(ToolManager.GROUP):
		var mgr := m as ToolManager
		if mgr == null or not is_instance_valid(mgr):
			continue
		for t in mgr.tools():
			if t.has_method("show_device"):
				t.call("show_device", not on)
	ToolManager.set_huds_visible(tree, not on)


# =====================================================================
#  readouts, for the scenarios
# =====================================================================
## What the panel is showing right now. `npc_factions.gd` reads these rather
## than trusting that the code which set them ran, and asserts them against the
## seat they describe.
func shown_title() -> String:
	return _title


func shown_rows() -> Array:
	return _rows.duplicate(true)


func shown_line() -> String:
	return _line


## Every row as one flat string, for a substring assertion.
func shown_text() -> String:
	var parts := PackedStringArray()
	for r in _rows:
		parts.append("%s %s" % [String((r as Dictionary).get("keys", "")),
				String((r as Dictionary).get("text", ""))])
	return "  |  ".join(parts)


## The widest key string this panel is drawing, and the column it has reserved
## for it. `npc_factions` asserts the second is bigger than the first, because
## the first cockpit frame this wave captured had "E / Space / Esc" running
## straight through "Get out" and no check could have caught it.
func key_column() -> Vector2:
	var widest := 0.0
	for r in _rows:
		widest = maxf(widest, UiFont.measure(
				String((r as Dictionary).get("keys", "")), ROW_SIZE, UiFont.BOLD))
	return Vector2(widest, _key_col())


func is_stowed() -> bool:
	return _stowed


func is_active() -> bool:
	return _seat != null and is_instance_valid(_seat)


## Where the panel is drawn, in screen pixels. A scenario reads this rather than
## trusting that the layout ran — the same lesson `EntityInteract.prompt_rect()`
## exists for.
func panel_rect() -> Rect2:
	if _rows.is_empty():
		return Rect2()
	var vp := get_viewport_rect().size
	var size2 := _panel_size()
	return Rect2(Vector2(vp.x - MARGIN - size2.x, vp.y - MARGIN - size2.y), size2)


## `ToolManager.set_overlays_visible()`'s half of the overlay contract. NOT in
## `ToolManager.OVERLAY_GROUP`: `_stow()` drives that group, and a panel that
## hid itself as a side effect of stowing the tool would be a cockpit with no
## HUD at all. The audits that hide overlays never sit in a vehicle.
func set_allowed(on: bool) -> void:
	_allowed = on
	visible = on
	queue_redraw()


# =====================================================================
#  drawing
# =====================================================================
## How wide the key column has to be for the keys this panel is drawing.
func _key_col() -> float:
	var w := KEY_MIN_W
	for r in _rows:
		w = maxf(w, UiFont.measure(String((r as Dictionary).get("keys", "")),
				ROW_SIZE, UiFont.BOLD))
	return w + KEY_GAP


func _panel_size() -> Vector2:
	var col := _key_col()
	var w := MIN_W
	w = maxf(w, UiFont.measure(_title, TITLE_SIZE, UiFont.BOLD) + col)
	for r in _rows:
		var d: Dictionary = r
		w = maxf(w, col + UiFont.measure(UiFont.sentence(String(d.get("text", ""))),
				ROW_SIZE))
	w += PAD * 2.0 + BAR_W + GAP
	var h := PAD * 2.0 + TITLE_SIZE + 10.0 + ROW_STEP * float(_rows.size())
	return Vector2(w, h)


func _draw() -> void:
	if not _allowed or _rows.is_empty():
		return
	var vp := get_viewport_rect().size
	var size2 := _panel_size()
	var r := Rect2(Vector2(vp.x - MARGIN - size2.x, vp.y - MARGIN - size2.y), size2)
	var box := StyleBoxFlat.new()
	box.bg_color = COL_PANEL
	box.corner_radius_top_left = 4
	box.corner_radius_top_right = 4
	box.corner_radius_bottom_left = 4
	box.corner_radius_bottom_right = 4
	draw_style_box(box, r)
	# The accent bar down the left edge, exactly as the tool panel wears it —
	# this IS the tool panel's corner while you are driving.
	draw_rect(Rect2(r.position.x + PAD * 0.55, r.position.y + PAD * 0.4,
			BAR_W, r.size.y - PAD * 0.8), Color(COL_ACCENT, 0.85), true)

	var x := r.position.x + PAD + BAR_W + GAP
	var col := _key_col()
	var y := r.position.y + PAD + TITLE_SIZE
	UiFont.draw_text(self, _title, Vector2(x, y), TITLE_SIZE, COL_TEXT, UiFont.BOLD)
	y += 10.0
	for row in _rows:
		var d: Dictionary = row
		y += ROW_STEP
		var keys := String(d.get("keys", ""))
		if keys != "":
			UiFont.draw_text(self, keys, Vector2(x, y), ROW_SIZE, COL_ACCENT, UiFont.BOLD)
		UiFont.draw_text(self, UiFont.sentence(String(d.get("text", ""))),
				Vector2(x + col, y), ROW_SIZE, COL_DIM)

	if _line == "":
		return
	# Bottom left, where §8 puts the contextual hints and where the tool's own
	# hint line was until you sat down.
	var lw := UiFont.measure(_line, ROW_SIZE) + PAD * 2.0
	var lh := PAD * 1.5 + ROW_SIZE
	var lr := Rect2(MARGIN, vp.y - MARGIN - lh, lw, lh)
	draw_style_box(box, lr)
	UiFont.draw_text(self, _line,
			Vector2(lr.position.x + PAD, lr.position.y + PAD * 0.75 + ROW_SIZE),
			ROW_SIZE, COL_TEXT)
