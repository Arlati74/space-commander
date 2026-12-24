extends SceneTree
## Is the endless canyon fun to fly? A simple pilot follows it at full speed.
## godot --headless --path . -s tests/test_surface.gd

const CanyonPilot := preload("res://tests/canyon_pilot.gd")
const DT := 1.0 / 60.0
var failures := 0
var detailed := "real" in OS.get_cmdline_user_args() ## the finer ground of the realistic style


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


func _initialize() -> void:
	_same_everywhere(); _solid(); _speed()
	# Every planet; each can be asked for alone, so that they can run side by side.
	var only := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return a != "real")
	for planet in Planets.IDS:
		if only.is_empty() or planet in only:
			for ship in ShipStats.IDS:
				_follow(planet, ship, false)
			_follow(planet, "skua", true)
	print("%d failed" % failures)
	quit(1 if failures else 0)


func _same_everywhere() -> void:
	var a := Surface.new(5)
	var b := Surface.new(5)
	var at := Vector3(7300, 0, -4100)
	var before := a.ground(at.x, at.z)
	var moved := a.recentre(at)
	check(before.is_equal_approx(a.ground(at.x - moved.x, at.z - moved.z)), "the land stays put when the world is moved")
	check(b.height(at.x, at.z) == a.height(at.x, at.z), "a seed always gives the same land")
	check(Surface.new(6).height(at.x, at.z) != a.height(at.x, at.z), "another seed gives another")
	var floors := 0
	for n in 4000:
		floors += int(a.height(n * 173.0, n * 311.0) < 90.0)
	print("      canyon floor covers %d%% of the land" % (floors / 40))


func _solid() -> void:
	for planet in Planets.IDS:
		_solid_on(planet)


func _solid_on(planet: String) -> void:
	var land := Surface.new(3, planet)
	land.set_detailed(detailed)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var sunk := 0
	var types := {}
	for n in 100:
		var f := FlightModel.new(Surface.tuned("kestrel"))
		f.position = Vector3(rng.randf_range(-6000, 6000), 0, rng.randf_range(-6000, 6000))
		f.position.y = land.ground(f.position.x, f.position.z).w + 170.0
		f.velocity = Vector3(rng.randfn(), -1.0, rng.randfn()).normalized() * 600.0
		var idle := ShipInput.new()
		idle.coupled = false
		for t in 90:
			f.step(idle, DT)
			land.collide(f)
			if land.above_ground(f.position) < -0.5:
				sunk += 1
	check(sunk == 0, "nothing gets under the ground on %s: %d" % [planet, sunk])
	for x in range(-20, 20):
		for z in range(-20, 20):
			for o in land.obstacles(Vector2i(x, z)):
				var kind := o.kind if o.kind else "spire" if o.radius > 0.0 else "bridge"
				types[kind] = types.get(kind, 0) + 1
	var tallest := 0.0
	var high := 0
	for n in 4000:
		var h := land.height(n * 173.0, n * 311.0)
		tallest = maxf(tallest, h)
		high += int(h > Surface.DEPTH + 250.0)
	print("      %s: tallest %.0f m, mountains on %d%% of the land" % [planet, tallest, high / 40])
	print("      in 1600 chunks: %s" % types)


func _speed() -> void:
	var land := Surface.new(1)
	var start := Time.get_ticks_usec()
	for n in 2000:
		land.height(n * 31.0, n * 17.0)
	print("      height: %.1f us" % ((Time.get_ticks_usec() - start) / 2000.0))
	var f := FlightModel.new(Surface.tuned("skua"))
	f.position = land.spawn.origin
	start = Time.get_ticks_usec()
	for n in 200:
		land.collide(f)
	print("      collide: %.0f us" % ((Time.get_ticks_usec() - start) / 200.0))


func _follow(planet: String, ship: String, boost: bool) -> void:
	var crashes := 0
	var scrapes := 0
	var flown := 0.0
	var top := 0.0
	var stuck := 0
	var causes := {}
	for seed_value in 4:
		var land := Surface.new(seed_value + 10, planet)
		land.set_detailed(detailed)
		var f := FlightModel.new(Surface.tuned(ship))
		f.position = land.spawn.origin
		f.rotation = land.spawn.basis.get_rotation_quaternion()
		f.velocity = f.forward() * 200.0
		for t in 60 * 40:
			var input := CanyonPilot.think(land, f, boost)
			f.step(input, DT)
			var hit := land.collide(f)
			if hit > Surface.CRASH:
				crashes += 1
				var by := "wall"
				for o in land.near(f.position):
					var place := f.position - (o.at - land.shift())
					for part in o.parts:
						if part.hard and part.gap(place).w < f.stats.collision_radius + 6.0:
							by = o.kind if o.kind else "spire" if o.radius > 0.0 else "bridge"
				causes[by] = causes.get(by, 0) + 1
				var again := land.start_near(f.position)
				f.position = again.origin
				f.rotation = again.basis.get_rotation_quaternion()
				f.velocity = f.forward() * 200.0
			elif hit > 5.0:
				scrapes += 1
			stuck += int(f.velocity.length() < 60.0)
			top = maxf(top, f.velocity.length())
			flown += f.velocity.length() * DT
			if f.position.length() > 4000.0:
				f.position -= land.recentre(f.position)
	print("      %s: %s%s: %.0f km, top %.0f m/s, %d crashes, %d scrapes, slow for %d ticks, hit %s" % [planet, ship, " boosting" if boost else "", flown / 1000.0, top, crashes, scrapes, stuck, causes])
	check(crashes <= flown / 1000.0 / (3.0 if boost else 6.0), "%s%s can follow the canyons" % [ship, " boosting" if boost else ""])
