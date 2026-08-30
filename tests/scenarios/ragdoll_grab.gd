extends RagdollScenario

## THE GRIP BEAM TAKES THE LIMB UNDER THE CROSSHAIR, AND YOU CAN SEE IT.
##
## Two claims, and the second is the one that was outstanding. `grip_limb.gd`
## already proved the code path against a temporary three-box chain, and NOTES.md
## recorded what it could not prove: "a grabbed ragdoll limb only tints if the
## limb owns a MeshInstance3D... a real skinned ragdoll draws from the Skeleton3D
## and a limb has no mesh of its own". Hard rule 6 says every physics state is
## visible, so a held limb that shows nothing is a rule broken, not a detail.
##
## So this scenario asserts BOTH, and it asserts the second one ON PIXELS. Not
## "the overlay material is assigned" — that is a check on the code's opinion of
## itself — but "the limb got bluer and the rest of the ragdoll did not", read
## off a real captured frame from a camera that has not moved between the two
## reads. That is also what catches the failure that would be worst: tinting the
## whole skinned mesh, which technically satisfies "you can see it" and destroys
## the point of grabbing one arm.
##
## AIMING IS DONE BY SEARCHING, NOT BY ASSUMING, for the same reason grip_limb.gd
## does it: where a limb ends up after a fall is not something a test gets to
## decide in advance. `aim_at_limb()` walks viewpoints until the crosshair
## demonstrably IS on the wanted limb, which is the only honest way to ask
## "does the beam take what the crosshair is on".

var _rag: Ragdoll


func run() -> void:
	await boot()
	await _hang_a_ragdoll()
	await _test_the_crosshair_decides()
	await _test_the_grabbed_limb_tints()
	await _test_dragging_a_limb_brings_the_body()
	await _test_a_different_limb()
	await drop_all()
	note("ragdoll_grab complete")


# =====================================================================
#  a ragdoll hung up by its pelvis, so the limbs are separable by eye
# =====================================================================
## A heap on the floor is the honest resting state, but every limb in it is
## touching every other one, so "the crosshair is on the forearm and not on the
## thigh behind it" stops being a question about the tool. Hanging the rig from
## its pelvis spreads the limbs out in mid-air, which makes the targeting claim
## testable — and it is not a special mode: it is `freeze_limb()`, the same
## freeze the next scenario is about.
func _hang_a_ragdoll() -> void:
	note("--- 1. a ragdoll hung up by the pelvis ------------------------------")
	_rag = make_rag(Vector3(4.0, PLAZA + 1.55, -2.0), "yard_maroon", 200.0)
	check("a ragdoll to grab", _rag != null)
	if _rag == null:
		return
	_rag.freeze_limb("pelvis", true)
	await frames(2)
	var still := await calm(_rag, 15.0)
	note("    the hung rig came to rest: %s" % still)
	check("the pelvis stayed exactly where it was frozen",
			_rag.limb("pelvis").global_position.distance_to(
					Vector3(4.0, PLAZA + 1.55, -2.0) + Vector3(0.0, 1.02, 0.0)) < 0.05,
			"pelvis at %s" % _rag.limb("pelvis").global_position)
	check("the hung ragdoll came to rest", still)
	check_intact(_rag, "hanging")
	await frame_rag(_rag, 3.0)
	await shot("hanging")


# =====================================================================
#  2. the crosshair decides which limb
# =====================================================================
func _test_the_crosshair_decides() -> void:
	note("--- 2. the beam takes the LIMB under the crosshair ------------------")
	var want := _rag.limb("lower_arm_r")
	var aimed := await aim_at_limb(want)
	check("a viewpoint exists from which the right forearm is under the crosshair",
			aimed, "searched 24 viewpoints around lower_arm_r")
	if not aimed:
		return
	check("the tool sees that forearm under the crosshair", beam.hovered_body() == want,
			"hover=%s" % _name_of(beam.hovered_body()))

	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	var held := beam.held_body()
	note("    held: %s" % _name_of(held))
	check("left-click grabs the limb the crosshair is on", held == want,
			"held=%s, wanted lower_arm_r" % _name_of(held))
	check("...and it is a PhysicalBone3D, not the Skeleton3D or the Ragdoll node",
			held is PhysicalBone3D, "held is a %s" % (held.get_class() if held else "-"))
	check("...and NOT the pelvis, which is the root and the heaviest thing there",
			held != _rag.limb("pelvis"))


