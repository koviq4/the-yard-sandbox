"""Generate the ground-surface texture family — ART_DIRECTION.md §3, §5, rule 8.

A visual critic measured a straight-down grass frame at ONE distinct 5-bit colour
bucket in 40,050 samples, and the whole 60 x 60 m plaza at 176->188. Flat colour
is not a surface; that is what this file exists to fix. Everything here is exact,
re-runnable numpy - no photo textures, no downloads, no hand painting (hard rule
1), the same discipline dev_textures.py uses for the calibration grid.

WHAT EACH SURFACE GETS, AND WHY IT IS SPLIT IN TWO
--------------------------------------------------
§5 asks for "tiled albedo with large-scale color variation via a second detail
blend". A single tiled texture cannot do both jobs: tile it small enough to hold
metre-scale mottling and it repeats visibly at 100 m (hard rule 8); tile it large
enough to vary across the map and it has no detail underfoot. So every ground
material is TWO layers, both world-space triplanar so they never need UVs and
never seam between the yard's separate slabs:

  UV1  MACRO   one texture stretched over 160 m (grass) / 60 m (plaza). Carries
               the colour: grass <-> dry-grass blending, broad value variation,
               worn tracks, drain stains. Its MEAN is the palette albedo exactly,
               so a big patch of ground still measures §3's hex.
  UV2  MICRO   a 4 m tile, blended MUL, carrying clump/aggregate detail. It is a
               per-channel MULTIPLIER <= 1 (Godot's MUL detail can only darken),
               and its own mean is folded back out through the material's
               albedo_color gain - which is a scalar the whole texture shares, so
               the compensation is exact and cannot tint the macro layer.

NO NORMAL MAPS, DELIBERATELY. §1 says noon forever: one sun, one fixed direction,
no time of day. The micro layer therefore bakes its own shading term (a lambert
of the clump height field against the real sun vector below) straight into the
albedo. That is the same picture a normal map would produce under this rig, at
one fewer texture fetch per pixel on a laptop that has to hold 60 fps with 150
props (§9), and it removes an import-settings failure mode (a normal map read as
sRGB is silently wrong). §5 asks for a grain normal map on WOOD, not on grass.

STAYING INSIDE §3
-----------------
Variation has to read as variation WITHIN the palette colour. Every macro texel
is therefore clamped so its RENDERED deviation from the palette hex cannot exceed
MACRO_CAP/255 in any channel, and the whole field is then re-centred so its mean
is the palette albedo to the byte. tests/scenarios/surface_detail.gd measures both
halves of that claim on real frames, and palette_audit.gd still measures the mean.

Output: assets/textures/{grass,plaza}_{macro,micro}.png + grass_tuft.png
Run:  tools/bin/blend.sh tools/blender/terrain_textures.py
"""
import sys, os
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import bpy
import math
import numpy as np

root = C.root_arg()
C.wipe()

# ---------------------------------------------------------------------------
#  Calibration constants.
#
#  §3's hexes describe what the player SEES. Every shared world material already
#  carries its palette hex divided by the gain its orientation gets (see any
#  .tres header). These are the MEASURED gains for a sunlit horizontal, read off
#  palette_audit.gd's own rendered-pixel probe: rgb(108,145,70) came back from an
#  albedo of rgb(85,119,44), rgb(176,176,168) from rgb(153,154,149).
# ---------------------------------------------------------------------------
GRASS_GAIN = np.array([1.256, 1.222, 1.587], dtype=np.float64)
PLAZA_GAIN = np.array([1.147, 1.144, 1.125], dtype=np.float64)
# mat_concrete_struct's shipped albedo_color was Color(0.5301,0.5299,0.5005),
# i.e. #9a988e divided by these - the same measured horizontal gain the plaza
# gets, read off the same probe. Keeping it means the textured material renders
# where the flat one did, and palette_audit's numbers do not move.
STRUCT_GAIN = np.array([1.1391, 1.1251, 1.1128], dtype=np.float64)

# Palette hexes the RENDERED pixel must average to.
GRASS_HEX = "#6b8f3e"
GRASS_DRY_HEX = "#8f9450"
PLAZA_HEX = "#b0aea6"
STRUCT_HEX = "#9a988e"          # the joint/curb grey, the plaza's own shade

# How far a MACRO texel may push the rendered pixel off the palette hex, split by
# spatial frequency. palette_audit.gd measures §3 by averaging a large patch of
# ONE surface in one frame, so the two bands are not equally dangerous:
#
#   LOW   features tens of metres across. A whole audit patch sits inside one, so
#         whatever this band does lands on the audit unattenuated. Kept small.
#   MID   features 4-20 m across. An audit patch spans a dozen of them, so they
#         average out of the measurement while still being plainly visible from
#         eye height - this is where the variation budget is actually spent.
#
# TOTAL is the ceiling on the two together: no texel anywhere may render further
# off the palette hex than this, which is the §3 "variation within the palette
# colour, not a new colour" rule expressed as a number.
CAP_LOW_GRASS = np.array([7.0, 7.0, 6.0])
CAP_MID_GRASS = np.array([14.0, 13.0, 11.0])
CAP_TOTAL_GRASS = np.array([17.0, 16.0, 14.0])
CAP_LOW_PLAZA = np.array([6.0, 6.0, 6.0])
CAP_MID_PLAZA = np.array([13.0, 13.0, 13.0])
CAP_TOTAL_PLAZA = np.array([15.0, 15.0, 15.0])
CAP_LOW_STRUCT = np.array([6.0, 6.0, 6.0])
CAP_MID_STRUCT = np.array([12.0, 12.0, 12.0])
CAP_TOTAL_STRUCT = np.array([15.0, 15.0, 15.0])

