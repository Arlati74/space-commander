extends SceneTree
## Chases in low flying: who is on the run and for how long, coming back, two copies over a
## real connection, and AIs among themselves. godot --headless --path . -s tests/test_chase.gd
## Add `-- rules` or `-- bots [PLANET SKILL PILOTS SEED]` to run only a part.

const DT := 1.0 / 60.0

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


func pilots(count: int, ships: Array[String] = ["kestrel"]) -> Array[Fighter]:
	var out: Array[Fighter] = []
	for side in count:
		var ship: String = ships[side % ships.size()]
		var f := Fighter.new(ship, ["pulse"] as Array[String], side, "P%d" % side)
		f.retune(Surface.tuned(ship))
		out.append(f)
	return out


func until_go(chase: Chase) -> void:
	for n in 400:
		chase.step(DT)
		if chase.phase == Duel.Phase.FIGHT:
			return


func events_of(chase: Chase, type: String) -> Array:
	return chase.events.filter(func(e: Dictionary) -> bool: return e.type == type)


## Everyone in a row in clear air, the runner first.
func line_up(chase: Chase, high := 90.0) -> void:
	var place := chase.land.start_near(Vector3.ZERO)
	place.origin.y = chase.land.ground(place.origin.x, place.origin.z).w + high
	for i in chase.fighters.size():
		var f := chase.fighters[i]
		f.flight.position = place * Vector3(0, 0, 0.0 if i == chase.runner else 120.0 + 30.0 * i)
		f.flight.rotation = place.basis.get_rotation_quaternion()
		f.flight.velocity = Vector3.ZERO
		f.flight.turn_velocity = Vector3.ZERO


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or args[0] == "rules":
		_rules()
		_coming_back()
		await _two_copies()
	if args.is_empty() or args[0] == "bots":
		var only := args.slice(1)
		if only.size() >= 4:
			await _bots(only[0], only[1], int(only[2]), int(only[3]))
		else:
			await _bots("mesa", "pilot", 4, 31)
	print("%d failed" % failures)
	quit(1 if failures else 0)


