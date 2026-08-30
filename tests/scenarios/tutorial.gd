extends "res://tests/scenarios/freeplay_manual.gd"

## THE GUIDED TUTORIAL, PLAYED THROUGH TO THE END — and then cheated at, broken,
## abandoned, skipped and replayed.
##
## =====================================================================
##  WHY THIS EXTENDS `freeplay_manual.gd` AND NOT `FreeplayScenario`
## =====================================================================
##
## The tutorial's last ten steps ARE `HelpScreen.STEPS`: the same ten-step "build
## your first cart" the manual prints, read live at draw time rather than copied.
## `freeplay_manual.gd` already executes those ten steps with the real tools
## through synthesized input, and it is the file that caught the walkthrough
## lying four times. Writing a second cart-builder here would be writing a second
## thing to drift, so this scenario INHERITS that one and calls
## `c_the_ten_steps()` — the same code, the same assertions, one more claim on
## top: that the tutorial's own step index tracked the machine while it was
## built, step by step, without being told.
##
## Section A then asserts the identity outright — the tutorial's cart text is
## `HelpScreen.STEPS`, element by element — so the two can never become two
## different walkthroughs.
##
## =====================================================================
##  WHAT EACH SECTION PROVES
## =====================================================================
##
##   A  every key the tutorial speaks is a key the live input map holds, and its
##      cart phase is the manual's walkthrough rather than a copy of it
##   B  it starts, and it starts from the top
##   C  the ten steps that teach the hands, DONE — and before every one of them,
##      THE SAME KEYS PRESSED WITHOUT DOING THE DEED, with the index asserted
##      not to move. Holding E is not turning something; carrying a crate is not
##      the same as using the wheel; one click of Weld is not a weld. Ten cheat
##      attempts, ten refusals. Halfway through, the prop the step is about is
##      DELETED with the Remover and the tutorial has to walk back and ask for
##      another one.
##   D  it has entered the cart phase, speaking the manual's own step; and
##      deleting props it has FINISHED with does not drag it backwards
##   E  the cart, built by `freeplay_manual`'s own section C, with the tutorial's
##      index checked at every one of the ten
##   F  a rail is removed from the finished machine and the tutorial walks all
##      the way back to "weld a girder along each side" — the cumulative-holds
##      cascade, measured
##   G  the player wanders 70 m away: no deadlock, no reset, still teaching
##   H  it is driven at the launch ramp and FINISHES
##   I  skippable and replayable, on its own key, from the top
##
## Nothing in here calls `Tutorial.start()` to make a step pass, and nothing sets
## its index. Every advance in this file is earned by doing the thing.

const CHEAT_FRAMES := 24        ## long enough for a step to have advanced if it were going to

var tut: Tutorial
var card: ControlsCard
var crate: RigidBody3D
var cheats_refused := 0
var cheats_tried := 0


func run() -> void:
	await boot()
	tut = _tut()
	if not check("the tutorial is in the game", tut != null):
		return
	card = _card()
	start_census = census()
	# ON THE PLAZA, FACING DOWN IT, BEFORE ANYTHING STARTS WATCHING. `teleport()`
	# calls `look_at_point`, which is a hundred and eighty degree jerk of the aim
	# from wherever the yard spawn faces — and the tutorial's first step counts
	# degrees of aim travel. Done here it is invisible to the tutorial; done
	# inside section C it passed the "look around" step before the cheat that is
	# supposed to fail could even be tried. Found by running it.
	await teleport(Vector3(0.0, PLAZA + 0.05, -10.0), Vector3(0.0, 0.0, 1.0))
	await frames(6)

	await a_the_words_are_the_games_words()
	await b_it_starts()
	await c_the_hands()
	await d_into_the_cart()
	await e_the_cart()
	await f_it_recovers_when_the_machine_is_broken()
	await g_it_survives_a_player_wandering_off()
	await h_it_finishes()
	await i_skippable_and_replayable()
	note("cheat attempts: %d tried, %d refused" % [cheats_tried, cheats_refused])
	check("EVERY cheat attempt was refused", cheats_refused == cheats_tried,
			"%d of %d" % [cheats_refused, cheats_tried])


func _tut() -> Tutorial:
	for n in _tree.get_nodes_in_group(Tutorial.GROUP):
		return n as Tutorial
	return null


func _card() -> ControlsCard:
	for n in _tree.get_nodes_in_group(ControlsCard.GROUP):
		return n as ControlsCard
	return null


