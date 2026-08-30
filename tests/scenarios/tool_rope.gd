extends ToolScenario
## THE ROPE: it must SAG, and it must actually constrain at full extension.
##
## Two independent things, tested separately because they are separate claims:
##
##   A. THE PICTURE. Two anchors two metres apart with 1.5 m of slack: the drawn
##      cable's midpoint must hang below the straight line between the ends, and
##      the ARC LENGTH of the drawn curve must equal the rope's own length. That
##      second one is what separates a real catenary from a straight line with a
##      dip in it - a sine or a parabola through the same three points has the
##      wrong arc length, and a rope whose picture is shorter than its physics is
##      a rope you cannot judge by eye.
##
##   B. THE PHYSICS. A crate dropped beside a frozen anchor must swing, come up
##      hard against the rope, and HANG there - never stretching past the rope's
##      length by more than a couple of centimetres, and never reaching the
##      ground it would have hit had the rope done nothing.
##
## Then the Grip Beam tries to pull it apart, which is what a player does next.

const SLACK := 1.5


func run() -> void:
	await boot()
	await _t1_sag()
	await _t2_taut()
	await _t3_beam_cannot_stretch_it()
	await _t4_cleanup()
	await _t5_the_floor_is_an_endpoint()
	await _t6_hanging_from_the_world()
	await _t7_the_anchor_holds()
	await _t8_undo_cleanup_and_removal()
	note("tool_rope complete")


func _rope() -> RopeLink:
	for c in ToolConstraint.all(_tree):
		if c is RopeLink:
			return c
	return null


## Drive the tool's slack setting with the real - / = bindings.
func _set_slack(want: float) -> void:
	var t := mount.active()
	for i in 60:
		var v := float(t.settings()[0]["value"])
		if absf(v - want) < 0.01:
			return
		await tap(KEY_EQUAL if v < want else KEY_MINUS)
	return


# =====================================================================
#  A. the sag
# =====================================================================
func _t1_sag() -> void:
	note("--- 1. a slack rope between two anchors -----------------------------")
	var y := Yard.PLAZA_Y + 3.2
	var a := await place_frozen("prop_crate_wood", Vector3(-1.0, y, 0.0))
	var b := await place_frozen("prop_crate_wood", Vector3(1.0, y, 0.0))
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 5.5), Vector3(0.0, y, 0.0))
	await pick_tool("Rope")
	await _set_slack(SLACK)
	check("slack is set to %.2f m" % SLACK,
			absf(float(mount.active().settings()[0]["value"]) - SLACK) < 0.01,
			"%.2f" % float(mount.active().settings()[0]["value"]))
	var c1 := await click_point(a.global_position)
	check("the first click landed on the left anchor", c1 == a,
			"landed on %s" % (c1.name if c1 else "<nothing>"))
	var c2 := await click_point(b.global_position)
	check("the second click landed on the right anchor", c2 == b,
			"landed on %s" % (c2.name if c2 else "<nothing>"))
	await frames(6)
	var r := _rope()
	check("a rope exists", r != null)
	if r == null:
		await clear_props()
		return

	var pa := r.point_a()
	var pb := r.point_b()
	var chord := pa.distance_to(pb)
	note("    ends %.3f m apart, rope length %.3f m (chord + %.2f slack)"
			% [chord, r.length, SLACK])
	check("the rope is longer than the gap it spans", r.length > chord + SLACK * 0.9,
			"length %.3f vs chord %.3f" % [r.length, chord])

	var mid_line := (pa + pb) * 0.5
	var mid_rope := r.point_on_rope(0.5)
	var sag := mid_line.y - mid_rope.y
	note("    the cable's midpoint hangs %.4f m BELOW the straight line" % sag)
	check("the rope sags (its midpoint is below the chord)", sag > 0.25,
			"%.4f m of sag" % sag)

	# Arc length of the drawn curve vs the rope's own length.
	var arc := 0.0
	var prev := r.point_on_rope(0.0)
	for i in range(1, 201):
		var p := r.point_on_rope(float(i) / 200.0)
		arc += prev.distance_to(p)
		prev = p
	var err := absf(arc - r.length) / r.length
	note("    drawn arc length %.4f m against a %.4f m rope (%.2f%% error)"
			% [arc, r.length, err * 100.0])
	check("the drawn curve is a REAL catenary - its arc length is the rope's length",
			err < 0.02, "%.3f%% error" % (err * 100.0))
	check("...and the rope is slack, not taut", not r.is_taut())
	await shot("rope_sagging")
	await clear_props()


