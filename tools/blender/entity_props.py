"""THE FOUR SPAWNABLE ENTITIES — radio, lamp, sittable chair, explosive barrel.

    tools/bin/blend.sh tools/blender/entity_props.py
    tools/bin/import.sh

Re-runnable; regenerates all four .glb files and their sidecars from scratch.

WHY THEY LIVE IN `assets/entities/` AND NOT `assets/props/`. A prop wears ONE
shared `mat_prop_<kind>.tres` over its whole mesh (props_lib.py's header spells
that rule out), and none of these four survives it: a radio is a plastic case
with a metal grille and a lit dial, a lamp is a steel stand with a glass bulb, a
barrel is steel with hazard bands. They are the same KIND of asset the tool
entities are — multi-material, baked, sidecar of the prop shape — so they come
off `tool_lib.py` and load through `ToolEntity`, which also puts them in group
`prop` and therefore makes every existing tool work on them for free.

Ids are `ent_*` rather than `tool_*` because nothing spawns these but the
player, through the spawn menu's ENTITIES tab.

MASS IS MEASURED, never typed. Every group below is either a solid (mass =
measured watertight volume x its density) or a SHELL (mass = measured surface
area x wall thickness x density) — the second is why the explosive barrel comes
out at a believable 20-odd kg instead of the 100 kg a solid-walled drum would
weigh.

EACH ONE DOES SOMETHING, and the geometry is built so that it can:
  * the radio has a separate `lamp` group, so `scripts/entities/radio.gd` can
    light exactly that surface when it is switched on (hard rule 6);
  * the lamp has a separate `bulb` group for the same reason, plus a shade deep
    enough that the pooled OmniLight3D sits inside it and the housing occludes;
  * the chair's sidecar carries a `seat` point and a `dismount` offset, so the
    seating code is not guessing where a person goes;
  * the barrel's sidecar carries `blast_radius`/`blast_strength`, which
    `scripts/entities/explosive_barrel.gd` feeds straight into the EXISTING
    dynamite blast rather than into a second explosion.
"""
import sys, os, math

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import props_lib as P
import tool_lib as T
import bpy

root = C.root_arg()
C.wipe()
P.clear_scene()


# ====================================================================== radio =
def make_radio():
    """A chunky yard radio: moulded case, speaker grille, tuning dial, carry
    handle, two knobs, stub aerial. 0.36 x 0.16 x 0.25 m."""
    W, D, H = 0.36, 0.15, 0.22
    front = D * 0.5

    case = [P.box((W, D, H), (0.0, 0.0, 0.0), "case")]
    # Everything below TOUCHES the case and never enters it, so the summed
    # volume is the real volume (props_lib's honesty rule).
    grille = [P.box((0.185, 0.014, 0.145), (-0.072, front + 0.007, 0.0), "grille")]
    for i in range(4):
        grille.append(P.box((0.185, 0.006, 0.008),
                            (-0.072, front + 0.017, -0.045 + i * 0.030), "bar_%d" % i))

    trim = [
        # dial window bezel
        P.box((0.115, 0.012, 0.062), (0.100, front + 0.006, 0.052), "bezel"),
        # carry handle: two posts and a bar across the top
        P.box((0.016, 0.016, 0.052), (-0.115, 0.0, H * 0.5 + 0.026), "post_l"),
        P.box((0.016, 0.016, 0.052), (0.115, 0.0, H * 0.5 + 0.026), "post_r"),
        P.box((0.246, 0.020, 0.016), (0.0, 0.0, H * 0.5 + 0.060), "handle"),
        # stub aerial
        P.cyl(0.007, 0.30, (0.150, -0.045, H * 0.5 + 0.150), 8, "aerial", "z"),
    ]
    knobs = [
        P.cyl(0.028, 0.020, (0.075, front + 0.010, -0.055), 12, "knob_a", "y"),
        P.cyl(0.028, 0.020, (0.148, front + 0.010, -0.055), 12, "knob_b", "y"),
    ]
    # THE ONE SURFACE THE GAME SWITCHES. Its own group and its own material, so
    # `radio.gd` lights it and nothing else when the radio is on.
    lamp = [P.box((0.095, 0.010, 0.044), (0.100, front + 0.013, 0.052), "dial")]

    return T.emit_entity(
        "ent_radio",
        [T.group(case, "case", "plastic_b", density=T.DENSITY["plastic"], roughness=0.34),
         T.group(grille + knobs, "grille", "rubber", density=T.DENSITY["plastic"], roughness=0.55),
         T.group(trim, "trim", "metal", density=T.DENSITY["metal"], metallic=1.0),
         T.group(lamp, "lamp", "zap", density=T.DENSITY["plastic"], roughness=0.25)],
        P.Cbox((W, D + 0.03, H)),
        "Radio", kind="plastic", root=root,
        notes="switch with E; the dial surface is the on/off tell (hard rule 6)",
        surfaces=["case", "grille", "trim", "lamp"],
        lit_surface="lamp",
        interact="toggle",
        # THE POINT WHOSE COLOUR IS THE STATE, in the entity's own space (Godot
        # axes, origin at the bbox centre). Published rather than left for a
        # scenario to work out, because the bbox centre is NOT the case centre -
        # the aerial and the handle drag it up and back - and a test that
        # guesses lands on the case and measures nothing.
        tell_at=[0.100, -0.098, -0.088],
    )


