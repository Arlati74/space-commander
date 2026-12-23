extends Node
## Runs the flight build: steps the simulation at 60 Hz, draws it at a low
## resolution, and scales that picture up by a whole number.

const CHASE_OFFSET := Vector3(0, 5.2, 21.0)

var settings := GameSettings.new()
var arena := Arena.new()
var ship := FlightModel.new(ShipStats.new())
var pilot := Pilot.new(settings)
var input := ShipInput.new()
var paused := false

var _old_position := Vector3.ZERO
var _old_rotation := Quaternion.IDENTITY
var _next_gate := 0
var _lap := -1.0
var _shake := 0.0
var _sway := Vector3.ZERO
var _chase_rotation := Quaternion.IDENTITY
var _free_look := Vector2.ZERO

var _world := SubViewport.new() ## the 3D scene
var _screen := SubViewport.new() ## 3D scene in the palette, plus the HUD
var _picture := TextureRect.new() ## the finished picture on the window
var _filtered := TextureRect.new()
var _camera := Camera3D.new()
var _model := ShipModel.new()
var _space: SpaceView
var _hud := Hud.new()
var _menu := PauseMenu.new(settings)
var _scale := 1


func _ready() -> void:
	settings.load_file()
	_space = SpaceView.new(arena)
	_world.add_child(_space)
	_world.add_child(_model)
	_camera.near = 0.1
	_camera.far = 12000.0
	_world.add_child(_camera)
	_world.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_world)

	var pixelate := ShaderMaterial.new()
	pixelate.shader = preload("res://shaders/pixelate.gdshader")
	pixelate.set_shader_parameter("lut", preload("res://art/palette_lut.png"))
	_filtered.texture = _world.get_texture()
	_filtered.material = pixelate
	_screen.add_child(_filtered)
	_screen.add_child(_hud)
	_screen.add_child(_menu)
	_screen.disable_3d = true
	_screen.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_screen)
	_picture.texture = _screen.get_texture()
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_picture)

	_hud.ship = ship
	_hud.pilot = pilot
	_hud.camera = _camera
	_hud.gate_count = arena.gates.size()
	_menu.closed.connect(set_paused.bind(false))
	_menu.changed.connect(_apply_settings)
	_menu.respawn.connect(func() -> void: reset_ship(); set_paused(false))
	_menu.quit.connect(func() -> void: settings.save_file(); get_tree().quit())
	get_window().size_changed.connect(_fit)
	get_window().focus_exited.connect(set_paused.bind(true))
	_apply_settings()
	reset_ship()
	set_paused(false)


func reset_ship() -> void:
	ship.position = arena.spawn.origin
	ship.rotation = arena.spawn.basis.get_rotation_quaternion()
	ship.velocity = Vector3.ZERO
	ship.turn_velocity = Vector3.ZERO
	ship.boost_level = 1.0
	ship.boost_locked = false
	_old_position = ship.position
	_old_rotation = ship.rotation
	_chase_rotation = ship.rotation
	pilot.reset()
	_lap = -1.0
	_set_gate(0)


func set_paused(value: bool) -> void:
	paused = value
	_menu.visible = value
	_menu.queue_redraw()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if value else Input.MOUSE_MODE_CAPTURED
	if value:
		pilot.reset()


func _apply_settings() -> void:
	var window := get_window()
	var mode := Window.MODE_FULLSCREEN if settings.fullscreen else Window.MODE_WINDOWED
	if window.mode != mode:
		window.mode = mode
	_camera.fov = settings.fov
	_model.set_cockpit_view(settings.cockpit_view)
	_hud.inside = settings.cockpit_view
	_hud.show_fps = settings.show_fps
	_hud.best_lap = settings.best_lap
	settings.save_file()
	_fit()