# =====================================================================
#  B. it goes taut and holds
# =====================================================================
func _t2_taut() -> void:
	note("--- 2. a crate dropped on the end of it -----------------------------")
	var y := Yard.PLAZA_Y + 5.0
	var anchor := await place_frozen("prop_crate_wood", Vector3(-0.8, y, 0.0))
	var hang := Props.spawn("prop_crate_wood", Transform3D(Basis.IDENTITY,
			Vector3(0.9, y, 0.0)))
	await frames(2)
	hang.freeze = true                      # hold it still while we tie the rope
	await frames(2)
	await stand(Vector3(0.0, Yard.PLAZA_Y + 0.05, 6.0), Vector3(0.0, y, 0.0))
	await pick_tool("Rope")
	await _set_slack(SLACK)
	await click_point(anchor.global_position)
	await click_point(hang.global_position)
	await frames(4)
	var r := _rope()
	check("a rope ties the two crates", r != null)
	if r == null:
		return
	var length := r.length
	note("    rope length %.3f m; letting go of the hanging crate" % length)

	hang.freeze = false
	hang.sleeping = false
	var worst := 0.0
	var lowest := 1e9
	var t := 0.0
	while t < 4.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		worst = maxf(worst, r.span())
		lowest = minf(lowest, hang.global_position.y)
	var over := worst - length
	note("    worst extension %.4f m (%.4f m past the rope's length)" % [worst, over])
	note("    lowest the crate got: y=%.3f (plaza top y=%.3f)" % [lowest, Yard.PLAZA_Y])
	check("the rope goes taut and CONSTRAINS at full extension", over < 0.06,
			"stretched %.4f m past its length" % over)
	check("...it really took the load (it went taut)", r.is_taut() or worst > length - 0.02,
			"span %.3f vs length %.3f" % [r.span(), length])
	check("...and it caught the crate before the ground",
			lowest > Yard.PLAZA_Y + 0.4,
			"lowest y=%.3f" % lowest)
	check("...and the crate is hanging, not resting", hang.global_position.y
			> Yard.PLAZA_Y + 0.4, "y=%.3f" % hang.global_position.y)
	await shot("rope_taut_and_hanging")


