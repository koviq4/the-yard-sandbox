"""Timber, steel sections and pipe. Independently re-runnable:

    tools/bin/blend.sh tools/blender/props_structural.py
    tools/bin/import.sh

This is the build-with-it half of the library: boards to bridge with, sections to
frame with, pipe to run. Three rules hold it together:

  * **Sections are real sections.** An I-beam is two flanges and a web; a channel
    is a C; an angle is an L; a box section is a square tube. They are built from
    a single extruded profile (`props_lib.prism`) so the measured volume is the
    steel and nothing else — a 6 m box-section beam is 65 kg, not the 1300 kg a
    solid 0.15 m bar would be. That difference is the entire feel of the prop.
  * **Pipe collides as a cylinder, along the axis it actually lies on.** The
    lengths are authored along Blender +X, and `Ccyl(r, L, "x")` emits the
    rotation that turns Godot's Y-axis CylinderShape3D to match. A pipe that
    collides as a box is the exact failure ART_DIRECTION.md §2.2 calls out.
  * **Elbows and tees are outer-union minus bore-union**, not two overlapping
    tubes: the boolean gives one watertight solid whose volume is honest through
    the junction, and they collide as two/three cylinders (a `compound`), which
    is what an elbow's actual footprint is.
"""
import sys, os, math

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import props_lib as P

root = C.root_arg()
C.wipe()


# ------------------------------------------------------- boards and sheets --
def board(prop_id, disp, lx, wy, tz, kind="wood", tint=None, notes=""):
    ob = P.box((lx, wy, tz), name=prop_id)
    return P.emit(ob, prop_id, kind, P.Cbox((lx, wy, tz)), disp, family="plank",
                  notes=notes or "solid sawn board", tint=tint, root=root)


def sheet_metal():
    """2.0 x 1.0 m steel sheet with both long edges folded up 40 mm — the fold
    is what stops it reading as a floating rectangle, and it is why the collider
    is 50 mm deep rather than 10."""
    t, lip = 0.010, 0.040
    parts = [P.box((2.0, 1.0, t), (0.0, 0.0, 0.0), "plate")]
    for s in (-1, 1):
        parts.append(P.box((2.0, t, lip), (0.0, s * (0.5 - t * 0.5), t * 0.5 + lip * 0.5), "lip"))
    ob = P.join(parts, "prop_sheet_metal")
    h = t + lip
    return P.emit(ob, "prop_sheet_metal", "metal",
                  P.Cbox((2.0, 1.0, h), (0.0, 0.0, (lip) * 0.5)),
                  "Steel Sheet", family="plank",
                  notes="10 mm plate, 40 mm folded edges", root=root)


# ------------------------------------------------------------ steel shapes --
def ibeam(prop_id, disp, length, depth, width, flange, web, kind="metal", notes=""):
    """I-section: a filleted rolled profile with a pair of web stiffeners at
    every bearing and every `props_lib.STIFFENER_PITCH` metres between them.

    `props_lib.stiffened_ibeam()` builds it, and `props_core.make_girder()`
    calls the same function, so the four I-beams in the library are one section
    at four sizes rather than four objects that happen to look alike (§1).

    NOTHING ABOUT THE ENVELOPE MOVES: the stiffeners are flush with the flange
    tips and stop short of the beam ends, and the bulb flat stands only 72% of
    the way out of the web recess, so the bounding box is still
    length x width x depth and the box collider on the section envelope is the
    same box it always was. The mass DOES move, because both the fillets and the
    plates are real steel — see the wave note in NOTES.md.
    """
    ob, rf, bays, bt, bd = P.stiffened_ibeam(prop_id, length, depth, width,
                                            flange, web)
    return P.emit(ob, prop_id, kind, P.Cbox((length, width, depth)), disp,
                  family="girder",
                  notes=notes or ("I-section %.0f x %.0f mm, %.0f mm root fillets, "
                  "%d stiffener bays, %.0f mm bulb flat standing %.0f mm out of "
                  "each web face; box collider on the section envelope"
                  % (depth * 1000.0, width * 1000.0, rf * 1000.0, bays,
                     bt * 1000.0, bd * 1000.0)), root=root)


