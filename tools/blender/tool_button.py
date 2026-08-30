"""The button the Button tool spawns. Re-runnable:

    tools/bin/blend.sh tools/blender/tool_button.py
    tools/bin/import.sh

A chunky industrial pushbutton HOUSING, 0.20 m square and 0.10 m tall: a
bolted square mounting flange, a cylindrical body, a zap-yellow bezel collar,
and a circular recess bored into the +X face for the cap.

THREE THINGS ABOUT THIS MODEL ARE LOAD-BEARING, not styling.

1. **THE MODEL IS THE HOUSING ONLY - GODOT OWNS THE CAP.** The cap moves, and
   a moving part belongs to the code that moves it (the way `axis_link.gd`
   draws its own hinge pin): if the cap were baked into this mesh the press
   animation would need a second mesh anyway and the two would drift. The
   sidecar hands the tool everything it needs to generate the cap in place:
   `cap_local` (centre of the recess floor), `cap_radius` (recess 0.055 minus
   3 mm running clearance), `cap_height` (== recess depth 0.03, so a fully
   pressed cap sits exactly flush with the housing rim), and `cap_travel`
   0.014. Unpressed, the cap floats `cap_travel` above the floor - proud of
   the rim by exactly the travel - and bottoms out on the floor when pressed;
   `face_local` = floor + travel + height is its outer face at rest.

2. **THE RECESS IS A REAL BOOLEAN**, not a painted circle: the bored steel
   leaves the measured volume, so the mass is honest, and the cap has a real
   pocket with real walls to slide in.

3. **THE FLANGE SITS AT -X.** The Button tool aligns local +X with the
   surface normal of the face you clicked: flange flat against the prop,
   pressable face toward the player. The bezel collar is §3's Multi-Tool zap
   yellow so the thing reads as a control you press, not a bolt head - it is
   the only non-steel surface on the housing, exactly where the eye needs it.

MASS. ~4.5 kg of steel, measured over touching parts: the bezel's 24-gon
bore shares the body cylinder's vertex count and phase, so their contact is
coincident face-on-face and exact; bolts and body sit ON the flange face.
"""
import sys, os, math

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import props_lib as P
import tool_lib as T

root = C.root_arg()
C.wipe()

# ------------------------------------------------------------------ dims ----
# Raw coords run flange 0 -> rim HEIGHT along +X; XS pre-centres the bbox so
# the sidecar points are a plain axis swap (Godot (x,y,z) = Blender (x,z,-y)).
HEIGHT = 0.10
XS = -HEIGHT * 0.5

FLANGE_T = 0.018
FLANGE_W = 0.20        ## == the brief's 0.20 m square
BOLT_R = 0.009         ## 6-vert cylinder = hex head
BOLT_T = 0.008
BOLT_D = 0.082         ## (+-0.082, +-0.082): radial 0.116, clear of the 0.072
                       ## body, and 0.082 + 0.009 = 0.091 inside the flange
R_BODY = 0.072
BODY_L = HEIGHT - FLANGE_T            ## body spans x 0.018 .. 0.10
R_RECESS = 0.055
RECESS_D = 0.03        ## floor at x = 0.07
BEZEL_RO = 0.084
BEZEL_W = 0.016        ## flush with the rim: x 0.084 .. 0.10
CAP_R = R_RECESS - 0.003              ## 3 mm running clearance all round
CAP_H = RECESS_D       ## pressed cap top == housing rim, exactly flush
CAP_TRAVEL = 0.014
FLOOR_X = HEIGHT - RECESS_D           ## 0.07 raw


def g(p):
    """Blender (x, y, z) -> Godot (x, z, -y); +0.0 folds -0.0 to 0.0."""
    return [round(v, 5) + 0.0 for v in (p[0], p[2], -p[1])]


def at(x):
    return x + XS


def build():
    metal = [P.box((FLANGE_T, FLANGE_W, FLANGE_W), (at(FLANGE_T * 0.5), 0.0, 0.0),
                   "flange")]
    for sy in (-1, 1):
        for sz in (-1, 1):
            metal.append(P.cyl(BOLT_R, BOLT_T,
                               (at(FLANGE_T + BOLT_T * 0.5), sy * BOLT_D, sz * BOLT_D),
                               6, "bolt", "x"))

    body = P.cyl(R_BODY, BODY_L, (at(FLANGE_T + BODY_L * 0.5), 0.0, 0.0),
                 24, "body", "x")
    # The recess: bore the +X face down to FLOOR_X. The cutter overshoots the
    # rim by 0.03 so the boolean opens the face cleanly.
    cutter = P.cyl(R_RECESS, RECESS_D + 0.03,
                   (at(HEIGHT - RECESS_D * 0.5 + 0.015), 0.0, 0.0),
                   24, "recess_cut", "x")
    P.boolean(body, cutter, "DIFFERENCE")
    metal.append(body)

    # Bezel collar, flush with the rim. r_in == the body radius with the same
    # 24-gon phase, so the contact is coincident face-on-face and exact.
    bezel = [P.ring(BEZEL_RO, R_BODY, BEZEL_W,
                    (at(HEIGHT - BEZEL_W * 0.5), 0.0, 0.0), 24, "bezel", "x")]

    cap_g = g((at(FLOOR_X), 0.0, 0.0))
    face_g = g((at(FLOOR_X + CAP_TRAVEL + CAP_H), 0.0, 0.0))
    print("button cap_local (godot) =", cap_g, " face_local =", face_g)

    T.emit_entity(
        "tool_button",
        [T.group(metal, "metal", "metal", density=T.DENSITY["metal"],
                 roughness=0.45, metallic=1.0),
         T.group(bezel, "zap", "zap", density=T.DENSITY["metal"],
                 roughness=0.5)],
        # The exact envelope: HEIGHT along x, flange width across. The open
        # recess stays inside the box - a press is the tool's raycast against
        # the generated cap, not a collision-shape concern.
        P.Cbox((HEIGHT, FLANGE_W, FLANGE_W)),
        "Button",
        kind="metal",
        notes="housing only: flange at -X, bored recess at +X; Godot makes the cap",
        root=root,
        cap_local=cap_g,
        cap_radius=CAP_R,
        cap_height=CAP_H,
        cap_travel=CAP_TRAVEL,
        face_local=face_g,
    )


build()
T.summary("TOOL_BUTTON")
