extends ToolScenario
## GRIP BEAM — SQUARING A PART TO THE MACHINE YOU ARE BUILDING (Ctrl+E).
##
## THE FAULT THIS EXISTS FOR, in the free-play session's own words: "you cannot
## align a part to the machine you are building. Shift+E snaps to the WORLD's 45
## degree grid, not to the thing under the crosshair — asked to square a girder
## to a cart that had been DRIVEN, it rounded it 19.2 degrees AWAY from square."
##
## So this file builds that exact machine, DRIVES it until it is parked at some
## arbitrary heading, and then tries to put a girder on it — twice, in the same
## launch, with the same girder and the same aim:
##
##     Shift+E   the old answer, measured, not remembered
##     Ctrl+E    the new one
##
## Both numbers are in the result file every run, which is what makes the bar
## below a measurement rather than a wish: if somebody ever quietly makes Ctrl+E
## round in world space, the two numbers become equal and section D fails.
##
## THE WORLD SNAP IS NOT ALLOWED TO CHANGE. Section B re-measures it against the
## same 0.25 degree tolerance `grip_rotate.gd` holds it to, because Ctrl+E is
## implemented by GENERALISING the world snap (`snap_basis_in(b, IDENTITY)` is
## `snap_basis(b)`) and a generalisation that breaks the special case is a
## rewrite.
##
## AND YOU HAVE TO BE ABLE TO SEE IT (hard rule 6). Section C proves the axis
## cross, the ghost and the hint line are really on the screen — the ghost by
## reading the transform the tool belt is drawing it at, and the cross by
## diffing two real captured frames of the same view.

const SNAP_TOL_DEG := 0.25          ## grip_rotate.gd's bar for the world snap
const SQUARE_TOL_DEG := 1.0         ## ...and ours, for square-to-a-prop
const PLAZA := 0.2                  ## Yard.PLAZA_Y
const RAIL_Y := 0.5
const DECK_Y := 0.6325
const RAIL_Z := 0.5
const WHEEL_X := 0.5

## The reference heading in section B. Deliberately nothing: not a multiple of
## 45, not a multiple of 5, and 26.3 degrees is far enough from a detent that a
## world snap cannot land on the right answer by accident.
const UGLY_YAW := 26.3

var deck: RigidBody3D
var rail_l: RigidBody3D
var rail_r: RigidBody3D
var wheels: Array = []
var _shift_vs_prop := 0.0           ## carried between sections for the summary
var _ctrl_vs_prop := 0.0
var _cart_shift := 0.0
var _cart_ctrl := 0.0


func run() -> void:
	await boot()
	await a_the_quantiser()
	await b_square_to_a_prop()
	await c_you_can_see_it()
	await d_the_cart_that_had_been_driven()
	await e_it_survives_a_regrab()
	await f_it_lands_where_you_pointed()
	await g_the_build_snap()
	_summary()
	note("grip_align complete")


# =====================================================================
#  A. the quantiser itself, in both frames
# =====================================================================
## No input, no physics — just the arithmetic Ctrl+E and Shift+E share, checked
## before anything is driven so a failure downstream can be read as a failure of
## the GESTURE rather than of the maths.
func a_the_quantiser() -> void:
	note("--- A. one quantiser, two frames -------------------------------------")

	# 1. The world snap is the reference case, unchanged.
	var ugly := Basis.from_euler(Vector3(deg_to_rad(13.7), deg_to_rad(61.4),
			deg_to_rad(-8.2)), EULER_ORDER_YXZ)
	var w1 := GripBeam.snap_basis(ugly)
	var w2 := GripBeam.snap_basis_in(ugly, Basis.IDENTITY)
	check("snap_basis_in(b, IDENTITY) IS the world snap — one code path",
			rad_to_deg(absf(w1.get_rotation_quaternion().angle_to(
					w2.get_rotation_quaternion()))) < 1e-3,
			"%.6f deg apart" % rad_to_deg(absf(w1.get_rotation_quaternion()
					.angle_to(w2.get_rotation_quaternion()))))

	# 2. A reference at an arbitrary heading. Rounding IN that frame lands
	#    square to it; rounding in the WORLD does not, and by how much is the
	#    whole complaint.
	var ref := Basis(Vector3.UP, deg_to_rad(UGLY_YAW))
	var in_ref := GripBeam.snap_basis_in(ugly, ref)
	var off_ref := GripBeam.out_of_square(in_ref, ref)
	var off_world_answer := GripBeam.out_of_square(w1, ref)
	note("    a %.1f deg reference: rounding IN it lands %.4f deg from square;"
			% [UGLY_YAW, off_ref])
	note("    rounding in the WORLD instead lands %.2f deg from square with it"
			% off_world_answer)
	check("rounding in a prop's frame lands EXACTLY square to that prop",
			off_ref < 1e-3, "%.6f deg" % off_ref)
	# THE CALIBRATION. Without this line the check above would still pass if
	# `snap_basis_in` ignored its reference and the reference happened to be
	# square already — so the run proves the reference is ugly enough to matter.
	check("...and the world snap really is the wrong answer for that prop",
			off_world_answer > 15.0, "%.2f deg out of square" % off_world_answer)

	# 3. It is still a 45 degree grid, just somebody else's. Rounding twice
	#    changes nothing, which is what "exact detent" means.
	var twice := GripBeam.snap_basis_in(in_ref, ref)
	check("...and it is a detent: rounding an already-square part is a no-op",
			GripBeam.out_of_square(twice, ref) < 1e-3
			and rad_to_deg(absf(twice.get_rotation_quaternion().angle_to(
					in_ref.get_rotation_quaternion()))) < 1e-3, "")


