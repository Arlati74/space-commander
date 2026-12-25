class_name FrontEnd
extends SettingsMenu
## The offline menu pages: title, ship, blasters, opponent, map, pause and results.

signal start_duel(foe_ship: String, map: String)
signal start_practice(map: String)
signal start_mission
signal resume
signal restart
signal leave ## the match, and the lobby if there is one
signal back_to_lobby
signal quit
signal wants_stage ## the last match is still behind the menu
signal preview(ship: String, guns: Array[String], skin: Dictionary) ## what the stage should show
signal slot_marked(slot: int) ## -1 for none

const SHIP_BARS := ["SPEED", "HANDLING", "TOUGHNESS", "FIREPOWER", "SIZE"]
const GUN_BARS := ["DAMAGE", "FIRE RATE", "RANGE", "BOLT SPEED"]

var scores: Scores
var online: Online
var _kind := "score" ## the leaderboard last looked at, and its map
var _place := ""
var _purpose := "ai" ## what the ship is being chosen for: ai, mission, practice, low or lobby
var _slot := 0
var _foe_ship := "random"
var _roster: Control ## on the page before a match: who is ready
var _clock: Label
var _run_back: Button
var _run_back_note: Label ## on the results: why there is no going again
var _standing := "" ## how the match stands, between two rounds
var _round_title := ""
var _all_set := false ## this player is ready
var _told := 0.0 ## seconds until the others hear of a new choice, or 0
var _second := 0
var _bars: Array[StatBar] = []
var _info: Array[Label] = []
var _prize: Array[Label] = [] ## how the decal on the paint page is won
var _pictures := {} ## thumbnails, rendered once
var _gun_views := {}
var _views := {} ## ship -> the small world its thumbnail is taken in


func _init(game_settings: GameSettings, sound: Sounds, game_controls: Controls, network: Net, leaderboards: Scores, pilots: Online) -> void:
	super(game_settings, sound, game_controls, network)
	scores = leaderboards
	online = pilots


func _ready() -> void:
	take_pictures()
	_center()


## The thumbnails of ships and blasters, again when the style changes.
func take_pictures() -> void:
	take_ship_pictures()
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


func take_ship_pictures() -> void:
	for id in ShipStats.IDS:
		_photograph_ship(id)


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


# Pages ---------------------------------------------------------------------

func show_title() -> void:
	if settings.username == "":
		show_name(show_presets)
		return
	net.search(false)
	scores.share() # the name, or whether to share, may have changed
	_open("title", false)
	_put(Ui.label("SPACE COMMANDER", 170, Ui.WHITE, Ui.TITLE), Vector2(110, 90))
	_put(Ui.label("SPACE DUELS", 54, Ui.ORANGE, Ui.TITLE), Vector2(122, 270))
	_put(OnlineList.new(online), Vector2(1450, 40))
	var first := _button("DUEL VS AI", Vector2(110, 372), Vector2(520, 80), func() -> void: choose_ship("ai"))
	var rows: Array[Button] = [first,
		_button("MISSION", Vector2(95, 462), Vector2(520, 62), func() -> void: choose_ship("mission")),
		_button("MULTIPLAYER", Vector2(84, 532), Vector2(520, 62), func() -> void: show_lobbies()),
		_button("FREE FLIGHT", Vector2(73, 602), Vector2(520, 62), func() -> void: choose_ship("practice")),
		_button("LOW FLYING", Vector2(62, 672), Vector2(520, 62), func() -> void: choose_ship("low"))]
	if Internet.available():
		rows.append(_button("LEADERBOARDS", Vector2(51, 742), Vector2(520, 62), func() -> void: show_scores()))
	var style := OptionRow.new("GRAPHICS", _style_name)
	style.stepped.connect(func(way: int) -> void:
		_switch_style(way)
		settings.save_file()
		settings_changed.emit())
	_add_row(style, Vector2(39, 818), 520)
	rows.append(style)
	rows.append(_button("SETTINGS", Vector2(29, 880), Vector2(520, 62), func() -> void: show_settings(show_title)))
	rows.append(_button("QUIT", Vector2(18, 950), Vector2(520, 62), func() -> void: quit.emit()))
	_chain(rows)
	preview.emit(settings.ship, settings.loadout(), settings.skin(settings.ship))
	_footer([["accept", "SELECT"]])
	_focus(_last_used(rows))


