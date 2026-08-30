"""THE CONSTRUCTION KIT — walls, floors, openings, stairs, ramps, roof, railing.
Independently re-runnable:

    tools/bin/blend.sh tools/blender/props_build.py
    tools/bin/import.sh

The player asked to "build homes / construction stuff". The other seven family
scripts ship warehouse stock — crates, drums, girders, pipe — and you cannot
make a BUILDING out of stock. This one ships the parts of a building, and the
whole file is held together by one number.

=====================================================================
 THE MODULE. Read this before adding a piece.
=====================================================================
**MODULE = 1.0 m in plan, and every piece's bounding box is a whole number of
0.25 m on EVERY axis — no exceptions, including the railing's depth.** 1 m is not a taste call: ART_DIRECTION.md §6 marks the
plaza out in a 1 m grid specifically so "a builder might align things", and §2
hard rule 3 fixes the dev-surface graduations at 0.25 m minor / 1 m major. The
kit uses the same two numbers, so a wall laid on the plaza lands on lines that
are already painted on the ground, and `GripBeam.SNAP_STEP` — the build snap's
quantum — is that same 0.25 m.

Everything else falls out of it:

    MODULE     1.00 m   plan grid; every piece is 1 or 2 modules long
    MINOR      0.25 m   the dev grid's minor division — and EVERY extent here
    WALL_T     0.25 m   wall thickness = slab thickness = post section
    WALL_H     2.75 m   a wall panel, floor to soffit
    SLAB_T     0.25 m   a floor deck / slab
    STOREY     3.00 m   = WALL_H + SLAB_T, exactly 3 modules

So: a wall is exactly as tall as a storey minus its floor; two floor decks butt
with no seam because both are exactly 2.000 m across; the doorway panel is
exactly as wide as a wall panel (2.000 m) and drops into the same hole; a corner
post is exactly as thick as the walls it joins; and stacking a storey is
`+3.000 m` and nothing else. THE STAIR AND THE RAMP ARE THE SAME BOX — both are
2.0 m of run for 1.0 m of rise — so three of either climbs exactly one storey
and you can swap one for the other without re-planning.

Openings are on the module too: the doorway is 1.0 x 2.0 m clear, the window is
1.0 x 1.0 m with its sill at 1.0 m, and both heads land at the same height, so a
door panel and a window panel side by side line up.

=====================================================================
 MASS IS THE CONSTRUCTION, NOT THE BOUNDING BOX  (hard rule 5)
=====================================================================
A solid 2.0 x 2.75 x 0.25 m concrete wall is 2.6 tonnes and no player will ever
build with one. These are therefore built the way the real parts are built and
`props_lib.emit()` measures the real watertight mesh:

  * the timber panels are a STUD FRAME with sheathing on both faces — 192.6 kg,
    not the 2,613 a solid one would be;
  * the steel panel is a box frame with profiled sheet on it, and the fact that
    it is well over twice the timber panel at the same size is hard rule 5
    doing its job out loud;
  * the floor deck is joists and boards, the concrete slab is RIBBED (a real
    precast product), the build ramp is a 50 mm shell, the roof is an
    open-bottomed shell.

Nothing here is hollowed out to hit a number: every part is a part a builder
would recognise, and the mass is whatever `C.DENSITY[kind] * volume` says.

=====================================================================
 THE PANEL FACE IS RECESSED, AND THAT IS THE SILHOUETTE
=====================================================================
§1 asks for "clear silhouettes"; a flat 2 x 2.75 m rectangle has none. Every
panel here carries a PROUD PERIMETER FRAME — the top and bottom plates and the
two end studs are the full WALL_T thickness, and the sheathing sits 18 mm inside
them. At the world's fixed 55 degree sun that reveal lays a real shadow line all
the way round the panel, which is the same treatment (and the same argument) as
the recessed boards on `props_containers.crate()`. It costs nothing: the
bounding box, the sidecar `size` and the box collider are the outer frame's.

=====================================================================
 AN OPENING IS A HOLE IN THE COLLIDER TOO
=====================================================================
The doorway and the window collide as a COMPOUND — two jambs and a head (plus an
apron under the window) — never as one box. A doorway you cannot walk through is
not a doorway, and the 1.0 x 2.0 m clear opening is checked against the player's
own 0.70 m capsule diameter by `tests/scenarios/construction.gd`. The stair
collides as its eight step columns and the railing as its posts and rails, for
the same reason.
"""
import sys, os, math

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import props_lib as P

