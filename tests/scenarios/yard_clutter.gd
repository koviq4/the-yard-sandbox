extends Scenario

## §7'S DENSITY RULE, HELD TO THE WALL.
##
## "The Yard should feel like a facility someone maintains, not a void." A
## free-play agent's second finding, after four full sessions, was that you spawn
## into a clean void with nothing to knock over. `scripts/world/yard_clutter.gd`
## fills the margins; this proves it is there, that it is REAL PHYSICS and not
## scenery, that cleanup means exactly what it meant before, that it costs
## nothing, and — the part that is easy to get wrong — that it does not stand
## anywhere the five scenarios that photograph open ground are looking.
##
## This scenario extends `Scenario`, not `ToolScenario`, on purpose:
## `ToolScenario.boot()` clears the yard so a tool rig starts from bare ground,
## and clearing the thing under test would be a fine way to pass.

const PLAZA_HALF := Yard.PLAZA_HALF
## NOTHING MAY REACH A LANDMARK SIGHTLINE. `world_smoke` raycasts from the plaza
## to the white block at 5.5 m, the calibration walls at 4.0 m, the half-pipe
## mouth at 3.0 m and the screenshot room at 2.5 m, and it now runs in the
## FURNISHED yard, so it is the real guard. This is the sanity bar behind it: the
## tallest thing in the layout is the 1.5 m crate with a 1 m crate on it in the
## pallet yard at (38.9, 14.7), which tops out at 2.5 m — and the ray from the
## plaza to the walls passes about 3.0 m above that point.
const MAX_HEIGHT := 2.6

var _marks: Array = []
var _bodies: Array = []



## THIS SCENARIO IS ABOUT THE WORLD, so it runs in the FURNISHED yard — §7's
## clutter is exactly what a badly-placed crate would break here. Set in
## `_init` and not in `run()`: the harness reads it straight after `setup()`.
func _init() -> void:
	keeps_yard_clutter = true

func run() -> void:
	# CAPTURED ON THE WAY IN, not half a second later: the marks have to be where
	# the yard was LAID, or a piece that settles in the first few frames writes
	# its own mark and section 3 can never see it move.
	await frames(3)
	_bodies = YardClutter.live(_tree)
	for b in _bodies:
		_marks.append((b as Node3D).global_position)

	await s1_it_is_there()
	await s2_it_is_out_of_the_way()
	await s3_it_stays_put_and_costs_nothing()
	await s4_it_is_knockable()
	await s5_cleanup_takes_it_and_undo_puts_it_back()
	await s6_the_frames()


# =====================================================================
#  1. it is there, and it is ordinary physics
# =====================================================================
func s1_it_is_there() -> void:
	note("--- 1. the yard is not a void ---------------------------------------")
	check("the yard opens with its clutter already in it",
			_bodies.size() == YardClutter.LAYOUT.size(),
			"%d of %d pieces" % [_bodies.size(), YardClutter.LAYOUT.size()])
	var props := 0
	var rigid := 0
	var shadowed := 0
	var families := {}
	var kinds := {}
	for b in _bodies:
		var rb := b as RigidBody3D
		if rb == null:
			continue
		rigid += 1
		if rb.is_in_group("prop"):
			props += 1
		var m: Dictionary = Props.prop_meta(String(rb.get_meta("prop_id", "")))
		families[String(m.get("family", "?"))] = true
		kinds[String(m.get("material", "?"))] = true
		for c in rb.get_children():
			if c is MeshInstance3D and (c as MeshInstance3D).cast_shadow \
					== GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
				shadowed += 1
	check("every piece is a real RigidBody3D in group \"prop\"",
			rigid == _bodies.size() and props == _bodies.size(),
			"%d rigid, %d in the prop group, of %d" % [rigid, props, _bodies.size()])
	check("nothing is frozen — it is clutter, not scenery",
			_all_loose(), "one or more pieces is frozen")
	check("hard rule 7: every piece casts a shadow", shadowed == _bodies.size(),
			"%d of %d" % [shadowed, _bodies.size()])
	note("    %d pieces across families %s in materials %s"
			% [_bodies.size(), families.keys(), kinds.keys()])
	check("the clutter is a MIX, not thirty crates",
			families.size() >= 5 and kinds.size() >= 3,
			"%d families, %d materials" % [families.size(), kinds.size()])


func _all_loose() -> bool:
	for b in _bodies:
		var rb := b as RigidBody3D
		if rb == null or rb.freeze or GripBeam.is_frozen(rb):
			return false
	return true


