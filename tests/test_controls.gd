extends SceneTree
## Controller, bindings, hints and settings, driven by real input events.
## godot --path . -s tests/test_controls.gd -- PICTURE_FOLDER [flight|menus|presets]   (needs a display)

var main: Node
var out := ""
var failures := 0


func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


func frames(n: int) -> void:
	for i in n:
		await process_frame


func ticks(n: int) -> void:
	await frames(2)
	for i in n:
		await physics_frame


func button(id: JoyButton, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = id
	e.pressed = down
	Input.parse_input_event(e)


func push(id: JoyAxis, amount: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = id
	e.axis_value = amount
	Input.parse_input_event(e)


func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func press(id: JoyButton) -> void:
	button(id, true)
	await frames(2)
	button(id, false)
	await frames(2)


func save(name: String) -> void:
	await frames(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))


func find_button(text: String) -> Button:
	for b in main.menu.find_children("*", "Button", true, false):
		if not b.is_queued_for_deletion() and (b.text == text or b.get_meta("title", "") == text):
			return b
	check(false, "there is a button " + text)
	return null


func until(done: Callable) -> void:
	var start := Time.get_ticks_msec()
	while not done.call() and Time.get_ticks_msec() - start < 15000:
		await process_frame


func focused() -> String:
	var b := root.gui_get_focus_owner()
	return b.get_meta("title", b.text) if b else ""


## Pulls a trigger once.
func pull(axis: JoyAxis) -> void:
	for value: float in [0.4, 0.8, 1.0, 0.7]:
		push(axis, value)
		await frames(1)
	push(axis, 0.0)
	await frames(2)


func at() -> String:
	return main.menu._focused_key()


func point(spot: Vector2, click := false) -> void:
	var m := InputEventMouseMotion.new()
	m.position = root.get_final_transform() * spot
	m.global_position = m.position
	m.relative = Vector2(40, 0)
	m.screen_relative = m.relative
	Input.parse_input_event(m)
	await frames(2)
	for down: bool in [true, false] if click else []:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		e.position = m.position
		e.global_position = m.position
		e.pressed = down
		Input.parse_input_event(e)
		await frames(2)


func middle(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	main.settings.path = "user://test_controls.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_controls.cfg"))
	main.settings.fullscreen = false
	main.settings.launch_scene = false
	main.settings.username = "Tester"
	root.add_child(main)
	await frames(6)
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or args[1] == "flight":
		await _flight()
	if args.size() < 2 or args[1] == "menus":
		await _menus()
	if args.size() < 2 or args[1] == "presets":
		await _presets()
	print("%d failed" % failures)
	quit(1 if failures else 0)


