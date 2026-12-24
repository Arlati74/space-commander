class_name SettingList
extends ScrollContainer
## A column of rows that scrolls to keep the highlighted one in view. The rows
## lean like the rest of the menu, wherever they are on the page.

const GAP := 58.0
const LEAN := 0.143

var rows: Array[Button] = []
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
	bar.custom_minimum_size.x = 10
	bar.add_theme_stylebox_override("scroll", _strip(Ui.PANEL))
	bar.add_theme_stylebox_override("grabber", _strip(Ui.DIM))
	bar.add_theme_stylebox_override("grabber_highlight", _strip(Ui.ICE))
	bar.add_theme_stylebox_override("grabber_pressed", _strip(Ui.ORANGE))
	bar.value_changed.connect(func(_v: float) -> void: _lean())


func heading(text: String) -> void:
	_end += 0.0 if _end == 0.0 else 12.0
	_add(Ui.label(text, 30, Ui.ORANGE, Ui.STRONG), 42.0)


func gap() -> void:
	_end += 20.0


func add_row(row: Button) -> void:
	var lean := size.y * LEAN
	row.size = Vector2(size.x - lean - 40, 54)
	row.custom_minimum_size = row.size
	rows.append(row)
	_add(row, GAP)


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
	_lean()


func _lean() -> void:
	for node: Control in _inside.get_children():
		var down := clampf(node.position.y - scroll_vertical, -GAP, size.y)
		node.position.x = 14.0 + (size.y - down) * LEAN + (0.0 if node is Button else 18.0)


static func _strip(color: Color) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(5)
	b.content_margin_left = 5
	b.content_margin_right = 5
	return b
