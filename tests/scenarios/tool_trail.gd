extends ToolScenario

## THE TRAIL TOOL — a ribbon behind a moving prop.
##
##   A. one click fits one, the ghost shows what it will land on, RMB takes it off
##   B. IT RENDERS. Measured as pixels against the same view with no ribbon in it
##   C. it follows the prop, from the point you clicked and not from its centre
##   D. THE LENGTH SETTING IS METRES OF PATH, at three speeds — which is the
##      claim "keep the last N samples" cannot make
##   E. the colour is §3's, and the pixels say which one
##   F. §9: WHAT TWELVE OF THEM COST, in milliseconds, measured against the same
##      twelve props moving the same way with no trails on them
##   G. a second click re-anchors rather than stacking a second ribbon
##   H. fling with the beam, delete, undo, cleanup, save and load

const SLOT := "tool_trail_test"
const COST_PROPS := 12

var crate: RigidBody3D
var link: TrailLink


func run() -> void:
	await boot()
	await a_fit_one()
	await b_it_renders()
	await c_it_follows()
	await d_length_is_metres()
	await e_the_colour()
	await g_reanchor()
	await f_what_it_costs()
	await h_lifecycle()
	note("tool_trail complete")


func _links() -> Array:
	return links_of(TrailLink.KIND)


func _first() -> TrailLink:
	var all := _links()
	return all[0] as TrailLink if not all.is_empty() else null


# =====================================================================
#  A. one click
# =====================================================================
func a_fit_one() -> void:
	note("--- A. one click fits a trail ---------------------------------------")
	check("A the Trail is on the belt", await pick_tool("Trail"),
			"belt: %s" % [tool_names()])
	var t := mount.active() as TrailTool
	if not check("A ...and it is a TrailTool", t != null):
		return
	crate = await place("prop_crate_wood", 0.0, 0.0)
	if not check("A a crate", crate != null):
		return
	var found := await aim_from_ring(crate, 3.4)
	check("A the crosshair is on the crate", found)
	await frames(2)
	check("A the ghost highlights what the click will take (hard rule 6)",
			mount.ghost_visible())
	note("    hint before the click: %s" % t.tool_hint())
	var zaps_before := zaps().size()
	await click(MOUSE_BUTTON_LEFT)
	await frames(4)
	link = _first()
	check("A one click made one trail", _links().size() == 1,
			"%d links" % _links().size())
	check("A ...and it zapped", zaps().size() > zaps_before)
	if not check("A the link is live", link != null):
		return
	check("A it is anchored on the crate", link.body_a == crate)
	check("A ...and it has only one end, like the Keep-Upright",
			link.body_b == null)
	check("A ...and the ribbon node is drawn", link.ribbon_visible())
	note("    hint with a trail under the crosshair: %s" % t.tool_hint())

	# RMB removes, and then LMB puts it back, because both halves have to work.
	await click(MOUSE_BUTTON_RIGHT)
	await frames(4)
	check("A RMB takes it off again", _links().is_empty(),
			"%d links" % _links().size())
	await click(MOUSE_BUTTON_LEFT)
	await frames(4)
	link = _first()
	check("A ...and LMB puts one back", link != null)


# =====================================================================
#  B. it renders
# =====================================================================
func b_it_renders() -> void:
	if link == null:
		return
	note("--- B. the ribbon puts pixels on the screen -------------------------")
	link.set_length(8.0)
	link.set_width(0.26)
	link.set_hue(0)                                     ## §3 plastic red
	var p0 := crate.global_position
	# A viewpoint square-on to the shove, from far enough back that the whole
	# arc is in shot.
	await stand(Vector3(p0.x + 1.0, Yard.PLAZA_Y + 1.6, p0.z + 7.5),
			p0 + Vector3(2.5, 0.4, 0.0))
	await frames(4)
	crate.sleeping = false
	crate.apply_central_impulse(Vector3(420.0, 130.0, 0.0))
	await wait(1.2)
	# THE RIBBON, PHOTOGRAPHED ALONE. Differencing a frame from BEFORE the throw
	# would have measured the CRATE moving: the first version of this check read
	# 36,724 changed pixels and three different ribbon colours all came out the
	# same grey, because what it was looking at was a wooden box in a new place.
	# READ THE PATH FIRST: `_ribbon_pixels()` refits the trail, which is what
	# lets the caller carry on with a live device, and a refitted trail has been
	# nowhere yet.
	var drew := link.path_length()
	# THE FRAME FIRST. `_ribbon_pixels()` breaks and refits the link, so a shot
	# taken after it photographs a trail that has been nowhere.
	await shot("ribbon")
	var r := await _ribbon_pixels(link)
	var n: int = r[0]
	link = r[2]
	note("    the crate drew %.2f m of path; the ribbon ALONE is %d px" % [drew, n])
	check("B the trail has recorded a real path", drew > 1.0, "%.2f m" % drew)
	check("B THE RIBBON RENDERS", n > 500, "%d px" % n)
	await settle([crate], 6.0)


