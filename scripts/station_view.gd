class_name StationView
extends SurfaceView
## Draws the endless battle station: decks, walls and what is built on them in one mesh for
## each chunk, moving parts and turrets as nodes of their own, and the turrets' zones as
## boxes of red light. Panels, seams and windows come from the shader, so they cost no
## corners. Both styles use the same shapes; the realistic one lights them as metal.

const SEEN := 3200.0 ## metres to the farthest zone that is drawn
const LOOK := {true: "res://shaders/real_deck.gdshader", false: "res://shaders/deck.gdshader"}
const RUN := 48.0 ## metres of a zone drawn as one straight piece

## Corners with what the deck shaders need: UV in metres; UV2 is light and kind.
class Deck extends Shape:
	var more := PackedVector2Array()
	var step := 1 ## of the chunk it belongs to
	var layers := {} ## name -> another Deck, drawn with a material of its own
	var plain := false ## far off: round things get fewer corners
	var suns := {} ## place -> how much sun reaches it, for a layer that is lit corner by corner

	func layer(name: String) -> Deck:
		if not layers.has(name):
			layers[name] = Deck.new()
		return layers[name]


class Plating extends Job:
	var deck := Deck.new()
	var moving := {} ## Solid.Motion -> its Deck
	var feet := {} ## Solid.Motion -> the foot its places count from


class Guard: ## a turret and its zone as drawn
	var root: Node3D ## at the turret
	var ball: Node3D
	var light: ShaderMaterial
	var foot: Vector3 ## whole-world metres
	var way := Vector3.UP

var turrets: Turrets ## whose zones to colour; null in pictures
var _guards := {} ## zone id -> Guard
var _ports := {}
var _bits := {} ## kind of small machinery -> mesh
var _far_bits := {} ## and a plainer one for farther off, if there is one
var _station: Station
var _one_sided := false ## every face gets its front on the side of its normal, for shaders that leave out the backs
var _gone: Dictionary


func _init(land: Surface) -> void:
	_station = land
	super(land)


func _rings() -> Array[Vector2]:
	return [Vector2(3.6, 1), Vector2(6.4, 2), Vector2(EDGE, 4)]


func _dress_up() -> void:
	_looks_toward_sun = PackedFloat32Array([14, 34, 62, 100, 150, 215, 300, 420])
	var values := {"sun": _sun, "sun_light": Color(_look.light) * 1.0, "sky_light": Color(_look.shade)}
	if Style.realistic:
		values = {"plate": Style.texture("hull")}
	_ground_material = _material(load(LOOK[Style.realistic]), values)
	for kind: String in ["vents", "tanks", "mast", "hatch", "ducts"]:
		_bits[kind] = _bit(kind)


func _add_sky() -> void:
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(_look.zenith)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(_look.shade)
	environment.ambient_light_energy = 2.8
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_light_color = Color(_look.horizon)
	environment.fog_density = 1.0
	environment.fog_sky_affect = 0.0
	environment.fog_depth_begin = 700.0
	environment.fog_depth_end = (EDGE - 2.0) * SIDE
	environment.fog_depth_curve = 0.9
	_add_sun(_sun, Color(_look.light))
	var toward := Vector3(-_sun.x, 0.30, -_sun.z).normalized().rotated(Vector3.UP, 0.7) * 9000.0
	var tones: Array[Color] = [Color("16324f"), Color("2a5b7c"), Color("4f8a94"), Color("c9d6d8"), Color("ffffff")]
	if Style.realistic:
		var air := ProceduralSkyMaterial.new()
		air.sky_top_color = Color("141a26")
		air.sky_horizon_color = Color("3b4658")
		air.ground_horizon_color = air.sky_horizon_color
		air.ground_bottom_color = Color("20252d")
		_reflect(air)
		_soften(2.7, 420.0)
		var dome := SphereMesh.new()
		dome.radius = 10500.0
		dome.height = 21000.0
		_show_sky(dome, _material(load("res://shaders/real_space_sky.gdshader"), {"base": Color("04060c"), "cloud_a": Color("23365e"), "cloud_b": Color("5a3a55"), "sun_light": Color(_look.light),
			"sun": _sun, "thick": 0.7, "offset": _land.dice % 50 * 0.137, "noise": Style.texture("noise")}))
		var globe := SphereMesh.new()
		globe.radius = 1900.0
		globe.height = 3800.0
		globe.radial_segments = 96
		globe.rings = 48
		_show(globe, _material(load("res://shaders/real_planet.gdshader"), {"colors": PackedColorArray(tones), "air": Color("6fa9d8"), "noise": Style.texture("noise")}), _far).position = toward
	else:
		_add_stars()
		var noise := FastNoiseLite.new()
		noise.seed = _land.dice
		noise.frequency = 0.8
		noise.fractal_octaves = 2
		var bands := Gradient.new()
		bands.offsets = PackedFloat32Array([0.0, 0.42, 0.62, 0.86, 1.0])
		bands.colors = PackedColorArray(tones)
		var ball := MeshKit.globe(1900.0, 5, func(d: Vector3) -> Color:
			var lit := clampf(d.dot(_sun) * 1.4 + 0.45, 0.04, 1.0)
			return Color("070b14").lerp(bands.sample(clampf(0.48 + noise.get_noise_3dv(d * Vector3(1, 2.6, 1)) * 0.9, 0.0, 1.0)), lit))
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.vertex_color_use_as_albedo = true
		paint.vertex_color_is_srgb = true
		paint.disable_fog = true
		_show(ball, paint, _far).position = toward
	var disc := SphereMesh.new()
	disc.radius = 120.0
	disc.height = 240.0
	var glare := StandardMaterial3D.new()
	glare.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glare.disable_fog = true
	glare.albedo_color = Color(_look.light).lerp(Color.WHITE, 0.6) * (4.0 if Style.realistic else 1.0)
	_show(disc, glare, _far).position = _sun * 9200.0
	for n in 3: # the fleet on patrol
		var ship := _show(_cruiser(), _cruiser_paint(), _far)
		var way := toward.normalized().rotated(Vector3.UP, [1.1, 1.9, -1.4][n])
		ship.position = Vector3(way.x, [0.20, 0.34, 0.26][n], way.z).normalized() * 8600.0
		ship.rotation = Vector3(0.05, n * 2.1 + 0.6, 0.0)
		ship.scale = Vector3.ONE * [1.0, 0.55, 0.7][n]


