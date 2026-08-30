"""CALIBRATION MESHES — the library's own "before", kept so a bar can never
drift. Re-runnable:

    tools/bin/blend.sh tools/blender/props_calib.py
    tools/bin/import.sh

THESE ARE NOT PROPS. They export to `assets/props/_calib/`, a subdirectory, and
they ship NO `.meta.json`, so `Props._scan()` never sees them: they are not in
the registry, not in the spawn menu, not spawnable and not saveable. They exist
for exactly one reader, `tests/scenarios/prop_surface.gd`, which hangs one in
the air beside the shipped prop and measures both in the same frame under the
same sun.

WHY. `prop_surface.gd` already carries its texture bar this way — section B
re-photographs every subject wearing the FLAT material the library shipped
before the materials wave, so "the textures did something" is re-proved on every
run instead of once by hand. A material can be swapped at runtime; GEOMETRY
cannot, so the edge-geometry wave's equivalent has to be a mesh, and this file
is it: the pre-wave bare extrusions, frozen, as the thing the new sections are
measured against.

Each mesh here is a VERBATIM copy of the builder it replaces, as that builder
stood before the edge-geometry wave. If you change one of these to make a check
pass, the check has stopped measuring anything.
"""
import sys, os, math

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import props_lib as P
import bpy

root = C.root_arg()
C.wipe()

OUT_DIR = "assets/props/_calib"


def emit_calib(ob, name, kind):
    """Centre, cube-project and export — the same treatment `props_lib.emit()`
    gives a real prop, minus the sidecar (so the registry never sees it) and
    minus the mass (so nothing can accidentally spawn one and weigh it)."""
    P.centre_origin(ob)
    if not P.unwrap_box(ob):
        raise ValueError("%s came out of unwrap_box() with no UV layer" % name)
    preset = C.MATERIAL_PRESET[kind]
    mat = C.make_material("mat_%s" % kind, preset["hex"], preset["roughness"],
                          preset["metallic"])
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    out = C.export_gltf([ob], "%s/%s.glb" % (OUT_DIR, name), root)
    print("CALIB_OK %-24s vol=%8.5f m3  tris=%4d" % (name, P.mesh_volume(ob),
                                                     P.tri_count(ob)))
    P.clear_scene()
    return out


# ------------------------------------------------------------------ girder --
def girder_plain():
    """`props_core.make_girder()` as it stood before the edge-geometry wave:
    two flange boxes and a web box, sharp-cornered, nothing on the web.
    0.042240 m3, 101.376 kg, 36 tris."""
    L, D, W = 4.0, 0.20, 0.20
    FL, WB = 0.02, 0.016
    parts = [
        P.box((L, W, FL), (0.0, 0.0, (D - FL) * 0.5), "flange_top"),
        P.box((L, W, FL), (0.0, 0.0, -(D - FL) * 0.5), "flange_bot"),
        P.box((L, WB, D - FL * 2.0), (0.0, 0.0, 0.0), "web"),
    ]
    return emit_calib(P.join(parts, "calib_girder_plain"),
                      "calib_girder_plain", "metal")


def channel_plain():
    """`props_structural.channel_section()` before the wave: one sharp C
    extrusion, 3.0 m, 180 x 90 mm, 9 mm wall. 0.009234 m3, 22.162 kg."""
    length, depth, width, wall = 3.0, 0.18, 0.09, 0.009
    hz, hy = depth * 0.5, width * 0.5
    prof = [(-hy, -hz), (hy, -hz), (hy, -hz + wall), (-hy + wall, -hz + wall),
            (-hy + wall, hz - wall), (hy, hz - wall), (hy, hz), (-hy, hz)]
    ob = P.prism(prof, length, name="calib_channel_plain", axis="x")
    return emit_calib(ob, "calib_channel_plain", "metal")