# =====================================================================
#  C. the Grip Beam tries to pull it off the rope
# =====================================================================
func _t3_beam_cannot_stretch_it() -> void:
	note("--- 3. pulling on the rope with the Grip Beam -----------------------")
	var r := _rope()
	if r == null:
		check("a rope survived to be pulled on", false)
		return
	var hang := r.body_b as RigidBody3D
	await pick_tool("Grip Beam")
	await stand(Vector3(6.0, Yard.PLAZA_Y + 0.05, 4.0), hang.global_position)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	check("grabbed the crate on the end of the rope", beam.held_body() == hang,
			"held %s" % (beam.held_body().name if beam.held_body() else "<none>"))
	var worst := 0.0
	var t := 0.0
	# Walk away from the anchor, hauling on it.
	await key(KEY_W, true)
	while t < 2.6:
		await _tree.physics_frame
		t += 1.0 / 60.0
		worst = maxf(worst, r.span())
	await key(KEY_W, false)
	var held_over := r.span() - r.length
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	var over := worst - r.length
	note("    hauling on the beam stretched it to %.4f m (%.4f m over at worst)"
			% [worst, over])
	note("    ...and %.4f m over once the haul settled" % held_over)
	# TWO NUMBERS, because they mean different things.
	#
	# The WORST is a one-frame transient and it is inherent: the Grip Beam applies
	# a force that Godot integrates AFTER this constraint has run, so the rope is
	# always one frame behind a yank and gives up a*dt^2 of travel before it can
	# answer. The bound is therefore the beam's own ceiling - MAX_ACCEL 900 m/s^2
	# at a 1/60 s step is 0.25 m - and that is what this is checked against with a
	# little margin, rather than against a number picked by eye. Measured across
	# runs: 0.154 m and 0.255 m, i.e. right at the bound and varying with where
	# the beam happened to latch.
	#
	# The SETTLED figure is the one a player reads as "this rope is elastic", and
	# it has to be nothing. Measured: -0.015 m, i.e. the rope is fractionally
	# SLACK by the time the haul stops pulling.
	check("the beam cannot stretch the rope (peak, one-frame lag included)",
			over < 0.32, "%.4f m over (beam's own one-frame bound is 0.25 m)" % over)
	check("...and there is no lasting stretch under a sustained pull",
			held_over < 0.03, "%.4f m over while hauled" % held_over)
	await shot("rope_under_load")
	await settle([hang], 6.0)


# =====================================================================
#  D. cleanup
# =====================================================================
func _t4_cleanup() -> void:
	note("--- 4. removing an end --------------------------------------------")
	var r := _rope()
	if r == null:
		check("a rope survived to be removed", false)
		return
	var hang := r.body_b as RigidBody3D
	await pick_tool("Remover")
	await stand(hang.global_position + Vector3(0.0, 0.0, 3.2)
			- Vector3(0.0, hang.global_position.y - Yard.PLAZA_Y - 0.05, 0.0),
			hang.global_position)
	await click_point(hang.global_position)
	await frames(8)
	check("the prop is gone", not is_instance_valid(hang))
	check("...and the rope went with it", constraints_of("rope") == 0,
			"%d ropes left" % constraints_of("rope"))
	await frames(20)
	await clear_props()


# =====================================================================
#  E. THE WORLD IS AN ENDPOINT — the bug the player actually hit
# =====================================================================
## *"The rope doesn't seem to work well when trying to connect two items
## together. Second click doesn't take. It also doesn't show up from the floor
## or wherever it's supposed to be."*
##
## Both halves of that were one hole: `TwoClickTool.picked()` only ever returned
## a `RigidBody3D` in group `prop`, so a click on the plaza — a `StaticBody3D` —
## did nothing at all, with no zap, no hint change and no ghost to say so. The
## eighteen checks above never caught it because every one of them ropes two
## SPAWNED PROPS together; nothing had ever clicked the floor.
##
## So this section clicks the floor. In the order the player did it.
const W_SLACK := 0.6


func _ropes() -> Array:
	var out: Array = []
	for c in ToolConstraint.all(_tree):
		if c is RopeLink:
			out.append(c)
	return out


