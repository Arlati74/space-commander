class_name Surface
extends Arena
## Endless ground for low flying: winding canyons through high plains and mountain
## ranges, with rock spires and natural bridges here and there. Canyons widen and tighten,
## side channels loop around buttes, and gullies cut the walls. Each planet has something
## of its own standing or lying on the plains (`lone`). Everything follows from the seed and
## the place, so no part of it has to be stored. Reading it is safe from threads.
##
## The game's numbers lose precision far from zero, so the world is moved back
## under the ship now and then. `origin` counts the cells moved so far.

const CELL := 24.0 ## metres between ground points
const CHUNK := 20 ## cells along the side of a chunk
const DEPTH := 250.0 ## of the canyons below the plain
const CRASH := 65.0 ## m/s straight into the ground that destroys the ship
const RIVER := 27.0 ## half the width of the river bed, and how deep it is cut
const RIVER_DEEP := 13.0
const DRY := -1e6 ## what `water` says where there is none
enum {TABLE, TOWER, CONE, LAKE} ## what `lone` can be
const CEILING := 1700.0 ## above the plain; the air gets too thin beyond
const SPEED_UP := 2.1 ## how much faster ships are here than in space
const PUSH_UP := 4.6 ## and how much stronger their thrusters
const GRAVITY := 30.0 ## m/s^2; well above Earth's 9.8, or nobody would notice at these speeds
const CELLS := 12 ## a chunk is searched for its piece of the way in so many squares each way
const APART := 330.0 ## from one of the Features in a canyon to the next, at least

class Obstacle:
	var at: Vector3 ## foot, in whole-world metres
	var height: float
	var radius: float ## at the foot of a spire; 0 for a bridge
	var basis := Basis.IDENTITY ## bridge: X runs across the canyon
	var half: Vector3 ## bridge
	var kind := "" ## what Features made; empty for a plain spire or bridge
	var parts: Array[Solid] = [] ## what is solid, relative to `at`
	var reach := 0.0 ## radius around `at` that holds all parts
	var id := Vector3i.ZERO ## of something that travels, and so has no foot to know it by
	var alarm: Solid.Alarm ## what sets it off, if something does

var origin := Vector2i.ZERO
var dice := 1
var detailed := false ## finer ground, for the realistic style
var spacing := CELL ## metres between the points the ground is made of
var planet: String
var trims := false ## are small parts left out far away?
var shape: Dictionary ## from Planets
var _floor: float
var _wall: float
var _peaks: float
var _paths := FastNoiseLite.new() ## canyons run where this is zero
var _forks := FastNoiseLite.new() ## a second, sparser set crossing the first
var _hills := FastNoiseLite.new()
var _rough := FastNoiseLite.new()
var _ranges := FastNoiseLite.new() ## where the mountains are
var _ridges := FastNoiseLite.new()
var _width := FastNoiseLite.new() ## where canyons widen, tighten and split
var _gully := FastNoiseLite.new() ## gullies run where this is zero; also bends the river
var _narrow: float ## share of the usual floor that is left in the tightest places
var _gullies: float
var _river: bool
var _wet: bool
var _lone: int
var _lone_cell: float
var _lone_most: float ## how far from its middle the largest one reaches
var _lone_step: float ## a 1023rd of how much its middle can move about in its square
var _lone_dice: int
var _rim: float ## metres from the middle of a canyon to where its usual walls end
var _bays: float ## and to where side channels no longer hold back the mountains
var _dunes: float
var _steps: float
var _edge: float ## noise above this is mountain country
var _sharp: float
var _cracks: float
var _near := {} ## chunk -> obstacles, for collisions


func _init(seed_value := 1, on := "mesa") -> void:
	super("surface")
	dice = seed_value
	planet = on
	shape = Planets.ALL[on]
	_floor = shape.floor
	_wall = shape.wall
	_peaks = shape.peaks
	_narrow = maxf(0.7, 80.0 / _floor)
	_gullies = shape.gullies
	_river = shape.river
	_wet = shape.has("water")
	_lone = ["table", "tower", "cone", "lake"].find(shape.lone)
	_lone_cell = shape.lone_cell
	_lone_most = [546.0, 124.0, 900.0, 608.0][_lone]
	_lone_step = (_lone_cell - _lone_most * 2.0) / 1023.0
	_lone_dice = dice * 83492791
	_rim = _floor + _wall * 1.6
	_bays = _floor * 1.5 + _wall + 386.0 + (_wall * 1.6 + 520.0) * 75.0 / _wall
	_dunes = shape.get("dunes", 0.0)
	_edge = 0.7 - shape.ranges * 1.4
	_sharp = shape.sharp
	_steps = shape.get("steps", 0.0)
	_cracks = shape.get("cracks", 0.0)
	for pair: Array in [[_width, 1.0 / 3700.0], [_gully, 1.0 / 1000.0], [_paths, 1.0 / 5600.0], [_forks, 1.0 / 8600.0], [_hills, 1.0 / 1500.0], [_rough, 1.0 / 130.0], [_ranges, 1.0 / 7500.0], [_ridges, 1.0 / 2400.0]]:
		pair[0].seed = hash([seed_value, pair[1]]) % 100000
		pair[0].frequency = pair[1]
		pair[0].noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		pair[0].fractal_type = FastNoiseLite.FRACTAL_NONE
	_hills.fractal_type = FastNoiseLite.FRACTAL_FBM
	_hills.fractal_octaves = 2
	_ridges.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_ridges.fractal_octaves = 3
	_ridges.fractal_gain = 0.42
	_tune()
	spawn = start_near(Vector3.ZERO)


