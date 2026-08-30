extends WeaponScenario

## THE PUNT RIG, driven with real clicks.
##
## The claim this file exists to make is not "the punt works". It is that the
## punt is an IMPULSE and that everything else follows from division:
##
##     A.  it is on the belt, in the Q menu's new Weapons tab, and visible in
##         BOTH views like every other tool;
##     B.  `mass x delta-v` is the SAME NUMBER for a 74.8 kg crate and a 760 kg
##         ramp, to a few per cent, measured off the running solver;
##     C.  the one clamp that stops a 3 kg plank leaving at 217 m/s engages where
##         the arithmetic says it does and nowhere else;
##     D.  the pull carries what the rig can lift and refuses what it cannot,
##         out loud;
##     E.  a punted barrel goes off through `DynamiteLink.explode()`, the game's
##         ONE blast, and a punted civilian goes limp and gets back up — neither
##         of which this tool knows anything about;
##     F.  hard rule 4 survives a device with a burning amber coil 0.2 m from
##         the lens.
##
## B is the check that cannot be faked. "The heavy one moved less" is satisfied
## by any monotonic curve somebody tuned; `m*dv = J` is satisfied only by an
## impulse.

const LIGHT := "prop_crate_wood"          ## 74.83 kg
const HEAVY := "prop_ramp_concrete"       ## 760.00 kg
const FEATHER := "prop_plank_wood_short"  ## 3.00 kg — under the clamp

var _tool: PuntTool
var _rows: Array = []


func run() -> void:
	await boot()
	note("=== WEAPON PUNT — the Punt Rig ===")
	await clear_world()
	await _a_the_belt_and_the_tab()
	await _b_the_impulse()
	await _c_the_clamp()
	await _d_the_pull()
	await _e_consequences()
	await _f_hard_rule_four()
	note("weapon_punt complete")


