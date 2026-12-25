class_name NumberRow
extends OptionRow
## Picks the number painted on the player's ships: step to it, or type it.

var _settings: GameSettings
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
