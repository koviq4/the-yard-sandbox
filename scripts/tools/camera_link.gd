extends ToolConstraint
class_name CameraLink

## A CAMERA BOLTED TO SOMETHING, AND THE ONE FEED IN THE GAME.
##
## `body_a` is the camera fitting, `body_b` is the prop it was placed on (or
## null, for one stuck to the world). Welded, for `thruster_link.gd`'s three
## reasons, so a camera on the back of a cart drives with the cart.
##
## ===========================================================================
##  THE UX, AND WHY IT IS A PICTURE-IN-PICTURE
## ===========================================================================
## Three shapes were possible and only one of them is a sandbox toy.
##
##   * **A view TOGGLE** — press a key and you ARE the camera. It is the
##     cheapest to build and it takes your body away from you: you cannot drive
##     the cart you just bolted the camera to, you cannot see what is about to
##     hit you, and coming back is a second gesture you have to remember while
##     something is on fire. It also fights `V` (first/third person), which is
##     already the key that changes where you are looking from.
##   * **A SPAWN-MENU TAB** of camera thumbnails. That is a browser, not a view:
##     it needs the Q menu open, which blurs and pauses the world you were
##     trying to watch.
##   * **A PICTURE-IN-PICTURE.** You keep your body, your crosshair and your
##     tools, and you watch the far end of the yard in the corner of the screen
##     while you drive. That is the thing a camera is FOR in a physics sandbox:
##     seeing your own machine from outside while you are inside it. §8 has a
##     free corner (top-left) and a system to draw it in.
##
## RMB CYCLES rather than toggling one camera, because the moment there are two
## cameras "which one" is the question, and a cycle answers it with the gesture
## you already have your hand on. The ring ends at OFF, so the same button also
## puts the picture away.
##
## ===========================================================================
##  THE COST IS BOUNDED BY DESIGN: ONE VIEWPORT, AND ONLY WHILE YOU WATCH
## ===========================================================================
## §9 says a second viewport is not free, and it is not: a `SubViewport` set to
## `UPDATE_ALWAYS` renders the whole world again every frame — its own culling,
## its own draw calls, its own shadow sampling.
##
## So **an unwatched camera has no viewport at all.** The `SubViewport` and its
## `Camera3D` are created when a camera becomes the watched one and freed when
## it stops being. Place twenty cameras round the yard and the cost is the cost
## of the ONE you are looking through — which is a property a per-camera
## viewport could never have, and it is why `_watched` is a static.
##
## The render target is `FEED_W x FEED_H` (320x180) and drawn 1:1 into §8's
## panel, so nothing is resampled and the second pass costs a sixteenth of the
## pixels the main one does. `tests/scenarios/tool_camera.gd` measures the frame
## time with the feed off and on and puts the number in NOTES.md.
##
## ===========================================================================
##  HARD RULE 6
## ===========================================================================
## A camera that is being watched has to look different from one that is not,
## in the WORLD and not only on the HUD — otherwise a yard with six cameras in
## it gives you no way to tell which of them the corner is showing. The fitting
## carries a tally lamp (its own material group, baked §3 plastic red) and it is
## emissive only on the live one.

const KIND := "camera"

## The render target, and the size it is drawn at. See the header.
const FEED_W := 320
const FEED_H := 180

## Degrees. WIDER THAN THE PLAYER'S OWN CAMERA ON PURPOSE, and the number is a
## ratio rather than a taste: `Player`'s camera runs at 75 deg and a fixed
## camera cannot be turned, so it has to cover with field of view what the
## player covers by looking around. `tool_defaults.gd` A18 asserts
## `FOV_DEFAULT > player.camera.fov` — it caught this at 70, where a placed
## camera arrived seeing LESS of the yard than the eye that placed it.
const FOV_MIN := 40.0
const FOV_MAX := 100.0
const FOV_STEP := 5.0
const FOV_DEFAULT := 85.0

const TALLY_HEX := "#c94f3d"          ## §3 plastic red, the baked tally colour
const TALLY_EMISSION := 0.75

## Which camera the one feed is showing, or null. Static because there is one
## feed; see the header.
static var _watched: CameraLink = null
## The picture itself is `scripts/tools/camera_pip.gd` — named `CameraPip`
## rather than `CameraFeed` because Godot HAS a native `CameraFeed` (the
## CameraServer's webcam feed) and a colliding `class_name` is refused, which
## then cascades into `preload()` handing back null. That is worth a line here
## because the symptom was 919 identical "Cannot call method 'new' on a null
## value" errors and a parse error pointing at `add_child()`.
static var _feed: CameraPip = null
static var _layer: CanvasLayer = null

