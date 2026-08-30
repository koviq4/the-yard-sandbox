extends ToolScenario
## CRITIC — the mass-scaled speed ceiling: WEIGHT, or RUBBER-BANDING?
##
## The builder shipped `ceiling(m) = MAX_SPEED * clamp((SPEED_REF/m)^ALPHA,
## FLOOR, 1)` and declared, in its own words, a risk it did not resolve:
##
##   "A 760 kg wedge now tops out at 5.51 m/s and lags 4.68 m at a moderate
##    150 deg pan (was 2.05 m). That is the price of the 450 deg/s ratio and it
##    may read as rubber-banding."
##
## This scenario decides that, on ORDINARY PLAY rather than on step responses.
## It does not trust the builder's conditions: the builder measured lag in
## METRES, which is a number with no bar attached. A player does not experience
## metres. A player experiences (a) whether the prop is still ON THE SCREEN
## while they turn, (b) whether it comes home when they stop, and (c) whether
## they can still put it where they want it.
##
## So every run here measures FOUR things through one ordinary 105 degree turn
## (150 deg/s for 0.70 s — a normal look-across, not a whip):
##
##   peak lag        metres behind the carry point, the builder's own metric
##   peak off-axis   DEGREES between the crosshair and the prop. This is the
##                   one that matters: half the camera's horizontal FOV is the
##                   line past which the thing you are carrying is not on your
##                   screen any more.
##   off-screen %    the fraction of the manoeuvre the prop's centre spent
##                   outside the camera frustum, measured with the engine's own
##                   Camera3D.is_position_in_frustum, not inferred.
##   recovery        seconds from the end of the turn until it is back within
##                   0.25 m, and the residual 2.5 s later.
##
## ...for five props spanning 14.4 kg to 1,149 kg, at THREE tunings driven on
## the running game inside ONE launch:
##
##   SPEED_ALPHA 0.70  the shipped one
##   SPEED_ALPHA 0.45  a middle candidate the builder's own sweep grid skipped
##                     (it swept 0.30/0.50/0.70 and shipped a value outside the
##                     range its prose argues for)
##   SPEED_ALPHA 0.00  which makes the clamp identically 1.0 and recovers the
##                     OLD single 18 m/s ceiling exactly. This is the A/B.
##
## Part 2 re-measures the beam's own pixels in both views with the builder's
## method AND with a stricter legibility threshold, because "2,644 pixels" says
## nothing about whether a human can see them.

const CARRY_LIFT_PX := -190.0      ## the same lift grip_speed_tune uses
const TURN_DEG := 150.0            ## deg/s — the builder's own "moderate" pan
const TURN_S := 0.70
const RECOVER_S := 2.5

const TUNINGS := [
	[0.70, "SHIPPED"],
	[0.45, "MIDDLE "],
	[0.00, "OLD-FLAT"],
]

const SUBJECTS := [
	"prop_plank_wood",             ##   14.4 kg — under SPEED_REF, the control
	"prop_crate_wood",             ##   74.8 kg — the most carried prop, also under
	"prop_crate_wood_large",       ##  216.9 kg — a big but ordinary build block
	"prop_ramp_concrete",          ##  760.0 kg — the builder's own worst case
	"prop_road_slab_concrete",     ## 1149.1 kg — the heaviest prop in the library
]

var _rows: Array = []
var _half_fov_h := 0.0


