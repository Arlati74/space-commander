class_name OnlineMenu
extends MenuBase
## The multiplayer pages: finding a lobby, typing names and passwords, and the
## lobby itself, which its host sets up.

const MATCH_WINS: Array[int] = [1, 2, 3, 4, 5, 7]

var net: Net
var _joining := {} ## name of the lobby being entered, and its address and port, or its code
var _last_row := "" ## in the lobby: the setting last highlighted, and the button below
var _last_button := ""
var _last_card := ""
var _chosen := 0 ## the player whose card was pressed
var _back_to := "" ## what gets the highlight when the lobby is next shown
var _copied := "" ## the code last put on the clipboard


func _init(game_settings: GameSettings, sound: Sounds, game_controls: Controls, network: Net) -> void:
	super(game_settings, sound, game_controls)
	net = network
	# Later in the frame, because the change may come from a button of the page. By
	# then a match may have started and closed the menu.
	net.lobbies_changed.connect(_redraw.bind(["lobbies"], show_lobbies), CONNECT_DEFERRED)
	net.lobby_changed.connect(_lobby_changed, CONNECT_DEFERRED)
	net.refused.connect(_refused)


func _redraw(pages: Array, show: Callable) -> void:
	if page in pages:
		show.call()


func _lobby_changed() -> void:
	if net.picking() and page == "pick":
		show_roster()
	elif net.picking() and page != "" and not net.lobby.playing: # wherever they are in the menus: the time is running
		show_pick()
	elif page == "pick" and net.in_lobby() and not net.lobby.playing:
		show_lobby()
	else:
		_redraw(["lobby", "joining"], show_lobby)
		_redraw(["player"], show_player)
		if page == "results":
			show_run_back()


# Pages that FrontEnd supplies
func show_pick() -> void:
	pass


func show_roster() -> void:
	pass


func show_run_back() -> void:
	pass


func show_title() -> void:
	pass


func choose_ship(_purpose: String) -> void:
	pass


# Typing ------------------------------------------------------------------------------

## One line of text, from the keyboard or picked key by key with a controller. `done` gets it; empty text only if `optional`.
func _ask(title: String, note: String, value: String, back: Callable, done: Callable, longest := 16, optional := false, secret := false) -> void:
	_open("ask", false, back)
	_heading(title, note)
	var line := LineEdit.new()
	line.text = value
	line.max_length = longest
	line.secret = secret
	line.size = Vector2(760, 90)
	line.context_menu_enabled = false
	line.select_all_on_focus = true
	line.add_theme_font_override("font", Ui.STRONG)
	line.add_theme_font_size_override("font_size", 54)
	line.add_theme_color_override("font_color", Ui.WHITE)
	line.add_theme_color_override("caret_color", Ui.ORANGE)
	line.add_theme_stylebox_override("normal", Ui.box(Ui.PANEL_LIGHT))
	line.add_theme_stylebox_override("focus", Ui.box(Color.TRANSPARENT, Ui.SLANT, Ui.ORANGE, 4))
	_put(line, Vector2(110, 250))
	var keys := KeyPad.new(line)
	var finish := func() -> void:
		var text := Net.clean(line.text, longest)
		if text != "" or optional:
			sounds.play("ui_accept")
			done.call(text)
		else:
			line.grab_focus()
	line.text_submitted.connect(func(_t: String) -> void: finish.call_deferred())
	line.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and _back.is_valid():
			line.accept_event()
			sounds.play("ui_back")
			_back.call_deferred()
		elif event.is_action_pressed("ui_accept") and event is InputEventJoypadButton: # the text offered may do
			line.accept_event()
			finish.call_deferred())
	_put(keys, Vector2(94, 372))
	keys.build(_wire)
	keys.done.connect(finish)
	var ok := _button("OK", Vector2(94, 0), Vector2(300, 78), finish)
	var below: Array[Button] = [ok]
	if back.is_valid():
		below.append(_button("BACK", Vector2(410, 0), Vector2(300, 78), back))
	_chain_across(below)
	keys.join(below)
	var suit := func() -> void: # the device in use
		var pad := controls.using_pad
		keys.visible = pad
		for b in below:
			b.position.y = 372.0 + keys.size.y + 14.0 if pad else 370.0
		if pad:
			keys.first().grab_focus()
		elif not line.has_focus():
			line.grab_focus()
			line.edit()
			if keys.touched: # go on writing instead of replacing it all
				line.deselect()
				line.caret_column = line.text.length()
	controls.device_changed.connect(suit)
	line.tree_exiting.connect(func() -> void: controls.device_changed.disconnect(suit))
	_footer([["accept", "SELECT"], ["erase", "DELETE"], ["done", "OK"]] + ([["back", "BACK"]] if back.is_valid() else []))
	suit.call()
	_quiet = false


