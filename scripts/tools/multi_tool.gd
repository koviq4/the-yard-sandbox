extends Node3D
class_name MultiTool

## THE MULTI-TOOL — the boxy handheld of §5, "with a live screen texture that
## names the active tool and a spinning side coil when fired".
##
## It is NOT itself a tool. It is the DEVICE the tool modes are drawn on: its
## children are the SandboxTools (Weld, Rope, Axis, Ball Socket, No-Collide,
## Remover, and the eight to come), and this node's whole job is to be visible
## when one of them is in your hands, to put that one's name on its screen, and
## to spin its coil when it goes off. Adding a tool is adding a child node in
## scenes/multi_tool.tscn — nothing here changes.
##
## THE SCREEN IS A REAL LIVE TEXTURE, not a swapped set of baked images: a
## 256x128 SubViewport running scripts/ui/tool_screen.gd, hung on the model's
## `viewmodel_multitool_screen` quad. That is what lets the readout show a
## SETTING value that changes as you press `-` and `=`, and it means the device
## and the HUD render the same string from the same call.
##
## VIEWMODEL POSE. The same tuned-numbers-live-next-to-their-argument rule as
## grip_beam.gd: the pose is here, not in a serialised matrix in the .tscn.
## The Multi-Tool is a ONE-HANDED device and is deliberately smaller and closer
## in than the Grip Beam, and it is canted so the raked screen faces the eye —
## a readout you cannot read is a readout that is not there.

const GROUP := "multi_tool_device"

## Where the device sits in camera space. Tighter to the corner than the Grip
## Beam (whose 0.63 m chassis needs the room) and pulled in, because the screen
## has to be legible at 1280x720: the readout is 0.08 m wide on a 0.334 m model.
## MEASURED ON A REAL FRAME, not chosen. The first pass at 0.62 scale put the
## device across roughly a fifth of the lower-right frame with its grip clipped
## off the bottom edge - the same complaint NOTES.md already records against the
## Grip Beam's viewmodel. At 0.46 the readout is still legible at 1280x720 (the
## "WELD" line measures ~26 px tall) and the device sits inside the corner
## instead of leaning into the middle of the shot.
const VM_POS := Vector3(0.163, -0.121, -0.196)
## Yaw brings the screen and the coil (both on the -X side) round toward the
## eye; the pitch is small because the screen already rakes 45 degrees back in
## the model itself.
const VM_ROT_DEG := Vector3(4.0, -21.0, 6.0)
const VM_SCALE := 0.46

## Printed by tools/blender/viewmodel_multitool.py - keep the two in step.
const MUZZLE_LOCAL := Vector3(0.0, 0.070, -0.285)

# ------------------------------------------------- the device in third person --
## THE DEVICE DOES NOT SWITCH OFF IN THIRD PERSON ANY MORE — IT MOVES INTO THE
## PLAYER'S HAND, exactly as `grip_beam.gd` does and for the same reason (see
## that file's THE TOOL IN THIRD PERSON block). One device, both views, so the
## screen, the coil, the charge and the bolt cannot disagree between them.
##
## TP_SCALE IS NOT 1.0 AND THAT IS THE ONE HONEST COMPROMISE HERE. §5 asks for
## "a live screen texture that names the active tool", and a readout has to be
## READABLE or it is decoration. The screen is 0.09 m across on the 0.334 m
## model; held at arm's length in front of a body the camera is 3 m behind, that
## is about 28 px at 1280 wide — a smear. At 1.6 the device is 0.53 m (between
## the Multi-Tool's own real size and the Grip Beam's 0.63 m chassis, so the two
## still read as one family of tool) and the readout is legible enough that
## `player_anim.gd` can tell WELD from ROPE off the rendered pixels, which is
## the testable form of the requirement. The FIRST-PERSON pose is untouched.
const TP_HOLD_POS := Vector3(0.0, -0.030, 0.045)
const TP_HOLD_ROT_DEG := Vector3(0.0, 0.0, 0.0)
const TP_SCALE := 1.6
const SCREEN_SIZE := Vector2i(256, 128)

const SPIN_TIME := 0.85            ## how long the coil keeps spinning after a fire
const SPIN_RATE := 15.0            ## rad/s at full charge
const CHARGE_FALL := 1.6           ## how fast the coil cools, 1/s

## THE BOLT: a short line from the emitter nub to whatever you just clicked.
##
## Without it the zap happens over there and the tool in your hands merely
## flickers, and the two do not read as the same event - the first frames of a
## real weld showed a spark on the crate and a lit coil in the corner with
## nothing connecting them. 0.13 s is deliberately shorter than a blink: this is
## a discharge, not the Grip Beam's sustained tether, and a bolt that lingers
## would start competing with the beam for what the colour blue and the colour
## yellow mean in this game.
const BOLT_TIME := 0.13
const BOLT_R := 0.030
## Below the clip, deliberately, unlike the spark burst. The bolt is a solid
## CylinderMesh with no meaningful cross-section UV, so it cannot use the
## shader's fade to keep a yellow fringe around a clipped core - at 2.1 every
## pixel of it clipped red and green and it rendered as a white rod. 1.55 puts
## its brightest pixel at rgb(249, 222, 78), i.e. on §3's `#f2d43d`, and it is
## on screen for 0.13 s, which is short enough that not blooming costs it
## nothing.
const BOLT_ENERGY := 1.55

