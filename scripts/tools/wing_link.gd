extends ToolConstraint
class_name WingLink

## A WING BOLTED TO A PROP — the aerofoil, the stall, and its seat on the
## number-key bus and in the pilot's hands.
##
## `body_a` is the wing entity, `body_b` is the prop it was placed on.
##
## ---------------------------------------------------------------------------
## IT IS WELDED, FOR THE SAME THREE REASONS THE THRUSTER IS
## ---------------------------------------------------------------------------
## `WeldLink.weld()` merges the panel into the prop's group, so the lift is
## applied to `WeldLink.root_of()` — the body the solver actually simulates —
## AT THE WING'S OWN POSITION. Nothing had to be written to make a tailplane
## three metres behind the centre of mass a pitching moment; that is what
## applying a force at an offset means. A wing whose weld is broken by dynamite
## becomes a loose panel that autorotates away on its own, because `root_of()`
## then returns the panel itself.
##
## The pose is cached in the ROOT's frame and recomposed from the root's live
## transform every physics step, never read off the wing node — a welded
## member's node is driven by a `RemoteTransform3D` and is one step stale, which
## on a rotor at 20 rad/s is 19 degrees of angle-of-attack error per frame.
## `thruster_link.gd`'s header has the long version.
##
## ---------------------------------------------------------------------------
## THE AERODYNAMIC MODEL, AND EVERY CONSTANT IN IT
## ---------------------------------------------------------------------------
## Strip theory on one panel. Per physics step, for a wing at world point `p`:
##
##   1. **The wind it feels.** `w = v_root + omega x (p - root)` — the velocity
##      of the AIRFRAME at the wing's own position, so a wing on a spinning body
##      sees blade speed and a wing on a yawing aeroplane sees the yaw. Air is
##      still; there is no wind field.
##   2. **Spanwise flow is thrown away.** `w_p = w - (w . s) s`, where `s` is
##      the span axis. Flow ALONG a wing does no work on it (this is what makes
##      a sideslipping aeroplane lose lift rather than gain it), and `V = |w_p|`
##      is the only airspeed that appears anywhere below.
##   3. **Angle of attack from the NORMAL, never from a chord ray:**
##
##          alpha = -asin(w_hat . n)        n = the wing's local +Y
##
##      This is the single decision that makes a left wing and a right wing
##      behave identically. `place_tool.gd` pins the roll of a placement to
##      world up, so the two panels' bases are MIRRORS of each other and their
##      chord axes point in opposite directions along the machine — any formula
##      that names a leading edge gets one of the two backwards and the
##      aeroplane rolls off on the runway. `n` is world-up-ish on both (see
##      `_place_frame()` in `wing_tool.gd`), so both panels agree about which
##      way is "up" and therefore about the sign of alpha. The model of the
##      section is symmetric to match (see `tools/blender/tool_wing.py`), which
##      is exactly what a real tailplane, fin or aerobatic wing has.
##   4. **Incidence and control are added to the ANGLE, not to the geometry:**
##      `alpha_eff = alpha + incidence + authority * command`. Lift stays
##      perpendicular to the relative wind either way, which is what lift is.
##   5. **Lift and drag coefficients**, with a stall. The linear region is
##      finite-wing thin-aerofoil theory,
##
##          CL_alpha = 2*PI*AR / (AR + 2)        AR = span^2 / area = 3.05
##                   = 3.79 per radian
##
##      blended by a sigmoid into a flat plate past the stall angle — the
##      standard Beard & McLain formulation:
##
##          sigma = 1 / (1 + exp(-BLEND*(|alpha| - STALL)))
##          Cl    = (1-sigma)*CL_alpha*alpha + sigma*2*sign(a)*sin^2|a|*cos|a|
##          Cd    = CD0 + (1-sigma)*Cl^2/(PI*e*AR) + sigma*2*sin^2(alpha)
##
##      With STALL = 14 deg and BLEND = 30 that curve peaks at **Cl 0.610 at
##      11.8 deg** and is down to 0.519 by 14 deg and 0.243 by 20 — so a wing
##      pulled past the stall really does lose most of its lift and gain a great
##      deal of drag, and it recovers when the nose comes down. At 90 degrees it
##      is a barn door: Cl 0, Cd 2.0.
##   6. **The force is applied at the wing's centre, not at its quarter chord.**
##      A symmetric panel's centre of pressure sits at about a quarter chord, so
##      applying at the centroid gives up a small nose-down moment of the
##      PANEL's own — about 0.26 m of arm. The moment that decides whether an
##      aeroplane is stable in pitch is the tail's, which is metres. Paying 0.26
##      m to avoid a term that has to flip sign as the panel passes through zero
##      airspeed (the quarter chord is a quarter chord FROM THE LEADING EDGE,
##      and a symmetric panel's leading edge is whichever end is into the wind)
##      is the right trade.
##
## ---------------------------------------------------------------------------
## AIR IS 1.225 kg/m^3 — REAL AIR — AND THE WING WAS SIZED AGAINST THE LIBRARY
## RATHER THAN THE OTHER WAY ROUND
## ---------------------------------------------------------------------------
## The temptation with a physics sandbox is to thicken the atmosphere until
## whatever you built flies. That would have made every number here a lie about
## a real quantity, and it would have hidden the interesting failure: this
## library's props are DENSE (steel is 2400 kg/m^3) and a wing has to be big and
## light to lift one. So the air stayed real and `tool_wing.py` was sized until
## the aeroplane the library can build takes off inside the plaza:
##
##     prop_beam_box_metal fuselage          32.89 kg
##     2 x tool_wing                         28.79
##     1 x tool_wing (tailplane)             14.40
##     tool_thruster                          6.79
##     prop_seat_block_plastic               26.29
##                                          ------
##                                          109.16 kg = 1070 N
##
##     two panels, 6.72 m^2, Cl 0.512 at 8 deg  ->  V_takeoff = 22.5 m/s
##     1200 N of default jet on 109 kg          ->  ~8 m/s^2, i.e. ~32 m of run
##
## Both halves of that are measured in `tests/scenarios/contraption_plane.gd`
## rather than asserted here, and both are RATIOS against constants that belong
## to other tools (`ThrusterLink.POWER_DEFAULT`, the props' masses), so making a
## wing heavier or a jet weaker re-checks this rather than silently grounding
## the aeroplane.

