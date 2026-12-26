class_name RealSurfaceView
extends SurfaceView
## The endless land in the realistic style: rounded, textured ground with clouds
## above, stones strewn about, trees, and shadows under the ships.

const STONES_SEEN := 1700.0 ## metres: beyond that they are smaller than a pixel or two

var _real: Dictionary
var _stones: Array[Mesh] = []
var _far_stones: Array[Mesh] = []
var _tree: Mesh
var _stone_material: ShaderMaterial
var _tree_material: ShaderMaterial
var _sky_material: ShaderMaterial
var _heights := {} ## chunk -> its coarse heights
var _heights_lock := Mutex.new()


func _rings() -> Array[Vector2]:
	return [Vector2(2.3, 1), Vector2(4.8, 2), Vector2(8.4, 4), Vector2(EDGE, 8)]


func _cell() -> float:
	return Surface.CELL * 0.5


func _dress_up() -> void:
	_looks_toward_sun = PackedFloat32Array([22, 45, 72, 105, 145, 190, 245, 310, 390, 490, 620, 800])
	_real = _look.real
	var colors := {}
	for pair: Array in [["rock", "stone"], ["top", "plain"], ["bed", "river"], ["peak", "summit"]]:
		colors[pair[0] + "_dark"] = Color(_real[pair[1]][0])
		colors[pair[0] + "_light"] = Color(_real[pair[1]][1])
	_ground_material = _material(load("res://shaders/real_ground.gdshader"), colors)
	for pair: Array in [["rock", "rock"], ["top", _real.surfaces[0]], ["bed", _real.surfaces[1]], ["peak", _real.surfaces[2]], ["noise", "noise"]]:
		_ground_material.set_shader_parameter(pair[0], Style.texture(pair[1]))
	_ground_material.set_shader_parameter("top_other", _mix[0])
	_ground_material.set_shader_parameter("bed_other", _mix[1])
	_ground_material.set_shader_parameter("layers", _real.layers)
	_ground_material.set_shader_parameter("moss", _real.get("moss", 0.0))
	_ground_material.set_shader_parameter("depth", Surface.DEPTH)
	_ground_material.set_shader_parameter("peaks", _look.peaks)
	_ground_material.set_shader_parameter("molten", Color(_real.get("molten", "000000")))
	_ground_material.set_shader_parameter("bed_rough", 0.28 if _real.surfaces[1] == "ice" else 0.95)
	_ground_material.set_shader_parameter("peak_rough", 0.62 if _real.surfaces[2] == "snow" else 0.95)
	_stone_material = _material(load("res://shaders/real_boulder.gdshader"), {"surface": Style.texture("rock"), "dark_tone": Color(_real.stone[0]), "light_tone": Color(_real.stone[1])})
	for n in 3:
		_stones.append(MeshKit.smooth_rock(n * 5 + 2, 2, 0.9))
		_far_stones.append(MeshKit.smooth_rock(n * 5 + 2, 1, 0.9))
	_paint_material = _material(load("res://shaders/real_feature.gdshader"), {"stone": Style.texture("rock"), "plate": Style.texture("hull")})
	_scenery_material = _material(load("res://shaders/real_scenery.gdshader"), {"noise": Style.texture("noise")})
	for kind: String in _look.scenery:
		if kind != "boulder" and not (kind == "fir" and _real.trees > 0): # it has better ones of its own
			_scenery[kind] = Scenery.mesh(kind, _look, false)
			_fine_scenery[kind] = Scenery.mesh(kind, _look, true)
	if _look.has("water"):
		var w: Dictionary = _look.water
		_water_material = _material(load("res://shaders/real_water.gdshader"), {"noise": Style.texture("noise"), "sun": _sun, "sun_light": Color(_real.sun), "sky_light": Color(_real.ambient),
			"horizon": Color(_real.air[1]), "zenith": Color(_real.air[0]), "tone": Color(w.tone), "deep": Color(w.deep), "glow": w.glow, "shine": w.shine, "lava_above": lava_above()})
	if _real.trees > 0:
		_tree = _make_tree()
		_tree_material = _material(load("res://shaders/real_tree.gdshader"))


