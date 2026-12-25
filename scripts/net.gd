class_name Net
extends Node
## Lobbies and matches, on the local network and over the internet. One player
## hosts: their game holds the lobby and runs the match, and everyone else
## connects to it.
##
## Over the internet a lobby is found by its code (see Internet). Its guests then
## come in through a second port, or are relayed; from there on all are alike.
##
## Lobbies are found by asking: a searcher broadcasts a question and every host
## answers. Lobby talk goes as reliable dictionaries, flying as small packets
## that may get lost (see Wire).

signal lobbies_changed
signal lobby_changed
signal refused(reason: String) ## could not get in; "password" asks for one
signal closed(reason: String) ## was in a lobby and no longer is
signal match_started(spec: Dictionary)
signal news(events: Array) ## what happened in the host's match
signal player_left(id: int)
signal pilot_lost(id: int, round_number: int, why: String, points: float, by: int) ## host: a guest's ship is gone, in a race
signal shots_hit(id: int, hits: Variant) ## host: what a guest says they have hit, in a chase

enum Role { NONE, JOINING, GUEST, HOST }

const VERSION := 27 ## raise when older games can no longer play along
const ASK_PORTS: Array[int] = [47801, 47802, 47803, 47804]
const GAME_PORTS: Array[int] = [47820, 47821, 47822, 47823]
const ASK := "SPACE COMMANDER?"
const MAX_TEAM := 4
const MAX_WATCHERS := 4
const WATCHER := -1 ## the team of those who only watch
const MODES: Array[String] = ["duel", "brawl", "race", "solo", "chase", "mission"] ## brawl is a free for all, solo a race of everyone for themselves, and chase a Chase: these three have twice `size` seats. In a mission all are on one side, against AIs
const FILLS: Array[String] = ["empty", "cadet", "rookie", "pilot", "ace"]
const JOIN_SECONDS := 6.0
const CODE_SECONDS := 24.0 ## with a code there is more to try
const LATE_INPUTS := 6 ## a queue longer than this is cut, to keep the delay short
const REPEAT := 4 ## each input packet also carries the last few

const TALK := 0 ## first byte of a packet
const INPUT := 1
const STATE := 2
const SHOTS := 3
const PING := 4 ## only for relayed players; ENet has its own
const RACE := 5
const PICK_SECONDS := 20.0 ## to choose a ship once the host has started
const BREAK_SECONDS := 15.0 ## and between two rounds
const PICK_GRACE := 0.5 ## for last choices still on their way
const NEWS_SECONDS := 1.0 ## between two updates of an open lobby in the list for everyone
const STILL_HERE_SECONDS := 60.0 ## and at the latest
const LOAD_SECONDS := 30 ## after a match starts, a slow computer may be busy building the map and say nothing
const DIRECT_SECONDS := 4.0 ## for a direct connection, before turning to the relay
const QUIET_SECONDS := 8.0 ## a relayed player not heard from for this long is gone

var role := Role.NONE
var lobby := {} ## name, mode, size, wins, gap (in points, for races), minutes (of a chase), kills (that win a free for all), level (of a mission), map, fill, locked, open (listed for everyone), picking (choosing ships before a match or a round), playing, members
var my_id := 0
var opening := 0.0 ## host: seconds before the first countdown, for the opening scene
var found: Array[Dictionary] = [] ## lobbies seen lately on the local network
var online := OpenLobbies.new() ## and those open to everyone
var pick_left := 0.0 ## seconds left to choose, while the lobby is picking
var ping := 0.0 ## seconds to the host and back

var internet := Internet.new()

var _peer: ENetMultiplayerPeer ## host: guests from the local network. Guest: the host, unless relayed
var _door: ENetMultiplayerPeer ## host: guests from the internet
var _links := {} ## host: connection id -> its ENetMultiplayerPeer, or null if relayed
var _quiet := {} ## relayed players -> seconds since they were last heard
var _ping_left := 0.0
var _patient_until := 0 ## in milliseconds: connections may be silent for longer until then
var _by_code := false ## guest: came with a code, so the relay is there to fall back on
var _direct_left := 0.0
var _me := {} ## how this player joins: name, ship, guns, skin, colors, number
var _password := ""
var _nonces := {} ## host: connections that have not shown a password yet -> [nonce, seconds left]
var _uid := 0
var _announced := false ## host: the lobby is in the list for everyone
var _news := false ## host: something about it changed
var _news_left := 0.0
var _still_left := 0.0
var _answer: PacketPeerUDP ## host: hears searchers
var _ask: PacketPeerUDP ## searcher
var _ask_left := 0.0
var _join_left := 0.0
# In a match
var _queues := {} ## host: member id -> Array of [number, ShipInput]
var _heard := {} ## host: member id -> last number used
var _last_input := {}
var _calm := {} ## host: member id -> [ticks watched, shortest queue seen]
var _sent: Array = [] ## guest: own inputs the host has not answered, as [number, ShipInput]
var _ready_ids := {} ## host: members whose pilots are seated
var _count := 0
var _state: PackedByteArray ## guest: newest state not yet used
var _state_tick := -1
var _tick := 0 ## host: steps shared so far, over all matches
var _shots: Array[Dictionary] = []
var _team_size := 1 ## host: to go back to after a solo race
var _flights := {} ## in a race: sender -> [number, packet], the newest not yet used
var biggest := 0 ## bytes in the largest state heard, for tests
var _flight_heard := {} ## and the number of the last one


