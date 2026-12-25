extends SceneTree
## The points for daring flying. godot --headless --path . -s tests/test_low_run.gd

const DT := 1.0 / 60.0
const RADIUS := 6.0
var SHAPE := ShipShape.ball(RADIUS)
const HIGH := 1500.0 ## up here there is no ground to earn anything from

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


## Land with nothing standing on it but what is given, around the place `at`.
func bare(at: Vector3, parts: Array[Solid] = []) -> Surface:
	var land := Surface.make(3, "mesa")
	var side := Surface.CHUNK * Surface.CELL
	for x in range(-4, 5):
		for z in range(-4, 5):
			var none: Array[Surface.Obstacle] = []
			land._near[Vector2i(x, z) + Vector2i(floori(at.x / side), floori(at.z / side))] = none
	if not parts.is_empty():
		var o := Surface.Obstacle.new()
		o.at = at
		o.parts = parts
		for part in parts:
			o.reach = maxf(o.reach, part.reach())
		land._near[Vector2i(floori(at.x / side), floori(at.z / side))].append(o)
	return land


func post(x: float, radius := 8.0) -> Solid:
	return Solid.bar(Vector3(x, -80, 0), Vector3(x, 80, 0), radius, radius)


## Flies straight along -Z past whole-world place `at`, offset by `off`, and
## returns what was earned. `move_at` moves the world half way there.
func fly(run: LowRun, land: Surface, at: Vector3, off: Vector3, speed := 300.0, move_at := 999999, cruise := INF, top := INF) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var whole := at + off + Vector3(0, 0, 300)
	var n := 0
	while whole.z > at.z - 300.0:
		var next := whole + Vector3(0, 0, -speed * DT)
		if n == move_at:
			land.origin += Vector2i(160, -80)
		out.append_array(run.step(whole - land.shift(), next - land.shift(), land, SHAPE, DT, cruise, top))
		whole = next
		n += 1
	return out


func kinds(tricks: Array[Dictionary]) -> Array:
	return tricks.map(func(t: Dictionary) -> String: return t.kind)


