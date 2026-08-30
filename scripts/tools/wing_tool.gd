extends PlaceTool
class_name WingTool

## WING — bolt an aerofoil panel onto the face you clicked. It makes lift out of
## airspeed and angle of attack, and it stalls.
##
## The span is the surface normal, so clicking the side of a fuselage gives you
## a wing, clicking the roof gives you a fin, and clicking the back of a spinner
## arm gives you a rotor blade. `wing_link.gd` owns the aerodynamics, the stall
## and the control channel; `wing_fx.gd` owns the tufts and the tip streamer
## that make both visible.
##
## ---------------------------------------------------------------------------
## THE PLACEMENT FRAME IS NOT `PlaceTool.place_basis()`, AND THAT IS THE WHOLE
## DIFFERENCE BETWEEN AN AEROPLANE AND A CARTWHEEL
## ---------------------------------------------------------------------------
## Every other entity in the game is rotationally symmetric about its mounting
## normal — a wheel, a thruster, a balloon, a button, a charge — so
## `place_basis()` pins the roll about that normal to world up and nobody
## notices. A wing is a PLATE: its roll about the span decides whether it is a
## wing or a knife, and getting it wrong by ninety degrees is the difference
## between lift and drag.
##
## So the frame is built from what a wing actually needs:
##
##     span   = the clicked normal                              (local +X)
##     normal = world UP, made perpendicular to the span        (local +Y)
##     chord  = span x normal                                   (local +Z)
##
## which gives a panel that lies FLAT on a machine standing on the plaza,
## whichever side of it you clicked. Both wings of a pair therefore have their
## lift normal pointing the same way — up — and since `wing_link.gd` measures
## angle of attack from that normal and nothing else, a left wing and a right
## wing lift together instead of rolling the aeroplane over. `place_basis()`
## cannot do that: its `z = x cross up` flips with the side.
##
## **A NEAR-VERTICAL SPAN IS A FIN**, and world up cannot be its normal (it is
## parallel to the span). A fin's normal has to be ACROSS the machine, or the
## panel sits broadside to the airflow and is a speed brake. So for a vertical
## mount the normal is taken from the machine's own forward axis — read off the
## wings already on it if there are any, and off the mount prop's longest
## horizontal axis if there are not. That covers "put a fin on top of the
## fuselage", which is the case, and RMB covers the rest.
##
## **RMB TURNS THE PANEL A QUARTER TURN** about the span, four positions, and
## the ghost shows it. It is the escape hatch for the placements a rule cannot
## get right — a fin on a diagonal boom, a rotor blade on a hub whose long axis
## is not what you meant — and it costs nothing to have.
##
## ---------------------------------------------------------------------------
## THE MOUSE WHEEL PICKS THE CHANNEL, NOT THE BIND KEY
## ---------------------------------------------------------------------------
## The Wheel and Thruster tools spend `SandboxTool.wheel()` on the number key
## because that is the setting you change between placements on a cart. On an
## aeroplane it is not: you fly from the seat, and the thing that changes
## between placements is what each panel IS —
##
##     fixed   a main wing: no control input, it just lifts
##     pitch   a tailplane / stabilator: the whole panel is the elevator
##     roll    an elevon / aileron: deflects one way to port, the other to
##             starboard, from the pilot's own left and right
##     yaw     a fin / rudder
##
## — and a tool where that took a trip to the spawn menu would be a tool you
## build one aeroplane with and never again. `-` and `=` still set the
## incidence, which is the other number you change per panel, and the bind key
## is in `settings()` for anyone flying without a seat.
##
## **RIGHT-CLICK CYCLES THE SIZE**, panel or tail. `tools/blender/tool_wing.py`
## exports two of the same section — 3.36 m2 and 1.12 m2 — because an aeroplane
## needs both and a tailplane the size of the wing puts 14 kg on the end of the
## longest lever on the machine and drags the centre of mass behind the wing. It
## is on the mouse rather than in the menu for the same reason the channel is:
## you change it between placements, not between aeroplanes.

## The two panels `tools/blender/tool_wing.py` exports, big first.
const SIZES := ["tool_wing", "tool_wing_small"]
const SIZE_NAMES := ["panel", "tail"]

var size := 0
var incidence := WingLink.INCIDENCE_DEFAULT
var authority := WingLink.AUTHORITY_DEFAULT
var channel := WingLink.CH_FIXED
var slot := 0
var slot_back := 0
var quarter := 0                       ## RMB: 0..3 quarter turns about the span


