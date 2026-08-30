shader_type sky;

// The Yard sky — ART_DIRECTION.md §1/§3/§4.
// "Noon, forever": a saturated blue zenith falling to a pale horizon, with puffy
// FLAT-BOTTOMED clouds. The clouds are sampled on a horizontal plane at
// `cloud_height`, which is what gives real flat bottoms and correct perspective
// (they crowd together toward the horizon) instead of a dome-mapped smear.
//
// Deliberately time-invariant: no TIME term anywhere, so every harness
// screenshot of the same view is byte-identical and noon never moves.

// Colours are plain sRGB triples straight off the ART_DIRECTION.md palette and
// are converted to linear ONCE, in-shader, by s2l().
//
// GAMMA, THE HARD WAY. Godot 4.7 DOES linearise a Color assigned to a sky
// shader's vec3 uniform (the std140 filler runs srgb_to_linear on a Variant of
// type COLOR). Feeding it Color(...) from the .tscn therefore converted the
// palette twice - measured zenith came out rgb(17,52,138) against the palette's
// #3d7ac2 rgb(61,122,194), which is s2l() applied twice to within 1/255. The fix
// is to push these as **Vector3**, not Color: the Vector3 branch of that filler
// does no conversion at all, so what the shader receives is exactly the sRGB
// triple written in the .tscn, whatever the engine decides about Colors next.
group_uniforms colors;
uniform vec3 zenith_color = vec3(0.23922, 0.47843, 0.76078);
uniform vec3 horizon_color = vec3(0.72157, 0.83137, 0.90980);
uniform vec3 cloud_color = vec3(0.94118, 0.94902, 0.95686);
uniform vec3 cloud_base_color = vec3(0.66, 0.72, 0.80);
uniform vec3 ground_color = vec3(0.38, 0.44, 0.31);

group_uniforms sky_shape;
uniform float horizon_curve : hint_range(0.05, 2.0) = 0.42;
uniform float ground_curve : hint_range(0.5, 20.0) = 7.0;

group_uniforms clouds;
uniform float cloud_height = 850.0;
uniform float cloud_scale = 0.0016;
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.46;
uniform float cloud_edge : hint_range(0.01, 0.5) = 0.13;
uniform float cloud_horizon_fade : hint_range(0.0, 0.5) = 0.10;

group_uniforms exposure;
// The WorldEnvironment runs at tonemap_exposure 0.7 so lit surfaces land on their
// palette albedo. The sky is a background, not a lit surface, so it cancels that
// out here and renders at its palette values exactly. Keep = 1 / tonemap_exposure.
uniform float exposure_compensation = 1.4286;

group_uniforms sun;
uniform float sun_disc_cos = 0.9993;
uniform float sun_halo_cos = 0.986;
uniform float sun_disc_energy = 3.0;

group_uniforms night;
// STARS, AND WHY THE DEFAULT IS ZERO.
//
// This shader's own header says it is deliberately time-invariant so that every
// harness screenshot of the same view is byte-identical. That is still true:
// `star_amount` defaults to 0.0 and the branch below is skipped entirely at
// noon, so the shipped sky is the shipped sky. `scripts/world/yard_env.gd`
// raises it only once the sun is under the horizon, and drops it again the
// moment a cloud sheet comes over (you cannot see stars through overcast).
//
// The field is a hash on a quantised direction, so it is stable in world space:
// a star stays on the same patch of sky while you turn, which is what tells a
// player the sky is a place and not a texture stuck to the camera. Values are
// held well under the §2.4 ceiling by the same min() every other pixel goes
// through at the bottom of sky().
uniform float star_amount : hint_range(0.0, 1.0) = 0.0;
// 0.012, not 0.055, and quantised at 900 rather than 260. Judged on a real
// 22:00 frame: the first values put a star on 5.5% of a coarse cell grid and
// the sky read as SNOW — chunky white blobs, far too many of them. Finer
// cells make each star a point and a fifth as many makes it a sky.
uniform float star_density : hint_range(0.0, 1.0) = 0.012;
uniform vec3 star_color = vec3(0.86, 0.90, 0.96);

