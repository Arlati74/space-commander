class_name KeyPad
extends Control
## Letters and digits to pick with a controller, which write into a line of text.

signal done

const ROWS: Array[String] = ["1234567890", "QWERTYUIOP", "ASDFGHJKL-", "ZXCVBNM.:_"]
const KEY := Vector2(76, 64)
const GAP := 8.0

var touched := false ## before that, the first key replaces the text that was offered
var _line: LineEdit
var _keys: Array[Array] = [] ## rows of buttons


func _init(line: LineEdit) -> void:
	_line = line
	size = Vector2(ROWS[0].length() * (KEY.x + GAP) - GAP, (ROWS.size() + 1) * (KEY.y + GAP) - GAP)
	mouse_filter = MOUSE_FILTER_IGNORE


## `wire` gives each button the sounds and highlight of the menus.
func build(wire: Callable) -> void:
	for row in ROWS:
		var keys := []
		for i in row.length():
			keys.append(_add(row[i], i, 1, write.bind(row[i]), wire))
		_keys.append(keys)
	_keys.append([_add("SPACE", 0, 6, write.bind(" "), wire), _add("DELETE", 6, 4, erase, wire)])
	for y in ROWS.size():
		for x in _keys[y].size():
			var b: Button = _keys[y][x]
			b.focus_neighbor_left = _keys[y][x - 1].get_path()
			b.focus_neighbor_right = _keys[y][(x + 1) % _keys[y].size()].get_path()
			if y > 0:
				b.focus_neighbor_top = _keys[y - 1][x].get_path()
			b.focus_neighbor_bottom = _keys[y + 1][x if y + 1 < ROWS.size() else 0 if x < 6 else 1].get_path()
	for i in 2:
		var wide: Button = _keys[-1][i]
		wide.focus_neighbor_left = _keys[-1][1 - i].get_path()
		wide.focus_neighbor_right = _keys[-1][1 - i].get_path()
		wide.focus_neighbor_top = _keys[-2][[2, 7][i]].get_path()


## Joins the buttons that stand below, so that up and down go round.
func join(below: Array[Button]) -> void:
	for x in ROWS[0].length():
		_keys[0][x].focus_neighbor_top = below[0 if x < 4 else -1].get_path()
	for i in 2:
		_keys[-1][i].focus_neighbor_bottom = below[0 if i == 0 else -1].get_path()
	for i in below.size():
		below[i].focus_neighbor_top = _keys[-1][0].get_path()
		below[i].focus_neighbor_bottom = _keys[0][i * 4].get_path()


func first() -> Button:
	return _keys[1][0]


func write(letter: String) -> void:
	if not touched:
		_line.text = ""
	touched = true
	if _line.text.length() < _line.max_length:
		_line.text += letter
	_line.caret_column = _line.text.length()


func erase() -> void:
	_line.text = _line.text.left(-1) if touched else ""
	touched = true
	_line.caret_column = _line.text.length()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventJoypadButton or not event.pressed:
		return
	if event.button_index == JOY_BUTTON_X:
		erase()
		get_viewport().set_input_as_handled()
	elif event.button_index == JOY_BUTTON_START:
		get_viewport().set_input_as_handled()
		done.emit()


func _add(text: String, column: int, wide: int, action: Callable, wire: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.size = Vector2(wide * (KEY.x + GAP) - GAP, KEY.y)
	Ui.dress(b, 36)
	for state: String in ["normal", "hover", "focus", "pressed"]: # narrow keys need the room
		var box: StyleBoxFlat = b.get_theme_stylebox(state).duplicate()
		box.content_margin_left = 4
		box.content_margin_right = 4
		b.add_theme_stylebox_override(state, box)
	var y := _keys.size() * (KEY.y + GAP)
	b.position = Vector2(column * (KEY.x + GAP) - y * Ui.SLANT, y)
	b.pressed.connect(action)
	wire.call(b)
	add_child(b)
	return b
