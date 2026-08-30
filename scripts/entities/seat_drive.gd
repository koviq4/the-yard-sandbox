extends EntityChair
class_name SeatDrive

## A DRIVER'S SEAT. Sit in it and the wheels bolted to the same machine answer
## to the ordinary movement keys.
##
## It is `EntityChair` plus a throttle, and that is not laziness — the chair
## already solved the two hard halves of sitting down in a physics sandbox, and
## both of them were solved the expensive way:
##
##   * getting IN without the capsule fighting the thing you are sitting on
##     (layer and mask to zero, the controller stopped, an explicit collision
##     exception for the length of the sit);
##   * getting OUT without launching it. Read `chair.gd`'s header: a dismount
##     point chosen without sweeping the chair itself put the player solid
##     INSIDE it and the solver threw a 20 kg chair across the yard at 24 m/s,
##     twice, for two different reasons. Every line of that repair — the world-
##     space exit ring, the half-metre of clearance that survives the settle,
##     the make-solid-again a physics frame later, the exception held until the
##     capsule is provably clear — is inherited here unchanged and works for a
##     345 kg vehicle exactly as it works for a chair, because all three of its
##     geometry inputs (`seat_at`, `dismount`, `size`) come out of a sidecar.
##
## WHAT THIS ADDS
## ---------------------------------------------------------------------------
##   1. `_seat_meta()` — the seat geometry may now come from a PROP's sidecar as
##      well as an entity's, which is what lets the plain `prop_seat_block_...`
##      you weld onto your own cart become a real driver's seat.
##   2. The wheels. Every `WheelLink` whose mount resolves to the same weld root
##      as this seat is ours, re-found while you sit there, so bolting another
##      wheel on with somebody in the seat works.
##   3. The controls. W/S drive and brake, A/D steer by driving the two sides at
##      different rates — see THE STEERING below.
##   4. Third person, because you cannot see a machine you are sitting inside.
##   5. **Wings, if the machine has any — a cockpit IS a driver's seat.** The
##      same weld-root question that finds the wheels finds the `WingLink`s, and
##      the same four movement keys fly instead of drive. See THE COCKPIT below.
##
## THE STEERING, AND WHY IT IS DIFFERENTIAL
## ---------------------------------------------------------------------------
## Nothing in this game has a steered axle. `WheelLink` is a hinge on ONE fixed
## axis by construction and its header explains why (the axis is canonicalised
## against the mount so four wheels agree without the player thinking about
## handedness); a kingpin would be a second joint per wheel, rebuilt every frame
## the steering moved, and `wheel_link.gd` already records at length what
## rebuilding a joint every frame costs you.
##
## So both sides are driven and the difference between them is the steering:
##
##     left  = throttle + steer * STEER_GAIN
##     right = throttle - steer * STEER_GAIN
##
## which is one expression covering both of the things a driver wants. With the
## throttle open it is a curve — the inside wheels are asked for less speed and
## the machine leans into the turn. With the throttle shut it is a PIVOT: the
## two sides counter-rotate and the machine turns inside its own length, which
## is the `1 + 4` gesture the manual already teaches, on the keys your hands are
## already on. `contraption_cart.gd`'s header has the friction-circle inequality
## that decides whether that works at all, and `vehicle_buggy.py` picked its
## track and wheelbase against it.
##
## THE COCKPIT, AND WHY IT IS THIS CLASS AND NOT A NEW ONE
## ---------------------------------------------------------------------------
## An aeroplane is a machine you sit inside and steer, which is a sentence this
## file already implements end to end: the getting in, the getting out without
## launching a 345 kg machine, the third-person switch, the head that turns with
## the airframe, the wheels found through the weld graph rather than by
## proximity. Every one of those is exactly as true of an aeroplane, and every
## one of them was expensive (read `chair.gd`'s header). A separate flight seat
## would have re-earned all of it and got at least one of them wrong.
##
## So a seat looks for `WingLink`s on the same weld root as well as `WheelLink`s,
## and **a machine with wings is an aircraft**: the prompt says FLY, and
##
##     W / S      nose down / nose up      (a stick: pull back to climb)
##     A / D      roll left / roll right, AND rudder with it — one lateral
##                input drives both the roll channel and the yaw channel, which
##                is how a coordinated turn is flown and means an aeroplane
##                needs no key the movement set does not already have
##     1..9       the throttle, and hoverball height: thrusters and hoverballs
##                are on the number-key bus exactly as they are on a cart
##     mouse      YOUR HEAD, not the stick. You are a pilot looking out of a
##                cockpit; the aeroplane is flown on the keys, and being able
##                to look at your own wing while you fly is the whole reason
##                the tufts and the tip streamers are drawn.
##     E/SPACE/ESC  get out — inherited from `EntityChair`, unchanged, and it
##                works at 40 m/s, which is a thing you should only do once.
##
## **THE WHEELS GO FREE WHEN THERE ARE WINGS.** A machine with both is an
## aeroplane with undercarriage, and W/S cannot mean "drive" and "pitch" at the
## same time. The wheels are simply not commanded, so they roll — which is what
## an undercarriage does. Taxiing is therefore something you do with the jet.
##
## `+axle` IS THE LEFT SIDE, and it is derived rather than assumed. A wheel's
## world axle is `world_axle()` and the direction it drives its mount is
## `axle x UP` (`drive_direction()`, whose derivation is in `wheel_link.gd`).
## The right-hand side of a body travelling along `f` with `UP` overhead is
## `f x UP` = `(axle x UP) x UP` = `-axle`. So a wheel sitting on the +axle side
## of the machine's centre line is on the driver's LEFT, and nothing here needs
## to know which way anybody bolted anything on.

