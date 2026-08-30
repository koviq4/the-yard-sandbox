extends WeaponTool
class_name FirearmTool

## THE TWO SLUG GUNS — everything they share.
##
## `SlugPistol` and `SlugRifle` are this class with four numbers changed. The
## numbers are the physics, not a difficulty curve: a slug's MASS and its MUZZLE
## VELOCITY, and everything a shot does to the world falls out of those two.
##
## =====================================================================
##  HITSCAN, AND HERE IS THE ARGUMENT
## =====================================================================
## A real projectile is not an option in this game and the reason is in the
## project's own history. `Props.CCD_MIN_LIMB` exists because a body that moves
## more than about 0.3 m in one physics step goes THROUGH the world; a whole
## wave was spent on it. A slug at 150 m/s covers 2.5 m per step. Simulating it
## as a rigid body means continuous collision on a tiny fast object — the exact
## case GodotPhysics is worst at — and the honest outcome is a bullet that
## sometimes misses a wall it visibly went through.
##
## So the FLIGHT is a ray and the PHYSICS IS NOT FAKED. What the ray finds gets
## the slug's real momentum, `mass * muzzle_velocity`, applied as an impulse at
## the point it struck. That is the whole interaction, and it means:
##
##     a 0.90 kg slug at 150 m/s is 135 N·s
##     into a 3 kg plank  ->  clamped (see WeaponTool.deliver)
##     into a 74.8 kg crate  ->  1.80 m/s
##     into a 760 kg ramp   ->  0.178 m/s
##     into a 1,149 kg road slab -> 0.118 m/s
##
## i.e. it shoves a light prop and barely moves a heavy one, by division, with
## no per-prop table anywhere. `tests/scenarios/weapon_fire.gd` measures it.
##
## THERE IS NO SPREAD AND NO BLOOM. The crosshair in this game is exactly
## honest — the framing wave measured the drawn dot against the projection of
## the point the ray hit at nine pitches and got 0.0 px of disagreement — and a
## weapon that lands somewhere other than where that dot is would be the first
## thing in the project to lie about its own aim. A sandbox is a place to
## experiment; an experiment with a random number in it is not one.
##
## =====================================================================
##  THERE IS NO AMMUNITION, AND THAT IS A DECISION RATHER THAN AN OMISSION
## =====================================================================
## Four reasons, in order of weight:
##
##   1. THERE IS NO FAILURE STATE IN THIS GAME and ammunition invents one. The
##      brief is "no goals, no score"; an empty magazine is a goal you have
##      failed, and it needs pickups, a resupply UI and an economy to un-fail —
##      three systems nobody asked for, in a game whose point is the physics.
##   2. NOTHING ELSE ON THIS BELT IS LIMITED. Fourteen tools spawn welds, ropes,
##      thrusters, balloons and charges without end. A weapon with a magazine
##      would be the only object in the game with a consumable resource, and it
##      would need saving, loading and undo semantics that none of the others has.
##   3. THE COST IS MADE PHYSICAL INSTEAD, which is the right currency here: a
##      cycle time you can see on the coil and read in the HUD, and RECOIL that
##      really moves your body and really moves your aim (see `_recoil_player`).
##      A rifle shot costs you 1.15 s and a metre of ground. That is a limit a
##      player can feel, and unlike a magazine it is about the weapon and not
##      about bookkeeping.
##   4. IT IS WHAT THE GENRE DOES. Sandbox weapons in this lineage are
##      unlimited for exactly reason 1.
##
## The coil ring, `tool_hint()` and `ready_fraction()` are therefore the whole
## of a weapon's state, and hard rule 6 is satisfied by showing that one thing
## three ways rather than by drawing an ammo counter for a number that never
## changes.
##
## =====================================================================
##  WHAT A SHOT DOES TO EACH KIND OF THING
## =====================================================================
## `WeaponTool.land()` is the one function, shared with the sledge. Nothing here
## knows what a barrel or a civilian is beyond a duck-typed method name.