# =====================================================================
#  2. it is nowhere the world scenarios are looking
# =====================================================================
## THE FAILURE THIS EXISTS TO PREVENT is on the record: NOTES.md records that the
## last time props stood on the plaza at world start, `shadow_contact` failed on
## shadow acne that was not acne — it was the props' own perfectly correct
## shadows landing inside the lattice it samples. So this is a hard geometric
## bar, not a "looks fine" one.
func s2_it_is_out_of_the_way() -> void:
	note("--- 2. out of every sampled lattice ----------------------------------")
	var too_close := PackedStringArray()
	var in_lattice := PackedStringArray()
	var too_tall := PackedStringArray()
	for b in _bodies:
		var rb := b as RigidBody3D
		var p := rb.global_position
		if absf(p.x) <= PLAZA_HALF and absf(p.z) <= PLAZA_HALF \
				and Vector2(p.x, p.z).length() < YardClutter.KEEP_CLEAR:
			too_close.append("%s at %.1f m" % [rb.name, Vector2(p.x, p.z).length()])
		# shadow_contact samples a lattice on the plaza around (0, 6) and one on
		# the open grass around (0, 52); palette_audit reads the plaza at (0, 2)
		# and the grass at (0, 48). One box covers all four with room to spare.
		if absf(p.x) <= 14.0 and p.z >= -14.0 and p.z <= 74.0:
			in_lattice.append(rb.name)
		var m: Dictionary = Props.prop_meta(String(rb.get_meta("prop_id", "")))
		if p.y - Yard.GRASS_Y + float(m.get("half_height", 0.5)) > MAX_HEIGHT:
			too_tall.append("%s@%.2fm" % [rb.name, p.y])
	check("nothing on the build slab comes within %.0f m of the origin cross"
			% YardClutter.KEEP_CLEAR, too_close.is_empty(),
			"%d too close: %s" % [too_close.size(), ", ".join(too_close)])
	check("nothing stands in the ground lattices the world scenarios sample",
			in_lattice.is_empty(), "%d inside: %s"
			% [in_lattice.size(), ", ".join(in_lattice)])
	check("nothing is tall enough to occlude a landmark sightline",
			too_tall.is_empty(), "%d over %.1f m: %s"
			% [too_tall.size(), MAX_HEIGHT, ", ".join(too_tall)])
	# §7 also says the southern flatgrass expanse stays EMPTY.
	var south := 0
	for b in _bodies:
		var p := (b as Node3D).global_position
		if p.z > 90.0:
			south += 1
	check("§7: the southern flatgrass expanse is still empty", south == 0,
			"%d pieces past z=90" % south)


# =====================================================================
#  3. it is asleep, it has not moved, and it costs nothing
# =====================================================================
func s3_it_stays_put_and_costs_nothing() -> void:
	note("--- 3. parked -------------------------------------------------------")
	var voices0 := Sfx.active_voices()
	var awake0 := _awake()
	await wait(2.0)
	var awake2 := _awake()
	var voices := Sfx.active_voices()
	await wait(2.0)
	var moved := 0.0
	var movers := PackedStringArray()
	for i in _bodies.size():
		var d := (_bodies[i] as Node3D).global_position.distance_to(_marks[i] as Vector3)
		moved = maxf(moved, d)
		if d > 0.01:
			movers.append("%s %.3f m" % [(_bodies[i] as Node).name, d])
	var awake := _awake()
	note("    awake: %d on the first frame, %d after two seconds, %d after four"
			% [awake0, awake2, awake])
	note("    pieces that moved at all: %s" % ("none" if movers.is_empty()
			else ", ".join(movers)))
	if awake > 0:
		note("    still awake: %s" % ", ".join(_awake_names()))
	# THE PROPERTY THAT MATTERS is that the yard costs the solver nothing and
	# does not settle in front of the player, not that a particular frame number
	# shows zero. Adding a body to a resting contact island briefly re-activates
	# the island whether or not the new body moves, so "asleep on frame one" is a
	# statement about Godot's island bookkeeping; "asleep, silent, and it has not
	# moved" is a statement about the game.
	check("the yard is asleep two seconds after it opens", awake2 == 0,
			"%d of %d awake" % [awake2, _bodies.size()])
	check("...and still asleep two seconds after that", awake == 0,
			"%d awake" % awake)
	check("...and it does not clatter as it opens — no impact voices",
			voices <= voices0, "%d voices at boot, %d two seconds later"
			% [voices0, voices])
	# 0.06 m, and the number is a stack of contacts rather than a fudge: the
	# solver's resting penetration is about 6 mm per contact, so the four-body
	# pallet stack takes up ~24 mm seating and the tall crate stack a little
	# more. Anything that SLIDES shows up as tenths of a metre and is caught.
	check("...and nothing has settled, slid or fallen through the ground",
			moved < 0.06, "worst piece moved %.4f m; movers: %s"
			% [moved, "none" if movers.is_empty() else ", ".join(movers)])
	var above := 0
	for b in _bodies:
		var q := (b as Node3D).global_position
		if q.y > YardClutter.ground_y(q.x, q.z) - 0.30:
			above += 1
	check("every piece is standing on the ground, not in it",
			above == _bodies.size(), "%d of %d" % [above, _bodies.size()])


