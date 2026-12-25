extends SceneTree
## The mission against the alien carrier: what is where on it, the bubble, generators, railgun,
## waves, spare ships, how it breaks apart, two copies, and AIs who fly it.
## godot --headless --path . -s tests/test_mission.gd      (add `-- bots LEVEL PLAYERS WINGMEN SKILL SEED` for one
## match of AIs, or `-- menus` to start it from the title page and in a lobby, with a controller)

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


func make(players := 1, wingmen := 0, level := "normal", seed_value := 1) -> Siege:
	var humans: Array[int] = []
	humans.assign(range(players))
	return Siege.new(Arena.new("carrier"), pilots(players + wingmen), humans, level, seed_value)


func until_go(m: Siege) -> void:
	for n in 400:
		m.step(DT)
		if m.phase == Duel.Phase.FIGHT:
			return


func events_of(m: Siege, type: String) -> Array:
	return m.events.filter(func(e: Dictionary) -> bool: return e.type == type)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args and args[0] == "bots":
		_bots(args[1], int(args[2]), int(args[3]), args[4], int(args[5]))
		quit()
		return
	if args and args[0] == "menus":
		await _menus()
		print("%d failures" % failures)
		quit(1 if failures else 0)
		return
	_places()
	_shield()
	_railgun()
	_squad()
	_copies()
	_talk()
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


func break_shield(m: Siege) -> void:
	for n in 6:
		var i := m.pilots + m.slots + n
		m.fighters[i].hull = 1.0
		strike(m, 0, i)


## One hit by `who` on a ship or a part of the carrier.
func strike(m: Siege, who: int, target: int) -> void:
	var shot := Duel.Shot.new()
	shot.owner = who
	shot.gun = "pulse"
	shot.position = m.fighters[target].flight.position
	shot.velocity = Vector3.FORWARD * 900.0
	m._land(shot, target)


func _shield() -> void:
	var m := make()
	until_go(m)
	check(m.fighters[0].flight.velocity.length() > 100.0, "pilots are launched out of their bay")
	check(m.shield_up and m.generators_left() == 6, "it starts with its shield and six generators")
	# Fire at it from outside, with a clear line
	var me := m.fighters[0]
	var outside := Carrier.PLACE + Vector3(0, 700, 0)
	me.flight.position = outside
	me.flight.rotation = Basis.looking_at(Vector3.DOWN, Vector3.FORWARD).get_rotation_quaternion()
	var rippled := 0
	var harmed := 0
	var shooting := ShipInput.new()
	shooting.fire = true
	for n in 60:
		me.input = shooting
		me.flight.position = outside
		me.flight.velocity = Vector3.ZERO
		m.step(DT)
		rippled += events_of(m, "ripple").size()
		harmed += events_of(m, "hull").size() + events_of(m, "hit").size()
	check(rippled > 3 and harmed == 0, "the bubble stops shots from outside (%d)" % rippled)
	check(m.hull == m.hull_full, "and the hull is unharmed")
	var before := m.wave
	break_shield(m)
	check(not m.shield_up and events_of(m, "shield_down").size() == 1, "the shield falls with the last generator")
	check(m.wave > before, "and that brings more fighters")
	rippled = 0
	harmed = 0
	for n in 90:
		me.input = shooting
		me.flight.position = outside
		me.flight.velocity = Vector3.ZERO
		me.flight.rotation = Basis.looking_at(m.carrier.pose(m.arena.time).origin - outside, Vector3.FORWARD).get_rotation_quaternion()
		me.hull = me.stats.hull
		m.step(DT)
		rippled += events_of(m, "ripple").size()
		harmed += events_of(m, "hull").size()
	check(rippled == 0 and harmed > 3 and m.hull < m.hull_full, "now the same shots hurt the hull (%d)" % harmed)
	# Hull down: two stages, then the end
	m.events.clear()
	m._hurt_carrier(m.hull - m.hull_full * 0.6, Carrier.PLACE)
	check(m.stage() == 2 and events_of(m, "section").size() == 1, "a wing comes off at two thirds")
	m._hurt_carrier(m.hull_full * 0.3, Carrier.PLACE)
	check(m.stage() == 3 and events_of(m, "section").size() == 3, "the other wing and the tower at one third")
	m._hurt_carrier(m.hull_full, Carrier.PLACE)
	check(m.score[0] == 1 and m.score[1] == 0 and m.phase == Duel.Phase.ROUND_OVER, "without a hull it is lost")
	var ended := false
	for n in 900:
		m.step(DT)
		ended = ended or not events_of(m, "finished").is_empty()
	check(ended and m.aliens_alive() == 0 and m.fighters[0].is_alive(), "its fighters burn out and the mission is over")