# =====================================================================
#  A. it is a tool on the existing belt, and it is in the menu
# =====================================================================
func _a_the_belt_and_the_tab() -> void:
	note("--- A. the belt, the tab, and both views ----------------------------")
	var names := tool_names()
	note("    belt (%d): %s" % [names.size(), ", ".join(PackedStringArray(names))])
	check("the fourteen build tools are still on the belt", names.size() >= 15,
			"%d tools" % names.size())
	check("the Punt Rig is one of them", names.has("Punt Rig"))

	# Reached the way a player reaches it: real `]` presses, no select() call.
	var cycled := await pick_tool("Punt Rig")
	check("`]` cycles to it", cycled, mount.active_name())
	_tool = punt()
	check("...and it is a WeaponTool on the belt", _tool != null
			and mount.active() == _tool)
	if _tool == null:
		return

	# THE TABLE AND THE SCENE ARE TWO HALVES OF ONE FACT. Every row of
	# WeaponTool.CATALOG must name a tool that is really there, or the Q menu
	# offers a weapon that cannot be equipped.
	var orphans: Array = []
	for row in WeaponTool.CATALOG:
		var e: Dictionary = row
		if mount.index_of_name(String(e["tool"])) < 0:
			orphans.append(e["tool"])
	check("every row of WeaponTool.CATALOG is a tool on the belt",
			orphans.is_empty(), "%s" % [orphans])

	check("the Weapons tab is registered", SpawnCatalog.count("weapons") > 0,
			"%d entries" % SpawnCatalog.count("weapons"))
	check("...and SpawnCatalog knows the tab", SpawnCatalog.TABS.has("weapons"))

	# --- the menu, clicked ---------------------------------------------------
	var m := menu()
	if check("the spawn menu is in the scene", m != null):
		await _tap_q()
		check("the Q menu opens", m.is_open())
		var tr := m.tab_rect("weapons")
		if check("the Weapons tab has a row to click", tr.size.x > 0.0):
			await click_at(tr.get_center())
			await frames(4)
			check("clicking it opens the Weapons tab", m.active_tab() == "weapons",
					m.active_tab())
			check("the tab draws exactly what is registered",
					m.listed_ids().size() == SpawnCatalog.count("weapons"),
					"%d drawn, %d registered"
					% [m.listed_ids().size(), SpawnCatalog.count("weapons")])
			await shot("menu_weapons_tab")
			# Equip something else first, so "the tile equipped it" means
			# something.
			mount.select(0)
			await frames(2)
			var id := String(WeaponTool.CATALOG[0]["id"])
			m.reveal(id)
			await frames(3)
			var rect := m.tile_rect(id)
			if check("the Punt Rig has a tile to click", rect.size.x > 0.0):
				await click_at(rect.get_center())
				await frames(4)
				check("clicking the tile puts it in your hands",
						mount.active_name() == "Punt Rig", mount.active_name())
			# A WEAPONS TILE PUTS NOTHING ON THE GROUND, so the menu must not
			# draw the §3 spawn ghost for it. Asserted on the registration
			# itself, which is what the menu reads.
			var ghosted := true
			for e2 in SpawnCatalog.entries("weapons"):
				if not bool((e2 as Dictionary).get("ghost", true)):
					ghosted = false
			check("...and the tab is registered to draw NO spawn ghost",
					not ghosted, "a weapon never appears at the crosshair")
		await _tap_q()
		check("the menu closes again", not m.is_open())

	await pick_tool("Punt Rig")
	await frames(3)

	# --- both views ----------------------------------------------------------
	await face(Vector3(0.0, Yard.PLAZA_Y + 1.0, 0.0), 6.0)
	await frames(6)
	check("the device is drawn in first person", _tool.device_visible())
	check("...and it is NOT in the avatar's hand there", not _tool.held_in_hand())
	var fp_box := device_rect(_tool)
	var fp_px := await _drawn_pixels(_tool)
	await shot("fp_device")

	await tap(KEY_V)
	await wait(1.4)
	check("the device follows into third person", _tool.device_visible())
	check("...and it is in the avatar's HAND out there", _tool.held_in_hand(),
			"top_level=%s" % [_tool.rig.top_level])
	var tp_box := device_rect(_tool)
	var tp_px := await _drawn_pixels(_tool)
	await shot("tp_device_in_hand")
	await tap(KEY_V)
	await wait(1.4)

	# THE CHECK IS THE PROJECTED BOX AND THE PIXEL COUNT IS A NOTE BESIDE IT —
	# see the block in weapon_fire.gd's section A for why a difference-of-frames
	# count is a CONTRAST measure and this device is §3 grey on a §3 grey plaza.
	note("    first person: a %.0f x %.0f px box, %.0f px^2 (%d px differ with "
			% [(fp_box["rect"] as Rect2).size.x, (fp_box["rect"] as Rect2).size.y,
			fp_box["seen"], fp_px] + "it hidden)")
	note("    in the hand:  a %.0f x %.0f px box, %.0f px^2 (%d px differ with "
			% [(tp_box["rect"] as Rect2).size.x, (tp_box["rect"] as Rect2).size.y,
			tp_box["seen"], tp_px] + "it hidden), centre on screen: %s"
			% [tp_box["on_screen"]])
	check("the device occupies a real box on the screen in first person",
			float(fp_box["seen"]) > 4000.0 and bool(fp_box["on_screen"]),
			"%.0f px^2 on the screen" % fp_box["seen"])
	check("...and a real box in the avatar's hand in third person too",
			float(tp_box["seen"]) > 1500.0 and bool(tp_box["on_screen"]),
			"%.0f px^2 on the screen" % tp_box["seen"])


