class_name Ui
extends RefCounted
## Shared look of the menus and HUD: colours, fonts and slanted panels.

const INK := Color("0b1226")
const PANEL := Color(0.05, 0.08, 0.17, 0.82)
const PANEL_LIGHT := Color(0.13, 0.20, 0.36, 0.92)
const ICE := Color("9fe6f2")
const DIM := Color("7d9cb8")
const WHITE := Color("f4fafc")
const ORANGE := Color("ff7a1f")
const RED := Color("ff4458")
const SLANT := 0.16

const TEXT := preload("res://fonts/barlow-condensed-latin-500-normal.woff2")
const STRONG := preload("res://fonts/barlow-condensed-latin-600-normal.woff2")
const TITLE := preload("res://fonts/barlow-condensed-latin-800-italic.woff2")


static func box(color: Color, slant := SLANT, border := Color.TRANSPARENT, border_width := 0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.skew = Vector2(slant, 0)
	b.set_border_width_all(border_width)
	b.border_color = border
	b.set_corner_radius_all(4)
	b.content_margin_left = 28
	b.content_margin_right = 28
	return b


static func label(text: String, size: int, color := WHITE, font: Font = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func dress(button: Button, size := 38, chosen := false) -> void:
	button.add_theme_font_override("font", STRONG)
	button.add_theme_font_size_override("font_size", size)
	for state: String in ["font_color", "font_hover_color"]:
		button.add_theme_color_override(state, WHITE)
	for state: String in ["font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, INK)
	button.add_theme_color_override("font_disabled_color", Color(DIM, 0.55))
	button.add_theme_stylebox_override("normal", box(PANEL_LIGHT if chosen else PANEL, SLANT, ICE, 3 if chosen else 0))
	button.add_theme_stylebox_override("hover", box(PANEL_LIGHT))
	button.add_theme_stylebox_override("focus", box(ORANGE))
	button.add_theme_stylebox_override("pressed", box(WHITE))
	button.add_theme_stylebox_override("disabled", box(Color(PANEL, 0.5)))
