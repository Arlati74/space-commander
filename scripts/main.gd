extends Node
## Joins the pieces: menus in the hangar, or a session with its HUD.

var settings := GameSettings.new()
var sounds := Sounds.new()
var controls := Controls.new(settings)
var net := Net.new()
var scores := Scores.new(settings)
var online := Online.new(settings)
var camera := Camera3D.new()
var world := World.new()
var stage := Stage.new()
var session: Session
var hud: Hud
var menu: FrontEnd

# The last offline match, for a rematch
var _foe_ship := ""
var _map := "random"
var _skill := ""
var _alone := false ## it was the mission


func _ready() -> void:
	randomize()
	settings.load_file()
	add_child(net)
	add_child(scores)
	add_child(online)
	add_child(world)
	add_child(stage)
	camera.near = 0.1
	camera.far = 12000.0
	add_child(camera)
	add_child(sounds)
	add_child(controls)
	session = Session.new(settings, world, camera, sounds, controls, net)
	add_child(session)
	hud = Hud.new(session)
	session.set_hud(hud)
	session.tape = Tape.new()
	add_child(session.tape)
	add_child(hud)
	menu = FrontEnd.new(settings, sounds, controls, net, scores, online)
	menu.stage = stage
	menu.over_match = func() -> bool: return not stage.visible
	add_child(menu)

	menu.preview.connect(stage.show_ship)
	menu.squad.connect(stage.show_squad)
	menu.settings_changed.connect(_apply_settings)
	menu.start_duel.connect(_play)
	menu.start_practice.connect(func(map: String, scene: bool) -> void: _play("", map, scene))
	menu.next_round.connect(session.next_round)
	menu.start_mission.connect(_fly_mission)
	menu.resume.connect(_resume)
	menu.restart.connect(func() -> void:
		if _alone:
			_fly_mission(false)
		else:
			_play(_foe_ship, _map, false))
	menu.leave.connect(func() -> void:
		net.leave()
		_leave())
	menu.back_to_lobby.connect(func() -> void:
		_show_stage()
		menu.return_to_lobby())
	menu.quit.connect(_quit)
	menu.wants_stage.connect(_show_stage)
	session.new_best.connect(scores.share)
	online.activity = _activity
	net.match_started.connect(func(spec: Dictionary) -> void:
		_enter_arena()
		session.begin_online(spec))
	session.broke.connect(func() -> void:
		hud.visible = false
		_enter_hangar()
		_free_mouse()
		menu.show_break(session.duel, session.me))
	session.resumed.connect(func() -> void:
		_enter_arena())
	net.closed.connect(func(reason: String) -> void:
		_show_stage()
		menu.show_lobbies(reason))
	session.finished.connect(func(won: bool) -> void:
		if session.online:
			net.match_over()
		_free_mouse()
		hud.visible = false
		var prize := {}
		if won and not session.online and session.race == null and session.mission == null:
			prize = settings.win_skin(session.mine().stats.id, _skill)
		menu.show_results(won, session.duel, session.me, session.online, prize))
	get_window().focus_exited.connect(_pause)
	controls.pressed.connect(_command)
	controls.device_changed.connect(_show_pointer)
	_apply_settings()
	_leave()


## `scene`: a new match opens with the pilot climbing aboard; a rematch does not.
func _play(foe_ship: String, map: String, scene := true) -> void:
	_foe_ship = foe_ship
	_map = map
	_skill = settings.skill
	_alone = false
	_enter_arena()
	session.begin(settings.ship, settings.loadout(), ShipStats.IDS.pick_random() if foe_ship == "random" else foe_ship, settings.skill, Planets.resolve(map) if Planets.knows(map) else Maps.resolve(map), scene and settings.launch_scene)


func _fly_mission(scene := true) -> void:
	_alone = true
	_enter_arena()
	session.begin_mission(settings.operation, settings.ship, settings.loadout(), settings.level, settings.wingmen, scene and settings.launch_scene)


## What this pilot is doing, for the list of who is online: see Online.words.
func _activity() -> Array:
	var looking := menu.page == "title"
	if session.duel == null:
		return [("open" if net.lobby.get("open") == true else "lobby") if net.in_lobby() else "menu", "", looking]
	var place := Planets.title(session.land.planet) if session.land else Maps.title(world.arena.map)
	var what := "mission" if session.mission else ("chase" if session.chase else "race" if session.race else "brawl" if session.brawl else "duel") if session.online else ("low" if session.land else "free") if session.duel.practice else "ai"
	return ["watch" if session.spectating() else what, place, looking]


