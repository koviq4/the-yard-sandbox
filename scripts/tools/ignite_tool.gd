extends SandboxTool
class_name IgniteTool

## IGNITE — one click and the prop is on fire.
##
##     LMB          set the prop under the crosshair alight
##     RMB          put it out
##     mouse wheel  how far the fire will jump, in metres
##     - / =        how long it burns
##
## `fire_link.gd` owns everything a fire IS: the clock, the spread, the one
## damage number, and the fact that a barrel is set off through its own fuse
## rather than through a second explosion. This file is the belt entry, the two
## settings, and the line that tells you what the click will actually do —
## because "how well does a road slab burn" is a question the player cannot
## answer by looking, and §5 says materials are honest in both directions.

var burn_time := FireLink.TIME_DEFAULT
var spread := FireLink.SPREAD_DEFAULT


func tool_name() -> String:
	return "Ignite"


func tool_hint() -> String:
	var p := picked()
	var live: FireLink = FireLink.on_prop(p) if p != null else null
	if live != null:
		return "%s is alight  -  %.1f s left, %d caught from it  -  RMB puts it out" \
				% [SandboxProp.pretty(SandboxProp.prop_id(p)), live.remaining(),
				live.spread_count()]
	if p == null:
		return "point at a prop  -  %.0f s burn, spreads %.2f m  -  wheel sets the spread" \
				% [burn_time, spread]
	# HARD RULE 5, SAID OUT LOUD. A steel girder is going to smoulder for two
	# seconds and pass the fire to nothing, and the only place a player can
	# learn that before clicking is here.
	var fuel := FireLink.fuel_of(p)
	var will := burn_time * fuel
	var jumps := "and spreads" if fuel >= FireLink.SPREAD_FUEL and spread > 0.0 \
			else "and will not spread"
	return "%s (%s) burns %.1f s %s  -  wheel sets the spread" \
			% [SandboxProp.pretty(SandboxProp.prop_id(p)),
			SandboxProp.kind_of(p), will, jumps]


func settings() -> Array:
	return [
		{"key": "time", "label": "burn", "value": burn_time,
			"min": FireLink.TIME_MIN, "max": FireLink.TIME_MAX,
			"step": FireLink.TIME_STEP, "unit": " s", "fmt": "%.0f"},
		{"key": "spread", "label": "spread", "value": spread,
			"min": FireLink.SPREAD_MIN, "max": FireLink.SPREAD_MAX,
			"step": FireLink.SPREAD_STEP, "unit": " m", "fmt": "%.2f"},
	]


func set_setting(key: String, value: Variant) -> void:
	match key:
		"time":
			burn_time = clampf(float(value), FireLink.TIME_MIN, FireLink.TIME_MAX)
		"spread":
			spread = clampf(float(value), FireLink.SPREAD_MIN, FireLink.SPREAD_MAX)


func wheel(up: bool) -> bool:
	set_setting("spread", spread + FireLink.SPREAD_STEP * (1.0 if up else -1.0))
	return true


## The individual prop under the crosshair, resolved through a weld the same way
## every other one-click tool here resolves it.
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
	if FireLink.on_prop(prop) != null:
		# Already alight. A second click does NOT stack a second fire — two
		# clocks disagreeing about when it goes out is not a hotter fire.
		zap(at, p["normal"], 0.45)
		return
	if FireLink.light(prop, self, burn_time, spread) == null:
		return
	attached.emit(FireLink.KIND, prop, null)
	zap(at, p["normal"], 1.0)


func secondary_fire() -> void:
	var p := picked_hit()
	if p.is_empty():
		return
	var live := FireLink.on_prop(p["prop"])
	if live != null:
		live.extinguish()
		zap(p["point"] as Vector3, p["normal"], 0.45)
