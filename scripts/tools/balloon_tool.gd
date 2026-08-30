extends PlaceTool
class_name BalloonTool

## BALLOON — tie a buoyant balloon to the prop you clicked, on a length of
## string.
##
## The balloon floats `string` metres off the face along its normal, so clicking
## the top of a crate gives you the obvious thing and clicking the SIDE of one
## gives you a balloon that swings out and hauls sideways, which is also correct.
## `balloon_link.gd` owns the lift, the atmosphere it falls off in, the damping,
## and the fact that the string is an ordinary `RopeLink` rather than a second
## cable implementation.
##
## LIFT IS QUOTED IN KILOGRAMS, not newtons, and that is the whole usability of
## the tool: "LIFT 120 KG" tells you at a glance that it will carry the 75 kg
## crate and not the 217 kg one, and the equilibrium height it settles at follows
## from the ratio. A number in newtons would need arithmetic before it meant
## anything.
##
## The mouse wheel picks the colour rather than a bind key, because a balloon has
## nothing to bind to — it is the one entity tool that is not an actuator. §3
## gives the balloon three hues and this is what puts all three in the sky.

var lift := BalloonLink.LIFT_DEFAULT
var string_len := BalloonLink.STRING_DEFAULT
var hue := 0

const HUE_NAMES := ["red", "blue", "green"]


func tool_name() -> String:
	return "Balloon"


func entity_id() -> String:
	return "tool_balloon"


## The balloon floats at the end of its string rather than sitting on the face,
## which is what the standoff hook exists for. `neck_local` is exactly -half_x,
## so this puts the TIE POINT `string` metres off the surface and the envelope
## above that.
func standoff() -> float:
	return string_len


func tool_hint() -> String:
	return "%s  -  %.0f kg on %.1f m of string  -  wheel picks colour" \
			% [super.tool_hint(), lift, string_len]


func settings() -> Array:
	return [
		{"key": "lift", "label": "lift", "value": lift,
			"min": BalloonLink.LIFT_MIN, "max": BalloonLink.LIFT_MAX,
			"step": BalloonLink.LIFT_STEP, "unit": " kg", "fmt": "%.0f"},
		{"key": "string", "label": "string", "value": string_len,
			"min": BalloonLink.STRING_MIN, "max": BalloonLink.STRING_MAX,
			"step": BalloonLink.STRING_STEP, "unit": " m", "fmt": "%.1f"},
		{"key": "hue", "label": "colour", "value": float(hue),
			"min": 0.0, "max": float(BalloonLink.HUES.size() - 1), "step": 1.0,
			"unit": "", "fmt": "%.0f"},
	]


func set_setting(key: String, value: Variant) -> void:
	match key:
		"lift":
			lift = clampf(float(value), BalloonLink.LIFT_MIN, BalloonLink.LIFT_MAX)
		"string":
			string_len = clampf(float(value), BalloonLink.STRING_MIN,
					BalloonLink.STRING_MAX)
		"hue":
			hue = posmod(int(round(float(value))), BalloonLink.HUES.size())


func wheel(up: bool) -> bool:
	hue = posmod(hue + (1 if up else -1), BalloonLink.HUES.size())
	return true


func _attach(entity: RigidBody3D, t: Dictionary) -> bool:
	var prop := t.get("prop") as RigidBody3D
	if prop == null:
		return false
	var link := BalloonLink.tether(entity, prop, t["point"] as Vector3, self,
			lift, string_len, hue)
	if link == null:
		return false
	attached.emit(BalloonLink.KIND, entity, prop)
	return true