func _enter_arena() -> void:
	menu.close()
	stage.visible = false
	world.visible = true
	camera.environment = null
	hud.visible = true
	camera.fov = settings.fov
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Clears the match away and goes back behind the menus.
func _show_stage() -> void:
	session.end()
	hud.visible = false
	world.use("relay") # lets go of the land of low flying
	world.view.show_gates(false)
	_enter_hangar()
	_free_mouse()


## The menus have their own place; the map of a match that goes on waits out of sight.
func _enter_hangar() -> void:
	if not stage.visible or camera.environment == null:
		stage.forget()
	stage.visible = true
	world.visible = false
	camera.environment = stage.environment()


func _leave() -> void:
	_show_stage()
	menu.show_title()


func _pause() -> void:
	if not session.running or session.menu_open:
		return
	if session.online:
		session.menu_open = true
	else:
		session.running = false
	_free_mouse()
	menu.show_pause(session.duel.practice, session.online)


func _resume() -> void:
	if session.resting:
		menu.show_pick()
		return
	menu.close()
	session.pilot.reset()
	session.running = true
	session.menu_open = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _free_mouse() -> void:
	_show_pointer()


func _quit() -> void:
	settings.save_file()
	get_tree().quit()


func _apply_settings() -> void:
	var window := get_window()
	var mode := Window.MODE_FULLSCREEN if settings.fullscreen else Window.MODE_WINDOWED
	if window.mode != mode:
		window.mode = mode
	Engine.max_fps = settings.frame_rate
	var sync := DisplayServer.VSYNC_ENABLED if settings.frame_rate == 0 else DisplayServer.VSYNC_DISABLED
	if DisplayServer.window_get_vsync_mode() != sync:
		DisplayServer.window_set_vsync_mode(sync)
	var view := get_viewport()
	view.scaling_3d_scale = settings.render_scale
	view.msaa_3d = settings.antialias as Viewport.MSAA
	if Style.realistic != settings.realistic:
		Style.use(settings.realistic)
		world.restyle(camera.position)
		stage.build()
		camera.environment = stage.environment() if stage.visible else null
		session.meet_giant()
		world.view.show_arena(session.duel != null and not session.resting)
		world.view.show_gates(session.duel != null and session.duel.practice)
		world.view.highlight_gate(session.next_gate)
		menu.take_pictures()
	world.glow = settings.bloom
	stage.set_quality(settings.bloom, 0.0 if settings.render_scale <= 0.5 else 0.5 * settings.render_scale)
	net.opening = Boarding.SECONDS if settings.launch_scene else 0.0
	Sounds.set_volume(settings.volume)
	sounds.music = settings.music
	if session.duel and session.boarding == null:
		camera.fov = settings.fov
	session.apply_view()


func _process(dt: float) -> void:
	if stage.visible:
		stage.place_camera(camera, menu.page, dt)
	sounds.set_mood(session.music() if not stage.visible else "pick" if menu.page == "pick" else "lobby" if net.in_lobby() else "menu", dt)


## The arrow is only in the way when a controller runs the menus.
func _show_pointer() -> void:
	if not session.running or session.menu_open:
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if controls.using_pad else Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	if session.running and not session.menu_open and event is InputEventMouseMotion:
		if controls.mouse_looking():
			session.look_around(event.screen_relative)
		else:
			session.pilot.mouse_moved(event.screen_relative)


func _command(action: String) -> void:
	if not session.running or session.menu_open:
		return
	if session.boarding and action != "pause":
		session.skip_boarding()
		return
	if session.land and session.race == null and session.crash_age >= 0.0 and action != "pause":
		if action in ["fire", "reset"]:
			session.skip_crash()
		return
	if session.spectating() and action != "pause":
		if action in ["target", "fire"]:
			session.next_target()
		return
	match action:
		"pause":
			get_viewport().set_input_as_handled()
			_pause()
		"target": session.next_target()
		"couple": session.toggle_coupled()
		"view":
			settings.cockpit_view = not settings.cockpit_view
			session.apply_view()
		"help": settings.show_help = not settings.show_help
		"reset": session.restart_flight()
		"limit_up": session.pilot.change_limiter(0.05)
		"limit_down": session.pilot.change_limiter(-0.05)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		settings.save_file()