func _awake_names() -> PackedStringArray:
	var out := PackedStringArray()
	for b in _bodies:
		var rb := b as RigidBody3D
		if rb != null and is_instance_valid(rb) and not rb.freeze and not rb.sleeping:
			out.append(rb.name)
	return out


func _awake() -> int:
	var n := 0
	for b in _bodies:
		var rb := b as RigidBody3D
		if rb != null and is_instance_valid(rb) and not rb.freeze and not rb.sleeping:
			n += 1
	return n


# =====================================================================
#  4. it is there to be knocked over
# =====================================================================
## The whole point of the density rule is having something to play with, so this
## hits the pallet stack the way a thrown crate would and requires the yard to
## answer.
func s4_it_is_knockable() -> void:
	note("--- 4. knock it over -------------------------------------------------")
	# The crate on top of the three-pallet stack in the pallet yard, picked by
	# where it is rather than by its serial number.
	var crate: RigidBody3D = null
	var best := 1e9
	for b in _bodies:
		if not String((b as Node).name).begins_with("prop_crate_wood_0"):
			continue
		var d := (b as Node3D).global_position.distance_to(Vector3(36.0, 0.9, 16.0))
		if d < best:
			best = d
			crate = b
	if best > 1.0:
		crate = null
	if crate == null:
		check("found the crate on top of the pallet stack", false)
		return
	var at := crate.global_position
	var neighbours: Array = []
	for b in _bodies:
		if b != crate and (b as Node3D).global_position.distance_to(at) < 1.6:
			neighbours.append(b)
	crate.sleeping = false
	crate.apply_central_impulse(Vector3(-4.5 * crate.mass, 0.6 * crate.mass, 0.0))
	await wait(3.0)
	var travelled := at.distance_to(crate.global_position)
	var stirred := 0
	for b in neighbours:
		if not (b as RigidBody3D).sleeping:
			stirred += 1
	note("    shoved %s off the stack: it travelled %.2f m and stirred %d of %d neighbours"
			% [crate.name, travelled, stirred, neighbours.size()])
	check("a piece of the yard's clutter can be knocked across the grass",
			travelled > 1.0, "%.2f m" % travelled)
	check("...and it is not a lone rigid body pretending to be a stack",
			neighbours.size() > 0, "%d pieces within 1.6 m" % neighbours.size())
	# COMES TO REST IS NOT THE SAME AS GOES TO SLEEP, and the difference is
	# measured rather than assumed. A knocked-about stack of 24 kg PALLETS is
	# exactly the shape NOTES.md's settled-pile limit cycle likes: they sit at a
	# few centimetres per second, under the damping and above Godot's 0.1 m/s
	# sleep threshold, so the engine keeps the island active while the pile does
	# not actually go anywhere. That costs a handful of active bodies out of 58
	# and it moves nothing, so the bar is displacement, which is the property a
	# player can see. The awake count is reported every run so a regression that
	# turns six into sixty is visible.
	await wait(3.0)
	var rest: Array = []
	for b in _bodies:
		rest.append((b as Node3D).global_position if is_instance_valid(b) else Vector3.ZERO)
	await wait(2.0)
	var creep := 0.0
	for i in _bodies.size():
		if is_instance_valid(_bodies[i]):
			creep = maxf(creep, (_bodies[i] as Node3D).global_position.distance_to(rest[i]))
	note("    six seconds after the shove: %d of %d awake, worst piece moved %.4f m in the last two"
			% [_awake(), _bodies.size(), creep])
	check("...and the yard comes to rest again afterwards", creep < 0.02,
			"worst piece moved %.4f m in two seconds, with %d of %d still awake"
			% [creep, _awake(), _bodies.size()])


