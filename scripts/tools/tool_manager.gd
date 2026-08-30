extends Node3D
class_name ToolManager

## THE TOOL BELT. Hung on the player's `Head/Camera3D/ToolMount` — it IS that
## node — and it owns everything that is true of every tool rather than of one:
##
##   * the ordered tool list and which one is in your hands,
##   * the switch bindings ([ ] to cycle, F to swap device, wheel when the active
##     tool does not want it),
##   * the ONE ghost preview node (§2 hard rule 6, §3 "#4a90d9 @ 50%"),
##   * the zap, so all fourteen tools flash the same way (§3 "#f2d43d"),
##   * the crosshair's state and §8's bottom-right tool name,
##   * the ray, cast from the player's HEAD, so no tool re-derives aiming and
##     none of them can get third person wrong (see the header of player.gd).
##
## ADDING A TOOL IS: write a SandboxTool subclass, add it as a child of this node
## or of the Multi-Tool, done. Nothing here knows what a weld is.
##
## WHY THE MOUNT ITSELF. Every existing scenario reaches the Grip Beam at
## `Head/Camera3D/ToolMount/GripBeam`, and inserting a manager node above it
## would have broken that path in a dozen green tests for no gain. The mount was
## already "the place tools live"; now it is also the thing that knows which one
## you are holding.
##
## THE GRIP BEAM IS TOOL ZERO, not a special case. It is a SandboxTool like the
## other six, it just happens to bring its own viewmodel and to eat the mouse
## wheel while it is carrying something. That is the whole reason `wheel()`
## returns a bool.

const GROUP := "tool_manager"
## How far a tool can point. The same reach the Grip Beam latches at, kept here
## so every tool agrees about it.
const REACH := 14.0
## The group multi_tool.gd puts the device node in. Duplicated as a bare string
## rather than referenced, so this file never mentions multi_tool.gd — that would
## close a script cycle (multi_tool talks to the manager).
const DEVICE_GROUP := "multi_tool_device"
## Anything else that draws into the frame from the tool belt and must vanish
## for the scenarios that measure world pixels. See _set_overlays().
const OVERLAY_GROUP := "tool_overlay"

## How long a switch takes to read as deliberate. Only used for the HUD's flash.
const SWITCH_FLASH := 0.55

signal tool_changed(index: int, tool_name: String)
## Re-emitted from whichever tool fired, so the audio wave binds once.
signal tool_fired(tool_name: String, point: Vector3)
signal constraint_made(kind: String, a: Node, b: Node)

var _tools: Array[SandboxTool] = []
var _index := 0
var _last_device_index := 1        ## for F: the Multi-Tool mode you were last on
var _player: CharacterBody3D
var _camera: Camera3D
var _ghost: MeshInstance3D
var _ghost_link: MeshInstance3D
var _hud: ToolHud
var _hud_layer: CanvasLayer
var _overlays_on := true
var _hud_on := true
var _switch_t := 0.0
var _aim_hit: Dictionary = {}
var _aim_tick := -1
var _aim_reach := 0.0

static var _ghost_mat: Material = preload("res://assets/materials/mat_ghost.tres")


# =====================================================================
#  boot
# =====================================================================
func _ready() -> void:
	add_to_group(GROUP)
	_camera = _find_up("Camera3D") as Camera3D
	_player = _find_up("CharacterBody3D") as CharacterBody3D
	_build_ghost()
	_build_hud()
	# Deferred: the tools' own _ready() (the Grip Beam builds its viewmodel and
	# its beam meshes there) must have run before anything is selected, or the
	# first on_selected() talks to nodes that are not dressed yet.
	_collect.call_deferred()


func _collect() -> void:
	_tools.clear()
	_gather(self)
	for t in _tools:
		t.manager = self
		t.set_tool_active(false)
		if not t.fired.is_connected(_on_tool_fired):
			t.fired.connect(_on_tool_fired.bind(t))
		if not t.attached.is_connected(_on_tool_attached):
			t.attached.connect(_on_tool_attached)
	if _tools.is_empty():
		push_error("ToolManager: no SandboxTool under %s" % get_path())
		return
	_index = clampi(_index, 0, _tools.size() - 1)
	_tools[_index].set_tool_active(true)
	_announce()


func _gather(n: Node) -> void:
	for c in n.get_children():
		if c is SandboxTool:
			_tools.append(c as SandboxTool)
		_gather(c)


func _find_up(cls: String) -> Node:
	var n := get_parent()
	while n != null:
		if n.is_class(cls):
			return n
		n = n.get_parent()
	return null


# =====================================================================
#  the tool list
# =====================================================================
func tools() -> Array[SandboxTool]:
	return _tools

