class_name Arena
extends RefCounted
## The solid things on a map and the course through them. Data only, built from a
## fixed seed, so every player gets the same map. Maps says what goes where.

const RADIUS := 2600.0
const GATE_RADIUS := 38.0
const BOUNCE := 0.35
const SCRAPE := 0.12
const LINE_UP: Array[Vector3] = [Vector3.ZERO, Vector3(55, 0, 0), Vector3(-55, 0, 0), Vector3(0, 45, 0)]

class Rock:
	var position: Vector3
	var radius: float
	var variant: int
	var basis: Basis

class Block:
	var transform: Transform3D
	var inverse: Transform3D
	var half: Vector3
	var kind: int ## 0 hull, 1 trim, 2 light

class Beacon:
	var position: Vector3
	var color: Color
	var size: float ## metres
	var rate: float ## blinks each second, 0 for a steady light, negative to flicker

## What stands in one cube of space, so that only things close by need checking.
class Cell:
	var rocks: Array[Rock] = []
	var blocks: Array[Block] = []
	var pieces: Array[Piece] = []

const GRID := 160.0
const GRID_MARGIN := 24.0 ## things are also listed in the cells they are this close to

var rocks: Array[Rock] = []
var blocks: Array[Block] = []
var pieces: Array[Piece] = []
var decor: Array[Piece] = [] ## drawn, but ships and shots pass through
var beacons: Array[Beacon] = [] ## glowing points of light, only for show
var gates: Array[Transform3D] = []
var spawn := Transform3D(Basis.IDENTITY, Vector3(0, 0, 1500))
var duel_spawns: Array[Transform3D] = [ ## facing each other
	Transform3D(Basis.looking_at(Vector3(1300, 150, -100)), Vector3(0, 0, 1500)),
	Transform3D(Basis.looking_at(Vector3(-1300, -150, 100)), Vector3(1300, 150, 1400)),
]


var map := ""
var clearings: Array[Vector4] = [] ## centre and radius of places without loose rocks
var _cells := {} ## Vector3i -> Cell
var _sorted := -1 ## how many things the cells were made from


func _init(map_id := "relay") -> void:
	map = map_id
	Maps.build(self)


## Where a member of a team starts. The first is in the middle of the line.
func team_spawn(side: int, slot: int) -> Transform3D:
	return duel_spawns[side].translated_local(LINE_UP[slot % LINE_UP.size()])


## Pushes a ship out of anything solid, bounces it, and returns the impact speed.
func collide(ship: FlightModel) -> float:
	var impact := 0.0
	var radius := ship.stats.collision_radius
	var cell := _cell_at(ship.position)
	if cell == null:
		return 0.0
	for rock in cell.rocks:
		var offset := ship.position - rock.position
		var reach := rock.radius + radius
		if offset.length_squared() < reach * reach:
			var distance := offset.length()
			var normal := offset / distance if distance > 0.001 else Vector3.UP
			ship.position = rock.position + normal * reach
			impact = maxf(impact, _bounce(ship, normal))
	for block in cell.blocks:
		var local := block.inverse * ship.position
		var nearest := local.clamp(-block.half, block.half)
		var gap := local - nearest
		if gap.length_squared() >= radius * radius:
			continue
		var normal_local: Vector3
		if gap.length_squared() > 0.000001:
			normal_local = gap.normalized()
			local = nearest + normal_local * radius
		else: # the centre is inside: leave by the closest face
			var depth := block.half - local.abs()
			var axis := depth.min_axis_index()
			normal_local = Vector3.ZERO
			normal_local[axis] = 1.0 if local[axis] >= 0.0 else -1.0
			local[axis] = normal_local[axis] * (block.half[axis] + radius)
		ship.position = block.transform * local
		impact = maxf(impact, _bounce(ship, block.transform.basis * normal_local))
	for piece in cell.pieces:
		if ship.position.distance_squared_to(piece.middle) >= (piece.reach + radius) * (piece.reach + radius):
			continue
		var gap := piece.gap(ship.position)
		if gap.w < radius:
			var normal := Vector3(gap.x, gap.y, gap.z)
			ship.position += normal * (radius - gap.w)
			impact = maxf(impact, _bounce(ship, normal))
	return impact