func _init() -> void:
	add_child(online)
	online.changed.connect(func() -> void: lobbies_changed.emit())
	internet.code_changed.connect(func() -> void:
		if role == Role.HOST:
			lobby.code = internet.code
			_share_lobby())
	internet.door_opened.connect(func(door: ENetMultiplayerPeer) -> void:
		_door = door
		_watch(door))
	internet.guest_relayed.connect(func(id: int) -> void:
		_quiet[id] = 0.0
		_someone_connected(id, null))
	internet.guest_gone.connect(func(id: int) -> void:
		_quiet.erase(id)
		_someone_left(id))
	internet.relay_packet.connect(_take_relayed)
	internet.way_found.connect(func(ip: String, port: int, own_port: int) -> void:
		if not _connect_to(ip, port, own_port):
			_use_relay()
		_direct_left = DIRECT_SECONDS)
	internet.relay_ready.connect(func() -> void:
		_quiet = {1: 0.0}
		_join_left = JOIN_SECONDS)
	internet.failed.connect(func(reason: String) -> void:
		if role == Role.JOINING:
			_fail(reason)
		else:
			_lost())


func _process(dt: float) -> void:
	_search(dt)
	_answer_searchers()
	if role == Role.JOINING:
		_join_left -= dt
		if _join_left <= 0.0:
			_fail("NO ANSWER FROM THAT LOBBY")
	if _patient_until and Time.get_ticks_msec() > _patient_until:
		_be_patient(false)
	internet.poll(dt)
	_announce(dt)
	poll()
	_pick(dt)
	_watch_relayed(dt)
	if role == Role.JOINING and _by_code and _peer and _direct_left > 0.0:
		_direct_left -= dt
		if _direct_left <= 0.0:
			_use_relay()
	for id: int in _nonces.keys():
		_nonces[id][1] -= dt
		if _nonces[id][1] <= 0.0:
			_drop(id)


func in_lobby() -> bool:
	return role == Role.HOST or role == Role.GUEST


func is_host() -> bool:
	return role == Role.HOST


func me() -> Dictionary:
	for m: Dictionary in lobby.get("members", []):
		if m.id == my_id:
			return m
	return {}


# Finding lobbies ------------------------------------------------------------------

func search(on: bool) -> void:
	online.search(on)
	if on == (_ask != null):
		return
	found.clear()
	if on:
		_ask = PacketPeerUDP.new()
		_ask.set_broadcast_enabled(true)
		_ask.bind(0, "0.0.0.0")
		_ask_left = 0.0
	else:
		_ask.close()
		_ask = null


## Every lobby there is to join: those on the local network, then those open to
## everyone. One that is both is joined the short way.
func all_found() -> Array[Dictionary]:
	var all := found.duplicate()
	for l in online.lobbies:
		if not found.any(func(f: Dictionary) -> bool: return f.uid == l.uid):
			all.append(l)
	return all


## Host: tells the meeting point what to show of a lobby that is open to everyone.
func _announce(dt: float) -> void:
	if role != Role.HOST:
		return
	_news_left -= dt
	_still_left -= dt
	if _news_left > 0.0 or not (_news or _announced and _still_left <= 0.0):
		return
	if lobby.open or _announced:
		if not internet.announce(_card() if lobby.open else {}):
			return # not connected right now
		_announced = lobby.open
	_news = false
	_news_left = NEWS_SECONDS
	_still_left = STILL_HERE_SECONDS


## What searchers are told about this lobby.
func _card() -> Dictionary:
	return {"uid": _uid, "v": VERSION, "name": lobby.name, "players": maxi(players().size(), 1), "size": lobby.size, "mode": lobby.mode, "map": lobby.map,
		"locked": lobby.locked, "playing": lobby.playing or lobby.picking}


## This machine's address on the local network, for typing in by hand.
static func address() -> String:
	var best := ""
	for ip in IP.get_local_addresses():
		if ip.count(".") != 3 or ip.begins_with("127.") or ip.begins_with("169.254."):
			continue
		if best == "" or ip.begins_with("192.168.") and not best.begins_with("192.168."):
			best = ip
	return best


func _search(dt: float) -> void:
	if _ask == null:
		return
	var before := found.size()
	for f in found.duplicate():
		f.seen -= dt
		if f.seen <= 0.0:
			found.erase(f)
	var changed := found.size() != before
	_ask_left -= dt
	if _ask_left <= 0.0:
		_ask_left = 1.0
		var goals := {"127.0.0.1": true, "255.255.255.255": true}
		for ip in IP.get_local_addresses(): # one broadcast per network card
			if ip.count(".") == 3 and not ip.begins_with("127."):
				goals[ip.get_slice(".", 0) + "." + ip.get_slice(".", 1) + "." + ip.get_slice(".", 2) + ".255"] = true
		for goal: String in goals:
			for port in ASK_PORTS:
				_ask.set_dest_address(goal, port)
				_ask.put_packet(ASK.to_utf8_buffer())
	while _ask.get_available_packet_count() > 0:
		var packet := _ask.get_packet()
		var from := _ask.get_packet_ip()
		var said: Variant = bytes_to_var(packet) if packet.size() < 2000 else null
		if not said is Dictionary or not _fits(said, {"uid": TYPE_INT, "v": TYPE_INT, "name": TYPE_STRING, "port": TYPE_INT, "players": TYPE_INT,
				"size": TYPE_INT, "map": TYPE_STRING, "locked": TYPE_BOOL, "playing": TYPE_BOOL}):
			continue
		var known := found.filter(func(f: Dictionary) -> bool: return f.uid == said.uid)
		said.seen = 3.5
		said.name = clean(said.name, 26)
		if not said.get("mode") in MODES: # games before 0.18 only have duels
			said.mode = "duel"
		if known:
			said.ip = known[0].ip # the same host may answer on several cards
			for key: String in ["name", "players", "size", "mode", "map", "locked", "playing"]:
				changed = changed or said.get(key) != known[0].get(key)
			known[0].merge(said, true)
		else:
			said.ip = from
			found.append(said)
			changed = true
	if changed:
		lobbies_changed.emit()


func _answer_searchers() -> void:
	if _answer == null:
		return
	while _answer.get_available_packet_count() > 0:
		if _answer.get_packet().get_string_from_utf8() != ASK:
			continue
		_answer.set_dest_address(_answer.get_packet_ip(), _answer.get_packet_port())
		var card := _card()
		card.port = lobby.port
		_answer.put_packet(var_to_bytes(card))