# The sun, copied from scenes/atmosphere.tscn's DirectionalLight3D basis: it
# travels (0.36869, -0.81915, -0.43938), so the vector TO the sun is its
# negation. 55 deg elevation, azimuth south-west. Nobody may change the rig
# (§4) - this file only reads it.
SUN = np.array([-0.36869, 0.81915, 0.43938])
SUN = SUN / np.linalg.norm(SUN)


# The pure-numpy primitives below used to live here and now live in
# tools/blender/_texnoise.py, unchanged, so tools/blender/prop_textures.py can
# build prop surfaces out of the same noise, the same sRGB<->linear pair and the
# same palette-clamping composer this file established. Re-exported under their
# original names so every call site in this file is untouched.
from _texnoise import (hex_srgb, s2l, l2s, _lattice, value_noise,
                       value_noise_rect, streaks, fbm, ridged, normalise,
                       gradient_normal, compose_macro, log_multiplier)


def save_rgb(img_srgb, out_name, alpha=None):
    H, W = img_srgb.shape[:2]
    rgba = np.ones((H, W, 4), dtype=np.float32)
    rgba[:, :, :3] = np.clip(img_srgb, 0.0, 1.0)
    if alpha is not None:
        rgba[:, :, 3] = np.clip(alpha, 0.0, 1.0)
    rgba = np.flipud(rgba)               # Blender buffers are bottom-row-first
    out_rel = os.path.join("assets", "textures", out_name)
    out = os.path.join(root, out_rel)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    im = bpy.data.images.new(out_name, width=W, height=H,
                             alpha=alpha is not None, float_buffer=False)
    im.pixels.foreach_set(rgba.ravel())
    im.file_format = "PNG"
    im.filepath_raw = out
    im.save()
    print("TERRAIN_TEX_OK", out_rel, W, "x", H, os.path.getsize(out))


def report_macro(name, srgb, target_albedo, gain):
    """Print the rendered spread this macro layer will produce, so the numbers in
    NOTES.md come from the generator and not from a guess."""
    rendered = srgb * 255.0 * gain
    tgt = target_albedo * 255.0 * gain
    dev = rendered - tgt
    print("MACRO %s  target rendered rgb(%.1f,%.1f,%.1f)" % (name, tgt[0], tgt[1], tgt[2]))
    print("      mean rendered rgb(%.1f,%.1f,%.1f)  max |dev| per channel (%.1f,%.1f,%.1f)"
          % (rendered[:, :, 0].mean(), rendered[:, :, 1].mean(), rendered[:, :, 2].mean(),
             np.abs(dev[:, :, 0]).max(), np.abs(dev[:, :, 1]).max(), np.abs(dev[:, :, 2]).max()))
    lum = 0.2126 * rendered[:, :, 0] + 0.7152 * rendered[:, :, 1] + 0.0722 * rendered[:, :, 2]
    print("      rendered luminance %.1f .. %.1f (span %.1f)" % (lum.min(), lum.max(), lum.max() - lum.min()))


def report_micro(name, mult_lin):
    m = mult_lin.reshape(-1, 3).mean(axis=0)
    gain_lin = 1.0 / m
    gain_srgb = l2s(gain_lin)
    print("MICRO %s  mean linear multiplier (%.4f,%.4f,%.4f)" % (name, m[0], m[1], m[2]))
    print("      -> albedo_color compensation gain, sRGB-encoded for the .tres: "
          "Color(%.5f, %.5f, %.5f, 1)" % (gain_srgb[0], gain_srgb[1], gain_srgb[2]))
    print("      linear multiplier range %.3f .. %.3f" % (mult_lin.min(), mult_lin.max()))
    return gain_srgb


# =====================================================================
#  composition: holding a varied field inside §3
# =====================================================================
# =====================================================================
#  GRASS
# =====================================================================
GRASS_RES = 1024
GRASS_MACRO_M = 160.0        # one texture over 160 m: the yard is 300 m across,
                             # so nothing in the playable 240 m box ever sees the
                             # same macro blob twice in one frame (hard rule 8)
GRASS_MICRO_M = 6.0          # 171 px/m under the player's feet. Not 4 m: at 4 m
                             # the tile repeated 40 times across the middle
                             # distance and beat against the pixel grid into
                             # visible ripples on the hills. Not 8 m either: a
                             # straight-down frame from eye height covers 4.6 x
                             # 2.6 m of ground, which is a fifth of an 8 m tile,
                             # so four fifths of the texture's variety was never
                             # on screen at once and the frame measured 22
                             # colour buckets instead of 30.