## Asks for the pilot's name, then goes on to `next`.
func show_name(next: Callable) -> void:
	var first := settings.username == ""
	_ask("WHAT SHOULD WE CALL YOU?" if first else "PILOT NAME", "OTHER PLAYERS SEE THIS NAME. YOU CAN CHANGE IT LATER IN SETTINGS" if first else "OTHER PLAYERS SEE THIS NAME",
		"PILOT %d" % randi_range(100, 999) if first else settings.username, Callable() if first else next, func(text: String) -> void:
			settings.username = text
			settings.save_file()
			next.call())


# Finding a lobby ------------------------------------------------------------------------

func show_lobbies(problem := "") -> void:
	var had := _focused_key() if page == "lobbies" else ""
	_open("lobbies", false, func() -> void: show_title())
	net.search(true)
	_heading("MULTIPLAYER", "OPEN LOBBIES AND THOSE ON YOUR LOCAL NETWORK SHOW UP HERE. OTHERS NEED A CODE" if Internet.available() else "LOBBIES ON YOUR LOCAL NETWORK SHOW UP HERE BY THEMSELVES")
	var first := _keyed(_button("CREATE LOBBY", Vector2(110, 250), Vector2(420, 84), create_lobby), "create")
	var others := [["JOIN WITH CODE", "code", _ask_code]] if Internet.available() else []
	others.append_array([["JOIN BY ADDRESS", "address", _ask_address], ["BACK", "back", show_title]])
	var left: Array[Button] = [first]
	var right: Array[Button] = []
	for i in others.size():
		left.append(_keyed(_button(others[i][0], Vector2(94 - i * 16, 350 + i * 88), Vector2(420, 72), others[i][2]), others[i][1]))
	if problem != "":
		_put(Ui.label(problem, 32, Ui.RED, Ui.STRONG), Vector2(110, 206))
	var found := net.all_found()
	if found.is_empty():
		_put(Ui.label("LOOKING FOR LOBBIES...", 40, Ui.DIM, Ui.STRONG), Vector2(640, 268))
	for i in mini(found.size(), 7):
		var l: Dictionary = found[i]
		var same: bool = l.v == Net.VERSION
		var b := _button("", Vector2(620 - i * 16, 250 + i * 104), Vector2(1180, 92), func() -> void: _enter(l))
		_keyed(b, "lobby %d" % l.uid)
		var state := "OTHER GAME VERSION" if not same else "IN A MATCH" if l.playing else "WATCH ONLY" if l.players >= Net.seats(l) else ""
		for part: Array in [[l.name.to_upper(), 40, 28, Ui.WHITE], [{"brawl": "FFA", "solo": "SOLO", "chase": "CHASE"}[l.mode] if Net.alone(l.mode) else "MISSION" if Net.squad(l.mode) else "%dV%d" % [l.size, l.size], 36, 560, Ui.ICE], [_place_title(l), 30, 650, Ui.ICE],
				["%d / %d" % [l.players, Net.seats(l)], 36, 860, Ui.WHITE], ["PASSWORD" if l.locked else "OPEN", 30, 960, Ui.ORANGE if l.locked else Ui.ICE]]:
			var text := Ui.label(part[0], part[1], part[3], Ui.STRONG)
			_put(text, Vector2(part[2], 46 - part[1] * 0.62), b)
			_tint_on_focus(b, text, part[3])
		if l.has("code"):
			var far := Ui.label("ONLINE", 20, Hud.FRIEND, Ui.STRONG)
			_put(far, Vector2(28, 62), b)
			_tint_on_focus(b, far, Hud.FRIEND)
		if Net.racing(l.mode):
			var what := Ui.label("LOW FLYING CHASE" if l.mode == "chase" else "LOW FLYING RACE", 20, Ui.ORANGE, Ui.STRONG)
			_put(what, Vector2(640, 60), b)
			_tint_on_focus(b, what, Ui.ORANGE)
		if state:
			var note := Ui.label(state, 22, Ui.RED, Ui.STRONG)
			_put(note, Vector2(960, 60), b)
			_tint_on_focus(b, note, Ui.RED)
		if not same:
			b.disabled = true
			b.focus_mode = FOCUS_NONE
		else:
			right.append(b)
	_chain(left)
	_chain(right)
	if right:
		for b in left:
			b.focus_neighbor_right = right[0].get_path()
		for b in right:
			b.focus_neighbor_left = first.get_path()
	_footer([["accept", "SELECT"], ["back", "BACK"]])
	var again := _find_key(had)
	_focus(again if again else first)


