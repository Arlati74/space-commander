class_name ScoreTable
extends Control
## The best ten pilots on one map, and the player's own place below them.

const ROW := 64.0

var kind := ""
var map := ""
var _scores: Scores
var _settings: GameSettings


func _init(scores: Scores, settings: GameSettings) -> void:
	_scores = scores
	_settings = settings
	mouse_filter = MOUSE_FILTER_IGNORE
	scores.arrived.connect(func(_board: String) -> void: queue_redraw())


func show_board(what: String, where: String) -> void:
	kind = what
	map = where
	queue_redraw()


func _draw() -> void:
	if kind == "":
		return
	var known := _scores.look_at("%s:%s" % [kind, Maps.course(map) if kind == "lap" else map])
	Look.write(self, Look.nice(Maps.title(map) if kind == "lap" else Planets.title(map)), Rect2(0, 0, size.x * 0.6, 70), 54, Look.TEXT, Look.HEAD)
	Look.write(self, Look.sentence(Scores.KINDS[kind]), Rect2(size.x * 0.6, 8, size.x * 0.4, 60), 28, Look.MUTE, Look.BODY, 2)
	var best := _scores.own(kind, map)
	if known.is_empty() or known.failed:
		_say("Loading..." if known.is_empty() else "No connection to the leaderboards right now")
		if best > 0.0:
			_row(10, "", "Your best", best, Look.TEXT)
		return
	if known.top.is_empty():
		_say("Nobody yet. Be the first!")
	for i: int in known.top.size():
		var row: Dictionary = known.top[i]
		if row.me:
			_mark(i)
		_row(i, "%d" % row.rank, row.name, row.value, Look.TEXT)
	var shown: bool = known.top.any(func(row: Dictionary) -> bool: return row.me)
	if shown:
		return
	if known.me:
		_mark(10)
		_row(10, "%d" % known.me.rank, _settings.username, known.me.value, Look.TEXT)
	elif best > 0.0:
		_row(10, "", "Your best" if _settings.share_scores else "Your best, not shared", best, Look.TEXT)
	else:
		_row(10, "", "You have no %s here yet" % {"score": "score", "run": "run", "lap": "lap"}[kind], 0.0, Look.MUTE)


func _say(text: String) -> void:
	Look.write(self, text, Rect2(0, size.y * 0.42, size.x, 60), 34, Look.MUTE, Look.BODY, 1)


func _line(i: int) -> float:
	var row := minf(ROW, (size.y - 100.0) / 11.4)
	return 88.0 + i * row + (row * 0.4 if i == 10 else 0.0)


func _mark(i: int) -> void:
	draw_style_box(Look.plate(Look.LIGHT), Rect2(-14, _line(i), size.x + 28, _line(1) - _line(0)))


func _row(i: int, rank: String, title: String, value: float, color: Color) -> void:
	var y := _line(i)
	var tall := _line(1) - _line(0)
	draw_rect(Rect2(0, y, size.x, 1), Color(1, 1, 1, 0.08))
	Look.write(self, rank, Rect2(0, y, 44, tall), 28, color if i < 3 else Look.MUTE, Look.BOLD, 2)
	Look.write(self, title, Rect2(76, y, size.x - 400, tall), 29, color, Look.BOLD if i < 3 else Look.BODY)
	if value > 0.0:
		Look.write(self, Scores.text_of(kind, value), Rect2(size.x - 300, y, 300, tall), 29, color, Look.BOLD, 2)
