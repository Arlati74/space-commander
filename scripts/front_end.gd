class_name FrontEnd
extends Control
## Every menu page: title, ship, blasters, opponent, settings, pause, results.
## Pages are laid out on a 1920x1080 frame kept in the middle of the window.

signal start_duel(foe_ship: String)
signal start_practice
signal resume
signal restart
signal leave
signal quit
signal settings_changed
signal preview(ship: String, guns: Array[String], skin: Dictionary) ## what the stage should show
signal slot_marked(slot: int) ## -1 for none

const SHIP_BARS := ["SPEED", "HANDLING", "TOUGHNESS", "FIREPOWER", "SIZE"]
const GUN_BARS := ["DAMAGE", "FIRE RATE", "RANGE", "BOLT SPEED"]

var settings: GameSettings
var sounds: Sounds
var controls: Controls
var page := ""

var _frame := Control.new()
var _shade := ColorRect.new()
var _back: Callable
var _practice := false
var _slot := 0
var _foe_ship := "random"
var _bars: Array[StatBar] = []
var _info: Array[Label] = []
var _pictures := {} ## thumbnails, rendered once
var _quiet := true
var _step_skin: Callable ## set while skins can be changed
var _views := {} ## ship -> the small world its thumbnail is taken in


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


func _ready() -> void:
	for id in ShipStats.IDS:
		_photograph_ship(id)
	for id in Blaster.IDS:
		var gun := MeshInstance3D.new()
		gun.mesh = ShipModel.build_gun(id)
		var material := ShaderMaterial.new()
		material.shader = preload("res://shaders/hull.gdshader")
		gun.material_override = material
		gun.position.z = -2.2
		var holder := Node3D.new()
		holder.add_child(gun)
		_pictures[id] = _photograph(holder, 5.4 / 1.5)
	_center()


func _center() -> void:
	_frame.position = ((size - _frame.size) * 0.5).round()


func _unhandled_input(event: InputEvent) -> void:
	if visible and _step_skin.is_valid() and event.is_pressed() and not event.is_echo():
		for way: int in [-1, 1]:
			var pad_button := JOY_BUTTON_LEFT_SHOULDER if way < 0 else JOY_BUTTON_RIGHT_SHOULDER
			var wanted: bool = event is InputEventJoypadButton and event.button_index == pad_button \
				or event is InputEventKey and event.physical_keycode == (KEY_Q if way < 0 else KEY_E)
			if wanted:
				_step_skin.call(way)
				return
	var wants_back := event.is_action_pressed("ui_cancel") and not event is InputEventJoypadMotion
	if page == "pause" and event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START and event.pressed:
		wants_back = true
	if visible and controls.capturing == "" and wants_back and _back.is_valid():
		sounds.play("ui_back")
		get_viewport().set_input_as_handled()
		_back.call()


func close() -> void:
	page = ""
	visible = false


func _open(id: String, shaded: bool, back := Callable()) -> void:
	page = id
	visible = true
	_quiet = true
	_shade.visible = shaded
	_back = back
	_bars.clear()
	_info.clear()
	for child in _frame.get_children():
		_frame.remove_child(child)
		child.queue_free()
	slot_marked.emit(-1)
	_step_skin = Callable()


# Pages ---------------------------------------------------------------------

func show_title() -> void:
	_open("title", false)
	_put(Ui.label("WINTER GAME", 170, Ui.WHITE, Ui.TITLE), Vector2(110, 90))
	_put(Ui.label("SPACE DUELS", 54, Ui.ORANGE, Ui.TITLE), Vector2(122, 270))
	var first := _button("DUEL VS AI", Vector2(110, 420), Vector2(520, 84), func() -> void: _practice = false; show_ships())
	var lan := _button("LAN DUEL  (COMING NEXT)", Vector2(94, 520), Vector2(520, 72), Callable(), 34)
	lan.disabled = true
	lan.focus_mode = FOCUS_NONE
	_button("FREE FLIGHT", Vector2(78, 608), Vector2(520, 72), func() -> void: _practice = true; show_ships())
	_button("SETTINGS", Vector2(62, 696), Vector2(520, 72), func() -> void: show_settings(show_title))
	_button("QUIT", Vector2(46, 784), Vector2(520, 72), func() -> void: quit.emit())
	preview.emit(settings.ship, settings.loadout(), settings.skin(settings.ship))
	_footer([["accept", "SELECT"]])
	_focus(first)


