extends SceneTree
## The megacity's traffic: does it keep out of everyone's way, and can it be passed, hit and shot?
## godot --headless --path . -s tests/test_megacity.gd

const DT := 1.0 / 60.0
var failures := 0


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


func _initialize() -> void:
	_lanes(); _doors(); _streams(); _things_in_lanes(); _always_the_same(); _solid(); _starts(); _waits(); _pays(); _getaway(); _cost()
	print("%d failed" % failures)
	quit(1 if failures else 0)


## Nothing that moves or stands in an avenue is ever in the way of the buses.
func _lanes() -> void:
	for kind: String in Planets.ALL.megacity.canyon:
		var worst := INF
		var tried := 0
		for n in 8:
			var land := Megacity.new(70 + n)
			land.shape = land.shape.duplicate(true)
			land.shape.busy = 1.0
			land.shape.canyon = {kind: 1.0}
			for chunk: Vector2i in [Vector2i(0, 1 + n * 5), Vector2i(0, 3 + n * 5)]:
				var made := land._feature(chunk)
				if made == null:
					continue
				tried += 1
				for lane in land.traffic.lay(chunk.x if land.has_trench(chunk) else chunk.y, not land.has_trench(chunk), true):
					for step in 49:
						var along := ((chunk.y if land.has_trench(chunk) else chunk.x) + step / 48.0) * Station.SIDE
						var p := land.traffic.spot(lane, along) - made.at
						for part in made.parts:
							if part.hard:
								for time in 5 if part.motion else 1:
									Solid.clock = 3.0 + time * 1.37
									worst = minf(worst, part.gap(p).w)
		check(tried > 6 and worst > Traffic.THICK[Traffic.LINER] + 1.5, "%s leaves the buses room: %.1f m, %d tried" % [kind, worst, tried])


## Turning doors and rockets stand on every strip of grass, and at any time at least two of the
## three ways past each are open at their own height: left, middle and right. So is the way over the doors.
func _doors() -> void:
	for kind: String in ["revolver", "rockets"]:
		var worst := INF
		var over := INF
		var used := {}
		for n in 24:
			var land := Megacity.new(300 + n)
			land.shape = land.shape.duplicate(true)
			land.shape.busy = 1.0
			land.shape.canyon = {kind: 1.0}
			var chunk := Vector2i(0, 1 + n * 5)
			var made := land._feature(chunk)
			if made == null:
				continue
			var site := land._site((chunk.x + 0.5) * Station.SIDE, 0.0, (chunk.y + 0.5) * Station.SIDE)
			for f: float in ([-90.0, 110.0] if kind == "revolver" else [-130.0, -10.0, 110.0]):
				for time in 9:
					Solid.clock = time * 1.7
					var room: Array[float] = []
					for aside: float in [-88.0, 0.0, 88.0]:
						var least := INF
						for step in 13:
							var p := site.along * (f + (step - 6) * 9.0)
							p += Vector3(land.bend(site.at.z + p.z) - land.bend(site.at.z) - p.x, 66, 0) + site.across * aside
							for part in made.parts:
								if part.hard:
									least = minf(least, part.gap(p).w)
									if kind == "revolver":
										over = minf(over, part.gap(p + Vector3(0, 60, 0)).w)
						room.append(least)
					used[room.find(room.min())] = true
					room.sort()
					worst = minf(worst, room[1])
		check(worst > 14.0 and over > 15.0 and used.size() == 3, "%s: two ways past at least, %.1f m to spare, %.1f over, on %d strips" % [kind, worst, over, used.size()])


## Cars of different lanes never touch, nor do those of one lane.
func _streams() -> void:
	var land := Megacity.new(4)
	var closest := INF
	var most := 0
	for n in 60:
		var at := Vector3((n % 8) * 480.0 + 240.0, 0, n * 311.0)
		var there := land.traffic.around(at, 450.0, 5.0 + n * 3.3)
		most = maxi(most, there.size())
		for i in there.size():
			for j in i:
				var a := there[i]
				var b := there[j]
				if a.at.distance_to(b.at) > 180.0:
					continue
				var half_a: Vector3 = a.way * (Traffic.LONG[a.kind] * 0.5 - Traffic.THICK[a.kind])
				var half_b: Vector3 = b.way * (Traffic.LONG[b.kind] * 0.5 - Traffic.THICK[b.kind])
				var near := Geometry3D.get_closest_points_between_segments(a.at - half_a, a.at + half_a, b.at - half_b, b.at + half_b)
				closest = minf(closest, near[0].distance_to(near[1]) - Traffic.THICK[a.kind] - Traffic.THICK[b.kind])
	check(closest > 2.0 and most > 40, "no two cars ever meet: %.1f m between the closest, up to %d in 450 m" % [closest, most])