func _t5_the_floor_is_an_endpoint() -> void:
	note("--- 5. clicking the PLAZA FLOOR ------------------------------------")
	await clear_props()
	var crate := await place("prop_crate_wood", 1.6, 0.0)
	await stand(Vector3(-1.2, Yard.PLAZA_Y + 0.05, 0.0),
			Vector3(0.2, Yard.PLAZA_Y, 0.0))
	await pick_tool("Rope")
	await _set_slack(W_SLACK)
	var t := mount.active() as TwoClickTool

	# --- the hint says the world counts, BEFORE anything is clicked ---------
	var hint0 := t.tool_hint()
	note("    hint with nothing held: %s" % hint0)
	check("E the empty hint says a world surface is a legal endpoint",
			hint0.findn("world surface") >= 0, hint0)

	# --- the ghost says so too (hard rule 6) -------------------------------
	await aim_at(Vector3(0.2, Yard.PLAZA_Y, 0.0))
	var on_world := not world_under_crosshair().is_empty()
	check("E the crosshair is on the plaza and not on a prop", on_world,
			"%s" % [mount.aim().get("collider")])
	await frames(2)
	check("E the ghost is DRAWN on a world surface (hard rule 6)",
			mount.ghost_visible(),
			"ghost visible: %s" % mount.ghost_visible())
	var gy := mount.ghost_transform().origin.y
	note("    the world marker is drawn at y = %.4f (plaza top y = %.4f)"
			% [gy, Yard.PLAZA_Y])
	check("E ...and it is drawn ON the surface, not floating over it",
			absf(gy - Yard.PLAZA_Y) < 0.05, "y = %.4f" % gy)
	await shot("rope_world_ghost")

	# --- THE CLICK REGISTERS, which is the whole complaint ------------------
	var zaps_before := zaps().size()
	var at := await click_world(Vector3(0.2, Yard.PLAZA_Y, 0.0))
	check("E the click on the floor LANDED", at != Vector3.INF,
			"%v" % at)
	if at == Vector3.INF:
		return
	check("E ...and the tool took it as endpoint A", t.first_is_world(),
			"first_prop = %s" % t.first_prop())
	check("E ...and it zapped, so you can SEE that it landed",
			zaps().size() > zaps_before,
			"%d -> %d zaps" % [zaps_before, zaps().size()])
	var pend := t.first_prop()
	check("E ...as a real world anchor at the point clicked",
			WorldAnchor.is_anchor(pend)
					and WorldAnchor.point_of(pend).distance_to(at) < 0.001,
			"anchor at %v vs click %v" % [WorldAnchor.point_of(pend), at])
	var hint1 := t.tool_hint()
	note("    hint after the floor click: %s" % hint1)
	check("E the hint now says the WORLD is held and asks for prop B",
			hint1.findn("world") >= 0 and hint1.findn("prop B") >= 0, hint1)

	# --- the pending cord runs from the floor to the crosshair --------------
	await aim_at(crate.global_position)
	await frames(2)
	check("E the pending cord is drawn from the floor to the crosshair",
			mount.ghost_link_visible(), "no ghost link")

	# --- and the second click takes ---------------------------------------
	var got := await click_point(crate.global_position)
	check("E the second click landed on the crate", got == crate,
			"landed on %s" % (got.name if got else "<nothing>"))
	await frames(6)
	var r := _rope()
	check("E A ROPE EXISTS BETWEEN THE FLOOR AND THE CRATE", r != null)
	if r == null:
		return
	var anc := anchor_end(r)
	check("E one end of it is the world", anc != null)
	check("E ...and the other is the crate", prop_end(r) == crate,
			"%s" % [prop_end(r)])
	if anc != null:
		var d := anc.global_position.distance_to(at)
		note("    the anchor sits %.6f m from the point that was clicked" % d)
		check("E the anchor is exactly where the floor was clicked", d < 0.001,
				"%.6f m" % d)

	# --- IT RENDERS. "It also doesn't show up from the floor." --------------
	var pa := r.point_a()
	var pb := r.point_b()
	var mid := r.point_on_rope(0.5)
	note("    cable runs %v -> %v, midpoint of the DRAWN curve %v" % [pa, pb, mid])
	check("E the drawn cable really starts at the floor",
			absf(pa.y - Yard.PLAZA_Y) < 0.02 or absf(pb.y - Yard.PLAZA_Y) < 0.02,
			"ends at y %.3f and %.3f" % [pa.y, pb.y])
	var arc := 0.0
	var prev := r.point_on_rope(0.0)
	for i in range(1, 121):
		var q := r.point_on_rope(float(i) / 120.0)
		arc += prev.distance_to(q)
		prev = q
	var aerr := absf(arc - r.length) / r.length
	note("    drawn arc %.4f m against a %.4f m rope (%.2f%% error)"
			% [arc, r.length, aerr * 100.0])
	check("E the anchored rope draws the same solved catenary as any other",
			aerr < 0.02, "%.3f%% error" % (aerr * 100.0))
	await shot("rope_from_the_floor")