# =====================================================================
#  3. hard rule 6, measured on pixels
# =====================================================================
func _test_the_grabbed_limb_tints() -> void:
	note("--- 3. hard rule 6: the grabbed limb is VISIBLY held ----------------")
	var held := beam.held_body() as PhysicalBone3D
	if held == null:
		check("a limb is held, so the tint can be measured", false)
		return

	# The mechanism, first: a limb has no mesh of its own, so the ragdoll gives
	# it one - an invisible shell the beam can hang the shared state overlay on.
	var shell: MeshInstance3D = held.get_node_or_null("state")
	check("the held limb carries a state shell for the overlay to land on",
			shell != null)
	check("...and the beam put the shared state material on it",
			shell != null and shell.material_overlay != null,
			"material_overlay=%s" % (shell.material_overlay if shell else "no shell"))

	# ...and now the thing that actually matters. Same camera, same frame
	# geometry, one read with the limb held and one after letting go.
	var elsewhere := _rag.limb("upper_leg_l")
	var held_on := await limb_colour(held)
	var other_on := await limb_colour(elsewhere)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(6)
	var held_off := await limb_colour(held)
	var other_off := await limb_colour(elsewhere)
	note("    the grabbed forearm: %s held -> %s let go" % [_hex(held_on), _hex(held_off)])
	note("    a leg on the same body: %s -> %s" % [_hex(other_on), _hex(other_off)])
	var swing := _blue_excess(held_on) - _blue_excess(held_off)
	var bleed := _blue_excess(other_on) - _blue_excess(other_off)
	note("    blue-excess swing on the held limb %+.4f, on the untouched leg %+.4f"
			% [swing, bleed])
	check("hard rule 6: the held limb visibly tints toward the beam colour",
			swing > 0.03, "blue-excess moved %+.4f" % swing)
	check("...and ONLY that limb - the rest of the skinned body is untouched",
			absf(bleed) < swing * 0.35,
			"the untouched leg moved %+.4f against the held limb's %+.4f" % [bleed, swing])
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(2)


# =====================================================================
#  4. pulling one limb brings the ragdoll with it
# =====================================================================
func _test_dragging_a_limb_brings_the_body() -> void:
	note("--- 4. dragging a limb drags the ragdoll ----------------------------")
	# Let the pelvis go first, or "the body follows" is a claim about a joint
	# against an anchor rather than about the rig.
	_rag.freeze_limb("pelvis", false)
	await frames(2)
	var held := beam.held_body() as PhysicalBone3D
	if held == null:
		var again := await aim_at_limb(_rag.limb("lower_arm_r"))
		if again:
			await mouse_button(MOUSE_BUTTON_LEFT, true)
			await frames(3)
		held = beam.held_body() as PhysicalBone3D
	check("still holding the forearm to drag with", held != null)
	if held == null:
		return

	var p0 := held.global_position
	var pelvis0 := _rag.limb("pelvis").global_position
	await look(Vector2(-230.0, -140.0), 14)
	await wait(1.7)
	var moved := p0.distance_to(held.global_position)
	var body_moved := pelvis0.distance_to(_rag.limb("pelvis").global_position)
	note("    the grabbed forearm moved %.3f m; the pelvis followed %.3f m"
			% [moved, body_moved])
	check("the beam really moves a ragdoll limb", moved > 0.4, "%.3f m" % moved)
	check("...and the rest of the ragdoll comes with it through its joints",
			body_moved > 0.2, "the pelvis moved %.3f m" % body_moved)
	check_intact(_rag, "dragged")
	check_hinges(_rag, "dragged")
	await shot("dragged_by_one_arm")

	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(3)
	check("releasing lets go of the limb", beam.held_body() == null)
	var landed := await rest(_rag, 18.0)
	check("...and the ragdoll falls and settles again", landed)
	report(_rag, "after_drag")
	check_intact(_rag, "after_drag")
	await frame_rag(_rag, 2.6)
	await shot("dropped_again")


# =====================================================================
#  5. it really is the crosshair, not a favourite limb
# =====================================================================
func _test_a_different_limb() -> void:
	note("--- 5. a different limb, chosen by the crosshair --------------------")
	var found: PhysicsBody3D = null
	for name in ["lower_leg_l", "head", "lower_leg_r", "upper_arm_l"]:
		var want := _rag.limb(name)
		if want == null:
			continue
		if not await aim_at_limb(want):
			continue
		if ray_target() != want:
			continue
		found = want
		break
	check("a viewpoint exists from which some OTHER limb is under the crosshair",
			found != null, "tried lower_leg_l, head, lower_leg_r, upper_arm_l")
	if found == null:
		return
	var truth := ray_target()
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	var held := beam.held_body()
	note("    the crosshair ray hits %s; the beam grabbed %s"
			% [_name_of(truth), _name_of(held)])
	check("the beam grabs exactly what the crosshair ray hits",
			held == truth and held != null, "ray=%s held=%s" % [truth, held])
	check("...and that is a second, different limb of the same ragdoll",
			held is PhysicalBone3D and Ragdoll.of_limb(held) == _rag
			and held != _rag.limb("lower_arm_r"),
			"grabbed %s" % _name_of(held))
	await shot("a_different_limb")
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(2)


# =====================================================================
#  plumbing
# =====================================================================
func _name_of(n: Object) -> String:
	return (n as Node).name if n is Node else "nothing"


func _hex(c: Color) -> String:
	return "rgb(%d,%d,%d)" % [c.r8, c.g8, c.b8]


## How much bluer than red a patch is. The beam is #3db8f2 and the workwear
## tones are all warmer than it, so this one number separates "tinted" from
## "not tinted" without caring how bright the sun was on that pixel.
func _blue_excess(c: Color) -> float:
	return c.b - c.r