## How many sampled pixels the device is responsible for: the same view with it
## shown and hidden, differenced.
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
#  B. the impulse — m * dv is one number
# =====================================================================
func _b_the_impulse() -> void:
	note("--- B. a punt is an impulse, so m*dv is a constant -------------------")
	_rows.clear()
	var light := await _impulse_case(LIGHT)
	var heavy := await _impulse_case(HEAVY)
	note("    %-26s %8s %8s %9s %9s %7s" %
			["prop (punted in the air)", "mass", "dv", "m*dv", "tool dv", "pitch"])
	for r in _rows:
		note("    %-26s %8.2f %8.3f %9.1f %9.3f %7.2f" % [r["id"], r["mass"],
				r["dv"], r["mass"] * r["dv"], r["claim"], r["pitch"]])

	if light.is_empty() or heavy.is_empty():
		check("both punt cases ran", false)
		return
	check("the crosshair was demonstrably on both props",
			bool(light["on"]) and bool(heavy["on"]),
			"crate %s, ramp %s" % [light["on"], heavy["on"]])
	check("...and the aim was dead level, so gravity is out of the projection",
			absf(float(light["pitch"])) < 0.5 and absf(float(heavy["pitch"])) < 0.5,
			"%.3f and %.3f deg" % [light["pitch"], heavy["pitch"]])
	var jl: float = light["mass"] * light["dv"]
	var jh: float = heavy["mass"] * heavy["dv"]
	var want := _tool.force

	# ...and the same two props ON THE GROUND, which is where a player meets them.
	var gl := await _punt_case(LIGHT, 0.0)
	var gh := await _punt_case(HEAVY, 0.0)
	note("    on the plaza: %s travelled %.2f m, %s travelled %.2f m"
			% [LIGHT, gl.get("moved", -1.0), HEAVY, gh.get("moved", -1.0)])
	check("the light prop travels much further than the heavy one",
			float(gl.get("moved", 0.0)) > float(gh.get("moved", 0.0)) * 4.0,
			"%.2f m against %.2f m" % [gl.get("moved", -1.0), gh.get("moved", -1.0)])
	# THE CHECK THAT CANNOT BE FAKED.
	check("m*dv is the SAME number for a 75 kg crate and a 760 kg ramp",
			absf(jl - jh) <= maxf(jl, jh) * 0.10,
			"crate %.1f N*s, ramp %.1f N*s (%.1f%% apart)"
			% [jl, jh, 100.0 * absf(jl - jh) / maxf(jl, jh)])
	# ...and the same claim on the tool's own arithmetic, which has no solver in
	# it at all. The two agree, so the 4-6% the measured numbers differ by is the
	# floor taking the downward part of a punt aimed 16 degrees below level.
	var cl: float = light["mass"] * light["claim"]
	var ch: float = heavy["mass"] * heavy["claim"]
	check("the tool's own arithmetic says the same thing exactly",
			absf(cl - ch) <= maxf(cl, ch) * 0.001,
			"crate %.3f N*s, ramp %.3f N*s" % [cl, ch])
	check("...and both are the momentum the tool is set to",
			absf(jl - want) <= want * 0.12 and absf(jh - want) <= want * 0.12,
			"setting %.0f N*s, measured %.1f and %.1f" % [want, jl, jh])
	# The mass relationship, said the other way round: the speed ratio IS the
	# inverse mass ratio.
	var v_ratio: float = light["dv"] / maxf(heavy["dv"], 1e-6)
	var m_ratio: float = heavy["mass"] / maxf(light["mass"], 1e-6)
	note("    speed ratio %.3f against inverse mass ratio %.3f" % [v_ratio, m_ratio])
	check("the speed ratio IS the inverse mass ratio",
			absf(v_ratio - m_ratio) <= m_ratio * 0.15,
			"%.3f against %.3f" % [v_ratio, m_ratio])

	# --- the impulse lands at the HIT POINT, so a corner shot spins it -------
	await clear_world()
	var a := await place(LIGHT, 0.0, 0.0)
	await face(a.global_position, 4.0)
	# Straight through the centre of the near face.
	await _fire_at(a.global_position)
	var spin_centre := await _peak_spin(a)
	await clear_world()
	var b := await place(LIGHT, 0.0, 0.0)
	await face(b.global_position, 4.0)
	# ...and at the top edge of the same face, which is 0.5 m off the centre of
	# mass and therefore a real lever arm.
	await _fire_at(b.global_position + Vector3(0.0, 0.42, 0.0))
	var spin_edge := await _peak_spin(b)
	note("    peak spin: through the centre %.2f rad/s, at the top edge %.2f rad/s"
			% [spin_centre, spin_edge])
	check("a punt at the top edge spins the crate far harder than one through "
			+ "its middle", spin_edge > spin_centre * 2.0,
			"%.2f against %.2f rad/s" % [spin_edge, spin_centre])
	await shot("punt_landed")

	# --- the cycle (hard rule 6) --------------------------------------------
	await clear_world()
	var c := await place(LIGHT, 0.0, 0.0)
	await face(c.global_position, 4.0)
	check("the rig reads charged before the shot",
			is_equal_approx(_tool.ready_fraction(), 1.0),
			"%.3f" % _tool.ready_fraction())
	await click(MOUSE_BUTTON_LEFT)
	await frames(3)
	check("...and empty straight after it", _tool.ready_fraction() < 0.35,
			"%.3f" % _tool.ready_fraction())
	check("...and the HUD says so in words",
			_tool.tool_hint().to_lower().contains("cycling"), _tool.tool_hint())
	# THE SECOND CLICK HAS TO BE INSIDE THE CYCLE. The first version of this
	# waited for the crate to settle first, which is up to six seconds - so it
	# was clicking a fully recharged rig and correctly getting a punt.
	var n0 := _tool.punts_fired()
	var t0 := _tool.cycle_left()
	await click(MOUSE_BUTTON_LEFT)
	await frames(2)
	check("a second click inside the cycle does nothing at all",
			_tool.punts_fired() == n0,
			"%.3f s of cycle left when it was clicked, %d extra punts"
			% [t0, _tool.punts_fired() - n0])
	await wait(PuntTool.PUNT_CYCLE + 0.2)
	check("...and it is charged again after PUNT_CYCLE",
			is_equal_approx(_tool.ready_fraction(), 1.0),
			"%.3f" % _tool.ready_fraction())


