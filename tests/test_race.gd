extends SceneTree
## Races in low flying: who is out and why, the same start for all, two copies over a real
## connection, and AIs against each other. godot --headless --path . -s tests/test_race.gd

const DT := 1.0 / 60.0

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


func pilots(sides: Array) -> Array[Fighter]:
	var out: Array[Fighter] = []
	for side: int in sides:
		var f := Fighter.new("kestrel", ["pulse"] as Array[String], side, "P%d" % out.size())
		f.retune(Surface.tuned("kestrel"))
		out.append(f)
	return out


## Up where nothing is in the way.
func in_the_sky(race: Race) -> void:
	for i in race.fighters.size():
		race.fighters[i].flight.position = Vector3(i * 100.0, 1200, 0)


func until_go(race: Race) -> void:
	for n in 400:
		race.step(DT)
		if race.phase == Duel.Phase.FIGHT:
			return


func events_of(race: Race, type: String) -> Array:
	return race.events.filter(func(e: Dictionary) -> bool: return e.type == type)


func _run() -> void:
	_rules()
	_starts()
	await _two_copies()
	await _bots()
	print("%d failed" % failures)
	quit(1 if failures else 0)


func _rules() -> void:
	var all: Array[int] = [0, 1]
	var race := Race.new(Surface.make(5, "mesa"), pilots([0, 1]), 0, all, true, 5000)
	race.wins = 2
	var at := race.fighters[0].flight.position
	for n in 60:
		race.step(DT)
	check(race.fighters[0].flight.position == at, "nobody moves before the start")
	until_go(race)
	in_the_sky(race)
	race.step(DT)
	check(race.fighters[0].flight.velocity.length() > 100.0, "everyone is moving at the start")
	race.runs[0].score = 5000.0
	race.step(DT)
	race.step(DT)
	check(race.phase == Duel.Phase.FIGHT and is_equal_approx(race.behind(1), 5000.0) and race.behind(0) < 0.0, "exactly at the gap is still in")
	race.runs[0].score = 5100.0
	race.step(DT)
	race.step(DT)
	check(race.fate[1] == "gap" and race.phase == Duel.Phase.ROUND_OVER and race.score == ([1, 0] as Array[int]), "too far behind is out, and the other wins: %s %s" % [race.fate, race.score])
	check(race.fighters[0].is_alive() and not race.fighters[1].is_alive(), "only the one behind is lost")
	# Winners are safe until the next round
	race.fighters[0].flight.position.y = race.land.ground(0, 0).w + 3.0
	race.fighters[0].flight.velocity = Vector3(0, -400, 0)
	race.step(DT)
	check(race.fighters[0].is_alive(), "after the round nothing can go wrong for the winner")
	for n in 60 * 4:
		race.step(DT)
		if race.phase == Duel.Phase.COUNTDOWN:
			break
	check(race.round_index == 1 and race.points == ([0.0, 0.0] as Array[float]) and race.fighters[1].is_alive(), "a new round starts from nothing")
	until_go(race)
	in_the_sky(race)
	race.step(DT)
	race.runs[1].score = 100.0
	race.runs[0].score = 4000.0
	race.step(DT)
	race.fighters[0].flight.position = Vector3(0, race.land.ground(0, 0).w + 3.0, 0)
	race.fighters[0].flight.velocity = Vector3(0, -400, 0)
	race.step(DT)
	check(race.fate[0] == "crash" and race.score == ([1, 1] as Array[int]), "a crash loses, however many points there were: %s" % [race.score])
	check(race.total[0] > 9000.0 and race.best[0] >= 5000.0 and race.crashes == ([1, 0] as Array[int]) and race.dropped == ([0, 1] as Array[int]), "and it is all added up")
	# The ships cannot touch or shoot each other
	for n in 60 * 4:
		race.step(DT)
		if race.phase == Duel.Phase.COUNTDOWN:
			break
	until_go(race)
	in_the_sky(race)
	race.fighters[1].flight.position = race.fighters[0].flight.position + race.fighters[0].flight.forward() * 40.0
	race.fighters[1].flight.rotation = race.fighters[0].flight.rotation
	race.fighters[1].flight.velocity = Vector3.ZERO
	var shot := ShipInput.new()
	shot.fire = true
	race.fighters[0].input = shot
	for n in 90:
		race.step(DT)
	check(race.fighters[1].shield == race.fighters[1].stats.shield and race.fighters[1].is_alive() and race.fighters[0].shots > 0, "racers cannot hurt each other")
	race.remove(1)
	check(race.phase == Duel.Phase.FINISHED and race.fate[1] == "left", "leaving ends it")

	# Teams
	var four: Array[int] = [0, 1, 2, 3]
	race = Race.new(Surface.make(6, "mesa"), pilots([0, 0, 1, 1]), 0, four, true, 5000)
	until_go(race)
	in_the_sky(race)
	race.step(DT)
	race.runs[0].score = 6000.0
	race.runs[2].score = 3000.0
	race.step(DT)
	race.step(DT)
	check(race.fate == (["", "", "", "gap"] as Array[String]) and race.phase == Duel.Phase.FIGHT, "in teams each is held to the best of the others: %s" % [race.fate])
	race.fighters[0].flight.position = Vector3(0, race.land.ground(0, 0).w + 3.0, 0)
	race.fighters[0].flight.velocity = Vector3(0, -400, 0)
	race.step(DT)
	check(race.fate[0] == "crash" and race.phase == Duel.Phase.FIGHT, "and the team goes on without who crashed")


