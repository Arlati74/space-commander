class_name MenuBase
extends Control
## What every menu page is made of. Pages use the whole window, which is at least
## 1920x1080 of its own units, and are laid out again when its shape changes.

const M := 80.0 ## free space around a page

var settings: GameSettings
var sounds: Sounds
var controls: Controls
var page := ""
var W := 1920.0
var H := 1080.0

var _dim := ColorRect.new() ## over a match
var _shades: Array[TextureRect] = [] ## dark edges that text can be read on: left, top, bottom
var _panes := Control.new()
var _cursor := Panel.new() ## the highlight, which glides from button to button
var _frame := Control.new()
var _again: Callable ## draws the page again
var _back: Callable
var _shortcuts := {} ## "x", "y" or "menu", the buttons of the controller -> what it does here
var _quiet := true
var _shoulders: Callable ## takes -1 or 1 from the bumpers, or Q and E: the first choice of a page, along its top
var _triggers: Callable ## the same from the triggers, or Z and X: the second choice
var _squeezed := [false, false] ## the triggers, so that each pull counts once
var _came_from := "" ## the page before this one
var _used := {} ## page -> number of the button last pressed there
var _by_mouse := false ## the highlight is being moved by the mouse right now
var _moved_at := -10 ## the frame in which the mouse last really moved
var _held := "" ## direction held on the controller
var _wait := 0.0
var _shown := 1.0 ## how far a new page has come in
var _pressed := 0.0
var _jump := true ## the highlight appears in place instead of gliding there

const SHORTCUTS := {"x": [JOY_BUTTON_X, KEY_C], "y": [JOY_BUTTON_Y, KEY_F], "menu": [JOY_BUTTON_START, KEY_R]}


func _init(game_settings: GameSettings, sound: Sounds, game_controls: Controls) -> void:
	settings = game_settings
	controls = game_controls
	sounds = sound
	set_anchors_preset(PRESET_FULL_RECT)
	_dim.material = _glass(Color(0.02, 0.03, 0.06, 0.62), 0.0)
	_dim.set_anchors_preset(PRESET_FULL_RECT)
	_dim.mouse_filter = MOUSE_FILTER_IGNORE
	_dim.visible = false
	add_child(_dim)
	for way: Vector2 in [Vector2.RIGHT, Vector2.DOWN, Vector2.UP]:
		_shades.append(_make_shade(way))
	for part: Control in [_panes, _cursor, _frame]:
		part.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(part)
	var glow := Look.plate(Look.ORANGE)
	glow.shadow_color = Color(Look.ORANGE, 0.28)
	glow.shadow_size = 16
	_cursor.add_theme_stylebox_override("panel", glow)
	_cursor.visible = false
	resized.connect(_reshape)


func _reshape() -> void:
	if Vector2(W, H) == size:
		return
	W = size.x
	H = size.y
	_frame.size = size
	_lay_shades()
	if visible and page != "" and _again.is_valid():
		_again.call_deferred()


func _make_shade(way: Vector2) -> TextureRect:
	const DARK := Color(0.01, 0.02, 0.05)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(DARK, 0.92), Color(DARK, 0.56), Color(DARK, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 256
	t.height = 256
	t.fill_from = Vector2.ZERO if way != Vector2.UP else Vector2(0, 1)
	t.fill_to = way if way != Vector2.UP else Vector2.ZERO
	var shade := TextureRect.new()
	shade.texture = t
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)
	return shade


func _lay_shades() -> void:
	_shades[0].size = Vector2(1100, H)
	_shades[1].size = Vector2(W, 330)
	_shades[2].position.y = H - 180
	_shades[2].size = Vector2(W, 180)


