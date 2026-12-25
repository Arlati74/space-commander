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
		_rounds(); _afresh(); _begin(); _shelter(); _forgiven(); _rex(); _hunt(); _far_shot(); _geyser(); _shores()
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


## A run that ends in burnt land leaves nothing of it to the next one.
func _afresh() -> void:
	var set_up := _set_up(3)
	var land: Cretaceous = set_up[0]
	var pilot: Fighter = set_up[1]
	var run := LowRun.new()
	var wilds := Wilds.new()
	land.impact.phase = Impact.Phase.CHASE
	land.impact.time = Impact.SECONDS[Impact.Phase.CHASE]
	for t in 60 * 5:
		wilds.step(pilot, land, run, DT)
	var before := land.impact.gloom
	wilds.reset(land)
	var now := land.impact
	check(before > 0.5 and now.gloom == 0.0 and now.burnt == 0.0 and now.phase == Impact.Phase.CALM, "after a crash the sky is clear again: gloom %.1f, then %.1f" % [before, now.gloom])
	check(absf(Impact.SECONDS[Impact.Phase.CALM] - now.time - Impact.FIRST) < 0.1, "and the asteroid starts over")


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


## Flights begin between trees or walls, not out in the open, and near the middle of the numbers.
func _begin() -> void:
	var open := 0
	var far := 0.0
	for seed_value in 30:
		var land := Surface.make(seed_value, "cretaceous") as Cretaceous
		var at := land.spawn.origin + land.shift()
		open += int(land.sea(at.x, at.z) > 0.5 or land.broad(at.x, at.z) > 0.5 and land.wood(at.x, at.z) < 0.5)
		far = maxf(far, land.spawn.origin.length())
	check(open == 0, "every flight begins held in: %d of 30 in the open" % open)
	check(far < 3000.0, "and near zero: %.0f m" % far)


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
	land.shape.gorge = {}
	land.shape.wood = {}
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


## Shot at from ahead of it, a T. rex goes down, pays once and is nothing to run into any more.
func _hunt() -> void:
	for gun: String in ["pulse", "scatter"]:
		var found := _find("rex")
		var land: Cretaceous = found[0]
		var o: Surface.Obstacle = found[1]
		var pilot := Fighter.new("kestrel", [gun] as Array[String], 0, "A")
		pilot.reset(land.spawn)
		var duel := Duel.new(land, [pilot] as Array[Fighter], 1, true)
		duel.phase = Duel.Phase.FIGHT
		var run := LowRun.new()
		var wilds := Wilds.new()
		Solid.clock = 100.0
		o.alarm.at = INF
		var body: Solid
		for part in o.parts:
			if part.hard and part.motion:
				body = part
				break
		var way := land.canyon_ahead(o.at, Vector3.FORWARD, 60.0) - o.at
		way = Vector3(way.x, 0, way.z).normalized()
		var hits := 0
		var paid := 0
		var fired := 0
		var down := 0.0
		for t in 60 * 6:
			Solid.clock += DT
			var middle := o.at - land.shift() + body.motion.pose(Solid.clock) * ((body.a + body.b) / 2.0)
			var from := o.at + o.alarm.middle - land.shift() - way * 260.0
			pilot.flight.position = from
			pilot.flight.velocity = way * 300.0
			if t % 6 == 0:
				var shot := Duel.Shot.new()
				shot.owner = 0
				shot.gun = gun
				shot.position = from
				shot.velocity = (middle - from).normalized() * 950.0
				var free := land.ray(from, shot.velocity / 950.0, 1400.0)
				shot.solid = free < 1400.0
				shot.life = free / 950.0
				duel.shots.append(shot)
				fired += int(paid == 0)
			duel._step_shots(DT)
			for e in wilds.step(pilot, land, run, DT, duel.shots, 0):
				hits += int(e.type in ["chipped", "felled"])
				if e.type == "trick" and e.kind == "rex_down":
					paid += 1
					down = e.points
		check(hits == 1 and paid == 1 and down == Wilds.REX_DOWN and body.dead(), "%s: a T. rex falls to a single hit, once: %d shots, %d hits, %.0f points" % [gun, fired, hits, down])
		var lying := body.motion.pose(Solid.clock) * ((body.a + body.b) / 2.0)
		check(lying.y < 45.0, "and falls over: its body is at %.0f m" % lying.y)
		wilds.reset(land)
		check(not body.dead(), "and it is back in the next run")


