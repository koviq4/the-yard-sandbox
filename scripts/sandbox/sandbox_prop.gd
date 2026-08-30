extends RefCounted
class_name SandboxProp

## THE FOUR THINGS THE PLAYER CAN CHANGE ABOUT A PROP THAT IS ALREADY IN THE
## WORLD - frozen, mass, material, colour - and the ONE place they are changed.
##
## The C context menu writes them, save/load reads them back, and the undo stack
## restores them when a removed prop comes back. Three callers, one file, so a
## prop that was made blue by the menu and a prop that was loaded blue from a
## slot are blue by the same code path and cannot drift apart.
##
## EVERY CHANGE IS STAMPED ON THE PROP AS METADATA, not held in a side table.
## A side table keyed by node would have to be kept in step with every removal,
## every dynamite blast and every load; a meta rides on the body, dies with it,
## and is what `capture()` reads. `sandbox_mass` / `sandbox_material` /
## `sandbox_tint` are only ever SET when the player has actually overridden the
## sidecar, so a save file carries a mass field only for the props whose mass
## somebody moved.
##
## MASS IS THE ONE WITH A TRAP IN IT. A welded assembly's root carries the sum
## of the group's masses in `mass` and its own in `weld_base_mass` (see
## weld_link.gd), so writing `body.mass` on a welded prop either throws the
## group's total away or is thrown away by the next rebuild. `set_mass()`
## therefore writes the BASE and asks the weld system to recompute, which is
## correct for a loose prop, for a member and for a root without three branches
## at the call site.

## THE STABLE IDENTITY, and the reason it has to exist.
##
## An undo entry that named a prop by its Node would be broken by the very
## feature next to it: undoing a REMOVAL rebuilds the prop, so the entries
## underneath - the spawn that made it, the weld it was in - would all be
## pointing at a freed object and would quietly do nothing, which is exactly the
## "undo skipped a step" a critic is looking for. So every prop and every
## constraint carries a session-unique integer that a restore CARRIES OVER, and
## the stack names things by that. A crate that has been deleted and brought
## back is the same crate as far as the stack is concerned - which is what the
## player believes, and the only reading under which the stack still makes
## sense.
const META_UID := "sandbox_uid"

const META_MASS := "sandbox_mass"          ## kg, the player's override of the sidecar
const META_KIND := "sandbox_material"      ## "wood"/"metal"/"plastic"/"concrete"
const META_TINT := "sandbox_tint"          ## "#rrggbb", or absent for the sidecar's own

## §3's four honest materials, in the order the context menu cycles them.
const KINDS := ["wood", "metal", "plastic", "concrete"]

## THE DENSITIES THE PROPS WERE BUILT WITH, in kg/m^3, copied from
## `tools/blender/_common.py`'s `DENSITY` table — which is where every prop's
## mass in the library came from in the first place (mass = density x the exact
## analytic volume of the shape). They are here because hard rule 5 says a
## material change has to change how a prop WEIGHS as well as how it looks and
## sounds: "a metal-looking crate that floats like plastic fails". Turning a
## 74.8 kg wooden crate into metal makes it a 374 kg metal crate, which is what
## a crate that size would actually weigh, and the Grip Beam then hauls it with
## the 5x lag its own mass curve gives a 5x mass.
##
## The widest ratio in the table is metal/plastic = 7.5, which sits inside
## `MASS_MIN_FACTOR`..`MASS_MAX_FACTOR` — so a material swap can never be
## clipped by the mass clamp on its own. A player who has ALSO pushed the mass
## by hand can reach the clamp, and does; see `set_kind()`.
##
## `rubber` and `latex` are not in the Blender table and are not offered by any
## control — they are the two kinds the tool ENTITIES are made of (a wheel is
## rubber, a balloon is latex) and they appear here only so that a wheel whose
## material somebody changed divides by an honest number instead of by wood's.
const DENSITY := {
	"wood": 480.0, "metal": 2400.0, "plastic": 320.0, "concrete": 1900.0,
	"rubber": 1100.0, "latex": 950.0,
}

## §3's palette, and nothing else. "" is "whatever the prop was made as", which
## has to be reachable or a mis-click is permanent.
const SWATCHES := ["", "#c94f3d", "#3d6ec9", "#d9b83a", "#3fa66b", "#e05c6e"]

## How far the menu lets you push a mass, as a factor of the prop's own. Wide
## enough to make a crate float-light or girder-heavy, narrow enough that the
## solver never sees a 10,000:1 mass ratio across a weld.
const MASS_MIN_FACTOR := 0.1
const MASS_MAX_FACTOR := 10.0
const MASS_STEPS := 12                     ## presses from one end of the range to the other