# Joining and leaving ----------------------------------------------------------------

## `player` has name, ship, guns, skin, colors and number. Returns false if no port is free.
func host(player: Dictionary) -> bool:
	leave()
	_peer = ENetMultiplayerPeer.new()
	var port := -1
	for p in GAME_PORTS:
		if _peer.create_server(p, 16, 4) == OK:
			port = p
			break
		_peer = ENetMultiplayerPeer.new()
	if port < 0:
		_peer = null
		return false
	_watch(_peer)
	role = Role.HOST
	my_id = 1
	_uid = randi() << 8 ^ Time.get_ticks_usec()
	_password = ""
	_announced = false
	_news_left = 0.0
	lobby = {"name": "%s's lobby" % player.name, "port": port, "mode": "duel", "size": 1, "wins": 3, "gap": Race.GAP, "minutes": Chase.LENGTH, "kills": Brawl.GOAL, "level": Mission.LEVEL, "map": "random", "fill": "empty", "locked": false, "playing": false, "picking": false, "code": "", "open": false,
		"members": [_member(1, player, 0)]}
	_answer = PacketPeerUDP.new()
	for p in ASK_PORTS:
		if _answer.bind(p, "0.0.0.0") == OK:
			break
	internet.host()
	lobby_changed.emit()
	return true


func join(ip: String, port: int, player: Dictionary, password := "") -> void:
	leave()
	_me = player.duplicate(true)
	_password = password
	if not _connect_to(ip, port):
		refused.emit("THAT ADDRESS DOES NOT WORK")
		return
	role = Role.JOINING
	_join_left = JOIN_SECONDS


## Joins a lobby anywhere on the internet.
func join_code(code: String, player: Dictionary, password := "") -> void:
	leave()
	_me = player.duplicate(true)
	_password = password
	_by_code = true
	role = Role.JOINING
	_join_left = CODE_SECONDS
	internet.join(code)


func _connect_to(ip: String, port: int, own_port := 0) -> bool:
	var link := ENetMultiplayerPeer.new()
	if link.create_client(ip, port, 4, 0, 0, own_port) != OK:
		return false
	_peer = link
	link.peer_disconnected.connect(func(_id: int) -> void: _dropped.call_deferred(link))
	return true


func _dropped(link: ENetMultiplayerPeer) -> void:
	if link != _peer:
		return
	if role == Role.JOINING and _by_code and _direct_left > 0.0:
		_use_relay()
	else:
		_lost()


func _use_relay() -> void:
	if _peer:
		_peer.close()
	_peer = null
	_direct_left = 0.0
	internet.use_relay()


func leave() -> void:
	if _peer:
		_peer.close()
	_peer = null
	_door = null
	internet.close()
	_links.clear()
	_quiet.clear()
	_by_code = false
	_direct_left = 0.0
	if _answer:
		_answer.close()
	_answer = null
	role = Role.NONE
	lobby = {}
	_nonces.clear()
	_state_tick = -1
	_patient_until = 0
	_end_match()


func _lost() -> void:
	if role == Role.JOINING:
		_fail("COULD NOT GET INTO THAT LOBBY")
	elif role == Role.GUEST:
		leave()
		closed.emit("THE HOST CLOSED THE LOBBY OR THE CONNECTION DROPPED")


func _fail(reason: String) -> void:
	leave()
	refused.emit(reason)


# In the lobby -------------------------------------------------------------------------

## Host only: changes one of mode, size, wins, gap, minutes, kills, level, map or fill.
func configure(key: String, value: Variant) -> void:
	if role != Role.HOST or lobby.playing or lobby.picking:
		return
	if key == "size":
		value = maxi(clampi(value, 1, MAX_TEAM), players().size() if squad(lobby.mode) else ceili(players().size() / 2.0))
	var before: Variant = lobby[key]
	lobby[key] = value
	if key == "mode":
		if racing(value) != racing(before) or squad(value) != squad(before):
			lobby.map = Missions.LATEST if squad(value) else Planets.RANDOM if racing(value) else "random"
		if squad(before) and not squad(value): # back onto two sides
			var all := players()
			for i in all.size():
				all[i].team = i % 2
		var big := alone(value) or squad(value)
		if big and not (alone(before) or squad(before)):
			_team_size = lobby.size
			lobby.size = MAX_TEAM
		elif big:
			lobby.size = MAX_TEAM if squad(value) != squad(before) else lobby.size
		elif alone(before) or squad(before):
			lobby.size = maxi(_team_size, ceili(players().size() / 2.0))
	_even_out()
	_share_lobby()


func set_password(password: String) -> void:
	if role == Role.HOST:
		_password = password
		lobby.locked = password != ""
		_share_lobby()


## Tells the others about a new ship, guns, skin or name, or that this player is
## still choosing.
func update_me(player: Dictionary, choosing := false) -> void:
	_me = player.duplicate(true)
	_me.choosing = choosing
	if role == Role.HOST:
		_apply_player(1, _me)
	elif role == Role.GUEST:
		_say(1, {"say": "player", "player": _me})


func switch_team() -> void:
	if role == Role.HOST:
		_switch(1)
	elif role == Role.GUEST:
		_say(1, {"say": "switch"})


## The players of one side, or the spectators.
func team(side: int) -> Array:
	return lobby.members.filter(func(m: Dictionary) -> bool: return m.team == side)


## Everyone but the spectators.
func players() -> Array:
	return lobby.members.filter(func(m: Dictionary) -> bool: return m.team != WATCHER)


## Is the player here a spectator?
func watching() -> bool:
	return me().get("team") == WATCHER


## Goes to the spectators, or from there to a side with room.
func watch(on: bool) -> void:
	if role == Role.HOST:
		move(1, WATCHER if on else _emptier())
	elif role == Role.GUEST:
		_say(1, {"say": "watch", "on": on})