# =====================================================================
#  B. Ctrl+E against a prop parked at an ugly angle
# =====================================================================
func b_square_to_a_prop() -> void:
	note("--- B. Shift+E, then Ctrl+E, on the same girder ----------------------")
	await clear_props()
	# The reference: a chassis plate frozen at 26.3 degrees of yaw. Frozen, so
	# nothing about the measurement depends on it staying put.
	var mark := Vector3(0.0, PLAZA + 0.60, 0.0)
	var plate := Props.spawn("prop_chassis_plate_metal",
			Transform3D(Basis(Vector3.UP, deg_to_rad(UGLY_YAW)), mark))
	await frames(2)
	plate.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(UGLY_YAW)), mark)
	GripBeam.set_frozen(_tree, plate, true)
	await frames(4)
	var ref := plate.global_basis.orthonormalized()
	check("the reference plate is parked off the world grid",
			GripBeam.out_of_square(ref) > 15.0,
			"%.2f deg off the world's 45 deg grid" % GripBeam.out_of_square(ref))

	var girder := await place("prop_girder_metal_short", 3.6, 0.0)
	if not check("a girder to line up with it", girder != null):
		return

	# Pick it up and carry it over the plate.
	if not await _grab(girder, 3.4):
		return
	await _carry_over(mark + Vector3(0.0, 0.04, 0.0), girder)

	# --- the old answer, measured -------------------------------------------
	await _hold_snap(KEY_SHIFT)
	_shift_vs_prop = GripBeam.out_of_square(girder.global_basis, ref)
	var world_after_shift := GripBeam.out_of_square(girder.global_basis)
	note("    after Shift+E: %.4f deg from the WORLD grid, %.2f deg from square"
			% [world_after_shift, _shift_vs_prop])
	note("    with the plate")
	check("Shift+E still lands on EXACT multiples of 45 in the world",
			world_after_shift <= SNAP_TOL_DEG,
			"%.4f deg off the world grid" % world_after_shift)
	check("...and that is why it cannot square a part to a parked machine",
			_shift_vs_prop > 8.0,
			"%.2f deg out of square with the plate" % _shift_vs_prop)
	await shot("b01_shift_e_squares_to_the_world")

	# --- the new one --------------------------------------------------------
	await _carry_over(mark + Vector3(0.0, 0.04, 0.0), girder)
	var offered := await _hold_snap(KEY_CTRL)
	check("Ctrl offered the plate as the reference", offered == plate,
			"reference = %s" % [offered])
	_ctrl_vs_prop = GripBeam.out_of_square(girder.global_basis, ref)
	var world_after_ctrl := GripBeam.out_of_square(girder.global_basis)
	note("    after Ctrl+E: %.4f deg from square with the plate, %.2f deg from"
			% [_ctrl_vs_prop, world_after_ctrl])
	note("    the world grid")
	check("Ctrl+E squares the girder to the PLATE, not to the world",
			_ctrl_vs_prop <= SQUARE_TOL_DEG,
			"%.4f deg out of square (Shift+E managed %.2f)"
			% [_ctrl_vs_prop, _shift_vs_prop])
	check("...and it is genuinely a different answer from Shift+E's",
			absf(world_after_ctrl - world_after_shift) > 5.0,
			"world offset went %.2f -> %.2f deg"
			% [world_after_shift, world_after_ctrl])
	await shot("b02_ctrl_e_squares_to_the_plate")

	# --- pointing at nothing: Ctrl+E is Shift+E ------------------------------
	# The plaza is a StaticBody and not a prop, so there is no frame to borrow
	# and the honest fallback is the world's own — which the ground IS.
	await _look_away_from(plate, girder)
	check("with no prop under the crosshair there is no reference",
			beam.align_reference() == null,
			"%s" % [beam.align_reference()])
	await _hold_snap(KEY_CTRL)
	var world_no_ref := GripBeam.out_of_square(girder.global_basis)
	note("    Ctrl+E with nothing under the crosshair: %.4f deg from the world grid"
			% world_no_ref)
	check("...so Ctrl+E falls back to being Shift+E",
			world_no_ref <= SNAP_TOL_DEG, "%.4f deg" % world_no_ref)

	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(4)


