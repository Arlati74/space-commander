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
	Look.dress(self)


func binding() -> String:
	return _controls.pad_binding(action) if _pad else _controls.key_binding(action)


## Whether the mouse does this, so that a key is only an extra.
func _by_mouse() -> bool:
	var sideways := ["roll_left", "roll_right"] if _controls.settings.mouse_rolls else ["yaw_left", "yaw_right"]
	return not _pad and binding() == "" and action in sideways


func _draw() -> void:
	var on := has_focus()
	var color := Look.INK if on else Look.TEXT
	Look.write(self, _title, Rect2(20, 0, size.x * 0.48, size.y), 27, Look.INK if on else Look.MUTE)
	var text := _controls.describe(binding())
	if waiting:
		text = "Press a button..." if _pad else "Press a key..."
	elif _by_mouse():
		text = "Mouse"
	elif binding() == "":
		text = "Not set"
		if not on:
			color = Look.BAD
	else:
		text = Look.nice(text)
	var room := minf(size.x * 0.52, 330.0)
	Look.write(self, text, Rect2(size.x - room - 12, 0, room, size.y), 27, color, Look.BOLD, 1)
