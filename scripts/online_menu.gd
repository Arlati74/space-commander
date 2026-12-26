class_name OnlineMenu
extends MenuBase
## The multiplayer pages: finding a lobby, typing names and passwords, and the
## lobby itself, which its host sets up.

signal squad(seats: Array) ## who stands in the hangar, see Stage.show_squad

const MATCH_WINS: Array[int] = [1, 2, 3, 4, 5, 7]

var net: Net
var _joining := {} ## name of the lobby being entered, and its address and port, or its code
var _left_at := {} ## in the lobby: area -> what was highlighted there last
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


func show_play() -> void:
	pass


func choose_ship(_purpose: String) -> void:
	pass


func _play_page(_mode: String, _id: String, _again_too: Callable, _note: String) -> void:
	pass


# Typing ------------------------------------------------------------------------------

## One line of text, from the keyboard or picked key by key with a controller. `done` gets it; empty text only if `optional`.
func _ask(title: String, note: String, value: String, back: Callable, done: Callable, longest := 16, optional := false, secret := false) -> void:
	_open("ask", Callable(), back)
	_heading(title, note)
	var line := LineEdit.new()
	line.text = value
	line.max_length = longest
	line.secret = secret
	line.size = Vector2(832, 84)
	line.context_menu_enabled = false
	line.select_all_on_focus = true
	line.add_theme_font_override("font", Look.BOLD)
	line.add_theme_font_size_override("font_size", 42)
	line.add_theme_color_override("font_color", Look.TEXT)
	line.add_theme_color_override("caret_color", Look.ORANGE)
	line.add_theme_stylebox_override("normal", Look.plate(Look.LIGHT))
	line.add_theme_stylebox_override("focus", Look.plate(Color.TRANSPARENT, 6, Look.ORANGE, 3))
	_put(line, Vector2(M, 250))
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
	_put(keys, Vector2(M, 354))
	keys.build(_wire)
	keys.done.connect(finish)
	var ok := _main_button("OK", Vector2(M, 0), Vector2(300, 78), finish, 40)
	var below: Array[Button] = [ok]
	if back.is_valid():
		below.append(_button("Back", Vector2(M + 316, 0), Vector2(240, 78), back))
	_chain_across(below)
	keys.join(below)
	var pane := _pane(Rect2(M - 28, 222, 888, 100))
	var suit := func() -> void: # the device in use
		var pad := controls.using_pad
		keys.visible = pad
		for b in below:
			b.position.y = 354.0 + keys.size.y + 16.0 if pad else 354.0
		pane.size.y = ok.position.y + ok.size.y + 28.0 - pane.position.y
		pane.material.set_shader_parameter("extent", pane.size)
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
	_footer([["accept", "Select"], ["erase", "Delete"], ["done", "OK"]] + ([["back", "Back"]] if back.is_valid() else []))
	suit.call()
	_quiet = false


## Asks for the pilot's name, then goes on to `next`.
func show_name(next: Callable) -> void:
	var first := settings.username == ""
	_ask("What should we call you?" if first else "Pilot name", "Other players see this name. You can change it later in settings" if first else "Other players see this name",
		"Pilot %d" % randi_range(100, 999) if first else settings.username, Callable() if first else next, func(text: String) -> void:
			settings.username = text
			settings.save_file()
			next.call())


# Finding a lobby ------------------------------------------------------------------------

