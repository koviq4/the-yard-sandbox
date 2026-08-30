extends ToolScenario
## CONTRAPTION (b): A THRUSTER-POWERED SPINNER.
##
## The second of BRIEF.md's three non-negotiable contraptions. Built with the
## game's own tools through synthesized input: a frozen post, a girder laid
## across it, ONE hinge from the Axis tool, TWO thrusters from the Thruster tool,
## and the number key they were bound to.
##
## ---------------------------------------------------------------------------
## IT IS A COUPLE, NOT A PUSH, AND THAT IS THE WHOLE CONTRAPTION
## ---------------------------------------------------------------------------
##       prop_crate_metal            1 m, 222 kg — the post, frozen
##       prop_girder_metal_short     2.0 x 0.2 x 0.2 m, 50.7 kg — the rotor
##       tool_axis                   one hinge through the rotor's top face,
##                                   so the axis is vertical and the pivot is
##                                   over the post: a turntable
##       2 x tool_thruster           one on the +Z face at x = -0.85, one on the
##                                   -Z face at x = +0.85
##
## A thruster pushes INTO the face you stuck it on (`thruster_link.gd`: the
## nozzle points out along the surface normal, the force is the other way). Two
## of them on OPPOSITE faces at OPPOSITE ends of the rotor therefore push in
## opposite directions at equal and opposite lever arms — a pure couple, with no
## net force at all. That is why this spins instead of driving off, and it is why
## the check below is on the ANGULAR velocity while the pivot stays put.
##
## Getting one of the two faces wrong gives a rotor with 300 N trying to shove
## the whole thing sideways into its own hinge and no spin at all, which is
## exactly the mistake a player makes first — so the sign is not assumed here,
## it is read back off each link's own `thrust_direction()` and checked before
## anything is fired.
##
## ---------------------------------------------------------------------------
## WHY 150 N AND NOT THE TOOL'S DEFAULT
## ---------------------------------------------------------------------------
## The rotor's polar inertia is about 27 kg·m² and a spawned prop carries
## `Props.ANGULAR_DAMP` 0.5 (plus the space's 0.1), so the terminal rate is
## `2*P*arm / (I*damp)` — 16 rad/s at 150 N, and well over 100 rad/s at the
## tool's default (1200 N; it was 49 rad/s back when the default was 450 and the
## argument has only got stronger). A rotor at 49 rad/s is 7.8 revolutions a
## second with its tips doing 49 m/s, which is a blur rather than a machine, and
## the defaults wave raised the jet because of what it has to beat on a CART.
## 150 N is set on the tool with
## `set_setting()` before the first placement, which is what the spawn menu's
## slider will do.

const POST := "prop_crate_metal"
const BAR := "prop_girder_metal_short"
const POWER := 150.0
const ARM := 0.85                       ## metres from the pivot to each thruster
const BAR_Y := 1.3                      ## post top (1.2) + half the bar (0.1)
const SPIN_SLOT := 1

var post: RigidBody3D
var bar: RigidBody3D
var hinge: AxisLink
var jets: Array = []                    ## the two ThrusterLinks


func run() -> void:
	await boot()
	await _build()
	await _t_it_spins()
	await _t_sustained()
	await _t_stops_and_holds_together()
	note("contraption_spinner complete")


