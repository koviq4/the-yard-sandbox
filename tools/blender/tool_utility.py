"""THE THREE UTILITY-TOOL ENTITIES — floodlight, emitter, camera. Re-runnable:

    tools/bin/blend.sh tools/blender/tool_utility.py
    tools/bin/import.sh

The utility wave adds six tools and only three of them put an OBJECT in the
world; the other three (Trail, Ignite, Physical Properties) are devices drawn in
GDScript out of `ToolConstraint.build_tube()` because they have no housing to
model — a trail is a ribbon, a fire is a flame, and a property override is a tag.

ALL THREE OF THESE OBEY THE ONE ORIENTATION RULE `place_tool.gd` STATES:
**local +X is the surface normal of the face you clicked.** So each one is built
running along Blender +X with its bolted mounting foot at -X, exactly as
`tool_thruster.py` is, and:

  * the FLOODLIGHT throws its cone out along +X, so clicking the underside of a
    gantry points it at the floor and clicking the back of a cart points it
    where the cart is going;
  * the EMITTER's nozzle mouth is the +X end, so its plume leaves the face;
  * the CAMERA looks along +X, so the picture-in-picture shows what is in front
    of the face you stuck it on.

Each one carries the point its owning script needs as a sidecar key in GODOT
local space (`light_at`, `nozzle_local`, `eye_local`). The models are built
pre-centred on their own bbox centre in X (the `XS` shift below) and symmetric
in Y and Z, so those keys are a plain Blender->Godot axis swap — (x, y, z) ->
(x, z, -y) — with no origin arithmetic to get wrong. `tool_thruster.py` states
the same rule; it is the one thing about these files that is easy to get subtly
wrong and impossible to see afterwards.

MASS IS MEASURED, never typed: every part below either touches its neighbours
face-on-face or is disjoint from them, so the summed watertight volume is the
real volume and `tool_lib.emit_entity()` multiplies it by a real density.

THE LIT SURFACES ARE THEIR OWN MATERIAL GROUPS — the floodlight's `lens` and
the camera's `tally` — because hard rule 6 wants the state visible and
`SandboxEntity.paint_surface()` finds a surface by its baked material name. A
lens that is one surface with the housing cannot be switched on.
"""
import sys, os, math

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import props_lib as P
import tool_lib as T

root = C.root_arg()
C.wipe()
P.clear_scene()


def g_point(x, y, z, xs):
    """A Blender point on this file's pre-centred models, as a Godot triple.
    `+ 0.0` folds IEEE -0.0 back to 0.0 so the sidecar never prints '-0.0'."""
    b = (x + xs, y, z)
    return [round(v, 5) + 0.0 for v in (b[0], b[2], -b[1])]


def bolts(x0, thick, spread, out, r=0.008):
    """Four hex bolt heads proud of a mounting foot's +X face, on the diagonals."""
    for sy in (-1, 1):
        for sz in (-1, 1):
            out.append(P.cyl(r, thick, (x0 + thick * 0.5, sy * spread, sz * spread),
                             6, "bolt", "x"))


