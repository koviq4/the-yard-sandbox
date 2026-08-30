extends ToolScenario
## UNDO — THE THREE CASES THAT BREAK A NAIVE IMPLEMENTATION.
##
## `undo_order.gd` proves the stack unwinds in order when nothing unusual
## happens. This one is the awkward half of the brief:
##
##   A. **Undo while the prop is on the Grip Beam.** The beam drives a body it
##      holds every physics frame through the physics server. Freeing that body
##      out from under it without telling it is a stream of errors at 60 Hz and
##      a tool that has stopped working; the entry has to hand the prop back
##      first.
##
##   B. **Undo something a dynamite blast has already destroyed.** The charge
##      spends itself and the blast cuts welds, so two entries on the stack now
##      point at nothing. The rule (see undo_stack.gd) is that Z CONSUMES such
##      an entry and says "already gone" rather than reaching past it - because
##      reaching past it is precisely "undo skipped a step".
##
##   C. **Undo a removal, and then keep going.** Removing a crate that has a
##      wheel bolted to it destroys the wheel too, so the removal snapshot has
##      to carry both of them and the weld to its neighbour. Undoing the removal
##      brings all three back - as NEW nodes - and the entries above it were
##      pushed against the old ones. They still have to work, which is what
##      `SandboxProp.META_UID` is for: the rebuilt wheel is the same wheel as
##      far as the stack is concerned, so "undo the wheel I placed" still undoes
##      the wheel rather than doing nothing twice.

var a: RigidBody3D
var b: RigidBody3D


func run() -> void:
	await boot()
	await _case_held()
	await _case_blown_up()
	await _case_removed()
	note("undo_edge complete")


func _reset() -> void:
	await clear_props()
	Sandbox.cleanup()
	await frames(4)


func put(id: String, x: float, z: float, frozen: bool = true) -> RigidBody3D:
	var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
	var at := Vector3(x, Yard.PLAZA_Y + half + 0.01, z)
	var body := Props.spawn(id, Transform3D(Basis.IDENTITY, at))
	if frozen:
		body.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		body.freeze = true
		body.set_meta("gripbeam_frozen", true)
	await frames(2)
	if frozen:
		body.global_transform = Transform3D(Basis.IDENTITY, at)
	await frames(2)
	return body


# =====================================================================
#  A. UNDO WHILE IT IS IN YOUR HANDS
# =====================================================================
func _case_held() -> void:
	note("--- A. undo while the prop is on the beam -----------------------------")
	await _reset()
	# The BARREL is spawned second, so its spawn is the top of the stack and one
	# press of Z is aimed squarely at the thing in your hands. (Grabbing the
	# crate instead would have Z correctly undo the barrel, which is right and
	# tests nothing.)
	a = await put("prop_crate_wood", 0.0, 0.0, false)
	b = await put("prop_barrel_plastic", 2.4, 0.0, false)
	await settle([a, b], 4.0)
	check("cycled to the Grip Beam", await pick_tool("Grip Beam"), mount.active_name())

	# Grab it for real: the beam holds while the left button is down.
	var aimed := await aim_from_ring(b, 3.4)
	check("the crosshair is on the barrel", aimed)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(8)
	check("the beam has picked the barrel up", beam.held_body() == b,
			"holding %s" % beam.held_body())
	await shot("held")

	var depth := Sandbox.undo_depth()
	await tap(KEY_Z)
	await frames(8)
	check("Z removed the prop that was being carried", not is_instance_valid(b),
			"still alive" if is_instance_valid(b) else "gone")
	check("...and the beam is not holding anything any more",
			beam.held_body() == null, "holding %s" % beam.held_body())
	check("...and it cost exactly one step", Sandbox.undo_depth() == depth - 1,
			"%d -> %d" % [depth, Sandbox.undo_depth()])
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(4)

	# THE BEAM MUST STILL WORK. An undo that leaves the tool in a half-released
	# state is worse than one that errors, because nothing says so.
	check("the beam still picks things up afterwards", await _regrab(a),
			"holding %s" % beam.held_body())
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(4)
	check("...and letting go leaves an ordinary falling prop",
			is_instance_valid(a) and not a.freeze)


