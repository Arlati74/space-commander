class_name PresetTable
extends Control
## The main controls side by side for controller and keyboard.

const ROW := 52.0

var _controls: Controls


func _init(controls: Controls) -> void:
	_controls = controls
	size = Vector2(1010, 600)
	mouse_filter = MOUSE_FILTER_IGNORE


func _draw() -> void:
	var c := _controls
	_row(0, "", ["Controller", "Keyboard and mouse"], Look.BOLD)
	var rows := [["Turn", "turn_hint"], ["Roll", "roll_hint"], ["Forward, back", "pair_hint", "forward", "back"],
		["Strafe", "pair_hint", "left", "right"], ["Up, down", "pair_hint", "up", "down"], ["Fire", "hint", "fire"],
		["Boost", "hint", "boost"], ["Brake", "hint", "brake"], ["Coupled on, off", "hint", "couple"], ["Look around", "look_hint"]]
	for i in rows.size():
		var hints := [true, false].map(func(pad: bool) -> String: return Look.nice(c.callv(rows[i][1], rows[i].slice(2) + [pad])))
		_row(i + 1, rows[i][0], hints, Look.BODY)


func _row(i: int, title: String, values: Array, font: Font) -> void:
	var y := 14.0 + i * ROW
	if i > 0:
		draw_rect(Rect2(0, y, size.x, 1), Color(1, 1, 1, 0.10))
	Look.write(self, title, Rect2(0, y, 220, ROW), 25, Look.MUTE)
	Look.write(self, values[0], Rect2(240, y, 370, ROW), 25, Look.TEXT, font)
	Look.write(self, values[1], Rect2(640, y, size.x - 640, ROW), 25, Look.TEXT, font)
