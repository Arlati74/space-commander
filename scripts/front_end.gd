class_name FrontEnd
extends OnlineMenu
## The offline menu pages: title, ship, blasters, opponent, map, settings, pause
## and results.

signal start_duel(foe_ship: String, map: String)
signal start_practice(map: String)
signal resume
signal restart
signal leave ## the match, and the lobby if there is one
signal back_to_lobby
signal quit
signal settings_changed
signal preview(ship: String, guns: Array[String], skin: Dictionary) ## what the stage should show
signal slot_marked(slot: int) ## -1 for none

const SHIP_BARS := ["SPEED", "HANDLING", "TOUGHNESS", "FIREPOWER", "SIZE"]
const GUN_BARS := ["DAMAGE", "FIRE RATE", "RANGE", "BOLT SPEED"]

var _purpose := "ai" ## what the ship is being chosen for: ai, practice, low or lobby
var _slot := 0
var _foe_ship := "random"
var _bars: Array[StatBar] = []
var _info: Array[Label] = []
var _pictures := {} ## thumbnails, rendered once
var _step_skin: Callable ## set while skins can be changed
var _gun_views := {}
var _views := {} ## ship -> the small world its thumbnail is taken in


func _ready() -> void:
	take_pictures()
	_center()


## The thumbnails of ships and blasters, again when the style changes.
func take_pictures() -> void:
	for id in ShipStats.IDS:
		_photograph_ship(id)
	for id in Blaster.IDS:
		if _gun_views.has(id):
			_gun_views[id].render_target_update_mode = SubViewport.UPDATE_ONCE
			continue
		var gun := MeshInstance3D.new()
		gun.mesh = ShipModel.build_gun(id)
		gun.material_override = Style.hull(0.35, Color.WHITE, 2.5)
		gun.position.z = -2.2
		var holder := Node3D.new()
		holder.add_child(gun)
		_pictures[id] = _photograph(holder, 5.4 / 1.5)
		_gun_views[id] = holder.get_parent()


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


func _open(id: String, shaded: bool, back := Callable()) -> void:
	super(id, shaded, back)
	_bars.clear()
	_info.clear()
	slot_marked.emit(-1)
	_step_skin = Callable()


# Pages ---------------------------------------------------------------------

func show_title() -> void:
	if settings.username == "":
		show_name(show_title)
		return
	net.search(false)
	_open("title", false)
	_put(Ui.label("SPACE COMMANDER", 170, Ui.WHITE, Ui.TITLE), Vector2(110, 90))
	_put(Ui.label("SPACE DUELS", 54, Ui.ORANGE, Ui.TITLE), Vector2(122, 270))
	var first := _button("DUEL VS AI", Vector2(110, 396), Vector2(520, 84), func() -> void: choose_ship("ai"))
	var rows: Array[Button] = [first,
		_button("MULTIPLAYER", Vector2(95, 492), Vector2(520, 66), func() -> void: show_lobbies()),
		_button("FREE FLIGHT", Vector2(82, 570), Vector2(520, 66), func() -> void: choose_ship("practice")),
		_button("LOW FLYING", Vector2(69, 648), Vector2(520, 66), func() -> void: choose_ship("low"))]
	var style := OptionRow.new("GRAPHICS", _style_name)
	style.stepped.connect(func(way: int) -> void:
		_switch_style(way)
		settings.save_file()
		settings_changed.emit())
	_add_row(style, Vector2(56, 732), 520)
	rows.append(style)
	rows.append(_button("SETTINGS", Vector2(43, 804), Vector2(520, 66), func() -> void: show_settings(show_title)))
	rows.append(_button("QUIT", Vector2(30, 882), Vector2(520, 66), func() -> void: quit.emit()))
	_chain(rows)
	preview.emit(settings.ship, settings.loadout(), settings.skin(settings.ship))
	_footer([["accept", "SELECT"]])
	_focus(first)


func choose_ship(purpose: String) -> void:
	_purpose = purpose
	show_ships()


func show_ships() -> void:
	_open("ships", false, return_to_lobby if _purpose == "lobby" else show_title)
	_heading("CHOOSE YOUR SHIP", "ALL SHIPS FLY MUCH FASTER DOWN HERE. SMALL ONES TURN BEST" if _purpose == "low" else "BIGGER SHIPS CARRY MORE GUNS, BUT TURN SLOWER AND ARE EASIER TO HIT")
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
			if _purpose == "low": # nothing to shoot at down there
				settings.save_file()
				show_maps(show_ships, func(map: String) -> void: start_practice.emit(map), true)
			else:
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
	var ready := _button("READY", Vector2(1480, 860), Vector2(340, 100), _armed, 52)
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


func _armed() -> void:
	settings.save_file()
	match _purpose:
		"practice": show_maps(show_guns, func(map: String) -> void: start_practice.emit(map))
		"lobby": return_to_lobby()
		_: show_opponent()


