extends SceneTree
## The mined moon: the maw, the walls that are blown open, shafts and tunnels.
## godot --headless --path . -s tests/test_mine.gd
## Its canyons are flown in test_surface.gd -- jademoon.

const DT := 1.0 / 60.0
var failures := 0


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


func _initialize() -> void:
	_seized(); _dodged(); _shot(); _room_beside(); _breach(); _race(); _tunnels(); _starts(); _spread()
	print("%d failed" % failures)
	quit(1 if failures else 0)


func _find(kind: String, seed_value := 12) -> Array:
	var land := Surface.make(seed_value, "jademoon") as Mine
	land.shape = land.shape.duplicate(true)
	land.shape.busy = 1.0
	land.shape.canyon = {kind: 1.0}
	land.shape.gorge = {}
	land.shape.shaft = {}
	land.shape.open = {}
	var out := [land]
	for n in 900:
		for o in land.obstacles(Vector2i(n % 30 - 15, n / 30 - 15)):
			if o.kind == kind:
				out.append(o)
	return out


func _pilot(land: Surface) -> Fighter:
	var pilot := Fighter.new("kestrel", ["pulse"] as Array[String], 0, "A")
	pilot.retune(Surface.tuned("kestrel"))
	pilot.reset(land.spawn)
	return pilot


## Flies straight past or into something, at `off` from its middle. Returns what was said.
func _pass(land: Mine, o: Surface.Obstacle, off: Vector3, pilot: Fighter, run := LowRun.new(), seconds := 5.0) -> Array[Dictionary]:
	land.shape.busy = 0.0 # with nothing else about
	land.shape.spires = 0.0
	land.shape.bridges = 0.0
	land._near.clear()
	land._near[Vector2i(floori(o.at.x / 480.0), floori(o.at.z / 480.0))] = [o] as Array[Surface.Obstacle]
	var perils := Perils.new()
	perils.reset(land)
	o.alarm.at = INF
	var way := land.canyon_ahead(o.at - land.shift(), Vector3.FORWARD, 60.0) - (o.at - land.shift())
	way = Vector3(way.x, 0, way.z).normalized()
	var middle := o.at + o.alarm.middle - land.shift() + way.cross(Vector3.UP) * off.x + Vector3(0, off.y, 0)
	pilot.flight.position = middle - way * 900.0
	pilot.flight.velocity = way * 380.0
	pilot.flight.rotation = Basis.looking_at(way).get_rotation_quaternion()
	var said: Array[Dictionary] = []
	for t in int(seconds / DT):
		Solid.clock += DT
		if not perils.gripped:
			pilot.flight.position += pilot.flight.velocity * DT
		for e in perils.step(pilot, land, run, DT):
			e.after = t * DT
			said.append(e)
	return said


func _said(list: Array[Dictionary], type: String) -> Array[Dictionary]:
	return list.filter(func(e: Dictionary) -> bool: return e.type == type)


func _seized() -> void:
	var found := _find("maw")
	var land: Mine = found[0]
	var pilot := _pilot(land)
	var said := _pass(land, found[1], Vector3(20, 45, 0), pilot)
	var seized := _said(said, "seized")
	var eaten := _said(said, "destroyed")
	check(_said(said, "stirred").size() == 1 and seized.size() == 1 and _said(said, "stirred")[0].after < seized[0].after - 1.5, "the maw stirs well before a ship is there, and seizes it")
	check(eaten.size() == 1 and eaten[0].eaten and not pilot.is_alive() and absf(eaten[0].after - seized[0].after - Perils.SECONDS) < 0.1, "%.1f s later it is eaten" % Perils.SECONDS)
	var mouth: Vector3 = found[1].at + found[1].alarm.middle - land.shift()
	check(pilot.flight.position.distance_to(mouth) < 8.0, "down in its mouth: %.0f m off" % pilot.flight.position.distance_to(mouth))
	check(not land.held, "and nothing is held any more")
	pilot.reset(land.spawn)
	check(pilot.is_alive() and _said(_pass(land, found[1], Vector3(20, 45, 0), pilot), "destroyed").size() == 1, "the next run it is as hungry")


func _dodged() -> void:
	var found := _find("maw")
	var land: Mine = found[0]
	for off: Vector3 in [Vector3(95, 40, 0), Vector3(-100, 90, 0)]:
		var pilot := _pilot(land)
		var said := _pass(land, found[1], off, pilot)
		check(pilot.is_alive() and _said(said, "trick").size() == 1 and said[-1].kind == "maw", "close by, beside it, pays")
	for high: float in [125.0, 290.0, 900.0]:
		check(_said(_pass(land, found[1], Vector3(30, high, 0), _pilot(land)), "seized").size() == 1, "%.0f m above it is no safer" % high)