# =====================================================================
#  C. you can see what you are about to do (hard rule 6)
# =====================================================================
func c_you_can_see_it() -> void:
	note("--- C. the axis cross, the ghost and the hint ------------------------")
	await clear_props()
	var mark := Vector3(0.0, PLAZA + 0.60, 0.0)
	var plate := Props.spawn("prop_chassis_plate_metal",
			Transform3D(Basis(Vector3.UP, deg_to_rad(UGLY_YAW)), mark))
	await frames(2)
	plate.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(UGLY_YAW)), mark)
	GripBeam.set_frozen(_tree, plate, true)
	await frames(4)
	var ref := plate.global_basis.orthonormalized()

	var girder := await place("prop_girder_metal_short", 3.6, 0.0)
	if not await _grab(girder, 3.4):
		return
	await _carry_over(mark + Vector3(0.0, 0.04, 0.0), girder)
	# Turn it somewhere ugly by hand first, so the ghost has something to show
	# that the prop itself is NOT already doing. Nudged in small passes until it
	# is genuinely BETWEEN detents: one big drag is not enough, because 130 px of
	# mouse at ROT_SENS is 44.7 degrees of yaw, i.e. almost exactly onto the next
	# detent — the first version of this rig turned the girder three quarters of
	# a right angle and left it 4.6 degrees from square.
	for i in 4:
		if GripBeam.out_of_square(girder.global_basis, ref) > 9.0:
			break
		await key(KEY_E, true)
		await look(Vector2(52.0, 34.0), 8)
		await key(KEY_E, false)
		await wait(0.9)
	# TWO IDLE FRAMES FIRST, as the calibration for the pixel test below: the
	# beam's own travelling hoops move every frame, so "the frame changed" only
	# means something measured against how much it changes on its own.
	var idle_a := await grab_frame()
	await frames(6)
	var before_frame := await grab_frame()
	var baseline := _pixels_changed(idle_a, before_frame)
	var before_ghost := mount.ghost_visible()
	var before_cross := beam.axis_cross_visible()

	# --- Ctrl alone: nothing moves, everything shows ------------------------
	var b0 := girder.global_basis.orthonormalized()
	await key(KEY_CTRL, true)
	await frames(8)
	var moved := rad_to_deg(absf(b0.get_rotation_quaternion().angle_to(
			girder.global_basis.orthonormalized().get_rotation_quaternion())))
	check("holding Ctrl on its own does not move the prop",
			moved < 2.0, "it turned %.2f deg" % moved)
	check("...it names the prop it would square to",
			beam.align_reference() == plate,
			"reference = %s" % [beam.align_reference()])
	var hint := beam.tool_hint()
	var disp := String(Props.prop_meta("prop_chassis_plate_metal")
			.get("display_name", ""))
	check("...on the hint line, by the name the spawn menu uses",
			hint.findn("Ctrl+E") >= 0 and disp != "" and hint.findn(disp) >= 0,
			"the hint reads: %s" % hint)
	var hud := mount.hud()
	check("...and that line is really on the screen, not only in the code",
			hud != null and hud.shown_hint().findn(disp) >= 0,
			hud.shown_hint() if hud != null else "no hud")

	check("...the axis cross is drawn on it: three arms",
			beam.axis_cross_visible() == 3,
			"%d arms (was %d before Ctrl)" % [beam.axis_cross_visible(), before_cross])
	check("...and the §3 ghost is up", mount.ghost_visible(),
			"was %s before Ctrl" % before_ghost)

	# THE GHOST IS A PROMISE, NOT AN ILLUSTRATION. It has to be square to the
	# plate — i.e. showing the answer — while the prop in your hands still is
	# not, or it is decoration.
	var gb := mount.ghost_transform().basis.orthonormalized()
	var ghost_off := GripBeam.out_of_square(gb, ref)
	var real_off := GripBeam.out_of_square(girder.global_basis, ref)
	note("    the ghost is %.4f deg from square with the plate; the girder in"
			% ghost_off)
	note("    the beam is still %.2f deg off" % real_off)
	check("the ghost shows the RESULT: square to the plate before you commit",
			ghost_off <= SQUARE_TOL_DEG, "%.4f deg" % ghost_off)
	check("...and the prop itself is demonstrably not there yet",
			real_off > 8.0, "%.2f deg" % real_off)
	await shot("c01_ctrl_held_cross_and_ghost")

	# --- and it is in the PIXELS, not only in the node tree -----------------
	var after_frame := await grab_frame()
	var changed := _pixels_changed(before_frame, after_frame)
	note("    holding Ctrl changed %d sampled pixels of the same view;" % changed)
	note("    the beam's own animation changes %d on its own" % baseline)
	check("holding Ctrl visibly changes the frame (hard rule 6)",
			changed > 1500 and changed > baseline * 3,
			"%d sampled pixels changed against a %d-pixel idle baseline"
			% [changed, baseline])
	check("...and it adds no pure white (hard rule 4)",
			white_pixels(after_frame) == 0,
			"%d pure-white pixels" % white_pixels(after_frame))

	# --- letting go puts it all away ---------------------------------------
	await key(KEY_CTRL, false)
	await frames(6)
	check("letting Ctrl go puts the cross away",
			beam.axis_cross_visible() == 0,
			"%d arms still drawn" % beam.axis_cross_visible())
	check("...and the ghost with it", not mount.ghost_visible(), "")
	check("...and the hint goes back to naming the keys",
			beam.tool_hint().findn("Ctrl+E") >= 0
			and beam.tool_hint().findn("Shift+E") >= 0,
			beam.tool_hint())

	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(4)


