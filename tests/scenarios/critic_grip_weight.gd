extends ToolScenario
## THE GRIP BEAM'S WEIGHT CHANNEL, and the two palette faults in the beam that
## an interaction critic measured on real pixels.
##
## Everything here is a PIXEL measurement off a real frame, or a read of the
## live audio voice, because all three of the things it is about are things you
## are supposed to be able to SEE or HEAR:
##
##   1  THE EMITTER COIL'S COLOUR. It rendered #58f8f8 - a turquoise, an
##      invented hue (§3 says derive from the palette, never invent), with green
##      and blue both clipped 5/255 above §2.4's brightest value. Case 1 sweeps
##      the coil energy in ONE launch, prints what each renders, asserts the
##      shipped one, and then puts the old energy back to prove the assertion
##      bites.
##   2  THE HOOPS WHERE THEY CROSS THE PROP. They measured #807868 - the crate's
##      own wood colour - i.e. the business end of the beam was adding NOTHING.
##      Case 2 reads the pixels on the prop's face with the beam on and off.
##   3  THE WEIGHT CHANNEL ITSELF, which is the biggest of the three. Mass used
##      to be legible only as LAG, and lag is the one channel that also destroys
##      legibility (a prop lagged far enough to read is a prop off your screen).
##      Case 3 carries a 3 kg plank and a 760 kg ramp WITH THE PLAYER STANDING
##      STILL and proves the two are distinguishable from the beam alone: a
##      measured difference in rendered pixels, and a measured difference in the
##      hum's pitch. It then repeats it on ONE crate with its mass overridden, so
##      the props' own geometry cannot be what the pixels are reading.
##   4  HARD RULE 4 on the new geometry, at the worst case the beam's own
##      comments name: the heaviest prop jammed at MIN_DIST.
##
## Every pixel figure is a DIFF against the same frame captured with the effect
## latched off, which is the only honest way to count an additive effect.

const LIGHT := "prop_plank_wood_short"   ##   3.0 kg
const HEAVY := "prop_ramp_concrete"      ## 760.0 kg
const CRATE := "prop_crate_wood"         ##  74.8 kg, the A/B control body

## §2.4's brightest value is #f2f3f0. No channel of a solid surface may exceed
## the largest of those, and the coil is a solid surface, not a bloom.
const VALUE_CEILING := 243

var _coil_mat: ShaderMaterial


func run() -> void:
	await boot()
	GripBeam.reset_tuning()
	_coil_mat = load("res://assets/materials/mat_viewmodel_coil.tres")
	note("SPEED_FLOOR %.2f; mass_load(3 kg)=%.3f, mass_load(74.8)=%.3f, mass_load(760)=%.3f"
			% [GripBeam.SPEED_FLOOR, GripBeam.mass_load(3.0),
			GripBeam.mass_load(74.8), GripBeam.mass_load(760.0)])

	await _c1_coil_colour()
	await _c2_the_business_end()
	await _c3_plank_vs_ramp()
	await _c4_hard_rule_4()

	GripBeam.reset_tuning()
	note("critic_grip_weight complete")


