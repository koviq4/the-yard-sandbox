extends ToolScenario
## UNDO (Z) — A MIXED SESSION, REVERSED ONE STEP AT A TIME, IN EXACT ORDER.
##
## The brief names the failure this scenario exists to catch: "a critic will
## specifically try to make undo skip a step". So it does not check that undo
## "works"; it checks that after N actions, N presses of Z reverse exactly those
## N actions, newest first, one per press, and that after each press the world
## is what it was before that action - not merely emptier than it was.
##
## THE SESSION, and why it is eight steps rather than the seven the brief lists:
##
##     1  spawn   crate wood          <- the brief's "spawn"
##     2  spawn   crate metal         <- "spawn"
##     3  spawn   crate wood large    <- the extra one, see below
##     4  weld    1 to 2              <- "weld"
##     5  rope    2 to 3              <- "rope"
##     6  spawn   barrel plastic      <- "spawn"
##     7  wheel   on 1                <- "wheel"
##     8  thruster on 3               <- "thruster"
##     9  spawn   a ragdoll           <- the Q menu's ordinary spawn
##
## The third spawn is there because welding the first two props makes them ONE
## simulated body (weld_link.gd is a merge, not a joint), so a rope tied between
## them afterwards would have both ends on the same body - a constraint that
## constrains nothing, and a rope-shaped hole in the test. Every other act is
## the brief's, in the brief's order, and the extra spawn makes this a strictly
## longer stack to unwind rather than a shorter one.
##
## EVERY ACT IS MADE WITH THE GAME'S OWN TOOLS through synthesized clicks, and
## every undo is a synthesized press of Z. Nothing here calls `Sandbox.undo()`
## directly, so a broken key binding fails this scenario rather than hiding
## behind a method call.
##
## THREE THINGS ARE ASSERTED AFTER EVERY SINGLE PRESS:
##   * the stack is exactly one shorter than it was;
##   * the LABELS still on it are exactly the expected prefix - this is the
##     check that catches a skipped step, because skipping shows up as two
##     labels disappearing for one press;
##   * the world SIGNATURE (every prop id in the world, sorted, plus a count of
##     every kind of constraint) equals the signature captured before that step
##     was taken, and the props that should still be there have not moved.

const TOL := 0.001                    ## metres; every prop here is frozen

var props: Array = []                 ## the four, in spawn order
var sigs: Array = []                  ## world signature BEFORE step i
var places: Array = []                ## where each prop was put
var expect: Array = []                ## the label stack we expect to build up


func run() -> void:
	await boot()
	await _reset()
	await _build()
	await _unwind()
	note("undo_order complete")


func _reset() -> void:
	await clear_props()
	Sandbox.cleanup()
	await frames(4)
	check("the yard starts empty", Props.all_props().is_empty()
			and ToolConstraint.all(_tree).is_empty(),
			"%d props, %d constraints" % [Props.all_props().size(),
					ToolConstraint.all(_tree).size()])
	check("...and so does the undo stack", Sandbox.undo_depth() == 0,
			"depth %d" % Sandbox.undo_depth())


# =====================================================================
#  the world signature
# =====================================================================
## Everything that must come back the same, as one comparable string: which
## props exist (by id, sorted, so identity is not what is being compared - the
## undone-and-nothing-else world is allowed to hold different OBJECTS) and how
## many constraints of each kind. Sub-links count too: a thruster's internal
## weld is part of the world and has to disappear with it.
func sig() -> String:
	var ids: Array = []
	for p in Props.all_props():
		ids.append(SandboxProp.prop_id(p))
	ids.sort()
	var links := {}
	for c in ToolConstraint.all(_tree):
		var k: String = (c as ToolConstraint).kind
		links[k] = int(links.get(k, 0)) + 1
	var kinds: Array = links.keys()
	kinds.sort()
	var lparts: Array = []
	for k in kinds:
		lparts.append("%s:%d" % [k, links[k]])
	# A RAGDOLL IS NOT A PROP AND NOT A CONSTRAINT, so it needs its own term or
	# the signature cannot tell "the ragdoll spawn was undone" from "nothing
	# happened". It is counted rather than named: there is no ragdoll id, and
	# what this scenario is asking is how many rigs are standing in the yard.
	return "props[%s] links[%s] rags[%d]" % [", ".join(PackedStringArray(ids)),
			", ".join(PackedStringArray(lparts)),
			_tree.get_nodes_in_group("ragdoll").size()]


## Snapshot the world and the label stack, then run one act.
## THE EXPECTED LABEL IS BUILT FROM `SandboxProp.pretty()`, NOT TYPED OUT.
##
## It used to read `step("spawn CRATE WOOD")`, i.e. it pinned the block capitals
## `pretty()` happened to emit. That made a formatting decision in one file
## enforceable from five others, and it is why the shouting readouts survived
## the §8 font wave: the checks that would have caught them were written in the
## shout. What this scenario is FOR is the ORDER of the undo stack and the fact
## that each entry names the thing it will undo — so the label is composed the
## same way the game composes it, and the FORMAT is asserted once, on its own,
## in `_check_the_label_format()`.
func step(label: String) -> void:
	sigs.append(sig())
	expect.append(label)