func _add_sky() -> void:
	_real = _look.real
	var horizon := Color(_real.air[1])
	var zenith := Color(_real.air[0])
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = horizon
	var air := ProceduralSkyMaterial.new()
	air.sky_top_color = zenith
	air.sky_horizon_color = horizon
	air.ground_horizon_color = horizon.lerp(Color(_real.plain[1]), 0.5)
	air.ground_bottom_color = Color(_real.plain[0])
	_reflect(air)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(_real.ambient)
	environment.ambient_light_energy = 0.85
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_light_color = horizon
	environment.fog_density = 1.0
	environment.fog_sky_affect = 0.0
	environment.fog_sun_scatter = 0.12
	environment.fog_depth_begin = 200.0
	environment.fog_depth_end = (EDGE - 1.0) * SIDE
	environment.fog_depth_curve = 1.0
	_add_sun(_sun, Color(_real.sun))
	_soften(1.75, 420.0)
	var dome := SphereMesh.new()
	dome.radius = 10500.0
	dome.height = 21000.0
	_sky_material = _material(load("res://shaders/real_day_sky.gdshader"), {"horizon": horizon, "zenith": zenith, "sun_light": Color(_real.sun), "sun": _sun, "cover": _real.cover, "aurora": _look.get("aurora", 0.0) * 0.7, "noise": Style.texture("noise")})
	_show_sky(dome, _sky_material)
	var ball := SphereMesh.new()
	ball.radius = _look.get("moon_size", 1250.0) * 0.88
	ball.height = ball.radius * 2.0
	var pale := Color(_look.moon)
	var tones := PackedColorArray([pale.darkened(0.55), pale.darkened(0.4), pale.darkened(0.2), pale, pale.lightened(0.3)])
	var moon := _show(ball, _material(load("res://shaders/real_planet.gdshader"), {"colors": tones, "clouds": 0.0, "craters": 1.0, "haze": 0.45, "sky": zenith.lerp(horizon, 0.45), "noise": Style.texture("noise")}), _far)
	moon.position = Vector3(-_sun.x, 0.36, -_sun.z).normalized().rotated(Vector3.UP, 0.7) * 9000.0


func follow(eye: Vector3, velocity: Vector3) -> void:
	super(eye, velocity)
	var whole := eye + _land.shift()
	_sky_material.set_shader_parameter("shift", Vector2(fposmod(whole.x, 21000.0), fposmod(whole.z, 21000.0)))


func _place_extras(job: Job, piece: MeshInstance3D) -> void:
	super(job, piece)
	for n in job.extras.size():
		if job.extras[n].is_empty():
			continue
		if n == 3:
			_crowd(piece, job.chunk, job.extras[n], _tree, _tree, _tree_material, 0.0)
		else:
			_crowd(piece, job.chunk, job.extras[n], _stones[n], _far_stones[n], _stone_material, STONES_SEEN)


func _shape_up(job: Job) -> void:
	job.indexed = true
	job.painted.indexed = true


func _draw_part(job: Job, part: Solid, foot: Vector3) -> void:
	_real_part(job, part, foot, Vector2.ZERO)


# On other threads ----------------------------------------------------------------------------------