func show_ships() -> void:
	_open("ships", false, show_title)
	_heading("CHOOSE YOUR SHIP", "BIGGER SHIPS CARRY MORE GUNS, BUT TURN SLOWER AND ARE EASIER TO HIT")
	_side_panel(SHIP_BARS)
	var chosen: Button
	var tiles: Array[Button] = []
	var skin_row := SkinRow.new(settings)
	for i in 3:
		var stats := ShipStats.by_id(ShipStats.IDS[i])
		var tile := _tile(Vector2(300 + i * 350, 800), Vector2(330, 210), stats.display_name, "%d GUNS" % stats.gun_slots.size(), _pictures[stats.id])
		tile.focus_entered.connect(func() -> void:
			_describe_ship(stats)
			skin_row.show_ship(stats.id)
			skin_row.focus_neighbor_bottom = tile.get_path())
		tile.pressed.connect(func() -> void:
			settings.ship = stats.id
			show_guns())
		tiles.append(tile)
		if stats.id == settings.ship:
			chosen = tile
	skin_row.stepped.connect(func(_way: int) -> void:
		_photograph_ship(skin_row.ship)
		_describe_ship(ShipStats.by_id(skin_row.ship)))
	_add_row(skin_row, Vector2(330, 722), 1015)
	for tile in tiles:
		tile.focus_neighbor_top = skin_row.get_path()
	_step_skin = skin_row.step
	_footer([["accept", "SELECT"], ["skin", "CHANGE SKIN"], ["back", "BACK"]])
	_focus(chosen)


func show_guns() -> void:
	_open("guns", false, show_ships)
	var stats := ShipStats.by_id(settings.ship)
	_slot = 0
	_heading("ARM THE " + stats.display_name, "PICK A SLOT, THEN A BLASTER. MIX THEM HOWEVER YOU LIKE")
	_side_panel(GUN_BARS)
	var slots: Array[Button] = []
	var tiles: Array[Button] = []
	var ready := _button("READY", Vector2(1480, 860), Vector2(340, 100), func() -> void:
		settings.save_file()
		if _practice:
			start_practice.emit()
		else:
			show_opponent(), 52)
	for i in stats.gun_slots.size():
		var b := _button("", Vector2(100 - i * 13, 250 + i * 82), Vector2(400, 70), Callable(), 32)
		b.focus_entered.connect(func() -> void:
			_mark_slot(i, slots)
			_describe_gun(settings.guns[i]))
		b.pressed.connect(func() -> void: tiles[Blaster.IDS.find(settings.guns[i])].grab_focus())
		slots.append(b)
	var all := _button("COPY GUN 1 TO ALL", Vector2(100 - slots.size() * 13, 262 + slots.size() * 82), Vector2(400, 56), func() -> void:
		settings.guns.fill(settings.guns[0])
		_mark_slot(_slot, slots)
		preview.emit(settings.ship, settings.loadout(), settings.skin(settings.ship)), 26)
	for i in Blaster.IDS.size():
		var id := Blaster.IDS[i]
		var tile := _tile(Vector2(110 + i * 330, 800), Vector2(310, 210), Blaster.ALL[id].name, "", _pictures[id])
		tile.focus_entered.connect(_describe_gun.bind(id))
		tile.pressed.connect(func() -> void:
			settings.guns[_slot] = id
			preview.emit(settings.ship, settings.loadout(), settings.skin(settings.ship))
			if _slot + 1 < slots.size():
				_mark_slot(_slot + 1, slots)
			else:
				_mark_slot(_slot, slots)
				ready.grab_focus())
		tiles.append(tile)
	# Arrow keys should move between the slot list and the blaster tiles sensibly.
	all.focus_neighbor_bottom = tiles[0].get_path()
	for t in tiles:
		t.focus_neighbor_top = slots[0].get_path()
	tiles[-1].focus_neighbor_right = ready.get_path()
	ready.focus_neighbor_left = tiles[-1].get_path()
	_footer([["accept", "FIT"], ["back", "BACK"]])
	preview.emit(settings.ship, settings.loadout(), settings.skin(settings.ship))
	_mark_slot(0, slots)
	_focus(tiles[Blaster.IDS.find(settings.guns[0])])


