extends SandboxTool
class_name ColourTool

## COLOUR / MATERIAL — repaint the prop you are pointing at, or turn it into
## wood, metal, plastic or concrete. The thirteenth of the brief's fourteen
## tools.
##
##     LMB          paint it the colour on the HUD
##     RMB          make it the material on the HUD
##     mouse wheel  pick the material
##     - / =        pick the colour
##
## ---------------------------------------------------------------------------
## WHY THIS IS A TOOL AT ALL WHEN THE C MENU ALREADY HAS SWATCHES
## ---------------------------------------------------------------------------
## The C menu is a panel about ONE prop: it frees the cursor, latches its target
## and asks you to read a list. Painting a wall of forty crates through it is
## forty open/click/close cycles. A tool is the other gesture — pick a colour
## once and then just click things, with the crosshair never leaving the world.
## Both go through `SandboxProp`, which is the one place a prop's colour,
## material and mass are written, so a crate painted with the tool and a crate
## painted from the menu are blue by the same code and cannot drift apart.
##
## ---------------------------------------------------------------------------
## §9's RULE: A RECOLOURED PROP GETS A MATERIAL *INSTANCE OVERRIDE*, NEVER A NEW
## MATERIAL RESOURCE
## ---------------------------------------------------------------------------
## Nothing here builds a StandardMaterial3D. `SandboxProp._repaint()` asks
## `Props.shared_material(kind, hex)`, which is the SAME cache `Props.spawn()`
## draws from and hands back one Material per (kind, hue) for the whole process,
## and hangs it on the prop's MeshInstance3D as a `material_override`. Paint
## four hundred crates blue and the scene holds one blue wood material with four
## hundred references to it. That matters here more than anywhere else in the
## game: props spawn by the hundred, and a tool that minted a resource per click
## would put a per-prop material in the renderer's hands within a minute of
## play.
##
## ---------------------------------------------------------------------------
## HARD RULE 5: A MATERIAL SWAP IS A PHYSICS CHANGE, NOT A REPAINT
## ---------------------------------------------------------------------------
## §2's rule 5 is explicit — "a metal-looking crate that floats like plastic
## fails" — so `SandboxProp.set_kind()` moves four things at once and this tool
## moves none of them itself:
##
##   * the albedo (the shared material for the new kind),
##   * the friction and bounce (`Props.physics_material()`),
##   * the impact SOUND — `AudioDirector` picks its voice off the very
##     `material_kind` meta that is being written, so a crate turned to metal
##     rings like metal on the next bounce with no audio code involved,
##   * and the MASS, from the library's own density arithmetic: a 74.8 kg wooden
##     crate becomes a 374 kg metal crate, because that is what a crate of that
##     volume made of steel weighs. See `SandboxProp.DENSITY`.
##
## ---------------------------------------------------------------------------
## HARD RULE 6: WHAT YOU CAN SEE BEFORE YOU CLICK
## ---------------------------------------------------------------------------
##   * the ghost is drawn over the INDIVIDUAL prop the click will change —
##     resolved through `WeldLink.resolve_part()`, so pointing at one crate of a
##     welded stack paints that crate and not the group's root;
##   * the HUD carries the pending colour and the pending material as words
##     ("RED / METAL"), because a swatch index is not a state a player can read;
##   * a prop this tool cannot repaint (a tool entity, or a prop whose sidecar
##     says `shared_material: false` and therefore wears a baked multi-surface
##     look) says so in the hint instead of silently eating the click. Its
##     MATERIAL can still be changed — that is physics, and it is honest on
##     anything.

## The palette is `SandboxProp.SWATCHES`, i.e. §3's plastic and balloon hues
## and nothing else. Index 0 is "" — whatever the prop was exported as — which
## has to stay reachable or a mis-click is permanent.
const NAMES := ["as built", "red", "blue", "yellow", "green", "rose"]

var swatch := 1                     ## index into SandboxProp.SWATCHES
var kind := 1                       ## index into SandboxProp.KINDS ("metal")


# =====================================================================
#  identity
# =====================================================================
func tool_name() -> String:
	return "Colour"


func colour_name() -> String:
	return NAMES[posmod(swatch, NAMES.size())]


func colour_hex() -> String:
	return String(SandboxProp.SWATCHES[posmod(swatch, SandboxProp.SWATCHES.size())])


func material_name() -> String:
	return String(SandboxProp.KINDS[posmod(kind, SandboxProp.KINDS.size())])


func tool_hint() -> String:
	var p := picked()
	if p == null:
		return "point at a prop  -  LMB paints, RMB re-materials"
	if not SandboxProp.can_repaint(p):
		return "%s keeps its own paint  -  RMB still makes it %s" \
				% [SandboxProp.pretty(SandboxProp.prop_id(p)), material_name()]
	return "LMB paints it %s  -  RMB makes it %s  -  wheel picks material" \
			% [colour_name(), material_name()]


