extends SceneTree
## The mission against the Leviathan: what is where on it, how it swims, its sores, its hunger,
## the way into its mouth and out again, two copies, and AIs who fly it.
## godot --headless --path . -s tests/test_hunt.gd      (add `-- bots LEVEL PLAYERS WINGMEN SKILL SEED`
## for one match of AIs)

const DT := 1.0 / 60.0

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


func make(players := 1, wingmen := 0, level := "normal", seed_value := 1) -> Hunt:
	var humans: Array[int] = []
	humans.assign(range(players))
	var crew: Array[Fighter] = []
	for i in players + wingmen:
		crew.append(Fighter.new(ShipStats.IDS[(i + 1) % 3], ["pulse"] as Array[String], 0, "P%d" % i))
	return Hunt.new(Arena.new("leviathan"), crew, humans, level, seed_value)


func until_go(m: Mission) -> void:
	for n in 400:
		m.step(DT)
		if m.phase == Duel.Phase.FIGHT:
			return


func events_of(m: Mission, type: String) -> Array:
	return m.events.filter(func(e: Dictionary) -> bool: return e.type == type)


func strike(m: Mission, who: int, target: int) -> void:
	var shot := Duel.Shot.new()
	shot.owner = who
	shot.gun = "pulse"
	shot.position = m.fighters[target].flight.position
	shot.velocity = Vector3.FORWARD * 900.0
	m._land(shot, target)


## Only the beast, please.
func quiet(m: Hunt) -> void:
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
	_places()
	_swimming()
	_sores()
	_hunger()
	_heart()
	_copies()
	_talk()
	print("%d failures" % failures)
	quit(1 if failures else 0)


func _places() -> void:
	var m := make()
	var beast := m.beast
	var bad := []
	for n in 8:
		var at := m.fighters[m.first_part() + n].flight.position
		for limb in beast.limbs:
			var there := limb.pose(m.arena.time).affine_inverse() * at
			for p in limb.solids.pieces:
				if p.gap(there).w < 2.0:
					bad.append([n, beast.limbs.find(limb), p.gap(there).w])
	check(bad.is_empty(), "sores sit on its skin, not in it %s" % [bad])
	bad.clear()
	for pore in Leviathan.PORES:
		var at := beast.frame(pore.x, 0.0) * Leviathan.on_skin(pore.x, pore.y, 20.0)
		for limb in beast.limbs:
			for p in limb.solids.pieces:
				if p.gap(limb.pose(0.0).affine_inverse() * at).w < 7.0:
					bad.append(pore)
	check(bad.is_empty(), "parasites have room to crawl out %s" % [bad])
	# The way in, along the middle, with the jaws open
	beast.jaws.set_to(1.0)
	beast.forget()
	var least := INF
	var at := beast.frame(Leviathan.NECK, 0.0) * Vector3(0, -12, -420)
	for d in range(-400, 440, 20):
		var next := beast.frame(Leviathan.NECK, 0.0) * Vector3(0, -12, d) if d < 0 else beast.frame(Leviathan.NECK + d, 0.0).origin
		for limb in beast.limbs:
			for p in limb.solids.pieces:
				least = minf(least, p.gap(limb.pose(0.0).affine_inverse() * next).w)
		at = next
	check(least > 22.0, "there is room to fly in: %.0f m to every side" % least)
	check(beast.swallows(beast.frame(500.0, 0.0).origin, 0.0) and beast.swallows(beast.frame(730.0, 0.0) * Vector3(70, 0, 30), 0.0) and beast.swallows(beast.frame(250.0, 0.0) * Vector3(0, 0, -120), 0.0), "it knows who is inside")
	check(not beast.swallows(beast.frame(700.0, 0.0) * Vector3(0, 200, 0), 0.0) and not beast.swallows(beast.frame(250.0, 0.0) * Vector3(0, 0, -400), 0.0) and not beast.swallows(beast.frame(250.0, 0.0) * Vector3(150, 0, -100), 0.0), "and who is not")
	print("limbs ", beast.limbs.size(), ", pieces ", beast.limbs.map(func(l: Leviathan.Limb) -> int: return l.solids.pieces.size()).reduce(func(a: int, b: int) -> int: return a + b), ", rocks ", m.arena.rocks.size())


