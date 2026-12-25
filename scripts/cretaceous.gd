class_name Cretaceous
extends Surface
## River valleys in the last days of the dinosaurs. Most of the way is held in: by gorges that
## wind, some of them roofed over, or by forests of giant conifers with lanes through them. Now
## and then it opens into a broad valley or a shallow sea; streams of lava run down the volcanoes
## on the plains. An asteroid comes down far away every few minutes, see Impact.

const SEA := -6.0 ## height of its water
const SHALLOW := 6.0 ## metres of water in most of it
const STREAM := 34.0 ## half the width of a lava stream's bed
const STREAM_DEEP := 13.0
const STREAMS := 3 ## on each volcano
const GORGE := 66.0 ## half the width of the floor of a gorge
const GORGE_WALL := 62.0 ## and the width of its slopes
const WOODED := 112.0 ## half the width of the valley floor in a forest
const LANE := 63.0 ## metres from the middle of a lane to the nearest trunks
const LOW := 0.36 ## how much of its height the land keeps in a forest
const CELLS := 12 ## a chunk is searched for its piece of the way in so many squares each way
const ROOF := 0.31 ## noise above this is roofed over, in a gorge

var impact := Impact.new() ## for the ship flown here; the AIs' copies never use theirs
var _seas := FastNoiseLite.new()
var _woods := FastNoiseLite.new()
var _opens := FastNoiseLite.new()
var _roofs := FastNoiseLite.new()
var _grown := {} ## chunk -> what grows there and what roofs it over: it never moves, so drawing and flying share it
var _lock := Mutex.new()


func _init(seed_value := 1, on := "cretaceous") -> void:
	for pair: Array in [[_seas, "seas", 7000.0], [_woods, "woods", 2900.0], [_opens, "opens", 3000.0], [_roofs, "roofs", 2100.0]]:
		pair[0].seed = hash([seed_value, pair[1]]) % 100000
		pair[0].frequency = 1.0 / pair[2]
		pair[0].noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		pair[0].fractal_type = FastNoiseLite.FRACTAL_NONE
	super(seed_value, on)
	_start_held_in()


## A flight begins where it feels like this land: between giant conifers or in a gorge, not out in the open.
func _start_held_in() -> void:
	for n in 60:
		var from := Vector2.from_angle(n * 2.4) * sqrt(n) * 900.0
		var held := true
		for around in 7:
			var spot := from + Vector2.from_angle(around * TAU / 6.0) * (600.0 if around < 6 else 0.0)
			held = held and sea(spot.x, spot.y) < 0.1 and (broad(spot.x, spot.y) < 0.1 or wood(spot.x, spot.y) > 0.9)
		if not held:
			continue
		var place := start_near(Vector3(from.x, 0, from.y) - shift())
		if place == Transform3D.IDENTITY:
			continue
		if ray(place.origin, -place.basis.z, 700.0) >= 600.0:
			start_at(place.translated(shift()))
			return


## The canyons wind more than elsewhere.
func _tune() -> void:
	_paths.fractal_type = FastNoiseLite.FRACTAL_FBM
	_paths.fractal_octaves = 2
	_paths.fractal_lacunarity = 3.6
	_paths.fractal_gain = 0.03


## 0 on land, 1 out at sea, and between them along the shore.
func sea(x: float, z: float) -> float:
	return smoothstep(0.42, 0.56, _seas.get_noise_2d(x, z))


## 1 where giant conifers stand on low land, 0 outside.
func wood(x: float, z: float) -> float:
	return smoothstep(0.06, 0.20, _woods.get_noise_2d(x, z))


## 1 where the valley is broad.
func broad(x: float, z: float) -> float:
	return smoothstep(0.36, 0.50, _opens.get_noise_2d(x, z))


func floor_at(x: float, z: float) -> float:
	var wide := _width.get_noise_2d(x, z)
	var usual := _usual(broad(x, z), wood(x, z))
	return usual.x * (1.0 + smoothstep(0.08, 0.42, absf(wide)) * (0.5 * usual.z if wide > 0.0 else _narrow - 1.0))


func wall_at(x: float, z: float) -> float:
	return _usual(broad(x, z), wood(x, z)).y


## Half the width of the floor, the width of the slopes, and how much of the changes in width are kept.
func _usual(open: float, trees: float) -> Vector3:
	var land := Vector3(lerpf(GORGE, _floor, open), lerpf(GORGE_WALL, _wall, open), lerpf(0.25, 1.0, open))
	return land.lerp(Vector3(WOODED, 95.0, 0.3), trees)


