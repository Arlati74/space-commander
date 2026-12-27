extends SceneTree
## Goes from the title page through a whole duel with real key and mouse
## events, taking pictures on the way. Needs a display (xvfb-run is enough).
## godot --path . -s tests/test_play.gd -- PICTURE_FOLDER

var main: Node
var out := ""
var failures := 0


func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func tap(code: Key) -> void:
	key(code, true)
	await frames(2)
	key(code, false)
	await frames(2)


func frames(n: int) -> void:
	for i in n:
		await process_frame


func ticks(n: int) -> void:
	for i in n:
		await physics_frame


func save(name: String) -> void:
	await frames(2)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	main.settings.path = "user://test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test.cfg"))
	main.settings.fullscreen = false
	main.settings.launch_scene = false
	root.add_child(main)
	await frames(8)
	check(main.menu.page == "ask", "a new player is asked for a name")
	await save("a_name")
	for c: Key in [KEY_N, KEY_O, KEY_V, KEY_A]:
		var typed := InputEventKey.new()
		typed.keycode = c
		typed.unicode = c
		typed.pressed = true
		Input.parse_input_event(typed)
		await frames(2)
	await tap(KEY_ENTER)
	await frames(3)
	check(main.settings.username == "NOVA", "the name is kept: %s" % main.settings.username)
	check(main.menu.page == "presets", "then which controls they know")
	await tap(KEY_DOWN)
	check(main.controls.preset(true) == "elite dangerous" and main.controls.preset(false) == "elite dangerous", "the highlighted controls are shown")
	await save("a_presets")
	await tap(KEY_UP)
	await tap(KEY_ENTER)
	check(main.controls.preset(true) == "standard" and main.controls.preset(false) == "standard", "the first choice is the game's own")
	check(main.menu.page == "title", "then the title page opens")
	await save("a_title")
	await tap(KEY_ENTER)
	check(main.menu.page == "play", "Enter goes to everything there is to fly")
	await save("b_play")
	await tap(KEY_ESCAPE)
	await tap(KEY_DOWN)
	await tap(KEY_ENTER)
	check(main.menu.page == "ships", "the hangar starts with the ships")
	await frames(20)
	await save("b_ship_skua")
	await tap(KEY_DOWN)
	await frames(20)
	await save("c_ship_kestrel")
	await tap(KEY_DOWN)
	await frames(20)
	await save("d_ship_condor")
	await tap(KEY_ENTER)
	check(main.menu.page == "guns" and main.settings.ship == "condor", "picks the Condor")
	for n in 3: # pulse, repeater, cannon, scatter
		await tap(KEY_DOWN)
		for i in n + 1:
			await tap(KEY_RIGHT)
	await save("e_guns")
	check(main.settings.loadout() == (["pulse", "repeater", "cannon", "scatter"] as Array[String]), "fits four different blasters: %s" % [main.settings.loadout()])
	await tap(KEY_ESCAPE)
	check(main.menu.page == "title", "and back to the title")
	main.menu.show_settings(main.menu.show_title)
	await save("g_settings")
	await tap(KEY_E)
	await tap(KEY_E)
	await tap(KEY_E)
	await tap(KEY_DOWN)
	await tap(KEY_RIGHT)
	check(is_equal_approx(main.settings.sensitivity, 1.1), "right raises a setting")
	await tap(KEY_ESCAPE)
	main.menu.show_setup("duel")
	await frames(2)
	await save("f_maps")
	# Click the first map with the mouse
	var spot: Vector2 = main.menu._find_key("map relay").get_global_rect().get_center()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = root.get_final_transform() * spot
	click.global_position = click.position
	for down: bool in [true, false]:
		click = click.duplicate()
		click.pressed = down
		Input.parse_input_event(click)
		await frames(2)
	check(main.menu.page == "pick", "choosing a map asks whether the pilot is ready: %s" % main.menu.page)
	await save("g_ready")
	await tap(KEY_ENTER)
	check(main.session.running and main.hud.visible and main.world.arena.map == "relay", "Enter starts the duel: %s" % main.world.arena.map)
	if not main.session.running:
		quit(1)
		return
	main.session.running = true
	await save("h_countdown")
	key(KEY_W, true)
	while main.session.duel.phase == Duel.Phase.COUNTDOWN:
		await physics_frame
	check(main.session.duel.fighters[0].flight.velocity.length() < 1.0, "ships wait for the countdown")
	await ticks(40)
	check(main.session.duel.fighters[0].flight.velocity.length() > 15.0, "W flies once it starts")
	key(KEY_W, false)
	click = click.duplicate()
	click.pressed = true
	Input.parse_input_event(click)
	await ticks(10)
	check(main.session.duel.fighters[0].shots > 0, "the left mouse button fires")
	click = click.duplicate()
	click.pressed = false
	Input.parse_input_event(click)
	await tap(KEY_ESCAPE)
	check(main.menu.page == "pause" and not main.session.running, "Esc pauses")
	await save("i_pause")
	await tap(KEY_ESCAPE)
	check(main.session.running, "Esc resumes")
	# Let an ace fly the player's ship through the rest of the match.
	var ace := AiPilot.new("ace", 5)
	main.session.fly = func(duel: Duel, dt: float) -> ShipInput: return ace.think(duel, 0, dt)
	Engine.time_scale = 1.0
	var shot_cockpit := false
	var shot_chase := false
	var shot_boom := false
	var started := Time.get_ticks_msec()
	while main.menu.page != "results" and Time.get_ticks_msec() - started < 75000:
		# Skip ahead by stepping the rules several times per drawn frame.
		for n in 6:
			if main.session.running:
				main.session._physics_process(1.0 / 60.0)
		await process_frame
		if main.menu.page == "pick":
			await tap(KEY_R)
		if not main.session.running or main.session.resting:
			continue
		var duel: Duel = main.session.duel
		var gap: float = duel.fighters[0].flight.position.distance_to(duel.fighters[1].flight.position)
		if not shot_cockpit and duel.shots.size() > 5 and gap < 420 and duel.fighters[0].shots > 20 and duel.fighters[0].since_shot < 0.2:
			shot_cockpit = true
			await save("j_fight_cockpit")
			main.settings.cockpit_view = false
			main.session.apply_view()
		elif shot_cockpit and not shot_chase and duel.shots.size() > 5 and gap < 300 and duel.fighters[0].since_shot < 0.2:
			shot_chase = true
			await save("k_fight_chase")
		elif shot_chase and not shot_boom and not duel.fighters[1].is_alive():
			shot_boom = true
			await frames(5)
			await save("l_explosion")
	check(main.menu.page == "results", "the match ends on the results page: %s" % [main.session.duel.score])
	await save("m_results")
	await tap(KEY_ENTER)
	check(main.menu.page == "pick" and not main.session.running and main.stage.visible, "Rematch asks for the ship again")
	await tap(KEY_ENTER)
	check(main.session.running and main.world.arena.map == "relay" and main.session.duel.score == ([0, 0] as Array[int]), "Rematch starts over")
	main._leave()
	main.settings.ship = "skua"
	main.menu.start_practice.emit("wreck", true)
	await ticks(10)
	main.session.duel.fighters[0].flight.velocity = Vector3(0, 0, -120)
	await ticks(30)
	check(main.session.duel.practice and main.session.duel.fighters[0].hull > 0, "free flight starts")
	await save("n_free_flight")
	var idle := ShipInput.new()
	idle.coupled = false
	main.session.fly = func(_d: Duel, _dt: float) -> ShipInput: return idle
	for n in main.world.arena.gates.size() + 1:
		var g: Transform3D = main.world.arena.gates[n % main.world.arena.gates.size()]
		main.session.duel.fighters[0].flight.position = g.origin + g.basis.z
		main.session.duel.fighters[0].flight.velocity = -g.basis.z * 150.0
		for t in 3:
			main.session._physics_process(1.0 / 60.0)
	check(main.settings.best_lap("wreck") > 0.0, "a finished lap sets a best time")
	var again := GameSettings.new()
	again.path = "user://test.cfg"
	again.load_file()
	check(is_equal_approx(again.best_lap("wreck"), main.settings.best_lap("wreck")) and again.username == "NOVA" and again.ship == "skua" and again.guns.condor[2] == "cannon" and again.guns.skua[1] == "pulse", "choices and times are saved")
	print("%d failed" % failures)
	quit(1 if failures else 0)
