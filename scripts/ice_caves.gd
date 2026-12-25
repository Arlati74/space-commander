class_name IceCaves
extends RefCounted
## Caves of blue ice over some stretches of canyon: an arched vault with columns to slalom,
## icicles that hang into the way and now and then one that breaks off. Any cold land can have
## them; it says which canyon by the `land` it passes, and builds nothing else in there.
## The parts follow the clock alone, so everybody sees the same.

const LONG := 3400.0 ## metres over which the noise that places them changes
const HIGH := 146.0 ## metres to the top of the vault
const FALLS_EVERY := 5.2 ## seconds from one falling icicle to the next at the same place
const ICE: Array[Color] = [Color("7fc4e6"), Color("9ad6f0"), Color("66b0da"), Color("b2e4f6")]
const DEEP := Color("3f8cc4")
const PALE := Color("d6f2fc")
const GEM: Array[Color] = [Color("58e6ff"), Color("7aa8ff"), Color("8affea")]

var _where := FastNoiseLite.new()
var _more: float ## noise above this has a roof
var _not_where: FastNoiseLite ## where this is above `_most` something else is built
var _most: float
var _built := {} ## chunk -> its piece of cave: it never changes, so drawing and flying share it
var _lock := Mutex.new()


func _init(seed_value: int, more: float, not_where: FastNoiseLite = null, most := 1.0) -> void:
	_more = more
	_not_where = not_where
	_most = most
	_where.seed = hash([seed_value, "ice caves"]) % 100000
	_where.frequency = 1.0 / LONG
	_where.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_where.fractal_type = FastNoiseLite.FRACTAL_NONE


## Is there ice overhead? For a place on the way. Not where canyons meet or widen.
func roofed(land: Surface, x: float, z: float) -> bool:
	return _where.get_noise_2d(x, z) > _more and absf(land._width.get_noise_2d(x, z)) < 0.3 and Surface._to_middle(land._forks, x, z) > 420.0 \
			and (_not_where == null or _not_where.get_noise_2d(x, z) < _most)


## Is any of the way around a place on it under ice, up to so many metres off?
func close_by(land: Surface, spot: Vector2, around: float) -> bool:
	if _where.get_noise_2d(spot.x, spot.y) < _more - 0.2 - around / 1500.0:
		return false
	var along := land._slope(spot).normalized().orthogonal()
	for far: float in [0.0, around, -around, around * 0.5, -around * 0.5]:
		var p := land._middle(spot + along * far)
		if roofed(land, p.x, p.y):
			return true
	return false


## How bright the ground is there, 1 outside.
func shade(land: Surface, x: float, z: float) -> float:
	if _where.get_noise_2d(x, z) < _more or not roofed(land, x, z):
		return 1.0
	return 1.0 - 0.28 * smoothstep(land._floor * 2.4, land._floor * 1.7, Surface._to_middle(land._paths, x, z))


func pieces(land: Surface, chunk: Vector2i) -> Array[Surface.Obstacle]:
	_lock.lock()
	var known: Variant = _built.get(chunk)
	_lock.unlock()
	if known != null:
		return known
	var out: Array[Surface.Obstacle] = []
	var middle := land.middle_of(chunk)
	if _where.get_noise_2d(middle.x, middle.y) > _more - 0.4:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([land.dice, chunk.x, chunk.y, 61])
		var parts: Array[Solid] = []
		var from := Vector3.INF
		var count := 0
		var side := 1.0 if (chunk.x + chunk.y) % 2 else -1.0
		for p in land._along_the_way(chunk):
			if not roofed(land, p.x, p.y):
				continue
			if from == Vector3.INF:
				from = Vector3(p.x, land.height(p.x, p.y), p.y)
			var slope := land._slope(p).normalized()
			_vault(parts, land, p, Vector3(slope.x, 0, slope.y), from, rng)
			if count == 3: # one thing to dodge in each chunk, by turns of three kinds
				_dodge(parts, land, p, Vector3(slope.x, 0, slope.y) * side, from, rng)
			count += 1
		if parts:
			out.append(Features.finish("ice_cave", from, parts))
	_lock.lock()
	if _built.size() > 500:
		_built.clear()
	_built[chunk] = out
	_lock.unlock()
	return out


static func _painted(part: Solid, color: Color, glow := 0.12) -> Solid:
	return part.painted(color, 0.0, glow)


