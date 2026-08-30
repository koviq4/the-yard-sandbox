extends ToolScenario
## THE COLOUR / MATERIAL TOOL, driven the way a player drives it: cycled to with
## `]`, pointed at with the crosshair, fired with the real mouse buttons, its
## colour picked with `-`/`=` and its material with the mouse wheel.
##
## The four claims this file exists to prove, in the order the brief makes them:
##
##  1. **A repaint is an INSTANCE OVERRIDE, never a new material resource** (§9).
##     Painted props must end up SHARING one Material object per (kind, hue) —
##     checked by object identity across several props and against the registry's
##     own cache — and the mesh's baked surface material must be untouched. This
##     matters because props spawn by the hundred.
##  2. **A material swap is a physics change** (hard rule 5: "a metal-looking
##     crate that floats like plastic fails"). Albedo, friction, MASS and the
##     impact SOUND all have to move together. The sound is read off the audio
##     director's own event log after a real fall, not inferred from the code.
##  3. **Both operations are undoable**, one press of Z each, including the
##     "there was no override" state the first paint destroys.
##  4. **Both survive save/load**, through a real save / cleanup / load cycle.
##
## Everything runs in ONE Godot launch: NOTES.md records that the cost of the
## teardown hang is per LAUNCH and not per check.

const PLAZA := 0.2

var crate: RigidBody3D          ## the one that gets painted
var mate: RigidBody3D           ## a second crate, painted the same, for identity
var tool: ColourTool

## What a crate is when the library exports it, read once so nothing below
## compares a measured number against a number typed into this file.
var base_mass := 0.0
var base_kind := ""
var base_mat: Material = null


func run() -> void:
	await boot()
	await _t1_the_tool()
	await _t2_paint()
	await _t3_material()
	await _t4_sound()
	await _t5_undo()
	await _t6_saveload()
	await _t7_welded()
	note("tool_colour complete")


# =====================================================================
#  1. it is on the belt, and its state is legible before you click
# =====================================================================
func _t1_the_tool() -> void:
	note("--- 1. the tool -----------------------------------------------------")
	await clear_props()
	Sandbox.cleanup()
	await frames(4)

	check("the belt carries the Colour tool", tool_names().has("Colour"),
			", ".join(PackedStringArray(tool_names())))
	check("the belt is now the brief's fourteen tools",
			mount.tools().size() >= 14, "%d tools" % mount.tools().size())
	check("cycled to it with ]", await pick_tool("Colour"), mount.active_name())
	tool = mount.active() as ColourTool
	if tool == null:
		check("the Colour tool is a ColourTool", false)
		return

	crate = await place("prop_crate_wood", 0.0, 0.0)
	mate = await place("prop_crate_wood", 1.8, 0.0)
	base_mass = SandboxProp.mass_of(crate)
	base_kind = SandboxProp.kind_of(crate)
	base_mat = SandboxTool.mesh_of(crate).material_override
	note("    a crate as exported: %s, %.2f kg, wearing %s"
			% [base_kind, base_mass, base_mat])
	check("the crate starts as the library made it", base_kind == "wood"
			and not SandboxProp.is_overridden(crate), base_kind)

	# HARD RULE 6: the pending state has to be readable before the click.
	check("the crosshair is on the crate", await aim_from_ring(crate, 3.6))
	await frames(3)
	check("the ghost is drawn over the prop the click will change",
			mount.ghost_visible())
	var hud_before := mount.hud().shown_setting()
	note("    HUD reads '%s' / hint '%s'" % [hud_before, tool.tool_hint()])
	# Case-insensitive: the readout is sentence case now ("Red / Metal"), not the
	# block capitals it used to shout. `colour_name()` and `material_name()` are
	# still the source of the words, which is what this check is about.
	check("the HUD says which colour and which material, in words",
			hud_before.to_lower().contains(tool.colour_name().to_lower())
					and hud_before.to_lower().contains(tool.material_name().to_lower()),
			hud_before)

	# ...and both selections are reachable from the real bindings.
	var c0 := tool.colour_name()
	await tap(KEY_EQUAL)
	await frames(2)
	check("= picks the next colour", tool.colour_name() != c0,
			"%s -> %s" % [c0, tool.colour_name()])
	await tap(KEY_MINUS)
	await frames(2)
	check("- picks the previous one", tool.colour_name() == c0,
			tool.colour_name())
	var m0 := tool.material_name()
	await scroll(true, 1)
	await frames(2)
	check("the mouse wheel picks the material", tool.material_name() != m0,
			"%s -> %s" % [m0, tool.material_name()])
	check("...and does NOT cycle the tool while this one is held",
			mount.active_name() == "Colour", mount.active_name())
	await scroll(false, 1)
	await frames(2)
	check("...both ways", tool.material_name() == m0, tool.material_name())
	# Case-insensitive: the readout is sentence case now, not block capitals.
	check("the HUD moved with it", mount.hud().shown_setting() != ""
			and mount.hud().shown_setting().to_lower().contains(m0.to_lower()),
			mount.hud().shown_setting())