# =====================================================================
#  D. THE CASE THAT FAILED: a cart that has been driven
# =====================================================================
func d_the_cart_that_had_been_driven() -> void:
	note("--- D. the cart from the manual, driven, then built on ---------------")
	await clear_props()
	if not await _build_cart():
		return

	# DRIVE IT. This is the whole point: a cart on the plaza at boot is square
	# with the world and the fault is invisible. Pivot on 1+4, then run forward,
	# and it comes to rest wherever it comes to rest.
	#
	# ...AND THEN KEEP NUDGING IT UNTIL IT REALLY IS ASKEW. Where a driven cart
	# stops is chaotic — it is decided by four tyres on a friction circle, which
	# NOTES records this machine sitting on the cliff of — so "it came to rest
	# somewhere arbitrary" is a hope, not a fact. It was a hope that held for
	# several waves and then stopped: the animation wave put eleven more bodies
	# in the world (the player's avatar) and this drive started ending 1.89 deg
	# off the 45 degree grid instead of 15.17, which failed the precondition
	# below and took the Shift+E calibration with it. Nothing about the TOOL
	# changed — Ctrl+E on the same cart still lands 0.0396 deg — so the fix is to
	# make the setup guarantee what it was previously assuming. Short extra
	# pivots, until the heading is clear of the bar with margin.
	#
	# Neither check below is weakened by this; they are asked of a cart that is
	# now GUARANTEED to be at an arbitrary heading rather than one that happened
	# to be.
	await _hold_keys([KEY_1, KEY_4], 2.2)
	await _hold_keys([KEY_1, KEY_3], 1.4)
	await settle([deck], 6.0)
	var off_world := GripBeam.out_of_square(deck.global_basis.orthonormalized())
	var nudges := 0
	while off_world <= 8.0 and nudges < 8:
		await _hold_keys([KEY_1, KEY_4], 0.40)
		await settle([deck], 5.0)
		off_world = GripBeam.out_of_square(deck.global_basis.orthonormalized())
		nudges += 1
	var ref := deck.global_basis.orthonormalized()
	if nudges > 0:
		note("    it stopped near the grid, so it was pivoted %d more time(s)"
				% nudges)
	note("    the cart came to rest %.2f deg off the world's own 45 deg grid"
			% off_world)
	# If it happened to stop square with the world this test proves nothing, so
	# say so rather than passing quietly.
	check("the driven cart really is parked at an arbitrary heading",
			off_world > 6.0, "%.2f deg off the world grid" % off_world)
	await shot("d01_cart_parked_askew")

	# --- carry a girder up to it -------------------------------------------
	var nose := deck.global_position + Vector3.UP * 0.04
	var girder := await place("prop_girder_metal_short",
			deck.global_position.x + 4.5, deck.global_position.z + 3.5)
	if not check("a girder to weld across its nose", girder != null):
		return
	if not await _grab(girder, 3.6):
		return
	await _carry_over(nose, girder)
	if not check("the girder is in the beam over the cart", beam.held_body() == girder):
		return

	# --- Shift+E: reproduce the 19.2 degrees --------------------------------
	await _hold_snap(KEY_SHIFT)
	_cart_shift = GripBeam.out_of_square(girder.global_basis, ref)
	note("    Shift+E on a driven cart: %.2f deg out of square with it"
			% _cart_shift)
	check("Shift+E cannot square a part to a cart that has been driven",
			_cart_shift > 5.0,
			"%.2f deg out of square — this is the reported fault" % _cart_shift)
	await shot("d02_shift_e_on_the_driven_cart")

	# --- Ctrl+E: the fix ----------------------------------------------------
	# Aim has to be back on the cart for the reference ray to find it.
	await _carry_over(deck.global_position + Vector3.UP * 0.04, girder)
	# A frame of the cross ON THE CART before it is performed - the reader of
	# this scenario's shots wants to see what the player sees at the moment of
	# the decision, not only the result.
	await key(KEY_CTRL, true)
	await frames(8)
	await shot("d03_ctrl_held_over_the_cart")
	await key(KEY_CTRL, false)
	await frames(4)
	var offered := await _hold_snap(KEY_CTRL)
	check("Ctrl offers the cart as the reference", _is_cart(offered),
			"reference = %s" % [offered])
	_cart_ctrl = GripBeam.out_of_square(girder.global_basis, ref)
	note("    Ctrl+E on the same cart, same girder, same aim: %.4f deg"
			% _cart_ctrl)
	check("CTRL+E SQUARES THE GIRDER TO THE DRIVEN CART",
			_cart_ctrl <= SQUARE_TOL_DEG,
			"%.4f deg out of square, against Shift+E's %.2f deg on the same run"
			% [_cart_ctrl, _cart_shift])
	await shot("d04_ctrl_e_on_the_driven_cart")

	# --- and it is still square once it is pinned there ---------------------
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await frames(2)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(10)
	var pinned := GripBeam.out_of_square(girder.global_basis, ref)
	check("...and the freeze does not knock it off square",
			GripBeam.is_frozen(girder) and pinned <= SQUARE_TOL_DEG,
			"frozen=%s, %.4f deg out of square"
			% [GripBeam.is_frozen(girder), pinned])

	# --- welding it on is the thing the player actually wanted --------------
	if await pick_tool("Weld"):
		var before := constraints_of("weld")
		var ok := await click_prop(girder, 4.2)
		ok = ok and await click_prop(deck, 4.6)
		await frames(6)
		check("and it welds onto the cart as one more member",
				constraints_of("weld") == before + 1,
				"%d -> %d welds" % [before, constraints_of("weld")])
		await pick_tool("Grip Beam")
		if await aim_from_ring(deck, 4.4):
			await tap(KEY_R)
		await frames(6)
		await settle([deck], 6.0)
		var after_drive := GripBeam.out_of_square(
				girder.global_basis, deck.global_basis.orthonormalized())
		check("...and it is STILL square to the cart after it is let go",
				after_drive <= SQUARE_TOL_DEG + 1.0,
				"%.4f deg" % after_drive)
		await shot("d05_girder_welded_square")


