class_name OnlineList
extends Control
## Who is online and what they are doing, on the title page. Draws nothing
## without a connection.

const ROW := 70.0
const ROWS := 5

var _online: Online


func _init(online: Online) -> void:
	_online = online
	size = Vector2(380, 92 + ROWS * ROW + 50)
	mouse_filter = MOUSE_FILTER_IGNORE
	online.changed.connect(queue_redraw)


## "In an open lobby", or "Duel, Shattered Dome".
static func _words(p: Dictionary) -> String:
	var parts := Online.words(p.doing, p.place).split(": ")
	return Look.sentence(parts[0]) + (", " + Look.nice(parts[1]) if parts.size() > 1 else "")


func _draw() -> void:
	if not _online.known:
		return
	var others := _online.pilots.filter(func(p: Dictionary) -> bool: return p.id != _online.you)
	var seen := _online.pilots.size() > others.size() # this pilot is in the list
	var shown := _online.pilots.filter(func(p: Dictionary) -> bool: return p.id == _online.you) + others
	shown = shown.slice(0, ROWS)
	var more := _online.count - shown.size()
	var note := "and %d more" % more if more > 0 else "Nobody else right now" if seen and others.is_empty() else ""
	if not seen:
		note = ("%s.  " % note if note else "") + "You are hidden"
	var tall := 92 + shown.size() * ROW + (44 if note else 4)
	draw_style_box(Look.plate(Color(0.035, 0.055, 0.095, 0.78), 8, Color(1, 1, 1, 0.08), 1), Rect2(0, 0, size.x, tall))
	draw_circle(Vector2(36, 46), 7, Look.GOOD, true, -1, true)
	Look.write(self, "%d online" % _online.count, Rect2(58, 16, 290, 60), 30, Look.TEXT, Look.BOLD)
	var y := 84.0
	for p: Dictionary in shown:
		var me: bool = p.id == _online.you
		Look.write(self, p.name, Rect2(28, y, size.x - 56, 34), 26, Look.TEXT, Look.BOLD)
		Look.write(self, "You" if me else _words(p), Rect2(28, y + 31, size.x - 56, 28), 21, Look.MUTE)
		y += ROW
	if note:
		Look.write(self, note, Rect2(28, y - 2, size.x - 56, 34), 21, Look.FAINT)
