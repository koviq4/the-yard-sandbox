extends TwoClickTool
class_name RopeTool

## ROPE — a slack cable between the two points you clicked, drawn as a real
## catenary (rope_link.gd solves the curve; §1 asks for ropes that sag).
##
## SLACK is the tool's setting: how much rope there is BEYOND the straight-line
## distance between your two clicks, in metres. 0 gives you a taut tether that
## constrains immediately; 2 gives you something to swing on. `- / =` adjust it
## and the HUD shows the value, because a setting you cannot see is a setting
## nobody will find.

const SLACK_MIN := 0.0
const SLACK_MAX := 8.0
const SLACK_STEP := 0.25

var slack := 1.25


func tool_name() -> String:
	return "Rope"


func settings() -> Array:
	return [{"key": "slack", "label": "slack", "value": slack,
			"min": SLACK_MIN, "max": SLACK_MAX, "step": SLACK_STEP,
			"unit": " m", "fmt": "%.2f"}]


func set_setting(key: String, value: Variant) -> void:
	if key == "slack":
		slack = clampf(float(value), SLACK_MIN, SLACK_MAX)


func _commit(a: RigidBody3D, pa: Vector3, _na: Vector3,
		b: RigidBody3D, pb: Vector3, _nb: Vector3) -> bool:
	var link := RopeLink.tie(a, pa, b, pb, slack, self)
	if link == null:
		return false
	attached.emit("rope", a, b)
	return true
