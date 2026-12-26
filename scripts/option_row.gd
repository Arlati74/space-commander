class_name OptionRow
extends Button
## A setting: press or use left and right to step through its values.

signal stepped(way: int)

var title := ""
var read: Callable ## returns the current value as text
var amount: Callable ## returns 0..1 for a value shown as a bar
var rapid := false ## keeps stepping while held
var pace := 0.07 ## seconds from step to step then
var arrows := true ## off for a row that is only pressed
var keys: Callable ## for a row that two buttons step from anywhere: returns their names
static var _pushed := false ## the stick is held; shared, as a page may be drawn again under it
var _click_way := 0
var _wait := 0.0


func _init(text: String, reader: Callable) -> void:
	title = text
	read = reader
	custom_minimum_size = Vector2(560, 60)
	Look.dress(self)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_click_way = -1 if event.position.x < _middle() and event.position.x > size.x * 0.5 else 1
		_wait = 0.4
		_step(_click_way)
		accept_event()
	elif event is InputEventJoypadMotion:
		# A held stick sends many events; count each push once.
		if event.axis == JOY_AXIS_LEFT_X:
			var push := absf(event.axis_value) > 0.6
			if push and not _pushed:
				_step(1 if event.axis_value > 0.0 else -1)
			_pushed = _pushed or push
			accept_event()
	elif event.is_action_pressed("ui_left", true):
		_step(-1)
		accept_event()
	elif event.is_action_pressed("ui_right", true) or event.is_action_pressed("ui_accept"):
		_step(1)
		accept_event()


## Called with every event, whatever has the highlight.
static func notice(event: InputEvent) -> void:
	if event is InputEventJoypadMotion and event.axis == JOY_AXIS_LEFT_X and absf(event.axis_value) < 0.3:
		_pushed = false


func _process(dt: float) -> void:
	if not rapid or _click_way == 0:
		return
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_click_way = 0
		return
	_wait -= dt
	if _wait <= 0.0:
		for i in due(_wait):
			_step(_click_way)
		_wait = pace


## How many steps to take now, having waited this far below zero: more than one when the
## picture is slower than the steps.
func due(wait: float) -> int:
	return clampi(1 + floori(-wait / pace), 1, 10)


## The same from outside, for buttons that work anywhere on the page.
func step(way: int) -> void:
	_step(way)


func _step(way: int) -> void:
	stepped.emit(way)
	queue_redraw()


## The part of the row that the value and its arrows take up.
func _value_room() -> float:
	return minf(size.x * 0.56, 390.0) if keys.is_valid() else minf(size.x * 0.52, 330.0)


## Where the value is written.
func _middle() -> float:
	return size.x - _value_room() * 0.5 - 12.0


func _draw() -> void:
	var on := has_focus()
	var room := _value_room()
	var tall := size.y
	var left := size.x - room - 12.0
	Look.write(self, title, Rect2(20, 0, left - 26, tall), 27, Look.INK if on else Look.MUTE)
	Look.write(self, read.call(), Rect2(left + (56 if keys.is_valid() else 28), 0, room - (112 if keys.is_valid() else 56), tall), 27, Look.INK if on else Color(Look.TEXT, 0.7) if disabled else Look.TEXT, Look.BOLD, 1)
	if arrows and not disabled:
		for side: float in [-1.0, 1.0]:
			if keys.is_valid():
				var name: String = keys.call()[0 if side < 0.0 else 1]
				HintBar.key(self, name, Vector2(_middle() + side * (room * 0.5 - 26) - HintBar.width(name) * 0.5, tall * 0.5), false, Look.INK if on else Look.TEXT)
				continue
			Look.arrow(self, Vector2(_middle() + side * (room * 0.5 - 12), tall * 0.5), side, Look.INK if on else Look.FAINT)
	if amount.is_valid():
		var full := Rect2(left + 34, tall - 11, room - 68, 4)
		draw_rect(full, Color(Look.INK if on else Look.TEXT, 0.25))
		draw_rect(Rect2(full.position, Vector2(full.size.x * amount.call(), full.size.y)), Look.INK if on else Look.TEXT)