# =====================================================================
#  1. the emitter coil's colour
# =====================================================================
func _c1_coil_colour() -> void:
	note("--- 1. the first-person emitter coil, measured on real pixels -------")
	await _first_person()
	var ramp := await place(HEAVY, 0.0, 0.0)
	await _carry(ramp, 4.2)
	if beam.held_body() != ramp:
		check("1 grabbed the ramp", false, "nothing latched")
		await _drop()
		return
	# The coils are fully charged and fully loaded here: charge -> 1 because we
	# are carrying, load -> 1 because a 760 kg ramp IS the top of the range.
	await wait(1.2)
	GripBeam.set_huds_visible(_tree, false)
	await frames(2)

	var shipped_hi: float = float(_coil_mat.get_shader_parameter("fire_energy_heavy"))
	note("    sweep of fire_energy_heavy, with a 760 kg ramp on the beam. Each row")
	note("    is the coil's own pixels on a real frame - identified by diffing")
	note("    against the same frame with every coil energy set to zero.")
	note("    energy | coil px |  max rgb      |  modal rgb    | blue-green | over %d?"
			% VALUE_CEILING)
	for e in [0.40, 0.60, shipped_hi, 1.00, 1.40, 2.60]:
		_coil_mat.set_shader_parameter("fire_energy_heavy", e)
		await frames(3)
		var r := await _coil_stats("coil_e%.2f" % e)
		note("    %6.2f | %7d | %3d,%3d,%3d | %3d,%3d,%3d |    %+4d    | %d px"
				% [e, int(r["n"]), int(r["max"].x), int(r["max"].y), int(r["max"].z),
				int(r["modal"].x), int(r["modal"].y), int(r["modal"].z),
				int(r["modal"].z) - int(r["modal"].y), int(r["over"])])
	_coil_mat.set_shader_parameter("fire_energy_heavy", shipped_hi)
	await frames(3)
	var ship := await _coil_stats("coil_shipped")
	note("")
	note("    SHIPPED (fire_energy_heavy %.2f): %d coil pixels, max rgb(%d,%d,%d),"
			% [shipped_hi, int(ship["n"]), int(ship["max"].x), int(ship["max"].y),
			int(ship["max"].z)])
	note("    mean rgb(%d,%d,%d), MODAL rgb(%d,%d,%d) over %d pixels."
			% [int(ship["mean"].x), int(ship["mean"].y), int(ship["mean"].z),
			int(ship["modal"].x), int(ship["modal"].y), int(ship["modal"].z),
			int(ship["modal_n"])])
	note("    §3's Grip Beam is #3db8f2 = rgb(61,184,242), where blue leads green")
	note("    by 58. This coil: modal blue leads green by %d, mean by %d."
			% [int(ship["modal"].z) - int(ship["modal"].y),
			int(ship["mean"].z) - int(ship["mean"].y)])
	# CHROMATICITY, NOT VALUE, IS WHAT §3 IS ABOUT HERE. #3db8f2's own blue is
	# 242 - one level under §2.4's ceiling - so a LIT surface cannot render the
	# hex itself and stay legal; the sun adds on top of the emission. What §3
	# does allow is a SHADE of it ("derive tints and shades from these"), and a
	# shade is the same colour with the same channel RATIOS at a lower value.
	# So this compares g/b and r/b against the palette's, which passes for any
	# brightness of the right hue and fails for the turquoise at any brightness.
	var gb: float = ship["modal"].y / maxf(ship["modal"].z, 1.0)
	var rb: float = ship["modal"].x / maxf(ship["modal"].z, 1.0)
	note("    chromaticity: g/b %.3f, r/b %.3f against #3db8f2's 0.760 and 0.252"
			% [gb, rb])
	check("1 the fired coil is a SHADE OF §3's #3db8f2, not an invented hue",
			absf(gb - 0.760) <= 0.045 and absf(rb - 0.252) <= 0.045,
			"modal rgb(%d,%d,%d): g/b %.3f (want 0.760), r/b %.3f (want 0.252)"
			% [int(ship["modal"].x), int(ship["modal"].y), int(ship["modal"].z),
			gb, rb])
	check("1 the fired coil stays under §2.4's brightest value on every channel",
			int(ship["over"]) == 0,
			"%d of %d coil pixels have a channel over %d; max rgb(%d,%d,%d)"
			% [int(ship["over"]), int(ship["n"]), VALUE_CEILING,
			int(ship["max"].x), int(ship["max"].y), int(ship["max"].z)])
	check("1 ...and BLUE LEADS GREEN, i.e. it is beam blue and not a turquoise",
			int(ship["modal"].z) - int(ship["modal"].y) >= 40,
			"modal rgb(%d,%d,%d): blue - green = %d (§3's #3db8f2 is +58)"
			% [int(ship["modal"].x), int(ship["modal"].y), int(ship["modal"].z),
			int(ship["modal"].z) - int(ship["modal"].y)])
	check("1 ...and it is still red-starved, so the glow it feeds is too",
			int(ship["modal"].z) - int(ship["modal"].x) >= 90,
			"blue - red = %d" % (int(ship["modal"].z) - int(ship["modal"].x)))

	# THE REINTRODUCED DEFECT. The energy that shipped before this wave, on the
	# identical frame - if the three checks above cannot see THAT, they are
	# decoration.
	_coil_mat.set_shader_parameter("fire_energy_heavy", 2.6)
	await frames(3)
	var old := await _coil_stats("coil_defect_2.60")
	_coil_mat.set_shader_parameter("fire_energy_heavy", shipped_hi)
	await frames(3)
	note("    CALIBRATION - the old fire energy 2.60 on the same frame: max")
	note("    rgb(%d,%d,%d), modal rgb(%d,%d,%d), blue-green %+d, %d px over %d."
			% [int(old["max"].x), int(old["max"].y), int(old["max"].z),
			int(old["modal"].x), int(old["modal"].y), int(old["modal"].z),
			int(old["modal"].z) - int(old["modal"].y), int(old["over"]),
			VALUE_CEILING])
	check("1 ...and those checks BITE: the old 2.60 breaks the ceiling",
			int(old["over"]) > 0, "%d px over %d against %d px at the shipped %.2f"
			% [int(old["over"]), VALUE_CEILING, int(ship["over"]), shipped_hi])
	# GREEN CATCHING BLUE *IS* THE TURQUOISE, and the gap between them is the
	# whole of it: §3's #3db8f2 has blue 58 levels ahead of green, and two
	# channels pinned at the top of the range have no gap left at all.
	var gb_old: float = old["modal"].y / maxf(old["modal"].z, 1.0)
	check("1 ...and the old 2.60 really was a TURQUOISE, by the same instrument",
			absf(gb_old - 0.760) > 0.045,
			"g/b was %.3f at 2.60 (modal rgb(%d,%d,%d)) against %.3f now; "
			% [gb_old, int(old["modal"].x), int(old["modal"].y),
			int(old["modal"].z), gb]
			+ "#3db8f2 is 0.760, and 1.000 is green and blue equal - a cyan")

	GripBeam.set_huds_visible(_tree, true)
	await _drop()
	await clear_props()


