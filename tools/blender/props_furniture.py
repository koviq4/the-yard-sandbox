"""Yard furniture — the props that make the buildings look occupied and give a
player something to barricade a doorway with. Independently re-runnable:

    tools/bin/blend.sh tools/blender/props_furniture.py
    tools/bin/import.sh

Furniture is the family most at risk of drifting into "nice model" territory, so
it is deliberately built to the same rules as the crates: flat palette colour,
one material, boxes and one cylinder, big chamfer-free forms readable in
silhouette from 20 m (ART_DIRECTION.md §1). No mouldings, no rounded edges, no
fabric folds — a chair here is a seat, four legs and a back, and that is the
correct amount of chair for a physics sandbox.

COLLISION: every piece here is a COMPOUND of boxes (plus one cylinder for the
stool top) rather than a single envelope box, because a table whose collider is
a solid 1.6 x 0.9 x 0.75 block is a table you cannot put anything under, and a
sandbox where you cannot slide a crate under a table is missing the point. The
`compound` shape kind was added to `scripts/props/prop_registry.gd` for this.
"""
import sys, os, math

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import props_lib as P

root = C.root_arg()
C.wipe()


def hollow_box(sx, sy, sz, wall, loc=(0.0, 0.0, 0.0), name="carcass"):
    """Closed sheet-steel carcass: an outer box with its inside removed, so the
    measured volume is the steel skin and a filing cabinet weighs like a filing
    cabinet rather than like a solid block of metal."""
    ob = P.box((sx, sy, sz), loc, name)
    bore = P.box((sx - wall * 2.0, sy - wall * 2.0, sz - wall * 2.0), loc, name + "_bore")
    P.boolean(ob, bore, "DIFFERENCE")
    return ob


# ------------------------------------------------------------------ chair ---
def chair():
    S, T = 0.45, 0.04          # seat span / thickness
    LEG, LH = 0.05, 0.40
    BH = 0.45                  # back post height above the seat
    hs = S * 0.5
    o = hs - LEG * 0.5
    parts = [P.box((S, S, T), (0.0, 0.0, LH + T * 0.5), "seat")]
    for sx in (-1, 1):
        for sy in (-1, 1):
            parts.append(P.box((LEG, LEG, LH), (sx * o, sy * o, LH * 0.5), "leg"))
    for sx in (-1, 1):
        parts.append(P.box((LEG, LEG, BH), (sx * o, o, LH + T + BH * 0.5), "post"))
    inner = (o - LEG * 0.5) * 2.0
    parts.append(P.box((inner, 0.035, 0.18), (0.0, o, LH + T + 0.26), "back_low"))
    parts.append(P.box((inner, 0.035, 0.10), (0.0, o, LH + T + 0.05), "back_high"))
    ob = P.join(parts, "prop_chair_wood")
    top = LH + T + BH
    cols = [P.Cbox((S, S, T), (0.0, 0.0, LH + T * 0.5)),
            P.Cbox((S, LEG + 0.035, BH), (0.0, o, LH + T + BH * 0.5))]
    for sx in (-1, 1):
        for sy in (-1, 1):
            cols.append(P.Cbox((LEG, LEG, LH), (sx * o, sy * o, LH * 0.5)))
    return P.emit(ob, "prop_chair_wood", "wood", cols, "Wooden Chair",
                  family="furniture",
                  notes="seat + 4 legs + slatted back; compound collider so you "
                        "can wedge things between the legs", root=root)