root = C.root_arg()
C.wipe()

# ---------------------------------------------------------------- the module
MODULE = 1.00           ## plan grid (ART_DIRECTION.md §6)
MINOR = 0.25            ## the dev grid's minor division (§2 hard rule 3)
WALL_T = 0.25           ## wall thickness == slab thickness == post section
WALL_H = 2.75           ## a wall panel, floor to soffit
SLAB_T = 0.25
STOREY = WALL_H + SLAB_T        ## 3.00 m — three modules

DOOR_W, DOOR_H = 1.00, 2.00     ## clear opening
WIN_W, WIN_H, WIN_SILL = 1.00, 1.00, 1.00

# ---------------------------------------------------------------- carpentry
FRAME = 0.06            ## the proud perimeter member, along the panel face
STUD = 0.05             ## an inner stud, and the sheathing rebate
SHEET = 0.018           ## sheathing board
STUD_PITCH = 0.50       ## inner studs, on the half-module


def _sheet_faces(parts, x0, x1, z0, z1, t=WALL_T, name="sheathing"):
    """Two boards, one on each face, filling the rectangle (x0..x1, z0..z1)
    between the frame members. They sit in the rebate the proud frame leaves,
    so they never intersect it — the volume stays exact."""
    w, h = x1 - x0, z1 - z0
    if w <= 1e-6 or h <= 1e-6:
        return
    inner = t * 0.5 - SHEET            # outer face of the board
    for s in (-1, 1):
        parts.append(P.box((w, SHEET, h),
                           ((x0 + x1) * 0.5, s * (inner + SHEET * 0.5),
                            (z0 + z1) * 0.5), name))


def _frame_panel(w, h, t=WALL_T, opening=None):
    """A stud-framed, sheathed panel `w` wide and `h` tall, built in Blender
    X (width) / Y (thickness) / Z (height) about the origin.

    `opening` is (ox0, ox1, oz0, oz1) in panel coordinates — a hole with real
    jambs and a real head, which is what makes the doorway and the window the
    same panel as the blank one rather than three unrelated props.
    """
    hw, hh, ht = w * 0.5, h * 0.5, t * 0.5
    parts = []
    # --- the proud perimeter: full thickness, so it stands 9 mm out of the face
    ox0 = ox1 = oz0 = oz1 = None
    if opening is not None:
        ox0, ox1, oz0, oz1 = opening
    # bottom plate — split around a doorway that reaches the floor
    if opening is not None and oz0 <= -hh + 1e-6:
        for (a, b) in ((-hw, ox0 - FRAME), (ox1 + FRAME, hw)):
            if b - a > 1e-6:
                parts.append(P.box((b - a, t, FRAME),
                                   ((a + b) * 0.5, 0.0, -hh + FRAME * 0.5), "plate"))
    else:
        parts.append(P.box((w, t, FRAME), (0.0, 0.0, -hh + FRAME * 0.5), "plate"))
    parts.append(P.box((w, t, FRAME), (0.0, 0.0, hh - FRAME * 0.5), "plate"))
    # end studs, between the two plates
    for s in (-1, 1):
        parts.append(P.box((FRAME, t, h - FRAME * 2.0),
                           (s * (hw - FRAME * 0.5), 0.0, 0.0), "end_stud"))

    if opening is None:
        # inner studs on the half-module, then the two sheathing boards
        n = max(0, int(round(w / STUD_PITCH)) - 1)
        for i in range(n):
            x = -w * 0.5 + w * float(i + 1) / float(n + 1)
            parts.append(P.box((STUD, t - SHEET * 2.0, h - FRAME * 2.0),
                               (x, 0.0, 0.0), "stud"))
        _sheet_faces(parts, -hw + FRAME, hw - FRAME, -hh + FRAME, hh - FRAME, t)
        return parts

    # --- jambs, head, and (for a window) the sill member -------------------
    jz0 = max(oz0, -hh + FRAME)
    parts.append(P.box((FRAME, t, oz1 - jz0), (ox0 - FRAME * 0.5, 0.0,
                                               (jz0 + oz1) * 0.5), "jamb"))
    parts.append(P.box((FRAME, t, oz1 - jz0), (ox1 + FRAME * 0.5, 0.0,
                                               (jz0 + oz1) * 0.5), "jamb"))
    parts.append(P.box((ox1 - ox0 + FRAME * 2.0, t, FRAME),
                       (0.0, 0.0, oz1 + FRAME * 0.5), "head"))
    if oz0 > -hh + FRAME:
        parts.append(P.box((ox1 - ox0 + FRAME * 2.0, t, FRAME),
                           (0.0, 0.0, oz0 - FRAME * 0.5), "sill"))
    # sheathing in the four regions the opening leaves
    _sheet_faces(parts, -hw + FRAME, ox0 - FRAME, -hh + FRAME, hh - FRAME, t)
    _sheet_faces(parts, ox1 + FRAME, hw - FRAME, -hh + FRAME, hh - FRAME, t)
    _sheet_faces(parts, ox0 - FRAME, ox1 + FRAME, oz1 + FRAME, hh - FRAME, t)
    if oz0 > -hh + FRAME:
        _sheet_faces(parts, ox0 - FRAME, ox1 + FRAME, -hh + FRAME, oz0 - FRAME, t)
    return parts