# =====================================================================
#  C. it follows the prop, from the point you clicked
# =====================================================================
func c_it_follows() -> void:
	if link == null:
		return
	note("--- C. it follows the prop -----------------------------------------")
	var head := link.head_point()
	var local := crate.global_transform.affine_inverse() * head
	check("C the ribbon's head is a fixed point ON the prop",
			local.distance_to(link.anchor_local) < 1e-4,
			"%s vs %s" % [local, link.anchor_local])
	check("C ...and it is the point that was CLICKED, not the centre",
			link.anchor_local.length() > 0.15,
			"%.3f m off the prop's origin" % link.anchor_local.length())
	var before := link.head_point()
	crate.sleeping = false
	crate.apply_central_impulse(Vector3(-300.0, 0.0, 160.0))
	await wait(0.8)
	var moved := link.head_point().distance_to(before)
	note("    the anchor travelled %.2f m and the path grew to %.2f m"
			% [moved, link.path_length()])
	check("C the head moved with the prop", moved > 0.4, "%.2f m" % moved)
	# The last recorded point must be on the path the prop really took.
	var pts := link.points()
	var last: Vector3 = pts[pts.size() - 1]
	check("C ...and the last recorded point is within a step of the head",
			last.distance_to(link.head_point()) < TrailLink.MIN_STEP + 0.25,
			"%.3f m" % last.distance_to(link.head_point()))
	await settle([crate], 6.0)


# =====================================================================
#  D. the length setting is metres of path
# =====================================================================
func d_length_is_metres() -> void:
	if link == null:
		return
	note("--- D. the length setting is METRES OF PATH, at three speeds --------")
	# DROPPED, NOT SHOVED. A crate pushed across the plaza stops: the first
	# version of this section asked for 11 m of ribbon from a crate that
	# travelled 6.34 m and then read the shortfall as a bug in the tool. A fall
	# lays down path at a metre per 1/g seconds and does not run out.
	for entry in [3.0, 7.0, 11.0]:
		var want := float(entry)
		link.set_length(want)
		await frames(2)
		crate.freeze = false
		crate.global_position = Vector3(-12.0, Yard.PLAZA_Y + 19.0, 0.0)
		crate.linear_velocity = Vector3.ZERO
		crate.angular_velocity = Vector3.ZERO
		await frames(4)
		var start := link.head_point()
		var t := 0.0
		while t < 3.0 and link.head_point().distance_to(start) < want + 3.0:
			await frames(1)
			t += 1.0 / 60.0
		var travelled := link.head_point().distance_to(start)
		var got := link.path_length()
		note("    asked for %.1f m: the crate fell %.2f m at %.1f m/s and the "
				% [want, travelled, crate.linear_velocity.length()]
				+ "ribbon holds %.3f m through %d points"
				% [got, link.points().size()])
		check("D a %.1f m trail holds %.1f m of path" % [want, want],
				got <= want + 0.001 and got > want - 0.60,
				"%.3f m against %.1f (the crate went %.2f m)"
						% [got, want, travelled])
		await settle([crate], 6.0)
	link.set_length(TrailLink.LENGTH_DEFAULT)