func show_opponent() -> void:
	_open("opponent", false, show_guns)
	_heading("CHOOSE YOUR OPPONENT", "FIRST TO 3 ROUNDS WINS")
	var chosen: Button
	var keys := AiPilot.SKILLS.keys()
	for i in keys.size():
		var skill: Dictionary = AiPilot.SKILLS[keys[i]]
		var b := _button("", Vector2(110 - i * 20, 260 + i * 130), Vector2(600, 114), func() -> void:
			settings.skill = keys[i]
			settings.save_file()
			show_maps(show_opponent, func(map: String) -> void: start_duel.emit(_foe_ship, map)))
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
	_footer([["accept", "SELECT"], ["back", "BACK"]])
	show_foe.call()
	_focus(chosen)


## Tiles for every map, starting on random.
## The maps in space, or the planets for low flying.
func show_maps(back: Callable, go: Callable, planets := false) -> void:
	_open("maps", false, back)
	if planets:
		_heading("CHOOSE THE PLANET", "THE LAND NEVER ENDS, AND IT IS NEW EVERY TIME")
	else:
		_heading("CHOOSE THE MAP", "EVERY MAP HAS ITS OWN COVER, SKY AND RACE COURSE")
	var all := Planets.ALL if planets else Maps.ALL
	var ids: Array[String] = [Planets.RANDOM if planets else "random"]
	ids.append_array(Planets.IDS if planets else Maps.IDS)
	var tiles: Array[Button] = []
	var across := 3 if ids.size() <= 6 else 4 # two rows
	var wide := 550.0 if across == 3 else 414.0
	for i in ids.size():
		var id := ids[i]
		var known := all.has(id)
		var line := floorf(i / float(across))
		var tile := _tile(Vector2(110 + (i % across) * (wide + 25) - line * 56, 250 + line * 372), Vector2(wide, 350), Planets.title(id) if planets else Maps.title(id), "", Planets.picture(id, settings.realistic) if planets else Maps.picture(id, settings.realistic))
		var note := Ui.label(all[id].blurb if known else "Let the game pick one.", 25 if across == 3 else 21, Ui.ICE)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.size = Vector2(wide - (50 if across == 3 else 70), 60)
		note.add_theme_constant_override("line_spacing", -4)
		_put(note, Vector2(12, 312 if across == 3 else 286), tile)
		_tint_on_focus(tile, note, Ui.ICE)
		tile.get_child(1).position.y = 262 if across == 3 else 232
		tile.get_child(0).size.y = 254 if across == 3 else 222
		tile.pressed.connect(go.bind(id))
		tiles.append(tile)
	for i in tiles.size():
		var other := (i + across) % (across * 2) # in the other row, or its last tile
		tiles[i].focus_neighbor_left = tiles[posmod(i - 1, tiles.size())].get_path()
		tiles[i].focus_neighbor_right = tiles[(i + 1) % tiles.size()].get_path()
		tiles[i].focus_neighbor_top = tiles[mini(other, tiles.size() - 1)].get_path()
		tiles[i].focus_neighbor_bottom = tiles[mini(other, tiles.size() - 1)].get_path()
	_footer([["accept", "START"], ["back", "BACK"]])
	_focus(tiles[0])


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
		_add_row(row, Vector2(110 + column * 870 - line * 8, 224 + line * 56), 800)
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
	add.call(0, 10, "LAUNCH SCENE", func() -> String: return on.call(settings.launch_scene), func(_w: int) -> void: settings.launch_scene = not settings.launch_scene)
	add.call(1, 0, "GRAPHICS STYLE", _style_name, _switch_style)
	add.call(1, 1, "VIEW", func() -> String: return "COCKPIT" if settings.cockpit_view else "CHASE", func(_w: int) -> void: settings.cockpit_view = not settings.cockpit_view)
	add.call(1, 2, "FIELD OF VIEW", func() -> String: return "%d" % settings.fov, func(w: int) -> void: settings.fov = step.call(settings.fov, w, 5.0, 60.0, 110.0))
	add.call(1, 3, "VOLUME", func() -> String: return percent.call(settings.volume), func(w: int) -> void: settings.volume = step.call(settings.volume, w, 0.1, 0.0, 1.0))
	add.call(1, 4, "3D RESOLUTION", func() -> String: return percent.call(settings.render_scale), func(w: int) -> void: settings.render_scale = clampf(settings.render_scale + w * 0.125, 0.5, 1.0))
	add.call(1, 5, "SMOOTH EDGES", func() -> String: return ["OFF", "2X", "4X"][settings.antialias], func(w: int) -> void: settings.antialias = posmod(settings.antialias + w, 3))
	add.call(1, 6, "GLOW", func() -> String: return on.call(settings.bloom), func(_w: int) -> void: settings.bloom = not settings.bloom)
	add.call(1, 7, "FULLSCREEN", func() -> String: return on.call(settings.fullscreen), func(_w: int) -> void: settings.fullscreen = not settings.fullscreen)
	add.call(1, 8, "FRAME RATE", func() -> String: return "%d" % settings.frame_rate if settings.frame_rate > 0 else "MATCH SCREEN", func(w: int) -> void:
		var rates := GameSettings.FRAME_RATES
		settings.frame_rate = rates[posmod(rates.find(settings.frame_rate) + w, rates.size())])
	add.call(1, 9, "SHOW FPS", func() -> String: return on.call(settings.show_fps), func(_w: int) -> void: settings.show_fps = not settings.show_fps)
	var name_row := OptionRow.new("PILOT NAME", func() -> String: return settings.username.to_upper())
	name_row.stepped.connect(func(_w: int) -> void: show_name.call_deferred(show_settings.bind(back)))
	_add_row(name_row, Vector2(110 + 870 - 80, 224 + 10 * 56), 800)
	rows.append(name_row)
	rows.append(_button("CHANGE BUTTONS AND KEYS", Vector2(110 - 81, 848), Vector2(560, 76), func() -> void: show_bindings(show_settings.bind(back))))
	rows.append(_button("DONE", Vector2(110 - 81 + 590, 848), Vector2(240, 76), func() -> void: _back.call()))
	# Up and down run through the left column, then the right one, then the buttons.
	_chain(rows)
	_footer([["accept", "CHANGE"], ["back", "BACK"]])
	_focus(rows[0])


