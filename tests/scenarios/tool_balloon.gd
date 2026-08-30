extends ToolScenario
## THE BALLOON TOOL, driven the way a player drives it.
##
## The claim being tested is the one the brief makes: **it is buoyant, it hangs
## on a string that is the existing catenary rope, its buoyancy is adjustable,
## and it lifts a prop to a STABLE EQUILIBRIUM rather than accelerating away.**
## That last word is the whole reason `balloon_link.gd` has an atmosphere in it,
## and it is the one thing a constant upward force can never do — so it is
## measured here twice over: the settled height is checked against the ceiling
## the link's own formula predicts, and the flight is watched for overshoot and
## for a velocity that never comes back to zero.
##
## Everything goes through synthesized input: `]` for the tool, the mouse wheel
## for the colour, `-`/`=` for the lift, a click to place. The one place a value
## is pushed through `set_setting()` instead of thirty key presses is the big
## lift change in test 4, and it is the same call the spawn menu's slider will
## make.
##
## THE RIG IS THE GAME'S OWN CRATE, not a token mass. `prop_crate_wood` is
## 74.8 kg and it is what a player reaches for, so the numbers in this file are
## the numbers a player will see.

const CRATE := "prop_crate_wood"
const CRATE_MASS := 74.834
const CRATE_HALF := 0.5

## How far the spawned balloon may be from the ghost that was drawn for it.
##
## THIS USED TO BE 0.25 m AND IT WAS NOT MEASURING PLACEMENT. The old check read
## the balloon's position `frames(8)` after the click — but the balloon is under
## its full 2.45 kN of lift from the instant it exists, and it hauls the crate
## with it at about 11.5 m/s^2, so the displacement it read grew as t^2 and the
## number of PHYSICS ticks inside eight PROCESS frames is a wall-clock quantity.
## Twelve ticks put it at 0.23 m and fourteen at 0.31 m, so the 0.25 m bar sat in
## the middle of the instrument's own noise and flipped on machine load with
## nothing in the game changed (it read 0.265 m on 2026-08-24, and the prop wave
## reproduced the same digits after reverting its mesh change).
##
## The placement is now read on the frame the tool makes the entity, through the
## `attached` signal that fires inside `primary_fire()` before a single physics
## step has run. That is the quantity the check's name claims, it is
## time-independent, and the bar is 25x tighter.
const PLACE_TOL := 0.010

## Where the tool actually put the entity, captured by `_arm_landing()`.
var _landed := Transform3D()
var _landed_seen := false


func run() -> void:
	await boot()
	await _t1_on_the_belt()
	await _t2_placement()
	await _t3_it_lifts_and_stops()
	await _t4_buoyancy_is_adjustable()
	await _t5_teardown()
	note("tool_balloon complete")


# =====================================================================
#  helpers
# =====================================================================
func balloon_links() -> Array:
	return links_of(BalloonLink.KIND)


## Arm a one-shot capture of the transform the tool spawns its entity at, read
## on the frame the tool makes it. `SandboxTool.attached` is emitted inside
## `PlaceTool.primary_fire()`, i.e. synchronously on the input event, so nothing
## has integrated the new body yet and `global_transform` is still exactly the
## `place_transform()` the ghost was drawn from.
func _arm_landing(t: SandboxTool) -> void:
	_landed = Transform3D()
	_landed_seen = false
	if not t.attached.is_connected(_on_attached):
		t.attached.connect(_on_attached)


func _on_attached(_kind: String, a: Node, _b: Node) -> void:
	if a is Node3D:
		_landed = (a as Node3D).global_transform
		_landed_seen = true


## Drop a crate on the plaza and put a balloon on its top face. Returns the
## BalloonLink, or null.
func _tie_to(crate: RigidBody3D) -> BalloonLink:
	var before := balloon_links().size()
	var hit := await click_top(crate)
	if hit.is_empty():
		note("    could not put the crosshair on the crate's top face")
		return null
	if balloon_links().size() != before + 1:
		note("    the click made no balloon (%d links)" % balloon_links().size())
		return null
	return balloon_links()[balloon_links().size() - 1] as BalloonLink


