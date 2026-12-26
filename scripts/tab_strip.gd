class_name TabStrip
extends Control
## Choices in a row, with the two buttons that switch them at its ends: the bumpers for
## the tabs along the top of a page, the triggers for a second row below. They work from
## anywhere on the page, so the highlight never comes here. The mouse can click them.

signal picked(tab: int)

const PILL := 72.0 ## room for the button names at both ends
const PAD := [["btn:9", "btn:10"], ["axis:4+", "axis:5+"]]
const KEYS := [["Q", "E"], ["Z", "X"]]

var tab := 0
var _names: Array
var _controls: Controls
var _second := false
var _tall := 34
var _apart := 46.0
var _hover := -1


func _init(names: Array, start: int, controls: Controls, second := false) -> void:
	_names = names
	tab = start
	_controls = controls
	_second = second
	if second:
		_tall = 28
		_apart = 34.0
	size = Vector2(_place(_names.size() - 1).end.x + PILL, 56)
	controls.device_changed.connect(queue_redraw)
	mouse_exited.connect(func() -> void:
		_hover = -1
		queue_redraw())


## What the two buttons are called on the device in use.
static func sides(controls: Controls, second := false) -> Array:
	return PAD[int(second)].map(controls.describe) if controls.using_pad else KEYS[int(second)]


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover = _at(event.position.x)
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if event.position.x < PILL - 16:
			picked.emit(posmod(tab - 1, _names.size()))
		elif event.position.x > size.x - 60:
			picked.emit((tab + 1) % _names.size())
		elif _at(event.position.x) >= 0:
			picked.emit(_at(event.position.x))
		accept_event()


## Makes the names stand closer until the strip is at most this wide.
func squeeze(wide: float) -> TabStrip:
	while size.x > wide and _apart > 14.0:
		_apart -= 2.0
		size.x = _place(_names.size() - 1).end.x + PILL
	return self


## Where a tab's name stands.
func _place(i: int) -> Rect2:
	var x := PILL
	for n in i:
		x += _wide(n) + _apart
	return Rect2(x, 0, _wide(i), 56)


func _wide(i: int) -> float:
	return Look.BOLD.get_string_size(_names[i], HORIZONTAL_ALIGNMENT_LEFT, -1, _tall).x


func _at(x: float) -> int:
	for i in _names.size():
		if _place(i).grow_individual(_apart * 0.5, 0, _apart * 0.5, 0).has_point(Vector2(x, 1)):
			return i
	return -1


func _draw() -> void:
	for i in _names.size():
		var chosen := i == tab
		var place := _place(i)
		Look.write(self, _names[i], place, _tall, Look.TEXT if chosen or i == _hover else Look.MUTE, Look.BOLD if chosen else Look.BODY, 1)
		if chosen:
			draw_style_box(Look.plate(Look.TEXT, 2), Rect2(place.position.x, size.y - 5, place.size.x, 5))
	for side in 2:
		var text: String = sides(_controls, _second)[side]
		HintBar.key(self, text, Vector2(0.0 if side == 0 else size.x - HintBar.width(text), size.y * 0.5))
