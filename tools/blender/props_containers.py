"""Crates, totes, a pallet and the barrel family. Independently re-runnable:

    tools/bin/blend.sh tools/blender/props_containers.py
    tools/bin/import.sh

Everything here is a CONTAINER, so everything here is HOLLOW, and the measured
volume says so: a 1.5 m wooden crate is a batten frame plus 25 mm boards, not a
1.5 m cube of timber, and it weighs 168 kg instead of 1620 kg. That is the whole
reason `props_lib.emit()` measures the mesh instead of the bounding box.

Silhouette discipline (ART_DIRECTION.md §1, "props look mass-produced, like they
came off the same warehouse shelf"): every crate is the same batten-and-panel
construction at four sizes, and every drum is the same shell-and-hoop
construction at four sizes. Variety comes from proportion and material, never
from a new visual language per prop.
"""
import sys, os, math

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import props_lib as P

root = C.root_arg()
C.wipe()


# ------------------------------------------------------------------ crates --
def crate(prop_id, disp, sx, sy, sz, batten, panel, kind, tint=None, notes=""):
    """The house crate: 12 edge battens + 6 RECESSED face panels, hollow.

    Parts only ever TOUCH — the panels stop exactly where the battens start and
    the short battens stop exactly where the long ones start — so the summed
    signed volume is the real volume of the timber.

    THE PANELS SIT ON THE INSIDE OF THE BATTEN FRAME, NOT FLUSH WITH IT, and
    that is the whole point of the batten frame. Every crate in this library
    shipped with its boards flush with its battens, which makes a perfectly
    smooth cube: twelve battens of real geometry that a player could never see,
    on the prop they hold up to their face more than any other. A §9 review
    named it — "corner battens on crates... silhouette that survives at 20 m" —
    and pointed at the pallet and the wheel as the two props in the library that
    already read well, both of which have relief.

    A recess is the ONE way to add that relief for free. The panel is the same
    box it always was, only translated inward by (batten - panel) metres, so:
      * the summed volume, and therefore the MASS, is unchanged to the gramme
        (a 1 m wooden crate is 74.834 kg before and after);
      * the bounding box is unchanged, because the battens always defined it,
        so every sidecar size, every collider and every stacking result stands;
      * and the sun, at 55 degrees, now lays a real shadow down every panel.
    """
    hx, hy, hz = sx * 0.5, sy * 0.5, sz * 0.5
    b = batten
    parts = []
    # 4 battens along X, full length
    for sy_ in (-1, 1):
        for sz_ in (-1, 1):
            parts.append(P.box((sx, b, b), (0.0, sy_ * (hy - b * 0.5), sz_ * (hz - b * 0.5)), "bx"))
    # 4 along Y and 4 along Z, shortened so they only butt against the X battens
    for sx_ in (-1, 1):
        for sz_ in (-1, 1):
            parts.append(P.box((b, sy - b * 2.0, b), (sx_ * (hx - b * 0.5), 0.0, sz_ * (hz - b * 0.5)), "by"))
    for sx_ in (-1, 1):
        for sy_ in (-1, 1):
            parts.append(P.box((b, b, sz - b * 2.0), (sx_ * (hx - b * 0.5), sy_ * (hy - b * 0.5), 0.0), "bz"))
    # 6 face panels, RECESSED to the inner face of the batten frame. `po` is
    # the panel's centre offset; the outer face of the board therefore sits
    # (b - panel) metres proud-side-down of the frame's outer face, which is the
    # recess depth. Translation only: same box, same volume, same mass.
    po = b - panel * 0.5
    for s in (-1, 1):
        parts.append(P.box((panel, sy - b * 2.0, sz - b * 2.0), (s * (hx - po), 0.0, 0.0), "px"))
        parts.append(P.box((sx - b * 2.0, panel, sz - b * 2.0), (0.0, s * (hy - po), 0.0), "py"))
        parts.append(P.box((sx - b * 2.0, sy - b * 2.0, panel), (0.0, 0.0, s * (hz - po)), "pz"))
    ob = P.join(parts, prop_id)
    return P.emit(ob, prop_id, kind, P.Cbox((sx, sy, sz)), disp, family="crate",
                  notes=notes or ("hollow batten-and-panel crate, %.0f mm battens / "
                  "%.0f mm boards recessed %.0f mm"
                  % (batten * 1000.0, panel * 1000.0, (batten - panel) * 1000.0)),
                  tint=tint, root=root)


