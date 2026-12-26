class_name SurfaceView
extends MapView
## Draws the endless land in square chunks around the camera, finer up close.
## Chunks are worked out on other threads, so flying fast does not stutter.

const FINE := 4.8 ## chunks away
const MIDDLE := 8.4
const EDGE := 11.8
const CLOSE := 3.5
const DETAILED := 1.5 ## where stones and plants get their better meshes
const ADDED_PER_SECOND := 240.0
const SIDE := Surface.CHUNK * Surface.CELL ## side of a chunk

## The corners of a mesh being put together.
class Shape:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray() ## alpha is how much sun reaches the place
	var order := PackedInt32Array() ## corners of the triangles; empty for three points each
	var extra := PackedVector2Array() ## of painted things: light given off, roughness
	var indexed := false ## whether `order` is in use


class Job extends Shape:
	var chunk: Vector2i
	var step: int ## ground cells per drawn cell
	var task := -1
	var painted := Shape.new() ## parts with a colour of their own
	var extras: Array[PackedFloat32Array] = [] ## places of loose stones and trees
	var water := Shape.new()
	var falls := Shape.new() ## curtains of falling water
	var far := false ## too far off to see small things move
	var lows: PackedFloat32Array ## the lowest ground in each cell, for the Skyline. None from far off
	var blocks: Array[AABB] = [] ## and boxes around the pieces of the ground
	var levels := PackedFloat32Array() ## of water at the corners of its squares, if there is any
	var scenery := {} ## kind -> places, as a MultiMesh wants them
	var turning := {} ## Solid.Motion -> the Shape of the painted parts that go by it
	var places := {} ## Solid.Motion -> the foot its places count from
	var lamp := Vector4.ZERO ## for things as large as trees: sun at two heights, x at y and z at w. Off while y is w


## Something that moves, as drawn.
class Mover:
	var node: MeshInstance3D
	var motion: Solid.Motion
	var foot: Vector3

var _land: Surface
var _looks_toward_sun := PackedFloat32Array([35, 80, 140, 220, 320, 480, 750]) ## metres
var _look: Dictionary
var _sun := Vector3(0.62, 0.55, 0.42).normalized()
var _paint: Array[Color] = [] ## top, canyon bed, peaks, then the rock layers
var _ground_material: ShaderMaterial
var _paint_material: ShaderMaterial
var _water_material: ShaderMaterial
var _scenery_material: ShaderMaterial
var _falls_material: ShaderMaterial
var _impact: ImpactView ## the asteroid, where there is one
var _grip: GripView ## the arms of the maw, where there is one
var _sleigh: SleighView ## Santa, where he flies
var _scenery := {} ## kind -> mesh
var _fine_scenery := {} ## better meshes for chunks close by, if there are any
var _mix: Array[Color] = [] ## second colours of plain and canyon bed
var _offsets: Array[Vector3i] = [] ## x, z and step, nearest first
var _pieces := {} ## chunk -> its node
var _plants := {} ## chunk -> [MultiMesh, mesh close by, mesh farther off] of what has two
var _movers := {} ## chunk -> its Movers
var _steps := {} ## chunk -> the step it is drawn with
var _skyline := Skyline.new()
var _things := {} ## chunk -> its Array[GeometryInstance3D], in the order the Skyline knows them by
var _changed := {} ## chunk -> true for those drawn anew since the Skyline was last asked
var _hiding := false ## whether what it found is in use
var _hiding_from := Vector2i(1 << 30, 0) ## and the chunk of the eye then
var _left_out := {} ## chunk -> bits of what is hidden behind nearer ground and not drawn, as in Skyline.hidden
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
	for name: String in _look.mix:
		_mix.append(Color(name))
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


## The right view of a land in the style that is on.
static func make(land: Surface) -> SurfaceView:
	if land is Atlantis:
		return AtlantisView.new(land)
	if land is Megacity:
		return MegacityView.new(land)
	if land is Station:
		return StationView.new(land)
	var view: SurfaceView = RealSurfaceView.new(land) if Style.realistic else SurfaceView.new(land)
	if land is Cretaceous:
		view._impact = ImpactView.new(view, land)
		view.add_child(view._impact)
	if land is Mine:
		view._grip = GripView.new(view._paint_material)
		view.add_child(view._grip)
	if land is NorthPole:
		view._sleigh = SleighView.new(view)
		view.add_child(view._sleigh)
	return view