## Last changes to the noises, for a land that has its own ways.
func _tune() -> void:
	pass


## The land of a planet, the battle station, the drowned city, the megacity, the age of dinosaurs, the mined moon or the North Pole.
static func make(seed_value: int, on := "mesa") -> Surface:
	match on:
		"station": return Station.new(seed_value, on)
		"atlantis": return Atlantis.new(seed_value, on)
		"megacity": return Megacity.new(seed_value, on)
		"cretaceous": return Cretaceous.new(seed_value, on)
		"jademoon": return Mine.new(seed_value, on)
		"frost": return Frost.new(seed_value, on)
		"northpole": return NorthPole.new(seed_value, on)
	return Surface.new(seed_value, on)


## The realistic style draws finer ground, and what is drawn must be solid.
func set_detailed(value: bool) -> void:
	detailed = value
	spacing = CELL * 0.5 if value else CELL


## A ship as it flies here: much faster, and gripping the air in turns.
static func tuned(ship_id: String) -> ShipStats:
	var s := ShipStats.by_id(ship_id)
	s.cruise_speed *= SPEED_UP
	s.boost_speed *= SPEED_UP
	s.gravity = GRAVITY
	for key: String in ["accel_forward", "accel_retro", "accel_strafe", "accel_up", "accel_down"]:
		s.set(key, s.get(key) * PUSH_UP)
	return s


# The shape of the land, in whole-world metres --------------------------------------------

## Metres to the middle of the nearest canyon in one set, about. Dividing by the
## slope of the noise keeps canyons the same width however fast it changes.
static func _to_middle(noise: FastNoiseLite, x: float, z: float) -> float:
	var here := noise.get_noise_2d(x, z)
	var slope := Vector2(noise.get_noise_2d(x + 8.0, z) - here, noise.get_noise_2d(x, z + 8.0) - here).length() / 8.0
	return absf(here) / maxf(slope, noise.frequency * 0.45)


func height(x: float, z: float) -> float:
	# As in _to_middle, but written out and with a sign, because this is asked so often
	var s := _paths.get_noise_2d(x, z)
	var sx := _paths.get_noise_2d(x + 8.0, z) - s
	var sz := _paths.get_noise_2d(x, z + 8.0) - s
	s *= 8.0 / maxf(sqrt(sx * sx + sz * sz), _paths.frequency * 3.6)
	var f := _forks.get_noise_2d(x, z)
	var least := absf(f) / (_forks.frequency * 4.8) # this noise is never steeper than 4.6
	if least > 260.0 and least > absf(s):
		f = least # the other canyon is nearer, whatever the slope here
	else:
		sx = _forks.get_noise_2d(x + 8.0, z) - f
		sz = _forks.get_noise_2d(x, z + 8.0) - f
		f *= 8.0 / maxf(sqrt(sx * sx + sz * sz), _forks.frequency * 3.6)
	var d := minf(absf(s), absf(f))
	var hills := _hills.get_noise_2d(x, z)
	var rough := _rough.get_noise_2d(x, z)
	var plain := DEPTH + hills * 90.0
	if d > _bays:
		return _top(x, z, d, plain, hills, rough)
	var wide := _width.get_noise_2d(x, z)
	# How far beyond the edge of the canyon floor
	var out := d - _floor
	var side := absf(wide)
	if side > 0.08:
		out -= _floor * smoothstep(0.08, 0.42, side) * (0.5 if wide > 0.0 else _narrow - 1.0)
	if side > 0.17:
		# A side channel leaves the canyon, runs behind a butte and comes back.
		var away := signf(wide) * smoothstep(0.17, 0.62, side) * (_floor + _wall + 268.0)
		out = minf(out, (absf(s - away) - 70.0 - 48.0 * smoothstep(0.17, 0.34, side)) * _wall / 75.0)
	d = minf(d, maxf(out, 0.0) + _floor) # mountains stand back from side channels too
	if out > _wall + 185.0:
		return _top(x, z, d, plain, hills, rough)
	var gully := _gully.get_noise_2d(x, z)
	if out > 0.0:
		var cut := 1.0 - absf(gully) * 3.0
		if cut > 0.0:
			out -= minf(out, 210.0) * 0.78 * cut * _gullies
	var rise := (out + rough * 16.0) / _wall
	if rise >= 1.0:
		return _top(x, z, d, plain, hills, rough)
	var bed := hills * 25.0 + rough * 5.0
	if _river and rise < 0.42:
		var swing := clampf(gully, -0.6, 0.6) * _floor * 0.8
		var off := minf(absf(s - swing), absf(f - swing))
		if off < RIVER * 1.4:
			bed -= RIVER_DEEP * (1.0 - smoothstep(RIVER * 0.6, RIVER * 1.4, off))
	if rise <= 0.0:
		return bed + (_rough.get_noise_2d(x * 3.1, z * 3.1) * 1.2 if detailed else 0.0)
	# Two steps with a ledge between them, as in layered rock. The ledge climbs and falls.
	var ledge := 0.5 + gully * 0.3
	var up := ledge * smoothstep(0.0, 0.42, rise) + (1.0 - ledge) * smoothstep(0.55, 1.0, rise)
	var y := lerpf(bed, _top(x, z, d, plain, hills, rough), up)
	if detailed: # ribs and gullies down the walls
		y += _rough.get_noise_2d(x * 2.7, z * 2.7) * 26.0 * up * (1.0 - up) * 4.0 + _rough.get_noise_2d(x * 3.1, z * 3.1) * 1.2
	return y


