extends RagdollScenario

## THE FACEPOSER — §5's "friendly-neutral face", and controls on it.
##
## WHAT EXISTED BEFORE THIS WAVE, checked rather than remembered: two eyes, two
## brows, a nose and a mouth, solved onto the surface of the skull ellipsoid by
## `tools/blender/ragdoll_humanoid.py` and then JOINED into the same single
## skinned mesh as the boots, every vertex weighted to the `head` bone. A face
## you could photograph and could not move — which is exactly what an earlier
## wave meant by "Faceposer needs a face rig the ragdoll does not have yet".
##
## WHAT THIS FILE HAS TO PROVE, and none of it can be proved from the code:
##
##   1. the morph targets are really in the .glb, by name, and the sidecar's
##      channel table really describes them;
##   2. the C menu opens on a RAGDOLL and its rows really move the channels;
##   3. **the channels move real geometry**, measured as pixels that CHANGE
##      between two captured frames of the same head from the same camera;
##   4. **at a distance a player actually stands at**, which is measured here
##      rather than assumed — three of the game's own numbers are read off the
##      running build and the middle one is used;
##   5. it survives save/load;
##   6. it works on a civilian, because `Civilian` extends `Ragdoll`;
##   7. and it is DEADPAN — the whole range of every control, in millimetres,
##      reported so a critic can argue with the number instead of the adjective.
##
## THE MEASUREMENT IS DIFFERENCE IMAGING and that is deliberate. Segmenting "the
## brows" out of a captured face by colour cannot work on this model: the cap is
## the same `#4a4c52` as the brows and its brim line sits 12 mm above them. Two
## frames from an identical camera with one channel moved, differenced, answers
## the only question that matters — did anything on the screen change, how much
## of it, and where.

const DARK := 0.45                      ## luminance below this is a face feature
const PIXEL_BAR := 8                    ## changed pixels a channel must be worth

var rag: Ragdoll
var civ: Node
var head_px := Vector2.ZERO
var face_rect := Rect2i()
var pose_dist := 3.0
var _amp: Dictionary = {}


func run() -> void:
	await boot()
	await _t_the_rig_exists()
	if rag == null:
		return
	await _t_the_distance_people_look_from()
	await _t_the_controls_move_geometry()
	await _t_the_c_menu()
	await _t_deadpan()
	await _t_save_load()
	await _t_a_civilian()
	await drop_all()
	note("faceposer complete")


# =====================================================================
#  the rig
# =====================================================================
func _t_the_rig_exists() -> void:
	note("--- 1. the face rig -------------------------------------------------")
	var face: Dictionary = Ragdoll.meta().get("face", {})
	check("the ragdoll's sidecar describes a face rig", not face.is_empty(),
			"%s" % [face.keys()])
	var shapes: Array = face.get("shapes", [])
	var chans: Array = face.get("channels", [])
	note("    the sidecar names %d morph targets: %s" % [shapes.size(), shapes])
	note("    ...driven through %d channels" % chans.size())
	check("...with a morph target for every pole of every channel",
			shapes.size() == 7 and chans.size() == 4,
			"%d shapes, %d channels" % [shapes.size(), chans.size()])

	rag = make_rag(Vector3(0.0, PLAZA, 0.0), "yard_blue", 180.0)
	if not check("a ragdoll spawns", rag != null):
		return
	# STANDING, so there is a face to photograph. Held on the frame it is built,
	# which keeps the bind pose exactly — the pose the face was modelled in.
	#
	# NOT `freeze_all()`, and that cost a run to find out: the game's freeze is
	# hard rule 6's freeze, and a frozen limb wears a LIVE SHEEN. Photograph the
	# same still head twice through it and 1,217 of 1,296 window pixels differ,
	# which makes difference imaging measure the shimmer instead of the face.
	# The bodies are made kinematic directly instead: same stillness, no
	# overlay. (`ragdoll_freeze.gd` is where the sheen itself is measured.)
	_pin(rag)
	await frames(6)
	_repin()
	check("THE MESH REALLY CARRIES THE MORPH TARGETS", rag.has_face(),
			"%d blend shapes on the instance" % rag.face_shapes().size())
	var missing := ""
	for sname in shapes:
		if rag.face_shape_weight(String(sname)) < 0.0:
			missing += ("" if missing == "" else ", ") + String(sname)
	check("...every one the sidecar names, by name and not by index",
			missing == "", "missing: %s" % missing)
	check("...and it starts deadpan", rag.face_is_neutral(),
			"%s" % [rag.face_state()])
	for c in chans:
		var ch: Dictionary = c
		note("    channel '%s' (%s): %s .. %s" % [ch["id"], ch["name"],
				ch.get("neg", "-"), ch["pos"]])


