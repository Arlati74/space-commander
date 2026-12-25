class_name OnlineMenu
extends MenuBase
## The multiplayer pages: finding a lobby, typing names and passwords, and the
## lobby itself, which its host sets up.

const MATCH_WINS: Array[int] = [1, 2, 3, 4, 5, 7]

var net: Net
var _joining := {} ## name of the lobby being entered, and its address and port, or its code
var _last_row := "" ## in the lobby: the setting last highlighted, and the button below
var _last_button := ""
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
		var state := "OTHER GAME VERSION" if not same else "IN A MATCH" if l.playing else "FULL" if l.players >= l.size * 2 else ""
		for part: Array in [[l.name.to_upper(), 40, 28, Ui.WHITE], ["SOLO" if l.mode == "solo" else "%dV%d" % [l.size, l.size], 36, 560, Ui.ICE], [_place_title(l), 30, 650, Ui.ICE],
				["%d / %d" % [l.players, l.size * 2], 36, 860, Ui.WHITE], ["PASSWORD" if l.locked else "OPEN", 30, 960, Ui.ORANGE if l.locked else Ui.ICE]]:
			var text := Ui.label(part[0], part[1], part[3], Ui.STRONG)
			_put(text, Vector2(part[2], 46 - part[1] * 0.62), b)
			_tint_on_focus(b, text, part[3])
		if l.has("code"):
			var far := Ui.label("ONLINE", 20, Hud.FRIEND, Ui.STRONG)
			_put(far, Vector2(28, 62), b)
			_tint_on_focus(b, far, Hud.FRIEND)
		if Net.racing(l.mode):
			var what := Ui.label("LOW FLYING RACE", 20, Ui.ORANGE, Ui.STRONG)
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
	var solo: bool = l.mode == "solo"
	picture.texture = Planets.picture(l.map, settings.realistic) if racing else Maps.picture(l.map, settings.realistic)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter = MOUSE_FILTER_IGNORE
	var step := func(all: Array, now: Variant, way: int) -> Variant: return all[posmod(all.find(now) + way, all.size())]
	var maps: Array[String] = [Planets.RANDOM if racing else "random"]
	maps.append_array(Planets.IDS if racing else Maps.IDS)
	var fills := {"empty": "LEFT EMPTY", "cadet": "CADET AI", "rookie": "ROOKIE AI", "pilot": "PILOT AI", "ace": "ACE AI"}
	var rows := [
		["mode", "MODE", {"duel": "DUEL", "race": "TEAM RACE", "solo": "FREE FOR ALL RACE"}[l.mode], func(w: int) -> void: net.configure("mode", step.call(Net.MODES, l.mode, w))],
		["size", "RACERS" if solo else "TEAMS", "%d" % (l.size * 2) if solo else "%dV%d" % [l.size, l.size], func(w: int) -> void: net.configure("size", step.call([1, 2, 3, 4], l.size, w))],
		["map", "PLANET" if racing else "MAP", _place_title(l), func(w: int) -> void: net.configure("map", step.call(maps, l.map, w))],
		["wins", "ROUNDS TO WIN", "%d" % l.wins, func(w: int) -> void: net.configure("wins", step.call(MATCH_WINS, l.wins, w))],
		["fill", "EMPTY SEATS", fills[l.fill], func(w: int) -> void: net.configure("fill", step.call(Net.FILLS, l.fill, w))],
		["password", "PASSWORD", "SET" if l.locked else "NONE", func(_w: int) -> void: _set_password.call_deferred()],
	]
	if racing:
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
	for side in 2:
		var x := 850.0 + side * 500.0
		var color := Hud.FRIEND if net.me().get("team") == side else Ui.RED
		if not solo:
			_put(Ui.label("YOUR TEAM" if net.me().get("team") == side else "ENEMY TEAM", 44, color, Ui.TITLE), Vector2(x, 222))
		elif side == 0:
			_put(Ui.label("EVERYONE FOR THEMSELVES", 44, Ui.ORANGE, Ui.TITLE), Vector2(x, 222))
		var seats: Array = l.members.slice(side * l.size) if solo else net.team(side)
		for n in l.size:
			var card := Panel.new()
			card.mouse_filter = MOUSE_FILTER_IGNORE
			card.size = Vector2(470, 104)
			_put(card, Vector2(x - n * 17, 290 + n * 116))
			if n >= seats.size():
				card.add_theme_stylebox_override("panel", Ui.box(Color(Ui.PANEL, 0.35)))
				_put(Ui.label("OPEN SEAT" if l.fill == "empty" else fills[l.fill], 32, Color(Ui.DIM, 0.8), Ui.STRONG), Vector2(34, 30), card)
				continue
			var m: Dictionary = seats[n]
			card.add_theme_stylebox_override("panel", Ui.box(Ui.PANEL_LIGHT, Ui.SLANT, Ui.ORANGE, 3 if m.id == net.my_id else 0))
			_put(Ui.label(m.name.to_upper(), 40, Ui.WHITE, Ui.TITLE), Vector2(34, 6), card)
			var note := "CHOOSING A SHIP" if m.choosing else "%s, %s" % [ShipStats.by_id(m.ship).display_name, Skins.find(m.ship, m.skin).name]
			if m.get("number", 0) > 0 and not m.choosing:
				note += " #%d" % m.number
			_put(Ui.label(note, 27, Ui.ORANGE if m.choosing else Ui.ICE, Ui.STRONG), Vector2(28, 58), card)
			if m.id == 1:
				_put(Ui.label("HOST", 24, Ui.DIM, Ui.STRONG), Vector2(390, 14), card)

	if racing:
		_put(Ui.label("SCORE FOR DARING FLYING. CRASH, OR FALL TOO FAR BEHIND %s, AND YOU ARE OUT" % ("THE RACER AHEAD" if solo else "THE OTHERS"), 26, Ui.ICE, Ui.STRONG), Vector2(850, 780))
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
	var ship := _keyed(_button("CHANGE SHIP", Vector2(850, 850), Vector2(330, 84), func() -> void:
		net.update_me(settings.player(), true)
		choose_ship("lobby")), "ship")
	var actions: Array[Button] = [ship]
	if not solo:
		actions.append(_keyed(_button("SWITCH TEAM", Vector2(1195, 850), Vector2(330, 84), net.switch_team), "switch"))
	actions.append(_keyed(_button("LEAVE", Vector2(1195 if solo else 1540, 850), Vector2(270, 84), _ask_leave), "leave"))
	if first and why == "":
		actions.push_front(first)
	_join_groups(options, actions)
	_footer([["accept", "SELECT"], ["tab", "SETTINGS / BUTTONS"], ["back", "LEAVE"]] if options else [["accept", "SELECT"], ["back", "LEAVE"]])
	var again := _find_key(had)
	_focus(again if again else first if first and why == "" else _find_key("size") if hosting and not l.playing else ship)


## The settings stand above each other and the buttons side by side below them. Up and
## down go round through both, and the shoulder buttons jump from one to the other, back
## to where it was left.
func _join_groups(options: Array[Button], actions: Array[Button]) -> void:
	_chain_across(actions)
	for b in options:
		b.focus_entered.connect(func() -> void: _last_row = b.get_meta("key"))
	for b in actions:
		b.focus_entered.connect(func() -> void: _last_button = b.get_meta("key"))
	if options.is_empty():
		return
	_chain(options)
	options[0].focus_neighbor_top = actions[0].get_path()
	options[-1].focus_neighbor_bottom = actions[0].get_path()
	for b in actions:
		b.focus_neighbor_top = options[-1].get_path()
		b.focus_neighbor_bottom = options[0].get_path()
	_shoulders = func(_way: int) -> void:
		var below := get_viewport().gui_get_focus_owner() in actions
		var last := _find_key(_last_row if below else _last_button)
		(last if last else options[0] if below else actions[0]).grab_focus()


static func _place_title(l: Dictionary) -> String:
	return Planets.title(l.map) if Net.racing(l.mode) else Maps.title(l.map)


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