## How much of the throttle's authority the steering may spend. Above 1.0 the
## inside side goes PAST zero and counter-rotates, which is what a zero-turn
## machine does at full lock.
##
## SWEPT, NOT CHOSEN, ON TWO MACHINES AND TWICE OVER.
## `tests/scenarios/vehicle_tune.gd` drives four seconds of W+D at each value, on
## the prefab buggy (344.68 kg, a 1.532 m track on a 1.300 m wheelbase) AND on
## the cart a player builds out of library parts with a seat block welded to it
## (413.95 kg, 1.41 m on 1.00 m) — because a gain tuned only on the machine that
## was DESIGNED to turn is a gain tuned on the easy case. Both samples, yaw in
## degrees and the radius of the circle the path actually drew, in metres:
##
##     STEER_GAIN   buggy: yaw / radius          built cart: yaw
##       0.65       156.4 / 5.32   88.6 / 7.58       (not run)
##       0.85       120.9 / 4.79   75.4 / 9.99      0.7      0.7
##       1.15       130.6 / 0.44  132.0 / 0.60     39.8     36.9    <- shipped
##       1.45       107.5 / 5.56  146.5 / 3.07      5.1    162.7
##
## **1.15 IS THE ONLY VALUE THAT TURNS BOTH MACHINES ON BOTH SAMPLES**, and it
## turns the buggy inside its own width — a half-metre circle — which is what
## lets this thing go up the building's 5 m interior ramps and turn round at the
## top. 0.85 fails the built cart at 0.7 deg BOTH times.
##
## And 1.45 is the cell that says loudest that this is a THRESHOLD system rather
## than a slope: the same value read 5.1 deg on one run and 162.7 on the next.
## That is the friction circle (`contraption_cart.gd`'s header has the
## inequality) — at -0.15 the inside side spends almost none of its grip budget
## along the tyre so nearly all of it is left for the lateral force that yaws the
## machine; at -0.45 both sides are driving hard in opposite directions and
## whether there is anything left to turn with depends on which tyre lets go
## first.
static var STEER_GAIN := 1.15
## ...and how much of it is available with the throttle SHUT, where the two
## sides counter-rotate and the machine pivots. Separate from the number above
## because a pivot is the one manoeuvre with no forward momentum to carry it.
##
## AND THE HONEST READING IS THAT THIS CONSTANT BARELY MATTERS. D alone for 3 s,
## both samples:
##
##     PIVOT_GAIN   yaw            centre wandered
##       0.45       148.7  151.8     4.61   2.11
##       0.62       154.3  155.8     2.75   5.33     <- shipped
##       0.85       203.1  115.8     3.40   5.21
##
## Every cell spins the machine most of the way round, and **the second column
## does not reproduce**: 0.62 was picked as the minimum of the first sample and
## the second sample has it as the worst of the three. A pivot is four tyres
## scrubbing sideways and where the centre ends up is chaotic — which is also why
## `vehicle.gd` asserts a pivot's travel as a RATIO against the distance the same
## three seconds of throttle covers in the same run, rather than as a number of
## metres. 0.62 stays because it is mid-range on both samples and neither sample
## gives a reason to prefer either end; anyone re-tuning it should sweep the YAW
## RATE they want and ignore the drift column.
static var PIVOT_GAIN := 0.62

## THE DEAD SPOT AT EXACTLY ZERO, AND WHY IT NEEDED CLOSING.
##
## `WheelLink` treats a command under 0.01 as "nobody is asking", and its brake
## torque there is `IDLE_BRAKE` — 19.8% of the drive — because a wheel nobody is
## driving must be able to coast and must let a parked machine fall asleep. That
## is right for a wheel and wrong for the INSIDE wheel of a turn, which is being
## asked for something very specific: hold still while the other side pulls
## round you. It is the difference between 39.6 N*m and 200.
##
## The sweep found it as a cliff rather than a slope: at `STEER_GAIN` exactly
## 1.00 the inside side lands on `throttle - steer` = 0.000, drops into the idle
## band, and the machine drove **13.84 m in a straight line with 0.1 deg of
## yaw** — a full lock doing nothing at all, between two neighbouring values that
## turned 100 and 130 degrees. So a side that is being STEERED is never handed a
## number inside the band; it gets the edge of it instead, which is a
## full-torque brake and is what "hold still" means.
const DEAD := 0.05

