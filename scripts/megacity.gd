class_name Megacity
extends Station
## An endless city in the evening sun, on the bent grid of the battle station: grand avenues where
## that has trenches, streets along the edges of chunks, and between them parcels of land with
## stepped towers, dark alleys and squares. Everything starts from the street at height 0.

const TALLEST := 780.0 ## no roof is higher
const ROOFS := 260.0 ## metres up, where the avenues' walls get gaps
const NEAR_CARS := 240.0 ## metres around a place where cars count as solid
const CHASE_EVERY := 5200.0 ## metres of avenue for each getaway car
const CHASE_SPEED := 135.0
const CHASE_UP := 266.0 ## above everything that stands in an avenue
const TIGHT := 82.0 ## metres between the walls of what counts as an alley
enum {SETBACK, CROSS, SLAB, SHAFT, TWIN, DRUM} ## how a building is shaped

class Building:
	var x: int ## its first cell, and how many
	var z: int
	var w: int
	var d: int
	var form: int
	var steps := PackedFloat32Array() ## heights from the outside in
	var dice: int
	var crown: int ## what is on top, see MegacityWorks

	func holds(ix: int, iz: int) -> bool:
		return ix >= x and ix < x + w and iz >= z and iz < z + d

	func height(ix: int, iz: int) -> float:
		var a := mini(ix - x, x + w - 1 - ix)
		var b := mini(iz - z, z + d - 1 - iz)
		var ring := mini(a, b)
		match form:
			CROSS: # its corners step back twice as fast
				ring = (a + b) / 2 if ring > 0 else mini(maxi(a, b) - 1, 0)
			SLAB:
				ring = mini(a, 3) if w < d else mini(b, 3)
				ring = mini(ring, maxi(b if w < d else a, 0) + 1)
			SHAFT:
				ring = 0 if ring == 0 else steps.size() - 1
			TWIN:
				var along := (ix - x) * 2 + 1 - w if w >= d else (iz - z) * 2 + 1 - d
				ring = 0 if ring == 0 or absi(along) < 3 else steps.size() - 1
		return steps[clampi(ring, 0, steps.size() - 1)]

	func top() -> float:
		return steps[-1]


## The land between streets: one great building, several with alleys between them, or a square.
class Parcel:
	var x: int
	var z: int
	var w: int
	var d: int
	var square := false
	var dice: int
	var buildings: Array[Building] = []

var traffic: Traffic
var _asked_at := Vector3.INF ## what `near` was asked last, and what it said
var _asked_when := 0.0
var _told: Array[Obstacle] = []
var start := Vector3.INF ## who starts here waits a moment, so no bus may come by: chunk column, whole-world z, and the time
var _parcels := {}
var _cars := {} ## id -> the Obstacle of a car


func _init(seed_value := 1, on := "megacity") -> void:
	port_name = "GETAWAY CAR"
	traffic = Traffic.new(self)
	super(seed_value, on)


func _works() -> StationWorks:
	return MegacityWorks.new()


# The plan of the city ----------------------------------------------------------------------------

## Which parcel a row or column of cells belongs to: (number, first cell, cells), or cells 0 in a
## street and -1 in an avenue. Columns repeat every 80 cells and rows every 100.
static func _strip(cell: int, east: bool) -> Vector3i:
	var every := 100 if east else 80
	var first := 2 if east else 16
	var spans: Array = [[0, 16], [20, 22], [54, 22], [80, 16]] if east else [[0, 22], [26, 16], [46, 22]]
	var turn := floori((cell - first) / float(every))
	var at := cell - first - turn * every
	for n in spans.size():
		if at >= spans[n][0] and at < spans[n][0] + spans[n][1]:
			return Vector3i(turn * spans.size() + n, first + turn * every + spans[n][0], spans[n][1])
	if east and at >= 42 and at < 54 or not east and at >= 68:
		return Vector3i(0, 0, -1)
	return Vector3i.ZERO


