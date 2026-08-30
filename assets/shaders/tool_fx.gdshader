shader_type spatial;

// TOOL EFFECT SHADER — the Multi-Tool zap (§3 "#f2d43d spark burst + afterglow
// ring") and any other additive tool flourish. One shader, one material, driven
// entirely by VERTEX COLOUR, so a single MeshInstance3D can hold sparks at
// fourteen different brightnesses without fourteen materials.
//
// COLOUR SPACE. Same rule as beam.gdshader: `tint` is a plain vec3 with no
// source_color hint and mat_tool_zap.tres hands it a LINEAR Vector3, because
// Godot 4.7 linearises a Color pushed into a vec3 uniform and would convert it
// twice. See NOTES.md.
//
// BRIGHTNESS BUDGET. §4 reserves everything above glow_hdr_threshold 1.5 for the
// beam, tool zaps and thruster flames, and hard rule 4 forbids a pure white
// pixel. The zap gets there the same way the beam does, in the opposite
// direction: #f2d43d is BLUE-starved (linear b = 0.047), so the effect can cross
// the glow threshold on luminance while its blue channel stays far from 255 and
// the bloom it feeds is yellow rather than white. Raising `tint`'s blue, or
// making this cull_disabled with overlapping geometry, both spend that budget.
// cull_disabled, WHERE beam.gdshader IS cull_back, AND THE DIFFERENCE IS THE
// GEOMETRY. The beam is a convex TUBE: drawn double-sided, every pixel gets the
// front wall and the back wall added together, which doubles the red channel and
// broke hard rule 4. Everything this shader draws is FLAT - a ring band lying on
// a surface, and camera-facing spark quads - so only one side is ever visible at
// a pixel and double-sided costs nothing. It also fixes a real bug: the ring's
// winding depends on which side of the surface you are standing on, and under
// cull_back half of every zap in the game was invisible (measured on a real weld
// frame: the ring gone entirely, and the sparks reduced to a few dots).
render_mode unshaded, blend_add, cull_disabled, depth_draw_never,
		shadows_disabled, fog_disabled, specular_disabled;

uniform vec3 tint = vec3(0.88788, 0.65842, 0.04666);   // linear #f2d43d
// PER-INSTANCE brightness, for geometry that carries no vertex colour. The
// spark burst and the afterglow ring are built as ImmediateMesh and modulate
// themselves through COLOR; the Multi-Tool's discharge bolt is a plain
// CylinderMesh, which has no vertex colours at all, so it fades through this
// instead - and because it is an `instance uniform` it does that without a
// second material and without touching anything else drawn with this one.
instance uniform float boost = 1.0;
// CROSS-SECTION FADE, and it is what makes the zap YELLOW instead of white.
//
// The effect is additive and unshaded, so a flat quad at one brightness writes
// the SAME value to every one of its pixels - and to bloom at all it has to be
// bright enough that red and green both clip, which is a white core with no
// fringe. Measured on a real weld frame at a flat energy of 2.35: rgb(255, 255,
// 175), i.e. §3's `#f2d43d` rendered as pale white. Fading across the width of
// each spark and each ring band (UV.x is the cross-section coordinate, set by
// tool_zap.gd) confines the clipped core to a thin centreline and lets the body
// of the effect land on the palette hex. Same argument as beam.gdshader's
// core_bias, one dimension down.
//
// Left at 0 for geometry whose UVs do not mean that - the Multi-Tool's discharge
// bolt is a CylinderMesh whose u runs around the circumference.
instance uniform float cross_fade = 0.0;

void fragment() {
	float profile = mix(1.0, 1.0 - abs(UV.x * 2.0 - 1.0), cross_fade);
	ALBEDO = tint * COLOR.rgb * boost * profile;
	ALPHA = 1.0;
}