def build_grass_macro():
    rng = np.random.default_rng(20260824)
    res = GRASS_RES
    grass_a = hex_srgb(GRASS_HEX) / GRASS_GAIN
    dry_a = hex_srgb(GRASS_DRY_HEX) / GRASS_GAIN
    toward_dry = dry_a - grass_a

    # ---- LOW BAND: 40-80 m. The dried lighter band the reference frames carry,
    # crossing the whole field once rather than repeating as a pattern.
    band = fbm(res, 2, 2, rng)
    broad = fbm(res, 3, 2, rng)
    low_dry = np.clip(0.34 + 0.34 * band + 0.26 * broad, 0.0, 1.0)
    low_val = 0.055 * broad
    low = (low_dry[:, :, None] - low_dry.mean()) * toward_dry[None, None, :] \
        + (low_val[:, :, None] - low_val.mean()) * grass_a[None, None, :]

    # ---- MID BAND: 4-20 m. Where the budget goes, because this is the scale a
    # standing player reads as "ground" rather than as "a coloured plane".
    patch_a = fbm(res, 8, 2, rng)              # ~20 m
    patch_b = fbm(res, 16, 2, rng)             # ~10 m
    patch_c = fbm(res, 32, 2, rng)             # ~5 m
    dry_mid = np.clip(0.5 + 0.42 * patch_a + 0.34 * patch_b + 0.24 * patch_c,
                      0.0, 1.0)
    # §3: "blend zones, no hard edges". Two smoothstep passes only soften the
    # field further; there is no threshold anywhere in this file.
    dry_mid = dry_mid * dry_mid * (3.0 - 2.0 * dry_mid)

    # Worn tracks. Ridged noise warped by an independent field meanders; a plain
    # ridge would run in straight bands and read as a pattern.
    warp = fbm(res, 6, 2, rng)
    track = ridged(res, 7, 3, rng)
    tracks = np.clip((track + 0.30 * warp - 0.62) / 0.34, 0.0, 1.0)
    tracks = tracks * tracks * (3.0 - 2.0 * tracks)

    # Value, deliberately UNCORRELATED with dryness. Two independent axes is what
    # turns a single ramp (which quantises into a handful of colour buckets) into
    # a real two-dimensional distribution of them - it is the difference between
    # 6 buckets and 40.
    val_mid = fbm(res, 11, 4, rng)

    t_mid = np.clip(0.46 * dry_mid + 0.40 * tracks, 0.0, 0.86)
    mid = (t_mid[:, :, None] - t_mid.mean()) * toward_dry[None, None, :] \
        + (0.085 * val_mid)[:, :, None] * grass_a[None, None, :]

    col = compose_macro(grass_a, GRASS_GAIN,
                        [(low, CAP_LOW_GRASS), (mid, CAP_MID_GRASS)],
                        CAP_TOTAL_GRASS)
    report_macro("grass", col, grass_a, GRASS_GAIN)
    save_rgb(col, "grass_macro.png")


def build_grass_micro():
    rng = np.random.default_rng(770511)
    res = GRASS_RES

    # WHAT GRASS ACTUALLY LOOKS LIKE FROM STANDING HEIGHT, and what it does not.
    #
    # An earlier pass built this out of a ridged half-metre field with a strong
    # baked light term on top. It measured beautifully - 32 colour buckets, a
    # luminance spread of 27 - and it looked like lichen: smooth blobs with lit
    # rims, a camouflage pattern rather than a surface. Ridged noise creases, and
    # a lambert bake turns every crease into an outline.
    #
    # So the weight is on FINE GRAIN instead. Blades are centimetres, not
    # decimetres; the eye reads grass from the high frequencies and reads the
    # low ones as ground shape. Three plain fBm layers, no ridges, and a light
    # bake used only to give the clumps a side rather than to draw them:
    patch = fbm(res, 7, 2, rng)                      # 0.85 m - ground undulation
    clump = fbm(res, 18, 3, rng)                     # 0.33 m - tufts
    # Blades: 3 cm across and 25 cm long, lying in a direction that wanders.
    grain = 0.68 * streaks(res, 24, 200, rng, 2) \
        + 0.32 * fbm(res, 220, 1, rng)               # 2.7 cm isotropic speckle
    height = 0.030 * patch + 0.020 * clump + 0.004 * grain

    nx, ny, nz = gradient_normal(height, res, GRASS_MICRO_M, strength=1.0)
    ndl = nx * SUN[0] + ny * SUN[1] + nz * SUN[2]
    # Roughly 62% of a lit horizontal in this rig is sun and 38% is sky ambient;
    # tilting a blade only modulates the sun's share.
    bake = 0.38 + 0.62 * np.clip(ndl, 0.0, None) / SUN[1]

    # Bare/trampled flecks: sparse, never a texture in their own right.
    fleck = np.clip(normalise(fbm(res, 45, 3, rng), 0.0, 1.0) - 0.66, 0.0, None) / 0.34

    mult = log_multiplier([(0.30, patch), (0.40, clump), (0.46, grain),
                           (0.34, bake - bake.mean()), (-0.28, fleck)],
                          amplitude=0.130)

    # The chroma field is its OWN noise, not the fields the value uses. Keyed off
    # the clump field the hue moved in lockstep with the brightness, so r, g and
    # b crossed their 5-bit bucket edges together and the whole texture collapsed
    # onto one line through colour space - 22 buckets on a straight-down frame.
    # Independent, the same amplitude spreads the distribution across a plane.
    #
    # Visually it is §3's dry blend at the scale of a metre: some clumps of grass
    # are drier than their neighbours. Smoothstepped so the field has two loose
    # modes rather than one gaussian blur between them (a peaked distribution
    # piles a third of the frame into one bucket however wide it is), but a
    # smoothstep is monotone and C1, so there is still no hard edge anywhere.
    chroma = normalise(0.62 * fbm(res, 6, 2, rng) + 0.38 * fbm(res, 15, 2, rng),
                       0.0, 1.0)
    chroma = chroma * chroma * (3.0 - 2.0 * chroma)
    tilt = chroma - chroma.mean()
    m = np.empty((res, res, 3))
    m[:, :, 0] = mult * (1.0 + 0.200 * tilt)
    m[:, :, 1] = mult * (1.0 + 0.024 * tilt)
    m[:, :, 2] = mult * (1.0 - 0.150 * tilt)

    # Godot's MUL detail can only darken, so normalise each channel by a high
    # percentile - not the max, one freak texel must not set the scale for the
    # whole texture - and hand the reciprocal of the mean back through
    # albedo_color.
    for k in range(3):
        m[:, :, k] /= np.percentile(m[:, :, k], 99.8)
    m = np.clip(m, 0.02, 1.0)
    gain = report_micro("grass", m)
    save_rgb(l2s(m), "grass_micro.png")
    return gain