func create_lobby() -> void:
	net.search(false)
	_last_row = ""
	_last_button = ""
	_last_card = ""
	if net.host(settings.player()):
		show_lobby()
	else:
		show_lobbies("COULD NOT OPEN A LOBBY. IS THE GAME ALREADY HOSTING FOUR?")


## A code copied from a chat is filled in already.
func _ask_code() -> void:
	_ask("JOIN WITH CODE", "THE HOST SEES THE CODE IN THEIR LOBBY. IT WORKS FROM ANYWHERE", Internet.read_code(DisplayServer.clipboard_get().left(20)), show_lobbies, func(text: String) -> void:
		var code := Internet.read_code(text)
		if code == "":
			show_lobbies("THAT IS NOT A CODE. IT HAS 6 LETTERS AND DIGITS")
			return
		_enter({"code": code, "name": code, "locked": false}), 12)


func _ask_address() -> void:
	_ask("JOIN BY ADDRESS", "THE HOST SEES THIS NUMBER IN THEIR LOBBY", "", show_lobbies, func(text: String) -> void:
		var parts := text.split(":")
		var port := int(parts[1]) if parts.size() == 2 and parts[1].is_valid_int() else Net.GAME_PORTS[0]
		if not parts[0].is_valid_ip_address() or port < 1 or port > 65535:
			show_lobbies("THAT IS NOT AN ADDRESS. IT LOOKS LIKE 192.168.1.20")
			return
		_enter({"ip": parts[0], "port": port, "name": text, "locked": false}), 24)


func _enter(l: Dictionary) -> void:
	_joining = l
	if l.locked:
		_ask_password("")
	else:
		_join("")


func _ask_password(problem: String) -> void:
	_ask("PASSWORD", problem if problem else "THIS LOBBY IS LOCKED: " + _joining.name.to_upper(), "", show_lobbies, _join, 24, false, true)


func _join(password: String) -> void:
	_joining.tried = password != ""
	_open("joining", false, func() -> void: net.leave(); show_lobbies())
	_heading("JOINING...", _joining.name.to_upper())
	_focus(_button("CANCEL", Vector2(110, 300), Vector2(420, 84), func() -> void: _back.call()))
	if _joining.has("code"):
		net.join_code(_joining.code, settings.player(), password)
	else:
		net.join(_joining.ip, _joining.port, settings.player(), password)


func _refused(reason: String) -> void:
	if page != "joining":
		return
	if reason == "password":
		_ask_password("THAT PASSWORD DID NOT WORK" if _joining.tried else "")
	else:
		show_lobbies(reason)


# The lobby ------------------------------------------------------------------------------------

## From choosing a ship, or from a match.
func return_to_lobby() -> void:
	net.update_me(settings.player())
	show_lobby()


