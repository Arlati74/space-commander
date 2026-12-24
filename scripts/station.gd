class_name Station
extends Surface
## The endless skin of a battle station: long trenches between plains of machinery, all
## made of upright walls and level decks. Everything lies on a grid of cells; its rows run
## straight, and its columns bend with `bend`, so the long trenches wind while every wall
## stays crisp. Chunks are counted on that grid, and heights belong to whole cells.

const TRENCH := 4 ## chunks from one long trench to the next
const CROSS_AT := 2
const LIP := 4 ## cells of a chunk beside the trench in it, on both sides
const HALF := (CHUNK * 0.5 - LIP) * CELL ## half the width of a trench
const SWING := 760.0 ## how far the long trenches wander to a side, at most
const HIGHEST := DEPTH + 250.0 ## nothing in the ground is higher
const SIDE := CHUNK * CELL
const ZONE_EVERY := 1900.0 ## metres of trench for each of the turrets' zones
const PORT_EVERY := 5200.0 ## and for each exhaust port

## Where a turret shoots at whoever stays. A box on the bent grid.
class Zone:
	var id: Vector3i
	var low: Vector3 ## grid x, height, grid z, in whole-world metres
	var high: Vector3
	var turret: Vector3 ## middle of its ball, in whole-world metres

	func holds(p: Vector3) -> bool:
		return p.x > low.x and p.x < high.x and p.y > low.y and p.y < high.y and p.z > low.z and p.z < high.z

var cross_every := 5 ## chunks from one cross trench to the next
var port_name := "EXHAUST PORT"
var broken := {} ## ids of turrets and ports shot to pieces
var _plates := {} ## chunk -> the heights of its cells
var _lock := Mutex.new() ## the plates are read from many threads
var _zones := {} ## slot -> its zone or null


# The shape of the ground, in whole-world metres ------------------------------------------

## How far the columns of the grid lie to the side here.
func bend(z: float) -> float:
	return _paths.get_noise_2d(z, 37.0) * SWING


## Metres to the side for each metre forward.
func _lean(z: float) -> float:
	return (bend(z + 4.0) - bend(z - 4.0)) / 8.0


## The way a long trench runs here.
func trench_way(z: float) -> Vector3:
	return Vector3(_lean(z), 0, 1).normalized()


func height(x: float, z: float) -> float:
	return cell_height(floori((x - bend(z)) / CELL), floori(z / CELL))


func cell_height(ix: int, iz: int) -> float:
	var chunk := Vector2i(floori(ix / float(CHUNK)), floori(iz / float(CHUNK)))
	return plate(chunk)[(iz - chunk.y * CHUNK) * CHUNK + ix - chunk.x * CHUNK]


## The heights of all cells of a chunk, row by row.
func plate(chunk: Vector2i) -> PackedFloat32Array:
	_lock.lock()
	var known: Variant = _plates.get(chunk)
	_lock.unlock()
	if known != null:
		return known
	var made := PackedFloat32Array()
	made.resize(CHUNK * CHUNK)
	for z in CHUNK:
		for x in CHUNK:
			made[z * CHUNK + x] = _deck(chunk, x, z)
	_lock.lock()
	if _plates.size() > 1500:
		_plates.clear()
	_plates[chunk] = made
	_lock.unlock()
	return made


static func has_trench(chunk: Vector2i) -> bool:
	return posmod(chunk.x, TRENCH) == 0


func has_cross(chunk: Vector2i) -> bool:
	return posmod(chunk.y, cross_every) == CROSS_AT


## Is a long trench pinched to two thirds of its width in this chunk?
func is_narrow(chunk: Vector2i) -> bool:
	return has_trench(chunk) and not has_cross(chunk) and _roll(chunk.x, chunk.y) % 100 < 22 and chunk.y != 0