## Half the width of the main canyon's floor at a place, for what has to reach its walls.
func floor_at(x: float, z: float) -> float:
	var wide := _width.get_noise_2d(x, z)
	return _floor * (1.0 + smoothstep(0.08, 0.42, absf(wide)) * (0.5 if wide > 0.0 else _narrow - 1.0))


## Width of the slope beside that floor.
func wall_at(_x: float, _z: float) -> float:
	return _wall


## How bright a place is besides the sun: less than 1 under a roof. For drawing only.
func shade(_x: float, _z: float) -> float:
	return 1.0


## Metres to the middle of the river, which swings from side to side in the canyon.
func _to_river(to_path: float, to_fork: float, gully: float) -> float:
	var swing := clampf(gully, -0.6, 0.6) * _floor * 0.8
	return minf(absf(to_path - swing), absf(to_fork - swing))


## The land outside the canyons: plain, mountains and what stands alone.
func _top(x: float, z: float, d: float, plain: float, hills: float, rough: float) -> float:
	var y := plain + rough * 9.0
	var hill := _mountain(x, z, d)
	if _dunes > 0.0:
		var where := smoothstep(0.0, 0.3, hills) * (1.0 - minf(hill * 0.02, 1.0)) * smoothstep(_rim, _rim + 150.0, d)
		if where > 0.0:
			var wave := sin(x * 0.041 + z * 0.018 + hills * 7.0 + rough * 0.9) * 0.5 + 0.5
			y += wave * wave * _dunes * where
	if _cracks > 0.0:
		var where := smoothstep(0.02, 0.25, hills) * smoothstep(_floor + _wall + 60.0, _floor + _wall + 260.0, d) * (1.0 - minf(hill * 0.008, 1.0))
		if where > 0.0:
			y -= _cracks * where * clampf(1.6 - absf(_gully.get_noise_2d(x * 2.0, z * 2.0)) * 11.0, 0.0, 1.0)
	# Something that stands alone in this square of land, if it is near
	var cx := floori(x / _lone_cell)
	var cz := floori(z / _lone_cell)
	var roll := (cx * 73856093) ^ (cz * 19349663) ^ _lone_dice # as in _roll
	roll = (roll ^ (roll >> 31)) * 2685821657736338717
	roll ^= roll >> 29
	var px := x - cx * _lone_cell - _lone_most - ((roll >> 10) & 1023) * _lone_step
	var pz := z - cz * _lone_cell - _lone_most - ((roll >> 20) & 1023) * _lone_step
	var far := px * px + pz * pz
	if far > _lone_most * _lone_most:
		return y + hill
	return _alone(x, z, px, pz, sqrt(far), roll, d, y, hill, rough)


## Dice for a square of land: one big number, whose bits are handed out ten at a time.
func _roll(cx: int, cz: int) -> int:
	var h := (cx * 73856093) ^ (cz * 19349663) ^ _lone_dice
	h = (h ^ (h >> 31)) * 2685821657736338717
	return h ^ (h >> 29)