func show_lobby() -> void:
	if not net.in_lobby():
		show_lobbies()
		return
	net.search(false)
	var had := _focused_key() if page == "lobby" else ""
	var l := net.lobby
	var hosting := net.is_host()
	_open("lobby", true, _ask_leave)
	var open: bool = l.get("open") == true
	var where := (("ANYONE CAN FIND AND JOIN THIS LOBBY." if open else "SEND FRIENDS THE JOIN CODE, SELECT IT TO COPY.") + "  ON YOUR LOCAL NETWORK:  %s%s" if Internet.available() else "FRIENDS CAN ALSO JOIN BY ADDRESS:  %s%s") % [Net.address(), "" if l.port == Net.GAME_PORTS[0] else ":%d" % l.port] if hosting else "THE HOST CHOOSES THE SETTINGS"
	_heading(l.name.to_upper(), where)

	# Settings, which only the host can change
	var picture := TextureRect.new()
	var racing := Net.racing(l.mode)
	var solo := Net.alone(l.mode)
	var chase: bool = l.mode == "chase"
	var brawl: bool = l.mode == "brawl"
	var together := Net.squad(l.mode)
	picture.texture = Planets.picture(l.map, settings.realistic) if racing else Maps.picture(Maps.MISSION if together else l.map, settings.realistic)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter = MOUSE_FILTER_IGNORE
	var step := func(all: Array, now: Variant, way: int) -> Variant: return all[posmod(all.find(now) + way, all.size())]
	var maps: Array[String] = [Planets.RANDOM if racing else "random"]
	maps.append_array(Planets.IDS if racing else Maps.IDS)
	var fills := {"empty": "LEFT EMPTY", "cadet": "CADET AI", "rookie": "ROOKIE AI", "pilot": "PILOT AI", "ace": "ACE AI"}
	var rows := [
		["mode", "MODE", {"duel": "DUEL", "brawl": "FREE FOR ALL", "race": "TEAM RACE", "solo": "FREE FOR ALL RACE", "chase": "CHASE", "mission": "MISSION"}[l.mode], func(w: int) -> void: net.configure("mode", step.call(net.modes(), l.mode, w))],
		["size", "PILOTS" if chase or brawl else "RACERS" if solo else "SQUAD" if together else "TEAMS", "%d" % Net.seats(l) if solo or together else "%dV%d" % [l.size, l.size], func(w: int) -> void: net.configure("size", step.call([1, 2, 3, 4], l.size, w))],
		["map", "PLANET" if racing else "MAP", _place_title(l), func(w: int) -> void: net.configure("map", step.call(maps, l.map, w))],
		["wins", "ROUNDS TO WIN", "%d" % l.wins, func(w: int) -> void: net.configure("wins", step.call(MATCH_WINS, l.wins, w))],
		["fill", "EMPTY SEATS", fills[l.fill], func(w: int) -> void: net.configure("fill", step.call(Net.FILLS, l.fill, w))],
		["password", "PASSWORD", "SET" if l.locked else "NONE", func(_w: int) -> void: _set_password.call_deferred()],
	]
	if chase: # one round, by the clock
		rows[3] = ["minutes", "LENGTH", "%d MINUTES" % l.minutes, func(w: int) -> void: net.configure("minutes", step.call(Chase.MINUTES, l.minutes, w))]
	elif brawl: # one round, up to so many kills
		rows[3] = ["kills", "KILLS TO WIN", "%d" % l.kills, func(w: int) -> void: net.configure("kills", step.call(Brawl.GOALS, l.kills, w))]
	elif together:
		rows[2] = ["level", "DIFFICULTY", Mission.LEVELS[l.level].name, func(w: int) -> void: net.configure("level", step.call(Mission.LEVELS.keys(), l.level, w))]
		rows.remove_at(3)
	elif racing:
		rows.insert(3, ["gap", "OUT WHEN BEHIND BY", "%d" % l.gap, func(w: int) -> void: net.configure("gap", step.call(Race.GAPS, l.gap, w))])
	if Internet.available():
		var code: String = l.get("code", "") if l.get("code") is String else ""
		var shown := "COPIED" if code != "" and code == _copied else code if code else "ONE MOMENT..." if net.internet.trying or not hosting else "NO CONNECTION"
		rows.push_front(["open", "WHO CAN JOIN", "ANYONE" if open else "WITH THE CODE", func(_w: int) -> void: net.configure("open", not open)])
		rows.push_front(["code", "JOIN CODE", shown, func(_w: int) -> void: _copy_code(code)])
	var options: Array[Button] = []
	const APART := 56
	var top := 800 - rows.size() * APART
	if top > 330:
		picture.size = Vector2(440, top - 246)
		_put(picture, Vector2(140, 226))
	else: # no room for it
		picture.free()
		top = 250
	for i in rows.size():
		var row := OptionRow.new(rows[i][1], func() -> String: return rows[i][2])
		row.stepped.connect(rows[i][3])
		row.arrows = rows[i][0] != "code"
		_add_row(row, Vector2(110 - i * 10, top + i * APART), 640)
		_keyed(row, rows[i][0])
		if rows[i][0] != "code" and (not hosting or l.playing):
			row.disabled = true
			row.focus_mode = FOCUS_NONE
		else:
			options.append(row)

	# Who is on which side
	var cards: Array[Array] = [] # those that can be pressed: both sides, then the spectators
	for side in 2:
		var x := 850.0 + side * 500.0
		if together and side == 1:
			cards.append([])
			_put(Ui.label("THE CARRIER", 44, Ui.RED, Ui.TITLE), Vector2(x, 222))
			_brief(Vector2(x, 300), 22)
			break
		var ours: bool = net.me().get("team") == side
		var color := Hud.FRIEND if ours or side == 0 and net.watching() else Ui.RED
		if not solo:
			_put(Ui.label("THE SQUAD" if together else "TEAM %d" % (side + 1) if net.watching() else "YOUR TEAM" if ours else "ENEMY TEAM", 44, color, Ui.TITLE), Vector2(x, 222))
		elif side == 0 and not together:
			_put(Ui.label("EVERYONE FOR THEMSELVES", 44, Ui.ORANGE, Ui.TITLE), Vector2(x, 222))
		var seats: Array = net.players().slice(side * l.size) if solo else net.team(side)
		cards.append([])
		for n in l.size:
			var at := Vector2(x - n * 16, 286 + n * 104)
			if n >= seats.size():
				_empty_seat("OPEN SEAT" if l.fill == "empty" else fills[l.fill], at, Vector2(470, 94), 32)
				continue
			var m: Dictionary = seats[n]
			var card := _player_card(m, at, Vector2(470, 94))
			var name := Ui.label(m.name.to_upper(), 40, Ui.WHITE, Ui.TITLE)
			_put(name, Vector2(34, 2), card)
			var note := "CHOOSING A SHIP" if m.choosing else "%s, %s" % [ShipStats.by_id(m.ship).display_name, Skins.find(m.ship, m.skin).name]
			if m.get("number", 0) > 0 and not m.choosing:
				note += " #%d" % m.number
			var ship_note := Ui.label(note, 27, Ui.ORANGE if m.choosing else Ui.ICE, Ui.STRONG)
			_put(ship_note, Vector2(28, 52), card)
			_tint_on_focus(card, name, Ui.WHITE)
			_tint_on_focus(card, ship_note, Ui.ORANGE if m.choosing else Ui.ICE)
			if m.id == 1:
				var host_note := Ui.label("HOST", 24, Ui.DIM, Ui.STRONG)
				_put(host_note, Vector2(390, 12), card)
				_tint_on_focus(card, host_note, Ui.DIM)
			if card.focus_mode != FOCUS_NONE:
				cards[side].append(card)

	# And who only watches
	_put(Ui.label("SPECTATORS", 30, Ui.ICE, Ui.TITLE), Vector2(785, 704))
	var watchers := net.team(Net.WATCHER)
	cards.append([])
	for n in Net.MAX_WATCHERS:
		var at := Vector2(776 + n * 252, 746)
		if n >= watchers.size():
			_empty_seat("OPEN", at, Vector2(244, 48), 24)
			continue
		var card := _player_card(watchers[n], at, Vector2(244, 48))
		var name := Ui.label(watchers[n].name.to_upper(), 26, Ui.WHITE, Ui.STRONG)
		_put(name, Vector2(20, 5), card)
		_tint_on_focus(card, name, Ui.WHITE)
		if card.focus_mode != FOCUS_NONE:
			cards[2].append(card)

	if chase:
		_put(Ui.label("ONE PILOT FLEES, THE OTHERS HUNT. SHOOT THE RUNNER DOWN AND YOU ARE NEXT. LONGEST TIME ON THE RUN WINS", 24, Ui.ICE, Ui.STRONG), Vector2(768, 804))
	elif brawl:
		_put(Ui.label("SHOOT DOWN ANYONE. WHOEVER IS LOST COMES BACK AFTER A MOMENT, AND A KILL REPAIRS PART OF YOUR HULL", 24, Ui.ICE, Ui.STRONG), Vector2(768, 804))
	elif together:
		_put(Ui.label("ALL PILOTS FLY TOGETHER AND SHARE THE SPARE SHIPS. AIS CAN FILL EMPTY SEATS AS YOUR WINGMEN", 24, Ui.ICE, Ui.STRONG), Vector2(768, 804))
	elif racing:
		_put(Ui.label("SCORE FOR DARING FLYING. CRASH, OR FALL TOO FAR BEHIND %s, AND YOU ARE OUT" % ("THE RACER AHEAD" if solo else "THE OTHERS"), 24, Ui.ICE, Ui.STRONG), Vector2(768, 804))
	var why := net.not_ready()
	var first: Button
	if hosting:
		first = _keyed(_button("START MATCH", Vector2(110, 850), Vector2(400, 84), net.start_match), "start")
	else:
		_put(Ui.label("MATCH IN PROGRESS" if l.playing else "WAITING FOR THE HOST TO START", 34, Ui.ORANGE, Ui.STRONG), Vector2(120, 868))
	if hosting and why:
		first.disabled = true
		first.focus_mode = FOCUS_NONE
		_put(Ui.label(why, 30, Ui.ORANGE, Ui.STRONG), Vector2(120, 942))
	var choices := [["CHANGE SHIP", "ship", func() -> void:
		net.update_me(settings.player(), true)
		choose_ship("lobby")]]
	if not solo and not together and not net.watching():
		choices.append(["SWITCH TEAM", "switch", net.switch_team])
	if not l.playing:
		choices.append(["JOIN THE SQUAD" if net.watching() and together else "JOIN A TEAM" if net.watching() and not solo else "JOIN THE CHASE" if net.watching() and chase else "JOIN THE FIGHT" if net.watching() and brawl else "JOIN THE RACE" if net.watching() else "SPECTATE", "watch", net.watch.bind(not net.watching())])
	choices.append(["LEAVE", "leave", _ask_leave])
	var actions: Array[Button] = []
	for i in choices.size():
		actions.append(_keyed(_button(choices[i][0], Vector2(750 + i * 268, 850), Vector2(258, 84), choices[i][2], 36), choices[i][1]))
	var ship := actions[0]
	if first and why == "":
		actions.push_front(first)
	_join_groups(options, cards, actions)
	_footer([["accept", "SELECT"], ["tab", "SETTINGS / PLAYERS / BUTTONS" if options else "PLAYERS / BUTTONS"], ["back", "LEAVE"]])
	var again := _find_key(had if had else _back_to)
	_back_to = ""
	_focus(again if again else first if first and why == "" else _find_key("size") if hosting and not l.playing else ship)


