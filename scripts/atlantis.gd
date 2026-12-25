class_name Atlantis
extends Station
## The drowned city: grand canals between terraces of marble, laid out on the same bent grid
## as the battle station. Now and then a canal runs out into a lagoon and the way dives: down
## a ramp cut into the water, under a temple, and through a tunnel of glass along the bottom
## of the sea. Cells of the lagoon count as solid water from above; whoever is in the
## passage below is held by `_passage` instead.

const WATER := 0.0 ## height of the water in the canals
const POOL := DEPTH - 8.0 ## and in the pools of the city
const GARDEN := DEPTH + 5.0
const ALONG := 6 ## chunks a passage takes, both ramps included
const LONG := ALONG * SIDE
const RAMP := SIDE ## metres of each ramp
const TUBE := 80.0 ## of the glass tunnel
const HIGH := -88.0 ## its middle where it begins
const DIP := 46.0 ## and how much deeper it gets halfway
const BESIDE := 96.0 ## half the width of a ramp
const BELL := 110.0 ## metres of ramp that narrow down to the round mouth
const BELL_WIDE := 60.0 ## how much wider the bell begins
const WALLS := 45.0 ## metres behind the glass from where a ship is put back


func _init(seed_value := 1, on := "atlantis") -> void:
	cross_every = 10
	port_name = "SUN CRYSTAL"
	super(seed_value, on)


func _works() -> StationWorks:
	return AtlantisWorks.new()


# The passages, in whole-world metres --------------------------------------------------------

## Metres into a passage, counted from its lower end, or -1 where the canal is open.
func passage_at(trench: int, z: float) -> float:
	var row := floori(z / SIDE)
	var block := floori((row - CROSS_AT) / float(cross_every))
	var into := z - (CROSS_AT + block * cross_every + 2) * SIDE
	if into < 0.0 or into >= LONG:
		return -1.0
	# Every other stretch between two cross canals has one, and a few more do
	var turn := _roll(trench + 7000, 5) >> 8
	if posmod(block + turn, 2) == 0 or (_roll(trench + 7000, block) >> 9) % 100 < 18:
		return into
	return -1.0


## Which part of a passage a chunk holds, 0 to ALONG - 1, or -1.
func passage_part(chunk: Vector2i) -> int:
	if not has_trench(chunk):
		return -1
	var into := passage_at(chunk.x, (chunk.y + 0.5) * SIDE)
	return floori(into / SIDE) if into >= 0.0 else -1


## Height of the middle of the tunnel.
static func deep(into: float) -> float:
	var s := clampf((into - RAMP) / (LONG - RAMP * 2.0), 0.0, 1.0)
	return HIGH - DIP * pow(sin(s * PI), 2.0)


## Height of the way's floor.
static func floor_of(into: float) -> float:
	if into >= RAMP and into <= LONG - RAMP:
		return deep(into) - TUBE
	var t := clampf(minf(into, LONG - into) / RAMP, 0.0, 1.0)
	return (HIGH - TUBE) * lerpf(t, smoothstep(0.0, 1.0, t), 0.6)


static func in_tube(into: float) -> bool:
	return into > RAMP and into < LONG - RAMP


## Radius of the round part of a passage; very wide where the ramp is still open.
static func wide(into: float) -> float:
	if in_tube(into):
		return TUBE
	var left := RAMP - minf(into, LONG - into)
	return TUBE + BELL_WIDE * left / BELL if left < BELL else 1e6


## Metres aside from the middle of the nearest long canal, square to it.
func _aside(whole: Vector3) -> float:
	var u := whole.x - bend(whole.z)
	return (u - nearest_trench(u)) * _square(whole.z)


func _trench_at(whole: Vector3) -> int:
	return roundi(((whole.x - bend(whole.z)) / SIDE - 0.5) / TRENCH) * TRENCH


