extends SandboxTool
class_name TwoClickTool

## THE SHAPE FIVE OF THE SIX CONSTRUCTION TOOLS SHARE: click prop A, click prop
## B, something is created between them. Weld, Rope, Axis, Ball Socket and
## No-Collide differ only in `_commit()` and their names, so everything else -
## the pending selection, the cancel, the ghost, the hint text, the "not a prop"
## rejections - lives here once.
##
## THE PENDING STATE IS VISIBLE, WHICH IS THE WHOLE POINT (hard rule 6). Between
## your two clicks the tool draws a ghost cord from the exact point you clicked
## on prop A - carried on prop A, so it follows if the prop moves - to wherever
## the crosshair is now, and the HUD hint changes from "click a prop" to "click
## the second prop". A two-click tool that looks identical before and after the
## first click is a tool that eats clicks.
##
## RMB cancels. So does switching away (`on_deselected`), so does prop A being
## removed underneath you.
##
## =====================================================================
##  THE WORLD IS AN ENDPOINT (see world_anchor.gd for the whole argument)
## =====================================================================
## This class used to accept ONLY a `RigidBody3D` in group `prop`. Every
## walkable surface in the Yard is a `StaticBody3D`, so clicking the floor, the
## plaza, a dev wall or the building did nothing at all — no zap, no hint
## change, no ghost — which a player reported as *"the second click doesn't
## take. It also doesn't show up from the floor or wherever it's supposed to
## be."* Both halves of that are this one hole: a click that cannot land, and a
## world that can never be the other end of a rope.
##
## A world click now makes a `WorldAnchor` — an invisible, shapeless, frozen
## `RigidBody3D` at the point you clicked — and hands THAT to `_commit()`. So
## every subclass and every link factory below it goes on taking two
## `RigidBody3D`s and not one line of their arithmetic changed.
##
## **WHICH TOOLS, AND WHICH END**, is `world_ok()`. It is asked per CLICK rather
## than per tool because the Slider's two ends mean different things (a rail can
## be the world; a carriage cannot), and it is answered `false` by the two tools
## for which a world end is not a constraint at all — see `NoCollideTool` and
## `PulleyTool`.
##
## **TWO WORLD ENDS ARE REFUSED.** A rope from the plaza to the plaza is not a
## rope; there is nothing to constrain and nothing would ever move. The click is
## rejected the way any other illegal second click is, with the pending state
## left standing so the player can click a prop instead.

var _first: RigidBody3D = null
var _first_local := Vector3.ZERO     ## the click point in prop A's own frame
var _first_normal := Vector3.UP

## The ghost marker drawn on a legal world surface (hard rule 6). One shared
## mesh: a flat plate the size of a drain cover, laid on the surface you are
## pointing at, so "the world is a legal target here" is something you can SEE
## before you spend a click on finding out. Static because every two-click tool
## in the belt draws the same one.
const WORLD_MARK_R := 0.19
const WORLD_MARK_H := 0.03
static var _world_mark: Mesh = null


# =====================================================================
#  what the world may be, for this tool, on this click
# =====================================================================
## Can THIS click land on static world geometry?
##
## `first` is true while the tool is waiting for endpoint A. Split that way, and
## not as one flag per tool, because the Slider's rail and its carriage are not
## interchangeable: bolting a lift's rail to the ground is the case the tool is
## for, and the world riding a rail is not a thing.
func world_ok(_on_first_click: bool) -> bool:
	return true


## What the hint says when the crosshair is on a world surface this tool will
## not take. A tool that refuses a click owes the player the reason (hard rule 6
## again — the state here is "this click will do nothing"), and the reason
## differs per tool, so each one that says `false` above says why here.
func world_refusal() -> String:
	return "needs a prop  -  the world cannot be this end"


## THE HINT. Names both halves of the gesture, names prop A once it has it, and
## — the part this wave adds — says out loud that a world surface counts, so a
## player is not left doing what this one did: clicking the floor over and over
## and concluding the tool was broken.
##
## `SandboxProp.pretty()` and not the id: "girder metal short" is what the C
## menu and the toasts call that prop, and this line is the same information for
## the same player one second earlier.
func tool_hint() -> String:
	var refused := on_refused_world()
	if _first != null and is_instance_valid(_first):
		if refused or (WorldAnchor.is_anchor(_first) and _on_world()):
			return "%s is held  -  %s  -  RMB cancels" \
					% [_first_label(), _refusal_now()]
		return "%s is held  -  now click %s  -  RMB cancels" \
				% [_first_label(), _second_target()]
	if refused:
		return "%s  -  click %s" % [world_refusal(), _end_label(true)]
	return "click %s, then %s" % [_end_label(true), _end_label(false)]


