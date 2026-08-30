"""The three arms of the weapons wave — Slug Pistol, Slug Rifle, Yard Sledge.

    tools/bin/blend.sh tools/blender/viewmodel_firearms.py
    tools/bin/import.sh

Re-runnable; regenerates all three .glb files in assets/viewmodels/ from
scratch. One script rather than three because they are one family and the
proportions only mean anything against each other: the pistol's barrel is the
rifle's barrel cut down, the two wear the same breech block, and the sledge is
the same grip on a shaft. Three files would be three places for that to drift.

DESIGN NOTES (deadpan utilitarian per §1). These are NOT military weapons and
they are nobody else's: the Yard is a physics test facility and these are the
facility's own equipment, built to move mass about.

  * SLUG PISTOL — a powder-actuated slug driver, which is a real class of
    industrial tool (the thing that fires a stud into concrete), scaled up. A
    heavy short barrel, a square breech block with a charge band, a raked grip,
    a trigger guard. 0.30 m. Utterly plain: no rail, no sights, no accessories.
  * SLUG RIFLE — the same breech and the same bore on a 0.60 m barrel with a
    two-port muzzle brake, a shoulder stock and a fore grip. It is longer, and
    that is the ONLY thing that is different about it, which is the honest
    reading of "the same slug, more of it".
  * YARD SLEDGE — a sledgehammer. A steel head on a shaft with a rubber grip.
    Nothing else. The one weapon in the game with no mechanism in it at all.

THREE OBJECTS PER MODEL, ONE PER MATERIAL, the split the other viewmodels use,
because Godot hangs one `material_override` per MeshInstance3D:

    <name>_body   the metal                                    #8a8d92
    <name>_grip   grips, stock, shaft wrap (rubber)            #4a4c52
    <name>_coil   the charge band, and the sledge's paint band #ffb84a

THE COIL HEX IS §3's THRUSTER FLAME `#ffb84a` on all three, the same amber the
Punt Rig wears — see tools/blender/viewmodel_puntrig.py for why that hue and
not a new one. On the two guns it is a real charge band that burns when the
breech is loaded; on the sledge it is PAINT, which is what a yard marks its
tools with, and it brightens only because the shared material does.

ORIENTATION: +Y forward, +Z up in Blender; C.export_gltf's export_yup maps that
to Godot -Z forward / +Y up. Origin at the grip pivot on all three, same as the
Grip Beam and the Multi-Tool, so they hang off a ToolMount the same way.

SCALE: real tool scale. Heel-to-muzzle 0.30 / 0.86 m, and the sledge is 0.78 m
from grip heel to the top of the head. The Godot scene scales each on its Rig
node, so this file stays honest about metres per hard rule 2.

Conversion the report uses:
    Godot (x, y, z) = Blender (x, z, -y)
"""
import sys, os, math
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import bpy
import mathutils

root = C.root_arg()

HEX_BODY = C.PALETTE["trim"]        # #8a8d92
HEX_GRIP = C.PALETTE["dev_reg"]     # #4a4c52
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


def tube(radius, depth, loc=(0.0, 0.0, 0.0), verts=14, name="tube"):
    """Cylinder along +Y (the bore axis)."""
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth,
                                        vertices=verts, location=loc,
                                        rotation=(math.radians(90.0), 0.0, 0.0))
    ob = bpy.context.active_object
    ob.name = name
    return ob


def xtube(radius, depth, loc=(0.0, 0.0, 0.0), verts=10, name="xtube"):
    """Cylinder along X (bolt handle, pins)."""
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth,
                                        vertices=verts, location=loc,
                                        rotation=(0.0, math.radians(90.0), 0.0))
    ob = bpy.context.active_object
    ob.name = name
    return ob


def bore_ring(major, minor, y, z, verts=16, name="ring"):
    """Torus about the +Y bore axis, at (0, y, z)."""
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor,
                                     major_segments=verts, minor_segments=6,
                                     location=(0.0, y, z),
                                     rotation=(math.radians(90.0), 0.0, 0.0))
    ob = bpy.context.active_object
    ob.name = name
    return ob


def join(objs, name, hex_color, roughness, metallic=0.0, emissive=False):
    _sel(objs)
    if len(objs) > 1:
        bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = name
    ob.data.name = name + "_mesh"
    _sel([ob])
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    mat = C.make_material("mat_" + name, hex_color, roughness, metallic)
    if emissive:
        # A fallback only; Godot overrides the coil with the shared emissive
        # weapon-coil shader so it can charge and gutter.
        bsdf = mat.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Emission Color"].default_value = C.hex_to_rgba(hex_color)
        bsdf.inputs["Emission Strength"].default_value = 1.0
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    return ob


def report(tag, objs, out, extra):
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
    C.export_gltf(objs, out, root)
    print("%s_OK  tris=%d" % (tag, tris))
    for name, n in per:
        print("  %-30s tris=%d" % (name, n))
    print("  blender bounds  min=(%.3f, %.3f, %.3f)  max=(%.3f, %.3f, %.3f)"
          % (mn.x, mn.y, mn.z, mx.x, mx.y, mx.z))
    print("  godot bounds    x=[%.3f, %.3f]  y=[%.3f, %.3f]  z=[%.3f, %.3f]"
          % (mn.x, mx.x, mn.z, mx.z, -mx.y, -mn.y))
    for line in extra:
        print("  " + line)