func _railgun() -> void:
	for dodge in [false, true]:
		var m := make()
		until_go(m)
		var me := m.fighters[0]
		var hit := false
		var warned := 0.0
		for n in 60 * 14:
			for i in range(m.pilots, m.pilots + m.slots): # only the gun, please
				m.fighters[i].hull = 0.0
			var bow := m.carrier.pose(m.arena.time)
			me.input = ShipInput.new()
			me.flight.velocity = Vector3.ZERO if not dodge or m.rail != Siege.Rail.LOCKED else Vector3.RIGHT * 150.0
			if m.rail != Siege.Rail.LOCKED:
				me.flight.position = bow * (Carrier.MUZZLE + Vector3(0, 0, -900))
			warned += DT if m.rail != Siege.Rail.COOLING else 0.0
			m.step(DT)
			if events_of(m, "rail_fire"):
				hit = not me.is_alive()
				break
		check(hit != dodge, "the railgun %s" % ("misses whoever breaks away" if dodge else "kills whoever stays put, in one hit"))
		check(warned > m.level.charge - 0.1, "after %.1f s of warning" % warned)


func _squad() -> void:
	var m := make(2, 1)
	until_go(m)
	check(m.lives == Siege.LEVELS_OF.normal.lives + Mission.EXTRA_LIVES, "two players have %d spare ships" % m.lives)
	var spare := m.lives
	m.fighters[2].hull = 0.0
	m._destroyed(2, -1)
	check(m.lives == spare, "a wingman costs none")
	m.fighters[0].hull = 0.0
	m._destroyed(0, m.pilots)
	check(m.lives == spare - 1 and not m.events[-1].last, "a player costs one")
	var back := -1.0
	for n in 60 * 6:
		m.step(DT)
		m.fighters[1].hull = 100.0
		if events_of(m, "respawn").any(func(e: Dictionary) -> bool: return e.who == 0):
			back = n * DT
			break
	check(absf(back - Mission.AWAY) < 0.2 and m.fighters[0].flight.position.distance_to(Carrier.HOME) < 250.0, "and is back at the home carrier after %.1f s" % back)
	m.lives = 0
	m.fighters[0].hull = 0.0
	m._destroyed(0, -1)
	check(m.events[-1].last, "without spare ships that was the last one")
	m.step(DT)
	check(m.phase == Duel.Phase.FIGHT, "the other player flies on")
	m.fighters[1].hull = 0.0
	m._destroyed(1, -1)
	m.step(DT)
	check(m.phase == Duel.Phase.ROUND_OVER and m.score[1] == 1, "with everyone gone the mission has failed")
	m = make(2)
	until_go(m)
	m.remove(1)
	check(m.phase == Duel.Phase.FIGHT, "a player who leaves does not end it")
	m.remove(0)
	check(m.phase == Duel.Phase.FINISHED, "but the last one does")
	check(range(m.pilots, m.pilots + m.slots).all(func(i: int) -> bool: return not m.is_foe(i, m.pilots + m.slots)), "aliens do not shoot their own carrier")