## Metres per second below which "which way is forward" is not a question the
## machine can answer, so A/D pivot instead of curving.
const CREEP := 0.4

## How often the wheel list is re-derived while somebody is sitting there, in
## seconds. Not every frame: it walks the constraint graph, and a machine does
## not grow a wheel between one frame and the next often enough to care.
const RESCAN := 0.4

## Which side of the machine a wheel has to be on to count as "a side" at all.
## A wheel bolted on the centre line is driven straight, not steered.
const SIDE_EPS := 0.08

# =====================================================================
#  THE ONE STATEMENT OF WHAT THE KEYS DO
# =====================================================================
## `freeplay_manual` caught the in-game manual lying in four places because the
## walkthrough had never been EXECUTED — nobody can find a false statement by
## reading it. The cockpit HUD is the same hazard with the volume turned up: a
## panel that says "S is nose up" is a second copy of `_fly()`, and the day
## somebody swaps the sign the panel goes on saying it.
##
## So these two tables ARE the controls. `_fly()` and `_physics_process()`
## compute their axes out of them through `_axis()` below, and `control_rows()`
## renders the same rows for `VehicleHud` — there is no second list to drift.
## Swap `pos` and `neg` on the pitch row and the aeroplane and the HUD both
## change together, which is the only way this stays honest.
##
## The ACTIONS are named, never keycodes: a player who has rebound their
## movement drives with the keys they rebound it to, and `KeyNames` turns an
## action into a word off the live InputMap.
const DRIVE_SCHEME := [
	{"axis": "throttle", "pos": "move_forward", "neg": "move_back",
	 "pos_text": "Drive forward", "neg_text": "Brake, then reverse"},
	{"axis": "steer", "pos": "move_right", "neg": "move_left",
	 "pos_text": "Steer right", "neg_text": "Steer left"},
]

## W/S ARE A STICK AND S IS UP. See THE COCKPIT in the header: a stick is pulled
## back to climb, which is the one place in this game where W is not "the way
## you are going", and it is why the prompt says FLY before you press anything.
const FLY_SCHEME := [
	{"axis": "pitch", "pos": "move_back", "neg": "move_forward",
	 "pos_text": "Nose up (a stick: pull back to climb)", "neg_text": "Nose down"},
	{"axis": "roll", "pos": "move_right", "neg": "move_left",
	 "pos_text": "Roll and rudder right", "neg_text": "Roll and rudder left"},
]


## One row of a scheme, read off the live input map as a number in [-1, 1].
static func _axis(row: Dictionary) -> float:
	return Input.get_action_strength(String(row["pos"])) \
			- Input.get_action_strength(String(row["neg"]))

var _wheels: Array[WheelLink] = []
var _wings: Array[WingLink] = []
var _since_scan := 0.0
## `prompt()` is asked on every rendered frame by `EntityInteract` for whatever
## is under the crosshair, and answering it means walking the constraint graph.
## Cached for `RESCAN` seconds, which is the same staleness the throttle itself
## tolerates.
var _prompt_wheels := 0
var _prompt_wings := 0
var _prompt_at := -1.0
var _was_third := false
var _yaw_prev := 0.0
var _excluded: Array[RigidBody3D] = []

## Live readouts, so a scenario measures what the machine was ASKED for rather
## than trusting that the code which asked ran.
var last_throttle := 0.0
var last_steer := 0.0
var last_left := 0.0
var last_right := 0.0
var last_pitch := 0.0
var last_roll := 0.0


func _ready() -> void:
	# EntityChair._ready() reads the three seat fields out of an ENTITY sidecar.
	# A seat welded to a player-built cart is an ordinary library prop and has
	# no entity sidecar at all, so the lookup is widened here rather than there.
	_body = get_parent() as RigidBody3D
	var m := _seat_meta()
	_seat = _v(m.get("seat_at", [0.0, 0.35, 0.0]), _seat)
	_dismount = _v(m.get("dismount", [0.9, -0.4, 0.3]), _dismount)
	_face = _v(m.get("face_dir", [0.0, 0.0, 1.0]), _face)
	set_process(false)
	set_physics_process(false)
	sat.connect(_on_sat)
	stood.connect(_on_stood)


## The sidecar this seat's geometry comes from: an entity's if it has one, the
## prop registry's otherwise. Both grammars are the same by design (see the
## header of `tool_entity.gd`), which is the whole reason this is three lines.
func _seat_meta() -> Dictionary:
	if _body == null:
		return {}
	var id := String(_body.get_meta("entity_id", ""))
	if id != "" and not ToolEntity.meta(id).is_empty():
		return ToolEntity.meta(id)
	var pid := String(_body.get_meta("prop_id", ""))
	var pm := Props.prop_meta(pid) if pid != "" else {}
	if pm.is_empty():
		return {}
	# A library prop's sidecar has `size` and `half_height` but no seat point,
	# because the props wave had no reason to publish one. DERIVE it from the
	# colliders rather than typing one in: the seat surface is the top of the
	# widest horizontal box that is not the backrest, which for the seat block
	# is its cushion. Everything here is read off the prop's own geometry, so a
	# re-run of the Blender script moves the seat with the cushion.
	var out := pm.duplicate(true)
	if not out.has("seat_at"):
		out["seat_at"] = _cushion_top(pm)
	if not out.has("dismount"):
		var s: Array = pm.get("size", [0.5, 0.8, 0.5])
		out["dismount"] = [float(s[0]) * 0.5 + 0.75,
				-float(pm.get("half_height", 0.4)), 0.0]
	if not out.has("face_dir"):
		out["face_dir"] = [0.0, 0.0, 1.0]
	return out