func _run() -> void:
	var at := Vector3(100, HIGH, 100)
	var run := LowRun.new()
	var land := bare(at, [post(0)])

	var got := fly(run, land, at, Vector3(8 + RADIUS + 5, 0, 0))
	check(kinds(got) == ["close"], "passing close counts once: %s" % [kinds(got)])
	check(run.score == got[0].points and got[0].points > 0, "and scores %d" % run.score)
	var near_points: int = got[0].points
	run.reset()
	got = fly(run, land, at, Vector3(8 + RADIUS + 1, 0, 0), 700.0)
	check(got.size() == 1 and got[0].points > near_points, "closer and faster pays more: %s > %d" % [got[0].points if got else 0, near_points])
	run.reset()
	check(fly(run, land, at, Vector3(8 + RADIUS + 25, 0, 0)).is_empty() and run.score == 0.0, "passing far does not count")
	check(fly(run, land, at, Vector3(8 + RADIUS + 5, 0, 0), 120.0).is_empty(), "nor does creeping past")

	# Into it: the game pushes the ship out to touching and reports the bump.
	run.reset()
	var tricks: Array[Dictionary] = []
	for n in 40:
		var z := 100.0 - n * 5.0
		var x := 8.0 + RADIUS + maxf(0.0, absf(z) - 40.0) * 0.2
		if n == 20:
			run.bumped()
		tricks.append_array(run.step(at + Vector3(x, 0, z + 5.0), at + Vector3(x, 0, z), land, SHAPE, DT))
	check(tricks.is_empty(), "grazing it does not count: %s" % [kinds(tricks)])
	run.reset()
	for n in 21:
		var z := 100.0 - n * 5.0
		tricks.append_array(run.step(at + Vector3(22, 0, z + 5.0), at + Vector3(22, 0, z), land, SHAPE, DT))
	run.crash()
	tricks.append_array(fly(run, bare(at), at, Vector3(40, 0, 0)))
	check(tricks.is_empty() and run.score == 0.0, "a crash part way through earns nothing")

	# Between two posts, not close to either
	run.reset()
	var gate := bare(at, [post(-55), post(55)])
	got = fly(run, gate, at, Vector3.ZERO)
	check(kinds(got) == ["thread"], "threading a gate counts once: %s" % [kinds(got)])
	got = fly(run, bare(at, [post(-55)]), at, Vector3.ZERO)
	check(got.is_empty(), "one post beside is not a gate")
	var arch: Array[Solid] = [post(-60), post(60), Solid.bar(Vector3(-60, 60, 0), Vector3(60, 60, 0), 10, 10)]
	run.reset()
	got = fly(run, bare(at, arch), at, Vector3(0, 20, 0), 700.0)
	check(kinds(got) == ["thread"], "threading an arch counts once, even boosting: %s" % [kinds(got)])
	got = fly(run, bare(at, arch), at, Vector3(0, 130, 0))
	check(got.is_empty(), "flying over it does not: %s" % [kinds(got)])

	# Under a bridge, with the ground below
	var spot := Surface.make(3, "mesa").spawn.origin
	var floor_y := bare(spot).ground(spot.x, spot.z).w
	var under := Vector3(spot.x, floor_y + 60.0, spot.z)
	var bridge: Array[Solid] = [Solid.block(Vector3(0, 45, 0), Vector3(120, 8, 10))]
	run.reset()
	got = fly(run, bare(under, bridge), under, Vector3.ZERO)
	check("thread" in kinds(got) and kinds(got).count("thread") == 1, "under a bridge is threading too: %s" % [kinds(got)])

	# Boosted: the same trick pays more the further it is above normal top speed
	for beside: Vector3 in [Vector3.ZERO, Vector3(-55 + 8 + RADIUS + 5, 0, 0)]:
		var here: Array[Solid] = [post(-55)]
		if beside == Vector3.ZERO:
			here.append(post(55))
		var paid := {}
		for speed: float in [330.0, 379.0, 380.0, 495.0, 640.0, 650.0, 660.0]:
			run.reset()
			got = fly(run, bare(at, here), at, beside, speed, 999999, 330.0, 660.0)
			paid[speed] = got[0] if got.size() == 1 else {"points": 0, "rush": -1}
		var usual: int = paid[330.0].points
		check(usual > 0 and paid[330.0].rush == 0 and paid[379.0].rush == 0 and absi(paid[379.0].points - usual) <= 10, "49 above top speed is not boosted")
		check(paid[380.0].rush == 1 and paid[495.0].rush == 1 and paid[640.0].rush == 1, "from 50 above it is")
		check(absf(paid[495.0].points - usual * 1.5) <= 25.0, "half as fast again pays half as much again: %d, %d" % [usual, paid[495.0].points])
		check(paid[380.0].points > usual and paid[640.0].points > paid[495.0].points, "faster pays more")
		check(paid[650.0].rush == 2 and paid[660.0].rush == 2, "top boost speed is super, with a little slack")
		check(absf(paid[660.0].points - usual * 2.0 * LowRun.SUPER) <= 40.0, "and pays 30%% more than the best boosted one: %d" % paid[660.0].points)

	# The combo grows, and runs out
	run.reset()
	got = fly(run, gate, at, Vector3.ZERO)
	got.append_array(fly(run, gate, at, Vector3.ZERO))
	check(run.combo == 2 and got.size() == 2 and got[1].points == got[0].points * 2, "a second trick in time is worth double: %s" % [got.map(func(t: Dictionary) -> int: return t.points)])
	var idle := bare(at)
	for n in 60 * 5:
		run.step(at, at + Vector3(0, 0, -5), idle, SHAPE, DT)
	check(run.combo == 0 and run.combo_left == 0.0, "the combo runs out")
	got = fly(run, gate, at, Vector3.ZERO)
	check(got.size() == 1 and got[0].combo == 1, "and starts again at one")

	_rolling()

	# Moving the world
	for move: int in [50, 57, 60, 61, 64]:
		run.reset()
		var here := bare(at, [post(19)])
		got = fly(run, here, at, Vector3.ZERO)
		var still := run.score
		run.reset()
		var moved := fly(run, bare(at, [post(19)]), at, Vector3.ZERO, 300.0, move)
		check(run.score == still and kinds(moved) == kinds(got) and still > 0, "moving the world at step %d changes nothing: %s %d" % [move, kinds(moved), run.score])

	# The ground: down close and away again, once; then held low, slowly adding up
	var plain := bare(spot)
	var way := -Surface.make(3, "mesa").spawn.basis.z
	var heights := func(clearance: Callable, seconds: float) -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		var last := Vector3.INF
		for n in roundi(seconds * 60.0):
			var p := spot + way * n * 3.0 # 180 m/s
			p.y = plain.ground(p.x, p.z).w + RADIUS + clearance.call(n / 60.0)
			if last != Vector3.INF:
				out.append_array(run.step(last, p, plain, SHAPE, DT))
			last = p
		return out
	run.reset()
	got = heights.call(func(t: float) -> float: return 6.0 + absf(t - 1.0) * 40.0, 2.0)
	check(got.size() == 1 and got[0].kind in ["ground", "wall"], "a dip to the ground counts once: %s" % [kinds(got)])
	run.reset()
	got = heights.call(func(_t: float) -> float: return 16.0, 4.0)
	check(got.is_empty() and run.score > 40.0 and run.score < 100.0 and run.skimming, "skimming adds up slowly: %d in 4 s" % run.score)
	run.reset()
	got = heights.call(func(_t: float) -> float: return 70.0, 3.0)
	check(got.is_empty() and run.score == 0.0, "high up earns nothing")

	# Speed: in real land, with the autopilot's way down the canyon
	var total := 0
	var steps := 0
	var worst := 0
	var score := 0.0
	var seen := {}
	for seed_value: int in [1, 5, 9]:
		var real := Surface.make(seed_value, "dusk")
		var place := real.spawn.origin
		var heading := -real.spawn.basis.z
		run.reset()
		for n in 1500:
			var ahead := real.canyon_ahead(place, heading, 150.0) + Vector3(0, 30, 0)
			heading = heading.slerp((ahead - place).normalized(), 0.08).normalized()
			var next := place + heading * 5.0
			real.near(next) # the game has this cached for collisions
			var t := Time.get_ticks_usec()
			for trick in run.step(place, next, real, SHAPE, DT):
				seen[trick.kind] = seen.get(trick.kind, 0) + 1
			t = Time.get_ticks_usec() - t
			total += t
			worst = maxi(worst, t)
			steps += 1
			place = next
		score += run.score
	print("      %.0f us a step, worst %d us; %s, %d points" % [float(total) / steps, worst, seen, score])
	check(float(total) / steps < 150.0, "cheap enough")
	_records()
	print("%d failed" % failures)
	quit(1 if failures else 0)