func run() -> void:
	await boot()
	GripBeam.reset_tuning()
	var cam := player.camera
	var vp: Vector2 = _tree.root.get_visible_rect().size
	var aspect := vp.x / vp.y
	_half_fov_h = rad_to_deg(atan(tan(deg_to_rad(cam.fov) * 0.5) * aspect))
	note("viewport %.0fx%.0f, camera fov %.1f deg vertical -> half-FOV %.1f deg horizontal"
			% [vp.x, vp.y, cam.fov, _half_fov_h])
	note("MAX_SPEED %.1f  SPEED_REF %.1f  SPEED_FLOOR %.2f   walk %.1f m/s  sprint %.1f m/s"
			% [GripBeam.MAX_SPEED, GripBeam.SPEED_REF, GripBeam.SPEED_FLOOR,
			Player.WALK_SPEED, Player.SPRINT_SPEED])

	note("")
	note("=== the ceiling every prop in the library gets, at each tuning ======")
	for t in TUNINGS:
		GripBeam.SPEED_ALPHA = float(t[0])
		var line := ""
		for id in SUBJECTS:
			var m: float = float(Props.prop_meta(id).get("mass", 1.0))
			line += "  %.0fkg=%.2f" % [m, GripBeam.speed_ceiling(m)]
		note("  alpha %.2f (%s):%s  m/s" % [float(t[0]), t[1], line])
	GripBeam.reset_tuning()

	# =================================================================
	#  1. the ordinary turn
	# =================================================================
	note("")
	note("=== 1. ONE ORDINARY 105 deg TURN (150 deg/s for 0.70 s) ============")
	for id in SUBJECTS:
		for t in TUNINGS:
			var alpha := float(t[0])
			var want_shot: bool = (id == "prop_ramp_concrete") and (alpha == 0.70 or alpha == 0.0)
			var r := await _turn_case(id, alpha, String(t[1]), want_shot)
			if not r.is_empty():
				_rows.append(r)
	GripBeam.reset_tuning()
	_table()
	_verdict_checks()

	# =================================================================
	#  2. the beam's own pixels, both views, two thresholds
	# =================================================================
	note("")
	note("=== 2. THE BEAM ON REAL PIXELS =====================================")
	var fp := await _beam_pixels(false)
	var tp := await _beam_pixels(true)
	for tag in ["fp", "tp"]:
		var d: Dictionary = fp if tag == "fp" else tp
		note("  %s: %d px faint (d>0.06, the builder's threshold) = %.3f%% of frame"
				% [tag, int(d["px"]), float(d["pct"])])
		note("      %d px LEGIBLE (d>0.20) = %.3f%% of frame; mean +%.1f/255, peak +%.1f/255"
				% [int(d["px_strong"]), float(d["pct_strong"]), float(d["mean"]),
				float(d["peak"])])
		note("      pure-#ffffff pixels the beam ADDED: %d" % int(d["white"]))
	var ratio: float = float(fp["px"]) / maxf(float(tp["px"]), 1.0)
	var ratio_s: float = float(fp["px_strong"]) / maxf(float(tp["px_strong"]), 1.0)
	note("  fp/tp ratio: %.2fx on the faint threshold (builder claims 1.91x),"
			% ratio)
	note("              %.2fx on the legible one" % ratio_s)
	check("BEAM the builder's third-person pixel count reproduces (claimed 2,644)",
			int(tp["px"]) >= 2000, "%d px" % int(tp["px"]))
	check("BEAM the builder's fp/tp ratio reproduces (claimed 1.91x, bar 3x)",
			ratio <= 3.0, "%.2fx" % ratio)
	check("BEAM the beam adds no pure-white pixels in either view (hard rule 4)",
			int(fp["white"]) == 0 and int(tp["white"]) == 0,
			"fp %d, tp %d" % [int(fp["white"]), int(tp["white"])])
	check("BEAM ...and the third-person beam is still there at a LEGIBLE strength",
			int(tp["px_strong"]) >= 600,
			"%d px above +17/255, vs %d in first person"
			% [int(tp["px_strong"]), int(fp["px_strong"])])
	note("critic_feel_carry complete")


