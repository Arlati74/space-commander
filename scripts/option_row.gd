class_name OptionRow
extends Button
## A setting: press or use left and right to step through its values.

signal stepped(way: int)

var title := ""
var _pushed := false
var read: Callable ## returns the current value as text


func _init(text: String, reader: Callable) -> void:
	title = text
	read = reader
	custom_minimum_size = Vector2(760, 54)
	Ui.dress(self)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_step(-1 if event.position.x < size.x * 0.76 and event.position.x > size.x * 0.5 else 1)
		accept_event()
	elif event is InputEventJoypadMotion:
		# A held stick sends many events; count each push once.
		if event.axis == JOY_AXIS_LEFT_X:
			var push := absf(event.axis_value) > 0.6
			if push and not _pushed:
				_step(1 if event.axis_value > 0.0 else -1)
			if push or absf(event.axis_value) < 0.3:
				_pushed = push
			accept_event()
	elif event.is_action_pressed("ui_left", true):
		_step(-1)
		accept_event()
	elif event.is_action_pressed("ui_right", true) or event.is_action_pressed("ui_accept"):
		_step(1)
		accept_event()


func _step(way: int) -> void:
	stepped.emit(way)
	queue_redraw()


func _draw() -> void:
	var color := Ui.INK if has_focus() else Ui.WHITE
	draw_string(Ui.STRONG, Vector2(28, 38), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, color)
	var middle := size.x * 0.76
	draw_string(Ui.STRONG, Vector2(middle - 150, 38), read.call(), HORIZONTAL_ALIGNMENT_CENTER, 300, 32, color)
	for side: float in [-1.0, 1.0]:
		var x := middle + side * 150.0
		draw_colored_polygon(PackedVector2Array([Vector2(x + side * 11, 27), Vector2(x, 18), Vector2(x, 36)]), color)