## The nearest wall of the passage from inside it: (way out of the wall, metres to it). Infinitely
## far for whoever is not in one.
func _passage(whole: Vector3) -> Vector4:
	var none := Vector4(0, 1, 0, INF)
	if whole.y > 60.0:
		return none
	var into := passage_at(_trench_at(whole), whole.z)
	if into < 0.0:
		return none
	var aside := _aside(whole)
	var along := trench_way(whole.z)
	var right := Vector3.UP.cross(along)
	var tube := in_tube(into)
	if tube and whole.y > 0.0:
		return none
	var best := none
	if not tube:
		if absf(aside) > BESIDE + 24.0:
			return none
		var rise := (floor_of(into + 2.0) - floor_of(into - 2.0)) / 4.0
		var up := (Vector3.UP - along * rise).normalized()
		best = Vector4(up.x, up.y, up.z, (whole.y - floor_of(into)) * up.y)
	var radius := wide(into)
	if radius < 1e5:
		var middle := deep(into)
		var off := right * aside + Vector3(0, whole.y - middle, 0)
		var far := off.length()
		# Above the bell the ramp is open to the sky
		if far < radius + WALLS and far > 0.001 and (tube or whole.y < 0.0) and radius - far < best.w:
			var in_ := -off / far
			if not tube: # it narrows
				in_ = (in_ - along * (BELL_WIDE / BELL) * (1.0 if into < LONG * 0.5 else -1.0)).normalized()
			best = Vector4(in_.x, in_.y, in_.z, radius - far)
	return best


func in_tunnel(at: Vector3) -> bool:
	if at.y > 0.0:
		return false
	var whole := at + shift()
	var into := passage_at(_trench_at(whole), whole.z)
	return in_tube(into) and Vector2(_aside(whole), whole.y - deep(into)).length() < TUBE + WALLS


## Deep enough that the bell or the glass is all around, whatever the cells beside it say.
func _enclosed(at: Vector3) -> bool:
	if at.y > -20.0:
		return in_tunnel(at)
	var whole := at + shift()
	var into := passage_at(_trench_at(whole), whole.z)
	return into >= 0.0 and wide(into) < 1e5 and absf(_aside(whole)) < BESIDE + WALLS


# The shape of the ground ---------------------------------------------------------------------

func _deck(chunk: Vector2i, x: int, z: int) -> float:
	var part := passage_part(chunk)
	if part >= 0:
		return _lagoon(part, x, z)
	var ix := chunk.x * CHUNK + x
	var iz := chunk.y * CHUNK + z
	var down := has_trench(chunk) and x >= LIP and x < CHUNK - LIP
	var over := has_cross(chunk) and z >= LIP and z < CHUNK - LIP
	if down and over:
		return WATER
	if down:
		return _bed(mini(x - LIP, CHUNK - LIP - 1 - x), ix, iz, is_narrow(chunk))
	if over:
		return _bed(mini(z - LIP, CHUNK - LIP - 1 - z), iz, ix, false)
	# Hanging gardens step back from the canals
	var beside := has_trench(chunk) or has_cross(chunk)
	if beside:
		var from_edge := (LIP - 1 - x if x < LIP else x - CHUNK + LIP) if has_trench(chunk) else (LIP - 1 - z if z < LIP else z - CHUNK + LIP)
		var run := (iz if has_trench(chunk) else ix) >> 2
		var line := ix >> 3 if has_trench(chunk) else iz >> 3
		if _roll(line + 900, run) % 100 < 52 and not (has_trench(chunk) and has_cross(chunk)):
			return DEPTH - [66.0, 44.0, 22.0, 0.0][from_edge]
		return DEPTH
	# Blocks of three cells by three, with streets between them
	var street := (ix & 3) == 3 or (iz & 3) == 3
	if street:
		return DEPTH
	var block := _roll(ix >> 2, iz >> 2) >> 4
	var kind := block % 100
	var inner := (ix & 3) == 1 and (iz & 3) == 1
	if kind < 20:
		return GARDEN
	if kind < 32:
		return POOL
	if kind < 44:
		return DEPTH
	var y: float = [14.0, 22.0, 22.0, 34.0, 48.0, 66.0][(block >> 8) % 6]
	if inner:
		y += [0.0, 14.0, 22.0, 30.0][(block >> 14) % 4]
		if (block >> 20) % 100 < 5:
			y += 80.0 + (block >> 28) % 70
	return DEPTH + y