func show_opponent() -> void:
	_open("opponent", false, show_guns)
	_heading("CHOOSE YOUR OPPONENT", "FIRST TO %d ROUNDS WINS" % Duel.WINS)
	var chosen: Button
	var keys := AiPilot.SKILLS.keys()
	for i in keys.size():
		var skill: Dictionary = AiPilot.SKILLS[keys[i]]
		var b := _button("", Vector2(110 - i * 20, 260 + i * 130), Vector2(600, 114), func() -> void:
			settings.skill = keys[i]
			settings.save_file()
			start_duel.emit(ShipStats.IDS.pick_random() if _foe_ship == "random" else _foe_ship))
		var name_label := Ui.label(skill.name, 50, Ui.WHITE, Ui.TITLE)
		var note := Ui.label(skill.blurb, 27, Ui.ICE)
		_put(name_label, Vector2(32, 4), b)
		_put(note, Vector2(26, 64), b)
		_tint_on_focus(b, name_label, Ui.WHITE)
		_tint_on_focus(b, note, Ui.ICE)
		if keys[i] == settings.skill:
			chosen = b
	var choices: Array[String] = ["random"]
	choices.append_array(ShipStats.IDS)
	var show_foe := func() -> void:
		var shown := settings.ship if _foe_ship == "random" else _foe_ship
		preview.emit(shown, ["pulse"] as Array[String], settings.skin(shown) if _foe_ship == "random" else Skins.RIVAL)
	var row := OptionRow.new("THEIR SHIP", func() -> String: return _foe_ship.to_upper())
	row.stepped.connect(func(way: int) -> void:
		_foe_ship = choices[posmod(choices.find(_foe_ship) + way, choices.size())]
		show_foe.call())
	_add_row(row, Vector2(44, 676), 600)
	_footer([["accept", "START DUEL"], ["back", "BACK"]])
	show_foe.call()
	_focus(chosen)


