"""Cart parts. Re-runnable:

    tools/bin/blend.sh tools/blender/props_vehicle.py
    tools/bin/import.sh

BRIEF.md's non-negotiable feel test asks for "a 4-wheel cart that drives with the
number keys", built with the game's own tools. These are the pieces that cart is
made of, and they are sized to fit each other rather than sized individually:

    prop_chassis_plate_metal   1.80 x 1.00 m deck, 119 kg
    prop_chassis_rail_metal    2.40 m channel; two of them make a ladder frame
    prop_axle_bar_metal        1.40 m between collars -> a 1.0 m track with
                               prop_wheel_hub_metal (0.64 m diameter) outboard
    prop_seat_block_plastic    0.50 m wide, sits on the deck with room either side
    prop_bumper_metal          1.40 m, matches the axle track

The wheel is the one prop in the library whose collision axis is NOT the obvious
one: it is authored lying on Blender +X so it rolls about X, and `Ccyl(r, w, "x")`
emits the 90 deg rotation that points Godot's Y-axis CylinderShape3D along it. A
wheel that collides about the wrong axis does not roll, it skids, and it is the
kind of bug that only shows up when somebody builds the cart.
"""
import sys, os, math

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import props_lib as P

root = C.root_arg()
C.wipe()


def chassis_plate(prop_id, disp, lx, ly):
    """Deck plate with turned-up long edges and four mounting bosses — the lips
    are what make it read as a chassis rather than as a sheet of metal, and they
    give the collider something to be."""
    t, lip, boss = 0.025, 0.040, 0.030
    parts = [P.box((lx, ly, t), (0.0, 0.0, 0.0), "plate")]
    for s in (-1, 1):
        parts.append(P.box((lx, 0.020, lip), (0.0, s * (ly * 0.5 - 0.010), t * 0.5 + lip * 0.5), "lip"))
    for sx in (-1, 1):
        for sy in (-1, 1):
            parts.append(P.box((0.12, 0.12, boss),
                               (sx * (lx * 0.5 - 0.18), sy * (ly * 0.5 - 0.14), t * 0.5 + boss * 0.5),
                               "boss"))
    ob = P.join(parts, prop_id)
    zt = t * 0.5 + lip
    zb = -t * 0.5
    return P.emit(ob, prop_id, "metal",
                  P.Cbox((lx, ly, zt - zb), (0.0, 0.0, (zt + zb) * 0.5)),
                  disp, family="vehicle",
                  notes="25 mm deck, folded edges, 4 mounting bosses", root=root)


def chassis_rail():
    """2.4 m C-channel with bolt-hole bosses. Two of these plus two axle bars is
    a ladder frame."""
    L, depth, width, wall = 2.4, 0.12, 0.08, 0.006
    hz, hy = depth * 0.5, width * 0.5
    prof = [(-hy, -hz), (hy, -hz), (hy, -hz + wall), (-hy + wall, -hz + wall),
            (-hy + wall, hz - wall), (hy, hz - wall), (hy, hz), (-hy, hz)]
    ob = P.prism(prof, L, name="prop_chassis_rail_metal", axis="x")
    return P.emit(ob, "prop_chassis_rail_metal", "metal",
                  P.Cbox((L, width, depth)), "Chassis Rail", family="vehicle",
                  notes="120 x 80 mm channel, 6 mm wall", root=root)


def axle(prop_id, disp, length, r=0.030, collar_at=0.60):
    """Solid rod lying along +X with two locating collars. The collars hug the
    rod exactly (ring inner radius == rod radius) so they touch without
    intersecting and the mass stays honest."""
    parts = [P.cyl(r, length, (0.0, 0.0, 0.0), 20, "rod", "x")]
    ca = min(collar_at, length * 0.5 - 0.03)
    for s in (-1, 1):
        parts.append(P.ring(r + 0.018, r, 0.05, (s * ca, 0.0, 0.0), 20, "collar", axis="x"))
    ob = P.join(parts, prop_id)
    return P.emit(ob, prop_id, "metal", P.Ccyl(r + 0.018, length, "x"), disp,
                  family="vehicle", notes="%.0f mm rod, collars at +-%.2f m"
                  % (r * 2000.0, ca), root=root)


