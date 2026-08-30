"""The Multi-Tool viewmodel — ART_DIRECTION.md §5, "a boxy handheld with a live
screen texture that names the active tool and a spinning side coil when fired".

    tools/bin/blend.sh tools/blender/viewmodel_multitool.py
    tools/bin/import.sh

Re-runnable; regenerates assets/viewmodels/viewmodel_multitool.glb from scratch.

DESIGN NOTES (deadpan utilitarian per §1, and deliberately nothing anyone
else's tool looks like — no gun, no claw, no borrowed silhouette): a cordless
industrial marker/scanner. One boxy cast chassis with a bolted side plate and
short top fins, a battery pack slung off the back, a stubby stepped emitter
nub on the front face, a raked pistol grip with a trigger bar underneath, a
recessed readout screen on the top-rear deck raked 45 deg toward the eye, and
a spoked field coil bolted to the LEFT (-X) side. It reads as shop equipment —
the thing you point at two crates to weld them — not as a weapon. Smaller and
stubbier than the Grip Beam on purpose: it is a one-handed device (0.34 m heel
to nose vs the Grip Beam's 0.63 m).

FOUR OBJECTS, ONE PER MATERIAL, on purpose. Godot addresses each by name and
hangs one material_override per MeshInstance3D on it:

    viewmodel_multitool_body    chassis, bezel+rim, battery, emitter nub,
                                bolts, fins, coil boss                 #8a8d92
    viewmodel_multitool_grip    pistol grip + trigger bar (rubber)     #4a4c52
    viewmodel_multitool_screen  ONE flat 2-tri quad, the readout face  #2b2e33
    viewmodel_multitool_coil    side coil: torus + hub + 3 spokes + nut #f2d43d

THE SCREEN QUAD: Godot renders a live 256x128 SubViewport onto it, so it is a
single plane (2 triangles), aspect 2:1 (0.080 x 0.040 m), with explicit UVs —
u runs 0->1 left->right as the player reads it (-X -> +X), and after the glTF
export's v-flip, v runs 0->1 top->bottom in Godot (top of the readable face =
the raked-up +Y edge). It is raked 45 deg off horizontal facing up-and-
backward (a screen facing +Z or -Y is unreadable from a 75-deg-FOV camera
holding the tool low-right), sits in a recessed bezel (1 mm proud of the bezel
slab, 3 mm below the rim top — no z-fighting, still reads inset).

THE COIL: lives on -X so it stays visible with the tool held bottom-right of
frame. Its torus lies in the Y/Z plane, so its spin axis is Blender X. Unlike
the other three objects its transforms are NOT fully applied: rotation+scale
are baked but the object keeps its location, so its origin sits exactly at the
coil centre and Godot spins the node in place about local X (Blender X maps to
Godot X under the Y-up conversion). The 3 spokes exist so the spin is visible.

ORIENTATION: built in Blender with +Y forward and +Z up; C.export_gltf's
export_yup maps that to Godot -Z forward / +Y up, so the nub points where the
camera looks with no rotation in the scene. Origin sits at the grip's pivot,
same as the Grip Beam, so it hangs off a ToolMount the same way.

SCALE: modelled at real-tool scale (0.34 m grip heel to emitter nose, chassis
0.105 m wide). The Godot scene scales the whole thing to viewmodel size on the
Rig node, so this file stays honest about metres per hard rule 2.

Conversion the report uses (same as the Grip Beam):
    Godot (x, y, z) = Blender (x, z, -y)
"""
import sys, os, math
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import bpy
import mathutils

root = C.root_arg()
C.wipe()

OUT = "assets/viewmodels/viewmodel_multitool.glb"

# The four hexes this model is allowed to use.
HEX_BODY = C.PALETTE["trim"]        # #8a8d92
HEX_GRIP = C.PALETTE["dev_reg"]     # #4a4c52 - the darkest value the bible has
HEX_SCREEN = "#2b2e33"              # §3 HUD/UI panel slate
HEX_COIL = "#f2d43d"                # §3 Multi-Tool zap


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
    """Cylinder lying along +Y (the emitter axis)."""
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth,
                                        vertices=verts, location=loc,
                                        rotation=(math.radians(90.0), 0.0, 0.0))
    ob = bpy.context.active_object
    ob.name = name
    return ob


def xtube(radius, depth, loc=(0.0, 0.0, 0.0), verts=16, name="xtube"):
    """Cylinder lying along X (bolts, coil hub, coil boss)."""
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth,
                                        vertices=verts, location=loc,
                                        rotation=(0.0, math.radians(90.0), 0.0))
    ob = bpy.context.active_object
    ob.name = name
    return ob


