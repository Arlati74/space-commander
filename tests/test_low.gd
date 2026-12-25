extends SceneTree
## Low flying in the real game: menu, long flight, crash and restart.
## Needs a display. godot --path . -s tests/test_low.gd -- PICTURE_FOLDER

var main: Node
var out := ""
var failures := 0
var _crash_now := false


func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


func save(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))


func press(text: String) -> void:
	for b: Button in main.menu.find_children("*", "Button", true, false):
		if b.text == text and not b.is_queued_for_deletion():
			b.pressed.emit()
			return
	check(false, "there is a button " + text)


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	main.settings.path = "user://test_low.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_low.cfg"))
	main.settings.username = "NOVA"
	main.settings.fullscreen = false
	main.settings.launch_scene = false
	main.settings.cockpit_view = false
	main.settings.save_file()
	root.add_child(main)
	for n in 6:
		await process_frame
	main.menu.show_title()
	press("LOW FLYING")
	await process_frame
	check(main.menu.page == "ships", "low flying asks for a ship")
	await save("low_ships")
	for tile: Button in main.menu.find_children("*", "Button", true, false):
		if tile.has_focus():
			tile.pressed.emit()
	await process_frame
	check(main.menu.page == "maps", "and then for a planet")
	await save("low_planets")
	check(main.get_viewport().gui_get_focus_owner().get_parent().find_children("*", "Button", true, false)[0].has_focus(), "random comes first")
	seed(4) # always the same land
	main.get_viewport().gui_get_focus_owner().pressed.emit()
	await process_frame
	var session: Session = main.session
	check(session.running and session.land != null, "choosing one starts the flight")
	var land := session.land
	var view: SurfaceView = main.world.view
	session.fly = func(duel: Duel, _dt: float) -> ShipInput:
		if _crash_now:
			var dive := ShipInput.new()
			dive.turn.x = -1.0
			dive.thrust.z = 1.0
			return dive
		return CanyonPilot.think(land, duel.fighters[0].flight, true)
	# Fly on past the point where the world is moved, watching for jumps.
	var worst := 0.0
	var last := land.shift() + session.mine().flight.position
	var moved := false
	var alive := true
	var tick := Engine.get_physics_frames()
	var most_passed := 0
	for n in 60 * 40: # longer than 16 s only if a crash on the way took up time
		if n > 60 * 16 and moved:
			break
		await physics_frame
		var now := land.shift() + session.mine().flight.position
		if session.mine().is_alive() and alive: # a new start after a crash is meant to jump
			var passed := Engine.get_physics_frames() - tick # more than one after a picture
			worst = maxf(worst, now.distance_to(last) / maxi(passed, 1))
			most_passed = maxi(most_passed, passed)
		last = now
		tick = Engine.get_physics_frames()
		alive = session.mine().is_alive()
		moved = moved or land.origin != Vector2i.ZERO
		if n % 240 == 239 and n < 60 * 16:
			await save("low_%d" % (n / 240))
	for n in 5: # the picture follows a move one frame later
		await process_frame
	check(moved, "the world was moved back under the ship")
	check(session.mine().flight.position.length() < Session.FAR_OUT + 100.0, "and the ship stays near zero")
	check(worst < 15.0, "without a jump: %.1f m in one step (up to %d steps between looks)" % [worst, most_passed])
	check(session.run > 2000.0 or session.mine().deaths > 0, "the canyon run counts: %.0f m, %d crashes" % [session.run, session.mine().deaths])
	var middle := view._middle
	check(view._pieces.has(middle) and view._steps[middle] == 1, "there is fine ground under the ship")
	var drawn: Vector3 = view._pieces[middle].position
	check(drawn.is_equal_approx(Vector3(middle.x, 0, middle.y) * SurfaceView.SIDE - land.shift()), "and it is drawn where it is solid")
	var before := session.mine().deaths
	var best := maxf(session.run, main.settings.best_run_on(land.planet))
	_crash_now = true
	for n in 60 * 8:
		await physics_frame
		if session.mine().deaths > before:
			break
	check(session.mine().deaths > before, "diving into the ground destroys the ship")
	main._command("fire")
	check(not session.mine().is_alive(), "a trigger that is still held skips nothing")
	_crash_now = false
	for n in 12:
		await physics_frame
	await save("low_crash")
	check(session.crash_age >= 0.0 and main.camera.position.distance_to(session._wreck.core.body.position) < 120.0, "the camera watches the wreck")
	for n in roundi(Session.WRECK_SECONDS * 60.0) + 10:
		await physics_frame
	check(session.mine().is_alive() and session.running, "and a new start follows")
	check(session.mine().flight.velocity.length() > 100.0 and land.in_canyon(session.mine().flight.position), "in a canyon, already moving")
	check(main.settings.best_run_on(land.planet) >= best, "the best run is kept: %.0f m" % main.settings.best_run_on(land.planet))
	check(main.settings.best_runs.keys() == [land.planet], "for this planet alone")
	_crash_now = true
	for n in 60 * 8:
		await physics_frame
		if not session.mine().is_alive():
			break
	_crash_now = false
	for n in 50:
		await physics_frame
	main._command("boost")
	check(not session.mine().is_alive(), "steering does not cut the film of the wreck short")
	main._command("fire")
	check(session.mine().is_alive() and session._effects._wrecks.is_empty(), "but the trigger does, and nothing is left lying about")
	for n in 30:
		await physics_frame
	# Gravity, flown by the real controls with nobody touching them
	var flown := session.fly
	session.fly = Callable()
	var ship := session.mine().flight
	ship.position.y = 1100.0
	ship.velocity = Vector3.ZERO
	for n in 60:
		await physics_frame
	check(absf(ship.position.y - 1100.0) < 0.5, "coupled, the ship holds its height: %.1f m" % (ship.position.y - 1100.0))
	main._command("couple")
	for n in 60:
		await physics_frame
	await save("low_falling")
	check(ship.position.y < 1090.0 and ship.velocity.y < -25.0, "decoupled, it falls: %.0f m, %.0f m/s" % [ship.position.y - 1100.0, ship.velocity.y])
	main._command("couple")
	for n in 90:
		await physics_frame
	check(ship.velocity.length() < 0.5, "and coupled again it catches itself")
	session.fly = flown
	main._pause()
	await process_frame
	await save("low_pause")
	press("RESTART")
	await process_frame
	check(session.land != land and session.land != null, "restarting brings a new planet")
	main._pause()
	press("MAIN MENU")
	await process_frame
	check(main.menu.page == "title" and session.land == null and main.world.view is SpaceView, "and the menu brings space back")
	main.menu.start_practice.emit("relay")
	for n in 20:
		await physics_frame
	check(session.land == null and session.mine().stats.cruise_speed < 200.0 and absf(main.camera.fov - main.settings.fov) < 0.1, "free flight in space is as before")
	print("%d failed" % failures)
	main.queue_free()
	await process_frame
	quit(1 if failures else 0)