## Past the edge, a growing push sends ships back in.
func contain(ship: FlightModel, dt: float) -> void:
	var distance := ship.position.length()
	if distance > RADIUS:
		var inward := -ship.position / distance
		ship.velocity += inward * minf((distance - RADIUS) * 0.6, 260.0) * dt


## Metres along the ray until something solid, or `reach` if the way is clear.
func ray(from: Vector3, direction: Vector3, reach: float, padding := 0.0) -> float:
	_sort()
	if padding > GRID_MARGIN: # wider than the cells allow for
		return _ray_in(_everything(), from, direction, reach, padding)
	# Walk through the cells along the way, and stop at the first with a hit in it.
	var at := Vector3i((from / GRID).floor())
	var way := Vector3i.ZERO
	var next := Vector3.INF ## metres to the next wall on each axis
	var apart := Vector3.INF ## metres between walls
	for axis in 3:
		if absf(direction[axis]) > 0.0000001:
			way[axis] = 1 if direction[axis] > 0.0 else -1
			apart[axis] = GRID / absf(direction[axis])
			next[axis] = ((at[axis] + (1 if way[axis] > 0 else 0)) * GRID - from[axis]) / direction[axis]
	var nearest := reach
	var gone := 0.0
	while gone < nearest:
		var axis := next.min_axis_index()
		var cell: Cell = _cells.get(at)
		if cell:
			nearest = _ray_in(cell, from, direction, nearest, padding)
		gone = next[axis]
		next[axis] += apart[axis]
		at[axis] += way[axis]
	return nearest


func _ray_in(cell: Cell, from: Vector3, direction: Vector3, reach: float, padding: float) -> float:
	var nearest := reach
	for rock in cell.rocks:
		var to := rock.position - from
		var along := to.dot(direction)
		var radius := rock.radius + padding
		if along < -radius or along - radius > nearest:
			continue
		var miss := to.length_squared() - along * along
		if miss < radius * radius:
			var hit := along - sqrt(radius * radius - miss)
			if hit > 0.0:
				nearest = minf(nearest, hit)
			elif along > 0.0:
				return 0.0
	for block in cell.blocks:
		var half := block.half + Vector3.ONE * padding
		var hit := ray_box(block.inverse * from, block.inverse.basis * direction, -half, half)
		if hit >= 0.0:
			nearest = minf(nearest, hit)
	for piece in cell.pieces:
		var to := piece.middle - from
		var along := to.dot(direction)
		var radius := piece.reach + padding * 2.0
		if along < -radius or along - radius > nearest or to.length_squared() - along * along > radius * radius:
			continue
		var hit := piece.ray(from, direction, padding)
		if hit >= 0.0:
			nearest = minf(nearest, hit)
	return nearest


func _cell_at(at: Vector3) -> Cell:
	_sort()
	return _cells.get(Vector3i((at / GRID).floor()))


func _everything() -> Cell:
	var all := Cell.new()
	all.rocks = rocks
	all.blocks = blocks
	all.pieces = pieces
	return all


## Lists everything by cell, again if something was added or removed.
func _sort() -> void:
	var count := rocks.size() + blocks.size() + pieces.size()
	if count == _sorted:
		return
	_sorted = count
	_cells.clear()
	for rock in rocks:
		for cell in _cells_near(rock.position, Vector3.ONE * rock.radius):
			cell.rocks.append(rock)
	for block in blocks:
		var b := block.transform.basis
		for cell in _cells_near(block.transform.origin, b.x.abs() * block.half.x + b.y.abs() * block.half.y + b.z.abs() * block.half.z):
			cell.blocks.append(block)
	for piece in pieces:
		var box := AABB(piece.faces[0][0], Vector3.ZERO)
		for face in piece.faces:
			for p in face:
				box = box.expand(p)
		for cell in _cells_near(box.get_center(), box.size * 0.5):
			cell.pieces.append(piece)


func _cells_near(at: Vector3, half: Vector3) -> Array[Cell]:
	var low := Vector3i(((at - half - Vector3.ONE * GRID_MARGIN) / GRID).floor())
	var high := Vector3i(((at + half + Vector3.ONE * GRID_MARGIN) / GRID).floor())
	var out: Array[Cell] = []
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			for z in range(low.z, high.z + 1):
				var key := Vector3i(x, y, z)
				if not _cells.has(key):
					_cells[key] = Cell.new()
				out.append(_cells[key])
	return out