func _rules() -> void:
	var all: Array[int] = [0, 1, 2]
	var chase := Chase.new(Surface.make(5, "mesa"), pilots(3, ["skua", "kestrel", "condor"]), 0, all, true, 2, 2)
	chase.wins = 1
	check(chase.runner == 2 and chase.fighters[2].flight.position.distance_to(chase.fighters[0].flight.position) > 100.0, "the first runner starts in front")
	until_go(chase)
	var at := chase.fighters[0].flight.position
	var from := chase.fighters[2].flight.position
	for n in 60:
		chase.step(DT)
	check(chase.fighters[0].flight.position == at and chase.fighters[2].flight.position.distance_to(from) > 60.0, "the hunters wait at first")
	for n in 80:
		chase.step(DT)
	check(chase.fighters[0].flight.position != at, "and are let go")
	check(chase.points[2] > 2.0 and chase.points[0] == 0.0 and absf(chase.points[2] - chase.stint) < 0.001, "only the runner's time counts: %s" % [chase.points])
	check(chase.fighters[2].stats.cruise_speed < chase.fighters[1].stats.cruise_speed and chase.fighters[0].stats.cruise_speed > chase.fighters[2].stats.cruise_speed, "hunters are faster than the runner")
	check(chase.is_foe(0, 2) and chase.is_foe(2, 0) and not chase.is_foe(0, 1), "hunters are no foes of each other")
	# High up the clock stops
	line_up(chase, 900.0)
	chase.step(DT)
	var had := chase.points[2]
	for n in 30:
		chase.step(DT)
	check(chase.points[2] == had and not chase.on_the_clock(), "high above the land no time counts")
	# Shots
	line_up(chase)
	var fire := ShipInput.new()
	fire.fire = true
	chase.fighters[0].input = fire
	var shot_down := false
	var struck := 0
	for n in 60 * 40:
		line_up(chase) if chase.runner == 2 else null
		chase.step(DT)
		struck += events_of(chase, "struck").size()
		if events_of(chase, "runner"):
			shot_down = true
			break
	check(shot_down and struck > 5 and chase.runner == 0 and chase.fighters[0].kills == 1 and chase.fate[2] == "shot", "whoever shoots the runner down is next: runner %d after %d hits" % [chase.runner, struck])
	check(chase.guard > 3.0 and chase.fighters[0].flight.boost_level == 1.0, "with a head start")
	chase.fighters[0].input = ShipInput.new()
	line_up(chase)
	chase.fighters[1].input = fire
	for n in 60:
		line_up(chase)
		chase.step(DT)
	check(chase.fighters[0].shield == chase.fighters[0].stats.shield, "in which nothing hits")
	chase.fighters[1].input = ShipInput.new()
	for n in 60 * 4:
		line_up(chase)
		chase.step(DT)
	check(chase.fighters[2].is_alive() and chase.fate[2] == "", "who was lost is back")
	# A crash hands over to whoever is closest
	line_up(chase)
	chase.fighters[1].flight.position += Vector3(0, 0, 900)
	chase._hit_ago.fill(INF)
	chase._easy[0] = 1.0
	chase.fighters[0].flight.position.y = chase.land.ground(chase.fighters[0].flight.position.x, chase.fighters[0].flight.position.z).w + 3.0
	chase.fighters[0].flight.velocity = Vector3(0, -400, 0)
	chase.step(DT)
	check(chase.fighters[0].is_alive(), "someone who has just taken over cannot crash yet")
	chase._easy.fill(0.0)
	chase.fighters[0].flight.position.y = chase.land.ground(chase.fighters[0].flight.position.x, chase.fighters[0].flight.position.z).w + 3.0
	chase.fighters[0].flight.velocity = Vector3(0, -400, 0)
	chase.step(DT)
	check(chase.fate[0] == "crash" and chase.runner == 2 and chase.fighters[2].kills == 0, "after a crash the closest hunter takes over")
	chase._strike(1, 2, "pulse", 1, Vector3.ZERO, Vector3.FORWARD)
	check(chase._hit_by[2] != 1, "not while they cannot be hit")
	chase.guard = 0.0
	chase._strike(1, 2, "pulse", 1, Vector3.ZERO, Vector3.FORWARD)
	line_up(chase)
	chase._easy.fill(0.0)
	chase.fighters[2].flight.position.y = chase.land.ground(chase.fighters[2].flight.position.x, chase.fighters[2].flight.position.z).w + 3.0
	chase.fighters[2].flight.velocity = Vector3(0, -400, 0)
	chase.step(DT)
	check(chase.runner == 1 and chase.fighters[1].kills == 1, "a crash under fire counts as a takedown")
	# Nobody left to take over
	chase.fighters[1].hull = 0.0
	chase.fate[1] = "crash"
	chase._wait[1] = 3.0
	chase.step(DT)
	check(chase.runner == -1 and events_of(chase, "loose").size() == 1, "with nobody in the air there is no runner")
	for n in 60 * 3:
		chase.step(DT)
		if chase.runner >= 0:
			break
	check(chase.runner in [0, 2] and chase.fighters[chase.runner].is_alive(), "the first one back is on the run")
	# Leaving
	var gone := chase.runner
	chase.remove(gone)
	for n in 60 * 4:
		line_up(chase) if chase.runner >= 0 else null
		chase.step(DT)
	check(chase.runner >= 0 and chase.runner != gone and not chase.fighters[gone].is_alive() and chase.phase == Duel.Phase.FIGHT, "when the runner leaves another takes over")
	# The end
	chase.left = 30.0
	chase.points.assign([0.0, 0.0, 0.0])
	chase.points[chase.runner] = 29.0
	chase.step(DT)
	check(chase.phase == Duel.Phase.FIGHT, "it goes on while someone could still win")
	chase.points[chase.runner] = 31.0
	var best := chase.runner
	chase.step(DT)
	check(chase.phase == Duel.Phase.ROUND_OVER and events_of(chase, "round_over")[0].winner == best, "and ends once nobody can catch up")
	for n in 60 * 5:
		chase.step(DT)
		if chase.phase == Duel.Phase.FINISHED:
			break
	check(chase.phase == Duel.Phase.FINISHED and is_equal_approx(chase.total[best], chase.points[best]), "with the time of each as the result")
	chase.remove(0)


## The places where pilots come back, on every planet.
func _coming_back() -> void:
	for planet in Planets.IDS:
		var land := Surface.make(78 if planet == "station" else 77, planet)
		land.start_at(Race.find_start(land, Vector3.ZERO))
		var chase := Chase.new(land, pilots(2), 0, [0, 1] as Array[int], true, 5, 0)
		until_go(chase)
		var pilot := chase.fighters[0].flight
		var bad := 0
		var made := 0
		var far := 0.0
		for n in 60 * 14:
			if chase.fighters[0].is_alive() and chase.runner == 0:
				chase.fighters[0].input = CanyonPilot.think(land, pilot, false)
				chase.fighters[0].input.limiter = 0.75
			chase.fighters[1].flight.position = pilot.position + Vector3(0, 60, 0)
			chase.fighters[1].flight.velocity = pilot.velocity
			chase.step(DT)
			Solid.clock += DT
			if n % 60 == 59 and n > 200 and chase.runner == 0:
				var place := chase._place_behind(0)
				place.origin -= land.shift()
				made += 1
				far += place.origin.distance_to(pilot.position)
				var ghost := FlightModel.new(chase.fighters[1].stats)
				ghost.position = place.origin
				ghost.rotation = place.basis.get_rotation_quaternion()
				ghost.velocity = ghost.forward() * 250.0
				for step in 18: # and a moment to look around
					ghost.position += ghost.velocity * DT
					if land.collide(ghost) > Surface.CRASH:
						bad += 1
						break
		print("      %s: %d places, %.0f m behind on average, %d bad" % [planet, made, far / maxf(made, 1), bad])
		check(bad == 0 and made > 3, "%s: pilots come back where there is room" % planet)