ENDPLATE_T = 0.010          ## welded end plate thickness
ENDPLATE_PROUD = 0.015      ## how far it stands out past the section, per side
## 15 mm, which is the pipe flange's own number (`pipe()` uses
## max(0.015, r*0.09)). Proud enough to break the outline at range, tight
## enough that the collider still sits on the SECTION rather than on the
## widest part of the mesh - the same discipline the barrel hoops keep.


def box_section(prop_id, disp, length, side, wall, kind="metal"):
    """Square hollow section, COLD-FORMED (round corners) and capped with a
    welded end plate at each end.

    Two changes from the sharp open tube this used to be, both of them what the
    real member is:

      * **Round corners.** A cold-formed section's corners are where the strip
        was bent — outer radius ~2t, inner ~1t. That is the only feature a
        3 m grey stick has that runs its whole length, and a rounded corner
        carries a specular highlight where a sharp one carries a hard step.
        It takes volume AWAY (0.15 m section: 4544 -> 4379 mm^2), so the mass
        falls.
      * **End plates.** An open-ended tube reads as a hole; a capped one reads
        as stock. The plate stands `ENDPLATE_PROUD` past the section on all four
        sides, which is the same 10-15 mm discipline the pipe flanges and the
        barrel hoops keep: proud enough to break the outline, tight enough that
        the collider still sits on the SECTION and not on the widest part of
        the mesh.
    """
    h = side * 0.5
    ob = P.prism(P.rounded_square_profile(h, wall * 2.0), length,
                 name=prop_id, axis="x")
    bore = P.prism(P.rounded_square_profile(h - wall, wall), length + 0.02,
                   name="bore", axis="x")
    P.boolean(ob, bore, "DIFFERENCE")
    parts = [ob]
    pw = side + ENDPLATE_PROUD * 2.0
    for s in (-1, 1):
        parts.append(P.box((ENDPLATE_T, pw, pw),
                           (s * (length + ENDPLATE_T) * 0.5, 0.0, 0.0), "endplate"))
    ob = P.join(parts, prop_id)
    return P.emit(ob, prop_id, kind,
                  P.Cbox((length + ENDPLATE_T * 2.0, side, side)), disp,
                  family="girder",
                  notes="%.0f mm cold-formed square hollow section, %.0f mm wall, "
                  "%.0f mm radiused corners, welded end plates"
                  % (side * 1000.0, wall * 1000.0, wall * 2000.0), root=root)


def angle_section(prop_id, disp, length, leg, wall, kind="metal"):
    """Equal-angle L, hot-rolled: a root fillet where the legs meet and a radius
    on each toe. Collides as a CONVEX hull, not a box: the hull of an L profile
    is a triangular prism, which is a genuinely tight fit, whereas a box
    envelope would claim the whole empty quadrant the angle does not occupy —
    and rounding the toes only ever moves material INSIDE that hull, so the
    collider stays exact.

    The root fillet is the same treatment the I-beams got and for the same
    reason: an angle's inside corner is the one place on the prop that can hold
    a gradient, and a sharp corner cannot. Root radius = the leg thickness, toe
    radius = half of it, which is the real rolled proportion."""
    h = leg * 0.5
    rr = wall
    rt = wall * 0.5
    prof = [(-h, -h), (h, -h)]
    prof += P.arc_pts(h - rt, -h + wall - rt, rt, 0.0, 90.0, 3)
    prof += P.arc_pts(-h + wall + rr, -h + wall + rr, rr, 270.0, 180.0, 3)
    prof += P.arc_pts(-h + wall - rt, h - rt, rt, 0.0, 90.0, 3)
    prof += [(-h, h)]
    ob = P.prism(prof, length, name=prop_id, axis="x")
    return P.emit(ob, prop_id, kind, P.CONVEX, disp,
                  family="girder",
                  notes="%.0f mm equal angle, %.0f mm thick, %.0f mm root fillet"
                  % (leg * 1000.0, wall * 1000.0, rr * 1000.0),
                  root=root)


LIP = 0.020                 ## the return lip on the channel's flange toes