# =====================================================================
#  the manoeuvre
# =====================================================================
func _turn_case(id: String, alpha: float, tag: String, want_shot: bool) -> Dictionary:
	GripBeam.SPEED_ALPHA = alpha
	var body := await place(id, 0.0, 0.0)
	if body == null:
		check("setup: spawned %s" % id, false)
		return {}
	var m: float = body.mass
	var ceiling := GripBeam.speed_ceiling(m)
	await _stand_off(body, 3.6)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	if beam.held_body() != body:
		check("setup: grabbed %s at alpha %.2f" % [id, alpha], false, tag)
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await clear_props()
		return {}
	# lift it clear of the ground, then let it arrive
	await look(Vector2(0.0, CARRY_LIFT_PX), 10)
	await wait(1.6)
	var cam := player.camera
	var ref := _cam_local(body.global_position)
	var hold := beam.hold_distance()

	var steps := int(TURN_S * 60.0)
	var total_px := deg_to_rad(TURN_DEG) * TURN_S / Player.MOUSE_SENSITIVITY
	var step := Vector2(-total_px / float(steps), 0.0)
	var peak := 0.0
	var peak_ang := 0.0
	var peak_speed := 0.0
	var off := 0
	var n := 0
	for i in steps:
		var e := InputEventMouseMotion.new()
		e.relative = step
		e.screen_relative = step
		e.position = _tree.root.get_visible_rect().size * 0.5
		Input.parse_input_event(e)
		await _tree.physics_frame
		n += 1
		peak = maxf(peak, _carry_error(body, ref))
		peak_ang = maxf(peak_ang, _off_axis_deg(body))
		peak_speed = maxf(peak_speed, body.linear_velocity.length())
		if not cam.is_position_in_frustum(body.global_position):
			off += 1
	if want_shot:
		await shot("turn_end_%s_alpha%.0f" % [id, alpha * 100.0])

	# stop turning and watch it come home
	var recover := -1.0
	var t := 0.0
	var frames_n := int(RECOVER_S * 60.0)
	for i in frames_n:
		await _tree.physics_frame
		t += 1.0 / 60.0
		var err := _carry_error(body, ref)
		if t < 0.25:
			peak = maxf(peak, err)
			peak_ang = maxf(peak_ang, _off_axis_deg(body))
		n += 1
		if not cam.is_position_in_frustum(body.global_position):
			off += 1
		if recover < 0.0 and err < 0.25:
			recover = t
	var residual := _carry_error(body, ref)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await clear_props()

	var row := {
		"id": id, "mass": m, "alpha": alpha, "tag": tag, "ceiling": ceiling,
		"peak": peak, "ang": peak_ang, "off": 100.0 * float(off) / float(n),
		"recover": recover, "residual": residual, "vpeak": peak_speed,
		"hold": hold,
	}
	note("  %-26s %7.1f kg  alpha %.2f  ceiling %5.2f m/s | lag %5.2f m | off-axis"
			% [id, m, alpha, ceiling, peak])
	note("     %6.1f deg (half-FOV %.1f) | off-screen %5.1f%% of the manoeuvre |"
			% [peak_ang, _half_fov_h, float(row["off"])])
	var home_s: String = ("%.2f s" % recover) if recover >= 0.0 else ("NEVER in %.1f s" % RECOVER_S)
	note("     home in %s | residual %.3f m | peak speed %.2f m/s | carried at %.2f m"
			% [home_s, residual, peak_speed, hold])
	return row


# =====================================================================
func _table() -> void:
	note("")
	note("=== THE TABLE ======================================================")
	note("  prop                      mass |  alpha 0.70 SHIPPED |  alpha 0.45  |  alpha 0.00 OLD")
	note("                                 |  lag  off-ax  off% |  lag  off-ax |  lag  off-ax  off%")
	for id in SUBJECTS:
		var a := _row(id, 0.70)
		var b := _row(id, 0.45)
		var c := _row(id, 0.00)
		if a.is_empty() or b.is_empty() or c.is_empty():
			continue
		note("  %-24s %7.1f | %5.2f %6.1f %5.1f | %5.2f %6.1f | %5.2f %6.1f %5.1f"
				% [id, float(a["mass"]),
				float(a["peak"]), float(a["ang"]), float(a["off"]),
				float(b["peak"]), float(b["ang"]),
				float(c["peak"]), float(c["ang"]), float(c["off"])])
	note("")
	note("  RATIOS against the 14.4 kg plank at the same tuning (the mass read):")
	for t in TUNINGS:
		var alpha := float(t[0])
		var base := _row("prop_plank_wood", alpha)
		if base.is_empty():
			continue
		var line := ""
		for id in SUBJECTS:
			var r := _row(id, alpha)
			if r.is_empty():
				continue
			line += "  %.1fkg %.2fx" % [float(r["mass"]),
					float(r["peak"]) / maxf(float(base["peak"]), 1e-4)]
		note("    alpha %.2f:%s" % [alpha, line])


func _row(id: String, alpha: float) -> Dictionary:
	for r in _rows:
		if String(r["id"]) == id and is_equal_approx(float(r["alpha"]), alpha):
			return r
	return {}


