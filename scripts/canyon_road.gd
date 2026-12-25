class_name CanyonRoad
extends RefCounted
## The way along the canyons of one land, as CanyonPilot sees it: a stop every few metres,
## and at each a grid of places across the canyon with the room there is around them. That
## is slow to work out and the same for everybody, so it is done once and kept for all who
## come by. Everything is in whole-world metres. Use one from a single thread only.

const APART := 25.0 ## metres from stop to stop
const MOST := 1100 ## stops that are kept
const SQUARE := 60.0 ## metres, for finding stops
const ASIDE: Array[float] = [-88.0, -66.0, -44.0, -22.0, 0.0, 22.0, 44.0, 66.0, 88.0]
const UP: Array[float] = [30.0, 50.0, 70.0, 92.0, 115.0, 140.0, 170.0, 205.0]
const PLACES := 72
const GAP := 22.0 ## from one place to the next aside
const ROOMY := 60.0 ## metres: more room than this makes no difference

class Stop:
	var at: Vector3
	var along: Vector3 ## level
	var places := PackedVector3Array()
	var room := PackedFloat32Array() ## around each place, from all that stands still
	var movers: Array[Mover] = []
	var next: Stop

class Mover:
	var foot: Vector3
	var part: Solid
	var middle: Vector3 ## of the part at rest, from the foot
	var size: float

var land: Surface
var _squares := {} ## square of land -> its stops
var _all: Array[Stop] = [] ## oldest first


func _init(on: Surface) -> void:
	land = on


## The stop beside a place for someone who flies that way.
func find(at: Vector3, heading: Vector3) -> Stop:
	var middle := land.canyon_ahead(at - land.shift(), heading, 1.0) + land.shift()
	var square := _square(middle)
	var best: Stop
	var least := 20.0
	for x in range(-1, 2):
		for z in range(-1, 2):
			for stop: Stop in _squares.get(square + Vector2i(x, z), []):
				var far := Vector2(stop.at.x - middle.x, stop.at.z - middle.z).length()
				if far < least and stop.along.dot(heading) > 0.0:
					least = far
					best = stop
	return best if best else _build(middle, heading)


## The one after it, worked out if nobody was there yet.
func after(stop: Stop) -> Stop:
	if stop.next == null:
		stop.next = _build(land.canyon_ahead(stop.at - land.shift(), stop.along, APART) + land.shift(), stop.along)
	return stop.next


func _build(at: Vector3, heading: Vector3) -> Stop:
	var stop := Stop.new()
	stop.at = at
	var ahead := land.canyon_ahead(at - land.shift(), heading, APART) + land.shift() - at
	stop.along = Vector3(ahead.x, 0, ahead.z).normalized()
	var right := Vector3(-stop.along.z, 0, stop.along.x)
	var here := at - land.shift()
	var ground := PackedFloat32Array()
	for aside in ASIDE:
		var p := here + right * aside
		ground.append(land.ground(p.x, p.z).w)
	# Beside a slope, it is nearer than the ground below.
	var steep := PackedFloat32Array()
	for column in ASIDE.size():
		steep.append(1.0)
		if land is Station: # its walls are upright
			continue
		var rise := 0.0
		for side: int in [-1, 1]:
			var next := column + side
			var beside: float
			if next < 0 or next >= ASIDE.size():
				var p := here + right * (ASIDE[column] + side * GAP)
				beside = land.ground(p.x, p.z).w
			else:
				beside = ground[next]
			rise = maxf(rise, beside - ground[column])
		steep[column] = GAP / sqrt(GAP * GAP + rise * rise)
	for up in UP:
		for column in ASIDE.size():
			var p := right * ASIDE[column] + Vector3(0, up, 0)
			stop.places.append(at + p)
			var free := land.free_at(here + p, ground[column])
			if free > 0.0:
				free = minf(free * steep[column], land.wall_gap(here + p))
			stop.room.append(minf(free, ROOMY))
	for o in land.standing(here):
		if absf((o.at - at).dot(stop.along)) > o.reach + ROOMY:
			continue
		for part in o.parts:
			if not part.hard:
				continue
			var middle := (part.a + part.b) * 0.5
			var size := part.box.length() + part.a.distance_to(part.b) * 0.5 + maxf(part.ra, part.rb)
			if part.motion:
				var ball := part.motion.widened(Vector4(middle.x, middle.y, middle.z, size))
				if absf((Vector3(ball.x, ball.y, ball.z) + o.at - at).dot(stop.along)) < ball.w + 30.0:
					var mover := Mover.new()
					mover.foot = o.at
					mover.part = part
					mover.middle = middle
					mover.size = size
					stop.movers.append(mover)
			elif absf((middle + o.at - at).dot(stop.along)) < size + 40.0:
				for n in PLACES:
					if stop.room[n] > 0.0:
						stop.room[n] = minf(stop.room[n], part.gap_at(stop.places[n] - o.at, 0.0).w)
	_keep(stop)
	return stop


## Lowers `room` by what moves near a stop at a time, and by what passes by there.
func crowd(stop: Stop, room: PackedFloat32Array, time: float, cars: Array[Surface.Obstacle]) -> void:
	for mover in stop.movers:
		_press(stop, room, mover.foot, mover.part, mover.middle, mover.size, time)
	for car in cars:
		if absf((car.at - stop.at).dot(stop.along)) < car.reach + 60.0:
			var part := car.parts[0]
			_press(stop, room, car.at, part, Vector3.ZERO, part.b.length() + part.ra, time)


func _press(stop: Stop, room: PackedFloat32Array, foot: Vector3, part: Solid, middle: Vector3, size: float, time: float) -> void:
	var now := foot + part.motion.pose(time) * middle
	if absf((now - stop.at).dot(stop.along)) > size + 30.0:
		return
	var reach := size + 35.0 # beyond that it matters to nobody
	for n in PLACES:
		if room[n] > 13.0 and stop.places[n].distance_squared_to(now) < reach * reach:
			room[n] = minf(room[n], part.gap_at(stop.places[n] - foot, time).w)


func _keep(stop: Stop) -> void:
	var square := _square(stop.at)
	if not _squares.has(square):
		_squares[square] = []
	_squares[square].append(stop)
	_all.append(stop)
	if _all.size() > MOST:
		for old: Stop in _all.slice(0, MOST / 4):
			var there: Array = _squares[_square(old.at)]
			there.erase(old)
			if there.is_empty():
				_squares.erase(_square(old.at))
			old.next = null
		_all = _all.slice(MOST / 4)


static func _square(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / SQUARE), floori(at.z / SQUARE))