## Host: puts someone on a side, or among the spectators with WATCHER. In a match of one
## against one, whoever sits there changes places with them. False if there is no room.
func move(id: int, side: int) -> bool:
	if role != Role.HOST or lobby.picking or lobby.playing:
		return false
	for m: Dictionary in lobby.members:
		if m.id != id or m.team == side:
			continue
		var there := team(side)
		if there.size() >= (MAX_WATCHERS if side == WATCHER else lobby.size):
			if side == WATCHER or lobby.size > 1 or m.team == WATCHER:
				return false
			there[0].team = m.team
		m.team = side
		_share_lobby()
		return true
	return false


func _emptier() -> int:
	return 0 if squad(lobby.mode) or team(0).size() <= team(1).size() else 1


## Host: sends someone out of the lobby.
func kick(id: int) -> void:
	if role != Role.HOST or id == 1 or not lobby.members.any(func(m: Dictionary) -> bool: return m.id == id):
		return
	_say(id, {"say": "kicked"})
	_drop(id, true)
	_someone_left(id)


static func racing(mode: String) -> bool:
	return mode in ["race", "solo", "chase"]


## Is it everyone for themselves?
static func alone(mode: String) -> bool:
	return mode in ["brawl", "solo", "chase"]


## Is it all players together, against AIs?
static func squad(mode: String) -> bool:
	return mode == "mission"


## How many can play in a lobby.
static func seats(l: Dictionary) -> int:
	return l.size if squad(l.mode) else l.size * 2


## The modes this lobby has room for: a mission only takes a few, and the rest have to watch.
func modes() -> Array[String]:
	return MODES.filter(func(mode: String) -> bool: return not squad(mode) or lobby.members.size() <= MAX_TEAM + MAX_WATCHERS)


## Why the match cannot start yet, or "" if it can.
func not_ready() -> String:
	if lobby.playing:
		return "MATCH IN PROGRESS"
	if lobby.get("picking") == true:
		return "PLAYERS ARE CHOOSING"
	if _too_few():
		return "NOBODY IS FLYING" if squad(lobby.mode) else "A CHASE NEEDS TWO PILOTS" if lobby.mode == "chase" else "A FREE FOR ALL NEEDS TWO PILOTS" if lobby.mode == "brawl" else "A RACE NEEDS TWO PLAYERS" if lobby.mode == "solo" else "BOTH TEAMS NEED A PLAYER"
	return ""


func _too_few() -> bool:
	if squad(lobby.mode):
		return players().is_empty()
	if lobby.fill != "empty":
		return false
	return players().size() < 2 if alone(lobby.mode) else team(0).is_empty() or team(1).is_empty()


## Host: gives everyone some time to choose a ship. The match begins when it is
## over, or once all are ready, which is when nobody is choosing any more.
func start_match() -> void:
	if role != Role.HOST or not_ready() != "":
		return
	lobby.picking = true
	pick_left = PICK_SECONDS
	for m: Dictionary in lobby.members:
		m.choosing = m.team != WATCHER
	_share_lobby()


## Host: back to the lobby after all.
func stop_picking() -> void:
	if role == Role.HOST and lobby.picking and not lobby.playing:
		_stop_choosing()


func _stop_choosing() -> void:
	lobby.picking = false
	for m: Dictionary in lobby.members:
		m.choosing = false
	_share_lobby()


## Host: time to choose again, between two rounds. It is over once nobody is `picking`.
func start_break() -> void:
	if role != Role.HOST or not lobby.playing:
		return
	lobby.picking = true
	pick_left = BREAK_SECONDS
	for m: Dictionary in lobby.members: # someone who came in since waits in the lobby
		m.choosing = m.team != WATCHER and (m.id == 1 or _queues.has(m.id))
	_share_lobby()


## What the players with these ids have chosen: for each a member of the lobby, or null.
func choices(ids: Array[int]) -> Array:
	return ids.map(func(id: int) -> Variant:
		for m: Dictionary in lobby.members:
			if m.id == id:
				return m.duplicate(true)
		return null)


func picking() -> bool:
	return in_lobby() and lobby.get("picking") == true


func _pick(dt: float) -> void:
	if not picking():
		return
	pick_left -= dt
	if role != Role.HOST:
		return
	if lobby.playing: # between rounds; the match itself notices who has left
		if pick_left <= -PICK_GRACE or lobby.members.all(func(m: Dictionary) -> bool: return not m.choosing):
			_stop_choosing()
	elif _too_few():
		stop_picking() # the others have left
	elif pick_left <= -PICK_GRACE or lobby.members.all(func(m: Dictionary) -> bool: return not m.choosing):
		begin_match()


