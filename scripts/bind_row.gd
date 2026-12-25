class_name BindRow
extends Button
## One action and the button or key it is on. Press it to choose another.

var action := ""
var waiting := false:
	set(value):
		waiting = value
		queue_redraw()
var _title := ""
var _pad := false
var _controls: Controls


func _init(id: String, text: String, pad: bool, controls: Controls) -> void:
	action = id
	_title = text
	_pad = pad
	_controls = controls
	Ui.dress(self)


func binding() -> String:
	return _controls.pad_binding(action) if _pad else _controls.key_binding(action)


## Whether the mouse does this, so that a key is only an extra.
func _by_mouse() -> bool:
	var sideways := ["roll_left", "roll_right"] if _controls.settings.mouse_rolls else ["yaw_left", "yaw_right"]
	return not _pad and binding() == "" and action in sideways


func _draw() -> void:
	var color := Ui.INK if has_focus() else Ui.WHITE
	draw_string(Ui.STRONG, Vector2(28, 38), _title, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, color)
	var text := _controls.describe(binding())
	if waiting:
		text = "PRESS A BUTTON..." if _pad else "PRESS A KEY..."
	elif _by_mouse():
		text = "MOUSE"
		color = color if has_focus() else Ui.ICE
	elif binding() == "" and not has_focus():
		color = Ui.RED
	elif not has_focus():
		color = Ui.ICE
	draw_string(Ui.STRONG, Vector2(size.x * 0.76 - 200, 38), text, HORIZONTAL_ALIGNMENT_CENTER, 400, 32, color)