func _regrab(target: RigidBody3D) -> bool:
	if not await aim_from_ring(target, 3.4):
		return false
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(8)
	return beam.held_body() == target


# =====================================================================
#  B. UNDO SOMETHING THE DYNAMITE ALREADY TOOK
# =====================================================================
func _case_blown_up() -> void:
	note("--- B. undo something a blast already destroyed -----------------------")
	await _reset()
	a = await put("prop_crate_wood", 0.0, 0.0)
	b = await put("prop_crate_wood", 0.0, 1.15)

	check("cycled to the Weld tool", await pick_tool("Weld"), mount.active_name())
	var welded := await click_prop(a, 4.2) and await click_prop(b, 4.2)
	await frames(4)
	check("the two crates are welded", welded and constraints_of("weld") == 1,
			"%d welds" % constraints_of("weld"))

	check("cycled to the Dynamite tool", await pick_tool("Dynamite"), mount.active_name())
	var hit := await click_face(a, Vector3.LEFT)
	await frames(6)
	check("a charge is planted on the first crate",
			not hit.is_empty() and links_of("charge").size() == 1,
			"%d charges" % links_of("charge").size())

	# Four things on the stack now: two spawns, the weld, the charge.
	var stack := Sandbox.undo_labels()
	check("the stack is spawn, spawn, weld, charge", stack.size() == 4
			and String(stack[3]).to_lower() == "charge", "%s" % [stack])

	# Let it go with the number key it bound itself to.
	a.freeze = false
	b.freeze = false
	a.set_meta("gripbeam_frozen", false)
	b.set_meta("gripbeam_frozen", false)
	await stand(Vector3(0.0, Yard.PLAZA_Y + 1.6, 9.0), a.global_position)
	await tap(KEY_1)
	await wait(0.8)
	await shot("detonated")
	check("the charge went off", links_of("charge").is_empty(),
			"%d charges left" % links_of("charge").size())
	check("...and the blast tore the weld apart", constraints_of("weld") == 0,
			"%d welds left" % constraints_of("weld"))
	check("...but both crates are still in the world",
			is_instance_valid(a) and is_instance_valid(b))

	# NOW UNDO. Two of the four entries name things the blast already destroyed.
	var press := 0
	for want in ["charge", "weld"]:
		press += 1
		var depth := Sandbox.undo_depth()
		await tap(KEY_Z)
		await frames(6)
		check("Z %d consumed the '%s' entry the blast had already emptied"
				% [press, want], Sandbox.undo_depth() == depth - 1,
				"%d -> %d" % [depth, Sandbox.undo_depth()])
		check("...and said so rather than doing it silently",
				_toast_says("already gone"), "%s" % [Sandbox.toasts().rows()])
		check("...and did NOT reach past it and delete a crate",
				is_instance_valid(a) and is_instance_valid(b),
				"%s %s" % [is_instance_valid(a), is_instance_valid(b)])

	await tap(KEY_Z)
	await frames(6)
	check("the next Z takes the second crate", not is_instance_valid(b))
	check("...leaving the first one alone", is_instance_valid(a))
	await tap(KEY_Z)
	await frames(6)
	check("and the last Z empties the yard", Props.all_props().is_empty(),
			"%d props" % Props.all_props().size())
	check("...with the stack empty too", Sandbox.undo_depth() == 0,
			"depth %d" % Sandbox.undo_depth())


