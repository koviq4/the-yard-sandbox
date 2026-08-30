extends SandboxTool
class_name GripBeam

## THE GRIP BEAM — the sandbox's manipulator. Original: no claw, no prongs, no
## borrowed name. It grabs a physics body onto a glowing beam, carries it where
## you look, pushes and pulls it along the beam, rotates it (free or snapped to
## 45 degrees), freezes it in mid-air and thaws it again.
##
## Mounted on the player's Head/Camera3D/ToolMount (scenes/grip_beam.tscn).
##
##   LMB (hold)      grab / carry, release to drop
##   wheel           push away / pull closer, clamped to MIN_DIST..MAX_DIST
##   E + mouse       rotate the held body instead of the camera
##   Shift + E       the same, snapped to exact multiples of 45 degrees
##   Ctrl + E        ...snapped in the frame of the PROP UNDER THE CROSSHAIR, so
##                   you can square a part to the machine you are building and
##                   not only to the world. Ctrl on its own previews it.
##   G               BUILD SNAP on/off — the positional half of Ctrl+E. The piece
##                   in the beam rides to a placement that is FLUSH against the
##                   face you are pointing at (or on the world grid), with a
##                   ghost of where it lands. Off by default, off again on G.
##   RMB while held  freeze in place and let go (it hangs, even mid-fall) — and
##                   it lands where you were POINTING, not where the spring got to
##   R               unfreeze whatever the crosshair is on
##
## It also owns §8's crosshair (scripts/tools/crosshair.gd), which dilates when
## the thing under it can be grabbed and closes into a grab icon once it latches.
##
## =====================================================================
##  HOW IT FEELS, AND WHY
## =====================================================================
## The held body is NEVER teleported. Every frame the tool computes a target
## TRANSFORM (where the grab point should be, and which way the body should be
## facing) and drives the body toward it with a critically-ish damped spring:
## a force through the centre of mass for position, a torque for orientation.
## The solver still owns the body, so it collides with the world the whole time —
## you can drag a crate along the ground, shove it into a wall, stack it on
## another prop, and let go mid-swing and watch it fly.
##
## MASS IS THE POINT. A force-based spring whose gain is proportional to mass
## tracks every prop identically, which feels dead. This one scales the spring
## gain by `mass_factor()` = (REF_MASS / m) ^ MASS_ALPHA, floored so that even a
## 760 kg concrete wedge stays controllable:
##
##     natural frequency  w_eff = FREQ * sqrt(k)      k = mass_factor
##     damping            kd    = 2 * ZETA * w_eff
##
## Steady-state lag while the beam sweeps at speed v is ~2v/w_eff, so a heavy
## prop trails the beam by a visibly larger distance than a light one and then
## arrives, rather than either snapping instantly or never catching up.
## tests/scenarios/grip_feel.gd measures that ratio on the running game.
##
## GRAVITY is compensated inside the spring rather than by switching
## `gravity_scale` off, so the body is a normal falling rigid body the instant it
## is released and the accel clamp still sees the true total demand.
##
## THE PLAYER IS EXCLUDED from the held body's collisions for exactly as long as
## it is held. Without that you can wedge a girder against your own capsule and
## either launch yourself or squeeze yourself through a wall; with it, the prop
## simply passes through you and nothing else changes.

# ---------------------------------------------------------------- reach ------
const MAX_REACH := 14.0            ## how far the crosshair can latch
const MIN_DIST := 1.45             ## nearer than this and the prop is in your face
const MAX_DIST := 9.0
const SCROLL_STEP := 0.55          ## metres per wheel notch

# ------------------------------------------------------- the linear spring ---
## THESE SIX ARE `static var`, NOT `const`, AND THAT IS THE ONLY REASON THEY ARE.
## tests/scenarios/grip_tune.gd sweeps them across a grid inside ONE Godot launch
## and measures the step response of a real carried prop at each setting - which
## is how the numbers below were chosen, rather than by reasoning about them. The
## shipped values are the defaults written here; `reset_tuning()` restores them,
## the sweep calls it when it finishes, and NOTHING in the game ever writes them.
static var REF_MASS := 18.0        ## a prop lighter than this tracks at full gain
static var MASS_ALPHA := 0.5       ## how hard mass bites (0 = not at all)
static var MASS_FLOOR := 0.155     ## a 760 kg wedge still answers the beam
static var FREQ := 26.0            ## rad/s, natural frequency at/below REF_MASS
## ZETA 0.85, MEASURED. tests/scenarios/grip_tune.gd drove a 15 degree step in
## the carry point (0.98 m for the light prop, 1.01 m for the heavy one) into a
## 14.2 kg plastic barrel and a 760 kg concrete wedge at all twenty combinations
## of FREQ 18/22/26/30 x ZETA 0.60/0.72/0.85/0.92/1.00, sampling the prop's
## position every physics frame, in one launch. Overshoot % / 5% settling time:
##
##      ZETA |  light 14.2 kg   |  heavy 760 kg     (both at FREQ 26)
##      0.60 | +3.85 %  0.083 s | +5.91 %  0.433 s   rings, obviously bouncy
##      0.72 | +0.10 %  0.100 s | +1.37 %  0.300 s   1.4 cm of bounce on a 1 m step
##      0.85 | +0.00 %  0.150 s | +0.00 %  0.383 s   <-- shipped
##      0.92 | +0.00 %  0.167 s | +0.00 %  0.433 s   same overshoot, 12% slower
##      1.00 | +0.00 %  0.200 s | +0.00 %  0.500 s   sluggish, no benefit
##
## 0.85 is the FASTEST setting with no measurable overshoot at all, which is what
## "critically damped, not bouncy, not sluggish" actually asks for - true zeta 1.0
## is strictly worse here, costing a third of the settling time to buy nothing.
##
## FREQ STAYS AT 26 AND THAT IS NOT THE FASTEST ROW EITHER. The step demand at
## FREQ 30 is 883 m/s^2 for a 1 m step, i.e. 98% of MAX_ACCEL, so a real 30 degree
## flick (a ~1.8 m step, 1620 m/s^2) would sit on the clamp for every light prop -
## the exact failure the MAX_ACCEL comment below describes, where every prop tracks
## identically because the clamp, not the mass, is deciding. 26 asks 663 m/s^2 for
## the same step and leaves the headroom.
static var ZETA := 0.85
## MEASURED at a sustained 150 deg/s sweep with the prop 4.6 m out (target moving
## 12 m/s), which is a hard flick, not a gentle pan:
##
##   prop                  mass     k      w_eff   PEAK LAG   behind the crosshair
##   plastic barrel      14.2 kg  1.000   26.0    0.812 m     10 deg
##   steel ball         155.5 kg  0.340   15.2    1.412 m     17 deg
##   concrete wedge     760.0 kg  0.155   10.2    2.051 m     24 deg
##
## Those three are measured, on the running game, by grip_feel.gd - not predicted.
## 2.53x from the lightest to the heaviest on a 53x mass ratio, and 1.74x from the
## barrel to the steel ball against a predicted 1.71x from sqrt(k_light/k_heavy),
## which is the design saying what it will do and then doing it. If a later change
## drives those ratios toward 1, the tool has stopped doing the one thing it
## exists to do.
##
## MAX_ACCEL is a BLOW-UP GUARD and nothing else. It used to be 150, which was
## below what honest tracking costs (a light prop chasing a 12 m/s target demands
## 2*w*v = 620 m/s^2), so every prop hit the clamp and they all tracked
## identically - the mass differentiation the whole tool is built around
## disappeared into the clamp. Anything that low is a bug, not a safety margin.
const MAX_ACCEL := 900.0           ## m/s^2 - only a jammed prop should ever reach it
## ...and once the prop is in contact with something, the beam stops bulldozing.
##
## Overlap in an impulse solver is proportional to the ACCELERATION you push a
## body into a contact with, not the force - both the push and the contact
## impulse scale with mass. Measured against a dev wall: at 900 m/s^2 a shoved
## crate sat 0.16 m inside the wall while it was dragged along it, which is
## visible and wrong. Dropping the ceiling to 200 the moment the body reports a
## contact takes that to a couple of centimetres and costs nothing anywhere
## else: a crate dragged over concrete needs ~6 m/s^2 to beat friction, and a
## free-flying prop still gets the full 900 to chase a flick with.
##
## The switch is BLENDED, not a hard if. A prop bouncing along the ground gains
## and loses its contact every other frame, and a ceiling that jumps 4.5x at that
## rate is a chattering controller: measured, it pumped energy into a shoved
## crate until it hit 37 m/s and went through the wall it was supposed to stop
## at. CONTACT_BLEND_RATE = 4/s means the ceiling can only move over ~0.25 s, so
## flicker averages out instead of resonating.
const CONTACT_MAX_ACCEL := 200.0
const CONTACT_MAX_ANG_ACCEL := 150.0
const CONTACT_BLEND_RATE := 4.0
## Speed ceiling while held. This is a TUNNELLING budget, not a taste call: at
## 22 m/s a whipped crate covers 0.37 m in a physics step, which is past the
## ~0.375 m at which Jolt's linear cast would start protecting a 1 m crate, and
## `continuous_cd` goes back off the moment you let go. 18 m/s is 0.30 m a step,
## still a hard enough throw to clear the plaza.
const MAX_SPEED := 18.0
## ...AND THE CEILING IS PER-PROP, BECAUSE A FLAT ONE ERASES MASS EXACTLY WHERE A
## PLAYER IS MOVING FASTEST. THESE TWO ARE `static var` FOR THE SAME REASON AS
## FREQ/ZETA: tests/scenarios/grip_speed_tune.gd sweeps them in one launch.
##
## The carry point sits `hold_dist` in front of the camera, so a flick at r deg/s
## moves it at r*d m/s: at 4.6 m out that is 12 m/s at 150 deg/s, 24 at 300 and
## **36 at 450** - a half-second 180 degree turn and an ordinary whip. No prop may
## travel at 24 m/s, let alone 36, so past ~220 deg/s EVERY prop is limited by the
## ceiling rather than by its spring, and with one flat ceiling they are all
## limited by the SAME number. Measured by critic_grip_feel before this changed:
## the heavy/light peak-lag ratio ran 2.56x at 150 deg/s, 1.22x at 300 and
## **1.10x at 450** - i.e. a 760 kg wedge and a 14 kg barrel became the same prop
## at the speeds people actually play at, which is the one thing this tool must
## never do.
##
## RAISING MAX_SPEED IS NOT THE FIX, and the number it would have to reach says
## why: matching a 450 deg/s flick asks for 36 m/s, which is 0.60 m in a physics
## step against the ~0.375 m at which Jolt's linear cast starts protecting a 1 m
## crate. So MAX_SPEED stays exactly where the tunnelling budget put it and
## becomes the ceiling for a prop AT OR BELOW REF_MASS; everything heavier gets
## LESS. Nothing the beam carries can move faster than it could before this
## change, so the tunnelling guarantee is not merely preserved, it is tightened -
## and the props whose momentum a tunnel would hurt most are the ones slowed.
##
## SPEED_FLOOR/SPEED_ALPHA WERE SWEPT, NOT GUESSED. tests/scenarios/
## grip_speed_tune.gd drove a 14.2 kg barrel and a 760 kg wedge through 0.70 s
## flicks at 150 / 300 / 450 deg/s at all twelve combinations of SPEED_ALPHA
## 0.30/0.45/0.60 x SPEED_FLOOR 0.22/0.30/0.40/0.55 inside ONE launch. The light
## prop's ceiling is MAX_SPEED in every cell (14.2 kg is under REF_MASS, so the
## clamp pins it at 1.0), which is why its lag - 0.812 / 3.667 / 5.535 m - is
## measured once and is the denominator of every ratio below:
##
##   heavy ceiling | heavy/light peak-lag ratio at 150 / 300 / 450 deg/s
##      9.90 m/s   |  3.41x  1.74x  1.35x   <- fails the 1.4x bar at 450
##      7.20 m/s   |  4.78x  1.95x  1.44x   <- 0.04 of margin; a coin toss
##      5.86 m/s   |  5.55x  2.07x  1.49x   <-- SHIPPED
##      5.40 m/s   |  5.82x  2.11x  1.51x
##      3.96 m/s   |  6.70x  2.24x  1.57x   <- a 760 kg prop at walking pace
##
## The heavy prop settled to 0.0000 m within 1.5 s of the flick stopping in every
## cell, so none of this is bought by a prop that never arrives.
##
## ALPHA 0.30 RATHER THAN 0.45, AND THE 760 kg PROP IS NOT WHAT DECIDES IT - the
## two are within 0.02x of each other on every ratio. What decides it is the
## MIDDLE of the range, which the ratio table cannot see: at alpha 0.30 a 74.8 kg
## crate keeps 11.7 m/s and a 155 kg steel ball 9.4 m/s, where alpha 0.45 leaves
## them 9.5 and 6.8. A crate has to out-run a SPRINT (8.2 m/s) plus the tangential
## speed of orbiting the player while you strafe, and the gentler exponent is what
## leaves the room for that; critic_grip_feel case C measures exactly that pose.
## SPEED_REF IS NOT REF_MASS, AND IT IS THE PART TO NOT COLLAPSE INTO ONE
## CONSTANT. The spring's REF_MASS (18 kg) is the mass above which a prop starts
## to LAG, which should be early - that is the whole mass read. The ceiling is
## the mass above which a prop can no longer be MOVED at full speed, and that
## must start much later, because a prop you are carrying has to out-run a
## SPRINT (8.2 m/s) plus the tangential speed of orbiting you while you strafe.
## Sharing the spring's 18 kg throttled a 74.8 kg wooden crate - the single most
## carried object in the game - to 11.7 m/s for no benefit that any measurement
## could see: the heavy/light ratio depends only on the 14.2 kg barrel's ceiling
## and the 760 kg wedge's, and a crate is neither.
##
## =====================================================================
##  SPEED_FLOOR IS 0.46 AND IT IS NOT A TASTE NUMBER: IT IS SPRINT/MAX_SPEED.
## =====================================================================
## At SPEED_FLOOR 0.30 a 760 kg ramp's ceiling is 5.51 m/s, which is BELOW the
## player's own SPRINT_SPEED of 8.2 m/s. That is not a lag, it is a RUNAWAY: the
## carry point runs away from the prop at a constant 2.7 m/s and no amount of
## sprinting can ever close the gap again. Measured by critic_feel_build /
## critic_feel_fix on the running game: the gap opened 4.18 -> 7.58 m over 1.25 s
## of sprinting and was STILL opening (a 1149 kg slab: 4.31 -> 7.84), against a
## constant 1.28 m under the old flat ceiling. Eight props of 93 had a ceiling
## below the speed of the person carrying them.
##
## The fix is closed form rather than swept, because the quantity it has to beat
## is a constant this project already ships:
##
##     SPEED_FLOOR = Player.SPRINT_SPEED / MAX_SPEED = 8.2 / 18 = 0.4556 -> 0.46
##
## so no prop the beam carries can ever be slower than the player carrying it.
## `critic_grip_feel.gd` case A asserts that identity against the two constants
## every run, so a later wave that moves SPRINT_SPEED or MAX_SPEED is told.
##
## WHAT IT COSTS, MEASURED, not argued:
##
##   |               | ceiling(760) | 150   | 300   | 450   | off-screen @150 | sprint |
##   | f0.30 (was)   |   5.51 m/s   | 5.75x | 2.09x | 1.50x |     25.9%       | +3.39m |
##   | f0.46 (ships) |   8.28 m/s   | 4.20x | 1.86x | 1.40x |      0.0%       | +0.01m |
##   | old flat      |  18.00 m/s   | 2.56x | 1.19x | 1.09x |      0.0%       | +0.00m |
##
## i.e. it clears all three of critic_grip_feel's ratio bars (1.9 / 1.6 / 1.4x)
## with room, and it takes props slower than a sprint from 8 of 93 to 0 of 93.
##
## IT IS NOT A SEPARATE SHAPE, IT IS A BACKSTOP ON THE SAME CURVE. The clamp
## engages where (SPEED_REF/m)^SPEED_ALPHA falls to 0.46, i.e. at m = 424 kg, so
## every prop under 424 kg gets a bit-identical ceiling to the one f0.30 gave it
## and the whole 140-430 kg band of mass legibility the sweep bought is
## untouched. SPEED_REF 140 and SPEED_ALPHA 0.70 are deliberately NOT moved.
##
## AND IT CANNOT COST TUNNELLING, BY CONSTRUCTION: 0.46 < 1.0, so the ceiling
## still only ever goes DOWN from MAX_SPEED, which is the entire tunnelling
## argument above. grip_tunnel.gd re-measures it anyway.
static var SPEED_REF := 140.0      ## a prop lighter than this keeps ALL of MAX_SPEED
static var SPEED_ALPHA := 0.70     ## how hard mass bites the CEILING past SPEED_REF
static var SPEED_FLOOR := 0.46     ## = SPRINT_SPEED / MAX_SPEED; see the block above
const HELD_LINEAR_DAMP := 0.55     ## quietens contact ringing without dulling swings

# ------------------------------------------------------ the angular spring ---
const ROT_SENS := 0.0060           ## rad per pixel of mouse while E is down
static var ANG_FREQ := 16.0
static var ANG_ZETA := 0.85         ## same argument as ZETA, same sweep
const MAX_ANG_ACCEL := 600.0       ## rad/s^2 - the same blow-up guard, see MAX_ACCEL
const MAX_ANG_SPEED := 12.0        ## rad/s
const HELD_ANGULAR_DAMP := 1.2
const SNAP_DEG := 45.0
## A SNAP OUTLIVES THE CARRY THAT MADE IT, and that has to live on the PROP,
## not in the tool. `_world_locked` below is per-carry state: the moment you let
## go it is gone, so the second time you pick the crate up the tool has no idea
## it was ever aligned and hands it back to the camera-relative carry, where
## turning your head drags it off the grid. Measured before this fix, driving
## the whole life of one crate (critic_grip_snap.gd, case G): snapped to within
## 0.03 deg, frozen, thawed, re-grabbed, then 63 deg of ordinary looking around
## left it **17.95 deg off the 45 degree grid**, dragged bodily round by 62.98 of
## those 63 degrees, and it was still 12.82 deg off when it was set down. The
## feature was decoration from the second grab onward.
##
## So Shift+E stamps `ALIGNED_META` on the body itself and _try_grab() reads it
## back. This is a flag on the prop rather than a table in the tool on purpose:
## it survives freezing, thawing, being dropped, being picked up by a different
## tool, and a save/load wave only has to persist one bool alongside
## `gripbeam_frozen`.
const ALIGNED_META := "gripbeam_aligned"
## ...but only re-latch a prop that is STILL square. A crate you aligned and
## then knocked off a stack is not aligned any more, whatever the flag says, and
## silently rotating it back onto the grid the instant you touched it would be a
## worse bug than the one this fixes. Past this much error the flag is dropped
## and the prop carries like any other. 10 deg is under a quarter of the 45 deg
## detent spacing, so a re-latch can never pull a prop onto a DIFFERENT detent
## than the one it was left on.
const RELATCH_TOL_DEG := 10.0