func _deck(chunk: Vector2i, x: int, z: int) -> float:
	var ix := chunk.x * CHUNK + x
	var iz := chunk.y * CHUNK + z
	var down := has_trench(chunk) and x >= LIP and x < CHUNK - LIP
	var over := has_cross(chunk) and z >= LIP and z < CHUNK - LIP
	if down and over:
		return 0.0
	if down:
		return _bed(mini(x - LIP, CHUNK - LIP - 1 - x), ix, iz, is_narrow(chunk))
	if over:
		return _bed(mini(z - LIP, CHUNK - LIP - 1 - z), iz, ix, false)
	# Terraces beside some stretches of a trench
	var beside := x < LIP or x >= CHUNK - LIP
	if has_trench(chunk) and not has_cross(chunk) and _roll(chunk.x + 900, chunk.y) % 100 < 30 and beside:
		var from_edge := LIP - 1 - x if x < LIP else x - CHUNK + LIP
		if from_edge < 2 and z >= 2 and z < CHUNK - 2:
			return 150.0 + 40.0 * from_edge
	# Machinery in blocks of four cells by four, with something smaller on top
	var block := _roll(ix >> 2, iz >> 2)
	var small := _roll((ix >> 1) + 5000, iz >> 1)
	var calm := has_trench(chunk) and beside or has_cross(chunk) and (z < LIP or z >= CHUNK - LIP)
	var y: float = [0.0, 0.0, 0.0, 14.0, 14.0, 26.0, 44.0, 62.0][(block >> 4) % (5 if calm else 8)]
	if (block >> 12) % 100 < 9 and not calm:
		return DEPTH - 28.0
	var inner := (x & 3) in [1, 2] and (z & 3) in [1, 2]
	if (block >> 20) % 100 < 5 and not calm and inner:
		return DEPTH + y + 60.0 + (block >> 30) % 90
	return DEPTH + y + [0.0, 0.0, 0.0, 6.0, 12.0][(small >> 4) % 5]


## The inside of a trench: `side` counts cells from the nearer wall, `run` goes along it.
func _bed(side: int, across: int, run: int, narrow: bool) -> float:
	if narrow and side < 2:
		return 130.0 + 30.0 * ((_roll(across >> 3, (run >> 2) + 77) >> 5) % 4) - (0.0 if side == 0 else 40.0)
	if side == 0: # buttresses and recesses
		var roll := _roll(across + 31, (run >> 1) + 3000) >> 6
		return 0.0 if roll % 100 < 55 else [36.0, 90.0, 150.0, 200.0][(roll >> 8) % 4]
	if side == 5: # a channel down the middle
		return -10.0
	var roll := _roll(across >> 1, (run >> 1) + 9000) >> 7
	return [5.0, 9.0][(roll >> 8) & 1] if roll % 100 < 24 else 0.0


func floor_at(x: float, z: float) -> float:
	return HALF * _square(z) * (0.66 if is_narrow(chunk_of(x, z)) else 1.0)


## How much narrower a slanting trench is than its share of the grid.
func _square(z: float) -> float:
	var lean := _lean(z)
	return 1.0 / sqrt(1.0 + lean * lean)


func water(_x: float, _z: float, _ground: float) -> float:
	return DRY


# Finding the way ---------------------------------------------------------------------------

func chunk_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori((x - bend(z)) / SIDE), floori(z / SIDE))


func chunk_at(at: Vector3) -> Vector2i:
	var whole := at + shift()
	return chunk_of(whole.x, whole.z)


func middle_of(chunk: Vector2i) -> Vector2:
	var z := (chunk.y + 0.5) * SIDE
	return Vector2((chunk.x + 0.5) * SIDE + bend(z), z)


## Grid x of the middle of the nearest long trench.
static func nearest_trench(u: float) -> float:
	return (roundi((u / SIDE - 0.5) / TRENCH) * TRENCH + 0.5) * SIDE


func nearest_cross(z: float) -> float:
	return (roundi((z / SIDE - 0.5 - CROSS_AT) / cross_every) * cross_every + CROSS_AT + 0.5) * SIDE


func _middle(p: Vector2) -> Vector2:
	return Vector2(nearest_trench(p.x - bend(p.y)) + bend(p.y), p.y)


func _slope(p: Vector2) -> Vector2:
	return Vector2(1.0, -_lean(p.y)) * 0.001


func _starts_well(spot: Vector2) -> bool:
	if has_cross(chunk_of(spot.x, spot.y)):
		return false
	for zone in zones_near(Vector3(spot.x, 0, spot.y) - shift()): # give the pilot a moment first
		if zone.id.z == 0 and spot.y > zone.low.z - 260.0 and spot.y < zone.high.z + 260.0:
			return false
	return true


func canyon_ahead(at: Vector3, heading: Vector3, distance: float) -> Vector3:
	var p := Vector2(at.x, at.z) + Vector2(origin) * CELL
	var u := p.x - bend(p.y)
	var row := nearest_cross(p.y)
	if absf(p.y - row) < HALF and absf(u - nearest_trench(u)) > HALF:
		p = Vector2(p.x + distance * signf(heading.x), row)
	else:
		p.y += distance * _square(p.y) * (signf(heading.dot(trench_way(p.y))) if heading else 1.0)
		p = _middle(p)
	return Vector3(p.x, 0, p.y) - shift()


func in_canyon(at: Vector3) -> bool:
	return at.y < DEPTH * 0.9 and is_floor(at.x, at.z)


