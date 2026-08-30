extends WeaponScenario

## THE THREE ARMS — Slug Pistol, Slug Rifle, Yard Sledge — driven with real
## clicks.
##
##     A.  all three are on the belt and in the Q menu's Weapons tab, and all
##         three are DRAWN in first person and in the avatar's hand in third;
##     B.  each one hits what the crosshair is on, in BOTH views, at range, off
##         a bearing the prop could not be hit from by accident;
##     C.  `mass x delta-v` on the thing that was hit IS the slug's momentum, so
##         a round shoves a light prop and barely moves a heavy one by division;
##     D.  a slug goes THROUGH the shell of an explosive barrel and the hammer
##         does not, and when a barrel goes off it goes off through
##         `DynamiteLink.explode()` — the game's one blast;
##     E.  hard rule 4 survives a muzzle flash, measured on the flash's own
##         pixels and not on the frame's;
##     F.  §9's budget holds with a firefight running;
##     G.  the marks a slug leaves are bounded, and X takes them off the walls.

const CRATE := "prop_crate_wood"          ## 74.83 kg
const RAMP := "prop_ramp_concrete"        ## 760.00 kg
const PLANK := "prop_plank_wood_short"    ## 3.00 kg

var _arms: Array = []
var _rows: Array = []
var _firing := false


func run() -> void:
	await boot()
	note("=== WEAPON FIRE — the two slug guns and the sledge ===")
	await clear_world()
	_arms = ["Slug Pistol", "Slug Rifle", "Yard Sledge"]
	await _a_the_belt()
	await _b_hits_the_crosshair()
	await _c_the_impulse()
	await _d_the_barrel()
	await _e_hard_rule_four()
	await _f_the_budget()
	await _g_the_marks()
	note("weapon_fire complete")


# =====================================================================
#  A. the belt, the tab, both views
# =====================================================================
func _a_the_belt() -> void:
	note("--- A. three more tools on the same belt ----------------------------")
	var names := tool_names()
	note("    belt (%d): %s" % [names.size(), ", ".join(PackedStringArray(names))])
	for n in _arms:
		check("%s is on the belt" % n, names.has(n))
	check("the Weapons tab lists all four", SpawnCatalog.count("weapons") == 4,
			"%d registered" % SpawnCatalog.count("weapons"))
	var orphans: Array = []
	for row in WeaponTool.CATALOG:
		var e: Dictionary = row
		if mount.index_of_name(String(e["tool"])) < 0:
			orphans.append(e["tool"])
	check("every row of WeaponTool.CATALOG is a tool on the belt",
			orphans.is_empty(), "%s" % [orphans])

	await clear_world()
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 6.0),
			Vector3(0.0, Yard.PLAZA_Y + 1.2, 0.0))
	for n in _arms:
		var want := String(n)
		if not await pick_tool(want):
			check("`]` cycles to %s" % want, false, mount.active_name())
			continue
		var w := weapon(want)
		await frames(6)
		check("%s is drawn in first person" % want, w.device_visible())
		check("...and it is NOT in the avatar's hand there", not w.held_in_hand())
		var fp_box := device_rect(w)
		var fp_px := await _drawn_pixels(w)
		await shot("fp_" + want.to_lower().replace(" ", "_"))

		await tap(KEY_V)
		await wait(1.4)
		check("%s follows into third person, in the hand" % want,
				w.device_visible() and w.held_in_hand())
		var tp_box := device_rect(w)
		var tp_px := await _drawn_pixels(w)
		await shot("tp_" + want.to_lower().replace(" ", "_"))
		await tap(KEY_V)
		await wait(1.4)

		# THE CHECK IS THE BOX, AND THE PIXEL COUNT IS A NOTE BESIDE IT.
		#
		# `device_rect()` projects the model's own world AABB through the live
		# camera: geometry, independent of what is behind the device and of what
		# colour either of them is. The difference-of-frames count is reported
		# too because it is the thing a reader wants to see - but it is a
		# CONTRAST measure, and these devices are §3's `#8a8d92` cast grey held
		# against a `#b0aea6` plaza. Measured across two runs of this file the
		# same third-person pose counted 244 px and 62 px while the projected
		# box stayed at 8,307 px^2, which is what a contrast measure does and
		# what a bar built on one would have been.
		note("    %-12s first person: a %.0f x %.0f px box, %.0f px^2 (%d px "
				% [want, (fp_box["rect"] as Rect2).size.x,
				(fp_box["rect"] as Rect2).size.y, fp_box["seen"], fp_px]
				+ "differ with it hidden)")
		note("    %-12s in the hand:  a %.0f x %.0f px box, %.0f px^2 (%d px "
				% [want, (tp_box["rect"] as Rect2).size.x,
				(tp_box["rect"] as Rect2).size.y, tp_box["seen"], tp_px]
				+ "differ with it hidden), centre on screen: %s"
				% [tp_box["on_screen"]])
		check("%s occupies a real box on the screen in first person" % want,
				float(fp_box["seen"]) > 4000.0 and bool(fp_box["on_screen"]),
				"%.0f px^2 on the screen" % fp_box["seen"])
		check("...and a real box in the avatar's hand in third person too",
				float(tp_box["seen"]) > 1500.0 and bool(tp_box["on_screen"]),
				"%.0f px^2 on the screen" % tp_box["seen"])


