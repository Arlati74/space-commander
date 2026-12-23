class_name StatBar
extends Control
## A named bar that slides to its new value.

var title := ""
var value := 0.0
var _shown := 0.0


func _init(text: String) -> void:
	title = text
	custom_minimum_size = Vector2(440, 44)
	mouse_filter = MOUSE_FILTER_IGNORE


func _process(dt: float) -> void:
	if not is_equal_approx(_shown, value):
		_shown = lerpf(_shown, value, 1.0 - exp(-14.0 * dt))
		queue_redraw()


func _draw() -> void:
	draw_string(Ui.STRONG, Vector2(0, 30), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 27, Ui.DIM)
	var cells := 10
	for i in cells:
		var x := 170.0 + i * 27.0
		var fill := clampf(_shown * cells - i, 0.0, 1.0)
		_cell(x, 1.0, Color(1, 1, 1, 0.10))
		if fill > 0.04:
			_cell(x, fill, Ui.ORANGE)


func _cell(x: float, fill: float, color: Color) -> void:
	var w := 22.0 * fill
	draw_colored_polygon(PackedVector2Array([Vector2(x + 5, 10), Vector2(x + 5 + w, 10), Vector2(x + w, 34), Vector2(x, 34)]), color)