# =========================================================== the slug pistol ==
def build_pistol():
    C.wipe()
    BORE_Z = 0.072          # bore axis height above the grip pivot
    MUZZLE_Y = 0.300        # the bore mouth
    body, grip, coil = [], [], []

    # breech block: the square lump the charge sits in
    body.append(box((0.046, 0.126, 0.084), (0.0, 0.062, BORE_Z),
                    bevel=0.008, name="breech"))
    # ejection port lip on +X, so the block is not a plain brick
    body.append(box((0.008, 0.052, 0.024), (0.0265, 0.078, BORE_Z + 0.020),
                    bevel=0.003, name="port"))
    # heavy short barrel + a stepped muzzle collar
    body.append(tube(0.020, 0.148, (0.0, 0.198, BORE_Z), verts=14, name="barrel"))
    body.append(tube(0.026, 0.026, (0.0, 0.287, BORE_Z), verts=16, name="collar"))
    # rear sight blade and a front post: the only two features on it
    body.append(box((0.026, 0.008, 0.014), (0.0, 0.016, BORE_Z + 0.048),
                    name="rear_sight"))
    body.append(box((0.007, 0.008, 0.016), (0.0, 0.258, BORE_Z + 0.026),
                    name="front_post"))
    # the charge block filling the grip, and a retaining pin
    body.append(box((0.030, 0.040, 0.086), (0.0, 0.000, BORE_Z - 0.088),
                    rot=(math.radians(-13.0), 0.0, 0.0), bevel=0.004,
                    name="charge_block"))
    body.append(xtube(0.005, 0.052, (0.0, 0.062, BORE_Z - 0.028), verts=8,
                      name="pin"))

    # the amber charge band around the breech
    coil.append(bore_ring(0.034, 0.0075, 0.108, BORE_Z, verts=18, name="band"))

    grip.append(box((0.038, 0.056, 0.126), (0.0, -0.004, BORE_Z - 0.098),
                    rot=(math.radians(-13.0), 0.0, 0.0), bevel=0.012,
                    name="grip"))
    grip.append(box((0.022, 0.010, 0.030), (0.0, 0.036, BORE_Z - 0.040),
                    bevel=0.003, name="trigger"))
    grip.append(box((0.026, 0.062, 0.010), (0.0, 0.030, BORE_Z - 0.062),
                    bevel=0.003, name="guard"))

    objs = [join(body, "viewmodel_slugpistol_body", HEX_BODY, 0.52, 0.0),
            join(grip, "viewmodel_slugpistol_grip", HEX_GRIP, 0.88, 0.0),
            join(coil, "viewmodel_slugpistol_coil", HEX_COIL, 0.35, 0.0,
                 emissive=True)]
    report("SLUGPISTOL", objs, "assets/viewmodels/viewmodel_slugpistol.glb",
           ["godot muzzle (bore mouth) = (0.000, %.3f, %.3f)" % (BORE_Z, -MUZZLE_Y)])