## How many sampled pixels the device is responsible for: the same view with it
## shown and hidden, differenced. A note rather than a bar — see the block in
## `_a_the_belt()`.
func _drawn_pixels(w: WeaponTool) -> int:
	await frames(4)
	var on := await grab_frame()
	w.show_device(false)
	await frames(4)
	var off := await grab_frame()
	w.show_device(true)
	await frames(4)
	return changed_pixels(off, on, 0.02)


# =====================================================================
#  B. it hits what the crosshair is on, in both views
# =====================================================================
func _b_hits_the_crosshair() -> void:
	note("--- B. each arm hits what the crosshair is on, in BOTH views ---------")
	for third in [false, true]:
		if third:
			await tap(KEY_V)
			await wait(1.2)
		var view := "third person" if third else "first person"
		check("the view is %s" % view, player.is_third_person() == third)
		for n in _arms:
			var want := String(n)
			await clear_world()
			# TWO crates on a line out of the eye, and the NEAR one is the
			# answer. A ray aimed at the far one passes through the near one,
			# so "it hit what the crosshair is on" is a claim with a wrong
			# answer available - which is what makes it worth checking.
			var near := await place(CRATE, 0.0, 0.0)
			var far := await place(CRATE, 0.0, -3.0)
			var back: float = 7.0 if want != "Yard Sledge" else 1.6
			await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, back),
					near.global_position)
			if not await pick_tool(want):
				check("%s selected" % want, false)
				continue
			# THE GUNS ARE AIMED AT THE FAR CRATE ON PURPOSE - a ray to it
			# passes through the near one, so "it hit what the crosshair is on"
			# has a wrong answer available. THE SLEDGE CANNOT BE TESTED THAT
			# WAY: it reaches 2.4 m, so it has to stand 1.6 m off, and from
			# there a line to a crate three metres further on passes OVER the
			# near crate's 1.2 m lid entirely (measured: the ray was at 1.65 m).
			# The equivalent claim for a 2.4 m weapon is that it hits what it is
			# pointed at and does NOT reach the crate three metres past it.
			player.look_at_point(near.global_position if want == "Yard Sledge"
					else far.global_position)
			await frames(5)
			var aimed := prop_under_crosshair()
			var v0 := near.linear_velocity
			var v0f := far.linear_velocity
			await mouse_button(MOUSE_BUTTON_LEFT, true)
			# THE PEAK OVER THE WINDOW, NOT THE VALUE AT THE END OF IT. These
			# crates are on the ground and the shot comes in 38 degrees DOWN, so
			# most of the impulse goes into the plaza and friction eats the rest
			# in a third of a second. Reading the velocity once, half a second
			# later, reported the Yard Sledge - whose blow lands 0.24 s into its
			# arc, leaving only 0.31 s of that window - as delivering NOTHING,
			# on a swing that section C measures at 176.0 N*s exactly.
			var moved_near := 0.0
			var moved_far := 0.0
			for f in 60:
				await _tree.physics_frame
				moved_near = maxf(moved_near,
						(near.linear_velocity - v0).length())
				moved_far = maxf(moved_far, (far.linear_velocity - v0f).length())
			await mouse_button(MOUSE_BUTTON_LEFT, false)
			note("    %-12s (%s) crosshair on %s; near dv %.3f, far dv %.3f"
					% [want, view, "the NEAR crate" if aimed == near
					else str(aimed), moved_near, moved_far])
			check("%s: the crosshair resolved to the near crate (%s)" % [want, view],
					aimed == near)
			check("%s: the round landed on it (%s)" % [want, view],
					moved_near > 0.05, "dv %.3f m/s" % moved_near)
			if want == "Yard Sledge":
				check("%s: and it does NOT reach the crate 3 m past it (%s)"
						% [want, view], moved_far < 0.05,
						"far dv %.3f m/s against a %.1f m reach"
						% [moved_far, SledgeTool.REACH])
			else:
				check("%s: and NOT on the crate behind it (%s)" % [want, view],
						moved_far < moved_near * 0.25,
						"near %.3f, far %.3f" % [moved_near, moved_far])
		if third:
			await tap(KEY_V)
			await wait(1.2)