## Houses, crowns, squares and rails keep out of the lanes of the streets too.
func _things_in_lanes() -> void:
	var land := Megacity.new(9)
	var inside := {}
	var walls := 0
	var tried := 0
	for n in 90:
		Solid.clock = n * 2.1
		var at := Vector3((n % 9) * 480.0 + 100.0, 100.0, n * 173.0)
		land._cars.clear()
		var things := land.near(at).filter(func(o: Surface.Obstacle) -> bool: return o.id == Vector3i.ZERO)
		for car in land.traffic.around(at, 400.0, Solid.clock):
			tried += 1
			walls += int(land.height(car.at.x, car.at.z) > car.at.y - 5.0)
			for o: Surface.Obstacle in things:
				if o.at.distance_to(car.at) > o.reach:
					continue
				for part in o.parts:
					if part.hard and part.gap(car.at - o.at).w < (9.0 if car.kind == Traffic.LINER else 4.0):
						inside[o.kind if o.kind else "crown"] = inside.get(o.kind if o.kind else "crown", 0) + 1
	check(tried > 2000 and walls == 0 and inside.is_empty(), "no car flies through anything: %d looked at, %d in walls, others %s" % [tried, walls, inside])


## Everyone in a race sees the same cars at the same time, whatever they looked at before.
func _always_the_same() -> void:
	var a := Megacity.new(21)
	var b := Megacity.new(21)
	b.recentre(Vector3(9000, 0, -7000))
	b.traffic.around(Vector3(500, 0, 500), 900.0, 3.0)
	var one := a.traffic.around(Vector3(900, 0, 1200), 600.0, 71.0).map(func(c: Traffic.Car) -> Array: return [c.id, c.at, c.kind])
	var two := b.traffic.around(Vector3(900, 0, 1200), 600.0, 71.0).map(func(c: Traffic.Car) -> Array: return [c.id, c.at, c.kind])
	check(one.size() > 20 and one == two, "the same seed and time give the same traffic: %d cars" % one.size())
	var later := a.traffic.around(Vector3(900, 0, 1200), 700.0, 71.5)
	var jumps := 0.0
	for c: Array in one:
		for d in later:
			if d.id == c[0]:
				jumps = maxf(jumps, absf(d.at.distance_to(c[1]) - d.speed * 0.5))
	check(jumps < 3.0, "cars go as fast as they say: off by %.2f m" % jumps)


## A car next to a place, in front of which a ship can be put.
func _car(land: Megacity, avenue := true) -> Traffic.Car:
	for car in land.traffic.around(Vector3(240, 0, 700), 1500.0, Solid.clock):
		if car.kind != Traffic.TRAIN and absf(car.at.x - land.bend(car.at.z) - 240.0) < 120.0 == avenue and absf(car.way.z) > 0.8:
			return car
	return null


func _solid() -> void:
	Solid.clock = 12.0
	var land := Megacity.new(5)
	var car := _car(land)
	var f := FlightModel.new(Surface.tuned("kestrel"))
	f.position = car.at - land.shift() - car.way * 60.0
	f.rotation = Basis.looking_at(car.way).get_rotation_quaternion()
	f.velocity = car.way * 400.0
	var hit := 0.0
	for t in 40:
		Solid.clock += DT
		f.step(ShipInput.new(), DT)
		hit = maxf(hit, land.collide(f))
	check(hit > 100.0, "running into a car hurts: %.0f m/s" % hit)
	var ahead := land.ray(car.at - land.shift() - car.way * 90.0 + car.way * car.speed * (Solid.clock - 12.0), car.way, 300.0)
	check(ahead < 95.0, "pilots see it coming: %.0f m" % ahead)


func _starts() -> void:
	var clear := 0
	var along := 0
	for n in 80:
		Solid.clock = n * 1.9
		var land := Megacity.new(100 + n)
		var place := land.spawn if n % 2 else land.start_near(Vector3(n * 311.0, 90, n * 517.0))
		var free := land.room_around(place.origin, 40.0) > 14.0
		# and for the first second
		free = free and land.ray(place.origin, -place.basis.z, 200.0) >= 199.0
		clear += int(free)
		along += int(place.basis.z.z < 0.0)
	check(clear == 80, "every start is in the open, clear of traffic: %d of 80" % clear)
	check(along == 80, "and looks the way the buses go: %d of 80" % along)


## Nobody is run over while waiting to start, nor just after.
func _waits() -> void:
	var hit := 0
	var buses := 0
	for n in 60:
		Solid.clock = 0.0
		var land := Megacity.new(300 + n)
		for t in 60:
			Solid.clock = t * 0.1
			var there := land.traffic.around(land.spawn.origin + land.shift(), 1500.0, Solid.clock).filter(func(c: Traffic.Car) -> bool: return c.kind == Traffic.LINER)
			buses += there.size()
			for c: Traffic.Car in there:
				hit += int(c.at.distance_to(land.spawn.origin + land.shift()) < 100.0)
	check(hit == 0 and buses > 100, "no bus runs over who waits at a start: %d" % hit)