func show_lobbies(problem := "") -> void:
	var had := _focused_key() if page == "lobbies" else ""
	_play_page("online", "lobbies", show_lobbies.bind(problem), "Open lobbies and those on your network show up here" if Internet.available() else "Lobbies on your network show up here")
	net.search(true)
	const TOP := 240.0
	var left: Array[Button] = [_keyed(_main_button("Create lobby", Vector2(M, TOP), Vector2(420, 100), create_lobby, 44), "create")]
	var others := [["Join with code", "code", _ask_code]] if Internet.available() else []
	others.append(["Join by address", "address", _ask_address])
	for i in others.size():
		left.append(_keyed(_button(others[i][0], Vector2(M, TOP + 116 + i * 80), Vector2(420, 68), others[i][2]), others[i][1]))
	if problem != "":
		_lines(Look.sentence(problem), Vector2(M, TOP + 130 + others.size() * 80), 420, 28, Look.BAD)
	var x := M + 480
	var wide := W - M - x
	const ROW := 84.0
	var found := net.all_found()
	var right: Array[Button] = []
	var lines := clampi(found.size(), 1, floori((H - TOP - 130) / ROW))
	_pane(Rect2(x - 28, TOP - 28, wide + 56, lines * ROW + 48))
	if found.is_empty():
		_say("Looking for lobbies...", Vector2(x + 20, TOP + 16), 30, Look.MUTE)
	for i in mini(found.size(), lines):
		var l: Dictionary = found[i]
		var same: bool = l.v == Net.VERSION
		var b := _keyed(_button("", Vector2(x, TOP + i * ROW), Vector2(wide, ROW - 8), func() -> void: _enter(l)), "lobby %d" % l.uid)
		var state := "Other game version" if not same else "In a match" if l.playing else "Full, you can watch" if l.players >= Net.seats(l) else "Password" if l.locked else "Open"
		for part: Array in [[l.name, 30, 20.0, Look.TEXT, Look.BOLD, 0], [mode_name(l), 26, wide * 0.36, Look.MUTE, Look.BODY, 0], [Look.nice(_place_title(l)), 26, wide * 0.56, Look.MUTE, Look.BODY, 0],
				["%d of %d" % [l.players, Net.seats(l)], 26, wide * 0.80, Look.TEXT, Look.BOLD, 2], [state, 24, wide - 20.0, Look.MUTE if same else Look.BAD, Look.BODY, 2]]:
			_tint_on_focus(b, _say(part[0], Vector2(part[2], 36 - part[1] * 0.62), part[1], part[3], part[4], part[5], b), part[3])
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
			b.focus_neighbor_left = left[0].get_path()
	if Internet.available():
		_shortcuts.x = _ask_code
	_footer([["accept", "Select"]] + ([["x", "Join with code"]] if Internet.available() else []) + [["back", "Back"]])
	var again := _find_key(had)
	_focus(again if again else left[0])


## Such as "Duel, 2 against 2".
static func mode_name(l: Dictionary) -> String:
	var name: String = {"duel": "Duel", "brawl": "Free for all", "race": "Team race", "solo": "Solo race", "chase": "Chase", "mission": "Mission"}[l.mode]
	return name if Net.alone(l.mode) or Net.squad(l.mode) else "%s %dv%d" % [name, l.size, l.size]


func create_lobby() -> void:
	net.search(false)
	_left_at.clear()
	if net.host(settings.player()):
		show_lobby()
	else:
		show_lobbies("Could not open a lobby. Is the game already hosting four?")


## A code copied from a chat is filled in already.
func _ask_code() -> void:
	_ask("Join with code", "The host sees the code in their lobby. It works from anywhere", Internet.read_code(DisplayServer.clipboard_get().left(20)), show_lobbies, func(text: String) -> void:
		var code := Internet.read_code(text)
		if code == "":
			show_lobbies("That is not a code. It has 6 letters and digits")
			return
		_enter({"code": code, "name": code, "locked": false}), 12)


func _ask_address() -> void:
	_ask("Join by address", "The host sees this number in their lobby", "", show_lobbies, func(text: String) -> void:
		var parts := text.split(":")
		var port := int(parts[1]) if parts.size() == 2 and parts[1].is_valid_int() else Net.GAME_PORTS[0]
		if not parts[0].is_valid_ip_address() or port < 1 or port > 65535:
			show_lobbies("That is not an address. It looks like 192.168.1.20")
			return
		_enter({"ip": parts[0], "port": port, "name": text, "locked": false}), 24)


func _enter(l: Dictionary) -> void:
	_joining = l
	if l.locked:
		_ask_password("")
	else:
		_join("")


func _ask_password(problem: String) -> void:
	_ask("Password", problem if problem else "This lobby is locked: " + _joining.name, "", show_lobbies, _join, 24, false, true)