func _build(job: Job) -> void:
	job.far = job.step > 2
	job.indexed = true
	job.painted.indexed = true
	var cell := _cell() * job.step
	var n := roundi(SIDE / cell)
	var from := Vector2(job.chunk) * SIDE
	var wide := n + 3 # one more point all round, for the slopes at the edge
	var heights := PackedFloat32Array()
	heights.resize(wide * wide)
	for z in wide:
		for x in wide:
			heights[z * wide + x] = _land.height(from.x + (x - 1) * cell, from.y + (z - 1) * cell)
	var row := n + 1
	var skip := 2 if job.step == 1 else 1
	var sunny := _sun_over(from, heights, wide, cell, skip)
	if skip == 2:
		_fill_between(sunny, row)
	var shades := PackedFloat32Array()
	for z in row:
		for x in row:
			shades.append(_land.shade(from.x + x * cell, from.y + z * cell))
	_roof_over(sunny, shades)
	job.points.resize(row * row)
	job.normals.resize(row * row)
	job.colors.resize(row * row)
	for z in row:
		for x in row:
			var i := z * row + x
			var h := (z + 1) * wide + x + 1
			job.points[i] = Vector3(x * cell, heights[h], z * cell)
			job.normals[i] = Vector3(heights[h - 1] - heights[h + 1], cell * 2.0, heights[h - wide] - heights[h + wide]).normalized()
			job.colors[i] = Color(shades[i], shades[i], shades[i], sunny[i])
	for z in n:
		for x in n:
			var i := z * row + x
			job.order.append_array([i, i + 1, i + row, i + row + 1, i + row, i + 1])
	# A hem hanging down all round hides cracks between coarse and fine chunks.
	for line: Array in [[0, 1], [n * row, 1], [0, row], [n, row]]:
		var start := job.points.size()
		for k in row:
			var i: int = line[0] + k * line[1]
			job.points.append(job.points[i] - Vector3(0, cell * 1.5, 0))
			job.normals.append(job.normals[i])
			job.colors.append(job.colors[i])
			if k < n:
				job.order.append_array([i, i + line[1], start + k, i + line[1], start + k + 1, start + k])
	for o in _land.obstacles(job.chunk):
		if o.kind:
			_hang_lamp(job, o, from)
			for part in o.parts:
				if job.step > 1 and _land.trims and part.motion == null and part.size() < 5.0 * job.step:
					continue # too small to see from there
				_real_part(job, part, o.at - Vector3(from.x, 0, from.y), from)
		elif o.radius > 0.0:
			_real_spire(job, o, from)
		else:
			_real_bridge(job, o, from)
	for puff in _smoke(job.chunk):
		_real_part(job, puff, Vector3(-from.x, 0, -from.y), from)
	var ups := PackedFloat32Array()
	ups.resize(row * row)
	for i in row * row:
		ups[i] = job.points[i].y
	_outline(job, ups, n, cell)
	_fill_water(job, from, ups, sunny, n, cell)
	if job.step <= 2:
		_strew(job, from, ups, sunny, n, cell)
		_scatter(job, from, ups, sunny, n, cell)


## Heights every CELL metres over a chunk, kept for the shadows that hills throw across several others.
func _coarse(chunk: Vector2i) -> PackedFloat32Array:
	_heights_lock.lock()
	var known: PackedFloat32Array = _heights.get(chunk, PackedFloat32Array())
	_heights_lock.unlock()
	if known:
		return known
	const ROW := Surface.CHUNK + 1
	known.resize(ROW * ROW)
	for z in ROW:
		for x in ROW:
			known[z * ROW + x] = _land.height(chunk.x * SIDE + x * Surface.CELL, chunk.y * SIDE + z * Surface.CELL)
	_heights_lock.lock()
	if _heights.size() > 900:
		_heights.clear()
	_heights[chunk] = known
	_heights_lock.unlock()
	return known


