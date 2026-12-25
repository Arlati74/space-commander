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


func type(text: String) -> void:
	for c in text:
		await tap(OS.find_keycode_from_string(c.to_upper()), c.unicode_at(0))


func press(text: String) -> void:
	for b in main.menu.find_children("*", "Button", true, false):
		if not b.is_queued_for_deletion() and (b.text == text or b is OptionRow and b.title == text):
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
	await press("MULTIPLAYER")
	check(main.menu.page == "lobbies", "Multiplayer lists lobbies")
	await press("CREATE LOBBY")
	check(main.menu.page == "lobby" and main.net.is_host(), "a lobby opens")
	await save("t_lobby_new")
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
	await press("PASSWORD")
	check(main.menu.page == "ask", "the password is typed in")
	await type("abc")
	await tap(KEY_ENTER)
	await frames(4)
	check(main.menu.page == "lobby" and main.net.lobby.locked, "and set")
	other.join("127.0.0.1", main.net.lobby.port, friend, "abc")
	await until(func() -> bool: return other.in_lobby())
	await frames(4)
	check(main.net.lobby.members.size() == 2, "a friend joins with it")
	await press("CHANGE SHIP")
	check(main.menu.page == "ships", "the ship can be changed")
	await until(func() -> bool: return other.lobby.members[0].choosing)
	check(other.lobby.members[0].choosing, "others see that")
	await tap(KEY_RIGHT)
	await tap(KEY_ENTER)
	await press("READY")
	check(main.menu.page == "lobby" and main.net.me().ship == "kestrel" and not main.net.me().choosing, "and Ready comes back to the lobby: %s" % main.menu.page)
	await save("t_lobby_two")
	await press("START MATCH")
	await frames(3)
	check(main.menu.page == "pick" and not main.session.running, "first there is time to choose: %s" % main.menu.page)
	await until(func() -> bool: return other.picking())
	check(other.picking(), "for the friend too")
	await save("t_pick_kestrel")
	await tap(KEY_RIGHT)
	await frames(3)
	check(main.settings.ship != "kestrel" and main.menu._focused_key() == "ship", "right takes the next ship: %s" % main.settings.ship)
	await tap(KEY_DOWN)
	await tap(KEY_RIGHT)
	await until(func() -> bool: return other.lobby.members[0].ship == main.settings.ship)
	check(other.lobby.members[0].guns == main.net.me().guns and other.lobby.members[0].choosing, "the friend sees it")
	await save("t_pick")
	await press("READY")
	await frames(3)
	await until(func() -> bool: return not other.lobby.members[0].choosing)
	check(not other.lobby.members[0].choosing and not main.session.running, "ready, but not alone")
	await save("t_pick_ready")
	await tap(KEY_ESCAPE)
	await frames(3)
	check(main.menu.page == "pick" and main.net.me().choosing, "Esc takes that back")
	await press("READY")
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
	other.leave()
	await until(func() -> bool: return main.menu.page == "results")
	check(main.menu.page == "results" and main.session.duel.score.size() == 2, "a friend who leaves gives up the match")
	await save("t_walkover")
	await press("BACK TO LOBBY")
	check(main.menu.page == "lobby" and not main.net.lobby.playing and main.net.lobby.members.size() == 1, "and the lobby is open again")
	await tap(KEY_ESCAPE)
	check(main.menu.page == "lobbies" and not main.net.in_lobby(), "Esc leaves it")

	# Joining
	other.host(friend)
	other.set_password("key")
	await until(func() -> bool: return main.net.found.size() > 0)
	await frames(4)
	await save("t_lobbies")
	var entry: Array = main.menu._frame.get_children().filter(func(b: Node) -> bool: return b is Button and str(b.get_meta("key", "")).begins_with("lobby"))
	check(entry.size() == 1, "the friend's lobby is listed")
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
	check(main.menu.page == "title", "Esc goes to the title")

	# The name in settings
	main.menu.show_settings(main.menu.show_title)
	await frames(2)
	await press("PILOT NAME")
	await type("max")
	await tap(KEY_ENTER)
	await frames(3)
	check(main.settings.username == "max" and main.menu.page == "settings", "the name can be changed in settings: %s" % main.settings.username)
	await save("t_settings")
	print("%d failed" % failures)
	quit(1 if failures else 0)
