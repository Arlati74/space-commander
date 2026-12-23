class_name GameSettings
extends RefCounted
## The player's own options, kept between runs.

const PATH := "user://settings.cfg"
const SAVED: Array[String] = ["sensitivity", "invert_y", "fov", "cockpit_view", "show_fps", "fullscreen",
	"best_lap", "volume", "render_scale", "antialias", "bloom", "aim_assist", "show_help", "ship", "guns", "skill"]

var sensitivity := 1.0
var invert_y := false
var fov := 75.0
var cockpit_view := true
var show_fps := false
var fullscreen := true
var volume := 0.8
var render_scale := 1.0 ## 3D resolution as a share of the window
var antialias := 2 ## Viewport.MSAA value
var bloom := true
var aim_assist := true
var show_help := true
var best_lap := 0.0
# The last choices made in the menu
var ship := "skua"
var guns: Array[String] = ["pulse", "pulse", "pulse", "pulse"]
var skill := "rookie"
var path := PATH


func load_file() -> void:
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return
	for key in SAVED:
		var value: Variant = file.get_value("game", key, get(key))
		if typeof(value) == typeof(get(key)) and key != "guns":
			set(key, value)
	var saved_guns: Array = file.get_value("game", "guns", [])
	for i in mini(saved_guns.size(), 4):
		if saved_guns[i] in Blaster.IDS:
			guns[i] = saved_guns[i]
	if ship not in ShipStats.IDS:
		ship = "skua"
	if not AiPilot.SKILLS.has(skill):
		skill = "rookie"
	sensitivity = clampf(sensitivity, 0.2, 3.0)
	fov = clampf(fov, 60.0, 110.0)
	render_scale = clampf(render_scale, 0.5, 1.0)
	antialias = clampi(antialias, 0, 2)
	volume = clampf(volume, 0.0, 1.0)


func save_file() -> void:
	var file := ConfigFile.new()
	for key in SAVED:
		file.set_value("game", key, get(key))
	file.save(path)


## The guns for this ship's slots.
func loadout() -> Array[String]:
	return guns.slice(0, ShipStats.by_id(ship).gun_slots.size())