## Adds what stands alone on the plains to the height `y` of the plain: table
## mountains, stone towers, volcanoes or lakes. One in each square of land, well inside it.
## `px`, `pz` and `far` are measured from its middle.
func _alone(x: float, z: float, px: float, pz: float, far: float, roll: int, d: float, y: float, hill: float, rough: float) -> float:
	var size := (roll & 1023) / 1023.0
	var other := ((roll >> 30) & 1023) / 1023.0
	if _lone == TOWER:
		var inside := lerpf(26.0, 62.0, size) + rough * 9.0 - far
		if size > 0.22 and inside > -52.0:
			y += lerpf(90.0, 330.0, other) * smoothstep(-52.0, 30.0, inside) * smoothstep(_rim - 30.0, _rim + 130.0, d)
	elif _lone == TABLE:
		var inside := lerpf(120.0, 330.0, size * size) * (1.0 + 0.20 * sin(atan2(pz, px) * 2.0 + other * 6.0)) + rough * 26.0 - far
		if inside > -110.0: # a skirt of rubble, then a cliff
			y += lerpf(110.0, 330.0, other) * (0.3 * smoothstep(-110.0, 5.0, inside) + 0.7 * smoothstep(0.0, 52.0, inside)) * smoothstep(_rim - 30.0, _rim + 130.0, d)
	elif _lone == CONE:
		var t := far / lerpf(420.0, 820.0, size)
		t += t * (0.05 * sin(atan2(pz, px) * 7.0 + size * 9.0) + rough * 0.05) + 0.05
		if t < 1.0:
			var pit := _pit(other)
			var flank := 1.0 - (maxf(t, pit.x) - pit.x) / (1.0 - pit.x)
			var cone := pit.y * flank * (0.45 + 0.55 * flank) + rough * 26.0 * minf(flank * 3.0, 1.0) * (1.0 - flank)
			cone -= (pit.y - pit.z + 12.0) * (1.0 - smoothstep(pit.x * 0.55, pit.x, t)) # down to the lava
			y += cone * smoothstep(_rim - 30.0, _rim + 390.0, d)
			hill *= 1.0 - smoothstep(0.0, 0.7, flank)
	else:
		var radius := lerpf(180.0, 380.0, size)
		if far < radius * 1.6:
			var level := _lake_level(x - px, z - pz, radius)
			if level > 0.0:
				var t := _lake_shore(px, pz, radius, size, rough)
				return lerpf(level + 4.0, y + hill, smoothstep(1.0, 1.45, t)) - 18.0 * (1.0 - smoothstep(0.72, 1.0, t))
	return y + hill


## A volcano: share of its radius that is crater, height of the rim, height of the lava.
func _pit(throw: float) -> Vector3:
	if throw < 0.35: # an old, low and wide one
		return Vector3(0.55, 85.0, 12.0)
	var tall := lerpf(300.0, 640.0, (throw - 0.35) / 0.65)
	return Vector3(0.27, tall, tall - 62.0)


## Zero if there is no lake, because a canyon is too close.
func _lake_level(mx: float, mz: float, radius: float) -> float:
	if minf(_to_middle(_paths, mx, mz), _to_middle(_forks, mx, mz)) < _rim + 300.0 + radius * 1.3:
		return 0.0
	return DEPTH + _hills.get_noise_2d(mx, mz) * 90.0


## 1 at the shore, less inside: a lake is longer one way and has bays.
static func _lake_shore(x: float, z: float, radius: float, turn: float, rough: float) -> float:
	return sqrt(x * x + z * z) / radius * (1.24 + 0.16 * sin(atan2(z, x) * 2.0 + turn * 40.0) + rough * 0.13)


## How high water (or lava, or ice) stands here, for drawing, or DRY. The ground may be higher.
func water(x: float, z: float, ground_there: float) -> float:
	if not _wet:
		return DRY
	if ground_there < 60.0:
		if not _river:
			return DRY
		var to_path := _signed(_paths, x, z)
		var to_fork := _signed(_forks, x, z)
		if _to_river(to_path, to_fork, _gully.get_noise_2d(x, z)) > RIVER * 1.4 + 30.0:
			return DRY
		return _hills.get_noise_2d(x, z) * 25.0 - 6.0
	if _lone != CONE and _lone != LAKE:
		return DRY
	var cx := floori(x / _lone_cell)
	var cz := floori(z / _lone_cell)
	var roll := _roll(cx, cz)
	var mx := cx * _lone_cell + _lone_most + ((roll >> 10) & 1023) * _lone_step
	var mz := cz * _lone_cell + _lone_most + ((roll >> 20) & 1023) * _lone_step
	var far := sqrt((x - mx) * (x - mx) + (z - mz) * (z - mz))
	if far > _lone_most:
		return DRY
	var size := (roll & 1023) / 1023.0
	if _lone == LAKE:
		var radius := lerpf(180.0, 380.0, size)
		if far > radius * 1.6 or _lake_shore(x - mx, z - mz, radius, size, _rough.get_noise_2d(x, z)) > 1.2:
			return DRY
		var level := _lake_level(mx, mz, radius)
		return level if level > 0.0 else DRY
	var pit := _pit(((roll >> 30) & 1023) / 1023.0)
	var crater := lerpf(420.0, 820.0, size) * (pit.x * 0.72 - 0.04) # as far as the lava reaches
	if far > crater or minf(_to_middle(_paths, mx, mz), _to_middle(_forks, mx, mz)) < _rim + 750.0 + crater:
		return DRY
	return DEPTH + _hills.get_noise_2d(mx, mz) * 90.0 + pit.z


