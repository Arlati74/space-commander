class_name SurfaceView
extends MapView
## Draws the endless land in square chunks around the camera, finer up close.
## Chunks are worked out on other threads, so flying fast does not stutter.

const FINE := 4.8 ## chunks away
const MIDDLE := 8.4
const EDGE := 11.8
const CLOSE := 3.5
const ADDED_PER_SECOND := 240.0
const SIDE := Surface.CHUNK * Surface.CELL ## side of a chunk

class Job:
	var chunk: Vector2i
	var step: int ## ground cells per drawn cell
	var task := -1
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var order := PackedInt32Array() ## corners of the triangles; empty for three points each
	var extras: Array[PackedFloat32Array] = [] ## places of loose stones and trees

var _land: Surface
var _looks_toward_sun := PackedFloat32Array([35, 80, 140, 220, 320, 480, 750]) ## metres
var _look: Dictionary
var _sun := Vector3(0.62, 0.55, 0.42).normalized()
var _paint: Array[Color] = [] ## top, canyon bed, peaks, then the rock layers
var _ground_material: ShaderMaterial
var _offsets: Array[Vector3i] = [] ## x, z and step, nearest first
var _pieces := {} ## chunk -> its node
var _steps := {} ## chunk -> the step it is drawn with
var _wanted: Array[Vector3i] = []
var _jobs: Array[Job] = []
var _middle := Vector2i(1 << 30, 0)
var _origin := Vector2i.ZERO


func _init(land: Surface) -> void:
	_land = land
	_look = land.shape
	_sun = _sun.rotated(Vector3.UP, land.dice % 628 / 100.0)
	for name: String in [_look.top, _look.bed, _look.peak] + _look.rock:
		_paint.append(Color(name))
	var reach := ceili(EDGE)
	for x in range(-reach, reach + 1):
		for z in range(-reach, reach + 1):
			var away := Vector2(x, z).length()
			if away <= EDGE:
				for ring in _rings():
					if away <= ring.x:
						_offsets.append(Vector3i(x, z, int(ring.y)))
						break
	_offsets.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return a.x * a.x + a.y * a.y < b.x * b.x + b.y * b.y)
	_add_sky()
	_add_dust()
	_dress_up()


## How far each fineness reaches, in chunks, and its ground cells per drawn cell.
func _rings() -> Array[Vector2]:
	return [Vector2(FINE, 1), Vector2(MIDDLE, 2), Vector2(EDGE, 4)]


func _dress_up() -> void:
	var shade := Color(_look.shade)
	_ground_material = _material(preload("res://shaders/ground.gdshader"), {"sun": _sun, "sun_light": Color(_look.light) * 0.92, "sky_light": shade, "depth": Surface.DEPTH})


func _add_sky() -> void:
	var horizon := Color(_look.horizon)
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = horizon
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(_look.shade)
	environment.ambient_light_energy = 0.75
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_light_color = horizon
	environment.fog_light_energy = 1.0
	environment.fog_density = 1.0
	environment.fog_sky_affect = 0.0
	environment.fog_depth_begin = 500.0
	environment.fog_depth_end = (EDGE - 1.0) * SIDE
	environment.fog_depth_curve = 1.25
	_add_sun(_sun, Color(_look.light))
	var dome := SphereMesh.new()
	dome.radius = 10500.0
	dome.height = 21000.0
	_show(dome, _material(preload("res://shaders/day_sky.gdshader"), {"horizon": horizon, "zenith": Color(_look.zenith), "sun_light": Color(_look.light), "sun": _sun}), _far)
	# A pale daytime moon, washed out by the air in front of it
	var noise := FastNoiseLite.new()
	noise.seed = _land.dice
	noise.frequency = 1.4
	var pale := Color(_look.moon)
	var sky := Color(_look.zenith).lerp(horizon, 0.55)
	var moon := StandardMaterial3D.new()
	moon.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	moon.vertex_color_use_as_albedo = true
	moon.vertex_color_is_srgb = true
	moon.disable_fog = true
	var toward := Vector3(-_sun.x, 0.36, -_sun.z).normalized().rotated(Vector3.UP, 0.7)
	var ball := MeshKit.globe(1250.0, 3, func(d: Vector3) -> Color:
		var lit := clampf(d.dot(_sun) * 1.4 + 0.75, 0.0, 1.0)
		return sky.lerp(pale.darkened(0.12 + 0.14 * signf(noise.get_noise_3dv(d))), 0.75 * lit))
	_show(ball, moon, _far).position = toward * 9000.0