static func _cruiser_paint() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	return m


## A wedge of a ship, 1400 m long, lit by the same sun.
func _cruiser() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var face := func(corners: Array[Vector3], tone: float) -> void:
		st.set_color(Color("8b95a3") * tone)
		for n in range(1, corners.size() - 1):
			for p: Vector3 in [corners[0], corners[n], corners[n + 1]]:
				st.add_vertex(p)
	var nose := Vector3(0, 0, -700)
	for side: float in [-1.0, 1.0]:
		face.call([nose, Vector3(side * 390, 0, 480), Vector3(side * 90, 95, 400), Vector3(0, 95, 400)] as Array[Vector3], 0.95 if side > 0.0 else 0.62)
		face.call([nose, Vector3(side * 390, 0, 480), Vector3(0, -80, 420)] as Array[Vector3], 0.34)
	face.call([Vector3(-390, 0, 480), Vector3(390, 0, 480), Vector3(90, 95, 400), Vector3(-90, 95, 400)] as Array[Vector3], 0.45)
	face.call([Vector3(-390, 0, 480), Vector3(390, 0, 480), Vector3(0, -80, 420)] as Array[Vector3], 0.30)
	for box: Array in [[Vector3(0, 110, 300), Vector3(120, 45, 110)], [Vector3(0, 185, 350), Vector3(40, 40, 40)], [Vector3(0, 240, 350), Vector3(105, 20, 32)]]:
		var c: Vector3 = box[0]
		var h: Vector3 = box[1]
		for side: float in [-1.0, 1.0]:
			face.call([c + Vector3(side * h.x, -h.y, -h.z), c + Vector3(side * h.x, h.y, -h.z), c + Vector3(side * h.x, h.y, h.z), c + Vector3(side * h.x, -h.y, h.z)] as Array[Vector3], 0.9 if side > 0.0 else 0.5)
			face.call([c + Vector3(-h.x, -h.y, side * h.z), c + Vector3(-h.x, h.y, side * h.z), c + Vector3(h.x, h.y, side * h.z), c + Vector3(h.x, -h.y, side * h.z)] as Array[Vector3], 0.7)
		face.call([c + Vector3(-h.x, h.y, -h.z), c + Vector3(h.x, h.y, -h.z), c + Vector3(h.x, h.y, h.z), c + Vector3(-h.x, h.y, h.z)] as Array[Vector3], 1.05)
	for side: float in [-1.0, 0.0, 1.0]: # engines
		st.set_color(Color("9fdcff"))
		for k in 6:
			for p: Vector3 in [Vector3.ZERO, Vector3(cos(TAU * k / 6.0), sin(TAU * k / 6.0), 0) * 34.0, Vector3(cos(TAU * (k + 1) / 6.0), sin(TAU * (k + 1) / 6.0), 0) * 34.0]:
				st.add_vertex(p + Vector3(side * 150.0, 5, 486))
	return st.commit()


func follow(eye: Vector3, velocity: Vector3) -> void:
	var before := _origin
	super(eye, velocity)
	_show_guards(eye, before != _origin)


# Turrets ----------------------------------------------------------------------------------------

func _show_guards(eye: Vector3, _moved: bool) -> void:
	var seen := {}
	for zone in _station.zones_near(eye):
		var away := (zone.turret - _station.shift()).distance_to(eye)
		if _station.broken.has(zone.id) or away > SEEN:
			continue
		seen[zone.id] = true
		if not _guards.has(zone.id):
			_guards[zone.id] = _make_guard(zone)
		var guard: Guard = _guards[zone.id]
		guard.root.position = guard.foot - _station.shift()
		var here := turrets != null and turrets.zone != null and turrets.zone.id == zone.id
		var want := (eye - guard.root.position).normalized()
		if turrets and turrets.facing.has(zone.id):
			want = turrets.facing[zone.id]
		guard.way = guard.way.slerp(want, 1.0 - exp(-14.0 * get_process_delta_time())).normalized() if guard.way.dot(want) > -0.99 else want
		guard.ball.basis = Basis.looking_at(guard.way, Vector3.UP if absf(guard.way.y) < 0.98 else Vector3.RIGHT)
		guard.light.set_shader_parameter("alarm", turrets.lock if here else 0.0)
		guard.light.set_shader_parameter("shown", smoothstep(SEEN, SEEN - 900.0, away))
	for id: Vector3i in _guards.keys():
		if not seen.has(id):
			_guards[id].root.queue_free()
			_guards.erase(id)
	var there := {}
	for port in _station.ports_near(eye):
		if _station.broken.has(port.id) or (port.turret - _station.shift()).distance_to(eye) > SEEN:
			continue
		there[port.id] = true
		if not _ports.has(port.id):
			_ports[port.id] = _show(_port_mesh(), _ground_material, self)
		_ports[port.id].position = port.turret - _station.shift()
	for id: Vector3i in _ports.keys():
		if not there.has(id):
			_ports[id].queue_free()
			_ports.erase(id)