## How far each fineness reaches, in chunks, and its ground cells per drawn cell.
func _rings() -> Array[Vector2]:
	return [Vector2(3.3 if _land.trims else FINE, 1), Vector2(MIDDLE, 2), Vector2(EDGE, 4)]


func _dress_up() -> void:
	var shade := Color(_look.shade)
	_ground_material = _material(preload("res://shaders/ground.gdshader"), {"sun": _sun, "sun_light": Color(_look.light) * 0.92, "sky_light": shade, "depth": Surface.DEPTH})
	_paint_material = _material(preload("res://shaders/feature.gdshader"), {"sun": _sun, "sun_light": Color(_look.light) * 0.92, "sky_light": shade})
	_scenery_material = _material(preload("res://shaders/scenery.gdshader"), {"sun": _sun, "sun_light": Color(_look.light) * 0.92, "sky_light": shade})
	for kind: String in _look.scenery:
		_scenery[kind] = Scenery.mesh(kind, _look, false)
	if _look.has("water"):
		var w: Dictionary = _look.water
		_water_material = _material(preload("res://shaders/water.gdshader"), {"sun": _sun, "sun_light": Color(_look.light) * 0.92, "sky_light": shade,
			"horizon": Color(_look.horizon), "zenith": Color(_look.zenith), "tone": Color(w.tone), "deep": Color(w.deep), "glow": w.glow, "shine": w.shine, "lava_above": lava_above()})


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
	_show_sky(dome, _material(preload("res://shaders/day_sky.gdshader"), {"horizon": horizon, "zenith": Color(_look.zenith), "sun_light": Color(_look.light), "sun": _sun, "aurora": _look.get("aurora", 0.0) * 0.55}))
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
	var ball := MeshKit.globe(_look.get("moon_size", 1250.0), 3, func(d: Vector3) -> Color:
		var lit := clampf(d.dot(_sun) * 1.4 + 0.75, 0.0, 1.0)
		return sky.lerp(pale.darkened(0.12 + 0.14 * signf(noise.get_noise_3dv(d))), 0.75 * lit))
	_show(ball, moon, _far).position = toward * 9000.0


## Metres up from where what flows is lava, on a planet whose rivers are water.
func lava_above() -> float:
	return 100.0 if _land is Cretaceous else 1e9


## The arms that drag a ship down, while there are any.
func show_grip(perils: Perils, ship: Transform3D, size: float) -> void:
	if _grip:
		_grip.show_grip(perils, ship, size, _land.shift())


## Santa and what he has lost, where he flies.
func show_yule(yule: Yule) -> void:
	if _sleigh:
		_sleigh.show_yule(yule, _land.shift())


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
	_move_parts()
	_leave_out_hidden(eye, velocity)
	if _impact:
		_impact.follow(eye)
	if _sleigh:
		_sleigh.follow(eye)


## Land behind nearer ground isn't drawn. In a canyon that is most of it.
func _leave_out_hidden(eye: Vector3, velocity: Vector3) -> void:
	var whole := eye + _land.shift()
	var fresh := _skyline.take()
	var known := _skyline.holds(whole) and _above_ground(eye)
	if known != _hiding or _middle != _hiding_from:
		_hiding = known
		_hiding_from = _middle
		for chunk: Vector2i in _things:
			_leave_out(chunk, _skyline.hidden.get(chunk, 0) if known and not _changed.has(chunk) and not _may_show(chunk) else 0)
	elif fresh and known:
		for chunk: Vector2i in _skyline.changes:
			if _things.has(chunk) and not _changed.has(chunk):
				_leave_out(chunk, _skyline.changes[chunk] if not _may_show(chunk) else 0)
	if not _skyline.busy():
		# By the time it is known and used, the eye is a few pictures farther on
		var soon := whole + velocity * clampf(get_process_delta_time() * 3.0, 0.02, 0.1)
		if _skyline.out_of_date(soon):
			_skyline.ask(soon, _changed)
			_changed = {}


func _leave_out(chunk: Vector2i, bits: int) -> void:
	var changed: int = bits ^ _left_out.get(chunk, 0)
	if changed == 0:
		return
	if bits:
		_left_out[chunk] = bits
	else:
		_left_out.erase(chunk)
	var piece: MeshInstance3D = _pieces[chunk]
	if changed & 1 and piece.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: # its shadow may be in sight all the same
		piece.layers = 0 if bits & 1 else 1
	var things: Array[GeometryInstance3D] = _things[chunk]
	for n in things.size():
		if changed & 2 << n:
			things[n].layers = 0 if bits & 2 << n else 1