## The coil's own pixels: capture the frame, capture it again with every coil
## energy at zero, and keep what changed. Nothing else in the game uses this
## material, so that difference is the coils and nothing else.
##
## THE BEAM IS HIDDEN WHILE THIS RUNS, and that is a measurement decision worth
## defending rather than a convenience. The beam LEAVES the emitter ring, so its
## white-hot core (#d0f0ff at energy 1.35) is drawn additively on top of the very
## pixels this is trying to read: with it in frame the ring's blue channel clips
## at the root whatever the coil's own energy is, and the number stops being a
## measurement of the coil. §4 hands the beam the whole range above the glow
## threshold on purpose; §2.4's value ceiling is about SURFACES, and the coil is
## a surface. What the beam does to a frame is measured, on its own terms and by
## the project's existing standard (no pure #ffffff), in case 4.
func _coil_stats(label: String) -> Dictionary:
	beam.show_beam(false)
	await frames(3)
	var on := await grab_frame()
	var e0: float = float(_coil_mat.get_shader_parameter("idle_energy"))
	var e1: float = float(_coil_mat.get_shader_parameter("fire_energy_light"))
	var e2: float = float(_coil_mat.get_shader_parameter("fire_energy_heavy"))
	_coil_mat.set_shader_parameter("idle_energy", 0.0)
	_coil_mat.set_shader_parameter("fire_energy_light", 0.0)
	_coil_mat.set_shader_parameter("fire_energy_heavy", 0.0)
	await frames(3)
	var off := await grab_frame()
	_coil_mat.set_shader_parameter("idle_energy", e0)
	_coil_mat.set_shader_parameter("fire_energy_light", e1)
	_coil_mat.set_shader_parameter("fire_energy_heavy", e2)
	beam.show_beam(true)
	await frames(2)
	on.save_png("res://progress/shots/%s_%s.png" % [name, label])
	shots.append("progress/shots/%s_%s.png" % [name, label])

	var w := on.get_width()
	var h := on.get_height()
	var n := 0
	var sum := Vector3.ZERO
	var mx := Vector3.ZERO
	var over := 0
	var bucket: Dictionary = {}
	for y in h:
		for x in w:
			var a := on.get_pixel(x, y)
			var b := off.get_pixel(x, y)
			# Strong enough to be the coil itself rather than the glow it sheds.
			if (a.r - b.r) + (a.g - b.g) + (a.b - b.b) < 0.18:
				continue
			var v := Vector3(round(a.r * 255.0), round(a.g * 255.0), round(a.b * 255.0))
			n += 1
			sum += v
			mx = Vector3(maxf(mx.x, v.x), maxf(mx.y, v.y), maxf(mx.z, v.z))
			if v.x > VALUE_CEILING or v.y > VALUE_CEILING or v.z > VALUE_CEILING:
				over += 1
			var k := "%d,%d,%d" % [int(v.x), int(v.y), int(v.z)]
			bucket[k] = int(bucket.get(k, 0)) + 1
	# The MODAL colour: the one value most of the coil's surface actually is.
	# A mean over a lit ring averages its bright face with its shaded back and
	# lands on a colour no pixel has; the mode is a colour you can hold against
	# the palette hex.
	var best := ""
	var best_n := 0
	for k in bucket.keys():
		if int(bucket[k]) > best_n:
			best_n = int(bucket[k])
			best = String(k)
	var modal := Vector3.ZERO
	if best != "":
		var parts := best.split(",")
		modal = Vector3(float(parts[0]), float(parts[1]), float(parts[2]))
	var mean := sum / maxf(float(n), 1.0)
	return {"n": n, "mean": Vector3(round(mean.x), round(mean.y), round(mean.z)),
			"max": mx, "over": over, "modal": modal, "modal_n": best_n}