## The arch over one place on the way, and the snow on top of it.
func _vault(out: Array[Solid], land: Surface, p: Vector2, across: Vector3, from: Vector3, rng: RandomNumberGenerator) -> void:
	var at := Vector3(p.x, land._hills.get_noise_2d(p.x, p.y) * 25.0, p.y) - from # without the bumps of the river bed
	var along := across.cross(Vector3.UP)
	var room := land.floor_at(p.x, p.y) + 6.0
	var last := [Vector3.ZERO, Vector3.ZERO]
	# Half an outline, as shares of the width and of the height
	var outline: Array[Vector2] = [Vector2(1.04, -0.12), Vector2(1.0, 0.34), Vector2(0.84, 0.68), Vector2(0.50, 0.92), Vector2(0.0, 1.0)]
	for n in outline.size():
		for s in 2:
			var side := 1.0 if s else -1.0
			var bump := rng.randf_range(-5.0, 5.0) if n in [1, 2, 3] else 0.0
			var here := at + across * side * (room * outline[n].x + bump) + Vector3(0, HIGH * outline[n].y + bump, 0)
			if n > 0:
				var tone := ICE[rng.randi() % 4]
				var plate := Landmarks._plate(last[s], here, along, 27.0, 7.0)
				out.append(_painted(plate, tone.lerp(DEEP, 0.55 - n * 0.12), 0.10 + 0.05 * n))
			last[s] = here
	# Snow from one wall of the canyon to the other, so that it is a hill from outside
	var wide := room + land.wall_at(p.x, p.y) * 1.0
	var snow := Color(land.shape.top)
	out.append(Solid.block(at + Vector3(0, HIGH + 20.0, 0), Vector3(wide, 15.0, 30.0), Basis(across, Vector3.UP, along)).painted(snow))
	for side: float in [-1.0, 1.0]: # where it ends, a front of broken ice
		if _is_open(land, p, along * side * 48.0):
			_front(out, at + along * side * 24.0, across, along * side, room, wide, snow, rng)
	# Ice that grows along the foot of the walls, and small icicles
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	var gem := GEM[rng.randi() % 3]
	var root := at + across * side * room * rng.randf_range(0.86, 0.95)
	root.y = land.height(from.x + root.x, from.z + root.z) - from.y - 4.0
	for k in 3:
		var way := (Vector3.UP - across * side * rng.randf_range(0.05, 0.6) + along * rng.randf_range(-0.6, 0.6)).normalized()
		var long := rng.randf_range(16, 32) * (1.0 if k == 0 else 0.6)
		_spike(out, root + along * (k - 1) * 7.0, way * long, long * 0.13 + 0.8, gem, 0.65)
	for k in 2:
		var aside := rng.randf_range(-0.55, 0.55)
		var top := at + across * aside * room + along * rng.randf_range(-16, 16) + Vector3(0, HIGH * (1.0 - 0.32 * absf(aside)) - 2.0, 0)
		_spike(out, top, Vector3.DOWN * rng.randf_range(12, 26), rng.randf_range(2.4, 4.0), PALE, 0.3)


func _is_open(land: Surface, p: Vector2, way: Vector3) -> bool:
	var there := land._middle(p + Vector2(way.x, way.z))
	return not roofed(land, there.x, there.y)