## =====================================================================
##  SQUARING TO THE MACHINE YOU ARE BUILDING  (Ctrl+E)
## =====================================================================
## SHIFT+E ROUNDS TO THE WORLD, AND THE WORLD IS THE WRONG ANSWER THE MOMENT
## YOU ARE BUILDING ON SOMETHING. That is not an opinion; it is a measurement.
## `freeplay_manual.gd` builds the in-game manual's cart by hand, DRIVES it — so
## it comes to rest pointing wherever it is pointing — and then tries to weld a
## girder across its nose. Asked to square that girder to the cart, Shift+E
## rounded it **19.2 degrees AWAY from square**, because 45 degree detents in
## WORLD space have nothing to do with a machine sitting at 26 degrees. Free
## E-rotate reached the heading by hand (2.4 deg off), so the mechanism was
## never the problem — what was missing was a snap that knows about the prop you
## are pointing at.
##
## THE GESTURE. Ctrl is to a PROP what Shift is to the world:
##
##     E           turn it by hand
##     Shift + E   round it onto the WORLD's 45 degree grid   (unchanged)
##     Ctrl  + E   round it onto the 45 degree grid OF THE PROP UNDER THE
##                 CROSSHAIR — its axes, at its heading, wherever it is
##
## They are the same operation. `snap_basis_in(b, ref)` rounds `b` in `ref`'s
## frame and hands it back in world space, and the world snap is literally the
## case `ref == IDENTITY`, so there is one quantiser in this file and Shift+E
## still runs the code and the tests it always ran.
##
## HOLD CTRL AND YOU SEE IT BEFORE YOU COMMIT (hard rule 6). Ctrl on its own,
## while carrying, does not move anything: it lights an AXIS CROSS on the prop
## it would square to, draws a 50% ghost of what you are holding in the
## orientation it would land in, and names that prop on the hint line. Adding E
## is what performs it. If the crosshair is on the ground or the sky there is no
## reference prop, the cross is not drawn, the hint says "the world", and Ctrl+E
## falls back to being Shift+E — which is the honest answer, because the plaza
## IS the world grid.
##
## THE REFERENCE IS THE SIMULATED BODY, i.e. a welded assembly's ROOT rather
## than whichever plate of it the ray struck. Pointing anywhere at a cart means
## "square to that cart"; and for a squarely-built machine every member shares
## the same detent set anyway, so the two answers differ only when somebody has
## deliberately welded a part on askew — in which case the machine's own frame
## is what "square to it" means. (It also keeps this file from calling into
## weld_link.gd, which calls back into this one: see WELD_ROOT_META.)
const KEY_ALIGN := KEY_CTRL
## Where the align reference is stamped on a prop, next to ALIGNED_META, so a
## prop squared to a cart RE-LATCHES to the cart's frame the next time you pick
## it up instead of being measured against the world and dropped. Same argument
## as ALIGNED_META, one Basis wider.
const ALIGN_REF_META := "gripbeam_align_ref"
## The axis cross: how far the arms stand out past the reference prop's own
## surface, and how thick they are. It is drawn with depth testing ON, so the
## arms have to leave the prop to be seen at all.
const AXIS_STANDOFF := 0.55
const AXIS_THICK := 0.05
## AND IT IS ORANGE, NOT BEAM BLUE, WHICH IS THE ONE COLOUR DECISION HERE.
## Everything else in this gesture is already blue — the beam, the grab tint on
## the prop in your hands, the §3 ghost showing where it would land — and a
## fourth blue thing in the same 200 pixels reads as one blue smear. §3 gives
## the sandbox exactly one "this is a measuring mark" family, the dev-surface
## orange, and an alignment reference IS a measuring mark: it is the frame the
## grid is being read off. So the cross is `#d98e3a` with the up arm on the
## lighter dev grid-line tint, and blue stays the colour of the beam and of what
## the beam is about to do.
const AXIS_COL := Color(0.851, 0.557, 0.227)     ## §3 dev texture base B #d98e3a
const AXIS_COL_UP := Color(0.937, 0.749, 0.494)  ## a light tint of the same

## =====================================================================
##  THE BUILD SNAP  (G) — the POSITIONAL half of Ctrl+E
## =====================================================================
## CTRL+E SQUARES A PART'S ROTATION AND NOTHING SQUARES ITS POSITION, so a wall
## lands a few centimetres out and the builder is left nudging. That is the
## difference between building a house and stacking boxes, and it is what this
## is. Two rules, in this order:
##
##   1. **FLUSH AGAINST THE FACE YOU ARE POINTING AT.** The reference ray (the
##      same one Ctrl uses, `_align_scan()`) gives a prop, a face and a normal.
##      The held prop is squared into that prop's frame, set down against that
##      face with its own facing half-extent, and slid along the face onto a
##      grid ANCHORED AT THE REFERENCE PROP'S OWN EDGES — see `_edge_snap()`.
##      Walls meet walls, floors meet floors, and edges line up with edges.
##   2. **THE WORLD GRID**, when the crosshair is not on a prop: the held prop's
##      own bounding box is rounded onto SNAP_STEP in world space and its
##      rotation onto the world's 45 degree grid. That is the honest fallback
##      and it is what puts the FIRST piece of a building down straight.
##
## IT IS A MODE, AND MODES HAVE TO BE VISIBLE AND CHEAP TO LEAVE. `G` toggles it
## and `G` turns it off; it defaults OFF and every existing measurement in this
## project was taken with it off, by construction — when `_snap_place` is false
## this file computes exactly what it computed before, down to the branch. While
## it is on the HUD line says so and names what you would land against, the
## orange axis cross stands on the reference prop, and the §3 ghost draws the
## held prop AT THE SNAPPED PLACEMENT before you commit (hard rule 6).
##
## IT DOES NOT TOUCH THE SPRING. The snap moves the TARGET; the same damped
## spring, the same clamps, the same per-prop speed ceiling and the same
## tunnelling budget then carry the prop to it. Nothing is teleported while it is
## in your hands, so `critic_feel_*`, `grip_feel` and `grip_tunnel` measure the
## carry they always measured — a snapped target is just a target that happens to
## be on a grid.
const KEY_SNAP_PLACE := KEY_G
## THE QUANTUM IS §2 HARD RULE 3'S MINOR GRADUATION, and it is the same number
## `tools/blender/props_build.py` builds the construction kit to: every piece in
## that family is a whole number of 0.25 m on every axis, so an edge-anchored
## 0.25 m lattice lands every one of them flush with every other one. It is also
## the spacing already painted on the plaza (§6), so a snapped prop sits on lines
## a player can see.
const SNAP_STEP := 0.25
## A 2 mm STANDOFF ON THE FACE, and it is not cosmetic. `_clear_at()` — the shape
## query that fences the freeze — asks whether the destination is empty, and two
## boxes at exactly zero distance are a degenerate case for a GJK query. Placing
## the piece 2 mm off the face makes the query unambiguous, is a tenth of the
## FLUSH bar `tests/scenarios/construction.gd` holds a finished building to, and
## closes to nothing the moment the piece is thawed and gravity takes it.
const SNAP_SEAM := 0.002
## HOW FAR THE SNAP MAY PULL A PROP. The flush placement is derived from a face
## that may be metres past where the beam is holding the prop, and a snap that
## hauled a girder five metres onto a distant wall would be a teleport with a
## grid on it. Past this the face snap declines and the WORLD grid runs instead,
## so the mode always does something predictable rather than switching off.
const SNAP_MAX_PULL := 2.0
## The ghost stops being drawn once the prop has arrived: two copies of the same
## mesh in the same place is z-fighting, not information. Same argument as the
## Ctrl preview being dropped the moment E goes down.
const SNAP_GHOST_MIN := 0.02

## =====================================================================
##  A FREEZE PUTS IT WHERE YOU POINTED, NOT WHERE THE SPRING GOT TO
## =====================================================================
## The beam is a lagging spring on purpose (MASS IS THE POINT, above), so at the
## instant you right-click there is always some residual between where the tool
## is asking for the prop and where the prop is. For carrying that residual IS
## the weight channel. For BUILDING it is the difference between a machine and a
## pile: `freeplay_manual` measured the deck, both rails and the cross girder
## landing **0.12-0.20 m** from the mark, and its own comment blames the wheels'
## asymmetry on exactly that.
##
## So the freeze — which is the building gesture, and the only one — closes the
## residual instead of freezing it in. NOTHING ABOUT THE CARRY CHANGES: the
## spring, the clamps, the speed ceiling, the overshoot and the tunnelling budget
## are all untouched, and a prop you merely let go of still leaves with the
## momentum it had. This is a correction applied at the moment a body stops being
## a simulated body at all.
##
## IT IS FENCED FOUR WAYS, because a teleport is a teleport:
##   * only up to PLACE_SNAP_MAX / PLACE_SNAP_MAX_DEG, so it is closing lag and
##     never carrying a prop somewhere;
##   * only when the body reports NO CONTACTS — a prop pressed against a wall or
##     resting on the ground is being held where it CAN be, and shoving it the
##     last 0.2 m would push it into the thing that stopped it;
##   * only when a shape query says the destination is empty, so it can never
##     end up inside something it was not already inside;
##   * never for a welded assembly, whose members would be left behind.
## If any of the four says no, the prop freezes exactly where it is, which is
## today's behaviour.
const PLACE_SNAP_MAX := 0.50
const PLACE_SNAP_MAX_DEG := 15.0

## KEEP-OUT: the beam never asks a prop to occupy the space you are standing in.
##
## A held prop has `add_collision_exception_with(player)` for exactly as long as
## it is held - that is what stops you launching yourself or squeezing through a
## wall by wedging a girder against your own capsule - but the exception cuts
## both ways: nothing then STOPS the prop being driven into you. Look straight
## down (pitch clamps at -89 deg) and the carry point is directly under your own
## head, so the beam hauls the prop into your shins and holds it there.
## Measured, critic_grip_abuse.gd case 1: the crate's centre ended up 0.212 m
## from the player's axis, i.e. inside a 0.35 m capsule, standing in your legs.
##
## The fix is at the source - the TARGET, not the collision. The wanted body
## origin is projected out of a vertical cylinder around the player: capsule
## radius + the prop's own narrow-side radius + a margin. Nothing else changes;
## the spring, the clamps and the collision exception are all untouched, and at
## any ordinary aim the target is already outside the cylinder so this does
## nothing at all. Look at your feet and the prop sits just in front of them,
## which is where you were trying to put it anyway.
const PLAYER_KEEPOUT_MARGIN := 0.05
## How far ABOVE THE HEAD the keep-out fades to nothing. A hard edge would pop a
## carried prop sideways the frame it crossed the plane; faded over 0.4 m it is
## invisible. Past the fade there is no push at all, which is what makes "hold it
## directly overhead" still work.
##
## THERE IS NO FADE DOWNWARD, and the first version of this fix had one, which
## made it do nothing at all in the exact case it exists for. Looking straight
## down puts the carry point one or two metres BELOW your feet - under the plaza -
## so a keep-out that faded out below the feet was already at zero by the time
## the prop was hauled up into your shins. The cylinder therefore extends
## downward without limit: the space under your feet is either ground or a drop,
## and a prop the beam is asking to be inside the ground directly beneath you
## ends up inside YOU.
const PLAYER_KEEPOUT_FADE := 0.40

# ---------------------------------------------------------- the viewmodel ---
## Where the emitter sits in camera space, in metres. Tight to the bottom-right
## corner, and pushed further out than you would first guess ON PURPOSE:
##
## At a 75 degree FOV a viewmodel whose tail is 0.07 m from the eye and whose
## nose is 0.34 m away has a 5:1 depth ratio across its own length, and the
## result is a black slab of grip filling a third of the screen with a tiny
## emitter somewhere in the distance - measured on real frames, then thrown away.
## These numbers put the tail 0.14 m out and the emitter ring 0.33 m out: a 2.4:1
## ratio, so it reads as one solid object, and the nose still sits INSIDE the
## player capsule's 0.35 m radius, so it cannot poke through a wall you are
## standing flat against.
##
## Screen footprint at 16:9: roughly x 0.62..1.0, y 0.55..1.0 - the bottom-right
## corner, clear of the centre column and of the top half. That is not only
## composition: palette_audit.gd classifies sky and cloud over the WHOLE frame and
## _lowest_sky() scans the middle column, so a tool that reached either would
## start deciding what colour this game's sky is.
const VM_POS := Vector3(0.156, -0.118, -0.176)
const VM_ROT_DEG := Vector3(11.0, 10.0, 8.0)
const VM_SCALE := 0.34
## The emitter ring centre in the model's own space. Printed by
## tools/blender/viewmodel_gripbeam.py - keep the two in step.
const MUZZLE_LOCAL := Vector3(0.0, 0.050, -0.444)

# ------------------------------------------------- the tool in third person --
## THE VIEWMODEL DOES NOT SWITCH OFF IN THIRD PERSON ANY MORE — IT MOVES INTO
## THE PLAYER'S HAND.
##
## It used to vanish, for a reason that was correct at the time: the rig is a
## child of the camera mount, so with the camera 3 m behind the player the tool
## swung around the world on the end of the arm. And the blockout it was hidden
## in favour of had no tool of its own, so the third-person player held nothing.
## The reported symptom was "in third person I can't see the weapons / can't use
## them any more" — and the second half of that is what an invisible tool feels
## like even when every check on it passes.
##
## So instead of hiding it, `_update_rig()` takes the rig TOP LEVEL and hangs it
## off `Player.hand_transform()`, which is a node on the avatar's right forearm
## body. Three consequences worth knowing:
##
##   * it is ONE model in both views, not a world copy beside a view copy, so
##     the charge, the coil shader, the load and the recoil are the same object
##     and cannot disagree;
##   * the model is authored at REAL TOOL SCALE (0.63 m grip heel to emitter
##     ring), so third person shows it at scale 1.0 and only the first-person
##     view is scaled — the opposite of the usual arrangement, and the reason
##     TP_SCALE is 1.0 rather than a number that had to be tuned;
##   * it CASTS A SHADOW out here (hard rule 7) and does not in first person,
##     where a shadow thrown by something 0.2 m from the eye lands on the ground
##     as an unreadable smear.
##
## The switch is at the same `view_blend() >= 0.5` the tool already used to hide
## itself, so the tool appears in the hand on exactly the frame it used to
## disappear.
const TP_HOLD_POS := Vector3(-0.075, -0.045, 0.055)
const TP_HOLD_ROT_DEG := Vector3(0.0, 0.0, 0.0)
const TP_SCALE := 1.0

## Every Grip Beam is in this group so a scenario can find one without knowing
## where the player scene hangs it.
const GROUP := "grip_beam"

# =====================================================================
#  HOOKS FOR THE AUDIO WAVE (§8: "THE tool zap, material-true prop clonks, beam
#  hum that pitches up with load"). Nothing in this file listens to these; they
#  exist so sound can be added without editing the tool.
#
#  The hum's load signal is tracking_error() - the metres the prop is trailing
#  the beam target - which is the same number the beam's own brightness and
#  thickness are driven from, so a hum driven off it will agree with the picture.
# =====================================================================
signal grabbed(body: PhysicsBody3D, point: Vector3)
signal released(body: PhysicsBody3D, velocity: Vector3)
signal froze(body: PhysicsBody3D)      ## `frozen` is taken by the instance uniform vocabulary
signal thawed(body: PhysicsBody3D)

const MAT_VM_BODY: Material = preload("res://assets/materials/mat_viewmodel_body.tres")
const MAT_VM_GRIP: Material = preload("res://assets/materials/mat_viewmodel_grip.tres")
const MAT_VM_COIL: ShaderMaterial = preload("res://assets/materials/mat_viewmodel_coil.tres")
const MAT_BEAM_CORE: ShaderMaterial = preload("res://assets/materials/mat_beam_core.tres")
const MAT_BEAM_HALO: ShaderMaterial = preload("res://assets/materials/mat_beam_halo.tres")
const MAT_BEAM_RING: ShaderMaterial = preload("res://assets/materials/mat_beam_ring.tres")
const MAT_STATE: ShaderMaterial = preload("res://assets/materials/mat_prop_state.tres")

# ------------------------------------------------------------ presentation ---
const FLASH_TIME := 0.40           ## the brief freeze shimmer (hard rule 6)
const FLASH_PEAK := 2.4
const FREEZE_SHEEN := 1.0          ## the faint steady one that persists
const BEAM_CORE_R := 0.026
const BEAM_HALO_R := 0.062
## =====================================================================
##  THE CARRY RINGS — why the beam is not one visual in both views
## =====================================================================
## A TUBE IS THE WRONG SHAPE FOR THE THIRD-PERSON CAMERA, and no amount of
## widening fixes it. In third person the camera looks ALONG the aim line while
## the beam runs along that same line from the player's hands, so the tube is
## seen almost exactly end-on: it projects to a stub a few degrees wide, and the
## player's own arm hides its near end while the carried prop hides its far one.
## Measured on real carry frames by critic_grip_views: 3,264 px of beam in first
## person against 360 in third — 9.07x — and swinging the view does not help,
## because camera, player, beam and prop all yaw together (175 px before a 33 deg
## swing and 175 px after, to the pixel). The previous wave widened the tube with
## camera distance, which took it from 175 px to 360, and then said plainly that
## a third-person beam needs a DIFFERENT VISUAL rather than a thicker tube.
##
## This is that visual, and it is chosen from the same geometry that broke the
## tube. A cylinder's projected area goes to zero as the view lines up with its
## axis. A HOOP AROUND THAT AXIS goes to its MAXIMUM in exactly the same
## geometry — it is the one shape that is widest when the tube is thinnest. So
## the beam grows hoops that travel out from the emitter to the prop, and the two
## elements are complements: end-on you read the rings, side-on you read the
## tube, and in between you read both. HOW MANY of them there are, how they are
## SPACED, and the stack of COLLARS clenched at the prop end are the beam's
## weight read — see THE WEIGHT CHANNEL below.
##
## They are also the right size to beat the two occluders. The radius is a
## fraction of the CARRY DISTANCE (RING_R_NEAR..RING_R_FAR of the span), so at a
## 3.7 m carry the last hoop is ~0.49 m across the beam — outside the silhouette
## of the 1 m crate it is gripping and well outside the player's arm — while at a
## 1.5 m carry it shrinks with everything else instead of swallowing the screen.
##
## THEY ARE NOT ABSENT IN FIRST PERSON. THEY ARE A DIFFERENT SIZE THERE, and the
## size is the whole difference between the two views. A third-person hoop is
## sized to beat the prop's silhouette 7 m away; the SAME hoop in first person is
## 2 m from your eye and projects as a screen-filling halo that hides the yard
## behind it — measured, first-person beam pixels went 3,264 -> 21,524, i.e. 2.3%
## of the frame, which is not legibility, it is an obstruction. So the radius
## fraction itself lerps with view_blend: in first person the hoops are tight
## COLLARS hugging the rod (RING_R_*_FP), which is what a pulse running down a
## beam a hand's width from your face should look like, and they open out into
## wide containment hoops as the camera pulls back. RING_FP_GAIN dims them a
## little on top of that, and RING_NEAR_M kills any hoop closer to the lens than
## it can be drawn honestly.
##
## HARD RULE 4 IS SAFE BY CONSTRUCTION, and that is why the strength lever is
## `gain` and not the colours. mat_beam_ring.tres carries §3's beam palette
## unchanged (core #d0f0ff, additive #3db8f2) at an energy BELOW the halo's, and
## a wider additive shape at the same per-pixel values writes the same values to
## more pixels — which is the argument the girth widening already rests on.
const RING_COUNT := 8
const RING_R_NEAR := 0.035         ## third person: hoop radius at the emitter, as a fraction of span
const RING_R_FAR := 0.135          ## ...and at the prop
const RING_R_NEAR_FP := 0.012      ## first person: a collar on the rod, not a halo
const RING_R_FAR_FP := 0.030
const RING_R_MIN := 0.035          ## metres, so a very short carry still shows a hoop
const RING_R_MAX := 0.85
const RING_SPEED := 0.80           ## runs of the beam per second
const RING_FP_GAIN := 0.55         ## strength floor in first person; 1.0 in third
const RING_NEAR_M := 1.7           ## a hoop nearer than this to the eye is faded out
const RING_TUBE := 0.12            ## tube radius of the unit torus (outer 1.0)

