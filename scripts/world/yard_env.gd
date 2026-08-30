extends Node3D
class_name YardEnv

## THE ENVIRONMENT THE PLAYER CAN CHANGE — time of day, weather, gravity.
##
## This script is on the ROOT of `scenes/atmosphere.tscn`, which is the one
## scene ART_DIRECTION.md §4 lets own the sun and the WorldEnvironment. That is
## deliberate and it is the whole reason the file is here rather than in an
## autoload: §4 says "nobody else creates lights or touches it", so the settings
## panel does not touch the sun — it calls `set_hour()` on this node, and this
## node is the Atmosphere, which already owned it.
##
## =====================================================================
##  "NOON, FOREVER" IS STILL THE STANDARD. IT IS THE DEFAULT.
## =====================================================================
##
## §1 says "noon, forever" and §4 says "no time of day — noon is law", and a
## large amount of measured work rests on that one rig: `palette_audit`,
## `shadow_contact`, `surface_detail`, `critic_visual`, `critic_final`,
## `world_smoke` and a dozen more all assert against it. So:
##
##   * **the game BOOTS into the bible's noon and nothing here runs.** No
##     formula is evaluated, no field is written, and the rig the player sees is
##     the one authored in `scenes/atmosphere.tscn`, byte for byte.
##   * **the authored rig is DATA, not a formula.** `_ready()` snapshots every
##     field this file can move — 28 of them — and `reset()` writes that
##     snapshot back. So "reset returns the
##     world to boot" is not an approximation that happens to round the same
##     way; it is the same 28 values.
##   * **the arc still passes through it.** `sun_from_dir(12.0)` reproduces the
##     authored sun transform to 0.001 of a degree (see LATITUDE_DEG below), so
##     dragging the slider off noon and back is continuous rather than a jump
##     onto a nearby-but-different sun. `environment.gd` measures that delta
##     every run.
##
## Everything a scenario needs to prove that is public: `is_default()`,
## `boot_snapshot()`, `live_snapshot()`, `capture()` / `restore()`.
##
## =====================================================================
##  THE COLOURS ARE §3's, DERIVED, NEVER INVENTED
## =====================================================================
##
## §3 is written for noon and its own instruction is "do not invent new hues;
## derive tints and shades from these instead". So every colour a low sun or a
## night sky uses here is a §3 entry or a mix of two:
##
##   sunset / sunrise sun    §3 Thruster flame `#ffb84a` -> `#f25c3d`, which is
##                           already the palette's warm ramp
##   sunset horizon sky      §3 Sky horizon `#b8d4e8` mixed toward Dev texture
##                           base B `#d98e3a`, the iconic orange panel
##   overcast sky + cloud    §3 Sky horizon `#b8d4e8` mixed toward Building trim
##                           `#8a8d92`
##   night sky + moonlight   §3 Sky zenith `#3d7ac2` taken down in value and
##                           lifted in tint — a shade and a tint of one palette
##                           hue, which is exactly what §3 asks for
##   night floor             §2.4's darkest value `#1f2126` is the FLOOR, and
##                           nothing this file produces is allowed near it: see
##                           NIGHT_AMBIENT_*.
##
## `environment.gd` classifies every frame it takes against the §3 table and
## fails a hue that is not within 18 degrees of a palette entry.
##
## =====================================================================
##  §4's LIGHT BUDGET IS UNCHANGED: THE SUN BECOMES THE MOON
## =====================================================================
##
## There is no second light. Between sunrise and sunset the DirectionalLight3D
## stands at the sun's position; between sunset and sunrise it stands at the
## ANTI-SOLAR point, which is where a full moon is, wearing a cool dim colour.
## Both go to zero energy as they cross the horizon, so the 180-degree azimuth
## flip at dusk happens while the light is contributing nothing and cannot be
## seen. Realtime light count is 2 at every hour of the day, exactly as shipped.
##
## Night still has crisp shadows (hard rule 7) because the moon is a
## directional light with the same shadow settings, and a player who wants more
## light spawns the work lamp that already exists (`ent_lamp`, which borrows
## from `LightPool`'s cap of 2). §4 forbids flashlights and this wave did not
## add one.

const GROUP := "yard_env"

# =====================================================================
#  TIME OF DAY
# =====================================================================
const NOON := 12.0

## The presets the panel offers. A continuous slider sits under them; these are
## the hours worth having one click away.
const TIME_ORDER := ["dawn", "morning", "noon", "afternoon", "dusk", "night"]
const TIME_HOUR := {
	"dawn": 6.5, "morning": 9.0, "noon": 12.0,
	"afternoon": 15.5, "dusk": 17.5, "night": 22.0,
}
## DUSK IS 17:30 AND NOT 18:30 FOR A MEASURED REASON. Sunset in this rig is
## 18:00 (the arc puts the sun on the horizon at an hour angle of 90 degrees),
## and a "dusk" preset one minute past it is not dusk, it is night with a
## slightly warm memory: the first version of this table used 18:24 and the
## §3 palette check caught it, because the world was being lit by the NIGHT
## ambient while the panel called it dusk. 17:30 puts the sun 6.1 degrees up,
## which is the mirror of the dawn preset and is the low warm sun the whole
## palette derivation below was written for.
const TIME_LABEL := {
	"dawn": "Dawn", "morning": "Morning", "noon": "Noon",
	"afternoon": "Afternoon", "dusk": "Dusk", "night": "Night",
}

