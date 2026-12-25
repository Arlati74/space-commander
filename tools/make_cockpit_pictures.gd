extends SceneTree
## Pictures from the pilot's seat, to judge the cockpit and its screens. Needs a display.
## godot --path . --resolution 2880x1920 -s tools/make_cockpit_pictures.gd -- FOLDER [real] [fov=110] SHIP:PLACE ...
## PLACE is a map or a planet; add + for a team match, ! for a hard fight, ~ for the chase view.

var main: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var folder := args[0]
	main = load("res://main.tscn").instantiate()
	main.settings.path = "user://cockpit_pictures.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://cockpit_pictures.cfg"))
	main.settings.username = "GEORGE"
	main.settings.fullscreen = false
	main.settings.launch_scene = false
	main.settings.show_help = "help" in args
	main.settings.realistic = "real" in args
	main.settings.fov = 110.0
	for a in args:
		if a.begins_with("fov="):
			main.settings.fov = a.trim_prefix("fov=").to_float()
	main.settings.save_file()
	root.add_child(main)
	for n in 4:
		await process_frame
	for shot in args.slice(1):
		if shot.contains(":"):
			await _take(shot, folder)
	main.queue_free()
	await process_frame
	quit()


func _take(shot: String, folder: String) -> void:
	seed(4)
	var ship := shot.get_slice(":", 0)
	var place := shot.get_slice(":", 1)
	main.settings.cockpit_view = not place.contains("~")
	main.settings.ship = ship
	var map := place.replace("+", "").replace("!", "").replace("~", "")
	var low := Planets.knows(map)
	main._play("" if low or place.contains("free") else "kestrel", map.replace("free", ""), false)
	var s: Session = main.session
	s._ais.clear()
	s.controls.using_pad = true
	for n in 4:
		await physics_frame
	var me := s.mine()
	if s.duel.phase == Duel.Phase.COUNTDOWN:
		s.duel.phase = Duel.Phase.FIGHT
	me.shield = me.stats.shield * 0.62
	me.hull = me.stats.hull * 0.86
	me.energy = 0.71
	me.flight.boost_level = 0.45
	me.since_hit = 0.0
	if low:
		s.low.score = 12850.0
		s.low.combo = 3
		s.low.combo_left = 2.9
		s.run = 7400.0
		me.flight.velocity = me.flight.forward() * me.stats.cruise_speed * 1.15
	elif s.duel.fighters.size() > 1:
		s.duel.score[0] = 1
		var foe := s.duel.fighters[1]
		foe.shield = foe.stats.shield * 0.35
		foe.hull = foe.stats.hull * 0.8
		var ahead := me.flight.rotation
		foe.flight.position = me.flight.position + ahead * Vector3(16, 13, -130)
		foe.flight.rotation = ahead * Quaternion.from_euler(Vector3(0.35, 0.9, 0.5))
		foe.flight.velocity = ahead * Vector3(-20, 14, -60)
		me.flight.velocity = me.flight.forward() * 118.0
	for n in 3:
		await physics_frame
	s._sway = Vector3(0, 0, 0.02)
	for n in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(shot.replace(":", "_").replace("~", "chase").replace("!", "") + ".png"))
	main._leave()
	await process_frame
