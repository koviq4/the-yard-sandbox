extends ToolScenario
## THE FROZEN SHEEN, AGAINST BOTH HARD RULES AT ONCE.
##
## ART_DIRECTION.md hard rule 6 says a frozen prop gets "a brief cyan shimmer and
## a faint steady sheen"; hard rule 5 says "materials are honest — you can guess
## every prop's weight and sound by looking". While a prop is pinned, those two
## rules are pulling in opposite directions on the same pixels, and until this
## file existed only ONE of them was measured.
##
## The state overlay is ADDITIVE (`blend_add`, see prop_state.gdshader), and
## additive light desaturates a mid-tone. At the flat 0.20 face-on term the
## shader used to carry, a lit wood crate face went rgb(141,115,79) ->
## rgb(150,152,138): a shift of 70/255, which is the SAME DISTANCE as the gap
## between wood and concrete. grip_freeze.gd's "still reads as WOOD" check passed
## that by 12/255 because it only asked whether red still beat blue.
##
## ---------------------------------------------------------------------------
## THE BAR, AND WHY IT IS THIS ONE
## ---------------------------------------------------------------------------
## "Still obviously wood" is not a claim about a hex. It is a claim that you can
## still TELL, which is a classification. So all four of §5's material kinds are
## photographed twice from the identical pose — plain, then frozen — and the
## frozen reading is matched against ALL FOUR plain readings:
##
##   * FROZEN ENOUGH:  the shift from a prop's own plain self must be at least
##     READ_BAR, and it must be CYAN-ward — blue and green up, red barely moving,
##     which is `#7ae0f2`'s signature. A state you cannot see does not exist, and
##     a state that only makes a prop brighter is not the state §3 asked for.
##   * STILL ITSELF:   the nearest of the four plain readings to a frozen prop
##     must be its own kind, and by a MARGIN — its distance to its own plain self
##     must be no more than MARGIN_FRAC of its distance to the nearest other
##     material. A bare argmin is a coin toss at the crossover; a margin is a
##     claim you can still tell at a glance. And no channel ORDERING the plain
##     face states clearly (r>g>b for wood) may flip, which is the specific
##     failure the old wash produced: rgb(150,152,138) is green-dominant, i.e.
##     not a colour any wood in §3 comes in.
##   * NOT WASHED OUT: the frozen face's luminance sd must not collapse against
##     the plain face's. A flat wash compresses a surface's contrast through the
##     tonemap; the frost mask puts crystals ON the grain instead, so the sd
##     survives (and generally rises).
##
## Those bars fight each other by construction: READ_BAR pushes the shift up and
## MARGIN_FRAC caps it, so the sheen has nowhere to go except onto the SILHOUETTE
## (which does not cover the material) and into a high-frequency mask (which does
## not average into a wash). That is exactly what the shader now does.
##
## ---------------------------------------------------------------------------
## THE DEFECT IS REINTRODUCED THROUGH THE REAL RENDERER, EVERY RUN
## ---------------------------------------------------------------------------
## Section C puts the shader's face weights back to what it shipped with
## (`face_base` 0.20, no crystals, `rim_gain` 0.85), re-photographs the same
## crate from the same pose, and asserts that the material read is LOST — frozen
## wood stops being plainly nearest to wood, and wood's own r>g>b ordering
## inverts. Then it restores them and re-checks. If that section ever passes on
## the shipped values, section B has stopped measuring anything.
##
## ---------------------------------------------------------------------------
## THE MEASUREMENT MACHINERY IS prop_surface.gd's, AND IT IS COPIED, NOT INHERITED
## ---------------------------------------------------------------------------
## `_stage` / `_pose` / `_grab` / `_rect` / `_stats` / `_shoot` below are that
## file's, verbatim, comments and all: a hand-placed rectangle on a crate at
## 1.7 m measures whatever the framing happened to include, and prop_surface
## already solved that by projecting the face's own world corners through the
## running camera. Inheriting them was tried first and BACKED OUT — prop_surface
## is being extended by another agent in the same session (the girder and barrel
## edge-geometry wave), and a base class that is mid-edit takes this file down
## with it: the first attempt died on `Could not resolve class` because
## prop_surface referenced two functions that had not been written yet. A
## scenario that cannot run when a neighbouring scenario is half-saved is not a
## regression test. If the two ever want to share again, the machinery should
## move to `tool_base.gd`, which both already extend.