# ======================================================================= lamp =
def make_lamp():
    """A site lamp: weighted disc base, mast, bell shade, bulb. 1.06 m tall."""
    BASE_R, BASE_H = 0.160, 0.060
    MAST_R, MAST_H = 0.024, 0.950
    SHADE_TOP, SHADE_BOT, SHADE_H = 0.075, 0.185, 0.200
    z_base = BASE_H * 0.5
    z_mast = BASE_H + MAST_H * 0.5
    z_shade = BASE_H + MAST_H + SHADE_H * 0.5 - 0.02

    stand = [
        P.cyl(BASE_R, BASE_H, (0.0, 0.0, z_base), 24, "base", "z"),
        P.cyl(MAST_R, MAST_H, (0.0, 0.0, z_mast), 12, "mast", "z"),
        # A collar where the mast meets the shade, so the two solids only touch.
        P.ring(0.040, MAST_R, 0.030, (0.0, 0.0, BASE_H + MAST_H - 0.015), 12, "collar", "z"),
    ]
    # The shade is a real open cone shell, so its mass is the sheet steel it is
    # made of and not a solid cone of metal.
    shade_outer = P.cone(SHADE_BOT, SHADE_TOP, SHADE_H, (0.0, 0.0, z_shade), 24, "shade")
    shade_in = P.cone(SHADE_BOT - 0.004, SHADE_TOP - 0.004, SHADE_H + 0.02,
                      (0.0, 0.0, z_shade - 0.004), 24, "shade_in")
    P.boolean(shade_outer, shade_in, "DIFFERENCE")
    stand.append(shade_outer)

    # THE BULB IS INSIDE THE SHADE, which is correct and which means you cannot
    # see it: the player's eye is 1.70 m up and the shade rim is at about 1.0 m,
    # so every angle a player has looks DOWN onto the housing. A lamp whose
    # "switched on" tell is invisible fails hard rule 6 however honest it is.
    # So the lit group is the bulb AND a lens collar standing 33 mm proud of the
    # shade's widest point, which is in view from every angle a player has.
    rim_z = z_shade - SHADE_H * 0.5
    bulb = [
        P.uvsphere(0.052, (0.0, 0.0, z_shade - 0.020), "bulb", 16, 10),
        P.ring(SHADE_BOT + 0.033, SHADE_BOT, 0.050, (0.0, 0.0, rim_z + 0.025),
               24, "lens", "z"),
    ]

    top = BASE_H + MAST_H + SHADE_H - 0.02
    return T.emit_entity(
        "ent_lamp",
        [T.group(stand, "stand", "metal", density=T.DENSITY["metal"], metallic=1.0),
         T.group(bulb, "bulb", "cord", density=T.DENSITY["plastic"], roughness=0.15,
                 emission=0.0)],
        [P.Ccyl(BASE_R, BASE_H, "z", (0.0, 0.0, z_base)),
         P.Ccyl(MAST_R + 0.01, MAST_H, "z", (0.0, 0.0, z_mast)),
         # The shade collider covers the lens collar too, so nothing about the
         # lamp is 33 mm wider than the thing you can bump into.
         P.Ccyl(SHADE_BOT + 0.035, SHADE_H, "z", (0.0, 0.0, z_shade))],
        "Work Lamp", kind="metal", root=root,
        notes="switch with E; lights from a pooled OmniLight3D (ART_DIRECTION §4 caps realtime lights at 8)",
        surfaces=["stand", "bulb"],
        lit_surface="bulb",
        interact="toggle",
        # Where the pooled light hangs, in the entity's own space (Godot axes).
        # Inside the shade, so the housing occludes it exactly as a real one does.
        light_at=[0.0, round(z_shade - 0.02 - top * 0.5, 5), 0.0],
        light_range=7.5,
        # 2.0, DOWN FROM 2.6, AND THE OTHER HALF OF THE FIX IS IN LightPool.
        # The bulb hangs 1.05 m over the concrete, so the plaza directly under a
        # lit lamp is the closest thing in the yard to a point light, and
        # ART_DIRECTION.md 2.4's ceiling (#f2f3f0) exempts nothing - not an
        # emissive, not a fixture, and not the ground a fixture is standing on.
        # It went over when the plaza was retextured: `mat_concrete_plaza`
        # carries an `albedo_color` ABOVE 1.0 (1.1125, the reciprocal of its
        # micro layer's mean) so that its AVERAGE lands on the palette, which
        # means its bright texels are brighter than the flat slab this number
        # was chosen against. Measured on the projected point 0.40 m from the
        # mast: rgb(174,174,167) unlit -> rgb(249,242,224) lit, against a 246
        # bar. LightPool also moved `omni_attenuation` 1.0 -> 2.0 (true inverse
        # square).
        #
        # 1.6 IS WHAT THE HEADROOM ALLOWS, and it is arithmetic rather than
        # taste. Sunlit plaza sits at about 0.60 of scene linear and 2.4's
        # ceiling is 1.32 after the 0.7 tonemap exposure, so a lamp standing on
        # it may add at most ~0.72 anywhere a player can see. Measured at
        # energy 2.0 the brightest patch of plaza within 2 m of the mast (0.30 m
        # out, i.e. 1.09 m from the bulb) took 0.736 - just over the whole
        # allowance, reading rgb(248,239,222) against the 246 bar. 1.6 puts it
        # at about 0.59 with roughly a sixth of the budget left for a bright
        # texel, and `entity_lamp` measures 40 patches of plaza round the lamp
        # every run rather than the one projected point that used to hide it.
        light_energy=1.6,
        # The lens collar, in the entity's own space: the point whose colour
        # says whether the lamp is on. See the note beside `bulb` above.
        tell_at=[round(SHADE_BOT + 0.020, 5),
                 round(rim_z + 0.025 - top * 0.5, 5), 0.0],
    )


