extends SceneTree
## Controller, bindings, hints and settings, driven by real input events.
## godot --path . -s tests/test_controls.gd -- PICTURE_FOLDER   (needs a display)

var main: Node
var out := ""
var failures := 0


func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


func frames(n: int) -> void:
	for i in n:
		await process_frame


func ticks(n: int) -> void:
	await frames(2)
	for i in n:
		await physics_frame


func button(id: JoyButton, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = id
	e.pressed = down
	Input.parse_input_event(e)


func push(id: JoyAxis, amount: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = id
	e.axis_value = amount
	Input.parse_input_event(e)


func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func press(id: JoyButton) -> void:
	button(id, true)
	await frames(2)
	button(id, false)
	await frames(2)


func save(name: String) -> void:
	await frames(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))


func find_button(text: String) -> Button:
	for b in main.menu._frame.get_children():
		if b is Button and b.text == text:
			return b
	return null


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	main.settings.path = "user://test_controls.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_controls.cfg"))
	main.settings.fullscreen = false
	main.settings.launch_scene = false
	main.settings.username = "Tester"
	root.add_child(main)
	await frames(6)
	var c: Controls = main.controls
	check(c.using_pad, "hints start on the controller")
	check(main.settings.pip == "lag" and main.settings.mouse_deadzone <= 0.01, "lag pip and a tiny deadzone are the defaults")
	await save("p_title_pad")
	key(KEY_DOWN, true); await frames(2); key(KEY_DOWN, false); await frames(2)
	check(not c.using_pad, "a key switches the hints to keyboard")
	await save("p_title_keys")

	# Through the menus on the controller alone
	await press(JOY_BUTTON_DPAD_UP)
	check(c.using_pad, "a controller button switches them back")
	await press(JOY_BUTTON_A)
	check(main.menu.page == "ships", "A selects: %s" % main.menu.page)
	# Skins
	await press(JOY_BUTTON_RIGHT_SHOULDER)
	await press(JOY_BUTTON_RIGHT_SHOULDER)
	check(main.settings.skins.skua == "wasp", "RB steps through the skins: %s" % main.settings.skins.skua)
	await frames(12)
	await save("s_skua_wasp")
	await press(JOY_BUTTON_LEFT_SHOULDER)
	check(main.settings.skins.skua == "night", "LB steps back")
	await press(JOY_BUTTON_DPAD_RIGHT)
	await press(JOY_BUTTON_DPAD_UP)
	check(root.gui_get_focus_owner() is SkinRow, "up reaches the skin row")
	await press(JOY_BUTTON_DPAD_RIGHT)
	await press(JOY_BUTTON_DPAD_RIGHT)
	await press(JOY_BUTTON_DPAD_RIGHT)
	check(main.settings.skins.kestrel == "tiger" and main.settings.skins.skua == "night", "each ship keeps its own skin: %s" % main.settings.skins)
	await frames(12)
	await save("s_kestrel_row")
	await press(JOY_BUTTON_DPAD_DOWN)
	key(KEY_E, true); await frames(2); key(KEY_E, false); await frames(2)
	check(main.settings.skins.kestrel == "aurora", "E changes the skin too")
	await save("s_keys")
	await press(JOY_BUTTON_DPAD_LEFT)
	main.settings.save_file()
	var reread := GameSettings.new()
	reread.path = main.settings.path
	reread.load_file()
	check(reread.skins == main.settings.skins, "skins are saved")
	await press(JOY_BUTTON_A)
	await press(JOY_BUTTON_A)
	await press(JOY_BUTTON_A)
	await press(JOY_BUTTON_A)
	check(main.menu.page == "opponent", "controller reaches the opponent page: %s" % main.menu.page)
	await press(JOY_BUTTON_B)
	check(main.menu.page == "guns", "B goes back")
	main.menu.show_title()
	main.menu.start_practice.emit("relay")
	await frames(3)
	main.session.running = true
	var ship: FlightModel = main.session.duel.fighters[0].flight

	# Gimbals follow the device in use
	await press(JOY_BUTTON_DPAD_LEFT)
	await ticks(2)
	check(main.session.duel.fighters[0].input.gimbal == 1.0, "a controller has the full gimbal")
	key(KEY_F9, true); await frames(2); key(KEY_F9, false); await ticks(3)
	check(main.session.duel.fighters[0].input.gimbal == Pilot.MOUSE_GIMBAL, "a keyboard has the smaller one")
	await press(JOY_BUTTON_DPAD_LEFT)

	# Looking and turning have their own sensitivity
	var seen := []
	for pair: Array in [[1.0, 0.5], [1.0, 1.0], [0.5, 1.0]]:
		main.settings.stick_sensitivity = pair[0]
		main.settings.look_sensitivity = pair[1]
		push(JOY_AXIS_RIGHT_X, 0.6)
		button(JOY_BUTTON_X, true)
		push(JOY_AXIS_LEFT_X, 0.6)
		await ticks(90)
		seen.append([absf(ship.turn_velocity.y), absf(main.session._free_look.x)])
		push(JOY_AXIS_RIGHT_X, 0.0)
		push(JOY_AXIS_LEFT_X, 0.0)
		button(JOY_BUTTON_X, false)
		await ticks(60)
	check(absf(seen[0][0] - seen[1][0]) < 0.02 and seen[1][1] > seen[0][1] * 1.7, "look sensitivity changes only looking: %s" % [seen])
	check(seen[2][0] < seen[1][0] * 0.8 and absf(seen[2][1] - seen[1][1]) < 0.05, "turn sensitivity changes only turning")
	main.settings.stick_sensitivity = 1.0
	main.settings.look_sensitivity = 1.0
	main.session.running = false
	main.menu.start_practice.emit("relay")
	await frames(3)
	main.session.running = true
	ship = main.session.duel.fighters[0].flight

	# The standard layout in flight
	button(JOY_BUTTON_RIGHT_SHOULDER, true)
	await ticks(40)
	check(ship.velocity.z < -15, "RB throttles up")
	await save("q_hud_pad")
	button(JOY_BUTTON_RIGHT_SHOULDER, false)
	push(JOY_AXIS_RIGHT_X, 1.0)
	await ticks(20)
	check(ship.turn_velocity.y < -0.3 and absf(ship.turn_velocity.z) < 0.01, "right stick yaws right")
	push(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await ticks(30)
	check(ship.turn_velocity.y < -0.3 and absf(ship.turn_velocity.z) < 0.01, "LT + right stick still yaws: %s" % ship.turn_velocity)
	push(JOY_AXIS_LEFT_X, 1.0)
	await ticks(30)
	check(ship.turn_velocity.z < -0.5 and ship.turn_velocity.y < -0.3, "LT + left stick rolls, also while yawing: %s" % ship.turn_velocity)
	check(main.session.duel.fighters[0].input.thrust.x == 0.0, "without strafing")
	push(JOY_AXIS_RIGHT_X, 0.0)
	check(absf(main.session._free_look.x) < 0.2, "and does not look around")
	push(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await ticks(20)
	check(main.session.duel.fighters[0].input.thrust.x > 0.9, "left stick alone strafes too")
	button(JOY_BUTTON_X, true)
	await ticks(40)
	check(main.session._free_look.x > 0.5, "holding X makes it look around")
	check(main.session.duel.fighters[0].input.thrust.x == 0.0, "without strafing")
	await save("q_look")
	button(JOY_BUTTON_X, false)
	await ticks(60)
	check(absf(main.session._free_look.x) < 0.1 and main.session.duel.fighters[0].input.thrust.x > 0.9, "letting go looks ahead and strafes again")
	push(JOY_AXIS_LEFT_X, 0.0)
	push(JOY_AXIS_RIGHT_Y, 1.0)
	await ticks(20)
	check(ship.turn_velocity.x > 0.2, "pulling the stick back climbs")
	push(JOY_AXIS_RIGHT_Y, 0.05)
	await ticks(40)
	check(absf(ship.turn_velocity.x) < 0.001, "a resting stick inside the deadzone does nothing")
	push(JOY_AXIS_RIGHT_Y, 0.0)
	push(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await ticks(5)
	check(main.session.duel.fighters[0].shots > 0, "RT fires")
	push(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	push(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await press(JOY_BUTTON_RIGHT_STICK)
	push(JOY_AXIS_TRIGGER_LEFT, 0.0)
	check(not main.session.pilot.coupled, "LT + right stick click decouples")
	await press(JOY_BUTTON_START)
	check(main.menu.page == "pause", "Menu pauses")
	await press(JOY_BUTTON_START)
	check(main.session.running, "and resumes")
	main.settings.set_throttle = true
	button(JOY_BUTTON_RIGHT_SHOULDER, true)
	await ticks(30)
	button(JOY_BUTTON_RIGHT_SHOULDER, false)
	await ticks(5)
	check(main.session.duel.fighters[0].input.thrust.z > 0.4, "a set throttle stays")
	main.settings.set_throttle = false

	# Mouse: small movements must turn the ship
	var m := InputEventMouseMotion.new()
	m.relative = Vector2(60, 0)
	m.screen_relative = m.relative
	Input.parse_input_event(m)
	await ticks(3)
	check(not c.using_pad, "moving the mouse takes over")
	main.session.pilot.cursor = Vector2(0.02, 0)
	main.settings.mouse_deadzone = 0.0
	var tiny: ShipInput = main.session.pilot.sample(0.016)
	check(tiny.turn.x == 0.0 and tiny.turn.y > 0.005, "with no deadzone, 2%% of travel turns the ship: %.4f" % tiny.turn.y)
	main.settings.mouse_deadzone = 0.05
	check(main.session.pilot.sample(0.016).turn.y == 0.0, "a 5% deadzone ignores it")
	await save("q_hud_keys")

	# The next three gates
	await ticks(60)
	var shown: int = main.world.view._gate_nodes.filter(func(n: Node3D) -> bool: return n.visible).size()
	check(shown == 3, "three gates are shown: %d" % shown)
	main.world.view.highlight_gate(10)
	await ticks(150)
	var names := []
	for g in 11:
		if main.world.view._gate_nodes[g].visible:
			names.append(g)
	check(names == [0, 1, 10], "the last gate leads back to the first: %s" % [names])

	# Settings and rebinding
	main._leave()
	main.menu.show_settings(main.menu.show_title)
	await save("r_settings")
	await press(JOY_BUTTON_A)
	check(main.settings.pip == "lead", "A changes the aiming mark")
	push(JOY_AXIS_LEFT_X, 0.8); push(JOY_AXIS_LEFT_X, 0.9); push(JOY_AXIS_LEFT_X, 1.0); push(JOY_AXIS_LEFT_X, 0.0)
	await frames(3)
	check(main.settings.pip == "lag", "one push of the stick is one step")
	await press(JOY_BUTTON_DPAD_UP)
	check(root.gui_get_focus_owner().text == "DONE", "up from the top wraps to Done")
	main.menu.show_bindings(main.menu.show_title)
	await save("s_bindings")
	var focus := root.gui_get_focus_owner()
	check(focus is OptionRow, "the layout row has focus")
	find_button("RT").grab_focus()
	button(JOY_BUTTON_A, true); await frames(2); button(JOY_BUTTON_A, false)
	await create_timer(0.35).timeout
	check(c.capturing == "pad fire", "A on RT waits for a new button: '%s'" % c.capturing)
	await save("s_capture")
	button(JOY_BUTTON_X, true); await frames(2); button(JOY_BUTTON_X, false)
	await create_timer(0.4).timeout
	check(c.pad_binding("fire") == "btn:2" and main.settings.pad_layout == "custom", "X now fires")
	check(root.gui_get_focus_owner() != null and root.gui_get_focus_owner().text == "X", "focus stays on it")
	c.capture("yaw_right", true)
	await create_timer(0.3).timeout
	push(JOY_AXIS_LEFT_X, 0.9); push(JOY_AXIS_LEFT_X, 0.0)
	await frames(3)
	check(c.pad_binding("yaw_right") == "axis:0+" and c.pad_binding("yaw_left") == "axis:0-", "one push binds both ways")
	check(c.pad_binding("right") == "" and c.pad_binding("look_right") == "axis:0+", "and frees the old use, but not looking")
	c.capture("brake", true)
	await create_timer(0.3).timeout
	push(JOY_AXIS_TRIGGER_LEFT, 1.0)
	button(JOY_BUTTON_Y, true); button(JOY_BUTTON_Y, false)
	push(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await frames(3)
	check(c.pad_binding("brake") == "m|btn:3", "combinations can be bound: %s" % c.pad_binding("brake"))
	c.capture("boost", false)
	await create_timer(0.3).timeout
	key(KEY_ESCAPE, true); key(KEY_ESCAPE, false)
	await frames(2)
	check(c.capturing == "" and c.key_binding("boost") == "key:%d" % KEY_SHIFT, "Esc cancels")
	main.settings.save_file()
	var again := GameSettings.new()
	again.path = main.settings.path
	again.load_file()
	check(again.pad_binds == main.settings.pad_binds and again.key_binds == main.settings.key_binds, "bindings are saved")
	await press(JOY_BUTTON_DPAD_DOWN)
	c.use_layout("twin stick")
	check(c.turn_hint() == "RIGHT STICK", "the twin stick layout turns with the right stick")
	# Settings files from before looking became a hold
	for layout: String in ["star citizen", "custom"]:
		var old := ConfigFile.new()
		old.set_value("game", "pad_layout", layout)
		old.set_value("game", "pad_binds", {"left": "m|axis:2-", "right": "m|axis:2+", "up": "m|axis:3-", "down": "m|axis:3+", "look_left": "axis:2-",
			"look_right": "axis:2+", "look_up": "axis:3-", "look_down": "axis:3+", "boost": "btn:2" if layout == "custom" else "btn:1", "modifier": "axis:4+"})
		old.set_value("game", "key_binds", {"modifier": "key:70"})
		old.save("user://test_old.cfg")
		var moved := GameSettings.new()
		moved.path = "user://test_old.cfg"
		moved.load_file()
		check(moved.pad_layout == ("custom" if layout == "custom" else "standard") and moved.pad_binds.left == "axis:0-" and moved.pad_binds.yaw_left == "axis:2-" and moved.pad_binds.look_left == "axis:0-" and moved.pad_binds.look == ("btn:3" if layout == "custom" else "btn:2") and moved.key_binds.look == "key:70",
			"old %s binds are brought up to date: %s" % [layout, moved.pad_binds])
	# Settings files from 0.9, when the right stick rolled
	for layout: String in ["standard", "custom"]:
		var last: Dictionary = Controls.LAYOUTS["standard"].duplicate()
		last.merge({"roll_left": "m|axis:2-", "roll_right": "m|axis:2+", "brake": "btn:0"}, true)
		if layout == "custom":
			last.merge({"fire": "btn:0", "brake": "axis:5+"}, true)
		var old := ConfigFile.new()
		old.set_value("game", "pad_layout", layout)
		old.set_value("game", "pad_binds", last)
		old.set_value("game", "right_stick_turns", true)
		old.save("user://test_old.cfg")
		var moved := GameSettings.new()
		moved.path = "user://test_old.cfg"
		moved.load_file()
		check(moved.pad_binds.roll_left == "m|axis:0-" and moved.pad_binds.roll_right == "m|axis:0+" and moved.pad_binds.fire == last.fire, "roll moves to the left stick in %s binds from 0.9" % layout)
		moved.pad_layout = "custom" # a later choice to roll on the right stick is kept
		moved.pad_binds.merge({"roll_left": "m|axis:2-", "roll_right": "m|axis:2+"}, true)
		moved.save_file()
		moved.load_file()
		check(moved.pad_binds.roll_left == "m|axis:2-", "and can be moved back")
	# Frame rate, and an aiming mark that keeps up with it
	check(Engine.max_fps == 120 and main.settings.frame_rate == 120, "120 frames a second is the default")
	main.settings.frame_rate = 0
	main._apply_settings()
	check(Engine.max_fps == 0, "or it follows the screen")
	main.settings.frame_rate = 120
	main._apply_settings()
	main._play("skua", "relay")
	main.session.fly = func(_d: Duel, _dt: float) -> ShipInput:
		var turning := ShipInput.new()
		turning.turn = Vector3(0, 1, 0)
		return turning
	main.session.duel.phase = Duel.Phase.FIGHT
	await ticks(45)
	var speed: float = Blaster.ALL[main.session.duel.fighters[0].guns[0]].speed
	var spots := []
	for t: float in [0.0, 0.5, 1.0]:
		var place: Transform3D = main.session._old[0].interpolate_with(main.session._place(0), t)
		spots.append((place.affine_inverse() * main.session.aim_point(speed, t)).normalized())
	var stray: float = rad_to_deg(spots[1].angle_to((spots[0] + spots[2]).normalized()))
	var turned: float = rad_to_deg(main.session._old[0].basis.z.angle_to(main.session._place(0).basis.z))
	check(turned > 0.5 and stray < 0.02, "the mark stays with the ship between steps: %.4f of %.2f degrees" % [stray, turned])
	main.session.fly = Callable()
	main._leave()
	c.use_layout("standard")
	main.menu.show_bindings(main.menu.show_title)
	await save("s_bindings_new")
	for id: String in Controls.LAYOUTS:
		var used := {}
		for action: Array in Controls.ACTIONS:
			var b: String = Controls.LAYOUTS[id][action[0]]
			if action[0] in Controls.LOOK:
				continue # shares its stick
			check_quiet(b == "" or not used.has(b), "%s uses %s twice" % [id, b])
			used[b] = true
	print("%d failed" % failures)
	quit(1 if failures else 0)


func check_quiet(ok: bool, what: String) -> void:
	if not ok:
		check(false, what)