# =====================================================================
#  A. it speaks the game's own keys, and the manual's own walkthrough
# =====================================================================
func a_the_words_are_the_games_words() -> void:
	note("--- A. nothing it says is typed ------------------------------------")
	var ids := tut.step_ids()
	note("the tutorial is %d steps: %s" % [ids.size(), ids])
	check("it teaches the hands before it teaches the machine",
			ids.size() == 10 + HelpScreen.STEPS.size(),
			"%d steps against 10 + %d" % [ids.size(), HelpScreen.STEPS.size()])

	# --- THE CART PHASE IS THE MANUAL'S, WORD FOR WORD ----------------------
	# Not "contains the same keywords": the same strings, in the same order.
	# `freeplay_manual` proves those ten are true by doing them; this proves the
	# tutorial is teaching THOSE ten and not a second set that can drift.
	tut.start()
	await frames(3)
	var mismatch := PackedStringArray()
	for i in HelpScreen.STEPS.size():
		var want := String(HelpScreen.STEPS[i])
		var got: String = String(tut.call("_t_cart", {"n": i + 1}))
		if got != want:
			mismatch.append("step %d" % (i + 1))
	check("the cart phase IS HelpScreen's walkthrough, string for string",
			mismatch.is_empty(), "%s" % [mismatch])
	tut.stop()
	await frames(2)

	# --- EVERY KEY IT NAMES IS A KEY THE ENGINE WILL FIRE ON ----------------
	# The instruction lines are read out of the running tutorial and every key
	# name in them is looked up in the live InputMap, or in the constant the
	# owning tool branches on. A hardcoded line cannot pass this: the probe
	# below rebinds an action at runtime and the sentence has to follow it.
	tut.start()
	await frames(3)
	# Every one of the ten lines, read out of the tutorial's own list without
	# advancing it — `_t_*` takes the step dictionary, so each can be asked in
	# turn from where it stands.
	var all_text := ""
	for s in ["look", "move", "spawn", "grab", "carry", "rotate", "freeze",
			"tools", "weld", "undo"]:
		all_text += " " + _text_of(s)
	note("the ten spoken lines run to %d characters" % all_text.length())
	var named := {
		"the spawn menu": KeyNames.code_name(SpawnMenu.KEY_OPEN),
		"rotate": KeyNames.code_name(GripBeam.KEY_ROTATE),
		"snap": KeyNames.code_name(GripBeam.KEY_SNAP),
		"unfreeze": KeyNames.code_name(GripBeam.KEY_UNFREEZE),
		"walk forward": KeyNames.first_key_for("move_forward"),
		"tool cycle": KeyNames.first_key_for("tool_next"),
		"undo": KeyNames.first_key_for("undo"),
	}
	var absent := PackedStringArray()
	for k in named:
		if all_text.find(String(named[k])) < 0:
			absent.append("%s (%s)" % [k, named[k]])
	check("every gesture it teaches is spoken with the key the game reads",
			absent.is_empty(), "missing %s" % [absent])

	# THE RUNTIME DRIFT PROBE. Rebind `undo` to F9 and the sentence has to say
	# F9 on the very next draw. `ui_help.gd` runs the same trap on the manual;
	# a tutorial is worth even less than a manual if its keys are stale.
	var before := _text_of("undo")
	var saved := InputMap.action_get_events("undo")
	InputMap.action_erase_events("undo")
	var e := InputEventKey.new()
	e.physical_keycode = KEY_F9
	InputMap.action_add_event("undo", e)
	await frames(2)
	var after := _text_of("undo")
	check("REBINDING AN ACTION REBINDS THE TUTORIAL'S SENTENCE",
			after.find("F9") >= 0 and after != before,
			"was '%s', now '%s'" % [before, after])
	InputMap.action_erase_events("undo")
	for ev in saved:
		InputMap.action_add_event("undo", ev)
	await frames(2)
	check("...and it goes back when the binding does",
			_text_of("undo") == before, _text_of("undo"))
	tut.stop()
	await frames(2)


## The sentence the tutorial would speak for a step, by id, without advancing it.
func _text_of(id: String) -> String:
	var ids := tut.step_ids()
	var n := 0
	for s in ids:
		if String(s) == id:
			break
		n += 1
	if n >= ids.size():
		return ""
	var steps: Array = tut.get("_steps")
	var d: Dictionary = steps[n]
	var c: Callable = d["text"]
	return String(c.call(d))