# =====================================================================
#  E. the alignment survives being put down and picked up again
# =====================================================================
## The ALIGNED_META argument, one frame wider. A prop squared to a CART is not
## on the world's grid, so a re-latch that measured it against the world would
## find it ~19 degrees out, drop the flag and hand the prop back to the
## camera-relative carry — reintroducing the exact fault Ctrl+E fixes, one
## re-grab later. The reference frame is stamped on the prop beside the flag.
func e_it_survives_a_regrab() -> void:
	note("--- E. squared, dropped, picked up again -----------------------------")
	await clear_props()
	var mark := Vector3(0.0, PLAZA + 0.70, 0.0)
	var plate := Props.spawn("prop_chassis_plate_metal",
			Transform3D(Basis(Vector3.UP, deg_to_rad(UGLY_YAW)), mark))
	await frames(2)
	plate.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(UGLY_YAW)), mark)
	GripBeam.set_frozen(_tree, plate, true)
	await frames(4)
	var ref := plate.global_basis.orthonormalized()

	var girder := await place("prop_girder_metal_short", 3.6, 0.0)
	if not await _grab(girder, 3.4):
		return
	await _carry_over(mark + Vector3(0.0, 0.04, 0.0), girder)
	await _hold_snap(KEY_CTRL)
	var squared := GripBeam.out_of_square(girder.global_basis, ref)
	if not check("squared to the plate to start with", squared <= SQUARE_TOL_DEG,
			"%.4f deg" % squared):
		return
	check("the prop carries the frame it was squared in",
			GripBeam.is_aligned(girder)
			and GripBeam.out_of_square(GripBeam.align_ref_of(girder), ref) < 1.0,
			"aligned=%s" % GripBeam.is_aligned(girder))

	# Freeze it, thaw it, pick it up again, and then look around like a player.
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await frames(2)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(8)
	if not await _grab(girder, 3.4):
		return
	await look(Vector2(340.0, -60.0), 14)
	await wait(1.2)
	var after := GripBeam.out_of_square(girder.global_basis, ref)
	note("    after a freeze, a re-grab and 60+ deg of looking around: %.4f deg"
			% after)
	check("a part squared to a machine STAYS squared to it across a re-grab",
			after <= SQUARE_TOL_DEG + 1.0, "%.4f deg out of square" % after)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(4)


# =====================================================================
#  F. it lands where you pointed
# =====================================================================
## The other half of the free-play complaint: "the beam sets a part down 0.05 to
## 0.20 m from where you were pointing". It does, because it is a lagging spring
## and the freeze used to pin the LAG in as well. The freeze now closes it, and
## the measurement below is honest about both ends — the residual the beam was
## carrying at the instant the button went down, and the miss that was left
## afterwards.
func f_it_lands_where_you_pointed() -> void:
	note("--- F. the placement residual ----------------------------------------")
	await clear_props()
	var girder := await place("prop_girder_metal_short", 0.0, 0.0)
	if not await _grab(girder, 3.4):
		return
	# Swing it about so the spring is genuinely behind, then hold still for a
	# beat — which is what a hand does — and freeze.
	# NO SETTLING FIRST. The residual this closes is the one a player has at the
	# instant they press the button, in the middle of moving the prop into
	# place — let the spring converge and there is nothing left to measure.
	# The wait is on the RESIDUAL rather than on a frame count, and it is bounded
	# at both ends on purpose: PLACE_SNAP_MAX is 0.50 m, so a run that pressed
	# the button while the girder was still a metre behind would be measuring the
	# FENCE (correctly refusing) and reporting it as a failure to place.
	await look(Vector2(300.0, -150.0), 8)
	var want := beam.target_transform()
	var lag := 9.9
	for i in 90:
		await _tree.physics_frame
		want = beam.target_transform()
		lag = girder.global_position.distance_to(want.origin)
		if lag <= 0.35:
			break
	var lag_deg := rad_to_deg(absf(girder.global_basis.orthonormalized()
			.get_rotation_quaternion().angle_to(
					want.basis.get_rotation_quaternion())))
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await frames(2)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(8)
	want = beam.target_transform()
	var miss := girder.global_position.distance_to(want.origin)
	var corr := beam.last_place_correction()
	note("    the beam was %.4f m and %.2f deg behind when RMB went down"
			% [lag, lag_deg])
	note("    the freeze closed %.4f m and %.2f deg; the girder ended %.4f m"
			% [corr.x, corr.y, miss])
	note("    from where the tool was pointing")
	check("a freeze in mid-air pins the prop where the beam was POINTING",
			miss < 0.02, "%.4f m from the target (the lag was %.4f m)"
			% [miss, lag])
	# THE CALIBRATION: if the lag were already tiny, the check above would pass
	# with the correction disabled. This run proves there was something to close.
	check("...and there really was a residual to close on this run",
			corr.x > 0.02,
			"the freeze closed %.4f m (the sampled lag was %.4f m)" % [corr.x, lag])
	await shot("f01_frozen_on_the_mark")

	# --- the fence: a prop that is RESTING is left exactly where it rests ---
	# The beam is still asking for a point the ground will not let it reach, so
	# a correction here would shove the prop into the concrete.
	await clear_props()
	var crate := await place("prop_crate_wood", 0.0, 0.0)
	if not await _grab(crate, 3.2):
		return
	player.look_at_point(crate.global_position - Vector3(0.0, 0.6, 0.0))
	await wait(1.2)
	var touching: int = crate.get_contact_count()
	var p0 := crate.global_position
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await frames(2)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(8)
	var jump := p0.distance_to(crate.global_position)
	var corr2 := beam.last_place_correction()
	note("    a crate held down onto the plaza: %d contacts, freeze moved it %.4f m"
			% [touching, jump])
	check("a prop resting on something is frozen exactly where it rests",
			corr2.x == 0.0 and jump < 0.01,
			"%d contacts, correction %.4f m, moved %.4f m"
			% [touching, corr2.x, jump])
	check("...and the fence is the CONTACT, so it really was touching",
			touching > 0, "%d contacts" % touching)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(4)


