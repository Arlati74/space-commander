extends SceneTree
## Run: godot --headless --path . -s tests/test_flight.gd

const DT := 1.0 / 60.0
var failures := 0
var checks := 0


func _initialize() -> void:
	_coupled(); _decoupled(); _brake(); _turning(); _boost(); _limiter(); _gravity()
	_collisions(); _boundary(); _gates(); _maps(); _pieces(); _repeatable()
	print("%d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", what)


func ship() -> FlightModel:
	return FlightModel.new(ShipStats.new())


func run(s: FlightModel, i: ShipInput, seconds: float) -> void:
	for t in roundi(seconds / DT):
		s.step(i, DT)


func _coupled() -> void:
	var s := ship()
	var i := ShipInput.new()
	i.thrust.z = 1
	run(s, i, 1.0)
	check(absf(s.velocity.z + 62.0) < 0.5, "forward acceleration is 62 m/s^2: %s" % s.velocity)
	run(s, i, 4.0)
	check(absf(s.velocity.length() - 160.0) < 0.1, "coupled holds cruise speed")
	i.turn.y = 1
	run(s, i, 1.5)
	var slip := rad_to_deg(s.velocity.angle_to(s.forward()))
	check(slip > 8.0, "a hard turn slides: %.1f deg" % slip)
	i.turn.y = 0
	run(s, i, 8.0)
	check(s.velocity.angle_to(s.forward()) < 0.01, "the slide is corrected after the turn")
	i.thrust = Vector3.ZERO
	run(s, i, 6.0)
	check(s.velocity.length() < 0.01, "coupled stops when released")
	for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		s = ship()
		i = ShipInput.new()
		i.thrust = d
		run(s, i, 1.0)
		check(s.velocity.normalized().dot(Vector3(d.x, d.y, -d.z)) > 0.999, "thrust direction %s" % d)


func _decoupled() -> void:
	var s := ship()
	var i := ShipInput.new()
	i.coupled = false
	i.thrust.z = 1
	run(s, i, 2.0)
	var v := s.velocity
	i.thrust = Vector3.ZERO
	i.turn = Vector3(1, 0.5, 1)
	run(s, i, 5.0)
	check(s.velocity.is_equal_approx(v), "decoupled keeps momentum while turning")
	i.turn = Vector3.ZERO
	i.thrust.z = 1
	run(s, i, 20.0)
	check(s.velocity.length() <= 160.01, "decoupled obeys the speed limit")
	check(s.velocity.angle_to(s.forward()) < 0.35, "thrust at the limit redirects momentum")


func _brake() -> void:
	for coupled: bool in [true, false]:
		var s := ship()
		s.velocity = Vector3(60, -30, -120)
		var i := ShipInput.new()
		i.coupled = coupled
		i.brake = true
		run(s, i, 5.0)
		check(s.velocity.length() < 0.01, "brake stops the ship, coupled=%s" % coupled)


## Low flying has gravity. Coupled, or braking, the flight computer makes up for all of it.
func _gravity() -> void:
	for id in ShipStats.IDS:
		var tuned := Surface.tuned(id)
		check(tuned.gravity > 0.0 and ShipStats.by_id(id).gravity == 0.0, "%s: gravity in low flying only" % id)
		var weightless := Surface.tuned(id)
		weightless.gravity = 0.0
		var a := FlightModel.new(tuned)
		var b := FlightModel.new(weightless)
		var i := ShipInput.new()
		for t in 600: # every kind of command, half of it upside down
			i.thrust = Vector3(sin(t * 0.03), sin(t * 0.05), cos(t * 0.01))
			i.turn = Vector3(sin(t * 0.02), cos(t * 0.013), 0.5)
			i.boost = t % 200 > 120
			i.brake = t % 300 > 250
			i.coupled = t % 300 <= 250
			a.step(i, DT)
			b.step(i, DT)
		check(a.position == b.position and a.velocity == b.velocity, "%s: coupled flies as if there were no gravity" % id)

		i = ShipInput.new()
		i.coupled = false
		a = FlightModel.new(tuned)
		a.velocity = Vector3(0, 0, -200)
		run(a, i, 2.0)
		check(absf(a.velocity.y + 2.0 * tuned.gravity) < 0.1 and is_equal_approx(a.velocity.z, -200.0), "%s: decoupled falls, and keeps its way: %s" % [id, a.velocity])
		check(absf(a.position.y + 2.0 * tuned.gravity) < 1.0, "%s: by %.0f m in 2 s" % [id, -a.position.y])
		i.brake = true
		run(a, i, 6.0)
		check(a.velocity.length() < 0.01, "%s: braking stops the fall" % id)
		i.brake = false
		i.thrust.y = tuned.gravity / tuned.accel_up
		a = FlightModel.new(tuned)
		run(a, i, 3.0)
		check(a.velocity.length() < 0.01, "%s: a little thrust up holds it by hand" % id)
		i.thrust = Vector3(0, 0, 1)
		run(a, i, 20.0)
		var level := a.velocity.length()
		check(level < sqrt(pow(tuned.cruise_speed, 2.0) - 2.0 * tuned.gravity * a.position.y) + 5.0, "%s: thrust adds no speed beyond what the fall gives: %.0f" % [id, level])