# ====================================================================== chair =
def make_chair():
    """A plain workshop chair you can sit in: four legs, a seat, a back."""
    SEAT_W, SEAT_D, SEAT_T = 0.44, 0.42, 0.055
    SEAT_Z = 0.455
    LEG = 0.048
    BACK_H, BACK_T = 0.42, 0.055
    leg_x = SEAT_W * 0.5 - LEG * 0.5 - 0.015
    leg_y = SEAT_D * 0.5 - LEG * 0.5 - 0.015

    metal = []
    for sx in (-1, 1):
        for sy in (-1, 1):
            metal.append(P.box((LEG, LEG, SEAT_Z - SEAT_T * 0.5),
                               (sx * leg_x, sy * leg_y, (SEAT_Z - SEAT_T * 0.5) * 0.5),
                               "leg"))
    # A stretcher between the front and back legs on each side.
    for sx in (-1, 1):
        metal.append(P.box((0.030, leg_y * 2.0 - LEG, 0.030),
                           (sx * leg_x, 0.0, 0.145), "stretcher"))
    # The uprights that carry the back, standing on the seat's rear edge.
    back_y = -(SEAT_D * 0.5 - BACK_T * 0.5)
    for sx in (-1, 1):
        metal.append(P.box((0.034, 0.034, BACK_H),
                           (sx * leg_x, back_y, SEAT_Z + SEAT_T * 0.5 + BACK_H * 0.5),
                           "upright"))

    wood = [P.box((SEAT_W, SEAT_D, SEAT_T), (0.0, 0.0, SEAT_Z), "seat")]
    for i in range(3):
        wood.append(P.box((SEAT_W - 0.08, BACK_T, 0.075),
                          (0.0, back_y, SEAT_Z + SEAT_T * 0.5 + 0.115 + i * 0.130),
                          "slat_%d" % i))

    top = SEAT_Z + SEAT_T * 0.5 + BACK_H
    # THE SEAT POINT, in Godot axes relative to the mesh's centred origin, so
    # `chair.gd` does not have to guess where a person's backside goes. Blender
    # (x, y, z) -> Godot (x, z, -y), and the origin ends up at the bbox centre,
    # i.e. `top * 0.5` above the floor.
    seat_top = SEAT_Z + SEAT_T * 0.5
    return T.emit_entity(
        "ent_chair",
        [T.group(wood, "wood", "wood", density=T.DENSITY["wood"], roughness=0.75),
         T.group(metal, "frame", "metal", density=T.DENSITY["metal"], metallic=1.0)],
        [P.Cbox((SEAT_W, SEAT_D, SEAT_T), (0.0, 0.0, SEAT_Z)),
         P.Cbox((SEAT_W, BACK_T + 0.02, BACK_H),
                (0.0, back_y, SEAT_Z + SEAT_T * 0.5 + BACK_H * 0.5)),
         P.Cbox((SEAT_W, SEAT_D, SEAT_Z - SEAT_T),
                (0.0, 0.0, (SEAT_Z - SEAT_T) * 0.5))],
        "Chair", kind="wood", root=root,
        notes="press E to sit, E or SPACE to get up",
        surfaces=["wood", "frame"],
        interact="sit",
        seat_at=[0.0, round(seat_top - top * 0.5, 5), 0.0],
        # Which way the sitter faces, in the entity's own space: away from the
        # backrest. Blender -Y is the front of the chair, which is Godot +Z.
        face_dir=[0.0, 0.0, 1.0],
        dismount=[0.75, round(-top * 0.5, 5), 0.30],
    )


