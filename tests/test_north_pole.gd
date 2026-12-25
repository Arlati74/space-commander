extends SceneTree
## The North Pole: the workshop, animals that wake, and Santa with his presents.
## godot --headless --path . -s tests/test_north_pole.gd
## Its canyons are flown in test_surface.gd -- northpole.

const DT := 1.0 / 60.0
var failures := 0


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


func _initialize() -> void:
	_workshop(); _starts(); _spread(); _wakes("bear"); _wakes("walrus"); _santa(330.0); _santa(700.0); _gifts(); _race()
	print("%d failed" % failures)
	quit(1 if failures else 0)


func _pilot(land: Surface) -> Fighter:
	var pilot := Fighter.new("kestrel", ["pulse"] as Array[String], 0, "A")
	pilot.retune(Surface.tuned("kestrel"))
	pilot.reset(land.spawn)
	return pilot


func _workshop() -> void:
	var inside := 0
	var total := 0
	var gaps := 0
	var closed := 0
	for seed_value in 3:
		var land := Surface.make(seed_value + 1, "northpole") as NorthPole
		var p := Vector3.ZERO
		var way := Vector3.FORWARD
		for n in 1500:
			var q := land.canyon_ahead(p, way, 30.0)
			way = q - p
			p = q
			total += 1
			var around := land._indoors_around(Vector2(p.x, p.z) + Vector2(land.shift().x, land.shift().z), 60.0)
			if around < 5:
				continue
			inside += 1
			gaps += int(land.ray(p + Vector3(0, 60, 0), Vector3.UP, 300.0) > 290.0)
			closed += int(land.room_around(p + Vector3(0, 62, 0), 60.0) < 20.0)
	check(inside > total / 20 and inside < total / 4, "%d%% of the way goes through the workshop" % (100 * inside / total))
	check(gaps <= inside / 50, "with a roof all along: %d gaps in %d" % [gaps, inside])
	check(closed <= inside / 12, "and room to fly: something in the middle in %d of %d places" % [closed, inside])


func _starts() -> void:
	var bad := 0
	for seed_value in 20:
		var land := Surface.make(seed_value, "northpole") as NorthPole
		bad += int(land.in_tunnel(land.spawn.origin))
	check(bad == 0, "flights begin outside: %d of 20 do not" % bad)


## At full boost too there must be time to swerve from one moving thing to the next.
func _spread() -> void:
	var land := Surface.make(12, "northpole")
	var all: Array[Surface.Obstacle] = []
	for n in 1600:
		for o in land.obstacles(Vector2i(n % 40 - 20, n / 40 - 20)):
			if o.kind in NorthPoleWorks.KINDS and land.in_canyon(o.at - land.shift() + Vector3(0, 40, 0)) and o.kind not in ["great_tree", "gingerbread", "snowmen"]:
				all.append(o)
	var tight := 0
	for a in all:
		tight += int(all.any(func(b: Surface.Obstacle) -> bool: return b != a and a.at.distance_to(b.at) < 370.0))
	check(all.size() > 60 and tight <= all.size() / 20, "things to dodge stand well apart: %d of %d do not" % [tight, all.size()])


func _wakes(kind: String) -> void:
	var land := Surface.make(12, "northpole") as NorthPole
	var found: Surface.Obstacle
	for n in 2500:
		for o in land.obstacles(Vector2i(n % 50 - 25, n / 50 - 25)):
			if o.alarm and o.alarm.kind == kind and not found:
				found = o
	check(found != null, "there is a %s" % kind)
	var yule := Yule.new()
	var run := LowRun.new()
	var pilot := _pilot(land)
	land.recentre(found.at - land.shift())
	var middle := found.at + found.alarm.middle - land.shift()
	var way := land.canyon_ahead(found.at - land.shift(), Vector3.FORWARD, 60.0) - (found.at - land.shift())
	way = Vector3(way.x, 0, way.z).normalized()
	pilot.flight.position = middle - way * 1000.0
	pilot.flight.velocity = way * 330.0
	var woke := -1.0
	var paid := 0
	for t in 60 * 5:
		Solid.clock += DT
		pilot.flight.position += pilot.flight.velocity * DT
		for e in yule.step(pilot, land, run, DT):
			if e.type == "woken" and e.kind == kind and woke < 0.0:
				woke = middle.distance_to(pilot.flight.position) / 330.0
			paid += int(e.type == "trick" and e.kind == kind)
	check(woke > 1.2, "a %s warns %.1f s before one is there" % [kind, woke])
	check(paid == 1, "passing it close pays once: %d" % paid)


func _fly(land: NorthPole, pilot: Fighter, yule: Yule, run: LowRun, speed: float, seconds: float, each: Callable) -> void:
	var way := land.spawn.basis * Vector3.FORWARD
	for t in int(seconds / DT):
		Solid.clock += DT
		var from := pilot.flight.position
		var to := land.canyon_ahead(from, way, speed * DT)
		var flat := Vector3(to.x - from.x, 0, to.z - from.z)
		way = flat.normalized() if flat.length() > 0.1 else way
		pilot.flight.position = Vector3(to.x, to.y + 75.0, to.z)
		pilot.flight.velocity = way * speed
		if pilot.flight.position.length() > 4000.0:
			pilot.flight.position -= land.recentre(pilot.flight.position)
		each.call(yule.step(pilot, land, run, DT))
		pilot.hull = pilot.stats.hull


