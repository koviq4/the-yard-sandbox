extends ToolScenario
class_name FreeplayScenario

## Shared plumbing for the `freeplay_*` scenarios — the ones that PLAY the game
## rather than audit one feature of it.
##
## A freeplay scenario is a long, ordinary session: open the Q menu, spawn a
## mix, grab and stack, weld a machine, bolt wheels and thrusters on, duplicate
## it, blow it up, undo a dozen steps, save, clear, load, keep going. The bugs
## it is looking for do not live inside any one system, so nothing here tests a
## system — it just makes the crossings cheap to write:
##
##   * `ToolScenario` (this file's parent) already drives the tools through real
##     clicks and real aiming.
##   * The Q-menu half of `SpawnMenuScenario` is repeated here rather than
##     inherited, because GDScript has single inheritance and a session needs
##     both. Only the three input helpers are copied (`move_to`, `click_at`,
##     `type_text`); everything else asks the menu where a thing is drawn and
##     then clicks it like a mouse.
##   * `census()` is the leak detector. A long session that ends with more
##     looping audio voices, more orphaned nodes or more constraint nodes than
##     it started with has leaked something, and which of those it is tells you
##     immediately whose system to look in.
##
## THE ONE RULE THAT MAKES THESE FILES WORTH HAVING: nothing here may reach
## past the player's hands. If a session needs a prop in mid-air it freezes one
## the way a player does; if it needs a machine it builds it with the tools.
## `place_exact()` is the single exception and it exists for the same reason
## `contraption_cart.place_exact()` does (see that file's header): freezing a
## part two rendered frames after it spawns builds an assembly out of square by
## `g*h^2`, which is a scenario bug that reads as a tool bug.


# =====================================================================
#  the Q menu, driven like a mouse
# =====================================================================
func spawn_menu() -> SpawnMenu:
	var scene := _tree.current_scene
	return scene.get_node_or_null("SpawnMenu") as SpawnMenu if scene != null else null


