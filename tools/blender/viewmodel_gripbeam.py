"""The Grip Beam viewmodel — ART_DIRECTION.md §5, "a chunky two-handed emitter
with glowing coils (beam color)".

    tools/bin/blend.sh tools/blender/viewmodel_gripbeam.py
    tools/bin/import.sh

Re-runnable; regenerates assets/viewmodels/viewmodel_gripbeam.glb from scratch.

DESIGN NOTES (deadpan utilitarian per §1, and deliberately nothing anyone else's
tool looks like — no claw, no prongs, no fork): a rectangular cast chassis with
bolted side plates and heat fins, a stubby ring-coil barrel, a boxed battery lug
underneath, a raked rear pistol grip and a vertical fore grip. It reads as shop
equipment that someone bolted a field coil onto, not as a weapon.

THREE OBJECTS, ONE PER MATERIAL, on purpose. Godot needs to address the coils
separately (they brighten when the beam fires) and the rubber grips separately
(they are the only near-black on the model), and one `material_override` per
MeshInstance3D is the cheapest way to do that — no per-surface override juggling
and no new material resource per part.

    viewmodel_gripbeam_body   chassis, barrel, plates, fins, lug   #8a8d92
    viewmodel_gripbeam_grip   both grips                           #4a4c52
    viewmodel_gripbeam_coil   4 ring coils + the emitter ring      #3db8f2

ORIENTATION: built in Blender with +Y forward and +Z up; C.export_gltf's
export_yup maps that to Godot -Z forward / +Y up, so the muzzle points where the
camera looks with no rotation in the scene. Origin sits at the rear grip's
pivot, which is the natural place to hang it off a ToolMount.

SCALE: modelled at real-tool scale (0.63 m from grip heel to emitter ring). The
Godot scene scales the whole thing to viewmodel size on the Rig node, so this
file stays honest about metres per hard rule 2.
"""
import sys, os, math
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import bpy
import mathutils

root = C.root_arg()
C.wipe()

OUT = "assets/viewmodels/viewmodel_gripbeam.glb"

# The three palette hexes this model is allowed to use.
HEX_BODY = C.PALETTE["trim"]        # #8a8d92
HEX_GRIP = C.PALETTE["dev_reg"]     # #4a4c52 - the darkest value the bible has
HEX_COIL = "#3db8f2"                # §3 Grip Beam


# ------------------------------------------------------------------ helpers --
def _sel(objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]


def box(size, loc=(0.0, 0.0, 0.0), rot=(0.0, 0.0, 0.0), bevel=0.0, name="box"):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = size
    ob.rotation_euler = rot
    _sel([ob])
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0.0:
        m = ob.modifiers.new("bev", "BEVEL")
        m.width = bevel
        m.segments = 2
        m.limit_method = "ANGLE"
        bpy.ops.object.modifier_apply(modifier=m.name)
    return ob


def tube(radius, depth, loc=(0.0, 0.0, 0.0), verts=16, name="tube"):
    """Cylinder lying along +Y (the barrel axis)."""
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth,
                                        vertices=verts, location=loc,
                                        rotation=(math.radians(90.0), 0.0, 0.0))
    ob = bpy.context.active_object
    ob.name = name
    return ob


def cone(r1, r2, depth, loc=(0.0, 0.0, 0.0), verts=16, name="cone"):
    bpy.ops.mesh.primitive_cone_add(radius1=r1, radius2=r2, depth=depth,
                                    vertices=verts, location=loc,
                                    rotation=(math.radians(90.0), 0.0, 0.0))
    ob = bpy.context.active_object
    ob.name = name
    return ob


def ring(major, minor, y, name="ring", maj_seg=16, min_seg=6):
    """Torus around the barrel axis (+Y)."""
    bpy.ops.mesh.primitive_torus_add(
        major_radius=major, minor_radius=minor,
        major_segments=maj_seg, minor_segments=min_seg,
        location=(0.0, y, BARREL_Z), rotation=(math.radians(90.0), 0.0, 0.0))
    ob = bpy.context.active_object
    ob.name = name
    return ob


def join(objs, name, hex_color, roughness, metallic=0.0):
    _sel(objs)
    if len(objs) > 1:
        bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = name
    ob.data.name = name + "_mesh"
    _sel([ob])
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    mat = C.make_material("mat_" + name, hex_color, roughness, metallic)
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    return ob


# ------------------------------------------------------------------ layout --
BARREL_Z = 0.050        # barrel axis height above the chassis datum
CHASSIS_Y = 0.075       # chassis centre along the length
MUZZLE_Y = 0.4440       # emitter ring centre - the beam origin Godot reads

body_parts = []
grip_parts = []
coil_parts = []

# --- cast chassis: the big readable block the whole thing hangs off ----------
body_parts.append(box((0.150, 0.265, 0.185), (0.0, CHASSIS_Y, BARREL_Z + 0.018),
                      bevel=0.012, name="chassis"))

# bolted side plates - chunk and a bit of silhouette interest from the side
for sx in (-1, 1):
    body_parts.append(box((0.018, 0.180, 0.110),
                          (sx * 0.082, 0.075, BARREL_Z + 0.010), bevel=0.005,
                          name="plate"))
    # four bolt heads per plate
    for i in range(4):
        body_parts.append(tube(0.009, 0.014,
                               (sx * 0.092, 0.005 + i * 0.047, BARREL_Z + 0.010),
                               verts=8, name="bolt"))
        body_parts[-1].rotation_euler = (0.0, 0.0, math.radians(90.0))