func _turning() -> void:
	var s := ship()
	var i := ShipInput.new()
	i.turn = Vector3(1, 0, 0)
	run(s, i, 0.5)
	check(s.forward().y > 0.1, "positive pitch lifts the nose")
	run(s, i, 1.0)
	check(absf(rad_to_deg(s.turn_velocity.x) - 72.0) < 0.1, "pitch reaches its top rate")
	s = ship()
	i.turn = Vector3(0, 1, 0)
	run(s, i, 0.5)
	check(s.forward().x > 0.1, "positive yaw goes right")
	s = ship()
	i.turn = Vector3(0, 0, 1)
	run(s, i, 0.3)
	check((s.rotation * Vector3.UP).x > 0.1, "positive roll goes right")
	i.turn = Vector3(1, -1, 1)
	run(s, i, 600.0)
	check(absf(s.rotation.length() - 1.0) < 0.0001, "rotation stays valid after 10 minutes")
	for id in ShipStats.IDS:
		for axis in 3:
			var rates := []
			for boost: bool in [false, true]:
				s = FlightModel.new(ShipStats.by_id(id))
				i = ShipInput.new()
				i.turn[axis] = 1
				i.boost = boost
				run(s, i, 1.0)
				rates.append(absf(s.turn_velocity[axis]))
			check(absf(rates[1] / rates[0] - 1.25) < 0.001, "%s turns 25%% faster on boost, axis %d, without any thrust" % [id, axis])
	check(s.boost_level < 1.0, "which uses up boost")
	i.boost = false
	run(s, i, 1.0)
	check(absf(rad_to_deg(absf(s.turn_velocity.z)) - s.stats.turn_rate.z) < 0.1, "and it slows down again without")


func _boost() -> void:
	var s := ship()
	var i := ShipInput.new()
	i.thrust.z = 1
	i.boost = true
	run(s, i, 5.0)
	check(absf(s.velocity.length() - 320.0) < 0.5, "boost reaches 320 m/s")
	run(s, i, 2.2)
	check(not s.boosting and s.boost_locked, "boost runs out")
	run(s, i, 0.5)
	check(not s.boosting, "an empty tank stays locked for a moment")
	i.boost = false
	run(s, i, 12.0)
	check(s.boost_level == 1.0 and not s.boost_locked, "boost refills")
	check(absf(s.velocity.length() - 160.0) < 0.1, "coupled returns to cruise after boost")


func _limiter() -> void:
	var s := ship()
	var i := ShipInput.new()
	i.thrust.z = 1
	i.limiter = 0.5
	run(s, i, 5.0)
	check(absf(s.velocity.length() - 80.0) < 0.1, "the limiter caps speed")


func _collisions() -> void:
	var a := Arena.new()
	check(a.rocks.size() == 110, "all rocks placed: %d" % a.rocks.size())
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var bumps := 0
	var worst := 1000.0
	for n in 60:
		var s := ship()
		var dir := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var goal := a.rocks[n].position if n < 30 else a.blocks[n - 30].transform.origin
		s.position = goal + dir * 400.0
		a.collide(s)
		s.velocity = (goal - s.position).normalized() * 320.0
		var i := ShipInput.new()
		i.coupled = false
		for t in 150:
			s.step(i, DT)
			if a.collide(s) > 0.0:
				bumps += 1
			for r in a.rocks:
				if s.position.distance_to(r.position) < r.radius + 20.0:
					for b in s.stats.shape.fill:
						worst = minf(worst, (s.position + s.rotation * Vector3(b.x, b.y, b.z)).distance_to(r.position) - r.radius - b.w)
	check(bumps >= 60, "every ram attempt hits something: %d" % bumps)
	check(worst > -0.1, "nothing ends up inside a rock: %.2f" % worst)


func _boundary() -> void:
	var a := Arena.new()
	var s := ship()
	s.position = Vector3(Arena.RADIUS - 100, 0, 0)
	s.rotation = Quaternion(Vector3.UP, -PI / 2)
	var i := ShipInput.new()
	i.thrust.z = 1
	i.boost = true
	var far := 0.0
	for t in 1800:
		s.step(i, DT)
		a.contain(s, DT)
		far = maxf(far, s.position.length())
	check(far < Arena.RADIUS + 700.0, "full boost cannot escape: %.0f m" % far)


func _gates() -> void:
	for map in Maps.IDS:
		_course(Arena.new(map))


