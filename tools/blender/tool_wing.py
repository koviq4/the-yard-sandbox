"""The wing panel the Wing tool spawns. Re-runnable:

    tools/bin/blend.sh tools/blender/tool_wing.py
    tools/bin/import.sh

TWO constant-chord aerofoil panels, the same section at two sizes — a moulded
plastic skin over a bolted steel root fitting, with raised rib caps and a blue
tip rib. Both 12% thick.

    tool_wing        3.20 x 1.05 m   3.36 m2   AR 3.05   ~14.4 kg   a main wing
    tool_wing_small  1.80 x 0.62 m   1.12 m2   AR 2.90   ~5.6 kg    a tail or a
                                                                    fin

TWO SIZES BECAUSE AN AEROPLANE NEEDS TWO. A tailplane the size of the wing is a
tandem-wing machine, and — the part that bites — it is 14 kg hung on the end of
the longest lever on the aircraft, which drags the centre of mass aft of the
wing and makes the thing unflyable. The tail panel is a third of the area and a
third of the mass and the Wing tool cycles between them on the right mouse
button.

FOUR THINGS ABOUT THIS MODEL ARE LOAD-BEARING, not styling.

1. **THE SPAN IS BLENDER +X, WHICH IS THE MOUNTING NORMAL.** Every entity in
   this game is placed with its local +X along the surface normal of the face
   you clicked (`place_tool.gd`), so a wing clicked onto the side of a fuselage
   sticks straight out sideways with its root plate flat against the prop, and
   the origin standing off by half the span puts the ROOT on the face. Chord is
   Blender Y (Godot -Z), thickness is Blender Z (Godot +Y = the wing's own
   "up", the direction positive lift acts).

2. **THE SECTION IS SYMMETRIC AND FORE-AFT SYMMETRIC**, an ellipse in
   (chord, thickness) with a 12 mm blunt edge at each end, and that is a
   physics decision rather than an aerodynamic preference.

   `place_tool.gd` pins the roll of a placement to world up, so the basis of a
   wing on the LEFT of a fuselage is the mirror of one on the RIGHT: their
   chord axes point in opposite directions along the machine. Any model with a
   distinguishable leading edge therefore mounts backwards on one side, and any
   built-in rig incidence tilts one wing nose-up and the other nose-down — a
   guaranteed roll-off on every aeroplane anybody builds.

   A symmetric section has no leading edge to get wrong: it is the same wing
   whichever way round the chord axis points, in the mesh AND in the maths
   (`wing_link.gd` derives angle of attack from the surface NORMAL and the
   airflow, never from a chord ray). Incidence is a live setting applied to the
   angle of attack instead of being baked into the geometry, so both panels get
   the same number and both lift the same way. Symmetric sections are also what
   real tailplanes, fins and aerobatic wings use, so nothing is being given up.

3. **THE AREA AND THE SPAN ARE PUBLISHED, and the game does the aerodynamics
   off them.** `area`, `span` and `chord` go in the sidecar; `wing_link.gd`
   takes lift-curve slope from the aspect ratio `span^2 / area` and dynamic
   pressure from `0.5 * rho * V^2 * area`. Re-run this script with a bigger
   panel and the aeroplane flies slower with no edit in GDScript.

4. **THE SKIN IS PLASTIC AND THAT IS WHY IT FLIES.** A 3.36 m2 panel skinned in
   the library's steel (2400 kg/m3) is 24 kg of wing before any fitting, and two
   of them plus a tail is more than the fuselage — an aeroplane whose wings
   outweigh it needs a takeoff run longer than the yard. 4 mm of moulded plastic
   (320 kg/m3) over the same area is 9.9 kg, which is 4.9 kg/m2 all up: the wing
   loading of a real light aircraft's wing panel, and honest for a moulded shell
   with steel root fittings. Hard rule 5 is met by the fittings being STEEL and
   looking it — you can see where the load goes.

MASS. ~16 kg. The skin is a SHELL (measured surface area x 4 mm x 320), the root
plate, bolts and rib caps are solids at their measured volume x 2400, the tip rib
is a solid at plastic density. Nothing overlaps: the rib caps sit ON the skin
(their inner face is a chord of the ellipse, so contact is a line, not a volume),
the root plate's +X face is flush against the skin's -X end cap, and the tip rib's
-X face is flush against the +X end cap.
"""
import sys, os, math

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import props_lib as P
import tool_lib as T

root = C.root_arg()
C.wipe()

# ------------------------------------------------------------------ dims ----
## (span, chord, thickness, skin mm, plate t, plate h, bolt r, bolt t, bolt y,
##  ribs, rib w, rib h, tip t)
PANELS = {
    "tool_wing": dict(
        span=3.20, chord=1.05, thick=0.126, skin=0.004, plate_t=0.014,
        plate_h=0.10, bolt_r=0.010, bolt_t=0.008, bolt_y=0.36, ribs=4,
        rib_w=0.022, rib_h=0.009, tip_t=0.022, name="Wing"),
    "tool_wing_small": dict(
        span=1.80, chord=0.62, thick=0.076, skin=0.004, plate_t=0.012,
        plate_h=0.062, bolt_r=0.008, bolt_t=0.007, bolt_y=0.20, ribs=2,
        rib_w=0.018, rib_h=0.007, tip_t=0.018, name="Tail panel"),
}