func _port_mesh() -> ArrayMesh:
	var made := Deck.new()
	for k in 3: # nested rings around a bright hole
		var ring := Solid.drum(Vector3(0, -4, 0), Vector3(0, 3.0 - k * 0.4, 0), 14.0 - k * 4.0, 13.0 - k * 4.0).painted([StationWorks.DARK, StationWorks.PALE, StationWorks.COLD][k], 0.0, 1.0 if k == 2 else 0.0)
		_piece(made, ring, Vector3.ZERO, 1.0)
	var beam := Solid.drum(Vector3(0, 3, 0), Vector3(0, 60, 0), 0.7, 0.1).painted(StationWorks.COLD, 0.0, 1.0)
	_piece(made, beam, Vector3.ZERO, 1.0)
	return _deck_mesh(made)


func _make_guard(zone: Station.Zone) -> Guard:
	var guard := Guard.new()
	guard.foot = zone.turret
	guard.root = Node3D.new()
	add_child(guard.root)
	var still := Deck.new()
	for part: Solid in [Solid.drum(Vector3(0, -15, 0), Vector3(0, -7, 0), 13, 10).painted(StationWorks.DARK),
			Solid.drum(Vector3(0, -7, 0), Vector3(0, -3, 0), 9, 8).painted(StationWorks.RED)]:
		_piece(still, part, Vector3.ZERO, 0.8)
	_show(_deck_mesh(still), _ground_material, guard.root)
	var turning := Deck.new()
	var head := Solid.ball(Vector3.ZERO, Turrets.SIZE).painted(StationWorks.PALE)
	head.sides = 10
	_piece(turning, head, Vector3.ZERO, 0.8)
	_piece(turning, Solid.ball(Vector3(0, 0, -Turrets.SIZE + 1.0), 3.0).painted(StationWorks.HOT, 0.0, 1.0), Vector3.ZERO, 0.8)
	for side: float in [-1.0, 1.0]:
		_piece(turning, Solid.drum(Vector3(side * 4.5, 1, -5), Vector3(side * 4.5, 1, -24), 1.8, 1.4).painted(StationWorks.DARK), Vector3.ZERO, 0.8)
		_piece(turning, Solid.block(Vector3(side * 8.5, 0, 1), Vector3(2, 6, 6)).painted(StationWorks.HULL), Vector3.ZERO, 0.8)
	guard.ball = _show(_deck_mesh(turning), _ground_material, guard.root)
	guard.light = _material(load("res://shaders/zone.gdshader"))
	_show(_zone_mesh(zone), guard.light, guard.root)
	return guard


## The outside of a zone, bent like the trench. UV is metres from the nearest edges, UV2
## metres along the zone and up.
func _zone_mesh(zone: Station.Zone) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var long := zone.high.z - zone.low.z
	var runs := ceili(long / RUN)
	var low := maxf(zone.low.y, 1.0 if zone.low.y < 100.0 else 0.0)
	var wide := zone.high.x - zone.low.x
	var tall := zone.high.y - low
	var put := func(x: float, y: float, along: float, edge: Vector2, place: Vector2) -> void:
		st.set_uv(edge)
		st.set_uv2(place)
		var z := zone.low.z + along
		st.add_vertex(Vector3(zone.low.x + x + _station.bend(z), low + y, z) - zone.turret)
	var quad := func(corners: Array) -> void:
		for n: int in [0, 1, 2, 0, 2, 3]:
			put.callv(corners[n])
	for n in runs:
		var a := long * n / runs
		var b := long * (n + 1) / runs
		for x: float in [0.0, wide]:
			quad.call([[x, 0.0, a, Vector2(a, 0), Vector2(a, 0)], [x, tall, a, Vector2(a, tall), Vector2(a, tall)], [x, tall, b, Vector2(b, tall), Vector2(b, tall)], [x, 0.0, b, Vector2(b, 0), Vector2(b, 0)]])
		for y: float in [0.0, tall]:
			quad.call([[0.0, y, a, Vector2(a, 0), Vector2(a, 0)], [wide, y, a, Vector2(a, wide), Vector2(a, wide)], [wide, y, b, Vector2(b, wide), Vector2(b, wide)], [0.0, y, b, Vector2(b, 0), Vector2(b, 0)]])
	for along: float in [0.0, long]: # the ends, marked as such by a negative place, both facing out
		var corners := [[0.0, 0.0, along, Vector2(0, 0), Vector2(-1, 0)], [0.0, tall, along, Vector2(0, tall), Vector2(-1, tall)], [wide, tall, along, Vector2(wide, tall), Vector2(-1, tall)], [wide, 0.0, along, Vector2(wide, 0), Vector2(-1, 0)]]
		if along == 0.0:
			corners.reverse()
		quad.call(corners)
	return st.commit()


# Chunks ------------------------------------------------------------------------------------------

func _hand_out(most: int) -> void:
	while _wanted and _jobs.size() < most:
		var next: Vector3i = _wanted.pop_back()
		var job := Plating.new()
		job.chunk = Vector2i(next.x, next.y)
		job.step = next.z
		job.task = WorkerThreadPool.add_task(_build_all.bind(job))
		_jobs.append(job)


