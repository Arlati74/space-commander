class_name TabStrip
extends Button
## The names of the tabs along the top of a page. Left and right change the tab
## while the strip has the highlight; the shoulder buttons do it from anywhere.

signal picked(tab: int)

const TALL := 34
const APART := 46.0
const PILL := 72.0 ## room for the button names at both ends

var tab := 0
var _names: Array[String]
var _controls: Controls
var _hover := -1
var _pushed := false


func _init(names: Array[String], start: int, controls: Controls) -> void:
	_names = names
	size = _get_minimum_size()
	tab = start
	_controls = controls
	controls.device_changed.connect(queue_redraw)
	for state: String in ["normal", "hover", "focus", "pressed", "disabled"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	mouse_exited.connect(func() -> void:
		_hover = -1
		queue_redraw())


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover = _at(event.position.x)
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if event.position.x < PILL - 16:
			picked.emit(posmod(tab - 1, _names.size()))
		elif event.position.x > size.x - 60:
			picked.emit((tab + 1) % _names.size())
		elif _at(event.position.x) >= 0:
			picked.emit(_at(event.position.x))
		accept_event()
	elif event is InputEventJoypadMotion:
		if event.axis == JOY_AXIS_LEFT_X:
			var push := absf(event.axis_value) > 0.6
			if push and not _pushed:
				picked.emit(posmod(tab + (1 if event.axis_value > 0.0 else -1), _names.size()))
			if push or absf(event.axis_value) < 0.3:
				_pushed = push
			accept_event()
	else:
		for way: int in [-1, 1]:
			if event.is_action_pressed("ui_left" if way < 0 else "ui_right"):
				picked.emit(posmod(tab + way, _names.size()))
				accept_event()


## A held stick that opened this tab must not move on to the next one.
func already_pushed() -> void:
	_pushed = true


## Where a tab's name stands.
func _place(i: int) -> Rect2:
	var x := PILL
	for n in i:
		x += _wide(n) + APART
	return Rect2(x, 0, _wide(i), size.y)


func _wide(i: int) -> float:
	return Look.BOLD.get_string_size(_names[i], HORIZONTAL_ALIGNMENT_LEFT, -1, TALL).x


func spot() -> Rect2:
	return _place(tab).grow_individual(16, 0, 16, 0)


func _at(x: float) -> int:
	for i in _names.size():
		if _place(i).grow_individual(APART * 0.5, 0, APART * 0.5, 0).has_point(Vector2(x, 1)):
			return i
	return -1


func _get_minimum_size() -> Vector2:
	return Vector2(_place(_names.size() - 1).end.x + PILL, 56)


func _draw() -> void:
	for i in _names.size():
		var chosen := i == tab
		var on := chosen and has_focus()
		var place := _place(i)
		Look.write(self, _names[i], place, TALL, Look.INK if on else Look.TEXT if chosen or i == _hover else Look.MUTE, Look.BOLD if chosen else Look.BODY, 1)
		if chosen and not on:
			draw_style_box(Look.plate(Look.TEXT, 2), Rect2(place.position.x, size.y - 5, place.size.x, 5))
	for side in 2:
		var text: String = _controls.describe(["btn:9", "btn:10"][side]) if _controls.using_pad else ["Q", "E"][side]
		HintBar.key(self, text, Vector2(0.0 if side == 0 else size.x - 52, size.y * 0.5))