## Asks a new player which controls they already know.
func show_presets() -> void:
	const NOTES := {"standard": "MADE FOR THIS GAME", "elite dangerous": "THROTTLE STAYS SET, SIDEWAYS ROLLS", "star citizen": "LEFT STICK TURNS, HOLD TO THRUST"}
	_open("presets", true)
	_heading("PICK YOUR CONTROLS", "USED TO ANOTHER SPACE GAME? FLY WITH ITS CONTROLS. YOU CAN CHANGE THEM ANY TIME IN SETTINGS")
	var table := PresetTable.new(controls)
	_put(table, Vector2(720, 262))
	var tiles: Array[Button] = []
	for id: String in Controls.KEY_LAYOUTS:
		var i := tiles.size()
		var tile := _button("", Vector2(110 - i * 24, 262 + i * 150), Vector2(560, 130), show_title)
		var title := Ui.label(id.to_upper(), 46, Ui.WHITE, Ui.TITLE)
		_put(title, Vector2(34, 16), tile)
		var note := Ui.label(NOTES[id], 26, Ui.ICE, Ui.STRONG)
		_put(note, Vector2(30, 78), tile)
		_tint_on_focus(tile, title, Ui.WHITE)
		_tint_on_focus(tile, note, Ui.ICE)
		tile.focus_entered.connect(func() -> void: # so that the table shows it
			for pad: bool in [true, false]:
				controls.use_preset(id, pad)
			table.queue_redraw())
		tile.pressed.connect(settings.save_file)
		tiles.append(tile)
	_chain(tiles)
	_footer([["accept", "SELECT"]])
	_focus(tiles[0])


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
	_add_row(skin_row, Vector2(330, 722), 640)
	var paint := _button("COLORS AND NUMBER", Vector2(990, 722), Vector2(355, 54), func() -> void:
		settings.ship = skin_row.ship
		show_paint(), 32)
	paint.focus_neighbor_left = skin_row.get_path()
	paint.focus_neighbor_top = skin_row.get_path()
	# Left and right change the decal, so the button is one further up
	skin_row.focus_neighbor_top = paint.get_path()
	paint.focus_neighbor_bottom = skin_row.get_path()
	for tile in tiles:
		tile.focus_neighbor_top = skin_row.get_path()
	_shoulders = skin_row.step
	_footer([["accept", "SELECT"], ["skin", "CHANGE DECAL"], ["back", "BACK"]])
	_focus(chosen)


## Time to choose again before the next round.
func show_break(duel: Duel, me: int) -> void:
	var race := duel as Race
	if me < 0:
		_round_title = "ROUND %d" % (duel.round_index + 2)
		_standing = _score_line(duel) + ".  FIRST TO %d WINS" % duel.wins
		page = ""
		show_pick()
		return
	var ours: int = duel.score[duel.fighters[me].team]
	var theirs := 0
	var best_other := 0
	for side in duel.score.size():
		if side != duel.fighters[me].team and duel.score[side] >= theirs:
			theirs = duel.score[side]
			best_other = side
	_round_title = "ROUND %d" % (duel.round_index + 2)
	_standing = "%s %d : %d.  FIRST TO %d WINS.  CHANGE YOUR SHIP, OR JUST GET READY" % ["YOU LEAD" if ours > theirs else "YOU ARE BEHIND" if ours < theirs else "IT IS EVEN AT", ours, theirs, duel.wins]
	if race and duel.solo:
		var most := "YOU LEAD" if ours > theirs else "NOBODY HAS WON YET" if theirs == 0 else "%s LEADS WITH %d" % [race.fighters[best_other].title.to_upper(), theirs] if theirs > ours else "NOBODY HAS MORE"
		_standing = "ROUNDS WON:  %d.  %s.  FIRST TO %d WINS" % [ours, most, duel.wins]
	page = ""
	show_pick()


## How a match stands, for someone who only watched.
static func _score_line(duel: Duel) -> String:
	var best := duel.score.find(duel.score.max())
	if duel.score.size() > 2:
		return "%s LEADS WITH %d" % [Session.side_of(duel, best), duel.score[best]] if duel.score[best] > 0 else "NOBODY HAS WON YET"
	return "%s  %d : %d  %s" % [Session.side_of(duel, 0), duel.score[0], duel.score[1], Session.side_of(duel, 1)]


