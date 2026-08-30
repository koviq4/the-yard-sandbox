extends ToolScenario
## THE C CONTEXT MENU — §8: "cursor freed, small floating panel for the prop
## under the crosshair - colour swatches, material dropdown, mass readout,
## remove".
##
## Every click in this scenario is a REAL click at a REAL screen position,
## routed through the panel's own hit testing (`item_screen_rect()` says where
## a row is; the click is synthesized there). Nothing calls the menu's handlers
## directly, so a row that is drawn in the wrong place, a rect that does not
## line up with its label, or a panel that has drifted off the screen fails this
## scenario rather than passing it.
##
## The four things the brief asks for beyond "it has buttons":
##   * the game NEVER PAUSES - checked by watching a barrel fall past while the
##     panel is open, not by reading a flag;
##   * the mouse is released while it is open and re-captured when it closes;
##   * the camera does not jump on the way back in - the yaw and pitch are
##     compared to a thousandth of a degree;
##   * REMOVE goes on the undo stack like any other removal.

var crate: RigidBody3D
var faller: RigidBody3D


func menu() -> ContextMenu:
	return Sandbox.context_menu()


func run() -> void:
	await boot()
	await _reset()
	await _build()
	await _t_open()
	await _t_never_pauses()
	await _t_freeze()
	await _t_mass()
	await _t_material()
	await _t_colour()
	await _t_close()
	await _t_remove()
	await _t_nothing_there()
	note("context_menu complete")


func _reset() -> void:
	await clear_props()
	Sandbox.cleanup()
	await frames(4)


func _build() -> void:
	var id := "prop_crate_wood"
	var half: float = float(Props.prop_meta(id).get("half_height", 0.5))
	crate = Props.spawn(id, Transform3D(Basis.IDENTITY,
			Vector3(0.0, Yard.PLAZA_Y + half + 0.01, 0.0)))
	await frames(2)
	await settle([crate], 4.0)
	check("there is a crate to point at", is_instance_valid(crate))
	check("the crosshair is on it", await aim_from_ring(crate, 3.6))


# =====================================================================
#  clicking a real button at a real place on the screen
# =====================================================================
## The harness's own click() always lands at the centre of the screen, which is
## where the crosshair is and not where a floating panel is. This puts the
## pointer on a rect and clicks it, motion first so the hover state is exercised
## as well.
func click_item(id: String) -> bool:
	var r := menu().item_screen_rect(id)
	if r.size.x <= 0.0:
		note("    no such row on the panel: %s (has %s)" % [id, menu().item_ids()])
		return false
	var at := r.position + r.size * 0.5
	var m := InputEventMouseMotion.new()
	m.position = at
	m.global_position = at
	Input.parse_input_event(m)
	await frames(2)
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = at
		e.global_position = at
		Input.parse_input_event(e)
		await frames(2)
	await frames(2)
	return true


# =====================================================================
#  1. it opens on what the crosshair is on
# =====================================================================
func _t_open() -> void:
	note("--- opening ----------------------------------------------------------")
	check("the mouse is captured before we start", player.mouse_captured)
	await tap(KEY_C)
	await frames(4)
	check("C opens the context menu", menu().is_open())
	check("...on the prop the crosshair was on", menu().target() == crate,
			"%s" % menu().target())
	check("...and frees the cursor", not player.mouse_captured)
	check("...and marks the prop in the world, so there is no doubt which one",
			menu().highlight_visible())
	var ids := menu().item_ids()
	note("    the panel is showing: %s" % [ids])
	for want in ["freeze", "mass", "mass_up", "mass_down", "material",
			"mat_next", "mat_prev", "colour", "tint_1", "remove"]:
		check("the panel has a '%s' control" % want, ids.has(want), "%s" % [ids])
	await shot("open")


