extends RefCounted
class_name YardClutter

## THE YARD'S OWN CLUTTER — §7's density rule, built out of the prop library.
##
## "The Yard should feel like a facility someone maintains, not a void: painted
## lines and unit labels on the plaza, a few parked prop-pallets and stacked
## crates near the sheds, cable reels by the dev walls, a noticeboard at spawn."
## Until this file the plaza had the lines and nothing else, and a free-play
## agent's second finding after four sessions was that you spawn into a clean
## void with nothing to knock over.
##
## ---------------------------------------------------------------------------
## IT IS ORDINARY PHYSICS. THERE IS NO SCENERY MODE.
## ---------------------------------------------------------------------------
## Every piece goes through `Props.spawn()`, lands in group `prop`, and is a
## RigidBody3D with the mass, material, friction and clonk its sidecar gives it.
## You can shoot a crate off a pallet stack with the Grip Beam, weld the pallets
## into a cart, paint them, blow them up or drive through them. The only two
## things that make it different from a prop you spawned yourself:
##
##   1. **It is not on the undo stack.** It is spawned inside
##      `Sandbox.without_recording()`, because Z is "take back what I just did"
##      and walking a player backwards through thirty-eight crates they never
##      placed is not that. Anything they then DO to a piece — move it, weld it,
##      paint it, remove it — records normally, because those are their actions.
##   2. **It starts asleep.** Placed at its exact resting height and parked on
##      the frame it arrives, so the yard does not open with thirty-eight props
##      settling audibly onto the grass, and so a boot with clutter costs the
##      solver nothing (§9's budget is stated in ACTIVE props).
##
## ---------------------------------------------------------------------------
## CLEANUP REMOVES IT. THAT IS THE DELIBERATE CHOICE.
## ---------------------------------------------------------------------------
## `Sandbox.cleanup()` clears group `prop`, and this is in group `prop`, so X X
## takes the clutter with everything else and Z puts the whole world back
## through the single restore entry cleanup pushes. No exemption, no special
## case, no second definition of "spawned" — the alternative (re-laying the
## clutter after every cleanup) would have made `cleanup` mean two different
## things depending on where a prop came from, and every scenario that counts
## props after X X would have had to learn the difference. `tests/scenarios/
## yard_clutter.gd` holds both halves of that to the wall.
##
## ---------------------------------------------------------------------------
## WHERE IT IS, AND WHY IT IS NOT ON THE PLAZA
## ---------------------------------------------------------------------------
## Nothing is on the plaza slab. Five scenarios photograph the open plaza and the
## open grass for shadow acne, palette and surface detail (`shadow_contact`,
## `palette_audit`, `surface_detail`, `critic_visual`, `critic_surfaces`), and
## NOTES.md records that the last time props stood on the plaza at world start it
## produced a false-positive shadow-acne failure — the props were casting
## perfectly correct shadows into the lattice being sampled for acne. §7 also
## says the southern flatgrass expanse stays EMPTY, and the sightline rule in §6
## wants the menu of places to play visible from spawn in one turn of the camera.
##
## So the clutter sits in the margins, all of it on the grass:
##
##   * a PALLET YARD on the grass east of the plaza's edge, in the eye line
##     between spawn and the calibration walls;
##   * PIPE AND SPOOL STOCK in the GAPS BETWEEN the calibration walls (the walls
##     are 8 m wide on 12 m centres, so the gaps at z = -24, -12 and +24 are
##     empty ground that never appears in a wall sample);
##   * CONES, BARRIERS AND BOLLARDS at the two outer walls, the way a test range
##     is coned off;
##   * a SKATE KIT east of the half-pipe's mouth, clear of the 12 m trough AND
##     of the open grass `shadow_contact` samples for acne (x in [-9, 9]);
##   * a little SCATTER on the grass off the plaza's south-east corner;
##   * and STOCK PARKED ON THE SLAB'S EAST MARGIN, more than 20 m out from the
##     origin cross, which is the only cluster a player sees from spawn without
##     turning — the plaza is what you are looking at when the game starts and
##     the whole complaint was that it is a void.
##
## Everything is under 1.6 m tall so it never occludes a landmark raycast
## (`world_smoke` shoots at the walls at 4 m, the block at 5.5 m and the half-pipe
## at 3 m), and nothing stands inside `shadow_contact`'s two ground lattices
## (plaza: x in [-9, 9], z in [0, 24]; grass: x in [-9, 9], z in [44, 70]).

const GROUP := "yard_clutter"

## The ground a piece stands on is decided by where it is, not by a column in
## the table: inside the 60 x 60 m slab it is the plaza, outside it the grass.
## One rule, and it cannot drift out of step with the map the way a hand-typed
## height would.
static func ground_y(x: float, z: float) -> float:
	if absf(x) <= Yard.PLAZA_HALF and absf(z) <= Yard.PLAZA_HALF:
		return Yard.PLAZA_Y
	return Yard.GRASS_Y