## The last choice before a match or a round, all on one page because the time is short.
func show_pick() -> void:
	var again := page == "pick"
	var between: bool = net.lobby.playing # two rounds
	if not again:
		_told = 0.0
		_second = 0
		_all_set = false
		if page in ["results", "pause"] and not between:
			wants_stage.emit()
		net.search(false)
		net.update_me(settings.player(), true)
	var had := _focused_key() if again else ""
	_open("pick", false, _unpick)
	var racing := Net.racing(net.lobby.mode)
	var chase: bool = net.lobby.mode == "chase"
	var stats := ShipStats.by_id(settings.ship)
	var ready := _all_set
	if between:
		_heading(_round_title, _standing)
	else:
		_heading("GET READY" if not net.watching() else "SPECTATING", "%s: %s" % ["LOW FLYING CHASE" if chase else "LOW FLYING RACE" if racing else "FREE FOR ALL" if net.lobby.mode == "brawl" else "MISSION" if Net.squad(net.lobby.mode) else "DUEL", "RANDOM MAP" if _place_title(net.lobby) == "RANDOM" else _place_title(net.lobby)])
	_clock = Ui.label("", 130, Ui.ORANGE, Ui.TITLE)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_clock.size.x = 300
	_put(_clock, Vector2(1510, 24))
	if net.watching():
		_put(Ui.label("THE PLAYERS ARE CHOOSING THEIR SHIPS", 40, Ui.WHITE, Ui.STRONG), Vector2(110, 250))
		_roster = Control.new()
		_roster.mouse_filter = MOUSE_FILTER_IGNORE
		_put(_roster, Vector2(1400, 226))
		show_roster()
		_show_clock()
		var way := "MATCH MENU" if between else "CANCEL THE START" if net.is_host() else ""
		_footer([["back", way]] if way else [])
		return
	var rows: Array[Button] = []
	var ship := OptionRow.new("SHIP", func() -> String: return stats.display_name)
	ship.stepped.connect(func(way: int) -> void:
		settings.ship = ShipStats.IDS[posmod(ShipStats.IDS.find(settings.ship) + way, ShipStats.IDS.size())]
		show_pick.call_deferred())
	rows.append(_keyed(ship, "ship"))
	if not racing or chase: # nothing to shoot at in a race
		for i in stats.gun_slots.size():
			var gun := OptionRow.new("GUN %d" % (i + 1), func() -> String: return Blaster.ALL[settings.guns[i]].name)
			gun.stepped.connect(func(way: int) -> void:
				settings.guns[i] = Blaster.IDS[posmod(Blaster.IDS.find(settings.guns[i]) + way, Blaster.IDS.size())])
			gun.focus_entered.connect(func() -> void: slot_marked.emit(i))
			gun.focus_exited.connect(func() -> void: slot_marked.emit(-1))
			rows.append(_keyed(gun, "gun %d" % i))
	var decal := SkinRow.new(settings)
	decal.show_ship(stats.id)
	rows.append(_keyed(decal, "decal"))
	for part in 3:
		rows.append(_keyed(ColorRow.new(settings, stats.id, part), "color %d" % part))
	var y := 226.0
	for row: OptionRow in rows:
		row.stepped.connect(func(_way: int) -> void:
			_told = 0.25
			for other: Button in rows:
				other.queue_redraw())
		_add_row(row, Vector2(110 - (y - 226.0) * 0.11, y), 770)
		if row is ColorRow:
			row.size.y = 86
		row.disabled = ready
		row.focus_mode = FOCUS_NONE if ready else FOCUS_ALL
		y += row.size.y + 5
	var go := _keyed(_button("WAIT, NOT READY" if ready else "READY", Vector2(110 - (y - 216.0) * 0.11, y + 10), Vector2(770, 84), set_ready.bind(not ready), 52), "ready")
	if ready:
		rows.clear()
	rows.append(go)
	_chain(rows)
	_shoulders = decal.step if not ready else Callable()
	_roster = Control.new()
	_roster.mouse_filter = MOUSE_FILTER_IGNORE
	_put(_roster, Vector2(1400, 226))
	show_roster()
	_show_clock()
	var back := "NOT READY" if ready else "MATCH MENU" if between else "CANCEL THE START" if net.is_host() else ""
	_footer([["accept", "SELECT"]] + ([] if ready else [["skin", "CHANGE DECAL"]]) + ([["back", back]] if back else []))
	preview.emit(settings.ship, settings.loadout(), settings.skin(settings.ship))
	var kept := _find_key(had)
	_focus(kept if kept and not ready else go if ready or between and not again else ship)