## A host's match and a guest's, over the packets.
func _copies() -> void:
	var host := make(2, 1, "normal", 3)
	var guest := make(2, 1, "normal", 3)
	guest.predicting = 1
	until_go(host)
	var biggest := 0
	var worst := 0.0
	host.fighters[host.pilots + host.slots].hull = 0.0
	for n in 60 * 20:
		host.fighters[0].hull = 100.0
		if n == 600:
			host.shield_up = false
			host._lose_section(Carrier.PORT, Siege.DRIFT)
		host.step(DT)
		for e in events_of(host, "respawn"):
			guest.bring_back(e.who, e.at, e.turn, e.life)
		for e in events_of(host, "destroyed"):
			guest.fighters[e.who].hull = 0.0
			guest.fighters[e.who].fallen = true
		guest.predict(DT)
		if n % 2 == 0:
			var b := StreamPeerBuffer.new()
			var heard: Array[int] = []
			heard.resize(host.fighters.size())
			Wire.put_state(b, host, heard)
			biggest = maxi(biggest, b.get_size())
			for i in host.pilots + host.slots:
				if host.fighters[i].is_alive() and guest.fighters[i].is_alive():
					worst = maxf(worst, host.fighters[i].flight.position.distance_to(guest.fighters[i].flight.position))
			b.seek(0)
			Wire.get_state(b, guest)
	check(biggest < 1300, "the biggest packet has %d bytes" % biggest)
	check(worst < 6.0, "nobody is more than %.1f m off in a copy" % worst)
	check(guest.wave == host.wave and guest.lives == host.lives and not guest.shield_up and guest.generators_left() == 5, "it knows how things stand")
	check(guest.carrier.pose(guest.arena.time).is_equal_approx(host.carrier.pose(host.arena.time)) and not guest.carrier.is_whole(Carrier.PORT), "and how the carrier lies, and what is left of it")


func _talk() -> void:
	var m := make()
	for e: Dictionary in [{"type": "section", "index": 9}, {"type": "section"}, {"type": "rail_fire", "from": Vector3.ZERO}, {"type": "generator", "who": 0, "by": 0, "left": 1}, {"type": "wave", "index": "x"}]:
		check(not m.makes_sense(e), "nonsense is ignored: %s" % e)
	var fighter := {"id": 1, "team": 0, "name": "A", "ship": "kestrel", "guns": ["pulse"], "skin": "arctic"}
	var spec := {"seed": 1, "mode": "mission", "map": "carrier", "wins": 1, "level": "easy", "fill": "empty", "fighters": [fighter]}
	check(Net.check_spec(spec), "a mission can start with one pilot")
	for wrong: Dictionary in [{"level": "silly"}, {"map": "relay"}, {"fighters": []}, {"fighters": [fighter, fighter, fighter, fighter, fighter]}, {"mode": "duel"}]:
		check(not Net.check_spec(spec.merged(wrong, true)), "but not with %s" % [wrong.keys()])


