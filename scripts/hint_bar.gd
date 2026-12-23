class_name HintBar
extends Control
## A row of button names with what they do. Follows the device in use.

const PAD := {"accept": ["btn:0"], "back": ["btn:1"], "skin": ["btn:9", "btn:10"]}
const KEYS := {"accept": "ENTER", "back": "ESC", "skin": "Q / E"}

var _controls: Controls
var _items: Array


func _init(controls: Controls, items: Array) -> void:
	_controls = controls
	_items = items
	mouse_filter = MOUSE_FILTER_IGNORE
	controls.device_changed.connect(queue_redraw)


func _draw() -> void:
	var x := 0.0
	for item: Array in _items:
		var key: String = " / ".join(PAD[item[0]].map(_controls.describe)) if _controls.using_pad else KEYS[item[0]]
		var w := Ui.STRONG.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x
		var pill := Rect2(x, 0, maxf(w + 22, 36), 36)
		draw_style_box(_pill(), pill)
		draw_string(Ui.STRONG, Vector2(pill.position.x + (pill.size.x - w) * 0.5, 27), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 25, Ui.INK)
		x += pill.size.x + 12
		draw_string(Ui.STRONG, Vector2(x, 28), item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 27, Ui.WHITE)
		x += Ui.STRONG.get_string_size(item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x + 38


static func _pill() -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = Ui.ICE
	b.set_corner_radius_all(18)
	return b
