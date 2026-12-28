extends SceneTree
## What must not be left behind in a match: wrecks that pile up when nobody starts a new round,
## and a hidden map after the look was changed between two rounds.
## godot --headless --fixed-fps 60 --path . -s tests/test_wrecks.gd

const DT := 1.0 / 60.0

var main: Node
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


func frames(count: int) -> void:
	for n in count:
		await physics_frame
		await process_frame


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	main.settings.path = "user://test_wrecks.cfg"
	main.settings.username = "Tester"
	main.settings.fullscreen = false
	main.settings.launch_scene = false
	main.settings.realistic = false
	root.add_child(main)
	await frames(5)
	for where: String in ["relay", "mesa"]:
		await _wrecks(where)
	await _look()
	print("%d failed" % failures)
	main.queue_free()
	await process_frame
	quit(1 if failures else 0)


## A ship lost every two seconds, as in a busy chase or free for all.
func _wrecks(where: String) -> void:
	main.menu.start_practice.emit(where, false)
	await frames(5)
	var s: Session = main.session
	s.running = false
	var effects: Effects = s._effects
	var most := 0
	var young := true
	for n in 40:
		var left := effects.wreck(s.mine(), s._skin_of(s.mine()), s.duel.arena, func(_id: String, _at: Vector3, _pitch: float) -> void: pass)
		for t in 120:
			effects.animate(DT)
		young = young and is_instance_valid(left) and left.age < Wreck.WATCHED
		most = maxi(most, effects._wrecks.size())
	check(most <= Effects.MAX_WRECKS + 2, "%s: never more than a few wrecks at once: %d" % [where, most])
	check(young, "%s: the one that was just lost stays" % where)
	if s.land:
		for n in Effects.MAX_MARKS + 5:
			var at := s.mine().flight.position + Vector3(n * 9.0, 0, 0)
			at.y = s.land.ground(at.x, at.z).w + 1.0
			effects._scorch(s.land, at, 5.0)
		check(effects._marks.size() > 0, "%s: a crash burns the ground" % where)
	check(effects._marks.size() <= Effects.MAX_MARKS, "%s: burnt ground does not pile up: %d" % [where, effects._marks.size()])
	var last: Wreck = effects._wrecks[-1]
	if where == "mesa":
		for t in 60 * 8:
			effects.animate(DT)
		var lying := last.pieces.filter(func(c: Wreck.Chunk) -> bool: return c.still >= Wreck.REST).size()
		check(lying > last.pieces.size() / 2, "pieces come to rest: %d of %d" % [lying, last.pieces.size()])
	for t in int(Wreck.LASTS / DT) + 2:
		effects.animate(DT)
	await frames(2)
	check(effects._wrecks.is_empty() and not is_instance_valid(last), "%s: in the end nothing is left" % where)
	main._leave()
	await frames(5)


func _look() -> void:
	var s: Session = main.session
	main.menu.start_duel.emit("kestrel", "relay", true)
	for n in 60 * 10:
		await frames(1)
		if s.duel.phase == Duel.Phase.FIGHT:
			break
	s.duel.fighters[1].hull = 0.0
	for n in 60 * 10:
		await frames(1)
		if s.resting:
			break
	check(s.resting, "the round is over")
	main.settings.realistic = true
	main._apply_settings()
	check(not main.world.visible, "the map stays hidden behind the menu")
	s.next_round()
	await frames(20)
	check(s.running and main.world.visible and main.world.view._solids.visible, "with another look the next round still has its map")
	main._leave()
	await frames(5)
