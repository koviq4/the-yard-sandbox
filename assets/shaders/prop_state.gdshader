shader_type spatial;

// "EVERY PHYSICS STATE IS VISIBLE" — ART_DIRECTION.md hard rule 6: grabbed props
// tint along the beam colour; frozen props get a brief cyan shimmer and a faint
// steady sheen.
//
// This is ONE shared resource (assets/materials/mat_prop_state.tres) hung on a
// prop's MeshInstance3D as `material_overlay` — an instance-level override, per
// §9 — and never a new material resource per prop. The three state amounts are
// `instance uniform`s, i.e. per-instance data in the instance buffer, so twelve
// frozen crates each animate their own flash off the same single material.
//
// It is an ADDITIVE overlay pass over whatever the prop's real material drew, so
// the prop keeps its honest wood/metal/plastic read (hard rule 5) and merely
// gains a coloured sheen. Weighted toward the silhouette (rim) rather than a
// flat wash, so a tinted crate still reads as a crate.
//
// ---------------------------------------------------------------------------
// HARD RULE 6 vs HARD RULE 5: WHY THE FACE-ON TERM IS SMALL AND BROKEN UP
// ---------------------------------------------------------------------------
// ADDITIVE LIGHT DESATURATES A MID-TONE. That is not a tuning opinion, it is
// arithmetic: a flat `k * freeze_color` raises the blue and green channels of a
// warm surface far more than the red one, so past a certain k every material in
// the game converges on the same sage grey-blue no matter what it is made of.
// At the k = 0.20 this shader used to carry, a lit wood crate face went
// rgb(141,115,79) -> rgb(150,152,138) — a 70/255 shift, which is the same
// distance as wood-to-concrete. Frozen wood was no longer nearer to wood than to
// concrete, and that fails hard rule 5 for as long as the prop is pinned.
//
// So the steady sheen is built from three terms instead of one wash:
//
//   * FACE_BASE — a very small flat term, all a square-on surface gets. Sized so
//     the total face-on shift stays well inside the distance between two of §5's
//     material families, which is the operational form of "you can still tell
//     what it is made of" (tests/scenarios/prop_frozen.gd measures exactly that,
//     as a nearest-neighbour classification against all four unfrozen kinds).
//   * FACE_FROST * crystal — a HIGH-FREQUENCY mask, so what the small remaining
//     budget buys is frost crystals sitting ON the grain rather than a wash
//     poured OVER it. The grain shows between them; the mask ADDS surface
//     variation instead of flattening it, which is the difference the sd check
//     in prop_frozen.gd reads.
//   * RIM_GAIN * rim — the silhouette, which is where the weight now sits. A rim
//     is free under hard rule 5 (it is not covering the material, it is edging
//     it) and it is what makes a frozen prop obviously frozen ACROSS A ROOM,
//     where a face-on wash is exactly the thing that reads as "recoloured".
//
// CEILING SAFETY (§2.4): the added values are blue-dominant and the red channel
// of both colours stays low, so a tinted prop cannot reach #f2f3f0 in all three
// channels, let alone pure white. The freeze FLASH is deliberately allowed past
// the 1.5 glow threshold for ~0.35 s — that is the "brief shimmer" the rule
// asks for, and §4 reserves the range above 1.5 for exactly this kind of thing.

render_mode unshaded, blend_add, depth_draw_never, shadows_disabled,
		fog_disabled, specular_disabled;

uniform vec3 grab_color = vec3(0.04667, 0.47932, 0.88792);   // linear #3db8f2
uniform vec3 freeze_color = vec3(0.19462, 0.7454, 0.88792);  // linear #7ae0f2

// THE FROST MASK IS CUBE-PROJECTED FROM OBJECT SPACE, NOT FROM UV.
//
// UV was the first version and it was wrong for one specific reason: this
// overlay does not only land on props. It also lands on RAGDOLL LIMBS, whose
// proxy meshes are not unwrapped the way §5's props are (props_lib.unwrap_box
// cube-projects all 93 of them at 1 UV unit per metre; a limb capsule has
// whatever UV it was generated with). Measured: with a UV mask, a frozen forearm
// moved its blue-excess by +0.0209 against ragdoll_freeze.gd's 0.03 bar, because
// the whole limb sampled one constant point of the noise and got only the flat
// base term.
//
// Object space is 1 unit = 1 metre by the export convention (BRIEF.md), so
// projecting it onto the two axes the surface faces least gives the same
// WORLD-SCALE frequency the UV version had — a crystal on a 4 m road slab is the
// same size as one on a 1 m crate — with no dependence on how the mesh happens
// to be unwrapped.
uniform float frost_scale = 30.0;
uniform float frost_lo = 0.60;
uniform float frost_hi = 0.78;
// The average value of `crystal` over a surface, which is what a fragment
// smaller than a noise cell has to fade to. Without that fade the crystals
// alias into a shimmer on anything more than a few metres away, and — the part
// that matters for the bars in prop_frozen.gd — the measured mean would drift
// with camera distance. Fading to the mean keeps it distance-independent.
uniform float frost_mean = 0.089;

