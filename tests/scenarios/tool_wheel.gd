extends ToolScenario
## THE WHEEL TOOL, driven the way a player drives it.
##
## Everything here goes through synthesized input: `]` to reach the tool, the
## mouse wheel to pick a bind slot, `-`/`=` to change the torque, a left click to
## place, and the number keys to drive. Nothing calls `primary_fire()` or
## `set_drive()` directly — if a binding is broken these checks fail, which is
## the only way a binding test is worth anything.
##
## The four-wheel cart lives in `contraption_cart.gd`, and so does the jitter
## measurement that a critic actually cares about, because the thing a critic
## watches is a cart ROLLING. What is proved HERE is the tool and the single
## wheel: that it lands on the face you clicked with its axle along that face's
## normal, that a number key spins it and another reverses it, that the torque
## setting is a real torque limit and not a label, that the hinge and the motor
## are steady both in the air and against the ground, and that removing either
## end takes the whole assembly with it.
##
## TWO RIGS, and the reason is worth knowing before changing either.
##   A. A crate FROZEN IN THE AIR. The wheel hangs off it in free space, so the
##      motor measurements (spin-up, top speed, torque) are the motor and
##      nothing else.
##   B. A crate frozen with its centre at exactly one wheel radius above the
##      plaza, so the wheel's tread rests on the concrete. Half the crate is
##      then buried, which costs nothing — static geometry does not collide with
##      static geometry — and it buys a wheel in real, constant ground contact
##      with nothing else in the scene moving, which is the only way to measure
##      contact jitter without a whole contraption sloshing about in the signal.

const SPIN_UP := 2.2          ## seconds of key-down before a spin is "settled"


func run() -> void:
	await boot()
	await _t1_on_the_belt()
	await _t2_placement()
	await _t3_the_key_drives_it()
	await _t4_torque_is_real()
	await _t5_no_jitter()
	await _t6_teardown()
	await _t7_who_takes_the_exception()
	note("tool_wheel complete")


# =====================================================================
#  helpers
# =====================================================================
func wheel_links() -> Array:
	return links_of(WheelLink.KIND)


## Bring a wheel to a genuine standstill before a timing measurement. A fixed
## `wait()` is not enough and the first version of test 4 was wrong because of
## it: the idle brake is a FRACTION of the drive torque, so lowering the torque
## for the weak-torque run also weakened the brake, and the "stationary" wheel
## was still turning at 5 rad/s when the clock started.
func brake_to_rest(link: WheelLink) -> void:
	var keep := link.torque
	link.torque = WheelLink.TORQUE_MAX
	var t := 0.0
	while t < 6.0 and absf(link.spin()) > 0.1:
		await _tree.physics_frame
		t += 1.0 / 60.0
	link.torque = keep
	await frames(2)


# =====================================================================
#  1. the tool is on the belt and says what it will do
# =====================================================================
func _t1_on_the_belt() -> void:
	note("--- 1. the belt -----------------------------------------------------")
	check("the belt carries the Wheel tool", tool_names().has("Wheel"),
			", ".join(PackedStringArray(tool_names())))
	var ok := await pick_tool("Wheel")
	check("] reaches it", ok, mount.active_name())
	await frames(3)
	check("the Multi-Tool is in your hands for it", device.device_visible())
	check("the device screen names it", device.screen_text().to_upper() == "WHEEL",
			device.screen_text())

	var t := mount.active() as WheelTool
	check("it defaults to key 1 forward, 2 reverse",
			t.slot == 1 and t.rev_slot() == 2, "%d / %d" % [t.slot, t.rev_slot()])
	check("the hint names both keys", t.tool_hint().contains("key 1 fwd / 2 rev"),
			t.tool_hint())
	# The mouse wheel is CLAIMED by this tool for the bind slot, so it must not
	# also cycle tools. Both halves of that are checked.
	var idx := mount.active_index()
	await scroll(true, 2)
	await frames(2)
	check("the mouse wheel picks the bind key", t.slot == 3, "slot %d" % t.slot)
	check("...and the reverse key follows it", t.rev_slot() == 4,
			"rev %d" % t.rev_slot())
	check("...and it does NOT cycle tools while it does",
			mount.active_index() == idx, "index %d" % mount.active_index())
	await scroll(false, 2)
	await frames(2)
	check("...and scrolls back down", t.slot == 1, "slot %d" % t.slot)

	# `-` / `=` reach the first setting, which for this tool is the torque.
	var torque0: float = t.torque
	await tap(KEY_EQUAL)
	await frames(2)
	check("= raises the torque", t.torque > torque0,
			"%.0f -> %.0f Nm" % [torque0, t.torque])
	await tap(KEY_MINUS)
	await frames(2)
	check("- lowers it again", is_equal_approx(t.torque, torque0),
			"%.0f Nm" % t.torque)
	check("the HUD shows the torque", _hud_shows_first_setting(t),
			mount.hud().shown_setting())


