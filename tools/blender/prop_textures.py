"""Generate the PROP surface family — ART_DIRECTION.md §5, the four material
kinds. Re-runnable numpy, no downloads, no photo textures (hard rule 1), same
discipline as dev_textures.py and terrain_textures.py; the noise primitives are
literally the same ones, imported from _texnoise.py.

WHY THIS FILE EXISTS
--------------------
A §9 visual review measured a wooden crate's lit front face at 1.7 m:

    50,600 px, luminance sd 0.91, range 119-129, 5 distinct 5-bit colours

against the concrete slab it was standing on, in the same frame under the same
sun: sd 8.28, 30 colours. The world had been textured and the props had not, and
props are the only thing the player ever holds up to their face. §5 has always
asked for planked wood, brushed metal, moulded plastic and speckled concrete;
nobody had built them.

HOW A PROP GETS A SURFACE, AND WHY IT IS NOT THE GROUND'S RECIPE
---------------------------------------------------------------
The ground is world-space triplanar and bakes its own sun term into the albedo,
because the ground never moves and the sun never moves (§1: noon forever). A
PROP MOVES. Baked light on a prop is wrong the instant the player picks it up
and rotates it, which is the single most common thing that happens to a prop in
this game. So:

  * every prop is CUBE-PROJECTED in props_lib.emit() at exactly 1 UV unit per
    metre, per-face along its dominant axis (see `unwrap_box` there). One
    texture fetch, not triplanar's three, tangents that Godot can actually build,
    and identical texel density on a 0.5 m crate and an 8 m girder.
  * the relief is a REAL TANGENT-SPACE NORMAL MAP, so it re-lights correctly
    when a prop is carried, spun and dropped.
  * the U axis of that projection is always the prop's own longer horizontal
    axis on side faces, so PLANKS RUN ALONG THE BOARD and BRUSHING RUNS ALONG
    THE BEAM without any per-prop authoring.

THE MULTIPLIER CONTRACT (this is the part that is easy to get wrong)
--------------------------------------------------------------------
Props are RECOLOURABLE. §3 gives plastic three hues, the sidecars carry tints,
and the Colour tool paints any prop any palette colour — all of it by setting
`albedo_color` on an instance override of the shared material (§9). So a prop
albedo texture may NOT carry the colour; if it did, a blue barrel would render
as blue x red.

Every texture here is therefore a NEUTRAL PER-CHANNEL LINEAR MULTIPLIER whose
three channel means are fitted to exactly TEX_MEAN, and `albedo_color` carries
the palette hex multiplied by 1/TEX_MEAN in LINEAR space (Godot linearises
albedo_color). Because the mean is the same constant for all four materials,
that reciprocal is ONE number — `PropTextureGain` in prop_registry.gd — and a
tint or a paint colour only has to be multiplied by it once, in one place.

Chroma variation still works: the multiplier is per-channel, so a latewood band
that pulls red up and blue down tilts the hue of whatever colour is underneath
without ever inventing a colour of its own (§3).

AND THE CHROMA FIELD IS ITS OWN NOISE. terrain_textures.py recorded this dead
end and it applies identically here: key chroma off the same field as value and
r, g and b cross their 5-bit bucket edges together, so a frame measures ~22
buckets however wide the luminance spread is. Every material below tilts hue on
a field it does not share with its value.

Output: assets/textures/prop_{wood,metal,plastic,concrete}_albedo.png
        assets/textures/prop_{wood,metal,plastic,concrete}_normal.png
        assets/textures/prop_metal_rough.png
Run:  tools/bin/blend.sh tools/blender/prop_textures.py
      tools/bin/import.sh
"""
import sys, os, math

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
from _texnoise import (hex_srgb, s2l, l2s, value_noise, value_noise_rect,
                       fbm, ridged, normalise, gradient_normal)
import bpy
import numpy as np

root = C.root_arg()
C.wipe()

# ---------------------------------------------------------------------------
#  The one constant the Godot side has to agree with.
#
#  Every albedo texture's per-channel LINEAR mean is fitted to this exactly, so
#  the compensation the materials (and every tint, and every painted colour)
#  need is the single scalar 1/TEX_MEAN = 1.25. Anything below 1.0 works; 0.80
#  is the largest value that still leaves a real +25% of headroom above the mean
#  before the texture clips, which is what a sunlit aggregate chip or a brushed
#  highlight needs.
# ---------------------------------------------------------------------------
TEX_MEAN = 0.80

# One metre per UV unit is set by props_lib.unwrap_box(); these are the tile
# sizes in metres, i.e. what uv1_scale must be set to in the .tres.
TILE_M = {"wood": 1.0, "metal": 1.0, "plastic": 0.5, "concrete": 2.0}
RES = {"wood": 1024, "metal": 1024, "plastic": 512, "concrete": 1024}

