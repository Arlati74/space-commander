extends Node
## Joins the pieces: menus over a turntable, or a session with its HUD.

var settings := GameSettings.new()
var arena := Arena.new()
var sounds := Sounds.new()
var camera := Camera3D.new()
var space: SpaceView
var stage := Stage.new()
var session: Session
var hud: Hud
var menu: FrontEnd

var _foe_ship := ""


func _ready() -> void:
	randomize()
	settings.load_file()
	space = SpaceView.new(arena)
	add_child(space)
	add_child(stage)
	camera.near = 0.1
	camera.far = 12000.0
	add_child(camera)
	add_child(sounds)
	session = Session.new(settings, arena, space, camera, sounds)
	add_child(session)
	hud = Hud.new(session)
	session.set_hud(hud)
	add_child(hud)
	menu = FrontEnd.new(settings, sounds)
	add_child(menu)

	menu.preview.connect(stage.show_ship)
	menu.slot_marked.connect(stage.mark_slot)
	menu.settings_changed.connect(_apply_settings)
	menu.start_duel.connect(func(foe: String) -> void: _play(foe))
	menu.start_practice.connect(func() -> void: _play(""))
	menu.resume.connect(_resume)
	menu.restart.connect(func() -> void: _play(_foe_ship))
	menu.leave.connect(_leave)
	menu.quit.connect(_quit)
	session.finished.connect(func(won: bool) -> void:
		_free_mouse()
		hud.visible = false
		menu.show_results(won, session.duel, session.foe_name))
	get_window().focus_exited.connect(_pause)
	_apply_settings()
	_leave()


func _play(foe_ship: String) -> void:
	_foe_ship = foe_ship
	menu.close()
	stage.visible = false
	hud.visible = true
	camera.fov = settings.fov
	session.begin(settings.ship, settings.loadout(), foe_ship, settings.skill)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _leave() -> void:
	session.end()
	hud.visible = false
	stage.visible = true
	space.show_arena(false)
	space.show_gates(false)
	_free_mouse()
	menu.show_title()


func _pause() -> void:
	if session.running:
		session.running = false
		_free_mouse()
		menu.show_pause(session.duel.practice)


func _resume() -> void:
	menu.close()
	session.pilot.reset()
	session.running = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _free_mouse() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _quit() -> void:
	settings.save_file()
	get_tree().quit()


func _apply_settings() -> void:
	var window := get_window()
	var mode := Window.MODE_FULLSCREEN if settings.fullscreen else Window.MODE_WINDOWED
	if window.mode != mode:
		window.mode = mode
	var view := get_viewport()
	view.scaling_3d_scale = settings.render_scale
	view.msaa_3d = settings.antialias as Viewport.MSAA
	space.environment.glow_enabled = settings.bloom
	Sounds.set_volume(settings.volume)
	if session.duel:
		camera.fov = settings.fov
	session.apply_settings()


func _process(_dt: float) -> void:
	if stage.visible:
		stage.place_camera(camera, menu.page)
		space.follow(camera.position, Vector3.ZERO)


func _input(event: InputEvent) -> void:
	if not session.running:
		return
	if event is InputEventMouseMotion:
		if Input.is_physical_key_pressed(KEY_ALT):
			session.look_around(event.screen_relative)
		else:
			session.pilot.mouse_moved(event.screen_relative)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			session.pilot.change_limiter(0.05)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			session.pilot.change_limiter(-0.05)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_ESCAPE:
				get_viewport().set_input_as_handled()
				_pause()
			KEY_C: session.toggle_coupled()
			KEY_V:
				settings.cockpit_view = not settings.cockpit_view
				session.apply_view()
			KEY_H: settings.show_help = not settings.show_help
			KEY_R: session.restart_flight()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		settings.save_file()
