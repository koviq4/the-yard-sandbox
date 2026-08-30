extends TwoClickTool
class_name WinchTool

## WINCH — a rope you can reel in and pay out on the number keys.
##
## Click prop A (the winch end — the drum is drawn there), click prop B, and the
## cable between them is yours to haul on: the key you picked reels IN, the next
## one up pays OUT. `winch_link.gd` owns the cable (it IS a `RopeLink`) and the
## argument for putting it on `ToolBindings` rather than giving it a channel of
## its own.
##
## SAME CONTROL LAYOUT AS THE WHEEL, THE THRUSTER AND THE HOVERBALL, which is
## why it needs no explaining: the mouse wheel picks the bind key, `-` / `=` move
## the first setting, and the binding panel shows "3 ▸ 1 winch in" the moment you
## make one. `-` / `=` are spent on the SPEED, because that is the number that
## decides whether a haul is a nudge or a snatch, and the key that will do the
## hauling is already legible on the wheel and in the panel.
##
## RMB pays a little extra slack into the cable before you make it, so you can
## rig a winch that is loose to start with and takes up when you pull.

var speed := WinchLink.SPEED_DEFAULT
var slack := 0.0
var slot := 1
## 0 = follow `slot` (the next key up, wrapping) — the Wheel's and the
## Hoverball's rule, so scrolling to key 3 gives you "3 in, 4 out" with nothing
## to configure.
var rev_explicit := 0

const SLACK_MIN := 0.0
const SLACK_MAX := 6.0
const SLACK_STEP := 0.25


func rev_slot() -> int:
	if rev_explicit >= 1 and rev_explicit <= ToolBindings.SLOTS:
		return rev_explicit
	return (slot % ToolBindings.SLOTS) + 1


func tool_name() -> String:
	return "Winch"


func tool_hint() -> String:
	return "%s  -  key %d reels in / %d pays out at %.1f m/s, slack %.2f m  -  wheel picks key, RMB adds slack" \
			% [super.tool_hint(), slot, rev_slot(), speed, slack]


func on_selected() -> void:
	super.on_selected()
	# Make the bus (and therefore the binding panel) exist as soon as the tool is
	# in your hands, not on the first winch — you should be able to see which key
	# you are about to use before you commit to it.
	if is_inside_tree():
		ToolBindings.bus(self)


func settings() -> Array:
	return [
		{"key": "speed", "label": "speed", "value": speed,
			"min": WinchLink.SPEED_MIN, "max": WinchLink.SPEED_MAX,
			"step": WinchLink.SPEED_STEP, "unit": " m/s", "fmt": "%.1f"},
		{"key": "slack", "label": "slack", "value": slack,
			"min": SLACK_MIN, "max": SLACK_MAX, "step": SLACK_STEP,
			"unit": " m", "fmt": "%.2f"},
		{"key": "slot", "label": "key", "value": float(slot),
			"min": 1.0, "max": float(ToolBindings.SLOTS), "step": 1.0,
			"unit": "", "fmt": "%.0f"},
		{"key": "rev", "label": "pay-out key", "value": float(rev_slot()),
			"min": 0.0, "max": float(ToolBindings.SLOTS), "step": 1.0,
			"unit": "", "fmt": "%.0f"},
	]


func set_setting(key: String, value: Variant) -> void:
	match key:
		"speed":
			speed = clampf(float(value), WinchLink.SPEED_MIN, WinchLink.SPEED_MAX)
		"slack":
			slack = clampf(float(value), SLACK_MIN, SLACK_MAX)
		"slot":
			slot = clampi(int(round(float(value))), 1, ToolBindings.SLOTS)
		"rev":
			rev_explicit = clampi(int(round(float(value))), 0, ToolBindings.SLOTS)


func wheel(up: bool) -> bool:
	slot = posmod(slot - 1 + (1 if up else -1), ToolBindings.SLOTS) + 1
	return true


## RMB winds a little slack in — and, like every other two-click tool, cancels a
## half-made winch first. A pending selection is the state a player is most
## likely to want out of, so it wins.
func secondary_fire() -> void:
	if first_prop() != null and is_instance_valid(first_prop()):
		super.secondary_fire()
		return
	set_setting("slack", slack + SLACK_STEP)


func _commit(a: RigidBody3D, pa: Vector3, _na: Vector3,
		b: RigidBody3D, pb: Vector3, _nb: Vector3) -> bool:
	var link := WinchLink.reel(a, pa, b, pb, slack, self, speed, slot, rev_slot())
	if link == null:
		return false
	attached.emit(WinchLink.KIND, a, b)
	return true