# =====================================================================
#  G. THE BUILD SNAP (G) — the POSITIONAL half of the same gesture
# =====================================================================
## Ctrl+E squares a part's ROTATION. Nothing squared its POSITION, so a wall
## landed a few centimetres out and the builder was left nudging — which is the
## difference between building a house and stacking boxes. `G` is that half.
##
## Everything below is driven through the real key and the real mouse, and every
## number is measured off the running game. The three things it has to be are
## checked in order: OFF by default and off again on one press; VISIBLE before
## you commit (hard rule 6); and EXACT when you commit.
func g_the_build_snap() -> void:
	note("--- G. the build snap ------------------------------------------------")
	await clear_props()
	check("the build snap is OFF until somebody asks for it",
			not beam.place_snapping(), "")

	# --- 1. flush against the face you are pointing at ----------------------
	# A floor deck, frozen on the plaza. Then a wall panel, carried up to it.
	var deck := await _pin_at("prop_build_floor",
			Vector3(0.0, Yard.PLAZA_Y + 0.125, 0.0))
	var wall := await place("prop_build_wall", 4.0, 3.0)
	if not check("a deck to build on and a wall to stand on it",
			deck != null and wall != null):
		return
	if not await _grab(wall, 4.0):
		return
	# FREEHAND FIRST, as the calibration: the same carry, the same aim, with the
	# snap off. Whatever this measures is what the player had before.
	await _carry_over(deck.global_position + Vector3(0.0, 0.02, 0.0), wall, 4.2)
	var free_target := beam.target_transform()
	var free_off := _off_lattice(free_target.origin)
	await tap(KEY_G)
	await frames(2)
	check("G turns it on", beam.place_snapping(), "")
	# THE GHOST IS SAMPLED WHILE THE PIECE IS STILL TRAVELLING, which is the
	# whole of "visible BEFORE you commit". The snap moves the TARGET and the
	# ordinary spring carries the piece to it, so there is a real second or so in
	# which the answer is drawn and the prop is not there yet — and that is the
	# moment hard rule 6 is about. Once the piece has arrived the ghost is
	# dropped on purpose (GripBeam.SNAP_GHOST_MIN): the prop IS the answer then,
	# and two copies of one mesh in one place is z-fighting, not information.
	var ghost_seen := false
	var ghost_ok := false
	var travel := 0.0
	for i in 30:
		await _tree.physics_frame
		if mount.ghost_visible():
			ghost_seen = true
			var t := beam.target_transform()
			travel = maxf(travel, wall.global_position.distance_to(t.origin))
			if mount.ghost_transform().origin.distance_to(t.origin) < 0.05:
				ghost_ok = true
	await frames(20)
	var snap_target := beam.target_transform()
	check("...and it offers the deck as what the piece lands against",
			beam.snap_reference() == deck and beam.snap_kind() == "face",
			"reference=%s kind=%s" % [beam.snap_reference(), beam.snap_kind()])
	note("    freehand the beam was asking for %s (%.4f m off the 0.25 m grid);"
			% [free_target.origin, free_off])
	note("    with the snap on it asks for %s" % [snap_target.origin])
	check("the snap really MOVED the target — it is not a no-op",
			snap_target.origin.distance_to(free_target.origin) > 0.01,
			"%.4f m" % snap_target.origin.distance_to(free_target.origin))

	# --- 2. you can see it before you commit (hard rule 6) ------------------
	check("the §3 ghost is up while the piece rides to the placement",
			ghost_seen, "the piece was up to %.3f m from its placement" % travel)
	check("...and the ghost IS the placement, not an illustration",
			ghost_ok, "ghost at %s, target %s"
			% [mount.ghost_transform().origin, snap_target.origin])
	check("...and it is dropped once the piece has arrived, so there are never "
			+ "two of it", not mount.ghost_visible()
			and wall.global_position.distance_to(snap_target.origin)
					<= GripBeam.SNAP_GHOST_MIN,
			"ghost=%s, %.4f m short" % [mount.ghost_visible(),
			wall.global_position.distance_to(snap_target.origin)])
	check("...the orange axis cross stands on what it would land against",
			beam.axis_cross_visible() == 3,
			"%d arms" % beam.axis_cross_visible())
	var hint := beam.tool_hint()
	var g_name := KeyNames.code_name(GripBeam.KEY_SNAP_PLACE)
	check("...and the hint line says the mode is on and how to leave it",
			hint.findn("snap") >= 0 and hint.findn(g_name) >= 0, hint)
	var hud := mount.hud()
	check("...and that line is really on the screen",
			hud != null and hud.shown_hint().findn("snap") >= 0,
			hud.shown_hint() if hud != null else "no hud")
	await shot("g01_build_snap_ghost_on_the_deck")

	# --- 3. and it is EXACT when you commit ---------------------------------
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await frames(2)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(10)
	var gap := _face_gap(wall, deck, Vector3.UP)
	note("    the wall's foot ended %.5f m off the deck's top face" % gap)
	check("A WALL SET DOWN ON A DECK LANDS FLUSH", absf(gap) <= 0.006,
			"%.5f m of gap" % gap)
	check("...square to it as well", GripBeam.out_of_square(wall.global_basis,
			deck.global_basis.orthonormalized()) <= SQUARE_TOL_DEG,
			"%.4f deg" % GripBeam.out_of_square(wall.global_basis,
					deck.global_basis.orthonormalized()))
	# ...AND ITS EDGES ARE ON THE DECK'S EDGES. The whole point of anchoring the
	# lattice at the reference's own edges rather than at its centre.
	var edge := _edge_error(wall, deck)
	check("...and its footprint is on the deck's own 0.25 m edge lattice",
			edge <= 0.006, "worst edge %.5f m off a lattice line" % edge)
	await shot("g02_the_wall_is_on_the_deck")

	# --- 4. one press and you have freehand back ----------------------------
	await tap(KEY_G)
	await frames(6)
	check("G turns it off again", not beam.place_snapping(), "")
	var crate := await place("prop_crate_wood", 3.0, -3.0)
	if await _grab(crate, 3.0):
		await look(Vector2(37.0, 11.0), 6)
		await frames(20)
		check("...and the beam is asking for an un-quantised place again",
				beam.snap_kind() == "",
				"kind=%s" % beam.snap_kind())
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await frames(4)