## THE BARS, and why each one is a bar rather than a preference.
func _verdict_checks() -> void:
	note("")
	note("=== THE BARS =======================================================")
	# 1. ON SCREEN. A build tool whose held object leaves the frame on an
	#    ORDINARY look-across is not lagging, it is gone. Half the horizontal
	#    FOV is not a taste call - it is where the screen ends.
	var worst_off := 0.0
	var worst_id := ""
	for r in _rows:
		if not is_equal_approx(float(r["alpha"]), 0.70):
			continue
		if float(r["off"]) > worst_off:
			worst_off = float(r["off"])
			worst_id = "%s (%.0f kg, %.1f deg off-axis)" % [r["id"], float(r["mass"]),
					float(r["ang"])]
	check("SHIPPED: the prop stays ON SCREEN through an ordinary 105 deg turn",
			worst_off <= 1.0,
			"worst %.1f%% of the manoeuvre off-screen: %s" % [worst_off, worst_id])

	var worst_off_old := 0.0
	var worst_old_id := ""
	for r in _rows:
		if not is_equal_approx(float(r["alpha"]), 0.0):
			continue
		if float(r["off"]) > worst_off_old:
			worst_off_old = float(r["off"])
			worst_old_id = "%s (%.0f kg)" % [r["id"], float(r["mass"])]
	note("  the SAME bar under the OLD flat ceiling: worst %.1f%% off-screen (%s)"
			% [worst_off_old, worst_old_id])

	# 2. IT COMES HOME. A ceiling low enough to break the ratio can be low
	#    enough to stop the prop ever arriving, which is a worse bug.
	var slowest := -1.0
	var slow_id := ""
	var never := 0
	for r in _rows:
		if not is_equal_approx(float(r["alpha"]), 0.70):
			continue
		if float(r["recover"]) < 0.0:
			never += 1
			slow_id = String(r["id"])
			continue
		if float(r["recover"]) > slowest:
			slowest = float(r["recover"])
			slow_id = "%s (%.0f kg)" % [r["id"], float(r["mass"])]
	check("SHIPPED: every prop is back within 0.25 m inside 1.0 s of stopping",
			never == 0 and slowest <= 1.0,
			"%d never came home; slowest %.2f s: %s" % [never, slowest, slow_id])

	# 3. THE MASS READ ITSELF, which is what the change was for. Preserved
	#    exactly as critic_grip_feel states it: heavy must lag more than light.
	var pl := _row("prop_plank_wood", 0.70)
	var hv := _row("prop_ramp_concrete", 0.70)
	if not pl.is_empty() and not hv.is_empty():
		var r150: float = float(hv["peak"]) / maxf(float(pl["peak"]), 1e-4)
		check("SHIPPED: mass still reads at 150 deg/s (critic_grip_feel's 1.9x bar)",
				r150 >= 1.9, "%.2fx (760 kg %.2f m vs 14.4 kg %.2f m)"
				% [r150, float(hv["peak"]), float(pl["peak"])])

	# 4. CAN IT KEEP UP WITH YOU AT ALL? Nothing to do with flicks: if a prop's
	#    ceiling is below WALK_SPEED it can never catch the carry point while
	#    you are simply walking, and the lag is unbounded rather than transient.
	var below_walk: Array = []
	var below_sprint: Array = []
	GripBeam.SPEED_ALPHA = 0.70
	for id in Props.list_props():
		var meta := Props.prop_meta(id)
		var m: float = float(meta.get("mass", 0.0))
		if m <= 0.0:
			continue
		var c := GripBeam.speed_ceiling(m)
		if c < Player.WALK_SPEED:
			below_walk.append("%s %.0fkg %.2f m/s" % [id, m, c])
		elif c < Player.SPRINT_SPEED:
			below_sprint.append("%s %.0fkg %.2f m/s" % [id, m, c])
	GripBeam.reset_tuning()
	note("  props whose ceiling is BELOW WALK_SPEED (%.1f m/s) at the shipped tuning: %d"
			% [Player.WALK_SPEED, below_walk.size()])
	for s in below_walk:
		note("      %s" % s)
	note("  ...and below SPRINT (%.1f m/s) but above walk: %d"
			% [Player.SPRINT_SPEED, below_sprint.size()])
	for s in below_sprint:
		note("      %s" % s)
	check("SHIPPED: no prop in the library is slower than the player WALKS",
			below_walk.is_empty(),
			"%d props cannot keep up with a walk: %s"
			% [below_walk.size(), ", ".join(below_walk)])


