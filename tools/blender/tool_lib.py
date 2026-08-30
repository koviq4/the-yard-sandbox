"""Shared export helpers for the TOOL ENTITY assets (`tool_*.py`).

A tool entity is the thing one of the sandbox tools SPAWNS — a powered wheel, a
thruster, a balloon, a button, a stick of dynamite. It is not a prop:

  * it does not live in `assets/props/` and the `Props` registry never sees it
    (that library is 93 hand-built props and its scenarios count them);
  * it is spawned by a tool, not by the spawn menu;
  * it carries tool-specific numbers (a wheel's rolling radius, a thruster's
    nozzle offset) that a prop sidecar has no field for.

So entities export to `assets/entities/` with a sidecar of the SAME shape the
prop registry reads — `mesh`, `material`, `mass`, `collision`, `size`,
`half_height` — plus whatever extra keys the owning tool wants. That way
`scripts/tools/tool_entity.gd` is a thin loader rather than a second registry,
and anyone who knows the prop sidecar already knows this one.

WHAT THIS FILE ADDS OVER `props_lib.py`, which it imports for every shape
primitive and for the collision DSL (`Cbox`/`Ccyl`/`Csph`):

1. **MIXED-MATERIAL PROPS ARE ALLOWED HERE, and they have to be.** A prop is one
   material by rule (props_lib's header: "One material per prop... colour
   variety comes from the four material kinds"), because a prop wears a SHARED
   `mat_prop_<kind>.tres` as a whole-mesh override. A wheel is a rubber tyre on
   a steel rim and a balloon is a latex envelope on a cord; painting either one
   colour throws away the read. Entities therefore bake their materials into the
   .glb — exactly what `viewmodel_*.py` and `player_body.py` already do for the
   same reason — as ONE object with several material slots, so the entity is
   still a single MeshInstance3D that the ghost preview can copy wholesale.

   The baked hexes are chosen so they RENDER as §3 says (see HEX below), and the
   sidecar additionally names a shared `.tres` per Blender material where one
   exists, so the Godot loader can hang the real shared resource on that surface
   and an entity's steel matches every other piece of steel in the yard exactly.

2. **MASS STAYS HONEST WITH MORE THAN ONE DENSITY.** Volume is measured per
   GROUP with `bmesh.calc_volume()` before anything is joined, and each group is
   multiplied by its own density. Nothing here invents a kilogram.

3. **SHELLS.** A gas balloon is not a solid ball of latex; modelling it as one
   would make a 0.6 m balloon weigh 200 kg. A group may declare
   `shell=(thickness_m, density)` instead of `density=`, and its mass is then
   its real measured SURFACE AREA times that thickness times that density —
   still derived from the mesh, never typed in.

Everything else follows props_lib's conventions exactly: author Z-up in metres,
origin ends up at the bounding-box centre, collision is authored in Blender
space and converted on the way out, `C.export_gltf()` handles the Y-up flip.
"""
import sys, os, math, json

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import props_lib as P
import bpy
import bmesh
import mathutils

OUT_DIR = "assets/entities"

## kg/m^3. The four from `_common.DENSITY` plus the ones only an entity needs.
## Rubber and latex are real bulk figures; they are here rather than in
## `_common.py` because no prop is made of either and that file is shared.
DENSITY = dict(C.DENSITY)
DENSITY["rubber"] = 1100.0     ## tyre carcass
DENSITY["latex"] = 950.0       ## balloon skin, used as a SHELL (see above)
DENSITY["cord"] = 260.0        ## braided string

