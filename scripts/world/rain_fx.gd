extends GPUParticles3D
class_name RainFx

## RAIN THAT LANDS ON THINGS.
##
## §1 says physics is the star, and §9 gives the frame 16.67 ms with 150 props
## awake in it. Those two together rule out both of the obvious answers: a
## screen-space overlay is not part of the world at all, and a thousand
## RigidBody3D droplets would eat the simulation budget the game exists for.
##
## So the drops are ONE pooled GPUParticles3D — one node, one fixed `amount`,
## created the first time it rains and re-emitted for ever after; nothing is
## ever instanced per drop — and they COLLIDE, against a
## `GPUParticlesCollisionHeightField3D` that follows the camera. That collider
## is a live depth render of whatever is under you, so the rain stops on the
## plaza, on a crate you just spawned, on the roof of a shed you built, and on
## the deck of a cart while you drive it. Stand under the white building and the
## floor beside you is dry. `tests/scenarios/environment.gd` measures exactly
## that: drop pixels in the open against drop pixels under a roof.
##
## The other half of "it interacts with the world" is not visual at all and is
## in `YardEnv.RAIN_FRICTION`: while it rains, every prop's shared PhysicsMaterial
## loses 45% of its friction, so a shoved crate slides about twice as far and a
## cart understeers. That is the part you feel through the tools.
##
## =====================================================================
##  WHY IT FOLLOWS THE PLAYER
## =====================================================================
## The Yard is 300 m across and the visible rain volume is 50 m. Raining on the
## whole map would need forty times the drops for a frame that looks identical,
## so the emitter box rides above the camera. That is invisible in play (you
## cannot see the far edge of a rain volume through its own fog) and it is what
## keeps the cost flat: the drop count does not depend on the map.
##
## =====================================================================
##  §2.4, WHICH RAIN IS PERFECTLY CAPABLE OF BREAKING
## =====================================================================
## A drop is an ADDITIVE-looking pale streak over a dark overcast sky, which is
## the classic way to put a pixel above #f2f3f0. It is not additive here: the
## material is alpha-blended `#b8d4e8` (§3's own sky horizon) at 42%, unshaded,
## so the brightest pixel a drop can produce is the sky behind it mixed toward
## 184/212/232 — under the ceiling by construction and measured every run.

const GROUP := "rain_fx"

## THE POOL. One node, this many drops, for ever. It is a DENSITY that had to be
## got right, not a count: the first version put 1,900 drops in a 52 m box, which
## is 0.02 drops per cubic metre, and a camera looking down at the two metres of
## air over its own feet saw **zero** of them — the volume differencing measured
## 0 changed pixels. 16,000 in a 28 m box is 0.93/m3, which was judged on a real
## frame and not calculated, and it took three passes:
##   0.26/m3, 22 mm drops  the plaza in the rain photographed as a flat grey
##                         overcast day with two faint streaks in the corner
##   0.93/m3, 30 mm drops  visible, and WRONG: a drop a metre from the eye is
##                         230 px long, so the near field filled with pale blue
##                         BARS instead of rain
##   1.77/m3, 14 mm drops  many thin streaks, which is what rain is. The count
##                         went up as the drop got thinner, on purpose.
## 24,000 in a 26 m box is 1.77/m3.
const AMOUNT := 24000

## The box the drops are born in, centred over the camera. 34 m across against a
## fog that starts at 26 m in the rain setting, so the far edge of the volume is
## behind the haze and cannot be seen.
const BOX := Vector3(26.0, 2.0, 26.0)
const SPAWN_HEIGHT := 14.0

const FALL_SPEED_MIN := 13.0
const FALL_SPEED_MAX := 17.0
const LIFETIME := 2.4

## §3 Sky horizon `#b8d4e8` — a drop is a piece of sky falling. See the §2.4
## note in the header for why it is alpha and not additive.
const DROP_COLOR := Color("#b8d4e8")
const DROP_ALPHA := 0.48
const DROP_LEN := 0.52
const DROP_WIDTH := 0.014

## The collider under the player. 256 is the cheapest resolution at which a 1 m
## crate is still several texels across at 64 m of span — i.e. the smallest prop
## in the library still sheds rain.
const FIELD_SIZE := Vector3(64.0, 48.0, 64.0)

