class_name NumberRow
extends OptionRow
## Picks the number painted on the player's ships: step to it by one to the sides, by ten
## up and down, or type it. Shown as large as it will be on the hull.

var _settings: GameSettings
var _pushed_up := false ## the stick, held up or down
var _typing := false ## the next digit joins the last one, if it fits


func _init(settings: GameSettings) -> void:
	_settings = settings
	super("Number on the hull", func() -> String: return str(_settings.number) if _settings.number > 0 else "None")
	rapid = true
	focus_exited.connect(func() -> void: _typing = false)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var digit := -1
		if event.keycode >= KEY_0 and event.keycode <= KEY_9:
			digit = event.keycode - KEY_0
		elif event.keycode >= KEY_KP_0 and event.keycode <= KEY_KP_9:
			digit = event.keycode - KEY_KP_0
		elif event.keycode in [KEY_BACKSPACE, KEY_DELETE]:
			_type(0)
			_typing = false
			return
		if digit >= 0:
			var joined := _settings.number * 10 + digit
			_type(joined if _typing and joined <= Skins.HIGHEST else digit)
			_typing = true
			return
	if event is InputEventJoypadMotion and event.axis == JOY_AXIS_LEFT_Y:
		var push := absf(event.axis_value) > 0.6
		if push and not _pushed_up: # a held stick sends many events; count each push once
			_step(-10 if event.axis_value > 0.0 else 10)
		_pushed_up = push or _pushed_up and absf(event.axis_value) > 0.3
		accept_event()
		return
	for way: Array in [["ui_up", 10], ["ui_down", -10]]:
		if event.is_action_pressed(way[0], true):
			_step(way[1])
			accept_event()
			return
	super(event)


func _type(value: int) -> void:
	_settings.number = value
	stepped.emit(0)
	queue_redraw()
	accept_event()


func _step(way: int) -> void:
	_typing = false
	_settings.number = posmod(_settings.number + way, Skins.HIGHEST + 1)
	super(way)


func _middle() -> float:
	return size.x * 0.5


func _draw() -> void:
	var ink := Look.INK if has_focus() else Look.TEXT
	Look.write(self, read.call(), Rect2(Vector2.ZERO, size), 150 if _settings.number > 0 else 80, ink, Look.HEAD, 1)
	for side: float in [-1.0, 1.0]:
		Look.arrow(self, Vector2(_middle() + side * 200.0, size.y * 0.5), side, ink)
