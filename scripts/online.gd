class_name Online
extends Node
## Who is playing right now, and what: tells the meeting point's service (see
## meeting/) what this pilot does, and hears about everyone else while the list is
## on screen. The launcher shows the same list.

signal changed

const LOOK := 1.0 ## seconds between looks at what the pilot is doing
const STILL_HERE := 120.0 ## seconds between signs of life
const ANSWER_SECONDS := 10.0

var pilots: Array[Dictionary] = [] ## id, name, doing, place; whoever came last is first
var count := 0 ## may be more than are in `pilots`
var you := "" ## this pilot's id in the list
var known := false ## the list is up to date
var activity: Callable ## gives [doing, place, whether the list is on screen]

var _settings: GameSettings
var _line: WebSocketPeer
var _said := ""
var _look := 0.0
var _still := 0.0
var _silence := 0.0
var _retry := 0.0
var _wait := 5.0


func _init(settings: GameSettings) -> void:
	_settings = settings


## What someone is doing, in words. Newer games may do things this one does not know.
static func words(doing: String, place: String) -> String:
	var what: String = {"menu": "IN THE MENU", "lobby": "IN A LOBBY", "open": "IN AN OPEN LOBBY", "ai": "DUEL VS AI", "duel": "DUEL", "brawl": "FREE FOR ALL", "mission": "ON A MISSION", "race": "RACE", "chase": "CHASE",
		"low": "LOW FLYING", "free": "FREE FLIGHT", "watch": "WATCHING A MATCH"}.get(doing, "PLAYING")
	return "%s: %s" % [what, place] if place else what


func _process(dt: float) -> void:
	if not activity.is_valid() or not Internet.available() or _settings.username == "" or _in_a_test():
		return
	if _line == null:
		_retry -= dt
		if _retry <= 0.0:
			_call()
		return
	_line.poll()
	match _line.get_ready_state():
		WebSocketPeer.STATE_CONNECTING:
			_silence += dt
			if _silence > ANSWER_SECONDS:
				_lost()
		WebSocketPeer.STATE_OPEN:
			while _line.get_available_packet_count() > 0:
				_hear(_line.get_packet().get_string_from_utf8())
			_look -= dt
			_still -= dt
			if _look <= 0.0:
				_look = LOOK
				_tell()
		WebSocketPeer.STATE_CLOSED:
			_lost()


## As for the leaderboards: what tests do must not show up for real players.
func _in_a_test() -> bool:
	return get_tree().get_script() != null and not OS.has_environment("SPACE_COMMANDER_MEETING")


func _call() -> void:
	_line = WebSocketPeer.new()
	_said = ""
	_silence = 0.0
	_look = 0.0
	if _line.connect_to_url(Internet.meeting() + "/online") != OK:
		_lost()


func _lost() -> void:
	_line = null
	_retry = _wait * randf_range(0.8, 1.2) # not everyone at once
	_wait = minf(_wait * 2.0, 300.0)
	if known:
		known = false
		changed.emit()


func _tell() -> void:
	var now: Array = activity.call()
	var said := JSON.stringify({"name": _settings.username if _settings.show_online else "", "doing": now[0], "place": now[1], "looking": now[2]})
	if said == _said and _still > 0.0:
		return
	_still = STILL_HERE
	# While looking, the answer to saying it again is the list
	_line.send_text("ping" if said == _said and not now[2] else said)
	_said = said


func _hear(text: String) -> void:
	_wait = 5.0
	if text == "pong":
		return
	var said: Variant = JSON.parse_string(text)
	if not said is Dictionary or not said.get("pilots") is Array or not said.get("count") is float:
		return
	pilots = read(said.pilots)
	count = maxi(int(said.count), pilots.size())
	you = str(said.get("you"))
	known = true
	changed.emit()


## Only what has the right shape gets through.
static func read(said: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: Variant in said.slice(0, 50):
		if p is Dictionary and ["id", "name", "doing", "place"].all(func(key: String) -> bool: return p.get(key) is String) and Net.clean(p.name) != "":
			out.append({"id": p.id, "name": Net.clean(p.name), "doing": p.doing, "place": Net.clean(p.place, 24)})
	return out