# =====================================================================
#  1. the tool is on the belt and says what it will do
# =====================================================================
func _t1_on_the_belt() -> void:
	note("--- 1. the belt -----------------------------------------------------")
	check("the belt carries the Balloon", tool_names().has("Balloon"),
			", ".join(PackedStringArray(tool_names())))
	var ok := await pick_tool("Balloon")
	check("] reaches it", ok, mount.active_name())
	await frames(3)
	check("the Multi-Tool is in your hands for it", device.device_visible())
	check("the device screen names it", device.screen_text().to_upper() == "BALLOON",
			device.screen_text())

	var t := mount.active() as BalloonTool
	check("it defaults to a lift that can pick the game's own crate up",
			t.lift > CRATE_MASS * 1.5, "%.0f kg against a %.1f kg crate"
					% [t.lift, CRATE_MASS])
	check("the hint quotes the lift and the string",
			t.tool_hint().contains("kg on") and t.tool_hint().contains("m of string"),
			t.tool_hint())

	# The mouse wheel is CLAIMED for the colour, so it must not also cycle tools.
	var idx := mount.active_index()
	var hue0 := t.hue
	await scroll(true, 1)
	await frames(2)
	check("the mouse wheel picks the colour", t.hue != hue0,
			"%d -> %d" % [hue0, t.hue])
	check("...and does NOT cycle tools while it does",
			mount.active_index() == idx, "index %d" % mount.active_index())
	check("...and there are three of them, as §3 names",
			BalloonLink.HUES.size() == 3, "%d hues" % BalloonLink.HUES.size())
	await scroll(false, 1)
	await frames(2)
	check("...and scrolls back", t.hue == hue0, "hue %d" % t.hue)

	# `-` / `=` reach the first setting, which for this tool is the lift.
	var lift0: float = t.lift
	await tap(KEY_EQUAL)
	await frames(2)
	check("= raises the lift", t.lift > lift0,
			"%.0f -> %.0f kg" % [lift0, t.lift])
	await tap(KEY_MINUS)
	await frames(2)
	check("- lowers it again", is_equal_approx(t.lift, lift0), "%.0f kg" % t.lift)
	check("the HUD shows the lift", _hud_shows_first_setting(t),
			mount.hud().shown_setting())


# =====================================================================
#  2a. THE INSTRUMENT, CALIBRATED
# =====================================================================
## A tighter bar is only worth having if it still bites, so the defect the
## placement check exists to catch is REINTRODUCED here, through the game's own
## code path, on every run: the ghost is read, the string setting is then
## lengthened by 0.30 m, and the click therefore puts the balloon 0.30 m further
## along the face normal than the ghost the player was shown. If this section
## does not fail the comparison, the check below is not measuring placement.
func _t2a_calibrate() -> void:
	await clear_props()
	var crate := await place(CRATE, 6.0, 0.0)
	await frames(4)
	var t := mount.active() as BalloonTool
	if t == null:
		check("[calibration] the Balloon is in hand", false)
		return
	var hit := await aim_top(crate)
	if hit.is_empty():
		check("[calibration] the crosshair is on the crate's top face", false)
		return
	var ghost_x := mount.ghost_transform()
	var keep := t.string_len
	t.set_setting("string", keep + 0.30)
	await frames(2)
	_arm_landing(t)
	await click(MOUSE_BUTTON_LEFT)
	await frames(2)
	t.set_setting("string", keep)
	var d := _landed.origin.distance_to(ghost_x.origin)
	check("[calibration] a balloon placed 0.30 m off its own ghost is CAUGHT",
			_landed_seen and d > PLACE_TOL,
			"%.4f m off the ghost, against a %.3f m bar" % [d, PLACE_TOL])
	check("[calibration] ...and the string setting is back where it was",
			is_equal_approx(t.string_len, keep), "%.2f m" % t.string_len)


