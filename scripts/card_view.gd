class_name CardView
extends Control
## A large picture with a name over it. While it is highlighted it comes closer.

var lit := false
var _picture: Texture2D
var _title := ""
var _about := ""
var _near := 0.0
var _time := randf() * 20.0


func _init(picture: Texture2D, title: String, about: String) -> void:
	_picture = picture
	_title = title
	_about = about
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true


func _process(dt: float) -> void:
	_time += dt
	_near = lerpf(_near, 1.0 if lit else 0.0, 1.0 - exp(-7.0 * dt))
	queue_redraw()


func _draw() -> void:
	var from := _picture.get_size()
	var shape := size.x / size.y
	var part := Vector2(minf(from.x, from.y * shape), minf(from.y, from.x / shape)) / (1.05 + 0.07 * _near)
	var room := (from - part) * 0.5
	var drift := Vector2(sin(_time * 0.13), cos(_time * 0.10)) * Vector2(minf(room.x, part.x * 0.05), room.y) * 0.8
	draw_texture_rect_region(_picture, Rect2(Vector2.ZERO, size), Rect2(room + drift, part), Color.WHITE.lerp(Color(0.66, 0.70, 0.78), 1.0 - _near))
	const DEEP := 260.0
	var dark := Color(0.01, 0.02, 0.05, 0.92)
	draw_polygon(PackedVector2Array([Vector2(0, size.y - DEEP), Vector2(size.x, size.y - DEEP), size, Vector2(0, size.y)]), PackedColorArray([Color(dark, 0), Color(dark, 0), dark, dark]))
	var words := _about.split(" ")
	var lines := PackedStringArray([""])
	for word in words:
		if Look.BODY.get_string_size(lines[-1] + " " + word, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x > size.x - 48:
			lines.append("")
		lines[-1] = (lines[-1] + " " + word).strip_edges()
	Look.write(self, _title, Rect2(24, size.y - 172, size.x - 48, 64), 52, Look.TEXT, Look.HEAD)
	for i in lines.size():
		Look.write(self, lines[i], Rect2(24, size.y - 104 + i * 32, size.x - 48, 32), 24, Look.TEXT.lerp(Look.MUTE, 1.0 - _near))
