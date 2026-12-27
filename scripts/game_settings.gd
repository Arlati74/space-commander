class_name GameSettings
extends RefCounted
## The player's own options, kept between runs.

const PATH := "user://settings.cfg"
const PLAIN_GUNS := ["pulse", "pulse", "pulse", "pulse"]
const SAVED: Array[String] = ["sensitivity", "invert_y", "fov", "cockpit_view", "chase_follow", "show_fps", "fullscreen",
	"volume", "render_scale", "antialias", "bloom", "pip", "mouse_deadzone", "stick_deadzone",
	"stick_sensitivity", "look_sensitivity", "frame_rate", "skins", "won_skins", "colors", "invert_stick", "set_throttle", "key_throttle", "mouse_rolls", "rumble", "pad_layout", "show_help", "ship", "guns", "skill", "operation", "level", "wingmen", "last_mode", "last_map", "foe", "music", "username", "best_run", "best_score", "number", "realistic", "launch_scene", "share_scores", "show_online", "pilot_key"]

const FRAME_RATES: Array[int] = [60, 120, 144, 165, 240, 0]

## 3D resolution, smooth edges and glow, chosen together
const QUALITY := {"low": [0.5, 0, false], "medium": [0.75, 1, true], "high": [1.0, 2, true]}

var sensitivity := 1.0
var invert_y := false
var fov := 75.0
var cockpit_view := true
var chase_follow := 0.5 ## how strictly the view from behind turns with the ship; at 1 it never lags
var show_fps := false
var fullscreen := true
var volume := 0.8
var music := 0.6 ## in the menus
var render_scale := 1.0 ## 3D resolution as a share of the window
var antialias := 2 ## Viewport.MSAA value
var bloom := true
var realistic := false ## textures and shadows instead of the clean low-poly look
var launch_scene := true ## the pilot climbs aboard before a match
var frame_rate := 120 ## 0 follows the screen
var pip := "lag" ## or "lead"
var mouse_deadzone := 0.01
var stick_deadzone := 0.08
var stick_sensitivity := 1.0 ## turning the ship
var look_sensitivity := 1.0 ## looking around
var invert_stick := true ## pull back to climb, as Star Citizen does on a controller
var set_throttle := false ## controller throttle stays where it is put
var key_throttle := false ## the same on the keyboard
var mouse_rolls := false ## moving the mouse sideways rolls the ship instead of turning it
var rumble := 1.0 ## how hard the controller shakes; 0 is off
var pad_layout := "standard"
var pad_binds: Dictionary = Controls.LAYOUTS["standard"].duplicate()
var key_binds: Dictionary = Controls.KEYBOARD.duplicate()
## The player's own controls, kept while they try a preset: see Controls.step_preset.
var own_pad := {}
var own_keys := {}
var show_help := true
var best_laps := {} ## course of a map -> seconds
var best_runs := {} ## planet -> metres flown low without a crash
var best_scores := {} ## planet -> most points in one such run
# Until 0.19 all planets shared these. Which one they came from was not saved, so they are only kept.
var best_run := 0.0
var best_score := 0
var number := 0 ## painted on the ship; 0 is none
var share_scores := true ## bests go to the online leaderboards
var show_online := true ## others see this pilot in the list of who is online
var pilot_key := "" ## says who this is there, and is told to nobody else
var username := "" ## empty until the player has chosen one
# The last choices made in the menu
var ship := "skua"
var skins := {"skua": "arctic", "kestrel": "arctic", "condor": "arctic"}
var colors := {"skua": Paint.NONE.duplicate(), "kestrel": Paint.NONE.duplicate(), "condor": Paint.NONE.duplicate()} ## three for each decal, "" for its own
var guns := {"skua": PLAIN_GUNS.duplicate(), "kestrel": PLAIN_GUNS.duplicate(), "condor": PLAIN_GUNS.duplicate()} ## four for each ship, however many it carries
var skill := "rookie"
var operation := Missions.LATEST ## the last mission flown alone
var level := Mission.LEVEL ## of it, and how many wingmen came along
var wingmen := 2
var foe := "random" ## the ship the AI flies in a duel
var last_mode := "duel" ## what was flown last, for the quick play button: duel, mission, low or free
var last_map := "random"
var won_skins: Array[String] = [] ## decals won from the best opponents
var trying := "" ## a decal that is only being looked at on the paint page; not saved
var path := PATH


