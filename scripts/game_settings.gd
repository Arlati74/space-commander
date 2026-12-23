class_name GameSettings
extends RefCounted
## The player's own options, kept between runs.

const PATH := "user://settings.cfg"

var sensitivity := 1.0
var invert_y := false
var pixel_lines := 360 ## target height of the picture in pixels
var fov := 75.0
var cockpit_view := true
var show_fps := false
var fullscreen := true
var best_lap := 0.0
var path := PATH


func load_file() -> void:
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return
	sensitivity = clampf(file.get_value("game", "sensitivity", sensitivity), 0.2, 3.0)
	invert_y = file.get_value("game", "invert_y", invert_y)
	pixel_lines = clampi(file.get_value("game", "pixel_lines", pixel_lines), 180, 720)
	fov = clampf(file.get_value("game", "fov", fov), 60.0, 110.0)
	cockpit_view = file.get_value("game", "cockpit_view", cockpit_view)
	show_fps = file.get_value("game", "show_fps", show_fps)
	fullscreen = file.get_value("game", "fullscreen", fullscreen)
	best_lap = file.get_value("game", "best_lap", best_lap)


func save_file() -> void:
	var file := ConfigFile.new()
	for key: String in ["sensitivity", "invert_y", "pixel_lines", "fov", "cockpit_view", "show_fps", "fullscreen", "best_lap"]:
		file.set_value("game", key, get(key))
	file.save(path)
