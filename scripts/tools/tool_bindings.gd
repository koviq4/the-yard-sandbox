extends Node
class_name ToolBindings

## THE NUMBER-KEY BINDING SYSTEM — ONE system, shared by the wheel, the
## thruster and the dynamite, and driven by the button as well as by the
## keyboard.
##
## The brief asks for wheels and thrusters that bind to 1-9 and for a button
## that is "wired to wheels and thrusters". Three tools each growing their own
## key handler would give you three subtly different answers to "what happens if
## I bind a wheel and a thruster to the same key" and no way at all to see what
## is bound to what. So there is exactly one bus:
##
##     ToolBindings.bus(node).bind(actuator)      an actuator joins slot N
##     ToolBindings.drive(node, 3)                what slot 3 is being driven at
##     ToolBindings.press(node, 3, true)          a BUTTON driving slot 3
##
## AN ACTUATOR IS ANY NODE WITH THREE METHODS, checked by `has_method` rather
## than by class, so this file never mentions a wheel or a thruster and cannot
## close a script cycle with one (see NOTES.md on `sandbox_tool.gd`):
##
##     bind_key() -> int          1..9, or 0 for unbound
##     bind_kind() -> String      "wheel" / "thruster" / "charge" — for the HUD
##     set_drive(v: float)        called EVERY frame with -1.0, 0.0 or +1.0
##
## ...and OPTIONALLY a fourth, `bind_key_back() -> int`, which is how the brief's
## "bindable to number keys 1-9 (forward/reverse)" is met. A wheel names two
## slots; the bus hands it `drive(forward) - drive(back)`, so one key drives it
## and another reverses it, and pressing both at once is a standstill, which is
## the physically obvious answer rather than a special case. A thruster does not
## implement it (a jet has no reverse) and gets 0 or +1 as before.
##
## `set_drive` being called every frame rather than on key transitions is
## deliberate: an actuator that is added, re-bound or un-frozen while a key is
## already held gets the right answer on its first frame, and nothing has to
## replay edges. The actuators that want an EDGE (dynamite arms once and fires
## once) keep their own previous value, which is one line where the alternative
## is an event protocol.
##
## HARD RULE 6 APPLIES TO A BINDING. A binding you cannot see is a binding
## nobody will trust: `BindHud` draws the live slot map top-left, listing every
## slot that has something on it, what is on it, and which slots are firing right
## now. Placing a wheel and seeing "1 - 4 WHEELS" appear is the feedback that
## makes the whole feature legible.
##
## The bus is created on demand under the running scene, the same way
## `ToolConstraint.root_for()` makes its root, so a scenario that builds its own
## world gets one without editing main.tscn.

const GROUP := "tool_bindings"
const NODE_NAME := "ToolBindings"
const SLOTS := 9
## Godot's KEY_1..KEY_9 are contiguous, so slot N is KEY_1 + (N - 1). Checked
## against both `keycode` and `physical_keycode` because the scenario harness
## synthesises both and a real keyboard layout may only agree on one.
const KEY_BASE := KEY_1
## Repeated here as a bare string rather than referenced from `tool_manager.gd`,
## the same discipline that file uses for the Multi-Tool's group name: keep the
## script-reference arrows pointing one way (see NOTES.md, "SCRIPT CYCLES").
const OVERLAY_GROUP := "tool_overlay"

signal slots_changed()
signal slot_fired(slot: int)

var _held := {}          ## slot -> true while its number key is down
var _pressed := {}       ## slot -> count of buttons currently holding it
var _actuators: Array[Node] = []
var _hud: BindHud
var _layer: CanvasLayer
var _last_drive := {}


# =====================================================================
#  the singleton-under-the-scene
# =====================================================================
static func bus(host: Node) -> ToolBindings:
	if host == null or not host.is_inside_tree():
		return null
	var tree := host.get_tree()
	for n in tree.get_nodes_in_group(GROUP):
		return n as ToolBindings
	var scene: Node = tree.current_scene
	if scene == null:
		scene = tree.root
	var b := ToolBindings.new()
	b.name = NODE_NAME
	scene.add_child(b)
	return b


static func find(host: Node) -> ToolBindings:
	if host == null or not host.is_inside_tree():
		return null
	for n in host.get_tree().get_nodes_in_group(GROUP):
		return n as ToolBindings
	return null


func _ready() -> void:
	add_to_group(GROUP)
	_build_hud()


# =====================================================================
#  registration
# =====================================================================
func bind(actuator: Node) -> void:
	if actuator == null or _actuators.has(actuator):
		return
	for m in ["bind_key", "bind_kind", "set_drive"]:
		if not actuator.has_method(m):
			push_error("ToolBindings: %s has no %s()" % [actuator, m])
			return
	_actuators.append(actuator)
	if not actuator.tree_exiting.is_connected(_on_actuator_gone):
		actuator.tree_exiting.connect(_on_actuator_gone.bind(actuator))
	slots_changed.emit()