# =====================================================================
#  2. LMB paints, and §9's instance-override rule
# =====================================================================
func _t2_paint() -> void:
	note("--- 2. painting -----------------------------------------------------")
	if tool == null:
		return
	# Pick red deliberately rather than relying on the default.
	tool.set_setting("colour", float(SandboxProp.SWATCHES.find("#c94f3d")))
	await frames(2)
	check("the tool is on red", tool.colour_name() == "red", tool.colour_name())

	var zaps_before := zaps().size()
	var depth := Sandbox.undo_depth()
	check("clicked the crate with the Colour tool", await click_prop(crate, 3.6))
	await frames(4)
	check("the crate is red", SandboxProp.tint_of(crate) == "#c94f3d",
			SandboxProp.tint_of(crate))
	check("...and it fired a zap", zaps().size() > zaps_before,
			"%d -> %d" % [zaps_before, zaps().size()])
	check("...and it went on the undo stack as ONE step",
			Sandbox.undo_depth() == depth + 1,
			"%d -> %d: %s" % [depth, Sandbox.undo_depth(), Sandbox.undo_labels()])

	# §9: an INSTANCE OVERRIDE of a SHARED material, not a new resource.
	var mi := SandboxTool.mesh_of(crate)
	check("the colour is an instance override on the prop's own mesh",
			mi.material_override != null and mi.material_override != base_mat,
			"%s" % mi.material_override)
	check("...and it is the registry's shared material for (wood, red)",
			mi.material_override == Props.shared_material("wood", "#c94f3d"),
			"%s vs %s" % [mi.material_override,
					Props.shared_material("wood", "#c94f3d")])
	check("...and the MESH's own baked material was not touched",
			mi.mesh != null and mi.mesh.surface_get_material(0) != mi.material_override,
			"%s" % (mi.mesh.surface_get_material(0) if mi.mesh != null else null))

	# The identity test that actually proves "no new resource per prop": paint a
	# second crate the same and it must come out pointing at the SAME object.
	check("painted a second crate the same colour", await click_prop(mate, 3.6))
	await frames(4)
	var mi2 := SandboxTool.mesh_of(mate)
	check("TWO RED CRATES SHARE ONE MATERIAL OBJECT",
			mi2.material_override == mi.material_override,
			"%s vs %s" % [mi.material_override, mi2.material_override])
	var mats := {}
	for p in Props.all_props():
		var m := SandboxTool.mesh_of(p)
		if m != null and m.material_override != null:
			mats[m.material_override] = true
	check("...so two painted props cost ONE material in the whole scene",
			mats.size() == 1, "%d distinct materials over %d props"
					% [mats.size(), Props.all_props().size()])

	# And "as built" has to be reachable, or a mis-click is permanent.
	tool.set_setting("colour", 0.0)
	await frames(2)
	check("painted the second crate back to 'as built'",
			await click_prop(mate, 3.6))
	await frames(4)
	check("...and it is wearing the library's own material again",
			SandboxTool.mesh_of(mate).material_override == base_mat,
			"%s vs %s" % [SandboxTool.mesh_of(mate).material_override, base_mat])
	tool.set_setting("colour", float(SandboxProp.SWATCHES.find("#c94f3d")))
	await frames(2)
	await shot("painted")