func show_settings(back: Callable) -> void:
	_open("settings", true, func() -> void: settings.save_file(); back.call())
	_put(Ui.label("SETTINGS", 104, Ui.WHITE, Ui.TITLE), Vector2(100, 34))
	var on := func(value: bool) -> String: return "ON" if value else "OFF"
	var percent := func(value: float) -> String: return "%d%%" % roundi(value * 100)
	var step := func(value: float, way: int, size_of: float, low: float, high: float) -> float:
		return clampf(snappedf(value + way * size_of, size_of), low, high)
	var rows: Array[Button] = []
	var add := func(column: int, line: int, title: String, reader: Callable, change: Callable) -> void:
		var row := OptionRow.new(title, reader)
		row.stepped.connect(func(way: int) -> void:
			change.call(way)
			settings_changed.emit())
		_add_row(row, Vector2(110 + column * 870 - line * 9, 224 + line * 61), 800)
		rows.append(row)
	_put(Ui.label("CONTROLS AND AIMING", 34, Ui.ORANGE, Ui.STRONG), Vector2(140, 178))
	_put(Ui.label("PICTURE AND SOUND", 34, Ui.ORANGE, Ui.STRONG), Vector2(1010, 178))
	add.call(0, 0, "AIMING MARK", func() -> String: return "LAG PIP" if settings.pip == "lag" else "LEAD PIP", func(_w: int) -> void: settings.pip = "lead" if settings.pip == "lag" else "lag")
	add.call(0, 1, "MOUSE SENSITIVITY", func() -> String: return "%.1f" % settings.sensitivity, func(w: int) -> void: settings.sensitivity = step.call(settings.sensitivity, w, 0.1, 0.2, 3.0))
	add.call(0, 2, "MOUSE DEADZONE", func() -> String: return percent.call(settings.mouse_deadzone), func(w: int) -> void: settings.mouse_deadzone = step.call(settings.mouse_deadzone, w, 0.01, 0.0, 0.3))
	add.call(0, 3, "MOUSE INVERT PITCH", func() -> String: return on.call(settings.invert_y), func(_w: int) -> void: settings.invert_y = not settings.invert_y)
	add.call(0, 4, "STICK TURN SENSITIVITY", func() -> String: return "%.1f" % settings.stick_sensitivity, func(w: int) -> void: settings.stick_sensitivity = step.call(settings.stick_sensitivity, w, 0.1, 0.3, 1.5))
	add.call(0, 5, "STICK LOOK SENSITIVITY", func() -> String: return "%.1f" % settings.look_sensitivity, func(w: int) -> void: settings.look_sensitivity = step.call(settings.look_sensitivity, w, 0.1, 0.3, 2.0))
	add.call(0, 6, "STICK DEADZONE", func() -> String: return percent.call(settings.stick_deadzone), func(w: int) -> void: settings.stick_deadzone = step.call(settings.stick_deadzone, w, 0.01, 0.0, 0.4))
	add.call(0, 7, "STICK INVERT PITCH", func() -> String: return on.call(settings.invert_stick), func(_w: int) -> void: settings.invert_stick = not settings.invert_stick)
	add.call(0, 8, "CONTROLLER THROTTLE", func() -> String: return "STAYS SET" if settings.set_throttle else "HOLD", func(_w: int) -> void: settings.set_throttle = not settings.set_throttle)
	add.call(0, 9, "VIBRATION", func() -> String: return on.call(settings.vibration), func(_w: int) -> void: settings.vibration = not settings.vibration)
	add.call(1, 0, "VIEW", func() -> String: return "COCKPIT" if settings.cockpit_view else "CHASE", func(_w: int) -> void: settings.cockpit_view = not settings.cockpit_view)
	add.call(1, 1, "FIELD OF VIEW", func() -> String: return "%d" % settings.fov, func(w: int) -> void: settings.fov = step.call(settings.fov, w, 5.0, 60.0, 110.0))
	add.call(1, 2, "VOLUME", func() -> String: return percent.call(settings.volume), func(w: int) -> void: settings.volume = step.call(settings.volume, w, 0.1, 0.0, 1.0))
	add.call(1, 3, "3D RESOLUTION", func() -> String: return percent.call(settings.render_scale), func(w: int) -> void: settings.render_scale = clampf(settings.render_scale + w * 0.125, 0.5, 1.0))
	add.call(1, 4, "SMOOTH EDGES", func() -> String: return ["OFF", "2X", "4X"][settings.antialias], func(w: int) -> void: settings.antialias = posmod(settings.antialias + w, 3))
	add.call(1, 5, "GLOW", func() -> String: return on.call(settings.bloom), func(_w: int) -> void: settings.bloom = not settings.bloom)
	add.call(1, 6, "FULLSCREEN", func() -> String: return on.call(settings.fullscreen), func(_w: int) -> void: settings.fullscreen = not settings.fullscreen)
	add.call(1, 7, "FRAME RATE", func() -> String: return "%d" % settings.frame_rate if settings.frame_rate > 0 else "MATCH SCREEN", func(w: int) -> void:
		var rates := GameSettings.FRAME_RATES
		settings.frame_rate = rates[posmod(rates.find(settings.frame_rate) + w, rates.size())])
	add.call(1, 8, "SHOW FPS", func() -> String: return on.call(settings.show_fps), func(_w: int) -> void: settings.show_fps = not settings.show_fps)
	rows.append(_button("CHANGE BUTTONS AND KEYS", Vector2(110 - 81, 848), Vector2(560, 76), func() -> void: show_bindings(show_settings.bind(back))))
	rows.append(_button("DONE", Vector2(110 - 81 + 590, 848), Vector2(300, 76), func() -> void: _back.call()))
	# Up and down run through the left column, then the right one, then the buttons.
	_chain(rows)
	_footer([["accept", "CHANGE"], ["back", "BACK"]])
	_focus(rows[0])