func _flight() -> void:
	var c: Controls = main.controls
	check(c.using_pad, "hints start on the controller")
	check(main.settings.pip == "lag" and main.settings.mouse_deadzone <= 0.01, "lag pip and a tiny deadzone are the defaults")
	await save("p_title_pad")
	key(KEY_DOWN, true); await frames(2); key(KEY_DOWN, false); await frames(2)
	check(not c.using_pad, "a key switches the hints to keyboard")
	await save("p_title_keys")

	# Through the menus on the controller alone
	await press(JOY_BUTTON_DPAD_UP)
	check(c.using_pad, "a controller button switches them back")
	await press(JOY_BUTTON_A)
	check(main.menu.page == "play" and focused() == "Duel", "A selects: %s" % main.menu.page)
	await press(JOY_BUTTON_DPAD_RIGHT)
	await press(JOY_BUTTON_DPAD_RIGHT)
	check(focused() == "Low Flying", "right goes along the cards: %s" % focused())
	await press(JOY_BUTTON_LEFT_SHOULDER)
	check(focused() == "Missions", "and so do the bumpers: %s" % focused())
	await press(JOY_BUTTON_B)
	check(main.menu.page == "title" and focused() == "Play", "B goes back to where it was")
	await press(JOY_BUTTON_DPAD_DOWN)
	await press(JOY_BUTTON_A)
	check(main.menu.page == "ships" and focused() == "SKUA", "the hangar opens on the chosen ship: %s" % focused())
	await press(JOY_BUTTON_DPAD_DOWN)
	check(main.settings.ship == "kestrel" and main.stage._model._stats.id == "kestrel", "down is the next ship, and it stands there")
	await save("s_kestrel")
	await press(JOY_BUTTON_RIGHT_SHOULDER)
	check(main.menu.page == "guns" and at() == "gun 0", "RB goes to its guns: %s" % main.menu.page)
	await press(JOY_BUTTON_DPAD_DOWN)
	await press(JOY_BUTTON_DPAD_RIGHT)
	check(main.settings.loadout() == (["pulse", "repeater", "pulse"] as Array[String]), "right changes one gun: %s" % [main.settings.loadout()])
	await press(JOY_BUTTON_DPAD_DOWN)
	await press(JOY_BUTTON_DPAD_DOWN)
	await press(JOY_BUTTON_DPAD_RIGHT)
	check(main.settings.loadout() == (["repeater", "repeater", "repeater"] as Array[String]), "or all of them: %s" % [main.settings.loadout()])
	await press(JOY_BUTTON_DPAD_LEFT)
	await save("s_guns")
	await pull(JOY_AXIS_TRIGGER_RIGHT)
	check(main.menu.page == "guns" and main.settings.ship == "condor" and main.stage._model._stats.id == "condor", "one pull of RT is the next ship: %s" % main.settings.ship)
	check(main.settings.loadout().all(func(g: String) -> bool: return g == "pulse"), "with guns of its own: %s" % [main.settings.loadout()])
	await press(JOY_BUTTON_DPAD_LEFT)
	check(main.settings.loadout()[0] != "pulse", "which can be changed: %s" % [main.settings.loadout()])
	await pull(JOY_AXIS_TRIGGER_LEFT)
	check(main.settings.ship == "kestrel" and main.settings.loadout() == (["pulse", "pulse", "pulse"] as Array[String]) and main.settings.loadout("skua") == (["pulse", "pulse"] as Array[String]), "and LT the one before, whose guns stayed as they were: %s" % main.settings.guns)
	await press(JOY_BUTTON_DPAD_RIGHT) # so that all three differ

	# Paint
	await press(JOY_BUTTON_RIGHT_SHOULDER)
	check(main.menu.page == "paint" and at() == "decal arctic", "RB again to its paint: %s" % at())
	for i in 3:
		await press(JOY_BUTTON_DPAD_RIGHT)
	var tried: String = at().trim_prefix("decal ")
	await frames(12)
	check(main.settings.skins.kestrel == "arctic" and main.stage._model._skin.id.begins_with(tried), "a decal is shown on the ship before it is chosen: %s" % tried)
	await press(JOY_BUTTON_A)
	check(main.settings.skins.kestrel == tried and main.settings.skins.skua == "arctic", "A keeps it, for this ship: %s" % main.settings.skins)
	await pull(JOY_AXIS_TRIGGER_RIGHT)
	check(at() == "palette" and main.settings.skins.kestrel == tried, "RT goes on to the first color: %s" % at())
	await press(JOY_BUTTON_DPAD_LEFT)
	check(main.settings.colors.kestrel == [Paint.PALETTE[-1][0], "", ""], "back from the decal's own color is the last one: %s" % [main.settings.colors.kestrel])
	await press(JOY_BUTTON_DPAD_UP)
	check(main.settings.colors.kestrel[0] == Paint.PALETTE[-1 - Palette.ACROSS][0], "up is the row above")
	var first: String = main.settings.colors.kestrel[0]
	await pull(JOY_AXIS_TRIGGER_RIGHT)
	await press(JOY_BUTTON_DPAD_RIGHT)
	check(main.settings.colors.kestrel == [first, Paint.PALETTE[0][0], ""], "each color is chosen by itself: %s" % [main.settings.colors.kestrel])
	await frames(30)
	check(main.stage._model._skin.swatch[1].is_equal_approx(Color(Paint.PALETTE[0][0])), "the ship on show wears them")
	await save("s_paint")
	await press(JOY_BUTTON_X)
	check(main.settings.colors.kestrel.all(func(hex: String) -> bool: return hex != ""), "X mixes all three")
	await press(JOY_BUTTON_Y)
	check(main.settings.colors.kestrel == ["", "", ""], "and Y takes them off")
	await press(JOY_BUTTON_DPAD_RIGHT)
	await pull(JOY_AXIS_TRIGGER_RIGHT)
	await pull(JOY_AXIS_TRIGGER_RIGHT)
	check(root.gui_get_focus_owner() is NumberRow and main.settings.number == 0, "then the number, which starts off: %s" % at())
	await press(JOY_BUTTON_DPAD_LEFT)
	check(main.settings.number == 99, "stepping back from off goes to 99")
	await press(JOY_BUTTON_DPAD_RIGHT)
	await press(JOY_BUTTON_DPAD_RIGHT)
	check(main.settings.number == 1, "and on to 1: %d" % main.settings.number)
	await press(JOY_BUTTON_DPAD_UP)
	check(main.settings.number == 11, "up is ten more: %d" % main.settings.number)
	for k: Key in [KEY_4, KEY_2]:
		key(k, true); await frames(2); key(k, false); await frames(2)
	check(main.settings.number == 42, "it can be typed: %d" % main.settings.number)
	await frames(30)
	check(main.stage._model._skin.get("shown") == 42, "the ship on show wears it")
	await save("s_number")
	key(KEY_E, true); await frames(2); key(KEY_E, false); await frames(2)
	check(main.menu.page == "ships" and focused() == "KESTREL", "E goes round to the ships: %s" % main.menu.page)
	await save("s_ships_painted")
	await press(JOY_BUTTON_B)
	check(main.menu.page == "title" and focused() == "Hangar", "B leaves the hangar: %s" % main.menu.page)
	var reread := GameSettings.new()
	reread.path = main.settings.path
	reread.load_file()
	check(reread.ship == "kestrel" and reread.guns == main.settings.guns and reread.skins == main.settings.skins and reread.number == 42 and reread.colors == main.settings.colors, "ship, guns, decals, colors and the number are saved")

	var older := ConfigFile.new()
	older.load(main.settings.path)
	older.set_value("game", "guns", ["cannon", "scatter", "pulse", "repeater"] as Array[String])
	older.save("user://test_guns.cfg")
	var before := GameSettings.new()
	before.path = "user://test_guns.cfg"
	before.load_file()
	check(ShipStats.IDS.all(func(id: String) -> bool: return before.guns[id] == ["cannon", "scatter", "pulse", "repeater"]), "guns from before 0.59 stay on every ship: %s" % before.guns)
	before.guns.skua[0] = "pulse"
	check(before.guns.condor[0] == "cannon", "but no longer change together")
	DirAccess.remove_absolute("user://test_guns.cfg")

	# From the maps to the hangar and back
	await press(JOY_BUTTON_DPAD_UP)
	await press(JOY_BUTTON_A)
	await press(JOY_BUTTON_A)
	check(main.menu.page == "maps" and at() == "map random", "a duel starts from its maps: %s" % at())
	var skill: String = main.settings.skill
	await pull(JOY_AXIS_TRIGGER_RIGHT)
	check(main.settings.skill != skill and at() == "map random", "RT is the next opponent, and the highlight stays: %s" % at())
	await press(JOY_BUTTON_X)
	check(main.settings.foe == "skua", "X changes their ship: %s" % main.settings.foe)
	await save("s_duel")
	await press(JOY_BUTTON_Y)
	check(main.menu.page == "ships", "Y goes to the hangar")
	await press(JOY_BUTTON_B)
	check(main.menu.page == "maps", "and B back to the maps: %s" % main.menu.page)
	for page: String in ["mission", "maps", "maps", "lobbies", "maps"]:
		await press(JOY_BUTTON_RIGHT_SHOULDER)
		check(main.menu.page == page, "RB goes through everything to fly: %s" % main.menu.page)
	check(main.menu._setup == "duel", "and round to the duel")
	await press(JOY_BUTTON_DPAD_RIGHT)
	var map := at().trim_prefix("map ")
	await press(JOY_BUTTON_A)
	check(main.menu.page == "pick" and at() == "ready" and not main.session.running, "A on a map asks whether the pilot is ready: %s" % at())
	await save("s_ready")
	await press(JOY_BUTTON_B)
	check(main.menu.page == "maps" and at() == "map " + map, "B goes back to the maps: %s" % at())
	await press(JOY_BUTTON_A)
	await press(JOY_BUTTON_RIGHT_SHOULDER)
	check(main.settings.ship == "condor" and at() == "ready", "RB takes the next ship, still ready to go: %s" % at())
	await press(JOY_BUTTON_LEFT_SHOULDER)
	var decal: String = main.settings.skins.kestrel
	await pull(JOY_AXIS_TRIGGER_RIGHT)
	check(main.settings.skins.kestrel != decal and at() == "ready", "RT the next decal")
	await press(JOY_BUTTON_A)
	check(main.session.running and main.world.arena.map == map and main.session.duel.fighters[0].stats.id == "kestrel", "and A starts there: %s" % main.world.arena.map)
	# Between two rounds
	main.session.duel.score[0] = 1
	main.session.duel.phase = Duel.Phase.ROUND_OVER
	main.session.duel.phase_left = 0.0
	await ticks(3)
	await frames(3)
	check(main.menu.page == "pick" and at() == "ready" and main.stage.visible and "You lead 1 : 0" in main.menu._standing, "after a round the ship can be changed: %s" % main.menu._standing)
	await save("s_round")
	await ticks(30)
	check(main.session.duel.round_index == 0, "for as long as it takes")
	await press(JOY_BUTTON_B)
	check(main.menu.page == "pause", "B opens the match menu")
	await press(JOY_BUTTON_B)
	check(main.menu.page == "pick" and main.session.resting, "and goes back: %s" % main.menu.page)
	await press(JOY_BUTTON_RIGHT_SHOULDER)
	await press(JOY_BUTTON_START)
	await ticks(3)
	await frames(2)
	check(main.menu.page == "" and main.session.running and not main.session.menu_open and main.session.duel.round_index == 1 and main.session.duel.phase == Duel.Phase.COUNTDOWN, "the Menu button starts the next round")
	check(main.session.duel.fighters[0].stats.id == "condor" and main.session._models[0].visible and main.world.visible, "in the new ship")
	main.settings.ship = "kestrel"
	main._leave()
	await frames(2)
	await press(JOY_BUTTON_Y)
	check(main.menu.page == "pick" and main.settings.last_map == map, "Y on the title page gets ready for the same again: %s" % main.menu.page)
	await press(JOY_BUTTON_B)
	check(main.menu.page == "title", "B goes back to the title")
	await press(JOY_BUTTON_Y)
	push(JOY_AXIS_TRIGGER_RIGHT, 1.0) # held from here into the flight, and out of it again
	await press(JOY_BUTTON_A)
	check(main.session.running and main.world.arena.map == map, "and A is off")
	main._leave()
	main.menu.show_setup("duel")
	skill = main.settings.skill
	push(JOY_AXIS_TRIGGER_RIGHT, 0.9)
	await frames(3)
	check(main.settings.skill == skill, "a trigger still held changes nothing")
	push(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await frames(2)
	main.menu.show_title()
	main.menu.start_practice.emit("relay", true)
	await frames(3)
	main.session.running = true
	var ship: FlightModel = main.session.duel.fighters[0].flight

	# Gimbals follow the device in use
	await press(JOY_BUTTON_DPAD_LEFT)
	await ticks(2)
	check(main.session.duel.fighters[0].input.gimbal == 1.0, "a controller has the full gimbal")
	key(KEY_F9, true); await frames(2); key(KEY_F9, false); await ticks(3)
	check(main.session.duel.fighters[0].input.gimbal == Pilot.MOUSE_GIMBAL, "a keyboard has the smaller one")
	await press(JOY_BUTTON_DPAD_LEFT)

	# Looking and turning have their own sensitivity
	var seen := []
	for pair: Array in [[1.0, 0.5], [1.0, 1.0], [0.5, 1.0]]:
		main.settings.stick_sensitivity = pair[0]
		main.settings.look_sensitivity = pair[1]
		push(JOY_AXIS_RIGHT_X, 0.6)
		button(JOY_BUTTON_X, true)
		push(JOY_AXIS_LEFT_X, 0.6)
		await ticks(90)
		seen.append([absf(ship.turn_velocity.y), absf(main.session._free_look.x)])
		push(JOY_AXIS_RIGHT_X, 0.0)
		push(JOY_AXIS_LEFT_X, 0.0)
		button(JOY_BUTTON_X, false)
		await ticks(60)
	check(absf(seen[0][0] - seen[1][0]) < 0.02 and seen[1][1] > seen[0][1] * 1.7, "look sensitivity changes only looking: %s" % [seen])
	check(seen[2][0] < seen[1][0] * 0.8 and absf(seen[2][1] - seen[1][1]) < 0.05, "turn sensitivity changes only turning")
	main.settings.stick_sensitivity = 1.0
	main.settings.look_sensitivity = 1.0
	main.session.running = false
	main.menu.start_practice.emit("relay", true)
	await frames(3)
	main.session.running = true
	ship = main.session.duel.fighters[0].flight

	# The standard layout in flight
	push(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await ticks(40)
	check(ship.velocity.z < -15, "RT throttles up")
	await save("q_hud_pad")
	push(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	push(JOY_AXIS_RIGHT_X, 1.0)
	await ticks(20)
	check(ship.turn_velocity.y < -0.3 and absf(ship.turn_velocity.z) < 0.01, "right stick yaws right")
	push(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await ticks(30)
	check(ship.turn_velocity.y < -0.3 and absf(ship.turn_velocity.z) < 0.01, "LT + right stick still yaws: %s" % ship.turn_velocity)
	push(JOY_AXIS_LEFT_X, 1.0)
	await ticks(30)
	check(ship.turn_velocity.z < -0.5 and ship.turn_velocity.y < -0.3, "LT + left stick rolls, also while yawing: %s" % ship.turn_velocity)
	check(main.session.duel.fighters[0].input.thrust.x == 0.0, "without strafing")
	push(JOY_AXIS_RIGHT_X, 0.0)
	check(absf(main.session._free_look.x) < 0.2, "and does not look around")
	push(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await ticks(20)
	check(main.session.duel.fighters[0].input.thrust.x > 0.9, "left stick alone strafes too")
	button(JOY_BUTTON_X, true)
	await ticks(40)
	check(main.session._free_look.x > 0.5, "holding X makes it look around")
	check(main.session.duel.fighters[0].input.thrust.x == 0.0, "without strafing")
	await save("q_look")
	button(JOY_BUTTON_X, false)
	await ticks(60)
	check(absf(main.session._free_look.x) < 0.1 and main.session.duel.fighters[0].input.thrust.x > 0.9, "letting go looks ahead and strafes again")
	push(JOY_AXIS_LEFT_X, 0.0)
	push(JOY_AXIS_RIGHT_Y, 1.0)
	await ticks(20)
	check(ship.turn_velocity.x > 0.2, "pulling the stick back climbs")
	push(JOY_AXIS_RIGHT_Y, 0.05)
	await ticks(40)
	check(absf(ship.turn_velocity.x) < 0.001, "a resting stick inside the deadzone does nothing")
	push(JOY_AXIS_RIGHT_Y, 0.0)
	button(JOY_BUTTON_RIGHT_SHOULDER, true)
	await ticks(5)
	check(main.session.duel.fighters[0].shots > 0, "RB fires")
	button(JOY_BUTTON_RIGHT_SHOULDER, false)
	push(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await press(JOY_BUTTON_RIGHT_STICK)
	push(JOY_AXIS_TRIGGER_LEFT, 0.0)
	check(not main.session.pilot.coupled, "LT + right stick click decouples")
	await press(JOY_BUTTON_START)
	check(main.menu.page == "pause", "Menu pauses")
	await press(JOY_BUTTON_START)
	check(main.session.running, "and resumes")
	main.settings.set_throttle = true
	push(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await ticks(30)
	push(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await ticks(5)
	check(main.session.duel.fighters[0].input.thrust.z > 0.4, "a set throttle stays")
	main.settings.set_throttle = false

	# Mouse: small movements must turn the ship
	var m := InputEventMouseMotion.new()
	m.relative = Vector2(60, 0)
	m.screen_relative = m.relative
	Input.parse_input_event(m)
	await ticks(3)
	check(not c.using_pad, "moving the mouse takes over")
	main.session.pilot.cursor = Vector2(0.02, 0)
	main.settings.mouse_deadzone = 0.0
	var tiny: ShipInput = main.session.pilot.sample(0.016)
	check(tiny.turn.x == 0.0 and tiny.turn.y > 0.005, "with no deadzone, 2%% of travel turns the ship: %.4f" % tiny.turn.y)
	main.settings.mouse_deadzone = 0.05
	check(main.session.pilot.sample(0.016).turn.y == 0.0, "a 5% deadzone ignores it")
	await save("q_hud_keys")

	# How strictly the view from behind follows
	main.settings.cockpit_view = false
	var swings := []
	for follow: float in [0.0, 0.5, 1.0]:
		main.settings.chase_follow = follow
		var most := 0.0
		push(JOY_AXIS_RIGHT_X, 1.0)
		push(JOY_AXIS_RIGHT_Y, 0.7)
		for n in 90:
			await process_frame
			var seen_ship: Transform3D = main.camera.transform.affine_inverse() * main.session.places[0]
			most = maxf(most, seen_ship.basis.get_rotation_quaternion().get_angle())
			if n == 60:
				await save("v_follow_%d" % roundi(follow * 100))
		swings.append(rad_to_deg(most))
		push(JOY_AXIS_RIGHT_X, 0.0)
		push(JOY_AXIS_RIGHT_Y, 0.0)
		await ticks(60)
	check(swings[0] > swings[1] * 1.4 and swings[1] > 3.0 and swings[2] < 0.1, "a stricter view from behind lets the ship swing less, and not at all at the most: %s" % [swings])
	main.settings.restore(["cockpit_view", "chase_follow"])

	# The next three gates
	await ticks(60)
	var shown: int = main.world.view._gate_nodes.filter(func(n: Node3D) -> bool: return n.visible).size()
	check(shown == 3, "three gates are shown: %d" % shown)
	var hoop: ShaderMaterial = main.world.view._gate_materials[0]
	check(hoop.next_pass != null and not "blend_add" in hoop.shader.code, "gates are solid with a casing, so nothing behind washes them out")
	main.world.view.highlight_gate(10)
	await ticks(150)
	var names := []
	for g in 11:
		if main.world.view._gate_nodes[g].visible:
			names.append(g)
	check(names == [0, 1, 10], "the last gate leads back to the first: %s" % [names])

	main._leave()


func _menus() -> void:
	var c: Controls = main.controls
	button(JOY_BUTTON_LEFT_STICK, true); button(JOY_BUTTON_LEFT_STICK, false)
	main.menu.show_settings(main.menu.show_title)
	await save("r_settings")
	await press(JOY_BUTTON_A)
	check(main.settings.pip == "lead", "A changes the aiming mark")
	push(JOY_AXIS_LEFT_X, 0.8); push(JOY_AXIS_LEFT_X, 0.9); push(JOY_AXIS_LEFT_X, 1.0); push(JOY_AXIS_LEFT_X, 0.0)
	await frames(3)
	check(main.settings.pip == "lag", "one push of the stick is one step")
	find_button("Third person follow").grab_focus()
	button(JOY_BUTTON_DPAD_RIGHT, true)
	await until(func() -> bool: return main.settings.chase_follow >= 1.0)
	button(JOY_BUTTON_DPAD_RIGHT, false)
	await frames(3)
	check(main.settings.chase_follow == 1.0, "the view from behind can be set to follow exactly")
	await save("r_follow")
	main.settings.save_file()
	var reread := GameSettings.new()
	reread.path = main.settings.path
	reread.load_file()
	check(reread.chase_follow == 1.0, "and that is saved")
	main.settings.restore(["chase_follow"])
	find_button("Aiming mark").grab_focus()
	await frames(3)
	# Moving around with the controller
	await press(JOY_BUTTON_DPAD_UP)
	check(focused() == "Reset gameplay", "up from the top goes round to the end: %s" % focused())
	await press(JOY_BUTTON_DPAD_DOWN)
	await pull(JOY_AXIS_TRIGGER_RIGHT)
	check(focused() == "Graphics style", "RT goes to the next part of the list: %s" % focused())
	await pull(JOY_AXIS_TRIGGER_LEFT)
	await pull(JOY_AXIS_TRIGGER_LEFT)
	check(focused() == "Reset gameplay", "LT back, and round: %s" % focused())
	await press(JOY_BUTTON_RIGHT_SHOULDER)
	check(main.menu._tab == 1 and focused() == "Fullscreen", "RB goes to the next tab: %s" % focused())
	await save("r_display")
	await press(JOY_BUTTON_LEFT_SHOULDER)
	await press(JOY_BUTTON_LEFT_SHOULDER)
	check(main.menu._tab == 3 and focused() == "Controls preset", "LB goes round to the last tab: %s" % focused())
	await save("r_keyboard")
	await press(JOY_BUTTON_LEFT_SHOULDER)
	check(main.menu._tab == 2, "and to the controller tab")
	await save("r_controller")
	push(JOY_AXIS_LEFT_Y, 1.0)
	await until(func() -> bool: return main.menu._list.rows.find(root.gui_get_focus_owner()) > 6)
	check(main.menu._list.rows.find(root.gui_get_focus_owner()) > 6, "a held stick runs down the list: %s" % focused())
	await until(func() -> bool: return focused() == "Reset controller")
	await create_timer(0.5).timeout
	check(focused() == "Reset controller", "and stops at the end: %s" % focused())
	push(JOY_AXIS_LEFT_Y, 0.0)
	await frames(12)
	await save("r_controller_end")
	for row: Button in main.menu._list.rows:
		row.grab_focus()
		await create_timer(0.2).timeout
		if not main.menu._list.get_global_rect().grow(1).encloses(Rect2(Vector2(row.global_position.x, row.global_position.y), Vector2(1, 54))):
			check(false, "%s is in view" % row.get_meta("title"))
	find_button("Deadzone").grab_focus()
	button(JOY_BUTTON_DPAD_RIGHT, true)
	await until(func() -> bool: return main.settings.stick_deadzone > 0.12)
	button(JOY_BUTTON_DPAD_RIGHT, false)
	check(main.settings.stick_deadzone > 0.1, "a held d-pad runs through a number: %.2f" % main.settings.stick_deadzone)
	# The volume goes by single percents, and runs when held
	main.menu.show_settings(main.menu.show_title, 1, "Volume")
	await frames(2)
	var loud: float = main.settings.volume
	await press(JOY_BUTTON_DPAD_LEFT)
	check(focused() == "Volume" and is_equal_approx(main.settings.volume, loud - 0.01), "one press is 1%%: %.3f" % main.settings.volume)
	key(KEY_LEFT, true); await frames(2); key(KEY_LEFT, false); await frames(2)
	check(is_equal_approx(main.settings.volume, loud - 0.02), "on the keyboard as well: %.3f" % main.settings.volume)
	await point(middle(find_button("Volume")) + Vector2(find_button("Volume").size.x * 0.5 - 30, 0), true)
	check(is_equal_approx(main.settings.volume, loud - 0.01), "and with the mouse: %.3f" % main.settings.volume)
	button(JOY_BUTTON_DPAD_LEFT, true)
	await until(func() -> bool: return main.settings.volume == 0.0)
	button(JOY_BUTTON_DPAD_LEFT, false)
	await frames(3)
	var began := Time.get_ticks_msec()
	button(JOY_BUTTON_DPAD_RIGHT, true)
	await until(func() -> bool: return main.settings.volume == 1.0)
	button(JOY_BUTTON_DPAD_RIGHT, false)
	check(main.settings.volume == 1.0, "held, it runs from 0 to 100%% in %.1f s" % ((Time.get_ticks_msec() - began) / 1000.0))
	await save("r_volume")
	find_button("Music").grab_focus()
	loud = main.settings.music
	await press(JOY_BUTTON_DPAD_LEFT)
	check(is_equal_approx(main.settings.music, loud - 0.01), "the music too: %.3f" % main.settings.music)
	main.settings.restore(["volume", "music"])
	main.menu.show_settings(main.menu.show_title, 2)
	find_button("Invert pitch").grab_focus()
	button(JOY_BUTTON_DPAD_RIGHT, true)
	await create_timer(0.8).timeout
	button(JOY_BUTTON_DPAD_RIGHT, false)
	check(not main.settings.invert_stick, "but flips a switch only once")
	find_button("Rumble").grab_focus()
	Input.stop_joy_vibration(0)
	await press(JOY_BUTTON_DPAD_LEFT)
	check(is_equal_approx(main.settings.rumble, 0.95), "rumble goes down in steps: %.2f" % main.settings.rumble)
	check(Input.get_joy_vibration_strength(0).is_equal_approx(Vector2(0.57, 0.57)), "and shakes that hard to feel it: %s" % Input.get_joy_vibration_strength(0))
	button(JOY_BUTTON_DPAD_LEFT, true)
	await until(func() -> bool: return main.settings.rumble == 0.0)
	button(JOY_BUTTON_DPAD_LEFT, false)
	await save("r_rumble")
	Input.stop_joy_vibration(0)
	c.rumble(1.0, 1.0, 1.0)
	check(main.settings.rumble == 0.0 and Input.get_joy_vibration_strength(0) == Vector2.ZERO, "and at 0% nothing shakes")
	await press(JOY_BUTTON_DPAD_RIGHT)
	await press(JOY_BUTTON_DPAD_RIGHT)
	main.settings.save_file()
	var kept := GameSettings.new()
	kept.path = main.settings.path
	kept.load_file()
	check(is_equal_approx(kept.rumble, 0.1), "the strength is saved: %.2f" % kept.rumble)
	var older := ConfigFile.new()
	older.load(main.settings.path)
	older.erase_section_key("game", "rumble")
	for on: bool in [false, true]:
		older.set_value("game", "vibration", on)
		older.save("user://test_older.cfg")
		var from_older := GameSettings.new()
		from_older.path = "user://test_older.cfg"
		from_older.load_file()
		check(from_older.rumble == (1.0 if on else 0.0), "the old switch %s is kept" % ("on" if on else "off"))
	DirAccess.remove_absolute("user://test_older.cfg")
	var reset := find_button("Reset controller")
	reset.grab_focus()
	c.bind("fire", true, "btn:3")
	await press(JOY_BUTTON_A)
	check(reset.text == "Press again to reset" and c.pad_binding("fire") == "btn:3", "resetting asks first")
	await press(JOY_BUTTON_A)
	check(c.pad_binding("fire") == "btn:10" and main.settings.rumble == 1.0 and main.settings.invert_stick and main.settings.stick_deadzone == 0.08 and main.settings.pad_layout == "standard", "and then resets the tab")
	# With the mouse
	var strip: TabStrip = main.menu._frame.get_children().filter(func(n: Node) -> bool: return n is TabStrip)[0]
	await point(strip.global_position + strip._place(0).get_center(), true)
	check(main.menu._tab == 0, "a click picks a tab")
	var rows: Array = main.menu._list.rows
	await point(middle(rows[3]))
	check(focused() == rows[3].get_meta("title"), "the highlight follows the mouse")
	await press(JOY_BUTTON_DPAD_DOWN)
	await frames(10)
	check(focused() == rows[4].get_meta("title"), "and a resting mouse does not take it back: %s" % focused())
	await point(middle(find_button("Graphics preset")) + Vector2(find_button("Graphics preset").size.x * 0.5 - 30, 0), true)
	check(main.settings.quality() == "low" and main.settings.render_scale == 0.5 and not main.settings.bloom, "the preset sets the picture: %s" % main.settings.quality())
	check(root.gui_get_focus_owner().has_focus(true), "a click does not hide the highlight")
	await save("r_gameplay_mouse")
	main.settings.antialias = 2
	check(main.settings.quality() == "custom", "a mix is custom")
	main.settings.step_quality(1)
	check(main.settings.quality() == "high", "and steps back to high")
	main._apply_settings()
	key(KEY_E, true); await frames(2); key(KEY_E, false); await frames(2)
	check(main.menu._tab == 1, "E goes to the next tab")
	var back_at: Vector2 = main.menu._frame.position
	for bar in main.menu._frame.get_children():
		if bar is HintBar:
			back_at = bar.global_position + bar._spots.back.get_center()
	await point(back_at, true)
	check(main.menu.page == "title", "Back can be clicked: %s" % main.menu.page)
	find_button("Settings").grab_focus()
	await press(JOY_BUTTON_A)
	await press(JOY_BUTTON_B)
	check(main.menu.page == "title" and focused() == "Settings", "the title page remembers where you were: %s" % focused())
	await press(JOY_BUTTON_DPAD_DOWN)
	check(focused() == "Quit", "Quit is below it: %s" % focused())
	await press(JOY_BUTTON_A)
	check(main.menu.page == "quitting" and focused() == "Stay", "it asks first: %s" % main.menu.page)
	await press(JOY_BUTTON_A)
	check(main.menu.page == "title" and focused() == "Quit", "and staying goes back: %s" % focused())
	# Rebinding
	main.menu.show_settings(main.menu.show_title, 2)
	find_button("Fire").grab_focus()
	button(JOY_BUTTON_A, true); await frames(2); button(JOY_BUTTON_A, false)
	await create_timer(0.35).timeout
	check(c.capturing == "pad fire", "A on FIRE waits for a new button: '%s'" % c.capturing)
	await save("s_capture")
	button(JOY_BUTTON_X, true); await frames(2); button(JOY_BUTTON_X, false)
	await create_timer(0.4).timeout
	check(c.pad_binding("fire") == "btn:2" and main.settings.pad_layout == "custom", "X now fires")
	check(focused() == "Fire" and main.menu._tab == 2, "focus stays on it: %s" % focused())
	check("Look around" in main.menu._about.text and find_button("Deadzone").focus_mode != Control.FOCUS_NONE, "it tells what lost its button: %s" % main.menu._about.text)
	await save("s_lost")
	# A shoulder button can be bound without changing the tab
	find_button("Boost").grab_focus()
	button(JOY_BUTTON_A, true); await frames(2); button(JOY_BUTTON_A, false)
	await press(JOY_BUTTON_LEFT_SHOULDER)
	check(main.menu._tab == 2 and c.capturing == "pad boost", "too early a press does nothing")
	await create_timer(0.3).timeout
	await press(JOY_BUTTON_LEFT_SHOULDER)
	await create_timer(0.4).timeout
	check(main.menu._tab == 2 and c.pad_binding("boost") == "btn:9", "LB can be bound")
	c.capture("yaw_right", true)
	await create_timer(0.3).timeout
	push(JOY_AXIS_LEFT_X, 0.9); push(JOY_AXIS_LEFT_X, 0.0)
	await frames(3)
	check(c.pad_binding("yaw_right") == "axis:0+" and c.pad_binding("yaw_left") == "axis:0-", "one push binds both ways")
	check(c.pad_binding("right") == "" and c.pad_binding("look_right") == "axis:0+", "and frees the old use, but not looking")
	c.capture("brake", true)
	await create_timer(0.3).timeout
	push(JOY_AXIS_TRIGGER_LEFT, 1.0)
	button(JOY_BUTTON_Y, true); button(JOY_BUTTON_Y, false)
	push(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await frames(3)
	check(c.pad_binding("brake") == "m|btn:3", "combinations can be bound: %s" % c.pad_binding("brake"))
	c.capture("boost", false)
	await create_timer(0.3).timeout
	key(KEY_ESCAPE, true); key(KEY_ESCAPE, false)
	await frames(2)
	check(c.capturing == "" and c.key_binding("boost") == "key:%d" % KEY_SHIFT, "Esc cancels")
	main.settings.save_file()
	var again := GameSettings.new()
	again.path = main.settings.path
	again.load_file()
	check(again.pad_binds == main.settings.pad_binds and again.key_binds == main.settings.key_binds, "bindings are saved")
	await press(JOY_BUTTON_DPAD_DOWN)
	c.use_layout("twin stick")
	check(c.turn_hint() == "RIGHT STICK", "the twin stick layout turns with the right stick")
	# Settings files from before looking became a hold
	for layout: String in ["star citizen", "custom"]:
		var old := ConfigFile.new()
		old.set_value("game", "pad_layout", layout)
		old.set_value("game", "pad_binds", {"left": "m|axis:2-", "right": "m|axis:2+", "up": "m|axis:3-", "down": "m|axis:3+", "look_left": "axis:2-",
			"look_right": "axis:2+", "look_up": "axis:3-", "look_down": "axis:3+", "boost": "btn:2" if layout == "custom" else "btn:1", "modifier": "axis:4+"})
		old.set_value("game", "key_binds", {"modifier": "key:70"})
		old.save("user://test_old.cfg")
		var moved := GameSettings.new()
		moved.path = "user://test_old.cfg"
		moved.load_file()
		check(moved.pad_layout == ("custom" if layout == "custom" else "standard") and moved.pad_binds.left == "axis:0-" and moved.pad_binds.yaw_left == "axis:2-" and moved.pad_binds.look_left == "axis:0-" and moved.pad_binds.look == ("btn:3" if layout == "custom" else "btn:2") and moved.key_binds.look == "key:70",
			"old %s binds are brought up to date: %s" % [layout, moved.pad_binds])
	# Settings files from 0.9, when the right stick rolled
	for layout: String in ["standard", "custom"]:
		var last: Dictionary = Controls.LAYOUTS["standard"].duplicate()
		last.merge({"roll_left": "m|axis:2-", "roll_right": "m|axis:2+", "brake": "btn:0"}, true)
		if layout == "custom":
			last.merge({"fire": "btn:0", "brake": "axis:5+"}, true)
		var old := ConfigFile.new()
		old.set_value("game", "pad_layout", layout)
		old.set_value("game", "pad_binds", last)
		old.set_value("game", "right_stick_turns", true)
		old.save("user://test_old.cfg")
		var moved := GameSettings.new()
		moved.path = "user://test_old.cfg"
		moved.load_file()
		check(moved.pad_binds.roll_left == "m|axis:0-" and moved.pad_binds.roll_right == "m|axis:0+" and moved.pad_binds.fire == last.fire, "roll moves to the left stick in %s binds from 0.9" % layout)
		moved.pad_layout = "custom" # a later choice to roll on the right stick is kept
		moved.pad_binds.merge({"roll_left": "m|axis:2-", "roll_right": "m|axis:2+"}, true)
		moved.save_file()
		moved.load_file()
		check(moved.pad_binds.roll_left == "m|axis:2-", "and can be moved back")
	# Frame rate, and an aiming mark that keeps up with it
	check(Engine.max_fps == 120 and main.settings.frame_rate == 120, "120 frames a second is the default")
	main.settings.frame_rate = 0
	main._apply_settings()
	check(Engine.max_fps == 0, "or it follows the screen")
	main.settings.frame_rate = 120
	main._apply_settings()
	main._play("skua", "relay")
	main.session.fly = func(_d: Duel, _dt: float) -> ShipInput:
		var turning := ShipInput.new()
		turning.turn = Vector3(0, 1, 0)
		return turning
	main.session.duel.phase = Duel.Phase.FIGHT
	await ticks(45)
	var speed: float = Blaster.ALL[main.session.duel.fighters[0].guns[0]].speed
	var spots := []
	for t: float in [0.0, 0.5, 1.0]:
		var place: Transform3D = main.session._old[0].interpolate_with(main.session._place(0), t)
		spots.append((place.affine_inverse() * main.session.aim_point(speed, t)).normalized())
	var stray: float = rad_to_deg(spots[1].angle_to((spots[0] + spots[2]).normalized()))
	var turned: float = rad_to_deg(main.session._old[0].basis.z.angle_to(main.session._place(0).basis.z))
	check(turned > 0.5 and stray < 0.02, "the mark stays with the ship between steps: %.4f of %.2f degrees" % [stray, turned])
	main.session.fly = Callable()
	main._leave()
	c.use_layout("standard")


func _presets() -> void:
	var c: Controls = main.controls
	var s: GameSettings = main.settings
	for id: String in Controls.LAYOUTS:
		var used := {}
		for action: Array in Controls.ACTIONS:
			var b: String = Controls.LAYOUTS[id][action[0]]
			if action[0] in Controls.LOOK:
				continue # shares its stick
			check_quiet(b == "" or not used.has(b), "%s uses %s twice" % [id, b])
			used[b] = true
	for id: String in Controls.KEY_LAYOUTS:
		var used := {}
		check(Controls.KEY_LAYOUTS[id].size() == Controls.KEYBOARD.size() and Controls.KEY_LAYOUTS[id].has_all(Controls.KEYBOARD.keys()), "%s has every key" % id)
		for b: String in Controls.KEY_LAYOUTS[id].values():
			check_quiet(b == "" or not used.has(b), "%s uses %s twice" % [id, b])
			used[b] = true

	# Trying presets loses nothing a player made themselves
	check(c.preset(true) == "standard" and c.preset(false) == "standard", "a new player has the standard controls")
	c.bind("fire", true, "btn:3")
	c.bind("boost", false, "key:%d" % KEY_G)
	s.set_throttle = true
	var mine := [s.pad_binds.duplicate(), s.key_binds.duplicate()]
	main.menu.show_settings(main.menu.show_title, 2)
	await frames(3)
	check(focused() == "Controls preset", "the preset comes first: %s" % focused())
	await save("t_pad_custom")
	var seen := []
	for i in 5:
		await press(JOY_BUTTON_DPAD_RIGHT)
		seen.append(c.preset(true))
		if i == 2:
			await save("t_pad_elite")
			s.save_file()
			s.load_file()
	check(seen == ["standard", "twin stick", "elite dangerous", "star citizen", "custom"], "right goes through them all: %s" % [seen])
	check(s.pad_binds == mine[0] and s.set_throttle and s.pad_layout == "custom", "and back to the player's own buttons, also after a restart")
	check(s.key_binds == mine[1], "the keyboard was left alone")
	main.menu.show_settings(main.menu.show_title, 3)
	await frames(3)
	await press(JOY_BUTTON_DPAD_LEFT)
	check(c.preset(false) == "star citizen", "left from custom is the last preset: %s" % c.preset(false))
	await press(JOY_BUTTON_DPAD_LEFT)
	check(s.mouse_rolls and s.key_throttle, "Elite's mouse rolls and its throttle stays")
	await save("t_keys_elite")
	await press(JOY_BUTTON_DPAD_LEFT)
	await press(JOY_BUTTON_DPAD_LEFT)
	check(s.key_binds == mine[1] and not s.mouse_rolls and not s.key_throttle, "and back to the player's own keys")
	check(s.pad_binds == mine[0], "the controller was left alone")

	# Until 0.29 the standard layout fired with RT and flew forward with RB
	for layout: String in ["standard", "custom"]:
		var before: Dictionary = Controls.LAYOUTS["standard"].duplicate()
		before.merge({"fire": "axis:5+", "forward": "btn:10"}, true)
		if layout == "custom":
			before.boost = "btn:7"
		var file := ConfigFile.new()
		for pair: Array in [["pad_layout", layout], ["pad_binds", before], ["right_stick_turns", true], ["left_stick_rolls", true]]:
			file.set_value("game", pair[0], pair[1])
		file.save("user://test_old.cfg")
		var moved := GameSettings.new()
		moved.path = "user://test_old.cfg"
		moved.load_file()
		check(moved.pad_binds == (before if layout == "custom" else Controls.LAYOUTS["standard"]), "%s players %s" % [layout, "keep their own buttons" if layout == "custom" else "get the swap"])

	# Settings files from before there were presets
	for layout: String in ["standard", "twin stick", "custom"]:
		var pad: Dictionary = Controls.LAYOUTS.get(layout, mine[0]).duplicate()
		var keys: Dictionary = mine[1].duplicate()
		keys.erase("yaw_left")
		keys.erase("yaw_right")
		var old := ConfigFile.new()
		for pair: Array in [["pad_layout", layout], ["pad_binds", pad], ["key_binds", keys], ["set_throttle", true], ["right_stick_turns", true], ["left_stick_rolls", true]]:
			old.set_value("game", pair[0], pair[1])
		old.save("user://test_old.cfg")
		var moved := GameSettings.new()
		moved.path = "user://test_old.cfg"
		moved.load_file()
		keys.merge({"yaw_left": "", "yaw_right": ""})
		check(moved.pad_binds == pad and moved.key_binds == keys and moved.set_throttle and not moved.key_throttle and not moved.mouse_rolls, "a player's %s controls stay as they were" % layout)

	# Flying with them
	for id: String in ["elite dangerous", "star citizen"]:
		c.use_preset(id, true)
		c.use_preset(id, false)
		main.menu.start_practice.emit("relay", true)
		await frames(3)
		main.session.running = true
		var elite := id == Controls.ELITE
		await press(JOY_BUTTON_DPAD_UP)
		push(JOY_AXIS_LEFT_X, 1.0)
		await ticks(3)
		var turn: Vector3 = flown().turn
		check(turn.z > 0.9 and turn.y == 0.0 if elite else turn.y > 0.9 and turn.z == 0.0, "%s: left stick sideways %s" % [id, turn])
		push(JOY_AXIS_TRIGGER_LEFT, 1.0)
		await ticks(3)
		check(flown().turn.z > 0.9, "%s: LT + left stick rolls" % id)
		push(JOY_AXIS_TRIGGER_LEFT, 0.0)
		push(JOY_AXIS_LEFT_X, 0.0)
		push(JOY_AXIS_LEFT_Y, 1.0)
		await ticks(3)
		check(flown().turn.x > 0.9, "%s: pulling the left stick back climbs" % id)
		push(JOY_AXIS_LEFT_Y, 0.0)
		push(JOY_AXIS_RIGHT_X, 1.0)
		push(JOY_AXIS_TRIGGER_LEFT, 0.0 if elite else 1.0)
		await ticks(3)
		check(flown().turn.y > 0.9 if elite else flown().thrust.x > 0.9, "%s: right stick sideways" % id)
		push(JOY_AXIS_TRIGGER_LEFT, 0.0)
		push(JOY_AXIS_RIGHT_X, 0.0)
		button(JOY_BUTTON_RIGHT_SHOULDER, true)
		await ticks(40)
		button(JOY_BUTTON_RIGHT_SHOULDER, false)
		await ticks(3)
		check((flown().thrust.z > 0.5) == elite, "%s: the throttle stays only in Elite: %.2f" % [id, flown().thrust.z])
		await save("u_%s_pad" % id.left(4))
		main.session.pilot.reset()
		var m := InputEventMouseMotion.new()
		m.relative = Vector2(200, 0)
		m.screen_relative = m.relative
		Input.parse_input_event(m)
		await ticks(3)
		check(not c.using_pad and (flown().turn.z > 0.3 and flown().turn.y == 0.0 if elite else flown().turn.y > 0.3 and flown().turn.z == 0.0), "%s: mouse sideways %s" % [id, flown().turn])
		main.session.pilot.cursor = Vector2.ZERO
		key(KEY_D, true)
		await ticks(3)
		check(flown().turn.y > 0.9 if elite else flown().thrust.x > 0.9, "%s: D %s" % [id, "yaws" if elite else "strafes"])
		key(KEY_D, false)
		key(KEY_W, true)
		await ticks(40)
		key(KEY_W, false)
		await ticks(3)
		check((flown().thrust.z > 0.5) == elite, "%s: so does the keyboard's" % id)
		await save("u_%s_keys" % id.left(4))
		key(KEY_X, true)
		await ticks(3)
		key(KEY_X, false)
		await ticks(3)
		check(flown().thrust.z == 0.0, "%s: X stops" % id)
		main._leave()


func flown() -> ShipInput:
	return main.session.duel.fighters[0].input


func check_quiet(ok: bool, what: String) -> void:
	if not ok:
		check(false, what)
