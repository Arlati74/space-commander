extends SceneTree
## Jupiter 2011: courses, swarms, the key and its rocks, the giant key, its lock, the one who
## stays behind, two copies, and AIs who fly it.
## godot --headless --path . -s tests/test_jupiter.gd      (add `-- bots LEVEL PLAYERS WINGMEN SKILL SEED`
## for one match of AIs)

const DT := 1.0 / 60.0

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


func make(players := 1, wingmen := 0, level := "normal", seed_value := 1) -> Breach:
	var humans: Array[int] = []
	humans.assign(range(players))
	var crew: Array[Fighter] = []
	for i in players + wingmen:
		crew.append(Fighter.new(ShipStats.IDS[(i + 1) % 3], ["pulse"] as Array[String], 0, "P%d" % i))
	return Breach.new(Arena.new("jupiter"), crew, humans, level, seed_value)


func until(m: Breach, done: Callable, most := 60.0) -> float:
	var t := 0.0
	while t < most and not done.call():
		m.step(DT)
		t += DT
	return t


func events_of(m: Mission, type: String) -> Array:
	return m.events.filter(func(e: Dictionary) -> bool: return e.type == type)


func shot_at(m: Breach, who: int, at: Vector3, from: Vector3, gun := "pulse") -> Duel.Shot:
	var shot := Duel.Shot.new()
	shot.owner = who
	shot.gun = gun
	shot.position = from
	shot.velocity = (at - from).normalized() * 750.0
	shot.life = 2.0
	shot.movers = m.arena.movers
	m.shots.append(shot)
	return shot


func strike(m: Breach, who: int, target: int, gun := "pulse") -> void:
	var shot := Duel.Shot.new()
	shot.owner = who
	shot.gun = gun
	shot.position = m.fighters[target].flight.position
	shot.velocity = Vector3.FORWARD
	m._land(shot, target)


## A pilot out of harm's way, or right where it hurts.
func put(m: Breach, i: int, at: Vector3, safe := true) -> void:
	var f := m.fighters[i]
	f.flight.position = at
	f.flight.velocity = Vector3.ZERO
	f.hull = f.stats.hull
	f.guard = 5.0 if safe else 0.0


func quiet(m: Breach) -> void:
	m._queue = 0
	m._wave_left = 30.0
	for i in range(m.pilots, m.pilots + m.slots):
		m.fighters[i].hull = 0.0


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args and args[0] == "bots":
		_bots(args[1], int(args[2]), int(args[3]), args[4], int(args[5]))
		quit()
		return
	_courses()
	_swarms()
	_the_key()
	_the_giant()
	_sacrifice()
	_copies()
	print("%d failures" % failures if failures else "all good")
	quit(1 if failures else 0)


func _courses() -> void:
	var c := Course.new()
	var first := Course.Leg.new()
	first.p1 = Vector3(100, 0, 0)
	first.v1 = Vector3(80, 0, 0)
	c.add(first)
	c.add(c.plan(0.7, 2.0, Vector3(300, 50, -100), Vector3(0, 0, -100), Course.toward(Quaternion.IDENTITY, Vector3.RIGHT), 1.0))
	c.add(c.plan(2.0, 2.0, Vector3(300, 50, -500), Vector3.ZERO, Quaternion.IDENTITY))
	var worst := 0.0
	var turned := 0.0
	for n in 400:
		var a := c.pose(n * 0.01)
		var b := c.pose(n * 0.01 + 0.01)
		worst = maxf(worst, a.origin.distance_to(b.origin))
		turned = maxf(turned, a.basis.get_rotation_quaternion().angle_to(b.basis.get_rotation_quaternion()))
	check(worst < 4.0 and turned < 0.05, "legs join without a jump: %.2f m, %.3f rad in a hundredth of a second" % [worst, turned])
	check(Course.fits(first.pack()) and not Course.fits(PackedFloat32Array([1, 2])) and not Course.fits("x"), "and bad ones are refused")


