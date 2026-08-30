extends RagdollScenario

## POSE AND FREEZE A RAGDOLL LIMB BY LIMB.
##
## ART_DIRECTION.md §9's interaction bar asks a critic to "pose and freeze a
## ragdoll limb by limb", and the brief repeats it: freeze an arm in place while
## the rest hangs. That is a stronger claim than "freeze a prop", because the
## frozen limb has to keep WORKING as part of the rig — the ten joints hanging
## off it must still hold, so the rest of the body dangles from the arm you
## pinned instead of dropping off it.
##
## THE ONE-LINE REASON THIS NEEDED CODE. Freezing a prop puts its body into
## BODY_MODE_STATIC. Doing that to a PhysicalBone3D breaks the joint attached to
## it — NOTES.md recorded that from the grip_limb rig, and a frozen shoulder
## would drop the forearm on the floor. The freeze path for a limb therefore
## uses BODY_MODE_KINEMATIC, which is infinite mass to the solver AND still a
## live body. This scenario is what proves the difference is real: it freezes
## ONE limb and then measures that every other limb is still attached to it.
##
## Hard rule 6 is measured here on pixels with NO BEAM IN THE FRAME, which is
## the confound-free version of the measurement `ragdoll_grab.gd` has to make
## while a beam is drawn over the limb it is reading.

var _rag: Ragdoll


func run() -> void:
	await boot()
	await _test_freeze_one_arm()
	await _test_the_frozen_limb_is_visible()
	await _test_pose_a_second_limb()
	await _test_thaw()
	await drop_all()
	note("ragdoll_freeze complete")


# =====================================================================
#  1. one arm frozen, the rest hangs off it
# =====================================================================
func _test_freeze_one_arm() -> void:
	note("--- 1. freeze one arm, the rest hangs -------------------------------")
	_rag = make_rag(Vector3(-4.0, PLAZA + 2.05, 3.0), "yard_olive", 40.0)
	check("a ragdoll to freeze", _rag != null)
	if _rag == null:
		return
	var arm := _rag.limb("upper_arm_l")
	var where := arm.global_position
	# Frozen on the frame it spawns, i.e. before gravity has moved anything, so
	# "it stayed where it was put" is a measurement and not a guess.
	Ragdoll.set_limb_frozen(arm, true)
	await frames(2)
	check("the frozen limb reports itself frozen",
			arm.has_meta("gripbeam_frozen") and bool(arm.get_meta("gripbeam_frozen")))
	check("...and it is the ONLY frozen limb",
			_rag.frozen_limbs().size() == 1,
			"frozen: %s" % ", ".join(_rag.frozen_limbs()))

	var settled_ok := await calm(_rag, 16.0)
	check("the body stops swinging under the frozen arm", settled_ok)
	var drift := where.distance_to(arm.global_position)
	note("    the frozen upper arm moved %.5f m while 77 kg of ragdoll hung off it"
			% drift)
	check("A FROZEN LIMB DOES NOT MOVE, whatever is hanging on it",
			drift < 0.005, "it moved %.5f m" % drift)

	# ...and the other half of the claim: everything else really is hanging.
	var pelvis := _rag.limb("pelvis")
	var feet := _rag.limb("lower_leg_r")
	note("    frozen arm at y=%.3f, pelvis at y=%.3f, right shin at y=%.3f"
			% [arm.global_position.y, pelvis.global_position.y, feet.global_position.y])
	check("the rest of the ragdoll HANGS from it rather than falling off it",
			pelvis.global_position.y < arm.global_position.y
			and pelvis.global_position.y > PLAZA + 0.2,
			"pelvis y=%.3f, frozen arm y=%.3f, plaza y=%.2f"
			% [pelvis.global_position.y, arm.global_position.y, PLAZA])
	check("...and it is still hanging BY that arm - the joints held",
			arm.global_position.distance_to(pelvis.global_position) < 0.9,
			"the pelvis is %.3f m from the frozen arm"
			% arm.global_position.distance_to(pelvis.global_position))
	check_intact(_rag, "hanging_by_one_arm")
	check_hinges(_rag, "hanging_by_one_arm")
	await frame_rag(_rag, 3.0)
	await shot("frozen_arm_body_hangs")