# =====================================================================
#  PLAZA
# =====================================================================
PLAZA_RES = 1024
PLAZA_MACRO_M = 60.0         # EXACTLY the slab (§6: 60 x 60 m, centred on the
                             # origin), so this layer is a bespoke map of the
                             # plaza rather than a repeating pattern - drain
                             # stains and traffic wear land where they are put
PLAZA_MICRO_M = 4.0          # the §6 expansion-joint pitch


def build_plaza_macro():
    rng = np.random.default_rng(31415926)
    res = PLAZA_RES
    # World -> texel. The tile spans x, z in [-30, 30]; row 0 is z = -30 (north).
    xs = (np.arange(res) + 0.5) * (PLAZA_MACRO_M / res) - PLAZA_MACRO_M * 0.5
    WX = xs[None, :]
    WZ = xs[:, None]

    plaza_a = hex_srgb(PLAZA_HEX) / PLAZA_GAIN
    struct_a = hex_srgb(STRUCT_HEX) / PLAZA_GAIN
    toward_struct = struct_a - plaza_a

    # ---- LOW BAND: the bays. Real slabs are cast a bay at a time and no two
    # pours cure the same shade.
    bays = fbm(res, 3, 2, rng)
    low = (0.055 * bays)[:, :, None] * plaza_a[None, None, :]

    # ---- MID BAND ----------------------------------------------------------
    # Weathering: rain washes the middle of a bay and leaves dirt at its edges.
    grime = normalise(0.6 * fbm(res, 8, 3, rng) + 0.4 * fbm(res, 17, 3, rng),
                      0.0, 1.0)

    # Drain stains (§5). Six gullies, each a soft dark halo round a darker mouth.
    # Placed on the slab's diagonals and its north/south mid-edges, all well
    # clear of the origin cross (§6's scale reference) and of the patch
    # palette_audit.gd measures near (0, 2).
    drains = np.zeros((res, res))
    for dx, dz in ((-17.0, -17.0), (17.0, -17.0), (-17.0, 17.0), (17.0, 17.0),
                   (-9.0, -25.0), (9.0, 25.0)):
        r = np.sqrt((WX - dx) ** 2 + (WZ - dz) ** 2)
        drains += np.exp(-(r / 1.9) ** 2) * 0.85 + np.exp(-(r / 5.4) ** 2) * 0.40
    drains = np.clip(drains, 0.0, 1.0)

    # Traffic. §6's sightline rule says the plaza is crossed between the
    # building, the ramp, the dev walls and the pond, so where a player actually
    # walks the surface is polished a little lighter. Deliberately WIDE and weak:
    # a narrow strong lane reads as a painted stripe, which is a graphic, not
    # weathering. Two lanes only, no shoulder ring - a ring gives the lane an
    # edge, and §3 says no hard edges.
    def lane(x0, z0, x1, z1, width):
        dx, dz = x1 - x0, z1 - z0
        ll = dx * dx + dz * dz
        t = np.clip(((WX - x0) * dx + (WZ - z0) * dz) / ll, 0.0, 1.0)
        d = np.sqrt((WX - (x0 + t * dx)) ** 2 + (WZ - (z0 + t * dz)) ** 2)
        # softened by the grime field so the lane wanders instead of ruling a
        # straight line across a 60 m slab
        return np.exp(-(d / width) ** 2) * (0.72 + 0.28 * grime)

    polish = np.maximum(lane(1.0, 29.0, 6.0, -29.0, 4.2),
                        lane(29.0, 9.0, -24.0, -15.0, 3.4))

    t_mid = np.clip(0.50 * grime + 0.75 * drains - 0.30 * polish, -0.3, 1.0)
    val_mid = 0.55 * fbm(res, 13, 3, rng) + 0.45 * fbm(res, 29, 2, rng)
    mid = (t_mid[:, :, None] - t_mid.mean()) * toward_struct[None, None, :] \
        + (0.050 * val_mid + 0.022 * polish - 0.060 * drains)[:, :, None] \
        * plaza_a[None, None, :]

    col = compose_macro(plaza_a, PLAZA_GAIN,
                        [(low, CAP_LOW_PLAZA), (mid, CAP_MID_PLAZA)],
                        CAP_TOTAL_PLAZA)
    report_macro("plaza", col, plaza_a, PLAZA_GAIN)
    save_rgb(col, "plaza_macro.png")