func _join(password: String) -> void:
	_joining.tried = password != ""
	_open("joining", Callable(), func() -> void: net.leave(); show_lobbies())
	_heading("Joining...", _joining.name)
	_focus(_button("Cancel", Vector2(M, 230), Vector2(300, 78), func() -> void: _back.call()))
	if _joining.has("code"):
		net.join_code(_joining.code, settings.player(), password)
	else:
		net.join(_joining.ip, _joining.port, settings.player(), password)


func _refused(reason: String) -> void:
	if page != "joining":
		return
	if reason == "password":
		_ask_password("That password did not work" if _joining.tried else "")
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
	_open("lobby", show_lobby, _ask_leave)
	var racing := Net.racing(l.mode)
	var solo := Net.alone(l.mode)
	var together := Net.squad(l.mode)
	var tight := H < 1180.0
	var row_tall := 56.0 if tight else 74.0
	var sheet := Rect2(M - 28, 0, W - 2 * M + 56, 4 * (row_tall + 8) + 28)
	sheet.position.y = H - 104 - sheet.size.y
	var plate_tall := 92.0 if tight else 104.0
	var plates := sheet.position.y - 16 - plate_tall

	_heading(l.name)
	_say(_rules(l), Vector2(M + 2, 144), 26, Look.MUTE)
	_show_code(l, hosting)
	var watchers := _show_watchers()
	if together:
		_pane(Rect2(M - 28, 232, 700, 178))
		_brief(l.map, Vector2(M, 246), 25)
	var players := _show_seats(plates, plate_tall)
	_pane(sheet)
	var inner := sheet.grow(-18)

	# Every setting, in plain sight; only the host can change them
	_picture(Planets.picture(l.map, settings.realistic) if racing else Maps.picture(l.map, settings.realistic), Rect2(inner.position, Vector2(inner.size.x * 0.25, inner.size.y)))
	var options: Array[Button] = []
	var x := inner.position.x + inner.size.x * 0.25 + 16
	var wide := (inner.size.x * 0.75 - 340 - 16 - 16 - 12) * 0.5
	var rows := _lobby_rows(l)
	for i in rows.size():
		var row := OptionRow.new(rows[i][1], func() -> String: return rows[i][2])
		row.stepped.connect(rows[i][3])
		if not hosting or l.playing:
			row.disabled = true
			row.focus_mode = FOCUS_NONE
		else:
			options.append(row)
		_add_row(row, Vector2(x + (i / 4) * (wide + 12), inner.position.y + (i % 4) * (row_tall + 8)), wide, row_tall)
		_keyed(row, rows[i][0])

	# What to do
	x = inner.end.x - 340
	var why := net.not_ready()
	var actions: Array[Button] = []
	var tall := inner.size.y - 3 * (row_tall + 8) + 0.0
	if hosting:
		var start := _keyed(_main_button("Start match" if why == "" else Look.sentence(why), Vector2(x, inner.position.y), Vector2(340, tall), net.start_match, 44 if why == "" else 28), "start")
		if why:
			start.disabled = true
			start.focus_mode = FOCUS_NONE
		else:
			actions.append(start)
			_shortcuts.menu = net.start_match
	else:
		_lines("The match is on" if l.playing else "Waiting for the host to start", inner.position + Vector2(x - inner.position.x + 4, tall * 0.5 - 18), 336, 26, Look.MUTE)
	_shortcuts.y = func() -> void:
		net.update_me(settings.player(), true)
		choose_ship("lobby")
	var choices := [["Change ship", "ship", _shortcuts.y]]
	if not solo and not together and not net.watching():
		choices.append(["Switch team", "switch", net.switch_team])
	if not l.playing:
		choices.append(["Join in" if net.watching() else "Spectate", "watch", net.watch.bind(not net.watching())])
	var y := inner.position.y + tall + 8
	for c: Array in choices:
		var b := _keyed(_button(c[0], Vector2(x, y), Vector2(340, row_tall), c[2], 27, Look.LIGHT), c[1])
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		actions.append(b)
		y += row_tall + 8
	_join_groups(options, players, watchers, actions)
	var hints := [["accept", "Select"], ["tab", "Move across"]]
	if options:
		var mode: OptionRow = options[0]
		mode.keys = TabStrip.sides.bind(controls, true)
		_triggers = mode.step
	if _shortcuts.has("menu"):
		hints.append(["menu", "Start"])
	hints.append(["y", "Change ship"])
	if _shortcuts.has("x"):
		hints.append(["x", "Copy the code"])
	_footer(hints + [["back", "Leave"]])
	var again := _find_key(had if had else _back_to)
	_back_to = ""
	_focus(again if again else _find_key("start") if hosting and why == "" else options[0] if options else actions[0])


