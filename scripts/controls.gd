class_name Controls
extends Node
## Bindings for controller and keyboard, and which of the two is in use.
##
## A binding is a short text: "key:87", "mouse:1", "btn:0", "axis:2+". On the
## controller, "m|" in front means "while the modifier is held". The look
## directions only count while "look" is held, and then nothing else uses that
## stick, so they may share it with another action.

signal pressed(action: String)
signal device_changed
signal captured(binding: String) ## "" when cancelled

const ACTIONS := [ ## id, name, opposite direction on the same stick
	["pitch_up", "PITCH UP", "pitch_down"], ["pitch_down", "PITCH DOWN", "pitch_up"],
	["yaw_left", "YAW LEFT", "yaw_right"], ["yaw_right", "YAW RIGHT", "yaw_left"],
	["roll_left", "ROLL LEFT", "roll_right"], ["roll_right", "ROLL RIGHT", "roll_left"],
	["forward", "FORWARD", "back"], ["back", "BACKWARD", "forward"],
	["left", "STRAFE LEFT", "right"], ["right", "STRAFE RIGHT", "left"],
	["up", "STRAFE UP", "down"], ["down", "STRAFE DOWN", "up"],
	["fire", "FIRE", ""], ["boost", "BOOST", ""], ["brake", "BRAKE", ""], ["couple", "COUPLED ON / OFF", ""],
	["look", "LOOK AROUND (HOLD)", ""],
	["look_left", "LOOK LEFT", "look_right"], ["look_right", "LOOK RIGHT", "look_left"],
	["look_up", "LOOK UP", "look_down"], ["look_down", "LOOK DOWN", "look_up"],
	["target", "NEXT TARGET", ""], ["limit_up", "SPEED LIMIT UP", ""], ["limit_down", "SPEED LIMIT DOWN", ""],
	["view", "CHANGE VIEW", ""], ["reset", "RESET (FREE FLIGHT)", ""], ["help", "SHOW CONTROLS", ""],
	["modifier", "MODIFIER (HOLD)", ""],
]
## Sticks turn the ship on a controller; on keyboard the mouse does.
const TURN: Array[String] = ["pitch_up", "pitch_down", "yaw_left", "yaw_right"]
const LOOK: Array[String] = ["look_left", "look_right", "look_up", "look_down"]
## The first two are the game's own: the right stick points the ship; the left one
## moves it, and looks around while "look" is held. In "standard" it also rolls,
## with the modifier. The others follow the defaults of the game they are named
## after (Elite's "Control pad with yaw"), and what those have no button for, or
## use for something this game lacks, is on the buttons left over. An id is saved
## in the player's settings, so it must stay as it is.
const LAYOUTS := {
	"standard": {
		"pitch_up": "axis:3-", "pitch_down": "axis:3+", "yaw_left": "axis:2-", "yaw_right": "axis:2+",
		"roll_left": "m|axis:0-", "roll_right": "m|axis:0+", "forward": "axis:5+", "back": "btn:9",
		"left": "axis:0-", "right": "axis:0+", "up": "axis:1-", "down": "axis:1+",
		"look": "btn:2", "look_left": "axis:0-", "look_right": "axis:0+", "look_up": "axis:1-", "look_down": "axis:1+",
		"fire": "btn:10", "boost": "btn:1", "brake": "btn:0", "couple": "m|btn:8", "target": "btn:3",
		"limit_up": "btn:11", "limit_down": "btn:12", "view": "btn:14", "reset": "btn:4", "help": "btn:13", "modifier": "axis:4+",
	},
	"twin stick": {
		"pitch_up": "axis:3-", "pitch_down": "axis:3+", "yaw_left": "axis:2-", "yaw_right": "axis:2+",
		"roll_left": "btn:9", "roll_right": "btn:10", "forward": "axis:1-", "back": "axis:1+",
		"left": "axis:0-", "right": "axis:0+", "up": "btn:0", "down": "btn:1",
		"look": "btn:2", "look_left": "axis:0-", "look_right": "axis:0+", "look_up": "axis:1-", "look_down": "axis:1+",
		"fire": "axis:5+", "boost": "axis:4+", "brake": "btn:7", "couple": "btn:8", "target": "btn:14",
		"limit_up": "btn:11", "limit_down": "btn:12", "view": "btn:3", "reset": "btn:4", "help": "btn:13", "modifier": "",
	},
	"elite dangerous": {
		"pitch_up": "axis:1-", "pitch_down": "axis:1+", "yaw_left": "axis:2-", "yaw_right": "axis:2+",
		"roll_left": "axis:0-", "roll_right": "axis:0+", "forward": "btn:10", "back": "btn:9",
		"left": "btn:13", "right": "btn:14", "up": "axis:3-", "down": "axis:3+",
		"look": "btn:8", "look_left": "axis:2-", "look_right": "axis:2+", "look_up": "axis:3-", "look_down": "axis:3+",
		"fire": "axis:5+", "boost": "btn:1", "brake": "btn:2", "couple": "btn:7", "target": "btn:3",
		"limit_up": "btn:11", "limit_down": "btn:12", "view": "btn:0", "reset": "btn:4", "help": "m|btn:0", "modifier": "axis:4+",
	},
	"star citizen": { # strafing is LT + right stick there; here the stick also does it alone
		"pitch_up": "axis:1-", "pitch_down": "axis:1+", "yaw_left": "axis:0-", "yaw_right": "axis:0+",
		"roll_left": "m|axis:0-", "roll_right": "m|axis:0+", "forward": "btn:10", "back": "btn:9",
		"left": "axis:2-", "right": "axis:2+", "up": "axis:3-", "down": "axis:3+",
		"look": "btn:2", "look_left": "axis:2-", "look_right": "axis:2+", "look_up": "axis:3-", "look_down": "axis:3+",
		"fire": "axis:5+", "boost": "btn:1", "brake": "btn:0", "couple": "m|btn:7", "target": "btn:3",
		"limit_up": "btn:11", "limit_down": "btn:12", "view": "btn:14", "reset": "btn:4", "help": "btn:13", "modifier": "axis:4+",
	},
}
const KEYBOARD := {
	"roll_left": "key:81", "roll_right": "key:69", "forward": "key:87", "back": "key:83", "left": "key:65", "right": "key:68",
	"up": "key:32", "down": "key:4194326", "fire": "mouse:1", "boost": "key:4194325", "brake": "key:88", "couple": "key:67", "target": "key:84",
	"limit_up": "mouse:4", "limit_down": "mouse:5", "view": "key:86", "reset": "key:82", "help": "key:72", "look": "key:4194328",
	"yaw_left": "", "yaw_right": "",
}
const KEY_LAYOUTS := {
	"standard": KEYBOARD,
	"elite dangerous": {
		"roll_left": "", "roll_right": "", "forward": "key:87", "back": "key:83", "left": "key:81", "right": "key:69",
		"up": "key:82", "down": "key:70", "fire": "mouse:1", "boost": "key:4194306", "brake": "key:88", "couple": "key:90", "target": "key:84",
		"limit_up": "mouse:4", "limit_down": "mouse:5", "view": "key:86", "reset": "key:4194308", "help": "key:72", "look": "mouse:3",
		"yaw_left": "key:65", "yaw_right": "key:68",
	},
	"star citizen": {
		"roll_left": "key:81", "roll_right": "key:69", "forward": "key:87", "back": "key:83", "left": "key:65", "right": "key:68",
		"up": "key:32", "down": "key:4194326", "fire": "mouse:1", "boost": "key:4194325", "brake": "key:88", "couple": "key:67", "target": "key:84",
		"limit_up": "mouse:4", "limit_down": "mouse:5", "view": "key:4194335", "reset": "key:82", "help": "key:72", "look": "key:90",
		"yaw_left": "", "yaw_right": "",
	},
}
## In Elite the throttle stays where it is put, and moving the mouse sideways rolls.
const ELITE := "elite dangerous"
const CUSTOM := "custom"
const XBOX := {"btn:0": "A", "btn:1": "B", "btn:2": "X", "btn:3": "Y", "btn:4": "VIEW", "btn:6": "MENU", "btn:7": "LS CLICK", "btn:8": "RS CLICK",
	"btn:9": "LB", "btn:10": "RB", "btn:11": "D-PAD UP", "btn:12": "D-PAD DOWN", "btn:13": "D-PAD LEFT", "btn:14": "D-PAD RIGHT",
	"axis:4+": "LT", "axis:5+": "RT", "axis:0-": "LS LEFT", "axis:0+": "LS RIGHT", "axis:1-": "LS UP", "axis:1+": "LS DOWN",
	"axis:2-": "RS LEFT", "axis:2+": "RS RIGHT", "axis:3-": "RS UP", "axis:3+": "RS DOWN"}
