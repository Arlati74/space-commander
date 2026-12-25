extends SceneTree
## The mission against the alien carrier: what is where on it, the bubble, generators, railgun,
## waves, spare ships, how it breaks apart, two copies, and AIs who fly it.
## godot --headless --path . -s tests/test_mission.gd      (add `-- bots LEVEL PLAYERS WINGMEN SKILL SEED` for one match of AIs)

const DT := 1.0 / 60.0

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


func pilots(count: int) -> Array[Fighter]:
	var out: Array[Fighter] = []
	for i in count:
		out.append(Fighter.new(ShipStats.IDS[(i + 1) % 3], ["pulse"] as Array[String], 0, "P%d" % i))
	return out


func make(players := 1, wingmen := 0, level := "normal", seed_value := 1) -> Mission:
	var humans: Array[int] = []
	humans.assign(range(players))
	return Mission.new(Arena.new("carrier"), pilots(players + wingmen), humans, level, seed_value)


func until_go(m: Mission) -> void:
	for n in 400:
		m.step(DT)
		if m.phase == Duel.Phase.FIGHT:
			return


func events_of(m: Mission, type: String) -> Array:
	return m.events.filter(func(e: Dictionary) -> bool: return e.type == type)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args and args[0] == "bots":
		_bots(args[1], int(args[2]), int(args[3]), args[4], int(args[5]))
		quit()
		return
	_places()
	print("%d failures" % failures)
	quit(1 if failures else 0)


func _places() -> void:
	var m := make()
	var c := m.carrier
	var pose := c.pose(0.0)
	var buried := []
	for n in 6:
		for s in c.sections:
			for p in s.solids.pieces:
				if p.gap(Carrier.GENERATORS[n]).w < 1.0:
					buried.append(n)
	check(buried.is_empty(), "no generator is inside the hull %s" % [buried])
	buried.clear()
	for n in Carrier.BAYS.size():
		for s in c.sections:
			for p in s.solids.pieces:
				if p.gap(Carrier.BAYS[n]).w < 7.0:
					buried.append([n, p.gap(Carrier.BAYS[n]).w])
	check(buried.is_empty(), "fighters launch clear of the hull %s" % [buried])
	buried.clear()
	for n in Carrier.CORES.size():
		for s in c.sections:
			for p in s.solids.pieces:
				if p.gap(Carrier.CORES[n]).w < -9.0:
					buried.append([n, p.gap(Carrier.CORES[n]).w])
	check(buried.is_empty(), "weak spots show %s" % [buried])
	var outside := 0
	var most := 0.0
	for s in c.sections:
		for p in s.solids.pieces:
			for f in p.faces:
				for q in f:
					most = maxf(most, (q / Carrier.BUBBLE).length())
	check(most < 0.97, "the bubble holds all of it (%.2f)" % most)
	for slot in 4:
		var at := Carrier.launch(slot)
		var near := INF
		for p in m.arena.pieces:
			near = minf(near, p.gap(at.origin).w)
		check(near > 16.0 and m.arena.solids.ray(at.origin, Vector3.FORWARD, 700.0, 14.0) >= 700.0, "launch bay %d has a clear way out (%.0f m)" % [slot, near])
	print("pieces ", c.sections.map(func(s: Carrier.Section) -> Array: return [s.solids.pieces.size(), s.decor.size(), roundi(s.reach)]), " home ", m.arena.pieces.size(), " rocks ", m.arena.rocks.size())


func _bots(level: String, players: int, wingmen: int, skill: String, seed_value: int) -> void:
	seed(seed_value)
	var m := make(players, wingmen, level, seed_value)
	var ais := {}
	for i in m.pilots:
		ais[i] = AiWing.new(skill if i < players else "pilot", seed_value * 10 + i)
	var shown := Time.get_ticks_msec()
	var steps := 0
	var deaths := {"rail": 0, "crash": 0, "shot": 0}
	var alien_ends := {"rail": 0, "crash": 0, "shot": 0}
	while m.phase != Duel.Phase.FINISHED and m.clock < 1500.0:
		for i: int in ais:
			if m.fighters[i].is_alive():
				m.fighters[i].input = ais[i].think(m, i, DT)
		m.step(DT)
		steps += 1
		for e in m.events:
			match e.type:
				"respawn":
					if m.fighters[e.who].kind == Fighter.ALIEN:
						ais[e.who] = AiPilot.new(m.skill_of_alien(), randi())
				"destroyed":
					var how := "rail" if e.has("rail") else "crash" if e.by < 0 else "shot"
					(alien_ends if m.fighters[e.who].kind == Fighter.ALIEN else deaths)[how] += 1
				"generator": print("%5.0f s  generator down, %d left, lives %d wave %d" % [m.clock, e.left, m.lives, m.wave])
				"section": print("%5.0f s  section %d off, lives %d wave %d" % [m.clock, e.index, m.lives, m.wave])
				"shield_down", "carrier_lost": print("%5.0f s  %s" % [m.clock, e.type])
	print("%s: %s after %.0f s, wave %d, lives %d, hull %.0f, lost %s, aliens %s, %.2f ms a step" % [level, "WON" if m.score[0] else "LOST", m.clock, m.wave, m.lives, m.hull / m.hull_full, deaths, alien_ends, (Time.get_ticks_msec() - shown) / float(steps)])