# =====================================================================
#  B. it starts
# =====================================================================
func b_it_starts() -> void:
	note("--- B. the tutorial key --------------------------------------------")
	await tap_action("tutorial")
	await frames(4)
	check("the tutorial's key starts it", tut.is_running(), "")
	check("...at the first step", tut.index() == 0 and tut.step_id() == "look",
			"%d / %s" % [tut.index(), tut.step_id()])
	check("...WITHOUT PAUSING THE GAME", not _tree.paused, "")
	check("...and without taking the mouse: you are still playing",
			Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED,
			str(Input.get_mouse_mode()))
	check("...and it says something", tut.instruction().length() > 40,
			tut.instruction())
	# The world really is still running behind it.
	var p := Props.spawn("prop_crate_wood", Transform3D(Basis(),
			player.global_position + Vector3(0, 6, 0) - player.global_basis.z * 3.0))
	if p != null:
		var y0: float = p.global_position.y
		await wait(0.45)
		check("...a crate dropped while it is up keeps falling",
				p.global_position.y < y0 - 0.4,
				"fell %.2f m" % (y0 - p.global_position.y))
		p.queue_free()
		await frames(3)
	await shot("b01_step_one")


# =====================================================================
#  C. the ten that teach the hands — each cheated at, then done
# =====================================================================
## THE SHAPE OF EVERY ONE OF THESE. First the cheat: do what a player who has
## read the line and not understood it would do — press the key, hold it, press
## it somewhere useless, do half of it — and assert the step does NOT tick over.
## Then do it for real and assert it does. The first half is the half that
## matters: anything at all can be made to advance on a keypress.
func c_the_hands() -> void:
	note("--- C. the ten that teach the hands ---------------------------------")
	# ---- 1. look -----------------------------------------------------------
	var c := _cheat_begin("look")
	await look(Vector2(10.0, 0.0), 2)
	await _cheat_end(c, "twitching the mouse ten pixels")
	await look(Vector2(700.0, 0.0), 14)
	await look(Vector2(-700.0, 120.0), 14)
	await _reached("move", "you really looked around")

	# ---- 2. move -----------------------------------------------------------
	c = _cheat_begin("move")
	await tap(KEY_W, 0.02)
	await _cheat_end(c, "tapping %s for a fiftieth of a second"
			% KeyNames.first_key_for("move_forward"))
	await key(KEY_W, true)
	await wait(2.0)
	await key(KEY_W, false)
	await frames(6)
	note("    walked %.1f m" % float(tut.get("_walk_m")))
	await _reached("spawn", "you really walked")

	# ---- 3. spawn ----------------------------------------------------------
	c = _cheat_begin("spawn")
	await tap_q()
	await frames(4)
	await tap_q()
	await _cheat_end(c, "opening the spawn menu and closing it again")
	crate = await _a_crate()
	if not check("a crate came out of the menu", crate != null, ""):
		return
	await _reached("grab", "you really spawned something")

	# ---- 3b. AND IF THE PLAYER DESTROYS IT ---------------------------------
	# The tutorial is asking you to pick that crate up. Delete it with the
	# Remover — the tool a player reaches for — and it must go back and ask for
	# a prop again rather than stand there pointing at nothing.
	if not await pick_tool("Remover"):
		check("the Remover is on the belt", false, mount.active_name())
		return
	if not await click_prop(crate, 3.4):
		check("the crate could be clicked with the Remover", false, "")
		return
	await frames(24)
	check("C: DELETING THE PROP THE STEP IS ABOUT WALKS THE TUTORIAL BACK",
			tut.step_id() == "spawn",
			"it is on '%s', with %d props in the world"
			% [tut.step_id(), _tree.get_nodes_in_group("prop").size()])
	check("C: ...and it is still running, not stuck and not finished",
			tut.is_running(), "")
	check("C: ...and it is asking for the thing that is missing",
			tut.instruction().findn("spawn menu") >= 0, tut.instruction())
	await shot("c03b_walked_back")
	crate = await _a_crate()
	if not check("a replacement crate came out of the menu", crate != null, ""):
		return
	await _reached("grab", "you spawned a replacement")

	# ---- 4. grab -----------------------------------------------------------
	await pick_tool("Grip Beam")
	c = _cheat_begin("grab")
	await aim_at(player.global_position + Vector3(0.0, 40.0, 8.0))
	await click(MOUSE_BUTTON_LEFT)
	await _cheat_end(c, "clicking the left button at the empty sky")
	if not await aim_from_ring(crate, 3.2):
		check("the crate could be aimed at", false, "")
		return
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(6)
	check("the crate is in the beam", beam.held_body() == crate, "")
	await _reached("carry", "you really picked it up")

	# ---- 5. carry ----------------------------------------------------------
	# Walking it about is HALF the step; the wheel is the other half, and it
	# must not tick over on the half.
	c = _cheat_begin("carry")
	await key(KEY_S, true)
	await wait(0.9)
	await key(KEY_S, false)
	await frames(8)
	note("    carried %.1f m without touching the wheel"
			% float(tut.get("_carry_m")))
	await _cheat_end(c, "carrying it and never touching the wheel")
	await scroll(true, 3)
	await frames(4)
	await scroll(false, 3)
	await frames(8)
	await _reached("rotate", "you carried it AND used the wheel")

	# ---- 6. rotate ---------------------------------------------------------
	c = _cheat_begin("rotate")
	await key(KEY_E, true)
	await frames(10)
	await key(KEY_E, false)
	await key(KEY_SHIFT, true)
	await key(KEY_E, true)
	await frames(10)
	await key(KEY_E, false)
	await key(KEY_SHIFT, false)
	await _cheat_end(c, "holding %s without moving the mouse, then snapping"
			% KeyNames.code_name(GripBeam.KEY_ROTATE))
	await key(KEY_E, true)
	await look(Vector2(-420.0, 0.0), 14)
	await frames(6)
	await key(KEY_E, false)
	await frames(8)
	note("    free E-rotate turned it %.1f deg" % float(tut.get("_rot_deg")))
	check("C: a rotation on its own is not 'turned it AND squared it'",
			tut.step_id() == "rotate", tut.step_id())
	await key(KEY_SHIFT, true)
	await key(KEY_E, true)
	await frames(14)
	await key(KEY_E, false)
	await key(KEY_SHIFT, false)
	await frames(10)
	await _reached("freeze", "you turned it and then squared it")
	await shot("c06_rotated")

	# ---- 7. freeze ---------------------------------------------------------
	c = _cheat_begin("freeze")
	await tap(KEY_R)
	await _cheat_end(c, "pressing %s with nothing frozen anywhere"
			% KeyNames.code_name(GripBeam.KEY_UNFREEZE))
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await frames(3)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(10)
	check("right-click really froze it", GripBeam.is_frozen(crate),
			"frozen=%s" % GripBeam.is_frozen(crate))
	check("C: ...and a freeze on its own is not the whole step",
			tut.step_id() == "freeze", tut.step_id())
	if not await aim_from_ring(crate, 3.2):
		await aim_at(crate.global_position)
	await tap(KEY_R)
	await frames(10)
	check("...and R let it go again", not GripBeam.is_frozen(crate), "")
	await _reached("tools", "you froze it and then let it go")

	# ---- 8. tools ----------------------------------------------------------
	c = _cheat_begin("tools")
	await frames(10)
	await _cheat_end(c, "standing there with the Grip Beam in your hands")
	await pick_tool("Weld")
	await pick_tool("Rope")
	await frames(6)
	await _reached("weld", "you went through the belt")

	# ---- 9. weld -----------------------------------------------------------
	var second := await _a_crate(1.4)
	if not check("a second prop to weld to", second != null, ""):
		return
	if not await pick_tool("Weld"):
		check("the Weld tool is on the belt", false, mount.active_name())
		return
	c = _cheat_begin("weld")
	await click_prop(crate, 3.4)
	await _cheat_end(c, "clicking prop A and stopping there")
	# ...and the half-finished tool SAYS SO, which is the line that rescues the
	# player who has just done exactly that.
	var wt: SandboxTool = mount.active()
	check("C: ...and the hint line names which of the two clicks it is waiting for",
			wt.tool_hint().findn("prop B") >= 0, wt.tool_hint())
	check("C: ...and names prop A, so you know what it took",
			wt.tool_hint().findn("crate") >= 0, wt.tool_hint())
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await frames(6)
	var made := await weld_two(crate, second)
	check("the two props really are welded", made,
			"%d welds" % constraints_of("weld"))
	await _reached("undo", "you really welded two props")

	# ---- 10. undo ----------------------------------------------------------
	c = _cheat_begin("undo")
	await tap(KEY_BRACKETRIGHT)
	await tap(KEY_BRACKETLEFT)
	await _cheat_end(c, "cycling the tool belt instead")
	var welds_before := constraints_of("weld")
	var depth_before := Sandbox.undo_depth()
	await tap(KEY_Z)
	await frames(16)
	check("Z really took the weld back off",
			constraints_of("weld") < welds_before
			and Sandbox.undo_depth() < depth_before,
			"welds %d -> %d, stack %d -> %d" % [welds_before,
					constraints_of("weld"), depth_before, Sandbox.undo_depth()])
	await frames(10)
	check("C: THE TEN THAT TEACH THE HANDS ARE DONE, and the cart is next",
			tut.step_id().begins_with("cart"),
			"it is on '%s'" % tut.step_id())
	await shot("c10_into_the_cart")


