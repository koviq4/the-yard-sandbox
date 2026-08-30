extends RefCounted
class_name Scenario

## Base class for every scripted test. A scenario drives the REAL running game
## through synthesized input and records assertions + screenshots, so a critic
## can never be fooled by a builder's summary. Subclasses override run().

var name: String = "unnamed"
var checks: Array = []          # {name, ok, detail}
var shots: Array = []           # relative png paths
var notes: Array = []
var _tree: SceneTree
var _shot_n: int = 0

## DOES THIS SCENARIO WANT THE YARD FURNISHED?
##
## The Yard opens with §7's clutter in its margins — forty-odd ordinary props in
## group `prop` (`scripts/world/yard_clutter.gd`). That is right for the game and
## wrong for a rig: most of the files in tests/scenarios build a controlled world
## and then say things like "three props are in the world" or "cleanup removed
## exactly what I made", and every one of them means THEIR three props. So the
## harness clears the clutter before a scenario runs unless the scenario asks for
## it, in `_init` or at the top of `run()`.
##
## The scenarios that ask for it are the ones whose subject IS the world:
## `yard_clutter` (which tests the clutter), and `shadow_contact`,
## `palette_audit`, `world_smoke` and `critic_visual`, which photograph and
## raycast the open plaza and grass and are exactly the checks a badly-placed
## crate would break. NOTES.md records that happening once already.
var keeps_yard_clutter := false

func setup(tree: SceneTree, scenario_name: String) -> void:
	_tree = tree
	name = scenario_name

## Override this.
func run() -> void:
	pass

# ---------------------------------------------------------------- timing ----
func frames(n: int = 1) -> void:
	for i in n:
		await _tree.process_frame

func wait(seconds: float) -> void:
	await _tree.create_timer(seconds).timeout

## Wait for physics to settle, or until timeout. Returns true if it settled.
## Requires a minimum settle window AND several consecutive quiet physics frames,
## so a body that has just been spawned (zero velocity, gravity not yet applied)
## can never be mistaken for one that has come to rest.
func settle(bodies: Array, timeout: float = 6.0, eps: float = 0.05) -> bool:
	const QUIET_FRAMES := 10
	var min_time := minf(0.35, timeout * 0.25)
	var t := 0.0
	var quiet := 0
	while t < timeout:
		await _tree.physics_frame
		t += 1.0 / 60.0
		var moving := false
		var any_live := false
		for b in bodies:
			if not is_instance_valid(b):
				continue
			any_live = true
			if b is RigidBody3D and not b.freeze:
				# A sleeping body IS at rest, whatever its velocity fields say.
				# Godot does not zero linear_velocity/angular_velocity when it
				# parks a body, so a prop the engine has provably stopped (it
				# moves 0.00000 m/s afterwards, measured) can keep reporting the
				# 0.12 rad/s it happened to hold on its last simulated frame.
				# Reading that as "still moving" is a false negative, not a
				# safety margin.
				if b.sleeping:
					continue
				if b.linear_velocity.length() > eps or b.angular_velocity.length() > eps:
					moving = true
					break
		if not any_live:
			return true
		if moving:
			quiet = 0
		else:
			quiet += 1
		if quiet >= QUIET_FRAMES and t >= min_time:
			return true
	return false

