extends SceneTree
## The leaderboards, against a service on this machine (see meeting/README.md).
## SPACE_COMMANDER_MEETING=ws://127.0.0.1:8787 godot --path . -s tests/test_scores.gd -- PICTURE_FOLDER   (needs a display)

const FILE := "user://test_scores.cfg"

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


func until(done: Callable) -> void:
	var start := Time.get_ticks_msec()
	while not done.call() and Time.get_ticks_msec() - start < 15000:
		await process_frame


func press(id: JoyButton) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = id
		e.pressed = down
		Input.parse_input_event(e)
		await frames(2)


func save(name: String) -> void:
	await frames(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))


func known(board: String) -> Dictionary:
	return main.scores.boards.get(board, {})


## Another pilot, as another copy of the game would send them.
func rival(n: int, title: String, results: Dictionary) -> void:
	var request := HTTPRequest.new()
	root.add_child(request)
	request.request(Scores.address(), [], HTTPClient.METHOD_POST, JSON.stringify({"key": "%032x" % n, "name": title, "scores": results}))
	await request.request_completed
	request.queue_free()


func _run() -> void:
	check(Internet.meeting().begins_with("ws://127."), "not talking to the real service")
	if failures:
		quit(1)
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	var names := ["Nova", "Rook", "Vesper", "Halcyon", "Jett", "Moth", "Kestrel", "Quill", "Onyx", "Sable", "Tarn"]
	for i in names.size():
		await rival(i + 1, names[i], {"score:mesa": 240000 - i * 17350, "run:mesa": 91000 - i * 6100, "lap:relay": 41.2 + i * 1.37})
	main = load("res://main.tscn").instantiate()
	main.settings.path = FILE
	main.settings.fullscreen = false
	main.settings.launch_scene = false
	main.settings.username = "Tester"
	main.settings.best_scores = {"mesa": 152000}
	main.settings.best_runs = {"mesa": 2000.0}
	root.add_child(main)
	var scores: Scores = main.scores
	await until(func() -> bool: return scores._sent != "" and scores._sender.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED)
	check(main.settings.pilot_key.length() == 32, "a key was made")
	await save("title")

	# To the page on the controller alone
	for i in 2:
		await press(JOY_BUTTON_DPAD_DOWN)
	await press(JOY_BUTTON_A)
	check(main.menu.page == "scores", "the page opens: %s" % main.menu.page)
	await until(func() -> bool: return not known("score:mesa").is_empty())
	var board := known("score:mesa")
	check(board.top.size() == 10 and board.me.rank == 7 and board.pilots == 12, "the earlier best was sent: %s" % [board.me])
	await save("scores")
	await press(JOY_BUTTON_RIGHT_SHOULDER)
	await until(func() -> bool: return not known("run:mesa").is_empty())
	check(known("run:mesa").me.rank == 12, "RB goes to the distances, where the own place is below the ten")
	await save("runs")
	await press(JOY_BUTTON_DPAD_DOWN)
	await until(func() -> bool: return not known("run:frost").is_empty())
	check(known("run:frost").top.is_empty(), "nobody on the next planet")
	await save("empty")
	await press(JOY_BUTTON_RIGHT_SHOULDER)
	await until(func() -> bool: return not known("lap:relay").is_empty())
	check(known("lap:relay").top[0].name == "Nova" and known("lap:relay").me.is_empty(), "laps, the shortest first")
	await save("laps")
	await press(JOY_BUTTON_B)
	check(main.menu.page == "title", "B goes back")

	# A new best while playing
	main._play("", "relay")
	await frames(5)
	var arena: Arena = main.session.world.arena
	main.session.lap = 39.5
	main.session.next_gate = 0
	main.session.mine().flight.position = arena.gates[0].origin - arena.gates[0].basis.z * 5.0
	main.session._step_course(arena.gates[0].origin + arena.gates[0].basis.z * 5.0, 0.01)
	check(main.settings.best_lap("relay") > 39.0, "a lap was flown")
	await until(func() -> bool: return "lap:relay" in scores._sent and scores._sender.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED)
	await frames(5)
	scores.look_at("lap:relay")
	await until(func() -> bool: return not known("lap:relay").is_empty())
	check(known("lap:relay").me.get("rank") == 1, "it leads the board at once: %s" % [known("lap:relay").me])

	# A new name, then no sharing
	main._leave()
	main.settings.username = "Renamed"
	main.menu.show_title()
	await until(func() -> bool: return "Renamed" in scores._sent and scores._sender.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED)
	await frames(5)
	scores.look_at("lap:relay")
	await until(func() -> bool: return not known("lap:relay").is_empty())
	check(known("lap:relay").top[0].name == "Renamed", "a new name shows")
	main.settings.share_scores = false
	main.menu.show_title()
	await until(func() -> bool: return main.settings.pilot_key == "")
	scores.boards.clear()
	scores.look_at("lap:relay")
	await until(func() -> bool: return not known("lap:relay").is_empty())
	check(known("lap:relay").top[0].name == "Nova" and known("lap:relay").pilots == 11, "not sharing takes the results down")

	# Without a connection
	OS.set_environment("SPACE_COMMANDER_MEETING", "ws://127.0.0.1:9")
	scores.boards.clear()
	main.menu.show_scores()
	await until(func() -> bool: return not known("lap:relay").is_empty())
	check(known("lap:relay").failed, "no connection is noticed")
	await save("offline")
	check(Scores._read({"top": [5, {"name": 3}, {"name": "A", "value": 1.0, "rank": 1.0}], "me": "x"}).top.size() == 1, "answers in a wrong shape are survived")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	print("%d failed" % failures)
	quit(1 if failures else 0)
