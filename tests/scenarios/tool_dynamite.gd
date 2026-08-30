extends ToolScenario
## THE DYNAMITE TOOL, driven the way a player drives it.
##
## The brief asks for "a placed charge, detonated on a key, real explosion impulse
## with distance falloff", and then names the three things it wants proved:
## **nearby props are thrown, distant ones less so, welds within the blast can
## break, and it looks like an explosion.** Those are tests 3, 4 and 5.
##
## ---------------------------------------------------------------------------
## THE RANGE, AND WHY IT IS FOUR CRATES IN A LINE
## ---------------------------------------------------------------------------
## A falloff is a CURVE, and a curve cannot be proved by one sample. Four
## identical crates are laid at 1.2, 2.6, 4.2 and 8.0 m from a charge with a 6 m
## radius, so the first three are inside it at falloffs of 0.64, 0.32 and 0.09
## and the fourth is outside it altogether. Identical crates, because comparing
## the throw of a barrel against the throw of a girder measures mass, not
## distance.
##
## THEY ARE ON FOUR DIFFERENT BEARINGS, not in a line, and that is not tidiness.
## A blast throws everything radially OUTWARD, so four crates on one bearing
## means the nearest one — the fastest — is fired straight down the line at the
## other three, and what test 4 would then measure is a game of billiards.
##
## What is checked is the ORDERING and the SHAPE, not four hard-coded distances:
## each crate must go further than the one behind it, the ratios must be within
## reach of `(1 - d/R)^2`, and the one outside the radius must not move at all.
##
## ---------------------------------------------------------------------------
## AND THE WELDS
## ---------------------------------------------------------------------------
## Two welded pairs: one close in, one out past the edge of the blast. The near
## one must let go and the far one must hold — a charge that breaks every weld in
## the yard is as useless as one that breaks none.

const CHARGE_SLOT := 5
const RADIUS := 6.0
const CRATE := "prop_crate_wood"
const SMALL := "prop_crate_wood_small"
## Ring distances. The fourth is outside RADIUS on purpose.
const D := [1.2, 2.6, 4.2, 8.0]
## ...on four different bearings, so nothing is thrown into anything else.
const POS := [Vector2(1.2, 0.0), Vector2(0.0, 2.6),
		Vector2(-4.2, 0.0), Vector2(0.0, -8.0)]

var charge: DynamiteLink
var crates: Array = []
var start: Array = []
## the near welded pair (inside the blast) and the far one (outside it)
var near_a: RigidBody3D
var near_b: RigidBody3D
var far_a: RigidBody3D
var far_b: RigidBody3D


func run() -> void:
	await boot()
	await _t1_on_the_belt()
	await _t2_planting()
	await _t3_the_bang()
	await _t4_falloff()
	await _t5_welds()
	await _t6_rmb_and_teardown()
	note("tool_dynamite complete")


func charges() -> Array:
	return links_of(DynamiteLink.KIND)


# =====================================================================
#  1. the tool is on the belt
# =====================================================================
func _t1_on_the_belt() -> void:
	note("--- 1. the belt -----------------------------------------------------")
	check("the belt carries the Dynamite", tool_names().has("Dynamite"),
			", ".join(PackedStringArray(tool_names())))
	var ok := await pick_tool("Dynamite")
	check("] reaches it", ok, mount.active_name())
	await frames(3)
	check("the device screen names it",
			device.screen_text().to_upper() == "DYNAMITE", device.screen_text())

	var t := mount.active() as DynamiteTool
	check("it will stick to the world as well as to a prop", t.allows_world())
	check("the hint says RMB blows them all", t.tool_hint().contains("RMB"),
			t.tool_hint())

	var idx := mount.active_index()
	await scroll(true, 4)
	await frames(2)
	check("the mouse wheel picks the key", t.slot == 5, "key %d" % t.slot)
	check("...and does NOT cycle tools while it does",
			mount.active_index() == idx, "index %d" % mount.active_index())

	# RADIUS is the first setting, so -/= reach it; the blast draws that radius
	# as a shock ring, which is how a player calibrates against the number.
	var r0: float = t.radius
	await tap(KEY_EQUAL)
	await frames(2)
	check("= raises the radius", t.radius > r0,
			"%.0f -> %.0f m" % [r0, t.radius])
	await tap(KEY_MINUS)
	await frames(2)
	check("- lowers it again", is_equal_approx(t.radius, r0), "%.0f m" % t.radius)
	check("the HUD shows the radius", _hud_shows_first_setting(t),
			mount.hud().shown_setting())