## TRY TO PASS A STEP WITHOUT DOING IT. Two calls rather than one taking a
## Callable, because a GDScript lambda cannot be a coroutine and every cheat in
## this file has to `await` real input on the real event path.
func _cheat_begin(id: String) -> Dictionary:
	var on := tut.step_id()
	if on != id:
		check("[cheat] the tutorial is on '%s' for the cheat attempt" % id, false,
				"it is on '%s'" % on)
		return {}
	cheats_tried += 1
	return {"id": id, "index": tut.index()}


func _cheat_end(c: Dictionary, what: String) -> void:
	if c.is_empty():
		return
	await frames(CHEAT_FRAMES)
	var id := String(c["id"])
	var held := tut.index() == int(c["index"]) and tut.step_id() == id
	if held:
		cheats_refused += 1
	check("'%s' cannot be passed by %s" % [id, what], held,
			"the step index went %d -> %d (%s)"
			% [int(c["index"]), tut.index(), tut.step_id()])


## ...and then assert that really doing it DID move it on.
func _reached(id: String, because: String) -> void:
	await frames(12)
	check("it ticked over to '%s' because %s" % [id, because],
			tut.step_id() == id,
			"the tutorial is on '%s', expected '%s'" % [tut.step_id(), id])


## A crate off the Q menu, in front of the player, like any other spawn.
func _a_crate(offset: float = 0.0) -> RigidBody3D:
	var at := player.global_position - player.global_basis.z * 3.0
	at.x += offset
	at.y = PLAZA
	var before := _tree.get_nodes_in_group("prop").size()
	await aim_at(at)
	if not await menu_spawn("props", "prop_crate_wood"):
		return null
	await close_menu()
	await frames(8)
	var props := _tree.get_nodes_in_group("prop")
	if props.size() != before + 1:
		return null
	var b := props[props.size() - 1] as RigidBody3D
	await settle([b], 5.0)
	return b