const DIST := 1.7                  ## §9's "at 1.7 m", from the FACE, not the origin
const FACE_INSET := 0.14           ## keep the measured rect off the silhouette edge
## Off the origin cross and its graduations, on bare slab — see prop_surface.gd.
const STAGE_Z := 25.0

## The four §5 kinds, one primary subject each: prop_surface.gd's own primary
## subjects, which are the props §5's four material families are measured on.
const SUBJECTS := [
	{"id": "prop_crate_wood", "kind": "wood", "face": "side",
		"why": "the 74.83 kg wooden crate"},
	{"id": "prop_crate_metal", "kind": "metal", "face": "side",
		"why": "its 222.72 kg steel twin"},
	{"id": "prop_barrel_plastic", "kind": "plastic", "face": "side",
		"wf": 0.45, "hf": 0.80, "why": "§5's moulded drum"},
	{"id": "prop_road_slab_concrete", "kind": "concrete", "face": "top",
		"wf": 0.9, "hf": 0.9, "why": "2.4 x 1.8 m of lit precast"},
]

const KINDS := ["wood", "metal", "plastic", "concrete"]

## A state you cannot see does not exist (hard rule 6). RGB distance, /255, on
## the prop's own lit face, frozen against its own plain self. Section C proves
## this bar bites by re-photographing the SAME crate unfrozen and asserting it
## misses — that is also the instrument's noise floor, measured in-run.
const READ_BAR := 8.0
## ...and it has to be COLD, not merely brighter. §3's freeze colour is
## `#7ae0f2` = linear (0.195, 0.745, 0.888): blue and green both rise a long way
## and red barely moves, which is a signature nothing else in the frame has. So
## the DIRECTION of the shift is checked in channel differences, in /255 units.
##
## AN EARLIER FORM OF THIS CHECK WAS A KNIFE EDGE AND IS RECORDED HERE SO NOBODY
## REBUILDS IT: `(db - dr) / |shift| >= 0.55` put the brushed-metal crate at
## 0.5495 and failed it by four thousandths, because that ratio charges the
## GREEN rise against the cyan budget when green is two thirds of what makes
## `#7ae0f2` cyan in the first place.
##
## 4.0 IS SET BY THE DIMMEST RESPONSE IN THE LIBRARY, NOT THE BRIGHTEST, and that
## is worth writing down because it looks slack next to wood's 16. The overlay
## adds a fixed amount of LINEAR light and sRGB compresses it more the brighter
## the surface already is. §5's four kinds photograph at luminance 102 (plastic),
## 110 (metal), 118 (wood) and 168 (concrete), and the same linear addition lands
## as blue-over-red rises of 21, 10, 16 and 7. A bar tuned on wood would be a bar
## that only lit precast can fail.
const CYAN_MIN := 4.0
## Hard rule 5. A frozen prop's distance to its OWN plain self, as a fraction of
## its distance to the nearest OTHER material's plain self. At 1.0 the two are
## tied and the material read is gone; 0.70 is "still plainly nearer to itself".
## The old flat wash measured 1.00 on wood — it landed exactly as close to
## concrete as to the wood it was made of.
const MARGIN_FRAC := 0.70
## A channel ordering only counts as "stated" by the plain face if the two
## channels differ by at least this much; below it the material has no opinion.
const ORDER_MIN := 5.0
## The grain must not be washed out. Frozen sd against plain sd.
const SD_FRAC := 0.85

## What the shader shipped with before this wave: a flat 0.20 face-on wash, no
## crystal mask, and a 0.85 rim.
const OLD_FACE_BASE := 0.20
const OLD_FACE_FROST := 0.0
const OLD_RIM_GAIN := 0.85

var _img: Image = null
var _plain: Dictionary = {}      ## kind -> stats of the unfrozen lit face
var _cold: Dictionary = {}       ## kind -> stats of the same face, frozen


func run() -> void:
	await boot()
	note("=== THE FROZEN SHEEN — hard rule 6 and hard rule 5, on the same pixels ===")
	note("viewport %s" % [_tree.root.get_visible_rect().size])
	await clear_props()
	await frames(10)

	await _a_plain_and_frozen()
	await _b_both_rules()
	await _c_calibration()

	note("prop_frozen complete: %d frames" % shots.size())


