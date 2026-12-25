class_name GunMarks
extends Control
## Numbers at the guns of the ship in the hangar, with the one being chosen lit.

var chosen := 0
var _stage: Stage
var _count := 0


func _init(stage: Stage, count: int) -> void:
	_stage = stage
	_count = count
	mouse_filter = MOUSE_FILTER_IGNORE


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or _stage == null or not _stage.visible:
		return
	for i in _count:
		var at := _stage.gun_at(i)
		if camera.is_position_behind(at):
			continue
		var on := i == chosen or chosen == _count # the last row is for all of them
		var gun := camera.unproject_position(at)
		var tag := gun + Vector2(0, 92)
		var color := Look.ORANGE if on else Color(Look.TEXT, 0.7)
		draw_arc(gun, 9, 0, TAU, 24, color, 2.5, true)
		draw_line(gun + Vector2(0, 11), tag - Vector2(0, 20), color, 2.0, true)
		draw_style_box(Look.plate(Look.ORANGE if on else Color(0.035, 0.055, 0.095, 0.85), 20, color, 2), Rect2(tag - Vector2(20, 20), Vector2(40, 40)))
		Look.write(self, "%d" % (i + 1), Rect2(tag - Vector2(20, 20), Vector2(40, 40)), 23, Look.INK if on else Look.TEXT, Look.BOLD, 1)
