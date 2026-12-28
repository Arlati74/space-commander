class_name Internet
extends RefCounted
## Brings players together over the internet with a short code, without anyone
## changing their router.
##
## The host and the guest both call a meeting point (see meeting/), which passes
## on where each can be reached. Both then send packets to all of the other's
## addresses at once. That makes home routers let the other side in, and shows the
## guest which address works, so the match runs directly between the two. If none
## does, the meeting point carries the packets (relay).

signal code_changed
signal door_opened(door: ENetMultiplayerPeer) ## host: guests come in here
signal guest_relayed(id: int) ## host
signal guest_gone(id: int) ## host: a relayed guest
signal relay_packet(from: int, packet: PackedByteArray)
signal way_found(ip: String, port: int, own_port: int) ## guest: connect there, from that port
signal relay_ready ## guest
signal failed(reason: String) ## guest

enum Role { NONE, HOST, GUEST }

## Where the meeting point runs. Without one, there are only local lobbies.
const MEETING := "wss://space-commander-meeting.spacecommander.workers.dev"
const LETTERS := "BCDFGHJKMNPQRTVWXY346789"
const CODE_LENGTH := 6
const RELAY_IDS := 1000 ## guest 7 of the meeting point is player 1007
const KNOCK_SECONDS := 4.0
const ANSWER_SECONDS := 8.0
const FULL := 16000 ## bytes waiting to go out; beyond this, flying packets are dropped

var role := Role.NONE
var code := "" ## host: what friends type in
var trying := false ## host: no answer from the meeting point yet, but it may still come
var relayed := false ## guest: packets go through the meeting point

var _line: WebSocketPeer
var _hanging_up: Array = [] ## [line, seconds left]
var _key := ""
var _silence := 0.0
var _greeted := false
var _retry := 0.0
var _wait := 2.0
var _stun: Stun
var _door: ENetMultiplayerPeer
var _places: Array = [] ## where this game can be reached
var _server: Array = []
var _remind := 0.0
var _knocks := {} ## host: guest -> places, token, seconds left
var _guests := {} ## host: relayed guests
var _waiting: Array[Dictionary] = [] ## host: guests who came before the door was open
var _token := ""
var _introduced := false ## guest: the host has been told where this game is
var _goals: Array = [] ## guest: where the host may be
var _knock_left := 0.0
var _next_knock := 0.0


static func meeting() -> String:
	return OS.get_environment("SPACE_COMMANDER_MEETING") if OS.has_environment("SPACE_COMMANDER_MEETING") else MEETING


static func available() -> bool:
	return meeting() != ""


## The code in what someone typed, or "" if there is none.
static func read_code(text: String) -> String:
	var out := text.to_upper().replace(" ", "").replace("-", "")
	if out.length() != CODE_LENGTH:
		return ""
	for c in out:
		if not c in LETTERS:
			return ""
	return out


func host() -> void:
	close()
	if not available():
		return
	role = Role.HOST
	_wait = 2.0
	_key = ""
	_stun = Stun.new()
	_call_host()


func join(with_code: String) -> void:
	close()
	role = Role.GUEST
	_introduced = false
	_token = Crypto.new().generate_random_bytes(8).hex_encode()
	_stun = Stun.new()
	_call("/join?code=" + with_code)


func close() -> void:
	_hang_up()
	if _stun:
		_stun.close()
	_stun = null
	if _door:
		_door.close()
	_door = null
	role = Role.NONE
	code = ""
	trying = false
	relayed = false
	_places = []
	_server = []
	_goals = []
	_knocks.clear()
	_guests.clear()
	_waiting.clear()


## Guest: the direct way works, so the meeting point is no longer needed.
func done() -> void:
	close()


## Guest: the direct way does not work after all.
func use_relay() -> void:
	if role != Role.GUEST or relayed:
		return
	if _stun:
		_stun.close()
		_stun = null
	relayed = true
	_tell({"t": "relay"})
	relay_ready.emit()