## From below, the ground hides nothing.
func _above_ground(eye: Vector3) -> bool:
	return eye.y > _land.ground(eye.x, eye.z).w + 1.0


## Whether a chunk may be in sight although the ground on this side of it is higher.
func _may_show(_chunk: Vector2i) -> bool:
	return false


## Puts what turns or slides where it has got to, smoothly between two physics steps.
func _move_parts() -> void:
	var time := Solid.clock
	if not Engine.is_in_physics_frame():
		time -= (1.0 - Engine.get_physics_interpolation_fraction()) / Engine.physics_ticks_per_second
	for chunk: Vector2i in _movers:
		if not _pieces.has(chunk):
			_movers.erase(chunk)
			break # the others next time
		if Vector2(chunk - _middle).length() > MIDDLE:
			continue
		var beyond := Vector2(chunk - _middle).length() > 2.3
		if beyond and (Engine.get_process_frames() + chunk.x) % 2: # half as often is enough there
			beyond = _movers[chunk][0].motion.lively
			if beyond:
				continue
		for m: Mover in _movers[chunk]:
			var pose := m.motion.seen(time)
			m.node.transform = Transform3D(pose.basis, m.foot + pose.origin - pose.basis * m.foot)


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
	var middle := _land.chunk_at(eye)
	if middle == _middle:
		return
	_middle = middle
	for chunk: Vector2i in _pieces.keys():
		if Vector2(chunk - middle).length() > EDGE + 1.5:
			_pieces[chunk].queue_free()
			_pieces.erase(chunk)
			_steps.erase(chunk)
			_plants.erase(chunk)
			_things.erase(chunk)
			_left_out.erase(chunk)
			_skyline.tell(chunk)
	for chunk: Vector2i in _plants:
		_detail(chunk)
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
	var mesh := _mesh_of(job)
	if _pieces.has(job.chunk):
		_pieces[job.chunk].mesh = mesh
	else:
		_pieces[job.chunk] = _show(mesh, _ground_material, self)
		_pieces[job.chunk].position = _corner(job.chunk)
	_place_extras(job, _pieces[job.chunk])
	_steps[job.chunk] = job.step
	_measure(job)


## For telling later what of it is hidden. Until then all is shown.
func _measure(job: Job) -> void:
	var piece: MeshInstance3D = _pieces[job.chunk]
	piece.layers = 1
	_left_out.erase(job.chunk)
	_changed[job.chunk] = true
	var boxes: Array[AABB] = [job.blocks[0]]
	for block in job.blocks:
		boxes[0] = boxes[0].merge(block)
	boxes.append_array(job.blocks)
	var things: Array[GeometryInstance3D] = []
	for node: GeometryInstance3D in piece.get_children():
		if not node.has_meta(&"moves") and not node.is_queued_for_deletion(): # what moves may stick out anywhere
			things.append(node)
			boxes.append((node.custom_aabb if node.custom_aabb.has_surface() else node.transform * node.get_aabb()).grow(3.0)) # for leaves and waves
	_things[job.chunk] = things
	_skyline.tell(job.chunk, job.lows, boxes)


## One mesh of painted parts, for something that isn't part of the land. In full sun.
func mesh_of(parts: Array[Solid]) -> ArrayMesh:
	const UP := Vector3(0, 5000, 0) # where nothing stands between them and the sun
	var job := Job.new()
	job.step = 1
	_shape_up(job)
	for part in parts:
		_draw_part(job, part, UP)
	for n in job.painted.points.size():
		job.painted.points[n] -= UP
	return _mesh_of(job.painted)


func _shape_up(_job: Job) -> void:
	pass


func _draw_part(job: Job, part: Solid, foot: Vector3) -> void:
	_part(job, part, foot, Vector2.ZERO)


static func _mesh_of(shape: Shape) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = shape.points
	arrays[Mesh.ARRAY_NORMAL] = shape.normals
	arrays[Mesh.ARRAY_COLOR] = shape.colors
	if shape.extra:
		arrays[Mesh.ARRAY_TEX_UV] = shape.extra
	if shape.order:
		arrays[Mesh.ARRAY_INDEX] = shape.order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## The better meshes for what is close, the plain ones farther off.