# =====================================================================
#  2. plant the charge and lay out the range
# =====================================================================
func _t2_planting() -> void:
	note("--- 2. planting -----------------------------------------------------")
	await clear_props()
	var t := mount.active() as DynamiteTool
	t.set_setting("radius", RADIUS)
	t.set_setting("slot", CHARGE_SLOT)
	await frames(2)

	# The charge goes on the PLAZA, which is static world geometry — the
	# canonical use, and the reason this tool does not require a prop.
	var spot := Vector3(0.0, Yard.PLAZA_Y, 0.0)
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 2.6), spot)
	var hit := mount.aim()
	check("the crosshair is on the plaza itself", not hit.is_empty()
			and SandboxTool.body_of_collider(hit.get("collider")) == null)
	check("the ghost is drawn", mount.ghost_visible())
	await click(MOUSE_BUTTON_LEFT)
	await frames(8)
	check("a charge was planted", charges().size() == 1, "%d" % charges().size())
	if charges().is_empty():
		return
	charge = charges()[0]
	check("...armed, on key %d" % CHARGE_SLOT,
			charge.armed() and charge.slot == CHARGE_SLOT,
			"armed=%s key=%d" % [charge.armed(), charge.slot])
	check("...and it stays where it was put", (charge.body_a as RigidBody3D).freeze)
	check("...and the binding panel has a row for it",
			bus().slot_map().has(CHARGE_SLOT), "%s" % [bus().slot_map()])
	check("...with the radius the tool was set to",
			is_equal_approx(charge.radius, RADIUS), "%.1f m" % charge.radius)

	# The range: four identical crates in a line, three inside the blast and one
	# outside it.
	for p in POS:
		crates.append(await place(CRATE, (p as Vector2).x, (p as Vector2).y))
	await settle(crates, 8.0)
	for c in crates:
		start.append((c as RigidBody3D).global_position)
	check("four crates are laid out along the range", crates.size() == 4)

	# TWO WELDED PAIRS OF SMALL CRATES, on the spare diagonal. Small ones on
	# purpose: `BREAK_IMPULSE` is per KILOGRAM of the lighter member, so a
	# 13.3 kg box is the "light bracket lets go" end of that rule and the pair of
	# them is the clearest demonstration of it.
	near_a = await place(SMALL, 2.0, 2.0)
	near_b = await place(SMALL, 2.5, 2.5)
	far_a = await place(SMALL, 0.0, -9.0)
	far_b = await place(SMALL, 0.0, -9.7)
	await pick_tool("Weld")
	check("the near pair is welded", await _weld(near_a, near_b))
	check("the far pair is welded", await _weld(far_a, far_b))
	check("two welds exist before the bang", constraints_of("weld") == 2,
			"%d" % constraints_of("weld"))
	var mid_near := (near_a.global_position + near_b.global_position) * 0.5
	var mid_far := (far_a.global_position + far_b.global_position) * 0.5
	note("    near weld midpoint %.2f m from the charge, far weld %.2f m"
			% [Vector3(0, Yard.PLAZA_Y, 0).distance_to(mid_near),
					Vector3(0, Yard.PLAZA_Y, 0).distance_to(mid_far)])
	check("...one inside the blast and one outside it",
			Vector3(0, Yard.PLAZA_Y, 0).distance_to(mid_near) < RADIUS
					and Vector3(0, Yard.PLAZA_Y, 0).distance_to(mid_far) > RADIUS)

	await pick_tool("Dynamite")
	await stand(Vector3(-7.5, Yard.PLAZA_Y + 1.6, 6.5), Vector3(2.0, 0.6, 0.0))
	await shot("the_range")


func _weld(a: RigidBody3D, b: RigidBody3D) -> bool:
	var before := constraints_of("weld")
	if not await click_prop(a, 3.6):
		return false
	if not await click_prop(b, 3.6):
		return false
	await frames(4)
	return constraints_of("weld") == before + 1