vec3 s2l(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92,
			lessThan(c, vec3(0.04045)));
}

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.56);
	return fract(p.x * p.y * 95.4307);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * vnoise(p);
		p = p * 2.07 + vec2(17.3, 9.1);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = dir.y;

	vec3 zenith = s2l(zenith_color);
	vec3 horizon = s2l(horizon_color);
	vec3 cloud_top = s2l(cloud_color);
	vec3 cloud_bot = s2l(cloud_base_color);
	vec3 ground = s2l(ground_color);

	// --- gradient -----------------------------------------------------------
	vec3 col;
	if (up >= 0.0) {
		col = mix(horizon, zenith, pow(up, horizon_curve));
	} else {
		col = mix(horizon, ground, clamp(-up * ground_curve, 0.0, 1.0));
	}

	// --- clouds on a flat plane --------------------------------------------
	// `cloud_alpha` is kept so the star field below can be masked by it: a star
	// drawn on top of a cloud is the one thing that gives a night sky away.
	float cloud_alpha = 0.0;
	if (up > 0.004) {
		vec2 p = dir.xz * (cloud_height / up);
		float n = fbm(p * cloud_scale);
		// second, larger-scale mask breaks the field into separate puffs
		float mask = smoothstep(0.40, 0.56, fbm(p * cloud_scale * 0.27 + vec2(53.0, 11.0)));
		float d = smoothstep(cloud_cover, cloud_cover + cloud_edge, n) * mask;
		d *= smoothstep(0.004, cloud_horizon_fade, up);
		// flat, slightly shaded bottoms; bright tops where the puff is thickest
		vec3 cc = mix(cloud_bot, cloud_top,
				smoothstep(cloud_cover, cloud_cover + cloud_edge * 3.5, n));
		cloud_alpha = clamp(d, 0.0, 1.0);
		col = mix(col, cc, cloud_alpha);
	}

	// --- stars --------------------------------------------------------------
	// Above the horizon only, fading out toward it (haze eats the low ones),
	// and multiplied by whatever cloud is already in front of this pixel so a
	// star never draws on top of a cloud.
	if (star_amount > 0.0 && up > 0.02) {
		vec3 q = floor(dir * 900.0);
		float h = fract(sin(dot(q, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		float s = smoothstep(1.0 - star_density, 1.0, h);
		// A second hash varies the brightness so the field is not one flat size.
		float b = 0.35 + 0.65 * fract(h * 91.7);
		col += star_color * s * b * star_amount * smoothstep(0.02, 0.30, up)
				* (1.0 - cloud_alpha) * 0.55;
	}

	// --- sun ----------------------------------------------------------------
	if (LIGHT0_ENABLED) {
		float c = dot(dir, LIGHT0_DIRECTION);
		float halo = smoothstep(sun_halo_cos, 1.0, c);
		col += LIGHT0_COLOR * halo * halo * 0.22;
		float disc = smoothstep(sun_disc_cos, sun_disc_cos + 0.0005, c);
		col += LIGHT0_COLOR * disc * sun_disc_energy;
	}

	// Hard rule 4: no pure white, ever, and emissives are not exempt. The sun disc
	// used to clip 754 px to #ffffff. Clamping here also keeps the whole sky below
	// the §4 glow threshold so the sun does not bloom (§4: only the Grip Beam,
	// tool zaps and thruster flames bloom). 243/255 is the brightest channel of
	// the §2.4 ceiling #f2f3f0, so the palette cloud #f0f2f4 survives intact.
	col = min(col, s2l(vec3(243.0 / 255.0)));
	// ...AND THE OTHER END OF HARD RULE 4. §2.4's darkest value is `#1f2126`,
	// and while noon can never approach it (the darkest thing this shader draws
	// at noon is the below-horizon ground at rgb(97,112,79)), a night sky can.
	// The floor is enforced here rather than trusted to the colour arithmetic
	// in scripts/world/yard_env.gd, so a later hand on those constants cannot
	// put a pixel under the rule by accident. It is a no-op at every setting
	// that was shipped before time of day existed: max() with a smaller value
	// changes nothing, which is why palette_audit reads the same numbers.
	col = max(col, s2l(vec3(31.0 / 255.0, 33.0 / 255.0, 38.0 / 255.0)));
	COLOR = col * exposure_compensation;
}
