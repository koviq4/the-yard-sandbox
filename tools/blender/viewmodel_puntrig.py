"""The Punt Rig viewmodel — the weapons wave's shove device.

    tools/bin/blend.sh tools/blender/viewmodel_puntrig.py
    tools/bin/import.sh

Re-runnable; regenerates assets/viewmodels/viewmodel_puntrig.glb from scratch.

DESIGN NOTES (deadpan utilitarian per §1, and deliberately nothing anyone
else's tool looks like — no prongs, no claw, no fork, no barrel): a PNEUMATIC
RAM. A short cast chassis with a bolted side plate, a slung accumulator bottle
with two banding rings, a round pressure gauge on the +X face, a stepped ram
cylinder on the front with a flat impact face, a raked rear pistol grip and a
vertical fore grip under the ram. It reads as demolition equipment — the thing
you brace against a wall and fire — which is exactly what the tool does.

It is the FLAT FACE that carries the idea. The Grip Beam ends in an emitter
ring because it projects a tether; this ends in a plate because it hits things.
Nobody should have to read the HUD to tell the two apart in the corner of the
frame.

THREE OBJECTS, ONE PER MATERIAL, the same split as the other two viewmodels,
because Godot hangs one `material_override` per MeshInstance3D:

    viewmodel_puntrig_body   chassis, plate, bottle, gauge, ram, bolts  #8a8d92
    viewmodel_puntrig_grip   both grips + trigger bar (rubber)          #4a4c52
    viewmodel_puntrig_coil   ram face ring + 2 bottle bands             #ffb84a

THE COIL HEX IS §3's THRUSTER FLAME `#ffb84a`, not a new hue. §3 says derive
from the palette and never invent: the beam owns `#3db8f2`, the Multi-Tool owns
`#f2d43d`, and the one remaining palette family that reads as STORED ENERGY is
the thruster flame's amber-to-ember pair. Every weapon in this wave wears it,
so "the amber tool is the one that hurts things" is learnable at a glance.

ORIENTATION: built in Blender with +Y forward and +Z up; C.export_gltf's
export_yup maps that to Godot -Z forward / +Y up, so the ram face points where
the camera looks with no rotation in the scene. Origin sits at the rear grip's
pivot, same as the other two, so it hangs off a ToolMount the same way.

SCALE: modelled at real-tool scale (0.455 m grip heel to ram face — between the
Multi-Tool's 0.34 and the Grip Beam's 0.63, deliberately: NOTES.md records that
the Grip Beam "eats the lower-right third of the screen" and there was no
reason to repeat it). The Godot scene scales it on the Rig node, so this file
stays honest about metres per hard rule 2.

Conversion the report uses (same as the other two):
    Godot (x, y, z) = Blender (x, z, -y)
"""
import sys, os, math
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import bpy
import mathutils

root = C.root_arg()
C.wipe()

OUT = "assets/viewmodels/viewmodel_puntrig.glb"

HEX_BODY = C.PALETTE["trim"]        # #8a8d92
HEX_GRIP = C.PALETTE["dev_reg"]     # #4a4c52 - the darkest value the bible has
HEX_COIL = "#ffb84a"                # §3 thruster flame, hot end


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
    """Cylinder lying along +Y (the ram axis)."""
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth,
                                        vertices=verts, location=loc,
                                        rotation=(math.radians(90.0), 0.0, 0.0))
    ob = bpy.context.active_object
    ob.name = name
    return ob


def xtube(radius, depth, loc=(0.0, 0.0, 0.0), verts=16, name="xtube"):
    """Cylinder lying along X (bolts, the gauge)."""
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth,
                                        vertices=verts, location=loc,
                                        rotation=(0.0, math.radians(90.0), 0.0))
    ob = bpy.context.active_object
    ob.name = name
    return ob


def ring(major, minor, y, verts=18, name="ring"):
    """Torus about the +Y ram axis at y."""
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor,
                                     major_segments=verts, minor_segments=6,
                                     location=(0.0, y, RAM_Z),
                                     rotation=(math.radians(90.0), 0.0, 0.0))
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
# Origin = rear grip pivot. +Y forward, +Z up. All metres.
RAM_Z = 0.086            # the ram axis height above the origin
MUZZLE_Y = 0.365         # the ram FACE - where the punt is measured from
BOTTLE_Z = RAM_Z - 0.082 # the accumulator bottle, slung under the chassis

body_parts = []
grip_parts = []
coil_parts = []

# --- cast chassis -----------------------------------------------------------
body_parts.append(box((0.098, 0.230, 0.104), (0.0, 0.118, RAM_Z),
                      bevel=0.010, name="chassis"))
# bolted side plate on +X, with four bolt heads
body_parts.append(box((0.012, 0.176, 0.076), (0.0520, 0.118, RAM_Z),
                      bevel=0.004, name="plate"))
for by in (0.052, 0.184):
    for bz in (RAM_Z - 0.026, RAM_Z + 0.026):
        body_parts.append(xtube(0.0055, 0.010, (0.0590, by, bz), verts=6,
                                name="bolt"))
# --- heat fins across the top deck ------------------------------------------
for i in range(4):
    body_parts.append(box((0.084, 0.012, 0.014),
                          (0.0, 0.050 + i * 0.030, RAM_Z + 0.058),
                          bevel=0.003, name="fin"))