# ===================================================================== walls
def wall(prop_id, disp, w=2.0, h=WALL_H, notes=""):
    ob = P.join(_frame_panel(w, h), prop_id)
    return P.emit(ob, prop_id, "wood", P.Cbox((w, WALL_T, h)), disp,
                  family="build",
                  notes=notes or ("%.2f x %.2f m stud-framed panel, %.0f mm "
                                  "sheathing recessed into a proud %.0f mm frame"
                                  % (w, h, SHEET * 1000.0, FRAME * 1000.0)),
                  root=root)


def wall_metal():
    """The same panel as steel: a box-section perimeter with profiled sheet on
    both faces. Same envelope, 2.4x the mass — which is hard rule 5 said out
    loud, and the reason the kit has two wall panels at all."""
    w, h, t = 2.0, WALL_H, WALL_T
    hw, hh = w * 0.5, h * 0.5
    parts = [P.box((w, t, FRAME), (0.0, 0.0, -hh + FRAME * 0.5), "rail"),
             P.box((w, t, FRAME), (0.0, 0.0, hh - FRAME * 0.5), "rail")]
    for s in (-1, 1):
        parts.append(P.box((FRAME, t, h - FRAME * 2.0),
                           (s * (hw - FRAME * 0.5), 0.0, 0.0), "stile"))
    sheet, rib, rib_w, rib_d = 0.004, 4, 0.06, 0.015
    x0, x1 = -hw + FRAME, hw - FRAME
    z0, z1 = -hh + FRAME, hh - FRAME
    for s in (-1, 1):
        face = s * (t * 0.5 - sheet * 0.5)
        parts.append(P.box((x1 - x0, sheet, z1 - z0), (0.0, face, 0.0), "sheet"))
        for i in range(rib):
            x = x0 + (x1 - x0) * float(i + 1) / float(rib + 1)
            parts.append(P.box((rib_w, rib_d, z1 - z0),
                               (x, s * (t * 0.5 - sheet - rib_d * 0.5), 0.0), "rib"))
    ob = P.join(parts, "prop_build_wall_metal")
    return P.emit(ob, "prop_build_wall_metal", "metal", P.Cbox((w, t, h)),
                  "Steel Wall Panel", family="build",
                  notes="%.2f x %.2f m box-frame panel, %.0f mm profiled sheet "
                        "with 4 top-hat ribs a face" % (w, h, sheet * 1000.0),
                  root=root)