# ------------------------------------------------------------------ table ---
def table(prop_id, disp, lx, ly, h, top_t, leg, rail_h, kind, notes=""):
    """One generator for the table, the workbench and anything else with a top
    and four legs, so they all share proportions."""
    inset = leg * 0.5 + 0.04
    ox, oy = lx * 0.5 - inset, ly * 0.5 - inset
    leg_h = h - top_t
    parts = [P.box((lx, ly, top_t), (0.0, 0.0, leg_h + top_t * 0.5), "top")]
    for sx in (-1, 1):
        for sy in (-1, 1):
            parts.append(P.box((leg, leg, leg_h), (sx * ox, sy * oy, leg_h * 0.5), "leg"))
    if rail_h > 0.0:
        span_x = (ox - leg * 0.5) * 2.0
        span_y = (oy - leg * 0.5) * 2.0
        rz = leg_h - 0.06 - rail_h * 0.5
        for sy in (-1, 1):
            parts.append(P.box((span_x, 0.05, rail_h), (0.0, sy * oy, rz), "rail_x"))
        for sx in (-1, 1):
            parts.append(P.box((0.05, span_y, rail_h), (sx * ox, 0.0, rz), "rail_y"))
    ob = P.join(parts, prop_id)
    cols = [P.Cbox((lx, ly, top_t), (0.0, 0.0, leg_h + top_t * 0.5))]
    for sx in (-1, 1):
        for sy in (-1, 1):
            cols.append(P.Cbox((leg, leg, leg_h), (sx * ox, sy * oy, leg_h * 0.5)))
    return P.emit(ob, prop_id, kind, cols, disp, family="furniture",
                  notes=notes or "top + 4 legs + apron rails", root=root)


def workbench():
    lx, ly, h, top_t, leg = 1.8, 0.7, 0.90, 0.08, 0.10
    inset = leg * 0.5 + 0.04
    ox, oy = lx * 0.5 - inset, ly * 0.5 - inset
    leg_h = h - top_t
    parts = [P.box((lx, ly, top_t), (0.0, 0.0, leg_h + top_t * 0.5), "top")]
    for sx in (-1, 1):
        for sy in (-1, 1):
            parts.append(P.box((leg, leg, leg_h), (sx * ox, sy * oy, leg_h * 0.5), "leg"))
    parts.append(P.box(((ox - leg * 0.5) * 2.0, (oy - leg * 0.5) * 2.0, 0.03),
                       (0.0, 0.0, 0.22), "shelf"))
    ob = P.join(parts, "prop_workbench_wood")
    cols = [P.Cbox((lx, ly, top_t), (0.0, 0.0, leg_h + top_t * 0.5)),
            P.Cbox(((ox - leg * 0.5) * 2.0, (oy - leg * 0.5) * 2.0, 0.03), (0.0, 0.0, 0.22))]
    for sx in (-1, 1):
        for sy in (-1, 1):
            cols.append(P.Cbox((leg, leg, leg_h), (sx * ox, sy * oy, leg_h * 0.5)))
    return P.emit(ob, "prop_workbench_wood", "wood", cols, "Workbench",
                  family="furniture", notes="heavy timber top, lower shelf", root=root)


# ------------------------------------------------------------------- desk ---
def desk():
    lx, ly, h, top_t = 1.4, 0.7, 0.75, 0.025
    ped = (0.42, 0.62, h - top_t)
    px = lx * 0.5 - ped[0] * 0.5 - 0.02
    parts = [P.box((lx, ly, top_t), (0.0, 0.0, h - top_t * 0.5), "top"),
             hollow_box(ped[0], ped[1], ped[2], 0.008, (px, 0.0, ped[2] * 0.5), "pedestal"),
             P.box((0.02, ly - 0.06, h - top_t - 0.06),
                   (-lx * 0.5 + 0.02, 0.0, (h - top_t) * 0.5), "end_panel")]
    for i in range(3):
        parts.append(P.box((ped[0] - 0.04, 0.016, 0.18),
                           (px, -ped[1] * 0.5 - 0.008, 0.14 + i * 0.22), "drawer"))
    ob = P.join(parts, "prop_desk_metal")
    cols = [P.Cbox((lx, ly, top_t), (0.0, 0.0, h - top_t * 0.5)),
            P.Cbox((ped[0], ped[1] + 0.016, ped[2]), (px, 0.0, ped[2] * 0.5)),
            P.Cbox((0.02, ly - 0.06, h - top_t - 0.06), (-lx * 0.5 + 0.02, 0.0, (h - top_t) * 0.5))]
    return P.emit(ob, "prop_desk_metal", "metal", cols, "Steel Desk",
                  family="furniture",
                  notes="sheet-steel carcass pedestal one end, panel leg the other",
                  root=root)