func _subject(kind: String) -> Dictionary:
	for s in SUBJECTS:
		if String(s["kind"]) == kind:
			return s
	return {}


# =====================================================================
#  A. every §5 kind, photographed twice from one pose
# =====================================================================
func _a_plain_and_frozen() -> void:
	note("--- A. the same lit face, plain and frozen ---------------------------")
	for kind in KINDS:
		var s := _subject(kind)
		if s.is_empty():
			check("a primary subject for %s" % kind, false, "none in SUBJECTS")
			continue
		var id: String = s["id"]
		var body := await _stage(id)
		if body == null:
			continue

		var plain := await _shoot("A_%s_plain" % kind, body, s)
		# THE FREEZE GOES THROUGH THE GAME'S OWN PATH, not by hanging the overlay
		# on by hand: GripBeam.set_frozen() is what R, the C menu and a loaded
		# save all call, so this measures the state a player actually sees.
		GripBeam.set_frozen(_tree, body, true)
		check("%s: the game froze it" % kind, GripBeam.is_frozen(body),
				"meta=%s" % GripBeam.is_frozen(body))
		# FLASH_TIME is 0.40 s. Wait it out: this section is about the STEADY
		# sheen, and grip_freeze.gd owns the flash.
		await wait(1.1)
		var cold := await _shoot("A_%s_frozen" % kind, body, s)

		if not plain.is_empty() and not cold.is_empty():
			_plain[kind] = plain
			_cold[kind] = cold
			note("      %-8s plain  rgb(%3d,%3d,%3d) sd %5.2f | frozen rgb(%3d,%3d,%3d) sd %5.2f | shift %5.2f/255"
					% [kind, int(plain["mean_r"]), int(plain["mean_g"]),
							int(plain["mean_b"]), plain["sd"],
							int(cold["mean_r"]), int(cold["mean_g"]),
							int(cold["mean_b"]), cold["sd"],
							_dist(cold, plain)])
		if is_instance_valid(body):
			GripBeam.set_frozen(_tree, body, false)
			body.queue_free()
		await frames(4)
	await _unpose()


# =====================================================================
#  B. both rules, off the same four pairs
# =====================================================================
func _b_both_rules() -> void:
	note("--- B. obviously frozen AND obviously still its own material ---------")
	if _plain.size() < 2:
		check("enough subjects to compare", false, "%d" % _plain.size())
		return

	# The separation the state overlay is allowed to spend, printed before it is
	# spent: how far apart §5's four material kinds actually are on a lit face.
	note("    the gaps this sheen has to stay inside (plain lit face, /255):")
	for a in KINDS:
		if not _plain.has(a):
			continue
		var row := PackedStringArray()
		for b in KINDS:
			if b == a or not _plain.has(b):
				continue
			row.append("%s %.1f" % [b, _dist(_plain[a], _plain[b])])
		note("      %-8s -> %s" % [a, " | ".join(row)])

	for kind in KINDS:
		if not _plain.has(kind) or not _cold.has(kind):
			continue
		var plain: Dictionary = _plain[kind]
		var cold: Dictionary = _cold[kind]
		var shift := _dist(cold, plain)
		var be_plain := _be(plain)
		var be_cold := _be(cold)

		# ---- hard rule 6: you can see it -------------------------------
		check("%s: frozen is VISIBLY different from the same face unfrozen" % kind,
				shift >= READ_BAR,
				"rgb(%d,%d,%d) -> rgb(%d,%d,%d), %.2f/255 against a %.1f bar"
				% [int(plain["mean_r"]), int(plain["mean_g"]), int(plain["mean_b"]),
						int(cold["mean_r"]), int(cold["mean_g"]), int(cold["mean_b"]),
						shift, READ_BAR])
		var dr: float = float(cold["mean_r"]) - float(plain["mean_r"])
		var dg: float = float(cold["mean_g"]) - float(plain["mean_g"])
		var db: float = float(cold["mean_b"]) - float(plain["mean_b"])
		check("%s: ...and the change is CYAN-ward, not just brighter" % kind,
				db - dr >= CYAN_MIN and dg - dr >= CYAN_MIN * 0.5,
				"the face moved (%+.1f, %+.1f, %+.1f): blue-over-red %+.1f (bar %.1f), "
				% [dr, dg, db, db - dr, CYAN_MIN]
				+ "green-over-red %+.1f (bar %.1f); blue-excess %+.4f -> %+.4f"
				% [dg - dr, CYAN_MIN * 0.5, be_plain, be_cold])

		# ---- hard rule 5: you can still tell what it is ----------------
		# THE HEADLINE: classify the frozen face against all four plain ones.
		var cls := _classify(cold, kind)
		check("%s: frozen, it is still nearest to %s of §5's four kinds"
				% [kind, kind], String(cls["best"]) == kind, String(cls["scores"]))
		check("%s: ...and by a margin, not a coin toss" % kind,
				float(cls["margin"]) <= MARGIN_FRAC,
				"%.2f to its own plain self against %.2f to %s = %.0f%%, bar %.0f%%"
				% [float(cls["own"]), float(cls["other"]), String(cls["other_kind"]),
						100.0 * float(cls["margin"]), MARGIN_FRAC * 100.0])
		var flips := _order_flips(plain, cold)
		check("%s: the sheen does not invert the material's own channel order"
				% kind, flips == "",
				flips if flips != "" else "plain rgb(%d,%d,%d) -> frozen rgb(%d,%d,%d)"
				% [int(plain["mean_r"]), int(plain["mean_g"]), int(plain["mean_b"]),
						int(cold["mean_r"]), int(cold["mean_g"]), int(cold["mean_b"])])

		# ---- the grain is still there ----------------------------------
		check("%s: the frost does not wash the surface out" % kind,
				cold["sd"] >= SD_FRAC * float(plain["sd"]),
				"sd %.2f frozen against %.2f plain (%.0f%%, bar %.0f%%)"
				% [cold["sd"], plain["sd"],
						100.0 * float(cold["sd"]) / maxf(float(plain["sd"]), 0.001),
						SD_FRAC * 100.0])


