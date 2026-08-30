"""THE YARD BUGGY — the vehicle you sit in and drive.

    tools/bin/blend.sh tools/blender/vehicle_buggy.py
    tools/bin/import.sh

Re-runnable; regenerates `assets/entities/ent_buggy.glb` and its sidecar from
scratch. Original work: a works-yard runabout, drawn from the shape every
zero-turn site machine has — a low box-section frame, a flat pan you put your
feet on, a moulded seat between the rear wheels and two upright drive levers in
front of it. Nothing here is traced from or named after anybody else's vehicle,
and it has no engine bay, no bonnet and no bodywork, because §1 asks for chunky
utilitarian and this is a machine, not a car.

=========================================================================
 WHY IT LOOKS LIKE THIS, AND WHY THAT IS ALSO WHY IT DRIVES LIKE THIS
=========================================================================
It has no steered axle. All four wheels are `tool_wheel` entities on
`WheelLink` hinges — the same powered wheel the Wheel tool bolts on — and it
turns by driving its two sides at different speeds, which is what the two
levers in front of the seat are for. That is not a shortcut; it is the ONE
steering geometry this project's physics already measures and defends, and
`contraption_cart.gd`'s header has the friction-circle arithmetic that decides
whether a four-wheel machine with grippy tyres can scrub round at all:

    it pivots only while   F * track  >  sqrt((mu*N)^2 - F^2) * wheelbase

So the TRACK IS DELIBERATELY WIDER THAN THE WHEELBASE — 1.532 m against
1.300 m, a ratio of 1.18 — and every dimension below was chosen against that
inequality before it was chosen for looks. At the 200 N*m the Wheel tool
defaults to and the ~350 kg this comes out at, that reads 1022 N*m of yaw
against 718 N*m of lateral grip: a margin of 1.42, where the cart's first
attempt at a square footprint had 0.92 and could not turn at all.

GROUND CLEARANCE IS 0.30 m — one and a half times the plaza's 0.2 m lip — and
it is the reason the frame rails sit with their underside level with the wheel
CENTRES rather than tucked between them. A works machine that beaches itself
on a kerb is a works machine nobody drives twice.

=========================================================================
 MASS IS MEASURED, NOT TYPED
=========================================================================
Every group is a real solid whose volume Blender measures, at the project's own
densities (`_common.DENSITY`). The frame members are HOLLOW box sections cut
with a real boolean, exactly as `props_lib.tube()` cuts a pipe, so the rails
weigh what 10 mm box section weighs and not what a solid billet would. A solid
100 x 220 rail 2.3 m long would be 122 kg on its own; the real section is 33.

=========================================================================
 WHAT THE SIDECAR PUBLISHES THAT NOTHING ELSE COULD KNOW
=========================================================================
  * `axles`   the four wheel-centre points, in Godot axes relative to the
              body's own origin, already standing off the rail face by the
              wheel's half-width plus `PlaceTool.CLEARANCE`. `Vehicle.spawn()`
              bolts a `tool_wheel` at each of them, so the wheels sit where the
              MESH says they go and a change here needs no edit in GDScript.
  * `axle_normals`  which way is OUTBOARD at each of those points, i.e. the
              wheel's local +X (the entity convention every tool obeys).
  * `ride_height`   how far the origin sits above the ground when it is
              standing on its wheels. The export convention puts the origin at
              the MESH bounding-box centre and the wheels hang below the mesh,
              so `half_height` alone would bury it.
  * `seat_at` / `face_dir` / `dismount`  the same three fields the chair
              publishes, read by the same seating code.
"""
import sys, os, json

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import props_lib as P
import tool_lib as T
import bpy

root = C.root_arg()
C.wipe()
P.clear_scene()