def ribbed_crate(prop_id, disp, sx, sy, sz, kind, tint=None):
    """The steel version of the same crate: a welded angle frame with flat
    panels and three swaged ribs down each long side. Same silhouette as the
    wooden crates on purpose — it must read as the metal one off the same
    shelf, not as a different family."""
    hx, hy, hz = sx * 0.5, sy * 0.5, sz * 0.5
    b, t = 0.05, 0.010
    parts = []
    for sy_ in (-1, 1):
        for sz_ in (-1, 1):
            parts.append(P.box((sx, b, b), (0.0, sy_ * (hy - b * 0.5), sz_ * (hz - b * 0.5)), "bx"))
    for sx_ in (-1, 1):
        for sz_ in (-1, 1):
            parts.append(P.box((b, sy - b * 2.0, b), (sx_ * (hx - b * 0.5), 0.0, sz_ * (hz - b * 0.5)), "by"))
    for sx_ in (-1, 1):
        for sy_ in (-1, 1):
            parts.append(P.box((b, b, sz - b * 2.0), (sx_ * (hx - b * 0.5), sy_ * (hy - b * 0.5), 0.0), "bz"))
    # RECESSED, exactly as the wooden crate's boards are and for the same
    # reason: a 10 mm panel flush with a 50 mm angle frame is a smooth cube, and
    # the swaged ribs standing on it were invisible. Translation only, so the
    # mass is unchanged (a 1 m steel crate is 222.717 kg before and after).
    po = b - t * 0.5
    for s in (-1, 1):
        parts.append(P.box((t, sy - b * 2.0, sz - b * 2.0), (s * (hx - po), 0.0, 0.0), "px"))
        parts.append(P.box((sx - b * 2.0, t, sz - b * 2.0), (0.0, s * (hy - po), 0.0), "py"))
        parts.append(P.box((sx - b * 2.0, sy - b * 2.0, t), (0.0, 0.0, s * (hz - po)), "pz"))
    # swaged ribs: they sit ON the panel face, in the recess the frame leaves,
    # so they touch the panel and nothing else. 30 mm of rib on a panel now
    # 40 mm down inside the frame still stands 10 mm clear of it, so the
    # bounding box is still the frame's.
    rib = 0.03
    for s in (-1, 1):
        for k in (-1, 0, 1):
            z = k * (sz - b * 2.0) / 3.0
            parts.append(P.box((sx - b * 2.0, rib, 0.05),
                               (0.0, s * (hy - b + t + rib * 0.5), z), "rib_y"))
            parts.append(P.box((rib, sy - b * 2.0, 0.05),
                               (s * (hx - b + t + rib * 0.5), 0.0, z), "rib_x"))
    ob = P.join(parts, prop_id)
    return P.emit(ob, prop_id, kind, P.Cbox((sx, sy, sz)), disp, family="crate",
                  notes="welded angle frame, 10 mm panels, swaged side ribs",
                  tint=tint, root=root)