# =====================================================================
#  2. it lands on the face you clicked, pointing the way that face points
# =====================================================================
func _t2_placement() -> void:
	note("--- 2. placement (rig A: a crate frozen in the air) ------------------")
	await clear_props()
	var anchor := await place_frozen("prop_crate_wood",
			Vector3(0.0, Yard.PLAZA_Y + 1.6, 0.0))
	await frames(4)

	var t := mount.active() as WheelTool
	check("nothing is bound yet", bus() == null or bus().slot_map().is_empty(),
			"%s" % [bus().slot_map() if bus() != null else {}])

	var hit := await aim_face(anchor, Vector3.RIGHT)
	check("the crosshair is on the crate's +X face", not hit.is_empty())
	if hit.is_empty():
		return
	var normal: Vector3 = hit["normal"]
	var point: Vector3 = hit["position"]
	check("the ghost is drawn before the click", mount.ghost_visible())
	var ghost_x := mount.ghost_transform()
	await shot("ghost_on_face")

	await click(MOUSE_BUTTON_LEFT)
	await frames(6)

	var ws := entities("tool_wheel")
	check("a wheel entity was spawned", ws.size() == 1, "%d entities" % ws.size())
	check("a wheel link was made", wheel_links().size() == 1,
			"%d links" % wheel_links().size())
	if ws.is_empty() or wheel_links().is_empty():
		return
	var w: RigidBody3D = ws[0]
	var link: WheelLink = wheel_links()[0]

	check("the wheel is a real rigid body with an honest mass",
			w.mass > 25.0 and w.mass < 50.0, "%.2f kg" % w.mass)
	check("...and it is exactly where the ghost said it would be",
			ghost_x.origin.distance_to(w.global_position) < 0.03,
			"ghost %s vs wheel %s" % [ghost_x.origin, w.global_position])

	# THE AXLE IS THE NORMAL. This is the whole geometric claim of the tool.
	var axle_err := rad_to_deg(acos(clampf(absf(w.global_basis.x.dot(normal)), -1.0, 1.0)))
	check("the axle points along the face normal", axle_err < 1.5,
			"%.3f deg off" % axle_err)
	check("the wheel is bolted to the crate",
			link.body_b == anchor and link.body_a == w)
	var standoff := (w.global_position - point).dot(normal)
	check("it stands off the face by its own half-width and no more",
			standoff > 0.09 and standoff < 0.13, "%.4f m" % standoff)
	check("...and is centred on the point that was clicked",
			(w.global_position - point - normal * standoff).length() < 0.01,
			"%.5f m lateral" % (w.global_position - point - normal * standoff).length())

	# The binding, and the panel that shows it (hard rule 6).
	check("the wheel took the tool's bind keys",
			link.slot == t.slot and link.slot_back == t.rev_slot(),
			"link %d/%d, tool %d/%d" % [link.slot, link.slot_back, t.slot, t.rev_slot()])
	var b := bus()
	check("the binding bus knows about it", b != null and b.on_slot(1).size() == 1,
			"%s" % [b.slot_map() if b != null else {}])
	await frames(3)
	var rows := b.hud().rows()
	# READ OFF `BindHud.LABEL`, NOT OFF A LITERAL. This asked for "1 WHEEL" and
	# "WHEEL REV" in block capitals; the §8 font wave lowercased the panel at
	# 15:47 and this check did not go red until somebody re-ran the file eight
	# hours later, because its result file predated the change. The claim is
	# "the panel lists one wheel on the drive key and one on the reverse key",
	# and that is what it asks now.
	var l_fwd: String = String((BindHud.LABEL["wheel"] as Array)[0])
	var l_rev: String = String((BindHud.LABEL["wheel_rev"] as Array)[0])
	check("the binding panel lists the drive key and the reverse key",
			rows.size() == 2
					and String(rows[0]).to_lower().contains("1 " + l_fwd.to_lower())
					and String(rows[1]).to_lower().contains(l_rev.to_lower()),
			"%s  (labels %s / %s)" % [rows, l_fwd, l_rev])
	await shot("placed")


