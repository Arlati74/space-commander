extends SceneTree
## One copy of the whole game in a networked match, flown by the AI. Start several:
## godot --path . -s tests/play_net.gd -- host NAME SIZE FILL PLAYERS [PICTURE_FOLDER]
## godot --path . -s tests/play_net.gd -- join NAME PORT [PICTURE_FOLDER]
## With CODE_FILE set, the host writes its join code there and guests use it.
## With MODE=race or MODE=solo they race in low flying, and GAP sets the points between them;
## with MODE=chase one flees and the others hunt, for CHASE_SECONDS;
## with MODE=brawl everyone fights everyone, up to KILLS;
## with MODE=mission they fight the Leviathan or the alien carrier, weakened so that it does not take long (DOOMED: they lose);
## with DIVE one team is out after five seconds, so that rounds end soon.
## Whoever finds every seat taken watches.
## tools/net_match.sh runs a set of them.

var main: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var hosting := args[0] == "host"
	var pictures := args[5] if hosting and args.size() > 5 else args[3] if not hosting and args.size() > 3 else ""
	if DisplayServer.get_name() == "headless":
		pictures = ""
	main = load("res://main.tscn").instantiate()
	main.settings.path = "user://net_%s.cfg" % args[1]
	main.settings.username = args[1]
	main.settings.fullscreen = false
	main.settings.ship = ShipStats.IDS[hash(args[1]) % 3]
	main.settings.skins[main.settings.ship] = Skins.PRIZES[main.settings.ship].values()[hash(args[1]) % 2].id
	root.add_child(main)
	await process_frame
	var net: Net = main.net
	var limit := Time.get_ticks_msec() + 170000
	if hosting:
		main.menu.create_lobby()
		net.configure("size", int(args[2]))
		net.configure("fill", args[3])
		net.configure("wins", int(OS.get_environment("WINS")) if OS.has_environment("WINS") else 1)
		if OS.has_environment("MODE"):
			net.configure("mode", OS.get_environment("MODE"))
			net.configure("size", int(args[2])) # a solo race has twice as many seats
		if OS.has_environment("KILLS"):
			net.configure("kills", int(OS.get_environment("KILLS")))
		if OS.has_environment("GAP"):
			net.configure("gap", int(OS.get_environment("GAP")))
		if OS.has_environment("MAP"):
			net.configure("map", OS.get_environment("MAP"))
		if OS.has_environment("CODE_FILE"):
			while net.lobby.code == "":
				await process_frame
			FileAccess.open(OS.get_environment("CODE_FILE"), FileAccess.WRITE).store_string(net.lobby.code)
		while net.lobby.members.size() < int(args[4]) and Time.get_ticks_msec() < limit:
			await process_frame
		if pictures:
			for i in 5:
				await process_frame
			await _save(pictures, "net_lobby")
		for i in 30:
			await process_frame
		net.start_match()
	else:
		await create_timer(1.5).timeout
		var began := Time.get_ticks_msec()
		if OS.has_environment("CODE_FILE"):
			while FileAccess.get_file_as_string(OS.get_environment("CODE_FILE")).length() < Internet.CODE_LENGTH:
				await process_frame
			began = Time.get_ticks_msec()
			main.menu._enter({"code": FileAccess.get_file_as_string(OS.get_environment("CODE_FILE")), "name": "test", "locked": false})
		else:
			main.menu._enter({"ip": "127.0.0.1", "port": int(args[2]), "name": "test", "locked": false})
		while not net.in_lobby():
			await process_frame
			if main.menu.page == "lobbies":
				print("RESULT %s did not get in" % args[1])
				quit(1)
				return
		print("JOINED %s after %.1f s, %s" % [args[1], (Time.get_ticks_msec() - began) / 1000.0,
			"relayed" if net.internet.relayed else "directly to %s" % net._peer.get_peer(1).get_remote_address()])
		if pictures:
			for i in 5:
				await process_frame
			await _save(pictures, "net_lobby_guest")
	while not net.picking():
		await process_frame
	await create_timer(1.0).timeout
	main.menu.set_ready(true)
	var session: Session = main.session
	while session.duel == null:
		await process_frame
	var opened := Time.get_ticks_msec()
	print("SCENE %s %s" % [args[1], session.boarding != null])
	if args[1] in ["Ana", "Cy"]: # these two are in a hurry
		await create_timer(1.0).timeout
		session.skip_boarding()
	if pictures:
		while session.boarding and session.boarding.time < 4.0 and not session.boarding.inside:
			await process_frame
		await _save(pictures, "net_%s_boarding" % args[0])
	while session.duel and session.duel.phase == Duel.Phase.COUNTDOWN:
		await process_frame
	print("FIGHT %s after %.1f s, seated %s" % [args[1], (Time.get_ticks_msec() - opened) / 1000.0, session.boarding == null])
	var ai := AiPilot.new("ace", hash(args[1]))
	var racer := AiChaser.new("pilot", session.land) if session.chase else AiRacer.new("pilot", session.land) if session.race else null
	var wing := Session._wing_ai(session.world.arena.map, "ace")
	if hosting and session.mission:
		for f in session.duel.fighters:
			if f.kind == Fighter.PART and f.hull > 0.0:
				f.hull = 25.0
		session.mission.hull = 900.0
		session.mission.hull_full = 900.0
		for i in session.mission.pilots: # and most of the way is already flown
			session.duel.fighters[i].flight.position += Vector3(0, 60, -1800 if not session.mission is Breach else -300)
		if session.mission is Breach: # from when the giant comes, or it takes too long
			for f in session.duel.fighters:
				if f.kind == Fighter.PART:
					f.stats.hull = 25.0
			session.mission.giant_face().stats.hull = 600.0
			session.mission._enter(Breach.Act.RISE)
			session.mission.mood_left = Breach.RISES + 0.5
		if OS.has_environment("DOOMED"):
			session.mission.lives = 0
			session.mission.level = Missions.levels(session.world.arena.map).hard.merged({"cool": 1.0, "swarm": 9.0}, true)
	if session.mission:
		session.fly = func(duel: Duel, dt: float) -> ShipInput: return wing.think(duel, session.me, dt)
	else:
		session.fly = func(duel: Duel, dt: float) -> ShipInput: return racer.think(session.race, session.me) if racer else ai.think(duel, session.me, dt)
	if hosting and session.chase and OS.has_environment("CHASE_SECONDS"):
		session.chase.left = float(OS.get_environment("CHASE_SECONDS"))
	var slips: Array[float] = []
	var foes: Array[float] = []
	var taken := 0
	var step_time := 0.0
	var steps := 0
	var breaks := 0
	var diving := OS.has_environment("DIVE")
	var dive := 0
	while main.menu.page != "results" and Time.get_ticks_msec() < limit:
		await physics_frame
		if session.duel == null:
			break
		if diving and session.race and session.race.phase == Duel.Phase.FIGHT and not session.spectating() and session.mine().team == 1: # in a solo race this is one player
			dive += 1
			if dive > 60 * 5: # five seconds into every round
				dive = 0
				session.mine().flight.velocity = Vector3(0, -500, 0)
		if diving and hosting and session.race == null and session.duel.phase == Duel.Phase.FIGHT:
			dive += 1
			if dive > 60 * 5:
				dive = 0
				for f in session.duel.fighters:
					f.hull = 0.0 if f.team == 1 else f.hull
		if main.menu.page == "pick" and not main.menu._all_set and net.picking() and not net.watching(): # in another ship every round
			breaks += 1
			main.settings.ship = ShipStats.IDS[(ShipStats.IDS.find(main.settings.ship) + 1) % 3]
			main.menu.set_ready(true)
			print("BREAK %s takes the %s for round %d" % [args[1], main.settings.ship, session.duel.round_index + 2])
		if session.duel.phase == Duel.Phase.FIGHT:
			step_time += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
			steps += 1
			if not hosting:
				slips.append(session._slips[session.me].length())
				if session.race:
					foes.append(session._slips[0].length())
				elif session.mine().target >= 0:
					foes.append(session._slips[session.mine().target].length())
			if pictures and taken < 3 and session.duel.clock > 3.0 + taken * 5.0:
				await _save(pictures, "net_%s_%d" % [args[0], taken])
				taken += 1
	if session.duel == null or main.menu.page != "results":
		print("RESULT %s did not finish: %s" % [args[1], main.menu.page])
		quit(1)
		return
	if pictures:
		await process_frame
		await process_frame
		await _save(pictures, "net_results_" + args[0])
	slips.sort()
	foes.sort()
	var d := session.duel
	print("RESULT %s score %s clock %.1f ping %d ms, queue %.0f ms, own slip median %.3f p95 %.3f max %.2f, target slip median %.3f p95 %.2f, step %.2f ms, totals %s" % [
		args[1], d.score, d.clock, roundi(net.ping * 1000), net.ahead() * 1000.0,
		slips[slips.size() / 2] if slips else 0.0, slips[int(slips.size() * 0.95)] if slips else 0.0, slips[-1] if slips else 0.0,
		foes[foes.size() / 2] if foes else 0.0, foes[int(foes.size() * 0.95)] if foes else 0.0, step_time / maxf(steps, 1) * 1000.0, hash(str(Net.totals(d)))])
	if session.spectating():
		print("WATCHED %s, %.0f m from %s" % [args[1], session.camera.position.distance_to(session.places[session.eye()].origin), session.mine().title])
	print("SHIPS %s %s after %d breaks" % [args[1], d.fighters.map(func(f: Fighter) -> String: return f.stats.id), breaks])
	if session.mission:
		var m := session.mission
		var how := "act %d notches %d teeth %d volunteer %d rocks %d" % [m.act, m.clunks, m.teeth_left(), m.volunteer, m.arena.rocks.size()] if m is Breach else "sores %d heart %.0f bends %d rocks %d" % [m.sores_left(), m.heart().hull, m.beast.bends.size(), m.arena.rocks.size()] if m is Hunt else "generators %d broken %s" % [m.generators_left(), range(5).filter(func(i: int) -> bool: return not m.carrier.is_whole(i))]
		print("MISSION %s won %s hull %.0f %s lives %d wave %d, kills %s deaths %s, biggest packet %d" % [args[1], d.score[0] == 1, m.hull, how, m.lives, m.wave,
			d.fighters.slice(0, m.pilots).map(func(f: Fighter) -> int: return f.kills), d.fighters.slice(0, m.pilots).map(func(f: Fighter) -> int: return f.deaths), net.biggest])
	if session.brawl:
		print("BRAWL %s deaths %s" % [args[1], d.fighters.map(func(f: Fighter) -> int: return f.deaths)])
	if session.chase:
		print("CHASE %s time %s longest %s takedowns %s lost %s" % [args[1], session.chase.total, session.chase.best, d.fighters.map(func(f: Fighter) -> int: return f.kills), session.chase.crashes])
		racer.stop()
	elif session.race:
		print("RACE %s points %s best %s crashes %s left behind %s" % [args[1], session.race.total, session.race.best, session.race.crashes, session.race.dropped])
		racer.stop()
	if hosting:
		await create_timer(3.0).timeout
	main.menu.back_to_lobby.emit()
	await create_timer(0.5).timeout
	print("BACK %s %s %d" % [args[1], main.menu.page, net.lobby.get("members", []).size()])
	await create_timer(1.0 if not hosting else 2.0).timeout
	quit()


func _save(folder: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))