def build_plaza_micro():
    rng = np.random.default_rng(2718281)
    res = PLAZA_RES
    px_m = PLAZA_MICRO_M / res                       # 3.9 mm per texel
    xs = (np.arange(res) + 0.5) * px_m               # 0 .. 4 m within the tile
    X = xs[None, :]
    Y = xs[:, None]

    # Aggregate showing through a floated surface: 8-25 mm stones plus fines.
    agg = fbm(res, 200, 2, rng)                      # ~20 mm
    fines = fbm(res, 460, 1, rng)                    # ~9 mm
    # Broom/float marks - the tool mark a screeded slab keeps. Held well under
    # the aggregate so it never reads as corduroy.
    broom = np.sin((X * 1.0 + 0.55 * fbm(res, 20, 2, rng)) * np.pi * 2.0 / 0.26)
    # Wear at the decimetre scale: the "surface life between the joints" the
    # critic asked for, and the layer that actually carries the colour buckets.
    blotch = 0.62 * fbm(res, 10, 3, rng) + 0.38 * fbm(res, 26, 2, rng)

    height = 0.0018 * agg + 0.0008 * fines + 0.0005 * broom
    nx, ny, nz = gradient_normal(height, res, PLAZA_MICRO_M, strength=1.0)
    ndl = nx * SUN[0] + ny * SUN[1] + nz * SUN[2]
    bake = 0.44 + 0.56 * np.clip(ndl, 0.0, None) / SUN[1]

    mult = log_multiplier([(0.62, blotch), (0.34, agg), (0.10, fines),
                           (0.70, bake - bake.mean())],
                          amplitude=0.082)

    # Sawn control joints on the tile's 2 m midlines. §6's expansion joints are
    # real geometry every 4 m (Yard._build_plaza); these halve the panel between
    # them, which is what stops a 4 m field of concrete reading as empty. Exact
    # grid maths in the same spirit as hard rule 3's dev grid: 14 mm wide, dead
    # on the midline of the tile, one per axis, and NOWHERE else - so on the slab
    # they land on the odd 2 m lines and never on a 4 m expansion joint.
    JOINT_W = 0.014
    for axis_coord in (X, Y):
        d = np.abs(axis_coord - PLAZA_MICRO_M * 0.5)
        core = np.clip(1.0 - d / (JOINT_W * 0.5), 0.0, 1.0)
        halo = np.exp(-(d / (JOINT_W * 3.0)) ** 2)
        mult = mult * (1.0 - 0.42 * core - 0.10 * halo)

    # Hairline shrinkage cracks: sparse and thin, never a network of them.
    crack = ridged(res, 5, 4, rng)
    crack = np.clip((crack - 0.958) / 0.042, 0.0, 1.0)
    mult = mult * (1.0 - 0.26 * crack)

    tilt = blotch - blotch.mean()
    m = np.empty((res, res, 3))
    m[:, :, 0] = mult * (1.0 + 0.030 * tilt)
    m[:, :, 1] = mult * (1.0 + 0.006 * tilt)
    m[:, :, 2] = mult * (1.0 - 0.034 * tilt)
    for k in range(3):
        m[:, :, k] /= np.percentile(m[:, :, k], 99.8)
    m = np.clip(m, 0.02, 1.0)
    gain = report_micro("plaza", m)
    save_rgb(l2s(m), "plaza_micro.png")
    return gain


# =====================================================================
#  STRUCTURAL CONCRETE  (mat_concrete_struct: the half-pipe, the launch ramp,
#  the curbs and expansion joints, the plinths and the pond bed)
# =====================================================================
#
# THE LAST FLAT MATERIAL IN THE YARD. A critic measured the half-pipe deck at
# 97.3% of its pixels in ONE 5-bit bucket with mean |L(x+2)-L(x)| = 0.34,
# against grass at 1.33 and the plaza at 3.24, and called it what it is: an
# untextured default-grey box inside a textured world.
#
# Same two-layer treatment as the plaza, with two differences that come from
# what this material is ON:
#
#   IT IS TILED, NOT BESPOKE. The plaza macro is one texture stretched over
#   exactly the 60 m slab, so its drains and traffic lanes land at chosen world
#   coordinates. mat_concrete_struct is on a dozen separate objects scattered
#   over 150 m - a half-pipe at z=75, a ramp at x=38, four curbs, fourteen
#   joints, the pond bed at x=-75 - so there is nothing to be bespoke ABOUT. It
#   tiles at 26 m, which is larger than any single object wearing it, so no
#   object ever shows the same macro blob twice.
#
#   NO SAWN JOINTS IN THE MICRO. The plaza micro rules a control joint down its
#   midlines, which is right on a floor slab. This material is also on curbs
#   0.5 m wide and expansion-joint markings 9 cm wide, and a 2 m tile with a
#   joint in it would put a random hard line across those. What replaces it is
#   the mark this concrete really carries: BOARD-FORM lines from the shuttering
#   a ramp and a half-pipe transition are cast against.
STRUCT_RES = 1024
STRUCT_MACRO_M = 26.0
STRUCT_MICRO_M = 2.0         # a 0.5 m curb is a quarter of a tile, so even the
                             # narrowest thing wearing this shows real variation