func active() -> SandboxTool:
	return _tools[_index] if _index >= 0 and _index < _tools.size() else null

func active_index() -> int:
	return _index

func active_name() -> String:
	var t := active()
	return t.tool_name() if t != null else ""

func index_of_name(n: String) -> int:
	for i in _tools.size():
		if _tools[i].tool_name().to_lower() == n.to_lower():
			return i
	return -1


func select(i: int) -> void:
	if _tools.is_empty():
		return
	var next := posmod(i, _tools.size())
	if next == _index and _tools[_index].is_active():
		return
	var prev := active()
	if prev != null:
		prev.set_tool_active(false)
	_index = next
	# Remember the Multi-Tool mode you were on so F can come back to it.
	if _index > 0:
		_last_device_index = _index
	_tools[_index].set_tool_active(true)
	_switch_t = SWITCH_FLASH
	_announce()


func cycle(dir: int) -> void:
	select(_index + dir)


## The device swap: Grip Beam <-> the Multi-Tool mode you were last using.
## Tool 0 is the Grip Beam by construction (it is the first child of the mount).
func swap_device() -> void:
	select(0 if _index != 0 else _last_device_index)


func _announce() -> void:
	var t := active()
	if t == null:
		return
	tool_changed.emit(_index, t.tool_name())


# =====================================================================
#  input
# =====================================================================
## Mouse buttons are dispatched HERE and nowhere else, so a tool never has to
## know whether it is the one in your hands. Keyboard actions that belong to one
## tool (the Grip Beam's E / Shift / R) stay in that tool, gated on is_active().
func _unhandled_input(event: InputEvent) -> void:
	var t := active()
	if t == null:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				if mb.pressed: t.primary_fire()
				else: t.primary_release()
			MOUSE_BUTTON_RIGHT:
				if mb.pressed: t.secondary_fire()
				else: t.secondary_release()
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed and not t.wheel(true):
					cycle(1)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed and not t.wheel(false):
					cycle(-1)
		return
	if event.is_action_pressed("tool_next"):
		cycle(1)
	elif event.is_action_pressed("tool_prev"):
		cycle(-1)
	elif event.is_action_pressed("tool_swap"):
		swap_device()
	elif event.is_action_pressed("tool_setting_up"):
		t.adjust_setting(1)
	elif event.is_action_pressed("tool_setting_down"):
		t.adjust_setting(-1)


# =====================================================================
#  aiming — one ray for every tool
# =====================================================================
## The crosshair ray. From the PLAYER'S HEAD along the camera's forward, never
## from the camera itself: in third person the camera hangs 3 m behind and a ray
## from there starts behind your own head. player.gd's header has the argument.
## ONE RAY PER RENDERED FRAME, cached. The ghost preview asks for it every
## frame in _process and the fire path asks for it again on the click; without
## the cache that is three space queries a frame for one crosshair, and two of
## them from outside the physics step.
func aim(reach: float = REACH) -> Dictionary:
	if _camera == null:
		return {}
	var tick := Engine.get_frames_drawn()
	if tick == _aim_tick and is_equal_approx(reach, _aim_reach):
		# ...unless what it named has been deleted since. A Remover click frees
		# the prop the SAME frame the hit was cached, and GDScript refuses to
		# pass a freed Object even to an `Object` parameter, so an unguarded
		# cache turns one removal into a script error.
		if _aim_hit.is_empty() or is_instance_valid(_aim_hit.get("collider")):
			return _aim_hit
		_aim_hit = {}
		return _aim_hit
	var from: Vector3 = _player.aim_origin() if _player != null \
			and _player.has_method("aim_origin") else _camera.global_position
	var to := from - _camera.global_basis.z * reach
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collide_with_areas = false
	q.collide_with_bodies = true
	if _player != null:
		q.exclude = [_player.get_rid()]
	_aim_hit = get_world_3d().direct_space_state.intersect_ray(q)
	_aim_tick = tick
	_aim_reach = reach
	return _aim_hit


func camera() -> Camera3D:
	return _camera

func player() -> CharacterBody3D:
	return _player


# =====================================================================
#  the zap
# =====================================================================
func spawn_zap(point: Vector3, normal: Vector3 = Vector3.UP, scale: float = 1.0) -> void:
	ToolZap.burst(self, point, normal, scale)


func _on_tool_fired(point: Vector3, t: SandboxTool) -> void:
	tool_fired.emit(t.tool_name(), point)


func _on_tool_attached(kind: String, a: Node, b: Node) -> void:
	constraint_made.emit(kind, a, b)


