extends SceneTree
## The battle station's turrets, beams and exhaust ports.
## godot --headless --path . -s tests/test_turrets.gd

const DT := 1.0 / 60.0
var failures := 0


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


func _initialize() -> void:
	_locks(); _three_hits(); _dodges(); _breaks(); _burns(); _moves()
	print("%d failed" % failures)
	quit(1 if failures else 0)


## A match over a station, and a zone of a turret whose view of its middle is free.
func _set_up(with := 0) -> Array:
	for seed_value in range(1, 40):
		var land := Station.new(seed_value, "station")
		var pilot := Fighter.new("kestrel", ["pulse", "pulse", "pulse"] as Array[String], 0, "A")
		pilot.retune(Surface.tuned("kestrel"))
		var duel := Duel.new(land, [pilot] as Array[Fighter], 1, true)
		for zone in land.zones_near(Vector3.ZERO):
			var middle := _middle(land, zone)
			var way := middle - zone.turret
			if zone.id.z == with and land.ray(zone.turret + way.normalized() * 25.0, way.normalized(), way.length()) > way.length() - 26.0:
				return [land, duel, zone, middle]
	return []


func _middle(land: Station, zone: Station.Zone) -> Vector3:
	var p := (zone.low + zone.high) * 0.5
	return Vector3(p.x + land.bend(p.z), maxf(p.y, 40.0), p.z)


func _kinds(events: Array[Dictionary]) -> Array:
	return events.map(func(e: Dictionary) -> String: return e.type)


func _locks() -> void:
	for with in 2:
		var set_up := _set_up(with)
		var land: Station = set_up[0]
		var duel: Duel = set_up[1]
		var guard := Turrets.new()
		var me := duel.fighters[0]
		me.flight.position = set_up[3]
		me.flight.velocity = Vector3.ZERO
		var locked_at := -1.0
		var hit_at := -1.0
		var dead_at := -1.0
		for t in 60 * 6:
			for e in guard.step(duel, 0, land, DT):
				if e.type == "locked" and locked_at < 0.0:
					locked_at = t * DT
				if e.type == "hit" and hit_at < 0.0:
					hit_at = t * DT
				if e.type == "destroyed":
					dead_at = t * DT
		check(absf(locked_at - 0.5) < 0.05, "zone %d: locked on after half a second: %.2f" % [with, locked_at])
		check(hit_at > locked_at and hit_at < locked_at + 0.6, "and hit soon after: %.2f" % hit_at)
		check(dead_at > hit_at + 0.5 and dead_at < hit_at + 0.8, "two bolts later it is over: %.2f" % dead_at)


## Three hits destroy any ship, from full shield and hull, and two do not.
func _three_hits() -> void:
	for ship in ShipStats.IDS:
		var set_up := _set_up()
		var land: Station = set_up[0]
		var pilot := Fighter.new(ship, ["pulse"] as Array[String], 0, "A")
		pilot.retune(Surface.tuned(ship))
		var duel := Duel.new(land, [pilot] as Array[Fighter], 1, true)
		var guard := Turrets.new()
		pilot.flight.position = set_up[3]
		pilot.flight.velocity = Vector3.ZERO
		var hits := 0
		for t in 60 * 6:
			if pilot.is_alive():
				hits += _kinds(guard.step(duel, 0, land, DT)).count("hit")
		check(hits == 3 and not pilot.is_alive(), "three hits destroy a %s: %d" % [ship, hits])


func _dodges() -> void:
	var set_up := _set_up()
	var land: Station = set_up[0]
	var duel: Duel = set_up[1]
	var guard := Turrets.new()
	var me := duel.fighters[0]
	me.flight.velocity = Vector3.ZERO
	var kinds := []
	for t in 200: # in and out again
		me.flight.position = set_up[3] + (Vector3(0, 0, 0) if t < 24 else Vector3(0, 900, 0))
		kinds.append_array(_kinds(guard.step(duel, 0, land, DT)))
	check("watched" in kinds and "locked" not in kinds and "hit" not in kinds, "leaving within half a second is free: %s" % [kinds])
	check(guard.lock == 0.0 and guard.zone == null, "and it forgets about the ship")