# =====================================================================
#  3. the number keys drive it, forward and back
# =====================================================================
func _t3_the_key_drives_it() -> void:
	note("--- 3. the keys -----------------------------------------------------")
	if wheel_links().is_empty():
		check("a wheel to drive", false)
		return
	var link: WheelLink = wheel_links()[0]
	check("it is not turning to start with", absf(link.spin()) < 0.2,
			"%.4f rad/s" % link.spin())

	await hold(KEY_5, 0.8)
	check("a key nothing is bound to does nothing", absf(link.spin()) < 0.2,
			"%.4f rad/s on key 5" % link.spin())

	await key(KEY_1, true)
	await wait(SPIN_UP)
	var fwd := link.spin()
	var panel_lit: bool = bus().hud().slot_lit(1)
	await shot("driving")
	await key(KEY_1, false)
	await frames(2)
	check("key 1 spins the wheel up", fwd > link.top_speed * 0.85,
			"%.3f rad/s of a %.1f target" % [fwd, link.top_speed])
	check("...toward the tool's top speed and not past it",
			fwd < link.top_speed * 1.06, "%.3f rad/s" % fwd)
	check("the binding panel lights the slot while it is driven", panel_lit)
	note("    rim speed at full drive: %.2f m/s" % (fwd * link.radius))

	await brake_to_rest(link)
	await key(KEY_2, true)
	await wait(SPIN_UP)
	var rev := link.spin()
	await key(KEY_2, false)
	check("key 2 spins it the other way", rev < -link.top_speed * 0.85,
			"%.3f rad/s" % rev)
	check("...at the same speed it goes forward",
			absf(absf(rev) - fwd) < link.top_speed * 0.08,
			"fwd %.3f, rev %.3f rad/s" % [fwd, rev])

	# Both at once is a standstill, which is the physically obvious answer.
	await brake_to_rest(link)
	await key(KEY_1, true)
	await key(KEY_2, true)
	await wait(1.2)
	var both := link.spin()
	await key(KEY_1, false)
	await key(KEY_2, false)
	check("holding forward and reverse together is a standstill", absf(both) < 0.5,
			"%.4f rad/s" % both)

	await brake_to_rest(link)
	check("letting go lets it stop", absf(link.spin()) < 0.2,
			"%.4f rad/s" % link.spin())
	check("the panel is dark again", not bus().hud().slot_lit(1))

	# Re-binding a live wheel: the panel must follow.
	link.set_slot(6, 7)
	await frames(3)
	check("a re-bound wheel moves slot on the panel",
			bus().on_slot(6).size() == 1 and bus().on_slot(1).is_empty(),
			"%s" % [bus().slot_map()])
	await key(KEY_6, true)
	await wait(1.4)
	var s6 := link.spin()
	await key(KEY_6, false)
	check("...and answers its new key", s6 > link.top_speed * 0.6,
			"%.3f rad/s" % s6)
	link.set_slot(1, 2)
	await brake_to_rest(link)


# =====================================================================
#  4. the torque setting is a torque limit, not a label
# =====================================================================
func _t4_torque_is_real() -> void:
	note("--- 4. torque -------------------------------------------------------")
	if wheel_links().is_empty():
		check("a wheel to drive", false)
		return
	var link: WheelLink = wheel_links()[0]
	var strong := await _spin_up_time(link, WheelLink.TORQUE_MAX)
	var weak := await _spin_up_time(link, WheelLink.TORQUE_MIN * 2.0)
	note("    time to half top speed: %.0f Nm -> %.3f s, %.0f Nm -> %.3f s"
			% [WheelLink.TORQUE_MAX, strong, WheelLink.TORQUE_MIN * 2.0, weak])
	# The wheel's polar inertia is about 1.4 kg m^2, so 40 Nm should take roughly
	# 1.4 * 8 / 40 = 0.28 s to reach half of a 16 rad/s top speed and 700 Nm
	# should take a couple of frames. A ratio under 4x means something other than
	# the torque limit is deciding the answer.
	check("more torque spins the wheel up faster", weak > strong * 4.0,
			"%.3f s vs %.3f s" % [weak, strong])
	link.torque = WheelLink.TORQUE_DEFAULT
	await brake_to_rest(link)