## Slow changes across the land, about -0.8 to 0.8: groves, meadows, stains. For drawing only.
func patches(x: float, z: float) -> float:
	return _rough.get_noise_2d(x * 0.24 + 4000.0, z * 0.24)


## 1 in the river's own bed and in patches elsewhere on the canyon floor. For drawing only.
func bed_grain(x: float, z: float, y: float) -> float:
	var cut := y - _hills.get_noise_2d(x, z) * 25.0
	return maxf(smoothstep(-3.0, -7.0, cut), smoothstep(-0.12, 0.22, _rough.get_noise_2d(x * 0.6, z * 0.6 + 700.0)) * 0.85)


static func _signed(noise: FastNoiseLite, x: float, z: float) -> float:
	return _to_middle(noise, x, z) * signf(noise.get_noise_2d(x, z))


## Metres of mountain on top of the plain. They stand back from the canyon rims.
func _mountain(x: float, z: float, to_canyon: float) -> float:
	if to_canyon <= _rim:
		return 0.0
	var back := smoothstep(_rim, _rim + 520.0, to_canyon)
	var here := smoothstep(_edge - 0.22, _edge + 0.22, _ranges.get_noise_2d(x, z))
	if here <= 0.0:
		return 0.0
	var tall := pow(_ridges.get_noise_2d(x, z) * 0.5 + 0.5, _sharp) * here * back
	if _steps > 0.0: # flat shelves with cliffs between them
		var shelf := tall * _peaks / _steps
		tall = (floorf(shelf) + smoothstep(0.45, 1.0, shelf - floorf(shelf))) * _steps / _peaks
	# Crags, which also hide the regular grid on long slopes
	return tall * _peaks + _rough.get_noise_2d(x * 0.55 + 900.0, z * 0.55) * 95.0 * minf(tall * 3.0, 1.0)


## Everything solid that stands in a chunk: something from Features where the dice
## say so, otherwise perhaps a spire or a bridge.
func obstacles(chunk: Vector2i) -> Array[Obstacle]:
	var made := _feature(chunk)
	if made:
		return [made]
	var out := _spires(chunk)
	for o in out:
		if o.radius > 0.0:
			o.parts = [Solid.bar(Vector3.ZERO, Vector3(0, o.height - o.radius * 0.35, 0), o.radius, o.radius * 0.45)]
		else:
			o.parts = [Solid.block(Vector3(0, o.height, 0), o.half, o.basis)]
		o.reach = o.parts[0].reach()
	return out


func _feature(chunk: Vector2i) -> Obstacle:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([dice, chunk.x, chunk.y, 77])
	var side := CHUNK * CELL
	var middle := (Vector2(chunk) + Vector2(0.5, 0.5)) * side
	var site := Features.Site.new()
	site.land = self
	var spot := _middle(middle)
	site.wall = wall_at(spot.x, spot.y)
	if _in_main_canyon(chunk, spot):
		if rng.randf() > shape.busy or _to_middle(_forks, spot.x, spot.y) < 450.0: # canyons that meet are left open
			return null
		if _crowded(chunk, spot, shape.get("apart", APART), true):
			return null
		var across := _slope(spot).normalized()
		site.across = Vector3(across.x, 0, across.y)
		site.room = minf(floor_at(spot.x, spot.y), 170.0) # wide basins stay open beside it
	else:
		spot = middle + Vector2(rng.randf_range(-120, 120), rng.randf_range(-120, 120))
		if rng.randf() > shape.busy * 0.5 or _to_middle(_paths, spot.x, spot.y) < _floor + _wall * 2.6 or _to_middle(_forks, spot.x, spot.y) < _floor + _wall * 2.6:
			return null
		var here := height(spot.x, spot.y)
		for away: Vector2 in [Vector2(95, 0), Vector2(-95, 0), Vector2(0, 95), Vector2(0, -95)]:
			if absf(height(spot.x + away.x, spot.y + away.y) - here) > 45.0: # too steep to stand on
				return null
		site.across = Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU)
	site.along = site.across.cross(Vector3.UP)
	site.at = Vector3(spot.x, height(spot.x, spot.y), spot.y)
	return Features.build(site, _kinds_for(site), rng)