## A host and a guest, each with their own copy, over a real connection.
func _two_copies() -> void:
	var host := Net.new()
	var guest := Net.new()
	for n: Net in [host, guest]:
		root.add_child(n)
	var player := func(called: String) -> Dictionary: return {"name": called, "ship": "skua", "guns": ["pulse"], "skin": "wasp"}
	host.host(player.call("Ana"))
	host.configure("mode", "chase")
	host.configure("map", "mesa")
	host.configure("minutes", 3)
	guest.join("127.0.0.1", host.lobby.port, player.call("Ben"))
	for n in 200:
		await process_frame
		if guest.in_lobby():
			break
	check(guest.in_lobby() and guest.lobby.mode == "chase" and guest.lobby.size == 4 and guest.lobby.minutes == 3, "the guest sees what is played")
	var specs := {}
	host.match_started.connect(func(s: Dictionary) -> void: specs[host] = s)
	guest.match_started.connect(func(s: Dictionary) -> void: specs[guest] = s)
	host.begin_match()
	for n in 200:
		await process_frame
		if specs.size() == 2:
			break
	check(specs.size() == 2 and specs[guest].minutes == 3 and specs[guest].first in [0, 1], "both get the chase")
	for wrong: Dictionary in [{"minutes": 4}, {"first": 2}, {"first": null}]:
		var spec: Dictionary = specs[guest].duplicate(true)
		spec.merge(wrong, true)
		check(not Net.check_spec(spec), "a wrong one is refused: %s" % wrong)
	var copies := {}
	for n: Net in [host, guest]:
		var spec: Dictionary = specs[n]
		var land := Surface.make(spec.seed, spec.map)
		land.start_at(spec.start)
		var seat := 0 if n == host else 1
		copies[n] = Chase.new(land, pilots(2), seat, [seat] as Array[int], n == host, spec.minutes, 0)
	var a: Chase = copies[host]
	var b: Chase = copies[guest]
	var ids: Array[int] = [1, guest.my_id]
	guest.news.connect(func(events: Array) -> void:
		for e: Dictionary in events:
			b.hear(e))
	host.pilot_lost.connect(func(_id: int, n: int, why: String, points: float, by: int) -> void: a.report(1, n, why, points, by))
	host.shots_hit.connect(func(_id: int, hits: Variant) -> void: a.hear_claims(1, hits))
	var hold := [Vector3.ZERO, false] # keeps the ships in line until the runner is down
	var tick := func() -> void:
		await process_frame
		host.place_flights(a, ids)
		guest.place_flights(b, ids)
		if hold[1]:
			for pair: Array in [[a, 0, 0.0], [b, 1, 150.0 if b.runner == 0 else -150.0]]:
				var f: Fighter = pair[0].fighters[pair[1]]
				if f.is_alive():
					var spawn: Transform3D = specs[host].start
					f.flight.position = spawn * Vector3(0, 20, pair[2]) - pair[0].land.shift()
					f.flight.rotation = spawn.basis.get_rotation_quaternion()
					f.flight.velocity = Vector3.ZERO
		a.step(DT)
		host.share_race(a)
		b.follow(DT)
		guest.tell_flight(b)
		guest.tell_hits(b)
		for e in b.events:
			if e.type == "destroyed":
				guest.tell_lost(b)
	for n in 600:
		await tick.call()
		if b.phase == Duel.Phase.FIGHT and b.clock > Chase.HOLD + 0.2:
			break
	check(b.phase == Duel.Phase.FIGHT and b.runner == 0, "the start reaches the guest")
	hold[1] = true
	var fire := ShipInput.new()
	fire.fire = true
	b.fighters[1].input = fire
	for n in 60 * 25:
		await tick.call()
		if b.runner == 1:
			break
	check(a.runner == 1 and b.runner == 1 and a.fighters[1].kills == 1 and not b.fighters[0].is_alive(), "the guest's shots take the host's ship down, and the guest is on the run")
	check(a.points[0] > 1.0 and absf(a.points[0] - b.points[0]) < 1.2, "both count the same time: %.1f and %.1f" % [a.points[0], b.points[0]])
	b.fighters[1].input = ShipInput.new()
	for n in 60 * 5:
		await tick.call()
	check(a.fighters[0].is_alive() and b.fighters[0].is_alive(), "the host's pilot is back in both")
	a.fighters[0].input = fire
	for n in 60 * 25:
		await tick.call()
		if a.runner == 0:
			break
	for n in 20:
		await tick.call()
	check(a.runner == 0 and b.runner == 0 and b.fate[1] == "shot" and b.crashes == a.crashes, "and the host's shots take the guest down: runner %d %d, %s" % [a.runner, b.runner, b.fate])
	a.fighters[0].input = ShipInput.new()
	for n in 60 * 4:
		await tick.call()
	check(b.fighters[1].is_alive() and a.fighters[1].is_alive(), "who comes back, too")
	a.left = 0.5
	for n in 60 * 6:
		await tick.call()
		if b.phase == Duel.Phase.FINISHED:
			break
	check(b.phase == Duel.Phase.FINISHED and b.total == a.total and b.score == a.score, "both end with the same result: %s %s" % [a.total, b.total])
	for bad: Dictionary in [{"type": "struck", "who": 1}, {"type": "runner"}, {"type": "respawn", "who": 0, "place": 3}, {"type": "tally", "points": [1]}, {"type": "struck", "who": 1, "by": 0, "gun": "turret", "n": 1, "shielded": true, "off": Vector3.ZERO, "from": Vector3.ZERO}]:
		check(not b.hear(bad), "nonsense is ignored: %s" % bad.type)
	a.hear_claims(1, [[0, "cannon", 1, Vector3.ZERO, Vector3.ZERO], [7, "pulse", 1, Vector3.ZERO, Vector3.ZERO], [0, "pulse", 999, Vector3.ZERO, Vector3.ZERO], 5])
	check(a._heard.is_empty(), "and so are hits that cannot be")
	guest.leave()
	host.leave()


