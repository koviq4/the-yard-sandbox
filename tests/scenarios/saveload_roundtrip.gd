extends ToolScenario
## SAVE / LOAD — THE WHOLE SCENE, INCLUDING EVERY KIND OF CONSTRAINT.
##
## One of everything the game can make goes into the yard, the yard is written
## to a named slot, the yard is cleared, and the slot is loaded back. Then the
## world before and the world after are compared FIELD BY FIELD - not "there are
## nine props again", but every prop's id, position, frozen flag, material,
## colour and mass, and every constraint's ends AND its own settings: a rope's
## length, a hinge's axis, a wheel's key and torque, a thruster's power, a
## balloon's lift and hue, a charge's radius and strength.
##
## A save that restores nine props and forgets which key the wheels are on is a
## save that loads a sculpture instead of a machine. `saveload_cart.gd` is the
## end-to-end proof of that (save the cart, load it, drive it); this scenario is
## the field-by-field one, because a driving test only fails on the fields the
## cart happens to use.
##
## THE FORMAT IS VERSIONED FROM THE FIRST LINE, and the last phase here proves
## the version is load-bearing rather than decorative: a slot claiming a version
## this build does not know is REFUSED, whole, rather than half-restored.

const SLOT := "roundtrip_test"

var before := ""
var uids: Array = []


func run() -> void:
	await boot()
	await _reset()
	await _build()
	await _t_save()
	await _t_clear_and_load()
	await _t_load_again()
	await _t_state_and_velocity()
	await _t_ragdolls()
	await _t_refusals()
	note("saveload_roundtrip complete")


func _reset() -> void:
	await clear_props()
	Sandbox.cleanup()
	await frames(4)


func put(id: String, x: float, z: float, lift: float = 0.01) -> RigidBody3D:
	var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
	var at := Vector3(x, Yard.PLAZA_Y + half + lift, z)
	var body := Props.spawn(id, Transform3D(Basis.IDENTITY, at))
	body.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	body.freeze = true
	body.set_meta("gripbeam_frozen", true)
	await frames(2)
	body.global_transform = Transform3D(Basis.IDENTITY, at)
	await frames(2)
	return body


# =====================================================================
#  the descriptor — what "the same world" means, in full
# =====================================================================
func describe() -> String:
	var lines: Array = []
	for p in Props.all_props():
		var rb := p as RigidBody3D
		lines.append("prop %s at %s frozen=%s kind=%s tint=%s mass=%.3f"
				% [SandboxProp.prop_id(rb), _v(rb.global_position),
						SandboxProp.frozen(rb), SandboxProp.kind_of(rb),
						SandboxProp.tint_of(rb), SandboxProp.mass_of(rb)])
	for c in ToolConstraint.all(_tree):
		lines.append(_describe_link(c as ToolConstraint))
	lines.sort()
	return "\n".join(PackedStringArray(lines))


static func _v(p: Vector3) -> String:
	return "(%.3f %.3f %.3f)" % [p.x, p.y, p.z]


func _describe_link(l: ToolConstraint) -> String:
	var ends := "%s -> %s" % [_end(l.body_a), _end(l.body_b)]
	var extra := ""
	match l.kind:
		"rope":
			extra = "len=%.4f" % (l as RopeLink).length
		"axis":
			extra = "axis=%s pivot=%s" % [_v((l as AxisLink).world_axis()),
					_v((l as AxisLink).pin_position())]
		"ballsocket":
			extra = "anchor=%s" % _v((l as BallSocketLink).world_anchor())
		"wheel":
			var w := l as WheelLink
			extra = "slot=%d/%d torque=%.1f speed=%.1f flip=%s" \
					% [w.slot, w.slot_back, w.torque, w.top_speed, w.flip]
		"thruster":
			var t := l as ThrusterLink
			extra = "slot=%d power=%.1f" % [t.slot, t.power]
		"balloon":
			var b := l as BalloonLink
			extra = "lift=%.1f string=%.2f hue=%d" % [b.lift_kg, b.string_len, b.hue]
		"button":
			extra = "slot=%d" % (l as ButtonLink).slot
		"charge":
			var d := l as DynamiteLink
			extra = "slot=%d radius=%.1f strength=%.1f" % [d.slot, d.radius, d.strength]
	return "link %s %s %s" % [l.kind, ends, extra]


