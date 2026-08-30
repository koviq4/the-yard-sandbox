extends FreeplayScenario

## FREE PLAY — THE MANUAL, TAKEN AT ITS WORD.
##
## `HelpScreen`'s "Your first cart" is ten numbered steps and it is the first
## thing a new player will follow. `ui_help.gd` proves the screen DRAWS them and
## that a few keywords are present; nothing until now has ever DONE them. This
## scenario does: it stands where step 1 says, opens the tab step 2 names, picks
## up the deck the way step 3 describes, welds the rails step 4 asks for, cycles
## to the tool step 5 names with the keys step 5 names, places the wheels on the
## keys steps 6 and 7 promise, unfreezes with step 8's R, and drives on step 9's
## key pairs. Every claim is a check.
##
## A MANUAL THAT LIES IS WORSE THAN NO MANUAL, so the truthfulness half (section
## B) is deliberately written against the LIVE catalog rather than against a
## copy of the words: it asks the spawn menu which family it files a prop under
## and the prop registry what that prop is called, so renaming a prop or moving
## a family breaks this scenario rather than quietly making the manual wrong.
##
## Section D then plays the "Then what" paragraph, which makes four more claims:
## a Thruster on key 5, a duplicate that drives, and a save/clear/load round
## trip that "drives exactly as far as it did before".

const PLAZA := Yard.PLAZA_Y            ## 0.20
const RAIL_Y := 0.5                    ## plaza + one wheel radius
const DECK_Y := 0.6325                 ## rail top (0.6) + half the deck
const RAIL_Z := 0.5

var deck: RigidBody3D
var rail_l: RigidBody3D
var rail_r: RigidBody3D
var start_census: Dictionary = {}
var drove_forward := 0.0


func run() -> void:
	await boot()
	start_census = census()
	note("census at boot: %s" % census_text(start_census))

	await a_open_the_manual()
	await b_the_words_are_true()
	await c_the_ten_steps()
	await c2_square_a_part_to_the_cart()
	await d_then_what()
	await e_census()


# =====================================================================
#  A. the manual opens the way it says it does
# =====================================================================
func a_open_the_manual() -> void:
	note("--- A. the manual key, and the row at the foot of the spawn menu ----")
	var h := _help()
	if not check("the manual is in the game", h != null):
		return
	await tap_action("help")
	await frames(4)
	check("the key it prints opens it", h.is_open(), KeyNames.keys_for("help"))
	check("...on a section with a name", h.section() != "", h.section())
	await shot("a01_manual_open")

	# The one thing about the manual that is a PLAY fact rather than a UI fact:
	# it must not stop the world, because a player opens it mid-build.
	check("...and the game did not pause", not _tree.paused)

	h.set_section("cart")
	await frames(3)
	await shot("a02_first_cart")
	await tap(KEY_ESCAPE)
	await frames(4)
	check("Escape closes it", not h.is_open())

	# The other door §8 promises: the outlined row at the foot of the tab column.
	var m := spawn_menu()
	if m != null:
		await tap_q()
		await frames(3)
		var r := m.help_rect()
		if r.size.x > 0.0:
			await click_at(r.get_center())
			await frames(5)
			check("the spawn menu's 'How to play' row opens it too", h.is_open())
			await tap(KEY_ESCAPE)
			await frames(4)
		else:
			check("the spawn menu's 'How to play' row opens it too", false,
					"no help row is drawn")
		await close_menu()
	await frames(3)


func _help() -> HelpScreen:
	var l := _tree.get_nodes_in_group(HelpScreen.GROUP)
	return l[0] as HelpScreen if not l.is_empty() else null