func load_file() -> void:
	_bring_old_file()
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return
	for key in SAVED:
		var value: Variant = file.get_value("game", key, get(key))
		if typeof(value) == typeof(get(key)) and key not in ["guns", "skins", "won_skins", "colors"]:
			set(key, value)
	var saved_guns: Variant = file.get_value("game", "guns", {})
	for id: String in guns:
		# Up to 0.58 all ships shared one list.
		var theirs: Variant = saved_guns.get(id) if saved_guns is Dictionary else saved_guns
		for i in mini(theirs.size(), 4) if theirs is Array else 0:
			if theirs[i] in Blaster.IDS:
				guns[id][i] = theirs[i]
	_load_binds(file, "skins", skins)
	var saved_wins: Variant = file.get_value("game", "won_skins", [])
	for id: String in ShipStats.IDS:
		for skill: String in Skins.PRIZES[id]:
			if saved_wins is Array and Skins.PRIZES[id][skill].id in saved_wins:
				won_skins.append(Skins.PRIZES[id][skill].id)
		if not owns_skin(id, skins[id]):
			skins[id] = Skins.BY_SHIP[id][0].id
	var saved_colors: Variant = file.get_value("game", "colors", {})
	if saved_colors is Dictionary:
		for id: String in colors:
			colors[id] = Paint.check(saved_colors.get(id))
	# Until 0.44 rumble was only on or off.
	if not file.has_section_key("game", "rumble") and file.get_value("game", "vibration", true) is bool and not file.get_value("game", "vibration", true):
		rumble = 0.0
	# Until 0.8.1 the left stick turned the ship.
	var old_sticks: bool = not file.has_section_key("game", "right_stick_turns")
	if old_sticks:
		pad_binds = Controls.mirrored(Controls.LAYOUTS["standard"])
		if pad_layout == "star citizen":
			pad_layout = "standard"
	_load_binds(file, "pad_binds", pad_binds)
	_load_binds(file, "key_binds", key_binds)
	_update_binds(file)
	own_pad = _load_own(file, "own_pad", Controls.preset_state("standard", true))
	own_keys = _load_own(file, "own_keys", Controls.preset_state("standard", false))
	if old_sticks and pad_layout == "custom" and pad_binds.yaw_left.begins_with("axis:0"):
		pad_binds = Controls.mirrored(pad_binds)
	# Until 0.9 the right stick rolled the ship.
	if not file.has_section_key("game", "left_stick_rolls"):
		_roll_on_left_stick()
	var laps: Variant = file.get_value("game", "best_laps", {"relay": file.get_value("game", "best_lap", 0.0)})
	if laps is Dictionary:
		for map in Maps.IDS:
			var id := Maps.course(map)
			if laps.get(id) is float and laps[id] > 0.0:
				best_laps[id] = laps[id]
	var runs: Variant = file.get_value("game", "best_runs", {})
	var scores: Variant = file.get_value("game", "best_scores", {})
	for id in Planets.IDS:
		if runs is Dictionary and runs.get(id) is float and runs[id] > 0.0:
			best_runs[id] = runs[id]
		if scores is Dictionary and scores.get(id) is int and scores[id] > 0:
			best_scores[id] = scores[id]
	username = Net.clean(username)
	if pilot_key.length() != 32 or not pilot_key.is_valid_hex_number():
		pilot_key = ""
	number = clampi(number, 0, Skins.HIGHEST)
	best_run = maxf(best_run, 0.0)
	best_score = maxi(best_score, 0)
	if pip not in ["lag", "lead"]:
		pip = "lag"
	mouse_deadzone = clampf(mouse_deadzone, 0.0, 0.3)
	stick_deadzone = clampf(stick_deadzone, 0.0, 0.4)
	stick_sensitivity = clampf(stick_sensitivity, 0.3, 1.5)
	look_sensitivity = clampf(look_sensitivity, 0.3, 2.0)
	rumble = clampf(rumble, 0.0, 1.0)
	if frame_rate not in FRAME_RATES:
		frame_rate = 120
	if ship not in ShipStats.IDS:
		ship = "skua"
	if not AiPilot.SKILLS.has(skill):
		skill = "rookie"
	if not operation in Missions.IDS:
		operation = Missions.LATEST
	if not level in Mission.LEVELS:
		level = Mission.LEVEL
	wingmen = clampi(wingmen, 0, Mission.SEATS - 1)
	sensitivity = clampf(sensitivity, 0.2, 3.0)
	fov = clampf(fov, 60.0, 110.0)
	chase_follow = clampf(chase_follow, 0.0, 1.0)
	render_scale = clampf(render_scale, 0.5, 1.0)
	antialias = clampi(antialias, 0, 2)
	volume = clampf(volume, 0.0, 1.0)
	music = clampf(music, 0.0, 1.0)
	if foe not in ShipStats.IDS:
		foe = "random"
	if last_mode not in ["duel", "mission", "low", "free"]:
		last_mode = "duel"
	if last_map not in (Planets.IDS if last_mode == "low" else Maps.IDS):
		last_map = Planets.RANDOM if last_mode == "low" else "random"