def tote(prop_id, disp, sx, sy, sz, wall, tint):
    """Open-topped stacking bin: tapered walls, a rim lip and a foot ring, so a
    stack of them reads as a stack rather than as one block."""
    hx, hy, hz = sx * 0.5, sy * 0.5, sz * 0.5
    parts = [P.box((sx, sy, wall), (0.0, 0.0, -hz + wall * 0.5), "floor")]
    wall_h = sz - wall
    for s in (-1, 1):
        parts.append(P.box((wall, sy, wall_h), (s * (hx - wall * 0.5), 0.0, -hz + wall + wall_h * 0.5), "wx"))
        parts.append(P.box((sx - wall * 2.0, wall, wall_h), (0.0, s * (hy - wall * 0.5), -hz + wall + wall_h * 0.5), "wy"))
    # rim lip: a flat collar sitting on top of the wall tops, overhanging outward
    lip = 0.022
    parts.append(P.box((sx + 0.04, sy + 0.04, lip), (0.0, 0.0, hz + lip * 0.5), "lip_o"))
    # four feet, under the floor, so a tote sits proud of what it stands on
    for sx_ in (-1, 1):
        for sy_ in (-1, 1):
            parts.append(P.box((0.10, 0.10, 0.03),
                               (sx_ * (hx - 0.07), sy_ * (hy - 0.07), -hz - 0.015), "foot"))
    ob = P.join(parts, prop_id)
    total_z = sz + lip + 0.03
    return P.emit(ob, prop_id, "plastic",
                  P.Cbox((sx + 0.04, sy + 0.04, total_z), (0.0, 0.0, (lip - 0.03) * 0.5)),
                  disp, family="crate",
                  notes="open-topped stacking bin, %.0f mm wall, rim lip + feet" % (wall * 1000.0),
                  tint=tint, root=root)


def pallet():
    """1.2 x 0.8 m stringer pallet. Three bearers, seven top deck boards, three
    bottom boards — the single most useful thing in a sandbox, because
    everything else in this file stacks on it."""
    parts = []
    bearer_h, deck_t, bot_t = 0.09, 0.022, 0.022
    z_bot = bot_t * 0.5
    z_bearer = bot_t + bearer_h * 0.5
    z_deck = bot_t + bearer_h + deck_t * 0.5
    for y in (-0.35, 0.0, 0.35):
        parts.append(P.box((1.2, 0.10, bearer_h), (0.0, y, z_bearer), "bearer"))
    for x in (-0.55, 0.0, 0.55):
        parts.append(P.box((0.10, 0.8, bot_t), (x, 0.0, z_bot), "bottom"))
    for i in range(7):
        x = -0.55 + i * (1.1 / 6.0)
        parts.append(P.box((0.10, 0.8, deck_t), (x, 0.0, z_deck), "deck"))
    ob = P.join(parts, "prop_pallet_wood")
    h = bot_t + bearer_h + deck_t
    return P.emit(ob, "prop_pallet_wood", "wood",
                  P.Cbox((1.2, 0.8, h), (0.0, 0.0, h * 0.5)),
                  "Wooden Pallet", family="crate",
                  notes="3 bearers / 7 deck boards / 3 bottom boards", root=root)