func tool_name() -> String:
	return "Wing"


func entity_id() -> String:
	return SIZES[clampi(size, 0, SIZES.size() - 1)]


func tool_hint() -> String:
	var base := super.tool_hint()
	return "%s  -  %s %s, %+.0f deg rig / %.0f deg throw%s  -  wheel picks channel, RMB the size" \
			% [base, SIZE_NAMES[size], WingLink.CHANNELS[channel], incidence,
			authority, ("  -  key %d/%d" % [slot, slot_back]) if slot >= 1 else ""]


func on_selected() -> void:
	# So the binding panel exists before the first placement, exactly as the
	# Wheel and Thruster tools do it.
	bindings()


# =====================================================================
#  settings
# =====================================================================
func settings() -> Array:
	return [
		{"key": "incidence", "label": "incidence", "value": incidence,
			"min": WingLink.INCIDENCE_MIN, "max": WingLink.INCIDENCE_MAX,
			"step": WingLink.INCIDENCE_STEP, "unit": " deg", "fmt": "%+.0f"},
		{"key": "channel", "label": "channel", "value": float(channel),
			"min": 0.0, "max": float(WingLink.CHANNELS.size() - 1), "step": 1.0,
			"unit": "", "fmt": "%.0f"},
		{"key": "size", "label": "size", "value": float(size),
			"min": 0.0, "max": float(SIZES.size() - 1), "step": 1.0,
			"unit": "", "fmt": "%.0f"},
		{"key": "turn", "label": "quarter turns", "value": float(quarter),
			"min": 0.0, "max": 3.0, "step": 1.0, "unit": "", "fmt": "%.0f"},
		{"key": "authority", "label": "throw", "value": authority,
			"min": WingLink.AUTHORITY_MIN, "max": WingLink.AUTHORITY_MAX,
			"step": WingLink.AUTHORITY_STEP, "unit": " deg", "fmt": "%.0f"},
		{"key": "slot", "label": "key", "value": float(slot),
			"min": 0.0, "max": float(ToolBindings.SLOTS), "step": 1.0,
			"unit": "", "fmt": "%.0f"},
		{"key": "rev", "label": "reverse key", "value": float(slot_back),
			"min": 0.0, "max": float(ToolBindings.SLOTS), "step": 1.0,
			"unit": "", "fmt": "%.0f"},
	]


func set_setting(key: String, value: Variant) -> void:
	match key:
		"incidence":
			incidence = clampf(float(value), WingLink.INCIDENCE_MIN,
					WingLink.INCIDENCE_MAX)
		"channel":
			channel = posmod(int(round(float(value))), WingLink.CHANNELS.size())
		"size":
			set_size(int(round(float(value))))
		"turn":
			quarter = posmod(int(round(float(value))), 4)
		"authority":
			authority = clampf(float(value), WingLink.AUTHORITY_MIN,
					WingLink.AUTHORITY_MAX)
		"slot":
			slot = clampi(int(round(float(value))), 0, ToolBindings.SLOTS)
		"rev":
			slot_back = clampi(int(round(float(value))), 0, ToolBindings.SLOTS)


func wheel(up: bool) -> bool:
	channel = posmod(channel + (1 if up else -1), WingLink.CHANNELS.size())
	return true


func secondary_fire() -> void:
	set_size(size + 1)


## THE GHOST CACHE HAS TO GO WITH IT. `PlaceTool` loads the entity's mesh once
## and keeps it, which is right for every other tool because no other tool can
## change which entity it spawns. Leaving it would draw a 3.2 m ghost over a
## 1.8 m placement — a preview that lies, which hard rule 6 counts as worse than
## no preview at all.
func set_size(n: int) -> void:
	var next := posmod(n, SIZES.size())
	if next == size:
		return
	size = next
	_ghost_cache = null