## The settings of a lobby: id, name, value, and what a step to either side does.
func _lobby_rows(l: Dictionary) -> Array:
	var step := func(all: Array, now: Variant, way: int) -> Variant: return all[posmod(all.find(now) + way, all.size())]
	var racing := Net.racing(l.mode)
	var maps: Array[String] = [Planets.RANDOM if racing else "random"]
	maps.append_array(Planets.IDS if racing else Maps.IDS)
	var set_to := func(key: String, all: Array) -> Callable:
		return func(way: int) -> void: net.configure(key, step.call(all, l[key], way))
	var rows := [
		["mode", "Mode", {"duel": "Duel", "brawl": "Free for all", "race": "Team race", "solo": "Solo race", "chase": "Chase", "mission": "Mission"}[l.mode], set_to.call("mode", net.modes())],
		["size", "Pilots" if Net.alone(l.mode) or Net.squad(l.mode) else "Teams", "%d" % Net.seats(l) if Net.alone(l.mode) or Net.squad(l.mode) else "%d vs %d" % [l.size, l.size], set_to.call("size", [1, 2, 3, 4])]]
	if Net.squad(l.mode):
		rows.append(["map", "Mission", Look.nice(_place_title(l)), set_to.call("map", Missions.IDS)])
		rows.append(["level", "Difficulty", Look.nice(Missions.levels(l.map)[l.level].name), set_to.call("level", Mission.LEVELS)])
	else:
		rows.append(["map", "Planet" if racing else "Map", Look.nice(_place_title(l)), set_to.call("map", maps)])
	match l.mode:
		"chase": rows.append(["minutes", "Length", "%d minutes" % l.minutes, set_to.call("minutes", Chase.MINUTES)]) # one round, by the clock
		"brawl": rows.append(["kills", "Kills to win", "%d" % l.kills, set_to.call("kills", Brawl.GOALS)]) # one round as well
		"mission": pass
		_: rows.append(["wins", "Rounds to win", "%d" % l.wins, set_to.call("wins", MATCH_WINS)])
	if racing and l.mode != "chase":
		rows.append(["gap", "Out when behind by", "%d" % l.gap, set_to.call("gap", Race.GAPS)])
	rows.append(["fill", "Empty seats", fill_name(l.fill), set_to.call("fill", Net.FILLS)])
	if Internet.available():
		var open: bool = l.get("open") == true
		rows.append(["open", "Who can join", "Anyone" if open else "With the code", func(_w: int) -> void: net.configure("open", not open)])
	rows.append(["password", "Password", "Set" if l.locked else "None", func(_w: int) -> void: _set_password.call_deferred()])
	return rows


static func fill_name(fill: String) -> String:
	return "Left empty" if fill == "empty" else fill.capitalize() + " AI"


static func _rules(l: Dictionary) -> String:
	match l.mode:
		"chase": return "One pilot flees, the others hunt. Shoot the runner down and you are next. Longest time on the run wins"
		"brawl": return "Shoot down anyone. Whoever is lost comes back after a moment, and a kill repairs part of your hull"
		"mission": return "Everyone flies together and shares the spare ships. AIs can fill empty seats as your wingmen"
		"race": return "Score for daring flying. Crash, or fall too far behind the others, and you are out"
		"solo": return "Score for daring flying. Crash, or fall too far behind the racer ahead, and you are out"
	return "Two teams. Shoot down the other one to win the round"


