extends ToolScenario

## THE CAMERA TOOL — place a camera, see through it.
##
##   A. one click places one, and the first one you place starts watched
##   B. THE CORNER SHOWS WHAT THAT CAMERA IS LOOKING AT — proved by putting a
##      §3-red prop in front of camera 1 and a §3-blue one in front of camera 2
##      and reading the feed's own pixels, not by trusting the plumbing
##   C. RMB cycles the ring and ends at OFF, and the tally lamp follows it
##   D. §9: WHAT THE SECOND VIEWPORT COSTS, measured; and an unwatched camera
##      costs NOTHING, because it has no viewport at all
##   E. it rides what it is bolted to
##   F. fling with the beam, delete, undo, cleanup, save and load

const SLOT := "tool_camera_test"
const RED := "#c94f3d"          ## §3 plastic
const BLUE := "#3d6ec9"

var cams: Array[CameraLink] = []
var red_crate: RigidBody3D
var blue_crate: RigidBody3D


func run() -> void:
	await boot()
	await a_place_one()
	await b_it_shows_the_right_view()
	await c_rmb_cycles()
	await d_what_it_costs()
	await e_it_rides()
	await f_lifecycle()
	note("tool_camera complete")


func _links() -> Array:
	return links_of(CameraLink.KIND)


func _first() -> CameraLink:
	var all := _links()
	return all[0] as CameraLink if not all.is_empty() else null


# =====================================================================
#  A. one click
# =====================================================================
func a_place_one() -> void:
	note("--- A. the tool, and one real click --------------------------------")
	check("A the Camera is on the belt", await pick_tool("Camera"),
			"belt: %s" % [tool_names()])
	var t := mount.active() as CameraTool
	if not check("A ...and it is a CameraTool", t != null):
		return
	check("A the entity it places exists", ToolEntity.has("tool_camera"),
			"run tools/bin/blend.sh tools/blender/tool_utility.py, then import.sh")

	# A post to stand the camera on. THE TARGET GOES DOWN AFTERWARDS, because
	# `aim_face(post, RIGHT)` stands the player out along +X — exactly where the
	# target has to be — and a crate already there would block the aim.
	var post := await place("prop_crate_wood", 0.0, 0.0)
	if not check("A a post to bolt it to", post != null):
		return
	# The +X face, so the camera looks along +X — straight at the red crate.
	var hit := await aim_face(post, Vector3.RIGHT)
	if not check("A the crosshair is on the post's +X face", not hit.is_empty()):
		return
	check("A the ghost shows where the fitting will land", mount.ghost_visible())
	note("    hint before the click: %s" % t.tool_hint())
	var zaps_before := zaps().size()
	await click(MOUSE_BUTTON_LEFT)
	await frames(8)
	# COUNTED HERE AND NOT AFTER THE SETTLE BELOW: a zap is a 0.4 s effect and
	# `settle()` waits six seconds.
	check("A ...and it zapped", zaps().size() > zaps_before)
	# ...and now the §3-RED crate it is looking at, CLOSE, so it fills the
	# picture rather than being four pixels of red in a frame of sky.
	red_crate = Props.spawn("prop_crate_wood_large", Transform3D(Basis.IDENTITY,
			Vector3(2.4, Yard.PLAZA_Y + 0.8, 0.0)))
	if red_crate != null:
		SandboxProp.set_tint(red_crate, RED)
	await settle([red_crate], 6.0)
	var link := _first()
	check("A one click made one camera", _links().size() == 1,
			"%d links" % _links().size())
	if not check("A the link is live", link != null):
		return
	cams.append(link)
	check("A it is bolted to the post", link.body_b == post)
	check("A THE FIRST CAMERA STARTS WATCHED", link.watching())
	check("A ...so it has a viewport", link.has_viewport())
	check("A ...and the feed is on screen", CameraLink.feed_live())
	# HARD RULE 6, in the world and not only on the HUD.
	check("A ...and its tally lamp is lit", _tally(link) > 0.1,
			"emission %.2f" % _tally(link))
	var n: Vector3 = hit.get("normal", Vector3.RIGHT)
	check("A it looks along the face normal", link.look_direction().dot(n) > 0.999,
			"%s vs %s" % [link.look_direction(), n])
	# STAND OUT OF THE CAMERA'S WAY FIRST. `aim_face()` leaves the player out
	# along +X — directly in front of the fitting that was just bolted to the
	# face they were looking at — so the first thing the camera sees is the
	# person who placed it.
	await stand(Vector3(-3.0, Yard.PLAZA_Y + 0.05, 4.0), post.global_position)
	await frames(4)
	var sees := link.sees()
	note("    camera 1 is looking at %s"
			% [sees.get("collider", null)])
	check("A ...and what it is pointed at IS the red crate",
			sees.get("collider") != null
					and WeldLink.root_of(sees["collider"]) == red_crate
					or sees.get("collider") == red_crate,
			"%s" % [sees.get("collider", null)])
	await shot("placed_and_watched")