## Newtons per second the muzzle blast pushes the shooter with, as a fraction of
## the slug's momentum. NOT 1.0, and the reason is mechanical rather than
## generous: these are gas-operated tools with a buffered breech (the charge
## block in the model), and a buffered action spreads the impulse over the cycle
## and dumps a large part of it into the frame. A quarter is what is left for
## the shooter. At 1.0 a rifle shot would put an 80 kg player at 4.0 m/s
## backwards, i.e. faster than he can run, which is not a weapon, it is a
## thruster you fire by mistake.
const RECOIL_SHARE := 0.25

## Degrees of nose-up the shot throws your AIM, per 100 N·s of momentum. It is
## NOT recovered automatically: you put the sights back yourself, which is the
## other half of the cost that replaces ammunition. 0.62 gives the pistol 0.84
## degrees and the rifle 1.98 - a nudge and a shove.
const RECOIL_PITCH_PER_100 := 0.62


# =====================================================================
#  what a subclass supplies — the whole of it
# =====================================================================
## The slug, in kilogrammes. These are NOT jacketed bullets; they are heavy
## steel slugs out of a powder-actuated driver, which is what makes the
## momentum big enough to move a crate and what the models are drawn as.
func slug_mass() -> float:
	return 0.90

## Metres per second at the muzzle.
func muzzle_velocity() -> float:
	return 150.0

## Seconds the breech takes to cycle. The cost of a shot.
func cycle_time() -> float:
	return 0.42

## Metres the ray reaches. The yard is 240 m across at its widest.
func reach() -> float:
	return 60.0

## The per-body speed ceiling on the impulse, in m/s. See WeaponTool.deliver()
## for why any clamp has to exist at all; the number is the weapon's, because a
## rifle may legitimately throw a light prop harder than a pistol may.
func impact_max_dv() -> float:
	return 6.0

## Size factors for the flash and the mark it leaves.
func flash_scale() -> float:
	return 1.0

func decal_scale() -> float:
	return 1.0

## The muzzle voice in `AudioBank`.
func report_key() -> String:
	return "gun_pistol"


# =====================================================================
#  derived — the two numbers everything else comes from
# =====================================================================
## kg·m/s of the slug, which is also N·s of impulse into whatever it hits and
## the number `Civilian.damage_from_momentum()` reads.
func momentum() -> float:
	return slug_mass() * muzzle_velocity()

## Joules. Used for ONE thing and it is the one place momentum is the wrong
## currency: whether a slug goes THROUGH the shell of an explosive barrel.
## A pierce is about energy density, not about how hard the barrel is pushed —
## which is why a hammer that delivers more momentum than a pistol does not set
## one off, and a slug that barely rocks it does. See `WeaponTool.PIERCE_ENERGY`.
func energy() -> float:
	return 0.5 * slug_mass() * muzzle_velocity() * muzzle_velocity()


var _cycle := 0.0
var _shots := 0
var _last: Dictionary = {}


func ready_fraction() -> float:
	var t := cycle_time()
	return 1.0 if t <= 0.0 else 1.0 - clampf(_cycle / t, 0.0, 1.0)


func tool_hint() -> String:
	if _cycle > 0.0:
		return "cycling  -  %.0f%%" % (ready_fraction() * 100.0)
	var b := aimed_body()
	if b == null:
		return "LMB fires  -  %.2f kg slug at %.0f m/s" % [slug_mass(), muzzle_velocity()]
	return "LMB fires  -  %.0f N*s into %s" % [momentum(), _what(b)]


static func _what(b: PhysicsBody3D) -> String:
	if b is PhysicalBone3D:
		return "a body"
	if b != null and b.has_meta("prop_meta"):
		var pm: Variant = b.get_meta("prop_meta")
		if pm is Dictionary:
			return "%s, %.0f kg" % [(pm as Dictionary).get("display_name", "it"),
					float(b.get("mass"))]
	if b != null and b.has_meta("entity_id"):
		return "%s, %.0f kg" % [ToolEntity.meta(String(b.get_meta("entity_id")))
				.get("display_name", "it"), float(b.get("mass"))]
	return "it"