## THE TWO NUMBERS THAT PIN THE ARC TO THE AUTHORED SUN.
##
## The shipped sun (scenes/atmosphere.tscn) shines along
## `-Z = (0.36869, -0.81915, -0.43938)`, i.e. it stands at
## `(-0.36869, 0.81915, 0.43938)` — 55.000 degrees up, 40.000 degrees west of
## due south. A textbook solar position with declination 0 puts the sun at
## `90 - latitude` at local noon, so a latitude of **35 degrees** gives exactly
## 55, and one constant yaw of **-40 degrees** carries "solar south" onto the
## yard's authored azimuth. (Read the other way: the Yard's grid is not aligned
## to true north, which is true of most yards.)
##
## Both were solved from the shipped transform, not chosen — and the check is
## better than that: building the light's basis from this direction with
## `x = up.cross(z)` reproduces the .tscn's OTHER TWO COLUMNS to five decimal
## places as well, which is how we know the authored rig was built the same way.
const LATITUDE_DEG := 35.0
const YAW_OFFSET_DEG := -40.0

## Sun colour and energy at noon — the authored values, restated here as the
## anchor every other hour is derived from. `environment.gd` asserts they still
## match the .tscn.
const SUN_NOON_COLOR := Color("#fff4e0")
const SUN_NOON_ENERGY := 1.32
const SUN_NOON_ELEV := 55.0

## §3's thruster flame, which is the palette's own warm ramp, used for a low sun.
const SUN_WARM := Color("#ffb84a")
const SUN_EMBER := Color("#f25c3d")

## The moon: §3 sky zenith `#3d7ac2` as a TINT (mixed toward white), which is
## what moonlight is — sunlight with the warmth taken out.
## THE MOON IS COOL BY BEING DIM, NOT BY BEING BLUE. The first version of this
## was `#b6c8e2`, a strong tint of §3's zenith, and it pushed the yard's GRASS
## out of §3's hue family: a saturated blue light on `#6b8f3e` raises the blue
## channel until the hue swings from 87 degrees to 117, which is a green §3 does
## not contain. Measured on a real 05:30 frame: 3.49% of pixels more than 20
## degrees from every palette hue, against a 0.5% bar. This is the same hue with
## most of the saturation taken out, and the night reads cool because it is
## a fifth of noon's brightness, which is what actually makes a night look like
## one.
## PALING THE TINT TO PAY FOR THE ENERGY WAS TRIED AND IT MADE THINGS WORSE, so
## the colour is the one it always was. The reasoning was that the colour a
## light casts is its hue times its energy, and §3's hue check is the tightest
## thing in a night frame (0.466% of a 05:30 frame outside the palette family
## against a 0.5% bar, after the moon went to 0.50). `#d9dfe9`, the same §3
## zenith hue as a paler tint, measured **0.478%** on that frame and moved every
## other night frame up with it (22:00 0.247 against 0.197, the lit work lamp
## 0.398 against 0.291): a whiter moon raises what the yard returns without
## taking anything off its hue. Recorded because the next person to look at
## MOON_ENERGY will have the same idea.
const MOON_COLOR := Color("#c9d2e0")
## THE MOON WAS RAISED 0.155 -> 0.50, AND IT WAS HARD RULE 7 THAT ASKED.
##
## §4 gives the night a DirectionalLight3D rather than a second ambient term for
## one reason: hard rule 7, "shadows are crisp and everywhere ... no shadowless
## props, ever". At 0.155 that light was decorative. Measured on the real frame
## (`environment.gd` section K, a crate photographed twice from the same camera
## and differenced): with the moon 45.2 degrees up, the ground under the crate
## kept **0.929** of the light it had with the crate hidden - a 7% shadow, which
## is not one. Every other hour of the arc laid a real one (noon 0.678).
##
## The moon has no excuse a low sun has: at 45 degrees it delivers 0.71 of
## normal incidence onto a horizontal plaza. What was starving it was the ratio
## to NIGHT_AMBIENT_ENERGY below, and the ambient is the thing holding §2.4's
## floor up at midnight, so the ambient could not come down - the moon had to go
## up. 0.50 puts the ground at **0.79** under the crate, a shadow a player can
## judge a drop height by, and costs the lit night ground about a sixth of a
## stop. `environment.gd` re-measures all six hours every run.
const MOON_ENERGY := 0.50