## How close to the plaza's origin cross anything is allowed to stand. The slab
## is the build floor and the thing you see from spawn; §7 wants it to read as a
## maintained facility rather than a void, but `shadow_contact` and
## `palette_audit` sample the ground around (0, 2) and (0, 6) with a 6 m lattice
## and NOTES.md records props on the plaza producing a false-positive acne
## failure once already. Twenty metres clears every one of those samples by a
## factor of two and still puts the stock in the frame from spawn.
const KEEP_CLEAR := 20.0

## [prop id, x, z, base height above the ground under it, yaw degrees]
## `base` is the height of the piece's UNDERSIDE, so a stack is written as the
## running total of what is under it and the code adds each prop's own half
## height from its sidecar.
##
## THE GAP IS ZERO, ON PURPOSE. An earlier version left 2 mm under everything so
## that nothing could spawn already overlapping — and then every piece had 2 mm
## to fall, which is enough to wake it, and a yard that wakes on the first frame
## is a yard that settles audibly in front of the player. Sitting flush costs
## nothing (the solver's own resting penetration is about 6 mm, so 2 mm was
## inside the noise anyway) and nothing here is spawned inside anything else:
## `tests/scenarios/yard_clutter.gd` measures that nothing has moved.
const GAP := 0.0

const LAYOUT := [
	# --- the pallet yard, east of the plaza edge -------------------------------
	["prop_pallet_wood", 36.0, 16.0, 0.000, 0.0],
	["prop_pallet_wood", 36.0, 16.0, 0.134, 2.0],
	["prop_pallet_wood", 36.0, 16.0, 0.268, -3.0],
	["prop_crate_wood", 36.0, 16.0, 0.402, 4.0],
	["prop_pallet_wood", 36.2, 18.1, 0.000, 6.0],
	["prop_pallet_wood", 36.2, 18.1, 0.134, 1.0],
	["prop_crate_wood_flat", 36.2, 18.1, 0.268, -2.0],
	["prop_crate_wood_large", 38.9, 14.7, 0.000, -7.0],
	["prop_crate_wood", 38.9, 14.7, 1.500, 3.0],
	["prop_crate_wood_small", 37.9, 18.6, 0.000, 22.0],
	["prop_tote_plastic", 37.9, 18.6, 0.500, -14.0],
	["prop_barrel_metal", 34.3, 17.1, 0.000, 0.0],
	["prop_barrel_plastic_blue", 34.3, 18.3, 0.000, 0.0],
	["prop_barrel_metal_wide", 34.4, 15.5, 0.000, 0.0],

	# --- stock in the gaps between the calibration walls -----------------------
	["prop_pipe_concrete", 66.0, 24.0, 0.000, 0.0],
	["prop_pipe_concrete", 67.3, 24.3, 0.000, 4.0],
	["prop_pipe_metal_long", 65.6, 26.2, 0.000, -3.0],
	["prop_pipe_metal_long", 65.6, 26.8, 0.000, 2.0],
	["prop_wheel_hub_metal", 67.8, 26.4, 0.000, 0.0],
	["prop_wheel_hub_metal_small", 68.4, 25.6, 0.000, 0.0],
	["prop_girder_metal_short", 66.4, -12.4, 0.000, 8.0],
	["prop_girder_metal_short", 66.4, -13.0, 0.000, 6.0],
	["prop_sheet_metal", 68.6, -14.4, 0.000, -5.0],

	# --- the range is coned off at the two outer walls -------------------------
	["prop_barrier_plastic", 68.0, -25.4, 0.000, 90.0],
	["prop_barrier_plastic", 68.0, -23.0, 0.000, 90.0],
	["prop_barrier_concrete", 66.4, -26.6, 0.000, 90.0],
	["prop_cone_traffic", 69.3, -24.2, 0.000, 0.0],
	["prop_cone_traffic", 69.3, -21.6, 0.000, 0.0],
	["prop_cone_traffic_small", 69.3, -27.0, 0.000, 0.0],
	["prop_bollard_plastic", 70.4, -22.6, 0.000, 0.0],
	["prop_cone_traffic", 69.0, 34.4, 0.000, 0.0],
	["prop_cone_traffic", 69.0, 36.8, 0.000, 0.0],
	["prop_barrier_plastic", 67.4, 35.6, 0.000, 90.0],
	["prop_kerb_concrete", 66.0, 34.6, 0.000, 12.0],
	["prop_kerb_concrete", 66.0, 35.4, 0.000, -6.0],

	# --- a kit beside the half-pipe's mouth ------------------------------------
	["prop_crate_wood", 17.4, 71.0, 0.000, 11.0],
	["prop_crate_wood_small", 17.4, 71.0, 1.000, -8.0],
	["prop_ramp_wood", 18.8, 68.6, 0.000, -20.0],
	["prop_plank_wood", 15.0, 66.8, 0.000, 34.0],
	["prop_cone_traffic", 15.2, 72.6, 0.000, 0.0],
	["prop_cone_traffic", 19.6, 72.6, 0.000, 0.0],

	# --- parked on the slab's east margin, 22-27 m out ------------------------
	["prop_pallet_wood", 24.0, 9.0, 0.000, 4.0],
	["prop_pallet_wood", 24.0, 9.0, 0.134, -2.0],
	["prop_crate_wood", 24.0, 9.0, 0.268, 6.0],
	["prop_crate_wood_flat", 25.4, 10.4, 0.000, -12.0],
	["prop_crate_wood_small", 25.4, 10.4, 0.450, 18.0],
	["prop_barrel_plastic", 22.9, 11.0, 0.000, 0.0],
	["prop_barrel_plastic_squat", 23.6, 12.1, 0.000, 0.0],
	["prop_cone_traffic", 26.6, 8.2, 0.000, 0.0],
	["prop_barrier_plastic", 26.2, 12.6, 0.000, 12.0],
	["prop_girder_metal_short", 22.2, 14.6, 0.000, 78.0],
	["prop_crate_metal", 25.0, 15.4, 0.000, -9.0],
	["prop_crate_wood_small", 25.0, 15.4, 1.000, 21.0],

	# --- scatter off the plaza's south-east corner -----------------------------
	["prop_barrel_plastic_small", 24.4, 34.2, 0.000, 0.0],
	["prop_crate_wood_small", 25.8, 35.4, 0.000, 27.0],
	["prop_plank_wood_short", 23.0, 35.8, 0.000, -41.0],
	["prop_cone_traffic_small", 26.6, 33.2, 0.000, 0.0],
	["prop_sheet_wood_half", 22.4, 33.4, 0.000, 63.0],
]