const PLAYSTATION := {"btn:0": "CROSS", "btn:1": "CIRCLE", "btn:2": "SQUARE", "btn:3": "TRIANGLE", "btn:4": "CREATE", "btn:6": "OPTIONS",
	"btn:7": "L3", "btn:8": "R3", "btn:9": "L1", "btn:10": "R1", "axis:4+": "L2", "axis:5+": "R2"}
const PRESS := 0.5 ## how far a stick or trigger counts as a press

var settings: GameSettings
var using_pad := true ## hints show the controller until a keyboard or mouse is used
var capturing := ""

var _strength := {} ## physical input -> 0..1
var _mouse_travel := 0.0
var _device := 0
var _armed := false


func _init(game_settings: GameSettings) -> void:
	settings = game_settings
	process_mode = PROCESS_MODE_ALWAYS
	# Godot's menus know the d-pad and stick, but not which buttons mean yes and no.
	for pair: Array in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var event := InputEventJoypadButton.new()
		event.device = -1
		event.button_index = pair[1]
		if not InputMap.action_has_event(pair[0], event):
			InputMap.action_add_event(pair[0], event)


func pad_binding(action: String) -> String:
	return settings.pad_binds.get(action, "")


func key_binding(action: String) -> String:
	return settings.key_binds.get(action, "")


