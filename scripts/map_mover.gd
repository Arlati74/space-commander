class_name MapMover
extends RefCounted
## Part of a map that moves as one: solid things in a space of their own, and where that
## space is at any time. The place depends on nothing but the time, so it is the same for
## every player, and only the time has to be sent. Make a kind of motion by overriding
## `pose`. While its size is 0 it isn't solid. It may also jump elsewhere then, if `leg`
## tells of it.

const SLACK := 12.0 ## metres that a part of it may cover in one step

var solids := Cells.new()
var decor: Array[Piece] = [] ## drawn, but ships and shots pass through
var beacons: Array[Arena.Beacon] = []
var hub := Vector3.ZERO ## middle of all this, in its own space
var reach := 0.0 ## and the radius around it that holds everything solid
var top_speed := INF ## the hub is never faster than this. Knowing it saves much work
var drawn := true ## false if the view draws it in some other way

# After `settle`
var now := Transform3D.IDENTITY ## where it is
var inverse := Transform3D.IDENTITY
var back := Transform3D.IDENTITY ## from the world into its own space one step ago
var _solid := false
var _settled := Vector2(INF, INF)
var _seen := Vector3.ZERO ## where the hub was
var _seen_at := INF ## at this time
var _seen_leg := 0


## Turns steadily about a line through `at`.
class Spin extends MapMover:
	var at := Transform3D.IDENTITY ## its own Y axis is the one it turns about
	var rate := 0.0 ## radians per second
	var phase := 0.0

	func pose(time: float) -> Transform3D:
		return at * Transform3D(Basis(Vector3.UP, fposmod(phase + rate * time, TAU)), Vector3.ZERO)


## Where it is at a time, which may lie between two steps. Any size, but the same along each axis.
func pose(_time: float) -> Transform3D:
	return Transform3D.IDENTITY


## Another number after every jump, for things that start over somewhere else.
func leg(_time: float) -> int:
	return 0


## Call once everything is in it: finds the hub and the reach.
func measure() -> MapMover:
	var box := AABB()
	var first := true
	for around: Array in _parts():
		var part := AABB(around[0] - Vector3.ONE * around[1], Vector3.ONE * around[1] * 2.0)
		box = part if first else box.merge(part)
		first = false
	hub = box.get_center()
	reach = 0.0
	for around: Array in _parts():
		reach = maxf(reach, hub.distance_to(around[0]) + around[1])
	return self


func _parts() -> Array:
	var out := []
	for rock in solids.rocks:
		out.append([rock.position, rock.radius])
	for block in solids.blocks:
		out.append([block.transform.origin, block.half.length()])
	for piece in solids.pieces:
		out.append([piece.middle, piece.reach])
	return out


## Can anything solid of it be this close to a place?
func is_near(place: Vector3, far: float, time: float) -> bool:
	if reach <= 0.0:
		return false
	if _seen_at != INF and top_speed != INF and leg(time) == _seen_leg:
		if place.distance_to(_seen) > reach + far + top_speed * absf(time - _seen_at):
			return false
	_look(time)
	return place.distance_squared_to(_seen) < (reach + far) * (reach + far)


func _look(time: float) -> void:
	if _seen_at != time:
		_seen = pose(time) * hub
		_seen_at = time
		_seen_leg = leg(time)


## Might something flying from `a` to `b` within the next `seconds` meet it?
func may_cross(a: Vector3, b: Vector3, seconds: float, time: float) -> bool:
	if reach <= 0.0:
		return false
	if top_speed == INF:
		return true
	_look(time)
	var far := reach + top_speed * seconds + SLACK
	return Geometry3D.get_closest_point_to_segment(_seen, a, b).distance_squared_to(_seen) < far * far


## Works out where it is and was a step ago. False if it isn't solid.
func settle(time: float, dt: float) -> bool:
	if _settled != Vector2(time, dt):
		_settled = Vector2(time, dt)
		now = pose(time)
		var before := pose(time - dt)
		_solid = minf(now.basis.x.length_squared(), before.basis.x.length_squared()) > 0.0001
		if _solid:
			inverse = now.affine_inverse()
			back = before.affine_inverse()
	return _solid


## How fast the part of it at that place is going. Settle it first.
func drift(place: Vector3, dt: float) -> Vector3:
	return (now * (back * place) - place) / dt if dt > 0.0 else Vector3.ZERO


## How much of the way from `a` to `b` something can fly during the last step, 0 to 1.
func sweep(a: Vector3, b: Vector3, time: float, dt: float) -> float:
	if not settle(time, dt):
		return 1.0
	var from := back * a
	var way := inverse * b - from
	var length := way.length()
	if length < 0.0001 or Geometry3D.get_closest_point_to_segment(hub, from, from + way).distance_squared_to(hub) > reach * reach:
		return 1.0
	return solids.ray(from, way / length, length) / length


## Metres along a ray until it, or `far`, as it is at that time.
func ray(from: Vector3, direction: Vector3, far: float, padding: float, time: float) -> float:
	if reach <= 0.0:
		return far
	_look(time)
	var to := _seen - from
	var along := to.dot(direction)
	var wide := reach + padding * 2.0
	var side := to.length_squared() - along * along
	if side > wide * wide:
		return far
	var half := sqrt(wide * wide - side)
	var enter := maxf(along - half, 0.0)
	if along + half < 0.0 or enter >= far:
		return far
	var at := pose(time)
	var scale := at.basis.x.length()
	if scale < 0.01:
		return far
	var into := at.affine_inverse()
	var length := minf(far, along + half) - enter # only the part within its reach
	var hit := solids.ray(into * (from + direction * enter), into.basis * direction * scale, length / scale, padding / scale) * scale
	return enter + hit if hit < length else far


# Building blocks ----------------------------------------------------------------

func add_rock(at: Vector3, radius: float, variant: int, basis := Basis.IDENTITY) -> void:
	solids.rocks.append(Arena.make_rock(at, radius, variant, basis))


func add_block(at: Vector3, basis: Basis, size: Vector3, kind: int) -> void:
	solids.blocks.append(Arena.make_block(at, basis, size, kind))


func add_beacon(at: Vector3, color: Color, size: float, rate := 0.0) -> void:
	beacons.append(Arena.make_beacon(at, color, size, rate))
