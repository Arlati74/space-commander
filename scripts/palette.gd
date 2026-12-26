class_name Palette
extends Button
## All colours a ship can have, in rows, to pick one for the part of the ship that is
## being painted. The first is the decal's own.

signal picked

const ACROSS := 7
const GAP := 8.0

var part := 0:
	set(value):
		part = value
		queue_redraw()
var _settings: GameSettings
var _pushed := Vector2i.ZERO


func _init(settings: GameSettings) -> void:
	_settings = settings
	for state: String in ["normal", "hover", "focus", "pressed", "disabled"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())


## Which colour is chosen; 0 is the decal's own.
func now() -> int:
	return Paint.place(_settings.colors[_settings.ship][part]) + 1


func _cell() -> Vector2:
	return size / Vector2(ACROSS, ceilf((Paint.PALETTE.size() + 1) / float(ACROSS)))


func spot() -> Rect2:
	return _place(now()).grow(4.0)


func _place(n: int) -> Rect2:
	var cell := _cell()
	return Rect2((n % ACROSS) * cell.x, (n / ACROSS) * cell.y, cell.x - GAP, cell.y - GAP)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for n in Paint.PALETTE.size() + 1:
			if _place(n).grow(GAP * 0.5).has_point(event.position):
				_choose(n)
		accept_event()
		return
	var way := Vector2i.ZERO
	if event is InputEventJoypadMotion:
		# A held stick sends many events; count each push once.
		if event.axis not in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
			return
		var side: int = event.axis
		var push := signi(roundi(event.axis_value * 0.85)) if absf(event.axis_value) > 0.6 else 0
		if push == 0 and absf(event.axis_value) >= 0.3:
			accept_event()
			return
		if push != _pushed[side]:
			_pushed[side] = push
			way[side] = push
		if way == Vector2i.ZERO:
			accept_event()
			return
	else:
		way = Vector2i(int(event.is_action_pressed("ui_right", true)) - int(event.is_action_pressed("ui_left", true)), int(event.is_action_pressed("ui_down", true)) - int(event.is_action_pressed("ui_up", true)))
	if way != Vector2i.ZERO and _move(way):
		accept_event()


## False at the upper and lower edge, where the highlight goes on to what is next to it.
func _move(way: Vector2i) -> bool:
	var count := Paint.PALETTE.size()
	var n := now()
	if way.x:
		_choose(posmod(n + way.x, count + 1))
		return true
	var next := n + way.y * ACROSS
	if next < 0 or next > count:
		return false
	_choose(next)
	return true


func _choose(n: int) -> void:
	_settings.colors[_settings.ship][part] = Paint.PALETTE[n - 1][0] if n > 0 else ""
	picked.emit()
	queue_redraw()


func _draw() -> void:
	var at := now()
	for n in Paint.PALETTE.size() + 1:
		var color: Color = _settings.shown_own(_settings.ship)[part] if n == 0 else Color(Paint.PALETTE[n - 1][0])
		var r := _place(n)
		if n == at: # stands out with and without the highlight
			draw_style_box(Look.plate(Color.TRANSPARENT if has_focus() else Look.TEXT, 6), r.grow(4))
			draw_style_box(Look.plate(Look.INK, 5), r.grow(1))
		draw_style_box(Look.plate(color, 3, Color(1, 1, 1, 0.18), 1), r)
		if n == 0:
			Look.write(self, "Original", r, 18, Color.WHITE if color.get_luminance() < 0.5 else Look.INK, Look.BOLD, 1)