# =====================================================================
#  2. it lands above the face you clicked, on a string
# =====================================================================
func _t2_placement() -> void:
	note("--- 2. placement ----------------------------------------------------")
	await _t2a_calibrate()
	await clear_props()
	var crate := await place(CRATE, 0.0, 0.0)
	await frames(4)
	var t := mount.active() as BalloonTool

	var top := crate.global_position.y + CRATE_HALF
	var hit := await aim_top(crate)
	check("the crosshair is on the crate's top face", not hit.is_empty())
	if hit.is_empty():
		return
	check("the ghost is drawn before the click", mount.ghost_visible())
	var ghost_x := mount.ghost_transform()
	await shot("ghost_above_the_crate")

	_arm_landing(t)
	var f0 := Engine.get_physics_frames()
	await click(MOUSE_BUTTON_LEFT)
	await frames(8)
	var ticks := Engine.get_physics_frames() - f0

	var bs := entities("tool_balloon")
	check("a balloon entity was spawned", bs.size() == 1, "%d entities" % bs.size())
	check("a balloon link was made", balloon_links().size() == 1,
			"%d links" % balloon_links().size())
	if bs.is_empty() or balloon_links().is_empty():
		return
	var b: RigidBody3D = bs[0]
	var link: BalloonLink = balloon_links()[0]

	# READ ON THE FRAME IT WAS MADE — see PLACE_TOL's comment for why reading it
	# eight frames later was measuring the flight instead of the placement.
	var place_err := _landed.origin.distance_to(ghost_x.origin)
	check("...exactly where the ghost said it would be",
			_landed_seen and place_err < PLACE_TOL,
			"ghost %s vs balloon at the instant it was made %s (%.5f m, bar %.3f)"
					% [ghost_x.origin, _landed.origin, place_err, PLACE_TOL])
	note("    ...and it does NOT stay there, which is what the old instrument "
			+ "was reading: %d physics ticks after the click the lift has "
					% ticks
			+ "already carried it %.3f m (%.3f m up) off the placement point."
					% [b.global_position.distance_to(_landed.origin),
							b.global_position.y - _landed.origin.y])
	check("the balloon floats ABOVE the face, not on it",
			b.global_position.y > top + t.string_len * 0.5,
			"balloon y=%.3f, face y=%.3f, string %.1f m"
					% [b.global_position.y, top, t.string_len])
	check("it is tied to the crate", link.body_b == crate and link.body_a == b)

	# THE STRING IS THE EXISTING CATENARY, not a second cable implementation.
	var rope := link.rope()
	check("the string is a real RopeLink", rope != null and is_instance_valid(rope))
	if rope == null:
		return
	check("...and it is in the constraint graph as a rope",
			constraints_of("rope") == 1, "%d ropes" % constraints_of("rope"))
	# The tie point is checked in the CRATE'S OWN FRAME, not against the world
	# point that was clicked: the balloon starts lifting on the frame it is made,
	# so by the time anything can be read the crate has already moved and a
	# world-space comparison would be measuring the lift, not the knot. (It
	# measured 0.106 m that way, and the tool was innocent.)
	check("...tied to the crate's top face, where the click landed",
			absf(rope.local_b.y - CRATE_HALF) < 0.05
					and absf(rope.local_b.x) < CRATE_HALF
					and absf(rope.local_b.z) < CRATE_HALF,
			"knot at %s in the crate's frame" % [rope.local_b])
	check("...and at the balloon's own neck",
			absf(rope.local_a.length() - 0.3565) < 0.06,
			"%.4f m from the balloon centre" % rope.local_a.length())
	check("...and it is about as long as the setting says",
			absf(rope.length - (t.string_len + BalloonLink.STRING_SLACK)) < 0.12,
			"%.3f m of a %.1f m setting" % [rope.length, t.string_len])

	# §3: "Balloon #e05c6e #4a90d9 #3fa66b, glossy, string #d8d4c8".
	var mi := SandboxTool.mesh_of(b)
	check("the balloon has a mesh to look at", mi != null and mi.mesh != null)
	if mi != null and mi.mesh != null:
		var painted := false
		var glossy := false
		for i in mi.mesh.get_surface_count():
			var m := mi.get_surface_override_material(i) as StandardMaterial3D
			if m == null:
				continue
			for h in BalloonLink.HUES:
				if (h as Color).is_equal_approx(m.albedo_color):
					painted = true
					glossy = m.roughness <= 0.30
		check("the envelope wears one of §3's three balloon hues", painted)
		check("...and it is glossy, as §3 says", glossy)