def channel_section(prop_id, disp, length, depth, width, wall, kind="metal"):
    """A LIPPED C-channel, opening toward +Y: formed radii at both roots, a
    20 mm return lip on each flange toe, a web stiffener at every bearing and
    every `props_lib.STIFFENER_PITCH` metres between, and a welded end plate at
    each end.

    WHY THE LIP. A channel is the deepest open recess in the library and the
    prop that gains most from having something standing in it — but the
    stiffeners live INSIDE the C, so from behind the web the prop was still the
    flat 3 m plate it had always been. A return lip is the one feature that
    reads from BOTH sides: it puts a hard highlight-and-shadow line down the
    full length on the open side, and it notches the section's outline on the
    closed side. It is also what the member really is — a lipped C is
    cold-formed stock, which is the same family the box section belongs to, and
    both of them get formed radii rather than a hot-rolled fillet.

    One stiffener per station rather than the I-beam's pair, because a channel
    has one side. UNIONed, for the same reason the I-beam's are: the plate
    stands on the two formed radii and on the lips, and an exact union is what
    stops the overlap being counted twice."""
    hz, hy = depth * 0.5, width * 0.5
    rr = wall
    lip = LIP
    prof = [(-hy, -hz), (hy, -hz),
            (hy, -hz + lip), (hy - wall, -hz + lip), (hy - wall, -hz + wall)]
    prof += P.arc_pts(-hy + wall + rr, -hz + wall + rr, rr, 270.0, 180.0, 3)
    prof += P.arc_pts(-hy + wall + rr, hz - wall - rr, rr, 180.0, 90.0, 3)
    prof += [(hy - wall, hz - wall), (hy - wall, hz - lip), (hy, hz - lip),
             (hy, hz), (-hy, hz)]
    ob = P.prism(prof, length, name=prop_id, axis="x")
    bays = max(2, int(round(length / P.STIFFENER_PITCH)))
    plates = []
    for i in range(bays + 1):
        x = -length * 0.5 + length * float(i) / float(bays)
        if i == 0:
            x += wall * 0.5
        elif i == bays:
            x -= wall * 0.5
        plates.append(P.box((wall, width - wall, depth - wall * 2.0),
                            (x, wall * 0.5, 0.0), "stiffener"))
    P.boolean(ob, P.join(plates, prop_id + "_stiffeners"), "UNION")
    ob.name = prop_id
    # ...and a welded end plate at each end, the same one the box section gets.
    # A channel is stocked as a BOLTED member - it is what the library's own
    # chassis rail is made of - and an end plate is how one is bolted. It is
    # also the treatment that gives the prop something at its ENDS: the
    # stiffeners live inside the C and are invisible from behind the web, so
    # without this the back of a channel is the same flat plate it always was.
    ends = [ob]
    for sgn in (-1, 1):
        ends.append(P.box((ENDPLATE_T, width + ENDPLATE_PROUD * 2.0,
                           depth + ENDPLATE_PROUD * 2.0),
                          (sgn * (length + ENDPLATE_T) * 0.5, 0.0, 0.0), "endplate"))
    ob = P.join(ends, prop_id)
    return P.emit(ob, prop_id, kind,
                  P.Cbox((length + ENDPLATE_T * 2.0, width, depth)), disp,
                  family="girder",
                  notes="%.0f x %.0f mm channel, %.0f mm wall, %.0f mm root "
                  "fillets, %d stiffener bays, welded end plates"
                  % (depth * 1000.0, width * 1000.0, wall * 1000.0,
                     rr * 1000.0, bays), root=root)


def concrete_beam():
    """Solid precast lintel with 20 mm chamfered arrises — the heavy end of the
    beam family. The chamfer is what comes off the mould, and it is the one
    treatment on this prop that costs mass rather than adding it: a 20 mm
    chamfer on all four long arrises takes 800 mm^2 off a 90,000 mm^2 section,
    so the lintel gets LIGHTER. What it buys is a bright line down all four
    arrises separating the top face from the sides, where before the two greys
    met at a corner the eye could not find at range."""
    C_ = 0.020
    ob = P.prism(P.chamfered_box_profile(0.15, 0.15, C_), 3.0,
                 name="prop_beam_concrete", axis="x")
    return P.emit(ob, "prop_beam_concrete", "concrete", P.Cbox((3.0, 0.3, 0.3)),
                  "Concrete Lintel", family="girder",
                  notes="solid precast lintel, %.0f mm chamfered arrises - the "
                        "heavy end of the beam family" % (C_ * 1000.0),
                  root=root)