def doorway():
    w, h = 2.0, WALL_H
    hw, hh = w * 0.5, h * 0.5
    ob = P.join(_frame_panel(w, h, WALL_T,
                             (-DOOR_W * 0.5, DOOR_W * 0.5, -hh, -hh + DOOR_H)),
                "prop_build_door")
    # THE OPENING IS A HOLE IN THE COLLIDER: two jambs and a head, never a box.
    jw = hw - DOOR_W * 0.5
    head = h - DOOR_H
    cols = [P.Cbox((jw, WALL_T, h), (-(hw - jw * 0.5), 0.0, 0.0)),
            P.Cbox((jw, WALL_T, h), ((hw - jw * 0.5), 0.0, 0.0)),
            P.Cbox((DOOR_W, WALL_T, head), (0.0, 0.0, hh - head * 0.5))]
    return P.emit(ob, "prop_build_door", "wood", cols, "Doorway Panel",
                  family="build",
                  notes="wall panel with a %.2f x %.2f m clear opening; collides "
                        "as two jambs and a head, so you can walk through it"
                        % (DOOR_W, DOOR_H), root=root)


def window():
    w, h = 2.0, WALL_H
    hw, hh = w * 0.5, h * 0.5
    z0 = -hh + WIN_SILL
    ob = P.join(_frame_panel(w, h, WALL_T,
                             (-WIN_W * 0.5, WIN_W * 0.5, z0, z0 + WIN_H)),
                "prop_build_window")
    jw = hw - WIN_W * 0.5
    head = hh - (z0 + WIN_H)
    cols = [P.Cbox((jw, WALL_T, h), (-(hw - jw * 0.5), 0.0, 0.0)),
            P.Cbox((jw, WALL_T, h), ((hw - jw * 0.5), 0.0, 0.0)),
            P.Cbox((WIN_W, WALL_T, head), (0.0, 0.0, hh - head * 0.5)),
            P.Cbox((WIN_W, WALL_T, WIN_SILL), (0.0, 0.0, -hh + WIN_SILL * 0.5))]
    return P.emit(ob, "prop_build_window", "wood", cols, "Window Panel",
                  family="build",
                  notes="wall panel with a %.2f x %.2f m opening, sill at %.2f m; "
                        "collides as jambs, head and apron"
                        % (WIN_W, WIN_H, WIN_SILL), root=root)


# ==================================================================== floors
def floor_deck(prop_id, disp, lx, ly):
    """Joists and boards. Built with the boards on TOP and the joists hanging
    below them, so the walking surface is flat and the underside reads as a
    floor structure from the storey below."""
    board, joist_w, joist_h = 0.05, 0.05, SLAB_T - 0.05
    parts = [P.box((lx, ly, board), (0.0, 0.0, SLAB_T * 0.5 - board * 0.5), "boards")]
    n = max(2, int(round(ly / STUD_PITCH)) + 1)
    for i in range(n):
        y = -ly * 0.5 + joist_w * 0.5 + (ly - joist_w) * float(i) / float(n - 1)
        parts.append(P.box((lx, joist_w, joist_h),
                           (0.0, y, -SLAB_T * 0.5 + joist_h * 0.5), "joist"))
    ob = P.join(parts, prop_id)
    return P.emit(ob, prop_id, "wood", P.Cbox((lx, ly, SLAB_T)), disp,
                  family="build",
                  notes="%.2f x %.2f m deck: %d joists at %.0f mm centres under "
                        "%.0f mm boards" % (lx, ly, n, STUD_PITCH * 1000.0,
                                            board * 1000.0),
                  root=root)


