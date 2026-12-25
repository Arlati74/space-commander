extends SceneTree
## The turning station: godot --headless --path . -s tests/test_clockwork.gd

const DT := 1.0 / 60.0
var failures := 0
var rng := RandomNumberGenerator.new()


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += int(not ok)


func _initialize() -> void:
	rng.seed = 12
	var a := Arena.new("clockwork")
	print("      %d pieces stand still, %d turn, %d are only drawn" % [a.pieces.size(), a.movers.reduce(func(n: int, m: MapMover) -> int: return n + m.solids.pieces.size(), 0),
		a.decor.size() + a.movers.reduce(func(n: int, m: MapMover) -> int: return n + m.decor.size(), 0)])
	_fair(a)
	_apart(a)
	_course(a)
	_wander(a)
	print("%d failed" % failures)
	quit(1 if failures else 0)


## Both sides see the same station at every moment. Rocks are left out.
func _fair(a: Arena) -> void:
	var rocks := a.rocks.duplicate()
	a.rocks.clear()
	var worst := 0.0
	var hits := 0
	for n in 1500:
		a.time = rng.randf_range(-3.0, 300.0)
		var from := way() * rng.randf_range(220, 2000)
		var to := way() * rng.randf_range(0, 1300)
		var one := a.ray(from, (to - from).normalized(), 2500.0)
		var other := a.ray(-from, (from - to).normalized(), 2500.0)
		hits += int(one < 2500.0)
		worst = maxf(worst, absf(one - other))
	check(hits > 300 and worst < 0.5, "both sides have the same cover: %.3f m apart in %d looks" % [worst, hits])
	for rock: Arena.Rock in rocks:
		a.rocks.append(rock)


## No part turns into another. The teeth come close, and never touch.
func _apart(a: Arena) -> void:
	var least := INF
	var which := ""
	for n in 24:
		a.time = n * 1.37
		for i in a.movers.size():
			var m := a.movers[i]
			var pose := m.pose(a.time)
			for piece in m.solids.pieces:
				if n % 6 and i != 3: # the gears need the closest look
					continue
				var places: Array[Vector3] = [piece.middle]
				for face in piece.faces:
					places.append_array(face)
				for p in places:
					var at := pose * p
					for other in a.pieces:
						if i >= 8 and Vector2(other.middle.x, other.middle.z).length() < 1.0:
							continue # the hands sit on their axle
						var before := least
						least = _less(least, other, at)
						if least < before:
							which = "%d and what stands still" % i
					for k in a.movers.size():
						if k != i:
							var there := a.movers[k].pose(a.time).affine_inverse() * at
							if there.distance_to(a.movers[k].hub) > a.movers[k].reach + 5.0:
								continue
							var cell := a.movers[k].solids.near_to(there)
							if cell:
								for other in cell.pieces:
									var before := least
									least = _less(least, other, there)
									if least < before:
										which = "%d and %d" % [i, k]
	check(least > 0.5, "nothing turns into anything else: %.1f m at the closest, between %s" % [least, which])


func _less(least: float, other: Piece, at: Vector3) -> float:
	return minf(least, other.gap(at).w) if at.distance_to(other.middle) < other.reach + 5.0 else least


## The race course is open often enough, whenever a pilot gets there.
func _course(a: Arena) -> void:
	for g in a.gates.size():
		var from := a.gates[g].origin
		var to := a.gates[(g + 1) % a.gates.size()].origin
		var free := 0
		for n in 80:
			a.time = n * 2.9
			free += int(a.ray(from, (to - from).normalized(), from.distance_to(to), 9.0) >= from.distance_to(to))
		if free < 80:
			print("      after gate %d the way is free %d%% of the time" % [g, free * 100 / 80])
		check(free > 28, "gate %d to the next is open often enough" % g)


## Ships that drift about are knocked around, but never squeezed into something or thrown out hard.
func _wander(a: Arena) -> void:
	var deepest := 0.0
	var fastest := 0.0
	var bumps := 0
	var hard := 0
	var stuck := 0
	for n in 70:
		a.time = rng.randf() * 100.0
		var s := FlightModel.new(ShipStats.by_id(ShipStats.IDS[n % 3]))
		s.position = way() * rng.randf_range(230, 480)
		if n % 3 == 0: # in the tunnel, and by the teeth
			s.position = Clockwork._round(rng.randf() * TAU, (Clockwork.NEAR + Clockwork.FAR) * 0.5)
		elif n % 3 == 1:
			s.position = Clockwork._round(PI / 4 + rng.randf_range(-0.1, 0.1), Clockwork.FAR + 34.0, rng.randf_range(-20, 20))
		if a.ray(s.position, Vector3.UP, 1.0, 12.0) < 1.0:
			continue
		var input := ShipInput.new()
		input.coupled = n % 2 == 0
		var inside := 0
		for t in 900:
			if t % 60 == 0:
				input.thrust = way() * rng.randf()
				input.turn = way() * 0.5
			a.time += DT
			s.step(input, DT)
			var hit := a.collide(s)
			bumps += int(hit > 3.0)
			hard += int(hit > 120.0)
			fastest = maxf(fastest, s.velocity.length())
			var deep := _depth(a, s)
			deepest = maxf(deepest, deep)
			inside = inside + 1 if deep > 1.0 else 0
			stuck = maxi(stuck, inside)
	check(bumps > 100, "they do get hit: %d times, %d of them hard" % [bumps, hard])
	check(stuck < 40, "nobody stays stuck: %d steps at most, %.1f m deep" % [stuck, deepest])
	check(fastest < 420.0, "nobody is flung away: %.0f m/s at most" % fastest)


## How far the middle of the ship is inside something.
func _depth(a: Arena, s: FlightModel) -> float:
	var most := 0.0
	for m in a.movers:
		var at := m.pose(a.time).affine_inverse() * s.position
		var cell := m.solids.near_to(at)
		if cell:
			for piece in cell.pieces:
				if at.distance_to(piece.middle) < piece.reach:
					most = maxf(most, -piece.gap(at).w)
	return most


func way() -> Vector3:
	return Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