# §5's roughness per kind, for the record and for the roughness map's centre.
ROUGHNESS = {"wood": 0.75, "metal": 0.45, "plastic": 0.30, "concrete": 0.85}


# =====================================================================
#  fitting a multiplier field
# =====================================================================
def fit_mean(m, target=TEX_MEAN, floor=0.04):
    """Scale each channel of a positive field so that, AFTER clipping to 1.0,
    its mean is exactly `target`.

    Clipping is what makes this need solving rather than dividing: scale by
    target/mean and the clip immediately pulls the mean back under target. The
    map s -> mean(clip(m*s, floor, 1)) is monotonic in s, so a bisection lands
    on it exactly, and 60 steps is far below float precision and free.
    """
    out = np.empty_like(m)
    for c in range(m.shape[2]):
        ch = m[:, :, c]
        lo, hi = 1e-6, 1e6
        for _ in range(60):
            s = 0.5 * (lo + hi)
            if np.clip(ch * s, floor, 1.0).mean() < target:
                lo = s
            else:
                hi = s
        out[:, :, c] = np.clip(ch * 0.5 * (lo + hi), floor, 1.0)
    return out


def report(kind, mult, height, tile_m):
    """Everything a reader needs to check this texture without opening it."""
    means = mult.reshape(-1, 3).mean(axis=0)
    lum = 0.2126 * mult[:, :, 0] + 0.7152 * mult[:, :, 1] + 0.0722 * mult[:, :, 2]
    # what the rendered pixel does, as a FRACTION of the flat material it
    # replaces: this is the number the §9 review's "sd 0.91" is about.
    rel = lum / lum.mean()
    px_m = tile_m / mult.shape[0]
    slope = 0.0
    if height is not None:
        gx = np.abs(np.diff(height, axis=1)).max() / px_m
        gy = np.abs(np.diff(height, axis=0)).max() / px_m
        slope = math.degrees(math.atan(max(gx, gy)))
    print("PROPTEX %-9s %4d px over %.2f m (%.0f px/m)  channel means "
          "(%.4f,%.4f,%.4f)" % (kind, mult.shape[0], tile_m,
                                mult.shape[0] / tile_m, means[0], means[1], means[2]))
    print("        rendered multiplier %.3f .. %.3f, sd %.4f of the mean "
          "(i.e. +-%.1f/255 on a mid-grey face)"
          % (rel.min(), rel.max(), rel.std(), rel.std() * 180.0))
    if height is not None:
        print("        relief %.2f mm peak-to-peak, steepest slope %.1f deg"
              % ((height.max() - height.min()) * 1000.0, slope))
    return means


def save_srgb(img_lin, out_name):
    """A colour texture: linear multiplier in, sRGB-encoded PNG out."""
    _save(l2s(np.clip(img_lin, 0.0, 1.0)), out_name, raw=False)


def save_data(img, out_name):
    """A DATA texture (normal, roughness): bytes straight through, no transfer
    function, `Non-Color` on the Blender image so nothing re-encodes it."""
    _save(img, out_name, raw=True)


def _save(img, out_name, raw):
    if img.ndim == 2:
        img = np.repeat(img[:, :, None], 3, axis=2)
    H, W = img.shape[:2]
    rgba = np.ones((H, W, 4), dtype=np.float32)
    rgba[:, :, :3] = np.clip(img, 0.0, 1.0)
    rgba = np.flipud(rgba)               # Blender buffers are bottom-row-first
    out_rel = os.path.join("assets", "textures", out_name)
    out = os.path.join(root, out_rel)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    im = bpy.data.images.new(out_name, width=W, height=H, alpha=False,
                             float_buffer=False)
    if raw:
        im.colorspace_settings.name = "Non-Color"
    im.pixels.foreach_set(rgba.ravel())
    im.file_format = "PNG"
    im.filepath_raw = out
    im.save()
    print("PROPTEX_OK", out_rel, W, "x", H, os.path.getsize(out))


def normal_map(height, res, tile_m, name):
    """Tangent-space OpenGL normal map from a height field in METRES.

    +G is up the image, which is what Godot expects. The .import is written by
    write_normal_import() for the reason terrain_textures.py documents: Godot's
    'detect' default for compress/normal_map only fires in the editor GUI, and a
    headless --import leaves a normal map being decoded as sRGB — which renders
    as one constant tilt across the whole surface, silently and completely
    wrong.
    """
    px_m = tile_m / res
    dzdx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) / (2 * px_m)
    dzdy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) / (2 * px_m)
    nx, ny, nz = -dzdx, dzdy, np.ones_like(height)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    out = np.empty((res, res, 3))
    out[:, :, 0] = nx / ln * 0.5 + 0.5
    out[:, :, 1] = ny / ln * 0.5 + 0.5
    out[:, :, 2] = nz / ln * 0.5 + 0.5
    save_data(out, name)
    write_normal_import(name)