# =====================================================================
#  3. RMB re-materials — and that is a PHYSICS change (hard rule 5)
# =====================================================================
func _t3_material() -> void:
	note("--- 3. material -----------------------------------------------------")
	if tool == null or crate == null:
		return
	tool.set_setting("material", float(SandboxProp.KINDS.find("metal")))
	await frames(2)
	var mass_before := SandboxProp.mass_of(crate)
	var fric_before: float = crate.physics_material_override.friction
	var depth := Sandbox.undo_depth()

	check("the crosshair is on the crate", await aim_from_ring(crate, 3.6))
	await click(MOUSE_BUTTON_RIGHT)
	await frames(6)

	check("RMB turned the crate to metal", SandboxProp.kind_of(crate) == "metal",
			SandboxProp.kind_of(crate))
	# (a) the look
	check("...and it is wearing the shared METAL material, still red",
			SandboxTool.mesh_of(crate).material_override
					== Props.shared_material("metal", "#c94f3d"),
			"%s" % SandboxTool.mesh_of(crate).material_override)
	# (b) the feel
	var want_fric: float = Props.physics_material("metal").friction
	check("...and it slides like metal", crate.physics_material_override != null
			and is_equal_approx(crate.physics_material_override.friction, want_fric),
			"friction %.3f -> %.3f, metal wants %.3f"
					% [fric_before, crate.physics_material_override.friction, want_fric])
	# (c) THE WEIGHT — §2 rule 5 in as many words: "a metal-looking crate that
	# floats like plastic fails". The expected figure is the library's own
	# arithmetic (volume x density), not a number typed in here.
	var want_mass := base_mass * SandboxProp.density("metal") / SandboxProp.density("wood")
	check("...and it WEIGHS like metal", is_equal_approx(SandboxProp.mass_of(crate), want_mass)
			and is_equal_approx(crate.mass, want_mass),
			"%.2f kg -> %.2f kg (a wooden crate's volume in steel is %.2f kg)"
					% [mass_before, SandboxProp.mass_of(crate), want_mass])
	check("...which is a real difference, not a rounding one",
			SandboxProp.mass_of(crate) > mass_before * 4.0,
			"x%.2f" % (SandboxProp.mass_of(crate) / maxf(mass_before, 0.01)))
	check("...and it cost exactly one undo step",
			Sandbox.undo_depth() == depth + 1,
			"%d -> %d" % [depth, Sandbox.undo_depth()])
	note("    the crate is now %s: %.1f kg, friction %.2f, impact voice %s"
			% [SandboxProp.kind_of(crate), crate.mass,
					crate.physics_material_override.friction,
					AudioBank.impact_key(SandboxProp.kind_of(crate))])
	await shot("metal")


# =====================================================================
#  4. ...AND IT SOUNDS LIKE METAL, off the director's own event log
# =====================================================================
## Not "the meta says metal so the lookup would say impact_metal" — that is the
## code agreeing with itself. This drops the repainted crate for real and reads
## what the audio director actually played.
func _t4_sound() -> void:
	note("--- 4. the sound ----------------------------------------------------")
	if crate == null:
		return
	check("impact_wood and impact_metal are genuinely different sounds",
			AudioBank.stream("impact_wood").data != AudioBank.stream("impact_metal").data)

	Sfx.clear_events()
	crate.freeze = false
	crate.global_position = Vector3(0.0, PLAZA + 2.2, 0.0)
	crate.linear_velocity = Vector3.ZERO
	crate.angular_velocity = Vector3.ZERO
	await settle([crate], 6.0)
	var ev := Sfx.events("impact")
	var keys := PackedStringArray()
	var heard_mass := 0.0
	for e in ev:
		keys.append(String((e as Dictionary).get("key", "?")))
		heard_mass = maxf(heard_mass, float((e as Dictionary).get("mass", 0.0)))
	note("    dropping the repainted crate played: %s (heaviest voice %.1f kg)"
			% [", ".join(keys), heard_mass])
	check("A REPAINTED WOODEN CRATE LANDS WITH A METAL VOICE",
			keys.has("impact_metal") and not keys.has("impact_wood"),
			"voices: %s" % [keys])
	check("...at the mass the material gave it", heard_mass > base_mass * 4.0,
			"%.1f kg against a wooden crate's %.1f" % [heard_mass, base_mass])