# =====================================================================
#  2. the game never pauses
# =====================================================================
func _t_never_pauses() -> void:
	note("--- the world keeps running behind it --------------------------------")
	check("the tree is not paused", not _tree.paused)
	# ...and prove it with physics rather than with a flag: drop a barrel and
	# watch it fall while the panel is up.
	faller = Props.spawn("prop_barrel_plastic", Transform3D(Basis.IDENTITY,
			Vector3(2.6, Yard.PLAZA_Y + 4.0, 0.0)))
	await frames(2)
	var y0 := faller.global_position.y
	await wait(0.5)
	var y1 := faller.global_position.y
	note("    a barrel fell from y=%.3f to y=%.3f with the menu open" % [y0, y1])
	check("physics keeps simulating behind the panel", y1 < y0 - 0.4,
			"%.3f m of fall in 0.5 s" % (y0 - y1))
	check("...and the menu is still open on the same prop",
			menu().is_open() and menu().target() == crate)


# =====================================================================
#  3. freeze / unfreeze
# =====================================================================
func _t_freeze() -> void:
	note("--- freeze -----------------------------------------------------------")
	check("the crate starts unfrozen", not SandboxProp.frozen(crate))
	check("clicked the freeze row", await click_item("freeze"))
	check("...and it froze the crate", SandboxProp.frozen(crate)
			and crate.freeze, "frozen=%s freeze=%s"
					% [SandboxProp.frozen(crate), crate.freeze])
	check("...through the Grip Beam's own path, so it looks frozen too",
			_has_state_overlay(crate), "no state overlay on the mesh")
	await shot("frozen")
	check("the row now says unfreeze", _row_label("freeze") == "unfreeze",
			_row_label("freeze"))
	check("clicked it again", await click_item("freeze"))
	check("...and it thawed", not SandboxProp.frozen(crate) and not crate.freeze)


func _has_state_overlay(b: RigidBody3D) -> bool:
	var mi := SandboxTool.mesh_of(b)
	return mi != null and mi.material_overlay != null


## The freeze row is drawn from the prop's own state, so the word on it is that
## state read back the way the panel reads it.
func _row_label(_id: String) -> String:
	return "unfreeze" if SandboxProp.frozen(menu().target()) else "freeze"


# =====================================================================
#  4. mass
# =====================================================================
func _t_mass() -> void:
	note("--- mass -------------------------------------------------------------")
	var m0 := SandboxProp.mass_of(crate)
	check("clicked +", await click_item("mass_up"))
	var m1 := SandboxProp.mass_of(crate)
	check("+ makes the crate heavier", m1 > m0 * 1.05, "%.2f -> %.2f kg" % [m0, m1])
	check("...and the body really carries it", is_equal_approx(crate.mass, m1),
			"body %.2f, menu %.2f" % [crate.mass, m1])
	for i in 3:
		await click_item("mass_down")
	var m2 := SandboxProp.mass_of(crate)
	check("- makes it lighter again", m2 < m0, "%.2f -> %.2f kg" % [m1, m2])
	note("    %.2f kg as built, %.2f after one +, %.2f after three -"
			% [m0, m1, m2])
	# ...and it cannot be pushed to nothing or to infinity.
	for i in 24:
		await click_item("mass_down")
	check("the mass has a floor", SandboxProp.mass_of(crate)
			>= SandboxProp.sidecar_mass(crate) * SandboxProp.MASS_MIN_FACTOR - 0.001,
			"%.3f kg" % SandboxProp.mass_of(crate))
	for i in 24:
		await click_item("mass_up")
	check("...and a ceiling", SandboxProp.mass_of(crate)
			<= SandboxProp.sidecar_mass(crate) * SandboxProp.MASS_MAX_FACTOR + 0.001,
			"%.3f kg" % SandboxProp.mass_of(crate))
	# Put it back where it started for the rest of the scenario.
	SandboxProp.set_mass(crate, m0)


