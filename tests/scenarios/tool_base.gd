extends Scenario
class_name ToolScenario

## Shared plumbing for the tool_* scenarios. Everything here drives the REAL
## game through synthesized input - selecting a tool is `]` presses, firing is a
## mouse click, aiming is the player's own look. Nothing calls a tool's methods
## directly to make something happen; if a binding is broken these scenarios
## fail, which is the point.

var world: Node3D
var player: Player
var beam: GripBeam
var mount: ToolManager
var device: MultiTool


func boot() -> void:
	world = _tree.current_scene
	player = world.get_node("Player")
	beam = player.get_node("Head/Camera3D/ToolMount/GripBeam")
	mount = player.get_node("Head/Camera3D/ToolMount")
	device = player.get_node("Head/Camera3D/ToolMount/MultiTool")
	await frames(6)


# ------------------------------------------------------------------ props ---
## Drop a prop so it rests on the plaza at (x, z), and wait for it to settle.
func place(id: String, x: float, z: float, lift: float = 0.02) -> RigidBody3D:
	var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
	var b := Props.spawn(id, Transform3D(Basis.IDENTITY,
			Vector3(x, Yard.PLAZA_Y + half + lift, z)))
	await wait(0.25)
	await settle([b], 6.0)
	return b


## Place a prop in mid-air and freeze it there, so it can anchor a rope or a
## hinge without a stand to hold it up.
func place_frozen(id: String, at: Vector3) -> RigidBody3D:
	var b := Props.spawn(id, Transform3D(Basis.IDENTITY, at))
	await frames(2)
	b.linear_velocity = Vector3.ZERO
	b.angular_velocity = Vector3.ZERO
	b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	b.freeze = true
	b.set_meta("gripbeam_frozen", true)
	await frames(2)
	return b


func clear_props() -> void:
	for p in Props.all_props():
		p.queue_free()
	for c in ToolConstraint.all(_tree):
		(c as ToolConstraint).break_now()
	await frames(6)


# ----------------------------------------------------------------- aiming ---
func stand(at: Vector3, look_at: Vector3) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = at
	await frames(2)
	player.look_at_point(look_at)
	await frames(3)


func aim_at(point: Vector3) -> void:
	player.look_at_point(point)
	await frames(3)


## The INDIVIDUAL prop under the crosshair - the same answer the tools get,
## including inside a welded assembly, where the ray hits the root's merged
## shape and has to be resolved back to the prop whose face you clicked.
func prop_under_crosshair() -> RigidBody3D:
	var hit := mount.aim()
	if hit.is_empty():
		return null
	var b := SandboxTool.body_of_collider(hit.get("collider"))
	if b == null:
		return null
	var p := WeldLink.resolve_part(hit, b)
	return p as RigidBody3D


## Aim at a world point and click. Returns the prop the click actually landed
## on, so a caller can assert it clicked what it meant to - a scenario that
## clicks past its target and then reports the tool as broken is worse than no
## test at all.
func click_point(point: Vector3) -> PhysicsBody3D:
	await aim_at(point)
	var got := prop_under_crosshair()
	await click(MOUSE_BUTTON_LEFT)
	await frames(2)
	return got


## WALK VIEWPOINTS UNTIL THE CROSSHAIR IS DEMONSTRABLY ON `target`, the same
## trick grip_limb.gd uses on a ragdoll and for the same reason: a fixed camera
## pose that works on one run misses on the next. Inside a welded assembly this
## matters even more - which of the three crates a ray to the middle one's
## CENTRE hits depends entirely on how the assembly came to rest.
func aim_from_ring(target: RigidBody3D, radius: float = 3.8,
		steps: int = 16) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	for lift in [0.05, 1.6]:
		for i in steps:
			var a := TAU * float(i) / float(steps)
			var at := target.global_position + Vector3(cos(a), 0.0, sin(a)) * radius
			at.y = Yard.PLAZA_Y + lift
			await stand(at, target.global_position)
			if prop_under_crosshair() == target:
				return true
	return false