# =====================================================================
#  5. Z puts both of them back
# =====================================================================
func _t5_undo() -> void:
	note("--- 5. undo ---------------------------------------------------------")
	if crate == null:
		return
	await settle([crate], 4.0)
	check("the crate is metal and red before we start",
			SandboxProp.kind_of(crate) == "metal"
					and SandboxProp.tint_of(crate) == "#c94f3d")

	await tap(KEY_Z)
	await frames(8)
	check("one Z undoes the MATERIAL change",
			SandboxProp.kind_of(crate) == "wood", SandboxProp.kind_of(crate))
	check("...and the mass came back with it",
			is_equal_approx(SandboxProp.mass_of(crate), base_mass)
					and is_equal_approx(crate.mass, base_mass),
			"%.2f kg, was %.2f" % [SandboxProp.mass_of(crate), base_mass])
	check("...and the friction did too",
			is_equal_approx(crate.physics_material_override.friction,
					Props.physics_material("wood").friction),
			"%.3f" % crate.physics_material_override.friction)
	check("...and it is STILL RED, because that was a different act",
			SandboxProp.tint_of(crate) == "#c94f3d", SandboxProp.tint_of(crate))

	# The second Z has to reach the state BEFORE the first paint — which is "no
	# override at all", not "the old hex written into the meta". A prop left
	# carrying an override it never had would pin the library's own colour into
	# every save file from then on.
	var mate_depth := Sandbox.undo_depth()
	await tap(KEY_Z)
	await frames(8)
	note("    stack after two presses: %d deep, %s"
			% [Sandbox.undo_depth(), Sandbox.undo_labels()])
	check("the next Z is the 'as built' paint on the second crate",
			Sandbox.undo_depth() == mate_depth - 1)
	# Walk back until the first crate's own paint is undone.
	for i in 6:
		if not SandboxProp.is_overridden(crate):
			break
		await tap(KEY_Z)
		await frames(6)
	check("Z eventually reaches the crate as the library exported it",
			SandboxTool.mesh_of(crate).material_override == base_mat
					and SandboxProp.tint_of(crate) != "#c94f3d",
			"tint '%s', wearing %s" % [SandboxProp.tint_of(crate),
					SandboxTool.mesh_of(crate).material_override])
	check("...with NO override left on it at all, not the old value written back",
			not SandboxProp.is_overridden(crate),
			"material=%s mass=%s tint=%s"
					% [crate.has_meta(SandboxProp.META_KIND),
							crate.has_meta(SandboxProp.META_MASS),
							crate.has_meta(SandboxProp.META_TINT)])
	await shot("undone")


