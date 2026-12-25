class_name MegacityView
extends StationView
## Draws the megacity: towers with lit windows, signs, wet streets, and all their traffic. Close
## by, cars are drawn one by one; their places are worked out a few times a second on another
## thread and the shader moves them on from there. Farther off they are beads of light.

const CITY := {true: "res://shaders/real_megacity.gdshader", false: "res://shaders/megacity.gdshader"}
const CARS_SEEN := 1050.0 ## metres to the farthest car drawn as one
const CARS_FINE := 330.0 ## and to the farthest drawn with everything on it
const CARS_EVERY := 0.2 ## seconds between new places for them
const MANY := 420 ## cars of one kind at most
const WALLS := [ ## paint of each quarter's houses
	["a58f86", "7d6f86", "8d5a62", "5a6076"], ["c2ab84", "a8875c", "8a7a66", "cabfa4"],
	["6b8791", "8fa3a5", "4e6a78", "a9a08e"], ["77668f", "a3868f", "5d5578", "8b8298"]]


class Batch: ## where cars are, worked out on another thread
	var base: Vector3 ## whole-world metres that they count from
	var time: float
	var places := {} ## kind -> what a MultiMesh wants
	var task := -1


class Fleet:
	var body: MultiMeshInstance3D
	var trim: MultiMeshInstance3D

var _city: Megacity
var _layers := {}
var _traffic: Traffic ## for the other thread alone
var _fleets: Array[Fleet] = []
var _batch: Batch ## being worked out
var _shown: Batch


func _init(land: Surface) -> void:
	_city = land
	_traffic = Traffic.new(land)
	super(land)


func _dress_up() -> void:
	_looks_toward_sun = PackedFloat32Array([24, 60, 120, 220, 380])
	var tones := PackedColorArray()
	for quarter in MegacityWorks.NEON:
		for tone: Color in quarter:
			tones.append(tone)
	var values := {"signs": load("res://art/signs.png"), "neon": tones}
	if Style.realistic:
		values.merge({"noise": Style.texture("noise"), "stone": Style.texture("rock"), "plate": Style.texture("hull")})
	else:
		values.merge({"sun": _sun, "sun_light": Color(_look.light), "sky_light": Color(_look.shade)})
	_ground_material = _material(load(CITY[Style.realistic]), values)
	_layers = {
		"glass": _material(load("res://shaders/tunnel.gdshader"), {"tint": Color("9fd8ff"), "pane": Vector2(16, 12)}),
		"beam": _material(load("res://shaders/city_beam.gdshader")),
		"streaks": _material(load("res://shaders/city_streaks.gdshader")),
	}
	for kind: String in ["tank", "vents", "mast", "skylight", "garden", "lamp", "tree", "kiosk"]:
		_bits[kind] = _bit(kind)
	for n in Traffic.LONG.size() * 2: # the second half are plainer, for farther off
		var fleet := Fleet.new()
		var meshes := _car(n) if n < Traffic.LONG.size() else _far_car(n - Traffic.LONG.size())
		fleet.body = _fleet_part(meshes[0])
		fleet.trim = _fleet_part(meshes[1])
		_fleets.append(fleet)


func _add_sky() -> void:
	var real: Dictionary = _look.real
	var horizon := Color(real.air[1] if Style.realistic else _look.horizon)
	var zenith := Color(real.air[0] if Style.realistic else _look.zenith)
	_sun = Vector3(_sun.x, 0.42, _sun.z).normalized() # the moon stands low
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = horizon
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(real.ambient)
	environment.ambient_light_energy = 0.55
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_light_color = horizon.lerp(zenith, 0.25)
	environment.fog_density = 1.0
	environment.fog_sky_affect = 0.0
	environment.fog_depth_begin = 250.0
	environment.fog_depth_end = (EDGE - 1.2) * SIDE
	environment.fog_depth_curve = 1.0
	_add_sun(_sun, Color(_look.light))
	var air := {"horizon": horizon, "zenith": zenith, "moon": Color(_look.moon), "sun": _sun, "fine": float(Style.realistic)}
	if Style.realistic:
		var mirrored := ProceduralSkyMaterial.new()
		mirrored.sky_top_color = zenith * 1.5
		mirrored.sky_horizon_color = horizon
		mirrored.ground_horizon_color = horizon
		mirrored.ground_bottom_color = Color("3a2030")
		_reflect(mirrored)
		_soften(0.9, 320.0)
		air["noise"] = Style.texture("noise")
	var dome := SphereMesh.new()
	dome.radius = 10500.0
	dome.height = 21000.0
	_show_sky(dome, _material(load("res://shaders/city_sky.gdshader"), air))


# Traffic ---------------------------------------------------------------------------------------------

func _fleet_part(mesh: Mesh) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.use_custom_data = true
	multi.mesh = mesh
	multi.instance_count = MANY
	multi.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = _ground_material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3.ONE * -3000.0, Vector3.ONE * 6000.0)
	add_child(node)
	return node


func _time() -> float:
	return Solid.clock - (0.0 if Engine.is_in_physics_frame() else (1.0 - Engine.get_physics_interpolation_fraction()) / Engine.physics_ticks_per_second)


func follow(eye: Vector3, velocity: Vector3) -> void:
	super(eye, velocity)
	_drive(eye, velocity)


func _drive(eye: Vector3, velocity: Vector3, at_once := false) -> void:
	var time := _time()
	if _batch and (at_once or WorkerThreadPool.is_task_completed(_batch.task)):
		_take_batch()
	if _batch == null and (_shown == null or at_once or time - _shown.time > CARS_EVERY or time < _shown.time - 0.5):
		_batch = Batch.new()
		_batch.base = eye + _city.shift() + velocity * 0.1
		_batch.time = time
		_batch.task = WorkerThreadPool.add_task(_place_cars.bind(_batch))
		if at_once:
			_take_batch()
	if _shown:
		_ground_material.set_shader_parameter("ahead", time - _shown.time)
		for fleet in _fleets:
			fleet.body.position = _shown.base - _city.shift()
			fleet.trim.position = fleet.body.position


