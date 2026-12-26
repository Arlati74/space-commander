class_name HintBar
extends Control
## A row of button names with what they do. Follows the device in use. "Back" and
## the shortcuts can also be clicked.

signal clicked(id: String)

const PAD := {"accept": ["btn:0"], "back": ["btn:1"], "tab": ["btn:9", "btn:10"], "erase": ["btn:2"], "done": ["btn:6"], "part": ["axis:4+", "axis:5+"], "x": ["btn:2"], "y": ["btn:3"], "menu": ["btn:6"]}
const KEYS := {"accept": "ENTER", "back": "ESC", "tab": "Q / E", "part": "Z / X", "x": "C", "y": "F", "menu": "R"}
const LIVE := ["back", "x", "y", "menu"]
const TALL := 40.0

var _controls: Controls
var _items: Array
var _spots := {} ## where those are drawn that can be clicked
var _hover := ""


func _init(controls: Controls, items: Array) -> void:
	_controls = controls
	_items = items
	controls.device_changed.connect(queue_redraw)
	mouse_exited.connect(func() -> void:
		_hover = ""
		queue_redraw())


func _under(point: Vector2) -> String:
	for id: String in _spots:
		if _spots[id].has_point(point):
			return id
	return ""


func _has_point(point: Vector2) -> bool:
	return _under(point) != ""


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and _hover != _under(event.position):
		_hover = _under(event.position)
		queue_redraw()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		clicked.emit(_under(event.position))


func _draw() -> void:
	var x := 0.0
	for item: Array in _items:
		if not _controls.using_pad and not KEYS.has(item[0]):
			continue
		var text: String = " / ".join(PAD[item[0]].map(_controls.describe)) if _controls.using_pad else KEYS[item[0]]
		var words := Look.BODY.get_string_size(item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
		var from := x
		var wide := key(self, text, Vector2(x, TALL * 0.5), item[0] in LIVE and _hover == item[0])
		x += wide + 12
		Look.write(self, item[1], Rect2(x, 0, words + 1, TALL), 26, Look.TEXT)
		x += words + 40
		if item[0] in LIVE:
			_spots[item[0]] = Rect2(from - 8, -8, x - from - 24, TALL + 16)


## One button of the controller or keyboard, from `at` to the right. Returns its width.
static func key(on: CanvasItem, text: String, at: Vector2, lit := false, color := Look.TEXT) -> float:
	var place := Rect2(at.x, at.y - TALL * 0.5, width(text), TALL)
	on.draw_style_box(Look.plate(Color(color, 0.4 if lit else 0.13), 20, Color(color, 0.5), 2), place)
	Look.write(on, text, place, 21, color, Look.BOLD, 1)
	return place.size.x


static func width(text: String) -> float:
	return maxf(Look.BOLD.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x + 24, TALL)