# =====================================================================
#  F. A ROPE HANGING FROM THE WORLD — the other half of the report
# =====================================================================
## The dev wall at z = -6 is 8 m tall (`Yard.TW_HEIGHTS`), which is the nearest
## thing the Yard has to a ceiling to hang something from. A crate frozen in
## mid-air, roped to a point 5.5 m up that wall and then let go, must swing,
## come up on the rope and HANG — never reaching the grass it would have hit if
## the world were not really holding it.
const WALL_X := 71.7                  ## the west face of Yard.TW_X, thickness 0.6
const WALL_Z := -6.0                  ## the 8 m panel


func _t6_hanging_from_the_world() -> void:
	note("--- 6. a crate hanging off a dev wall -------------------------------")
	await clear_props()
	var hang := Props.spawn("prop_crate_wood", Transform3D(Basis.IDENTITY,
			Vector3(WALL_X - 2.2, 4.2, WALL_Z)))
	await frames(2)
	hang.linear_velocity = Vector3.ZERO
	hang.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	hang.freeze = true
	await frames(2)
	await pick_tool("Rope")
	await _set_slack(0.35)

	await stand(Vector3(WALL_X - 6.5, 0.05, WALL_Z),
			Vector3(WALL_X, 5.5, WALL_Z))
	var at := await click_world(Vector3(WALL_X, 5.5, WALL_Z))
	check("F the click on the dev wall LANDED", at != Vector3.INF, "%v" % at)
	if at == Vector3.INF:
		await clear_props()
		return
	note("    anchored to the wall at %v" % at)
	await stand(Vector3(WALL_X - 5.0, 0.05, WALL_Z + 1.2), hang.global_position)
	var got := await click_point(hang.global_position)
	check("F the second click landed on the crate", got == hang,
			"landed on %s" % (got.name if got else "<nothing>"))
	await frames(4)
	var r := _rope()
	check("F a rope ties the crate to the wall", r != null)
	if r == null:
		await clear_props()
		return

	hang.freeze = false
	hang.sleeping = false
	var lowest := 1e9
	var worst := 0.0
	var t := 0.0
	while t < 4.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		lowest = minf(lowest, hang.global_position.y)
		worst = maxf(worst, r.span())
	var over := worst - r.length
	note("    rope %.3f m; worst span %.3f m (%.4f m over); lowest y = %.3f"
			% [r.length, worst, over, lowest])
	check("F the world really carried it — it never reached the ground",
			lowest > 1.2, "lowest y = %.3f" % lowest)
	check("F ...and the crate is hanging, not resting",
			hang.global_position.y > 1.2, "y = %.3f" % hang.global_position.y)
	check("F the anchored rope does not stretch",
			over < 0.06, "%.4f m past its length" % over)
	var anc := anchor_end(r)
	if anc != null:
		var moved := anc.global_position.distance_to(at)
		note("    the wall anchor moved %.6f m while carrying %.1f kg"
				% [moved, hang.mass])
		check("F the anchor did not move under the load", moved < 1e-5,
				"%.6f m" % moved)
	await settle([hang], 4.0)
	await shot("rope_hanging_from_the_world")


