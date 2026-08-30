extends TwoClickTool
class_name AxisTool

## AXIS — hinge two props. The hinge axis is the NORMAL OF THE FACE YOU CLICKED
## on the second prop, and the pivot is that click point, which is what "hinge on
## the axis you clicked along" means in practice: point at the face the pin
## should go through. Click the top of a crate and you get a turntable; click its
## side and you get a door.
##
## §1: "hinges show a pin", so axis_link.gd draws a steel pin through the pivot,
## along the axis, riding on the prop you clicked second.

func tool_name() -> String:
	return "Axis"


func _commit(a: RigidBody3D, _pa: Vector3, _na: Vector3,
		b: RigidBody3D, pb: Vector3, nb: Vector3) -> bool:
	var link := AxisLink.hinge(a, b, pb, nb, self)
	if link == null:
		return false
	attached.emit("axis", a, b)
	return true