func show_arena(value: bool) -> void:
	_dust_node.visible = value


func follow(eye: Vector3, velocity: Vector3) -> void:
	super(eye, velocity)
	if _origin != _land.origin:
		_origin = _land.origin
		for chunk: Vector2i in _pieces:
			_pieces[chunk].position = _corner(chunk)
	_plan(eye)
	# Slow frames take more at a time, so that the land keeps up.
	var share := clampi(ceili(get_process_delta_time() * ADDED_PER_SECOND), 2, 24)
	_collect(share)
	_hand_out(maxi(share, OS.get_processor_count()) + 2)


## Draws everything around a place at once, before flying starts.
func fill(eye: Vector3) -> void:
	_origin = _land.origin
	_plan(eye)
	while _wanted or _jobs:
		_hand_out(64)
		for job in _jobs:
			_finish(job)
		_jobs.clear()


func waiting() -> int:
	return _wanted.size() + _jobs.size()


func _corner(chunk: Vector2i) -> Vector3:
	return Vector3(chunk.x, 0, chunk.y) * SIDE - Vector3(_origin.x, 0, _origin.y) * Surface.CELL


func _plan(eye: Vector3) -> void:
	var whole := eye + Vector3(_origin.x, 0, _origin.y) * Surface.CELL
	var middle := Vector2i(floori(whole.x / SIDE), floori(whole.z / SIDE))
	if middle == _middle:
		return
	_middle = middle
	for chunk: Vector2i in _pieces.keys():
		if Vector2(chunk - middle).length() > EDGE + 1.5:
			_pieces[chunk].queue_free()
			_pieces.erase(chunk)
			_steps.erase(chunk)
	_wanted.clear()
	for o in _offsets:
		var chunk := middle + Vector2i(o.x, o.y)
		if _steps.get(chunk, 0) != o.z and not _jobs.any(func(j: Job) -> bool: return j.chunk == chunk and j.step == o.z):
			_wanted.append(Vector3i(chunk.x, chunk.y, o.z))
	# The land just ahead first, then holes, then better versions of what is far off.
	var close := _wanted.filter(func(w: Vector3i) -> bool: return Vector2(Vector2i(w.x, w.y) - middle).length() < CLOSE)
	var first := _wanted.filter(func(w: Vector3i) -> bool: return not w in close and not _pieces.has(Vector2i(w.x, w.y)))
	var later := _wanted.filter(func(w: Vector3i) -> bool: return not w in close and _pieces.has(Vector2i(w.x, w.y)))
	_wanted = close + first + later
	_wanted.reverse() # taken from the end


func _hand_out(most: int) -> void:
	while _wanted and _jobs.size() < most:
		var next: Vector3i = _wanted.pop_back()
		var job := Job.new()
		job.chunk = Vector2i(next.x, next.y)
		job.step = next.z
		job.task = WorkerThreadPool.add_task(_build.bind(job))
		_jobs.append(job)


func _collect(most: int) -> void:
	for job: Job in _jobs.duplicate():
		if most > 0 and WorkerThreadPool.is_task_completed(job.task):
			_finish(job)
			_jobs.erase(job)
			most -= 1


func _finish(job: Job) -> void:
	WorkerThreadPool.wait_for_task_completion(job.task)
	if Vector2(job.chunk - _middle).length() > EDGE + 1.5:
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = job.points
	arrays[Mesh.ARRAY_NORMAL] = job.normals
	arrays[Mesh.ARRAY_COLOR] = job.colors
	if job.order:
		arrays[Mesh.ARRAY_INDEX] = job.order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if _pieces.has(job.chunk):
		_pieces[job.chunk].mesh = mesh
	else:
		_pieces[job.chunk] = _show(mesh, _ground_material, self)
		_pieces[job.chunk].position = _corner(job.chunk)
	_place_extras(job, _pieces[job.chunk])
	_steps[job.chunk] = job.step