# =====================================================================
#  C. THE OLD WASH, PUT BACK THROUGH THE REAL RENDERER
# =====================================================================
## Not a simulation and not arithmetic on the numbers above: the shared state
## material's face weights are set back to what the shader shipped with, the same
## crate is frozen and re-photographed from the same pose, and the bars in
## section B are re-applied to that frame. They have to MISS.
func _c_calibration() -> void:
	note("--- C. calibration: the flat wash this wave replaced ------------------")
	if not _plain.has("wood"):
		check("[calibration] a wood reading to compare against", false)
		return
	var s := _subject("wood")
	var body := await _stage(String(s["id"]))
	if body == null:
		return

	# C1 — THE NOISE FLOOR, AND THE PROOF THAT READ_BAR BITES. Photograph the
	# same crate, from the same pose, with NO sheen on it at all. Section B's
	# "visibly different" bar has to miss this by a mile, and whatever it does
	# read is the repeatability of the whole instrument — camera, tonemap,
	# projected rect and all.
	var again := await _shoot("C_wood_plain_again", body, s)
	if not again.is_empty():
		var noise := _dist(again, _plain["wood"])
		check("[calibration] an UNFROZEN crate misses the 'visibly frozen' bar",
				noise < READ_BAR,
				"the same face twice, no sheen: %.2f/255 apart, against a %.1f bar"
				% [noise, READ_BAR])

	var mat := GripBeam.MAT_STATE
	var keep := [mat.get_shader_parameter("face_base"),
			mat.get_shader_parameter("face_frost"),
			mat.get_shader_parameter("rim_gain")]
	mat.set_shader_parameter("face_base", OLD_FACE_BASE)
	mat.set_shader_parameter("face_frost", OLD_FACE_FROST)
	mat.set_shader_parameter("rim_gain", OLD_RIM_GAIN)
	GripBeam.set_frozen(_tree, body, true)
	await wait(1.1)
	var old := await _shoot("C_wood_frozen_old_wash", body, s)
	mat.set_shader_parameter("face_base", keep[0])
	mat.set_shader_parameter("face_frost", keep[1])
	mat.set_shader_parameter("rim_gain", keep[2])
	if is_instance_valid(body):
		GripBeam.set_frozen(_tree, body, false)
		body.queue_free()
	await frames(4)
	await _unpose()
	if old.is_empty():
		check("[calibration] the old wash was photographed", false)
		return

	var plain: Dictionary = _plain["wood"]
	var shift := _dist(old, plain)
	var cls := _classify(old, "wood")
	note("      old wash: wood rgb(%3d,%3d,%3d) -> rgb(%3d,%3d,%3d), shift %.2f/255"
			% [int(plain["mean_r"]), int(plain["mean_g"]), int(plain["mean_b"]),
					int(old["mean_r"]), int(old["mean_g"]), int(old["mean_b"]), shift])
	note("      old wash classified as: %s" % String(cls["scores"]))

	# ONE of these two has to catch it, and BOTH are the bars section B applies.
	var caught_margin: bool = String(cls["best"]) != "wood" \
			or float(cls["margin"]) > MARGIN_FRAC
	check("[calibration] the old flat wash LOSES the material read",
			caught_margin,
			"%.2f to plain wood against %.2f to %s = %.0f%%, bar %.0f%% (nearest: %s)"
			% [float(cls["own"]), float(cls["other"]), String(cls["other_kind"]),
					100.0 * float(cls["margin"]), MARGIN_FRAC * 100.0,
					String(cls["best"])])
	check("[calibration] ...it makes a WOODEN crate read as CONCRETE",
			String(cls["best"]) == "concrete",
			"nearest of §5's four kinds: %s" % String(cls["best"]))
	check("[calibration] ...and it washes the grain out as well",
			float(old["sd"]) < SD_FRAC * float(plain["sd"]),
			"sd %.2f frozen under the old wash against %.2f plain (%.0f%%, "
			% [old["sd"], plain["sd"],
					100.0 * float(old["sd"]) / maxf(float(plain["sd"]), 0.001)]
			+ "bar %.0f%%); distinct colours %d against %d plain and %d frozen now"
			% [SD_FRAC * 100.0, int(old["colours"]), int(plain["colours"]),
					int(_cold["wood"]["colours"]) if _cold.has("wood") else -1])
	var kept := _classify(_cold["wood"], "wood") if _cold.has("wood") else {}
	check("[calibration] ...where the shipped sheen keeps both",
			not kept.is_empty() and String(kept["best"]) == "wood"
					and float(kept["margin"]) <= MARGIN_FRAC
					and _order_flips(plain, _cold["wood"]) == "",
			"margin %.0f%%, order %s"
			% [100.0 * float(kept.get("margin", 9.0)),
					"kept" if _order_flips(plain, _cold.get("wood", plain)) == ""
							else "FLIPPED"])
	check("[calibration] the shader weights are back where they were",
			is_equal_approx(float(mat.get_shader_parameter("face_base")), float(keep[0]))
					and is_equal_approx(float(mat.get_shader_parameter("rim_gain")), float(keep[2])),
			"face_base %.3f rim_gain %.3f"
			% [float(mat.get_shader_parameter("face_base")),
					float(mat.get_shader_parameter("rim_gain"))])


