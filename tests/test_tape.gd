extends SceneTree
## The black box recording: its lines wait their turn, and it never flashes too much.
## godot --headless --path . -s tests/test_tape.gd

const DT := 1.0 / 60.0

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


func _run() -> void:
	var tape := Tape.new()
	root.add_child(tape)
	tape.set_process(false)
	tape.on = true
	_lines(tape)
	_static(tape, false)
	_static(tape, true)
	_ending(tape)
	print("%d failed" % failures)
	quit(mini(failures, 1))


func _lines(tape: Tape) -> void:
	var heard: Array[String] = []
	tape.spoke.connect(func(_who: String, text: String) -> void: heard.append(text))
	for n in 6:
		tape.say("CDR", str(n))
	check(heard == (["0"] as Array[String]), "the first line starts at once")
	for n in 125:
		tape._process(DT)
	check(heard.size() == 1, "a short line stays for two seconds")
	for n in 1200:
		tape._process(DT)
	check(heard == (["0", "3", "4", "5"] as Array[String]), "three wait, and the oldest of them give way: %s" % [heard])
	check(tape._line.is_empty(), "then it is quiet")


## Asks for far too much, all the time.
func _static(tape: Tape, calm: bool) -> void:
	tape.reset()
	tape.calm = calm
	tape.decay = 1.0
	var most := 0.0
	var bursts := PackedInt32Array([0, 0, 0, 0])
	var lit := [false, false, false, false]
	const SECONDS := 60
	for n in SECONDS * 60:
		if n % 7 == 0:
			tape.glitch(1.0, 0.05)
		tape._process(DT)
		var covered := 0.0
		for i in 4:
			var band := tape._band(i)
			covered += band.y
			var now := band.z > (0.03 if lit[i] else 0.1)
			if now and not lit[i]:
				bursts[i] += 1
			lit[i] = now
		most = maxf(most, covered)
	var often := 0.0
	for count in bursts:
		often = maxf(often, float(count) / SECONDS)
	check(most > 0.0 and most <= 0.25, "%s: static covers %d%% at most" % ["calm" if calm else "usual", roundi(most * 100.0)])
	check(often <= (0.6 if calm else 3.0), "and each band comes %.1f times a second at most" % often)


func _ending(tape: Tape) -> void:
	tape.reset()
	tape.calm = false
	tape.clock = 27000.0
	tape.title_card("A", "B", 1.0, true)
	check(tape.covers(), "a full title hides the picture")
	for n in 100:
		tape._process(DT)
	check(not tape.covers(), "and then it is back")
	tape.stop_tape("LAST")
	tape.clock = 28000.0
	for n in 100:
		tape._process(DT)
	check(tape.covers() and tape._timecode() == "07:30:00:00", "the end stops the clock: %s" % tape._timecode())
	tape.reset()
	check(not tape.covers(), "a reset starts afresh")