## The one place the wording of an undo label is pinned. One check instead of
## five literals scattered through the file, and it fails on the thing that
## actually matters — a label that shouts, or that leaks the loader's `prop_`
## namespace at the player.
func _check_the_label_format() -> void:
	var crate := SandboxProp.pretty("prop_crate_wood_small")
	var wheel := SandboxProp.pretty("tool_wheel")
	check("an undo label is words, not an id, and does not shout",
			crate == "crate wood small" and wheel == "wheel",
			"prop_crate_wood_small -> '%s', tool_wheel -> '%s'" % [crate, wheel])
	check("...and the toast that draws it sentence-cases it",
			UiFont.sentence("spawn " + crate) == "Spawn crate wood small",
			"'%s'" % UiFont.sentence("spawn " + crate))


# =====================================================================
#  building
# =====================================================================
## Spawn a prop resting on the plaza at (x, z) and freeze it there on the spawn
## frame, so nothing in this scenario can move by itself and every position
## comparison is exact. (contraption_cart.place_exact's argument, in short: a
## part that falls for two rendered frames before it is frozen is a part that
## is 8 mm out of where the test thinks it is.)
func put(id: String, x: float, z: float) -> RigidBody3D:
	var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
	var at := Vector3(x, Yard.PLAZA_Y + half + 0.01, z)
	var b := Props.spawn(id, Transform3D(Basis.IDENTITY, at))
	b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	b.freeze = true
	b.set_meta("gripbeam_frozen", true)
	await frames(2)
	b.global_transform = Transform3D(Basis.IDENTITY, at)
	await frames(2)
	props.append(b)
	places.append(at)
	return b


func _build() -> void:
	note("--- the session ------------------------------------------------------")
	_check_the_label_format()

	step("spawn %s" % SandboxProp.pretty("prop_crate_wood"))
	var p1 := await put("prop_crate_wood", 0.0, 0.0)
	step("spawn %s" % SandboxProp.pretty("prop_crate_metal"))
	var p2 := await put("prop_crate_metal", 0.0, 1.15)
	step("spawn %s" % SandboxProp.pretty("prop_crate_wood_large"))
	var p3 := await put("prop_crate_wood_large", 3.2, 1.15)
	check("three props are in the world", Props.all_props().size() == 3,
			"%d" % Props.all_props().size())

	# --- 4. the weld, two real clicks of the Weld tool ---
	check("cycled to the Weld tool", await pick_tool("Weld"), mount.active_name())
	step("weld")
	var welded := await click_prop(p1, 4.2) and await click_prop(p2, 4.2)
	await frames(4)
	check("welded the first two crates", welded and constraints_of("weld") == 1,
			"%d welds" % constraints_of("weld"))

	# --- 5. the rope, two more ---
	check("cycled to the Rope tool", await pick_tool("Rope"), mount.active_name())
	step("rope")
	var roped := await click_prop(p2, 4.2) and await click_prop(p3, 4.6)
	await frames(4)
	check("roped the second crate to the third", roped and constraints_of("rope") == 1,
			"%d ropes" % constraints_of("rope"))

	# --- 6. a fourth prop, spawned in the middle of the session ---
	step("spawn %s" % SandboxProp.pretty("prop_barrel_plastic"))
	await put("prop_barrel_plastic", 0.0, -3.0)
	check("four props are in the world", Props.all_props().size() == 4,
			"%d" % Props.all_props().size())

	# --- 7. a wheel on the first crate ---
	check("cycled to the Wheel tool", await pick_tool("Wheel"), mount.active_name())
	step("wheel")
	var hit := await click_face(p1, Vector3.LEFT)
	await frames(6)
	check("bolted a wheel to the first crate",
			not hit.is_empty() and links_of("wheel").size() == 1,
			"%d wheels (aim %s)" % [links_of("wheel").size(),
					"ok" if not hit.is_empty() else "MISSED"])

	# --- 8. a thruster on the third ---
	check("cycled to the Thruster tool", await pick_tool("Thruster"), mount.active_name())
	step("thruster")
	hit = await click_face(p3, Vector3.RIGHT)
	await frames(6)
	check("mounted a thruster on the third crate",
			not hit.is_empty() and links_of("thruster").size() == 1,
			"%d thrusters (aim %s)" % [links_of("thruster").size(),
					"ok" if not hit.is_empty() else "MISSED"])

	# --- 9. A RAGDOLL, which is the case this whole act existed to close ---
	# Spawning one from the Q menu is the ordinary way to get a ragdoll, and
	# until now pressing Z afterwards did nothing at all: `Props.spawned` never
	# fires for a rig (it is not a prop and not a RigidBody3D), so nothing was
	# ever recorded. It is the LAST act deliberately — the first press of Z has
	# to reach it, which is the property a player notices.
	step("spawn ragdoll")
	var rag := Ragdoll.spawn(Transform3D(Basis.IDENTITY,
			Vector3(-4.2, Yard.PLAZA_Y + 0.05, -2.0)), "yard_blue")
	await wait(1.2)
	check("a ragdoll went into the yard", rag != null
			and _tree.get_nodes_in_group("ragdoll").size() == 1,
			"%d rigs" % _tree.get_nodes_in_group("ragdoll").size())
	check("...with all eleven of its bodies",
			rag != null and rag.limbs().size() == 11,
			"%d limbs" % (rag.limbs().size() if rag != null else -1))

	await shot("built")
	note("    final world: %s" % sig())
	note("    undo stack:  %s" % [Sandbox.undo_labels()])

	# THE STACK IS THE SESSION, IN ORDER. Everything below depends on this, so
	# it is checked as a whole before a single Z is pressed.
	check("the undo stack is exactly the nine things that were done",
			Sandbox.undo_depth() == expect.size()
					and _labels_match(Sandbox.undo_labels(), expect),
			"got %s" % [Sandbox.undo_labels()])