## Aim at a prop - walking viewpoints if the first try is blocked by something
## in front of it - and then click. Returns false if no viewpoint put the
## crosshair on it, so a scenario can never silently click the wrong prop and
## then report the TOOL as broken.
func click_prop(p: RigidBody3D, radius: float = 3.8) -> bool:
	if p == null or not is_instance_valid(p):
		return false
	await aim_at(p.global_position)
	if prop_under_crosshair() != p:
		if not await aim_from_ring(p, radius):
			return false
	await click(MOUSE_BUTTON_LEFT)
	await frames(2)
	return true


# ------------------------------------------------------------------ tools ---
## Select a tool BY CYCLING WITH THE REAL BINDING, not by calling select().
func pick_tool(want: String) -> bool:
	for i in mount.tools().size() + 1:
		if mount.active_name().to_lower() == want.to_lower():
			return true
		await tap(KEY_BRACKETRIGHT)
		await frames(2)
	return mount.active_name().to_lower() == want.to_lower()


## Does the HUD's one-line readout name the tool's FIRST setting?
##
## Read off `settings()[0]["label"]` and compared case-insensitively rather than
## against a literal like "TORQUE". Four scenarios pinned the block capitals
## `SandboxTool.setting_text()` used to emit, which is how a readout got to keep
## shouting under a sentence-case tool name for as long as it did: the checks
## that would have caught the migration were themselves written in the shout.
## The claim each of them was making — "the HUD says which setting `-`/`=` will
## move" — is what this asks, and it cannot go stale on a case change again.
func _hud_shows_first_setting(t: SandboxTool) -> bool:
	if t == null or mount == null or mount.hud() == null:
		return false
	var s := t.settings()
	if s.is_empty():
		return false
	var label := String((s[0] as Dictionary).get("label",
			(s[0] as Dictionary).get("key", "")))
	if label == "":
		return false
	return mount.hud().shown_setting().to_lower().contains(label.to_lower())


func tool_names() -> Array:
	var out: Array = []
	for t in mount.tools():
		out.append(t.tool_name())
	return out


## Every live zap effect in the world.
func zaps() -> Array:
	return _tree.get_nodes_in_group(ToolZap.GROUP)


func constraints_of(k: String) -> int:
	return ToolConstraint.count_of_kind(_tree, k)


## A REAL FRAME, straight off the running game.
func grab_frame() -> Image:
	await _tree.process_frame
	await RenderingServer.frame_post_draw
	return _tree.root.get_texture().get_image()


## Count pure-white pixels. Hard rule 4 forbids #ffffff outright, and §4 hands
## the tools the whole range above glow_hdr_threshold 1.5, so a tool effect is
## the one thing in this game that could break it. Sampled every second pixel in
## both axes - 230k samples, dense enough that a 0.25 m ring cannot hide in the
## gaps.
static func white_pixels(img: Image) -> int:
	var n := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			if c.r >= 0.996 and c.g >= 0.996 and c.b >= 0.996:
				n += 1
	return n


## HOW MANY PIXELS THE ZAP ACTUALLY PUT ON THE SCREEN, measured as a DIFFERENCE
## between two frames of the same view rather than as an absolute colour test.
##
## An absolute test does not work here and the first version of this check
## returned zero on a zap that is plainly visible in the captured frame: the
## effect is ADDITIVE over whatever it lands on, so its pixels are "the crate,
## plus yellow", and a wooden crate is already yellow-ish (#a07a4a is r-b = 0.34)
## while a ghosted one is blue. What is unambiguous is the CHANGE: red and green
## went up, and they went up more than blue did.
static func yellow_gain(before: Image, after: Image) -> int:
	var n := 0
	for y in range(0, after.get_height(), 2):
		for x in range(0, after.get_width(), 2):
			var a := before.get_pixel(x, y)
			var b := after.get_pixel(x, y)
			var dr := b.r - a.r
			var dg := b.g - a.g
			var db := b.b - a.b
			if dr > 0.10 and dg > 0.05 and dr > db + 0.06:
				n += 1
	return n


# ------------------------------------------------------------- measurement ---
## The relative transform of `b` in `a`'s frame - the number a weld must hold.
static func relative(a: Node3D, b: Node3D) -> Transform3D:
	return a.global_transform.affine_inverse() * b.global_transform