## The inside of a canal: `side` counts cells from the nearer wall, `run` goes along it.
func _bed(side: int, across: int, run: int, narrow: bool) -> float:
	if narrow and side < 2:
		return 176.0 if side == 0 else 118.0
	if side == 0: # quays, and terraces with gardens
		var roll := _roll(across + 31, (run >> 2) + 3000) >> 6
		return 8.0 if roll % 100 < 46 else WATER if roll % 100 < 62 else [40.0, 80.0, 124.0, 168.0][(roll >> 8) % 4]
	return WATER


## Water from side to side, with the ramps cut into it. Their floor is a little above these cells.
func _lagoon(part: int, x: int, z: int) -> float:
	if part > 0 and part < ALONG - 1:
		return WATER
	if x < LIP or x >= CHUNK - LIP:
		return DEPTH
	var off := absf(x + 0.5 - CHUNK * 0.5) * CELL
	if off < BESIDE:
		var from := part * SIDE + z * CELL
		return minf(floor_of(from), floor_of(from + CELL)) - 4.0
	return 10.0 if off < BESIDE + CELL else WATER


func _starts_well(spot: Vector2) -> bool:
	if not super(spot):
		return false
	var trench := _trench_at(Vector3(spot.x, 0, spot.y))
	for away: float in [-320.0, 0.0, 320.0]:
		if passage_at(trench, spot.y + away) >= 0.0:
			return false
	return true


## Whoever crashes in a passage starts again before its nearer end.
func start_near(at: Vector3) -> Transform3D:
	var whole := at + shift()
	var into := passage_at(_trench_at(whole), whole.z)
	if into >= 0.0:
		at.z += LONG - into + 340.0 if into > LONG * 0.5 else -into - 340.0
	return super(at)


func canyon_ahead(at: Vector3, heading: Vector3, distance: float) -> Vector3:
	var out := super(at, heading, distance)
	var whole := out + shift()
	var into := passage_at(_trench_at(whole), whole.z)
	if into >= 0.0 and absf(_aside(whole)) < 1.0:
		out.y = floor_of(into)
	return out


# Around the ship, in moved metres -------------------------------------------------------------

func ground_below(at: Vector3) -> Vector4:
	var whole := at + shift()
	var into := passage_at(_trench_at(whole), whole.z)
	if into >= 0.0:
		var aside := _aside(whole)
		if in_tube(into) and at.y <= 0.0:
			var middle := deep(into)
			return Vector4(0, 1, 0, middle - sqrt(maxf(TUBE * TUBE - aside * aside, 0.0)))
		if not in_tube(into) and absf(aside) < BESIDE:
			var rise := (floor_of(into + 2.0) - floor_of(into - 2.0)) / 4.0
			var up := (Vector3.UP - trench_way(whole.z) * rise).normalized()
			return Vector4(up.x, up.y, up.z, floor_of(into))
	return super(at)


func above_ground(at: Vector3) -> float:
	return at.y - ground_below(at).w


func free_at(at: Vector3, rock: float) -> float:
	var whole := at + shift()
	var into := passage_at(_trench_at(whole), whole.z)
	if into < 0.0 or absf(_aside(whole)) > HALF:
		return at.y - rock
	if in_tube(into): # the way is below, wherever one looks from
		return TUBE - Vector2(_aside(whole), whole.y - deep(into)).length()
	var room := whole.y - floor_of(into)
	if whole.y < 12.0:
		room = minf(room, BESIDE - absf(_aside(whole)))
	if wide(into) < 1e5 and whole.y < 0.0:
		room = minf(room, wide(into) - Vector2(_aside(whole), whole.y - deep(into)).length())
	return room