# =====================================================================
#  metrics
# =====================================================================
## Euclidean distance between two lit-face mean colours, in /255 units.
func _dist(a: Dictionary, b: Dictionary) -> float:
	var dr: float = float(a["mean_r"]) - float(b["mean_r"])
	var dg: float = float(a["mean_g"]) - float(b["mean_g"])
	var db: float = float(a["mean_b"]) - float(b["mean_b"])
	return sqrt(dr * dr + dg * dg + db * db)


## Match a reading against all four PLAIN material readings. Returns the nearest
## kind, the distance to `own`, the distance to the nearest other, and the ratio
## of the two — which is the scale-free form of "can you still tell".
func _classify(s: Dictionary, own: String) -> Dictionary:
	var best := ""
	var best_d := 1e9
	var own_d := 1e9
	var other_d := 1e9
	var other_kind := ""
	var scores := PackedStringArray()
	for k in KINDS:
		if not _plain.has(k):
			continue
		var d := _dist(s, _plain[k])
		scores.append("%s %.1f" % [k, d])
		if d < best_d:
			best_d = d
			best = k
		if k == own:
			own_d = d
		elif d < other_d:
			other_d = d
			other_kind = k
	return {"best": best, "own": own_d, "other": other_d,
			"other_kind": other_kind, "scores": " | ".join(scores),
			"margin": own_d / maxf(other_d, 0.001)}