func is_floor(x: float, z: float) -> bool:
	var u := x + origin.x * CELL
	var v := z + origin.y * CELL
	u -= bend(v)
	return absf(u - nearest_trench(u)) < HALF or absf(v - nearest_cross(v)) < HALF


# Around the ship, in moved metres -------------------------------------------------------------

func ground(x: float, z: float) -> Vector4:
	return Vector4(0, 1, 0, height(x + origin.x * CELL, z + origin.y * CELL))


## For every column of ground beside a place and closer than `reach`: (way out, distance).
func _columns(at: Vector3, reach: float) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var v := at.z + origin.y * CELL
	var u := at.x + origin.x * CELL - bend(v)
	var lean := _lean(v)
	var square := 1.0 / sqrt(1.0 + lean * lean)
	var sideways := Vector3(square, 0, -lean * square) # straight out of a wall along the trench
	var span := ceili(reach / square / CELL)
	var ix := floori(u / CELL)
	var iz := floori(v / CELL)
	for x in range(ix - span, ix + span + 1):
		for z in range(iz - span, iz + span + 1):
			var over := at.y - cell_height(x, z)
			if over >= reach or x == ix and z == iz:
				continue
			var du := (u - clampf(u, x * CELL, (x + 1) * CELL)) * square
			var dz := v - clampf(v, z * CELL, (z + 1) * CELL)
			var off := sideways * du + Vector3(0, maxf(over, 0.0), dz)
			var far := off.length()
			if far < reach and far > 0.0001:
				out.append(Vector4(off.x / far, off.y / far, off.z / far, far))
	return out


func wall_gap(at: Vector3) -> float:
	var best := INF
	for c in _columns(at, 30.0):
		if absf(c.y) < 0.5:
			best = minf(best, c.w)
	return best


func _collide_ground(ship: FlightModel) -> float:
	var impact := 0.0
	var radius := ship.stats.collision_radius
	var v := ship.position.z + origin.y * CELL
	var u := ship.position.x + origin.x * CELL - bend(v)
	var ix := floori(u / CELL)
	var iz := floori(v / CELL)
	var here := cell_height(ix, iz)
	var y := ship.position.y
	if y < here: # inside something: out through the nearest open face
		var lean := _lean(v)
		var square := 1.0 / sqrt(1.0 + lean * lean)
		var best := here - y
		var way := Vector3.UP
		for face: Array in [[-1, 0, (u - ix * CELL) * square, Vector3(-square, 0, lean * square)], [1, 0, ((ix + 1) * CELL - u) * square, Vector3(square, 0, -lean * square)],
				[0, -1, v - iz * CELL, Vector3.FORWARD], [0, 1, (iz + 1) * CELL - v, Vector3.BACK]]:
			if face[2] < best and cell_height(ix + face[0], iz + face[1]) < y:
				best = face[2]
				way = face[3]
		ship.position += way * (best + 0.01)
		impact = _bounce(ship, way)
	for n in 3:
		var deepest := Vector4(0, 0, 0, radius)
		for c in _columns(ship.position, radius):
			if c.w < deepest.w:
				deepest = c
		var under := ship.position.y - ground(ship.position.x, ship.position.z).w
		if under < deepest.w:
			deepest = Vector4(0, 1, 0, under)
		if deepest.w >= radius:
			break
		var out := Vector3(deepest.x, deepest.y, deepest.z)
		ship.position += out * (radius - deepest.w + 0.001)
		impact = maxf(impact, _bounce(ship, out))
	return impact


func _collide_things(ship: FlightModel) -> float:
	var impact := super(ship)
	for zone in zones_near(ship.position):
		var off := ship.position + shift() - zone.turret
		var least := ship.stats.collision_radius + Turrets.SIZE
		if off.length_squared() < least * least and not broken.has(zone.id):
			ship.position += off.normalized() * (least - off.length())
			impact = maxf(impact, _bounce(ship, off.normalized()))
	return impact


func ray(from: Vector3, direction: Vector3, reach: float, _padding := 0.0) -> float:
	var along := 0.0
	while along < reach:
		var p := from + direction * along
		if p.y < HIGHEST and p.y < ground(p.x, p.z).w:
			reach = along
			break
		along += clampf(p.y - HIGHEST, 8.0, 80.0)
	return _ray_things(from, direction, reach)


# What stands on it ---------------------------------------------------------------------------

func obstacles(chunk: Vector2i) -> Array[Obstacle]:
	var out: Array[Obstacle] = []
	var made := _feature(chunk)
	if made:
		out.append(made)
	return out


