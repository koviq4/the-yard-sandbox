"""The powered wheel the Wheel tool spawns. Re-runnable:

    tools/bin/blend.sh tools/blender/tool_wheel.py
    tools/bin/import.sh

A 0.60 m chunky utility wheel: a lugged rubber tyre on a six-spoke steel rim,
with an axle boss standing proud of each face so you can see which way it is
pointing when it is bolted to a chassis.

THREE THINGS ABOUT THIS MODEL ARE LOAD-BEARING, not styling.

1. **IT ROLLS ABOUT BLENDER +X**, the same convention `props_vehicle.py` set for
   `prop_wheel_hub_metal`, and `Ccyl(r, w, "x")` emits the 90 deg rotation that
   points Godot's +Y CylinderShape3D along it. props_vehicle's header says why in
   as many words: "a wheel that collides about the wrong axis does not roll, it
   skids". The Wheel tool aligns this local X with the surface normal you
   clicked, so the wheel's axle IS the normal and nothing has to guess.

2. **THE COLLIDER IS THE OUTER ENVELOPE EXACTLY.** The tread lugs top out at
   r = 0.300 and the collision cylinder is r = 0.300, so the wheel rides on the
   radius it visibly has. The carcass stops at 0.284 and the lugs are the last
   16 mm — get that backwards (collide on the carcass, draw the lugs proud) and
   the wheel visibly sinks into the plaza by 16 mm at every contact, which is the
   exact look of a wheel that jitters even when it does not.

3. **THE TREAD AND THE SPOKES EXIST SO YOU CAN SEE IT TURNING.** A smooth torus
   rolling on flat concrete is indistinguishable from a torus sliding on flat
   concrete, and "does it actually roll" is the first thing a critic looks at.
   Fourteen lugs and six spokes give the eye something to track at any speed.

MASS. 35 kg-ish, and every gram of it measured: the tyre is real rubber at
1100 kg/m^3 over its real carcass volume, the rim and hub are steel at 2400. The
parts only ever TOUCH — every lug's inner face is tangent to the carcass, every
spoke's outer corners land exactly on the rim's inner radius — so the summed
volume is honest and nothing is double-counted (props_lib.py's rule 3).
"""
import sys, os, math

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import props_lib as P
import tool_lib as T

root = C.root_arg()
C.wipe()

# ------------------------------------------------------------------ dims ----
R_OUT = 0.300          ## tread crown == the collision radius
R_CARCASS = 0.284      ## rubber carcass outer
R_BEAD = 0.238         ## rubber inner / rim outer
R_RIM_IN = 0.215       ## steel rim band inner
R_HUB = 0.075
WIDTH = 0.160          ## tyre + hub width == the collision height
RIM_W = 0.100          ## the rim band is narrower than the tyre, as a rim is
LUGS = 14
LUG_T = R_OUT - R_CARCASS          ## 16 mm proud
LUG_TAN = 0.075                    ## along the circumference
SPOKES = 6
SPOKE_TAN = 0.048
SPOKE_AX = 0.050
BOSS_R = 0.048
BOSS_T = 0.022


def build():
    tyre = [P.ring(R_CARCASS, R_BEAD, WIDTH, (0.0, 0.0, 0.0), 32, "carcass", axis="x")]

    # Tread lugs. TAPERED, with 34% draft on the outer face, for two reasons:
    # it is what a moulded tread block looks like, and it keeps the block's
    # outermost CORNERS within a millimetre of the crown radius, so the
    # collision cylinder at R_OUT really is the envelope. A square block would
    # put its corners 2.3 mm proud of the radius it collides on.
    # Their inner face is a plane TANGENT to the carcass cylinder, so the two
    # solids touch along a line instead of intersecting - sinking them the
    # 2.4 mm it would take to close the corner gap would double-count a sliver
    # of rubber in the mass, and that gap is 2 mm on a 600 mm wheel.
    lug_profile = [(-LUG_T * 0.5, -LUG_TAN * 0.5),
                   (LUG_T * 0.5, -LUG_TAN * 0.34),
                   (LUG_T * 0.5, LUG_TAN * 0.34),
                   (-LUG_T * 0.5, LUG_TAN * 0.5)]
    tyre += T.radial(
        lambda i, a: P.prism(lug_profile, WIDTH, name="lug_%d" % i, axis="x"),
        LUGS, R_CARCASS + LUG_T * 0.5, axis="x", phase=math.tau / (LUGS * 2.0))

    steel = [P.ring(R_BEAD, R_RIM_IN, RIM_W, (0.0, 0.0, 0.0), 32, "rim", axis="x")]

    # Spokes. The outer end stops at sqrt(R_RIM_IN^2 - (SPOKE_TAN/2)^2) so the
    # block's two outer CORNERS land exactly on the rim's inner radius and
    # nothing overlaps; the inner end is tangent to the hub the same way.
    r_o = math.sqrt(R_RIM_IN ** 2 - (SPOKE_TAN * 0.5) ** 2)
    span = r_o - R_HUB
    steel += T.radial(
        lambda i, a: P.box((SPOKE_AX, span, SPOKE_TAN), name="spoke_%d" % i),
        SPOKES, R_HUB + span * 0.5, axis="x")

    steel.append(P.cyl(R_HUB, WIDTH, (0.0, 0.0, 0.0), 24, "hub", "x"))
    # Axle bosses, flush against the hub's end faces: the wheel reads as having
    # an axle even before anything is bolted through it.
    for s in (-1, 1):
        steel.append(P.cyl(BOSS_R, BOSS_T,
                           (s * (WIDTH * 0.5 + BOSS_T * 0.5), 0.0, 0.0),
                           16, "boss_%d" % (s > 0), "x"))

    T.emit_entity(
        "tool_wheel",
        [T.group(tyre, "rubber", "rubber", density=T.DENSITY["rubber"],
                 roughness=0.88),
         T.group(steel, "metal", "metal", density=T.DENSITY["metal"],
                 roughness=0.45)],
        P.Ccyl(R_OUT, WIDTH, "x"),
        "Wheel",
        kind="rubber",
        notes="%.0f mm lugged tyre on a %d-spoke steel rim, rolls about local X"
              % (R_OUT * 2000.0, SPOKES),
        root=root,
        radius=R_OUT,
        width=WIDTH,
        axle_axis="x",
    )


build()
T.summary("TOOL_WHEEL")
