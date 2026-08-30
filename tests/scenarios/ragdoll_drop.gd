extends RagdollScenario

## RAGDOLL — DOES IT FALL LIKE A PERSON?
##
## ART_DIRECTION.md §1: "the comedy comes from ragdolls and physics". A ragdoll
## that falls badly is a failed ragdoll, so this scenario does the one thing
## that actually settles the question: it drops the same rig from four heights,
## waits for each heap to come to rest, photographs it, and measures it.
##
## WHAT "A PLAUSIBLE HEAP" IS, IN NUMBERS. A person who has fallen over is
##   * low   — nothing much above knee height, where standing puts the head at
##             1.7 m and the pelvis at 1.0 m;
##   * open  — sprawled over roughly a body's length of ground, not curled into
##             a knot the size of its own pelvis and not scattered like debris;
##   * whole — every joint still exactly as far from its parent as the rig
##             specified, and every number finite;
##   * legal — knees and elbows on the correct side of straight.
##
## The four together are what stops "it landed" from meaning "it detonated and
## the pieces stopped moving". The knot and the starfish both pass a naive
## "is it lying down" test, and both look terrible.

const HEIGHTS := [0.0, 1.5, 4.0, 9.0]


func run() -> void:
	await boot()
	await _test_the_rig_is_real()
	for h in HEIGHTS:
		await _test_drop_from(float(h))
	await _test_three_outfits()
	await drop_all()
	note("ragdoll_drop complete")