## How far two relative transforms differ: metres of origin drift, degrees of
## rotation drift.
##
## THE ANGLE IS atan2, NOT acos, AND THAT IS THE WHOLE POINT OF THIS FUNCTION.
## It used to be `Quaternion.angle_to`, which is `2*acos(|dot|)`, and every call
## site here samples it NEXT TO dot = 1, where acos has an infinite derivative:
## `d(acos x)/dx = -1/sqrt(1-x^2)`. A 1e-7 float32 error in the dot product of
## two nearly-identical quaternions therefore comes out as ~6e-4 rad = 0.036 deg
## of "rotation" that never happened.
##
## That is not hypothetical - it is the bug this replaced. tool_weld measured a
## three-crate merge at **0.000000 m and 0.039565 deg** of A-to-C drift against a
## 0.01 deg tolerance, and the scenario's own numbers proved the degrees were
## noise: C's origin sits 2.6 m from A, so a genuine 0.039565 deg of relative
## rotation would move that origin by 2.6 * 6.9e-4 = **1.8 mm** and would have
## printed as 0.001795 m, not 0.000000. A-B read a clean 0.000000 because A is
## the group root and `relative(A, B)` is the stored offset itself; A-C goes
## through the root's global transform twice and picks up one round trip of
## float32. The weld had not moved. The INSTRUMENT could not see straight below
## about 0.04 deg, which is four times the tolerance six scenarios are held to.
##
## `2*atan2(|v|, |w|)` is the same angle with a finite derivative at identity:
## near q = (0,0,0,1), |v| ~ theta/2 and w ~ 1, so a 1e-7 error in the components
## costs ~2e-7 rad = **1e-5 deg** rather than 3.6e-2. That is the float32 floor of
## the transforms being compared, and it is 1000x below the tightest tolerance in
## the suite. It is also exact for large angles, where acos was fine - this is
## strictly a better formula, not a rescaling, and NO TOLERANCE MOVED WITH IT.
##
## tool_weld.gd case 7 holds it honest by welding two crates with a real Godot
## 6DOF joint - the stiff-spring constraint WeldLink deliberately does not use -
## and asserting that this function still SEES that drift.
static func drift(t0: Transform3D, t1: Transform3D) -> Array:
	var dm := t0.origin.distance_to(t1.origin)
	var q0 := t0.basis.orthonormalized().get_rotation_quaternion()
	var q1 := t1.basis.orthonormalized().get_rotation_quaternion()
	var q := q1 * q0.inverse()
	# Both halves of the double cover are the same rotation; take the short one.
	if q.w < 0.0:
		q = -q
	var dd := rad_to_deg(2.0 * atan2(Vector3(q.x, q.y, q.z).length(), q.w))
	return [dm, dd]


# ============================================================ entity tools ===
## Added by the entity-tool wave (wheel, thruster, balloon, button, dynamite).
## Everything below is additive; nothing above it changed.

## Every live tool entity, optionally of one id.
func entities(id: String = "") -> Array:
	var out: Array = []
	for e in ToolEntity.all(_tree):
		if id == "" or ToolEntity.id_of(e) == id:
			out.append(e)
	return out


## Every live constraint of one kind ("wheel", "thruster", "balloon",
## "button", "charge", "weld", "rope", ...).
func links_of(k: String) -> Array:
	var out: Array = []
	for c in ToolConstraint.all(_tree):
		if (c as ToolConstraint).kind == k:
			out.append(c)
	return out


func bus() -> ToolBindings:
	return ToolBindings.find(world)


func hold(code: Key, seconds: float) -> void:
	await key(code, true)
	await wait(seconds)
	await key(code, false)
	await frames(2)


## Half-extent of a prop along a world direction, from its own sidecar.
static func extent_along(prop: RigidBody3D, d: Vector3) -> float:
	var s := Vector3(0.5, 0.5, 0.5)
	if prop.has_meta("prop_meta"):
		var pm: Variant = prop.get_meta("prop_meta")
		if pm is Dictionary and (pm as Dictionary).has("size"):
			var a: Array = (pm as Dictionary)["size"]
			s = Vector3(float(a[0]), float(a[1]), float(a[2])) * 0.5
	var b := prop.global_basis
	return absf(d.dot(b.x)) * s.x + absf(d.dot(b.y)) * s.y + absf(d.dot(b.z)) * s.z