## The sun on every `skip`th corner of a chunk's ground, as from `_sunlit`. Farther than a few steps away the
## coarse heights will do: they cost a fraction of working out the land there again for every corner.
func _sun_over(from: Vector2, heights: PackedFloat32Array, wide: int, cell: float, skip: int) -> PackedFloat32Array:
	const ROW := Surface.CHUNK + 1
	const EXACT := 40.0
	var row := wide - 2
	var out := PackedFloat32Array()
	out.resize(row * row)
	var highest: float = Surface.DEPTH + 100.0 + _look.peaks
	var tiles := {}
	for z in range(0, row, skip):
		for x in range(0, row, skip):
			var px := from.x + x * cell
			var py := heights[(z + 1) * wide + x + 1]
			var pz := from.y + z * cell
			var light := 1.0
			for away in _looks_toward_sun:
				var y := py + _sun.y * away
				if y > highest:
					break
				var wx := px + _sun.x * away
				var wz := pz + _sun.z * away
				var there: float
				if away < EXACT:
					there = _land.height(wx, wz)
				else:
					var chunk := Vector2i(floori(wx / SIDE), floori(wz / SIDE))
					if not tiles.has(chunk):
						tiles[chunk] = _coarse(chunk)
					var tile: PackedFloat32Array = tiles[chunk]
					var u := (wx - chunk.x * SIDE) / Surface.CELL
					var v := (wz - chunk.y * SIDE) / Surface.CELL
					var gx := mini(int(u), Surface.CHUNK - 1)
					var gz := mini(int(v), Surface.CHUNK - 1)
					var i := gz * ROW + gx
					u -= gx
					v -= gz
					there = lerpf(lerpf(tile[i], tile[i + 1], u), lerpf(tile[i + ROW], tile[i + ROW + 1], u), v)
				light = minf(light, 1.0 - (there - y) / (6.0 + away * 0.10))
				if light <= 0.0:
					light = 0.0
					break
			out[z * row + x] = light
	return out


func _fill_between(sunny: PackedFloat32Array, row: int) -> void:
	for z in row:
		for x in row:
			if x % 2 or z % 2:
				var a := (z - z % 2) * row + x - x % 2
				var right := x % 2 * 2
				var down := z % 2 * 2 * row
				sunny[z * row + x] = (sunny[a] + sunny[a + right] + sunny[a + down] + sunny[a + right + down]) / 4.0


## Adds a tube of rings, rounded by shared corners, with slopes taken from the shape.
func _tube(job: Shape, rings: Array[PackedVector3Array], lights: PackedFloat32Array, tone := Color.WHITE) -> void:
	var start := job.points.size()
	var round_ := rings[0].size()
	for r in rings.size():
		var middle := Vector3.ZERO
		for p in rings[r]:
			middle += p / round_
		for i in round_:
			var along := rings[mini(r + 1, rings.size() - 1)][i] - rings[maxi(r - 1, 0)][i]
			var around := rings[r][(i + 1) % round_] - rings[r][posmod(i - 1, round_)]
			var normal := around.cross(along)
			if normal.length_squared() < 0.0001:
				normal = along
			normal = normal.normalized()
			if rings.size() > 2 and rings[r][0].distance_squared_to(rings[r][round_ / 2]) < 1.0 and (r == 0 or r == rings.size() - 1): # a closed end faces outward
				var beside := rings[1] if r == 0 else rings[r - 1]
				normal = (middle - (beside[0] + beside[round_ / 2]) * 0.5).normalized()
			elif normal.dot(rings[r][i] - middle) < 0.0:
				normal = -normal
			job.points.append(rings[r][i])
			job.normals.append(normal)
			job.colors.append(Color(tone, lights[r]))
	for r in rings.size() - 1:
		var from_point := rings[r][0] == rings[r][1] # a ring drawn together to a point has no width
		var to_point := rings[r + 1][0] == rings[r + 1][1]
		for i in round_:
			var a := start + r * round_ + i
			var b := start + r * round_ + (i + 1) % round_
			if not from_point:
				job.order.append_array([a, b, a + round_])
			if not to_point:
				job.order.append_array([b, b + round_, a + round_])