# =====================================================================
#  THE WEIGHT CHANNEL — why the beam has one at all
# =====================================================================
## BEFORE THIS, MASS WAS LEGIBLE ONLY AS LAG, AND LAG IS THE ONE CHANNEL THAT
## ALSO DESTROYS LEGIBILITY. The emitter coil, the rod and the hoops looked
## identical carrying a 3 kg plank and a 760 kg concrete ramp, and hard rule 6's
## grabbed tint is a fixed wash that says "held", not "heavy". So the only thing
## that could tell you a prop was heavy was how far behind your aim it trailed —
## and that is precisely the quantity that, pushed far enough to read, takes the
## prop off your screen (measured: at SPEED_FLOOR 0.30 an ordinary 150 deg/s pan
## put a 760 kg ramp 62.6 deg off the crosshair and off-screen for 25.9% of the
## pan). One channel was being asked to do two jobs, and the tuning fight between
## SPEED_FLOOR 0.30 and 0.46 is what that costs.
##
## So the beam now says "heavy" WHILE YOU ARE STANDING STILL, in four ways that
## are all driven off the mass alone and none of which need the prop to move:
##
##   SAG        the rod bows downward under load, like a cable with weight on it
##   PACKING    the travelling hoops crowd into the far half of the beam
##   COLLARS    a stack of grip hoops clenches at the prop end - one for a plank,
##              four bunched tight for a ramp
##   THE COILS  the viewmodel's emitter coils burn harder and throb faster
##              (assets/shaders/viewmodel_coil.gdshader, `load`)
##
## ...and §7's "pitch rising slightly with the mass of what's on the beam" is the
## fifth: audio_director.hum_pitch() was already mass-driven, and is now measured
## rather than assumed (critic_grip_weight case 3).
##
## THE LOAD SIGNAL IS SEPARATE FROM THE STRAIN SIGNAL AND THAT IS THE POINT.
## `strain` (tracking_error / 1.2) is what the beam is doing RIGHT NOW - it goes
## to zero the moment you stop moving. `mass_load()` is what you are holding, and
## it does not. Everything below is driven by mass_load; the pre-existing strain
## terms are left exactly as they were.
const LOAD_LIGHT := 3.0            ## kg - prop_plank_wood_short, the lightest carry
const LOAD_HEAVY := 760.0          ## kg - prop_ramp_concrete, the heaviest common one
## SAG, as a fraction of the span, at full load. 0.075 puts a 760 kg ramp on a
## 3.66 m carry 0.27 m below the straight line, which is a quarter of a crate -
## unmistakable next to a plank's dead-straight rod, and nowhere near enough to
## make the beam look broken or to drag it through the floor at any carry
## distance the tool allows.
const SAG_MAX := 0.075
## The rod is drawn as BEAM_SEGMENTS tapered tubes along that curve rather than
## one. Eight is where the polyline stops reading as a polyline at MIN_DIST: the
## whole bow is ~27 deg of direction change at full load, i.e. ~3.4 deg per
## joint. The taper (narrow at the emitter, full width at the prop) is baked into
## a PER-SEGMENT mesh so cutting the tube up does not repeat the taper eight
## times - see _build_beam().
const BEAM_SEGMENTS := 8
const BEAM_TAPER_NEAR := 0.30      ## radius fraction at the emitter end
## HOOP PACKING. At zero load the travelling hoops are spread evenly over the
## whole beam; at full load they are squeezed into the far RING_PACK fraction of
## it, so the same hoops arrive at the prop bunched up like the coils of a
## compressed spring. Squeezing the RANGE rather than the individual positions is
## deliberate: crowding them onto one point would stack additive hoops on top of
## each other, which is exactly how hard rule 4 gets broken.
const RING_PACK := 0.45            ## heavy hoops live in u = 0.45..1.0
const RING_N_LIGHT := 4            ## hoops actually drawn, empty-handed end
const RING_N_HEAVY := 8            ## ...and at full load
## THE GRIP COLLARS — the business end, which before this had nothing in it.
## Measured by the interaction critic: the travelling hoops fade out at u = 0.80
## (so they never clip into the prop they are gripping), and the consequence was
## that the pixels where the beam MEETS the crate measured #807868 - the crate's
## own wood colour. The beam did nothing at the one place it is supposed to be
## doing something. The collars are pinned to the grab point instead of
## travelling, stand off it so they float in front of the surface rather than
## z-fighting it, and their COUNT and SPACING are the load read.
const COLLAR_MAX := 4
const COLLAR_STANDOFF := 0.10      ## metres in front of the grab point
const COLLAR_GAP_LIGHT := 0.42     ## metres between collars with a plank on the beam
const COLLAR_GAP_HEAVY := 0.17     ## ...clenched under a ramp
## The collar radius is itself a load read: a plank gets ONE slim collar, a ramp
## gets four wide ones clenched together. Fractions of the span, so a collar is
## the same size on screen at any carry distance.
const COLLAR_R_FP_LIGHT := 0.042   ## first person: a slim ring on a plank
const COLLAR_R_FP_HEAVY := 0.080   ## ...and a wide clamp on a 760 kg ramp
const COLLAR_R_TP_LIGHT := 0.115   ## third person, where the hoop is the whole read
const COLLAR_R_TP_HEAVY := 0.195
## ...and the travelling hoops FLARE under load for a reason that is geometry
## rather than taste. Packing them toward the prop (RING_PACK) moves them further
## from the eye, and a hoop twice as far away projects half the size - so the
## packing, on its own, makes a heavily-loaded beam read SMALLER on screen than
## an unloaded one, which is backwards. Measured: with the packing alone a 760 kg
## ramp put only 18.4% more beam pixels on the frame than a 3 kg plank, against
## 44.1% for the same crate with its mass overridden (where the carry distance is
## identical and nothing else can move). The flare pays that back and then some.
const RING_LOAD_FLARE := 0.70      ## extra hoop radius at full load
## ...AND THE PER-HOOP STRENGTH COMES DOWN AS THE HOOPS MULTIPLY, WHICH IS A HARD
## RULE 4 BUDGET AND NOT A TASTE CALL. In THIRD PERSON the camera looks along the
## beam's axis, so every hoop projects as a CONCENTRIC CIRCLE about the same
## centre - and packing them (RING_PACK) pulls their radii together, so several
## of them land on the same screen ring and an additive material adds them all up
## at that pixel. Measured before this term existed: a carried crate in third
## person put **106 pure-#ffffff pixels** in a real frame where the same frame
## with show_beam(false) had 0 - hard rule 4, broken by crowding rather than by
## brightness, which is exactly the failure mode the "a wider shape at the same
## per-pixel value is free" argument does NOT cover. Halving the per-hoop gain as
## the count doubles keeps the SUM at a pixel where it was, and the weight read
## is the count and the packing, not the brightness. critic_grip_views test 3
## counts those pixels on both frames of the pair every run.
const RING_CROWD_GAIN := 0.50      ## per-hoop gain multiplier at full load
const COLLAR_CROWD_GAIN := 0.55    ## ...and for the collar stack
## TEST HOOK, the same shape as show_beam(): DRAW THE BEAM'S TIP THE WAY THE
## INTERACTION CRITIC FOUND IT. No grip collars, the travelling hoops faded out
## from u = 0.80 as they were, and no load flare - i.e. the exact geometry that
## measured #807868 (the crate's own wood colour) where the beam met the prop.
##
## A check that says "the beam changes the pixels on the prop's face" is worth
## nothing unless the same instrument, on the same frame and the same prop,
## reports the OLD behaviour when this is on. Nothing in the game ever writes it.
static var LEGACY_TIP := false
const CHARGE_RATE := 9.0           ## how fast the coils light up
const RECOIL_KICK := 0.030         ## metres the emitter rocks back on a latch
const SWAY_GAIN := 0.028
const SWAY_LAG := 11.0

# =====================================================================
#  nodes
# =====================================================================
@onready var rig: Node3D = $Rig
@onready var muzzle: Node3D = $Rig/Muzzle
@onready var beam_core: MeshInstance3D = $BeamCore
@onready var beam_halo: MeshInstance3D = $BeamHalo
## The carry hoops, built in _build_beam() rather than in the .tscn for the same
## reason as everything else in this tool: they are tuned numbers. RING_COUNT of
## them exist; how many are DRAWN is the load read (RING_N_LIGHT..RING_N_HEAVY).
var _rings: Array[MeshInstance3D] = []
## The grip collars: hoops pinned at the prop end rather than travelling.
var _collars: Array[MeshInstance3D] = []
## The rod is a polyline of tapered tubes so it can SAG. Element 0 of each is the
## BeamCore / BeamHalo node from the .tscn, so nothing that referenced those by
## name has to change.
var _core_segs: Array[MeshInstance3D] = []
var _halo_segs: Array[MeshInstance3D] = []
var _ring_phase := 0.0
@onready var crosshair: GripCrosshair = $Hud/Crosshair

var _player: CharacterBody3D
var _camera: Camera3D
var _coil_mat: ShaderMaterial = MAT_VM_COIL
var _state_mat: ShaderMaterial = MAT_STATE
var _idle_xform := Transform3D.IDENTITY

# =====================================================================
#  state
# =====================================================================
var _held: PhysicsBody3D = null
var _held_meshes: Array[MeshInstance3D] = []
var _hold_dist := 3.0
var _grab_local := Vector3.ZERO        ## the grab point, in the body's own frame
var _rel_basis := Basis.IDENTITY       ## target orientation, in camera space
var _rotating := false
## Once a Shift+E snap has landed, the target orientation lives in WORLD space
## instead of camera space, so ordinary looking-around carries the prop without
## turning it. Cleared on grab and release. See the SNAPPING comment below.
var _world_locked := false
var _locked_basis := Basis.IDENTITY
var _rot_begin := false
var _rot_anchor := Vector3.ZERO   ## aim -> body origin while rotating, in camera space
var _shift_down := false
var _ctrl_down := false
var _was_snapping := false
## The frame the CURRENT snap is rounding in. IDENTITY for Shift+E (the world),
## the reference prop's basis for Ctrl+E. Held across the frame Shift/Ctrl is
## released so the latch quantises in the same frame it was quantising in.
var _snap_ref := Basis.IDENTITY
var _align_ref: PhysicsBody3D = null   ## the prop Ctrl is offering to square to
var _align_basis := Basis.IDENTITY     ## ...its orientation, re-read every frame
var _axis_bars: Array[MeshInstance3D] = []
var _align_preview := Transform3D.IDENTITY
var _align_preview_on := false
var _align_hit := Vector3.ZERO         ## where the reference ray landed
var _align_norm := Vector3.ZERO        ## ...and the face normal it landed on

# --------------------------------------------------------- the build snap ---
var _snap_place := false               ## G. OFF by default; see KEY_SNAP_PLACE
var _snap_valid := false               ## did this frame's target come from it?
var _snap_kind := ""                   ## "face" | "grid" | ""
## The transform the beam was ASKING for on the last physics frame - what the
## freeze places the prop at. See PLACE_SNAP_MAX.
var _want_xform := Transform3D.IDENTITY
var _freeze_pending := false
var _place_moved := 0.0                ## the last freeze correction, for scenarios
var _place_turned := 0.0
var _rot_pixels := Vector2.ZERO        ## mouse pixels accumulated this frame
var _saved := {}
var _gravity := Vector3(0.0, -9.8, 0.0)
var _charge := 0.0
var _coil_load := 0.0                ## eased mass_load() for the emitter coils
var _recoil := 0.0
var _sway := Vector2.ZERO
var _last_yaw := 0.0
var _last_pitch := 0.0
var _flashes: Array = []               ## [{mesh, t}] - the freeze shimmer
var _track_error := 0.0                ## |grab point - beam target|, for the hum/brightness
var _contact_blend := 0.0              ## 0 = free-flying, 1 = resting on something
var _hover: PhysicsBody3D = null       ## grabbable thing under the crosshair, for §8's dilation
var _aim_point := Vector3.ZERO         ## where this frame's aim ray landed, for the crosshair
var _vm_allowed := true                ## what show_viewmodel() was last told
var _beam_allowed := true              ## what show_beam() was last told (a test hook)


## Put every swept number back to the value this file ships. grip_tune.gd calls
## this before it starts and after it finishes, so a sweep can never leak a
## half-tuned spring into whatever runs next in the same launch.
static func reset_tuning() -> void:
	REF_MASS = 18.0
	MASS_ALPHA = 0.5
	MASS_FLOOR = 0.155
	FREQ = 26.0
	ZETA = 0.85
	ANG_FREQ = 16.0
	ANG_ZETA = 0.85
	SPEED_REF = 140.0
	SPEED_ALPHA = 0.70
	SPEED_FLOOR = 0.46

# =====================================================================
#  boot
# =====================================================================
func _ready() -> void:
	_camera = _find_up(self, "Camera3D") as Camera3D
	_player = _find_up(self, "CharacterBody3D") as CharacterBody3D
	if _camera == null:
		push_error("GripBeam: no Camera3D above me; the tool cannot aim.")
	var b := Basis.from_euler(Vector3(deg_to_rad(VM_ROT_DEG.x),
			deg_to_rad(VM_ROT_DEG.y), deg_to_rad(VM_ROT_DEG.z)))
	rig.transform = Transform3D(b.scaled(Vector3.ONE * VM_SCALE), VM_POS)
	muzzle.position = MUZZLE_LOCAL
	_idle_xform = rig.transform
	var g: float = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	var gv: Vector3 = ProjectSettings.get_setting("physics/3d/default_gravity_vector",
			Vector3(0.0, -1.0, 0.0))
	_gravity = gv.normalized() * g

	add_to_group(GROUP)
	_dress_viewmodel()
	_build_beam()
	_show_beam(false)
	if _player != null:
		_last_yaw = _player.rotation.y


## One shared material per part, hung as an instance override (§9). The tool
## casts no shadow: hard rule 7 governs props in the world, and a shadow thrown
## by something 0.2 m from the eye lands on the ground as an unreadable smear.
func _dress_viewmodel() -> void:
	var model := rig.get_node_or_null("Model")
	if model == null:
		push_error("GripBeam: viewmodel not found under Rig/Model.")
		return
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model, meshes)
	for mi in meshes:
		var n := mi.name.to_lower()
		if n.contains("coil"):
			mi.material_override = MAT_VM_COIL
		elif n.contains("grip"):
			mi.material_override = MAT_VM_GRIP
		else:
			mi.material_override = MAT_VM_BODY
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if meshes.is_empty():
		push_error("GripBeam: the viewmodel .glb has no meshes - run tools/bin/import.sh")


func _collect_meshes(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		_collect_meshes(c, out)


## Hard rule 7 governs things in the WORLD, and in third person this tool is one.
## In first person it is 0.2 m from the eye and its shadow is a smear.
func _set_vm_shadows(on: bool) -> void:
	var model := rig.get_node_or_null("Model")
	if model == null:
		return
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model, meshes)
	for mi in meshes:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Is the tool being drawn in the avatar's hand rather than on the camera? A
## scenario asks this rather than inferring it from a transform.
func held_in_hand() -> bool:
	return rig != null and rig.top_level and rig.visible


## The beam's meshes. The rod is a POLYLINE of open-ended tapered tubes so it can
## bow under load (two of them at every joint: a hot narrow core inside a soft
## wide halo), plus the travelling hoops and the grip collars.
func _build_beam() -> void:
	# THE ROD IS A POLYLINE, NOT A TUBE, so that it can bow under load. Each
	# segment gets its OWN tapered CylinderMesh covering its slice of the taper -
	# reusing one tapered mesh eight times would repeat the taper eight times and
	# the rod would read as a string of beads. -Y is the emitter end, +Y the prop
	# end, which is the axis _set_beam() writes into the basis.
	for pair in [[beam_core, MAT_BEAM_CORE, _core_segs],
			[beam_halo, MAT_BEAM_HALO, _halo_segs]]:
		var head: MeshInstance3D = pair[0]
		var mat: Material = pair[1]
		var arr: Array = pair[2]
		for i in BEAM_SEGMENTS:
			var mi: MeshInstance3D = head
			if i > 0:
				mi = MeshInstance3D.new()
				mi.name = "%s_seg%d" % [head.name, i]
				add_child(mi)
			var cyl := CylinderMesh.new()
			cyl.bottom_radius = lerpf(BEAM_TAPER_NEAR, 1.0,
					float(i) / float(BEAM_SEGMENTS))
			cyl.top_radius = lerpf(BEAM_TAPER_NEAR, 1.0,
					float(i + 1) / float(BEAM_SEGMENTS))
			cyl.height = 1.0
			cyl.radial_segments = 12
			cyl.rings = 0
			cyl.cap_top = false
			cyl.cap_bottom = false
			mi.mesh = cyl
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			mi.top_level = true
			mi.visible = false
			arr.append(mi)

	# The carry hoops and the grip collars. A UNIT torus - outer radius 1, axis
	# +Y, the same axis the tubes use - so one mesh serves every size and the
	# tool only writes a basis.
	var torus := TorusMesh.new()
	torus.outer_radius = 1.0
	torus.inner_radius = 1.0 - 2.0 * RING_TUBE
	torus.rings = 20
	torus.ring_segments = 6
	for i in RING_COUNT:
		_rings.append(_make_hoop(torus, "Ring%d" % i))
	for i in COLLAR_MAX:
		_collars.append(_make_hoop(torus, "Collar%d" % i))

	_build_axis_cross()