def write_normal_import(name):
    """See terrain_textures.py's copy — same trap, same fix. Kept here rather
    than shared because it is four lines of string and this file must stay
    runnable on its own."""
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


def chroma(mult, tilt, dr, dg, db):
    """Apply a hue tilt to a scalar multiplier, returning the 3-channel field.
    `tilt` MUST be a field that does not share its noise with the value field —
    see the header."""
    out = np.empty(mult.shape + (3,))
    out[:, :, 0] = mult * (1.0 + dr * tilt)
    out[:, :, 1] = mult * (1.0 + dg * tilt)
    out[:, :, 2] = mult * (1.0 + db * tilt)
    return out


def wrapped(d, period):
    """Signed distance to the nearest multiple of `period`, so a feature drawn
    with it tiles exactly."""
    return np.abs((d + period * 0.5) % period - period * 0.5)


# =====================================================================
#  WOOD — §5 "planked albedo, grain normal map, roughness 0.75"
# =====================================================================
# 5 boards to the metre. The pitch is EXACT (0.200 m), which is hard rule 3's
# spirit applied to a manufactured object: sawn boards come in stock widths and
# a crate built out of them has its board lines on a regular pitch. The
# irregularity is in the grain, the shade of each board and the knots — never in
# the geometry of the joinery.
WOOD_BOARDS = 5
WOOD_GROOVE_M = 0.005          # the gap between two boards
WOOD_JOINT_M = 0.004           # a butt joint across a board


