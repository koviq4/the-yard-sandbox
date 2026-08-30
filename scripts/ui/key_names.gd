extends RefCounted
class_name KeyNames

## KEYS, AS THE WORDS A PLAYER WOULD SAY — and the ONE place in this project
## that turns a keycode into a label.
##
## =====================================================================
##  WHY THIS IS ITS OWN FILE AND NOT THREE COPIES
## =====================================================================
##
## `HelpScreen` has printed live key names since the manual landed, and its
## header states the rule the whole UI follows: a screen that lists a hardcoded
## key is a screen that goes stale, silently, the first time somebody rebinds
## something. Three more surfaces now need exactly the same answer — the quick
## controls card, the tool HUD's "how to play" chip, and every line the guided
## tutorial speaks — and two of those are drawn from inside the tool belt.
##
## Copying `keys_for()` into them would be the drift the rule exists to prevent.
## Calling `HelpScreen.keys_for()` from `tool_hud.gd` would be worse: the belt
## already runs `GripBeam -> ToolManager -> ToolHud`, and `HelpScreen` names
## `GripBeam`, so that call closes a script cycle. `sandbox_tool.gd`'s header
## records what Godot does with those.
##
## So the arithmetic lives here, in a class that references NOTHING — not a
## tool, not a panel, not an autoload — and everything else delegates to it.
## `HelpScreen.keys_for()` and `HelpScreen.code_name()` are still the public
## names the manual's scenarios use; they are one line each now.

## Every key bound to `action`, as words. Read off the InputMap, so the key
## printed is the key the engine will fire on. "" when the action is unbound.
static func keys_for(action: String) -> String:
	if not InputMap.has_action(action):
		return ""
	var parts := PackedStringArray()
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			parts.append(key_name(e as InputEventKey))
		elif e is InputEventMouseButton:
			parts.append(mouse_name((e as InputEventMouseButton).button_index))
	return " / ".join(parts)


## The FIRST key bound to `action`. A card with a fixed-width key column has
## room for one; the manual, which has a whole page, prints them all.
static func first_key_for(action: String) -> String:
	var all := keys_for(action)
	if all == "":
		return ""
	return all.split(" / ")[0]


static func key_name(e: InputEventKey) -> String:
	var code: int = e.physical_keycode if e.physical_keycode != 0 else e.keycode
	return code_name(code)


## A keycode as a word. Godot's own name is right for almost everything; the
## handful below are named the way a keyboard is labelled rather than the way an
## enum is spelled.
static func code_name(code: int) -> String:
	match code:
		KEY_ESCAPE: return "Esc"
		KEY_BRACKETLEFT: return "["
		KEY_BRACKETRIGHT: return "]"
		KEY_MINUS: return "-"
		KEY_EQUAL: return "="
		KEY_SPACE: return "Space"
		KEY_SHIFT: return "Shift"
		_: return OS.get_keycode_string(code as Key)


static func mouse_name(button: int) -> String:
	match button:
		MOUSE_BUTTON_LEFT: return "Left mouse"
		MOUSE_BUTTON_RIGHT: return "Right mouse"
		MOUSE_BUTTON_MIDDLE: return "Middle mouse"
		_: return "Mouse %d" % button


## The short forms a key CHIP has room for. "LMB" in a 60 px chip is the same
## information as "Left mouse" in a 128 px one; what neither may be is a glyph
## that needs a legend (§8 asks for words).
static func mouse_short(button: int) -> String:
	match button:
		MOUSE_BUTTON_LEFT: return "LMB"
		MOUSE_BUTTON_RIGHT: return "RMB"
		MOUSE_BUTTON_MIDDLE: return "MMB"
		_: return "Mouse %d" % button


## The keys of a group of actions run together, deduplicated, in the order
## given: `["move_forward","move_left","move_back","move_right"]` -> "W A S D".
## Every letter comes off the live InputMap, so remapping to ESDF prints ESDF.
static func chord_of(actions: Array, sep: String = " ") -> String:
	var parts := PackedStringArray()
	for a in actions:
		var k := first_key_for(String(a))
		if k != "" and not parts.has(k):
			parts.append(k)
	return sep.join(parts)
