extends FirearmTool
class_name SlugPistol

## THE SLUG PISTOL — the sidearm. A one-handed powder-actuated slug driver.
##
## A 0.90 kg steel slug at 150 m/s: **135 N·s** and **10.1 kJ**. Everything
## about how it behaves is those two numbers going through `FirearmTool` and
## `WeaponTool.land()`, so the only thing this file contains is the numbers, the
## argument for them, and where the model's muzzle is.
##
## WHY THE SLUG IS SO HEAVY AND SO SLOW. A jacketed rifle bullet is about 0.01
## kg at 800 m/s: 8 N·s, which in this game is a shove that would not move the
## lightest prop in the library off the spot, and a weapon whose whole purpose
## is to have physical consequences would have none. The tool the Yard would
## actually own is a powder-actuated driver — the real machine that fires a
## steel stud into concrete — and scaling one up to a sidearm gives a projectile
## that is honestly heavy and honestly slow, which is exactly the projectile
## that moves crates. The two models are drawn as that machine (a breech block,
## a short heavy bore, a charge block in the grip) and not as a firearm.
##
## WHAT 135 N·s DOES, all by division:
##
##     74.8 kg crate         1.80 m/s     a real shove
##     760 kg concrete ramp  0.178 m/s    it rocks
##     1,149 kg road slab    0.118 m/s    almost nothing
##     6.65 kg drone         clamped at `impact_max_dv`, and its own delta-v
##                           reading turns that into damage
##     a person              `Civilian.damage_from_momentum(135)` = 25.6, i.e.
##                           four rounds, and each one knocks them down
##
## Four rounds to put somebody down permanently is deliberate: the sidearm is
## the weapon you have, not the weapon that settles things.

func tool_name() -> String:
	return "Slug Pistol"

func viewmodel_path() -> String:
	return "res://assets/viewmodels/viewmodel_slugpistol.glb"

## Printed by tools/blender/viewmodel_firearms.py - keep the two in step.
func muzzle_local() -> Vector3:
	return Vector3(0.0, 0.072, -0.300)

func slug_mass() -> float:
	return 0.90

func muzzle_velocity() -> float:
	return 150.0

func cycle_time() -> float:
	return 0.42

func reach() -> float:
	return 60.0

## 6.0 m/s, the same ceiling `Drone.SHOT_MAX_DELTA_V` uses and for the same
## reason: without it a 3 kg plank takes 45 m/s off one round, which is 0.75 m
## per physics step and through the world.
func impact_max_dv() -> float:
	return 6.0

func flash_scale() -> float:
	return 0.85

func decal_scale() -> float:
	return 0.85

func report_key() -> String:
	return "gun_pistol"

# The pistol is 0.30 m, the smallest thing on the belt, so it sits closer in
# and reads at a slightly larger scale than the two-handed devices.
func vm_pos() -> Vector3:
	return Vector3(0.140, -0.118, -0.205)

func vm_rot_deg() -> Vector3:
	return Vector3(6.0, 9.0, 5.0)

func vm_scale() -> float:
	return 0.52

## The same argument as PuntTool.tp_scale(): a 0.30 m object in a hand three
## metres from the camera is a smudge, and §5 wants the device readable.
func tp_scale() -> float:
	return 1.55

func tp_hold_pos() -> Vector3:
	return Vector3(-0.045, -0.035, 0.030)
