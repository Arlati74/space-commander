class_name PresetTable
extends Control
## The main controls side by side for controller and keyboard.

const ROW := 52.0

var _controls: Controls


func _init(controls: Controls) -> void:
	_controls = controls
	size = Vector2(1090, 640)
	mouse_filter = MOUSE_FILTER_IGNORE


func _draw() -> void:
	draw_style_box(Ui.box(Ui.PANEL), Rect2(Vector2.ZERO, size))
	var c := _controls
	_row(0, "", ["CONTROLLER", "KEYBOARD AND MOUSE"], Ui.ORANGE)
	var rows := [["TURN", "turn_hint"], ["ROLL", "roll_hint"], ["FORWARD / BACK", "pair_hint", "forward", "back"],
		["STRAFE", "pair_hint", "left", "right"], ["UP / DOWN", "pair_hint", "up", "down"], ["FIRE", "hint", "fire"],
		["BOOST", "hint", "boost"], ["BRAKE", "hint", "brake"], ["COUPLED ON / OFF", "hint", "couple"], ["LOOK AROUND", "look_hint"]]
	for i in rows.size():
		var hints := [true, false].map(func(pad: bool) -> String: return c.callv(rows[i][1], rows[i].slice(2) + [pad]))
		_row(i + 1, rows[i][0], hints, Ui.WHITE)


func _row(i: int, title: String, values: Array, color: Color) -> void:
	var y := 58.0 + i * ROW
	var lean := (size.y - y) * 0.143 # the panel's own slant
	draw_string(Ui.STRONG, Vector2(20 + lean, y), title, HORIZONTAL_ALIGNMENT_LEFT, 230, 28, Ui.DIM)
	draw_string(Ui.STRONG, Vector2(260 + lean, y), values[0], HORIZONTAL_ALIGNMENT_LEFT, 370, 28, color)
	draw_string(Ui.STRONG, Vector2(640 + lean, y), values[1], HORIZONTAL_ALIGNMENT_LEFT, 350, 28, color)
