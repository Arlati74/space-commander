extends SceneTree
## Switches between the low-poly and the realistic style everywhere it can be done.
## Needs a display. godot --path . -s tests/test_style.gd -- PICTURE_FOLDER

var main: Node
var out := ""
var failures := 0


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


func row(text: String) -> OptionRow:
	for r in main.menu.find_children("*", "Button", true, false):
		if r is OptionRow and r.title == text and not r.is_queued_for_deletion():
			return r
	check(false, "there is a row " + text)
	return null


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	main.settings.path = "user://test_style.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_style.cfg"))
	main.settings.username = "NOVA"
	main.settings.fullscreen = false
	main.settings.launch_scene = false
	main.settings.show_help = false
	main.settings.cockpit_view = false
	main.settings.save_file()
	root.add_child(main)
	for n in 5:
		await process_frame
	main.menu.show_title()
	check(not Style.realistic and main.stage._model._material.shader.resource_path.ends_with("/hull.gdshader"), "low poly is the default")
	main.menu.show_settings(main.menu.show_title)
	row("Graphics style")._step(1)
	await process_frame
	check(Style.realistic and main.stage._model._material.shader.resource_path.ends_with("real_hull.gdshader"), "the settings switch to realistic")
	check(not main.world.view._solids.visible, "and the arena stays hidden behind the menu")
	main.menu._back.call()
	await save("style_title")
	var again := GameSettings.new()
	again.path = main.settings.path
	again.load_file()
	check(again.realistic, "the choice is kept")
	main.menu.open_hangar("title")
	await save("style_ships")
	main.menu.start_practice.emit("highland", true)
	var session: Session = main.session
	check(main.world.view is RealSurfaceView and session.land.spacing == 12.0, "low flying uses the realistic land")
	for n in 40:
		await physics_frame
	await save("style_low")
	# Switch in the middle of a flight, both ways
	for real: bool in [false, true]:
		main._pause()
		main.menu.show_settings(main.menu.show_title)
		await process_frame
		if real:
			await save("style_settings")
		var before := session.mine().flight.position
		row("Graphics style")._step(1)
		main._resume()
		check(Style.realistic == real and (main.world.view is RealSurfaceView) == real and session.land == main.world.arena, "switching in flight to %s" % ("realistic" if real else "low poly"))
		for n in 5:
			await physics_frame
		check(session.mine().is_alive() and session.mine().flight.position.distance_to(before) < 60.0, "keeps the flight going")
	main._leave()
	main.menu.start_duel.emit("condor", "relay", true)
	for n in 10:
		await physics_frame
	check(main.world.view._solids.visible and not main.world.view._gates.visible, "a duel shows the arena")
	for part: MeshInstance3D in main.world.view._far.get_children():
		var paint := part.material_override as ShaderMaterial
		if paint and paint.shader.resource_path.contains("_sky"):
			check(paint.render_priority == Material.RENDER_PRIORITY_MIN, "the sky is drawn before anything that glows")
	await save("style_duel")
	main._leave()
	main.menu.start_practice.emit("yard", true)
	main._pause()
	main.menu.show_settings(main.menu.show_title)
	row("Graphics style")._step(1)
	main._resume()
	check(not Style.realistic and main.world.view._gates.visible and main.world.view._solids.visible and session._models[0]._material.shader.resource_path.ends_with("/hull.gdshader"), "free flight switches back with its gates")
	await save("style_back")
	print("%d failed" % failures)
	main.queue_free()
	await process_frame
	quit(1 if failures else 0)