## Picks the whole-number scale closest to the wanted pixel size, so every game
## pixel is an exact square on any monitor.
func _fit() -> void:
	var window := Vector2(get_window().size)
	if window.x < 1.0 or window.y < 1.0:
		return # minimised
	_scale = maxi(1, roundi(window.y / settings.pixel_lines))
	var low := Vector2i((window / _scale).ceil())
	_world.size = low
	_screen.size = low
	_filtered.size = low
	_hud.size = low
	_menu.size = low
	_picture.position = Vector2.ZERO
	_picture.size = low * _scale


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if paused:
			_menu.pointer_moved(event.position / _scale)
		elif Input.is_physical_key_pressed(KEY_ALT):
			_free_look = (_free_look + event.screen_relative * 0.004).clamp(Vector2(-2.4, -1.2), Vector2(2.4, 1.2))
		else:
			pilot.mouse_moved(event.screen_relative)
	elif event is InputEventMouseButton and event.pressed:
		if paused:
			if event.button_index == MOUSE_BUTTON_LEFT:
				_menu.pointer_pressed(event.position / _scale)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			pilot.change_limiter(0.05)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			pilot.change_limiter(-0.05)
	elif event is InputEventKey and event.pressed:
		_key(event)


func _key(event: InputEventKey) -> void:
	if event.physical_keycode == KEY_ESCAPE:
		if not event.echo:
			set_paused(not paused)
	elif paused:
		_menu.key_pressed(event.physical_keycode)
	elif not event.echo:
		match event.physical_keycode:
			KEY_C:
				pilot.coupled = not pilot.coupled
				_hud.toast("COUPLED - DRIFT CANCELLED" if pilot.coupled else "DECOUPLED - DRIFTING FREE")
			KEY_V:
				settings.cockpit_view = not settings.cockpit_view
				_chase_rotation = ship.rotation
				_apply_settings()
			KEY_R: reset_ship()
			KEY_H: _hud.show_help = not _hud.show_help


func _physics_process(dt: float) -> void:
	_old_position = ship.position
	_old_rotation = ship.rotation
	if paused:
		return
	input = pilot.sample()
	simulate(input, dt)


func simulate(command: ShipInput, dt: float) -> void:
	input = command
	var from := ship.position
	ship.step(command, dt)
	arena.contain(ship, dt)
	var impact := arena.collide(ship)
	if impact > 3.0:
		_shake = clampf(impact / 90.0, 0.25, 1.0)
		_hud.toast("IMPACT %d M/S" % roundi(impact))
	if _lap >= 0.0:
		_lap += dt
	if arena.passed_gate(_next_gate, from, ship.position):
		_pass_gate()


func _pass_gate() -> void:
	if _next_gate == 0:
		if _lap > 0.0:
			var record := settings.best_lap <= 0.0 or _lap < settings.best_lap
			_hud.toast(("NEW BEST " if record else "LAP ") + Hud.clock(_lap), 3.0)
			if record:
				settings.best_lap = _lap
				settings.save_file()
				_hud.best_lap = _lap
		_lap = 0.0
	_set_gate((_next_gate + 1) % arena.gates.size())


func _set_gate(index: int) -> void:
	_next_gate = index
	_space.highlight_gate(index)
	_hud.gate_index = index
	_hud.gate_position = arena.gates[index].origin


func _process(dt: float) -> void:
	# Draw between the last two simulation steps, so motion is smooth at any frame rate.
	var t := Engine.get_physics_interpolation_fraction()
	var place := Transform3D(Basis(_old_rotation.slerp(ship.rotation, t)), _old_position.lerp(ship.position, t))
	_model.transform = place
	_model.show_thrust(ship, dt)
	_place_camera(place, dt)
	_space.follow(_camera.position, ship.velocity)
	_hud.ship_transform = place
	_hud.input = input
	_hud.lap_time = _lap


func _place_camera(place: Transform3D, dt: float) -> void:
	_shake = move_toward(_shake, 0.0, dt * 2.0)
	var jolt := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * _shake
	if not Input.is_physical_key_pressed(KEY_ALT):
		_free_look = _free_look.lerp(Vector2.ZERO, 1.0 - exp(-10.0 * dt))
	var look := Basis.from_euler(Vector3(-_free_look.y, -_free_look.x, 0))
	if settings.cockpit_view:
		# The pilot's head lags a little behind the thrusters.
		_sway = _sway.lerp(-ship.acceleration * 0.0007, 1.0 - exp(-7.0 * dt))
		_camera.transform = place * Transform3D(look, ShipModel.EYE + _sway + jolt * 0.04)
	else:
		_chase_rotation = _chase_rotation.slerp(place.basis.get_rotation_quaternion(), 1.0 - exp(-7.0 * dt)).normalized()
		var basis := Basis(_chase_rotation) * look
		_camera.transform = Transform3D(basis, place.origin + basis * (CHASE_OFFSET + jolt * 0.8))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		settings.save_file()