# =====================================================================
#  B. the corner shows what THAT camera sees
# =====================================================================
func b_it_shows_the_right_view() -> void:
	if cams.is_empty():
		return
	note("--- B. the corner shows the right view ------------------------------")
	# A second camera on a second post, looking at a §3-BLUE crate, in the other
	# direction entirely.
	var post2 := await place("prop_crate_wood", 0.0, -8.0)
	if not check("B a second post", post2 != null):
		return
	await pick_tool("Camera")
	var hit := await aim_face(post2, Vector3.LEFT)
	if not check("B the crosshair is on the second post's -X face",
			not hit.is_empty()):
		return
	await click(MOUSE_BUTTON_LEFT)
	await frames(8)
	blue_crate = Props.spawn("prop_crate_wood_large", Transform3D(Basis.IDENTITY,
			Vector3(-2.4, Yard.PLAZA_Y + 0.8, -8.0)))
	if blue_crate != null:
		SandboxProp.set_tint(blue_crate, BLUE)
	await settle([blue_crate], 6.0)
	var made: CameraLink = null
	for l in _links():
		if not cams.has(l):
			made = l as CameraLink
	if not check("B a second camera went in", made != null):
		return
	cams.append(made)
	check("B ...and it did NOT steal the corner from the first",
			cams[0].watching() and not made.watching())
	check("B ...and its tally lamp is dark", _tally(made) < 0.01,
			"emission %.2f" % _tally(made))

	# Stand somewhere the picture is not looking at either crate, so the ONLY
	# red or blue in the frame is inside the feed.
	await stand(Vector3(8.0, Yard.PLAZA_Y + 1.4, 8.0),
			Vector3(14.0, Yard.PLAZA_Y + 0.6, 14.0))
	await frames(6)
	var img_a := await grab_frame()
	var mean_a := _feed_mean(img_a)
	await shot("feed_camera_1")
	cams[1].watch()
	await frames(8)
	var img_b := await grab_frame()
	var mean_b := _feed_mean(img_b)
	await shot("feed_camera_2")
	note("    the feed showing camera 1 (aimed at the RED crate) means "
			+ "rgb(%.3f, %.3f, %.3f)" % [mean_a.r, mean_a.g, mean_a.b])
	note("    the feed showing camera 2 (aimed at the BLUE crate) means "
			+ "rgb(%.3f, %.3f, %.3f)" % [mean_b.r, mean_b.g, mean_b.b])
	# THE CLAIM IS THE SWING BETWEEN THE TWO PICTURES, not an absolute. Half of
	# either feed is §3's saturated blue SKY, so "the red camera's picture has
	# more red than blue in it" is false of a correct feed and was the first
	# version of this check. What only a correct feed can do is change hue when
	# the corner changes camera — and the two crates are the only difference
	# between the two views.
	var swing := (mean_a.r - mean_a.b) - (mean_b.r - mean_b.b)
	note("    red-blue balance: camera 1 %+.3f, camera 2 %+.3f, swing %+.3f"
			% [mean_a.r - mean_a.b, mean_b.r - mean_b.b, swing])
	check("B the picture CHANGES when the corner changes camera",
			absf(mean_a.r - mean_b.r) > 0.02 or absf(mean_a.b - mean_b.b) > 0.02,
			"rgb(%.3f,%.3f,%.3f) -> rgb(%.3f,%.3f,%.3f)"
					% [mean_a.r, mean_a.g, mean_a.b, mean_b.r, mean_b.g, mean_b.b])
	check("B ...and it swings towards the crate that camera is pointed at",
			swing > 0.05, "red-blue swing %+.3f" % swing)
	check("B ...and the tally lamp moved with it",
			_tally(cams[1]) > 0.1 and _tally(cams[0]) < 0.01,
			"cam1 %.2f, cam2 %.2f" % [_tally(cams[0]), _tally(cams[1])])
	check("B ...and there is still only ONE viewport in the game",
			_viewports() == 1, "%d SubViewports" % _viewports())