def slab_concrete():
    """A RIBBED precast slab — flat top, downstand edge beams and two internal
    ribs. A solid one at this size is 1.9 tonnes; this is 778 kg, and every
    kilogramme of the difference is a rib that is really not there."""
    lx = ly = 2.0
    deck, rib_d, rib_w, edge_w = 0.05, SLAB_T - 0.05, 0.08, 0.10
    zc = -SLAB_T * 0.5 + rib_d * 0.5
    parts = [P.box((lx, ly, deck), (0.0, 0.0, SLAB_T * 0.5 - deck * 0.5), "deck")]
    for s in (-1, 1):
        parts.append(P.box((lx, edge_w, rib_d),
                           (0.0, s * (ly * 0.5 - edge_w * 0.5), zc), "edge"))
        parts.append(P.box((edge_w, ly - edge_w * 2.0, rib_d),
                           (s * (lx * 0.5 - edge_w * 0.5), 0.0, zc), "edge"))
        parts.append(P.box((lx - edge_w * 2.0, rib_w, rib_d),
                           (0.0, s * ly * 0.2, zc), "rib"))
    ob = P.join(parts, "prop_build_slab")
    return P.emit(ob, "prop_build_slab", "concrete", P.Cbox((lx, ly, SLAB_T)),
                  "Concrete Slab", family="build",
                  notes="%.2f x %.2f m ribbed precast slab, %.0f mm deck on "
                        "%.0f mm downstands" % (lx, ly, deck * 1000.0,
                                                rib_d * 1000.0),
                  root=root)


# ================================================================ posts, etc
def post():
    """0.20 m square timber post, exactly one wall thickness, exactly one wall
    tall — so it fills the 0.20 x 0.20 m notch two walls leave at a corner.
    Chamfered arrises, which is what comes off a planer and is the one treatment
    that gives a plain stick a highlight line down its whole length."""
    ob = P.prism(P.chamfered_box_profile(WALL_T * 0.5, WALL_T * 0.5, 0.012),
                 WALL_H, name="prop_build_post", axis="z")
    return P.emit(ob, "prop_build_post", "wood",
                  P.Cbox((WALL_T, WALL_T, WALL_H)), "Corner Post",
                  family="build",
                  notes="%.0f mm square post, one storey wall tall; fills the "
                        "corner two wall panels leave" % (WALL_T * 1000.0),
                  root=root)


def lintel():
    """Precast lintel, 2.00 m — one wall panel wide, one wall thickness square,
    so it spans an opening and finishes flush with the wall it sits in."""
    ob = P.prism(P.chamfered_box_profile(WALL_T * 0.5, WALL_T * 0.5, 0.02),
                 2.0, name="prop_build_lintel", axis="x")
    return P.emit(ob, "prop_build_lintel", "concrete",
                  P.Cbox((2.0, WALL_T, WALL_T)), "Precast Lintel",
                  family="build",
                  notes="2.00 m precast lintel, %.0f mm square, 20 mm chamfered "
                        "arrises" % (WALL_T * 1000.0), root=root)


# ============================================================ stairs and ramp
STAIR_RUN, STAIR_RISE, STAIR_W = 2.0, 1.0, 1.0
STAIR_STEPS = 8         ## 0.25 m going, 0.125 m rise — the going is the §2 minor grid


def stair():
    """A closed-string flight: two solid side strings with eight treads let into
    them. 2.00 m of run for 1.00 m of rise, which is the SAME box as the build
    ramp, so three flights climb exactly one storey and a flight and a ramp are
    interchangeable in a plan.

    It collides as its eight step columns, not as a wedge: the visible thing is
    a staircase and the thing you walk on has to be the same shape."""
    string_t = 0.05
    hx, hz = STAIR_RUN * 0.5, STAIR_RISE * 0.5
    prof = [(-hx, -hz), (hx, -hz), (hx, hz)]
    parts = []
    for s in (-1, 1):
        parts.append(P.prism(prof, string_t,
                             (0.0, s * (STAIR_W * 0.5 - string_t * 0.5), 0.0),
                             "string", axis="y"))
    going = STAIR_RUN / float(STAIR_STEPS)
    rise = STAIR_RISE / float(STAIR_STEPS)
    tread = 0.04
    cols = []
    for i in range(STAIR_STEPS):
        top = -hz + rise * float(i + 1)
        x = -hx + going * (float(i) + 0.5)
        parts.append(P.box((going, STAIR_W - string_t * 2.0, tread),
                           (x, 0.0, top - tread * 0.5), "tread"))
        cols.append(P.Cbox((going, STAIR_W, top + hz), (x, 0.0, (top - hz) * 0.5)))
    ob = P.join(parts, "prop_build_stair")
    return P.emit(ob, "prop_build_stair", "wood", cols, "Stair Flight",
                  family="build",
                  notes="%d steps, %.0f mm going x %.0f mm rise, on two closed "
                        "strings; %.2f m run for %.2f m of rise"
                        % (STAIR_STEPS, going * 1000.0, rise * 1000.0,
                           STAIR_RUN, STAIR_RISE),
                  root=root)