const KIND := "wing"

# ------------------------------------------------------------- the model ----
## Sea level, 15 degrees C. See the section above: this is real air and the
## WING was sized against it, not the reverse.
const AIR_DENSITY := 1.225
## Where the lift curve departs from linear, degrees. 14 puts peak Cl at 11.8
## deg, which is a normal light-aerofoil stall and — with the default 5 deg of
## incidence — leaves a pilot 7 degrees of pull before the wing lets go.
## A `static var` and not a `const` so that `contraption_plane` can switch the
## stall model OFF in run and show that what limits lift past 14 degrees is this
## model rather than a clamp somewhere else. Nothing shipped writes it.
static var STALL_DEG := 14.0
## How abruptly the linear region hands over to the flat plate, per radian.
## 30 makes the handover take about 8 degrees, so a stall is a definite event
## with a definite edge rather than a slow sag, and is still smooth enough that
## a solver never sees a step in the force.
const BLEND := 30.0
## Profile drag of a clean moulded panel. Real light-aircraft sections run
## 0.008..0.02; the wing has four raised rib caps on it.
const CD0 := 0.015
## Oswald span efficiency. 0.85 is the textbook value for a rectangular
## planform, which is exactly what this panel is.
const OSWALD := 0.85
## Below this airspeed nothing is applied at all. Not a tolerance: it is what
## lets a parked aeroplane's contact island fall asleep, and it keeps `alpha`
## (an `asin` of a normalised vector) from being computed off numerical noise.
const MIN_AIRSPEED := 0.6

# ------------------------------------------------------------- settings ----
const INCIDENCE_MIN := -12.0
const INCIDENCE_MAX := 12.0
const INCIDENCE_STEP := 1.0
## THE DEFAULT IS THE ANGLE THAT GETS THE LIBRARY'S AEROPLANE OFF THE GROUND.
##
## A symmetric wing at zero incidence makes zero lift, so a panel bolted flat
## onto a flat fuselage would need the whole machine to rotate nose-up before it
## ever flew — and a fuselage lying on the plaza has nothing to rotate about.
## 5 degrees of rigging incidence is what a real wing is set at for the same
## reason (a Cessna's is 1.5, but a Cessna is not made of steel), and it puts
## the takeoff run inside the plaza. It is under half the stall angle, so an
## aeroplane trimmed at 5 still has 7 degrees of pull in hand before the wing
## lets go — which is what makes the stall something you can reach on purpose
## rather than something that happens on rotation.
const INCIDENCE_DEFAULT := 5.0

const AUTHORITY_MIN := 0.0
const AUTHORITY_MAX := 30.0
const AUTHORITY_STEP := 2.0
## Degrees of extra angle at full control input. 12 is enough that an elevator
## can take the tail from -12 to +12 — 24 degrees of swing, which past the
## 14 degree stall angle means a pilot can deliberately stall the TAIL, which is
## how you make a machine that will not recover. It is also small enough that
## full deflection on a main wing does not instantly stall it from 5 degrees of
## rig (5 + 12 = 17, past the stall but on the shoulder of the curve, not off
## the back of it).
const AUTHORITY_DEFAULT := 12.0

## What a wing answers to. `fixed` is a main wing; the other three are
## all-moving surfaces — a stabilator, an elevon, a rudder.
enum { CH_FIXED = 0, CH_PITCH = 1, CH_ROLL = 2, CH_YAW = 3 }
const CHANNELS := ["fixed", "pitch", "roll", "yaw"]