## How far an action is pressed on either device, 0..1, before any deadzone.
func value(action: String) -> float:
	return maxf(_pad(action), _strength.get(key_binding(action), 0.0))


func held(action: String) -> bool:
	return value(action) > PRESS


## Two opposite actions as one -1..1 value; sticks get the player's deadzone.
func axis(negative: String, positive: String) -> float:
	return _shape(value(positive) - value(negative))


## A stick as a vector (x right, y down) with a round deadzone.
func stick(left: String, right: String, up: String, down: String) -> Vector2:
	var raw := Vector2(_pad(right) - _pad(left), _pad(down) - _pad(up))
	var reach := raw.length()
	if reach <= settings.stick_deadzone or reach == 0.0:
		return Vector2.ZERO
	return raw / reach * minf((reach - settings.stick_deadzone) / (1.0 - settings.stick_deadzone), 1.0)


## Whether the mouse is looking around instead of steering.
func mouse_looking() -> bool:
	return _strength.get(key_binding("look"), 0.0) > PRESS


## The way the d-pad or left stick is held, as the menu action it stands for.
func menu_direction() -> String:
	for way: Array in [["ui_up", "btn:11", "axis:1-"], ["ui_down", "btn:12", "axis:1+"], ["ui_left", "btn:13", "axis:0-"], ["ui_right", "btn:14", "axis:0+"]]:
		if _strength.get(way[1], 0.0) > PRESS or _strength.get(way[2], 0.0) > 0.7:
			return way[0]
	return ""


func release_all() -> void:
	_strength.clear()