func parcel_at(ix: int, iz: int) -> Parcel:
	var a := _strip(ix, false)
	var b := _strip(iz, true)
	return _parcel(a, b) if a.z > 0 and b.z > 0 else null


func _parcel(a: Vector3i, b: Vector3i) -> Parcel:
	var key := Vector2i(a.x, b.x)
	_lock.lock()
	var known: Parcel = _parcels.get(key)
	_lock.unlock()
	if known:
		return known
	var p := Parcel.new()
	p.x = a.y
	p.z = b.y
	p.w = a.z
	p.d = b.z
	p.dice = hash([dice, key, 17])
	var rng := RandomNumberGenerator.new()
	rng.seed = p.dice
	var kind := rng.randf()
	if kind < 0.13:
		p.square = true
	elif kind < 0.27:
		p.buildings.append(_building(p.x, p.z, p.w, p.d, rng, true))
	else:
		# Cut by alleys, some of them only just wide enough
		var across := _cut(p.w, rng)
		var down := _cut(p.d, rng)
		for i in across:
			for j in down:
				p.buildings.append(_building(p.x + i.x, p.z + j.x, i.y, j.y, rng, false))
	_lock.lock()
	if _parcels.size() > 900:
		_parcels.clear()
	_parcels[key] = p
	_lock.unlock()
	return p


## Splits a length into houses with alleys between them: (first cell, cells) of each.
static func _cut(long: int, rng: RandomNumberGenerator) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var pieces := 2 if long < 20 or rng.randf() < 0.55 else 3
	var from := 0
	for n in pieces:
		var left := pieces - n - 1
		if left == 0:
			out.append(Vector2i(from, long - from))
			break
		var alley := 2 if rng.randf() < 0.4 else 3
		var size := clampi(roundi((long - from - alley * left) / float(left + 1)) + rng.randi_range(-1, 1), 4, 12)
		out.append(Vector2i(from, size))
		from += size + alley
	return out


## 0 to 1: how much of a district for towers this is. Changes slowly from place to place.
func bustle(u: float, z: float) -> float:
	return clampf(0.5 + _ranges.get_noise_2d(u * 1.6, z * 1.6) * 0.95, 0.0, 1.0)


## Which quarter this is, 0 to 3: each has its own paint and accents.
func quarter(u: float, z: float) -> int:
	return clampi(int(2.0 + _width.get_noise_2d(u * 0.8 + 900.0, z * 0.8) * 3.4), 0, 3)


func _building(x: int, z: int, w: int, d: int, rng: RandomNumberGenerator, great: bool) -> Building:
	var b := Building.new()
	b.x = x
	b.z = z
	b.w = w
	b.d = d
	b.dice = rng.randi() & 0x7fffffff
	var small := mini(w, d)
	var busy := bustle((x + w * 0.5) * CELL, (z + d * 0.5) * CELL)
	var tall := lerpf(150.0, 330.0, busy) + 330.0 * pow(rng.randf(), 2.2) * (0.4 + busy)
	if great:
		tall += 170.0
	tall = minf(tall, TALLEST - 60.0)
	b.form = SETBACK
	if great:
		b.form = CROSS if rng.randf() < 0.6 else SETBACK
	elif small >= 5:
		b.form = [SETBACK, SETBACK, CROSS, SLAB, SHAFT, TWIN, DRUM][rng.randi() % 7]
		if b.form == TWIN and maxi(w, d) < 7 or b.form == DRUM and absi(w - d) > 3:
			b.form = SETBACK
	var rings := (small + 1) / 2
	var low := rng.randf_range(0.20, 0.42) * tall
	match b.form:
		SHAFT, TWIN:
			b.steps = [snappedf(rng.randf_range(48, 100), 4.0), snappedf(tall, 4.0)]
		SLAB:
			b.steps = [snappedf(low, 4.0), snappedf(tall * 0.86, 4.0), snappedf(tall, 4.0)]
		DRUM:
			b.steps = [snappedf(rng.randf_range(30, 60), 4.0)]
		_:
			var n := mini(rings, rng.randi_range(3, 5)) if not great else mini(rings, 8)
			for k in n: # great steps at first, small ones near the top
				b.steps.append(snappedf(lerpf(low, tall, 1.0 - pow(1.0 - float(k) / maxi(n - 1, 1), 1.5)), 4.0))
	b.crown = rng.randi() % MegacityWorks.CROWNS
	return b