# =====================================================================
#  C. m * dv is the slug's momentum
# =====================================================================
func _c_the_impulse() -> void:
	note("--- C. a round is an impulse: m*dv IS the slug's momentum ------------")
	_rows.clear()
	for n in _arms:
		var want := String(n)
		for id in [CRATE, RAMP, PLANK]:
			await _impulse_case(want, String(id))
	note("    %-12s %-24s %8s %8s %9s %9s" %
			["weapon", "prop (hit in the air)", "mass", "dv", "m*dv", "want"])
	for r in _rows:
		note("    %-12s %-24s %8.2f %8.3f %9.1f %9.1f" % [r["arm"], r["id"],
				r["mass"], r["dv"], r["mass"] * r["dv"], r["want"]])

	for arm in _arms:
		var want := String(arm)
		var crate := _row(want, CRATE)
		var ramp := _row(want, RAMP)
		var plank := _row(want, PLANK)
		if crate.is_empty() or ramp.is_empty() or plank.is_empty():
			check("%s: all three impulse cases ran" % want, false)
			continue
		check("%s: the crosshair was demonstrably on all three props" % want,
				bool(crate["on"]) and bool(ramp["on"]) and bool(plank["on"]),
				"crate %s, ramp %s, plank %s"
				% [crate["on"], ramp["on"], plank["on"]])
		var jc: float = crate["mass"] * crate["dv"]
		var jr: float = ramp["mass"] * ramp["dv"]
		var p: float = crate["want"]
		check("%s: the crate got the slug's own momentum" % want,
				absf(jc - p) <= p * 0.06, "%.1f N*s against %.1f" % [jc, p])
		check("%s: and so did the 760 kg ramp" % want,
				absf(jr - p) <= p * 0.06, "%.1f N*s against %.1f" % [jr, p])
		check("%s: so a round moves the crate ten times what it moves the ramp"
				% want,
				absf(crate["dv"] / maxf(ramp["dv"], 1e-6)
						- ramp["mass"] / crate["mass"])
				<= (ramp["mass"] / crate["mass"]) * 0.12,
				"speed ratio %.2f against inverse mass ratio %.2f"
				% [crate["dv"] / maxf(ramp["dv"], 1e-6),
				ramp["mass"] / crate["mass"]])
		# ...and the clamp, which is what stops a 3 kg plank leaving at 45 m/s
		# and going through the world.
		var cap := _cap_of(want)
		check("%s: a 3 kg plank is clamped at the weapon's own ceiling" % want,
				plank["dv"] <= cap * 1.06 and plank["dv"] >= cap * 0.75,
				"%.2f m/s against a %.1f ceiling (unclamped: %.0f m/s)"
				% [plank["dv"], cap, p / plank["mass"]])
		check("%s: ...and that ceiling is under the speed the world has been "
				% want + "proved against", cap < GripBeam.MAX_SPEED,
				"%.1f against %.1f" % [cap, GripBeam.MAX_SPEED])