func _place_extras(_job: Job, _piece: MeshInstance3D) -> void:
	pass


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for job in _jobs:
			WorkerThreadPool.wait_for_task_completion(job.task)


# On other threads: nothing here may touch nodes ------------------------------------------------

func _build(job: Job) -> void:
	var n := Surface.CHUNK / job.step
	var cell := Surface.CELL * job.step
	var from := Vector2(job.chunk) * SIDE
	var row := n + 1
	var spots := PackedVector3Array()
	var sunny := PackedFloat32Array()
	for z in row:
		for x in row:
			var p := Vector3(x * cell, _land.height(from.x + x * cell, from.y + z * cell), z * cell)
			spots.append(p)
			# Close up, every other point is enough: shadows are soft anyway.
			sunny.append(-1.0 if job.step == 1 and (x % 2 or z % 2) else _sunlit(from, p))
	if job.step == 1:
		for z in row:
			for x in row:
				if sunny[z * row + x] < 0.0:
					var left := x - x % 2
					var top := z - z % 2
					sunny[z * row + x] = (sunny[top * row + left] + sunny[top * row + left + x % 2 * 2] + sunny[(top + z % 2 * 2) * row + left] + sunny[(top + z % 2 * 2) * row + left + x % 2 * 2]) / 4.0
	for z in n:
		for x in n:
			var i := z * row + x
			_ground(job, spots, sunny, i, i + 1, i + row)
			_ground(job, spots, sunny, i + row + 1, i + row, i + 1)
	# A hem hanging down all round hides cracks between coarse and fine chunks.
	for k in n:
		for edge: Array in [[k, k + 1, row], [n * row + k, n * row + k + 1, -row], [k * row, (k + 1) * row, 1], [k * row + n, (k + 1) * row + n, -1]]:
			var a := spots[edge[0]]
			var b := spots[edge[1]]
			var drop := Vector3(0, -cell, 0)
			# Coloured and lit like the ground beside it, so that it never stands out
			var normal := (spots[edge[0] + edge[2]] - a).cross(b - a).normalized()
			normal *= signf(normal.y)
			var tone := _tone((a + b) / 2.0, normal.y, 0.0)
			tone.a = sunny[edge[0]]
			for p: Vector3 in [a, b, a + drop, b, b + drop, a + drop]:
				job.points.append(p)
				job.normals.append(normal)
				job.colors.append(tone)
	for o in _land.obstacles(job.chunk):
		if o.radius > 0.0:
			_spire(job, o, from)
		else:
			_bridge(job, o, from)


## How much sun reaches a place: looks along the ray toward the sun for higher ground.
func _sunlit(from: Vector2, p: Vector3) -> float:
	var light := 1.0
	var highest: float = Surface.DEPTH + 100.0 + _look.peaks
	for away in _looks_toward_sun:
		var at := p + _sun * away
		if at.y > highest:
			break
		light = minf(light, 1.0 - (_land.height(from.x + at.x, from.y + at.z) - at.y) / (6.0 + away * 0.10))
		if light <= 0.0:
			return 0.0
	return light


func _ground(job: Job, spots: PackedVector3Array, sunny: PackedFloat32Array, i: int, j: int, k: int) -> void:
	var a := spots[i]
	var b := spots[j]
	var c := spots[k]
	var normal := (c - a).cross(b - a).normalized()
	var tone := _tone((a + b + c) / 3.0, normal.y, fposmod(sin(a.x * 12.9 + c.z * 78.2 + b.y) * 437.5, 1.0) - 0.5)
	for corner: int in [i, j, k]:
		job.points.append(spots[corner])
		job.normals.append(normal)
		tone.a = sunny[corner]
		job.colors.append(tone)