func _input(event: InputEvent) -> void:
	OptionRow.notice(event)
	if event is InputEventMouseMotion and event.screen_relative != Vector2.ZERO:
		_moved_at = Engine.get_process_frames()
	if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		var side := 0 if event.axis == JOY_AXIS_TRIGGER_LEFT else 1
		var before: bool = _squeezed[side]
		_squeezed[side] = event.axis_value > (0.3 if before else 0.6)
		# One still held from the flight does nothing until it is pulled again
		if _squeezed[side] and not before and visible and controls.capturing == "" and _triggers.is_valid():
			_triggers.call(-1 if side == 0 else 1)


func _process(dt: float) -> void:
	_come_in(dt)
	_move_cursor(dt)
	_repeat(dt)


## A new page fades in and settles.
func _come_in(dt: float) -> void:
	if _shown >= 1.0:
		return
	_shown = minf(_shown + dt / 0.26, 1.0)
	var t := 1.0 - pow(1.0 - _shown, 3.0)
	_frame.modulate.a = t
	_frame.position.y = roundf(18.0 * (1.0 - t))
	for pane: ColorRect in _panes.get_children():
		pane.material.set_shader_parameter("fade", t)


## A direction held on the controller repeats, as a held key does.
func _repeat(dt: float) -> void:
	var way := controls.menu_direction() if visible and controls.capturing == "" else ""
	if way != _held:
		_held = way
		_wait = 0.4
		return
	_wait -= dt
	var at := get_viewport().gui_get_focus_owner()
	if way == "" or _wait > 0.0 or at == null:
		return
	var times := 1
	if at is OptionRow and way in ["ui_left", "ui_right"]:
		times = at.due(_wait)
		_wait = at.pace
	else:
		_wait = 0.07
	if way in ["ui_left", "ui_right"]:
		if at is OptionRow and not at.rapid:
			return
	elif not at is NumberRow: # stop at the ends instead of going round
		var next := at.find_valid_focus_neighbor(SIDE_BOTTOM if way == "ui_down" else SIDE_TOP)
		if next == null or (next.global_position.y > at.global_position.y) != (way == "ui_down"):
			return
	var again := InputEventAction.new()
	again.action = way
	again.pressed = true
	for i in times:
		get_viewport().push_input(again)


## The highlight lies under the button. Some have it on a part of themselves, and say
## which with `spot()`; pictures let it show around their edge, as `grow` tells.
func _move_cursor(dt: float) -> void:
	var at := get_viewport().gui_get_focus_owner() if visible else null
	var seen: bool = at is Button and _frame.is_ancestor_of(at)
	if not seen:
		_cursor.visible = false
		_jump = true
		return
	var goal := Rect2(at.global_position - global_position, at.size)
	if at.has_method("spot"):
		var part: Rect2 = at.spot()
		goal = Rect2(goal.position + part.position, part.size)
	goal = goal.grow(at.get_meta("grow", 0.0))
	var list := at.get_parent().get_parent() as ScrollContainer
	if list:
		goal = goal.intersection(Rect2(list.global_position - global_position, list.size))
	var ease := 1.0 if _jump or not _cursor.visible else 1.0 - exp(-32.0 * dt)
	_cursor.position = _cursor.position.lerp(goal.position, ease)
	_cursor.size = _cursor.size.lerp(goal.size, ease)
	_cursor.visible = goal.size.x > 1.0 and goal.size.y > 1.0
	_cursor.modulate.a = _frame.modulate.a
	_pressed = maxf(_pressed - dt * 5.0, 0.0)
	_cursor.self_modulate = Color.WHITE.lerp(Color(1.5, 1.6, 1.8), _pressed)
	_jump = false


func close() -> void:
	if controls.capturing != "":
		controls.cancel_capture()
	page = ""
	visible = false