## Sends a game packet through the meeting point. Without `must`, it is left out
## when the line is slow, because a newer one follows.
func relay(to: int, packet: PackedByteArray, must: bool) -> void:
	if _line == null or _line.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	if not must and _line.get_current_outbound_buffered_amount() > FULL:
		return
	if role == Role.HOST:
		var out := PackedByteArray([to - RELAY_IDS])
		out.append_array(packet)
		packet = out
	_line.put_packet(packet)


## Host: ends a relayed guest's connection, after everything already said to them.
func drop(id: int) -> void:
	if _guests.erase(id - RELAY_IDS):
		_tell({"t": "drop", "to": id - RELAY_IDS})


func poll(dt: float) -> void:
	for h: Array in _hanging_up.duplicate():
		h[0].poll()
		h[1] -= dt
		if h[1] <= 0.0 or h[0].get_ready_state() == WebSocketPeer.STATE_CLOSED:
			_hanging_up.erase(h)
	if role == Role.NONE:
		return
	_listen(dt)
	if role == Role.HOST:
		_open_door(dt)
		_let_in(dt)
	elif role == Role.GUEST and _stun:
		_look_for_way(dt)


# The meeting point ---------------------------------------------------------------------

func _call(path: String) -> void:
	_line = WebSocketPeer.new()
	_line.heartbeat_interval = 20.0
	_line.inbound_buffer_size = 1 << 18
	_line.outbound_buffer_size = 1 << 18
	_silence = 0.0
	_greeted = false
	if _line.connect_to_url(meeting() + path) != OK:
		_line = null
		_line_lost.call_deferred("")


func _call_host() -> void:
	trying = true
	_call("/host" + ("?code=%s&key=%s" % [code, _key] if _key else ""))


## Host: puts the lobby in the list for everyone, or takes it out if there is
## nothing to show. Returns whether the meeting point heard it.
func announce(lobby: Dictionary) -> bool:
	if role != Role.HOST or not _greeted or _line == null or _line.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return false
	_tell({"t": "open", "lobby": null if lobby.is_empty() else lobby})
	return true


func _hang_up() -> void:
	if _line:
		_line.close()
		_hanging_up.append([_line, 2.0])
	_line = null


func _tell(what: Dictionary) -> void:
	if _line and _line.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_line.send_text(JSON.stringify(what))


func _listen(dt: float) -> void:
	if _line == null:
		if role == Role.HOST:
			_retry -= dt
			if _retry <= 0.0:
				_call_host()
		return
	var line := _line
	line.poll()
	while _line == line and line.get_available_packet_count() > 0:
		var packet := line.get_packet()
		if line.was_string_packet():
			var said: Variant = JSON.parse_string(packet.get_string_from_utf8())
			if said is Dictionary and said.get("t") is String:
				_hear(said)
		elif role == Role.GUEST:
			relay_packet.emit(1, packet)
		elif packet.size() > 1 and _guests.has(packet[0]):
			relay_packet.emit(RELAY_IDS + packet[0], packet.slice(1))
	if _line != line:
		return
	if not _greeted:
		_silence += dt
	if line.get_ready_state() == WebSocketPeer.STATE_CLOSED or _silence > ANSWER_SECONDS:
		_hang_up()
		_line_lost("THE LOBBY WAS CLOSED" if _greeted else "COULD NOT REACH THE INTERNET SERVICE. TRY AGAIN IN A MOMENT")


func _line_lost(reason: String) -> void:
	if role == Role.GUEST:
		failed.emit(reason if reason else "COULD NOT REACH THE INTERNET SERVICE. TRY AGAIN IN A MOMENT")
	elif role == Role.HOST:
		_retry = _wait
		_wait = minf(_wait * 2.0, 30.0)
		trying = false
		for guest: int in _guests.keys():
			_guests.erase(guest)
			guest_gone.emit(RELAY_IDS + guest)
		code_changed.emit()