func _course(a: Arena) -> void:
	for g in a.gates.size():
		var t := a.gates[g]
		var n := t.basis.z
		check(a.passed_gate(g, t.origin + n * 3, t.origin - n * 3), "%s gate %d detects a pass" % [a.map, g])
		var miss := t.basis.x * 60
		check(not a.passed_gate(g, t.origin + miss + n * 3, t.origin + miss - n * 3), "%s gate %d ignores a miss" % [a.map, g])
		var s := ship()
		var from := t.origin
		var to := a.gates[(g + 1) % a.gates.size()].origin
		var blocked := false
		for k in 400:
			s.position = from.lerp(to, k / 399.0)
			s.velocity = Vector3.ZERO
			var p := s.position
			a.collide(s)
			blocked = blocked or not s.position.is_equal_approx(p)
		check(not blocked, "%s: straight line from gate %d to the next is open" % [a.map, g])


func _maps() -> void:
	for map in Maps.IDS:
		var a := Arena.new(map)
		print("%s: %d rocks, %d blocks" % [map, a.rocks.size(), a.blocks.size()])
		var again := Arena.new(map)
		check(a.rocks.size() == again.rocks.size() and (a.rocks.is_empty() or a.rocks[-1].position == again.rocks[-1].position), "%s is the same every time" % map)
		var starts: Array[Transform3D] = [a.spawn]
		for side in 2:
			for slot in 4:
				starts.append(a.team_spawn(side, slot))
		for at in starts:
			var s := ship()
			s.position = at.origin
			a.collide(s)
			check(s.position == at.origin, "%s: a start at %s is free" % [map, at.origin])
			check(a.ray(at.origin, -at.basis.z, 200.0, 10.0) >= 200.0, "%s: and has room ahead" % map)
			check(at.origin.length() < Arena.RADIUS - 200.0, "%s: starts lie inside" % map)
		for b in a.blocks: # nothing half sunk into a rock
			for r in a.rocks:
				var local := b.inverse * r.position
				if local.distance_to(local.clamp(-b.half, b.half)) < r.radius:
					check(false, "%s: rock at %s touches a structure" % [map, r.position])


## Large structures: a box made as a piece acts like a block, and nothing gets through a thin pane.
func _pieces() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var worst := 0.0
	for n in 300:
		var turned := Basis.from_euler(Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU)
		var half := Vector3(rng.randf_range(2, 30), rng.randf_range(2, 30), rng.randf_range(2, 30))
		var piece := Piece.box(Vector3(5, 6, 7), turned, half * 2.0)
		var p := Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 50.0
		var way := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var local := turned.inverse() * (p - Vector3(5, 6, 7))
		worst = maxf(worst, absf(piece.ray(p, way) - Arena.ray_box(local, turned.inverse() * way, -half, half)))
		if local.clamp(-half, half) != local:
			worst = maxf(worst, absf(piece.gap(p).w - local.distance_to(local.clamp(-half, half))))
	check(worst < 0.01, "a piece is where it looks to be: %.4f" % worst)
	for map: String in ["dome", "titan"]:
		var a := Arena.new(map)
		var through := 0
		var tried := 0
		for piece in a.pieces:
			var biggest := 0
			for i in piece.normals.size(): # head on into the widest face
				biggest = i if _area(piece.faces[i]) > _area(piece.faces[biggest]) else biggest
			var middle := Vector3.ZERO
			for p in piece.faces[biggest]:
				middle += p / piece.faces[biggest].size()
			var out := piece.normals[biggest]
			var s := ship()
			s.position = middle + out * 12.0
			s.velocity = -out * 320.0
			tried += 1
			for t in 12:
				s.position += s.velocity * DT
				a.collide(s)
			var end := piece.gap(s.position) # sliding round a narrow beam is fine, so look straight behind
			var open := a.ray(middle + out * 12.0, -out, 11.0) >= 11.0
			through += int(open and Vector3(end.x, end.y, end.z).dot(out) < -0.9)
		check(through == 0, "%s: full boost does not pass through: %d of %d" % [map, through, tried])


func _area(face: PackedVector3Array) -> float:
	var n := Vector3.ZERO
	for i in face.size():
		n += (face[i] - face[0]).cross(face[(i + 1) % face.size()] - face[0])
	return n.length()


func _repeatable() -> void:
	var ends: Array[Vector3] = []
	for n in 2:
		var a := Arena.new()
		var s := ship()
		s.position = a.spawn.origin
		var rng := RandomNumberGenerator.new()
		rng.seed = 9
		var i := ShipInput.new()
		for t in 3000:
			if t % 30 == 0:
				i.thrust = Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
				i.turn = Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
				i.boost = rng.randf() > 0.5
				i.coupled = rng.randf() > 0.5
			s.step(i, DT)
			a.contain(s, DT)
			a.collide(s)
		ends.append(s.position)
	check(ends[0] == ends[1], "same inputs give the same flight")