def build_wood():
    kind = "wood"
    res, tile = RES[kind], TILE_M[kind]
    rng = np.random.default_rng(70012)
    u = (np.arange(res) + 0.5) / res * tile          # metres along the boards
    v = (np.arange(res) + 0.5) / res * tile          # metres across the boards
    U, V = np.meshgrid(u, v)

    pitch = tile / WOOD_BOARDS
    board_id = np.floor(V / pitch).astype(int) % WOOD_BOARDS
    d_edge = wrapped(V, pitch)                        # distance to a board edge

    # --- the joinery ----------------------------------------------------
    groove = np.clip(1.0 - d_edge / (WOOD_GROOVE_M * 0.5), 0.0, 1.0)
    groove_halo = np.exp(-(d_edge / (WOOD_GROOVE_M * 1.6)) ** 2)
    # ONE butt joint per board per tile, staggered board to board. One joint per
    # board means the board is a single wrapping segment, so its shade is
    # continuous across the tile edge and the texture stays seamless — two
    # joints would need two shades and would seam at u = 0.
    joint_u = (np.arange(WOOD_BOARDS) * (tile / WOOD_BOARDS) + 0.07 * tile)
    d_joint = wrapped(U - joint_u[board_id], tile)
    joint = np.clip(1.0 - d_joint / (WOOD_JOINT_M * 0.5), 0.0, 1.0)
    joint *= (d_edge > WOOD_GROOVE_M * 0.5)           # do not cross the groove

    # --- board-to-board shade -------------------------------------------
    # Sawn from different logs; this is the biggest single source of variation
    # on a real crate and the cheapest to read at 20 m.
    # A PERMUTATION, NOT FIVE INDEPENDENT DRAWS. With only five boards to the
    # tile, an independent draw can land all five within a few per cent of each
    # other, and it did: a lit flat board measured sd 5.94 where the same
    # texture on a luckier seed would have measured half again as much. Spanning
    # -1..1 by construction and shuffling the order keeps the spread guaranteed
    # and the arrangement random, which is what "sawn from different logs"
    # actually means.
    board_tone = rng.permutation(np.linspace(-1.0, 1.0, WOOD_BOARDS))
    tone = board_tone[board_id]
    # ...and every board is CUPPED: sawn timber dries hollow, so it is darker
    # toward its two edges and catches the light along its crown. This is the
    # one wood feature at a scale (0.20 m) that survives the mip chain at
    # arm's length — the grain itself is 1-3 texels and is filtered away by
    # 1.7 m, which is exactly why the first version of this texture measured
    # sd 6.84 against an 8.28 bar.
    t_board = d_edge / (pitch * 0.5)                  # 0 at the crown, 1 at an edge
    cup = 1.0 - t_board * t_board

    # --- grain ----------------------------------------------------------
    # value_noise_rect(res, px, py): px cells across the image, py cells down.
    # px small + py large = features WIDE in u and THIN in v, i.e. grain running
    # along the board. Three octaves, plus one slow "cathedral" figure.
    grain = (1.00 * value_noise_rect(res, 5, 460, rng)
             + 0.55 * value_noise_rect(res, 9, 900, rng)
             + 0.30 * value_noise_rect(res, 17, 1700, rng)) / 1.85
    # Cathedral figure, at a scale the mip chain keeps: 45 mm and 22 mm bands,
    # not the 14 mm the first version used. At 1.7 m a 1 m face is ~345 screen
    # pixels against 1024 texels, so anything under ~5 mm is filtered away and
    # anything under ~15 mm is halved.
    figure = (0.60 * value_noise_rect(res, 3, 22, rng)
              + 0.40 * value_noise_rect(res, 5, 45, rng))
    # latewood: the dark half of the grain cycle is narrower and harder than the
    # early wood, so the field is skewed rather than symmetric.
    late = np.clip(grain, 0.0, None) ** 1.6 - np.clip(-grain, 0.0, None) ** 1.1

    # --- knots ------------------------------------------------------------
    knots = np.zeros((res, res))
    for _ in range(7):
        ku, kv = rng.random() * tile, rng.random() * tile
        r = rng.uniform(0.012, 0.026)
        du = wrapped(U - ku, tile) / 1.7          # a knot is an ellipse across grain
        dv = wrapped(V - kv, tile)
        d = np.sqrt(du * du + dv * dv)
        core = np.clip(1.0 - d / r, 0.0, 1.0)
        rings = np.cos(d / r * 9.0) * np.exp(-(d / (r * 2.2)) ** 2)
        knots += core * 1.1 + rings * 0.35

    # --- saw / planer marks: fine ticks ACROSS the grain -------------------
    saw = value_noise_rect(res, 380, 7, rng)

    # --- compose the multiplier -------------------------------------------
    val = (0.150 * tone
           + 0.100 * cup
           + 0.130 * late
           + 0.145 * figure
           + 0.024 * saw
           - 0.230 * knots
           - 0.520 * groove
           - 0.120 * groove_halo
           - 0.300 * joint)
    mult = np.exp(val)
    # Wood's chroma tilt: the darker latewood is also REDDER, and that is real,
    # but the field that carries it is its own noise (see the header) so hue and
    # value do not cross their 5-bit bucket edges together.
    tilt = normalise(0.6 * fbm(res, 9, 3, rng) + 0.4 * value_noise_rect(res, 6, 120, rng),
                     -1.0, 1.0)
    m3 = chroma(mult, tilt, 0.055, 0.005, -0.075)
    m3 = fit_mean(m3)

    # --- relief -----------------------------------------------------------
    height = (-0.0045 * groove - 0.0016 * groove_halo - 0.0022 * joint
              + 0.0011 * cup + 0.00035 * grain + 0.00012 * saw
              - 0.0007 * np.clip(knots, 0.0, 2.0))
    report(kind, m3, height, tile)
    save_srgb(m3, "prop_wood_albedo.png")
    normal_map(height, res, tile, "prop_wood_normal.png")


