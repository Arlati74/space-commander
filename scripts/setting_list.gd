class_name SettingList
extends ScrollContainer
## A column of rows that scrolls to keep the highlighted one in view.

const GAP := 64.0

var rows: Array[Button] = []
var _starts: Array[int] = [] ## the first row below each heading
var _inside := Control.new()
var _end := 0.0
var _slide: Tween


func _init(extent: Vector2) -> void:
	size = extent
	horizontal_scroll_mode = SCROLL_MODE_DISABLED
	mouse_filter = MOUSE_FILTER_PASS
	_inside.mouse_filter = MOUSE_FILTER_PASS
	_inside.custom_minimum_size.x = extent.x - 14
	add_child(_inside)
	var bar := get_v_scroll_bar()
	bar.custom_minimum_size.x = 6
	bar.add_theme_stylebox_override("scroll", _strip(Look.PLATE))
	bar.add_theme_stylebox_override("grabber", _strip(Color(1, 1, 1, 0.35)))
	bar.add_theme_stylebox_override("grabber_highlight", _strip(Color(1, 1, 1, 0.55)))
	bar.add_theme_stylebox_override("grabber_pressed", _strip(Look.TEXT))


func heading(text: String) -> void:
	_starts.append(rows.size())
	_end += 0.0 if _end == 0.0 else 18.0
	_add(Look.label(text, 30, Look.TEXT, Look.BOLD), 48.0)


func gap() -> void:
	_starts.append(rows.size())
	_end += 20.0


func add_row(row: Button) -> void:
	row.size = Vector2(size.x - 24, 58)
	row.custom_minimum_size = row.size
	rows.append(row)
	_add(row, GAP)


## The row to go to from another one, for the next or the last part of the list.
func jump(from: int, way: int) -> int:
	var part := 0
	for i in _starts.size():
		if _starts[i] <= from:
			part = i
	return _starts[posmod(part + way, _starts.size())]


## Brings a row into view, with a bit of what comes before and after it.
func show_row(row: Button, smooth := true) -> void:
	var from := row.position.y - GAP * 1.6
	var to := row.position.y + GAP * 2.2
	if row == rows[0]:
		from = 0.0
	var target := clampf(scroll_vertical, minf(to - size.y, from), from)
	target = clampf(target, 0.0, maxf(_end - size.y, 0.0))
	if _slide:
		_slide.kill()
	if smooth and is_inside_tree():
		_slide = create_tween()
		_slide.tween_property(self, "scroll_vertical", roundi(target), 0.1)
	else:
		scroll_vertical = roundi(target)


func _add(node: Control, tall: float) -> void:
	node.position.y = _end
	_inside.add_child(node)
	_end += tall
	_inside.custom_minimum_size.y = _end


static func _strip(color: Color) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(3)
	b.content_margin_left = 3
	b.content_margin_right = 3
	return b
