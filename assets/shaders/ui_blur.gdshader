shader_type canvas_item;

// THE SPAWN MENU'S BACKDROP. The brief: "The game never pauses. The menu is a
// dark slate panel over a blurred, still-running world."
//
// So this is not a still. It samples the LIVE screen every frame - props are
// falling behind it while you browse - and pushes it out of focus and down
// towards ART_DIRECTION.md §2.4's darkest legal value so the panel on top of it
// reads as the foreground.
//
// THE BLUR IS THE SCREEN TEXTURE'S OWN MIP CHAIN, not a 13-tap gaussian. Godot
// builds mips for the back buffer when a canvas shader samples it with a
// mipmap filter, so a wide, cheap, correctly box-filtered blur costs ONE
// texture fetch - which matters on a laptop that also has to keep 150 physics
// props at 60 fps behind the menu (§7). A hand-rolled kernel wide enough to
// look like this would be 30+ fetches over the whole screen.
//
// TINT, not fade-to-black: hard rule 4 forbids pure black anywhere, so the
// world is mixed towards `#1f2126`, the bible's own darkest value, and never
// past it. `mix()` between two in-gamut colours cannot leave the gamut.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

// How far down the mip chain to read. 4.0 is about a 16 px radius at 720p:
// enough that a crate behind the panel is a soft coloured mass rather than a
// readable crate, but not so far that the world stops being recognisable as
// the yard you are standing in.
uniform float blur_lod : hint_range(0.0, 6.0) = 4.0;

// §2.4's darkest value, `#1f2126`, in sRGB. Written as a plain vec3 rather
// than a `source_color` uniform: NOTES.md records that 4.7 linearises a Color
// pushed into a vec3 uniform, and mixing has to happen in the same space the
// screen texture is already in.
uniform vec3 floor_color = vec3(0.121, 0.129, 0.149);

// How much of the way to `floor_color` the whole screen goes. The panel adds
// its own darker scrim on top of the area it covers, so this number is chosen
// for the MARGINS - the ring of world visible around the panel, which has to
// stay clearly alive.
uniform float dim : hint_range(0.0, 1.0) = 0.55;

void fragment() {
	vec3 c = textureLod(screen_tex, SCREEN_UV, blur_lod).rgb;
	COLOR = vec4(mix(c, floor_color, dim), 1.0);
}
