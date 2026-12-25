extends SceneTree
## Is the endless canyon fun to fly? A simple pilot follows it at full speed.
## godot --headless --path . -s tests/test_surface.gd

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
			_ways_through(planet)
			for ship in ShipStats.IDS:
				_follow(planet, ship, false)
			_follow(planet, "skua", true)
	print("%d failed" % failures)
	quit(1 if failures else 0)


func _same_everywhere() -> void:
	var a := Surface.make(5)
	var b := Surface.make(5)
	var at := Vector3(7300, 0, -4100)
	var before := a.ground(at.x, at.z)
	var moved := a.recentre(at)
	check(before.is_equal_approx(a.ground(at.x - moved.x, at.z - moved.z)), "the land stays put when the world is moved")
	check(b.height(at.x, at.z) == a.height(at.x, at.z), "a seed always gives the same land")
	check(Surface.make(6).height(at.x, at.z) != a.height(at.x, at.z), "another seed gives another")
	var floors := 0
	for n in 4000:
		floors += int(a.height(n * 173.0, n * 311.0) < 90.0)
	print("      canyon floor covers %d%% of the land" % (floors / 40))


func _solid() -> void:
	for planet in Planets.IDS:
		_solid_on(planet)


func _solid_on(planet: String) -> void:
	var land := Surface.make(3, planet)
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
	var land := Surface.make(1)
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
		var land := Surface.make(seed_value + 10, planet)
		land.set_detailed(detailed)
		var f := FlightModel.new(Surface.tuned(ship))
		f.position = land.spawn.origin
		f.rotation = land.spawn.basis.get_rotation_quaternion()
		f.velocity = f.forward() * 200.0
		for t in 60 * 40:
			Solid.clock += DT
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


## Every kind of obstacle, many times over: is there a way through that is 90 m wide
## or high (and 40 m the other way), without sharp turns, and does it keep to its place?
## Where a land has several kinds of canyon, each with things of its own, those are looked at one by one.
func _ways_through(planet: String) -> void:
	for zone: String in ["canyon", "gorge", "wood", "hall"]:
		if Planets.ALL[planet].has(zone):
			_ways_through_a(planet, zone)


func _ways_through_a(planet: String, zone: String) -> void:
	var land := Surface.make(12, planet)
	land.set_detailed(detailed)
	land.shape = land.shape.duplicate(true)
	land.shape.busy = 1.0
	var kinds: Dictionary = land.shape[zone].duplicate()
	for all: Dictionary in Planets.ALL.values():
		for kind: String in all.canyon if not land is Station and not land is Cretaceous and not land is Mine and not land is NorthPole else {}:
			if kind in RockFeatures.KINDS:
				kinds[kind] = 1.0
	var plain: Dictionary = land.shape.open
	land.shape.shaft = {}
	var chunks: Array[Vector2i] = []
	land.shape.open = {}
	for other: String in ["canyon", "gorge", "wood", "hall"]:
		if land.shape.has(other):
			land.shape[other] = {}
	land.shape[zone] = {kinds.keys()[0]: 1.0}
	for n in 900:
		var chunk := Vector2i(n % 30 - 15, n / 30 - 15)
		if land.obstacles(chunk).any(func(o: Surface.Obstacle) -> bool: return o.kind == kinds.keys()[0]):
			chunks.append(chunk)
	var widest := 0.0
	var most := 0
	var slowest := 0.0
	for kind: String in kinds:
		land.shape[zone] = {kind: 1.0}
		var closed := PackedInt32Array()
		var tried := 0
		var spent := 0
		for n in 14:
			land.dice = 100 + n
			var chunk := chunks[n * 7 % chunks.size()]
			var from := Time.get_ticks_usec()
			var made := land._feature(chunk)
			spent += Time.get_ticks_usec() - from
			if not made: # its neighbour goes first
				continue
			tried += 1
			widest = maxf(widest, made.reach)
			most = maxi(most, made.parts.size())
			for n_time in 3: # whatever the moving parts are doing
				Solid.clock += 1.7
				if not _open_way(land, made):
					closed.append(land.dice)
		slowest = maxf(slowest, spent / 14000.0)
		check(tried > 3 and closed.is_empty(), "%s: a clear way through every %s, %d tried, closed: %s" % [planet if zone == "canyon" else zone, kind, tried, closed])
	for kind: String in plain:
		land.shape[zone] = {}
		land.shape.open = {kind: 1.0}
		for n in 250:
			for o in land.obstacles(Vector2i(n % 25 - 12, n / 25 - 5)):
				if o.kind == kind:
					widest = maxf(widest, o.reach)
					most = maxi(most, o.parts.size())
	# Surface.near looks one chunk (480 m) around, so anything closer than that is never missed.
	check(widest <= 460.0, "%s: every part is close enough to its foot to be found: %.0f m" % [planet, widest])
	print("      at most %d parts, the slowest kind takes %.2f ms" % [most, slowest])


