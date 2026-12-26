class_name SettingsMenu
extends OnlineMenu
## The settings, one tab for each kind. What a row does is told beside the list.

signal settings_changed

const TABS := ["Gameplay", "Display and sound", "Controller", "Keyboard and mouse"]
const GROUPS := [ ## the bindings in the order they are listed
	["Weapons and flight", ["fire", "target", "boost", "brake", "couple", "limit_up", "limit_down"]],
	["Move", ["forward", "back", "left", "right", "up", "down"]],
	["Turn", ["pitch_up", "pitch_down", "yaw_left", "yaw_right", "roll_left", "roll_right"]],
	["Look around", ["look", "look_left", "look_right", "look_up", "look_down"]],
	["Other", ["view", "reset", "help", "modifier"]],
]
const ABOUT := { ## what is not clear from the name alone
	"couple": "Coupled, the ship brakes by itself when you let go. Decoupled, it keeps drifting, and falls in low flying.",
	"limit_up": "Raises the top speed the ship holds itself to.", "limit_down": "Lowers the top speed the ship holds itself to.",
	"target": "Goes to the next enemy when there are several.",
	"look": "Hold this to look around without turning the ship.",
	"modifier": "Held together with another button, it gives that button a second job. Hold it while you choose a button to use the pair.",
	"reset": "Puts you back at the start in free flight and low flying.",
	"help": "Shows or hides the list of controls during a flight.",
	"view": "Switches between the cockpit and the view from behind.",
}

const THROTTLE := "Hold: you slow down when you let go. Stays set: the ship keeps the throttle you gave it, and braking puts it back to zero."

var over_match: Callable = func() -> bool: return false ## tells whether a match is behind the menu
var _tab := 0
var _sounded := 0 ## when a row last made its sound
var _list: SettingList
var _about_title: Label
var _about: Label


## `stay` is the title of the row to start on.
func show_settings(back: Callable, tab := 0, stay := "") -> void:
	_open("settings", func() -> void: show_settings(back, _tab, _on_row()), func() -> void: settings.save_file(); back.call(), "dim" if over_match.call() else "top")
	_tab = tab
	_say("Settings", Vector2(M, 22), 88, Look.TEXT, Look.HEAD)
	_tabs(TABS, tab, Vector2(M, 134), func(to: int) -> void:
		settings.save_file()
		show_settings(back, to))
	_triggers = func(way: int) -> void: # to the first row of another part of the list
		var at := _list.rows.find(get_viewport().gui_get_focus_owner())
		_list.rows[_list.jump(at, way)].grab_focus()
	const TOP := 230.0
	var wide := minf((W - 2 * M) * 0.62, 1200.0)
	var tall := H - TOP - 130
	_pane(Rect2(M - 28, TOP - 20, wide + 56, tall + 40))
	_list = SettingList.new(Vector2(wide + 20, tall))
	_put(_list, Vector2(M, TOP))
	var x := M + wide + 80
	_pane(Rect2(x - 36, TOP - 20, W - M + 28 - x + 36, 400))
	_about_title = _say("", Vector2(x, TOP - 6), 44, Look.TEXT, Look.HEAD)
	_about = _lines("", Vector2(x, TOP + 62), W - M - x, 28)
	match tab:
		0: _gameplay(back)
		1: _display()
		2: _controller()
		3: _keyboard()
	_chain(_list.rows)
	_footer([["accept", "Change"], ["part", "Next section"], ["back", "Back"]])
	var first := _list.rows[0]
	for row in _list.rows:
		if stay != "" and row.get_meta("title") == stay:
			first = row
	_describe(first)
	_focus(first)


func _on_row() -> String:
	var b := get_viewport().gui_get_focus_owner()
	return b.get_meta("title", "") if b else ""


# The tabs ---------------------------------------------------------------------------