## Seconds of key-down before the wheel passes half its top speed, from rest.
func _spin_up_time(link: WheelLink, torque: float) -> float:
	await brake_to_rest(link)
	link.torque = torque
	await frames(2)
	var t := 0.0
	await key(KEY_1, true)
	while t < 6.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		if link.spin() > link.top_speed * 0.5:
			break
	await key(KEY_1, false)
	await frames(2)
	return t


# =====================================================================
#  5. IT DOES NOT JITTER
# =====================================================================
## Measured, not asserted. Rig A first (the hinge and the motor on their own),
## then rig B with the tread on the plaza (the same, plus a real contact).
func _t5_no_jitter() -> void:
	note("--- 5. jitter -------------------------------------------------------")
	if wheel_links().is_empty():
		check("a wheel to measure", false)
		return
	await _measure_ripple(wheel_links()[0], "in the air")

	note("    --- rig B: the same wheel with its tread on the plaza ---")
	await clear_props()
	await pick_tool("Wheel")
	# Centre at exactly one wheel radius above the plaza, so a wheel bolted to
	# the side face at that height rests its tread on the concrete. Half the
	# crate is buried; static does not collide with static, so it costs nothing.
	var anchor := await place_frozen("prop_crate_wood",
			Vector3(6.0, Yard.PLAZA_Y + 0.30, 0.0))
	var hit := await aim_face(anchor, Vector3.RIGHT, Yard.PLAZA_Y + 0.30)
	check("aimed at the seating height", not hit.is_empty())
	if hit.is_empty():
		return
	await click(MOUSE_BUTTON_LEFT)
	await frames(8)
	if wheel_links().is_empty():
		check("a second wheel went on", false)
		return
	var link: WheelLink = wheel_links()[0]
	var w := link.body_a as RigidBody3D
	check("the tread sits on the plaza",
			absf(w.global_position.y - link.radius - Yard.PLAZA_Y) < 0.02,
			"wheel centre y=%.4f, radius %.3f, plaza %.2f"
					% [w.global_position.y, link.radius, Yard.PLAZA_Y])
	await _measure_ripple(link, "on the plaza")
	await shot("steady")

	# And at rest it must PARK: a wheel that keeps its contact island awake for
	# ever is the failure NOTES.md records the props wave chasing.
	await wait(3.5)
	check("an idle wheel comes to rest", absf(link.spin()) < 0.06,
			"%.5f rad/s" % link.spin())


func _measure_ripple(link: WheelLink, where: String) -> void:
	var w := link.body_a as RigidBody3D
	await key(KEY_1, true)
	await wait(SPIN_UP)                   # skip the spin-up transient
	var y_lo := 1e9
	var y_hi := -1e9
	var s_lo := 1e9
	var s_hi := -1e9
	var lat := 0.0                        # sideways wander along the axle
	var p0 := w.global_position
	var axle := link.world_axle()
	for i in 150:                         # 2.5 s at 60 Hz
		await _tree.physics_frame
		var y := w.global_position.y
		y_lo = minf(y_lo, y)
		y_hi = maxf(y_hi, y)
		var s := link.spin()
		s_lo = minf(s_lo, s)
		s_hi = maxf(s_hi, s)
		lat = maxf(lat, absf((w.global_position - p0).dot(axle)))
	await key(KEY_1, false)

	var y_ripple := y_hi - y_lo
	var s_ripple := s_hi - s_lo
	note("    %s, 2.5 s driven: height ripple %.5f m, spin ripple %.4f rad/s "
			% [where, y_ripple, s_ripple]
			+ "(%.1f%% of %.1f), axial wander %.5f m"
			% [100.0 * s_ripple / maxf(link.top_speed, 0.01), link.top_speed, lat])
	# 2 mm is well under the 16 mm of tread the wheel has, so a wheel moving at
	# that amplitude is invisible; one moving visibly is an order of magnitude
	# past it.
	check("a driven wheel holds its height (%s)" % where, y_ripple < 0.002,
			"%.5f m of ripple" % y_ripple)
	check("...and its speed (%s)" % where, s_ripple < link.top_speed * 0.06,
			"%.4f rad/s of ripple" % s_ripple)
	check("...and does not walk along its own axle (%s)" % where, lat < 0.005,
			"%.5f m" % lat)


