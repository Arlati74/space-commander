class_name Surface
extends Arena
## Endless ground for low flying: winding canyons through high plains and mountain
## ranges, with rock spires and natural bridges here and there. Everything follows from the seed and
## the place, so no part of it has to be stored. Reading it is safe from threads.
##
## The game's numbers lose precision far from zero, so the world is moved back
## under the ship now and then. `origin` counts the cells moved so far.

const CELL := 24.0 ## metres between ground points
const CHUNK := 20 ## cells along the side of a chunk
const DEPTH := 250.0 ## of the canyons below the plain
const CRASH := 65.0 ## m/s straight into the ground that destroys the ship
const CEILING := 1700.0 ## above the plain; the air gets too thin beyond
const SPEED_UP := 2.1 ## how much faster ships are here than in space
const PUSH_UP := 4.6 ## and how much stronger their thrusters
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

var origin := Vector2i.ZERO
var dice := 1
var detailed := false ## finer ground, for the realistic style
var spacing := CELL ## metres between the points the ground is made of
var planet: String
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
var _near := {} ## chunk -> obstacles, for collisions


func _init(seed_value := 1, on := "mesa") -> void:
	super("surface")
	dice = seed_value
	planet = on
	shape = Planets.ALL[on]
	_floor = shape.floor
	_wall = shape.wall
	_peaks = shape.peaks
	for pair: Array in [[_paths, 1.0 / 5600.0], [_forks, 1.0 / 8600.0], [_hills, 1.0 / 1500.0], [_rough, 1.0 / 130.0], [_ranges, 1.0 / 7500.0], [_ridges, 1.0 / 2400.0]]:
		pair[0].seed = hash([seed_value, pair[1]]) % 100000
		pair[0].frequency = pair[1]
		pair[0].noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		pair[0].fractal_type = FastNoiseLite.FRACTAL_NONE
	_hills.fractal_type = FastNoiseLite.FRACTAL_FBM
	_hills.fractal_octaves = 2
	_ridges.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_ridges.fractal_octaves = 3
	_ridges.fractal_gain = 0.42
	spawn = start_near(Vector3.ZERO)


## The realistic style draws finer ground, and what is drawn must be solid.
func set_detailed(value: bool) -> void:
	detailed = value
	spacing = CELL * 0.5 if value else CELL


## A ship as it flies here: much faster, and gripping the air in turns.
static func tuned(ship_id: String) -> ShipStats:
	var s := ShipStats.by_id(ship_id)
	s.cruise_speed *= SPEED_UP
	s.boost_speed *= SPEED_UP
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
	var hills := _hills.get_noise_2d(x, z)
	var plain := DEPTH + hills * 90.0
	var d := minf(_to_middle(_paths, x, z), _to_middle(_forks, x, z))
	var rough := _rough.get_noise_2d(x, z)
	if d > _floor + _wall * 1.6:
		return plain + rough * 9.0 + _mountain(x, z, d)
	var rise := clampf((d + rough * 16.0 - _floor) / _wall, 0.0, 1.0)
	# Two steps with a ledge between them, as in layered rock
	var shape := 0.5 * smoothstep(0.0, 0.42, rise) + 0.5 * smoothstep(0.55, 1.0, rise)
	var y := lerpf(hills * 25.0 + rough * 5.0, plain + rough * 9.0, shape)
	if detailed: # ribs and gullies down the walls
		y += _rough.get_noise_2d(x * 2.7, z * 2.7) * 26.0 * shape * (1.0 - shape) * 4.0 + _rough.get_noise_2d(x * 3.1, z * 3.1) * 1.2
	return y


## Metres of mountain on top of the plain. They stand back from the canyon rims.
func _mountain(x: float, z: float, to_canyon: float) -> float:
	var rim := _floor + _wall * 1.6
	var back := smoothstep(rim, rim + 520.0, to_canyon)
	if back <= 0.0:
		return 0.0
	var edge: float = 0.7 - shape.ranges * 1.4 # noise above this is mountain country
	var here := smoothstep(edge - 0.22, edge + 0.22, _ranges.get_noise_2d(x, z))
	if here <= 0.0:
		return 0.0
	var tall := pow(_ridges.get_noise_2d(x, z) * 0.5 + 0.5, shape.sharp) * here * back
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
	site.wall = _wall
	var spot := _middle(middle)
	if _in_main_canyon(chunk, spot):
		if rng.randf() > shape.busy or _to_middle(_forks, spot.x, spot.y) < 450.0: # canyons that meet are left open
			return null
		if _crowded(chunk, spot, APART, true):
			return null
		var across := _slope(spot).normalized()
		site.across = Vector3(across.x, 0, across.y)
		site.room = _floor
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
	return Features.build(site, shape.canyon if site.room > 0.0 else shape.open, rng)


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
			o.half = Vector3(_floor + _wall * 0.75, rng.randf_range(10, 15), rng.randf_range(14, 24))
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


## Is there canyon here? For the little map.
func is_floor(x: float, z: float) -> bool:
	x += origin.x * CELL
	z += origin.y * CELL
	return minf(_to_middle(_paths, x, z), _to_middle(_forks, x, z)) < _floor + _wall * 0.4


## Below the rim, where the walls are.
func in_canyon(at: Vector3) -> bool:
	var whole := at + shift()
	return at.y < DEPTH * 0.85 + _hills.get_noise_2d(whole.x, whole.z) * 90.0


## Obstacles in the chunks around a place.
func near(at: Vector3) -> Array[Obstacle]:
	var side := CHUNK * CELL
	var whole := at + shift()
	var middle := Vector2i(floori(whole.x / side), floori(whole.z / side))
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


func collide(ship: FlightModel) -> float:
	var impact := 0.0
	var radius := ship.stats.collision_radius
	for way: Vector3 in [Vector3.DOWN, Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		var edge := ship.position + way * radius
		var g := ground(edge.x, edge.z)
		if edge.y < g.w:
			var normal := Vector3(g.x, g.y, g.z)
			ship.position += normal * (g.w - edge.y) * normal.y
			impact = maxf(impact, _bounce(ship, normal))
	var moved := shift()
	for o in near(ship.position):
		var from := ship.position - (o.at - moved)
		if from.length_squared() > (o.reach + radius) * (o.reach + radius):
			continue
		for part in o.parts:
			if not part.hard:
				continue
			var g := part.gap(ship.position - (o.at - moved))
			if g.w < radius:
				var out := Vector3(g.x, g.y, g.z)
				ship.position += out * (radius - g.w)
				impact = maxf(impact, _bounce(ship, out))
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
				if part.hard:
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
				if not part.hard:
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
		if absf(_paths.get_noise_2d(spot.x, spot.y)) > 0.02:
			continue
		var along := _slope(spot).normalized().orthogonal()
		for way: Vector2 in [along, -along]:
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


## Moves the world so that `at` is near zero again. Returns by how much.
func recentre(at: Vector3) -> Vector3:
	# In steps that the patterns on the ground also repeat by
	var step := CELL * CHUNK * 4
	var cells := Vector2i(roundi(at.x / step), roundi(at.z / step)) * CHUNK * 4
	origin += cells
	return Vector3(cells.x, 0, cells.y) * CELL


## Main thread or not: the way ahead in the canyon, for the test pilot.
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