func wall_gap(at: Vector3) -> float:
	if at.y < 60.0:
		var p := _passage(at + shift())
		if _enclosed(at):
			return p.w
		if p.w < INF and p.y < 0.7:
			return minf(p.w, super(at))
	return super(at)


func _collide_ground(ship: FlightModel) -> float:
	var impact := 0.0
	if not _enclosed(ship.position):
		impact = super(ship)
	for n in 2:
		var deepest := Vector4.ZERO
		for corner in ship.stats.shape.corners:
			var p := _passage(ship.position + ship.rotation * corner + shift())
			if p.w < deepest.w:
				deepest = p
		if deepest.w >= 0.0:
			break
		var out := Vector3(deepest.x, deepest.y, deepest.z)
		ship.position += out * (0.001 - deepest.w)
		impact = maxf(impact, _bounce(ship, out))
	return impact


func ray(from: Vector3, direction: Vector3, reach: float, _padding := 0.0) -> float:
	var along := 0.0
	while along < reach:
		var p := from + direction * along
		var gap := INF
		if p.y < 60.0:
			gap = _passage(p + shift()).w
		if gap < 0.0 or p.y < HIGHEST and not _enclosed(p) and p.y < ground(p.x, p.z).w:
			reach = along
			break
		along += clampf(p.y - HIGHEST, 8.0, 80.0)
	return _ray_things(from, direction, reach)


# What stands there -----------------------------------------------------------------------------

func obstacles(chunk: Vector2i) -> Array[Obstacle]:
	var part := passage_part(chunk)
	var out: Array[Obstacle] = []
	if part < 0:
		if has_trench(chunk) and (passage_part(chunk - Vector2i(0, 1)) >= 0 or passage_part(chunk + Vector2i(0, 1)) >= 0):
			return out # nothing waits right behind a ramp, where nobody can see it coming
		return super(chunk)
	var end := part == 0 or part == ALONG - 1
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([dice, chunk.x, chunk.y, 78])
	if not end and (part == 1 and rng.randf() < 0.6 or rng.randf() > shape.busy):
		return out # time to look about
	var site := Features.Site.new()
	site.land = self
	var z := (chunk.y + 0.5) * SIDE + (0.0 if end else rng.randf_range(-60, 60))
	site.along = trench_way(z)
	site.across = Vector3.UP.cross(site.along)
	site.at = Vector3((chunk.x + 0.5) * SIDE + bend(z), 0.0 if end else deep(passage_at(chunk.x, z)), z)
	site.room = HALF * _square(z) if end else TUBE
	site.wall = site.room + (16.0 if end else 6.0)
	if end:
		out.append(StationWorks.build(AtlantisWorks.new(), site, {"sea_gate" if part == 0 else "sea_gate_back": 1.0}, rng))
	else:
		out.append(StationWorks.build(AtlantisWorks.new(), site, shape.deep, rng))
	return out


## Nobody shoots here.
func zones_near(_at: Vector3) -> Array[Zone]:
	return []


## Crystals that float over the canals.
func ports_near(at: Vector3) -> Array[Zone]:
	var out: Array[Zone] = []
	var trench := _trench_at(at + shift())
	var whole := at + shift()
	const EVERY := 2300.0
	for n in range(floori(whole.z / EVERY) - 1, floori(whole.z / EVERY) + 2):
		var roll := _roll(trench + 40000, n) >> 9
		var z := (n + 0.1 + 0.8 * ((roll >> 9) % 1000) / 1000.0) * EVERY
		if roll % 100 < 75 and passage_at(trench, z) < 0.0:
			var port := Zone.new()
			port.id = Vector3i(trench, n, 2)
			port.turret = Vector3((trench + 0.5) * SIDE + bend(z) + ((roll >> 20) % 160 - 80), 60.0 + (roll >> 30) % 130, z)
			out.append(port)
	return out
