extends PlaceTool
class_name ButtonTool

## BUTTON — stick a pressable button on a surface and wire it to a number-key
## slot.
##
## It is the one entity tool that will mount on the WORLD as well as on a prop:
## a button on the plaza floor or on a dev wall is a real sandbox move (a
## starting line you drive over, a firing post you stand at), and unlike a wheel
## or a thruster there is nothing about a button that needs a body to push
## against. `button_link.gd` freezes it in place when there is no prop.
##
## The mouse wheel picks the slot, as it does on the Wheel and the Thruster. The
## slot is then drawn ON THE BUTTON'S FACE, which is the part that makes a bank
## of them usable.
##
## CLICKING AN EXISTING BUTTON PRESSES IT INSTEAD OF STACKING A SECOND ONE ON
## TOP. The press itself is handled by the button, from any tool (see
## `ButtonLink._unhandled_input`); all this tool has to do is get out of the way,
## and the ghost withdrawing as the crosshair crosses a button is what tells you
## that it has.

var slot := 1


func tool_name() -> String:
	return "Button"


func entity_id() -> String:
	return "tool_button"


func allows_world() -> bool:
	return true


func tool_hint() -> String:
	var t := target()
	if _is_button(t.get("prop")):
		return "click to press this button"
	return "key %d  -  %s  -  wheel picks key" % [slot, super.tool_hint()]


func on_selected() -> void:
	bindings()


func can_place(t: Dictionary) -> bool:
	if _is_button(t.get("prop")):
		return false
	return super.can_place(t)


static func _is_button(p: Variant) -> bool:
	return p is Node and ToolEntity.is_entity(p as Node, "tool_button")


func settings() -> Array:
	return [
		{"key": "slot", "label": "key", "value": float(slot),
			"min": 1.0, "max": float(ToolBindings.SLOTS), "step": 1.0,
			"unit": "", "fmt": "%.0f"},
	]


func set_setting(key: String, value: Variant) -> void:
	if key == "slot":
		slot = clampi(int(round(float(value))), 1, ToolBindings.SLOTS)


func wheel(up: bool) -> bool:
	slot = posmod(slot - 1 + (1 if up else -1), ToolBindings.SLOTS) + 1
	return true


func _attach(entity: RigidBody3D, t: Dictionary) -> bool:
	var link := ButtonLink.fit(entity, t.get("prop") as RigidBody3D, self, slot)
	if link == null:
		return false
	attached.emit(ButtonLink.KIND, entity, t.get("prop") as Node)
	return true