# =====================================================================
#  BUILD IT
# =====================================================================
func _build() -> void:
	note("--- building the spinner --------------------------------------------")
	await clear_props()
	post = await place_frozen(POST, Vector3(0.0, Yard.PLAZA_Y + 0.5, 0.0))
	bar = Props.spawn(BAR, Transform3D(Basis.IDENTITY, Vector3(0.0, BAR_Y, 0.0)))
	await frames(2)
	var rested := await settle([bar], 6.0)
	check("the rotor is lying across the post", rested
			and absf(bar.global_position.y - BAR_Y) < 0.03,
			"bar y=%.4f, wanted %.4f" % [bar.global_position.y, BAR_Y])

	# --- the hinge: two clicks of the Axis tool, the second on the rotor's LID
	# so the pin stands vertically and the rotor is a turntable ---
	var ok := await pick_tool("Axis")
	check("cycled to the Axis tool", ok, mount.active_name())
	check("clicked the post", await click_prop(post, 3.6))
	var hit := await click_top(bar)
	check("clicked the rotor's top face", not hit.is_empty(),
			"%s" % [hit.get("position", "nothing")])
	await frames(4)
	var axes := links_of("axis")
	check("one hinge was made", axes.size() == 1, "%d" % axes.size())
	if axes.size() != 1:
		return
	hinge = axes[0]
	var off := rad_to_deg(hinge.world_axis().angle_to(Vector3.UP))
	check("...and its axis is vertical", off < 2.0, "%.3f deg off vertical" % off)
	check("...with the pin drawn, as §1 asks", hinge.pin_visible())

	# --- the two thrusters, on OPPOSITE faces at OPPOSITE ends ---
	ok = await pick_tool("Thruster")
	check("cycled to the Thruster tool", ok, mount.active_name())
	var t := mount.active() as ThrusterTool
	t.set_setting("power", POWER)
	t.set_setting("slot", SPIN_SLOT)
	await frames(2)
	check("the tool is set to %.0f N on key %d" % [POWER, SPIN_SLOT],
			is_equal_approx(t.power, POWER) and t.slot == SPIN_SLOT,
			"%.0f N / key %d" % [t.power, t.slot])

	# BOTH get `+ARM`, and that is not a typo. `aim_face()` slides along
	# `dir.cross(UP)`, which points -X for the +Z face and +X for the -Z face —
	# so the same signed offset puts the two thrusters at OPPOSITE ends, which is
	# what makes a couple. The moment check below proves it rather than trusting
	# the cross product.
	check("the first thruster is on", await _jet(Vector3.BACK, ARM, "A"))
	check("the second thruster is on", await _jet(Vector3.FORWARD, ARM, "B"))
	jets = links_of(ThrusterLink.KIND)
	check("two thrusters are on the rotor", jets.size() == 2, "%d" % jets.size())
	if jets.size() != 2:
		return
	check("...both bound to key %d" % SPIN_SLOT,
			(jets[0] as ThrusterLink).slot == SPIN_SLOT
					and (jets[1] as ThrusterLink).slot == SPIN_SLOT)
	var map := bus().slot_map()
	check("...and the binding panel says so",
			map.has(SPIN_SLOT) and int((map[SPIN_SLOT] as Dictionary)
					.get("thruster", 0)) == 2, "%s" % [map])

	# THE SIGN, READ BACK RATHER THAN ASSUMED. Two forces that make a couple push
	# opposite ways and have opposite lever arms; anything else is a shove.
	var ja := jets[0] as ThrusterLink
	var jb := jets[1] as ThrusterLink
	var fa := ja.thrust_direction()
	var fb := jb.thrust_direction()
	note("    thruster A pushes %s from x=%.2f; B pushes %s from x=%.2f"
			% [fa, ja.nozzle_position().x, fb, jb.nozzle_position().x])
	check("the two thrusters push in opposite directions", fa.dot(fb) < -0.9,
			"dot = %.3f" % fa.dot(fb))
	check("...from opposite ends of the rotor",
			ja.nozzle_position().x * jb.nozzle_position().x < 0.0,
			"%.2f and %.2f" % [ja.nozzle_position().x, jb.nozzle_position().x])
	# ...so their moments about the vertical add rather than cancel.
	var p := hinge.pivot
	var ma := _yaw_moment(ja.nozzle_position() - p, fa)
	var mb := _yaw_moment(jb.nozzle_position() - p, fb)
	check("...so their moments about the pin ADD, which is what a couple is",
			ma * mb > 0.0, "%.2f and %.2f N.m per newton" % [ma, mb])

	await stand(Vector3(4.5, Yard.PLAZA_Y + 1.6, 4.5), bar.global_position)
	await shot("built")


## The vertical component of the moment of a unit force `f` applied at offset `r`.
static func _yaw_moment(r: Vector3, f: Vector3) -> float:
	return r.cross(f).y


## Stick one thruster on the rotor's `face` side, `along` metres from the pivot.
func _jet(face: Vector3, along: float, tag: String) -> bool:
	var before := links_of(ThrusterLink.KIND).size()
	var hit := await aim_face(bar, face, bar.global_position.y, along)
	if hit.is_empty():
		note("    %s: could not put the crosshair on that face of the rotor" % tag)
		await shot("aim_failed_%s" % tag)
		return false
	await click(MOUSE_BUTTON_LEFT)
	await frames(6)
	var made := links_of(ThrusterLink.KIND).size() == before + 1
	note("    %s: clicked %s n=%s, %s" % [tag, hit["position"],
			hit.get("normal", Vector3.UP), "mounted" if made else "NOTHING MOUNTED"])
	return made