func pad(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = down
		e.pressure = 1.0 if down else 0.0
		Input.parse_input_event(e)
		await process_frame
		await process_frame


func _menus() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	main.settings.path = "user://test_mission.cfg"
	main.settings.username = "Tester"
	main.settings.fullscreen = false
	main.settings.launch_scene = false
	root.add_child(main)
	for i in 5:
		await process_frame
	var menu: FrontEnd = main.menu
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_A)
	check(menu.page == "ships" and menu._purpose == "mission", "MISSION is the second entry on the title page")
	await pad(JOY_BUTTON_A)
	menu._armed()
	await process_frame
	check(menu.page == "mission", "after ship and guns comes the briefing")
	var level: String = main.settings.level
	var wingmen: int = main.settings.wingmen
	await pad(JOY_BUTTON_DPAD_UP)
	await pad(JOY_BUTTON_DPAD_RIGHT)
	await pad(JOY_BUTTON_DPAD_UP)
	await pad(JOY_BUTTON_DPAD_RIGHT)
	check(main.settings.level != level and main.settings.wingmen != wingmen, "difficulty and wingmen change with the controller")
	await pad(JOY_BUTTON_DPAD_UP)
	var operation: String = main.settings.operation
	await pad(JOY_BUTTON_DPAD_RIGHT)
	check(menu.page == "mission" and main.settings.operation != operation, "and so does the mission itself")
	await pad(JOY_BUTTON_DPAD_UP)
	await pad(JOY_BUTTON_A)
	var session: Session = main.session
	check(session.mission != null and session.mission.pilots == main.settings.wingmen + 1 and session.mission.level == Missions.levels(main.settings.operation)[main.settings.level], "LAUNCH starts it")
	check(main._activity()[0] == "mission", "others see what this pilot is doing")
	for i in 30:
		await physics_frame
	main._leave()
	await process_frame
	check(session.mission == null and menu.page == "title", "and it can be left")
	# In a lobby
	menu.create_lobby()
	var net: Net = main.net
	net.configure("size", 2)
	net.configure("mode", "mission")
	check(menu.page == "lobby" and net.lobby.size == 4 and net.me().team == 0, "a lobby can fly it, with four seats")
	check(net.not_ready() == "", "even with one player")
	net.configure("level", "hard")
	net.lobby.members.append(Net._member(77, main.settings.player().merged({"name": "Other"}), 0))
	net.configure("size", 1)
	check(net.lobby.size == 2, "nobody loses their seat")
	net.configure("size", 3)
	net._switch(77)
	check(net.team(0).size() == 2, "there is no other side to switch to")
	menu.show_player()
	menu._chosen = 77
	menu.show_player()
	check(menu.page == "player" and menu._find_key("side") == null, "nor a button for it")
	net.configure("mode", "duel")
	check(net.lobby.size == 2 and net.team(0).size() == 1 and net.team(1).size() == 1, "back in a duel both sides are even")
	net.configure("mode", "mission")
	for id in range(100, 107):
		net.lobby.members.append(Net._member(id, main.settings.player(), Net.WATCHER if id > 103 else 0))
	net.configure("fill", "empty")
	check(net.players().size() == 4 and net.team(Net.WATCHER).size() == 5, "whoever is too many watches")
	check(not "mission" in net.modes(), "a full lobby is not offered the mission")
	net.lobby.members = net.lobby.members.slice(0, 1)
	net.start_match()
	for i in 5:
		await process_frame
	menu.set_ready(true)
	for i in 10:
		await process_frame
	check(session.mission != null and session.online and session.mission.level.name == "HARD" and session.mission.humans.size() == 1, "and it starts")
	main.queue_free()
	await process_frame


func _bots(level: String, players: int, wingmen: int, skill: String, seed_value: int) -> void:
	seed(seed_value)
	var m := make(players, wingmen, level, seed_value)
	var ais := {}
	for i in m.pilots:
		ais[i] = AiWing.new(skill if i < players else "pilot", seed_value * 10 + i)
	var shown := Time.get_ticks_msec()
	var steps := 0
	var deaths := {"rail": 0, "crash": 0, "shot": 0}
	var fired := 0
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
				"rail_fire":
					fired += 1
					if m.humans.size() < 2: print("%5.0f s  rail fires, pilot %.0f m from the line, %.0f m out, inside %s" % [m.clock, Geometry3D.get_closest_point_to_segment(m.fighters[0].flight.position, e.from, e.to).distance_to(m.fighters[0].flight.position), m.fighters[0].flight.position.distance_to(e.from), m.is_inside(0)])
				"generator": print("%5.0f s  generator down, %d left, lives %d wave %d" % [m.clock, e.left, m.lives, m.wave])
				"section": print("%5.0f s  section %d off, lives %d wave %d" % [m.clock, e.index, m.lives, m.wave])
				"shield_down", "carrier_lost": print("%5.0f s  %s" % [m.clock, e.type])
	print("%s: %s after %.0f s, wave %d, lives %d, hull %.2f, railgun shots %d, lost %s, aliens %s, %.2f ms a step" % [level, "WON" if m.score[0] else "LOST", m.clock, m.wave, m.lives, m.hull / m.hull_full, fired, deaths, alien_ends, (Time.get_ticks_msec() - shown) / float(steps)])