# =====================================================================
#  6. ...and both survive a save / clear / load round trip
# =====================================================================
func _t6_saveload() -> void:
	note("--- 6. save and load ------------------------------------------------")
	if tool == null or crate == null:
		return
	# Paint it blue and make it concrete, so the slot has to carry BOTH.
	tool.set_setting("colour", float(SandboxProp.SWATCHES.find("#3d6ec9")))
	tool.set_setting("material", float(SandboxProp.KINDS.find("concrete")))
	await frames(2)
	check("clicked it blue", await click_prop(crate, 3.6))
	check("the crosshair is still on it", await aim_from_ring(crate, 3.6))
	await click(MOUSE_BUTTON_RIGHT)
	await frames(6)
	var uid := SandboxProp.ensure_uid(crate)
	var want_mass := SandboxProp.mass_of(crate)
	note("    saving a blue concrete crate: %.1f kg, uid %d" % [want_mass, uid])
	check("it is blue concrete before the save",
			SandboxProp.tint_of(crate) == "#3d6ec9"
					and SandboxProp.kind_of(crate) == "concrete")

	check("saved to a slot", Sandbox.save_slot("colour_slot"))
	Sandbox.cleanup()
	await frames(8)
	check("the yard is empty", Props.all_props().is_empty(),
			"%d props" % Props.all_props().size())
	check("the slot loads back", Sandbox.load_slot("colour_slot"))
	await frames(8)

	var back := SandboxProp.by_uid(_tree, "prop", uid) as RigidBody3D
	check("the crate came back, and is the same crate", back != null)
	if back == null:
		return
	crate = back
	check("IT IS STILL BLUE", SandboxProp.tint_of(back) == "#3d6ec9",
			SandboxProp.tint_of(back))
	check("...and still concrete", SandboxProp.kind_of(back) == "concrete",
			SandboxProp.kind_of(back))
	check("...still wearing the shared (concrete, blue) material",
			SandboxTool.mesh_of(back).material_override
					== Props.shared_material("concrete", "#3d6ec9"))
	check("...still at the mass concrete gave it",
			is_equal_approx(SandboxProp.mass_of(back), want_mass)
					and is_equal_approx(back.mass, want_mass),
			"%.2f kg, saved at %.2f" % [SandboxProp.mass_of(back), want_mass])
	check("...and still sliding like concrete",
			back.physics_material_override != null and is_equal_approx(
					back.physics_material_override.friction,
					Props.physics_material("concrete").friction),
			"%.3f" % back.physics_material_override.friction)
	await shot("loaded")


# =====================================================================
#  7. one crate out of a welded assembly, not the group's root
# =====================================================================
## A welded member has no colliders of its own — the ray hits a shape merged
## onto whichever member the solver made root — so a tool that did not resolve
## the hit would repaint the wrong crate every time. This is the case that
## catches it.
func _t7_welded() -> void:
	note("--- 7. inside a welded assembly -------------------------------------")
	await clear_props()
	Sandbox.cleanup()
	await frames(4)
	var a := await place("prop_crate_wood", 0.0, 0.0)
	var b := await place("prop_girder_metal_short", 1.4, 0.0)
	await pick_tool("Weld")
	check("clicked the crate", await click_prop(a, 4.0))
	check("clicked the girder", await click_prop(b, 4.0))
	await frames(6)
	check("they are welded", constraints_of("weld") == 1,
			"%d welds" % constraints_of("weld"))
	var root := WeldLink.root_of(a)
	note("    the weld group's root is %s" % [root])

	await pick_tool("Colour")
	tool = mount.active() as ColourTool
	tool.set_setting("colour", float(SandboxProp.SWATCHES.find("#d9b83a")))
	await frames(2)
	check("clicked the CRATE inside the assembly", await click_prop(a, 4.0))
	await frames(4)
	check("the crate went yellow", SandboxProp.tint_of(a) == "#d9b83a",
			SandboxProp.tint_of(a))
	check("...and the girder it is welded to did NOT",
			SandboxProp.tint_of(b) != "#d9b83a",
			"girder tint '%s'" % SandboxProp.tint_of(b))
	# ...and the other way round, so this cannot pass by accident on whichever
	# member the solver happened to make root: paint the GIRDER a different
	# colour and both must keep their own.
	tool.set_setting("colour", float(SandboxProp.SWATCHES.find("#3fa66b")))
	await frames(2)
	check("clicked the GIRDER inside the same assembly", await click_prop(b, 4.0))
	await frames(4)
	check("the girder went green", SandboxProp.tint_of(b) == "#3fa66b",
			SandboxProp.tint_of(b))
	check("...and the crate stayed yellow", SandboxProp.tint_of(a) == "#d9b83a",
			SandboxProp.tint_of(a))
	check("...so two members of ONE welded body wear two different materials",
			SandboxTool.mesh_of(a).material_override
					!= SandboxTool.mesh_of(b).material_override,
			"root was %s" % [root])
	await aim_from_ring(a, 4.0)
	await shot("welded_pair")
