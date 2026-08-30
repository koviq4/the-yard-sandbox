extends Scenario
## GRIP BEAM — GRABBING A LIMB OF AN ARTICULATED BODY.
##
## The brief: "Grabbing a ragdoll grabs the limb under the crosshair. Ragdolls do
## not exist yet - build the code path so it works on any PhysicalBone3D under the
## crosshair, verify it against a temporary test rig you build in the scenario."
##
## So this scenario BUILDS one: a Skeleton3D with a three-link chain of real
## PhysicalBone3D bodies joined by pin joints, anchored at the top and hanging in
## the air, and then drives the real tool at it with real input. That exercises
## the parts a static unit check cannot:
##
##   - target_of() returning the LIMB, not the skeleton and not its owner
##   - the drive's non-RigidBody3D branch, which has no apply_central_force and
##     goes through PhysicsServer3D impulses instead
##   - the inertia path, which reads a PhysicalBone3D's real tensor off the server
##   - hard rule 6's grabbed tint finding a mesh on a limb
##   - and the thing that actually matters: pulling ONE limb drags the rest of the
##     articulated body with it, through its joints, instead of tearing it apart
##
## WHAT THIS IS NOT. It is not a ragdoll. It has no humanoid proportions, no joint
## limits and no clothing; §5's 11-body workwear humanoid belongs to the ragdoll
## wave. It is the smallest rig that makes the code path real.

const LINK := 0.62          ## metres per chain segment
const THICK := 0.30
const LINKS := 3

var _player: Player
var _world: Node3D
var _beam: GripBeam
var _cam: Camera3D
var _skel: Skeleton3D
var _bones: Array[PhysicalBone3D] = []
var _anchor := Vector3.ZERO
var _extras: Array[Node] = []


func run() -> void:
	_world = _tree.current_scene
	_player = _world.get_node("Player")
	_cam = _player.camera
	_beam = _player.get_node("Head/Camera3D/ToolMount/GripBeam")
	await frames(6)

	_test_targeting_rule()
	await _build_rig()
	await _test_grab_the_limb_under_the_crosshair()
	await _test_drive_a_limb()
	await _test_other_limb()
	_teardown()

	note("grip_limb complete")


# =====================================================================
#  1. the targeting rule, in isolation
# =====================================================================
## Whatever the ray strikes, a PhysicalBone3D wins over everything above it in
## the tree. Checked against a synthetic hierarchy so the rule is pinned even if
## the rig below ever changes shape.
func _test_targeting_rule() -> void:
	note("--- 1. the targeting rule -----------------------------------------")
	var owner_body := RigidBody3D.new()
	var skel := Skeleton3D.new()
	var bone := PhysicalBone3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	bone.add_child(shape)
	skel.add_child(bone)
	owner_body.add_child(skel)
	_world.add_child(owner_body)

	check("a ray onto a limb targets the PhysicalBone3D, not the skeleton root",
			GripBeam.target_of(bone) == bone, "got %s" % GripBeam.target_of(bone))
	check("a ray onto a limb's collision shape still targets the limb",
			GripBeam.target_of(shape) == bone, "got %s" % GripBeam.target_of(shape))
	check("a ray onto an ordinary prop still targets its RigidBody3D",
			GripBeam.target_of(owner_body) == owner_body)
	check("a ray onto nothing targets nothing", GripBeam.target_of(null) == null)
	owner_body.queue_free()