func _detail(chunk: Vector2i) -> void:
	var near := Vector2(chunk - _middle).length() <= DETAILED
	for plant: Array in _plants[chunk]:
		var mesh: Mesh = plant[1] if near else plant[2]
		if plant[0].mesh != mesh:
			plant[0].mesh = mesh


## Many of one kind, in one go.
func _crowd(piece: Node3D, chunk: Vector2i, places: PackedFloat32Array, near: Mesh, far: Mesh, material: Material, seen: float) -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = near if Vector2(chunk - _middle).length() <= DETAILED else far
	multi.instance_count = places.size() / 16
	multi.buffer = places
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = seen
	piece.add_child(node)
	if near != far:
		if not _plants.has(chunk):
			_plants[chunk] = []
		_plants[chunk].append([multi, near, far])


## What a chunk carries besides its ground. Called again when it is drawn finer.
func _place_extras(job: Job, piece: MeshInstance3D) -> void:
	for old in piece.get_children():
		old.queue_free()
	_plants.erase(job.chunk)
	if job.painted.points:
		_show(_mesh_of(job.painted), _paint_material, piece)
	var movers: Array[Mover] = []
	for motion: Solid.Motion in job.turning:
		var m := Mover.new()
		m.motion = motion
		m.foot = job.places[motion]
		m.node = _show(_mesh_of(job.turning[motion]), _paint_material, piece)
		m.node.set_meta(&"moves", true)
		movers.append(m)
	if movers:
		_movers[job.chunk] = movers
	else:
		_movers.erase(job.chunk)
	if job.falls.points:
		if _falls_material == null:
			_falls_material = _material(load("res://shaders/falls.gdshader"), {"light": Color(_look.light)})
		_show(_mesh_of(job.falls), _falls_material, piece)
	if job.water.points:
		_show(_mesh_of(job.water), _water_material, piece)
	for kind: String in job.scenery:
		_crowd(piece, job.chunk, job.scenery[kind], _fine_scenery.get(kind, _scenery[kind]), _scenery[kind], _scenery_material, Scenery.KINDS[kind].seen)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for job in _jobs:
			WorkerThreadPool.wait_for_task_completion(job.task)
		_skyline.finish()


# On other threads: nothing here may touch nodes ------------------------------------------------

func _build(job: Job) -> void:
	job.far = job.step > 1
	var n := Surface.CHUNK / job.step
	var cell := Surface.CELL * job.step
	var from := Vector2(job.chunk) * SIDE
	var row := n + 1
	var spots := PackedVector3Array()
	var sunny := PackedFloat32Array()
	var shades := PackedFloat32Array()
	for z in row:
		for x in row:
			shades.append(_land.shade(from.x + x * cell, from.y + z * cell))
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
	_roof_over(sunny, shades)
	for z in n:
		for x in n:
			var i := z * row + x
			_ground(job, spots, sunny, shades, i, i + 1, i + row)
			_ground(job, spots, sunny, shades, i + row + 1, i + row, i + 1)
	# A hem hanging down all round hides cracks between coarse and fine chunks.
	for k in n:
		for edge: Array in [[k, k + 1, row], [n * row + k, n * row + k + 1, -row], [k * row, (k + 1) * row, 1], [k * row + n, (k + 1) * row + n, -1]]:
			var a := spots[edge[0]]
			var b := spots[edge[1]]
			var drop := Vector3(0, -cell, 0)
			# Coloured and lit like the ground beside it, so that it never stands out
			var normal := (spots[edge[0] + edge[2]] - a).cross(b - a).normalized()
			normal *= signf(normal.y)
			var tone := _tone((a + b) / 2.0 + Vector3(from.x, 0, from.y), normal.y, 0.0)
			tone = tone.darkened(1.0 - shades[edge[0]])
			tone.a = sunny[edge[0]]
			for p: Vector3 in [a, b, a + drop, b, b + drop, a + drop]:
				job.points.append(p)
				job.normals.append(normal)
				job.colors.append(tone)
	for o in _land.obstacles(job.chunk):
		if o.kind:
			_hang_lamp(job, o, from)
			for part in o.parts:
				if job.step > 1 and _land.trims and part.motion == null and part.size() < 5.0 * job.step:
					continue # too small to see from there
				_part(job, part, o.at - Vector3(from.x, 0, from.y), from)
		elif o.radius > 0.0:
			_spire(job, o, from)
		else:
			_bridge(job, o, from)
	for puff in _smoke(job.chunk):
		_part(job, puff, Vector3(-from.x, 0, -from.y), from)
	var ups := PackedFloat32Array()
	for p in spots:
		ups.append(p.y)
	_outline(job, ups, n, cell)
	_fill_water(job, from, ups, sunny, n, cell)
	if job.step == 1:
		_scatter(job, from, ups, sunny, n, cell)