## Drops closer than this fade out. See `_drop_mesh()`.
const NEAR_FADE := 2.2

var _camera: Camera3D
var _field: GPUParticlesCollisionHeightField3D


func _ready() -> void:
	add_to_group(GROUP)
	amount = AMOUNT
	lifetime = LIFETIME
	explosiveness = 0.0
	randomness = 0.35
	fixed_fps = 0
	# WORLD SPACE, not local: the emitter box moves with the camera every frame
	# and a drop already falling must not be dragged along with it.
	local_coords = false
	# A drop is born 17 m up and falls 40 m; the default visibility AABB is
	# computed from the emitter node and would cull the whole volume the moment
	# the node left the frustum.
	visibility_aabb = AABB(Vector3(-30.0, -40.0, -30.0), Vector3(60.0, 80.0, 60.0))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	draw_pass_1 = _drop_mesh()
	process_material = _process_material()

	_field = GPUParticlesCollisionHeightField3D.new()
	_field.name = "RainHeightField"
	_field.size = FIELD_SIZE
	_field.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_256
	_field.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_ALWAYS
	# Godot re-centres the field on the current camera for us, which is exactly
	# the behaviour the emitter box wants and one fewer thing to keep in sync.
	_field.follow_camera_enabled = true
	add_child(_field)

	emitting = false
	visible = false
	_field.visible = false


func set_raining(on: bool) -> void:
	visible = on
	emitting = on
	if _field != null:
		# There is no "off" update mode on a height field; hiding it is how a
		# GeometryInstance3D stops costing anything, and WHEN_MOVED stops the
		# per-frame depth render on top of that.
		_field.visible = on
		_field.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_ALWAYS \
				if on else GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED


func is_raining() -> bool:
	return emitting


func _process(_delta: float) -> void:
	if not emitting:
		return
	if _camera == null or not is_instance_valid(_camera):
		_camera = get_viewport().get_camera_3d()
	if _camera != null:
		var p := _camera.global_position
		global_position = Vector3(p.x, p.y + SPAWN_HEIGHT, p.z)


## A vertical streak. `BILLBOARD_FIXED_Y` keeps it upright while it turns to
## face the camera — a fully free billboard lies down when you look up at the
## sky, which is when rain is most obviously wrong.
func _drop_mesh() -> Mesh:
	var q := QuadMesh.new()
	q.size = Vector2(DROP_WIDTH, DROP_LEN)
	var m := StandardMaterial3D.new()
	m.resource_name = "mat_rain_drop"
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	m.albedo_color = Color(DROP_COLOR.r, DROP_COLOR.g, DROP_COLOR.b, DROP_ALPHA)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.billboard_keep_scale = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_receive_shadows = true
	m.no_depth_test = false
	# A DROP HALF A METRE FROM YOUR EYE IS A 490-PIXEL BAR. Every rain volume
	# has this problem and it is the one thing that gives the trick away: the
	# streaks are the right size at ten metres and slabs of pale blue at arm's
	# length. Godot's distance fade run from 0 to `NEAR_FADE` takes a drop's
	# alpha smoothly to nothing as it approaches the camera, so the near field
	# has air in it instead of bars. §1's readability rule is the reason it
	# matters — you have to be able to see the crate you are carrying.
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 0.0
	m.distance_fade_max_distance = NEAR_FADE
	q.material = m
	return q


func _process_material() -> ParticleProcessMaterial:
	var pm := ParticleProcessMaterial.new()
	pm.resource_name = "rain_process"
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = BOX * 0.5
	pm.direction = Vector3(0.0, -1.0, 0.0)
	pm.spread = 0.0
	pm.initial_velocity_min = FALL_SPEED_MIN
	pm.initial_velocity_max = FALL_SPEED_MAX
	pm.gravity = Vector3(0.0, -2.0, 0.0)
	pm.scale_min = 0.85
	pm.scale_max = 1.35
	pm.angular_velocity_min = 0.0
	pm.angular_velocity_max = 0.0
	# THE PART THAT MAKES IT WEATHER AND NOT AN OVERLAY. A drop that reaches a
	# surface stops existing there; the surfaces come from the height field.
	pm.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	pm.collision_use_scale = false
	return pm