func _starts() -> void:
	for planet in Planets.IDS:
		var bad := 0
		var began := Time.get_ticks_usec()
		var slowest := 0
		for n in 10:
			var one := Surface.make(n * 77, planet)
			var clock := Time.get_ticks_usec()
			var start := Race.find_start(one, Vector3(n * 900.0, 0, 0))
			slowest = maxi(slowest, Time.get_ticks_usec() - clock)
			var other := Surface.make(n * 77, planet)
			other.set_detailed(true)
			other.start_at(start)
			var race := Race.new(other, pilots([0, 1, 0, 1, 0, 1, 0, 1]), 0, [] as Array[int])
			for f in race.fighters:
				if other.collide(f.flight) > 0.0 or other.above_ground(f.flight.position) < 15.0 or f.flight.position.length() > 3000.0:
					bad += 1
			# Straight on for a second
			for f in race.fighters:
				f.flight.position += f.flight.forward() * 150.0
				bad += int(other.above_ground(f.flight.position) < 8.0)
		check(bad == 0, "%s: room for eight at every start: %d without, at most %.0f ms to find" % [planet, bad, slowest / 1000.0])


## A host and a guest, each with their own copy, over a real connection.
func _two_copies() -> void:
	var host := Net.new()
	var guest := Net.new()
	for n: Net in [host, guest]:
		root.add_child(n)
	var player := func(called: String) -> Dictionary: return {"name": called, "ship": "skua", "guns": ["pulse"], "skin": "wasp"}
	host.host(player.call("Ana"))
	host.configure("mode", "race")
	check(host.lobby.map == Planets.RANDOM and host.lobby.gap == Race.GAP, "a race takes place on a planet")
	host.configure("map", "station")
	host.configure("gap", 2500)
	host.configure("wins", 2)
	guest.join("127.0.0.1", host.lobby.port, player.call("Ben"))
	for n in 200:
		await process_frame
		if guest.in_lobby():
			break
	check(guest.in_lobby() and guest.lobby.mode == "race" and guest.lobby.gap == 2500, "the guest sees what is played")
	var specs := {}
	host.match_started.connect(func(s: Dictionary) -> void: specs[host] = s)
	guest.match_started.connect(func(s: Dictionary) -> void: specs[guest] = s)
	host.begin_match()
	for n in 200:
		await process_frame
		if specs.size() == 2:
			break
	check(specs.size() == 2 and specs[guest].map == "station", "both get the race")
	var copies := {}
	for n: Net in [host, guest]:
		var spec: Dictionary = specs[n]
		var land := Surface.make(spec.seed, spec.map)
		land.start_at(spec.start)
		var seat := 0 if n == host else 1
		copies[n] = Race.new(land, pilots([0, 1]), seat, [seat] as Array[int], n == host, spec.gap)
		copies[n].wins = spec.wins
	var a: Race = copies[host]
	var b: Race = copies[guest]
	var ids: Array[int] = [1, guest.my_id]
	var worst := [0.0]
	guest.news.connect(func(events: Array) -> void:
		for e: Dictionary in events:
			b.hear(e))
	host.pilot_lost.connect(func(_id: int, n: int, why: String, points: float) -> void: a.report(1, n, why, points))
	var tick := func() -> void:
		await process_frame
		host.place_flights(a, ids)
		guest.place_flights(b, ids)
		a.step(DT)
		host.share_race(a)
		b.follow(DT)
		guest.tell_flight(b)
		for e in b.events:
			if e.type == "destroyed":
				guest.tell_lost(b)
	for n in 400:
		await tick.call()
		if b.phase == Duel.Phase.FIGHT:
			break
	check(b.phase == Duel.Phase.FIGHT, "the start reaches the guest")
	a.fighters[0].flight.position = Vector3(0, 1200, 0)
	b.fighters[1].flight.position = Vector3(50, 1250, 0)
	b.land.recentre(Vector3(9000, 0, -7000)) # far off in the guest's own numbers
	b.shift(-Vector3(b.land.origin.x - a.land.origin.x, 0, b.land.origin.y - a.land.origin.y) * Surface.CELL)
	b.runs[1].score = 1234.0
	for n in 60:
		await tick.call()
	var apart := (a.fighters[0].flight.position + a.land.shift()).distance_to(b.fighters[0].flight.position + b.land.shift())
	var back := (a.fighters[1].flight.position + a.land.shift()).distance_to(b.fighters[1].flight.position + b.land.shift())
	check(apart < 40.0 and back < 40.0, "both see each other in the same places: %.1f m and %.1f m off" % [apart, back])
	check(a.points[1] >= 1234.0, "the host knows the guest's points: %.0f" % a.points[1])
	b.fighters[1].flight.position.y = b.land.ground(b.fighters[1].flight.position.x, b.fighters[1].flight.position.z).w + 2.0
	b.fighters[1].flight.velocity = Vector3(0, -400, 0)
	for n in 60:
		await tick.call()
	check(a.fate[1] == "crash" and a.score == ([1, 0] as Array[int]) and b.score == a.score and b.crashes == a.crashes, "the guest's crash decides the round on both: %s %s" % [a.score, b.score])
	for n in 60 * 5:
		await tick.call()
		if b.round_index == 1 and b.phase == Duel.Phase.FIGHT:
			break
	check(b.round_index == 1 and a.land.shift() + a.land.spawn.origin == b.land.shift() + b.land.spawn.origin, "both start the next round in the same place")
	a.fighters[0].flight.position = Vector3(0, 1200, 0)
	b.fighters[1].flight.position = Vector3(50, 1250, 0)
	a.runs[0].score = 3000.0
	for n in 90:
		await tick.call()
	check(b.fate[1] == "gap" and not b.fighters[1].is_alive() and b.score[0] == 2, "the host's word that the guest fell behind arrives: %s" % [b.fate])
	for n in 60 * 5:
		await tick.call()
		if b.phase == Duel.Phase.FINISHED:
			break
	check(b.phase == Duel.Phase.FINISHED and b.total == a.total, "and so do the end and the totals: %s" % [b.total])
	for bad: Dictionary in [{"type": "round", "index": 3, "start": null}, {"type": "round_over", "winner": 0, "points": [1], "score": [0, 0]}, {"type": "destroyed"}, {"type": "count"}]:
		check(not b.hear(bad), "nonsense is ignored: %s" % bad.type)
	guest.leave()
	host.leave()


