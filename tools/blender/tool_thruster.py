"""The thruster the Thruster tool spawns. Re-runnable:

    tools/bin/blend.sh tools/blender/tool_thruster.py
    tools/bin/import.sh

A stubby industrial jet pod, 0.34 m nose to mouth and 0.13 m across: a bolted
square mounting foot, a ribbed cylindrical body, a waisted ember-hot throat and
a flared bell nozzle, with three stiffening fins braced against the foot.

THREE THINGS ABOUT THIS MODEL ARE LOAD-BEARING, not styling.

1. **IT FIRES ALONG BLENDER +X.** The Thruster tool aligns local +X with the
   surface normal of the face you clicked, so the foot at -X sits flat against
   the prop and the exhaust leaves along +X - which means the reaction force
   pushes the prop along -X, into itself and away from the plume. Newton's
   third law is the whole toy; author the axis backwards and the prop chases
   its own flame.

2. **`nozzle_local` IS THE MOUTH PLANE CENTRE**, the +X end of the bell, in
   Godot local space measured from the bounding-box centre. The flame effect
   and the smoke puffs (ART_DIRECTION §3) are drawn from that point; the model
   is built pre-centred on its own bbox centre (XS below) so the sidecar value
   is a plain Blender->Godot axis swap with no origin arithmetic to get wrong.

3. **THE THROAT IS EMBER BEFORE IT EVER FIRES.** The collar between body and
   bell is §3's `#f25c3d` flame-cool hex, a size down from both neighbours so
   it reads as a waist. Colour only, NO emission - §4 tunes glow so only the
   beam, tool zaps and actual thruster flames bloom; a permanently glowing
   mesh would fight that rig.

MASS. ~7 kg of steel, every gram measured over touching-not-intersecting
parts: the ribs and the throat share the body's 24-gon so their contact is
face-on-face and exact; each fin's inner face is a plane TANGENT to the body
cylinder at a vertex line (fins sit at 90/210/330 deg and 24 verts put a
vertex every 15 deg, so 90 is a vertex); the bell and throat meet the body on
end faces only. Nothing overlaps, so the summed volume is honest.
"""
import sys, os, math

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import props_lib as P
import tool_lib as T

root = C.root_arg()
C.wipe()

# ------------------------------------------------------------------ dims ----
# Raw coords run base 0 -> mouth LENGTH along +X; XS pre-centres the bbox on
# the origin so `centre_origin` shifts nothing and the meta points below are a
# pure axis swap (Godot (x,y,z) = Blender (x,z,-y)).
LENGTH = 0.34
XS = -LENGTH * 0.5

FOOT_T = 0.02          ## mounting plate thickness
FOOT_W = 0.13          ## square, == the brief's 0.13 m across
BOLT_R = 0.009         ## 6-vert cylinder = a hex bolt head
BOLT_T = 0.008
BOLT_D = 0.05          ## bolts at (+-0.05, +-0.05): radial 0.0707, clear of
                       ## the 0.052 body and inside the 0.065 foot edge
R_BODY = 0.052
BODY_L = 0.20          ## body spans x 0.02 .. 0.22
FIN_LEN = 0.12         ## fins span x 0.02 .. 0.14 - braced against the foot
FIN_SPAN = 0.013       ## radial: 0.052 -> 0.065, exactly the foot half-width,
                       ## so the fins never widen the bbox past the foot
FIN_T = 0.008
RIB_R = 0.058          ## ribs sit aft of the fins, x 0.158 .. 0.199
RIB_W = 0.014
RIB_X = (0.165, 0.192)
R_THROAT = 0.046       ## the ember waist: a step down from the 0.052 body
THROAT_W = 0.02        ## x 0.22 .. 0.24
R_MOUTH = 0.064        ## bell flares 0.046 -> 0.064 over x 0.24 .. 0.34
BELL_L = 0.10
R_MOUTH_IN = 0.050     ## the visible opening; also the sidecar nozzle_radius
CUT_DEEP = 0.032       ## bore radius at the recess floor, x = 0.27
RADIUS = 0.065         ## overall radial extent (foot half-width == fin tip)


def at(x):
    return x + XS


