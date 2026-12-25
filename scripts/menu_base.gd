class_name MenuBase
extends Control
## What every menu page is made of. Pages are laid out on a 1920x1080 frame kept
## in the middle of the window.

var settings: GameSettings
var sounds: Sounds
var controls: Controls
var page := ""

var _frame := Control.new()
var _shade := ColorRect.new()
var _back: Callable
var _quiet := true
var _shoulders: Callable ## takes -1 or 1 from the shoulder buttons, or Q and E
var _came_from := "" ## the page before this one
var _used := {} ## page -> number of the button last pressed there
var _by_mouse := false ## the highlight is being moved by the mouse right now
var _moved_at := -10 ## the frame in which the mouse last really moved
var _held := "" ## direction held on the controller
var _wait := 0.0


func _init(game_settings: GameSettings, sound: Sounds, game_controls: Controls) -> void:
	settings = game_settings
	controls = game_controls
	sounds = sound
	set_anchors_preset(PRESET_FULL_RECT)
	_shade.set_anchors_preset(PRESET_FULL_RECT)
	_shade.color = Color(0.01, 0.02, 0.06, 0.62)
	_shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_shade)
	add_child(_frame)
	_frame.size = Vector2(1920, 1080)
	resized.connect(_center)


func _center() -> void:
	_frame.position = ((size - _frame.size) * 0.5).round()


func _input(event: InputEvent) -> void:
	OptionRow.notice(event)
	if event is InputEventMouseMotion and event.screen_relative != Vector2.ZERO:
		_moved_at = Engine.get_process_frames()


## A direction held on the controller repeats, as a held key does.
func _process(dt: float) -> void:
	var way := controls.menu_direction() if visible and controls.capturing == "" else ""
	if way != _held:
		_held = way
		_wait = 0.4
		return
	_wait -= dt
	var at := get_viewport().gui_get_focus_owner()
	if way == "" or _wait > 0.0 or at == null:
		return
	_wait = 0.07
	if way in ["ui_left", "ui_right"]:
		if at is TabStrip or at is OptionRow and not at.rapid:
			return
	else: # stop at the ends instead of going round
		var next := at.find_valid_focus_neighbor(SIDE_BOTTOM if way == "ui_down" else SIDE_TOP)
		if next == null or (next.global_position.y > at.global_position.y) != (way == "ui_down"):
			return
	var again := InputEventAction.new()
	again.action = way
	again.pressed = true
	get_viewport().push_input(again)


func close() -> void:
	if controls.capturing != "":
		controls.cancel_capture()
	page = ""
	visible = false


## Clears the frame for a new page.
func _open(id: String, shaded: bool, back := Callable()) -> void:
	if controls.capturing != "":
		controls.cancel_capture()
	if page != id:
		_came_from = page
	page = id
	_shoulders = Callable()
	visible = true
	_quiet = true
	_shade.visible = shaded
	_back = back
	for child in _frame.get_children():
		_frame.remove_child(child)
		child.queue_free()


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
	b.focus_entered.connect(func() -> void: l.add_theme_color_override("font_color", Ui.INK))
	b.focus_exited.connect(func() -> void: l.add_theme_color_override("font_color", color))


func _put(node: Control, at: Vector2, parent: Control = null) -> void:
	node.position = at
	(parent if parent else _frame).add_child(node)


func _heading(title: String, note: String) -> void:
	_put(Ui.label(title, 104, Ui.WHITE, Ui.TITLE), Vector2(100, 34))
	_put(Ui.label(note, 32, Ui.ICE, Ui.STRONG), Vector2(110, 160))


## Hints along the bottom, naming the buttons of the device in use.
func _footer(items: Array) -> void:
	var bar := HintBar.new(controls, items)
	bar.clicked.connect(func(id: String) -> void:
		if id == "back" and _back.is_valid() and controls.capturing == "":
			sounds.play("ui_back")
			_back.call())
	_put(bar, Vector2(110, 1024))


func _button(text: String, at: Vector2, extent: Vector2, action: Callable, font_size := 40) -> Button:
	var b := Button.new()
	b.text = text
	b.size = extent
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	Ui.dress(b, font_size)
	if action.is_valid():
		b.pressed.connect(action)
	_wire(b)
	_put(b, at)
	return b


func _tile(at: Vector2, extent: Vector2, title: String, note: String, picture: Texture2D) -> Button:
	var b := _button("", at, extent, Callable())
	var image := TextureRect.new()
	image.texture = picture
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = MOUSE_FILTER_IGNORE
	image.size = Vector2(extent.x - 20, extent.y - 52)
	_put(image, Vector2(10, 2), b)
	var name_label := Ui.label(title, 38, Ui.WHITE, Ui.TITLE)
	_put(name_label, Vector2(18, extent.y - 56), b)
	var note_label := Ui.label(note, 28, Ui.ICE, Ui.STRONG)
	_put(note_label, Vector2(extent.x - 112, extent.y - 48), b)
	_tint_on_focus(b, name_label, Ui.WHITE)
	_tint_on_focus(b, note_label, Ui.ICE)
	return b


func _add_row(row: OptionRow, at: Vector2, width: float) -> void:
	row.custom_minimum_size.x = width
	row.size = Vector2(width, 54)
	row.stepped.connect(func(_w: int) -> void: sounds.play("ui_move", 0.0, 1.2))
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
	b.pressed.connect(func() -> void: sounds.play("ui_accept"))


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