def box_section_plain():
    """`props_structural.box_section()` before the wave: a sharp-cornered,
    open-ended 150 mm square tube, 3.0 m, 8 mm wall. 0.013632 m3, 32.717 kg."""
    length, side, wall = 3.0, 0.15, 0.008
    h = side * 0.5
    i = h - wall
    ob = P.prism([(-h, -h), (h, -h), (h, h), (-h, h)], length,
                 name="calib_box_section_plain", axis="x")
    bore = P.prism([(-i, -i), (i, -i), (i, i), (-i, i)], length + 0.02,
                   name="bore", axis="x")
    P.boolean(ob, bore, "DIFFERENCE")
    return emit_calib(ob, "calib_box_section_plain", "metal")


# ------------------------------------------------------------------ barrel --
def drum_plain():
    """`props_containers.drum()` before the wave, at `prop_barrel_metal`'s
    numbers: a sealed shell with three rolling hoops and NO rolled rim.
    r 0.29, h 0.88, 12 mm wall. 0.028544 m3, 68.506 kg."""
    r, h, wall = 0.29, 0.88, 0.012
    shell = P.cyl(r, h, verts=32, name="shell")
    cav = P.cyl(r - wall, h - wall * 2.0, verts=32, name="cav")
    P.boolean(shell, cav, "DIFFERENCE")
    parts = [shell]
    for z in (-h * 0.33, 0.0, h * 0.33):
        parts.append(P.ring(r + 0.018, r, 0.04, (0.0, 0.0, z), 32, "hoop"))
    return emit_calib(P.join(parts, "calib_drum_plain"),
                      "calib_drum_plain", "metal")


# -------------------------------------------------------------------- pipe --
def pipe_plain():
    """`props_structural.pipe()` before the wave, at `prop_pipe_metal`'s
    numbers: a plain run with a flange ring at each end and nothing between
    them. r 0.16, 12 mm wall, 2.0 m. 0.023895 m3, 57.347 kg."""
    r, wall, length = 0.16, 0.012, 2.0
    parts = [P.tube(r, wall, length, verts=24, name="run", axis="x")]
    fr = r + max(0.015, r * 0.09)
    for s in (-1, 1):
        parts.append(P.ring(fr, r, 0.03, (s * (length * 0.5 - 0.015), 0.0, 0.0),
                            24, "flange", axis="x"))
    return emit_calib(P.join(parts, "calib_pipe_plain"),
                      "calib_pipe_plain", "metal")


# ---------------------------------------------------------- plastic drum --
def drum_plastic_2rib():
    """`props_core.make_barrel()` as it stood before the crosshair wave: the
    same sealed shell and the same rolled rims, with TWO moulded ribs instead of
    four. 0.048831 m3, 15.626 kg — which is the shipped sidecar this file's
    change replaced, to six decimal places, and that is the proof it is verbatim.

    It exists so `prop_surface` section A can put the old drum in the shipped
    drum's seat, on the same rectangle, in the same frame, and show it MISS the
    8.28 absolute bar the new one clears. The last-reds wave proved by quadrature
    that no texture could close that gap; this mesh is the other half of that
    argument, kept as geometry so it cannot drift."""
    R, H, WALL = 0.30, 0.90, 0.02
    RIB_R, RIB_W = 0.015, 0.035
    shell = P.cyl(R, H, name="shell", verts=32)
    cavity = P.cyl(R - WALL, H - WALL * 2.0, name="cavity", verts=32)
    P.boolean(shell, cavity, "DIFFERENCE")
    parts = [shell]
    for z in (-0.25, 0.25):
        parts.append(P.ring(R + RIB_R, R, RIB_W, (0.0, 0.0, z), 32, "rib"))
    rim_w, rim_r = RIB_W * 1.2, RIB_R * 1.8
    for s_ in (-1, 1):
        parts.append(P.ring(R + rim_r, R, rim_w,
                            (0.0, 0.0, s_ * (H * 0.5 - rim_w * 0.5)), 32, "rim"))
    return emit_calib(P.join(parts, "calib_drum_plastic_2rib"),
                      "calib_drum_plastic_2rib", "plastic")


for fn in (girder_plain, channel_plain, box_section_plain, drum_plain,
           pipe_plain, drum_plastic_2rib):
    fn()

print("PROPS_CALIB_DONE")