## Who plays, and who is ready.
func show_roster() -> void:
	for child in _roster.get_children():
		child.queue_free()
	var y := 0.0
	var solo := Net.alone(net.lobby.mode)
	var mine: int = maxi(net.me().get("team", 0), 0)
	var together := Net.squad(net.lobby.mode)
	for side: int in [0] if solo or together else [mine, 1 - mine]:
		var ours: bool = side == mine
		_put(Ui.label(("ALL RACERS" if net.lobby.mode == "solo" else "ALL PILOTS") if solo else "THE SQUAD" if together else "TEAM %d" % (side + 1) if net.watching() else "YOUR TEAM" if ours else "ENEMY TEAM", 34, Ui.ORANGE if solo else Hud.FRIEND if ours else Ui.RED, Ui.TITLE), Vector2(-y * Ui.SLANT, y), _roster)
		y += 46
		var seats: Array = net.players() if solo else net.team(side)
		for n: int in net.lobby.size * (2 if solo else 1):
			var human := n < seats.size()
			if not human and net.lobby.fill == "empty":
				break
			var m: Dictionary = seats[n] if human else {}
			var card := Panel.new()
			card.mouse_filter = MOUSE_FILTER_IGNORE
			card.size = Vector2(440, 62)
			card.add_theme_stylebox_override("panel", Ui.box(Ui.PANEL_LIGHT if human else Ui.PANEL, Ui.SLANT, Ui.ORANGE, 3 if human and m.id == net.my_id else 0))
			_put(card, Vector2(-y * Ui.SLANT, y), _roster)
			_put(Ui.label(m.name.to_upper() if human else "%s AI" % net.lobby.fill.to_upper(), 30, Ui.WHITE, Ui.STRONG), Vector2(24, 2), card)
			if human:
				_put(Ui.label(ShipStats.by_id(m.ship).display_name, 21, Ui.ICE, Ui.STRONG), Vector2(18, 34), card)
			var ready: bool = not human or not m.choosing
			var state := Ui.label("READY" if ready else "CHOOSING", 28, Hud.FRIEND if ready else Ui.ORANGE, Ui.STRONG)
			state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			state.size.x = 150
			_put(state, Vector2(268, 13), card)
			y += 68
		y += 12
	var watchers: Array = net.team(Net.WATCHER)
	if watchers:
		_put(Ui.label("WATCHING: " + ", ".join(watchers.map(func(m: Dictionary) -> String: return m.name.to_upper())), 24, Ui.ICE, Ui.STRONG), Vector2(-y * Ui.SLANT, y), _roster)


func set_ready(on: bool) -> void:
	if not net.picking() or page != "pick" or net.watching():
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
	elif net.lobby.playing:
		if _told > 0.0: # a change nobody has heard of yet
			_tell()
		show_pause(false, true)
	elif net.is_host():
		net.stop_picking()


func _show_clock() -> void:
	var left := maxi(ceili(net.pick_left), 0)
	_clock.text = "%d" % left
	_clock.add_theme_color_override("font_color", Ui.RED if left <= 5 else Ui.ORANGE)
	if left != _second:
		_second = left
		if left in range(1, 6):
			sounds.play("count")


func _process(dt: float) -> void:
	super(dt)
	if page != "pick" or not net.picking():
		return
	_show_clock()
	if _told > 0.0:
		_told -= dt
		if _told <= 0.0 or net.pick_left <= 0.0:
			_tell()
			preview.emit(settings.ship, settings.loadout(), settings.skin(settings.ship))


func _tell() -> void:
	_told = 0.0
	settings.save_file()
	net.update_me(settings.player(), true)


## Decal, three colours and a number, with the ship turning beside them.
func show_paint() -> void:
	_open("paint", false, _leave_paint)
	var stats := ShipStats.by_id(settings.ship)
	_heading("PAINT THE " + stats.display_name, "PICK A DECAL, THEN ANY THREE COLORS")
	settings.trying = ""
	var rows: Array[Button] = []
	var decal := SkinRow.new(settings)
	decal.browsing = true
	decal.show_ship(stats.id)
	rows.append(decal)
	for part in 3:
		rows.append(ColorRow.new(settings, stats.id, part))
	rows.append(NumberRow.new(settings))
	for i in rows.size():
		var row: OptionRow = rows[i]
		row.stepped.connect(func(_way: int) -> void:
			for other: Button in rows:
				other.queue_redraw()
			_tell_prize(stats)
			_repaint())
		_add_row(row, Vector2(110 - i * 14, 236 + i * 98 - (34 if i > 0 else 0)), 780)
		if row is ColorRow:
			row.size.y = 86
	var mix := _button("RANDOM COLORS", Vector2(40, 700), Vector2(380, 62), func() -> void:
		for part in 3:
			settings.colors[stats.id][part] = Paint.PALETTE.pick_random()[0]
		_repaint(rows), 34)
	var own := _button("ORIGINAL COLORS", Vector2(434, 700), Vector2(380, 62), func() -> void:
		settings.colors[stats.id] = Paint.NONE.duplicate()
		_repaint(rows), 34)
	_prize = [Ui.label("", 44, Ui.ORANGE, Ui.TITLE), Ui.label("", 30, Ui.ICE)]
	_put(_prize[0], Vector2(960, 800))
	_put(_prize[1], Vector2(952, 856))
	_tell_prize(stats)
	var done := _button("DONE", Vector2(24, 780), Vector2(780, 72), _leave_paint, 40)
	rows.append(mix)
	rows.append(done)
	_chain(rows)
	own.focus_neighbor_top = rows[4].get_path()
	own.focus_neighbor_bottom = done.get_path()
	own.focus_neighbor_left = mix.get_path()
	mix.focus_neighbor_right = own.get_path()
	_shoulders = decal.step
	_footer([["accept", "SELECT"], ["skin", "CHANGE DECAL"], ["back", "BACK"]])
	preview.emit(stats.id, settings.loadout(), settings.skin(stats.id))
	_focus(decal)