# ============================================================ explosive barrel =
def make_barrel():
    """A 0.6 x 0.9 m steel drum with hazard bands, a ROLLED RIM at each end.
    Detonates when damaged.

    THE RIM IS THE SAME TREATMENT THE EIGHT LIBRARY DRUMS GOT, and it is here
    because it was the only barrel-shaped object in the game without one: the
    edge-geometry wave rebuilt `props_containers.drum()` and `props_core`'s
    barrels and could not touch entity assets, and its handoff said so. The
    proportions are that wave's, not new ones — `props_containers.RIM_R_FACTOR`
    1.8 x the rib's radius and `RIM_W_FACTOR` 1.2 x its width — so the rim is the
    proudest band on the drum, which is what a chime is. A rim at the ribs'
    radius never reaches the outline and is not a rim; that wave measured its own
    first attempt at ONE PERCENT of silhouette change and threw it away.

    HOW FAR IT MAY STAND OUT IS FIXED BY THE COLLIDER, not by taste. A drum
    collides as its BODY (`P.Ccyl(R, H)`), because one that collides as its
    widest ring is a drum you cannot rest anything against, and the mesh/collider
    gap is fenced at `max(0.05 m, 12%)` of the extent. Solving that for a band of
    proud `p` on radius `r` gives `p <= max(0.025, 0.136 r)` = 0.0408 m here; the
    rim stands 0.0324 m proud, inside it with 21% to spare.

    MASS FOLLOWS, HONESTLY. The steel group is a SHELL (`shell=(0.0012, 7800.0)`
    in `emit_entity` below): its mass is the measured SURFACE AREA times 1.2 mm
    of plate times 7800 kg/m^3, so two more bands of steel weigh what two more
    bands of steel weigh and nothing is typed in.
    """
    R, H = 0.30, 0.90
    WALL = 0.006
    RIB_R, RIB_W = 0.018, 0.038
    RIM_R = RIB_R * 1.8
    RIM_W = RIB_W * 1.2

    shell = P.tube(R, WALL, H, (0.0, 0.0, 0.0), 28, "shell", "z")
    lid = P.cyl(R, WALL, (0.0, 0.0, (H - WALL) * 0.5), 28, "lid", "z")
    floor = P.cyl(R, WALL, (0.0, 0.0, -(H - WALL) * 0.5), 28, "floor", "z")
    ribs = []
    for z in (-0.24, 0.24):
        rib = P.ring(R + RIB_R, R, RIB_W, (0.0, 0.0, z), 28, "rib", "z")
        ribs.append(rib)
    # The rolled rim at each end: inner radius exactly the shell's outer radius,
    # so it hugs the drum without intersecting it, and flush with the head so it
    # ENDS the form rather than decorating it.
    rims = []
    for s_ in (-1, 1):
        rims.append(P.ring(R + RIM_R, R, RIM_W,
                           (0.0, 0.0, s_ * (H * 0.5 - RIM_W * 0.5)), 28, "rim", "z"))
    steel = [shell, lid, floor] + ribs + rims

    # Two hazard bands, standing just proud of the drum so the solids only touch.
    bands = []
    for z in (-0.09, 0.09):
        bands.append(P.ring(R + 0.010, R, 0.075, (0.0, 0.0, z), 28, "band", "z"))
    # A bung on the lid, which is the bit that reads as "this one is not water".
    caps = [P.cyl(0.055, 0.026, (0.115, 0.0, H * 0.5 + 0.013), 12, "bung", "z")]

    return T.emit_entity(
        "ent_barrel_explosive",
        [T.group(steel, "steel", "metal", shell=(0.0012, 7800.0), metallic=1.0),
         T.group(bands, "hazard", "plastic_r", density=T.DENSITY["plastic"], roughness=0.30),
         T.group(caps, "cap", "zap", density=T.DENSITY["metal"], metallic=1.0,
                 roughness=0.35)],
        P.Ccyl(R, H, "z"),
        "Explosive Barrel", kind="metal", root=root,
        notes="detonates on a hard impact or when caught in another blast; "
              "reuses DynamiteLink's blast, it does not have one of its own",
        surfaces=["steel", "hazard", "cap"],
        interact="explode",
        # Straight into DynamiteLink.explode(); a barrel is a bigger charge than
        # a stick, but well inside the tool's own RADIUS_MAX/STRENGTH_MAX.
        blast_radius=7.0,
        blast_strength=2600.0,
        # The impact speed that sets it off. A dropped barrel bouncing on the
        # plaza does about 4 m/s; a crate thrown by the Grip Beam arrives at 18.
        trigger_speed=5.5,
    )


for fn in (make_radio, make_lamp, make_chair, make_barrel):
    fn()

T.summary("ENTITY_PROPS")