## What may stand at a place, with weights.
func _kinds_for(site: Features.Site) -> Dictionary:
	return shape.canyon if site.room > 0.0 else shape.open


func _in_main_canyon(chunk: Vector2i, spot: Vector2) -> bool:
	var side := CHUNK * CELL
	return Rect2(Vector2(chunk) * side, Vector2(side, side)).has_point(spot) and absf(_paths.get_noise_2d(spot.x, spot.y)) < 0.01


## Does a chunk beside this one put something from Features into the canyon near a
## place? Of two that are too close, the `earlier` chunk's one stays.
func _crowded(chunk: Vector2i, spot: Vector2, apart: float, earlier := false) -> bool:
	var rng := RandomNumberGenerator.new()
	for x in range(-1, 2):
		for z in range(-1, 2):
			var other := chunk + Vector2i(x, z)
			if other == chunk or (earlier and other > chunk):
				continue
			rng.seed = hash([dice, other.x, other.y, 77])
			if rng.randf() > shape.busy:
				continue
			var there := _middle((Vector2(other) + Vector2(0.5, 0.5)) * CHUNK * CELL)
			if there.distance_to(spot) < apart and _in_main_canyon(other, there) and _to_middle(_forks, there.x, there.y) >= 450.0:
				return true
	return false


func _spires(chunk: Vector2i) -> Array[Obstacle]:
	var out: Array[Obstacle] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([dice, chunk.x, chunk.y])
	var side := CHUNK * CELL
	var want_bridge: bool = rng.randf() < shape.bridges
	for n in 7:
		var x := (chunk.x + rng.randf()) * side
		var z := (chunk.y + rng.randf()) * side
		var d := minf(_to_middle(_paths, x, z), _to_middle(_forks, x, z))
		var o := Obstacle.new()
		if want_bridge and d < 60.0 and _to_middle(_forks, x, z) > 500.0:
			# Slide onto the middle, and lay the bridge from wall to wall.
			var spot := _middle(Vector2(x, z))
			if _crowded(chunk, spot, 280.0):
				return out
			var across := _slope(spot).normalized()
			o.basis = Basis(Vector3.UP, atan2(-across.y, across.x) + rng.randf_range(-0.2, 0.2))
			var room := floor_at(spot.x, spot.y)
			if room > _floor * 1.2: # too wide here to reach both walls
				return out
			o.half = Vector3(room + _wall * 0.75, rng.randf_range(10, 15), rng.randf_range(14, 24))
			o.height = rng.randf_range(118, 165)
			o.at = Vector3(spot.x, height(spot.x, spot.y), spot.y)
			out.append(o)
			return out
		if d > _floor * 0.5 and d < _floor * 0.86 and rng.randf() < shape.spires: # to one side, so that the other stays open
			if _crowded(chunk, Vector2(x, z), 280.0): # it would block the way out of what stands there
				return out
			o.radius = rng.randf_range(11, 20)
			o.height = rng.randf_range(70, 190)
		elif d > _floor + _wall * 2.0 and rng.randf() < 0.16:
			o.radius = rng.randf_range(14, 30)
			o.height = rng.randf_range(35, 90)
		else:
			continue
		o.basis = Basis(Vector3.UP, rng.randf() * TAU)
		o.at = Vector3(x, height(x, z) - 8.0, z)
		out.append(o)
		return out
	return out


func _slope(p: Vector2) -> Vector2:
	var here := _paths.get_noise_2d(p.x, p.y)
	return Vector2(_paths.get_noise_2d(p.x + 8.0, p.y) - here, _paths.get_noise_2d(p.x, p.y + 8.0) - here) / 8.0


## Walks from a place to the middle of the nearest main canyon.
func _middle(p: Vector2) -> Vector2:
	for n in 24:
		var slope := _slope(p)
		var way := slope / maxf(slope.length_squared(), pow(_paths.frequency * 0.3, 2.0)) * _paths.get_noise_2d(p.x, p.y)
		p -= way.limit_length(400.0)
		if way.length() < 1.0:
			break
	return p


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


# Around the ship, in moved metres -----------------------------------------------------------

func shift() -> Vector3:
	return Vector3(origin.x, 0, origin.y) * CELL