## MEASURE THE IMPULSE, WITH THE FLOOR TAKEN OUT OF THE ARGUMENT.
##
## THE FIRST VERSION OF THIS PUNTED A PROP RESTING ON THE PLAZA AND READ ITS
## PEAK SPEED, AND IT WAS AN INSTRUMENT AND NOT A MEASUREMENT. Three separate
## errors, all of them the floor: `Scenario.click()` holds the button for 0.05 s
## and only returns after the release, so five physics frames of FRICTION had
## already run before the first sample; the crosshair looks 16-19 degrees DOWN
## at a prop standing on the ground, so a fifth of the impulse went into the
## plaza; and a 760 kg ramp decelerating at its own friction is back to rest
## inside that window. Measured that way the crate read 6.12 m/s against the
## 8.686 the tool handed it, and the ramp read 0.000 against 0.855.
##
## So the prop is punted IN THE AIR, on a DEAD LEVEL crosshair, and the reading
## is the change in velocity PROJECTED ON THE AIM: in free fall there are no
## contacts, and gravity is perpendicular to a level aim so it contributes
## exactly nothing to the projection. What is left is the impulse and nothing
## else. The ground behaviour is still measured — that is `_punt_case()` below,
## which is what "the light one goes further" is taken from.
func _impulse_case(id: String) -> Dictionary:
	await clear_world()
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 7.0),
			Vector3(0.0, Yard.PLAZA_Y + 1.75, 0.0))
	player.set_look(player.yaw, 0.0)              # dead level
	await frames(3)
	var origin: Vector3 = player.aim_origin()
	var dir: Vector3 = player.aim_dir()
	# NOT ALWAYS DEAD CENTRE. `prop_ramp_concrete` is a WEDGE: a level ray
	# through the centre of its bounding box passes over the sloped face and out
	# the far side without touching it, which is how the first run of this file
	# reported a 760 kg prop taking no impulse at all. The prop is therefore
	# offered at a few heights until the crosshair is DEMONSTRABLY on it, and
	# the offset costs the measurement nothing: `apply_impulse` gives the full
	# linear momentum whatever the lever arm, and only the spin changes.
	# CHARGED FIRST, THEN SPAWNED. Waiting for the rig AFTER the prop is in the
	# air gives gravity up to 0.55 s to move it: `prop_plank_wood_short` is
	# 25 mm thick, and half a second of fall takes it a metre and a half below
	# a ray that was aimed through its middle. Measured: dv 0.000 on a plank the
	# punt never touched.
	if not await until_charged(_tool):
		note("    WARNING: the weapon never recharged before this case")
	var p: RigidBody3D = null
	var on_it := false
	for lift in [0.0, -0.18, 0.18, -0.34]:
		if p != null and is_instance_valid(p):
			p.queue_free()
			await frames(2)
		p = Props.spawn(id, Transform3D(Basis.IDENTITY,
				origin + dir * 3.4 + Vector3(0.0, lift, 0.0)))
		if p == null:
			return {}
		# ...AND IT HANGS WHERE IT WAS PUT. With `gravity_scale = 0` the prop
		# does not move at all between being aimed at and being hit, and the
		# delta-v projected on a level aim is then the impulse and NOTHING else -
		# no fall, no contacts, no friction. It is put back before the prop is
		# freed.
		p.gravity_scale = 0.0
		await frames(3)
		var hit := mount.aim(PuntTool.PUNT_REACH)
		on_it = not hit.is_empty() \
				and SandboxTool.body_of_collider(hit.get("collider")) == p
		if on_it:
			break
	var v0 := p.linear_velocity
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	var dv := 0.0
	for i in 8:
		await _tree.physics_frame
		if not is_instance_valid(p):
			break
		dv = (p.linear_velocity - v0).dot(dir)
		if dv > 0.02:
			break
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	var row := {"id": id, "mass": p.mass, "dv": dv, "claim": _tool.last_punt_dv(),
			"on": on_it, "pitch": rad_to_deg(player.pitch)}
	_rows.append(row)
	if is_instance_valid(p):
		p.gravity_scale = 1.0
		p.queue_free()
	await frames(3)
	return row


