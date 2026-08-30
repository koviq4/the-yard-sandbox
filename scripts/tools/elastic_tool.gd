extends TwoClickTool
class_name ElasticTool

## ELASTIC — a spring between the two points you clicked. It stretches, it pulls
## back, and you can see it doing both because `elastic_link.gd` draws it as a
## real coil whose pitch opens and whose radius necks as it extends.
##
## TWO SETTINGS, AND THEY ARE THE TWO A SPRING HAS. `-` / `=` wind the
## STIFFNESS, because that is the number that decides whether the thing you hung
## on it sags a hand's width or a metre, and it is the one a player reaches for.
## The mouse wheel winds the DAMPING — the same spend of `SandboxTool.wheel()`
## the Wheel, the Thruster and the Hoverball already make, so a bindable-looking
## tool in this belt always has a second live setting under the wheel rather
## than a second gesture to learn. Both are in `settings()` for the spawn menu.
##
## The hint line prints both, because a spring set to zero damping and a spring
## set to critical are two very different objects and nothing else on the screen
## would tell you which one you are about to make.
##
## THE REST LENGTH IS THE GAP YOU CLICKED and is not a setting: an elastic made
## between two points that are 2 m apart is 2 m long and starts at rest, so the
## tool never surprises you by yanking the prop the moment it is made. Pull the
## props apart afterwards and it pulls back.

func tool_name() -> String:
	return "Elastic"


var stiffness := ElasticLink.STIFF_DEFAULT
var damping := ElasticLink.DAMP_DEFAULT


func tool_hint() -> String:
	return "%s  -  %.0f N/m, damping %.2f  -  wheel sets damping" \
			% [super.tool_hint(), stiffness, damping]


func settings() -> Array:
	return [
		{"key": "stiffness", "label": "stiffness", "value": stiffness,
			"min": ElasticLink.STIFF_MIN, "max": ElasticLink.STIFF_MAX,
			"step": ElasticLink.STIFF_STEP, "unit": " n/m", "fmt": "%.0f"},
		{"key": "damping", "label": "damping", "value": damping,
			"min": ElasticLink.DAMP_MIN, "max": ElasticLink.DAMP_MAX,
			"step": ElasticLink.DAMP_STEP, "unit": "", "fmt": "%.2f"},
	]


func set_setting(key: String, value: Variant) -> void:
	match key:
		"stiffness":
			stiffness = clampf(float(value), ElasticLink.STIFF_MIN,
					ElasticLink.STIFF_MAX)
		"damping":
			damping = clampf(float(value), ElasticLink.DAMP_MIN,
					ElasticLink.DAMP_MAX)


func wheel(up: bool) -> bool:
	set_setting("damping", damping + ElasticLink.DAMP_STEP * (1.0 if up else -1.0))
	return true


func _commit(a: RigidBody3D, pa: Vector3, _na: Vector3,
		b: RigidBody3D, pb: Vector3, _nb: Vector3) -> bool:
	var link := ElasticLink.stretch(a, pa, b, pb, stiffness, damping, self)
	if link == null:
		return false
	attached.emit(ElasticLink.KIND, a, b)
	return true