## AIs among themselves, in real time, as their thinking is spread over threads.
func _bots(planet: String, skill: String, count: int, dice: int) -> void:
	Engine.max_fps = 60
	var land := Surface.make(dice, planet)
	land.start_at(Race.find_start(land, Vector3.ZERO))
	var seats: Array[int] = []
	seats.assign(range(count))
	var chase := Chase.new(land, pilots(count, ["kestrel", "skua", "condor"]), -1, seats, true, 5, 0)
	chase.judge = true
	var ais: Array[AiChaser] = []
	for i in count:
		ais.append(AiChaser.new(skill, land))
	var spent := 0
	var steps := 0
	var slowest := 0
	var stints: Array[float] = []
	var why := {}
	var gap := 0.0
	var shots := 0
	var brought := 0
	var turns := 0.0
	for n in 60 * 60:
		await physics_frame
		var began := Time.get_ticks_usec()
		var before := chase.stint
		var who := chase.runner
		for i in count:
			chase.fighters[i].input = ais[i].think(chase, i)
		Solid.clock += DT
		chase.step(DT)
		spent += Time.get_ticks_usec() - began
		slowest = maxi(slowest, Time.get_ticks_usec() - began)
		steps += 1
		for e in chase.events:
			if e.type == "destroyed":
				var part: String = ("runner " if e.who == who else "hunter ") + e.why + (" under fire" if e.why == "crash" and e.by >= 0 else "")
				if e.who != who:
					part += " " + ais[e.who].doing
				why[part] = why.get(part, 0) + 1
				if e.who == who:
					stints.append(snappedf(before, 0.1))
			elif e.type == "struck":
				shots += e.n
			elif e.type == "respawn":
				brought += 1
		if chase.runner >= 0:
			var least := INF
			for i in count:
				if i != chase.runner and chase.fighters[i].is_alive():
					least = minf(least, chase.fighters[i].flight.position.distance_to(chase.fighters[chase.runner].flight.position))
			if least < INF:
				gap += least
				turns += 1
		if land.origin != Vector2i.ZERO and chase.runner >= 0 and chase.fighters[chase.runner].flight.position.length() > 4000.0:
			chase.shift(-land.recentre(chase.fighters[chase.runner].flight.position))
		if chase.phase >= Duel.Phase.ROUND_OVER:
			break
	for ai in ais:
		ai.stop()
	print("      %s, %d %s: %.0f s, runs %s, ends %s, %d hits, %d came back, nearest hunter %.0f m, time %s, %.2f ms a step, slowest %.1f" % [
		planet, count, skill, chase.clock, stints, why, shots, brought, gap / maxf(turns, 1), chase.points.map(func(p: float) -> int: return roundi(p)), spent / 1000.0 / steps, slowest / 1000.0])
	check(shots > 10 and chase.points.max() > 5.0, "%s: AIs chase each other" % planet)
