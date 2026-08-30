"""SUPERSEDED — the player's third-person body is the RIGGED HUMANOID now.

    THIS SCRIPT IS NO LONGER PART OF THE GAME. `scenes/player.tscn` does not
    instance `assets/character/player_body.glb` any more;
    `scripts/player/player_avatar.gd` builds the player's body out of
    `tools/blender/ragdoll_humanoid.py`'s rig — the same character the ragdolls
    and the civilians are — and animates it. It is kept, unchanged and still
    re-runnable, because the .glb it makes is the A/B baseline the animation
    wave was measured against and because hard rule 1 says an asset that cannot
    be regenerated does not exist. Do not wire it back in; see NOTES.md, "The
    animation wave".

The original header follows.

The player's third-person body — a BLOCKOUT, deliberately.

    tools/bin/blend.sh tools/blender/player_body.py
    tools/bin/import.sh

Re-runnable; regenerates assets/character/player_body.glb from scratch.

WHY A BLOCKOUT AND NOT A CHARACTER. The third-person camera needs something to
look at today; the rigged humanoid belongs to the ragdoll wave, which
ART_DIRECTION.md §5 specifies properly (11-body PhysicalBone setup, painted
albedo, friendly-neutral face). Building half a character now would either be
thrown away or, worse, kept. So this is honest boxes: correct height, correct
proportions, correct palette, no pretence. It reads as a person at a glance from
3 m and it will not be mistaken for finished work. NOTES.md carries the handoff.

PALETTE (§3 "Ragdoll clothing #3d5a80 #6e4a52 #5c6e4a - workwear tones"):
    cloth   #3d5a80   torso, shoulders, sleeves
    pants   #5c6e4a   pelvis, thighs, shins
    gear    #6e4a52   boots, gloves, belt
    cap     #4a4c52   the bible's darkest value (§2.4 floor is #1f2126)
    skin    #c39a6e   DERIVED, not invented: the wood hex #a07a4a lifted to a
                      1.22x tint. §3 has no skin entry and forbids new hues, so
                      the nearest warm palette entry is the honest parent.

ORIENTATION: Blender +Y forward, +Z up; C.export_gltf's export_yup maps that to
Godot -Z forward / +Y up, which is the direction a CharacterBody3D faces at
rotation.y = 0. Origin at the FEET (z = 0), matching scenes/player.tscn, whose
capsule sits at y = 0.9 with the origin on the ground.

HEIGHT: exactly 1.80 m to the top of the cap, matching Player.CAPSULE_HEIGHT.
The camera sits at Player.EYE_HEIGHT 1.70, i.e. INSIDE the head box (1.55-1.76),
which is why player.gd must render the body shadows-only in first person rather
than merely relying on it being behind the near plane.

ARMS are posed forward at chest height, both hands on the tool, because §5 calls
the Grip Beam "a chunky two-handed emitter". The right hand's tip position is
printed at the end of this script; scripts/player/player.gd carries it as
HAND_MUZZLE and hangs the third-person beam origin there. Keep the two in step.
"""
import sys, os, math
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import bpy
import mathutils

root = C.root_arg()
C.wipe()

OUT = "assets/character/player_body.glb"

HEX_CLOTH = "#3d5a80"
HEX_PANTS = "#5c6e4a"
HEX_GEAR = "#6e4a52"
HEX_CAP = C.PALETTE["dev_reg"]      # #4a4c52
HEX_SKIN = "#c39a6e"                # derived tint of C.PALETTE["wood"]

TOTAL_H = 1.80


# ------------------------------------------------------------------ helpers --
def _sel(objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]


def box(size, loc, rot=(0.0, 0.0, 0.0), bevel=0.012, name="box"):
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
        m.segments = 1
        m.limit_method = "ANGLE"
        bpy.ops.object.modifier_apply(modifier=m.name)
    return ob


def limb(size, base, length, pitch_deg, name):
    """A limb segment hanging from `base`, pitched forward about +X by
    `pitch_deg`. Returns (object, tip) so the next segment can start where this
    one ends - which is what keeps the arm a chain instead of four loose boxes."""
    a = math.radians(pitch_deg)
    # local -Z is "down the limb"; pitching about +X swings the tip toward +Y.
    d = (0.0, math.sin(a) * length, -math.cos(a) * length)
    mid = (base[0] + d[0] * 0.5, base[1] + d[1] * 0.5, base[2] + d[2] * 0.5)
    ob = box((size, size, length), mid, rot=(a, 0.0, 0.0), name=name)
    tip = (base[0] + d[0], base[1] + d[1], base[2] + d[2])
    return ob, tip