def build():
    metal = [P.box((FOOT_T, FOOT_W, FOOT_W), (at(FOOT_T * 0.5), 0.0, 0.0), "foot")]

    # Four hex bolt heads proud of the foot's +X face, on the diagonals so
    # they stay 45 deg clear of the fins (which sit at 90/210/330).
    for sy in (-1, 1):
        for sz in (-1, 1):
            metal.append(P.cyl(BOLT_R, BOLT_T,
                               (at(FOOT_T + BOLT_T * 0.5), sy * BOLT_D, sz * BOLT_D),
                               6, "bolt", "x"))

    metal.append(P.cyl(R_BODY, BODY_L, (at(FOOT_T + BODY_L * 0.5), 0.0, 0.0),
                       24, "body", "x"))

    # Fins. Inner face is a plane tangent to the body cylinder at a vertex
    # line (see header), so the two solids touch without intersecting; sinking
    # them flush would double-count a sliver of steel in the mass.
    fins = T.radial(
        lambda i, a: P.box((FIN_LEN, FIN_SPAN, FIN_T), name="fin_%d" % i),
        3, R_BODY + FIN_SPAN * 0.5, axis="x", phase=math.tau * 0.25)
    for f in fins:
        f.location.x = at(FOOT_T + FIN_LEN * 0.5)
    metal += fins

    # Ribs. r_in == the body radius, and ring() bores with the SAME 24-gon
    # phase the body cylinder uses, so the contact is coincident face-on-face:
    # exact tangency, zero shared volume.
    for x in RIB_X:
        metal.append(P.ring(RIB_R, R_BODY, RIB_W, (at(x), 0.0, 0.0), 24, "rib", "x"))

    # Bell: a frustum flared to the mouth, with the mouth bored out by a real
    # boolean so the nozzle is visibly hollow and the removed steel really
    # leaves the mass. The cutter is sized so the bore is exactly R_MOUTH_IN
    # at the mouth plane: it spans x 0.27 -> 0.36 (0.02 past the mouth for a
    # clean cut) and its far radius is extrapolated along that line.
    bell = P.cone(R_THROAT, R_MOUTH, BELL_L, name="bell")
    T.rotated(bell, (0.0, 90.0, 0.0), (at(FOOT_T + BODY_L + THROAT_W + BELL_L * 0.5), 0.0, 0.0))
    cut_x0, cut_x1, mouth_x = 0.27, 0.36, LENGTH
    r_far = CUT_DEEP + (R_MOUTH_IN - CUT_DEEP) * (cut_x1 - cut_x0) / (mouth_x - cut_x0)
    cutter = P.cone(CUT_DEEP, r_far, cut_x1 - cut_x0, name="bell_cut")
    T.rotated(cutter, (0.0, 90.0, 0.0), (at((cut_x0 + cut_x1) * 0.5), 0.0, 0.0))
    P.boolean(bell, cutter, "DIFFERENCE")
    metal.append(bell)

    # The ember throat: solid, its end faces flush against the body's end cap
    # and the bell's base disc - face contact only.
    ember = [P.cyl(R_THROAT, THROAT_W,
                   (at(FOOT_T + BODY_L + THROAT_W * 0.5), 0.0, 0.0),
                   24, "throat", "x")]

    # Mouth plane centre, pre-centred Blender coords -> Godot axis swap.
    nozzle_b = (at(LENGTH), 0.0, 0.0)
    # + 0.0 folds IEEE -0.0 back to 0.0 so the sidecar doesn't print "-0.0"
    nozzle_g = [round(v, 5) + 0.0 for v in (nozzle_b[0], nozzle_b[2], -nozzle_b[1])]
    print("thruster nozzle_local (godot) =", nozzle_g)

    T.emit_entity(
        "tool_thruster",
        [T.group(metal, "metal", "metal", density=T.DENSITY["metal"],
                 roughness=0.45, metallic=1.0),
         T.group(ember, "ember", "ember", density=T.DENSITY["metal"],
                 roughness=0.5)],
        # The box is the exact envelope: LENGTH along x, foot width across.
        # A cylinder at RADIUS would clip the foot's corners (radial 0.092).
        P.Cbox((LENGTH, FOOT_W, FOOT_W)),
        "Thruster",
        kind="metal",
        notes="bolted foot at -X, ember throat, hollow bell fires along +X",
        root=root,
        nozzle_local=nozzle_g,
        length=LENGTH,
        radius=RADIUS,
        nozzle_radius=R_MOUTH_IN,
    )


build()
T.summary("TOOL_THRUSTER")