## Every action with its controller and keyboard binding.
func show_bindings(back: Callable, stay := "") -> void:
	_open("bindings", true, func() -> void: settings.save_file(); back.call())
	_put(Ui.label("BUTTONS AND KEYS", 84, Ui.WHITE, Ui.TITLE), Vector2(100, 24))
	var layouts: Array = Controls.LAYOUTS.keys()
	var layout := OptionRow.new("CONTROLLER LAYOUT", func() -> String: return settings.pad_layout.to_upper())
	layout.stepped.connect(func(way: int) -> void:
		controls.use_layout(layouts[posmod(layouts.find(settings.pad_layout) + way, layouts.size())])
		show_bindings.call_deferred(back, "layout"))
	_add_row(layout, Vector2(760, 44), 760)
	_button("RESET KEYS", Vector2(1550, 44), Vector2(270, 54), func() -> void:
		controls.reset_keyboard()
		show_bindings.call_deferred(back, "layout"), 30)
	var target: Button = layout
	var half := ceili(Controls.ACTIONS.size() / 2.0)
	for column in 2:
		var x := 110 + column * 880
		_put(Ui.label("CONTROLLER", 25, Ui.ORANGE, Ui.STRONG), Vector2(x + 290, 124))
		_put(Ui.label("KEYBOARD AND MOUSE", 25, Ui.ORANGE, Ui.STRONG), Vector2(x + 575, 124))
	for i in Controls.ACTIONS.size():
		var action: String = Controls.ACTIONS[i][0]
		var at := Vector2(110 + (880 if i >= half else 0), 160 + (i % half) * 60)
		_put(Ui.label(Controls.ACTIONS[i][1], 28, Ui.WHITE, Ui.STRONG), at + Vector2(0, 10))
		for pad: bool in [true, false]:
			var spot := at + Vector2(270 if pad else 555, 0)
			var by_mouse: String = "MOUSE" if action in Controls.TURN else "LOOK + MOUSE" if action in Controls.LOOK else "NOT NEEDED" if action == "modifier" else ""
			if not pad and by_mouse != "":
				_put(Ui.label(by_mouse, 26, Color(Ui.DIM, 0.7), Ui.STRONG), spot + Vector2(28, 11))
				continue
			var b := _button("", spot, Vector2(272, 54), Callable(), 27)
			b.text = controls.describe(controls.pad_binding(action) if pad else controls.key_binding(action))
			b.clip_text = true
			b.pressed.connect(_rebind.bind(b, action, pad, back))
			if stay == "%s %s" % [action, pad]:
				target = b
	_footer([["accept", "CHANGE"], ["back", "BACK"]])
	_focus(target)


func _rebind(b: Button, action: String, pad: bool, back: Callable) -> void:
	if controls.capturing != "":
		return
	b.text = "PRESS A BUTTON" if pad else "PRESS A KEY"
	for other in _frame.get_children():
		if other is Button and other != b:
			other.disabled = true
			other.focus_mode = FOCUS_NONE
	b.set_block_signals(true) # the next press is a binding, not a click
	controls.capture(action, pad)
	await controls.captured
	# Let go of the new button first, or it would also press something here.
	await get_tree().create_timer(0.25, true).timeout
	if page == "bindings":
		show_bindings(back, "%s %s" % [action, pad])