# =====================================================================
#  1. IT SPINS
# =====================================================================
func _t_it_spins() -> void:
	note("--- 1. it spins -----------------------------------------------------")
	if jets.size() != 2:
		check("a spinner to fire", false)
		return
	check("it is not turning to start with", bar.angular_velocity.length() < 0.2,
			"%.4f rad/s" % bar.angular_velocity.length())
	var p0 := bar.global_position

	await key(KEY_1, true)
	var t := 0.0
	var t_half := -1.0
	var shot_taken := false
	while t < 6.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		if t_half < 0.0 and absf(bar.angular_velocity.y) > 5.0:
			t_half = t
		if not shot_taken and t > 1.4:
			shot_taken = true
			await shot("spinning_up")
	var w := bar.angular_velocity
	note("    6 s on key %d: %.2f rad/s (%.2f rev/s), passed 5 rad/s at t=%.2f s"
			% [SPIN_SLOT, w.length(), w.length() / TAU, t_half])

	check("the number key spins it up", absf(w.y) > 3.0,
			"%.3f rad/s about the pin" % w.y)
	check("...and both jets are actually burning",
			(jets[0] as ThrusterLink).firing() and (jets[1] as ThrusterLink).firing())
	check("...promptly", t_half > 0.0 and t_half < 4.0, "%.2f s to 5 rad/s" % t_half)

	# ABOUT THE EXPECTED AXIS: the hinge's own vertical pin, not "roughly up".
	var ax := hinge.world_axis()
	var about := w.dot(ax)
	var off_axis := (w - ax * about).length()
	note("    spin axis: %.4f rad/s about the pin, %.4f rad/s off it"
			% [about, off_axis])
	check("it turns about the pin and nothing else",
			off_axis < absf(about) * 0.06, "%.4f of %.4f rad/s off axis"
					% [off_axis, absf(about)])
	# A COUPLE HAS NO NET FORCE, so the pivot must not have wandered.
	var moved := bar.global_position.distance_to(p0)
	check("...and the rotor stays on its post rather than driving off",
			moved < 0.06, "%.4f m of travel" % moved)
	await shot("spinning")


# =====================================================================
#  2. IT SUSTAINS IT
# =====================================================================
## "A sustained angular velocity" is the brief's word, and the difference between
## sustained and transient is measured, not asserted: the rate is sampled a
## second apart three times over and has to still be there.
func _t_sustained() -> void:
	note("--- 2. sustained ----------------------------------------------------")
	if jets.size() != 2:
		return
	var samples: Array[float] = []
	for i in 4:
		var t := 0.0
		while t < 1.5:
			await _tree.physics_frame
			t += 1.0 / 60.0
		samples.append(absf(bar.angular_velocity.y))
	note("    rate at 1.5 s intervals: %.2f, %.2f, %.2f, %.2f rad/s"
			% [samples[0], samples[1], samples[2], samples[3]])
	var lo: float = samples.min()
	var hi: float = samples.max()
	check("the spin is sustained, not a transient", lo > 3.0,
			"lowest sample %.3f rad/s" % lo)
	check("...and steady, not surging", hi - lo < maxf(hi * 0.12, 0.4),
			"%.3f to %.3f rad/s" % [lo, hi])
	note("    rotor tip speed: %.2f m/s" % (hi * 1.0))
	check("...and it is still level on its pin",
			rad_to_deg(bar.global_basis.y.angle_to(Vector3.UP)) < 6.0,
			"%.2f deg off level" % rad_to_deg(bar.global_basis.y.angle_to(Vector3.UP)))
	await key(KEY_1, false)


# =====================================================================
#  3. IT STOPS, AND IT IS STILL ASSEMBLED
# =====================================================================
func _t_stops_and_holds_together() -> void:
	note("--- 3. after the burn -----------------------------------------------")
	if jets.size() != 2:
		return
	var t := 0.0
	while t < 12.0 and absf(bar.angular_velocity.y) > 0.25:
		await _tree.physics_frame
		t += 1.0 / 60.0
	note("    coasted to a stop in %.1f s (%.3f rad/s left)"
			% [t, absf(bar.angular_velocity.y)])
	check("letting go of the key lets it wind down",
			absf(bar.angular_velocity.y) < 0.25, "%.4f rad/s after %.1f s"
					% [absf(bar.angular_velocity.y), t])
	check("...and neither jet is still burning",
			not (jets[0] as ThrusterLink).firing()
					and not (jets[1] as ThrusterLink).firing())

	check("the rotor is still there", is_instance_valid(bar))
	check("the hinge held", links_of("axis").size() == 1,
			"%d hinges" % links_of("axis").size())
	check("both thrusters are still on", links_of(ThrusterLink.KIND).size() == 2,
			"%d" % links_of(ThrusterLink.KIND).size())
	check("...and still welded to the rotor",
			WeldLink.root_of((jets[0] as ThrusterLink).body_a) == bar
					and WeldLink.root_of((jets[1] as ThrusterLink).body_a) == bar,
			"roots %s / %s" % [WeldLink.root_of((jets[0] as ThrusterLink).body_a),
					WeldLink.root_of((jets[1] as ThrusterLink).body_a)])
	check("the pivot has not walked off its post",
			Vector2(bar.global_position.x, bar.global_position.z).length() < 0.10,
			"%.4f m from the post's axis"
					% Vector2(bar.global_position.x, bar.global_position.z).length())
	check("...and it is still riding at the height it was built at",
			absf(bar.global_position.y - BAR_Y) < 0.05,
			"y=%.4f" % bar.global_position.y)

	await stand(Vector3(3.8, Yard.PLAZA_Y + 1.6, 3.8), bar.global_position)
	await shot("stopped")
	await clear_props()