## The HUD's one-line readout. Overridden because the base class formats the
## first setting as a NUMBER, and "COLOUR 2" is not a state anybody can read —
## the whole reason this line exists (hard rule 6) is to say what the next click
## will do, in words.
func setting_text() -> String:
	return "%s / %s" % [UiFont.sentence(colour_name()),
			UiFont.sentence(material_name())]


# =====================================================================
#  the target
# =====================================================================
## The INDIVIDUAL prop under the crosshair. A welded member has no colliders of
## its own — the ray hits a shape merged onto the group's root — so this has to
## go through `WeldLink.resolve_part()` or every click on a welded contraption
## would repaint whichever member the solver happened to make root.
func picked() -> RigidBody3D:
	var hit := aim()
	if hit.is_empty():
		return null
	var body := body_of_collider(hit.get("collider"))
	if body == null:
		return null
	var part := WeldLink.resolve_part(hit, body)
	if part is RigidBody3D and part.is_in_group("prop"):
		return part as RigidBody3D
	return null


func ghost() -> Dictionary:
	return ghost_of_body(picked())


# =====================================================================
#  settings
# =====================================================================
## `-` / `=` drive the FIRST entry only (that is the whole keyboard budget the
## HUD has), so the colour goes first and the material is on the mouse wheel.
## Both are therefore live without leaving the crosshair, which is the same
## split `wheel_tool.gd` argues for.
func settings() -> Array:
	return [
		{"key": "colour", "label": "colour", "value": float(swatch),
			"min": 0.0, "max": float(SandboxProp.SWATCHES.size() - 1),
			"step": 1.0, "unit": "", "fmt": "%.0f"},
		{"key": "material", "label": "material", "value": float(kind),
			"min": 0.0, "max": float(SandboxProp.KINDS.size() - 1),
			"step": 1.0, "unit": "", "fmt": "%.0f"},
	]


func set_setting(key: String, value: Variant) -> void:
	match key:
		"colour":
			swatch = posmod(int(round(float(value))), SandboxProp.SWATCHES.size())
		"material":
			kind = posmod(int(round(float(value))), SandboxProp.KINDS.size())


## `adjust_setting` clamps rather than wraps, which is right for a torque and
## wrong for a ring of six swatches — stepping off the end should come back
## round to "as built", not stick.
func adjust_setting(dir: int) -> void:
	swatch = posmod(swatch + dir, SandboxProp.SWATCHES.size())


func wheel(up: bool) -> bool:
	kind = posmod(kind + (1 if up else -1), SandboxProp.KINDS.size())
	return true


# =====================================================================
#  firing
# =====================================================================
func primary_fire() -> void:
	var p := picked()
	if p == null or not SandboxProp.can_repaint(p):
		return
	if SandboxProp.tint_of(p) == colour_hex():
		return                       # already that colour; do not stack undo steps
	_record(p, "paint %s %s" % [SandboxProp.pretty(SandboxProp.prop_id(p)),
			colour_name()])
	SandboxProp.set_tint(p, colour_hex())
	_commit(p)


func secondary_fire() -> void:
	var p := picked()
	if p == null:
		return
	if SandboxProp.kind_of(p) == material_name():
		return
	_record(p, "%s %s" % [SandboxProp.pretty(SandboxProp.prop_id(p)),
			material_name()])
	SandboxProp.set_kind(p, material_name())
	_commit(p)


## Take the "before" picture for one press of Z. Routed through the session so
## the tool never touches the undo stack directly — and so a scenario running
## with no Sandbox autoload (there is none, but the tools must not assume) still
## paints, it just cannot be undone.
func _record(p: RigidBody3D, label: String) -> void:
	var s := get_node_or_null("/root/Sandbox")
	if s != null and s.has_method("record_look"):
		s.call("record_look", p, label)


func _commit(p: RigidBody3D) -> void:
	var hit := aim()
	var at: Vector3 = hit.get("position", p.global_position) if not hit.is_empty() \
			else p.global_position
	var n: Vector3 = hit.get("normal", Vector3.UP) if not hit.is_empty() else Vector3.UP
	# NO `attached` SIGNAL, deliberately. `ToolManager` re-emits that as
	# `constraint_made`, and `Sandbox._on_constraint_made()` then goes looking
	# for a link in the graph with those two ends and pushes a warning when it
	# finds none. A repaint is not a constraint; its undo entry is the `look`
	# one `_record()` has already pushed, and the audio wave's hook is `fired`,
	# which `zap()` emits on the way through.
	zap(at, n, 0.7)