# =========================================================== the drawing ====
# Blender is Z up and -Y is the FRONT of the machine (the same convention the
# chair uses: Blender -Y -> Godot +Z, which is the direction a wheel driven
# forward pushes this body).
WHEEL_R = 0.30          # tool_wheel's rolling radius, from its own sidecar
WHEEL_HALF_X = 0.102    # ...and half its X extent (0.204), the mount standoff
CLEARANCE = 0.004       # PlaceTool.CLEARANCE, so the tyre never grazes the rail

RAIL_W, RAIL_H = 0.10, 0.22
RAIL_LEN = 2.30
FACE_X = 0.66           # the rail's OUTBOARD face; the wheels bolt to it
RAIL_X = FACE_X - RAIL_W * 0.5
RAIL_Z0 = WHEEL_R       # underside level with the wheel centres -> 0.30 m clear
RAIL_Z = RAIL_Z0 + RAIL_H * 0.5

AXLE_Y_F = -0.65        # front axle
AXLE_Y_R = 0.65         # rear axle          -> 1.300 m wheelbase
AXLE_X = FACE_X + WHEEL_HALF_X + CLEARANCE   # 0.766 -> 1.532 m track

PAN_TOP = RAIL_Z0 + RAIL_H          # 0.52, the top of the frame
PAN_T = 0.010
FLOOR_Z = PAN_TOP + PAN_T * 0.5

SEAT_Y = 0.36
PED = (0.40, 0.40, 0.20)
CUSH = (0.54, 0.50, 0.12)
BACK = (0.54, 0.10, 0.44)
PED_Z = PAN_TOP + PAN_T + PED[2] * 0.5
CUSH_Z = PAN_TOP + PAN_T + PED[2] + CUSH[2] * 0.5
SEAT_TOP = CUSH_Z + CUSH[2] * 0.5                   # where a backside goes
BACK_Y = SEAT_Y + CUSH[1] * 0.5 - BACK[1] * 0.5 + BACK[1]
BACK_Z = SEAT_TOP + BACK[2] * 0.5

DECK = (1.12, 0.58, 0.30)
DECK_Y = -0.84
DECK_Z = PAN_TOP + DECK[2] * 0.5
LID = (1.00, 0.48, 0.03)

BUMP = (1.36, 0.10, 0.16)
BUMP_Z = RAIL_Z0 + 0.04 + BUMP[2] * 0.5

LEVER_R, LEVER_H = 0.022, 0.42
LEVER_X = 0.20
LEVER_Y = -0.12
LEVER_Z = PAN_TOP + PAN_T + LEVER_H * 0.5

# The mesh's own bounding box, tracked here rather than read back, because the
# sidecar fields below are points ON that box and a point derived from a
# different box than the one the exporter centres on is silently wrong. It is
# ASSERTED against the exporter's own answer at the bottom of this file.
BB_X = max(BUMP[0], 2.0 * FACE_X) * 0.5
BB_Y_LO = -(RAIL_LEN * 0.5 + BUMP[1])
BB_Y_HI = RAIL_LEN * 0.5 + BUMP[1]
BB_Z_LO = RAIL_Z0
BB_Z_HI = BACK_Z + BACK[2] * 0.5
CENTRE = (0.0, (BB_Y_LO + BB_Y_HI) * 0.5, (BB_Z_LO + BB_Z_HI) * 0.5)


def g(p):
    """Blender (x, y, z) -> Godot (x, z, -y), relative to the mesh origin."""
    return [round(p[0] - CENTRE[0], 5),
            round(p[2] - CENTRE[2], 5),
            round(-(p[1] - CENTRE[1]), 5)]


def hollow(size, wall, loc, name):
    """A real box SECTION: a cuboid with a rectangular bore cut clean through
    its long axis (Y), so `mesh_volume()` measures the steel and not the air.
    The same trick `props_lib.tube()` uses for a pipe, squared off."""
    outer = P.box(size, loc, name)
    bore = P.box((size[0] - wall * 2.0, size[1] + 0.02, size[2] - wall * 2.0),
                 loc, name + "_bore")
    P.boolean(outer, bore, "DIFFERENCE")
    return outer


