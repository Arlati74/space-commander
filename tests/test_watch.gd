extends "res://tests/test_lobby.gd"
## Player cards in the lobby and spectators, by controller and mouse.
## godot --path . -s tests/test_watch.gd -- PICTURE_FOLDER   (needs a display)


func fresh(name: String) -> Net:
	var n := Net.new()
	root.add_child(n)
	n.join("127.0.0.1", main.net.lobby.port, {"name": name, "ship": "skua", "guns": ["pulse", "pulse"], "skin": "magma"})
	await until(func() -> bool: return n.in_lobby())
	await frames(4)
	return n


func goto(key: String) -> void:
	main.menu._find_key(key).grab_focus()
	await frames(2)


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	main.settings.path = "user://test_watch.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_watch.cfg"))
	main.settings.fullscreen = false
	main.settings.launch_scene = false
	main.settings.username = "Nova"
	root.add_child(main)
	await frames(6)
	await pad(JOY_BUTTON_DPAD_DOWN)
	main.menu.create_lobby()
	await frames(4)
	var net: Net = main.net
	var rex := await fresh("Rex")
	var zoe := await fresh("Zoe")
	check(zoe.watching() and net.players().size() == 2, "who finds a 1v1 full may watch")
	await save("w_lobby")

	# Getting there with a controller
	await goto("size")
	await pad(JOY_BUTTON_LEFT_SHOULDER)
	check(at() == "player 1", "LB goes round from the settings to the players: %s" % at())
	await pad(JOY_BUTTON_DPAD_RIGHT)
	check(at() == "player %d" % rex.my_id, "right is the other team: %s" % at())
	await pad(JOY_BUTTON_DPAD_UP)
	check(at() == "player %d" % zoe.my_id, "up the spectators: %s" % at())
	await pad(JOY_BUTTON_DPAD_DOWN)
	check(at() == "player 1", "down the players again: %s" % at())
	await pad(JOY_BUTTON_DPAD_DOWN)
	check(at() == "mode", "and then the settings: %s" % at())
	await pad(JOY_BUTTON_DPAD_UP)
	check(at().begins_with("player"), "up goes back to the players: %s" % at())
	await pad(JOY_BUTTON_LEFT_SHOULDER)
	check(at() == "start", "LB goes to the buttons: %s" % at())
	await pad(JOY_BUTTON_LEFT_SHOULDER)
	await pad(JOY_BUTTON_LEFT_SHOULDER)
	check(at() == "mode", "LB twice to the settings: %s" % at())

	# Moving
	await goto("player %d" % rex.my_id)
	await pad(JOY_BUTTON_A)
	await frames(3)
	check(main.menu.page == "player" and at() == "side", "A opens what can be done with a player: %s" % at())
	await save("w_player")
	await pad(JOY_BUTTON_A)
	await frames(4)
	check(main.menu.page == "lobby" and rex.me().team == 0 and net.me().team == 1, "in a 1v1 a switch trades places")
	check(at() == "player %d" % rex.my_id, "and the highlight stays with the player: %s" % at())
	await pad(JOY_BUTTON_A)
	await pad(JOY_BUTTON_DPAD_DOWN)
	check(at() == "watch", "below it is watching: %s" % at())
	await pad(JOY_BUTTON_A)
	await until(func() -> bool: return rex.watching())
	check(rex.watching() and net.not_ready() != "", "the host makes someone a spectator")
	await goto("player %d" % zoe.my_id)
	await pad(JOY_BUTTON_A)
	check(at() == "seat", "a spectator can get a seat: %s" % at())
	await pad(JOY_BUTTON_A)
	await until(func() -> bool: return not zoe.watching())
	check(zoe.me().team == 0, "and takes the free one")
	rex.watch(false)
	await create_timer(0.3).timeout
	check(rex.watching(), "but nobody takes a seat that is not there")
	zoe.move(1, 0)
	check(zoe.lobby.members[0].team == 1, "a guest cannot move others")
	zoe.watch(true)
	await until(func() -> bool: return zoe.watching())
	rex.watch(false)
	await until(func() -> bool: return not rex.watching())
	check(zoe.watching() and not rex.watching(), "players choose for themselves too")

	# With the mouse
	await frames(4)
	var card: Button = main.menu._find_key("player %d" % zoe.my_id)
	var spot: Vector2 = root.get_final_transform() * card.get_global_rect().get_center()
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = spot
		e.global_position = spot
		e.pressed = down
		Input.parse_input_event(e)
		await frames(3)
	check(main.menu.page == "player" and main.menu._chosen == zoe.my_id, "a click opens it as well")
	var closed := [""]
	zoe.closed.connect(func(why: String) -> void: closed[0] = why)
	await goto("kick")
	await tap(KEY_ENTER)
	await until(func() -> bool: return closed[0] != "")
	await create_timer(0.5).timeout
	check(closed[0].contains("REMOVED") and not zoe.in_lobby() and net.lobby.members.size() == 2 and main.menu.page == "lobby", "kick sends them out: %s" % closed[0])
	zoe.join("127.0.0.1", net.lobby.port, {"name": "Zoe", "ship": "skua", "guns": ["pulse", "pulse"], "skin": "magma"})
	await until(func() -> bool: return zoe.in_lobby())
	check(zoe.watching(), "they can come back")
	main.menu._chosen = zoe.my_id
	await frames(3)
	main.menu.show_player()
	zoe.leave()
	await until(func() -> bool: return net.lobby.members.size() == 2)
	await frames(4)
	check(main.menu.page == "lobby", "if the player leaves meanwhile, it is back to the lobby")

	# The host watches two others
	var ben := await fresh("Ben")
	net.watch(true)
	ben.watch(false)
	await until(func() -> bool: return not ben.watching())
	await frames(4)
	await save("w_lobby_watching")
	net.configure("wins", 2)
	net.start_match()
	await frames(4)
	check(main.menu.page == "pick" and not net.me().choosing, "a spectator has nothing to choose")
	await save("w_pick")
	var seen := []
	ben.match_started.connect(func(spec: Dictionary) -> void: seen.append(spec))
	for n: Net in [rex, ben]:
		n.update_me({"name": n._me.name, "ship": "condor", "guns": ["pulse"], "skin": "stripes"}, false)
	await until(func() -> bool: return main.session.running)
	await frames(5)
	var session: Session = main.session
	check(session.spectating() and session.duel.fighters.size() == 2 and seen.size() == 1, "the match starts when the players are ready")
	for n: Net in [rex, ben]:
		n.say_ready()
	await until(func() -> bool: return session.duel.phase == Duel.Phase.FIGHT)
	await create_timer(0.5).timeout
	var first := session.watching
	await save("w_duel")
	await pad(JOY_BUTTON_Y)
	check(session.watching != first and session.watching >= 0, "the next-target button shows the other ship: %d, %d" % [first, session.watching])
	session.duel.fighters[1].hull = 0.0
	await until(func() -> bool: return main.menu.page == "pick", 8.0)
	await save("w_break")
	check(main.menu.page == "pick" and main.menu._standing.contains("1 : 0"), "the score between rounds: %s" % main.menu._standing)
	for n: Net in [rex, ben]:
		n.update_me({"name": n._me.name, "ship": "skua", "guns": ["pulse"], "skin": "stripes"}, false)
	await until(func() -> bool: return session.duel.phase == Duel.Phase.FIGHT, 10.0)
	check(session.duel.round_index == 1 and session.watching >= 0 and main.menu.page == "", "the next round is watched too")
	session.duel.fighters[1].hull = 0.0
	await until(func() -> bool: return main.menu.page == "results", 8.0)
	await save("w_results")
	check(main.menu.page == "results" and not net.lobby.playing, "to the end")
	main.menu.back_to_lobby.emit()
	await frames(4)
	check(main.menu.page == "lobby" and net.watching(), "still a spectator in the lobby")

	# AIs alone, in every mode
	for id: Net in [rex, ben]:
		id.leave()
	await until(func() -> bool: return net.lobby.members.size() == 1)
	net.configure("fill", "pilot")
	net.configure("wins", 1)
	for mode: String in ["duel", "brawl", "race", "solo", "chase"]:
		net.configure("mode", mode)
		if Net.racing(mode):
			net.configure("map", "mesa")
		if Net.alone(mode):
			net.configure("size", 2)
		net.start_match()
		await until(func() -> bool: return session.running and session.duel.phase == Duel.Phase.FIGHT, 25.0)
		await create_timer(2.0).timeout
		check(session.running and session.spectating() and session.watching >= 0 and camera_gap() < 80.0, "AIs are watched in a %s: %.0f m from the ship" % [mode, camera_gap()])
		await save("w_" + mode)
		for f in session.duel.fighters:
			if f.team > 0:
				if session.chase: # there everyone comes back, so the clock ends it
					session.chase.left = 0.0
				elif session.brawl:
					session.brawl.wins = 1
				elif session.race:
					session.race._lose(session.duel.fighters.find(f), "crash")
				else:
					f.hull = 0.0
		await until(func() -> bool: return main.menu.page == "results", 30.0) # slow without a graphics card
		check(main.menu.page == "results", "to its end: %s, score %s, phase %d, hulls %s" % [main.menu.page, session.duel.score, session.duel.phase, session.duel.fighters.map(func(f: Fighter) -> float: return f.hull)])
		await save("w_results_" + mode)
		main.menu.back_to_lobby.emit()
		await frames(4)
	print("%d failed" % failures)
	quit(1 if failures else 0)


func camera_gap() -> float:
	var s: Session = main.session
	return s.camera.position.distance_to(s.places[s.watching].origin)