## Slides an opening of 90 by 40 m, lying or standing, along the canyon through an
## obstacle. It may move aside or up by half of what it moves forward.
func _open_way(land: Surface, o: Surface.Obstacle) -> bool:
	const STEP := 10.0
	const WIDE := 38
	const HIGH := 17 ## well below the rim: through, not over
	var site := Features.Site.new()
	var across := land._slope(Vector2(o.at.x, o.at.z)).normalized()
	site.land = land
	site.at = o.at
	site.room = land.floor_at(o.at.x, o.at.z)
	site.across = Vector3(across.x, 0, across.y)
	site.along = site.across.cross(Vector3.UP)
	var could := {} # where the opening may be: lying or standing, column, row
	for slice in 24:
		var cut := RockFeatures.Cut.new(site, (slice - 11.5) * STEP * 2.0)
		# How many cells are blocked left of and below each corner
		var blocked := PackedByteArray()
		blocked.resize(WIDE * HIGH)
		for x in WIDE:
			var rock := cut.foot((x - (WIDE - 1) * 0.5) * STEP).y
			for y in HIGH:
				blocked[y * WIDE + x] = int((y + 1) * STEP < rock + STEP)
		for part in o.parts:
			if not part.hard:
				continue
			var size := part.box.length() if part.box != Vector3.ZERO else maxf(part.ra, part.rb)
			var near := Vector3.INF # the box around the part, seen along the canyon
			var far := -Vector3.INF
			for end: Vector3 in [part.a, part.b]:
				var p := end - cut.middle
				var seen := Vector3(p.dot(cut.across), p.y, p.dot(cut.along))
				near = near.min(seen - Vector3.ONE * (size + STEP))
				far = far.max(seen + Vector3.ONE * (size + STEP))
			if near.z > 0.0 or far.z < 0.0:
				continue
			for x in range(maxi(ceili(near.x / STEP + (WIDE - 1) * 0.5), 0), mini(floori(far.x / STEP + (WIDE - 1) * 0.5), WIDE - 1) + 1):
				for y in range(maxi(ceili(near.y / STEP) - 1, 0), mini(floori(far.y / STEP) - 1, HIGH - 1) + 1):
					if not blocked[y * WIDE + x] and part.gap(cut.flat((x - (WIDE - 1) * 0.5) * STEP, (y + 1) * STEP)).w < STEP:
						blocked[y * WIDE + x] = 1
		var sums := PackedInt32Array()
		sums.resize((WIDE + 1) * (HIGH + 1))
		for y in HIGH:
			for x in WIDE:
				sums[(y + 1) * (WIDE + 1) + x + 1] = blocked[y * WIDE + x] + sums[y * (WIDE + 1) + x + 1] + sums[(y + 1) * (WIDE + 1) + x] - sums[y * (WIDE + 1) + x]
		var can := {}
		# Every cell has 10 m of air around it, so 8 of them in a row make 90 m.
		for form: Vector2i in [Vector2i(8, 3), Vector2i(3, 8)]:
			for y in HIGH - form.y + 1:
				for x in WIDE - form.x + 1:
					var low := y * (WIDE + 1) + x
					var top := (y + form.y) * (WIDE + 1) + x
					if sums[top + form.x] - sums[top] - sums[low + form.x] + sums[low]:
						continue
					var place := Vector3i(form.x, x, y)
					var reached := slice == 0
					for ox in range(-1, 2):
						for oy in range(-1, 2):
							reached = reached or could.has(place + Vector3i(0, ox, oy))
					if reached:
						can[place] = true
		could = can
	return not could.is_empty()
