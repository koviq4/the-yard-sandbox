"""The six starter props for The Yard. Re-runnable; regenerates every .glb and
its .meta.json sidecar from scratch.

    tools/bin/blend.sh tools/blender/props_core.py
    tools/bin/import.sh

Conventions (BRIEF.md "Asset conventions", ART_DIRECTION.md hard rule 2):
  * 1 Blender unit = 1 metre, exported glTF/GLB with Y up, -Z forward
  * snake_case `prop_<family>_<variant>` names
  * every prop ships a .meta.json with mass, material kind and a collision spec

MASS IS NEVER INVENTED. Every prop's mass is `C.DENSITY[kind] * V` where V is the
*actual watertight mesh volume* measured by bmesh.calc_volume() after the mesh is
built — so a hollow crate weighs what a hollow crate weighs, not what a solid
block of wood would. Parts are laid out so their solids never intersect, which
keeps the summed signed volume honest.

ORIGIN CONVENTION: every prop's origin is its bounding-box centre. That is the
right origin for a RigidBody3D (it sits at/near the centre of mass), so
`Props.spawn(id, Transform3D(basis, p))` puts the prop's *centre* at p. Each
sidecar records `half_height` so callers know how far the origin sits above a
resting surface.

The mesh/export/collision plumbing these six shared with each other now lives in
`props_lib.py`, because the props_* family scripts that grew the library from six
to sixty needed exactly the same plumbing.

THE EDGE-GEOMETRY WAVE CHANGED TWO OF THE SIX, AND CHANGED THEIR MASS. The
girder gained rolled root fillets and web stiffeners and the barrel gained a
rolled rim at each end; both are real material, so both weigh more than they did
and `emit()` says so, because mass here is `C.DENSITY * mesh_volume` and never a
number anyone chose. The other four (plank, sphere, ramp, crate) are untouched
and still measure exactly what they always did — 155.5 kg for the ball, 760 kg
for the wedge, 74.834 kg for the crate. See NOTES.md, "the edge-geometry wave".
"""
import sys, os, math

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import props_lib as P
import bpy
import bmesh

root = C.root_arg()
C.wipe()


# ------------------------------------------------------------------- crate --
def make_crate():
    """1 m wooden crate: 12 edge battens + 6 face panels, hollow. Parts are
    sized to touch but never intersect, so the summed volume is exact."""
    S = 0.5              # half extent
    B = 0.06             # batten cross-section
    T = 0.025            # panel thickness
    bc = S - B * 0.5     # batten centre offset (outer face flush at +-0.5)
    inner = S - B        # panels/short battens stop where the long ones start
    parts = []

    # 4 long battens running along X (full 1 m)
    for sy in (-1, 1):
        for sz in (-1, 1):
            parts.append(P.box((1.0, B, B), (0.0, sy * bc, sz * bc), "batten_x"))
    # 4 battens along Y, shortened so they only touch the X battens
    for sx in (-1, 1):
        for sz in (-1, 1):
            parts.append(P.box((B, inner * 2.0, B), (sx * bc, 0.0, sz * bc), "batten_y"))
    # 4 battens along Z, shortened the same way
    for sx in (-1, 1):
        for sy in (-1, 1):
            parts.append(P.box((B, B, inner * 2.0), (sx * bc, sy * bc, 0.0), "batten_z"))
    # 6 face panels, RECESSED to the INNER face of the batten frame, so the
    # 60 mm battens read as a frame and the sun lays a shadow down each 35 mm
    # deep panel. Translation only - same boxes, same volume, same 74.834 kg.
    # See props_containers.crate()'s docstring for the full argument.
    span = inner * 2.0
    po = S - B + T * 0.5
    for s in (-1, 1):
        parts.append(P.box((T, span, span), (s * po, 0.0, 0.0), "panel_x"))
        parts.append(P.box((span, T, span), (0.0, s * po, 0.0), "panel_y"))
        parts.append(P.box((span, span, T), (0.0, 0.0, s * po), "panel_z"))

    ob = P.join(parts, "prop_crate_wood")
    return P.emit(ob, "prop_crate_wood", "wood", P.Cbox((1.0, 1.0, 1.0)),
                  "Wooden Crate", family="crate",
                  notes="hollow plank construction - 0.06 m battens, 0.025 m panels",
                  root=root)


# ------------------------------------------------------------------- plank --
def make_plank():
    """2.0 x 0.3 x 0.05 m sawn plank."""
    ob = P.box((2.0, 0.3, 0.05), name="prop_plank_wood")
    return P.emit(ob, "prop_plank_wood", "wood", P.Cbox((2.0, 0.3, 0.05)),
                  "Wooden Plank", family="plank", notes="solid sawn board",
                  root=root)