## Metres of moment arm under which a surface is not a control surface at all —
## a panel this close to the centre of mass would need an implausible force to
## turn the machine and would mostly just add or remove lift. 0.15 m is under
## the chord of one panel.
const MIN_ARM := 0.15

## How fast a surface swings, degrees per second. NOT instant: a step change in
## a force on an airframe is a kick the solver eats in one frame, and a control
## surface that snaps to full deflection makes an aeroplane that is impossible
## to fly smoothly. 220 deg/s crosses the whole +-12 range in 0.11 s, which is
## about what a real cable-operated elevator does.
const SLEW := 220.0

# --------------------------------------------------------------- readouts ---
var incidence := INCIDENCE_DEFAULT     ## degrees, rigged into the angle
var authority := AUTHORITY_DEFAULT     ## degrees at full control input
var channel := CH_FIXED
var slot := 0                          ## number key, 0 = not on the bus
var slot_back := 0

var _weld: WeldLink
var _bus: ToolBindings
var _root: RigidBody3D
var _local := Transform3D.IDENTITY     ## the wing's pose in the root's frame
var _up_local := Vector3.UP            ## world UP at build, in the root's frame
var _fwd_local := Vector3.FORWARD      ## the machine's forward at build, ditto
var _area := 3.36
var _span := 3.2
var _chord := 1.05
var _ar := 3.05
var _tip_local := Vector3(1.6, 0.0, 0.0)
var _fx: WingFx

var _drive := 0.0                      ## the bus's number, -1..+1
var _deflect := 0.0                    ## degrees, slewed — what is applied
var _target := 0.0                     ## degrees, commanded

## WHOEVER IS SITTING IN THE MACHINE WINS, FOR AS LONG AS THEY KEEP ASKING.
## The same contract `WheelLink` uses and for the same reason: the bindings bus
## writes `set_drive()` on every physics frame, so a pilot cannot overrule it by
## writing the same field. `SeatDrive` writes `_pilot` with a stamp and this
## class prefers it while it is fresh.
var _pilot := 0.0
var _pilot_frame := -1000

## Live aerodynamic state, for the HUD, the effect and the scenarios. Every one
## of these is what was ACTUALLY applied on the last physics step.
var last_alpha := 0.0                  ## radians, after incidence and control
var last_alpha_geom := 0.0             ## radians, the airframe's own angle
var last_v := 0.0                      ## m/s, perpendicular to the span
var last_cl := 0.0
var last_cd := 0.0
var last_sigma := 0.0                  ## 0 attached .. 1 fully separated
var last_lift := 0.0                   ## newtons
var last_drag := 0.0
var last_flow := Vector3.ZERO          ## unit, the way the panel is travelling


# =====================================================================
#  the coefficients — static, so a scenario can plot the curve without flying
# =====================================================================
## The stall blend: 0 while the flow is attached, 1 once it has separated.
static func separation(alpha: float) -> float:
	return 1.0 / (1.0 + exp(-BLEND * (absf(alpha) - deg_to_rad(STALL_DEG))))

## Finite-wing lift-curve slope, per radian, from the aspect ratio.
static func cl_alpha(ar: float) -> float:
	return TAU * ar / (ar + 2.0)

## THE POST-STALL FLAT PLATE GETS THE SAME FINITE-WING CORRECTION THE SLOPE
## DOES, AND IT HAS TO. The 2D plate — `Cl = 2 sin^2 a cos a`, `Cd = 2 sin^2 a`
## — peaks at **0.770 at 54.7 degrees**, which on a panel of aspect ratio 3 is
## HIGHER than the 0.610 the attached wing reaches at its stall. Blended in
## un-corrected it makes a "stall" that a player can fly straight through and
## out the other side into MORE lift, which is the opposite of the thing this
## model exists to teach. `cl_alpha` already discounts the 2D slope by
## `AR/(AR+2)` for exactly the reason a stalled plate needs it — the flow
## escapes round the tips — so the same factor is applied here rather than a new
## fudge being invented. It puts the post-stall bump at **0.465**, below the
## attached peak, and it puts `Cd` at 90 degrees at **1.223**, which is the
## textbook figure for a flat plate of this aspect ratio (the 2D value is 2.0
## and only a plate of infinite span reaches it).
static func plate_gain(ar: float) -> float:
	return ar / (ar + 2.0)

static func cl_of(alpha: float, ar: float) -> float:
	var s := separation(alpha)
	var a := absf(alpha)
	var plate := plate_gain(ar) * 2.0 * signf(alpha) * sin(a) * sin(a) * cos(a)
	return (1.0 - s) * cl_alpha(ar) * alpha + s * plate

