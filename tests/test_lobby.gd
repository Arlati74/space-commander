extends SceneTree
## The multiplayer menus, driven by key presses, against a bare Net on the other
## end. godot --path . -s tests/test_lobby.gd -- PICTURE_FOLDER   (needs a display)

var main: Node
var other: Net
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


func until(what: Callable, seconds := 5.0) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while not what.call() and Time.get_ticks_msec() < end:
		await process_frame


func tap(code: Key, unicode := 0) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.unicode = unicode if down else 0
		e.pressed = down
		Input.parse_input_event(e)
		await frames(2)


func pad(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = down
		e.pressure = 1.0 if down else 0.0
		Input.parse_input_event(e)
		await frames(2)


func stick(axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)
	await frames(2)


func at() -> String:
	return main.menu._focused_key()


func type(text: String) -> void:
	for c in text:
		await tap(OS.find_keycode_from_string(c.to_upper()), c.unicode_at(0))


func press(text: String) -> void:
	for b in main.menu.find_children("*", "Button", true, false):
		if not b.is_queued_for_deletion() and (b.text == text or b.get_meta("title", "") == text or b is OptionRow and b.title == text):
			check(not b.disabled, "%s can be pressed" % text)
			b.grab_focus()
			await tap(KEY_ENTER)
			await frames(2)
			return
	check(false, "there is a button %s" % text)


func save(name: String) -> void:
	await frames(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	main.settings.path = "user://test_lobby.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_lobby.cfg"))
	main.settings.fullscreen = false
	main.settings.launch_scene = false
	main.settings.username = "Nova"
	root.add_child(main)
	await frames(6)
	other = Net.new()
	root.add_child(other)
	var friend := {"name": "Rex", "ship": "condor", "guns": ["cannon", "cannon", "pulse", "pulse"], "skin": "magma", "number": 27}

	# Hosting
	await press("Play")
	check(main.menu.page == "play", "everything to fly is under Play")
	await press("Multiplayer")
	check(main.menu.page == "lobbies", "Multiplayer lists lobbies")
	await press("Create lobby")
	check(main.menu.page == "lobby" and main.net.is_host(), "a lobby opens")
	await save("t_lobby_new")
	check(at() == "mode", "on the first setting: %s" % at())
	await tap(KEY_DOWN)
	await tap(KEY_RIGHT)
	await frames(3)
	check(main.net.lobby.size == 2, "right makes it 2v2")
	await tap(KEY_DOWN)
	await tap(KEY_RIGHT)
	await frames(3)
	check(main.net.lobby.map == "relay", "the map can be chosen: %s" % main.net.lobby.map)
	await tap(KEY_DOWN)
	await tap(KEY_LEFT)
	await frames(3)
	check(main.net.lobby.wins == 2, "and the rounds: %d" % main.net.lobby.wins)
	await press("Password")
	check(main.menu.page == "ask", "the password is typed in")
	await type("abc")
	await tap(KEY_ENTER)
	await frames(4)
	check(main.menu.page == "lobby" and main.net.lobby.locked, "and set")
	other.join("127.0.0.1", main.net.lobby.port, friend, "abc")
	await until(func() -> bool: return other.in_lobby())
	await frames(4)
	check(main.net.lobby.members.size() == 2, "a friend joins with it")
	await press("Change ship")
	check(main.menu.page == "ships", "the ship can be changed")
	await until(func() -> bool: return other.lobby.members[0].choosing)
	check(other.lobby.members[0].choosing, "others see that")
	await tap(KEY_DOWN)
	await tap(KEY_ENTER)
	check(main.menu.page == "guns", "Enter goes on to its guns")
	await tap(KEY_ESCAPE)
	check(main.menu.page == "lobby" and main.net.me().ship == "kestrel" and not main.net.me().choosing, "and Esc comes back to the lobby: %s" % main.menu.page)
	await save("t_lobby_two")
	await press("Start match")
	await frames(3)
	check(main.menu.page == "pick" and not main.session.running, "first there is time to choose: %s" % main.menu.page)
	await until(func() -> bool: return other.picking())
	check(other.picking(), "for the friend too")
	await save("t_pick_kestrel")
	await tap(KEY_DOWN)
	await tap(KEY_RIGHT)
	await frames(3)
	check(main.settings.ship != "kestrel" and main.menu._focused_key() == "ship", "right takes the next ship: %s" % main.settings.ship)
	await tap(KEY_DOWN)
	await tap(KEY_DOWN)
	await tap(KEY_RIGHT)
	await until(func() -> bool: return other.lobby.members[0].ship == main.settings.ship)
	check(other.lobby.members[0].guns == main.net.me().guns and other.lobby.members[0].choosing, "the friend sees it")
	await save("t_pick")
	await press("Ready")
	await frames(3)
	await until(func() -> bool: return not other.lobby.members[0].choosing)
	check(not other.lobby.members[0].choosing and not main.session.running, "ready, but not alone")
	await save("t_pick_ready")
	await tap(KEY_ESCAPE)
	await frames(3)
	check(main.menu.page == "pick" and main.net.me().choosing, "Esc takes that back")
	await press("Ready")
	other.update_me(friend, false)
	await until(func() -> bool: return main.session.running)
	await frames(10)
	check(main.session.running and main.session.online and main.menu.page == "", "the match starts and the menu stays closed: '%s'" % main.menu.page)
	check(main.session.duel.wins == 2 and main.world.arena.map == "relay", "with the lobby's settings")
	await tap(KEY_ESCAPE)
	check(main.menu.page == "pause" and main.session.running, "the match goes on behind the menu")
	await save("t_menu_online")
	await tap(KEY_ESCAPE)
	check(main.menu.page == "" and not main.session.menu_open, "and Esc closes it")
	await until(func() -> bool: return main.session.duel.phase == Duel.Phase.FIGHT)
	await _between_rounds(friend)
	other.leave()
	await until(func() -> bool: return main.menu.page == "results")
	check(main.menu.page == "results" and main.session.duel.score.size() == 2, "a friend who leaves gives up the match")
	await save("t_walkover")
	check(main.menu._run_back.disabled, "with nobody left there is no running it back: %s" % main.menu._run_back.text)
	await press("Back to lobby")
	check(main.menu.page == "lobby" and not main.net.lobby.playing and main.net.lobby.members.size() == 1, "and the lobby is open again")
	await tap(KEY_ESCAPE)
	check(main.menu.page == "lobbies" and not main.net.in_lobby(), "Esc leaves it")

	# Joining
	other.host(friend)
	other.set_password("key")
	await until(func() -> bool: return main.net.found.size() > 0)
	await frames(4)
	await save("t_lobbies")
	var entry: Array = main.menu._frame.get_children().filter(func(b: Node) -> bool: return b is Button and b.get_meta("key", "") == "lobby %d" % other._uid)
	check(entry.size() == 1, "the friend's lobby is listed: %d" % entry.size())
	entry[0].grab_focus()
	await tap(KEY_ENTER)
	await frames(3)
	await type("no")
	await tap(KEY_ENTER)
	await until(func() -> bool: return main.menu.page == "ask")
	await frames(3)
	check(main.menu.page == "ask", "a wrong password can be tried again: %s" % main.menu.page)
	await save("t_password")
	await type("key")
	await tap(KEY_ENTER)
	await until(func() -> bool: return main.menu.page == "lobby")
	check(main.menu.page == "lobby" and main.net.role == Net.Role.GUEST, "the right one gets in")
	other.start_match()
	await until(func() -> bool: return main.menu.page == "pick")
	check(main.menu.page == "pick", "the host starts, and the guest may choose")
	other.pick_left = 0.4
	await until(func() -> bool: return main.session.running)
	await frames(20)
	check(main.session.running and main.session.duel.predicting == main.session.me and main.menu.page == "", "and is taken along when the time is over")
	other.leave()
	await until(func() -> bool: return main.menu.page == "lobbies")
	check(main.menu.page == "lobbies" and not main.session.running and main.stage.visible, "if the host goes, the guest is back at the lobbies")
	await save("t_closed")
	await tap(KEY_ESCAPE)
	check(main.menu.page == "play", "Esc goes back to everything there is to fly")
	await tap(KEY_ESCAPE)
	check(main.menu.page == "title", "and to the title")

	await _by_controller()

	# The name in settings
	main.menu.show_settings(main.menu.show_title)
	await frames(2)
	await press("Pilot name")
	await type("max")
	await tap(KEY_ENTER)
	await frames(3)
	check(main.settings.username == "max" and main.menu.page == "settings", "the name can be changed in settings: %s" % main.settings.username)
	await save("t_settings")
	print("%d failed" % failures)
	quit(1 if failures else 0)