func plate(chunk: Vector2i) -> PackedFloat32Array:
	_lock.lock()
	var known: Variant = _plates.get(chunk)
	_lock.unlock()
	if known != null:
		return known
	var made := PackedFloat32Array()
	made.resize(CHUNK * CHUNK)
	var rows: Array[Vector3i] = []
	for z in CHUNK:
		rows.append(_strip(chunk.y * CHUNK + z, true))
	for x in CHUNK:
		var ix := chunk.x * CHUNK + x
		var column := _strip(ix, false)
		for z in CHUNK:
			var iz := chunk.y * CHUNK + z
			var y := 0.0
			if column.z > 0 and rows[z].z > 0:
				for b in _parcel(column, rows[z]).buildings:
					if b.holds(ix, iz):
						y = b.height(ix, iz)
						break
			elif column.z < 0 and rows[z].z > 0:
				y = _kerb(x, z, iz, chunk.x)
			elif rows[z].z < 0 and column.z > 0:
				y = _kerb(z, x, ix, chunk.y + 500)
			made[z * CHUNK + x] = y
	_lock.lock()
	if _plates.size() > 1500:
		_plates.clear()
	_plates[chunk] = made
	_lock.unlock()
	return made


## Low houses at the sides of an avenue: they stay below its upper lanes.
func _kerb(across: int, run: int, whole_run: int, street: int) -> float:
	var side := mini(across - LIP, CHUNK - LIP - 1 - across)
	if side > 1 or run < 3 or run > CHUNK - 4:
		return 0.0
	var roll := _roll(street * 2 + int(across < CHUNK / 2) + 31, floori(whole_run / 5.0) + 3000) >> 6
	if roll % 100 > 38:
		return 0.0
	return ([44.0, 60.0, 76.0, 88.0] if side == 0 else [0.0, 0.0, 28.0, 40.0])[(roll >> 8) % 4]


func is_narrow(_chunk: Vector2i) -> bool:
	return false


func floor_at(_x: float, z: float) -> float:
	return HALF * _square(z)


# Around the ship -------------------------------------------------------------------------------------

func in_canyon(at: Vector3) -> bool:
	return at.y < ROOFS and is_floor(at.x, at.z)


func is_floor(x: float, z: float) -> bool:
	return height(x + origin.x * CELL, z + origin.y * CELL) < 30.0


## Down between two walls that are close to each other.
func in_alley(at: Vector3) -> bool:
	if at.y > 200.0:
		return false
	var whole := at + shift()
	var ix := floori((whole.x - bend(whole.z)) / CELL)
	var iz := floori(whole.z / CELL)
	if _strip(ix, false).z <= 0 or _strip(iz, true).z <= 0: # a street, or an avenue
		return false
	for way: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
		var open := 1
		for side: int in [-1, 1]:
			var n := 1
			while n < 4 and cell_height(ix + way.x * side * n, iz + way.y * side * n) < at.y:
				n += 1
			open += n - 1
		if open * CELL < TIGHT:
			return true
	return false


func ray(from: Vector3, direction: Vector3, reach: float, _padding := 0.0) -> float:
	var along := 0.0
	while along < reach:
		var p := from + direction * along
		if p.y < TALLEST and p.y < ground(p.x, p.z).w:
			reach = along
			break
		along += clampf(p.y - TALLEST, 8.0, 80.0)
	return _ray_things(from, direction, reach)


## What stands around a place, and the cars that are passing right now.
func near(at: Vector3) -> Array[Obstacle]:
	if at != _asked_at or Solid.clock != _asked_when: # often asked twice in a row
		_asked_at = at
		_asked_when = Solid.clock
		_told = standing(at)
		_told.append_array(passing(at, Solid.clock))
	return _told.duplicate()