func _finish(job: Job) -> void:
	var plating := job as Plating
	WorkerThreadPool.wait_for_task_completion(job.task)
	if Vector2(job.chunk - _middle).length() > EDGE + 1.5:
		return
	var mesh := _deck_mesh(plating.deck)
	if _pieces.has(job.chunk):
		_pieces[job.chunk].mesh = mesh
	else:
		_pieces[job.chunk] = _show(mesh, _ground_material, self)
		_pieces[job.chunk].position = _corner(job.chunk)
	if Style.realistic:
		_pieces[job.chunk].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if job.step == 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_place_extras(job, _pieces[job.chunk])
	_steps[job.chunk] = job.step
	_measure(job)


func _place_extras(job: Job, piece: MeshInstance3D) -> void:
	for old in piece.get_children():
		old.queue_free()
	_plants.erase(job.chunk)
	var plating := job as Plating
	var movers: Array[Mover] = []
	for motion: Solid.Motion in plating.moving:
		var m := Mover.new()
		m.motion = motion
		m.foot = plating.feet[motion]
		m.node = _show(_deck_mesh(plating.moving[motion]), _ground_material, piece)
		m.node.extra_cull_margin = 260.0
		m.node.set_meta(&"moves", true)
		movers.append(m)
	if movers:
		_movers[job.chunk] = movers
	else:
		_movers.erase(job.chunk)
	for kind: String in job.scenery:
		_crowd(piece, job.chunk, job.scenery[kind], _bits[kind], _far_bits.get(kind, _bits[kind]), _ground_material, 1500.0)


static func _deck_mesh(deck: Deck) -> ArrayMesh:
	if deck.points.is_empty():
		return ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = deck.points
	arrays[Mesh.ARRAY_NORMAL] = deck.normals
	arrays[Mesh.ARRAY_COLOR] = deck.colors
	arrays[Mesh.ARRAY_TEX_UV] = deck.extra
	arrays[Mesh.ARRAY_TEX_UV2] = deck.more
	arrays[Mesh.ARRAY_INDEX] = deck.order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# On other threads: nothing here may touch nodes ------------------------------------------------

func _build(job: Job) -> void:
	var plating := job as Plating
	var deck := plating.deck
	var from := Vector2(job.chunk) * SIDE
	const N := Surface.CHUNK
	const C := Surface.CELL
	var ups := _station.plate(job.chunk)
	var east := _station.plate(job.chunk + Vector2i(1, 0))
	var south := _station.plate(job.chunk + Vector2i(0, 1))
	var bends := PackedFloat32Array()
	for z in N + 1:
		bends.append(_station.bend(from.y + z * C))
	var trench := Station.has_trench(job.chunk)
	var cross := _station.has_cross(job.chunk)
	# How much sun reaches the middle of each cell
	var sunny := PackedFloat32Array()
	sunny.resize(N * N)
	var skip := 1 if job.step == 1 else 2
	if _always_sunny(job):
		sunny.fill(1.0)
		skip = N
	for z in range(0, N, skip):
		for x in range(0, N, skip):
			if skip == N:
				break
			var y := ups[z * N + x]
			var light := _sunlit(from, Vector3((x + 0.5) * C + (bends[z] + bends[z + 1]) * 0.5, y + 0.5, (z + 0.5) * C))
			sunny[z * N + x] = light
			if skip == 2:
				sunny[z * N + x + 1] = light
				sunny[(z + 1) * N + x] = light
				sunny[(z + 1) * N + x + 1] = light
	var tall := job.step
	for z0 in range(0, N, tall):
		var x := 0
		while x < N:
			var y := ups[z0 * N + x]
			var even := true # the same height all through this strip of cells?
			for z in range(z0, z0 + tall):
				even = even and ups[z * N + x] == y
			if even:
				var end := x + 1
				while end < N and end % 4 != 0 and _column_is(ups, end, z0, tall, y) and absf(sunny[z0 * N + end] - sunny[z0 * N + x]) < 0.2:
					end += 1
				_top_face(deck, job.chunk, bends, x, end, z0, z0 + tall, y, sunny[z0 * N + x], trench, cross)
				x = end
			else:
				for z in range(z0, z0 + tall):
					_top_face(deck, job.chunk, bends, x, x + 1, z, z + 1, ups[z * N + x], sunny[z * N + x], trench, cross)
				x += 1
		# Walls along the columns
		for wx in N:
			var z := z0
			while z < z0 + tall:
				var a := ups[z * N + wx]
				var b := ups[z * N + wx + 1] if wx < N - 1 else east[z * N]
				var end := z + 1
				while end < z0 + tall and ups[end * N + wx] == a and (ups[end * N + wx + 1] if wx < N - 1 else east[end * N]) == b:
					end += 1
				if a != b:
					var x_at := (wx + 1) * C
					var lower := sunny[z * N + (wx if a < b else mini(wx + 1, N - 1))]
					_wall(deck, Vector3(x_at + bends[z], 0, z * C), Vector3(x_at + bends[end], 0, end * C), minf(a, b), maxf(a, b), 1.0 if a > b else -1.0, lower, from, Vector2(from.y + z * C, from.y + end * C), wx + job.chunk.x * N)
				z = end
	# Walls along the rows
	for z in N:
		var x := 0
		while x < N:
			var a := ups[z * N + x]
			var b := ups[(z + 1) * N + x] if z < N - 1 else south[x]
			var end := x + 1
			while end < N and end % 8 != 0 and ups[z * N + end] == a and (ups[(z + 1) * N + end] if z < N - 1 else south[end]) == b:
				end += 1
			if a != b:
				var lower := sunny[(z if a < b else mini(z + 1, N - 1)) * N + x]
				_wall(deck, Vector3(x * C + bends[z + 1], 0, (z + 1) * C), Vector3(end * C + bends[z + 1], 0, (z + 1) * C), minf(a, b), maxf(a, b), -1.0 if a > b else 1.0, lower, from, Vector2(from.x + x * C, from.x + end * C), z + job.chunk.y * N + 7)
			x = end
	for o in _station.obstacles(job.chunk):
		var foot := o.at - Vector3(from.x, 0, from.y)
		for part in o.parts:
			if job.step == 4 and part.glow < 0.5 and part.reach() < 14.0:
				continue
			var into := deck
			var light := 0.55
			if part.motion:
				if not plating.moving.has(part.motion):
					plating.moving[part.motion] = Deck.new()
					plating.moving[part.motion].step = job.step
					plating.moving[part.motion].plain = deck.plain
					plating.feet[part.motion] = foot
				into = plating.moving[part.motion]
			elif part.glow < 0.5:
				light = _sunlit(from, foot + (part.a + part.b) * 0.5 + _sun * (minf(part.box.length(), 60.0) + maxf(part.ra, part.rb) + 2.0))
			_piece(into, part, foot, light)
	if trench and job.step < 4:
		_trim(deck, job.chunk, ups, sunny, bends)
	if job.step == 1:
		_strew(plating, from, ups, sunny, bends, trench)


