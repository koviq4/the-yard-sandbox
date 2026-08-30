extends TwoClickTool
class_name BallSocketTool

## BALL SOCKET — pin two props together at one point and let them rotate about
## it on every axis. The anchor is the second click point; a steel ball is drawn
## there so the joint is visible from across the yard (hard rule 6).

func tool_name() -> String:
	return "Ball Socket"


func _commit(a: RigidBody3D, _pa: Vector3, _na: Vector3,
		b: RigidBody3D, pb: Vector3, _nb: Vector3) -> bool:
	var link := BallSocketLink.socket(a, b, pb, self)
	if link == null:
		return false
	attached.emit("ballsocket", a, b)
	return true