# =====================================================================
#  METAL — §5 "brushed albedo, roughness 0.45, modest env response"
# =====================================================================
# The review's finding on metal was not about colour: "the girder's highlight is
# uniform with NO DIRECTIONAL ROLL-OFF — it reads as grey card at 1.7 m." That
# is a specular complaint, so metal is the one kind that also ships a ROUGHNESS
# map, and mat_prop_metal turns on anisotropy along the brushing direction. A
# brushed surface's highlight is a smear along the grain, and a smear needs
# something to vary along.
def build_metal():
    kind = "metal"
    res, tile = RES[kind], TILE_M[kind]
    rng = np.random.default_rng(880451)
    u = (np.arange(res) + 0.5) / res * tile
    U, V = np.meshgrid(u, u)

    # --- brushing, ACROSS THREE DECADES OF SCALE -------------------------
    # The first version of this texture put all of its brushing at 1-3 texels
    # and measured sd 3.59 on a steel crate at 1.7 m against an 8.28 bar: the
    # mip chain filters a 1 mm feature to nothing by arm's length, so a texture
    # made only of them is a grey card exactly as the review said. A rolled and
    # brushed plate has structure at every scale between the belt's grit and the
    # width of the mill, so the field is built that way: coarse bands first.
    band = (1.00 * value_noise_rect(res, 3, 26, rng)
            + 0.70 * value_noise_rect(res, 4, 70, rng)
            + 0.45 * value_noise_rect(res, 6, 180, rng)) / 2.15
    brush = (1.00 * value_noise_rect(res, 3, 900, rng)
             + 0.60 * value_noise_rect(res, 5, 1800, rng)
             + 0.35 * value_noise_rect(res, 11, 3400, rng)) / 1.95
    # a few deeper drag lines the wheel left
    drag = np.clip(np.abs(value_noise_rect(res, 4, 2200, rng)) - 0.62, 0.0, 1.0) * 3.0

    # --- rolled plate: cm-scale mottle and faint mill scale --------------
    plate = 0.45 * fbm(res, 5, 3, rng) + 0.35 * fbm(res, 11, 3, rng) \
        + 0.20 * fbm(res, 26, 2, rng)
    scale_patch = np.clip(normalise(fbm(res, 7, 3, rng), 0.0, 1.0) - 0.55, 0.0, 1.0) * 2.2

    # --- handling: scuffs and a few real scratches -----------------------
    scuff = np.clip(ridged(res, 5, 4, rng) - 0.93, 0.0, 1.0) / 0.07
    scratch = np.clip(ridged(res, 9, 3, rng) - 0.972, 0.0, 1.0) / 0.028

    val = (0.130 * band
           + 0.078 * brush
           - 0.060 * drag
           + 0.135 * plate
           - 0.130 * scale_patch
           + 0.070 * scuff
           + 0.060 * scratch)
    mult = np.exp(val)
    # Steel is nearly neutral, so its hue tilt is small and cool-to-warm rather
    # than a colour: mill scale reads blue-grey, a polished scuff reads warm.
    tilt = normalise(0.55 * fbm(res, 13, 3, rng) + 0.45 * fbm(res, 31, 2, rng), -1.0, 1.0)
    m3 = chroma(mult, tilt, 0.028, 0.004, -0.030)
    m3 = fit_mean(m3)

    # --- relief: shallow. A brushed finish is microns, not millimetres, but
    # the normal only has to bend the highlight, not cast a shadow.
    height = (0.00012 * brush + 0.00035 * band - 0.00022 * drag
              + 0.00060 * plate - 0.00040 * scratch)
    report(kind, m3, height, tile)
    save_srgb(m3, "prop_metal_albedo.png")
    normal_map(height, res, tile, "prop_metal_normal.png")

    # --- roughness map ---------------------------------------------------
    # Centred on §5's 0.45. Brushing runs it 0.34..0.58: the polished troughs
    # take the highlight and the dragged ridges kill it, which IS the brushed
    # look. A scratch is bright because it is SMOOTHER, so it goes DOWN in
    # roughness, and mill scale is dull, so it goes up.
    rough = (ROUGHNESS[kind]
             - 0.085 * brush - 0.075 * band + 0.070 * drag
             + 0.060 * scale_patch - 0.090 * scratch + 0.030 * scuff)
    rough = np.clip(rough, 0.20, 0.72)
    print("PROPTEX metal      roughness map %.3f .. %.3f (centre %.2f, sd %.3f)"
          % (rough.min(), rough.max(), ROUGHNESS[kind], rough.std()))
    # Downsampled: roughness has no fine structure worth a full 1024, and this
    # is the one extra texture the kind costs.
    half = rough.reshape(res // 2, 2, res // 2, 2).mean(axis=(1, 3))
    save_data(half, "prop_metal_rough.png")


# =====================================================================
#  PLASTIC — §5 "smooth, roughness 0.3, saturated; barrels get a moulded
#  seam line"
# =====================================================================
# THE SEAM IS GEOMETRY, NOT TEXTURE, and that is a deliberate decision recorded
# here so nobody re-litigates it. A drum's parting line runs down the barrel in
# exactly two places, 180 degrees apart, because a mould has two halves. A
# cube-projected tiling texture cannot know where those two places are: a
# vertical line at u = 0 lands wherever x or y crosses a tile boundary, which on
# a 0.6 m drum in a 0.5 m tile is FOUR seams in the wrong places. So
# props_containers.drum() raises two real beads (see its `seam` argument) and
# this texture carries what a moulded surface actually has everywhere: mould
# stipple, flow, pigment mottle and UV chalking.
# =====================================================================
#  MOULDED, NOT SMOOTH — closing §5's plastic gap
# =====================================================================
# §5 asks plastic for "smooth, roughness 0.3, saturated; barrels get a moulded
# seam line", and SMOOTH IS A STATEMENT ABOUT ROUGHNESS, NOT ABOUT RELIEF. A
# blow-moulded drum is specular and it is not flat: the tool leaves flow swells
# radiating from the gate, a stipple where the mould is textured, and stacking
# witness rings where drums have sat on each other in a yard.
#
# The gap was measured rather than assumed. `prop_surface` section A projects its
# rectangle from the subject's own face, which centres it on the screen — where
# the HUD draws the crosshair. Masked out, this material read **sd 7.18 against
# the file's 8.28 absolute bar**, the weakest of §5's four kinds by a wide
# margin: the crosshair had been carrying it (10.57 with the HUD up).
#
# So the RELIEF is deepened and nothing else is: roughness stays at §5's 0.30,
# the chroma tilt weights are untouched, and the albedo's per-channel linear mean
# is still fitted to TEX_MEAN, so every tint, every painted colour and every
# `palette_audit` hex is unmoved. What changed is the height field the normal map
# is built from, plus one term that did not exist.
#
#     flow swells      0.00090 -> 0.00230 m      the gate's own signature
#     mould stipple    0.00022 -> 0.00055 m      the textured tool
#     scuff           -0.00018 -> -0.00040 m     white stress marks, pressed IN
#     witness rings         --  -> 0.00120 m     NEW: shallow horizontal bands
#                                                where drums stack, one per
#                                                ~0.17 m of the 0.5 m tile
#
# A 2.3 mm swell over a 0.5 m tile is a slope of about half a degree — invisible
# as a bump and worth real light and shade under a 55-degree sun, which is
# exactly the difference between a moulded drum and a coloured cylinder.
def build_plastic():
    kind = "plastic"
    res, tile = RES[kind], TILE_M[kind]
    rng = np.random.default_rng(31415926)

    # --- mould stipple: the fine matte pebbling a textured tool leaves ----
    stipple = 0.65 * fbm(res, 150, 2, rng) + 0.35 * fbm(res, 300, 1, rng)
    # --- flow: long smooth swells from the gate --------------------------
    flow = (0.55 * value_noise_rect(res, 3, 14, rng)
            + 0.30 * value_noise_rect(res, 4, 40, rng)
            + 0.15 * value_noise_rect(res, 7, 90, rng))
    # --- pigment: masterbatch never disperses perfectly ------------------
    pigment = 0.45 * fbm(res, 4, 3, rng) + 0.35 * fbm(res, 8, 3, rng) \
        + 0.20 * fbm(res, 19, 2, rng)
    # --- chalking: sun-bleached patches, PALER and less saturated --------
    chalk = np.clip(normalise(fbm(res, 6, 3, rng), 0.0, 1.0) - 0.58, 0.0, 1.0) * 2.4
    # --- handling scuffs: white stress marks on a bent wall --------------
    scuff = np.clip(ridged(res, 6, 4, rng) - 0.945, 0.0, 1.0) / 0.055

    # --- witness rings: a yard drum spends its life stacked, and the rim of
    # the drum under it presses a shallow band into the wall. Horizontal, so
    # they run round the drum rather than up it, and low-frequency so they read
    # as bands and not as corduroy.
    yy = np.linspace(0.0, 1.0, res, endpoint=False)[:, None]
    rings = 0.5 * (1.0 + np.cos(2.0 * math.pi * 3.0 * yy))
    rings = np.repeat(rings ** 3.0, res, axis=1)
    # ...and they wander, because a stack is never square. Its own field, per the
    # header's rule about not keying anything off the field it modulates.
    rings = rings * normalise(fbm(res, 5, 2, rng), 0.55, 1.0)

    # THE WEIGHTS ARE 1.6x THE ONES THIS MATERIAL SHIPPED WITH, and that number
    # was solved rather than dialled: with the crosshair masked out the lit face
    # read sd 7.18 against the file's 8.28 bar, the deepened relief alone bought
    # 7.53, and `sd(exp(val)) / mean ~ sd(val)` says the rest has to come from
    # the value field. The MIX is unchanged — every term keeps its share — so
    # what got stronger is how much pigment dispersion, UV chalking and handling
    # a yard drum has had, not what kind of material it is.
    val = (0.083 * stipple + 0.248 * flow + 0.216 * pigment
           + 0.240 * chalk + 0.120 * scuff - 0.072 * rings)
    mult = np.exp(val)
    # Chalked plastic is DESATURATED, not just lighter, which on a multiplier
    # means pulling the strong channel down relative to the weak ones. Its own
    # field again: the value field above already used `chalk`, so the hue tilt
    # rides a separate noise and only borrows chalk's sign.
    tilt = normalise(0.5 * fbm(res, 10, 3, rng) + 0.5 * fbm(res, 23, 2, rng), -1.0, 1.0)
    m3 = chroma(mult, tilt, -0.045, 0.010, 0.055)
    # ...plus the desaturation, applied to every channel by the same amount so
    # it lifts the dark channels toward the bright one.
    m3[:, :, 0] *= (1.0 - 0.030 * chalk)
    m3[:, :, 1] *= (1.0 + 0.020 * chalk)
    m3[:, :, 2] *= (1.0 + 0.055 * chalk)
    m3 = fit_mean(m3)

    height = (0.00055 * stipple + 0.00230 * flow - 0.00040 * scuff
              - 0.00120 * rings)
    report(kind, m3, height, tile)
    save_srgb(m3, "prop_plastic_albedo.png")
    normal_map(height, res, tile, "prop_plastic_normal.png")


# =====================================================================
#  CONCRETE — §5 "aggregate speckle and a chamfer"
# =====================================================================
# The chamfer is geometry and lives in props_lib.chamfer(); this is the
# aggregate. Precast, not site-cast: these props came out of a steel mould, so
# there are no board marks (mat_concrete_struct owns those, for the poured
# world) — what a precast face has is exposed aggregate, sand fines, air voids
# against the mould and the odd chip off an arris.
def build_concrete():
    kind = "concrete"
    res, tile = RES[kind], TILE_M[kind]
    rng = np.random.default_rng(6180339)
    px_m = tile / res

    # --- AGGREGATE AS DISCRETE STONES, not as noise ----------------------
    # A speckle is a population of individual chips with their own sizes and
    # their own shades. Noise thresholds give blobs that all share one shade and
    # read as damp patches; a real speckle is what makes the surface read as
    # concrete rather than as grey paint, and it is what puts DISTINCT COLOURS
    # in the frame rather than one luminance ramp.
    stone = np.zeros((res, res))
    stone_tone = np.zeros((res, res))
    # A SPECKLE, NOT A TERRAZZO — and this is a dead end worth recording,
    # because chasing the sd number straight into the ground produced a
    # beautiful measurement and a floor tile. At 1.7 m the mip chain filters
    # everything under ~5 mm away, so the obvious move was to make the chips
    # bigger and harder until the number came up; three iterations later a lit
    # precast face measured sd 9.16 against an 8.28 bar and rendered as
    # pebbledash: hundreds of high-contrast pebbles, nothing like the plaza it
    # is standing on, and a plain failure of §1's "chunky utilitarian".
    #
    # The fix was not amplitude, it was SCALE: the tile went from 1 m to 2 m
    # (uv1_scale 0.5), which doubles every feature in world units at the same
    # texel count and therefore doubles what survives filtering, and the budget
    # moved off the chips and onto the broad pour-to-pour shade that concrete
    # actually varies by — which is exactly what the plaza's own macro layer
    # does over 60 m. The aggregate went back to what §5 asks for: a speckle,
    # sparse and only just breaking the surface.
    for period, count, r_lo, r_hi in ((10, 40, 0.010, 0.024),
                                      (24, 170, 0.005, 0.011),
                                      (60, 480, 0.002, 0.005)):
        n = value_noise(res, period, rng)
        pass                                     # (period drives the seed only)
        for _ in range(count):
            cu, cv = rng.random() * tile, rng.random() * tile
            r = rng.uniform(r_lo, r_hi)
            uu = (np.arange(res) + 0.5) / res * tile
            du = wrapped(uu - cu, tile)
            dv = wrapped(uu - cv, tile)
            # elliptical, arbitrarily oriented on the two axes only — a chip is
            # not a disc, and a field of discs reads as bubbles.
            ar = rng.uniform(0.65, 1.5)
            d = np.sqrt((du[None, :] / ar) ** 2 + (dv[:, None] * ar) ** 2)
            mask = d < r
            if not mask.any():
                continue
            stone = np.maximum(stone, mask * 1.0)
            stone_tone = np.where(mask, rng.uniform(-1.0, 1.0), stone_tone)

    fines = 0.6 * fbm(res, 200, 2, rng) + 0.4 * fbm(res, 420, 1, rng)
    # POUR SHADE, IN THE BAND THAT ACTUALLY SHOWS ON A PROP. Three octaves at
    # 0.40 / 0.20 / 0.09 m over the 2 m tile. The obvious first try put this at
    # 1.0 / 0.5 / 0.22 m, which measured a fine sd on the TEXTURE and 4.50 on a
    # rendered 2.4 x 1.8 m slab: a 1 m blob is bigger than most props, so it
    # shifts a whole face rather than varying across it. The variation a prop
    # can show is bounded above by its own size — which is the difference
    # between a prop texture and the ground's, where a 20 m feature is small.
    blotch = 0.40 * fbm(res, 5, 3, rng) + 0.35 * fbm(res, 10, 3, rng) \
        + 0.25 * fbm(res, 22, 2, rng)
    # ...and weathering runs DOWNWARD on a cast face, the same leaky integrator
    # mat_concrete_struct uses, for the same reason: rain sheets off a top
    # surface and streaks whatever is below it.
    streak_seed = fbm(res, 30, 2, rng)
    streak = np.zeros((res, res))
    acc = 0.0
    for k in range(res):
        acc = 0.92 * acc + 0.08 * streak_seed[k]
        streak[k] = acc
    streak = normalise(streak, -1.0, 1.0)

    # --- air voids (bug holes): small round pits against the mould face ---
    voids = np.zeros((res, res))
    uu = (np.arange(res) + 0.5) / res * tile
    for _ in range(190):
        cu, cv = rng.random() * tile, rng.random() * tile
        r = rng.uniform(0.0012, 0.0045)
        d = np.sqrt(wrapped(uu - cu, tile)[None, :] ** 2
                    + wrapped(uu - cv, tile)[:, None] ** 2)
        voids = np.maximum(voids, np.clip(1.0 - d / r, 0.0, 1.0))

    val = (0.545 * blotch
           + 0.100 * streak
           + 0.065 * fines
           + 0.330 * stone * stone_tone
           + 0.030 * stone
           - 0.450 * voids)
    mult = np.exp(val)
    # HAIRLINE SHRINKAGE CRACKS AND CHIPPED ARRISES. The measurement that
    # forced these: with broad shade and a speckle alone, a lit precast face
    # measured EDGE DENSITY 1.51 against the plaza's 2.47 in the same frame —
    # the prop's variation was all smooth and the plaza's was not. Concrete
    # cracks, and a crack is the sharpest thing on it. Same construction
    # mat_concrete_struct.tres uses on the poured world, so the two read as the
    # same material.
    crack = ridged(res, 4, 4, rng)
    crack = np.clip((crack - 0.950) / 0.050, 0.0, 1.0)
    mult = mult * (1.0 - 0.34 * crack)

    tilt = normalise(0.5 * fbm(res, 12, 3, rng) + 0.5 * fbm(res, 29, 2, rng), -1.0, 1.0)
    m3 = chroma(mult, tilt, 0.035, 0.006, -0.038)
    # ...and the stones are a different colour from the paste, on the stone
    # mask itself, which is a third field again.
    m3[:, :, 0] *= (1.0 + 0.026 * stone * stone_tone)
    m3[:, :, 2] *= (1.0 - 0.022 * stone * stone_tone)
    m3 = fit_mean(m3)

    # THE UNDULATION IS DELIBERATELY THE BIGGEST TERM. A cast face is not flat:
    # the mould flexes, the mix settles, and the surface waves by a few
    # millimetres over a few tens of centimetres. Shading that undulation is
    # variation that costs NOTHING in §3 terms — it moves no albedo at all — and
    # on a lit horizontal at noon it is worth as much as the colour is.
    height = (0.00090 * stone + 0.00018 * fines
              - 0.00120 * voids + 0.00620 * blotch)
    report(kind, m3, height, tile)
    save_srgb(m3, "prop_concrete_albedo.png")
    normal_map(height, res, tile, "prop_concrete_normal.png")


# =====================================================================
#  what the .tres files must say
# =====================================================================
def emit_calibration():
    """Print the albedo_color every shared prop material must carry, derived —
    never typed. albedo_color = palette_albedo / TEX_MEAN, in LINEAR space,
    re-encoded to sRGB because Godot linearises albedo_color.

    `mat_prop_metal.tres`'s albedo is not the raw §3 hex: it is the hex divided
    by the light gain palette_audit measured on a lit horizontal (see that
    file's header, and the committed metallic-0.0 decision it records). So the
    input here is each material's SHIPPED albedo_color, not the palette hex, and
    the only thing this changes is the texture compensation.
    """
    shipped = {
        "wood":     (0.62745, 0.47843, 0.29020),
        "metal":    (0.42350, 0.42780, 0.43740),
        "plastic":  (0.78824, 0.30980, 0.23922),
        "concrete": (0.60392, 0.59608, 0.55686),
    }
    print("---- albedo_color after texturing (paste into the .tres) ----")
    for k, v in shipped.items():
        lin = s2l(np.array(v)) / TEX_MEAN
        out = l2s(np.clip(lin, 0.0, 1.0))
        print("CALIB mat_prop_%-9s albedo_color = Color(%.5f, %.5f, %.5f, 1)"
              % (k, out[0], out[1], out[2]))
    g = 1.0 / TEX_MEAN
    print("CALIB PropRegistry TEXTURE_GAIN (linear) = %.5f  "
          "-- every tint and every painted colour multiplies by this" % g)
    for k in TILE_M:
        print("CALIB mat_prop_%-9s uv1_scale = Vector3(%.5f, %.5f, %.5f)"
              % (k, 1.0 / TILE_M[k], 1.0 / TILE_M[k], 1.0 / TILE_M[k]))


build_wood()
build_metal()
build_plastic()
build_concrete()
emit_calibration()
print("PROP_TEXTURES_DONE")