## HOLD THE RIG ABSOLUTELY STILL FOR A PHOTOGRAPH, and then KEEP holding it.
##
## Difference imaging can only measure the face if nothing else in the picture
## moves, and an eleven-body rig with the solver running is never quite still —
## measured, three frames of it moved enough to change **1,238 of 1,296 window
## pixels**, which is the whole head, at which point every channel reads the
## same number and the instrument is measuring settling.
##
## `freeze_all()` is not the answer either, and that is the FIRST thing this
## file tried: the game's freeze is hard rule 6's freeze and a frozen limb wears
## a live sheen, so the same still head photographed twice through it differed
## on 1,217 pixels. (`ragdoll_freeze.gd` is where that sheen is measured, and it
## should be.)
##
## So: every limb is made kinematic AND its pose is written back through the
## physics server immediately before each capture. `_pin()` takes the pose,
## `_repin()` re-asserts it. Two calls, no overlay, and the calibration below —
## the same face photographed twice, three frames apart, with the same
## re-assertion in between — reads it back as zero.
var _pinned: Dictionary = {}


func _pin(r: Ragdoll) -> void:
	_pinned.clear()
	for b in r.limbs():
		b.linear_velocity = Vector3.ZERO
		b.angular_velocity = Vector3.ZERO
		PhysicsServer3D.body_set_mode(b.get_rid(),
				PhysicsServer3D.BODY_MODE_KINEMATIC)
		_pinned[b] = b.global_transform


