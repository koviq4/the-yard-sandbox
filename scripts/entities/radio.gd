extends Node
class_name EntityRadio

## THE RADIO. Press E: it switches on, and you can see that it has.
##
## Hard rule 6 in miniature. The one thing a radio does is be on or off, so the
## state has to be readable from across the plaza without a HUD telling you: the
## tuning dial goes from a dead grey-olive to §3's zap yellow with a modest
## emission behind it. Modest on purpose — §4 reserves everything above the glow
## threshold for the beam, the tool zaps and thruster flames, and a radio dial
## that blooms would be borrowing their vocabulary.
##
## The dial is its own material group in `tools/blender/entity_props.py` and the
## sidecar names it (`lit_surface`), so this switches exactly one surface of the
## shared baked mesh through an instance override. Every radio in the world
## points at the same two materials however many are spawned.
##
## `playing` is the hook the audio wave wants: `AudioDirector` already hangs
## loops off signals elsewhere, and a radio is the obvious place for one.

signal switched(on: bool)

const HEX_ON := "#f2d43d"                ## §3 Multi-Tool zap yellow
const HEX_OFF := "#6b6034"               ## the same hue, taken right down
const EMISSION := 0.55

var on := false
var _body: RigidBody3D


func _ready() -> void:
	_body = get_parent() as RigidBody3D
	_paint()


func prompt() -> String:
	return "SWITCH OFF" if on else "SWITCH ON"


func use(_who: Node = null) -> void:
	set_on(not on)


func set_on(v: bool) -> void:
	if v == on:
		return
	on = v
	_paint()
	if _body != null:
		_body.set_meta("radio_on", on)
	switched.emit(on)


func playing() -> bool:
	return on


func _paint() -> void:
	if _body == null:
		return
	SandboxEntity.paint_surface(_body, "lamp", "radio_dial_on" if on else "radio_dial_off",
			func(base: Material) -> Material:
				var m := SandboxEntity.derive_std(base)
				m.albedo_color = Color(HEX_ON if on else HEX_OFF)
				m.emission_enabled = on
				m.emission = Color(HEX_ON)
				m.emission_energy_multiplier = EMISSION
				m.resource_name = "ent_radio_dial_%s" % ("on" if on else "off")
				return m)