## Rolls the ship while it flies on, through `turn` degrees at `rate` degrees a second.
func roll(run: LowRun, land: Surface, turn: float, rate: float, speed := 300.0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for n in roundi(absf(turn / rate) * 60.0) + 1:
		if n > 0:
			_lie = _lie * Basis(Vector3.BACK, deg_to_rad(rate * signf(turn)) * DT)
		out.append_array(run.step(ROLL_AT, ROLL_AT + Vector3(0, 0, -speed * DT), land, SHAPE, DT, 330.0, 660.0, _lie))
	return out

const ROLL_AT := Vector3(100, HIGH, 100)
var _lie := Basis.IDENTITY


func _rolling() -> void:
	var run := LowRun.new()
	var land := bare(ROLL_AT)
	var points := func(tricks: Array[Dictionary]) -> Array: return tricks.map(func(t: Dictionary) -> int: return t.points)
	for way: float in [1.0, -1.0]:
		run.reset()
		check(roll(run, land, way * 350.0, 150.0).is_empty(), "most of a roll is not a roll")
		var got := roll(run, land, way * 15.0, 150.0)
		check(kinds(got) == ["roll"] and got[0].points == 150 and run.score == 150.0 and run.combo == 1, "a full one pays, and starts a combo: %s" % [points.call(got)])
	run.reset()
	check(roll(run, land, 365.0, 150.0, 100.0).is_empty(), "too slow a ship earns nothing")
	run.reset()
	check(roll(run, land, 300.0, 150.0).is_empty() and roll(run, land, -300.0, 150.0).is_empty(), "nor does swinging to and fro")
	run.reset()
	roll(run, land, 200.0, 150.0)
	roll(run, land, 1.0, 1.0)
	check(roll(run, land, 200.0, 150.0).is_empty(), "nor one with a rest halfway")
	run.reset()
	check(roll(run, land, 720.0, 20.0).is_empty(), "nor slowly leaning over")
	run.reset()
	roll(run, land, 200.0, 150.0)
	run.bumped()
	check(roll(run, land, 200.0, 150.0).is_empty(), "nor one that hits something")
	run.reset()
	roll(run, land, 200.0, 150.0)
	run.crash()
	check(roll(run, land, 200.0, 150.0).is_empty(), "nor one across a crash")
	run.reset()
	var fast := roll(run, land, 365.0, 150.0, 495.0)
	check(fast.size() == 1 and fast[0].points == 230 and fast[0].rush == 1, "boosted pays more: %s" % [points.call(fast)])

	# Rolling for ever
	run.reset()
	var got := roll(run, land, 360.0 * 40, 150.0)
	check(points.call(got) == [150, 80, 40], "rolling on and on soon pays nothing: %s" % [points.call(got)])
	check(run.combo == 0, "and does not hold the combo")
	roll(run, land, 1.0, 1.0) # level out
	run.prize("turret", 400, 300.0)
	got = roll(run, land, 365.0, 150.0)
	check(points.call(got) == [300] and run.combo == 2, "until there is another trick: %s" % [points.call(got)])

	# Something done during a roll
	var with := func(tricks: int, before := 100.0, after := 265.0) -> Array[Dictionary]:
		run.reset()
		roll(run, land, before, 150.0)
		for n in tricks:
			run.prize("turret", 0, 300.0)
		return roll(run, land, after, 150.0)
	var one: Array[Dictionary] = with.call(1)
	check(kinds(one) == ["trick_roll"] and one[0].points == 600 and run.combo == 2, "a trick during a roll makes it worth more: %s" % [points.call(one)])
	var three: Array[Dictionary] = with.call(3)
	var eight: Array[Dictionary] = with.call(8)
	check(three[0].points == 600 * 4 and eight[0].points == 600 * 5, "more of them more still, up to three: %s, %s" % [points.call(three), points.call(eight)])
	check(with.call(1, 100.0, 200.0).is_empty(), "but only once the roll is complete")
	run.reset()
	run.prize("turret", 0, 300.0)
	roll(run, land, 1.0, 1.0)
	one = roll(run, land, 365.0, 150.0)
	check(kinds(one) == ["roll"], "a trick before it does not count as during it")
	with.call(1)
	check(kinds(roll(run, land, 360.0 * 40, 150.0)) == ["roll", "roll"], "and spinning on after it soon pays nothing")

	# As the ships really roll, along with some turning and climbing
	for ship in ShipStats.IDS:
		var f := FlightModel.new(Surface.tuned(ship))
		f.position = ROLL_AT
		f.velocity = f.forward() * 300.0
		var input := ShipInput.new()
		input.turn = Vector3(0.3, 0.3, 1.0)
		input.thrust.z = 1.0
		run.reset()
		var first := 0.0
		for n in 60 * 6:
			var from := f.position
			f.step(input, DT)
			for trick in run.step(from, f.position, land, f.stats.shape, DT, f.stats.cruise_speed, f.stats.boost_speed, Basis(f.rotation)):
				if trick.kind == "roll" and first == 0.0:
					first = n * DT
		check(first > 1.0 and first < 5.0, "a %s rolls in %.1f s" % [ship, first])


## Each planet has its own best run and score.
func _records() -> void:
	var path := "user://test_low_run.cfg"
	var old := ConfigFile.new() # as 0.19 left it
	old.set_value("game", "best_run", 81234.5)
	old.set_value("game", "best_score", 99000)
	old.save(path)
	var kept := GameSettings.new()
	kept.path = path
	kept.load_file()
	check(kept.best_run_on("mesa") == 0.0 and kept.best_score_on("mesa") == 0, "an old best counts for no planet, as nobody knows which it was")
	check(kept.keep_run("mesa", 5000.0, 700) and kept.keep_run("station", 900.0, 1200), "the first run on a planet is its best")
	check(not kept.keep_run("mesa", 4000.0, 600), "a worse one is not")
	check(kept.keep_run("mesa", 3000.0, 800), "a shorter one can still have the best score")
	kept.save_file()
	var again := GameSettings.new()
	again.path = path
	again.load_file()
	check(again.best_run_on("mesa") == 5000.0 and again.best_score_on("mesa") == 800, "and both are saved")
	check(again.best_run_on("station") == 900.0 and again.best_score_on("station") == 1200, "for each planet by itself")
	check(again.best_run_on("frost") == 0.0, "with nothing where nobody has flown")
	check(again.best_run == 81234.5 and again.best_score == 99000, "the old best is still in the file")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