func _end(b: Node) -> String:
	if b == null or not is_instance_valid(b):
		return "-"
	return "%s@%s" % [SandboxProp.prop_id(b), _v((b as Node3D).global_position)]


# =====================================================================
#  build one of everything
# =====================================================================
func _build() -> void:
	note("--- building one of everything ---------------------------------------")
	var a := await put("prop_crate_wood", 0.0, 0.0)
	var b := await put("prop_crate_metal", 0.0, 1.15)
	var c := await put("prop_crate_wood_large", 3.6, 1.15)
	var d := await put("prop_crate_wood_small", -3.0, 0.0)

	# ...and one prop the C context menu has been over, so the material, the
	# colour and the mass override all go through the same round trip.
	SandboxProp.set_kind(d, "plastic")
	SandboxProp.set_tint(d, "#3d6ec9")
	SandboxProp.nudge_mass(d, 3)
	await frames(2)
	note("    the small crate is now %s %s at %.2f kg" % [SandboxProp.kind_of(d),
			SandboxProp.tint_of(d), SandboxProp.mass_of(d)])

	check("cycled to the Weld tool", await pick_tool("Weld"), mount.active_name())
	check("weld", await click_prop(a, 4.2) and await click_prop(b, 4.2)
			and constraints_of("weld") == 1, "%d" % constraints_of("weld"))

	check("cycled to the Rope tool", await pick_tool("Rope"), mount.active_name())
	check("rope", await click_prop(b, 4.2) and await click_prop(c, 4.8)
			and constraints_of("rope") == 1, "%d" % constraints_of("rope"))

	check("cycled to the Axis tool", await pick_tool("Axis"), mount.active_name())
	check("hinge", await click_prop(c, 4.8) and await click_prop(d, 4.4)
			and constraints_of("axis") == 1, "%d" % constraints_of("axis"))

	check("cycled to the Ball Socket tool", await pick_tool("Ball Socket"),
			mount.active_name())
	check("ball socket", await click_prop(d, 4.4) and await click_prop(c, 4.8)
			and constraints_of("ballsocket") == 1, "%d" % constraints_of("ballsocket"))

	check("cycled to the No-Collide tool", await pick_tool("No-Collide"),
			mount.active_name())
	check("no-collide", await click_prop(a, 4.2) and await click_prop(c, 4.8)
			and constraints_of("nocollide") == 1, "%d" % constraints_of("nocollide"))

	check("cycled to the Wheel tool", await pick_tool("Wheel"), mount.active_name())
	check("wheel", not (await click_face(a, Vector3.LEFT)).is_empty()
			and links_of("wheel").size() == 1, "%d" % links_of("wheel").size())

	check("cycled to the Thruster tool", await pick_tool("Thruster"), mount.active_name())
	check("thruster", not (await click_face(c, Vector3.RIGHT)).is_empty()
			and links_of("thruster").size() == 1, "%d" % links_of("thruster").size())

	check("cycled to the Balloon tool", await pick_tool("Balloon"), mount.active_name())
	check("balloon", not (await click_top(b)).is_empty()
			and links_of("balloon").size() == 1, "%d" % links_of("balloon").size())

	check("cycled to the Button tool", await pick_tool("Button"), mount.active_name())
	check("button", await _click_ground(Vector3(7.0, Yard.PLAZA_Y, 0.0))
			and links_of("button").size() == 1, "%d" % links_of("button").size())

	check("cycled to the Dynamite tool", await pick_tool("Dynamite"), mount.active_name())
	check("charge", await _click_ground(Vector3(7.0, Yard.PLAZA_Y, 2.4))
			and links_of("charge").size() == 1, "%d" % links_of("charge").size())

	uids = []
	for p in Props.all_props():
		uids.append(SandboxProp.ensure_uid(p))
	note("    %d props, %d constraints" % [Props.all_props().size(),
			ToolConstraint.all(_tree).size()])
	await shot("built")


