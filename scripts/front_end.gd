class_name FrontEnd
extends SettingsMenu
## The offline menu pages: title, ship, blasters, opponent, map, pause and results.

signal start_duel(foe_ship: String, map: String, scene: bool) ## `scene`: the pilot climbs aboard first
signal start_practice(map: String, scene: bool)
signal start_mission(scene: bool)
signal next_round ## alone against the AI: the ship for it is chosen
signal resume
signal restart
signal leave ## the match, and the lobby if there is one
signal back_to_lobby
signal quit
signal wants_stage ## the last match is still behind the menu
signal preview(ship: String, guns: Array[String], skin: Dictionary) ## what the stage should show

const SHIP_BARS := ["Speed", "Handling", "Toughness", "Firepower", "Size"]
const GUN_BARS := ["Damage", "Fire rate", "Range", "Bolt speed"]
const HANGAR := ["Ship", "Guns", "Paint"]
const AREAS := ["Decal", "Main", "Second", "Third", "Number"] ## what there is to paint
const CARDS := [ ## mode, name, what it is
	["duel", "Duel", "One on one with an AI pilot"],
	["mission", "Missions", "Big fights, alone or with wingmen"],
	["low", "Low Flying", "Race the ground for points"],
	["free", "Free Flight", "Fly the ring course, no enemies"],
	["online", "Multiplayer", "Up to 8 pilots, online or at home"],
]
const PANEL := 640.0 ## width of the hangar's panel

var scores: Scores
var online: Online
var stage: Stage
var _kind := "score" ## the leaderboard last looked at, and its map
var _place := ""
var _hangar_back := "title" ## where the hangar was opened: title, setup, lobby
var _setup := "duel" ## the mode being set up
var _area := 0 ## which of AREAS is being painted
var _roster: Control ## on the page before a match: who is ready
var _clock: Label
var _run_back: Button
var _standing := "" ## how the match stands, between two rounds
var _round_title := ""
var _all_set := false ## this player is ready
var _scene := true ## the flight that waits for the pilot opens with climbing aboard
var _resting := false ## alone, between two rounds
var _rival := "" ## the ship the AI flew in the last round
var _pick_back: Callable ## where the way back leads before a flight alone
var _told := 0.0 ## seconds until the others hear of a new choice, or 0
var _second := 0
var _bars: Array[StatBar] = []
var _info: Array[Label] = []
var _prize: Label ## on the paint page: what is chosen, and how a decal is won
var _pictures := {} ## name -> a small world with the picture of a ship, decal or gun
var _wanted: Array[Array] = [] ## pictures still to be taken: [name, distance, from, subject maker]


func _init(game_settings: GameSettings, sound: Sounds, game_controls: Controls, network: Net, leaderboards: Scores, pilots: Online) -> void:
	super(game_settings, sound, game_controls, network)
	scores = leaderboards
	online = pilots


func _ready() -> void:
	_reshape()


## Pictures of ships and guns are taken anew after the style has changed.
func take_pictures() -> void:
	for view: SubViewport in _pictures.values():
		view.queue_free()
	_pictures.clear()
	_wanted.clear()
	if page in ["ships", "guns", "paint"]:
		_again.call_deferred()


func _ship_picture(id: String, decal := "") -> Texture2D:
	var stats := ShipStats.by_id(id)
	var name := "%s %s" % [id, decal]
	if _pictures.has(name):
		return _pictures[name].get_texture()
	return _photograph(name, stats.collision_radius * (2.75 if decal == "" else 2.7), Vector3(-0.8, 0.42, -1.0) if decal == "" else Vector3(-0.62, 0.95, -0.75), func() -> Node3D:
		var ship := ShipModel.new(stats, ["pulse"] as Array[String], Skins.find(id, decal) if decal else settings.skin(id))
		ship.position.z = 0.8
		return ship)


func _gun_picture(id: String) -> Texture2D:
	if _pictures.has(id):
		return _pictures[id].get_texture()
	return _photograph(id, 5.6, Vector3(-0.9, 0.45, -0.8), func() -> Node3D:
		var gun := MeshInstance3D.new()
		gun.mesh = ShipModel.build_gun(id)
		gun.material_override = Style.hull(0.35, Color.WHITE, 2.5)
		gun.position.z = -2.2
		return gun)


func _unhandled_input(event: InputEvent) -> void:
	if visible and controls.capturing == "" and _shoulders.is_valid() and event.is_pressed() and not event.is_echo():
		for way: int in [-1, 1]:
			var pad_button := JOY_BUTTON_LEFT_SHOULDER if way < 0 else JOY_BUTTON_RIGHT_SHOULDER
			var wanted: bool = event is InputEventJoypadButton and event.button_index == pad_button \
				or event is InputEventKey and event.physical_keycode == (KEY_Q if way < 0 else KEY_E)
			if wanted:
				get_viewport().set_input_as_handled()
				_shoulders.call(way)
				return
	if visible and controls.capturing == "" and event.is_pressed() and not event.is_echo():
		for id: String in _shortcuts:
			if event is InputEventJoypadButton and event.button_index == SHORTCUTS[id][0] or event is InputEventKey and event.physical_keycode == SHORTCUTS[id][1]:
				get_viewport().set_input_as_handled()
				sounds.play("ui_accept")
				_shortcuts[id].call()
				return
	var wants_back := event.is_action_pressed("ui_cancel") and not event is InputEventJoypadMotion
	if page == "pause" and event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START and event.pressed:
		wants_back = true
	if visible and controls.capturing == "" and wants_back and _back.is_valid():
		sounds.play("ui_back")
		get_viewport().set_input_as_handled()
		_back.call()


func _open(id: String, again: Callable, back := Callable(), behind := "top") -> void:
	super(id, again, back, behind)
	_bars.clear()
	_info.clear()


# The title page and what can be flown --------------------------------------------------

func show_title() -> void:
	if settings.username == "":
		show_name(show_presets)
		return
	net.search(false)
	scores.share() # the name, or whether to share, may have changed
	_open("title", show_title, _ask_quit, "left")
	_say("SPACE", Vector2(M, 40), 150, Look.TEXT, Look.LOGO)
	_say("COMMANDER", Vector2(M, 166), 150, Look.TEXT, Look.LOGO)
	_put(OnlineList.new(online), Vector2(W - M - 380, 70))
	var y := roundf(H * 0.5 - 90)
	var rows: Array[Button] = []
	for item: Array in [["Play", 76, 112.0, show_play], ["Hangar", 54, 82.0, func() -> void: open_hangar("title")]] \
			+ ([["Leaderboards", 54, 82.0, func() -> void: show_scores()]] if Internet.available() else []) + [["Settings", 54, 82.0, func() -> void: show_settings(show_title)], ["Quit", 54, 82.0, _ask_quit]]:
		rows.append(_button(item[0], Vector2(M - 28, y), Vector2(470, item[2]), item[3], item[1], Color.TRANSPARENT, Look.HEAD))
		rows[-1].add_theme_stylebox_override("normal", Look.plate(Color.TRANSPARENT, 6, Color.TRANSPARENT, 0, 28))
		y += item[2] + 6
	_chain(rows)
	# The last flight again, with one press
	var extent := Vector2(620, 150)
	var again := _button("", Vector2(W - M, H - 84) + Vector2(-extent.x, 40 - extent.y), extent, quick_play)
	again.set_meta("title", "Quick play")
	again.add_theme_stylebox_override("normal", Look.plate(Color(0.035, 0.055, 0.095, 0.72), 8, Color(1, 1, 1, 0.08), 1))
	_picture(_mode_picture(settings.last_mode), Rect2(12, 12, 226, 126), again)
	var name := _say("Quick play", Vector2(262, 16), 36, Look.TEXT, Look.BOLD, 0, again)
	_tint_on_focus(again, name, Look.TEXT)
	for i in 2:
		var line := _say(_last_flight()[i], Vector2(262, 66 + i * 32), 24, Look.MUTE, Look.BODY, 0, again)
		_fit(line, 340)
		_tint_on_focus(again, line, Look.MUTE)
	again.focus_neighbor_left = rows[0].get_path()
	again.focus_neighbor_top = again.get_path()
	for b in rows:
		b.focus_neighbor_right = again.get_path()
	_shortcuts.y = quick_play
	preview.emit(settings.ship, settings.loadout(), settings.skin(settings.ship))
	_footer([["accept", "Select"], ["y", "Quick play"], ["back", "Quit"]])
	_focus(_last_used(rows))