func show_pause(practice: bool) -> void:
	_open("pause", true, func() -> void: resume.emit())
	_put(Ui.label("PAUSED", 130, Ui.WHITE, Ui.TITLE), Vector2(110, 120))
	var first := _button("RESUME", Vector2(110, 340), Vector2(480, 84), func() -> void: resume.emit())
	_button("RESTART" if practice else "RESTART MATCH", Vector2(94, 440), Vector2(480, 72), func() -> void: restart.emit())
	_button("SETTINGS", Vector2(78, 528), Vector2(480, 72), func() -> void: show_settings(show_pause.bind(practice)))
	_button("MAIN MENU", Vector2(62, 616), Vector2(480, 72), func() -> void: leave.emit())
	_footer([["accept", "SELECT"], ["back", "RESUME"]])
	_focus(first)


func show_results(won: bool, duel: Duel, foe_name: String) -> void:
	_open("results", true)
	_put(Ui.label("VICTORY" if won else "DEFEATED", 190, Ui.ORANGE if won else Ui.RED, Ui.TITLE), Vector2(110, 90))
	_put(Ui.label("YOU  %d - %d  %s" % [duel.score[0], duel.score[1], foe_name], 64, Ui.WHITE, Ui.TITLE), Vector2(122, 300))
	var me := duel.fighters[0]
	var foe := duel.fighters[1]
	var lines := [["DAMAGE DEALT", me.damage_dealt, foe.damage_dealt, "%d"],
		["ACCURACY", _accuracy(me), _accuracy(foe), "%d%%"]]
	_put(Ui.label("YOU", 28, Ui.DIM, Ui.STRONG), Vector2(470, 416))
	_put(Ui.label(foe_name, 28, Ui.DIM, Ui.STRONG), Vector2(620, 416))
	for i in lines.size():
		var y := 456 + i * 52
		_put(Ui.label(lines[i][0], 34, Ui.DIM, Ui.STRONG), Vector2(122, y))
		_put(Ui.label(lines[i][3] % roundi(lines[i][1]), 38, Ui.WHITE, Ui.STRONG), Vector2(470, y - 3))
		_put(Ui.label(lines[i][3] % roundi(lines[i][2]), 38, Ui.WHITE, Ui.STRONG), Vector2(620, y - 3))
	_put(Ui.label("FIGHT TIME  %s" % Hud.clock_text(duel.clock), 34, Ui.DIM, Ui.STRONG), Vector2(122, 564))
	var first := _button("REMATCH", Vector2(110, 670), Vector2(480, 84), func() -> void: restart.emit())
	_button("CHANGE SHIP", Vector2(94, 770), Vector2(480, 72), func() -> void: leave.emit(); show_ships())
	_button("MAIN MENU", Vector2(78, 858), Vector2(480, 72), func() -> void: leave.emit())
	_focus(first)


## Makes up and down step through buttons in order, round and round.
func _chain(buttons: Array[Button]) -> void:
	for i in buttons.size():
		buttons[i].focus_neighbor_bottom = buttons[(i + 1) % buttons.size()].get_path()
		buttons[i].focus_neighbor_top = buttons[i - 1].get_path()


# Pieces --------------------------------------------------------------------

static func _accuracy(f: Fighter) -> float:
	var fired := 0.0
	var pellets := 0.0
	for gun in f.guns:
		pellets += Blaster.ALL[gun].pellets
	fired = f.shots * pellets / f.guns.size()
	return minf(100.0 * f.hits / maxf(fired, 1.0), 100.0)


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
	row.size = Vector2(width, 54)
	row.custom_minimum_size.x = width
	row.stepped.connect(func(_w: int) -> void: sounds.play("ui_move", 0.0, 1.2))
	_wire(row)
	_put(row, at)


## The mouse and the keyboard share one highlight.
func _wire(b: Button) -> void:
	b.mouse_entered.connect(func() -> void:
		if not b.disabled:
			b.grab_focus())
	b.focus_entered.connect(func() -> void:
		if not _quiet:
			sounds.play("ui_move"))
	b.pressed.connect(func() -> void: sounds.play("ui_accept"))


func _focus(b: Button) -> void:
	b.grab_focus()
	_quiet = false