# =====================================================================
#  the rig
# =====================================================================
## A hanging chain: three simulated PhysicalBone3D links, pinned to each other by
## their own bone joints, with the top one held up by an ordinary PinJoint3D to a
## StaticBody3D. It hangs rather than lying in a heap so that "aim at the middle
## link" is unambiguous.
##
## THREE THINGS THIS SETUP GETS WRONG IF YOU RUSH IT, all found by running it:
##
##   - `bone_name` MUST be assigned after the PhysicalBone3D is a child of the
##     Skeleton3D. The setter resolves the name to a bone index against its
##     parent skeleton, and with no skeleton yet it silently resolves to -1: the
##     bodies still spawn, still collide and still raycast, but they have no
##     parent bone, so no joints are ever created and the "chain" is three loose
##     boxes. Measured: pulling the middle link moved the other two 0.000 m and
##     the gaps opened from 0.62 m to 2.09 m.
##   - `Skeleton3D.physical_bones_start_simulation_on()` DOES NOT EXIST in Godot
##     4.7 - only the no-argument `physical_bones_start_simulation()` does. The
##     call failed silently mid-coroutine and left every bone kinematic, which
##     reads exactly like a perfectly rigid rig: joints held at 0.620 m and
##     nothing moved by 0.000 m.
##   - so the top is anchored with a plain PinJoint3D to a StaticBody3D instead,
##     built AFTER simulation has started so both ends are live bodies.
func _build_rig() -> void:
	note("--- 2. building a three-link PhysicalBone3D chain ------------------")
	_anchor = Vector3(0.0, Yard.PLAZA_Y + 3.30, 0.0)
	_skel = Skeleton3D.new()
	_skel.name = "LimbTestRig"
	_world.add_child(_skel)
	_skel.global_position = _anchor

	for i in LINKS:
		_skel.add_bone("link_%d" % i)
		if i > 0:
			_skel.set_bone_parent(i, i - 1)
		var rest := Transform3D(Basis.IDENTITY,
				Vector3.ZERO if i == 0 else Vector3(0.0, -LINK, 0.0))
		_skel.set_bone_rest(i, rest)
	_skel.reset_bone_poses()
	await frames(2)

	var mat: Material = load("res://assets/materials/mat_prop_metal.tres")
	for i in LINKS:
		var pb := PhysicalBone3D.new()
		pb.name = "limb_%d" % i
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(THICK, LINK, THICK)
		cs.shape = bs
		pb.add_child(cs)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = bs.size
		mi.mesh = bm
		mi.material_override = mat
		pb.add_child(mi)
		_skel.add_child(pb)          # FIRST: see the note above
		pb.bone_name = "link_%d" % i
		pb.mass = 9.0
		# Damped, so the chain settles instead of swinging for the whole scenario.
		# Props get the same treatment for the same reason (Props.LINEAR_DAMP /
		# ANGULAR_DAMP); an undamped pin chain never stops, and then every camera
		# pose downstream is a coin toss.
		pb.linear_damp = 0.6
		pb.angular_damp = 2.0
		# joint_offset stays identity: the joint sits on the BONE, i.e. at the top
		# of this segment, so the chain hinges where the links meet rather than
		# through the middle of a box.
		pb.joint_type = PhysicalBone3D.JOINT_TYPE_NONE if i == 0 \
				else PhysicalBone3D.JOINT_TYPE_PIN
		pb.body_offset = Transform3D(Basis.IDENTITY, Vector3(0.0, -LINK * 0.5, 0.0))
		_bones.append(pb)
	await frames(2)
	for i in LINKS:
		check("limb_%d resolved its bone" % i, _bones[i].get_bone_id() == i,
				"bone_id=%d, wanted %d" % [_bones[i].get_bone_id(), i])

	_skel.physical_bones_start_simulation()
	await frames(4)

	# Hold the top link up with an ordinary joint to a static body.
	var anchor_body := StaticBody3D.new()
	anchor_body.name = "LimbTestAnchor"
	var acs := CollisionShape3D.new()
	var abox := BoxShape3D.new()
	abox.size = Vector3(0.08, 0.08, 0.08)
	acs.shape = abox
	anchor_body.add_child(acs)
	_world.add_child(anchor_body)
	anchor_body.global_position = _anchor + Vector3(0.0, 0.16, 0.0)

	var pin := PinJoint3D.new()
	pin.name = "LimbTestPin"
	_world.add_child(pin)
	pin.global_position = _anchor
	pin.node_a = pin.get_path_to(anchor_body)
	pin.node_b = pin.get_path_to(_bones[0])
	_extras = [pin, anchor_body]
	await wait(2.0)
	await _settle_rig(9.0)
	for i in LINKS:
		note("    limb_%d  mass %.1f kg  at %s" % [i, _bones[i].mass,
				_bones[i].global_position])
	note("    link spacing: anchor-mid %.3f m, mid-tip %.3f m (a segment is %.2f m)"
			% [_link_gap(0, 1), _link_gap(1, 2), LINK])
	check("the rig is three separate physics bodies, not one",
			_bones[0].get_rid() != _bones[1].get_rid()
			and _bones[1].get_rid() != _bones[2].get_rid(),
			"%d PhysicalBone3D" % _bones.size())
	check("the chain hangs from its anchor instead of falling",
			_bones[2].global_position.y > Yard.PLAZA_Y + 1.0,
			"the bottom link is at y=%.2f" % _bones[2].global_position.y)
	check("...and it is simulating, not being posed by the skeleton",
			_bones[1].get_simulate_physics(), "get_simulate_physics()=%s"
			% _bones[1].get_simulate_physics())
	# THE RIGHT INVARIANT FOR A PIN CHAIN, and it took a failed run to get it
	# right. A pin joint constrains the two bodies' attachment POINTS to coincide,
	# and each body's centre is half a segment from that point, so the centres can
	# never be more than LINK apart - but they can be a good deal less, because an
	# unlimited pin chain folds: measured, it hangs at about 0.44 m, i.e. roughly
	# 90 degrees folded at each joint, which is correct physics for three boxes on
	# frictionless pins with no angular limits. What a BROKEN joint looks like is
	# unbounded: the run with the bone_name bug measured 2.09 m against a 0.62 m
	# segment. So the check is the ceiling, not a target.
	check("...and its joints hold it together",
			_link_gap(0, 1) <= LINK + 0.06 and _link_gap(1, 2) <= LINK + 0.06,
			"link centres are %.3f m and %.3f m apart; a pin chain can never exceed"
			% [_link_gap(0, 1), _link_gap(1, 2)]
			+ " the %.2f m segment" % LINK)
	check("...and the anchor holds the top link up",
			absf(_anchor.distance_to(_bones[0].global_position) - LINK * 0.5) < 0.12,
			"top link centre is %.3f m from the anchor point (half a segment is %.2f)"
			% [_anchor.distance_to(_bones[0].global_position), LINK * 0.5])
	if await _aim_from_ring(_bones[1]):
		await shot("the_articulated_rig")


