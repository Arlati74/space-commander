extends "res://tests/test_scores.gd"
## The list of who is online, against a service on this machine (see meeting/README.md).
## SPACE_COMMANDER_MEETING=ws://127.0.0.1:8787 godot --path . -s tests/test_online.gd -- PICTURE_FOLDER   (needs a display)

var others: Array[WebSocketPeer] = []


func other(name: String, doing: String, place := "") -> WebSocketPeer:
	var line := WebSocketPeer.new()
	line.connect_to_url(Internet.meeting() + "/online")
	await until(func() -> bool:
		line.poll()
		return line.get_ready_state() == WebSocketPeer.STATE_OPEN)
	line.send_text(JSON.stringify({"name": name, "doing": doing, "place": place, "looking": true}))
	others.append(line)
	return line


## What the last of the others sees Nova doing, or "" if they are not there.
func nova() -> String:
	var seen := ""
	for p: Dictionary in _list:
		if p.name == "Nova":
			seen = Online.words(p.doing, p.place)
	return seen


var _list: Array = []


func listen() -> void:
	for line in others:
		line.poll()
		while line.get_available_packet_count() > 0:
			_list = JSON.parse_string(line.get_packet().get_string_from_utf8()).pilots


func sees(what: String) -> bool:
	await until(func() -> bool:
		listen()
		return nova() == what)
	return nova() == what


func _run() -> void:
	if not Internet.meeting().begins_with("ws://127."):
		print("set SPACE_COMMANDER_MEETING first")
		quit(1)
		return
	main = load("res://main.tscn").instantiate()
	main.settings.path = "user://test_online.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_online.cfg"))
	main.settings.fullscreen = false
	main.settings.launch_scene = false
	main.settings.username = "Nova"
	root.add_child(main)
	await until(func() -> bool: return main.online.known)
	check(main.online.count == 1 and main.online.pilots[0].name == "Nova", "the pilot is online")
	await save("online_alone")
	await other("Rex", "duel", "SHATTERED DOME")
	await until(func() -> bool: return main.online.count == 2)
	check(main.online.count == 2, "someone who comes shows up")
	check(await sees("IN THE MENU"), "and sees the pilot too")
	await other("Zoe", "low", "SUNSET MEGACITY")
	await other("Captain Longname", "open")
	await other("Kim", "somethingnew")
	await until(func() -> bool: return main.online.count == 5)
	await save("online_some")
	for i in 6:
		await other("Pilot %d" % i, "watch", "FALLEN TITAN")
	await until(func() -> bool: return main.online.count == 11)
	await save("online_many")
	main.settings.realistic = true
	main._apply_settings()
	await save("online_realistic")
	main.settings.realistic = false
	main._apply_settings()

	main.menu.start_practice.emit("relay", true)
	check(await sees("FREE FLIGHT: " + Maps.title("relay")), "free flight: " + nova())
	main._leave()
	main.menu.start_practice.emit("frost", true)
	check(await sees("LOW FLYING: " + Planets.title("frost")), "low flying: " + nova())
	main._leave()
	main.menu.start_duel.emit("skua", "titan", true)
	check(await sees("DUEL VS AI: " + Maps.title("titan")), "a duel: " + nova())
	check(not JSON.parse_string(main.online._said).looking, "the list is not sent during a flight")
	main._leave()
	main.menu.create_lobby()
	check(await sees("IN A LOBBY"), "a lobby")
	main.net.configure("open", true)
	check(await sees("IN AN OPEN LOBBY"), "an open one")
	main.net.configure("map", "titan")
	main.net.configure("fill", "cadet")
	main.net.begin_match()
	check(await sees("DUEL: FALLEN TITAN"), "an online duel: " + nova())
	main._leave()
	main.net.leave()
	main.menu.create_lobby()
	main.net.configure("map", "titan")
	main.net.configure("fill", "cadet")
	main.net.watch(true)
	main.net.begin_match()
	check(await sees("WATCHING A MATCH: FALLEN TITAN"), "a spectator: " + nova())
	main.net.leave()
	main._leave()
	main.settings.show_online = false
	main.menu.show_title()
	check(await sees(""), "switched off, the pilot is hidden")
	await until(func() -> bool: return main.online.count == 10)
	check(main.online.known and main.online.count == 10, "but sees the others")
	await save("online_hidden")
	main.menu.show_settings(main.menu.show_title, 0, "Show me online")
	await save("online_setting")
	print("%d failed" % failures)
	quit(1 if failures else 0)