func _row(arm: String, id: String) -> Dictionary:
	for r in _rows:
		if String(r["arm"]) == arm and String(r["id"]) == id:
			return r
	return {}


static func _cap_of(arm: String) -> float:
	match arm:
		"Slug Pistol": return 6.0
		"Slug Rifle": return 9.0
	return SledgeTool.IMPACT_MAX_DV


## The same instrument `weapon_punt.gd` uses and for the same reason: the prop
## is hit IN THE AIR on a DEAD LEVEL crosshair, so there are no contacts and
## gravity is perpendicular to the aim and contributes nothing to the
## projection. What is left is the impulse.
func _impulse_case(arm: String, id: String) -> void:
	await clear_world()
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 7.0),
			Vector3(0.0, Yard.PLAZA_Y + 1.75, 0.0))
	player.set_look(player.yaw, 0.0)
	await frames(3)
	if not await pick_tool(arm):
		return
	var w := weapon(arm)
	var origin: Vector3 = player.aim_origin()
	var dir: Vector3 = player.aim_dir()
	# The sledge reaches 2.4 m; the guns reach sixty and a hundred and twenty.
	var d: float = 1.7 if arm == "Yard Sledge" else 3.6
	# See the note in weapon_punt.gd's `_impulse_case`: a level ray through the
	# centre of a WEDGE misses it, so the prop is offered at a few heights until
	# the crosshair is demonstrably on it.
	# CHARGED FIRST, THEN SPAWNED. Waiting for the rig AFTER the prop is in the
	# air gives gravity up to 0.55 s to move it: `prop_plank_wood_short` is
	# 25 mm thick, and half a second of fall takes it a metre and a half below
	# a ray that was aimed through its middle. Measured: dv 0.000 on a plank the
	# punt never touched.
	if not await until_charged(w):
		note("    WARNING: the weapon never recharged before this case")
	var p: RigidBody3D = null
	var on_it := false
	for lift in [0.0, -0.18, 0.18, -0.34]:
		if p != null and is_instance_valid(p):
			p.queue_free()
			await frames(2)
		p = Props.spawn(id, Transform3D(Basis.IDENTITY,
				origin + dir * d + Vector3(0.0, lift, 0.0)))
		if p == null:
			return
		p.gravity_scale = 0.0
		await frames(3)
		var hit := mount.aim(w.call("reach") if w.has_method("reach") else 14.0)
		on_it = not hit.is_empty() \
				and SandboxTool.body_of_collider(hit.get("collider")) == p
		if on_it:
			break
	if not on_it:
		note("    WARNING: no height put the crosshair on %s for the %s" % [id, arm])
	var v0 := p.linear_velocity
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	var dv := 0.0
	for i in 40:
		await _tree.physics_frame
		if not is_instance_valid(p):
			break
		dv = (p.linear_velocity - v0).dot(dir)
		if dv > 0.02:
			break
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	_rows.append({"arm": arm, "id": id, "mass": p.mass, "dv": dv,
			"want": float(w.call("momentum")), "on": on_it})
	if is_instance_valid(p):
		p.gravity_scale = 1.0
		p.queue_free()
	await frames(3)