static var _uid_seq := 0


# =====================================================================
#  identity
# =====================================================================
static func uid_of(n: Object) -> int:
	if n == null or not is_instance_valid(n):
		return 0
	return int((n as Node).get_meta(META_UID, 0))


## The node's id, stamping a fresh one the first time anybody asks.
static func ensure_uid(n: Object) -> int:
	if n == null or not is_instance_valid(n):
		return 0
	var node := n as Node
	var u := int(node.get_meta(META_UID, 0))
	if u == 0:
		_uid_seq += 1
		u = _uid_seq
		node.set_meta(META_UID, u)
	return u


## Give a rebuilt node the id the one it replaces had, and make sure nothing
## fresh can be handed the same number afterwards.
static func claim_uid(n: Node, u: int) -> void:
	if n == null or not is_instance_valid(n) or u <= 0:
		return
	n.set_meta(META_UID, u)
	_uid_seq = maxi(_uid_seq, u)


## Find whatever now carries this id. Walks a group rather than keeping a
## registry, because a registry is one more thing that has to be told about
## every removal, every blast and every load - and this is only ever called on
## a key press, over a few hundred nodes.
static func by_uid(tree: SceneTree, group: String, u: int) -> Node:
	if tree == null or u <= 0:
		return null
	for n in tree.get_nodes_in_group(group):
		if int((n as Node).get_meta(META_UID, 0)) == u:
			return n
	return null


# =====================================================================
#  reading
# =====================================================================
static func is_prop(b: Node) -> bool:
	return b != null and is_instance_valid(b) and b.is_in_group("prop")


static func prop_id(b: Node) -> String:
	if b == null or not is_instance_valid(b) or not b.has_meta("prop_id"):
		return ""
	return String(b.get_meta("prop_id"))


## A prop id as words, for a toast or a panel title: `prop_crate_wood_small`
## becomes `crate wood small`, `tool_wheel` becomes `wheel`. The `prop_`/`tool_`
## prefix is a namespace for the loader, not something to read out loud.
##
## LOWER CASE, AND THE CASE IS THE CALLER'S TO DECIDE. This returned block
## capitals, which put "Undo spawn CRATE WOOD SMALL" in a toast whose own header
## says it "says what just happened in a sentence, so it is set in sentence
## case". The words are a fragment, not a title: every caller composes them into
## a phrase ("spawn %s", "paint %s red", "remove %s") and the ONE place that uses
## them as a heading on their own — the C menu's panel title — sentence-cases
## them there. `ToastHud` and `SpawnMenu` already run everything they draw
## through `UiFont.sentence()`, so those get it for free.
static func pretty(id: String) -> String:
	var s := id
	for p in ["prop_", "tool_"]:
		if s.begins_with(p):
			s = s.substr(p.length())
	return s.replace("_", " ")


static func is_entity(b: Node) -> bool:
	return b != null and is_instance_valid(b) and b.is_in_group(ToolEntity.GROUP)


## The mass the prop was BUILT with, out of its own sidecar - the number every
## override is measured against.
static func sidecar_mass(b: RigidBody3D) -> float:
	var id := prop_id(b)
	if id == "":
		return 1.0
	if is_entity(b):
		return maxf(ToolEntity.num(id, "mass", 1.0), 0.05)
	var m := Props.prop_meta(id)
	return float(m.get("mass", 1.0)) if not m.is_empty() else 1.0


## The prop's OWN mass right now, with any weld group's total taken back off it.
static func mass_of(b: RigidBody3D) -> float:
	if b == null or not is_instance_valid(b):
		return 0.0
	if b.has_meta(WeldLink.META_BASE_MASS):
		return float(b.get_meta(WeldLink.META_BASE_MASS))
	return b.mass


static func kind_of(b: Node) -> String:
	if b == null or not is_instance_valid(b):
		return ""
	return String(b.get_meta("material_kind", "wood"))


## The material the prop was EXPORTED as, out of its own sidecar — the reference
## `set_kind()` measures a density change against. `kind_of()` is what it is
## made of now; this is what it was made of when the library built it, and the
## two differ exactly when the player has repainted it.
static func sidecar_kind(b: Node) -> String:
	if b == null or not is_instance_valid(b):
		return "wood"
	if is_entity(b):
		var em := ToolEntity.meta(prop_id(b))
		return String(em.get("material", "metal"))
	var m := Props.prop_meta(prop_id(b))
	return String(m.get("material", "wood")) if not m.is_empty() else "wood"