## Hexes an entity may bake, and why each is the number it is.
##
## `metal`/`plastic_*`/`wood`/`concrete` are the ALBEDOS OF THE SHARED
## `.tres` FILES, not the raw §3 palette hexes, because those resources already
## carry the per-orientation gain the art/shadow wave measured (see the header of
## `assets/materials/mat_prop_metal.tres`). Baking the raw palette hex would make
## an entity's steel a visibly different grey from every steel prop next to it.
HEX = {
    "metal":     "#6c6d70",   # == mat_prop_metal.tres albedo -> renders #7d8288
    ## A NON-METALLIC STEEL, for entities whose steel is a large flat area
    ## rather than a fitting. `mat_prop_metal.tres`'s own header spends a
    ## paragraph on why metallic 1.0 CANNOT render §3's #7d8288 in this rig —
    ## at metallic 1.0 the albedo is the specular F0 and the only environment
    ## is the sky, so a downward or side-facing plate shows nothing and goes
    ## dark. Measured on the buggy's frame rails, baked at `metal` and metallic
    ## 1.0: rgb(68,73,81), i.e. **46% under §3's rgb(125,130,136)**. The shared
    ## `.tres` solves that with metallic 0.0 plus a strong explicit specular;
    ## this is the same choice for a baked entity material, which has no
    ## specular field to set — a plain diffuse grey at the albedo a lit face
    ## needs to COME OUT at #7d8288.
    "steel_matte": "#a8adb4",
    "plastic_r": "#c94f3d",   # == mat_prop_plastic.tres albedo (already on-palette)
    "plastic_b": "#3d6ec9",
    "plastic_y": "#d9b83a",
    "wood":      "#a07a4a",
    "concrete":  "#9a988e",
    "rubber":    "#4a4c52",   # §3 "dev registration marks" - the darkest value
                              # the bible offers short of hard rule 4's floor
    "cord":      "#d8d4c8",   # §3 balloon string
    "balloon_r": "#e05c6e",   # §3 balloon
    "balloon_b": "#4a90d9",
    "balloon_g": "#3fa66b",
    "flame":     "#ffb84a",   # §3 thruster flame, hot end
    "ember":     "#f25c3d",   # §3 thruster flame, cool end
    "zap":       "#f2d43d",   # §3 Multi-Tool zap
    "beam":      "#3db8f2",   # §3 Grip Beam / UI accent
    "slate":     "#2b2e33",   # §3 HUD panel
    "trim":      "#8a8d92",
}

## Blender material name -> the shared Godot resource that should replace it on
## that surface, when one exists. The loader falls back to the baked material if
## the name does not survive the glTF round trip, and the baked material is
## already tuned to render the same, so this is an upgrade and never a
## dependency.
SHARED = {
    "ent_metal": "res://assets/materials/mat_prop_metal.tres",
    "ent_plastic_r": "res://assets/materials/mat_prop_plastic.tres",
    "ent_wood": "res://assets/materials/mat_prop_wood.tres",
    "ent_concrete": "res://assets/materials/mat_prop_concrete.tres",
    "ent_cord": "res://assets/materials/mat_rope.tres",
}

_MANIFEST = []


# ---------------------------------------------------------------- shapes ----
def rotated(ob, euler_deg, loc=None):
    """Rotate an object about its own origin and BAKE the rotation, then move it.
    props_lib's primitives are all axis-aligned; spokes, fins and tread lugs are
    not, and a rotation left un-applied would be lost by `join()`."""
    ob.rotation_euler = tuple(math.radians(a) for a in euler_deg)
    P.select_only([ob])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    if loc is not None:
        ob.location = loc
    return ob


def radial(make, count, radius, axis="x", phase=0.0, spin=True):
    """Lay `count` copies of whatever `make(i, angle)` returns around `axis` at
    `radius`. Used for tread lugs, spokes and thruster fins — the three places an
    entity needs a ring of identical parts.

    `axis` names the Blender axis the ring is centred on; the parts are placed in
    the plane perpendicular to it. With `spin` the part is also rotated so its
    own local frame follows the ring (a tread lug must lie ALONG the tyre, not
    stay axis-aligned)."""
    out = []
    for i in range(count):
        a = phase + math.tau * i / count
        ob = make(i, a)
        if axis == "x":
            loc = (0.0, math.cos(a) * radius, math.sin(a) * radius)
            rot = (math.degrees(a), 0.0, 0.0)
        elif axis == "y":
            loc = (math.sin(a) * radius, 0.0, math.cos(a) * radius)
            rot = (0.0, math.degrees(a), 0.0)
        else:
            loc = (math.cos(a) * radius, math.sin(a) * radius, 0.0)
            rot = (0.0, 0.0, math.degrees(a))
        if spin:
            rotated(ob, rot)
        ob.location = loc
        out.append(ob)
    return out