## Why THIS click would do nothing. Two different refusals reach the same line
## and they are not the same sentence: a tool that never takes a world end says
## its own `world_refusal()`, and a constraint that already spent its one world
## end says so instead.
func _refusal_now() -> String:
	if WorldAnchor.is_anchor(_first) and _on_world():
		return "both ends cannot be the world  -  click a prop"
	return world_refusal()


## Is the crosshair on static world geometry at all, refused or not?
func _on_world() -> bool:
	var hit := aim()
	return not hit.is_empty() and body_of_collider(hit.get("collider")) == null


## "prop A", or "prop A or a world surface" where the world is legal. Written
## out rather than abbreviated because the whole point of this wave is that
## nobody could tell.
func _end_label(first: bool) -> String:
	var what := "prop A" if first else "prop B"
	return "%s or a world surface" % what if world_ok(first) else what


func _second_target() -> String:
	# Prop A being the world already spends the one world end this constraint
	# may have, so the second click is a prop whatever `world_ok()` says.
	if WorldAnchor.is_anchor(_first):
		return "prop B"
	return _end_label(false)


## Prop A, the way the rest of the UI names it. "the world" for an anchor, so a
## player who clicked the plaza can read back that the click LANDED, which is
## the single thing that was missing.
func _first_label() -> String:
	if _first == null or not is_instance_valid(_first):
		return "the first prop"
	if WorldAnchor.is_anchor(_first):
		return "the world"
	var name := SandboxProp.pretty(SandboxProp.prop_id(_first))
	return name if name != "" else "the first prop"


func on_selected() -> void:
	_clear_pending()

func on_deselected() -> void:
	_clear_pending()

func secondary_fire() -> void:
	_clear_pending()


## Dropping a pending selection takes the anchor with it. A world click that is
## then cancelled must not leave an anchor standing in the yard for ever — see
## `WorldAnchor.release()`, which is a no-op on an ordinary prop.
func _clear_pending() -> void:
	var was := _first
	_first = null
	WorldAnchor.release(was)


## ...and so does the tool leaving the tree. `on_deselected()` covers a tool
## SWITCH, which is how a player normally walks away from a half-made
## constraint; a scene being torn down under a pending click is the other way,
## and it does not go through the manager.
func _exit_tree() -> void:
	_clear_pending()


# =====================================================================
#  the pick
# =====================================================================
## What the next click would take. Either
##   {"prop": RigidBody3D, "point": ..., "normal": ...}   — a prop, as before
## or
##   {"prop": null, "world": true, "point": ..., "normal": ...}  — the world
## and `{}` for "this click will do nothing", which now means only what it says.
##
## A hit on a welded assembly resolves back to the ONE prop whose face you
## clicked (a welded member has no colliders of its own — see
## `WeldLink.resolve_part`).
##
## THE WELD ROOT OF AN ANCHORED WELD IS ITSELF A `WorldAnchor` carrying copies
## of its members' shapes, so a ray that lands on a girder bolted to a wall
## strikes the anchor and `resolve_part()` maps it back to the girder. That is
## the same mechanism that already makes the Remover work inside a welded cart,
## and it is why the branch below tests the RESOLVED part rather than the body.
func picked() -> Dictionary:
	var hit := aim()
	if hit.is_empty():
		return {}
	var point: Vector3 = hit["position"]
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	var body := body_of_collider(hit.get("collider"))
	if body != null:
		var part := WeldLink.resolve_part(hit, body)
		if part is RigidBody3D and part.is_in_group("prop"):
			return {"prop": part, "point": point, "normal": normal}
	if body != null and not WorldAnchor.is_anchor(body):
		# A physics body that is not a prop and not an anchor: a ragdoll limb,
		# the player's own avatar. Never a valid endpoint, and never the world.
		return {}
	if not world_ok(_first == null or not is_instance_valid(_first)):
		return {}
	return {"prop": null, "world": true, "point": point, "normal": normal}


## Is the crosshair on a world surface this tool would refuse? Drives the hint
## and the withdrawal of the ghost, so a click that will do nothing looks like
## one BEFORE it is spent (`place_tool.gd` makes the same promise for the five
## entity tools: "a ghost that is drawn on a click that will do nothing is worse
## than no ghost").
func on_refused_world() -> bool:
	if not picked().is_empty():
		return false
	var hit := aim()
	if hit.is_empty():
		return false
	return body_of_collider(hit.get("collider")) == null