## What quick play starts, in two lines.
func _last_flight() -> Array[String]:
	var ship := Look.nice(ShipStats.by_id(settings.ship).display_name)
	var place := Planets.title(settings.last_map) if settings.last_mode == "low" else Maps.title(settings.last_map)
	place = "random map" if place == "RANDOM" else Look.nice(place)
	match settings.last_mode:
		"mission": return ["%s, %s" % [Look.nice(Missions.title(settings.operation)), Missions.levels(settings.operation)[settings.level].name.to_lower()], "%s, %d wingmen" % [ship, settings.wingmen]]
		"low": return ["Low Flying, " + place, ship]
		"free": return ["Free Flight, " + place, ship]
	return ["Duel, " + place, "%s against %s" % [ship, fill_name(settings.skill)]]


func quick_play() -> void:
	launch(settings.last_mode, settings.last_map)


## Remembers a flight alone for quick play, and lets the pilot get ready for it.
func launch(mode: String, map := "random", scene := true) -> void:
	settings.last_mode = mode
	settings.last_map = map
	settings.save_file()
	_scene = scene
	_resting = false
	_pick_back = show_title if page == "title" else show_mission if mode == "mission" else show_setup.bind(mode)
	show_pick()


## The pilot is ready: off to the flight, or the next round of it.
func _take_off() -> void:
	_tell()
	if _resting:
		next_round.emit()
		return
	match settings.last_mode:
		"mission": start_mission.emit(_scene)
		"duel": start_duel.emit(settings.foe, settings.last_map, _scene)
		_: start_practice.emit(settings.last_map, _scene)


func _ask_quit() -> void:
	_confirm("quitting", "Quit the game?", "", "Stay", "Quit", show_title, func() -> void: quit.emit())


func _mode_picture(mode: String) -> Texture2D:
	return load("res://art/cards/%s%s.webp" % ["real_" if settings.realistic else "", mode])


## Everything there is to fly, as large pictures.
func show_play() -> void:
	net.search(false)
	_open("play", show_play, show_title)
	_heading("Play")
	const GAP := 22.0
	var wide := (W - 2 * M - GAP * (CARDS.size() - 1)) / CARDS.size()
	var top := 190.0
	var tall := H - top - 150.0
	var cards: Array[Button] = []
	for i in CARDS.size():
		var c: Array = CARDS[i]
		var b := _button("", Vector2(M + i * (wide + GAP), top), Vector2(wide, tall), _open_card.bind(c[0]))
		b.set_meta("title", c[1])
		b.set_meta("grow", 6.0)
		b.clip_contents = true
		var card := CardView.new(_mode_picture(c[0]), c[1], c[2])
		card.size = b.size
		_put(card, Vector2.ZERO, b)
		b.focus_entered.connect(func() -> void: card.lit = true)
		b.focus_exited.connect(func() -> void: card.lit = false)
		cards.append(b)
	_chain_across(cards)
	_shoulders = func(way: int) -> void:
		var at := cards.find(get_viewport().gui_get_focus_owner())
		cards[posmod(at + way, cards.size())].grab_focus()
	_footer([["accept", "Select"], ["back", "Back"]])
	_focus(_last_used(cards))


func _open_card(id: String) -> void:
	match id:
		"online": show_lobbies()
		"mission": show_mission()
		_: show_setup(id)


## The top of the pages for one kind of flight: all kinds as tabs, and what this one is.
func _play_page(mode: String, id: String, again: Callable, note: String) -> void:
	if page == id and _setup != mode:
		page = "play" # comes in like a new page
	_setup = mode
	_open(id, again, show_play)
	_say("Play", Vector2(M, 22), 88, Look.TEXT, Look.HEAD)
	_say(note, Vector2(W - M, 66), 28, Look.TEXT, Look.BODY, 2)
	var now := range(CARDS.size()).filter(func(i: int) -> bool: return CARDS[i][0] == mode)
	_tabs(CARDS.map(func(c: Array) -> String: return c[1]), now[0], Vector2(M, 134), func(to: int) -> void:
		settings.save_file()
		_open_card(CARDS[to][0]))


## The maps, and above them for a duel: who to fight.
func show_setup(mode := _setup) -> void:
	var planets := mode == "low"
	var had := _focused_key() if page == "maps" and _setup == mode else ""
	_play_page(mode, "maps", show_setup, {"duel": "First to win 3 rounds", "low": "The land never ends, and it is new every time", "free": "Every map has its own ring course. Beat your best lap"}[mode])
	var y := 212.0
	_pane(Rect2(M - 20, y - 8, W - 2 * M + 40, H - 116 - y))
	if mode == "duel":
		var skills := AiPilot.SKILLS.keys()
		var name := _say("Opponent", Vector2(M + 4, y + 11), 27, Look.MUTE)
		_tabs(skills.map(fill_name), skills.find(settings.skill), Vector2(M + 24 + name.get_minimum_size().x, y), func(to: int) -> void:
			settings.skill = skills[to]
			show_setup(), true)
		var ships: Array[String] = ["random"]
		ships.append_array(ShipStats.IDS)
		_shortcuts.x = func() -> void:
			settings.foe = ships[(ships.find(settings.foe) + 1) % ships.size()]
			show_setup()
		_put(_hints([["x", "Their ship:  %s" % settings.foe.capitalize()]]), Vector2(W - M - 350, y + 8))
		var prize: Dictionary = Skins.PRIZES[settings.ship].get(settings.skill, {})
		var win: bool = prize and not settings.owns_skin(settings.ship, prize.id)
		_say(AiPilot.SKILLS[settings.skill].blurb + ("  Win with the %s for the %s paint" % [Look.nice(ShipStats.by_id(settings.ship).display_name), Look.nice(prize.name)] if win else ""), Vector2(M + 4, y + 64), 26, Look.MUTE)
		y += 100
	_shortcuts.y = func() -> void: open_hangar("setup")
	y += 12

	var all := Planets.ALL if planets else Maps.ALL
	var ids: Array[String] = [Planets.RANDOM if planets else "random"]
	ids.append_array(Planets.IDS if planets else Maps.IDS)
	const GAP := 16.0
	var across := ceili(ids.size() / 2.0) # two rows
	var blurb := _say("", Vector2(M + 4, H - 174), 27, Look.TEXT)
	var room := Vector2((W - 2 * M - GAP * (across - 1)) / across, (H - 188 - y - GAP) * 0.5)
	var tiles: Array[Button] = []
	for i in ids.size():
		var id := ids[i]
		var b := _keyed(_button("", Vector2(M + (i % across) * (room.x + GAP), y + (i / across) * (room.y + GAP)), room, launch.bind(mode, id)), "map " + id)
		b.set_meta("grow", 5.0)
		_picture(Planets.picture(id, settings.realistic) if planets else Maps.picture(id, settings.realistic), Rect2(0, 0, room.x, room.y - 52), b)
		var name := _say("Surprise me" if not all.has(id) else Look.nice(all[id].name), Vector2(16, room.y - 45), 27, Look.TEXT, Look.BOLD, 0, b)
		_fit(name, room.x - 32)
		_tint_on_focus(b, name, Look.TEXT)
		b.focus_entered.connect(func() -> void:
			blurb.text = all[id].blurb if all.has(id) else "The game picks one."
			var best := _best(mode, id)
			if best:
				blurb.text += "  Your best: " + best)
		tiles.append(b)
	for i in tiles.size():
		tiles[i].focus_neighbor_left = tiles[posmod(i - 1, tiles.size())].get_path()
		tiles[i].focus_neighbor_right = tiles[(i + 1) % tiles.size()].get_path()
		var other := tiles[mini(i + across, tiles.size() - 1) if i < across else i - across].get_path()
		tiles[i].focus_neighbor_top = other
		tiles[i].focus_neighbor_bottom = other
	_footer([["accept", "Select"], ["y", "Hangar"], ["back", "Back"]])
	var first := _find_key(had if had else "map " + settings.last_map if settings.last_mode == mode else "")
	_focus(first if first else tiles[0])


