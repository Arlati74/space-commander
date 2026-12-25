class_name OptionRow
extends Button
## A setting: press or use left and right to step through its values.

signal stepped(way: int)

var title := ""
var read: Callable ## returns the current value as text
var amount: Callable ## returns 0..1 for a value shown as a bar
var rapid := false ## keeps stepping while held
var arrows := true ## off for a row that is only pressed
static var _pushed := false ## the stick is held; shared, as a page may be drawn again under it
var _click_way := 0
var _wait := 0.0


func _init(text: String, reader: Callable) -> void:
	title = text
	read = reader
	custom_minimum_size = Vector2(760, 54)
	Ui.dress(self)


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
		_wait = 0.07
		_step(_click_way)


func _step(way: int) -> void:
	stepped.emit(way)
	queue_redraw()


## Where the value is written; its arrows must fit in a narrow row too.
func _middle() -> float:
	return minf(size.x * 0.76, size.x - 180.0)


func _draw() -> void:
	var color := Ui.INK if has_focus() else Ui.WHITE
	draw_string(Ui.STRONG, Vector2(28, 38), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, color)
	var middle := _middle()
	draw_string(Ui.STRONG, Vector2(middle - 150, 38), read.call(), HORIZONTAL_ALIGNMENT_CENTER, 300, 32, color)
	for side: float in [-1.0, 1.0] if arrows else []:
		var x := middle + side * 150.0
		draw_colored_polygon(PackedVector2Array([Vector2(x + side * 11, 27), Vector2(x, 18), Vector2(x, 36)]), color)
	if amount.is_valid():
		var full := Rect2(middle - 120, 46, 240, 4)
		draw_rect(full, Color(color, 0.25))
		draw_rect(Rect2(full.position, Vector2(full.size.x * amount.call(), full.size.y)), color)
