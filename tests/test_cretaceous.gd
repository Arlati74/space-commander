extends SceneTree
## The Cretaceous map: animals that wake, geysers, the sea and the asteroid.
## godot --headless --path . -s tests/test_cretaceous.gd [-- rules sea skua kestrel condor]
## Its canyons are flown in test_surface.gd -- cretaceous.

const DT := 1.0 / 60.0
var failures := 0


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


func _initialize() -> void:
	# Each part can be asked for alone, so that they can run side by side.
	var only := OS.get_cmdline_user_args()
	if only.is_empty() or "rules" in only:
		_rounds(); _shelter(); _rex(); _geyser(); _shores()
	for ship in ShipStats.IDS:
		if only.is_empty() or ship in only:
			_chase(ship)
	if only.is_empty() or "sea" in only:
		for kind: String in ["mosasaurs", "long_necks", "turtles", "sea_stacks", "flock"]:
			_sail(kind)
	print("%d failed" % failures)
	quit(1 if failures else 0)


func _set_up(seed_value: int, ship := "kestrel") -> Array:
	var land := Surface.make(seed_value, "cretaceous") as Cretaceous
	var pilot := Fighter.new(ship, ["pulse"] as Array[String], 0, "A")
	pilot.retune(Surface.tuned(ship))
	pilot.reset(land.spawn)
	pilot.flight.velocity = pilot.flight.forward() * 250.0
	return [land, pilot]


## The asteroid comes back for as long as one flies, and never harms the ship.
func _rounds() -> void:
	var set_up := _set_up(3)
	var land: Cretaceous = set_up[0]
	var pilot: Fighter = set_up[1]
	var run := LowRun.new()
	var wilds := Wilds.new()
	var said := PackedStringArray()
	var first := 0.0
	var step := Vector3(0, 0, -pilot.stats.cruise_speed)
	land.impact = Impact.new()
	pilot.flight.position.y = 1500.0
	pilot.flight.velocity = step
	var health := pilot.hull + pilot.shield
	for t in 20 * 330:
		pilot.flight.position += step / 20.0
		for e in wilds.step(pilot, land, run, 1.0 / 20.0):
			if e.type == "asteroid":
				said.append(e.what)
				first = t / 20.0 if first == 0.0 else first
	check(absf(first - Impact.FIRST) < 1.0, "the first one shows itself after %.0f s" % first)
	check(said.count("strike") >= 2 and said.count("clear") >= 2, "it returns: %s" % ", ".join(said))
	check(said.count("caught") >= said.count("strike") - 1, "without boost the blast gets there")
	check(pilot.is_alive() and pilot.hull + pilot.shield == health, "and does no damage")


## In the dust the ship can be thrown against rock and flies on.
func _shelter() -> void:
	var set_up := _set_up(3)
	var land: Cretaceous = set_up[0]
	var pilot: Fighter = set_up[1]
	for sheltered: bool in [true, false]:
		var duel := Duel.new(land, [pilot] as Array[Fighter], 1, true)
		duel.phase = Duel.Phase.FIGHT
		duel.wreck_speed = INF if sheltered else Surface.CRASH
		pilot.flight.position = land.spawn.origin
		pilot.flight.velocity = Vector3(0, -400, 0)
		for t in 60:
			duel.step(DT)
		check(pilot.is_alive() == sheltered, "hitting the ground in the dust is only a bump" if sheltered else "and a crash without it")


func _find(kind: String, seed_value := 12) -> Array:
	var land := Surface.make(seed_value, "cretaceous") as Cretaceous
	land.shape = land.shape.duplicate(true)
	land.shape.busy = 1.0
	land.shape.canyon = {kind: 1.0}
	land.shape.open = {}
	for n in 900:
		for o in land.obstacles(Vector2i(n % 30 - 15, n / 30 - 15)):
			if o.kind == kind:
				return [land, o]
	return []


func _rex() -> void:
	var found := _find("rex")
	var land: Cretaceous = found[0]
	var o: Surface.Obstacle = found[1]
	var pilot := Fighter.new("kestrel", ["pulse"] as Array[String], 0, "A")
	pilot.reset(land.spawn)
	var run := LowRun.new()
	var wilds := Wilds.new()
	Solid.clock = 100.0
	var jaws := func(solids: Array[Solid]) -> Vector3: # the part that has gone farthest from its place
		var most := Vector3.ZERO
		for part in solids:
			if part.motion and part.motion.alarm:
				var moved := part.motion.pose(Solid.clock) * part.a - part.a
				most = moved if moved.length() > most.length() else most
		return most
	check((jaws.call(o.parts) as Vector3).length() < 3.0, "a T. rex waits among its trees")
	var middle := o.at + o.alarm.middle
	var way := land.canyon_ahead(o.at, Vector3.FORWARD, 60.0) - o.at
	way = Vector3(way.x, 0, way.z).normalized()
	var woken := -1.0
	var paid := false
	var farthest := 0.0
	var at_ship := 0.0
	for t in 60 * 6:
		Solid.clock += DT
		var place := middle - way * 1000.0 + way * 300.0 * t * DT + Vector3(0, 10, 0)
		pilot.flight.position = place - land.shift()
		pilot.flight.velocity = way * 300.0
		for e in wilds.step(pilot, land, run, DT):
			if e.type == "woken" and e.kind == "rex" and (e.at + land.shift()).distance_to(middle) < 1.0 and woken < 0.0:
				woken = (middle - place).length() / 300.0
			paid = paid or e.type == "trick"
		var moved: Vector3 = jaws.call(o.parts)
		farthest = maxf(farthest, moved.length())
		if (middle - place).length() < 12.0:
			at_ship = moved.length()
	check(absf(woken - Wilds.REX_WARNING) < 0.2, "it wakes %.1f s before the ship is there" % woken)
	check(at_ship > 60.0, "and is out when the ship passes: %.0f m" % at_ship)
	check(paid, "passing close to it pays")
	Solid.clock += 20.0
	check((jaws.call(o.parts) as Vector3).length() < 3.0, "then it goes back, and can wake again")


