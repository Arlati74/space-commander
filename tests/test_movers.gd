extends SceneTree
## Moving parts of a map: godot --headless --path . -s tests/test_movers.gd

const DT := 1.0 / 60.0
var failures := 0


## Comes closer, shrinks to nothing, and starts over far away.
class Falling extends MapMover:
	func pose(time: float) -> Transform3D:
		var t := fposmod(time, 10.0)
		return Transform3D(Basis.from_scale(Vector3.ONE * clampf(10.0 - t, 0.0, 1.0) * minf(t, 1.0)), Vector3(1000.0 - t * 100.0, 0, 0))

	func leg(time: float) -> int:
		return floori(time / 10.0)


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += int(not ok)


func _initialize() -> void:
	_pushed()
	_carried()
	_shots()
	_rays()
	_jumps()
	_time()
	_replay()
	_cost()
	print("%d failed" % failures)
	quit(1 if failures else 0)


func ship(at: Vector3) -> FlightModel:
	var s := FlightModel.new(ShipStats.by_id("kestrel"))
	s.position = at
	return s


func empty() -> Arena:
	var a := Arena.new()
	a.rocks.clear()
	a.blocks.clear()
	return a


## An arm 300 m long that sweeps round the middle.
func arm(rate: float) -> MapMover.Spin:
	var m := MapMover.Spin.new()
	m.rate = rate
	m.top_speed = 0.0
	m.solids.pieces.append(Piece.box(Vector3.ZERO, Basis.IDENTITY, Vector3(600, 60, 6)))
	m.measure()
	return m


## A ship that hangs still is hit, takes on the speed of the arm and never ends up inside it.
func _pushed() -> void:
	for rate: float in [0.2, 0.5, -0.5]:
		var a := empty()
		var m := arm(rate)
		a.movers.append(m)
		var s := ship(Vector3(0, 0, -200))
		var hardest := 0.0
		var deepest := INF
		for n in 1200:
			a.time += DT
			s.position += s.velocity * DT
			hardest = maxf(hardest, a.collide(s))
			for b in s.stats.shape.fill:
				var p := m.pose(a.time).affine_inverse() * (s.position + s.rotation * Vector3(b.x, b.y, b.z))
				if absf(p.x) < 280.0 and absf(p.y) < 25.0:
					deepest = minf(deepest, m.solids.pieces[0].gap(p).w - b.w)
		check(absf(hardest - absf(rate) * 200.0) < absf(rate) * 25.0, "at %.1f rad/s the arm hits at its own speed: %.0f m/s" % [rate, hardest])
		check(deepest > -0.1, "and the ship stays out of it: %.2f" % deepest)
		check(s.velocity.length() > absf(rate) * 150.0, "it is thrown off at %.0f m/s" % s.velocity.length())


## Flying along with a ring does no harm, and nothing gets through a moving wall.
func _carried() -> void:
	var a := empty()
	var m := arm(0.3)
	a.movers.append(m)
	var through := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for n in 200:
		a.time = rng.randf() * 20.0
		var at := m.pose(a.time)
		var side := 1.0 if n % 2 == 0 else -1.0
		var s := ship(at * Vector3(rng.randf_range(-250, 250), rng.randf_range(-12, 12), 40.0 * side))
		s.velocity = at.basis * Vector3(0, 0, -320.0 * side)
		for k in 20:
			a.time += DT
			s.position += s.velocity * DT
			a.collide(s)
		through += int((m.pose(a.time).affine_inverse() * s.position).z * side < 0.0)
	check(through == 0, "full boost does not pass through a moving wall: %d of 200" % through)
	var s := ship(Vector3(0, 0, 0))
	var place := Vector3(150, 0, 12)
	var worst := 0.0
	for n in 200:
		a.time += DT
		s.position = m.pose(a.time) * place
		s.velocity = (s.position - m.pose(a.time - DT) * place) / DT
		worst = maxf(worst, a.collide(s))
	check(worst < 1.0, "flying along with it does no harm: %.2f m/s" % worst)


## Shots end where the arm is when they get there, not where it was when they were fired.
func _shots() -> void:
	var a := empty()
	var m := arm(0.5)
	a.movers.append(m)
	var guns: Array[String] = ["cannon"]
	var d := Duel.new(a, [Fighter.new("kestrel", guns), Fighter.new("kestrel", guns, 1)] as Array[Fighter])
	d.phase = Duel.Phase.FIGHT
	d.fighters[0].flight.position = Vector3(0, 900, 0)
	d.fighters[1].flight.position = Vector3(0, -900, 0)
	var wrong := 0
	var ended := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	for n in 150:
		d.shots.clear()
		a.time = rng.randf() * 10.0
		var from := Vector3(rng.randf_range(-280, 280), rng.randf_range(-20, 20), 300)
		d.add_shots(0, 0, n, from, Vector3.FORWARD, Vector3.ZERO)
		var hit := false
		for k in 90:
			d.step(DT)
			for e in d.events:
				if e.type == "spark":
					hit = true
					# Within the step the arm went on a little
					wrong += int(absf((m.pose(a.time).affine_inverse() * e.at).z) > 3.0 + 300.0 * 0.5 * DT + 0.5)
		ended += int(hit)
	check(ended > 75, "shots end on the moving arm: %d of 150" % ended)
	check(wrong == 0, "at the place where it is then: %d wrong" % wrong)


