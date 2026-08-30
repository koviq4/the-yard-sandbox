"""The hoverball the Hoverball tool spawns. Re-runnable:

    tools/bin/blend.sh tools/blender/tool_hoverball.py
    tools/bin/import.sh

A 0.40 m gimballed anti-gravity ball on a bolted foot: a moulded plastic sphere
inside two perpendicular steel gimbal rings, on a short stem and a square
mounting plate with four bolt heads.

THREE THINGS ABOUT THIS MODEL ARE LOAD-BEARING, not styling.

1. **THE FOOT IS AT BLENDER -X.** Every entity in this game is placed with its
   local +X along the surface normal of the face you clicked
   (`scripts/tools/place_tool.gd`), and the origin standing off by half the
   entity's own X extent is what seats it flush. So the plate goes at -X and the
   ball hangs off +X, exactly as the thruster's plate does — click the top of a
   crate and the ball sits on top of it, click the side and it sticks out
   sideways, and either way it lifts the crate straight up, because a hoverball
   pushes along WORLD up and not along its own axis. That is the difference
   between it and the thruster, and it is what makes it useful: you can bolt one
   anywhere you can reach.

2. **THE GIMBAL RINGS ARE WHY IT READS AS A HOVER DEVICE AND NOT A BALL.** Two
   steel rings at ninety degrees around a smooth sphere is the universal visual
   shorthand for "this thing holds an attitude", it gives the silhouette
   something to catch the sun on (ART_DIRECTION §5's "metal ... must read
   heavy"), and it is where most of the mass is, which is honest: a 3 mm plastic
   shell weighs 0.6 kg and could not hold anything up.

3. **`ball_local` IS THE CENTRE OF THE SPHERE**, in Godot local space measured
   from the bounding-box centre. `wing_fx`-style effects and the height column
   `hover_fx.gd` draws both hang off that point rather than off the body origin,
   which sits between the ball and the plate.

MASS. ~5 kg. The shell is a real SHELL (measured surface area x 3 mm x plastic
density); the rings, stem, plate and bolts are solids at their measured volume x
steel density. Nothing overlaps: the rings' inner radius is exactly the sphere's
radius so they touch it along a line, the stem's end faces meet the plate and
the sphere's silhouette, and the bolts stand proud of the plate's -X face.
"""
import sys, os, math

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import props_lib as P
import tool_lib as T

root = C.root_arg()
C.wipe()

# ------------------------------------------------------------------ dims ----
R_BALL = 0.155
PLATE_T = 0.018
PLATE_W = 0.115
BOLT_R = 0.009
BOLT_T = 0.007
BOLT_D = 0.040
STEM_R = 0.030
STEM_L = 0.055
RING_OUT = 0.185
RING_W = 0.026          ## the ring's own thickness along its axis
SHELL_MM = 0.003

LENGTH = PLATE_T + STEM_L + 2.0 * R_BALL      ## 0.383 m nose to tail
XS = -LENGTH * 0.5                            ## pre-centre on the bbox


def at(x):
    return x + XS


def build():
    ball_x = at(PLATE_T + STEM_L + R_BALL)

    shell = [P.uvsphere(R_BALL, (ball_x, 0.0, 0.0), "ball", seg=24, rings=12)]

    metal = [P.box((PLATE_T, PLATE_W, PLATE_W), (at(PLATE_T * 0.5), 0.0, 0.0),
                   "foot")]
    for sy in (-1, 1):
        for sz in (-1, 1):
            metal.append(P.cyl(BOLT_R, BOLT_T,
                               (at(-BOLT_T * 0.5), sy * BOLT_D, sz * BOLT_D),
                               6, "bolt", "x"))
    metal.append(P.cyl(STEM_R, STEM_L,
                       (at(PLATE_T + STEM_L * 0.5), 0.0, 0.0), 16, "stem", "x"))

    # Two gimbal rings at ninety degrees. `r_in` is EXACTLY the ball radius, so
    # `P.ring` (a real boolean difference) leaves a collar that touches the
    # sphere along a line and shares no volume with it — the summed mass stays
    # honest. Their axes are Blender Y and Z, i.e. both perpendicular to the
    # mounting axis, so the pair reads as a gimbal from every side.
    for axis, name in (("y", "gimbal_a"), ("z", "gimbal_b")):
        metal.append(P.ring(RING_OUT, R_BALL, RING_W,
                            (ball_x, 0.0, 0.0), 28, name, axis))

    # Godot (x, y, z) = Blender (x, z, -y).
    ball_g = [round(ball_x, 5) + 0.0, 0.0, 0.0]

    T.emit_entity(
        "tool_hoverball",
        [T.group(shell, "plastic_b", "plastic_b",
                 shell=(SHELL_MM, T.DENSITY["plastic"]), roughness=0.30),
         T.group(metal, "metal", "metal", density=T.DENSITY["metal"],
                 roughness=0.45, metallic=1.0)],
        # Sphere for the ball, box for the plate and stem. Two shapes rather
        # than one envelope box: a 0.383 m cube around a 0.31 m ball is a
        # collider you can see is wrong the first time something rests on it.
        [P.Csph(RING_OUT, (ball_x, 0.0, 0.0)),
         P.Cbox((PLATE_T + STEM_L, PLATE_W, PLATE_W),
                (at((PLATE_T + STEM_L) * 0.5), 0.0, 0.0))],
        "Hoverball",
        kind="plastic",
        notes="bolted foot at -X, gimballed ball at +X; lifts along WORLD up",
        root=root,
        ball_local=ball_g,
        radius=RING_OUT,
        length=LENGTH,
    )


build()
T.summary("TOOL_HOVERBALL")