def wheel(prop_id, disp, r, width, kind="metal", tint=None):
    """Rim band + web disc + hub boss, three disjoint annuli, rolling about
    Blender +X. Not a torus and not a solid disc: a wheel that weighs like a
    solid steel disc corners like one, and it should not."""
    v = 24
    rim_in = r * 0.82
    hub_r = r * 0.22
    web_t = min(0.05, width * 0.35)
    parts = [
        P.ring(r, rim_in, width, (0.0, 0.0, 0.0), v, "rim", axis="x"),
        P.ring(rim_in, hub_r, web_t, (0.0, 0.0, 0.0), v, "web", axis="x"),
        P.cyl(hub_r, width, (0.0, 0.0, 0.0), v, "hub", "x"),
    ]
    ob = P.join(parts, prop_id)
    return P.emit(ob, prop_id, kind, P.Ccyl(r, width, "x"), disp, family="vehicle",
                  tint=tint,
                  notes="%.0f mm wheel, rolls about local X" % (r * 2000.0), root=root)


def seat_block():
    """Moulded seat on a pedestal — the thing that makes a plank on wheels a
    vehicle.

    The pedestal is 0.34 m square rather than the 0.22 it started as: at 0.22 the
    0.50 x 0.48 cushion made the whole thing top-heavy enough that it tipped onto
    its side every time it was dropped (measured, props_library_c). A seat you
    cannot stand on the floor is a seat nobody bolts to a chassis."""
    ped = (0.34, 0.34, 0.28)
    cushion = (0.50, 0.48, 0.12)
    back = (0.50, 0.10, 0.42)
    parts = [
        P.box(ped, (0.0, 0.0, ped[2] * 0.5), "pedestal"),
        P.box(cushion, (0.0, 0.0, ped[2] + cushion[2] * 0.5), "cushion"),
        P.box(back, (0.0, cushion[1] * 0.5 - back[1] * 0.5,
                     ped[2] + cushion[2] + back[2] * 0.5), "back"),
    ]
    ob = P.join(parts, "prop_seat_block_plastic")
    cols = [P.Cbox(ped, (0.0, 0.0, ped[2] * 0.5)),
            P.Cbox(cushion, (0.0, 0.0, ped[2] + cushion[2] * 0.5)),
            P.Cbox(back, (0.0, cushion[1] * 0.5 - back[1] * 0.5,
                          ped[2] + cushion[2] + back[2] * 0.5))]
    return P.emit(ob, "prop_seat_block_plastic", "plastic", cols, "Seat Block",
                  family="vehicle", tint="red",
                  notes="pedestal + cushion + back, 3 box colliders", root=root)


def bumper():
    """C-section bar on two stand-offs, 1.4 m to match the axle track."""
    L, depth, width, wall = 1.4, 0.20, 0.10, 0.008
    hz, hy = depth * 0.5, width * 0.5
    prof = [(-hy, -hz), (hy, -hz), (hy, -hz + wall), (-hy + wall, -hz + wall),
            (-hy + wall, hz - wall), (hy, hz - wall), (hy, hz), (-hy, hz)]
    bar = P.prism(prof, L, (0.0, 0.0, 0.0), "bar", axis="x")
    parts = [bar]
    for s in (-1, 1):
        parts.append(P.box((0.10, 0.14, 0.10), (s * 0.45, hy + 0.07, 0.0), "standoff"))
    ob = P.join(parts, "prop_bumper_metal")
    cols = [P.Cbox((L, width, depth), (0.0, 0.0, 0.0))]
    for s in (-1, 1):
        cols.append(P.Cbox((0.10, 0.14, 0.10), (s * 0.45, hy + 0.07, 0.0)))
    return P.emit(ob, "prop_bumper_metal", "metal", cols, "Bumper Bar",
                  family="vehicle", notes="200 x 100 mm channel + 2 stand-offs",
                  root=root)


BUILD = [
    lambda: chassis_plate("prop_chassis_plate_metal", "Chassis Plate", 1.80, 1.00),
    lambda: chassis_plate("prop_chassis_plate_metal_small", "Small Chassis Plate", 1.20, 0.80),
    chassis_rail,
    lambda: axle("prop_axle_bar_metal", "Axle Bar", 1.40),
    lambda: axle("prop_axle_bar_metal_short", "Short Axle Bar", 0.90, 0.028, 0.38),
    lambda: wheel("prop_wheel_hub_metal", "Wheel Hub", 0.32, 0.16),
    lambda: wheel("prop_wheel_hub_metal_small", "Small Wheel Hub", 0.20, 0.12),
    seat_block,
    bumper,
]

for fn in BUILD:
    fn()

P.summary("PROPS_VEHICLE")