func _click_ground(at: Vector3) -> bool:
	for back in [1.9, 2.6, 1.4, 3.2]:
		await stand(at + Vector3(back, Yard.PLAZA_Y + 0.05, 0.0), at)
		await aim_at(at)
		var hit := mount.aim()
		if hit.is_empty():
			continue
		if SandboxTool.body_of_collider(hit.get("collider")) != null:
			continue
		await click(MOUSE_BUTTON_LEFT)
		await frames(6)
		return true
	return false


# =====================================================================
#  save
# =====================================================================
func _t_save() -> void:
	note("--- saving -----------------------------------------------------------")
	# THE BASELINE IS TAKEN IN THE SAME FRAME AS THE SAVE, and it has to be.
	# The game never pauses, so the balloon in this world is genuinely rising
	# while the test runs - measured, 0.064 m between the end of the build and
	# the save. Comparing a save against a world that has moved on since would
	# be measuring the clock, not the round trip.
	check("the slot saves", Sandbox.save_slot(SLOT))
	before = describe()
	check("...and the file is on disk", Sandbox.slot_exists(SLOT),
			Sandbox.slot_path(SLOT))
	check("...and the slot is listed", Sandbox.list_slots().has(Sandbox.slot_key(SLOT)),
			"%s" % [Sandbox.list_slots()])

	var text := FileAccess.get_file_as_string(Sandbox.slot_path(SLOT))
	var parsed: Variant = JSON.parse_string(text)
	check("the file is JSON", typeof(parsed) == TYPE_DICTIONARY)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data: Dictionary = parsed
	check("...carrying a format version a later wave can read",
			int(data.get("version", 0)) == SandboxState.VERSION,
			"version %s" % data.get("version"))
	check("...every prop", (data.get("props", []) as Array).size()
			== Props.all_props().size(),
			"%d in the file, %d in the world" % [(data.get("props", []) as Array).size(),
					Props.all_props().size()])
	# The file holds the player's constraints, NOT the private sub-links the
	# thruster, the button, the charge and the balloon build for themselves -
	# those are rebuilt by their owners. See SandboxState's ordering rule 2.
	note("    %d links in the file, %d constraint nodes in the world"
			% [(data.get("links", []) as Array).size(), ToolConstraint.all(_tree).size()])
	check("...and the ten constraints the player made, without the sub-links "
			+ "their owners rebuild themselves",
			(data.get("links", []) as Array).size() == 10,
			"%d links" % (data.get("links", []) as Array).size())
	note("    file is %d bytes" % text.length())


# =====================================================================
#  clear and load
# =====================================================================
func _t_clear_and_load() -> void:
	note("--- clearing and loading back ----------------------------------------")
	Sandbox.cleanup()
	await frames(8)
	check("the yard is empty before the load", Props.all_props().is_empty()
			and ToolConstraint.all(_tree).is_empty(),
			"%d props, %d constraints" % [Props.all_props().size(),
					ToolConstraint.all(_tree).size()])
	await shot("cleared")

	# ...and the comparison is taken in the same frame as the LOAD, for exactly
	# the same reason: the restored balloon starts rising again immediately.
	check("the slot loads", Sandbox.load_slot(SLOT))
	var after := describe()
	await frames(6)
	await shot("loaded")
	check("EVERY PROP AND EVERY CONSTRAINT CAME BACK IDENTICAL", after == before,
			_diff(before, after))
	check("...and the bindings with them", not bus().slot_map().is_empty(),
			"%s" % [bus().slot_map()])
	note("    bindings: %s" % [bus().slot_map()])

	# Identity survives the round trip too, which is what lets the undo stack
	# still make sense across a load.
	var kept := 0
	for u in uids:
		if SandboxProp.by_uid(_tree, "prop", int(u)) != null:
			kept += 1
	check("...and every prop kept its session id", kept == uids.size(),
			"%d of %d" % [kept, uids.size()])