## Says how a decal is won, or that it was.
func _tell_prize(stats: ShipStats) -> void:
	var skill := Skins.prize_for(stats.id, settings.shown_skin(stats.id).get("paint", settings.shown_skin(stats.id).id))
	_prize[0].text = "" if skill == "" else "LOCKED" if settings.trying else "UNLOCKED"
	_prize[1].text = "" if skill == "" else ("BEAT THE %s AI IN A DUEL WITH THE %s TO WIN THIS SKIN" if settings.trying else "YOU BEAT THE %s AI WITH THE %s") % [AiPilot.SKILLS[skill].name, stats.display_name]


func _leave_paint() -> void:
	settings.trying = ""
	settings.save_file()
	take_ship_pictures()
	show_ships()


## Shows the new paint once the choice stands still for a moment.
func _repaint(rows: Array[Button] = []) -> void:
	for row in rows:
		row.queue_redraw()
	var wanted: String = settings.shown_skin(settings.ship).id
	await get_tree().create_timer(0.1).timeout
	if page == "paint" and settings.shown_skin(settings.ship).id == wanted:
		preview.emit(settings.ship, settings.loadout(), settings.shown_skin(settings.ship))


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
		"mission": show_mission()
		_: show_opponent()


## What waits out there, how hard it should be, and who comes along.
func show_mission(switched := false) -> void:
	_open("mission", true, show_guns)
	_heading(Missions.title(settings.operation), "MISSION  -  %s. FLY IT WITH FRIENDS UNDER MULTIPLAYER" % Missions.ALL[settings.operation].goal)
	var picture := TextureRect.new()
	picture.texture = Maps.picture(settings.operation, settings.realistic)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter = MOUSE_FILTER_IGNORE
	picture.size = Vector2(1010, 540)
	_put(picture, Vector2(800, 236))
	_brief(settings.operation, Vector2(800, 796), 34)
	var note := Ui.label("", 28, Ui.ICE)
	var tell := func() -> void:
		note.text = Missions.levels(settings.operation)[settings.level].blurb
	var levels := Mission.LEVELS
	var which_row: OptionRow = _keyed(OptionRow.new("MISSION", func() -> String: return Missions.title(settings.operation)), "which")
	which_row.stepped.connect(func(way: int) -> void:
		settings.operation = Missions.IDS[posmod(Missions.IDS.find(settings.operation) + way, Missions.IDS.size())]
		show_mission.call_deferred(true))
	var level_row := OptionRow.new("DIFFICULTY", func() -> String: return Missions.levels(settings.operation)[settings.level].name)
	level_row.stepped.connect(func(way: int) -> void:
		settings.level = levels[posmod(levels.find(settings.level) + way, levels.size())]
		tell.call())
	var wing_row := OptionRow.new("AI WINGMEN", func() -> String: return "NONE" if settings.wingmen == 0 else "%d" % settings.wingmen)
	wing_row.stepped.connect(func(way: int) -> void: settings.wingmen = posmod(settings.wingmen + way, Mission.SEATS))
	_add_row(which_row, Vector2(110, 250), 620)
	_add_row(level_row, Vector2(98, 322), 620)
	_put(note, Vector2(106, 384))
	_add_row(wing_row, Vector2(76, 446), 620)
	tell.call()
	var go := _button("LAUNCH", Vector2(58, 542), Vector2(620, 100), func() -> void:
		settings.save_file()
		start_mission.emit(), 56)
	_chain([which_row, level_row, wing_row, go] as Array[Button])
	_footer([["accept", "SELECT"], ["back", "BACK"]])
	_focus(which_row if switched else go)


