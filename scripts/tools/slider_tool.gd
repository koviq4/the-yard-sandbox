extends TwoClickTool
class_name SliderTool

## SLIDER — click the rail, then click the face of the prop that should ride on
## it. The prop can then only move along the line you clicked through, and it
## cannot turn at all: a lift, a piston, a drawer, a gantry.
##
## THE LINE IS THE NORMAL OF THE FACE YOU CLICKED ON THE SECOND PROP, which is
## the Axis tool's rule and is deliberately the same one — click the top of the
## platform and it goes up and down; click its side and it goes back and forth.
## `slider_link.gd` owns the projection and the argument for why this is not a
## `SliderJoint3D`.
##
## `-` / `=` set the STROKE (how far it may travel, centred on where you made
## it) and the mouse wheel sets the FRICTION along the rail — 0 is a free slide,
## wound up it is a lift that stays where you leave it. Both are in the hint
## line, because a slider with a 0.25 m stroke and one with a 20 m stroke look
## identical at the moment you click.

var travel := SliderLink.TRAVEL_DEFAULT
var friction := SliderLink.FRICTION_DEFAULT


func tool_name() -> String:
	return "Slider"


## THE RAIL MAY BE THE WORLD. THE CARRIAGE MAY NOT — and that asymmetry is why
## `TwoClickTool.world_ok()` is asked per CLICK instead of per tool.
##
## `slider_link.gd`'s own header says `body_a` is "the rail (usually something
## frozen or heavy)", so a rail bolted to the plaza or to a dev wall is the case
## this tool was written for: a lift that runs up a wall, a piston anchored to
## the ground. That end is `world_ok(true)`.
##
## The CARRIAGE is `body_b`, and the projection in `SliderLink._physics_process`
## writes `rb.global_position`, `rb.global_basis` and `rb.angular_velocity`
## every step — i.e. it MOVES prop B along the rail. The world does not ride a
## rail, and a frozen anchor asked to would simply have those writes bounce off
## a static body while the link reported itself healthy. So the second click
## needs a prop, and says so.
func world_ok(on_first_click: bool) -> bool:
	return on_first_click


func world_refusal() -> String:
	return "the carriage must be a prop  -  the world cannot ride a rail"


func tool_hint() -> String:
	return "%s  -  %.2f m of stroke, friction %.1f  -  wheel sets friction" \
			% [super.tool_hint(), travel, friction]


func settings() -> Array:
	return [
		{"key": "travel", "label": "stroke", "value": travel,
			"min": SliderLink.TRAVEL_MIN, "max": SliderLink.TRAVEL_MAX,
			"step": SliderLink.TRAVEL_STEP, "unit": " m", "fmt": "%.2f"},
		{"key": "friction", "label": "friction", "value": friction,
			"min": SliderLink.FRICTION_MIN, "max": SliderLink.FRICTION_MAX,
			"step": SliderLink.FRICTION_STEP, "unit": " /s", "fmt": "%.1f"},
	]


func set_setting(key: String, value: Variant) -> void:
	match key:
		"travel":
			travel = clampf(float(value), SliderLink.TRAVEL_MIN,
					SliderLink.TRAVEL_MAX)
		"friction":
			friction = clampf(float(value), SliderLink.FRICTION_MIN,
					SliderLink.FRICTION_MAX)


func wheel(up: bool) -> bool:
	set_setting("friction",
			friction + SliderLink.FRICTION_STEP * (1.0 if up else -1.0))
	return true


func _commit(a: RigidBody3D, _pa: Vector3, _na: Vector3,
		b: RigidBody3D, pb: Vector3, nb: Vector3) -> bool:
	var link := SliderLink.slide(a, b, pb, nb, self, travel, friction)
	if link == null:
		return false
	attached.emit(SliderLink.KIND, a, b)
	return true