# =====================================================================
#  2. hard rule 6, on pixels, with no beam anywhere
# =====================================================================
func _test_the_frozen_limb_is_visible() -> void:
	note("--- 2. hard rule 6: you can SEE which limb is frozen ----------------")
	var arm := _rag.limb("upper_arm_l")
	var shell: MeshInstance3D = arm.get_node_or_null("state")
	check("the frozen limb carries a state shell", shell != null)
	check("...wearing the shared state material, not one of its own",
			shell != null and shell.material_overlay != null
			and (shell.material_overlay as Resource).resource_path.ends_with("mat_prop_state.tres"),
			"overlay=%s" % (shell.material_overlay if shell else "no shell"))

	# THE TWO READS HAVE TO BE OF THE SAME PIXELS, and the obvious way to get
	# that is wrong. Thawing the arm the body is hanging from drops the whole
	# ragdoll, so the "off" read lands on different geometry in different light
	# and the difference measures the fall, not the sheen — the first version of
	# this test read the frozen arm DARKER than the thawed one for exactly that
	# reason. So: freeze all eleven limbs first, which pins the rig solid, then
	# thaw only the arm under the camera. Its ten neighbours are still kinematic
	# and it is jointed to one of them, so it cannot go anywhere in two frames,
	# and the only thing that changes between the two frames is the sheen.
	var aimed := await aim_at_limb(arm)
	note("    framed the frozen arm: %s" % aimed)
	_rag.freeze_all(true)
	await wait(0.9)                     # let the freeze FLASH pass; this is the
	                                    # steady sheen, which is the harder read
	var on := await limb_colour(arm, 2, 0.0)
	var control := await limb_colour(_rag.limb("upper_arm_r"), 2, 0.0)
	await shot("frozen_sheen")
	var was := arm.global_position
	Ragdoll.set_limb_frozen(arm, false)
	await frames(2)
	var off := await limb_colour(arm, 2, 0.0)
	var control_off := await limb_colour(_rag.limb("upper_arm_r"), 2, 0.0)
	var moved := was.distance_to(arm.global_position)
	note("    the frozen arm read %s, then %s once thawed" % [_hex(on), _hex(off)])
	note("    the other arm, still frozen: %s -> %s" % [_hex(control), _hex(control_off)])
	var swing := (on.b - on.r) - (off.b - off.r)
	var bleed := (control.b - control.r) - (control_off.b - control_off.r)
	note("    blue-excess swing: thawed limb %+.4f, still-frozen limb %+.4f (%.4f m of drift)"
			% [swing, bleed, moved])
	check("hard rule 6: the frozen limb wears a visible cyan sheen",
			swing > 0.03, "blue-excess moved %+.4f" % swing)
	check("...and the sheen is on THAT limb only, not the whole skinned body",
			absf(bleed) < maxf(swing * 0.4, 0.02),
			"the limb that stayed frozen moved %+.4f against the thawed arm's %+.4f"
			% [bleed, swing])
	_rag.freeze_all(false)
	await frames(2)
	# Put it back for the next test.
	Ragdoll.set_limb_frozen(arm, true)
	await frames(2)


# =====================================================================
#  3. limb BY limb — a second freeze while the first still holds
# =====================================================================
func _test_pose_a_second_limb() -> void:
	note("--- 3. posing: a second limb, frozen where it was put ---------------")
	await calm(_rag, 10.0)
	var shin := _rag.limb("lower_leg_r")
	# POSED, THEN PINNED — and posed by PUSHING it rather than teleporting it.
	# Moving a limb by assignment yanks it out of its socket: the first version
	# of this test set `shin.global_position` half a metre away and pinned it
	# there, which left the knee 0.11 m open and bent 60 degrees the wrong way,
	# and then correctly failed its own knee check. A shove is what the Grip
	# Beam does to a limb, and the joints come along with it.
	shin.apply_central_impulse(Vector3(0.0, 26.0, 14.0))
	await wait(0.28)
	Ragdoll.set_limb_frozen(shin, true)
	await frames(3)
	# WHERE IT ENDED UP, read AFTER the freeze has taken, not before. The freeze
	# lands on a physics frame; sampling the position on the frame the call is
	# made measures one more step of the motion it was still in and reports a
	# centimetre of "drift" that the pin never had.
	var lifted := shin.global_position
	check("two limbs are frozen at once", _rag.frozen_limbs().size() == 2,
			"frozen: %s" % ", ".join(_rag.frozen_limbs()))
	var settled_ok := await calm(_rag, 16.0)
	check("the posed ragdoll settles into the pose", settled_ok)
	var drift := lifted.distance_to(shin.global_position)
	note("    the posed shin moved %.5f m after being pinned" % drift)
	check("the second frozen limb holds its pose too", drift < 0.005,
			"it moved %.5f m" % drift)
	check("...and the first one has not let go", _rag.limb("upper_arm_l").linear_velocity.length() < 0.01)
	# The unfrozen limbs must still be free, or "limb by limb" is just "freeze".
	var free_moved := false
	var p0 := _rag.limb("lower_leg_l").global_position
	_rag.limb("lower_leg_l").apply_central_impulse(Vector3(0.0, 14.0, 30.0))
	await wait(0.8)
	free_moved = p0.distance_to(_rag.limb("lower_leg_l").global_position) > 0.05
	check("the limbs that were NOT frozen are still free to move", free_moved,
			"the other shin moved %.4f m when pushed"
			% p0.distance_to(_rag.limb("lower_leg_l").global_position))
	check_intact(_rag, "posed")
	check_hinges(_rag, "posed")
	await calm(_rag, 10.0)
	await frame_rag(_rag, 3.0)
	await shot("posed_two_limbs")


# =====================================================================
#  4. thaw, and the whole thing falls
# =====================================================================
func _test_thaw() -> void:
	note("--- 4. thawing puts it back on the floor ----------------------------")
	var before := _rag.limb("pelvis").global_position.y
	for n in _rag.frozen_limbs():
		_rag.freeze_limb(n, false)
	await frames(2)
	check("nothing is frozen any more", _rag.frozen_limbs().is_empty(),
			"still frozen: %s" % ", ".join(_rag.frozen_limbs()))
	var landed := await rest(_rag, 12.0)
	check("the ragdoll comes down and settles", landed)
	var d := report(_rag, "thawed")
	note("    the pelvis fell from y=%.2f to y=%.2f" % [before, _rag.limb("pelvis").global_position.y])
	check("...all the way to the ground", d.top < 0.95,
			"the highest limb is %.2f m up" % d.top)
	check_intact(_rag, "thawed")
	check_hinges(_rag, "thawed")
	await frame_rag(_rag, 2.6)
	await shot("thawed_heap")


func _hex(c: Color) -> String:
	return "rgb(%d,%d,%d)" % [c.r8, c.g8, c.b8]