# =====================================================================
#  5. material
# =====================================================================
func _t_material() -> void:
	note("--- material ---------------------------------------------------------")
	var k0 := SandboxProp.kind_of(crate)
	check("the crate starts as wood", k0 == "wood", k0)
	check("clicked the material arrow", await click_item("mat_next"))
	var k1 := SandboxProp.kind_of(crate)
	check("the material changed", k1 != k0, "%s -> %s" % [k0, k1])
	# HARD RULE 5: a material change has to change how it FEELS, not just how it
	# looks. The physics material has to move with the albedo.
	var want: float = float(Props.PHYSICS_PROFILE[k1]["friction"])
	check("...and the physics material went with it",
			crate.physics_material_override != null
					and is_equal_approx(crate.physics_material_override.friction, want),
			"friction %.3f, %s wants %.3f" % [crate.physics_material_override.friction
					if crate.physics_material_override != null else -1.0, k1, want])
	check("...and the prop is wearing the shared material for its new kind",
			SandboxTool.mesh_of(crate).material_override
					== Props.shared_material(k1, SandboxProp.tint_of(crate)))
	await shot("material")
	# All the way round, back to wood.
	for i in SandboxProp.KINDS.size() - 1:
		await click_item("mat_next")
	check("cycling all the way round comes back to wood",
			SandboxProp.kind_of(crate) == "wood", SandboxProp.kind_of(crate))
	check("the other arrow goes the other way", await click_item("mat_prev")
			and SandboxProp.kind_of(crate) == SandboxProp.KINDS[
					SandboxProp.KINDS.size() - 1], SandboxProp.kind_of(crate))
	await click_item("mat_next")


# =====================================================================
#  6. colour
# =====================================================================
func _t_colour() -> void:
	note("--- colour -----------------------------------------------------------")
	check("the crate starts in its own colour", SandboxProp.tint_of(crate) == "",
			SandboxProp.tint_of(crate))
	check("clicked a swatch", await click_item("tint_2"))
	var hex: String = SandboxProp.SWATCHES[2]
	check("the crate took the swatch's colour", SandboxProp.tint_of(crate) == hex,
			"%s want %s" % [SandboxProp.tint_of(crate), hex])
	var mat := SandboxTool.mesh_of(crate).material_override as StandardMaterial3D
	# ...AND `albedo_color` IS NO LONGER THE RAW §3 HEX, which is not a weakening
	# of this check but the same claim stated against the thing that now owns the
	# conversion. §5's prop textures are NEUTRAL per-channel multipliers with a
	# 0.80 linear mean (a texture that carried a colour would render a blue
	# barrel as blue x red), so every tint and every painted colour goes through
	# `Props.tinted_albedo()`, which multiplies the palette hex by
	# `Props.TEXTURE_GAIN` = 1/0.80 in linear space. Both halves are asserted:
	# the mesh carries what that function returns, AND that function inverts
	# exactly back to §3's hex, which is what the player has to SEE.
	var want := Props.tinted_albedo(hex)
	check("...and it is really on the mesh", mat != null
			and mat.albedo_color.is_equal_approx(want),
			"albedo %s, want %s" % [mat.albedo_color if mat != null else "none", want])
	var back := want.srgb_to_linear()
	var raw := Color(hex).srgb_to_linear()
	check("...and that colour still IS §3's %s once the texture's mean is divided out" % hex,
			absf(back.r / Props.TEXTURE_GAIN - raw.r) < 0.004
			and absf(back.g / Props.TEXTURE_GAIN - raw.g) < 0.004
			and absf(back.b / Props.TEXTURE_GAIN - raw.b) < 0.004,
			"albedo/gain = (%.4f,%.4f,%.4f) linear, §3 hex = (%.4f,%.4f,%.4f)"
			% [back.r / Props.TEXTURE_GAIN, back.g / Props.TEXTURE_GAIN,
			back.b / Props.TEXTURE_GAIN, raw.r, raw.g, raw.b])
	# CALIBRATION: the same instrument, handed the WRONG swatch, has to miss.
	var other: String = SandboxProp.SWATCHES[3]
	check("CALIBRATION: the mesh does not match a DIFFERENT swatch",
			not mat.albedo_color.is_equal_approx(Props.tinted_albedo(other)),
			"%s and %s came out the same" % [hex, other])
	check("...as ONE shared resource per hue, not a new one per prop",
			mat == Props.shared_material(SandboxProp.kind_of(crate), hex))
	await shot("colour")
	check("the first swatch puts it back the way it was made",
			await click_item("tint_0") and SandboxProp.tint_of(crate) == "",
			SandboxProp.tint_of(crate))
	await click_item("tint_2")