# =====================================================================
#  B. every noun in the walkthrough exists, and is where it says it is
# =====================================================================
## THE INSTRUMENT: for each step, find every spawn-menu FAMILY LABEL and every
## prop DISPLAY NAME that appears in its text, both read live. A step that names
## a family and a prop is making a claim about where that prop is filed, and
## that claim is checkable. A step that tells you to spawn something and names
## nothing the library answers to is making a claim that is simply false.
func b_the_words_are_true() -> void:
	note("--- B. the walkthrough's nouns, against the live catalog -------------")
	var h := _help()
	if h == null:
		return
	var steps: Array = h.steps()
	check("the walkthrough is ten steps", steps.size() == 10, "%d" % steps.size())

	# --- the props the walkthrough's machine is actually made of -------------
	# Not a guess: `contraption_cart.gd` builds this machine out of exactly
	# these two ids, and the manual says in as many words that it is the same
	# machine the suite builds.
	var must_name := ["prop_chassis_plate_metal", "prop_girder_metal_short"]
	var all_text := " ".join(PackedStringArray(steps))
	for id in must_name:
		var disp := _display_name(id)
		check("the walkthrough calls %s by the name the menu shows ('%s')"
				% [id, disp], _mentions(all_text, disp),
				"the steps say: %s" % _quoted_near(all_text, disp))

	# --- and every family it names really holds the prop it names beside it --
	var claims := 0
	for i in steps.size():
		var txt := String(steps[i])
		var fam := _family_label_in(txt)
		if fam == "":
			continue
		for id in Props.list_props():
			var disp := _display_name(id)
			if disp == "" or not _mentions(txt, disp):
				continue
			claims += 1
			var actual := _family_label_of(id)
			check("step %d files '%s' under '%s', and the menu really does"
					% [i + 1, disp, fam], actual == fam,
					"the menu files it under '%s'" % actual)
	check("...and the walkthrough makes at least one such claim", claims >= 1,
			"%d" % claims)

	# --- the keys it names are the keys the game answers to -----------------
	check("step 5's [ and ] really are the tool-cycle binds",
			HelpScreen.keys_for("tool_prev").contains("[")
			and HelpScreen.keys_for("tool_next").contains("]"),
			"prev=%s next=%s" % [HelpScreen.keys_for("tool_prev"),
					HelpScreen.keys_for("tool_next")])
	check("step 8's R really is the unfreeze key",
			GripBeam.KEY_UNFREEZE == KEY_R)
	check("step 2's Q really is the spawn-menu key",
			SpawnMenu.KEY_OPEN == KEY_Q)
	check("step 3's Shift+E really is the snap gesture",
			GripBeam.KEY_SNAP == KEY_SHIFT and GripBeam.KEY_ROTATE == KEY_E)
	# "Then what" now tells you to hold Ctrl over the cart and press Ctrl+E. The
	# same rule as every other key on this screen: the sentence has to name the
	# key the tool actually branches on.
	h.set_section("cart")
	await frames(2)
	var cart_text := " ".join(h.body_lines())
	check("'Then what' names the square-to-a-prop key the Grip Beam reads",
			cart_text.findn("%s+%s" % [HelpScreen.code_name(GripBeam.KEY_ALIGN),
					HelpScreen.code_name(GripBeam.KEY_ROTATE)]) >= 0,
			"the paragraph reads: %s"
			% cart_text.substr(maxi(0, cart_text.length() - 220)))

	# --- STEP 4 IS THE ONE THAT CANNOT BE DONE AS WRITTEN -------------------
	# Welding wants the Multi-Tool in your hands and holding wants the Grip
	# Beam, and they are the same belt: `ToolManager` runs exactly one tool and
	# `GripBeam._unhandled_input()` is gated on `is_active()`. So there is no
	# moment at which you are holding a girder under the deck AND able to click
	# it with Weld. The gesture that works is the one step 3 already taught —
	# carry it into place and RIGHT-CLICK to freeze it there — and step 4 has to
	# say so or the reader is stuck.
	var step4 := String(steps[3]) if steps.size() > 3 else ""
	check("step 4 says how to hold a rail in place while you weld it",
			step4.to_lower().contains("freeze")
			or step4.to_lower().contains("right-click"),
			"step 4 reads: %s" % step4)
	check("...and the belt really does run one tool at a time (why it must)",
			mount.tools().size() > 1 and mount.active() != null,
			"%d tools, active = %s" % [mount.tools().size(), mount.active_name()])

	# --- THE HINT LINE HAS TO NAME KEYS AS KEYS ----------------------------
	# The manual draws every key in a chip — [Shift+E], [R], [LMB] — and the
	# bottom-left hint panel is the same information for the same player, one
	# second later. It was authored lowercase and `UiFont.sentence()` only
	# raises the FIRST letter of a line, so the beam read "hold lmb to grab -
	# r unfreezes": five key names set as ordinary words, in a line whose whole
	# job is to tell you which key to press. Nothing in the belt may do that.
	var shouty := PackedStringArray()
	for t in mount.tools():
		var ht := " " + String((t as SandboxTool).tool_hint()) + " "
		for token in [" lmb ", " rmb ", " shift+e ", " lmb,", " rmb,"]:
			if ht.find(token) >= 0:
				shouty.append("%s: %s" % [(t as SandboxTool).tool_name(),
						(t as SandboxTool).tool_hint()])
				break
	check("every tool's hint names its keys as KEYS, not as words",
			shouty.is_empty(), " | ".join(shouty))

	# --- NO ROW MAY LEAN ON THE ROW ABOVE IT -------------------------------
	# `control_rows()` builds the Controls list out of `InputMap.get_actions()`,
	# which is the ORDER IN project.godot — not an order this file chooses. So a
	# sentence that refers to the previous row is a sentence that will be wrong
	# the moment anybody rebinds or reorders an action. Found by reading a real
	# frame: `-` was described as "Lower THE SAME setting" and is drawn ABOVE
	# `=`, the row that says which setting that is
	# (`freeplay_manual_01_a01_manual_open.png`).
	var leaning := PackedStringArray()
	for entry in h.control_rows() + h.raw_rows():
		var r: Dictionary = entry
		var t := String(r.get("text", "")).to_lower()
		for phrase in ["the same ", "as above", "likewise", "ditto",
				"the one above", "that setting"]:
			if t.find(phrase) >= 0:
				leaning.append("%s: %s" % [r.get("keys", "?"), r.get("text", "")])
				break
	check("no control sentence leans on the row above it", leaning.is_empty(),
			" | ".join(leaning))


static func _display_name(id: String) -> String:
	return String(Props.prop_meta(id).get("display_name", ""))


static func _family_label_of(id: String) -> String:
	var fam := String(Props.prop_meta(id).get("family", ""))
	return String(SpawnMenu.FAMILY_LABEL.get(fam, fam))


static func _family_label_in(txt: String) -> String:
	for k in SpawnMenu.FAMILY_LABEL:
		var label := String(SpawnMenu.FAMILY_LABEL[k])
		if txt.findn(label) >= 0:
			return label
	return ""


## Does the text name this prop? Plurals count ("two Short Steel Girders"), so
## the trailing "s" a sentence adds is not a naming error.
static func _mentions(txt: String, disp: String) -> bool:
	if disp == "":
		return false
	return txt.findn(disp) >= 0


## The clause around whatever the manual DOES say there, for the failure detail.
static func _quoted_near(txt: String, _disp: String) -> String:
	return txt.substr(0, mini(txt.length(), 220))