func _rays() -> void:
	var a := empty()
	var m := arm(0.3)
	a.movers.append(m)
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	var worst := 0.0
	for n in 400:
		a.time = rng.randf() * 30.0
		var from := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized() * 700.0
		var way := (Vector3(rng.randfn(), rng.randfn() * 0.1, rng.randfn()) * 120.0 - from).normalized()
		var turned := m.pose(a.time)
		var true_one := Piece.box(Vector3.ZERO, turned.basis, Vector3(600, 60, 6)).ray(from, way)
		var seen := a.ray(from, way, 2000.0)
		worst = maxf(worst, absf(seen - (true_one if true_one >= 0.0 else 2000.0)))
	check(worst < 0.1, "sight ends at the arm where it is now: %.3f" % worst)


## Something that shrinks away and starts over elsewhere.
func _jumps() -> void:
	var a := empty()
	var m := Falling.new()
	m.add_rock(Vector3.ZERO, 20.0, 0)
	m.measure()
	m.top_speed = 100.0
	a.movers.append(m)
	var calm := true
	var s := ship(Vector3.ZERO)
	for n in 1500:
		a.time += DT
		s.position = Vector3(1000, 60, 0) if n % 2 else Vector3(0, 60, 0)
		s.velocity = Vector3.ZERO
		calm = calm and a.collide(s) == 0.0
	check(calm, "a jump sweeps nobody away")
	a.time = 11.5
	s.position = m.pose(a.time).origin + Vector3(0, 20, 0)
	s.velocity = Vector3.ZERO
	a.collide(s)
	print("      pushed to %.2f" % s.position.y)
	check(s.position.y > 20.8, "after the jump it is solid in its new place")
	a.time = 10.0
	check(a.ray(Vector3(0, 0, 500), Vector3.FORWARD, 1000.0) == 1000.0, "while its size is 0 nothing meets it")


func _time() -> void:
	var guns: Array[String] = ["pulse"]
	var d := Duel.new(empty(), [Fighter.new("kestrel", guns), Fighter.new("kestrel", guns, 1)] as Array[Fighter])
	check(is_equal_approx(d.arena.time, -3.0), "a round begins at -3")
	d.phase_left = 8.0 # waiting for the opening scene
	d.step(DT)
	check(is_equal_approx(d.arena.time, -3.0), "and waits there")
	d.phase_left = 3.0
	var last := -3.0
	var steady := true
	for n in 400:
		d.step(DT)
		steady = steady and d.arena.time - last < DT * 1.5 and d.arena.time >= last
		last = d.arena.time
	check(steady, "then runs without a jump")
	check(absf(last - (400 * DT - 3.0)) < 0.05, "and is 0 when the fight begins")


## A guest who hears from the host and flies the last steps again gets the same place.
func _replay() -> void:
	var guns: Array[String] = ["pulse"]
	var both: Array[Duel] = []
	for n in 2:
		var a := empty()
		a.movers.append(arm(0.5))
		var d := Duel.new(a, [Fighter.new("kestrel", guns), Fighter.new("kestrel", guns, 1)] as Array[Fighter])
		d.phase = Duel.Phase.FIGHT
		d.fighters[0].flight.position = Vector3(0, 0, -200)
		d.fighters[1].flight.position = Vector3(0, 800, 0)
		both.append(d)
	both[1].predicting = 0
	var heard: Array[int] = [0, 0]
	var worst := 0.0
	for n in 600:
		both[0].step(DT)
		both[1].predict(DT)
		if n % 20 == 19: # word from 6 steps ago would be the same as now, then 6 more on both
			var b := StreamPeerBuffer.new()
			Wire.put_state(b, both[0], heard)
			b.seek(0)
			Wire.get_state(b, both[1])
			for k in 6:
				both[0].step(DT)
				both[1].predict(DT, true)
			worst = maxf(worst, both[0].fighters[0].flight.position.distance_to(both[1].fighters[0].flight.position))
			worst = maxf(worst, absf(both[0].arena.time - both[1].arena.time))
	check(both[0].fighters[0].flight.velocity.length() > 10.0, "the arm hit the ship")
	check(worst < 0.05, "host and guest agree: %.4f m apart" % worst)


## Many small ones, eight ships and a hundred shots.
func _cost() -> void:
	var a := empty()
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	for n in 200:
		var m := MapMover.Spin.new()
		m.rate = 0.05
		m.add_rock(Vector3(rng.randf_range(300, 1800), rng.randf_range(-300, 300), 0), rng.randf_range(10, 60), 0)
		m.phase = rng.randf() * TAU
		m.measure()
		m.top_speed = m.hub.length() * 0.05
		a.movers.append(m)
	var ships: Array[FlightModel] = []
	for n in 8:
		ships.append(ship(Vector3(rng.randf_range(-900, 900), 0, rng.randf_range(-900, 900))))
	var began := Time.get_ticks_usec()
	for n in 300:
		a.time += DT
		for s in ships:
			a.collide(s)
	print("      200 movers, 8 ships: %.2f ms a step" % ((Time.get_ticks_usec() - began) / 300000.0))
