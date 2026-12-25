extends SceneTree
## Looks at obstacles for low flying, to judge them while making them. Needs a display.
## godot --path . --resolution 960x540 -s tools/make_feature_pictures.gd -- FOLDER PLANET KIND,KIND [real] [open or sea]
## Saves two views of each kind: as a pilot sees it, and from the side.


func _initialize() -> void:
	if "real" in OS.get_cmdline_user_args():
		Style.use(true)
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var camera := Camera3D.new()
	camera.far = 12000.0
	camera.fov = 75.0
	root.add_child(camera)
	var shape: Dictionary = Planets.ALL[args[1]].duplicate(true)
	for kind in args[2].split(","):
		var land := Surface.make(12, args[1])
		land.set_detailed(Style.realistic)
		land.shape = shape.duplicate(true)
		land.shape.busy = 1.0
		land.shape.shaft = {}
		var zone: String = "gorge" if "gorge" in args else "wood" if "wood" in args else "hall" if "hall" in args else "canyon"
		for other: String in ["canyon", "gorge", "wood", "hall"]:
			if other == "canyon" or land.shape.has(other):
				land.shape[other] = {kind: 1.0} if other == zone and not "open" in args and not "sea" in args else {}
		land.shape.open = {kind: 1.0} if "open" in args else {}
		if land.shape.has("sea"):
			land.shape.sea = {kind: 1.0} if "sea" in args else {}
			land.shape.sea_open = {}
		var found: Surface.Obstacle
		for n in 900:
			for o in land.obstacles(Vector2i(n % 30 - 15, n / 30 - 15)):
				if o.kind == kind:
					found = o
			if found:
				break
		if not found:
			print("no place found for ", kind)
			continue
		var view: SurfaceView = SurfaceView.make(land)
		root.add_child(view)
		var along := land.canyon_ahead(found.at, Vector3.FORWARD, 60.0) - found.at
		along = Vector3(along.x, 0, along.z).normalized() if "open" not in args else Vector3.FORWARD
		var back := land.canyon_ahead(found.at, -along, 330.0) if "open" not in args else found.at - along * 330.0
		back.y = maxf(found.at.y, land.height(back.x, back.z)) + 75.0
		view.fill(found.at)
		view.show_arena(false)
		var shots := {"front": [back, found.at + Vector3(0, 80, 0)], "side": [found.at + along * 130.0 + Vector3(0, 230, 0) - along.cross(Vector3.UP) * 90.0, found.at + Vector3(0, 50, 0)]}
		for name: String in shots:
			camera.position = shots[name][0]
			camera.look_at(shots[name][1])
			view.follow(camera.position, Vector3.ZERO)
			for i in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s_%s_%s%s.png" % [args[0], args[1], kind, name, "_real" if Style.realistic else ""])
		view.free()
	quit()