# =====================================================================
#  2. the business end: what the beam does where it meets the prop
# =====================================================================
func _c2_the_business_end() -> void:
	note("--- 2. the beam where it CROSSES THE PROP --------------------------")
	note("    An interaction critic read the hoops where they cross a carried")
	note("    crate and measured #807868 - the crate's own wood colour. The")
	note("    travelling hoops fade out at u=0.80 so they never clip into the")
	note("    prop, and the consequence was that the one place the beam is")
	note("    supposed to be DOING something was the one place it did nothing.")
	await _first_person()
	var crate := await place(CRATE, 0.0, 0.0)
	await _carry(crate, 4.2)
	if beam.held_body() != crate:
		check("2 grabbed the crate", false)
		await _drop()
		await clear_props()
		return
	await wait(1.2)
	GripBeam.set_huds_visible(_tree, false)
	await frames(2)

	var full := await _face_stats("business_end_on")
	# ...and again with the tip drawn exactly the way the critic found it: no
	# collars, hoops faded out from u = 0.80, no load flare.
	GripBeam.LEGACY_TIP = true
	await frames(3)
	var bare := await _face_stats("business_end_legacy_tip")
	GripBeam.LEGACY_TIP = false
	await frames(3)
	GripBeam.set_huds_visible(_tree, true)

	note("    %d px of WOOD in a 20-52 px annulus on the prop's face around the"
			% int(full["n"]))
	note("    grab point (the rod itself is cut out of the middle):")
	note("      beam OFF, whole annulus      rgb(%d,%d,%d)"
			% [int(full["off"].x), int(full["off"].y), int(full["off"].z)])
	note("      beam ON  with collars        rgb(%d,%d,%d), %.1f%% of the annulus changed"
			% [int(full["on"].x), int(full["on"].y), int(full["on"].z),
			float(full["pct"])])
	note("        ...over the CHANGED pixels: rgb(%d,%d,%d) -> rgb(%d,%d,%d)"
			% [int(full["unlit"].x), int(full["unlit"].y), int(full["unlit"].z),
			int(full["lit"].x), int(full["lit"].y), int(full["lit"].z)])
	note("      beam ON, the OLD tip         rgb(%d,%d,%d), %.1f%% changed"
			% [int(bare["on"].x), int(bare["on"].y), int(bare["on"].z),
			float(bare["pct"])])
	var d_r := int(full["lit"].x) - int(full["unlit"].x)
	var d_g := int(full["lit"].y) - int(full["unlit"].y)
	var d_b := int(full["lit"].z) - int(full["unlit"].z)
	note("      the beam adds r%+d g%+d b%+d there - blue-dominant, i.e. §3's beam"
			% [d_r, d_g, d_b])
	note("      colour laid over the wood rather than a wash toward white.")
	check("2 the beam CHANGES the pixels where it meets the prop",
			float(full["pct"]) >= 10.0,
			"%.1f%% of the wood annulus on the prop's face changed"
			% float(full["pct"]))
	check("2 ...and it changes them TOWARD the beam blue, not toward white",
			d_b >= 12 and d_b > d_r * 2,
			"the changed pixels move r%+d g%+d b%+d" % [d_r, d_g, d_b])
	check("2 ...and that check BITES: with the OLD tip the face is just PROP",
			float(bare["pct"]) < float(full["pct"]) * 0.5,
			"%.1f%% of the same annulus changed with the tip drawn as the critic "
			% float(bare["pct"])
			+ "found it, against %.1f%% now" % float(full["pct"]))
	await _drop()
	await clear_props()