# ------------------------------------------------------------------ shelf ---
def shelf():
    lx, ly, hz = 1.0, 0.40, 1.80
    up, sh = 0.04, 0.022
    ox, oy = lx * 0.5 - up * 0.5, ly * 0.5 - up * 0.5
    span_x = (ox - up * 0.5) * 2.0
    span_y = (oy - up * 0.5) * 2.0
    parts = []
    for sx in (-1, 1):
        for sy in (-1, 1):
            parts.append(P.box((up, up, hz), (sx * ox, sy * oy, hz * 0.5), "upright"))
    zs = [0.14, 0.62, 1.10, 1.62]
    for z in zs:
        parts.append(P.box((span_x, span_y, sh), (0.0, 0.0, z), "shelf"))
    ob = P.join(parts, "prop_shelf_metal")
    cols = [P.Cbox((up, ly, hz), (-ox, 0.0, hz * 0.5)),
            P.Cbox((up, ly, hz), (ox, 0.0, hz * 0.5))]
    for z in zs:
        cols.append(P.Cbox((span_x, span_y, sh), (0.0, 0.0, z)))
    return P.emit(ob, "prop_shelf_metal", "metal", cols, "Steel Shelving",
                  family="furniture",
                  notes="4 uprights, 4 shelves; each shelf is its own collider so "
                        "a crate can actually sit on one", root=root)


# ---------------------------------------------------------------- carcass ---
def cabinet():
    sx, sy, sz, wall = 0.9, 0.5, 1.30, 0.006
    plinth = 0.06
    body = hollow_box(sx, sy, sz - plinth, wall, (0.0, 0.0, plinth + (sz - plinth) * 0.5), "body")
    parts = [body, P.box((sx - 0.08, sy - 0.08, plinth), (0.0, 0.0, plinth * 0.5), "plinth")]
    for i in range(3):
        parts.append(P.box((sx - 0.06, 0.015, 0.34),
                           (0.0, -sy * 0.5 - 0.0075, plinth + 0.22 + i * 0.38), "front"))
    ob = P.join(parts, "prop_cabinet_metal")
    return P.emit(ob, "prop_cabinet_metal", "metal",
                  P.Cbox((sx, sy + 0.015, sz), (0.0, -0.0075, sz * 0.5)),
                  "Filing Cabinet", family="furniture",
                  notes="6 mm sheet carcass on a recessed plinth, 3 drawer fronts",
                  root=root)


def locker():
    sx, sy, sz, wall = 0.42, 0.50, 1.80, 0.006
    foot = 0.10
    body = hollow_box(sx, sy, sz - foot, wall, (0.0, 0.0, foot + (sz - foot) * 0.5), "body")
    parts = [body]
    for s in (-1, 1):
        parts.append(P.box((0.06, sy - 0.06, foot), (s * (sx * 0.5 - 0.05), 0.0, foot * 0.5), "foot"))
    parts.append(P.box((0.05, 0.015, 0.20), (0.12, -sy * 0.5 - 0.0075, 1.15), "handle"))
    for i in range(4):
        parts.append(P.box((sx - 0.14, 0.010, 0.02),
                           (0.0, -sy * 0.5 - 0.005, 1.52 + i * 0.06), "vent"))
    ob = P.join(parts, "prop_locker_metal")
    return P.emit(ob, "prop_locker_metal", "metal",
                  P.Cbox((sx, sy + 0.015, sz), (0.0, -0.0075, sz * 0.5)),
                  "Steel Locker", family="furniture",
                  notes="6 mm sheet carcass, louvred door, tall and tippy on purpose",
                  root=root)