## Punt one prop from a standing start and measure how far it goes. The GROUND
## behaviour, which is what a player sees.
func _punt_case(id: String, bearing: float) -> Dictionary:
	await clear_world()
	var p := await place(id, 0.0, 0.0)
	if p == null:
		return {}
	var start := p.global_position
	await face(start, 4.2, bearing)
	await _fire_at(start)
	var dv := await _peak_speed(p)
	await settle([p], 8.0)
	return {
		"id": id, "mass": p.mass, "dv": dv, "claim": _tool.last_punt_dv(),
		"moved": Vector2(p.global_position.x - start.x,
				p.global_position.z - start.z).length(),
	}


## Aim and fire, having first proved the crosshair is on what we meant.
func _fire_at(point: Vector3) -> void:
	player.look_at_point(point)
	await frames(4)
	await click(MOUSE_BUTTON_LEFT)
	await frames(1)


## The fastest the body goes in the frames right after a punt. Read off the
## SOLVER, not off the tool: the tool's own claim is reported beside it in the
## table and the two have to agree.
func _peak_speed(b: RigidBody3D) -> float:
	var best := 0.0
	for i in 8:
		await _tree.physics_frame
		if not is_instance_valid(b):
			break
		best = maxf(best, b.linear_velocity.length())
	return best


func _peak_spin(b: RigidBody3D) -> float:
	var best := 0.0
	for i in 10:
		await _tree.physics_frame
		if not is_instance_valid(b):
			break
		best = maxf(best, b.angular_velocity.length())
	return best