static func cd_of(alpha: float, ar: float) -> float:
	var s := separation(alpha)
	var lin := cl_alpha(ar) * alpha
	var induced := lin * lin / (PI * OSWALD * ar)
	var plate := plate_gain(ar) * 2.0 * sin(alpha) * sin(alpha)
	return CD0 + (1.0 - s) * induced + s * plate


# =====================================================================
#  construction
# =====================================================================
static func mount(wing: RigidBody3D, prop: RigidBody3D, host: Node,
		deg: float, auth: float, chan: int, key: int, key_back: int,
		forward: Vector3 = Vector3.ZERO) -> WingLink:
	if wing == null or prop == null or wing == prop:
		return null
	if not is_instance_valid(wing) or not is_instance_valid(prop):
		return null
	var l := WingLink.new()
	l.kind = KIND
	l.name = "wing_link"
	l.incidence = clampf(deg, INCIDENCE_MIN, INCIDENCE_MAX)
	l.authority = clampf(auth, AUTHORITY_MIN, AUTHORITY_MAX)
	l.channel = clampi(chan, CH_FIXED, CH_YAW)
	l.slot = clampi(key, 0, ToolBindings.SLOTS)
	l.slot_back = clampi(key_back, 0, ToolBindings.SLOTS)
	l._fwd_world_at_build = forward
	l.attach(wing, prop, host)
	return l

## Handed in by `WingTool` from `machine_forward()` — the same answer the
## placement used, so the panel and the machine agree about which way it flies.
var _fwd_world_at_build := Vector3.ZERO


func _build() -> void:
	var w := body_a as RigidBody3D
	if w == null or body_b == null:
		break_now()
		return
	var id := ToolEntity.id_of(w)
	_area = ToolEntity.num(id, "area", 3.36)
	_span = ToolEntity.num(id, "span", 3.2)
	_chord = ToolEntity.num(id, "chord", 1.05)
	_ar = (_span * _span) / maxf(_area, 0.01)
	_tip_local = ToolEntity.point(id, "tip_local", Vector3(1.6, 0.0, 0.0))
	# A PANEL MUST NOT BE DAMPED LIKE A CRATE. See `_undamp()` — and note the
	# MODE, without which a zero is only half a zero.
	w.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	w.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	w.linear_damp = 0.0
	w.angular_damp = 0.0

	_weld = WeldLink.weld(w, body_b as RigidBody3D, self)
	if _weld == null:
		break_now()
		return
	_recache()
	_undamp()

	_fx = WingFx.new()
	_fx.name = "flow"
	w.add_child(_fx)

	if slot >= 1 or slot_back >= 1:
		_bus = ToolBindings.bus(self)
		if _bus != null:
			_bus.bind(self)


func _unwind() -> void:
	_redamp()
	if _bus != null and is_instance_valid(_bus):
		_bus.unbind(self)
	if _weld != null and is_instance_valid(_weld):
		_weld.break_now()
	if body_a != null and is_instance_valid(body_a) and not body_a.is_queued_for_deletion():
		body_a.queue_free()


## Re-derive the wing's pose in whatever body the solver now simulates for it.
func _recache() -> void:
	var was := _root
	_root = WeldLink.root_of(body_a)
	# A re-root must hand the OLD body its damping back, or a prop that was
	# briefly part of an aeroplane stops behaving like a prop for ever.
	if was != null and was != _root:
		_redamp_body(was)
	if _root == null or not is_instance_valid(_root):
		return
	var inv := _root.global_transform.affine_inverse()
	_local = inv * (body_a as Node3D).global_transform
	# World UP at the moment of the re-root, kept in the root's frame. This is
	# how a wing knows which way is up on an aeroplane that is upside down: it
	# is the airframe's up, not the world's, and pulling back while inverted
	# therefore takes you toward the ground, which is correct.
	_up_local = inv.basis * Vector3.UP
	# The machine's forward, kept the same way. It is what tells a surface
	# whether it is a TAIL or a CANARD, which decides which way it has to push
	# (see `set_pilot_axes`), and the number-key path has no pilot to ask.
	_undamp()
	if _fwd_world_at_build.length() > 0.01:
		_fwd_local = (inv.basis * _fwd_world_at_build).normalized()
	elif _fwd_local.length() < 0.01:
		_fwd_local = Vector3.FORWARD