# =====================================================================
#  1. eleven bodies, eleven joints, and the sidecar agrees with the rig
# =====================================================================
func _test_the_rig_is_real() -> void:
	note("--- 1. the rig ------------------------------------------------------")
	# THE CAMERA IS PARKED BEFORE THE RAGDOLL EXISTS, on purpose. A standing
	# ragdoll is standing for about a fifth of a second — it has no muscles, so
	# gravity starts folding it on physics frame one. Hunting for a viewpoint
	# first and photographing second gets you a photograph of a heap labelled
	# "standing", which is what the first run of this scenario produced.
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(0.0, PLAZA + 0.05, 2.6)
	await frames(2)
	player.look_at_point(Vector3(0.0, PLAZA + 1.25, 0.0))
	await frames(2)
	var rag := make_rag(Vector3(0.0, PLAZA, 0.0), "", 180.0)
	check("a ragdoll spawns at all", rag != null)
	if rag == null:
		return
	await frames(1)
	await shot("standing")

	var limbs := rag.limbs()
	check("ART_DIRECTION §5: eleven PhysicalBone3D bodies", limbs.size() == 11,
			"got %d: %s" % [limbs.size(), ", ".join(rag.limb_names())])
	var want := ["pelvis", "torso", "head", "upper_arm_r", "lower_arm_r",
			"upper_arm_l", "lower_arm_l", "upper_leg_r", "lower_leg_r",
			"upper_leg_l", "lower_leg_l"]
	var missing := PackedStringArray()
	for n in want:
		if rag.limb(n) == null:
			missing.append(n)
	check("...and they are §5's eleven: pelvis, torso, head, upper/lower arms and legs",
			missing.is_empty(), "missing: %s" % ", ".join(missing))

	# THE TRAP FROM NOTES.md: a PhysicalBone3D whose bone_name resolved to -1
	# spawns, collides and raycasts exactly like a limb, and has no joint at all.
	var unresolved := PackedStringArray()
	var not_sim := PackedStringArray()
	for b in limbs:
		if b.get_bone_id() < 0:
			unresolved.append(b.name)
		if not b.get_simulate_physics():
			not_sim.append(b.name)
	check("every limb resolved its bone against the skeleton",
			unresolved.is_empty(), "unresolved: %s" % ", ".join(unresolved))
	check("...and every limb is simulating, not being posed by the skeleton",
			not_sim.is_empty(), "kinematic: %s" % ", ".join(not_sim))
	var jointed := 0
	for b in limbs:
		if b.joint_type != PhysicalBone3D.JOINT_TYPE_NONE:
			jointed += 1
	check("ten joints, one free root", jointed == 10, "%d jointed limbs" % jointed)

	var total := 0.0
	for b in limbs:
		total += b.mass
	note("    total mass %.2f kg over %d bodies; the sidecar says %.2f"
			% [total, limbs.size(), float(Ragdoll.meta()["total_mass"])])
	check("the rig weighs what a 1.78 m adult weighs", total > 55.0 and total < 100.0,
			"%.2f kg" % total)
	check("...and the built rig agrees with the sidecar to the gram",
			absf(total - float(Ragdoll.meta()["total_mass"])) < 0.01,
			"built %.4f vs sidecar %.4f" % [total, float(Ragdoll.meta()["total_mass"])])

	# Straight after spawn, before gravity has done much: standing.
	var head_y := rag.limb("head").global_position.y - PLAZA
	note("    one frame after spawn the head sits at %.3f m" % head_y)
	# WHICH WAY IS FORWARD, settled by measurement rather than by convention.
	# The mesh's own bounding box is asymmetric front-to-back (toes and cap brim
	# stick out one way, heels the other), so its z range names the facing
	# direction the export actually produced - and every joint's flexion sign
	# is written against that.
	var mesh_box := rag.mesh_instance.mesh.get_aabb()
	note("    the bind-pose mesh spans x=[%.3f %.3f] y=[%.3f %.3f] z=[%.3f %.3f]"
			% [mesh_box.position.x, mesh_box.end.x, mesh_box.position.y,
			mesh_box.end.y, mesh_box.position.z, mesh_box.end.z])
	check("the export faces Godot -Z, the way every character-shaped thing here does",
			absf(mesh_box.position.z) > absf(mesh_box.end.z),
			"toes/brim reach z=%.3f, heels z=%.3f - a -Z-facing model has the"
			% [mesh_box.position.z, mesh_box.end.z]
			+ " longer reach on the NEGATIVE side")
	check("it spawns standing on its feet, not folded up",
			head_y > 1.4 and head_y < 1.85, "head at %.3f m" % head_y)
	check_intact(rag, "spawn", 0.01)

	# Nothing is allowed to be inside anything else at rest, or the solver's
	# first job on frame one is to blow the rig apart. This is the check that
	# would catch a limb capsule authored too fat.
	var overlaps := PackedStringArray()
	var space := world.get_world_3d().direct_space_state
	for b in limbs:
		var q := PhysicsShapeQueryParameters3D.new()
		var cs: CollisionShape3D = b.get_node("col")
		q.shape = cs.shape
		q.transform = cs.global_transform
		q.exclude = [b.get_rid()]
		q.collide_with_bodies = true
		var hits := space.intersect_shape(q, 12)
		for h in hits:
			var other: Object = (h as Dictionary).get("collider")
			if other is PhysicalBone3D and Ragdoll.of_limb(other) == rag:
				# BOTH DIRECTIONS. `add_collision_exception_with` registers the
				# pair on the caller only, so a pelvis never lists the torso
				# that excused itself from colliding with it, and asking one
				# side reports three phantom overlaps.
				var pb := other as PhysicsBody3D
				if not (b.get_collision_exceptions().has(other)
						or pb.get_collision_exceptions().has(b)):
					overlaps.append("%s/%s" % [b.name, (other as Node).name])
	check("no two limbs that are allowed to collide start out inside each other",
			overlaps.is_empty(), "overlapping: %s" % ", ".join(overlaps))

	# ...and now let it fold up where it stands, which is the other half of
	# "it spawns as a person": a rig with no muscles has to fall over.
	await rest(rag, 10.0)
	var d := report(rag, "stood_up")
	check("a ragdoll left standing falls over by itself", d.top < 0.95,
			"the highest limb is still %.2f m up" % d.top)
	await frame_rag(rag, 2.6)
	await shot("collapsed_where_it_stood")
	await drop_all()


# =====================================================================
#  2. the drops
# =====================================================================
func _test_drop_from(h: float) -> void:
	note("--- 2. dropped from %.1f m ------------------------------------------" % h)
	var tag := "%.0fm" % h
	var rag := make_rag(Vector3(6.0, PLAZA + h, -4.0), "", 25.0)
	if rag == null:
		return
	# A dead-vertical drop onto both feet is the one starting condition a real
	# fall never has, and it hides everything. So the rig is thrown AND tipped:
	# a translation nobody would notice on its own, plus a rigid spin, because
	# in free fall a pure translation changes nothing at all (every limb takes
	# the same g, so the pose is frozen the whole way down and the ragdoll
	# arrives standing to attention). The spin is what makes limbs swing.
	rag.shove(Vector3(0.9, 0.0, 0.4) * (18.0 if h > 0.5 else 26.0))
	rag.spin(Vector3(0.55, 0.35, -1.9) * (1.0 if h > 0.5 else 0.45))
	await frames(2)
	if h >= 4.0:
		await wait(0.35)
		await frame_rag(rag, 5.0)
		await shot("falling_" + tag)

	var still := await rest(rag, 16.0)
	check("[%s] the heap comes to rest" % tag, still,
			"16 s was not enough for the rig to stop moving")
	var d := report(rag, tag)

	check("[%s] it ends up ON THE GROUND, not standing" % tag, d.top < 0.95,
			"the highest limb is %.2f m up; a standing figure's head is at 1.70 m" % d.top)
	check("[%s] ...and lying on the plaza, not sunk into it" % tag,
			d.low > -0.22, "the lowest limb centre is %.2f m" % d.low)
	check("[%s] ...sprawled like a body, not curled into a knot" % tag,
			d.spread > 0.55, "the heap's footprint is only %.2f m across" % d.spread)
	check("[%s] ...and not scattered like debris" % tag, d.spread < 2.4,
			"the heap's footprint is %.2f m across; the rig is 1.78 m tall" % d.spread)
	check_intact(rag, tag)
	check_hinges(rag, tag)

	await frame_rag(rag, 2.6)
	await shot("heap_" + tag)
	await drop_all()