## The top face of the seat's cushion, in the prop's own space. The cushion is
## the box with the largest FOOTPRINT that is wider than it is tall — a
## backrest is a tall thin slab and a pedestal is narrower than the cushion it
## carries, so neither can win.
static func _cushion_top(pm: Dictionary) -> Array:
	var spec: Dictionary = pm.get("collision", {})
	var parts: Array = spec.get("parts", []) if String(spec.get("shape", "")) \
			== "compound" else [spec]
	var best := -1.0
	var out := [0.0, 0.0, 0.0]
	for p in parts:
		var part: Dictionary = p
		if String(part.get("shape", "")) != "box":
			continue
		var s: Array = part.get("size", [0.0, 0.0, 0.0])
		var w := float(s[0])
		var h := float(s[1])
		var d := float(s[2])
		if h >= minf(w, d):
			continue                       # a backrest, not something to sit on
		var area := w * d
		if area <= best:
			continue
		best = area
		var off: Array = part.get("offset", [0.0, 0.0, 0.0])
		out = [float(off[0]), float(off[1]) + h * 0.5, float(off[2])]
	return out


## THE MACHINE'S FOOTPRINT, NOT THE SEAT'S.
##
## `EntityChair` uses this to decide how far out to put you when you stand up,
## and for a chair the chair IS the obstacle. A seat welded onto a cart is not:
## the obstacle is the whole cart, and a dismount ring sized to a 0.5 m seat
## block would offer you four spots that are all on the deck. So a welded seat
## adds its distance to the group's root and that root's own half-diagonal. The
## capsule sweep in `_exit_point()` is still the authority — this only decides
## where it starts looking.
func _footprint() -> float:
	var f := 0.5
	var s: Variant = _seat_meta().get("size", null)
	if s is Array and (s as Array).size() == 3:
		var a: Array = s
		f = 0.5 * Vector2(float(a[0]), float(a[2])).length()
	var root := WeldLink.root_of(_body)
	if root != null and is_instance_valid(root) and root != _body:
		var pm: Variant = root.get_meta("prop_meta", null)
		if pm is Dictionary and (pm as Dictionary).has("size"):
			var rs: Array = (pm as Dictionary)["size"]
			f = maxf(f, 0.5 * Vector2(float(rs[0]), float(rs[2])).length()
					+ _body.global_position.distance_to(root.global_position))
	return f


# =====================================================================
#  the prompt
# =====================================================================
func prompt() -> String:
	if _rider != null:
		return "GET OUT"
	var now := float(Time.get_ticks_msec()) * 0.001
	if _prompt_at < 0.0 or now - _prompt_at > RESCAN:
		_prompt_at = now
		_prompt_wheels = _find_wheels().size()
		_prompt_wings = _find_wings().size()
	if _prompt_wings > 0:
		return "FLY"
	return "DRIVE" if _prompt_wheels > 0 else "SIT"


# =====================================================================
#  in and out
# =====================================================================
func _on_sat(who: Node) -> void:
	var p := who as Player
	_rescan()
	_since_scan = 0.0
	# THE WHEELS ARE SEPARATE BODIES FROM THE THING YOU ARE SITTING ON, and the
	# chair's exception only covers the seat. A dismount lands you two metres
	# clear of a machine whose tyres reach 0.77 m out, so this is belt and
	# braces rather than the fix — but a 345 kg vehicle rolling over the spot a
	# player is being put down on is exactly the class of accident the chair's
	# header is a monument to.
	if p != null:
		var solid: Array[RigidBody3D] = []
		for w in _wheels:
			solid.append(w.body_a as RigidBody3D)
		# ...AND THE WELD ROOT. `EntityChair` excuses the player from the body
		# the seat IS, which is right for a chair and not enough for a seat
		# welded into a machine: a welded member has no collision layer at all
		# (see `WeldLink._absorb`) and every collider in the assembly lives on
		# the root instead, so the chair's exception is against a body with
		# nothing to collide with.
		var root := WeldLink.root_of(_body)
		if root != null and root != _body:
			solid.append(root)
		for b in solid:
			if b != null and is_instance_valid(b):
				p.add_collision_exception_with(b)
				_excluded.append(b)
		# THIRD PERSON, AND THE JUSTIFICATION IS GEOMETRIC. In first person the
		# eye sits 0.75 m over a seat that is inside the machine's own frame, so
		# the entire front half of what you are driving is behind the near
		# plane: you would be steering a vehicle you cannot see the corners of.
		# The coupling to `player.gd` is two calls that already existed and no
		# new state — `is_third_person()` to remember, `toggle_view()` to
		# switch — because the third-person camera belongs to another wave.
		_was_third = p.is_third_person()
		if not _was_third:
			p.toggle_view()
		_yaw_prev = _machine_yaw()
	set_physics_process(true)


