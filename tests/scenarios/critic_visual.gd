extends Scenario
## VISUAL CRITIC PASS — not a builder test.
##
## Drives the player to a fixed set of viewpoints, deliberately including
## unflattering ones (flat empty grass, the raking view down the test-wall row,
## the waterline, a settled prop pile from ankle height), captures a frame at
## each, and prints MEASURED pixel statistics for every frame so the
## "no pure black / no pure white" and palette audits rest on numbers rather
## than on eyeballing.
##
## Assertions here only sanity-check the capture itself (the player got where it
## was sent, the props settled). The judgement lives in the critic's report.

var _player: Player
var _yard: Yard
var _world: Node3D
var _pile: Array = []



## THIS SCENARIO IS ABOUT THE WORLD, so it runs in the FURNISHED yard — §7's
## clutter is exactly what a badly-placed crate would break here. Set in
## `_init` and not in `run()`: the harness reads it straight after `setup()`.
func _init() -> void:
	keeps_yard_clutter = true

func run() -> void:
	_world = _tree.current_scene
	_player = _world.get_node("Player")
	_yard = _world.get_node("Yard")
	await frames(6)

	_audit_lights()
	_audit_shadow_casters()
	_audit_landmarks()

	# ---------------------------------------------------- the plaza sweep ----
	# §6 landmark rule: eye height, plaza centre, one full turn in four steps.
	var eye := Vector3(0.0, Yard.PLAZA_Y, 0.0)
	await place(eye, 0.0, 0.0)
	await frame("plaza_north_whiteblock", [["sky_top", 0.5, 0.06],
			["plaza_near", 0.5, 0.93], ["building", 0.52, 0.44],
			["cloud_body", 0.16, 0.28], ["grass_far", 0.06, 0.495]])
	await place(eye, -90.0, 0.0)
	await frame("plaza_east_testwalls", [["wall_far", 0.5, 0.5],
			["grass_mid", 0.2, 0.66], ["plaza_near", 0.5, 0.95]])
	await place(eye, 180.0, 0.0)
	await frame("plaza_south_halfpipe", [["horizon", 0.5, 0.49],
			["plaza_near", 0.5, 0.95]])
	await place(eye, 90.0, 0.0)
	await frame("plaza_west_pond", [["horizon", 0.5, 0.49],
			["plaza_near", 0.5, 0.95]])

	# straight down at the plaza: expansion joints, curb, self-shadow
	await place(eye, 40.0, -72.0)
	await frame("plaza_looking_down", [["slab", 0.35, 0.5], ["slab2", 0.7, 0.8]])

	# straight up: sky gradient + clouds
	await place(eye, 30.0, 78.0)
	await frame("sky_and_clouds", [["zenith", 0.5, 0.5], ["cloud", 0.3, 0.72],
			["cloud2", 0.7, 0.3]])

	# ------------------------------------------- the honest wide landscape ----
	# Out on open grass, nothing but ground, hills and sky. No hero framing.
	await place(Vector3(-40.0, Yard.GRASS_Y, 62.0), 150.0, 0.0)
	await frame("grass_sky_horizon_wide", [["grass_near", 0.5, 0.88],
			["grass_mid", 0.5, 0.62], ["hills", 0.5, 0.505],
			["sky_low", 0.5, 0.46], ["sky_high", 0.5, 0.1],
			["cloud_body", 0.53, 0.22], ["hill_dry", 0.19, 0.47]])

	await place(Vector3(-40.0, Yard.GRASS_Y, 62.0), 150.0, -68.0)
	await frame("grass_looking_down", [["grass_a", 0.3, 0.4], ["grass_b", 0.7, 0.8]])

	# ---------------------------------------------------- the white block ----
	await place(Vector3(8.0, Yard.GRASS_Y, -45.0), 0.0, 6.0)
	await frame("white_block_outside", [["wall_lit", 0.22, 0.42],
			["wall_shade", 0.62, 0.42], ["interior", 0.5, 0.6]])

	# Inside, standing on interior ramp A (ground -> first floor).
	var run_len: float = Yard.B_FLOOR_H / tan(deg_to_rad(Yard.B_RAMP_PITCH_DEG))
	var rx0: float = Yard.B_X0 + 3.0
	var ramp_x := rx0 + run_len * 0.45
	var ramp_y := Yard.PLAZA_Y + Yard.B_FLOOR_H * 0.45
	var ramp_z: float = Yard.B_Z0 + 4.0 + Yard.B_RAMP_W * 0.5
	await place(Vector3(ramp_x, ramp_y + 0.15, ramp_z), -90.0, -4.0)
	await frame("white_block_inside_on_ramp", [["ramp_deck", 0.5, 0.8],
			["inner_wall", 0.12, 0.45], ["ceiling", 0.5, 0.12]])

	# --------------------------------------------------- the test walls ------
	# Close enough to read 0.25 m minor / 1 m major gridlines.
	await place(Vector3(Yard.TW_X - 5.0, Yard.GRASS_Y, -6.0), -90.0, 12.0)
	await frame("dev_wall_close_A", [["panel", 0.5, 0.5], ["panel2", 0.3, 0.62]])
	await place(Vector3(Yard.TW_X - 5.0, Yard.GRASS_Y, 6.0), -90.0, 12.0)
	await frame("dev_wall_close_B", [["panel", 0.5, 0.5], ["panel2", 0.3, 0.62]])
	# The angle a builder would not pick: raking along the whole row.
	await place(Vector3(Yard.TW_X, Yard.GRASS_Y, -46.0), 178.0, 1.0)
	await frame("dev_walls_raking_row", [["edge", 0.5, 0.5]])

	# ------------------------------------------------------- the half-pipe ----
	await place(Vector3(0.0, Yard.GRASS_Y, 56.0), 180.0, 3.0)
	await frame("half_pipe_from_north", [["trough", 0.5, 0.56],
			["grass", 0.5, 0.85]])
	await place(Vector3(0.0, Yard.GRASS_Y, Yard.HP_CZ), -90.0, 18.0)
	await frame("half_pipe_inside_trough", [["transition", 0.5, 0.5],
			["flat", 0.5, 0.9]])

	# ------------------------------------------------------------ the pond ----
	await place(Vector3(-44.0, Yard.GRASS_Y, 0.0), 90.0, -4.0)
	await frame("pond_shore", [["water", 0.5, 0.6], ["shore", 0.5, 0.83],
			["far_bank", 0.5, 0.5]])
	# Ankle height at the waterline — the shore transition with nowhere to hide.
	await place(Vector3(-48.5, Yard.GRASS_Y, 0.0), 100.0, -16.0)
	await frame("pond_waterline_low", [["water_edge", 0.5, 0.55],
			["grass_edge", 0.5, 0.78]])

	# ------------------------------------------------- the screenshot room ----
	var sr := Vector3(Yard.SR_CX, Yard.PLAZA_Y, Yard.SR_CZ)
	var subject := Props.spawn("prop_crate_wood",
			Transform3D(Basis.from_euler(Vector3(0.0, 0.6, 0.0)),
					sr + Vector3(0.0, 0.5, -0.5)))
	await wait(0.4)
	await settle([subject], 4.0)
	await place(sr + Vector3(0.0, 0.0, 3.6), 0.0, -4.0)
	await frame("screenshot_room_interior", [["wall", 0.12, 0.5],
			["crate", 0.5, 0.62], ["floor", 0.5, 0.9], ["lamp_face", 0.5, 0.012],
			["floor_under_crate", 0.5, 0.76]])

	# ------------------------------------------- a real pile on the plaza ----
	var ids := Props.list_props()
	note("prop ids available: %s" % ", ".join(ids))
	var drops := [
		["prop_crate_wood", Vector3(3.0, 4.0, 2.0)],
		["prop_crate_wood", Vector3(3.4, 6.2, 2.6)],
		["prop_crate_wood", Vector3(2.2, 8.0, 1.4)],
		["prop_barrel_plastic", Vector3(4.6, 4.5, 1.2)],
		["prop_barrel_plastic", Vector3(1.6, 7.0, 3.2)],
		["prop_plank_wood", Vector3(2.6, 3.0, 3.4)],
		["prop_plank_wood", Vector3(4.0, 5.4, 3.0)],
		["prop_girder_metal", Vector3(3.0, 9.5, 2.0)],
		["prop_sphere_metal", Vector3(4.8, 6.0, 2.4)],
		["prop_sphere_metal", Vector3(1.9, 9.0, 1.9)],
		["prop_ramp_concrete", Vector3(5.4, 3.2, 3.0)],
		["prop_ramp_concrete", Vector3(1.2, 5.0, 2.2)],
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 991
	for d in drops:
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.8, 0.8),
				rng.randf_range(0.0, TAU), rng.randf_range(-0.8, 0.8)))
		var p: Vector3 = d[1]
		var body := Props.spawn(d[0], Transform3D(b, Vector3(p.x, Yard.PLAZA_Y + p.y, p.z)))
		if body != null:
			_pile.append(body)
		await frames(6)
	check("pile spawned", _pile.size() == drops.size(), "%d bodies" % _pile.size())
	await wait(0.5)
	var rest := await settle(_pile, 20.0)
	check("pile came to rest", rest, "settled=%s" % rest)

	await place(Vector3(3.0, Yard.PLAZA_Y, 12.0), -8.0, -10.0)
	await frame("prop_pile_eye_height", [["crate", 0.5, 0.55],
			["plaza_lit", 0.14, 0.86], ["plaza_shadow", 0.5, 0.78]])
	# Ankle height: shadow contact, or the lack of it, is unmissable here.
	await place(Vector3(6.5, Yard.PLAZA_Y, 9.0), -22.0, -2.0)
	_player.head.position = Vector3(0.0, 0.28, 0.0)
	await frames(4)
	await frame("prop_pile_ankle_height", [["contact", 0.5, 0.62]])
	_player.head.position = Vector3(0.0, Player.EYE_HEIGHT, 0.0)
	await frames(4)

	# Metal read (§5 / the metallic 0.6 deviation): girder + ball, close.
	var ball := Props.spawn("prop_sphere_metal",
			Transform3D(Basis.IDENTITY, Vector3(-6.0, Yard.PLAZA_Y + 0.25, 8.0)))
	var girder := Props.spawn("prop_girder_metal",
			Transform3D(Basis.from_euler(Vector3(0.0, 0.35, 0.0)),
					Vector3(-6.0, Yard.PLAZA_Y + 0.1, 6.2)))
	var wood := Props.spawn("prop_crate_wood",
			Transform3D(Basis.IDENTITY, Vector3(-8.2, Yard.PLAZA_Y + 0.5, 7.2)))
	var plas := Props.spawn("prop_barrel_plastic",
			Transform3D(Basis.IDENTITY, Vector3(-4.2, Yard.PLAZA_Y + 0.45, 7.2)))
	await wait(0.5)
	await settle([ball, girder, wood, plas], 8.0)
	await place(Vector3(-6.0, Yard.PLAZA_Y, 12.4), 2.0, -12.0)
	await frame("materials_metal_wood_plastic", [["ball", 0.5, 0.52],
			["girder", 0.40, 0.515], ["wood_crate", 0.24, 0.55],
			["plastic_barrel", 0.75, 0.55], ["plaza", 0.5, 0.93]])

	# The whole plaza with the pile on it, from the far corner — the frame a
	# marketing shot would use, so it had better hold up.
	await place(Vector3(-22.0, Yard.PLAZA_Y, 24.0), -28.0, -3.0)
	await frame("plaza_wide_with_props", [["sky", 0.5, 0.12], ["horizon", 0.5, 0.44],
			["plaza", 0.5, 0.8], ["grass", 0.05, 0.55]])

	# ------------------------------------------------- the shadow probe -----
	# Hard rule 7 says every prop casts a crisp shadow. This measures it rather
	# than arguing about it: three frozen props on the plaza, framed ACROSS the
	# sun azimuth so any cast shadow runs left-to-right on screen, then the
	# rendered pixel is read at the exact screen position of where the shadow
	# must land (computed from the sun vector and unprojected through the real
	# camera) and compared with clean plaza 4 m away.
	for p in Props.all_props():
		p.queue_free()
	await frames(4)

	var sun: DirectionalLight3D = _world.get_node("Atmosphere/Sun")
	var sd: Vector3 = -sun.global_transform.basis.z          # direction light travels
	note("[SUN] direction=%s elevation=%.1f deg  ground shadow dir=%s"
			% [sd, rad_to_deg(asin(-sd.y)), Vector2(sd.x, sd.z).normalized()])

	var post := Props.spawn("prop_girder_metal", Transform3D(
			Basis.from_euler(Vector3(0.0, 0.0, deg_to_rad(90.0))),
			Vector3(0.0, Yard.PLAZA_Y + 2.0, 0.0)))
	var box := Props.spawn("prop_crate_wood",
			Transform3D(Basis.IDENTITY, Vector3(4.0, Yard.PLAZA_Y + 0.5, 0.0)))
	var orb := Props.spawn("prop_sphere_metal",
			Transform3D(Basis.IDENTITY, Vector3(-3.0, Yard.PLAZA_Y + 0.25, 0.0)))
	await frames(4)
	for b in [post, box, orb]:
		if b != null:
			b.freeze = true
	await frames(8)

	# Where each shadow MUST land: base point + horizontal sun dir * h/tan(elev)
	var hdir := Vector3(sd.x, 0.0, sd.z).normalized()
	var run_per_m := Vector2(sd.x, sd.z).length() / maxf(-sd.y, 0.001)
	var probes := [
		["post_shadow_mid", Vector3(0.0, Yard.PLAZA_Y, 0.0) + hdir * (2.0 * run_per_m)],
		["post_shadow_tip", Vector3(0.0, Yard.PLAZA_Y, 0.0) + hdir * (3.9 * run_per_m)],
		["crate_shadow", Vector3(4.0, Yard.PLAZA_Y, 0.0) + hdir * (0.5 * run_per_m)],
		["ball_shadow", Vector3(-3.0, Yard.PLAZA_Y, 0.0) + hdir * (0.25 * run_per_m)],
		["control_lit_a", Vector3(0.0, Yard.PLAZA_Y, 0.0) - hdir * 3.0],
		["control_lit_b", Vector3(8.0, Yard.PLAZA_Y, 0.0)],
	]

	await place(Vector3(7.7, Yard.PLAZA_Y, 6.4), 50.0, -16.0)
	await frame("shadow_probe_across_sun")
	_probe("shadow_probe_across_sun", probes)

	await place(Vector3(-5.0, Yard.PLAZA_Y + 9.0, 9.0), -20.0, -44.0)
	await frame("shadow_probe_overhead")
	_probe("shadow_probe_overhead", probes)

	note("capture complete: %d frames" % shots.size())