## The pixels ON THE CARRIED PROP'S FACE, around the projected grab point.
##
## TWO THINGS ABOUT THIS RECT ARE LOAD-BEARING AND BOTH WERE WRONG THE FIRST TIME.
## (a) It is an ANNULUS, not a disc: the beam's own rod runs down the middle of
## any disc centred on the grab point, so a disc measures the rod - which was
## never the complaint - and reports a large "the beam changed something" either
## way. Cutting the middle out leaves only the ring of prop face AROUND the rod,
## which is exactly where the critic read #807868. (b) Every pixel is required to
## be WOOD in the beam-off frame (r > g > b, and not sky-bright), so a rect that
## spills off the crate's silhouette onto the plaza or the sky cannot pad either
## side of the comparison.
func _face_stats(label: String) -> Dictionary:
	var cam := player.camera
	var centre := cam.unproject_position(beam.grab_point())
	var on := await grab_frame()
	beam.show_beam(false)
	await frames(3)
	var off := await grab_frame()
	beam.show_beam(true)
	await frames(2)
	on.save_png("res://progress/shots/%s_%s.png" % [name, label])
	shots.append("progress/shots/%s_%s.png" % [name, label])

	var w := on.get_width()
	var h := on.get_height()
	var r_in := 20.0
	var r_out := 52.0
	var n := 0
	var changed := 0
	var s_on := Vector3.ZERO
	var s_off := Vector3.ZERO
	var d_on := Vector3.ZERO
	var d_off := Vector3.ZERO
	for y in range(maxi(0, int(centre.y - r_out)), mini(h, int(centre.y + r_out))):
		for x in range(maxi(0, int(centre.x - r_out)), mini(w, int(centre.x + r_out))):
			var rr := Vector2(float(x), float(y)).distance_to(centre)
			if rr < r_in or rr > r_out:
				continue
			var b := off.get_pixel(x, y)
			# ...and it has to be the WOOD of the prop, not sky or plaza.
			if not (b.r > b.g and b.g > b.b and b.r < 0.85):
				continue
			var a := on.get_pixel(x, y)
			n += 1
			s_on += Vector3(a.r, a.g, a.b) * 255.0
			s_off += Vector3(b.r, b.g, b.b) * 255.0
			if (a.r - b.r) + (a.g - b.g) + (a.b - b.b) > 0.06:
				changed += 1
				d_on += Vector3(a.r, a.g, a.b) * 255.0
				d_off += Vector3(b.r, b.g, b.b) * 255.0
	var d := maxf(float(n), 1.0)
	var dc := maxf(float(changed), 1.0)
	return {"n": n, "pct": 100.0 * float(changed) / d,
			"on": (s_on / d).round(), "off": (s_off / d).round(),
			"lit": (d_on / dc).round(), "unlit": (d_off / dc).round()}