## Host: builds the match from the lobby and tells everyone.
func begin_match() -> void:
	if role != Role.HOST or lobby.playing:
		return
	lobby.picking = false
	for m: Dictionary in lobby.members:
		m.choosing = false
	if not_ready() != "":
		_share_lobby()
		return
	var fighters := []
	var solo := alone(lobby.mode)
	var together := squad(lobby.mode)
	for side in 1 if solo or together else 2:
		var seated: Array = players() if solo else team(side)
		for m: Dictionary in seated:
			fighters.append({"id": m.id, "name": m.name, "team": side, "ship": m.ship, "guns": m.guns, "skin": m.skin, "colors": m.get("colors", Paint.NONE), "number": m.get("number", 0)})
		if lobby.fill != "empty":
			for n in lobby.size * (2 if solo else 1) - seated.size():
				var ship: String = ShipStats.IDS.pick_random()
				var guns := []
				for slot in 4:
					guns.append("pulse" if slot % 3 == 0 else ["pulse", "repeater", "cannon"].pick_random())
				fighters.append({"id": 0, "name": Mission.WINGMEN[n % Mission.WINGMEN.size()] if together else "%s %d" % [AiPilot.SKILLS[lobby.fill].name, n + 1], "team": side, "ship": ship, "guns": guns,
					"skin": Skins.BY_SHIP[ship].pick_random().id, "number": randi_range(1, Skins.HIGHEST)})
	if solo:
		for i in fighters.size():
			fighters[i].team = i
	var low := racing(lobby.mode)
	var spec := {"seed": randi(), "mode": lobby.mode, "map": lobby.map if together else Planets.resolve(lobby.map) if low else Maps.resolve(lobby.map), "wins": lobby.wins, "fill": lobby.fill, "fighters": fighters, "opening": opening}
	if lobby.mode == "brawl":
		spec.wins = lobby.kills
	if together:
		spec.wins = 1
		spec.level = lobby.level
	if low:
		spec.gap = lobby.gap
		if lobby.mode == "chase":
			spec.wins = 1
			spec.minutes = lobby.minutes
			spec.first = randi() % fighters.size()
		spec.start = Race.find_start(Surface.make(spec.seed, spec.map), Vector3.ZERO)
	lobby.playing = true
	_be_patient(true)
	_end_match()
	_share_lobby()
	for m: Dictionary in lobby.members:
		if m.id != 1:
			_queues[m.id] = []
			_heard[m.id] = 0
			_calm[m.id] = [0, 99]
			_say(m.id, {"say": "start", "spec": spec})
	match_started.emit(spec)


## Host: the match is over, so the lobby opens up again.
func match_over() -> void:
	if role == Role.HOST:
		lobby.playing = false
		_stop_choosing()
	_end_match()


func _end_match() -> void:
	_queues.clear()
	_heard.clear()
	_calm.clear()
	_last_input.clear()
	_sent.clear()
	_shots.clear()
	_flights.clear()
	_flight_heard.clear()
	_ready_ids.clear()
	_count = 0
	_state = PackedByteArray()


static func _member(id: int, player: Dictionary, side: int) -> Dictionary:
	return {"id": id, "name": player.name, "team": side, "ship": player.ship, "guns": player.guns, "skin": player.skin, "colors": player.get("colors", Paint.NONE), "number": player.get("number", 0), "choosing": player.get("choosing", false)}


func _apply_player(id: int, player: Dictionary) -> void:
	for m: Dictionary in lobby.members:
		if m.id == id:
			m.merge(player, true)
			m.choosing = m.choosing and m.team != WATCHER
	_share_lobby()


func _switch(id: int) -> void:
	if lobby.picking or alone(lobby.mode) or squad(lobby.mode):
		return
	for m: Dictionary in lobby.members:
		if m.id == id and m.team != WATCHER and team(1 - m.team).size() < lobby.size:
			m.team = 1 - m.team
	_share_lobby()


func _even_out() -> void:
	if squad(lobby.mode):
		var all := players()
		for i in all.size():
			all[i].team = 0 if i < lobby.size else WATCHER
		return
	for side in 2:
		while team(side).size() > lobby.size:
			team(side)[-1].team = 1 - side


func _share_lobby() -> void:
	_news = true
	lobby.pick_left = pick_left
	for m: Dictionary in lobby.members:
		if m.id != 1:
			_say(m.id, {"say": "lobby", "lobby": lobby, "you": m.id})
	lobby_changed.emit()


# Connections ------------------------------------------------------------------------------

func poll() -> void:
	for link: ENetMultiplayerPeer in [_peer, _door]:
		if link == null:
			continue
		link.poll()
		while link in [_peer, _door] and link.get_available_packet_count() > 0:
			var from := link.get_packet_peer()
			_take(from, link.get_packet())
	if _peer and role == Role.GUEST and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		var host_link := _peer.get_peer(1)
		if host_link:
			ping = host_link.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME) / 1000.0


func _take(from: int, packet: PackedByteArray) -> void:
	if packet.size() < 2 or packet.size() > 65000:
		return
	var body := packet.slice(1)
	match packet[0]:
		TALK:
			var said: Variant = bytes_to_var(body)
			if said is Dictionary and said.get("say") is String:
				if role == Role.HOST:
					_hear_guest(from, said)
				elif from == 1:
					_hear_host(said)
		INPUT: _take_inputs(from, body)
		STATE: _take_state(body)
		SHOTS: _take_shots(body)
		RACE: _take_flights(from, body)


func _take_relayed(from: int, packet: PackedByteArray) -> void:
	if not _quiet.has(from):
		return
	_quiet[from] = 0.0
	if packet.size() == 9 and packet[0] == PING:
		if role == Role.HOST:
			internet.relay(from, packet, false)
		else:
			ping = clampf((Time.get_ticks_usec() - packet.decode_s64(1)) / 1e6, 0.0, QUIET_SECONDS)
		return
	_take(from, packet)


func _watch_relayed(dt: float) -> void:
	for id: int in _quiet.keys():
		_quiet[id] += dt
		if _quiet[id] > (LOAD_SECONDS if _patient_until else QUIET_SECONDS):
			if role == Role.HOST:
				_drop(id)
			else:
				_lost()
				return
	if internet.relayed:
		_ping_left -= dt
		if _ping_left <= 0.0:
			_ping_left = 1.0
			var packet := PackedByteArray([PING])
			packet.resize(9)
			packet.encode_s64(1, Time.get_ticks_usec())
			internet.relay(1, packet, true)


## While everyone builds the map of a new match, nobody is taken for gone too soon.
func _be_patient(on: bool) -> void:
	_patient_until = Time.get_ticks_msec() + LOAD_SECONDS * 1000 if on else 0
	if role == Role.HOST:
		for id: int in _links:
			if _links[id]:
				_set_timeout(_links[id].get_peer(id))
	elif _peer and role == Role.GUEST:
		_set_timeout(_peer.get_peer(1))


func _set_timeout(peer: ENetPacketPeer) -> void:
	if peer == null:
		return
	if _patient_until:
		peer.set_timeout(256, LOAD_SECONDS * 1000, LOAD_SECONDS * 1000)
	else:
		peer.set_timeout(32, 4000, 8000)


