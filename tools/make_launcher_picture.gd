extends SceneTree
## Takes the picture behind the launcher. Needs a display.
## godot --path . --resolution 1920x1080 -s tools/make_launcher_picture.gd
## then: convert launcher/art/hero.png -quality 88 launcher/art/hero.jpg


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.msaa_3d = Viewport.MSAA_4X
	var land := Surface.new(12, "mesa")
	var view := SurfaceView.new(land)
	root.add_child(view)
	var from := land.spawn.translated(Vector3(0, 215, 0))
	view.fill(from.origin)
	view.show_arena(false)
	var camera := Camera3D.new()
	camera.far = 12000.0
	camera.fov = 60.0
	root.add_child(camera)
	camera.transform = from * Transform3D(Basis(Vector3.RIGHT, -0.05), Vector3.ZERO)
	view.follow(camera.position, Vector3.ZERO)
	# Right of centre, clear of the text
	_place(camera, "skua", Vector3(10.2, -1.2, -24), Vector3(0.12, 2.45, -0.45))
	_place(camera, "kestrel", Vector3(17, 13.5, -78), Vector3(0.1, 2.35, -0.5))
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://launcher/art/hero.png")
	quit()


func _place(camera: Camera3D, id: String, at: Vector3, turn: Vector3) -> void:
	var stats := ShipStats.by_id(id)
	var guns: Array[String] = []
	for i in stats.gun_slots.size() if "gun_slots" in stats else 2:
		guns.append(Blaster.IDS[0])
	var ship := ShipModel.new(stats, guns, Skins.find(id, ""))
	ship.idle_flames()
	camera.add_child(ship)
	ship.position = at
	ship.rotation = turn