# heat fins along the top deck. Kept SHORT on purpose: at 0.030 they read as a
# weapon rail from the player's viewing angle, which is the one thing §1's
# "deadpan, not cartoon" shop tool must not look like.
for i in range(3):
    body_parts.append(box((0.108, 0.022, 0.015),
                          (0.0, -0.020 + i * 0.058, BARREL_Z + 0.118),
                          bevel=0.004, name="fin"))

# battery lug slung underneath the chassis
body_parts.append(box((0.104, 0.130, 0.058), (0.0, 0.070, BARREL_Z - 0.098),
                      bevel=0.008, name="lug"))

# --- barrel: stubby, ringed, obviously an emitter and not a gun -------------
body_parts.append(tube(0.066, 0.190, (0.0, 0.300, BARREL_Z), verts=20,
                       name="barrel"))
# collar where the barrel meets the chassis
body_parts.append(tube(0.082, 0.038, (0.0, 0.215, BARREL_Z), verts=20,
                       name="collar"))
# flared aperture at the tip
body_parts.append(cone(0.066, 0.092, 0.055, (0.0, 0.4225, BARREL_Z), verts=20,
                       name="flare"))

# --- coils: four field rings up the barrel + the emitter ring at the tip ----
for i in range(4):
    coil_parts.append(ring(0.082, 0.0145, 0.240 + i * 0.048, name="coil"))
coil_parts.append(ring(0.098, 0.0180, MUZZLE_Y, name="emitter_ring",
                       maj_seg=20, min_seg=6))

# --- coil cradle: a bracket at the base of the coil stack and a rail running
# --- under it. Deliberately NOT a full shroud - a first pass wrapped the coils in
# --- cheek plates and the result read as a rifle receiver with a rail, which is
# --- the one thing §1's deadpan shop tool must not look like, and it hid the
# --- glowing rings that §5 asks for in the first place.
for sx in (-1, 1):
    body_parts.append(box((0.016, 0.070, 0.150),
                          (sx * 0.104, 0.243, BARREL_Z), bevel=0.006,
                          name="yoke_bracket"))
body_parts.append(box((0.208, 0.230, 0.018), (0.0, 0.330, BARREL_Z - 0.078),
                      bevel=0.005, name="yoke_rail"))
# Power conduit from the chassis deck down to the coil cradle. One curved-looking
# diagonal is what stops the whole thing reading as a rifle receiver.
body_parts.append(box((0.026, 0.135, 0.026), (0.0, 0.190, BARREL_Z + 0.108),
                      rot=(math.radians(38.0), 0.0, 0.0), bevel=0.008,
                      name="conduit"))

# --- grips: rear pistol grip raked back, vertical fore grip ----------------
grip_parts.append(box((0.052, 0.088, 0.180),
                      (0.0, -0.048, BARREL_Z - 0.155),
                      rot=(math.radians(-14.0), 0.0, 0.0),
                      bevel=0.014, name="grip_rear"))
grip_parts.append(box((0.048, 0.056, 0.130),
                      (0.0, 0.196, BARREL_Z - 0.132),
                      rot=(math.radians(6.0), 0.0, 0.0),
                      bevel=0.012, name="grip_fore"))
# trigger guard bar, so the rear grip does not read as a floating brick
grip_parts.append(box((0.032, 0.090, 0.016), (0.0, 0.016, BARREL_Z - 0.086),
                      bevel=0.005, name="guard"))

body = join(body_parts, "viewmodel_gripbeam_body", HEX_BODY, 0.55, 0.0)
grip = join(grip_parts, "viewmodel_gripbeam_grip", HEX_GRIP, 0.85, 0.0)
coil = join(coil_parts, "viewmodel_gripbeam_coil", HEX_COIL, 0.30, 0.0)
# The .glb material is only a fallback; Godot overrides the coils with the
# emissive beam shader so they can brighten when the tool fires.
coil.data.materials[0].node_tree.nodes["Principled BSDF"] \
    .inputs["Emission Color"].default_value = C.hex_to_rgba(HEX_COIL)
coil.data.materials[0].node_tree.nodes["Principled BSDF"] \
    .inputs["Emission Strength"].default_value = 1.0

objs = [body, grip, coil]

tris = 0
for o in objs:
    o.data.calc_loop_triangles()
    tris += len(o.data.loop_triangles)

# Report the real bounds so the Godot scene's Muzzle marker can be checked
# against the model rather than guessed at.
mn = mathutils.Vector((1e9, 1e9, 1e9))
mx = mathutils.Vector((-1e9, -1e9, -1e9))
for o in objs:
    for c in o.bound_box:
        v = o.matrix_world @ mathutils.Vector(c)
        mn = mathutils.Vector((min(mn.x, v.x), min(mn.y, v.y), min(mn.z, v.z)))
        mx = mathutils.Vector((max(mx.x, v.x), max(mx.y, v.y), max(mx.z, v.z)))

C.export_gltf(objs, OUT, root)

print("VIEWMODEL_OK  tris=%d" % tris)
print("  blender bounds  min=(%.3f, %.3f, %.3f)  max=(%.3f, %.3f, %.3f)"
      % (mn.x, mn.y, mn.z, mx.x, mx.y, mx.z))
print("  godot bounds    x=[%.3f, %.3f]  y=[%.3f, %.3f]  z=[%.3f, %.3f]"
      % (mn.x, mx.x, mn.z, mx.z, -mx.y, -mn.y))
print("  godot muzzle (emitter ring centre) = (0.000, %.3f, %.3f)"
      % (BARREL_Z, -MUZZLE_Y))
print("VIEWMODEL_DONE")