# =====================================================================
#  D. the cart phase begins where the manual's step 1 begins
# =====================================================================
func d_into_the_cart() -> void:
	note("--- D. into the cart -----------------------------------------------")
	check("D: the tutorial has entered the cart phase, and nothing is built yet",
			tut.step_id() == "cart1" or tut.step_id() == "cart2",
			"it is on '%s'" % tut.step_id())
	check("D: ...and its line is the manual's step, word for word",
			tut.instruction() == String(HelpScreen.STEPS[
					tut.index() - 10]), tut.instruction())
	# Tidy the two crates away with the Remover so the cart is built on clear
	# ground, and confirm that deleting props the tutorial has FINISHED with
	# does not drag it backwards — the recovery rule is about what a step still
	# needs, not about tidiness.
	var was := tut.step_id()
	if await pick_tool("Remover"):
		for p in _tree.get_nodes_in_group("prop"):
			if SandboxProp.prop_id(p) == "prop_crate_wood":
				await click_prop(p as RigidBody3D, 3.4)
	await frames(20)
	check("D: deleting props the tutorial has FINISHED with does not drag it back",
			tut.step_id() == was, "'%s' -> '%s'" % [was, tut.step_id()])
	await pick_tool("Grip Beam")
	await frames(4)


# =====================================================================
#  E. the cart — freeplay_manual's own section C, with the index watched
# =====================================================================
func e_the_cart() -> void:
	note("--- E. the manual's ten steps, with the tutorial watching -----------")
	# THE SAME CODE `freeplay_manual` USES, checks and all. The tutorial is
	# being taught against a build that is independently asserted to be correct,
	# and it is never told what is happening — it works it out from the machine.
	await c_the_ten_steps()
	await frames(24)
	note("after the build the tutorial is on '%s' (step %d of %d)"
			% [tut.step_id(), tut.index() + 1, tut.step_count()])
	check("E: BUILDING THE CART WALKED THE TUTORIAL TO ITS LAST STEP",
			tut.step_id() == "cart10", "it is on '%s'" % tut.step_id())
	check("E: ...and it is still running, with the ramp still to go",
			tut.is_running(), "")
	await shot("e01_cart_built")