## HAS THIS HEAP STOPPED? — the instrument `settle()` is not, for a pile.
##
## `settle()` asks a VELOCITY question: every body under `eps` metres per second
## AND under `eps` radians per second for ten consecutive frames. That is the
## right question for one prop being put down and the wrong one for a heap, for
## two reasons that are both about the second term:
##
##   * **A ROLLING BODY'S SPIN IS ITS SPEED DIVIDED BY ITS RADIUS.** A 0.25 m
##     steel sphere creeping across the plaza at 0.05 m/s — a centimetre every
##     five frames, which nobody would call motion — is turning at 0.20 rad/s,
##     four times `settle()`'s bar. The same eps is a far tighter bar in
##     rotation than in translation for every round prop in the library, and the
##     library has fifteen of them. `critic_final`'s twelve-prop heap has three.
##   * **A body that never sleeps never gets the benefit of the sleeping
##     shortcut.** `settle()` forgives a body the engine has parked. A prop that
##     is creeping is never parked, so it must satisfy the velocity bar on its
##     own, for ever.
##
## So this asks a DISPLACEMENT question instead, which is what "it has stopped"
## means to somebody looking at it: over a continuous window of `hold` seconds,
## no body's centre has moved more than `drift` metres and nothing has turned
## more than `spin_deg` degrees. A body reporting 0.40 m/s while oscillating in
## place inside a solver limit cycle FAILS `settle()` for ever and PASSES this,
## correctly — it is not going anywhere. A body genuinely travelling, or
## genuinely spinning, fails both.
##
## `spin_deg` is deliberately loose (15 degrees over the window, i.e. one part in
## twenty-four of a turn) rather than absent: it is there to catch the thing this
## helper must never call "at rest", which is a prop being driven by the solver.
## `critic_final`'s buried plank held **2.95 rad/s = 169 deg/s** for thirty
## seconds; that is eleven times this bar. A 0.25 m sphere creeping at the
## velocity bar above turns 2.3 deg/s, which is a sixth of it.
##
## `bounds`, when given, is an AABB the heap must still be inside — "and nothing
## has left the plaza", said in metres.
##
## Returns {ok, secs, worst_move, worst_turn, who, escaped}.
func at_rest(bodies: Array, timeout: float = 20.0, drift: float = 0.02,
		spin_deg: float = 15.0, hold: float = 1.0,
		bounds: AABB = AABB()) -> Dictionary:
	var t := 0.0
	var worst_move := 0.0
	var worst_turn := 0.0
	var who := "-"
	var escaped := ""
	while t < timeout:
		# Mark where everything is, wait `hold`, and see if any of it moved.
		var marks: Array = []
		for b in bodies:
			marks.append(_mark_of(b))
		var el := 0.0
		while el < hold and t < timeout:
			await _tree.physics_frame
			el += 1.0 / 60.0
			t += 1.0 / 60.0
		worst_move = -1.0
		worst_turn = 0.0
		who = "-"
		escaped = ""
		var live := false
		for i in bodies.size():
			var b = bodies[i]
			if not is_instance_valid(b) or not (b is Node3D):
				continue
			live = true
			var m: Dictionary = marks[i]
			if m.is_empty():
				continue
			var n3 := b as Node3D
			var moved: float = (n3.global_position - (m["pos"] as Vector3)).length()
			# Quaternion.angle_to() is acos(2*dot^2 - 1), which IS the rotation
			# angle — no factor of two. (NOTES.md records a wave losing a day to
			# the other convention in `ToolScenario.drift()`.)
			var turned := rad_to_deg(
					(m["basis"] as Basis).orthonormalized().get_rotation_quaternion()
					.angle_to(n3.global_basis.orthonormalized().get_rotation_quaternion()))
			if moved > worst_move:
				worst_move = moved
				who = String(n3.name)
			worst_turn = maxf(worst_turn, turned)
			if bounds.size != Vector3.ZERO and not bounds.has_point(n3.global_position):
				escaped = String(n3.name)
		worst_move = maxf(worst_move, 0.0)
		if not live:
			return {"ok": true, "secs": t, "worst_move": 0.0, "worst_turn": 0.0,
					"who": "-", "escaped": ""}
		if worst_move <= drift and worst_turn <= spin_deg and escaped == "":
			return {"ok": true, "secs": t, "worst_move": worst_move,
					"worst_turn": worst_turn, "who": who, "escaped": ""}
	return {"ok": false, "secs": t, "worst_move": worst_move,
			"worst_turn": worst_turn, "who": who, "escaped": escaped}


func _mark_of(b: Variant) -> Dictionary:
	if not is_instance_valid(b) or not (b is Node3D):
		return {}
	return {"pos": (b as Node3D).global_position, "basis": (b as Node3D).global_basis}


## One line describing an `at_rest()` result, for a note or a check detail.
static func rest_text(r: Dictionary) -> String:
	return "at_rest=%s after %.1f s; worst body moved %.4f m and turned %.2f deg (%s)%s" % [
			r.get("ok", false), r.get("secs", 0.0), r.get("worst_move", 0.0),
			r.get("worst_turn", 0.0), r.get("who", "-"),
			("; LEFT THE AREA: " + String(r.get("escaped", ""))) \
					if String(r.get("escaped", "")) != "" else ""]