func _style_name() -> String:
	return "REALISTIC" if settings.realistic else "LOW POLY"


func _switch_style(_way: int) -> void:
	settings.realistic = not settings.realistic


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


func show_pause(practice: bool, online := false) -> void:
	_open("pause", true, func() -> void: resume.emit())
	_put(Ui.label("MATCH MENU" if online else "PAUSED", 130, Ui.WHITE, Ui.TITLE), Vector2(110, 120))
	if online:
		_put(Ui.label("THE FIGHT GOES ON WHILE THIS IS OPEN", 32, Ui.ORANGE, Ui.STRONG), Vector2(122, 280))
	var first := _button("RESUME", Vector2(110, 340), Vector2(480, 84), func() -> void: resume.emit())
	if not online:
		_button("RESTART" if practice else "RESTART MATCH", Vector2(94, 440), Vector2(480, 72), func() -> void: restart.emit())
	_button("SETTINGS", Vector2(78, 528 if not online else 440), Vector2(480, 72), func() -> void: show_settings(show_pause.bind(practice, online)))
	_button("LEAVE MATCH" if online else "MAIN MENU", Vector2(62, 616 if not online else 528), Vector2(480, 72), func() -> void: leave.emit())
	_footer([["accept", "SELECT"], ["back", "RESUME"]])
	_focus(first)


func show_results(won: bool, duel: Duel, me: int, online := false) -> void:
	_open("results", true)
	var ours := duel.fighters[me].team
	_put(Ui.label("VICTORY" if won else "DEFEATED", 150, Ui.ORANGE if won else Ui.RED, Ui.TITLE), Vector2(110, 40))
	_put(Ui.label("%d - %d     FIGHT TIME %s" % [duel.score[ours], duel.score[1 - ours], Hud.clock_text(duel.clock)], 48, Ui.WHITE, Ui.TITLE), Vector2(122, 212))
	var columns := {"KILLS": 620.0, "DEATHS": 770.0, "DAMAGE": 930.0, "ACCURACY": 1110.0}
	for title: String in columns:
		_put(Ui.label(title, 27, Ui.DIM, Ui.STRONG), Vector2(columns[title], 300))
	var y := 340.0
	for side: int in [ours, 1 - ours]:
		for i in duel.fighters.size():
			var f := duel.fighters[i]
			if f.team != side:
				continue
			var color := Ui.ORANGE if i == me else Hud.FRIEND if side == ours else Ui.RED
			_put(Ui.label(f.title.to_upper(), 36, color, Ui.STRONG), Vector2(122, y))
			_put(Ui.label(f.stats.display_name, 30, Ui.DIM, Ui.STRONG), Vector2(430, y + 4))
			var numbers := ["%d" % f.kills, "%d" % f.deaths, "%d" % roundi(f.damage_dealt), "%d%%" % roundi(_accuracy(f))]
			for n in 4:
				_put(Ui.label(numbers[n], 36, Ui.WHITE, Ui.STRONG), Vector2(columns.values()[n], y))
			y += 46
		y += 14
	var first: Button
	if online:
		first = _button("BACK TO LOBBY", Vector2(110, 800), Vector2(480, 84), func() -> void: back_to_lobby.emit())
		_button("LEAVE LOBBY", Vector2(94, 900), Vector2(480, 72), func() -> void: leave.emit())
	else:
		first = _button("REMATCH", Vector2(110, 740), Vector2(480, 84), func() -> void: restart.emit())
		_button("CHANGE SHIP", Vector2(94, 836), Vector2(480, 72), func() -> void: leave.emit(); choose_ship("ai"))
		_button("MAIN MENU", Vector2(78, 920), Vector2(480, 72), func() -> void: leave.emit())
	_focus(first)


# Pieces --------------------------------------------------------------------

static func _accuracy(f: Fighter) -> float:
	var fired := 0.0
	var pellets := 0.0
	for gun in f.guns:
		pellets += Blaster.ALL[gun].pellets
	fired = f.shots * pellets / f.guns.size()
	return minf(100.0 * f.hits / maxf(fired, 1.0), 100.0)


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