# =====================================================================
#  3. THE BAR: a 3 kg plank and a 760 kg ramp, standing still
# =====================================================================
func _c3_plank_vs_ramp() -> void:
	note("--- 3. a 3 kg plank and a 760 kg ramp, PLAYER STANDING STILL -------")
	note("    Nothing here moves. The player does not turn, walk or scroll, so")
	note("    the tracking error is ~0 and the LAG channel says nothing at all.")
	note("    Any difference below is the beam's own weight channel.")
	await _first_person()

	var l := await _weigh(LIGHT, -1.0, "plank")
	var h := await _weigh(HEAVY, -1.0, "ramp")
	note("")
	note("    prop        |  kg   | load | beam px | rod below its chord | hum pitch")
	note("    %-11s | %5.1f | %.2f | %7d |     %6.1f px       |  %.4f"
			% ["3 kg plank", float(l["mass"]), float(l["load"]), int(l["px"]),
			float(l["sag"]), float(l["pitch"])])
	note("    %-11s | %5.1f | %.2f | %7d |     %6.1f px       |  %.4f"
			% ["760 kg ramp", float(h["mass"]), float(h["load"]), int(h["px"]),
			float(h["sag"]), float(h["pitch"])])
	var dpx := 100.0 * absf(float(h["px"]) - float(l["px"])) / maxf(float(l["px"]), 1.0)
	var dcy := float(h["sag"]) - float(l["sag"])
	note("    difference: %.1f%% more beam pixels, the rod hangs %.1f px lower"
			% [dpx, dcy])
	note("    below its own chord, hum pitch %.2fx" % (float(h["pitch"])
			/ maxf(float(l["pitch"]), 1e-4)))

	note("    (the plank is carried at %.3f m and the ramp at %.3f m - the ray hits"
			% [float(l["dist"]), float(h["dist"])])
	note("    a different face of each, so the CONTROL below removes even that)")
	check("3 THE BAR: a 3 kg plank and a 760 kg ramp are distinguishable from the "
			+ "BEAM'S PIXELS alone, standing still", dpx >= 25.0,
			"%d beam px for the plank against %d for the ramp (%.1f%%)"
			% [int(l["px"]), int(h["px"]), dpx])
	check("3 ...and the rod visibly SAGS under the ramp",
			dcy >= 20.0,
			"the rod runs %.1f px below its chord at mid-span under 3 kg and "
			% float(l["sag"]) + "%.1f px under 760 kg - a bow of %.1f px"
			% [float(h["sag"]), dcy])
	check("3 THE BAR: ...and from the HUM'S PITCH alone",
			float(h["pitch"]) / maxf(float(l["pitch"]), 1e-4) >= 1.30,
			"%.4f for the 3 kg plank against %.4f for the 760 kg ramp (%.2fx)"
			% [float(l["pitch"]), float(h["pitch"]),
			float(h["pitch"]) / maxf(float(l["pitch"]), 1e-4)])
	check("3 ...and both hums are really running (a pitch of 0 is silence)",
			float(l["pitch"]) > 0.1 and float(h["pitch"]) > 0.1,
			"plank %.4f, ramp %.4f" % [float(l["pitch"]), float(h["pitch"])])

	# -----------------------------------------------------------------
	#  THE CONTROL. A plank and a ramp are different SHAPES, so a sceptic can
	#  say the pixels are reading the prop and not the beam. This is the same
	#  crate twice, in the same place, with only the number changed.
	# -----------------------------------------------------------------
	note("")
	note("    CONTROL - ONE crate, in ONE place, with its mass overridden. The")
	note("    geometry, the pose, the carry distance and the lighting are")
	note("    bit-identical, so the only thing that can move a pixel is the mass.")
	var cl := await _weigh(CRATE, 3.0, "crate_3kg")
	var ch := await _weigh(CRATE, 760.0, "crate_760kg")
	var cpx := 100.0 * absf(float(ch["px"]) - float(cl["px"])) / maxf(float(cl["px"]), 1.0)
	note("    crate @   3 kg | load %.2f | beam px %6d | rod %+6.1f px | hum %.4f"
			% [float(cl["load"]), int(cl["px"]), float(cl["sag"]), float(cl["pitch"])])
	note("    crate @ 760 kg | load %.2f | beam px %6d | rod %+6.1f px | hum %.4f"
			% [float(ch["load"]), int(ch["px"]), float(ch["sag"]), float(ch["pitch"])])
	note("    difference: %.1f%% of the beam's pixels, %.1f px of bow"
			% [cpx, float(ch["sag"]) - float(cl["sag"])])
	check("3 CONTROL: the SAME crate at 3 kg and at 760 kg is distinguishable "
			+ "from the beam alone", cpx >= 25.0,
			"%d beam px at 3 kg against %d at 760 kg (%.1f%%)"
			% [int(cl["px"]), int(ch["px"]), cpx])
	check("3 CONTROL: ...and the rod bows under the number alone",
			float(ch["sag"]) - float(cl["sag"]) >= 20.0,
			"%.1f px below its chord at 3 kg, %.1f px at 760 kg"
			% [float(cl["sag"]), float(ch["sag"])])
	check("3 CONTROL: ...and its hum moves with the number too",
			float(ch["pitch"]) / maxf(float(cl["pitch"]), 1e-4) >= 1.30,
			"%.4f -> %.4f" % [float(cl["pitch"]), float(ch["pitch"])])
	await clear_props()