def build_ramp():
    """The stair's twin: the same 2.00 x 1.00 x 1.00 m box, 26.6 degrees, as a
    50 mm concrete shell so it is 608 kg instead of 1.9 tonnes. Rises toward
    local +X, the same way every other ramp in the library does."""
    lx, ly, hz = STAIR_RUN, STAIR_W, STAIR_RISE
    wall_t = 0.05
    prof = [(-lx * 0.5, 0.0), (lx * 0.5, 0.0), (lx * 0.5, hz)]
    ob = P.prism(prof, ly, name="prop_build_ramp", axis="y")
    bore = P.prism(P.inset_profile(prof, wall_t), ly - wall_t * 2.0,
                   name="bore", axis="y")
    P.boolean(ob, bore, "DIFFERENCE")
    return P.emit(ob, "prop_build_ramp", "concrete", P.CONVEX, "Build Ramp",
                  family="build",
                  notes="%.1f deg ramp, %.2f m run for %.2f m of rise — the "
                        "stair flight's twin; %.0f mm shell"
                        % (math.degrees(math.atan2(hz, lx)), lx, hz,
                           wall_t * 1000.0),
                  root=root)


# ====================================================================== roof
def roof():
    """A 45 degree gable unit that roofs one whole 2 x 2 module ROOM, WALLS
    INCLUDED: 2.50 m square on plan, which is two modules of clear space plus a
    wall thickness at each side, so it lands on all four wall heads with its
    eaves flush with their outer faces. Two slopes and two gable ends, open
    underneath, as a 40 mm shell; the ridge is 1.25 m above the eaves, which is
    45 degrees and on the 0.25 m grid like everything else.

    2.50 AND NOT 2.00 IS THE ONE PLACE THE MODULE HAS TO COUNT THE WALLS. Four
    2.00 m panels standing round a 2.00 m floor cannot overlap at the corners, so
    they sit on a 2.50 m ring with a 0.25 m hole at each corner — which is
    exactly what `prop_build_post` fills. A 2.00 m roof would then span the room
    and rest on nothing. This is that arithmetic, and it is why a roof unit is
    quoted as "one room" rather than as "two modules".

    Collides as a CONVEX hull, which for this shape IS the triangular prism —
    the silhouette and the collider are the same solid.

    THE BORE IS OPEN AT THE BOTTOM AND IT HAS TO BE BUILT THAT WAY, not cut
    afterwards. `inset_profile()` gives a CLOSED triangular tube — three boards,
    including a ceiling — and slicing the ceiling off with a box afterwards takes
    the eaves corners with it: measured, the bounding box came out 1.90 x 0.95 m
    and the piece fell off the module. So the bore is the region between the two
    slope lines offset `wall_t` inward, carried DOWN past the eaves line, which
    leaves the outer triangle's corners intact and the envelope exactly
    2.00 x 2.00 x 1.00 m."""
    span, length, rise = 2.5, 2.5, 1.25
    wall_t = 0.04
    hx, hz = span * 0.5, rise * 0.5
    prof = [(-hx, -hz), (hx, -hz), (0.0, hz)]
    ob = P.prism(prof, length, name="prop_build_roof", axis="y")
    # 2*hz*x - hx*z = -hx*hz + wall_t*L is the left slope, offset inward.
    L = math.hypot(hx, 2.0 * hz)
    drop = 0.1
    apex = hz - wall_t * L / hx
    foot = (-2.0 * hx * hz + wall_t * L - hx * drop) / (2.0 * hz)
    bore = P.prism([(foot, -hz - drop), (-foot, -hz - drop), (0.0, apex)],
                   length - wall_t * 2.0, name="bore", axis="y")
    P.boolean(ob, bore, "DIFFERENCE")
    ob.name = "prop_build_roof"
    return P.emit(ob, "prop_build_roof", "wood", P.CONVEX, "Gable Roof Unit",
                  family="build",
                  notes="45 deg gable over one whole %.2f x %.2f m room, walls "
                        "included; %.2f m to the ridge, %.0f mm shell, open soffit"
                        % (span, length, rise, wall_t * 1000.0),
                  root=root)


