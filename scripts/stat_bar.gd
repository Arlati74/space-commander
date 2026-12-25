class_name StatBar
extends Control
## A named bar that slides to its new value.

var title := ""
var value := 0.0
var _shown := 0.0


func _init(text: String) -> void:
	title = text
	custom_minimum_size = Vector2(440, 40)
	size = custom_minimum_size
	mouse_filter = MOUSE_FILTER_IGNORE


func _process(dt: float) -> void:
	if not is_equal_approx(_shown, value):
		_shown = lerpf(_shown, value, 1.0 - exp(-14.0 * dt))
		queue_redraw()


func _draw() -> void:
	const FROM := 170.0
	Look.write(self, title, Rect2(0, 0, FROM - 10, size.y), 25, Look.MUTE)
	var wide := size.x - FROM
	var y := size.y * 0.5 - 4
	draw_style_box(Look.plate(Color(1, 1, 1, 0.14), 4), Rect2(FROM, y, wide, 8))
	if _shown > 0.02:
		draw_style_box(Look.plate(Look.TEXT, 4), Rect2(FROM, y, wide * _shown, 8))
