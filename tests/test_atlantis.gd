extends SceneTree
## Atlantis: the way under the sea, what stands in it, and the beams that flash.
## godot --headless --path . -s tests/test_atlantis.gd

const DT := 1.0 / 60.0


## With nothing in the canals: test_surface.gd is for those.
class Quiet:
	extends Atlantis

	func obstacles(chunk: Vector2i) -> Array[Obstacle]:
		if passage_part(chunk) >= 0:
			return super(chunk)
		return []


var failures := 0


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	failures += 0 if ok else 1


func _initialize() -> void:
	_passages(); _held(); _through(); _ways(); _beams(); _pays(); _again()
	print("%d failed" % failures)
	quit(1 if failures else 0)


## Where a passage begins, in whole-world metres.
func _start(land: Atlantis, trench := 0, from := 0) -> float:
	var row := from
	while land.passage_part(Vector2i(trench, row)) != 0:
		row += 1
	return row * Station.SIDE


func _at(land: Atlantis, z: float, aside: float, y: float) -> Vector3:
	return Vector3((0.5 * Station.SIDE) + land.bend(z) + aside, y, z) - land.shift()


func _passages() -> void:
	var longest := 0
	var under := 0
	var dry_starts := true
	for seed_value in 12:
		var land := Atlantis.new(seed_value)
		var gap := 0
		for row in 400:
			if land.passage_part(Vector2i(0, row)) >= 0:
				under += 1
				gap = 0
			else:
				gap += 1
				longest = maxi(longest, gap)
		dry_starts = dry_starts and not land.in_tunnel(land.spawn.origin) and land.passage_at(land._trench_at(land.spawn.origin + land.shift()), land.spawn.origin.z + land.shift().z) < 0.0
	check(under > 0 and longest * Station.SIDE < 13000.0, "the way dives every now and then: %d%% of it, at most %.1f km between" % [under / 48, longest * Station.SIDE / 1000.0])
	check(dry_starts, "nobody starts in a passage")


## The glass holds, from both sides, and the water above is solid.
func _held() -> void:
	var land := Atlantis.new(3)
	var z0 := _start(land)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var out := 0
	var most := 0.0
	for n in 120:
		var f := FlightModel.new(Surface.tuned("kestrel"))
		var z := z0 + rng.randf_range(700, 2100)
		f.position = _at(land, z, rng.randf_range(-40, 40), Atlantis.deep(z - z0) + rng.randf_range(-40, 40))
		f.velocity = Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized() * 600.0
		var idle := ShipInput.new()
		idle.coupled = false
		for t in 60:
			f.step(idle, DT)
			land._collide_ground(f)
			var whole := f.position + land.shift()
			var into := whole.z - z0
			if Atlantis.in_tube(into):
				var far := Vector2(land._aside(whole), whole.y - Atlantis.deep(into)).length()
				most = maxf(most, far)
				out += int(far > Atlantis.TUBE)
	check(out == 0, "the glass holds: at most %.1f m from the middle" % most)
	var above := FlightModel.new(Surface.tuned("kestrel"))
	above.position = _at(land, z0 + 1400.0, 0, 40)
	above.velocity = Vector3(0, -300, 50)
	var hit := 0.0
	for t in 60:
		above.step(ShipInput.new(), DT)
		hit = maxf(hit, land._collide_ground(above))
	check(above.position.y > 0.0 and hit > Surface.CRASH, "nobody falls through the water into the tunnel: %.0f m up, hit at %.0f" % [above.position.y, hit])
	var down := _at(land, z0 + 1400.0, 0, Atlantis.deep(1400.0))
	check(absf(land.ray(down, Vector3.RIGHT, 500.0) - Atlantis.TUBE) < 16.0, "a ray ends at the glass: %.0f m" % land.ray(down, Vector3.RIGHT, 500.0))
	check(absf(land.above_ground(down) - Atlantis.TUBE) < 1.0, "height is counted from the glass")


## A pilot flies down, through and up again, both ways.
func _through() -> void:
	for ship in ShipStats.IDS:
		var done := 0
		var hits := {}
		for n in 8:
			var land := Quiet.new(20 + n)
			var z0 := _start(land)
			var back := n % 2 == 1
			var z := z0 + (Atlantis.LONG + 250.0 if back else -250.0)
			var f := FlightModel.new(Surface.tuned(ship))
			f.position = _at(land, z, 0, 90)
			f.rotation = Basis.looking_at(land.trench_way(z) * (-1.0 if back else 1.0)).get_rotation_quaternion()
			f.velocity = f.forward() * 250.0
			var deepest := 0.0
			for t in 60 * 16:
				Solid.clock += DT
				f.step(CanyonPilot.think(land, f, false), DT)
				deepest = minf(deepest, f.position.y)
				if land.collide(f) > Surface.CRASH:
					hits[roundi((f.position.z + land.shift().z - z0) / 100.0) * 100] = true
					break
				if (f.position.z + land.shift().z - z0) * (-1.0 if back else 1.0) > (-40.0 if back else Atlantis.LONG - 40.0):
					done += int(deepest < -90.0)
					break
		check(done >= 7, "%s flies through the tunnel: %d of 8, hits at %s" % [ship, done, hits.keys()])