func unbind(actuator: Node) -> void:
	if not _actuators.has(actuator):
		return
	_actuators.erase(actuator)
	slots_changed.emit()


func _on_actuator_gone(a: Node) -> void:
	unbind(a)


## Everything whose FORWARD key is this slot. The HUD reads slot_map(); this is
## for scenarios, which want the actuators themselves.
func on_slot(slot: int) -> Array[Node]:
	var out: Array[Node] = []
	for a in _actuators:
		if is_instance_valid(a) and int(a.call("bind_key")) == slot:
			out.append(a)
	return out


## slot -> {kind: count}, for the HUD and for a scenario's readout. An actuator
## with a reverse key appears on BOTH slots, the second one tagged `_rev`, so
## the panel tells you which key backs the cart up as well as which one drives
## it.
func slot_map() -> Dictionary:
	var out := {}
	for a in _actuators:
		if not is_instance_valid(a):
			continue
		var kind := String(a.call("bind_kind"))
		_tally(out, int(a.call("bind_key")), kind)
		if a.has_method("bind_key_back"):
			_tally(out, int(a.call("bind_key_back")), kind + "_rev")
	return out


static func _tally(out: Dictionary, slot: int, kind: String) -> void:
	if slot < 1 or slot > SLOTS:
		return
	if not out.has(slot):
		out[slot] = {}
	out[slot][kind] = int((out[slot] as Dictionary).get(kind, 0)) + 1


# =====================================================================
#  input
# =====================================================================
func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or k.echo:
		return
	var slot := _slot_of(k)
	if slot <= 0:
		return
	if k.pressed:
		_held[slot] = true
	else:
		_held.erase(slot)


static func _slot_of(k: InputEventKey) -> int:
	for code in [k.physical_keycode, k.keycode]:
		var slot := int(code) - int(KEY_BASE) + 1
		if slot >= 1 and slot <= SLOTS:
			return slot
	return 0


## A button holding a slot down. Reference-counted, because two buttons wired to
## the same slot must not have the first one released turn the second one off.
func press(slot: int, on: bool) -> void:
	if slot < 1 or slot > SLOTS:
		return
	var n := int(_pressed.get(slot, 0))
	n = maxi(n + (1 if on else -1), 0)
	if n == 0:
		_pressed.erase(slot)
	else:
		_pressed[slot] = n


## How hard slot `s` is being driven right now, 0 or 1.
func drive(slot: int) -> float:
	return 1.0 if (_held.has(slot) or _pressed.has(slot)) else 0.0


## What one actuator should be driven at, signed. Forward minus reverse: holding
## both keys is a standstill.
func drive_for(a: Node) -> float:
	if a == null or not is_instance_valid(a):
		return 0.0
	var v := 0.0
	var f := int(a.call("bind_key"))
	if f >= 1 and f <= SLOTS:
		v += drive(f)
	if a.has_method("bind_key_back"):
		var b := int(a.call("bind_key_back"))
		if b >= 1 and b <= SLOTS:
			v -= drive(b)
	return v


func any_active() -> bool:
	return not _held.is_empty() or not _pressed.is_empty()


# =====================================================================
#  the tick
# =====================================================================
## Physics rather than idle: an actuator's `set_drive` ends in a force or a
## motor target, and a drive value that arrives on a rendered frame would be
## sampled at whatever the frame rate happens to be.
func _physics_process(_delta: float) -> void:
	var dead := false
	for a in _actuators:
		if not is_instance_valid(a):
			dead = true
			continue
		a.call("set_drive", drive_for(a))
	if dead:
		_actuators = _actuators.filter(func(a): return is_instance_valid(a))
		slots_changed.emit()
	for s in range(1, SLOTS + 1):
		var v := drive(s)
		var was := float(_last_drive.get(s, 0.0))
		if v > 0.5 and was <= 0.5:
			slot_fired.emit(s)
		_last_drive[s] = v


func _process(_delta: float) -> void:
	if _hud != null:
		_hud.set_state(slot_map(), _active_slots())


func _active_slots() -> Dictionary:
	var out := {}
	for s in _held.keys():
		out[s] = true
	for s in _pressed.keys():
		out[s] = true
	return out


# =====================================================================
#  the HUD (hard rule 6)
# =====================================================================
## Its own CanvasLayer, under the crosshair's (10) and the tool HUD's (9), and
## in group `tool_overlay` so `ToolManager.set_overlays_visible()` hides it for
## the scenarios that measure world pixels — the same switch every other
## foreground overlay in this game hangs off.
func _build_hud() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "BindHudLayer"
	_layer.layer = 8
	add_child(_layer)
	add_to_group(OVERLAY_GROUP)
	_hud = BindHud.new()
	_hud.name = "BindHud"
	_layer.add_child(_hud)


func hud() -> BindHud:
	return _hud


## Called by ToolManager.set_overlays_visible() through OVERLAY_GROUP.
func set_allowed(on: bool) -> void:
	if _layer != null:
		_layer.visible = on