## THE MACHINE YOU ARE FLYING IS NOT A PROP THAT HAS HIT YOU, AND THAT IS FIXED
## AT SOURCE NOW — there is nothing left to do here.
##
## This file used to hold `_disarm_impact()`/`_rearm_impact()`: while anybody was
## in the seat, the player's impact hitbox stopped monitoring altogether. It was
## a seat-shaped patch over a reading in `PlayerImpact._on_hit()`, written
## because `scripts/player/*` belonged to another wave that morning, and it was
## wrong in two directions at once. It made a seated player INVULNERABLE — a
## crate thrown at a parked driver did nothing — and it did nothing at all for a
## plain `EntityChair` welded to a moving cart, which had the identical hole.
##
## `PlayerImpact` reads a blow as `mass * closing speed` against
## `EntityChair.seat_velocity()` now, and never against the machine's own bodies
## (`EntityChair.ride_bodies()`). The two functions this seat needed are on the
## chair, where an ordinary chair gets them too. See the headers of both files.


func _on_stood(who: Node) -> void:
	set_physics_process(false)
	# AND THE THROTTLE IS HELD AT ZERO FOR A MOMENT, not written once.
	#
	# `WheelLink.commanded()` prefers a pilot's number while it is fresh and
	# falls back to the number-key bus's after two frames of silence. Writing 0
	# once and then stopping means the wheel is back on the bus two frames after
	# a dismount, and everything in between — the exit teleport, the capsule
	# coming back, the weld root being re-read — happens in that window. A
	# machine you have just climbed out of must be asking for NOTHING while it
	# settles, and the cheapest way to say that is to keep saying it.
	_park_the_throttle(_wheels.duplicate())
	var p := who as Player
	if p != null and is_instance_valid(p):
		if p.is_third_person() != _was_third:
			p.toggle_view()
		_let_go_when_clear(p, _excluded.duplicate())
	_excluded.clear()
	last_throttle = 0.0
	last_steer = 0.0
	last_left = 0.0
	last_right = 0.0
	last_pitch = 0.0
	last_roll = 0.0


# =====================================================================
#  the wheels this seat commands
# =====================================================================
## Every powered wheel bolted to the same welded assembly as this seat.
##
## `WeldLink.root_of()` is the question, not "is it near me": a machine is one
## simulated body and the weld graph already knows which one. So a seat welded
## to a deck drives the wheels on the rails welded to the same deck, and a
## second cart parked alongside is not touched however close it is.
func _find_wheels() -> Array[WheelLink]:
	var out: Array[WheelLink] = []
	if _body == null or not is_instance_valid(_body) or not _body.is_inside_tree():
		return out
	var root := WeldLink.root_of(_body)
	for c in ToolConstraint.all(_body.get_tree()):
		var w := c as WheelLink
		if w == null or w.kind != WheelLink.KIND or not is_instance_valid(w):
			continue
		if w.body_b == null or not is_instance_valid(w.body_b):
			continue
		if WeldLink.root_of(w.body_b) == root:
			out.append(w)
	return out


func _find_wings() -> Array[WingLink]:
	var out: Array[WingLink] = []
	if _body == null or not is_instance_valid(_body) or not _body.is_inside_tree():
		return out
	var root := WeldLink.root_of(_body)
	for c in ToolConstraint.all(_body.get_tree()):
		var w := c as WingLink
		if w == null or w.kind != WingLink.KIND or not is_instance_valid(w):
			continue
		if w.body_b == null or not is_instance_valid(w.body_b):
			continue
		if WeldLink.root_of(w.body_b) == root:
			out.append(w)
	return out


func _rescan() -> void:
	_wheels = _find_wheels()
	_wings = _find_wings()


func wheels() -> Array[WheelLink]:
	return _wheels


func wings() -> Array[WingLink]:
	return _wings


## A machine with wings is flown, not driven. One question, asked in one place,
## so the prompt, the controls and every scenario agree about what this is.
func is_aircraft() -> bool:
	return not _wings.is_empty()


## THE PILOT'S OWN FRAME, which is what breaks the symmetry between a left wing
## and a right one (see `WingLink.set_pilot_axes`). `face_dir` comes out of the
## seat's sidecar and is authored in Blender, so "the pilot's right" is a real
## property of the seat rather than a guess off the airframe.
func seat_frame() -> Dictionary:
	var b: Basis = _body.global_basis if _body != null and is_instance_valid(_body) \
			else Basis.IDENTITY
	var fwd := (b * _face).normalized()
	var up := b.y.normalized()
	if absf(fwd.dot(up)) > 0.98:
		up = Vector3.UP
	var right := fwd.cross(up).normalized()
	up = right.cross(fwd).normalized()
	return {"forward": fwd, "up": up, "right": right}