## All of a chunk, whatever kinds of land add to it.
func _build_all(job: Plating) -> void:
	_build(job)
	_box_in(job)


## What the Skyline has to know, once all of the deck is there. Each of its triangles belongs to the block with its first corner.
func _box_in(job: Plating) -> void:
	const BLOCKS := Skyline.BLOCKS
	if job.step < 4:
		job.lows = _lows_under(job.chunk)
	var points := job.deck.points
	var order := job.deck.order
	var lows := PackedVector3Array()
	var highs := PackedVector3Array()
	lows.resize(BLOCKS * BLOCKS)
	highs.resize(BLOCKS * BLOCKS)
	lows.fill(Vector3.INF)
	highs.fill(-Vector3.INF)
	var bend := _station.bend((job.chunk.y + 0.5) * SIDE)
	for n in range(0, order.size(), 3):
		var a := points[order[n]]
		var b := points[order[n + 1]]
		var c := points[order[n + 2]]
		var i := clampi(floori((a.z) * BLOCKS / SIDE), 0, BLOCKS - 1) * BLOCKS + clampi(floori((a.x - bend) * BLOCKS / SIDE), 0, BLOCKS - 1)
		lows[i] = lows[i].min(a).min(b).min(c)
		highs[i] = highs[i].max(a).max(b).max(c)
	for i in BLOCKS * BLOCKS:
		job.blocks.append(AABB(lows[i], highs[i] - lows[i]) if lows[i].x < INF else AABB(points[0] if points else Vector3.ZERO, Vector3.ZERO))


## The lowest plate in each cell of a chunk. The bends have shifted other columns of plates there.
func _lows_under(chunk: Vector2i) -> PackedFloat32Array:
	const N := Surface.CHUNK
	var bends := PackedFloat32Array()
	for z in N + 1:
		bends.append(_station.bend(chunk.y * SIDE + z * Surface.CELL))
	var plates := {}
	var out := PackedFloat32Array()
	for z in N:
		var first := floori(-maxf(bends[z], bends[z + 1]) / Surface.CELL)
		var last := floori(-minf(bends[z], bends[z + 1]) / Surface.CELL) + 1
		var row := PackedFloat32Array()
		for column in range(first, N + last):
			var aside := floori(column / float(N))
			if not plates.has(aside):
				plates[aside] = _station.plate(chunk + Vector2i(aside, 0))
			row.append(plates[aside][z * N + column - aside * N])
		for x in N:
			var least := INF
			for k in last - first + 1:
				least = minf(least, row[x + k])
			out.append(least)
	return out


## For looks that find out in the shader where the sun gets to.
func _always_sunny(_job: Job) -> bool:
	return false


static func _column_is(ups: PackedFloat32Array, x: int, z0: int, tall: int, y: float) -> bool:
	for z in range(z0, z0 + tall):
		if ups[z * Surface.CHUNK + x] != y:
			return false
	return true


func _top_face(deck: Deck, chunk: Vector2i, bends: PackedFloat32Array, x0: int, x1: int, z0: int, z1: int, y: float, sun: float, trench: bool, cross: bool) -> void:
	const C := Surface.CELL
	var tone: Color
	var glow := 0.0
	var ix := chunk.x * Surface.CHUNK + x0
	var iz := chunk.y * Surface.CHUNK + z0
	var dice := _station._roll((ix >> 2) + 777, iz >> 2) >> 11
	if y < 30.0:
		tone = _paint[1]
		if y < 0.0:
			tone = StationWorks.DARK.darkened(0.25)
	else:
		tone = [_paint[0], _paint[2], _paint[4], _mix[0]][dice % 4]
		if y < Surface.DEPTH:
			tone = _paint[5]
		elif (trench and (x0 == 3 or x0 == 16) or cross and not trench and (z0 == 3 or z0 == 16)) and (dice >> 7) % 100 < 30:
			tone = StationWorks.RED
		elif (dice >> 14) % 100 < 3:
			tone = StationWorks.YELLOW.darkened(0.2)
	tone.a = sun
	var a := Vector3(x0 * C + bends[z0], y, z0 * C)
	var b := Vector3(x1 * C + bends[z0], y, z0 * C)
	var c := Vector3(x1 * C + bends[z1], y, z1 * C)
	var d := Vector3(x0 * C + bends[z1], y, z1 * C)
	_quad(deck, a, b, c, d, Vector3.UP, tone, tone, Vector2(x0 * C, z0 * C), Vector2(x1 * C, z1 * C), Vector2(glow, 1.0))


