extends SceneTree
## Plays the real game through real key and mouse events.
## godot --path . -s tests/test_controls.gd   (needs a display)

var main: Node
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func tap(code: Key) -> void:
	key(code, true)
	await ticks(2)
	key(code, false)
	await ticks(2)


func ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	main.settings.path = "user://test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test.cfg"))
	root.add_child(main)
	await ticks(5)
	main.set_paused(false)
	key(KEY_W, true)
	await ticks(60)
	check(main.ship.velocity.z < -40, "W flies forward: %s" % main.ship.velocity)
	key(KEY_W, false)
	key(KEY_D, true)
	await ticks(30)
	check(main.ship.velocity.x > 10, "D strafes right")
	key(KEY_D, false)
	var move := InputEventMouseMotion.new()
	move.relative = Vector2(200, 0)
	move.screen_relative = move.relative
	Input.parse_input_event(move)
	await ticks(30)
	check(main.pilot.cursor.x > 0.4, "the mouse moves the cursor")
	check(main.ship.forward().x > 0.05, "the ship turns toward it")
	await tap(KEY_C)
	check(not main.pilot.coupled, "C switches to decoupled")
	var v: Vector3 = main.ship.velocity
	await ticks(30)
	check(main.ship.velocity.is_equal_approx(v), "decoupled keeps drifting")
	key(KEY_X, true)
	await ticks(240)
	key(KEY_X, false)
	check(main.ship.velocity.length() < 0.1, "X brakes to a stop")
	await tap(KEY_V)
	check(not main.settings.cockpit_view and main._model.hull.visible, "V changes view")
	await tap(KEY_ESCAPE)
	check(main.paused and main._menu.visible, "Esc pauses")
	var at: Vector3 = main.ship.position
	key(KEY_W, true)
	await ticks(20)
	key(KEY_W, false)
	check(main.ship.position == at, "nothing moves while paused")
	main._menu.index = 6
	await tap(KEY_LEFT)
	check(main.settings.pixel_lines == 240 and main._screen.size.y <= 288, "picture size changes: %s" % main._screen.size)
	await tap(KEY_ESCAPE)
	await tap(KEY_R)
	check(main.ship.position.distance_to(main.arena.spawn.origin) < 1.0, "R resets the ship")
	for size: Vector2i in [Vector2i(1366, 768), Vector2i(1920, 1080), Vector2i(2560, 1080), Vector2i(3840, 2160)]:
		for lines: int in PauseMenu.RESOLUTIONS:
			var scale: int = maxi(1, roundi(float(size.y) / lines))
			check(absf(size.y / float(scale) - lines) < lines * 0.45, "%s at %d lines gives %d" % [size, lines, size.y / scale])
	# Fly a whole lap by hopping from gate to gate.
	main.set_physics_process(false)
	var idle := ShipInput.new()
	idle.coupled = false
	for n in main.arena.gates.size() + 1:
		var g: Transform3D = main.arena.gates[n % main.arena.gates.size()]
		main.ship.position = g.origin + g.basis.z
		main.ship.velocity = -g.basis.z * 150.0
		for t in 3:
			main.simulate(idle, 1.0 / 60.0)
	check(main.settings.best_lap > 0.0 and main._next_gate == 1, "a finished lap sets a best time")
	var again := GameSettings.new()
	again.path = "user://test.cfg"
	again.load_file()
	check(is_equal_approx(again.best_lap, main.settings.best_lap), "the best time is saved")
	print("%d failed" % failures)
	quit(1 if failures else 0)