def build_struct_macro():
    rng = np.random.default_rng(90210007)
    res = STRUCT_RES
    struct_a = hex_srgb(STRUCT_HEX) / STRUCT_GAIN
    plaza_a = hex_srgb(PLAZA_HEX) / STRUCT_GAIN
    toward_plaza = plaza_a - struct_a          # the lighter, cleaner end of §3

    # ---- LOW BAND: pour to pour. Precast and site-cast units cure differently
    # and no two loads of the same mix come out the same shade.
    pours = fbm(res, 3, 2, rng)
    low = (0.060 * pours)[:, :, None] * struct_a[None, None, :]

    # ---- MID BAND ----------------------------------------------------------
    # Weathering runs DOWNWARD on structural concrete, which is the one thing
    # that makes it read as cast rather than as painted: rain sheets off a deck
    # and streaks the faces below it. World-space triplanar means the tile's
    # v axis is world Y on any vertical face, so streaks drawn along one axis
    # here run vertically on every wall, kerb face and half-pipe transition and
    # horizontally on nothing.
    streak_seed = fbm(res, 40, 2, rng)
    streak = np.zeros((res, res))
    acc = 0.0
    for k in range(res):                       # a leaky integrator down the rows
        acc = 0.90 * acc + 0.10 * streak_seed[k]
        streak[k] = acc
    streak = normalise(streak, 0.0, 1.0)

    grime = normalise(0.55 * fbm(res, 7, 3, rng) + 0.45 * fbm(res, 15, 3, rng),
                      0.0, 1.0)
    # Lime bloom / efflorescence: the pale patches new concrete leaches. This is
    # the layer that leans the surface toward the PLAZA hex rather than away, so
    # the material's variation stays between two §3 colours it is already next
    # to everywhere it appears.
    bloom = np.clip(normalise(fbm(res, 11, 3, rng), 0.0, 1.0) - 0.42, 0.0, 1.0) * 1.7

    t_mid = np.clip(0.55 * bloom - 0.45 * grime - 0.35 * (streak - 0.5), -1.0, 1.0)
    val_mid = 0.5 * fbm(res, 12, 3, rng) + 0.5 * fbm(res, 27, 2, rng)
    mid = (t_mid[:, :, None] - t_mid.mean()) * toward_plaza[None, None, :] \
        + (0.055 * val_mid - 0.045 * (streak - streak.mean())
           - 0.030 * (grime - grime.mean()))[:, :, None] * struct_a[None, None, :]

    col = compose_macro(struct_a, STRUCT_GAIN,
                        [(low, CAP_LOW_STRUCT), (mid, CAP_MID_STRUCT)],
                        CAP_TOTAL_STRUCT)
    report_macro("struct", col, struct_a, STRUCT_GAIN)
    save_rgb(col, "struct_macro.png")


def build_struct_micro():
    rng = np.random.default_rng(1123581)
    res = STRUCT_RES
    px_m = STRUCT_MICRO_M / res                      # 2.0 mm per texel
    xs = (np.arange(res) + 0.5) * px_m               # 0 .. 2 m within the tile
    X = xs[None, :]
    Y = xs[:, None]

    # Exposed aggregate and fines. Coarser than the plaza's floated finish -
    # this is structural concrete, struck from a form and left.
    agg = fbm(res, 110, 2, rng)                      # ~18 mm
    fines = fbm(res, 260, 1, rng)                    # ~8 mm
    blotch = 0.60 * fbm(res, 9, 3, rng) + 0.40 * fbm(res, 22, 2, rng)

    # BOARD-FORM LINES. Shuttering is boards, and a struck face keeps the
    # joint between them. Exact spacing (0.20 m, i.e. ten to the tile, so it
    # tiles seamlessly) in the same spirit as hard rule 3, but weak and with a
    # soft halo - it is a grain, not a graphic.
    BOARD_M = STRUCT_MICRO_M / 10.0
    d_board = np.abs(((Y + BOARD_M * 0.5) % BOARD_M) - BOARD_M * 0.5)
    board_core = np.clip(1.0 - d_board / 0.004, 0.0, 1.0)
    board_halo = np.exp(-(d_board / 0.016) ** 2)
    # ...and the boards themselves are not all the same shade.
    board_id = np.floor(Y / BOARD_M).astype(int) % 32
    board_shade = (rng.random(32) - 0.5)[board_id]

    height = 0.0022 * agg + 0.0009 * fines - 0.0016 * board_core
    nx, ny, nz = gradient_normal(height, res, STRUCT_MICRO_M, strength=1.0)
    ndl = nx * SUN[0] + ny * SUN[1] + nz * SUN[2]
    bake = 0.44 + 0.56 * np.clip(ndl, 0.0, None) / SUN[1]

    mult = log_multiplier([(0.60, blotch), (0.40, agg), (0.12, fines),
                           (0.26, board_shade), (0.70, bake - bake.mean())],
                          amplitude=0.090)
    mult = mult * (1.0 - 0.22 * board_core - 0.07 * board_halo)

    # Hairline shrinkage cracks and the odd chipped arris. Sparse.
    crack = ridged(res, 4, 4, rng)
    crack = np.clip((crack - 0.955) / 0.045, 0.0, 1.0)
    mult = mult * (1.0 - 0.30 * crack)

    # Chroma tilt on its OWN field, never on the value field: keyed off the same
    # noise, r, g and b cross their 5-bit bucket edges together and a
    # straight-down frame measures the same number of buckets however wide the
    # luminance spread is (see the dead ends in NOTES.md).
    tilt = normalise(fbm(res, 14, 3, rng), -1.0, 1.0)
    m = np.empty((res, res, 3))
    m[:, :, 0] = mult * (1.0 + 0.026 * tilt)
    m[:, :, 1] = mult * (1.0 + 0.004 * tilt)
    m[:, :, 2] = mult * (1.0 - 0.030 * tilt)
    for k in range(3):
        m[:, :, k] /= np.percentile(m[:, :, k], 99.8)
    m = np.clip(m, 0.02, 1.0)
    gain = report_micro("struct", m)
    save_rgb(l2s(m), "struct_micro.png")
    return gain


# =====================================================================
#  GRASS TUFT CARD  (§5: "sparse grass-card tufts near the plaza edge only")
# =====================================================================
TUFT_RES = 256


