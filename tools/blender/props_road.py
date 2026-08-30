"""Road furniture — kerbs, slabs, barriers, cones, bollards. Re-runnable:

    tools/bin/blend.sh tools/blender/props_road.py
    tools/bin/import.sh

This family is what turns a plaza into a place: a player laying kerbs and cones
is doing level design with physics props, which is exactly the sandbox loop
ART_DIRECTION.md §1 describes. It is also where the heavy end of the mass range
lives — a 2.4 x 1.8 m road slab is 1.1 tonnes and behaves like it, which is the
counterweight to the 3 kg plank at the other end.

Every kerb and barrier is one extruded cross-section (`props_lib.prism`), and
every one of those cross-sections is deliberately CONVEX, so `create_convex_shape`
is an exact fit rather than a hull that bridges a notch. The Jersey-style barrier
is a straight taper for that reason: the real double-slope profile has a
re-entrant kink at the knuckle that a convex hull would fill by 77 mm, and a
collider that is 77 mm fatter than the model is a collider you can see.
"""
import sys, os, math

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import props_lib as P

root = C.root_arg()
C.wipe()


# ------------------------------------------------------------------- kerb ---
def kerb(prop_id, disp, length, width=0.15, height=0.30, chamfer=0.05):
    """Standard kerb: rectangular section with the traffic-side top corner
    chamfered off. Extruded along +X so a row of them lays end to end."""
    hy = width * 0.5
    prof = [(-hy, 0.0), (hy, 0.0), (hy, height - chamfer),
            (hy - chamfer * 0.6, height), (-hy, height)]
    ob = P.prism(prof, length, name=prop_id, axis="x")
    return P.emit(ob, prop_id, "concrete", P.CONVEX, disp, family="road",
                  notes="%.0f x %.0f mm kerb section, chamfered nose" %
                        (width * 1000.0, height * 1000.0), root=root)


def kerb_ramp():
    """Dropped kerb: the transition piece, 300 mm down to 100 mm across its
    length. Extruded across the width instead of along it, because the taper
    runs the long way."""
    prof = [(-0.5, 0.0), (0.5, 0.0), (0.5, 0.10), (-0.5, 0.30)]
    ob = P.prism(prof, 0.15, name="prop_kerb_ramp_concrete", axis="y")
    return P.emit(ob, "prop_kerb_ramp_concrete", "concrete", P.CONVEX,
                  "Dropped Kerb", family="road",
                  notes="1 m transition, 300 -> 100 mm", root=root)


# ------------------------------------------------------------------- slab ---
def slab(prop_id, disp, lx, ly, t):
    ob = P.box((lx, ly, t), name=prop_id)
    return P.emit(ob, prop_id, "concrete", P.Cbox((lx, ly, t)), disp,
                  family="road", notes="precast road slab, %.0f mm" % (t * 1000.0),
                  root=root)


def corner_slab():
    """L-shaped corner piece, built as two non-overlapping halves of the same
    140 mm slab and collided as those same two boxes — so the inside of the L is
    genuinely empty, which is the entire reason to have a corner piece."""
    t = 0.14
    a = P.box((2.4, 1.2, t), (0.0, -0.6, 0.0), "leg_a")
    b = P.box((1.2, 1.2, t), (-0.6, 0.6, 0.0), "leg_b")
    ob = P.join([a, b], "prop_road_corner_concrete")
    cols = [P.Cbox((2.4, 1.2, t), (0.0, -0.6, 0.0)),
            P.Cbox((1.2, 1.2, t), (-0.6, 0.6, 0.0))]
    return P.emit(ob, "prop_road_corner_concrete", "concrete", cols,
                  "Road Corner Slab", family="road",
                  notes="L piece, 2 box colliders - the notch stays empty", root=root)


# ---------------------------------------------------------------- barrier ---
def barrier_concrete():
    prof = [(-0.25, 0.0), (0.25, 0.0), (0.25, 0.09),
            (0.11, 0.80), (-0.11, 0.80), (-0.25, 0.09)]
    ob = P.prism(prof, 1.6, name="prop_barrier_concrete", axis="x")
    return P.emit(ob, "prop_barrier_concrete", "concrete", P.CONVEX,
                  "Concrete Barrier", family="road",
                  notes="1.6 m tapered barrier section; straight taper keeps the "
                        "convex collider exact", root=root)