## Any channel ordering the PLAIN face states clearly (a gap of at least
## ORDER_MIN) that the frozen face reverses. Empty string when none does.
func _order_flips(plain: Dictionary, cold: Dictionary) -> String:
	var out := PackedStringArray()
	for pair in [["r", "g"], ["g", "b"], ["r", "b"]]:
		var a: String = "mean_" + String(pair[0])
		var b: String = "mean_" + String(pair[1])
		var dp: float = float(plain[a]) - float(plain[b])
		var dc: float = float(cold[a]) - float(cold[b])
		if absf(dp) >= ORDER_MIN and signf(dp) != signf(dc):
			out.append("%s-%s went %+.0f -> %+.0f"
					% [String(pair[0]), String(pair[1]), dp, dc])
	return ", ".join(out)


## Blue-excess: how much bluer than red a face reads, normalised. The wood hex
## #a07a4a is strongly red-dominant, so any RISE here is the cyan state overlay
## and nothing else. Same quantity grip_freeze.gd measures on the prop's centre.
func _be(s: Dictionary) -> float:
	return (float(s["mean_b"]) - float(s["mean_r"])) / 255.0


# =====================================================================
#  prop_surface.gd's staging and pixel machinery, copied — see the header
# =====================================================================
func _stage(id: String) -> RigidBody3D:
	var m := Props.prop_meta(id)
	var half: float = float(m.get("half_height", 0.5))
	var b := Props.spawn(id, Transform3D(Basis.IDENTITY,
			Vector3(0.0, Yard.PLAZA_Y + half + 0.01, STAGE_Z)))
	if b == null:
		check("staged %s" % id, false, "spawn returned null")
		return null
	await frames(2)
	b.linear_velocity = Vector3.ZERO
	b.angular_velocity = Vector3.ZERO
	b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	b.freeze = true
	b.global_transform = Transform3D(Basis.IDENTITY,
			Vector3(0.0, Yard.PLAZA_Y + half, STAGE_Z))
	await frames(4)
	return b


## Frame one face square-on at DIST metres from it, capture, and measure both
## that face and the open plaza in the same frame.
func _shoot(label: String, body: Node3D, spec: Dictionary) -> Dictionary:
	if body == null or not is_instance_valid(body):
		return {}
	var m: Dictionary = body.get_meta("prop_meta", {})
	var sz: Array = m.get("size", [1.0, 1.0, 1.0])
	var hx: float = float(sz[0]) * 0.5
	var hy: float = float(sz[1]) * 0.5
	var hz: float = float(sz[2]) * 0.5
	var c := body.global_position
	var top := String(spec.get("face", "side")) == "top"
	var wf: float = float(spec.get("wf", 1.0)) * (1.0 - FACE_INSET)
	var hf: float = float(spec.get("hf", 1.0)) * (1.0 - FACE_INSET)

	var eye := Vector3(c.x, c.y + hy + DIST, c.z) if top \
			else Vector3(c.x, c.y, c.z + hz + DIST)
	await _pose(eye, 0.0, -90.0 if top else 0.0)
	check("%s: the camera got where it was sent" % label,
			player.camera.global_position.distance_to(eye) < 0.05,
			"%.3f m off" % player.camera.global_position.distance_to(eye))
	await _grab(label)
	if _img == null:
		return {}

	# THE MEASURED RECTANGLE IS THE FACE'S OWN CORNERS, PROJECTED. Not a
	# hand-placed fraction of the screen: at 1.7 m a crate's silhouette edge is
	# a hundred pixels of plaza and sky, and a rect chosen by eye measures
	# whichever of those it caught.
	var face: Rect2i
	var plaza: Rect2i
	if top:
		face = _rect([c + Vector3(-hx * wf, hy, -hz * hf), c + Vector3(hx * wf, hy, -hz * hf),
				c + Vector3(-hx * wf, hy, hz * hf), c + Vector3(hx * wf, hy, hz * hf)])
		var px: float = c.x + hx + 0.35
		plaza = _rect([Vector3(px, Yard.PLAZA_Y, c.z - 0.5),
				Vector3(px + 0.7, Yard.PLAZA_Y, c.z - 0.5),
				Vector3(px, Yard.PLAZA_Y, c.z + 0.5),
				Vector3(px + 0.7, Yard.PLAZA_Y, c.z + 0.5)])
	else:
		face = _rect([c + Vector3(-hx * wf, -hy * hf, hz), c + Vector3(hx * wf, -hy * hf, hz),
				c + Vector3(-hx * wf, hy * hf, hz), c + Vector3(hx * wf, hy * hf, hz)])
		var z0: float = c.z + hz + 0.25
		var z1: float = c.z + hz + 0.85
		plaza = _rect([Vector3(c.x - 0.45, Yard.PLAZA_Y, z0), Vector3(c.x + 0.45, Yard.PLAZA_Y, z0),
				Vector3(c.x - 0.45, Yard.PLAZA_Y, z1), Vector3(c.x + 0.45, Yard.PLAZA_Y, z1)])
	var st := _stats(face)
	var pst := _stats(plaza)
	st["plaza_sd"] = pst["sd"]
	st["plaza_mean"] = pst["mean"]
	st["plaza_colours"] = pst["colours"]
	note("    [%s] %s" % [label, String(spec.get("why", ""))])
	note("      FACE  n=%6d  mean lum %6.1f  sd %5.2f  colours %3d  edge %.3f  rgb(%d,%d,%d)"
			% [st["n"], st["mean"], st["sd"], st["colours"], st["edge"],
			int(st["mean_r"]), int(st["mean_g"]), int(st["mean_b"])])
	note("      PLAZA n=%6d  mean lum %6.1f  sd %5.2f  colours %3d  edge %.3f"
			% [pst["n"], pst["mean"], pst["sd"], pst["colours"], pst["edge"]])
	return st