func _swarms() -> void:
	var m := make()
	check(Missions.IDS.has("jupiter") and Missions.make("jupiter", Arena.new("jupiter"), [Fighter.new("skua", ["pulse"] as Array[String])] as Array[Fighter], [0] as Array[int], "easy", 1) is Breach, "it is among the missions")
	var t := until(m, func() -> bool: return m.act == Breach.Act.SWARM)
	check(absf(t - Breach.QUIET - Duel.COUNTDOWN) < 0.3, "it breaks out at 07:30 sharp: %.1f s" % t)
	until(m, func() -> bool: return m.vault.shoals[0].whole != 0 and m.vault.shoals[0].is_out(20, m.arena.time))
	var s := m.vault.shoals[0]
	check(s.count == m.level.keys and s.left() == s.count, "%d keys in a swarm" % s.count)
	put(m, 0, Vector3(0, 0, 1900))
	var before := s.left()
	quiet(m)
	m.shots.clear()
	shot_at(m, 0, s.places[5], s.places[5] + Vector3(0, 0, 5))
	m.step(DT)
	check(s.left() < before and events_of(m, "snap").size() == 1, "a pulse bolt breaks one: %d of %d left" % [s.left(), before])
	before = s.left()
	m.shots.clear()
	shot_at(m, 0, s.places[8], s.places[8] + Vector3(0, 0, 5), "cannon")
	m.step(DT)
	check(s.left() <= before - 2, "and a cannon shell several at once: %d" % (before - s.left()))
	var n := 12
	while not s.is_whole(n): n += 1
	put(m, 0, s.places[n], false)
	m.fighters[0].shield = 0.0
	before = s.left()
	m.step(DT)
	check(m.fighters[0].hull < m.fighters[0].stats.hull and s.left() == before - 1, "one that touches a ship bites and breaks")
	put(m, 0, Vector3(0, 0, 2050))
	until(m, func() -> bool:
		put(m, 0, Vector3(0, 0, 2050))
		quiet(m)
		for k in 4:
			if m.vault.shoals[k].whole != 0:
				m._snap(k, m.vault.shoals[k].whole, 0)
		return m.act == Breach.Act.KEY)
	check(m.act == Breach.Act.KEY and m.pours_left == 0, "with all swarms broken something larger wakes up")


func to_key(m: Breach) -> void:
	until(m, func() -> bool: return m.phase == Duel.Phase.FIGHT)
	m._enter(Breach.Act.KEY)
	m.mood_left = 0.0
	m.step(DT)