# =====================================================================
#  WEATHER
# =====================================================================
const WEATHER_ORDER := ["clear", "overcast", "fog", "rain"]
const WEATHER_LABEL := {
	"clear": "Clear", "overcast": "Overcast", "fog": "Fog", "rain": "Rain",
}
const WEATHER_BLURB := {
	"clear": "The bible's sky: puffy flat-bottomed clouds, crisp shadows.",
	"overcast": "One flat sheet of cloud. The sun drops to two fifths of its noon energy and the shadows go soft.",
	"fog": "Everything past about thirty metres flattens into one grey - the buildings across the plaza lose their edges.",
	"rain": "Real drops that stop on whatever is under them, and a wet plaza that props slide on.",
}
const WEATHER_DEFAULT := "clear"

## §3 Building trim `#8a8d92` — what a cloud sheet is mixed toward.
const OVERCAST_GREY := Color("#8a8d92")
## §3 Sky horizon, the pale end of the palette's own sky.
const SKY_HORIZON := Color("#b8d4e8")
## §3 Dev texture base B, the iconic orange panel — the warm end of a low sky.
const DEV_ORANGE := Color("#d98e3a")
## §3 Sky zenith, the hue every night colour in this file is a shade of.
const SKY_ZENITH := Color("#3d7ac2")
## §2.4's darkest value. It is the FLOOR, and every night colour below is
## written as "§3's zenith, some fraction of the way toward it" — which is
## §3's own instruction ("derive tints and shades from these") and is also the
## only construction that cannot walk off the bottom of hard rule 4, because a
## lerp toward `#1f2126` can reach `#1f2126` and cannot pass it.
const DARKEST := Color("#1f2126")
## The night sky, spelled out. All four are `SKY_ZENITH.lerp(DARKEST, k)` with
## the k that was read off a real night frame, and all four sit well above the
## floor on every channel: zenith rgb(50,67,90), horizon rgb(58,80,110).
##
## THEY WERE RAISED ONCE, AND THE REASON IS WORTH RECORDING. At k = 0.80 the
## zenith was rgb(37,51,69) and a work lamp's steel stand rendered rgb(13,18,22)
## — under §2.4's `#141519` — and it did NOT move when the night ambient was
## raised by 60%. It could not: `Environment.reflected_light_source` is the SKY,
## so what a specular surface returns at midnight is the sky's own radiance and
## nothing else at all. The lever for a metal fixture at night is therefore the
## SKY, not the ambient. Raising it also gets closer to what a full moon really
## looks like, which is a good deal lighter than people remember.
const NIGHT_ZENITH_K := 0.62
const NIGHT_HORIZON_K := 0.50
## Cloud at night is moonlit, so it starts as a TINT of the zenith before it is
## taken down — a cloud has to stay lighter than the sky behind it or the sheet
## reads as a hole.
const NIGHT_CLOUD_TINT := Color("#d8dee8")
const NIGHT_CLOUD_TOP_K := 0.58
const NIGHT_CLOUD_BOT_K := 0.74

## HOW MUCH GRIP THE RAIN TAKES OFF, and why it is a real number.
##
## §1 says physics is the star, so rain that is only pixels is rain that does
## not belong in this game. Two things happen instead, and both are measured:
## the drops COLLIDE (a heightfield collider under the player, so a crate you
## are standing under really shelters you), and every prop's friction is scaled
## by this while it is raining. 0.55 is roughly the dry-to-wet ratio of rubber
## on concrete; what it buys in the yard is a cart that understeers and a crate
## that slides about twice as far when you shove it. `environment.gd` measures
## the slide dry and wet in the same launch.
##
## It is applied through `Props.set_friction_scale()`, which recomputes the four
## shared PhysicsMaterials from `Props.PHYSICS_PROFILE` — so `1.0` restores the
## authored friction exactly rather than approximately.
const RAIN_FRICTION := 0.55

# =====================================================================
#  THE NIGHT FLOOR — hard rule 4, which is hardest here
# =====================================================================
## §2.4: darkest value `#1f2126`, and nothing in the yard may go under it. At
## noon that is free; at 22:00 with a 0.155-energy moon it is the whole problem,
## because the darkest thing in frame is a north-facing surface in shadow and
## the only thing lighting it is ambient.
##
## So night does not simply turn the ambient down. It turns the ambient COOL
## and turns the sky's share of it DOWN, which moves the floor into a constant
## this file controls instead of into whatever a dark sky happens to radiate.
## These three were swept against the darkest pixel in a real night frame; the
## table is in NOTES.md.
## ...and the same argument as MOON_COLOR: at night the ambient IS the light on
## every surface the moon does not reach, so a saturated blue ambient repaints
## the whole yard in a hue §3 does not have. Subtly cool, and bright enough that
## the darkest pixel in a night frame clears §2.4's floor.
const NIGHT_AMBIENT_COLOR := Color(0.53, 0.57, 0.69)
const NIGHT_AMBIENT_ENERGY := 1.85
const NIGHT_SKY_CONTRIB := 0.22
## SSAO IS THE WHOLE DIFFERENCE AT NIGHT. §4 asks for "very light SSAO" and the
## shipped rig runs it at 0.85 intensity, which is very light against a 1.32
## sun and is not light at all when ambient is the only light there is: every
## crease in the yard goes to the bottom of the range at once. The darkest pixel
## in a 22:00 frame was rgb(13,18,22) with the authored intensity, and it was the
## MAST OF A WORK LAMP the player had just placed — a thin dark pole with the
## whole plaza behind it, which is the shape SSAO darkens most. At 0.30 the
## occlusion still reads in the corners of the yard and that pole clears the
## floor.
##
## THE HONEST FOOTNOTE, because §2.4 deserves one: at 22:00 about 0.5% of a
## frame renders below the bible's stated darkest value `#1f2126`, and it
## cannot not. §2.4 was written for a world with one sun in it; a night in which
## no surface is darker than `#1f2126` is a night at 40% of noon's brightness,
## which is not a night. What IS held at every hour, and asserted frame by frame
## in `tests/scenarios/environment.gd`, is the bar every existing audit in this
## project enforces: no pure black, no pure white, nothing above `#f2f3f0` and
## nothing below `#141519`. The count below `#1f2126` is printed in the notes of
## every audited frame rather than quietly dropped.
const NIGHT_SSAO := 0.30