var fov := FOV_DEFAULT

var _weld: WeldLink
var _eye_local := Vector3(0.1205, 0.0, 0.0)
var _vp: SubViewport
var _cam: Camera3D


# =====================================================================
#  construction
# =====================================================================
static func fit(cam: RigidBody3D, prop: RigidBody3D, host: Node,
		degrees: float = FOV_DEFAULT, watch: bool = false) -> CameraLink:
	if cam == null or not is_instance_valid(cam):
		return null
	var l := CameraLink.new()
	l.kind = KIND
	l.name = "camera_link"
	l.fov = clampf(degrees, FOV_MIN, FOV_MAX)
	l.attach(cam, prop, host)
	if l != null and watch:
		l.watch()
	return l


static func on_entity(body: Node) -> CameraLink:
	for c in ToolConstraint.for_body(body):
		if c is CameraLink:
			return c as CameraLink
	return null


## Every live camera, in the order they were placed. What RMB cycles through.
static func all_cameras(tree: SceneTree) -> Array:
	var out: Array = []
	for c in ToolConstraint.all(tree):
		if c is CameraLink and is_instance_valid(c):
			out.append(c)
	return out


func _build() -> void:
	var b := body_a as RigidBody3D
	if b == null:
		break_now()
		return
	_eye_local = ToolEntity.point(ToolEntity.id_of(b), "eye_local",
			Vector3(0.1205, 0.0, 0.0))
	if body_b != null and is_instance_valid(body_b):
		_weld = WeldLink.weld(b, body_b as RigidBody3D, self)
	else:
		b.linear_velocity = Vector3.ZERO
		b.angular_velocity = Vector3.ZERO
		b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		b.freeze = true
		b.set_meta("gripbeam_frozen", true)
	_paint()


func _unwind() -> void:
	if _watched == self:
		_stop_watching()
	_tear_down_viewport()
	if _weld != null and is_instance_valid(_weld):
		_weld.break_now()
	if body_a != null and is_instance_valid(body_a) and not body_a.is_queued_for_deletion():
		body_a.queue_free()


# =====================================================================
#  the eye
# =====================================================================
func eye_position() -> Vector3:
	if body_a == null or not is_instance_valid(body_a):
		return Vector3.ZERO
	return (body_a as Node3D).global_transform * _eye_local


## The direction it looks, which is the face normal it was placed on.
func look_direction() -> Vector3:
	if body_a == null or not is_instance_valid(body_a):
		return Vector3.FORWARD
	return (body_a as Node3D).global_basis.x.normalized()


func set_fov(deg: float) -> void:
	fov = clampf(deg, FOV_MIN, FOV_MAX)
	if _cam != null and is_instance_valid(_cam):
		_cam.fov = fov


## What the camera is looking at right now — the readout `tool_camera.gd`
## compares against what the feed's pixels show.
func sees() -> Dictionary:
	if body_a == null or not is_instance_valid(body_a) or not is_inside_tree():
		return {}
	var from := eye_position()
	var q := PhysicsRayQueryParameters3D.create(from, from + look_direction() * 120.0)
	q.exclude = [body_a.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)


func label() -> String:
	var i := all_cameras(get_tree()).find(self)
	return "Camera %d" % (i + 1) if i >= 0 else "Camera"


# =====================================================================
#  watching
# =====================================================================
func watching() -> bool:
	return _watched == self


static func watched() -> CameraLink:
	return _watched if _watched != null and is_instance_valid(_watched) else null


## Show this camera in the corner. Frees whatever viewport was up before, so
## there is never more than one.
func watch() -> void:
	if _watched == self:
		return
	var was := _watched
	_watched = self
	if was != null and is_instance_valid(was):
		was._tear_down_viewport()
		was._paint()
	_build_viewport()
	_paint()
	_show()


## Put the picture away, and free the viewport with it. What the last step of
## the RMB cycle does.
static func stop_watching(tree: SceneTree) -> void:
	var w := watched()
	if w != null:
		w._stop_watching()
	elif _feed != null and is_instance_valid(_feed):
		_feed.hide_feed()
	if tree == null:
		return


func _stop_watching() -> void:
	if _watched == self:
		_watched = null
	_tear_down_viewport()
	_paint()
	if _feed != null and is_instance_valid(_feed):
		_feed.hide_feed()