func rumble(weak: float, strong: float, seconds: float) -> void:
	if using_pad and settings.rumble > 0.0:
		Input.start_joy_vibration(_device, weak * settings.rumble, strong * settings.rumble, seconds)


## Two opposite actions on the keyboard alone, as -1..1.
func keys(negative: String, positive: String) -> float:
	return _strength.get(key_binding(positive), 0.0) - _strength.get(key_binding(negative), 0.0)


# Names for hints -------------------------------------------------------------

func hint(action: String, pad := using_pad) -> String:
	return describe(pad_binding(action) if pad else key_binding(action))


## Opposite actions as one hint, such as "LS LEFT / RIGHT".
func pair_hint(first: String, second: String, pad := using_pad) -> String:
	var a := hint(first, pad)
	var b := hint(second, pad)
	var words := a.rsplit(" ", true, 1)
	if words.size() == 2 and b.begins_with(words[0] + " "):
		return a + " / " + b.substr(words[0].length() + 1)
	return a + " / " + b


func turn_hint(pad := using_pad) -> String:
	if not pad:
		return "MOUSE UP / DOWN + " + pair_hint("yaw_left", "yaw_right", false) if settings.mouse_rolls else "MOUSE"
	var pitch := pad_binding("pitch_up")
	var yaw := pad_binding("yaw_left")
	if pitch.begins_with("axis:1") and yaw.begins_with("axis:0"):
		return "LEFT STICK"
	if pitch.begins_with("axis:3") and yaw.begins_with("axis:2"):
		return "RIGHT STICK"
	return pair_hint("pitch_up", "pitch_down", true) + " + " + pair_hint("yaw_left", "yaw_right", true)


func roll_hint(pad := using_pad) -> String:
	return "MOUSE LEFT / RIGHT" if settings.mouse_rolls and not pad else pair_hint("roll_left", "roll_right", pad)


func look_hint(pad := using_pad) -> String:
	if not pad:
		return hint("look", false) + " + MOUSE"
	var side := pad_binding("look_left")
	return hint("look", true) + " + " + ("RIGHT STICK" if side.begins_with("axis:2") else "LEFT STICK" if side.begins_with("axis:0") else describe(side))


func describe(binding: String) -> String:
	if binding == "":
		return "NOT SET"
	if binding.begins_with("m|"):
		return describe(pad_binding("modifier")) + " + " + describe(binding.substr(2))
	if binding.begins_with("key:"):
		return OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(int(binding.substr(4)) as Key)).to_upper() \
			if DisplayServer.get_name() != "headless" else OS.get_keycode_string(int(binding.substr(4)) as Key).to_upper()
	if binding.begins_with("mouse:"):
		return {"1": "LEFT MOUSE", "2": "RIGHT MOUSE", "3": "MIDDLE MOUSE", "4": "WHEEL UP", "5": "WHEEL DOWN"}.get(binding.substr(6), "MOUSE " + binding.substr(6))
	var pad := Input.get_joy_name(_device).to_lower()
	if ("ps4" in pad or "ps5" in pad or "dualsense" in pad or "dualshock" in pad or "playstation" in pad) and PLAYSTATION.has(binding):
		return PLAYSTATION[binding]
	return XBOX.get(binding, "BUTTON " + binding.substr(4))


# Rebinding ---------------------------------------------------------------------

## Waits for the next input on one device. The answer comes through `captured`.
func capture(action: String, for_pad: bool) -> void:
	capturing = ("pad " if for_pad else "key ") + action
	_armed = false
	release_all()
	# The press that opened this must not become the binding.
	await get_tree().create_timer(0.2, true).timeout
	_armed = true


func cancel_capture() -> void:
	capturing = ""
	captured.emit("")