## AN AEROPLANE MUST NOT BE DAMPED LIKE A CRATE, AND THIS IS THE BIGGEST SINGLE
## THING THAT WAS WRONG WITH THE FIRST ONE.
##
## `Props.spawn()` gives every prop `linear_damp = 0.1` and `angular_damp = 0.5`
## — deliberately, and for a good reason that has nothing to do with flying:
## `prop_registry.gd`'s comment says it is there so a settled pile of thin props
## stops ringing. On a body the player has turned into an aircraft it is two
## invisible forces that nothing in the game draws or explains:
##
##   * **a second, un-modelled drag term.** Godot's linear damp removes
##     `damp * v` metres per second of velocity per second, so at 20 m/s it is
##     2 m/s^2 — on a 108 kg aeroplane, **216 N**, against the ~310 N of belly
##     friction and aerodynamic drag the takeoff run is actually fighting. It
##     was worth about 40% of the acceleration: the measured roll was 5.1 m/s^2
##     where the forces account for 8.2.
##   * **a fake pitch damper.** `angular_damp = 0.5` halves any rotation rate in
##     1.4 seconds, which is exactly the timescale an elevator works on. The
##     tool was fighting a stabiliser nobody could see, and the machine felt
##     stodgy in a way no aerodynamic constant would have fixed.
##
## Neither belongs on an aircraft: this class computes the drag and the pitch
## damping FROM THE AEROFOIL, which is the whole point of it. So the weld root
## is undamped for as long as a wing is bolted to it, its original values are
## kept on the body itself, and the LAST wing to leave puts them back — so a
## crate that was briefly an aeroplane stacks like a crate again.
## ...AND `linear_damp = 0.0` DOES NOT MEAN ZERO. THIS COST AN AEROPLANE A
## GLIDE RATIO OF 8.6 : 1 AND GOT 3.0 : 1 INSTEAD.
##
## `RigidBody3D.linear_damp_mode` defaults to `DAMP_MODE_COMBINE`, and what it
## combines the body's number with is the SPACE's — `physics/3d/default_linear_damp`,
## which Godot ships at **0.1** and this project has never overridden. So
## writing 0.0 into `linear_damp` took the airframe from 0.2 to 0.1 and left
## half the invisible drag exactly where it was.
##
## What that is worth, measured on the glider: at its 18.6 m/s best-glide speed
## a damp of 0.1 removes 1.86 m/s of speed per second, which on a 118.55 kg
## aeroplane is **220 N** — against **120 N** of real aerodynamic drag from all
## five panels put together. The machine was flying with two-thirds of its drag
## coming from a project setting for settling crate piles, and it read
## **3.02 : 1** against a polar that says 8.6 : 1. Nothing about the aerofoil
## was wrong; the force was being applied by the engine, behind the model.
##
## `DAMP_MODE_REPLACE` is what makes the zero a zero. Both modes are saved and
## handed back with the values, so a crate that was briefly an aeroplane is
## returned exactly as it was found.
const META_LIN := "wing_prev_linear_damp"
const META_ANG := "wing_prev_angular_damp"
const META_LIN_MODE := "wing_prev_linear_damp_mode"
const META_ANG_MODE := "wing_prev_angular_damp_mode"

func _undamp() -> void:
	if _root == null or not is_instance_valid(_root):
		return
	if not _root.has_meta(META_LIN):
		_root.set_meta(META_LIN, _root.linear_damp)
		_root.set_meta(META_ANG, _root.angular_damp)
		_root.set_meta(META_LIN_MODE, int(_root.linear_damp_mode))
		_root.set_meta(META_ANG_MODE, int(_root.angular_damp_mode))
	_root.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	_root.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	_root.linear_damp = 0.0
	_root.angular_damp = 0.0


func _redamp() -> void:
	_redamp_body(_root)


func _redamp_body(b: RigidBody3D) -> void:
	if b == null or not is_instance_valid(b) or not is_inside_tree():
		return
	# Anyone else still flying this thing?
	for c in get_tree().get_nodes_in_group(ToolConstraint.GROUP):
		var wl := c as WingLink
		if wl != null and wl != self and is_instance_valid(wl) \
				and not wl.is_queued_for_deletion() and wl.driven_body() == b:
			return
	if b.has_meta(META_LIN):
		b.linear_damp = float(b.get_meta(META_LIN))
		b.angular_damp = float(b.get_meta(META_ANG))
		if b.has_meta(META_LIN_MODE):
			b.linear_damp_mode = int(b.get_meta(META_LIN_MODE)) as RigidBody3D.DampMode
			b.angular_damp_mode = int(b.get_meta(META_ANG_MODE)) as RigidBody3D.DampMode
			b.remove_meta(META_LIN_MODE)
			b.remove_meta(META_ANG_MODE)
		b.remove_meta(META_LIN)
		b.remove_meta(META_ANG)


# =====================================================================
#  the binding contract (see tool_bindings.gd)
# =====================================================================
func bind_key() -> int:
	return slot

func bind_key_back() -> int:
	return slot_back

func bind_kind() -> String:
	return "wing"

func set_drive(v: float) -> void:
	_drive = clampf(v, -1.0, 1.0)

func set_slot(s: int, back: int = -1) -> void:
	slot = clampi(s, 0, ToolBindings.SLOTS)
	if back >= 0:
		slot_back = clampi(back, 0, ToolBindings.SLOTS)
	if _bus == null and (slot >= 1 or slot_back >= 1):
		_bus = ToolBindings.bus(self)
		if _bus != null:
			_bus.bind(self)
	if _bus != null and is_instance_valid(_bus):
		_bus.slots_changed.emit()


