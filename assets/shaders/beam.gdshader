shader_type spatial;

// THE GRIP BEAM — ART_DIRECTION.md §3 ("Grip Beam #3db8f2, core #d0f0ff,
// additive glow") and §4 ("glow tuned so ONLY the Grip Beam, tool zaps and
// thruster flames bloom").
//
// Drawn on a unit tube (CylinderMesh, no caps) that the tool stretches between
// the emitter ring and the grab point every frame. Two instances of this shader
// make the beam: a thin hot CORE and a wider soft HALO, see mat_beam_core.tres /
// mat_beam_halo.tres.
//
// COLOUR SPACE. NOTES.md records that Godot 4.7 linearises a Color pushed into a
// vec3 shader uniform, which double-converts palette hexes. These uniforms are
// therefore plain vec3 with NO source_color hint and the .tres files hand them
// LINEAR Vector3 values, which no code path touches. Do not "fix" them to Color.
//
// BRIGHTNESS BUDGET. glow_hdr_threshold is 1.5 (pre-exposure, linear) and the
// environment's brightest pixel is 1.28, so everything above 1.5 belongs to this
// shader. tonemap is Linear at exposure 0.7, so a channel clips to 255 at 1.43
// linear. #3db8f2 is red-starved (linear r = 0.047), which is what lets the beam
// blow past the glow threshold on luminance while its RED channel stays far
// below 255 — i.e. it blooms without ever producing the pure white hard rule 4
// forbids. Keep any energy increase on the blue-dominant colours.

// cull_back, NOT cull_disabled, and that is a brightness decision rather than a
// performance one. A convex tube drawn double-sided under blend_add contributes
// TWICE at every pixel, which doubles the red channel too - measured, a beam
// jammed at full load put 1,818 pixels of one frame at pure #ffffff, which hard
// rule 4 forbids outright. One layer halves the budget problem and the energies
// below buy the brightness back on the blue-dominant end where it is free.
render_mode unshaded, blend_add, cull_back, depth_draw_never,
		shadows_disabled, fog_disabled, specular_disabled;

uniform vec3 core_color = vec3(0.63076, 0.87137, 1.0);    // linear #d0f0ff
uniform vec3 edge_color = vec3(0.04667, 0.47932, 0.88792); // linear #3db8f2
uniform float energy = 1.0;
// How fast the tube fades toward its silhouette. Low = a solid rod, high = a
// soft sleeve of light.
uniform float falloff = 0.6;
// How tightly the white core is confined to the middle of the tube.
uniform float core_bias = 1.6;
// Travelling ripple so the beam reads as energy in motion, not a painted stick.
uniform float ripple_amount = 0.14;
uniform float ripple_freq = 22.0;
uniform float ripple_speed = 7.0;

// PER-INSTANCE DIMMER, and the reason it exists rather than a second material.
// The third-person presentation (see grip_beam.gd, THE CARRY RINGS) hangs five
// travelling hoops on ONE shared mat_beam_ring.tres, and each of them needs its
// own brightness so it can fade in at the emitter and out at the prop. An
// `instance uniform` is per-MeshInstance3D data on a shared resource - the same
// trick prop_state.gdshader already uses for twelve crates flashing off one
// material. Defaults to 1.0, so the core and halo tubes are untouched by it.
instance uniform float gain = 1.0;

varying float v_along;

void vertex() {
	v_along = UV.y;
}

void fragment() {
	// 1 at the middle of the tube (surface facing the eye), 0 at the silhouette.
	float centre = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float shape = pow(centre, falloff);
	vec3 col = mix(edge_color, core_color, pow(centre, core_bias));
	float ripple = 1.0 - ripple_amount
			+ ripple_amount * sin(v_along * ripple_freq - TIME * ripple_speed);
	ALBEDO = col * energy * gain * shape * ripple;
	ALPHA = 1.0;
}
