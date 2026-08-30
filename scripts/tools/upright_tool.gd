extends SandboxTool
class_name UprightTool

## KEEP-UPRIGHT — one click, and the prop stops falling over.
##
## THE ONLY ONE-CLICK CONSTRAINT ON THE BELT, because it is the only one whose
## second end is the world's own vertical rather than another prop. Click a
## crate and it stands up and stays up; click it again and it re-levels to
## however it is standing NOW (which is how you fit one to something deliberately
## leaning); RMB takes the device off again.
##
## `upright_link.gd` owns the controller — what it holds, what it deliberately
## leaves free (yaw, so a cart can still steer), why the torque comes off the
## inertia tensor rather than the mass, and why it cannot become a catapult.
##
## `-` / `=` set the STRENGTH and the mouse wheel sets the DAMPING, the same
## layout the Elastic uses, and both are printed in the hint line: a device set
## to hold a plank and one set to hold a road slab look identical at the moment
## you click.

var strength := UprightLink.STRENGTH_DEFAULT
var damping := UprightLink.DAMP_DEFAULT


func tool_name() -> String:
	return "Keep-Upright"


func tool_hint() -> String:
	var p := aimed_prop()
	var fitted: UprightLink = UprightLink.on_prop(p) if p != null else null
	var what := "click a prop to hold it upright"
	if fitted != null:
		what = "%s is held (%.1f deg off)  -  click to re-level, RMB removes" \
				% [SandboxProp.pretty(SandboxProp.prop_id(p)), fitted.tilt_degrees()]
	elif p != null:
		what = "hold %s upright" % SandboxProp.pretty(SandboxProp.prop_id(p))
	return "%s  -  strength %.1f, damping %.1f  -  wheel sets damping" \
			% [what, strength, damping]


func settings() -> Array:
	return [
		{"key": "strength", "label": "strength", "value": strength,
			"min": UprightLink.STRENGTH_MIN, "max": UprightLink.STRENGTH_MAX,
			"step": UprightLink.STRENGTH_STEP, "unit": " rad/s", "fmt": "%.1f"},
		{"key": "damping", "label": "damping", "value": damping,
			"min": UprightLink.DAMP_MIN, "max": UprightLink.DAMP_MAX,
			"step": UprightLink.DAMP_STEP, "unit": "", "fmt": "%.1f"},
	]


func set_setting(key: String, value: Variant) -> void:
	match key:
		"strength":
			strength = clampf(float(value), UprightLink.STRENGTH_MIN,
					UprightLink.STRENGTH_MAX)
		"damping":
			damping = clampf(float(value), UprightLink.DAMP_MIN,
					UprightLink.DAMP_MAX)


func wheel(up: bool) -> bool:
	set_setting("damping",
			damping + UprightLink.DAMP_STEP * (1.0 if up else -1.0))
	return true


## The individual prop under the crosshair, resolved through a weld the same way
## `TwoClickTool.picked()` does — a welded member has no colliders of its own.
func picked() -> Dictionary:
	var hit := aim()
	if hit.is_empty():
		return {}
	var body := body_of_collider(hit.get("collider"))
	if body == null:
		return {}
	var part := WeldLink.resolve_part(hit, body)
	if not (part is RigidBody3D) or not part.is_in_group("prop"):
		return {}
	return {"prop": part, "point": hit["position"], "normal": hit.get("normal", Vector3.UP)}


func primary_fire() -> void:
	var p := picked()
	if p.is_empty():
		return
	var prop: RigidBody3D = p["prop"]
	var at: Vector3 = p["point"]
	var live := UprightLink.on_prop(prop)
	if live != null:
		# One device per prop. A second one fighting the first is a wobble, not
		# a stronger hold, so a repeat click RE-LEVELS the one that is there.
		live.relevel(at)
		live.set_strength(strength)
		live.set_damping(damping)
		zap(at, p["normal"], 0.7)
		return
	if UprightLink.fit(prop, at, self, strength, damping) == null:
		return
	attached.emit(UprightLink.KIND, prop, null)
	zap(at, p["normal"], 1.0)


## Take the device off the prop under the crosshair.
func secondary_fire() -> void:
	var p := picked()
	if p.is_empty():
		return
	var live := UprightLink.on_prop(p["prop"])
	if live != null:
		live.break_now()
		zap(p["point"] as Vector3, p["normal"], 0.45)
