class_name ScoreTable
extends Control
## The best ten pilots on one map, and the player's own place below them.

const ROW := 52.0

var kind := ""
var map := ""
var _scores: Scores
var _settings: GameSettings


func _init(scores: Scores, settings: GameSettings) -> void:
	_scores = scores
	_settings = settings
	size = Vector2(1090, 740)
	mouse_filter = MOUSE_FILTER_IGNORE
	scores.arrived.connect(func(_board: String) -> void: queue_redraw())


func show_board(what: String, where: String) -> void:
	kind = what
	map = where
	queue_redraw()


func _draw() -> void:
	draw_style_box(Ui.box(Ui.PANEL), Rect2(Vector2.ZERO, size))
	if kind == "":
		return
	var known := _scores.look_at("%s:%s" % [kind, Maps.course(map) if kind == "lap" else map])
	draw_string(Ui.TITLE, Vector2(30 + _lean(62), 62), Maps.title(map) if kind == "lap" else Planets.title(map), HORIZONTAL_ALIGNMENT_LEFT, 600, 54, Ui.WHITE)
	draw_string(Ui.STRONG, Vector2(660 + _lean(62), 58), Scores.KINDS[kind], HORIZONTAL_ALIGNMENT_RIGHT, 300, 32, Ui.ORANGE)
	var best := _scores.own(kind, map)
	if known.is_empty() or known.failed:
		_say("LOADING..." if known.is_empty() else "NO CONNECTION TO THE LEADERBOARDS RIGHT NOW")
		if best > 0.0:
			_row(10, "", "YOUR BEST", best, Ui.ORANGE)
		return
	if known.top.is_empty():
		_say("NOBODY YET. BE THE FIRST!")
	for i: int in known.top.size():
		var row: Dictionary = known.top[i]
		if row.me:
			_mark(i)
		_row(i, "%d" % row.rank, row.name.to_upper(), row.value, Ui.ORANGE if row.me else Ui.WHITE if i < 3 else Ui.ICE)
	var shown: bool = known.top.any(func(row: Dictionary) -> bool: return row.me)
	if shown:
		return
	draw_line(Vector2(40 + _lean(618), 618), Vector2(930 + _lean(618), 618), Color(Ui.DIM, 0.5), 2.0)
	if known.me:
		_mark(10)
		_row(10, "%d" % known.me.rank, _settings.username.to_upper(), known.me.value, Ui.ORANGE)
	elif best > 0.0:
		_row(10, "", "YOUR BEST" if _settings.share_scores else "YOUR BEST, NOT SHARED", best, Ui.ORANGE)
	else:
		_row(10, "", "YOU HAVE NO %s HERE YET" % {"score": "SCORE", "run": "RUN", "lap": "LAP"}[kind], 0.0, Ui.DIM)


## The panel's own slant.
func _lean(y: float) -> float:
	return (size.y - y) * 0.143


func _say(text: String) -> void:
	draw_string(Ui.STRONG, Vector2(40 + _lean(340), 340), text, HORIZONTAL_ALIGNMENT_CENTER, 910, 38, Ui.DIM)


func _line(i: int) -> float:
	return 124.0 + i * ROW + (14.0 if i == 10 else 0.0)


func _mark(i: int) -> void:
	draw_style_box(Ui.box(Ui.PANEL_LIGHT), Rect2(26 + _lean(_line(i)), _line(i) - 37, 920, 48))


func _row(i: int, rank: String, title: String, value: float, color: Color) -> void:
	var y := _line(i)
	draw_string(Ui.TITLE, Vector2(40 + _lean(y), y), rank, HORIZONTAL_ALIGNMENT_RIGHT, 70, 36, color)
	draw_string(Ui.STRONG, Vector2(144 + _lean(y), y), title, HORIZONTAL_ALIGNMENT_LEFT, 500, 36, color)
	if value > 0.0:
		draw_string(Ui.STRONG, Vector2(640 + _lean(y), y), Scores.text_of(kind, value), HORIZONTAL_ALIGNMENT_RIGHT, 290, 36, color)