func _the_key() -> void:
	var m := make()
	to_key(m)
	var b := m.vault.key
	check(b.here and m.key_face().is_alive() and m.vault.hulks[0].broke_at < INF, "the key bursts out of the wreck")
	var jams := 0
	var charges := 0
	var hit := false
	var t := 0.0
	while t < 120.0 and jams < 1:
		put(m, 0, Vector3(150, 40, 250), true)
		m.fighters[0].guard = 0.0 if m.mood != Breach.Mood.CHARGE else 5.0
		quiet(m)
		for k in 4: m._scatter(k)
		m.step(DT)
		t += DT
		for e in events_of(m, "mood"):
			charges += int(e.mood == Breach.Mood.CHARGE)
		jams += events_of(m, "jam").size()
	check(charges > 2, "it points at a pilot and charges: %d times in %.0f s, %d into a rock" % [charges, t, jams])
	# On its line, and off it
	for dodge: bool in [false, true]:
		m = make()
		to_key(m)
		b = m.vault.key
		hit = false
		charges = 0
		t = 0.0
		var spot := Vector3(150, 40, 250)
		while t < 60.0 and charges < 2 and not hit:
			quiet(m)
			for k in 4: m._scatter(k)
			var f := m.fighters[0]
			f.guard = 0.0
			f.shield = 85.0
			f.hull = f.stats.hull
			f.flight.position = spot
			f.flight.velocity = Vector3.ZERO
			if dodge and m.mood in [Breach.Mood.STILL, Breach.Mood.CHARGE]:
				spot += b.pose(m.arena.time).basis.x * 100.0 * DT
			m.step(DT)
			t += DT
			for e in events_of(m, "mood"):
				charges += int(e.mood == Breach.Mood.CHARGE)
			hit = hit or not m.fighters[0].is_alive()
		check(hit != dodge, "whoever %s" % ("leaves its line lives" if dodge else "stays on its line does not"))
	m = make()
	to_key(m)
	b = m.vault.key
	put(m, 0, Vector3(0, 0, 2050))
	until(m, func() -> bool: return false, 3.0)
	var at := b.pose(m.arena.time)
	var hull := m.key_face().hull
	m.shots.clear()
	shot_at(m, 0, at * b.bow, at * (b.bow + Vector3(80, 0, 0)))
	until(m, func() -> bool: return false, 0.15)
	check(m.key_face().hull < hull, "a shot at its face from the side hurts it")
	hull = m.key_face().hull
	m.mood_left = 5.0
	b.course.clear()
	b.course.add(Course.Leg.new())
	b.forget()
	at = b.pose(m.arena.time)
	shot_at(m, 0, at * Vector3(0, 5, -40), at * Vector3(60, 5, -40))
	var clanged := false
	for n in 12:
		m.step(DT)
		clanged = clanged or not events_of(m, "clang").is_empty()
	check(clanged and m.key_face().hull == hull, "one at its shaft only rings")
	m.mood = Breach.Mood.JAM
	strike(m, 0, m.first_part() + 4)
	check(is_equal_approx(hull - m.key_face().hull, 6.0 * Breach.JAM_HURT) , "stuck in a rock it hurts %.1f times as much" % Breach.JAM_HURT)
	for n in 400:
		if m.act == Breach.Act.KEY:
			strike(m, 0, m.first_part() + 4)
	check(m.act == Breach.Act.RISE and not b.here, "and in the end it breaks")


func to_giant(m: Breach) -> void:
	until(m, func() -> bool: return m.phase == Duel.Phase.FIGHT)
	m._enter(Breach.Act.RISE)
	m.mood_left = Breach.RISES + 0.1
	for k in 4: m._wait_pour[k] = INF
	until(m, func() -> bool:
		for i in m.pilots: put(m, i, Vector3(i * 60, 0, 2050))
		return m.act == Breach.Act.GIANT)


