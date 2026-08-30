extends PlaceTool
class_name EmitterTool

## EMITTER — bolt a bottle on that puffs an effect out of the face you clicked,
## on a timer you set.
##
##     LMB          place an emitter, plume leaving that face
##     RMB          switch the emitter under the crosshair off, or on again
##     mouse wheel  smoke / steam / sparks
##     - / =        the rate, in puffs a second
##
## `emitter_fx.gd` owns the pool and the three effects; `emitter_link.gd` owns
## the mount, the timer and the lit hazard bands. This file is the belt entry
## and the four numbers.
##
## THE HINT LINE NAMES THE EFFECT AND THE RATE IN WORDS, because "3" and "18"
## are not states a player can read, and because an emitter set to one puff a
## second and one set to thirty are two very different objects at the moment you
## click. Same argument `elastic_tool.gd` makes for printing both its numbers.

var rate := EmitterLink.RATE_DEFAULT
var plume := EmitterLink.PLUME_DEFAULT
var effect := EmitterFx.SMOKE


func tool_name() -> String:
	return "Emitter"


func entity_id() -> String:
	return "tool_emitter"


## A vent in the plaza is as real a sandbox move as one on a crate.
func allows_world() -> bool:
	return true


func aimed_emitter() -> EmitterLink:
	var t := target()
	for key in ["body", "prop"]:
		var n: Variant = t.get(key)
		if n != null and n is Node and ToolEntity.is_entity(n as Node, entity_id()):
			return EmitterLink.on_entity(n as Node)
	return null


func tool_hint() -> String:
	var live := aimed_emitter()
	if live != null:
		return "%s, %s at %.0f/s  -  RMB switches it %s" % [
				("running" if live.on else "stopped"), live.effect_name(),
				live.rate, ("off" if live.on else "on")]
	var t := target()
	if t.is_empty():
		return "point at a surface  -  %s at %.0f/s  -  wheel picks the effect" \
				% [EmitterFx.effect_name(effect), rate]
	return "click to bolt an emitter on  -  %s at %.0f/s  -  wheel picks the effect" \
			% [EmitterFx.effect_name(effect), rate]


func settings() -> Array:
	return [
		{"key": "rate", "label": "rate", "value": rate,
			"min": EmitterLink.RATE_MIN, "max": EmitterLink.RATE_MAX,
			"step": EmitterLink.RATE_STEP, "unit": "/s", "fmt": "%.0f"},
		{"key": "effect", "label": "effect", "value": float(effect),
			"min": 0.0, "max": float(EmitterFx.EFFECTS.size() - 1), "step": 1.0,
			"unit": "", "fmt": "%.0f"},
		{"key": "plume", "label": "plume", "value": plume,
			"min": EmitterLink.PLUME_MIN, "max": EmitterLink.PLUME_MAX,
			"step": EmitterLink.PLUME_STEP, "unit": "x", "fmt": "%.1f"},
	]


func set_setting(key: String, value: Variant) -> void:
	match key:
		"rate":
			rate = clampf(float(value), EmitterLink.RATE_MIN, EmitterLink.RATE_MAX)
		"effect":
			effect = posmod(int(round(float(value))), EmitterFx.EFFECTS.size())
		"plume":
			plume = clampf(float(value), EmitterLink.PLUME_MIN, EmitterLink.PLUME_MAX)


func wheel(up: bool) -> bool:
	effect = posmod(effect + (1 if up else -1), EmitterFx.EFFECTS.size())
	return true


func _attach(entity: RigidBody3D, t: Dictionary) -> bool:
	var link := EmitterLink.fit(entity, t.get("prop") as RigidBody3D, self,
			rate, plume, effect, true)
	if link == null:
		return false
	attached.emit(EmitterLink.KIND, entity, t.get("prop"))
	return true


## Switch the emitter under the crosshair. Removal is the Remover's job, exactly
## as it is for every other entity tool on this belt.
func secondary_fire() -> void:
	var live := aimed_emitter()
	if live == null:
		return
	live.set_on(not live.on)
	var t := target()
	zap(t.get("point", live.nozzle_position()) as Vector3,
			t.get("normal", Vector3.UP) as Vector3, 0.45)