# =====================================================================
#  the pilot
# =====================================================================
## Called by `SeatDrive` on every physics frame somebody is flying this thing.
##
## THE THREE AXES ARRIVE WITH THE PILOT'S OWN FRAME, and that is the whole
## reason roll works: a left wing and a right wing are mirror images of each
## other and there is no way to tell them apart FROM THE PAIR — the asymmetry
## has to come from outside, and the person in the seat is the outside.
##
## WHICH WAY A SURFACE HAS TO PUSH IS DERIVED FROM WHERE IT IS, not from what
## the player called it, and that is what makes a canard work without a canard
## being a feature. Take the moment of this panel's lift about the machine's
## centre of mass, with `arm` its distance forward of that point and `lat` its
## distance to the right:
##
##     nose-up moment    =  arm * L        -> a TAIL (arm < 0) pitches the nose
##                                            up by lifting DOWNWARD, a canard
##                                            (arm > 0) by lifting up
##     nose-right moment = -arm * L        -> for a fin, whose lift is sideways
##     roll-right moment = -lat * L        -> the right wing drops by making
##                                            LESS lift, which is what an
##                                            aileron does
##
## so each channel is `input * sign(arm or -lat) * sign(n . the axis it acts
## along)`. Bolt the tailplane on the nose and it is a canard and it still flies;
## bolt a panel on the centre line and it is not an aileron and is given nothing.
func set_pilot_axes(pitch_up: float, roll_right: float, yaw_right: float,
		seat_right: Vector3, seat_up: Vector3, seat_fwd: Vector3) -> void:
	var v := 0.0
	match channel:
		CH_PITCH:
			v = pitch_up
		CH_ROLL:
			v = roll_right
		CH_YAW:
			v = yaw_right
		_:
			# A FIXED PANEL IS NOT ON THE STICK, SO THE STICK DOES NOT CLAIM IT.
			# `commanded()` prefers a fresh pilot number over the bus's, so
			# stamping a zero here silenced a flap somebody had deliberately put
			# on a number key for as long as anybody was in the seat — the jet
			# on key 1 kept working and the flap on key 2 did not, which is not a
			# rule anybody could have guessed. The claim is now made on whether
			# the stick has anything to SAY to this panel, not on what it is
			# saying this frame, so a centred stick does not hand the surface
			# back to the bus mid-flight.
			return
	var sgn := axis_sign(seat_right, seat_up, seat_fwd)
	if sgn == 0.0:
		# On the centre line, or too close to it to turn the machine: the stick
		# has no authority here either. Same argument, same answer.
		return
	_pilot = clampf(v * sgn, -1.0, 1.0)
	_pilot_frame = Engine.get_physics_frames()


## +1, -1 or 0: which way this panel has to deflect for a POSITIVE command on
## its channel, in the frame it is given.
##
## Positive means the obvious thing in each case — nose up, roll right, yaw
## right — and the arithmetic that gets there is the moment of this panel's lift
## about the machine's centre of mass, with `arm` its distance FORWARD of that
## point and `lat` its distance to the right:
##
##     nose-up moment    =  arm * L    -> a TAIL (arm < 0) pitches the nose up by
##                                        lifting DOWNWARD; a canard (arm > 0)
##                                        by lifting up
##     nose-right moment = -arm * L    -> for a fin, whose lift is sideways
##     roll-right moment = -lat * L    -> the right wing drops by making LESS
##                                        lift, which is what an aileron does
##
## Nothing here is told what the panel is FOR: bolt a tailplane on the nose and
## it is a canard and it still flies the right way round. A panel too close to
## the centre of mass to have a moment gets nothing — it would need an
## implausible force to turn the machine and would mostly just add lift.
func axis_sign(right: Vector3, up: Vector3, fwd: Vector3) -> float:
	var n := normal_world()
	var r := pose().origin - centre_of_mass()
	var arm := r.dot(fwd.normalized())
	var lat := r.dot(right.normalized())
	match channel:
		CH_PITCH:
			return signf(arm) * signf(n.dot(up)) if absf(arm) >= MIN_ARM else 0.0
		CH_ROLL:
			return -signf(lat) * signf(n.dot(up)) if absf(lat) >= MIN_ARM else 0.0
		CH_YAW:
			return signf(arm) * signf(n.dot(right)) if absf(arm) >= MIN_ARM else 0.0
	return 1.0                      ## a fixed panel on a key is a plain flap