# =====================================================================
#  E. the colour is §3's
# =====================================================================
func e_the_colour() -> void:
	if link == null:
		return
	note("--- E. the colour comes off §3's palette ---------------------------")
	check("E every hue the tool offers is a §3 palette hex",
			TrailLink.HUES == ["#c94f3d", "#3d6ec9", "#d9b83a", "#3fa66b",
					"#e05c6e", "#3db8f2"], "%s" % [TrailLink.HUES])
	link.set_length(9.0)
	link.set_width(0.26)
	var results: Array = []
	for hue in [0, 1, 3]:
		if link == null:
			break
		link.set_hue(hue)
		link.set_length(9.0)
		link.set_width(0.26)
		crate.freeze = false
		crate.global_position = Vector3(-10.0, Yard.PLAZA_Y + 0.55, 4.0)
		crate.linear_velocity = Vector3.ZERO
		crate.angular_velocity = Vector3.ZERO
		await frames(4)
		await stand(Vector3(-8.0, Yard.PLAZA_Y + 1.7, 11.5),
				Vector3(-6.0, Yard.PLAZA_Y + 0.9, 4.0))
		await frames(3)
		crate.sleeping = false
		crate.apply_central_impulse(Vector3(520.0, 150.0, 0.0))
		await wait(1.1)
		var name := link.hue_name()
		var want := Color(link.hex())
		await shot("hue_%s" % name.replace(" ", "_"))
		var r := await _ribbon_pixels(link)
		var mean: Color = r[1]
		var under: Color = r[3]
		# WHAT THE RIBBON ADDED, not what the pixel ended up as. The ribbon is
		# alpha-blended over a warm grey plaza whose own red already beats its
		# own blue, so a green ribbon at 60% opacity still measures r > b — the
		# first version of this check failed a ribbon that is plainly green in
		# the captured frame. The ribbon's own colour is the DIFFERENCE.
		var d := Color(mean.r - under.r, mean.g - under.g, mean.b - under.b)
		link = r[2]
		results.append([name, d, want])
		note("    %-9s %d ribbon px: the ribbon ADDED (%+.3f, %+.3f, %+.3f) to "
				% [name, r[0], d.r, d.g, d.b]
				+ "rgb(%.3f, %.3f, %.3f) against the hex rgb(%.3f, %.3f, %.3f)"
				% [under.r, under.g, under.b, want.r, want.g, want.b])
		crate.freeze = false
		await settle([crate], 5.0)
	# The claim is about ORDERING, not about absolute values: the ribbon is
	# alpha-blended at a taper, so how MUCH it tints depends on where in the
	# ribbon a pixel is; which way it tints does not.
	# THE CLAIM IS THE ARGMAX, and that is the strongest claim the arithmetic
	# supports. A ribbon at 60% opacity over a WARM grey plaza (rgb 0.74, 0.71,
	# 0.65) tints one channel up and pulls the other two down, and which of the
	# two it pulls down harder is noise: the red ribbon measured -0.049 green
	# against -0.043 blue, a 0.006 difference that a full channel ordering read
	# as a failure. What is never noise is WHICH CHANNEL WENT UP.
	for r in results:
		var name: String = r[0]
		var got: Color = r[1]
		var want: Color = r[2]
		var gi := _argmax(got)
		var wi := _argmax(want)
		check("E the %s ribbon really reads %s" % [name, name],
				gi == wi and _chan(got, gi) > 0.01,
				"the ribbon added most to %s (%+.3f); its hex is mostly %s"
						% [_chan_name(gi), _chan(got, gi), _chan_name(wi)])


# =====================================================================
#  G. a second click re-anchors
# =====================================================================
func g_reanchor() -> void:
	if link == null:
		return
	note("--- G. a second click re-anchors rather than stacking ---------------")
	await pick_tool("Trail")
	var was := link.anchor_local
	var found := await aim_from_ring(crate, 3.0)
	if not check("G the crate can be aimed at again", found):
		return
	await click(MOUSE_BUTTON_LEFT)
	await frames(4)
	check("G there is still exactly ONE trail on the prop", _links().size() == 1,
			"%d links" % _links().size())
	note("    anchor %s -> %s" % [was, link.anchor_local])
	check("G ...and the path started again from the new anchor",
			link.path_length() < 0.5, "%.3f m" % link.path_length())
	# The wheel picks the colour, through the real event path.
	var t := mount.active() as TrailTool
	var h0 := t.hue
	await scroll(true, 2)
	check("G the mouse wheel picks the colour",
			t.hue == posmod(h0 + 2, TrailLink.HUES.size()),
			"%d -> %d" % [h0, t.hue])
	check("G the HUD names the first setting", _hud_shows_first_setting(t),
			"HUD says '%s'" % mount.hud().shown_setting())