func _swimming() -> void:
	var out := 0.0
	var home := INF
	var fastest := 0.0
	var itself := INF
	var steep := 0.0
	var crushed := 0
	var began := Time.get_ticks_msec()
	var steps := 0
	for seed_value in 3:
		var m := make(1, 0, "normal", seed_value + 1)
		until_go(m)
		var last := Vector3.INF
		for n in 60 * 100:
			quiet(m)
			m.lives = 9
			m.fighters[0].hull = 100.0
			m.fighters[0].guard = 1.0 if n % 1500 < 900 else 0.0 # sometimes it has someone to hunt
			m.fighters[0].flight.position = Vector3(sin(n * 0.0011) * 900.0, 100, cos(n * 0.0007) * 900.0)
			if n == 3000:
				m._thrash()
			m.step(DT)
			steps += 1
			crushed += events_of(m, "crush").size()
			if n % 10 == 0:
				var head := m.beast.frame(0.0, m.arena.time).origin
				out = maxf(out, head.length())
				for d in range(250, 2800, 150):
					var at := m.beast.frame(d, m.arena.time).origin
					home = minf(home, at.distance_to(Carrier.HOME))
					if d > 900:
						itself = minf(itself, at.distance_to(head) - Leviathan.girth(d))
				var tail := m.beast.frame(2700.0, m.arena.time)
				steep = maxf(steep, absf(tail.basis.z.y))
				if last != Vector3.INF:
					fastest = maxf(fastest, tail.origin.distance_to(last) / DT / 10.0)
				last = tail.origin
	check(out < 2150.0, "it stays in the field (%.0f m from the middle at most)" % out)
	check(crushed > 0, "it swims through %d rocks" % crushed)
	check(home > 450.0, "and away from the home carrier (%.0f m)" % home)
	check(itself > 60.0, "it does not swim through itself (%.0f m from its snout to its side)" % itself)
	check(steep < 0.93, "nor straight up (%.2f)" % steep)
	check(fastest < 520.0, "the tail whips with up to %.0f m/s" % fastest)
	print("%.2f ms a step with one pilot" % ((Time.get_ticks_msec() - began) / float(steps)))


func _sores() -> void:
	var m := make()
	until_go(m)
	check(m.sores_left() == 8 and not m.is_foe(0, m.fighters.size() - 1), "it starts with eight sores, and nobody can hurt its heart")
	var me := m.fighters[0]
	var spot := Leviathan.SORES[3]
	var sore := m.first_part() + 3
	var hits := 0
	var burst := false
	var wave := m.wave
	for n in 1200: # stays beside it and shoots
		quiet(m)
		var here := m.beast.frame(spot.x, m.arena.time)
		var out := (here.basis * Leviathan.on_skin(spot.x, spot.y)).normalized()
		me.flight.position = m.fighters[sore].flight.position + out * 160.0
		me.flight.velocity = m.fighters[sore].flight.velocity
		me.flight.rotation = Basis.looking_at(-out, here.basis.z).get_rotation_quaternion()
		me.hull = me.stats.hull
		me.input = ShipInput.new()
		me.input.fire = true
		m.step(DT)
		hits += events_of(m, "hit").size()
		if events_of(m, "burst"):
			burst = true
			break
	check(hits > 5 and burst and m.sores_left() == 7, "a sore bursts after %d hits, %.1f s" % [hits, n_seconds(m)])
	check(m.beast.fury(m.arena.time + 3.0) > 0.5, "and the beast thrashes")
	var harmless := 0
	var before := m.hull
	for n in 120:
		quiet(m)
		var here := m.beast.frame(1300.0, m.arena.time)
		me.flight.position = here * Leviathan.on_skin(1300.0, 0.0, 200.0)
		me.flight.velocity = Vector3.ZERO
		me.flight.rotation = Basis.looking_at(-here.basis.x, Vector3.UP).get_rotation_quaternion()
		me.input = ShipInput.new()
		me.input.fire = true
		m.step(DT)
		harmless += events_of(m, "hide").size()
	check(harmless > 3 and m.hull == before, "its hide stops everything (%d)" % harmless)