func _teardown() -> void:
	for n in _extras:
		if is_instance_valid(n):
			n.queue_free()
	if is_instance_valid(_skel):
		_skel.queue_free()


# =====================================================================
#  3. the crosshair picks the limb, not the root
# =====================================================================
func _test_grab_the_limb_under_the_crosshair() -> void:
	note("--- 3. the beam takes the LIMB under the crosshair -----------------")
	var mid := _bones[1]
	# AIM BY SEARCHING, NOT BY ASSUMING. An unlimited pin chain settles into a
	# different curl every run, so "stand 3.4 m back and look at the middle link's
	# centre" hits it on some runs and misses the whole rig on others - a flaky
	# test, not a flaky tool. _aim_from_ring walks viewpoints until the crosshair
	# demonstrably IS on the limb, which is also the only honest way to ask
	# "does the beam take what the crosshair is on".
	var aimed := await _aim_from_ring(mid)
	check("a viewpoint exists from which the middle limb is under the crosshair",
			aimed, "searched 48 viewpoints around limb_1 — 8 bearings x 3 radii x 2 elevations")
	if not aimed:
		return
	check("the tool sees the middle limb under the crosshair",
			_beam.hovered_body() == mid,
			"hover=%s" % (_beam.hovered_body().name if _beam.hovered_body() else "nothing"))

	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	var held := _beam.held_body()
	note("    held: %s (%s)" % [held.name if held else "nothing",
			held.get_class() if held else "-"])
	check("left-click grabs the limb the crosshair is on",
			held == mid, "held=%s, wanted limb_1" % (held.name if held else "nothing"))
	check("...and it is a PhysicalBone3D, not the Skeleton3D above it",
			held is PhysicalBone3D and held != _skel,
			"held is a %s" % (held.get_class() if held else "-"))
	check("...and NOT the root limb", held != _bones[0], "held=%s" % held)
	check("...and NOT the far limb", held != _bones[2], "held=%s" % held)
	# Hard rule 6: a grabbed thing tints. A limb has to have a mesh for that to
	# land anywhere, which a real skinned ragdoll will NOT - see NOTES.md.
	var mesh: MeshInstance3D = null
	for c in mid.get_children():
		if c is MeshInstance3D:
			mesh = c
	check("hard rule 6: the grabbed limb carries the state overlay material",
			mesh != null and mesh.material_overlay != null,
			"material_overlay=%s" % (mesh.material_overlay if mesh else "no mesh"))
	await shot("holding_a_limb")