func _side_panel(bars: Array) -> void:
	var back := Panel.new()
	back.add_theme_stylebox_override("panel", Ui.box(Ui.PANEL, 0.0))
	back.mouse_filter = MOUSE_FILTER_IGNORE
	back.size = Vector2(510, 230 + bars.size() * 46)
	_put(back, Vector2(1340, 230))
	for at: Array in [[Vector2(1366, 240), 66, Ui.WHITE, Ui.TITLE], [Vector2(1368, 316), 30, Ui.ORANGE, Ui.STRONG], [Vector2(1368, 356), 28, Ui.ICE, Ui.TEXT]]:
		var l := Ui.label("", at[1], at[2], at[3])
		l.size.x = 460
		_put(l, at[0])
		_info.append(l)
	_info[2].autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info[2].size = Vector2(460, 70)
	for i in bars.size():
		var bar := StatBar.new(bars[i])
		_put(bar, Vector2(1368, 440 + i * 46))
		_bars.append(bar)


func _describe_ship(stats: ShipStats) -> void:
	_info[0].text = stats.display_name
	_info[1].text = stats.role
	_info[2].text = stats.blurb
	var values := [stats.cruise_speed / 165.0, stats.turn_rate.x / 75.0, (stats.hull + stats.shield) / 285.0, stats.gun_slots.size() / 4.0, stats.collision_radius / 9.2]
	for i in values.size():
		_bars[i].value = clampf(values[i], 0.05, 1.0)
	preview.emit(stats.id, settings.guns.slice(0, stats.gun_slots.size()), settings.skin(stats.id))


func _describe_gun(id: String) -> void:
	var gun: Dictionary = Blaster.ALL[id]
	_info[0].text = gun.name
	_info[1].text = "%d DAMAGE PER SECOND" % roundi(Blaster.damage_per_second(id))
	_info[2].text = gun.blurb
	var values := [sqrt(gun.damage * gun.pellets / 21.0), sqrt(gun.rate / 12.0), gun.range / 1800.0, gun.speed / 1150.0]
	for i in values.size():
		_bars[i].value = clampf(values[i], 0.05, 1.0)


func _mark_slot(index: int, slots: Array[Button]) -> void:
	_slot = index
	for i in slots.size():
		slots[i].text = "GUN %d    %s" % [i + 1, Blaster.ALL[settings.guns[i]].name]
		Ui.dress(slots[i], 32, i == index)
	slot_marked.emit(index)


## Takes the thumbnail again whenever the skin changes.
func _photograph_ship(id: String) -> void:
	var stats := ShipStats.by_id(id)
	var model := ShipModel.new(stats, ["pulse"] as Array[String], settings.skin(id))
	if not _views.has(id):
		_pictures[id] = _photograph(model, stats.collision_radius * 2.6)
		_views[id] = {"view": model.get_parent(), "model": model}
		return
	_views[id].model.queue_free()
	_views[id].model = model
	_views[id].view.add_child(model)
	# The old model leaves at the end of this frame, so take the picture after it.
	await get_tree().process_frame
	_views[id].view.render_target_update_mode = SubViewport.UPDATE_ONCE


## Renders a model to a texture in a small world of its own.
func _photograph(subject: Node3D, distance: float) -> Texture2D:
	var view := SubViewport.new()
	view.size = Vector2i(480, 260)
	view.transparent_bg = true
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	view.add_child(subject)
	var camera := Camera3D.new()
	camera.fov = 32
	view.add_child(camera)
	camera.look_at_from_position(Vector3(-0.75, 0.55, -1.0).normalized() * distance * 1.5, Vector3.ZERO)
	var light := DirectionalLight3D.new()
	view.add_child(light)
	light.look_at_from_position(Vector3(-0.2, 1.2, -1.0), Vector3.ZERO)
	light.light_energy = 1.5
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color(0, 0, 0, 0)
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.5, 0.6, 0.9)
	world.environment.ambient_light_energy = 0.7
	view.add_child(world)
	add_child(view)
	return view.get_texture()
