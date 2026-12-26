extends SceneTree
## Land that is left out because nearer ground hides it must really be out of sight.
## Looks from around the eye to the tops of what was left out: something must be in the way each time.
##   godot --headless --path . -s tests/test_skyline.gd [-- planets]

var failed := 0


func _initialize() -> void:
	var planets := OS.get_cmdline_user_args()
	for id: String in planets if planets else PackedStringArray(["mesa", "frost", "northpole", "station", "atlantis"]):
		_try(id)
	print("%d failed" % failed)
	quit(1 if failed else 0)


func check(good: bool, what: String) -> void:
	print("ok   " if good else "FAIL ", what)
	failed += int(not good)


func _try(id: String) -> void:
	var land := Surface.make(7, id)
	var view := SurfaceView.make(land)
	root.add_child(view)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var at := land.spawn.origin
	var way := land.spawn.basis * Vector3.FORWARD
	var hidden := 0
	var chunks := 0
	var seen := 0
	for spot in 4:
		for n in 7:
			var next := land.canyon_ahead(at, way, 100.0)
			way = next - at
			at = next
		var eye := Vector3(at.x, land.ground(at.x, at.z).w + 50.0, at.z)
		view.fill(eye)
		view.follow(eye, Vector3.ZERO)
		view._skyline.finish()
		view.follow(eye, Vector3.ZERO)
		chunks += view._pieces.size()
		for chunk: Vector2i in view._left_out:
			if not view._left_out[chunk] & 1:
				continue
			hidden += 1
			var boxes: Array[AABB] = view._skyline._boxes[chunk]
			for n in 3:
				var box := boxes[rng.randi_range(1, Skyline.FIRST - 1)]
				var top: Vector3 = view._corner(chunk) + box.position + Vector3(rng.randf() * box.size.x, box.size.y, rng.randf() * box.size.z)
				var from := eye + Vector3(rng.randf_range(-1, 1) * Skyline.LEEWAY, rng.randf_range(-1, 1) * Skyline.LEEWAY_UP, rng.randf_range(-1, 1) * Skyline.LEEWAY)
				seen += int(_sees(land, from, top))
	check(hidden > chunks / 8, "%s: %d of %d pieces of ground are left out" % [id, hidden, chunks])
	check(seen == 0, "%s: none of them can be seen (%d can)" % [id, seen])
	view.follow(at - Vector3(0, 400, 0), Vector3.ZERO)
	check(view._left_out.is_empty(), "%s: all is shown to an eye below the ground" % id)
	view.free()


func _sees(land: Surface, from: Vector3, to: Vector3) -> bool:
	var steps := int(minf(from.distance_to(to), 2000.0) / 6.0)
	for n in range(1, steps):
		var p := from + (to - from).normalized() * n * 6.0
		if land.ground(p.x, p.z).w > p.y:
			return false
	return true
