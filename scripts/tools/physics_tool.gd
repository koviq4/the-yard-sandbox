extends SandboxTool
class_name PhysicsTool

## PHYSICS — change one prop's gravity, friction and bounciness, each on its own.
##
##     LMB          fit the device (again to push the settings onto it)
##     RMB          put the prop back to the way it was made
##     mouse wheel  the bounciness
##     - / =        the gravity multiplier
##
## `physics_link.gd` owns the arithmetic and the argument. Two things about it
## belong in the player's head rather than in a header, and this file is where
## they are said:
##
##   * **GRAVITY IS A MULTIPLIER ON WHATEVER THE WORLD IS SET TO**, not an
##     absolute. The hint line therefore prints BOTH — "gravity 0.5x = 4.90
##     m/s^2" on Earth and "= 0.81 m/s^2" on the Moon — because a bare "0.5x" is
##     a number whose meaning changes when somebody opens the environment
##     panel, and a bare "4.90"
##     is a lie the moment they do.
##   * **FRICTION IS A MULTIPLIER TOO, and the rain still reaches it**, so the
##     hint prints the figure the solver is actually using.
##
## HARD RULE 5 CUTS BOTH WAYS HERE and it is the reason the tag exists: a
## frictionless crate cannot LOOK frictionless, so the prop wears a plate with
## three bars on it and the hint reads the three numbers out. "The tool must say
## so in the HUD" is the rule's own escape clause and this is it.

var gravity := PhysicsLink.G_DEFAULT
var friction := PhysicsLink.MU_DEFAULT
var bounce := 0.30


func tool_name() -> String:
	return "Physics"


func tool_hint() -> String:
	var p := picked()
	var live: PhysicsLink = PhysicsLink.on_prop(p) if p != null else null
	if live != null:
		return "%s: gravity %.1fx = %.2f m/s2, friction %.1fx = %.2f, bounce %.2f  -  RMB resets it" \
				% [SandboxProp.pretty(SandboxProp.prop_id(p)), live.gravity,
				live.effective_gravity(), live.friction,
				live.effective_friction(), live.effective_bounce()]
	var g_now := WorldGravity.world_g() * gravity
	if p == null:
		return "point at a prop  -  gravity %.1fx = %.2f m/s2, friction %.1fx, bounce %.2f" \
				% [gravity, g_now, friction, bounce]
	return "give %s gravity %.1fx = %.2f m/s2, friction %.1fx = %.2f, bounce %.2f" \
			% [SandboxProp.pretty(SandboxProp.prop_id(p)), gravity, g_now,
			friction, PhysicsLink.base_friction(p) * Props.friction_scale() * friction,
			bounce]


func settings() -> Array:
	return [
		{"key": "gravity", "label": "gravity", "value": gravity,
			"min": PhysicsLink.G_MIN, "max": PhysicsLink.G_MAX,
			"step": PhysicsLink.G_STEP, "unit": "x", "fmt": "%.1f"},
		{"key": "friction", "label": "friction", "value": friction,
			"min": PhysicsLink.MU_MIN, "max": PhysicsLink.MU_MAX,
			"step": PhysicsLink.MU_STEP, "unit": "x", "fmt": "%.1f"},
		{"key": "bounce", "label": "bounce", "value": bounce,
			"min": PhysicsLink.E_MIN, "max": PhysicsLink.E_MAX,
			"step": PhysicsLink.E_STEP, "unit": "", "fmt": "%.2f"},
	]


func set_setting(key: String, value: Variant) -> void:
	match key:
		"gravity":
			gravity = clampf(float(value), PhysicsLink.G_MIN, PhysicsLink.G_MAX)
		"friction":
			friction = clampf(float(value), PhysicsLink.MU_MIN, PhysicsLink.MU_MAX)
		"bounce":
			bounce = clampf(float(value), PhysicsLink.E_MIN, PhysicsLink.E_MAX)


func wheel(up: bool) -> bool:
	set_setting("bounce", bounce + PhysicsLink.E_STEP * (1.0 if up else -1.0))
	return true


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
	var live := PhysicsLink.on_prop(prop)
	if live != null:
		# One device per prop: a second one is two things writing the same
		# `gravity_scale` on alternate frames. A repeat click PUSHES the tool's
		# current settings onto the one that is there, which is how you tune a
		# prop by clicking it again.
		live.set_gravity(gravity)
		live.set_friction(friction)
		live.set_bounce(bounce)
		zap(at, p["normal"], 0.7)
		return
	if PhysicsLink.fit(prop, at, self, gravity, friction, bounce) == null:
		return
	attached.emit(PhysicsLink.KIND, prop, null)
	zap(at, p["normal"], 1.0)


## Put the prop back the way it was made, and take the tag off with it — a
## device sitting there reading "1.0x, 1.0x, as built" is a tag that says
## nothing, and hard rule 6 cuts that way too.
func secondary_fire() -> void:
	var p := picked_hit()
	if p.is_empty():
		return
	var live := PhysicsLink.on_prop(p["prop"])
	if live != null:
		live.break_now()
		zap(p["point"] as Vector3, p["normal"], 0.45)
