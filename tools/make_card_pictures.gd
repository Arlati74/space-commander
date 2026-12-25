extends SceneTree
## Takes the tall pictures on the PLAY page. Needs a display, and a copy of the project
## with uncompressed textures for the realistic ones.
## godot --path . --resolution 640x1160 -s tools/make_card_pictures.gd -- FOLDER [real] [CARD ...]

const CARDS := { ## the place, the camera and where it looks, and the ships: which, decal, at, turn, from the camera
	"duel": {"map": "titan", "from": Vector3(-520, 215, 560), "to": Vector3(20, 80, 90), "fov": 52,
		"ships": [["kestrel", "ace", Vector3(-1.5, -7, -46), Vector3(16, -24, -30)], ["skua", "rival", Vector3(8, 13, -78), Vector3(24, -36, 40)]]},
	"mission": {"map": "carrier", "from": Vector3(-420, 250, -1730), "to": Vector3(-10, 0, -940), "fov": 60,
		"ships": [["condor", "gunmetal", Vector3(4, -10, -44), Vector3(16, 18, 22)], ["skua", "arctic", Vector3(-9, -1, -66), Vector3(12, 14, 26)], ["kestrel", "aurora", Vector3(12, 12, -92), Vector3(10, 14, 20)]]},
	"low": {"planet": "mesa", "up": 60.0, "along": 260.0, "pitch": -4.0, "fov": 62,
		"ships": [["skua", "ember", Vector3(1.5, -5, -26), Vector3(10, 10, -30)]]},
	"free": {"map": "relay", "from": Vector3(330, 190, 260), "to": Vector3(-30, 20, -330), "fov": 56,
		"ships": [["skua", "glacier", Vector3(-1, -5, -27), Vector3(12, 16, 30)]]},
	"online": {"map": "drift", "from": Vector3(300, 330, 1500), "to": Vector3(-60, -60, 0), "fov": 56,
		"ships": [["kestrel", "tiger", Vector3(-3, -12, -46), Vector3(20, -152, 10)], ["skua", "neon", Vector3(7, 1, -56), Vector3(16, -160, -12)], ["condor", "royal", Vector3(-6, 17, -82), Vector3(10, -152, 8)]]},
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	Style.use("real" in args)
	root.msaa_3d = Viewport.MSAA_4X
	var world := World.new()
	root.add_child(world)
	var camera := Camera3D.new()
	camera.far = 12000.0
	root.add_child(camera)
	for id: String in CARDS:
		var c: Dictionary = CARDS[id]
		if Array(args.slice(1)).any(func(a: String) -> bool: return CARDS.has(a)) and id not in args:
			continue
		camera.fov = c.fov
		if c.has("map"):
			world.use(c.map)
			world.view.show_gates(id == "free")
			world.view.show_time(40.0)
			camera.look_at_from_position(c.from, c.to)
		else:
			world.use(c.planet, 12)
			var land: Surface = world.arena
			var at := land.canyon_ahead(land.spawn.origin, Vector3.FORWARD, c.along)
			var ahead := land.canyon_ahead(at, Vector3.FORWARD, 500.0)
			at.y = c.up + land.height(at.x, at.z)
			ahead.y = at.y
			camera.look_at_from_position(at, ahead)
			camera.rotate_object_local(Vector3.RIGHT, deg_to_rad(c.pitch))
			(world.view as SurfaceView).fill(at)
			world.view.show_arena(false)
		world.view.follow(camera.position, Vector3.ZERO)
		var ships: Array[ShipModel] = []
		for s: Array in c.ships:
			var ship := ShipModel.new(ShipStats.by_id(s[0]), ["pulse"] as Array[String], Skins.RIVAL if s[1] == "rival" else Skins.look(Skins.find(s[0], s[1])))
			camera.add_child(ship)
			ship.position = s[2]
			ship.rotation_degrees = s[3]
			ship.idle_flames()
			ships.append(ship)
		for i in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_webp("%s/%s%s.webp" % [args[0], "real_" if Style.realistic else "", id], true, 0.88)
		for ship in ships:
			ship.free()
	quit()
