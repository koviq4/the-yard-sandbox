"""The charge the Dynamite tool spawns. Re-runnable:

    tools/bin/blend.sh tools/blender/tool_dynamite.py
    tools/bin/import.sh

A bundle of seven red sticks - one centre, six around it - strapped with two
fat rubber bands, crimped at both ends, with a pale cord fuse standing out of
the centre stick at +X. 0.21 m of stick, 0.14 m across the bands.

THREE THINGS ABOUT THIS MODEL ARE LOAD-BEARING, not styling.

1. **THE FUSE POINTS ALONG BLENDER +X.** The Dynamite tool aligns local +X
   with the surface normal of the face you clicked, so the bundle stands on
   its base with the fuse toward the player - and `fuse_local` in the sidecar
   is the fuse TIP, where the spark effect burns down from. The model is
   built pre-centred on its own bbox centre (XS below) so the value is a
   plain Blender->Godot axis swap.

2. **IT MUST READ AS A CHARGE, NOT A BUNDLE OF PIPES.** Three cues carry
   that: the bands are 5 mm proud and §3-rubber dark against the red; every
   stick end steps down to a narrow crimp, the way a wrapped charge is
   twisted off (a pipe's end is flat); and the fuse is a 4.5 mm pale cord
   against 43 mm sticks - unmistakably string, not plumbing.

3. **SEVEN STICKS PACK EXACTLY.** Hex packing: outer centres on a ring of
   radius 2 * R_STICK, so every outer stick is tangent to the centre stick
   (centre distance 0.043 = 2r) AND to both neighbours (chord at 60 deg =
   2 * 0.043 * sin 30 = 0.043 = 2r). Line contact everywhere, zero shared
   volume, honest summed mass. The bands cannot use that trick - their axis
   is the bundle's, not a stick's, so polygon phase can't align - so their
   bore takes a 1 mm clearance instead: inner apothem 0.0655 * cos 7.5 =
   0.06494, just clear of the sticks' 0.0645 outer reach. Clear or touch,
   never intersect.

MASS. Real dynamite (nitroglycerine in kieselguhr, waxed wrap) runs about
1400-1600 kg/m^3; the closest honest figure in the density table is rubber's
1100, which puts the bundle at ~2.3 kg - right where a seven-stick charge
belongs, and a thrown stick still feels like a thing, not a balloon. The
sticks only LOOK plastic_r; §3's red is a paint colour, not a density.
"""
import sys, os, math

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import props_lib as P
import tool_lib as T

root = C.root_arg()
C.wipe()

# ------------------------------------------------------------------ dims ----
# Raw coords run stick base 0 -> fuse tip 0.27 along +X; XS pre-centres the
# bbox so sidecar points are a plain axis swap (Godot (x,y,z) = Blender
# (x,z,-y)).
R_STICK = 0.0215
RING_R = 2.0 * R_STICK                ## hex-packing tangency, see header
STICK_L = 0.194        ## body x 0.008 .. 0.202; crimps make up the 0.21
CRIMP_R = 0.016
CRIMP_L = 0.008
BUNDLE_L = STICK_L + 2.0 * CRIMP_L    ## 0.21, the sidecar `length`
R_OUTER = RING_R + R_STICK            ## 0.0645, the sticks' radial reach
BAND_RI = R_OUTER + 0.001             ## 1 mm polygon clearance, see header
BAND_RO = BAND_RI + 0.005             ## 5 mm proud: obvious straps
BAND_W = 0.022
BAND_X = (0.055, 0.155)               ## clear of both crimp steps
FUSE_R = 0.0045
FUSE_L = 0.06          ## x 0.21 .. 0.27, butted on the centre stick's crimp
XS = -(BUNDLE_L + FUSE_L) * 0.5       ## -0.135


def g(p):
    """Blender (x, y, z) -> Godot (x, z, -y); +0.0 folds -0.0 to 0.0."""
    return [round(v, 5) + 0.0 for v in (p[0], p[2], -p[1])]


def at(x):
    return x + XS


def build():
    sticks = []
    centres = [(0.0, 0.0)] + [(math.cos(a) * RING_R, math.sin(a) * RING_R)
                              for a in (math.tau * i / 6.0 for i in range(6))]
    for cy, cz in centres:
        sticks.append(P.cyl(R_STICK, STICK_L, (at(CRIMP_L + STICK_L * 0.5), cy, cz),
                            16, "stick", "x"))
        # Crimped ends, butted flush on the stick's end faces - the step from
        # 21.5 mm body to 16 mm crimp is the "twisted-off wrap" read.
        for xe in (CRIMP_L * 0.5, BUNDLE_L - CRIMP_L * 0.5):
            sticks.append(P.cyl(CRIMP_R, CRIMP_L, (at(xe), cy, cz),
                                12, "crimp", "x"))

    bands = [P.ring(BAND_RO, BAND_RI, BAND_W, (at(x), 0.0, 0.0), 24, "band", "x")
             for x in BAND_X]

    # The fuse stands out of the centre stick's +X crimp, butted on its face.
    fuse = [P.cyl(FUSE_R, FUSE_L, (at(BUNDLE_L + FUSE_L * 0.5), 0.0, 0.0),
                  10, "fuse", "x")]

    fuse_g = g((at(BUNDLE_L + FUSE_L), 0.0, 0.0))
    print("dynamite fuse_local (godot) =", fuse_g)

    T.emit_entity(
        "tool_dynamite",
        [T.group(sticks, "plastic_r", "plastic_r", density=T.DENSITY["rubber"],
                 roughness=0.55),
         T.group(bands, "rubber", "rubber", density=T.DENSITY["rubber"],
                 roughness=0.85),
         T.group(fuse, "cord", "cord", density=T.DENSITY["cord"],
                 roughness=0.8)],
        # A cylinder on the bundle only: radius to the band crowns, length of
        # the sticks, centred on the bundle (not the bbox - the fuse skews
        # that, and a 4.5 mm cord is decoration, not a contact surface).
        P.Ccyl(BAND_RO, BUNDLE_L, "x", off=(at(BUNDLE_L * 0.5), 0.0, 0.0)),
        "Dynamite",
        kind="plastic",
        notes="7-stick hex bundle, two strapping bands, fuse tip at +X",
        root=root,
        fuse_local=fuse_g,
        radius=round(BAND_RO, 5),
        length=round(BUNDLE_L, 5),
    )


build()
T.summary("TOOL_DYNAMITE")
