extends SceneTree
## The black holes of EVENT HORIZON: their pull, their edge and what falls into them.
## godot --headless --path . -s tests/test_horizon.gd
## With `-- duels SHARD` it lets AIs fight there for 45 seconds and prints how it went.

const DT := 1.0 / 60.0
var failures := 0


func _initialize() -> void:
	var words := OS.get_cmdline_user_args()
	if "duels" in words:
		_duels(int(words[1]))
	else:
		_pull(); _edge(); _debris(); _shots(); _copy()
		print("%d failed" % failures)
	quit(1 if failures else 0)


func check(ok: bool, what: String) -> void:
	failures += int(not ok)
	print("ok    " if ok else "FAIL  ", what)


func _fly(ship_id: String, from: Vector3, facing: Vector3, input: ShipInput, seconds: float, speed := 0.0) -> Array:
	var guns: Array[String] = ["pulse"]
	var duel := Duel.new(Arena.new("horizon"), [Fighter.new(ship_id, guns)] as Array[Fighter], 1, true)
	duel.arena.movers.clear() # only the pull is of interest
	var f := duel.fighters[0]
	f.flight.position = from
	f.flight.rotation = Basis.looking_at(facing).get_rotation_quaternion()
	f.flight.velocity = facing.normalized() * speed
	for t in roundi(seconds / DT):
		f.input = input
		duel.step(DT)
	return [f, duel]


func _pull() -> void:
	var a := Arena.new("horizon")
	check(a.pull(Vector3.ZERO).length() < 0.001, "the pulls cancel out in the middle")
	for at in a.duel_spawns:
		check(a.pull(at.origin).length() < 3.0, "a start feels little: %.1f" % a.pull(at.origin).length())
	var hole := a.wells[0].position
	var still := ShipInput.new()
	for id in ShipStats.IDS:
		var held: Fighter = _fly(id, hole + Vector3(0, 0, 330), Vector3.LEFT, still, 10.0)[0]
		check(held.flight.position.distance_to(hole + Vector3(0, 0, 330)) < 1.0, "%s: coupled holds its place 330 m away" % id)
		var lost: Fighter = _fly(id, hole + Vector3(0, 0, 170), Vector3.LEFT, still, 10.0)[0]
		check(not lost.is_alive(), "%s: but not 170 m away" % id)
		var loose := ShipInput.new()
		loose.coupled = false
		check(not _fly(id, hole + Vector3(0, 0, 330), Vector3.LEFT, loose, 9.0)[0].is_alive(), "%s: decoupled falls in" % id)
		var flee := ShipInput.new()
		flee.thrust.z = 1.0
		flee.boost = true
		check(_fly(id, hole + Vector3(0, 0, 170), Vector3.BACK, flee, 5.0)[0].is_alive(), "%s: boosting away gets out" % id)
	# Diving past without the flight computer swings round faster than it came
	var swing := ShipInput.new()
	swing.coupled = false
	var past: Array = _fly("skua", hole + Vector3(-260, 0, 500), Vector3(0, 0, -1), swing, 3.2, 160.0)
	check(past[0].is_alive() and past[0].flight.velocity.length() > 190.0, "a close pass gives speed: %.0f m/s" % past[0].flight.velocity.length())


func _edge() -> void:
	var guns: Array[String] = ["pulse"]
	var duel := Duel.new(Arena.new("horizon"), [Fighter.new("skua", guns), Fighter.new("skua", guns, 1)] as Array[Fighter], 1)
	while duel.phase == Duel.Phase.COUNTDOWN:
		duel.step(DT)
	duel.fighters[0].flight.position = duel.arena.wells[0].position + Vector3(0, 150, 0)
	var told := false
	for t in 200:
		duel.step(DT)
		for e in duel.events:
			told = told or e.type == "destroyed" and e.who == 0 and e.swallowed and e.by == -1
	check(told and duel.score[1] == 1, "falling in loses the round")


