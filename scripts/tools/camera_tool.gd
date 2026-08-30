extends PlaceTool
class_name CameraTool

## CAMERA — bolt a camera on, and watch what it sees in the corner of the
## screen.
##
##     LMB          place a camera looking out of the face you clicked
##     RMB          show the next camera in the corner; again past the last one
##                  and the picture goes away
##     - / =        the field of view
##
## `camera_link.gd`'s header argues the UX in full — why a picture-in-picture
## and not a view toggle or a spawn-menu tab, why RMB cycles, and why an
## unwatched camera costs nothing at all because it has no viewport.
##
## THE FIRST CAMERA YOU PLACE STARTS WATCHED, and every one after it does not.
## A tool whose first click appears to do nothing is a tool that ate the click
## (§2 rule 6's whole argument); a tool that hijacks the corner every time you
## place another one is a tool that fights you while you are building a rig of
## six of them.

var fov := CameraLink.FOV_DEFAULT


func tool_name() -> String:
	return "Camera"


func entity_id() -> String:
	return "tool_camera"


## A camera on a post in the middle of the plaza is as real a move as one on a
## cart.
func allows_world() -> bool:
	return true


func aimed_camera() -> CameraLink:
	var t := target()
	for key in ["body", "prop"]:
		var n: Variant = t.get(key)
		if n != null and n is Node and ToolEntity.is_entity(n as Node, entity_id()):
			return CameraLink.on_entity(n as Node)
	return null


func tool_hint() -> String:
	var n := CameraLink.all_cameras(get_tree()).size() if is_inside_tree() else 0
	var live := CameraLink.watched()
	var showing := live.label() if live != null else "nothing"
	var aimed := aimed_camera()
	if aimed != null:
		return "%s  -  %s  -  RMB shows the next one" % [aimed.label(),
				("in the corner now" if aimed.watching() else "not the one on screen")]
	var t := target()
	if t.is_empty():
		return "point at a surface  -  %d camera%s placed, showing %s" \
				% [n, "" if n == 1 else "s", showing]
	return "click to bolt a camera on  -  %.0f deg  -  showing %s" % [fov, showing]


func settings() -> Array:
	return [
		{"key": "fov", "label": "field of view", "value": fov,
			"min": CameraLink.FOV_MIN, "max": CameraLink.FOV_MAX,
			"step": CameraLink.FOV_STEP, "unit": " deg", "fmt": "%.0f"},
	]


func set_setting(key: String, value: Variant) -> void:
	if key == "fov":
		fov = clampf(float(value), CameraLink.FOV_MIN, CameraLink.FOV_MAX)


## The wheel cycles the FEED, not a setting — pointing at a camera and rolling
## the wheel to flick between views is the gesture this tool is used with, and
## the field of view is a thing you set once.
func wheel(up: bool) -> bool:
	if not up:
		return false                   ## wheel down still cycles tools
	CameraLink.cycle(get_tree())
	return true


func _attach(entity: RigidBody3D, t: Dictionary) -> bool:
	# The first camera in the world starts watched; the rest do not. See the
	# header.
	var first := CameraLink.all_cameras(get_tree()).is_empty()
	var link := CameraLink.fit(entity, t.get("prop") as RigidBody3D, self,
			fov, first)
	if link == null:
		return false
	attached.emit(CameraLink.KIND, entity, t.get("prop"))
	return true


func secondary_fire() -> void:
	var next := CameraLink.cycle(get_tree())
	var t := target()
	var at: Vector3 = t.get("point", Vector3.ZERO) if not t.is_empty() \
			else (next.eye_position() if next != null else Vector3.ZERO)
	zap(at, t.get("normal", Vector3.UP) as Vector3, 0.45)