## A player in the lobby. The host can press everyone's card, and others their own.
func _player_card(m: Dictionary, at: Vector2, extent: Vector2) -> Button:
	var card := _keyed(_button("", at, extent, func() -> void:
		_chosen = m.id
		show_player()), "player %d" % m.id)
	var mine: bool = m.id == net.my_id
	for state: String in ["normal", "hover", "disabled"]:
		card.add_theme_stylebox_override(state, Ui.box(Ui.PANEL_LIGHT, Ui.SLANT, Ui.ORANGE, 3 if mine else 0))
	if net.lobby.playing or not (mine or net.is_host()):
		card.disabled = true
		card.focus_mode = FOCUS_NONE
	return card


func _empty_seat(text: String, at: Vector2, extent: Vector2, font_size: int) -> void:
	var seat := Panel.new()
	seat.mouse_filter = MOUSE_FILTER_IGNORE
	seat.size = extent
	seat.add_theme_stylebox_override("panel", Ui.box(Color(Ui.PANEL, 0.35)))
	_put(seat, at)
	_put(Ui.label(text, font_size, Color(Ui.DIM, 0.8), Ui.STRONG), Vector2(24, (extent.y - font_size * 1.3) * 0.5), seat)


## What can be done with the player whose card was pressed.
func show_player() -> void:
	var found: Array = net.lobby.get("members", []).filter(func(m: Dictionary) -> bool: return m.id == _chosen)
	if found.is_empty() or net.lobby.playing: # gone meanwhile
		show_lobby()
		return
	var had := _focused_key() if page == "player" else ""
	var m: Dictionary = found[0]
	var mine: bool = m.id == net.my_id
	var solo := Net.alone(net.lobby.mode)
	var chase: bool = net.lobby.mode == "chase"
	_back_to = "player %d" % m.id
	_open("player", true, show_lobby)
	_heading(m.name.to_upper(), "THIS IS YOU" if mine else "WHAT SHOULD HAPPEN WITH THIS PLAYER?")
	var rows: Array[Button] = []
	var add := func(text: String, key: String, action: Callable, why := "") -> void:
		var i := rows.size()
		var b := _keyed(_button(text, Vector2(110 - i * 15, 270 + i * 96), Vector2(560, 84), func() -> void:
			action.call()
			show_lobby()), key)
		if why:
			b.disabled = true
			b.focus_mode = FOCUS_NONE
			_put(Ui.label(why, 28, Ui.ORANGE, Ui.STRONG), Vector2(700 - i * 15, 292 + i * 96))
		else:
			rows.append(b)
	# Hosts move anyone, others ask for themselves
	var to := func(side: int) -> Callable:
		return net.move.bind(m.id, side) if net.is_host() else net.watch.bind(side == Net.WATCHER) if side == Net.WATCHER or m.team == Net.WATCHER else net.switch_team
	if m.team == Net.WATCHER:
		var side := 0 if Net.squad(net.lobby.mode) or net.team(0).size() <= net.team(1).size() else 1
		add.call("LET THEM PLAY" if (solo or Net.squad(net.lobby.mode)) and not mine else "JOIN THE SQUAD" if Net.squad(net.lobby.mode) and mine else "JOIN THE CHASE" if chase else "JOIN THE FIGHT" if net.lobby.mode == "brawl" else "JOIN THE RACE" if solo else "MOVE TO A TEAM" if not mine else "JOIN A TEAM", "seat", to.call(side), "" if net.team(side).size() < net.lobby.size else "NO SEAT IS FREE")
	else:
		if not solo and not Net.squad(net.lobby.mode):
			var room: bool = net.team(1 - m.team).size() < net.lobby.size or net.is_host() and net.lobby.size == 1
			add.call("SWITCH TEAM", "side", to.call(1 - m.team), "" if room else "THE OTHER TEAM IS FULL")
		add.call("SPECTATE" if mine else "MOVE TO SPECTATORS", "watch", to.call(Net.WATCHER), "" if net.team(Net.WATCHER).size() < Net.MAX_WATCHERS else "NO SPECTATOR SLOT IS FREE")
	if net.is_host() and not mine:
		add.call("KICK", "kick", net.kick.bind(m.id))
	add.call("BACK", "back", func() -> void: pass)
	_chain(rows)
	_footer([["accept", "SELECT"], ["back", "BACK"]])
	var again := _find_key(had)
	_focus(again if again else rows[0])