## The code friends join with, as large as it can be, and the address for the same network.
func _show_code(l: Dictionary, hosting: bool) -> void:
	var y := 34.0
	if Internet.available():
		var code: String = l.code if l.get("code") is String else ""
		var shown := "Copied" if code != "" and code == _copied else code if code else "One moment..." if net.internet.trying or not hosting else "No connection"
		_say("Join code", Vector2(W - M, y), 26, Look.MUTE, Look.BODY, 2)
		_say(shown, Vector2(W - M, y + 24), 76 if code else 40, Look.TEXT, Look.HEAD, 2)
		y = 144
		if code:
			_shortcuts.x = _copy_code.bind(code)
	if hosting:
		_say("On your network:  %s%s" % [Net.address(), "" if l.port == Net.GAME_PORTS[0] else ":%d" % l.port], Vector2(W - M, y), 26, Look.MUTE, Look.BODY, 2)


## Those who only watch, in a line under the title. Returns the ones that can be pressed.
func _show_watchers() -> Array[Button]:
	var out: Array[Button] = []
	var watchers := net.team(Net.WATCHER)
	var free := Net.MAX_WATCHERS - watchers.size()
	var x := M + 2
	const Y := 192.0
	if watchers:
		x += _say("Watching", Vector2(x, Y), 26, Look.MUTE).get_minimum_size().x + 16
	for m: Dictionary in watchers:
		var wide := Look.BOLD.get_string_size(m.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x + 32
		var b := _player_card(m, Rect2(x, Y - 6, wide, 46))
		b.text = m.name
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_font_size_override("font_size", 26)
		b.add_theme_color_override("font_disabled_color", Look.TEXT)
		for state: String in ["normal", "hover", "disabled"]:
			b.add_theme_stylebox_override(state, Look.plate(Look.PLATE, 6, Look.TEXT, 2 if m.id == net.my_id else 0, 8))
		if b.focus_mode != FOCUS_NONE:
			out.append(b)
		x += wide + 10
	_say(("%d more can watch" if watchers else "%d can watch") % free if free else "Nobody else can watch", Vector2(x + (6 if watchers else 0), Y), 26, Look.FAINT)
	return out


## Everyone's name under their ship. Returns the ones that can be pressed.
func _show_seats(y: float, tall: float) -> Array[Button]:
	var l := net.lobby
	var out: Array[Button] = []
	var solo := Net.alone(l.mode)
	var together := Net.squad(l.mode)
	var count := Net.seats(l)
	const GAP := 14.0
	var middle := 0.0 if solo or together else 64.0
	var wide := minf((W - 2 * M + 56 - middle - GAP * (count - 1)) / count, 398.0)
	var left := (W - wide * count - GAP * (count - 1) - middle) * 0.5
	var ships := []
	var everyone: Array = net.players()
	for n in count:
		var side: int = 0 if solo or together else n / l.size
		var seats: Array = everyone if solo else net.team(side)
		var at: int = n if solo or together else n % l.size
		var ours: bool = together or not solo and (net.me().get("team") == side or side == 0 and net.watching())
		var color := Look.MUTE if solo else Look.GOOD if ours else Look.BAD
		var place := Rect2(left + n * (wide + GAP) + side * middle, y, wide, tall)
		if at == 0 and (n == 0 or not solo):
			var title := "Everyone for themselves" if solo else "The squad" if together else "Team %d" % (side + 1) if net.watching() else "Your team" if ours else "Enemy team"
			_say(title, Vector2(place.position.x, y - 44), 28, color if not solo else Look.TEXT, Look.BOLD)
		_pane(place)
		var line := ColorRect.new()
		line.color = color
		line.mouse_filter = MOUSE_FILTER_IGNORE
		line.size = Vector2(wide, 4)
		var room := wide - 40
		if at >= seats.size():
			ships.append({"at": place.get_center().x / W} if l.fill == "empty" else {"at": place.get_center().x / W, "ship": ShipStats.IDS[n % 3], "guns": ["pulse"], "skin": Skins.RIVAL})
			var empty: bool = l.fill == "empty"
			_fit(_say("Open seat" if empty else fill_name(l.fill), place.position + Vector2(20, tall * 0.5 - (20 if empty else 36)), 30, Look.FAINT if empty else Look.MUTE, Look.BOLD), room)
			if not empty:
				_fit(_say("Fills an empty seat", place.position + Vector2(20, tall * 0.5 + 4), 22, Look.FAINT), room)
			_put(line, place.position)
			continue
		var m: Dictionary = seats[at]
		ships.append({"at": place.get_center().x / W, "ship": m.ship, "guns": m.guns, "skin": Skins.look(Skins.find(m.ship, m.skin), m.colors, m.number)})
		var card := _player_card(m, place)
		var name := _say(m.name, Vector2(20, tall * 0.5 - 40), 32, Look.TEXT, Look.BOLD, 0, card)
		var host: bool = m.id == 1
		_fit(name, room - (60 if host and wide > 300 else 0))
		var note := "Choosing a ship" if m.choosing else Look.nice(ShipStats.by_id(m.ship).display_name)
		if not m.choosing and wide > 300:
			note += ", " + Look.nice(Skins.find(m.ship, m.skin).name) + (", number %d" % m.number if m.get("number", 0) > 0 else "")
		if host and wide <= 300:
			note = "Host, " + note.to_lower() if m.choosing else "Host, " + note
		var about := _say(note, Vector2(20, tall * 0.5 + 4), 23, Look.MUTE, Look.BODY, 0, card)
		_fit(about, room)
		_tint_on_focus(card, name, Look.TEXT)
		_tint_on_focus(card, about, Look.MUTE)
		if host and wide > 300:
			_tint_on_focus(card, _say("Host", Vector2(wide - 20, tall * 0.5 - 34), 22, Look.MUTE, Look.BODY, 2, card), Look.MUTE)
		_put(line, place.position)
		if card.focus_mode != FOCUS_NONE:
			out.append(card)
	squad.emit(ships)
	return out


## Makes a line of text smaller until it fits.
static func _fit(l: Label, room: float) -> void:
	var tall := l.get_theme_font_size("font_size")
	var wide := l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, tall).x
	if wide > room:
		l.add_theme_font_size_override("font_size", maxi(floori(tall * room / wide), 12))