func show_opponent() -> void:
	_open("opponent", false, show_guns)
	_heading("CHOOSE YOUR OPPONENT", "FIRST TO 3 ROUNDS WINS")
	var chosen: Button
	var keys := AiPilot.SKILLS.keys()
	for i in keys.size():
		var skill: Dictionary = AiPilot.SKILLS[keys[i]]
		var b := _button("", Vector2(110 - i * 16, 250 + i * 104), Vector2(600, 96), func() -> void:
			settings.skill = keys[i]
			settings.save_file()
			show_maps(show_opponent, func(map: String) -> void: start_duel.emit(_foe_ship, map)))
		var name_label := Ui.label(skill.name, 50, Ui.WHITE, Ui.TITLE)
		var note := Ui.label(skill.blurb, 27, Ui.ICE)
		_put(name_label, Vector2(32, -4), b)
		_put(note, Vector2(26, 53), b)
		_tint_on_focus(b, name_label, Ui.WHITE)
		_tint_on_focus(b, note, Ui.ICE)
		var prize: Dictionary = Skins.PRIZES[settings.ship].get(keys[i], {})
		if prize and not settings.owns_skin(settings.ship, prize.id):
			var reward := Ui.label("WIN THE %s SKIN" % prize.name, 27, Ui.ORANGE, Ui.STRONG)
			reward.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			reward.size.x = 400
			_put(reward, Vector2(180, 18), b)
			_tint_on_focus(b, reward, Ui.ORANGE)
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
	var across := clampi(ceili(ids.size() / 2.0), 3, 6) # two rows
	var wide: float = [550.0, 414.0, 328.0, 269.0][across - 3]
	var title_at: float = [262.0, 232.0, 180.0, 148.0][across - 3]
	for i in ids.size():
		var id := ids[i]
		var known := all.has(id)
		var line := floorf(i / float(across))
		var tile := _tile(Vector2(110 + (i % across) * (wide + 25) - line * 56, 250 + line * 372), Vector2(wide, 350), Planets.title(id) if planets else Maps.title(id), "", Planets.picture(id, settings.realistic) if planets else Maps.picture(id, settings.realistic))
		var note := Ui.label(all[id].blurb if known else "Let the game pick one.", [25, 21, 25, 23][across - 3], Ui.ICE)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.size = Vector2(wide - [50, 70, 24, 24][across - 3], 60)
		note.add_theme_constant_override("line_spacing", -4)
		_put(note, Vector2(12, title_at + (50 if across == 3 else 54)), tile)
		_tint_on_focus(tile, note, Ui.ICE)
		tile.get_child(1).position.y = title_at
		tile.get_child(0).size.y = title_at - (8 if across == 3 else 10)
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


## The best of everyone on each map. Moving through the maps shows their boards.
func show_scores(on_tabs := false) -> void:
	_open("scores", true, show_title)
	_put(Ui.label("LEADERBOARDS", 84, Ui.WHITE, Ui.TITLE), Vector2(100, 14))
	var kinds := Scores.KINDS.keys()
	var places := Maps.IDS if _kind == "lap" else Planets.IDS
	if _place not in places:
		_place = places[0]
	var strip := TabStrip.new(["LOW FLYING SCORE", "LOW FLYING DISTANCE", "FREE FLIGHT LAP"], kinds.find(_kind), controls)
	strip.size = Vector2(1700, 62)
	_wire(strip)
	_put(strip, Vector2(110, 128))
	var go := func(to: int, from_strip: bool) -> void:
		_kind = kinds[to]
		sounds.play("ui_move")
		show_scores(from_strip)
	strip.picked.connect(func(to: int) -> void: go.call_deferred(to, true))
	_shoulders = func(way: int) -> void: go.call(posmod(kinds.find(_kind) + way, kinds.size()), false)
	var table := ScoreTable.new(scores, settings)
	_put(table, Vector2(640, 236))
	var stops: Array[Button] = [strip]
	var first: Button
	var apart := minf(92.0, 740.0 / places.size())
	for id in places:
		var i := stops.size() - 1
		var b := _button(Maps.title(id) if _kind == "lap" else Planets.title(id), Vector2(150 - i * apart * 0.143, 236 + i * apart), Vector2(480, apart - 14), Callable(), 38)
		b.focus_entered.connect(func() -> void:
			_place = id
			table.show_board(_kind, id))
		stops.append(b)
		if id == _place:
			first = b
	_chain(stops)
	_footer([["tab", "NEXT LEADERBOARD"], ["back", "BACK"]])
	if on_tabs:
		strip.already_pushed()
		table.show_board(_kind, _place)
	_focus(strip if on_tabs else first)


