extends SceneTree
## The free for all: starting places on every map, kills and who gets them, coming back, two
## copies over a real connection, and AIs against each other.
## godot --headless --path . -s tests/test_brawl.gd      (add `-- bots MAP SKILL PILOTS GOAL SEED` for one match of AIs)

const DT := 1.0 / 60.0

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


func pilots(count: int, mixed := false) -> Array[Fighter]:
	var out: Array[Fighter] = []
	for i in count:
		out.append(Fighter.new(ShipStats.IDS[i % 3] if mixed else "kestrel", ["pulse"] as Array[String], i, "P%d" % i))
	return out


func until_go(brawl: Brawl) -> void:
	for n in 400:
		brawl.step(DT)
		if brawl.phase == Duel.Phase.FIGHT:
			return


func events_of(brawl: Brawl, type: String) -> Array:
	return brawl.events.filter(func(e: Dictionary) -> bool: return e.type == type)


## One shot from right behind, strong enough.
func shoot(brawl: Brawl, by: int, who: int) -> void:
	var f := brawl.fighters[who]
	f.shield = 0.0
	f.hull = 1.0
	var shot := Duel.Shot.new()
	shot.owner = by
	shot.gun = "pulse"
	shot.position = f.flight.position
	shot.velocity = Vector3.FORWARD
	brawl._land(shot, who)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args and args[0] == "bots":
		_bots(args[1], args[2], int(args[3]), int(args[4]), int(args[5]))
		quit()
		return
	_starts()
	_rules()
	_late_news()
	await _two_copies()
	for map: String in Maps.IDS:
		_bots(map, "pilot", 8, 3, 1)
	print("%d failed" % failures)
	quit(1 if failures else 0)


func _starts() -> void:
	for map: String in Maps.IDS:
		var arena := Arena.new(map)
		var began := Time.get_ticks_msec()
		var brawl := Brawl.new(arena, pilots(8), 5)
		var spent := Time.get_ticks_msec() - began
		var again := Brawl.new(Arena.new(map), pilots(8), 5)
		var same := true
		var least := INF
		for i in 8:
			var at := brawl.fighters[i].flight.position
			same = same and at == again.fighters[i].flight.position
			for k in i:
				least = minf(least, at.distance_to(brawl.fighters[k].flight.position))
		check(brawl.spots.size() > 20 and same and least > 350.0, "%s: %d places, alike for everyone, %d m apart, %d ms" % [map, brawl.spots.size(), least, spent])
		until_go(brawl)
		var hurt := 0
		for n in 180:
			brawl.step(DT)
			hurt += events_of(brawl, "impact").size() + events_of(brawl, "destroyed").size()
		check(hurt == 0, "%s: nobody is hit by anything in the first seconds" % map)


func _rules() -> void:
	var brawl := Brawl.new(Arena.new("drift"), pilots(4), 3)
	brawl.wins = 3
	until_go(brawl)
	check(brawl.is_foe(0, 1) and brawl.is_foe(1, 2) and not brawl.is_foe(2, 2), "everyone is everyone's enemy")
	var killer := brawl.fighters[0]
	killer.hull = killer.stats.hull * 0.5
	shoot(brawl, 0, 1)
	check(brawl.score == [1, 0, 0, 0] and killer.kills == 1 and brawl.fighters[1].deaths == 1, "a kill counts: %s" % [brawl.score])
	check(absf(killer.hull / killer.stats.hull - 0.85) < 0.01, "and mends the hull")
	var back := []
	var waited := 0
	while back.is_empty() and waited < 600:
		brawl.step(DT)
		waited += 1
		back = events_of(brawl, "respawn")
	var risen := brawl.fighters[1]
	check(back.size() == 1 and absf(waited * DT - Brawl.AWAY) < 0.1 and risen.is_alive() and risen.hull == risen.stats.hull, "back after %.1f s, as new" % (waited * DT))
	var close := INF
	for i in [0, 2, 3]:
		close = minf(close, risen.flight.position.distance_to(brawl.fighters[i].flight.position))
	check(close > 400.0, "%d m from the next pilot" % close)
	brawl.events.clear()
	var hull := risen.hull
	var shot := Duel.Shot.new()
	shot.owner = 2
	shot.gun = "pulse"
	shot.velocity = Vector3.FORWARD
	brawl._land(shot, 1)
	check(risen.shield == risen.stats.shield and risen.hull == hull, "it cannot be hurt at first")
	risen.input.fire = true
	brawl.step(DT)
	check(risen.guard == 0.0, "until it opens fire")
	risen.input.fire = false
	# Accidents
	brawl._hit_ago[2] = INF
	brawl.fighters[2].shield = 0.0
	brawl.fighters[2].hull = 1.0
	brawl._crash(2, 200.0)
	check(brawl.score == [1, 0, 0, 0] and brawl.fighters[2].deaths == 1, "a crash alone is nobody's kill")
	brawl._land(shot, 3)
	brawl.fighters[3].shield = 0.0
	brawl.fighters[3].hull = 1.0
	brawl._crash(3, 200.0)
	check(brawl.score == [1, 0, 1, 0], "but it is right after a hit: %s" % [brawl.score])
	# The end
	for n in 200:
		brawl.step(DT)
	for f in brawl.fighters:
		f.guard = 0.0
	shoot(brawl, 0, 1)
	brawl.events.clear()
	shoot(brawl, 0, 2)
	check(brawl.score[0] == 3 and brawl.phase == Duel.Phase.ROUND_OVER and events_of(brawl, "round_over")[0].winner == 0, "the third kill of three wins")
	brawl.fighters[3].guard = 0.0
	shoot(brawl, 0, 3)
	check(brawl.score[0] == 3 and brawl.fighters[3].is_alive(), "nothing counts after that")
	var ended := []
	for n in 400:
		brawl.step(DT)
		if events_of(brawl, "finished"):
			ended = events_of(brawl, "finished")
			break
	check(ended and ended[0].winner == 0, "and the match is over")
	check(brawl.standings()[0] == 0 and brawl.leader() == 0, "the winner leads")
	# Those who leave stay away
	brawl = Brawl.new(Arena.new("drift"), pilots(3), 3)
	until_go(brawl)
	brawl.remove(1)
	for n in 300:
		brawl.step(DT)
	check(not brawl.fighters[1].is_alive() and brawl.phase == Duel.Phase.FIGHT, "someone who left does not come back")
	brawl.remove(2)
	check(brawl.phase == Duel.Phase.FINISHED, "the last one here has won")