# =====================================================================
#  3. IT LIFTS THE CRATE AND THEN STOPS — the brief's actual demand
# =====================================================================
func _t3_it_lifts_and_stops() -> void:
	note("--- 3. lift and equilibrium -----------------------------------------")
	if balloon_links().is_empty():
		check("a balloon to fly", false)
		return
	var link: BalloonLink = balloon_links()[0]
	var b := link.body_a as RigidBody3D
	var crate := link.body_b as RigidBody3D
	var y0 := crate.global_position.y
	var want := link.predicted_ceiling()
	note("    crate %.1f kg on %.0f kg of lift -> predicted balloon ceiling %.2f m"
			% [crate.mass, link.lift_kg, want])

	await stand(Vector3(7.0, Yard.PLAZA_Y + 1.6, 7.0), crate.global_position)

	# Watch the whole flight rather than only the ends: an overshoot that comes
	# back is a different animal from a climb that never stops, and only a
	# sampled trace can tell them apart.
	var peak := -1e9
	var vmax := 0.0
	var t_reach := -1.0
	var t := 0.0
	var shot_taken := false
	var y_at_8 := 0.0
	var y_at_12 := 0.0
	while t < 14.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		peak = maxf(peak, b.global_position.y)
		vmax = maxf(vmax, b.linear_velocity.y)
		if t_reach < 0.0 and absf(b.global_position.y - want) < 0.35:
			t_reach = t
		if y_at_8 == 0.0 and t >= 8.0:
			y_at_8 = b.global_position.y
		if y_at_12 == 0.0 and t >= 12.0:
			y_at_12 = b.global_position.y
		if not shot_taken and t > 1.2:
			shot_taken = true
			await aim_at(crate.global_position)
			await shot("lifting")
	var y1 := crate.global_position.y
	var by := b.global_position.y
	var v_end := absf(b.linear_velocity.y)
	await aim_at(b.global_position)
	await shot("at_equilibrium")

	note("    crate y %.3f -> %.3f (%.2f m of lift); balloon settled at %.3f m"
			% [y0, y1, y1 - y0, by])
	note("    peak balloon height %.3f m, overshoot %.3f m, top climb %.2f m/s, "
			% [peak, peak - by, vmax] + "reached the ceiling at t=%.1f s" % t_reach)

	check("the crate leaves the ground", y1 > y0 + 1.5,
			"%.2f m of lift" % (y1 - y0))
	check("...and is genuinely airborne, not resting on anything",
			crate.global_position.y - CRATE_HALF > Yard.PLAZA_Y + 1.0,
			"crate bottom at y=%.3f, plaza at %.2f"
					% [crate.global_position.y - CRATE_HALF, Yard.PLAZA_Y])
	# THE EQUILIBRIUM, against the link's own predicted ceiling rather than
	# against a height typed into this file.
	check("the balloon settles at the ceiling its atmosphere predicts",
			absf(by - want) < 0.45, "%.3f m against a predicted %.3f m" % [by, want])
	# "REACHES EQUILIBRIUM RATHER THAN ACCELERATING AWAY" IS A CLAIM ABOUT
	# ALTITUDE, AND IT IS MEASURED ON ALTITUDE — how far the balloon actually
	# moved over the last two seconds, and over the last six.
	#
	# `linear_velocity` is NOT the measurement to take here, and reading it was
	# wrong the first time: the lift is a force applied every frame and the taut
	# string takes it straight back out again, so the balloon's velocity field
	# alternates and samples at 0.12 m/s while the balloon provably moves 3 mm in
	# six seconds. NOTES.md records `settle()` being caught by the same class of
	# artefact.
	var climb_rate: float = (by - y_at_12) / 2.0
	check("...rather than accelerating away", absf(climb_rate) < 0.05,
			"%.4f m/s of climb over the last two seconds" % climb_rate)
	check("...and it is in the same place six seconds later",
			absf(by - y_at_8) < 0.15,
			"y %.3f at 8 s, %.3f at %.0f s" % [y_at_8, by, t])
	note("    instantaneous velocity field at rest: %.4f m/s (a per-frame "
			% v_end + "constraint artefact - see the comment above)")
	check("...and it got there without porpoising", peak - by < 0.9,
			"%.3f m of overshoot" % (peak - by))
	check("...within a few seconds", t_reach > 0.0 and t_reach < 8.0,
			"%.1f s" % t_reach)

	# The string is doing the carrying, and it SHOWS it: taut when lifting.
	var rope := link.rope()
	check("the string is taut while it is carrying the crate", rope.is_taut(),
			"span %.3f m of a %.3f m rope" % [rope.span(), rope.length])
	var chord := (rope.point_a() + rope.point_b()) * 0.5
	note("    string mid-curve %.4f m below the straight chord"
			% (chord.y - rope.point_on_rope(0.5).y))