func _repin() -> void:
	for k in _pinned:
		var b := k as PhysicalBone3D
		if b == null or not is_instance_valid(b):
			continue
		var xf: Transform3D = _pinned[b]
		b.global_transform = xf
		PhysicsServer3D.body_set_state(b.get_rid(),
				PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
		PhysicsServer3D.body_set_state(b.get_rid(),
				PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(b.get_rid(),
				PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)


# =====================================================================
#  2. HOW FAR AWAY DOES ANYBODY ACTUALLY LOOK AT ONE?
# =====================================================================
## MEASURED, not assumed, out of three numbers the running game already has:
##
##   * the distance the spawn menu drops a ragdoll at when the crosshair is on
##     nothing (`SpawnMenu.FREE_AIR_DIST`) — where one appears in front of you;
##   * how far the Grip Beam holds a limb it has picked up — where you are
##     standing while you pose one;
##   * how far away this file's own `aim_at_limb()` has to stand to get a limb
##     under the crosshair at all, which is the gesture the C menu uses.
##
## The middle of the three is what everything below is photographed at, and the
## same window is read at the near and far ends too so the answer is a range and
## not one lucky number.
func _t_the_distance_people_look_from() -> void:
	note("--- 2. the distance a player looks at a ragdoll from ------------------")
	var spawned_at := SpawnMenu.FREE_AIR_DIST
	# What the Grip Beam is actually holding a limb at, read off the live tool
	# rather than off a constant: it is scrollable, and 3.0 is only where it
	# starts.
	var carried_at := beam.hold_distance() if beam != null else 3.0
	var head := rag.limb("head")
	var reached := 0.0
	if await aim_at_limb(head, [2.6, 1.9, 3.4]):
		reached = player.global_position.distance_to(head.global_position)
	var three := [spawned_at, carried_at, reached]
	three.sort()
	pose_dist = float(three[1])
	note("    a ragdoll appears %.2f m in front of you from the spawn menu; the "
			% spawned_at + "Grip Beam holds a limb at %.2f m; the C menu's own "
			% carried_at + "ray found this one's head at %.2f m" % reached)
	note("    -> everything below is photographed at %.2f m" % pose_dist)
	check("all three are the sort of distance a person stands at",
			spawned_at > 1.0 and spawned_at < 8.0 and reached > 1.0
					and reached < 8.0, "%s" % [three])


## Put the camera on the ragdoll's face at `d` metres, eye to eye, and work out
## which rectangle of the screen the head is in.
## STAND IN FRONT OF THE FACE, EYE TO EYE, at `d` metres.
##
## THE FACING COMES OFF THE RIG ROOT and NOT off the head body, and that cost
## this file two runs. A `PhysicalBone3D`'s basis is built by
## `Ragdoll._basis_from_y()` from the sidecar's limb AXIS: its Y runs up through
## the skull and the other two columns are whatever the cross products came out
## as, so the head's -Z is not the direction the face looks. Its -Y photographed
## the back of the head; its -Z photographed the side of it, one eye and a cap
## brim pointing out of frame.
##
## The `Ragdoll` node's own basis IS the model's, and the model was exported
## facing Godot -Z like everything else in this project — so `-rag.global_basis.z`
## is the face, exactly. It is only true while the rig is in its bind pose,
## which is what `_pin()` is holding it in.
##
## And the EYE goes at the face's height, not the capsule's origin: `Player`'s
## own `eye_position()` says how far above its origin the camera sits, so the
## offset is read off the player rather than guessed at. Guessing put the camera
## two metres up looking down at a figure in the middle distance.
func face_the_head(d: float) -> void:
	var head := rag.limb("head")
	var at := head.global_position
	var fwd := -rag.global_basis.z
	var out := Vector3(fwd.x, 0.0, fwd.z)
	if out.length() < 0.2:
		out = Vector3(0.0, 0.0, 1.0)
	out = out.normalized()
	player.velocity = Vector3.ZERO
	player.set_physics_process(false)
	var eye_off: float = player.eye_position().y - player.global_position.y
	var stand := at + out * d
	player.global_position = Vector3(stand.x, at.y - eye_off, stand.z)
	await frames(2)
	player.look_at_point(at)
	await frames(3)
	_repin()
	head_px = player.camera.unproject_position(at)
	# The face is about 0.20 m across on a 0.216 m skull; the window is that,
	# projected, with a little slack.
	var edge := player.camera.unproject_position(at + player.camera.global_basis.x * 0.13)
	var half := int(maxf(6.0, absf(edge.x - head_px.x)))
	face_rect = Rect2i(int(head_px.x) - half, int(head_px.y) - half,
			half * 2, half * 2)


func grab_frame() -> Image:
	_repin()
	await _tree.process_frame
	_repin()
	await RenderingServer.frame_post_draw
	return _tree.root.get_texture().get_image()


## How many pixels inside the face window differ between two frames, and where
## the difference is. Returns {n, top, bottom, mid_y, box}.
static func diff(a: Image, b: Image, r: Rect2i, thresh: float = 0.06) -> Dictionary:
	var n := 0
	var sum_y := 0.0
	var top := 1e9
	var bottom := -1e9
	var left := 1e9
	var right := -1e9
	for y in range(maxi(r.position.y, 0), mini(r.end.y, a.get_height())):
		for x in range(maxi(r.position.x, 0), mini(r.end.x, a.get_width())):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			var d: float = maxf(maxf(absf(ca.r - cb.r), absf(ca.g - cb.g)),
					absf(ca.b - cb.b))
			if d < thresh:
				continue
			n += 1
			sum_y += float(y)
			top = minf(top, float(y))
			bottom = maxf(bottom, float(y))
			left = minf(left, float(x))
			right = maxf(right, float(x))
	return {"n": n, "mid_y": sum_y / maxf(1.0, float(n)),
			"top": top, "bottom": bottom, "left": left, "right": right}


# =====================================================================
#  3. THE CONTROLS MOVE REAL GEOMETRY, ON REAL PIXELS
# =====================================================================
func _t_the_controls_move_geometry() -> void:
	note("--- 3. the controls move real geometry -------------------------------")
	# Nothing but world in the frame: the tool belt draws over the lower right
	# and the crosshair sits exactly where the face is.
	ToolManager.set_overlays_visible(_tree, false)
	GripBeam.set_viewmodels_visible(_tree, false)
	await frames(3)
	await face_the_head(pose_dist)
	note("    the head projects to (%.0f, %.0f); the face window is %d x %d px"
			% [head_px.x, head_px.y, face_rect.size.x, face_rect.size.y])
	check("the face is really on the screen at this distance",
			face_rect.size.x > 24 and face_rect.position.x > 0
					and face_rect.end.x < 1280,
			"%s" % face_rect)
	rag.clear_face()
	await frames(3)
	var base := await grab_frame()
	# THE FLOOR OF THE INSTRUMENT, measured before anything is claimed with it:
	# the same still face, photographed twice with nothing changed. Every figure
	# below is a difference against this. `environment.gd` calibrates its own
	# framebuffer checks the same way and for the same reason.
	await frames(3)
	var cal := await grab_frame()
	var floor_px := int(diff(base, cal, face_rect)["n"])
	note("    calibration: the same face photographed twice differs on %d of "
			% floor_px + "%d window pixels" % (face_rect.size.x * face_rect.size.y))
	check("the instrument reads zero when nothing changes", floor_px <= 2,
			"%d pixels" % floor_px)
	await shot("deadpan")

	for c in Ragdoll.face_channels():
		var ch: Dictionary = c
		var id := String(ch["id"])
		var lo := -1.0 if Ragdoll.face_bipolar(id) else 0.0
		var seen: Array = []
		for v in ([1.0, lo] if lo < 0.0 else [1.0]):
			rag.clear_face()
			rag.set_face(id, v)
			await frames(3)
			var img := await grab_frame()
			var d := diff(base, img, face_rect)
			seen.append(d)
			note("    %-6s at %+0.1f: %4d pixels changed, between y=%.0f and "
					% [id, v, d["n"], d["top"]] + "y=%.0f (centroid %.1f)"
					% [d["bottom"], d["mid_y"]])
			check("the %s control moves real geometry on the screen" % id,
					int(d["n"]) >= PIXEL_BAR,
					"%d changed pixels at %.2f m against a %d px bar"
					% [d["n"], pose_dist, PIXEL_BAR])
			check("...and it moves the FACE and not the whole ragdoll" ,
					int(d["n"]) < face_rect.size.x * face_rect.size.y / 3,
					"%d of %d window pixels"
					% [d["n"], face_rect.size.x * face_rect.size.y])
		# THE TWO POLES ARE NOT THE SAME PICTURE. A bipolar channel whose two
		# shapes both moved the same pixels the same way would read as working
		# and be a slider that does nothing.
		if seen.size() == 2:
			var up: Dictionary = seen[0]
			var dn: Dictionary = seen[1]
			check("...and its two ends are different faces, not one",
					absf(float(up["mid_y"]) - float(dn["mid_y"])) > 1.0
							or absf(float(up["n"]) - float(dn["n"])) > 4,
					"centroids %.1f vs %.1f, %d vs %d px"
					% [up["mid_y"], dn["mid_y"], up["n"], dn["n"]])
	rag.clear_face()
	await frames(3)

	# ...AND THE SAME MEASUREMENT AT THE NEAR AND FAR ENDS, so "it reads at the
	# distance people look from" is a range rather than one lucky number.
	for d in [2.0, 6.0]:
		await face_the_head(d)
		rag.clear_face()
		await frames(3)
		var b2 := await grab_frame()
		rag.set_look("startled")
		await frames(3)
		var i2 := await grab_frame()
		var r2 := diff(b2, i2, face_rect)
		note("    at %.1f m a STARTLED face changes %d pixels in a %d x %d window"
				% [d, r2["n"], face_rect.size.x, face_rect.size.y])
		check("a whole expression reads at %.1f m" % d, int(r2["n"]) >= PIXEL_BAR * 2,
				"%d changed pixels" % r2["n"])
		rag.clear_face()
		await frames(2)
	await face_the_head(pose_dist)
	rag.set_look("unimpressed")
	await frames(3)
	await shot("unimpressed")
	rag.set_look("startled")
	await frames(3)
	await shot("startled")
	rag.set_look("wary")
	await frames(3)
	await shot("wary")
	# ...AND FOUR PORTRAITS AT ARM'S LENGTH, purely for the record. The frames
	# above are the honest ones — that is what a face looks like from where you
	# stand — and these are so a reader can see WHAT changed in them.
	for look in ["neutral", "unimpressed", "startled", "blink"]:
		rag.set_look(look)
		await face_the_head(1.1)
		await frames(3)
		await shot("portrait_%s" % look)
	await face_the_head(pose_dist)
	rag.clear_face()
	await frames(3)
	GripBeam.set_viewmodels_visible(_tree, true)
	ToolManager.set_overlays_visible(_tree, true)
	await frames(2)


# =====================================================================
#  4. THE SURFACE: HOLD C ON ANYBODY
# =====================================================================
func _t_the_c_menu() -> void:
	note("--- 4. the C menu on a ragdoll ---------------------------------------")
	var menu := Sandbox.context_menu() as ContextMenu
	if not check("the context menu is in the session", menu != null):
		return
	var head := rag.limb("head")
	var found := await aim_at_limb(head, [2.4, 1.8, 3.2])
	check("a viewpoint exists with the ragdoll's head under the crosshair", found)
	if not found:
		return
	rag.clear_face()
	await frames(2)
	await tap(KEY_C)
	await frames(4)
	check("holding C on a ragdoll opens the panel", menu.is_open())
	check("...on the RAGDOLL and not on a prop",
			menu.face_target() == rag and menu.target() == null,
			"face=%s prop=%s" % [menu.face_target(), menu.target()])
	check("...with the §3 outline on it in the world", menu.highlight_visible())
	var ids := menu.item_ids()
	note("    the panel drew %d rows: %s" % [ids.size(), ids])
	for want in ["look", "face_brow", "face_eyes", "face_mouth", "face_jaw",
			"face_reset"]:
		check("the panel carries a '%s' row" % want, ids.has(want), "%s" % [ids])

	# The + button on the brow row, clicked on its REAL PIXELS.
	var before := rag.face_value("brow")
	var r := menu.item_screen_rect("face_brow_up")
	check("the brow row has a + button you can hit", r.size.x > 0.0, "%s" % r)
	if r.size.x > 0.0:
		await click_at(r.get_center())
		await frames(3)
		check("clicking + raises the brows",
				rag.face_value("brow") > before + 0.2,
				"%.2f -> %.2f" % [before, rag.face_value("brow")])
		check("...and the morph target on the mesh went with it",
				rag.face_shape_weight("brow_up") > 0.2,
				"brow_up weight %.3f" % rag.face_shape_weight("brow_up"))
		check("...while its opposite stayed at zero, so the two can never fight",
				is_zero_approx(rag.face_shape_weight("brow_down")),
				"brow_down weight %.3f" % rag.face_shape_weight("brow_down"))
	# Stepping the LOOK row writes all four channels.
	var lr := menu.item_screen_rect("look_next")
	if check("the look row has a step button", lr.size.x > 0.0, "%s" % lr):
		await click_at(lr.get_center())
		await frames(3)
		note("    one step of the look row gives '%s': %s"
				% [rag.current_look(), rag.face_state()])
		check("stepping the look row writes a NAMED face",
				rag.current_look() != "" and Ragdoll.LOOKS.has(rag.current_look()),
				"'%s'" % rag.current_look())
	await shot("c_menu_on_a_face")
	# ...and back to deadpan in one click.
	var rr := menu.item_screen_rect("face_reset")
	if check("there is a way back to deadpan", rr.size.x > 0.0, "%s" % rr):
		await click_at(rr.get_center())
		await frames(3)
		check("one click puts the face back to deadpan", rag.face_is_neutral(),
				"%s" % [rag.face_state()])
	await tap(KEY_C)
	await frames(4)
	check("C closes it again", not menu.is_open())


func click_at(pos: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = pos
	m.global_position = pos
	Input.parse_input_event(m)
	await _tree.process_frame
	await frames(1)
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		Input.parse_input_event(e)
		await _tree.process_frame
	await frames(1)


# =====================================================================
#  5. DEADPAN, IN MILLIMETRES
# =====================================================================
## §1: "deadpan, not cartoon ... the comedy comes from ragdolls and physics, not
## from a stylised face". That is an adjective, so this turns it into numbers a
## critic can argue with: the WHOLE travel of every control, in millimetres, on
## a 1.78 m figure — read off the Blender script's own shape data through the
## sidecar rather than off this file's opinion.
func _t_deadpan() -> void:
	note("--- 5. how big is this face, in millimetres --------------------------")
	var height := float(Ragdoll.meta().get("height", 1.78))
	# The travel is measured on the running mesh: a vertex's position with the
	# shape at 0 and at 1, straight out of the ArrayMesh's blend shape arrays.
	var mesh := rag.mesh_instance.mesh as ArrayMesh
	if not check("the mesh is an ArrayMesh whose shapes can be read", mesh != null):
		return
	var worst := 0.0
	for i in mesh.get_blend_shape_count():
		var sname := String(mesh.get_blend_shape_name(i))
		var travel := _shape_travel(mesh, i)
		_amp[sname] = travel
		worst = maxf(worst, travel)
		note("    %-12s moves geometry at most %5.1f mm  (%.2f%% of a %.2f m figure)"
				% [sname, travel * 1000.0, 100.0 * travel / height, height])
	check("NOTHING ON THIS FACE MOVES MORE THAN 30 mm", worst <= 0.031,
			"the biggest travel is %.1f mm" % (worst * 1000.0))
	check("...which is under 2% of the figure's own height",
			worst / height < 0.02, "%.2f%%" % (100.0 * worst / height))
	check("...and every control is worth something", _least() > 0.004,
			"the smallest travel is %.1f mm" % (_least() * 1000.0))


func _least() -> float:
	var lo := 1e9
	for k in _amp:
		lo = minf(lo, float(_amp[k]))
	return lo


## The largest distance any vertex moves for one morph target at full weight.
static func _shape_travel(mesh: ArrayMesh, shape: int) -> float:
	var worst := 0.0
	for si in mesh.get_surface_count():
		var per_surface: Array = mesh.surface_get_blend_shape_arrays(si)
		if shape >= per_surface.size():
			continue
		var target: Array = per_surface[shape]
		var base: Array = mesh.surface_get_arrays(si)
		var tv: PackedVector3Array = target[Mesh.ARRAY_VERTEX]
		var bv: PackedVector3Array = base[Mesh.ARRAY_VERTEX]
		for i in mini(tv.size(), bv.size()):
			worst = maxf(worst, (tv[i] - bv[i]).length())
	return worst


# =====================================================================
#  6. IT SURVIVES SAVE/LOAD
# =====================================================================
func _t_save_load() -> void:
	note("--- 6. save and load -------------------------------------------------")
	rag.set_look("wary")
	rag.set_face("jaw", 0.5)
	await frames(3)
	var want := rag.face_state()
	note("    saving a face of %s" % [want])
	check("a face to save", not want.is_empty())
	var ok := Sandbox.save_slot("faceposer_test")
	check("the slot is written", ok)
	Sandbox.cleanup()
	Sandbox.cleanup()
	await frames(8)
	rags.clear()
	check("the yard is empty", _tree.get_nodes_in_group("ragdoll").is_empty(),
			"%d ragdolls left" % _tree.get_nodes_in_group("ragdoll").size())
	check("the slot loads back", Sandbox.load_slot("faceposer_test"))
	await frames(8)
	var back: Ragdoll = null
	for n in _tree.get_nodes_in_group("ragdoll"):
		back = n as Ragdoll
	if not check("a ragdoll came back", back != null):
		return
	rags.append(back)
	rag = back
	note("    it came back wearing %s" % [back.face_state()])
	var same := true
	for k in want:
		if absf(back.face_value(String(k)) - float(want[k])) > 0.001:
			same = false
	check("THE FACE SURVIVES SAVE/LOAD, channel for channel", same,
			"saved %s, loaded %s" % [want, back.face_state()])
	check("...and it reached the mesh, not just the dictionary",
			back.face_shape_weight("jaw_open") > 0.4,
			"jaw_open weight %.3f" % back.face_shape_weight("jaw_open"))
	# ...and a ragdoll that was never posed still saves nothing, so a slot full
	# of ordinary people costs nothing and a pre-face slot reads back deadpan.
	back.clear_face()
	await frames(2)
	var cap := SandboxState.capture_ragdoll(back)
	check("a deadpan face writes NO face key at all", not cap.has("face"),
			"%s" % [cap.keys()])


# =====================================================================
#  7. AND IT WORKS ON A CIVILIAN
# =====================================================================
func _t_a_civilian() -> void:
	note("--- 7. a civilian ----------------------------------------------------")
	civ = Civilian.spawn(Transform3D(Basis.IDENTITY, Vector3(4.0, PLAZA, 4.0)))
	if not check("a civilian spawns", civ != null):
		return
	await frames(30)
	var c := civ as Ragdoll
	check("a civilian IS a ragdoll, so it has the same face",
			c != null and c.has_face(), "has_face=%s" % (c.has_face() if c else "-"))
	if c == null:
		return
	c.set_look("unimpressed")
	await frames(3)
	note("    the civilian's face reads %s; brow_down on the mesh is %.3f"
			% [c.face_state(), c.face_shape_weight("brow_down")])
	check("posing a civilian's face reaches its mesh",
			c.face_shape_weight("brow_down") > 0.5,
			"brow_down %.3f" % c.face_shape_weight("brow_down"))
	check("...through exactly the same channels", c.face_value("brow") < -0.5,
			"brow %.2f" % c.face_value("brow"))
	# ...and it is the CIVILIAN's face, not a shared one: the ragdoll beside it
	# must not have changed.
	if rag != null and is_instance_valid(rag):
		check("...and it is HIS face and not everybody's",
				rag.face_is_neutral(), "the other rig reads %s" % [rag.face_state()])
	await frames(4)
	if is_instance_valid(civ):
		civ.queue_free()
	await frames(2)
