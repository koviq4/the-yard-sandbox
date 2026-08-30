extends FirearmTool
class_name SlugRifle

## THE SLUG RIFLE — the heavy one. The pistol's breech and the pistol's bore on
## a 0.60 m barrel with a two-port brake, fired off the shoulder.
##
## A 2.10 kg steel slug at 152 m/s: **319 N·s** and **24.3 kJ**. It is 2.4x the
## pistol in momentum and it costs 2.7x as long to cycle, so the two are very
## nearly the same weapon per second — which is right. What you buy with the
## rifle is not throughput, it is what ONE round can do:
##
##     74.8 kg crate           4.26 m/s    it goes over
##     760 kg concrete ramp    0.42 m/s    it visibly moves
##     53.6 kg explosive barrel 5.95 m/s   past its own 5.5 m/s trigger, so it
##                             would go off even if the slug did not pierce it
##     a person                `Civilian.damage_from_momentum(319)` = 84.5, i.e.
##                             two rounds
##
## AND IT COSTS YOU SOMETHING TO FIRE, which is the half of the design that
## replaces ammunition. 319 N·s at `FirearmTool.RECOIL_SHARE` puts an 80 kg
## player at **1.0 m/s** backwards and throws his aim **1.98 degrees** up, and
## neither is put back for him. Standing on a narrow beam and firing this is a
## decision.

func tool_name() -> String:
	return "Slug Rifle"

func viewmodel_path() -> String:
	return "res://assets/viewmodels/viewmodel_slugrifle.glb"

## Printed by tools/blender/viewmodel_firearms.py - keep the two in step.
func muzzle_local() -> Vector3:
	return Vector3(0.0, 0.086, -0.860)

func slug_mass() -> float:
	return 2.10

func muzzle_velocity() -> float:
	return 152.0

func cycle_time() -> float:
	return 1.15

func reach() -> float:
	return 120.0

## Higher than the pistol's, because a heavier slug may legitimately throw a
## light prop harder - but still under `GripBeam.MAX_SPEED` (18.0), the speed
## `grip_tunnel` has driven props into dev walls at without a physics step
## exceeding its budget.
func impact_max_dv() -> float:
	return 9.0

func flash_scale() -> float:
	return 1.45

func decal_scale() -> float:
	return 1.30

func report_key() -> String:
	return "gun_rifle"

## 0.86 m of tool. It has to sit further out and smaller than the pistol or the
## brake ends up in the middle of the frame; the numbers keep it inside the
## bottom-right corner the Grip Beam's VM_POS comment reserves.
## READ OFF A REAL FRAME, not chosen. At (0.128, -0.106, -0.150) with 7 degrees
## of yaw the muzzle brake sat at x = 0.58 of the frame width, i.e. leaning into
## the centre column the Grip Beam's VM_POS comment reserves. Pulled right and
## yawed to the Grip Beam's own 10 degrees, which is the pose that keeps a long
## device in the corner.
func vm_pos() -> Vector3:
	return Vector3(0.145, -0.112, -0.150)

func vm_rot_deg() -> Vector3:
	return Vector3(7.0, 10.0, 4.0)

func vm_scale() -> float:
	return 0.34

## 1.0: it is already the longest tool in the game at real scale, and the
## readability argument the pistol and the Punt Rig make does not apply to
## something 0.86 m long.
func tp_scale() -> float:
	return 1.0

func tp_hold_pos() -> Vector3:
	return Vector3(-0.075, -0.040, 0.090)