## The player's record on a map, or "".
func _best(mode: String, map: String) -> String:
	if mode == "low" and settings.best_score_on(map):
		return Scores.text_of("score", settings.best_score_on(map))
	return Scores.text_of("lap", settings.best_lap(map)) if mode == "free" and settings.best_lap(map) > 0.0 else ""


## What waits out there, how hard it should be, and who comes along.
func show_mission() -> void:
	var had := _focused_key() if page == "mission" else ""
	_play_page("mission", "mission", show_mission, "Fly these with friends under Multiplayer")
	_tabs(Missions.IDS.map(func(id: String) -> String: return Look.nice(Missions.title(id))), Missions.IDS.find(settings.operation), Vector2(M, 212), func(to: int) -> void:
		settings.operation = Missions.IDS[to]
		show_mission(), true)
	const WIDE := 620.0
	const TOP := 312.0
	_pane(Rect2(M - 28, TOP - 28, WIDE + 56, 410))
	var x := M + WIDE + 60
	var tall := minf(H - TOP - 330, 620.0)
	_picture(Maps.picture(settings.operation, settings.realistic), Rect2(x, TOP - 28, W - M - x, tall))
	_pane(Rect2(x, TOP - 28 + tall, W - M - x, 208))
	_brief(settings.operation, Vector2(x + 28, TOP + tall - 10), 28)
	var note := _say("", Vector2(M + 20, TOP + 70), 24, Look.MUTE)
	var levels := Mission.LEVELS
	var level_row := OptionRow.new("Difficulty", func() -> String: return Look.nice(Missions.levels(settings.operation)[settings.level].name))
	level_row.stepped.connect(func(way: int) -> void:
		settings.level = levels[posmod(levels.find(settings.level) + way, levels.size())]
		note.text = Missions.levels(settings.operation)[settings.level].blurb)
	note.text = Missions.levels(settings.operation)[settings.level].blurb
	var wing_row := OptionRow.new("AI wingmen", func() -> String: return "None" if settings.wingmen == 0 else "%d" % settings.wingmen)
	wing_row.stepped.connect(func(way: int) -> void: settings.wingmen = posmod(settings.wingmen + way, Mission.SEATS))
	_add_row(_keyed(level_row, "level"), Vector2(M, TOP), WIDE, 62)
	_add_row(_keyed(wing_row, "wingmen"), Vector2(M, TOP + 126), WIDE, 62)
	var go := _keyed(_main_button("Continue", Vector2(M, TOP + 230), Vector2(WIDE, 124), launch.bind("mission"), 56), "go")
	_shortcuts.y = func() -> void: open_hangar("setup")
	_chain([level_row, wing_row, go] as Array[Button])
	_footer([["accept", "Select"], ["y", "Hangar"], ["back", "Back"]])
	var kept := _find_key(had)
	_focus(kept if kept else go)


## Asks a new player which controls they already know.
func show_presets() -> void:
	const NOTES := {"standard": "Made for this game", "elite dangerous": "Throttle stays set, sideways rolls", "star citizen": "Left stick turns, hold to thrust"}
	_open("presets", show_presets)
	_heading("Pick your controls", "Used to another space game? Fly with its controls. You can change them any time in settings")
	var table := PresetTable.new(controls)
	_pane(Rect2(M + 640, 202, table.size.x + 72, table.size.y + 56))
	_put(table, Vector2(M + 676, 230))
	_pane(Rect2(M - 14, 188, 628, Controls.KEY_LAYOUTS.size() * 142 + 12))
	var tiles: Array[Button] = []
	for id: String in Controls.KEY_LAYOUTS:
		var tile := _button("", Vector2(M, 202 + tiles.size() * 142), Vector2(600, 126), show_title)
		tile.set_meta("title", id)
		_tint_on_focus(tile, _say(id.capitalize(), Vector2(24, 14), 42, Look.TEXT, Look.HEAD, 0, tile), Look.TEXT)
		_tint_on_focus(tile, _say(NOTES[id], Vector2(24, 72), 25, Look.MUTE, Look.BODY, 0, tile), Look.MUTE)
		tile.focus_entered.connect(func() -> void: # so that the table shows it
			for pad: bool in [true, false]:
				controls.use_preset(id, pad)
			table.queue_redraw())
		tile.pressed.connect(settings.save_file)
		tiles.append(tile)
	_chain(tiles)
	_footer([["accept", "Select"]])
	_focus(tiles[0])


# The hangar ----------------------------------------------------------------------------

## Ship, guns and paint, chosen once for everything. `from` is where to go back to.
func open_hangar(from: String) -> void:
	_hangar_back = from
	show_ships()


func choose_ship(from: String) -> void:
	open_hangar(from)


func _leave_hangar() -> void:
	settings.trying = ""
	settings.save_file()
	match _hangar_back:
		"lobby": return_to_lobby()
		"setup": show_mission() if _setup == "mission" else show_setup()
		_: show_title()


## The frame of the three pages: the tabs along the top, and the panel.
func _hangar_page(tab: int, id: String, again: Callable) -> void:
	if id != "paint":
		settings.trying = ""
	_open(id, again, _leave_hangar)
	_say("Hangar", Vector2(M, 22), 88, Look.TEXT, Look.HEAD)
	_tabs(HANGAR, tab, Vector2(M, 134), func(to: int) -> void:
		settings.save_file()
		[show_ships, show_guns, show_paint][to].call())
	preview.emit(settings.ship, settings.loadout(), settings.skin(settings.ship))