## A player in the lobby. The host can press everyone's card, and others their own.
func _player_card(m: Dictionary, spot: Rect2) -> Button:
	var card := _keyed(_button("", spot.position, spot.size, func() -> void:
		_chosen = m.id
		show_player()), "player %d" % m.id)
	var mine: bool = m.id == net.my_id
	for state: String in ["normal", "hover", "disabled"]:
		card.add_theme_stylebox_override(state, Look.plate(Look.PLATE, 6, Look.TEXT, 2 if mine else 0))
	if net.lobby.playing or not (mine or net.is_host()):
		card.disabled = true
		card.focus_mode = FOCUS_NONE
	return card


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
	var together := Net.squad(net.lobby.mode)
	_back_to = "player %d" % m.id
	_open("player", show_player, show_lobby, "left")
	_heading(m.name, "This is you" if mine else "What should happen with this player?")
	var rows: Array[Button] = []
	var add := func(text: String, key: String, action: Callable, why := "") -> void:
		var b := _keyed(_button(text if why == "" else "%s.  %s" % [text, why], Vector2(M, 230 + _count_rows() * 80), Vector2(520, 68), func() -> void:
			action.call()
			show_lobby()), key)
		b.set_meta("row", true)
		if why:
			b.disabled = true
			b.focus_mode = FOCUS_NONE
			b.add_theme_font_size_override("font_size", 23)
		else:
			rows.append(b)
	# Hosts move anyone, others ask for themselves
	var to := func(side: int) -> Callable:
		return net.move.bind(m.id, side) if net.is_host() else net.watch.bind(side == Net.WATCHER) if side == Net.WATCHER or m.team == Net.WATCHER else net.switch_team
	if m.team == Net.WATCHER:
		var side := 0 if together or net.team(0).size() <= net.team(1).size() else 1
		add.call("Join in" if mine else "Let them play" if solo or together else "Move to a team", "seat", to.call(side), "" if net.team(side).size() < net.lobby.size else "No seat is free")
	else:
		if not solo and not together:
			var room: bool = net.team(1 - m.team).size() < net.lobby.size or net.is_host() and net.lobby.size == 1
			add.call("Switch team", "side", to.call(1 - m.team), "" if room else "The other team is full")
		add.call("Spectate" if mine else "Move to spectators", "watch", to.call(Net.WATCHER), "" if net.team(Net.WATCHER).size() < Net.MAX_WATCHERS else "No place is free")
	if net.is_host() and not mine:
		add.call("Kick", "kick", net.kick.bind(m.id))
	add.call("Back", "back", func() -> void: pass)
	_pane(Rect2(M - 28, 202, 576, _count_rows() * 80 + 44))
	_chain(rows)
	_footer([["accept", "Select"], ["back", "Back"]])
	var again := _find_key(had)
	_focus(again if again else rows[0])