## Three groups: the settings above each other on the left, the players' cards on the
## right and the buttons below. Up and down lead from one to the next, and the shoulder
## buttons jump between them, each time back to where that group was left.
func _join_groups(options: Array[Button], cards: Array[Array], actions: Array[Button]) -> void:
	_chain_across(actions)
	for b in options:
		b.focus_entered.connect(func() -> void: _last_row = b.get_meta("key"))
	for b in actions:
		b.focus_entered.connect(func() -> void: _last_button = b.get_meta("key"))
	var players: Array[Button] = []
	for group in cards:
		players.append_array(group)
	for b in players:
		b.focus_entered.connect(func() -> void: _last_card = b.get_meta("key"))
	var beneath: Button = actions[0] if actions.size() < 2 or actions[0].get_meta("key") != "start" else actions[1]
	if options:
		_chain(options)
		options[0].focus_neighbor_top = actions[0].get_path()
		options[-1].focus_neighbor_bottom = actions[0].get_path()
	for b in actions: # start stands under the settings, the others under the cards
		var over: Button = options[-1] if options and (b.get_meta("key") == "start" or players.is_empty()) else players[-1] if players else null
		var top: Button = options[0] if options else players[0] if players else null
		if over:
			b.focus_neighbor_top = over.get_path()
			b.focus_neighbor_bottom = top.get_path()
	for side in 2:
		var column := cards[side]
		var across: Array = cards[1 - side]
		for i in column.size():
			var b: Button = column[i]
			b.focus_neighbor_top = (column[i - 1] if i > 0 else beneath).get_path()
			b.focus_neighbor_bottom = (column[i + 1] if i + 1 < column.size() else cards[2][0] if cards[2] else beneath).get_path()
			var next: Button = across[mini(i, across.size() - 1)] if across else null
			var edge: Button = options[0] if options else b
			b.focus_neighbor_right = (next if next and side == 0 else b).get_path()
			b.focus_neighbor_left = (next if next and side == 1 else edge).get_path()
	for i in cards[2].size():
		var b: Button = cards[2][i]
		var above: Array = cards[0] if cards[0] and (i < 2 or cards[1].is_empty()) else cards[1]
		b.focus_neighbor_top = (above[-1] if above else beneath).get_path()
		b.focus_neighbor_bottom = beneath.get_path()
		b.focus_neighbor_left = (cards[2][i - 1] if i > 0 else options[-1] if options else b).get_path()
		b.focus_neighbor_right = (cards[2][i + 1] if i + 1 < cards[2].size() else b).get_path()
	var groups := [[options, "_last_row"], [players, "_last_card"], [actions, "_last_button"]].filter(func(g: Array) -> bool: return not g[0].is_empty())
	_shoulders = func(way: int) -> void:
		var now := 0
		for i in groups.size():
			if get_viewport().gui_get_focus_owner() in groups[i][0]:
				now = i
		var goal: Array = groups[posmod(now + way, groups.size())]
		var last := _find_key(get(goal[1]))
		(last if last in goal[0] else goal[0][0]).grab_focus()