# =====================================================================
#  C. UNDO A REMOVAL, THEN THE SPAWN UNDERNEATH IT
# =====================================================================
func _case_removed() -> void:
	note("--- C. undo a removal, and the dangling it would leave ----------------")
	await _reset()
	a = await put("prop_crate_wood", 0.0, 0.0)
	b = await put("prop_crate_metal", 0.0, 1.15)

	check("cycled to the Weld tool", await pick_tool("Weld"), mount.active_name())
	var welded := await click_prop(a, 4.2) and await click_prop(b, 4.2)
	await frames(4)
	check("the crates are welded", welded and constraints_of("weld") == 1)

	check("cycled to the Wheel tool", await pick_tool("Wheel"), mount.active_name())
	var hit := await click_face(b, Vector3.RIGHT)
	await frames(6)
	check("a wheel is bolted to the metal crate",
			not hit.is_empty() and links_of("wheel").size() == 1,
			"%d wheels" % links_of("wheel").size())
	var where := b.global_position

	# --- delete the metal crate with the Remover ---
	check("cycled to the Remover", await pick_tool("Remover"), mount.active_name())
	var clicked := await click_prop(b, 4.2)
	await frames(8)
	check("the Remover took the metal crate", clicked and not is_instance_valid(b))
	check("...and the wheel went with it - nothing is left hanging in the air",
			entities("tool_wheel").is_empty() and links_of("wheel").is_empty(),
			"%d wheels, %d links" % [entities("tool_wheel").size(),
					links_of("wheel").size()])
	check("...and so did the weld", constraints_of("weld") == 0,
			"%d welds" % constraints_of("weld"))
	await shot("removed")

	# --- Z: the removal comes back whole ---
	await tap(KEY_Z)
	await frames(8)
	var back: RigidBody3D = null
	for p in Props.all_props():
		if SandboxProp.prop_id(p) == "prop_crate_metal":
			back = p
	check("Z brought the removed crate back", back != null)
	if back != null:
		check("...exactly where it was", back.global_position.distance_to(where) < 0.002,
				"%.6f m off" % back.global_position.distance_to(where))
		check("...still frozen, the way it was removed", GripBeam.is_frozen(back))
	check("...with its wheel", links_of("wheel").size() == 1,
			"%d wheels" % links_of("wheel").size())
	check("...and its weld to the wooden crate", constraints_of("weld") == 1,
			"%d welds" % constraints_of("weld"))
	await shot("restored")

	# --- THE ENTRIES ABOVE THE REMOVAL STILL WORK. They were pushed against the
	# wheel link and the weld link the Remover destroyed, and the rebuild made
	# NEW nodes - so an undo stack that named things by object would find two
	# dead pointers here and quietly do nothing twice, which is the whole reason
	# `SandboxProp.META_UID` exists. Carrying the id across the rebuild means
	# "undo the wheel I placed" still undoes the wheel. ---
	var depth := Sandbox.undo_depth()
	await tap(KEY_Z)
	await frames(8)
	check("Z after the restore undoes the WHEEL it was placed against",
			links_of("wheel").is_empty() and entities("tool_wheel").is_empty(),
			"%d links, %d entities" % [links_of("wheel").size(),
					entities("tool_wheel").size()])
	check("...for one step", Sandbox.undo_depth() == depth - 1,
			"%d -> %d" % [depth, Sandbox.undo_depth()])
	check("...and the crate it was bolted to is untouched", is_instance_valid(back))

	await tap(KEY_Z)
	await frames(8)
	check("...and the next Z undoes the weld", constraints_of("weld") == 0,
			"%d welds" % constraints_of("weld"))
	check("...leaving two independent crates",
			Props.all_props().size() == 2 and is_instance_valid(back)
					and is_instance_valid(a), "%d props" % Props.all_props().size())

	await tap(KEY_Z)
	await frames(8)
	check("undoing the spawn takes the restored crate", not is_instance_valid(back))
	check("...leaving no constraint pointing at nothing",
			ToolConstraint.all(_tree).is_empty(),
			"%d constraints left" % ToolConstraint.all(_tree).size())

	await tap(KEY_Z)
	await frames(6)
	check("the last Z empties the yard", Props.all_props().is_empty()
			and Sandbox.undo_depth() == 0,
			"%d props, depth %d" % [Props.all_props().size(), Sandbox.undo_depth()])
	await shot("empty")


func _toast_says(text: String) -> bool:
	for r in Sandbox.toasts().rows():
		if String(r).to_lower().contains(text.to_lower()):
			return true
	return false