# ----------------------------------------------------------------- barrels --
## THE MINIMUM HEIGHT/DIAMETER RATIO FOR AN UPRIGHT DRUM. Measured, not chosen.
##
## Godot 4.7's CylinderShape3D leaves a resting body with a permanent contact
## wobble, and the wobble's size depends on the cylinder's proportions. If it
## lands above Godot's angular sleep threshold (8 deg/s = 0.140 rad/s) the body
## NEVER sleeps and the wobble walks it across the floor at ~5 mm/s, forever —
## which is also the wave-1 "one restless prop keeps the whole contact island
## awake" failure. A BoxShape3D in the same place reports |w| = 0.000 exactly,
## so this is specific to the cylinder shape, and neither angular_damp (tried at
## 3.0: no effect at all) nor contact margin touches it.
##
## Measured on the plaza with tests/scenarios/props_barrel_probe.gd, resting
## |w| in rad/s against the 0.140 threshold:
##
##   r 0.36  h 0.55  (h/2r 0.76)   |w| 0.240   creeps 30 mm / 5 s
##   r 0.36  h 0.72  (h/2r 1.00)   |w| 0.152   creeps  6 mm / 5 s
##   r 0.36  h 0.749 (h/2r 1.04)   |w| 0.140   creeps  8 mm / 6 s
##   r 0.36  h 0.778 (h/2r 1.08)   |w| 0.129   ASLEEP, 0.00000 m
##   r 0.36  h 0.864 (h/2r 1.20)   |w| 0.098   ASLEEP, 0.00000 m
##   r 0.29  h 0.88  (h/2r 1.52)   |w| 0.091   ASLEEP, 0.00000 m
##   r 0.20  h 0.48  (h/2r 1.20)   |w| 0.177   creeps 10 mm / 6 s
##   r 0.18  h 0.55  (h/2r 1.53)   |w| 0.121   ASLEEP, 0.00000 m
##
## The ratio alone does not decide it — a SMALL cylinder wobbles harder at the
## same ratio, because the wobble is a roughly fixed linear slop and |w| ~ v/r,
## and so does a LOW-FRICTION one. Measured on the two shipped squat drums with
## their real materials and masses (resting |w| against the 0.140 threshold):
##
##   plastic (friction 0.48)  r0.36 h0.83  h/2r 1.15   |w| 0.109   22% margin
##   metal   (friction 0.38)  r0.35 h0.83  h/2r 1.19   |w| 0.139    1% margin
##   metal   (friction 0.38)  r0.35 h0.95  h/2r 1.36   |w| 0.101   28% margin
##
## The middle row is why the floor is per-kind. At 1% of margin the steel drum
## parks in a bare-plaza probe and then creeps 22 mm/s on the contact sheet where
## a neighbour nudges it: the marginal case is a coin flip, not a pass.
MIN_ASPECT = {"plastic": 1.15, "wood": 1.30, "concrete": 1.30, "metal": 1.30}
MIN_RH = 0.15


## THE ROLLED RIM (the chime), as a multiple of the hoop's own width. A drum's
## chime is the rolled-over seam that joins the head to the body: it is the
## widest band on the drum, it is what the drum rests and rolls on, and it is
## the feature that ends the cylinder instead of letting it stop dead.
##
## IT IS THE PROUDEST BAND ON THE DRUM, which is what a chime is and what makes
## it worth building. The first version of this was flush with the hoops so that
## the bounding box would not move at all, and it was measured: at 20 m it
## changed the drum's silhouette by ONE PERCENT, because a rim at the hoops'
## radius adds nothing to the outline and a drum stood on its end shows its rim
## only at the very top and bottom edges. A rolled rim is an OUTLINE feature;
## building one that does not reach the outline is building nothing.
##
## At 1.8x the hoop's radius it stands 32 mm out of a 290 mm drum. THE COLLIDER
## IS UNCHANGED — still `Ccyl(r, h)` on the drum BODY — so no contact, no
## stack and no sleep result moves; this is the same discipline the hoops and
## the pipe flanges already keep, where the collider sits on the body and not on
## the widest part of the mesh. The bounding box grows by the bead and the mass
## grows by the steel in it, and `emit()` measures both.
RIM_R_FACTOR = 1.8
RIM_W_FACTOR = 1.2