## The next camera in the ring, or OFF when the ring runs out. See the header.
static func cycle(tree: SceneTree) -> CameraLink:
	var cams := all_cameras(tree)
	if cams.is_empty():
		stop_watching(tree)
		return null
	var w := watched()
	if w == null:
		(cams[0] as CameraLink).watch()
		return cams[0]
	var i := cams.find(w)
	if i < 0 or i + 1 >= cams.size():
		stop_watching(tree)
		return null
	(cams[i + 1] as CameraLink).watch()
	return cams[i + 1]


# =====================================================================
#  the second viewport  (§9 — see the header)
# =====================================================================
func _build_viewport() -> void:
	if _vp != null and is_instance_valid(_vp):
		return
	_vp = SubViewport.new()
	_vp.name = "camera_feed_viewport"
	_vp.size = Vector2i(FEED_W, FEED_H)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.transparent_bg = false
	_vp.handle_input_locally = false
	# THE SAME WORLD, not a copy of it. A SubViewport with no `world_3d` makes
	# its own empty World3D and renders a grey void — which is the failure mode
	# that looks exactly like "the camera is pointing at nothing".
	_vp.world_3d = get_world_3d()
	add_child(_vp)
	_cam = Camera3D.new()
	_cam.name = "eye"
	_cam.fov = fov
	_cam.near = 0.05
	_cam.far = 220.0
	_cam.current = true
	_vp.add_child(_cam)
	_aim_camera()


func _tear_down_viewport() -> void:
	if _vp != null and is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_cam = null


func has_viewport() -> bool:
	return _vp != null and is_instance_valid(_vp)


## How many pixels the second pass renders, for the §9 note. Zero when nobody
## is watching, which is the whole point of the design.
static func feed_pixels() -> int:
	var w := watched()
	return FEED_W * FEED_H if w != null and w.has_viewport() else 0


func _process(_d: float) -> void:
	if not is_instance_valid(body_a):
		return
	if _cam != null and is_instance_valid(_cam):
		_aim_camera()
		_show()


func _aim_camera() -> void:
	var eye := eye_position()
	var fwd := look_direction()
	# `look_at_from_position` throws when the up vector is parallel to the look
	# direction, which a camera bolted to the underside of a gantry pointing
	# straight down is. The fitting's own up is never parallel to its own +X.
	var up := (body_a as Node3D).global_basis.y.normalized()
	if absf(up.dot(fwd)) > 0.99:
		up = (body_a as Node3D).global_basis.z.normalized()
	_cam.look_at_from_position(eye, eye + fwd, up)


func _show() -> void:
	if _vp == null or not is_instance_valid(_vp):
		return
	var f := _ensure_feed()
	if f != null:
		f.show_feed(_vp.get_texture(), label())


func _ensure_feed() -> CameraPip:
	if _feed != null and is_instance_valid(_feed):
		return _feed
	var scene := get_tree().current_scene
	if scene == null:
		return null
	_layer = CanvasLayer.new()
	_layer.name = "CameraFeedLayer"
	# Under the Grip Beam's crosshair layer (10) and beside the tool HUD's (9),
	# so nothing this draws can ever cover the crosshair.
	_layer.layer = 9
	scene.add_child(_layer)
	var f := CameraPip.new()
	f.name = "CameraPip"
	_layer.add_child(f)
	_feed = f
	return _feed


static func feed() -> CameraPip:
	return _feed if _feed != null and is_instance_valid(_feed) else null


## Is the picture on screen right now? A typed readout, so a caller never has to
## reach through the untyped handle above.
static func feed_live() -> bool:
	var f := feed()
	return f != null and f.live


## Where the picture is drawn, in viewport pixels. `Rect2()` when there is none.
static func feed_rect() -> Rect2:
	var f := feed()
	if f == null or not f.live:
		return Rect2()
	return f.feed_rect()


# =====================================================================
#  the tally lamp (hard rule 6)
# =====================================================================
func _paint() -> void:
	var b := body_a as RigidBody3D
	if b == null or not is_instance_valid(b):
		return
	var on := watching()
	SandboxEntity.paint_surface(b, "tally",
			"camera_tally_%s" % ("on" if on else "off"),
			func(base: Material) -> Material:
				var m := SandboxEntity.derive_std(base)
				m.emission_enabled = on
				m.emission = Color(TALLY_HEX)
				m.emission_energy_multiplier = TALLY_EMISSION
				m.resource_name = "tool_camera_tally_%s" % ("on" if on else "off")
				return m)