## An upright wall over the line from a to b, facing the lower side.
func _wall(deck: Deck, a: Vector3, b: Vector3, low: float, high: float, facing: float, sun: float, from: Vector2, along: Vector2, line: int) -> void:
	var normal := (b - a).cross(Vector3.UP).normalized() * -facing
	var middle := (a + b) * 0.5
	var lit := 0.0
	if normal.dot(_sun) > 0.02:
		lit = sun if high - low < 40.0 else maxf(sun, _sunlit(from, middle + Vector3(0, high - 4.0, 0) + normal * 2.0))
	var tone := _paint[3 + posmod(line * 7 + int(high), 3)]
	if low < 0.0 and high < 20.0: # the edge of the channel gives light
		_quad(deck, a + Vector3(0, low, 0), b + Vector3(0, low, 0), b + Vector3(0, high, 0), a + Vector3(0, high, 0), normal, StationWorks.COLD, StationWorks.COLD, Vector2(0, 0), Vector2(1, 1), Vector2(0.75, 0.0))
		return
	var top := Color(tone, lit)
	var foot := Color(tone.darkened(0.30) if low < 30.0 else tone.darkened(0.12), minf(lit, sun))
	var kind := 2.0 if high - low > 24.0 else 1.0
	var u0 := fposmod(along.x, 9600.0)
	_quad(deck, a + Vector3(0, low, 0), b + Vector3(0, low, 0), b + Vector3(0, high, 0), a + Vector3(0, high, 0), normal, foot, top, Vector2(u0, low), Vector2(u0 + along.y - along.x, high), Vector2(0.0, kind + posmod(line, 97) / 100.0))


func _quad(deck: Deck, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, low: Color, high: Color, uv0: Vector2, uv1: Vector2, more: Vector2) -> void:
	var i := deck.points.size()
	deck.points.append(a)
	deck.points.append(b)
	deck.points.append(c)
	deck.points.append(d)
	for n in 4:
		deck.normals.append(normal)
		deck.more.append(more)
	deck.colors.append(low)
	deck.colors.append(low)
	deck.colors.append(high)
	deck.colors.append(high)
	deck.extra.append(uv0)
	deck.extra.append(Vector2(uv1.x, uv0.y))
	deck.extra.append(uv1)
	deck.extra.append(Vector2(uv0.x, uv1.y))
	if _one_sided and (c - a).cross(d - b).dot(normal) > 0.0:
		deck.order.append_array([i, i + 2, i + 1, i, i + 3, i + 2])
	else:
		deck.order.append_array([i, i + 1, i + 2, i, i + 2, i + 3])