## The host's packets and its news may come in any order.
func _late_news() -> void:
	var host := Brawl.new(Arena.new("drift"), pilots(3), 9)
	var copy := Brawl.new(Arena.new("drift"), pilots(3), 9)
	copy.predicting = 1
	host.breaks = true
	copy.breaks = true
	until_go(host)
	var packet := func() -> StreamPeerBuffer:
		var b := StreamPeerBuffer.new()
		Wire.put_state(b, host, [0, 0, 0] as Array[int])
		b.seek(0)
		return b
	var before: StreamPeerBuffer = packet.call()
	Wire.get_state(packet.call(), copy)
	shoot(host, 0, 2)
	copy.fighters[2].hull = 0.0 # as Session does on hearing of it
	copy.fighters[2].fallen = true
	Wire.get_state(before, copy)
	check(not copy.fighters[2].is_alive(), "an old packet does not wake someone who is lost")
	var dead: StreamPeerBuffer = packet.call()
	Wire.get_state(packet.call(), copy)
	check(copy.score == host.score and copy.score[0] == 1, "the score arrives")
	var back := []
	while back.is_empty():
		host.step(DT)
		back = events_of(host, "respawn")
	Wire.get_state(packet.call(), copy)
	check(not copy.fighters[2].is_alive(), "someone who is back waits for the news of it")
	var e: Dictionary = back[0]
	copy.bring_back(e.who, e.at, e.turn, e.life)
	Wire.get_state(dead, copy)
	check(copy.fighters[2].is_alive() and copy.fighters[2].flight.position.distance_to(e.at) < 0.1, "and is not lost again by an old packet")
	Wire.get_state(packet.call(), copy)
	check(copy.fighters[2].is_alive() and absf(copy.fighters[2].guard - host.fighters[2].guard) < 0.03, "nor by a new one")


func _two_copies() -> void:
	var host := Net.new()
	var guest := Net.new()
	root.add_child(host)
	root.add_child(guest)
	var specs := {}
	for n: Net in [host, guest]:
		n.match_started.connect(func(spec: Dictionary) -> void: specs[n] = spec)
	host.host({"name": "Ana", "ship": "kestrel", "guns": ["pulse"], "skin": "arctic"})
	guest.join("127.0.0.1", host.lobby.port, {"name": "Ben", "ship": "kestrel", "guns": ["pulse"], "skin": "arctic"})
	for n in 300:
		await process_frame
		if guest.in_lobby():
			break
	host.configure("mode", "brawl")
	host.configure("kills", 5)
	host.configure("fill", "rookie")
	host.switch_team()
	check(host.lobby.size == 4 and host.lobby.map == "random" and host.not_ready() == "", "a free for all has eight seats on a map in space")
	host.begin_match()
	for n in 300:
		await process_frame
		if specs.size() == 2:
			break
	var spec: Dictionary = specs.get(guest, {})
	check(specs.size() == 2 and spec.mode == "brawl" and spec.wins == 5 and spec.map in Maps.IDS and spec.fighters.map(func(f: Dictionary) -> int: return f.team) == range(8), "both get it, with eight on their own")
	guest.leave()
	host.leave()


func _bots(map: String, skill: String, count: int, goal: int, seed_value: int) -> void:
	var brawl := Brawl.new(Arena.new(map), pilots(count, true), seed_value)
	brawl.wins = goal
	var ais := range(count).map(func(i: int) -> AiPilot: return AiPilot.new(skill, seed_value * 100 + i))
	var accidents := 0
	var soon := 0
	var born := {}
	var steps := 0
	var began := Time.get_ticks_usec()
	while brawl.phase <= Duel.Phase.FIGHT and brawl.clock < 900.0:
		for i in count:
			brawl.fighters[i].input = ais[i].think(brawl, i, DT)
		brawl.step(DT)
		steps += 1
		for e in brawl.events:
			if e.type == "respawn":
				born[e.who] = brawl.clock
			if e.type == "destroyed":
				accidents += int(e.accident)
				soon += int(brawl.clock - born.get(e.who, -99.0) < 6.0)
	print("      %s, %d %ss to %d: %.0f s, kills %s, %d accidents, %d lost within 6 s of coming back, %.2f ms a step" % [map, count, skill, goal, brawl.clock, brawl.score, accidents, soon,
		(Time.get_ticks_usec() - began) / 1000.0 / steps])
	check(brawl.phase == Duel.Phase.ROUND_OVER, "%s: AIs fight to the end" % map)
