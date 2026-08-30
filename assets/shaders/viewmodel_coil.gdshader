shader_type spatial;

// The Grip Beam viewmodel's field coils — ART_DIRECTION.md §5, "a chunky
// two-handed emitter with glowing coils (beam color)".
//
// NOT unshaded: the coils are physical rings on a physical tool, so they take
// the sun and the sky ambient like the rest of the model and only the EMISSION
// is driven. There is exactly one viewmodel in the world, so plain uniforms are
// the right instrument here — no instance data, no per-part resources.
//
// IDLE vs FIRING. Idle sits at the beam's CORE hex #d0f0ff, dim: the coils are
// visibly live but they do not bloom, so the tool never interferes with a frame
// that is measuring the environment. Firing crossfades to the saturated beam hex
// #3db8f2 and burns. That is also why the hot colour is the red-starved one —
// see assets/shaders/beam.gdshader for the full budget.
//
// =====================================================================
//  THE ENERGY CEILING, AND THE TURQUOISE THAT LIVED ABOVE IT
// =====================================================================
// AT hot_energy 2.6 THIS SHADER RENDERED #58f8f8, AND THAT IS TWO SEPARATE
// FAULTS, both measured on real pixels by an interaction critic:
//
//   * it is a TURQUOISE. green and blue both at 248, i.e. EQUAL. §3's Grip Beam
//     is #3db8f2, where blue leads green by 58 levels. §3 says derive tints and
//     shades from the palette and never invent hues, and turquoise is not in it.
//   * both of those channels are 5/255 ABOVE §2.4's brightest value (#f2f3f0,
//     i.e. 243), on a solid ring of pixels rather than as a bloom.
//
// AND THE TWO FAULTS ARE THE SAME FAULT. #3db8f2 in linear is (0.047, 0.479,
// 0.888). At energy 2.6 and exposure 0.7 that is (0.085, 0.872, 1.616) on the
// way to the framebuffer: the BLUE channel is far past 1.0 and clips, and the
// green, with the diffuse term on top of it, arrives just under. Two channels
// pinned at the top of the range have no hue left between them - the palette's
// 58-level lead is crushed to zero by the clamp, and what comes out the other
// side is cyan. You cannot make a colour "brighter" than its brightest channel;
// past that point you are only making it whiter, and here it went white in two
// channels and not the third.
//
// SO THE CEILING IS THE BLUE CHANNEL AT §2.4's 243, AND EVERYTHING ELSE FOLLOWS
// FROM IT. §3's #3db8f2 is rgb(61,184,242) - its own blue is already ONE LEVEL
// under the ceiling - so a LIT surface cannot render the hex itself and stay
// legal: the sun adds on top of the emission and pushes it over. What it can
// render, and what §3 explicitly allows ("derive tints and shades from these"),
// is a SHADE of it. fire_energy_heavy 0.80 renders rgb(54,167,218) measured on
// a real frame: g/b 0.766 and r/b 0.248 against the palette hex's 0.760 and
// 0.252, i.e. the same colour at 90% value, with room above it for the sun.
//
// The whole sweep those came out of is printed by
// tests/scenarios/critic_grip_weight.gd case 1, in one launch, and the shipped
// value is then asserted on real pixels - chromaticity against the palette, and
// no channel over the ceiling. The ignition still reads, because what was lost
// in peak brightness was bought back at the OTHER end: idle_energy came down
// with it, so the coils go from a dim pale ring to a saturated burning one.
//
// =====================================================================
//  ...AND THE COILS ARE HALF OF THE WEIGHT CHANNEL (§7, §5)
// =====================================================================
// `load` is the mass on the beam, 0..1 (GripBeam.mass_load()). A plank fires the
// coils at fire_energy_light and they sit almost steady; a 760 kg ramp drives
// them to fire_energy_heavy and the throb goes faster and deeper, so the tool
// visibly strains at what it is holding WHILE YOU ARE STANDING STILL. See THE
// WEIGHT CHANNEL in scripts/tools/grip_beam.gd for why that matters.
//
// specular_disabled is LOAD-BEARING, exactly as it is on mat_lamp.tres. Schlick's
// Fresnel goes to 1 at a grazing angle whatever F0 is, so a ring of shiny torus
// 0.2 m from the lens picked up the screenshot room's hanging omni and clipped
// 82 pixels of one audited frame to #ffffff - hard rule 4, broken by a highlight
// on a part that is already emissive and does not need one.
render_mode cull_back, shadows_disabled, specular_disabled;

uniform vec3 idle_color = vec3(0.63076, 0.87137, 1.0);   // linear #d0f0ff
uniform vec3 hot_color = vec3(0.04667, 0.47932, 0.88792); // linear #3db8f2
uniform float idle_energy = 0.20;
// Firing, empty of weight...
uniform float fire_energy_light = 0.38;
// ...and firing with the heaviest thing in the yard on the end of the beam.
uniform float fire_energy_heavy = 0.80;
// 0 = idle, 1 = firing. Driven by scripts/tools/grip_beam.gd.
uniform float charge = 0.0;
// 0 = a plank, 1 = a 760 kg ramp. Also driven by grip_beam.gd.
uniform float load = 0.0;
// Slow live throb so the tool never looks switched off. Under load it speeds up
// and deepens - that is the coils working, not a decoration.
//
// IT ONLY EVER DIPS. The obvious `1.0 + depth * sin(t)` puts the top of the
// cycle ABOVE the nominal energy, and the nominal energy here is sitting exactly
// on §3's beam hex with §2.4's ceiling a few levels above it - so a symmetric
// throb would spend half of every cycle over the line the energies were chosen
// to respect, and a pixel assertion on it would pass or fail on which frame the
// screenshot landed. `1.0 - depth * (0.5 + 0.5*sin(t))` rides from 1.0 down to
// 1.0 - depth and back, so the nominal value IS the peak, the ceiling holds on
// every frame of the cycle, and a straining coil reads as a coil GUTTERING under
// the load rather than as one flashing brighter than it can be.
uniform float throb = 0.06;
uniform float throb_load_depth = 2.2;   // multiplier on `throb` at full load
uniform float throb_rate = 3.1;
uniform float throb_rate_load = 10.0;   // rad/s at full load

void fragment() {
	float c = clamp(charge, 0.0, 1.0);
	float l = clamp(load, 0.0, 1.0);
	vec3 col = mix(idle_color, hot_color, c);
	float e = mix(idle_energy, mix(fire_energy_light, fire_energy_heavy, l), c);
	float depth = throb * (1.0 + throb_load_depth * c * l);
	float rate = mix(throb_rate, throb_rate_load, c * l);
	float t = 1.0 - depth * (0.5 + 0.5 * sin(TIME * rate));
	ALBEDO = col * 0.30;
	EMISSION = col * e * t;
	ROUGHNESS = 0.50;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}