func _take_batch() -> void:
	WorkerThreadPool.wait_for_task_completion(_batch.task)
	for kind in _fleets.size():
		var buffer: PackedFloat32Array = _batch.places.get(kind, PackedFloat32Array())
		var count := buffer.size() / 20
		buffer.resize(MANY * 20)
		_fleets[kind].body.multimesh.buffer = buffer
		_fleets[kind].body.multimesh.visible_instance_count = count
		for n in count: # chrome and lamps keep their own colours
			buffer[n * 20 + 12] = 1.0
			buffer[n * 20 + 13] = 1.0
			buffer[n * 20 + 14] = 1.0
		_fleets[kind].trim.multimesh.buffer = buffer
		_fleets[kind].trim.multimesh.visible_instance_count = count
	_shown = _batch
	_batch = null


func fill(eye: Vector3) -> void:
	super(eye)
	_drive(eye, Vector3.ZERO, true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _batch:
		WorkerThreadPool.wait_for_task_completion(_batch.task)


## On another thread.
func _place_cars(batch: Batch) -> void:
	for car in _traffic.around(batch.base, CARS_SEEN, batch.time):
		var at := car.at - batch.base
		var fleet: int = car.kind if at.length_squared() < CARS_FINE * CARS_FINE else car.kind + Traffic.LONG.size()
		if not batch.places.has(fleet):
			batch.places[fleet] = PackedFloat32Array()
		var list: PackedFloat32Array = batch.places[fleet]
		if list.size() >= MANY * 20:
			continue
		var b := Basis.looking_at(car.way)
		list.append_array([b.x.x, b.y.x, b.z.x, at.x, b.x.y, b.y.y, b.z.y, at.y, b.x.z, b.y.z, b.z.z, at.z, car.tone.r, car.tone.g, car.tone.b, 0.7, car.speed, 0.0, 0.0, 0.0])
		batch.places[fleet] = list


## A car as [painted parts, everything else]. It looks along -Z.
func _car(kind: int) -> Array[ArrayMesh]:
	var body := Deck.new()
	var trim := Deck.new()
	var long: float = Traffic.LONG[kind]
	var thick: float = Traffic.THICK[kind]
	var put := func(into: Deck, s: Solid, n := 10) -> void:
		s.sides = n
		_piece(into, s, Vector3.ZERO, 0.7)
	var half := long * 0.5
	if kind == Traffic.LINER:
		_liner(put, body, trim)
	elif kind == Traffic.TRAIN:
		for k in 3:
			var z := (k - 1) * 49.0
			put.call(trim, Solid.drum(Vector3(0, 0, z - 23.0), Vector3(0, 0, z + 23.0), 5.6, 5.6).painted([MegacityWorks.CHROME, MegacityWorks.CREAM, MegacityWorks.CHROME][k]), 12)
			for side: float in [-1.0, 1.0]:
				put.call(trim, Solid.block(Vector3(side * 5.0, 1.6, z), Vector3(0.9, 1.3, 21)).painted(MegacityWorks.AMBER, 0.0, 1.0))
				put.call(trim, Solid.block(Vector3(side * 5.3, -1.4, z), Vector3(0.5, 0.5, 23)).painted(MegacityWorks.SCARLET, 0.0, 1.0))
			if k < 2:
				put.call(trim, Solid.drum(Vector3(0, 0, z + 23.0), Vector3(0, 0, z + 26.0), 4.6, 4.6).painted(MegacityWorks.COAL))
			for n in 4:
				put.call(trim, Solid.drum(Vector3(0, 0, z - 20.0 + n * 13.0), Vector3(0, 0, z - 19.0 + n * 13.0), 5.9, 5.9).painted(MegacityWorks.BRASS), 12)
		for end: float in [-1.0, 1.0]:
			put.call(trim, Solid.drum(Vector3(0, 0, end * 72.0), Vector3(0, -1.0, end * 82.0), 5.6, 2.6).painted(MegacityWorks.RUST), 12)
			put.call(trim, Solid.ball(Vector3(0, -0.6, end * 82.0), 2.2).painted(MegacityWorks.PEARL if end < 0.0 else MegacityWorks.SCARLET, 0.0, 1.0))
			put.call(trim, Solid.block(Vector3(0, 6.0, end * 66.0), Vector3(0.4, 1.6, 8)).painted(MegacityWorks.RUST))
		put.call(trim, Solid.block(Vector3(0, -5.0, 0), Vector3(3.2, 1.0, 66)).painted(MegacityWorks.COAL))
	else:
		var tall := thick * 0.62
		# A long drop shape: round nose, fat middle, thin tail
		var line := [[-half, 0.35], [-half * 0.82, 0.72], [-half * 0.35, 0.95], [half * 0.25, 0.9], [half * 0.72, 0.62], [half, 0.25]]
		if kind == Traffic.BUS or kind == Traffic.VAN:
			line = [[-half, 0.55], [-half * 0.86, 0.92], [-half * 0.5, 1.0], [half * 0.55, 1.0], [half * 0.88, 0.8], [half, 0.45]]
		for n in line.size() - 1:
			put.call(body, Solid.drum(Vector3(0, 0, line[n][0]), Vector3(0, 0, line[n + 1][0]), line[n][1] * tall * 1.15, line[n + 1][1] * tall * 1.15).painted(Color.WHITE))
		if kind == Traffic.BUS:
			for level: float in [0.9, -1.1]:
				put.call(trim, Solid.block(Vector3(0, level, 0), Vector3(tall * 1.12, 0.6, half * 0.72)).painted(MegacityWorks.AMBER, 0.0, 1.0))
			put.call(trim, Solid.block(Vector3(0, tall * 1.1, -2.0), Vector3(1.2, 0.8, half * 0.5)).painted(MegacityWorks.CHROME))
		elif kind == Traffic.VAN:
			put.call(trim, Solid.block(Vector3(0, 0.9, -half * 0.62), Vector3(tall * 0.95, 0.7, half * 0.16)).painted(MegacityWorks.CYAN, 0.0, 0.7))
			put.call(trim, Solid.block(Vector3(0, 0.2, half * 0.1), Vector3(tall * 1.12, 0.25, half * 0.6)).painted(MegacityWorks.CREAM))
		else:
			put.call(trim, Solid.ball(Vector3(0, tall * 0.75, -half * 0.05), tall * 0.82).painted(Color("8fdcf0"), 0.0, 0.45))
			put.call(trim, Solid.drum(Vector3(0, tall * 0.55, -half * 0.05), Vector3(0, tall * 0.85, -half * 0.05), tall * 0.92, tall * 0.88).painted(MegacityWorks.CHROME))
			if kind == Traffic.CAB:
				put.call(trim, Solid.block(Vector3(0, tall * 1.75, -half * 0.05), Vector3(1.3, 0.45, 0.6)).painted(MegacityWorks.PEARL, 0.0, 1.0))
				put.call(trim, Solid.block(Vector3(0, 0.1, half * 0.05), Vector3(tall * 1.12, 0.3, half * 0.4)).painted(MegacityWorks.COAL))
		for side: float in [-1.0, 1.0]:
			# Tail fins, pods that carry it, lamps before and behind
			put.call(body, Solid.block(Vector3(side * tall * 0.8, tall * 0.8, half * 0.74), Vector3(0.18, tall * 0.55, half * 0.24), Basis(Vector3.RIGHT, -0.25)).painted(Color.WHITE))
			put.call(trim, Solid.drum(Vector3(side * tall * 1.15, -tall * 0.6, -half * 0.55), Vector3(side * tall * 1.15, -tall * 0.6, half * 0.7), 0.75, 0.45).painted(MegacityWorks.CHROME), 8)
			put.call(trim, Solid.block(Vector3(side * tall * 1.15, -tall * 0.6 - 0.75, half * 0.05), Vector3(0.4, 0.2, half * 0.55)).painted(MegacityWorks.CYAN, 0.0, 1.0))
			put.call(trim, Solid.ball(Vector3(side * tall * 0.62, 0, -half * 0.88), 0.75).painted(MegacityWorks.PEARL, 0.0, 1.0), 8)
			put.call(trim, Solid.block(Vector3(side * tall * 0.8, tall * 1.0, half * 0.98), Vector3(0.35, 0.7, 0.35)).painted(MegacityWorks.SCARLET, 0.0, 1.0))
		put.call(trim, Solid.drum(Vector3(0, -0.3, -half * 1.0), Vector3(0, -0.3, -half * 0.94), tall * 0.5, tall * 0.62).painted(MegacityWorks.CHROME))
	if body.points.is_empty():
		_piece(body, Solid.ball(Vector3.ZERO, 0.1).painted(Color.WHITE), Vector3.ZERO, 0.0)
	return [_deck_mesh(body), _deck_mesh(trim)]


## A space bus, big and bright. Pilots come up from behind, so its tail tells the most: a ring
## of light, a wall of lamps and three jets.
func _liner(put: Callable, body: Deck, trim: Deck) -> void:
	var line := [[-33.0, 3.6], [-29.0, 6.4], [-20.0, 8.3], [21.0, 8.3], [28.0, 7.2], [31.0, 6.6]]
	for n in line.size() - 1:
		put.call(body, Solid.drum(Vector3(0, 0, line[n][0]), Vector3(0, 0, line[n + 1][0]), line[n][1], line[n + 1][1]).painted(Color.WHITE), 14)
	for z: float in [-20.0, -9.0, 10.0, 21.0]:
		put.call(trim, Solid.drum(Vector3(0, 0, z - 0.6), Vector3(0, 0, z + 0.6), 8.7, 8.7).painted(MegacityWorks.CHROME), 14)
	for side: float in [-1.0, 1.0]:
		for z: float in [-14.5, 15.5]:
			put.call(trim, Solid.block(Vector3(side * 7.2, 3.4, z), Vector3(0.9, 1.5, 4.4), Basis(Vector3.BACK, side * 0.4)).painted(MegacityWorks.AMBER, 0.0, 1.0))
		put.call(trim, Solid.block(Vector3(side * 6.4, -5.2, 0), Vector3(0.7, 0.6, 24)).painted(MegacityWorks.CYAN, 0.0, 1.0))
		put.call(trim, Solid.ball(Vector3(side * 4.4, -1.5, -30.0), 1.9).painted(MegacityWorks.PEARL, 0.0, 1.0))
		# Fins with lamps at their tips
		put.call(body, Solid.block(Vector3(side * 8.6, 6.4, 24), Vector3(0.6, 5.2, 7), Basis(Vector3.BACK, side * -0.6) * Basis(Vector3.RIGHT, -0.35)).painted(Color.WHITE))
		put.call(trim, Solid.ball(Vector3(side * 11.4, 11.0, 29), 1.7).painted(MegacityWorks.SCARLET, 0.0, 1.0))
	# Its name, to be read from either side
	var sign := Solid.block(Vector3(0, 0.4, 0.5), Vector3(8.6, 4.3, 8.75), Basis(Vector3.UP, PI * 0.5)).painted(MegacityWorks.PINK, 0.0, 1.0)
	sign.rough = 10.0 + 6.0 # ROCKET
	put.call(trim, sign)
	put.call(trim, Solid.block(Vector3(0, 3.6, -26.6), Vector3(4.2, 1.7, 2.4), Basis(Vector3.RIGHT, 0.5)).painted(MegacityWorks.CYAN, 0.0, 0.8)) # windscreen
	put.call(trim, Solid.block(Vector3(0, 9.4, 4), Vector3(0.6, 2.2, 17)).painted(MegacityWorks.CHROME))
	put.call(trim, Solid.drum(Vector3(0, 0, 31), Vector3(0, 0, 31.6), 6.3, 6.3).painted(MegacityWorks.COAL), 14)
	for k in 14: # the ring
		var a := TAU * k / 14.0
		var b := TAU * (k + 1) / 14.0
		put.call(trim, Solid.drum(Vector3(cos(a), sin(a), 0) * 8.0 + Vector3(0, 0, 30.6), Vector3(cos(b), sin(b), 0) * 8.0 + Vector3(0, 0, 30.6), 1.4, 1.4).painted(MegacityWorks.SCARLET, 0.0, 1.0), 6)
	put.call(trim, Solid.block(Vector3(0, 2.7, 31.8), Vector3(4.6, 1.3, 0.4)).painted(MegacityWorks.AMBER, 0.0, 1.0))
	for x: float in [-3.4, 0.0, 3.4]:
		put.call(trim, Solid.drum(Vector3(x, -2.0, 31.4), Vector3(x, -2.0, 33.6), 1.6, 1.3).painted(MegacityWorks.CHROME), 8)
		put.call(trim, Solid.drum(Vector3(x, -2.0, 33.5), Vector3(x, -2.0, 52.0), 1.3, 0.1).painted(MegacityWorks.CYAN, 0.0, 1.0), 8)


## The same car with only what can be seen from afar.
func _far_car(kind: int) -> Array[ArrayMesh]:
	if kind == Traffic.LINER: # there are few of them, and they have to be seen
		return _car(kind)
	var body := Deck.new()
	var trim := Deck.new()
	var half: float = Traffic.LONG[kind] * 0.5
	var tall: float = Traffic.THICK[kind] * 0.62
	var put := func(into: Deck, s: Solid) -> void:
		s.sides = 6
		_piece(into, s, Vector3.ZERO, 0.7)
	if kind == Traffic.TRAIN:
		put.call(body, Solid.drum(Vector3(0, 0, -72), Vector3(0, 0, 72), 5.6, 5.6).painted(MegacityWorks.CREAM))
		for end: float in [-1.0, 1.0]:
			put.call(trim, Solid.drum(Vector3(0, 0, end * 72.0), Vector3(0, -1.0, end * 82.0), 5.6, 2.6).painted(MegacityWorks.RUST))
			put.call(trim, Solid.block(Vector3(end * 5.0, 1.6, 0), Vector3(0.9, 1.3, 70)).painted(MegacityWorks.AMBER, 0.0, 1.0))
	else:
		var blunt := 0.55 if kind == Traffic.BUS or kind == Traffic.VAN else 0.3
		var line := [[-half, blunt], [-half * 0.6, 0.95], [half * 0.45, 0.95], [half, blunt * 0.8]]
		for n in 3:
			put.call(body, Solid.drum(Vector3(0, 0, line[n][0]), Vector3(0, 0, line[n + 1][0]), line[n][1] * tall * 1.15, line[n + 1][1] * tall * 1.15).painted(Color.WHITE))
		if kind == Traffic.BUS:
			put.call(trim, Solid.block(Vector3.ZERO, Vector3(tall * 1.12, 1.2, half * 0.72)).painted(MegacityWorks.AMBER, 0.0, 1.0))
		else:
			put.call(trim, Solid.block(Vector3(0, tall * 0.95, -half * 0.05), Vector3(tall * 0.6, tall * 0.5, tall * 0.7)).painted(Color("8fdcf0"), 0.0, 0.45))
		put.call(trim, Solid.block(Vector3(0, 0, -half * 0.92), Vector3(tall * 0.75, 0.6, 0.6)).painted(MegacityWorks.PEARL, 0.0, 1.0))
		put.call(trim, Solid.block(Vector3(0, tall * 0.8, half * 0.98), Vector3(tall * 0.95, 0.6, 0.35)).painted(MegacityWorks.SCARLET, 0.0, 1.0))
		put.call(trim, Solid.block(Vector3(0, -tall * 0.75, half * 0.05), Vector3(tall * 1.2, 0.25, half * 0.55)).painted(MegacityWorks.CYAN, 0.0, 1.0))
	return [_deck_mesh(body), _deck_mesh(trim)]


## The getaway cars.
func _show_guards(eye: Vector3, _moved: bool) -> void:
	var time := _time()
	var there := {}
	for car in _city.chases_near(eye, time):
		if _city.broken.has(car.id) or (car.turret - _city.shift()).distance_to(eye) > SEEN:
			continue
		there[car.id] = true
		if not _ports.has(car.id):
			_ports[car.id] = _show(_port_mesh(), _ground_material, self)
		var node: MeshInstance3D = _ports[car.id]
		node.position = car.turret - _city.shift()
		var way := _city.chase_at(car.id.x, car.id.y, time + 0.1) - car.turret
		var after := _city.chase_at(car.id.x, car.id.y, time + 0.5) - _city.chase_at(car.id.x, car.id.y, time + 0.4)
		node.basis = Basis.looking_at(way) * Basis(Vector3.BACK, clampf(Vector2(way.x, way.z).angle_to(Vector2(after.x, after.z)) * -4.0, -0.9, 0.9))
	for id: Vector3i in _ports.keys():
		if not there.has(id):
			_ports[id].queue_free()
			_ports.erase(id)


func _port_mesh() -> ArrayMesh:
	var made := Deck.new()
	var put := func(s: Solid) -> void:
		s.sides = 12
		_piece(made, s, Vector3.ZERO, 0.9)
	var line := [[-15.0, 1.0], [-11.0, 2.8], [-3.0, 4.0], [7.0, 3.6], [14.0, 1.8]]
	for n in line.size() - 1:
		put.call(Solid.drum(Vector3(0, 0, line[n][0]), Vector3(0, 0, line[n + 1][0]), line[n][1], line[n + 1][1]).painted(MegacityWorks.SCARLET))
	put.call(Solid.ball(Vector3(0, 2.6, 0), 3.0).painted(MegacityWorks.CYAN, 0.0, 0.6))
	for side: float in [-1.0, 1.0]:
		put.call(Solid.drum(Vector3(side * 5.0, -1.6, -6), Vector3(side * 5.0, -1.6, 12), 1.9, 1.5).painted(MegacityWorks.CHROME))
		put.call(Solid.drum(Vector3(side * 5.0, -1.6, 12), Vector3(side * 5.0, -1.6, 27), 1.5, 0.2).painted(MegacityWorks.AMBER, 0.0, 1.0))
		put.call(Solid.block(Vector3(side * 3.0, 4.0, 11), Vector3(0.4, 3.4, 4), Basis(Vector3.RIGHT, -0.3)).painted(MegacityWorks.CREAM))
		put.call(Solid.ball(Vector3(side * 2.6, 0.2, -11.6), 1.3).painted(MegacityWorks.PEARL, 0.0, 1.0))
	for k in 12: # a ring of light, to find it by
		var a := TAU * k / 12.0
		var b := TAU * (k + 0.55) / 12.0
		put.call(Solid.drum(Vector3(cos(a), sin(a), 0) * 13.0, Vector3(cos(b), sin(b), 0) * 13.0, 0.6, 0.6).painted(MegacityWorks.SCARLET, 0.0, 1.0))
	return _deck_mesh(made)


# Chunks -------------------------------------------------------------------------------------------------

func _place_extras(job: Job, piece: MeshInstance3D) -> void:
	super(job, piece)
	var plating := job as Plating
	for name: String in plating.deck.layers:
		_show(_deck_mesh(plating.deck.layers[name]), _layers[name], piece)
	for m: Mover in _movers.get(job.chunk, []):
		var deck: Deck = plating.moving.get(m.motion)
		if deck:
			for name: String in deck.layers:
				var node := _show(_deck_mesh(deck.layers[name]), _layers[name], m.node)
				node.extra_cull_margin = 260.0


# On other threads: nothing here may touch nodes ------------------------------------------------------

func _build(job: Job) -> void:
	super(job)
	var plating := job as Plating
	if job.step < 4:
		_decorate(plating)
	_far_traffic(plating)


## Which house a cell belongs to, or null.
func _house(ix: int, iz: int) -> Megacity.Building:
	var p := _city.parcel_at(ix, iz)
	if p:
		for b in p.buildings:
			if b.holds(ix, iz):
				return b
	return null


## Paint, and what walls are made of plus the share that tells houses apart.
func _looks_of(dice: int, x: float, z: float) -> Array:
	var quarter := _city.quarter(x, z)
	return [Color(WALLS[quarter][dice % 4]), 2.0 + (dice >> 4) % 3 + (quarter * 25 + (dice >> 8) % 25) / 100.0]


func _top_face(deck: Deck, chunk: Vector2i, bends: PackedFloat32Array, x0: int, x1: int, z0: int, z1: int, y: float, sun: float, _trench: bool, _cross: bool) -> void:
	const C := Surface.CELL
	const N := Surface.CHUNK
	var a := Vector3(x0 * C + bends[z0], y, z0 * C)
	var b := Vector3(x1 * C + bends[z0], y, z0 * C)
	var c := Vector3(x1 * C + bends[z1], y, z1 * C)
	var d := Vector3(x0 * C + bends[z1], y, z1 * C)
	var uv0 := Vector2(x0 * C, z0 * C)
	var uv1 := Vector2(x1 * C, z1 * C)
	if y > 1.0:
		var tone := Color(_mix[1], sun)
		_quad(deck, a, b, c, d, Vector3.UP, tone, tone, uv0, uv1, Vector2(0.0, 7.2))
		return
	var column := Megacity._strip(chunk.x * N + x0, false).z
	var row := Megacity._strip(chunk.y * N + z0, true).z
	var tone := Color(_paint[1], sun)
	if column > 0 and row > 0:
		_quad(deck, a, b, c, d, Vector3.UP, tone, tone, uv0, uv1, Vector2(0.0, 5.3))
	elif column <= 0 and row <= 0:
		_quad(deck, a, b, c, d, Vector3.UP, tone, tone, uv0, uv1, Vector2(0.0, 5.2))
	elif column <= 0: # runs north
		var off := SIDE * 0.5 if column < 0 else 0.0 if x0 < N / 2 else SIDE
		_quad(deck, a, b, c, d, Vector3.UP, tone, tone, uv0 - Vector2(off, 0), uv1 - Vector2(off, 0), Vector2(0.0, 5.0 if column < 0 else 5.1))
	else: # runs east: UV turned by a quarter
		var off := SIDE * 0.5 if row < 0 else 0.0 if z0 < N / 2 else SIDE
		_quad(deck, d, a, b, c, Vector3.UP, tone, tone, Vector2(off - z1 * C, x0 * C), Vector2(off - z0 * C, x1 * C), Vector2(0.0, 5.05 if row < 0 else 5.1))


func _wall(deck: Deck, a: Vector3, b: Vector3, low: float, high: float, facing: float, sun: float, from: Vector2, along: Vector2, line: int) -> void:
	var normal := (b - a).cross(Vector3.UP).normalized() * -facing
	var middle := (a + b) * 0.5
	var lit := 0.0
	if normal.dot(_sun) > 0.02:
		lit = sun if high - low < 40.0 else maxf(sun, _sunlit(from, middle + Vector3(0, high - 4.0, 0) + normal * 2.0))
	var inner := middle - normal * 3.0
	var z := from.y + inner.z
	var ix := floori((from.x + inner.x - _city.bend(z)) / Surface.CELL)
	var iz := floori(z / Surface.CELL)
	var house := _house(ix, iz)
	var look := _looks_of(house.dice if house else _city._roll(ix >> 2, iz >> 2) >> 9 & 0x7fffffff, (house.x if house else ix) * Surface.CELL, (house.z if house else iz) * Surface.CELL)
	var tone := Color(look[0], minf(lit, 1.0))
	var u0 := fposmod(along.x, 9600.0)
	_quad(deck, a + Vector3(0, low, 0), b + Vector3(0, low, 0), b + Vector3(0, high, 0), a + Vector3(0, high, 0), normal, Color(tone.darkened(0.12), minf(lit, sun)), tone, Vector2(u0, low), Vector2(u0 + along.y - along.x, high), Vector2(-high, look[1] + 0.002))


func _piece(deck: Deck, part: Solid, foot: Vector3, sun: float) -> void:
	if part.rough > 9.5:
		_sign_face(deck, part, foot)
		return
	if part.rough > 4.5:
		_beam(deck.layer("beam"), part, foot)
		return
	if part.rough > 1.5 and part.rough < 2.5: # panes
		var side := part.basis.x * part.box.x
		var up := part.basis.z * part.box.z
		var m := foot + part.a
		_quad(deck.layer("glass"), m - side - up, m + side - up, m + side + up, m - side + up, part.basis.y, Color.WHITE, Color.WHITE, Vector2.ZERO, Vector2(part.box.x, part.box.z) * 2.0, Vector2.ZERO)
		return
	var before := deck.more.size()
	super(deck, part, foot, sun)
	var kind := 1.0
	var tint := Color(part.tint, 1.0)
	if part.rough > 3.5:
		kind = _looks_of(absi(hash(foot + part.a)), 0.0, 0.0)[1]
		kind = (3.0 if absi(hash(foot)) % 2 else 2.0) + fposmod(kind, 1.0)
	elif part.glow >= 0.4 or tint == MegacityWorks.COAL:
		kind = 0.0
	elif tint == MegacityWorks.CHROME or tint == MegacityWorks.BRASS or tint == Color.WHITE:
		kind = 6.0
	var glow := part.glow if part.rough < 3.5 else 0.0
	for n in range(before, deck.more.size()):
		deck.more[n] = Vector2(glow, kind + 0.002)


## Both faces of a sign or poster, each to be read from its own side.
func _sign_face(deck: Deck, part: Solid, foot: Vector3) -> void:
	var cell := int(part.rough - 10.0)
	var at := Vector2(cell % 4 * 0.125, cell / 4 * 0.25)
	var size := Vector2(0.125, 0.25)
	if cell >= MegacityWorks.UPRIGHT:
		at = Vector2(0.5 + (cell - MegacityWorks.UPRIGHT) % 8 * 0.0625, 0.5 * int(cell >= MegacityWorks.POSTERS))
		size = Vector2(0.0625, 0.5)
	at += size * 0.004
	size *= 0.992
	var own := (absi(hash(foot + part.a)) % 100) / 100.0 + 0.002
	var tone := Color(part.tint, 1.0)
	for face: float in [-1.0, 1.0]:
		var out := part.basis.z * face
		var right := part.basis.x * face * part.box.x
		var up := part.basis.y * part.box.y
		var m := foot + part.a + out * part.box.z
		_quad(deck, m - right - up, m + right - up, m + right + up, m - right + up, out, tone, tone, Vector2(at.x, at.y + size.y), Vector2(at.x + size.x, at.y), Vector2(0.0, (9.0 if cell >= MegacityWorks.POSTERS else 8.0) + minf(own, 0.99)))


## The light of a lamp, as a cone without ends.
func _beam(deck: Deck, part: Solid, foot: Vector3) -> void:
	const N := 14
	var way := (part.b - part.a).normalized()
	var right := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
	var up := right.cross(way)
	for k in N:
		var out: Array[Vector3] = []
		for n: int in [k, k + 1]:
			out.append(right * cos(TAU * n / N) + up * sin(TAU * n / N))
		var i := deck.points.size()
		for corner: Array in [[part.a, part.ra, 0, 0.0], [part.a, part.ra, 1, 0.0], [part.b, part.rb, 1, 1.0], [part.b, part.rb, 0, 1.0]]:
			deck.points.append(foot + corner[0] + out[corner[2]] * corner[1])
			deck.normals.append(out[corner[2]])
			deck.colors.append(Color.WHITE)
			deck.extra.append(Vector2.ZERO)
			deck.more.append(Vector2(0.0, corner[3]))
		deck.order.append_array([i, i + 1, i + 2, i, i + 2, i + 3])


# What hangs on the houses. It stands out so little that it need not be solid ----------------------------------

func _decorate(job: Plating) -> void:
	var from := Vector2(job.chunk) * SIDE
	var seen := {}
	for x: int in [2, 10, Surface.CHUNK - 3]:
		for z: int in [2, 10, Surface.CHUNK - 3]:
			var p := _city.parcel_at(job.chunk.x * Surface.CHUNK + x, job.chunk.y * Surface.CHUNK + z)
			if p == null or seen.has(p):
				continue
			seen[p] = true
			for b in p.buildings:
				if Megacity._middle_in(job.chunk, b.x, b.z, b.w, b.d):
					_dress_house(job, b, from)


func _dress_house(job: Plating, b: Megacity.Building, from: Vector2) -> void:
	const C := Surface.CELL
	var deck := job.deck
	var rng := RandomNumberGenerator.new()
	rng.seed = b.dice + 9
	var quarter := _city.quarter(b.x * C, b.z * C)
	var neon: Array = MegacityWorks.NEON[quarter]
	var wall := Color(_looks_of(b.dice, b.x * C, b.z * C)[0])
	var low := b.steps[0]
	var spot := func(ix: float, iz: float, y: float) -> Vector3:
		return Vector3(ix * C - from.x + _city.bend(iz * C), y, iz * C - from.y)
	var fine := job.step == 1
	# Round towers at the corners, a little higher than the roof between them
	if fine and low < 260.0 and (b.dice >> 13) % 100 < 60:
		var tone: Color = neon[(b.dice >> 3) % 3]
		for sx: int in [0, 1]:
			for sz: int in [0, 1]:
				var at: Vector3 = spot.call(b.x + b.w * sx, b.z + b.d * sz, 0.0)
				at += Vector3(4.5 - 9.0 * sx, 0, 4.5 - 9.0 * sz)
				var s := Solid.drum(at, at + Vector3(0, low + 5.0, 0), 7, 7).painted(wall.lightened(0.12))
				s.sides = 10
				_piece(deck, s, Vector3.ZERO, 0.6)
				s = Solid.drum(at + Vector3(0, low + 5.0, 0), at + Vector3(0, low + 7.0, 0), 7.4, 7.4).painted(tone, 0.0, 1.0)
				s.sides = 10
				_piece(deck, s, Vector3.ZERO, 0.6)
				s = Solid.drum(at + Vector3(0, low + 7.0, 0), at + Vector3(0, low + 14.0, 0), 6.6, 1.0).painted(MegacityWorks.CHROME)
				s.sides = 10
				_piece(deck, s, Vector3.ZERO, 0.6)
	for side in 4: # north, south, west, east
		var along_x := side < 2
		var end := side % 2
		var long := (b.w if along_x else b.d) * C
		var ix := b.x + b.w * 0.5 if along_x else float(b.x + b.w * end)
		var iz := float(b.z + b.d * end) if along_x else b.z + b.d * 0.5
		var out := Vector3(0, 0, end * 2.0 - 1.0) if along_x else Vector3(end * 2.0 - 1.0, 0, 0)
		var beyond := Vector2i(floori(ix + out.x * 0.5), floori(iz + out.z * 0.5))
		var open := Megacity._strip(beyond.x, false).z <= 0 or Megacity._strip(beyond.y, true).z <= 0
		if low < 40.0:
			continue
		var way := _city.trench_way(iz * C)
		var face := Basis(Vector3.UP.cross(out), Vector3.UP, out)
		if not along_x: # this wall follows the bend
			out = Vector3.UP.cross(way) * out.x
			face = Basis(Vector3.UP.cross(out), Vector3.UP, out)
		var foot: Vector3 = spot.call(ix, iz, 0.0)
		var dice := rng.randi() % 100
		var tone: Color = neon[rng.randi() % 3]
		if open and dice < 34: # flat on the wall
			var wide := minf(long * 0.36, 42.0)
			var up := rng.randf_range(24.0 + wide * 0.5, maxf(low - wide * 0.5 - 8.0, 25.0 + wide * 0.5))
			var poster := rng.randf() < 0.35 and low > 70.0
			var half := Vector2(minf(wide * 0.5, low * 0.2), minf(wide, low * 0.4)) if poster else Vector2(wide, wide * 0.5)
			if poster:
				up = clampf(up, half.y + 20.0, maxf(low - half.y - 6.0, half.y + 20.0))
			var back := Solid.block(foot + out * 0.6 + Vector3(0, up, 0), Vector3(half.x + 1.4, half.y + 1.4, 0.8), face).painted(MegacityWorks.COAL)
			_piece(deck, back, Vector3.ZERO, 0.5)
			var s := Solid.block(foot + out * 1.6 + Vector3(0, up, 0), Vector3(half.x, half.y, 0.1), face).painted(tone, 0.0, 1.0)
			s.rough = 10.0 + (MegacityWorks.POSTERS + rng.randi() % 8 if poster else rng.randi() % MegacityWorks.UPRIGHT)
			_piece(deck, s, Vector3.ZERO, 1.0)
		elif dice < 78: # upright, standing out into the street
			var tall := clampf(low * 0.24, 13.0, 25.0)
			var up := rng.randf_range(20.0 + tall, maxf(low - tall, 21.0 + tall))
			var turned := Basis(out, Vector3.UP, out.cross(Vector3.UP))
			var middle := foot + face.x * rng.randf_range(-0.36, 0.36) * long + Vector3(0, up, 0) + out * (tall * 0.5 + 1.5)
			_piece(deck, Solid.block(middle, Vector3(tall * 0.5 + 0.8, tall + 0.8, 0.9), turned).painted(MegacityWorks.COAL), Vector3.ZERO, 0.5)
			var s := Solid.block(middle, Vector3(tall * 0.5, tall, 1.1), turned).painted(tone, 0.0, 1.0)
			s.rough = 10.0 + MegacityWorks.UPRIGHT + rng.randi() % 8
			_piece(deck, s, Vector3.ZERO, 1.0)
		if fine and open: # a canopy with bulbs over the door
			var canopy := foot + out * 4.0 + Vector3(0, 13.5, 0)
			_piece(deck, Solid.block(canopy, Vector3(minf(long * 0.2, 18.0), 1.2, 4.5), face).painted(MegacityWorks.CREAM), Vector3.ZERO, 0.5)
			_piece(deck, Solid.block(canopy + out * 4.6, Vector3(minf(long * 0.2, 18.0), 0.7, 0.3), face).painted(tone, 0.0, 1.0), Vector3.ZERO, 1.0)
			_piece(deck, Solid.block(canopy - Vector3(0, 1.4, 0), Vector3(minf(long * 0.2, 18.0) * 0.9, 0.2, 3.6), face).painted(MegacityWorks.PEARL, 0.0, 1.0), Vector3.ZERO, 1.0)


## The avenue's sides have their own low houses, which need no pipes.
func _trim(_deck: Deck, _chunk: Vector2i, _ups: PackedFloat32Array, _sunny: PackedFloat32Array, _bends: PackedFloat32Array) -> void:
	pass


## Small things on roofs and along the pavements.
func _strew(job: Plating, _from: Vector2, ups: PackedFloat32Array, sunny: PackedFloat32Array, bends: PackedFloat32Array, _trench: bool) -> void:
	const N := Surface.CHUNK
	const C := Surface.CELL
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_land.dice, job.chunk.x, job.chunk.y, 9])
	for z in N:
		for x in N:
			var y := ups[z * N + x]
			var at := Vector3((x + 0.5) * C + (bends[z] + bends[z + 1]) * 0.5, y, (z + 0.5) * C)
			var turn := Basis(Vector3.UP, PI * 0.5 * (rng.randi() % 4))
			if y > 1.0:
				if rng.randf() < 0.45:
					_put_bit(job, ["tank", "vents", "vents", "mast", "skylight", "garden"][rng.randi() % 6], turn, at, 1.0, sunny[z * N + x])
				continue
			var column := Megacity._strip(job.chunk.x * N + x, false).z
			var row := Megacity._strip(job.chunk.y * N + z, true).z
			if column > 0 and row > 0: # squares and alleys
				if rng.randf() < 0.3:
					_put_bit(job, ["tree", "tree", "kiosk", "lamp"][rng.randi() % 4], turn, at, 1.0, sunny[z * N + x])
			elif column < 0 and row > 0 and x in [4, 15]:
				_put_bit(job, "lamp" if z % 2 else "tree", Basis(Vector3.UP, 0.0 if x == 4 else PI), at, 1.0, sunny[z * N + x])
			elif row < 0 and column > 0 and z in [4, 15]:
				_put_bit(job, "lamp" if x % 2 else "tree", Basis(Vector3.UP, PI * 0.5 * (-1.0 if z == 4 else 1.0)), at, 1.0, sunny[z * N + x])