func _real_spire(job: Job, o: Surface.Obstacle, from: Vector2) -> void:
	var foot := o.at - Vector3(from.x, 0, from.y)
	var rings: Array[PackedVector3Array] = []
	var lights := PackedFloat32Array()
	var levels := 12
	for level in levels + 1:
		var up := float(level) / levels
		var ring := PackedVector3Array()
		var narrow := lerpf(1.0, 0.45, up) * (0.90 + 0.10 * sin(up * 17.0 + o.at.x))
		if level == levels:
			narrow *= 0.45
		for side in 14:
			var way := o.basis * Vector3.RIGHT.rotated(Vector3.UP, TAU * side / 14.0)
			var bulge := 0.94 + 0.13 * sin(side * 2.7 + o.at.z) * cos(up * 9.0 + side) 
			ring.append(foot + way * o.radius * narrow * bulge + Vector3(0, o.height * up, 0))
		rings.append(ring)
		lights.append(_sunlit(from, foot + Vector3(0, o.height * up + 4.0, 0)))
	var tip := PackedVector3Array()
	tip.resize(14)
	tip.fill(foot + Vector3(0, o.height + 2.0, 0))
	rings.append(tip)
	lights.append(lights[-1])
	_tube(job, rings, lights)


func _real_bridge(job: Job, o: Surface.Obstacle, from: Vector2) -> void:
	var place := Transform3D(o.basis, o.at - Vector3(from.x, 0, from.y) + Vector3(0, o.height, 0))
	var light := _sunlit(from, place.origin + Vector3(0, o.half.y + 2.0, 0))
	var rings: Array[PackedVector3Array] = []
	var lights := PackedFloat32Array()
	for i in 29:
		var t := i / 14.0 - 1.0
		var foot := pow(absf(t), 4.0) * 80.0 # thicker where it meets the walls
		var ring := PackedVector3Array()
		for side in 14:
			var a := TAU * side / 14.0
			# A rounded box
			var c := Vector2(signf(cos(a)) * pow(absf(cos(a)), 0.5), signf(sin(a)) * pow(absf(sin(a)), 0.5))
			var worn := 0.93 + 0.07 * sin(i * 1.9 + side * 2.3 + o.at.x)
			ring.append(place * Vector3(t * o.half.x, c.y * o.half.y * worn - (foot if c.y < 0.0 else 0.0), c.x * o.half.z * worn))
		rings.append(ring)
		lights.append(light)
	_tube(job, rings, lights)