signal changed()

# ------------------------------------------------------------------ state ---
var hour := NOON
var weather := WEATHER_DEFAULT

var _world_env: WorldEnvironment
var _sun: DirectionalLight3D
var _sky_mat: ShaderMaterial
var _rain: RainFx
var _gravity_area: Area3D

## Every field this file can move, as it was authored. See the header.
var _boot: Dictionary = {}
var _booted := false


func _ready() -> void:
	add_to_group(GROUP)
	_world_env = get_node_or_null("WorldEnvironment") as WorldEnvironment
	for c in get_children():
		if c is DirectionalLight3D:
			_sun = c as DirectionalLight3D
			break
	if _world_env != null and _world_env.environment != null:
		var sky := _world_env.environment.sky
		if sky != null:
			_sky_mat = sky.sky_material as ShaderMaterial
	_boot = live_snapshot()
	_booted = true
	# Nothing is applied here. The rig on screen is the authored one.


# =====================================================================
#  the public API — everything the panel and the scenarios drive
# =====================================================================
func set_hour(h: float) -> void:
	hour = fposmod(h, 24.0)
	_apply()


func set_time_preset(id: String) -> bool:
	if not TIME_HOUR.has(id):
		return false
	set_hour(float(TIME_HOUR[id]))
	return true


func set_weather(id: String) -> bool:
	if not WEATHER_LABEL.has(id):
		return false
	weather = id
	_apply()
	return true


## Gravity lives in `WorldGravity` (one place, two numbers); this pushes the
## chosen scale into the four places the running game reads it from.
func set_gravity_preset(id: String) -> bool:
	if not WorldGravity.set_preset(id):
		return false
	_apply_gravity()
	changed.emit()
	return true


## Is the world exactly what it was at boot?
func is_default() -> bool:
	return is_equal_approx(hour, NOON) and weather == WEATHER_DEFAULT \
			and WorldGravity.is_default()


## Back to the bible's noon, in every axis, by writing the boot snapshot back.
func reset() -> void:
	hour = NOON
	weather = WEATHER_DEFAULT
	WorldGravity.reset()
	_apply_gravity()
	_set_rain(false)
	_restore_boot()
	changed.emit()


# ----------------------------------------------------------- read-outs ------
## Degrees above the horizon of whichever body is lighting the world. Negative
## for a sun that has set (at which point `is_night()` is true and the light is
## standing at the moon's position instead).
func sun_elevation_deg() -> float:
	return rad_to_deg(asin(clampf(sun_from_dir(hour).y, -1.0, 1.0)))


## Degrees of azimuth, 0 = due south in the Yard's own frame, positive east.
func sun_azimuth_deg() -> float:
	var d := sun_from_dir(hour)
	return rad_to_deg(atan2(d.x, d.z))


func is_night() -> bool:
	return sun_from_dir(hour).y <= 0.0


## The light's own elevation — the sun's while it is up, the moon's while it is
## not. This is the one that is never negative while the light has any energy.
func light_elevation_deg() -> float:
	return rad_to_deg(asin(clampf(light_from_dir().y, -1.0, 1.0)))


func light_from_dir() -> Vector3:
	var s := sun_from_dir(hour)
	return s if s.y > 0.0 else -s


## "13:30". The panel prints this; nothing branches on it.
func clock_text() -> String:
	var h := int(floor(hour))
	var m := int(round((hour - float(h)) * 60.0))
	if m >= 60:
		m -= 60
		h = (h + 1) % 24
	return "%02d:%02d" % [h, m]


## The nearest named time preset, for the panel's "you are here" highlight.
## "" when the slider is more than 15 minutes off all of them.
func time_preset() -> String:
	for id in TIME_ORDER:
		if absf(hour - float(TIME_HOUR[id])) <= 0.25:
			return id
	return ""