# =====================================================================
#  the ghost preview (§2 hard rule 6)
# =====================================================================
func _build_ghost() -> void:
	_ghost = MeshInstance3D.new()
	_ghost.name = "GhostPreview"
	_ghost.material_override = _ghost_mat
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_ghost.top_level = true
	_ghost.visible = false
	add_child(_ghost)

	_ghost_link = MeshInstance3D.new()
	_ghost_link.name = "GhostLink"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.5
	cyl.height = 1.0
	cyl.radial_segments = 6
	cyl.rings = 0
	_ghost_link.mesh = cyl
	_ghost_link.material_override = _ghost_mat
	_ghost_link.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost_link.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_ghost_link.top_level = true
	_ghost_link.visible = false
	add_child(_ghost_link)


## Is the ghost being drawn right now? A scenario checks this rather than
## trusting that the code that sets it ran.
func ghost_visible() -> bool:
	return _ghost != null and _ghost.visible

func ghost_transform() -> Transform3D:
	return _ghost.global_transform if _ghost != null else Transform3D.IDENTITY

func ghost_link_visible() -> bool:
	return _ghost_link != null and _ghost_link.visible


func _process(delta: float) -> void:
	_switch_t = maxf(_switch_t - delta, 0.0)
	var t := active()
	if t == null:
		return
	_update_ghost(t)
	if _hud != null:
		_hud.set_tool(t.tool_name(), t.tool_hint(), t.setting_text(),
				_switch_t / SWITCH_FLASH)


func _update_ghost(t: SandboxTool) -> void:
	var g: Dictionary = t.ghost() if _overlays_on else {}
	var mesh: Mesh = g.get("mesh") as Mesh
	if mesh != null:
		_ghost.mesh = mesh
		_ghost.global_transform = g.get("xform", Transform3D.IDENTITY)
		_ghost.visible = true
	else:
		_ghost.visible = false
	var link: Variant = g.get("link")
	if link is PackedVector3Array and (link as PackedVector3Array).size() == 2:
		var pv: PackedVector3Array = link
		ToolConstraint.make_cord(_ghost_link, pv[0], pv[1], 0.018)
		_ghost_link.visible = _ghost_link.visible and _overlays_on
	else:
		_ghost_link.visible = false


# =====================================================================
#  the HUD (§8: "active-tool name bottom-right")
# =====================================================================
func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "ToolHudLayer"
	# Under the Grip Beam's crosshair layer (10): the crosshair must never be
	# covered by a panel.
	_hud_layer.layer = 9
	add_child(_hud_layer)
	_hud = ToolHud.new()
	_hud.name = "ToolHud"
	_hud_layer.add_child(_hud)


func hud() -> ToolHud:
	return _hud


## Hide EVERYTHING this manager draws into the frame - the HUD panel, the ghost,
## and any device viewmodel - for the scenarios whose job is to measure world
## pixels. GripBeam.set_viewmodels_visible() calls this so shadow_contact.gd and
## palette_audit.gd keep working unchanged; see the comment on
## GripBeam.show_viewmodel().
static func set_overlays_visible(tree: SceneTree, on: bool) -> void:
	for n in tree.get_nodes_in_group(GROUP):
		(n as ToolManager)._set_overlays(on)

## The HUD panel alone (palette_audit.gd's case).
static func set_huds_visible(tree: SceneTree, on: bool) -> void:
	for n in tree.get_nodes_in_group(GROUP):
		(n as ToolManager)._set_hud(on)


func _set_overlays(on: bool) -> void:
	_overlays_on = on
	if _ghost != null:
		_ghost.visible = _ghost.visible and on
	if _ghost_link != null:
		_ghost_link.visible = _ghost_link.visible and on
	_set_hud(on)
	for t in _tools:
		if t.has_method("show_device"):
			t.call("show_device", on)
	# The Multi-Tool's viewmodel is not a tool, it is the device the modes are
	# drawn on; it listens for this.
	for d in get_tree().get_nodes_in_group(DEVICE_GROUP):
		if d.has_method("set_allowed"):
			d.call("set_allowed", on)
	# ...and so does anything else a later wave hangs in the frame from the tool
	# belt. The binding panel (tool_bindings.gd) is the first: it is not a tool
	# and not a device, but it draws into the corner of the same screen the world
	# audits measure. Group name repeated as a bare string, like DEVICE_GROUP
	# above, so this file never references the script that joins the group.
	for o in get_tree().get_nodes_in_group(OVERLAY_GROUP):
		if o.has_method("set_allowed"):
			o.call("set_allowed", on)


func _set_hud(on: bool) -> void:
	_hud_on = on
	if _hud != null:
		_hud.visible = on

