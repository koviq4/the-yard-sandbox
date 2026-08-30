extends Node3D
class_name SandboxTool

## THE TOOL BASE. Every held tool in the sandbox is one of these.
##
## Fourteen tools are planned; six construction tools and the Grip Beam exist
## today, and the wheel, thruster, balloon, button, dynamite, colour/material and
## duplicator tools land on top of this class without touching ToolManager. So
## the contract below is the whole framework, and it is deliberately small:
##
##     tool_name()        the label on the device screen and the HUD
##     tool_hint()        the one line of "what do I click" the HUD shows
##     on_selected()      you are now the held tool (reset your state HERE)
##     on_deselected()    someone switched away; drop anything you were holding
##     primary_fire()     left mouse down          / primary_release() on up
##     secondary_fire()   right mouse down         / secondary_release() on up
##     wheel(up)          return true to EAT the wheel (else it cycles tools)
##     ghost()            the 50%-transparent #4a90d9 preview, per §2 rule 6
##     settings()         [{key,label,value,min,max,step,unit,fmt}]
##     set_setting()      the spawn menu and the HUD's -/= keys drive this
##
## WHAT THE BASE GIVES YOU FOR FREE, so a new tool is ~80 lines and not 300:
##
##   * `aim()` / `aimed_body()` — the crosshair ray, cast from the PLAYER'S HEAD
##     (never the camera; see the header of player.gd) and excluding the player.
##   * `zap(point, normal)` — §3's "#f2d43d spark burst plus an afterglow ring".
##     Call it from your fire; do not roll your own effect.
##   * `ghost_of_body(b)` / `ghost_link(a, b)` — the two shapes every tool here
##     needed: highlight the prop you are about to act on, and draw the pending
##     link from your first click to the crosshair.
##   * `fired` / `attached` signals, forwarded by the manager, so the audio wave
##     can hook every tool in the game in one place instead of fourteen.
##
## STATE MUST BE VISIBLE (hard rule 6). A tool that has taken your first click
## and is waiting for the second MUST say so in `ghost()` and in `tool_hint()`.
## If a player cannot see what the next click will do, the tool is not finished.

## Fired the moment the tool commits: the point in the world where it happened.
## The audio wave hangs THE tool zap on this.
signal fired(point: Vector3)
## Fired when a tool creates something persistent — a constraint, a spawned
## entity. `kind` is a short id ("weld", "rope", "axis", "ballsocket",
## "nocollide", "remove"). `b` is null for single-body tools.
signal attached(kind: String, a: Node, b: Node)

const GHOST_ALPHA := 0.5                       ## §3: ghost preview #4a90d9 @ 50%

## Set by ToolManager when it registers this tool. Typed as `Node` and not as
## `ToolManager` ON PURPOSE: GripBeam extends this class AND calls ToolManager's
## statics, so a hard type here would close a script cycle
## (sandbox_tool -> tool_manager -> ... -> grip_beam -> sandbox_tool) and Godot
## resolves those badly. Every call through it is one the manager guarantees.
var manager: Node = null
var _active := false


# =====================================================================
#  identity — what the screen and the HUD say
# =====================================================================
func tool_name() -> String:
	return "Tool"

## Shown under the name on the HUD. Keep it to a few words and CHANGE IT as the
## tool's state changes — this is how a two-click tool tells you it is half-done.
func tool_hint() -> String:
	return ""

## A short id, used by save/load and by the `attached` signal.
func tool_id() -> String:
	return tool_name().to_lower().replace(" ", "_")


# =====================================================================
#  lifecycle
# =====================================================================
func is_active() -> bool:
	return _active

## Called by ToolManager. Subclasses override on_selected/on_deselected, never
## this.
func set_tool_active(on: bool) -> void:
	if on == _active:
		return
	_active = on
	if on:
		on_selected()
	else:
		on_deselected()

func on_selected() -> void:
	pass

func on_deselected() -> void:
	pass


# =====================================================================
#  input
# =====================================================================
func primary_fire() -> void:
	pass

func primary_release() -> void:
	pass

func secondary_fire() -> void:
	pass

func secondary_release() -> void:
	pass

## Return true to consume the wheel. The Grip Beam does while it is carrying
## something (the wheel pushes and pulls the prop); everything else lets it
## through so the wheel cycles tools.
func wheel(_up: bool) -> bool:
	return false


# =====================================================================
#  settings
# =====================================================================
## [{key, label, value, min, max, step, unit, fmt}]. The HUD renders the first
## entry and -/= adjust it; the spawn menu wave renders all of them as §8's
## "settings (sliders/checkboxes) below".
func settings() -> Array:
	return []

func set_setting(_key: String, _value: Variant) -> void:
	pass

