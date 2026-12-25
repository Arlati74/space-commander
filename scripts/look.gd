class_name Look
extends RefCounted
## The look of the menus: colours, type and plates. Orange is only for what is selected.
## The HUD has its own in Ui.

const TEXT := Color("f3f6fa")
const MUTE := Color("a9b7c9")
const FAINT := Color("7387a0")
const INK := Color("0b1019")
const ORANGE := Color("ff7a1f")
const GOOD := Color("7fe3a1")
const BAD := Color("ff6b78")
const PLATE := Color(1, 1, 1, 0.07)
const LIGHT := Color(1, 1, 1, 0.15)

const LOGO := preload("res://fonts/barlow-condensed-latin-800-italic.woff2")
const HEAD := preload("res://fonts/barlow-condensed-latin-700-normal.woff2")
const BOLD := preload("res://fonts/barlow-latin-600-normal.woff2")
const BODY := preload("res://fonts/barlow-latin-500-normal.woff2")

const KEEP := ["AI", "AIS", "FPS", "FFA", "LB", "RB", "LT", "RT", "LS", "RS", "HUD", "KM", "II", "III", "OK"]


static func plate(color: Color, radius := 6, edge := Color.TRANSPARENT, wide := 0, side := 20) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(radius)
	b.set_border_width_all(wide)
	b.border_color = edge
	b.anti_aliasing_size = 0.6
	b.content_margin_left = side
	b.content_margin_right = side
	return b


static func label(text: String, size: int, color := TEXT, font: Font = BODY) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## What is highlighted is drawn by the menu, under the button: see MenuBase.
static func dress(button: Button, size := 28, plain := PLATE, font: Font = BOLD) -> void:
	button.add_theme_font_override("font", font)
	button.add_theme_font_size_override("font_size", size)
	for state: String in ["font_color", "font_hover_color"]:
		button.add_theme_color_override(state, TEXT)
	for state: String in ["font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, INK)
	button.add_theme_color_override("font_disabled_color", Color(MUTE, 0.55))
	button.add_theme_stylebox_override("normal", plate(plain))
	button.add_theme_stylebox_override("hover", plate(plain))
	button.add_theme_stylebox_override("focus", plate(Color.TRANSPARENT))
	button.add_theme_stylebox_override("pressed", plate(Color(1, 1, 1, 0.35)))
	button.add_theme_stylebox_override("disabled", plate(Color(plain, plain.a * 0.5)))


## Names are kept in capitals, as the HUD wants them: "SHATTERED DOME" to "Shattered Dome".
static func nice(text: String) -> String:
	var out := PackedStringArray()
	for word in text.split(" "):
		out.append(word if word in KEEP or word.length() < 2 or word != word.to_upper() or word[1].is_valid_int() else word[0] + word.substr(1).to_lower())
	return " ".join(out)


## "THE HOST CLOSED THE LOBBY" to "The host closed the lobby".
static func sentence(text: String) -> String:
	if text != text.to_upper():
		return text
	var out := PackedStringArray()
	for part in text.split(". "):
		var words := PackedStringArray()
		for word in part.split(" "):
			words.append(word if word in KEEP else word.to_lower())
		var line := " ".join(words)
		out.append(line.left(1).to_upper() + line.substr(1))
	return ". ".join(out)


## Draws one line of text, smaller if it would not fit. `way` is 0 for left, 1 for the middle, 2 for right.
static func write(on: CanvasItem, text: String, spot: Rect2, size: int, color: Color, font: Font = BODY, way := 0) -> void:
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if wide > spot.size.x and wide > 0.0:
		size = maxi(floori(size * spot.size.x / wide), 10)
		wide = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var y := spot.position.y + spot.size.y * 0.5 + (font.get_ascent(size) - font.get_descent(size)) * 0.5
	on.draw_string(font, Vector2(spot.position.x + (spot.size.x - wide) * way * 0.5, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


static func arrow(on: CanvasItem, at: Vector2, way: float, color: Color) -> void:
	on.draw_polyline(PackedVector2Array([at + Vector2(-way * 4, -8), at + Vector2(way * 4, 0), at + Vector2(-way * 4, 8)]), color, 3.0, true)


static func lock(on: CanvasItem, at: Vector2, color := TEXT) -> void:
	on.draw_style_box(plate(color, 4), Rect2(at + Vector2(-13, -4), Vector2(26, 20)))
	on.draw_arc(at + Vector2(0, -4), 9, PI, TAU, 20, color, 4.0, true)