## A hit counts however far ahead of the ship the T. rex still is.
func _far_shot() -> void:
	var found := _find("rex")
	var land: Cretaceous = found[0]
	var o: Surface.Obstacle = found[1]
	Solid.clock = 100.0
	o.alarm.at = INF
	o.alarm.fell = INF
	land._near.clear() # of the land as it was before `_find` changed it
	for far: float in [300.0, 900.0, 1400.0, 2000.0]:
		var pilot := Fighter.new("kestrel", ["pulse"] as Array[String], 0, "A")
		pilot.reset(land.spawn)
		var middle := Vector3.ZERO
		for part in o.parts:
			if part.hard and part.motion:
				middle = o.at - land.shift() + (part.a + part.b) / 2.0
				break
		var way := (Vector3(0.6, 0, 0.8) + Vector3.DOWN * 0.1).normalized()
		pilot.flight.position = middle - way * far
		var shot := Duel.Shot.new()
		shot.owner = 0
		shot.gun = "pulse"
		shot.position = middle - way * 60.0
		shot.velocity = way * 1200.0
		shot.life = 60.0 / 1200.0
		var wilds := Wilds.new()
		var kinds := PackedStringArray()
		for t in 3:
			for e in wilds.step(pilot, land, LowRun.new(), DT, [shot] as Array[Duel.Shot], 0):
				kinds.append(e.type)
			shot.position += shot.velocity * DT
			shot.life -= DT
		check("felled" in kinds, "a hit from %.0f m away brings it down" % far)
		wilds.reset(land)


## Hitting something while the blast is behind the ship only lets the blast get there.
func _forgiven() -> void:
	var impact := Impact.new()
	impact.phase = Impact.Phase.COMING
	impact.time = Impact.SECONDS[Impact.Phase.COMING]
	var place := Vector3(0, 60, 0)
	var said := PackedStringArray()
	for t in 60 * 6:
		place.z -= 400.0 * DT
		if t == 60 * 4:
			check(impact.chasing() and impact.forgives(), "a crash in the chase is only a bump")
			impact.crashed(place)
		said.append_array(impact.step(place, Vector3(0, 0, -400), 300.0, true, DT))
	check(said == PackedStringArray(["strike", "caught"]), "and the blast catches up: %s" % ", ".join(said))
	impact = Impact.new()
	check(not impact.forgives(), "otherwise a crash is a crash")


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


## A pilot in the canyons: at cruise speed the blast gets there late in the chase. Boosting only when it
## comes near is enough to get away. Whoever hits something in the chase is caught, and flies on.
func _chase(ship: String) -> void:
	for boost: bool in [false, true]:
		var won := 0
		var tried := 0
		var bumped := 0
		for seed_value in 10:
			var set_up := _set_up(seed_value + 40, ship)
			var land: Cretaceous = set_up[0]
			var f: FlightModel = set_up[1].flight
			var impact := land.impact
			impact.phase = Impact.Phase.COMING
			impact.time = 21.0
			for t in 60 * 20:
				Solid.clock += DT
				f.step(CanyonPilot.think(land, f, boost and impact.phase == Impact.Phase.CHASE and impact.gap < 450.0), DT)
				if land.collide(f) > Surface.CRASH:
					if impact.phase != Impact.Phase.CHASE:
						break
					bumped += 1
					check(impact.forgives(), "%s: a crash in the chase is forgiven" % ship)
					break
				var said := impact.step(f.position + land.shift(), f.velocity, f.stats.cruise_speed, true, DT)
				if "outrun" in said or "caught" in said:
					tried += 1
					won += int("outrun" in said)
					break
				if f.position.length() > 4000.0:
					f.position -= land.recentre(f.position)
		print("      %s %s: %d away, %d caught, %d bumped" % [ship, "boosting" if boost else "cruising", won, tried - won, bumped])
		if boost:
			check(won >= 3 and won == tried, "a boosting %s outruns the blast: %d of %d" % [ship, won, tried])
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
		land.shape.gorge = {}
		land.shape.wood = {}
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