# =====================================================================
#  F. break the finished machine, and watch it walk back
# =====================================================================
func f_it_recovers_when_the_machine_is_broken() -> void:
	note("--- F. take a rail off the finished cart ----------------------------")
	if deck == null or not is_instance_valid(deck) or rail_l == null \
			or not is_instance_valid(rail_l):
		check("F: there is a cart to break", false, "")
		return
	check("F: the cart is one assembly of three before it is broken",
			SandboxState.assembly_of(deck).size() >= 3,
			"%d members" % SandboxState.assembly_of(deck).size())
	var wheels3 := _wheels_on_slot(3)
	if not await pick_tool("Remover"):
		check("F: the Remover is on the belt", false, mount.active_name())
		return
	if not await click_prop(rail_l, 4.4):
		check("F: the rail could be clicked with the Remover", false, "")
		return
	await frames(30)
	note("    the assembly is %d members now, and the tutorial is on '%s'"
			% [SandboxState.assembly_of(deck).size(), tut.step_id()])
	check("F: REMOVING A RAIL WALKS IT BACK TO THE STEP THAT MADE THE RAILS",
			tut.step_id() == "cart4", "it is on '%s'" % tut.step_id())
	check("F: ...still running rather than stuck or finished", tut.is_running(), "")
	check("F: ...asking for the missing thing in the manual's own words",
			tut.instruction() == String(HelpScreen.STEPS[3]), tut.instruction())
	# THE RIGHT-HAND PAIR IS UNTOUCHED, which is the "no further back than it
	# has to" half: a rail that took its own two wheels with it invalidates the
	# left pair and the weld, and nothing else. The tutorial has to walk PAST
	# the wheel steps (they are broken too) and stop at the one that puts the
	# rails on, because that is the earliest thing that is missing.
	check("F: ...and the right-hand pair it still has is still its own",
			_wheels_on_slot(3) == wheels3,
			"%d on key 3, was %d" % [_wheels_on_slot(3), wheels3])
	check("F: ...and the left pair went with the rail they were bolted to",
			_wheels_on_slot(1) < 2, "%d still on key 1" % _wheels_on_slot(1))
	await shot("f01_walked_back")

	# ...and putting it back moves it forwards again. One Z is what a player
	# would reach for; if the undo does not carry the weld with the prop the
	# rail is welded on again with the tool, because the claim under test here
	# is the TUTORIAL's behaviour and not the undo stack's.
	await tap(KEY_Z)
	await frames(30)
	var back := SandboxState.assembly_of(deck).size()
	note("    one Z restored the assembly to %d members" % back)
	if back < 3:
		var g := _find_prop("prop_girder_metal_short")
		if g != null and await pick_tool("Weld"):
			await weld_two(g, deck)
			await frames(16)
			back = SandboxState.assembly_of(deck).size()
			note("    ...re-welded by hand instead; %d members" % back)
	await frames(20)
	check("F: putting the rail back lets it climb again",
			back >= 3 and tut.step_id() != "cart4",
			"%d members, on '%s'" % [back, tut.step_id()])
	await pick_tool("Grip Beam")
	await frames(4)


func _wheels_on_slot(slot: int) -> int:
	var n := 0
	for c in ToolConstraint.all(_tree):
		var l := c as ToolConstraint
		if l != null and l.kind == "wheel" and int(l.get("slot")) == slot:
			n += 1
	return n


# =====================================================================
#  G. the player wanders off
# =====================================================================
func g_it_survives_a_player_wandering_off() -> void:
	note("--- G. seventy metres away ------------------------------------------")
	var was := tut.step_id()
	var idx := tut.index()
	await teleport(Vector3(-70.0, PLAZA + 0.05, 60.0), Vector3(1.0, 0.0, 0.0))
	await wait(1.5)
	check("G: wandering off does not stop the tutorial", tut.is_running(), "")
	check("G: ...and does not reset it",
			tut.index() == idx and tut.step_id() == was,
			"'%s' -> '%s'" % [was, tut.step_id()])
	check("G: ...and it is still saying something you could act on",
			tut.instruction().length() > 20, tut.instruction())
	await shot("g01_far_away")
	if deck != null and is_instance_valid(deck):
		await teleport(deck.global_position + Vector3(6.0, 0.4, 0.0),
				Vector3(-1.0, 0.0, 0.0))
	await frames(8)