func show_pause(practice: bool, online := false) -> void:
	_open("pause", true, func() -> void: resume.emit())
	_put(Ui.label("MATCH MENU" if online else "PAUSED", 130, Ui.WHITE, Ui.TITLE), Vector2(110, 120))
	if online:
		_put(Ui.label("THE MATCH GOES ON WHILE THIS IS OPEN", 32, Ui.ORANGE, Ui.STRONG), Vector2(122, 280))
	var rows: Array[Button] = [_button("RESUME", Vector2(110, 340), Vector2(480, 84), func() -> void: resume.emit())]
	if not online:
		rows.append(_button("RESTART" if practice else "RESTART MATCH", Vector2(94, 440), Vector2(480, 72), func() -> void: restart.emit()))
	rows.append(_button("SETTINGS", Vector2(78, 528 if not online else 440), Vector2(480, 72), func() -> void: show_settings(show_pause.bind(practice, online))))
	rows.append(_button("LEAVE MATCH" if online else "MAIN MENU", Vector2(62, 616 if not online else 528), Vector2(480, 72), func() -> void: leave.emit()))
	_chain(rows)
	_footer([["accept", "SELECT"], ["back", "RESUME"]])
	var last := _last_used(rows)
	_focus(last if _came_from == "settings" else rows[0])


## `prize` is the decal this match won, if any.
func show_results(won: bool, duel: Duel, me: int, online := false, prize := {}) -> void:
	_open("results", true)
	if duel is Mission:
		_show_debrief(won, duel, me)
	else:
		_show_scores(won, duel, me)
	var first: Button
	if online:
		var rows: Array[Button] = []
		if net.is_host():
			_run_back = _button("FLY IT AGAIN" if duel is Mission else "RUN IT BACK", Vector2(110, 740), Vector2(480, 84), net.start_match)
			rows.append(_run_back)
			_run_back_note = Ui.label("", 30, Ui.ORANGE, Ui.STRONG)
			_put(_run_back_note, Vector2(620, 760))
		rows.append(_button("BACK TO LOBBY", Vector2(94, 836), Vector2(480, 72), func() -> void: back_to_lobby.emit()))
		rows.append(_button("LEAVE LOBBY", Vector2(78, 920), Vector2(480, 72), func() -> void: leave.emit()))
		_chain(rows)
		_footer([["accept", "SELECT"]])
		first = rows[0]
		if net.is_host():
			show_run_back()
			if _run_back.disabled:
				first = rows[1]
	else:
		if prize:
			_put(Ui.label("NEW SKIN UNLOCKED", 34, Ui.ICE, Ui.STRONG), Vector2(700, 640))
			_put(Ui.label(prize.name, 96, Ui.ORANGE, Ui.TITLE), Vector2(694, 672))
			_button("PAINT IT ON", Vector2(690, 836), Vector2(400, 72), func() -> void:
				settings.skins[settings.ship] = prize.id
				leave.emit()
				choose_ship("ai")
				show_paint())
		var again := "ai" if not duel is Mission else "mission"
		first = _button("REMATCH" if again == "ai" else "FLY IT AGAIN", Vector2(110, 740), Vector2(480, 84), func() -> void: restart.emit())
		_button("CHANGE SHIP", Vector2(94, 836), Vector2(480, 72), func() -> void: leave.emit(); choose_ship(again))
		_button("MAIN MENU", Vector2(78, 920), Vector2(480, 72), func() -> void: leave.emit())
	_focus(first)