def build_grass_tuft():
    rng = np.random.default_rng(606060)
    res = TUFT_RES
    alpha = np.zeros((res, res))
    tint = np.zeros((res, res))          # 0 = base green at the root, 1 = dry tip

    xs = np.arange(res)[None, :].astype(np.float64)
    ys = np.arange(res)[:, None].astype(np.float64)

    # Blades are drawn, not painted: each is a quadratic Bezier from a root on
    # the baseline to a tip, tapering from BLADE_W to zero. Exact, re-runnable.
    n_blades = 26
    for i in range(n_blades):
        root_x = res * (0.08 + 0.84 * rng.random())
        lean = (rng.random() * 2.0 - 1.0) * res * 0.30
        height = res * (0.42 + 0.55 * rng.random())
        bend = (rng.random() * 2.0 - 1.0) * res * 0.16
        width = res * (0.016 + 0.014 * rng.random())
        # sample the curve densely enough that consecutive samples overlap
        steps = 220
        for s in range(steps):
            t = s / (steps - 1.0)
            mt = 1.0 - t
            cx = mt * mt * root_x + 2 * mt * t * (root_x + bend) + t * t * (root_x + lean)
            cy = res - 1.0 - (mt * mt * 0.0 + 2 * mt * t * (height * 0.62) + t * t * height)
            w = width * (1.0 - 0.88 * t)
            d = np.sqrt((xs - cx) ** 2 + (ys - cy) ** 2)
            hit = np.clip(1.0 - (d - w) / 1.4, 0.0, 1.0)
            alpha = np.maximum(alpha, hit)
            tint = np.where(hit > 0.5, np.maximum(tint, t), tint)

    # AUTHORED AT hex/GAIN, like every other texture in this family.
    #
    # This was the bug the black-fringe regression was half made of. The card
    # used to be authored on the RAW §3 hexes while the ground beside it is
    # authored at hex/GRASS_GAIN, so the card was carrying its own light gain
    # baked into the albedo - and its blue channel, whose gain is 1.587 against
    # red's 1.256, was 32% too high relative to the rest. No scalar in the
    # material can fix a per-channel error; a tuft calibrated to match the
    # ground's luminance came out blue-grey, and one calibrated to match its
    # hue came out dark. Authored here on the same albedo the ground slab uses,
    # the only thing left between the card and the ground is a scalar.
    grass = hex_srgb(GRASS_HEX) / GRASS_GAIN
    dry = hex_srgb(GRASS_DRY_HEX) / GRASS_GAIN
    # Roots sit in shade, tips catch the sun and dry out - inside §3 either way.
    shade = 0.66 + 0.30 * tint[:, :, None]
    col = (grass[None, None, :] * shade
           + (dry - grass)[None, None, :] * (0.30 * tint[:, :, None]))
    # Kill colour fringing: alpha-scissored edges must carry the blade's colour,
    # never the black of an empty buffer.
    col = np.where(alpha[:, :, None] > 0.02, col, grass[None, None, :] * 0.8)
    print("TUFT coverage %.1f%% of the card" % (100.0 * (alpha > 0.5).mean()))
    report_tuft(col, alpha, grass)
    save_rgb(col, "grass_tuft.png", alpha=alpha)


def report_tuft(col, alpha, grass_albedo):
    """Print the mat_grass_tuft.tres albedo_color that lands the card on §3.

    The band has to measure the SAME as the ground it stands in - a critic
    measured the shipped one at 0.37x the grass around it and called it a black
    scabby fringe. With Yard._tuft_card_mesh giving every face of the crossed
    card the same straight-UP normal, a tuft takes exactly the light a flat
    patch of ground takes, so "measures the same" reduces to "has the same mean
    albedo", and that is a scalar this function can solve for exactly.

    Godot multiplies in LINEAR space and linearises albedo_color first, so the
    mean is taken in linear and the printed number is re-encoded to sRGB.
    """
    m = alpha > 0.5
    w = np.array([0.2126, 0.7152, 0.0722])
    mean_lin = s2l(col)[m].mean(axis=0)
    want_lin = s2l(grass_albedo)
    gain_lin = want_lin / np.maximum(mean_lin, 1e-9)
    # SOLVED ON LUMINANCE, not on the mean of the three channel gains. The card
    # is a grass <-> DRY-grass blend (the tips dry out, §3 has both), so it is
    # legitimately a few per cent redder than flat #6b8f3e and no single scalar
    # can put all three channels on the ground at once. What has to match is
    # what a critic measures - "a lit tuft within 15/255 of the ground it stands
    # in" is a luminance statement - and the residual hue error stays inside the
    # grass<->dry envelope surface_detail.gd already polices, by construction.
    scalar = float((w * mean_lin * gain_lin).sum() / (w * mean_lin).sum())
    resid = gain_lin / scalar
    print("TUFT card mean albedo sRGB rgb(%.1f,%.1f,%.1f), ground albedo rgb(%.1f,%.1f,%.1f)"
          % (*(l2s(mean_lin) * 255.0), *(grass_albedo * 255.0)))
    print("TUFT per-channel gain needed (linear) %.4f %.4f %.4f  -> luminance scalar %.4f"
          % (*gain_lin, scalar))
    print("TUFT residual hue after the scalar (1.0 = on the ground): %.3f %.3f %.3f"
          % tuple(resid))
    print("TUFT   mat_grass_tuft.tres  albedo_color = Color(%.5f, %.5f, %.5f, 1)"
          % tuple(l2s(np.full(3, scalar))))
    # ...and how far the darkest and brightest covered texel then sit from the
    # ground, which is what the no-black-fringe floor in surface_detail.gd sees.
    lum = (s2l(col)[m] * w).sum(axis=1) * scalar
    ref = float((want_lin * w).sum())
    r = lum / ref                                   # linear luminance x ground
    print("TUFT covered texel vs the ground it stands in - linear luminance ratio "
          "min %.3f p02 %.3f mean %.3f max %.3f" % (r.min(), np.percentile(r, 2),
                                                    r.mean(), r.max()))
    print("TUFT   ...which a viewer reads as roughly x%.3f (darkest blade root) "
          "to x%.3f (brightest sunlit tip) of the ground's rendered value"
          % (r.min() ** (1.0 / 2.4), r.max() ** (1.0 / 2.4)))