# ----------------------------------------------------------------- input ----
func key(keycode: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = keycode
	e.physical_keycode = keycode
	e.pressed = pressed
	Input.parse_input_event(e)
	await _tree.process_frame

func tap(keycode: Key, hold: float = 0.05) -> void:
	await key(keycode, true)
	await wait(hold)
	await key(keycode, false)
	await frames(1)

## EVERY KEYBOARD KEYCODE BOUND TO `action`, off the LIVE InputMap, in the
## order project.godot lists them. A scenario that types a letter it read out
## of this cannot go stale when the binding moves — which is the whole reason
## the four panel keys could be changed from F1..F4 to H/K/T/O without a single
## screen printing the old name.
func action_codes(action: String) -> Array[int]:
	var out: Array[int] = []
	if not InputMap.has_action(action):
		return out
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			var k := e as InputEventKey
			out.append(k.physical_keycode if k.physical_keycode != 0 else k.keycode)
	return out


## The FIRST key bound to `action` — the one `KeyNames.first_key_for()` prints,
## so "the key the screen says" and "the key the scenario presses" are the same
## value read out of the same place. KEY_NONE when the action is unbound.
func action_code(action: String) -> Key:
	var all := action_codes(action)
	return (all[0] as Key) if not all.is_empty() else KEY_NONE


## Tap the key an action is actually bound to.
func tap_action(action: String, hold: float = 0.05) -> void:
	var c := action_code(action)
	if c == KEY_NONE:
		push_error("tap_action: '%s' is not bound to a key" % action)
		return
	await tap(c, hold)


func mouse_button(button: MouseButton, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	e.position = _tree.root.get_visible_rect().size * 0.5
	Input.parse_input_event(e)
	await _tree.process_frame

func click(button: MouseButton = MOUSE_BUTTON_LEFT, hold: float = 0.05) -> void:
	await mouse_button(button, true)
	await wait(hold)
	await mouse_button(button, false)
	await frames(1)

## ONE NOTCH AT A TIME, A FRAME APART — a DELIBERATE scroll, and that is all it
## has ever been able to express. See `scroll_spin()` below for the other half of
## the gesture, and read that comment before adding a wheel check anywhere.
func scroll(up: bool, times: int = 1) -> void:
	for i in times:
		await mouse_button(MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN, true)
		await mouse_button(MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN, false)


## A REAL WHEEL SPIN — MANY NOTCHES INSIDE ONE FRAME.
##
## THIS EXISTS BECAUSE `scroll()` ABOVE COULD NOT REPRODUCE A BUG THE PLAYER HIT
## IN THE FIRST MINUTE OF PLAYING. `scroll()` awaits a frame between every notch,
## so the fastest wheel this suite could ever describe was ~30 notches a second
## with the game given a whole frame to answer each one. A physical wheel does
## not work like that and neither does Godot: `Input.parse_input_event()` puts
## the event on `buffered_events`, and the whole buffer is flushed at the top of
## the next main-loop iteration - so a free-spinning wheel, or a two-finger flick
## on a Mac trackpad, hands `_unhandled_input` five, ten, twenty notches on ONE
## frame. Every wheel consumer in the game sees them all before it gets a physics
## step to react in.
##
## Nothing in this suite had ever done that, which is exactly why nothing in this
## suite had ever caught what a fast spin did to the Grip Beam's carry point
## (`grip_feel` section 5, `grip_tunnel` site 5). A gesture the harness cannot
## express is a gesture the harness cannot defend.
##
## `per_frame` notches are posted with no await between them, then one frame is
## awaited, until `times` have been sent. `per_frame <= 0` (the default) means
## ALL of them on one frame, which is the worst case a wheel can produce and
## therefore the one worth fencing.
func scroll_spin(up: bool, times: int, per_frame: int = 0) -> void:
	var btn := MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	var batch: int = times if per_frame <= 0 else per_frame
	var sent := 0
	while sent < times:
		var n: int = mini(batch, times - sent)
		for i in n:
			_wheel_now(btn, true)
			_wheel_now(btn, false)
		sent += n
		await _tree.process_frame


## Post one wheel event WITHOUT awaiting. Separate from `mouse_button()` on
## purpose: that helper's await is what makes `scroll()` deliberate, and this
## helper's absence of one is what makes `scroll_spin()` a spin.
func _wheel_now(button: MouseButton, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	e.position = _tree.root.get_visible_rect().size * 0.5
	Input.parse_input_event(e)

## Aim the player camera by feeding relative mouse motion, the same path a real
## mouse takes. Fed in small steps so smoothing/clamping behaves normally.
func look(rel: Vector2, steps: int = 8) -> void:
	var step := rel / float(steps)
	for i in steps:
		var e := InputEventMouseMotion.new()
		e.relative = step
		e.screen_relative = step
		e.position = _tree.root.get_visible_rect().size * 0.5
		Input.parse_input_event(e)
		await _tree.process_frame

# ------------------------------------------------------------ assertions ----
func check(check_name: String, ok: bool, detail: String = "") -> bool:
	checks.append({"name": check_name, "ok": ok, "detail": detail})
	print("[CHECK] ", "PASS" if ok else "FAIL", "  ", check_name, ("  -- " + detail) if detail != "" else "")
	return ok

func check_near(check_name: String, got: float, want: float, tol: float) -> bool:
	var ok := absf(got - want) <= tol
	return check(check_name, ok, "got=%.4f want=%.4f tol=%.4f" % [got, want, tol])

func check_vec_near(check_name: String, got: Vector3, want: Vector3, tol: float) -> bool:
	var d := got.distance_to(want)
	return check(check_name, d <= tol, "got=%s want=%s dist=%.4f tol=%.4f" % [got, want, d, tol])

func note(msg: String) -> void:
	notes.append(msg)
	print("[NOTE] ", msg)

# ------------------------------------------------------------ screenshot ----
## Capture a REAL frame from the running game.
func shot(label: String) -> String:
	await _tree.process_frame
	await RenderingServer.frame_post_draw
	var img := _tree.root.get_texture().get_image()
	_shot_n += 1
	var rel := "progress/shots/%s_%02d_%s.png" % [name, _shot_n, label]
	var err := img.save_png("res://" + rel)
	if err != OK:
		push_error("shot save failed: %s" % rel)
	shots.append(rel)
	print("[SHOT] ", rel)
	return rel
