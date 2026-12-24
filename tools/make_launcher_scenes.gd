extends SceneTree
## Takes the moving pictures of the launcher: for each scene the place, the ships without
## it, and their flames, so that the launcher can move them apart. Needs a display.
## godot --path . --resolution 2240x1260 -s tools/make_launcher_scenes.gd -- FOLDER [draft] [SCENE ...]
## With draft it saves one picture of each scene with everything in it.
## Then tools/pack_launcher_scenes.py FOLDER puts them into launcher/art.

const SHIPS_ONLY := 2 ## render layer
## Places: a map from Maps, or a planet from Planets with how far along (m) and how high (m).
## Ships: kind, paint job, place and turn (degrees) as seen from the camera.
const SCENES := {
	"relay": {"map": "relay", "from": Vector3(330, 150, 300), "to": Vector3(-300, 40, -330), "fov": 55.0,
		"ships": [["skua", "arctic", Vector3(8.5, -5.5, -30), Vector3(14, 33, 24)], ["skua", "koi", Vector3(1, 8, -95), Vector3(8, 38, -20)]]},
	"dusk": {"planet": "dusk", "along": 0.0, "up": 190.0, "fov": 60.0, "pitch": -4.0,
		"ships": [["kestrel", "aurora", Vector3(12, -3, -36), Vector3(12, 32, 26)], ["kestrel", "raptor", Vector3(-1, 9, -110), Vector3(4, 22, -24)]]},
	"titan": {"map": "titan", "from": Vector3(-560, 215, 520), "to": Vector3(-190, 80, 90), "fov": 55.0,
		"ships": [["condor", "starliner", Vector3(15, -7, -48), Vector3(14, 36, 20)], ["skua", "neon", Vector3(12, 14, -100), Vector3(6, 60, -30)]]},
	"station": {"planet": "station", "along": 1840.0, "up": 95.0, "fov": 62.0, "pitch": -2.0,
		"ships": [["skua", "ember", Vector3(8, -4, -27), Vector3(10, 22, 30)], ["skua", "wasp", Vector3(5, 5, -80), Vector3(4, 10, -28)]]},
	"frost": {"planet": "frost", "along": 0.0, "up": 200.0, "fov": 60.0, "pitch": -4.0,
		"ships": [["kestrel", "tiger", Vector3(11.5, -4.5, -35), Vector3(14, 34, 22)], ["skua", "glacier", Vector3(2, 7, -90), Vector3(5, 30, 22)]]},
}

var _folder := ""


func _initialize() -> void:
	Style.use(true)
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_folder = args[0]
	root.msaa_3d = Viewport.MSAA_8X
	var wanted := SCENES.keys().filter(func(id: String) -> bool: return id in args)
	for id: String in wanted if wanted else SCENES.keys():
		await _take(id, "draft" in args)
	quit()


func _take(id: String, draft: bool) -> void:
	var scene: Dictionary = SCENES[id]
	var camera := Camera3D.new()
	camera.far = 12000.0
	camera.fov = scene.fov
	root.add_child(camera)
	var stand: Node3D
	var view: MapView
	if scene.has("map"):
		var world := World.new()
		stand = world
		root.add_child(world)
		world.use(scene.map)
		view = world.view
		world.view.show_gates(false)
		camera.look_at_from_position(scene.from, scene.to)
		world.view.follow(camera.position, Vector3.ZERO)
	else:
		var land := Surface.make(12, scene.planet)
		land.set_detailed(true)
		var ground: SurfaceView = SurfaceView.make(land)
		view = ground
		stand = ground
		root.add_child(ground)
		var at := land.spawn.origin
		if scene.along:
			at = land.canyon_ahead(at, Vector3.FORWARD, scene.along)
		var ahead := land.canyon_ahead(at, Vector3.FORWARD, 500.0) if scene.along else at + land.spawn.basis * Vector3(0, 0, -500)
		at.y = scene.up + (land.height(at.x, at.z) if scene.along else at.y)
		ahead.y = at.y
		camera.look_at_from_position(at, ahead)
		camera.rotate_object_local(Vector3.RIGHT, deg_to_rad(scene.pitch))
		ground.fill(at)
		ground.show_arena(false)
		ground.follow(at, Vector3.ZERO)
	view.environment.glow_enabled = true
	# A key light and a rim light that only the ships feel, so that they stand out
	for lamp: Array in [[Vector3(0.7, 1.0, 0.9), 0.75], [Vector3(-0.9, 0.5, -0.6), 0.6]]:
		var light := DirectionalLight3D.new()
		light.light_cull_mask = SHIPS_ONLY
		light.light_energy = lamp[1]
		camera.add_child(light)
		light.look_at_from_position(camera.to_global(lamp[0]), camera.global_position, camera.basis.y)
	for light: Light3D in root.find_children("*", "Light3D", true, false):
		light.layers = 1 | SHIPS_ONLY # or the camera would leave them out with the place
	var ships: Array[ShipModel] = []
	for s: Array in scene.ships:
		var guns: Array[String] = ["pulse", "pulse", "pulse", "pulse"]
		var ship := ShipModel.new(ShipStats.by_id(s[0]), guns, Skins.look(Skins.find(s[0], s[1]), Paint.NONE, 0))
		camera.add_child(ship)
		ship.position = s[2]
		ship.rotation_degrees = s[3]
		for part: Node in ship.find_children("*", "VisualInstance3D", true, false):
			(part as VisualInstance3D).layers = SHIPS_ONLY
		ships.append(ship)
	if draft:
		_flames(ships, 1.0)
		(await _shoot()).save_png("%s/%s.png" % [_folder, id])
	else:
		camera.cull_mask = 1
		(await _shoot()).save_png("%s/%s_place.png" % [_folder, id])
		# The ships before black and before white tell how much of the place shows through
		camera.cull_mask = SHIPS_ONLY
		view.environment.background_mode = Environment.BG_COLOR
		view.environment.glow_enabled = false
		for n in ships.size():
			for ship in ships:
				ship.visible = ship == ships[n]
			view.environment.background_color = Color.BLACK
			_flames(ships, 1.0)
			(await _shoot()).save_png("%s/%s_%d_lit.png" % [_folder, id, n])
			_flames(ships, 0.0)
			(await _shoot()).save_png("%s/%s_%d_black.png" % [_folder, id, n])
			view.environment.background_color = Color.WHITE
			(await _shoot()).save_png("%s/%s_%d_white.png" % [_folder, id, n])
	camera.free()
	stand.free()
	await process_frame


func _flames(ships: Array[ShipModel], power: float) -> void:
	for ship in ships:
		for direction: Vector3 in ship._plumes:
			ship._plumes[direction].set_shader_parameter("power", power if direction == Vector3.FORWARD else 0.0)


func _shoot() -> Image:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	return image
