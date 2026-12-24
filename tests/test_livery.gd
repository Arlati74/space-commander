extends SceneTree
## Checks that paint jobs cover every ship without holes or overlaps.
## godot --headless --path . -s tests/test_livery.gd

var failures := 0


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


func area(mesh: ArrayMesh) -> float:
	var p: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var sum := 0.0
	for i in range(0, p.size(), 3):
		sum += (p[i + 1] - p[i]).cross(p[i + 2] - p[i]).length() * 0.5
	return sum


func colors(mesh: ArrayMesh) -> int:
	var seen := {}
	for c: Color in mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
		seen[c.to_rgba32()] = true
	return seen.size()


func _initialize() -> void:
	for ship in ShipStats.IDS:
		var stats := ShipStats.by_id(ship)
		var bare := {}
		for open: bool in [false, true]:
			bare[open] = area(ShipModel._painted_hull(stats, {"id": "bare"}, open))
		var ids := {}
		for skin: Dictionary in Skins.BY_SHIP[ship] + [Skins.RIVAL]:
			ids[skin.id] = true
			var worst := 0.0
			var most := 0
			for number: int in [0, 7, 88]:
				for open: bool in [false, true]:
					var mesh := ShipModel._painted_hull(stats, Skins.look(skin, Paint.NONE, number), open)
					worst = maxf(worst, absf(area(mesh) / bare[open] - 1.0))
					most = maxi(most, mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() / 3)
			check(worst < 0.001 and most < 40000, "%s %s covers the hull: off by %.4f%%, %d triangles" % [ship, skin.id, worst * 100.0, most])
		for skin: Dictionary in Skins.BY_SHIP[ship]:
			check(Paint.carry(skin.swatch[1], skin.swatch, skin.swatch) == skin.swatch[1], "%s keeps its own colors when none are chosen" % skin.name)
			var seen := {}
			for c: Color in ShipModel.hull_of(stats, Skins.look(skin, ["d9202e", "5fae3c", "2f62e0"])).surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
				seen["r" if c.r > c.g * 1.6 and c.r > c.b * 1.6 else "g" if c.g > c.r * 1.3 and c.g > c.b * 1.3 else "b" if c.b > c.r * 1.6 and c.b > c.g * 1.3 else "?"] = true
			check(seen.has("r") and seen.has("g") and seen.has("b"), "%s %s shows all three colors" % [ship, skin.name])
		check(ids.size() == 10, "%s has nine decals with names of their own" % ship)
		var plain := Skins.find(ship, "arctic")
		check(colors(ShipModel.hull_of(stats, plain)) != colors(ShipModel.hull_of(stats, Skins.look(plain, Paint.NONE, 5))), "a number changes the paint")
	check(Skins.look(Skins.RIVAL) == Skins.RIVAL and Skins.look(Skins.RIVAL, Paint.NONE, 100) == Skins.RIVAL, "0 and 100 are no numbers")
	print("%d failed" % failures)
	quit(1 if failures else 0)