func bind(action: String, for_pad: bool, binding: String) -> void:
	var binds: Dictionary = settings.pad_binds if for_pad else settings.key_binds
	_assign(binds, action, binding)
	# A stick pushed one way also sets the other way.
	var opposite := ""
	for row: Array in ACTIONS:
		if row[0] == action:
			opposite = row[2]
	if opposite != "" and "axis:" in binding and not ("axis:4" in binding or "axis:5" in binding):
		_assign(binds, opposite, binding.substr(0, binding.length() - 1) + ("-" if binding.ends_with("+") else "+"))
	if for_pad:
		settings.pad_layout = "custom"


func use_layout(id: String) -> void:
	settings.pad_layout = id
	settings.pad_binds = LAYOUTS[id].duplicate()


# Presets -----------------------------------------------------------------------

## Everything a preset sets on one device.
static func preset_state(id: String, for_pad: bool) -> Dictionary:
	if for_pad:
		return {"binds": LAYOUTS[id], "set_throttle": id == ELITE}
	return {"binds": KEY_LAYOUTS[id], "key_throttle": id == ELITE, "mouse_rolls": id == ELITE}


func _state(for_pad: bool) -> Dictionary:
	if for_pad:
		return {"binds": settings.pad_binds, "set_throttle": settings.set_throttle}
	return {"binds": settings.key_binds, "key_throttle": settings.key_throttle, "mouse_rolls": settings.mouse_rolls}


## The preset the player's controls match, or "custom".
func preset(for_pad: bool) -> String:
	var now := _state(for_pad)
	for id: String in LAYOUTS if for_pad else KEY_LAYOUTS:
		if preset_state(id, for_pad) == now:
			return id
	return CUSTOM


func use_preset(id: String, for_pad: bool) -> void:
	_put_state(preset_state(id, for_pad), for_pad)
	if for_pad:
		settings.pad_layout = id


## Goes to the next preset. Controls the player made themselves are kept, and
## are one of the stops, so that looking at the presets loses nothing.
func step_preset(way: int, for_pad: bool) -> void:
	var now := preset(for_pad)
	var own: Dictionary = settings.own_pad if for_pad else settings.own_keys
	if now == CUSTOM:
		own.merge(_state(for_pad).duplicate(true), true)
	var ids: Array = (LAYOUTS if for_pad else KEY_LAYOUTS).keys()
	if own:
		ids.append(CUSTOM)
	var next: String = ids[posmod(ids.find(now) + way, ids.size())]
	if next != CUSTOM:
		use_preset(next, for_pad)
		return
	_put_state(own, for_pad)
	if for_pad:
		settings.pad_layout = CUSTOM


func _put_state(state: Dictionary, for_pad: bool) -> void:
	release_all()
	for key: String in state:
		if key == "binds":
			settings.set("pad_binds" if for_pad else "key_binds", state.binds.duplicate())
		else:
			settings.set(key, state[key])


func _assign(binds: Dictionary, action: String, binding: String) -> void:
	for other: String in binds:
		if other != action and binds[other] == binding and (other in LOOK) == (action in LOOK):
			binds[other] = "" # one input does one thing
	binds[action] = binding