func _bit(kind: String) -> ArrayMesh:
	var deck := Deck.new()
	var put := func(s: Solid, tone: Color, glow := 0.0) -> void:
		s.sides = 7
		_piece(deck, s.painted(tone, 0.0, glow), Vector3.ZERO, 1.0)
	match kind:
		"tank":
			for k in 4:
				put.call(Solid.drum(Vector3(3.0 * (k % 2 * 2 - 1), 0, 3.0 * (k / 2 * 2 - 1)), Vector3(2.4 * (k % 2 * 2 - 1), 5, 2.4 * (k / 2 * 2 - 1)), 0.3, 0.3), MegacityWorks.COAL)
			put.call(Solid.drum(Vector3(0, 5, 0), Vector3(0, 11, 0), 3.8, 3.8), MegacityWorks.RUST)
			put.call(Solid.drum(Vector3(0, 11, 0), Vector3(0, 14, 0), 4.1, 0.3), MegacityWorks.CHROME)
		"vents":
			put.call(Solid.block(Vector3(-2, 1.6, 0), Vector3(4, 2, 5)), MegacityWorks.TEAL)
			for k in 2:
				put.call(Solid.drum(Vector3(5, 0, k * 5.0 - 2.5), Vector3(5, 4.5, k * 5.0 - 2.5), 1.0, 1.0), MegacityWorks.CHROME)
				put.call(Solid.ball(Vector3(5, 5.2, k * 5.0 - 2.5), 1.7), MegacityWorks.CHROME)
		"mast":
			put.call(Solid.block(Vector3(0, 1, 0), Vector3(2.4, 1.6, 2.4)), MegacityWorks.COAL)
			put.call(Solid.drum(Vector3.ZERO, Vector3(0, 14, 0), 0.5, 0.2), MegacityWorks.CHROME)
			for k in 3:
				put.call(Solid.drum(Vector3(0, 6.0 + k * 2.6, 0), Vector3(0, 6.5 + k * 2.6, 0), 2.6 - k * 0.7, 2.6 - k * 0.7), MegacityWorks.BRASS)
			put.call(Solid.ball(Vector3(0, 14.4, 0), 0.8), MegacityWorks.SCARLET, 1.0)
		"skylight":
			put.call(Solid.block(Vector3(0, 0.8, 0), Vector3(6, 1.2, 4)), MegacityWorks.CREAM)
			put.call(Solid.block(Vector3(0, 2.2, 0), Vector3(5.2, 0.5, 3.2)), MegacityWorks.AMBER, 0.8)
		"garden":
			for k in 3:
				put.call(Solid.ball(Vector3(k * 5.0 - 5.0, 1.8, k % 2 * 4.0 - 2.0), 2.4 + k % 2), Color("4d8a55"))
			put.call(Solid.drum(Vector3(5, 0, 3), Vector3(5, 4, 3), 0.3, 0.3), MegacityWorks.CHROME)
			put.call(Solid.ball(Vector3(5, 4.6, 3), 0.9), MegacityWorks.PEARL, 1.0)
		"lamp": # leans over the road, along +X
			put.call(Solid.drum(Vector3(-7, 0, 0), Vector3(-7, 1.6, 0), 1.4, 0.9), MegacityWorks.COAL)
			put.call(Solid.drum(Vector3(-7, 0, 0), Vector3(-6, 11, 0), 0.5, 0.35), MegacityWorks.CHROME)
			put.call(Solid.drum(Vector3(-6, 11, 0), Vector3(-1, 13, 0), 0.35, 0.3), MegacityWorks.CHROME)
			put.call(Solid.drum(Vector3(-1, 12.2, 0), Vector3(-1, 13.4, 0), 1.7, 0.6), MegacityWorks.BRASS)
			put.call(Solid.ball(Vector3(-1, 12.0, 0), 1.2), MegacityWorks.AMBER, 1.0)
		"tree":
			put.call(Solid.drum(Vector3(-6, 0, 0), Vector3(-6, 5, 0), 0.7, 0.5), MegacityWorks.BRASS.darkened(0.5))
			put.call(Solid.ball(Vector3(-6, 7.5, 0), 3.8), Color("3f7f5a"))
		"kiosk":
			put.call(Solid.drum(Vector3.ZERO, Vector3(0, 6, 0), 2.8, 2.8), MegacityWorks.TEAL)
			put.call(Solid.drum(Vector3(0, 3, 0), Vector3(0, 5, 0), 2.95, 2.95), MegacityWorks.AMBER, 1.0)
			put.call(Solid.drum(Vector3(0, 6, 0), Vector3(0, 8, 0), 3.8, 1.0), MegacityWorks.RUST)
			put.call(Solid.ball(Vector3(0, 8.4, 0), 0.8), MegacityWorks.PINK, 1.0)
	return _deck_mesh(deck)