def surface_area(ob):
    """Real triangulated surface area in m^2, for shell masses."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.transform(ob.matrix_world)
    a = sum(f.calc_area() for f in bm.faces)
    bm.free()
    return a


# ------------------------------------------------------------------ emit ----
def group(objs, name, hex_key, density=None, shell=None, roughness=None,
          metallic=0.0, emission=None):
    """One material's worth of an entity.

    Exactly one of `density` (a solid, mass = measured volume x density) or
    `shell` (a (thickness_m, density) pair, mass = measured area x t x density).
    """
    assert (density is None) != (shell is None), \
        "%s: give exactly one of density= or shell=" % name
    return dict(objs=list(objs), name=name, hex=HEX[hex_key], density=density,
                shell=shell, roughness=roughness, metallic=metallic,
                emission=emission)


def _material(g):
    rough = g["roughness"]
    if rough is None:
        rough = 0.45 if g["metallic"] else 0.7
    m = C.make_material("ent_" + g["name"], g["hex"], rough, g["metallic"])
    if g["emission"] is not None:
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Emission Color"].default_value = C.hex_to_rgba(g["hex"])
        bsdf.inputs["Emission Strength"].default_value = g["emission"]
    return m


def emit_entity(entity_id, groups, collision, display_name, kind="metal",
                notes="", root=None, tris_budget=3200, **extra):
    """Measure, mass, material, join, centre, export, sidecar. One call per
    entity. `kind` is the PHYSICS material kind (friction/bounce/clonk), which
    for a mixed-material entity is whatever it lands on: a wheel is `rubber` on
    the outside even though most of its mass is steel."""
    # `tool_` is something one of the sandbox tools spawns; `ent_` is something
    # the spawn menu's ENTITIES tab spawns (radio, lamp, chair, explosive
    # barrel). They are the same KIND of asset - multi-material, baked, sidecar
    # of the prop shape - and they load through the same `ToolEntity`, so they
    # share this exporter rather than growing a third one.
    # `npc_` joined them for the NPC wave's drone, which is the same kind of
    # asset for the same reasons (multi-material, baked, sidecar of the prop
    # shape, loaded through `ToolEntity` and therefore in group `prop`). It
    # exports to `assets/npc/` by setting `T.OUT_DIR` before calling this.
    assert (entity_id.startswith("tool_") or entity_id.startswith("ent_")
            or entity_id.startswith("npc_")), entity_id
    mass = 0.0
    parts = []
    breakdown = []
    for g in groups:
        ob = P.join(g["objs"], "grp_" + g["name"]) if len(g["objs"]) > 1 else g["objs"][0]
        ob.data.materials.clear()
        ob.data.materials.append(_material(g))
        if g["density"] is not None:
            v = P.mesh_volume(ob)
            if v <= 0.0:
                raise ValueError("%s/%s measured a non-positive volume (%.6f) - "
                                 "the parts are not watertight or their normals "
                                 "are inverted" % (entity_id, g["name"], v))
            m = v * g["density"]
            breakdown.append("%s %.2f kg (%.5f m3 solid)" % (g["name"], m, v))
        else:
            t, d = g["shell"]
            a = surface_area(ob)
            m = a * t * d
            breakdown.append("%s %.2f kg (%.4f m2 x %.1f mm shell)"
                             % (g["name"], m, a, t * 1000.0))
        mass += m
        parts.append(ob)

    ob = P.join(parts, entity_id)
    tris = P.tri_count(ob)
    if tris > tris_budget:
        raise ValueError("%s is %d tris, over the %d budget"
                         % (entity_id, tris, tris_budget))
    ext, centre = P.centre_origin(ob)
    godot_size = [round(ext.x, 5), round(ext.z, 5), round(ext.y, 5)]
    spec = P._collision_spec(collision, centre)

    out_rel = "%s/%s.glb" % (OUT_DIR, entity_id)
    C.export_gltf([ob], out_rel, root)

    meta = dict(
        id=entity_id,
        display_name=display_name,
        mesh="res://%s" % out_rel,
        material=kind,
        mass=round(mass, 3),
        tris=tris,
        size=godot_size,
        half_height=round(godot_size[1] * 0.5, 5),
        origin="center",
        collision=spec,
        shared_materials={g["name"]: SHARED["ent_" + g["name"]]
                          for g in groups if ("ent_" + g["name"]) in SHARED},
        mass_breakdown=breakdown,
        notes=notes,
    )
    meta.update(extra)
    path = os.path.join(root, OUT_DIR, entity_id + ".meta.json")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        json.dump(meta, f, indent=2)

    print("ENTITY_OK %-24s mass=%8.2f kg  tris=%4d  size=%s  col=%s"
          % (entity_id, mass, tris, godot_size, spec["shape"]))
    for b in breakdown:
        print("            %s" % b)
    _MANIFEST.append((entity_id, round(mass, 2), tris))
    P.clear_scene()
    return out_rel


def summary(tag):
    print("---- %s: %d entities ----" % (tag, len(_MANIFEST)))
    for row in _MANIFEST:
        print("MANIFEST %s|%.2f|%d" % row)
    print("%s_DONE" % tag)