## The first line that differs, which is what you want in a result file rather
## than two hundred lines of identical text.
static func _diff(want: String, got: String) -> String:
	var a := want.split("\n")
	var b := got.split("\n")
	for i in maxi(a.size(), b.size()):
		var x: String = a[i] if i < a.size() else "(missing)"
		var y: String = b[i] if i < b.size() else "(missing)"
		if x != y:
			return "line %d: want '%s' got '%s' (%d vs %d lines)" % [i, x, y,
					a.size(), b.size()]
	return "identical"


# =====================================================================
#  loading twice must not stack two worlds
# =====================================================================
func _t_load_again() -> void:
	note("--- loading the same slot again --------------------------------------")
	var n := Props.all_props().size()
	check("the slot loads a second time", Sandbox.load_slot(SLOT))
	var after := describe()
	check("...replacing the world rather than adding to it",
			Props.all_props().size() == n, "%d -> %d props"
					% [n, Props.all_props().size()])
	check("...and it is still the same world", after == before,
			_diff(before, after))
	await frames(6)


# =====================================================================
#  velocity, and the things the context menu changes
# =====================================================================
func _t_state_and_velocity() -> void:
	note("--- velocity and the context menu's fields ---------------------------")
	await _reset()
	var flying := await put("prop_barrel_plastic", 0.0, 0.0, 3.0)
	flying.freeze = false
	flying.set_meta("gripbeam_frozen", false)
	flying.linear_velocity = Vector3(2.5, 4.0, -1.5)
	flying.angular_velocity = Vector3(0.0, 3.0, 0.0)
	var still := await put("prop_crate_wood", 3.0, 0.0)
	SandboxProp.set_kind(still, "metal")
	SandboxProp.set_tint(still, "#d9b83a")
	SandboxProp.set_mass(still, 12.5)
	await frames(1)

	# Read the velocities in the same frame as the save: the barrel is falling
	# while this runs, so "what it had when I set it" and "what it had when it
	# was saved" are 0.7 m/s apart by now.
	var lv := flying.linear_velocity
	var av := flying.angular_velocity
	check("saved the small world", Sandbox.save_slot("state_test"))
	Sandbox.cleanup()
	await frames(6)
	check("loaded it back", Sandbox.load_slot("state_test"))

	var back_flying: RigidBody3D = null
	var back_still: RigidBody3D = null
	for p in Props.all_props():
		if SandboxProp.prop_id(p) == "prop_barrel_plastic":
			back_flying = p
		else:
			back_still = p
	check("the moving prop came back", back_flying != null)
	if back_flying != null:
		check_vec_near("...with its linear velocity", back_flying.linear_velocity, lv, 0.05)
		check_vec_near("...and its angular velocity", back_flying.angular_velocity, av, 0.05)
		check("...and unfrozen, the way it was saved", not back_flying.freeze)
	check("the edited prop came back", back_still != null)
	if back_still != null:
		check("...with the material the menu gave it",
				SandboxProp.kind_of(back_still) == "metal",
				SandboxProp.kind_of(back_still))
		check("...the colour", SandboxProp.tint_of(back_still) == "#d9b83a",
				SandboxProp.tint_of(back_still))
		check_near("...and the mass", SandboxProp.mass_of(back_still), 12.5, 0.01)
		check("...still frozen", SandboxProp.frozen(back_still))
		check("...and its physics material really is metal's",
				back_still.physics_material_override != null
						and is_equal_approx(back_still.physics_material_override.friction,
								float(Props.PHYSICS_PROFILE["metal"]["friction"])),
				"friction %.3f" % (back_still.physics_material_override.friction
						if back_still.physics_material_override != null else -1.0))
	await shot("state")