varying vec3 obj_pos;
varying vec3 obj_nrm;

instance uniform float grab = 0.0;    // 0..1, held on the beam
instance uniform float frozen = 0.0;  // 0..1, the steady sheen
instance uniform float flash = 0.0;   // 0..3, the brief freeze shimmer

// See the header. These three are measured in tests/scenarios/prop_frozen.gd,
// which asserts BOTH bars off the same frames — big enough to read, small enough
// that a frozen prop is still nearest to its own material.
//
// THEY ARE UNIFORMS RATHER THAN CONSTANTS SO THE OLD WASH CAN BE PUT BACK AT
// RUNTIME. prop_frozen.gd's calibration section sets them to the values this
// shader shipped with before (0.20 flat / no crystals / 0.85 rim), re-photographs
// the same crate through the same renderer, and asserts that the material read
// is LOST — so the bars above are proved to bite on every run rather than once
// by hand.
// MEASURED, not guessed: `face_base + face_frost * frost_mean` = 0.060 is the
// average face-on term, and prop_frozen.gd reads what that buys — a 22-25/255
// shift on a lit face, about a third of the distance between two of §5's
// material families, against the 0.20 flat wash's 70/255, which was the whole
// distance from wood to concrete.
uniform float face_base = 0.030;   // what a square-on surface gets everywhere
uniform float face_frost = 0.34;   // ...plus this, on the crystals only
uniform float rim_gain = 1.00;     // the silhouette, where the weight now sits

// A RAGDOLL LIMB'S PROXY SHELL IS THE ONE SURFACE THIS DOES NOT APPLY TO, and
// it keeps the flat 0.20 the props have just given up.
//
// `limb_proxy.gdshader` is an additive pass that adds ZERO: the shell exists
// only to carry this overlay, because a ragdoll is one skinned mesh and tinting
// it would tint the whole body instead of the arm you froze. So there is no
// material underneath the shell for hard rule 5 to protect — the argument that
// bought the props their faint frost simply does not apply — while
// ragdoll_freeze.gd's hard-rule-6 bar (a frozen limb's blue-excess must move by
// more than 0.03) IS measured on it, and the frost budget misses it: the same
// limb read +0.0125 with the prop settings and needs the flat term to clear it.
uniform float shell_face = 0.20;
instance uniform float shell = 0.0;   // 1.0 on a ragdoll limb's state shell

float h21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = h21(i);
	float b = h21(i + vec2(1.0, 0.0));
	float c = h21(i + vec2(0.0, 1.0));
	float d = h21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	obj_pos = VERTEX;
	obj_nrm = NORMAL;
}

void fragment() {
	float facing = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.0);
	// Cube projection: drop the axis the surface faces most.
	vec3 an = abs(normalize(obj_nrm));
	vec2 fp = obj_pos.xy;
	if (an.x >= an.y && an.x >= an.z) {
		fp = obj_pos.yz;
	} else if (an.y >= an.z) {
		fp = obj_pos.xz;
	}
	fp *= frost_scale;
	float n = vnoise(fp) * 0.55 + vnoise(fp * 2.71 + vec2(17.0, 5.0)) * 0.45;
	float crystal = smoothstep(frost_lo, frost_hi, n);
	// Fade to the mask's own average once a noise cell is smaller than a pixel.
	float cell = max(fwidth(fp.x), fwidth(fp.y));
	crystal = mix(crystal, frost_mean, clamp(cell * 1.5, 0.0, 1.0));
	float face = mix(face_base + face_frost * crystal, shell_face,
			clamp(shell, 0.0, 1.0));
	// The grab tint is unchanged: it is a TRANSIENT state (you are holding the
	// thing, in the middle of the screen, with a beam attached to it) and it was
	// measured onto a lit oak face at rgb(170,125,72) -> rgb(158,134,110).
	ALBEDO = grab_color * grab * (0.16 + 0.90 * rim)
			+ freeze_color * (frozen * (face + rim_gain * rim)
					+ flash * (0.55 + 0.45 * rim));
	ALPHA = 1.0;
}