# =====================================================================
#  G. IT HOLDS UNDER LOAD, AND UNDER A GRIP BEAM FLING
# =====================================================================
func _t7_the_anchor_holds() -> void:
	note("--- 7. hauling on a world-anchored rope -----------------------------")
	var r := _rope()
	if r == null:
		check("G a rope survived to be hauled on", false)
		return
	var hang := prop_end(r)
	var anc := anchor_end(r)
	if hang == null or anc == null:
		check("G the rope still has a world end and a prop end", false)
		return
	var anchor0 := anc.global_position

	await pick_tool("Grip Beam")
	await stand(Vector3(WALL_X - 5.0, 0.05, WALL_Z + 2.6), hang.global_position)
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	var grabbed := beam.held_body() == hang
	check("G grabbed the crate on the end of the anchored rope", grabbed,
			"held %s" % (beam.held_body().name if beam.held_body() else "<none>"))
	var worst := 0.0
	var t := 0.0
	await key(KEY_S, true)              # walk backwards, hauling away from the wall
	while t < 2.6:
		await _tree.physics_frame
		t += 1.0 / 60.0
		worst = maxf(worst, r.span())
	await key(KEY_S, false)
	var held_over := r.span() - r.length
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	var over := worst - r.length
	note("    hauling stretched it to %.4f m (%.4f m over at worst, %.4f settled)"
			% [worst, over, held_over])
	# The same two bounds tool_rope section 3 uses on a prop-to-prop rope, and
	# for the same reasons: the peak is the beam's own one-frame lag (MAX_ACCEL
	# 900 m/s^2 at 1/60 s is 0.25 m) and the settled figure is what a player
	# reads as "this rope is elastic".
	check("G the beam cannot pull the crate off the world (peak)",
			over < 0.32, "%.4f m over" % over)
	check("G ...and there is no lasting stretch under a sustained haul",
			held_over < 0.03, "%.4f m over while hauled" % held_over)
	check("G the wall anchor never moved",
			anc.global_position.distance_to(anchor0) < 1e-5,
			"%.6f m" % anc.global_position.distance_to(anchor0))
	await shot("rope_world_under_load")

	# --- AND A FLING. A punt is the other thing a player does. --------------
	await settle([hang], 5.0)
	var span0 := r.span()
	hang.sleeping = false
	# 900 N*s straight away from the wall — the same impulse tool_slider uses to
	# slam an end stop, applied to a 74.83 kg crate.
	hang.apply_central_impulse(Vector3(-900.0, 300.0, 0.0))
	var fworst := 0.0
	var flow := 1e9
	t = 0.0
	while t < 4.0:
		await _tree.physics_frame
		t += 1.0 / 60.0
		fworst = maxf(fworst, r.span())
		flow = minf(flow, hang.global_position.y)
	note("    a 900 N*s fling reached a span of %.4f m on a %.4f m rope"
			% [fworst, r.length])
	check("G a 900 N*s fling does not tear the rope off the world",
			fworst - r.length < 0.35,
			"%.4f m past its length" % (fworst - r.length))
	check("G ...the rope still exists afterwards", is_instance_valid(r))
	check("G ...the anchor is still exactly where it was",
			anc.global_position.distance_to(anchor0) < 1e-5,
			"%.6f m" % anc.global_position.distance_to(anchor0))
	check("G ...and the crate never fell to the ground", flow > 0.9,
			"lowest y = %.3f" % flow)
	note("    span before the fling %.3f m, after %.3f m" % [span0, r.span()])