func n_seconds(m: Mission) -> float:
	return m.arena.time


func _hunger() -> void:
	for dodge: bool in [false, true]:
		var eaten := 0
		var lunges := 0
		var warned := 0.0
		for seed_value in 6:
			var m := make(1, 0, "normal", seed_value + 10)
			until_go(m)
			var me := m.fighters[0]
			var gone := false
			for n in 60 * 60:
				quiet(m)
				me.hull = me.stats.hull if me.hull > 0.0 else 0.0
				var mouth := m.beast.frame(0.0, m.arena.time)
				if m.mood == Hunt.Mood.PROWL:
					me.flight.position = mouth * Vector3(60, 30, -700)
					me.flight.velocity = Vector3.ZERO
				elif m.mood == Hunt.Mood.STALK:
					warned += DT
				me.input = ShipInput.new()
				if dodge and m.mood != Hunt.Mood.PROWL and m.mood_left < m.level.stalk - 1.2: # a second and a bit to notice, then full speed to the side
					var side := (me.flight.position - mouth.origin).slide(mouth.basis.z).normalized()
					me.flight.velocity = me.flight.velocity.move_toward(side * 230.0, 90.0 * DT)
				m.step(DT)
				if events_of(m, "lunge"):
					lunges += 1
				if not me.is_alive():
					gone = events_of(m, "destroyed").any(func(e: Dictionary) -> bool: return e.has("eaten"))
					break
				if events_of(m, "bite"):
					break
			eaten += int(gone)
		check(eaten <= 1 if dodge else eaten >= 5, "of 6 pilots who %s, it eats %d" % ["break away" if dodge else "stay put", eaten])
		check(lunges >= 5 and warned / 6.0 > 2.0, "after %.1f s of warning" % (warned / 6.0))


func _heart() -> void:
	var m := make(1, 0, "easy")
	until_go(m)
	var me := m.fighters[0]
	for n in 8:
		m.fighters[m.first_part() + n].hull = 1.0
		strike(m, 0, m.first_part() + n)
	check(m.mood == Hunt.Mood.THROES and events_of(m, "gasp").size() == 1, "without its sores it gasps for air")
	var away := func() -> void:
		me.hull = me.stats.hull
		me.flight.position = Vector3(0, 1500, 0)
		me.flight.velocity = Vector3.ZERO
	var opened := 0.0
	for n in 1200:
		quiet(m)
		away.call()
		m.step(DT)
		opened += DT
		if events_of(m, "gape"):
			break
	check(m.mood == Hunt.Mood.GAPE, "and then its jaws drop, after %.1f s" % opened)
	for n in 240:
		quiet(m)
		away.call()
		m.step(DT)
	# From outside
	var veiled := 0
	var heart := m.heart()
	var through := func(d: float) -> void:
		var here := m.beast.frame(d, m.arena.time) if d > 250.0 else m.beast.frame(250.0, m.arena.time) * Transform3D(Basis.IDENTITY, Vector3(0, -12, d - 250.0))
		me.hull = me.stats.hull
		me.flight.position = here.origin
		me.flight.velocity = (here.origin - me.flight.position) / DT
		me.flight.rotation = Basis.looking_at(heart.flight.position - here.origin, Vector3.UP).get_rotation_quaternion()
		me.input = ShipInput.new()
		me.input.fire = true
	for n in 90:
		quiet(m)
		through.call(0.0)
		m.step(DT)
		veiled += events_of(m, "veil").size()
	check(veiled > 2 and heart.hull == heart.stats.hull, "nothing reaches the heart from outside (%d shots stopped)" % veiled)
	# All the way in, by itself
	var bumps := 0
	for d in range(-100, 520, 2):
		quiet(m)
		through.call(float(d))
		m.step(DT)
		bumps += events_of(m, "impact").size()
	check(bumps == 0 and me.is_alive() and m.is_inside(0), "a pilot can fly in without touching anything (%d)" % bumps)
	check(m.is_foe(0, m.fighters.size() - 1) and heart.hull < heart.stats.hull, "and hurt the heart")
	var hull := heart.hull
	var shut := false
	for n in 60 * 60:
		quiet(m)
		m.fighters[-1].hull = hull
		through.call(500.0)
		me.input.fire = false
		m.step(DT)
		if events_of(m, "shut"):
			shut = true
		if not me.is_alive():
			break
	check(shut and not me.is_alive(), "whoever is inside when it shuts is eaten")
	for n in 60 * 20:
		quiet(m)
		m.step(DT)
		if m.mood == Hunt.Mood.GAPE:
			break
	check(m.mood == Hunt.Mood.GAPE and heart.hull == hull, "it opens again, and the heart stays hurt")
	for n in 200:
		m.step(DT)
	me.reset(Transform3D(Basis.IDENTITY, m.beast.frame(500.0, m.arena.time).origin))
	heart.hull = 1.0
	strike(m, 0, m.fighters.size() - 1)
	check(m.phase == Duel.Phase.ROUND_OVER and m.score[0] == 1 and events_of(m, "slain").size() == 1, "without a heart it is dead")
	var ended := false
	for n in 900:
		me.hull = 100.0
		m.step(DT)
		ended = ended or not events_of(m, "finished").is_empty()
	check(ended and m.aliens_alive() == 0, "its parasites die with it, and the mission is over")