static func _place_title(l: Dictionary) -> String:
	return "THE CARRIER" if Net.squad(l.mode) else Planets.title(l.map) if Net.racing(l.mode) else Maps.title(l.map)


## How the mission goes, step by step.
func _brief(at: Vector2, size: int) -> void:
	var lines := ["ITS BUBBLE STOPS EVERY SHOT. FLY INSIDE.", "DESTROY THE 6 GLOWING GENERATORS.", "THEN TEAR THE HULL APART.", "ONE RAILGUN HIT KILLS. DODGE, OR HIDE BEHIND WRECKS."]
	for i in lines.size():
		var y := i * size * 1.42
		_put(Ui.label("%d" % (i + 1) if i < 3 else "!", size, Ui.ORANGE if i < 3 else Ui.RED, Ui.TITLE), at + Vector2(-y * Ui.SLANT, y - size * 0.1))
		_put(Ui.label(lines[i], size, Ui.WHITE, Ui.STRONG), at + Vector2(size * 1.2 - y * Ui.SLANT, y))


## Shows for a moment that it worked, and then the code again.
func _copy_code(code: String) -> void:
	if code == "" or _copied == code:
		return
	DisplayServer.clipboard_set(code)
	_copied = code
	_redraw.call_deferred(["lobby"], show_lobby)
	await get_tree().create_timer(1.5).timeout
	_copied = ""
	_redraw(["lobby"], show_lobby)


func _set_password() -> void:
	_ask("LOBBY PASSWORD", "LEAVE IT EMPTY TO LET ANYONE IN", "", show_lobby, func(text: String) -> void:
		net.set_password(text)
		show_lobby(), 24, true)


func _ask_leave() -> void:
	if net.is_host() and net.lobby.members.size() > 1:
		_open("leaving", true, show_lobby)
		_heading("CLOSE THE LOBBY?", "EVERYONE IN IT WILL BE SENT OUT")
		var stay := _button("KEEP IT OPEN", Vector2(110, 300), Vector2(420, 84), show_lobby)
		_button("CLOSE LOBBY", Vector2(94, 400), Vector2(420, 72), _leave_lobby)
		_focus(stay)
	else:
		_leave_lobby()


func _leave_lobby() -> void:
	net.leave()
	show_lobbies()