# =====================================================================
#  H. UNDO, CLEANUP, AND A PROP REMOVED OUT FROM UNDER IT
# =====================================================================
func _t8_undo_cleanup_and_removal() -> void:
	note("--- 8. undo / cleanup / removal of an anchored rope -----------------")
	await clear_props()
	check("H the yard starts this section with no anchors at all",
			anchors().is_empty(), "%d anchors" % anchors().size())

	var sandbox := Sandbox.find(world)
	check("H the sandbox is reachable", sandbox != null)
	if sandbox == null:
		return

	# --- 1. UNDO takes an anchored rope, and the anchor with it -------------
	var crate := await place("prop_crate_wood", 1.6, 0.0)
	await stand(Vector3(-1.2, Yard.PLAZA_Y + 0.05, 0.0),
			Vector3(0.2, Yard.PLAZA_Y, 0.0))
	await pick_tool("Rope")
	await _set_slack(W_SLACK)
	var at := await click_world(Vector3(0.2, Yard.PLAZA_Y, 0.0))
	check("H the floor click landed", at != Vector3.INF, "%v" % at)
	await click_point(crate.global_position)
	await frames(6)
	check("H an anchored rope was made", _ropes().size() == 1,
			"%d ropes" % _ropes().size())
	check("H ...and exactly one anchor exists for it", anchors().size() == 1,
			"%d anchors" % anchors().size())
	await tap(KEY_Z)
	await frames(10)
	check("H UNDO took the rope", _ropes().is_empty(),
			"%d ropes left" % _ropes().size())
	check("H ...AND the world anchor went with it", anchors().is_empty(),
			"%d anchors left" % anchors().size())
	check("H ...and the crate is untouched", is_instance_valid(crate))

	# --- 2. A CANCELLED first click leaves nothing behind -------------------
	await aim_at(Vector3(0.2, Yard.PLAZA_Y, 0.0))
	await click(MOUSE_BUTTON_LEFT)
	await frames(2)
	var t := mount.active() as TwoClickTool
	check("H a floor click made a pending anchor", t.first_is_world(),
			"%s" % t.first_prop())
	check("H ...one, and only one", anchors().size() == 1,
			"%d anchors" % anchors().size())
	await click(MOUSE_BUTTON_RIGHT)
	await frames(6)
	check("H RMB cancelled it and the anchor is gone", anchors().is_empty(),
			"%d anchors left" % anchors().size())
	check("H ...and the tool is back to waiting for endpoint A",
			t.first_prop() == null, "%s" % t.first_prop())

	# --- 3. REMOVING THE ONE PROP leaves nothing dangling -------------------
	await click_world(Vector3(0.2, Yard.PLAZA_Y, 0.0))
	await click_point(crate.global_position)
	await frames(6)
	check("H an anchored rope was made again", _ropes().size() == 1,
			"%d ropes" % _ropes().size())
	await pick_tool("Remover")
	var removed := await click_prop(crate, 3.4)
	check("H the Remover reached the crate", removed)
	await frames(12)
	check("H the crate is gone", not is_instance_valid(crate))
	check("H ...the rope went with it", _ropes().is_empty(),
			"%d ropes left" % _ropes().size())
	check("H ...AND SO DID THE ANCHOR — nothing is left dangling",
			anchors().is_empty(), "%d anchors left" % anchors().size())
	await frames(10)

	# --- 4. UNDO of that removal brings the rope AND the anchor back --------
	await tap(KEY_Z)
	await frames(14)
	check("H undo brought the crate back", Props.all_props().size() == 1,
			"%d props" % Props.all_props().size())
	check("H ...and the anchored rope with it", _ropes().size() == 1,
			"%d ropes" % _ropes().size())
	var r2 := _rope()
	var anc2 := anchor_end(r2) if r2 != null else null
	check("H ...rebuilt with a world end", anc2 != null)
	if anc2 != null:
		var d := anc2.global_position.distance_to(at)
		note("    the restored anchor is %.6f m from the original click point" % d)
		check("H ...at the same square metre of plaza it was clicked on",
				d < 0.01, "%.6f m" % d)

	# --- 5. CLEANUP takes the lot ------------------------------------------
	var n := sandbox.cleanup()
	await frames(12)
	note("    cleanup removed %d bodies" % n)
	check("H cleanup took every rope", _ropes().is_empty(),
			"%d ropes left" % _ropes().size())
	check("H ...and left NO world anchors behind at all", anchors().is_empty(),
			"%d anchors left" % anchors().size())
	check("H ...and no orphan anchors anywhere", orphan_anchors().is_empty(),
			"%d orphans" % orphan_anchors().size())
	await clear_props()