func show_ships() -> void:
	_hangar_page(0, "ships", show_ships)
	const TOP := 226.0
	var tile_tall := 116.0 if H < 1180 else 150.0
	_pane(Rect2(M - 28, TOP - 20, PANEL, 3 * (tile_tall + 12) + 330))
	var chosen: Button
	var stops: Array[Button] = []
	for i in 3:
		var stats := ShipStats.by_id(ShipStats.IDS[i])
		var tile := _button("", Vector2(M - 8, TOP + i * (tile_tall + 12)), Vector2(PANEL - 40, tile_tall), show_guns)
		tile.set_meta("title", stats.display_name)
		var image := _picture(_ship_picture(stats.id), Rect2(8, 4, (tile_tall - 8) * 1.6, tile_tall - 8), tile)
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var x := tile_tall * 1.6 + 16
		_tint_on_focus(tile, _say(Look.nice(stats.display_name), Vector2(x, tile_tall * 0.5 - 48), 46, Look.TEXT, Look.HEAD, 0, tile), Look.TEXT)
		_tint_on_focus(tile, _say("%s, %d guns" % [Look.sentence(stats.role), stats.gun_slots.size()], Vector2(x, tile_tall * 0.5 + 8), 24, Look.MUTE, Look.BODY, 0, tile), Look.MUTE)
		tile.focus_entered.connect(func() -> void:
			settings.ship = stats.id
			_describe_ship(stats))
		stops.append(tile)
		if stats.id == settings.ship:
			chosen = tile
	_add_bars(SHIP_BARS, Vector2(M, TOP + 3 * (tile_tall + 12) + 14), PANEL - 56)
	_chain(stops)
	_describe_ship(ShipStats.by_id(settings.ship))
	_footer([["accept", "Choose guns"], ["back", "Back"]])
	_focus(chosen)


## Bars with a sentence below them.
func _add_bars(names: Array, at: Vector2, wide: float) -> void:
	for i in names.size():
		var bar := StatBar.new(names[i])
		bar.size.x = wide
		_put(bar, at + Vector2(0, i * 40))
		_bars.append(bar)
	_info.append(_lines("", at + Vector2(0, names.size() * 40 + 10), wide, 25, Look.TEXT))


func _describe_ship(stats: ShipStats) -> void:
	_info[0].text = stats.blurb
	var values := [stats.cruise_speed / 165.0, stats.turn_rate.x / 75.0, (stats.hull + stats.shield) / 305.0, stats.gun_slots.size() / 4.0, stats.collision_radius / 9.2]
	for i in values.size():
		_bars[i].value = clampf(values[i], 0.05, 1.0)
	preview.emit(stats.id, settings.loadout(stats.id), settings.skin(stats.id))


## A row for each gun, with a mark on the ship that shows which one it is.
func show_guns() -> void:
	_hangar_page(1, "guns", show_guns)
	_tabs(ShipStats.IDS.map(func(id: String) -> String: return Look.nice(ShipStats.by_id(id).display_name)), ShipStats.IDS.find(settings.ship), Vector2(M, 214), func(to: int) -> void:
		settings.ship = ShipStats.IDS[to]
		show_guns(), true)
	const TOP := 290.0
	const STEP := 64.0
	var stats := ShipStats.by_id(settings.ship)
	var slots := stats.gun_slots.size()
	var guns: Array = settings.guns[stats.id] # each ship has its own
	var marks := GunMarks.new(stage, slots, M - 28 + PANEL)
	marks.size = Vector2(W, H)
	_put(marks, Vector2.ZERO)
	_pane(Rect2(M - 28, 206, PANEL, TOP - 206 + (slots + 1) * STEP + 366))
	var below := TOP + (slots + 1) * STEP + 10
	var image := _picture(_gun_picture("pulse"), Rect2(M, below, 220, 130))
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var name := _say("", Vector2(M + 250, below + 10), 44, Look.TEXT, Look.HEAD)
	var power := _say("", Vector2(M + 250, below + 70), 25, Look.MUTE)
	_add_bars(GUN_BARS, Vector2(M, below + 140), PANEL - 56)
	var describe := func(id: String) -> void:
		var gun: Dictionary = Blaster.ALL[id]
		image.texture = _gun_picture(id)
		name.text = Look.nice(gun.name)
		power.text = "%d damage per second" % roundi(Blaster.damage_per_second(id))
		_info[0].text = gun.blurb
		var values := [sqrt(gun.damage * gun.pellets / 46.2), sqrt(gun.rate / 12.0), gun.range / 1800.0, gun.speed / 1150.0]
		for i in values.size():
			_bars[i].value = clampf(values[i], 0.05, 1.0)
	var rows: Array[Button] = []
	for i in slots + 1:
		var every := i == slots
		var row := OptionRow.new("All guns" if every else "Gun %d" % (i + 1), func() -> String:
			if every and settings.loadout().any(func(g: String) -> bool: return g != guns[0]):
				return "Mixed"
			return Look.nice(Blaster.ALL[guns[0 if every else i]].name))
		row.stepped.connect(func(way: int) -> void:
			var next: String = Blaster.IDS[posmod(Blaster.IDS.find(guns[0 if every else i]) + way, Blaster.IDS.size())]
			if every:
				guns.fill(next)
			else:
				guns[i] = next
			describe.call(next)
			for other in rows:
				other.queue_redraw()
			preview.emit(settings.ship, settings.loadout(), settings.skin(settings.ship)))
		row.focus_entered.connect(func() -> void:
			marks.chosen = i
			describe.call(guns[0 if every else i]))
		_add_row(row, Vector2(M - 8, TOP + i * STEP), PANEL - 40, 56)
		rows.append(_keyed(row, "all" if every else "gun %d" % i))
	describe.call(guns[0])
	_chain(rows)
	_footer([["accept", "Change"], ["back", "Back"]])
	_focus(rows[0])


## Decal, three colours and a number, on the ship as soon as they are touched. One of them
## fills the panel at a time, and the triggers switch between them.
func show_paint() -> void:
	_hangar_page(2, "paint", show_paint)
	var stats := ShipStats.by_id(settings.ship)
	const WIDE := PANEL - 56
	const TOP := 334.0
	_tabs(AREAS, _area, Vector2(M, 214), func(to: int) -> void:
		_area = to
		settings.trying = ""
		show_paint(), true).squeeze(WIDE)
	_prize = _say("", Vector2(M, 284), 25, Look.MUTE)
	var repaint := func() -> void:
		for b: Node in _frame.get_children():
			if b is Button:
				b.queue_redraw()
		_tell_paint(stats)
		_repaint()
	var tall := 0.0
	match _area:
		0:
			tall = _show_decals(stats, Rect2(M, TOP, WIDE, H - TOP - 150), repaint)
		4:
			var number := _keyed(NumberRow.new(settings), "number")
			number.stepped.connect(func(_way: int) -> void: repaint.call())
			tall = 200.0
			_add_row(number, Vector2(M, TOP), WIDE, tall)
			_focus(number)
		_:
			var palette := _keyed(Palette.new(settings), "palette") as Palette
			palette.part = _area - 1
			tall = minf(H - TOP - 160, 440.0)
			palette.size = Vector2(WIDE, tall)
			palette.picked.connect(func() -> void:
				sounds.play("ui_move", 0.0, 1.12)
				repaint.call())
			_wire(palette)
			_put(palette, Vector2(M, TOP))
			_focus(palette)
	_pane(Rect2(M - 28, 206, PANEL, TOP - 206 + tall + 24))
	_shortcuts.x = func() -> void:
		for part in 3:
			settings.colors[stats.id][part] = Paint.PALETTE.pick_random()[0]
		repaint.call()
	_shortcuts.y = func() -> void:
		settings.colors[stats.id] = Paint.NONE.duplicate()
		repaint.call()
	_footer(([["accept", "Wear"]] if _area == 0 else []) + [["x", "Random colors"], ["y", "Original colors"], ["back", "Back"]])
	_tell_paint(stats)


