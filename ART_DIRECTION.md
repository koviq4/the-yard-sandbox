# The Yard — Art Direction Bible (Godot + Blender pipeline)

**Every agent working on this project must read this file first and must not deviate
from it.** Ten agents building ten beautiful things in ten different styles produces
an ugly game. Coherence beats individual brilliance. When in doubt, match this
document — and the frames in reference/gmod/ — rather than your own taste.

---

## 1. The target

The unmistakable mid-2000s Source-engine sandbox look: clean, bright, slightly
sterile, half real-world and half test-chamber — a place that exists to be played
with, not believed in. Specifically:

- **Noon, forever.** One high sun, crisp shadows, a saturated blue sky with puffy
  flat-bottomed clouds, grass that's green-going-yellow. No mood lighting, no
  golden hour — the flat cheerful daylight of a physics demo.
- **Half world, half graph paper.** Natural materials (grass, concrete, wood) sit
  next to deliberate measure-grid "dev" surfaces — tidy calibration textures with
  gridlines and unit marks in the palette below. That collision of real and
  placeholder IS the aesthetic; embrace it, never hide it.
- **Chunky utilitarian props.** Crates, barrels, girders, planks — simple, solid,
  slightly oversized, with clear silhouettes and readable materials. Props look
  mass-produced, like they came off the same warehouse shelf.
- **Physics is the star.** Everything visual serves readability of motion: crisp
  shadows to judge height, clear material colors to judge weight, visible
  constraint renders (ropes sag, welds spark once, hinges show a pin).
- **Deadpan, not cartoon.** The comedy comes from ragdolls and physics, not from a
  stylized art style. Keep rendering matter-of-fact.

## 2. Hard rules

These are not suggestions. A critic will reject work that breaks any of them.

1. **All assets come from scripts.** Every mesh, rig, and baked texture is produced
   by a re-runnable Blender Python script in tools/blender/. No downloads, no photo
   textures. An asset that can't be regenerated doesn't exist.
2. **Consistent export.** glTF, 1 unit = 1 meter, -Z forward, Y up, snake_case
   names; every prop ships with a collision shape, a mass, and a physics material
   (wood/metal/plastic/concrete). A critic will reject scale or collision drift.
3. **The grid is sacred.** Dev surfaces use the calibration texture family below —
   consistent line weight, unit spacing (0.25m minor, 1m major), and corner
   registration marks. Never freehand a dev texture.
4. **No pure black and no pure white.** Darkest value `#1f2126`, brightest
   `#f2f3f0` (the white buildings). Exception: the screenshot room's walls may go
   `#141519`.
5. **Materials are honest.** Wood looks and SOUNDS like wood, metal like metal —
   albedo, roughness, clonk sound, and mass all agree. A metal-looking crate that
   floats like plastic fails.
6. **Every physics state is visible.** Frozen props get a brief cyan shimmer and a
   faint steady sheen; grabbed props tint along the beam color; ghost previews are
   50% transparent blue; constraints render (rope catenary, hinge pin, weld spark
   on creation). If you can't SEE the state, it doesn't exist.
7. **Shadows are crisp and everywhere.** One sun, sharp shadow maps — players judge
   drop height by shadow. No shadowless props, ever.
8. **No visible repetition in the natural world.** Grass, hills, and clutter vary;
   dev-texture walls, by contrast, are PERFECTLY regular. The contrast is the look.

## 3. Palette

Use these. Do not invent new hues; derive tints and shades from these instead.