## One solid part, with its corners where it is solid.
func _piece(deck: Deck, part: Solid, foot: Vector3, sun: float) -> void:
	var tone := Color(part.tint, sun)
	if part.box != Vector3.ZERO:
		var h := part.box
		var x := part.basis.x
		var y := part.basis.y
		var z := part.basis.z
		var m := foot + part.a
		var kind := 0.0 if part.glow >= 0.5 else 2.0 if h.y > 14.0 and maxf(h.x, h.z) > 14.0 else 1.0 if h.length() > 9.0 else 0.0
		for face: Array in [[x, z, y, h.x, h.z, h.y], [-x, z, y, h.x, h.z, h.y], [z, x, y, h.z, h.x, h.y], [-z, x, y, h.z, h.x, h.y], [y, x, z, h.y, h.x, h.z], [-y, x, z, h.y, h.x, h.z]]:
			var out: Vector3 = face[0]
			var side: Vector3 = face[1] * face[4]
			var up: Vector3 = face[2] * face[5]
			var c: Vector3 = m + out * face[3]
			_quad(deck, c - side - up, c + side - up, c + side + up, c - side + up, out, tone, tone, Vector2(0, 0), Vector2(face[4] * 2.0, face[5] * 2.0), Vector2(part.glow, minf(kind, 1.0 if absf(out.y) > 0.7 else 2.0) + 0.31))
		return
	var ball := part.a == part.b
	var way := Vector3.UP if ball else (part.b - part.a).normalized()
	var right := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
	var up := right.cross(way)
	var fine := Style.realistic and not deck.plain
	var sides := part.sides * 2 if fine and maxf(part.ra, part.rb) > 4.0 else part.sides
	var bands := 1
	if ball:
		bands = 8 if fine else 4 if deck.plain else 5
	var length := part.a.distance_to(part.b)
	var kind := 0.0 if part.glow >= 0.5 or part.ra < 9.0 else 1.0
	var more := Vector2(part.glow, kind + 0.57)
	var rings: Array[PackedVector3Array] = []
	for level in bands + 1:
		var t := float(level) / bands
		var middle := foot + part.a.lerp(part.b, t)
		var radius := lerpf(part.ra, part.rb, t)
		if ball:
			var angle := lerpf(-PI * 0.5, PI * 0.5, t)
			middle += way * sin(angle) * part.ra
			radius *= cos(angle)
		var ring := PackedVector3Array()
		for side in sides:
			var angle := TAU * side / sides
			ring.append(middle + (right * cos(angle) + up * sin(angle)) * radius)
		rings.append(ring)
	var round_ := TAU * maxf(part.ra, part.rb)
	for level in bands:
		for side in sides:
			var next := (side + 1) % sides
			var a := rings[level][side]
			var b := rings[level][next]
			var c := rings[level + 1][next]
			var d := rings[level + 1][side]
			var center := foot + part.a.lerp(part.b, (level + 0.5) / bands)
			var normal := (b - a).cross(d - a) + (c - b).cross(c - d)
			if normal.length_squared() < 0.000001:
				normal = (a + c) * 0.5 - center
			normal = normal.normalized()
			if normal.dot((a + c) * 0.5 - (foot + part.a.lerp(part.b, 0.5) if ball else center)) < 0.0:
				normal = -normal
			var i := deck.points.size()
			_quad(deck, a, b, c, d, normal, tone, tone, Vector2(round_ * side / sides, length * level / bands), Vector2(round_ * (side + 1) / sides, length * (level + 1) / bands), more)
			if ball and (level == 0 or level == bands - 1): # at the poles one triangle is enough
				var kept := deck.order.slice(-3) if level == 0 else deck.order.slice(-6, -3)
				deck.order.resize(deck.order.size() - 6)
				deck.order.append_array(kept)
			if Style.realistic: # rounded
				for n in 4:
					var p := deck.points[i + n]
					var out := p - (foot + part.a) if ball else (p - foot - part.a).slide(way)
					if out.length_squared() > 0.0001:
						deck.normals[i + n] = out.normalized()
	if ball:
		return
	for end: int in [0, 1]:
		if part.buried & (1 << end) or part.buried == 4 and deck.plain:
			continue
		var out := -way if end == 0 else way
		var i := deck.points.size()
		for p in rings[end * bands]:
			deck.points.append(p)
			deck.normals.append(out)
			deck.colors.append(tone)
			var flat := p - foot - part.a
			deck.extra.append(Vector2(flat.dot(right), flat.dot(up)))
			deck.more.append(more)
		var back := _one_sided and (deck.points[i + 1] - deck.points[i]).cross(deck.points[i + 2] - deck.points[i]).dot(out) > 0.0
		for n in range(1, sides - 1):
			deck.order.append_array([i, i + n + 1, i + n] if back else [i, i + n, i + n + 1])


# Small machinery ----------------------------------------------------------------------------------

## Meshes a few metres across, drawn many times over. Too small to be solid.
func _bit(kind: String) -> ArrayMesh:
	var deck := Deck.new()
	var box := func(at: Vector3, half: Vector3, tone := Color.WHITE, glow := 0.0) -> void:
		_piece(deck, Solid.block(at, half).painted(tone, 0.0, glow), Vector3.ZERO, 1.0)
	var bar := func(a: Vector3, b: Vector3, r: float, tone := Color.WHITE) -> void:
		var s := Solid.drum(a, b, r, r).painted(tone)
		s.sides = 6
		_piece(deck, s, Vector3.ZERO, 1.0)
	var dim := Color(0.62, 0.64, 0.68)
	match kind:
		"vents":
			box.call(Vector3(0, 1.2, 0), Vector3(5, 1.6, 7))
			for n in 4:
				box.call(Vector3(0, 3.2, n * 3.2 - 4.8), Vector3(4.2, 0.5, 0.9), dim)
			box.call(Vector3(6.4, 0.8, 0), Vector3(1.0, 1.2, 4), dim)
		"tanks":
			for x: float in [-3.4, 3.4]:
				bar.call(Vector3(x, 2.6, -6), Vector3(x, 2.6, 6), 2.6)
				box.call(Vector3(x, 1.0, 0), Vector3(3.1, 1.4, 1.0), dim)
			box.call(Vector3(0, 1.0, 7.6), Vector3(5, 1.5, 1.4), dim)
		"mast":
			box.call(Vector3(0, 1, 0), Vector3(2.4, 1.6, 2.4), dim)
			bar.call(Vector3(0, 0, 0), Vector3(0, 13, 0), 0.5)
			box.call(Vector3(0, 9, 0), Vector3(3.0, 0.3, 0.3))
			box.call(Vector3(0, 13, 0), Vector3(0.7, 0.7, 0.7), StationWorks.HOT, 1.0)
		"hatch":
			box.call(Vector3(0, 0.6, 0), Vector3(6.5, 1.0, 6.5), dim)
			box.call(Vector3(0, 1.4, 0), Vector3(5, 0.7, 5))
			for x: float in [-4.0, 4.0]:
				box.call(Vector3(x, 2.2, 0), Vector3(0.5, 0.3, 3.0), StationWorks.WARM, 1.0)
		"ducts":
			for x: float in [-4.0, 0.0, 4.0]:
				bar.call(Vector3(x, 1.0, -11), Vector3(x, 1.0, 11), 1.1, Color.WHITE if x else dim)
			for z: float in [-7.0, 7.0]:
				box.call(Vector3(0, 1.0, z), Vector3(6, 1.6, 0.9), dim)
	return _deck_mesh(deck)


## Where the wall of the trench stands in a row of cells: (cell line, its height).
static func _wall_line(ups: PackedFloat32Array, z: int, side: float) -> Vector2:
	const N := Surface.CHUNK
	var x := Station.LIP if side < 0.0 else N - Station.LIP - 1
	while ups[z * N + x] > 80.0 and absi(x - N / 2) > 3:
		x += 1 if side < 0.0 else -1
	var line := x if side < 0.0 else x + 1
	return Vector2(line, ups[z * N + (line - 1 if side < 0.0 else line)])