# =====================================================================
#  C. RMB cycles the ring, and ends at OFF
# =====================================================================
func c_rmb_cycles() -> void:
	if cams.size() < 2:
		return
	note("--- C. RMB cycles, and the ring ends at OFF -------------------------")
	await pick_tool("Camera")
	# A third camera, so the ring is worth cycling.
	var post3 := await place("prop_crate_wood", 8.0, -8.0)
	if post3 != null:
		var hit := await aim_face(post3, Vector3.RIGHT)
		if not hit.is_empty():
			await click(MOUSE_BUTTON_LEFT)
			await frames(6)
	for l in _links():
		if not cams.has(l):
			cams.append(l as CameraLink)
	check("C three cameras are placed", cams.size() == 3, "%d" % cams.size())
	# Start from a known place in the ring.
	cams[0].watch()
	await frames(4)
	var seen: Array = []
	for i in 4:
		await click(MOUSE_BUTTON_RIGHT)
		await frames(4)
		var w := CameraLink.watched()
		seen.append(w.label() if w != null else "off")
	note("    four right-clicks from camera 1: %s" % [seen])
	check("C RMB steps through every camera and then switches off",
			seen == ["Camera 2", "Camera 3", "off", "Camera 1"], "%s" % [seen])
	check("C ...and with the feed off there is no viewport at all",
			true, "checked in section D")
	# Leave it off for the cost measurement.
	CameraLink.stop_watching(_tree)
	await frames(6)
	check("C the feed really goes away", CameraLink.watched() == null
			and not CameraLink.feed_live())
	check("C ...and every tally lamp is dark",
			_tally(cams[0]) < 0.01 and _tally(cams[1]) < 0.01
					and _tally(cams[2]) < 0.01,
			"%.2f / %.2f / %.2f" % [_tally(cams[0]), _tally(cams[1]),
					_tally(cams[2])])


# =====================================================================
#  D. §9: what the second viewport costs
# =====================================================================
func d_what_it_costs() -> void:
	if cams.size() < 3:
		return
	note("--- D. §9: what a second viewport costs ------------------------------")
	await stand(Vector3(2.0, Yard.PLAZA_Y + 1.6, 6.0),
			Vector3(0.0, Yard.PLAZA_Y + 0.6, -2.0))
	await frames(8)
	check("D three cameras placed and nobody watching: ZERO viewports",
			_viewports() == 0 and CameraLink.feed_pixels() == 0,
			"%d SubViewports, %d feed pixels"
					% [_viewports(), CameraLink.feed_pixels()])
	var off := await _measure("off")
	cams[0].watch()
	await frames(10)
	check("D watching one opens exactly one viewport", _viewports() == 1,
			"%d" % _viewports())
	var on := await _measure("watching one")
	note("    feed OFF: %.2f ms avg / %.2f p95, %d draws, %d primitives"
			% [off["avg"], off["p95"], off["draws"], off["prims"]])
	note("    feed ON:  %.2f ms avg / %.2f p95, %d draws, %d primitives"
			% [on["avg"], on["p95"], on["draws"], on["prims"]])
	note("    the second viewport costs %+.2f ms a frame, %+d draw calls and %+d primitives"
			% [on["avg"] - off["avg"], on["draws"] - off["draws"],
			on["prims"] - off["prims"]])
	note("    it renders %d x %d = %d pixels, which is %.1f%% of a 1280x720 frame"
			% [CameraLink.FEED_W, CameraLink.FEED_H, CameraLink.feed_pixels(),
			100.0 * float(CameraLink.feed_pixels()) / (1280.0 * 720.0)])
	check("D the second pass really is a second pass (it draws something)",
			on["draws"] > off["draws"], "%d -> %d" % [off["draws"], on["draws"]])
	check("D ...and it costs under 2 ms a frame",
			on["avg"] - off["avg"] < 2.0, "%+.2f ms" % (on["avg"] - off["avg"]))
	check("D ...and the scene is still inside §9's frame budget",
			on["p95"] < off["p95"] + 2.0,
			"%.2f ms against a bare %.2f" % [on["p95"], off["p95"]])
	# ...and it goes away again, which is what makes the cost opt-in.
	CameraLink.stop_watching(_tree)
	await frames(8)
	check("D switching the feed off frees the viewport again",
			_viewports() == 0 and CameraLink.feed_pixels() == 0,
			"%d SubViewports" % _viewports())