## How the mission went, and what everyone did for it.
func _show_debrief(won: bool, mission: Mission, me: int) -> void:
	_put(Ui.label("MISSION COMPLETE" if won else "MISSION FAILED", 150, Ui.ORANGE if won else Ui.RED, Ui.TITLE), Vector2(110, 40))
	_put(Ui.label("%s     TIME %s     %s" % [mission.story(won), Hud.clock_text(mission.clock), mission.level.name], 48, Ui.WHITE, Ui.TITLE), Vector2(122, 212))
	var columns := {"KILLS": 700.0, "SHIPS LOST": 860.0, "DAMAGE": 1060.0, "ACCURACY": 1240.0}
	for title: String in columns:
		_put(Ui.label(title, 27, Ui.DIM, Ui.STRONG), Vector2(columns[title], 300))
	var y := 340.0
	for i: int in mission.standings():
		var f := mission.fighters[i]
		_put(Ui.label(f.title.to_upper(), 36, Ui.ORANGE if i == me else Hud.FRIEND, Ui.STRONG), Vector2(122, y))
		_put(Ui.label(f.stats.display_name if i in mission.humans else f.stats.display_name + ", AI", 30, Ui.DIM, Ui.STRONG), Vector2(430, y + 4))
		var numbers := ["%d" % f.kills, "%d" % f.deaths, "%d" % roundi(f.damage_dealt), "%d%%" % roundi(_accuracy(f))]
		for n in 4:
			_put(Ui.label(numbers[n], 36, Ui.WHITE, Ui.STRONG), Vector2(columns.values()[n], y))
		y += 46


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
	_put(Ui.label("MATCH OVER" if watched else "VICTORY" if won else "%s PLACE" % Hud.nth(order.find(me) + 1) if solo else "DEFEATED", 150, Ui.ORANGE if won else Ui.RED, Ui.TITLE), Vector2(110, 40))
	var story: String = ("WON BY %s" % duel.fighters[order[0]].title.to_upper() if solo else _score_line(duel)) if watched else ("WON BY %s" % duel.fighters[order[0]].title.to_upper() if not won else "%d ROUNDS WON" % duel.score[me] if duel.score[me] != 1 else "1 ROUND WON") if solo else "%d - %d" % [duel.score[ours], duel.score[1 - ours]]
	if chase and not watched: # one round, so there are none to count
		story = "%s ON THE RUN" % Hud.short_time(floori(race.total[me])) if won else "WON BY %s" % duel.fighters[order[0]].title.to_upper()
	if brawl and won:
		story = "%d KILLS" % duel.score[me] if duel.score[me] != 1 else "1 KILL"
	_put(Ui.label("%s     %s TIME %s" % [story, "CHASE" if chase else "RACE" if race else "FIGHT", Hud.clock_text(duel.clock)], 48, Ui.WHITE, Ui.TITLE), Vector2(122, 212))
	var columns := {"KILLS": 620.0, "DEATHS": 770.0, "DAMAGE": 930.0, "ACCURACY": 1110.0}
	if race:
		columns = {"POINTS": 620.0, "ROUNDS WON" if solo else "BEST ROUND": 790.0, "CRASHES": 970.0, "LEFT BEHIND": 1110.0}
	if chase:
		columns = {"ON THE RUN": 620.0, "LONGEST RUN": 790.0, "TAKEDOWNS": 970.0, "LOST": 1130.0}
	for title: String in columns:
		_put(Ui.label(title, 27, Ui.DIM, Ui.STRONG), Vector2(columns[title], 300))
	var y := 340.0
	for side: int in [ours] if solo else [ours, 1 - ours]:
		for i: int in order:
			var f := duel.fighters[i]
			if f.team != side and not solo:
				continue
			var color := Ui.ORANGE if i == me else Ui.ICE if solo else Hud.FRIEND if side == ours else Ui.RED
			if solo:
				_put(Ui.label("%d" % (order.find(i) + 1), 36, color, Ui.TITLE), Vector2(84, y - 2))
			_put(Ui.label(f.title.to_upper(), 36, color, Ui.STRONG), Vector2(122, y))
			_put(Ui.label(f.stats.display_name, 30, Ui.DIM, Ui.STRONG), Vector2(430, y + 4))
			var numbers := ["%d" % f.kills, "%d" % f.deaths, "%d" % roundi(f.damage_dealt), "%d%%" % roundi(_accuracy(f))]
			if race:
				numbers = ["%d" % roundi(race.total[i]), "%d" % (duel.score[i] if solo else roundi(race.best[i])), "%d" % race.crashes[i], "%d" % race.dropped[i]]
			if chase:
				numbers = [Hud.short_time(floori(race.total[i])), Hud.short_time(floori(race.best[i])), "%d" % f.kills, "%d" % race.crashes[i]]
			for n in 4:
				_put(Ui.label(numbers[n], 36, Ui.WHITE, Ui.STRONG), Vector2(columns.values()[n], y))
			y += 46
		y += 14


## The host can go again at once, as long as there is somebody to play with.
func show_run_back() -> void:
	if page != "results" or not net.is_host() or not is_instance_valid(_run_back):
		return
	var why := net.not_ready()
	_run_back_note.text = why
	if why and _run_back.has_focus():
		_run_back.find_valid_focus_neighbor(SIDE_BOTTOM).grab_focus()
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
	var values := [stats.cruise_speed / 165.0, stats.turn_rate.x / 75.0, (stats.hull + stats.shield) / 305.0, stats.gun_slots.size() / 4.0, stats.collision_radius / 9.2]
	for i in values.size():
		_bars[i].value = clampf(values[i], 0.05, 1.0)
	preview.emit(stats.id, settings.guns.slice(0, stats.gun_slots.size()), settings.skin(stats.id))


func _describe_gun(id: String) -> void:
	var gun: Dictionary = Blaster.ALL[id]
	_info[0].text = gun.name
	_info[1].text = "%d DAMAGE PER SECOND" % roundi(Blaster.damage_per_second(id))
	_info[2].text = gun.blurb
	var values := [sqrt(gun.damage * gun.pellets / 46.2), sqrt(gun.rate / 12.0), gun.range / 1800.0, gun.speed / 1150.0]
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