## What one cubic metre of `kind` weighs. Unknown kinds fall back to wood rather
## than to zero, because a zero here would make a prop massless.
static func density(kind: String) -> float:
	return float(DENSITY.get(kind, DENSITY["wood"]))


## The mass this prop would have been exported with if it had been made of
## `kind`: its own volume (sidecar mass / sidecar density) times the new
## density. No new number is invented — it is the library's own arithmetic run
## again with one term changed.
static func mass_for_kind(b: RigidBody3D, kind: String) -> float:
	return sidecar_mass(b) * density(kind) / density(sidecar_kind(b))


static func tint_of(b: Node) -> String:
	if b == null or not is_instance_valid(b):
		return ""
	if b.has_meta(META_TINT):
		return String(b.get_meta(META_TINT))
	var pm: Variant = b.get_meta("prop_meta", null) if b.has_meta("prop_meta") else null
	if pm is Dictionary:
		return String((pm as Dictionary).get("tint", ""))
	return ""


static func frozen(b: Node) -> bool:
	return GripBeam.is_frozen(b)


# =====================================================================
#  writing
# =====================================================================
## Freeze/thaw through the Grip Beam's own path, so the cyan flash and the
## steady sheen of hard rule 6 happen here exactly as they do on R.
static func set_frozen(tree: SceneTree, b: PhysicsBody3D, on: bool) -> void:
	GripBeam.set_frozen(tree, b, on)


## Write the prop's own mass. See the header: this is the BASE, and a welded
## group is asked to recompute its total from the new one.
static func set_mass(b: RigidBody3D, kg: float) -> void:
	if b == null or not is_instance_valid(b):
		return
	var base := sidecar_mass(b)
	var m := clampf(kg, base * MASS_MIN_FACTOR, base * MASS_MAX_FACTOR)
	b.set_meta(META_MASS, m)
	if b.has_meta(WeldLink.META_BASE_MASS):
		b.set_meta(WeldLink.META_BASE_MASS, m)
		if b.is_inside_tree():
			WeldLink.rebuild_all(b.get_tree())
	else:
		b.mass = m


## One press of the mass control: `dir` steps along a LOG scale between
## MASS_MIN_FACTOR and MASS_MAX_FACTOR of the sidecar mass. Log rather than
## linear because the interesting range is multiplicative - one press should
## take a 0.5 kg cone and a 760 kg wedge equally far.
static func nudge_mass(b: RigidBody3D, dir: int) -> void:
	if b == null or not is_instance_valid(b):
		return
	var base := sidecar_mass(b)
	var lo := log(MASS_MIN_FACTOR)
	var hi := log(MASS_MAX_FACTOR)
	var f := clampf(mass_of(b) / maxf(base, 0.0001), MASS_MIN_FACTOR, MASS_MAX_FACTOR)
	var t := (log(f) - lo) / (hi - lo)
	t = clampf(t + float(dir) / float(MASS_STEPS), 0.0, 1.0)
	set_mass(b, base * exp(lo + t * (hi - lo)))


## Swap the prop's physics material AND its look AND its weight, together,
## because hard rule 5 ("materials are honest") is exactly the claim that those
## agree. A crate the player turned to metal has to LOOK like metal, SLIDE like
## metal, SOUND like metal and WEIGH like metal — §2's rule 5 names the last one
## explicitly: "a metal-looking crate that floats like plastic fails".
##
## The four things that move, and where each of them lands:
##
##   * albedo    — `_repaint()`, the kind's shared material as an instance
##                 override (§9), so §3's four material colours follow.
##   * friction  — `physics_material_override`, out of the registry's own
##                 `PHYSICS_PROFILE` (wood 0.62 / metal 0.38 / plastic 0.48 /
##                 concrete 0.88).
##   * sound     — the `material_kind` meta IS what `AudioDirector` reads to
##                 pick an impact voice, so a repainted crate clonks correctly
##                 with no audio code involved at all.
##   * mass      — `mass_for_kind()`, the library's own density arithmetic.
##
## THE PLAYER'S OWN MASS OVERRIDE IS PRESERVED AS A RATIO, not thrown away. If
## somebody has already made this crate twice as heavy as a crate, it stays
## twice as heavy as a crate after it becomes metal. That is why the factor is
## computed against `mass_for_kind(current)` rather than against the sidecar.
static func set_kind(b: RigidBody3D, kind: String) -> void:
	if b == null or not is_instance_valid(b) or not KINDS.has(kind):
		return
	var was := mass_for_kind(b, kind_of(b))
	var factor := 1.0
	if b.has_meta(META_MASS) and was > 0.0001:
		factor = clampf(mass_of(b) / was, MASS_MIN_FACTOR, MASS_MAX_FACTOR)
	b.set_meta("material_kind", kind)
	b.set_meta(META_KIND, kind)
	b.physics_material_override = Props.physics_material(kind)
	set_mass(b, mass_for_kind(b, kind) * factor)
	_repaint(b)