# --- accumulator bottle, slung under, with a domed cap ----------------------
body_parts.append(tube(0.040, 0.212, (0.0, 0.104, BOTTLE_Z), verts=16,
                       name="bottle"))
body_parts.append(tube(0.030, 0.030, (0.0, 0.222, BOTTLE_Z), verts=14,
                       name="bottle_cap"))
# ...and a short feed pipe up into the chassis, so it is plumbed, not stuck on
body_parts.append(box((0.020, 0.020, 0.070), (0.0, 0.196, BOTTLE_Z + 0.052),
                      bevel=0.004, name="feed"))

# --- pressure gauge on the +X face ------------------------------------------
body_parts.append(xtube(0.026, 0.012, (0.0578, 0.076, RAM_Z + 0.028), verts=14,
                        name="gauge"))
body_parts.append(xtube(0.020, 0.004, (0.0640, 0.076, RAM_Z + 0.028), verts=14,
                        name="gauge_glass"))

# --- the ram: stepped cylinder ending in a FLAT IMPACT FACE ------------------
body_parts.append(tube(0.050, 0.052, (0.0, 0.256, RAM_Z), verts=18,
                       name="ram_collar"))
body_parts.append(tube(0.038, 0.084, (0.0, 0.316, RAM_Z), verts=16,
                       name="ram"))
# the plate itself: a short wide disc, 6 mm thick, its front face at MUZZLE_Y
body_parts.append(tube(0.056, 0.012, (0.0, MUZZLE_Y - 0.006, RAM_Z), verts=20,
                       name="ram_face"))

# --- coil: the ram face ring + two bands round the bottle --------------------
coil_parts.append(ring(0.050, 0.0085, MUZZLE_Y - 0.020, verts=20,
                       name="face_ring"))
for by in (0.038, 0.170):
    bpy.ops.mesh.primitive_torus_add(major_radius=0.042, minor_radius=0.0060,
                                     major_segments=16, minor_segments=6,
                                     location=(0.0, by, BOTTLE_Z),
                                     rotation=(math.radians(90.0), 0.0, 0.0))
    band = bpy.context.active_object
    band.name = "band"
    coil_parts.append(band)

# --- grips: raked rear pistol grip, vertical fore grip, trigger bar ---------
grip_parts.append(box((0.050, 0.082, 0.166), (0.0, -0.010, RAM_Z - 0.150),
                      rot=(math.radians(-15.0), 0.0, 0.0),
                      bevel=0.014, name="grip_rear"))
grip_parts.append(box((0.044, 0.052, 0.118), (0.0, 0.212, RAM_Z - 0.140),
                      rot=(math.radians(7.0), 0.0, 0.0),
                      bevel=0.012, name="grip_fore"))
grip_parts.append(box((0.030, 0.086, 0.015), (0.0, 0.048, RAM_Z - 0.078),
                      bevel=0.005, name="guard"))

body = join(body_parts, "viewmodel_puntrig_body", HEX_BODY, 0.55, 0.0)
grip = join(grip_parts, "viewmodel_puntrig_grip", HEX_GRIP, 0.85, 0.0)
coil = join(coil_parts, "viewmodel_puntrig_coil", HEX_COIL, 0.35, 0.0)
# The .glb material is only a fallback; Godot overrides the coil with the
# emissive viewmodel-coil shader so it can charge and fire.
coil.data.materials[0].node_tree.nodes["Principled BSDF"] \
    .inputs["Emission Color"].default_value = C.hex_to_rgba(HEX_COIL)
coil.data.materials[0].node_tree.nodes["Principled BSDF"] \
    .inputs["Emission Strength"].default_value = 1.0

objs = [body, grip, coil]

tris = 0
per = []
for o in objs:
    o.data.calc_loop_triangles()
    n = len(o.data.loop_triangles)
    per.append((o.name, n))
    tris += n

mn = mathutils.Vector((1e9, 1e9, 1e9))
mx = mathutils.Vector((-1e9, -1e9, -1e9))
for o in objs:
    for vert in o.data.vertices:
        v = o.matrix_world @ vert.co
        mn = mathutils.Vector((min(mn.x, v.x), min(mn.y, v.y), min(mn.z, v.z)))
        mx = mathutils.Vector((max(mx.x, v.x), max(mx.y, v.y), max(mx.z, v.z)))

C.export_gltf(objs, OUT, root)

print("PUNTRIG_OK  tris=%d" % tris)
for name, n in per:
    print("  %-30s tris=%d" % (name, n))
print("  blender bounds  min=(%.3f, %.3f, %.3f)  max=(%.3f, %.3f, %.3f)"
      % (mn.x, mn.y, mn.z, mx.x, mx.y, mx.z))
print("  godot bounds    x=[%.3f, %.3f]  y=[%.3f, %.3f]  z=[%.3f, %.3f]"
      % (mn.x, mx.x, mn.z, mx.z, -mx.y, -mn.y))
print("  godot muzzle (ram face centre) = (0.000, %.3f, %.3f)"
      % (RAM_Z, -MUZZLE_Y))
print("  heel-to-face length            = %.3f m" % (MUZZLE_Y - mn.y))
print("PUNTRIG_DONE")
