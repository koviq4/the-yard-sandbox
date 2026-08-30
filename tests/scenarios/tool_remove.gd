extends ToolScenario
## THE REMOVER: delete what you shoot, with a confirmation you can see, and take
## the constrained mess with it.
##
## Three claims, tested separately:
##   1. it deletes the prop under the crosshair AND ONLY THAT ONE - a remover
##      that takes the crate behind the one you clicked is worse than none;
##   2. it says so: the ghost outlines the prop before you commit, a zap fires,
##      and the prop's own shape is left behind for a fifth of a second and
##      collapsed, so a removal never reads as a dropped frame;
##   3. it cleans up: every constraint touching the prop goes with it, no
##      dangling joints, no errors, and the props that were attached carry on as
##      ordinary rigid bodies.

func run() -> void:
	await boot()
	await _t1_removes_what_you_shoot()
	await _t2_the_confirmation()
	await _t3_takes_the_constraints_with_it()
	await _t4_nothing_under_the_crosshair()
	note("tool_remove complete")


# =====================================================================
#  1. it takes the one you clicked
# =====================================================================
func _t1_removes_what_you_shoot() -> void:
	note("--- 1. removing one prop out of three -------------------------------")
	var a := await place("prop_crate_wood", -1.7, 0.0)
	var b := await place("prop_barrel_plastic", 0.0, 0.0)
	var c := await place("prop_crate_wood", 1.7, 0.0)
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 4.6), b.global_position)
	var before := Props.all_props().size()
	await pick_tool("Remover")
	await frames(3)
	check("the ghost outlines the prop under the crosshair before you commit",
			mount.ghost_visible())
	var off := mount.ghost_transform().origin.distance_to(b.global_position)
	check("...and it is on the prop that will actually go", off < 0.05,
			"ghost is %.4f m from the barrel" % off)
	await shot("remover_ghost_before_the_click")
	var got := await click_point(b.global_position)
	check("the click landed on the barrel", got == b)
	await frames(8)
	check("the barrel is gone", not is_instance_valid(b))
	check("...and NOTHING ELSE went with it",
			is_instance_valid(a) and is_instance_valid(c))
	# COUNTED AS A DELTA, not as an absolute: main.gd's temporary DEBUG_SCATTER
	# puts ten props on the plaza at start-up and they are still standing here.
	check("...and exactly one prop left the world",
			Props.all_props().size() == before - 1,
			"%d props, was %d" % [Props.all_props().size(), before])
	await clear_props()


# =====================================================================
#  2. you can see it happen
# =====================================================================
func _t2_the_confirmation() -> void:
	note("--- 2. the visible confirmation -------------------------------------")
	var a := await place("prop_crate_wood", 0.0, 0.0)
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 3.8), a.global_position)
	await pick_tool("Remover")
	await aim_at(a.global_position)
	check("no zap before the click", zaps().is_empty())
	await click(MOUSE_BUTTON_LEFT)
	await frames(2)
	check("a zap fires on the removal", zaps().size() >= 1,
			"%d live" % zaps().size())
	# The collapse: the prop's own mesh, left behind in ghost blue and shrunk.
	var ghosts := 0
	for n in _tree.current_scene.get_children():
		if n is MeshInstance3D and n.name.begins_with("@MeshInstance3D"):
			ghosts += 1
	note("    %d collapse ghost(s) left behind in the scene" % ghosts)
	check("the removed prop leaves a collapsing ghost behind", ghosts >= 1,
			"%d" % ghosts)
	await shot("removal_zap_and_collapse")
	await wait(0.8)
	check("...and both clean themselves up", zaps().is_empty())
	await clear_props()


# =====================================================================
#  3. constraints go with it
# =====================================================================
func _t3_takes_the_constraints_with_it() -> void:
	note("--- 3. removing a prop that everything is attached to ---------------")
	var hub := await place("prop_crate_wood", 0.0, 0.0)
	var welded := await place("prop_crate_wood", 1.05, 0.0)
	var roped := await place("prop_barrel_plastic", -2.9, -0.7)
	var socketed := await place("prop_crate_wood", 2.9, -1.3)
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 5.4), hub.global_position)

	# click_prop() rather than click_point(): four props in three metres, and a
	# ray to the centre of one of them can easily land on another. It walks
	# viewpoints until the crosshair is demonstrably on the prop it wants.
	var all_landed := true
	await pick_tool("Weld")
	all_landed = await click_prop(hub) and all_landed
	all_landed = await click_prop(welded) and all_landed
	await pick_tool("Rope")
	all_landed = await click_prop(hub) and all_landed
	all_landed = await click_prop(roped) and all_landed
	await pick_tool("Ball Socket")
	all_landed = await click_prop(hub) and all_landed
	all_landed = await click_prop(socketed) and all_landed
	await frames(6)
	check("every click landed on the prop it was aimed at", all_landed)
	note("    built: %d weld, %d rope, %d ball socket"
			% [constraints_of("weld"), constraints_of("rope"),
					constraints_of("ballsocket")])
	check("three different constraints hang off one crate",
			constraints_of("weld") == 1 and constraints_of("rope") == 1
			and constraints_of("ballsocket") == 1,
			"%d/%d/%d" % [constraints_of("weld"), constraints_of("rope"),
					constraints_of("ballsocket")])
	await shot("one_crate_with_three_constraints")

	await pick_tool("Remover")
	var found := await aim_from_ring(hub, 3.8)
	check("found the hub crate", found)
	await click(MOUSE_BUTTON_LEFT)
	await frames(12)
	check("the hub is gone", not is_instance_valid(hub))
	check("...and every constraint on it went with it",
			ToolConstraint.all(_tree).is_empty(),
			"%d constraints left" % ToolConstraint.all(_tree).size())
	check("...and the welded prop is a live rigid body again",
			is_instance_valid(welded) and not welded.freeze
			and welded.collision_layer != 0,
			"frozen=%s layer=%d" % [welded.freeze if is_instance_valid(welded) else "?",
					welded.collision_layer if is_instance_valid(welded) else -1])
	var rest := await settle([welded, roped, socketed], 9.0)
	check("...and all three survivors settle normally", rest
			and welded.global_position.y > Yard.PLAZA_Y - 0.05
			and roped.global_position.y > Yard.PLAZA_Y - 0.05
			and socketed.global_position.y > Yard.PLAZA_Y - 0.05,
			"y = %.2f / %.2f / %.2f" % [welded.global_position.y,
					roped.global_position.y, socketed.global_position.y])
	await shot("after_removing_the_hub")
	await clear_props()


# =====================================================================
#  4. clicking at nothing
# =====================================================================
func _t4_nothing_under_the_crosshair() -> void:
	note("--- 4. shooting at the sky and at the plaza -------------------------")
	var a := await place("prop_crate_wood", 0.0, 0.0)
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 4.0), a.global_position)
	await pick_tool("Remover")
	player.set_look(player.yaw, deg_to_rad(70.0))
	await frames(4)
	check("nothing is ghosted when the crosshair is on sky", not mount.ghost_visible())
	await click(MOUSE_BUTTON_LEFT)
	await frames(6)
	check("clicking the sky removes nothing", is_instance_valid(a)
			and zaps().is_empty())
	player.set_look(player.yaw, deg_to_rad(-40.0))
	await frames(4)
	await click(MOUSE_BUTTON_LEFT)
	await frames(6)
	check("clicking the PLAZA removes nothing (the world is not a prop)",
			is_instance_valid(a) and Props.all_props().size() == 1,
			"%d props" % Props.all_props().size())
	await clear_props()