## He comes, stays ahead, and what he drops gives time to swerve.
func _santa(speed: float) -> void:
	var visits := [0]
	var drops: Array[float] = []
	var least := [INF]
	var low := [INF]
	for seed_value in 3:
		var land := Surface.make(seed_value + 30, "northpole") as NorthPole
		var pilot := _pilot(land)
		var yule := Yule.new()
		var last := [-INF]
		_fly(land, pilot, yule, LowRun.new(), speed, 110.0, func(said: Array[Dictionary]) -> void:
			if yule.visiting:
				low[0] = minf(low[0], yule.sleigh.origin.y - land.height(yule.sleigh.origin.x, yule.sleigh.origin.z))
			for e in said:
				if e.type == "santa":
					visits[0] += 1
				elif e.type == "dropped":
					drops.append(e.at.distance_to(pilot.flight.position) / speed)
					least[0] = minf(least[0], Solid.clock - last[0])
					last[0] = Solid.clock)
	drops.sort()
	check(visits[0] >= 5, "at %.0f m/s Santa comes %d times in 3 flights" % [speed, visits[0]])
	check(drops.size() >= visits[0] * 2, "and loses %d presents" % drops.size())
	check(drops and drops[0] > 1.9, "at least %.1f s of flight away" % drops[0])
	check(least[0] > 1.0, "one after the other: %.2f s between them" % least[0])
	check(low[0] > 60.0, "he keeps clear of the ground: %.0f m" % low[0])


func _gifts() -> void:
	var land := Surface.make(12, "northpole") as NorthPole
	var pilot := _pilot(land)
	var run := LowRun.new()
	var ahead := pilot.flight.position + land.shift() + pilot.flight.forward() * 500.0
	var give := func(yule: Yule, aside: float) -> void:
		var gift := Yule.Gift.new()
		gift.at = ahead + pilot.flight.forward().cross(Vector3.UP) * aside
		gift.at.y = land.height(gift.at.x, gift.at.z) + gift.half + 40.0
		gift.opens_at = INF
		gift.chute = 1.0
		yule.gifts.assign([gift])
	var pass_by := func(yule: Yule) -> Array:
		var said := []
		pilot.reset(land.spawn)
		pilot.flight.velocity = pilot.flight.forward() * 300.0
		for t in 200:
			Solid.clock += DT
			pilot.flight.position += pilot.flight.velocity * DT
			if yule.gifts and t < 95:
				pilot.flight.position.y = yule.gifts[0].at.y
			said.append_array(yule.step(pilot, land, run, DT).filter(func(e: Dictionary) -> bool: return e.type in ["trick", "destroyed"] and e.get("kind", "gift_by") == "gift_by"))
		return said
	var yule := Yule.new()
	give.call(yule, 0.0)
	var said: Array = pass_by.call(yule)
	check(said.size() == 1 and said[0].type == "destroyed" and pilot.hull <= 0.0, "a present is hard: %s" % [said])
	give.call(yule, 45.0)
	said = pass_by.call(yule)
	check(said.size() == 1 and said[0].get("kind") == "gift_by", "passing close pays once: %s" % [said])
	give.call(yule, 110.0)
	said = pass_by.call(yule)
	check(said.is_empty(), "passing wide pays nothing: %s" % [said])
	# Shot open
	give.call(yule, 0.0)
	pilot.reset(land.spawn)
	var shots: Array[Duel.Shot] = []
	for owner in [1, 0]:
		var shot := Duel.Shot.new()
		shot.owner = owner
		shot.life = 1.0
		shot.position = yule.gifts[0].at - land.shift()
		shots.append(shot)
		var before := run.score
		var out := yule.step(pilot, land, run, DT, shots, 0)
		if owner == 1:
			check(yule.gifts.size() == 1, "somebody else's shot leaves it")
		else:
			check(yule.gifts.is_empty() and run.score > before and out.any(func(e: Dictionary) -> bool: return e.type == "unwrapped"), "one's own opens it for %d points" % (run.score - before))


func _race() -> void:
	var land := Surface.make(12, "northpole")
	var pilots: Array[Fighter] = [_pilot(land), _pilot(land)]
	pilots[1].team = 1
	var race := Race.new(land, pilots, 0, [0, 1] as Array[int])
	for t in 60 * 8:
		race.step(DT)
		if race.phase == Duel.Phase.FIGHT:
			break
	var gift := Yule.Gift.new()
	gift.at = race.fighters[0].flight.position + land.shift()
	race.yule.gifts.append(gift)
	race.step(DT)
	check(race.events.any(func(e: Dictionary) -> bool: return e.type == "destroyed" and e.who == 0), "in a race a present stops the one who meets it: %s" % race.fate[0])
