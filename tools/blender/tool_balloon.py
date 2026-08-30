"""The balloon the Balloon tool spawns. Re-runnable:

    tools/bin/blend.sh tools/blender/tool_balloon.py
    tools/bin/import.sh

A glossy pear-shaped envelope 0.62 m across: spherical through the crown and
belly, tapering below the equator to a 15 mm neck with a cord tie collar at
the -X tip. The string the tool draws hangs from that tip down to the prop.

THREE THINGS ABOUT THIS MODEL ARE LOAD-BEARING, not styling.

1. **THE NECK POINTS ALONG BLENDER -X.** The Balloon tool aligns local +X
   with the surface normal of the face you clicked, so the tie point at -X
   faces the prop and the envelope bulges away from it along +X - the string
   runs tip-to-prop with no offset arithmetic in the tool. `neck_local` in
   the sidecar is that tip, in Godot local space from the bbox centre; the
   model is built pre-centred (XS below) so the value is a plain axis swap.

2. **THE ENVELOPE IS A SHELL, NOT A SOLID.** A 0.62 m ball of solid latex
   would weigh ~200 kg and the balloon would be the heaviest object in the
   yard. `shell=(0.0006, latex)` masses the real measured surface area at a
   0.6 mm skin: ~0.7 kg, which is what a metre-scale latex envelope
   actually weighs. (The design brief guessed 1-3 kg; 0.6 mm of latex over
   the 1.17 m2 this envelope measures is 0.67 kg, and measured wins.)

3. **THE ENVELOPE IS ITS OWN MATERIAL GROUP, NAMED `balloon`.** The tool
   recolours spawned instances between §3's three balloon hexes at runtime,
   so the recolourable surface must be one findable slot ("ent_balloon")
   with nothing else in it - the cord collar stays its own group and keeps
   its string colour whatever the envelope turns.

GEOMETRY. One UV sphere, deformed per-vertex: below the equator the profile
blends (smoothstep) from the sphere radius down to R_NECK, and the bottom
half is stretched 1.30x along the axis so the taper reads as a teardrop, not
a squashed ball. The blend floor T0 leaves the last few vertex rings at
exactly R_NECK - a genuine cylindrical neck - and the collar's 24-gon bore
(apothem 0.0155 * cos 7.5 = 0.01541 > 0.015) clears the 32-gon neck ring
everywhere, so collar and envelope never intersect; the script VERIFIES that
clearance vertex-by-vertex rather than trusting the arithmetic. Roughness
0.18: §3 says glossy.
"""
import sys, os, math

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import props_lib as P
import tool_lib as T
import mathutils

root = C.root_arg()
C.wipe()

# ------------------------------------------------------------------ dims ----
R_ENV = 0.31           ## envelope max radius == the brief's 0.62 m across
STRETCH = 1.30         ## bottom-half axial stretch; tip lands at -0.403
T0 = 0.05              ## t below this -> radius exactly R_NECK (t = axial
                       ## parameter, 0 at the neck pole, 1 at the crown)
T1 = 0.40              ## taper begins here, just below the equator (t = 0.5)
R_NECK = 0.015
COLLAR_RO = 0.024
COLLAR_RI = 0.0155     ## 0.5 mm clearance over the neck - see header
COLLAR_W = 0.024
COLLAR_X = -0.386      ## centre, in pre-shift axis coords; span -0.398..-0.374
                       ## sits fully inside the cylindrical neck section
TIP = -R_ENV * STRETCH                ## -0.403, the tie point
XS = -(R_ENV + TIP) * 0.5            ## +0.0465 pre-centres bbox x on origin


def g(p):
    """Blender (x, y, z) -> Godot (x, z, -y); +0.0 folds -0.0 to 0.0."""
    return [round(v, 5) + 0.0 for v in (p[0], p[2], -p[1])]


def build():
    # Sphere built Z-up (poles on Z); the per-vertex map below bakes both the
    # pear deformation AND the proper rotation Z->X ((x,y,z) -> (z,y,-x),
    # det +1, so no normal flip), plus the XS centring shift.
    env = P.uvsphere(R_ENV, (0.0, 0.0, 0.0), "envelope", seg=32, rings=24)
    z_t1 = (2.0 * T1 - 1.0) * R_ENV
    p_t1 = math.sqrt(R_ENV ** 2 - z_t1 ** 2)   ## sphere radius where the
                                               ## taper starts: continuity
    me = env.data
    for v in me.vertices:
        x0, y0, z0 = v.co
        t = (z0 / R_ENV + 1.0) * 0.5
        if t >= T1:
            s = 1.0
        else:
            r_sph = math.sqrt(max(R_ENV ** 2 - z0 ** 2, 0.0))
            u = max(0.0, (t - T0) / (T1 - T0))
            u3 = u * u * (3.0 - 2.0 * u)       ## smoothstep: C1 at both ends
            target = R_NECK + (p_t1 - R_NECK) * u3
            s = target / r_sph if r_sph > 1e-9 else 1.0
        zp = z0 if z0 >= 0.0 else z0 * STRETCH
        v.co = mathutils.Vector((zp + XS, y0 * s, -x0 * s))
    me.update()

    # Verify the collar really clears the envelope: every envelope vertex in
    # the collar's axial span must lie inside its bore (hard rule: parts
    # touch or clear, never intersect - and a shell has no volume to
    # double-count, but a visible crossing is still a visible crossing).
    x_lo, x_hi = COLLAR_X + XS - COLLAR_W * 0.5, COLLAR_X + XS + COLLAR_W * 0.5
    bore = COLLAR_RI * math.cos(math.pi / 24.0)   ## 24-gon inner apothem
    for v in me.vertices:
        if x_lo <= v.co.x <= x_hi:
            r = math.hypot(v.co.y, v.co.z)
            assert r <= bore + 1e-6, "collar intersects neck: r=%.5f" % r

    collar = P.ring(COLLAR_RO, COLLAR_RI, COLLAR_W,
                    (COLLAR_X + XS, 0.0, 0.0), 24, "collar", axis="x")

    neck_g = g((TIP + XS, 0.0, 0.0))
    print("balloon neck_local (godot) =", neck_g)

    T.emit_entity(
        "tool_balloon",
        [T.group([env], "balloon", "balloon_r",
                 shell=(0.0006, T.DENSITY["latex"]), roughness=0.18),
         T.group([collar], "cord", "cord", density=T.DENSITY["cord"],
                 roughness=0.8)],
        # A sphere on the spherical part of the envelope: centre where the
        # source sphere's centre landed (x = XS), radius R_ENV. The tapering
        # neck pokes below it, which is right - the balloon bounces on its
        # belly and the string owns the neck.
        P.Csph(R_ENV, off=(XS, 0.0, 0.0)),
        "Balloon",
        kind="rubber",
        notes="pear envelope, tie collar at -X tip; tool recolours ent_balloon",
        root=root,
        neck_local=neck_g,
        radius=R_ENV,
    )


build()
T.summary("TOOL_BALLOON")