# ============================================================ the slug rifle ==
def build_rifle():
    C.wipe()
    BORE_Z = 0.086
    MUZZLE_Y = 0.860
    body, grip, coil = [], [], []

    # receiver: the pistol's breech block, longer
    body.append(box((0.048, 0.230, 0.088), (0.0, 0.150, BORE_Z),
                    bevel=0.008, name="receiver"))
    body.append(box((0.010, 0.090, 0.026), (0.0275, 0.190, BORE_Z + 0.022),
                    bevel=0.003, name="port"))
    # bolt handle out of the +X side, so it reads as a bolt gun and not a tube
    body.append(xtube(0.009, 0.052, (0.048, 0.108, BORE_Z + 0.018), verts=10,
                      name="bolt_arm"))
    body.append(xtube(0.017, 0.020, (0.080, 0.108, BORE_Z + 0.018), verts=12,
                      name="bolt_knob"))
    # the long heavy barrel, stepped down once
    body.append(tube(0.026, 0.230, (0.0, 0.378, BORE_Z), verts=16, name="barrel_h"))
    body.append(tube(0.020, 0.290, (0.0, 0.636, BORE_Z), verts=14, name="barrel_l"))
    # two-port muzzle brake: a block with a slot cut either side, done as three
    # boxes rather than a boolean - the ports read from the silhouette
    body.append(box((0.044, 0.020, 0.044), (0.0, 0.792, BORE_Z),
                    bevel=0.004, name="brake_a"))
    body.append(box((0.044, 0.020, 0.044), (0.0, 0.850, BORE_Z),
                    bevel=0.004, name="brake_b"))
    body.append(box((0.018, 0.078, 0.044), (0.0, 0.821, BORE_Z),
                    name="brake_web"))
    # top rail with a rear aperture and a front post
    body.append(box((0.026, 0.170, 0.010), (0.0, 0.160, BORE_Z + 0.050),
                    name="rail"))
    body.append(box((0.024, 0.008, 0.026), (0.0, 0.086, BORE_Z + 0.066),
                    name="rear_sight"))
    body.append(box((0.008, 0.008, 0.024), (0.0, 0.732, BORE_Z + 0.028),
                    name="front_post"))
    # the charge block under the receiver
    body.append(box((0.034, 0.062, 0.058), (0.0, 0.126, BORE_Z - 0.070),
                    bevel=0.005, name="charge_block"))

    coil.append(bore_ring(0.038, 0.0080, 0.246, BORE_Z, verts=18, name="band"))
    coil.append(bore_ring(0.028, 0.0060, 0.760, BORE_Z, verts=16, name="mouth"))

    # shoulder stock, running back and DOWN from the receiver, plus a butt pad
    grip.append(box((0.042, 0.220, 0.070), (0.0, -0.075, BORE_Z - 0.036),
                    rot=(math.radians(6.0), 0.0, 0.0), bevel=0.012,
                    name="stock"))
    grip.append(box((0.048, 0.018, 0.096), (0.0, -0.188, BORE_Z - 0.048),
                    bevel=0.010, name="butt"))
    grip.append(box((0.036, 0.052, 0.116), (0.0, 0.028, BORE_Z - 0.092),
                    rot=(math.radians(-11.0), 0.0, 0.0), bevel=0.012,
                    name="grip"))
    grip.append(box((0.022, 0.010, 0.030), (0.0, 0.062, BORE_Z - 0.040),
                    bevel=0.003, name="trigger"))
    grip.append(box((0.026, 0.062, 0.010), (0.0, 0.056, BORE_Z - 0.062),
                    bevel=0.003, name="guard"))
    grip.append(box((0.040, 0.150, 0.048), (0.0, 0.372, BORE_Z - 0.050),
                    bevel=0.010, name="fore_grip"))

    objs = [join(body, "viewmodel_slugrifle_body", HEX_BODY, 0.52, 0.0),
            join(grip, "viewmodel_slugrifle_grip", HEX_GRIP, 0.88, 0.0),
            join(coil, "viewmodel_slugrifle_coil", HEX_COIL, 0.35, 0.0,
                 emissive=True)]
    report("SLUGRIFLE", objs, "assets/viewmodels/viewmodel_slugrifle.glb",
           ["godot muzzle (brake mouth) = (0.000, %.3f, %.3f)" % (BORE_Z, -MUZZLE_Y)])


# ============================================================= the sledge ====
def build_sledge():
    C.wipe()
    # THE SHAFT RUNS +Y (forward) AND NOT +Z, so the tool hangs off the mount
    # exactly like the other three: the hand is at the origin and the working
    # end is out along -Z in Godot. It is carried at the port arms, which is
    # what a person walking with a sledge does anyway.
    HEAD_Y = 0.680          # centre of the head along the shaft
    STRIKE_Y = 0.780        # the face that does the work
    body, grip, coil = [], [], []

    # the head: a long steel block with both faces chamfered, plus the eye boss
    body.append(box((0.098, 0.190, 0.098), (0.0, HEAD_Y, 0.0),
                    bevel=0.012, name="head"))
    body.append(box((0.086, 0.020, 0.086), (0.0, STRIKE_Y - 0.010, 0.0),
                    bevel=0.006, name="strike_face"))
    body.append(box((0.086, 0.020, 0.086), (0.0, HEAD_Y - 0.100, 0.0),
                    bevel=0.006, name="peen_face"))
    body.append(tube(0.030, 0.116, (0.0, HEAD_Y, 0.0), verts=12, name="eye"))
    # the shaft: a plain steel tube from the hand to the head
    body.append(tube(0.019, 0.560, (0.0, 0.330, 0.0), verts=12, name="shaft"))
    body.append(tube(0.024, 0.030, (0.0, 0.578, 0.0), verts=12, name="collar"))

    # the yard's own paint band round the head, and a second at the hand end so
    # the tool reads as a matched pair with the other three from any angle
    coil.append(bore_ring(0.056, 0.0090, HEAD_Y + 0.062, 0.0, verts=18,
                          name="head_band"))
    coil.append(bore_ring(0.024, 0.0060, 0.140, 0.0, verts=14, name="hand_band"))

    grip.append(tube(0.026, 0.190, (0.0, 0.060, 0.0), verts=14, name="grip"))
    grip.append(tube(0.031, 0.024, (0.0, -0.040, 0.0), verts=14, name="butt"))

    objs = [join(body, "viewmodel_yardsledge_body", HEX_BODY, 0.50, 0.0),
            join(grip, "viewmodel_yardsledge_grip", HEX_GRIP, 0.92, 0.0),
            join(coil, "viewmodel_yardsledge_coil", HEX_COIL, 0.45, 0.0,
                 emissive=True)]
    report("YARDSLEDGE", objs, "assets/viewmodels/viewmodel_yardsledge.glb",
           ["godot strike face = (0.000, 0.000, %.3f)" % (-STRIKE_Y)])


build_pistol()
build_rifle()
build_sledge()
print("FIREARMS_DONE")
