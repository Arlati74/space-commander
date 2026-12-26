extends SceneTree
## The pilot climbing aboard: with a display, in real time.
## godot --path . -s tests/test_boarding.gd -- PICTURE_FOLDER

var main: Node
var out := ""
var failures := 0


func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	failures += 0 if ok else 1
	print("%s  %s" % ["ok  " if ok else "FAIL", what])


func until(done: Callable, seconds: float) -> bool:
	var limit := Time.get_ticks_msec() + seconds * 1000.0
	while not done.call():
		if Time.get_ticks_msec() > limit:
			return false
		await process_frame
	return true


func wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func save(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))


func press(key: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = key
		e.keycode = key
		e.pressed = down
		Input.parse_input_event(e)
		await process_frame


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	main.settings.path = "user://test_boarding.cfg"
	main.settings.username = "NOVA"
	main.settings.fullscreen = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(main.settings.path)) # from the last run
	check(main.settings.launch_scene, "on from the start")
	root.add_child(main)
	await process_frame
	var s: Session = main.session

	# A whole scene before a duel
	main.menu.start_duel.emit("kestrel", "relay", true)
	await process_frame
	check(s.boarding != null and s.running, "a duel opens with the pilot")
	var scene := s.boarding
	await press(KEY_SPACE)
	check(scene.time < Boarding.WALK, "the press that started the match does not skip")
	await until(func() -> bool: return scene.time > 1.0, 10)
	check(s.duel.phase_left == Duel.COUNTDOWN and s.duel.phase == Duel.Phase.COUNTDOWN, "the countdown waits")
	main._pause()
	var held := scene.time
	await wait(0.3)
	check(scene.time == held and main.menu.page == "pause", "pausing holds the scene")
	main._resume()
	await until(func() -> bool: return scene.inside, 30)
	check(s._models[0].inside and s._models[0].hull.visible, "then the view is from the seat, in the same ship")
	await until(func() -> bool: return s.boarding == null, 20)
	check(s.boarding == null and s._models[0]._canopy == null, "the canopy is sealed")
	await process_frame
	var seat: Vector3 = s.places[0] * s.mine().stats.eye
	check(main.camera.position.distance_to(seat) < 0.05, "the camera is in the seat")
	check(absf(main.camera.fov - main.settings.fov) < 0.01, "with the player's field of view")
	await until(func() -> bool: return s.duel.phase == Duel.Phase.FIGHT, 20)
	check(s.duel.phase == Duel.Phase.FIGHT, "the fight starts")
	await until(func() -> bool: return not is_instance_valid(scene), 20)
	check(not is_instance_valid(scene), "the deck is gone")

	# A rematch goes straight to the countdown
	main.menu.restart.emit()
	await process_frame
	check(s.boarding == null and s.duel.phase == Duel.Phase.COUNTDOWN, "a restart has no scene")
	main._leave()

	# Skipping, over a planet, from the chase view
	main.settings.cockpit_view = false
	main.settings.ship = "condor"
	main.menu.start_practice.emit("mesa", true)
	await until(func() -> bool: return s.boarding.time > 0.8, 20)
	await save("board_walk")
	check(s.mine().flight.position == s.land.spawn.origin, "the ship stays put meanwhile")
	await press(KEY_SPACE)
	check(s.boarding.time >= Boarding.INSIDE - 0.1, "a press skips to the seat")
	check(main.settings.cockpit_view == false, "and does nothing else")
	await until(func() -> bool: return s.boarding == null, 20)
	await process_frame
	await process_frame
	check(not s._models[0].inside and s._models[0]._seat == null, "the chase view shows the ship closed")
	check(s.mine().flight.velocity.length() > 50.0, "the ship is thrown off the deck")
	await save("board_after")

	# Leaving in the middle
	main.menu.start_practice.emit("moon", true)
	await until(func() -> bool: return s.boarding.time > 0.4, 20)
	main._leave()
	await wait(0.3)
	check(s.boarding == null and main.menu.page == "title" and s.get_children().all(func(n: Node) -> bool: return not n is Boarding), "leaving clears it away")

	# It is one shot from beginning to end: no jump, and the pilot is out of the picture
	# before they are taken away
	main.settings.cockpit_view = true
	for id in ShipStats.IDS:
		var guns: Array[String] = ["pulse"]
		var stats := ShipStats.by_id(id)
		var model := ShipModel.new(stats, guns, {}, true)
		root.add_child(model)
		var straight := true
		for lens: float in [60.0, 75.0, 110.0]:
			for shape: float in [1.5, 16.0 / 9.0, 21.0 / 9.0]:
				model.fit_frame(lens, shape)
				var corner := Vector3(tan(deg_to_rad(lens * 0.5)) * shape, tan(deg_to_rad(lens * 0.5)), -1.0)
				for side in 2:
					var bar: Node3D = model._frame.get_child(side)
					var foot := bar.position + model._frame.position
					var line := foot.cross(bar.transform.basis.y).normalized() # from the eye, all of the bar lies in this plane
					straight = straight and absf(line.dot(corner * Vector3(1 - 2 * side, 1, 1))) < 0.001
		check(straight, "%s: the frame's bars run straight to the screen's top corners" % id)
		var b := Boarding.new(stats, Skins.BY_SHIP[id][0], model, main.sounds, main.settings)
		root.add_child(b)
		var turn := 0.0
		var move := 0.0
		var seen := false # the pilot, at the widest view and on a wide screen
		var gone_at := 0.0
		var back := false
		var before := b.view
		var heard: int = main.sounds._next
		var heard_at := 0.0
		var pause := 9.0 # shortest time between two sounds
		while b.advance(1.0 / 60.0):
			turn = maxf(turn, before.basis.get_rotation_quaternion().angle_to(b.view.basis.get_rotation_quaternion()))
			move = maxf(move, before.origin.distance_to(b.view.origin))
			before = b.view
			if main.sounds._next != heard:
				pause = minf(pause, b.time - heard_at)
				heard = main.sounds._next
				heard_at = b.time
			if b.time > Boarding.INSIDE - Boarding.DIVE and b._figure.visible:
				seen = false
				for part: MeshInstance3D in b._figure.get_children():
					for corner in 8:
						var at: Vector3 = b.view.affine_inverse() * part.transform * part.mesh.get_aabb().get_endpoint(corner)
						if at.z < -0.1 and absf(at.y / at.z) < tan(deg_to_rad(b.lens * 0.5)) and absf(at.x / at.z) < tan(deg_to_rad(b.lens * 0.5)) * 1.78:
							seen = true
				if seen:
					back = back or gone_at > 0.0
				elif gone_at == 0.0:
					gone_at = b.time
		check(pause > 0.15, "%s: no sound stutters (%.2f s apart at least)" % [id, pause])
		check(turn < deg_to_rad(4.0) and move < 0.12, "%s: one smooth shot (%.1f degrees and %.2f m a frame at most)" % [id, rad_to_deg(turn), move])
		check(not seen and gone_at > 0.0 and not back, "%s: the pilot leaves the picture once (%.2f s before the seat)" % [id, Boarding.INSIDE - gone_at])
		var frame := b.view
		check(frame.is_equal_approx(Transform3D(Basis.IDENTITY, stats.eye)) or frame.origin.distance_to(stats.eye) < 0.002, "%s: it ends where play begins" % id)
		b.queue_free()
		model.queue_free()

	# Every ship: feet and hands stay within reach, and the pilot ends up in the seat
	for id in ShipStats.IDS:
		var guns: Array[String] = ["pulse"]
		var stats := ShipStats.by_id(id)
		var model := ShipModel.new(stats, guns, {}, true)
		root.add_child(model)
		var b := Boarding.new(stats, Skins.BY_SHIP[id][0], model, main.sounds, main.settings)
		root.add_child(b)
		var jump := 0.0
		var from := b._figure._body.position
		var stretch := 0.0
		var clear := 1.0 # how far the soles pass above the edge of the cockpit
		while b.advance(1.0 / 60.0):
			var now: Vector3 = b._figure._body.position
			jump = maxf(jump, now.distance_to(from))
			from = now
			for side in 2:
				var shin: Node3D = b._figure._limbs[["shin", side]]
				var foot: Node3D = b._figure._limbs[["foot", side]]
				if absf(foot.position.x + b._sill) < 0.12 and b.time > Boarding.WALK + Boarding.CLIMB:
					clear = minf(clear, foot.position.y - ShipModel.decking(id, stats.eye.z) - 0.05)
				stretch = maxf(stretch, (shin.transform * Vector3(0, 0, -PilotFigure.SHIN)).distance_to(foot.transform * Vector3(0, PilotFigure.ANKLE, 0.02)))
		check(jump < 0.09, "%s: the pilot moves smoothly (%.3f m a frame at most)" % [id, jump])
		check(stretch < 0.05, "%s: legs reach their feet (%.3f m off at most)" % [id, stretch])
		check(clear > 0.0, "%s: the hop clears the edge (by %.2f m)" % [id, clear])
		check(b._head.y <= ShipModel.canopy_size(id, stats.eye.z).y - 0.2, "%s: the head fits under the glass" % id)
		b.queue_free()
		model.queue_free()
	print("%d failed" % failures)
	quit(1 if failures else 0)