# =====================================================================
#  7. WHO TAKES THE WHEEL'S COLLISION EXCEPTION BACK
# =====================================================================
## The tunnelling wave fixed a cart that would not pull away by re-asserting
## `wheel.add_collision_exception_with(mount)` at the top of every physics frame,
## and said plainly in its handoff that it had never root-caused WHO removes it:
##
##     "I proved the joint-teardown mechanism accounts for the first loss, but
##      the per-frame re-assert is doing real work, so something is still taking
##      it back."
##
## A per-frame re-assert that is genuinely needed means an unknown system is
## fighting the tool, and that will bite something else later. So this section
## does not argue about it, it COUNTS it. `WheelLink` keeps `lost_frames`: the
## number of physics frames on which the exception was ALREADY GONE by the time
## `_physics_process()` ran — i.e. removed by somebody else since the last step —
## and `joint_rebuilds`, the number of times `_make_joint()` ran. Nothing else
## can see this: the removal happens between one physics frame and the next.
##
## Four windows, in the shipped configuration and then with the re-assert
## switched off, over a wheel that is idle, a wheel that is driven, and a mount
## that is frozen and thawed — which is the path `_make_joint()` actually takes.
const EXC_WINDOW := 180       ## physics frames per window (three seconds)


func _t7_who_takes_the_exception() -> void:
	note("--- 7. who takes the wheel's collision exception back ----------------")
	await clear_props()
	var anchor := await place_frozen("prop_crate_wood",
			Vector3(0.0, Yard.PLAZA_Y + 1.6, 0.0))
	await frames(4)
	await pick_tool("Wheel")
	var hit := await aim_face(anchor, Vector3.RIGHT)
	if hit.is_empty():
		check("7 a wheel could be placed for the exception probe", false, "no face")
		return
	await click(MOUSE_BUTTON_LEFT)
	await frames(6)
	if wheel_links().is_empty():
		check("7 a wheel link exists for the exception probe", false, "no link")
		return
	var link: WheelLink = wheel_links()[0]
	var wheel: RigidBody3D = link.body_a
	var mnt: RigidBody3D = link.mount_body()
	WheelLink.debug_probe = true
	check("7 the probe has a wheel and a mount", wheel != null and mnt != null,
			"wheel %s, mount %s" % [wheel, mnt])
	if wheel == null or mnt == null:
		return

	# --- window A: idle, shipped ------------------------------------------
	var a := await _exc_window(link, "idle, re-assert ON", false, false)
	# --- window B: driven, shipped ----------------------------------------
	var b := await _exc_window(link, "driven, re-assert ON", true, false)
	# --- window C: idle, re-assert OFF ------------------------------------
	var c := await _exc_window(link, "idle, re-assert OFF", false, true)
	# --- window D: the mount frozen and thawed, re-assert OFF -------------
	link.lost_frames = 0
	link.lost_first = -1
	var rb0 := link.joint_rebuilds
	WheelLink.debug_reassert = false
	wheel.add_collision_exception_with(mnt)
	await frames(4)
	GripBeam.set_frozen(_tree, mnt, false)
	await frames(30)
	GripBeam.set_frozen(_tree, mnt, true)
	await frames(30)
	var d := {"lost": link.lost_frames, "rebuilds": link.joint_rebuilds - rb0,
			"held": wheel.get_collision_exceptions().has(mnt), "frames": 64}
	WheelLink.debug_reassert = true
	await frames(4)
	WheelLink.debug_probe = false

	for row: Array in [["idle, re-assert ON", a], ["driven, re-assert ON", b],
			["idle, re-assert OFF", c], ["frozen+thawed, re-assert OFF", d]]:
		var r: Dictionary = row[1]
		note("    %-30s %3d of %3d frames found it already gone; %d joint rebuilds; exception held at the end: %s"
				% [row[0], r["lost"], r["frames"], r["rebuilds"], r["held"]])

	# THE ANSWER. If an idle wheel loses it on frames where NOTHING rebuilt the
	# joint, an unknown system is taking it; if the losses only ever land on the
	# frames after a rebuild, the joint teardown is the whole story and the
	# per-frame re-assert is a belt on a fixed brace.
	check("7 an IDLE wheel loses its exception only when its joint was rebuilt — "
			+ "nothing else in the game takes it",
			int(c["lost"]) <= int(c["rebuilds"]),
			"%d frames found it gone against %d joint rebuilds over %d frames, "
			% [c["lost"], c["rebuilds"], c["frames"]]
			+ "with the re-assert OFF")
	check("7 ...and a DRIVEN wheel does not lose it either",
			int(b["lost"]) <= int(b["rebuilds"]),
			"%d frames found it gone against %d joint rebuilds over %d frames"
			% [b["lost"], b["rebuilds"], b["frames"]])
	# ...and the one path that DOES take it back is the one the wave named.
	check("7 freezing and thawing the mount REBUILDS the joint, and that is what "
			+ "takes the exception back", int(d["rebuilds"]) > 0,
			"%d rebuilds over the freeze/thaw, %d frames found the exception gone, held at the end: %s"
			% [d["rebuilds"], d["lost"], d["held"]])
	check("7 the shipped re-assert puts it back on the very next step",
			wheel.get_collision_exceptions().has(mnt),
			"exception against %s present: %s"
			% [mnt.name, wheel.get_collision_exceptions().has(mnt)])
	await clear_props()


