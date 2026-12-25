class_name OnlineList
extends Control
## Who is online and what they are doing, on the title page. Draws nothing
## without a connection.

const ROW := 62.0
const ROWS := 6

var _online: Online


func _init(online: Online) -> void:
	_online = online
	size = Vector2(440, 92 + ROWS * ROW + 40)
	mouse_filter = MOUSE_FILTER_IGNORE
	online.changed.connect(queue_redraw)


func _draw() -> void:
	if not _online.known:
		return
	var others := _online.pilots.filter(func(p: Dictionary) -> bool: return p.id != _online.you)
	var seen := _online.pilots.size() > others.size() # this pilot is in the list
	var shown := _online.pilots.filter(func(p: Dictionary) -> bool: return p.id == _online.you) + others
	shown = shown.slice(0, ROWS)
	var more := _online.count - shown.size()
	var note := "AND %d MORE" % more if more > 0 else "NOBODY ELSE RIGHT NOW" if seen and others.is_empty() else ""
	if not seen:
		note = ("%s.  " % note if note else "") + "YOU ARE HIDDEN"
	var tall := 74 + shown.size() * ROW + (40 if note else 6)
	draw_style_box(Ui.box(Ui.PANEL), Rect2(-tall * Ui.SLANT * 0.5, 0, size.x, tall)) # the top stays in place, however long it is
	var lean := func(y: float) -> float: return -y * Ui.SLANT
	draw_circle(Vector2(36 + lean.call(38), 38), 8, Hud.FRIEND)
	draw_string(Ui.TITLE, Vector2(58 + lean.call(50), 51), "%d ONLINE" % _online.count, HORIZONTAL_ALIGNMENT_LEFT, 340, 40, Ui.WHITE)
	var y := 74.0
	for p: Dictionary in shown:
		var me: bool = p.id == _online.you
		draw_string(Ui.STRONG, Vector2(30 + lean.call(y + 25), y + 26), p.name.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, 370, 30, Ui.ORANGE if me else Ui.WHITE)
		draw_string(Ui.STRONG, Vector2(30 + lean.call(y + 49), y + 50), "YOU" if me else Online.words(p.doing, p.place), HORIZONTAL_ALIGNMENT_LEFT, 370, 22, Ui.ICE)
		y += ROW
	if note:
		draw_string(Ui.STRONG, Vector2(30 + lean.call(y + 22), y + 22), note, HORIZONTAL_ALIGNMENT_LEFT, 370, 22, Ui.DIM)
