extends SceneTree
## Do the solid forms of the ships match what is drawn?
## godot --headless --path . -s tests/test_hitboxes.gd [-- PICTURE_FOLDER]
## The pictures show each ship from three sides, as drawn and as shots find it.

const DT := 1.0 / 60.0
const OTHERS: Array[String] = ["keyling"] ## not for players
var failures := 0


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += int(not ok)


func _initialize() -> void:
	for id in ShipStats.IDS:
		_shots(id)
		_fill(id)
		_wings_and_belly(id)
		_low(id)
	for id in OTHERS:
		_shots(id)
		_fill(id)
	_ships_meet()
	_cost()
	print("%d failed" % failures)
	quit(1 if failures else 0)


func _gun(id: String) -> String:
	return "shard" if id == "keyling" else "pulse"


func _triangles(id: String) -> PackedVector3Array:
	var stats := ShipStats.by_id(id)
	var all: PackedVector3Array = ShipModel.hull_of(stats, Skins.BY_CREATURE[id] if id in OTHERS else Skins.BY_SHIP[id][0]).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var gun: PackedVector3Array = ShipModel.gun_mesh(_gun(id)).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for slot in stats.gun_slots:
		for p in gun:
			all.append(p + slot)
	return all


## Rays from the front, the side and above, against the drawn triangles.
func _shots(id: String) -> void:
	const STEP := 0.25
	const N := 104
	var stats := ShipStats.by_id(id)
	var shape := stats.shape
	var guns: Array[String] = []
	for slot in stats.gun_slots:
		guns.append(_gun(id))
	var tris := _triangles(id)
	var image := Image.create(N * 3, N, false, Image.FORMAT_RGB8)
	for view in 3:
		var way: Vector3 = [Vector3.BACK, Vector3.LEFT, Vector3.DOWN][view]
		var across: Vector3 = [Vector3.RIGHT, Vector3.BACK, Vector3.RIGHT][view]
		var up: Vector3 = [Vector3.UP, Vector3.UP, Vector3.FORWARD][view]
		var drawn := {}
		for i in range(0, tris.size(), 3): # which rays pass through the drawing
			var flat := PackedVector2Array()
			var box := Rect2(Vector2(tris[i].dot(across), tris[i].dot(up)), Vector2.ZERO)
			for k in 3:
				flat.append(Vector2(tris[i + k].dot(across), tris[i + k].dot(up)))
				box = box.expand(flat[k])
			for x in range(ceili(box.position.x / STEP), floori(box.end.x / STEP) + 1):
				for y in range(ceili(box.position.y / STEP), floori(box.end.y / STEP) + 1):
					if not drawn.has(Vector2i(x, y)) and Geometry2D.point_is_inside_triangle(Vector2(x, y) * STEP, flat[0], flat[1], flat[2]):
						drawn[Vector2i(x, y)] = true
		var missed := 0
		var extra := 0
		for x in range(-N / 2, N / 2):
			for y in range(-N / 2, N / 2):
				var from := across * x * STEP + up * y * STEP - way * 40.0
				var hit := shape.strike(from, way, 80.0, 0.0, guns, stats.gun_slots) >= 0.0
				var there := drawn.has(Vector2i(x, y))
				missed += int(there and not hit)
				extra += int(hit and not there)
				image.set_pixel(view * N + x + N / 2, N / 2 - 1 - y, Color.WHITE if hit and there else Color.RED if hit else Color.YELLOW if there else Color(0.05, 0.07, 0.12))
		var side: String = ["the front", "the side", "above"][view]
		check(missed + extra <= drawn.size() * 0.04, "%s from %s: of %d rays through it %d miss, and %d hit nothing drawn" % [id, side, drawn.size(), missed, extra])
	var args := OS.get_cmdline_user_args()
	if args:
		image.resize(N * 12, N * 4, Image.INTERPOLATE_NEAREST)
		image.save_png(args[0].path_join("hitbox-%s.png" % id))
	print("      %s: %d parts, %d balls, %d corners, reach %.1f" % [id, shape.parts.size(), shape.fill.size(), shape.corners.size(), shape.reach])


## The balls lie inside the hull, and no part of the hull is far from one.
func _fill(id: String) -> void:
	var shape := ShipStats.by_id(id).shape
	var out := 0.0
	for b: Vector4 in shape.fill.slice(0, shape.fill.size() - 2 * ShipStats.by_id(id).gun_slots.size()): # guns are not hull
		for way: Vector3 in MeshKit.ico(1):
			var p: Vector3 = Vector3(b.x, b.y, b.z) + way * b.w
			var least := INF
			for part in shape.parts:
				least = minf(least, part.gap(p).w)
			if least > 0.2:
				print("      sticks out: ", b, " by ", least, " towards ", way)
			out = maxf(out, least)
	var tris := _triangles(id)
	var bare := 0.0
	var where := Vector3.ZERO
	for i in range(0, tris.size(), 3):
		for w: Vector3 in [Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(0.5, 0.5, 0), Vector3(0, 0.5, 0.5), Vector3(0.5, 0, 0.5), Vector3.ONE / 3.0]:
			var p := tris[i] * w.x + tris[i + 1] * w.y + tris[i + 2] * w.z
			var least := INF
			for b in shape.fill:
				least = minf(least, p.distance_to(Vector3(b.x, b.y, b.z)) - b.w)
			if least > bare:
				bare = least
				where = p
	check(out < 0.3 and bare < 1.3, "%s: balls stick out at most %.2f m and leave at most %.2f m bare, at %s" % [id, out, bare, where])