static var MAT_BODY: Material = preload("res://assets/materials/mat_viewmodel_body.tres")
static var MAT_GRIP: Material = preload("res://assets/materials/mat_viewmodel_grip.tres")
static var MAT_COIL: ShaderMaterial = preload("res://assets/materials/mat_multitool_coil.tres")
static var MAT_ZAP: Material = preload("res://assets/materials/mat_tool_zap.tres")

@onready var rig: Node3D = $Rig

var _screen_vp: SubViewport
var _screen_ui: ToolScreen
var _coil: MeshInstance3D
var _manager: Node
var _allowed := true
var _charge := 0.0
var _spin := 0.0
var _flash := 0.0
var _bolt: MeshInstance3D
var _bolt_t := 0.0
var _bolt_to := Vector3.ZERO


func _ready() -> void:
	add_to_group(GROUP)
	var b := Basis.from_euler(Vector3(deg_to_rad(VM_ROT_DEG.x),
			deg_to_rad(VM_ROT_DEG.y), deg_to_rad(VM_ROT_DEG.z)))
	rig.transform = Transform3D(b.scaled(Vector3.ONE * VM_SCALE), VM_POS)
	_build_screen()
	_build_bolt()
	_dress()
	rig.visible = false
	_hook()


## RESOLVED LAZILY, AND THAT IS NOT LAZINESS. Godot readies CHILDREN BEFORE
## PARENTS, and this device is a child of the mount that carries ToolManager, so
## at our _ready() the manager has not run its own _ready() and is not in its
## group yet. Resolving once in _ready() therefore found nothing, and the device
## silently never appeared - measured: every "the device screen names X" check
## failed with an empty string while the HUD, which the manager owns directly,
## was correct. Retried from _process until it takes.
func _hook() -> bool:
	if _manager != null and is_instance_valid(_manager):
		return true
	var n := get_parent()
	while n != null:
		if n.is_in_group("tool_manager"):
			_manager = n
			_manager.connect("tool_changed", _on_tool_changed)
			_manager.connect("tool_fired", _on_tool_fired)
			return true
		n = n.get_parent()
	return false


## The live readout. The material CANNOT be a shared .tres: it carries a
## ViewportTexture that only exists at runtime. Everything else on the model
## uses the shared viewmodel resources.
func _build_screen() -> void:
	_screen_vp = SubViewport.new()
	_screen_vp.name = "ScreenViewport"
	_screen_vp.size = SCREEN_SIZE
	_screen_vp.transparent_bg = false
	_screen_vp.disable_3d = true
	_screen_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_screen_vp)
	_screen_ui = ToolScreen.new()
	_screen_ui.name = "Readout"
	_screen_vp.add_child(_screen_ui)


## A tapered tube in the zap material, stretched from the emitter nub to the
## point that was clicked. Vertex colour carries the brightness, exactly as the
## spark burst does, so it shares mat_tool_zap.tres.
func _build_bolt() -> void:
	_bolt = MeshInstance3D.new()
	_bolt.name = "Bolt"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 0.35
	cyl.height = 1.0
	cyl.radial_segments = 8
	cyl.rings = 0
	cyl.cap_top = false
	cyl.cap_bottom = false
	_bolt.mesh = cyl
	_bolt.material_override = MAT_ZAP
	_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolt.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_bolt.top_level = true
	_bolt.extra_cull_margin = 16.0
	_bolt.visible = false
	add_child(_bolt)


## Where the zap leaves the device, in world space.
func muzzle_position() -> Vector3:
	var model := rig.get_node_or_null("Model") as Node3D
	if model == null:
		return rig.global_position
	return model.global_transform * MUZZLE_LOCAL


func _dress() -> void:
	var model := rig.get_node_or_null("Model")
	if model == null:
		push_error("MultiTool: viewmodel not found under Rig/Model.")
		return
	var meshes: Array[MeshInstance3D] = []
	_collect(model, meshes)
	if meshes.is_empty():
		push_error("MultiTool: viewmodel_multitool.glb has no meshes - run tools/bin/import.sh")
		return
	for mi in meshes:
		var n := mi.name.to_lower()
		if n.contains("screen"):
			var sm := StandardMaterial3D.new()
			sm.resource_name = "mat_multitool_screen_live"
			# Unshaded: an LCD emits its own picture, and a shaded screen goes
			# dark whenever the tool faces away from the sun, which is most of
			# the time for a thing held at your hip.
			sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			sm.albedo_texture = _screen_vp.get_texture()
			sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
			mi.material_override = sm
		elif n.contains("coil"):
			mi.material_override = MAT_COIL
			_coil = mi
		elif n.contains("grip"):
			mi.material_override = MAT_GRIP
		else:
			mi.material_override = MAT_BODY
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED


