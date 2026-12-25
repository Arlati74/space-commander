class_name Traffic
extends RefCounted
## The traffic of the megacity. It keeps to lanes that run on for ever, and where everything
## is follows from the time alone, so nothing has to be stored or sent.
##
## Along the avenues that pilots follow, space buses fly their way, slower than any ship. Each
## of their two lanes takes the way past an obstacle that WAYS gives for its kind. Small cars stay high
## above, where nobody has to look out for them. Every lane there has a height of its own, so no two streams meet.

const WAYS := { ## how far aside, to both sides, and how high the buses pass each kind of obstacle
	"": Vector2(40, 70), "sunburst": Vector2(35, 48), "clock": Vector2(58, 40), "hoops": Vector2(76, 36), "rotary": Vector2(72, 68),
	"blades": Vector2(42, 118), "skyways": Vector2(38, 115), "airships": Vector2(34, 105), "wheel": Vector2(60, 72), "cranes": Vector2(36, 114),
	"robot": Vector2(74, 72), "rockets": Vector2(72, 78), "atoms": Vector2(36, 40), "lifts": Vector2(37, 86), "saucers": Vector2(34, 84),
	"galleria": Vector2(30, 58), "wreckers": Vector2(38, 52), "screens": Vector2(80, 56), "revolver": Vector2(36, 142), "expresses": Vector2(40, 121)}
const TURN := 110.0 ## metres before and after the end of a chunk in which they change from one way to the next
const UNDER := 46.0 ## how high they pass the railway: below it
const OVER := 126.0 ## or above
const FREE_BEHIND := 850.0 ## metres around a start without buses
const FREE_AHEAD := 260.0
const ACROSS: Array[float] = [305.0, 335.0, 365.0, 395.0] ## heights of the lanes over streets that run east
const ALONG: Array[float] = [320.0, 350.0, 380.0, 410.0] ## and over those that run north
const RAIL := 82.0 ## top of the train's track
const STREET := 14.0 ## metres from the middle of a street to its lanes
enum {COUPE, CAB, VAN, BUS, TRAIN, LINER}
const LONG := [15.0, 16.0, 19.0, 32.0, 150.0, 66.0] ## metres
const THICK := [3.4, 3.4, 4.2, 5.0, 6.0, 8.5] ## radius
const LIVERY: Array[Color] = [Color("ff8a2b"), Color("ffc93c"), Color("35d6c4"), Color("ff5a7a")] ## of the buses: easy to see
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
	if avenue:
		if not east: # all go one way, and those who fly low start that way too
			for side: float in [-1.0, 1.0]:
				add.call(side, 0.0, rng.randf_range(95, 120), rng.randf_range(1080, 1240), 88)
	else:
		var heights := (ACROSS if east else ALONG).duplicate()
		if east and posmod(k, _land.cross_every) == 4:
			heights.pop_front()
			var train: Lane = add.call(0.0, RAIL + THICK[TRAIN], (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(62, 78), 900.0, 82)
			train.rail = true
		for n in 2:
			var up: float = heights.pop_at(rng.randi() % heights.size())
			for side: float in [-1.0, 1.0]:
				add.call(side * STREET, up, side * (-1.0 if not east else 1.0) * rng.randf_range(42, 68), rng.randf_range(78, 120), 66)
	return out


## A place on a lane, `along` metres from the middle of the world.
func spot(lane: Lane, along: float) -> Vector3:
	if lane.avenue:
		var way := _way(floori(lane.line / Station.SIDE), along)
		return Vector3(lane.line + _land.bend(along) + lane.aside * way.x / _land._square(along), way.y, along)
	if not lane.east:
		return Vector3(lane.line + _land.bend(along) + lane.aside / _land._square(along), lane.up, along)
	return Vector3(along, lane.up, lane.line + lane.aside)


## How far aside and how high the buses are in the avenue of a column of chunks.
func _way(column: int, along: float) -> Vector2:
	var row := floori(along / Station.SIDE)
	var into := along - row * Station.SIDE
	var here: Vector2 = WAYS[_land.feature_kind(Vector2i(column, row))]
	var late := into > Station.SIDE * 0.5
	var off := Station.SIDE - into if late else into
	if off >= TURN:
		return here
	var other: Vector2 = WAYS[_land.feature_kind(Vector2i(column, row + 1 if late else row - 1))]
	var edge := (here + other) * 0.5
	if posmod(row + int(late), _land.cross_every) == 4: # the railway crosses there
		edge.y = UNDER if edge.y < 86.0 else OVER
	return edge.lerp(here, smoothstep(0.0, 1.0, off / TURN))


## All cars of a lane between two places along it.
func cars(lane: Lane, from: float, to: float, time: float) -> Array[Car]:
	var out: Array[Car] = []
	var gone := lane.speed * time
	var start := _land.start
	for k in range(floori((from - gone) / lane.apart), ceili((to - gone) / lane.apart) + 1):
		var roll := hash(Vector2i(lane.id, k))
		if roll % 100 >= lane.full:
			continue
		var along := (k + 0.32 * (((roll >> 8) & 255) / 255.0 - 0.5)) * lane.apart + gone
		if along < from or along > to:
			continue
		if lane.avenue and floorf(lane.line / Station.SIDE) == start.x:
			var then := along - lane.speed * (time - start.z) - start.y
			if then > -FREE_BEHIND and then < FREE_AHEAD:
				continue
		var car := Car.new()
		car.id = Vector3i(lane.id & 0x7fffffff, k, 1)
		car.kind = TRAIN if lane.rail else LINER if lane.avenue else [COUPE, COUPE, COUPE, CAB, CAB, VAN, VAN, BUS][(roll >> 16) & 7]
		car.at = spot(lane, along)
		var ahead := (spot(lane, along + signf(lane.speed) * 6.0) - car.at) / 6.0
		car.way = ahead.normalized()
		car.speed = absf(lane.speed) * ahead.length()
		car.tone = LIVERY[(roll >> 19) & 3] if car.kind == LINER else Color("f2b632") if car.kind == CAB else PAINT[(roll >> 19) & 7]
		out.append(car)
	return out


## Everything on the move closer than `reach` to a place.
func around(whole: Vector3, reach: float, time: float) -> Array[Car]:
	var out: Array[Car] = []
	for lane in lanes_near(whole, reach):
		var middle := whole.x if lane.east else whole.z
		out.append_array(cars(lane, middle - reach, middle + reach, time))
	return out