## What the Skyline has to know of the ground as drawn: between its corners it is never lower or higher than they are.
static func _outline(job: Job, ups: PackedFloat32Array, n: int, cell: float) -> void:
	const BLOCKS := Skyline.BLOCKS
	var row := n + 1
	for j in BLOCKS:
		for i in BLOCKS:
			var most := -INF
			var from := Vector2i(i, j) * n / BLOCKS
			var to := Vector2i(ceili((i + 1) * n / float(BLOCKS)), ceili((j + 1) * n / float(BLOCKS)))
			for z in range(from.y, to.y + 1):
				for x in range(from.x, to.x + 1):
					most = maxf(most, ups[z * row + x])
			job.blocks.append(AABB(Vector3(from.x * cell, most, from.y * cell), Vector3((to.x - from.x) * cell, 0, (to.y - from.y) * cell)))
	if cell > Surface.CELL * 2.0:
		return # too far off to hide anything
	var share := Surface.CELL / cell
	for z in Surface.CHUNK:
		for x in Surface.CHUNK:
			var least := INF
			for j in range(floori(z * share), ceili((z + 1) * share) + 1):
				for i in range(floori(x * share), ceili((x + 1) * share) + 1):
					least = minf(least, ups[j * row + i])
			job.lows.append(least)


## Where the land is in the shade of a roof or of trees, less sun gets there.
static func _roof_over(sunny: PackedFloat32Array, shades: PackedFloat32Array) -> void:
	for i in shades.size():
		if shades[i] < 1.0:
			sunny[i] *= maxf(1.0 - (1.0 - shades[i]) * 2.4, 0.0)


## What rises from the volcanoes, in whole-world metres. For drawing only.
func _smoke(chunk: Vector2i) -> Array[Solid]:
	var out: Array[Solid] = []
	var vent := (_land as Cretaceous).vent(chunk) if _land is Cretaceous else Vector3.INF
	if vent == Vector3.INF:
		return out
	var wind := Vector3.RIGHT.rotated(Vector3.UP, _land.dice % 628 / 100.0)
	for n in 9:
		var up := n * 78.0 + 30.0
		var aside := wind * pow(n, 1.6) * 21.0 + Vector3(sin(n * 2.4), 0, cos(n * 3.1)) * n * 6.0
		var tone := Color("5a4a46").lerp(Color("c9b69c"), n / 9.0)
		out.append(Solid.ball(vent + aside + Vector3(0, up, 0), 44.0 + n * 15.0).painted(tone, 0.6, 0.55 if n == 0 else 0.18).soft())
		for side: float in [-1.0, 1.0]: # smaller billows, so that it isn't a string of balls
			var off := Vector3(cos(n * 1.9 + side), 0.35 * side, sin(n * 1.9 + side)) * side * (34.0 + n * 11.0)
			out.append(Solid.ball(vent + aside + Vector3(0, up + 34.0, 0) + off, 30.0 + n * 10.5).painted(tone.lightened(0.05 + 0.04 * side), 0.6, 0.18).soft())
	return out


## Height of the drawn ground at a place in the chunk, from the heights of its corners.
static func _level(ups: PackedFloat32Array, n: int, cell: float, x: float, z: float) -> float:
	var gx := mini(int(x / cell), n - 1)
	var gz := mini(int(z / cell), n - 1)
	var u := x / cell - gx
	var v := z / cell - gz
	var i := gz * (n + 1) + gx
	if u + v <= 1.0:
		return ups[i] + (ups[i + 1] - ups[i]) * u + (ups[i + n + 1] - ups[i]) * v
	var far := ups[i + n + 2]
	return far + (ups[i + n + 1] - far) * (1.0 - u) + (ups[i + 1] - far) * (1.0 - v)