# =====================================================================
#  3. THE BANG — a number key, and it looks like an explosion
# =====================================================================
func _t3_the_bang() -> void:
	note("--- 3. the bang -----------------------------------------------------")
	if charge == null:
		check("a charge to fire", false)
		return
	var before := await grab_frame()
	var body := charge.body_a as Node3D
	var centre := body.global_position

	await key(KEY_5, true)
	await frames(3)
	var during := await grab_frame()
	await key(KEY_5, false)

	var still_armed := is_instance_valid(charge) and charge.armed()
	check("the number key detonates it", not still_armed,
			"armed=%s" % still_armed)
	var fx := _tree.get_nodes_in_group(ExplosionFx.GROUP)
	check("...and there is a fireball to look at", fx.size() >= 1,
			"%d effects" % fx.size())
	if fx.size() >= 1:
		check("...sized to the blast radius the tool was set to",
				is_equal_approx((fx[0] as ExplosionFx).radius, RADIUS),
				"%.1f m" % (fx[0] as ExplosionFx).radius)

	# IT LOOKS LIKE AN EXPLOSION, measured on real pixels: the frame goes
	# markedly hotter (§3's #ffb84a -> #f25c3d), and hard rule 4's ban on pure
	# white survives an effect that lives above glow_hdr_threshold 1.5.
	var hot := yellow_gain(before, during)
	var white := white_pixels(during)
	note("    the flash changed %d sampled pixels toward the fire hues; "
			% hot + "%d pure-white pixels" % white)
	check("the blast puts a real fireball on the screen", hot > 400,
			"%d pixels" % hot)
	check("...without breaking hard rule 4's ban on pure white", white == 0,
			"%d pure-white pixels" % white)
	await shot("detonation")

	await frames(4)
	check("the charge is consumed", charges().is_empty(),
			"%d charges left" % charges().size())
	check("...and its entity with it", entities("tool_dynamite").is_empty(),
			"%d entities" % entities("tool_dynamite").size())
	note("    charge was at %s" % centre)

	# Let everything land.
	await wait(1.0)
	await settle(crates, 12.0)
	await shot("after_the_blast")


# =====================================================================
#  4. FALLOFF: near props are thrown, distant ones less so
# =====================================================================
func _t4_falloff() -> void:
	note("--- 4. falloff ------------------------------------------------------")
	if crates.size() != 4:
		check("a range to measure", false)
		return
	var moved: Array[float] = []
	for i in crates.size():
		var c := crates[i] as RigidBody3D
		if not is_instance_valid(c):
			moved.append(-1.0)
			continue
		moved.append((c.global_position - (start[i] as Vector3)).length())
	for i in crates.size():
		note("    crate at %.1f m (falloff %.3f): thrown %.2f m"
				% [D[i], DynamiteLink.falloff(float(D[i]), RADIUS), moved[i]])

	check("the nearest crate is thrown a long way", moved[0] > 4.0,
			"%.2f m" % moved[0])
	check("the middle crate is thrown, but less", moved[1] > 0.5
			and moved[1] < moved[0], "%.2f m against %.2f m" % [moved[1], moved[0]])
	check("the far one inside the blast barely moves",
			moved[2] > 0.02 and moved[2] < moved[1],
			"%.2f m against %.2f m" % [moved[2], moved[1]])
	check("...and the one OUTSIDE the radius does not move at all",
			moved[3] < 0.02, "%.4f m" % moved[3])
	# The ordering is the claim; the shape is the evidence for it being a real
	# field and not three hand-placed numbers.
	check("the throw falls off monotonically with distance",
			moved[0] > moved[1] and moved[1] > moved[2] and moved[2] > moved[3],
			"%.2f > %.2f > %.2f > %.2f" % [moved[0], moved[1], moved[2], moved[3]])
	var ratio := moved[0] / maxf(moved[1], 0.001)
	var want := DynamiteLink.falloff(float(D[0]), RADIUS) \
			/ DynamiteLink.falloff(float(D[1]), RADIUS)
	note("    near/mid throw ratio %.2f against an impulse ratio of %.2f"
			% [ratio, want])
	check("...and steeply enough to read as a blast, not a breeze", ratio > 1.8,
			"%.2f x" % ratio)
	# A blast tumbles what it throws (SPIN_SHARE); a crate that slides without
	# turning reads as a shove.
	var turned := rad_to_deg((crates[0] as RigidBody3D).global_basis
			.get_rotation_quaternion().angle_to(Quaternion.IDENTITY))
	check("...and it tumbles what it throws", turned > 15.0,
			"%.1f deg of rotation on the nearest crate" % turned)
	# And nothing left the yard.
	var furthest := 0.0
	for c in crates:
		if is_instance_valid(c):
			furthest = maxf(furthest, Vector2((c as RigidBody3D).global_position.x,
					(c as RigidBody3D).global_position.z).length())
	check("nothing was launched out of the map", furthest < 60.0,
			"furthest crate %.1f m from the origin" % furthest)