func _fly(land: Megacity, from: Vector3, way: Vector3, meters: float, speed := 300.0, moving := true) -> Dictionary:
	var run := LowRun.new()
	var kinds := {}
	var last := from - land.shift()
	for n in int(meters / speed / DT):
		if moving:
			Solid.clock += DT
		var p := last + way * speed * DT
		for trick in run.step(last, p, land, ShipShape.ball(5.0), DT, 315.0, 630.0):
			kinds[trick.kind] = kinds.get(trick.kind, 0) + 1
		last = p
	return kinds


func _pays() -> void:
	# Overtake one car closely
	Solid.clock = 12.0
	var land := Megacity.new(5)
	land.shape = land.shape.duplicate(true)
	land.shape.canyon = {"skyways": 1.0}
	land.shape.busy = 0.0
	land._near.clear() # from before the change
	var car := _car(land)
	var up: Vector3 = Vector3.UP * (Traffic.THICK[car.kind] + 5.0 + 5.0)
	var kinds := _fly(land, car.at - car.way * 90.0 + up, car.way, 330.0)
	check(kinds.get("traffic", 0) == 1, "a close pass of a car pays once: %s" % kinds)
	# Along an alley
	var paid := 0
	var tried := 0
	for n in 400:
		var p := land.parcel_at(20 + 80 * (n % 20), 62 + 100 * (n / 20))
		if p == null or p.buildings.size() < 2:
			continue
		var ups := p.buildings.filter(func(b: Megacity.Building) -> bool: return b.z == p.z)
		if ups.size() < 2 or p.d < 21:
			continue
		var x: float = (ups[0].x + ups[0].w + ups[1].x) * 0.5 * Surface.CELL
		var z := (p.z - 1.0) * Surface.CELL
		tried += 1
		var run := LowRun.new()
		var last := Vector3(x + land.bend(z), 32, z) - land.shift()
		while z < (p.z + p.d + 6.0) * Surface.CELL:
			z += 5.0
			var at := Vector3(x + land.bend(z), 32, z) - land.shift()
			for trick in run.step(last, at, land, ShipShape.ball(5.0), DT, 315.0, 630.0):
				paid += int(trick.kind == "alley")
			last = at
	check(tried > 5 and paid >= tried * 0.7, "alleys pay when flown to the end: %d of %d" % [paid, tried])
	# But the avenues do not
	var wide := 0
	for n in 400:
		var z := n * 37.0
		wide += int(land.in_alley(Vector3(240.0 + land.bend(z), 70, z) - land.shift()))
	check(wide == 0, "an avenue is no alley")


func _getaway() -> void:
	var land := Megacity.new(8)
	Solid.clock = 40.0
	var car := land.chases_near(Vector3(240, 0, 0), Solid.clock)[0]
	land.recentre(car.turret)
	var pilot := Fighter.new("kestrel", ["pulse"] as Array[String], 0, "A")
	var duel := Duel.new(land, [pilot] as Array[Fighter], 1, true)
	var way := (land.chase_at(car.id.x, car.id.y, 40.1) - car.turret).normalized()
	duel.fighters[0].flight.position = car.turret - land.shift() - way * 400.0
	var shot := Duel.Shot.new()
	shot.owner = 0
	shot.gun = "pulse"
	shot.velocity = way * 1500.0
	shot.position = duel.fighters[0].flight.position
	shot.life = 1.0
	duel.shots.append(shot)
	var turrets := Turrets.new()
	var broken := 0
	for n in 40:
		Solid.clock += DT
		shot.position += shot.velocity * DT
		for e in turrets.step(duel, 0, land, DT):
			broken += int(e.type == "broken" and e.port)
	check(broken == 1, "a getaway car can be shot, once: %d" % broken)
	var low := INF
	var walls := 0
	for n in 600:
		var p := land.chase_at(0, n % 7, n * 1.7)
		low = minf(low, p.y)
		walls += int(land.height(p.x, p.z) > p.y - 25.0)
	check(low > 245.0 and walls == 0, "getaway cars stay above the avenue: %.0f m, %d in walls" % [low, walls])


func _cost() -> void:
	var land := Megacity.new(6)
	var place := land.spawn.origin
	land.near(place)
	var began := Time.get_ticks_usec()
	for n in 300:
		Solid.clock += DT
		land.near(place)
	print("      near: %.0f us a step" % ((Time.get_ticks_usec() - began) / 300.0))
