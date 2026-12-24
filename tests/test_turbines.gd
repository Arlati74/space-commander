extends SceneTree
## Do the wind turbines turn, and are their blades solid where they are drawn?
## Needs a display. godot --path . -s tests/test_turbines.gd -- [real] [PICTURE_FOLDER]

const CLOSE := 2.0 ## metres that a drawn blade may be off, with the smoothing between two steps
var failures := 0


func _initialize() -> void:
	if "real" in OS.get_cmdline_user_args():
		Style.use(true)
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


func _run() -> void:
	var land := Surface.make(12, "highland")
	land.set_detailed(Style.realistic)
	land.shape = land.shape.duplicate(true)
	land.shape.busy = 1.0
	land.shape.open = {}
	land.shape.canyon = {"turbines": 1.0}
	var found: Surface.Obstacle
	var chunk: Vector2i
	for n in 900:
		chunk = Vector2i(n % 30 - 15, n / 30 - 15)
		for o in land.obstacles(chunk):
			if o.kind == "turbines":
				found = o
		if found:
			break
	var blades := found.parts.filter(func(part: Solid) -> bool: return part.motion != null)
	check(blades.size() == 27, "three turbines have three blades each, of three pieces: %d" % blades.size())
	var view := SurfaceView.make(land)
	root.add_child(view)
	view.fill(found.at)
	var camera := Camera3D.new()
	camera.far = 12000.0
	root.add_child(camera)
	var along := land.canyon_ahead(found.at, Vector3.FORWARD, 60.0) - found.at
	var back := land.canyon_ahead(found.at, -Vector3(along.x, 0, along.z).normalized(), 330.0)
	camera.position = Vector3(back.x, maxf(found.at.y, land.height(back.x, back.z)) + 75.0, back.z)
	camera.look_at(found.at + Vector3(0, 80, 0))
	var before := PackedVector3Array()
	for turn in 3:
		Solid.clock = turn * 0.7
		view.follow(camera.position, Vector3.ZERO)
		var off := 0.0
		var spots := PackedVector3Array()
		for m: SurfaceView.Mover in view._movers.get(chunk, []):
			var own := blades.filter(func(part: Solid) -> bool: return part.motion.hub.is_equal_approx(m.motion.hub)) # the land may have made it anew
			for p: Vector3 in m.node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				var place := m.node.global_transform * p
				spots.append(place)
				var nearest := INF
				for part: Solid in own:
					nearest = minf(nearest, absf(part.gap(place - found.at).w))
				off = maxf(off, nearest)
		check(spots.size() > 0 and off < CLOSE, "blades are solid where they are drawn: %.1f m off" % off)
		if before:
			var moved := 0.0
			for n in spots.size():
				moved = maxf(moved, spots[n].distance_to(before[n]))
			check(moved > 30.0, "they have turned: the tips went %.0f m" % moved)
		before = spots
		for arg in OS.get_cmdline_user_args():
			if arg != "real":
				for n in 3:
					await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("%s/turbines_%d%s.png" % [arg, turn, "_real" if Style.realistic else ""])
	print("%d failed" % failures)
	quit(1 if failures else 0)