## All decals of a ship, to look at on it by going over them. Returns how tall they are.
func _show_decals(stats: ShipStats, spot: Rect2, repaint: Callable) -> float:
	var all := Skins.all(stats.id)
	const ACROSS := 3
	const GAP := 12.0
	var cell := Vector2((spot.size.x + GAP) / ACROSS, minf((spot.size.y + GAP) / ceilf(all.size() / float(ACROSS)), 150.0))
	var decals: Array[Button] = []
	for skin: Dictionary in all:
		var i := decals.size()
		var owned := settings.owns_skin(stats.id, skin.id)
		var b := _keyed(_button("", spot.position + Vector2(i % ACROSS, i / ACROSS) * cell, cell - Vector2(GAP, GAP), func() -> void:
			if owned:
				settings.skins[stats.id] = skin.id
				settings.trying = ""
				repaint.call()), "decal " + skin.id)
		b.set_meta("grow", 4.0)
		var image := _picture(_ship_picture(stats.id, skin.id), Rect2(Vector2(3, 2), b.size - Vector2(6, 4)), b)
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		if not owned:
			image.modulate = Color(0.35, 0.4, 0.5, 0.8)
			var bolt := Control.new()
			bolt.mouse_filter = MOUSE_FILTER_IGNORE
			bolt.draw.connect(func() -> void: Look.lock(bolt, b.size * 0.5))
			_put(bolt, Vector2.ZERO, b)
		b.draw.connect(func() -> void:
			if settings.skins[stats.id] == skin.id:
				b.draw_style_box(Look.plate(Color.TRANSPARENT, 6, Look.INK if b.has_focus() else Look.TEXT, 3), Rect2(Vector2.ZERO, b.size)))
		b.focus_entered.connect(func() -> void: # shows it on the ship; pressing it keeps it
			if _quiet:
				return
			settings.trying = "" if settings.skins[stats.id] == skin.id else skin.id
			repaint.call())
		b.focus_exited.connect(func() -> void:
			settings.trying = ""
			repaint.call())
		decals.append(b)
	for i in decals.size():
		var column := range(i % ACROSS, decals.size(), ACROSS)
		decals[i].focus_neighbor_left = decals[posmod(i - 1, decals.size())].get_path()
		decals[i].focus_neighbor_right = decals[(i + 1) % decals.size()].get_path()
		decals[i].focus_neighbor_top = decals[column[column.find(i) - 1]].get_path()
		decals[i].focus_neighbor_bottom = decals[column[(column.find(i) + 1) % column.size()]].get_path()
	_focus(_find_key("decal " + settings.skins[stats.id]))
	return ceilf(decals.size() / float(ACROSS)) * cell.y - GAP


## The name of the decal and how it is won, or that of the colour.
func _tell_paint(stats: ShipStats) -> void:
	if not is_instance_valid(_prize):
		return
	if _area == 4:
		_prize.text = "Left and right by one, up and down by ten" if controls.using_pad else "Use the arrows, or type it"
		return
	if _area > 0:
		var at := Paint.place(settings.colors[stats.id][_area - 1])
		_prize.text = Look.nice(Paint.PALETTE[at][1]) if at >= 0 else "The decal's own color"
		return
	var skin := settings.shown_skin(stats.id)
	var skill := Skins.prize_for(stats.id, skin.get("paint", skin.id))
	var name := Look.nice(skin.name)
	_prize.text = name if skill == "" else "%s.  Beat the %s with the %s to win it" % [name, fill_name(skill), Look.nice(stats.display_name)] if not settings.owns_skin(stats.id, skin.get("paint", skin.id)) else "%s.  Won from the %s" % [name, fill_name(skill)]


## Shows the new paint once the choice stands still for a moment.
func _repaint() -> void:
	var wanted: String = settings.shown_skin(settings.ship).id
	await get_tree().create_timer(0.08).timeout
	if page == "paint" and settings.shown_skin(settings.ship).id == wanted:
		preview.emit(settings.ship, settings.loadout(), settings.shown_skin(settings.ship))
		_drop_picture("%s " % settings.ship)


# Around a match -------------------------------------------------------------------------

## Time to choose again before the next round.
func show_break(duel: Duel, me: int) -> void:
	var race := duel as Race
	_round_title = "Round %d" % (duel.round_index + 2)
	_resting = true
	_rival = duel.fighters[1].stats.id
	page = ""
	if me < 0:
		_standing = "%s.  First to win %d" % [_score_line(duel), duel.wins]
		show_pick()
		return
	var ours: int = duel.score[duel.fighters[me].team]
	var theirs := 0
	var best_other := 0
	for side in duel.score.size():
		if side != duel.fighters[me].team and duel.score[side] >= theirs:
			theirs = duel.score[side]
			best_other = side
	_standing = "%s %d : %d.  First to win %d.  Change your ship, or just get ready" % ["You lead" if ours > theirs else "You are behind" if ours < theirs else "It is even at", ours, theirs, duel.wins]
	if race and duel.solo:
		var most := "You lead" if ours > theirs else "Nobody has won yet" if theirs == 0 else "%s leads with %d" % [race.fighters[best_other].title, theirs] if theirs > ours else "Nobody has more"
		_standing = "Rounds won:  %d.  %s.  First to win %d" % [ours, most, duel.wins]
	show_pick()


## How a match stands, for someone who only watched.
static func _score_line(duel: Duel) -> String:
	var best := duel.score.find(duel.score.max())
	if duel.score.size() > 2:
		return "%s leads with %d" % [Look.nice(Session.side_of(duel, best)), duel.score[best]] if duel.score[best] > 0 else "Nobody has won yet"
	return "%s  %d : %d  %s" % [Look.nice(Session.side_of(duel, 0)), duel.score[0], duel.score[1], Look.nice(Session.side_of(duel, 1))]