## Which way the machine is pointing, from the wheels' own arithmetic rather
## than from an axis of the seat: the seat can be welded on sideways and the
## machine still goes where its wheels push it.
func machine_forward() -> Vector3:
	var f := Vector3.ZERO
	for w in _wheels:
		if is_instance_valid(w):
			f += w.drive_direction()
	if f.length() > 0.01:
		return f.normalized()
	if _body != null and is_instance_valid(_body):
		return (_body.global_basis * _face).normalized()
	return Vector3.FORWARD


func _machine_yaw() -> float:
	var f := machine_forward()
	return atan2(-f.x, -f.z)


## The signed side offset of a wheel: positive is the driver's LEFT. See the
## header for the derivation.
func side_of(w: WheelLink) -> float:
	if not is_instance_valid(w) or w.body_a == null or not is_instance_valid(w.body_a):
		return 0.0
	var root := WeldLink.root_of(_body)
	var centre: Vector3 = root.global_position if root != null \
			else _body.global_position
	return ((w.body_a as Node3D).global_position - centre).dot(w.world_axle())


# =====================================================================
#  the controls
# =====================================================================
## THE MOVEMENT KEYS, READ THROUGH THE INPUT MAP and not off raw keycodes, so a
## player who has rebound their movement drives with the keys they rebound it
## to. The player's own `_physics_process` is switched off while they are seated
## (that is how `EntityChair` seats anybody), so nothing else is reading them
## and there is no contest.
func _physics_process(delta: float) -> void:
	if _rider == null or not is_instance_valid(_rider):
		return
	_since_scan += delta
	if _since_scan >= RESCAN:
		_since_scan = 0.0
		_rescan()
	if _wings.is_empty() and _wheels.is_empty():
		return

	if not _wings.is_empty():
		_fly()
		return

	var throttle := _axis(DRIVE_SCHEME[0])
	var steer := _axis(DRIVE_SCHEME[1])
	# At a standstill A and D pivot; rolling, they curve. One number, chosen by
	# whether there is any forward motion to steer.
	var root := WeldLink.root_of(_body)
	var speed: float = root.linear_velocity.length() \
			if root != null and is_instance_valid(root) else 0.0
	var gain: float = STEER_GAIN if (absf(throttle) > 0.01 or speed > CREEP) \
			else PIVOT_GAIN
	var left := clampf(throttle + steer * gain, -1.0, 1.0)
	var right := clampf(throttle - steer * gain, -1.0, 1.0)
	if absf(steer) > 0.01:
		left = _no_dead(left)
		right = _no_dead(right)
	last_throttle = throttle
	last_steer = steer
	last_left = left
	last_right = right

	for w in _wheels:
		if not is_instance_valid(w):
			continue
		var s := side_of(w)
		if s > SIDE_EPS:
			w.set_pilot(left)
		elif s < -SIDE_EPS:
			w.set_pilot(right)
		else:
			w.set_pilot(throttle)


## THE STICK. W/S pitch, A/D roll AND rudder. See THE COCKPIT in the header.
##
## `move_back` is nose UP because the movement keys are being used as a stick
## and a stick is pulled back to climb — the one place in this game where W is
## not "the way you are going", and the reason the prompt says FLY rather than
## DRIVE before you ever press anything.
func _fly() -> void:
	var pitch_up := _axis(FLY_SCHEME[0])
	var lateral := _axis(FLY_SCHEME[1])
	last_pitch = pitch_up
	last_roll = lateral
	last_throttle = 0.0
	last_steer = lateral
	last_left = 0.0
	last_right = 0.0
	var f := seat_frame()
	for w in _wings:
		if is_instance_valid(w):
			w.set_pilot_axes(pitch_up, lateral, lateral,
					f["right"], f["up"], f["forward"])
	# An aeroplane's undercarriage rolls; it is not being driven. Said every
	# frame rather than once, for the reason `_on_stood()` gives.
	for wl in _wheels:
		if is_instance_valid(wl):
			wl.set_pilot(0.0)


## Hold every wheel at zero drive for a fifth of a second after the driver gets
## out. See `_on_stood()`.
func _park_the_throttle(ws: Array) -> void:
	for i in 12:
		for w in ws:
			if is_instance_valid(w):
				(w as WheelLink).set_pilot(0.0)
		await get_tree().physics_frame