## WHICH WAY THE MACHINE FLIES — asked of the ENGINES first, and only then of
## what was true when this panel was bolted on.
##
## A thruster is an unambiguous statement about which end is the front, and it
## is the one piece of information a pair of mirror-image wings cannot supply on
## its own: their span axes are opposite and their chord axes are opposite, so
## nothing about the pair distinguishes nose from tail. `WingTool` guesses from
## the mount prop's longest axis at placement time, which gets the AXIS right and
## the direction only half the time; the jet settles it, and it is usually bolted
## on after the wings anyway. From the SEAT none of this is needed — the pilot's
## own frame is the answer — so this is the number-key path's authority.
##
## Refreshed every `FWD_RESCAN` physics steps rather than every one: it walks the
## constraint list, and a machine does not change which way it flies between one
## frame and the next.
const FWD_RESCAN := 30
var _fwd_cache := Vector3.ZERO
var _fwd_tick := -10000

func machine_forward() -> Vector3:
	if _root == null or not is_instance_valid(_root):
		return Vector3.FORWARD
	var tick := Engine.get_physics_frames()
	if tick - _fwd_tick <= FWD_RESCAN and _fwd_cache.length() > 0.5:
		return _fwd_cache
	_fwd_tick = tick
	_fwd_cache = (_root.global_basis * _fwd_local).normalized()
	if not is_inside_tree():
		return _fwd_cache
	var jets := Vector3.ZERO
	for c in get_tree().get_nodes_in_group(ToolConstraint.GROUP):
		if not (c is ThrusterLink) or not is_instance_valid(c):
			continue
		var tl := c as ThrusterLink
		if tl.driven_body() != _root:
			continue
		jets += tl.thrust_direction()
	if jets.length() > 0.5:
		_fwd_cache = jets.normalized()
	return _fwd_cache

func machine_right() -> Vector3:
	return machine_forward().cross(machine_up()).normalized()


## THE MACHINE'S CENTRE OF MASS, not the root body's ORIGIN. A weld group's
## root is whichever prop happened to be welded first and its origin can be at
## one end of the aeroplane; asking the physics server for the real centre of
## mass is what makes `arm` mean what the arithmetic above says it means.
func centre_of_mass() -> Vector3:
	if _root == null or not is_instance_valid(_root):
		return pose().origin
	var local: Vector3 = PhysicsServer3D.body_get_param(_root.get_rid(),
			PhysicsServer3D.BODY_PARAM_CENTER_OF_MASS)
	return _root.global_transform * local


## How far this panel sits forward of the machine's centre of mass, along
## `fwd`. Negative is aft — a tailplane.
func moment_arm(fwd: Vector3) -> float:
	return (pose().origin - centre_of_mass()).dot(fwd.normalized())


## Metres this wing sits to the right of the machine's centre, along `right`.
func lateral_offset(right: Vector3) -> float:
	return (pose().origin - centre_of_mass()).dot(right.normalized())


## What this surface is being asked for, -1..+1. A pilot's number wins while it
## is fresh; the number-key bus is the fallback. Two frames of grace, exactly
## as `WheelLink.commanded()` does it.
## WHAT THIS SURFACE IS BEING ASKED FOR, -1..+1, WITH THE SIGN ALREADY IN IT.
##
## A pilot's number wins while it is fresh (two frames of grace, exactly as
## `WheelLink.commanded()` does it) and the number-key bus is the fallback — and
## BOTH go through `axis_sign()`, so key 3 and pulling back on the stick mean the
## same thing to the same panel. They did not, once: the bus path applied its
## raw +1 straight to the deflection while the seat resolved the moment arm, so
## an elevator flown from the seat pitched the machine the opposite way to the
## same elevator flown on its number key, and only one of the two could be right.
func commanded() -> float:
	if Engine.get_physics_frames() - _pilot_frame <= 2:
		return _pilot
	if _drive == 0.0:
		return 0.0
	return _drive * axis_sign(machine_right(), machine_up(), machine_forward())


# =====================================================================
#  geometry
# =====================================================================
func pose() -> Transform3D:
	if _root != null and is_instance_valid(_root):
		return _root.global_transform * _local
	if body_a != null and is_instance_valid(body_a):
		return (body_a as Node3D).global_transform
	return Transform3D.IDENTITY

## The span axis: local +X, outboard from the mount.
func span_world() -> Vector3:
	return pose().basis.x.normalized()

## The lift normal: local +Y. Positive angle of attack pushes the wing THIS way.
func normal_world() -> Vector3:
	return pose().basis.y.normalized()

## The chord axis: local +Z. Which of its two ends is the leading edge depends
## on which way the wing is travelling — the section is symmetric.
func chord_world() -> Vector3:
	return pose().basis.z.normalized()

func tip_position() -> Vector3:
	return pose() * _tip_local

func area() -> float:
	return _area

func aspect_ratio() -> float:
	return _ar

func driven_body() -> RigidBody3D:
	return _root

## The airframe's own up, at this wing's mount. Rolls with the machine.
func machine_up() -> Vector3:
	if _root == null or not is_instance_valid(_root):
		return Vector3.UP
	return (_root.global_basis * _up_local).normalized()


# =====================================================================
#  readouts
# =====================================================================
func angle_of_attack() -> float:
	return rad_to_deg(last_alpha)