## The ground exactly as drawn: height, and the normal of the triangle there.
func ground(x: float, z: float) -> Vector4:
	var gx := floorf(x / spacing)
	var gz := floorf(z / spacing)
	var u := x / spacing - gx
	var v := z / spacing - gz
	var h10 := _point(gx + 1, gz)
	var h01 := _point(gx, gz + 1)
	var rise: Vector2
	var y: float
	if u + v <= 1.0:
		var h00 := _point(gx, gz)
		rise = Vector2(h10 - h00, h01 - h00)
		y = h00 + rise.x * u + rise.y * v
	else:
		var h11 := _point(gx + 1, gz + 1)
		rise = Vector2(h11 - h01, h11 - h10)
		y = h11 - rise.x * (1.0 - u) - rise.y * (1.0 - v)
	var normal := Vector3(-rise.x, spacing, -rise.y).normalized()
	return Vector4(normal.x, normal.y, normal.z, y)


func _point(gx: float, gz: float) -> float:
	return height(gx * spacing + origin.x * CELL, gz * spacing + origin.y * CELL)


func above_ground(at: Vector3) -> float:
	return at.y - ground(at.x, at.z).w


## The ground under a place, as in `ground`. Where the way runs below the ground, that of the way.
func ground_below(at: Vector3) -> Vector4:
	return ground(at.x, at.z)


## Metres of air at a place the way could lead through, less than 0 if none. `rock` is the
## height of the ground there.
func free_at(at: Vector3, rock: float) -> float:
	return at.y - rock


## Between walls so close that flying there pays.
func in_alley(_at: Vector3) -> bool:
	return false


## In a tunnel below the ground.
func in_tunnel(_at: Vector3) -> bool:
	return false


## Metres of tunnel in one go that pay when leaving it.
func dive_pays_after() -> float:
	return LowRun.DIVE


## What that is called, as a kind of trick.
func dive_kind() -> String:
	return "dive"


## The same for one place, where a land has several kinds.
func dive_kind_at(_at: Vector3) -> String:
	return dive_kind()


## Is there canyon here? For the little map.
func is_floor(x: float, z: float) -> bool:
	return height(x + origin.x * CELL, z + origin.y * CELL) < 95.0


## Below the rim, where the walls are.
func in_canyon(at: Vector3) -> bool:
	var whole := at + shift()
	return at.y < DEPTH * 0.85 + _hills.get_noise_2d(whole.x, whole.z) * 90.0


func chunk_at(at: Vector3) -> Vector2i:
	var whole := at + shift()
	return Vector2i(floori(whole.x / (CHUNK * CELL)), floori(whole.z / (CHUNK * CELL)))


## The middle of a chunk, in whole-world metres.
func middle_of(chunk: Vector2i) -> Vector2:
	return (Vector2(chunk) + Vector2(0.5, 0.5)) * CHUNK * CELL


## Metres to an upright wall beside a place, where the land has any.
func wall_gap(_at: Vector3) -> float:
	return INF


## Obstacles in the chunks around a place.
func near(at: Vector3) -> Array[Obstacle]:
	return standing(at)


## Those of them that are always there, though parts of them may move.
func standing(at: Vector3) -> Array[Obstacle]:
	var middle := chunk_at(at)
	var out: Array[Obstacle] = []
	if _near.size() > 200:
		_near.clear()
	for x in range(-1, 2):
		for z in range(-1, 2):
			var chunk := middle + Vector2i(x, z)
			if not _near.has(chunk):
				_near[chunk] = obstacles(chunk)
			out.append_array(_near[chunk])
	return out


## And those that only come by, as they are at a time.
func passing(_at: Vector3, _time: float) -> Array[Obstacle]:
	return []


func collide(ship: FlightModel, dt := STEP) -> float:
	var start := ship.position - ship.velocity * dt
	var impact := _collide_ground(ship)
	var bump := _collide_things(ship, start)
	if bump > 0.0: # that may have pushed it into the ground
		bump = maxf(bump, _collide_ground(ship))
	return maxf(impact, bump)


## The land is too thick to fly through between two steps, so only where the ship is now counts.
func _collide_ground(ship: FlightModel) -> float:
	var impact := 0.0
	for n in 3:
		var out := Vector3.ZERO
		var depth := 0.0
		for corner in ship.stats.shape.corners:
			var p := ship.position + ship.rotation * corner
			var g := ground(p.x, p.z)
			if (g.w - p.y) * g.y > depth:
				depth = (g.w - p.y) * g.y
				out = Vector3(g.x, g.y, g.z)
		if depth <= 0.0:
			break
		ship.position += out * (depth + 0.0002)
		impact = maxf(impact, _bounce(ship, out))
	# Wedged between two slopes, it may still be under one
	ship.position.y = maxf(ship.position.y, ground(ship.position.x, ship.position.z).w)
	return impact