# =====================================================================
#  C. the ten steps, done
# =====================================================================
func c_the_ten_steps() -> void:
	note("--- C. doing what it says, step by step ------------------------------")

	# ---- 1. stand on the plaza near the origin cross -----------------------
	await teleport(Vector3(0.0, PLAZA + 0.05, -6.0), Vector3(0.0, 0.0, 1.0))
	await frames(4)
	var flat := _ground_is_flat(Vector3.ZERO, 3.0)
	check("step 1: the ground by the origin cross really is flat",
			flat <= 0.02, "worst height difference %.4f m over a 3 m square" % flat)

	# ---- 2. Q menu -> the tab it names -> the Chassis Plate ----------------
	var before := _tree.get_nodes_in_group("prop").size()
	await aim_at(Vector3(0.0, PLAZA, 0.0))
	var m := spawn_menu()
	var ghost_at := Vector3.ZERO
	if not await menu_spawn("props", "prop_chassis_plate_metal"):
		check("step 2: the Chassis Plate tile can be clicked", false, "")
		return
	if m != null:
		ghost_at = m.ghost_transform().origin
	await close_menu()
	await frames(6)
	var props := _tree.get_nodes_in_group("prop")
	if not check("step 2: clicking the tile put ONE deck in the world",
			props.size() == before + 1, "%d -> %d" % [before, props.size()]):
		return
	deck = props[props.size() - 1] as RigidBody3D
	await settle([deck], 5.0)
	check("step 2: 'it lands where the blue outline is'",
			ghost_at == Vector3.ZERO
			or Vector2(deck.global_position.x - ghost_at.x,
					deck.global_position.z - ghost_at.z).length() < 0.35,
			"%.3f m from the ghost" % deck.global_position.distance_to(ghost_at))
	check("step 2: 'That is your deck' — and it is the deck the suite uses",
			SandboxProp.prop_id(deck) == "prop_chassis_plate_metal",
			SandboxProp.prop_id(deck))

	# ---- 3. pick it up, Shift+E, lift to waist height, RMB to freeze -------
	await pick_tool("Grip Beam")
	var froze := await _carry_and_freeze(deck, Vector3(0.0, DECK_Y, 0.0), true)
	check("step 3: the beam picked the deck up and RMB froze it in the air",
			froze, "")
	if froze:
		var miss := deck.global_position.distance_to(Vector3(0.0, DECK_Y, 0.0))
		check("step 3: ...and the beam put it where you were pointing",
				miss < 0.25, "%.3f m from the mark" % miss)
		var dot := deck.global_basis.y.dot(Vector3.UP)
		check("step 3: 'press Shift+E straight away so it is square' — it is",
				dot > 0.999, "up-axis dot %.5f" % dot)
		check("step 3: it is frozen where it was left, not on the ground",
				GripBeam.is_frozen(deck) and deck.global_position.y > PLAZA + 0.3,
				"y = %.3f m" % deck.global_position.y)
		check("step 3: ...and the freeze is VISIBLE on it (hard rule 6)",
				state_overlays(deck) > 0, "%d overlays" % state_overlays(deck))
	await shot("c03_deck_frozen")

	# ---- 4. two girders, one along each side, welded ----------------------
	rail_l = await _spawn_and_place("prop_girder_metal_short",
			Vector3(0.0, RAIL_Y, -RAIL_Z))
	rail_r = await _spawn_and_place("prop_girder_metal_short",
			Vector3(0.0, RAIL_Y, RAIL_Z))
	check("step 4: two Short Steel Girders came out of the menu and went under it",
			rail_l != null and rail_r != null,
			"l=%s r=%s" % [rail_l != null, rail_r != null])
	if rail_l == null or rail_r == null:
		return
	if not await pick_tool("Weld"):
		check("step 4: [ and ] reach the Weld tool", false, mount.active_name())
		return
	check("step 4: [ and ] reach the Weld tool", true, "")
	var w1 := await weld_two(rail_l, deck)
	var w2 := await weld_two(rail_r, deck)
	check("step 4: 'Weld is two clicks: the girder, then the deck' — twice",
			w1 and w2, "left=%s right=%s" % [w1, w2])
	var members := weld_members(_tree, deck)
	check("step 4: the three of them are now one assembly",
			members.size() == 3, "%d members" % members.size())
	await shot("c04_rails_welded")

	# ---- 5. the Wheel tool, and the key it is on --------------------------
	if not await pick_tool("Wheel"):
		check("step 5: '[ and ]' reach the Wheel tool", false, mount.active_name())
		return
	check("step 5: '[ and ]' reach the Wheel tool", true, "")
	var wt: SandboxTool = mount.active()
	check("step 5: 'scroll until the hint says key 1' — it already does",
			int(wt.get("slot")) == 1, "slot %d" % int(wt.get("slot")))
	var hint := wt.tool_hint()
	check("step 5: and the hint really says key 1", hint.findn("key 1") >= 0, hint)
	var hud := mount.hud()
	check("step 5: ...on the screen, not only in the code",
			hud != null and hud.shown_hint().findn("key 1") >= 0,
			hud.shown_hint() if hud != null else "no hud")

	# ---- 6. the two left wheels --------------------------------------------
	var out_l := _outward_face(rail_l, deck.global_position)
	var l1 := await place_on_face(rail_l, out_l, "wheel",
			rail_l.global_position.y, -0.5, "wheel L front")
	var l2 := await place_on_face(rail_l, out_l, "wheel",
			rail_l.global_position.y, 0.5, "wheel L back")
	check("step 6: both left wheels went on", l1 and l2, "%s %s" % [l1, l2])
	var slots := _wheel_slots()
	check("step 6: 'Both left wheels are now on 1, and 2 reverses them'",
			slots.get(1, 0) == 2, "%s" % slots)

	# ---- 7. scroll twice, then the two right wheels -----------------------
	await scroll(true, 2)
	await frames(3)
	check("step 7: 'Scroll the wheel twice to move to key 3'",
			int(wt.get("slot")) == 3, "slot %d" % int(wt.get("slot")))
	var out_r := _outward_face(rail_r, deck.global_position)
	var r1 := await place_on_face(rail_r, out_r, "wheel",
			rail_r.global_position.y, -0.5, "wheel R front")
	var r2 := await place_on_face(rail_r, out_r, "wheel",
			rail_r.global_position.y, 0.5, "wheel R back")
	check("step 7: both right wheels went on", r1 and r2, "%s %s" % [r1, r2])
	slots = _wheel_slots()
	check("step 7: 'the right pair answers to 3, and 4 reverses it'",
			slots.get(3, 0) == 2, "%s" % slots)
	var bh := _bind_hud()
	check("step 7: 'The panel top-left lists all four rows'",
			bh != null and bh.rows().size() >= 4,
			"%d rows" % (bh.rows().size() if bh != null else -1))
	await shot("c07_four_wheels")

	# ---- 8. R, and it settles onto its wheels ------------------------------
	await pick_tool("Grip Beam")
	var y_before := deck.global_position.y
	if not await aim_from_ring(deck, 4.0):
		await aim_at(deck.global_position)
	await tap(KEY_R)
	await frames(6)
	var still: Array = []
	for p in weld_members(_tree, deck):
		if GripBeam.is_frozen(p):
			still.append(String(p.name))
	check("step 8: 'point at the chassis and press R' thaws the WHOLE machine",
			still.is_empty(), "still frozen: %s" % [still])
	await settle([deck], 6.0)
	var drop := y_before - deck.global_position.y
	check("step 8: 'it should settle onto its four wheels without a bounce'",
			absf(drop) < 0.10 and deck.global_basis.y.dot(Vector3.UP) > 0.985,
			"dropped %.4f m, up-axis dot %.4f"
			% [drop, deck.global_basis.y.dot(Vector3.UP)])
	await shot("c08_on_its_wheels")

	# ---- 9. drive it -------------------------------------------------------
	var p0 := deck.global_position
	await _hold_pair(KEY_1, KEY_3, 4.0)
	drove_forward = Vector2(deck.global_position.x - p0.x,
			deck.global_position.z - p0.z).length()
	check("step 9: '1 and 3 together to drive forward' — it drives",
			drove_forward > 3.0, "%.2f m in 4 s" % drove_forward)
	var p1 := deck.global_position
	await _hold_pair(KEY_2, KEY_4, 3.0)
	var back := deck.global_position - p1
	check("step 9: '2 and 4 to reverse' — and it goes back the way it came",
			back.dot((p1 - p0).normalized()) < -0.5,
			"%.2f m along the outbound heading"
			% back.dot((p1 - p0).normalized()))
	# FOUR SECONDS AND A 20 DEGREE BAR, which are `contraption_cart.gd`'s own
	# numbers for this exact manoeuvre. Not a looser bar for a hand-built cart:
	# three seconds measured 61.6 deg on one run and 18.7 on the next, and the
	# reason is in section C's own notes — this deck and these rails are set
	# down by eye and land 0.12-0.20 m from the mark, so the four wheels are not
	# quite symmetric and the pivot authority varies with which way it is
	# pointing when you start. The suite's cart is placed exactly and does not
	# vary; a player's does.
	var pivot := await _turn_rate(KEY_1, KEY_4, 4.0)
	check("step 9: 'to turn, hold 1 and 4' — and it really pivots",
			float(pivot["deg"]) > 20.0 and float(pivot["m"]) < 4.0,
			"%.1f deg in 4 s over %.2f m" % [pivot["deg"], pivot["m"]])
	# ...AND THE CLAIM THAT THE OBVIOUS THING DOES NOT WORK, which is the whole
	# reason the sentence is there. The honest measure is DEGREES PER METRE, not
	# degrees: one side on its own is a long lazy curve — it turns while
	# covering ground — and 1 + 4 is a pivot, which turns while covering almost
	# none. Comparing raw yaw compares two different manoeuvres.
	note("    1+4: %.1f deg, %.2f m, peak spin %.2f rad/s"
			% [pivot["deg"], pivot["m"], pivot["spin"]])
	var lazy := await _turn_rate(KEY_1, KEY_1, 4.0)
	note("    1 alone: %.1f deg, %.2f m, peak spin %.2f rad/s"
			% [lazy["deg"], lazy["m"], lazy["spin"]])
	var a := float(pivot["deg"]) / maxf(float(pivot["m"]), 0.05)
	var b := float(lazy["deg"]) / maxf(float(lazy["m"]), 0.05)
	check("step 9: '...one key on its own will not turn it' — it is a lazy curve",
			a > b * 2.0,
			"1+4: %.1f deg over %.2f m (%.0f deg/m); 1 alone: %.1f deg over %.2f m (%.0f deg/m)"
			% [pivot["deg"], pivot["m"], a, lazy["deg"], lazy["m"], b])
	await shot("c09_driving")

	# ---- 10. and the ramp is there to aim at -------------------------------
	var yard: Yard = world.get_node_or_null("Yard")
	var ramp := yard.launch_ramp_base().origin if yard != null else Vector3.ZERO
	check("step 10: 'aim it at the launch ramp' — there is one",
			yard != null and ramp.length() > 1.0, "%s" % ramp)