func airspeed() -> float:
	return last_v

func lift_newtons() -> float:
	return last_lift

func drag_newtons() -> float:
	return last_drag

func deflection() -> float:
	return _deflect

## The node that draws the tufts, the tip streamer and the separated wake. A
## scenario asks it what it is drawing rather than inferring it from the numbers
## that were handed to it.
func effect() -> WingFx:
	return _fx

## Total rigged + commanded angle added to the airframe's own, in degrees.
func trim_total() -> float:
	return incidence + _deflect

## IS IT STALLED. Half separated is the definition, and it is the same number
## the effect turns red on, so what a scenario asserts and what a player sees
## are one quantity.
func stalled() -> bool:
	return last_sigma > 0.5

func stall_blend() -> float:
	return last_sigma

func channel_name() -> String:
	return CHANNELS[clampi(channel, 0, 3)]


# =====================================================================
#  the aerodynamics
# =====================================================================
func _physics_process(delta: float) -> void:
	if not ends_alive():
		break_now()
		return
	var root := WeldLink.root_of(body_a)
	if root != _root:
		_recache()
	if _root == null or not is_instance_valid(_root):
		return

	# --- the surface swings toward what it is being asked for ---------------
	_target = clampf(commanded(), -1.0, 1.0) * authority
	_deflect = move_toward(_deflect, _target, SLEW * delta)

	if _root.freeze:
		_zero()
		return

	var p := pose()
	var pos := p.origin
	var s := p.basis.x.normalized()
	var n := p.basis.y.normalized()

	# --- the wind this panel feels ------------------------------------------
	var w := _root.linear_velocity \
			+ _root.angular_velocity.cross(pos - _root.global_position)
	var w_p := w - s * w.dot(s)          # spanwise flow does no work
	var v := w_p.length()
	last_v = v
	if v < MIN_AIRSPEED:
		_zero()
		return
	var wh := w_p / v
	last_flow = wh

	# --- angle of attack, from the normal and the flow ONLY -----------------
	last_alpha_geom = -asin(clampf(wh.dot(n), -1.0, 1.0))
	var alpha: float = last_alpha_geom + deg_to_rad(incidence + _deflect)
	# Keep it on the branch asin lives on, so a panel flying backwards or
	# tumbling produces a continuous curve rather than a jump.
	alpha = wrapf(alpha, -PI, PI)
	if alpha > PI * 0.5:
		alpha = PI - alpha
	elif alpha < -PI * 0.5:
		alpha = -PI - alpha
	last_alpha = alpha

	last_sigma = separation(alpha)
	last_cl = cl_of(alpha, _ar)
	last_cd = cd_of(alpha, _ar)

	var q := 0.5 * AIR_DENSITY * v * v
	last_lift = q * _area * last_cl
	last_drag = q * _area * last_cd

	# LIFT IS PERPENDICULAR TO THE RELATIVE WIND, IN THE PLANE THE NORMAL AND
	# THE FLOW SPAN — and it is derived that way rather than as `flow x span`,
	# because a cross product with the span axis flips sign between a left wing
	# and a right wing (their span axes are opposite) and would put one panel's
	# lift downward. Taking the component of the NORMAL perpendicular to the
	# flow has no handedness in it at all.
	var lift_dir := n - wh * n.dot(wh)
	if lift_dir.length_squared() < 1e-6:
		_zero()                          # flow straight through the panel
		return
	lift_dir = lift_dir.normalized()

	var f := lift_dir * last_lift - wh * last_drag
	_root.apply_force(f, pos - _root.global_position)


func _zero() -> void:
	last_lift = 0.0
	last_drag = 0.0
	last_cl = 0.0
	last_cd = 0.0
	last_sigma = 0.0
	last_alpha = 0.0
	last_flow = Vector3.ZERO


func _process(_d: float) -> void:
	if _fx == null or not ends_alive():
		return
	_fx.set_flow(pose(), _span, _chord, last_v, last_cl, last_sigma, _deflect,
			_visual_tilt(), last_flow)


## WHICH WAY THE PANEL IS SEEN TO TIP, in degrees about the span axis.
##
## Hard rule 6: a surface that is deflected must LOOK deflected. The physics
## does not need a leading edge (see the header), but a picture does: a tilt is
## only readable if the end that goes up is the end going into the wind. So the
## visual sign is taken from which way the wing is actually travelling along its
## own chord axis, latched while it is moving so a parked aeroplane still shows
## the rig it will fly at.
var _tilt_sign := 1.0

func _visual_tilt() -> float:
	var p := pose()
	if _root != null and is_instance_valid(_root) and last_v > MIN_AIRSPEED:
		var d := _root.linear_velocity.dot(p.basis.z)
		if absf(d) > 0.5:
			_tilt_sign = signf(d)
	return -(incidence + _deflect) * _tilt_sign