## As in Surface, but with a width that changes from place to place.
func _land(x: float, z: float) -> float:
	var s := _paths.get_noise_2d(x, z)
	var sx := _paths.get_noise_2d(x + 8.0, z) - s
	var sz := _paths.get_noise_2d(x, z + 8.0) - s
	s *= 8.0 / maxf(sqrt(sx * sx + sz * sz), _paths.frequency * 3.6)
	var f := _forks.get_noise_2d(x, z)
	var least := absf(f) / (_forks.frequency * 4.8)
	if least > 260.0 and least > absf(s):
		f = least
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
	var usual := _usual(broad(x, z), wood(x, z))
	var here := usual.x
	var wall := usual.y
	var closer := _rim - here - wall * 1.6 # mountains stand nearer to a gorge
	var wide := _width.get_noise_2d(x, z)
	var out := d - here
	var side := absf(wide)
	if side > 0.08:
		out -= here * smoothstep(0.08, 0.42, side) * (0.5 * usual.z if wide > 0.0 else _narrow - 1.0)
	if side > 0.17:
		var away := signf(wide) * smoothstep(0.17, 0.62, side) * (here + wall + 268.0)
		out = minf(out, (absf(s - away) - (70.0 + 48.0 * smoothstep(0.17, 0.34, side)) * lerpf(0.66, 1.0, usual.z)) * wall / 75.0)
	d = minf(d, maxf(out, 0.0) + here) + closer
	if out > wall + 185.0:
		return _top(x, z, d, plain, hills, rough)
	var gully := _gully.get_noise_2d(x, z)
	if out > 0.0:
		var cut := 1.0 - absf(gully) * 3.0
		if cut > 0.0:
			out -= minf(out, 210.0) * 0.78 * cut * _gullies * usual.z
	var rise := (out + rough * 16.0 * minf(wall / 100.0, 1.0)) / wall
	if rise >= 1.0:
		return _top(x, z, d, plain, hills, rough)
	var bed := hills * 25.0 + rough * 5.0
	if rise < 0.42:
		var swing := clampf(gully, -0.6, 0.6) * _floor * 0.8 * minf(here / 100.0, 1.0)
		var off := minf(absf(s - swing), absf(f - swing))
		if off < RIVER * 1.4:
			bed -= RIVER_DEEP * (1.0 - smoothstep(RIVER * 0.6, RIVER * 1.4, off))
	if rise <= 0.0:
		return bed + (_rough.get_noise_2d(x * 3.1, z * 3.1) * 1.2 if detailed else 0.0)
	var ledge := 0.5 + gully * 0.3
	var up := ledge * smoothstep(0.0, 0.42, rise) + (1.0 - ledge) * smoothstep(0.55, 1.0, rise)
	var y := lerpf(bed, _top(x, z, d, plain, hills, rough), up)
	if detailed:
		y += _rough.get_noise_2d(x * 2.7, z * 2.7) * 26.0 * up * (1.0 - up) * 4.0 + _rough.get_noise_2d(x * 3.1, z * 3.1) * 1.2
	return y


## Water may be drawn anywhere on the floor: it only shows where the river has cut below it.
func _to_river(_to_path: float, _to_fork: float, _gully_there: float) -> float:
	return 0.0


func height(x: float, z: float) -> float:
	var out := sea(x, z)
	if out >= 1.0:
		return _sea_bed(x, z)
	var y := _lowered(_land(x, z), wood(x, z))
	return y if out <= 0.0 else lerpf(y, _sea_bed(x, z), out)


static func _lowered(y: float, trees: float) -> float:
	return y * (1.0 - trees * (1.0 - LOW)) if y > 0.0 else y


## Sandbanks and low islands.
func _sea_bed(x: float, z: float) -> float:
	var bank := smoothstep(0.30, 0.62, _gully.get_noise_2d(x * 1.7 + 3000.0, z * 1.7)) * 26.0
	return SEA - SHALLOW + _rough.get_noise_2d(x, z) * 3.0 + bank + (_rough.get_noise_2d(x * 3.1, z * 3.1) * 1.2 if detailed else 0.0)


func _alone(x: float, z: float, px: float, pz: float, far: float, roll: int, d: float, y: float, hill: float, rough: float) -> float:
	if _woods.get_noise_2d(x - px, z - pz) > -0.12: # too close to a forest for a volcano
		return y + hill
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
		return lerpf(_lowered(_hills.get_noise_2d(x, z) * 25.0 + SEA, wood(x, z)), SEA, out)
	var trees := wood(x, z)
	if trees > 0.0 and ground_there >= 60.0: # no volcanoes there
		return DRY
	var level := super(x, z, ground_there)
	if ground_there < 60.0 and level != DRY:
		return _lowered(level, trees)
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
		var trees := wood(site.at.x, site.at.z)
		if site.room <= 0.0:
			return {} if trees > 0.0 else shape.open
		if trees > 0.7:
			return shape.wood
		return shape.gorge if broad(site.at.x, site.at.z) < 0.5 else shape.canyon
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
	if not Rect2(Vector2(chunk) * CHUNK * CELL, Vector2.ONE * CHUNK * CELL).has_point(spot) or sea(spot.x, spot.y) > 0.0 or _woods.get_noise_2d(spot.x, spot.y) > -0.12:
		return Vector3.INF
	var pit := _pit(((roll >> 30) & 1023) / 1023.0)
	if pit.x > 0.5 or minf(_to_middle(_paths, spot.x, spot.y), _to_middle(_forks, spot.x, spot.y)) < _rim + 390.0:
		return Vector3.INF
	return Vector3(spot.x, height(spot.x, spot.y), spot.y)