def hollow_x(size, wall, loc, name):
    """...and one bored along X, for the crossmembers and the bumpers."""
    outer = P.box(size, loc, name)
    bore = P.box((size[0] + 0.02, size[1] - wall * 2.0, size[2] - wall * 2.0),
                 loc, name + "_bore")
    P.boolean(outer, bore, "DIFFERENCE")
    return outer


# ============================================================= the frame ====
frame = []
for sx in (-1, 1):
    frame.append(hollow((RAIL_W, RAIL_LEN, RAIL_H), 0.010,
                        (sx * RAIL_X, 0.0, RAIL_Z), "rail"))
# Two crossmembers between the rails, touching them and never entering them.
for cy in (-0.62, 0.72):
    frame.append(hollow_x((2.0 * RAIL_X - RAIL_W, 0.10, 0.12), 0.008,
                          (0.0, cy, RAIL_Z0 + 0.06), "cross"))
# The floor pan: a plate lying ON the frame, which is where your feet go.
frame.append(P.box((2.0 * FACE_X - 0.10, 1.30, PAN_T), (0.0, 0.10, FLOOR_Z),
                   "pan"))
# The nose: a toolbox that doubles as the front structure.
frame.append(hollow_x(DECK, 0.005, (0.0, DECK_Y, DECK_Z), "deck"))
# Bumpers, standing proud of the rail ends at both ends.
for by in (BB_Y_LO + BUMP[1] * 0.5, BB_Y_HI - BUMP[1] * 0.5):
    frame.append(hollow_x(BUMP, 0.006, (0.0, by, BUMP_Z), "bumper"))
# The two drive levers. There is no steering wheel because there is no steered
# axle: this machine turns by driving one side harder than the other, and a
# round wheel in front of the seat would be telling the player a lie about it.
for sx in (-1, 1):
    frame.append(P.cyl(LEVER_R, LEVER_H, (sx * LEVER_X, LEVER_Y, LEVER_Z),
                       10, "lever", "z"))
    frame.append(P.cyl(0.038, 0.070,
                       (sx * LEVER_X, LEVER_Y, LEVER_Z + LEVER_H * 0.5 + 0.035),
                       10, "grip", "z"))

seat = [
    P.box(PED, (0.0, SEAT_Y, PED_Z), "pedestal"),
    P.box(CUSH, (0.0, SEAT_Y, CUSH_Z), "cushion"),
    P.box(BACK, (0.0, BACK_Y, BACK_Z), "backrest"),
]

lid = [P.box(LID, (0.0, DECK_Y, DECK_Z + DECK[2] * 0.5 + LID[2] * 0.5), "lid")]

# ========================================================= the colliders ====
# One box per structural member, on the member's own envelope. Nine boxes is
# more than most props carry and it is the honest answer for a frame with a
# hole through the middle of it: a single hull would make the footwell solid
# and you could not drop anything into the machine.
collision = [
    P.Cbox((RAIL_W, RAIL_LEN, RAIL_H), (-RAIL_X, 0.0, RAIL_Z)),
    P.Cbox((RAIL_W, RAIL_LEN, RAIL_H), (RAIL_X, 0.0, RAIL_Z)),
    P.Cbox((2.0 * FACE_X - 0.10, 1.30, PAN_T + 0.02), (0.0, 0.10, FLOOR_Z)),
    P.Cbox(DECK, (0.0, DECK_Y, DECK_Z)),
    P.Cbox(BUMP, (0.0, BB_Y_LO + BUMP[1] * 0.5, BUMP_Z)),
    P.Cbox(BUMP, (0.0, BB_Y_HI - BUMP[1] * 0.5, BUMP_Z)),
    P.Cbox(PED, (0.0, SEAT_Y, PED_Z)),
    P.Cbox(CUSH, (0.0, SEAT_Y, CUSH_Z)),
    P.Cbox(BACK, (0.0, BACK_Y, BACK_Z)),
]