# =====================================================================
#  F. what twelve of them cost
# =====================================================================
func f_what_it_costs() -> void:
	note("--- F. §9: what twelve trails cost ---------------------------------")
	# Clear the yard and build a controlled scene: twelve crates in a row, all
	# shoved identically, measured twice — once bare, once with a trail each.
	await clear_props()
	var props: Array[RigidBody3D] = []
	for i in COST_PROPS:
		var p := Props.spawn("prop_crate_wood", Transform3D(Basis.IDENTITY,
				Vector3(-14.0 + float(i) * 2.4, Yard.PLAZA_Y + 0.6, 14.0)))
		if p != null:
			props.append(p)
	await settle(props, 6.0)
	await stand(Vector3(0.0, Yard.PLAZA_Y + 2.2, 26.0),
			Vector3(0.0, Yard.PLAZA_Y + 0.6, 14.0))
	await frames(6)
	var bare := await _throw_and_measure(props, "bare")
	await settle(props, 8.0)

	await pick_tool("Trail")
	var made := 0
	for p in props:
		if TrailLink.fit(p, p.global_position + Vector3(0.0, 0.5, 0.0), world,
				10.0, 0.16, made % TrailLink.HUES.size()) != null:
			made += 1
	await frames(4)
	check("F twelve trails are fitted", made == COST_PROPS, "%d" % made)
	var with := await _throw_and_measure(props, "with 12 trails")
	note("    frame time  bare %.2f ms avg / %.2f p95, %d draws, %d primitives"
			% [bare["avg"], bare["p95"], bare["draws"], bare["prims"]])
	note("    frame time  +12 trails %.2f ms avg / %.2f p95, %d draws, %d primitives"
			% [with["avg"], with["p95"], with["draws"], with["prims"]])
	note("    the cost of twelve trails: %+.2f ms avg, %+d draw calls, %+d primitives"
			% [with["avg"] - bare["avg"], with["draws"] - bare["draws"],
			with["prims"] - bare["prims"]])
	check("F twelve trails cost under a millisecond a frame",
			with["avg"] - bare["avg"] < 1.0,
			"%+.2f ms" % (with["avg"] - bare["avg"]))
	# AGAINST THE BARE SCENE, NOT AGAINST AN ABSOLUTE. This laptop's own p95 on
	# the identical scene with no trails in it is measured two lines up; a bar
	# typed in here would be measuring the machine.
	check("F ...and they do not move the p95 either",
			with["p95"] < bare["p95"] + 1.0,
			"%.2f ms against a bare %.2f" % [with["p95"], bare["p95"]])
	check("F ...and they cost about one draw call each",
			with["draws"] - bare["draws"] <= COST_PROPS + 2,
			"%+d draws for %d trails" % [with["draws"] - bare["draws"], COST_PROPS])
	# ...and a frame with all twelve ribbons IN THE AIR, which the measuring
	# throw above has long since landed from.
	for p in props:
		if is_instance_valid(p):
			p.sleeping = false
			p.apply_central_impulse(Vector3(0.0, 260.0, -320.0))
	await wait(0.75)
	await shot("twelve_trails")
	await settle(props, 8.0)
	await clear_props()
	link = null