## Pipes that run along the walls of the trench, and pillars with lamps. They stand out so
## little that they need not be solid.
func _trim(deck: Deck, chunk: Vector2i, ups: PackedFloat32Array, sunny: PackedFloat32Array, bends: PackedFloat32Array) -> void:
	const N := Surface.CHUNK
	const C := Surface.CELL
	for side: float in [-1.0, 1.0]:
		var dice := _station._roll(chunk.x * 2 + int(side) + 300, chunk.y + 60) >> 5
		var pipes := [Vector2(34.0 + dice % 60, 2.4), Vector2(41.0 + dice % 60, 1.5), Vector2(128.0 + (dice >> 8) % 80, 3.2)]
		var tones: Array[Color] = [StationWorks.PALE, StationWorks.RED, [StationWorks.YELLOW, StationWorks.HULL, StationWorks.PALE][(dice >> 16) % 3]]
		for z in N:
			var wall := _wall_line(ups, z, side)
			var a := Vector3(wall.x * C + bends[z], 0, z * C)
			var b := Vector3(wall.x * C + bends[z + 1], 0, (z + 1) * C)
			var sun := 0.0 if side * _sun.x > 0.0 else sunny[z * N + clampi(int(wall.x) - (0 if side < 0.0 else 1), 0, N - 1)]
			for k in 3:
				if wall.y > pipes[k].x + 8.0:
					var off := Vector3(-side * (pipes[k].y + 0.8), pipes[k].x, 0)
					var pipe := Solid.drum(a + off, b + off, pipes[k].y, pipes[k].y).painted(tones[k])
					pipe.sides = 6
					_piece(deck, pipe, Vector3.ZERO, sun)
			if posmod(z + chunk.y, 5) == 2 and wall.y > 90.0:
				var tall := wall.y * 0.5 - 4.0
				var foot := (a + b) * 0.5
				_piece(deck, Solid.block(foot + Vector3(-side * 1.5, tall, 0), Vector3(4.0, tall, 5.0)).painted(StationWorks.HULL.darkened(0.12)), Vector3.ZERO, sun)
				_piece(deck, Solid.block(foot + Vector3(-side * 5.6, tall * 1.15, 0), Vector3(0.4, tall * 0.55, 0.8)).painted(StationWorks.WARM if (dice >> 20) % 3 else StationWorks.COLD, 0.0, 1.0), Vector3.ZERO, sun)
				_piece(deck, Solid.block(foot + Vector3(-side * 2.0, 9, 0), Vector3(6.0, 9, 8.0)).painted(StationWorks.DARK), Vector3.ZERO, sun)


## Machinery on decks, and on the walls of the trench.
func _strew(job: Plating, from: Vector2, ups: PackedFloat32Array, sunny: PackedFloat32Array, bends: PackedFloat32Array, trench: bool) -> void:
	const N := Surface.CHUNK
	const C := Surface.CELL
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_land.dice, job.chunk.x, job.chunk.y, 9])
	var kinds := _bits.keys()
	for z in N:
		for x in N:
			if rng.randf() > 0.42:
				continue
			var y := ups[z * N + x]
			if y < 0.0:
				continue
			var kind: String = kinds[rng.randi() % kinds.size()]
			if y < 200.0 and kind == "mast": # nothing sticks up where people fly
				kind = "vents"
			var turn := Basis(Vector3.UP, PI * 0.5 * (rng.randi() % 4)).scaled(Vector3.ONE * rng.randf_range(0.7, 1.15))
			var at := Vector3((x + 0.5) * C + (bends[z] + bends[z + 1]) * 0.5, y, (z + 0.5) * C)
			_put_bit(job, kind, turn, at, rng.randf_range(0.42, 0.6), sunny[z * N + x])
	if not trench:
		return
	for n in 46: # flat against the walls
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var z := rng.randi() % N
		var x := Station.LIP if side < 0.0 else N - Station.LIP - 1
		while ups[z * N + x] > 80.0 and absi(x - N / 2) > 3:
			x += 1 if side < 0.0 else -1
		var wall := x if side < 0.0 else x + 1
		var top := ups[z * N + (wall - 1 if side < 0.0 else wall)]
		var y := rng.randf_range(16, 228)
		if y > top - 14.0:
			continue
		var turn := Basis(Vector3.BACK, -side * -PI * 0.5) * Basis(Vector3.UP, PI * 0.5 * (rng.randi() % 4))
		var at := Vector3(wall * C + (bends[z] + bends[z + 1]) * 0.5, y, (z + 0.5) * C)
		_put_bit(job, ["vents", "tanks", "hatch", "ducts"][rng.randi() % 4], turn, at, rng.randf_range(0.42, 0.56), 0.0 if side * _sun.x > 0.0 else sunny[z * N + clampi(x, 0, N - 1)])


static func _put_bit(job: Plating, kind: String, basis: Basis, at: Vector3, tone: float, sun: float) -> void:
	if not job.scenery.has(kind):
		job.scenery[kind] = PackedFloat32Array()
	job.scenery[kind].append_array([basis.x.x, basis.y.x, basis.z.x, at.x, basis.x.y, basis.y.y, basis.z.y, at.y, basis.x.z, basis.y.z, basis.z.z, at.z, tone, tone * 1.03, tone * 1.08, sun])