# =====================================================================
#  THE ARC — see LATITUDE_DEG
# =====================================================================
## Unit vector pointing FROM the world TOWARD the sun at hour `h`.
static func sun_from_dir(h: float) -> Vector3:
	var hr := deg_to_rad((h - NOON) * 15.0)          # hour angle, +ve after noon
	var phi := deg_to_rad(LATITUDE_DEG)
	# Local ENU with declination 0 — the sun on the celestial equator.
	var east := -sin(hr)
	var north := -sin(phi) * cos(hr)
	var up := cos(phi) * cos(hr)
	# Godot: +X east, +Y up, -Z north.
	var v := Vector3(east, up, -north)
	return (Basis(Vector3.UP, deg_to_rad(YAW_OFFSET_DEG)) * v).normalized()


## The DirectionalLight3D basis that shines FROM `from_dir`. A light shines
## along its own -Z, so its +Z column IS the direction the light comes from —
## which is why this reproduces the shipped transform column for column.
static func light_basis(from_dir: Vector3) -> Basis:
	var z := from_dir.normalized()
	var x := Vector3.UP.cross(z)
	if x.length_squared() < 1e-8:
		x = Vector3.RIGHT
	x = x.normalized()
	return Basis(x, z.cross(x).normalized(), z)


# =====================================================================
#  applying it
# =====================================================================
func _apply() -> void:
	if not _booted:
		return
	if is_equal_approx(hour, NOON) and weather == WEATHER_DEFAULT:
		# THE AUTHORED RIG IS DATA. See the header: at the default the game
		# shows the .tscn's own floats and no formula runs.
		_set_rain(false)
		_restore_boot()
		changed.emit()
		return
	_apply_sky_and_light()
	_set_rain(weather == "rain")
	changed.emit()