## Lay the whole thing out. Returns the bodies, in LAYOUT order.
##
## Safe to call twice — it clears whatever it laid last time first — which is
## what makes it testable and what lets a scenario put the yard back.
static func place(tree: SceneTree, parent: Node = null) -> Array:
	clear(tree)
	var out: Array = []
	var sandbox := tree.root.get_node_or_null("Sandbox")
	var spawner := func() -> Variant:
		for row in LAYOUT:
			var b := _one(row, parent)
			if b != null:
				out.append(b)
		return null
	if sandbox != null and sandbox.has_method("without_recording"):
		sandbox.without_recording(spawner)
	else:
		spawner.call()
	return out


static func _one(row: Array, parent: Node) -> RigidBody3D:
	var id := String(row[0])
	if not Props.has_prop(id):
		push_error("YardClutter: no such prop '%s'" % id)
		return null
	var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
	var x := float(row[1])
	var z := float(row[2])
	var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(float(row[4]))),
			Vector3(x, ground_y(x, z) + float(row[3]) + GAP + half, z))
	var b := Props.spawn(id, xf, parent)
	if b == null:
		return null
	b.add_to_group(GROUP)
	b.set_meta("yard_clutter", true)
	# Asked to park on arrival — which Godot will overwrite on the first physics
	# step (see `park()`), so it is `park()` a beat later that actually does it.
	# Setting it here still costs nothing and is right for any piece the engine
	# happens to leave alone.
	b.linear_velocity = Vector3.ZERO
	b.angular_velocity = Vector3.ZERO
	b.sleeping = true
	return b


## Remove whatever is left of the clutter, without touching anything else.
static func clear(tree: SceneTree) -> int:
	var n := 0
	for b in tree.get_nodes_in_group(GROUP):
		if is_instance_valid(b):
			(b as Node).queue_free()
			n += 1
	return n


static func live(tree: SceneTree) -> Array:
	return tree.get_nodes_in_group(GROUP)


## HOW LONG AFTER LAYING THE YARD IT IS PARKED. See `park()`.
const PARK_DELAY := 1.2


## Seat and park.
##
## `sleeping = true` on the frame a body is created does NOT stick: Godot
## activates a body when it enters the space and overwrites the flag on the
## first physics step, so a yard laid asleep is a yard that is awake one frame
## later (measured: 58 of 58). Most of it parks itself within a second or two,
## but a four-body stack of thin pallets is exactly the shape the settled-pile
## limit cycle likes and it was still awake four seconds in — forever, in
## practice, and §9's budget is stated in ACTIVE props.
##
## So the yard is laid, given `PARK_DELAY` to seat itself, and then parked. It
## is NOT forced: a piece still doing anything real is left alone and counted,
## so this can never hide something genuinely unstable. `tests/scenarios/
## yard_clutter.gd` measures that nothing has MOVED, which is the bar that
## matters and which a forced sleep could not fake.
static func park(tree: SceneTree) -> int:
	var restless := 0
	for b in tree.get_nodes_in_group(GROUP):
		var rb := b as RigidBody3D
		if rb == null or not is_instance_valid(rb) or rb.freeze or rb.sleeping:
			continue
		if rb.linear_velocity.length() > 0.20 or rb.angular_velocity.length() > 0.40:
			restless += 1
			continue
		rb.linear_velocity = Vector3.ZERO
		rb.angular_velocity = Vector3.ZERO
		rb.sleeping = true
	if restless > 0:
		print("[YardClutter] %d pieces were still moving when the yard was parked"
				% restless)
	return restless