## Rivers and lakes: level squares wherever the ground dips below the water.
func _fill_water(job: Job, from: Vector2, ups: PackedFloat32Array, sunny: PackedFloat32Array, n: int, cell: float) -> void:
	if not _look.has("water"):
		return
	var skip := 2 if cell < Surface.CELL else 1
	var wide := cell * skip
	var row := n / skip + 1
	var levels := PackedFloat32Array()
	levels.resize(row * row)
	var any := false
	for z in row:
		for x in row:
			var y := ups[z * skip * (n + 1) + x * skip]
			# Rivers are too narrow for the coarse land far away.
			var level := Surface.DRY if wide > 60.0 and y < 60.0 else _land.water(from.x + x * wide, from.y + z * wide, y)
			levels[z * row + x] = level
			any = any or level > y
	if not any:
		return
	job.levels = levels
	for z in row - 1:
		for x in row - 1:
			var highest := Surface.DRY
			var wet := false
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var level := levels[(z + c.y) * row + x + c.x]
				highest = maxf(highest, level)
				wet = wet or level > ups[(z + c.y) * skip * (n + 1) + (x + c.x) * skip]
			if not wet:
				continue
			for tri: Array in [[Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)], [Vector2i(1, 1), Vector2i(0, 1), Vector2i(1, 0)]]:
				var facet := fposmod(sin(x * 12.9 + z * 78.2 + from.x * 0.01 + tri[0].x * 5.0) * 437.5, 1.0)
				for c: Vector2i in tri:
					var level := levels[(z + c.y) * row + x + c.x]
					if level == Surface.DRY:
						level = highest
					var i := (z + c.y) * skip * (n + 1) + (x + c.x) * skip
					job.water.points.append(Vector3((x + c.x) * wide, level, (z + c.y) * wide))
					job.water.normals.append(Vector3.UP)
					job.water.colors.append(Color(1, 1, 1, sunny[i]))
					job.water.extra.append(Vector2(maxf(level - ups[i], 0.0), facet))


static func _in_water(job: Job, x: float, z: float, y: float) -> bool:
	if job.levels.is_empty():
		return false
	var row := roundi(sqrt(job.levels.size()))
	var i := roundi(z / SIDE * (row - 1)) * row + roundi(x / SIDE * (row - 1))
	return job.levels[i] > y - 0.5


## Boulders, trees and the like. They stand on the ground as drawn, which is known already.
func _scatter(job: Job, from: Vector2, ups: PackedFloat32Array, sunny: PackedFloat32Array, n: int, cell: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_land.dice, job.chunk.x, job.chunk.y, 9])
	for kind: String in _scenery:
		var rule: Dictionary = Scenery.KINDS[kind]
		var places := PackedFloat32Array()
		for k: int in _look.scenery[kind]:
			var x := rng.randf() * SIDE
			var z := rng.randf() * SIDE
			var size := lerpf(rule.size[0], rule.size[1], pow(rng.randf(), 2.5 if rule.size[1] > 2.5 else 1.0))
			var turn := rng.randf() * TAU
			var bright := rng.randf_range(0.82, 1.0) * _land.shade(from.x + x, from.y + z)
			var y := _level(ups, n, cell, x, z)
			if rule.on == "top" and y < 130.0 or rule.on == "bed" and y > 60.0 or rule.on == "banks" and y > 60.0 and k % 4 or y > Surface.DEPTH + _look.peaks * 0.45 and k % 5:
				continue
			var slope := maxf(absf(_level(ups, n, cell, minf(x + 9.0, SIDE), z) - y), absf(_level(ups, n, cell, x, minf(z + 9.0, SIDE)) - y)) / 9.0
			if slope > rule.steep:
				continue
			if rule.clumps > 0.0 and _land.patches(from.x + x, from.y + z) < rule.clumps - 0.45 + rng.randf_range(-0.2, 0.2):
				continue
			if _in_water(job, x, z, y):
				continue
			var basis := Basis(Vector3.UP, turn).scaled(Vector3(size, size * rng.randf_range(0.85, 1.2), size))
			var sun := sunny[roundi(z / cell) * (n + 1) + roundi(x / cell)]
			places.append_array([basis.x.x, basis.y.x, basis.z.x, x, basis.x.y, basis.y.y, basis.z.y, y - slope * size * 0.5, basis.x.z, basis.y.z, basis.z.z, z, bright, bright, bright, sun])
		if places:
			job.scenery[kind] = places


## A tree as large as a tower needs no look at the sun from every ring of its bark: twice is enough.
func _hang_lamp(job: Job, o: Surface.Obstacle, from: Vector2) -> void:
	job.lamp = Vector4.ZERO
	if o.kind != "conifer":
		return
	var foot := o.at - Vector3(from.x, 0, from.y)
	var low := foot.y + 30.0
	var high := foot.y + 160.0
	job.lamp = Vector4(_sunlit(from, Vector3(foot.x, low, foot.z)), low, _sunlit(from, Vector3(foot.x, high, foot.z)), high)


