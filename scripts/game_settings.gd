class_name GameSettings
extends RefCounted
## The player's own options, kept between runs.

const PATH := "user://settings.cfg"
const SAVED: Array[String] = ["sensitivity", "invert_y", "fov", "cockpit_view", "show_fps", "fullscreen",
	"best_lap", "volume", "render_scale", "antialias", "bloom", "pip", "mouse_deadzone", "stick_deadzone",
	"stick_sensitivity", "look_sensitivity", "skins", "invert_stick", "set_throttle", "vibration", "pad_layout", "show_help", "ship", "guns", "skill"]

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
var pip := "lag" ## or "lead"
var mouse_deadzone := 0.01
var stick_deadzone := 0.08
var stick_sensitivity := 1.0 ## turning the ship
var look_sensitivity := 1.0 ## looking around
var invert_stick := true ## pull back to climb, as Star Citizen does on a controller
var set_throttle := false ## controller throttle stays where it is put
var vibration := true
var pad_layout := "star citizen"
var pad_binds: Dictionary = Controls.LAYOUTS["star citizen"].duplicate()
var key_binds: Dictionary = Controls.KEYBOARD.duplicate()
var show_help := true
var best_lap := 0.0
# The last choices made in the menu
var ship := "skua"
var skins := {"skua": "arctic", "kestrel": "arctic", "condor": "arctic"}
var guns: Array[String] = ["pulse", "pulse", "pulse", "pulse"]
var skill := "rookie"
var path := PATH


func load_file() -> void:
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return
	for key in SAVED:
		var value: Variant = file.get_value("game", key, get(key))
		if typeof(value) == typeof(get(key)) and key not in ["guns", "skins"]:
			set(key, value)
	var saved_guns: Array = file.get_value("game", "guns", [])
	for i in mini(saved_guns.size(), 4):
		if saved_guns[i] in Blaster.IDS:
			guns[i] = saved_guns[i]
	_load_binds(file, "skins", skins)
	_load_binds(file, "pad_binds", pad_binds)
	_load_binds(file, "key_binds", key_binds)
	if pip not in ["lag", "lead"]:
		pip = "lag"
	mouse_deadzone = clampf(mouse_deadzone, 0.0, 0.3)
	stick_deadzone = clampf(stick_deadzone, 0.0, 0.4)
	stick_sensitivity = clampf(stick_sensitivity, 0.3, 1.5)
	look_sensitivity = clampf(look_sensitivity, 0.3, 2.0)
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
	file.set_value("game", "pad_binds", pad_binds)
	file.set_value("game", "key_binds", key_binds)
	file.save(path)


static func _load_binds(file: ConfigFile, key: String, into: Dictionary) -> void:
	var saved: Variant = file.get_value("game", key, {})
	if saved is Dictionary:
		for action: String in into:
			if saved.get(action) is String:
				into[action] = saved[action]


## The guns for this ship's slots.
func loadout() -> Array[String]:
	return guns.slice(0, ShipStats.by_id(ship).gun_slots.size())


func skin(ship_id: String) -> Dictionary:
	return Skins.find(ship_id, skins[ship_id])