## Pillars of ice from the arch to the walls of the canyon, blocks along the top and teeth below.
static func _front(out: Array[Solid], at: Vector3, across: Vector3, outward: Vector3, room: float, wide: float, snow: Color, rng: RandomNumberGenerator) -> void:
	for side: float in [-1.0, 1.0]:
		var x := room * 0.99
		while x < wide + 10.0:
			var thick := rng.randf_range(15, 23)
			var share := (x - room) / maxf(wide - room, 1.0)
			var foot := at + across * side * (x + thick * 0.75) + outward * rng.randf_range(-8, 12)
			var pillar := _painted(Solid.bar(foot + Vector3(0, -30.0, 0), foot + Vector3(0, HIGH * rng.randf_range(0.86, 1.12) + 20.0 * share, 0), thick * 1.15, thick * 0.62), ICE[rng.randi() % 4].lerp(DEEP, rng.randf_range(0.1, 0.5)), 0.16)
			pillar.sides = 6
			out.append(pillar)
			x += thick * 1.35
	for n in 9:
		var aside := (n - 4) / 4.0
		var size := Vector3(room * 0.17, rng.randf_range(12, 24), rng.randf_range(10, 17))
		var turned := Basis(across, Vector3.UP, across.cross(Vector3.UP)) * Basis(Vector3(0, 0, 1), rng.randf_range(-0.2, 0.2) - aside * 0.25)
		out.append(Solid.block(at + across * aside * room * 1.05 + outward * rng.randf_range(0, 7) + Vector3(0, HIGH + 27.0 - 16.0 * aside * aside, 0), size, turned).painted(snow if n % 2 else ICE[n % 4], 0.0, 0.0 if n % 2 else 0.14))
	for n in 7:
		var aside := (n - 3) / 4.2 + rng.randf_range(-0.05, 0.05)
		_spike(out, at + across * aside * room + outward * 5.0 + Vector3(0, HIGH * (1.0 - 0.34 * aside * aside) + 2.0, 0), Vector3.DOWN * rng.randf_range(14, 34), rng.randf_range(3.0, 5.5), PALE, 0.3)


## A point of ice, or a crystal.
static func _spike(out: Array[Solid], root: Vector3, way: Vector3, thick: float, color: Color, glow: float, by: Solid.Motion = null) -> void:
	var stem := _painted(Solid.bar(root, root + way * 0.6, thick, thick * 0.72), color, glow).moving(by).with_buried(3)
	stem.sides = 6
	out.append(stem)
	var tip := _painted(Solid.bar(root + way * 0.6, root + way, thick * 0.72, 0.3), color.lightened(0.25), glow + 0.1).moving(by).with_buried(1)
	tip.sides = 6
	out.append(tip)


static func _dodge(out: Array[Solid], land: Surface, p: Vector2, across: Vector3, from: Vector3, rng: RandomNumberGenerator) -> void:
	var at := Vector3(p.x, land.height(p.x, p.y), p.y) - from
	var room := land.floor_at(p.x, p.y)
	match rng.randi() % 3:
		0: # a column, thin in the middle, where ice from above and below has met
			var foot := at + across * room * rng.randf_range(0.26, 0.48)
			var waist := foot + Vector3(0, HIGH * rng.randf_range(0.42, 0.58), 0)
			out.append(_painted(Solid.bar(foot - Vector3(0, 8, 0), waist, 19.0, 8.0), ICE[1], 0.28).with_buried(3))
			out.append(_painted(Solid.bar(waist, foot + Vector3(0, HIGH, 0), 8.0, 21.0), ICE[3], 0.28).with_buried(3))
		1: # great icicles from one side to the middle
			for k in 3:
				var aside := 0.62 - 0.3 * k
				_spike(out, at + across * room * aside + Vector3(0, HIGH * (1.0 - 0.32 * aside) - 2.0, 0), Vector3.DOWN * rng.randf_range(46, 74), 9.0 - k, PALE, 0.35)
		2: # one that shakes loose, falls and grows again
			var aside := rng.randf_range(0.1, 0.34)
			var long := 56.0
			var hang := at + across * room * aside + Vector3(0, HIGH * (1.0 - 0.32 * aside) - 2.0, 0)
			var fall := Solid.Motion.new()
			fall.hub = hang
			fall.pace = TAU / FALLS_EVERY
			fall.phase = rng.randf() * TAU
			fall.lively = true
			const STEPS := 26
			for k in STEPS + 1:
				var t := FALLS_EVERY * k / STEPS
				var y := long * (1.0 - smoothstep(0.0, 1.4, t))
				if t > 2.8 and t < 3.4: # it trembles
					y = -2.5 if k % 2 else 0.0
				elif t >= 3.4:
					y = -0.5 * 125.0 * pow(t - 3.4, 2.0)
				fall.path.append(hang + Vector3(0, maxf(y, -HIGH - 60.0), 0))
			_spike(out, hang, Vector3.DOWN * long, 9.5, PALE, 0.5, fall)
			# Where it comes down
			var mark := hang
			mark.y = land.height(from.x + hang.x, from.z + hang.z) - from.y
			var ring := _painted(Solid.bar(mark - Vector3(0, 3, 0), mark + Vector3(0, 1.6, 0), 17.0, 15.0), DEEP, 0.5)
			ring.sides = 9
			out.append(ring.soft())