| Role                    | Hex                   | Notes                            |
| ----------------------- | --------------------- | -------------------------------- |
| Sky zenith              | `#3d7ac2`             | Saturated demo-day blue          |
| Sky horizon             | `#b8d4e8`             |                                  |
| Clouds                  | `#f0f2f4`             | Puffy, flat bottoms              |
| Grass                   | `#6b8f3e`             | Slightly yellowed green          |
| Grass dry patches       | `#8f9450`             | Blend zones, no hard edges       |
| Concrete plaza          | `#b0aea6`             | Warm grey, expansion joints      |
| White building walls    | `#e8e8e2`             | Clean, slight roughness          |
| Building trim           | `#8a8d92`             |                                  |
| Dev texture base A      | `#c9c5b8`             | Warm grey panel                  |
| Dev texture base B      | `#d98e3a`             | The iconic orange panel          |
| Dev grid lines          | `#7a766a` on A, `#a86420` on B | 0.25m minor, 1m major  |
| Dev registration marks  | `#4a4c52`             | Corner ticks + unit labels       |
| Pond water              | `#4a7a8c`             | Semi-transparent, gentle ripple  |
| Wood props              | `#a07a4a`             | Planked, visible grain           |
| Metal props             | `#7d8288`             | Brushed, modest specular         |
| Plastic props           | `#c94f3d` `#3d6ec9` `#d9b83a` | Barrels/cones, saturated |
| Concrete props          | `#9a988e`             |                                  |
| Grip Beam               | `#3db8f2`             | Core `#d0f0ff`, additive glow    |
| Frozen prop shimmer     | `#7ae0f2`             | Brief flash + faint sheen        |
| Ghost preview           | `#4a90d9` @ 50%       | Spawn and duplicator ghosts      |
| Multi-Tool zap          | `#f2d43d`             | Spark burst + afterglow ring     |
| Thruster flame          | `#ffb84a` → `#f25c3d` | With grey smoke puffs            |
| Balloon                 | `#e05c6e` `#4a90d9` `#3fa66b` | Glossy, string `#d8d4c8` |
| HUD/UI panel            | `#2b2e33` @ 90%       | Dark slate, rounded corners      |
| UI text                 | `#e8eaed`             |                                  |
| UI accent/selection     | `#3db8f2`             | Matches the beam                 |
| Ragdoll clothing        | `#3d5a80` `#6e4a52` `#5c6e4a` | Workwear tones          |

## 4. Lighting rig (Godot)

Owned by one Atmosphere scene. Nobody else creates lights or touches the
WorldEnvironment.

- **Sun**: one DirectionalLight3D, `#fff4e0`, energy ~1.5, ~55° elevation — crisp
  shadows (PCSS off, keep edges sharp), 4-split CSM covering the whole yard.
- **WorldEnvironment**: procedural sky per the palette, ambient from sky at modest
  energy, very light SSAO, tonemap Linear or barely-Filmic — the look is bright and
  slightly clinical, not cinematic. Minimal glow, tuned so ONLY the Grip Beam,
  tool zaps, and thruster flames bloom.
- **The screenshot room**: one OmniLight3D, `#f2f3f0`, hanging visible from the
  ceiling; the room's matte near-black walls kill bounce. No other lights leak in.
- **Interiors** of the white building: a few fluorescent-style rectangular emissive
  panels + matching OmniLight3Ds from the pool (cap 6).
- Total realtime light count ≤ 8. No flashlights, no time of day — noon is law.

## 5. Materials (Godot + Blender)

StandardMaterial3D throughout, albedo baked in Blender at 512–1024px. Shared
materials in assets/materials/ as .tres — extend, never duplicate-and-tweak.

- **Grass**: tiled albedo with large-scale color variation via a second detail
  blend; sparse grass-card tufts near the plaza edge only (performance).
- **Concrete/plaza**: expansion joint lines, subtle stains at drains, crisp curbs.
- **Dev surfaces**: generated procedurally in Blender with exact grid math per
  hard rule 3; roughness 0.8, zero metallic — they must read matte and flat.
- **Wood**: planked albedo, grain normal map, roughness 0.75; splinters decal on
  heavy impact.
- **Metal**: brushed albedo, roughness 0.45, metallic 1.0, modest env response —
  girders and pipes must read heavy.
- **Plastic**: smooth, roughness 0.3, saturated; barrels get a molded seam line.
- **Water**: transparent StandardMaterial3D with scrolling normal ripples and a
  soft edge fade at the shore; props splash (particles + sound) on entry.
- **Ragdolls**: simple workwear-clothed humanoid, painted albedo, friendly-neutral
  face; 11-body PhysicalBone setup (pelvis, torso, head, upper/lower arms,
  upper/lower legs) with believable joint limits.