## How long each gun has to be on it, whatever the ship has of them, and that it is harmless then.
func _shot() -> void:
	for gun: String in Blaster.IDS:
		for barrels: int in [1, 4]:
			var found := _find("maw")
			var land: Mine = found[0]
			var o: Surface.Obstacle = found[1]
			var pilot := _pilot(land)
			var run := LowRun.new()
			_pass(land, o, Vector3(400, 45, 0), pilot, run, 0.1)
			var perils := Perils.new()
			perils.reset(land)
			var mouth := o.at + o.alarm.middle - land.shift()
			pilot.flight.position = mouth + Vector3(250, 45, 0)
			pilot.flight.velocity = Vector3.ZERO
			var bursts := 0
			var took := -1.0
			var wait := 0.0
			for t in 240:
				Solid.clock += DT
				wait -= DT
				var shots: Array[Duel.Shot] = []
				if wait <= 0.0:
					wait += 1.0 / Blaster.ALL[gun].rate
					bursts += 1
					for n in barrels:
						var shot := Duel.Shot.new()
						shot.owner = 0
						shot.gun = gun
						shot.position = mouth + Vector3(n * 4.0, 60, 0)
						shot.life = 1.0
						shots.append(shot)
				if not _said(perils.step(pilot, land, run, DT, shots, 0), "felled").is_empty():
					took = t * DT
					break
			check(took > 0.5 and took < 1.1 and (gun != "cannon" or bursts == 2), "%s x%d kills it in %d bursts, %.1f s" % [gun, barrels, bursts, took])
			var arm: Solid = o.parts.filter(func(p: Solid) -> bool: return p.hard and p.motion != null and p.motion.dies != null)[3]
			var blow := [0.0, 0.0]
			for alive: int in 2: # flown into one of its arms
				var fell := o.alarm.fell
				o.alarm.fell = INF if alive else fell
				pilot.flight.position = o.at - land.shift() + arm.motion.pose(Solid.clock) * ((arm.a + arm.b) * 0.5)
				pilot.flight.velocity = Vector3(0, 0, 200)
				blow[alive] = land._collide_things(pilot.flight, pilot.flight.position - Vector3(0, 0, 3))
				o.alarm.fell = fell
			check(blow[0] == 0.0 and blow[1] > 0.0, "and its arms are nothing to run into any more: %s" % [blow])
			pilot.flight.position = mouth + Vector3(10, 50, 0)
			check(_said(perils.step(pilot, land, run, DT), "seized").is_empty() and pilot.is_alive(), "nor does it seize anyone")
			perils.reset(land)
			check(o.alarm.fell == INF, "for the next run it is alive again")


## What can be seen of its arms is what is dangerous, and there is always a way past.
func _room_beside() -> void:
	var found := _find("maw")
	var land: Mine = found[0]
	var sides := PackedFloat32Array()
	var out_of_reach := 0.0
	for o: Surface.Obstacle in found.slice(1):
		var across := land._slope(Vector2(o.at.x, o.at.z)).normalized()
		sides.append(o.alarm.middle.dot(Vector3(across.x, 0, across.y)) / land.floor_at(o.at.x, o.at.z))
		for part in o.parts:
			if part.hard and part.motion:
				for t in 12:
					out_of_reach = maxf(out_of_reach, Perils.beyond(part.motion.pose(t * 0.7) * part.b - o.alarm.middle))
	print("      %d maws, from %.2f to %.2f of the way to the walls" % [sides.size(), Array(sides).min(), Array(sides).max()])
	check(sides.size() > 20 and Array(sides).min() < -0.5 and Array(sides).max() > 0.5, "a maw may lie anywhere from left to right")
	var free: Array[int] = []
	for o: Surface.Obstacle in found.slice(1): # how wide the free side is where one flies
		var across := land._slope(Vector2(o.at.x, o.at.z)).normalized()
		var flat := Vector3(across.x, 0, across.y)
		var off := o.alarm.middle.dot(flat)
		var x := 0.0
		while land.height(o.at.x - flat.x * signf(off) * x, o.at.z - flat.z * signf(off) * x) < o.at.y + 60.0 and x < 400.0:
			x += 4.0
		free.append(int(x + absf(off) - Perils.REACH))
	free.sort()
	check(free[0] >= 65 and free[free.size() / 4] >= 95, "the other side is free: %d m at least, mostly %d" % [free[0], free[free.size() / 2]])

	check(out_of_reach < 14.0, "its arms show how far it reaches: %.0f m beyond" % out_of_reach)


func _breach() -> void:
	var found := _find("blast")
	var land: Mine = found[0]
	var pilot := _pilot(land)
	var o: Surface.Obstacle = found[1]
	var blocked := func() -> bool:
		return o.parts.any(func(p: Solid) -> bool: return p.hard and p.gap(o.alarm.middle).w < 12.0)
	o.alarm.at = INF
	check(blocked.call(), "a wall stands across part of the way")
	var said := _pass(land, o, Vector3.ZERO, pilot, LowRun.new(), 2.9)
	var siren := _said(said, "siren")
	var blown := _said(said, "blown")
	check(siren.size() == 1 and blown.size() == 1 and blown[0].after < 900.0 / 380.0 - 0.6, "a siren, then the blast, %.1f s before the ship is there" % (900.0 / 380.0 - blown[0].after))
	check(not blocked.call(), "and the wall is open")
	check(_said(said, "trick").size() == 1 and said[-1].kind == "breach", "flying through pays")