func _tone(at: Vector3, up: float, grain: float) -> Color:
	var tone: Color
	# High up, snow or dust also clings to steeper slopes.
	var high := smoothstep(0.34, 0.50, (at.y - Surface.DEPTH) / _look.peaks + grain * 0.10)
	if up > lerpf(0.80, 0.58, high):
		tone = _paint[1].lerp(_paint[0], smoothstep(60.0, 150.0, at.y)).lerp(_paint[2], high)
	else:
		tone = _paint[3 + posmod(floori(at.y / 27.0 if at.y < Surface.DEPTH else at.y / 75.0 + grain * 0.9), 3)] # layers of rock
	return tone.lightened(grain * 0.10) if grain > 0.0 else tone.darkened(-grain * 0.10)


func _facet(job: Job, a: Vector3, b: Vector3, c: Vector3, tone: Color, middle: Vector3) -> void:
	var normal := (c - a).cross(b - a).normalized()
	if normal.dot((a + b + c) / 3.0 - middle) < 0.0:
		normal = -normal
	for p: Vector3 in [a, b, c]:
		job.points.append(p)
		job.normals.append(normal)
		job.colors.append(tone)


func _spire(job: Job, o: Surface.Obstacle, from: Vector2) -> void:
	var foot := o.at - Vector3(from.x, 0, from.y)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(o.at)
	var rings: Array[PackedVector3Array] = []
	var tones: Array[Color] = []
	for level in 5:
		var up := level / 4.0
		var ring := PackedVector3Array()
		for side in 7:
			var way := o.basis * Vector3.RIGHT.rotated(Vector3.UP, TAU * side / 7.0)
			ring.append(foot + way * o.radius * lerpf(1.0, 0.45, up) * rng.randf_range(0.86, 1.04) + Vector3(0, o.height * up + (rng.randf_range(-7, 7) if level in [1, 2, 3] else 0.0), 0))
		rings.append(ring)
		var tone := _paint[3 + (level + int(o.height)) % 3]
		tone.a = _sunlit(from, foot + Vector3(0, o.height * up + 4.0, 0))
		tones.append(tone)
	var crown := foot + Vector3(0, o.height, 0)
	for side in 7:
		var next := (side + 1) % 7
		for level in 4:
			var middle := foot + Vector3(0, o.height * (level + 0.5) / 4.0, 0)
			_facet(job, rings[level][side], rings[level][next], rings[level + 1][side], tones[level], middle)
			_facet(job, rings[level][next], rings[level + 1][next], rings[level + 1][side], tones[level], middle)
		var cap := _paint[0]
		cap.a = tones[4].a
		_facet(job, rings[4][side], rings[4][next], crown + Vector3(0, 3, 0), cap, foot)


func _bridge(job: Job, o: Surface.Obstacle, from: Vector2) -> void:
	var place := Transform3D(o.basis, o.at - Vector3(from.x, 0, from.y) + Vector3(0, o.height, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(o.at)
	var slices: Array[PackedVector3Array] = []
	for i in 11:
		var t := i / 5.0 - 1.0
		var foot := pow(absf(t), 5.0) * 70.0 # thicker where it meets the walls
		var wide := o.half.z * rng.randf_range(0.88, 1.0)
		var top := o.half.y * rng.randf_range(0.8, 1.0)
		var x := t * o.half.x
		slices.append(PackedVector3Array([place * Vector3(x, top, -wide), place * Vector3(x, top, wide),
			place * Vector3(x, -o.half.y - foot, wide * 0.8), place * Vector3(x, -o.half.y - foot, -wide * 0.8)]))
	var light := _sunlit(from, place.origin + Vector3(0, o.half.y + 2.0, 0))
	for i in 10:
		for side in 4:
			var next := (side + 1) % 4
			var tone := _paint[0] if side == 0 else _paint[3 + (i + side) % 3]
			tone.a = light if side != 2 else 0.0
			var middle := (slices[i][0] + slices[i][2] + slices[i + 1][0] + slices[i + 1][2]) / 4.0
			_facet(job, slices[i][side], slices[i][next], slices[i + 1][side], tone, middle)
			_facet(job, slices[i][next], slices[i + 1][next], slices[i + 1][side], tone, middle)