## GIVE THE MACHINE ITS COLLISIONS BACK ONLY ONCE THE PLAYER IS PROVABLY CLEAR
## OF IT, which is the same discipline `EntityChair._make_solid_again()` applies
## to the seat and for the same measured reason.
##
## The chair holds ONE exception, against the body the seat is, and it drops it
## only after sweeping the player's capsule against that body for up to a second.
## This class adds three or five more — the four wheels and the weld root — and
## the first version dropped all of them in `_on_stood()`, synchronously, in the
## same frame as the teleport. `_release()` emits `stood` BEFORE the coroutine
## that hands the capsule its layer back has finished, so those exceptions came
## off while the player was still being put down. Measured on a seat welded to a
## player-built cart: **the cart left at 2.199 m/s**, against 0.035 m/s for the
## prefab buggy, whose exit point happens to be further from anything solid.
##
## So they come off the same way the chair's does: when a shape query says the
## capsule is not touching the machine any more, or after a second, whichever is
## first. A second is far longer than a dismount needs and short enough that
## nobody can walk somewhere and notice they can stand inside their own cart.
## ...AND FOR AT LEAST `MIN_HOLD` FRAMES WHATEVER THE QUERY SAYS. A shape query
## runs on the frame it is asked on; a solver resolves penetrations on the frame
## AFTER the capsule gets its layer back, and the two are not the same frame. A
## loop that breaks the instant a query says "clear" therefore drops the
## exception one physics frame after the dismount, which is exactly the window
## the chair's own header is a monument to.
const MIN_HOLD := 20

func _let_go_when_clear(p: Player, bodies: Array) -> void:
	for i in 60:
		await get_tree().physics_frame
		if not is_instance_valid(p):
			return
		if i >= MIN_HOLD and not _capsule_touches_any(p, bodies):
			break
	for b in bodies:
		if is_instance_valid(p) and b != null and is_instance_valid(b):
			p.remove_collision_exception_with(b)


static func _capsule_touches_any(p: Player, bodies: Array) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = Player.CAPSULE_RADIUS + 0.02
	shape.height = Player.CAPSULE_HEIGHT
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY,
			p.global_position + Vector3.UP * (Player.CAPSULE_HEIGHT * 0.5))
	q.exclude = [p.get_rid()]
	for hit in p.get_world_3d().direct_space_state.intersect_shape(q, 12):
		# COMPARED ONE AT A TIME RATHER THAN WITH `has()`, and that is a real fix
		# rather than a style change: `_excluded` is an `Array[RigidBody3D]`, its
		# `duplicate()` keeps the type, and asking a typed array whether it
		# contains the plaza's `StaticBody3D` makes Godot print
		#   "Attempted to use 'has' an object of type 'StaticBody3D' into a
		#    TypedArray, which does not inherit from 'RigidBody3D'"
		# on every dismount that happens near anything static. Two ERROR lines
		# per get-out, in a project whose scenarios count them.
		var what: Object = hit.get("collider")
		for b in bodies:
			if b != null and b == what:
				return true
	return false


## Push a steered side out of `WheelLink`'s idle band. See `DEAD` above.
static func _no_dead(v: float) -> float:
	if absf(v) > DEAD:
		return v
	return DEAD if v >= 0.0 else -DEAD


# =====================================================================
#  the ride
# =====================================================================
## `EntityChair._ride()` pins the player onto the seat every idle frame. A
## VEHICLE additionally has to take your HEAD with it when it turns, or a pivot
## leaves you looking at the side of your own machine. The yaw is applied as a
## DELTA on top of whatever the mouse has done, so looking around while driving
## still works exactly as it does in the chair.
func _ride() -> void:
	super()
	if _rider == null or not is_instance_valid(_rider):
		return
	var yaw_now := _machine_yaw()
	var d := wrapf(yaw_now - _yaw_prev, -PI, PI)
	_yaw_prev = yaw_now
	if absf(d) > 1e-6:
		_rider.set_look(_rider.yaw + d, _rider.pitch)


# =====================================================================
#  what the HUD says, read out of the machine rather than about it
# =====================================================================
## THE CONTROL SCHEME OF THE MACHINE YOU ARE ACTUALLY IN, as
## `{keys: String, text: String}` rows in the order a driver wants them.
##
## Every row comes from live state and nothing here is a copy:
##
##   * WHICH scheme is `is_aircraft()`, i.e. whether the weld graph carries any
##     `WingLink`s — the same question the prompt and `_physics_process()` ask;
##   * the KEYS are `KeyNames.first_key_for()` on the action the scheme names,
##     off the live InputMap;
##   * the WORDS are the scheme's own, and the scheme is what the controls
##     execute;
##   * A/D says PIVOT or STEER depending on `speed > CREEP`, which is the
##     literal branch `_physics_process()` takes this frame — so the panel is
##     telling you what the keys are doing now and not what they usually do;
##   * the number keys are read out of the live `ToolBindings` bus, and the row
##     is simply absent when nothing is bound to one.
func control_rows() -> Array:
	var out: Array = []
	var flying := is_aircraft()
	var rows: Array = FLY_SCHEME if flying else DRIVE_SCHEME
	for i in rows.size():
		var r: Dictionary = rows[i]
		var pos_text := String(r["pos_text"])
		var neg_text := String(r["neg_text"])
		# THE LIVE BRANCH. A stopped machine pivots on the spot and a rolling one
		# curves; `_physics_process()` chooses between `PIVOT_GAIN` and
		# `STEER_GAIN` on exactly this test, so the words follow it.
		if not flying and String(r["axis"]) == "steer" and not pivoting():
			pos_text = "Steer right"
			neg_text = "Steer left"
		elif not flying and String(r["axis"]) == "steer":
			pos_text = "Pivot right on the spot"
			neg_text = "Pivot left on the spot"
		out.append({"keys": KeyNames.first_key_for(String(r["pos"])), "text": pos_text})
		out.append({"keys": KeyNames.first_key_for(String(r["neg"])), "text": neg_text})
	var bound := bound_slots()
	if not bound.is_empty():
		out.append({"keys": bound_keys(bound), "text": bound_text(bound)})
	out.append({"keys": "Mouse", "text": "Look around — the machine is on the keys"})
	return out