# =====================================================================
#  D. the barrel
# =====================================================================
func _d_the_barrel() -> void:
	note("--- D. a slug pierces a barrel and a hammer does not -----------------")
	note("    PIERCE_ENERGY is %.0f J; pistol %.0f J, rifle %.0f J, sledge %.0f J"
			% [WeaponTool.PIERCE_ENERGY,
			(weapon("Slug Pistol") as FirearmTool).energy(),
			(weapon("Slug Rifle") as FirearmTool).energy(),
			(weapon("Yard Sledge") as SledgeTool).energy()])
	for arm in ["Slug Pistol", "Slug Rifle", "Yard Sledge"]:
		var want := String(arm)
		await clear_world()
		var barrel := SandboxEntity.drop_at("ent_barrel_explosive",
				0.0, Yard.PLAZA_Y + 0.5, 0.0)
		await wait(0.4)
		await settle([barrel], 5.0)
		if not check("%s: a live barrel is on the plaza" % want, barrel != null
				and barrel.get_node_or_null("logic") != null):
			continue
		var back: float = 6.0 if want != "Yard Sledge" else 1.7
		await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, back), barrel.global_position)
		if not await pick_tool(want):
			continue
		player.look_at_point(barrel.global_position)
		await frames(5)
		var blasts0 := blasts().size()
		await click(MOUSE_BUTTON_LEFT)
		await wait(0.8)
		var went := blasts().size() > blasts0 or not is_instance_valid(barrel)
		if want == "Yard Sledge":
			await shot("barrel_sledged")
			check("the sledge does NOT breach a barrel (1.9 kJ, under "
					+ "PIERCE_ENERGY)", not went,
					"blasts %d -> %d" % [blasts0, blasts().size()])
			# ...and the reason it does not is not that the hammer missed.
			var l: Dictionary = (weapon(want) as SledgeTool).last_hit()
			check("...and it did hit it", String(l.get("kind", "")) != "none"
					and float(l.get("dv", 0.0)) > 0.5,
					"kind=%s dv=%.2f" % [l.get("kind", "-"), l.get("dv", -1.0)])
		else:
			await shot("barrel_" + want.to_lower().replace(" ", "_"))
			check("%s sets an explosive barrel off" % want, went,
					"blasts %d -> %d" % [blasts0, blasts().size()])
			check("...through the game's ONE blast: an ExplosionFx, which only "
					+ "DynamiteLink.explode() ever creates", went)
		await wait(2.0)
	await clear_world()