## THE AXIS CROSS — what Ctrl is offering to square you to, drawn on the thing
## itself. Three bars through the reference prop's centre along its OWN axes, so
## a cart parked at 26 degrees shows a cross at 26 degrees and you can see that
## the answer is the cart and not the plaza under it. The up arm is the beam's
## pale core colour and the two horizontal arms the beam blue, which is enough
## to tell which way up the frame is without inventing a hue §3 does not have.
##
## Depth-tested like any other object rather than drawn over the top: an arm
## that stands AXIS_STANDOFF past the prop's own surface is visible, and one
## that would be inside a wall should not be pretending otherwise.
func _build_axis_cross() -> void:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	for i in 3:
		var mi := MeshInstance3D.new()
		mi.name = "AxisBar%d" % i
		mi.mesh = box
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = AXIS_COL_UP if i == 1 else AXIS_COL
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color.a = 0.85
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.top_level = true
		mi.visible = false
		add_child(mi)
		_axis_bars.append(mi)


## Draw (or hide) the cross on `ref`. Arm length is the prop's own half-extent
## along that axis plus AXIS_STANDOFF, so every arm leaves the prop it is drawn
## on whatever shape that prop is — a 1.8 x 0.065 x 1.0 m chassis plate included.
func _update_axis_cross(ref: PhysicsBody3D) -> void:
	var on := ref != null and is_instance_valid(ref) and _beam_allowed
	for mi in _axis_bars:
		mi.visible = on
	if not on:
		return
	var b := _align_basis
	var half := [0.5, 0.5, 0.5]
	if ref.has_meta("prop_meta"):
		var pm: Variant = ref.get_meta("prop_meta")
		if pm is Dictionary and (pm as Dictionary).has("size"):
			var s: Array = (pm as Dictionary)["size"]
			half = [float(s[0]) * 0.5, float(s[1]) * 0.5, float(s[2]) * 0.5]
	var origin := ref.global_position
	var axes := [b.x, b.y, b.z]
	for i in 3:
		var dir: Vector3 = (axes[i] as Vector3).normalized()
		var arm: float = float(half[i]) * 2.0 + AXIS_STANDOFF * 2.0
		var side := dir.cross(Vector3.UP)
		if side.length() < 0.1:
			side = dir.cross(Vector3.RIGHT)
		side = side.normalized()
		var other := dir.cross(side).normalized()
		_axis_bars[i].global_transform = Transform3D(
				Basis(side * AXIS_THICK, dir * arm, other * AXIS_THICK), origin)


