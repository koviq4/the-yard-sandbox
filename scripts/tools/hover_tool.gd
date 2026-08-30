extends PlaceTool
class_name HoverTool

## HOVERBALL — bolt a ball onto the face you clicked and it holds whatever it is
## on at a height you set. The number keys raise and lower that height while you
## are flying, so a hovercraft, a floating platform and a base that hangs over
## the pond are all the same three clicks.
##
## `hover_link.gd` owns the controller, the load sharing between several balls
## and why it cannot become a catapult; `hover_fx.gd` owns the dashed column and
## the downwash that make the set point and the effort visible.
##
## SAME CONTROL LAYOUT AS THE WHEEL AND THE THRUSTER, deliberately: the mouse
## wheel picks the bind key, `-`/`=` set the first setting, and RMB is the
## per-tool extra. Three bindable tools with three different key-picking
## gestures would be three tools nobody can use without checking.
##
## **`-`/`=` MOVE THE HEIGHT, NOT THE LIFT**, and that is the one place this
## tool differs from its neighbours. The Wheel's first setting is torque and the
## Thruster's is power because those are the numbers you tune; a hoverball's
## strength is a limit you set once and forget, while the height is what the
## whole tool is about. It is also the setting the number keys move at runtime,
## so `-`/`=` before you place and 1/2 afterwards move the same quantity — which
## is what makes the binding legible the first time you use it.
##
## RMB PICKS THE HEIGHT OFF THE WORLD instead of typing it: right-click and the
## setting becomes the height of the crosshair above the ground under it, so you
## can point at the roof you want to hover level with and place a ball that goes
## there.

var height := HoverLink.HEIGHT_DEFAULT
var lift := HoverLink.LIFT_DEFAULT
var damping := HoverLink.DAMP_DEFAULT
var slot := 1
## 0 = follow `slot` (the next key up, wrapping), exactly as the Wheel tool's
## reverse key does, so scrolling to key 3 gives you "3 up, 4 down" with nothing
## to configure.
var rev_explicit := 0


func rev_slot() -> int:
	if rev_explicit >= 1 and rev_explicit <= ToolBindings.SLOTS:
		return rev_explicit
	return (slot % ToolBindings.SLOTS) + 1


func tool_name() -> String:
	return "Hoverball"


func entity_id() -> String:
	return "tool_hoverball"


func tool_hint() -> String:
	return "%s  -  holds %.1f m up, %.0f kg of lift  -  key %d up / %d down  -  wheel picks key, RMB samples a height" \
			% [super.tool_hint(), height, lift, slot, rev_slot()]


func on_selected() -> void:
	bindings()


# =====================================================================
#  settings
# =====================================================================
func settings() -> Array:
	return [
		{"key": "height", "label": "height", "value": height,
			"min": HoverLink.HEIGHT_MIN, "max": HoverLink.HEIGHT_MAX,
			"step": HoverLink.HEIGHT_STEP, "unit": " m", "fmt": "%.1f"},
		{"key": "lift", "label": "lift", "value": lift,
			"min": HoverLink.LIFT_MIN, "max": HoverLink.LIFT_MAX,
			"step": HoverLink.LIFT_STEP, "unit": " kg", "fmt": "%.0f"},
		{"key": "damping", "label": "damping", "value": damping,
			"min": HoverLink.DAMP_MIN, "max": HoverLink.DAMP_MAX,
			"step": HoverLink.DAMP_STEP, "unit": "", "fmt": "%.2f"},
		{"key": "slot", "label": "key", "value": float(slot),
			"min": 1.0, "max": float(ToolBindings.SLOTS), "step": 1.0,
			"unit": "", "fmt": "%.0f"},
		{"key": "rev", "label": "down key", "value": float(rev_slot()),
			"min": 0.0, "max": float(ToolBindings.SLOTS), "step": 1.0,
			"unit": "", "fmt": "%.0f"},
	]


func set_setting(key: String, value: Variant) -> void:
	match key:
		"height":
			height = clampf(float(value), HoverLink.HEIGHT_MIN, HoverLink.HEIGHT_MAX)
		"lift":
			lift = clampf(float(value), HoverLink.LIFT_MIN, HoverLink.LIFT_MAX)
		"damping":
			damping = clampf(float(value), HoverLink.DAMP_MIN, HoverLink.DAMP_MAX)
		"slot":
			slot = clampi(int(round(float(value))), 1, ToolBindings.SLOTS)
		"rev":
			rev_explicit = clampi(int(round(float(value))), 0, ToolBindings.SLOTS)


func wheel(up: bool) -> bool:
	slot = posmod(slot - 1 + (1 if up else -1), ToolBindings.SLOTS) + 1
	return true


## Sample the height of whatever is under the crosshair. See the header.
func secondary_fire() -> void:
	var hit := aim()
	if hit.is_empty():
		return
	var p: Vector3 = hit["position"]
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.05,
			p - Vector3.UP * 120.0)
	if manager != null and manager.player() != null:
		q.exclude = [(manager.player() as PhysicsBody3D).get_rid()]
	var down := get_world_3d().direct_space_state.intersect_ray(q)
	var ground: float = (down["position"] as Vector3).y if not down.is_empty() \
			else Yard.PLAZA_Y
	set_setting("height", p.y - ground)


# =====================================================================
#  placement
# =====================================================================
func _attach(entity: RigidBody3D, t: Dictionary) -> bool:
	var prop := t.get("prop") as RigidBody3D
	if prop == null:
		return false
	var link := HoverLink.mount(entity, prop, self, height, lift, damping,
			slot, rev_slot())
	if link == null:
		return false
	attached.emit(HoverLink.KIND, entity, prop)
	return true