# =====================================================================
#  C2. "hold Ctrl to light up the cart's own axes"
# =====================================================================
## The manual gained a sentence, so the sentence gets executed like all the
## others. Step 9 has just DRIVEN this cart, which is the whole point: it is
## parked at whatever heading it stopped at, and until Ctrl+E existed there was
## no way to put a part on it square. The bar is the cart's own frame, not the
## world's, and the world offset is reported beside it so the two cannot be
## confused for one another.
func c2_square_a_part_to_the_cart() -> void:
	note("--- C2. Ctrl over the cart, then Ctrl+E ------------------------------")
	if deck == null or not is_instance_valid(deck):
		return
	await pick_tool("Grip Beam")
	await settle([deck], 6.0)
	# THE PRECONDITION IS ESTABLISHED BY PLAYING, NOT BY HOPING.
	#
	# This whole section is about squaring a part to a machine that is NOT
	# square with the world, so the cart has to actually be off the world's grid
	# before it means anything — and how far step 9's drive happens to leave it
	# there is luck. It measured 4.25 deg on one run against this section's own
	# 4 deg bar, and **1.10 deg** on the run after the wheel-exclusion fix
	# landed, because a cart whose tyres are no longer grinding on its own deck
	# tracks straighter and drifts less. Rather than lower the bar, the cart is
	# nudged round with `1 + 4` — the manual's OWN pivot gesture, one of the six
	# HelpScreen teaches — until it is clear of the grid. Nothing about the
	# assertion below changes; only its setup stops being a coin toss.
	for i in 8:
		if GripBeam.out_of_square(deck.global_basis.orthonormalized()) > 8.0:
			break
		await _hold_pair(KEY_1, KEY_4, 0.35)
		await settle([deck], 4.0)
	var ref := deck.global_basis.orthonormalized()
	var off_world := GripBeam.out_of_square(ref)
	note("    after step 9 and a 1+4 nudge the cart is parked %.2f deg off the"
			% off_world)
	note("    world's own 45 deg grid")

	# One more girder out of the menu, clear of the machine.
	var at := deck.global_position + Vector3(3.6, 0.0, 3.6)
	at.y = PLAZA
	var before := _tree.get_nodes_in_group("prop").size()
	await teleport(Vector3(at.x + 4.0, PLAZA + 0.05, at.z), Vector3(-1.0, 0.0, 0.0))
	await aim_at(Vector3(at.x, PLAZA, at.z))
	if not await menu_spawn("props", "prop_girder_metal_short"):
		check("C2: a girder off the menu to square to the cart", false, "")
		return
	await close_menu()
	await frames(6)
	var props := _tree.get_nodes_in_group("prop")
	if not check("C2: a girder off the menu to square to the cart",
			props.size() == before + 1, "%d -> %d" % [before, props.size()]):
		return
	var g := props[props.size() - 1] as RigidBody3D
	await settle([g], 5.0)

	await pick_tool("Grip Beam")
	if not await aim_from_ring(g, 3.4):
		check("C2: the beam can reach the girder", false, "")
		return
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	if not check("C2: the girder is in the beam", beam.held_body() == g, ""):
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		return

	# Carry it up to the DECK and point at the deck, not at the air over it —
	# the reference ray has to land on the thing you are squaring to. The wheel
	# sets how far short of it the girder rides.
	var point := deck.global_position + Vector3.UP * 0.04
	player.velocity = Vector3.ZERO
	player.global_position = point + Vector3(4.3, 0.0, 1.6)
	player.global_position.y = PLAZA + 0.05
	await frames(2)
	for i in 16:
		player.look_at_point(point)
		await frames(5)
		if beam.held_body() != g:
			break
		var want_d := clampf(player.aim_origin().distance_to(point) - 1.7,
				GripBeam.MIN_DIST, GripBeam.MAX_DIST)
		if absf(beam.hold_distance() - want_d) > 0.28:
			await scroll(want_d > beam.hold_distance(), 1)
		else:
			break
	for i in 6:
		player.look_at_point(point)
		await frames(6)
	await wait(0.6)

	# --- hold Ctrl: the manual's three promises, one check each -------------
	await key(KEY_CTRL, true)
	await frames(8)
	var offered := beam.align_reference()
	check("'hold Ctrl' — the game offers the cart as what you would square to",
			offered != null and (offered == deck
					or GripBeam.weld_root_of(offered) == deck),
			"reference = %s" % [offered])
	check("...and draws the cross on its own axes (hard rule 6)",
			beam.axis_cross_visible() == 3,
			"%d arms" % beam.axis_cross_visible())
	var hud := mount.hud()
	check("...and the line bottom left says so, on the screen",
			hud != null and hud.shown_hint().findn("Ctrl+E") >= 0,
			hud.shown_hint() if hud != null else "no hud")
	await shot("c10_ctrl_over_the_cart")

	# --- Ctrl+E -------------------------------------------------------------
	await key(KEY_E, true)
	await frames(16)
	await key(KEY_E, false)
	await key(KEY_CTRL, false)
	await wait(1.6)
	var off := GripBeam.out_of_square(g.global_basis, ref)
	note("    Ctrl+E left the girder %.4f deg out of square with the cart," % off)
	note("    and %.2f deg from the WORLD's grid, which is where Shift+E would"
			% GripBeam.out_of_square(g.global_basis))
	note("    have put it")
	check("'Ctrl+E to square the girder to them' — and it is square to the CART",
			off <= 1.5, "%.4f deg out of square" % off)
	check("...on a cart that is demonstrably NOT square with the world",
			off_world > 4.0, "%.2f deg off the world grid" % off_world)
	await shot("c11_girder_squared_to_the_cart")

	# Put it down and take it back off with Z, so the machine section D
	# measures is the machine section C built.
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(8)
	await tap(KEY_Z)
	await frames(12)
	check("...and one Z takes the extra girder back off again",
			_tree.get_nodes_in_group("prop").size() == before,
			"%d props, expected %d"
			% [_tree.get_nodes_in_group("prop").size(), before])
	await settle([deck], 6.0)


