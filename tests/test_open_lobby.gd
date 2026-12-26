extends "res://tests/test_lobby.gd"
## Lobbies open to everyone, through the menus, with the service on this machine:
## (in a copy of meeting/) npx wrangler dev --port 8787
## SPACE_COMMANDER_MEETING=ws://127.0.0.1:8787 godot --path . -s tests/test_open_lobby.gd -- PICTURE_FOLDER   (needs a display)


func listed(who: Net, name: String) -> Array:
	return who.online.lobbies.filter(func(l: Dictionary) -> bool: return l.name == name)


func _run() -> void:
	if not Internet.meeting().begins_with("ws://127."):
		print("set SPACE_COMMANDER_MEETING first")
		quit(1)
		return
	main = load("res://main.tscn").instantiate()
	main.settings.path = "user://test_open_lobby.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_open_lobby.cfg"))
	main.settings.fullscreen = false
	main.settings.launch_scene = false
	main.settings.username = "Nova"
	root.add_child(main)
	await frames(6)
	other = Net.new()
	root.add_child(other)
	other.search(true)
	var friend := {"name": "Rex", "ship": "condor", "guns": ["cannon", "cannon", "pulse", "pulse"], "skin": "magma", "number": 27}

	# Hosting
	await press("Play")
	await press("Multiplayer")
	await press("Create lobby")
	await until(func() -> bool: return main.net.lobby.code != "")
	check(not main.net.lobby.open, "a new lobby needs its code")
	await create_timer(5.0).timeout
	check(listed(other, "Nova's lobby").is_empty(), "and is not in the list")
	await save("open_with_code")
	await press("Who can join")
	check(main.net.lobby.open, "it can be opened to anyone")
	await save("open_anyone")
	await until(func() -> bool: return listed(other, "Nova's lobby").size() == 1, 8.0)
	check(listed(other, "Nova's lobby").size() == 1, "then others see it")
	main.net.configure("mode", "race")
	await until(func() -> bool: return listed(other, "Nova's lobby")[0].mode == "race", 8.0)
	check(listed(other, "Nova's lobby")[0].map == Planets.RANDOM, "with what it plays")
	await save("open_race")
	var before: Array = listed(other, "Nova's lobby")
	other.join_code(before[0].code, friend)
	await until(func() -> bool: return other.in_lobby(), 12.0)
	check(other.in_lobby() and main.net.lobby.members.size() == 2, "someone who saw it joins without typing")
	other.leave()
	other.search(true)
	await press("Who can join")
	await create_timer(6.0).timeout
	check(listed(other, "Nova's lobby").is_empty(), "closed again, it leaves the list")
	await press("Who can join")
	await until(func() -> bool: return listed(other, "Nova's lobby").size() == 1, 8.0)
	main.menu._leave_lobby()
	await until(func() -> bool: return listed(other, "Nova's lobby").is_empty(), 8.0)
	check(listed(other, "Nova's lobby").is_empty(), "and so it does when the host goes")

	# Joining, from hosts that are not on this network
	other.search(false)
	var hosts: Array[Net] = [other, Net.new(), Net.new()]
	for i in 3:
		if i > 0:
			root.add_child(hosts[i])
		hosts[i].host(friend.merged({"name": ["Rex", "Zoe", "Captain Longname"][i]}, true))
		hosts[i]._answer.close()
		hosts[i]._answer = null
		hosts[i].configure("open", true)
	hosts[1].configure("mode", "race")
	hosts[1].configure("size", 3)
	hosts[2].set_password("key")
	await until(func() -> bool: return listed(main.net, "Rex's lobby").size() == 1 and listed(main.net, "Zoe's lobby").size() == 1 and main.net.online.lobbies.size() == 3, 12.0)
	await frames(4)
	await save("open_list")
	var entry: Array = main.menu._frame.get_children().filter(func(b: Node) -> bool: return b is Button and str(b.get_meta("key", "")) == "lobby %d" % hosts[0]._uid)
	check(entry.size() == 1, "open lobbies are in the menu")
	entry[0].grab_focus()
	await tap(KEY_ENTER)
	await until(func() -> bool: return main.menu.page == "lobby", 12.0)
	check(main.menu.page == "lobby" and main.net.role == Net.Role.GUEST, "one press gets in: %s" % main.menu.page)
	await save("open_guest")
	print("%d failed" % failures)
	quit(1 if failures else 0)