## Compare case-insensitively: the stack stores what the tools reported and the
## HUD upper-cases for display, and this test is about ORDER, not about casing.
static func _labels_match(got: Array, want: Array) -> bool:
	if got.size() != want.size():
		return false
	for i in got.size():
		if String(got[i]).to_lower() != String(want[i]).to_lower():
			return false
	return true


# =====================================================================
#  undoing, one press at a time, all the way back to nothing
# =====================================================================
func _unwind() -> void:
	note("--- undoing ----------------------------------------------------------")
	for i in range(expect.size() - 1, -1, -1):
		var was := Sandbox.undo_depth()
		var undoing := String(expect[i])
		await tap(KEY_Z)
		await frames(6)          # queue_free lands at the end of a frame

		check("Z %d: one press took exactly one step off the stack (%s)"
				% [expect.size() - i, undoing],
				Sandbox.undo_depth() == was - 1,
				"depth %d -> %d" % [was, Sandbox.undo_depth()])
		check("Z %d: ...and it took the RIGHT one, leaving %s"
				% [expect.size() - i, "nothing" if i == 0 else String(expect[i - 1])],
				_labels_match(Sandbox.undo_labels(), expect.slice(0, i)),
				"left %s" % [Sandbox.undo_labels()])
		check("Z %d: the world is what it was before '%s'"
				% [expect.size() - i, undoing],
				sig() == String(sigs[i]),
				"got %s / want %s" % [sig(), sigs[i]])
		_check_places(expect.size() - i)
		if expect.size() - i == 1:
			await shot("after_first_undo")
		if i == 2:
			await shot("half_way_back")

	await shot("back_to_empty")
	check("undoing everything leaves an empty yard",
			Props.all_props().is_empty(), "%d props left" % Props.all_props().size())
	check("...with no ragdoll left standing in it",
			_tree.get_nodes_in_group("ragdoll").is_empty(),
			"%d rigs left" % _tree.get_nodes_in_group("ragdoll").size())
	check("...with no constraints left behind",
			ToolConstraint.all(_tree).is_empty(),
			"%d constraints left" % ToolConstraint.all(_tree).size())
	check("...and nothing left on the stack", Sandbox.undo_depth() == 0,
			"depth %d" % Sandbox.undo_depth())

	# One more press on an empty stack must be a refusal, not an error and not a
	# quiet reach further back than there is.
	await tap(KEY_Z)
	await frames(3)
	check("pressing Z again on an empty stack does nothing",
			Sandbox.undo_depth() == 0 and Props.all_props().is_empty())
	check("...and says so", _toast_says("nothing to undo"),
			"%s" % [Sandbox.toasts().rows()])


## Every prop that has NOT been undone yet is still exactly where it was put.
## An undo that reverses the right step but jogs the rest of the world is not an
## undo.
func _check_places(press: int) -> void:
	var moved := 0
	var worst := 0.0
	for i in props.size():
		var p: Variant = props[i]
		if p == null or not is_instance_valid(p):
			continue
		var d: float = (p as RigidBody3D).global_position.distance_to(places[i])
		worst = maxf(worst, d)
		if d > TOL:
			moved += 1
	check("Z %d: nothing else in the yard moved" % press, moved == 0,
			"%d moved, worst %.6f m" % [moved, worst])


func _toast_says(text: String) -> bool:
	for r in Sandbox.toasts().rows():
		if String(r).to_lower().contains(text.to_lower()):
			return true
	return false