# =====================================================================
#  D. "Then what"
# =====================================================================
func d_then_what() -> void:
	note("--- D. the paragraph under the ten steps -----------------------------")
	if deck == null or not is_instance_valid(deck):
		return
	await settle([deck], 6.0)

	# "Weld a girder across the front..." — and it is also the only face on this
	# machine big enough to bolt a jet to, because the deck's own back edge is
	# 65 mm of steel plate.
	var fwd := deck.global_basis.x
	fwd.y = 0.0
	fwd = fwd.normalized()
	var cross_at := deck.global_position - fwd * 0.85 + Vector3.UP * 0.14
	await pick_tool("Grip Beam")
	var held := await _grab_and_freeze_assembly()
	check("you can freeze the finished cart to work on it", held,
			"frozen = %s" % GripBeam.is_frozen(deck))
	var across := fwd.cross(Vector3.UP).normalized()
	var cross := await _spawn_and_place("prop_girder_metal_short", cross_at,
			across)
	if cross == null:
		check("'weld a girder across the front' — it went on", false, "no girder")
		return
	if not await pick_tool("Weld"):
		return
	var welded := await weld_two(cross, deck)
	check("'weld a girder across the front' — two clicks, and it is on",
			welded, "%d welds" % constraints_of("weld"))
	var lay := cross.global_basis.x
	lay.y = 0.0
	check("...and E-rotate really did lay it ACROSS the cart",
			absf(lay.normalized().dot(fwd)) < 0.20,
			"%.2f of the cart's own forward axis" % absf(lay.normalized().dot(fwd)))
	# SHIFT+E SNAPS TO THE WORLD'S 45 DEGREE GRID, NOT TO THE MACHINE YOU ARE
	# BUILDING ON, and that is worth stating as a measurement rather than as a
	# complaint. This cart has been driven, so it is pointing wherever it is
	# pointing; asking Shift+E to square a girder to IT rounded the girder
	# 19.2 degrees AWAY from square on the run that found this. E-rotate on its
	# own gets there; the snap is only a help while you are still aligned with
	# the world. The manual's gesture note says "snap it the instant it leaves
	# the ground, while it is still square" — this is the other half of the same
	# fact, and the reason a builder needs both.
	check("free E-rotate can lay a part along an arbitrary heading",
			_last_free_err < 6.0, "%.1f deg off" % _last_free_err)

	# "Bolt a Thruster to the back on key 5."
	if not await pick_tool("Thruster"):
		check("'bolt a Thruster on key 5': the tool is on the belt", false,
				mount.active_name())
		return
	var tt: SandboxTool = mount.active()
	for i in 12:
		if int(tt.get("slot")) == 5:
			break
		await scroll(true, 1)
	check("'on key 5': the wheel reaches key 5", int(tt.get("slot")) == 5,
			"slot %d" % int(tt.get("slot")))
	var jy := cross.global_position.y
	var lit := await place_on_face(cross, -fwd, "thruster", jy, 0.0, "thruster")
	if not lit:
		lit = await place_on_face(cross, fwd, "thruster", jy, 0.0,
				"thruster (other face)")
	check("'bolt a Thruster to the back' — it bolted on", lit,
			"%d thrusters" % links_of("thruster").size())

	# Let the whole machine go again.
	await pick_tool("Grip Beam")
	if not await aim_from_ring(deck, 4.4):
		await aim_at(deck.global_position)
	await tap(KEY_R)
	await frames(8)
	await settle([deck], 6.0)
	var frozen: Array = []
	for p in weld_members(_tree, deck):
		if GripBeam.is_frozen(p):
			frozen.append(String(p.name))
	check("R lets the enlarged machine go, every member of it",
			frozen.is_empty(), "still frozen: %s" % [frozen])
	await shot("d01_with_a_jet")

	# "...and hold it down the straight." THE MANUAL HAD THIS WRONG AND SO DID
	# THE TOOL, AND THE FIX WAS THE TOOL.
	#
	# A Thruster was 450 N by default. Four wheels at their own default idle
	# brake (`WheelLink.IDLE_BRAKE` 0.22 of 180 N*m, four times, through a
	# 0.30 m tyre) is 528 N in the other direction, so the jet got the cart
	# moving, the brake woke up, and it stopped: **0.27 m in 2.5 s** on a cart
	# that does 16.8 m in 4 s on its wheels. The manual's answer was to tell you
	# to wind the power up before placing it, which is a manual apologising for
	# a default. The defaults wave set `POWER_DEFAULT` to 1200 N — 2.27x the
	# brake it has to beat, and 1.50x the weight of the crate a jet gets bolted
	# to (`tests/scenarios/tool_defaults.gd` holds both RATIOS) — so the
	# sentence now says the jet simply works, and this is where that is proved.
	await settle([deck], 6.0)
	_cart_state("before the default-jet run")
	await _breakaway_probe()
	_cart_state("after the breakaway probe")
	var p_jet := deck.global_position
	await _hold_pair(KEY_5, KEY_5, 2.5)
	_cart_state("after the default-jet run")
	var stock := deck.global_position.distance_to(p_jet)
	note("    a DEFAULT %.0f N jet moved the cart %.2f m in 2.5 s"
			% [ThrusterLink.POWER_DEFAULT, stock])
	check("at its default power one jet OUT-PULLS four wheels' idle brake",
			stock > 1.5, "%.2f m on the jet alone" % stock)

	# Take it off again with Z, wind the power up, and put it back.
	var undone := 0
	for i in 4:
		if links_of("thruster").is_empty():
			break
		await tap(KEY_Z)
		await frames(10)
		undone += 1
	check("Z takes the jet back off", links_of("thruster").is_empty(),
			"%d thrusters after %d undos" % [links_of("thruster").size(), undone])
	await pick_tool("Thruster")
	tt = mount.active()
	for i in 12:
		if int(tt.get("slot")) == 5:
			break
		await scroll(true, 1)
	var want_n := ThrusterLink.POWER_MAX
	for i in 60:
		if float(tt.get("power")) >= want_n:
			break
		await tap(KEY_EQUAL)
		await frames(2)
	check("'=' winds the Thruster's power up before you place it",
			float(tt.get("power")) >= want_n,
			"%.0f N" % float(tt.get("power")))
	await pick_tool("Grip Beam")
	if not await _grab_and_freeze_assembly():
		note("    could not re-freeze the cart to re-fit the jet")
	await pick_tool("Thruster")
	var lit2 := await place_on_face(cross, -fwd, "thruster", jy, 0.0, "jet 2")
	if not lit2:
		lit2 = await place_on_face(cross, fwd, "thruster", jy, 0.0, "jet 2 (other face)")
	check("the stronger jet bolted on", lit2,
			"%d thrusters" % links_of("thruster").size())
	await pick_tool("Grip Beam")
	if not await aim_from_ring(deck, 4.4):
		await aim_at(deck.global_position)
	await tap(KEY_R)
	await frames(8)
	await settle([deck], 8.0)
	p_jet = deck.global_position
	await _hold_pair(KEY_5, KEY_5, 2.5)
	var strong := deck.global_position.distance_to(p_jet)
	note("    a %.0f N jet moved the same cart %.2f m in 2.5 s"
			% [float(tt.get("power")), strong])
	check("'hold it down the straight' — wound up, key 5 really drives it",
			strong > 2.0, "%.2f m on the jet alone" % strong)
	# ...AND `=` HAS TO STILL BE WORTH PRESSING. Now that the default already
	# drives the cart, the claim the manual makes about the key is the DELTA,
	# not the absolute — so the wound-up jet has to beat the stock one on the
	# same machine over the same 2.5 s.
	check("'= winds it up further' — and further is measurably further",
			strong > stock * 1.25,
			"%.2f m at %.0f N against %.2f m at %.0f N"
			% [strong, float(tt.get("power")), stock, ThrusterLink.POWER_DEFAULT])

	# "Save it, clear the yard, and load it back — it drives exactly as far as
	# it did before."  Both runs are measured from a SETTLED machine on the same
	# key pair, or the comparison is between two different manoeuvres.
	await settle([deck], 8.0)
	_cart_state("before the wheel run that the save is compared against")
	var run_a := await _straight_run(deck, 4.0)
	_cart_state("after that wheel run")
	note("    before the save: %.2f m in 4 s" % run_a)
	await settle([deck], 8.0)
	Sandbox.save_slot("manual_cart")
	await frames(6)
	check("'save it' — the slot is on disk", Sandbox.slot_exists("manual_cart"))
	await do_cleanup()
	check("'clear the yard' — X X emptied it",
			_tree.get_nodes_in_group("prop").is_empty(),
			"%d props left" % _tree.get_nodes_in_group("prop").size())
	Sandbox.load_slot("manual_cart")
	await frames(30)
	var loaded_deck := _find_prop("prop_chassis_plate_metal")
	if not check("'load it back' — the deck came back", loaded_deck != null):
		return
	check("...with its four wheels", links_of("wheel").size() == 4,
			"%d wheels" % links_of("wheel").size())
	check("...and its thruster", links_of("thruster").size() >= 1,
			"%d thrusters" % links_of("thruster").size())
	await settle([loaded_deck], 8.0)
	var run_b := await _straight_run(loaded_deck, 4.0)
	var ratio := run_b / maxf(run_a, 0.001)
	check("'it drives exactly as far as it did before'",
			run_a <= 0.0 or (ratio > 0.85 and ratio < 1.20),
			"%.2f m after load vs %.2f m before (%.1f%%)"
			% [run_b, run_a, ratio * 100.0])
	await shot("d02_loaded_and_driving")


