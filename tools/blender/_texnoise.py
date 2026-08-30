"""Pure-numpy texture primitives shared by every generator in tools/blender/.

EXTRACTED VERBATIM from terrain_textures.py, which is where all of this was
written and proved (see its header for the reasoning behind each one). Nothing
here was changed in the move: `terrain_textures.py` re-imports these names and
still produces byte-identical PNGs, verified by sha256 on every output the first
time this file existed. It exists because `prop_textures.py` needs the same
seamless value noise, the same sRGB<->linear pair, the same "hold a varied field
inside a palette colour" composer and the same "MUL can only darken" multiplier
builder, and copying a hundred and fifty lines of noise code is how two surfaces
that are supposed to belong to one world drift apart.

Nothing in this module touches bpy, so it can be unit-checked outside Blender.
The bpy-side writers (save_rgb / save_raw / write_normal_import) stay in the
generators that own a Blender session.
"""
import numpy as np


def hex_srgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])


def s2l(c):
    c = np.asarray(c, dtype=np.float64)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def l2s(c):
    c = np.asarray(c, dtype=np.float64)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.maximum(c, 0.0) ** (1 / 2.4) - 0.055)


# =====================================================================
#  tileable noise
# =====================================================================
def _lattice(rng, period):
    return rng.random((period, period)).astype(np.float64)


def value_noise(res, period, rng):
    """Value noise on a period x period lattice sampled at res x res, wrapping
    exactly at the tile edge, so the result is seamless for ANY integer period.
    Quintic fade (6t^5-15t^4+10t^3), i.e. C2 - no lattice creasing."""
    lat = _lattice(rng, period)
    t = np.arange(res, dtype=np.float64) * (float(period) / float(res))
    i0 = np.floor(t).astype(np.int64) % period
    i1 = (i0 + 1) % period
    f = t - np.floor(t)
    f = f * f * f * (f * (f * 6 - 15) + 10)
    a = lat[np.ix_(i0, i0)]
    b = lat[np.ix_(i0, i1)]
    c = lat[np.ix_(i1, i0)]
    d = lat[np.ix_(i1, i1)]
    fx = f[None, :]
    fy = f[:, None]
    return (a * (1 - fx) * (1 - fy) + b * fx * (1 - fy)
            + c * (1 - fx) * fy + d * fx * fy)


def value_noise_rect(res, px, py, rng):
    """Value noise on a RECTANGULAR px-by-py lattice. Same wrapping and the same
    quintic fade as value_noise, so it is still seamless, but the cells are not
    square - which is the whole point: px << py stretches every feature along x
    and turns blobs into streaks. Grass lies in a direction; without this the
    fine layer reads as sand."""
    lat = rng.random((py, px)).astype(np.float64)
    def axis(n, period):
        s = np.arange(res, dtype=np.float64) * (float(period) / float(res))
        i0 = np.floor(s).astype(np.int64) % period
        f = s - np.floor(s)
        return i0, (i0 + 1) % period, f * f * f * (f * (f * 6 - 15) + 10)
    ix0, ix1, fx = axis(res, px)
    iy0, iy1, fy = axis(res, py)
    a = lat[np.ix_(iy0, ix0)]
    b = lat[np.ix_(iy0, ix1)]
    c = lat[np.ix_(iy1, ix0)]
    d = lat[np.ix_(iy1, ix1)]
    FX = fx[None, :]
    FY = fy[:, None]
    return (a * (1 - FX) * (1 - FY) + b * FX * (1 - FY)
            + c * (1 - FX) * FY + d * FX * FY) * 2.0 - 1.0


