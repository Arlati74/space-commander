class_name SettingsMenu
extends OnlineMenu
## The settings, one tab for each kind. What a row does is told beside the list.

signal settings_changed

const TABS: Array[String] = ["GAMEPLAY", "DISPLAY", "CONTROLLER", "KEYBOARD AND MOUSE"]
const GROUPS := [ ## the bindings in the order they are listed
	["WEAPONS AND FLIGHT", ["fire", "target", "boost", "brake", "couple", "limit_up", "limit_down"]],
	["MOVE", ["forward", "back", "left", "right", "up", "down"]],
	["TURN", ["pitch_up", "pitch_down", "yaw_left", "yaw_right", "roll_left", "roll_right"]],
	["LOOK AROUND", ["look", "look_left", "look_right", "look_up", "look_down"]],
	["OTHER", ["view", "reset", "help", "modifier"]],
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

var _tab := 0
var _list: SettingList
var _about_title: Label
var _about: Label


## `stay` is the title of the row to start on.
func show_settings(back: Callable, tab := 0, stay := "", on_tabs := false) -> void:
	_open("settings", true, func() -> void: settings.save_file(); back.call())
	_tab = tab
	_put(Ui.label("SETTINGS", 84, Ui.WHITE, Ui.TITLE), Vector2(100, 14))
	var strip := TabStrip.new(TABS, tab, controls)
	strip.size = Vector2(1700, 62)
	_wire(strip)
	_put(strip, Vector2(110, 128))
	var go := func(to: int, from_strip: bool) -> void:
		if to != _tab:
			settings.save_file()
			sounds.play("ui_move")
			show_settings(back, to, "", from_strip)
	strip.picked.connect(func(to: int) -> void: go.call_deferred(to, true))
	_shoulders = func(way: int) -> void: go.call(posmod(_tab + way, TABS.size()), false)
	_list = SettingList.new(Vector2(1120, 768))
	_put(_list, Vector2(10, 222))
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", Ui.box(Ui.PANEL))
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	panel.size = Vector2(600, 400)
	_put(panel, Vector2(1200, 264))
	_about_title = Ui.label("", 44, Ui.WHITE, Ui.TITLE)
	_put(_about_title, Vector2(56, 22), panel)
	_about = Ui.label("", 32, Ui.ICE)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_about.size = Vector2(490, 290)
	_put(_about, Vector2(46, 92), panel)
	match tab:
		0: _gameplay(back)
		1: _display()
		2: _controller()
		3: _keyboard()
	var stops: Array[Button] = [strip]
	stops.append_array(_list.rows)
	_chain(stops)
	_footer([["accept", "CHANGE"], ["tab", "NEXT TAB"], ["back", "BACK"]])
	var first := _list.rows[0]
	for row in _list.rows:
		if stay != "" and row.get_meta("title") == stay:
			first = row
	_describe(first)
	if on_tabs:
		strip.already_pushed()
	_focus(strip if on_tabs else first)


# The tabs ---------------------------------------------------------------------------

func _gameplay(back: Callable) -> void:
	_list.heading("FLYING AND FIGHTING")
	_option("AIMING MARK", "The lag pip trails your crosshair and shows where your shots are going: put it on the enemy. The lead pip shows where to aim: put your nose on it.",
		func() -> String: return "LAG PIP" if settings.pip == "lag" else "LEAD PIP", func(_w: int) -> void: settings.pip = "lead" if settings.pip == "lag" else "lag")
	_option("VIEW", ABOUT.view, func() -> String: return "COCKPIT" if settings.cockpit_view else "CHASE", func(_w: int) -> void: settings.cockpit_view = not settings.cockpit_view)
	_number("THIRD PERSON FOLLOW", "How strictly the view from behind turns with your ship. Low lets the ship swing on screen before the view catches up. At 100% there is no delay: the ship always stays in the same place.", "chase_follow", 0.05, 0.0, 1.0, _percent)
	_number("FIELD OF VIEW", "How much you see at once. Higher feels faster, lower makes far ships larger.", "fov", 5.0, 60.0, 110.0, func(v: float) -> String: return "%d" % v)
	_switch("SHOW CONTROLS", "The list of controls on screen during a flight.", "show_help")
	_switch("LAUNCH SCENE", "Your pilot climbs aboard before a match.", "launch_scene")
	_list.heading("GRAPHICS AND SOUND")
	_option("GRAPHICS STYLE", "Low poly is clean and light. Realistic adds textures and shadows, and asks more of your PC.", _style_name, _switch_style)
	_option("GRAPHICS PRESET", "Sets 3D resolution, smooth edges and glow together. Pick a lower one if the game is not smooth. Each can be set by itself under Display.",
		func() -> String: return settings.quality().to_upper(), func(way: int) -> void: settings.step_quality(way))
	_number("VOLUME", "How loud the game is.", "volume", 0.1, 0.0, 1.0, _percent)
	_list.heading("PILOT")
	_option("PILOT NAME", "The name other players see.", func() -> String: return settings.username.to_upper(), func(_w: int) -> void:
		show_name.call_deferred(show_settings.bind(back, 0, "PILOT NAME")))
	_switch("SHARE BEST SCORES", "Puts your best scores, runs and laps on the online leaderboards under your pilot name, where every player can see them. Off takes them down again.", "share_scores")
	_switch("SHOW ME ONLINE", "Everyone can see your pilot name and what you are playing, in the launcher and on the title page. Off hides you, and you still see the others.", "show_online")
	_reset("RESET GAMEPLAY", ["pip", "cockpit_view", "chase_follow", "fov", "show_help", "launch_scene", "realistic", "render_scale", "antialias", "bloom", "volume"])


func _display() -> void:
	_list.heading("SCREEN")
	_switch("FULLSCREEN", "Fills the whole screen, or runs in a window.", "fullscreen")
	_option("FRAME RATE", "The most pictures drawn each second. Match screen follows your monitor.", func() -> String: return "%d" % settings.frame_rate if settings.frame_rate > 0 else "MATCH SCREEN", func(way: int) -> void:
		var rates := GameSettings.FRAME_RATES
		settings.frame_rate = rates[posmod(rates.find(settings.frame_rate) + way, rates.size())])
	_switch("SHOW FPS", "Shows the frame rate in a corner during a flight.", "show_fps")
	_list.heading("PICTURE QUALITY")
	_number("3D RESOLUTION", "Lower is less sharp but runs faster. This helps the most on a slow PC.", "render_scale", 0.125, 0.5, 1.0, _percent)
	_option("SMOOTH EDGES", "Takes the jagged steps off edges.", func() -> String: return ["OFF", "2X", "4X"][settings.antialias], func(way: int) -> void: settings.antialias = posmod(settings.antialias + way, 3))
	_switch("GLOW", "Engines, shots and lights shine.", "bloom")
	_reset("RESET DISPLAY", ["fullscreen", "frame_rate", "show_fps", "render_scale", "antialias", "bloom"])


func _preset(pad: bool) -> void:
	_list.heading("PRESET")
	_option("CONTROLS PRESET", "Sets every %s on this tab at once. Pick the game you know, or standard for this game's own.\n\nControls you changed yourself are kept under custom." % ("button" if pad else "key"),
		func() -> String: return controls.preset(pad).to_upper(), func(way: int) -> void: controls.step_preset(way, pad))


func _controller() -> void:
	_preset(true)
	_list.heading("STICKS")
	_number("TURN SENSITIVITY", "How strongly the stick turns the ship.", "stick_sensitivity", 0.1, 0.3, 1.5, _tenths)
	_number("LOOK SENSITIVITY", "How far the stick looks around.", "look_sensitivity", 0.1, 0.3, 2.0, _tenths)
	_number("DEADZONE", "How far a stick must move before it counts. Raise it if the ship drifts by itself.", "stick_deadzone", 0.01, 0.0, 0.4, _percent)
	_switch("INVERT PITCH", "On, pulling the stick back climbs.", "invert_stick")
	_option("THROTTLE", THROTTLE, func() -> String: return "STAYS SET" if settings.set_throttle else "HOLD", func(_w: int) -> void: settings.set_throttle = not settings.set_throttle)
	var rumble := _number("RUMBLE", "How hard the controller shakes when you are hit, crash or fly too close to something. Each step gives a short shake to feel it. At 0% it is off.", "rumble", 0.05, 0.0, 1.0, _percent)
	rumble.stepped.connect(func(_way: int) -> void: controls.rumble(0.6, 0.6, 0.2))
	_bindings(true)
	_reset("RESET CONTROLLER", ["stick_sensitivity", "look_sensitivity", "stick_deadzone", "invert_stick", "set_throttle", "rumble", "pad_layout", "pad_binds"])


func _keyboard() -> void:
	_preset(false)
	_list.heading("MOUSE")
	_number("MOUSE SENSITIVITY", "How strongly the mouse turns the ship.", "sensitivity", 0.1, 0.2, 3.0, _tenths)
	_number("MOUSE DEADZONE", "How far the mouse must move from the middle before the ship turns.", "mouse_deadzone", 0.01, 0.0, 0.3, _percent)
	_switch("MOUSE INVERT PITCH", "On, pulling the mouse back climbs.", "invert_y")
	_option("MOUSE SIDEWAYS", "What moving the mouse left and right does: turn the nose, or roll the ship as in Elite Dangerous.", func() -> String: return "ROLLS" if settings.mouse_rolls else "TURNS", func(_w: int) -> void: settings.mouse_rolls = not settings.mouse_rolls)
	_option("KEYBOARD THROTTLE", THROTTLE, func() -> String: return "STAYS SET" if settings.key_throttle else "HOLD", func(_w: int) -> void: settings.key_throttle = not settings.key_throttle)
	_bindings(false)
	_reset("RESET KEYBOARD AND MOUSE", ["sensitivity", "mouse_deadzone", "invert_y", "mouse_rolls", "key_throttle", "key_binds"])


func _bindings(pad: bool) -> void:
	var names := {}
	for row: Array in Controls.ACTIONS:
		names[row[0]] = row[1]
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
		sounds.play("ui_move", 0.0, 1.2)
		_changed())
	_wire(row)
	_add(row, title, about)
	return row


func _switch(title: String, about: String, key: String) -> void:
	_option(title, about, func() -> String: return "ON" if settings.get(key) else "OFF", func(_w: int) -> void: settings.set(key, not settings.get(key)))


func _number(title: String, about: String, key: String, step: float, low: float, high: float, reader: Callable) -> OptionRow:
	var row := _option(title, about, func() -> String: return reader.call(settings.get(key)), func(way: int) -> void:
		settings.set(key, clampf(snappedf(settings.get(key) + way * step, step), low, high)), true)
	row.amount = func() -> float: return inverse_lerp(low, high, settings.get(key))
	return row


## Asks for a second press, because the player's own bindings would be lost.
func _reset(title: String, keys: Array) -> void:
	var b := Button.new()
	b.text = title
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	Ui.dress(b, 32)
	_wire(b)
	b.focus_exited.connect(func() -> void: b.text = title)
	b.pressed.connect(func() -> void:
		if b.text == title:
			b.text = "PRESS AGAIN TO RESET"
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
	return "REALISTIC" if settings.realistic else "LOW POLY"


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
