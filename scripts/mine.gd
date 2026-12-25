class_name Mine
extends Surface
## A green moon that is being dug to pieces. Its canyons, with rivers of glowing ore in them, are
## either full of machines or still wild. Where a shaft has been sunk the way dives down past a
## drill and on through a crystal tunnel. On the plains lie craters and pits dug in steps.
## Something lives under the canyon floor, see Perils.

const DIP := 130.0 ## metres a canyon sinks by on its way into a shaft
const SINKS := Vector2(0.12, 0.44) ## noise where that begins and ends
const ROOF := 0.36 ## and where the tunnel begins
const PIT_STEPS := 5.0
const CELLS := 12 ## a chunk is searched for its piece of the way in so many squares each way

var held := false ## the ship is in the grip of the maw: nothing else can hit it
var _shafts := FastNoiseLite.new()
var _works := FastNoiseLite.new()
var _dug := {} ## chunk -> its piece of tunnel: it never moves, so drawing and flying share it
var _lock := Mutex.new()


func _init(seed_value := 1, on := "jademoon") -> void:
	for pair: Array in [[_shafts, "shafts", 4000.0], [_works, "works", 3300.0]]:
		pair[0].seed = hash([seed_value, pair[1]]) % 100000
		pair[0].frequency = 1.0 / pair[2]
		pair[0].noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		pair[0].fractal_type = FastNoiseLite.FRACTAL_NONE
	super(seed_value, on)


## The canyons wind a little more than elsewhere.
func _tune() -> void:
	_paths.fractal_type = FastNoiseLite.FRACTAL_FBM
	_paths.fractal_octaves = 2
	_paths.fractal_lacunarity = 3.6
	_paths.fractal_gain = 0.02


## Metres the canyon floor has been sunk by here.
func sunk(x: float, z: float) -> float:
	return DIP * smoothstep(SINKS.x, SINKS.y, _shafts.get_noise_2d(x, z))


## Are there machines here, or is it still wild?
func worked(x: float, z: float) -> bool:
	return _works.get_noise_2d(x, z) > -0.14


func height(x: float, z: float) -> float:
	var y := super(x, z)
	if y < 225.0:
		y -= sunk(x, z) * (1.0 - smoothstep(40.0, 225.0, y))
	return y


## Craters, and pits that were dug in steps with a pool of ore at the bottom.
func _alone(x: float, z: float, px: float, pz: float, far: float, roll: int, d: float, y: float, hill: float, rough: float) -> float:
	var size := (roll & 1023) / 1023.0
	var other := ((roll >> 30) & 1023) / 1023.0
	var wide := lerpf(150.0, 400.0, size)
	var t := far / wide + rough * 0.05
	if t > 1.35:
		return y + hill
	var keep := smoothstep(_rim - 30.0, _rim + 150.0, d)
	if other < 0.45: # a pit
		var base := _pit_base(x - px, z - pz, wide)
		if base > 0.0:
			var stair := clampf((1.0 - t) * 1.35, 0.0, 1.0) * PIT_STEPS
			stair = (floorf(stair) + smoothstep(0.0, 0.42, stair - floorf(stair))) / PIT_STEPS
			return lerpf(y + hill, base, smoothstep(1.35, 1.0, t)) - _pit_deep(wide) * stair
	var lip := maxf(1.0 - absf(t - 1.0) * 3.2, 0.0)
	var bowl := 1.0 - smoothstep(0.35, 1.0, t)
	return y + hill * lerpf(1.0, smoothstep(0.6, 1.35, t), keep) + keep * wide * (0.13 * lip * lip - 0.24 * bowl)


## Height of the plain around a pit, or 0 where a canyon is too close for one.
func _pit_base(mx: float, mz: float, wide: float) -> float:
	if _shafts.get_noise_2d(mx, mz) > SINKS.x - 0.2 or minf(_to_middle(_paths, mx, mz), _to_middle(_forks, mx, mz)) < _rim + wide * 1.35:
		return 0.0
	return DEPTH + _hills.get_noise_2d(mx, mz) * 90.0


static func _pit_deep(wide: float) -> float:
	return wide * 0.42


func water(x: float, z: float, ground_there: float) -> float:
	var level := super(x, z, ground_there)
	if level != DRY:
		return level - sunk(x, z)
	if ground_there < 60.0:
		return DRY
	var cx := floori(x / _lone_cell)
	var cz := floori(z / _lone_cell)
	var roll := _roll(cx, cz)
	if ((roll >> 30) & 1023) / 1023.0 >= 0.45:
		return DRY
	var mx := cx * _lone_cell + _lone_most + ((roll >> 10) & 1023) * _lone_step
	var mz := cz * _lone_cell + _lone_most + ((roll >> 20) & 1023) * _lone_step
	var wide := lerpf(150.0, 400.0, (roll & 1023) / 1023.0)
	if Vector2(x - mx, z - mz).length() > wide * 0.5:
		return DRY
	var base := _pit_base(mx, mz, wide)
	return base - _pit_deep(wide) + 7.0 if base > 0.0 else DRY