## Everyone may choose again after a round, and the next one is flown with that.
func _between_rounds(friend: Dictionary) -> void:
	var heard := []
	other.news.connect(func(events: Array) -> void: heard.append_array(events))
	var duel: Duel = main.session.duel
	duel.fighters[1].hull = 0.0
	await until(func() -> bool: return main.menu.page == "pick", 6.0)
	await frames(3)
	check(main.menu.page == "pick" and duel.phase == Duel.Phase.BREAK and main.session.duel == duel, "after a round there is time to choose again: %s" % main.menu.page)
	check(main.net.pick_left > 13.0 and main.net.pick_left <= 15.0 and main.stage.visible and not main.hud.visible, "for 15 seconds: %.1f" % main.net.pick_left)
	check(at() == "ready", "Ready is one press away: %s" % at())
	await until(func() -> bool: return other.picking())
	check(other.picking() and heard.any(func(e: Dictionary) -> bool: return e.type == "break"), "the friend is told")
	await save("t_break")
	await tap(KEY_ESCAPE)
	check(main.menu.page == "pause", "Esc opens the match menu, and the match is not called off")
	other.update_me(friend, true)
	await create_timer(0.3).timeout
	check(main.menu.page == "pause", "which stays open while others choose")
	await tap(KEY_ESCAPE)
	check(main.menu.page == "pick" and main.net.picking(), "and Esc goes back to choosing")
	main.menu._find_key("ship").grab_focus()
	var before: String = main.settings.ship
	await tap(KEY_RIGHT)
	await frames(3)
	friend = friend.duplicate()
	friend.merge({"ship": "skua", "guns": ["scatter", "scatter"]}, true)
	other.update_me(friend, false)
	await press("Ready")
	await until(func() -> bool: return duel.phase == Duel.Phase.COUNTDOWN)
	await frames(3)
	check(duel.round_index == 1 and duel.score == ([1, 0] as Array[int]) and main.menu.page == "" and main.hud.visible and not main.stage.visible, "once both are ready the next round begins, and the score stays")
	check(main.settings.ship != before and duel.fighters[0].stats.id == main.settings.ship and duel.fighters[1].stats.id == "skua" and duel.fighters[1].guns.size() == 2 and duel.fighters[1].guns[0] == "scatter", "with the new ships: %s and %s" % [duel.fighters[0].stats.id, duel.fighters[1].stats.id])
	check(duel.fighters[1].hull == duel.fighters[1].stats.hull and main.session._models.size() == 2 and main.session.visible and not main.session.menu_open, "whole, and in view")
	var rounds := heard.filter(func(e: Dictionary) -> bool: return e.type == "round")
	check(rounds.size() == 1 and rounds[0].index == 1 and rounds[0].ships[0].ship == main.settings.ship, "the friend hears who flies what")
	await save("t_round_two")
	await until(func() -> bool: return duel.phase == Duel.Phase.FIGHT)
	duel.fighters[0].hull = 0.0
	await until(func() -> bool: return main.menu.page == "pick", 6.0)
	main.net.pick_left = 0.2
	await until(func() -> bool: return duel.phase == Duel.Phase.COUNTDOWN)
	check(duel.round_index == 2 and duel.score == ([1, 1] as Array[int]), "or when the time is over")
	await until(func() -> bool: return duel.phase == Duel.Phase.FIGHT)
	duel.fighters[0].hull = 0.0
	duel.fighters[1].hull = 0.0
	await until(func() -> bool: return main.menu.page == "pick", 6.0)
	check(duel.phase == Duel.Phase.BREAK, "a third time, and now the friend leaves")