# =====================================================================
#  RAGDOLLS — the pose, the outfit and the pinned limbs
# =====================================================================
## A RAGDOLL IS NOT IN GROUP `prop` AND WAS THEREFORE INVISIBLE TO THIS FILE.
## `capture()` walked group `prop`, a ragdoll is eleven `PhysicalBone3D`s under
## a `Skeleton3D`, and a slot saved with three of them in the yard came back with
## none. Format version 2 adds `rags`.
##
## WHAT IS ACTUALLY BEING TESTED IS THE POSE, not the presence. §9's interaction
## bar is "pose and freeze a ragdoll limb by limb", so a restore that put a
## bind-pose mannequin back where a posed body was would be worse than not
## restoring it at all — it would look like it had worked. So this drops a
## ragdoll, tumbles it into a real heap, pins two limbs, and then compares the
## world transform of all ELEVEN bodies across the round trip, plus which limbs
## are frozen, plus the outfit.
func _t_ragdolls() -> void:
	note("--- ragdolls ---------------------------------------------------------")
	await _reset()
	check("the yard has no ragdolls to start with",
			_tree.get_nodes_in_group("ragdoll").is_empty())

	var rag := Ragdoll.spawn(Transform3D(Basis(Vector3.UP, deg_to_rad(35.0)),
			Vector3(0.0, Yard.PLAZA_Y + 1.7, 0.0)), "yard_maroon")
	check("a ragdoll went into the yard", rag != null)
	if rag == null:
		return
	# A FALL NEEDS ANGULAR MOMENTUM (see the ragdoll wave's notes): a rig dropped
	# with a pure translation arrives standing to attention, and a pose that is
	# the bind pose proves nothing about whether the pose was saved.
	rag.spin(Vector3(2.4, 0.8, 1.3))
	var landed := await rag.settled(_tree, 10.0)
	note("    the ragdoll landed (settled=%s), pelvis at %.2f m, worst joint gap %.4f m"
			% [landed, rag.limb("pelvis").global_position.y - Yard.PLAZA_Y,
					float(rag.worst_joint_gap()["gap"])])

	# ...and then pinned limb by limb, which is the thing §9 names.
	rag.freeze_limb("lower_arm_r", true)
	rag.freeze_limb("upper_leg_l", true)
	await frames(6)
	var frozen_before := rag.frozen_limbs()
	frozen_before.sort()
	check("two limbs are pinned before the save", frozen_before.size() == 2,
			"%s" % [frozen_before])

	# A second rig in a DIFFERENT outfit, so "the outfit came back" cannot pass
	# by both of them defaulting to the same one.
	var rag2 := Ragdoll.spawn(Transform3D(Basis.IDENTITY,
			Vector3(2.6, Yard.PLAZA_Y + 0.05, 1.5)), "yard_olive")
	check("a second ragdoll, in another outfit", rag2 != null
			and rag2.outfit != rag.outfit, "%s vs %s"
					% [rag2.outfit if rag2 != null else "-", rag.outfit])
	if rag2 != null:
		await rag2.settled(_tree, 8.0)

	var pose_before := _pose(rag)
	var uid := SandboxProp.ensure_uid(rag)
	var uid2 := SandboxProp.ensure_uid(rag2) if rag2 != null else 0
	await shot("ragdolls_before")

	check("the slot saves with the ragdolls in it", Sandbox.save_slot("ragdoll_test"))
	var text := FileAccess.get_file_as_string(Sandbox.slot_path("ragdoll_test"))
	var parsed: Variant = JSON.parse_string(text)
	var data: Dictionary = parsed if typeof(parsed) == TYPE_DICTIONARY else {}
	check("...and the file really carries them",
			(data.get("rags", []) as Array).size() == 2,
			"%d in the file" % (data.get("rags", []) as Array).size())
	check("...each with all eleven of its bodies",
			not (data.get("rags", []) as Array).is_empty()
					and ((data["rags"][0] as Dictionary).get("limbs", []) as Array).size() == 11,
			"%d limbs" % (((data["rags"][0] as Dictionary).get("limbs", []) as Array).size()
					if not (data.get("rags", []) as Array).is_empty() else -1))

	Sandbox.cleanup()
	await frames(8)
	check("CLEANUP TAKES THE RAGDOLLS WITH IT",
			_tree.get_nodes_in_group("ragdoll").is_empty(),
			"%d left" % _tree.get_nodes_in_group("ragdoll").size())

	check("the slot loads", Sandbox.load_slot("ragdoll_test"))
	await frames(8)
	check("both ragdolls came back",
			_tree.get_nodes_in_group("ragdoll").size() == 2,
			"%d" % _tree.get_nodes_in_group("ragdoll").size())

	var back := SandboxProp.by_uid(_tree, "ragdoll", uid) as Ragdoll
	var back2 := SandboxProp.by_uid(_tree, "ragdoll", uid2) as Ragdoll
	check("...and each is the same ragdoll it was", back != null and back2 != null)
	if back == null:
		return
	check("...wearing the outfit it was saved in", back.outfit == "yard_maroon"
			and (back2 == null or back2.outfit == "yard_olive"),
			"%s / %s" % [back.outfit, back2.outfit if back2 != null else "-"])
	check("...with all eleven bodies", back.limbs().size() == 11,
			"%d limbs" % back.limbs().size())

	# THE POSE, BODY BY BODY. Not the root transform — a rig restored by its
	# root alone comes back standing up, which is the failure this measures.
	var pose_after := _pose(back)
	var worst_m := 0.0
	var worst_deg := 0.0
	var worst_bone := ""
	for name in pose_before.keys():
		if not pose_after.has(name):
			worst_bone = "%s (missing)" % name
			worst_m = 1e9
			continue
		var d := drift(pose_before[name] as Transform3D, pose_after[name] as Transform3D)
		if float(d[0]) > worst_m:
			worst_m = float(d[0])
			worst_deg = float(d[1])
			worst_bone = String(name)
	note("    worst limb: %s moved %.5f m / %.3f deg across the round trip"
			% [worst_bone, worst_m, worst_deg])
	check("A POSED RAGDOLL COMES BACK IN THAT POSE, LIMB BY LIMB",
			worst_m < 0.005 and worst_deg < 1.0,
			"worst %s: %.5f m / %.3f deg" % [worst_bone, worst_m, worst_deg])

	var frozen_after := back.frozen_limbs()
	frozen_after.sort()
	check("...with the SAME limbs still pinned",
			"%s" % [frozen_after] == "%s" % [frozen_before],
			"%s, was %s" % [frozen_after, frozen_before])
	# ...and pinned MEANS pinned: the whole rig hangs off them.
	var pinned := back.limb("lower_arm_r")
	var was_at := pinned.global_position
	await frames(60)
	check("...and a pinned limb really is holding still",
			pinned.global_position.distance_to(was_at) < 0.001,
			"%.6f m" % pinned.global_position.distance_to(was_at))

	# The rig must not be pulled apart by having been teleported into its pose.
	var gap := back.worst_joint_gap()
	check("...and no joint was pulled apart by the restore",
			float(gap["gap"]) < 0.02 and back.all_finite(),
			"worst is %s at %.4f m" % [gap["bone"], gap["gap"]])
	await shot("ragdolls_after")