func _copies() -> void:
	var host := make(4, 0, "hard", 3)
	var guest := make(4, 0, "hard", 3)
	guest.predicting = 1
	until_go(host)
	var biggest := 0
	var worst := 0.0
	var part := 0.0
	var wait: Array = [] # news takes a while
	for n in 60 * 60:
		for i in 4:
			host.fighters[i].hull = 100.0
		if n > 1500 and n % 200 == 0 and host.sores_left() > 0:
			var i := host.first_part() + 8 - host.sores_left()
			host.fighters[i].hull = 1.0
			strike(host, 0, i)
		if n == 100:
			host.beast.crush(host.arena, 5)
			host.events.append({"type": "crush", "index": 5})
			wait.append(host.events.duplicate(true))
		host.step(DT)
		wait.append(host.events.duplicate(true))
		while wait.size() > 6:
			for e: Dictionary in wait.pop_front():
				if Mission.is_news(e):
					if not guest.makes_sense(e):
						check(false, "sense in %s" % e)
				guest.hear(e)
				if e.type == "respawn":
					guest.bring_back(e.who, e.at, e.turn, e.life)
				elif e.type == "destroyed":
					guest.fighters[e.who].hull = 0.0
					guest.fighters[e.who].fallen = true
		guest.predict(DT)
		if n % 2 == 0:
			var b := StreamPeerBuffer.new()
			var heard: Array[int] = []
			heard.resize(host.fighters.size())
			Wire.put_state(b, host, heard)
			biggest = maxi(biggest, b.get_size())
			if n > 30:
				for d: float in [0.0, 700.0, 1500.0, 2700.0]:
					var off := host.beast.frame(d, host.arena.time).origin.distance_to(guest.beast.frame(d, guest.arena.time).origin)
					if off > worst + 5.0: print("  %d: d %.0f off %.1f, bends %d %d, covered %.1f %.1f, time %.3f %.3f mood %d %d" % [n, d, off, host.beast.bends.size(), guest.beast.bends.size(), host.beast.covered(host.arena.time), guest.beast.covered(guest.arena.time), host.arena.time, guest.arena.time, host.mood, guest.mood])
					worst = maxf(worst, off)
				part = maxf(part, host.fighters[host.first_part() + 2].flight.position.distance_to(guest.fighters[guest.first_part() + 2].flight.position))
			b.seek(0)
			Wire.get_state(b, guest)
	check(biggest < 1390, "the biggest packet has %d bytes" % biggest)
	check(worst < 6.0 and part < 6.0, "the beast is never more than %.2f m off in a copy, its sores %.2f m" % [worst, part])
	check(guest.mood == host.mood and guest.sores_left() == host.sores_left() and guest.arena.rocks.size() == host.arena.rocks.size() and host.arena.rocks.size() < 74, "it knows how things stand: mood %d, %d rocks left" % [guest.mood, guest.arena.rocks.size()])
	guest.place_fighters()
	check(guest.arena.rocks.size() == guest.beast.boulders.size(), "all rocks are back for the next time")