# ------------------------------------------------------------------- pipe ---
COUPLING_MIN_LENGTH = 1.6   ## runs shorter than this are one piece, not two


def pipe(prop_id, disp, r, wall, length, kind, tint=None, flanged=True, notes=""):
    """Straight run, lying along Blender +X so it spawns lying down. Flange
    rings hug the outer wall exactly (inner radius == r), so they touch without
    intersecting and the volume stays exact.

    A run of `COUPLING_MIN_LENGTH` or more also gets a COUPLING COLLAR at
    mid-span. Pipe does not come in four-metre lengths — it comes in stock
    lengths that are joined, and the collar is the joint. It is what stops a
    long pipe reading as an untextured grey tube between two flanges: the
    flanges only mark the ends, so a 4 m run had nothing at all across the
    middle two-thirds of its length, which is exactly where the eye lands.

    The collar keeps the same 15 mm discipline as the flanges and the barrel
    hoops, so the bounding box is the flange's as it always was and the
    `Ccyl(r, length)` collider on the pipe BODY is untouched.
    """
    parts = [P.tube(r, wall, length, verts=24, name="run", axis="x")]
    # HOW FAR A BAND MAY STAND OUT OF A PIPE, and it is not a taste decision.
    # The collider is `Ccyl(r, length)` on the pipe BODY - a pipe that collides
    # as its widest ring is a pipe you cannot rest anything against - and
    # `tests/scenarios/props_meta.gd` fences exactly that gap: the collider's
    # extent may differ from the MESH's by at most max(0.05 m, 12%). Solving
    # that for a band of proud p on a pipe of radius r gives
    # p <= max(0.025, 0.136 r), so this is that bound with a margin on it.
    #
    # It also went the other way once, and the run is worth recording: a
    # coupling at r + 28 mm cleared the outline bar and BROKE the bounds check,
    # because 2 x 28 mm is over the 50 mm floor for a 320 mm pipe. The band that
    # reads and the band that fits are the same number, and it is this one.
    fr = r + max(0.022, r * 0.12)
    if flanged:
        for s in (-1, 1):
            parts.append(P.ring(fr, r, 0.03, (s * (length * 0.5 - 0.015), 0.0, 0.0),
                                24, "flange", axis="x"))
    coupled = length >= COUPLING_MIN_LENGTH
    if coupled:
        parts.append(P.ring(fr, r, 0.09, (0.0, 0.0, 0.0), 24, "coupling", axis="x"))
    ob = P.join(parts, prop_id)
    return P.emit(ob, prop_id, kind, P.Ccyl(r, length, "x"), disp, family="pipe",
                  notes=notes or "%.0f mm bore, %.0f mm wall%s%s"
                  % (r * 2000.0, wall * 1000.0,
                     ", flanged ends" if flanged else "",
                     ", mid-span coupling collar" if coupled else ""),
                  tint=tint, root=root)


def _bent(prop_id, disp, r, wall, arm, kind, arms, tint=None, notes=""):
    """Elbow / tee. `arms` is a list of (axis, sign). The outer solids are
    UNIONed and the bores are UNIONed and subtracted, so the junction is one
    watertight solid with an honest volume — no double-counted overlap."""
    outer = None
    bore = None
    for axis, sgn in arms:
        span = arm + r                      # reach back past the junction centre
        centre = [0.0, 0.0, 0.0]
        idx = "xyz".index(axis)
        centre[idx] = sgn * (span * 0.5 - r * 0.5)
        o = P.cyl(r, span, tuple(centre), 24, "o", axis)
        b_centre = list(centre)
        b_centre[idx] = sgn * (span * 0.5 - r * 0.5 + 0.01)
        b = P.cyl(r - wall, span + 0.02, tuple(b_centre), 24, "b", axis)
        outer = o if outer is None else P.boolean(outer, o, "UNION")
        bore = b if bore is None else P.boolean(bore, b, "UNION")
    P.boolean(outer, bore, "DIFFERENCE")
    ob = outer
    ob.name = prop_id
    cols = []
    for axis, sgn in arms:
        span = arm + r
        off = [0.0, 0.0, 0.0]
        off["xyz".index(axis)] = sgn * (span * 0.5 - r * 0.5)
        cols.append(P.Ccyl(r, span, axis, tuple(off)))
    return P.emit(ob, prop_id, kind, cols, disp, family="pipe",
                  notes=notes or "%.0f mm bore, %.0f mm wall" % (r * 2000.0, wall * 1000.0),
                  tint=tint, root=root)