## The game was once called Winter Game, and its settings were kept under that name.
func _bring_old_file() -> void:
	if path != PATH or FileAccess.file_exists(path):
		return
	var old := OS.get_user_data_dir().get_base_dir().path_join("Winter Game/settings.cfg")
	if FileAccess.file_exists(old):
		DirAccess.copy_absolute(old, ProjectSettings.globalize_path(path))


## The preset the picture settings match, or "custom".
func quality() -> String:
	for id: String in QUALITY:
		if QUALITY[id] == [render_scale, antialias, bloom]:
			return id
	return "custom"


func step_quality(way: int) -> void:
	var ids := QUALITY.keys()
	var now := ids.find(quality())
	var next: Array = QUALITY[ids[posmod(now + way, ids.size())] if now >= 0 else "high"]
	render_scale = next[0]
	antialias = next[1]
	bloom = next[2]


## Puts some settings back to how a new player finds them.
func restore(keys: Array) -> void:
	var fresh := GameSettings.new()
	for key: String in keys:
		set(key, fresh.get(key))


func best_lap(map_id: String) -> float:
	return best_laps.get(Maps.course(map_id), 0.0)


func best_run_on(planet: String) -> float:
	return best_runs.get(planet, 0.0)


func best_score_on(planet: String) -> int:
	return best_scores.get(planet, 0)


## Remembers a low run if it was the longest or the best paid on its planet. True if so.
func keep_run(planet: String, metres: float, points: int) -> bool:
	var longer := metres > best_run_on(planet)
	var better := points > best_score_on(planet)
	if longer:
		best_runs[planet] = metres
	if better:
		best_scores[planet] = points
	return longer or better


## What other players need to know about this one.
func player() -> Dictionary:
	return {"name": username, "ship": ship, "guns": Array(loadout()), "skin": skins[ship], "colors": colors[ship].duplicate(), "number": number}


func save_file() -> void:
	var file := ConfigFile.new()
	for key in SAVED:
		file.set_value("game", key, get(key))
	file.set_value("game", "best_laps", best_laps)
	file.set_value("game", "best_runs", best_runs)
	file.set_value("game", "best_scores", best_scores)
	file.set_value("game", "pad_binds", pad_binds)
	file.set_value("game", "right_stick_turns", true)
	file.set_value("game", "left_stick_rolls", true)
	file.set_value("game", "key_binds", key_binds)
	file.set_value("game", "own_pad", own_pad)
	file.set_value("game", "own_keys", own_keys)
	file.save(path)


## Controls put aside earlier, or nothing. `like` has every part they must have.
static func _load_own(file: ConfigFile, key: String, like: Dictionary) -> Dictionary:
	var saved: Variant = file.get_value("game", key, {})
	if not saved is Dictionary or not saved.get("binds") is Dictionary:
		return {}
	var own := like.duplicate(true)
	for part: String in own:
		if part == "binds":
			for action: String in own.binds:
				if saved.binds.get(action) is String:
					own.binds[action] = saved.binds[action]
		elif saved.get(part) is bool:
			own[part] = saved[part]
	return own