axles = [
    g((-AXLE_X, AXLE_Y_F, WHEEL_R)),
    g((AXLE_X, AXLE_Y_F, WHEEL_R)),
    g((-AXLE_X, AXLE_Y_R, WHEEL_R)),
    g((AXLE_X, AXLE_Y_R, WHEEL_R)),
]
# Outboard at each of those, in Godot axes: the wheel's local +X.
axle_normals = [[-1.0, 0.0, 0.0], [1.0, 0.0, 0.0],
                [-1.0, 0.0, 0.0], [1.0, 0.0, 0.0]]

out = T.emit_entity(
    "ent_buggy",
    # NON-METALLIC STEEL, DELIBERATELY, and the number is measured rather than
    # taste. See `tool_lib.HEX["steel_matte"]`: this frame is a large flat area
    # and not a fitting, and baked at the entity library's usual metallic 1.0 it
    # rendered rgb(68,73,81) against §3's rgb(125,130,136) — a black brick with
    # a blue cast, which is the exact failure `mat_prop_metal.tres`'s header
    # spends a paragraph refusing for the props.
    [T.group(frame, "metal", "steel_matte", density=T.DENSITY["metal"],
             metallic=0.0, roughness=0.50),
     T.group(seat, "plastic_r", "plastic_r", density=T.DENSITY["plastic"],
             roughness=0.30),
     T.group(lid, "plastic_y", "plastic_y", density=T.DENSITY["plastic"],
             roughness=0.30)],
    collision,
    "Yard Buggy", kind="metal", root=root,
    notes="press E to get in; W/S drive and brake, A/D steer the two sides, "
          "E or ESC to get out",
    surfaces=["metal", "plastic_r", "plastic_y"],
    interact="drive",
    # THE THREE FIELDS THE SEATING CODE READS, in the chair's own grammar.
    seat_at=g((0.0, SEAT_Y, SEAT_TOP)),
    face_dir=[0.0, 0.0, 1.0],
    dismount=[round(BB_X + 0.70, 5), round(BB_Z_LO - CENTRE[2], 5), 0.0],
    # ...and the four the vehicle factory reads.
    axles=axles,
    axle_normals=axle_normals,
    wheel_radius=WHEEL_R,
    ride_height=round(CENTRE[2], 5),
    track=round(2.0 * AXLE_X, 5),
    wheelbase=round(AXLE_Y_R - AXLE_Y_F, 5),
)

# THE BOUNDING BOX THIS FILE ASSUMED, AGAINST THE ONE THE EXPORTER MEASURED.
# Every published point above is expressed relative to `CENTRE`; if the mesh
# grows a millimetre somewhere and the two disagree, the wheels are bolted on
# in the wrong place and nothing else in the pipeline would say so.
with open(os.path.join(root, "assets/entities/ent_buggy.meta.json")) as f:
    meta = json.load(f)
want = [round(2.0 * BB_X, 5), round(BB_Z_HI - BB_Z_LO, 5),
        round(BB_Y_HI - BB_Y_LO, 5)]
got = [round(v, 5) for v in meta["size"]]
if max(abs(a - b) for a, b in zip(want, got)) > 1e-4:
    raise ValueError("ent_buggy: this script assumed a %s bbox and the exporter "
                     "measured %s - every published point is now wrong"
                     % (want, got))
print("BUGGY_BBOX_OK size=%s ride_height=%.5f seat_at=%s"
      % (got, meta["ride_height"], meta["seat_at"]))
print("BUGGY_AXLES %s" % (meta["axles"],))
print("BUGGY_TRACK %.3f  WHEELBASE %.3f  ratio %.3f"
      % (meta["track"], meta["wheelbase"], meta["track"] / meta["wheelbase"]))
T.summary("BUGGY")