# =====================================================================
#  the placement frame
# =====================================================================
## World up, made perpendicular to the span — or, for a near-vertical span, the
## machine's own across-axis. See the header.
##
## `forward` is the machine's forward, used only for the vertical case.
static func wing_basis(normal: Vector3, forward: Vector3, quarter_turns: int) -> Basis:
	var s := normal.normalized()
	if s.length_squared() < 0.5:
		s = Vector3.UP
	var n := Vector3.UP - s * Vector3.UP.dot(s)
	if n.length_squared() < 0.04:              # span within ~11 deg of vertical
		var f := forward.normalized() if forward.length() > 0.01 else Vector3.FORWARD
		n = f.cross(s)
		if n.length_squared() < 0.04:
			n = s.cross(Vector3.RIGHT)
			if n.length_squared() < 0.04:
				n = s.cross(Vector3.FORWARD)
	n = n.normalized()
	if quarter_turns != 0:
		n = (Basis(s, TAU * 0.25 * float(quarter_turns)) * n).normalized()
	# Right-handed: x cross y = z, which is what Godot's Basis(x, y, z) means.
	return Basis(s, n, s.cross(n).normalized())


## Which way the machine under the crosshair points. Read off the wings already
## bolted to it first — they are the thing that DEFINES an aeroplane's axes —
## and off the mount prop's own longest horizontal axis otherwise.
static func machine_forward(prop: RigidBody3D) -> Vector3:
	if prop == null or not is_instance_valid(prop) or not prop.is_inside_tree():
		return Vector3.FORWARD
	var root := WeldLink.root_of(prop)
	# The engines settle it outright: a thruster is a statement about which end
	# is the front. See `WingLink.machine_forward()`.
	var jets := Vector3.ZERO
	for c in ToolConstraint.all(prop.get_tree()):
		var tl := c as ThrusterLink
		if tl != null and is_instance_valid(tl) and tl.driven_body() == root:
			jets += tl.thrust_direction()
	if jets.length() > 0.5:
		return jets.normalized()
	for c in ToolConstraint.all(prop.get_tree()):
		var wl := c as WingLink
		if wl == null or wl.kind != WingLink.KIND or not is_instance_valid(wl):
			continue
		if wl.driven_body() != root:
			continue
		var s := wl.span_world()
		if absf(s.dot(Vector3.UP)) > 0.7:
			continue                            # a fin tells us nothing new
		# forward = up cross right, and a wing's span IS an across-axis.
		var f := Vector3.UP.cross(s)
		if f.length() > 0.01:
			return f.normalized()
	# Nothing to ask: the machine's longest horizontal axis. THE WELD ROOT'S, not
	# the clicked prop's — you bolt a wing to a cockpit block whose own long axis
	# is ACROSS the aeroplane, and the fuselage is the thing that is aeroplane-
	# shaped.
	var body := WeldLink.root_of(prop)
	return longest_axis(body if body != null and is_instance_valid(body) else prop)


## The prop's own longest HORIZONTAL axis, from its sidecar and its basis. A
## fuselage is a long thing and this is which way it lies.
static func longest_axis(prop: RigidBody3D) -> Vector3:
	var size := Vector3(1.0, 1.0, 1.0)
	var pm: Variant = prop.get_meta("prop_meta", null)
	if pm is Dictionary and (pm as Dictionary).has("size"):
		var a: Array = (pm as Dictionary)["size"]
		size = Vector3(float(a[0]), float(a[1]), float(a[2]))
	var b := prop.global_basis
	var best := Vector3.FORWARD
	var score := -1.0
	for pair in [[b.x, size.x], [b.y, size.y], [b.z, size.z]]:
		var axis: Vector3 = (pair[0] as Vector3).normalized()
		var flat := Vector3(axis.x, 0.0, axis.z)
		if flat.length() < 0.4:
			continue                            # a vertical axis is not "along"
		var s: float = float(pair[1]) * flat.length()
		if s > score:
			score = s
			best = flat.normalized()
	return best


func place_transform(t: Dictionary) -> Transform3D:
	var n: Vector3 = t.get("normal", Vector3.UP)
	var p: Vector3 = t.get("point", Vector3.ZERO)
	var fwd := machine_forward(t.get("prop") as RigidBody3D)
	return Transform3D(wing_basis(n, fwd, quarter),
			p + n.normalized() * (half_x() + CLEARANCE))


# =====================================================================
#  firing
# =====================================================================
func _attach(entity: RigidBody3D, t: Dictionary) -> bool:
	var prop := t.get("prop") as RigidBody3D
	if prop == null:
		return false
	var link := WingLink.mount(entity, prop, self, incidence, authority,
			channel, slot, slot_back, machine_forward(prop))
	if link == null:
		return false
	attached.emit(WingLink.KIND, entity, prop)
	return true