## One solid part of an obstacle: rounded if it is rock, sharp-edged if it was built.
func _real_part(job: Job, part: Solid, foot: Vector3, from: Vector2) -> void:
	var ball := part.a == part.b and part.box == Vector3.ZERO
	if part.rough < 0.3 and (part.box != Vector3.ZERO or (part.sides < 7 and not ball)): # beams and crystals too
		_part(job, part, foot, from)
		return
	var into := _shape_for(job, part, foot)
	var rings: Array[PackedVector3Array] = []
	var lights := PackedFloat32Array()
	var place := foot + part.a
	var coarse := job.step >= 4
	if part.box != Vector3.ZERO: # a rounded block, standing on its thickest side
		var sides := 8 if coarse else 14 if job.step == 1 else 10
		var levels := 4 if coarse else 9 if job.step == 1 else 7
		for level in levels + 1:
			var angle := PI * (float(level) / levels - 0.5)
			var wide := pow(maxf(cos(angle), 0.0), 0.35)
			var ring := PackedVector3Array()
			for side in sides:
				var a := TAU * side / sides
				var c := Vector2(signf(cos(a)) * pow(absf(cos(a)), 0.5), signf(sin(a)) * pow(absf(sin(a)), 0.5)) * wide
				var worn := 1.0 - part.rough * 0.07 * (1.0 + sin(level * 1.9 + side * 2.3 + foot.x))
				ring.append(place + part.basis * (Vector3(c.x * worn, sin(angle), c.y * worn) * part.box))
			rings.append(ring)
			lights.append(1.0)
		lights.fill(_sunlit(from, place + Vector3(0, part.box.length() + 2.0, 0)))
	else:
		var way := Vector3.UP if ball else (part.b - part.a).normalized()
		var length := part.a.distance_to(part.b)
		var right := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
		var up := right.cross(way)
		var far := job.step >= 8
		var sides := (5 if part.buried else 6) if far else 6 if coarse else 12 if job.step == 1 else 9
		var bands := clampi(roundi(length / maxf(part.ra, part.rb)), 1, (1 if part.buried else 2) if far else 3 if coarse else 8 if job.step == 1 else 5) if part.rough > 0.3 and not ball else 1
		var ends := [[-0.95, 0.02], [-0.8, 0.45], [-0.45, 0.82]] if part.rough > 0.3 and not part.flat else [[0.0, 0.0]]
		var leafy := ball and part.rough > 0.9 and not coarse
		if leafy:
			ends = [[-1.0, 0.05], [-0.92, 0.38], [-0.74, 0.67], [-0.47, 0.88], [-0.16, 0.99]]
			sides = 15 if job.step == 1 else 11
		elif ball:
			ends = [[-1.0, 0.05], [-0.8, 0.6], [-0.45, 0.89]]
		var hidden := 3 if coarse and part.buried else part.buried # nobody sees far trees from below
		var spots: Array[Vector3] = [] # along the bar, in rounded ends, share of the radius
		for end: Array in ends if not hidden & 1 else []:
			spots.append(Vector3(0.0, end[0], end[1]))
		for band in bands + 1:
			spots.append(Vector3(float(band) / bands, 0.0, 1.0))
		for n in range(ends.size() - 1 if not hidden & 2 else -1, -1, -1):
			spots.append(Vector3(1.0, -ends[n][0], ends[n][1]))
		for spot in spots:
			var radius := lerpf(part.ra, part.rb, spot.x)
			var middle := place.lerp(foot + part.b, spot.x) + way * radius * spot.y
			var ring := PackedVector3Array()
			for side in sides:
				var a := TAU * side / sides
				var worn := 1.0 - part.rough * 0.07 * (1.0 + sin(side * 2.7 + middle.x * 0.13) * cos(middle.y * 0.11 + middle.z * 0.13 + side))
				if leafy: # ragged like foliage
					worn = 0.76 + 0.34 * fposmod(sin(side * 12.9 + rings.size() * 78.2 + place.x) * 437.5, 1.0)
				ring.append(middle + (right * cos(a) + up * sin(a)) * radius * spot.z * worn)
			rings.append(ring)
		_light_rings(job, from, place, foot + part.b, spots, part, lights)
	var leaves := ball and part.rough > 0.9
	_tube(into, rings, lights, part.tint if part.tint.a > 0.0 else Color(part.shade, part.shade, part.shade))
	if part.tint.a > 0.0:
		into.extra.resize(into.points.size())
		var first := into.points.size() - rings.size() * rings[0].size()
		for n in range(first, into.points.size()):
			into.extra[n] = Vector2(part.glow, 2.0 if leaves else part.rough)


## The sun on the rings of a bar. Five looks along it are enough, however many rings it has.
func _light_rings(job: Job, from: Vector2, a: Vector3, b: Vector3, spots: Array[Vector3], part: Solid, lights: PackedFloat32Array) -> void:
	const LOOKS := 5
	var way := Vector3.UP if a == b else (b - a).normalized()
	var some := PackedFloat32Array()
	for n in spots.size():
		var looks := spots.size() <= LOOKS
		if looks or n < LOOKS:
			var at := n if looks else roundi(n * (spots.size() - 1.0) / (LOOKS - 1))
			var radius := lerpf(part.ra, part.rb, spots[at].x)
			some.append(_lit(job, from, a.lerp(b, spots[at].x) + way * radius * spots[at].y + Vector3(0, radius + 3.0, 0)))
	for n in spots.size():
		if spots.size() <= LOOKS:
			lights.append(some[n])
			continue
		var t := n * (LOOKS - 1.0) / (spots.size() - 1)
		var k := mini(int(t), LOOKS - 2)
		lights.append(lerpf(some[k], some[k + 1], t - k))


