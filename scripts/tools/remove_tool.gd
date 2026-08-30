extends SandboxTool
class_name RemoveTool

## REMOVER — delete what you shoot.
##
## THE CONFIRMATION IS THE HARD PART, not the deletion. A prop that simply
## vanishes on click is indistinguishable from a prop that fell through the
## floor, from a click that missed, and from a frame drop; hard rule 6 applies to
## a thing STOPPING existing as much as to it existing. So a removal is three
## things the player can see:
##
##   1. the ghost preview, before you commit: the prop under the crosshair is
##      already outlined in §3's #4a90d9, so you know exactly which crate in a
##      stack is going;
##   2. the zap, at the prop's centre and scaled to the prop, so a girder makes a
##      bigger flash than a plank;
##   3. a COLLAPSE: a ghost copy of the prop's own mesh, left behind for a fifth
##      of a second and shrunk to nothing about its centre. The eye reads that as
##      "it went", where a cut reads as "the frame glitched".
##
## Removing a prop tears down every constraint attached to it - ToolConstraint
## does that itself, on tree_exiting - and a welded assembly re-forms without the
## piece you took, because the weld graph is rebuilt from the surviving edges.
## Take the middle crate out of a welded bridge and you get two welded halves.

const COLLAPSE_TIME := 0.20
const ZAP_SCALE_MIN := 0.6
const ZAP_SCALE_MAX := 2.0

static var _ghost_mat: Material = preload("res://assets/materials/mat_ghost.tres")


func tool_name() -> String:
	return "Remover"


func tool_hint() -> String:
	return "click to delete"


func primary_fire() -> void:
	var hit := aim()
	if hit.is_empty():
		return
	var body := body_of_collider(hit.get("collider"))
	if body == null:
		return
	var part := WeldLink.resolve_part(hit, body)
	if not (part is RigidBody3D) or not part.is_in_group("prop"):
		return
	var prop: RigidBody3D = part
	var centre := prop.global_position
	var size := _radius_of(prop)
	_collapse(prop)
	zap(centre, (hit.get("normal", Vector3.UP) as Vector3),
			clampf(size * 1.6, ZAP_SCALE_MIN, ZAP_SCALE_MAX))
	attached.emit("remove", prop, null)
	prop.queue_free()


func ghost() -> Dictionary:
	var hit := aim()
	if hit.is_empty():
		return {}
	var body := body_of_collider(hit.get("collider"))
	if body == null:
		return {}
	var part := WeldLink.resolve_part(hit, body)
	if not (part is RigidBody3D) or not part.is_in_group("prop"):
		return {}
	return ghost_of_body(part)


static func _radius_of(prop: RigidBody3D) -> float:
	if prop.has_meta("prop_meta"):
		var pm: Variant = prop.get_meta("prop_meta")
		if pm is Dictionary and (pm as Dictionary).has("size"):
			var s: Array = (pm as Dictionary)["size"]
			return 0.5 * Vector3(float(s[0]), float(s[1]), float(s[2])).length()
	return 0.5


## The ghost copy that shrinks where the prop was.
func _collapse(prop: RigidBody3D) -> void:
	if manager == null:
		return
	collapse(get_tree().current_scene, prop)


## ...and the same thing without a tool in your hands. The C context menu has a
## REMOVE row, and a prop deleted from the menu that simply vanished while a
## prop deleted with this tool collapsed would be two different removals in one
## game. Static and hostless so the menu can call it without pretending to be a
## tool; the argument for why a removal needs a visible exit at all is in this
## file's header.
static func collapse(host: Node, prop: RigidBody3D) -> void:
	if host == null or prop == null or not is_instance_valid(prop):
		return
	var mi := mesh_of(prop)
	if mi == null or mi.mesh == null:
		return
	var ghost_mi := MeshInstance3D.new()
	ghost_mi.mesh = mi.mesh
	ghost_mi.material_override = _ghost_mat
	ghost_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	host.add_child(ghost_mi)
	ghost_mi.global_transform = mi.global_transform
	var tw := ghost_mi.create_tween()
	tw.tween_property(ghost_mi, "scale", Vector3.ONE * 0.02, COLLAPSE_TIME) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(ghost_mi.queue_free)