func _race() -> void:
	var found := _find("maw")
	var land: Mine = found[0]
	var o: Surface.Obstacle = found[1]
	o.alarm.at = INF
	var pilots: Array[Fighter] = [_pilot(land), _pilot(land)]
	pilots[1].team = 1
	var race := Race.new(land, pilots, 0, [0, 1] as Array[int])
	for t in 60 * 6:
		race.step(DT)
		if race.phase == Duel.Phase.FIGHT:
			break
	for f in race.fighters:
		f.flight.velocity = Vector3.ZERO
	race.fighters[0].flight.position = o.at + o.alarm.middle - land.shift() + Vector3(10, 60, 0)
	var why := ""
	for t in 60 * 3:
		Solid.clock += DT
		race.step(DT)
		for e in race.events:
			if e.type == "destroyed" and e.who == 0:
				why = e.why
	check(why == "eaten" and race.fate[0] == "eaten", "in a race the maw puts its catch out: %s" % why)
	# A guest's own copy decides that it was eaten; the host must believe it, as with a crash
	for end: String in Race.OWN_ENDS:
		for chasing: bool in [false, true]:
			var ground := Surface.make(12, "jademoon")
			var three: Array[Fighter] = [_pilot(ground), _pilot(ground), _pilot(ground)]
			for i in 3:
				three[i].team = i if chasing else i % 2
			var host: Race = Chase.new(ground, three, 0, [0] as Array[int], true, 2, 1) if chasing else Race.new(ground, three, 0, [0] as Array[int])
			for t in 60 * 6:
				host.step(DT)
				if host.phase == Duel.Phase.FIGHT:
					break
			host.report(1, host.round_index, end, 10.0)
			host.step(DT)
			check(host.fate[1] == end and not host.fighters[1].is_alive(), "the host hears of a guest's end: %s in a %s" % [end, "chase" if chasing else "race"])
			if chasing:
				check((host as Chase).runner != 1, "and someone else is on the run")
				var back := false
				for t in 60 * 5:
					host.step(DT)
					back = back or host.events.any(func(e: Dictionary) -> bool: return e.type == "respawn" and e.who == 1)
				check(back, "and the guest comes back")


func _tunnels() -> void:
	var roofed := 0
	var closed := 0
	var total := 0
	var deepest := 0.0
	var gaps := 0
	for seed_value in 3:
		var land := Surface.make(seed_value + 1, "jademoon") as Mine
		var p := Vector3.ZERO
		var way := Vector3.FORWARD
		for n in 1500:
			var q := land.canyon_ahead(p, way, 30.0)
			way = q - p
			p = q
			total += 1
			if land.roofed(p.x + land.shift().x, p.z + land.shift().z) < 0.99:
				continue
			roofed += 1
			deepest = minf(deepest, p.y)
			var here := p + Vector3(0, 60, 0)
			gaps += int(land.ray(here, Vector3.UP, 400.0) > 390.0)
			closed += int(land.room_around(p + Vector3(0, 65, 0), 60.0) < 28.0)
	check(roofed > total / 33 and roofed < total / 5, "%d%% of the way is tunnel" % (100 * roofed / total))
	check(deepest < -110.0, "as deep as %.0f m" % deepest)
	check(gaps <= roofed / 100, "with rock overhead all along: %d gaps" % gaps)
	check(closed <= roofed / 50, "and room to fly: too narrow in %d of %d places" % [closed, roofed])


func _starts() -> void:
	var bad := 0
	for seed_value in 20:
		var land := Surface.make(seed_value, "jademoon") as Mine
		for o in land.near(land.spawn.origin):
			bad += int(o.kind == "maw" and Perils.beyond(land.spawn.origin + land.shift() - o.at - o.alarm.middle) < 60.0)
		bad += int(land.in_tunnel(land.spawn.origin))
	check(bad == 0, "flights begin in the open and away from the maw: %d of 20 do not" % bad)


## Between drills and rams and the next machine there is time to swerve, at full boost too.
func _spread() -> void:
	var land := Surface.make(12, "jademoon")
	var all: Array[Surface.Obstacle] = []
	for n in 2500:
		for o in land.obstacles(Vector2i(n % 50 - 25, n / 50 - 25)):
			if o.kind in MineWorks.KINDS and land.in_canyon(o.at - land.shift() + Vector3(0, 40, 0)):
				all.append(o)
	var count := 0
	var tight := 0
	for a in all:
		if a.kind in ["drill", "rams"]:
			count += 1
			tight += int(all.any(func(b: Surface.Obstacle) -> bool: return b != a and a.at.distance_to(b.at) < 390.0))
	check(count > 40 and tight <= count / 20, "drills and rams stand well apart: %d of %d do not" % [tight, count])