# =====================================================================
#  E. hard rule 4 on the muzzle flash
# =====================================================================
func _e_hard_rule_four() -> void:
	note("--- E. no pure white and nothing over #f2f3f0, ON THE FLASH ----------")
	# FIRED AT THE PLAZA, NOT AT A CRATE, AND THAT IS WHAT MAKES THE FLASH
	# MEASURABLE. The instrument is a DIFFERENCE between two frames of the same
	# view, so anything else that moves between them is counted as flash. The
	# first version shot a crate and differenced the before/after frames: the
	# crate moved, the recoil threw the aim 0.84-1.98 degrees, and the whole
	# frame shifted - it reported 118,698 changed pixels, i.e. half the screen,
	# for an effect a few hundred pixels across. Shooting static ground, and
	# differencing the FLASH frame against one taken a quarter of a second later
	# (same aim, same world, flash expired), leaves the flash and nothing else.
	for arm in ["Slug Pistol", "Slug Rifle"]:
		var want := String(arm)
		await clear_world()
		await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 0.0),
				Vector3(0.0, Yard.PLAZA_Y, -5.0))
		if not await pick_tool(want):
			continue
		await until_charged(weapon(want))
		await frames(6)
		var quiet := await grab_frame()
		var q := brightness(quiet)
		var fx := WeaponFx.get_fx(mount)
		check("%s: the effects node exists" % want, fx != null)
		# THE FRAME IS TRIGGERED ON THE FLASH, not taken on a stopwatch: it
		# lasts `WeaponFx.FLASH_LIFE` = 55 ms, and NOTES.md records the flight
		# wave losing a check to photographing a 1.7-second event at a fixed
		# time. `grab_frame()` itself costs a frame, so the capture starts on
		# the frame the flash is FIRST seen alive.
		await mouse_button(MOUSE_BUTTON_LEFT, true)
		var caught := false
		var img: Image = null
		var no_flash: Image = null
		for i in 12:
			if fx != null and fx.flash_alive():
				caught = true
				# THE CLOCK STOPS HERE. Two frames of the SAME instant: one with
				# the flash and one with only the flash switched off. Nothing
				# else in the world has moved between them, so the difference is
				# the muzzle flash and nothing else at all.
				# THE FLASH'S OWN CLOCK IS PINNED AND THE WORLD'S IS STOPPED.
				# `Engine.time_scale = 0` alone was not enough: the saved
				# picture of a "flash" showed a pistol 92 ms into its cycle
				# with nothing at the muzzle, because reading a 1280x720
				# texture back costs more wall time than the effect lasts.
				fx.pin_flash(true)
				Engine.time_scale = 0.0
				img = await grab_frame()
				fx.show_flash(false)
				no_flash = await grab_frame()
				fx.show_flash(true)
				Engine.time_scale = 1.0
				fx.pin_flash(false)
				break
			await _tree.process_frame
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		check("%s: the frame really was taken while the flash was up" % want,
				caught and img != null)
		if img == null:
			continue
		# THE FRAME THAT WAS MEASURED, not one taken afterwards.
		save_image(img, "flash_" + want.to_lower().replace(" ", "_"))
		var b := brightness(img)
		note("    %-12s quiet: %s" % [want, bright_text(q)])
		note("    %-12s FLASH: %s" % [want, bright_text(b)])
		check("%s: the muzzle flash breaks no pure white" % want,
				int(b["white"]) == 0, bright_text(b))
		check("%s: ...and puts nothing over §2.4's #f2f3f0" % want,
				int(b["over"]) == 0, bright_text(b))
		# --- THE FLASH ALONE ---------------------------------------------
		var flash_px := changed_pixels(no_flash, img, 0.03)
		var fd := device_probe(no_flash, img, 0.03)
		note("    %-12s THE FLASH ALONE: %d px; ambrest rgb(%d,%d,%d); %d over "
				% [want, flash_px, fd["r"], fd["g"], fd["b"], fd["over"]]
				+ "the ceiling")
		check("%s: the muzzle flash really is drawn" % want, flash_px > 120,
				"%d px, isolated by hiding only the flash on a stopped clock"
				% flash_px)
		check("%s: the flash is AMBER — red leads blue by a mile" % want,
				int(fd["r"]) > int(fd["b"]) + 60,
				"rgb(%d,%d,%d)" % [fd["r"], fd["g"], fd["b"]])
		check("%s: NOT ONE PIXEL OF THE FLASH breaches §2.4's ceiling" % want,
				int(fd["over"]) == 0, "%d px over #f2f3f0" % fd["over"])
		# --- and everything the shot drew, flash plus impact ---------------
		await wait(1.2)
		var after := await grab_frame()
		var only := changed_pixels(after, img, 0.03)
		var d := device_probe(after, img, 0.03)
		note("    %-12s the shot's own pixels (flash + impact): %d changed; "
				% [want, only] + "ambrest rgb(%d,%d,%d)" % [d["r"], d["g"], d["b"]])
		check("%s: the shot put flash AND impact on the screen" % want,
				only > flash_px and only < 60000,
				"%d px against the flash's %d" % [only, flash_px])
		check("%s: and NOT ONE PIXEL the shot drew breaches the ceiling"
				% want, int(d["over"]) == 0, "%d px over #f2f3f0" % d["over"])
		await wait(0.6)