## The sun on part of an obstacle.
func _lit(job: Job, from: Vector2, p: Vector3) -> float:
	var l := job.lamp
	return _sunlit(from, p) if l.y == l.w else lerpf(l.x, l.z, clampf((p.y - l.y) / (l.w - l.y), 0.0, 1.0))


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


func _ground(job: Job, spots: PackedVector3Array, sunny: PackedFloat32Array, shades: PackedFloat32Array, i: int, j: int, k: int) -> void:
	var a := spots[i]
	var b := spots[j]
	var c := spots[k]
	var normal := (c - a).cross(b - a).normalized()
	var tone := _tone((a + b + c) / 3.0 + Vector3(job.chunk.x, 0, job.chunk.y) * SIDE, normal.y, fposmod(sin(a.x * 12.9 + c.z * 78.2 + b.y) * 437.5, 1.0) - 0.5)
	tone = tone.darkened(1.0 - (shades[i] + shades[j] + shades[k]) / 3.0)
	for corner: int in [i, j, k]:
		job.points.append(spots[corner])
		job.normals.append(normal)
		tone.a = sunny[corner]
		job.colors.append(tone)


## The colour of the ground at a place in whole-world metres.
func _tone(at: Vector3, up: float, grain: float) -> Color:
	var tone: Color
	var patch := _land.patches(at.x, at.z)
	# High up, snow or dust also clings to steeper slopes.
	var high := smoothstep(0.34, 0.50, (at.y - Surface.DEPTH) / _look.peaks + grain * 0.10 + patch * 0.10)
	if up > lerpf(0.80, 0.58, high):
		var bed := _paint[1]
		if at.y < 60.0:
			# Banks and river bed, or crust that has gone cold beside the lava
			bed = bed.lerp(_mix[1], clampf(_land.bed_grain(at.x, at.z, at.y) + grain * 0.5, 0.0, 1.0))
		var top := _paint[0].lerp(_mix[0], smoothstep(-0.05, 0.40, patch + grain * 0.25))
		tone = bed.lerp(top, smoothstep(60.0, 150.0, at.y)).lerp(_paint[2], high)
	else:
		# Layers of rock, not quite level, with a pale one now and then
		var layer := floori((at.y + patch * 22.0) / 27.0 if at.y < Surface.DEPTH else at.y / 75.0 + grain * 0.9)
		tone = _paint[3 + posmod(layer, 3)]
		if posmod(layer, 7) == 4:
			tone = tone.lerp(_paint[1] if _look.get("water", {}).get("glow", 0.0) < 0.5 else _paint[2], 0.4)
		tone = tone.lerp(_mix[0], 0.35 * smoothstep(0.62, 0.8, up) * smoothstep(0.0, 0.4, patch)) # growth on gentler rock
	return tone.lightened(grain * 0.10) if grain > 0.0 else tone.darkened(-grain * 0.10)


func _facet(job: Shape, a: Vector3, b: Vector3, c: Vector3, tone: Color, middle: Vector3) -> void:
	var normal := (c - a).cross(b - a).normalized()
	if normal.dot((a + b + c) / 3.0 - middle) < 0.0:
		normal = -normal
	for p: Vector3 in [a, b, c]:
		job.points.append(p)
		job.normals.append(normal)
		job.colors.append(tone)
		if job.indexed:
			job.order.append(job.points.size() - 1)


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


## The mesh that a part goes into. Parts that move are always painted.
static func _shape_for(job: Job, part: Solid, foot: Vector3) -> Shape:
	if part.motion and not (part.motion.lively and job.far):
		if not job.turning.has(part.motion):
			var shape := Shape.new()
			shape.indexed = job.painted.indexed
			job.turning[part.motion] = shape
			job.places[part.motion] = foot
		return job.turning[part.motion]
	return job.painted if part.tint.a > 0.0 else job