## HOW MANY BANDS A DRUM CARRIES, AND WHY PLASTIC CARRIES MORE THAN STEEL.
##
## A steel drum's bands are ROLLING HOOPS — they are there to be rolled on, so
## there are two or three of them and no more. A poly drum's bands are MOULDED:
## the tool has them, they cost nothing to make, and a real yard drum has a set
## of them up its wall. §5 asks this family for "a molded seam line" and the
## library was reading it as one line.
##
## THE COUNT WAS MEASURED, not chosen. `prop_surface` section A holds a lit face
## at 1.7 m against the plaza's own sd of 8.28, and with the crosshair masked out
## of the frame (see that file's section A) the plastic drum was the weakest of
## §5's four kinds: **sd 7.94 at 1600 x 900**. The last-reds wave had already
## taken the MATERIAL as far as it goes — 1.6x the value field, 2.5x the relief —
## and solved the quadrature that says the rest cannot come from a texture: to
## clear 8.28 by albedo alone the field would need a 60% swing across a drum
## wall, which is a mottled drum, not a moulded one.
##
## So the rest is geometry, and the geometry is ribs. Measured in one launch,
## same rect, same pose, same sun, HUD down, at 1600 x 900:
##
##     2 ribs (shipped)   sd  7.94    86 colours   <- misses the 8.28 bar
##     4 ribs             sd  9.07    98
##     6 ribs             sd  9.80   112
##     4 ribs, 22 mm      sd 10.27   117
##
## FOUR is what ships: it clears the bar by 9.5% with the smallest mass change of
## the three that clear it, and a band every 0.18 m of an 0.9 m drum wall still
## reads as a moulded drum rather than as corduroy. The rib radius is untouched,
## so the RIM is still the proudest band on the drum and the bounding box, the
## sidecar `size`, the `half_height` and the `Ccyl` collider are all exactly what
## they were. The mass is not — `emit()` measures the real mesh.
PLASTIC_RIBS = 4
STEEL_HOOPS = 3


def drum(prop_id, disp, r, h, wall, kind, hoops=2, hoop_w=0.035, hoop_r=0.015,
         tint=None, open_top=False, collar=False, notes=""):
    """The house drum: a sealed (or open-topped) shell with a ROLLED RIM at each
    end and rolling hoops between them.

    The rim and the hoops are rings whose INNER radius is exactly the shell's
    outer radius, so they hug it without intersecting it and the volume stays
    exact. §5 asks barrels for "a molded seam line" — the hoops are it — and a
    §9 review asked for "a rolled rim plus two hoops", which is what a drum
    actually has and what lets one read as a drum at range with no texture on
    it: four bands across the silhouette instead of two, and two of them ending
    the form rather than decorating it.
    """
    aspect = h / (2.0 * r)
    floor_ = MIN_ASPECT[kind]
    if aspect < floor_ or r * h < MIN_RH:
        raise ValueError(
            "%s is r=%.3f h=%.3f: h/2r=%.2f (min %.2f for %s), r*h=%.3f (min %.3f). "
            "A cylinder collider this stubby never sleeps in Godot 4.7 - see the "
            "measured table above MIN_ASPECT." % (prop_id, r, h, aspect,
                                                  floor_, kind, r * h, MIN_RH))
    shell = P.cyl(r, h, verts=32, name="shell")
    if open_top:
        cav = P.cyl(r - wall, h, loc=(0.0, 0.0, wall), verts=32, name="cav")
    else:
        cav = P.cyl(r - wall, h - wall * 2.0, verts=32, name="cav")
    P.boolean(shell, cav, "DIFFERENCE")
    parts = [shell]
    if hoops == 2:
        zs = (-h * 0.28, h * 0.28)
    elif hoops == 3:
        zs = (-h * 0.33, 0.0, h * 0.33)
    elif hoops == 4:
        zs = (-h * 0.30, -h * 0.10, h * 0.10, h * 0.30)
    else:
        zs = ()
    for z in zs:
        parts.append(P.ring(r + hoop_r, r, hoop_w, (0.0, 0.0, z), 32, "hoop"))
    # the rolled rim at each end, flush with the head, wider than a hoop and
    # exactly as proud, so the bounding box and the collider do not move
    rim_w = hoop_w * RIM_W_FACTOR
    rim_r = hoop_r * RIM_R_FACTOR
    for s_ in (-1, 1):
        parts.append(P.ring(r + rim_r, r, rim_w,
                            (0.0, 0.0, s_ * (h * 0.5 - rim_w * 0.5)), 32, "rim"))
    if collar:
        # a raised filler collar + bung boss on the lid: reads as "sealed,
        # pressurised, do not hit with a crate"
        parts.append(P.ring(r * 0.55, r * 0.42, 0.05, (0.0, 0.0, h * 0.5 + 0.025), 24, "collar"))
        parts.append(P.cyl(0.05, 0.05, (r * 0.62, 0.0, h * 0.5 + 0.025), 16, "bung"))
    ob = P.join(parts, prop_id)
    return P.emit(ob, prop_id, kind, P.Ccyl(r, h, "z"), disp, family="barrel",
                  notes=notes or "%.0f mm shell, rolled rim both ends, %d rolling "
                  "hoops%s" % (wall * 1000.0, hoops, ", open top" if open_top else ""),
                  tint=tint, root=root)