func _gameplay(back: Callable) -> void:
	_list.heading("Flying and fighting")
	_option("Aiming mark", "The lag pip trails your crosshair and shows where your shots are going: put it on the enemy. The lead pip shows where to aim: put your nose on it.",
		func() -> String: return "Lag pip" if settings.pip == "lag" else "Lead pip", func(_w: int) -> void: settings.pip = "lead" if settings.pip == "lag" else "lag")
	_option("View", ABOUT.view, func() -> String: return "Cockpit" if settings.cockpit_view else "Chase", func(_w: int) -> void: settings.cockpit_view = not settings.cockpit_view)
	_number("Third person follow", "How strictly the view from behind turns with your ship. Low lets the ship swing on screen before the view catches up. At 100% there is no delay: the ship always stays in the same place.", "chase_follow", 0.05, 0.0, 1.0, _percent)
	_number("Field of view", "How much you see at once. Higher feels faster, lower makes far ships larger.", "fov", 5.0, 60.0, 110.0, func(v: float) -> String: return "%d" % v)
	_switch("Show controls", "The list of controls on screen during a flight.", "show_help")
	_switch("Launch scene", "Your pilot climbs aboard before a match.", "launch_scene")
	_list.heading("Graphics")
	_option("Graphics style", "Low poly is clean and light. Realistic adds textures and shadows, and asks more of your PC.", _style_name, _switch_style)
	_option("Graphics preset", "Sets 3D resolution, smooth edges and glow together. Pick a lower one if the game is not smooth. Each can be set by itself on the next tab.",
		func() -> String: return settings.quality().capitalize(), func(way: int) -> void: settings.step_quality(way))
	_list.heading("Pilot")
	_option("Pilot name", "The name other players see.", func() -> String: return settings.username, func(_w: int) -> void:
		show_name.call_deferred(show_settings.bind(back, 0, "Pilot name")))
	_switch("Share best scores", "Puts your best scores, runs and laps on the online leaderboards under your pilot name, where every player can see them. Off takes them down again.", "share_scores")
	_switch("Show me online", "Everyone can see your pilot name and what you are playing, in the launcher and on the title page. Off hides you, and you still see the others.", "show_online")
	_reset("Reset gameplay", ["pip", "cockpit_view", "chase_follow", "fov", "show_help", "launch_scene", "realistic", "render_scale", "antialias", "bloom"])


func _display() -> void:
	_list.heading("Screen")
	_switch("Fullscreen", "Fills the whole screen, or runs in a window.", "fullscreen")
	_option("Frame rate", "The most pictures drawn each second. Match screen follows your monitor.", func() -> String: return "%d" % settings.frame_rate if settings.frame_rate > 0 else "Match screen", func(way: int) -> void:
		var rates := GameSettings.FRAME_RATES
		settings.frame_rate = rates[posmod(rates.find(settings.frame_rate) + way, rates.size())])
	_switch("Show FPS", "Shows the frame rate in a corner during a flight.", "show_fps")
	_list.heading("Picture quality")
	_number("3D resolution", "Lower is less sharp but runs faster. This helps the most on a slow PC.", "render_scale", 0.125, 0.5, 1.0, _percent)
	_option("Smooth edges", "Takes the jagged steps off edges.", func() -> String: return ["Off", "2x", "4x"][settings.antialias], func(way: int) -> void: settings.antialias = posmod(settings.antialias + way, 3))
	_switch("Glow", "Engines, shots and lights shine.", "bloom")
	_list.heading("Sound")
	_number("Volume", "How loud the game is.", "volume", 0.01, 0.0, 1.0, _percent)
	_number("Music", "How loud the music in the menus is. At 0% there is none.", "music", 0.01, 0.0, 1.0, _percent)
	_reset("Reset display", ["volume", "music", "fullscreen", "frame_rate", "show_fps", "render_scale", "antialias", "bloom"])