## Stones and trees, more of them where the ground is flat enough.
func _strew(job: Job, from: Vector2, ups: PackedFloat32Array, sunny: PackedFloat32Array, points: int, cell: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_land.dice, job.chunk.x, job.chunk.y, 5])
	job.extras = [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	for n in _real.boulders + _real.trees:
		var x := rng.randf() * SIDE
		var z := rng.randf() * SIDE
		var size := rng.randf_range(0.5, 1.0) * pow(rng.randf(), 3.0) * 7.0 + 0.8
		var turn := rng.randf() * TAU
		var kind := rng.randi() % 3
		var g := _level(ups, points, cell, x, z)
		if _in_water(job, x, z, g):
			continue
		var slope := Vector2(_level(ups, points, cell, minf(x + 6.0, SIDE), z) - g, _level(ups, points, cell, x, minf(z + 6.0, SIDE)) - g).length() / 6.0
		var basis := Basis(Vector3.UP, turn)
		if n >= _real.boulders:
			if slope > 0.55 or g < 130.0 or _land.patches(from.x + x, from.y + z) < rng.randf_range(-0.3, 0.15) or g > Surface.DEPTH + _look.peaks * 0.34:
				continue
			kind = 3
			size = rng.randf_range(0.7, 1.35)
			basis = basis.scaled(Vector3(size, size * rng.randf_range(0.9, 1.25), size))
			g -= 0.8
		elif slope > 0.8:
			continue
		else:
			basis = basis.scaled(Vector3(size, size * rng.randf_range(0.5, 0.9), size))
			g -= size * 0.12
		var sun := sunny[roundi(z / cell) * (points + 1) + roundi(x / cell)]
		job.extras[kind].append_array([basis.x.x, basis.y.x, basis.z.x, x, basis.x.y, basis.y.y, basis.z.y, g, basis.x.z, basis.y.z, basis.z.z, z, 1.0, 1.0, 1.0, sun])


## A fir: ragged skirts of branches around a trunk, about 13 m tall.
static func _make_tree() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	for level in 5:
		var low := 1.6 + level * 2.1
		var high := low + 3.6
		var wide := 3.3 - level * 0.58
		for side in 9:
			var a := TAU * (side + level * 0.4) / 9.0
			var b := TAU * (side + 1 + level * 0.4) / 9.0
			var m := (a + b) * 0.5
			var reach := wide * rng.randf_range(0.8, 1.15)
			var tip := Vector3(cos(m) * reach, low - 0.5, sin(m) * reach)
			var top := Vector3(0, high, 0)
			for tri: Array in [[top, Vector3(cos(a) * wide * 0.62, low + 0.4, sin(a) * wide * 0.62), tip], [top, tip, Vector3(cos(b) * wide * 0.62, low + 0.4, sin(b) * wide * 0.62)]]:
				for p: Vector3 in tri:
					st.set_normal(Vector3(p.x, 1.4, p.z).normalized())
					st.set_color(Color(1, 1, 1) * clampf(Vector2(p.x, p.z).length() / wide * 0.75 + 0.25, 0.0, 1.0))
					st.add_vertex(p)
	for side in 5:
		var a := TAU * side / 5.0
		var b := TAU * (side + 1) / 5.0
		for p: Vector3 in [Vector3(cos(a) * 0.3, 0, sin(a) * 0.3), Vector3(cos(b) * 0.3, 0, sin(b) * 0.3), Vector3(0, 6, 0)]:
			st.set_normal(Vector3(p.x, 0.2, p.z).normalized())
			st.set_color(Color(0.2, 0.0, 0.0))
			st.add_vertex(p)
	return st.commit()