## AIM AT AN EXACT POINT ON AN EXACT FACE, and prove the ray landed there.
##
## `aim_from_ring()` answers "is the crosshair on this PROP". A PLACEMENT tool
## needs one level finer than that: it takes its orientation from the surface
## NORMAL and its position from the hit POINT, so a test that clicks the top
## edge when it meant the side face bolts a wheel on at ninety degrees and then
## blames the tool.
##
## `want_y` is the world height to aim at on that face; omit it for the prop's
## own centre height. Returns the hit, or {} if no viewpoint got there.
func aim_face(prop: RigidBody3D, dir: Vector3, want_y: float = 1e9,
		along: float = 0.0) -> Dictionary:
	var d := dir.normalized()
	var c := prop.global_position
	var y: float = c.y if want_y > 1e8 else want_y
	# `along` slides the target point sideways across the face, which is how a
	# scenario puts four wheels at four corners of one rail.
	var side := d.cross(Vector3.UP)
	if side.length_squared() < 1e-6:
		side = d.cross(Vector3.RIGHT)
	var want := Vector3(c.x, y, c.z) + d * extent_along(prop, d) 			+ side.normalized() * along
	var backs: Array[float] = [3.0, 4.4, 2.1, 6.0]
	for back in backs:
		var at := want + d * back
		at.y = Yard.PLAZA_Y + 0.05
		await stand(at, want)
		var hit := await converge_aim(want, prop, d)
		if not hit.is_empty():
			return hit
	return {}


## THE LOOK-AND-CORRECT LOOP, and it is necessary rather than belt-and-braces.
## `Player.look_at_point()` derives its pitch from `global_position + EYE_HEIGHT`
## while `ToolManager.aim()` casts from the head NODE, and the player settles
## onto the plaza between the two calls — so one look_at_point lands measurably
## off. Measured while writing tool_wheel.gd: **0.18 m high at 3.3 m**, more than
## half a wheel, which put every "the tread sits on the plaza" check in the wrong
## place. Feeding the miss back into the look target converges in two or three
## passes because the map is very nearly linear.
func converge_aim(want: Vector3, prop: RigidBody3D, d: Vector3,
		tol: float = 0.015) -> Dictionary:
	var look := want
	var best: Dictionary = {}
	for i in 6:
		player.look_at_point(look)
		await frames(2)
		var hit := mount.aim()
		if hit.is_empty():
			return {}
		var n: Vector3 = hit.get("normal", Vector3.UP)
		var body := SandboxTool.body_of_collider(hit.get("collider"))
		if WeldLink.resolve_part(hit, body) != prop or n.dot(d) < 0.92:
			return {}
		best = hit
		var err := want - (hit["position"] as Vector3)
		if err.length() < tol:
			return hit
		look += err
	return best


## Aim at a face and click it. Returns the hit that was clicked, or {}.
func click_face(prop: RigidBody3D, dir: Vector3, want_y: float = 1e9,
		along: float = 0.0) -> Dictionary:
	var hit := await aim_face(prop, dir, want_y, along)
	if hit.is_empty():
		return {}
	await click(MOUSE_BUTTON_LEFT)
	await frames(4)
	return hit


## aim_face() with a tighter landing tolerance, for the placements where a
## centimetre of error is a torque rather than a cosmetic offset.
func aim_face_tight(prop: RigidBody3D, dir: Vector3, tol: float,
		want_y: float = 1e9) -> Dictionary:
	var d := dir.normalized()
	var c := prop.global_position
	var y: float = c.y if want_y > 1e8 else want_y
	var want := Vector3(c.x, y, c.z) + d * extent_along(prop, d)
	var backs: Array[float] = [3.0, 4.4, 2.1, 6.0]
	for back in backs:
		var at := want + d * back
		at.y = Yard.PLAZA_Y + 0.05
		await stand(at, want)
		var hit := await converge_aim(want, prop, d, tol)
		if not hit.is_empty() and (hit["position"] as Vector3).distance_to(want) <= tol:
			return hit
	return {}