func _the_giant() -> void:
	var m := make()
	to_giant(m)
	var b := m.vault.giant
	check(m.act == Breach.Act.GIANT and b.here and m.teeth_left() == 5, "the giant key has come, with 5 teeth")
	var face := m.fighters.size() - 1
	check(not m.is_foe(0, face) and m.is_foe(0, face - 1), "its teeth come first, and its face can't be hurt yet")
	var counts := {}
	var fastest := 0.0
	var t := 0.0
	var last := b.pose(m.arena.time) * b.tip()
	while t < 200.0 and m.clunks < 1:
		put(m, 0, Vector3(300, 40, 700))
		m.fighters[0].guard = 0.0 if m.mood in [Breach.Mood.ROAM] else 5.0
		quiet(m)
		m.step(DT)
		t += DT
		var tip := b.pose(m.arena.time) * b.tip()
		fastest = maxf(fastest, tip.distance_to(last) / DT)
		last = tip
		for e in events_of(m, "mood"):
			counts[Breach.Mood.keys()[e.mood]] = counts.get(Breach.Mood.keys()[e.mood], 0) + 1
	check(counts.get("CHARGE", 0) >= 1 and counts.get("SWEEP", 0) >= 1 and counts.get("TURN", 0) == 1, "it stabs, swings and goes for the lock: %s, its tip up to %.0f m/s" % [counts, fastest])
	check(m.clunks == 1, "and turns it by a notch, %.0f s in" % t)
	until(m, func() -> bool:
		put(m, 0, Vector3(300, 40, 700))
		m.fighters[0].guard = 0.0 if m.mood in [Breach.Mood.ROAM] else 5.0
		quiet(m)
		return m.mood == Breach.Mood.TURN, 200.0)
	check(m.is_foe(0, face) and absf(b.pose(m.arena.time).origin.z - Vault.DOCKED.z) < 2.0, "while it turns its face can be hurt")
	until(m, func() -> bool: return false, 3.0)
	check(m.vault.turned(m.arena.time) > 0.3, "and the lock turns with it: %.2f rad" % m.vault.turned(m.arena.time))
	var hits := 0
	while m.mood == Breach.Mood.TURN and hits < 400:
		strike(m, 0, face)
		hits += 1
	check(m.mood == Breach.Mood.BACK and m.clunks == 1, "enough hits there throw it out: %d" % hits)
	until(m, func() -> bool: return m.mood != Breach.Mood.BACK)
	for n in 5:
		while m.tooth(n).is_alive():
			strike(m, 0, m.first_part() + 5 + n)
	check(m.teeth_left() == 0 and m.is_foe(0, face) and b.solids.pieces.size() == 4, "without teeth its face is open")
	var hurt := 0
	b.course.clear()
	b.course.add(Course.Leg.new())
	b.course.legs[0].p0 = Vector3(0, 1100, 0) # clear of everything else
	b.course.legs[0].p1 = b.course.legs[0].p0
	b.forget()
	m.mood = Breach.Mood.ROAM
	m.mood_left = 5.0
	b.course.legs[-1].t1 = m.arena.time + 50.0
	m.step(DT)
	m.step(DT)
	for side: float in [-1.0, 1.0]:
		for off: Vector2 in [Vector2.ZERO, Vector2(150, 0), Vector2(0, -170)]:
			var pose := b.pose(m.arena.time)
			m.mood_left = 5.0
			b.course.legs[-1].t1 = m.arena.time + 50.0
			var had := m.giant_face().hull
			m.shots.clear()
			shot_at(m, 0, pose * (b.bow + Vector3(0, off.y, off.x)), pose * (b.bow + Vector3(side * 300.0, off.y, off.x)))
			for n in 30: m.step(DT)
			hurt += int(m.giant_face().hull < had)
	check(hurt == 6, "wherever it is hit: %d of 6" % hurt)
	for n in 1000:
		if m.act == Breach.Act.GIANT:
			strike(m, 0, face)
	check(m.act == Breach.Act.SACRIFICE and m.giant_face().hull > 1.0, "but it will not break: %.0f%% left" % (100.0 * m.giant_face().hull / m.giant_face().stats.hull))


func to_sacrifice(m: Breach) -> void:
	to_giant(m)
	for n in 5:
		m.tooth(n).hull = 0.0
		m.vault.giant.lose_tooth(n)
	m.giant_face().hull = m.giant_face().stats.hull * Breach.LAST
	m._refuse()