func _say(to: int, what: Dictionary) -> void:
	var packet := PackedByteArray([TALK])
	packet.append_array(var_to_bytes(what))
	_send(to, packet, MultiplayerPeer.TRANSFER_MODE_RELIABLE, 1)


func _send(to: int, packet: PackedByteArray, mode: MultiplayerPeer.TransferMode, channel: int) -> void:
	if _quiet.has(to):
		internet.relay(to, packet, mode == MultiplayerPeer.TRANSFER_MODE_RELIABLE)
		return
	var link: ENetMultiplayerPeer = _links.get(to) if role == Role.HOST else _peer
	if link == null or link.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	link.set_target_peer(to)
	link.transfer_mode = mode
	link.transfer_channel = channel
	link.put_packet(packet)


func _watch(link: ENetMultiplayerPeer) -> void:
	link.peer_connected.connect(_someone_connected.bind(link))
	link.peer_disconnected.connect(_someone_left)


## Host: ends a connection. `later` lets what was already said arrive first.
func _drop(id: int, later := false) -> void:
	var link: ENetMultiplayerPeer = _links.get(id)
	if link and later:
		link.get_peer(id).peer_disconnect_later()
		return
	if link:
		link.disconnect_peer(id)
	else:
		internet.drop(id)
		_quiet.erase(id)
	_someone_left(id)


## `link` is null for a relayed player.
func _someone_connected(id: int, link: ENetMultiplayerPeer) -> void:
	_links[id] = link
	if link:
		_set_timeout(link.get_peer(id))
	var nonce := Crypto.new().generate_random_bytes(16).hex_encode()
	_nonces[id] = [nonce, 8.0]
	_say.call_deferred(id, {"say": "who", "v": VERSION, "nonce": nonce})


func _someone_left(id: int) -> void:
	_nonces.erase(id)
	_links.erase(id)
	if lobby.is_empty():
		return
	var before: int = lobby.members.size()
	lobby.members = lobby.members.filter(func(m: Dictionary) -> bool: return m.id != id)
	_queues.erase(id)
	if lobby.members.size() != before:
		player_left.emit(id)
		_share_lobby()


func _hear_guest(id: int, said: Dictionary) -> void:
	if _nonces.has(id):
		if said.say != "me":
			return
		var reason := ""
		var player: Variant = check_player(said.get("player"))
		if said.get("v") != VERSION:
			reason = "THE HOST HAS A DIFFERENT VERSION OF THE GAME"
		elif player == null:
			reason = "COULD NOT GET INTO THAT LOBBY"
		elif lobby.locked and said.get("proof") != _proof(_nonces[id][0], _password):
			reason = "password"
		elif players().size() >= seats(lobby) and team(WATCHER).size() >= MAX_WATCHERS:
			reason = "THAT LOBBY IS FULL"
		_nonces.erase(id)
		if reason != "":
			_say(id, {"say": "no", "why": reason})
			_drop(id, true)
			return
		lobby.members.append(_member(id, player, WATCHER if players().size() >= seats(lobby) else 0 if squad(lobby.mode) or team(0).size() < team(1).size() else 1))
		_even_out()
		_share_lobby()
		return
	if not lobby.members.any(func(m: Dictionary) -> bool: return m.id == id):
		return
	match said.say:
		"ready":
			_ready_ids[id] = true
		"lost":
			if said.get("round") is int and said.get("why") is String and said.get("points") is float and is_finite(said.points):
				pilot_lost.emit(id, said.round, said.why, said.points, said.by if said.get("by") is int else -1)
		"hits":
			shots_hit.emit(id, said.get("hits"))
		"player":
			var player: Variant = check_player(said.get("player"))
			if player != null:
				_apply_player(id, player)
		"switch":
			_switch(id)
		"watch":
			move(id, WATCHER if said.get("on") == true else _emptier())


func _hear_host(said: Dictionary) -> void:
	match said.say:
		"who":
			if _peer:
				_set_timeout(_peer.get_peer(1))
			_direct_left = 0.0
			_join_left = JOIN_SECONDS
			_say(1, {"say": "me", "v": VERSION, "player": _me, "proof": _proof(str(said.get("nonce")), _password)})
		"kicked":
			leave()
			closed.emit("THE HOST REMOVED YOU FROM THE LOBBY")
		"no":
			_fail(str(said.get("why")))
		"lobby":
			if not said.get("lobby") is Dictionary or not said.get("you") is int or not check_lobby(said.lobby):
				return
			lobby = said.lobby
			my_id = said.you
			if picking_in(said.lobby):
				pick_left = clampf(said.lobby.pick_left, 0.0, PICK_SECONDS)
			if role == Role.JOINING and _by_code and not internet.relayed:
				internet.done()
			role = Role.GUEST
			lobby_changed.emit()
		"start":
			if said.get("spec") is Dictionary and check_spec(said.spec):
				_be_patient(true)
				_end_match()
				match_started.emit(said.spec)
		"news":
			if said.get("events") is Array:
				news.emit(said.events)


## Proves the password without sending it. Capitals do not matter: names and passwords
## picked with a controller are all capitals.
static func _proof(nonce: String, password: String) -> String:
	return (nonce + password.to_lower()).sha256_text()


# Checking what others send -----------------------------------------------------------------

static func clean(text: String, longest := 16) -> String:
	var out := ""
	for c in text.strip_edges():
		if c.unicode_at(0) >= 32 and c.unicode_at(0) != 127:
			out += c
	return out.left(longest).strip_edges()


static func _fits(d: Dictionary, shape: Dictionary) -> bool:
	for key: String in shape:
		if typeof(d.get(key)) != shape[key]:
			return false
	return true