func _make_hoop(mesh: Mesh, hoop_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = hoop_name
	mi.mesh = mesh
	mi.material_override = MAT_BEAM_RING
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.top_level = true
	mi.visible = false
	add_child(mi)
	return mi


## FOREGROUND OVERLAY CONTROL, and the one thing in this file that a reader
## should be suspicious of, so here is the whole argument.
##
## The viewmodel is a held tool drawn 0.2 m from the eye. It is not part of the
## Yard, but it IS in every frame the game renders, and three of this project's
## instruments read whole rendered frames to calibrate the WORLD:
## shadow_contact's acne scan counts dark pixels across a screen rectangle that
## the tool sits squarely inside (measured: the tool alone put 22.6% of that
## rectangle "anomalously dark", against a 6% limit), and palette_audit decides
## what colour this game's sky and clouds are by classifying every pixel of an
## up-looking frame. Those scenarios are not wrong and their checks are not
## weakened by this - they are measuring ground and sky, and a tool held in front
## of the lens is neither.
##
## DEFAULT IS ON, and it stays on for anything a player or an interaction critic
## drives, including critic_visual. This is not a way to hide the tool from
## review; §5 requires it to be there and §9 expects to see it in a frame.
func show_viewmodel(on: bool) -> void:
	_vm_allowed = on
	rig.visible = on
	# The crosshair is part of the same "held in front of the lens, not in the
	# world" layer, so anything that hides the tool to measure the world hides it
	# too. shadow_contact.gd gets that for free without being edited again.
	show_hud(on)


## The §8 crosshair alone. palette_audit.gd turns this off and leaves the
## viewmodel ON: its checks compare RENDERED PIXELS against the §3 palette by
## projecting world points onto the frame and reading a 3x3 patch, and several of
## those points land within a few pixels of screen centre. A crosshair drawn
## there would be measured as the colour of the plaza. No check is weakened - the
## same pixels are still scanned, they just contain only world.
func show_hud(on: bool) -> void:
	if crosshair != null:
		crosshair.visible = on


## Convenience for scenarios: hide/show every Grip Beam viewmodel in the tree.
static func set_viewmodels_visible(tree: SceneTree, on: bool) -> void:
	for n in tree.get_nodes_in_group(GROUP):
		(n as GripBeam).show_viewmodel(on)
	# ...and everything the TOOL BELT draws into the frame: the Multi-Tool's
	# device, the ghost preview and the bottom-right HUD panel. They arrived
	# after shadow_contact.gd and palette_audit.gd were calibrated, and both of
	# those call this function, so hooking them here keeps those audits
	# measuring world pixels without either scenario being edited.
	ToolManager.set_overlays_visible(tree, on)


## Convenience for scenarios: hide/show every Grip Beam crosshair in the tree.
static func set_huds_visible(tree: SceneTree, on: bool) -> void:
	for n in tree.get_nodes_in_group(GROUP):
		(n as GripBeam).show_hud(on)
	ToolManager.set_huds_visible(tree, on)


## Past the halfway point of the ease the camera is far enough back that the
## viewmodel reads as a floating object rather than as held.
func _third_person() -> bool:
	return _player != null and _player.has_method("view_blend") \
			and float(_player.view_blend()) >= 0.5


func _find_up(from: Node, cls: String) -> Node:
	var n := from.get_parent()
	while n != null:
		if n.is_class(cls):
			return n
		n = n.get_parent()
	return null


# =====================================================================
#  input — the real event path, nothing polls a private method
# =====================================================================
## Mouse motion is consumed HERE, before Player._unhandled_input can turn the
## camera with it, whenever E is steering a held body. That is what makes
## "rotate the prop, not the view" true rather than approximately true.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and _rotating and _held != null:
		_rot_pixels += (event as InputEventMouseMotion).relative
		get_viewport().set_input_as_handled()


# =====================================================================
#  THE SandboxTool INTERFACE. The mouse comes in through ToolManager, which
#  dispatches to whichever tool is in your hands - see tool_manager.gd. Only the
#  keys that belong to THIS tool (E, Shift, R) are handled locally, and they are
#  gated on is_active() so the Grip Beam cannot rotate a prop you are holding
#  while you are pointing the Multi-Tool at something else.
# =====================================================================
func tool_name() -> String:
	return "Grip Beam"


func tool_hint() -> String:
	if _held != null:
		# HOLDING CTRL CHANGES THE LINE, and that is the discoverable half of
		# the gesture: the panel stops listing keys and starts naming the thing
		# the axis cross is drawn on, so "what am I about to square this to" is
		# answered in words as well as in the world.
		if align_held():
			return "Ctrl+E squares it to %s" % align_ref_label()
		# BUILD SNAP OWNS THE LINE WHILE IT IS ON, because a mode you cannot see
		# is a mode you cannot trust: it says it is on, it names what the piece
		# would land against, and it says the key that turns it off — in the
		# corner the player is already reading to see what is in their hands.
		if _snap_place:
			return "Build snap: flush to %s  -  %s turns it off" \
					% [align_ref_label(), KeyNames.code_name(KEY_SNAP_PLACE)]
		return "%s  -  E rotate  Shift+E to the world  Ctrl+E to a prop  RMB freeze" \
				% _weight_phrase(_held)
	# EMPTY-HANDED, BUT POINTING AT SOMETHING. The line is otherwise the same
	# eight words in every session; naming the prop and its mass the moment the
	# crosshair finds one turns it into the answer to "what is this and can I
	# lift it", which is hard rule 5's promise ("you can guess every prop's
	# weight by looking") said out loud one second before you find out.
	var snap_tail := ("  -  build snap ON (%s)"
			% KeyNames.code_name(KEY_SNAP_PLACE)) if _snap_place else ""
	if _hover != null and is_instance_valid(_hover):
		return "%s  -  hold LMB to grab  -  R unfreezes%s" \
				% [_weight_phrase(_hover), snap_tail]
	return "hold LMB to grab  -  R unfreezes%s" % snap_tail


## "Crate wood, 75 kg (heavy: it trails the crosshair)".
##
## WHY THE PARENTHESIS APPEARS EXACTLY WHERE IT DOES, and is not a taste bar:
## `mass_factor()` is `(REF_MASS / m) ^ MASS_ALPHA` clamped to 1, and REF_MASS's
## own comment is "a prop lighter than this tracks at full gain". So above
## REF_MASS the beam is genuinely running the prop at reduced authority and
## below it, it is not. The clause is drawn when, and only when, the physics has
## actually started to lag — a number this file already computes for its own
## spring, not a threshold invented for a HUD line.
##
## The manual's Gestures section makes this same point in a paragraph ("heavy
## props lag the beam, ON PURPOSE"). This is that paragraph reduced to the one
## moment it is needed, in the corner a player is already reading.
func _weight_phrase(body: PhysicsBody3D) -> String:
	if body == null or not is_instance_valid(body):
		return ""
	var label := SandboxProp.pretty(SandboxProp.prop_id(body))
	if label == "":
		label = "this"
	var kg := 0.0
	if body is RigidBody3D:
		kg = SandboxProp.mass_of(body as RigidBody3D)
	if kg <= 0.0:
		return UiFont.sentence(label)
	var heavy: bool = mass_factor(kg) < 1.0
	return "%s, %.0f kg%s" % [UiFont.sentence(label), kg,
			"  (heavy: it trails the crosshair)" if heavy else ""]


## What the reference prop is called, the way the spawn menu calls it. "the
## world" when the crosshair is not on a prop, which is what Ctrl+E then does.
func align_ref_label() -> String:
	if _align_ref == null or not is_instance_valid(_align_ref):
		return "the world"
	# The `prop_id` meta is read directly rather than through
	# `SandboxProp.prop_id()`: sandbox_prop.gd already calls back into THIS file
	# (`GripBeam.is_frozen`, `GripBeam.set_frozen`), and an arrow the other way
	# closes a script cycle. `Props` is an autoload and knows nothing about the
	# tool belt, so asking it what the menu calls a prop is safe.
	var id := String(_align_ref.get_meta("prop_id", ""))
	if id != "":
		var disp := String(Props.prop_meta(id).get("display_name", ""))
		if disp != "":
			return "the " + disp
		return "the " + id.trim_prefix("prop_").trim_prefix("tool_") \
				.replace("_", " ").capitalize()
	return "that"


## Nothing to do: `_vm_allowed` belongs to show_viewmodel(), and forcing it true
## here would let a tool switch undo the overlay-hiding that shadow_contact.gd
## and palette_audit.gd depend on.
func on_selected() -> void:
	pass


func on_deselected() -> void:
	# Switching tools with a prop in the beam puts it down where it is, with the
	# momentum it had. Anything else - keeping it, or dropping it dead - is a
	# tool that is still holding something it is not able to steer.
	_release(true)
	_show_beam(false)
	if rig != null:
		rig.visible = false


func primary_fire() -> void:
	_try_grab()

func primary_release() -> void:
	_release(true)

func secondary_fire() -> void:
	if _held != null:
		_freeze_held()

## The Grip Beam is the one tool that wants the wheel, and only while it is
## carrying something: push and pull along the beam. Empty-handed it lets the
## wheel through and the wheel cycles tools.
func wheel(up: bool) -> bool:
	if _held == null:
		return false
	if up:
		_hold_dist = minf(_hold_dist + SCROLL_STEP, MAX_DIST)
	else:
		_hold_dist = maxf(_hold_dist - SCROLL_STEP, MIN_DIST)
	return true


## The beam has no ghost preview WHILE IT IS CARRYING NORMALLY: the thing it is
## about to act on is already marked by the crosshair's dilation and by the beam
## itself, and outlining every prop you look at in blue would be noise rather
## than information.
##
## Holding Ctrl is the exception, and it is hard rule 6 doing its job. Ctrl+E is
## about to move the prop somewhere you have not seen yet, so the §3 ghost draws
## the held prop's own mesh in the orientation Ctrl+E would land it in, at the
## place it would land, in blue at 50%. Press E and the real prop swings into
## the ghost. It is dropped again the moment E is down, because at that point
## the prop IS the answer and two copies of it in the same place is just
## z-fighting.
##
## THE BUILD SNAP (G) IS THE SAME PROMISE, HELD. While it is on, the ghost stands
## at the placement the piece would land in — flush against the face, on the
## grid — for as long as the piece is not there yet. It is dropped once the prop
## has arrived (SNAP_GHOST_MIN), for the same reason the Ctrl one is dropped once
## E is down: two copies of the same mesh in the same place is z-fighting.
func ghost() -> Dictionary:
	# THE VALIDITY GUARD IS FIRST, and it has to be. `ghost()` is polled once per
	# rendered frame by the tool belt, and `_held` can be a freed instance for
	# the frame between a prop being deleted and `_physics_process` noticing —
	# `mesh_of()` then throws, once per frame, for as long as you are looking at
	# it (measured: 148 SCRIPT ERROR lines in one `grip_feel` run).
	if _held == null or not is_instance_valid(_held):
		return {}
	var mi := mesh_of(_held)
	if mi == null:
		return {}
	if _align_preview_on and not _rotating:
		return {"mesh": mi.mesh, "xform": _align_preview}
	if _snap_place and _snap_valid and _held != null:
		var local := _held.global_transform.affine_inverse() * mi.global_transform
		var there := _want_xform * local
		if (_held.global_transform * local).origin.distance_to(there.origin) \
				> SNAP_GHOST_MIN:
			return {"mesh": mi.mesh, "xform": there}
	return {}


## The three keys this tool owns, as constants rather than literals in the
## match below, so `HelpScreen` can PRINT the key the beam actually reads
## instead of a second copy of it that can drift. Same reason `ToolBindings`
## exports KEY_BASE. Values unchanged.
const KEY_ROTATE := KEY_E
const KEY_SNAP := KEY_SHIFT
const KEY_UNFREEZE := KEY_R


func _unhandled_input(event: InputEvent) -> void:
	if not is_active():
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		var code: int = k.keycode if k.keycode != 0 else k.physical_keycode
		match code:
			KEY_ROTATE:
				if k.pressed and not _rotating:
					_rot_begin = true
				_rotating = k.pressed
			KEY_SNAP:
				_shift_down = k.pressed
			KEY_ALIGN:
				_ctrl_down = k.pressed
			KEY_SNAP_PLACE:
				# A TOGGLE, NOT A MODIFIER, and deliberately: you build with two
				# hands already (LMB carries, the wheel pushes, RMB pins), and a
				# third held key is a key you cannot hold. One press turns it on,
				# one press turns it off, and the HUD says which it is.
				if k.pressed and not k.echo:
					_snap_place = not _snap_place
			KEY_UNFREEZE:
				if k.pressed and not k.echo:
					_unfreeze_aimed()


func snapping() -> bool:
	return _rotating and (_shift_down or Input.is_key_pressed(KEY_SHIFT)
			or Input.is_action_pressed("sprint"))


## Is Ctrl down with something in the beam? This is the PREVIEW state: the axis
## cross and the ghost are up and the hint names the prop, but nothing has moved
## yet. See the KEY_ALIGN block.
func align_held() -> bool:
	return _held != null and (_ctrl_down or Input.is_key_pressed(KEY_CTRL))


## ...and Ctrl+E, which is the one that actually squares it.
func aligning() -> bool:
	return _rotating and align_held()


## The prop Ctrl+E would square the held prop to, or null when the crosshair is
## on the world (in which case Ctrl+E is Shift+E). A HUD or a scenario reads it.
func align_reference() -> PhysicsBody3D:
	return _align_ref if align_held() else null


## Is the build snap (G) on? A MODE, so it survives dropping the prop, changing
## tool and picking something else up — a builder turns it on once and puts up a
## shed, and a snap that switched itself off every time you let go would be worse
## than not having one. It is OFF at boot and nothing but G ever writes it.
func place_snapping() -> bool:
	return _snap_place


## Did THIS frame's target come from the build snap, and which rule produced it:
## "face" (flush against a prop), "ground" (sat on the world), "grid" (the
## lattice), or "" (the snap is off, or the beam is empty).
func snap_kind() -> String:
	return _snap_kind if _snap_valid else ""


## What the build snap would put the held piece flush against, or null.
func snap_reference() -> PhysicsBody3D:
	return _align_ref if _snap_place and _held != null else null


## The orientation the NEXT Ctrl+E would land the held prop in, in world space.
## Public so a scenario can prove the ghost it is looking at is the answer.
func align_preview_basis() -> Basis:
	if _held == null or _camera == null:
		return Basis.IDENTITY
	return snap_basis_in(_target_world(_cam_basis()), _align_basis)


# =====================================================================
#  public read-only state (scenarios and a future HUD read this; nothing
#  outside drives the tool with it)
# =====================================================================
func held_body() -> PhysicsBody3D:
	return _held

func hold_distance() -> float:
	return _hold_dist

func tracking_error() -> float:
	return _track_error

## What the crosshair is on, if it is something the beam could latch. Null when
## you are pointing at the world, or when you are already holding something.
func hovered_body() -> PhysicsBody3D:
	return _hover


func grab_point() -> Vector3:
	if _held == null:
		return Vector3.ZERO
	return _held.global_transform * _grab_local

static func is_frozen(body: Node) -> bool:
	return body != null and body.get_meta("gripbeam_frozen", false)


## Make sure nothing in the tree is carrying `body` any more. The weld system
## calls this before a prop stops being a body the solver owns: a beam still
## driving a frozen, layer-less weld member would push forces into nothing and
## restore the wrong damping when it was finally let go.
static func release_body(body: Node) -> void:
	if body == null or not is_instance_valid(body) or not body.is_inside_tree():
		return
	for n in body.get_tree().get_nodes_in_group(GROUP):
		var g := n as GripBeam
		if g != null and g._held == body:
			g._release(true)


# =====================================================================
#  grab / release
# =====================================================================
## WHERE THE TOOL AIMS FROM, AND THE ONE THING THIRD PERSON WOULD OTHERWISE
## BREAK. The origin is the PLAYER'S HEAD, never the camera: in third person the
## camera hangs 3 m behind, and a ray cast from there starts behind your own
## head, so what the crosshair is on and what the ray hits stop being the same
## thing, and every grab lands 3 m further away than it should. The camera only
## ever slides along the head's own -Z (see the header of player.gd), so the
## head-origin ray and the screen-centre ray are the SAME LINE in both views.
func _aim_origin() -> Vector3:
	if _player != null and _player.has_method("aim_origin"):
		return _player.aim_origin()
	return _camera.global_position if _camera != null else global_position


## Where this frame's aim ray lands on screen, in pixels. Screen centre in first
## person by construction (the ray starts at the camera); the shoulder offset
## moves it in third. Clamped to the viewport so a target behind the camera - a
## prop carried while looking straight up, say - parks the dot at an edge rather
## than at a projected infinity.
func aim_screen_point() -> Vector2:
	var vp := get_viewport()
	var size: Vector2 = vp.get_visible_rect().size if vp != null else Vector2(1280, 720)
	if _camera == null or _aim_point == Vector3.ZERO:
		return size * 0.5
	if _camera.is_position_behind(_aim_point):
		return size * 0.5
	var p := _camera.unproject_position(_aim_point)
	return Vector2(clampf(p.x, 0.0, size.x), clampf(p.y, 0.0, size.y))


## The world point this frame's aim ray landed on. Public so `camera_views` can
## check the dot is drawn on it rather than trusting that it is.
func aim_point() -> Vector3:
	return _aim_point


func _aim() -> Dictionary:
	if _camera == null:
		return {}
	var from := _aim_origin()
	var to := from - _camera.global_basis.z * MAX_REACH
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collide_with_areas = false
	q.collide_with_bodies = true
	if _player != null:
		q.exclude = [_player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)


## Walk up from whatever the ray struck. A PhysicalBone3D wins over anything
## above it, which is the whole ragdoll rule: grabbing a ragdoll must take the
## LIMB under the crosshair, never the skeleton or its owner.
static func target_of(collider: Object) -> PhysicsBody3D:
	return SandboxTool.body_of_collider(collider)


func _try_grab() -> void:
	if _held != null:
		return
	var hit := _aim()
	if hit.is_empty():
		return
	var body := target_of(hit.get("collider"))
	if body == null:
		return
	# ...AND THE WORLD IS NOT PICKED UP. A ray CAN land on a `WorldAnchor`: it
	# carries no shapes of its own, but a weld to the world copies the prop's
	# shapes onto it (`WeldLink._absorb`), so the beam pointed at a girder bolted
	# to a wall resolves to the anchor. Grabbing that would hand the player the
	# world on the end of a spring.
	if WorldAnchor.is_anchor(body):
		return

	# Latching onto a frozen prop thaws it into your hands - the alternative is a
	# tool that refuses to pick up the thing you are pointing at.
	if is_frozen(body):
		_thaw(body)

	_held = body
	_hold_dist = clampf(_aim_origin().distance_to(hit["position"]),
			MIN_DIST, MAX_DIST)
	_grab_local = body.global_transform.affine_inverse() * (hit["position"] as Vector3)
	_rel_basis = _cam_basis().inverse() * body.global_basis.orthonormalized()
	_world_locked = false
	_locked_basis = body.global_basis.orthonormalized()
	_snap_ref = Basis.IDENTITY
	_freeze_pending = false
	_relatch_alignment(body)

	_saved = {
		"gravity_scale": body.get("gravity_scale"),
		"linear_damp": body.get("linear_damp"),
		"angular_damp": body.get("angular_damp"),
		"can_sleep": body.get("can_sleep"),
		"continuous_cd": body.get("continuous_cd"),
		"contact_monitor": body.get("contact_monitor"),
		"max_contacts_reported": body.get("max_contacts_reported"),
	}
	if body is RigidBody3D:
		var rb := body as RigidBody3D
		rb.sleeping = false
		rb.can_sleep = false
		rb.continuous_cd = true          # a fast-swung crate must not tunnel
		rb.linear_damp = HELD_LINEAR_DAMP
		rb.angular_damp = HELD_ANGULAR_DAMP
		rb.contact_monitor = true
		rb.max_contacts_reported = maxi(rb.max_contacts_reported, 4)
	else:
		# A PhysicalBone3D limb has no `sleeping`/`continuous_cd`, but it does
		# have `can_sleep`, and a limb that parks itself mid-carry stops
		# answering the beam. Wake it through the server, which speaks to any
		# body the solver owns.
		body.set("can_sleep", false)
		PhysicsServer3D.body_set_state(body.get_rid(),
				PhysicsServer3D.BODY_STATE_SLEEPING, false)
	if _player != null:
		body.add_collision_exception_with(_player)

	# Hard rule 6's grabbed tint. NOTE FOR THE RAGDOLL WAVE: a PhysicalBone3D limb
	# draws from its Skeleton3D and has no MeshInstance3D of its own, so this
	# loop finds nothing and a grabbed limb shows no tint. That needs a per-limb
	# path when ragdolls land.
	_held_meshes = _meshes_of(body)
	var held_is_limb := 1.0 if body is PhysicalBone3D else 0.0
	for m in _held_meshes:
		m.material_overlay = _state_mat
		m.set_instance_shader_parameter("shell", held_is_limb)
		m.set_instance_shader_parameter("grab", 1.0)
	_recoil = 1.0
	grabbed.emit(body, hit["position"] as Vector3)


func _release(keep_momentum: bool) -> void:
	if _held == null:
		return
	var body := _held
	_held = null
	if is_instance_valid(body):
		if body is RigidBody3D:
			var rb := body as RigidBody3D
			rb.can_sleep = bool(_saved.get("can_sleep", true))
			rb.continuous_cd = bool(_saved.get("continuous_cd", false))
			rb.linear_damp = float(_saved.get("linear_damp", 0.1))
			rb.angular_damp = float(_saved.get("angular_damp", 0.5))
			rb.max_contacts_reported = int(_saved.get("max_contacts_reported", 0))
			rb.contact_monitor = bool(_saved.get("contact_monitor", false))
		else:
			# A PhysicalBone3D limb: no continuous_cd, no contact_monitor, no
			# `sleeping` - but it does have can_sleep, which the grab turned off.
			body.set("can_sleep", bool(_saved.get("can_sleep", true)))
		if not keep_momentum:
			# Dropping WITHOUT momentum (which is what freezing does) has to zero
			# the velocity on any body, not only a RigidBody3D.
			body.set("linear_velocity", Vector3.ZERO)
			body.set("angular_velocity", Vector3.ZERO)
		if _player != null:
			body.remove_collision_exception_with(_player)
	var still_frozen := is_instance_valid(body) and is_frozen(body)
	for m in _held_meshes:
		if is_instance_valid(m):
			m.set_instance_shader_parameter("grab", 0.0)
			if not still_frozen:
				_clear_overlay(m)
	_held_meshes = []
	_rot_pixels = Vector2.ZERO
	_was_snapping = false
	_world_locked = false
	_snap_ref = Basis.IDENTITY
	_align_ref = null
	_align_basis = Basis.IDENTITY
	_align_preview_on = false
	# The MODE survives (see place_snapping()); this frame's ANSWER does not.
	_snap_valid = false
	_snap_kind = ""
	_freeze_pending = false
	_contact_blend = 0.0
	_track_error = 0.0
	_show_beam(false)
	var v: Vector3 = body.get("linear_velocity") if is_instance_valid(body) else Vector3.ZERO
	released.emit(body, v)


## THE BODY THE SOLVER SIMULATES FOR THIS PROP: itself, or the root of the weld
## group it belongs to.
##
## READ OFF METADATA RATHER THAN BY ASKING `WeldLink`, and that is not squeamishness:
## `weld_link.gd` calls `GripBeam.release_body()` and `GripBeam.is_frozen()`, so an
## arrow back the other way closes a script cycle through an inheritance edge —
## the trap NOTES.md records under "SCRIPT CYCLES". `weld_root` is `WeldLink.META_ROOT`
## and is the one fact both sides already agree on.
const WELD_ROOT_META := "weld_root"


static func weld_root_of(body: Node) -> Node:
	if body == null or not is_instance_valid(body):
		return body
	if body.has_meta(WELD_ROOT_META):
		var r: Variant = body.get_meta(WELD_ROOT_META)
		if r != null and is_instance_valid(r):
			return r
	return body


## Every prop in the same weld group as `body`, root first. A prop that is not
## welded to anything answers with just itself, so the freeze path has no branch.
func _weld_group(body: Node) -> Array:
	var root := weld_root_of(body)
	var out: Array = [root]
	var tree := get_tree()
	if tree == null or root == null:
		return out
	for p in tree.get_nodes_in_group("prop"):
		if p == root or not p.has_meta(WELD_ROOT_META):
			continue
		# A FITTING IS NOT A PROP THE PLAYER FROZE. A wheel, a thruster, a
		# balloon, a button and a charge are all `ToolEntity` bodies in group
		# `prop` welded onto the thing they are bolted to, and nobody ever
		# freezes one on its own — its `gripbeam_frozen` flag is bookkeeping that
		# `SandboxState` serialises rather than a state anybody looks at. Stamping
		# them broke a save/load round trip: measured in `saveload_roundtrip`, a
		# thruster went in `frozen=false` and came back `frozen=true`, because
		# freezing the crate it was bolted to now reached it. Recognised by the
		# `entity_id` meta rather than by naming `ToolEntity`, to keep the arrows
		# in this corner of the project pointing one way.
		if p.has_meta("entity_id"):
			continue
		var r: Variant = p.get_meta(WELD_ROOT_META)
		if r != null and is_instance_valid(r) and r == root:
			out.append(p)
	return out


func _meshes_of(body: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for c in body.get_children():
		if c is MeshInstance3D:
			out.append(c as MeshInstance3D)
	return out


func _clear_overlay(m: MeshInstance3D) -> void:
	m.set_instance_shader_parameter("shell", 0.0)
	m.set_instance_shader_parameter("grab", 0.0)
	m.set_instance_shader_parameter("frozen", 0.0)
	m.set_instance_shader_parameter("flash", 0.0)
	m.material_overlay = null


# =====================================================================
#  freeze / unfreeze  (hard rule 6: you must be able to SEE the state)
# =====================================================================
## RMB WHILE CARRYING. Deferred by one physics frame rather than run here, and
## that is not tidiness: closing the placement residual (see PLACE_SNAP_MAX)
## needs a shape query, and `direct_space_state` is only safe to read inside the
## physics step — this runs off a mouse button, in `_unhandled_input`. Doing it
## at the top of the next `_physics_process` also means it is measured against
## the target the beam computed THAT frame rather than one frame stale.
func _freeze_held() -> void:
	if _held == null:
		return
	_freeze_pending = true


## Close the beam's residual, then freeze. All four fences are here; see
## PLACE_SNAP_MAX for why each one is a fence and not a nicety.
func _place_and_freeze(body: PhysicsBody3D) -> void:
	_place_moved = 0.0
	_place_turned = 0.0
	var now := body.global_transform
	var want := _want_xform
	var moved := now.origin.distance_to(want.origin)
	var turned := rad_to_deg(absf(now.basis.orthonormalized()
			.get_rotation_quaternion()
			.angle_to(want.basis.get_rotation_quaternion())))
	# A welded assembly is simulated as one body and its members are separate
	# nodes; moving the root would leave them behind.
	var alone := _weld_group(body).size() == 1
	# A prop with a contact is being held where it CAN be, not where the beam
	# wants it. That difference is the wall, the floor or the crate it is
	# already touching, and it is not the tool's to erase.
	#
	# ...EXCEPT WHEN THE TARGET IS A COMPUTED PLACEMENT, which is the one case
	# where a contact is the POINT rather than an obstruction. With the build
	# snap on, `_want_xform` is not "wherever the crosshair drifted to" — it is
	# a transform derived from the reference prop's own face and edges, and
	# putting a wall flush against a floor MEANS touching the floor. Leaving the
	# contact fence in place here would mean the last two centimetres of every
	# join were whatever the spring happened to be holding, which is exactly the
	# "a wall lands a few centimetres out" the snap exists to fix.
	#
	# The other three fences all still apply, and they are the ones that make
	# this safe: the move is still capped at PLACE_SNAP_MAX, the piece must still
	# be alone (not a weld group), and `_clear_at()` must still say the
	# destination is empty — with the 2 mm SNAP_SEAM in the placement so that
	# query is never asked about two coincident faces. If any of them says no the
	# prop freezes exactly where it is, as before.
	var free := alone and (
			(_snap_place and _snap_valid)
			or (body is RigidBody3D
					and (body as RigidBody3D).get_contact_count() == 0))
	var xf := now
	var do_move := free and moved <= PLACE_SNAP_MAX
	var do_turn := free and turned <= PLACE_SNAP_MAX_DEG
	if do_move:
		xf.origin = want.origin
	if do_turn:
		xf.basis = want.basis
	if (do_move or do_turn) and _clear_at(body, xf,
			SNAP_QUERY_SHRINK if (_snap_place and _snap_valid) else 1.0):
		body.global_transform = xf
		_place_moved = moved if do_move else 0.0
		_place_turned = turned if do_turn else 0.0
	freeze_prop(body)


## Would `body` overlap anything it is not already part of, at `xf`? Every one
## of its own collision shapes is asked, so a drum's inscribed core prism
## (`col_core`) counts as well as its cylinder.
##
## `shrink` SCALES THE QUERY SHAPE, AND IT IS WHAT MAKES A FLUSH PLACEMENT
## POSSIBLE AT ALL. A build-snap placement puts a wall's face against a floor's
## face and its foot on the plaza, which means two pairs of EXACTLY COINCIDENT
## surfaces, and "distance exactly zero" is the boundary case of a GJK query —
## it answers overlap or clear on the last bit of a float. Asked about a piece
## 0.2 % smaller (5 mm on a 2.75 m wall) the question has an answer: a coincident
## face is clear, and anything that really overlaps by more than a few
## millimetres still is not. It is 1.0 — i.e. off — for every path but the build
## snap, so the freeze that `grip_align` F measures is bit-for-bit unchanged.
const SNAP_QUERY_SHRINK := 0.998


func _clear_at(body: PhysicsBody3D, xf: Transform3D,
		shrink: float = 1.0) -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var inv := body.global_transform.affine_inverse()
	var ex: Array[RID] = [body.get_rid()]
	if _player != null:
		ex.append(_player.get_rid())
	for c in body.get_children():
		var cs := c as CollisionShape3D
		if cs == null or cs.disabled or cs.shape == null:
			continue
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = cs.shape
		var at := xf * (inv * cs.global_transform)
		if shrink != 1.0:
			at.basis = at.basis.scaled(Vector3.ONE * shrink)
		q.transform = at
		q.collide_with_areas = false
		q.collide_with_bodies = true
		q.margin = 0.0
		q.exclude = ex
		if not space.intersect_shape(q, 1).is_empty():
			return false
	return true


## How far the last freeze moved and turned the prop to put it where you were
## pointing. Zero when a fence stopped it. Scenarios read these.
func last_place_correction() -> Vector2:
	return Vector2(_place_moved, _place_turned)


## The transform the beam was asking the held prop to be at, as of the last
## physics frame. This is "where you were pointing", and the number a placement
## is honestly measured against.
func target_transform() -> Transform3D:
	return _want_xform


## How many arms of the axis cross are actually being drawn. A scenario proves
## hard rule 6 against this rather than against the branch that sets it.
func axis_cross_visible() -> int:
	var n := 0
	for mi in _axis_bars:
		if mi != null and mi.visible:
			n += 1
	return n


## FREEZE ANY PROP, FROM ANYWHERE, THROUGH THE ONE FREEZE.
##
## R on the beam stopped being the only way a prop becomes frozen the moment the
## C context menu and save/load landed: the menu freezes what you are pointing
## at, and loading a slot has to bring a contraption back frozen exactly as it
## was saved. All three have to produce the SAME state - `freeze`, the
## `gripbeam_frozen` meta, the cyan flash and the steady sheen - or hard rule 6
## ("every physics state is visible") is true for one of them and a lie for the
## other two. So the freeze lives here once and R is simply its first caller.
func freeze_prop(body: PhysicsBody3D) -> void:
	if body == null or not is_instance_valid(body):
		return
	if _held == body:
		_release(false)
	if not is_instance_valid(body):
		return
	# A WELDED ASSEMBLY IS ONE BODY, SO IT HAS ONE FROZEN STATE. The solver only
	# simulates the group's root, so that is where the freeze goes; every member
	# then wears the flag and the sheen, because hard rule 6 is a rule about the
	# state being visible and half an assembly showing cyan is a state that is
	# visible AND untrue. See `_weld_group()`.
	var root := weld_root_of(body)
	if root is RigidBody3D:
		var rb := root as RigidBody3D
		rb.linear_velocity = Vector3.ZERO
		rb.angular_velocity = Vector3.ZERO
		rb.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		rb.freeze = true
	else:
		# KINEMATIC, NOT STATIC, and the difference is the whole of "pose and
		# freeze a ragdoll limb by limb" (ART_DIRECTION §9). Putting a
		# PhysicalBone3D into BODY_MODE_STATIC breaks the joint hanging off it —
		# NOTES.md recorded that from the grip_limb rig — so a frozen upper arm
		# would drop the forearm on the floor. A kinematic body is infinite mass
		# to the solver AND still a live body, so the rest of the ragdoll dangles
		# from the limb you froze, which is the whole point of freezing it.
		body.set("linear_velocity", Vector3.ZERO)
		body.set("angular_velocity", Vector3.ZERO)
		PhysicsServer3D.body_set_mode(body.get_rid(), PhysicsServer3D.BODY_MODE_KINEMATIC)
	for part in _weld_group(body):
		part.set_meta("gripbeam_frozen", true)
		# A RAGDOLL LIMB'S SHELL TAKES A DIFFERENT FACE-ON STRENGTH — see the
		# `shell` uniform in prop_state.gdshader. A prop has a §5 surface under
		# the sheen that hard rule 5 protects; the shell has nothing under it but
		# the skinned body, and it is the only thing carrying hard rule 6 for a
		# frozen limb.
		var is_limb := 1.0 if part is PhysicalBone3D else 0.0
		for m in _meshes_of(part):
			m.material_overlay = _state_mat
			m.set_instance_shader_parameter("shell", is_limb)
			m.set_instance_shader_parameter("grab", 0.0)
			m.set_instance_shader_parameter("frozen", FREEZE_SHEEN)
			m.set_instance_shader_parameter("flash", FLASH_PEAK)
			_flashes.append({"mesh": m, "t": FLASH_TIME})
	froze.emit(body)


func _unfreeze_aimed() -> void:
	var hit := _aim()
	if hit.is_empty():
		return
	var body := target_of(hit.get("collider"))
	if body != null and is_frozen(body):
		_thaw(body)


## The other half of the pair. Thawing something nobody froze is a no-op rather
## than an error, so a caller can toggle without asking first.
func thaw_prop(body: PhysicsBody3D) -> void:
	if body != null and is_instance_valid(body) and is_frozen(body):
		_thaw(body)


## Freeze or thaw without having to find a Grip Beam first. Falls back to a
## plain freeze when there is none in the tree (a scenario that builds its own
## scene), which costs only the shimmer - the physics and the meta are the same
## either way, so nothing downstream can tell the two paths apart.
static func set_frozen(tree: SceneTree, body: PhysicsBody3D, on: bool) -> void:
	if body == null or not is_instance_valid(body):
		return
	if tree != null:
		for n in tree.get_nodes_in_group(GROUP):
			var g := n as GripBeam
			if g == null:
				continue
			if on:
				g.freeze_prop(body)
			else:
				g.thaw_prop(body)
			return
	if on:
		if body is RigidBody3D:
			var rb := body as RigidBody3D
			rb.linear_velocity = Vector3.ZERO
			rb.angular_velocity = Vector3.ZERO
			rb.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
			rb.freeze = true
		body.set_meta("gripbeam_frozen", true)
	else:
		if body is RigidBody3D:
			var rb2 := body as RigidBody3D
			rb2.freeze = false
			rb2.sleeping = false
		body.set_meta("gripbeam_frozen", false)


func _thaw(body: PhysicsBody3D) -> void:
	# NOTHING THAWS A WELD TO THE WORLD. A prop welded to a `WorldAnchor` has
	# that anchor as its weld-group ROOT (world_anchor.gd's mass is what wins
	# that sort), so the two lines below would set `freeze = false` on the world
	# itself and the whole bolted-down assembly would start falling — off one
	# press of R, on a girder the player deliberately bolted to a wall. Take the
	# Remover, or undo the weld; that is what those are for.
	if WorldAnchor.is_anchor(weld_root_of(body)):
		return
	# The mirror of freeze_prop(): the thaw goes to the body the solver actually
	# simulates, and the state comes off everything welded to it. R resolves
	# through the ray to the ROOT of an assembly, so before this the other
	# members kept `gripbeam_frozen` and kept wearing the cyan sheen — a cart you
	# built out of frozen parts and then released still told you half of it was
	# pinned, for as long as it existed. `freeplay_seams.gd` section A measures
	# it: it failed with "still flagged frozen: prop_crate_wood_002".
	var root := weld_root_of(body)
	if root is RigidBody3D:
		var rb := root as RigidBody3D
		rb.freeze = false
		rb.sleeping = false
	else:
		# Not a RigidBody3D means it is not welded to anything either (no
		# constraint in this game can name a PhysicalBone3D), so root IS body.
		PhysicsServer3D.body_set_mode(body.get_rid(), PhysicsServer3D.BODY_MODE_RIGID)
	for part in _weld_group(body):
		part.set_meta("gripbeam_frozen", false)
		for m in _meshes_of(part):
			_clear_overlay(m)
	thawed.emit(body)


# =====================================================================
#  the drive — forces and torques, every physics frame
# =====================================================================
func _cam_basis() -> Basis:
	return _camera.global_basis.orthonormalized()


## The orientation the beam is currently asking the prop to hold, in world space.
## Camera-relative by default; world-latched once a snap has landed.
func _target_world(cam_b: Basis) -> Basis:
	if _world_locked:
		return _locked_basis.orthonormalized()
	return (cam_b * _rel_basis).orthonormalized()


## (REF_MASS / m)^MASS_ALPHA, floored. This single number is why a girder lags
## the beam and a plank does not.
static func mass_factor(m: float) -> float:
	if m <= 0.0:
		return 1.0
	return clampf(pow(REF_MASS / m, MASS_ALPHA), MASS_FLOOR, 1.0)


## The speed ceiling for a prop of mass `m`. MAX_SPEED at or below REF_MASS and
## falling from there, never above - see the block next to MAX_SPEED. This is a
## CEILING, not a target: a prop only meets it when the beam is asking for more
## than it, which at 4.6 m out means a flick past roughly 220 deg/s.
static func speed_ceiling(m: float) -> float:
	if m <= 0.0:
		return MAX_SPEED
	return MAX_SPEED * clampf(pow(SPEED_REF / m, SPEED_ALPHA), SPEED_FLOOR, 1.0)


func _physics_process(delta: float) -> void:
	# §8's crosshair dilation needs to know whether the thing under the crosshair
	# can actually be grabbed, which is a question only the ray can answer. It is
	# asked HERE and not in _process because direct_space_state is only safe to
	# read during the physics step. One ray a frame, and only while empty-handed.
	if _held == null:
		var hit := _aim()
		_hover = target_of(hit.get("collider")) if not hit.is_empty() else null
		# ...and WHERE it landed, for the crosshair. See GripCrosshair.set_focus():
		# the dot is drawn on the point the ray actually hits, which is the same
		# pixel as screen centre in first person and is not in third.
		_aim_point = (hit.get("position") as Vector3) if not hit.is_empty() \
				else _aim_origin() - _camera.global_basis.z * MAX_REACH
	else:
		_hover = null
		# Holding something: the ray's landing point IS the carry point, which is
		# where the prop is and where a freeze would pin it.
		_aim_point = _aim_origin() - _camera.global_basis.z * _hold_dist

	# The crosshair belongs to the whole game, not to this tool, so the hover
	# ray above runs whichever tool is in your hands - a Multi-Tool pointed at a
	# crate should dilate the dot too. The DRIVE below is this tool's alone.
	if not is_active():
		return

	if _held == null or not is_instance_valid(_held):
		if _held != null:
			_release(false)
		return
	var body := _held
	var cam_b := _cam_basis()

	# --- what Ctrl is offering to square this to ---------------------------
	# One extra ray, and only while Ctrl is actually down with a prop in the
	# beam. It has to be its own cast rather than `_aim()`'s because the thing
	# you are HOLDING is between your eye and the thing you want to line it up
	# with, so the held body (and anything welded to it) is excluded.
	# ...and the SAME ray is what the build snap places against, so the two
	# gestures cost one cast between them however many are held.
	if align_held() or _snap_place:
		_align_scan(body)
	else:
		_align_ref = null
		_align_basis = Basis.IDENTITY
	_update_axis_cross(_align_ref)

	# --- orientation the beam is asking for -------------------------------
	# ROTATING PIVOTS THE BODY ABOUT ITSELF, NOT ABOUT THE GRAB POINT. The beam
	# stays pinned to the same place in space and the prop turns under it, so
	# "hold E and steer" changes the prop's facing and nothing else - spin a 4 m
	# girder that you grabbed by one end and it does not swing its far end
	# through the wall behind you. Mechanically: the aim->origin offset is frozen
	# in camera space at the moment E goes down, and `_grab_local` is rewritten
	# each frame to keep the beam's attachment point consistent with it, so
	# letting go of E needs no fix-up and nothing jumps.
	# CTRL IMPLIES SHIFT. Ctrl+E is the same quantiser in a different frame, so
	# it takes the whole snapping path below - the accumulator, the world latch,
	# the ALIGNED_META stamp - and only `_snap_ref` differs. Holding both is
	# Ctrl: it is the more specific of the two.
	# ...AND THE BUILD SNAP IS THE SAME QUANTISER HELD DOWN. Turning G on is
	# exactly "Ctrl is held, permanently" as far as ORIENTATION is concerned —
	# square to the prop under the crosshair when there is one, to the world when
	# there is not. That is three lines rather than a second rotation path, and
	# it is why plain E still steers underneath it in 45 degree detents.
	var align_now := aligning() or (_snap_place and _align_ref != null)
	var snap_now := align_now or snapping() or _snap_place
	var ref := _align_basis if align_now else Basis.IDENTITY
	if _rot_begin:
		var t0 := _target_world(cam_b)
		if _was_snapping:
			t0 = snap_basis_in(t0, _snap_ref)
		_rot_anchor = cam_b.inverse() * (-(t0 * _grab_local))
		_rot_begin = false
	var steered := _rotating and _rot_pixels != Vector2.ZERO
	if steered:
		var free := _target_world(cam_b)
		# Yaw about WORLD up and pitch about the camera's right, so a 45 degree
		# snap lands on world axes and not on wherever you happen to be facing.
		var d := Basis(Vector3.UP, -_rot_pixels.x * ROT_SENS) \
				* Basis(cam_b.x, -_rot_pixels.y * ROT_SENS)
		free = (d * free).orthonormalized()
		_rel_basis = cam_b.inverse() * free
		if _world_locked:
			_locked_basis = free
	_rot_pixels = Vector2.ZERO

	# SNAPPING. The free accumulator keeps accumulating underneath; only the
	# OUTPUT is quantised, because a quantiser that also ate the accumulator
	# would need a 22.5 degree mouse jerk inside a single frame to ever reach the
	# next detent, i.e. it would lock solid.
	#
	# AND WHEN Shift+E ENDS, THE SNAP IS LATCHED INTO **WORLD** SPACE, NOT INTO
	# THE CAMERA-RELATIVE ACCUMULATOR. This is the difference between a snap that
	# is worth having and one that is decoration, and the first version of this
	# file got it wrong. Ordinarily a carried prop holds its orientation relative
	# to your VIEW - turn on the spot and the prop swings round with you, which is
	# what "it is on the end of my beam" should feel like. But a prop you have
	# just aligned to 45 degrees is aligned TO THE WORLD, and if turning your head
	# 30 degrees drags it 30 degrees off axis then you can never carry it to where
	# you wanted to put it. Measured, before the fix: the snap landed 0.03 deg off
	# a multiple of 45, and 30 degrees of ordinary looking-around later it was
	# 20.15 deg off. Now a snapped prop holds its WORLD orientation until you
	# steer it again with E, and it is still square when you set it down.
	#
	# THE LATCH IS ALSO STAMPED ON THE PROP (ALIGNED_META), because `_world_locked`
	# dies with the carry and the snap must not. See that constant.
	var target_basis := _target_world(cam_b)
	if snap_now or _was_snapping:
		if snap_now:
			_snap_ref = ref
		target_basis = snap_basis_in(target_basis, _snap_ref)
		if not snap_now:
			_locked_basis = target_basis
			_world_locked = true
			_rel_basis = cam_b.inverse() * target_basis
		elif _snap_place:
			# THE BUILD SNAP LATCHES THE WORLD ORIENTATION EVERY FRAME, and
			# without this the mode is decoration. An ordinary carry is
			# CAMERA-RELATIVE — turn on the spot and the prop swings round with
			# you — so walking round a building to reach the far wall drags the
			# panel in your hands round with you, and the 45 degree quantiser
			# then hands you whichever detent you happened to end up nearest.
			# Measured before this line: a floor deck carried four metres and set
			# down landed **45 degrees out**, and the four walls that snapped to
			# it enclosed a 4.31 x 4.63 m parallelogram instead of a 2.50 m
			# square. It is the same argument, and the same three lines, as the
			# latch that ends a Shift+E — see the block above.
			_locked_basis = target_basis
			_world_locked = true
			_rel_basis = cam_b.inverse() * target_basis
		_mark_aligned(body, true, _snap_ref)
	elif steered:
		# Plain E: you are steering it by hand, so whatever you had aligned it to
		# is not what you want any more.
		_mark_aligned(body, false)
	_was_snapping = snap_now

	# --- where the grab point should be ------------------------------------
	var aim := _aim_origin() - _camera.global_basis.z * _hold_dist
	if _rotating:
		_grab_local = target_basis.inverse() * (-(cam_b * _rot_anchor))
	var want_origin := aim - target_basis * _grab_local
	# ...and never inside the player. The whole target is shifted, not just the
	# origin, so the beam's own load reading (_track_error, which drives its
	# brightness and §8's hum) still measures how far the prop is from where the
	# tool is actually asking it to be, rather than reporting a permanent error.
	var cleared := _clear_of_player(want_origin, body)
	aim += cleared - want_origin
	want_origin = cleared
	# --- and then the BUILD SNAP moves that target onto the grid ------------
	# The TARGET, never the body. Everything below this line is the carry the
	# tool has always run; all G changes is where it is being asked to go.
	_snap_valid = false
	_snap_kind = ""
	if _snap_place:
		var placed := _snap_origin(body, target_basis, want_origin)
		if placed.has("origin"):
			want_origin = _clear_of_player(placed["origin"] as Vector3, body)
			aim = want_origin + target_basis * _grab_local
			_snap_valid = true
			_snap_kind = String(placed["kind"])
	_track_error = (body.global_transform * _grab_local).distance_to(aim)

	# --- what a freeze would place it at, and the Ctrl preview --------------
	_want_xform = Transform3D(target_basis, want_origin)
	_update_align_preview(body, cam_b, aim)
	if _freeze_pending:
		_freeze_pending = false
		_place_and_freeze(body)
		return

	# --- linear: a damped spring, gain scaled by mass -----------------------
	var m: float = maxf(float(body.get("mass")), 0.001)
	var k := mass_factor(m)
	var w := FREQ * sqrt(k)
	var kp := w * w
	var kd := 2.0 * ZETA * w
	var vel: Vector3 = body.get("linear_velocity")
	var touching: bool = body is RigidBody3D and (body as RigidBody3D).get_contact_count() > 0
	_contact_blend = move_toward(_contact_blend, 1.0 if touching else 0.0,
			CONTACT_BLEND_RATE * delta)
	# THE CONTACT CEILING LIMITS THE PUSH, NEVER THE BRAKING. Clamping the total
	# acceleration clamped the damping term too, and that is a genuinely dangerous
	# bug rather than a cosmetic one: a prop hauled in at MAX_SPEED while touching
	# the ground could then only decelerate at 200 m/s^2, so it overshot the beam
	# target by ~1.1 m and arrived 0.835 m from the camera where the near clamp
	# says 1.95. Worse, a prop that overshoots INTO the ground has its braking
	# clamped again and overshoots further - a limit cycle that pumps, and one run
	# flung a crate 60 m across the yard doing it. Splitting the terms means the
	# beam can always stop what it is carrying at full authority, and only its
	# willingness to shove is what a contact reduces.
	var push := (want_origin - body.global_position) * kp
	push = push.limit_length(lerpf(MAX_ACCEL, CONTACT_MAX_ACCEL, _contact_blend))
	var accel := push - vel * kd - _gravity
	accel = accel.limit_length(MAX_ACCEL)
	# THE SPEED CEILING IS ENFORCED ON WHERE THIS STEP WILL LEAVE THE BODY, not
	# on where it already is. Clamping the velocity that was READ at the top of
	# the frame and then applying a force on top of it lets the force put the
	# body straight back over the ceiling: measured by critic_grip_feel.gd case D
	# (scrolling the prop in and out while flicking), a crate reached 22.94 m/s
	# against a MAX_SPEED of 18. That is not cosmetic - NOTES.md ties this exact
	# number to a TUNNELLING budget, because at 22 m/s a whipped crate covers
	# 0.37 m in a physics step, which is past the ~0.375 m at which Jolt's linear
	# cast starts protecting a 1 m crate. Trimming the acceleration so the step
	# LANDS on the ceiling costs nothing anywhere else: it can only engage where
	# the clamp was already engaging.
	var vmax := speed_ceiling(m)
	var v_next := vel + accel * delta
	if v_next.length() > vmax:
		accel = (v_next.normalized() * vmax - vel) / delta
		accel = accel.limit_length(MAX_ACCEL)
	_apply_force(body, accel * m, delta)
	if vel.length() > vmax:
		body.set("linear_velocity", vel.normalized() * vmax)

	# --- angular: the same shape, through the real inertia tensor -----------
	var q_now := body.global_basis.orthonormalized().get_rotation_quaternion()
	var q_want := target_basis.get_rotation_quaternion()
	var dq := q_want * q_now.inverse()
	if dq.w < 0.0:
		dq = -dq
	var ang := dq.get_angle()
	var err_vec := Vector3.ZERO
	if ang > 0.0005:
		err_vec = dq.get_axis().normalized() * ang
	var aw := ANG_FREQ * sqrt(k)
	var spin: Vector3 = body.get("angular_velocity")
	var spin_push := err_vec * (aw * aw)
	spin_push = spin_push.limit_length(
			lerpf(MAX_ANG_ACCEL, CONTACT_MAX_ANG_ACCEL, _contact_blend))
	var alpha := spin_push - spin * (2.0 * ANG_ZETA * aw)
	alpha = alpha.limit_length(MAX_ANG_ACCEL)
	_apply_torque(body, alpha, m, delta)
	if spin.length() > MAX_ANG_SPEED:
		body.set("angular_velocity", spin.normalized() * MAX_ANG_SPEED)


## RigidBody3D has a force API; a PhysicalBone3D limb does not, and neither does
## anything else a later wave might make grabbable. PhysicsServer3D speaks to the
## RID directly and works for every body the solver owns, so the fallback is the
## server rather than a guess about which methods a class happens to expose.
func _apply_force(body: PhysicsBody3D, force: Vector3, delta: float) -> void:
	if body is RigidBody3D:
		(body as RigidBody3D).apply_central_force(force)
	else:
		PhysicsServer3D.body_apply_central_impulse(body.get_rid(), force * delta)


## Torque for a wanted angular acceleration. Uses the body's REAL inertia tensor
## where the server will hand it over, so a 4 m girder resists being spun end
## over end exactly as much as its shape says it should, and falls back to a
## solid-box estimate from the prop sidecar otherwise.
func _apply_torque(body: PhysicsBody3D, alpha: Vector3, m: float, delta: float) -> void:
	var torque := Vector3.ZERO
	var st := PhysicsServer3D.body_get_direct_state(body.get_rid())
	if st != null and st.inverse_inertia.length_squared() > 0.0:
		var axes := st.principal_inertia_axes
		var a_local := axes.transposed() * alpha
		var inv := st.inverse_inertia
		var t_local := Vector3(
				a_local.x / maxf(inv.x, 1e-6),
				a_local.y / maxf(inv.y, 1e-6),
				a_local.z / maxf(inv.z, 1e-6))
		torque = axes * t_local
	else:
		var r := 0.5
		# has_meta() FIRST. Object.get_meta(name, default) treats an explicit null
		# default as "no default given" and pushes an error, so a PhysicalBone3D
		# limb - which has no prop sidecar - spammed one error per physics frame
		# for as long as it was held.
		var pm: Variant = body.get_meta("prop_meta") if body.has_meta("prop_meta") else null
		if pm is Dictionary and (pm as Dictionary).has("size"):
			var s: Array = (pm as Dictionary)["size"]
			r = (float(s[0]) + float(s[1]) + float(s[2])) / 6.0
		torque = alpha * (m * r * r * 0.4)
	if body is RigidBody3D:
		(body as RigidBody3D).apply_torque(torque)
	else:
		PhysicsServer3D.body_apply_torque_impulse(body.get_rid(), torque * delta)


## Round a world-space orientation onto exact multiples of 45 degrees. YXZ euler,
## which keeps pitch inside +-90 so the decomposition a test reads back is the
## same one written here.
static func snap_basis(b: Basis) -> Basis:
	var e := b.get_euler(EULER_ORDER_YXZ)
	var step := deg_to_rad(SNAP_DEG)
	var s := Vector3(
			round(e.x / step) * step,
			round(e.y / step) * step,
			round(e.z / step) * step)
	return Basis.from_euler(s, EULER_ORDER_YXZ)


## THE SAME ROUNDING, IN SOMEBODY ELSE'S FRAME. Express the orientation in
## `ref`'s frame, round it there, and hand it back in world space. `ref` is
## IDENTITY for Shift+E, so `snap_basis(b) == snap_basis_in(b, IDENTITY)` and
## the world snap is not a second code path — it is this one with the world as
## the reference. That is the whole of Ctrl+E: see KEY_ALIGN.
static func snap_basis_in(b: Basis, ref: Basis) -> Basis:
	var r := ref.orthonormalized()
	return (r * snap_basis(r.inverse() * b.orthonormalized())).orthonormalized()


## How far, in degrees, `b` is from being square to `ref` — the distance to the
## nearest orientation Ctrl+E could have produced. `ref == IDENTITY` asks the
## same question about the world grid. This is the measurement the free-play
## session reported as 19.2 degrees, so the game owns it rather than a scenario.
static func out_of_square(b: Basis, ref: Basis = Basis.IDENTITY) -> float:
	var want := snap_basis_in(b, ref)
	return rad_to_deg(absf(b.orthonormalized().get_rotation_quaternion()
			.angle_to(want.get_rotation_quaternion())))


## Has this body been aligned with Shift+E or Ctrl+E and not been re-steered
## since? A HUD, a save/load wave or a duplicator can read this.
static func is_aligned(body: Node) -> bool:
	return body != null and body.get_meta(ALIGNED_META, false)


## The frame it was aligned IN — IDENTITY for a world snap, the reference prop's
## basis for a Ctrl+E. See ALIGN_REF_META.
static func align_ref_of(body: Node) -> Basis:
	if body == null or not is_instance_valid(body):
		return Basis.IDENTITY
	var v: Variant = body.get_meta(ALIGN_REF_META, Basis.IDENTITY)
	return v if v is Basis else Basis.IDENTITY


## Stamp (or clear) the "this prop was deliberately aligned" flag, and the frame
## it was aligned in. Called every frame a snap is running, and cleared the
## moment plain E steers the prop by hand: steering it yourself IS the player
## saying the alignment no longer applies. See ALIGNED_META.
func _mark_aligned(body: PhysicsBody3D, on: bool,
		ref: Basis = Basis.IDENTITY) -> void:
	if not is_instance_valid(body):
		return
	if on:
		body.set_meta(ALIGNED_META, true)
		# A world snap carries no reference, so the meta is REMOVED rather than
		# set to IDENTITY: `has_meta` is then a true answer to "was this squared
		# to something", and save/load only writes a field that means something.
		if ref.is_equal_approx(Basis.IDENTITY):
			if body.has_meta(ALIGN_REF_META):
				body.remove_meta(ALIGN_REF_META)
		else:
			body.set_meta(ALIGN_REF_META, ref)
	elif body.has_meta(ALIGNED_META):
		body.set_meta(ALIGNED_META, false)
		if body.has_meta(ALIGN_REF_META):
			body.remove_meta(ALIGN_REF_META)


## THE RAY THAT FINDS WHAT TO SQUARE TO. Same origin and reach as `_aim()`, but
## the held body — and every member of a weld group it belongs to — is excluded,
## because while you are carrying a girder toward a cart the girder is the first
## thing your own crosshair is on. Point at the plaza, the sky, or the assembly
## you are holding and there is no reference: Ctrl+E is then Shift+E.
func _align_scan(body: PhysicsBody3D) -> void:
	_align_ref = null
	_align_basis = Basis.IDENTITY
	_align_hit = Vector3.ZERO
	_align_norm = Vector3.ZERO
	if _camera == null:
		return
	var from := _aim_origin()
	var to := from - _camera.global_basis.z * MAX_REACH
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collide_with_areas = false
	q.collide_with_bodies = true
	var ex: Array[RID] = [body.get_rid()]
	if _player != null:
		ex.append(_player.get_rid())
	for part in _weld_group(body):
		if part is PhysicsBody3D:
			ex.append((part as PhysicsBody3D).get_rid())
	q.exclude = ex
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return
	# WHERE THE RAY LANDED IS RECORDED EVEN WHEN IT LANDED ON THE WORLD, and
	# that is the whole reason the build snap can put the FIRST piece of a
	# building down. `target_of()` answers null for the plaza — it is a
	# StaticBody, not a prop — so Ctrl+E correctly has no reference to square to;
	# but "sit this wall on the surface I am pointing at" is a perfectly good
	# placement, and it needs the point and the normal, not a prop.
	_align_hit = hit.get("position") as Vector3
	_align_norm = hit.get("normal") as Vector3
	var b := target_of(hit.get("collider"))
	if b == null or b == body:
		return
	_align_ref = b
	_align_basis = b.global_basis.orthonormalized()


# =====================================================================
#  THE BUILD SNAP — where a piece actually lands
# =====================================================================
## Where the held body's ORIGIN should be this frame, given the orientation the
## rotation snap has already chosen. Returns {origin, kind} — `kind` is "face"
## (flush against a prop), "ground" (sat on the world surface under the
## crosshair) or "grid" (the world lattice, when the crosshair is on nothing).
##
## EVERYTHING IS SOLVED FOR THE BOUNDING BOX'S CENTRE and converted back to the
## origin at the end. That is not pedantry: a piece whose mesh is not centred on
## its body origin — an entity, a sheet with a folded lip — would otherwise land
## flush by its origin and stick through the wall by its overhang.
func _snap_origin(body: PhysicsBody3D, tb: Basis,
		raw_origin: Vector3) -> Dictionary:
	var hbox := _body_box(body)
	var hc := hbox.get_center()
	var hh := hbox.size * 0.5
	var raw_c := raw_origin + tb * hc
	var out := raw_c
	var kind := "grid"
	var have_face := _align_norm.length_squared() > 0.25

	if have_face and _align_ref != null and is_instance_valid(_align_ref):
		# --- 1. FLUSH AGAINST A PROP'S FACE --------------------------------
		var rb := _align_basis
		var rbox := _body_box(_align_ref)
		var rp: Vector3 = _align_ref.global_transform * rbox.get_center()
		var rh := rbox.size * 0.5
		var hl := _extent_in(tb, hh, rb)
		var ax := _dominant(rb, _align_norm)
		var sgn := signf(_axis(rb, ax).dot(_align_norm))
		if sgn == 0.0:
			sgn = 1.0
		# THE TANGENTIAL ANCHOR IS WHERE THE PIECE ALREADY IS, and this is the
		# one place in the snap where two reasonable answers had to be measured
		# against each other rather than argued about.
		#
		# The other candidate is the point the crosshair is on, and it is the
		# better answer for the GROUND branch below (where it is used) because
		# the piece is being set down on an open surface. Against a PROP it is
		# wrong, and the reason is size: a reference face is often much smaller
		# than the piece going against it. A 2.50 m roof unit landing on a 0.25 m
		# wall head has to sit four lattice steps off the point you can point at,
		# and the aim point cannot express that at all — measured, the roof
		# landed 1.25 m out and hanging off the building. Anchoring on the piece
		# means the snap closes the last few centimetres of a placement the
		# player has already made with the beam, which is what a snap is.
		var d := rb.transposed() * (raw_c - rp)
		d[ax] = sgn * (rh[ax] + hl[ax] + SNAP_SEAM)
		for i in 3:
			if i != ax:
				d[i] = _edge_snap(d[i], rh[i], hl[i])
		out = rp + rb * d
		kind = "face"
	elif have_face:
		# --- 2. SAT ON THE WORLD SURFACE UNDER THE CROSSHAIR ---------------
		# The plaza, a dev wall, the building's roof. There is no prop to borrow
		# a frame or an edge from, so the face gives the height and the world
		# lattice gives the other two axes.
		var hl2 := _extent_in(tb, hh, Basis.IDENTITY)
		var ax2 := _dominant(Basis.IDENTITY, _align_norm)
		var sgn2 := signf(_align_norm[ax2])
		if sgn2 == 0.0:
			sgn2 = 1.0
		out = _align_hit
		out[ax2] = _align_hit[ax2] + sgn2 * (hl2[ax2] + SNAP_SEAM)
		for i in 3:
			if i != ax2:
				out[i] = _lattice(_align_hit[i], hl2[i])
		kind = "ground"
	else:
		# --- 3. NOTHING UNDER THE CROSSHAIR: the world lattice --------------
		var hl3 := _extent_in(tb, hh, Basis.IDENTITY)
		for i in 3:
			out[i] = _lattice(raw_c[i], hl3[i])

	# THE PULL FENCE. See SNAP_MAX_PULL: a face metres past where the beam is
	# holding the prop is a place, not a placement. The lattice can never move a
	# prop more than half a step, so falling back to it always leaves the mode
	# doing something and never doing something violent.
	if out.distance_to(raw_c) > SNAP_MAX_PULL:
		var hl4 := _extent_in(tb, hh, Basis.IDENTITY)
		out = raw_c
		for i in 3:
			out[i] = _lattice(raw_c[i], hl4[i])
		kind = "grid"
	return {"origin": out - tb * hc, "kind": kind}


## Round one world coordinate so that the box's LOW FACE lands on the lattice.
static func _lattice(centre: float, half: float) -> float:
	return roundf((centre - half) / SNAP_STEP) * SNAP_STEP + half


## SLIDING ALONG THE FACE: the lattice is anchored at the REFERENCE PROP'S OWN
## EDGES, not at its centre and not at the world.
##
## THIS IS THE RULE THAT MAKES BUILDINGS, and centre-rounding is not. A 2.00 m
## wall panel stood on a 2.00 m floor deck with its outer face flush to the
## deck's edge wants its centre 0.875 m off the deck's centre — half the deck
## minus half the wall's thickness — and 0.875 is not a multiple of anything. Say
## it in EDGES instead and it is exact and obvious: the wall's near edge lands on
## the deck's near edge, or a whole 0.25 m in from it.
##
## Both anchors are offered — measured from the reference's low edge and from
## its high edge — and the nearer answer to what the player is actually asking
## for wins, so a piece flushes to whichever end of the reference you are aiming
## at. For two pieces of the same size both lattices coincide at zero, which is
## why "wall on wall" and "floor on floor" land dead centre without a special
## case.
static func _edge_snap(d: float, rh: float, hl: float) -> float:
	var lo := -rh + hl + roundf((d + rh - hl) / SNAP_STEP) * SNAP_STEP
	var hi := rh - hl - roundf((rh - hl - d) / SNAP_STEP) * SNAP_STEP
	return lo if absf(lo - d) <= absf(hi - d) else hi


## Basis column `i` — the axis, not the row. `Basis[i]` is a ROW in Godot and
## every use here means an axis, so it goes through one accessor rather than
## being got right in four places and wrong in the fifth.
static func _axis(b: Basis, i: int) -> Vector3:
	return b.x if i == 0 else (b.y if i == 1 else b.z)


## Which of `b`'s three axes the normal is most nearly parallel to.
static func _dominant(b: Basis, n: Vector3) -> int:
	var best := 0
	var bv := absf(_axis(b, 0).dot(n))
	for i in [1, 2]:
		var v := absf(_axis(b, i).dot(n))
		if v > bv:
			bv = v
			best = i
	return best


## The half-extent of a box of half-size `hh`, oriented by `tb`, measured along
## each of `rb`'s three axes. This is what lets a piece be set down flush against
## a face whatever way round it is being held.
static func _extent_in(tb: Basis, hh: Vector3, rb: Basis) -> Vector3:
	var out := Vector3.ZERO
	for j in 3:
		var a := _axis(rb, j)
		out[j] = absf(tb.x.dot(a)) * hh.x + absf(tb.y.dot(a)) * hh.y \
				+ absf(tb.z.dot(a)) * hh.z
	return out


## A body's bounding box IN ITS OWN FRAME. The prop sidecar's `size` where there
## is one (every prop and every entity has one), the mesh's own AABB otherwise,
## and a 0.5 m cube as the last resort so a ragdoll limb still snaps to
## something sane instead of to nothing.
func _body_box(body: Node3D) -> AABB:
	if body.has_meta("prop_meta"):
		var pm: Variant = body.get_meta("prop_meta")
		if pm is Dictionary and (pm as Dictionary).has("size"):
			var s: Array = (pm as Dictionary)["size"]
			var v := Vector3(float(s[0]), float(s[1]), float(s[2]))
			return AABB(-v * 0.5, v)
	var mi := mesh_of(body)
	if mi != null and mi.mesh != null:
		var a := mi.mesh.get_aabb()
		var xf := body.global_transform.affine_inverse() * mi.global_transform
		var out := AABB(xf * a.position, Vector3.ZERO)
		for i in 8:
			out = out.expand(xf * a.get_endpoint(i))
		return out
	return AABB(Vector3(-0.25, -0.25, -0.25), Vector3.ONE * 0.5)


## The 50%-blue preview of where Ctrl+E would put the held prop. Computed with
## exactly the arithmetic the drive above uses for the real target, so the ghost
## is a promise and not an illustration: the same quantiser, the same grab
## point, the same player keep-out.
func _update_align_preview(body: PhysicsBody3D, cam_b: Basis, aim: Vector3) -> void:
	_align_preview_on = false
	if not align_held():
		return
	var mi := mesh_of(body)
	if mi == null:
		return
	var pb := snap_basis_in(_target_world(cam_b), _align_basis)
	var po := _clear_of_player(aim - pb * _grab_local, body)
	# The mesh usually sits at some offset inside its body; the ghost has to be
	# drawn where THAT will be, not where the origin will be.
	var local := body.global_transform.affine_inverse() * mi.global_transform
	_align_preview = Transform3D(pb, po) * local
	_align_preview_on = true


## RE-ESTABLISH THE WORLD LOCK ON A RE-GRAB. Without this the snap is a
## single-carry effect - see ALIGNED_META for the measurements. The prop must
## still BE square (RELATCH_TOL_DEG) or the flag is dropped instead: the tool
## re-asserts an alignment you made, it never invents one.
func _relatch_alignment(body: PhysicsBody3D) -> void:
	if not is_aligned(body):
		return
	# IN THE FRAME IT WAS ALIGNED IN. A girder squared to a cart is not on the
	# world's grid and never was, so measuring it against the world would find
	# it 19 degrees out, drop the flag, and hand it back to the camera-relative
	# carry — which is the whole failure Ctrl+E exists to fix, reintroduced one
	# re-grab later. See ALIGN_REF_META.
	var ref := align_ref_of(body)
	var now := body.global_basis.orthonormalized()
	var grid := snap_basis_in(now, ref)
	var off := rad_to_deg(absf(now.get_rotation_quaternion().angle_to(
			grid.get_rotation_quaternion())))
	if off > RELATCH_TOL_DEG:
		body.set_meta(ALIGNED_META, false)
		if body.has_meta(ALIGN_REF_META):
			body.remove_meta(ALIGN_REF_META)
		return
	_snap_ref = ref
	_locked_basis = grid
	_world_locked = true
	_rel_basis = _cam_basis().inverse() * grid


## Project a wanted world point out of the player's own capsule. See the
## PLAYER_KEEPOUT_* comments: this is the whole of the "a held prop can end up
## jammed inside you" fix, and it is deliberately a clamp on the TARGET rather
## than a change to the collision exception, which is load-bearing elsewhere.
func _clear_of_player(want: Vector3, body: PhysicsBody3D) -> Vector3:
	if _player == null:
		return want
	var axis := _player.global_position
	var feet := axis.y
	var top := feet + Player.CAPSULE_HEIGHT
	var r_prop := _keepout_radius(body)
	var vgain := 1.0
	if want.y > top:
		vgain = clampf(1.0 - (want.y - top) / (r_prop + PLAYER_KEEPOUT_FADE), 0.0, 1.0)
	if vgain <= 0.0:
		return want
	var keep := (Player.CAPSULE_RADIUS + r_prop + PLAYER_KEEPOUT_MARGIN) * vgain
	var flat := Vector2(want.x - axis.x, want.z - axis.z)
	if flat.length() >= keep:
		return want
	var dir := flat.normalized() if flat.length() > 1e-3 else _flat_forward()
	return Vector3(axis.x + dir.x * keep, want.y, axis.z + dir.y * keep)


## How far the prop's own centre has to sit from the player's axis for the prop
## to clear it. The prop's NARROW cross-section, not its bounding sphere: a 4 m
## girder held broadside overlaps you by its 0.1 m half-thickness, and pushing
## its centre 2 m away because it happens to be long would shove every girder
## across the plaza. Clamped so a pathological sidecar cannot disable the
## keep-out or turn it into a bulldozer.
func _keepout_radius(body: PhysicsBody3D) -> float:
	var half := [0.35, 0.35, 0.35]
	if body.has_meta("prop_meta"):
		var pm: Variant = body.get_meta("prop_meta")
		if pm is Dictionary and (pm as Dictionary).has("size"):
			var s: Array = (pm as Dictionary)["size"]
			half = [float(s[0]) * 0.5, float(s[1]) * 0.5, float(s[2]) * 0.5]
	half.sort()
	return clampf(Vector2(half[0], half[1]).length(), 0.12, 0.95)


## The player's facing, flattened. Only used when the wanted point is dead on
## the player's own axis and there is therefore no radial direction to push
## along - looking straight down is exactly that case.
func _flat_forward() -> Vector2:
	var f := -_camera.global_basis.z if _camera != null else Vector3.FORWARD
	var v := Vector2(f.x, f.z)
	if v.length() < 1e-4 and _player != null:
		var b := _player.global_basis
		v = Vector2(-b.z.x, -b.z.z)
	if v.length() < 1e-4:
		return Vector2(0.0, -1.0)
	return v.normalized()


# =====================================================================
#  presentation — beam, coils, viewmodel reaction, freeze shimmer
# =====================================================================
func _process(delta: float) -> void:
	var want_charge := 1.0 if _held != null else 0.0
	_charge = move_toward(_charge, want_charge, CHARGE_RATE * delta)
	# THE COILS ARE HALF THE WEIGHT CHANNEL. `load` is eased rather than snapped
	# so swapping a plank for a ramp is the tool taking the strain, not a cut.
	var want_load := 0.0
	if _held != null and is_instance_valid(_held):
		want_load = mass_load(maxf(float(_held.get("mass")), 0.001))
	_coil_load = move_toward(_coil_load, want_load, CHARGE_RATE * delta)
	if _coil_mat != null:
		_coil_mat.set_shader_parameter("charge", _charge)
		_coil_mat.set_shader_parameter("load", _coil_load)

	_recoil = maxf(_recoil - delta * 4.5, 0.0)
	_ring_phase = fposmod(_ring_phase + delta * RING_SPEED, 1.0)
	_update_rig(delta)
	# VISIBLE IN BOTH VIEWS. In third person `_update_rig` has put it in the
	# avatar's hand rather than on the camera - see THE TOOL IN THIRD PERSON.
	rig.visible = _vm_allowed and is_active()
	if crosshair != null:
		crosshair.set_state(_hover != null, _held != null, delta)
		crosshair.set_focus(aim_screen_point(), delta)

	if _held != null and is_instance_valid(_held):
		_update_beam()
	else:
		_show_beam(false)

	var i := _flashes.size() - 1
	while i >= 0:
		var f: Dictionary = _flashes[i]
		f["t"] = float(f["t"]) - delta
		# READ IT UNTYPED FIRST. The freeze flash outlives the prop whenever
		# something removes a prop in the 0.4 s after it was frozen - a cleanup,
		# an undo, the Remover, a blast - and `var mesh: MeshInstance3D = ...`
		# pushes "Trying to assign invalid previously freed instance" BEFORE the
		# is_instance_valid() below ever runs. Measured: 127 errors in one
		# cleanup of eight frozen props. A typed assignment is a validity check
		# that fires before yours.
		var mesh: Variant = f["mesh"]
		if not is_instance_valid(mesh) or float(f["t"]) <= 0.0:
			if is_instance_valid(mesh):
				(mesh as MeshInstance3D).set_instance_shader_parameter("flash", 0.0)
			_flashes.remove_at(i)
		else:
			var u := float(f["t"]) / FLASH_TIME
			(mesh as MeshInstance3D).set_instance_shader_parameter(
					"flash", FLASH_PEAK * u * u)
		i -= 1


## Idle placement plus two reactions: a lag-behind sway when you turn (the tool
## has mass too) and a short recoil rock when the beam latches.
func _update_rig(delta: float) -> void:
	if _player == null:
		_last_yaw = 0.0
	var yaw: float = _player.rotation.y if _player != null else 0.0
	var pitch: float = _camera.global_rotation.x if _camera != null else 0.0
	var dyaw := wrapf(yaw - _last_yaw, -PI, PI)
	var dpitch := pitch - _last_pitch
	_last_yaw = yaw
	_last_pitch = pitch

	var want := Vector2(clampf(dyaw / maxf(delta, 0.0001), -6.0, 6.0),
			clampf(dpitch / maxf(delta, 0.0001), -6.0, 6.0))
	_sway = _sway.lerp(want, clampf(SWAY_LAG * delta, 0.0, 1.0))

	# --- third person: the tool is a WORLD object, held in the avatar's hand ---
	if _third_person() and _player != null and _player.has_method("hand_transform"):
		if not rig.top_level:
			rig.top_level = true
			_set_vm_shadows(true)
		var hold := Transform3D(Basis.from_euler(Vector3(
				deg_to_rad(TP_HOLD_ROT_DEG.x), deg_to_rad(TP_HOLD_ROT_DEG.y),
				deg_to_rad(TP_HOLD_ROT_DEG.z))).scaled(Vector3.ONE * TP_SCALE),
				TP_HOLD_POS)
		rig.global_transform = (_player.hand_transform() as Transform3D) * hold
		return
	if rig.top_level:
		rig.top_level = false
		_set_vm_shadows(false)

	var t := _idle_xform
	var bob := sin(Time.get_ticks_msec() * 0.0013) * 0.0016
	var off := Vector3(_sway.x * SWAY_GAIN, -_sway.y * SWAY_GAIN + bob,
			RECOIL_KICK * _recoil)
	# While the beam is live the emitter is pushed a hair forward and canted up:
	# the tool is doing work, and you can see it in the pose as well as the coils.
	off.z -= 0.012 * _charge
	var tilt := Basis.from_euler(Vector3(
			-0.05 * _sway.y * 0.06 + 0.10 * _recoil,
			-0.06 * _sway.x * 0.06,
			0.05 * _sway.x * 0.06))
	t.basis = _idle_xform.basis * tilt
	t.origin = _idle_xform.origin + _idle_xform.basis.orthonormalized() * off
	rig.transform = t


## Where the beam is SEEN to come from. First person: the viewmodel's emitter
## ring. Third person: the blockout's hands, because a beam leaving a camera 3 m
## behind the player's back is the single most obvious way to give the trick
## away. Lerped across the blend so the swap has no seam.
func beam_origin() -> Vector3:
	if _player == null or not _player.has_method("beam_origin"):
		return muzzle.global_position
	var b: float = _player.view_blend()
	if b <= 0.0:
		return muzzle.global_position
	return muzzle.global_position.lerp(_player.beam_origin(), b)


## THE MASS THE BEAM IS CARRYING, 0..1. Not the tracking error - this one does
## not go away when you stand still, which is the entire point of it. Log-scaled
## because the library spans 2.8 kg to 1,149 kg and a linear read would put every
## prop a player actually builds with in the bottom tenth.
static func mass_load(m: float) -> float:
	if m <= 0.0:
		return 0.0
	return clampf(log(maxf(m, 0.01) / LOAD_LIGHT) / log(LOAD_HEAVY / LOAD_LIGHT),
			0.0, 1.0)


## A point on the sagging rod. u = 0 at the emitter, 1 at the grab point. The bow
## is a plain parabola in WORLD down, so the rod hangs the way a loaded cable
## hangs whatever direction you are aiming, and both ends stay exactly where they
## were - critic_grip_views' "the beam leaves the HANDS at 0.0000 m" and the
## 3.6558 m carry parity are measurements on the ENDPOINTS and cannot move.
func _rod_point(start: Vector3, end: Vector3, sag: float, u: float) -> Vector3:
	return start.lerp(end, u) + Vector3.DOWN * (sag * 4.0 * u * (1.0 - u))


func _rod_tangent(start: Vector3, end: Vector3, sag: float, u: float) -> Vector3:
	var t := (end - start) + Vector3.DOWN * (sag * 4.0 * (1.0 - 2.0 * u))
	if t.length_squared() < 1e-9:
		return (end - start).normalized()
	return t.normalized()


func _update_beam() -> void:
	var start := beam_origin()
	var end := grab_point()
	var d := end - start
	var span := d.length()
	if span < 0.02:
		_show_beam(false)
		return
	var dir := d / span

	# STRAIN: how far the prop is trailing the beam RIGHT NOW. A heavy prop being
	# dragged hard makes the beam visibly work (§8 also asks the hum to pitch up
	# here). The energy ceilings are a §2.4 BUDGET, measured on real frames, not
	# taste. The trap is that GLOW adds its own blurred copy back on top, in the
	# beam's own colour: at the first energies tried, the pixel a fully-loaded
	# beam wrote was already rgb(239,255,255) and the bloom on top of it pushed
	# 1,183 pixels of one frame to pure #ffffff, which hard rule 4 forbids. What
	# buys the headroom back is confining the white-hot #d0f0ff to a thin core
	# line (core_bias 4.5 in mat_beam_core.tres) so the bulk of the beam is the
	# red-starved #3db8f2 and the glow it feeds is red-starved too. Change either
	# end of this and re-measure a real frame, with a prop jammed at MIN_DIST -
	# that is the worst case, not a prop held out at arm's length.
	var strain := clampf(_track_error / 1.2, 0.0, 1.0)
	# LOAD: what is on the beam. See THE WEIGHT CHANNEL above. Nothing below
	# multiplies an ENERGY by it - the weight read is SHAPE (sag, packing,
	# collars, girth), because shape is free under hard rule 4 and energy is not.
	var load := 0.0
	if _held != null and is_instance_valid(_held):
		load = mass_load(maxf(float(_held.get("mass")), 0.001))
	var sag := SAG_MAX * span * load

	# NEAR FADE. A beam only a metre long is a metre from the eye, so it covers a
	# huge slab of screen at full energy for no gain. It is also the one case that
	# could still break hard rule 4: additive blue over the ALREADY BRIGHT orange
	# dev panel (#d98e3a renders about rgb(217,142,58)) puts every channel over
	# the line at once, and that measured 928 pure-#ffffff pixels with a crate
	# jammed into a dev wall at MIN_DIST. Halving the energy over the first couple
	# of metres fixes it and looks better besides.
	var near := clampf(span / 2.2, 0.5, 1.0)
	# THIRD PERSON MAKES THE BEAM A FAT CORD, and this is a legibility fix rather
	# than a taste one. In third person the camera looks ALONG the aim line and
	# the beam runs along that same line from the player's hands, so it is seen
	# almost exactly end-on and the player's own body and the carried prop occlude
	# most of what is left. Measured on a real carry frame: 2,920 pixels of beam in
	# first person against 175 in third, and swinging the view does not help
	# because the whole rig - camera, player, prop - yaws together and the geometry
	# is unchanged. Widening is the safe lever: hard rule 4 is about pixel VALUES,
	# and a wider tube at the same energy writes the same values to more pixels, so
	# the §2.4 ceiling and the glow budget are untouched.
	var girth := 1.0
	if _player != null and _player.has_method("view_blend"):
		girth = 1.0 + 1.2 * float(_player.view_blend())
	# ...and the same argument is what lets the LOAD thicken the halo: more pixels
	# at the same per-pixel value, never a higher value.
	var core_r := BEAM_CORE_R * girth * (1.0 + 0.45 * strain)
	var halo_r := BEAM_HALO_R * girth * (1.0 + 0.55 * strain + 0.35 * load)
	var core_e := (1.35 + 0.15 * strain) * near
	var halo_e := (1.2 + 0.5 * strain) * near

	# ONE `energy` WRITE PER MATERIAL PER FRAME, not one per segment. Every core
	# segment shares mat_beam_core.tres and every halo segment shares
	# mat_beam_halo.tres (extend, never duplicate - §5), so writing the same
	# uniform inside the loop marked the same resource dirty eight times a frame
	# for no effect. The per-segment data is all in the transform.
	var mc := beam_core.material_override as ShaderMaterial
	if mc != null:
		mc.set_shader_parameter("energy", core_e)
	var mh := beam_halo.material_override as ShaderMaterial
	if mh != null:
		mh.set_shader_parameter("energy", halo_e)
	for i in BEAM_SEGMENTS:
		var u0 := float(i) / float(BEAM_SEGMENTS)
		var u1 := float(i + 1) / float(BEAM_SEGMENTS)
		var p0 := _rod_point(start, end, sag, u0)
		var p1 := _rod_point(start, end, sag, u1)
		var seg := p1 - p0
		var seg_len := seg.length()
		if seg_len < 1e-5:
			continue
		var ax := seg / seg_len
		var right := ax.cross(Vector3.UP)
		if right.length_squared() < 1e-6:
			right = ax.cross(Vector3.RIGHT)
		right = right.normalized()
		var fwd := right.cross(ax).normalized()
		var mid := (p0 + p1) * 0.5
		_set_beam(_core_segs[i], mid, right, ax, fwd, seg_len, core_r)
		_set_beam(_halo_segs[i], mid, right, ax, fwd, seg_len, halo_r)

	_update_rings(start, end, dir, span, sag, strain, load)


## The travelling hoops and the grip collars. See THE CARRY RINGS above for why
## the hoops exist and why they are stronger in third person than in first, and
## THE WEIGHT CHANNEL for why their number, spacing and the collar stack are the
## load read.
func _update_rings(start: Vector3, end: Vector3, dir: Vector3, span: float,
		sag: float, strain: float, load: float) -> void:
	if _rings.is_empty():
		return
	var blend := 0.0
	if _player != null and _player.has_method("view_blend"):
		blend = float(_player.view_blend())
	var view_gain: float = RING_FP_GAIN + (1.0 - RING_FP_GAIN) * blend
	var eye := _camera.global_position if _camera != null else start
	var live := int(round(lerpf(float(RING_N_LIGHT), float(RING_N_HEAVY), load)))
	live = clampi(live, 1, _rings.size())

	for i in _rings.size():
		var mi := _rings[i]
		if i >= live:
			mi.visible = false
			continue
		# Evenly spaced in phase, then the whole RANGE is squeezed toward the
		# prop as the load rises - see RING_PACK.
		var t := fposmod(_ring_phase + float(i) / float(live), 1.0)
		var u := lerpf(t, RING_PACK + (1.0 - RING_PACK) * t, load)
		var pos := _rod_point(start, end, sag, u)
		var flare := 1.0 + RING_LOAD_FLARE * load
		if LEGACY_TIP:
			flare = 1.0
		var r := clampf(span * lerpf(
				lerpf(RING_R_NEAR_FP, RING_R_NEAR, blend),
				lerpf(RING_R_FAR_FP, RING_R_FAR, blend), u) * flare,
				RING_R_MIN, RING_R_MAX)
		# Fade in as it leaves the emitter and out as it closes on the prop, so a
		# hoop never pops into existence inside the player's hand or clips into
		# the crate it is gripping. The far end of that fade used to be 0.80..1.0,
		# which is why the pixels where the beam met the prop measured the PROP's
		# own colour; the collars below now own that last stretch, so the hoops
		# only have to clear the ones in front of them.
		var g := smoothstep(0.0, 0.18, u) \
				* (1.0 - smoothstep(0.80 if LEGACY_TIP else 0.86,
				1.0 if LEGACY_TIP else 1.02, u))
		# ...and never at full strength right in front of the lens.
		g *= clampf(eye.distance_to(pos) / RING_NEAR_M, 0.0, 1.0)
		g *= view_gain * (0.85 + 0.35 * strain) \
				* lerpf(1.0, RING_CROWD_GAIN, load)
		_place_hoop(mi, pos, _rod_tangent(start, end, sag, u), r, g)

	# --- the grip collars, pinned at the prop end -------------------------
	var n_collar := int(round(lerpf(1.0, float(COLLAR_MAX), load)))
	n_collar = clampi(n_collar, 1, _collars.size())
	var gap := lerpf(COLLAR_GAP_LIGHT, COLLAR_GAP_HEAVY, load)
	var cr := span * lerpf(
			lerpf(COLLAR_R_FP_LIGHT, COLLAR_R_FP_HEAVY, load),
			lerpf(COLLAR_R_TP_LIGHT, COLLAR_R_TP_HEAVY, load), blend)
	cr = clampf(cr, RING_R_MIN, RING_R_MAX)
	for i in _collars.size():
		var mi := _collars[i]
		if i >= n_collar or LEGACY_TIP:
			mi.visible = false
			continue
		# Measured BACK along the rod from the grab point, in metres rather than
		# in span fractions, so the stack looks the same clenched grip whether the
		# prop is at MIN_DIST or nine metres out.
		var back := COLLAR_STANDOFF + float(i) * gap
		var u := clampf(1.0 - back / maxf(span, 0.01), 0.06, 0.999)
		var pos := _rod_point(start, end, sag, u)
		# The furthest collar back is the faintest, so the stack reads as a grip
		# closing on the prop rather than as four identical rings.
		var g := view_gain * (0.95 + 0.25 * strain) \
				* lerpf(1.0, 0.55, float(i) / maxf(float(COLLAR_MAX - 1), 1.0)) \
				* lerpf(1.0, COLLAR_CROWD_GAIN, load)
		g *= clampf(eye.distance_to(pos) / RING_NEAR_M, 0.0, 1.0)
		_place_hoop(mi, pos, _rod_tangent(start, end, sag, u),
				cr * lerpf(1.0, 0.80, float(i) / maxf(float(COLLAR_MAX - 1), 1.0)),
				g)


func _place_hoop(mi: MeshInstance3D, pos: Vector3, axis: Vector3, r: float,
		g: float) -> void:
	var right := axis.cross(Vector3.UP)
	if right.length_squared() < 1e-6:
		right = axis.cross(Vector3.RIGHT)
	right = right.normalized()
	var fwd := right.cross(axis).normalized()
	mi.visible = _beam_allowed
	mi.global_transform = Transform3D(Basis(right * r, axis * r, fwd * r), pos)
	mi.set_instance_shader_parameter("gain", g)


func _set_beam(mi: MeshInstance3D, mid: Vector3, x: Vector3, y: Vector3, z: Vector3,
		length: float, radius: float) -> void:
	mi.visible = _beam_allowed
	mi.global_transform = Transform3D(Basis(x * radius, y * length, z * radius), mid)


func _show_beam(on: bool) -> void:
	var vis := on and _beam_allowed
	if not vis:
		# The axis cross only ever exists while something is in the beam, so
		# anything that puts the beam away puts it away too - including the
		# scenarios that hide every overlay to measure world pixels.
		for mi in _axis_bars:
			if mi != null:
				mi.visible = false
	for arr in [_core_segs, _halo_segs, _rings, _collars]:
		for mi in arr:
			if mi != null:
				mi.visible = vis
	# ...and the two .tscn nodes directly, for the window between _ready()'s
	# _show_beam(false) and _build_beam() populating the arrays.
	if beam_core != null:
		beam_core.visible = vis
	if beam_halo != null:
		beam_halo.visible = vis


## TEST HOOK, the same shape as show_viewmodel(). A scenario that wants to prove
## the beam is really being drawn has to capture the same frame without it and
## diff, and it cannot do that by setting `visible = false` on the meshes: the
## tool rewrites their visibility every frame it is carrying something, so the
## "beam off" capture comes back with the beam still in it and the diff is a
## couple of hundred pixels of ripple animation. This latches.
func show_beam(on: bool) -> void:
	_beam_allowed = on
	if not on:
		_show_beam(false)