## AIs race each other in real time, as their thinking is spread over threads.
func _bots() -> void:
	Engine.max_fps = 60
	for pair: Array in [["mesa", "cadet", "rookie"], ["station", "pilot", "ace"], ["atlantis", "rookie", "ace"], ["megacity", "rookie", "ace"], ["cretaceous", "rookie", "ace"]]:
		var land := Surface.make(31, pair[0])
		land.start_at(Race.find_start(land, Vector3.ZERO))
		var race := Race.new(land, pilots([0, 1]), 0, [0, 1] as Array[int])
		race.wins = 1
		var ais := [AiRacer.new(pair[1], land), AiRacer.new(pair[2], land)]
		var spent := 0
		var steps := 0
		var slowest := 0
		for n in 60 * 45:
			await physics_frame
			var began := Time.get_ticks_usec()
			for i in 2:
				race.fighters[i].input = ais[i].think(race, i)
			Solid.clock += DT
			race.step(DT)
			spent += Time.get_ticks_usec() - began
			slowest = maxi(slowest, Time.get_ticks_usec() - began)
			steps += 1
			if race.phase >= Duel.Phase.ROUND_OVER:
				break
		for ai: AiRacer in ais:
			ai.stop()
		print("      %s, %s against %s: %.0f s, points %s, fates %s, %.2f ms a step, slowest %.1f" % [pair[0], pair[1], pair[2], race.clock, race.points, race.fate, spent / 1000.0 / steps, slowest / 1000.0])
		check(race.clock > 3.0 and race.points.max() > 0.0, "%s: AIs race" % pair[0])