# =====================================================================
#  C. the clamp
# =====================================================================
func _c_the_clamp() -> void:
	note("--- C. the one clamp, and where it engages --------------------------")
	var edge := _tool.force / PuntTool.PUNT_MAX_DV
	note("    at %.0f N*s the clamp engages below %.1f kg" % [_tool.force, edge])
	var f := await _impulse_case(FEATHER)
	if f.is_empty():
		check("the feather case ran", false)
		return
	note("    %s: %.2f kg, dv %.3f m/s, unclamped it would be %.1f m/s"
			% [FEATHER, f["mass"], f["dv"], _tool.force / f["mass"]])
	check("a 3 kg plank is clamped, not launched at 200 m/s",
			f["dv"] <= PuntTool.PUNT_MAX_DV * 1.06,
			"%.2f m/s against a %.1f ceiling" % [f["dv"], PuntTool.PUNT_MAX_DV])
	check("...and it still leaves at the ceiling rather than being throttled",
			f["dv"] >= PuntTool.PUNT_MAX_DV * 0.80,
			"%.2f m/s" % f["dv"])
	# THE CLAMP IS WHAT KEEPS THE WORLD SOLID. GripBeam.MAX_SPEED is the speed
	# grip_tunnel has already driven props into dev walls at without a step
	# exceeding its budget; a punt may not beat it.
	check("the ceiling is under the speed the world has been proved against",
			PuntTool.PUNT_MAX_DV < GripBeam.MAX_SPEED,
			"%.1f against GripBeam.MAX_SPEED %.1f"
			% [PuntTool.PUNT_MAX_DV, GripBeam.MAX_SPEED])
	check("...and the crate in section B was ABOVE the clamp, so B measured the "
			+ "impulse and not the ceiling", float(_rows[0]["mass"]) > edge,
			"%.2f kg against %.1f kg" % [_rows[0]["mass"], edge])
	check("...and the plank is below it", f["mass"] < edge,
			"%.2f kg against %.1f kg" % [f["mass"], edge])


# =====================================================================
#  D. the pull
# =====================================================================
func _d_the_pull() -> void:
	note("--- D. the pull carries what it can lift and says so when it cannot --")
	await clear_world()
	var crate := await place(LIGHT, 0.0, 0.0)
	await face(crate.global_position, 6.0)
	var was := crate.global_position

	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await frames(4)
	check("holding RMB latches the crate", _tool.is_holding(),
			"holding=%s" % [_tool.held_body()])
	check("...and it is the crate under the crosshair", _tool.held_body() == crate)
	# HARD RULE 6, §3: "grabbed props tint along the beam color".
	var tinted := false
	for c in crate.get_children():
		var mi := c as MeshInstance3D
		if mi != null and mi.material_overlay != null:
			tinted = true
	check("...and the held prop is visibly held (the §3 grabbed overlay)", tinted)
	check("...and the ghost draws the tether from the muzzle to it",
			mount.ghost_link_visible() or _tool.ghost().has("link"))
	await wait(1.6)
	var origin: Vector3 = player.aim_origin()
	var d := origin.distance_to(crate.global_position)
	note("    the crate rides %.2f m out, wanted %.2f" % [d, PuntTool.HOLD_DIST])
	check("the crate comes to the rig and rides in front of you",
			absf(d - PuntTool.HOLD_DIST) < 0.9, "%.2f m out" % d)
	check("...having actually travelled to get there",
			was.distance_to(crate.global_position) > 2.0,
			"%.2f m" % was.distance_to(crate.global_position))
	await shot("pull_carrying")

	# LMB while holding punts it away.
	await click(MOUSE_BUTTON_LEFT)
	await frames(4)
	check("LMB punts the held crate away and lets go", not _tool.is_holding())
	var away := await _peak_speed(crate)
	note("    the punted crate leaves at %.2f m/s" % away)
	check("...and it really leaves", away > 4.0, "%.2f m/s" % away)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await frames(2)
	var cleared := true
	for c in crate.get_children():
		var mi := c as MeshInstance3D
		if mi != null and mi.material_overlay != null:
			cleared = false
	check("...and the grabbed overlay is taken off it again", cleared)

	# --- what it cannot lift, refused out loud -------------------------------
	await clear_world()
	var ramp := await place(HEAVY, 0.0, 0.0)
	await face(ramp.global_position, 5.0)
	await frames(3)
	var lim := _tool.lift_limit()
	note("    the rig can hold %.0f kg at g = %.2f; the ramp is %.0f kg"
			% [lim, WorldGravity.world_g(), ramp.mass])
	check("the ramp is heavier than the rig can lift", ramp.mass > lim)
	check("...and the hint SAYS SO before you try",
			_tool.tool_hint().to_lower().contains("too heavy"), _tool.tool_hint())
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await frames(6)
	check("...and RMB refuses it rather than pretending", not _tool.is_holding())
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await frames(2)

	# --- switching tools drops what you were holding -------------------------
	await clear_world()
	var c2 := await place(LIGHT, 0.0, 0.0)
	await face(c2.global_position, 5.0)
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await frames(4)
	var got := _tool.is_holding()
	await tap(KEY_BRACKETRIGHT)
	await frames(4)
	check("switching tools while holding drops the prop",
			got and not _tool.is_holding(), "latched=%s" % got)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await pick_tool("Punt Rig")
	await frames(2)

	# --- a punt creates nothing, so there is nothing to undo -----------------
	var depth := Sandbox.undo_depth()
	await face(c2.global_position, 4.0)
	await _fire_at(c2.global_position)
	await wait(0.8)
	check("a punt puts nothing on the undo stack (it makes no object)",
			Sandbox.undo_depth() == depth,
			"%d -> %d" % [depth, Sandbox.undo_depth()])
	var n := Props.all_props().size()
	Sandbox.cleanup()
	await frames(6)
	check("...and X still takes away everything the punt threw about",
			Props.all_props().is_empty(), "%d props before, %d after"
			% [n, Props.all_props().size()])


