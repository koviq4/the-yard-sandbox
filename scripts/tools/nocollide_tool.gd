extends TwoClickTool
class_name NoCollideTool

## NO-COLLIDE — the two props you clicked pass through each other, and go on
## colliding with everything else in the yard. Joined by a thin ghost-blue cord
## so the relationship is visible; see nocollide_link.gd.

func tool_name() -> String:
	return "No-Collide"


## NO WORLD END, AND THIS IS THE ONE PLACE IN THE BELT WHERE THAT IS A REAL
## DECISION RATHER THAN A GAP.
##
## Two reasons, and either alone would settle it:
##
##  1. **IT WOULD SILENTLY DO NOTHING.** A `WorldAnchor` is deliberately
##     shapeless (see world_anchor.gd), and `add_collision_exception_with()`
##     excuses two bodies from the SOLVER — between a prop and a body with no
##     shapes there is no contact to excuse. The click would zap, the link would
##     appear in the graph, and nothing whatsoever would change. That is the
##     exact failure this wave exists to remove, dressed up as a feature.
##  2. **AND IF IT DID WORK IT WOULD BE A TRAPDOOR.** The only way to really
##     no-collide with the world is to except the prop from the plaza's own
##     `StaticBody3D`, and a prop that does not collide with the ground falls
##     through it for ever. NOTES.md records a whole wave spent on exactly that
##     failure (the tunnelling wave, and the CCD gate that came out of it); a
##     tool that reintroduces it on one click is not a tool.
func world_ok(_on_first_click: bool) -> bool:
	return false


func world_refusal() -> String:
	return "needs two props  -  nothing can pass through the world"


func _commit(a: RigidBody3D, _pa: Vector3, _na: Vector3,
		b: RigidBody3D, _pb: Vector3, _nb: Vector3) -> bool:
	var link := NoCollideLink.pair(a, b, self)
	if link == null:
		return false
	attached.emit("nocollide", a, b)
	return true