## Is there always room for a ship to get past what stands in the tunnel?
func _ways() -> void:
	for kind: String in Planets.ALL.atlantis.deep:
		var tried := 0
		var closed := 0
		for n in 10:
			var land := Atlantis.new(40 + n)
			land.shape = land.shape.duplicate(true)
			land.shape.busy = 1.0
			land.shape.deep = {kind: 1.0}
			var chunk := Vector2i(0, roundi(_start(land) / Station.SIDE) + 2)
			for o in land.obstacles(chunk):
				tried += 1
				for time in 4:
					Solid.clock = time * 1.7
					closed += int(not _open(land, o))
		check(tried > 8 and closed == 0, "%s leaves a way: %d tried, %d closed" % [kind, tried, closed])


func _open(land: Atlantis, o: Surface.Obstacle) -> bool:
	const STEP := 8.0
	var could := {}
	for slice in 45:
		var forward := (slice - 22) * 10.0
		var z := o.at.z + forward
		var foot := Vector3(0.5 * Station.SIDE + land.bend(z), Atlantis.deep(land.passage_at(0, z)), z) - o.at
		var can := {}
		for x in range(-9, 10):
			for y in range(-9, 10):
				var p := foot + Vector3(x, y, 0) * STEP
				var near := could.is_empty() and slice == 0
				for ox in range(-1, 2):
					for oy in range(-1, 2):
						near = near or could.has(Vector2i(x + ox, y + oy))
				if not near or Vector2(x, y).length() * STEP > Atlantis.TUBE - 14.0:
					continue
				var free := true
				for part in o.parts:
					free = free and (not part.hard or part.gap(p).w > 14.0)
				if free:
					can[Vector2i(x, y)] = true
		could = can
		if could.is_empty():
			return false
	return true


func _beams() -> void:
	var land := Atlantis.new(12)
	land.shape = land.shape.duplicate(true)
	land.shape.busy = 1.0
	land.shape.canyon = {"oracles": 1.0}
	var found: Surface.Obstacle
	for row in 60:
		for o in land.obstacles(Vector2i(0, row)):
			if o.kind == "oracles" and found == null:
				found = o
	var beam: Solid
	for part in found.parts:
		if part.burns:
			beam = part
	land.recentre(found.at)
	land._near.clear() # from before the dice were loaded
	var f := FlightModel.new(Surface.tuned("kestrel"))
	f.position = found.at + (beam.a + beam.b) * 0.5 - land.shift()
	var on := 0
	for n in 100:
		Solid.clock = n * beam.motion.beat / 100.0
		on += int(Turrets._touches_beam(f, land))
	check(on > 20 and on < 40, "a beam burns only while it flashes: %d%% of the time" % on)


func _pays() -> void:
	var land := Atlantis.new(3)
	var z0 := _start(land)
	var run := LowRun.new()
	var kinds := {}
	var last := Vector3.INF
	var z := z0 + 300.0
	while z < z0 + Atlantis.LONG - 300.0:
		var p := _at(land, z, 0, Atlantis.floor_of(z - z0) + 80.0)
		if last != Vector3.INF:
			for trick in run.step(last, p, land, ShipShape.ball(7.0), DT, 315.0, 630.0):
				kinds[trick.kind] = kinds.get(trick.kind, 0) + 1
		last = p
		z += 5.0
	check(kinds.get("dive", 0) == 1, "coming up again pays once: %s" % kinds)
	check(not run.skimming, "and the middle of the tunnel is not close to the ground")


## A crash anywhere in a passage: the next start is in the open, not far away, and looks along the way.
func _again() -> void:
	var good := 0
	var farthest := 0.0
	for n in 60:
		var land := Atlantis.new(60 + n)
		var z0 := _start(land)
		var into := (n + 0.5) / 60.0 * Atlantis.LONG
		var at := _at(land, z0 + into, 20, Atlantis.floor_of(into) + 60.0)
		var place := land.start_near(at)
		var there := place.origin + land.shift()
		var open := land.ray(place.origin, -place.basis.z, 300.0) >= 299.0
		var away := place.origin.distance_to(at)
		farthest = maxf(farthest, away)
		good += int(open and there.y > 60.0 and land.passage_at(land._trench_at(there), there.z) < 0.0 and land.room_around(place.origin, 60.0) > 20.0 and away < 3400.0)
	check(good == 60, "after a crash in a passage one starts again in the open: %d of 60, at most %.0f m away" % [good, farthest])