## HOW MUCH THRUST THIS PARKED MACHINE ACTUALLY NEEDS TO BREAK AWAY. The jet is
## held on and its power walked UP until the cart moves, so the answer is a
## newton figure and not "the default did not work".
func _breakaway_probe() -> void:
	var links := links_of("thruster")
	if links.is_empty():
		note("    breakaway probe: no thruster")
		return
	var tl := links[0] as ThrusterLink
	var was: float = float(tl.get("power"))
	var start := deck.global_position
	var broke := 0.0
	await key(KEY_5, true)
	var n := 400.0
	while n <= 3000.0:
		tl.set("power", n)
		var t := 0.0
		while t < 0.6:
			await _tree.physics_frame
			t += 1.0 / 60.0
		if deck.global_position.distance_to(start) > 0.10:
			broke = n
			break
		n += 200.0
	await key(KEY_5, false)
	await frames(10)
	note("    BREAKAWAY: this parked cart first moved at %.0f N (default is %.0f N)"
			% [broke, ThrusterLink.POWER_DEFAULT])
	tl.set("power", was)
	# put it back where it started so the measured run after this is unaffected
	deck.linear_velocity = Vector3.ZERO
	deck.angular_velocity = Vector3.ZERO
	await settle([deck], 6.0)


## WHAT STATE THE MACHINE IS ACTUALLY IN. Every "the cart did not move" in this
## file has turned out to be a different fault, so the machine says where it is,
## which way up it is, what it is standing on and what its wheels are doing,
## before and after every run that is asserted on.
func _cart_state(tag: String) -> void:
	if not is_instance_valid(deck):
		note("    [%s] no deck" % tag)
		return
	var p := deck.global_position
	var up := deck.global_basis.y.dot(Vector3.UP)
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0.0, 8.0, 0.0),
			p - Vector3(0.0, 8.0, 0.0))
	q.exclude = [player.get_rid(), deck.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	var under := "nothing"
	if not hit.is_empty():
		under = "%s at y=%.3f" % [(hit["collider"] as Node).name,
				float((hit["position"] as Vector3).y)]
	var spins := PackedStringArray()
	for l in links_of("wheel"):
		spins.append("%.2f" % float(l.call("spin")))
	note("    [%s] deck at %.2f,%.3f,%.2f  up %.3f  |v| %.3f  frozen=%s"
			% [tag, p.x, p.y, p.z, up, deck.linear_velocity.length(),
			GripBeam.is_frozen(deck)])
	note("        standing on %s; %d wheels spinning %s; %d welds, %d thrusters"
			% [under, links_of("wheel").size(), ", ".join(spins),
			constraints_of("weld"), links_of("thruster").size()])
	# WHICH WAY THE JET IS ACTUALLY POINTING. `place_on_face()` reports that A
	# thruster went on, not that it went on the face that was asked for, and a
	# jet on the girder's TOP face pushes a cart into the ground instead of
	# along it.
	var fw := deck.global_basis.x
	fw.y = 0.0
	fw = fw.normalized()
	for l in links_of("thruster"):
		var tl := l as ThrusterLink
		var push := -(tl.body_a as Node3D).global_basis.x.normalized()
		note("        jet %.0f N pushes %.2f along the cart, %.2f vertically"
				% [float(tl.get("power")), push.dot(fw), push.dot(Vector3.UP)])
	note("        deck sleeping=%s  can_sleep=%s"
			% [deck.sleeping, deck.can_sleep])
	for l in links_of("wheel"):
		var wl := l as WheelLink
		var w := wl.body_a as RigidBody3D
		var gq := PhysicsRayQueryParameters3D.create(
				w.global_position, w.global_position - Vector3(0.0, 2.0, 0.0))
		gq.exclude = [player.get_rid(), w.get_rid()]
		var gh := player.get_world_3d().direct_space_state.intersect_ray(gq)
		var clear := 99.0
		if not gh.is_empty():
			clear = w.global_position.y - float((gh["position"] as Vector3).y) \
					- float(wl.get("radius"))
		var ax: Vector3 = wl.world_axle()
		note("        wheel %-22s y=%.3f gap %.4f  axle . fwd = %.3f, . up = %.3f"
				% [w.name, w.global_position.y, clear, ax.dot(fw), ax.dot(Vector3.UP)])


## One 1+3 run, in metres of ground covered.
func _straight_run(body: RigidBody3D, secs: float) -> float:
	var p0 := body.global_position
	await _hold_pair(KEY_1, KEY_3, secs)
	return Vector2(body.global_position.x - p0.x,
			body.global_position.z - p0.z).length()


## Grab the machine and right-click: the whole welded assembly goes rigid.
func _grab_and_freeze_assembly() -> bool:
	if not await aim_from_ring(deck, 4.4):
		return false
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(6)
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await frames(2)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(8)
	return GripBeam.is_frozen(deck)


# =====================================================================
#  E. nothing left behind
# =====================================================================
func e_census() -> void:
	note("--- E. census --------------------------------------------------------")
	await do_cleanup()
	await frames(20)
	var end := census()
	note("census at the end: %s" % census_text(end))
	var d := census_delta(start_census, end,
			["props", "constraints", "entities", "joints", "loops",
					"orphan_loops", "zaps"])
	var bad := PackedStringArray()
	for k in d:
		if int(d[k]) > 0:
			bad.append("%s +%d" % [k, int(d[k])])
	check("a whole session leaked nothing", bad.is_empty(), " ".join(bad))


# =====================================================================
#  helpers
# =====================================================================
func teleport(at: Vector3, look_dir: Vector3) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = at
	await frames(2)
	player.look_at_point(at + look_dir * 4.0)
	await frames(3)


## Worst height difference over a square, cast onto whatever is under it.
func _ground_is_flat(centre: Vector3, half: float) -> float:
	var space := player.get_world_3d().direct_space_state
	var lo := 1e9
	var hi := -1e9
	for i in 5:
		for j in 5:
			var x := centre.x + (float(i) / 2.0 - 1.0) * half
			var z := centre.z + (float(j) / 2.0 - 1.0) * half
			var q := PhysicsRayQueryParameters3D.create(
					Vector3(x, centre.y + 8.0, z), Vector3(x, centre.y - 8.0, z))
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				continue
			var y: float = (hit["position"] as Vector3).y
			lo = minf(lo, y)
			hi = maxf(hi, y)
	return 0.0 if hi < lo else hi - lo


## Pick a prop up, carry it to a point, and RIGHT-CLICK to freeze it there —
## step 3's gesture, and (see section B) the one step 4 needs as well.
func _carry_and_freeze(prop: RigidBody3D, to: Vector3,
		level_it: bool = true, lay_along: Vector3 = Vector3.ZERO) -> bool:
	if not await aim_from_ring(prop, 3.4):
		return false
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	if beam.held_body() != prop:
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await frames(2)
		return false
	if lay_along != Vector3.ZERO:
		await _yaw_held_to(prop, lay_along, false)
	elif level_it:
		await key(KEY_SHIFT, true)
		await key(KEY_E, true)
		await frames(8)
		await key(KEY_E, false)
		await key(KEY_SHIFT, false)
		await frames(6)
	await _stand_off(to, STANDOFF)
	var miss := await _home_in(prop, to)
	note("    homed in to %.3f m of the mark" % miss)
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await frames(2)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await frames(2)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(6)
	note("    set down %.3f m from the mark, frozen=%s"
			% [prop.global_position.distance_to(to), GripBeam.is_frozen(prop)])
	return GripBeam.is_frozen(prop)


## THE CLOSED LOOP, DAMPED AND FENCED.
##
## `FreeplayScenario._converge_carry()` feeds the whole miss back into the look
## target every iteration (`look_at += err`). At the 0.30 m tolerance it was
## tuned for that converges; asked for 0.06 m it RUNS AWAY, because the beam is
## a lagging spring and a full-gain integrator around a lagging plant winds up.
## Measured on the first run of this scenario: the deck was frozen **9.35 m**
## from the mark and the cart was then built with its own chassis nine metres
## away from its wheels. So this one takes 60% of the miss per pass and refuses
## to look anywhere further than 2.5 m from the mark, which cannot wind up.
func _home_in(prop: RigidBody3D, to: Vector3, tol: float = 0.05,
		iterations: int = 34) -> float:
	var look := to
	var hits := 0
	for i in iterations:
		player.look_at_point(look)
		await frames(8)
		if not is_instance_valid(prop) or beam.held_body() != prop:
			return 1e9
		var err := to - prop.global_position
		if err.length() <= tol:
			hits += 1
			if hits >= 2:
				break
			continue
		hits = 0
		var radial := _flat(player.global_position, to) \
				- _flat(player.global_position, prop.global_position)
		if absf(radial) > 0.25:
			await scroll(radial > 0.0, 1)
		else:
			look += err * 0.6
			var off := look - to
			if off.length() > 2.5:
				look = to + off.normalized() * 2.5
	# STAND STILL AND LET IT SETTLE BEFORE YOU PIN IT. The beam is a damped
	# spring; the loop above stops the moment it reads a good frame, and the
	# prop is still moving on that frame. Holding the aim for a third of a
	# second is what a hand does anyway, and it took the measured miss from
	# 0.13-0.20 m down to the numbers this scenario now asserts.
	for i in 24:
		player.look_at_point(look)
		await _tree.process_frame
	if not is_instance_valid(prop):
		return 1e9
	return prop.global_position.distance_to(to)


## TURN A HELD PROP TO LIE ALONG A DIRECTION — hold E and move the mouse, then
## Shift+E to land on an exact multiple of 45 degrees. Both are the real
## gestures on the real event path (`GripBeam.ROT_SENS` is 0.0060 rad per pixel
## of mouse travel, so a right angle is 262 px), and it is the manoeuvre the
## manual's "weld a girder ACROSS the front" needs: a 2 m girder spawns lying
## the way the ghost lays it, and nothing else in the game turns it.
func _yaw_held_to(prop: RigidBody3D, want: Vector3, snap: bool = false) -> void:
	var w := want
	w.y = 0.0
	if w.length() < 0.05:
		return
	w = w.normalized()
	for pass_i in 4:
		var cur := prop.global_basis.x
		cur.y = 0.0
		if cur.length() < 0.05:
			break
		cur = cur.normalized()
		var ang := cur.signed_angle_to(w, Vector3.UP)
		# A girder is the same girder end for end, so a 170 degree correction is
		# really a 10 degree one.
		if absf(ang) > PI * 0.5:
			ang -= signf(ang) * PI
		if absf(ang) < deg_to_rad(2.5):
			break
		await key(KEY_E, true)
		await look(Vector2(-ang / GripBeam.ROT_SENS, 0.0), 14)
		await key(KEY_E, false)
		await frames(12)
	var free_err := _yaw_err(prop, w)
	if snap:
		await key(KEY_SHIFT, true)
		await key(KEY_E, true)
		await frames(8)
		await key(KEY_E, false)
		await key(KEY_SHIFT, false)
		await frames(8)
	note("    E-rotate landed %.1f deg off the direction asked for%s"
			% [free_err, (", %.1f deg after Shift+E" % _yaw_err(prop, w))
					if snap else ""])
	_last_free_err = free_err
	_last_snap_err = _yaw_err(prop, w)


var _last_free_err := 0.0
var _last_snap_err := 0.0


static func _yaw_err(prop: RigidBody3D, w: Vector3) -> float:
	var got := prop.global_basis.x
	got.y = 0.0
	if got.length() < 0.05:
		return 90.0
	var a := rad_to_deg(absf(got.normalized().signed_angle_to(w, Vector3.UP)))
	return minf(a, absf(180.0 - a))


## Off the Q menu, then carried into place and frozen — the whole of step 4's
## missing half, done the way step 3 teaches it.
func _spawn_and_place(id: String, at: Vector3,
		lay_along: Vector3 = Vector3.ZERO) -> RigidBody3D:
	var before := _tree.get_nodes_in_group("prop").size()
	await teleport(Vector3(at.x + 5.0, PLAZA + 0.05, at.z), Vector3(-1.0, 0.0, 0.0))
	await aim_at(Vector3(at.x + 1.5, PLAZA, at.z))
	if not await menu_spawn("props", id):
		return null
	await close_menu()
	await frames(6)
	var props := _tree.get_nodes_in_group("prop")
	if props.size() != before + 1:
		return null
	var b := props[props.size() - 1] as RigidBody3D
	await settle([b], 5.0)
	await pick_tool("Grip Beam")
	if not await _carry_and_freeze(b, at, true, lay_along):
		note("    could not freeze %s at %s" % [id, at])
	return b


## The rail's OWN outward face, not a world axis. `place_on_face()` takes a
## world direction and `converge_aim()` rejects a hit whose normal is more than
## ~23 degrees off it, so a rail that came to rest a few degrees out of square —
## which is what setting one down by hand gives you — makes every wheel
## placement miss on a face that is plainly there. This picks whichever of the
## rail's own axes points away from the machine's centreline.
static func _outward_face(rail: RigidBody3D, centre: Vector3) -> Vector3:
	var want := rail.global_position - centre
	want.y = 0.0
	if want.length() < 0.05:
		want = Vector3.BACK
	want = want.normalized()
	var b := rail.global_basis
	var best := want
	var score := -2.0
	for ax in [b.x, -b.x, b.y, -b.y, b.z, -b.z]:
		var d: float = (ax as Vector3).normalized().dot(want)
		if d > score:
			score = d
			best = (ax as Vector3).normalized()
	return best


func _wheel_slots() -> Dictionary:
	var out := {}
	for w in links_of("wheel"):
		var s := int(w.get("slot"))
		out[s] = int(out.get(s, 0)) + 1
	return out


func _bind_hud() -> BindHud:
	var b := bus()
	return b.hud() if b != null else null


func _find_prop(id: String) -> RigidBody3D:
	for p in _tree.get_nodes_in_group("prop"):
		if SandboxProp.prop_id(p) == id:
			return p as RigidBody3D
	return null


## Hold a key pair and report how far the machine turned and how far it moved,
## which is the pair of numbers step 9's two claims are really about.
func _turn_rate(a: Key, b: Key, secs: float) -> Dictionary:
	# YAW HAS TO BE ACCUMULATED FRAME BY FRAME. Measured end to end, a machine
	# that has gone all the way round reads as one degree — which is exactly
	# what the first run of this scenario reported for a cart that had plainly
	# spun (1.0 deg of yaw over 10.95 m of travel). `contraption_cart.gd`'s
	# `drive_for()` has carried the same note since it was written.
	await settle([deck], 6.0)
	var p0 := deck.global_position
	var yaw_total := 0.0
	var yaw_prev := deck.global_basis.get_euler().y
	var spin := 0.0
	await key(a, true)
	if b != a:
		await key(b, true)
	for i in int(secs * 60.0):
		await _tree.physics_frame
		var now := deck.global_basis.get_euler().y
		yaw_total += wrapf(now - yaw_prev, -PI, PI)
		yaw_prev = now
		spin = maxf(spin, deck.angular_velocity.length())
	await key(a, false)
	if b != a:
		await key(b, false)
	await frames(4)
	return {
		"deg": rad_to_deg(absf(yaw_total)),
		"m": Vector2(deck.global_position.x - p0.x,
				deck.global_position.z - p0.z).length(),
		"spin": spin,
	}


func _hold_pair(a: Key, b: Key, secs: float) -> void:
	await key(a, true)
	if b != a:
		await key(b, true)
	await wait(secs)
	await key(a, false)
	if b != a:
		await key(b, false)
	await frames(6)