## Is A/D a pivot right now, or a curve? The same expression `_physics_process()`
## uses to pick the gain, asked as a question so the HUD cannot answer it
## differently from the machine.
func pivoting() -> bool:
	if is_aircraft():
		return false
	var root := WeldLink.root_of(_body)
	var speed: float = root.linear_velocity.length() \
			if root != null and is_instance_valid(root) else 0.0
	var throttle := _axis(DRIVE_SCHEME[0])
	return not (absf(throttle) > 0.01 or speed > CREEP)


## WHAT THE SEAT ITSELF IS DRIVING, AND THEREFORE WHAT THE NUMBER KEYS ARE NOT.
##
## FOUND BY READING A COCKPIT FRAME, which is the only way it could have been:
## the first version of this row read the `ToolBindings` bus and reported
## "1..4  Hold for 4 wheels  4 wheels rev" to a seated driver — and it is FALSE
## while anybody is in the seat. `_physics_process()` calls `w.set_pilot()` on
## every wheel on EVERY frame (and `_fly()` writes 0 to them on every frame),
## and `WheelLink.commanded()` prefers a fresh pilot number over the bus. So the
## number keys cannot move a wheel that a seat is commanding, in either mode,
## and a panel that offers them is offering a control that does nothing.
##
## Wings are here for the same reason: `_fly()` writes all three axes to every
## `WingLink` every frame, so a wing bound to a key is a wing the stick owns.
## Everything else — thrusters, hoverballs, charges, buttons — really is on the
## number keys while you sit there, which is what the row is for.
const SEAT_OWNED := ["wheel", "wheel_rev", "wing", "wing_rev"]


## Which number-key slots have anything on them that this seat is NOT already
## driving, off the live bus. Empty when there is nothing, which is why a bare
## buggy gets no row at all.
func bound_slots() -> Array:
	var out: Array = []
	if _body == null or not is_instance_valid(_body) or not _body.is_inside_tree():
		return out
	var bus := ToolBindings.find(_body)
	if bus == null:
		return out
	var map := bus.slot_map()
	var keys: Array = map.keys()
	keys.sort()
	for k in keys:
		var per: Dictionary = map.get(int(k), {})
		for kind in per:
			if not SEAT_OWNED.has(String(kind)):
				out.append(int(k))
				break
	return out


static func bound_keys(slots: Array) -> String:
	if slots.is_empty():
		return ""
	if slots.size() == 1:
		return str(int(slots[0]))
	return "%d..%d" % [int(slots[0]), int(slots[slots.size() - 1])]


## What is actually on those keys, named by the bus rather than guessed: a
## thruster is the throttle and a hoverball is the height, and a machine with
## neither does not get the row at all.
func bound_text(slots: Array) -> String:
	var bus := ToolBindings.find(_body)
	if bus == null:
		return ""
	var map := bus.slot_map()
	var kinds: Dictionary = {}
	for s in slots:
		var per: Dictionary = map.get(int(s), {})
		for k in per:
			if SEAT_OWNED.has(String(k)):
				continue                   # the seat is driving it. See SEAT_OWNED.
			kinds[k] = int(kinds.get(k, 0)) + int(per[k])
	if kinds.is_empty():
		return ""
	# NAMED THE WAY THE BINDINGS PANEL NAMES THEM, out of `BindHud`'s own table
	# and its own formatter — a second wording for the same nine kinds is how
	# the top-left panel and this one start disagreeing about what is on key 1.
	return "Hold for " + BindHud._row_text(kinds)


## The pilot's own live numbers, for the instrument line. Ground speed and
## height above whatever is under the machine — both read off the body the seat
## is welded into, not off anything this file remembers.
func readout() -> Dictionary:
	var root := WeldLink.root_of(_body)
	if root == null or not is_instance_valid(root):
		return {}
	var v := root.linear_velocity
	var here := root.global_position
	var q := PhysicsRayQueryParameters3D.create(here, here + Vector3.DOWN * 400.0)
	q.exclude = [root.get_rid()]
	q.collide_with_areas = false
	var hit := root.get_world_3d().direct_space_state.intersect_ray(q)
	var agl := -1.0
	if not hit.is_empty():
		agl = here.y - float((hit["position"] as Vector3).y)
	return {
		"speed": v.length(),
		"ground_speed": Vector2(v.x, v.z).length(),
		"climb": v.y,
		"agl": agl,
		"aircraft": is_aircraft(),
		"wheels": _wheels.size(),
		"wings": _wings.size(),
	}