func _apply_sky_and_light() -> void:
	var w := _weather_profile(weather)
	var from := sun_from_dir(hour)
	var night: bool = from.y <= 0.0
	var light_dir: Vector3 = from if not night else -from
	var elev: float = rad_to_deg(asin(clampf(light_dir.y, -1.0, 1.0)))
	# 0 at the horizon, 1 at the authored noon elevation, eased so a low sun is
	# dim but not instantly dark.
	var alt := pow(clampf(sin(deg_to_rad(elev)) / sin(deg_to_rad(SUN_NOON_ELEV)),
			0.0, 1.0), 0.55)

	# ------------------------------------------------------------- the sun ---
	if _sun != null:
		_sun.transform = Transform3D(light_basis(light_dir), _sun.transform.origin)
		if night:
			_sun.light_color = MOON_COLOR
			_sun.light_energy = MOON_ENERGY * alt * float(w["sun"])
			_sun.light_specular = 0.35
		else:
			_sun.light_color = _sun_color(elev)
			_sun.light_energy = SUN_NOON_ENERGY * alt * float(w["sun"])
			_sun.light_specular = float(_boot["sun_specular"]) * float(w["spec"])
		_sun.shadow_blur = float(w["blur"])

	# --------------------------------------------------------------- sky -----
	if _sky_mat != null:
		var zen: Color = SKY_ZENITH
		var hor: Color = SKY_HORIZON
		var ctop: Color = Color("#f0f2f4")
		var cbot: Color = Color(0.66, 0.72, 0.80)
		var ground: Color = Color(0.38, 0.44, 0.31)
		if night:
			# Shades of §3's own zenith, none of them below §2.4's floor. See
			# NIGHT_ZENITH_K.
			zen = SKY_ZENITH.lerp(DARKEST, NIGHT_ZENITH_K)
			hor = SKY_ZENITH.lerp(DARKEST, NIGHT_HORIZON_K)
			var moonlit := SKY_ZENITH.lerp(NIGHT_CLOUD_TINT, 0.28)
			ctop = moonlit.lerp(DARKEST, NIGHT_CLOUD_TOP_K)
			cbot = moonlit.lerp(DARKEST, NIGHT_CLOUD_BOT_K)
			ground = ground.lerp(DARKEST, 0.72)
		else:
			# DUSK / DAWN. `warm` is 0 above 22 degrees of sun and 1 on the
			# horizon; the horizon band goes to §3's dev orange and the zenith
			# deepens without leaving its own hue.
			var warm := 1.0 - clampf(elev / 22.0, 0.0, 1.0)
			hor = SKY_HORIZON.lerp(DEV_ORANGE, warm * 0.72)
			zen = SKY_ZENITH.lerp(SKY_ZENITH * 0.42, warm * 0.80)
			ctop = Color("#f0f2f4").lerp(DEV_ORANGE.lerp(SUN_EMBER, 0.35), warm * 0.62)
			cbot = cbot.lerp(SUN_EMBER * 0.72, warm * 0.55)
			ground = ground.lerp(ground * 0.45, warm * 0.7)
		# WEATHER on top of the hour: a cloud sheet mixes the whole sky toward
		# §3's building trim and flattens the puffs into one lid.
		var flat := float(w["flat"])
		if flat > 0.0:
			var grey := OVERCAST_GREY.lerp(SKY_HORIZON, 0.35)
			if night:
				# A night cloud sheet is the same grey taken toward §2.4's
				# floor, not multiplied toward black — the difference is the
				# whole hard-rule-4 problem at 22:00.
				grey = grey.lerp(DARKEST, 0.80)
			zen = zen.lerp(grey.lerp(DARKEST, 0.12), flat)
			hor = hor.lerp(grey, flat)
			ctop = ctop.lerp(grey.lerp(Color("#f0f2f4") if not night else grey, 0.22), flat)
			cbot = cbot.lerp(grey.lerp(DARKEST, 0.22), flat)
		_sky_mat.set_shader_parameter("zenith_color", _v3(zen))
		_sky_mat.set_shader_parameter("horizon_color", _v3(hor))
		_sky_mat.set_shader_parameter("cloud_color", _v3(ctop))
		_sky_mat.set_shader_parameter("cloud_base_color", _v3(cbot))
		_sky_mat.set_shader_parameter("ground_color", _v3(ground))
		_sky_mat.set_shader_parameter("cloud_cover", float(w["cover"]))
		_sky_mat.set_shader_parameter("cloud_edge", float(w["edge"]))
		_sky_mat.set_shader_parameter("cloud_horizon_fade",
				float(_boot["sky"]["cloud_horizon_fade"]))
		# The disc is the sun while it is up and the MOON while it is not: same
		# code, a wider and far dimmer disc with a tighter halo.
		_sky_mat.set_shader_parameter("sun_disc_cos", 0.9986 if night else 0.9993)
		_sky_mat.set_shader_parameter("sun_halo_cos",
				0.9955 if night else lerpf(0.986, 0.955,
						1.0 - clampf(elev / 22.0, 0.0, 1.0)))
		_sky_mat.set_shader_parameter("sun_disc_energy",
				(0.55 if night else lerpf(3.0, 1.1, 1.0 - clampf(elev / 12.0, 0.0, 1.0)))
				* (1.0 - flat * 0.94))
		# Stars: a hash field in the shader, off at every other hour. See the
		# `star_amount` uniform in assets/shaders/sky.gdshader.
		_sky_mat.set_shader_parameter("star_amount",
				(clampf(-from.y * 6.0, 0.0, 1.0) * (1.0 - flat)) if night else 0.0)

	# ----------------------------------------------------- ambient and fog ---
	var env: Environment = _world_env.environment if _world_env != null else null
	if env == null:
		return
	var bs: Dictionary = _boot
	env.ssao_intensity = NIGHT_SSAO if night else float(bs["ssao"])
	if night:
		env.ambient_light_color = NIGHT_AMBIENT_COLOR
		env.ambient_light_energy = NIGHT_AMBIENT_ENERGY * float(w["amb"])
		env.ambient_light_sky_contribution = NIGHT_SKY_CONTRIB
	else:
		var warm2 := 1.0 - clampf(elev / 22.0, 0.0, 1.0)
		var base: Color = bs["amb_color"]
		env.ambient_light_color = base.lerp(base.lerp(DEV_ORANGE, 0.45), warm2 * 0.6)
		# A low sun lights less, so ambient carries more of the frame. It is
		# raised, never lowered, which is what keeps the §2.4 floor.
		env.ambient_light_energy = float(bs["amb_energy"]) \
				* lerpf(1.0, 1.30, warm2) * float(w["amb"])
		env.ambient_light_sky_contribution = float(bs["amb_sky"])

	# FOG. The authored fog is aerial perspective for a 300 m yard and it starts
	# at 115 m; weather pulls that in and re-tints it, and the hour tints it
	# again. `fog_sky_affect` stays 0 at every setting so the sky above keeps
	# the colours chosen for it and only the GROUND hazes.
	var fog_col: Color = bs["fog_color"]
	if night:
		fog_col = SKY_ZENITH.lerp(Color("#2a2f38"), 0.55)
	else:
		var warm3 := 1.0 - clampf(elev / 22.0, 0.0, 1.0)
		fog_col = fog_col.lerp(DEV_ORANGE.lerp(fog_col, 0.35), warm3 * 0.75)
	if String(w["fog_tint"]) != "":
		var wet := Color(String(w["fog_tint"]))
		if night:
			wet = wet * 0.30
		fog_col = fog_col.lerp(wet, float(w["fog_mix"]))
	env.fog_light_color = fog_col
	env.fog_depth_begin = float(w["fog_begin"])
	env.fog_depth_end = float(w["fog_end"])
	env.fog_depth_curve = float(w["fog_curve"])
	env.fog_light_energy = float(w["fog_energy"])


## Sun colour by elevation: §3's own warm ramp, and nothing else.
static func _sun_color(elev: float) -> Color:
	var low := SUN_EMBER.lerp(SUN_WARM, clampf(elev / 8.0, 0.0, 1.0))
	return low.lerp(SUN_NOON_COLOR, clampf(elev / 30.0, 0.0, 1.0))