# =====================================================================
#  4. BUOYANCY IS ADJUSTABLE, and the ceiling follows it
# =====================================================================
## Three balloons on three crates at three settings, placed with the tool the
## way a player would — the lift moved on the tool BEFORE each placement, not
## reached into afterwards, because that is the only way the setting is reachable
## in the game today. It also puts §3's three hues in one frame.
func _t4_buoyancy_is_adjustable() -> void:
	note("--- 4. adjustable buoyancy ------------------------------------------")
	if balloon_links().is_empty():
		check("a balloon to compare against", false)
		return
	var mid: BalloonLink = balloon_links()[0]
	var t := mount.active() as BalloonTool
	if t == null:
		await pick_tool("Balloon")
		t = mount.active() as BalloonTool

	# --- (a) UNDER-POWERED: 40 kg of lift under a 74.8 kg crate ---
	var weak_crate := await place(CRATE, 3.2, 0.0)
	t.set_setting("lift", 40.0)
	await scroll(true, 1)                      # a different colour, per §3
	await frames(2)
	check("the tool took the lower lift", is_equal_approx(t.lift, 40.0),
			"%.0f kg" % t.lift)
	var weak := await _tie_to(weak_crate)
	check("a weak balloon went on", weak != null)
	if weak == null:
		return
	var settled := await settle([weak_crate], 10.0)
	note("    40 kg of lift under a %.1f kg crate: crate at y=%.3f (resting %.3f), "
			% [weak_crate.mass, weak_crate.global_position.y,
					Yard.PLAZA_Y + CRATE_HALF] + "settled=%s" % settled)
	check("an overloaded balloon cannot lift the crate at all",
			weak_crate.global_position.y < Yard.PLAZA_Y + CRATE_HALF + 0.08,
			"crate y=%.3f" % weak_crate.global_position.y)
	# ...and it has not thrown anything, which is the failure this scenario
	# caught the first time it ran (a 5 kg balloon on this crate flung the pair
	# to y=79 m and y=-73 m; see the damping clamp in balloon_link.gd).
	check("...and nothing is flung",
			absf(weak_crate.global_position.y) < 5.0
					and absf((weak.body_a as Node3D).global_position.y) < 8.0,
			"crate y=%.2f, balloon y=%.2f" % [weak_crate.global_position.y,
					(weak.body_a as Node3D).global_position.y])
	# It IS still buoyant — up at the end of its own string, just not strong
	# enough to take the crate with it. That distinction is what "adjustable"
	# means.
	check("...but it is still floating on its string",
			(weak.body_a as Node3D).global_position.y
					> weak_crate.global_position.y + weak.string_len * 0.5,
			"balloon y=%.3f, crate y=%.3f"
					% [(weak.body_a as Node3D).global_position.y,
							weak_crate.global_position.y])
	await stand(Vector3(7.0, Yard.PLAZA_Y + 1.6, 6.0), weak_crate.global_position)
	await shot("overloaded")

	# --- (b) OVER-POWERED: 500 kg, and the ceiling must move with it ---
	var strong_crate := await place(CRATE, -3.2, 0.0)
	t.set_setting("lift", 500.0)
	await scroll(true, 1)
	await frames(2)
	var strong := await _tie_to(strong_crate)
	check("a strong balloon went on", strong != null)
	if strong == null:
		return
	var sb := strong.body_a as RigidBody3D
	var want := strong.predicted_ceiling()
	var t_el := 0.0
	while t_el < 16.0:
		await _tree.physics_frame
		t_el += 1.0 / 60.0
		if absf(sb.global_position.y - want) < 0.35 \
				and absf(sb.linear_velocity.y) < 0.15:
			break
	var high := sb.global_position.y
	var mid_y := (mid.body_a as Node3D).global_position.y
	note("    500 kg of lift -> predicted %.2f m, settled at %.2f m after %.1f s "
			% [want, high, t_el] + "(the 250 kg balloon is at %.2f m)" % mid_y)
	check("more lift means a higher ceiling", high > mid_y + 2.0,
			"%.2f m against %.2f m" % [high, mid_y])
	check("...and it is the ceiling the formula predicts", absf(high - want) < 0.6,
			"%.2f m against %.2f m" % [high, want])
	check("...and it still stops rather than leaving",
			absf(sb.linear_velocity.y) < 0.2,
			"%.4f m/s of climb" % absf(sb.linear_velocity.y))
	check("...and the three balloons are three different colours",
			mid.hue != weak.hue and weak.hue != strong.hue,
			"hues %d / %d / %d" % [mid.hue, weak.hue, strong.hue])

	await stand(Vector3(9.5, Yard.PLAZA_Y + 1.6, 9.5), Vector3(0.0, 4.0, 0.0))
	await shot("three_balloons")