func passing(at: Vector3, time: float) -> Array[Obstacle]:
	var out: Array[Obstacle] = []
	if at.y > 440.0:
		return out
	if _cars.size() > 600:
		_cars.clear()
	for car in traffic.around(at + shift(), NEAR_CARS, time):
		var o: Obstacle = _cars.get(car.id)
		if o == null:
			o = Obstacle.new()
			o.kind = {Traffic.TRAIN: "train", Traffic.LINER: "bus"}.get(car.kind, "car")
			o.id = car.id
			var part := Solid.new()
			part.motion = Solid.Motion.new()
			o.parts = [part]
			_cars[car.id] = o
		o.at = car.at
		var thick: float = Traffic.THICK[car.kind]
		var half: Vector3 = car.way * (Traffic.LONG[car.kind] * 0.5 - thick)
		var part := o.parts[0]
		part.a = -half
		part.b = half
		part.ra = thick
		part.rb = thick
		part.motion.glide = car.way * car.speed
		part.motion.since = time
		o.reach = half.length() + thick + 170.0 # also where it will be a second later
		out.append(o)
	return out


## With the traffic, never against it.
func _start_ways(along: Vector2) -> Array[Vector2]:
	return [along if along.y > 0.0 else -along]


func start_near(at: Vector3) -> Transform3D:
	var place := super(at)
	place.origin.y = 74.0
	keep_free(place.origin, Solid.clock)
	return place


## No buses around a start, from that time on. In a race everyone has to agree on it.
func keep_free(at: Vector3, time: float) -> void:
	var whole := at + shift()
	start = Vector3(chunk_of(whole.x, whole.z).x, whole.z, time)
	_asked_at = Vector3.INF


# What stands there --------------------------------------------------------------------------------------

func obstacles(chunk: Vector2i) -> Array[Obstacle]:
	var out: Array[Obstacle] = []
	var made := _feature(chunk)
	if made:
		out.append(made)
	if posmod(chunk.y, cross_every) == 4:
		out.append(_rail(chunk))
	# Whatever has its middle here
	var seen := {}
	for x: int in [2, 10, CHUNK - 3]: # never a street
		for z: int in [2, 10, CHUNK - 3]:
			var p := parcel_at(chunk.x * CHUNK + x, chunk.y * CHUNK + z)
			if p == null or seen.has(p):
				continue
			seen[p] = true
			if p.square:
				if _middle_in(chunk, p.x, p.z, p.w, p.d) and shape.open:
					out.append(_landmark(p))
			else:
				for b in p.buildings:
					if _middle_in(chunk, b.x, b.z, b.w, b.d):
						var top := _crown(b)
						if top:
							out.append(top)
	return out


static func _middle_in(chunk: Vector2i, x: int, z: int, w: int, d: int) -> bool:
	return floori((x + w / 2) / float(CHUNK)) == chunk.x and floori((z + d / 2) / float(CHUNK)) == chunk.y


func _site(u: float, y: float, z: float) -> Features.Site:
	var site := Features.Site.new()
	site.land = self
	site.along = trench_way(z)
	site.across = Vector3.UP.cross(site.along)
	site.at = Vector3(u + bend(z), y, z)
	return site


func _landmark(p: Parcel) -> Obstacle:
	var rng := RandomNumberGenerator.new()
	rng.seed = p.dice + 5
	return StationWorks.build(_works(), _site((p.x + p.w * 0.5) * CELL, 0.0, (p.z + p.d * 0.5) * CELL), shape.open, rng)