# =====================================================================
#  H. drive it at the ramp, and finish
# =====================================================================
func h_it_finishes() -> void:
	note("--- H. the last step, and the end -----------------------------------")
	if deck == null or not is_instance_valid(deck):
		check("H: there is a cart to drive", false, "")
		return
	# Climb whatever the rail removal cost. Everything between cart5 and cart9
	# is already true of this machine except the tool choice and one drive.
	for attempt in 8:
		if not tut.is_running() or tut.step_id() == "cart10":
			break
		var id := tut.step_id()
		if id == "cart5":
			await pick_tool("Wheel")
			var t: SandboxTool = mount.active()
			for i in 12:
				if int(t.get("slot")) == 1:
					break
				await scroll(false, 1)
				await frames(2)
		elif id == "cart8":
			await pick_tool("Grip Beam")
			if not await aim_from_ring(deck, 4.4):
				await aim_at(deck.global_position)
			await tap(KEY_R)
		elif id == "cart9":
			await settle([deck], 6.0)
			await _hold_pair(KEY_1, KEY_3, 3.0)
		await frames(14)
	check("H: the tutorial is on its last step", tut.step_id() == "cart10",
			tut.step_id())

	var yard: Yard = world.get_node_or_null("Yard")
	if not check("H: the yard has a launch ramp", yard != null):
		return
	var ramp: Vector3 = yard.launch_ramp_base().origin
	await pick_tool("Grip Beam")
	await settle([deck], 6.0)
	var d0 := _flat_to(ramp)
	note("    the cart starts %.1f m from the ramp; the step wants %.0f m of that"
			% [d0, Tutorial.RAMP_CLOSE_M])

	# WHICH WAY IS FORWARD, ONCE. The first version of this re-measured the
	# heading by driving 0.7 s before every pass, which (a) walked the cart
	# further from the ramp on every pass and (b) killed the yaw rate the pivot
	# had just built, so a 165 degree correction closed at three and a half
	# degrees a pass and never converged. It is measured once and then carried
	# in the cart's OWN frame, so the same axis can be re-read out of its basis
	# however far it has turned.
	var seen := await _measured_heading()
	if not check("H: the cart can be driven at all", seen != Vector3.ZERO, ""):
		return
	var fwd_local := deck.global_basis.orthonormalized().inverse() * seen

	# --- aim it. The manual's own pivot gesture: 1+4 one way, 2+3 the other ---
	#
	# TWO THINGS THIS HAS TO LEARN AT RUNTIME, and the first version of it
	# assumed both. WHICH pair turns which way depends on which side of a
	# hand-built cart ended up on key 1, so the direction is tried and REVERSED
	# if it made things worse. And HOW FAST is not a constant either: a fixed
	# 1.8 s burst measured between 31 and 72 degrees a second on the same cart
	# and swung it from -132 degrees to +172 and back, for sixteen passes,
	# never converging. The burst is proportional to the error now.
	var err := _heading_error(fwd_local, ramp)
	note("    it is pointing %.0f deg away from the ramp" % rad_to_deg(err))
	var dir := -1
	for i in 24:
		if absf(err) <= deg_to_rad(20.0):
			break
		var dur: float = clampf(absf(err) / deg_to_rad(120.0) * 0.9, 0.18, 0.9)
		if dir > 0:
			await _hold_pair(KEY_1, KEY_4, dur)
		else:
			await _hold_pair(KEY_2, KEY_3, dur)
		await wait(0.4)
		var now := _heading_error(fwd_local, ramp)
		if absf(now) > absf(err) + deg_to_rad(6.0):
			dir = -dir
			note("    pivot %d: %.0f -> %.0f deg, wrong way round; reversing"
					% [i + 1, rad_to_deg(err), rad_to_deg(now)])
		else:
			note("    pivot %d: %.0f deg off, %.1f m out"
					% [i + 1, rad_to_deg(now), _flat_to(ramp)])
		err = now
	check("H: '1 and 4 PIVOT IT ON THE SPOT' — it can be aimed at the ramp",
			absf(err) <= deg_to_rad(20.0),
			"%.0f deg off after pivoting" % rad_to_deg(err))

	# --- and drive it there -------------------------------------------------
	#
	# AND GET IT UNSTUCK WHEN IT IS. A hand-built cart driven across a yard runs
	# into the plaza's own kerb, the block, and each of §7's clusters, and the
	# first version of this loop reported "0.0 m closed" twelve times in a row
	# against something it never named. When a run closes nothing it now says
	# what the machine is doing (`freeplay_manual._cart_state()`), reverses off
	# whatever it is on, and turns before trying again — which is what a player
	# does, and it is the same two key pairs the manual teaches.
	var stuck := 0
	for i in 16:
		if not tut.is_running():
			break
		err = _heading_error(fwd_local, ramp)
		if absf(err) > deg_to_rad(30.0):
			var dur2: float = clampf(absf(err) / deg_to_rad(120.0) * 0.9, 0.18, 0.9)
			if dir > 0:
				await _hold_pair(KEY_1, KEY_4, dur2)
			else:
				await _hold_pair(KEY_2, KEY_3, dur2)
			await wait(0.3)
			continue
		var was := _flat_to(ramp)
		await _hold_pair(KEY_1, KEY_3, 3.0)
		var closed := was - _flat_to(ramp)
		note("    run %d: %.1f m out (%.1f m closed of the %.0f it wants, %.1f m "
				% [i + 1, _flat_to(ramp), d0 - _flat_to(ramp),
				Tutorial.RAMP_CLOSE_M, closed] + "on this run)")
		if closed < 0.5:
			stuck += 1
			if stuck == 1:
				_cart_state("stuck on run %d" % (i + 1))
			await _hold_pair(KEY_2, KEY_4, 1.5)
			await wait(0.3)
			if dir > 0:
				await _hold_pair(KEY_1, KEY_4, 0.5)
			else:
				await _hold_pair(KEY_2, KEY_3, 0.5)
			await wait(0.3)
	if stuck > 0:
		note("    it got stuck on %d of the runs and backed out of it" % stuck)
	await frames(24)
	note("    it ended %.1f m out, having started %.1f m out"
			% [_flat_to(ramp), d0])
	check("H: DRIVING IT AT THE RAMP FINISHES THE TUTORIAL",
			not tut.is_running() and tut.index() >= tut.step_count(),
			"running=%s, step %d of %d"
			% [tut.is_running(), tut.index() + 1, tut.step_count()])
	await shot("h01_finished")


