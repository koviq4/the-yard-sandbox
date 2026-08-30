extends SandboxTool
class_name DuplicatorTool

## DUPLICATOR — copy a whole welded contraption and paste a working, independent
## copy of it. The fourteenth and last of the brief's tools, and §9's
## "duplicate a welded contraption and paste a working copy".
##
##     LMB (empty)   copy the assembly the crosshair is on
##     LMB (loaded)  paste it where the crosshair is pointing
##     RMB           drop the copy you are carrying
##
## ---------------------------------------------------------------------------
## IT COPIES THE MACHINE, NOT THE PROP
## ---------------------------------------------------------------------------
## `SandboxState.assembly_of()` walks the WHOLE constraint graph out from the
## prop you clicked — not just the weld graph — so one click on a cart's deck
## takes the deck, both rails, the two welds, all four wheels, the four hinges
## they ride on, and the number keys those hinges are bound to. Ropes, hinges,
## ball sockets, no-collides, thrusters, balloons, buttons and charges come the
## same way, with the settings each of them was placed with.
##
## **AND IT IS THE SERIALISER THAT DOES IT, not a second copy routine.** The
## clipboard is exactly the Dictionary a save file holds, captured by
## `capture_body()`/`capture_links()` and rebuilt by `SandboxState.restore()`
## through each link's OWN factory. That is worth more than the code it saves:
## it means a contraption that survives save/load survives duplication by
## construction, there is no second list of "fields a wheel has" to fall behind
## `wheel_link.gd`, and a copy the tools could not have built cannot be pasted.
##
## ---------------------------------------------------------------------------
## WHERE IT LANDS
## ---------------------------------------------------------------------------
## The capture is made relative to the assembly's FOOTPRINT ANCHOR — the centre
## of its collider bounding box in X and Z, its very lowest point in Y — so
## pasting puts the machine standing on the spot under the crosshair rather than
## buried to its axles or hovering. Orientation is kept in WORLD axes: a copy
## comes out facing the way the original faces, whichever way you happen to be
## looking. A duplicator that rotated the copy to your view would make it
## impossible to lay two identical machines side by side, which is most of what
## anybody duplicates a machine for.
##
## ---------------------------------------------------------------------------
## HARD RULE 6: THE GHOST IS THE WHOLE ASSEMBLY
## ---------------------------------------------------------------------------
## The framework's shared ghost (`ToolManager._ghost`) draws ONE mesh, which is
## right for every other tool and useless here — a cart is eleven meshes. So
## this tool carries its own ghost: a `top_level` container of MeshInstance3Ds,
## one per part, captured off the real nodes at copy time, all wearing the same
## shared `mat_ghost.tres` (§3's `#4a90d9` at 50%) that every other preview in
## the game wears. It follows the crosshair at exactly the transform the paste
## will use, so what you see is what you get, and it answers `show_device()` so
## the world-pixel audits still get a frame with nothing but world in it.
##
## Before anything is copied the ghost is the ordinary one: a highlight over the
## individual prop the click will take, so "which contraption am I about to
## copy" is visible too.

## How far above the surface under the crosshair the copy's lowest point is
## placed. Same argument as `PlaceTool.CLEARANCE`: two colliders exactly
## coincident at a face is the contact configuration solvers disagree about.
const CLEARANCE := 0.01

## Where the ghost goes when the crosshair is on nothing at all.
const FREE_REACH := 6.0

static var _GHOST_MAT: Material = preload("res://assets/materials/mat_ghost.tres")

var _clip: Dictionary = {}          ## the captured assembly, anchor-relative
var _parts: Array = []              ## [{mesh, xform}] for the ghost, anchor-relative
var _ghost_root: Node3D
var _allowed := true


# =====================================================================
#  identity
# =====================================================================
func tool_name() -> String:
	return "Duplicator"


func has_copy() -> bool:
	return not _clip.is_empty()


## How many props are on the clipboard. A scenario asserts on this rather than
## on the tool having "done something".
func copied_parts() -> int:
	return (_clip.get("props", []) as Array).size() if has_copy() else 0


func copied_links() -> int:
	return (_clip.get("links", []) as Array).size() if has_copy() else 0


func tool_hint() -> String:
	if has_copy():
		return "click to paste %d parts  -  RMB drops the copy" % copied_parts()
	var p := picked()
	if p == null:
		return "point at a contraption and click to copy it"
	return "click to copy this %d-part contraption" \
			% SandboxState.assembly_of(p).size()


func setting_text() -> String:
	return "%d parts / %d links" % [copied_parts(), copied_links()] if has_copy() \
			else "Empty"


# =====================================================================
#  lifecycle
# =====================================================================
func _ready() -> void:
	_ghost_root = Node3D.new()
	_ghost_root.name = "DuplicatorGhost"
	# top_level: this node hangs off the tool mount, which rides the camera, and
	# the ghost has to sit still in the world where the paste will land.
	_ghost_root.top_level = true
	_ghost_root.visible = false
	add_child(_ghost_root)


func on_selected() -> void:
	_refresh_ghost()


func on_deselected() -> void:
	# The clipboard SURVIVES a tool switch on purpose — copy a cart, switch to
	# the Grip Beam to clear a space for it, switch back and paste. Only the
	# picture goes away.
	if _ghost_root != null:
		_ghost_root.visible = false


## `ToolManager.set_overlays_visible()` reaches every tool through this, for the
## scenarios calibrated against frames that contain only world.
func show_device(on: bool) -> void:
	_allowed = on
	if not on and _ghost_root != null:
		_ghost_root.visible = false