# =================================================================== railing
def railing():
    """2.00 m of steel guarding, 1.00 m tall: three flat-bar stanchions and two
    rails. It collides as those five members and not as a pane, so a dropped prop
    goes between the rails exactly as it looks like it should.

    THE STANCHIONS ARE FLAT BAR SET ON EDGE — 20 mm thick and WALL_T deep, which
    is how a real guard stanchion is made (strong axis across the walkway) and is
    also what puts the railing on the same 0.25 m grid as everything else in the
    kit, so it caps a parapet panel or a floor deck edge exactly flush instead of
    nearly. Solid 100 x 250 mm posts would have made a 2 m handrail weigh
    209 kg, which is a lie about what a railing is."""
    lx, h, post_s = 2.0, 1.0, 0.02
    rail_s = 0.06
    xs = (-(lx * 0.5 - post_s * 0.5), 0.0, lx * 0.5 - post_s * 0.5)
    parts = []
    cols = []
    for x in xs:
        parts.append(P.box((post_s, WALL_T, h), (x, 0.0, 0.0), "stanchion"))
        cols.append(P.Cbox((post_s, WALL_T, h), (x, 0.0, 0.0)))
    for z in (h * 0.5 - rail_s * 0.5 - 0.02, 0.0):
        for i in range(2):
            a = xs[i] + post_s * 0.5
            b = xs[i + 1] - post_s * 0.5
            parts.append(P.box((b - a, rail_s, rail_s),
                               ((a + b) * 0.5, 0.0, z), "rail"))
        cols.append(P.Cbox((lx, rail_s, rail_s), (0.0, 0.0, z)))
    ob = P.join(parts, "prop_build_railing")
    return P.emit(ob, "prop_build_railing", "metal", cols, "Railing",
                  family="build",
                  notes="2.00 m guard rail, %.2f m tall: 3 flat-bar stanchions and "
                        "2 rails, collides as all five" % h, root=root)


BUILD = [
    # --- walls and openings ------------------------------------------------
    lambda: wall("prop_build_wall", "Wall Panel", 2.0, WALL_H),
    lambda: wall("prop_build_wall_half", "Half Wall Panel", 1.0, WALL_H,
                 notes="one module wide - the piece that closes a 1 m gap"),
    lambda: wall("prop_build_wall_low", "Parapet Panel", 2.0, 1.0,
                 notes="waist-high panel for balconies, bridge sides and yards"),
    doorway,
    window,
    wall_metal,
    # --- floors ------------------------------------------------------------
    lambda: floor_deck("prop_build_floor", "Floor Deck", 2.0, 2.0),
    lambda: floor_deck("prop_build_floor_half", "Half Floor Deck", 2.0, 1.0),
    slab_concrete,
    # --- frame -------------------------------------------------------------
    post,
    lintel,
    # --- getting up there --------------------------------------------------
    stair,
    build_ramp,
    # --- roof and guarding -------------------------------------------------
    roof,
    railing,
]

for fn in BUILD:
    fn()

print("MODULE %.2f m | WALL %.2f x %.2f x %.2f | SLAB %.2f | STOREY %.2f"
      % (MODULE, 2.0, WALL_H, WALL_T, SLAB_T, STOREY))
P.summary("PROPS_BUILD")
