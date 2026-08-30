extends PlaceTool
class_name DynamiteTool

## DYNAMITE — plant a charge and blow it on a number key.
##
## Like the Button, it will stick to the world as well as to a prop: a charge on
## the plaza under a crate stack is the canonical use, and refusing it would make
## the tool half of itself. `dynamite_link.gd` owns the blast — the falloff, the
## per-piece impulses, and which welds let go.
##
## RMB DETONATES EVERY ARMED CHARGE, which is the one thing this tool needs that
## the others do not. Number keys are how you wire a charge into a contraption
## (a button on slot 5 blows the bridge); the right mouse button is how you set
## off what you just planted without leaving the tool, which is what a player
## reaches for.
##
## RADIUS IS THE FIRST SETTING, so `-`/`=` change it, and the blast draws its
## own radius as a shock ring on the ground. That pairing is deliberate: a force
## field with a number attached and no picture is a number nobody can calibrate
## against, and the ring is how you learn what "6 M" reaches.

var slot := 1
var radius := DynamiteLink.RADIUS_DEFAULT
var strength := DynamiteLink.STRENGTH_DEFAULT


func tool_name() -> String:
	return "Dynamite"


func entity_id() -> String:
	return "tool_dynamite"


func allows_world() -> bool:
	return true


func tool_hint() -> String:
	return "key %d  -  %s  -  RMB blows them all" % [slot, super.tool_hint()]


func on_selected() -> void:
	bindings()


func settings() -> Array:
	return [
		{"key": "radius", "label": "radius", "value": radius,
			"min": DynamiteLink.RADIUS_MIN, "max": DynamiteLink.RADIUS_MAX,
			"step": DynamiteLink.RADIUS_STEP, "unit": " m", "fmt": "%.0f"},
		{"key": "strength", "label": "force", "value": strength,
			"min": DynamiteLink.STRENGTH_MIN, "max": DynamiteLink.STRENGTH_MAX,
			"step": DynamiteLink.STRENGTH_STEP, "unit": " ns", "fmt": "%.0f"},
		{"key": "slot", "label": "key", "value": float(slot),
			"min": 1.0, "max": float(ToolBindings.SLOTS), "step": 1.0,
			"unit": "", "fmt": "%.0f"},
	]


func set_setting(key: String, value: Variant) -> void:
	match key:
		"radius":
			radius = clampf(float(value), DynamiteLink.RADIUS_MIN,
					DynamiteLink.RADIUS_MAX)
		"strength":
			strength = clampf(float(value), DynamiteLink.STRENGTH_MIN,
					DynamiteLink.STRENGTH_MAX)
		"slot":
			slot = clampi(int(round(float(value))), 1, ToolBindings.SLOTS)


func wheel(up: bool) -> bool:
	slot = posmod(slot - 1 + (1 if up else -1), ToolBindings.SLOTS) + 1
	return true


## Blow everything that is armed. Collected first, then fired: a detonation
## mutates the constraint graph this list came from, and a charge caught in
## another charge's blast is removed from it.
func secondary_fire() -> void:
	var live: Array = []
	for c in ToolConstraint.all(get_tree()):
		var d := c as DynamiteLink
		if d != null and d.armed():
			live.append(d)
	for d in live:
		if is_instance_valid(d):
			(d as DynamiteLink).detonate()


func _attach(entity: RigidBody3D, t: Dictionary) -> bool:
	var link := DynamiteLink.plant(entity, t.get("prop") as RigidBody3D, self,
			slot, radius, strength)
	if link == null:
		return false
	attached.emit(DynamiteLink.KIND, entity, t.get("prop") as Node)
	return true
