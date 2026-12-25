class_name Scores
extends Node
## The leaderboards: sends this pilot's best results to the meeting point's service
## (see meeting/) and asks for the best of everyone. Without a connection nothing is
## lost: every best is kept in the settings and sent again next time.

signal arrived(board: String) ## an answer, or that there is none

const FRESH := 20.0 ## seconds an answer is shown without asking again
const KINDS := {"score": "BEST SCORE", "run": "LONGEST RUN", "lap": "FASTEST LAP"}

var boards := {} ## board -> {"at", "failed", "top", "me", "pilots"}; "at" is when it came
var _settings: GameSettings
var _sender := HTTPRequest.new()
var _asker := HTTPRequest.new()
var _to_send := false
var _forget := false
var _sent := "" ## what the service was last told
var _asked := "" ## the board being asked for
var _next := "" ## the one wanted after that


func _init(settings: GameSettings) -> void:
	_settings = settings
	for request: HTTPRequest in [_sender, _asker]:
		request.timeout = 10.0
		request.body_size_limit = 65536
		request.max_redirects = 0
		add_child(request)
	_sender.request_completed.connect(_was_sent)
	_asker.request_completed.connect(_answered)


static func address() -> String:
	return Internet.meeting().replace("wss://", "https://").replace("ws://", "http://") + "/scores"


static func text_of(kind: String, value: float) -> String:
	match kind:
		"run": return "%.1f KM" % (value / 1000.0)
		"lap": return Hud.clock_text(value)
	return grouped(roundi(value))


## 1234567 as 1 234 567
static func grouped(number: int) -> String:
	var digits := str(number)
	for i in range(digits.length() - 3, 0, -3):
		digits = digits.insert(i, " ")
	return digits


## This pilot's own best on a board, or 0.
func own(kind: String, map: String) -> float:
	match kind:
		"run": return _settings.best_run_on(map)
		"lap": return _settings.best_lap(map)
	return _settings.best_score_on(map)


# Sending ---------------------------------------------------------------------------

## Call it whenever a best, the name or the choice to share may have changed.
func share() -> void:
	if not Internet.available() or _settings.username == "" or _in_a_test():
		return
	if _settings.share_scores:
		_forget = false
		_to_send = true
	elif _settings.pilot_key != "":
		_to_send = false
		_forget = true
	_send()


## Tests run the game from a script of their own. What they fly must not reach the
## real leaderboards.
func _in_a_test() -> bool:
	return is_inside_tree() and get_tree().get_script() != null and not OS.has_environment("SPACE_COMMANDER_MEETING")


func _send() -> void:
	if _sender.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED or not is_inside_tree():
		return
	if _forget:
		_sent = ""
		if _sender.request(address(), ["X-Pilot: " + _settings.pilot_key], HTTPClient.METHOD_DELETE) != OK:
			_forget = false
		return
	if not _to_send:
		return
	_to_send = false
	var results := {}
	for map in Planets.IDS:
		for kind: String in ["score", "run"]:
			if own(kind, map) >= 1.0:
				results["%s:%s" % [kind, map]] = own(kind, map)
	for map in Maps.IDS:
		if own("lap", map) > 0.0:
			results["lap:" + Maps.course(map)] = own("lap", map)
	if results.is_empty():
		return
	if _settings.pilot_key == "":
		_settings.pilot_key = Crypto.new().generate_random_bytes(16).hex_encode()
		_settings.save_file()
	var body := JSON.stringify({"key": _settings.pilot_key, "name": _settings.username, "scores": results})
	if body == _sent:
		return
	if _sender.request(address(), ["Content-Type: application/json"], HTTPClient.METHOD_POST, body) == OK:
		_sent = body


func _was_sent(result: int, status: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	var fine := result == HTTPRequest.RESULT_SUCCESS and status == 200
	if _forget and _sent == "":
		_forget = false
		if fine:
			_settings.pilot_key = "" # a new start, should they share again
			_settings.save_file()
	elif not fine:
		_sent = "" # so that the next call tries again
	if fine: # the boards may look different now
		boards.clear()
		if _next == "" and _asked == "":
			arrived.emit("")
	_send.call_deferred()


# Asking ----------------------------------------------------------------------------

## What is known of a board right now. Asks for it if that is nothing, or old;
## `arrived` tells when there is more.
func look_at(board: String) -> Dictionary:
	var known: Dictionary = boards.get(board, {})
	if known.is_empty() or Time.get_ticks_msec() / 1000.0 - known.at > FRESH:
		if _asked == "":
			_ask(board)
		elif _asked != board:
			_next = board
	return known


func _ask(board: String) -> void:
	_asked = board
	var headers: PackedStringArray = ["X-Pilot: " + _settings.pilot_key] if _settings.pilot_key else []
	if _asker.request(address() + "?board=" + board.uri_encode(), headers) != OK:
		_answered.call_deferred(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray())


func _answered(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var board := _asked
	_asked = ""
	var said: Variant = JSON.parse_string(body.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS and status == 200 else null
	var read := _read(said)
	read.at = Time.get_ticks_msec() / 1000.0
	boards[board] = read
	if _next != "":
		_ask(_next)
		_next = ""
	arrived.emit(board)


## Only what has the right shape gets through.
static func _read(said: Variant) -> Dictionary:
	if not said is Dictionary or not said.get("top") is Array:
		return {"failed": true}
	var top: Array[Dictionary] = []
	for row: Variant in said.top.slice(0, 10):
		if row is Dictionary and row.get("name") is String and row.get("value") is float and row.get("rank") is float:
			top.append({"rank": int(row.rank), "name": Net.clean(row.name), "value": row.value, "me": row.get("me") == true})
	var me := {}
	var mine: Variant = said.get("me")
	if mine is Dictionary and mine.get("rank") is float and mine.get("value") is float:
		me = {"rank": int(mine.rank), "value": mine.value}
	var pilots: Variant = said.get("pilots")
	return {"failed": false, "top": top, "me": me, "pilots": int(pilots) if pilots is float else top.size()}