# ------------------------------------------------------------------ barrel --
def make_barrel():
    """0.6 m diameter x 0.9 m plastic drum: sealed hollow shell, a ROLLED RIM at
    each end and 4 moulded seam ribs between them (ART_DIRECTION.md §5).

    The rim is the same treatment `props_containers.drum()` gives every other
    barrel in the library, at the same proportions, so the library's headline
    drum and its seven relatives are one drum at eight sizes rather than one
    odd one out. It is the proudest band on the drum (1.8x the rib's 15 mm),
    which is what a chime is — see the note above `RIM_R_FACTOR` in
    props_containers.py for the measurement that forced that. The `Ccyl(R, H)`
    collider is on the drum BODY and is unchanged, so no contact result moves;
    the bounding box grows by the bead and the mass by the plastic in it."""
    R, H, WALL = 0.30, 0.90, 0.02
    RIB_R, RIB_W = 0.015, 0.035
    shell = P.cyl(R, H, name="barrel_shell", verts=32)
    cavity = P.cyl(R - WALL, H - WALL * 2.0, name="barrel_cavity", verts=32)
    P.boolean(shell, cavity, "DIFFERENCE")

    parts = [shell]
    # FOUR moulded ribs, not two. See `props_containers.PLASTIC_RIBS` for the
    # measurement that set the count and for why this is geometry and not a
    # texture; the same rule and the same z fractions build the other four poly
    # drums, so the library's headline drum is still one drum at five sizes.
    for z in (-H * 0.30, -H * 0.10, H * 0.10, H * 0.30):
        parts.append(P.ring(R + RIB_R, R, RIB_W, (0.0, 0.0, z), 32, "barrel_rib"))
    rim_w, rim_r = RIB_W * 1.2, RIB_R * 1.8
    for s_ in (-1, 1):
        parts.append(P.ring(R + rim_r, R, rim_w,
                            (0.0, 0.0, s_ * (H * 0.5 - rim_w * 0.5)), 32, "barrel_rim"))

    ob = P.join(parts, "prop_barrel_plastic")
    return P.emit(ob, "prop_barrel_plastic", "plastic", P.Ccyl(R, H, "z"),
                  "Plastic Barrel", family="barrel",
                  notes="sealed 0.02 m shell, rolled rim both ends, moulded seam ribs",
                  root=root)


# ------------------------------------------------------------------ girder --
def make_girder():
    """4 m steel I-beam. 0.2 m deep section, 0.02 m flanges, 0.016 m web, rolled
    root fillets, a pair of web stiffeners every 1.1 m and a bulb-flat
    longitudinal stiffener down each web face.

    Built by `props_lib.stiffened_ibeam()`, which is the SAME function
    `props_structural.ibeam()` calls for the other three sizes, so the four
    I-beams in the library are one section at four sizes (§1, "props look
    mass-produced, like they came off the same warehouse shelf") rather than
    four objects that happen to look alike.

    The section envelope is unchanged - the stiffeners are flush with the flange
    tips and stop short of the ends - so the bounding box, the sidecar size and
    the box collider are all exactly what they were. The MASS is not: fillets
    and stiffener plates are real steel and `emit()` measures the real mesh.
    """
    L, D, W = 4.0, 0.20, 0.20
    FL, WB = 0.02, 0.016
    ob, rf, bays, bt, bd = P.stiffened_ibeam("prop_girder_metal", L, D, W, FL, WB)
    return P.emit(ob, "prop_girder_metal", "metal", P.Cbox((L, W, D)),
                  "Steel Girder", family="girder",
                  notes="I-section, %.0f mm root fillets, %d stiffener bays, "
                        "%.0f mm bulb flat standing %.0f mm out of each web face; "
                        "box collider on the section envelope"
                        % (rf * 1000.0, bays, bt * 1000.0, bd * 1000.0),
                  root=root)


# ------------------------------------------------------------------ sphere --
def make_sphere():
    """0.5 m diameter solid metal ball."""
    R = 0.25
    ob = P.uvsphere(R, name="prop_sphere_metal", seg=40, rings=20)
    return P.emit(ob, "prop_sphere_metal", "metal", P.Csph(R),
                  "Steel Ball", family="sphere",
                  notes="solid; faceted mesh volume, so mass is a hair under a true sphere",
                  root=root)


# -------------------------------------------------------------------- ramp --
def make_ramp():
    """Concrete ramp wedge: 1.6 m run, 1.0 m wide, 0.5 m rise (17.4 deg),
    rising toward +X in Godot. Convex collider — a box would be a lie."""
    LX, WY, HZ = 1.6, 1.0, 0.5
    me = bpy.data.meshes.new("prop_ramp_concrete_mesh")
    bm = bmesh.new()
    x0, x1 = -LX * 0.5, LX * 0.5
    y0, y1 = -WY * 0.5, WY * 0.5
    v = [
        bm.verts.new((x0, y0, 0.0)),   # 0
        bm.verts.new((x1, y0, 0.0)),   # 1
        bm.verts.new((x1, y0, HZ)),    # 2
        bm.verts.new((x0, y1, 0.0)),   # 3
        bm.verts.new((x1, y1, 0.0)),   # 4
        bm.verts.new((x1, y1, HZ)),    # 5
    ]
    bm.faces.new((v[0], v[1], v[4], v[3]))   # base
    bm.faces.new((v[0], v[2], v[1]))         # -Y triangle
    bm.faces.new((v[3], v[4], v[5]))         # +Y triangle
    bm.faces.new((v[1], v[4], v[5], v[2]))   # tall back face
    bm.faces.new((v[0], v[3], v[5], v[2]))   # the slope
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("prop_ramp_concrete", me)
    bpy.context.collection.objects.link(ob)
    return P.emit(ob, "prop_ramp_concrete", "concrete", P.CONVEX,
                  "Concrete Wedge", family="ramp",
                  notes="17.4 deg slope, rises toward local +X", root=root)


for fn in (make_crate, make_plank, make_barrel, make_girder, make_sphere, make_ramp):
    fn()

P.summary("PROPS_CORE")