## How far off the ramp the cart is pointing, in radians, signed about world up.
func _heading_error(fwd_local: Vector3, ramp: Vector3) -> float:
	if deck == null or not is_instance_valid(deck):
		return 0.0
	var heading: Vector3 = deck.global_basis.orthonormalized() * fwd_local
	heading.y = 0.0
	if heading.length() < 0.01:
		return 0.0
	heading = heading.normalized()
	var want := ramp - deck.global_position
	want.y = 0.0
	if want.length() < 0.01:
		return 0.0
	return heading.signed_angle_to(want.normalized(), Vector3.UP)


func _flat_to(at: Vector3) -> float:
	if deck == null or not is_instance_valid(deck):
		return 1e9
	return Vector2(deck.global_position.x - at.x,
			deck.global_position.z - at.z).length()


## WHICH WAY IS FORWARD? Measured by driving, not by picking an axis: a cart
## built by hand out of the spawn menu is square with nothing.
func _measured_heading() -> Vector3:
	var p0 := deck.global_position
	await _hold_pair(KEY_1, KEY_3, 0.7)
	await frames(6)
	var d := deck.global_position - p0
	d.y = 0.0
	return d.normalized() if d.length() > 0.3 else Vector3.ZERO


# =====================================================================
#  I. skippable, and replayable
# =====================================================================
func i_skippable_and_replayable() -> void:
	note("--- I. skip and replay ----------------------------------------------")
	await tap_action("tutorial")
	await frames(8)
	check("I: it can be started again after it has been finished",
			tut.is_running(), "")
	check("I: ...from the top", tut.index() == 0 and tut.step_id() == "look",
			"%d / %s" % [tut.index(), tut.step_id()])
	check("I: ...saying the first thing it ever said",
			tut.instruction() == _text_of("look"), tut.instruction())
	await tap_action("tutorial")
	await frames(8)
	check("I: one press skips the whole thing", not tut.is_running(), "")
	check("I: ...and it draws nothing once it is skipped",
			not _tut_layer_visible(), "")
	# The manual's row starts it too — the door a player who went looking finds.
	var h := _help()
	if h != null:
		await tap_action("help")
		await frames(5)
		var r := h.tutorial_rect()
		if check("I: the manual draws a 'Start the tutorial' row", r.size.x > 0.0,
				str(r)):
			await click_at(r.get_center())
			await frames(8)
			check("I: clicking it starts the tutorial and closes the manual",
					tut.is_running() and not h.is_open(),
					"tutorial=%s manual=%s" % [tut.is_running(), h.is_open()])
		if h.is_open():
			await tap(KEY_ESCAPE)
			await frames(4)
	if tut.is_running():
		await tap_action("tutorial")
		await frames(5)
	check("I: nothing is left running at the end", not tut.is_running(), "")


func _tut_layer_visible() -> bool:
	for c in tut.get_children():
		if c is CanvasLayer:
			return (c as CanvasLayer).visible
	return false