BUILD = [
    # --- crates ---------------------------------------------------------
    lambda: crate("prop_crate_wood_small", "Small Wooden Crate",
                  0.5, 0.5, 0.5, 0.04, 0.018, "wood"),
    lambda: crate("prop_crate_wood_large", "Large Wooden Crate",
                  1.5, 1.5, 1.5, 0.08, 0.032, "wood"),
    lambda: crate("prop_crate_wood_long", "Long Wooden Crate",
                  1.8, 0.8, 0.8, 0.07, 0.025, "wood"),
    lambda: crate("prop_crate_wood_flat", "Flat Wooden Crate",
                  1.2, 1.2, 0.45, 0.06, 0.022, "wood"),
    lambda: ribbed_crate("prop_crate_metal", "Steel Crate", 1.0, 1.0, 1.0, "metal"),
    lambda: ribbed_crate("prop_crate_metal_long", "Long Steel Crate",
                         1.8, 0.9, 0.9, "metal"),
    lambda: tote("prop_tote_plastic", "Plastic Tote", 0.8, 0.6, 0.42, 0.02, "blue"),
    lambda: tote("prop_tote_plastic_small", "Small Plastic Tote",
                 0.5, 0.36, 0.28, 0.016, "yellow"),
    pallet,
    # --- barrels --------------------------------------------------------
    lambda: drum("prop_barrel_plastic_blue", "Blue Plastic Barrel",
                 0.30, 0.90, 0.02, "plastic", PLASTIC_RIBS, 0.035, 0.015, "blue"),
    lambda: drum("prop_barrel_plastic_squat", "Squat Plastic Barrel",
                 0.36, 0.83, 0.02, "plastic", PLASTIC_RIBS, 0.04, 0.016, "yellow",
                 notes="the stubby one: 750 mm across and only 830 tall against "
                       "the standard drum's 630 x 900. Not squatter than that - "
                       "see MIN_ASPECT"),
    lambda: drum("prop_barrel_plastic_open", "Open Plastic Drum",
                 0.30, 0.80, 0.022, "plastic", PLASTIC_RIBS, 0.035, 0.015, "red", open_top=True),
    lambda: drum("prop_barrel_plastic_small", "Small Plastic Drum",
                 0.22, 0.70, 0.016, "plastic", PLASTIC_RIBS, 0.028, 0.012, "yellow"),
    lambda: drum("prop_barrel_metal", "Steel Drum",
                 0.29, 0.88, 0.012, "metal", 3, 0.04, 0.018),
    # NOT "squat": steel's lower friction leaves a 0.83 m drum sitting on the
    # sleep threshold (see MIN_ASPECT). 0.95 m is the shortest one that parks
    # with real margin, so the steel variant is the WIDE drum and the plastic one
    # is the squat drum.
    lambda: drum("prop_barrel_metal_wide", "Wide Steel Drum",
                 0.35, 0.95, 0.012, "metal", 3, 0.045, 0.018),
    lambda: drum("prop_barrel_explosive", "Sealed Pressure Drum",
                 0.30, 0.92, 0.014, "metal", 3, 0.045, 0.02, "red", collar=True,
                 notes="painted steel pressure drum - filler collar + bung boss "
                       "on the lid; the 'do not shoot this' one for the entities wave"),
]

for fn in BUILD:
    fn()

P.summary("PROPS_CONTAINERS")
