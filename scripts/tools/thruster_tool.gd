extends PlaceTool
class_name ThrusterTool

## THRUSTER — stick a force jet on the face you clicked, bound to a number key.
##
## The nozzle points OUT of the face, so the push is INTO it: a thruster on the
## bottom of a crate lifts it, one on the back of a cart shoves it forward, and
## one on the end of an arm spins it. `thruster_link.gd` owns the force, the
## weld and the flame; `place_tool.gd` owns the orientation rule.
##
## Same control layout as the Wheel tool, deliberately: the mouse wheel picks the
## bind key, `-`/`=` set the power, and the hint carries both. Two bindable tools
## with different key-picking gestures would be two tools nobody can use without
## checking.

var slot := 1
var power := ThrusterLink.POWER_DEFAULT


func tool_name() -> String:
	return "Thruster"


func entity_id() -> String:
	return "tool_thruster"


func tool_hint() -> String:
	return "key %d  -  %s  -  nozzle points out, push goes in" \
			% [slot, super.tool_hint()]


func on_selected() -> void:
	bindings()


func settings() -> Array:
	return [
		{"key": "power", "label": "power", "value": power,
			"min": ThrusterLink.POWER_MIN, "max": ThrusterLink.POWER_MAX,
			"step": ThrusterLink.POWER_STEP, "unit": " n", "fmt": "%.0f"},
		{"key": "slot", "label": "key", "value": float(slot),
			"min": 1.0, "max": float(ToolBindings.SLOTS), "step": 1.0,
			"unit": "", "fmt": "%.0f"},
	]


func set_setting(key: String, value: Variant) -> void:
	match key:
		"power":
			power = clampf(float(value), ThrusterLink.POWER_MIN, ThrusterLink.POWER_MAX)
		"slot":
			slot = clampi(int(round(float(value))), 1, ToolBindings.SLOTS)


func wheel(up: bool) -> bool:
	slot = posmod(slot - 1 + (1 if up else -1), ToolBindings.SLOTS) + 1
	return true


func _attach(entity: RigidBody3D, t: Dictionary) -> bool:
	var prop := t.get("prop") as RigidBody3D
	if prop == null:
		return false
	var link := ThrusterLink.mount(entity, prop, self, slot, power)
	if link == null:
		return false
	attached.emit(ThrusterLink.KIND, entity, prop)
	return true