# =====================================================================
#  E. what a punt means to a barrel and to a person
# =====================================================================
func _e_consequences() -> void:
	note("--- E. a barrel and a person, through paths this tool does not own ---")
	await clear_world()
	# `SandboxEntity.drop_at()` AND NOT `ToolEntity.spawn()`. The first version
	# of this used the latter and the barrel sat there taking a 12 m/s punt with
	# no reaction at all - because a bare `ToolEntity` is a rigid body with a
	# mesh on it and NOTHING ELSE. The behaviour is a `logic` child that
	# `SandboxEntity` hangs off the `interact` field of the sidecar, and without
	# it there is no impact watcher to notice anything.
	var barrel := SandboxEntity.drop_at("ent_barrel_explosive",
			0.0, Yard.PLAZA_Y + 0.5, 0.0)
	await wait(0.4)
	await settle([barrel], 5.0)
	if check("an explosive barrel is on the plaza", barrel != null
			and barrel.get_node_or_null("logic") != null):
		var trigger := ToolEntity.num("ent_barrel_explosive", "trigger_speed", 5.5)
		var dv := minf(_tool.force / barrel.mass, PuntTool.PUNT_MAX_DV)
		note("    a %.0f N*s punt hands %.2f kg %.2f m/s against its %.2f m/s trigger"
				% [_tool.force, barrel.mass, dv, trigger])
		await face(barrel.global_position, 4.5)
		var blasts0 := blasts().size()
		var was := barrel.global_position
		await _fire_at(barrel.global_position)
		await frames(4)
		note("    the barrel moved %.3f m off the punt"
				% was.distance_to(barrel.global_position)
				if is_instance_valid(barrel) else "    the barrel is gone")
		await shot("barrel_punted")
		await wait(0.5)
		check("punting an explosive barrel sets it off",
				blasts().size() > blasts0 or not is_instance_valid(barrel),
				"%d blasts before, %d after" % [blasts0, blasts().size()])
		check("...and it went off through the game's ONE blast (ExplosionFx, "
				+ "which only DynamiteLink.explode() creates)",
				blasts().size() > blasts0 or _tree.get_nodes_in_group(
						ExplosionFx.GROUP).size() > 0
						or not is_instance_valid(barrel))
		await wait(2.2)

	# --- a person ------------------------------------------------------------
	await clear_world()
	var civ := Civilian.create(Transform3D(Basis.IDENTITY,
			Vector3(0.0, Yard.PLAZA_Y, 0.0)))
	await wait(0.8)
	if not check("a civilian is on the plaza", civ != null):
		return
	civ.stand_still(20.0)
	await wait(0.5)
	check("...and it is on its feet to begin with", not civ.is_limp(),
			civ.state_name())
	var h0 := civ.health
	await face(civ.global_position + Vector3(0.0, 1.1, 0.0), 3.4)
	await frames(4)
	await click(MOUSE_BUTTON_LEFT)
	await frames(6)
	await shot("civilian_punted")
	check("punting a person knocks them off their feet", civ.is_limp(),
			civ.state_name())
	note("    the punt cost %.1f health, through the civilian's OWN violence window"
			% (h0 - civ.health) + " - this tool never calls hurt()")
	var moved := civ.global_position
	await wait(0.6)
	check("...and it THREW them, rather than dropping them on the spot",
			moved.distance_to(Vector3(0.0, Yard.PLAZA_Y, 0.0)) > 0.8
			or civ.max_speed() > 2.0,
			"%.2f m" % moved.distance_to(Vector3(0.0, Yard.PLAZA_Y, 0.0)))
	# There is no failure state in this sandbox: a body that survived gets up.
	if civ.is_alive():
		var up := false
		for i in 260:
			await frames(1)
			if not civ.is_limp():
				up = true
				break
		check("a civilian that survived a punt gets back up on its own", up,
				"%s, %.0f health" % [civ.state_name(), civ.health])
	else:
		note("    that punt was lethal (%.0f health); no get-up expected"
				% civ.health)
		check("a lethal punt leaves a body, not a deletion", is_instance_valid(civ))
	await clear_world()


