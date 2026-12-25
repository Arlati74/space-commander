extends SceneTree
## Takes the pictures shown in the planet menu. Needs a display.
## godot --path . --resolution 1100x590 -s tools/make_planet_pictures.gd [-- real] [ids]
## With ids, only those are taken and the mixed one is left alone.


var style := ""


func _initialize() -> void:
	if "real" in OS.get_cmdline_user_args():
		Style.use(true)
		style = "real_"
	_run.call_deferred()


func _run() -> void:
	root.msaa_3d = Viewport.MSAA_4X
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://art/planets"))
	var camera := Camera3D.new()
	camera.far = 12000.0
	camera.fov = 66.0
	root.add_child(camera)
	var strips: Array[Image] = []
	var some := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return a in Planets.IDS)
	for id: String in Planets.IDS if some.is_empty() else some:
		var land := Surface.make(12, id)
		land.set_detailed(Style.realistic)
		var view: SurfaceView = SurfaceView.make(land)
		root.add_child(view)
		var from := land.spawn.translated(Vector3(0, 95 if land is Station else 230, 0))
		var start := from
		var shown: Surface.Obstacle
		if land is Cretaceous: # a T. rex breaking out of the forest
			for n in 2500:
				for o in land.obstacles(Vector2i(n % 50 - 25, n / 50 - 25)):
					if o.kind == "rex" and from == start and land.wood(o.at.x, o.at.z) > 0.9:
						var way := land.canyon_ahead(o.at, Vector3.FORWARD, 60.0) - o.at
						var stand := land.canyon_ahead(o.at, -way, 175.0)
						stand.y = land.height(stand.x, stand.z) + 48.0
						from = Transform3D(Basis.looking_at(o.at + Vector3(0, 58, 0) - stand), stand)
						o.alarm.at = Solid.clock - 1.6
						shown = o # keeps its alarm alive
		if land is Mine: # some way down the canyon, where a drill hangs before the digger
			var stand := land.spawn.origin
			for n in 32:
				stand = land.canyon_ahead(stand, Vector3.FORWARD, 200.0)
			var to := land.canyon_ahead(stand, Vector3.FORWARD, 300.0)
			stand.y = land.height(stand.x, stand.z) + 65.0
			to.y = land.height(to.x, to.z) + 88.0
			from = Transform3D(Basis.looking_at(to - stand), stand)
		if land is NorthPole: # Santa over the front of his workshop
			var stand := land.spawn.origin
			var way := Vector3.FORWARD
			for n in 1500:
				var next := land.canyon_ahead(stand, way, 30.0)
				way = next - stand
				if land._indoors_around(Vector2(next.x, next.z) + Vector2(land.shift().x, land.shift().z), 10.0) > 0:
					break
				stand = next
			var door := stand
			stand = land.canyon_ahead(door, -way, 330.0)
			stand.y = land.height(stand.x, stand.z) + 120.0
			door.y = stand.y + 12.0
			from = Transform3D(Basis.looking_at(door - stand), stand)
			var yule := Yule.new()
			yule.visiting = true
			yule.sleigh = from * Transform3D(Basis(Vector3.UP, -1.0) * Basis(Vector3.RIGHT, 0.12), Vector3(-42, 52, -185))
			view.show_yule(yule)
		view.fill(from.origin)
		view.show_arena(false)
		camera.transform = from * Transform3D(Basis(Vector3.RIGHT, -0.06), Vector3.ZERO)
		view.follow(camera.position, Vector3.ZERO)
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var picture := root.get_texture().get_image()
		picture.resize(550, 295, Image.INTERPOLATE_LANCZOS)
		picture.convert(Image.FORMAT_RGB8)
		picture.save_png("res://art/planets/%s%s.png" % [style, id])
		strips.append(picture)
		view.queue_free()
		await process_frame
	if not some.is_empty():
		quit()
		return
	# Random: a slice of each
	var mixed := Image.create_empty(550, 295, false, Image.FORMAT_RGB8)
	for y in 295:
		for x in 550:
			var n := clampi(int((x + (y - 147) * 0.3) / 110.0), 0, 4)
			mixed.set_pixel(x, y, strips[n].get_pixel(clampi(x - n * 110 + 220, 0, 549), y))
	mixed.save_png("res://art/planets/%srandom.png" % style)
	quit()