func _collect(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		_collect(c, out)


# =====================================================================
#  what the manager tells us
# =====================================================================
func _on_tool_changed(_index: int, _tool_name: String) -> void:
	_flash = 1.0

func _on_tool_fired(_tool_name: String, _point: Vector3) -> void:
	if not holds_active():
		return
	_spin = SPIN_TIME
	_charge = 1.0
	_bolt_t = BOLT_TIME
	_bolt_to = _point


## Is the tool currently in the player's hands one of MY modes?
func holds_active() -> bool:
	if _manager == null:
		return false
	var t: Object = _manager.call("active")
	return t != null and t is Node and is_ancestor_of(t as Node)


## Called by ToolManager.set_overlays_visible() — the scenarios that measure
## world pixels hide every foreground overlay, this device included.
func set_allowed(on: bool) -> void:
	_allowed = on


func screen_text() -> String:
	return _screen_ui.readout_name() if _screen_ui != null else ""


func screen_setting() -> String:
	return _screen_ui.readout_setting() if _screen_ui != null else ""


## The screen's REAL rendered pixels. A scenario that only read screen_text()
## would pass on a device whose readout never made it onto the model; this is the
## texture the material samples.
func screen_image() -> Image:
	if _screen_vp == null:
		return null
	var tex := _screen_vp.get_texture()
	return tex.get_image() if tex != null else null


func device_visible() -> bool:
	return rig != null and rig.visible


func _process(delta: float) -> void:
	if not _hook():
		return
	var mine := holds_active()
	rig.visible = mine and _allowed
	_place_rig()
	_flash = maxf(_flash - delta * 1.8, 0.0)
	_spin = maxf(_spin - delta, 0.0)
	_charge = maxf(_charge - CHARGE_FALL * delta, 0.0)
	if _coil != null:
		_coil.rotate_x(SPIN_RATE * _charge * delta)
	MAT_COIL.set_shader_parameter("charge", _charge)
	_update_bolt(delta)
	if _screen_ui != null and _manager != null:
		var t: Object = _manager.call("active")
		if t != null and mine:
			_screen_ui.set_readout(t.call("tool_name"), t.call("setting_text"), _flash)


func _update_bolt(delta: float) -> void:
	if _bolt == null:
		return
	_bolt_t = maxf(_bolt_t - delta, 0.0)
	if _bolt_t <= 0.0 or not rig.visible:
		_bolt.visible = false
		return
	var u := _bolt_t / BOLT_TIME
	var from := muzzle_position()
	var d := _bolt_to - from
	var span := d.length()
	if span < 0.05:
		_bolt.visible = false
		return
	var y := d / span
	var x := y.cross(Vector3.UP)
	if x.length_squared() < 1e-6:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	var z := x.cross(y).normalized()
	var r := BOLT_R * (0.45 + 0.55 * u)
	_bolt.visible = true
	_bolt.global_transform = Transform3D(Basis(x * r * 2.0, y * span, z * r * 2.0),
			from + d * 0.5)
	# The zap shader reads brightness off VERTEX colour and a CylinderMesh has
	# none, so the bolt fades through the shader's `boost` INSTANCE uniform -
	# per-instance data, so the sparks and rings sharing mat_tool_zap.tres are
	# untouched.
	_bolt.set_instance_shader_parameter("boost", BOLT_ENERGY * u)


func _third_person() -> bool:
	var p: Object = _manager.call("player") if _manager != null else null
	return p != null and p.has_method("view_blend") and float(p.view_blend()) >= 0.5


## First person: the tuned camera-space pose at the top of this file. Third
## person: top level, hung off the avatar's right hand, at world scale and
## casting a shadow (hard rule 7 — out here it is a thing in the world).
func _place_rig() -> void:
	var p: Object = _manager.call("player") if _manager != null else null
	if _third_person() and p != null and p.has_method("hand_transform"):
		if not rig.top_level:
			rig.top_level = true
			_set_shadows(true)
		var hold := Transform3D(Basis.from_euler(Vector3(
				deg_to_rad(TP_HOLD_ROT_DEG.x), deg_to_rad(TP_HOLD_ROT_DEG.y),
				deg_to_rad(TP_HOLD_ROT_DEG.z))).scaled(Vector3.ONE * TP_SCALE),
				TP_HOLD_POS)
		rig.global_transform = (p.call("hand_transform") as Transform3D) * hold
		return
	if rig.top_level:
		rig.top_level = false
		_set_shadows(false)
		var b := Basis.from_euler(Vector3(deg_to_rad(VM_ROT_DEG.x),
				deg_to_rad(VM_ROT_DEG.y), deg_to_rad(VM_ROT_DEG.z)))
		rig.transform = Transform3D(b.scaled(Vector3.ONE * VM_SCALE), VM_POS)


func _set_shadows(on: bool) -> void:
	var out: Array[MeshInstance3D] = []
	_gather_meshes(rig, out)
	for mi in out:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _gather_meshes(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		_gather_meshes(c, out)


## Is the device being drawn in the avatar's hand rather than on the camera?
func held_in_hand() -> bool:
	return rig != null and rig.top_level and rig.visible