## AIM AT THE TOP FACE OF SOMETHING STANDING ON THE GROUND, which `aim_face()`
## cannot do.
##
## `aim_face()` puts the viewpoint at `want + dir * back`, and for `dir = UP`
## that is directly ABOVE the target — then flattens it to plaza height, i.e.
## inside the prop, looking straight up at nothing. Aiming down at a horizontal
## face is a different manoeuvre: you stand BESIDE the prop and look down, and
## the only thing that can go wrong is the near edge occluding the face. The eye
## is 1.90 m over the plaza and a 1 m crate's lid is at 1.20 m, so at 2.0 m of
## standoff the ray still clears the near edge by 0.17 m; the ring of radii
## exists for props where it does not.
func aim_top(prop: RigidBody3D, tol: float = 0.08) -> Dictionary:
	if prop == null or not is_instance_valid(prop):
		return {}
	var c := prop.global_position
	var want := Vector3(c.x, c.y + extent_along(prop, Vector3.UP), c.z)
	var radii: Array[float] = [2.0, 2.6, 1.5, 3.2]
	for r in radii:
		for i in 8:
			var a := TAU * float(i) / 8.0
			var at := want + Vector3(cos(a), 0.0, sin(a)) * r
			at.y = Yard.PLAZA_Y + 0.05
			await stand(at, want)
			var hit := await converge_aim(want, prop, Vector3.UP, tol)
			if not hit.is_empty():
				return hit
	return {}


## aim_top() and then click it.
func click_top(prop: RigidBody3D) -> Dictionary:
	var hit := await aim_top(prop)
	if hit.is_empty():
		return {}
	await click(MOUSE_BUTTON_LEFT)
	await frames(4)
	return hit


# ========================================================= the world endpoint ===
## Added by the world-anchor wave. A two-click tool may now take a STATIC WORLD
## SURFACE as an endpoint (see scripts/tools/world_anchor.gd), and none of the
## helpers above could express that: `click_point()` returns the PROP it landed
## on and reports `<nothing>` for the floor, which is precisely the blindness
## that let "clicking the world does nothing" ship green.

## The static world hit under the crosshair, or {} when the crosshair is on a
## prop, a ragdoll limb or the sky. "Static world" is defined exactly the way
## `TwoClickTool.picked()` defines it — no `PhysicsBody3D` owns the collider —
## so this and the tool cannot disagree about what the world is.
func world_under_crosshair() -> Dictionary:
	var hit := mount.aim()
	if hit.is_empty():
		return {}
	if SandboxTool.body_of_collider(hit.get("collider")) != null:
		return {}
	return hit


## Aim at a point on world geometry and click it. Returns the point the ray
## ACTUALLY struck, or `Vector3.INF` if no ray landed on the world — so a
## scenario can never click a crate it did not mean to and then blame the tool.
func click_world(point: Vector3) -> Vector3:
	await aim_at(point)
	var hit := world_under_crosshair()
	if hit.is_empty():
		return Vector3.INF
	var p: Vector3 = hit["position"]
	await click(MOUSE_BUTTON_LEFT)
	await frames(2)
	return p


## Every live world anchor, and every one nothing hangs off. A wave whose whole
## job is "the world can be an endpoint" owes a check that it does not leave
## invisible bodies lying around, and an anchor is invisible by construction.
func anchors() -> Array:
	return WorldAnchor.all(_tree)


func orphan_anchors() -> Array:
	return WorldAnchor.orphans(_tree)


## The end of `link` that is the world, or null. Either end may be it.
static func anchor_end(link: ToolConstraint) -> WorldAnchor:
	if link == null or not is_instance_valid(link):
		return null
	if WorldAnchor.is_anchor(link.body_a):
		return link.body_a as WorldAnchor
	if WorldAnchor.is_anchor(link.body_b):
		return link.body_b as WorldAnchor
	return null


## The end of `link` that is a real prop, or null.
static func prop_end(link: ToolConstraint) -> RigidBody3D:
	if link == null or not is_instance_valid(link):
		return null
	for e in [link.body_a, link.body_b]:
		var rb := e as RigidBody3D
		if rb != null and is_instance_valid(rb) and rb.is_in_group("prop"):
			return rb
	return null