func settings() -> Array:
	# NOTHING TO ADJUST, and that is the point. Every other tool on the belt
	# exposes a number because the number is the tool's argument with you; a
	# weapon's numbers are properties of the slug it fires, and a player who can
	# dial his own muzzle velocity is playing with a slider, not a gun. The HUD
	# still shows what the slug IS, in the hint line above.
	return []


# =====================================================================
#  firing
# =====================================================================
func primary_fire() -> void:
	if _cycle > 0.0:
		return
	_cycle = cycle_time()
	_shots += 1
	kick(1.0)
	var dir := aim_direction()
	var muzzle := muzzle_position()
	var fx := WeaponFx.get_fx(self)
	if fx != null:
		fx.flash(muzzle, dir, flash_scale())
	Sfx.play(report_key(), muzzle, {"kind": "tool", "db": -4.0, "unit": 10.0,
			"max_dist": 200.0})
	# THE SHOT FIRST, THE RECOIL AFTER IT, AND THE ORDER IS A REAL BUG THIS WAY
	# ROUND. `_recoil_player()` throws the aim up through `Player.set_look()`,
	# which moves the HEAD — and the ray this weapon fires is cast from the head
	# by `ToolManager.aim()`. Recoiling first therefore fired the round from the
	# post-recoil aim, i.e. from somewhere the crosshair had never been.
	# Measured before the fix: the rifle's 1.98 degrees of kick is 0.24 m of
	# miss at seven metres, which is over the top of a 1 m crate — the round
	# went straight past the crate the crosshair was demonstrably on and hit the
	# one three metres behind it, and the 3 kg plank and the 760 kg ramp took no
	# impulse at all in section C. The Yard Sledge, which has no recoil, passed
	# every one of those checks in the same run, which is what identified it.
	_last = land(shot_ray(reach()), dir, momentum(), energy(),
			impact_max_dv(), decal_scale())
	_recoil_player(dir)
	# The cycle, heard a beat after the shot rather than on top of it: it is the
	# breech coming back, not the charge going off.
	get_tree().create_timer(minf(cycle_time() * 0.45, 0.30)).timeout.connect(
			func() -> void:
				if is_instance_valid(self):
					Sfx.play("gun_cycle", muzzle_position(),
							{"kind": "tool", "db": -18.0, "unit": 3.0}))


## NEWTON'S THIRD LAW, AT A QUARTER SCALE, AND IT IS THE PRICE OF THE SHOT.
## Two halves, both real: your BODY goes backwards (a `CharacterBody3D` velocity
## change, so it fights your own walking and is visibly larger on the rifle) and
## your AIM goes up and is not put back for you.
func _recoil_player(dir: Vector3) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var j := momentum() * RECOIL_SHARE
	var dv := j / maxf(PlayerImpact.MASS, 1.0)
	var back := -dir
	# Horizontal only: a shot fired at the sky should not launch you, and one
	# fired at your feet should not pin you to the ground.
	back.y = 0.0
	if back.length() > 0.01:
		_player.velocity += back.normalized() * dv
	if _player.has_method("set_look"):
		var up := deg_to_rad(RECOIL_PITCH_PER_100 * momentum() / 100.0)
		_player.call("set_look", float(_player.get("yaw")),
				float(_player.get("pitch")) + up)


func weapon_tick(delta: float) -> void:
	_cycle = maxf(_cycle - delta, 0.0)


# =====================================================================
#  what the scenarios ask
# =====================================================================
func shots_fired() -> int:
	return _shots

func last_hit() -> Dictionary:
	return _last

func cycle_left() -> float:
	return _cycle