func _breaks() -> void:
	var set_up := _set_up()
	var land: Station = set_up[0]
	var duel: Duel = set_up[1]
	var zone: Station.Zone = set_up[2]
	var guard := Turrets.new()
	var me := duel.fighters[0]
	var way: Vector3 = ((set_up[3] as Vector3) - zone.turret).normalized()
	me.flight.position = zone.turret + way * 200.0
	var kinds := []
	for t in 60 * 3:
		if t % 12 == 0:
			duel.add_shots(0, 0, t, me.flight.position, -way, Vector3.ZERO)
		duel._step_shots(DT)
		kinds.append_array(_kinds(guard.step(duel, 0, land, DT)))
		me.shield = me.shield + 60.0
	check(kinds.count("broken") == 1 and land.broken.has(zone.id), "a turret can be shot: %d chips" % kinds.count("chipped"))
	check(guard.zone == null, "and its zone is safe then")
	var port: Station.Zone
	for n in 40:
		var all := land.ports_near(Vector3(0, 0, n * 5200))
		if all:
			port = all[0]
			break
	me.flight.position = port.turret + Vector3(0, 90, 60)
	kinds.clear()
	for t in 60:
		if t == 0:
			duel.add_shots(0, 0, 1, me.flight.position, Vector3(0, -88, -60).normalized(), Vector3.ZERO)
		duel._step_shots(DT)
		kinds.append_array(_kinds(guard.step(duel, 0, land, DT)))
	check("broken" in kinds, "one shot down the exhaust port is enough: %s" % [kinds])


func _burns() -> void:
	var land := Station.new(4, "station")
	land.shape = land.shape.duplicate(true)
	land.shape.canyon = {"lasers": 1.0}
	var pilot := Fighter.new("kestrel", ["pulse"] as Array[String], 0, "A")
	var duel := Duel.new(land, [pilot] as Array[Fighter], 1, true)
	land._near.clear() # made before the change
	var o: Surface.Obstacle
	for n in 20:
		var all := land.obstacles(Vector2i(0, n))
		if all and all[0].kind == "lasers":
			o = all[0]
			break
	var beam: Solid = o.parts.filter(func(p: Solid) -> bool: return p.burns)[0]
	var guard := Turrets.new()
	pilot.flight.position = o.at + beam.motion.pose(Solid.clock) * ((beam.a + beam.b) * 0.5)
	check("hit" in _kinds(guard.step(duel, 0, land, DT)), "a beam burns")
	check(land._collide_things(pilot.flight, pilot.flight.position) == 0.0, "but does not stop the ship")


## What moves is solid where it is drawn, and always inside its reach.
func _moves() -> void:
	var how := Solid.Motion.new()
	how.drift = Vector3(50, 0, 0)
	var box := Solid.block(Vector3.ZERO, Vector3.ONE * 5.0).moving(how)
	var least := INF
	var most := -INF
	for n in 100:
		Solid.clock = n * 0.1
		var middle := how.pose(Solid.clock).origin.x
		least = minf(least, middle)
		most = maxf(most, middle)
		if absf(box.gap(Vector3(middle + 9.0, 0, 0)).w - 4.0) > 0.01:
			check(false, "a sliding box is solid where it is")
	check(absf(least + 50.0) < 0.1 and absf(most - 50.0) < 0.1, "it slides all the way: %.0f to %.0f" % [least, most])
	how = Solid.Motion.new()
	how.hub = Vector3(0, 100, 0)
	how.axle = Vector3.BACK
	how.spin = 1.0
	var blade := Solid.block(Vector3(0, 150, 0), Vector3(5, 50, 5)).moving(how)
	Solid.clock = PI * 0.5
	var g := blade.gap(Vector3(-50, 108, 0))
	check(absf(g.w - 3.0) < 0.05 and g.y > 0.99, "a turning blade too: %s" % g)