## Read the rendered pixel at the exact screen position of a world point.
func _probe(label: String, points: Array) -> void:
	await _tree.process_frame
	await RenderingServer.frame_post_draw
	var img := _tree.root.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	var cam: Camera3D = _player.camera
	for p in points:
		var w: Vector3 = p[1]
		if cam.is_position_behind(w):
			note("    %s | %-16s BEHIND CAMERA" % [label, p[0]])
			continue
		var s := cam.unproject_position(w)
		var vp := _tree.root.get_visible_rect().size
		var x := int(clampf(s.x / vp.x, 0.0, 0.9999) * float(img.get_width()))
		var y := int(clampf(s.y / vp.y, 0.0, 0.9999) * float(img.get_height()))
		var c := img.get_pixel(x, y)
		note("    %s | %-16s world=%s screen=(%4d,%4d) rgb(%3d,%3d,%3d)"
				% [label, p[0], w, x, y, _q(c.r), _q(c.g), _q(c.b)])


# =====================================================================
#  camera
# =====================================================================
func place(pos: Vector3, yaw_deg: float, pitch_deg: float) -> void:
	_player.velocity = Vector3.ZERO
	_player.global_position = pos
	_player.set_look(deg_to_rad(yaw_deg), deg_to_rad(pitch_deg))
	await frames(8)
	_player.velocity = Vector3.ZERO
	_player.set_look(deg_to_rad(yaw_deg), deg_to_rad(pitch_deg))
	await frames(6)