- **Viewmodels**: the Grip Beam is a chunky two-handed emitter with glowing coils
  (beam color); the Multi-Tool is a boxy handheld with a live screen texture that
  names the active tool and a spinning side coil when fired.

## 6. Composition of the Yard

One map, ~300m × 300m, arranged so every sandbox activity has a natural home:

- The plaza's origin cross and the dev walls double as scale references — 1m grid
  everywhere a builder might align things.
- The pond is shallow (1.5m) with a visible bottom so sunk contraptions can be
  retrieved, not lost.
- Sightline rule: from spawn you can see the building, the ramp, the flat expanse,
  and the dev walls — the whole menu of places to play, in one turn of the camera.

## 7. Density rule

The Yard should feel like a facility someone maintains, not a void: painted lines
and unit labels on the plaza, a few parked prop-pallets and stacked crates near the
sheds, cable reels by the dev walls, a noticeboard at spawn (patch-note gags), birds
ambient audio. But the flatgrass expanse in the south stays EMPTY — that emptiness
is an invitation, and clutter there fails review.

Performance: 60fps at 1600×900 on a weak laptop also running the editor, with 150+
active physics props before frame time degrades — this is a physics game, so the
budget priority is simulation headroom: simple collision shapes (boxes, cylinders,
convex hulls ≤ 32 verts), props ≤ 3k tris, aggressive sleep thresholds, MultiMesh
for grass tufts and clutter. A critic checks frame time in the profiler WITH 150
props spawned and a 40-prop contraption driving, not on an empty map.

## 8. UI style (Godot Control nodes)

Judged against the reference frames' spawn menu and HUD. Control scenes with one
shared Theme — no per-node style overrides.

- **Spawn menu (hold Q)**: a large centered panel on the dark slate; left column of
  category tabs (Props, Ragdolls, Entities, NPCs, Saves), a scrolling grid of
  square thumbnail tiles (auto-rendered from the actual models at import), and the
  tool list down the right with the active tool highlighted in beam blue and its
  settings (sliders/checkboxes) below. Instant filter search box at top.
- **HUD**: crosshair dot (swaps to a small grab icon when the beam latches),
  active-tool name bottom-right, contextual key hints bottom-left (E rotate,
  Shift snap, R unfreeze), undo/cleanup toasts top-right that stack and fade.
- **Context menu (hold C)**: cursor freed, small floating panel for the prop under
  the crosshair — color swatches, material dropdown, mass readout, remove.
- Sounds: soft UI ticks, THE tool zap, material-true prop clonks, beam hum that
  pitches up with load. All generated in code; keep them dry and functional.
- One clean geometric sans for all UI, shipped in the project. No default theme
  font anywhere.

## 9. What "AAA sandbox" means for review

A shot (captured from the running Godot project) passes only if all of these hold:

- Freeze any frame and it reads instantly as "construct-style physics sandbox":
  noon light, white buildings, dev grids, chunky props, visible beam/constraints.
- Materials are honest — you can guess every prop's weight and sound by looking.
- Physics states are all visible: frozen sheen, ghost previews, rope sag, hinge
  pins, thruster flames.
- Shadows crisp and consistent; nothing floats, nothing lacks a shadow.
- The dev surfaces are mathematically regular; the natural world is not.
- HUD and spawn menu match the bible's slate/beam-blue system with real model
  thumbnails.
- Frame time within budget in the profiler at 150 props + a driving contraption.
- Side-by-side with a real GMod frame, ours does not lose on "I want to play in
  there."

And an interaction build passes only if a critic, driving the running game with
scripted input, can: grab-move-rotate-freeze-unfreeze a prop with the Grip Beam
(and the frozen prop truly hangs mid-air); pose and freeze a ragdoll limb by limb;
build the three canonical contraptions — a 4-wheel cart that drives on number keys,
a thruster spinner, a balloon-lifted crate — and each behaves plausibly; wire a
button to a thruster and fire it; blow up a crate stack with dynamite and undo the
whole mess step by step; duplicate a welded contraption and paste a working copy;
save the scene, clear it, load it back with all constraints intact — while the test
suite stays green.