def join(objs, name, hex_color, roughness):
    _sel(objs)
    if len(objs) > 1:
        bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = name
    ob.data.materials.clear()
    ob.data.materials.append(C.make_material("mat_" + name, hex_color, roughness))
    bpy.ops.object.shade_flat()
    return ob


# -------------------------------------------------------------------- build --
# Legs -----------------------------------------------------------------------
pants = []
gear = []
for side in (-1.0, 1.0):
    hip_x = side * 0.105
    pants.append(box((0.17, 0.17, 0.46), (hip_x, 0.0, 0.69), name="thigh"))
    pants.append(box((0.14, 0.14, 0.38), (hip_x, 0.005, 0.29), name="shin"))
    gear.append(box((0.15, 0.27, 0.12), (hip_x, 0.035, 0.06), name="boot"))
pants.append(box((0.36, 0.23, 0.18), (0.0, 0.0, 1.01), name="pelvis"))
gear.append(box((0.38, 0.25, 0.07), (0.0, 0.0, 1.09), name="belt"))

# Torso ----------------------------------------------------------------------
cloth = []
cloth.append(box((0.42, 0.25, 0.44), (0.0, 0.0, 1.34), name="torso"))
cloth.append(box((0.50, 0.25, 0.13), (0.0, 0.0, 1.53), name="shoulders"))

# Arms: upper arm forward 22 deg, forearm forward 74 deg, so both hands finish
# in front of the chest on the tool.
hands = []
for side in (-1.0, 1.0):
    sh = (side * 0.28, 0.0, 1.50)
    up, elbow = limb(0.115, sh, 0.28, 22.0, "upper_arm")
    fore, wrist = limb(0.100, elbow, 0.27, 74.0, "forearm")
    cloth += [up, fore]
    # The hand: pulled a little toward the centreline, as both are on one tool.
    hand_x = side * 0.16
    hand = box((0.10, 0.13, 0.11), (hand_x, wrist[1] + 0.03, wrist[2]), name="hand")
    gear.append(hand)
    hands.append((hand_x, wrist[1] + 0.03, wrist[2]))

# Head -----------------------------------------------------------------------
skin = []
skin.append(box((0.11, 0.11, 0.07), (0.0, 0.0, 1.585), name="neck"))
skin.append(box((0.185, 0.205, 0.21), (0.0, 0.005, 1.655), name="head"))
cap = []
cap.append(box((0.195, 0.205, 0.05), (0.0, 0.005, 1.775), name="cap"))
cap.append(box((0.175, 0.09, 0.022), (0.0, 0.145, 1.762), name="cap_brim"))

objs = [
    join(cloth, "player_body_cloth", HEX_CLOTH, 0.80),
    join(pants, "player_body_pants", HEX_PANTS, 0.85),
    join(gear, "player_body_gear", HEX_GEAR, 0.70),
    join(skin, "player_body_skin", HEX_SKIN, 0.65),
    join(cap, "player_body_cap", HEX_CAP, 0.80),
]

# ------------------------------------------------------------------- export --
C.export_gltf(objs, OUT, root)

mn = [1e9, 1e9, 1e9]
mx = [-1e9, -1e9, -1e9]
tris = 0
for o in objs:
    o.data.calc_loop_triangles()
    tris += len(o.data.loop_triangles)
    for v in o.bound_box:
        w = o.matrix_world @ mathutils.Vector(v)
        for i in range(3):
            mn[i] = min(mn[i], w[i])
            mx[i] = max(mx[i], w[i])

# The right hand (side = +1.0 was built second) is the one the beam leaves from.
hand = hands[-1]
print("PLAYER_BODY_OK  tris~%d  objects=%d" % (tris, len(objs)))
print("  blender bounds  min=(%.3f, %.3f, %.3f)  max=(%.3f, %.3f, %.3f)"
      % (mn[0], mn[1], mn[2], mx[0], mx[1], mx[2]))
print("  height = %.3f m (target %.2f)" % (mx[2] - mn[2], TOTAL_H))
print("  godot bounds    x=[%.3f, %.3f]  y=[%.3f, %.3f]  z=[%.3f, %.3f]"
      % (mn[0], mx[0], mn[2], mx[2], -mx[1], -mn[1]))
print("  godot HAND_MUZZLE (right hand tip, +0.16 m forward of the fist) = "
      "Vector3(%.3f, %.3f, %.3f)" % (hand[0], hand[2], -(hand[1] + 0.16)))
print("PLAYER_BODY_DONE")
