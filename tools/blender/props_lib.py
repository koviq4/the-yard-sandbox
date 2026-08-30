"""Shared mesh + export helpers for every `props_*.py` family script.

This file builds nothing on its own. It is the toolbox the family scripts
(`props_containers.py`, `props_structural.py`, `props_furniture.py`,
`props_road.py`, `props_shapes.py`, `props_vehicle.py`, `props_core.py`) all
import so that sixty-odd props come off the same warehouse shelf
(ART_DIRECTION.md §1) instead of being sixty unrelated objects.

WHAT THIS FILE GUARANTEES, so no family script has to remember it
-----------------------------------------------------------------
1. **1 Blender unit = 1 metre, Z-up while authoring**; `C.export_gltf()` flips
   to glTF's Y-up / -Z-forward on the way out. Author everything Z-up.
2. **Origin = bounding-box centre**, matching the convention props_core.py set
   in wave 1. `half_height` in the sidecar tells a caller how far the origin
   sits above a resting surface.
3. **MASS IS NEVER INVENTED.** `emit()` measures the *real* watertight mesh
   volume with `bmesh.calc_volume()` and multiplies by `C.DENSITY[kind]`.
   That is why every builder below either lays parts out so their solids only
   ever TOUCH, or fuses them with an EXACT boolean union: both give an honest
   signed volume. A prop assembled from overlapping boxes would double-count
   the overlap and lie about its weight (hard rule 5).
4. **Collision is authored in BLENDER space and converted here.** A family
   script says `Ccyl(0.16, 2.0, "x")` — "a cylinder lying along Blender +X" —
   and this file turns that into the Godot-space `{shape, radius, height, rot,
   offset}` the registry consumes, including the origin shift that centring
   the mesh introduced. Getting that conversion wrong once, by hand, in fifty
   props is how a pipe ends up colliding as a box.
5. **One material per prop.** Godot hangs the shared `mat_prop_<kind>.tres` on
   the whole MeshInstance3D as a `material_override` (§9), which overrides
   *every* surface — so a two-tone prop is not expressible without breaking the
   shared-material rule. Colour variety comes from the four material kinds plus
   §3's three plastic hues via the sidecar's `tint`, never from a second
   material slot.

Blender axes -> Godot axes (what `export_yup` does): (x, y, z) -> (x, z, -y).
"""
import sys, os, math, json

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import bpy
import bmesh
import mathutils

OUT_DIR = "assets/props"

## §3's plastic hues. A tinted prop still points at the ONE shared material for
## its kind; the registry derives the tinted variant once and shares that too.
TINT = {
    "red":    C.PALETTE["plastic_r"],   # #c94f3d
    "blue":   C.PALETTE["plastic_b"],   # #3d6ec9
    "yellow": C.PALETTE["plastic_y"],   # #d9b83a
}

## §9: "props ≤ 3k tris — these spawn by the hundred."
TRI_BUDGET = 3000

_MANIFEST = []


# ------------------------------------------------------------------ scene ---
def select_only(objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]


def clear_scene():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)


# ---------------------------------------------------------------- shapes ----
def box(size, loc=(0.0, 0.0, 0.0), name="box"):
    """Axis-aligned cuboid. `size` is the full extent in Blender XYZ metres."""
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = (size[0], size[1], size[2])
    select_only([ob])
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return ob


def cyl(radius, depth, loc=(0.0, 0.0, 0.0), verts=24, name="cyl", axis="z"):
    """Solid cylinder. `axis` is the Blender axis its length runs along."""
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth,
                                        vertices=verts, location=(0.0, 0.0, 0.0))
    ob = bpy.context.active_object
    ob.name = name
    if axis == "x":
        ob.rotation_euler = (0.0, math.radians(90.0), 0.0)
    elif axis == "y":
        ob.rotation_euler = (math.radians(90.0), 0.0, 0.0)
    select_only([ob])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    ob.location = loc
    return ob


def tube(r_out, wall, depth, loc=(0.0, 0.0, 0.0), verts=24, name="tube", axis="z"):
    """Open-ended pipe wall: an annular extrusion, built as a real difference so
    the measured volume is the wall only."""
    outer = cyl(r_out, depth, loc, verts, name, axis)
    bore = cyl(r_out - wall, depth + 0.02, loc, verts, name + "_bore", axis)
    boolean(outer, bore, "DIFFERENCE")
    return outer