def streaks(res, along, across, rng, octaves=2):
    """Blades: fine noise stretched one way, mixed with the same stretched the
    other way by a slow mask, so the lie of the grass turns across the field
    instead of ruling the whole map in one direction."""
    a = np.zeros((res, res))
    b = np.zeros((res, res))
    amp, tot = 1.0, 0.0
    p, q = along, across
    for _ in range(octaves):
        a += amp * value_noise_rect(res, p, q, rng)
        b += amp * value_noise_rect(res, q, p, rng)
        tot += amp
        amp *= 0.55
        p *= 2
        q *= 2
    mask = normalise(fbm(res, 5, 2, rng), 0.0, 1.0)
    mask = mask * mask * (3.0 - 2.0 * mask)
    return ((a * (1.0 - mask) + b * mask) / tot)


def fbm(res, period, octaves, rng, gain=0.5, signed=True):
    out = np.zeros((res, res), dtype=np.float64)
    amp = 1.0
    tot = 0.0
    p = period
    for _ in range(octaves):
        n = value_noise(res, p, rng)
        out += amp * (n * 2.0 - 1.0 if signed else n)
        tot += amp
        amp *= gain
        p *= 2
    return out / tot


def ridged(res, period, octaves, rng):
    """1 - |fBm|: sharp crests on smooth ground. Used for worn tracks and for
    grass clump edges, both of which have a crease, not a bump."""
    return 1.0 - np.abs(fbm(res, period, octaves, rng))


def normalise(a, lo=-1.0, hi=1.0):
    mn, mx = a.min(), a.max()
    if mx - mn < 1e-9:
        return np.zeros_like(a)
    return lo + (a - mn) * (hi - lo) / (mx - mn)


def gradient_normal(height, res, world_m, strength):
    """Tangent-space-free: return the world normal of a height field laid on the
    XZ plane, in metres. Used to bake the sun term, not to write a normal map."""
    px_m = world_m / res
    dzdx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) / (2 * px_m)
    dzdy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) / (2 * px_m)
    nx = -dzdx * strength
    nz = -dzdy * strength
    ny = np.ones_like(nx)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    return nx / ln, ny / ln, nz / ln


# =====================================================================
#  writing
# =====================================================================
def compose_macro(base_albedo, gain, layers, total_cap_rendered):
    """Build a macro albedo field out of `layers`, each a (delta_field, cap) pair
    whose cap is given in RENDERED 0-255 units, then hold the sum inside
    `total_cap_rendered` AND put the field's mean exactly on `base_albedo`.

    Clamping and re-centring alternate: the clamp only ever moves a texel toward
    the target, so the pair converges - two passes is already inside a hundredth
    of a byte, and six is free."""
    total = np.zeros(layers[0][0].shape)
    for delta, cap in layers:
        lim = (np.asarray(cap) / gain / 255.0)[None, None, :]
        total = total + np.clip(delta, -lim, lim)
    tot = (np.asarray(total_cap_rendered) / gain / 255.0)[None, None, :]
    total = np.clip(total, -tot, tot)
    col = base_albedo[None, None, :] + total
    for _ in range(6):
        col = np.clip(col, base_albedo - tot[0, 0], base_albedo + tot[0, 0])
        col = col + (base_albedo - col.reshape(-1, 3).mean(axis=0))
    return np.clip(col, base_albedo - tot[0, 0], base_albedo + tot[0, 0])


def log_multiplier(fields, amplitude, peak_pct=99.8):
    """Turn a stack of noise fields into a LINEAR multiplier whose spread is
    symmetric in RATIO rather than in value: exp(a*n). Grass 25% darker in the
    shade between clumps and 25% brighter on a sunlit crown is one multiplicative
    step either way, which is how light actually behaves - and it keeps the
    distribution from piling up against 1.0 the way normalising by the maximum
    does (measured: normalise-by-max put 90% of the texture inside 5% of white,
    which rendered as a flat surface with a few freak dark texels).

    Godot's MUL detail blend can only darken, so the field is divided by a high
    percentile - not the max, one freak texel must not set the scale for a whole
    texture - and clipped to 1."""
    n = sum(w * f for w, f in fields)
    n = (n - n.mean()) / max(n.std(), 1e-9)
    m = np.exp(amplitude * n)
    m = m / np.percentile(m, peak_pct)
    return np.clip(m, 0.02, 1.0)


