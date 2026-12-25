extends SceneTree
## Shows paint jobs side by side. Needs a display.
## godot --path . -s tools/make_skin_pictures.gd -- FILE.png [ship] [real] [n=7] [colors=d9202e,,2f62e0] [only=tiger] [view=front|back|top|side|below]

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var words := {}
	for a in args.slice(1):
		if "=" in a:
			words[a.get_slice("=", 0)] = a.get_slice("=", 1)
	Style.use("real" in args)
	var ships: Array = ShipStats.IDS.filter(func(id: String) -> bool: return id in args)
	if ships.is_empty():
		ships = ShipStats.IDS
	var shots := []
	for ship: String in ships:
		for skin: Dictionary in Skins.all(ship) + [Skins.RIVAL]:
			if skin.id in words.get("only", skin.id).split(","):
				for view: String in words.get("view", "front,back").split(","):
					shots.append([ship, skin, view])
	var across := int(words.get("across", "4"))
	var cell := Vector2i(int(words.get("w", "720")), int(words.get("w", "720")) * 5 / 8)
	var sheet := Image.create(cell.x * mini(across, shots.size()), cell.y * ceili(float(shots.size()) / across), false, Image.FORMAT_RGB8)
	var view := SubViewport.new()
	view.size = cell
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	root.add_child(view)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("33435f")
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.62, 0.7, 0.9)
	world.environment.ambient_light_energy = 0.75
	view.add_child(world)
	for lamp: Array in [[Vector3(-0.5, 1.2, -0.7), 1.5], [Vector3(0.8, 0.3, 0.9), 0.5]]:
		var light := DirectionalLight3D.new()
		view.add_child(light)
		light.look_at_from_position(lamp[0], Vector3.ZERO)
		light.light_energy = lamp[1]
	var camera := Camera3D.new()
	camera.fov = 30
	view.add_child(camera)
	var n := 0
	for shot: Array in shots:
		var stats := ShipStats.by_id(shot[0])
		var began := Time.get_ticks_msec()
		var model := ShipModel.new(stats, ["pulse"] as Array[String], Skins.look(shot[1], words.get("colors", ",,").split(",") as Array, int(words.get("n", "0"))))
		if n % 2 == 0:
			print("%s %s: %d ms, %d triangles" % [shot[0], shot[1].id, Time.get_ticks_msec() - began, model.hull.mesh.surface_get_arrays(0)[0].size() / 3])
		view.add_child(model)
		var from: Vector3 = {"front": Vector3(-0.75, 0.55, -1.0), "back": Vector3(0.45, 0.75, 1.0), "top": Vector3(0, 1, 0.01), "side": Vector3(1, 0.12, 0), "left": Vector3(-1, 0.12, 0), "below": Vector3(-0.4, -0.8, -0.7)}[shot[2]]
		camera.look_at_from_position(from.normalized() * stats.collision_radius * 3.5, Vector3(0, 0, -0.6))
		view.render_target_update_mode = SubViewport.UPDATE_ONCE
		await process_frame
		await RenderingServer.frame_post_draw
		var image := view.get_texture().get_image()
		image.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(image, Rect2i(Vector2i.ZERO, cell), Vector2i(n % across, n / across) * cell)
		model.free()
		n += 1
	sheet.save_png(args[0])
	quit()
