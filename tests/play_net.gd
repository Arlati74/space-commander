extends SceneTree
## One copy of the whole game in a networked match, flown by the AI. Start several:
## godot --path . -s tests/play_net.gd -- host NAME SIZE FILL PLAYERS [PICTURE_FOLDER]
## godot --path . -s tests/play_net.gd -- join NAME PORT [PICTURE_FOLDER]
## tools/net_match.sh runs a set of them.

var main: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var hosting := args[0] == "host"
	var pictures := args[5] if hosting and args.size() > 5 else args[3] if not hosting and args.size() > 3 else ""
	main = load("res://main.tscn").instantiate()
	main.settings.path = "user://net_%s.cfg" % args[1]
	main.settings.username = args[1]
	main.settings.fullscreen = false
	main.settings.ship = ShipStats.IDS[hash(args[1]) % 3]
	main.settings.skins[main.settings.ship] = Skins.BY_SHIP[main.settings.ship][1 + hash(args[1]) % 5].id
	root.add_child(main)
	await process_frame
	var net: Net = main.net
	var limit := Time.get_ticks_msec() + 100000
	if hosting:
		main.menu.create_lobby()
		net.configure("size", int(args[2]))
		net.configure("fill", args[3])
		net.configure("wins", 1)
		if OS.has_environment("MAP"):
			net.configure("map", OS.get_environment("MAP"))
		while net.lobby.members.size() < int(args[4]):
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
		main.menu._enter({"ip": "127.0.0.1", "port": int(args[2]), "name": "test", "locked": false})
		while not net.in_lobby():
			await process_frame
		if pictures:
			for i in 5:
				await process_frame
			await _save(pictures, "net_lobby_guest")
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
	session.fly = func(duel: Duel, dt: float) -> ShipInput: return ai.think(duel, session.me, dt)
	var slips: Array[float] = []
	var foes: Array[float] = []
	var taken := 0
	var step_time := 0.0
	var steps := 0
	while main.menu.page != "results" and Time.get_ticks_msec() < limit:
		await physics_frame
		if session.duel == null:
			break
		if session.duel.phase == Duel.Phase.FIGHT:
			step_time += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
			steps += 1
			if not hosting:
				slips.append(session._slips[session.me].length())
				if session.mine().target >= 0:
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