# =====================================================================
#  the beam's own pixels
# =====================================================================
func _beam_pixels(third: bool) -> Dictionary:
	if third:
		await _third_person()
	else:
		await _first_person()
	var crate := await place("prop_crate_wood", 0.0, 0.0)
	await _stand_off(crate, 4.2)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	await look(Vector2(0.0, -150.0), 10)
	await wait(1.6)
	await look(Vector2(90.0, 0.0), 8)
	await wait(1.2)
	GripBeam.set_huds_visible(_tree, false)
	await frames(2)
	var on := await _snap("critic_beam_on_%s" % ("tp" if third else "fp"))
	beam.show_beam(false)
	await frames(3)
	var off := await _snap("critic_beam_off_%s" % ("tp" if third else "fp"))
	beam.show_beam(true)
	GripBeam.set_huds_visible(_tree, true)
	await frames(2)

	var w := on.get_width()
	var h := on.get_height()
	var px := 0
	var strong := 0
	var sum := 0.0
	var peak := 0.0
	var white_on := 0
	var white_off := 0
	for y in range(0, h):
		for x in range(0, w):
			var a := on.get_pixel(x, y)
			var b := off.get_pixel(x, y)
			if a.r >= 0.996 and a.g >= 0.996 and a.b >= 0.996:
				white_on += 1
			if b.r >= 0.996 and b.g >= 0.996 and b.b >= 0.996:
				white_off += 1
			var d := (a.r - b.r) + (a.g - b.g) + (a.b - b.b)
			if d > 0.06:
				px += 1
				sum += d * 85.0
				peak = maxf(peak, d * 85.0)
			if d > 0.20:
				strong += 1
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await clear_props()
	return {"px": px, "pct": 100.0 * float(px) / float(w * h),
			"px_strong": strong, "pct_strong": 100.0 * float(strong) / float(w * h),
			"mean": sum / maxf(float(px), 1.0), "peak": peak,
			"white": maxi(white_on - white_off, 0)}


func _snap(label: String) -> Image:
	await _tree.process_frame
	await RenderingServer.frame_post_draw
	var img := _tree.root.get_texture().get_image()
	var rel := "progress/shots/%s_%s.png" % [name, label]
	img.save_png("res://" + rel)
	shots.append(rel)
	return img


func _third_person() -> void:
	if not player.is_third_person():
		await tap(KEY_V)
	var t := 0.0
	while player.view_blend() < 0.9999 and t < 2.0:
		await _tree.process_frame
		t += 1.0 / 60.0


func _first_person() -> void:
	if player.is_third_person():
		await tap(KEY_V)
	var t := 0.0
	while player.view_blend() > 0.0001 and t < 2.0:
		await _tree.process_frame
		t += 1.0 / 60.0


# =====================================================================
#  helpers
# =====================================================================
func _stand_off(at: Node3D, dist: float) -> void:
	player.velocity = Vector3.ZERO
	var p := at.global_position
	player.global_position = Vector3(p.x, Yard.PLAZA_Y + 0.05, p.z + dist)
	await frames(2)
	player.look_at_point(p)
	await frames(3)


func _cam_local(w: Vector3) -> Vector3:
	var cam := player.camera
	return cam.global_basis.orthonormalized().inverse() * (w - cam.global_position)


func _carry_error(body: Node3D, ref_local: Vector3) -> float:
	var cam := player.camera
	var want := cam.global_position + cam.global_basis.orthonormalized() * ref_local
	return body.global_position.distance_to(want)


## Degrees between the crosshair and the prop, from the camera. This is the
## number a player actually sees: past half the horizontal FOV it is off screen.
func _off_axis_deg(body: Node3D) -> float:
	var cam := player.camera
	var to_prop := body.global_position - cam.global_position
	if to_prop.length_squared() < 1e-6:
		return 0.0
	var fwd := -cam.global_basis.orthonormalized().z
	return rad_to_deg(fwd.angle_to(to_prop.normalized()))