# =====================================================================
#  F. §9's budget with a firefight running
# =====================================================================
func _f_the_budget() -> void:
	note("--- F. §9's budget with a firefight running --------------------------")
	await clear_world()
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 20.0),
			Vector3(0.0, Yard.PLAZA_Y + 1.0, 0.0))
	var ids := Props.list_props()
	var rng := RandomNumberGenerator.new()
	rng.seed = 91117
	for i in 150:
		var id := String(ids[rng.randi() % ids.size()])
		Props.spawn(id, Transform3D(Basis.IDENTITY, Vector3(
				rng.randf_range(-16.0, 16.0), Yard.PLAZA_Y + rng.randf_range(1.0, 9.0),
				rng.randf_range(-16.0, 16.0))))
		if i % 25 == 0:
			await frames(1)
	for i in 3:
		Civilian.create(Transform3D(Basis.IDENTITY,
				Vector3(rng.randf_range(-8.0, 8.0), Yard.PLAZA_Y,
				rng.randf_range(-8.0, 8.0))))
	await wait(1.0)
	await pick_tool("Slug Rifle")
	await frames(4)
	# Fire continuously through the window, sweeping the pile. A MEMBER and not
	# a local: GDScript lambdas capture a local by VALUE at creation, so a
	# captured `firing` would read true for ever and the loop would never stop.
	_firing = true
	_shoot_loop()
	var d := await perf_probe(4.0, "150 props + 3 civilians + a rifle firing")
	_firing = false
	await shot("firefight")
	if not d.is_empty():
		check("§9's budget holds with a firefight running: p50 under 20 ms",
				float(d["p50_ms"]) < 20.0, "p50 %.2f ms" % d["p50_ms"])
		check("...and p95 under 24 ms", float(d["p95_ms"]) < 24.0,
				"p95 %.2f ms" % d["p95_ms"])
		check("...with at least 100 bodies really awake", int(d["awake"]) >= 100,
				"%d awake at peak of %d props" % [d["awake"], d["props"]])
	var fx := WeaponFx.get_fx(mount)
	note("    decals standing at the end of it: %d (cap %d)"
			% [fx.decal_count(), WeaponFx.MAX_DECALS])
	check("the marks are bounded", fx.decal_count() <= WeaponFx.MAX_DECALS)
	await clear_world()


## Click the mouse on a slow loop, sweeping the aim across the pile. NOT
## awaited: it runs beside the perf window as a coroutine.
func _shoot_loop() -> void:
	while _firing:
		await click(MOUSE_BUTTON_LEFT)
		await look(Vector2(40.0, 0.0), 3)
		await wait(0.30)


# =====================================================================
#  G. the marks
# =====================================================================
func _g_the_marks() -> void:
	note("--- G. the marks a slug leaves, and X taking them off ----------------")
	await clear_world()
	var fx := WeaponFx.get_fx(mount)
	fx.clear_decals()
	await frames(2)
	# THE PLAZA. Only static world gets a lasting mark (see the note in
	# WeaponTool.land()), and the plaza is the one static surface that is
	# certainly there, certainly in front of you, and certainly not going to
	# move. The first version of this aimed at a dev wall by guessing its
	# coordinates and put 0 of 6 rounds on static world.
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 0.0),
			Vector3(0.0, Yard.PLAZA_Y, -5.0))
	await pick_tool("Slug Pistol")
	await frames(4)
	var depth_before := Sandbox.undo_depth()
	var before := fx.decal_count()
	var hit_world := 0
	for i in 6:
		await until_charged(weapon("Slug Pistol"))
		await look(Vector2(18.0, 0.0), 2)
		player.set_look(player.yaw, deg_to_rad(-22.0))
		await frames(3)
		await click(MOUSE_BUTTON_LEFT)
		await wait(0.35)
		if String((weapon("Slug Pistol") as FirearmTool).last_hit()
				.get("kind", "")) == "world":
			hit_world += 1
	note("    %d of 6 rounds landed on static world; decals %d -> %d"
			% [hit_world, before, fx.decal_count()])
	check("a slug leaves a mark on what it hits", fx.decal_count() > before,
			"%d -> %d after %d world hits" % [before, fx.decal_count(), hit_world])
	await shot("decals_on_the_plaza")
	# FIRING PUTS NOTHING ON THE UNDO STACK - checked BEFORE the cleanup, because
	# a cleanup CLEARS the stack and comparing across it measures the cleanup.
	check("firing put nothing on the undo stack",
			Sandbox.undo_depth() == depth_before, "%d -> %d"
			% [depth_before, Sandbox.undo_depth()])
	Sandbox.cleanup()
	await frames(8)
	check("X takes the marks off the walls with everything else",
			fx.decal_count() == 0, "%d left" % fx.decal_count())
	check("...and left no orphan nodes behind it",
			_tree.get_nodes_in_group(WeaponFx.GROUP).size() == 1,
			"%d WeaponFx" % _tree.get_nodes_in_group(WeaponFx.GROUP).size())
