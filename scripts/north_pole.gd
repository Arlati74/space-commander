class_name NorthPole
extends Surface
## Snowy canyons around Santa's workshop. Some stretches are full of toys and elves, others belong
## to the bears and walruses, and now and then the way leads right through the workshop: a hall
## built from wall to wall, with belts along both sides and machines that mind nobody.
## Santa comes by as well, see Yule.

const HALL := 0.21 ## noise above this is built over
const EAVES := 126.0 ## metres from the floor of the hall to the top of its walls
const RIDGE := 172.0 ## and to the ridge of its roof
const DOOR := 118.0 ## and to the top of its doors

var _halls := FastNoiseLite.new()
var _works := FastNoiseLite.new()
var _built := {} ## chunk -> its piece of the workshop: it never moves, so drawing and flying share it
var _ways := {} ## chunk -> its places on the way
var _lock := Mutex.new()


func _init(seed_value := 1, on := "northpole") -> void:
	for pair: Array in [[_halls, "halls", 3300.0], [_works, "works", 3000.0]]:
		pair[0].seed = hash([seed_value, pair[1]]) % 100000
		pair[0].frequency = 1.0 / pair[2]
		pair[0].noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		pair[0].fractal_type = FastNoiseLite.FRACTAL_NONE
	super(seed_value, on)
	trims = true


## The canyons wind a little more than elsewhere.
func _tune() -> void:
	_paths.fractal_type = FastNoiseLite.FRACTAL_FBM
	_paths.fractal_octaves = 2
	_paths.fractal_lacunarity = 3.6
	_paths.fractal_gain = 0.02


## Do the elves work here, or is it still wild?
func settled(x: float, z: float) -> bool:
	return _works.get_noise_2d(x, z) > -0.08


## Is the way inside the workshop here? For a place on the way.
func indoors(x: float, z: float) -> bool:
	return _halls.get_noise_2d(x, z) > HALL and absf(_width.get_noise_2d(x, z)) < 0.36 and _to_middle(_forks, x, z) > 380.0


## Half the width of the hall, between its walls.
func hall_at(x: float, z: float) -> float:
	return minf(floor_at(x, z), 112.0) + 4.0


## Slopes give way where the workshop stands.
func height(x: float, z: float) -> float:
	var y := super(x, z)
	if y < 12.0 or y > 320.0 or _halls.get_noise_2d(x, z) < HALL - 0.03:
		return y
	var low := hall_floor(x, z) - 6.0
	if y < low:
		return y
	var d := _to_middle(_paths, x, z)
	var half := hall_at(x, z)
	if d > half + 66.0 or absf(_width.get_noise_2d(x, z)) > 0.42 or _to_middle(_forks, x, z) < 300.0:
		return y
	return lerpf(low, y, smoothstep(half + 26.0, half + 66.0, d))


func shade(x: float, z: float) -> float:
	if not indoors(x, z):
		return 1.0
	return 1.0 - 0.3 * smoothstep(_floor * 1.1, _floor * 0.8, _to_middle(_paths, x, z))


func in_tunnel(at: Vector3) -> bool:
	var whole := at + shift()
	return whole.y < EAVES + 14.0 and indoors(whole.x, whole.z)


func dive_pays_after() -> float:
	return 350.0


func dive_kind() -> String:
	return "workshop"


func _kinds_for(site: Features.Site) -> Dictionary:
	if site.room <= 0.0:
		return shape.open
	if _indoors_around(Vector2(site.at.x, site.at.z), 0.0):
		return shape.hall if _indoors_around(Vector2(site.at.x, site.at.z), 190.0) == 5 else {}
	return shape.canyon if settled(site.at.x, site.at.z) else shape.gorge


## Nothing stands half in a wall of the workshop.
func _feature(chunk: Vector2i) -> Obstacle:
	var spot := _middle(middle_of(chunk))
	if _in_main_canyon(chunk, spot):
		var inside := _indoors_around(spot, 120.0)
		if inside > 0 and inside < 5:
			return null
	return super(chunk)


## How many of five places along the way are inside, up to so many metres off.
func _indoors_around(spot: Vector2, far: float) -> int:
	var along := _slope(spot).normalized().orthogonal()
	var count := 0
	for n in 5:
		var p := _middle(spot + along * far * (n - 2) * 0.5) if n != 2 else spot
		count += int(indoors(p.x, p.y))
	return count


## Rock spires have no place here.
func _spires(_chunk: Vector2i) -> Array[Obstacle]:
	return []


func obstacles(chunk: Vector2i) -> Array[Obstacle]:
	var out: Array[Obstacle] = []
	out.append_array(super(chunk))
	out.append_array(_workshop(chunk))
	return out


## The workshop goes from each place on the way to the next, so its walls and belts join up.
func _workshop(chunk: Vector2i) -> Array[Obstacle]:
	_lock.lock()
	var known: Variant = _built.get(chunk)
	_lock.unlock()
	if known != null:
		return known
	var out: Array[Obstacle] = []
	var middle := middle_of(chunk)
	if _halls.get_noise_2d(middle.x, middle.y) > HALL - 0.4:
		var parts: Array[Solid] = []
		var from := Vector3.INF
		for p in _way_through(chunk):
			var here := indoors(p.x, p.y)
			var q := _next(chunk, p)
			if q == Vector2.INF:
				continue
			var there := indoors(q.x, q.y)
			if not here and not there:
				continue
			if from == Vector3.INF:
				from = Vector3(p.x, height(p.x, p.y), p.y)
			if here and there:
				NorthPoleWorks.hall(parts, self, p, q, from)
			else: # a front, looking out
				NorthPoleWorks.front(parts, self, p if here else q, (q - p).normalized() * (1.0 if here else -1.0), from)
		if parts:
			out.append(Features.finish("workshop", from, parts))
	_lock.lock()
	if _built.size() > 500:
		_built.clear()
	_built[chunk] = out
	_lock.unlock()
	return out


func _way_through(chunk: Vector2i) -> Array[Vector2]:
	_lock.lock()
	var known: Variant = _ways.get(chunk)
	_lock.unlock()
	if known != null:
		return known
	var out := _along_the_way(chunk)
	_lock.lock()
	if _ways.size() > 900:
		_ways.clear()
	_ways[chunk] = out
	_lock.unlock()
	return out


## The place on the way that comes after this one, always in the same direction.
func _next(chunk: Vector2i, p: Vector2) -> Vector2:
	var along := _slope(p).normalized().orthogonal()
	var best := Vector2.INF
	var least := 110.0
	for x in range(-1, 2):
		for z in range(-1, 2):
			for q in _way_through(chunk + Vector2i(x, z)):
				var off := q - p
				var far := off.length()
				if far < least and off.dot(along) > far * 0.6 and off.dot(along) > 1.0:
					least = far
					best = q
	return best


## Height of the hall's floor at a place on the way.
func hall_floor(x: float, z: float) -> float:
	return _hills.get_noise_2d(x, z) * 25.0 + 3.0


## Flights begin outside, with some way to go before the doors.
func _starts_well(spot: Vector2) -> bool:
	return super(spot) and _indoors_around(spot, 500.0) == 0
