class_name Traffic
extends RefCounted
## The flying cars and trains of the megacity. They keep to lanes that run on for ever, and
## where each one is follows from the time alone, so nothing has to be stored or sent.
##
## Every lane has a height of its own, so no two streams ever meet: what crosses an avenue
## passes between the avenue's own lanes. Obstacles in an avenue leave its LANES clear.

const LANES: Array[Vector2] = [Vector2(48, 22), Vector2(100, 118)] ## of an avenue, to both sides: metres aside, and up
const CLEAR := 11.0 ## metres around the middle of a lane that a car may need
const ACROSS: Array[float] = [48.0, 74.0, 150.0, 185.0] ## heights of the lanes in streets that run east
const ALONG: Array[float] = [135.0, 168.0, 205.0, 240.0] ## and in those that run north
const LIFT := 24.0 ## how much higher the eastern avenues' lanes go where avenues meet
const RAIL := 82.0 ## top of the train's track
const STREET := 14.0 ## metres from the middle of a street to its lanes
enum {COUPE, CAB, VAN, BUS, TRAIN}
const LONG := [15.0, 16.0, 19.0, 32.0, 150.0] ## metres
const THICK := [3.4, 3.4, 4.2, 5.0, 6.0] ## radius
const PAINT: Array[Color] = [Color("d8433b"), Color("2f9e9a"), Color("e9e2cf"), Color("3f63b8"), Color("e58a2c"), Color("7c4fb0"), Color("9fb0b8"), Color("c23b7a")]

class Lane:
	var id: int
	var east := false ## runs east and west; otherwise it follows the bend north and south
	var line: float ## where the middle of its street is: grid x, or z
	var aside: float
	var up: float
	var speed: float ## m/s, below 0 the other way
	var apart: float ## metres from one car to the next, about
	var full: int ## out of 100 places, how many hold a car
	var avenue := false
	var rail := false


class Car:
	var id: Vector3i
	var kind: int
	var at: Vector3 ## whole-world metres
	var way: Vector3 ## the direction it goes
	var tone: Color
	var speed: float

var _land: Megacity
var _known := {} ## id of a street -> its lanes


func _init(land: Megacity) -> void:
	_land = land


## The lanes that come closer to a place than `reach`, on the flat map.
func lanes_near(whole: Vector3, reach: float) -> Array[Lane]:
	var out: Array[Lane] = []
	var u := whole.x - _land.bend(whole.z)
	var wide := reach * 1.25 + 60.0 # streets may slant
	for k in range(ceili((u - wide) / Station.SIDE - 0.5), floori((u + wide) / Station.SIDE + 0.5) + 1):
		if posmod(k, Station.TRENCH) == 0 and absf((k + 0.5) * Station.SIDE - u) < wide + 100.0:
			out.append_array(_street(k, false, true))
		if posmod(k, Station.TRENCH) in [2, 3] and absf(k * Station.SIDE - u) < wide:
			out.append_array(_street(k, false, false))
	for k in range(ceili((whole.z - wide) / Station.SIDE - 0.5), floori((whole.z + wide) / Station.SIDE + 0.5) + 1):
		var part := posmod(k, _land.cross_every)
		if part == Station.CROSS_AT and absf((k + 0.5) * Station.SIDE - whole.z) < wide + 100.0:
			out.append_array(_street(k, true, true))
		if part in [0, 1, 4] and absf(k * Station.SIDE - whole.z) < wide:
			out.append_array(_street(k, true, false))
	return out


func _street(k: int, east: bool, avenue: bool) -> Array[Lane]:
	var key := Vector3i(k, int(east), int(avenue))
	if not _known.has(key):
		if _known.size() > 400:
			_known.clear()
		_known[key] = lay(k, east, avenue)
	return _known[key]


## Lays out the lanes of the street at chunk `k`. Safe from any thread.
func lay(k: int, east: bool, avenue: bool) -> Array[Lane]:
	var key := Vector3i(k, int(east), int(avenue))
	var out: Array[Lane] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_land.dice, key, 31])
	var add := func(aside: float, up: float, speed: float, apart: float, full: int) -> Lane:
		var lane := Lane.new()
		lane.id = hash([key, out.size()])
		lane.east = east
		lane.avenue = avenue
		lane.line = (k + (0.5 if avenue else 0.0)) * Station.SIDE
		lane.aside = aside
		lane.up = up
		lane.speed = speed
		lane.apart = apart
		lane.full = full
		out.append(lane)
		return lane
	if avenue: # everyone keeps to the right
		for lane in LANES:
			for side: float in [-1.0, 1.0]:
				add.call(side * lane.x, lane.y, side * (-1.0 if not east else 1.0) * rng.randf_range(44, 66), rng.randf_range(100, 125), 62)
	else:
		var heights := (ACROSS if east else ALONG).duplicate()
		if east and posmod(k, _land.cross_every) == 4:
			heights = [48.0, 150.0, 185.0]
			var train: Lane = add.call(0.0, RAIL + THICK[TRAIN], (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(95, 120), 760.0, 82)
			train.rail = true
		for n in 2:
			var up: float = heights.pop_at(rng.randi() % heights.size())
			for side: float in [-1.0, 1.0]:
				add.call(side * STREET, up, side * (-1.0 if not east else 1.0) * rng.randf_range(42, 68), rng.randf_range(78, 120), 66)
	return out


## A place on a lane, `along` metres from the middle of the world.
func spot(lane: Lane, along: float) -> Vector3:
	if not lane.east:
		return Vector3(lane.line + _land.bend(along) + lane.aside / _land._square(along), lane.up, along)
	var up := lane.up
	if lane.avenue:
		var u := along - _land.bend(lane.line)
		up += LIFT * (1.0 - smoothstep(170.0, 330.0, absf(u - Station.nearest_trench(u))))
	return Vector3(along, up, lane.line + lane.aside)


## All cars of a lane between two places along it.
func cars(lane: Lane, from: float, to: float, time: float) -> Array[Car]:
	var out: Array[Car] = []
	var gone := lane.speed * time
	for k in range(floori((from - gone) / lane.apart), ceili((to - gone) / lane.apart) + 1):
		var roll := hash(Vector2i(lane.id, k))
		if roll % 100 >= lane.full:
			continue
		var along := (k + 0.32 * (((roll >> 8) & 255) / 255.0 - 0.5)) * lane.apart + gone
		if along < from or along > to:
			continue
		var car := Car.new()
		car.id = Vector3i(lane.id & 0x7fffffff, k, 1)
		car.kind = TRAIN if lane.rail else [COUPE, COUPE, COUPE, CAB, CAB, VAN, VAN, BUS][(roll >> 16) & 7]
		car.at = spot(lane, along)
		var ahead := signf(lane.speed) * 6.0
		car.way = (spot(lane, along + ahead) - car.at).normalized()
		car.speed = absf(lane.speed)
		car.tone = Color("f2b632") if car.kind == CAB else PAINT[(roll >> 19) & 7]
		out.append(car)
	return out


## Everything on the move closer than `reach` to a place.
func around(whole: Vector3, reach: float, time: float) -> Array[Car]:
	var out: Array[Car] = []
	for lane in lanes_near(whole, reach):
		var middle := whole.x if lane.east else whole.z
		out.append_array(cars(lane, middle - reach, middle + reach, time))
	return out