static func cycle_kind(b: RigidBody3D, dir: int) -> void:
	if b == null or not is_instance_valid(b):
		return
	var i := KINDS.find(kind_of(b))
	set_kind(b, KINDS[posmod((0 if i < 0 else i) + dir, KINDS.size())])


## "" restores whatever the prop's own sidecar asked for.
static func set_tint(b: RigidBody3D, hex: String) -> void:
	if b == null or not is_instance_valid(b):
		return
	if hex == "":
		b.remove_meta(META_TINT)
	else:
		b.set_meta(META_TINT, hex)
	_repaint(b)


## Hang the (kind, hue) shared material on the prop's mesh as an instance-level
## override - §9's rule, and the same call `Props.spawn()` makes, so there is
## exactly one Material object per (kind, hue) in the whole game however many
## props wear it.
##
## A prop whose sidecar says `shared_material: false` keeps its baked .glb
## material and a multi-surface tool entity keeps its surface overrides: neither
## wears one flat colour, so re-tinting them would be a downgrade rather than a
## change. They are left alone, and the context menu greys the control out.
static func can_repaint(b: Node) -> bool:
	if b == null or not is_instance_valid(b) or is_entity(b):
		return false
	var pm: Variant = b.get_meta("prop_meta", null) if b.has_meta("prop_meta") else null
	if pm is Dictionary and not bool((pm as Dictionary).get("shared_material", true)):
		return false
	return SandboxTool.mesh_of(b) != null


# =====================================================================
#  undoing an appearance change
# =====================================================================
## EVERYTHING THE COLOUR TOOL AND THE C MENU CAN CHANGE ABOUT A PROP, in one
## Dictionary, so "put it back the way it was" is one call rather than three
## that have to agree.
##
## **"THERE WAS NO OVERRIDE" IS ITSELF A STATE, and it is the one that is easy
## to lose.** A crate the player has never touched carries no `sandbox_material`
## meta at all, which is what keeps a save file free of a mass field on every
## prop (see the header). Undoing the first paint therefore has to REMOVE the
## metas, not write the old values into them — otherwise one press of Z leaves
## the prop looking right and the save file quietly pinning the library's own
## numbers onto it for ever.
static func capture_look(b: RigidBody3D) -> Dictionary:
	if b == null or not is_instance_valid(b):
		return {}
	return {
		"uid": ensure_uid(b),
		"kind": kind_of(b), "tint": tint_of(b), "mass": mass_of(b),
		"had_kind": b.has_meta(META_KIND),
		"had_tint": b.has_meta(META_TINT),
		"had_mass": b.has_meta(META_MASS),
	}


static func apply_look(b: RigidBody3D, d: Dictionary) -> void:
	if b == null or not is_instance_valid(b) or d.is_empty():
		return
	set_kind(b, String(d.get("kind", kind_of(b))))
	set_tint(b, String(d["tint"]) if bool(d.get("had_tint", false)) else "")
	set_mass(b, float(d.get("mass", mass_of(b))))
	# ...and then take the overrides back off if there were none to begin with.
	if not bool(d.get("had_kind", false)) and b.has_meta(META_KIND):
		b.remove_meta(META_KIND)
	if not bool(d.get("had_mass", false)) and b.has_meta(META_MASS):
		b.remove_meta(META_MASS)


## Is this prop wearing anything the player chose, rather than what it was
## exported as? Used by the toasts and by the tool's hint.
static func is_overridden(b: Node) -> bool:
	return b != null and is_instance_valid(b) \
			and (b.has_meta(META_KIND) or b.has_meta(META_TINT) or b.has_meta(META_MASS))


static func _repaint(b: RigidBody3D) -> void:
	if not can_repaint(b):
		return
	var mi := SandboxTool.mesh_of(b)
	if mi == null:
		return
	var mat := Props.shared_material(kind_of(b), tint_of(b))
	if mat != null:
		mi.material_override = mat