func _geyser() -> void:
	var found := _find("geysers")
	var land: Cretaceous = found[0]
	var o: Surface.Obstacle = found[1]
	var pilot := Fighter.new("kestrel", ["pulse"] as Array[String], 0, "A")
	pilot.reset(land.spawn)
	var run := LowRun.new()
	var wilds := Wilds.new()
	var jet: Solid
	for part in o.parts:
		if part.lifts:
			jet = part
	var highest := 0.0
	var paid := 0
	for t in 60 * 12:
		Solid.clock += DT
		var foot := jet.motion.pose(Solid.clock) * jet.a
		pilot.flight.position = o.at - land.shift() + Vector3(foot.x, 60, foot.z)
		pilot.flight.velocity = Vector3(200, 0, 0) if not wilds.riding else pilot.flight.velocity
		for e in wilds.step(pilot, land, run, DT):
			paid += int(e.type == "trick")
		highest = maxf(highest, pilot.flight.velocity.y)
	check(highest > 100.0 and highest <= Wilds.THROWN + 1.0, "a geyser throws the ship up: %.0f m/s" % highest)
	check(paid >= 1, "and that pays")


## What swims stands in water, and the sea is wide enough to matter.
func _shores() -> void:
	var stranded := 0
	var swimming := 0
	var out := 0
	for seed_value in 3:
		var land := Surface.make(seed_value + 20, "cretaceous") as Cretaceous
		for n in 3000:
			out += int(land.sea(n * 173.0, n * 311.0) >= 1.0)
		for x in range(-22, 22):
			for z in range(-22, 22):
				for o in land.obstacles(Vector2i(x, z)):
					if o.kind in ["long_necks", "turtles"]:
						swimming += 1
						stranded += int(absf(o.at.y) > 60.0)
	print("      sea on %d%% of the land, %d herds in it" % [out / 90, swimming])
	check(swimming > 0 and stranded == 0, "sea animals are in the sea")


## A pilot in the canyons: at cruise speed the blast gets there late in the chase, with boost it does not.
func _chase(ship: String) -> void:
	for boost: bool in [false, true]:
		var won := 0
		var tried := 0
		for seed_value in 7 if boost else 4:
			var set_up := _set_up(seed_value + 40, ship)
			var land: Cretaceous = set_up[0]
			var f: FlightModel = set_up[1].flight
			var impact := land.impact
			impact.phase = Impact.Phase.COMING
			impact.time = 21.0
			for t in 60 * 20:
				Solid.clock += DT
				f.step(CanyonPilot.think(land, f, boost and impact.phase == Impact.Phase.CHASE), DT)
				var crashed := land.collide(f) > Surface.CRASH
				var said := impact.step(f.position + land.shift(), f.velocity, f.stats.cruise_speed, true, DT)
				if crashed or "outrun" in said or "caught" in said:
					tried += int(not crashed)
					won += int("outrun" in said)
					break
				if f.position.length() > 4000.0:
					f.position -= land.recentre(f.position)
		if boost:
			check(tried >= 1 and won == tried, "a boosting %s outruns the blast: %d of %d" % [ship, won, tried])
		else:
			check(tried >= 3 and won == 0, "a %s that doesn't boost is caught: %d of %d" % [ship, tried - won, tried])


## Out at sea with nothing but one kind: can it be flown?
func _sail(kind: String) -> void:
	var crashes := 0
	var met := {}
	var flown := 0.0
	for seed_value in 8:
		var land := Surface.make(seed_value + 60, "cretaceous") as Cretaceous
		land.shape = land.shape.duplicate(true)
		land.shape.busy = 1.0
		land.shape.canyon = {}
		land.shape.open = {}
		land.shape.sea = {kind: 1.0}
		land.shape.sea_open = {}
		var from := Vector3.INF
		for n in 4000: # a canyon under the sea
			var q := Vector2.from_angle(n * 2.4) * sqrt(n) * 90.0
			if land.sea(q.x, q.y) >= 1.0 and absf(land._paths.get_noise_2d(q.x, q.y)) < 0.01:
				from = Vector3(q.x, 90, q.y)
				break
		if from == Vector3.INF:
			continue
		var f := FlightModel.new(Surface.tuned("kestrel"))
		f.position = from - land.shift()
		var along := land.canyon_ahead(f.position, Vector3.FORWARD, 100.0) - f.position
		f.rotation = Basis.looking_at(Vector3(along.x, 0, along.z)).get_rotation_quaternion()
		f.velocity = f.forward() * 250.0
		for t in 60 * 14:
			Solid.clock += DT
			f.step(CanyonPilot.think(land, f, false), DT)
			flown += f.velocity.length() * DT
			for o in land.near(f.position):
				met[o.at] = true
			if land.collide(f) > Surface.CRASH:
				crashes += 1
				f.position.y += 260.0
				f.velocity = f.forward() * 250.0
	check(met.size() > 3 and crashes <= maxi(met.size() / 8, 1), "%s: %d crashes among %d of them in %.0f km" % [kind, crashes, met.size(), flown / 1000.0])