func _count_rows() -> int:
	return _frame.get_children().filter(func(n: Node) -> bool: return n.has_meta("row")).size()


## The page is a few areas next to and above each other: two columns of settings, the
## buttons, and the players. The bumpers go across them, each time back to where that area was
## left. Up and down stay in a column, and lead to the players from its ends.
func _join_groups(options: Array[Button], players: Array[Button], watchers: Array[Button], actions: Array[Button]) -> void:
	var people: Array[Button] = players + watchers
	var columns: Array = [options.slice(0, 4), options.slice(4), actions].filter(func(c: Array) -> bool: return not c.is_empty())
	var areas := columns + ([people] if people else [])
	for i in areas.size():
		for b: Button in areas[i]:
			b.focus_entered.connect(func() -> void: _left_at[i] = b.get_meta("key"))
	_chain_across(players)
	_chain_across(watchers)
	for column: Array in columns:
		var buttons: Array[Button] = []
		buttons.assign(column)
		_chain(buttons)
		if people:
			buttons[0].focus_neighbor_top = people[0].get_path()
			buttons[-1].focus_neighbor_bottom = people[-1].get_path()
	for b in actions:
		b.focus_neighbor_left = (options[mini(4, options.size() - 1)] if options else players[-1] if players else b).get_path()
		b.focus_neighbor_right = b.get_path()
	var first: Button = columns[0][0]
	for b in players:
		b.focus_neighbor_bottom = first.get_path()
		b.focus_neighbor_top = (watchers[0] if watchers else actions[-1]).get_path()
	for b in watchers:
		b.focus_neighbor_bottom = (players[0] if players else first).get_path()
		b.focus_neighbor_top = actions[-1].get_path()
	_shoulders = func(way: int) -> void:
		var now := 0
		for i in areas.size():
			if get_viewport().gui_get_focus_owner() in areas[i]:
				now = i
		now = posmod(now + way, areas.size())
		var kept := _find_key(_left_at.get(now, ""))
		(kept if kept in areas[now] else areas[now][0]).grab_focus()


static func _place_title(l: Dictionary) -> String:
	return Missions.title(l.map) if Net.squad(l.mode) else Planets.title(l.map) if Net.racing(l.mode) else Maps.title(l.map)


## How a mission goes, step by step.
func _brief(id: String, at: Vector2, tall: int) -> void:
	var lines: Array = Missions.ALL[id].steps.map(Look.sentence)
	for i in lines.size():
		var y := i * tall * 1.5
		_say("%d" % (i + 1) if i < 3 else "!", at + Vector2(0, y), tall, Look.TEXT if i < 3 else Look.BAD, Look.BOLD)
		_say(lines[i], at + Vector2(tall * 1.2, y), tall, Look.TEXT)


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
	_ask("Lobby password", "Leave it empty to let anyone in", "", show_lobby, func(text: String) -> void:
		net.set_password(text)
		show_lobby(), 24, true)


func _ask_leave() -> void:
	if net.is_host() and net.lobby.members.size() > 1:
		_confirm("leaving", "Close the lobby?", "Everyone in it will be sent out", "Keep it open", "Close lobby", show_lobby, _leave_lobby)
	else:
		_leave_lobby()


## A question before something that can't be taken back.
func _confirm(id: String, title: String, note: String, no: String, yes: String, stay: Callable, go: Callable) -> void:
	_open(id, _confirm.bind(id, title, note, no, yes, stay, go), stay, "left")
	_heading(title, note)
	var first := _button(no, Vector2(M, 230), Vector2(420, 78), stay, 32)
	_chain([first, _button(yes, Vector2(M, 322), Vector2(420, 78), go, 32)] as Array[Button])
	_footer([["accept", "Select"], ["back", no]])
	_focus(first)


func _leave_lobby() -> void:
	net.leave()
	show_lobbies()