def ring(r_out, r_in, depth, loc=(0.0, 0.0, 0.0), verts=24, name="ring", axis="z"):
    """A collar. Give `r_in` exactly the radius of the part it hugs and the two
    solids touch without intersecting, which keeps the summed volume honest."""
    return tube(r_out, r_out - r_in, depth, loc, verts, name, axis)


def cone(r1, r2, depth, loc=(0.0, 0.0, 0.0), verts=24, name="cone"):
    bpy.ops.mesh.primitive_cone_add(radius1=r1, radius2=r2, depth=depth,
                                    vertices=verts, location=loc)
    ob = bpy.context.active_object
    ob.name = name
    return ob


def uvsphere(radius, loc=(0.0, 0.0, 0.0), name="sphere", seg=32, rings=16,
             smooth=True):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=radius, segments=seg,
                                         ring_count=rings, location=loc)
    ob = bpy.context.active_object
    ob.name = name
    if smooth:
        select_only([ob])
        bpy.ops.object.shade_smooth()
    return ob


def prism(profile, length, loc=(0.0, 0.0, 0.0), name="prism", axis="x"):
    """Extrude a closed 2D `profile` [(u, v), ...] into a solid `length` long.

    axis "x" puts (u, v) on Blender (y, z); "y" -> (x, z); "z" -> (x, y).
    This is how every kerb, angle, channel, wedge and barrier section is made:
    one profile, one number, an exactly watertight solid.
    """
    h = length * 0.5

    def P(u, v, w):
        if axis == "x":
            return (w, u, v)
        if axis == "y":
            return (u, w, v)
        return (u, v, w)

    bm = bmesh.new()
    a = [bm.verts.new(P(u, v, -h)) for (u, v) in profile]
    b = [bm.verts.new(P(u, v, h)) for (u, v) in profile]
    bm.faces.new(a)
    bm.faces.new(list(reversed(b)))
    n = len(profile)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((a[i], a[j], b[j], b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name + "_mesh")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    ob.location = loc
    return ob


def arc_pts(cx, cv, r, a0, a1, segs):
    """Points along an arc of radius `r` about (cx, cv), INCLUDING both ends.
    Angles in degrees, measured in the profile's own (u, v) plane, so this feeds
    straight into `prism()`.

    This is how every ROLLED corner in the library is drawn — an I-beam's root
    fillets, a cold-formed box section's corners, an angle's root and toes. A
    rolled section is not made of sharp corners: the fillet is where the metal
    actually is, and it is also the only part of a shaded web recess that ever
    catches a highlight. `segs` is deliberately small (3 is the house value):
    these props spawn by the hundred (ART_DIRECTION.md §9) and a three-segment
    fillet already carries the shading gradient a one-segment chamfer cannot.
    """
    out = []
    for i in range(segs + 1):
        a = math.radians(a0 + (a1 - a0) * float(i) / float(segs))
        out.append((cx + r * math.cos(a), cv + r * math.sin(a)))
    return out


def inset_profile(profile, d):
    """Shrink a CONVEX polygon by `d` metres, edge-normal-wise: offset every
    edge inward along its normal and intersect consecutive offset lines. This is
    how the hollow wedges in props_shapes.py get a genuine constant-thickness
    shell — scaling a triangle about its centroid does not give constant wall
    thickness, and the whole point of a hollow ramp is that its mass is honest.
    Assumes the profile is convex and wound counter-clockwise."""
    n = len(profile)
    # counter-clockwise -> inward normal of edge (p -> q) is (-(qy-py), (qx-px))
    area2 = sum(profile[i][0] * profile[(i + 1) % n][1] - profile[(i + 1) % n][0] * profile[i][1]
                for i in range(n))
    sgn = 1.0 if area2 > 0.0 else -1.0
    lines = []
    for i in range(n):
        px, py = profile[i]
        qx, qy = profile[(i + 1) % n]
        ex, ey = qx - px, qy - py
        L = math.hypot(ex, ey)
        nx, ny = -ey / L * sgn, ex / L * sgn
        lines.append((nx, ny, nx * px + ny * py + d))
    out = []
    for i in range(n):
        a1, b1, c1 = lines[(i - 1) % n]
        a2, b2, c2 = lines[i]
        det = a1 * b2 - a2 * b1
        if abs(det) < 1e-9:
            raise ValueError("inset_profile: degenerate corner")
        out.append(((c1 * b2 - c2 * b1) / det, (a1 * c2 - a2 * c1) / det))
    return out


# ------------------------------------------------- rolled steel sections ----
## WHY THESE LIVE HERE AND NOT IN props_structural.py: `props_core.py` ships
## `prop_girder_metal`, the library's headline I-beam, and props_structural.py
## ships the other three. They have to be the SAME SECTION at four sizes
## (ART_DIRECTION.md §1, "props look mass-produced, like they came off the same
## warehouse shelf"), and the only way to guarantee that across two independently
## re-runnable scripts is for both to call one builder.
## THE LONGITUDINAL STIFFENER — a BULB FLAT welded down each web face.
##
## WHY IT EXISTS. An I-beam's web is the only surface in this library that gets
## NO DIRECT SUN AT ALL, and that, not the texture, is why it was the flattest
## thing in the game. The section is 200 mm deep and 200 mm wide, so the web
## face sits (width - web)/2 = 92 mm back behind the flange tips; at the world's
## fixed 55-degree sun the top flange's own tip throws a shadow 92 x 1.865 =
## 172 mm down the web, and the web is only 160 mm tall. The whole of it is in
## shade, always, and §5's brushed metal is a SPECULAR material: with no direct
## light there is no highlight for the normal and roughness maps to modulate, so
## the same map that reads sd 9.13 on a steel crate's sunlit face reads 3.06 on
## the web in the same frame.
##
## MEASURED, one launch, section A's own rectangle at 1600 x 900 with the HUD
## down, five candidate treatments against the shipped mesh (see NOTES.md):
##
##     shipped (fillets + web stiffeners)   sd  3.06   17 colours   rel 0.0322
##     web stiffeners at half pitch         sd  5.12   24           rel 0.0533
##     fluted web (5 mm V-flutes)           sd  4.93   25           rel 0.0530
##     SQUARE flat bar, 12 mm, 72% out      sd  7.48   20           rel 0.0768
##     BULB flat, 12 mm, 72% out            sd 11.57   46           rel 0.1192
##
## TWO THINGS THAT TABLE SETTLES. First, relief that never leaves the shadow —
## more stiffeners, flutes — buys about 60% and cannot reach the bar: sky ambient
## and SSAO alone do not have the contrast. What works is standing a member far
## enough OUT of the recess to catch the sun: at 72% of the way from the web face
## to the flange tip, the bar's crest clears the flange's shadow line with 14 mm
## to spare, and it is the only sunlit metal anywhere on that face.
##
## Second, and this is the part worth keeping: THE ROUND CREST IS WORTH MORE
## THAN THE STEEL. Same bar, same reach, same mass to within 0.4 kg — a square
## edge gives sd 7.48 and 20 distinct colours, a rolled bulb gives 11.57 and 46.
## A step gives two plateaus; a rolled crest sweeps luminance continuously from
## the shaded web up to a sunlit highlight, and a 5-bit colour count is a count
## of the values in between. It is the same argument `i_profile()` already makes
## for the root fillets, one size up.
##
## A bulb flat is a real rolled stiffener section (the Holland profile), and this
## is what it is for: stiffening a web against buckling. The reach is a FRACTION
## of the recess rather than a millimetre figure so the three larger I-beams get
## the same member in proportion, and the thickness follows the web for the same
## reason. The bar stays inside the flange envelope, so the bounding box, the
## sidecar `size` and the box collider are all exactly what they were; the MASS
## is not, because a bulb flat is real steel and `emit()` measures the real mesh.
LONG_STIFFENER_REACH = 0.72     ## of the web-face-to-flange-tip distance
LONG_STIFFENER_T = 0.75         ## x the web thickness
LONG_STIFFENER_MIN_T = 0.010    ## m, so a thin web still gets a real bar
LONG_STIFFENER_CREST = 4        ## arc segments on the bulb


def i_profile(depth, width, flange, web, rf, segs=3, bar=None):
    """The cross-section of a rolled I-beam, with ROOT FILLETS, wound CCW in the
    (u, v) plane `prism()` extrudes: u across the flange, v up the web.

    A §9 review named the girder's web the flattest surface in the library
    (sd 6.54 on a mean of 95, against the plaza's 11.42 on 185 in the same
    frame). Part of the reason is that a sharp-cornered web is a plane with two
    plane neighbours: three flat greys and two hard lines, and nothing anywhere
    in the section that can hold a gradient. A real rolled section has a fillet
    at each web/flange root, and the fillet is the one part of a shaded recess
    that still catches a highlight — it turns each corner from a step into a
    graded band that reads at range.

    `bar` = (thickness, reach) adds the BULB FLAT longitudinal stiffener
    described above, at mid-depth on both web faces. `reach` is the bar's outer
    |u|, i.e. how far it stands out of the recess.
    """
    hw, hd, hb = width * 0.5, depth * 0.5, web * 0.5
    zb, zt = -hd + flange, hd - flange          # inner faces of the two flanges
    p = [(-hw, -hd), (hw, -hd), (hw, zb)]
    p += arc_pts(hb + rf, zb + rf, rf, 270.0, 180.0, segs)   # bottom-right root
    if bar is not None:
        # right web face travels UP, so the bar is inserted in ascending v
        t, d = bar
        r = t * 0.5
        p += [(hb, -r), (d - r, -r)]
        p += arc_pts(d - r, 0.0, r, 270.0, 450.0, LONG_STIFFENER_CREST)
        p += [(d - r, r), (hb, r)]
    p += arc_pts(hb + rf, zt - rf, rf, 180.0, 90.0, segs)    # top-right root
    p += [(hw, zt), (hw, hd), (-hw, hd), (-hw, zt)]
    p += arc_pts(-hb - rf, zt - rf, rf, 90.0, 0.0, segs)     # top-left root
    if bar is not None:
        # ...and the left web face travels DOWN, so descending v
        t, d = bar
        r = t * 0.5
        p += [(-hb, r), (-(d - r), r)]
        p += arc_pts(-(d - r), 0.0, r, 90.0, 270.0, LONG_STIFFENER_CREST)
        p += [(-(d - r), -r), (-hb, -r)]
    p += arc_pts(-hb - rf, zb + rf, rf, 0.0, -90.0, segs)    # bottom-left root
    p += [(-hw, zb)]
    return p


def rounded_square_profile(half, r, segs=3):
    """A square of side 2*half with radius-`r` corners, wound CCW. This is the
    real cross-section of a COLD-FORMED hollow section: the corners are where
    the strip was bent, so they are round, and the round corner is what puts a
    highlight line down the full length of the member."""
    p = []
    p += arc_pts(half - r, -half + r, r, -90.0, 0.0, segs)
    p += arc_pts(half - r, half - r, r, 0.0, 90.0, segs)
    p += arc_pts(-half + r, half - r, r, 90.0, 180.0, segs)
    p += arc_pts(-half + r, -half + r, r, 180.0, 270.0, segs)
    return p


def chamfered_box_profile(hu, hv, c):
    """Rectangle 2*hu x 2*hv with all four arrises chamfered `c`. Precast
    concrete comes out of the mould with chamfered arrises — it is the cheapest
    honest way to stop a lintel reading as an untextured cuboid, and it takes
    volume AWAY, so the mass falls rather than rising."""
    return [(-hu + c, -hv), (hu - c, -hv), (hu, -hv + c), (hu, hv - c),
            (hu - c, hv), (-hu + c, hv), (-hu, hv - c), (-hu, -hv + c)]


## THE STIFFENER PITCH, and why every beam in the library shares it. A plate
## girder carries a pair of web stiffeners at every bearing and at a regular
## pitch in between; the pitch is what makes a row of them read as STOCK rather
## than as decoration, so it is one number for the whole family and the bay
## count falls out of the member's length.
STIFFENER_PITCH = 1.1


def stiffened_ibeam(name, length, depth, width, flange, web, rf=None,
                    pitch=STIFFENER_PITCH, segs=3):
    """One rolled I-section, filleted, with a pair of web stiffeners at every
    bearing and every `pitch` metres in between.

    WHY STIFFENERS AND NOT MORE TEXTURE. The web is a self-shadowed recess: it
    sits `(width - web) / 2` back between two flanges that shade it, so it reads
    at roughly half the plaza's light level and ANY texture on it is scaled down
    by the same factor. Amplifying the texture to compensate would be tuning a
    number rather than fixing a surface. What the recess has none of is
    THREE-DIMENSIONAL relief: a stiffener is a plate standing 92 mm out of the
    web into the light, at a regular pitch, so the recess gains a run of lit
    faces and cast shadows that scale with the sun rather than with the map.

    ...AND ONE THING THE STIFFENERS CANNOT DO, which is why the section also
    carries a BULB FLAT longitudinal stiffener down each web face: a plate that
    stands out of the web is still INSIDE the flange's shadow, and a specular
    material with no direct light has no highlight to modulate. See the block
    above `LONG_STIFFENER_REACH` for the five-candidate measurement that settled
    it — more stiffeners and a fluted web buy about 60%, and a rolled bulb
    standing 72% of the way out of the recess is the only thing on that face
    that the sun ever reaches.

    MASS STAYS HONEST. The plates are UNIONed rather than laid alongside,
    because a plate spanning from the web face to the flange tip necessarily
    overlaps the two root fillets it stands on. An exact boolean union removes
    that overlap once, so `mesh_volume()` measures the steel and nothing else —
    laying them alongside instead would double-count it, and setting them clear
    of the fillet would leave a slot no rolled section has.
    """
    if rf is None:
        rf = flange * 0.9
    rf = min(rf, (width - web) * 0.25, (depth - flange * 2.0) * 0.4)
    hb, hw = web * 0.5, width * 0.5
    bar_t = max(LONG_STIFFENER_MIN_T, web * LONG_STIFFENER_T)
    bar_d = hb + LONG_STIFFENER_REACH * (hw - hb)
    ob = prism(i_profile(depth, width, flange, web, rf, segs, (bar_t, bar_d)),
               length, name=name, axis="x")
    zb, zt = -depth * 0.5 + flange, depth * 0.5 - flange
    st = web
    bays = max(2, int(round(length / pitch)))
    plates = []
    for i in range(bays + 1):
        x = -length * 0.5 + length * float(i) / float(bays)
        if i == 0:
            x += st * 0.5
        elif i == bays:
            x -= st * 0.5
        for s in (-1, 1):
            plates.append(box((st, hw - hb, zt - zb),
                              (x, s * (hb + hw) * 0.5, 0.0), "stiffener"))
    boolean(ob, join(plates, name + "_stiffeners"), "UNION")
    ob.name = name
    return ob, rf, bays, bar_t, bar_d - hb


def wedge(lx, ly, hz, loc=(0.0, 0.0, 0.0), name="wedge"):
    """Right-triangular prism `ly` wide: flat on the bottom, rising toward +X.
    The slope face runs from the low -X edge up to the full-height +X edge."""
    return prism([(-lx * 0.5, 0.0), (lx * 0.5, 0.0), (lx * 0.5, hz)],
                 ly, loc, name, axis="y")


# ------------------------------------------------------------------- ops ----
def boolean(target, cutter, op="DIFFERENCE"):
    select_only([target])
    m = target.modifiers.new("bool", "BOOLEAN")
    m.object = cutter
    m.operation = op
    m.solver = "EXACT"
    bpy.ops.object.modifier_apply(modifier=m.name)
    bpy.data.objects.remove(cutter, do_unlink=True)
    return target


def join(objs, name):
    select_only(objs)
    if len(objs) > 1:
        bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = name
    ob.data.name = name + "_mesh"
    return ob


def mesh_volume(ob):
    """Watertight volume in m^3, measured from the real mesh."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.transform(ob.matrix_world)
    v = abs(bm.calc_volume(signed=True))
    bm.free()
    return v


def tri_count(ob):
    return sum(max(0, len(p.vertices) - 2) for p in ob.data.polygons)


# ------------------------------------------------------------------ uvs ----
## ONE UV UNIT = ONE METRE, CUBE-PROJECTED PER FACE. Called by emit() on every
## prop in the library, after the origin has been centred so the coordinates it
## reads are the final local ones.
##
## WHY THIS EXISTS. §5 asks for planked wood, brushed metal, moulded plastic and
## speckled concrete, and a §9 review measured what the library actually had:
## a wooden crate's lit face at 1.7 m carried a luminance sd of 0.91 against the
## concrete slab under it at 8.28. Textures need UVs, and the library had none
## worth the name — the primitives came with whatever bpy.ops gave them (a cube
## maps 0..1 per face whatever its size, so a 0.5 m crate and a 4 m girder would
## wear the same number of planks) and everything built by prism() or a boolean
## had no UV layer at all, which also means Godot cannot generate TANGENTS for
## it, which means no normal map.
##
## The three alternatives and why this one won:
##   * smart_project per prop - a different, unpredictable texel density on all
##     93 props, and a bpy.ops that needs a UI context in --background.
##   * world-space triplanar, like the ground - correct for the ground, WRONG
##     for a prop: the texture would stay nailed to the world while the prop
##     moves through it, so a carried crate would swim.
##   * LOCAL triplanar - right result, but three texture fetches per map per
##     pixel on a screen that may hold 150 props (§9), and Godot still needs a
##     UV layer to build the tangent frame a normal map is expressed in.
##
## Cube projection gives triplanar's answer at one fetch, with tangents: each
## face is projected along the axis its normal is most nearly parallel to, at a
## fixed metres-per-UV, so texel density is identical on every prop in the
## library and no prop needs a single line of per-prop UV authoring.
##
## THE AXIS CONVENTION IS LOAD-BEARING, because it is what makes planks run
## along a board with no per-prop work. Dominant axis -> (u, v) is
##   Blender X -> (y, z)      Blender Y -> (x, z)      Blender Z -> (x, y)
## i.e. u is always the FIRST of the two remaining axes in x, y, z order. Props
## in this library are authored with theirlong axis on X (see any family script),
## so on both side faces (normal +-Y) and both end faces (normal +-X) the v axis
## is Z — up — and the u axis is a horizontal one. Draw a texture whose features
## run along u and you get boards running horizontally and stacking vertically
## on a crate, grain running the length of a plank, and brushing running the
## length of a girder, everywhere, for free.
##
## u = co + 0.5 (not co) so that a prop of a whole number of metres lands its
## faces on tile boundaries: a 1 m crate maps x -1/2..1/2 to u 0..1, which puts
## the wood texture's five board grooves exactly on the crate's own edges.
def unwrap_box(ob, metres_per_uv=1.0):
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    uv = bm.loops.layers.uv.verify()
    inv = 1.0 / metres_per_uv
    for f in bm.faces:
        n = f.normal
        ax = 0
        if abs(n.y) > abs(n[ax]):
            ax = 1
        if abs(n.z) > abs(n[ax]):
            ax = 2
        iu, iv = (1, 2) if ax == 0 else ((0, 2) if ax == 1 else (0, 1))
        for l in f.loops:
            co = l.vert.co
            l[uv].uv = (co[iu] * inv + 0.5, co[iv] * inv + 0.5)
    bm.to_mesh(me)
    bm.free()
    me.update()
    return me.uv_layers.active is not None


def centre_origin(ob):
    """Bake transforms, then shift mesh data so the bbox centre is the origin.
    Returns (extents, pre-shift centre) in Blender space; callers need the
    centre to rebase collision offsets that were authored against the raw
    build coordinates."""
    select_only([ob])
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bb = [mathutils.Vector(c) for c in ob.bound_box]
    mn = mathutils.Vector((min(v.x for v in bb), min(v.y for v in bb), min(v.z for v in bb)))
    mx = mathutils.Vector((max(v.x for v in bb), max(v.y for v in bb), max(v.z for v in bb)))
    centre = (mn + mx) * 0.5
    ob.data.transform(mathutils.Matrix.Translation(-centre))
    ob.location = (0.0, 0.0, 0.0)
    return (mx - mn), centre


# --------------------------------------------------------- collision DSL ----
# Authored in BLENDER space (Z up, same numbers the mesh was built with).
# emit() converts to the Godot-space sidecar the registry reads.
def Cbox(size, off=(0.0, 0.0, 0.0)):
    return {"k": "box", "size": size, "off": off}


def Ccyl(radius, height, axis="z", off=(0.0, 0.0, 0.0)):
    return {"k": "cylinder", "radius": radius, "height": height,
            "axis": axis, "off": off}


def Csph(radius, off=(0.0, 0.0, 0.0)):
    return {"k": "sphere", "radius": radius, "off": off}


CONVEX = {"k": "convex"}

## Blender cylinder axis -> the Euler (deg) that points Godot's +Y CylinderShape3D
## the same way. Blender +X is Godot +X; Blender +Y is Godot -Z; Blender +Z is +Y.
_CYL_ROT = {"z": [0.0, 0.0, 0.0], "x": [0.0, 0.0, 90.0], "y": [90.0, 0.0, 0.0]}


def _b2g_point(p):
    """Blender (x, y, z) -> Godot (x, z, -y)."""
    return [round(p[0], 5), round(p[2], 5), round(-p[1], 5)]


def _one_collider(spec, centre):
    off = mathutils.Vector(spec.get("off", (0.0, 0.0, 0.0))) - centre
    kind = spec["k"]
    if kind == "convex":
        return {"shape": "convex"}
    out = {"shape": kind}
    if kind == "box":
        s = spec["size"]
        out["size"] = [round(s[0], 5), round(s[2], 5), round(s[1], 5)]
    elif kind == "cylinder":
        out["radius"] = round(spec["radius"], 5)
        out["height"] = round(spec["height"], 5)
        rot = _CYL_ROT[spec.get("axis", "z")]
        if rot != [0.0, 0.0, 0.0]:
            out["rot"] = rot
    elif kind == "sphere":
        out["radius"] = round(spec["radius"], 5)
    else:
        raise ValueError("unknown collider kind %r" % kind)
    g = _b2g_point(off)
    if g != [0.0, 0.0, 0.0]:
        out["offset"] = g
    return out


def _collision_spec(collision, centre):
    if isinstance(collision, dict) and "shape" in collision:
        return collision                      # already Godot-space, pass through
    if isinstance(collision, (list, tuple)):
        if len(collision) == 1:
            return _one_collider(collision[0], centre)
        return {"shape": "compound",
                "parts": [_one_collider(c, centre) for c in collision]}
    return _one_collider(collision, centre)


# ------------------------------------------------------------------ emit ----
def emit(ob, prop_id, kind, collision, display_name, family="misc",
         notes="", tint=None, root=None):
    """Centre, measure, mass, material, export, sidecar. One call per prop."""
    assert prop_id.startswith("prop_"), prop_id
    ext, centre = centre_origin(ob)
    # Cube-project at 1 UV unit per metre, AFTER centring, so the coordinates
    # the projection reads are the ones the .glb ships. See unwrap_box().
    if not unwrap_box(ob):
        raise ValueError("%s came out of unwrap_box() with no UV layer" % prop_id)
    # Blender is Z-up; export_yup maps Blender (x, y, z) -> Godot (x, z, -y).
    godot_size = [round(ext.x, 5), round(ext.z, 5), round(ext.y, 5)]
    vol = mesh_volume(ob)
    tris = tri_count(ob)
    density = C.DENSITY[kind]
    mass = density * vol
    if vol <= 0.0:
        raise ValueError("%s measured a non-positive volume (%.6f) - the parts "
                         "are not watertight or their normals are inverted" % (prop_id, vol))
    if tris > TRI_BUDGET:
        raise ValueError("%s is %d tris, over the %d budget (ART_DIRECTION §9)"
                         % (prop_id, tris, TRI_BUDGET))

    hexcol = TINT[tint] if tint else None
    mat_name = "mat_%s_%s" % (kind, tint) if tint else "mat_%s" % kind
    preset = C.MATERIAL_PRESET[kind]
    mat = C.make_material(mat_name, hexcol or preset["hex"],
                          preset["roughness"], preset["metallic"])
    ob.data.materials.clear()
    ob.data.materials.append(mat)

    spec = _collision_spec(collision, centre)
    out = C.export_gltf([ob], "%s/%s.glb" % (OUT_DIR, prop_id), root)
    meta = dict(
        id=prop_id,
        display_name=display_name,
        family=family,
        mesh="res://%s/%s.glb" % (OUT_DIR, prop_id),
        material=kind,
        mass=round(mass, 3),
        volume=round(vol, 6),
        density=density,
        tris=tris,
        size=godot_size,
        half_height=round(godot_size[1] * 0.5, 5),
        origin="center",
        collision=spec,
        notes=notes,
    )
    if tint:
        meta["tint"] = hexcol
        meta["tint_name"] = tint
    C.write_meta(prop_id, root, **meta)
    print("PROP_OK %-28s %-8s vol=%8.5f m3  mass=%9.2f kg  tris=%4d  size=%s  col=%s"
          % (prop_id, kind, vol, mass, tris, godot_size, spec["shape"]))
    _MANIFEST.append((prop_id, kind, round(mass, 2), tris))
    clear_scene()
    return out


def summary(tag):
    print("---- %s: %d props ----" % (tag, len(_MANIFEST)))
    for row in _MANIFEST:
        print("MANIFEST %s|%s|%.2f|%d" % row)
    print("%s_DONE" % tag)