## The player as sent, made safe, or null.
static func check_player(p: Variant) -> Variant:
	if not p is Dictionary or not _fits(p, {"name": TYPE_STRING, "ship": TYPE_STRING, "guns": TYPE_ARRAY, "skin": TYPE_STRING}):
		return null
	if not p.ship in ShipStats.IDS or p.guns.is_empty() or p.guns.size() > 4 or not p.guns.all(func(g: Variant) -> bool: return g is String and g in Blaster.IDS):
		return null
	var called := clean(p.name)
	return {"name": called if called else "PILOT", "ship": p.ship, "guns": Array(p.guns), "skin": Skins.find(p.ship, p.skin).id, "colors": Paint.check(p.get("colors")), "number": check_number(p.get("number")), "choosing": p.get("choosing") == true}


## The number on a ship as sent, or 0. Games before 0.16 do not send one.
static func check_number(n: Variant) -> int:
	return n if n is int and n in range(1, Skins.HIGHEST + 1) else 0


static func check_lobby(l: Dictionary) -> bool:
	if not _fits(l, {"name": TYPE_STRING, "mode": TYPE_STRING, "size": TYPE_INT, "wins": TYPE_INT, "gap": TYPE_INT, "minutes": TYPE_INT, "kills": TYPE_INT, "level": TYPE_STRING, "map": TYPE_STRING, "fill": TYPE_STRING, "locked": TYPE_BOOL, "playing": TYPE_BOOL, "members": TYPE_ARRAY}):
		return false
	return l.mode in MODES and l.level in Mission.LEVELS and (not squad(l.mode) or l.map in Missions.IDS) and l.size in range(1, MAX_TEAM + 1) and l.fill in FILLS and l.members.size() <= MAX_TEAM * 2 + MAX_WATCHERS \
		and l.members.all(func(m: Variant) -> bool: return m is Dictionary and m.get("id") is int and m.get("team") in [0, 1, WATCHER] and check_player(m) != null)


static func picking_in(l: Dictionary) -> bool:
	return l.get("picking") == true and l.get("pick_left") is float and is_finite(l.pick_left)


static func check_spec(s: Dictionary) -> bool:
	if not _fits(s, {"seed": TYPE_INT, "mode": TYPE_STRING, "map": TYPE_STRING, "wins": TYPE_INT, "fighters": TYPE_ARRAY}):
		return false
	if racing(s.mode):
		if not s.map in Planets.IDS or not s.get("gap") is int or s.gap <= 0 or not Race.good_start(s.get("start")):
			return false
	elif squad(s.mode):
		if not s.map in Missions.IDS or not s.get("level") is String or not s.level in Mission.LEVELS or not s.get("fill") in FILLS or s.fighters.size() > Mission.SEATS:
			return false
	elif not s.map in Maps.IDS:
		return false
	if s.mode == "chase" and (not s.get("minutes") in Chase.MINUTES or not s.get("first") is int or not s.first in range(s.fighters.size())):
		return false
	if alone(s.mode) and not range(s.fighters.size()).all(func(i: int) -> bool: return s.fighters[i] is Dictionary and s.fighters[i].get("team") is int and s.fighters[i].team == i):
		return false
	return s.fighters.size() in range(1 if squad(s.mode) else 2, MAX_TEAM * 2 + 1) \
		and s.fighters.all(func(f: Variant) -> bool: return f is Dictionary and f.get("id") is int and (alone(s.mode) or f.get("team") in ([0] if squad(s.mode) else [0, 1])) and check_player(f) != null)


# During a match: guest ------------------------------------------------------------------------

## Sends this tick's command, along with the last few in case those got lost.
## Tells the host that this pilot is seated, so nobody waits longer than needed.
func say_ready() -> void:
	if role == Role.HOST:
		_ready_ids[1] = true
	else:
		_say(1, {"say": "ready"})


## Host: whether every player is seated.
func all_ready() -> bool:
	return _ready_ids.has(1) and _queues.keys().all(func(id: int) -> bool: return _ready_ids.has(id))


func send_input(input: ShipInput) -> void:
	_count += 1
	_sent.append([_count, input])
	if _sent.size() > 60:
		_sent.pop_front() # the host has gone quiet
	if internet.relayed and _count % 2 == 1:
		return # each packet has the last few, and none get lost there
	var b := StreamPeerBuffer.new()
	b.put_u8(INPUT)
	var some := _sent.slice(-REPEAT)
	b.put_u32(some[0][0])
	b.put_u8(some.size())
	for pair: Array in some:
		Wire.put_input(b, pair[1])
	_send(1, b.data_array, MultiplayerPeer.TRANSFER_MODE_UNRELIABLE, 2)


## If the host has sent word, sets the match to its version and flies the inputs
## it had not seen yet again. Returns whether anything changed.
func correct(duel: Duel) -> bool:
	if _state.is_empty():
		return false
	var b := StreamPeerBuffer.new()
	b.data_array = _state
	_state = PackedByteArray()
	var heard := Wire.get_state(b, duel)
	if heard.is_empty():
		return false
	while _sent and _sent[0][0] <= heard[duel.predicting]:
		_sent.pop_front()
	for pair: Array in _sent:
		duel.fighters[duel.predicting].input = pair[1]
		duel.predict(1.0 / 60.0, true)
	return true


## How far this copy of the match runs ahead of the host, in seconds.
func ahead() -> float:
	return _sent.size() / 60.0


func take_shots() -> Array[Dictionary]:
	var out := _shots
	_shots = []
	return out


func _take_state(body: PackedByteArray) -> void:
	if role != Role.GUEST or body.size() < 20:
		return
	var tick := body.decode_u32(0)
	biggest = maxi(biggest, body.size() + 1)
	if tick > _state_tick:
		_state_tick = tick
		_state = body.slice(4)


func _take_shots(body: PackedByteArray) -> void:
	if role != Role.GUEST:
		return
	var b := StreamPeerBuffer.new()
	b.data_array = body
	for n in b.get_u8():
		if b.get_available_bytes() < 42:
			return
		_shots.append(Wire.get_shot(b))


# During a race: both ---------------------------------------------------------------------------------