## Distance along a ray to a box, 0 from inside it, -1 for a miss.
static func ray_box(from: Vector3, direction: Vector3, low: Vector3, high: Vector3) -> float:
	var enter := 0.0
	var leave := INF
	for axis in 3:
		if absf(direction[axis]) < 0.0000001:
			if from[axis] < low[axis] or from[axis] > high[axis]:
				return -1.0
			continue
		var a := (low[axis] - from[axis]) / direction[axis]
		var b := (high[axis] - from[axis]) / direction[axis]
		enter = maxf(enter, minf(a, b))
		leave = minf(leave, maxf(a, b))
	return enter if enter <= leave else -1.0


func passed_gate(index: int, from: Vector3, to: Vector3) -> bool:
	var inverse := gates[index].affine_inverse()
	var a := inverse * from
	var b := inverse * to
	if a.z * b.z > 0.0 or is_equal_approx(a.z, b.z):
		return false
	var hit := a.lerp(b, a.z / (a.z - b.z))
	return Vector2(hit.x, hit.y).length() < GATE_RADIUS


func _bounce(ship: FlightModel, normal: Vector3) -> float:
	var into := -ship.velocity.dot(normal)
	if into <= 0.0:
		return 0.0
	var slide := ship.velocity + normal * into
	ship.velocity = slide * (1.0 - SCRAPE) + normal * into * BOUNCE
	return into


# Building blocks for Maps --------------------------------------------------------

## Gates face along the course unless `facing` names a direction for their number.
func add_gates(points: Array[Vector3], facing := {}) -> void:
	for i in points.size():
		var before := points[posmod(i - 1, points.size())]
		var after := points[(i + 1) % points.size()]
		gates.append(Transform3D(Basis.looking_at(facing.get(i, (after - before).normalized())), points[i]))


func add_block(at: Vector3, basis: Basis, size: Vector3, kind: int) -> void:
	var block := Block.new()
	block.transform = Transform3D(basis, at)
	block.inverse = block.transform.affine_inverse()
	block.half = size * 0.5
	block.kind = kind
	blocks.append(block)


func add_beacon(at: Vector3, color: Color, size: float, rate := 0.0) -> void:
	var beacon := Beacon.new()
	beacon.position = at
	beacon.color = color
	beacon.size = size
	beacon.rate = rate
	beacons.append(beacon)


func add_rock(at: Vector3, radius: float, variant: int, basis := Basis.IDENTITY) -> void:
	var rock := Rock.new()
	rock.position = at
	rock.radius = radius
	rock.variant = variant
	rock.basis = basis
	rocks.append(rock)


## Loose rocks between `near` and the edge. `flat` squeezes them toward a disc.
func scatter_rocks(world_seed: int, count: int, small := 12.0, large := 135.0, flat := 0.55, near := 250.0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed
	var tries := 0
	var goal := rocks.size() + count
	while rocks.size() < goal and tries < 8000:
		tries += 1
		var radius := lerpf(small, large, pow(rng.randf(), 2.6))
		var direction := Vector3(rng.randfn(), rng.randfn() * flat, rng.randfn()).normalized()
		var at := direction * lerpf(near, RADIUS - 200.0, sqrt(rng.randf()))
		var variant := rng.randi_range(0, 4)
		var turned := Basis.from_euler(Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU)
		if _is_clear(at, radius):
			add_rock(at, radius, variant, turned)


func _is_clear(at: Vector3, radius: float) -> bool:
	for place in [spawn, duel_spawns[0], duel_spawns[1]] as Array[Transform3D]:
		if at.distance_to(place.origin) < radius + 160.0:
			return false
	for c in clearings:
		if at.distance_to(Vector3(c.x, c.y, c.z)) < radius + c.w:
			return false
	for i in gates.size():
		var nearest := Geometry3D.get_closest_point_to_segment(at, gates[i].origin, gates[(i + 1) % gates.size()].origin)
		if nearest.distance_to(at) < radius + 55.0:
			return false
	for other in rocks:
		if other.position.distance_to(at) < other.radius + radius + 30.0:
			return false
	return true