## Spawn frozen at an exact transform — the deck this section builds on.
func _pin_at(id: String, at: Vector3) -> RigidBody3D:
	var b := Props.spawn(id, Transform3D(Basis.IDENTITY, at))
	await frames(2)
	b.linear_velocity = Vector3.ZERO
	b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	b.freeze = true
	b.set_meta("gripbeam_frozen", true)
	b.global_transform = Transform3D(Basis.IDENTITY, at)
	await frames(2)
	return b


## How far a point is from the nearest 0.25 m lattice line, worst axis.
static func _off_lattice(p: Vector3) -> float:
	var w := 0.0
	for i in 3:
		w = maxf(w, absf(p[i] / 0.25 - roundf(p[i] / 0.25)) * 0.25)
	return w


## The gap between `a`'s near face and `b`'s far face along `axis` — zero is
## flush, positive a gap, negative an overlap.
static func _face_gap(a: RigidBody3D, b: RigidBody3D, axis: Vector3) -> float:
	var ea := _half_along(a, axis)
	var eb := _half_along(b, axis)
	return (a.global_position.dot(axis) - ea) - (b.global_position.dot(axis) + eb)


static func _half_along(b: RigidBody3D, axis: Vector3) -> float:
	var s := _size_of(b)
	var g := b.global_basis
	return absf(g.x.dot(axis)) * s.x * 0.5 + absf(g.y.dot(axis)) * s.y * 0.5 \
			+ absf(g.z.dot(axis)) * s.z * 0.5


static func _size_of(b: Node) -> Vector3:
	if b.has_meta("prop_meta"):
		var pm: Variant = b.get_meta("prop_meta")
		if pm is Dictionary and (pm as Dictionary).has("size"):
			var s: Array = (pm as Dictionary)["size"]
			return Vector3(s[0], s[1], s[2])
	return Vector3.ONE


## The worst distance, over the held piece's four horizontal edges, from the
## nearest 0.25 m line measured OFF THE REFERENCE'S OWN EDGES.
static func _edge_error(held: RigidBody3D, ref: RigidBody3D) -> float:
	var hs := _size_of(held)
	var rs := _size_of(ref)
	var worst := 0.0
	for ax in [Vector3.RIGHT, Vector3.BACK]:
		var rh := _half_along(ref, ax)
		var hh := _half_along(held, ax)
		var d := (held.global_position - ref.global_position).dot(ax)
		for e in [d - hh + rh, d + hh - rh]:
			worst = maxf(worst, absf(e / 0.25 - roundf(e / 0.25)) * 0.25)
	return worst


func _summary() -> void:
	note("=====================================================================")
	note("  out of square with the thing you are building on, same run:")
	note("    a plate parked at %.1f deg:  Shift+E %.2f deg -> Ctrl+E %.4f deg"
			% [UGLY_YAW, _shift_vs_prop, _ctrl_vs_prop])
	note("    a cart that had been DRIVEN: Shift+E %.2f deg -> Ctrl+E %.4f deg"
			% [_cart_shift, _cart_ctrl])
	note("=====================================================================")


# =====================================================================
#  plumbing
# =====================================================================
## Grab a prop the way a player does: walk round it until the crosshair is
## demonstrably on it, then hold the left mouse button.
func _grab(prop: RigidBody3D, radius: float) -> bool:
	if not await aim_from_ring(prop, radius):
		check("could not find a viewpoint on %s" % prop.name, false, "")
		return false
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	if beam.held_body() != prop:
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await frames(2)
		check("the beam latched %s" % prop.name, false, "")
		return false
	return true


## CARRY THE HELD PROP UP TO A POINT ON ANOTHER PROP, and this is the gesture
## the whole feature is about rather than a convenience: you point AT the thing
## you want to line up with, and the prop in your hands rides the beam a little
## short of it. The mouse wheel is what sets "a little short" — `GAP` metres of
## clearance — so the reference ray goes past what you are carrying and lands on
## what you are building on.
##
## The first version of this file aimed at a point in the AIR above the
## reference, which is how you would hold something over a table, and the
## reference ray then flew over the table and hit the sky: `align_reference()`
## came back null on every one of six checks. Worth knowing when reading a
## failure here — "no reference" almost always means the crosshair is not
## actually on the prop, which is exactly what the axis cross tells a player.
## GAP has to clear the HELD PROP'S OWN LENGTH, not just look tidy. A 2 m
## girder held 1.3 m short of the plate reaches it, rests on it, and then the
## angular spring is running under CONTACT_MAX_ANG_ACCEL and lands 9 degrees off
## a detent — which reads as a broken snap and is a broken test rig. 1.7 m of
## clearance from a 4.6 m stand-off leaves the girder's far end 0.7 m clear.
const GAP := 1.7