## The last choice before a flight or a round, all on one page. With others the time for
## it is short; alone there is no hurry.
func show_pick() -> void:
	var again := page == "pick"
	var alone := not net.in_lobby()
	var between := _between()
	if not again:
		_told = 0.0
		_second = 0
		_all_set = false
		if page in ["results", "pause"] and not between:
			wants_stage.emit()
		net.search(false)
		if not alone:
			net.update_me(settings.player(), true)
	var had := _focused_key() if again else ""
	_open("pick", show_pick, _unpick)
	var racing := settings.last_mode in ["low", "free"] if alone else Net.racing(net.lobby.mode)
	var chase: bool = not alone and net.lobby.mode == "chase"
	var stats := ShipStats.by_id(settings.ship)
	var ready := _all_set
	if between:
		_heading(_round_title, _standing)
	elif alone:
		_heading("Get ready", _last_flight()[0])
	else:
		var place := _place_title(net.lobby)
		_heading("Get ready" if not net.watching() else "Spectating", "%s, %s" % [mode_name(net.lobby), "random map" if place == "RANDOM" else Look.nice(place)])
	_roster = Control.new()
	_roster.mouse_filter = MOUSE_FILTER_IGNORE
	_put(_roster, Vector2(W - M - 420, 212))
	show_roster()
	if not alone:
		_clock = Look.label("", 130, Look.TEXT, Look.HEAD)
		_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_clock.size.x = 300
		_put(_clock, Vector2(W - M - 300, 14))
		_show_clock()
	var back := "Not ready" if ready else "Match menu" if between else "Back" if alone else "Cancel the start" if net.is_host() else ""
	if not alone and net.watching():
		_say("The players are choosing their ships", Vector2(M, 230), 34)
		_footer([["back", back]] if back else [])
		return
	var rows: Array[Button] = []
	var ship := OptionRow.new("Ship", func() -> String: return Look.nice(stats.display_name))
	ship.keys = TabStrip.sides.bind(controls)
	ship.stepped.connect(func(way: int) -> void:
		settings.ship = ShipStats.IDS[posmod(ShipStats.IDS.find(settings.ship) + way, ShipStats.IDS.size())]
		show_pick.call_deferred())
	rows.append(_keyed(ship, "ship"))
	var decal := SkinRow.new(settings)
	decal.keys = TabStrip.sides.bind(controls, true)
	decal.show_ship(stats.id)
	rows.append(_keyed(decal, "decal"))
	if not racing or chase: # nothing to shoot at in a race
		for i in stats.gun_slots.size():
			var gun := OptionRow.new("Gun %d" % (i + 1), func() -> String: return Look.nice(Blaster.ALL[settings.guns[stats.id][i]].name))
			gun.stepped.connect(func(way: int) -> void:
				settings.guns[stats.id][i] = Blaster.IDS[posmod(Blaster.IDS.find(settings.guns[stats.id][i]) + way, Blaster.IDS.size())])
			rows.append(_keyed(gun, "gun %d" % i))
	for part in 3:
		rows.append(_keyed(ColorRow.new(settings, stats.id, part), "color %d" % part))
	const TOP := 212.0
	const WIDE := 700.0
	var y := TOP
	for row: OptionRow in rows:
		row.stepped.connect(func(_way: int) -> void:
			_told = 0.25
			for other: Button in rows:
				other.queue_redraw())
		_add_row(row, Vector2(M, y), WIDE, 78.0 if row is ColorRow else 52.0)
		row.disabled = ready
		row.focus_mode = FOCUS_NONE if ready else FOCUS_ALL
		y += row.size.y + 6
	var go := _keyed(_main_button("Wait, not ready" if ready else "Ready", Vector2(M, y + 8), Vector2(WIDE, 88), set_ready.bind(not ready), 48), "ready")
	_pane(Rect2(M - 28, TOP - 24, WIDE + 56, y + 96 - TOP + 48))
	if ready:
		rows.clear()
	rows.append(go)
	_chain(rows)
	if not ready:
		_shoulders = ship.step
		_triggers = decal.step
	_shortcuts.menu = set_ready.bind(not ready)
	_footer([["accept", "Select"], ["menu", "Not ready" if ready else "Ready"]] + ([["back", back]] if back and not ready else []))
	preview.emit(settings.ship, settings.loadout(), settings.skin(settings.ship))
	var kept := _find_key(had)
	_focus(kept if kept and not ready else go)


## Is a match on, and this the time between two of its rounds?
func _between() -> bool:
	return net.lobby.playing if net.in_lobby() else _resting


## Who flies, and with others, who is ready.
func show_roster() -> void:
	for child in _roster.get_children():
		child.queue_free()
	if not net.in_lobby():
		_show_company()
		return
	var y := 0.0
	var solo := Net.alone(net.lobby.mode)
	var mine: int = maxi(net.me().get("team", 0), 0)
	var together := Net.squad(net.lobby.mode)
	for side: int in [0] if solo or together else [mine, 1 - mine]:
		var ours: bool = side == mine
		_say("Everyone for themselves" if solo else "The squad" if together else "Team %d" % (side + 1) if net.watching() else "Your team" if ours else "Enemy team", Vector2(0, y), 28, Look.TEXT if solo else Look.GOOD if ours else Look.BAD, Look.BOLD, 0, _roster)
		y += 46
		var seats: Array = net.players() if solo else net.team(side)
		for n: int in net.lobby.size * (2 if solo else 1):
			var human := n < seats.size()
			if not human and net.lobby.fill == "empty":
				break
			var m: Dictionary = seats[n] if human else {}
			var ready: bool = not human or not m.choosing
			var card := _seat(y, m.name if human else fill_name(net.lobby.fill), Look.nice(ShipStats.by_id(m.ship).display_name) if human else "Fills an empty seat", human and m.id == net.my_id)
			_say("Ready" if ready else "Choosing", Vector2(402, 17), 25, Look.GOOD if ready else Look.MUTE, Look.BOLD, 2, card)
			y += 70
		y += 10
	var watchers: Array = net.team(Net.WATCHER)
	if watchers:
		_say("Watching: " + ", ".join(watchers.map(func(m: Dictionary) -> String: return m.name)), Vector2(0, y), 23, Look.MUTE, Look.BODY, 0, _roster)
		y += 36
	_back_roster(y)


## Something dark behind the names, whatever the hangar shows there.
func _back_roster(tall: float) -> void:
	var back := Panel.new()
	back.mouse_filter = MOUSE_FILTER_IGNORE
	back.size = Vector2(468, tall + 24)
	back.add_theme_stylebox_override("panel", Look.plate(Color(0.035, 0.055, 0.095, 0.7), 8))
	_put(back, Vector2(-24, -14), _roster)
	_roster.move_child(back, 0)


func _seat(y: float, name: String, note: String, mine: bool) -> Panel:
	var card := Panel.new()
	card.mouse_filter = MOUSE_FILTER_IGNORE
	card.size = Vector2(420, 64)
	card.add_theme_stylebox_override("panel", Look.plate(Color(0.035, 0.055, 0.095, 0.86), 6, Look.TEXT, 2 if mine else 0))
	_put(card, Vector2(0, y), _roster)
	_fit(_say(name, Vector2(18, 5), 27, Look.TEXT, Look.BOLD, 0, card), 250)
	_say(note, Vector2(18, 36), 20, Look.MUTE, Look.BODY, 0, card)
	return card


## The same before a flight alone: the AIs that come along or wait out there, or the record.
func _show_company() -> void:
	var title := func(text: String, y: float, color: Color) -> void: _say(text, Vector2(0, y), 28, color, Look.BOLD, 0, _roster)
	var ship := Look.nice(ShipStats.by_id(settings.ship).display_name)
	match settings.last_mode:
		"duel":
			title.call("You", 0.0, Look.GOOD)
			_seat(46, settings.username, ship, true)
			title.call("Your opponent", 126.0, Look.BAD)
			var hull := _rival if _resting else settings.foe
			_seat(172, fill_name(settings.skill), "Any ship" if hull == "random" else Look.nice(ShipStats.by_id(hull).display_name), false)
			_back_roster(242)
		"mission":
			title.call("The squad", 0.0, Look.GOOD)
			_seat(46, settings.username, ship, true)
			for n in settings.wingmen:
				_seat(116 + n * 70, Look.nice(Mission.WINGMEN[n]), "AI wingman", false)
			_back_roster(116 + settings.wingmen * 70)
		_:
			var best := _best(settings.last_mode, settings.last_map)
			if best:
				title.call("Your best here", 0.0, Look.MUTE)
				_say(best, Vector2(0, 34), 64, Look.TEXT, Look.HEAD, 0, _roster)
				_back_roster(116)


