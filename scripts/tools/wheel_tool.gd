extends PlaceTool
class_name WheelTool

## WHEEL — bolt a powered wheel onto the face you clicked, bound to a number key.
##
## The axle is the surface normal, so clicking the side of a chassis gives you a
## road wheel and clicking its underside gives you a caster; `place_tool.gd`
## owns that rule and `wheel_link.gd` owns everything about the motor, the
## anti-jitter budget and why four wheels on one chassis agree about which way
## "forward" is.
##
## THE MOUSE WHEEL PICKS THE KEY, and that is a deliberate spend of the one
## gesture `SandboxTool.wheel()` exists to let a tool claim. Two reasons:
##
##   * the bind slot is the setting you change most — you place two wheels on
##     key 1, two more on key 2, and you want that without leaving the crosshair;
##   * only the FIRST entry in `settings()` is reachable from the keyboard
##     (`-` / `=`), which NOTES.md records as a real limitation of the HUD, and
##     spending it on the key would leave torque unreachable. This way both are
##     live: wheel for the key, `-`/`=` for the torque.
##
## The cost is that the mouse wheel no longer cycles tools while this one is in
## your hands. `[` and `]` still do, and the Grip Beam already sets the precedent
## for a tool eating the wheel when it has something better to do with it.
##
## RMB flips this wheel's sense of forward, for the case the canonical axle gets
## wrong: a wheel bolted to a part that is not square to the chassis, or a
## deliberately contra-rotating pair. The hint says REV when it is armed, because
## a placement mode you cannot see is a placement mode that will surprise you.

var slot := 1
## 0 = follow `slot` (the next key up, wrapping), which is what makes scrolling
## to key 3 give you "3 drives, 4 reverses" with nothing to configure. A spawn
## menu can pin it to a specific key through set_setting("rev", n).
var rev_explicit := 0
var torque := WheelLink.TORQUE_DEFAULT
var speed := WheelLink.SPEED_DEFAULT
var reversed := false


## THE REVERSE KEY. The brief asks for wheels bindable to 1-9 "(forward/reverse)"
## and a wheel that only ever spins one way is half a vehicle. Rather than a
## modifier key or a signed slot, a wheel simply names two: the one you picked
## and the next one up. Two carts built by scrolling to 1 and to 3 therefore get
## (1,2) and (3,4) with no configuration, which is the case that actually
## happens; anything else is one setting away.
func rev_slot() -> int:
	if rev_explicit >= 1 and rev_explicit <= ToolBindings.SLOTS:
		return rev_explicit
	return (slot % ToolBindings.SLOTS) + 1


func tool_name() -> String:
	return "Wheel"


func entity_id() -> String:
	return "tool_wheel"


func tool_hint() -> String:
	var base := super.tool_hint()
	return "key %d fwd / %d rev%s  -  %s  -  wheel picks key" \
			% [slot, rev_slot(), "  FLIPPED" if reversed else "", base]


func on_selected() -> void:
	# Make the bus (and therefore the binding panel) exist as soon as the tool is
	# in your hands, not on the first placement — you should be able to see which
	# key you are about to use before you commit to it.
	bindings()


# =====================================================================
#  settings
# =====================================================================
func settings() -> Array:
	return [
		{"key": "torque", "label": "torque", "value": torque,
			"min": WheelLink.TORQUE_MIN, "max": WheelLink.TORQUE_MAX,
			"step": WheelLink.TORQUE_STEP, "unit": " nm", "fmt": "%.0f"},
		{"key": "speed", "label": "top speed", "value": speed,
			"min": WheelLink.SPEED_MIN, "max": WheelLink.SPEED_MAX,
			"step": WheelLink.SPEED_STEP, "unit": " rad/s", "fmt": "%.0f"},
		{"key": "slot", "label": "key", "value": float(slot),
			"min": 1.0, "max": float(ToolBindings.SLOTS), "step": 1.0,
			"unit": "", "fmt": "%.0f"},
		{"key": "rev", "label": "reverse key", "value": float(rev_slot()),
			"min": 0.0, "max": float(ToolBindings.SLOTS), "step": 1.0,
			"unit": "", "fmt": "%.0f"},
		{"key": "reversed", "label": "reversed", "value": 1.0 if reversed else 0.0,
			"min": 0.0, "max": 1.0, "step": 1.0, "unit": "", "fmt": "%.0f"},
	]


func set_setting(key: String, value: Variant) -> void:
	match key:
		"torque":
			torque = clampf(float(value), WheelLink.TORQUE_MIN, WheelLink.TORQUE_MAX)
		"speed":
			speed = clampf(float(value), WheelLink.SPEED_MIN, WheelLink.SPEED_MAX)
		"slot":
			slot = clampi(int(round(float(value))), 1, ToolBindings.SLOTS)
		"rev":
			rev_explicit = clampi(int(round(float(value))), 0, ToolBindings.SLOTS)
		"reversed":
			reversed = float(value) >= 0.5


func wheel(up: bool) -> bool:
	slot = posmod(slot - 1 + (1 if up else -1), ToolBindings.SLOTS) + 1
	return true


func secondary_fire() -> void:
	reversed = not reversed


# =====================================================================
#  placement
# =====================================================================
func _attach(entity: RigidBody3D, t: Dictionary) -> bool:
	var mount := t.get("prop") as RigidBody3D
	if mount == null:
		return false
	var link := WheelLink.bolt(entity, mount, self, slot, torque, speed, reversed,
			rev_slot())
	if link == null:
		return false
	attached.emit(WheelLink.KIND, entity, mount)
	return true
