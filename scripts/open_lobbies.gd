class_name OpenLobbies
extends Node
## The lobbies whose host lets anyone join, as the meeting point lists them
## (see meeting/). Asks again and again while someone is looking.

signal changed

const EVERY := 4.0

var lobbies: Array[Dictionary] = [] ## code, uid, v, name, mode, map, size, players, locked, playing

var _asker := HTTPRequest.new()
var _on := false
var _left := 0.0


func _init() -> void:
	_asker.timeout = 8.0
	_asker.body_size_limit = 65536
	_asker.max_redirects = 0
	add_child(_asker)
	_asker.request_completed.connect(_answered)


func search(on: bool) -> void:
	if on == _on or not Internet.available():
		return
	_on = on
	_left = 0.0
	lobbies.clear()
	_asker.cancel_request()


func _process(dt: float) -> void:
	if not _on or _asker.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_left -= dt
	if _left <= 0.0:
		_left = EVERY
		_asker.request(Internet.meeting().replace("wss://", "https://").replace("ws://", "http://") + "/lobbies")


## If there is no answer, the last one stays for now: joining will tell.
func _answered(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if not _on or result != HTTPRequest.RESULT_SUCCESS or status != 200:
		return
	var now := read(JSON.parse_string(body.get_string_from_utf8()))
	if now != lobbies:
		lobbies = now
		changed.emit()


## Only what has the right shape gets through.
static func read(said: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not said is Dictionary or not said.get("lobbies") is Array:
		return out
	for l: Variant in said.lobbies.slice(0, 30):
		if not l is Dictionary or not l.get("code") is String or not l.get("name") is String or not l.get("map") is String or not l.get("mode") in Net.MODES \
				or not ["uid", "v", "size", "players"].all(func(key: String) -> bool: return l.get(key) is float):
			continue
		var code := Internet.read_code(l.code)
		var called := Net.clean(l.name, 26)
		if code == "" or called == "" or not int(l.size) in range(1, Net.MAX_TEAM + 1):
			continue
		out.append({"code": code, "uid": int(l.uid), "v": int(l.v), "name": called, "mode": l.mode, "map": l.map, "size": int(l.size), "players": int(l.players),
			"locked": l.get("locked") == true, "playing": l.get("playing") == true})
	return out