def barrier_plastic():
    """Water-ballast barrier: the same silhouette as the concrete one, hollow,
    and 40x lighter. Standing them next to each other is the clearest single
    demonstration of hard rule 5 in the library."""
    outer = [(-0.22, 0.0), (0.22, 0.0), (0.22, 0.08),
             (0.10, 0.75), (-0.10, 0.75), (-0.22, 0.08)]
    inner = [(-0.20, 0.02), (0.20, 0.02), (0.20, 0.09),
             (0.085, 0.73), (-0.085, 0.73), (-0.20, 0.09)]
    ob = P.prism(outer, 1.6, name="prop_barrier_plastic", axis="x")
    bore = P.prism(inner, 1.56, name="bore", axis="x")
    P.boolean(ob, bore, "DIFFERENCE")
    return P.emit(ob, "prop_barrier_plastic", "plastic", P.CONVEX,
                  "Water Barrier", family="road", tint="yellow",
                  notes="hollow moulded shell, 20 mm wall - empty, so it shoves",
                  root=root)


# ------------------------------------------------------------------- cone ---
def cone(prop_id, disp, base, base_t, r0, h, tint):
    """Traffic cone as three stacked frustums rather than one smooth taper: the
    step between them reads as the reflective band at any distance, and it costs
    nothing. A painted band is not an option — Godot's shared prop material is a
    whole-mesh override (§9), so a prop gets exactly one colour."""
    v = 16
    z = base_t
    parts = [P.box((base, base, base_t), (0.0, 0.0, base_t * 0.5), "base")]
    seg = [(r0, r0 * 0.74, h * 0.29),
           (r0 * 0.88, r0 * 0.84, h * 0.13),
           (r0 * 0.70, r0 * 0.22, h * 0.58)]
    for r1, r2, d in seg:
        parts.append(P.cone(r1, r2, d, (0.0, 0.0, z + d * 0.5), v, "seg"))
        z += d
    ob = P.join(parts, prop_id)
    return P.emit(ob, prop_id, "plastic", P.CONVEX, disp, family="road",
                  tint=tint, notes="moulded cone on a weighted square base", root=root)


# ---------------------------------------------------------------- bollard ---
def bollard(prop_id, disp, r, h, wall, kind, tint=None, plate=True, solid=False):
    parts = []
    z0 = 0.0
    plate_w = r * 2.7
    if plate:
        parts.append(P.box((plate_w, plate_w, 0.02), (0.0, 0.0, 0.01), "plate"))
        z0 = 0.02
    band_h = 0.10
    lower = h - z0 - band_h - 0.16 - 0.02
    if solid:
        parts.append(P.cyl(r, lower, (0.0, 0.0, z0 + lower * 0.5), 20, "lower", "z"))
    else:
        parts.append(P.tube(r, wall, lower, (0.0, 0.0, z0 + lower * 0.5), 20, "lower", "z"))
    zb = z0 + lower
    parts.append(P.ring(r + 0.012, r, band_h, (0.0, 0.0, zb + band_h * 0.5), 20, "band"))
    if solid:
        parts.append(P.cyl(r, 0.16, (0.0, 0.0, zb + band_h + 0.08), 20, "upper", "z"))
    else:
        parts.append(P.tube(r, wall, 0.16, (0.0, 0.0, zb + band_h + 0.08), 20, "upper", "z"))
    parts.append(P.cyl(r, 0.02, (0.0, 0.0, h - 0.01), 20, "cap"))
    ob = P.join(parts, prop_id)
    cr = plate_w * 0.5 if plate else r + 0.012
    return P.emit(ob, prop_id, kind, P.Ccyl(cr, h, "z", (0.0, 0.0, h * 0.5)),
                  disp, family="road", tint=tint,
                  notes="tube post, raised band, capped top%s" %
                        (", bolted base plate" if plate else ""), root=root)


BUILD = [
    lambda: kerb("prop_kerb_concrete", "Kerb Stone", 1.0),
    lambda: kerb("prop_kerb_concrete_long", "Long Kerb Stone", 2.0),
    kerb_ramp,
    lambda: slab("prop_road_slab_concrete", "Road Slab", 2.4, 1.8, 0.14),
    lambda: slab("prop_road_slab_concrete_small", "Small Road Slab", 1.2, 1.2, 0.12),
    corner_slab,
    barrier_concrete,
    barrier_plastic,
    lambda: cone("prop_cone_traffic", "Traffic Cone", 0.36, 0.045, 0.145, 0.60, "red"),
    lambda: cone("prop_cone_traffic_small", "Small Traffic Cone", 0.26, 0.035, 0.105, 0.42, "yellow"),
    lambda: bollard("prop_bollard_metal", "Steel Bollard", 0.09, 1.00, 0.008, "metal"),
    lambda: bollard("prop_bollard_plastic", "Delineator Post", 0.06, 0.90, 0.006,
                    "plastic", "yellow", plate=False, solid=True),
]

for fn in BUILD:
    fn()

P.summary("PROPS_ROAD")
