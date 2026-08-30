extends TwoClickTool
class_name PulleyTool

## PULLEY — one rope over a fixed point, so that one prop rising lowers another.
##
## THREE CLICKS, AND THE MIDDLE ONE IS THE POINT OF THE TOOL. Prop A, then the
## place the rope runs over, then prop B. Everything else on this belt takes two
## clicks and this one genuinely needs a third: a pulley is defined by WHERE it
## hangs — the same two crates over a beam two metres higher are a different
## machine from the same two crates over a beam ten metres higher — and there is
## no honest way to guess that point from the two props.
##
## So the tool is a `TwoClickTool` with one stage inserted, which keeps the
## pending selection, the cancel on RMB, the cancel on switching away, the ghost
## cord and the "which prop was A" hint line rather than growing a second copy of
## all of it. The middle click is the only one that may land on ANYTHING — the
## world, the plaza, a frozen crate, the underside of a gantry you built — since
## the sheave is a world coordinate and not a body (`pulley_link.gd` says why).
##
## `-` / `=` set the SLACK, in metres of rope beyond the two straight legs, the
## same setting and the same units the Rope tool has. It defaults SHORT: a
## pulley you cannot feel on the first frame is a pulley you will think is
## broken.

var slack := PulleyLink.SLACK_DEFAULT

var _anchor := Vector3.ZERO
var _have_anchor := false


func tool_name() -> String:
	return "Pulley"


## THE TWO LOADS ARE PROPS; THE SHEAVE IS ALREADY THE WORLD.
##
## The middle click has ALWAYS landed on anything at all — the plaza, a dev
## wall, the underside of a gantry — because the sheave is a world coordinate
## and not a body (`pulley_link.gd` says why), so the one place a pulley wants
## the world it already has it.
##
## The two ENDS deliberately do not take one. A pulley is a machine: one prop
## rising lowers the other, and `tool_pulley` measures it as an Atwood machine
## against `(m1-m2)g/(m1+m2)`. Hang one leg on a `WorldAnchor` and the far leg
## can never pay out, so the whole thing degenerates into a rope with a bend in
## it — which the Rope tool already makes, over the same fixed point, with a
## real catenary and one click fewer. A tool that silently becomes a worse copy
## of another tool is worse than a tool that says no.
func world_ok(_on_first_click: bool) -> bool:
	return false


func world_refusal() -> String:
	return "a pulley needs two props  -  the SHEAVE is the world end"


func tool_hint() -> String:
	if _first != null and is_instance_valid(_first):
		if _have_anchor:
			return "prop A is %s, sheave hung  -  now click prop B  -  RMB cancels" \
					% _first_label()
		return "prop A is %s  -  now click the point the rope runs OVER  -  RMB cancels" \
				% _first_label()
	return "click prop A, then the point it hangs over, then prop B"


func _clear_pending() -> void:
	super._clear_pending()
	_have_anchor = false


func settings() -> Array:
	return [{"key": "slack", "label": "slack", "value": slack,
			"min": PulleyLink.SLACK_MIN, "max": PulleyLink.SLACK_MAX,
			"step": PulleyLink.SLACK_STEP, "unit": " m", "fmt": "%.2f"}]


func set_setting(key: String, value: Variant) -> void:
	if key == "slack":
		slack = clampf(float(value), PulleyLink.SLACK_MIN, PulleyLink.SLACK_MAX)


# =====================================================================
#  the three clicks
# =====================================================================
func primary_fire() -> void:
	# --- 1. prop A ---------------------------------------------------------
	if _first == null or not is_instance_valid(_first):
		var p := picked()
		if p.is_empty():
			return
		_first = p["prop"]
		_first_local = _first.global_transform.affine_inverse() * (p["point"] as Vector3)
		_first_normal = p["normal"]
		_have_anchor = false
		zap(p["point"] as Vector3, p["normal"], 0.45)
		return

	# --- 2. the sheave, on anything at all ---------------------------------
	if not _have_anchor:
		var hit := aim()
		if hit.is_empty():
			return
		_anchor = hit["position"]
		_have_anchor = true
		zap(_anchor, hit.get("normal", Vector3.UP), 0.6)
		return

	# --- 3. prop B ---------------------------------------------------------
	var q := picked()
	if q.is_empty():
		return
	var b: RigidBody3D = q["prop"]
	if b == _first:
		return
	var a := _first
	var pa: Vector3 = a.global_transform * _first_local
	_clear_pending()
	if PulleyLink.rig(a, pa, b, q["point"], _anchor, slack, self) != null:
		attached.emit(PulleyLink.KIND, a, b)
		zap(q["point"] as Vector3, q["normal"], 1.0)


func ghost() -> Dictionary:
	var p := picked()
	var g: Dictionary = ghost_of_body(p.get("prop")) if not p.is_empty() else {}
	if _first != null and is_instance_valid(_first):
		var to: Vector3 = p["point"] if not p.is_empty() else _crosshair_point()
		# Once the sheave is hung, the pending cord is the leg you are about to
		# make — from the wheel to wherever the crosshair is. Before that it is
		# the first leg, from prop A to the point you are about to hang it from.
		var from: Vector3 = _anchor if _have_anchor \
				else _first.global_transform * _first_local
		g["link"] = ghost_link(from, to)
	return g