func set_ready(on: bool) -> void:
	if page != "pick":
		return
	if not net.in_lobby():
		_take_off()
		return
	if not net.picking() or net.watching():
		return
	settings.save_file()
	_told = 0.0
	net.update_me(settings.player(), not on)
	_all_set = on
	if page == "pick" and net.picking():
		show_pick.call_deferred()


func _unpick() -> void:
	if _all_set:
		set_ready(false)
	elif _between():
		if _told > 0.0: # a change nobody has heard of yet
			_tell()
		show_pause(false, net.in_lobby())
	elif not net.in_lobby():
		_tell()
		_pick_back.call()
	elif net.is_host():
		net.stop_picking()


func _show_clock() -> void:
	var left := maxi(ceili(net.pick_left), 0)
	_clock.text = "%d" % left
	_clock.add_theme_color_override("font_color", Look.BAD if left <= 5 else Look.TEXT)
	if left != _second:
		_second = left
		if left in range(1, 6):
			sounds.play("count")


func _process(dt: float) -> void:
	super(dt)
	if _wanted and visible:
		_take_picture()
	var alone := not net.in_lobby()
	if page != "pick" or not alone and not net.picking():
		return
	if not alone:
		_show_clock()
	if _told > 0.0:
		_told -= dt
		if _told <= 0.0 or not alone and net.pick_left <= 0.0:
			_tell()
			preview.emit(settings.ship, settings.loadout(), settings.skin(settings.ship))


func _tell() -> void:
	_told = 0.0
	settings.save_file()
	if net.in_lobby():
		net.update_me(settings.player(), true)


## The best of everyone on each map. Moving through the maps shows their boards.
func show_scores() -> void:
	_open("scores", show_scores, show_title)
	_say("Leaderboards", Vector2(M, 22), 88, Look.TEXT, Look.HEAD)
	var kinds := Scores.KINDS.keys()
	var places := Maps.IDS if _kind == "lap" else Planets.IDS
	if _place not in places:
		_place = places[0]
	_tabs(["Low Flying score", "Low Flying distance", "Free Flight lap"], kinds.find(_kind), Vector2(M, 134), func(to: int) -> void:
		_kind = kinds[to]
		show_scores())
	const TOP := 230.0
	var tall := H - TOP - 130
	const WIDE := 470.0
	_pane(Rect2(M - 28, TOP - 20, WIDE + 56, tall + 40))
	var right := Rect2(M + WIDE + 60, TOP - 20, W - M + 28 - (M + WIDE + 60), tall + 40)
	_pane(right)
	var table := ScoreTable.new(scores, settings)
	table.size = right.size - Vector2(80, 40)
	_put(table, right.position + Vector2(40, 16))
	var stops: Array[Button] = []
	var first: Button
	var apart := minf(72.0, tall / places.size())
	for id in places:
		var b := _button(Look.nice(Maps.title(id) if _kind == "lap" else Planets.title(id)), Vector2(M, TOP + stops.size() * apart), Vector2(WIDE, apart - 8), Callable(), 27)
		b.focus_entered.connect(func() -> void:
			_place = id
			table.show_board(_kind, id))
		stops.append(b)
		if id == _place:
			first = b
	_chain(stops)
	_footer([["back", "Back"]])
	_focus(first)


func show_pause(practice: bool, online := false) -> void:
	_open("pause", show_pause.bind(practice, online), func() -> void: resume.emit(), "dim")
	_heading("Match menu" if online else "Paused", "The match goes on without you" if online else "")
	var rows: Array[Button] = []
	var items := [["Resume", func() -> void: resume.emit()]]
	if not online:
		items.append(["Restart" if practice else "Restart match", func() -> void: restart.emit()])
	items.append_array([["Settings", show_settings.bind(show_pause.bind(practice, online))], ["Leave match" if online else "Main menu", func() -> void: leave.emit()]])
	for item: Array in items:
		rows.append(_button(item[0], Vector2(M - 28, 230 + rows.size() * 92), Vector2(470, 82), item[1], 50, Color.TRANSPARENT, Look.HEAD))
		rows[-1].add_theme_stylebox_override("normal", Look.plate(Color.TRANSPARENT, 6, Color.TRANSPARENT, 0, 28))
	_chain(rows)
	_footer([["accept", "Select"], ["back", "Resume"]])
	var last := _last_used(rows)
	_focus(last if _came_from == "settings" else rows[0])


## `prize` is the decal this match won, if any.
func show_results(won: bool, duel: Duel, me: int, online := false, prize := {}) -> void:
	_open("results", show_results.bind(won, duel, me, online, prize), Callable(), "dim")
	if duel is Mission:
		_show_debrief(won, duel, me)
	else:
		_show_scores(won, duel, me)
	var rows: Array[Button] = []
	var add := func(text: String, action: Callable) -> Button:
		var at := Vector2(M + rows.size() * 376, H - 236)
		var b: Button = _main_button(text, at, Vector2(360, 96), action, 40) if rows.is_empty() else _button(text, at, Vector2(360, 96), action, 30, Look.LIGHT)
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		rows.append(b)
		return b
	var mission := duel is Mission
	if online:
		if net.is_host():
			_run_back = add.call("Fly it again" if mission else "Run it back", net.start_match)
		add.call("Back to lobby", func() -> void: back_to_lobby.emit())
		add.call("Leave lobby", func() -> void: leave.emit())
	else:
		add.call("Fly it again" if mission else "Rematch", launch.bind(settings.last_mode, settings.last_map, false))
		if prize:
			add.call("Paint it on", func() -> void:
				settings.skins[settings.ship] = prize.id
				leave.emit()
				_hangar_back = "title"
				_area = 0
				show_paint())
			_say("New paint unlocked", Vector2(W - M, H - 262), 28, Look.MUTE, Look.BODY, 2)
			_say(Look.nice(prize.name), Vector2(W - M, H - 236), 80, Look.TEXT, Look.HEAD, 2)
		add.call("Main menu", func() -> void: leave.emit())
	_chain_across(rows)
	_footer([["accept", "Select"]])
	if online and net.is_host():
		show_run_back()
	_focus(rows[1] if rows[0].disabled else rows[0])


## The outcome in large letters, and what is to be said about it.
func _outcome(title: String, won: bool, notes: String) -> void:
	var line := ColorRect.new()
	line.color = Look.GOOD if won else Look.BAD
	line.size = Vector2(8, 156)
	line.mouse_filter = MOUSE_FILTER_IGNORE
	_put(line, Vector2(M, 74))
	_say(title, Vector2(M + 34, 30), 150, Look.TEXT, Look.LOGO)
	_say(notes, Vector2(M + 40, 194), 32, Look.MUTE)