## Guest: how one's own ship flies. Call it every step; every other one is sent.
func tell_flight(race: Race) -> void:
	_count += 1
	if _count % 2 == 0 and race.mine_flies():
		_send(1, _flight_packet(race, _count, [race.seat]), MultiplayerPeer.TRANSFER_MODE_UNRELIABLE, 2)


## Guest: one's own ship is gone.
func tell_lost(race: Race) -> void:
	_say(1, {"say": "lost", "round": race.round_index, "why": race.fate[race.seat], "points": race.points[race.seat], "by": race.killer[race.seat]})


## Guest: what one's own shots hit in this step of a chase.
func tell_hits(chase: Chase) -> void:
	if chase.claims:
		_say(1, {"say": "hits", "hits": chase.claims})


## Host: what was decided, and how everyone flies.
func share_race(race: Race) -> void:
	_tick += 1
	var told := race.events.filter(func(e: Dictionary) -> bool: return e.type in ["round", "break", "count", "go", "destroyed", "round_over", "finished", "struck", "runner", "loose", "respawn", "tally"])
	if told:
		for id: int in _queues:
			_say(id, {"say": "news", "events": told})
	if _tick % 2 == 0 and not _queues.is_empty():
		_to_all(_flight_packet(race, _tick, range(race.fighters.size())), 2)


static func _flight_packet(race: Race, number: int, who: Array) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u8(RACE)
	b.put_u32(number)
	for i: int in who:
		race.put_flight(b, i)
	return b.data_array


func _take_flights(from: int, body: PackedByteArray) -> void:
	if role == Role.HOST and not _queues.has(from) or body.size() < 4:
		return
	var number := body.decode_u32(0)
	if number > _flight_heard.get(from, 0):
		_flight_heard[from] = number
		_flights[from] = body


## Puts other ships where they are said to be. A guest is only believed about their own.
func place_flights(race: Race, ids: Array[int]) -> Array[int]:
	var moved: Array[int] = []
	for from: int in _flights:
		var b := StreamPeerBuffer.new()
		b.data_array = _flights[from]
		b.seek(4)
		while b.get_available_bytes() >= Race.FLIGHT_BYTES:
			var i := race.get_flight(b, func(who: int) -> bool: return role == Role.GUEST or ids[who] == from)
			if i >= 0:
				moved.append(i)
	_flights.clear()
	return moved


# During a match: host --------------------------------------------------------------------------

func _take_inputs(id: int, body: PackedByteArray) -> void:
	if role != Role.HOST or not _queues.has(id) or body.size() < 5 + Wire.INPUT_BYTES:
		return
	var b := StreamPeerBuffer.new()
	b.data_array = body
	var number := b.get_u32()
	var many := b.get_u8()
	var queue: Array = _queues[id]
	for n in many:
		if b.get_available_bytes() < Wire.INPUT_BYTES:
			return
		var input := Wire.get_input(b)
		var last: int = queue[-1][0] if queue else _heard[id]
		if number + n > last:
			queue.append([number + n, input])


## The next command from this player. If none has arrived, the last one goes on.
func next_input(id: int) -> ShipInput:
	var queue: Array = _queues.get(id, [])
	if queue.size() > LATE_INPUTS:
		queue = queue.slice(-2)
		_queues[id] = queue
	# A queue that never runs low only adds delay, so drop one now and then.
	if _calm.has(id):
		var calm: Array = _calm[id]
		calm[0] += 1
		calm[1] = mini(calm[1], queue.size())
		if calm[0] >= 90:
			if calm[1] >= 3:
				queue.pop_front()
			_calm[id] = [0, 99]
	if queue:
		var pair: Array = queue.pop_front()
		_heard[id] = pair[0]
		_last_input[id] = pair[1]
	return _last_input.get(id, ShipInput.new())


## Sends the outcome of one step to every guest. `ids` names each fighter's player.
func share(duel: Duel, ids: Array[int]) -> void:
	_tick += 1
	if _queues.is_empty():
		return
	var told := []
	var fired := []
	for e in duel.events:
		if e.type == "shot":
			fired.append(e)
		elif e.type in ["round", "break", "count", "go", "hit", "destroyed", "respawn", "round_over", "finished"] or Mission.is_news(e):
			told.append(e)
			if e.type == "finished":
				e.totals = totals(duel)
	for id: int in _queues:
		if told:
			_say(id, {"say": "news", "events": told})
	if fired:
		var b := StreamPeerBuffer.new()
		b.put_u8(SHOTS)
		b.put_u8(fired.size())
		for e: Dictionary in fired:
			Wire.put_shot(b, e)
		_to_all(b.data_array, 3)
	if _tick % 2 == 0:
		var heard: Array[int] = []
		for id in ids:
			heard.append(_heard.get(id, 0))
		var b := StreamPeerBuffer.new()
		b.put_u8(STATE)
		b.put_u32(_tick)
		Wire.put_state(b, duel, heard)
		_to_all(b.data_array, 2)


func _to_all(packet: PackedByteArray, channel: int) -> void:
	for id: int in _queues:
		_send(id, packet, MultiplayerPeer.TRANSFER_MODE_UNRELIABLE, channel)


## The numbers for the results page: per fighter kills, deaths, damage, shots, hits.
static func totals(duel: Duel) -> Array:
	return duel.fighters.map(func(f: Fighter) -> Array: return [f.kills, f.deaths, f.damage_dealt, f.shots, f.hits])


static func set_totals(duel: Duel, all: Variant) -> void:
	if not all is Array or all.size() != duel.fighters.size():
		return
	for i in all.size():
		var t: Variant = all[i]
		if t is Array and t.size() == 5 and t.all(func(n: Variant) -> bool: return n is int or n is float):
			var f := duel.fighters[i]
			f.kills = t[0]
			f.deaths = t[1]
			f.damage_dealt = t[2]
			f.shots = t[3]
			f.hits = t[4]