## Clears everything for a new page. `again` draws it once more, and `behind` says what
## it is on: "left", "top" or "dim" for which part of the picture is darkened.
func _open(id: String, again: Callable, back := Callable(), behind := "top") -> void:
	if controls.capturing != "":
		controls.cancel_capture()
	if page != id:
		_came_from = page
		_shown = 0.0
		_frame.modulate.a = 0.0
		_jump = true
	page = id
	_again = again
	_shoulders = Callable()
	_triggers = Callable()
	_shortcuts = {}
	visible = true
	_quiet = true
	_back = back
	_dim.visible = behind == "dim"
	_shades[0].visible = behind == "left"
	_shades[1].visible = behind == "top"
	_shades[2].visible = behind != "dim"
	for part: Control in [_panes, _frame]:
		for child in part.get_children():
			part.remove_child(child)
			child.queue_free()


# Pieces -------------------------------------------------------------------------------

static func _glass(tint: Color, radius: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/frost_glass.gdshader")
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("radius", radius)
	return m


## A pane of dark glass to put things on.
func _pane(spot: Rect2) -> ColorRect:
	var pane := ColorRect.new()
	pane.material = _glass(Color(0.035, 0.055, 0.095, 0.83), 8.0)
	pane.material.set_shader_parameter("extent", spot.size)
	pane.material.set_shader_parameter("fade", _shown)
	pane.position = spot.position
	pane.size = spot.size
	pane.mouse_filter = MOUSE_FILTER_IGNORE
	_panes.add_child(pane)
	return pane


## Makes up and down step through buttons in order, round and round.
func _chain(buttons: Array[Button]) -> void:
	for i in buttons.size():
		buttons[i].focus_neighbor_bottom = buttons[(i + 1) % buttons.size()].get_path()
		buttons[i].focus_neighbor_top = buttons[i - 1].get_path()


## Makes left and right do the same.
func _chain_across(buttons: Array[Button]) -> void:
	for i in buttons.size():
		buttons[i].focus_neighbor_right = buttons[(i + 1) % buttons.size()].get_path()
		buttons[i].focus_neighbor_left = buttons[i - 1].get_path()


## The button that was pressed when this page was last left.
func _last_used(buttons: Array[Button]) -> Button:
	var id := page
	for i in buttons.size():
		buttons[i].pressed.connect(func() -> void: _used[id] = i)
	return buttons[mini(_used.get(id, 0), buttons.size() - 1)]


## Text on a button turns dark while the button is highlighted.
static func _tint_on_focus(b: Button, l: Label, color: Color) -> void:
	b.focus_entered.connect(func() -> void: l.add_theme_color_override("font_color", Look.INK))
	b.focus_exited.connect(func() -> void: l.add_theme_color_override("font_color", color))


func _put(node: Control, at: Vector2, parent: Control = null) -> void:
	node.position = at
	(parent if parent else _frame).add_child(node)


## A line of text. `way` is 0 to start at `at`, 1 for the middle and 2 to end there.
func _say(text: String, at: Vector2, tall: int, color := Look.TEXT, font: Font = Look.BODY, way := 0, parent: Control = null) -> Label:
	var l := Look.label(text, tall, color, font)
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, tall).x
	_put(l, at - Vector2(wide * way * 0.5, 0), parent)
	return l