# Reading events ------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	_notice_device(event)
	if event is InputEventKey and not event.echo:
		_feel("key:%d" % event.physical_keycode, 1.0 if event.pressed else 0.0, false)
	elif event is InputEventMouseButton:
		var wheel: bool = event.button_index >= MOUSE_BUTTON_WHEEL_UP and event.button_index <= MOUSE_BUTTON_WHEEL_RIGHT
		if event.pressed:
			_feel("mouse:%d" % event.button_index, 1.0, false)
		if wheel or not event.pressed:
			_feel("mouse:%d" % event.button_index, 0.0, false)
	elif event is InputEventJoypadButton:
		_feel("btn:%d" % event.button_index, 1.0 if event.pressed else 0.0, true)
	elif event is InputEventJoypadMotion:
		_feel("axis:%d+" % event.axis, maxf(event.axis_value, 0.0), true)
		_feel("axis:%d-" % event.axis, maxf(-event.axis_value, 0.0), true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		release_all()


func _process(dt: float) -> void:
	_mouse_travel = maxf(_mouse_travel - dt * 120.0, 0.0)


func _feel(input: String, amount: float, pad: bool) -> void:
	var before: float = _strength.get(input, 0.0)
	_strength[input] = amount
	if before >= PRESS or amount < PRESS:
		return
	if capturing != "":
		_offer(input, pad)
		return
	for row: Array in ACTIONS:
		var action: String = row[0]
		if pad and _bare(pad_binding(action)) == input and _pad(action) >= PRESS or not pad and key_binding(action) == input:
			pressed.emit(action)
	if input == "key:%d" % KEY_ESCAPE or input == "btn:%d" % JOY_BUTTON_START:
		pressed.emit("pause")


func _offer(input: String, pad: bool) -> void:
	if not _armed:
		return
	get_viewport().set_input_as_handled()
	if input == "key:%d" % KEY_ESCAPE or input == "btn:%d" % JOY_BUTTON_START:
		cancel_capture()
		return
	if pad != capturing.begins_with("pad"):
		return
	var action := capturing.substr(4)
	if pad and action in LOOK:
		if input == pad_binding("look"):
			return # being held, as it is in flight
	elif pad and action != "modifier":
		if input == pad_binding("modifier"):
			return # being held for a combination
		if _strength.get(pad_binding("modifier"), 0.0) >= PRESS:
			input = "m|" + input
	capturing = ""
	bind(action, pad, input)
	captured.emit(input)


## The same bindings with the left and right stick changing places.
static func mirrored(binds: Dictionary) -> Dictionary:
	const OTHER := {"axis:0": "axis:2", "axis:1": "axis:3", "axis:2": "axis:0", "axis:3": "axis:1", "btn:7": "btn:8", "btn:8": "btn:7"}
	var out := {}
	for action: String in binds:
		var bare := _bare(binds[action])
		var input := bare.rstrip("+-")
		out[action] = binds[action].replace(input, OTHER[input]) if OTHER.has(input) else binds[action]
	return out


static func _bare(binding: String) -> String:
	return binding.trim_prefix("m|")


## How far an action is pressed on the controller.
func _pad(action: String) -> float:
	var binding := pad_binding(action)
	var looking := _read(pad_binding("look")) >= PRESS
	if action in LOOK:
		return _strength.get(binding, 0.0) if looking else 0.0
	if looking and action != "look":
		for way in LOOK:
			if pad_binding(way) != "" and pad_binding(way) == _bare(binding):
				return 0.0
	return _read(binding)


func _read(binding: String) -> float:
	if binding == "":
		return 0.0
	var with_modifier: bool = _strength.get(pad_binding("modifier"), 0.0) >= PRESS
	if binding.begins_with("m|"):
		return _strength.get(binding.substr(2), 0.0) if with_modifier else 0.0
	if with_modifier and ("m|" + binding) in settings.pad_binds.values():
		return 0.0 # the modifier has given this input another job
	return _strength.get(binding, 0.0)


func _shape(amount: float) -> float:
	var reach := absf(amount)
	if reach <= settings.stick_deadzone:
		return 0.0
	return signf(amount) * minf((reach - settings.stick_deadzone) / (1.0 - settings.stick_deadzone), 1.0)


func _notice_device(event: InputEvent) -> void:
	var pad := using_pad
	if event is InputEventJoypadButton or event is InputEventJoypadMotion and absf(event.axis_value) > PRESS:
		pad = true
		_device = event.device
	elif event is InputEventKey or event is InputEventMouseButton:
		pad = false
	elif event is InputEventMouseMotion:
		_mouse_travel += event.screen_relative.length() # a nudged desk is not a choice
		if _mouse_travel > 30.0:
			pad = false
	if pad != using_pad:
		using_pad = pad
		_mouse_travel = 0.0
		device_changed.emit()