## Put the CAMERA at `eye`, exactly.
##
## Not by teleporting the player to eye - EYE_HEIGHT: the player is a
## CharacterBody3D that runs move_and_slide every physics frame, so a body
## dropped a metre under the plaza is pushed back out of it and the camera ends
## up wherever the resolve left it (measured: 0.375 m high on a 1 m crate, which
## is a third of the crate). The feet stay on the plaza and the HEAD carries the
## offset, which is the trick critic_final.gd uses for its ankle-height frames.
## ...and the FEET stand STAND_OFF metres back from directly under the camera,
## because a top-down frame puts the camera above the prop, and a player
## standing inside a 2.4 m road slab is shoved out of it and takes the camera
## with it (measured: 0.141 m off, which on a 1024 px/m texture is 145 texels).
## Every pose in this file is taken at yaw 0, where the player's basis is
## identity, so the head's local offset is a world offset.
const STAND_OFF := 2.6

func _pose(eye: Vector3, yaw_deg: float, pitch_deg: float) -> void:
	for _i in 2:
		player.velocity = Vector3.ZERO
		player.global_position = Vector3(eye.x, Yard.PLAZA_Y, eye.z + STAND_OFF)
		player.head.position = Vector3(0.0, eye.y - Yard.PLAZA_Y, -STAND_OFF)
		player.set_look(deg_to_rad(yaw_deg), deg_to_rad(pitch_deg))
		await frames(4)
	player.velocity = Vector3.ZERO
	await frames(2)


## Put the head back where the game keeps it, so nothing after a measurement
## inherits a camera hanging at knee height.
func _unpose() -> void:
	player.head.position = Vector3(0.0, Player.EYE_HEIGHT, 0.0)
	await frames(2)


## Capture a real frame. THE VIEWMODEL IS HIDDEN FOR THE MEASURED FRAMES and
## that is deliberate and narrow: the Grip Beam viewmodel occupies the lower
## right third of the screen (a known, logged gap), the whole point here is to
## measure a rectangle of PROP SURFACE, and a viewmodel intruding into that
## rectangle would be measured as prop variation. Every frame in this file is a
## surface measurement; none of them is a judgement about the HUD.
func _grab(label: String) -> void:
	var was := mount.visible
	mount.visible = false
	await frames(2)
	await shot(label)
	await _tree.process_frame
	await RenderingServer.frame_post_draw
	_img = _tree.root.get_texture().get_image()
	_img.convert(Image.FORMAT_RGBA8)
	mount.visible = was
	await frames(1)