## Everyone's numbers. A row is [name, below it, its numbers, colour, whether it is the player].
func _table(columns: Array, rows: Array) -> void:
	const TOP := 290.0
	var tall := clampf((H - TOP - 330) / maxf(rows.size(), 4), 40, 62)
	var wide := minf(W - 2 * M + 56, 1500)
	_pane(Rect2(M - 28, TOP - 20, wide, rows.size() * tall + 80))
	var step := (wide - 640.0) / columns.size()
	for c in columns.size():
		_say(columns[c], Vector2(M + 600 + (c + 1) * step - 30, TOP - 4), 23, Look.MUTE, Look.BODY, 2)
	for i in rows.size():
		var r: Array = rows[i]
		var y := TOP + 42 + i * tall
		var back := Panel.new()
		back.mouse_filter = MOUSE_FILTER_IGNORE
		back.size = Vector2(wide - 36, tall - 6)
		back.add_theme_stylebox_override("panel", Look.plate(Look.LIGHT if r[4] else Color(1, 1, 1, 0.03)))
		_put(back, Vector2(M - 10, y))
		var mid := (tall - 6) * 0.5
		var mark := ColorRect.new()
		mark.color = r[3]
		mark.size = Vector2(5, tall - 18)
		mark.mouse_filter = MOUSE_FILTER_IGNORE
		_put(mark, Vector2(10, 6), back)
		_fit(_say(r[0], Vector2(32, mid - 18), 28, Look.TEXT, Look.BOLD, 0, back), 340)
		_say(r[1], Vector2(390, mid - 15), 24, Look.MUTE, Look.BODY, 0, back)
		for c in columns.size():
			_say(r[2][c], Vector2(610 + (c + 1) * step - 30, mid - 18), 28, Look.TEXT, Look.BOLD, 2, back)


## How the mission went, and what everyone did for it.
func _show_debrief(won: bool, mission: Mission, me: int) -> void:
	_outcome("MISSION COMPLETE" if won else "MISSION FAILED", won, "%s.  Time %s.  %s" % [Look.sentence(mission.story(won)), Hud.clock_text(mission.clock), Look.nice(mission.level.name)])
	var rows := []
	for i: int in mission.standings():
		var f := mission.fighters[i]
		var ship := Look.nice(f.stats.display_name)
		rows.append([Look.nice(f.title) if i not in mission.humans else f.title, ship if i in mission.humans else ship + ", AI", ["%d" % f.kills, "%d" % f.deaths, "%d" % roundi(f.damage_dealt), "%d%%" % roundi(_accuracy(f))], Look.GOOD, i == me])
	_table(["Kills", "Ships lost", "Damage", "Accuracy"], rows)


func _show_scores(won: bool, duel: Duel, me: int) -> void:
	var race := duel as Race
	var watched := me < 0
	var ours := duel.fighters[me].team if not watched else 0
	var brawl := duel as Brawl
	var solo := duel.solo
	var chase := duel as Chase
	var order := range(duel.fighters.size())
	if brawl:
		order = brawl.standings()
	elif solo:
		var walkover: bool = duel.score.max() < duel.wins # everyone else has left
		order.sort_custom(func(a: int, b: int) -> bool:
			if walkover and duel.fighters[a].gone != duel.fighters[b].gone:
				return duel.fighters[b].gone
			return race.total[a] > race.total[b] if duel.score[a] == duel.score[b] else duel.score[a] > duel.score[b])
	var winner: String = "Won by %s" % duel.fighters[order[0]].title
	var story: String = (winner if solo else _score_line(duel)) if watched else (winner if not won else "%d rounds won" % duel.score[me] if duel.score[me] != 1 else "1 round won") if solo else "%d : %d" % [duel.score[ours], duel.score[1 - ours]]
	if chase and not watched: # one round, so there are none to count
		story = "%s on the run" % Hud.short_time(floori(race.total[me])) if won else winner
	if brawl and won:
		story = "%d kills" % duel.score[me] if duel.score[me] != 1 else "1 kill"
	_outcome("MATCH OVER" if watched else "VICTORY" if won else "%s PLACE" % Hud.nth(order.find(me) + 1) if solo else "DEFEATED", won or watched, "%s.  %s time %s" % [story, "Chase" if chase else "Race" if race else "Fight", Hud.clock_text(duel.clock)])
	var columns := ["Kills", "Deaths", "Damage", "Accuracy"]
	if race:
		columns = ["Points", "Rounds won" if solo else "Best round", "Crashes", "Left behind"]
	if chase:
		columns = ["On the run", "Longest run", "Takedowns", "Lost"]
	var rows := []
	for side: int in [ours] if solo else [ours, 1 - ours]:
		for i: int in order:
			var f := duel.fighters[i]
			if f.team != side and not solo:
				continue
			var numbers := ["%d" % f.kills, "%d" % f.deaths, "%d" % roundi(f.damage_dealt), "%d%%" % roundi(_accuracy(f))]
			if race:
				numbers = ["%d" % roundi(race.total[i]), "%d" % (duel.score[i] if solo else roundi(race.best[i])), "%d" % race.crashes[i], "%d" % race.dropped[i]]
			if chase:
				numbers = [Hud.short_time(floori(race.total[i])), Hud.short_time(floori(race.best[i])), "%d" % f.kills, "%d" % race.crashes[i]]
			rows.append([("%d.  " % (order.find(i) + 1) if solo else "") + (f.title if net.in_lobby() or i == me else Look.nice(f.title)), Look.nice(f.stats.display_name), numbers, Look.MUTE if solo else Look.GOOD if side == ours else Look.BAD, i == me])
	_table(columns, rows)


## The host can go again at once, as long as there is somebody to play with.
func show_run_back() -> void:
	if page != "results" or not net.is_host() or not is_instance_valid(_run_back):
		return
	var why := net.not_ready()
	if why and _run_back.has_focus():
		_run_back.find_valid_focus_neighbor(SIDE_RIGHT).grab_focus()
	if not _run_back.has_meta("text"):
		_run_back.set_meta("text", _run_back.text)
	_run_back.text = Look.sentence(why) if why else _run_back.get_meta("text")
	_run_back.add_theme_font_size_override("font_size", 24 if why else 40)
	_run_back.disabled = why != ""
	_run_back.focus_mode = FOCUS_NONE if why else FOCUS_ALL


# Pieces --------------------------------------------------------------------

static func _accuracy(f: Fighter) -> float:
	var fired := 0.0
	var pellets := 0.0
	for gun in f.guns:
		pellets += Blaster.ALL[gun].pellets
	fired = f.shots * pellets / f.guns.size()
	return minf(100.0 * f.hits / maxf(fired, 1.0), 100.0)


## Renders a model to a texture in a small world of its own, which is emptied afterwards.
## They are taken one at a time, so that a page with many of them opens at once.
func _photograph(name: String, distance: float, from: Vector3, make: Callable) -> Texture2D:
	var view := SubViewport.new()
	view.size = Vector2i(448, 280)
	view.transparent_bg = true
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(view)
	_pictures[name] = view
	_wanted.append([view, distance, from, make])
	return view.get_texture()


func _take_picture() -> void:
	var next: Array = _wanted.pop_front()
	var view: SubViewport = next[0]
	if not is_instance_valid(view) or view.is_queued_for_deletion():
		return
	for old in view.get_children():
		old.queue_free()
	var scene := Node3D.new()
	view.add_child(scene)
	scene.add_child(next[3].call())
	var eye := Camera3D.new()
	eye.fov = 34
	scene.add_child(eye)
	eye.look_at_from_position(next[2].normalized() * next[1], Vector3.ZERO)
	var light := DirectionalLight3D.new()
	scene.add_child(light)
	light.look_at_from_position(Vector3(-0.6, 1.2, -0.5), Vector3.ZERO)
	light.light_energy = 1.9
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color(0, 0, 0, 0)
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.7, 0.8, 1.0)
	world.environment.ambient_light_energy = 0.8
	scene.add_child(world)
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	await get_tree().process_frame
	if is_instance_valid(scene):
		scene.queue_free()


## A picture that is no longer right is taken again when it is next needed.
func _drop_picture(name: String) -> void:
	if _pictures.has(name):
		_pictures[name].queue_free()
		_pictures.erase(name)