# =====================================================================
#  5. WELDS INSIDE THE BLAST LET GO; WELDS OUTSIDE IT DO NOT
# =====================================================================
func _t5_welds() -> void:
	note("--- 5. welds --------------------------------------------------------")
	var near_broken := WeldLink.root_of(near_a) != WeldLink.root_of(near_b)
	var far_held := is_instance_valid(far_a) and is_instance_valid(far_b) \
			and WeldLink.root_of(far_a) == WeldLink.root_of(far_b)
	note("    welds left: %d" % constraints_of("weld"))
	check("a weld inside the blast lets go", near_broken,
			"near roots %s / %s" % [WeldLink.root_of(near_a),
					WeldLink.root_of(near_b)])
	check("...and the pieces are two independent bodies again",
			near_broken and not near_a.freeze and not near_b.freeze,
			"freeze %s / %s" % [near_a.freeze, near_b.freeze])
	check("a weld outside it holds", far_held, "%d welds left"
			% constraints_of("weld"))
	check("...so the blast does not just break every weld in the yard",
			constraints_of("weld") == 1, "%d welds" % constraints_of("weld"))
	check("...and the far pair was not moved either",
			Vector2(far_a.global_position.x,
					far_a.global_position.z + 9.0).length() < 0.05,
			"%s" % far_a.global_position)


# =====================================================================
#  6. RMB blows everything armed, and the Remover takes an unfired charge
# =====================================================================
func _t6_rmb_and_teardown() -> void:
	note("--- 6. rmb and teardown ---------------------------------------------")
	await clear_props()
	await pick_tool("Dynamite")
	var t := mount.active() as DynamiteTool
	t.set_setting("radius", 4.0)
	await frames(2)

	# Three charges in a row on the plaza, then one right mouse button.
	var planted := 0
	for x in [-3.0, 0.0, 3.0]:
		var spot := Vector3(float(x), Yard.PLAZA_Y, 0.0)
		await stand(Vector3(float(x), Yard.PLAZA_Y + 0.05, 2.4), spot)
		var before := charges().size()
		await click(MOUSE_BUTTON_LEFT)
		await frames(6)
		if charges().size() == before + 1:
			planted += 1
	check("three charges can be planted at once", planted == 3,
			"%d planted" % planted)
	check("...and all three are armed", charges().size() == 3,
			"%d" % charges().size())
	await stand(Vector3(0.0, Yard.PLAZA_Y + 1.6, 9.0), Vector3(0.0, 0.6, 0.0))
	await shot("three_charges")

	await click(MOUSE_BUTTON_RIGHT)
	await frames(6)
	check("rmb blows every armed charge at once", charges().is_empty(),
			"%d left" % charges().size())
	check("...and there is an effect for each", _tree.get_nodes_in_group(
			ExplosionFx.GROUP).size() >= 3,
			"%d effects" % _tree.get_nodes_in_group(ExplosionFx.GROUP).size())
	await shot("triple_detonation")
	await wait(2.6)

	# An UNFIRED charge must be removable, or a mis-placed charge is permanent.
	var spot := Vector3(0.0, Yard.PLAZA_Y, 0.0)
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 2.4), spot)
	await click(MOUSE_BUTTON_LEFT)
	await frames(6)
	check("a fresh charge is planted", charges().size() == 1,
			"%d" % charges().size())
	if charges().is_empty():
		return
	var live := charges()[0] as DynamiteLink
	var body := live.body_a as RigidBody3D
	await pick_tool("Remover")
	var got := await click_prop(body, 2.6)
	check("clicked the charge with the Remover", got)
	await frames(8)
	check("an unfired charge can be removed", not is_instance_valid(body))
	check("...without going off", _tree.get_nodes_in_group(
			ExplosionFx.GROUP).is_empty(),
			"%d effects" % _tree.get_nodes_in_group(ExplosionFx.GROUP).size())
	check("...and its row leaves the binding panel",
			not bus().slot_map().has(CHARGE_SLOT), "%s" % [bus().slot_map()])
	await clear_props()
