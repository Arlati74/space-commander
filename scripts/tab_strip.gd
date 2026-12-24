class_name TabStrip
extends Button
## The names of the tabs along the top of a page. Left and right change the tab
## while the strip has the highlight; the shoulder buttons do it from anywhere.

signal picked(tab: int)

const PILL := 62.0 ## room for the button names at both ends

var tab := 0
var _names: Array[String]
var _controls: Controls
var _hover := -1
var _pushed := false


func _init(names: Array[String], start: int, controls: Controls) -> void:
	_names = names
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
		if event.position.x < PILL:
			picked.emit(posmod(tab - 1, _names.size()))
		elif event.position.x > size.x - PILL:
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


func _wide() -> float:
	return (size.x - PILL * 2.0) / _names.size()


func _at(x: float) -> int:
	var i := floori((x - PILL) / _wide())
	return i if i >= 0 and i < _names.size() else -1


func _draw() -> void:
	for i in _names.size():
		var chosen := i == tab
		var back := Ui.ORANGE if chosen and has_focus() else Ui.ICE if chosen else Ui.PANEL_LIGHT if i == _hover else Ui.PANEL
		var spot := Rect2(PILL + i * _wide() + 3, 0, _wide() - 6, size.y)
		draw_style_box(Ui.box(back), spot)
		draw_string(Ui.STRONG, spot.position + Vector2(0, size.y * 0.5 + 12), _names[i], HORIZONTAL_ALIGNMENT_CENTER, spot.size.x, 34, Ui.INK if chosen else Ui.WHITE)
	for side in 2:
		var text: String = _controls.describe(["btn:9", "btn:10"][side]) if _controls.using_pad else ["Q", "E"][side]
		var pill := Rect2(0.0 if side == 0 else size.x - 48, size.y * 0.5 - 18, 48, 36)
		draw_style_box(HintBar.pill(), pill)
		draw_string(Ui.STRONG, pill.position + Vector2(0, 27), text, HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, 25, Ui.INK)