## Every limb's world transform, by bone name.
func _pose(rag: Ragdoll) -> Dictionary:
	var out := {}
	for name in rag.limb_names():
		var pb := rag.limb(String(name))
		if pb != null and is_instance_valid(pb):
			out[String(name)] = pb.global_transform
	return out


# =====================================================================
#  refusals — a slot that is not there, and one from the future
# =====================================================================
func _t_refusals() -> void:
	note("--- refusals ---------------------------------------------------------")
	var n := Props.all_props().size()
	check("loading a slot that does not exist is refused",
			not Sandbox.load_slot("no_such_slot_here"))
	check("...without touching the world", Props.all_props().size() == n,
			"%d -> %d" % [n, Props.all_props().size()])

	# A slot written by a LATER version of the format. It must be refused whole:
	# half-restoring a world you cannot read is worse than not loading it.
	var future := Sandbox.slot_path("from_the_future")
	DirAccess.make_dir_recursive_absolute(
			ProjectSettings.globalize_path(Sandbox.SAVE_DIR))
	var f := FileAccess.open(future, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": SandboxState.VERSION + 99,
			"props": [], "links": []}))
	f.close()
	check("a slot from a newer format version is refused",
			not Sandbox.load_slot("from_the_future"))
	check("...and the world is still standing", Props.all_props().size() == n,
			"%d -> %d" % [n, Props.all_props().size()])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(future))