func _debris() -> void:
	var a := Arena.new("horizon")
	var again := Arena.new("horizon")
	var falls: Array[Horizon.Fall] = []
	falls.assign(a.movers.filter(func(m: MapMover) -> bool: return m is Horizon.Fall))
	check(falls.size() >= 90, "there is plenty: %d" % falls.size())
	var same := true
	var mirrored := 0.0
	var fastest := 0.0
	var inward := true
	var home := 0.0
	for t: float in [-3.0, 0.0, 33.3, 170.0, 900.0]:
		for i in falls.size():
			var here := falls[i].pose(t).origin
			same = same and falls[i].pose(t) == again.movers[i].pose(t)
			if i % 2 == 0:
				mirrored = maxf(mirrored, Horizon.half_turn(here).distance_to(falls[i + 1].pose(t).origin))
			var next := falls[i].pose(t + DT)
			if falls[i].leg(t) == falls[i].leg(t + DT):
				inward = inward and next.origin.distance_to(falls[i].hole) <= here.distance_to(falls[i].hole)
				if here.distance_to(falls[i].hole) > 100.0:
					fastest = maxf(fastest, here.distance_to(next.origin) / DT)
					home += (here.distance_to(falls[i].hole) - next.origin.distance_to(falls[i].hole)) / DT / falls.size() / 5.0
	check(same, "it is the same every time")
	check(mirrored < 0.01, "and for both sides")
	check(inward, "it only ever comes closer to its hole, by %.1f m/s on average" % home)
	check(fastest < falls[0].top_speed, "never faster than promised: %.0f m/s" % fastest)
	var worst := INF
	var crossed := 0
	for t in range(0, 240, 2): # the worked out way really is clear
		var at := falls.map(func(f: Horizon.Fall) -> Vector3: return f.pose(t).origin)
		for i in falls.size():
			if falls[i].pose(t).basis.x.length() < 0.5 or at[i].distance_to(falls[i].hole) < 200.0:
				continue
			for gate in a.gates:
				crossed += int(at[i].distance_to(gate.origin) < falls[i].reach + Arena.GATE_RADIUS * 0.8)
			for k in i:
				if at[k].distance_to(falls[k].hole) > 200.0:
					worst = minf(worst, at[i].distance_to(at[k]) - falls[i].reach - falls[k].reach)
	check(worst > -8.0, "debris keeps apart: %.0f m" % worst)
	check(crossed == 0, "and out of the gates")


func _shots() -> void:
	var guns: Array[String] = ["pulse", "pulse"]
	var duel := Duel.new(Arena.new("horizon"), [Fighter.new("skua", guns), Fighter.new("skua", guns, 1)] as Array[Fighter], 1)
	duel.arena.movers.clear()
	var hole := duel.arena.wells[0]
	duel.add_shots(0, 0, 1, hole.position + Vector3(0, 0, 400), Vector3.FORWARD, Vector3.ZERO)
	var shot := duel.shots[0]
	var end := shot.position + shot.velocity * shot.life
	check(absf(end.distance_to(hole.position) - hole.radius) < 2.0 and not shot.solid, "a shot ends in the hole, without a spark")
	check(duel.arena.ray(hole.position + Vector3(0, 0, 400), Vector3.FORWARD, 900.0) < 300.0, "and nobody sees through it")


## A guest works out the same flight as the host.
func _copy() -> void:
	var guns: Array[String] = ["pulse"]
	var made: Array[Duel] = []
	for n in 2:
		var duel := Duel.new(Arena.new("horizon"), [Fighter.new("skua", guns), Fighter.new("condor", guns, 1)] as Array[Fighter], 7)
		made.append(duel)
	made[1].predicting = 0
	var input := ShipInput.new()
	input.thrust = Vector3(0.3, 0.1, 1.0)
	input.turn = Vector3(0.1, 0.3, 0.0)
	for t in 1100:
		input.coupled = t % 300 < 150
		for duel in made:
			for f in duel.fighters:
				f.input = input
		made[0].step(DT)
		made[1].predict(DT)
	check(made[0].arena.time == made[1].arena.time, "host and guest agree on the time: %.2f" % made[0].arena.time)
	check(made[0].fighters[0].flight.position.distance_to(made[1].fighters[0].flight.position) < 0.01, "and on the flight")


func _duels(shard: int) -> void:
	var arena := Arena.new("horizon")
	var stop := Time.get_ticks_msec() + 45000
	var n := 0
	var wins := [0, 0]
	var ends := {"shot": 0, "swallowed": 0, "crashed": 0, "time": 0}
	var length := 0.0
	var bumps := 0
	var steps := 0
	while Time.get_ticks_msec() < stop:
		var guns: Array[String] = ["pulse"]
		var ship: String = ShipStats.IDS[n % 3]
		var skill: String = AiPilot.SKILLS.keys()[n % 12 / 3]
		var duel := Duel.new(arena, [Fighter.new(ship, guns), Fighter.new(ship, guns, 1)] as Array[Fighter], shard * 1000 + n)
		var ais := [AiPilot.new(skill, shard * 5000 + n * 2), AiPilot.new(skill, shard * 5000 + n * 2 + 1)]
		while duel.phase <= Duel.Phase.FIGHT and duel.clock < 180.0:
			for i in 2:
				duel.fighters[i].input = ais[i].think(duel, i, DT)
			duel.step(DT)
			steps += 1
			for e in duel.events:
				bumps += int(e.type == "impact" and e.speed > 25.0)
				if e.type == "destroyed":
					ends["swallowed" if e.swallowed else "shot" if e.by >= 0 else "crashed"] += 1
		ends.time += int(duel.phase == Duel.Phase.FIGHT)
		length += duel.clock
		wins[0] += duel.score[0]
		wins[1] += duel.score[1]
		n += 1
	print("DUELS %d wins %s ends %s %.0f s each, %.2f hard bumps, %.2f ms a step" % [n, wins, ends, length / n, float(bumps) / n, 45000.0 / steps])