BUILD = [
    # --- boards, posts, sheets ------------------------------------------
    lambda: board("prop_plank_wood_short", "Short Plank", 1.0, 0.25, 0.025, "wood",
                  notes="the lightest prop in the library - the one you throw"),
    lambda: board("prop_plank_wood_long", "Long Plank", 4.0, 0.30, 0.06),
    lambda: board("prop_plank_wood_narrow", "Batten", 2.4, 0.12, 0.035),
    lambda: board("prop_board_wood_thick", "Heavy Timber", 2.0, 0.40, 0.12, "wood",
                  notes="sawn beam stock - thick enough to build a deck out of"),
    lambda: board("prop_post_wood", "Timber Post", 2.5, 0.15, 0.15),
    lambda: board("prop_sheet_wood", "Plywood Sheet", 2.4, 1.2, 0.018, "wood",
                  notes="full sheet - the big flat one, for walls and ramps"),
    lambda: board("prop_sheet_wood_half", "Half Plywood Sheet", 1.2, 1.2, 0.018),
    sheet_metal,
    # --- steel sections --------------------------------------------------
    lambda: ibeam("prop_girder_metal_short", "Short Steel Girder", 2.0, 0.20, 0.20, 0.02, 0.016),
    lambda: ibeam("prop_girder_metal_long", "Long Steel Girder", 8.0, 0.24, 0.22, 0.024, 0.018),
    lambda: ibeam("prop_girder_metal_deep", "Deep Steel Girder", 4.0, 0.40, 0.26, 0.03, 0.02),
    lambda: box_section("prop_beam_box_metal", "Box Section", 3.0, 0.15, 0.008),
    lambda: box_section("prop_beam_box_metal_long", "Long Box Section", 6.0, 0.15, 0.008),
    lambda: angle_section("prop_angle_metal", "Steel Angle", 2.5, 0.12, 0.010),
    lambda: angle_section("prop_angle_metal_long", "Long Steel Angle", 5.0, 0.15, 0.012),
    lambda: channel_section("prop_channel_metal", "Steel Channel", 3.0, 0.18, 0.09, 0.009),
    concrete_beam,
    # --- pipe ------------------------------------------------------------
    lambda: pipe("prop_pipe_metal_short", "Short Steel Pipe", 0.16, 0.012, 1.0, "metal"),
    lambda: pipe("prop_pipe_metal", "Steel Pipe", 0.16, 0.012, 2.0, "metal"),
    lambda: pipe("prop_pipe_metal_long", "Long Steel Pipe", 0.16, 0.012, 4.0, "metal"),
    lambda: pipe("prop_pipe_metal_wide", "Large-Bore Pipe", 0.42, 0.016, 2.4, "metal",
                 notes="840 mm bore - big enough to crawl through, which is the point"),
    lambda: pipe("prop_pipe_plastic", "Plastic Pipe", 0.11, 0.008, 2.0, "plastic", "blue"),
    lambda: pipe("prop_pipe_plastic_long", "Long Plastic Pipe", 0.11, 0.008, 4.0, "plastic", "blue"),
    lambda: pipe("prop_pipe_concrete", "Concrete Culvert", 0.45, 0.09, 1.2, "concrete",
                 flanged=False, notes="precast culvert section, 720 mm bore"),
    lambda: _bent("prop_pipe_elbow_metal", "Pipe Elbow", 0.16, 0.012, 0.55, "metal",
                  [("x", 1), ("y", 1)], notes="90 deg elbow, collides as two cylinders"),
    lambda: _bent("prop_pipe_tee_metal", "Pipe Tee", 0.16, 0.012, 0.55, "metal",
                  [("x", 1), ("x", -1), ("y", 1)],
                  notes="T junction, collides as three cylinders"),
]

for fn in BUILD:
    fn()

P.summary("PROPS_STRUCTURAL")
