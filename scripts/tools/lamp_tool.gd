extends PlaceTool
class_name LampTool

## LAMP — bolt an aimable floodlight onto the face you clicked, or onto the
## world, and it lights what it is pointing at.
##
##     LMB          place a floodlight, throwing its cone out of that face
##     RMB          switch the floodlight under the crosshair off, or on again
##     mouse wheel  the beam spread
##     - / =        the brightness
##
## IT GOES ON A PROP, so a lamp rides a contraption: `LampLink` welds it exactly
## as the Thruster tool welds a jet, which means a lamp bolted to a cart drives
## with the cart and a lamp on a spinner sweeps the yard. `allows_world()` is
## true as well, because a floodlight standing on the plaza pointing at a build
## is the other half of what the tool is for, and a lamp stuck to the world is
## simply frozen where you put it (`button_link.gd` does the same).
##
## ---------------------------------------------------------------------------
## THE POOL, AND WHY RMB IS A SWITCH RATHER THAN A REMOVER
## ---------------------------------------------------------------------------
## §4 caps the whole game at eight realtime lights and the Yard has spent five,
## so `LightPool` lends out three and the ninth floodlight you place takes the
## oldest one's slot. **The hint line says which of those two you are about to
## do before you click**, and it counts: "2 of 3 casting" while there is room,
## "takes the light from the oldest lamp" once there is not. A tool that
## silently produced a dark lamp would be a tool that ate the click.
##
## RMB is therefore a SWITCH and not a remove. Every other entity tool in the
## belt leaves removal to the Remover, and switching is the gesture this tool
## actually needs: it is how you hand the pool's light back to the lamp you
## wanted lit, and it is the only control in the game over a resource the player
## can otherwise only lose.

var energy := LampLink.ENERGY_DEFAULT
var spread := LampLink.SPREAD_DEFAULT
var tilt := LampLink.TILT_DEFAULT
var reach := LampLink.RANGE_DEFAULT


func tool_name() -> String:
	return "Lamp"


func entity_id() -> String:
	return "tool_lamp"


## A floodlight on the plaza is a real sandbox move. See the header.
func allows_world() -> bool:
	return true


# =====================================================================
#  what the next click does  (§2 hard rule 6)
# =====================================================================
## The floodlight under the crosshair, if the crosshair is on one. Resolved
## through the weld the same way every other tool resolves a welded member.
func aimed_lamp() -> LampLink:
	var t := target()
	var b: Variant = t.get("body")
	if b == null or not (b is Node):
		return null
	if ToolEntity.is_entity(b as Node, entity_id()):
		return LampLink.on_entity(b as Node)
	var p: Variant = t.get("prop")
	if p != null and ToolEntity.is_entity(p as Node, entity_id()):
		return LampLink.on_entity(p as Node)
	return null


func tool_hint() -> String:
	var live := aimed_lamp()
	if live != null:
		return "%s  -  RMB switches it %s  -  %s" % [
				("casting" if live.casting() else "on standby" if live.on else "off"),
				("off" if live.on else "on"), _budget()]
	var t := target()
	if t.is_empty():
		return "point at a surface  -  %s" % _budget()
	return "click to bolt a floodlight on  -  %.0f deg, %.1f bright  -  %s" \
			% [spread, energy, _budget()]


## THE POOL'S STATE, IN WORDS, BEFORE THE CLICK. See the header.
func _budget() -> String:
	var used := LightPool.in_use()
	var cap := LightPool.capacity()
	if used < cap:
		return "%d of %d lights in use" % [used, cap]
	return "%d of %d in use  -  the next takes the oldest lamp's" % [used, cap]


# =====================================================================
#  settings
# =====================================================================
func settings() -> Array:
	return [
		{"key": "brightness", "label": "brightness", "value": energy,
			"min": LampLink.ENERGY_MIN, "max": LampLink.ENERGY_MAX,
			"step": LampLink.ENERGY_STEP, "unit": "", "fmt": "%.1f"},
		{"key": "spread", "label": "spread", "value": spread,
			"min": LampLink.SPREAD_MIN, "max": LampLink.SPREAD_MAX,
			"step": LampLink.SPREAD_STEP, "unit": " deg", "fmt": "%.0f"},
		{"key": "tilt", "label": "tilt", "value": tilt,
			"min": LampLink.TILT_MIN, "max": LampLink.TILT_MAX,
			"step": LampLink.TILT_STEP, "unit": " deg", "fmt": "%.0f"},
		{"key": "range", "label": "range", "value": reach,
			"min": LampLink.RANGE_MIN, "max": LampLink.RANGE_MAX,
			"step": LampLink.RANGE_STEP, "unit": " m", "fmt": "%.0f"},
	]


func set_setting(key: String, value: Variant) -> void:
	match key:
		"brightness":
			energy = clampf(float(value), LampLink.ENERGY_MIN, LampLink.ENERGY_MAX)
		"spread":
			spread = clampf(float(value), LampLink.SPREAD_MIN, LampLink.SPREAD_MAX)
		"tilt":
			tilt = clampf(float(value), LampLink.TILT_MIN, LampLink.TILT_MAX)
		"range":
			reach = clampf(float(value), LampLink.RANGE_MIN, LampLink.RANGE_MAX)


func wheel(up: bool) -> bool:
	set_setting("spread", spread + LampLink.SPREAD_STEP * (1.0 if up else -1.0))
	return true


# =====================================================================
#  firing
# =====================================================================
func _attach(entity: RigidBody3D, t: Dictionary) -> bool:
	var link := LampLink.fit(entity, t.get("prop") as RigidBody3D, self,
			energy, spread, tilt, reach, true)
	if link == null:
		return false
	attached.emit(LampLink.KIND, entity, t.get("prop"))
	return true


## Switch the floodlight under the crosshair. Not a remove — see the header.
func secondary_fire() -> void:
	var live := aimed_lamp()
	if live == null:
		return
	live.set_on(not live.on)
	var t := target()
	zap(t.get("point", live.lens_position()) as Vector3,
			t.get("normal", Vector3.UP) as Vector3, 0.45)