# =====================================================================
#  4. the drive really moves a limb, and the rig comes with it
# =====================================================================
func _test_drive_a_limb() -> void:
	note("--- 4. driving a limb (the PhysicsServer3D impulse branch) ---------")
	var mid := _bones[1]
	var tip := _bones[2]
	var p0 := mid.global_position
	var tip0 := tip.global_position

	# Pull it up and to one side with real mouse motion.
	await look(Vector2(-190.0, -120.0), 12)
	await wait(1.6)
	var moved := p0.distance_to(mid.global_position)
	var tip_moved := tip0.distance_to(tip.global_position)
	note("    the grabbed limb moved %.3f m; the limb hanging off it moved %.3f m"
			% [moved, tip_moved])
	note("    joint spacing now: anchor-mid %.3f m, mid-tip %.3f m (segment %.2f m)"
			% [_link_gap(0, 1), _link_gap(1, 2), LINK])
	check("the beam actually MOVES a PhysicalBone3D limb", moved > 0.45,
			"%.3f m" % moved)
	check("...and drags the rest of the articulated body along by its joints",
			tip_moved > 0.25, "the far limb moved %.3f m" % tip_moved)
	check("...without tearing the rig apart",
			_link_gap(0, 1) <= LINK + 0.06 and _link_gap(1, 2) <= LINK + 0.06,
			"link centres %.3f m and %.3f m apart, ceiling %.2f m"
			% [_link_gap(0, 1), _link_gap(1, 2), LINK])
	check("...and the anchor still holds after being hauled about",
			absf(_anchor.distance_to(_bones[0].global_position) - LINK * 0.5) < 0.12,
			"top link is %.3f m from the anchor"
			% _anchor.distance_to(_bones[0].global_position))
	check("...and the limb is still held after all that", _beam.held_body() == mid,
			"held=%s" % _beam.held_body())
	check("nothing went NaN in the impulse path",
			is_finite(mid.global_position.x) and is_finite(mid.global_position.y)
			and is_finite(tip.global_position.y),
			"mid=%s tip=%s" % [mid.global_position, tip.global_position])
	await shot("limb_pulled_aside")

	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(2)
	check("releasing lets go of the limb", _beam.held_body() == null)
	# A RELEASED PENDULUM SWINGS, so "where is it 1.2 s later" is a coin toss - the
	# first version of this check sampled it at the top of the swing (y=3.694
	# against 2.832 before) and read that as "it did not fall". What is actually
	# true of a limb that has gone limp is that it must PASS THROUGH its hanging
	# height, so the honest measurement is the minimum over a few seconds.
	var low := 1e9
	var t := 0.0
	while t < 3.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		low = minf(low, mid.global_position.y)
	note("    after release the limb swung down through y=%.3f (it hung at %.3f"
			% [low, p0.y])
	note("    before it was grabbed, and was hauled up to %.3f)"
			% mid.global_position.y)
	check("...and it swings back down under gravity", low <= p0.y + 0.15,
			"lowest point after release y=%.3f, it hung at y=%.3f" % [low, p0.y])
	var still := await _settle_rig(9.0)
	note("    the rig came back to rest: %s" % still)
	# Frame the rig for the shot: the search below moves the player about, and a
	# picture of the sky is no use to a critic.
	if await _aim_from_ring(_bones[1]):
		await shot("rig_hanging_again")


# =====================================================================
#  5. it is the CROSSHAIR that decides, not a default
# =====================================================================
## THE RULE UNDER TEST IS "whatever the ray hits is what you get", and the first
## version of this got the premise wrong rather than the rule. It aimed at the far
## limb's centre and asserted the far limb was grabbed - but an unlimited pin chain
## folds, so from that angle the middle limb is in front of the far one and the
## tool correctly grabbed the middle. That is the tool being right and the test
## being wrong. So: cast the ray first, see which limb is genuinely under the
## crosshair, and assert the tool agrees with it - then insist that at least one
## pose finds a limb other than the one test 3 used, or the "it picks the limb"
## claim has not actually been demonstrated.
func _test_other_limb() -> void:
	note("--- 5. the crosshair decides which limb, not a default ---------------")
	# SEARCH FOR THE POSE RATHER THAN ASSUME ONE. An unlimited pin chain settles
	# folded, so which limb is actually visible from a given bearing is not
	# something this scenario gets to decide in advance - it walks a ring of
	# viewpoints around each limb and takes the first from which the crosshair
	# genuinely lands on it. That is also the only honest way to ask the question:
	# the claim is "the beam takes what the crosshair is on", so the crosshair has
	# to demonstrably be on it first.
	await _settle_rig(9.0)
	var found: PhysicsBody3D = null
	for want in [_bones[2], _bones[0], _bones[2]]:
		if not await _aim_from_ring(want):
			continue
		# Re-verify at the instant of use: the rig may have drifted while the
		# search was walking the ring.
		if _ray_target() != want:
			continue
		found = want
		break
	check("a viewpoint exists from which a limb other than the middle one is under"
			+ " the crosshair", found != null,
			"searched a ring of 16 viewpoints around limb_2 and limb_0")
	if found == null:
		return

	var truth := _ray_target()
	check("the crosshair is still on that limb when the click goes in",
			truth == found, "ray=%s wanted=%s"
			% [truth.name if truth else "nothing", found.name])
	if truth == null:
		return
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	var held := _beam.held_body()
	note("    the crosshair ray hits %s; the beam grabbed %s"
			% [truth.name if truth else "nothing", held.name if held else "nothing"])
	check("the beam grabs exactly what the crosshair ray hits",
			held == truth and held != null,
			"ray=%s held=%s" % [truth, held])
	check("...and this time that is NOT the middle limb test 3 grabbed",
			held != _bones[1] and held is PhysicalBone3D,
			"grabbed %s" % (held.name if held else "nothing"))
	await shot("a_different_limb")
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(2)