func _throw_and_measure(props: Array, label: String) -> Dictionary:
	for p in props:
		if not is_instance_valid(p):
			continue
		p.sleeping = false
		p.apply_central_impulse(Vector3(0.0, 210.0, -300.0))
	await frames(6)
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
#  H. fling, delete, undo, cleanup, save, load
# =====================================================================
func h_lifecycle() -> void:
	note("--- H. fling, remove, undo, cleanup, save, load ---------------------")
	crate = await place("prop_crate_wood", 2.0, 2.0)
	if not check("H a fresh crate", crate != null):
		return
	await pick_tool("Trail")
	var t := mount.active() as TrailTool
	t.set_setting("length", 7.5)
	t.set_setting("colour", 3.0)
	t.set_setting("width", 0.22)
	var found := await aim_from_ring(crate, 3.4)
	check("H the crate can be aimed at", found)
	if found:
		await click(MOUSE_BUTTON_LEFT)
	await frames(4)
	link = _first()
	if not check("H a trail is fitted", link != null):
		return

	# Flung with the Grip Beam.
	await pick_tool("Grip Beam")
	if await aim_from_ring(crate, 3.6):
		await mouse_button(MOUSE_BUTTON_LEFT, true)
		await frames(3)
		await look(Vector2(0.0, -190.0), 10)
		await wait(0.8)
		await look(Vector2(260.0, 0.0), 8)
		await wait(0.4)
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await wait(1.2)
		note("    carried and thrown; the ribbon holds %.2f m of path"
				% link.path_length())
		check("H the trail survived being flung", _links().size() == 1)
		check("H ...and it drew the throw", link.path_length() > 1.0,
				"%.2f m" % link.path_length())
	await settle([crate], 6.0)

	# Removed.
	await pick_tool("Remover")
	if await aim_from_ring(crate, 3.6):
		await click(MOUSE_BUTTON_LEFT)
	await frames(12)
	check("H removing the prop took the trail with it", _links().is_empty(),
			"%d links" % _links().size())

	# Undone.
	var r := Sandbox.undo()
	await frames(14)
	note("    undo said: %s" % r.get("text", ""))
	link = _first()
	check("H Z brings the prop and its trail back", link != null)
	if link == null:
		return
	check("H ...with the colour it had", link.hue == 3,
			"hue %d (%s)" % [link.hue, link.hue_name()])

	# Saved, cleaned, loaded.
	var anchor0 := link.anchor_local
	check("H the slot saves", Sandbox.save_slot(SLOT))
	Sandbox.cleanup()
	await frames(12)
	check("H cleanup took the trail with it", _links().is_empty(),
			"%d links" % _links().size())
	check("H the slot loads", Sandbox.load_slot(SLOT))
	await frames(16)
	link = _first()
	if not check("H a trail came back", link != null):
		return
	note("    reloaded: %.1f m, %.2f m wide, %s" % [link.length, link.width,
			link.hue_name()])
	check_near("H the length survived the round trip", link.length, 7.5, 0.01)
	check_near("H ...and the width", link.width, 0.22, 0.01)
	check("H ...and the colour", link.hue == 3, "%s" % link.hue_name())
	check("H ...and the anchor, in the prop's own frame",
			link.anchor_local.distance_to(anchor0) < 0.01,
			"%s vs %s" % [link.anchor_local, anchor0])
	var body := link.body_a as RigidBody3D
	await stand(body.global_position + Vector3(1.5, 1.7, 8.0),
			body.global_position + Vector3(2.5, 0.8, 0.0))
	await frames(3)
	body.sleeping = false
	body.apply_central_impulse(Vector3(420.0, 190.0, 0.0))
	await wait(0.85)
	check("H ...and the loaded trail draws again", link.path_length() > 0.5,
			"%.2f m" % link.path_length())
	await shot("loaded")


# =====================================================================
#  helpers
# =====================================================================
static func _argmax(c: Color) -> int:
	if c.r >= c.g and c.r >= c.b:
		return 0
	return 1 if c.g >= c.b else 2


static func _chan(c: Color, i: int) -> float:
	return [c.r, c.g, c.b][i]


static func _chan_name(i: int) -> String:
	return ["red", "green", "blue"][i]