func _feature(chunk: Vector2i) -> Obstacle:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([dice, chunk.x, chunk.y, 77])
	if has_trench(chunk) and has_cross(chunk) or rng.randf() > shape.busy * (1.0 if has_trench(chunk) else 0.7 if has_cross(chunk) else 0.42):
		return null
	var site := Features.Site.new()
	site.land = self
	var u := (chunk.x + 0.5) * SIDE
	var z := (chunk.y + 0.5) * SIDE
	if has_trench(chunk):
		z += rng.randf_range(-40, 40)
		site.along = trench_way(z)
	elif has_cross(chunk):
		site.along = Vector3.RIGHT
	else:
		u += CELL * rng.randi_range(-4, 4)
		z += CELL * rng.randi_range(-4, 4)
		site.along = trench_way(z)
	site.across = Vector3.UP.cross(site.along)
	site.at = Vector3(u + bend(z), 0, z)
	if has_trench(chunk) or has_cross(chunk):
		site.room = floor_at(site.at.x, z) if has_trench(chunk) else HALF
		site.wall = (HALF * _square(z) if has_trench(chunk) else HALF) + 16.0 # reaches well into the walls
	else:
		site.at.y = height(site.at.x, z)
	return StationWorks.build(_works(), site, shape.canyon if site.room > 0.0 else shape.open, rng)


## Who builds here.
func _works() -> StationWorks:
	return StationWorks.new()


## The zones of turrets that could matter around a place.
func zones_near(at: Vector3) -> Array[Zone]:
	var out: Array[Zone] = []
	var whole := at + shift()
	var trench := roundi(((whole.x - bend(whole.z)) / SIDE - 0.5) / TRENCH) * TRENCH
	var slot := floori(whole.z / ZONE_EVERY)
	if _zones.size() > 300:
		_zones.clear()
	for n in range(slot - 2, slot + 3):
		for side in 2: # one in the trench, one over the plain beside it
			var key := Vector3i(trench, n, side)
			if not _zones.has(key):
				_zones[key] = _zone(key)
			if _zones[key]:
				out.append(_zones[key])
	return out


func _zone(key: Vector3i) -> Zone:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([dice, key, 5])
	if rng.randf() > (0.8 if key.z == 0 else 0.55):
		return null
	var zone := Zone.new()
	zone.id = key
	var u := (key.x + 0.5) * SIDE
	var from := key.y * ZONE_EVERY + rng.randf_range(100, 1000)
	zone.low = Vector3(u - HALF, -12, from)
	zone.high = Vector3(u + HALF, DEPTH + 10.0, from + rng.randf_range(480, 800))
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var stand := u + side * (HALF - CELL * 1.5)
	if key.z == 1:
		stand = u + (SIDE * 0.5 + CELL * 7.5) * side
		zone.low.x = stand - 230.0
		zone.high.x = stand + 230.0
		zone.low.y = DEPTH + 20.0
		zone.high.y = DEPTH + 260.0
	else:
		match rng.randi_range(0, 4):
			0, 1: # the half of the trench on the turret's side
				zone.low.x = maxf(zone.low.x, zone.low.x if side < 0.0 else u)
				zone.high.x = minf(zone.high.x, u if side < 0.0 else zone.high.x)
			2: # low down
				zone.high.y = 85.0
			3: # near the top
				zone.low.y = 125.0
				zone.high.y = DEPTH + 60.0
			4: # the middle
				zone.low.x = u - 55.0
				zone.high.x = u + 55.0
	var z := floorf(lerpf(zone.low.z, zone.high.z, 0.6) / CELL) * CELL + CELL * 0.5
	stand = floorf(stand / CELL) * CELL + CELL * 0.5
	zone.turret = Vector3(stand + bend(z), cell_height(floori(stand / CELL), floori(z / CELL)) + 14.0, z)
	return zone


## Exhaust ports down in the channel of a trench. Only `id` and `turret`, the place, count.
func ports_near(at: Vector3) -> Array[Zone]:
	var out: Array[Zone] = []
	var whole := at + shift()
	var trench := roundi(((whole.x - bend(whole.z)) / SIDE - 0.5) / TRENCH) * TRENCH
	for n in range(floori(whole.z / PORT_EVERY) - 1, floori(whole.z / PORT_EVERY) + 2):
		var key := Vector3i(trench, n, 2)
		var roll := _roll(trench + 40000, n) >> 9
		if roll % 100 < 65:
			var port := Zone.new()
			port.id = key
			var z := (n + 0.15 + 0.7 * ((roll >> 9) % 1000) / 1000.0) * PORT_EVERY
			port.turret = Vector3((trench + 0.5) * SIDE + bend(z), 0.0, z)
			port.turret.y = cell_height(floori((trench + 0.5) * CHUNK), floori(z / CELL)) + 3.0
			out.append(port)
	return out