func _sacrifice() -> void:
	# Two players: one goes, the other finishes it
	var m := make(2)
	to_sacrifice(m)
	until(m, func() -> bool:
		for i in 2: put(m, i, Vector3(i * 60, 0, 2050))
		return m.mood == Breach.Mood.STUCK)
	var face := m.fighters.size() - 1
	var hull := m.giant_face().hull
	strike(m, 0, face)
	check(not m.is_foe(0, face) and m.held_at == INF, "nothing hurts it while it turns the lock for good")
	put(m, 1, Vault.AIRLOCK + Vector3(5, 0, 10))
	m.step(DT)
	check(m.volunteer == 1 and not m.fighters[1].is_alive() and events_of(m, "leave").size() == 1, "whoever flies into the airlock leaves the ship")
	var lives := m.lives
	until(m, func() -> bool:
		put(m, 0, Vector3(0, 0, 2050))
		return m.is_held(), 10.0)
	check(m.is_foe(0, face), "the lock is held, so its face is open")
	for n in 400: strike(m, 0, face)
	check(m.giant_face().hull >= 1.0 and m.act == Breach.Act.SACRIFICE, "it hangs on as long as they do")
	var near := [0]
	until(m, func() -> bool:
		put(m, 0, Vector3(0, 0, 2050))
		if m.arena.time > m.held_at + Breach.HOLDS - 0.5 and near[0] == 0:
			for s in m.vault.shoals:
				s.settle(m.arena.time, DT)
				for k in s.count:
					near[0] += int(s.is_whole(k) and s.places[k].distance_to(Vault.LATCH) < 130.0)
		return m.gone, 30.0)
	check(m.gone and near[0] > 60, "then the keys get them: %d of them there" % near[0])
	check(m.lives > lives and m.phase == Duel.Phase.FIGHT, "the others go on, with a ship more")
	strike(m, 0, face)
	strike(m, 0, face)
	check(m.act == Breach.Act.DONE and m.score[0] == 1 and m.story(true) == "P1 STAYED BEHIND", "and break it: %s" % m.story(true))
	# Alone: nobody is left, but the lock is held
	m = make()
	to_sacrifice(m)
	until(m, func() -> bool:
		put(m, 0, Vector3(0, 0, 2050))
		return m.mood == Breach.Mood.STUCK)
	put(m, 0, Vault.AIRLOCK)
	until(m, func() -> bool: return m.act == Breach.Act.DONE, 40.0)
	check(m.score[0] == 1, "alone it can be won that way too")
	# Alone and staying in the ship: one of the old crew goes
	m = make()
	to_sacrifice(m)
	until(m, func() -> bool:
		put(m, 0, Vector3(0, 0, 2050))
		return m.held_at < INF, 90.0)
	check(m.crewed and m.volunteer == -1, "if nobody goes, the engineer does, after %.0f s" % m._act_time)
	# A wingman
	m = make(1, 2)
	to_sacrifice(m)
	var ais := {1: AiLocksmith.new("pilot", 1), 2: AiLocksmith.new("pilot", 2)}
	until(m, func() -> bool:
		put(m, 0, Vector3(0, 0, 2050))
		for i: int in ais:
			m.fighters[i].hull = maxf(m.fighters[i].hull, 50.0) if m.held_at == INF else m.fighters[i].hull
			if m.fighters[i].is_alive(): m.fighters[i].input = ais[i].think(m, i, DT)
		return m.held_at < INF, 90.0)
	check(m.volunteer in [1, 2], "or else a wingman: P%d after %.0f s" % [m.volunteer, m._act_time])


## The host's news and states make the same world elsewhere.
func _copies() -> void:
	var host := make(4, 0, "hard", 4)
	var guest := make(4, 0, "hard", 4)
	guest.predicting = 1
	var largest := 0
	var worst := 0.0
	var tears := 0
	var heard: Array[int] = []
	heard.resize(host.fighters.size())
	host.lives = 60
	var bots := {}
	for i in 4: bots[i] = AiLocksmith.new("pilot", i + 3)
	for n in 60 * 200:
		for i in 4:
			if host.fighters[i].is_alive(): host.fighters[i].input = bots[i].think(host, i, DT)
		host.step(DT)
		if n == 60 * 25: host._enter(Breach.Act.KEY); host.pours_left = 0; host.mood_left = 0.0
		if n == 60 * 60: host.key_face().hull = 0.0; host._hurt_key(0)
		if n == 60 * 110:
			for k in 5:
				host.tooth(k).hull = 0.0
				host._lose_tooth(k, 0)
		if n == 60 * 115: host.giant_face().hull = 500.0; host._refuse()
		guest.predict(DT)
		for e in host.events:
			if Mission.is_news(e):
				var sent: Dictionary = bytes_to_var(var_to_bytes(e))
				if not guest.makes_sense(sent):
					check(false, "news that makes no sense: %s" % str(e).left(200))
				guest.hear(sent)
			elif e.type == "respawn":
				guest.bring_back(e.who, e.at, e.turn, e.life)
		if n % 2 == 0:
			var b := StreamPeerBuffer.new()
			Wire.put_state(b, host, heard)
			largest = maxi(largest, b.data_array.size() + 5)
			b.seek(0)
			Wire.get_state(b, guest)
		if n % 30 == 0:
			for pair: Array in [[host.vault.key, guest.vault.key], [host.vault.giant, guest.vault.giant]]:
				worst = maxf(worst, pair[0].pose(host.arena.time).origin.distance_to(pair[1].pose(host.arena.time).origin))
			for k in 4:
				var a := host.vault.shoals[k]
				var c := guest.vault.shoals[k]
				if a.whole != c.whole: tears += 1
				elif a.whole != 0: worst = maxf(worst, a.place(3, host.arena.time).distance_to(c.place(3, host.arena.time)))
	check(worst < 0.5, "a copy has everything in the same place: %.3f m off, %d looks with other keys" % [worst, tears])
	check(host.act == guest.act and host.volunteer == guest.volunteer and host.clunks == guest.clunks and host.arena.rocks.size() == guest.arena.rocks.size(), "and tells the same story: act %d" % host.act)
	check(largest < 1390, "the largest packet has %d bytes" % largest)
	var fighter := {"id": 1, "team": 0, "name": "A", "ship": "skua", "guns": ["pulse", "pulse", "pulse"], "skin": "arctic"}
	check(Net.check_spec({"seed": 1, "mode": "mission", "map": "jupiter", "wins": 1, "level": "easy", "fill": "empty", "fighters": [fighter]}), "a lobby can start it")