## Text over several lines.
func _lines(text: String, at: Vector2, wide: float, tall: int, color := Look.MUTE, parent: Control = null) -> Label:
	var l := Look.label(text, tall, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size.x = wide
	l.custom_minimum_size.x = wide
	_put(l, at, parent)
	return l


func _heading(title: String, note := "") -> void:
	_say(title, Vector2(M, 40), 88, Look.TEXT, Look.HEAD)
	if note:
		_say(note, Vector2(M + 2, 144), 28, Look.MUTE)


## The choices along the top of a page, which the bumpers switch from anywhere; or, with
## `second`, a smaller row of them for the triggers. The highlight never has to go there.
func _tabs(names: Array, now: int, at: Vector2, go: Callable, second := false) -> TabStrip:
	var strip := TabStrip.new(names, now, controls, second)
	var step := func(way: int) -> void:
		sounds.play("ui_move")
		go.call(posmod(now + way, names.size()))
	strip.picked.connect(func(to: int) -> void:
		if to != now:
			sounds.play("ui_move")
			go.call(to), CONNECT_DEFERRED)
	if second:
		_triggers = step
	else:
		_shoulders = step
	_put(strip, at)
	return strip


## Hints along the bottom, naming the buttons of the device in use.
func _footer(items: Array) -> void:
	_put(_hints(items), Vector2(M, H - 84))


func _hints(items: Array) -> HintBar:
	var bar := HintBar.new(controls, items)
	bar.clicked.connect(func(id: String) -> void:
		if controls.capturing != "":
			return
		if id == "back" and _back.is_valid():
			sounds.play("ui_back")
			_back.call()
		elif _shortcuts.has(id):
			sounds.play("ui_accept")
			_shortcuts[id].call())
	return bar


func _button(text: String, at: Vector2, extent: Vector2, action: Callable, tall := 28, plain := Look.PLATE, font: Font = Look.BOLD) -> Button:
	var b := Button.new()
	b.text = text
	b.size = extent
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	Look.dress(b, tall, plain, font)
	if action.is_valid():
		b.pressed.connect(action)
	_wire(b)
	_put(b, at)
	return b


## The one that goes on: white, so that it is found at once.
func _main_button(text: String, at: Vector2, extent: Vector2, action: Callable, tall := 48) -> Button:
	var b := _button(text, at, extent, action, tall, Look.TEXT, Look.HEAD)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_color_override("font_color", Look.INK)
	b.add_theme_color_override("font_hover_color", Look.INK)
	b.add_theme_stylebox_override("disabled", Look.plate(Color(1, 1, 1, 0.10)))
	for on: bool in [true, false]: # the highlight lies under it
		(b.focus_entered if on else b.focus_exited).connect(func() -> void:
			b.add_theme_stylebox_override("normal", Look.plate(Color.TRANSPARENT if on else Look.TEXT))
			b.add_theme_stylebox_override("hover", Look.plate(Color.TRANSPARENT if on else Look.TEXT)))
	return b


## A picture that fills its place, cut to its shape.
func _picture(texture: Texture2D, spot: Rect2, parent: Control = null) -> TextureRect:
	var image := TextureRect.new()
	image.texture = texture
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	image.mouse_filter = MOUSE_FILTER_IGNORE
	image.size = spot.size
	_put(image, spot.position, parent)
	return image


func _add_row(row: OptionRow, at: Vector2, wide: float, tall := 60.0) -> void:
	row.custom_minimum_size = Vector2(wide, tall)
	row.size = Vector2(wide, tall)
	row.stepped.connect(func(_w: int) -> void: sounds.play("ui_move", 0.0, 1.12))
	_wire(row)
	_put(row, at)


## The mouse and the keyboard share one highlight. The mouse only takes it by
## moving: a page or list that changes under a resting mouse leaves it alone.
func _wire(b: Button) -> void:
	var take := func() -> void:
		if not b.disabled and not b.has_focus() and Engine.get_process_frames() - _moved_at <= 2:
			_by_mouse = true
			b.grab_focus()
			_by_mouse = false
	b.mouse_entered.connect(take)
	b.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			take.call())
	b.focus_entered.connect(func() -> void:
		if not _quiet:
			sounds.play("ui_move"))
	b.pressed.connect(func() -> void:
		_pressed = 1.0
		sounds.play("ui_accept"))


func _focus(b: Button) -> void:
	b.grab_focus()
	_quiet = false


## Buttons with a key keep the highlight when their page is drawn again.
func _keyed(b: Button, key: String) -> Button:
	b.set_meta("key", key)
	return b


func _focused_key() -> String:
	var b := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	return b.get_meta("key", "") if b else ""


func _find_key(key: String) -> Button:
	for child in _frame.get_children():
		if child is Button and child.get_meta("key", "") == key and child.focus_mode != FOCUS_NONE:
			return child
	return null