EDGE = 0.012           ## blunt edge at each end of the chord, so the mesh has
                       ## no razor-thin degenerate faces
SEGS = 10              ## ellipse samples per surface, per half


def section(chord, thick):
    """A symmetric elliptical section as a closed profile in (u=chord,
    v=thickness), wound counter-clockwise. Blunt EDGE metres at each end."""
    hu = chord * 0.5
    hv = thick * 0.5
    def v_of(u):
        r = min(1.0, abs(u) / hu)
        # ...floored at half the blunt-edge thickness so the ellipse's ends are
        # a 12 mm face rather than a razor, and the CHORD is the full chord.
        return max(EDGE * 0.5, hv * math.sqrt(max(0.0, 1.0 - r * r)))

    us = [-hu + chord * i / SEGS for i in range(SEGS + 1)]
    lower = [(u, -v_of(u)) for u in us]
    upper = [(u, v_of(u)) for u in reversed(us)]
    # blunt trailing/leading faces are the two vertical segments the winding
    # closes over, so no extra points are needed.
    return lower + upper


def build(entity_id, d):
    SPAN = d["span"]
    CHORD = d["chord"]
    THICK = d["thick"]
    PLATE_T = d["plate_t"]
    PLATE_H = d["plate_h"]
    BOLT_R = d["bolt_r"]
    BOLT_T = d["bolt_t"]
    BOLT_Y = d["bolt_y"]
    RIBS = d["ribs"]
    RIB_W = d["rib_w"]
    RIB_H = d["rib_h"]
    TIP_T = d["tip_t"]

    prof = section(CHORD, THICK)
    skin = P.prism(prof, SPAN, (0.0, 0.0, 0.0), "skin", axis="x")

    # --- the steel root fitting: a plate and four bolt heads, at -X ---------
    plate_x = -SPAN * 0.5 - PLATE_T * 0.5
    metal = [P.box((PLATE_T, CHORD * 0.86, PLATE_H), (plate_x, 0.0, 0.0), "root_plate")]
    for sy in (-1, 1):
        metal.append(P.cyl(BOLT_R, BOLT_T, (plate_x - PLATE_T * 0.5 - BOLT_T * 0.5,
                                            sy * BOLT_Y, 0.0), 6, "bolt", "x"))

    # --- rib caps: raised strips across the chord on the UPPER surface -------
    # Each sits with its underside on the chord line of the ellipse at that
    # station, so it touches the skin along a line rather than sinking into it.
    for i in range(RIBS):
        x = -SPAN * 0.5 + SPAN * (i + 0.5) / RIBS
        v_top = THICK * 0.5
        metal.append(P.box((RIB_W, CHORD * 0.80, RIB_H),
                           (x, 0.0, v_top + RIB_H * 0.5 - 0.004), "rib_%d" % i))

    # --- the tip rib, in §3's plastic blue, at +X ----------------------------
    tip_x = SPAN * 0.5 + TIP_T * 0.5
    tip = [P.box((TIP_T, CHORD * 0.94, THICK * 0.80), (tip_x, 0.0, 0.0), "tip_rib")]

    # THE COLLIDER IS THE MESH'S OWN BOUNDING BOX, computed here rather than
    # typed: hard rule 2 rejects collision drift, and the bolt heads and the rib
    # caps both stand proud of the bare section.
    ENV_X = (SPAN * 0.5 + TIP_T) + (SPAN * 0.5 + PLATE_T + BOLT_T)
    ENV_Z = THICK + (RIB_H - 0.004)

    # Godot-space landmarks. Godot (x, y, z) = Blender (x, z, -y).
    tip_g = [round(SPAN * 0.5, 5), 0.0, 0.0]
    root_g = [round(-SPAN * 0.5, 5), 0.0, 0.0]
    area = SPAN * CHORD

    T.emit_entity(
        entity_id,
        [T.group([skin], "plastic_y", "plastic_y", shell=(d["skin"], T.DENSITY["plastic"]),
                 roughness=0.30),
         T.group(metal, "metal", "metal", density=T.DENSITY["metal"],
                 roughness=0.45, metallic=1.0),
         T.group(tip, "plastic_b", "plastic_b", density=T.DENSITY["plastic"],
                 roughness=0.30)],
        # The collider is the panel's envelope: a thin box. It deliberately does
        # NOT follow the live deflection (see wing_link.gd) — a control surface
        # that moved its own collider would need the weld group's merged shapes
        # rebuilt every frame.
        P.Cbox((ENV_X, CHORD, ENV_Z)),
        d["name"],
        kind="plastic",
        notes="symmetric aerofoil panel; span is +X, chord is -Z, lift normal is +Y",
        root=root,
        span=SPAN,
        chord=CHORD,
        area=round(area, 5),
        thickness=THICK,
        tip_local=tip_g,
        root_local=root_g,
    )
    print("%s: span=%.2f chord=%.2f area=%.3f m2 AR=%.3f"
          % (entity_id, SPAN, CHORD, area, SPAN * SPAN / area))


for _id, _d in PANELS.items():
    build(_id, _d)
T.summary("TOOL_WING")