## Draws one solid part of an obstacle. Corners lie on or just inside what is solid.
func _part(job: Job, part: Solid, foot: Vector3, from: Vector2) -> void:
	if part.falls:
		_curtain(job.falls, part, foot)
		return
	var into := _shape_for(job, part, foot)
	var before := into.points.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([foot, part.a, part.b])
	if part.box != Vector3.ZERO:
		var light := _sunlit(from, foot + part.a + Vector3(0, part.box.length() + 2.0, 0))
		var corners := PackedVector3Array()
		for n in 8:
			var corner := Vector3(-1 if n & 1 else 1, -1 if n & 2 else 1, -1 if n & 4 else 1)
			corners.append(foot + part.a + part.basis * (corner * part.box * (1.0 - part.rough * rng.randf_range(0.0, 0.16))))
		var faces := [[0, 2, 6, 4], [1, 3, 7, 5], [0, 1, 5, 4], [2, 3, 7, 6], [0, 1, 3, 2], [4, 5, 7, 6]]
		for n in 6:
			var f: Array = faces[n]
			var tone := _part_tone(part, n == 2, foot.y + part.a.y, n)
			tone.a = light
			_facet(into, corners[f[0]], corners[f[1]], corners[f[2]], tone, foot + part.a)
			_facet(into, corners[f[0]], corners[f[2]], corners[f[3]], tone, foot + part.a)
	else:
		var ball := part.a == part.b
		var way := Vector3.UP if ball else (part.b - part.a).normalized()
		var length := part.a.distance_to(part.b)
		var right := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
		var up := right.cross(way)
		var sides := part.sides if job.step == 1 else maxi(4, part.sides - 2)
		var bands := clampi(roundi(length / (maxf(part.ra, part.rb) * 2.2)), 1, 6) if part.rough > 0.3 and job.step < 4 else 1
		if ball:
			bands = 4 if part.ra > 6.0 and job.step < 4 else 2
		var rings: Array[PackedVector3Array] = []
		var lights := PackedFloat32Array()
		for level in bands + 1:
			var t := float(level) / bands
			var middle := foot + part.a.lerp(part.b, t)
			var radius := lerpf(part.ra, part.rb, t)
			if ball:
				var angle := lerpf(-1.15, 1.15, t)
				middle += way * sin(angle) * part.ra
				radius *= cos(angle)
			var ring := PackedVector3Array()
			for side in sides:
				var angle := TAU * side / sides
				ring.append(middle + (right * cos(angle) + up * sin(angle)) * radius * (1.0 - part.rough * rng.randf_range(0.0, 0.16)))
			rings.append(ring)
			lights.append(_lit(job, from, middle + Vector3(0, radius + 3.0, 0)))
		for level in bands:
			var middle := foot + part.a.lerp(part.b, (level + 0.5) / bands)
			for side in sides:
				var next := (side + 1) % sides
				var outward := ((rings[level][side] + rings[level + 1][next]) * 0.5 - middle).normalized()
				var tone := _part_tone(part, outward.y > 0.85, middle.y, side)
				tone.a = lights[level]
				_facet(into, rings[level][side], rings[level][next], rings[level + 1][side], tone, middle)
				_facet(into, rings[level][next], rings[level + 1][next], rings[level + 1][side], tone, middle)
		for end: int in [0, bands]:
			if part.buried & (1 if end == 0 else 2):
				continue
			var middle := foot + (part.a if end == 0 else part.b)
			var out := -way if end == 0 else way
			var tip := middle + out * (part.ra if end == 0 else part.rb) * (0.98 if ball else 0.0 if part.flat else 0.45 * part.rough)
			var tone := _part_tone(part, out.y > 0.7, middle.y, 1)
			tone.a = lights[end]
			for side in sides:
				_facet(into, rings[end][side], rings[end][(side + 1) % sides], tip, tone, middle - out * 5.0)
	if part.tint.a > 0.0:
		for n in into.points.size() - before:
			into.extra.append(Vector2(part.glow, part.rough))


## Falling water: one flat sheet, with metres across and up for its shader.
static func _curtain(into: Shape, part: Solid, foot: Vector3) -> void:
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1)]:
		into.points.append(foot + part.a + part.basis * Vector3(c.x * part.box.x, c.y * part.box.y, 0))
		into.normals.append(part.basis.z)
		into.colors.append(Color.WHITE if part.glow < 0.5 else part.tint)
		into.extra.append(Vector2(c.x * part.box.x + 200.0, c.y * part.box.y + 200.0))


func _part_tone(part: Solid, on_top: bool, y: float, n: int) -> Color:
	if part.tint.a > 0.0:
		return part.tint.darkened(0.07 * (n % 3)) if part.glow < 0.5 else part.tint
	return _paint[0] if on_top else _paint[3 + posmod(floori(y / 27.0) + n % 2, 3)].darkened(1.0 - part.shade)