## Carry one prop, standing perfectly still, and measure the BEAM by diffing the
## frame against the same frame with the beam latched off.
func _weigh(id: String, force_mass: float, label: String) -> Dictionary:
	var body := await place(id, 0.0, 0.0)
	if force_mass > 0.0:
		body.mass = force_mass
	await _carry(body, 4.2)
	if beam.held_body() != body:
		check("3 grabbed %s" % label, false, "nothing latched")
		await _drop()
		await clear_props()
		return {"mass": 0.0, "load": 0.0, "px": 0, "cy": 0.0, "pitch": 0.0,
				"track": 0.0, "dist": 0.0, "sag": 0.0, "sag_n": 0}
	# Stand still and let everything settle: the coils ease to their load, the
	# spring closes the tracking error, and the hum reaches its pitch.
	await wait(2.0)
	var m: float = body.mass
	var dist: float = beam.hold_distance()
	var track: float = beam.tracking_error()
	var pitch: float = Sfx.hum_pitch_live(beam)
	GripBeam.set_huds_visible(_tree, false)
	await frames(2)
	var on := await grab_frame()
	beam.show_beam(false)
	await frames(3)
	var off := await grab_frame()
	beam.show_beam(true)
	GripBeam.set_huds_visible(_tree, true)
	await frames(2)
	on.save_png("res://progress/shots/%s_weigh_%s.png" % [name, label])
	shots.append("progress/shots/%s_weigh_%s.png" % [name, label])

	# SAG IS MEASURED AS THE ROD'S DIP BELOW ITS OWN CHORD, IN A NARROW COLUMN AT
	# MID-SPAN, and not as the whole beam's centroid. The centroid works only as
	# long as everything else about the beam is held fixed, and it is not: the
	# hoops flare and multiply under load, they are centred ON the rod, and a
	# hundred per cent more of them drags the average back toward the straight
	# line whatever the rod is doing. The chord between the projected emitter and
	# the projected grab point is where an UNLOADED beam runs by construction
	# (sag = SAG_MAX * span * load, and load is 0 for a 3 kg plank), so the
	# distance below that chord is the bow and nothing else. The plank's own row
	# in the table below is therefore the instrument's zero, printed every run.
	var cam := player.camera
	var p0 := cam.unproject_position(beam.beam_origin())
	var p1 := cam.unproject_position(beam.grab_point())
	var mid_x := (p0.x + p1.x) * 0.5
	var chord_y := (p0.y + p1.y) * 0.5
	var w := on.get_width()
	var h := on.get_height()
	var px := 0
	var sum_y := 0.0
	var col_n := 0
	var col_y := 0.0
	for y in h:
		for x in w:
			var a := on.get_pixel(x, y)
			var b := off.get_pixel(x, y)
			if (a.r - b.r) + (a.g - b.g) + (a.b - b.b) > 0.06:
				px += 1
				sum_y += float(y)
				if absf(float(x) - mid_x) <= 6.0:
					col_n += 1
					col_y += float(y)
	var sag_px := (col_y / maxf(float(col_n), 1.0)) - chord_y
	note("      %-11s %7.1f kg | carry %.3f m | tracking error %.4f m | %d beam px"
			% [label, m, dist, track, px])
	note("                  | hum pitch %.4f | %d collars, %d hoops | rod sits %.1f px"
			% [pitch, int(round(lerpf(1.0, float(GripBeam.COLLAR_MAX),
			GripBeam.mass_load(m)))),
			int(round(lerpf(float(GripBeam.RING_N_LIGHT),
			float(GripBeam.RING_N_HEAVY), GripBeam.mass_load(m)))), sag_px])
	note("                  | below its own chord at mid-span (%d px sampled)" % col_n)
	await _drop()
	await clear_props()
	return {"mass": m, "load": GripBeam.mass_load(m), "px": px,
			"cy": sum_y / maxf(float(px), 1.0), "pitch": pitch,
			"track": track, "dist": dist, "sag": sag_px, "sag_n": col_n}


