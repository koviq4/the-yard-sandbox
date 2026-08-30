"""Shared helpers for every asset script. Import with:
    import sys, os; sys.path.append(os.path.dirname(__file__)); import _common as C
Conventions (ART_DIRECTION.md hard rule 2): glTF, 1 unit = 1 metre, -Z forward,
Y up, snake_case names, every prop ships collision + mass + physics material.
"""
import bpy, os, sys, json, math

PALETTE = {
    "wood":      "#a07a4a",
    "metal":     "#7d8288",
    "concrete":  "#9a988e",
    "plastic_r": "#c94f3d",
    "plastic_b": "#3d6ec9",
    "plastic_y": "#d9b83a",
    "dev_a":     "#c9c5b8",
    "dev_b":     "#d98e3a",
    "dev_line_a":"#7a766a",
    "dev_line_b":"#a86420",
    "dev_reg":   "#4a4c52",
    "white_wall":"#e8e8e2",
    "trim":      "#8a8d92",
    "grass":     "#6b8f3e",
    "grass_dry": "#8f9450",
    "plaza":     "#b0aea6",
}

# kg/m^3 - mass is computed from bounding volume so props of the same material
# in different sizes stay honest (hard rule 5).
DENSITY = {"wood": 480.0, "metal": 2400.0, "plastic": 320.0, "concrete": 1900.0}

def root_arg():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1:]
    if "--root" in argv:
        return argv[argv.index("--root") + 1]
    return os.getcwd()

def hex_to_rgba(h, a=1.0):
    h = h.lstrip("#")
    srgb = [int(h[i:i+2], 16) / 255.0 for i in (0, 2, 4)]
    # Blender wants linear
    lin = [(c / 12.92) if c <= 0.04045 else (((c + 0.055) / 1.055) ** 2.4) for c in srgb]
    return (lin[0], lin[1], lin[2], a)

def wipe():
    bpy.ops.wm.read_factory_settings(use_empty=True)

def make_material(name, hex_color, roughness=0.7, metallic=0.0):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = hex_to_rgba(hex_color)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    return m

MATERIAL_PRESET = {
    "wood":     dict(hex=PALETTE["wood"],     roughness=0.75, metallic=0.0),
    "metal":    dict(hex=PALETTE["metal"],    roughness=0.45, metallic=1.0),
    "plastic":  dict(hex=PALETTE["plastic_r"],roughness=0.30, metallic=0.0),
    "concrete": dict(hex=PALETTE["concrete"], roughness=0.85, metallic=0.0),
}

def phys_material(kind, color_hex=None):
    p = MATERIAL_PRESET[kind]
    return make_material("mat_" + kind, color_hex or p["hex"], p["roughness"], p["metallic"])

def export_gltf(objects, out_rel, root, apply_modifiers=True):
    """Export `objects` as one .glb.

    `apply_modifiers` is the glTF exporter's "Apply Modifiers", and it is a
    parameter rather than a constant for exactly one reason: **Blender's
    exporter refuses to write shape keys for a mesh whose modifiers it is
    applying** (it evaluates the mesh and the morph targets are gone with no
    error, only a warning nobody reads). The ragdoll's face is seven morph
    targets, so it exports with this off.

    Turning it off is safe for a mesh whose only remaining modifier is the
    ARMATURE — which the exporter never applies anyway, because that is what
    skinning is. Everything else in this project bakes its bevels and booleans
    with `modifier_apply` while it builds, so the flag is a no-op for them and
    the default stays True so no other script changes behaviour.
    """
    out = os.path.join(root, out_rel)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.export_scene.gltf(
        filepath=out, export_format="GLTF_SEPARATE" if False else "GLB",
        use_selection=True, export_yup=True, export_apply=apply_modifiers,
        export_morph=True, export_materials="EXPORT",
    )
    return out

def write_meta(name, root, **kw):
    """Sidecar physics metadata Godot reads at import time."""
    p = os.path.join(root, "assets", "props", name + ".meta.json")
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w") as f:
        json.dump(kw, f, indent=2)
    return p