# =====================================================================
#  POND RIPPLES  (§5: "scrolling normal ripples and a soft edge fade")
# =====================================================================
WATER_RES = 512
WATER_TILE_M = 5.0


def build_water_normal():
    """A tangent-space normal map for the pond, built from a sum of sinusoids.

    Sinusoids rather than noise because a wave field IS a sum of sinusoids, and
    because integer wave numbers over the tile make the result seamless exactly,
    with no lattice to soften. Fourteen of them across three octaves of
    wavelength, amplitudes falling as 1/k so the surface is smooth at large
    scale and chopped at small, directions spread so the sheet never reads as
    corduroy when the material scrolls it.

    This is the ONE normal map in the ground family - see the header for why the
    others bake their light instead. Water cannot: its whole appearance is the
    specular highlight moving, and there is nothing to bake that into. Its
    .import file is written alongside it with compress/normal_map=1, because a
    normal map decoded as sRGB comes out as a constant diagonal tilt across the
    entire surface, which is silently and completely wrong.
    """
    res = WATER_RES
    u = (np.arange(res) + 0.5) / res
    U = u[None, :]
    V = u[:, None]
    rng = np.random.default_rng(4242)
    height = np.zeros((res, res))
    # Wave numbers stop at 7. An earlier version ran to 11 and the pond rendered
    # as a fine crosshatch - a fabric weave, not water: sinusoids that dense
    # over a 3 m tile beat against each other into a visible lattice. Long,
    # shallow swells are what a sheltered pond actually has.
    waves = [(1, 2), (2, 1), (3, -1), (1, -3), (2, 3), (-3, 2), (4, 1), (1, -4),
             (5, 3), (-3, 5), (6, -2), (2, 6), (7, 4), (-5, 7)]
    for nx, ny in waves:
        k = math.hypot(nx, ny)
        amp = 1.0 / (k ** 1.35)
        phase = rng.random() * 2.0 * math.pi
        height += amp * np.sin(2.0 * np.pi * (nx * U + ny * V) + phase)
    height *= 0.016 / max(np.abs(height).max(), 1e-9)   # 1.6 cm of relief over 5 m

    px_m = WATER_TILE_M / res
    dzdx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) / (2 * px_m)
    dzdy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) / (2 * px_m)
    nx = -dzdx
    ny = dzdy                    # +G is up the image: Godot expects OpenGL-style
    nz = np.ones_like(nx)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    out = np.empty((res, res, 3))
    out[:, :, 0] = nx / ln * 0.5 + 0.5
    out[:, :, 1] = ny / ln * 0.5 + 0.5
    out[:, :, 2] = nz / ln * 0.5 + 0.5
    print("WATER normal: max slope %.1f deg over a %.1f m tile"
          % (math.degrees(math.atan(np.abs(np.sqrt(dzdx ** 2 + dzdy ** 2)).max())),
             WATER_TILE_M))
    # A normal map is DATA, not colour: it must go through the pipeline with no
    # transfer function on it, so the bytes are written straight through.
    save_raw(out, "water_normal.png")
    write_normal_import("water_normal.png")


def save_raw(img, out_name):
    H, W = img.shape[:2]
    rgba = np.ones((H, W, 4), dtype=np.float32)
    rgba[:, :, :3] = np.clip(img, 0.0, 1.0)
    rgba = np.flipud(rgba)
    out_rel = os.path.join("assets", "textures", out_name)
    out = os.path.join(root, out_rel)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    im = bpy.data.images.new(out_name, width=W, height=H, alpha=False,
                             float_buffer=False)
    im.colorspace_settings.name = "Non-Color"
    im.pixels.foreach_set(rgba.ravel())
    im.file_format = "PNG"
    im.filepath_raw = out
    im.save()
    print("TERRAIN_TEX_OK", out_rel, W, "x", H, os.path.getsize(out))


def write_normal_import(name):
    """Godot's importer decides sRGB-vs-linear from compress/normal_map, and its
    'detect' default only fires in the editor GUI - a headless --import leaves it
    at 0 and the map is read as colour. Writing the .import ourselves is the only
    way the CLI pipeline gets this right. Godot rewrites [remap] and [deps] on
    import and preserves [params], which is the half that matters."""
    path = os.path.join(root, "assets", "textures", name + ".import")
    if os.path.exists(path):
        txt = open(path).read()
        if "compress/normal_map=1" in txt:
            print("NORMAL_IMPORT already set", name)
            return
        txt = txt.replace("compress/normal_map=0", "compress/normal_map=1")
        open(path, "w").write(txt)
        print("NORMAL_IMPORT patched", name)
        return
    open(path, "w").write(
        "[remap]\n\nimporter=\"texture\"\ntype=\"CompressedTexture2D\"\n\n"
        "[deps]\n\nsource_file=\"res://assets/textures/%s\"\n\n"
        "[params]\n\ncompress/mode=0\ncompress/normal_map=1\n"
        "mipmaps/generate=true\nprocess/fix_alpha_border=true\n"
        "detect_3d/compress_to=1\n" % name)
    print("NORMAL_IMPORT written", name)


build_grass_macro()
build_grass_micro()
build_plaza_macro()
build_plaza_micro()
build_struct_macro()
build_struct_micro()
build_grass_tuft()
build_water_normal()
print("TERRAIN_TEXTURES_DONE")