# =====================================================================
#  4. hard rule 4 on the new geometry
# =====================================================================
func _c4_hard_rule_4() -> void:
	note("--- 4. no pure white, at the worst case the beam's own comments name -")
	note("    The heaviest prop the beam will carry, hauled in to MIN_DIST, in")
	note("    both views: the most beam per pixel of screen this tool can make.")
	for third in [false, true]:
		if third:
			await _third_person()
		else:
			await _first_person()
		var ramp := await place(HEAVY, 0.0, 0.0)
		await _carry(ramp, 4.2)
		if beam.held_body() != ramp:
			check("4 grabbed the ramp (%s)" % ("tp" if third else "fp"), false)
			await _drop()
			await clear_props()
			continue
		await scroll(false, 8)          # pull it right in to MIN_DIST
		await wait(1.4)
		GripBeam.set_huds_visible(_tree, false)
		await frames(2)
		var on := await grab_frame()
		beam.show_beam(false)
		await frames(3)
		var off := await grab_frame()
		beam.show_beam(true)
		GripBeam.set_huds_visible(_tree, true)
		var tag := "tp" if third else "fp"
		on.save_png("res://progress/shots/%s_mindist_%s.png" % [name, tag])
		shots.append("progress/shots/%s_mindist_%s.png" % [name, tag])
		var w_on := white_pixels(on)
		var w_off := white_pixels(off)
		note("    %s at %.2f m: pure-#ffffff pixels %d with the beam, %d without"
				% [tag, beam.hold_distance(), w_on, w_off])
		check("4 the loaded beam writes no pure white in %s (hard rule 4)"
				% ("third person" if third else "first person"),
				w_on - w_off <= 0, "the beam added %d #ffffff pixels"
				% maxi(w_on - w_off, 0))
		await _drop()
		await clear_props()
	await _first_person()


# =====================================================================
#  plumbing
# =====================================================================
func _carry(body: Node3D, dist: float) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = body.global_position + Vector3(0.0, 0.0, dist) \
			- Vector3(0.0, body.global_position.y - Yard.PLAZA_Y - 0.05, 0.0)
	await frames(2)
	player.look_at_point(body.global_position)
	await frames(3)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	# Lift it clear of the ground so nothing is resting on concrete: a prop in
	# contact drags the contact ceiling in and this is meant to be a free carry.
	await look(Vector2(0.0, -150.0), 10)
	await wait(1.4)


func _drop() -> void:
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(3)


func _first_person() -> void:
	if player.view_blend() > 0.01:
		await tap(KEY_V)
		await wait(0.8)


func _third_person() -> void:
	if player.view_blend() < 0.99:
		await tap(KEY_V)
		await wait(0.8)