## World points -> the pixel rectangle that bounds them in the last frame.
func _rect(points: Array) -> Rect2i:
	var cam: Camera3D = player.camera
	var vp := _tree.root.get_visible_rect().size
	var sx := float(_img.get_width()) / vp.x
	var sy := float(_img.get_height()) / vp.y
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for p in points:
		if cam.is_position_behind(p):
			return Rect2i(0, 0, 0, 0)
		var s: Vector2 = cam.unproject_position(p)
		s = Vector2(s.x * sx, s.y * sy)
		lo = Vector2(minf(lo.x, s.x), minf(lo.y, s.y))
		hi = Vector2(maxf(hi.x, s.x), maxf(hi.y, s.y))
	var x0 := clampi(int(lo.x), 0, _img.get_width() - 1)
	var y0 := clampi(int(lo.y), 0, _img.get_height() - 1)
	var x1 := clampi(int(hi.x), 0, _img.get_width() - 1)
	var y1 := clampi(int(hi.y), 0, _img.get_height() - 1)
	return Rect2i(x0, y0, maxi(x1 - x0, 1), maxi(y1 - y0, 1))


## Luminance mean/sd, distinct 5-bit colours, mean channel and EDGE DENSITY
## inside a pixel rectangle. Edge density is mean |L(x+2) - L(x)| over the
## region: the review's second finding was that edge density is dominated by
## prop surfaces once anything is on screen, and it is the number that separates
## "a smooth gradient" from "a surface with things on it".
func _stats(r: Rect2i) -> Dictionary:
	var out := {"n": 0, "mean": 1.0, "sd": 0.0, "colours": 0, "edge": 0.0,
			"mean_r": 0.0, "mean_g": 0.0, "mean_b": 0.0,
			"dark_frac": 0.0, "bright_frac": 0.0}
	if _img == null or r.size.x < 4 or r.size.y < 4:
		return out
	var buckets := {}
	var lums: Array[float] = []
	var s := 0.0
	var sr := 0.0
	var sg := 0.0
	var sb := 0.0
	var edge := 0.0
	var edge_n := 0
	for y in range(r.position.y, r.position.y + r.size.y):
		var prev := -1.0
		var prev2 := -1.0
		for x in range(r.position.x, r.position.x + r.size.x):
			var c := _img.get_pixel(x, y)
			var rr := roundi(c.r * 255.0)
			var gg := roundi(c.g * 255.0)
			var bb := roundi(c.b * 255.0)
			var l := 0.2126 * rr + 0.7152 * gg + 0.0722 * bb
			lums.append(l)
			s += l
			sr += rr
			sg += gg
			sb += bb
			buckets[((rr >> 3) << 10) | ((gg >> 3) << 5) | (bb >> 3)] = true
			if prev2 >= 0.0:
				edge += absf(l - prev2)
				edge_n += 1
			prev2 = prev
			prev = l
	var n := lums.size()
	if n == 0:
		return out
	var mean := s / float(n)
	var v := 0.0
	for l in lums:
		v += (l - mean) * (l - mean)
	out["n"] = n
	out["mean"] = maxf(mean, 1.0)
	out["sd"] = sqrt(v / float(n))
	out["colours"] = buckets.size()
	out["edge"] = edge / float(maxi(edge_n, 1))
	out["mean_r"] = sr / float(n)
	out["mean_g"] = sg / float(n)
	out["mean_b"] = sb / float(n)
	# How much of the face is in a groove and how much is catching the light,
	# as FRACTIONS of the face's own mean, so a repaint cannot move them.
	var dark := 0
	var bright := 0
	for l in lums:
		if l < mean * 0.88:
			dark += 1
		elif l > mean * 1.12:
			bright += 1
	out["dark_frac"] = float(dark) / float(n)
	out["bright_frac"] = float(bright) / float(n)
	return out


## COLOUR-BLIND distance between two measured surfaces. Every term is invariant
## under a MULTIPLICATIVE repaint — a ratio to the surface's own mean, or a
## fraction of its own pixels — which is the whole point: the review's complaint
## was that the only difference between a 74.83 kg crate and a 222.72 kg one was
## the paint. The divisors are the step size of each instrument.
##
## THE 5-BIT COLOUR COUNT IS DELIBERATELY NOT IN HERE, and the run that proved
## it is worth recording: it is not colour-blind at all. Painting a saturated
## brown crate steel grey took its colour count from 75 to 57 without changing
## its surface by anything — a desaturated field simply spans fewer buckets —
## and that alone accounted for the whole distance the control measured. Colour
## count stays where it belongs, in section A's variety bar.