# =====================================================================
#  the target
# =====================================================================
## The INDIVIDUAL prop under the crosshair — through `WeldLink.resolve_part()`,
## because a welded member has no colliders of its own. Any member of an
## assembly is a valid handle on the whole of it, so which one this returns only
## matters for the highlight.
func picked() -> RigidBody3D:
	var hit := aim()
	if hit.is_empty():
		return null
	var body := body_of_collider(hit.get("collider"))
	if body == null:
		return null
	var part := WeldLink.resolve_part(hit, body)
	if part is RigidBody3D and part.is_in_group("prop"):
		return part as RigidBody3D
	return null


## Where the copy's footprint anchor goes: the point under the crosshair, lifted
## clear of the surface. With nothing under the crosshair it stands out along
## the aim line, so the ghost still tracks where you are looking instead of
## disappearing.
func paste_transform() -> Transform3D:
	var hit := aim()
	if not hit.is_empty():
		return Transform3D(Basis.IDENTITY,
				(hit["position"] as Vector3) + Vector3.UP * CLEARANCE)
	var cam: Camera3D = manager.camera() if manager != null else null
	if cam == null:
		return Transform3D.IDENTITY
	var origin: Vector3 = manager.player().aim_origin() \
			if manager != null and manager.player() != null else cam.global_position
	return Transform3D(Basis.IDENTITY, origin - cam.global_basis.z * FREE_REACH)


# =====================================================================
#  the ghost
# =====================================================================
## The framework's single-mesh ghost is used only while the clipboard is empty
## (highlight what the click will copy); once something is on the clipboard this
## tool draws the whole assembly itself and the shared one is withdrawn, so the
## two can never both be up at once.
func ghost() -> Dictionary:
	if has_copy():
		return {}
	return ghost_of_body(picked())


func _process(_delta: float) -> void:
	if _ghost_root == null:
		return
	if not is_active() or not has_copy() or not _allowed:
		_ghost_root.visible = false
		return
	_ghost_root.global_transform = paste_transform()
	_ghost_root.visible = true


func _refresh_ghost() -> void:
	if _ghost_root == null:
		return
	for c in _ghost_root.get_children():
		_ghost_root.remove_child(c)
		c.queue_free()
	for e in _parts:
		var d: Dictionary = e
		var mi := MeshInstance3D.new()
		mi.mesh = d["mesh"] as Mesh
		mi.transform = d["xform"] as Transform3D
		mi.material_override = _GHOST_MAT
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		_ghost_root.add_child(mi)


## Is the whole-assembly preview really on screen? A scenario checks this rather
## than trusting that the code which sets it ran.
func ghost_visible() -> bool:
	return _ghost_root != null and _ghost_root.visible \
			and _ghost_root.get_child_count() > 0


func ghost_parts() -> int:
	return _ghost_root.get_child_count() if _ghost_root != null else 0


func ghost_transform() -> Transform3D:
	return _ghost_root.global_transform if _ghost_root != null else Transform3D.IDENTITY


# =====================================================================
#  copy
# =====================================================================
func primary_fire() -> void:
	if has_copy():
		_paste()
	else:
		_copy()


func secondary_fire() -> void:
	clear_copy()


func clear_copy() -> void:
	_clip = {}
	_parts.clear()
	_refresh_ghost()
	if _ghost_root != null:
		_ghost_root.visible = false


func _copy() -> void:
	var p := picked()
	if p == null:
		return
	var data := SandboxState.capture_assembly(p)
	if data.is_empty() or (data["props"] as Array).is_empty():
		return
	var bodies := SandboxState.assembly_of(p)
	var anchor := Transform3D(Basis.IDENTITY, SandboxState.footprint_anchor(bodies))
	var inv := anchor.affine_inverse()
	# The ghost meshes are taken off the LIVE nodes rather than re-loaded from
	# the prop library: it is the same Mesh resource either way, it costs no
	# load, and it is the only version that is guaranteed to match what is
	# standing in front of the player right now.
	_parts.clear()
	for b in bodies:
		var mi := mesh_of(b)
		if mi != null and mi.mesh != null:
			_parts.append({"mesh": mi.mesh, "xform": inv * mi.global_transform})
	_clip = data
	_refresh_ghost()
	var hit := aim()
	zap(hit.get("position", p.global_position) as Vector3,
			hit.get("normal", Vector3.UP) as Vector3, 0.8)


# =====================================================================
#  paste
# =====================================================================
## ONE PASTE IS ONE ACT. It goes through `Sandbox.paste()` rather than calling
## the serialiser here, because a restore run with recording ON would fire
## `Props.spawned` for every rebuilt body and put eleven separate spawn entries
## on the undo stack for one click. See the comment on that method.
func _paste() -> void:
	var at := paste_transform()
	var data := SandboxState.rebase(_clip, at)
	var s := get_node_or_null("/root/Sandbox")
	var made: Dictionary = {}
	if s != null and s.has_method("paste"):
		made = s.call("paste", data, "duplicate")
	else:
		var host: Node = get_tree().current_scene
		if host == null:
			return
		made = SandboxState.restore(host, data)
	var n: int = (made.get("bodies", []) as Array).size()
	if n == 0:
		return
	zap(at.origin, Vector3.UP, 1.0)
	if s != null and s.has_method("toast"):
		s.call("toast", "duplicated  %d parts" % n)