## Flying just past a wall is free, touching it is not, from every side.
func _wings_and_belly(id: String) -> void:
	for way: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK]:
		var arena := Arena.new()
		arena.rocks.clear()
		arena.blocks.clear()
		arena.add_block(way * 30.0, Basis.IDENTITY, Vector3.ONE * 40.0, 0) # its near side is 10 m out
		var ship := FlightModel.new(ShipStats.by_id(id))
		ship.rotation = Quaternion(Vector3(1, 2, 3).normalized(), 0.7)
		var size := ship.extent(way)
		ship.position = way * (10.0 - size - 0.3)
		arena.collide(ship)
		var free := ship.position.is_equal_approx(way * (10.0 - size - 0.3))
		ship.position = way * (10.0 - size + 0.5)
		ship.velocity = way * 100.0
		var impact := arena.collide(ship)
		check(free and impact > 90.0 and absf(ship.position.dot(way) - 10.0 + size) < 0.5, "%s: %.1f m from the middle towards %s, and hits there" % [id, size, way])


## Low over flat ground: the belly decides, and sliding along keeps its speed.
func _low(id: String) -> void:
	var arena := Arena.new()
	arena.rocks.clear()
	arena.blocks.clear()
	arena.add_block(Vector3(0, -50, 0), Basis.IDENTITY, Vector3(4000, 100, 4000), 0)
	var ship := FlightModel.new(ShipStats.by_id(id))
	var belly := ship.extent(Vector3.DOWN)
	ship.position = Vector3(0, belly + 0.3, 900)
	ship.velocity = Vector3(0, 0, -300)
	var touched := 0.0
	for t in 120:
		ship.position += ship.velocity * DT
		touched += arena.collide(ship)
	check(touched == 0.0, "%s flies %.1f m above the ground without touching it" % [id, belly + 0.3])
	for t in 60:
		ship.velocity.y = -5.0
		ship.position += ship.velocity * DT
		arena.collide(ship)
	check(ship.position.z < 270.0 and absf(ship.position.y - belly) < 0.4, "and slides along when pressed down: at %.2f m" % ship.position.y)


func _ships_meet() -> void:
	var guns: Array[String] = ["pulse"]
	for case: Array in [[Vector3(0, 0, 0), true], [Vector3(8, 0, 0), true], [Vector3(0, 5, 0), false], [Vector3(15.5, 0, 0), false]]:
		for speed: float in [40.0, 320.0]:
			var duel := Duel.new(Arena.new(), [Fighter.new("skua", guns), Fighter.new("skua", guns, 1)] as Array[Fighter])
			duel.phase = Duel.Phase.FIGHT
			duel.arena.rocks.clear()
			duel.arena.blocks.clear()
			var hold := ShipInput.new()
			hold.coupled = false
			for i in 2:
				var f := duel.fighters[i].flight
				duel.fighters[i].input = hold
				f.rotation = Quaternion(Vector3.UP, PI * i)
				f.position = Vector3(0, 900, 60) if i == 0 else Vector3(0, 900, -60) + case[0]
				f.velocity = Vector3(0, 0, -speed if i == 0 else speed)
			var met := false
			for t in int(140.0 / speed * 60.0):
				duel.step(DT)
				for e in duel.events:
					met = met or e.type == "impact"
			check(met == case[1], "two skuas head on at %d m/s, %s apart: %s" % [speed, case[0], "they meet" if met else "they pass"])


func _cost() -> void:
	for id in ShipStats.IDS:
		var guns: Array[String] = ["pulse"]
		var foe := Fighter.new(id, guns)
		var shot := Duel.Shot.new()
		var start := Time.get_ticks_usec()
		for n in 2000:
			shot.position = Vector3(n % 20 - 10, n % 7 - 3, 11)
			shot.velocity = Vector3(0, 0, -650)
			Duel.strikes(shot, foe, DT, DT, 0.4)
		var strike := (Time.get_ticks_usec() - start) / 2000.0
		var part := Solid.bar(Vector3(12, -50, 0), Vector3(12, 50, 0), 2, 2)
		var arena := Arena.new()
		start = Time.get_ticks_usec()
		for n in 500:
			foe.flight.position = Vector3(-0.5, 0, 0)
			foe.flight.velocity = Vector3(0, 0, -600)
			arena._press(foe.flight, Vector3(-0.5, 0, 10), part.gap)
		print("      %s: %.0f us for a shot close by, %.0f us beside a pillar" % [id, strike, (Time.get_ticks_usec() - start) / 500.0])