## Every lane that runs through a chunk, as lines of moving light.
func _far_traffic(job: Plating) -> void:
	var from := Vector2(job.chunk) * SIDE
	var into := job.deck.layer("streaks")
	var corner := Vector3(from.x, 0, from.y)
	for lane in _far_lanes(job.chunk):
		var start := from.x if lane.east else from.y
		var pieces := 1 if lane.east and not lane.avenue else 4
		if lane.east:
			start += _city.bend(lane.line)
		for n in pieces:
			var a := start + SIDE * n / pieces
			var b := start + SIDE * (n + 1) / pieces
			var p := _city.traffic.spot(lane, a) - corner
			var q := _city.traffic.spot(lane, b) - corner
			var way := (q - p).normalized()
			var i := into.points.size()
			for one: Array in [[p, -1.0, a], [p, 1.0, a], [q, 1.0, b], [q, -1.0, b]]:
				into.points.append(one[0])
				into.normals.append(way)
				into.colors.append(Color.WHITE)
				into.extra.append(Vector2(fposmod(start, 9600.0) + one[2] - start, one[1]))
				into.more.append(Vector2(lane.speed, 760.0 if lane.rail else lane.apart))
			into.order.append_array([i, i + 1, i + 2, i, i + 2, i + 3])


func _far_lanes(chunk: Vector2i) -> Array[Traffic.Lane]:
	var out: Array[Traffic.Lane] = []
	for street: Array in [[chunk.x, false, true, Station.has_trench(chunk)], [chunk.x, false, false, posmod(chunk.x, Station.TRENCH) in [2, 3]],
			[chunk.y, true, true, _city.has_cross(chunk)], [chunk.y, true, false, posmod(chunk.y, _city.cross_every) in [0, 1, 4]]]:
		if street[3]:
			out.append_array(_city.traffic.lay(street[0], street[1], street[2]))
	return out