## On the little map: the floor of a valley, or the lanes through a forest.
func is_floor(x: float, z: float) -> bool:
	var wx := x + origin.x * CELL
	var wz := z + origin.y * CELL
	if wood(wx, wz) > 0.5 and sea(wx, wz) < 0.5:
		return lane(wx, wz) < LANE
	return super(x, z)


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


# What holds the way in -----------------------------------------------------------------------------

## Metres to the middle of the nearest way.
func lane(x: float, z: float) -> float:
	return minf(_to_middle(_paths, x, z), _to_middle(_forks, x, z))


## 1 under a roof of rock, 0 in the open, and between them by its ends. For a place on the way.
func roofed(x: float, z: float) -> float:
	var under := smoothstep(ROOF, ROOF + 0.05, _roofs.get_noise_2d(x, z))
	if under <= 0.0 or wood(x, z) > 0.0 or broad(x, z) > 0.0 or sea(x, z) > 0.0:
		return 0.0
	return under if absf(_width.get_noise_2d(x, z)) < 0.42 and _to_middle(_forks, x, z) > 330.0 else 0.0


func shade(x: float, z: float) -> float:
	var trees := wood(x, z)
	if trees > 0.0:
		return 1.0 - 0.34 * trees * smoothstep(LANE * 0.7, LANE * 1.3, lane(x, z)) * (1.0 - sea(x, z))
	var under := roofed(x, z)
	return 1.0 - 0.36 * under * smoothstep(GORGE * 3.4, GORGE * 2.5, _to_middle(_paths, x, z)) if under > 0.0 else 1.0


## Under the roof of a cave?
func in_cave(at: Vector3) -> bool:
	var whole := at + shift()
	return whole.y < 150.0 and roofed(whole.x, whole.z) > 0.5


func obstacles(chunk: Vector2i) -> Array[Obstacle]:
	var out: Array[Obstacle] = []
	out.append_array(super(chunk))
	out.append_array(_growth(chunk))
	return out


## Something from CretaceousWorks, unless rock hangs over the way there.
func _feature(chunk: Vector2i) -> Obstacle:
	var spot := _middle(middle_of(chunk))
	if _in_main_canyon(chunk, spot):
		var along := _slope(spot).normalized().orthogonal() * 170.0
		for p: Vector2 in [spot, spot + along, spot - along]:
			if roofed(p.x, p.y) > 0.0:
				return null
	return super(chunk)


## Single spires only stand where there is room for them.
func _spires(chunk: Vector2i) -> Array[Obstacle]:
	var middle := middle_of(chunk)
	if broad(middle.x, middle.y) < 1.0 or wood(middle.x, middle.y) > 0.0:
		return []
	return super(chunk)


## The trees and the roofs of a chunk.
func _growth(chunk: Vector2i) -> Array[Obstacle]:
	_lock.lock()
	var known: Variant = _grown.get(chunk)
	_lock.unlock()
	if known != null:
		return known
	var out: Array[Obstacle] = []
	var middle := middle_of(chunk)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([dice, chunk.x, chunk.y, 41])
	var spots := _along_the_way(chunk)
	var roof: Array[Solid] = []
	var from := Vector3.INF
	for p in spots:
		if roofed(p.x, p.y) > 0.0:
			if from == Vector3.INF:
				from = Vector3(p.x, height(p.x, p.y), p.y)
			var across := _slope(p).normalized()
			CretaceousWorks.roof(roof, self, p, Vector3(across.x, 0, across.y), from, rng)
		elif wood(p.x, p.y) > 0.5 and sea(p.x, p.y) <= 0.0:
			var across := _slope(p).normalized()
			for side: float in [-1.0, 1.0]: # the wall of trunks beside the lane
				_plant(out, p + across * side * rng.randf_range(LANE + 5.0, LANE + 17.0) + across.orthogonal() * rng.randf_range(-7, 7), rng, 1.0)
	if roof:
		out.append(Features.finish("cave", from, roof))
	if wood(middle.x, middle.y) > 0.0 or out:
		var side := CHUNK * CELL
		for x in 8:
			for z in 8:
				var p := (Vector2(chunk) + (Vector2(x, z) + Vector2(rng.randf(), rng.randf())) / 8.0) * side
				if rng.randf() > 0.62:
					continue
				var d := lane(p.x, p.y)
				if d > LANE + 34.0 and (d < 230.0 or rng.randf() < 0.42) and wood(p.x, p.y) > 0.5 and sea(p.x, p.y) <= 0.0:
					_plant(out, p, rng, 0.85)
	_lock.lock()
	if _grown.size() > 500:
		_grown.clear()
	_grown[chunk] = out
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


func _plant(out: Array[Obstacle], p: Vector2, rng: RandomNumberGenerator, size: float) -> void:
	if lane(p.x, p.y) < LANE:
		return
	var y := height(p.x, p.y)
	if y > 190.0 or y < 0.0 and water(p.x, p.y, y) > y:
		return
	out.append(Features.finish("conifer", Vector3(p.x, y - 5.0, p.y), CretaceousWorks.conifer(rng, size)))