# ================================================================ floodlight ==
def make_lamp():
    """A bolted floodlight head: mounting foot, stub yoke post, finned cast
    housing, a lens disc and a bezel collar. 0.220 m deep, 0.194 x 0.174 across.

    THE FINS ARE FOUR AND THEY ARE SYMMETRIC, which is not styling: the bbox has
    to be centred in Y and Z or `light_at` below stops being a plain axis swap.
    Each fin's inner face is exactly the housing face it stands on, so the two
    solids touch without sharing volume."""
    LENGTH = 0.220
    XS = -LENGTH * 0.5

    FOOT_T, FOOT_W = 0.020, 0.140
    POST_R, POST_L = 0.024, 0.050
    H_LEN, H_Y, H_Z = 0.130, 0.170, 0.150      # housing full extents
    FIN_T = 0.012
    LENS_R, LENS_T = 0.062, 0.018
    BEZEL_R = 0.074                             # < H_Z*0.5 = 0.075, so the
                                                # bezel never widens the bbox

    def at(x):
        return x + XS

    x_foot1 = FOOT_T                            # 0.020
    x_post1 = x_foot1 + POST_L                  # 0.070
    x_house1 = x_post1 + H_LEN                  # 0.200
    metal = [P.box((FOOT_T, FOOT_W, FOOT_W), (at(FOOT_T * 0.5), 0.0, 0.0), "foot")]
    bolts(at(x_foot1), 0.008, 0.050, metal)
    metal.append(P.cyl(POST_R, POST_L, (at(x_foot1 + POST_L * 0.5), 0.0, 0.0),
                       12, "post", "x"))
    metal.append(P.box((H_LEN, H_Y, H_Z),
                       (at(x_post1 + H_LEN * 0.5), 0.0, 0.0), "housing"))

    # Cooling fins, one per housing face, inner face coincident with it.
    fin_x = at(x_post1 + H_LEN * 0.5)
    for s in (-1, 1):
        metal.append(P.box((0.090, FIN_T, 0.050),
                           (fin_x, s * (H_Y * 0.5 + FIN_T * 0.5), 0.0), "fin_y"))
        metal.append(P.box((0.090, 0.050, FIN_T),
                           (fin_x, 0.0, s * (H_Z * 0.5 + FIN_T * 0.5)), "fin_z"))

    # The bezel hugs the lens: r_in IS the lens radius, so face contact, no
    # shared volume (props_lib.ring's own contract).
    metal.append(P.ring(BEZEL_R, LENS_R, 0.020,
                        (at(x_house1 + 0.010), 0.0, 0.0), 24, "bezel", "x"))

    lens = [P.cyl(LENS_R, LENS_T, (at(x_house1 + LENS_T * 0.5), 0.0, 0.0),
                  24, "lens", "x")]

    # The pooled SpotLight3D hangs at the lens plane, pointing along +X. Set
    # BEHIND the glass by 5 mm so the cone opens outside the fitting rather
    # than clipping its own bezel.
    light_at = g_point(x_house1 + LENS_T - 0.005, 0.0, 0.0, XS)
    print("lamp light_at (godot) =", light_at)

    T.emit_entity(
        "tool_lamp",
        [T.group(metal, "metal", "metal", density=T.DENSITY["metal"],
                 roughness=0.45, metallic=1.0),
         # Diffuser glass. `cord` (#d8d4c8) is the same off-white the work
         # lamp's bulb is baked at, and for the same reason: hard rule 4 forbids
         # a white albedo, and the LIT state is carried by the emission
         # `lamp_link.gd` switches on, not by the paint.
         T.group(lens, "lens", "cord", density=T.DENSITY["plastic"],
                 roughness=0.15)],
        P.Cbox((LENGTH, 0.194, 0.174)),
        "Floodlight",
        kind="metal",
        notes="bolted foot at -X, throws its cone along +X; the light comes from "
              "LightPool, which caps the whole game (ART_DIRECTION §4)",
        root=root,
        light_at=light_at,
        lens_local=g_point(x_house1 + LENS_T, 0.0, 0.0, XS),
        lens_radius=LENS_R,
        length=LENGTH,
        surfaces=["metal", "lens"],
        lit_surface="lens",
    )


# =================================================================== emitter ==
def make_emitter():
    """A bolted gas bottle with a valve collar and a flared nozzle. 0.248 m
    deep, 0.110 across. The two hazard bands are §3's `#d9b83a` so an emitter
    is identifiable in a still from across the plaza."""
    LENGTH = 0.248
    XS = -LENGTH * 0.5

    FOOT_T, FOOT_W = 0.018, 0.110
    BOT_R, BOT_L = 0.048, 0.160
    BAND_R = 0.054                              # == FOOT_W*0.5 - 0.001
    COLLAR_R, COLLAR_L = 0.034, 0.020
    NOZ_R0, NOZ_R1, NOZ_L = 0.030, 0.019, 0.050

    def at(x):
        return x + XS

    x_foot1 = FOOT_T
    x_bot1 = x_foot1 + BOT_L                    # 0.178
    x_col1 = x_bot1 + COLLAR_L                  # 0.198
    x_noz1 = x_col1 + NOZ_L                     # 0.248

    metal = [P.box((FOOT_T, FOOT_W, FOOT_W), (at(FOOT_T * 0.5), 0.0, 0.0), "foot")]
    bolts(at(x_foot1), 0.007, 0.040, metal)
    metal.append(P.cyl(BOT_R, BOT_L, (at(x_foot1 + BOT_L * 0.5), 0.0, 0.0),
                       20, "bottle", "x"))
    metal.append(P.cyl(COLLAR_R, COLLAR_L, (at(x_bot1 + COLLAR_L * 0.5), 0.0, 0.0),
                       16, "collar", "x"))
    nozzle = P.cone(NOZ_R0, NOZ_R1, NOZ_L, name="nozzle", verts=16)
    T.rotated(nozzle, (0.0, 90.0, 0.0), (at(x_col1 + NOZ_L * 0.5), 0.0, 0.0))
    metal.append(nozzle)

    # r_in IS the bottle radius and ring() bores with the same 20-gon phase, so
    # the contact is coincident face-on-face and the summed volume is honest.
    hazard = [P.ring(BAND_R, BOT_R, 0.012, (at(0.055), 0.0, 0.0), 20, "band_a", "x"),
              P.ring(BAND_R, BOT_R, 0.012, (at(0.150), 0.0, 0.0), 20, "band_b", "x")]

    nozzle_local = g_point(x_noz1, 0.0, 0.0, XS)
    print("emitter nozzle_local (godot) =", nozzle_local)

    T.emit_entity(
        "tool_emitter",
        [T.group(metal, "metal", "metal", density=T.DENSITY["metal"],
                 roughness=0.45, metallic=1.0),
         T.group(hazard, "hazard", "plastic_y", density=T.DENSITY["plastic"],
                 roughness=0.3)],
        P.Cbox((LENGTH, FOOT_W, FOOT_W)),
        "Emitter",
        kind="metal",
        notes="bolted foot at -X, plume leaves the nozzle along +X; particles are "
              "pooled and die with the emitter (ART_DIRECTION §9)",
        root=root,
        nozzle_local=nozzle_local,
        nozzle_radius=NOZ_R1,
        length=LENGTH,
        surfaces=["metal", "hazard"],
    )


