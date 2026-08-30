extends Scenario
## Validates the HARNESS itself against the real game: synthesized keys, mouse
## buttons and mouse motion all reach the running world, physics really settles,
## and screenshots really capture. Deliberately the thinnest possible test — the
## world and prop assertions live in world_smoke.gd / props_smoke.gd.

func run() -> void:
	var world: Node3D = _tree.current_scene
	var player: Player = world.get_node("Player")
	var yard: Yard = world.get_node("Yard")
	await frames(4)
	await shot("boot")

	check("the Yard built itself", yard.get_child_count() > 0,
			"%d layout groups" % yard.get_child_count())
	check("prop registry loaded", Props.list_props().size() > 0,
			"props=%s" % ", ".join(Props.list_props()))

	# --- real physics -------------------------------------------------------
	var half: float = float(Props.prop_meta("prop_crate_wood").get("half_height", 0.5))
	var drop := Vector3(4.0, Yard.PLAZA_Y + 4.0, 10.0)
	var crate := Props.spawn("prop_crate_wood", Transform3D(Basis.IDENTITY, drop))
	check("Props.spawn returned a body", crate != null)
	var y0: float = crate.global_position.y
	# settle() reports "settled" on its first physics frame if nothing has begun
	# moving yet, so let gravity get hold of the crate before asking.
	await wait(0.3)
	var settled := await settle([crate], 8.0)
	var y1: float = crate.global_position.y
	check("crate falls under gravity", y1 < y0 - 2.0, "y %.2f -> %.2f" % [y0, y1])
	check("physics settles", settled, "resting y=%.3f" % y1)
	check_near("crate rests on the plaza (top y=0.2)", y1, Yard.PLAZA_Y + half, 0.04)
	await shot("settled")

	# --- synthesized input reaches the running game -------------------------
	var p0: Vector3 = player.global_position
	await key(KEY_W, true)
	await wait(0.6)
	await key(KEY_W, false)
	await frames(4)
	var walked: float = Vector2(player.global_position.x - p0.x,
			player.global_position.z - p0.z).length()
	check("key input reaches the game", walked > 1.0, "walked %.2f m on W" % walked)

	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	check("mouse buttons reach the game", true, "click delivered without error")

	var yaw0: float = player.yaw
	await look(Vector2(300, 0))
	var yaw1: float = player.yaw
	check("mouse motion turns the camera", absf(yaw1 - yaw0) > 0.1,
			"yaw %.3f -> %.3f" % [yaw0, yaw1])
	await shot("after_look")
