"""Spheres and ramps — the two families that exist to be played with rather than
built with. Re-runnable:

    tools/bin/blend.sh tools/blender/props_shapes.py
    tools/bin/import.sh

THE SPHERES ARE THE LIBRARY'S HONESTY EXHIBIT. Four of them are the same 0.5 m
ball in the four material kinds, so a player can roll a 31 kg wooden ball and a
155 kg steel one down the same ramp and feel the difference that
ART_DIRECTION.md hard rule 5 is asking for. Nothing else in the library isolates
material from shape that cleanly, which is why they are built at identical radii
on purpose rather than "for variety".

THE BIG RAMPS ARE HOLLOW SHELLS. A solid 3.2 x 1.2 x 0.6 m concrete wedge is
2.2 tonnes and no fun; the same wedge as a 50 mm shell is 232 kg and behaves
like a ramp you can drag into place. `props_lib.inset_profile()` does the
constant-thickness offset, and because `emit()` measures the real mesh the mass
follows the construction instead of the bounding box. The convex collider is
still an exact fit — the outside of a shell is the same convex solid.
"""
import sys, os, math

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import props_lib as P

root = C.root_arg()
C.wipe()


# ---------------------------------------------------------------- spheres ---
def ball(prop_id, disp, r, kind, tint=None, notes=""):
    seg, rings = (32, 16) if r < 0.34 else (40, 20)
    ob = P.uvsphere(r, name=prop_id, seg=seg, rings=rings)
    return P.emit(ob, prop_id, kind, P.Csph(r), disp, family="sphere", tint=tint,
                  notes=notes or "solid ball, %.0f mm diameter; the faceted mesh "
                                 "volume is a hair under a true sphere" % (r * 2000.0),
                  root=root)


# ------------------------------------------------------------------ ramps ---
def ramp(prop_id, disp, lx, ly, hz, kind, wall=0.0, notes=""):
    """Right-triangular wedge, `ly` wide, rising toward local +X — the same
    orientation the shipped `prop_ramp_concrete` uses, so ramps of every size
    point the same way and a row of them makes a staircase, not a zigzag.

    `wall > 0` builds it as a shell instead of a solid.
    """
    prof = [(-lx * 0.5, 0.0), (lx * 0.5, 0.0), (lx * 0.5, hz)]
    ob = P.prism(prof, ly, name=prop_id, axis="y")
    if wall > 0.0:
        bore = P.prism(P.inset_profile(prof, wall), ly - wall * 2.0, name="bore", axis="y")
        P.boolean(ob, bore, "DIFFERENCE")
    deg = math.degrees(math.atan2(hz, lx))
    return P.emit(ob, prop_id, kind, P.CONVEX, disp, family="ramp",
                  notes=notes or "%.1f deg slope, rises toward local +X%s"
                        % (deg, ", %.0f mm shell" % (wall * 1000.0) if wall > 0.0 else ""),
                  root=root)


BUILD = [
    # --- the four-material 0.5 m ball set --------------------------------
    lambda: ball("prop_sphere_wood", "Wooden Ball", 0.25, "wood",
                 notes="same 500 mm ball as prop_sphere_metal - 5x lighter, and "
                       "you can hear it"),
    lambda: ball("prop_sphere_plastic", "Plastic Ball", 0.25, "plastic", "yellow"),
    lambda: ball("prop_sphere_concrete", "Concrete Ball", 0.25, "concrete"),
    # --- sizes ------------------------------------------------------------
    lambda: ball("prop_sphere_metal_small", "Small Steel Ball", 0.12, "metal"),
    lambda: ball("prop_sphere_metal_large", "Large Steel Ball", 0.40, "metal"),
    lambda: ball("prop_sphere_plastic_large", "Large Plastic Ball", 0.45, "plastic", "blue"),
    # --- ramps and wedges -------------------------------------------------
    lambda: ramp("prop_ramp_concrete_small", "Small Concrete Wedge", 1.0, 0.8, 0.25, "concrete"),
    lambda: ramp("prop_ramp_concrete_steep", "Steep Concrete Wedge", 1.0, 1.0, 0.8, "concrete"),
    lambda: ramp("prop_ramp_wood", "Wooden Ramp", 2.0, 1.0, 0.4, "wood"),
    lambda: ramp("prop_ramp_wood_long", "Long Wooden Ramp", 3.2, 1.2, 0.6, "wood", 0.05,
                 notes="10.6 deg launch ramp - hollow 50 mm shell, so it is "
                       "draggable instead of a 1.1 tonne block"),
    lambda: ramp("prop_ramp_metal", "Steel Ramp", 1.8, 1.2, 0.5, "metal", 0.02,
                 notes="15.5 deg plate ramp - hollow 20 mm shell"),
    lambda: ramp("prop_wedge_wood_small", "Wooden Chock", 0.6, 0.5, 0.25, "wood",
                 notes="22.6 deg chock - the one you jam under a wheel"),
    lambda: ramp("prop_wedge_metal_small", "Steel Chock", 0.5, 0.4, 0.3, "metal"),
]

for fn in BUILD:
    fn()

P.summary("PROPS_SHAPES")