static func _load_binds(file: ConfigFile, key: String, into: Dictionary) -> void:
	var saved: Variant = file.get_value("game", key, {})
	if saved is Dictionary:
		for action: String in into:
			if saved.get(action) is String:
				into[action] = saved[action]


## Brings bindings saved before 0.5 up to date: looking around became a hold.
func _update_binds(file: ConfigFile) -> void:
	var old_keys: Variant = file.get_value("game", "key_binds", {})
	if old_keys is Dictionary and not old_keys.has("look") and old_keys.get("modifier") is String:
		key_binds.look = old_keys.modifier
	if Controls.LAYOUTS.has(pad_layout):
		pad_binds = Controls.LAYOUTS[pad_layout].duplicate()
		return
	var old_pad: Variant = file.get_value("game", "pad_binds", {})
	if not old_pad is Dictionary:
		return
	if not old_pad.has("target"):
		pad_binds.target = ""
	if not old_pad.has("look"):
		_free_the_stick()
	if not old_pad.has("target"):
		pad_binds.target = _free_button()


func _roll_on_left_stick() -> void:
	var used := pad_binds.values()
	if pad_binds.roll_left == "m|axis:2-" and pad_binds.roll_right == "m|axis:2+" and "m|axis:0-" not in used and "m|axis:0+" not in used:
		pad_binds.roll_left = "m|axis:0-"
		pad_binds.roll_right = "m|axis:0+"


func _free_the_stick() -> void:
	pad_binds.look = ""
	if not pad_binds.values().any(func(b: String) -> bool: return b.begins_with("m|")) and pad_binds.modifier == "btn:2":
		pad_binds.modifier = ""
	for action: String in ["left", "right", "up", "down"]:
		var bare: String = pad_binds[action].trim_prefix("m|")
		for way in Controls.LOOK:
			if pad_binds[way] == bare: # the stick no longer has to be shared
				pad_binds[action] = bare
	if Controls.LOOK.all(func(way: String) -> bool: return pad_binds[way] == ""):
		for way in Controls.LOOK:
			pad_binds[way] = Controls.mirrored(Controls.LAYOUTS["standard"])[way]
	pad_binds.look = _free_button()


func _free_button() -> String:
	for button: String in ["btn:2", "btn:3", "btn:8"]:
		if button not in pad_binds.values():
			return button
	return ""


## The guns in the slots of a ship, or of the chosen one.
func loadout(ship_id := ship) -> Array[String]:
	var out: Array[String] = []
	out.assign(guns[ship_id].slice(0, ShipStats.by_id(ship_id).gun_slots.size()))
	return out


## How the ship looks: its decal in the player's colours, with their number.
func skin(ship_id: String) -> Dictionary:
	return Skins.look(Skins.find(ship_id, skins[ship_id]), colors[ship_id], number)


## As on the paint page, where decals that are not won yet can be looked at.
func shown_skin(ship_id: String) -> Dictionary:
	return Skins.look(Skins.find(ship_id, trying if trying else skins[ship_id]), colors[ship_id], number)


## The three colours that decal has by itself.
func shown_own(ship_id: String) -> Array:
	return Skins.find(ship_id, trying if trying else skins[ship_id]).swatch


func owns_skin(ship_id: String, id: String) -> bool:
	return Skins.prize_for(ship_id, id) == "" or id in won_skins


## `any` also stops at decals that are not won yet, to look at them.
func step_skin(ship_id: String, way: int, any := false) -> void:
	var next := Skins.step(ship_id, trying if trying else skins[ship_id], way)
	while not any and not owns_skin(ship_id, next):
		next = Skins.step(ship_id, next, way)
	trying = "" if owns_skin(ship_id, next) else next
	if trying == "":
		skins[ship_id] = next


## After beating an AI: the decal that wins, or nothing if it has none or it was won before.
func win_skin(ship_id: String, beaten: String) -> Dictionary:
	var prize: Dictionary = Skins.PRIZES[ship_id].get(beaten, {})
	if prize.is_empty() or prize.id in won_skins:
		return {}
	won_skins.append(prize.id)
	save_file()
	return prize