# =====================================================================
#  3. a few outfits (§3 gives ragdoll clothing three tones)
# =====================================================================
func _test_three_outfits() -> void:
	note("--- 3. the outfits --------------------------------------------------")
	var ids := Ragdoll.outfits()
	check("§3's three workwear tones each make an outfit", ids.size() >= 3,
			"got %s" % ", ".join(ids))
	var made: Array[Ragdoll] = []
	for i in ids.size():
		var r := make_rag(Vector3(-2.0 + 2.0 * i, PLAZA + 0.02, 2.0), ids[i], 180.0)
		if r != null:
			made.append(r)
	check("...and all of them spawn", made.size() == ids.size())
	if made.is_empty():
		return
	await frames(4)

	# The recolour has to actually reach the mesh, or "a few outfits" is a
	# label on three identical ragdolls. Read the albedo back off the surface
	# overrides rather than trusting that the call was made.
	var seen := {}
	for r in made:
		var hexes := PackedStringArray()
		var mesh := r.mesh_instance.mesh
		for i in mesh.get_surface_count():
			var om := r.mesh_instance.get_surface_override_material(i)
			if om is StandardMaterial3D:
				hexes.append((om as StandardMaterial3D).albedo_color.to_html(false))
		seen[r.outfit] = ", ".join(hexes)
		note("    %-12s -> %s" % [r.outfit, seen[r.outfit]])
	check("each outfit paints a different set of clothing surfaces",
			seen.size() == made.size() and _all_distinct(seen.values()),
			"%s" % seen)
	var tones := ["3d5a80", "6e4a52", "5c6e4a", "4a4c52"]
	var off_palette := PackedStringArray()
	for v in seen.values():
		for hx in String(v).split(", "):
			if hx != "" and not tones.has(hx):
				off_palette.append(hx)
	check("...and every one of them is a §3 colour, not an invented hue",
			off_palette.is_empty(), "off-palette: %s" % ", ".join(off_palette))

	# HELD FOR THE PHOTOGRAPH, and that is not a cheat — it is the freeze from
	# §9's interaction bar, applied to all eleven limbs, and it is the only way
	# to photograph a standing ragdoll from two positions. A ragdoll has no
	# muscles: left alone it is on the floor before the camera has walked round.
	for r in made:
		r.freeze_all(true)
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(0.0, PLAZA + 0.05, 6.4)
	await frames(2)
	player.look_at_point(Vector3(0.0, PLAZA + 0.9, 2.0))
	await frames(3)
	await shot("outfits_standing")
	# One close, square-on portrait, because §5 asks for a "friendly-neutral
	# face" and nothing at 6 m can show whether that is true.
	player.global_position = Vector3(0.0, PLAZA + 0.05, 3.5)
	await frames(2)
	player.look_at_point(Vector3(0.0, PLAZA + 1.58, 2.0))
	await frames(3)
	await shot("face")
	for r in made:
		r.freeze_all(false)
	await frames(2)
	for r in made:
		r.shove(Vector3(0.0, 0.0, 1.0) * 20.0)
		r.spin(Vector3(-2.2, 0.4, 0.0))
	for r in made:
		await rest(r, 10.0)
	player.look_at_point(Vector3(0.0, PLAZA + 0.2, 3.2))
	await frames(3)
	await shot("outfits_heaped")
	for r in made:
		check_intact(r, r.outfit)
		check_hinges(r, r.outfit)


func _all_distinct(values: Array) -> bool:
	var seen := {}
	for v in values:
		if seen.has(v):
			return false
		seen[v] = true
	return true
