extends TwoClickTool
class_name WeldTool

## WELD — fuse two props rigidly. Click prop A, click prop B, and from then on
## they are ONE rigid body: see the header of weld_link.gd for why that is a
## merge and not a joint, and why "a critic will fail a weld that drifts" is a
## bar a Godot joint cannot clear.
##
## §1: "welds spark once". The spark is the ordinary tool zap at full scale, on
## creation only, and there is deliberately nothing drawn afterwards - a weld
## that kept glowing would be the one constraint in the game with a permanent
## render, and a weld's visible state IS that the two props now move as one.

func tool_name() -> String:
	return "Weld"


func _commit(a: RigidBody3D, _pa: Vector3, _na: Vector3,
		b: RigidBody3D, _pb: Vector3, _nb: Vector3) -> bool:
	var link := WeldLink.weld(a, b, self)
	if link == null:
		return false
	attached.emit("weld", a, b)
	return true