# ------------------------------------------------------------------ bench ---
def bench():
    lx, ly, hz = 1.8, 0.45, 0.45
    seat_t, leg_t = 0.04, 0.06
    parts = []
    for i, y in enumerate((-0.155, 0.0, 0.155)):
        parts.append(P.box((lx, 0.13, seat_t), (0.0, y, hz - seat_t * 0.5), "slat"))
    for s in (-1, 1):
        parts.append(P.box((leg_t, ly, hz - seat_t), (s * (lx * 0.5 - leg_t * 0.5), 0.0,
                                                      (hz - seat_t) * 0.5), "leg_frame"))
    ob = P.join(parts, "prop_bench_wood")
    cols = [P.Cbox((lx, ly, seat_t), (0.0, 0.0, hz - seat_t * 0.5))]
    for s in (-1, 1):
        cols.append(P.Cbox((leg_t, ly, hz - seat_t),
                           (s * (lx * 0.5 - leg_t * 0.5), 0.0, (hz - seat_t) * 0.5)))
    return P.emit(ob, "prop_bench_wood", "wood", cols, "Wooden Bench",
                  family="furniture", notes="3 seat slats on two end frames", root=root)


def couch():
    lx, ly = 1.90, 0.85
    plinth_h, base_h, back_h = 0.08, 0.30, 0.34
    seat_z = plinth_h + base_h
    parts = [
        P.box((lx - 0.10, ly - 0.10, plinth_h), (0.0, 0.0, plinth_h * 0.5), "plinth"),
        hollow_box(lx, ly, base_h, 0.04, (0.0, 0.0, plinth_h + base_h * 0.5), "base"),
        P.box((lx, 0.18, back_h), (0.0, ly * 0.5 - 0.09, seat_z + back_h * 0.5), "back"),
    ]
    for s in (-1, 1):
        parts.append(P.box((0.18, ly - 0.18, 0.20),
                           (s * (lx * 0.5 - 0.09), -0.09, seat_z + 0.10), "arm"))
    ob = P.join(parts, "prop_couch_plastic")
    total = seat_z + back_h
    cols = [P.Cbox((lx, ly, base_h + plinth_h), (0.0, 0.0, (base_h + plinth_h) * 0.5)),
            P.Cbox((lx, 0.18, back_h), (0.0, ly * 0.5 - 0.09, seat_z + back_h * 0.5))]
    for s in (-1, 1):
        cols.append(P.Cbox((0.18, ly - 0.18, 0.20), (s * (lx * 0.5 - 0.09), -0.09, seat_z + 0.10)))
    return P.emit(ob, "prop_couch_plastic", "plastic", cols, "Couch Block",
                  family="furniture", tint="blue",
                  notes="moulded seat block - hollow base shell, so it is furniture-"
                        "heavy rather than solid-block heavy", root=root)


def stool():
    r, t, leg, lh = 0.19, 0.05, 0.05, 0.45
    parts = [P.cyl(r, t, (0.0, 0.0, lh + t * 0.5), 24, "top")]
    cols = [P.Ccyl(r, t, "z", (0.0, 0.0, lh + t * 0.5))]
    for i in range(3):
        a = i * (2.0 * math.pi / 3.0)
        x, y = 0.13 * math.cos(a), 0.13 * math.sin(a)
        parts.append(P.box((leg, leg, lh), (x, y, lh * 0.5), "leg"))
        cols.append(P.Cbox((leg, leg, lh), (x, y, lh * 0.5)))
    ob = P.join(parts, "prop_stool_wood")
    return P.emit(ob, "prop_stool_wood", "wood", cols, "Wooden Stool",
                  family="furniture", notes="round top, 3 legs", root=root)


BUILD = [
    chair,
    lambda: table("prop_table_wood", "Wooden Table", 1.6, 0.9, 0.75, 0.05, 0.08, 0.10, "wood"),
    lambda: table("prop_table_wood_small", "Small Table", 0.9, 0.9, 0.72, 0.04, 0.06, 0.08, "wood"),
    workbench,
    desk,
    shelf,
    cabinet,
    locker,
    bench,
    couch,
    stool,
]

for fn in BUILD:
    fn()

P.summary("PROPS_FURNITURE")
