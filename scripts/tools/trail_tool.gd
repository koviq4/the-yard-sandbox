extends SandboxTool
class_name TrailTool

## TRAIL — one click, and the prop leaves a coloured ribbon behind it.
##
##     LMB          fit a trail at the point you clicked (again to re-anchor)
##     RMB          take it off
##     mouse wheel  the colour, from §3's palette
##     - / =        the length, in metres of path
##
## A ONE-CLICK TOOL, like the Keep-Upright, because a trail has one end. Where
## you click matters: `trail_link.gd` anchors the ribbon at that point in the
## prop's own frame, so clicking the tip of a spinner arm draws the arc the TIP
## takes and clicking its hub draws a small circle. That is the aim.
##
## THE LENGTH IS METRES OF PATH AND THE HINT SAYS SO, because the obvious
## implementation — "keep the last N samples" — makes a setting whose meaning
## depends on how fast the prop happens to be going. The link's header has the
## argument; this file only has to name the unit.

var length := TrailLink.LENGTH_DEFAULT
var width := TrailLink.WIDTH_DEFAULT
var hue := 0


func tool_name() -> String:
	return "Trail"


func tool_hint() -> String:
	var p := picked()
	var fitted: TrailLink = TrailLink.on_prop(p) if p != null else null
	var what := "click a prop to give it a trail"
	if fitted != null:
		what = "%s has a %s trail (%.1f m of path drawn)  -  click to re-anchor, RMB removes" \
				% [SandboxProp.pretty(SandboxProp.prop_id(p)), fitted.hue_name(),
				fitted.path_length()]
	elif p != null:
		what = "give %s a %s trail" % [SandboxProp.pretty(SandboxProp.prop_id(p)),
				TrailLink.HUE_NAMES[posmod(hue, TrailLink.HUE_NAMES.size())]]
	return "%s  -  %.1f m long  -  wheel picks the colour" % [what, length]


func settings() -> Array:
	return [
		{"key": "length", "label": "length", "value": length,
			"min": TrailLink.LENGTH_MIN, "max": TrailLink.LENGTH_MAX,
			"step": TrailLink.LENGTH_STEP, "unit": " m", "fmt": "%.1f"},
		{"key": "colour", "label": "colour", "value": float(hue),
			"min": 0.0, "max": float(TrailLink.HUES.size() - 1), "step": 1.0,
			"unit": "", "fmt": "%.0f"},
		{"key": "width", "label": "width", "value": width,
			"min": TrailLink.WIDTH_MIN, "max": TrailLink.WIDTH_MAX,
			"step": TrailLink.WIDTH_STEP, "unit": " m", "fmt": "%.2f"},
	]


func set_setting(key: String, value: Variant) -> void:
	match key:
		"length":
			length = clampf(float(value), TrailLink.LENGTH_MIN, TrailLink.LENGTH_MAX)
		"colour":
			hue = posmod(int(round(float(value))), TrailLink.HUES.size())
		"width":
			width = clampf(float(value), TrailLink.WIDTH_MIN, TrailLink.WIDTH_MAX)


func wheel(up: bool) -> bool:
	hue = posmod(hue + (1 if up else -1), TrailLink.HUES.size())
	return true


## The individual prop under the crosshair, resolved through a weld the same way
## `TwoClickTool.picked()` does — a welded member has no colliders of its own.
func picked() -> RigidBody3D:
	var d := picked_hit()
	return d.get("prop") as RigidBody3D if not d.is_empty() else null


func picked_hit() -> Dictionary:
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


func ghost() -> Dictionary:
	return ghost_of_body(picked())


func primary_fire() -> void:
	var p := picked_hit()
	if p.is_empty():
		return
	var prop: RigidBody3D = p["prop"]
	var at: Vector3 = p["point"]
	var live := TrailLink.on_prop(prop)
	if live != null:
		# One ribbon per prop: a second one from the same point is not a
		# brighter ribbon, it is z-fighting. A repeat click MOVES the one that
		# is there to where you just clicked, and re-colours it.
		live.reanchor(at)
		live.set_length(length)
		live.set_width(width)
		live.set_hue(hue)
		zap(at, p["normal"], 0.7)
		return
	if TrailLink.fit(prop, at, self, length, width, hue) == null:
		return
	attached.emit(TrailLink.KIND, prop, null)
	zap(at, p["normal"], 1.0)


func secondary_fire() -> void:
	var p := picked_hit()
	if p.is_empty():
		return
	var live := TrailLink.on_prop(p["prop"])
	if live != null:
		live.break_now()
		zap(p["point"] as Vector3, p["normal"], 0.45)