# ==================================================================== camera ==
def make_camera():
    """A boxy fixed camera on a bolted foot: body, barrel, sun shade, a dark
    glass lens and a red tally lamp on top.

    THE TALLY IS ITS OWN GROUP because hard rule 6 applies to a camera as much
    as to a frozen prop: a camera somebody is watching through has to look
    different from one nobody is. `camera_link.gd` lights that surface.

    The gland boss under the body exists so the bbox is symmetric in Z and
    `eye_local` stays a plain axis swap; it is also where a real one's cable
    would come out."""
    LENGTH = 0.233
    XS = -LENGTH * 0.5

    FOOT_T, FOOT_W = 0.018, 0.100
    POST_R, POST_L = 0.020, 0.032
    B_LEN, B_Y, B_Z = 0.130, 0.120, 0.100
    BOSS = (0.020, 0.020, 0.012)
    BAR_R, BAR_L = 0.038, 0.045
    SHADE_R, SHADE_L = 0.046, 0.030
    LENS_R, LENS_T = 0.030, 0.008

    def at(x):
        return x + XS

    x_foot1 = FOOT_T                            # 0.018
    x_post1 = x_foot1 + POST_L                  # 0.050
    x_body1 = x_post1 + B_LEN                   # 0.180
    x_bar1 = x_body1 + BAR_L                    # 0.225
    x_lens1 = x_bar1 + LENS_T                   # 0.233

    metal = [P.box((FOOT_T, FOOT_W, FOOT_W), (at(FOOT_T * 0.5), 0.0, 0.0), "foot")]
    bolts(at(x_foot1), 0.007, 0.036, metal)
    metal.append(P.cyl(POST_R, POST_L, (at(x_foot1 + POST_L * 0.5), 0.0, 0.0),
                       12, "post", "x"))
    metal.append(P.box((B_LEN, B_Y, B_Z), (at(x_post1 + B_LEN * 0.5), 0.0, 0.0),
                       "body"))
    metal.append(P.cyl(BAR_R, BAR_L, (at(x_body1 + BAR_L * 0.5), 0.0, 0.0),
                       16, "barrel", "x"))
    metal.append(P.ring(SHADE_R, BAR_R, SHADE_L, (at(x_bar1 - SHADE_L * 0.5), 0.0, 0.0),
                        16, "shade", "x"))
    metal.append(P.box(BOSS, (at(0.168), 0.0, -(B_Z * 0.5 + BOSS[2] * 0.5)), "gland"))

    tally = [P.box(BOSS, (at(0.168), 0.0, B_Z * 0.5 + BOSS[2] * 0.5), "tally")]
    lens = [P.cyl(LENS_R, LENS_T, (at(x_bar1 + LENS_T * 0.5), 0.0, 0.0),
                  16, "glass", "x")]

    eye_local = g_point(x_lens1 + 0.004, 0.0, 0.0, XS)
    print("camera eye_local (godot) =", eye_local)

    T.emit_entity(
        "tool_camera",
        [T.group(metal, "metal", "metal", density=T.DENSITY["metal"],
                 roughness=0.45, metallic=1.0),
         # §3's dev registration hex is the darkest value the bible offers short
         # of hard rule 4's #1f2126 floor, which is what a lens wants to be.
         T.group(lens, "glass", "rubber", density=T.DENSITY["plastic"],
                 roughness=0.12),
         T.group(tally, "tally", "plastic_r", density=T.DENSITY["plastic"],
                 roughness=0.3)],
        P.Cbox((LENGTH, B_Y, B_Z + BOSS[2] * 2.0)),
        "Camera",
        kind="metal",
        notes="bolted foot at -X, looks along +X; the tally lamp lights while "
              "somebody is watching through it (hard rule 6)",
        root=root,
        eye_local=eye_local,
        lens_local=g_point(x_lens1, 0.0, 0.0, XS),
        length=LENGTH,
        surfaces=["metal", "glass", "tally"],
        lit_surface="tally",
    )


make_lamp()
make_emitter()
make_camera()
T.summary("TOOL_UTILITY")
