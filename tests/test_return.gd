extends SceneTree
## Coming back after being shot down, in every mode: the view must be the player's own again,
## not the narrow lens that filmed the wreck.
## godot --headless --fixed-fps 60 --path . -s tests/test_return.gd

const LENS := 105.0

var main: Node
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


func frames(count: int) -> void:
	for n in count:
		await physics_frame
		await process_frame


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	main.settings.path = "user://test_return.cfg"
	main.settings.username = "Tester"
	main.settings.fullscreen = false
	main.settings.launch_scene = false
	main.settings.fov = LENS
	root.add_child(main)
	await frames(5)
	for view: bool in [true, false]:
		main.settings.cockpit_view = view
		main.menu.start_practice.emit("relay", true)
		await _fall("free flight")
		main.menu.start_practice.emit("mesa", true)
		await _fall("low flying")
		for mode: String in ["brawl", "mission", "chase"]:
			await _lobby(mode)
			await _fall(mode)
	print("%d failed" % failures)
	main.queue_free()
	await process_frame
	quit(1 if failures else 0)


func _lobby(mode: String) -> void:
	main.menu.create_lobby()
	var net: Net = main.net
	net.configure("mode", mode)
	net.configure("fill", "cadet")
	net.start_match()
	await frames(5)
	main.menu.set_ready(true)
	for n in 60 * 30:
		await frames(1)
		var s: Session = main.session
		if s.running and s.duel and s.duel.phase == Duel.Phase.FIGHT:
			return


func _fall(what: String) -> void:
	var s: Session = main.session
	await frames(30)
	what += " (%s)" % ("cockpit" if main.settings.cockpit_view else "from behind")
	if not s.running or s.duel == null or not s.flying():
		check(false, what + " runs")
		main._leave()
		return
	if s.duel is Race:
		s.duel._lose(s.me, "crash")
	else:
		s.duel._destroyed(s.me, -1)
	for e: Dictionary in s.duel.events.duplicate(): # the next step starts with an empty list
		if e.type == "destroyed":
			s._show_event(e)
	await frames(20)
	check(not s.flying() and main.camera.fov < 70.0, "%s: the wreck is filmed close up, %.0f degrees" % [what, main.camera.fov])
	for n in 60 * 8:
		await frames(1)
		if s.flying():
			break
	await frames(2)
	check(s.flying(), what + ": the pilot comes back")
	check(main.camera.fov >= LENS - 0.1 and main.camera.fov < LENS + 13.0, "%s: with their own view at once, %.0f degrees" % [what, main.camera.fov])
	main._leave()
	await frames(5)