def cone(r1, r2, depth, loc=(0.0, 0.0, 0.0), verts=16, name="cone"):
    """r1 end faces +Y, r2 end faces -Y (after the +90deg X rotation)."""
    bpy.ops.mesh.primitive_cone_add(radius1=r1, radius2=r2, depth=depth,
                                    vertices=verts, location=loc,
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
# Origin = grip pivot. +Y forward, +Z up. All metres.
NUB_Z = 0.070           # emitter axis height
MUZZLE_Y = 0.285        # emitter nub tip - where the zap beam leaves the device
COIL_POS = mathutils.Vector((-0.068, 0.130, 0.062))   # coil centre, -X side

# Screen bezel frame: centre + 45deg rake about X. bez_local() maps offsets in
# the bezel's own raked frame (dz = along the screen normal) to world space.
BEZ_C = mathutils.Vector((0.0, 0.060, 0.108))
BEZ_TILT = math.radians(45.0)


def bez_local(dx, dy, dz):
    c, s = math.cos(BEZ_TILT), math.sin(BEZ_TILT)
    return (BEZ_C.x + dx, BEZ_C.y + dy * c - dz * s, BEZ_C.z + dy * s + dz * c)


SCREEN_C = mathutils.Vector(bez_local(0.0, 0.0, 0.007))  # 1mm proud of slab

body_parts = []
grip_parts = []

# --- cast chassis: the boxy block everything bolts onto ----------------------
body_parts.append(box((0.105, 0.190, 0.085), (0.0, 0.105, 0.062),
                      bevel=0.010, name="chassis"))

# bolted side plate on +X (the coil owns -X)
body_parts.append(box((0.012, 0.150, 0.062), (0.0555, 0.105, 0.062),
                      bevel=0.004, name="plate"))
for by in (0.045, 0.165):
    for bz in (0.040, 0.084):
        body_parts.append(xtube(0.0055, 0.010, (0.0625, by, bz), verts=6,
                                name="bolt"))

# battery pack slung off the back of the chassis
body_parts.append(box((0.090, 0.048, 0.070), (0.0, -0.012, 0.058),
                      bevel=0.008, name="battery"))

# short top fins on the front deck. Kept SHORT so they never read as a weapon
# rail from the player's viewing angle (§1 "deadpan, not cartoon").
for i in range(3):
    body_parts.append(box((0.088, 0.013, 0.012),
                          (0.0, 0.146 + i * 0.022, 0.108),
                          bevel=0.003, name="fin"))

# --- emitter nub: stepped collar + nub + tip on the front face --------------
body_parts.append(tube(0.018, 0.028, (0.0, 0.212, NUB_Z), verts=14,
                       name="collar"))
body_parts.append(tube(0.011, 0.048, (0.0, 0.248, NUB_Z), verts=12,
                       name="nub"))
body_parts.append(cone(0.0055, 0.011, 0.026, (0.0, 0.272, NUB_Z), verts=12,
                       name="nub_tip"))     # tip lands exactly at MUZZLE_Y

# --- screen bezel: raked slab sunk into the top-rear deck + raised rim ------
# The slab's big face carries the screen; the rim stands 4mm above the slab so
# the quad (1mm proud of the slab) reads as an inset display, not a sticker.
body_parts.append(box((0.096, 0.064, 0.012), bez_local(0.0, 0.0, 0.0),
                      rot=(BEZ_TILT, 0.0, 0.0), bevel=0.003, name="bezel"))
for dy in (-0.025, 0.025):       # rim bars above/below the screen opening
    body_parts.append(box((0.096, 0.006, 0.004), bez_local(0.0, dy, 0.008),
                          rot=(BEZ_TILT, 0.0, 0.0), name="rim"))
for dx in (-0.045, 0.045):       # rim bars left/right of the opening
    body_parts.append(box((0.006, 0.044, 0.004), bez_local(dx, 0.0, 0.008),
                          rot=(BEZ_TILT, 0.0, 0.0), name="rim"))

# --- coil boss: the fixed mount the spinning coil appears bolted to ---------
body_parts.append(xtube(0.019, 0.014, (-0.057, COIL_POS.y, COIL_POS.z),
                        verts=12, name="coil_boss"))

# --- grip: raked one-hand pistol grip + trigger bar (rubber) ----------------
grip_parts.append(box((0.046, 0.060, 0.120), (0.0, -0.010, -0.030),
                      rot=(math.radians(-12.0), 0.0, 0.0),
                      bevel=0.012, name="grip"))
grip_parts.append(box((0.026, 0.012, 0.040), (0.0, 0.045, 0.002),
                      bevel=0.004, name="trigger"))

body = join(body_parts, "viewmodel_multitool_body", HEX_BODY, 0.55, 0.0)
grip = join(grip_parts, "viewmodel_multitool_grip", HEX_GRIP, 0.85, 0.0)

# --- screen: ONE flat quad, 2 tris, explicit full-square UVs ----------------
bpy.ops.mesh.primitive_plane_add(size=1.0)
screen_ob = bpy.context.active_object
screen_ob.scale = (0.080, 0.040, 1.0)   # plane verts are +/-0.5, so this
                                        # yields 0.080 x 0.040 m - 2:1 aspect
_sel([screen_ob])
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
me = screen_ob.data
uv = me.uv_layers.active or me.uv_layers.new(name="UVMap")
for loop in me.loops:
    co = me.vertices[loop.vertex_index].co
    # u: -X -> 0 (player's left), +X -> 1. v (Blender): -Y -> 0, +Y -> 1;
    # glTF flips v, so in Godot the raked-up +Y edge (the readable top) is
    # v=0 and v runs top->bottom, matching the 256x128 SubViewport.
    uv.data[loop.index].uv = (0.0 if co.x < 0.0 else 1.0,
                              0.0 if co.y < 0.0 else 1.0)
assert len(me.polygons) == 1 and len(me.vertices) == 4, "screen must be a quad"
screen_ob.rotation_euler = (BEZ_TILT, 0.0, 0.0)
screen_ob.location = SCREEN_C
screen = join([screen_ob], "viewmodel_multitool_screen", HEX_SCREEN, 0.40, 0.0)

# --- coil: torus + hub + 3 spokes + end nut, built AT THE ORIGIN so the ------
# --- object origin lands exactly at the coil centre, then moved into place.
# --- Location is NOT applied: Godot spins this node in place about local X.
coil_parts = []
bpy.ops.mesh.primitive_torus_add(major_radius=0.034, minor_radius=0.011,
                                 major_segments=16, minor_segments=6,
                                 location=(0.0, 0.0, 0.0),
                                 rotation=(0.0, math.radians(90.0), 0.0))
torus = bpy.context.active_object
torus.name = "coil_torus"
coil_parts.append(torus)
coil_parts.append(xtube(0.012, 0.036, (0.0, 0.0, 0.0), verts=10, name="hub"))
for k in range(3):                       # spokes make the spin visible
    a = math.radians(k * 120.0)
    coil_parts.append(box((0.008, 0.009, 0.033),
                          (0.0, -0.0175 * math.sin(a), 0.0175 * math.cos(a)),
                          rot=(a, 0.0, 0.0), name="spoke"))
coil_parts.append(xtube(0.0075, 0.009, (-0.0205, 0.0, 0.0), verts=6,
                        name="nut"))
_sel([torus] + coil_parts[1:])
bpy.ops.object.join()
coil = bpy.context.active_object
coil.name = "viewmodel_multitool_coil"
coil.data.name = "viewmodel_multitool_coil_mesh"
_sel([coil])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
coil.location = COIL_POS
# Force the depsgraph so coil.matrix_world reflects the location just set —
# in background mode it stays stale otherwise and the bounds below lie.
bpy.context.view_layer.update()
mat = C.make_material("mat_viewmodel_multitool_coil", HEX_COIL, 0.30, 0.0)
coil.data.materials.clear()
coil.data.materials.append(mat)
# The .glb material is only a fallback; Godot overrides the coil with the
# emissive zap shader so it can brighten and spin when the tool fires.
mat.node_tree.nodes["Principled BSDF"] \
    .inputs["Emission Color"].default_value = C.hex_to_rgba(HEX_COIL)
mat.node_tree.nodes["Principled BSDF"] \
    .inputs["Emission Strength"].default_value = 1.0

objs = [body, grip, screen, coil]

tris = 0
per = []
for o in objs:
    o.data.calc_loop_triangles()
    n = len(o.data.loop_triangles)
    per.append((o.name, n))
    tris += n

# Report the real bounds so the Godot scene's markers can be checked against
# the model rather than guessed at. Computed from the vertices, not bound_box:
# the coil's bound_box is stale after the join in background mode.
mn = mathutils.Vector((1e9, 1e9, 1e9))
mx = mathutils.Vector((-1e9, -1e9, -1e9))
for o in objs:
    for vert in o.data.vertices:
        v = o.matrix_world @ vert.co
        mn = mathutils.Vector((min(mn.x, v.x), min(mn.y, v.y), min(mn.z, v.z)))
        mx = mathutils.Vector((max(mx.x, v.x), max(mx.y, v.y), max(mx.z, v.z)))

C.export_gltf(objs, OUT, root)

print("MULTITOOL_OK  tris=%d" % tris)
for name, n in per:
    print("  %-30s tris=%d" % (name, n))
print("  blender bounds  min=(%.3f, %.3f, %.3f)  max=(%.3f, %.3f, %.3f)"
      % (mn.x, mn.y, mn.z, mx.x, mx.y, mx.z))
print("  godot bounds    x=[%.3f, %.3f]  y=[%.3f, %.3f]  z=[%.3f, %.3f]"
      % (mn.x, mx.x, mn.z, mx.z, -mx.y, -mn.y))
print("  godot muzzle (nub tip)         = (0.000, %.3f, %.3f)"
      % (NUB_Z, -MUZZLE_Y))
print("  godot screen centre            = (%.3f, %.3f, %.3f)"
      % (SCREEN_C.x, SCREEN_C.z, -SCREEN_C.y))
print("  godot screen rotation (deg)    = (-45.0, 0.0, 0.0)"
      "  [euler for a +Z-facing quad; faces up-and-backward]")
print("  godot coil origin              = (%.3f, %.3f, %.3f)  spin axis ="
      " local X" % (COIL_POS.x, COIL_POS.z, -COIL_POS.y))
print("MULTITOOL_DONE")