func _talk() -> void:
	var m := make()
	for e: Dictionary in [{"type": "swim"}, {"type": "swim", "n": 3, "bend": Vector2(9, 9)}, {"type": "swim", "n": 3, "bend": Vector2(NAN, 0)}, {"type": "crush", "index": 400}, {"type": "crush"}, {"type": "burst", "who": 0, "by": 0, "left": 1}, {"type": "hunt"}, {"type": "generator", "who": 0, "by": 0, "left": 1}, {"type": "rail_fire"}, {"type": "wave", "index": "x"}]:
		check(not m.makes_sense(e), "nonsense is ignored: %s" % e)
	var fighter := {"id": 1, "team": 0, "name": "A", "ship": "kestrel", "guns": ["pulse"], "skin": "arctic"}
	check(Net.check_spec({"seed": 1, "mode": "mission", "map": "leviathan", "wins": 1, "level": "easy", "fill": "empty", "fighters": [fighter]}), "a lobby can start it")


func _bots(level: String, players: int, wingmen: int, skill: String, seed_value: int) -> void:
	seed(seed_value)
	var m := make(players, wingmen, level, seed_value)
	var ais := {}
	for i in m.pilots:
		ais[i] = AiHunter.new(skill if i < players else "pilot", seed_value * 10 + i)
	var shown := Time.get_ticks_msec()
	var steps := 0
	var deaths := {"eaten": 0, "crash": 0, "shot": 0}
	var alien_ends := {"eaten": 0, "crash": 0, "shot": 0}
	var counts := {"lunge": 0, "bite": 0, "gape": 0, "shut": 0}
	var loud := OS.has_environment("LOUD")
	var gasped := 0.0
	while m.phase != Duel.Phase.FINISHED and m.clock < 1500.0:
		for i: int in ais:
			if m.fighters[i].is_alive():
				m.fighters[i].input = ais[i].think(m, i, DT)
		m.step(DT)
		steps += 1
		if loud and steps % 300 == 0:
			var f := m.fighters[0]
			print("%5.0f s mood %d (%.0f) sores %d heart %.2f | P0 hull %.0f at %.0f m from the head, inside %s, target %d" % [m.clock, m.mood, m.mood_left, m.sores_left(), m.heart().hull / m.heart().stats.hull, f.hull, f.flight.position.distance_to(m.beast.frame(0, m.arena.time).origin), m.is_inside(0), f.target])
		for e in m.events:
			if counts.has(e.type):
				counts[e.type] += 1
			match e.type:
				"respawn":
					if m.fighters[e.who].kind == Fighter.ALIEN:
						ais[e.who] = AiPilot.new(m.skill_of_alien(), randi())
				"destroyed":
					var how := "eaten" if e.has("eaten") else "crash" if e.by < 0 else "shot"
					(alien_ends if m.fighters[e.who].kind == Fighter.ALIEN else deaths)[how] += 1
					if loud and e.who < m.pilots: print("%5.0f s  P%d lost: %s, mood %d" % [m.clock, e.who, how, m.mood])
				"burst": if loud: print("%5.0f s  sore burst, %d left, lives %d wave %d" % [m.clock, e.left, m.lives, m.wave])
				"gasp": gasped = m.clock
	print("%s %dx%s seed %d: %s after %.0f s (sores done at %.0f), wave %d, lives %d, sores %d, heart %.2f, %s, lost %s, parasites %s, %.2f ms a step" % [level, players, skill, seed_value, "WON" if m.score[0] else "LOST", m.clock, gasped, m.wave, m.lives, m.sores_left(), m.heart().hull / m.heart().stats.hull, counts, deaths, alien_ends, (Time.get_ticks_msec() - shown) / float(steps)])
