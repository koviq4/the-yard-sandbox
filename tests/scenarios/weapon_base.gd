extends ToolScenario
class_name WeaponScenario

## Shared plumbing for the weapon_* scenarios, in the spirit of tool_base.gd.
##
## Everything here either FINDS something or MEASURES something. Nothing calls a
## weapon's fire method: a punt is a real left click through `Input`, exactly as
## a player makes one, so a binding that is broken fails these files.

## §2.4's brightest value, `#f2f3f0`. The same triple `critic_final.gd`,
## `critic_visual.gd` and `beam_white.gd` use, copied rather than imported
## because those are scenarios and not a library.
const CEIL := Vector3i(242, 243, 240)


func weapon(want: String) -> WeaponTool:
	for n in _tree.get_nodes_in_group(WeaponTool.GROUP):
		var w := n as WeaponTool
		if w != null and w.tool_name() == want:
			return w
	return null


func punt() -> PuntTool:
	return weapon("Punt Rig") as PuntTool


func menu() -> SpawnMenu:
	var scene := _tree.current_scene
	return scene.get_node_or_null("SpawnMenu") as SpawnMenu if scene != null else null


# ------------------------------------------------------------ the mouse -----
## A click at a SCREEN POINT rather than at screen centre. `Scenario.click()` is
## right for a tool that fires down the crosshair and useless for a menu, where
## the whole question is which tile you hit.
func click_at(pos: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var m := InputEventMouseMotion.new()
	m.position = pos
	m.global_position = pos
	Input.parse_input_event(m)
	await _tree.process_frame
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		Input.parse_input_event(e)
		await _tree.process_frame
	await frames(1)


## Hold a mouse button down for `secs`. The pull is a HELD right button, so a
## tap would prove nothing about it.
func hold_button(button: MouseButton, secs: float) -> void:
	await mouse_button(button, true)
	await wait(secs)
	await mouse_button(button, false)
	await frames(2)


# ------------------------------------------------------- hard rule 4 -------
## {white, over, max_r, max_g, max_b, bright} for a frame. `white` is pure
## `#ffffff`; `over` is §2.4's ceiling breached in ALL THREE channels at once,
## which is the form `critic_final.gd` and `critic_visual.gd` both use.
static func brightness(img: Image) -> Dictionary:
	var white := 0
	var over := 0
	var mr := 0
	var mg := 0
	var mb := 0
	var brightest := 0.0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			var r := int(round(c.r * 255.0))
			var g := int(round(c.g * 255.0))
			var b := int(round(c.b * 255.0))
			mr = maxi(mr, r)
			mg = maxi(mg, g)
			mb = maxi(mb, b)
			brightest = maxf(brightest, 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b)
			if r >= 255 and g >= 255 and b >= 255:
				white += 1
			if r > CEIL.x and g > CEIL.y and b > CEIL.z:
				over += 1
	return {"white": white, "over": over, "max_r": mr, "max_g": mg,
			"max_b": mb, "bright": brightest}


static func bright_text(d: Dictionary) -> String:
	return "%d pure #ffffff, %d above #f2f3f0, brightest channel rgb(%d,%d,%d)" \
			% [d.get("white", -1), d.get("over", -1), d.get("max_r", -1),
			d.get("max_g", -1), d.get("max_b", -1)]


## HOW MANY PIXELS CHANGED between two frames of the same view, and by how much.
## The instrument for "is the device actually drawn" and "did the flash put
## anything on the screen": an absolute colour test cannot answer either,
## because both are drawn OVER a yard whose colours they partly share.
static func changed_pixels(before: Image, after: Image, eps: float = 0.04) -> int:
	var n := 0
	var h := mini(before.get_height(), after.get_height())
	var w := mini(before.get_width(), after.get_width())
	for y in range(0, h, 2):
		for x in range(0, w, 2):
			var a := before.get_pixel(x, y)
			var b := after.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > eps:
				n += 1
	return n


# ------------------------------------------------------------ the world ----
## Everything the scenario made, gone, including entities and ragdolls, so each
## case starts from bare plaza.
func clear_world() -> void:
	await clear_props()
	for e in ToolEntity.all(_tree):
		(e as Node).queue_free()
	for r in _tree.get_nodes_in_group("ragdoll"):
		(r as Node).queue_free()
	for n in _tree.get_nodes_in_group(Civilian.CIVILIAN_GROUP):
		(n as Node).queue_free()
	await frames(6)


## Stand `back` metres from `at` on a bearing, looking at it. Returns once the
## crosshair ray really lands on `want` (or immediately if `want` is null).
func face(at: Vector3, back: float, bearing: float = 0.0) -> void:
	var d := Vector3(sin(bearing), 0.0, cos(bearing))
	await stand(Vector3(at.x + d.x * back, Yard.PLAZA_Y + 0.05, at.z + d.z * back), at)


## WAIT UNTIL THE WEAPON WILL ACTUALLY FIRE.
##
## EVERY WEAPON IN THIS WAVE HAS A CYCLE AND IT IS LONGER THAN IT LOOKS. The
## Punt Rig re-pressurises for 0.55 s and the Slug Rifle cycles for 1.15; the
## setup between two measurements in these files is about twenty process frames,
## which is a third of a second. So a scenario that measures two props back to
## back gets a reading for the first and SILENCE for the second, and reports it
## as a physics fault. That is exactly what the first run of `weapon_punt`
## did — the 760 kg ramp read 0.000 m/s and the note said "the tool claims
## 8.686", which is the CRATE's number, still sitting in `last_punt_dv()`
## because nothing had overwritten it.
func until_charged(w: Node, timeout: float = 3.0) -> bool:
	var t := 0.0
	while t < timeout:
		if w == null or not w.has_method("ready_fraction"):
			return true
		if float(w.call("ready_fraction")) >= 0.999:
			return true
		await _tree.process_frame
		t += 1.0 / 60.0
	return false


## Live explosion effects — the ONE blast every bang in this game goes through
## (`DynamiteLink.explode()` is what creates them).
func blasts() -> Array:
	return _tree.get_nodes_in_group(ExplosionFx.GROUP)


## THE DEVICE'S OWN PIXELS, isolated by difference. Two frames of the same view,
## one with the device drawn and one without; the pixels that changed ARE the
## device (plus whatever it was occluding, which is the yard and is darker than
## a lit amber coil). Returns the brightest changed pixel and how many of them
## breach §2.4's ceiling.
##
## This is the only honest way to ask "what colour is the tool in my hands".
## Reading the whole frame's brightest red and the whole frame's brightest blue
## and comparing them is a comparison of two pixels in two different places —
## the sky supplies the blue and a zap thirty metres away supplies the red.
static func device_probe(without: Image, with_dev: Image,
		eps: float = 0.05) -> Dictionary:
	var n := 0
	var over := 0
	var best := -1.0
	var br := 0
	var bg := 0
	var bb := 0
	var h := mini(without.get_height(), with_dev.get_height())
	var w := mini(without.get_width(), with_dev.get_width())
	for y in range(0, h, 2):
		for x in range(0, w, 2):
			var a := without.get_pixel(x, y)
			var c := with_dev.get_pixel(x, y)
			if absf(a.r - c.r) + absf(a.g - c.g) + absf(a.b - c.b) <= eps:
				continue
			n += 1
			var r := int(round(c.r * 255.0))
			var g := int(round(c.g * 255.0))
			var b := int(round(c.b * 255.0))
			if r > CEIL.x and g > CEIL.y and b > CEIL.z:
				over += 1
			# THE AMBEREST PIXEL, NOT THE BRIGHTEST ONE, and the difference
			# matters. These devices are mostly §3's `#8a8d92` cast grey, and
			# grey is BRIGHTER in luminance than saturated amber is — the first
			# version of this returned rgb(184,184,175), which is the chassis
			# behaving perfectly, and then failed a check that said "the coil is
			# amber". What identifies the coil is its CHROMA, so that is what
			# is maximised.
			var chroma := float(r - b)
			if chroma > best:
				best = chroma
				br = r
				bg = g
				bb = b
	return {"n": n, "over": over, "r": br, "g": bg, "b": bb}


## A FRAME WITH THE CLOCK STOPPED.
##
## `grab_frame()` costs more than one frame of wall time (it waits for a process
## frame, then for `frame_post_draw`, then reads the texture back), and every
## effect in this game runs on `delta`. A 75 ms muzzle flash is therefore GONE
## by the time the frame it started on has been read back — measured: the saved
## picture of a "flash" showed a rifle 90 ms into its cycle with nothing at the
## muzzle. Stopping the engine clock across the capture costs the game nothing
## (`_process` is handed `delta * time_scale`, i.e. zero) and makes the frame
## the one the check is about.
func grab_frozen() -> Image:
	var was := Engine.time_scale
	Engine.time_scale = 0.0
	var img := await grab_frame()
	Engine.time_scale = was
	return img


## SAVE A FRAME WE ALREADY HAVE, rather than taking a new one.
##
## `Scenario.shot()` captures the CURRENT frame, which is useless for anything
## that lasts 55 milliseconds: by the time the flash has been detected, awaited
## and photographed, `shot()` would be photographing the frame after it. This
## writes the `Image` that was actually measured, so the picture in
## progress/shots and the numbers in the notes are the same frame.
func save_image(img: Image, label: String) -> String:
	_shot_n += 1
	var rel := "progress/shots/%s_%02d_%s.png" % [name, _shot_n, label]
	if img == null:
		push_error("save_image: nothing to save for %s" % label)
		return ""
	var err := img.save_png("res://" + rel)
	if err != OK:
		push_error("save_image failed: %s" % rel)
	shots.append(rel)
	print("[SHOT] ", rel)
	return rel


## HOW BIG THE DEVICE IS ON THE SCREEN, in pixels, from its GEOMETRY. The eight
## corners of the model's world AABB projected through the live camera. Returns
## {rect, area, on_screen} — `area` in square pixels, `on_screen` true when the
## box's centre falls inside the viewport.
##
## This is the honest instrument for "is the tool visible in third person" and a
## difference-of-frames pixel count is not: these devices are §3 cast grey held
## in front of a §3 grey plaza, so a contrast measure reports a plainly visible
## 0.86 m rifle as a couple of hundred pixels.
func device_rect(w: WeaponTool) -> Dictionary:
	var cam := mount.camera()
	if w == null or cam == null:
		return {"rect": Rect2(), "area": 0.0, "on_screen": false}
	var box := w.model_aabb()
	if box.size == Vector3.ZERO:
		return {"rect": Rect2(), "area": 0.0, "on_screen": false}
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for i in 8:
		var c := box.position + Vector3(
				box.size.x if (i & 1) else 0.0,
				box.size.y if (i & 2) else 0.0,
				box.size.z if (i & 4) else 0.0)
		if cam.is_position_behind(c):
			return {"rect": Rect2(), "area": 0.0, "on_screen": false}
		var p := cam.unproject_position(c)
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	var r := Rect2(lo, hi - lo)
	# ...CLIPPED TO THE VIEWPORT, and that is what the check reads.
	#
	# A viewmodel is 0.2 m from the lens: its own bounding box projects to a
	# rectangle several times the size of the screen, whose CENTRE can easily
	# fall outside it. Measured: the Slug Rifle in first person projected to
	# 775,226 px^2 with its centre off the frame, which is a true statement
	# about a projection and a useless one about visibility. The area that
	# matters is the part of the box that is actually on the screen.
	var vp := _tree.root.get_visible_rect()
	var seen := r.intersection(vp)
	return {"rect": r, "area": r.size.x * r.size.y,
			"seen": seen.size.x * seen.size.y,
			"on_screen": seen.size.x > 1.0 and seen.size.y > 1.0}


## §9's budget, measured the way `FreeplayScenario.perf_probe()` measures it, so
## the numbers here can be put beside the ones in NOTES.md. Wall time around
## `process_frame`, sorted, with the peak awake-body count sampled INSIDE the
## window rather than after it (a yard of props that have all landed is a yard
## of sleeping crates, and §9's budget is stated in ACTIVE props).
func perf_probe(secs: float, label: String) -> Dictionary:
	var samples: Array[float] = []
	var t := 0.0
	var awake_peak := 0
	while t < secs:
		var t0 := Time.get_ticks_usec()
		await _tree.process_frame
		var dt := float(Time.get_ticks_usec() - t0) / 1000.0
		samples.append(dt)
		t += dt / 1000.0
		var aw := 0
		for n in _tree.get_nodes_in_group("prop"):
			var b := n as RigidBody3D
			if b != null and not b.freeze and not b.sleeping:
				aw += 1
		awake_peak = maxi(awake_peak, aw)
	if samples.is_empty():
		return {}
	samples.sort()
	var total := 0.0
	for v in samples:
		total += v
	var d := {
		"label": label, "samples": samples.size(),
		"avg_ms": total / samples.size(),
		"p50_ms": samples[samples.size() / 2],
		"p95_ms": samples[mini(samples.size() - 1, int(samples.size() * 0.95))],
		"max_ms": samples[samples.size() - 1],
		"draw_calls": RenderingServer.get_rendering_info(
				RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"props": _tree.get_nodes_in_group("prop").size(),
		"awake": awake_peak,
	}
	note("    PERF [%s]  avg %.2f  p50 %.2f  p95 %.2f  max %.2f ms  %d draws  %d props (%d awake)"
			% [label, d["avg_ms"], d["p50_ms"], d["p95_ms"], d["max_ms"],
			d["draw_calls"], d["props"], d["awake"]])
	return d