# =====================================================================
#  capture + measurement
# =====================================================================
## Capture a frame, then measure it. `samples` are [name, u, v] in 0..1.
func frame(label: String, samples: Array = []) -> void:
	await shot(label)
	await _tree.process_frame
	await RenderingServer.frame_post_draw
	var img := _tree.root.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	_measure(label, img)
	for s in samples:
		var x := int(clampf(float(s[1]), 0.0, 0.9999) * float(img.get_width()))
		var y := int(clampf(float(s[2]), 0.0, 0.9999) * float(img.get_height()))
		var c := img.get_pixel(x, y)
		note("    %s | %-16s (%4d,%4d) = #%s  rgb(%3d,%3d,%3d)" % [label, s[0], x, y,
				c.to_html(false), _q(c.r), _q(c.g), _q(c.b)])


func _q(v: float) -> int:
	return int(round(clampf(v, 0.0, 1.0) * 255.0))


func _measure(label: String, img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var data := img.get_data()
	var stride := 4
	var step := 2

	var n := 0
	var pure_black := 0
	var pure_white := 0
	var below_floor := 0        # darker than #1f2126 (31,33,38) in every channel
	var above_ceiling := 0      # brighter than #f2f3f0 (242,243,240) in every ch
	var min_lum := 1e9
	var max_lum := -1.0
	var min_px := Vector3i.ZERO
	var max_px := Vector3i.ZERO
	var min_at := Vector2i.ZERO
	var max_at := Vector2i.ZERO
	var sr := 0.0
	var sg := 0.0
	var sb := 0.0

	for y in range(0, h, step):
		var row := y * w * stride
		for x in range(0, w, step):
			var i := row + x * stride
			var r: int = data[i]
			var g: int = data[i + 1]
			var b: int = data[i + 2]
			n += 1
			sr += r
			sg += g
			sb += b
			if r == 0 and g == 0 and b == 0:
				pure_black += 1
			if r == 255 and g == 255 and b == 255:
				pure_white += 1
			if r < 31 and g < 33 and b < 38:
				below_floor += 1
			if r > 242 and g > 243 and b > 240:
				above_ceiling += 1
			var lum := 0.2126 * r + 0.7152 * g + 0.0722 * b
			if lum < min_lum:
				min_lum = lum
				min_px = Vector3i(r, g, b)
				min_at = Vector2i(x, y)
			if lum > max_lum:
				max_lum = lum
				max_px = Vector3i(r, g, b)
				max_at = Vector2i(x, y)

	var pct := 100.0 / float(maxi(n, 1))
	note("[PIX] %s  n=%d  mean=rgb(%d,%d,%d)" % [label, n,
			int(sr / n), int(sg / n), int(sb / n)])
	note("      darkest rgb(%d,%d,%d) @%s   brightest rgb(%d,%d,%d) @%s"
			% [min_px.x, min_px.y, min_px.z, min_at,
			   max_px.x, max_px.y, max_px.z, max_at])
	note("      pure#000000=%d (%.4f%%)  pure#ffffff=%d (%.4f%%)  below#1f2126=%d (%.3f%%)  above#f2f3f0=%d (%.3f%%)"
			% [pure_black, pure_black * pct, pure_white, pure_white * pct,
			   below_floor, below_floor * pct, above_ceiling, above_ceiling * pct])
	_dominant(label, img, data, w, h, stride)


## Top colour buckets (5-bit per channel), i.e. what the frame is actually made
## of. This is the evidence for "does the screen match the §3 palette".
func _dominant(label: String, _img: Image, data: PackedByteArray,
		w: int, h: int, stride: int) -> void:
	var buckets: Dictionary = {}
	var total := 0
	for y in range(0, h, 6):
		var row := y * w * stride
		for x in range(0, w, 6):
			var i := row + x * stride
			var r: int = data[i]
			var g: int = data[i + 1]
			var b: int = data[i + 2]
			var key := ((r >> 3) << 10) | ((g >> 3) << 5) | (b >> 3)
			total += 1
			if buckets.has(key):
				var e: Array = buckets[key]
				e[0] += 1
				e[1] += r
				e[2] += g
				e[3] += b
			else:
				buckets[key] = [1, r, g, b]
	var keys: Array = buckets.keys()
	keys.sort_custom(func(a, b): return buckets[a][0] > buckets[b][0])
	var out := PackedStringArray()
	for k in keys.slice(0, 6):
		var e: Array = buckets[k]
		var c := Color8(int(e[1] / e[0]), int(e[2] / e[0]), int(e[3] / e[0]))
		out.append("#%s:%.1f%%" % [c.to_html(false), 100.0 * float(e[0]) / float(total)])
	note("      top colours  %s   (distinct 5-bit buckets: %d of %d samples)"
			% [" ".join(out), keys.size(), total])


# =====================================================================
#  code-side audits (§4 lights, §2.7 shadows, §6 landmarks)
# =====================================================================
func _audit_lights() -> void:
	var lights: Array = []
	_collect(_world, lights)
	var lines := PackedStringArray()
	for l in lights:
		var kind := "dir" if l is DirectionalLight3D else ("omni" if l is OmniLight3D else "spot")
		lines.append("%s(%s,E=%.2f,shadow=%s)" % [l.name, kind, l.light_energy, l.shadow_enabled])
	note("[LIGHTS] %d realtime: %s" % [lights.size(), ", ".join(lines)])
	check("light budget <= 8 (§4)", lights.size() <= 8, "%d lights" % lights.size())
	var suns := 0
	for l in lights:
		if l is DirectionalLight3D:
			suns += 1
	check("exactly one sun (§4)", suns == 1, "%d directional lights" % suns)


func _collect(n: Node, out: Array) -> void:
	if n is Light3D:
		out.append(n)
	for c in n.get_children():
		_collect(c, out)


func _audit_shadow_casters() -> void:
	var meshes: Array = []
	_collect_meshes(_world, meshes)
	var off := PackedStringArray()
	for m in meshes:
		if m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			off.append(m.name)
	note("[SHADOW] %d MeshInstance3D in world, %d with cast_shadow=OFF" % [meshes.size(), off.size()])
	note("[SHADOW] off: %s" % ", ".join(off.slice(0, 40)))
	var prop_off := 0
	for p in Props.all_props():
		for c in p.get_children():
			if c is MeshInstance3D and c.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				prop_off += 1
	check("no shadowless props (hard rule 7)", prop_off == 0, "%d prop meshes with shadows off" % prop_off)


func _collect_meshes(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_collect_meshes(c, out)


## §6 landmark rule, measured: the yaw a player must be at to centre each
## landmark from the middle of the plaza, plus whether the line of sight is clear.
func _audit_landmarks() -> void:
	var eye := Vector3(0.0, Yard.PLAZA_Y + Player.EYE_HEIGHT, 0.0)
	var space := _world.get_world_3d().direct_space_state
	for id in _yard.landmark_ids():
		var t: Vector3 = _yard.landmark(id)
		var d := t - eye
		var yaw := rad_to_deg(atan2(-d.x, -d.z))
		var pitch := rad_to_deg(atan2(d.y, Vector2(d.x, d.z).length()))
		var q := PhysicsRayQueryParameters3D.create(eye, t)
		q.exclude = [_player.get_rid()]
		var hit := space.intersect_ray(q)
		var clear: bool = hit.is_empty()
		var blocker := "clear" if clear else str(hit.get("collider").name)
		note("[LANDMARK] %-16s yaw=%+7.1f deg  pitch=%+5.1f  dist=%6.1fm  los=%s"
				% [id, yaw, pitch, d.length(), blocker])