## What a building wears on top, or the round tower it carries.
func _crown(b: Building) -> Obstacle:
	var works := MegacityWorks.new()
	works.rng = RandomNumberGenerator.new()
	works.rng.seed = b.dice
	works.site = _site((b.x + b.w * 0.5) * CELL, b.height(b.x + b.w / 2, b.z + b.d / 2), (b.z + b.d * 0.5) * CELL)
	works.accents = MegacityWorks.ACCENTS[quarter(works.site.at.x, works.site.at.z)]
	if b.form == DRUM:
		works.round_tower(minf(b.w, b.d) * CELL * 0.5 - 14.0, bustle((b.x + b.w * 0.5) * CELL, (b.z + b.d * 0.5) * CELL))
	elif b.form != TWIN:
		var ring := 0 if b.form == SLAB or b.steps.size() < 2 else mini(b.steps.size() - 1, (mini(b.w, b.d) - 1) / 2)
		if b.form == SHAFT:
			ring = 1
		var room := (mini(b.w, b.d) - ring * 2) * CELL * 0.5
		if b.form == CROSS:
			room = CELL * 0.5
		elif b.form == SLAB:
			room = CELL * 0.5 * maxi(mini(b.w, b.d) - 4, 1)
		works.crown(b.crown, maxf(room, CELL * 0.5))
	if works.parts.is_empty():
		return null
	var o := Features.finish("", works.site.at, works.parts)
	o.radius = 20.0
	o.height = 60.0
	return o


## The train's track over a street, straight on through avenues.
func _rail(chunk: Vector2i) -> Obstacle:
	var z := chunk.y * SIDE
	var works := MegacityWorks.new()
	works.site = _site((chunk.x + 0.5) * SIDE, 0.0, z)
	works.site.along = Vector3.BACK
	works.site.across = Vector3.RIGHT
	works.rail(has_trench(chunk))
	var o := Features.finish("rail", works.site.at, works.parts)
	return o


## The dice of what stands in a stretch of avenue, or null if nothing does.
func _feature_dice(chunk: Vector2i) -> RandomNumberGenerator:
	if has_trench(chunk) == has_cross(chunk): # where avenues meet all stays open
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([dice, chunk.x, chunk.y, 77])
	return null if rng.randf() > shape.busy else rng


## What kind that is, without building it. Safe from any thread.
func feature_kind(chunk: Vector2i) -> String:
	var rng := _feature_dice(chunk)
	return StationWorks.pick(shape.canyon, rng) if rng else ""


func _feature(chunk: Vector2i) -> Obstacle:
	var rng := _feature_dice(chunk)
	if rng == null:
		return null
	var z := (chunk.y + 0.5) * SIDE
	var site := _site((chunk.x + 0.5) * SIDE, 0.0, z)
	if not has_trench(chunk):
		site.along = Vector3.RIGHT
		site.across = Vector3.UP.cross(site.along)
	site.room = HALF * (_square(z) if has_trench(chunk) else 1.0)
	site.wall = site.room + 14.0
	return StationWorks.build(_works(), site, shape.canyon, rng)


## Nobody shoots here.
func zones_near(_at: Vector3) -> Array[Zone]:
	return []


# Getaway cars: they race along above the avenues' obstacles, and are worth a good shot ----------------------

func chase_at(trench: int, n: int, time: float) -> Vector3:
	var along := n * CHASE_EVERY + (_roll(trench + 40000, n) >> 12) % 3000 + CHASE_SPEED * time * (1.0 if n & 1 else -1.0)
	var u := (trench + 0.5) * SIDE + bend(along) + 58.0 * sin(along / 210.0 + n)
	return Vector3(u, CHASE_UP + 14.0 * sin(along / 130.0 + n * 2.0), along)


func ports_near(at: Vector3) -> Array[Zone]:
	return chases_near(at, Solid.clock)


func chases_near(at: Vector3, time: float) -> Array[Zone]:
	var out: Array[Zone] = []
	var whole := at + shift()
	var trench := roundi(((whole.x - bend(whole.z)) / SIDE - 0.5) / TRENCH) * TRENCH
	for way: float in [-1.0, 1.0]:
		var start := (whole.z - way * CHASE_SPEED * time) / CHASE_EVERY
		for n in range(floori(start) - 1, floori(start) + 2):
			if (n & 1 == 1) != (way > 0.0):
				continue
			var port := Zone.new()
			port.id = Vector3i(trench, n, 2)
			port.turret = chase_at(trench, n, time)
			out.append(port)
	return out