# =====================================================================
#  5. removing either end takes the whole thing
# =====================================================================
## Done on the WEAK balloon, which is the one still within reach of a standing
## player — the other two are five and eleven metres up, which is itself the
## proof that the lift setting does something.
func _t5_teardown() -> void:
	note("--- 5. teardown -----------------------------------------------------")
	var link: BalloonLink = null
	for l in balloon_links():
		var bl := l as BalloonLink
		if (bl.body_a as Node3D).global_position.y < 3.6:
			link = bl
			break
	check("a balloon within reach to remove", link != null)
	if link == null:
		return
	var crate := link.body_b as RigidBody3D
	var b := link.body_a as RigidBody3D
	var ropes0 := constraints_of("rope")
	var balloons0 := balloon_links().size()

	var ok := await pick_tool("Remover")
	check("cycled to the Remover", ok, mount.active_name())
	var got := await click_prop(b, 3.2)
	check("clicked the balloon", got)
	await frames(8)
	check("the Remover deletes a balloon", not is_instance_valid(b))
	check("...and its link goes with it", balloon_links().size() == balloons0 - 1,
			"%d links" % balloon_links().size())
	check("...and the string with that", constraints_of("rope") == ropes0 - 1,
			"%d ropes" % constraints_of("rope"))
	check("...and the crate it was tied to is left alone",
			is_instance_valid(crate))

	# Now the other way: remove the PROP, and the balloon must not be left
	# floating on a string to nothing.
	await pick_tool("Balloon")
	var t := mount.active() as BalloonTool
	t.set_setting("lift", 40.0)
	await frames(2)
	var link2 := await _tie_to(crate)
	check("a second balloon went on", link2 != null)
	if link2 == null:
		return
	var b2 := link2.body_a as RigidBody3D
	var ropes1 := constraints_of("rope")
	crate.queue_free()
	await frames(12)
	check("removing the prop takes the balloon with it", not is_instance_valid(b2))
	check("...and both its links",
			not is_instance_valid(link2) and constraints_of("rope") == ropes1 - 1,
			"%d ropes" % constraints_of("rope"))
	await clear_props()