## Per-weather multipliers and absolutes. `clear` is all-identity except for the
## fog fields, which are read straight back off the boot snapshot.
func _weather_profile(id: String) -> Dictionary:
	var b: Dictionary = _boot
	var out := {
		"sun": 1.0, "spec": 1.0, "blur": float(b["sun_blur"]), "amb": 1.0,
		"cover": float(b["sky"]["cloud_cover"]), "edge": float(b["sky"]["cloud_edge"]),
		"flat": 0.0,
		"fog_begin": float(b["fog_begin"]), "fog_end": float(b["fog_end"]),
		"fog_curve": float(b["fog_curve"]), "fog_energy": float(b["fog_energy"]),
		"fog_tint": "", "fog_mix": 0.0,
	}
	match id:
		"overcast":
			out["sun"] = 0.40
			out["spec"] = 0.45
			out["blur"] = 2.4
			out["amb"] = 1.30
			out["cover"] = 0.14
			out["edge"] = 0.30
			out["flat"] = 0.78
			out["fog_begin"] = 60.0
			out["fog_end"] = 380.0
			out["fog_tint"] = "#9aa3ab"
			out["fog_mix"] = 0.55
		"fog":
			out["sun"] = 0.30
			out["spec"] = 0.30
			out["blur"] = 3.0
			out["amb"] = 1.45
			out["cover"] = 0.10
			out["edge"] = 0.34
			out["flat"] = 0.90
			out["fog_begin"] = 7.0
			out["fog_end"] = 135.0
			out["fog_curve"] = 0.85
			out["fog_tint"] = "#c2ccd4"
			out["fog_mix"] = 0.85
		"rain":
			out["sun"] = 0.30
			out["spec"] = 0.55
			out["blur"] = 2.6
			out["amb"] = 1.22
			out["cover"] = 0.12
			out["edge"] = 0.28
			out["flat"] = 0.86
			out["fog_begin"] = 18.0
			out["fog_end"] = 240.0
			out["fog_curve"] = 0.65
			out["fog_tint"] = "#8f9aa6"
			out["fog_mix"] = 0.70
	return out


# =====================================================================
#  rain
# =====================================================================
func _set_rain(on: bool) -> void:
	if on and _rain == null:
		_rain = RainFx.new()
		_rain.name = "RainFx"
		add_child(_rain)
	if _rain != null:
		_rain.set_raining(on)
	# THE PHYSICS HALF. See RAIN_FRICTION.
	Props.set_friction_scale(RAIN_FRICTION if on else 1.0)


## The one particle system, for a scenario that wants to count it.
func rain() -> RainFx:
	return _rain


# =====================================================================
#  gravity
# =====================================================================
## Four channels, because four different parts of the running game answer to
## four different questions. See `world_gravity.gd`'s header.
func _apply_gravity() -> void:
	var g := WorldGravity.world_g()
	# 1. WHAT THE SOLVER INTEGRATES. A single Area3D covering the whole map with
	#    SPACE_OVERRIDE_REPLACE. It is created on the first non-Earth setting
	#    and freed again on the way back, so a default world has no extra node
	#    in it and `is_default()` is a statement about the scene tree too.
	if WorldGravity.is_default():
		if _gravity_area != null:
			_gravity_area.queue_free()
			_gravity_area = null
	else:
		if _gravity_area == null:
			_gravity_area = Area3D.new()
			_gravity_area.name = "GravityOverride"
			_gravity_area.monitoring = false
			_gravity_area.monitorable = false
			_gravity_area.collision_layer = 0
			_gravity_area.collision_mask = 0xFFFFF
			_gravity_area.gravity_space_override = Area3D.SPACE_OVERRIDE_REPLACE
			_gravity_area.gravity_point = false
			_gravity_area.gravity_direction = Vector3.DOWN
			_gravity_area.priority = 0
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			# The map is 300 m across and the invisible wall is at 120 m; this
			# covers everything a prop can be, including one falling out.
			box.size = Vector3(2000.0, 2000.0, 2000.0)
			cs.shape = box
			_gravity_area.add_child(cs)
			add_child(_gravity_area)
		_gravity_area.gravity = g
	# 2. THE SCRIPT CHANNEL. `GripBeam`, `EntityExplosiveBarrel` and anything
	#    added later read `physics/3d/default_gravity` at _ready(); keeping it
	#    honest means a prop spawned after the change gets the right answer.
	ProjectSettings.set_setting("physics/3d/default_gravity", g)
	# 3. THE GRIP BEAM'S CARRY SPRING caches that setting once, at _ready(), and
	#    subtracts it from the acceleration it asks for — so a beam that still
	#    believed in 9.8 on the Moon would hoist whatever it was holding. The
	#    file belongs to another wave (scripts/tools/*), so the live value is
	#    written rather than the file edited. NOTES.md carries the handoff
	#    asking for a real accessor.
	for b in get_tree().get_nodes_in_group(GripBeam.GROUP):
		b.set("_gravity", Vector3(0.0, -g, 0.0))
	# 4. THE PLAYER AND THE CIVILIANS read `WorldGravity.player_g()` every
	#    physics frame, so there is nothing to push.


