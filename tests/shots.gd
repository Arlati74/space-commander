extends SceneTree
## Takes pictures of the running game. Needs a display (xvfb-run is enough).
## godot --path . -s tests/shots.gd -- OUTPUT_FOLDER

var main: Node
var out := ""


func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	_run.call_deferred()


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	main.settings.path = "user://shots.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://shots.cfg"))
	main.settings.fullscreen = false
	root.add_child(main)
	await process_frame
	main.set_physics_process(false)
	main.set_paused(false)
	await shot("1_cockpit", Vector3(0, 0, 1500), Vector3(0, 0, -300), {"z": 0.0}, 1)
	await shot("2_cockpit_turn", Vector3(150, 20, 900), Vector3(400, 60, 400), {"z": 1.0, "yaw": 0.7, "roll": 0.4}, 100)
	main.settings.cockpit_view = false
	main._apply_settings()
	await shot("3_chase_boost", Vector3(-60, 60, 420), Vector3(0, 40, -300), {"z": 1.0, "boost": true}, 60)
	await shot("4_chase_drift", Vector3(500, 100, 300), Vector3(-600, 100, -900), {"z": 1.0, "yaw": 0.9, "pitch": 0.4, "coupled": false}, 130)
	await shot("5_chase_idle", Vector3(-500, 0, 800), Vector3(-900, 60, -60), {}, 20)
	main.set_process(false)
	main._hud.visible = false
	var angles := [Vector3(16, 7, -16), Vector3(-14, 10, 17), Vector3(0, 26, 2), Vector3(18, 1, 0)]
	for i in angles.size():
		main._camera.transform = Transform3D(Basis.IDENTITY, main.ship.position + angles[i]).looking_at(main.ship.position, Vector3.UP if i != 2 else Vector3.FORWARD)
		await save("6_model_%d" % i)
	main.set_process(true)
	main._hud.visible = true
	main.set_paused(true)
	await save("7_menu")
	quit()


func shot(name: String, from: Vector3, toward: Vector3, keys: Dictionary, ticks: int) -> void:
	main.reset_ship()
	main.ship.position = from
	main.ship.rotation = Basis.looking_at(toward - from).get_rotation_quaternion()
	main._chase_rotation = main.ship.rotation
	var i := ShipInput.new()
	i.thrust.z = keys.get("z", 0.0)
	i.turn = Vector3(keys.get("pitch", 0.0), keys.get("yaw", 0.0), keys.get("roll", 0.0))
	i.boost = keys.get("boost", false)
	i.coupled = keys.get("coupled", true)
	main.pilot.cursor = Vector2(i.turn.y, -i.turn.x)
	main.pilot.coupled = i.coupled
	for t in ticks:
		main.simulate(i, 1.0 / 60.0)
		main._place_camera(Transform3D(Basis(main.ship.rotation), main.ship.position), 1.0 / 60.0)
	main._old_position = main.ship.position
	main._old_rotation = main.ship.rotation
	for f in 12: # let the flames settle without the chase camera catching up
		main._model.show_thrust(main.ship, 0.05)
	await save(name)


func save(name: String) -> void:
	for f in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("saved ", name)