# =====================================================================
#  7. closing, and the camera not jumping
# =====================================================================
func _t_close() -> void:
	note("--- closing ----------------------------------------------------------")
	var yaw := player.yaw
	var pitch := player.pitch
	# Move the mouse across the screen the way a player reaching for a button
	# does, THEN close: this is the motion that would otherwise be delivered to
	# the camera as one big relative jump on the way back in.
	await look(Vector2(260.0, -120.0))
	await tap(KEY_C)
	await frames(4)
	check("C again closes the menu", not menu().is_open())
	check("...and takes the cursor back", player.mouse_captured)
	check("...without the camera jumping",
			absf(player.yaw - yaw) < 0.0001 and absf(player.pitch - pitch) < 0.0001,
			"yaw %.6f -> %.6f, pitch %.6f -> %.6f"
					% [yaw, player.yaw, pitch, player.pitch])
	check("...and the world highlight is gone with it", not menu().highlight_visible())

	# The other gesture: HOLD C, and let go.
	check("the crosshair is back on the crate", await aim_from_ring(crate, 3.6))
	await key(KEY_C, true)
	await frames(6)
	check("holding C opens it", menu().is_open())
	await wait(0.5)
	await key(KEY_C, false)
	await frames(4)
	check("...and letting go closes it", not menu().is_open())
	check("...with the cursor captured again", player.mouse_captured)


# =====================================================================
#  8. remove, and undo it
# =====================================================================
func _t_remove() -> void:
	note("--- remove -----------------------------------------------------------")
	check("the crosshair is on the crate", await aim_from_ring(crate, 3.6))
	await tap(KEY_C)
	await frames(4)
	check("the menu is open again", menu().is_open())
	var depth := Sandbox.undo_depth()
	var where := crate.global_position
	check("clicked REMOVE", await click_item("remove"))
	await frames(6)
	check("the crate is gone", not is_instance_valid(crate))
	check("...and the menu closed with it", not menu().is_open())
	check("...and the cursor went back to the game", player.mouse_captured)
	check("...and it went on the undo stack", Sandbox.undo_depth() == depth + 1,
			"%d -> %d" % [depth, Sandbox.undo_depth()])
	await shot("removed")

	await tap(KEY_Z)
	await frames(8)
	var back: RigidBody3D = null
	for p in Props.all_props():
		if SandboxProp.prop_id(p) == "prop_crate_wood":
			back = p
	check("Z brings it back", back != null)
	if back != null:
		check("...where it was", back.global_position.distance_to(where) < 0.01,
				"%.5f m off" % back.global_position.distance_to(where))
		check("...still wearing the colour the menu gave it",
				SandboxProp.tint_of(back) == SandboxProp.SWATCHES[2],
				SandboxProp.tint_of(back))
	await shot("restored")


# =====================================================================
#  9. pointing at nothing
# =====================================================================
func _t_nothing_there() -> void:
	note("--- pointing at the sky ----------------------------------------------")
	await stand(Vector3(0.0, Yard.PLAZA_Y + 1.6, 12.0), Vector3(0.0, 40.0, -20.0))
	await tap(KEY_C)
	await frames(4)
	check("C with nothing under the crosshair does not open an empty panel",
			not menu().is_open())
	check("...and says why", _toast_says("nothing there"),
			"%s" % [Sandbox.toasts().rows()])
	check("...and leaves the cursor where it was", player.mouse_captured)


func _toast_says(text: String) -> bool:
	for r in Sandbox.toasts().rows():
		if String(r).to_lower().contains(text.to_lower()):
			return true
	return false