func _carry_over(point: Vector3, prop: RigidBody3D, back: float = 4.6) -> void:
	var away := Vector3(0.94, 0.0, 0.34)
	player.velocity = Vector3.ZERO
	player.global_position = point + away * back
	player.global_position.y = Yard.PLAZA_Y + 0.05
	await frames(2)
	for i in 16:
		player.look_at_point(point)
		await frames(5)
		if not is_instance_valid(prop) or beam.held_body() != prop:
			return
		var head: Vector3 = player.aim_origin()
		var want_d := clampf(head.distance_to(point) - GAP,
				GripBeam.MIN_DIST, GripBeam.MAX_DIST)
		var d := beam.hold_distance()
		if absf(d - want_d) > 0.28:
			await scroll(want_d > d, 1)
		else:
			break
	for i in 6:
		player.look_at_point(point)
		await frames(6)
	await wait(0.6)


## Hold the snap modifier and E for long enough for the angular spring to land,
## then let both go — the real gesture on the real event path. Returns whatever
## the tool offered as a reference on the frame the modifier went down, which
## for Ctrl is the prop the axis cross was drawn on.
func _hold_snap(modifier: Key) -> Node:
	await key(modifier, true)
	await frames(8)
	var ref_found: Node = beam.align_reference()
	await key(KEY_E, true)
	await frames(16)
	await key(KEY_E, false)
	await key(modifier, false)
	await wait(1.8)
	return ref_found


## Point at empty sky, so there is nothing for Ctrl to offer as a reference.
func _look_away_from(_from: Node3D, prop: RigidBody3D) -> void:
	for i in 8:
		player.look_at_point(player.global_position
				+ Vector3(0.0, 30.0, 0.0) - player.global_basis.z * 6.0)
		await frames(6)
		if not is_instance_valid(prop) or beam.held_body() != prop:
			return
	await wait(0.4)


func _is_cart(b: Node) -> bool:
	if b == null or not is_instance_valid(b):
		return false
	return b == deck or b == rail_l or b == rail_r \
			or GripBeam.weld_root_of(b) == deck


## Two frames of the same view, sampled every second pixel: how many changed by
## more than a hair. The axis cross and the ghost are the only difference.
static func _pixels_changed(a: Image, b: Image) -> int:
	var n := 0
	for y in range(0, b.get_height(), 2):
		for x in range(0, b.get_width(), 2):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.05:
				n += 1
	return n


func _hold_keys(keys: Array, secs: float) -> void:
	for k in keys:
		await key(int(k) as Key, true)
	await wait(secs)
	for k in keys:
		await key(int(k) as Key, false)
	await frames(4)


# ---------------------------------------------------------- the cart ---------
## The manual's cart, built the way `contraption_cart.gd` builds it — real Weld
## clicks, real Wheel clicks, real bind keys off the mouse wheel — because the
## machine this test is about is that machine.
func _build_cart() -> bool:
	rail_l = await _place_exact("prop_girder_metal_short",
			Vector3(0.0, RAIL_Y, -RAIL_Z))
	rail_r = await _place_exact("prop_girder_metal_short",
			Vector3(0.0, RAIL_Y, RAIL_Z))
	deck = await _place_exact("prop_chassis_plate_metal",
			Vector3(0.0, DECK_Y, 0.0))
	await frames(4)
	if not await pick_tool("Weld"):
		check("the Weld tool is on the belt", false, mount.active_name())
		return false
	var ok := await _weld(deck, rail_l)
	ok = ok and await _weld(deck, rail_r)
	if not check("the chassis is welded together", ok,
			"%d welds" % constraints_of("weld")):
		return false
	if not await pick_tool("Wheel"):
		check("the Wheel tool is on the belt", false, mount.active_name())
		return false
	var t := mount.active() as WheelTool
	var placed := 0
	if await _bolt_wheel(rail_l, Vector3.FORWARD, WHEEL_X):
		placed += 1
	if await _bolt_wheel(rail_l, Vector3.FORWARD, -WHEEL_X):
		placed += 1
	await scroll(true, 2)
	await frames(2)
	if await _bolt_wheel(rail_r, Vector3.BACK, -WHEEL_X):
		placed += 1
	if await _bolt_wheel(rail_r, Vector3.BACK, WHEEL_X):
		placed += 1
	wheels = links_of(WheelLink.KIND)
	if not check("the cart has its four wheels", placed == 4 and wheels.size() == 4,
			"%d placed, %d links, tool on slot %d" % [placed, wheels.size(), t.slot]):
		return false
	await pick_tool("Grip Beam")
	await aim_from_ring(deck, 4.0)
	await tap(KEY_R)
	await frames(4)
	await settle([deck], 5.0)
	return check("the cart is on its wheels", not deck.freeze,
			"deck at y=%.4f" % deck.global_position.y)


func _place_exact(id: String, at: Vector3) -> RigidBody3D:
	var b := Props.spawn(id, Transform3D(Basis.IDENTITY, at))
	b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	b.freeze = true
	b.set_meta("gripbeam_frozen", true)
	await frames(2)
	b.global_transform = Transform3D(Basis.IDENTITY, at)
	await frames(2)
	return b


func _weld(a: RigidBody3D, b: RigidBody3D) -> bool:
	var before := constraints_of("weld")
	if not await click_prop(a, 4.2):
		return false
	if not await click_prop(b, 4.2):
		return false
	await frames(4)
	return constraints_of("weld") == before + 1


func _bolt_wheel(rail: RigidBody3D, face: Vector3, along: float) -> bool:
	var before := links_of(WheelLink.KIND).size()
	var hit := await aim_face(rail, face, RAIL_Y, along)
	if hit.is_empty():
		return false
	await click(MOUSE_BUTTON_LEFT)
	await frames(6)
	return links_of(WheelLink.KIND).size() == before + 1