## PHOTOGRAPH THE RIBBON ALONE, and return [pixels, the mean colour of those
## pixels WITH the ribbon, the refitted link, the mean of the same pixels
## WITHOUT it].
##
## The obvious measurement — a frame from before the prop was thrown against one
## from after — measures the PROP. It read 36,724 "ribbon" pixels on this
## scenario's first run and gave three different ribbon colours the same grey
## mean, because a wooden crate in a new place is a very large change.
##
## So the prop is FROZEN where it is, the frame is captured, the link is broken,
## the frame is captured again, and the only thing that can differ between the
## two is the ribbon. An identical trail is refitted at the same anchor
## afterwards, so the caller carries on with the device it had.
func _ribbon_pixels(l: TrailLink) -> Array:
	if l == null or not is_instance_valid(l):
		return [0, Color.BLACK, null, Color.BLACK]
	var prop := l.body_a as RigidBody3D
	var was := prop.freeze
	prop.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	prop.freeze = true
	await frames(3)
	var rect := _screen_rect(_path_aabb(l), 30)
	var with_img := await grab_frame()
	var anchor := l.anchor_local
	var length := l.length
	var width := l.width
	var hue := l.hue
	l.break_now()
	await frames(3)
	var without := await grab_frame()
	var n := _diff_in_rect(with_img, without, rect)
	var means := _changed_means(without, with_img, rect)
	var mean: Color = means[1]
	var under: Color = means[0]
	prop.freeze = was
	var again := TrailLink.fit(prop, prop.global_transform * anchor, world,
			length, width, hue)
	await frames(2)
	return [n, mean, again, under]


func _path_aabb(l: TrailLink) -> AABB:
	var pts := l.points()
	if pts.is_empty():
		return AABB(l.head_point(), Vector3.ONE * 0.3)
	var box := AABB(pts[0], Vector3.ZERO)
	for p in pts:
		box = box.expand(p)
	return box.expand(l.head_point()).grow(0.3)


func _screen_rect(box: AABB, pad: int) -> Rect2i:
	var cam: Camera3D = player.camera
	var vp := _tree.root.get_visible_rect().size
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for i in 8:
		var c := box.get_endpoint(i)
		if cam.is_position_behind(c):
			continue
		var s := cam.unproject_position(c)
		lo = Vector2(minf(lo.x, s.x), minf(lo.y, s.y))
		hi = Vector2(maxf(hi.x, s.x), maxf(hi.y, s.y))
	if lo.x > hi.x:
		return Rect2i(0, 0, 0, 0)
	var x0 := clampi(int(lo.x) - pad, 0, int(vp.x) - 1)
	var y0 := clampi(int(lo.y) - pad, 0, int(vp.y) - 1)
	var x1 := clampi(int(hi.x) + pad, 0, int(vp.x) - 1)
	var y1 := clampi(int(hi.y) + pad, 0, int(vp.y) - 1)
	return Rect2i(x0, y0, maxi(x1 - x0, 0), maxi(y1 - y0, 0))


func _diff_in_rect(a: Image, b: Image, rect: Rect2i) -> int:
	if rect.size.x <= 0 or rect.size.y <= 0:
		return 0
	var w := mini(a.get_width(), b.get_width())
	var h := mini(a.get_height(), b.get_height())
	var n := 0
	for y in range(rect.position.y, mini(rect.position.y + rect.size.y, h)):
		for x in range(rect.position.x, mini(rect.position.x + rect.size.x, w)):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.05:
				n += 1
	return n


## The mean colour of the pixels that CHANGED between two frames, IN BOTH
## FRAMES: [what those pixels were, what they became]. That pair is the honest
## way to ask what colour an alpha-blended ribbon is — its pixels are "the plaza,
## tinted", so only the DIFFERENCE between the two means belongs to the ribbon.
func _changed_means(a: Image, b: Image, rect: Rect2i) -> Array:
	if rect.size.x <= 0 or rect.size.y <= 0:
		return [Color.BLACK, Color.BLACK]
	var w := mini(a.get_width(), b.get_width())
	var h := mini(a.get_height(), b.get_height())
	var acc_a := Vector3.ZERO
	var acc_b := Vector3.ZERO
	var n := 0
	for y in range(rect.position.y, mini(rect.position.y + rect.size.y, h)):
		for x in range(rect.position.x, mini(rect.position.x + rect.size.x, w)):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.08:
				acc_a += Vector3(ca.r, ca.g, ca.b)
				acc_b += Vector3(cb.r, cb.g, cb.b)
				n += 1
	if n == 0:
		return [Color.BLACK, Color.BLACK]
	acc_a /= float(n)
	acc_b /= float(n)
	return [Color(acc_a.x, acc_a.y, acc_a.z), Color(acc_b.x, acc_b.y, acc_b.z)]