func _hear(said: Dictionary) -> void:
	var guest := int(said.from) if said.get("from") is float else 0
	if said.has("from") and said.t not in ["try", "relay", "gone"]:
		return # the meeting point marks what guests say; the rest only it may say itself
	match said.t:
		"room":
			_greeted = true
			code = read_code(str(said.get("code")))
			_key = str(said.get("key"))
			trying = false
			_wait = 2.0
			code_changed.emit()
		"hello":
			_greeted = true
		"no":
			_hang_up()
			failed.emit("THAT LOBBY IS GONE, OR THE CODE IS WRONG")
		"try":
			var goals := Stun.check(said.get("at"))
			if role == Role.GUEST:
				_goals = goals
				_knock_left = KNOCK_SECONDS
			elif guest and _knocks.size() < 16:
				var knock := {"guest": guest, "goals": goals, "token": str(said.get("token")).left(16), "left": KNOCK_SECONDS + 1.0, "next": 0.0}
				if _door:
					_knock_for(knock)
				else:
					_waiting.append(knock)
		"relay":
			if guest and not _guests.has(guest):
				_guests[guest] = true
				guest_relayed.emit(RELAY_IDS + guest)
		"gone":
			_knocks.erase(guest)
			if _guests.erase(guest):
				guest_gone.emit(RELAY_IDS + guest)


# The host's side of a direct way ------------------------------------------------------------

func _open_door(dt: float) -> void:
	if _stun == null:
		return
	_stun.poll(dt)
	if not _stun.done:
		return
	_places = _stun.places()
	_server = _stun.server
	var port := _stun.socket.get_local_port()
	_stun.close()
	_stun = null
	var door := ENetMultiplayerPeer.new()
	if door.create_server(port, 16, 4) == OK:
		_door = door
		door_opened.emit(door)
	else:
		_places = [] # guests will use the relay
	for knock in _waiting:
		_knock_for(knock)
	_waiting.clear()


func _knock_for(knock: Dictionary) -> void:
	_tell({"t": "try", "to": knock.guest, "at": _places})
	if _door:
		_knocks[knock.guest] = knock


## Knocks at the guests' addresses, and keeps the router from forgetting this port.
func _let_in(dt: float) -> void:
	if _door == null:
		return
	_remind -= dt
	if _remind <= 0.0 and _server:
		_remind = 10.0
		_door.host.socket_send(_server[0], _server[1], Stun.question(Crypto.new().generate_random_bytes(12)))
	for guest: int in _knocks.keys():
		var k: Dictionary = _knocks[guest]
		k.left -= dt
		k.next -= dt
		if k.left <= 0.0:
			_knocks.erase(guest)
		elif k.next <= 0.0:
			k.next = 0.1
			for goal: Array in k.goals:
				_door.host.socket_send(goal[0], goal[1], _knock(k.token))


# The guest's side ------------------------------------------------------------------------------

func _look_for_way(dt: float) -> void:
	_stun.poll(dt)
	if not _introduced:
		if _greeted and _stun.done:
			_introduced = true
			_tell({"t": "try", "at": _stun.places(), "token": _token})
			_knock_left = KNOCK_SECONDS + 2.0 # until the host answers
		return
	_knock_left -= dt
	_next_knock -= dt
	var socket := _stun.socket
	while socket.get_available_packet_count() > 0:
		if socket.get_packet() != _knock(_token):
			continue
		var ip := socket.get_packet_ip()
		var port := socket.get_packet_port()
		# The host's router may let in only addresses its own game has written to,
		# and it just wrote to this one, so the way is open in both directions.
		var own_port := socket.get_local_port()
		_stun.close()
		_stun = null
		way_found.emit(ip, port, own_port)
		return
	if _knock_left <= 0.0:
		use_relay()
	elif _next_knock <= 0.0:
		_next_knock = 0.1
		for goal: Array in _goals:
			socket.set_dest_address(goal[0], goal[1])
			socket.put_packet(_knock(_token))


## Starts like a packet for a player number that no lobby has, so that ENet, which
## owns the host's port, throws it away.
static func _knock(token: String) -> PackedByteArray:
	var packet := PackedByteArray([1, 1])
	packet.append_array(("KNOCK " + token).to_ascii_buffer())
	return packet