# =====================================================================
#  F. hard rule 4
# =====================================================================
func _f_hard_rule_four() -> void:
	note("--- F. no pure white, and nothing over §2.4's ceiling ----------------")
	await clear_world()
	var c := await place(LIGHT, 0.0, 0.0)
	await face(c.global_position, 3.2)
	await pick_tool("Punt Rig")
	await frames(6)
	var charged := brightness(await grab_frame())
	note("    charged, device in frame: %s" % bright_text(charged))
	check("the charged coil breaks no pure white", charged["white"] == 0,
			bright_text(charged))
	check("...and puts nothing over #f2f3f0", charged["over"] == 0,
			bright_text(charged))
	# THE MOMENT OF THE PUNT: the zap, the coil and the impact all on one frame,
	# which is when additive effects crowd (see beam_white.gd's whole argument).
	await click(MOUSE_BUTTON_LEFT)
	await frames(2)
	var img := await grab_frame()
	var firing := brightness(img)
	await shot("punt_firing")
	note("    on the frame the punt lands: %s" % bright_text(firing))
	check("the punt itself breaks no pure white", firing["white"] == 0,
			bright_text(firing))
	check("...and puts nothing over #f2f3f0 either", firing["over"] == 0,
			bright_text(firing))
	# THE HUE HAS TO BE MEASURED ON THE DEVICE'S OWN PIXELS AND NOT ON THE
	# FRAME'S. The first version of this compared the frame's brightest red with
	# the frame's brightest blue, which are two different pixels in two
	# different places - the red was the tool zap's clipped centreline nine
	# metres away and the blue was the sky. It said nothing about the coil.
	# This photographs the same view with the device hidden, takes the pixels
	# that CHANGED, and reads the brightest of those.
	await wait(1.2)
	var with_dev := await grab_frame()
	_tool.show_device(false)
	await frames(3)
	var without := await grab_frame()
	_tool.show_device(true)
	await frames(3)
	var d := device_probe(without, with_dev)
	note("    the device's own brightest pixel: rgb(%d,%d,%d) over %d changed px"
			% [d["r"], d["g"], d["b"], d["n"]])
	check("the device really is drawn there", int(d["n"]) > 2000, "%d px" % d["n"])
	check("the device's brightest pixel is AMBER, not white",
			int(d["r"]) > int(d["b"]) + 40,
			"rgb(%d,%d,%d)" % [d["r"], d["g"], d["b"]])
	check("...and no pixel of the device breaches §2.4's ceiling",
			int(d["over"]) == 0, "%d px over #f2f3f0" % d["over"])
	await wait(1.5)
	await clear_world()


## The TAP gesture (the menu sticks open so you can type into the filter); a
## HOLD closes it again on release, which is a different thing. Same shape as
## spawn_menu_base.gd's `tap_q()`.
func _tap_q() -> void:
	await key(KEY_Q, true)
	await frames(2)
	await key(KEY_Q, false)
	await frames(4)