## One window of `EXC_WINDOW` physics frames. Returns how many of them found the
## exception already gone, and how many joint rebuilds happened in the same span.
func _exc_window(link: WheelLink, label: String, drive: bool,
		no_reassert: bool) -> Dictionary:
	var wheel := link.body_a as RigidBody3D
	var mnt := link.mount_body()
	WheelLink.debug_reassert = not no_reassert
	if wheel != null and mnt != null:
		wheel.add_collision_exception_with(mnt)
	await frames(4)
	link.lost_frames = 0
	link.lost_first = -1
	var rb0 := link.joint_rebuilds
	if drive:
		await key(link.slot, true)
	var n := 0
	while n < EXC_WINDOW:
		await _tree.physics_frame
		n += 1
	if drive:
		await key(link.slot, false)
	var out := {"lost": link.lost_frames, "rebuilds": link.joint_rebuilds - rb0,
			"held": wheel != null and mnt != null
			and wheel.get_collision_exceptions().has(mnt),
			"frames": EXC_WINDOW, "first": link.lost_first}
	WheelLink.debug_reassert = true
	await frames(2)
	return out


# =====================================================================
#  6. removing either end takes the assembly
# =====================================================================
func _t6_teardown() -> void:
	note("--- 6. teardown -----------------------------------------------------")
	if wheel_links().is_empty():
		check("a wheel to remove", false)
		return
	var link: WheelLink = wheel_links()[0]
	var w: RigidBody3D = link.body_a
	var anchor: RigidBody3D = link.body_b

	var ok := await pick_tool("Remover")
	check("cycled to the Remover", ok, mount.active_name())
	var got := await click_prop(w, 3.0)
	check("clicked the wheel", got)
	await frames(6)
	check("the Remover deletes a wheel", not is_instance_valid(w))
	check("...and its link goes with it", wheel_links().is_empty(),
			"%d links" % wheel_links().size())
	check("...and the binding panel empties", bus().slot_map().is_empty(),
			"%s" % [bus().slot_map()])

	# Now the other direction: remove the MOUNT, and the wheel must not be left
	# hanging in the air on a joint to nothing.
	await pick_tool("Wheel")
	var hit := await aim_face(anchor, Vector3.RIGHT, Yard.PLAZA_Y + 0.30)
	check("re-aimed at the crate", not hit.is_empty())
	if hit.is_empty():
		return
	await click(MOUSE_BUTTON_LEFT)
	await frames(6)
	check("a second wheel went on", wheel_links().size() == 1,
			"%d links" % wheel_links().size())
	if wheel_links().is_empty():
		return
	var w2: RigidBody3D = (wheel_links()[0] as WheelLink).body_a
	anchor.queue_free()
	await frames(10)
	check("removing the mount takes the wheel with it", not is_instance_valid(w2))
	check("...and the link", wheel_links().is_empty(),
			"%d links" % wheel_links().size())
	await clear_props()
