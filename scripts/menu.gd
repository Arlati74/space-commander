class_name PauseMenu
extends Control
## The pause screen. Arrow keys or mouse; left and right change a value.

signal closed
signal changed
signal respawn
signal quit

const RESOLUTIONS := [240, 360, 480, 720]

var settings: GameSettings
var index := 0


func _init(game_settings: GameSettings) -> void:
	settings = game_settings
	visible = false


func rows() -> Array:
	return [
		["RESUME", ""],
		["RESET SHIP", ""],
		["VIEW", "COCKPIT" if settings.cockpit_view else "CHASE"],
		["MOUSE SENSITIVITY", "%.1f" % settings.sensitivity],
		["INVERT PITCH", _on(settings.invert_y)],
		["FIELD OF VIEW", "%d" % settings.fov],
		["PICTURE LINES", "%d" % settings.pixel_lines],
		["FULLSCREEN", _on(settings.fullscreen)],
		["SHOW FPS", _on(settings.show_fps)],
		["QUIT GAME", ""],
	]


func pointer_moved(at: Vector2) -> void:
	var row := _row_at(at)
	if row >= 0:
		index = row
	queue_redraw()


func pointer_pressed(at: Vector2) -> void:
	var row := _row_at(at)
	if row >= 0:
		index = row
		_use(-1 if rows()[row][1] != "" and at.x < size.x * 0.5 + 30 and at.x > size.x * 0.5 else 1, true)


func key_pressed(key: Key) -> void:
	match key:
		KEY_UP, KEY_W: index = posmod(index - 1, rows().size())
		KEY_DOWN, KEY_S: index = posmod(index + 1, rows().size())
		KEY_LEFT, KEY_A: _use(-1, false)
		KEY_RIGHT, KEY_D: _use(1, false)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: _use(1, true)
	queue_redraw()


func _use(way: int, pressed: bool) -> void:
	match index:
		0: if pressed: closed.emit()
		1: if pressed: respawn.emit()
		2: settings.cockpit_view = not settings.cockpit_view
		3: settings.sensitivity = clampf(snappedf(settings.sensitivity + way * 0.1, 0.1), 0.2, 3.0)
		4: settings.invert_y = not settings.invert_y
		5: settings.fov = clampf(settings.fov + way * 5, 60, 110)
		6: settings.pixel_lines = RESOLUTIONS[clampi(RESOLUTIONS.find(settings.pixel_lines) + way, 0, RESOLUTIONS.size() - 1)]
		7: settings.fullscreen = not settings.fullscreen
		8: settings.show_fps = not settings.show_fps
		9: if pressed: quit.emit()
	if index >= 2 and index <= 8:
		changed.emit()
	queue_redraw()


func _top() -> float:
	return floorf(size.y * 0.5 - rows().size() * 7.0 + 8.0)


func _row_at(at: Vector2) -> int:
	var row := floori((at.y - _top() + 3) / 14.0)
	return row if row >= 0 and row < rows().size() and absf(at.x - size.x * 0.5) < 130 else -1


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.02, 0.05, 0.72))
	var x := floorf(size.x * 0.5)
	var y := _top()
	PixelFont.draw(self, Vector2(x, y - 34), "PAUSED", Hud.WHITE, 0.5, 2)
	for i in rows().size():
		var row: Array = rows()[i]
		var on := i == index
		if on:
			draw_rect(Rect2(x - 130, y - 3, 260, 13), Color("0d5560"))
		var color := Hud.WHITE if on else Hud.ICE
		PixelFont.draw(self, Vector2(x - 122, y), row[0], color)
		if row[1] != "":
			PixelFont.draw(self, Vector2(x + 72, y), "< %s >" % row[1] if on else row[1], color, 0.5)
		y += 14


static func _on(value: bool) -> String:
	return "ON" if value else "OFF"