## On the little map a sunken canyon is no wider than others.
func is_floor(x: float, z: float) -> bool:
	return super.height(x + origin.x * CELL, z + origin.y * CELL) < 95.0


## What the maw holds hits nothing on its way down.
func collide(ship: FlightModel, dt := STEP) -> float:
	return 0.0 if held else super(ship, dt)


func _kinds_for(site: Features.Site) -> Dictionary:
	if site.room <= 0.0:
		return shape.open
	if shape.shaft and sunk(site.at.x, site.at.z) > DIP * 0.35: # on the way down into a shaft
		return shape.shaft
	return shape.canyon if worked(site.at.x, site.at.z) else shape.gorge


# Tunnels ------------------------------------------------------------------------------------------

## 1 under a roof of rock, 0 in the open, and between them by its ends. For a place on the way.
func roofed(x: float, z: float) -> float:
	var under := smoothstep(ROOF, ROOF + 0.03, _shafts.get_noise_2d(x, z))
	if under <= 0.0 or absf(_width.get_noise_2d(x, z)) > 0.42 or _to_middle(_forks, x, z) < 330.0:
		return 0.0
	return under


func shade(x: float, z: float) -> float:
	var under := roofed(x, z)
	return 1.0 - 0.25 * under * smoothstep(_floor * 2.6, _floor * 1.9, _to_middle(_paths, x, z)) if under > 0.0 else 1.0


func in_tunnel(at: Vector3) -> bool:
	var whole := at + shift()
	return whole.y < 60.0 and roofed(whole.x, whole.z) > 0.5


func dive_pays_after() -> float:
	return 350.0


func obstacles(chunk: Vector2i) -> Array[Obstacle]:
	var out: Array[Obstacle] = []
	out.append_array(super(chunk))
	out.append_array(_tunnel(chunk))
	return out


## Nothing is built where rock hangs over the way.
func _feature(chunk: Vector2i) -> Obstacle:
	if _covered(chunk, 190.0):
		return null
	return super(chunk)


func _spires(chunk: Vector2i) -> Array[Obstacle]:
	if _covered(chunk, 480.0):
		return []
	return super(chunk)


func _covered(chunk: Vector2i, around: float) -> bool:
	var spot := _middle(middle_of(chunk))
	if _shafts.get_noise_2d(spot.x, spot.y) < ROOF - 0.35:
		return false
	var along := _slope(spot).normalized().orthogonal()
	for far: float in [0.0, around, -around, around * 0.5, -around * 0.5]:
		var p := spot + along * far
		if roofed(p.x, p.y) > 0.0:
			return true
	return false


func _tunnel(chunk: Vector2i) -> Array[Obstacle]:
	_lock.lock()
	var known: Variant = _dug.get(chunk)
	_lock.unlock()
	if known != null:
		return known
	var out: Array[Obstacle] = []
	var middle := middle_of(chunk)
	if _shafts.get_noise_2d(middle.x, middle.y) > ROOF - 0.4:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([dice, chunk.x, chunk.y, 43])
		var parts: Array[Solid] = []
		var from := Vector3.INF
		for p in _along_the_way(chunk):
			if roofed(p.x, p.y) > 0.0:
				if from == Vector3.INF:
					from = Vector3(p.x, height(p.x, p.y), p.y)
				var across := _slope(p).normalized()
				MineWorks.tunnel(parts, self, p, Vector3(across.x, 0, across.y), from, rng)
		if parts:
			out.append(Features.finish("tunnel", from, parts))
	_lock.lock()
	if _dug.size() > 500:
		_dug.clear()
	_dug[chunk] = out
	_lock.unlock()
	return out


## Places on the middle line of the main canyon, some 40 m apart: each belongs to one chunk.
func _along_the_way(chunk: Vector2i) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var wide := CHUNK * CELL / CELLS
	for x in CELLS:
		for z in CELLS:
			var low := (Vector2(chunk) * CELLS + Vector2(x, z)) * wide
			var p := low + Vector2(wide, wide) * 0.5
			if absf(_paths.get_noise_2d(p.x, p.y)) > 0.05:
				continue
			p = _middle(p)
			if p.x < low.x or p.y < low.y or p.x >= low.x + wide or p.y >= low.y + wide or absf(_paths.get_noise_2d(p.x, p.y)) > 0.005:
				continue
			if not out.any(func(o: Vector2) -> bool: return o.distance_squared_to(p) < 576.0):
				out.append(p)
	return out


## Flights begin in the open air, not in a shaft.
func _starts_well(spot: Vector2) -> bool:
	return super(spot) and sunk(spot.x, spot.y) < 10.0