func _preset(pad: bool) -> void:
	_list.heading("Preset")
	_option("Controls preset", "Sets every %s on this tab at once. Pick the game you know, or standard for this game's own.\n\nControls you changed yourself are kept under custom." % ("button" if pad else "key"),
		func() -> String: return controls.preset(pad).capitalize(), func(way: int) -> void: controls.step_preset(way, pad))


func _controller() -> void:
	_preset(true)
	_list.heading("Sticks")
	_number("Turn sensitivity", "How strongly the stick turns the ship.", "stick_sensitivity", 0.1, 0.3, 1.5, _tenths)
	_number("Look sensitivity", "How far the stick looks around.", "look_sensitivity", 0.1, 0.3, 2.0, _tenths)
	_number("Deadzone", "How far a stick must move before it counts. Raise it if the ship drifts by itself.", "stick_deadzone", 0.01, 0.0, 0.4, _percent)
	_switch("Invert pitch", "On, pulling the stick back climbs.", "invert_stick")
	_option("Throttle", THROTTLE, func() -> String: return "Stays set" if settings.set_throttle else "Hold", func(_w: int) -> void: settings.set_throttle = not settings.set_throttle)
	var rumble := _number("Rumble", "How hard the controller shakes when you are hit, crash or fly too close to something. Each step gives a short shake to feel it. At 0% it is off.", "rumble", 0.05, 0.0, 1.0, _percent)
	rumble.stepped.connect(func(_way: int) -> void: controls.rumble(0.6, 0.6, 0.2))
	_bindings(true)
	_reset("Reset controller", ["stick_sensitivity", "look_sensitivity", "stick_deadzone", "invert_stick", "set_throttle", "rumble", "pad_layout", "pad_binds"])


func _keyboard() -> void:
	_preset(false)
	_list.heading("Mouse")
	_number("Mouse sensitivity", "How strongly the mouse turns the ship.", "sensitivity", 0.1, 0.2, 3.0, _tenths)
	_number("Mouse deadzone", "How far the mouse must move from the middle before the ship turns.", "mouse_deadzone", 0.01, 0.0, 0.3, _percent)
	_switch("Mouse invert pitch", "On, pulling the mouse back climbs.", "invert_y")
	_option("Mouse sideways", "What moving the mouse left and right does: turn the nose, or roll the ship as in Elite Dangerous.", func() -> String: return "Rolls" if settings.mouse_rolls else "Turns", func(_w: int) -> void: settings.mouse_rolls = not settings.mouse_rolls)
	_option("Keyboard throttle", THROTTLE, func() -> String: return "Stays set" if settings.key_throttle else "Hold", func(_w: int) -> void: settings.key_throttle = not settings.key_throttle)
	_bindings(false)
	_reset("Reset keyboard and mouse", ["sensitivity", "mouse_deadzone", "invert_y", "mouse_rolls", "key_throttle", "key_binds"])


func _bindings(pad: bool) -> void:
	var names := {}
	for row: Array in Controls.ACTIONS:
		names[row[0]] = Look.sentence(row[1])
	for group: Array in GROUPS:
		# The mouse pitches the ship and looks around, and keys need no modifier.
		var actions: Array = group[1].filter(func(id: String) -> bool: return pad or not (id in ["pitch_up", "pitch_down", "modifier"] or id in Controls.LOOK))
		_list.heading(group[0])
		for id: String in actions:
			var row := BindRow.new(id, names[id], pad, controls)
			row.pressed.connect(_rebind.bind(row, pad))
			_wire(row)
			_add(row, names[id], ABOUT.get(id, ""))


# Rows ----------------------------------------------------------------------------------

func _option(title: String, about: String, reader: Callable, change: Callable, rapid := false) -> OptionRow:
	var row := OptionRow.new(title, reader)
	row.rapid = rapid
	row.stepped.connect(func(way: int) -> void:
		change.call(way)
		if Time.get_ticks_msec() - _sounded >= 60: # not for each of the many small steps of a held button
			_sounded = Time.get_ticks_msec()
			sounds.play("ui_move", 0.0, 1.2)
		_changed())
	_wire(row)
	_add(row, title, about)
	return row