func _bots(level: String, players: int, wingmen: int, skill: String, seed_value: int) -> void:
	seed(seed_value)
	var m := make(players, wingmen, level, seed_value)
	var ais := {}
	for i in m.pilots:
		ais[i] = AiLocksmith.new(skill if i < players else "pilot", seed_value * 10 + i)
	var began := Time.get_ticks_msec()
	var steps := 0
	var deaths := {"keyed": 0, "keys": 0, "crash": 0, "shot": 0}
	var acts := []
	var loud := OS.has_environment("LOUD")
	if OS.has_environment("GIANT"): # skips the first acts
		to_giant(m)
		if OS.get_environment("GIANT") == "bare":
			for n in 5:
				m.tooth(n).hull = 0.0
				m._lose_tooth(n, 0)
	var counts := {}
	while m.phase != Duel.Phase.FINISHED and m.clock < float(OS.get_environment("MOST") if OS.has_environment("MOST") else "1500"):
		for i: int in ais:
			if m.fighters[i].is_alive():
				m.fighters[i].input = ais[i].think(m, i, DT)
		m.step(DT)
		steps += 1
		if loud and steps % 300 == 0:
			var f := m.fighters[0]
			print("%5.0f s act %d mood %d (%.0f) keys %d hull %.2f | P0 hull %.0f at %s target %d at %.0f m, lock %s fire %s" % [m.clock, m.act, m.mood, m.mood_left, m.keys_left(), m.hull / m.hull_full, f.hull, f.flight.position.round(), f.target, f.flight.position.distance_to(m.fighters[maxi(f.target, 0)].flight.position), f.has_lock(), f.input.fire])
		for e in m.events:
			match e.type:
				"act": acts.append("%d@%.0f(%d)" % [e.act, m.clock, m.lives])
				"respawn":
					if m.fighters[e.who].kind == Fighter.ALIEN:
						ais[e.who] = AiPilot.new(m.skill_of_alien(), randi())
				"destroyed":
					if e.who < m.pilots:
						var how := "keyed" if e.has("keyed") else "keys" if e.has("keys") else "crash" if e.by < 0 else "shot"
						deaths[how] += 1
						if loud: print("%5.0f s  P%d lost: %s, mood %d" % [m.clock, e.who, how, m.mood])
				"gnaw", "clunk", "thrown", "jam", "tooth": counts[e.type] = counts.get(e.type, 0) + 1
	print("%s %dx%s+%d seed %d: %s after %.0f s, lives %d, %s, %s, lost %s, volunteer %d, %.2f ms a step" % [level, players, skill, wingmen, seed_value, "WON" if m.score[0] else "LOST", m.clock, m.lives, " ".join(acts), counts, deaths, m.volunteer, (Time.get_ticks_msec() - began) / float(steps)])