## SETTLE, FOR BODIES Scenario.settle() CANNOT SEE. The harness helper only
## inspects RigidBody3D - a PhysicalBone3D is not one, so settle() finds nothing
## moving and returns true on its tenth frame no matter what the rig is doing.
## That is what made test 5 flaky: the ring search found a viewpoint from which
## the crosshair really was on a limb, and by the time the grab went in 0.3 s
## later the still-swinging chain had moved out from under it. This watches the
## actual positions.
func _settle_rig(timeout: float = 8.0) -> bool:
	var last: Array[Vector3] = []
	for b in _bones:
		last.append(b.global_position)
	var quiet := 0
	var t := 0.0
	while t < timeout:
		await _tree.physics_frame
		t += 1.0 / 60.0
		var worst := 0.0
		for i in _bones.size():
			worst = maxf(worst, last[i].distance_to(_bones[i].global_position))
			last[i] = _bones[i].global_position
		if worst < 0.0008:
			quiet += 1
			if quiet >= 20:
				return true
		else:
			quiet = 0
	return false


## Walk a ring of viewpoints around `want` and stop at the first one from which
## the crosshair really is on it. Returns false if none of them work.
## THE RING IS 48 VIEWPOINTS, NOT 16, AND THE THIRD DIMENSION IS WHY.
##
## The first version walked 8 bearings at two radii, all at standing eye height
## on the plaza — a purely HORIZONTAL ring. An unlimited pin chain settles
## FOLDED, and a folded chain's middle link spends most poses lying between its
## two neighbours, where every horizontal sightline in the world is blocked by
## one of them and the only clear view is from ABOVE. Measured: this search
## reported "searched 16 viewpoints around limb_1" and returned false on two
## consecutive runs, on a rig whose middle limb was plainly there.
##
## So the ring gains a third radius and, more importantly, two ELEVATIONS: eye
## height, and 1.6 m above it looking down. Nothing about the claim moved — the
## test is still "the beam takes what the crosshair is DEMONSTRABLY on", and it
## still confirms the crosshair is on the limb with its own independent raycast
## before and after committing. It just stopped insisting the only honest place
## to stand is on the floor.
func _aim_from_ring(want: Node3D) -> bool:
	for dy: float in [0.05, 1.65]:
		for r in [3.2, 2.4, 1.8]:
			for i in 8:
				var a := TAU * float(i) / 8.0
				var p := want.global_position + Vector3(cos(a) * r, 0.0, sin(a) * r)
				_player.velocity = Vector3.ZERO
				_player.global_position = Vector3(p.x, Yard.PLAZA_Y + dy, p.z)
				await frames(2)
				_player.look_at_point(want.global_position)
				await frames(3)
				if _ray_target() == want:
					note("    found %s from bearing %.0f deg at %.1f m, %.2f m up"
							% [want.name, rad_to_deg(a), r, dy])
					# A few more frames so the tool's own hover ray has run at
					# this pose, then re-confirm nothing drifted while it did.
					await frames(4)
					if _ray_target() == want:
						return true
	return false


## What the crosshair is really on, computed independently of the tool.
func _ray_target() -> PhysicsBody3D:
	var from: Vector3 = _player.aim_origin()
	var to: Vector3 = from + _player.aim_dir() * GripBeam.MAX_REACH
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [_player.get_rid()]
	var hit := _world.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return null
	return GripBeam.target_of(hit.get("collider"))


# =====================================================================
#  plumbing
# =====================================================================
## Distance between two links' body centres. Bounded above by one segment for as
## long as the pin holds, and unbounded the moment it does not.
func _link_gap(a: int, b: int) -> float:
	return _bones[a].global_position.distance_to(_bones[b].global_position)