## All the multiplayer pages with nothing but a controller.
func _by_controller() -> void:
	await pad(JOY_BUTTON_DPAD_DOWN)
	check(main.controls.using_pad, "a controller takes over")
	main.menu.show_lobbies()
	await frames(2)
	await pad(JOY_BUTTON_A)
	check(main.menu.page == "lobby" and at() == "mode", "A creates a lobby: %s" % at())
	await pad(JOY_BUTTON_DPAD_DOWN)
	check(at() == "size", "down is the next setting: %s" % at())
	await stick(JOY_AXIS_LEFT_X, 0.8)
	await frames(3)
	for value: float in [0.9, 1.0, 0.95, 0.7]:
		await stick(JOY_AXIS_LEFT_X, value)
	check(main.net.lobby.size == 2, "one push of the stick is one step: %d" % main.net.lobby.size)
	await stick(JOY_AXIS_LEFT_X, 0.0)
	await stick(JOY_AXIS_LEFT_X, -1.0)
	await stick(JOY_AXIS_LEFT_X, 0.0)
	check(main.net.lobby.size == 1, "and back: %d" % main.net.lobby.size)
	main.net.configure("fill", "rookie")
	await frames(3)
	await save("t_lobby_pad")
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(at() == "fill", "RB goes to the settings beside it: %s" % at())
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(at() == "start", "and to the buttons: %s" % at())
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(at() == "player 1", "and to the players: %s" % at())
	await stick(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await stick(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await frames(3)
	check(main.net.lobby.mode != "duel" and at() == "player 1", "RT is the next mode from anywhere: %s" % main.net.lobby.mode)
	await stick(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await stick(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await frames(3)
	check(main.net.lobby.mode == "duel", "and LT the one before: %s" % main.net.lobby.mode)
	main.net.configure("size", 1)
	await frames(3)
	await pad(JOY_BUTTON_LEFT_SHOULDER)
	check(at() == "start", "LB goes back to the buttons: %s" % at())
	var seen := [at()]
	for i in 3:
		await pad(JOY_BUTTON_DPAD_DOWN)
		seen.append(at())
	check(seen == ["start", "ship", "switch", "watch"], "down goes through them: %s" % [seen])
	# Everyone for themselves: no sides to switch
	main.net.configure("mode", "solo")
	await frames(3)
	await save("t_lobby_solo")
	check(main.net.lobby.size == 4 and at() == "watch", "eight seats, and the button is kept: %s" % at())
	seen = []
	for i in 2:
		await pad(JOY_BUTTON_DPAD_UP)
		seen.append(at())
	check(seen == ["ship", "start"], "without a button to switch: %s" % [seen])
	main.net.configure("mode", "brawl")
	await frames(3)
	await save("t_lobby_brawl")
	check(main.net.lobby.size == 4 and main.menu._find_key("kills") != null and main.menu._find_key("wins") == null, "a free for all goes to a number of kills")
	main.net.configure("mode", "chase")
	await frames(3)
	check(main.net.lobby.size == 4 and main.menu._find_key("minutes") != null and main.menu._find_key("wins") == null, "a chase goes by the clock instead of rounds")
	main.net.configure("mode", "duel")
	await frames(3)
	check(main.net.lobby.size == 1, "a duel is one against one again")
	await pad(JOY_BUTTON_LEFT_SHOULDER)
	await pad(JOY_BUTTON_LEFT_SHOULDER)
	check(at() == "size", "LB goes back to the setting: %s" % at())
	seen = [at()]
	for i in 3:
		await pad(JOY_BUTTON_DPAD_DOWN if i < 2 else JOY_BUTTON_DPAD_UP)
		seen.append(at())
	await pad(JOY_BUTTON_DPAD_UP)
	await pad(JOY_BUTTON_DPAD_UP)
	seen.append(at())
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	seen.append(at())
	for i in 2:
		await pad(JOY_BUTTON_DPAD_DOWN)
		seen.append(at())
	check(["mode", "size", "map", "wins", "fill", "open", "password"].all(func(k: String) -> bool: return k in seen), "every setting can be reached: %s" % [seen])
	main.menu._find_key("password").grab_focus()
	await pad(JOY_BUTTON_A)
	await frames(3)
	check(main.menu.page == "ask", "A asks for the password")
	for button: JoyButton in [JOY_BUTTON_A, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_A, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_A, JOY_BUTTON_A, JOY_BUTTON_X]:
		await pad(button)
	var line: LineEdit = main.menu._frame.find_children("*", "LineEdit", true, false)[0]
	check(line.text == "QWS", "which can be picked key by key: %s" % line.text)
	await save("t_keys")
	await pad(JOY_BUTTON_START)
	await frames(3)
	check(main.menu.page == "lobby" and main.net._password == "QWS" and main.net.lobby.locked, "and set")
	other.join("127.0.0.1", main.net.lobby.port, {"name": "Rex", "ship": "skua", "guns": ["pulse", "pulse"], "skin": "magma"}, "qws")
	await until(func() -> bool: return other.in_lobby())
	check(other.in_lobby(), "capitals do not matter to who types it")
	await frames(3)
	check(at() == "start", "and Start is next: %s" % at())
	await pad(JOY_BUTTON_A)
	await frames(3)
	check(main.menu.page == "pick" and at() == "ready", "the match can be started")
	await pad(JOY_BUTTON_DPAD_DOWN)
	check(at() == "ship", "down is the ship: %s" % at())
	await stick(JOY_AXIS_LEFT_X, 1.0)
	var ship: String = main.settings.ship
	await stick(JOY_AXIS_LEFT_X, 0.9)
	check(main.settings.ship == ship, "one push is one ship")
	await stick(JOY_AXIS_LEFT_X, 0.0)
	await pad(JOY_BUTTON_DPAD_UP)
	check(at() == "ready", "up is Ready: %s" % at())
	await pad(JOY_BUTTON_A)
	await frames(3)
	check(not main.net.me().choosing, "which A presses")
	await pad(JOY_BUTTON_B)
	await pad(JOY_BUTTON_B)
	await frames(3)
	check(main.menu.page == "lobby", "B takes it back, and then calls it off: %s" % main.menu.page)
	main.net.configure("wins", 1)
	main.net.configure("fill", "empty")
	main.net.configure("map", "random")
	for n in 2:
		main.net.start_match() if n == 0 else await pad(JOY_BUTTON_A)
		await until(func() -> bool: return main.menu.page == "pick" and other.picking())
		check(main.menu.page == "pick" and other.picking() and main.stage.visible, "A on Run it back gives everyone time to choose" if n else "a match with one round")
		main.net.pick_left = 0.0
		await until(func() -> bool: return main.session.running and main.session.duel.phase == Duel.Phase.FIGHT, 10.0)
		check(main.session.duel.score == ([0, 0] as Array[int]) and main.session.duel.fighters.size() == 2, "it starts from nothing")
		main.session.duel.fighters[1].hull = 0.0
		await until(func() -> bool: return main.menu.page == "results", 8.0)
		await frames(3)
		check(root.gui_get_focus_owner() == main.menu._run_back, "at the end Run it back is one press away")
	await save("t_run_back")
	await pad(JOY_BUTTON_DPAD_RIGHT)
	await pad(JOY_BUTTON_A)
	await frames(3)
	check(main.menu.page == "lobby", "and Back to lobby next to it: %s" % main.menu.page)
	await pad(JOY_BUTTON_B)
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_A)
	await frames(2)
	check(main.menu.page == "lobbies", "B leaves, after a question: %s" % main.menu.page)
	other.host({"name": "Rex", "ship": "skua", "guns": ["pulse", "pulse"], "skin": "magma"})
	await until(func() -> bool: return main.net.found.size() > 0)
	await frames(4)
	main.menu._find_key("create").grab_focus()
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_DPAD_RIGHT)
	check(at().begins_with("lobby"), "right goes to the lobbies found: %s" % at())
	await pad(JOY_BUTTON_DPAD_LEFT)
	check(at() == "create", "left goes back: %s" % at())
	await pad(JOY_BUTTON_DPAD_RIGHT)
	await pad(JOY_BUTTON_A)
	await until(func() -> bool: return main.menu.page == "lobby")
	check(main.menu.page == "lobby" and main.net.role == Net.Role.GUEST, "A joins")
	await pad(JOY_BUTTON_LEFT_SHOULDER)
	await save("t_guest_pad")
	await pad(JOY_BUTTON_B)
	check(main.menu.page == "lobbies", "B leaves it")
	other.leave()
	await tap(KEY_ESCAPE)
