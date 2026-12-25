class_name HintBar
extends Control
## A row of button names with what they do. Follows the device in use. "Back"
## can also be clicked.

signal clicked(id: String)

const PAD := {"accept": ["btn:0"], "back": ["btn:1"], "skin": ["btn:9", "btn:10"], "tab": ["btn:9", "btn:10"], "erase": ["btn:2"], "done": ["btn:6"]}
const KEYS := {"accept": "ENTER", "back": "ESC", "skin": "Q / E", "tab": "Q / E"}

var _controls: Controls
var _items: Array
var _back := Rect2() ## where "back" is drawn
var _hover := false


func _init(controls: Controls, items: Array) -> void:
	_controls = controls
	_items = items
	controls.device_changed.connect(queue_redraw)
	for over: bool in [true, false]:
		(mouse_entered if over else mouse_exited).connect(func() -> void:
			_hover = over
			queue_redraw())


func _has_point(point: Vector2) -> bool:
	return _back.has_point(point)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		clicked.emit("back")


func _draw() -> void:
	var x := 0.0
	for item: Array in _items:
		if not _controls.using_pad and not KEYS.has(item[0]):
			continue
		var key: String = " / ".join(PAD[item[0]].map(_controls.describe)) if _controls.using_pad else KEYS[item[0]]
		var w := Ui.STRONG.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x
		var spot := Rect2(x, 0, maxf(w + 22, 36), 36)
		var words := Ui.STRONG.get_string_size(item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x
		var lit := false
		if item[0] == "back":
			_back = Rect2(x - 14, -8, spot.size.x + words + 40, 52)
			lit = _hover
			if not _controls.using_pad:
				draw_style_box(Ui.box(Ui.ORANGE if lit else Ui.PANEL_LIGHT, 0.0), _back)
		draw_style_box(pill(), spot)
		draw_string(Ui.STRONG, Vector2(spot.position.x + (spot.size.x - w) * 0.5, 27), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 25, Ui.INK)
		x += spot.size.x + 12
		draw_string(Ui.STRONG, Vector2(x, 28), item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 27, Ui.INK if lit and not _controls.using_pad else Ui.WHITE)
		x += words + 38


static func pill() -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = Ui.ICE
	b.set_corner_radius_all(18)
	return b