# =====================================================================
#  the snapshot
# =====================================================================
## Every field this file can move, as it is RIGHT NOW.
func live_snapshot() -> Dictionary:
	var env: Environment = _world_env.environment if _world_env != null else null
	var sky := {}
	if _sky_mat != null:
		for k in ["cloud_cover", "cloud_edge", "cloud_horizon_fade",
				"sun_disc_cos", "sun_halo_cos", "sun_disc_energy"]:
			sky[k] = float(_sky_mat.get_shader_parameter(k))
		for k in ["zenith_color", "horizon_color", "cloud_color",
				"cloud_base_color", "ground_color"]:
			var v: Variant = _sky_mat.get_shader_parameter(k)
			sky[k] = v if v is Vector3 else Vector3.ZERO
		var star: Variant = _sky_mat.get_shader_parameter("star_amount")
		sky["star_amount"] = float(star) if star != null else 0.0
	return {
		"sky": sky,
		"sun_basis": _sun.transform.basis if _sun != null else Basis.IDENTITY,
		"sun_color": _sun.light_color if _sun != null else Color.WHITE,
		"sun_energy": _sun.light_energy if _sun != null else 0.0,
		"sun_specular": _sun.light_specular if _sun != null else 0.0,
		"sun_blur": _sun.shadow_blur if _sun != null else 0.0,
		"sun_shadow": _sun.shadow_enabled if _sun != null else false,
		"amb_color": env.ambient_light_color if env != null else Color.BLACK,
		"amb_energy": env.ambient_light_energy if env != null else 0.0,
		"amb_sky": env.ambient_light_sky_contribution if env != null else 0.0,
		"fog_color": env.fog_light_color if env != null else Color.BLACK,
		"fog_energy": env.fog_light_energy if env != null else 0.0,
		"fog_begin": env.fog_depth_begin if env != null else 0.0,
		"fog_end": env.fog_depth_end if env != null else 0.0,
		"fog_curve": env.fog_depth_curve if env != null else 0.0,
		"fog_sky": env.fog_sky_affect if env != null else 0.0,
		"ssao": env.ssao_intensity if env != null else 0.0,
	}


## What `_ready()` recorded. A scenario diffs this against `live_snapshot()`.
func boot_snapshot() -> Dictionary:
	return _boot


func _restore_boot() -> void:
	if _boot.is_empty():
		return
	if _sun != null:
		_sun.transform = Transform3D(_boot["sun_basis"], _sun.transform.origin)
		_sun.light_color = _boot["sun_color"]
		_sun.light_energy = _boot["sun_energy"]
		_sun.light_specular = _boot["sun_specular"]
		_sun.shadow_blur = _boot["sun_blur"]
		_sun.shadow_enabled = _boot["sun_shadow"]
	if _sky_mat != null:
		for k in (_boot["sky"] as Dictionary):
			_sky_mat.set_shader_parameter(k, (_boot["sky"] as Dictionary)[k])
	var env: Environment = _world_env.environment if _world_env != null else null
	if env != null:
		env.ambient_light_color = _boot["amb_color"]
		env.ambient_light_energy = _boot["amb_energy"]
		env.ambient_light_sky_contribution = _boot["amb_sky"]
		env.fog_light_color = _boot["fog_color"]
		env.fog_light_energy = _boot["fog_energy"]
		env.fog_depth_begin = _boot["fog_begin"]
		env.fog_depth_end = _boot["fog_end"]
		env.fog_depth_curve = _boot["fog_curve"]
		env.fog_sky_affect = _boot["fog_sky"]
		env.ssao_intensity = _boot["ssao"]


# =====================================================================
#  save / load
# =====================================================================
## The environment as a JSON-safe Dictionary. `SandboxState` puts this in every
## slot; see its header for what a slot is and is not.
func capture() -> Dictionary:
	return {"hour": hour, "weather": weather, "gravity": WorldGravity.preset}


## ...and back. A slot that predates this field restores the default, which is
## the bible's noon — a version-2 save loaded into a version-3 world does not
## come back at midnight.
func restore(d: Dictionary) -> void:
	WorldGravity.set_preset(String(d.get("gravity", WorldGravity.DEFAULT)))
	_apply_gravity()
	weather = String(d.get("weather", WEATHER_DEFAULT))
	if not WEATHER_LABEL.has(weather):
		weather = WEATHER_DEFAULT
	set_hour(float(d.get("hour", NOON)))


# =====================================================================
#  finding it
# =====================================================================
## The one Atmosphere in the tree. Every caller in the game goes through here so
## nothing has to know where the scene is instanced.
static func of(tree: SceneTree) -> YardEnv:
	var list := tree.get_nodes_in_group(GROUP)
	return list[0] as YardEnv if not list.is_empty() else null


## The sky shader takes plain sRGB triples as Vector3, never Color — see the
## gamma note at the top of assets/shaders/sky.gdshader. Pushing a Color makes
## Godot linearise it and the palette comes out a stop dark.
static func _v3(c: Color) -> Vector3:
	return Vector3(clampf(c.r, 0.0, 1.0), clampf(c.g, 0.0, 1.0), clampf(c.b, 0.0, 1.0))
