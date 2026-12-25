class_name Cretaceous
extends Surface
## River valleys in the last days of the dinosaurs. Now and then a valley opens into a wide,
## shallow sea; streams of lava run down the volcanoes on the plains. An asteroid comes down
## far away every few minutes, see Impact.

const SEA := -6.0 ## height of its water
const SHALLOW := 6.0 ## metres of water in most of it
const STREAM := 34.0 ## half the width of a lava stream's bed
const STREAM_DEEP := 13.0
const STREAMS := 3 ## on each volcano

var impact := Impact.new() ## for the ship flown here; the AIs' copies never use theirs
var _seas := FastNoiseLite.new()


func _init(seed_value := 1, on := "cretaceous") -> void:
	_seas.seed = hash([seed_value, "seas"]) % 100000
	_seas.frequency = 1.0 / 9500.0
	_seas.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_seas.fractal_type = FastNoiseLite.FRACTAL_NONE
	super(seed_value, on)


## 0 on land, 1 out at sea, and between them along the shore.
func sea(x: float, z: float) -> float:
	return smoothstep(0.30, 0.44, _seas.get_noise_2d(x, z))


func height(x: float, z: float) -> float:
	var out := sea(x, z)
	if out <= 0.0:
		return super(x, z)
	var rough := _rough.get_noise_2d(x, z)
	# Sandbanks and low islands
	var bank := smoothstep(0.30, 0.62, _gully.get_noise_2d(x * 1.7 + 3000.0, z * 1.7)) * 26.0
	var bed := SEA - SHALLOW + rough * 3.0 + bank + (_rough.get_noise_2d(x * 3.1, z * 3.1) * 1.2 if detailed else 0.0)
	if out >= 1.0:
		return bed
	return lerpf(super(x, z), bed, out)


func _alone(x: float, z: float, px: float, pz: float, far: float, roll: int, d: float, y: float, hill: float, rough: float) -> float:
	y = super(x, z, px, pz, far, roll, d, y, hill, rough)
	if far < 900.0 and d > _rim + 390.0:
		y -= _stream(px, pz, far, roll)
	return y


## How deep the bed of a lava stream is cut here, measured from the middle of its volcano.
func _stream(px: float, pz: float, far: float, roll: int) -> float:
	var size := lerpf(420.0, 820.0, (roll & 1023) / 1023.0)
	var pit := _pit(((roll >> 30) & 1023) / 1023.0)
	var t := far / size
	if pit.x > 0.5 or t < pit.x * 0.8 or t > 1.02:
		return 0.0
	var turn := atan2(pz, px)
	var bend := sin(far * 0.011 + (roll & 255)) * 30.0
	var least := INF
	for n in STREAMS:
		least = minf(least, absf(angle_difference(turn, TAU * n / STREAMS + (roll >> 20 & 1023) * 0.006) * far - bend))
	return STREAM_DEEP * (1.0 - smoothstep(STREAM * 0.45, STREAM * 1.3, least)) * smoothstep(1.02, 0.92, t)


func water(x: float, z: float, ground_there: float) -> float:
	var out := sea(x, z)
	if out > 0.0 and ground_there < 60.0:
		return lerpf(_hills.get_noise_2d(x, z) * 25.0 + SEA, SEA, out)
	var level := super(x, z, ground_there)
	if level != DRY or ground_there < DEPTH * 0.5 or out > 0.0:
		return level
	var cx := floori(x / _lone_cell)
	var cz := floori(z / _lone_cell)
	var roll := _roll(cx, cz)
	var px := x - cx * _lone_cell - _lone_most - ((roll >> 10) & 1023) * _lone_step
	var pz := z - cz * _lone_cell - _lone_most - ((roll >> 20) & 1023) * _lone_step
	var far := sqrt(px * px + pz * pz)
	if far > 900.0 or minf(_to_middle(_paths, x, z), _to_middle(_forks, x, z)) < _rim + 390.0:
		return DRY
	# The surface of the lava lies in its bed and dips under the ground beside it
	return ground_there + _stream(px, pz, far, roll) - 5.0


func _kinds_for(site: Features.Site) -> Dictionary:
	if sea(site.at.x, site.at.z) < 0.85:
		return super(site)
	var valley := site.room > 0.0
	site.room = 0.0 # nothing to reach on either side
	return shape.sea if valley else shape.sea_open


## The volcanoes with a high rim whose middle is in this chunk: where the smoke comes from.
func vent(chunk: Vector2i) -> Vector3:
	var middle := middle_of(chunk)
	var cx := floori(middle.x / _lone_cell)
	var cz := floori(middle.y / _lone_cell)
	var roll := _roll(cx, cz)
	var spot := Vector2(cx * _lone_cell + _lone_most + ((roll >> 10) & 1023) * _lone_step, cz * _lone_cell + _lone_most + ((roll >> 20) & 1023) * _lone_step)
	if not Rect2(Vector2(chunk) * CHUNK * CELL, Vector2.ONE * CHUNK * CELL).has_point(spot) or sea(spot.x, spot.y) > 0.0:
		return Vector3.INF
	var pit := _pit(((roll >> 30) & 1023) / 1023.0)
	if pit.x > 0.5 or minf(_to_middle(_paths, spot.x, spot.y), _to_middle(_forks, spot.x, spot.y)) < _rim + 390.0:
		return Vector3.INF
	return Vector3(spot.x, height(spot.x, spot.y), spot.y)


func in_canyon(at: Vector3) -> bool:
	var whole := at + shift()
	return super(at) and sea(whole.x, whole.z) < 0.6


## Is there water right under a place?
func over_water(at: Vector3) -> bool:
	var g := ground(at.x, at.z).w
	return g < 60.0 and water(at.x + shift().x, at.z + shift().z, g) > g


func _starts_well(spot: Vector2) -> bool:
	return super(spot) and sea(spot.x, spot.y) <= 0.0


## Water boiling out of a vent throws a ship up. Returns whether one has it.
func geyser_under(at: Vector3) -> bool:
	for o in near(at):
		if o.kind != "geysers":
			continue
		var place := at - (o.at - shift())
		for part in o.parts:
			if part.lifts:
				var low := part.motion.pose(Solid.clock) * part.a
				var high := part.motion.pose(Solid.clock) * part.b
				if place.y > 0.0 and place.y < high.y + 10.0 and Vector2(place.x - low.x, place.z - low.z).length() < 30.0:
					return true
	return false