# =====================================================================
#  5. cleanup semantics
# =====================================================================
## THE DELIBERATE CHOICE, TESTED BOTH WAYS. The clutter is in group `prop`, so
## `cleanup()` takes it exactly like anything else — no exemption and no second
## meaning of "spawned" — and the single restore entry cleanup pushes brings the
## whole yard back on one press of Z.
func s5_cleanup_takes_it_and_undo_puts_it_back() -> void:
	note("--- 5. X X takes it, Z puts it back ----------------------------------")
	var before := _tree.get_nodes_in_group("prop").size()
	check("the undo stack is empty before anything is cleaned up",
			Sandbox.undo_depth() == 0,
			"%d entries — the clutter must not be ON the stack" % Sandbox.undo_depth())
	await tap(KEY_X)
	await frames(6)
	await tap(KEY_X)
	await frames(20)
	var after := _tree.get_nodes_in_group("prop").size()
	note("    X X: %d props -> %d, undo depth %d" % [before, after, Sandbox.undo_depth()])
	check("cleanup removes the yard's clutter like any other prop", after == 0,
			"%d props left" % after)
	check("...and it leaves exactly one restore entry to undo",
			Sandbox.undo_depth() == 1, "%d entries" % Sandbox.undo_depth())
	await tap(KEY_Z)
	await frames(30)
	await wait(1.0)
	var back := _tree.get_nodes_in_group("prop").size()
	note("    Z: %d props back, undo depth %d" % [back, Sandbox.undo_depth()])
	check("one press of Z puts the whole yard back", back == before,
			"%d of %d" % [back, before])
	check("...and the stack is empty again", Sandbox.undo_depth() == 0,
			"%d entries" % Sandbox.undo_depth())
	# GIVE THE RESTORE TIME TO SEAT BEFORE MEASURING WHETHER IT IS STILL. Z
	# rebuilds fifty-eight bodies at their saved transforms and every contact in
	# every stack takes up its ~6 mm of resting penetration again; measuring two
	# seconds in was measuring that, not creep (0.027 m, and section 3 measures
	# the same 0.011-0.045 m at boot for the same reason).
	await wait(5.0)
	var at: Array = []
	for b in _tree.get_nodes_in_group("prop"):
		at.append((b as Node3D).global_position)
	await wait(2.0)
	var props := _tree.get_nodes_in_group("prop")
	var worst := 0.0
	var loose := 0
	for i in props.size():
		if i < at.size():
			worst = maxf(worst, (props[i] as Node3D).global_position.distance_to(at[i]))
		var rb := props[i] as RigidBody3D
		if rb != null and not rb.sleeping and not rb.freeze:
			loose += 1
	note("    the restored yard: %d of %d awake, worst piece moved %.4f m in two seconds"
			% [loose, props.size(), worst])
	# Same reasoning as section 4: displacement, not the sleep flag.
	check("...and the restored yard comes to rest", worst < 0.02,
			"worst piece moved %.4f m, with %d of %d still awake"
			% [worst, loose, props.size()])


# =====================================================================
#  6. what it looks like, and what it costs
# =====================================================================
func s6_the_frames() -> void:
	note("--- 6. the frames and the budget -------------------------------------")
	var player: Player = _tree.current_scene.get_node("Player")
	var views := [
		["from_spawn", Vector3(0.0, Yard.PLAZA_Y + Player.EYE_HEIGHT, 14.0),
				Vector3(20.0, 1.0, 6.0)],
		["pallet_yard", Vector3(30.0, Yard.PLAZA_Y + Player.EYE_HEIGHT, 22.0),
				Vector3(36.5, 0.8, 16.5)],
		["by_the_walls", Vector3(60.0, Yard.GRASS_Y + Player.EYE_HEIGHT, -18.0),
				Vector3(68.0, 0.6, -25.0)],
		["by_the_half_pipe", Vector3(24.0, Yard.GRASS_Y + Player.EYE_HEIGHT, 63.0),
				Vector3(17.5, 0.6, 70.5)],
	]
	for v in views:
		player.velocity = Vector3.ZERO
		player.global_position = v[1]
		await frames(2)
		player.look_at_point(v[2])
		await frames(6)
		await shot(String(v[0]))

	# §9's budget, with the clutter in the frame. Free play measured 853 draws
	# and 16.59 ms p50 at 150 ACTIVE props; the clutter is asleep, so the only
	# thing it can cost here is draw calls.
	player.global_position = Vector3(0.0, Yard.PLAZA_Y + Player.EYE_HEIGHT, 14.0)
	await frames(2)
	player.look_at_point(Vector3(20.0, 1.0, 6.0))
	var samples: Array[float] = []
	var t := 0.0
	while t < 3.0:
		var t0 := Time.get_ticks_usec()
		await _tree.process_frame
		var dt := float(Time.get_ticks_usec() - t0) / 1000.0
		samples.append(dt)
		t += dt / 1000.0
	samples.sort()
	var draws := RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var p50: float = samples[samples.size() / 2]
	var p95: float = samples[mini(samples.size() - 1, int(samples.size() * 0.95))]
	note("    plaza view with the clutter in it: p50 %.2f ms, p95 %.2f ms, %d draw calls, %d props"
			% [p50, p95, draws, _tree.get_nodes_in_group("prop").size()])
	check("§9: the plaza view is still inside the frame budget", p50 < 20.0,
			"p50 %.2f ms, p95 %.2f ms" % [p50, p95])
	check("...and the clutter has not blown the draw-call budget", draws < 900,
			"%d draw calls against the 853 free play measured at 150 active props"
			% draws)