func _collide_things(ship: FlightModel, start: Vector3) -> float:
	var impact := 0.0
	var near_by := ship.stats.shape.reach + ship.position.distance_to(start)
	var moved := shift()
	for o in near(ship.position):
		var foot := o.at - moved
		if ship.position.distance_squared_to(foot) > (o.reach + near_by) * (o.reach + near_by):
			continue
		for part in o.parts:
			if part.hard and not part.dead() and part.gap(ship.position - foot).w < near_by:
				impact = maxf(impact, _press(ship, start, func(p: Vector3) -> Vector4: return part.gap(p - foot)))
	return impact


## There are no sides here, only a ceiling.
func contain(ship: FlightModel, dt: float) -> void:
	var over := ship.position.y - DEPTH - CEILING
	if over > 0.0:
		ship.velocity.y -= minf(over * 2.0, 500.0) * dt


## Metres from a place to the nearest solid thing standing on the land, up to `most`.
func room_around(at: Vector3, most := 200.0) -> float:
	var moved := shift()
	for o in near(at):
		var local := at - (o.at - moved)
		if local.length() - o.reach < most:
			for part in o.parts:
				if part.hard and not part.dead():
					most = minf(most, part.gap(local).w)
	return most


## For shots. Long steps while high above the ground, short ones near it.
func ray(from: Vector3, direction: Vector3, reach: float, _padding := 0.0) -> float:
	var along := 0.0
	while along < reach:
		var p := from + direction * along
		var gap := above_ground(p)
		if gap < 0.0:
			reach = along
			break
		along += clampf(gap * 0.5, 8.0, 80.0)
	return _ray_things(from, direction, reach)


func _ray_things(from: Vector3, direction: Vector3, reach: float) -> float:
	var moved := shift()
	var seen := {}
	for look: float in [0.0, 700.0, 1400.0]:
		if look > reach + 400.0:
			break
		for o in near(from + direction * look):
			if seen.has(o):
				continue
			seen[o] = true
			var foot := from - (o.at - moved)
			var pass_by := clampf(-foot.dot(direction), 0.0, reach)
			if (foot + direction * pass_by).length() > o.reach:
				continue
			for part in o.parts:
				if not part.hard or part.dead():
					continue
				var t := maxf(pass_by - o.reach, 0.0)
				var end := minf(pass_by + o.reach, reach)
				for n in 40:
					var g := part.gap(foot + direction * t).w
					if g < 0.5:
						reach = t
						break
					t += maxf(g, 1.0)
					if t > end:
						break
	return reach


## A place low in a canyon with open air ahead, near `at`.
func start_near(at: Vector3) -> Transform3D:
	var best := Transform3D.IDENTITY
	var most := -1.0
	var from := Vector2(at.x + origin.x * CELL, at.z + origin.y * CELL)
	for n in 12:
		var spot := _middle(from + Vector2.from_angle(n * 2.4) * n * 130.0)
		if not _starts_well(spot):
			continue
		var along := _slope(spot).normalized().orthogonal()
		for way in _start_ways(along):
			var y := height(spot.x, spot.y) + 70.0
			var place := Vector3(spot.x, y, spot.y) - shift()
			var facing := Vector3(way.x, 0, way.y)
			var open := ray(place, facing, 900.0)
			for step in 9:
				if room_around(place + facing * step * 60.0, 60.0) < 24.0:
					open = minf(open, step * 60.0)
			if open > most:
				most = open
				best = Transform3D(Basis.looking_at(facing), place)
		if most >= 700.0:
			break
	return best


## Which ways one may start along a canyon.
func _start_ways(along: Vector2) -> Array[Vector2]:
	return [along, -along]


func _starts_well(spot: Vector2) -> bool:
	return absf(_paths.get_noise_2d(spot.x, spot.y)) < 0.02


## Moves the world so that `at` is near zero again. Returns by how much.
func recentre(at: Vector3) -> Vector3:
	# In steps that the patterns on the ground also repeat by
	var step := CELL * CHUNK * 4
	var cells := Vector2i(roundi(at.x / step), roundi(at.z / step)) * CHUNK * 4
	origin += cells
	return Vector3(cells.x, 0, cells.y) * CELL


## Puts the start at a place given in whole-world metres, and that near zero.
func start_at(place: Transform3D) -> void:
	recentre(place.origin - shift())
	spawn = Transform3D(place.basis, place.origin - shift())


## Main thread or not: the way ahead in the canyon, for an AI.
func canyon_ahead(at: Vector3, heading: Vector3, distance: float) -> Vector3:
	var p := _middle(Vector2(at.x + origin.x * CELL, at.z + origin.y * CELL))
	var way := Vector2(heading.x, heading.z).normalized()
	var left := distance
	while left > 0.0:
		var along := _slope(p).normalized().orthogonal()
		if along.dot(way) < 0.0:
			along = -along
		way = along
		p = _middle(p + along * minf(left, 60.0))
		left -= 60.0
	return Vector3(p.x, height(p.x, p.y), p.y) - shift()