## Bump the first setting by `dir` steps. Bound to - and = (see project.godot).
func adjust_setting(dir: int) -> void:
	var s := settings()
	if s.is_empty():
		return
	var e: Dictionary = s[0]
	var step: float = float(e.get("step", 1.0))
	var v: float = float(e.get("value", 0.0)) + step * float(dir)
	v = clampf(v, float(e.get("min", -1e9)), float(e.get("max", 1e9)))
	set_setting(String(e["key"]), v)

## One line for the HUD: "Slack 1.50 m", or "" if the tool has no settings.
##
## IT USED TO SHOUT. `.to_upper()` here put "TORQUE 180 NM" in block capitals
## directly under a tool name set in sentence case ("Wheel") in the same panel,
## which the §8 font wave left behind when it migrated everything else — the
## tool HINT line and the toasts already go through `UiFont.sentence()`. Block
## capitals are also the one case a proportional geometric sans reads worst in,
## and they mangle units: "180 NM" is not a newton-metre.
##
## `UiFont.sentence()` and not `String.capitalize()`, for the reason that
## function's own header gives: Godot's capitalize() is TITLE case and would
## produce "Torque 180 Nm".
func setting_text() -> String:
	var s := settings()
	if s.is_empty():
		return ""
	var e: Dictionary = s[0]
	var fmt: String = String(e.get("fmt", "%.2f"))
	return "%s %s%s" % [UiFont.sentence(String(e.get("label", e["key"]))),
			fmt % float(e.get("value", 0.0)), String(e.get("unit", ""))]


# =====================================================================
#  the ghost preview (§2 hard rule 6, §3 "#4a90d9 @ 50%")
# =====================================================================
## Return {"mesh": Mesh, "xform": Transform3D, "link": PackedVector3Array}.
## `mesh` is drawn in the ghost material at `xform`; `link` is a 2-point pending
## connection drawn as a thin ghost cord. Either half may be omitted.
##
## The DEFAULT is the one every tool here wanted: highlight the prop under the
## crosshair, so you can see what the next click will take before you take it.
func ghost() -> Dictionary:
	return ghost_of_body(aimed_body())


func ghost_of_body(b: Node) -> Dictionary:
	if b == null:
		return {}
	var mi := mesh_of(b)
	if mi == null:
		return {}
	return {"mesh": mi.mesh, "xform": mi.global_transform.scaled_local(Vector3.ONE * 1.03)}


func ghost_link(a: Vector3, b: Vector3) -> PackedVector3Array:
	return PackedVector3Array([a, b])


# =====================================================================
#  aiming — one ray, cast the way the Grip Beam casts it
# =====================================================================
func aim() -> Dictionary:
	return manager.aim() if manager != null else {}

## The physics body under the crosshair, walked up to the prop/limb that owns
## the collider. Null when you are pointing at the world.
func aimed_body() -> PhysicsBody3D:
	var hit := aim()
	if hit.is_empty():
		return null
	return body_of_collider(hit.get("collider"))


## Walk up from whatever a ray struck to the physics body that owns it. A
## PhysicalBone3D wins over anything above it — grabbing or welding a ragdoll
## must take the LIMB under the crosshair, never the skeleton or its owner.
## (GripBeam.target_of() forwards here; it is the same rule for every tool.)
static func body_of_collider(collider: Variant) -> PhysicsBody3D:
	if collider == null or not is_instance_valid(collider):
		return null
	var n := collider as Node
	while n != null:
		if n is PhysicalBone3D:
			return n as PhysicsBody3D
		if n is RigidBody3D:
			return n as PhysicsBody3D
		n = n.get_parent()
	return null


## The first MeshInstance3D belonging to a body, for ghosting and tinting.
static func mesh_of(body: Node) -> MeshInstance3D:
	if body == null or not is_instance_valid(body):
		return null
	for c in body.get_children():
		if c is MeshInstance3D:
			return c as MeshInstance3D
	return null

## Only props (group "prop"). Most tools want this rather than aimed_body(): a
## weld to the plaza is not a weld, it is a freeze.
func aimed_prop() -> RigidBody3D:
	var b := aimed_body()
	if b is RigidBody3D and (b as RigidBody3D).is_in_group("prop"):
		return b as RigidBody3D
	return null


# =====================================================================
#  the zap (§3 "Multi-Tool zap #f2d43d — spark burst + afterglow ring")
# =====================================================================
## Every tool calls this when it commits, and nothing else draws a zap. Emits
## `fired` on the way through so the audio wave gets one hook for all fourteen.
func zap(point: Vector3, normal: Vector3 = Vector3.UP, scale: float = 1.0) -> void:
	if manager != null:
		manager.spawn_zap(point, normal, scale)
	fired.emit(point)
