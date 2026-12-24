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
					var mesh := ShipModel._painted_hull(stats, Skins.numbered(skin, number), open)
					worst = maxf(worst, absf(area(mesh) / bare[open] - 1.0))
					most = maxi(most, mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() / 3)
			check(worst < 0.001 and most < 40000, "%s %s covers the hull: off by %.4f%%, %d triangles" % [ship, skin.id, worst * 100.0, most])
		check(ids.size() == 9, "%s has eight skins with names of their own" % ship)
		var plain := Skins.find(ship, "arctic")
		check(colors(ShipModel.hull_of(stats, plain)) != colors(ShipModel.hull_of(stats, Skins.numbered(plain, 5))), "a number changes the paint")
	check(Skins.numbered(Skins.RIVAL, 0) == Skins.RIVAL and Skins.numbered(Skins.RIVAL, 100) == Skins.RIVAL, "0 and 100 are no numbers")
	print("%d failed" % failures)
	quit(1 if failures else 0)