# =====================================================================
#  firing
# =====================================================================
func primary_fire() -> void:
	var p := picked()
	if p.is_empty():
		return
	var is_world := bool(p.get("world", false))

	# ---- the first click -------------------------------------------------
	if _first == null or not is_instance_valid(_first):
		var point: Vector3 = p["point"]
		if is_world:
			var anchor := WorldAnchor.make(point, self)
			if anchor == null:
				return
			_first = anchor
			_first_local = Vector3.ZERO      # an anchor's frame IS the world's
		else:
			_first = p["prop"]
			_first_local = _first.global_transform.affine_inverse() * point
		_first_normal = p["normal"]
		# The first click is a real event and gets a small zap: the player has to
		# be able to tell a click that landed from one that missed. A world click
		# gets the same one, which is the whole complaint answered in one frame.
		zap(point, p["normal"], 0.45)
		return

	# ---- the second click ------------------------------------------------
	# TWO WORLD ENDS ARE NOT A CONSTRAINT. Refused with the pending selection
	# LEFT STANDING, so the recovery is "click a prop instead" rather than
	# "start again" — and the ghost cord is still on the screen saying so.
	if is_world and WorldAnchor.is_anchor(_first):
		return
	var b: RigidBody3D = p["prop"]
	if b == _first:
		return
	var a := _first
	var pa: Vector3 = a.global_transform * _first_local
	_first = null
	if is_world:
		b = WorldAnchor.make(p["point"] as Vector3, self)
		if b == null:
			WorldAnchor.release(a)
			return
	if _commit(a, pa, _first_normal, b, p["point"], p["normal"]):
		zap(p["point"] as Vector3, p["normal"], 1.0)
		return
	# THE COMMIT REFUSED — a duplicate no-collide, a factory that said no. Any
	# anchor made for this click is now owned by nothing, so it goes. `release()`
	# frees an anchor only when no constraint names it, so an end that a link DID
	# take (the other kind of partial failure) is left alone.
	WorldAnchor.release(a)
	WorldAnchor.release(b)


## Subclass hook. Return true if something was made (and the zap should fire).
## Either end may be a `WorldAnchor` — a frozen, shapeless `RigidBody3D` — and
## every link factory in the belt already handles a frozen end, so no subclass
## has to know.
func _commit(_a: RigidBody3D, _pa: Vector3, _na: Vector3,
		_b: RigidBody3D, _pb: Vector3, _nb: Vector3) -> bool:
	return false


func first_prop() -> RigidBody3D:
	return _first


## Is the pending first endpoint the world? A scenario reads this to prove the
## floor click REGISTERED, which is the thing the player could not see.
func first_is_world() -> bool:
	return WorldAnchor.is_anchor(_first)


# =====================================================================
#  the ghost (§2 hard rule 6)
# =====================================================================
func ghost() -> Dictionary:
	var p := picked()
	var g: Dictionary = {}
	if not p.is_empty():
		if bool(p.get("world", false)) and WorldAnchor.is_anchor(_first):
			# The one world end this constraint may have is already spent, so
			# this click would do nothing. A ghost drawn on a click that will do
			# nothing is worse than no ghost (place_tool.gd's own words).
			g = {}
		elif bool(p.get("world", false)):
			# THE WORLD IS A LEGAL TARGET AND YOU CAN SEE THAT IT IS. Without
			# this the only feedback a world click ever had was the zap AFTER it
			# — which is exactly the loop the player got stuck in.
			g = {"mesh": _world_mark_mesh(),
					"xform": Transform3D(_mark_basis(p["normal"]),
							(p["point"] as Vector3) + (p["normal"] as Vector3) * 0.006)}
		else:
			g = ghost_of_body(p.get("prop"))
	if _first != null and is_instance_valid(_first):
		var from: Vector3 = _first.global_transform * _first_local
		var to: Vector3 = p["point"] if not p.is_empty() else _crosshair_point()
		g["link"] = ghost_link(from, to)
	return g


## A flat plate whose local Y is the surface normal, so it lies ON the surface
## rather than intersecting it. `CylinderMesh` runs along Y, which is why the
## basis is built around Y and not around Z the way the hinge's frame is.
static func _mark_basis(normal: Vector3) -> Basis:
	var y := normal.normalized()
	if y.length_squared() < 0.5:
		y = Vector3.UP
	var x := y.cross(Vector3.UP)
	if x.length_squared() < 1e-6:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	return Basis(x, y, x.cross(y).normalized())


static func _world_mark_mesh() -> Mesh:
	if _world_mark == null:
		var c := CylinderMesh.new()
		c.top_radius = WORLD_MARK_R
		c.bottom_radius = WORLD_MARK_R
		c.height = WORLD_MARK_H
		c.radial_segments = 16
		c.rings = 0
		_world_mark = c
	return _world_mark


## Where to end the pending cord when the crosshair is on nothing: a point out
## along the aim line, so the cord still tracks the crosshair instead of
## snapping back to prop A and looking broken.
func _crosshair_point() -> Vector3:
	var cam: Camera3D = manager.camera() if manager != null else null
	if cam == null:
		return Vector3.ZERO
	var origin: Vector3 = manager.player().aim_origin() if manager.player() != null \
			else cam.global_position
	return origin - cam.global_basis.z * 6.0