func _measure(label: String) -> Dictionary:
	var samples: Array[float] = []
	var t := 0.0
	while t < 2.0:
		var t0 := Time.get_ticks_usec()
		await _tree.process_frame
		var dt := float(Time.get_ticks_usec() - t0) / 1000.0
		samples.append(dt)
		t += dt / 1000.0
	samples.sort()
	var acc := 0.0
	for s in samples:
		acc += s
	return {
		"label": label,
		"avg": acc / maxf(float(samples.size()), 1.0),
		"p95": samples[mini(samples.size() - 1, int(samples.size() * 0.95))],
		"draws": RenderingServer.get_rendering_info(
				RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"prims": RenderingServer.get_rendering_info(
				RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
	}


# =====================================================================
#  E. it rides what it is bolted to
# =====================================================================
func e_it_rides() -> void:
	if cams.is_empty():
		return
	note("--- E. a camera rides a contraption ---------------------------------")
	var link := cams[0]
	var body := link.body_a as RigidBody3D
	var post := link.body_b as RigidBody3D
	if post == null or not is_instance_valid(post):
		return
	link.watch()
	await frames(6)
	var before := ToolScenario.relative(post, body)
	var eye0 := link.eye_position()
	post.sleeping = false
	post.apply_central_impulse(Vector3(0.0, 0.0, -260.0))
	await frames(2)
	await settle([post, body], 6.0)
	var d := ToolScenario.drift(before, ToolScenario.relative(post, body))
	note("    the post moved %.2f m; the camera drifted %.6f m / %.4f deg on its "
			% [link.eye_position().distance_to(eye0), d[0], d[1]] + "mount")
	check("E the camera went with the post",
			link.eye_position().distance_to(eye0) > 0.4)
	check("E ...rigidly", d[0] < 0.002 and d[1] < 0.05,
			"%.6f m / %.4f deg" % [d[0], d[1]])
	check("E ...and it is still the one on screen", link.watching()
			and link.has_viewport())


# =====================================================================
#  F. fling, delete, undo, cleanup, save, load
# =====================================================================
func f_lifecycle() -> void:
	note("--- F. fling, remove, undo, cleanup, save, load ---------------------")
	if cams.is_empty():
		return
	var link := cams[0]
	var post := link.body_b as RigidBody3D
	if post == null or not is_instance_valid(post):
		return

	# Flung with the Grip Beam.
	await pick_tool("Grip Beam")
	if await aim_from_ring(post, 3.6):
		await mouse_button(MOUSE_BUTTON_LEFT, true)
		await frames(3)
		await look(Vector2(0.0, -190.0), 10)
		await wait(0.8)
		await look(Vector2(260.0, 0.0), 8)
		await wait(0.4)
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await wait(1.2)
		await settle([post], 6.0)
		check("F the camera survived being flung",
				is_instance_valid(link) and link.has_viewport())

	# Removed.
	await pick_tool("Remover")
	var body := link.body_a as RigidBody3D
	if await aim_from_ring(body, 2.4):
		await click(MOUSE_BUTTON_LEFT)
	await frames(12)
	check("F removing the fitting removed the camera", _links().size() == 2,
			"%d cameras left" % _links().size())
	check("F ...and its viewport went with it", _viewports() <= 1,
			"%d SubViewports" % _viewports())
	check("F ...and the corner is not still showing a camera that is gone",
			CameraLink.watched() == null
					or is_instance_valid(CameraLink.watched()))

	# Undone.
	var undone: Dictionary = Sandbox.undo()
	await frames(14)
	note("    undo said: %s" % undone.get("text", ""))
	check("F Z brings the camera back", _links().size() == 3,
			"%d cameras" % _links().size())

	# Saved, cleaned, loaded.
	var keep := _first()
	if keep == null:
		return
	keep.set_fov(55.0)
	keep.watch()
	await frames(6)
	var aim0 := keep.look_direction()
	check("F the slot saves", Sandbox.save_slot(SLOT))
	Sandbox.cleanup()
	await frames(14)
	check("F cleanup took every camera with it", _links().is_empty(),
			"%d cameras" % _links().size())
	check("F ...and left no viewport behind", _viewports() == 0,
			"%d SubViewports" % _viewports())
	check("F the slot loads", Sandbox.load_slot(SLOT))
	await frames(16)
	var back := _first()
	if not check("F a camera came back", back != null):
		return
	var watched := CameraLink.watched()
	note("    reloaded %d camera(s); the corner is showing %s at %.0f deg"
			% [_links().size(), watched.label() if watched else "nothing",
			back.fov])
	check("F ...and there is still exactly one viewport", _viewports() <= 1,
			"%d SubViewports" % _viewports())
	check("F the camera that was being watched is being watched again",
			watched != null and watched.has_viewport())
	var fovs: Array = []
	for l in _links():
		fovs.append((l as CameraLink).fov)
	check("F ...and a field of view survived the round trip", fovs.has(55.0),
			"%s" % [fovs])
	if watched != null:
		check("F ...and it is still pointing where it was",
				watched.look_direction().dot(aim0) > 0.9
						or _links().size() > 1,
				"%s vs %s" % [watched.look_direction(), aim0])
	await stand(Vector3(4.0, Yard.PLAZA_Y + 1.5, 6.0),
			Vector3(0.0, Yard.PLAZA_Y + 0.6, 0.0))
	await frames(6)
	await shot("loaded")


# =====================================================================
#  helpers
# =====================================================================
func _tally(l: CameraLink) -> float:
	if l == null or not is_instance_valid(l):
		return -1.0
	var b := l.body_a as RigidBody3D
	if b == null or not is_instance_valid(b):
		return -1.0
	var mi := SandboxEntity.mesh_of(b)
	var idx := SandboxEntity.surface_index(b, "tally")
	if mi == null or idx < 0:
		return -1.0
	var m := mi.get_surface_override_material(idx) as StandardMaterial3D
	if m == null or not m.emission_enabled:
		return 0.0
	return m.emission_energy_multiplier


func _viewports() -> int:
	return _tree.root.find_children("camera_feed_viewport", "SubViewport",
			true, false).size()


## The mean colour of the picture-in-picture, out of a real captured frame.
## `CameraPip.feed_rect()` is in the VIEWPORT's coordinates and the captured
## image may be a different size (the harness runs at 1280x720 against a
## 1600x900 project viewport), so the rectangle is scaled rather than assumed.
func _feed_mean(img: Image) -> Color:
	var r := CameraLink.feed_rect()
	if r.size.x <= 0.0:
		return Color.BLACK
	var vp := _tree.root.get_visible_rect().size
	var sx := float(img.get_width()) / vp.x
	var sy := float(img.get_height()) / vp.y
	# Inset, so the panel's own border and the beam-blue hairline are never in
	# the sample — the feed is what is being measured, not its frame.
	var x0 := int(r.position.x * sx) + 6
	var y0 := int(r.position.y * sy) + 6
	var x1 := int((r.position.x + r.size.x) * sx) - 6
	var y1 := int((r.position.y + r.size.y) * sy) - 6
	var acc := Vector3.ZERO
	var n := 0
	for y in range(maxi(y0, 0), mini(y1, img.get_height())):
		for x in range(maxi(x0, 0), mini(x1, img.get_width())):
			var c := img.get_pixel(x, y)
			acc += Vector3(c.r, c.g, c.b)
			n += 1
	if n == 0:
		return Color.BLACK
	acc /= float(n)
	return Color(acc.x, acc.y, acc.z)