func move_to(pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.relative = Vector2.ZERO
	e.screen_relative = Vector2.ZERO
	Input.parse_input_event(e)
	await _tree.process_frame


func click_at(pos: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	await move_to(pos)
	await frames(1)
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		Input.parse_input_event(e)
		await _tree.process_frame
	await frames(1)


func tap_q() -> void:
	await key(KEY_Q, true)
	await frames(2)
	await key(KEY_Q, false)
	await frames(3)


## Click a catalog tile by id, on whatever tab it lives on. Returns false if the
## tab or the tile could not be reached — a session must never silently spawn
## nothing and then blame the next system along.
func menu_spawn(tab: String, id: String) -> bool:
	var m := spawn_menu()
	if m == null:
		return false
	if not m.is_open():
		await tap_q()
		await frames(3)
	if not m.is_open():
		return false
	if m.active_tab() != tab:
		var tr := m.tab_rect(tab)
		if tr.size.x <= 0.0:
			return false
		await click_at(tr.get_center())
		await frames(4)
		if m.active_tab() != tab:
			return false
	m.reveal(id)
	await frames(2)
	var r := m.tile_rect(id)
	if r.size.x <= 0.0:
		return false
	await move_to(r.get_center())
	await frames(3)
	await click_at(r.get_center())
	await frames(4)
	# THE TILE ARMS IT; THE NEXT CLICK PUTS IT DOWN. `SpawnMenu` hands you a
	# ghost of the thing at your crosshair and shuts the panel (see its decision
	# 6), so a session that wants the object in the world has to finish the
	# gesture the player finishes — and then hand the left mouse button back to
	# the tool belt with RMB, or every tool call after this one would be eaten.
	var m2 := spawn_menu()
	if m2 != null and m2.placing_key() == id:
		for pressed in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = pressed
			e.position = _tree.root.get_visible_rect().size * 0.5
			e.global_position = e.position
			Input.parse_input_event(e)
			await _tree.process_frame
		await frames(4)
		for pressed2 in [true, false]:
			var e2 := InputEventMouseButton.new()
			e2.button_index = MOUSE_BUTTON_RIGHT
			e2.pressed = pressed2
			e2.position = _tree.root.get_visible_rect().size * 0.5
			e2.global_position = e2.position
			Input.parse_input_event(e2)
			await _tree.process_frame
		await frames(3)
	return true


func close_menu() -> void:
	var m := spawn_menu()
	if m != null and m.is_open():
		await tap_q()
		await frames(3)


# =====================================================================
#  building, the way a player does
# =====================================================================
## Spawn a part frozen on the frame it arrives. See the header.
func place_exact(id: String, at: Vector3) -> RigidBody3D:
	var b := Props.spawn(id, Transform3D(Basis.IDENTITY, at))
	b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	b.freeze = true
	b.set_meta("gripbeam_frozen", true)
	await frames(2)
	b.global_transform = Transform3D(Basis.IDENTITY, at)
	await frames(2)
	return b


## Weld A to B with two real clicks of the Weld tool (which must already be in
## your hands).
func weld_two(a: RigidBody3D, b: RigidBody3D) -> bool:
	var before := constraints_of("weld")
	if not await click_prop(a, 4.2):
		return false
	if not await click_prop(b, 4.2):
		return false
	await frames(4)
	return constraints_of("weld") == before + 1


## Point the active placement tool at one face of `prop` and click it. Returns
## true only if a new link of `kind` appeared, so an aim that missed and a click
## that did nothing are told apart in the note rather than in a guess.
func place_on_face(prop: RigidBody3D, face: Vector3, kind: String,
		want_y: float = 1e9, along: float = 0.0, tag: String = "") -> bool:
	var before := links_of(kind).size()
	var hit := await aim_face(prop, face, want_y, along)
	if hit.is_empty():
		note("    %s: AIM FAILED on the %s face of %s" % [tag, face, prop.name])
		return false
	await click(MOUSE_BUTTON_LEFT)
	await frames(6)
	var after := links_of(kind).size()
	if after != before + 1:
		note("    %s: the click made no %s (%d -> %d)" % [tag, kind, before, after])
		return false
	return true


## PICK A PROP UP, WALK IT SOMEWHERE AND SET IT DOWN — the whole gesture.
##
## TWO EARLIER VERSIONS OF THIS QUIETLY DID NOTHING, and both failures are worth
## keeping written down because they are the same mistake a player does not make
## and a script does:
##
##  1. "look at the destination and wait" leaves the prop wherever the carry
##     distance happens to put it. The beam holds a prop at a FIXED RANGE along
##     the aim line, not at whatever you are looking at.
##  2. "walk until the player is near the destination" overshoots by exactly the
##     carry distance: a crate held 3.4 m out, with the player stopped 1.15 m
##     short of the mark, is 2.25 m PAST it. Measured: 3.24 m off the barrel it
##     was meant to be stacked on — and a y-only check still called that a stack.
##
## So this does what a hand does: walk in, then WHEEL the prop in or out until it
## is over the mark, then let it settle and open the hand.
## `approach_lift` CARRIES IT IN HIGH AND THEN LOWERS IT, which is what a hand
## does when it is putting something ON something.
##
## WITHOUT IT, STACKING BULLDOZES. `_stand_off()` walks the player to 2.8 m from
## the mark while the beam holds the prop 3.4 m out in front of them, so the
## carried prop sweeps in at the height of the mark and arrives THROUGH whatever
## it is being stacked on. That never showed while `freeplay_session_a` froze the
## base crate first — a frozen base cannot be pushed. With the base loose it
## measured a 74.8 kg crate driving a 216.8 kg one **3.813 m across the plaza**
## and ending up beside it. Converging on a point 1.2 m above the mark first,
## and only then descending onto it, puts the prop over the lid before it is
## anywhere near it. Default 0.0, so nothing that was tuned against the old path
## moves.
func carry_to(prop: RigidBody3D, to: Vector3, settle_hold: float = 0.7,
		tol: float = 0.30, timeout: float = 9.0, level_it: bool = false,
		approach_lift: float = 0.0) -> bool:
	if not await aim_from_ring(prop, 3.4):
		return false
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	if beam.held_body() != prop:
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await frames(2)
		return false

	# SHIFT+E THE MOMENT IT IS IN YOUR HANDS, AND NOT A STEP LATER.
	#
	# A carried prop holds its orientation relative to your VIEW, so every degree
	# of pitch you add while walking somewhere tilts it by the same amount — and
	# Shift+E snaps to the nearest multiple of 45 degrees, which ROUNDS AWAY from
	# level as readily as toward it. Measured: snapping after the walk found the
	# crate 23 degrees out, rounded it to 45, and set it down balanced on a
	# corner, from which it rolled 7.76 m. Snapping on the frame it is picked up
	# catches it while it is still sitting flat, and `GripBeam`'s world lock then
	# holds that basis through all the looking around that follows — which is the
	# whole reason that lock exists (see grip_beam.gd's ALIGNED_META notes).
	if level_it:
		await key(KEY_SHIFT, true)
		await key(KEY_E, true)
		await frames(8)
		await key(KEY_E, false)
		await key(KEY_SHIFT, false)
		await frames(6)
		note("    carry: levelled with Shift+E on pickup, up-axis dot = %.4f"
				% prop.global_basis.y.dot(Vector3.UP))

	# --- STAND THE RIGHT DISTANCE OFF, and it has to be a distance the beam can
	# actually reach. `GripBeam` clamps the carry range to [MIN_DIST, MAX_DIST]
	# = [1.45, 9.0] m, so a player who has walked to within half a metre of the
	# mark cannot put anything on it however much they spin the wheel: measured,
	# the crate ended 1.29 m past the barrel with the hold distance pinned at
	# 1.45 and the player 0.65 m out. Walking backwards is as much a part of
	# placing something as walking forwards is. ---
	await _stand_off(to, STANDOFF)

	# --- CLOSED LOOP ONTO THE MARK, and it has to be closed. ---
	# Aiming at a point does not put the prop at that point: the beam holds it at
	# a fixed RANGE along the aim line, the spring lags, and `look_at_point()`
	# derives its pitch from the player's own origin rather than from the head
	# node the tool casts from. Open-loop aiming left a crate 1.37 m from the
	# barrel it was meant to be stacked on. So the wheel takes out the RADIAL
	# error (that is the only thing the wheel can change) and the miss is fed
	# back into the look target for the rest — the same correction loop
	# `ToolScenario.converge_aim()` documents, one system along.
	# EIGHT FRAMES PER ITERATION, NOT TWO, AND THAT IS THE DIFFERENCE BETWEEN
	# CONVERGING AND CHASING. The beam is a damped spring with a 5% settling time
	# of 0.15-0.38 s depending on the prop's mass (grip_beam.gd's own sweep), so a
	# loop that reads the prop's position 33 ms after moving the target is reading
	# where it USED to be and correcting for an error it has already half taken
	# out. Measured with two frames: the same stack landed 0.03 m from the mark on
	# one run and 0.67 m on the next, which is a flaky test, not a flaky beam.
	# Two consecutive on-target readings are required before it lets go.
	var look_at := to
	if approach_lift > 0.0:
		# Phase 1: converge on a point above the mark. Phase 2 then DESCENDS FROM
		# THE SOLUTION PHASE 1 FOUND rather than restarting at the mark — the
		# accumulated look correction is most of the answer and throwing it away
		# left the loop still chasing when its twenty iterations ran out
		# (measured: converged to 0.12 m, then drifted to 1.25 m during the hold
		# because the target it was holding was not where the prop was).
		var high := to + Vector3.UP * approach_lift
		await _converge_carry(prop, high, high, maxf(tol, 0.35), 14)
		look_at = _carry_look - Vector3.UP * approach_lift
	# A LOOP THAT RUNS OUT OF ITERATIONS MUST NOT LET GO ANYWAY, and this is the
	# line that used to.
	#
	# `_converge_carry` stops on twenty iterations whether or not it got there,
	# and `carry_to` then released the prop from wherever it happened to be and
	# returned true. Everything downstream — "it came to rest on top", "it did not
	# shove the crate underneath" — was therefore measuring a placement that was
	# usually converged and occasionally was not, with no way to tell the two
	# apart. That is where `freeplay_session_a`'s knife-edge came from: two runs of
	# it measured a base kick of 0.007 m and 0.009 m from releases 0.01 m and
	# 0.09 m off the mark, and the 0.135 m reading that failed its own 0.10 m bar
	# is what a NON-converged release does. The number was not noise in the
	# physics; it was an unreported failure in the instrument.
	#
	# So the loop gets a second helping and, either way, what it achieved is
	# PUBLISHED (`carry_converged` / `carry_error`) so a caller can assert on the
	# precondition instead of inheriting its consequences.
	var hits := await _converge_carry(prop, to, look_at, tol, 20)
	look_at = _carry_look
	if hits < 2 and is_instance_valid(prop) and beam.held_body() == prop:
		note("    carry: twenty iterations was not enough (%.2f m out) - going again"
				% prop.global_position.distance_to(to))
		hits = await _converge_carry(prop, to, _carry_look, tol, 20)
		look_at = _carry_look
	carry_converged = hits >= 2
	carry_error = prop.global_position.distance_to(to) \
			if is_instance_valid(prop) else -1.0
	if is_instance_valid(prop) and beam.held_body() == prop:
		note("    carry: on the mark to %.2f m (hold %.2f m, player %.2f m out)%s"
				% [carry_error, beam.hold_distance(),
						_flat(player.global_position, to),
						"" if carry_converged else "  [NOT CONVERGED]"])
	else:
		note("    carry: THE BEAM LET GO before the mark was reached")
		carry_converged = false

	var s := 0.0
	while s < settle_hold + (0.5 if level_it else 0.0):
		player.look_at_point(look_at)
		await _tree.process_frame
		s += 1.0 / 60.0
	var at_release := prop.global_position if is_instance_valid(prop) else Vector3.ZERO
	var v0 := prop.linear_velocity if is_instance_valid(prop) else Vector3.ZERO
	var w0 := prop.angular_velocity if is_instance_valid(prop) else Vector3.ZERO
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(6)
	if is_instance_valid(prop):
		note("    carry: let go %.2f m from the mark doing %.3f m/s / %.3f rad/s"
				% [at_release.distance_to(to), v0.length(), w0.length()])
		await frames(36)
		note("    carry: 0.6 s later it has travelled %.2f m from where it was set down"
				% at_release.distance_to(prop.global_position))
	return true


## Where the closed loop left the look target, so the hold phase after it keeps
## pointing at the same place. (`_converge_carry()` owns the target while it
## runs; this is how it hands it back.)
var _carry_look := Vector3.ZERO

## What the last `carry_to()` actually achieved. `carry_converged` is false when
## the closed loop never got two consecutive on-target readings, i.e. the prop
## was let go from somewhere other than the mark; `carry_error` is how far from
## the mark it was when the hand opened. A scenario that measures the CONSEQUENCE
## of a placement should assert on these first — see the block above.
var carry_converged := false
var carry_error := -1.0


## The closed loop, factored out so an approach can run it twice — once onto a
## point above the mark and once onto the mark. Returns how many consecutive
## on-target readings it ended on. See the block comment above the loop body for
## why it is eight frames an iteration and two readings, not two and one.
func _converge_carry(prop: RigidBody3D, want: Vector3, look_from: Vector3,
		tol: float, iterations: int) -> int:
	var look_at := look_from
	var settled_hits := 0
	for i in iterations:
		player.look_at_point(look_at)
		await frames(8)
		if not is_instance_valid(prop) or beam.held_body() != prop:
			break
		var err := want - prop.global_position
		if err.length() <= tol:
			settled_hits += 1
			if settled_hits >= 2:
				break
			continue
		settled_hits = 0
		var radial := _flat(player.global_position, want) \
				- _flat(player.global_position, prop.global_position)
		if absf(radial) > 0.40:
			await scroll(radial > 0.0, 1)
		else:
			look_at += err
	_carry_look = look_at
	return settled_hits


## How far back to stand while setting something down: inside the beam's carry
## range at both ends, and far enough that the prop is not in your own face.
const STANDOFF := 2.8


## Walk forwards or backwards until the player is `want` metres (in plan) from
## `to`. Real W and S, so the player's own acceleration and friction are what
## stops them.
func _stand_off(to: Vector3, want: float, timeout: float = 7.0) -> void:
	var t := 0.0
	var dir := 0
	while t < timeout:
		player.look_at_point(to)
		await _tree.process_frame
		t += 1.0 / 60.0
		var d := _flat(player.global_position, to)
		var wnt := 0
		if d > want + 0.25:
			wnt = 1
		elif d < want - 0.25:
			wnt = -1
		if wnt != dir:
			if dir != 0:
				await key(KEY_W if dir == 1 else KEY_S, false)
			dir = wnt
			if dir != 0:
				await key(KEY_W if dir == 1 else KEY_S, true)
		if wnt == 0:
			break
	if dir != 0:
		await key(KEY_W if dir == 1 else KEY_S, false)
	await frames(8)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# =====================================================================
#  the leak census
# =====================================================================
## Everything a long session can quietly accumulate, in one dictionary. Compared
## against an earlier census rather than against absolute numbers, because the
## interesting question is never "how many nodes" but "how many MORE".
func census() -> Dictionary:
	var c := {
		"props": _tree.get_nodes_in_group("prop").size(),
		"constraints": _tree.get_nodes_in_group(ToolConstraint.GROUP).size(),
		"entities": _tree.get_nodes_in_group(ToolEntity.GROUP).size(),
		"ragdolls": _tree.get_nodes_in_group(Ragdoll.GROUP).size(),
		"limbs": _tree.get_nodes_in_group(Ragdoll.LIMB_GROUP).size(),
		"joints": _count_class(_tree.current_scene, "Joint3D"),
		"particles": _count_class(_tree.current_scene, "GPUParticles3D"),
		"nodes": _tree.get_node_count(),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"loops": Sfx.loop_count(),
		"orphan_loops": Sfx.orphan_loops(),
		"voices": Sfx.active_voices(),
		"players": Sfx.players_in_tree().size(),
		"zaps": _tree.get_nodes_in_group(ToolZap.GROUP).size(),
	}
	return c


static func _count_class(n: Node, cls: String) -> int:
	if n == null:
		return 0
	var k := 1 if n.is_class(cls) else 0
	for c in n.get_children():
		k += _count_class(c, cls)
	return k


static func census_text(c: Dictionary) -> String:
	var keys := ["props", "constraints", "entities", "ragdolls", "limbs",
			"joints", "particles", "nodes", "orphans", "loops", "orphan_loops",
			"voices", "players", "zaps"]
	var parts := PackedStringArray()
	for k in keys:
		parts.append("%s=%s" % [k, c.get(k, "?")])
	return " ".join(parts)


## The difference between two censuses, for the keys that must come back to
## where they started once the world is empty again.
static func census_delta(a: Dictionary, b: Dictionary, keys: Array) -> Dictionary:
	var out := {}
	for k in keys:
		out[k] = int(b.get(k, 0)) - int(a.get(k, 0))
	return out


# =====================================================================
#  frame time, measured inside the session
# =====================================================================
## Watch the real frame period for `secs` and report min/median/p95/max in ms.
## `--perf` measures a whole run; this measures one MOMENT of a run, which is
## what "does it degrade while a thruster is burning" needs.
func frame_ms(secs: float) -> Dictionary:
	var samples: Array[float] = []
	var t := 0.0
	while t < secs:
		var t0 := Time.get_ticks_usec()
		await _tree.process_frame
		var dt := float(Time.get_ticks_usec() - t0) / 1000.0
		samples.append(dt)
		t += dt / 1000.0
	samples.sort()
	if samples.is_empty():
		return {"n": 0}
	return {
		"n": samples.size(),
		"min": samples[0],
		"p50": samples[samples.size() / 2],
		"p95": samples[mini(int(samples.size() * 0.95), samples.size() - 1)],
		"max": samples[samples.size() - 1],
	}


static func ms_text(d: Dictionary) -> String:
	if int(d.get("n", 0)) == 0:
		return "(no samples)"
	return "n=%d  min %.2f  p50 %.2f  p95 %.2f  max %.2f ms  (p50 = %.1f fps)" % [
			d["n"], d["min"], d["p50"], d["p95"], d["max"], 1000.0 / float(d["p50"])]


# =====================================================================
#  the beam, used the way the controls describe
# =====================================================================
## Grab a prop, lift it, and freeze it with RMB — the real gesture, so the prop
## gets hard rule 6's flash and sheen. (`ToolScenario.place_frozen()` stamps the
## meta by hand and produces a frozen prop with NO visible state, which is right
## for building a rig and wrong for testing what a player sees.)
func beam_freeze(prop: RigidBody3D, lift: float = 1.2) -> bool:
	if not await aim_from_ring(prop, 3.2):
		return false
	await mouse_button(MOUSE_BUTTON_LEFT, true)
	await frames(4)
	if beam.held_body() != prop:
		await mouse_button(MOUSE_BUTTON_LEFT, false)
		await frames(2)
		return false
	var to := prop.global_position + Vector3.UP * lift
	for i in 14:
		player.look_at_point(to)
		await _tree.process_frame
	await mouse_button(MOUSE_BUTTON_RIGHT, true)
	await frames(2)
	await mouse_button(MOUSE_BUTTON_RIGHT, false)
	await mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(6)
	return GripBeam.is_frozen(prop)


## How many of a body's meshes are wearing the shared prop-state overlay — the
## one material that draws the grabbed tint and the frozen sheen. Non-zero on a
## prop that is neither held nor frozen is a stale visual state, which hard rule
## 6 forbids in exactly the same way it forbids an invisible one.
static func state_overlays(body: Node) -> int:
	var n := 0
	for m in _meshes_under(body):
		if m.material_overlay == GripBeam.MAT_STATE:
			n += 1
	return n


static func _meshes_under(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n == null or not is_instance_valid(n):
		return out
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		out.append_array(_meshes_under(c))
	return out


## Everything welded to `body`, including itself, found WITHOUT naming WeldLink
## — the arrows in this project point tools -> links -> grip_beam, so a test
## helper that both sides use stays on the metadata rather than on the class.
static func weld_members(tree: SceneTree, body: Node) -> Array:
	var out: Array = []
	if body == null or not is_instance_valid(body):
		return out
	var root: Node = body
	if body.has_meta("weld_root"):
		var r: Variant = body.get_meta("weld_root")
		if r != null and is_instance_valid(r):
			root = r
	out.append(root)
	for p in tree.get_nodes_in_group("prop"):
		if p == root or not p.has_meta("weld_root"):
			continue
		var pr: Variant = p.get_meta("weld_root")
		if pr != null and is_instance_valid(pr) and pr == root:
			out.append(p)
	return out


## X, X — the real two-press cleanup.
func do_cleanup() -> void:
	await tap(KEY_X)
	await frames(4)
	await tap(KEY_X)
	await frames(8)


# =====================================================================
#  a perf probe, at a MOMENT of the session
# =====================================================================
## The same figures `harness.gd`'s `--perf=N` writes, measured over a window the
## scenario chooses.
##
## `--perf=N` starts sampling the instant the game boots and stops N seconds
## later, so it can only ever measure the world as it is at STARTUP — an empty
## yard. §9's budget is stated for "150 props spawned and a 40-prop contraption
## driving", which a scenario has to build first, and by the time it exists the
## flag has stopped listening. So the loaded number is taken here instead, off
## the same clock (`_process` delta) and reporting the same fields.
func perf_probe(secs: float, label: String) -> Dictionary:
	var samples: Array[float] = []
	var t := 0.0
	# HOW MANY BODIES THE SOLVER IS ACTUALLY INTEGRATING, SAMPLED DURING THE
	# WINDOW AND NOT AFTER IT. The first version of this read `awake_props()`
	# once, at the end, and reported "150 props raining down ... 2 awake" —
	# because by the end of a four-second window they have all landed and parked.
	# §9's budget is stated in ACTIVE props, so the count has to be the peak
	# inside the window or the headline number is measuring a yard of sleeping
	# crates.
	var awake_peak := 0
	var awake_sum := 0
	while t < secs:
		var t0 := Time.get_ticks_usec()
		await _tree.process_frame
		var dt := float(Time.get_ticks_usec() - t0) / 1000.0
		samples.append(dt)
		t += dt / 1000.0
		var aw := awake_props()
		awake_peak = maxi(awake_peak, aw)
		awake_sum += aw
	samples.sort()
	if samples.is_empty():
		return {}
	var total := 0.0
	for v in samples:
		total += v
	var d := {
		"label": label,
		"samples": samples.size(),
		"avg_ms": total / samples.size(),
		"p50_ms": samples[samples.size() / 2],
		"p95_ms": samples[mini(samples.size() - 1, int(samples.size() * 0.95))],
		"max_ms": samples[samples.size() - 1],
		"avg_fps": 1000.0 / (total / samples.size()),
		"draw_calls": RenderingServer.get_rendering_info(
				RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"video_mem_mb": RenderingServer.get_rendering_info(
				RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0,
		"props": _tree.get_nodes_in_group("prop").size(),
		"awake": awake_peak,
		"awake_avg": float(awake_sum) / float(samples.size()),
	}
	note(("    PERF [%s]  avg %.2f  p50 %.2f  p95 %.2f  max %.2f ms  (%.1f fps)"
			+ "  %d draws  %.0f MB  %d props (%d awake at peak, %.0f mean)")
			% [label, d["avg_ms"], d["p50_ms"], d["p95_ms"], d["max_ms"],
					d["avg_fps"], d["draw_calls"], d["video_mem_mb"],
					d["props"], d["awake"], d["awake_avg"]])
	return d


## How many spawned bodies the solver is actually still integrating. §9's budget
## is about ACTIVE physics props; a yard of sleeping crates costs nothing.
func awake_props() -> int:
	var n := 0
	for p in _tree.get_nodes_in_group("prop"):
		var rb := p as RigidBody3D
		if rb != null and is_instance_valid(rb) and not rb.freeze and not rb.sleeping:
			n += 1
	return n
