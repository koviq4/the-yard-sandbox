extends RefCounted
class_name WorldGravity

## THE ONE PLACE THAT KNOWS HOW HARD THINGS FALL.
##
## Before this file the game had TWO gravities and both of them were literals:
##
##   * `physics/3d/default_gravity` is not written in project.godot at all, so
##     every RigidBody3D in the yard falls at Godot's **9.8 m/s^2** — that is
##     the number a crate, a ragdoll, a wheel and a thruster live under;
##   * `Player.GRAVITY` is **18.0 m/s^2**, deliberately heavier than real g
##     ("physics-demo snappy" — its own comment), and `Civilian.GRAVITY` copies
##     it verbatim so a walking NPC and the player fall at the same rate.
##
## A settings panel that let a player pick the moon had to change BOTH, in the
## same ratio, or the player would flutter down while the crate they dropped
## went like a stone. So the two numbers moved here, side by side, with one
## dimensionless `scale` on top of them. Nothing else changed: at `scale = 1.0`
## `world_g()` returns 9.8 and `player_g()` returns 18.0, the same floats, and
## `tests/scenarios/environment.gd` asserts both against `Player.GRAVITY` and
## against `ProjectSettings` every run so a later edit to either literal is
## caught rather than silently disagreeing.
##
## =====================================================================
##  WHY A SCALE AND NOT TWO INDEPENDENT NUMBERS
## =====================================================================
## Because the player IS the reference for everything else. The jump arc
## (`JUMP_VELOCITY` 6.0 gives ~1.0 m of hang at 18.0), the step-up height, the
## Grip Beam's carry spring and the balloon's lift are all tuned against a fixed
## ratio between "how fast the player falls" and "how fast the world falls". A
## panel that let those two drift apart would be a panel that breaks the game's
## feel in ways nobody could describe. One knob, two consistent numbers.
##
## =====================================================================
##  WHO READS THIS, AND WHO STILL DOES NOT
## =====================================================================
## Reads it live: `Player._physics_process`, `Civilian`, and `YardEnv`, which
## also pushes the world figure into (a) an `Area3D` gravity override that is
## what the solver actually integrates, (b) `ProjectSettings` so any script that
## reads `physics/3d/default_gravity` at `_ready()` gets the right answer, and
## (c) every live `GripBeam`'s cached gravity vector.
##
## Does NOT read it, and the numbers are in NOTES.md as a handoff:
## `BalloonLink.GRAVITY` and `HoverLink.GRAVITY` are both `const 9.8`, so a
## balloon and a hoverball still size their lift against Earth whatever the
## world is doing. `scripts/tools/*` belongs to the flight wave and this wave
## did not edit it.

## Earth. These two ARE the shipped literals; see the header.
const WORLD_G := 9.8              ## Godot's default_gravity, what a prop falls at
const PLAYER_G := 18.0            ## Player.GRAVITY / Civilian.GRAVITY

## The presets the settings panel offers, as a dimensionless scale on both.
##
## `moon` is the real ratio (1.622 / 9.807 = 0.1654), `heavy` is exactly 2x so
## the arithmetic a player does in their head ("twice as hard") is the
## arithmetic the game does, and `zero` is zero — not 0.01, because a sandbox
## that promises zero g and delivers a slow drift downward is a worse toy than
## one that promises nothing.
const PRESETS := {
	"earth": 1.0,
	"moon": 0.1654,
	"zero": 0.0,
	"heavy": 2.0,
}

## The order they are drawn in, hardest-to-explain last.
const PRESET_ORDER := ["earth", "moon", "zero", "heavy"]

const PRESET_LABEL := {
	"earth": "Earth", "moon": "Moon", "zero": "Zero", "heavy": "Heavy",
}

const DEFAULT := "earth"

## The live scale. A `static var` for the same reason `GripBeam`'s tuning
## numbers are: it is one global fact about the running world, every reader
## wants the current value and no reader wants a copy of it.
static var scale := 1.0

## The preset name the scale came from, or "" if a slider set it directly.
static var preset := DEFAULT


static func world_g() -> float:
	return WORLD_G * scale


static func player_g() -> float:
	return PLAYER_G * scale


## Set from a named preset. Returns false (and changes nothing) for a name that
## is not in PRESETS — a panel cannot invent a gravity by mistyping it.
static func set_preset(id: String) -> bool:
	if not PRESETS.has(id):
		return false
	preset = id
	scale = float(PRESETS[id])
	return true


static func is_default() -> bool:
	return preset == DEFAULT and scale == 1.0


## Back to Earth, exactly. `1.0` is written, not computed, so the restored
## floats are bit-identical to boot.
static func reset() -> void:
	preset = DEFAULT
	scale = 1.0


## How long a body dropped from `h` metres takes to land, ignoring drag —
## sqrt(2h/g). Infinity at zero g, which is the honest answer and is what the
## settings panel prints. Used by the panel's read-out and asserted against a
## real measured drop in `tests/scenarios/environment.gd`.
static func fall_time(h: float) -> float:
	var g := world_g()
	if g <= 0.0:
		return INF
	return sqrt(2.0 * h / g)