func _switch(title: String, about: String, key: String) -> void:
	_option(title, about, func() -> String: return "On" if settings.get(key) else "Off", func(_w: int) -> void: settings.set(key, not settings.get(key)))


func _number(title: String, about: String, key: String, step: float, low: float, high: float, reader: Callable) -> OptionRow:
	var row := _option(title, about, func() -> String: return reader.call(settings.get(key)), func(way: int) -> void:
		settings.set(key, clampf(snappedf(settings.get(key) + way * step, step), low, high)), true)
	if (high - low) / step > 60.0: # so many small steps have to go by faster
		row.pace = 0.02
	row.amount = func() -> float: return inverse_lerp(low, high, settings.get(key))
	return row


## Asks for a second press, because the player's own bindings would be lost.
func _reset(title: String, keys: Array) -> void:
	var b := Button.new()
	b.text = title
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	Look.dress(b, 27)
	_wire(b)
	b.focus_exited.connect(func() -> void: b.text = title)
	b.pressed.connect(func() -> void:
		if b.text == title:
			b.text = "Press again to reset"
			return
		b.text = title
		settings.restore(keys)
		_changed())
	_list.gap()
	_add(b, title, "Puts everything on this tab back to how it was at first.")


func _add(row: Button, title: String, about: String) -> void:
	row.set_meta("title", title)
	row.set_meta("about", about)
	row.focus_entered.connect(func() -> void:
		_describe(row)
		if not _by_mouse: # a list that slides away under the mouse is hard to use
			_list.show_row(row, not _quiet))
	_list.add_row(row)


func _describe(row: Button) -> void:
	_about_title.text = row.get_meta("title")
	_about.text = row.get_meta("about")
	if row is BindRow:
		_about.text += ("\n\n" if _about.text else "") + "Select it, then press the %s you want." % ("button" if _tab == 2 else "key")


## One change can show in several rows.
func _changed() -> void:
	settings_changed.emit()
	for row in _list.rows:
		row.queue_redraw()


func _percent(value: float) -> String:
	return "%d%%" % roundi(value * 100)


func _tenths(value: float) -> String:
	return "%.1f" % value


func _style_name() -> String:
	return "Realistic" if settings.realistic else "Low poly"


func _switch_style(_way: int) -> void:
	settings.realistic = not settings.realistic


# Choosing a button or key -------------------------------------------------------------------

func _rebind(row: BindRow, pad: bool) -> void:
	if controls.capturing != "":
		return
	var before := {}
	for other in _list.rows:
		if other is BindRow:
			before[other] = other.binding()
	row.waiting = true
	_about.text = "Press the %s you want.\n\nPress %s to keep it as it is." % ["button" if pad else "key", controls.describe("btn:6") if pad else "Esc"]
	var others := find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b != row and not b.disabled)
	for other: Button in others:
		other.disabled = true
		other.focus_mode = FOCUS_NONE
	row.set_block_signals(true) # the next press is a binding, not a click
	controls.capture(row.action, pad)
	await controls.captured
	if is_instance_valid(row):
		row.waiting = false
	# Let go of the new button first, or it would also press something here.
	await get_tree().create_timer(0.25, true).timeout
	if not is_instance_valid(row) or row.is_queued_for_deletion():
		return
	for other: Button in others:
		other.disabled = false
		other.focus_mode = FOCUS_ALL
	row.set_block_signals(false)
	_changed()
	_describe(row)
	# One input does one thing, so another action may have lost its button.
	var lost := PackedStringArray()
	for other: BindRow in before:
		if other != row and before[other] != "" and other.binding() == "":
			lost.append(other.get_meta("title"))
	if lost:
		_about.text = "It was in use, so this has none now:\n%s" % ", ".join(lost)
